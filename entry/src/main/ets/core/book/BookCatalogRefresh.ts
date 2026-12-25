import { Book, BookChapter } from '@legado/sourceengine';
import { appDb } from '../../model/data/AppDatabase';
import { BookChapterUpdate } from './BookChapterUpdate';
import { ReadBookEngine } from './ReadBookEngine';

export interface BookCatalogRefreshResult {
  ok: boolean;
  /** 失败原因，ok 为 false 时有值。 */
  message: string;
  /** 多出来的章节数。 */
  added: number;
  changed: boolean;
  /** 刷新后的整本目录；失败时为空。 */
  chapters: BookChapter[];
  /** 刷新后的书籍信息，变量已和库里的合并；失败时为 null。 */
  book: Book | null;
  /** 刷新开始时的变量，合并到别处正用着的书籍对象时以它为基准。 */
  baseVariable: string;
}

/**
 * 不经过阅读页，把本地存的目录换成书源现在的：详情页目录面板、视频播放页的刷新按钮，以及详情页的自动补目录。
 * 详情页每次打开都重取详情，目录却一直用本地那份：详情已写“更新至第4集”，目录可能还停在 3 集；没加书架的书
 * 也不参与书架检查更新，所以取到详情后跟着补一次（refreshIfOutdated）。
 */
export class BookCatalogRefresh {
  /** 同一个“最新”刷新过仍对不上（写法本来就不同，或目录接口还没跟上）时，隔这么久才再自动试。 */
  private static readonly RECHECK_MS: number = 10 * 60 * 1000;
  private static readonly MAX_CHECKED: number = 200;
  /** 书籍地址与“最新”→ 上次自动刷新成功的时间。 */
  private static checked: Map<string, number> = new Map();
  /** 正在刷新的书；同一本书再次发起时共用这一次。 */
  private static tasks: Map<string, Promise<BookCatalogRefreshResult>> = new Map();

  /** 用户点的刷新，不管“检查更新”开没开。失败写在结果里，不抛错；库里的目录只在取全时才替换。 */
  static refresh(book: Book): Promise<BookCatalogRefreshResult> {
    const bookUrl = book.bookUrl;
    const running = BookCatalogRefresh.tasks.get(bookUrl);
    if (running) return running;
    const task = BookCatalogRefresh.fetch(book)
      .catch((error: Error): BookCatalogRefreshResult => BookCatalogRefresh.failure(error?.message || `${error}`))
      .then((result: BookCatalogRefreshResult): BookCatalogRefreshResult => {
        BookCatalogRefresh.tasks.delete(bookUrl);
        return result;
      });
    BookCatalogRefresh.tasks.set(bookUrl, task);
    return task;
  }

  /**
   * fetched 是刚从书源取到的详情；它的“最新”在本地目录里找不到时刷新一次，目录有变化才返回结果，否则返回 null。
   * 还没有本地目录的书不管，打开目录时会现取。
   */
  static async refreshIfOutdated(fetched: Book): Promise<BookCatalogRefreshResult | null> {
    const bookUrl = fetched.bookUrl;
    const latest = (fetched.latestChapterTitle || '').trim();
    if (!bookUrl || !fetched.origin || fetched.origin === 'local' || !latest) return null;
    const key = `${bookUrl}\n${latest}`;
    if (BookCatalogRefresh.tasks.has(bookUrl) ||
      Date.now() - (BookCatalogRefresh.checked.get(key) ?? 0) < BookCatalogRefresh.RECHECK_MS) return null;
    if (!BookChapterUpdate.latestDiffers(latest, await appDb.getLastChapterTitle(bookUrl)) ||
      await appDb.hasChapterTitled(bookUrl, latest)) return null;
    const stored = await appDb.getBook(bookUrl);
    // 关掉“检查更新”的书不自动动它的目录；换过源的以书架记录为准。
    if (stored && (!stored.canUpdate || stored.origin !== fetched.origin)) return null;
    const result = await BookCatalogRefresh.refresh(fetched);
    if (!result.ok) return null;
    if (BookCatalogRefresh.checked.size >= BookCatalogRefresh.MAX_CHECKED) BookCatalogRefresh.checked.clear();
    BookCatalogRefresh.checked.set(key, Date.now());
    return result.changed ? result : null;
  }

  /**
   * 播放页手里的书籍对象会整条写回库里，刷新后要先换上新的总集数、最新一集等，免得下次存进度又写回旧的。
   * 阅读进度不动。
   */
  static mergeInto(live: Book, result: BookCatalogRefreshResult): void {
    const fresh = result.book;
    if (!fresh || fresh === live || fresh.bookUrl !== live.bookUrl) return;
    live.totalChapterNum = fresh.totalChapterNum;
    live.latestChapterTitle = fresh.latestChapterTitle;
    live.latestChapterTime = fresh.latestChapterTime;
    live.updateTime = fresh.updateTime;
    live.lastCheckTime = fresh.lastCheckTime;
    live.confirmedChapterUpdateTime = fresh.confirmedChapterUpdateTime;
    live.tocUrl = fresh.tocUrl;
    live.replaceVariable(ReadBookEngine.mergeVariables(result.baseVariable, fresh.variable, live.variable));
  }

  /** 正在播的那一章在新目录里的位置：先按地址，再按标题；同名同址的优先原来的位置，都找不到就留在原位。 */
  static positionOf(chapters: BookChapter[], current: BookChapter | undefined, index: number): number {
    const fallback = Math.max(0, Math.min(index, chapters.length - 1));
    if (!current) return fallback;
    const same = chapters[index];
    if (current.url) {
      if (same && same.url === current.url) return index;
      const byUrl = chapters.findIndex((chapter: BookChapter): boolean => chapter.url === current.url);
      if (byUrl >= 0) return byUrl;
    }
    if (current.title) {
      if (same && same.title === current.title) return index;
      const byTitle = chapters.findIndex((chapter: BookChapter): boolean => chapter.title === current.title);
      if (byTitle >= 0) return byTitle;
    }
    return fallback;
  }

  private static async fetch(book: Book): Promise<BookCatalogRefreshResult> {
    const target = await appDb.getBook(book.bookUrl) || book;
    // 和书架检查更新用同一种引擎：分页取不全就保留原目录，写库时不覆盖期间存下的阅读进度。
    const engine = ReadBookEngine.createShelfRefreshWorker();
    await engine.openBook(target);
    const before = engine.chapters.slice();
    const baseVariable = engine.book ? engine.book.variable : '';
    await engine.refreshToc();
    if (engine.lastTocRefreshError || engine.chapters.length === 0 || !engine.book) {
      return BookCatalogRefresh.failure(engine.lastTocRefreshError || '没有取到目录');
    }
    const chapters = engine.chapters.slice();
    console.info(`[CatalogRefresh] chapters=${before.length}->${chapters.length}`);
    return {
      ok: true,
      message: '',
      added: Math.max(0, chapters.length - before.length),
      changed: !BookChapterUpdate.sameStoredCatalog(before, chapters),
      chapters: chapters,
      book: engine.book,
      baseVariable: baseVariable
    };
  }

  private static failure(message: string): BookCatalogRefreshResult {
    const reason = (message || '').split('\n')[0].trim() || '未知错误';
    console.warn('[CatalogRefresh] 目录没有取到:', reason);
    return { ok: false, message: reason, added: 0, changed: false, chapters: [], book: null, baseVariable: '' };
  }
}
