import { ReaderImageReferences } from './ReaderImageReferences';
import { ReaderCacheCoordinator } from './ReaderCacheCoordinator';
import { ReaderImageCache } from './ReaderImageCache';
import { Book, BookChapter, BookSource, SearchBook, ReaderActionMarker, BookUrlResolver, BookTypeSupport, SourceEngineHost } from '@legado/sourceengine';
import { AudioDownloadTask, AudioOfflineStore } from './AudioOfflineStore';
import { AudioOfflinePolicy } from './AudioOfflinePolicy';
import { AudioUrlResolver } from './AudioUrlResolver';
import { appDb } from '../../model/data/AppDatabase';
import { WebBookService } from './WebBookService';
import { SearchCoordinator } from './SearchCoordinator';
import { CoverUrlNormalizer } from '../../utils/CoverUrlNormalizer';
import { LocalChapterContentLoader } from './LocalChapterContentLoader';
import { BookSourceInteractionPostProcessor } from './BookSourceInteractionPostProcessor';
import { ReaderOpenTrace } from '../../utils/ReaderOpenTrace';
import { ReaderImageMarker } from './ReaderImageMarker';
import { ReaderCacheBudget } from './ReaderCacheBudget';
import { ReaderImageRequest, ReaderImageScheduler } from './ReaderImageScheduler';
import { ReaderImageResults } from './ReaderImageResults';
import { BookChapterUpdate } from './BookChapterUpdate';

class ReaderChapterPreloadTask {
  cancelled: boolean = false;
  /** 已被当前页或相邻翻页画面接管，关闭预缓存不能打断阅读。 */
  required: boolean = false;
}

export class ReadBookEngine {
  private static inst: ReadBookEngine | null = null;
  private webBook: WebBookService;

  book: Book | null = null;
  source: BookSource | null = null;
  chapters: BookChapter[] = [];
  curIdx: number = 0;
  curPos: number = 0;
  content: string = '';
  isLoading: boolean = false;
  /** Background shelf refresh assigns one timestamp to all books in the batch. */
  chapterUpdateBatchTime: number = 0;
  /**
   * 书架检查更新的后台引擎：目录刷新写库前合并库里最新的阅读进度与书架状态。它拿的是取书那一刻的快照，
   * 检查一本书要几秒到一分钟，用户这时可能正在读这本书，整行写回会把读完退出时存下的进度改回去。
   */
  private keepStoredReadingState: boolean = false;
  lastCacheError: string = '';
  /** 有声书下载：用户同意过用移动网络。书架任务与边听边下各用自己的后台引擎，互不影响。 */
  audioAllowCellular: boolean = false;
  /** 有声书下载：边听边下发起，下载的章节听过后可自动删除。 */
  audioAuto: boolean = false;
  /** 下载中各章已收到的字节数，通知栏显示进度用。 */
  audioProgress: Map<number, number> = new Map();
  /** 正在等网络恢复（离开 Wi-Fi 或断网）。 */
  audioWaitingNetwork: boolean = false;
  /** 不支持离线的章数（受保护、直播流），缓存结束的提示里单独说明。 */
  audioUnsupportedCount: number = 0;
  /** 取音频地址排队进行：并发下载时书源请求仍一章一章发，网页解析宿主也只有一个。 */
  private audioResolveChain: Promise<void> = Promise.resolve();

  private chapterCache: Map<number, string> = new Map();
  /** 最近一次联网取这一章失败的原因（书源报的错），取到内容后清掉。听书页据此说明取不到音频地址的原因。 */
  private contentErrors: Map<number, string> = new Map();
  private chapterLoading: Map<number, Promise<string>> = new Map();
  /** 正在加载的章节由谁取消；发起方取消后，后来的调用方不能共用这个会返回空串的任务。 */
  private chapterLoadingCancel: Map<number, (() => boolean) | null> = new Map();
  private static readonly MIN_CHAPTER_CACHE: number = 7;
  private preloadGeneration: number = 0;
  private preloadForwardCount: number = 0;
  private preloadBackwardCount: number = 0;
  private chapterPreloads: Map<number, ReaderChapterPreloadTask> = new Map();
  private bookGeneration: number = 0;
  /** 正在进行的目录刷新：同一本书、同样参数的重复调用共用这一次，不并发解析、不并发删表重插。 */
  private tocRefreshTask: Promise<void> | null = null;
  private tocRefreshKey: string = '';
  /** 最近一次目录刷新没取到章节时的原因；取到了或还没刷新过为空。抛错的失败由调用方自己接住。 */
  lastTocRefreshError: string = '';
  /** 目录刷新把书签/划线挪到新序号时加一；阅读页据此重读，不必每次刷新都重读。 */
  chapterMarksRevision: number = 0;
  private sourceInteractionIdentity: string = '';
  private openBookTask: Promise<void> | null = null;
  private openBookTaskUrl: string = '';
  private prewarmTask: Promise<void> | null = null;
  private prewarmTaskUrl: string = '';
  private sourceLoadedAt: number = 0;
  private sourceLoadedOrigin: string = '';
  private static readonly SOURCE_INTERACTION_IDENTITY_KEY: string = '__readerSourceInteractionIdentity';
  private static readonly SOURCE_RECHECK_INTERVAL_MS: number = 5000;
  /** 阅读页用的共享实例；只有它的当前章能占用前台图片名额，书架缓存等后台实例一律排在后面。 */
  private foregroundReader: boolean = false;
  /** 阅读页处在漫画模式：正文先带着待加载图片返回，图片在后台逐张补齐（见 ReaderImageResults）。 */
  private readerImagesDeferred: boolean = false;
  /** 关闭渐进模式（离开阅读页、切到文字模式）时加一，作废还没处理完的后台图片。 */
  private deferredImageGeneration: number = 0;
  /** 渐进加载中、等图片补完再写缓存的各章正文；刷新本章后旧版本补完也不再写入。 */
  private deferredChapterTexts: Map<number, Promise<string>> = new Map();

  private constructor(webBook: WebBookService = new WebBookService()) {
    // 只有阅读页的共享实例能让原生书源弹出验证网页；书架检查更新、缓存下载、后台朗读的实例改走「去验证」。
    this.webBook = webBook.setSourceInteraction((): boolean => this.foregroundReader);
  }

  static get(): ReadBookEngine {
    if (!ReadBookEngine.inst) {
      ReadBookEngine.inst = new ReadBookEngine();
      ReadBookEngine.inst.foregroundReader = true;
      // Page visibility and background speech register their own lifetime in ReaderCacheCoordinator.
    }
    return ReadBookEngine.inst;
  }

  static createBackgroundWorker(): ReadBookEngine {
    return new ReadBookEngine();
  }

  /** 书架检查更新用：目录分页有一页没取到就整本算失败，保留库里原目录，不拿半截目录覆盖。 */
  static createShelfRefreshWorker(): ReadBookEngine {
    const engine = new ReadBookEngine(new WebBookService(null, false, true));
    engine.keepStoredReadingState = true;
    return engine;
  }

  /**
   * Copies the shared session for `bookUrl` into a private engine. A reader that left the route stack but keeps
   * reading aloud uses it so that opening another book on the shared engine cannot take its chapters away.
   * Returns null when the shared engine already belongs to another book or is still opening.
   */
  static forkSession(bookUrl: string): ReadBookEngine | null {
    const live = ReadBookEngine.inst;
    if (!live || !bookUrl || live.book?.bookUrl !== bookUrl || live.chapters.length === 0) return null;
    const fork = new ReadBookEngine();
    fork.book = live.book;
    fork.source = live.source;
    fork.chapters = [...live.chapters];
    fork.curIdx = live.curIdx;
    fork.curPos = live.curPos;
    fork.content = live.content;
    fork.chapterCache = new Map(live.chapterCache);
    fork.sourceInteractionIdentity = live.sourceInteractionIdentity;
    fork.sourceLoadedAt = live.sourceLoadedAt;
    fork.sourceLoadedOrigin = live.sourceLoadedOrigin;
    return fork;
  }

