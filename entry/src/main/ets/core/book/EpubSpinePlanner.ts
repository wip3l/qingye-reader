import { EpubChapterPlanner, EpubFileCut, EpubPlannedChapter, EpubTocEntry } from './EpubChapterPlanner';
import { EpubPageStyle } from './EpubCssBackground';
import { EpubConvertResult, EpubHtmlConverter } from './EpubHtmlConverter';
import { LocalChapterContentLoader, LocalHtmlFileCache } from './LocalChapterContentLoader';
import { ReaderImageMarker } from './ReaderImageMarker';

/** spine 里的一个文件。 */
export class EpubSpineFile {
  path: string = '';
  isImage: boolean = false;
  /** spine 里 linear="no" 的辅助内容。 */
  nonLinear: boolean = false;
  /** 文件字节数，用来决定是否分到多个线程扫描；-1 表示不知道。 */
  size: number = -1;
}

export class EpubSpinePlan {
  chapters: EpubPlannedChapter[] = [];
  /** 以纯图片为主的书（漫画、图集）：整本合成一章瀑布流，正文在 waterfall 里。 */
  isComic: boolean = false;
  waterfall: string = '';
}

/** 一个文件按目录锚点切出的一段及其扫描结果。 */
export class EpubScannedPiece {
  cut: EpubFileCut = new EpubFileCut();
  converted: EpubConvertResult = new EpubConvertResult();
}

/** spine 里一个文件的扫描结果；只依赖这个文件和指向它的目录条目，可以分到不同线程做。 */
export class EpubFileScan {
  /** 不在正文阅读顺序里、整个跳过的文件为假。 */
  included: boolean = true;
  /** 没有目录条目的片段独立成章时用的名字（文档 <title>）。 */
  fallbackTitle: string = '';
  pieces: EpubScannedPiece[] = [];
}

/** 一段连续的 spine 文件 [from, to)。 */
export class EpubSpineRange {
  from: number = 0;
  to: number = 0;
}

/**
 * 按 spine 顺序分章；EPUB 与 MOBI（拆成多个 HTML 文件后）共用。
 *
 * 分章只需要每个片段的标题、有没有文字和大致长度，导入时用 EpubHtmlConverter.planBody 轻量扫描，
 * 不转换正文：正文在阅读时按章转换，或由 LocalBookContentFill 在后台补齐。
 * 没有文字的片段（插图页、背景图页）照常完整转换，它们能不能成章要看图片能否解析，正文也很短。
 *
 * 分两步：scanFile 逐个文件读取、扫描（占了几乎全部时间），assemble 按顺序把片段拼成章节。
 * plan 在一个线程里边扫边拼；文件多的书由 EpubSpinePlanTask 把文件分给几个线程扫（scanRange），再用 combine 拼，
 * 两种走法结果相同。
 *
 * 在 TaskPool 里跑时 syncRead 为真、pause 什么也不做；退回主线程时异步读文件，pause 定时让出。
 */
export class EpubSpinePlanner {
  /** 主线程异步读文件时，同时预读的文件数。 */
  private static readonly READ_AHEAD: number = 4;
  /** 总字节数不到这么多的书一个线程扫：分线程的启动和传参比省下的时间还多。 */
  private static readonly PARALLEL_MIN_BYTES: number = 1536 * 1024;
  /** 有这么大的文件时也只用一个线程：扫描一个文件要占它好几倍的内存，几个线程同时扫大文件会内存不足闪退。 */
  private static readonly PARALLEL_MAX_FILE_BYTES: number = 4 * 1024 * 1024;

  static async plan(files: EpubSpineFile[], tocEntries: EpubTocEntry[], extractRoot: string, bookTitle: string,
    syncRead: boolean, pause: () => Promise<void>): Promise<EpubSpinePlan> {
    const tocByPath = EpubChapterPlanner.groupTocByPath(tocEntries);
    const planner = new EpubChapterPlanner(tocByPath.size > 0);
    const reads = new Map<number, Promise<string>>();
    const startRead = (index: number): void => {
      if (syncRead || index >= files.length || reads.has(index) || files[index].isImage ||
        !EpubSpinePlanner.included(files[index], tocByPath)) {
        return;
      }
      const read = LocalChapterContentLoader.readHtmlFile(files[index].path);
      // 预读失败在轮到这个文件时处理，这里先标记为已处理，避免未处理的拒绝。
      read.catch((): void => {});
      reads.set(index, read);
    };
    for (let index = 0; index < files.length; index++) {
      for (let ahead = index; ahead <= index + EpubSpinePlanner.READ_AHEAD; ahead++) startRead(ahead);
      const scan = await EpubSpinePlanner.scanFile(files[index], tocByPath, extractRoot, bookTitle,
        syncRead ? null : (reads.get(index) || null), pause);
      reads.delete(index);
      EpubSpinePlanner.assemble(planner, files[index], scan);
      await pause();
    }
    EpubHtmlConverter.clearAnchorIndex();
    return await EpubSpinePlanner.finish(planner, extractRoot, syncRead, pause);
  }

  /** 把 spine 按字节数均分成至多 count 段，供几个线程分头扫描；书小、有特大文件或不知道大小时返回空数组。 */
  static scanRanges(files: EpubSpineFile[], count: number): EpubSpineRange[] {
    let total = 0;
    for (const file of files) {
      if (file.isImage) continue;
      if (!(file.size >= 0) || file.size > EpubSpinePlanner.PARALLEL_MAX_FILE_BYTES) return [];
      total += file.size;
    }
    if (total < EpubSpinePlanner.PARALLEL_MIN_BYTES || count < 2) return [];
    const ranges: EpubSpineRange[] = [];
    let from = 0;
    let bytes = 0;
    for (let index = 0; index < files.length; index++) {
      if (!files[index].isImage) bytes += files[index].size;
      if (index < files.length - 1 && bytes < total * (ranges.length + 1) / count) continue;
      const range = new EpubSpineRange();
      range.from = from;
      range.to = index + 1;
      ranges.push(range);
      from = index + 1;
    }
    return ranges;
  }

