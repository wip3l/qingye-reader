import { Book } from '@legado/sourceengine';

export class BookshelfSortHelper {
  /**
   * 从书架打开的书在阅读期间按打开时的阅读时间排：阅读页保存进度、书架在后面刷新都不会把它挪走，
   * 关书时封面才缩得回点开的那一格；回到书架后由书架放开，再把它挪到新位置。进程内单例。
   */
  private static heldReadTimes: Map<string, number> = new Map<string, number>();
  /** 按住的阅读时间每变一次加一；按阅读时间排好的结果拿它判断还能不能接着用。 */
  static heldRevision: number = 0;

  static holdReadTime(book: Book): void {
    BookshelfSortHelper.heldRevision++;
    BookshelfSortHelper.heldReadTimes.clear();
    if (!book.bookUrl) return;
    BookshelfSortHelper.heldReadTimes.set(book.bookUrl, BookshelfSortHelper.getBookReadTime(book));
  }

  static heldReadTime(bookUrl: string): number | undefined {
    return BookshelfSortHelper.heldReadTimes.get(bookUrl);
  }

  static releaseReadTimes(): void {
    if (BookshelfSortHelper.heldReadTimes.size > 0) BookshelfSortHelper.heldRevision++;
    BookshelfSortHelper.heldReadTimes.clear();
  }

  /**
   * 假定这本书的阅读时间是 time 再算一遍（关书时书架还没刷新，先看它读完会排到哪），算完恢复原样。
   * 前后各进一次版本：按版本认缓存的结果不会把假定的和真的混在一起。
   */
  static withReadTime<T>(bookUrl: string, time: number, run: () => T): T {
    const held = BookshelfSortHelper.heldReadTimes.get(bookUrl);
    BookshelfSortHelper.heldReadTimes.set(bookUrl, time);
    BookshelfSortHelper.heldRevision++;
    try {
      return run();
    } finally {
      if (held === undefined) BookshelfSortHelper.heldReadTimes.delete(bookUrl);
      else BookshelfSortHelper.heldReadTimes.set(bookUrl, held);
      BookshelfSortHelper.heldRevision++;
    }
  }

  static getBookUpdateTime(book: Book): number {
    return Number.isFinite(book.confirmedChapterUpdateTime) ? Math.max(0, book.confirmedChapterUpdateTime) : 0;
  }

  static sortByRecentRead(books: Book[]): Book[] {
    return [...books].sort((a: Book, b: Book) => BookshelfSortHelper.compareRecentRead(a, b));
  }

  static getRecentReadBooks(books: Book[], count: number): Book[] {
    return BookshelfSortHelper.sortByRecentRead(books).slice(0, Math.max(0, count));
  }

  /** 只从当前可见快照选真实读过的书，未读书不补位；去重在截取之前。 */
  static getPinnedRecentReadBooks(books: Book[], count: number): Book[] {
    const sorted = [...books].filter((book: Book) => !!book.bookUrl.trim() &&
      BookshelfSortHelper.getBookReadTime(book) > 0);
    sorted.sort((a: Book, b: Book) => BookshelfSortHelper.compareRecentRead(a, b) ||
      a.bookUrl.localeCompare(b.bookUrl));
    const seen = new Set<string>();
    const result: Book[] = [];
    const limit = Number.isInteger(count) && count >= 1 && count <= 5 ? count : 1;
    for (const book of sorted) {
      const key = book.bookUrl.trim();
      if (seen.has(key)) continue;
      seen.add(key);
      result.push(book);
      if (result.length === limit) break;
    }
    return result;
  }

  static compareRecentRead(a: Book, b: Book): number {
    const readDiff = BookshelfSortHelper.getBookReadTime(b) - BookshelfSortHelper.getBookReadTime(a);
    if (readDiff !== 0) {
      return readDiff;
    }
    return BookshelfSortHelper.getBookAddTime(b) - BookshelfSortHelper.getBookAddTime(a);
  }

  /**
   * Add-to-shelf timestamp. This must never fall back to a reading timestamp:
   * durChapterTime is rewritten on every page turn, so using it here made "新加入"
   * and the recent-read tie-breaker silently degrade into a second read-time sort.
   */
  static getBookAddTime(book: Book): number {
    return book.shelfModifiedTime || book.latestChapterTime || book.lastCheckTime || 0;
  }

  /**
   * Last-read timestamp used as the "新阅读" sort key.
   *
   * This intentionally does NOT gate on Book.hasStartedReading(). That gate answers a display
   * question ("should the card say 未读?"), and it can be false for a book that was genuinely just
   * read: the readStarted/lastReadTime entries live in the variable JSON, which older importers and
   * repairOversizedImportedBookData() can reset to '{}', and durChapterIndex/durChapterPos are both
   * 0 for anyone still on the first page. Gating the sort on it forced such a book to readTime 0 and
   * sank it to the bottom of 新阅读 even though its durChapterTime was the newest on the shelf.
   *
   * A never-opened book still has durChapterTime > 0 because the Book constructor seeds it, so an
   * explicit lastReadTime is preferred and durChapterTime is the fallback evidence of a real read.
   */
  static getBookReadTime(book: Book): number {
    const held = BookshelfSortHelper.heldReadTimes.get(book.bookUrl);
    return held !== undefined ? held : BookshelfSortHelper.getSavedReadTime(book);
  }

  /** 书上记的阅读时间，不看有没有按住（见 holdReadTime）。 */
  static getSavedReadTime(book: Book): number {
    const lastReadTime = BookshelfSortHelper.parseBookTime(book.getVariable('lastReadTime'));
    if (lastReadTime > 0) {
      return lastReadTime;
    }
    if (!Book.hasStartedReading(book)) {
      // No explicit read marker and no chapter/page progress: treat as never read so it stays
      // below books the user actually opened, even though the constructor seeded durChapterTime.
      return 0;
    }
    return book.durChapterTime || 0;
  }

  static parseBookTime(value: string): number {
    const time = Number(value);
    return time > 0 ? time : 0;
  }
}
