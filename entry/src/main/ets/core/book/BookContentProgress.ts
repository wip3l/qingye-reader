import { Book } from '@legado/sourceengine';
import { BookContentScale } from '../reader/BookContentScale';

/**
 * 全书进度按内容多少折算的书（与 BookOrbit 书库同步进度的书，见 BookOrbitProgressSync），两边显示的百分比才一致；
 * 其他书照旧每章等权。
 *
 * 开书时算出的起点表（见 BookContentScale）按书记在进程内，阅读页用它显示和跳转；存进度时把当前章的起止写到书上，
 * 书架、桌面卡片这些地方只有书、没有目录，读书上这一份。
 */
export class BookContentProgress {
  /** 当前章在全书里的起止，写作“章序|起点|终点”。 */
  static readonly VARIABLE_KEY: string = 'readProgressContentSpan';
  private static readonly MAX_BOOKS: number = 12;
  /** 值为空数组表示已经确认这本书按章等权。 */
  private static books: Map<string, number[]> = new Map();

  /** 记下这本书的起点表；空数组表示按章等权，下次存进度时书上那一份也会清掉。 */
  static remember(bookUrl: string, starts: number[]): void {
    if (!bookUrl) return;
    BookContentProgress.books.delete(bookUrl);
    BookContentProgress.books.set(bookUrl, starts);
    while (BookContentProgress.books.size > BookContentProgress.MAX_BOOKS) {
      const oldest = BookContentProgress.books.keys().next().value as string;
      BookContentProgress.books.delete(oldest);
    }
  }

  /** 这本书的起点表；没有算过、按章等权或章数对不上时返回空数组。 */
  static startsOf(bookUrl: string, chapterCount: number): number[] {
    const starts = BookContentProgress.books.get(bookUrl);
    return starts && BookContentScale.usable(starts, chapterCount) ? starts : [];
  }

  /** 这一章在全书里的 [起点, 终点]；这本书按章等权，或还不知道时返回空数组。 */
  static span(book: Book | null, chapterIndex: number, chapterCount: number): number[] {
    if (!book) return [];
    const starts = BookContentProgress.books.get(book.bookUrl);
    if (starts) {
      return BookContentScale.usable(starts, chapterCount) && chapterIndex >= 0 && chapterIndex < chapterCount ?
        [starts[chapterIndex], starts[chapterIndex + 1]] : [];
    }
    return BookContentProgress.decode(book.getVariable(BookContentProgress.VARIABLE_KEY), chapterIndex);
  }

  /** 存进度时一起写：book 的当前章要已经是 chapterIndex。还没确认过口径的书不动书上原有的一份。 */
  static write(book: Book, chapterIndex: number): void {
    const starts = BookContentProgress.books.get(book.bookUrl);
    if (!starts) return;
    const known = starts.length > 1 && chapterIndex >= 0 && chapterIndex + 1 < starts.length;
    const value = known ?
      `${chapterIndex}|${BookContentProgress.round(starts[chapterIndex])}|${BookContentProgress.round(starts[chapterIndex + 1])}` :
      '';
    if (book.getVariable(BookContentProgress.VARIABLE_KEY) !== value) {
      book.putVariable(BookContentProgress.VARIABLE_KEY, value);
    }
  }

  /** 书上存的进度对应的全书百分比（0..100）；这本书按章等权时返回 -1，由调用方按原来的办法算。 */
  static percent(book: Book): number {
    if (!Book.hasStartedReading(book)) return -1;
    const chapterIndex = book.durChapterIndex;
    const span = BookContentProgress.span(book, chapterIndex, book.totalChapterNum);
    if (span.length !== 2) return -1;
    let ratio = 0;
    const pageCount = Number.parseInt(book.getVariable('readProgressPageCount'));
    if (Number.parseInt(book.getVariable('readProgressChapterIndex')) === chapterIndex &&
      Number.isFinite(pageCount) && pageCount > 0 && Number.isFinite(book.durChapterPos)) {
      ratio = Math.min(Math.max(book.durChapterPos + 1, 1), pageCount) / pageCount;
    }
    return Math.max(0, Math.min(100, BookContentScale.between(span[0], span[1], ratio) * 100));
  }

  private static decode(value: string, chapterIndex: number): number[] {
    const parts = (value || '').split('|');
    if (parts.length !== 3 || Number.parseInt(parts[0]) !== chapterIndex) return [];
    const start = Number(parts[1]);
    const end = Number(parts[2]);
    return parts[1] && parts[2] && start >= 0 && end >= start && end <= 1 ? [start, end] : [];
  }

  private static round(value: number): number {
    return Math.round(value * 1000000) / 1000000;
  }
}
