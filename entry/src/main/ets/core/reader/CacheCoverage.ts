import { BookChapter } from '@legado/sourceengine';

/** 缓存弹窗里分布条的格数：章节少于这个数时一章一格。 */
const STRIP_CELLS = 56;
/** 联网取到这么多章、跑过这么久之后才估剩余时间，开头几章的速度不准。 */
const ETA_MIN_FETCHED = 5;
const ETA_MIN_ELAPSED_MS = 8000;

/** 缓存弹窗进度卡要显示的一份快照（阅读页和书架两处的弹窗共用）。 */
export class CacheProgressView {
  /** 这次任务正在缓存的章节下标，不在缓存时 -1。 */
  liveIndex: number = -1;
  /** 这次任务一共要处理几章、成功几章。 */
  total: number = 0;
  done: number = 0;
  /** 这次任务已处理但没取到的章数。 */
  failed: number = 0;
  /** “约剩 N 分钟”，还估不出来时为空。 */
  eta: string = '';
}

/**
 * 一次后台缓存任务的进度记账：成功数、失败数、正在第几章，以及按真正联网取的章节估剩余时间
 * （整本书任务里已缓存的章节一闪而过，按它们算速度会把剩余时间估得过短）。
 */
export class CacheTaskProgress {
  total: number = 0;
  done: number = 0;
  attempted: number = 0;
  currentIndex: number = -1;
  private fetched: number = 0;
  private pendingNetwork: number = 0;
  private fetchStartedAt: number = 0;
  private fetchElapsedMs: number = 0;

  /** targets 是这次要处理的章节下标；chapters 用来数其中还没缓存、需要联网的章。 */
  begin(targets: number[], chapters: BookChapter[]): void {
    this.total = targets.length;
    this.done = 0;
    this.attempted = 0;
    this.currentIndex = targets.length > 0 ? targets[0] : -1;
    this.fetched = 0;
    this.fetchElapsedMs = 0;
    this.fetchStartedAt = 0;
    let pending = 0;
    for (const index of targets) {
      const chapter = chapters[index];
      if (chapter && !(chapter.cacheDate > 0)) pending++;
    }
    this.pendingNetwork = pending;
  }

  /** 开始处理一章（并发时传这一批的第一章）。 */
  beforeChapter(index: number, wasCached: boolean): void {
    this.currentIndex = index;
    if (!wasCached && this.fetchStartedAt === 0) this.fetchStartedAt = Date.now();
  }

  /** 一章处理完。wasCached 为 true 表示开始前就已缓存，不计入联网速度。 */
  afterChapter(ok: boolean, wasCached: boolean): void {
    this.attempted++;
    if (ok) this.done++;
    if (wasCached) return;
    this.fetched++;
    this.pendingNetwork = Math.max(0, this.pendingNetwork - 1);
    if (this.fetchStartedAt > 0) {
      this.fetchElapsedMs = Date.now() - this.fetchStartedAt;
    }
  }

  failedCount(): number {
    return Math.max(0, this.attempted - this.done);
  }

  etaText(): string {
    if (this.pendingNetwork <= 0 || this.fetched < ETA_MIN_FETCHED || this.fetchElapsedMs < ETA_MIN_ELAPSED_MS) {
      return '';
    }
    const seconds = this.pendingNetwork * this.fetchElapsedMs / this.fetched / 1000;
    return CacheCoverage.durationText(seconds);
  }

  view(running: boolean): CacheProgressView {
    const view = new CacheProgressView();
    view.liveIndex = running ? this.currentIndex : -1;
    view.total = this.total;
    view.done = Math.min(this.done, this.total);
    view.failed = this.failedCount();
    view.eta = running ? this.etaText() : '';
    return view;
  }
}

/** 缓存弹窗分布条的取数：把整本书的章节分成若干格，每格算已缓存的比例。 */
export class CacheCoverage {
  static cellCount(chapterCount: number): number {
    return Math.max(0, Math.min(STRIP_CELLS, chapterCount));
  }

  /** 每格已缓存的比例（0~1），格数见 cellCount。 */
  static fractions(chapters: BookChapter[]): number[] {
    const count = chapters.length;
    const cells = CacheCoverage.cellCount(count);
    const result: number[] = [];
    for (let cell = 0; cell < cells; cell++) {
      const start = Math.floor(cell * count / cells);
      const end = Math.max(start + 1, Math.floor((cell + 1) * count / cells));
      let cached = 0;
      for (let i = start; i < end; i++) {
        if (chapters[i] && chapters[i].cacheDate > 0) cached++;
      }
      result.push(cached / (end - start));
    }
    return result;
  }

  /** 章节下标落在第几格。 */
  static cellOf(index: number, chapterCount: number): number {
    const cells = CacheCoverage.cellCount(chapterCount);
    if (cells === 0 || index < 0) return -1;
    return Math.min(cells - 1, Math.floor(index * cells / chapterCount));
  }

  static cachedCount(chapters: BookChapter[]): number {
    let count = 0;
    for (const chapter of chapters) {
      if (chapter.cacheDate > 0) count++;
    }
    return count;
  }

  static durationText(seconds: number): string {
    if (!Number.isFinite(seconds) || seconds <= 0) return '';
    if (seconds < 60) return '不到 1 分钟';
    const minutes = Math.ceil(seconds / 60);
    if (minutes < 60) return `约剩 ${minutes} 分钟`;
    const hours = Math.floor(minutes / 60);
    const rest = minutes % 60;
    return rest > 0 ? `约剩 ${hours} 小时 ${rest} 分` : `约剩 ${hours} 小时`;
  }
}
