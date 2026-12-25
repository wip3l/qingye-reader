import { sleepMs } from '@legado/sourceengine';
import { ReaderContinuousDataSource, ReaderScrollSegment } from './ReaderDataSources';

/** 阅读页为相邻章节预装提供的环境。 */
export interface ReaderNeighborChapterHost {
  visible: () => boolean;
  bookUrl: () => string;
  isCurrentBook: (bookUrl: string) => boolean;
  currentChapter: () => number;
  chapterCount: () => number;
  isComic: () => boolean;
  /** 条漫或小说滚动模式（列表首尾接章）。 */
  isScrollList: () => boolean;
  /** 漫画翻页模式（预切相邻章节给翻页视图）。 */
  isPagedComic: () => boolean;
  scrollWindow: () => ReaderContinuousDataSource;
  /** 读者还没读到附近时，可否提前装入这一章（关闭预加载时只用已缓存的正文）。 */
  mayPrefetch: (chapterIndex: number) => boolean;
  /** 条漫：列表里这一话的图片还在陆续下载。没到手的图只有很矮的占位，这时接上再下一话会被一甩而过。 */
  imagesPending: (chapterIndex: number) => boolean;
  /** 条漫：当前这一话没取到正文，屏幕上只有一段失败提示。 */
  currentFailed: () => boolean;
  /** 按正式加载的同一套流程取正文并切块；正文为空或没切出页时返回 null。 */
  prepare: (chapterIndex: number) => Promise<ReaderScrollSegment | null>;
  /** 翻页模式的相邻章节切好了。 */
  publishPagedNeighbor: (chapterIndex: number, pages: string[]) => void;
}

/**
 * 相邻章节预装：滚动模式接到列表首尾，漫画翻页模式交给翻页视图。
 * 同一章同时只取一次；取失败后冷却 30 秒，期间滚动、翻页都不再自动重试，
 * 免得对拒绝访问或断网的书源反复请求（手动切章不受影响）。
 */
export class ReaderNeighborChapterLoader {
  private static readonly RETRY_COOLDOWN_MS: number = 30000;
  private static readonly IMAGE_POLL_MS: number = 200;
  private readonly host: ReaderNeighborChapterHost;
  /** 正在装入的章节 → 开始时列表的代数。列表换过之后旧的那次不会再接上，不能挡住新的。 */
  private loading: Map<number, number> = new Map();
  private failedAt: Map<number, number> = new Map();

  constructor(host: ReaderNeighborChapterHost) {
    this.host = host;
  }

  reset(): void {
    this.loading.clear();
    this.failedAt.clear();
  }

  private canStart(chapterIndex: number): boolean {
    if (chapterIndex < 0 || chapterIndex >= this.host.chapterCount() ||
      this.loading.get(chapterIndex) === this.host.scrollWindow().generation()) return false;
    return Date.now() - (this.failedAt.get(chapterIndex) || 0) >= ReaderNeighborChapterLoader.RETRY_COOLDOWN_MS;
  }

  private finishLoading(chapterIndex: number, generation: number): void {
    if (this.loading.get(chapterIndex) === generation) this.loading.delete(chapterIndex);
  }

  /**
   * 滚动模式：当前章末尾进入视口附近时接上下一章，开头附近时接上上一章（列表序号）。
   * currentLength 为当前章的块数。eager：当前章刚就位（打开、跳转、滚动跨章后），不论读到哪里都先把
   * 前后两章接上——列表停在章首时向上拉只有回弹、不再回报可见区，等不到“开头附近”就会落到下拉切章。
   */
  ensureScrollNeighbors(listStart: number, listEnd: number, currentLength: number, eager: boolean = false): void {
    if (!this.host.isScrollList() || this.host.isPagedComic()) return;
    const window = this.host.scrollWindow();
    const current = this.host.currentChapter();
    const offset = window.offsetOf(current);
    if (offset < 0) return;
    if (window.lastChapter() === current &&
      (listEnd >= offset + currentLength - 3 || (eager && this.host.mayPrefetch(current + 1)))) {
      if (this.host.currentFailed()) {
        // 失败提示只有半屏高，自动接上下一话会让读者不知不觉滑过去；停在这里，刷新本章或再上拉一次才往后走。
        window.setTrailingState(false, false);
      } else {
        this.loadScrollNeighbor(current + 1);
      }
    }
    if (window.firstChapter() === current &&
      (listStart <= offset + 2 || (eager && this.host.mayPrefetch(current - 1)))) {
      this.loadScrollNeighbor(current - 1);
    }
  }

