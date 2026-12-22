import { BookChapter } from '@legado/sourceengine';
import { ReaderMarkerScan } from './ReaderMarkerScan';

/**
 * 目录里显示的章节字数。书源目录给了字数（章节变量 wordCount）时用书源的；没给的，按缓存正文算出的字数显示，
 * 只在这一章仍有缓存时显示。算出的字数在写入正文缓存时存进 book_contents.contentChars，读各章缓存时间时一并取回，
 * 按书记在进程内，打开目录不读正文。
 */
export class ChapterWordCounts {
  private static readonly MAX_BOOKS: number = 12;
  private static books: Map<string, Map<number, number>> = new Map();

  /**
   * 只数文字：去掉图片、段评按钮等占位标记、HTML 标签和实体，空白不算，代理对算一个字。
   * 标记名里带数字（LEGADO_READER_ACTION_V3），段评标记每段一个、带编码后的热评，漏去掉会把字数撑大好几倍。
   */
  static count(content: string): number {
    if (!content) return 0;
    // 逐字扫描，不用正则：标记载荷可能很长（内嵌 base64 图片），方舟正则的惰性匹配每越过一个字都压一次回溯状态，
    // 章末卡片在主线程分页时数字数，曾因此卡死十秒、内存涨几百 MB。去标记、去标签、去实体的结果与原先三条正则一致。
    const text = ChapterWordCounts.stripTags(ReaderMarkerScan.replace(content, ''));
    let total = 0;
    for (let i = 0; i < text.length; i++) {
      const code = text.charCodeAt(i);
      if (code === 0x26) {
        const end = ChapterWordCounts.entityEnd(text, i);
        if (end > i) {
          i = end;
          continue;
        }
      }
      if (code >= 0xDC00 && code <= 0xDFFF) continue;
      if (code <= 0x20 || code === 0x3000 || code === 0xA0 || code === 0xFEFF ||
        (code >= 0x2000 && code <= 0x200B) || code === 0x2028 || code === 0x2029) {
        continue;
      }
      total++;
    }
    return total;
  }

  /** 去掉 <…>：从 < 到其后第一个 >；没有 > 的 < 原样留下。 */
  private static stripTags(text: string): string {
    let lt = text.indexOf('<');
    if (lt < 0) return text;
    const parts: string[] = [];
    let from = 0;
    while (lt >= 0) {
      const gt = text.indexOf('>', lt + 1);
      if (gt < 0) break;
      parts.push(text.substring(from, lt));
      from = gt + 1;
      lt = text.indexOf('<', from);
    }
    if (from === 0) return text;
    parts.push(text.substring(from));
    return parts.join('');
  }

  /** start 处的 & 是 &#数字; &#x十六进制; &字母; 之一时返回分号位置，否则返回 -1。 */
  private static entityEnd(text: string, start: number): number {
    let p = start + 1;
    if (p >= text.length) return -1;
    let code = text.charCodeAt(p);
    if (code === 0x23) {
      p++;
      let digits = p;
      while (p < text.length && ChapterWordCounts.isDigit(text.charCodeAt(p))) p++;
      if (p > digits && p < text.length && text.charCodeAt(p) === 0x3B) return p;
      p = start + 2;
      if (p >= text.length || text.charCodeAt(p) !== 0x78) return -1;
      p++;
      digits = p;
      while (p < text.length && ChapterWordCounts.isHexDigit(text.charCodeAt(p))) p++;
      return p > digits && p < text.length && text.charCodeAt(p) === 0x3B ? p : -1;
    }
    const letters = p;
    while (p < text.length) {
      code = text.charCodeAt(p);
      if (!((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A))) break;
      p++;
    }
    return p > letters && p < text.length && text.charCodeAt(p) === 0x3B ? p : -1;
  }

  private static isDigit(code: number): boolean {
    return code >= 0x30 && code <= 0x39;
  }

  private static isHexDigit(code: number): boolean {
    return ChapterWordCounts.isDigit(code) || (code >= 0x41 && code <= 0x46) || (code >= 0x61 && code <= 0x66);
  }

  /** 用一本书全部缓存章节的字数替换进程内记录；值小于 0 表示还没补算。 */
  static replaceBook(bookUrl: string, counts: Map<number, number>): void {
    if (!bookUrl) return;
    ChapterWordCounts.books.delete(bookUrl);
    ChapterWordCounts.books.set(bookUrl, counts);
    while (ChapterWordCounts.books.size > ChapterWordCounts.MAX_BOOKS) {
      const oldest = ChapterWordCounts.books.keys().next().value as string;
      ChapterWordCounts.books.delete(oldest);
    }
  }

  /** 单章写入缓存后记下字数；这本书还没读过整本记录时不新建，等下次读目录。 */
  static remember(bookUrl: string, chapterIndex: number, count: number): void {
    const counts = ChapterWordCounts.books.get(bookUrl);
    if (counts) counts.set(chapterIndex, count);
  }

  /**
   * 全书各章字数，按章序排；有一章还没算过字数就返回空数组（按字数折算全书进度时用，缺一章就不准）。
   * 封面、插图页这类没有文字的章记 0。
   * 只看进程内记录，要先读过这本书的缓存时间表（AppDatabase.getBookChapterCacheDateMap）。
   */
  static weights(bookUrl: string, chapterCount: number): number[] {
    const counts = ChapterWordCounts.books.get(bookUrl);
    if (!counts || chapterCount <= 0) return [];
    const result: number[] = [];
    for (let i = 0; i < chapterCount; i++) {
      const count = counts.get(i);
      if (count === undefined || count < 0) return [];
      result.push(count);
    }
    return result;
  }

  static countOf(chapter: BookChapter, bookUrl: string): number {
    if (!chapter || chapter.cacheDate <= 0) return 0;
    const counts = ChapterWordCounts.books.get(bookUrl || chapter.bookUrl);
    const count = counts ? counts.get(chapter.index) : undefined;
    return count !== undefined && count > 0 ? count : 0;
  }

  static format(count: number): string {
    if (count >= 10000) {
      const wan = Math.round(count / 1000) / 10;
      return `${wan}万字`;
    }
    return `${count}字`;
  }

  /** 章节名下面一行：书源给的更新时间、字数；书源没给字数时补上缓存正文的字数。 */
  static metaText(chapter: BookChapter, bookUrl: string): string {
    const base = BookChapter.metaTextOf(chapter);
    if (ChapterWordCounts.hasSourceWordCount(chapter)) return base;
    const count = ChapterWordCounts.countOf(chapter, bookUrl);
    if (count <= 0) return base;
    const words = ChapterWordCounts.format(count);
    return base ? `${base} · ${words}` : words;
  }

  private static hasSourceWordCount(chapter: BookChapter): boolean {
    const variable = chapter ? chapter.variable : '';
    if (!variable || variable.indexOf('"wordCount"') < 0) return false;
    try {
      const parsed = JSON.parse(variable) as Record<string, Object>;
      return String(parsed['wordCount'] ?? '').trim().length > 0;
    } catch (e) {
      return false;
    }
  }
}