  async openBook(book: Book, sourceHint: BookSource | null = null): Promise<void> {
    if (book.origin === 'local' && (book.type === 4 || book.getVariable('localFormat') === 'pdf')) {
      throw new Error('PDF 请使用 PDF 阅读器打开');
    }
    if (this.openBookTask && this.openBookTaskUrl === book.bookUrl) {
      ReaderOpenTrace.mark(book.bookUrl, 'engine-open-await-existing');
      await this.openBookTask;
      if (this.book?.bookUrl === book.bookUrl) this.applyLatestBookState(book);
      return;
    }
    if (this.canReuseBookSession(book) && await this.storedCatalogMatchesSession(book.bookUrl)) {
      await this.reuseBookSession(book, sourceHint);
      ReaderOpenTrace.mark(book.bookUrl, 'engine-session-reused',
        `chapters=${this.chapters.length} memory=${this.chapterCache.size}`);
      return;
    }

    const task = this.openBookFresh(book, sourceHint);
    this.openBookTask = task;
    this.openBookTaskUrl = book.bookUrl;
    try {
      await task;
    } finally {
      if (this.openBookTask === task) {
        this.openBookTask = null;
        this.openBookTaskUrl = '';
      }
    }
  }

  /** Starts the database/source/chapter/current-content path while the shelf animation is still running. */
  async prewarmOpen(bookUrl: string, bookHint: Book | null = null): Promise<void> {
    if (!bookUrl) return;
    if (this.prewarmTask && this.prewarmTaskUrl === bookUrl) {
      await this.prewarmTask;
      return;
    }
    const task = this.prewarmOpenInternal(bookUrl, bookHint);
    this.prewarmTask = task;
    this.prewarmTaskUrl = bookUrl;
    try {
      await task;
    } finally {
      if (this.prewarmTask === task) {
        this.prewarmTask = null;
        this.prewarmTaskUrl = '';
      }
    }
  }

  private async prewarmOpenInternal(bookUrl: string, bookHint: Book | null): Promise<void> {
    try {
      ReaderOpenTrace.mark(bookUrl, 'prewarm-start');
      const preparedBook = bookHint?.bookUrl === bookUrl ? bookHint :
        await appDb.getBook(bookUrl);
      if (!preparedBook) return;
      if (preparedBook.origin === 'local' &&
        (preparedBook.type === 4 || preparedBook.getVariable('localFormat') === 'pdf')) return;
      const preparedSource = preparedBook.origin && preparedBook.origin !== 'local' ?
        await appDb.getBookSource(preparedBook.origin) : null;
      await this.openBook(preparedBook, preparedSource);
      if (this.book?.bookUrl !== bookUrl || this.chapters.length === 0) return;
      const chapterIndex = Math.max(0, Math.min(preparedBook.durChapterIndex, this.chapters.length - 1));
      await this.peekContent(chapterIndex);
      ReaderOpenTrace.mark(bookUrl, 'prewarm-content-ready', `chapter=${chapterIndex}`);
    } catch (error) {
      // Prewarming is opportunistic. The reader page keeps the authoritative retry/error handling path.
      console.warn('[ReaderOpen] prewarm failed:', error);
    }
  }

  getPreparedBook(bookUrl: string): Book | null {
    return this.book?.bookUrl === bookUrl ? this.book : null;
  }

  getPreparedSource(bookUrl: string, origin: string): BookSource | null {
    if (this.book?.bookUrl !== bookUrl || !this.source || this.source.bookSourceUrl !== origin) return null;
    return this.source;
  }

  /**
   * 本地书重新解析（换目录规则、换字符编码、解析器升级）后章节和正文整体换新。
   * 共享实例里留着的这本书的会话必须丢掉，否则 openBook 会直接复用旧目录和旧正文，要重启应用才看得到新结果。
   */
  static discardSession(bookUrl: string): void {
    const live = ReadBookEngine.inst;
    if (!live || !bookUrl || live.book?.bookUrl !== bookUrl) return;
    live.bookGeneration++;
    live.clearCurrentBookMemoryCache();
    live.chapters = [];
  }

  private canReuseBookSession(book: Book): boolean {
    return !!book.bookUrl && this.book?.bookUrl === book.bookUrl && this.chapters.length > 0;
  }

  /**
   * 书架刷新等后台任务用各自的引擎实例把库里的目录换新，碰不到这里保留的会话。
   * 章数对不上就不复用，按库里的目录重新打开；临时的通用目录本来就不落库，不参与比较。
   */
  private async storedCatalogMatchesSession(bookUrl: string): Promise<boolean> {
    try {
      const storedCount = await appDb.getBookChapterCount(bookUrl);
      if (storedCount <= 0 || storedCount === this.chapters.length) return true;
      return this.chapters.some((chapter: BookChapter): boolean =>
        BookUrlResolver.getVariableJson(chapter.variable, WebBookService.GENERIC_TOC_FALLBACK_KEY) === 'true');
    } catch (e) {
      console.warn('[RE] compare stored catalog failed:', e);
      return true;
    }
  }

  private async reuseBookSession(book: Book, sourceHint: BookSource | null): Promise<void> {
    // Merge durable state before source initialization can write the retained Book back to the database.
    this.applyLatestBookState(book);
    if (book.origin && book.origin !== 'local') {
      const latestSource = sourceHint?.bookSourceUrl === book.origin ? sourceHint :
        await appDb.getBookSource(book.origin);
      if (latestSource) {
        this.source = latestSource;
        this.sourceLoadedAt = Date.now();
        this.sourceLoadedOrigin = book.origin;
        await this.initializeSourceInteractionIdentity(this.bookGeneration, this.book);
      }
    }
    // External writers (shelf background caching, cache-range tasks) commit chapter content with
    // their own engine instances and never touch this retained session. Without a re-sync the
    // catalog's "已缓存" badges keep showing the state captured when this session was opened.
    await this.syncChapterCacheDates();
  }

  private applyLatestBookState(book: Book): void {
    this.curIdx = book.durChapterIndex;
    this.curPos = book.durChapterPos;
    if (!this.book || this.book.bookUrl !== book.bookUrl) return;
    this.book.durChapterIndex = book.durChapterIndex;
    this.book.durChapterPos = book.durChapterPos;
    this.book.durChapterTitle = book.durChapterTitle;
    this.book.durChapterTime = book.durChapterTime;
    if (book.totalChapterNum > 0) this.book.totalChapterNum = book.totalChapterNum;
    // Keeping a trial read updates a different Book instance on the detail page. The retained engine must
    // adopt that shelf state as well as progress before any reader/player uses it for a full-record save.
    this.book.pendingAddToShelf = book.pendingAddToShelf;
    this.book.shelfModifiedTime = book.shelfModifiedTime;
    this.book.confirmedChapterUpdateTime = book.confirmedChapterUpdateTime;
    this.book.isPrivate = book.isPrivate;
    // Page position alone is insufficient: V2 restores from the durable character offset stored in variable.
    // A retained engine session must not keep an older variable snapshot and reinterpret a saved last page as
    // page one when the reader is opened again from the retained bookshelf route.
    this.book.replaceVariable(book.variable);
  }

  private async openBookFresh(book: Book, sourceHint: BookSource | null): Promise<void> {
    const generation = ++this.bookGeneration;
    console.log('[RE] openBook:', book.name, 'origin:', book.origin);
    ReaderOpenTrace.mark(book.bookUrl, 'engine-open-start');
    this.book = book;
    this.curIdx = book.durChapterIndex;
    this.curPos = book.durChapterPos;
    this.content = '';
    this.chapterCache.clear();
    this.contentErrors.clear();
    this.chapterLoading.clear();
    this.preloadGeneration++;
    this.cancelChapterPreloads();
    this.source = null;
    this.sourceLoadedAt = 0;
    this.sourceLoadedOrigin = '';

    if (book.origin && book.origin !== 'local') {
      const source = sourceHint?.bookSourceUrl === book.origin ? sourceHint : await appDb.getBookSource(book.origin);
      if (!this.isCurrentBookSession(generation, book.bookUrl)) return;
      this.source = source;
      this.sourceLoadedAt = Date.now();
      this.sourceLoadedOrigin = book.origin;
      console.log('[RE] source loaded:', this.source ? this.source.bookSourceName : 'none');
      ReaderOpenTrace.mark(book.bookUrl, 'source-ready', sourceHint === source ? 'reused=true' : 'reused=false');
    }

    await this.initializeSourceInteractionIdentity(generation, book);
    if (!this.isCurrentBookSession(generation, book.bookUrl)) return;

    const cachedChapters = await appDb.getBookChapters(book.bookUrl);
    if (!this.isCurrentBookSession(generation, book.bookUrl)) return;
    this.chapters = cachedChapters;
    if (book.totalChapterNum <= 0 && cachedChapters.length > 0) {
      book.totalChapterNum = cachedChapters.length;
    }
    console.log('[RE] cached chapters:', this.chapters.length);
    ReaderOpenTrace.mark(book.bookUrl, 'chapters-ready', `count=${this.chapters.length}`);

    // 检查缓存章节是否有未解析的变量（旧版本残留）
    const hasBrokenUrls = book.origin !== 'local' && this.chapters.some(c => this.isBrokenChapterUrl(c.url));
    if (hasBrokenUrls) {
      // 旧目录先留着：refreshToc 只在取到新目录后才替换。断网时继续用旧目录，已缓存的正文按章节序号照常读出。
      console.log('[RE] 检测到过期缓存，重新获取目录');
      try {
        await this.refreshToc(generation, true);
      } catch (e) {
        console.warn('[RE] refresh stale toc failed, keep cached chapters:', this.chapters.length, e);
      }
    } else if (this.chapters.length === 0 && this.source && book.origin !== 'local') {
      console.log('[RE] no valid chapters, refreshing toc...');
      await this.refreshToc(generation);
    }
    ReaderOpenTrace.mark(book.bookUrl, 'engine-open-ready', `chapters=${this.chapters.length}`);
  }

