import { fileIo } from '@kit.CoreFileKit';
import { Book, BookChapter, CooperativeScheduler } from '@legado/sourceengine';
import { AppDatabase } from '../../model/data/AppDatabase';
import { TxtTocRuleSettings, TxtTocRuleStore } from '../../utils/TxtTocRuleStore';
import { TxtChapterMatcher, TxtTocResolvedRule, TxtTocRule, TxtTocRules } from './TxtTocRules';
import { BodyChapterScan, BodyChapterToc, BodyTitleTest, BodyTocResult } from './BodyChapterToc';
import { LocalChapterContentLoader } from './LocalChapterContentLoader';

/** 一次重排的结果：正文目录加上各书源章节的扫描（下标是书源章节序号，没缓存为 null）。 */
export class BodyTocState {
  result: BodyTocResult = new BodyTocResult();
  scans: (BodyChapterScan | null)[] = [];
  ruleRef: string = '';
  ruleSignature: string = '';
  resolved: TxtTocResolvedRule | null = null;
  /** 受 maxScans 限制没扫的章节数（打开书时只扫几章，其余在后台补）。 */
  skipped: number = 0;
}

class BodyTocCacheItem {
  length: number = 0;
  scan: BodyChapterScan = new BodyChapterScan();
}

class BodyTocCacheFile {
  bookUrl: string = '';
  signature: string = '';
  items: Map<string, BodyTocCacheItem> = new Map<string, BodyTocCacheItem>();
}

/**
 * 按正文分章（只改本机显示）：每本书记在书籍变量里（开关、规则），不上云；扫描结果按章节地址和正文长度存在
 * filesDir/body_toc 下，只是为了下次不用重扫，删掉也能重建。识别规则和本地 TXT 目录规则共用一套。
 */
export class BodyChapterTocService {
  static readonly ENABLED_KEY: string = 'bodyToc';
  static readonly RULE_KEY: string = 'bodyTocRule';
  static readonly HINT_DISMISSED_KEY: string = 'bodyTocHintDismissed';
  static readonly DIR: string = 'body_toc';
  private static memory: Map<string, BodyTocCacheFile> = new Map<string, BodyTocCacheFile>();

  static enabled(book: Book | null | undefined): boolean {
    return !!book && book.getVariable(BodyChapterTocService.ENABLED_KEY) === '1';
  }

  static ruleRef(book: Book | null | undefined): string {
    return book ? (book.getVariable(BodyChapterTocService.RULE_KEY) || '') : '';
  }

  /** 可选的识别规则：按字数分章不找章名，不能用；停用的也不列。 */
  static selectableRules(settings: TxtTocRuleSettings): TxtTocRule[] {
    return TxtTocRuleStore.allRules(settings).filter((rule: TxtTocRule): boolean =>
      rule.enabled && rule.kind !== TxtTocRules.KIND_WORDS);
  }

  static async resolve(context: Context, ref: string): Promise<TxtTocResolvedRule> {
    const resolved = await TxtTocRuleStore.resolve(context, ref);
    if (resolved.rule.kind === TxtTocRules.KIND_WORDS) {
      return await TxtTocRuleStore.resolve(context, '');
    }
    return resolved;
  }

  /** 每扫一章新建一个：规则记着“前一行是不是分隔线”。 */
  static titleTest(resolved: TxtTocResolvedRule): BodyTitleTest {
    const matcher = new TxtChapterMatcher(resolved);
    return (rawLine: string, candidate: string): boolean => matcher.isTitle(rawLine, candidate);
  }

  static scanText(resolved: TxtTocResolvedRule, text: string, sourceTitle: string): BodyChapterScan {
    return BodyChapterToc.scan(text, BodyChapterTocService.titleTest(resolved), sourceTitle);
  }

  static titlesOf(chapters: BookChapter[]): string[] {
    return chapters.map((chapter: BookChapter): string => chapter.title || '');
  }

