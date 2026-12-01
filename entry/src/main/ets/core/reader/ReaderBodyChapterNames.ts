import { ReaderActionMarker } from '@legado/sourceengine';

/** 正文里的一个章节名行：offset 是它在排版正文里的起点（缩进之后）。 */
export class ReaderBodyChapterHeading {
  offset: number = 0;
  text: string = '';

  constructor(offset: number, text: string) {
    this.offset = offset;
    this.text = text;
  }
}

/**
 * “按正文章名显示”（网络书按书开关）：书源把一章拆成两半、目录章名和正文对不上时，不改目录，只在排版时
 * 把正文里自己写的“第N章”当章节名：章首不排书源章名，正文里的章名行排成标题，页眉页脚显示这一页所在的正文章名。
 * 书源章节、章节序号、缓存和进度都不动，所以多设备同步不受影响。纯逻辑，不依赖 ArkUI。
 */
export class ReaderBodyChapterNames {
  /** 书籍变量：'1' 为开启。 */
  static readonly VARIABLE: string = 'readerBodyChapterNames';
  private static readonly PREFIX: RegExp =
    /^第\s*([0-9０-９]+|[一二三四五六七八九十百千万零〇两]+)\s*[章回节節]/;
  /** 章节名行最多多长；正文句子以“第二章”开头时一般更长，也会带句中标点。 */
  private static readonly MAX_LENGTH: number = 30;
  private static readonly INDENT: RegExp = /^[ \t　]+/;

  static enabled(value: string): boolean {
    return value === '1';
  }

  /** 去掉交互标记和首尾空白后的章节名行文字；不是章节名行返回空串。 */
  static headingText(line: string): string {
    const plain = ReaderActionMarker.strip(line || '').replace(/^[\s　]+|[\s　]+$/g, '');
    if (!plain || plain.length > ReaderBodyChapterNames.MAX_LENGTH ||
      !ReaderBodyChapterNames.PREFIX.test(plain) || /[，,。；;]/.test(plain)) {
      return '';
    }
    return plain;
  }

  /** 排版正文里所有章节名行，按出现顺序。 */
  static find(text: string): ReaderBodyChapterHeading[] {
    const result: ReaderBodyChapterHeading[] = [];
    const source = text || '';
    let start = 0;
    while (start <= source.length) {
      let end = source.indexOf('\n', start);
      if (end < 0) end = source.length;
      const line = source.substring(start, end);
      const heading = ReaderBodyChapterNames.headingText(line);
      if (heading) {
        const indent = ReaderBodyChapterNames.INDENT.exec(line);
        result.push(new ReaderBodyChapterHeading(start + (indent ? indent[0].length : 0), heading));
      }
      start = end + 1;
    }
    return result;
  }

  /** 章节名行不要段首缩进，和章节标题一样顶格；其他行原样。 */
  static unindentHeadings(text: string): string {
    if (!text) return text;
    return text.split('\n').map((line: string): string =>
      ReaderBodyChapterNames.headingText(line) ? line.replace(ReaderBodyChapterNames.INDENT, '') : line).join('\n');
  }

  /** offset 处（含）之前最后一个章节名；之前没有返回空串。 */
  static nameAt(headings: ReaderBodyChapterHeading[], offset: number): string {
    let name = '';
    for (const heading of headings) {
      if (heading.offset > offset) break;
      name = heading.text;
    }
    return name;
  }

  /**
   * 本章开头是上一章的后半段、又不知道上一章最后的章名时，按本章第一个章名往前推一章：“第22章 xx”→“第21章”。
   * 只认阿拉伯数字；推不出返回空串。
   */
  static previousName(firstHeading: string): string {
    const match = /^第\s*([0-9０-９]+)\s*([章回节節])/.exec(firstHeading || '');
    if (!match) return '';
    const digits = match[1].replace(/[０-９]/g, (char: string): string =>
      String.fromCharCode(char.charCodeAt(0) - 0xFEE0));
    const value = Number(digits);
    if (!Number.isFinite(value) || value <= 1) return '';
    return `第${value - 1}${match[2]}`;
  }

  /**
   * 开关前后正文只是章首多了或少了一行标题、标题行缩进变了：取 offset 处往后一小段文字，在新正文里找离原位置
   * 最近的同一段，返回它的位置；找不到时按比例估。
   */
  static mapOffsetBySnippet(from: string, offset: number, to: string): number {
    if (!to) return 0;
    let start = Math.max(0, Math.min(offset, from.length));
    while (start < from.length && /[\s　]/.test(from.charAt(start))) start++;
    // 只取到行末：标题行的缩进可能变了，跨行的片段在新正文里会对不上。
    let snippet = from.substring(start, start + 24);
    const lineEnd = snippet.indexOf('\n');
    if (lineEnd >= 0) snippet = snippet.substring(0, lineEnd);
    if (snippet.length >= 4) {
      let best = -1;
      let index = to.indexOf(snippet);
      while (index >= 0) {
        if (best < 0 || Math.abs(index - start) < Math.abs(best - start)) best = index;
        index = to.indexOf(snippet, index + 1);
      }
      if (best >= 0) return best;
    }
    return from.length > 0 ? Math.min(to.length, Math.round(start / from.length * to.length)) : 0;
  }
}