  /** staleCatalog：现有目录已知不可用（坏链接），和没有目录一样允许通用目录兜底。 */
  async refreshToc(expectedGeneration: number = this.bookGeneration, staleCatalog: boolean = false): Promise<void> {
    if (!this.book || !this.source) return;
    const key = `${expectedGeneration}|${this.book.bookUrl}|${staleCatalog ? 1 : 0}`;
    if (this.tocRefreshTask && this.tocRefreshKey === key) return this.tocRefreshTask;
    this.lastTocRefreshError = '';
    const task = this.runRefreshToc(expectedGeneration, staleCatalog);
    this.tocRefreshTask = task;
    this.tocRefreshKey = key;
    try {
      await task;
    } finally {
      if (this.tocRefreshTask === task) {
        this.tocRefreshTask = null;
        this.tocRefreshKey = '';
      }
    }
  }

  private async runRefreshToc(expectedGeneration: number, staleCatalog: boolean): Promise<void> {
    if (!this.book || !this.source) return;
    const sessionBook = this.book;
    const sessionSource = this.source;
    const sessionBookUrl = sessionBook.bookUrl;
    const baseVariable = sessionBook.variable;
    console.log('[RE] refreshToc start');
    this.isLoading = true;
    try {
      const oldBook = sessionBook;
      const oldTocUrl = oldBook.tocUrl;
      const oldLatestChapter = oldBook.latestChapterTitle;
      const previousChapters = this.chapters.slice();
      const oldCoverUrl = oldBook.coverUrl;
      const canReuseResolvedInfo = !!oldBook.tocUrl && oldBook.lastCheckTime > 0 &&
        Date.now() - oldBook.lastCheckTime < 2 * 60 * 1000;
      if (!canReuseResolvedInfo) {
        const infoBook = await this.webBook.getBookInfo(sessionSource, sessionBook);
        if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
        this.book = infoBook;
        this.book.lastCheckTime = Date.now();
        this.book.coverUrl = CoverUrlNormalizer.prefer(oldCoverUrl, this.book.coverUrl);
        this.preserveReadingState(this.book, oldBook);
        console.log('[RE] getBookInfo done');
      } else {
        console.log('[RE] reuse recently resolved book info');
      }
      if (!this.book.tocUrl && oldTocUrl) {
        this.book.tocUrl = oldTocUrl;
      }

      const resolvedBook = this.book;
      if (!resolvedBook || !this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
      const allowGenericFallback = staleCatalog || this.chapters.length === 0;
      let chapters = await this.webBook.getChapterList(sessionSource, resolvedBook, 0, allowGenericFallback);
      if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
      if (chapters.length === 0) {
        const recoveredBook = await this.tryRecoverStaleBookAddress(sessionSource, resolvedBook,
          expectedGeneration, sessionBookUrl);
        if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
        if (recoveredBook) {
          this.book = recoveredBook;
          chapters = await this.webBook.getChapterList(sessionSource, recoveredBook, 0, allowGenericFallback);
          if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
        }
      }
      console.log('[RE] getChapterList done, count:', chapters.length);
      if (chapters.length > 0) {
        const targetBook = this.book;
        const temporaryFallback = chapters.some((chapter: BookChapter): boolean =>
          BookUrlResolver.getVariableJson(chapter.variable,
            WebBookService.GENERIC_TOC_FALLBACK_KEY) === 'true');
        this.chapters = chapters;
        this.chapterCache.clear();
        this.chapterLoading.clear();
        targetBook.totalChapterNum = chapters.length;
        targetBook.latestChapterTitle = chapters[chapters.length - 1].title;
        if (temporaryFallback) {
          console.warn('[RE] using temporary generic catalog; skip persistent catalog replacement');
        } else if (BookChapterUpdate.sameStoredCatalog(previousChapters, chapters)) {
          // 目录原样未变：不删表重插，只补回缓存标记并保存书籍信息。
          await this.syncChapterCacheDates(expectedGeneration, sessionBookUrl);
          if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
          await this.saveRefreshedBook(targetBook, baseVariable);
        } else {
          if (!staleCatalog && BookChapterUpdate.hasNewChapters(previousChapters, chapters)) {
            targetBook.confirmedChapterUpdateTime = Math.max(targetBook.confirmedChapterUpdateTime,
              this.chapterUpdateBatchTime || Date.now());
            await appDb.recordBookChapterUpdate(targetBook.bookUrl, targetBook.confirmedChapterUpdateTime);
            if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
          }
          await this.saveRefreshedBook(targetBook, baseVariable);
          // 变量已和库里的合并过，后面再存一次要以这份为准：还拿旧的比，期间改掉或清掉的变量会被写回来。
          const savedVariable = targetBook.variable || '';
          if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
          await appDb.deleteBookChapters(targetBook.bookUrl);
          if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
          await appDb.insertBookChapters(chapters);
          // 正文按序号存：目录前面增删几章后要跟着挪，否则第 N 章读到的是旧目录第 N 章的正文。
          try {
            await appDb.realignCachedChapterContents(targetBook.bookUrl, chapters);
          } catch (e) {
            console.warn('[RE] realign cached chapters failed, drop them:', e);
            // 删也失败时读正文那一步还会按章节地址核对，不会配错章。
            await appDb.deleteBookCachedContent(targetBook.bookUrl).catch((err: Error): void => {
              console.warn('[RE] drop cached chapters failed:', err);
            });
          }
          // 书签、划线同样按序号存；离线音频在 syncChapterCacheDates 里按地址/章名对位。
          try {
            if (await appDb.realignChapterMarks(targetBook.bookUrl, previousChapters, chapters)) {
              this.chapterMarksRevision++;
            }
          } catch (e) {
            console.warn('[RE] realign bookmarks/annotations failed:', e);
          }
          if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
          await this.syncChapterCacheDates(expectedGeneration, sessionBookUrl);
          if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return;
          await this.saveRefreshedBook(targetBook, savedVariable);
        }
      } else {
        this.book.latestChapterTitle = this.book.latestChapterTitle || oldLatestChapter;
        this.book.tocUrl = this.book.tocUrl || oldTocUrl;
        this.lastTocRefreshError = SourceEngineHost.getError(sessionSource) || '没有取到目录';
        console.warn('[RE] refreshToc returned no chapters, keep existing chapters:', this.chapters.length);
      }
    } finally {
      if (this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) {
        this.isLoading = false;
      }
    }
  }

  private isCurrentBookSession(generation: number, bookUrl: string): boolean {
    return generation === this.bookGeneration && !!this.book && this.book.bookUrl === bookUrl;
  }

  /**
   * Imported sources sometimes move their detail endpoint while books already on the shelf retain
   * the old URL. If both the current detail/catalog attempt and the cached catalog URL fail, search
   * the same source for an exact title match and use its current detail URL as the catalog entry.
   * Keep the shelf bookUrl unchanged so reading progress, bookmarks and caches retain their identity.
   */
  private async tryRecoverStaleBookAddress(source: BookSource, staleBook: Book,
    expectedGeneration: number, sessionBookUrl: string): Promise<Book | null> {
    const keyword = (staleBook.name || '').trim();
    if (!keyword || !this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return null;

    try {
      const coordinator = new SearchCoordinator(1);
      const results = await coordinator.search(keyword, () => {}, {
        exactMatch: true,
        targetSources: [source],
        maxResultsPerSource: 10,
        maxTotalResults: 10,
        stopAfterResults: 10
      });
      console.info('[RE] stale source recovery search:', results.length,
        coordinator.getLastFailureReason());
      if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return null;
      const candidate = this.selectRecoveryCandidate(results, staleBook);
      if (!candidate || !candidate.bookUrl || candidate.bookUrl === sessionBookUrl) return null;

      const probe = this.buildRecoveryProbe(candidate, staleBook);
      const resolved = await this.webBook.getBookInfo(source, probe);
      if (!this.isCurrentBookSession(expectedGeneration, sessionBookUrl)) return null;
      const currentDetailUrl = resolved.bookUrl || candidate.bookUrl;
      this.preserveReadingState(resolved, staleBook);
      resolved.tocUrl = resolved.tocUrl || candidate.tocUrl || currentDetailUrl;
      resolved.coverUrl = CoverUrlNormalizer.prefer(staleBook.coverUrl, resolved.coverUrl);
      console.info('[RE] recovered stale source address:', sessionBookUrl, '->', currentDetailUrl);
      return resolved;
    } catch (error) {
      console.warn('[RE] stale source address recovery failed:', error);
      return null;
    }
  }

  private selectRecoveryCandidate(results: SearchBook[], staleBook: Book): SearchBook | null {
    const expectedName = this.normalizeBookIdentity(staleBook.name);
    const expectedAuthor = this.normalizeBookIdentity(staleBook.author);
    let titleMatch: SearchBook | null = null;
    let authorlessMatch: SearchBook | null = null;
    for (const candidate of results) {
      if (this.normalizeBookIdentity(candidate.name) !== expectedName) continue;
      if (!titleMatch) titleMatch = candidate;
      const candidateAuthor = this.normalizeBookIdentity(candidate.author);
      if (!expectedAuthor) return candidate;
      if (candidateAuthor === expectedAuthor) return candidate;
      if (!candidateAuthor && !authorlessMatch) authorlessMatch = candidate;
    }
    return expectedAuthor ? authorlessMatch : titleMatch;
  }

  private normalizeBookIdentity(value: string): string {
    return (value || '').trim().toLowerCase()
      .replace(/[\u200B-\u200D\uFEFF]/g, '')
      .replace(/\s+/g, '')
      .replace(/[《》【】\[\]（）()「」『』"“”'‘’.,，。:：;；!！?？、·_\-]/g, '');
  }

  private buildRecoveryProbe(candidate: SearchBook, staleBook: Book): Book {
    const probe = new Book();
    probe.bookUrl = candidate.bookUrl;
    probe.tocUrl = candidate.tocUrl;
    probe.origin = staleBook.origin;
    probe.originName = candidate.originName || staleBook.originName;
    probe.name = candidate.name || staleBook.name;
    probe.author = candidate.author || staleBook.author;
    probe.kind = candidate.kind || staleBook.kind;
    probe.coverUrl = CoverUrlNormalizer.prefer(staleBook.coverUrl, candidate.coverUrl);
    probe.customCoverUrl = staleBook.customCoverUrl;
    probe.intro = candidate.intro || staleBook.intro;
    probe.customIntro = staleBook.customIntro;
    probe.customTag = staleBook.customTag;
    probe.type = candidate.type || staleBook.type;
    probe.group = staleBook.group;
    probe.isPinned = staleBook.isPinned;
    probe.pendingAddToShelf = staleBook.pendingAddToShelf;
    probe.isPrivate = staleBook.isPrivate;
    probe.shelfModifiedTime = staleBook.shelfModifiedTime;
    probe.latestChapterTitle = candidate.latestChapterTitle || staleBook.latestChapterTitle;
    probe.updateTime = staleBook.updateTime;
    probe.wordCount = candidate.wordCount || staleBook.wordCount;
    probe.canUpdate = staleBook.canUpdate;
    probe.order = staleBook.order;
    probe.originOrder = staleBook.originOrder;
    probe.variable = candidate.variable || staleBook.variable;
    probe.readConfig = staleBook.readConfig;
    probe.syncTime = staleBook.syncTime;
    return probe;
  }

  /**
   * 目录刷新后写书。书架检查的后台引擎先读库里这本书，阅读进度、分组置顶、自定义封面简介等用户这期间可能改过的
   * 以库里为准；variable 三方合并：刷新改过的键（书源规则写的变量）用刷新的，其余用库里的（阅读位置、书架角标）。
   * 库里已经没有这本书（检查期间被删）就不写。
   */
  private async saveRefreshedBook(target: Book, baseVariable: string): Promise<void> {
    if (!this.keepStoredReadingState) {
      await appDb.updateBook(target);
      return;
    }
    const stored = await appDb.getBook(target.bookUrl);
    if (!stored) return;
    target.group = stored.group;
    target.isPinned = stored.isPinned;
    target.pendingAddToShelf = stored.pendingAddToShelf;
    target.isPrivate = stored.isPrivate;
    target.shelfModifiedTime = stored.shelfModifiedTime;
    target.confirmedChapterUpdateTime = Math.max(target.confirmedChapterUpdateTime, stored.confirmedChapterUpdateTime);
    target.order = stored.order;
    target.originOrder = stored.originOrder;
    target.durChapterIndex = stored.durChapterIndex;
    target.durChapterPos = stored.durChapterPos;
    target.durChapterTitle = stored.durChapterTitle;
    target.durChapterTime = stored.durChapterTime;
    target.readConfig = stored.readConfig;
    target.syncTime = stored.syncTime;
    target.customCoverUrl = stored.customCoverUrl;
    target.customIntro = stored.customIntro;
    target.customTag = stored.customTag;
    target.canUpdate = stored.canUpdate;
    target.replaceVariable(ReadBookEngine.mergeVariables(baseVariable, target.variable, stored.variable));
    await appDb.updateBook(target);
  }

  /**
   * base 是刷新开始时的 variable：refreshed 里新增或改了值的键盖到 stored 上。刷新里不见了的键不跟着删，
   * 万一哪条路径返回的书没带上原有变量，删键会连阅读位置一起删掉。
   */
  static mergeVariables(base: string, refreshed: string, stored: string): string {
    const parse = (raw: string): Record<string, Object> => {
      try {
        const value = JSON.parse(raw || '{}') as Object;
        return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, Object> : {};
      } catch (e) {
        return {};
      }
    };
    const before = parse(base);
    const after = parse(refreshed);
    const result = parse(stored);
    const same = (a: Object | undefined, b: Object | undefined): boolean => JSON.stringify(a) === JSON.stringify(b);
    for (const key of Object.keys(after)) {
      if (!same(after[key], before[key])) result[key] = after[key];
    }
    return JSON.stringify(result);
  }

  private preserveReadingState(target: Book, source: Book): void {
    target.bookUrl = source.bookUrl;
    target.origin = target.origin || source.origin;
    target.originName = target.originName || source.originName;
    target.group = source.group;
    target.isPinned = source.isPinned;
    target.pendingAddToShelf = source.pendingAddToShelf;
    target.isPrivate = source.isPrivate;
    target.shelfModifiedTime = source.shelfModifiedTime;
    target.confirmedChapterUpdateTime = source.confirmedChapterUpdateTime;
    target.updateTime = source.updateTime || target.updateTime;
    target.order = source.order;
    target.originOrder = source.originOrder;
    target.durChapterIndex = source.durChapterIndex;
    target.durChapterPos = source.durChapterPos;
    target.durChapterTitle = source.durChapterTitle;
    target.durChapterTime = source.durChapterTime;
    target.readConfig = source.readConfig;
    target.syncTime = source.syncTime;
    this.preserveVariableTime(target, source, 'lastReadTime');
  }

  private preserveVariableTime(target: Book, source: Book, key: string): void {
    const sourceTime = this.parsePositiveTime(source.getVariable(key));
    const targetTime = this.parsePositiveTime(target.getVariable(key));
    if (sourceTime > targetTime) {
      target.putVariable(key, `${sourceTime}`);
    }
  }

  private parsePositiveTime(value: string): number {
    const time = Number(value);
    return time > 0 ? time : 0;
  }

  private isBrokenChapterUrl(url: string): boolean {
    if (!url) return true;
    if (url.includes('@get:') || url.includes('{{')) return true;
    if (url.includes('@js:') || url.includes('java.')) return true;
    if (url.startsWith('data:')) return false;
    if (!url.startsWith('http://') && !url.startsWith('https://')) return true;
    return /https?:\/\/[^/]+\/{2,}/.test(url);
  }

  async loadContent(idx: number, shouldCancel: (() => boolean) | null = null): Promise<string> {
    if (idx < 0 || idx >= this.chapters.length || !this.book) return '';

    this.curIdx = idx;
    this.preloadGeneration++;
    this.requireChapterPreload(idx);
    this.trimChapterPreloads();
    return await this.fetchContent(idx, shouldCancel);
  }

  async peekContent(idx: number): Promise<string> {
    if (idx < 0 || idx >= this.chapters.length || !this.book) return '';

    this.requireChapterPreload(idx);
    return await this.fetchContent(idx);
  }

  getCachedContent(idx: number): string {
    if (idx < 0 || idx >= this.chapters.length) return '';

    return this.chapterCache.get(idx) || '';
  }

  async reloadContent(idx: number, shouldCancel: (() => boolean) | null = null): Promise<string> {
    if (idx < 0 || idx >= this.chapters.length || !this.book) return '';

    this.curIdx = idx;
    if (this.book.origin === 'local') {
      this.chapterCache.delete(idx);
      this.chapterLoading.delete(idx);
      return await this.fetchContent(idx, shouldCancel);
    }
    this.chapterCache.delete(idx);
    this.chapterLoading.delete(idx);
    this.deferredChapterTexts.delete(idx);
    await appDb.deleteCachedChapterContent(this.book.bookUrl, idx);
    const chapter = this.chapters[idx];
    if (chapter) {
      chapter.cacheDate = 0;
    }
    return await this.fetchContent(idx, shouldCancel);
  }

  /** background 为 true 时（缓存全文、手动缓存）本章图片始终排在阅读用的请求后面。 */
  private async fetchContent(idx: number, shouldCancel: (() => boolean) | null = null,
    background: boolean = false): Promise<string> {
    if (idx < 0 || idx >= this.chapters.length || !this.book) return '';
    if (shouldCancel && shouldCancel()) return '';

    if (this.chapterCache.has(idx)) {
      const memoryContent = ReaderImageCache.normalize(this.chapterCache.get(idx)!);
      // 只在本地图片被清理、或待加载结果已作废时重取。带失败标记的章节照旧留在内存里，
      // 否则一张永久失败的图会让这一章每次预加载、翻回都重新联网。
      if (!ReaderImageCache.filesPresent(memoryContent) || !ReaderImageResults.available(memoryContent)) {
        this.chapterCache.delete(idx);
        return await this.fetchContent(idx, shouldCancel, background);
      }
      ReaderImageCache.touchText(memoryContent);
      this.chapterCache.delete(idx);
      this.chapterCache.set(idx, memoryContent);
      ReaderOpenTrace.mark(this.book.bookUrl, 'content-memory-hit', `chapter=${idx}`);
      return memoryContent;
    }
    const pending = this.chapterLoading.get(idx);
    if (pending) {
      const pendingCancel = this.chapterLoadingCancel.get(idx) || null;
      if (!pendingCancel || !pendingCancel()) {
        const text = await pending;
        if (text || !pendingCancel || !pendingCancel() || (shouldCancel && shouldCancel())) return text;
        // 共用的任务被发起方中途取消而返回空串，本调用方仍需要这一章，重新发起。
        return await this.fetchContent(idx, shouldCancel, background);
      }
    }

    const releaseBook = ReaderCacheCoordinator.retainBook(this.book.bookUrl);
    const task = this.fetchContentUncached(idx, shouldCancel, background);
    this.chapterLoading.set(idx, task);
    this.chapterLoadingCancel.set(idx, shouldCancel);
    try {
      return await task;
    } finally {
      releaseBook();
      if (this.chapterLoading.get(idx) === task) {
        this.chapterLoading.delete(idx);
        this.chapterLoadingCancel.delete(idx);
      }
    }
  }

  private async fetchContentUncached(idx: number, shouldCancel: (() => boolean) | null = null,
    background: boolean = false): Promise<string> {
    if (idx < 0 || idx >= this.chapters.length || !this.book) return '';
    if (shouldCancel && shouldCancel()) return '';
    const generation = this.bookGeneration;
    const sessionBook = this.book;
    const sessionBookUrl = sessionBook.bookUrl;
    const chapter = this.chapters[idx];
    // “正文下一页”翻到下一章就停，见 WebBookService.getContent。
    const nextChapterUrl = this.chapters[idx + 1]?.url || '';
    const saved = await appDb.getCachedChapterContent(sessionBookUrl, idx, chapter);
    let cached = ReaderImageCache.normalize(saved);
    const releaseImages = ReaderImageCache.retainText(cached);
    try {
      if (cached && this.source && !ReaderImageCache.complete(cached)) {
        cached = await this.webBook.restoreCachedImages(this.source, cached,
          (): boolean => !!shouldCancel?.() || !this.isCurrentBookSession(generation, sessionBookUrl));
      }
      if (cached !== saved && ReaderImageCache.complete(cached) && this.isCurrentBookSession(generation, sessionBookUrl)) {
        await appDb.saveCachedChapterContent(sessionBookUrl, chapter, cached);
      }
    } finally { releaseImages(); }
    if (shouldCancel && shouldCancel()) return '';
    if (!this.isCurrentBookSession(generation, sessionBookUrl)) return '';
    if (cached && !this.isInvalidChapterContent(cached) && ReaderImageCache.complete(cached)) {
      ReaderImageCache.touchText(cached);
      this.putChapterCache(idx, cached);
      chapter.cacheDate = chapter.cacheDate || Date.now();
      appDb.touchCachedChapterContent(sessionBookUrl, idx).catch((err: Error) => {
        console.warn('[RE] touch chapter cache failed:', idx, err);
      });
      ReaderOpenTrace.mark(sessionBookUrl, 'content-disk-hit', `chapter=${idx} length=${cached.length}`);
      return cached;
    }

    if (this.book.origin === 'local') {
      const text = await LocalChapterContentLoader.load(sessionBook, chapter);
      if (!this.isCurrentBookSession(generation, sessionBookUrl)) return '';
      if (!text) return text;
      this.putChapterCache(idx, text);
      ReaderOpenTrace.mark(sessionBookUrl, 'content-local-ready', `chapter=${idx} length=${text.length}`);
      try {
        await appDb.saveCachedChapterContent(sessionBookUrl, chapter, text);
      } catch (err) {
        console.error('[RE] save local chapter cache failed:', idx, err);
      }
      return text;
    }

    if (!this.source) return cached || '';

    await this.refreshSourceForContent(generation, sessionBookUrl);
    if (shouldCancel && shouldCancel()) return '';
    if (!this.isCurrentBookSession(generation, sessionBookUrl) || !this.source) return '';
    const sessionSource = this.source;
    const imageRequest = new ReaderImageRequest();
    // 预加载的章节在读者翻到它之前排在后台，翻到后剩下的图片随即提前。
    imageRequest.priority = (): number => !background && this.foregroundReader && this.curIdx === idx &&
      this.book === sessionBook ? ReaderImageScheduler.FOREGROUND : ReaderImageScheduler.BACKGROUND;
    // 缓存全文、手动缓存要完整的本地内容，始终等整章图片处理完。
    if (!cached && !background && this.foregroundReader && this.readerImagesDeferred) {
      const deferredGeneration = this.deferredImageGeneration;
      const preload = this.chapterPreloads.get(idx);
      imageRequest.deferred = true;
      imageRequest.deferredCancelled = (): boolean => deferredGeneration !== this.deferredImageGeneration ||
        !this.isCurrentBookSession(generation, sessionBookUrl) || (!!preload && preload.cancelled);
    }
    let deferred = false;
    try {
      let text = '';
      try {
        // 预加载的邻章、缓存全文不弹验证网页，只有读者正停在这一章时才弹。
        text = await this.webBook.getContent(sessionSource, sessionBook, chapter, shouldCancel, null, imageRequest,
          nextChapterUrl, (): boolean => !background && this.foregroundReader && this.curIdx === idx &&
            this.book === sessionBook);
      } catch (e) {
        if (this.isCurrentBookSession(generation, sessionBookUrl)) {
          this.contentErrors.set(idx, ((e as Error)?.message || '').trim());
        }
        if (cached && this.isCurrentBookSession(generation, sessionBookUrl) && !shouldCancel?.()) return cached;
        throw e;
      }
      if (this.isCurrentBookSession(generation, sessionBookUrl)) {
        // 失败原因按书源分开记，读的时候别的书源已经冲不掉；成功取到内容时清掉旧原因。
        const reason = text ? '' : (SourceEngineHost.getError(sessionSource) || '').trim();
        if (reason) this.contentErrors.set(idx, reason);
        else this.contentErrors.delete(idx);
      }
      if (cached && (!text || !ReaderImageCache.complete(text, true))) return cached;
      if (shouldCancel && shouldCancel()) return '';
      if (!this.isCurrentBookSession(generation, sessionBookUrl)) return '';
      if (text && !this.isInvalidChapterContent(text)) {
        this.putChapterCache(idx, text);
        ReaderOpenTrace.mark(sessionBookUrl, 'content-network-ready', `chapter=${idx} length=${text.length}`);
        if (ReaderImageMarker.hasPending(text)) {
          deferred = true;
          this.saveWhenImagesReady(idx, text, chapter, generation, sessionBookUrl, imageRequest);
          return text;
        }
        // 有图片没下载/解密成功时只留在内存里：写进正文缓存的话，失败会一直留着，重新打开也不再重试。
        if (ReaderImageMarker.hasFailure(text)) return text;
        try {
          await appDb.saveCachedChapterContent(sessionBookUrl, chapter, text);
          ReaderCacheBudget.noteTextWrite();
        } catch (err) {
          console.error('[RE] save chapter cache failed:', idx, err);
        }
      }
      return text;
    } finally { if (!deferred) imageRequest.release(); }
  }

  /**
   * 渐进加载的章节：图片都有结果后把换成本地路径的正文写入缓存（有失败的不写）。内存里仍保留待加载版本，
   * 阅读页已显示的内容与之一致，图片项从 ReaderImageResults 取结果；处理被取消时从内存里去掉这一章，下次重新获取。
   */
  private saveWhenImagesReady(idx: number, text: string, chapter: BookChapter, generation: number,
    bookUrl: string, request: ReaderImageRequest): void {
    const finalizing = ReaderImageResults.finalize(text);
    this.deferredChapterTexts.set(idx, finalizing);
    finalizing.then(async (finalText: string): Promise<void> => {
      const latest = this.deferredChapterTexts.get(idx) === finalizing;
      if (latest) this.deferredChapterTexts.delete(idx);
      if (!finalText || request.deferredCancelled()) {
        if (latest && this.chapterCache.get(idx) === text) this.chapterCache.delete(idx);
        return;
      }
      if (!latest || !this.isCurrentBookSession(generation, bookUrl) || ReaderImageMarker.hasFailure(finalText)) return;
      await appDb.saveCachedChapterContent(bookUrl, chapter, finalText);
      ReaderCacheBudget.noteTextWrite();
      chapter.cacheDate = chapter.cacheDate || Date.now();
    }).catch((err: Error) => {
      console.error('[RE] save progressive chapter cache failed:', idx, err);
    }).finally((): void => request.release());
  }

  /** 阅读页进入漫画模式时打开；离开阅读页或切到文字模式时关闭，并作废没处理完的后台图片。 */
  setReaderImagesDeferred(enabled: boolean): void {
    if (this.readerImagesDeferred === enabled) return;
    this.readerImagesDeferred = enabled;
    if (enabled) return;
    this.cancelChapterPreloads();
    this.deferredImageGeneration++;
    this.deferredChapterTexts.clear();
    for (const item of [...this.chapterCache]) {
      if (ReaderImageMarker.hasPending(item[1])) this.chapterCache.delete(item[0]);
    }
  }

  private async refreshSourceForContent(expectedGeneration: number = this.bookGeneration,
    expectedBookUrl: string = this.book?.bookUrl || ''): Promise<void> {
    if (!this.book || !this.source || !this.book.origin || this.book.origin === 'local') {
      return;
    }
    const origin = this.book.origin;
    if (this.sourceLoadedOrigin === origin && this.sourceLoadedAt > 0 &&
      Date.now() - this.sourceLoadedAt < ReadBookEngine.SOURCE_RECHECK_INTERVAL_MS) {
      return;
    }
    const latestSource = await appDb.getBookSource(origin);
    if (latestSource && this.isCurrentBookSession(expectedGeneration, expectedBookUrl)) {
      this.source = latestSource;
      this.sourceLoadedAt = Date.now();
      this.sourceLoadedOrigin = origin;
    }
  }

  /** 这一章最近一次联网取正文失败的原因；没有记录时为空串。 */
  contentError(idx: number): string {
    return this.contentErrors.get(idx) || '';
  }

  hasCachedContent(idx: number): boolean {
    return this.chapterCache.has(idx) || (idx >= 0 && idx < this.chapters.length && this.chapters[idx].cacheDate > 0);
  }

  private isInvalidChapterContent(text: string): boolean {
    if (!text) return false;
    return ReaderActionMarker.hasLegacy(text) || text.includes('免登录访问次数已达上限') || text.includes('继续阅读请登录') ||
      text.includes('请登录后刷新') || text.includes('今日免登录访问次数') ||
      text.includes('当前书源需要登录') || text.includes('该书源需要先完成网页验证') ||
      text.includes('该规则需要先完成网页验证') ||
      text.includes('登录信息已失效') || text.includes('账号信息异常') ||
      text.includes('请重新登录') || text.includes('请重新登陆') ||
      text.includes('JSON.parse(undefined)') || text.includes('企点正文接口返回异常') ||
      text.includes('企点正文暂时不可用') || text.includes('请先在企点书源登录面板') ||
      text.includes('访问速度过快') || text.includes('普通用户限制') ||
      text.includes('升级VIP可享受不限速访问');
  }

  /** 手动缓存（缓存全文、指定章节）：写入的章节标为手动缓存，容量清理不会删它。 */
  async cacheChapter(idx: number, shouldCancel: (() => boolean) | null = null): Promise<boolean> {
    if (shouldCancel?.() || !this.book || !this.chapters[idx]) return false;
    const book = this.book;
    this.lastCacheError = '';
    if (BookTypeSupport.isAudio(book)) return await this.cacheAudioChapter(book, idx, shouldCancel);
    const releaseBook = ReaderCacheCoordinator.retainBook(book.bookUrl);
    try {
      // 已是离线内容且图片都在：不重读、不重写整章，只算作完成。
      if (await this.isOfflineChapterIntact(book.bookUrl, idx)) return true;
      let text = await this.fetchContent(idx, shouldCancel, true);
      if (ReaderImageMarker.hasPending(text)) text = await ReaderImageResults.finalize(text);
      // A remote fallback is readable online but is not an offline download.
      if (!ReaderImageCache.complete(text, true) && !shouldCancel?.()) {
        this.chapterCache.delete(idx);
        text = await this.fetchContentUncached(idx, shouldCancel, true);
      }
      if (ReaderImageCache.hasStorageFailure(text)) throw new Error(ReaderImageCache.STORAGE_FAILURE);
      if (shouldCancel?.() || !text || this.book !== book || !ReaderImageCache.complete(text, true)) return false;
      const releaseImages = ReaderImageCache.retainText(text);
      try {
        // Migration is copy-before-switch; a pin never depends on a later best-effort UPDATE.
        if (book.origin !== 'local') {
          await appDb.saveCachedChapterContent(book.bookUrl, this.chapters[idx], text, true);
          await ReaderImageCache.migrateLegacy(ReaderImageReferences.paths(text));
          const persisted = await appDb.getCachedChapterContent(book.bookUrl, idx);
          if (!ReaderImageCache.complete(persisted, true)) return false;
          this.putChapterCache(idx, persisted);
        }
        return true;
      } finally { releaseImages(); }
    } catch (e) {
      // 只有空间不足才中止整个缓存任务；其余异常只算这一章失败，后面的章节继续缓存。
      if ((e as Error)?.message === ReaderImageCache.STORAGE_FAILURE || ReaderImageCache.isStorageFull(e as Object)) {
        this.lastCacheError = ReaderImageCache.STORAGE_FAILURE;
      }
      console.warn('[RE] offline chapter failed:', idx, e);
      return false;
    } finally { releaseBook(); }
  }

  /**
   * 有声书的手动缓存是把音频文件下载下来；只存地址文本，离线时照样播不了。
   * 签名地址会过期，所以每章都重新取一次地址，不用正文缓存里的旧地址；失败重试时也重新取。
   */
  private async cacheAudioChapter(book: Book, idx: number, shouldCancel: (() => boolean) | null): Promise<boolean> {
    const chapter = this.chapters[idx];
    const previousDate = chapter.cacheDate;
    const voice = book.getVariable('custom') || '';
    let downloaded = false;
    try {
      if (await AudioOfflineStore.localFile(book.bookUrl, idx, chapter.url, chapter.title, voice)) {
        if (!this.audioAuto) await appDb.markAudioOfflineManual(book.bookUrl, idx);
        downloaded = true;
        return true;
      }
      for (let attempt = 0; ; attempt++) {
        const address = await this.resolveAudioAddress(book, idx, shouldCancel);
        if (!address) return false;
        const task = new AudioDownloadTask();
        task.bookUrl = book.bookUrl;
        task.chapterIndex = idx;
        task.chapterUrl = chapter.url;
        task.chapterTitle = chapter.title;
        task.voice = voice;
        task.auto = this.audioAuto;
        task.url = address.url;
        task.headers = address.headers;
        task.allowCellular = this.audioAllowCellular;
        task.shouldCancel = shouldCancel;
        task.onProgress = (received: number): void => {
          this.audioProgress.set(idx, received);
        };
        try {
          await AudioOfflineStore.download(task);
          downloaded = true;
          return true;
        } catch (e) {
          const message = (e as Error)?.message || '';
          if (message === AudioOfflineStore.NETWORK_WAIT) {
            if (!await this.waitForAudioNetwork(shouldCancel)) return false;
            attempt = -1;
            continue;
          }
          // 网络抖动、下载中断：半截文件已留着，稍等后续传。
          if (attempt < 2 && !shouldCancel?.() && /^音频(?:分片)?下载(?:失败|不完整)/.test(message)) {
            await new Promise<void>((resolve: () => void): number => setTimeout(resolve, 1500 * (attempt + 1)));
            continue;
          }
          throw e as Error;
        }
      }
    } catch (e) {
      const message = (e as Error)?.message || '';
      if (message === AudioOfflineStore.STORAGE_FAILURE || message === AudioOfflineStore.CAP_REACHED) {
        this.lastCacheError = message;
      } else if (message === AudioOfflinePolicy.PROTECTED || message === AudioOfflinePolicy.NOT_SEGMENTED_LIVE) {
        this.audioUnsupportedCount++;
      }
      if (!shouldCancel?.()) console.warn('[RE] offline audio failed:', idx, e);
      return false;
    } finally {
      this.audioProgress.delete(idx);
      // 取地址时正文缓存会把本章标成已缓存；有声书的标记只看音频文件在不在。
      chapter.cacheDate = downloaded ? (previousDate > 0 ? previousDate : Date.now()) : 0;
    }
  }

  private async resolveAudioAddress(book: Book, idx: number,
    shouldCancel: (() => boolean) | null): Promise<AudioAddress | null> {
    const previous = this.audioResolveChain;
    let release: () => void = (): void => {};
    this.audioResolveChain = new Promise<void>((resolve: () => void): void => { release = resolve; });
    try {
      await previous;
      if (shouldCancel?.() || this.book !== book) return null;
      const chapter = this.chapters[idx];
      this.chapterCache.delete(idx);
      this.chapterLoading.delete(idx);
      await appDb.deleteCachedChapterContent(book.bookUrl, idx);
      const content = await this.fetchContentUncached(idx, shouldCancel, true);
      if (shouldCancel?.() || !content || this.book !== book) return null;
      const url = AudioUrlResolver.resolveAudioUrl(content, chapter.url || book.bookUrl || this.source?.bookSourceUrl || '');
      if (!url) {
        console.warn('[RE] offline audio has no address:', idx, AudioUrlResolver.invalidAudioAddressMessage(content,
          this.contentError(idx)));
        return null;
      }
      const address = new AudioAddress();
      address.url = url;
      address.headers = AudioUrlResolver.audioHeaders(url, this.source, content);
      return address;
    } finally {
      release();
    }
  }

  /** 等到网络允许下载（回到 Wi-Fi，或同意过移动网络时恢复联网）；取消时返回 false。 */
  private async waitForAudioNetwork(shouldCancel: (() => boolean) | null): Promise<boolean> {
    this.audioWaitingNetwork = true;
    try {
      while (!AudioOfflineStore.networkAllows(this.audioAllowCellular)) {
        if (shouldCancel?.()) return false;
        await new Promise<void>((resolve: () => void): number => setTimeout(resolve, 2000));
      }
      return !shouldCancel?.();
    } finally {
      this.audioWaitingNetwork = false;
    }
  }

  private async isOfflineChapterIntact(bookUrl: string, idx: number): Promise<boolean> {
    try {
      const paths = await appDb.pinnedChapterImagePaths(bookUrl, idx);
      return paths !== null && paths.every((path: string): boolean => ReaderImageCache.exists(path));
    } catch (e) {
      console.warn('[RE] offline chapter state unavailable:', idx, e);
      return false;
    }
  }


  cancelPendingRequests(): void {
    this.webBook.cancelPendingRequests();
  }

  async syncChapterCacheDates(expectedGeneration: number = this.bookGeneration,
    expectedBookUrl: string = this.book?.bookUrl || ''): Promise<void> {
    if (!this.book || this.chapters.length === 0) {
      return;
    }
    // 有声书的"已缓存"表示音频已下载，与正文缓存里存的地址文本无关。
    const cacheDates = BookTypeSupport.isAudio(this.book) ? await AudioOfflineStore.downloadedDates(expectedBookUrl,
      this.chapters.map((chapter: BookChapter): string => chapter.url),
      this.chapters.map((chapter: BookChapter): string => chapter.title), this.book.getVariable('custom') || '') :
      await appDb.getBookChapterCacheDateMap(expectedBookUrl);
    if (!this.isCurrentBookSession(expectedGeneration, expectedBookUrl)) return;
    for (const chapter of this.chapters) {
      chapter.cacheDate = cacheDates.get(chapter.index) || 0;
    }
  }

  clearCurrentBookMemoryCache(): void {
    this.cancelChapterPreloads();
    this.chapterCache.clear();
    this.chapterLoading.clear();
    for (const chapter of this.chapters) {
      chapter.cacheDate = 0;
    }
    this.content = '';
    this.preloadGeneration++;
  }

  async refreshSourceInteractionState(): Promise<boolean> {
    if (!this.book || !this.source || !this.book.origin || this.book.origin === 'local') return false;
    const generation = this.bookGeneration;
    const sessionBook = this.book;
    const sessionBookUrl = sessionBook.bookUrl;
    const latestSource = await appDb.getBookSource(sessionBook.origin);
    if (!this.isCurrentBookSession(generation, sessionBookUrl)) return false;
    if (!latestSource) return false;
    const nextIdentity = this.buildSourceInteractionIdentity(latestSource);
    this.source = latestSource;
    const previousIdentity = this.sourceInteractionIdentity;
    if (nextIdentity === previousIdentity) return false;
    // A missing identity is a non-versioned/legacy state, not proof that durable content is
    // invalid. Only an explicit change between two identities can invalidate chapter content.
    if (!previousIdentity || !nextIdentity) {
      this.sourceInteractionIdentity = nextIdentity;
      return false;
    }
    this.sourceInteractionIdentity = nextIdentity;
    this.cancelChapterPreloads();
    this.chapterCache.clear();
    this.chapterLoading.clear();
    this.content = '';
    this.preloadGeneration++;
    await appDb.deleteBookCachedContent(sessionBookUrl);
    if (!this.isCurrentBookSession(generation, sessionBookUrl)) return false;
    sessionBook.putVariable(ReadBookEngine.SOURCE_INTERACTION_IDENTITY_KEY, nextIdentity);
    await appDb.updateBook(sessionBook, false);
    if (!this.isCurrentBookSession(generation, sessionBookUrl)) return false;
    console.info('[RE] source interaction settings changed, chapter cache cleared:',
      this.source.bookSourceName);
    return true;
  }

  private async initializeSourceInteractionIdentity(expectedGeneration: number = this.bookGeneration,
    expectedBook: Book | null = this.book): Promise<void> {
    if (!expectedBook || !this.source || expectedBook.origin === 'local') {
      this.sourceInteractionIdentity = '';
      return;
    }
    const expectedBookUrl = expectedBook.bookUrl;
    const nextIdentity = this.buildSourceInteractionIdentity(this.source);
    const storedIdentity = expectedBook.getVariable(ReadBookEngine.SOURCE_INTERACTION_IDENTITY_KEY);
    this.sourceInteractionIdentity = nextIdentity;

    // Books created before the interaction identity was introduced have no marker. Backfill it
    // without deleting their existing durable content. An empty identity also means there is no
    // interaction state whose change can invalidate chapter content.
    if (!storedIdentity || !nextIdentity) {
      if (!storedIdentity && nextIdentity) {
        expectedBook.putVariable(ReadBookEngine.SOURCE_INTERACTION_IDENTITY_KEY, nextIdentity);
        await appDb.updateBook(expectedBook, false);
      }
      return;
    }
    if (storedIdentity === nextIdentity) return;
    // Migrate identities generated before the versioned signature without destroying content
    // that was already cached under the same source interaction state. v3 narrows the identity to
    // the interaction switches themselves, so a v2 marker is a semantic change, not a state change.
    if (!storedIdentity.startsWith('v3:')) {
      expectedBook.putVariable(ReadBookEngine.SOURCE_INTERACTION_IDENTITY_KEY, nextIdentity);
      await appDb.updateBook(expectedBook, false);
      return;
    }
    await appDb.deleteBookCachedContent(expectedBookUrl);
    if (!this.isCurrentBookSession(expectedGeneration, expectedBookUrl)) return;
    expectedBook.putVariable(ReadBookEngine.SOURCE_INTERACTION_IDENTITY_KEY, nextIdentity);
    await appDb.updateBook(expectedBook, false);
    if (!this.isCurrentBookSession(expectedGeneration, expectedBookUrl)) return;
    console.info('[RE] source interaction cache identity initialized:', this.source.bookSourceName);
  }

  private buildSourceInteractionIdentity(source: BookSource): string {
    const raw = BookSourceInteractionPostProcessor.interactionCacheIdentity(source);
    if (!raw) return '';
    let hash = 2166136261;
    for (let index = 0; index < raw.length; index++) {
      hash ^= raw.charCodeAt(index);
      hash = Math.imul(hash, 16777619);
    }
    return `v3:${source.bookSourceUrl || ''}:${(hash >>> 0).toString(16)}`;
  }

  /** 章节数同时决定正文和整章图片的缓存范围；缩小范围立即取消尚未用于阅读的任务。 */
  setPreloadChapterCounts(forwardCount: number, backwardCount: number = 0): void {
    this.preloadForwardCount = Math.max(0, Math.min(10, Math.round(forwardCount)));
    this.preloadBackwardCount = Math.max(0, Math.min(10, Math.round(backwardCount)));
    this.trimChapterPreloads();
  }

  private requireChapterPreload(idx: number): void {
    const task = this.chapterPreloads.get(idx);
    if (task && !task.cancelled) task.required = true;
  }

  private trimChapterPreloads(): void {
    for (const item of [...this.chapterPreloads]) {
      const idx = item[0];
      const task = item[1];
      if (task.required || idx === this.curIdx ||
        (idx >= this.curIdx - this.preloadBackwardCount && idx <= this.curIdx + this.preloadForwardCount)) continue;
      task.cancelled = true;
      this.chapterPreloads.delete(idx);
      this.deferredChapterTexts.delete(idx);
      if (ReaderImageMarker.hasPending(this.chapterCache.get(idx) || '')) this.chapterCache.delete(idx);
    }
  }

  private cancelChapterPreloads(): void {
    for (const task of this.chapterPreloads.values()) task.cancelled = true;
    this.chapterPreloads.clear();
  }

  preloadAround(idx: number, forwardCount: number = 2, backwardCount: number = 1): void {
    this.setPreloadChapterCounts(forwardCount, backwardCount);
    if (this.chapters.length === 0 || !this.book) {
      return;
    }
    const generation = ++this.preloadGeneration;
    for (let offset = 1; offset <= this.preloadForwardCount; offset++) {
      this.schedulePreloadContent(idx + offset, idx, generation, offset * 80);
    }
    for (let offset = 1; offset <= this.preloadBackwardCount; offset++) {
      this.schedulePreloadContent(idx - offset, idx, generation, (forwardCount + offset) * 80);
    }
  }

  private schedulePreloadContent(idx: number, anchorIndex: number, generation: number, delayMs: number): void {
    setTimeout(() => {
      if (generation !== this.preloadGeneration || this.curIdx !== anchorIndex) return;
      if (idx < this.curIdx - this.preloadBackwardCount || idx > this.curIdx + this.preloadForwardCount) return;
      this.preloadContent(idx);
    }, Math.max(0, delayMs));
  }

  private preloadContent(idx: number): void {
    if (idx < 0 || idx >= this.chapters.length) {
      return;
    }
    if (this.chapterCache.has(idx)) return;
    const loadingCancel = this.chapterLoadingCancel.get(idx);
    if (this.chapterLoading.has(idx) && (!loadingCancel || !loadingCancel())) return;
    const task = new ReaderChapterPreloadTask();
    this.chapterPreloads.set(idx, task);
    this.fetchContent(idx, (): boolean => task.cancelled).then(async (): Promise<void> => {
      const images = this.deferredChapterTexts.get(idx);
      if (images) await images;
    }).catch((err: Error) => {
      if (!task.cancelled) console.error('[RE] preload chapter failed:', idx, err);
    }).finally((): void => {
      if (this.chapterPreloads.get(idx) === task) this.chapterPreloads.delete(idx);
    });
  }

  async loadNextChapter(): Promise<string> {
    if (this.curIdx < this.chapters.length - 1) {
      this.curIdx++;
      return this.loadContent(this.curIdx);
    }
    return '';
  }

  async loadPrevChapter(): Promise<string> {
    if (this.curIdx > 0) {
      this.curIdx--;
      return this.loadContent(this.curIdx);
    }
    return '';
  }

  async saveProgress(): Promise<void> {
    if (!this.book) return;
    if (!Book.hasStartedReading(this.book) && this.curIdx <= 0 && this.curPos <= 0) {
      return;
    }
    const now = Date.now();
    this.book.durChapterIndex = this.curIdx;
    this.book.durChapterPos = this.curPos;
    this.book.durChapterTime = now;
    this.book.putVariable('readStarted', '1');
    this.book.putVariable('lastReadTime', `${now}`);
    await appDb.updateBook(this.book);
  }

  private putChapterCache(idx: number, content: string): void {
    if (!content) return;
    this.chapterCache.delete(idx);
    this.chapterCache.set(idx, content);
    // 预加载可以设到 10 章：上限不跟着放宽的话，后面几章会把马上要读的下一章先挤出去。漫画的下一章这时已接在
    // 滚动列表里，重取到的正文换成了本地图片路径，与列表里的对不上，滑进去就得整体重建列表、闪一下黑。
    const limit = Math.max(ReadBookEngine.MIN_CHAPTER_CACHE, this.preloadForwardCount + this.preloadBackwardCount + 3);
    while (this.chapterCache.size > limit) {
      let evicted = false;
      const keys = this.chapterCache.keys();
      let next = keys.next();
      while (!next.done) {
        const key = next.value as number;
        if (key !== this.curIdx) {
          this.chapterCache.delete(key);
          evicted = true;
          break;
        }
        next = keys.next();
      }
      if (!evicted) break;
    }
  }

  getChapterTitle(): string {
    const c = this.chapters[this.curIdx];
    return c ? c.title : '';
  }
}

class AudioAddress {
  url: string = '';
  headers: Record<string, string> = {};
}
