import { BookChapter } from '@legado/sourceengine';

export class BookChapterUpdate {
  /** A first catalog, a renamed last chapter, or a shortened catalog is not an update. */
  static hasNewChapters(previous: BookChapter[], next: BookChapter[]): boolean {
    if (previous.length === 0 || next.length < previous.length) return false;
    const oldLast = previous[previous.length - 1];
    const newLast = next[next.length - 1];
    if (oldLast.url && oldLast.url === newLast.url) return false;
    if (oldLast.title.trim() === newLast.title.trim()) return false;
    if (next.length > previous.length) return true;
    // Some sources keep a fixed-size rolling catalog. Require the old tail before the new tail.
    return !!oldLast.url && next.slice(0, -1).some((chapter: BookChapter): boolean =>
      chapter.url === oldLast.url);
  }

  /**
   * 详情页给的“最新”和目录最后一章对不上，说明目录可能落后。两边写法常常不同（“更新至第4集”与“第4集”），
   * 一边包含另一边就算对上；包含的那段前后不能再接数字，免得把“第14集”认成“4集”。
   */
  static latestDiffers(latest: string, lastTitle: string): boolean {
    const a = (latest || '').replace(/\s+/g, '').toLowerCase();
    const b = (lastTitle || '').replace(/\s+/g, '').toLowerCase();
    if (!a || !b) return false;
    return !BookChapterUpdate.containsWhole(a, b) && !BookChapterUpdate.containsWhole(b, a);
  }

  private static containsWhole(text: string, part: string): boolean {
    const numeral = /[0-9零〇一二两三四五六七八九十百千万]/;
    for (let at = text.indexOf(part); at >= 0; at = text.indexOf(part, at + 1)) {
      const before = at > 0 && numeral.test(text.charAt(at - 1)) && numeral.test(part.charAt(0));
      if (!before && !numeral.test(text.charAt(at + part.length))) return true;
    }
    return false;
  }

  /**
   * 两份目录在 book_chapters 表里存的每一列都相同时为 true。目录刷新据此跳过整表删除重插，
   * 也就保住了按目录算好的分页缓存；任何一列不同（含坏链接修复）都照常重写。
   */
  static sameStoredCatalog(previous: BookChapter[], next: BookChapter[]): boolean {
    if (previous.length !== next.length || previous.length === 0) return false;
    for (let i = 0; i < next.length; i++) {
      const a = previous[i];
      const b = next[i];
      if ((a.url || '') !== (b.url || '') || (a.title || '') !== (b.title || '') ||
        (a.bookUrl || '') !== (b.bookUrl || '') || (a.index || 0) !== (b.index || 0) ||
        !!a.isVip !== !!b.isVip || !!a.isPay !== !!b.isPay ||
        (a.resourceUrl || '') !== (b.resourceUrl || '') || (a.tag || '') !== (b.tag || '') ||
        (a.start || 0) !== (b.start || 0) || (a.end || 0) !== (b.end || 0) ||
        (a.variable || '') !== (b.variable || '')) {
        return false;
      }
    }
    return true;
  }
}