  /** 两份目录的章名和地址逐章相同：正文目录按章节序号对照，有一章不同就得重排。 */
  static sameCatalog(a: BookChapter[], b: BookChapter[]): boolean {
    if (a === b) return true;
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) {
      if (a[i].title !== b[i].title || a[i].url !== b[i].url) return false;
    }
    return true;
  }

  /** 后台补扫期间读到的章节已经在 current 里扫过，并进 full，免得换上后又变回“没缓存”。 */
  static mergeScans(full: BodyTocState, current: BodyTocState | null, chapters: BookChapter[]): void {
    if (!current || current.ruleSignature !== full.ruleSignature || current.scans.length !== full.scans.length) return;
    let merged = false;
    for (let i = 0; i < full.scans.length; i++) {
      if (full.scans[i] || !current.scans[i]) continue;
      full.scans[i] = current.scans[i];
      merged = true;
    }
    if (!merged) return;
    full.result = BodyChapterToc.build(BodyChapterTocService.titlesOf(chapters), full.scans,
      BodyChapterTocService.passThroughOf(chapters));
  }

  /** 原样保留、不参与合并拆开的章节：图文书里的视频章。 */
  static passThroughOf(chapters: BookChapter[]): boolean[] {
    return chapters.map((chapter: BookChapter): boolean => BookChapter.isVideoChapter(chapter));
  }

  /** 本地书（EPUB、MOBI 等）没缓存的章节可以就地转换出正文。 */
  static canLoadLocal(book: Book): boolean {
    return book.origin === 'local' && book.type === 2 && book.getVariable('localFormat') !== 'pdf';
  }

  /**
   * 扫描这本书已缓存（本地书可转换）的章节，排出正文目录。扫过的章节按地址和正文长度记住，下次只扫变了的。
   * onProgress(已扫, 总数) 在每批之后调用；cancelled() 返回 true 时尽快停下并返回 null。
   */
  static async build(context: Context, book: Book, chapters: BookChapter[], ref: string,
    onProgress: ((scanned: number, total: number) => void) | null = null,
    cancelled: (() => boolean) | null = null, maxScans: number = Number.MAX_SAFE_INTEGER,
    loadLocal: boolean = true): Promise<BodyTocState | null> {
    const resolved = await BodyChapterTocService.resolve(context, ref);
    const signature = TxtTocRules.signature(resolved);
    const db = AppDatabase.getInstance();
    const bookUrl = book.bookUrl;
    const lengths = await db.getCachedChapterContentLengths(bookUrl);
    const cache = await BodyChapterTocService.loadCache(context, bookUrl, signature);
    const local = loadLocal && BodyChapterTocService.canLoadLocal(book);
    const scans: (BodyChapterScan | null)[] = [];
    const nextItems = new Map<string, BodyTocCacheItem>();
    let changed = cache.items.size === 0;
    let total = 0;
    for (let i = 0; i < chapters.length; i++) {
      if (!BookChapter.isVideoChapter(chapters[i]) && ((i < lengths.length && lengths[i] > 0) || local)) total++;
    }
    let scanned = 0;
    let sinceYield = 0;
    let fresh = 0;
    let skipped = 0;
    for (let i = 0; i < chapters.length; i++) {
      if (cancelled && cancelled()) return null;
      const chapter = chapters[i];
      if (BookChapter.isVideoChapter(chapter)) {
        scans.push(null);
        continue;
      }
      const length = i < lengths.length ? lengths[i] : 0;
      const key = chapter.url || `#${i}`;
      const known = cache.items.get(key);
      if (length > 0 && known && known.length === length) {
        scans.push(known.scan);
        nextItems.set(key, known);
        scanned++;
        continue;
      }
      if (length <= 0 && !local) {
        scans.push(null);
        continue;
      }
      if (fresh >= maxScans) {
        scans.push(null);
        skipped++;
        continue;
      }
      fresh++;
      let text = length > 0 ? await db.getCachedChapterContent(bookUrl, i, chapter) : '';
      if (!text && local) {
        try {
          text = await LocalChapterContentLoader.load(book, chapter);
          if (text) await db.saveCachedChapterContent(bookUrl, chapter, text);
        } catch (error) {
          console.warn('[BodyChapterToc] local chapter load failed:', i, error);
          text = '';
        }
      }
      if (!text) {
        scans.push(null);
        continue;
      }
      const item = new BodyTocCacheItem();
      // 下次拿它和数据库里的长度比，要用同一种算法（见 BodyChapterToc.storedLength）。
      item.length = length > 0 ? length : BodyChapterToc.storedLength(text);
      item.scan = BodyChapterTocService.scanText(resolved, text, chapter.title || '');
      scans.push(item.scan);
      nextItems.set(key, item);
      changed = true;
      scanned++;
      sinceYield++;
      if (sinceYield >= 16) {
        sinceYield = 0;
        if (onProgress) onProgress(scanned, total);
        await CooperativeScheduler.yieldToEventLoop();
      }
    }
    if (onProgress) onProgress(scanned, total);
    if (skipped > 0) {
      // 没扫的章节留着旧记录，下次还能用。
      cache.items.forEach((item: BodyTocCacheItem, key: string): void => {
        if (!nextItems.has(key)) nextItems.set(key, item);
      });
    }
    if (changed || nextItems.size !== cache.items.size) {
      cache.items = nextItems;
      await BodyChapterTocService.saveCache(context, cache);
    }
    const state = new BodyTocState();
    state.scans = scans;
    state.ruleRef = ref;
    state.ruleSignature = signature;
    state.resolved = resolved;
    state.skipped = skipped;
    state.result = BodyChapterToc.build(BodyChapterTocService.titlesOf(chapters), scans,
      BodyChapterTocService.passThroughOf(chapters));
    return state;
  }

  /** 阅读时新缓存了一章：补进记住的扫描结果，下次打开不用再扫。 */
  static remember(context: Context, bookUrl: string, signature: string, chapter: BookChapter, text: string,
    scan: BodyChapterScan): void {
    const cache = BodyChapterTocService.memory.get(bookUrl);
    if (!cache || cache.signature !== signature) return;
    const item = new BodyTocCacheItem();
    item.length = BodyChapterToc.storedLength(text);
    item.scan = scan;
    cache.items.set(chapter.url || '', item);
    BodyChapterTocService.saveCache(context, cache).catch((error: Error): void => {
      console.warn('[BodyChapterToc] save cache failed:', error);
    });
  }

  static async setEnabled(book: Book, enabled: boolean, ref: string): Promise<void> {
    book.putVariable(BodyChapterTocService.ENABLED_KEY, enabled ? '1' : '');
    book.putVariable(BodyChapterTocService.RULE_KEY, ref);
    await AppDatabase.getInstance().updateBook(book, false);
  }

  /** 删书、换源后顺手删掉旧地址的扫描记录。 */
  static async forget(context: Context, bookUrl: string): Promise<void> {
    BodyChapterTocService.memory.delete(bookUrl);
    const path = BodyChapterTocService.pathOf(context, bookUrl);
    try {
      if (await fileIo.access(path)) await fileIo.unlink(path);
    } catch (error) {
      console.warn('[BodyChapterToc] forget failed:', error);
    }
  }

  private static pathOf(context: Context, bookUrl: string): string {
    return `${context.filesDir}/${BodyChapterTocService.DIR}/${BodyChapterTocService.hash(bookUrl)}.json`;
  }

  private static hash(text: string): string {
    let h1 = 0x811c9dc5;
    let h2 = 0x01000193;
    for (let i = 0; i < text.length; i++) {
      const code = text.charCodeAt(i);
      h1 = Math.imul(h1 ^ code, 0x01000193) >>> 0;
      h2 = Math.imul(h2 + code, 0x5bd1e995) >>> 0;
    }
    return `${h1.toString(16).padStart(8, '0')}${h2.toString(16).padStart(8, '0')}${text.length.toString(16)}`;
  }

  private static async loadCache(context: Context, bookUrl: string, signature: string): Promise<BodyTocCacheFile> {
    const memo = BodyChapterTocService.memory.get(bookUrl);
    if (memo && memo.signature === signature) return memo;
    const cache = new BodyTocCacheFile();
    cache.bookUrl = bookUrl;
    cache.signature = signature;
    try {
      const path = BodyChapterTocService.pathOf(context, bookUrl);
      if (await fileIo.access(path)) {
        const raw = JSON.parse(await fileIo.readText(path)) as Record<string, Object>;
        if (raw['book'] === bookUrl && raw['sig'] === signature && typeof raw['items'] === 'object') {
          const items = raw['items'] as Record<string, Object[]>;
          for (const key of Object.keys(items)) {
            const value = items[key];
            if (!Array.isArray(value) || value.length < 4) continue;
            const item = new BodyTocCacheItem();
            item.length = Number(value[0]) || 0;
            item.scan.leading = value[1] === 1;
            item.scan.heads = Array.isArray(value[2]) ? (value[2] as Object[]).map((v: Object): string => String(v)) : [];
            item.scan.chars = Array.isArray(value[3]) ? (value[3] as Object[]).map((v: Object): number => Number(v) || 0) : [];
            if (item.scan.chars.length !== item.scan.heads.length) continue;
            cache.items.set(key, item);
          }
        }
      }
    } catch (error) {
      console.warn('[BodyChapterToc] read cache failed:', error);
    }
    BodyChapterTocService.memory.set(bookUrl, cache);
    return cache;
  }

  private static async saveCache(context: Context, cache: BodyTocCacheFile): Promise<void> {
    BodyChapterTocService.memory.set(cache.bookUrl, cache);
    const items: Record<string, Object[]> = {};
    cache.items.forEach((item: BodyTocCacheItem, key: string): void => {
      items[key] = [item.length, item.scan.leading ? 1 : 0, item.scan.heads, item.scan.chars];
    });
    const record: Record<string, Object> = { 'v': 1, 'book': cache.bookUrl, 'sig': cache.signature, 'items': items };
    // 只是省得下次重扫：写不进去也不影响这次的正文目录。
    try {
      const dir = `${context.filesDir}/${BodyChapterTocService.DIR}`;
      if (!(await fileIo.access(dir))) await fileIo.mkdir(dir, true);
      const path = BodyChapterTocService.pathOf(context, cache.bookUrl);
      const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        await fileIo.write(file.fd, JSON.stringify(record));
      } finally {
        await fileIo.close(file);
      }
    } catch (error) {
      console.warn('[BodyChapterToc] write cache failed:', error);
    }
  }
}