  private isScrollNeighborWanted(chapterIndex: number, generation: number, bookUrl: string,
    comicMode: boolean): boolean {
    const window = this.host.scrollWindow();
    return this.host.visible() && window.generation() === generation && this.host.isCurrentBook(bookUrl) &&
      comicMode === this.host.isComic() && this.host.isScrollList() && !this.host.isPagedComic() &&
      !window.segment(chapterIndex) &&
      (chapterIndex === window.lastChapter() + 1 || chapterIndex === window.firstChapter() - 1);
  }

  private async loadScrollNeighbor(chapterIndex: number): Promise<void> {
    if (!this.canStart(chapterIndex)) return;
    const window = this.host.scrollWindow();
    if (window.segment(chapterIndex)) return;
    const generation = window.generation();
    const bookUrl = this.host.bookUrl();
    const comicMode = this.host.isComic();
    const forward = chapterIndex > window.lastChapter();
    this.loading.set(chapterIndex, generation);
    if (forward) window.setTrailingState(true, false);
    try {
      const segment = await this.host.prepare(chapterIndex);
      while (forward && segment && this.host.imagesPending(chapterIndex - 1) &&
        this.isScrollNeighborWanted(chapterIndex, generation, bookUrl, comicMode)) {
        await sleepMs(ReaderNeighborChapterLoader.IMAGE_POLL_MS);
      }
      if (!this.isScrollNeighborWanted(chapterIndex, generation, bookUrl, comicMode)) return;
      if (!segment) {
        this.failedAt.set(chapterIndex, Date.now());
        if (forward) window.setTrailingState(false, true);
        return;
      }
      if (forward) {
        window.append(segment, chapterIndex < this.host.chapterCount() - 1 ? chapterIndex + 1 : -1);
      } else {
        window.prepend(segment);
      }
    } catch (error) {
      console.warn(`[ReaderContinuous] 相邻章节装入失败 chapter=${chapterIndex}:`, error);
      this.failedAt.set(chapterIndex, Date.now());
      if (forward && this.isScrollNeighborWanted(chapterIndex, generation, bookUrl, comicMode)) {
        window.setTrailingState(false, true);
      }
    } finally {
      this.finishLoading(chapterIndex, generation);
    }
  }

  /** 漫画翻页模式：预切一个相邻章节（chapterIndex 必须与当前章相邻）。 */
  async loadPagedNeighbor(chapterIndex: number): Promise<void> {
    if (!this.canStart(chapterIndex)) return;
    const bookUrl = this.host.bookUrl();
    const generation = this.host.scrollWindow().generation();
    this.loading.set(chapterIndex, generation);
    try {
      const segment = await this.host.prepare(chapterIndex);
      if (!this.host.visible() || !this.host.isPagedComic() || !this.host.isCurrentBook(bookUrl) ||
        Math.abs(chapterIndex - this.host.currentChapter()) !== 1) {
        return;
      }
      if (!segment) {
        this.failedAt.set(chapterIndex, Date.now());
        return;
      }
      this.host.publishPagedNeighbor(chapterIndex, segment.pages);
    } catch (error) {
      console.warn(`[ReaderComicPaged] 相邻章节预切失败 chapter=${chapterIndex}:`, error);
      this.failedAt.set(chapterIndex, Date.now());
    } finally {
      this.finishLoading(chapterIndex, generation);
    }
  }
}