  /** 后台线程里扫描一段文件，返回每个文件的扫描结果。 */
  static async scanRange(files: EpubSpineFile[], tocEntries: EpubTocEntry[], extractRoot: string,
    bookTitle: string): Promise<EpubFileScan[]> {
    const tocByPath = EpubChapterPlanner.groupTocByPath(tocEntries);
    const scans: EpubFileScan[] = [];
    for (const file of files) {
      scans.push(await EpubSpinePlanner.scanFile(file, tocByPath, extractRoot, bookTitle, null,
        (): Promise<void> => Promise.resolve()));
    }
    EpubHtmlConverter.clearAnchorIndex();
    return scans;
  }

  /** 后台线程里把各段的扫描结果拼成章节；scans 与 files 一一对应。 */
  static async combine(files: EpubSpineFile[], tocEntries: EpubTocEntry[], scans: EpubFileScan[],
    extractRoot: string): Promise<EpubSpinePlan> {
    if (scans.length !== files.length) throw new Error(`扫描结果不齐：${scans.length}/${files.length}`);
    const planner = new EpubChapterPlanner(EpubChapterPlanner.groupTocByPath(tocEntries).size > 0);
    for (let index = 0; index < files.length; index++) EpubSpinePlanner.assemble(planner, files[index], scans[index]);
    return await EpubSpinePlanner.finish(planner, extractRoot, true, (): Promise<void> => Promise.resolve());
  }

  /** linear="no" 的辅助内容（弹注、答案页）不在正文阅读顺序里，除非目录明确列出。 */
  private static included(file: EpubSpineFile, tocByPath: Map<string, EpubTocEntry[]>): boolean {
    return !file.nonLinear || (tocByPath.get(file.path) || []).length > 0;
  }

  /** read 为空时同步读文件。读取或扫描出错时保留已经扫好的片段。 */
  private static async scanFile(file: EpubSpineFile, tocByPath: Map<string, EpubTocEntry[]>, extractRoot: string,
    bookTitle: string, read: Promise<string> | null, pause: () => Promise<void>): Promise<EpubFileScan> {
    const scan = new EpubFileScan();
    const chapterPath = file.path;
    const entries = tocByPath.get(chapterPath) || [];
    if (!EpubSpinePlanner.included(file, tocByPath)) {
      scan.included = false;
      return scan;
    }
    if (file.isImage) {
      const image = new EpubScannedPiece();
      image.converted.content = ReaderImageMarker.create(chapterPath);
      image.converted.imagePaths = [chapterPath];
      if (entries.length > 0) {
        image.cut.title = entries[0].title;
        image.cut.volume = entries[0].volume;
        image.cut.isVolume = entries[0].isVolume;
      }
      scan.pieces.push(image);
      return scan;
    }
    try {
      const chapterHtml = EpubHtmlConverter.dropInlineData(read ? await read :
        LocalChapterContentLoader.readHtmlFileSync(chapterPath));
      const body = EpubHtmlConverter.bodyOf(chapterHtml);
      const documentTitle = EpubHtmlConverter.titleOf(chapterHtml);
      scan.fallbackTitle = documentTitle && documentTitle !== bookTitle ? documentTitle : '';
      let pageStyle: EpubPageStyle | null = null;
      for (const cut of EpubChapterPlanner.planFileCuts(body, entries)) {
        const piece = new EpubScannedPiece();
        piece.cut = cut;
        piece.converted = EpubHtmlConverter.planBody(body, cut.startId, cut.endId);
        if (!piece.converted.hasText) {
          if (!pageStyle) {
            pageStyle = await LocalChapterContentLoader.pageStyle(chapterHtml, chapterPath, extractRoot);
          }
          piece.converted = await LocalChapterContentLoader.convertBody(body, chapterPath, extractRoot,
            cut.startId, cut.endId, pageStyle);
        }
        scan.pieces.push(piece);
        await pause();
      }
    } catch (error) {
      console.warn('预解析 EPUB spine 内容失败:', chapterPath, error);
    }
    return scan;
  }

  /** 按 spine 顺序把一个文件的片段并进章节。 */
  private static assemble(planner: EpubChapterPlanner, file: EpubSpineFile, scan: EpubFileScan): void {
    if (!scan.included) return;
    planner.beginFile();
    for (const piece of scan.pieces) {
      planner.addPiece(file.path, piece.cut.startId, piece.cut.endId, piece.cut.title, piece.converted,
        scan.fallbackTitle, piece.cut.volume, piece.cut.isVolume);
    }
    planner.endFile();
  }

  private static async finish(planner: EpubChapterPlanner, extractRoot: string, syncRead: boolean,
    pause: () => Promise<void>): Promise<EpubSpinePlan> {
    const result = new EpubSpinePlan();
    if (!planner.isComicDominant()) {
      result.chapters = planner.chapters;
      return result;
    }
    // 漫画书整本一章，正文要齐：少数夹着文字、只做了轻量扫描的章节在这里补转换。
    const parts: string[] = [];
    const htmlFiles = new LocalHtmlFileCache();
    for (const chapter of planner.chapters) {
      const content = chapter.contentExact ? chapter.content : await LocalChapterContentLoader.loadSegments(
        extractRoot, EpubChapterPlanner.encodeVariable(chapter.segments), '', syncRead, htmlFiles);
      if (content.trim()) parts.push(content);
      await pause();
    }
    result.isComic = true;
    result.waterfall = parts.join('\n\n');
    return result;
  }
}
