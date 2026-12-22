/**
 * 正文里不可见的格式字符：零宽空格、零宽（非）连接符、方向标记、词连接符、BOM 等。
 *
 * 有的书源在汉字之间夹这类字符。它们本身不占宽度，但系统排版引擎两端对齐时优先加宽汉字与非汉字的交界，
 * 夹一个就在两个汉字之间撑出最多三分之一个字的空隙，所以排版前要从显示文字里去掉（见 ReaderV2DocumentParser）。
 * 源文本保持原样：进度、书签、划线都按源文本的字符偏移保存。
 *
 * 用 U+200D 拼成的表情组合，以及阿拉伯文、印地文等要靠它们才能正确显示，只有挨着中日韩文字的才去掉。
 */
export class ReaderInvisibleText {
  /** 正则字符集合的内容，供其他模块拼表达式。 */
  static readonly CHARS: string = '\\u200B-\\u200F\\u202A-\\u202E\\u2060-\\u2064\\u2066-\\u2069\\uFEFF';

  private static readonly ANY: RegExp = new RegExp(`[${ReaderInvisibleText.CHARS}]`);
  private static readonly ALL: RegExp = new RegExp(`[${ReaderInvisibleText.CHARS}]+`, 'g');
  /** 判断一处挨着什么文字时，最多越过几个标点、数字、空格。 */
  private static readonly MAX_NEUTRAL: number = 16;

  private static readonly SIDE_EDGE: number = 0;
  private static readonly SIDE_CJK: number = 1;
  private static readonly SIDE_OTHER: number = 2;

  static isInvisible(char: string): boolean {
    const code = char.charCodeAt(0);
    return (code >= 0x200B && code <= 0x200F) || (code >= 0x202A && code <= 0x202E) ||
      (code >= 0x2060 && code <= 0x2064) || (code >= 0x2066 && code <= 0x2069) || code === 0xFEFF;
  }

  static has(text: string): boolean {
    return ReaderInvisibleText.ANY.test(text || '');
  }

  /** 全部去掉，只用于比较和摘录。 */
  static strip(text: string): string {
    return (text || '').replace(ReaderInvisibleText.ALL, '');
  }

  /** text 的 [start, end) 里显示时要去掉的区间，依次是起点、终点（相对 text）。 */
  static hiddenRanges(text: string, start: number, end: number): number[] {
    const ranges: number[] = [];
    let index = start;
    while (index < end) {
      if (!ReaderInvisibleText.isInvisible(text.charAt(index))) {
        index++;
        continue;
      }
      const from = index;
      while (index < end && ReaderInvisibleText.isInvisible(text.charAt(index))) index++;
      const before = ReaderInvisibleText.side(text, from - 1, -1, start, end);
      const after = before === ReaderInvisibleText.SIDE_CJK ? before :
        ReaderInvisibleText.side(text, index, 1, start, end);
      if (before === ReaderInvisibleText.SIDE_CJK || after === ReaderInvisibleText.SIDE_CJK ||
        (before === ReaderInvisibleText.SIDE_EDGE && after === ReaderInvisibleText.SIDE_EDGE)) {
        ranges.push(from, index);
      }
    }
    return ranges;
  }

  /** 显示用的文字，与 hiddenRanges 同一规则。 */
  static visible(text: string): string {
    if (!ReaderInvisibleText.has(text)) return text || '';
    const ranges = ReaderInvisibleText.hiddenRanges(text, 0, text.length);
    let result = '';
    let cursor = 0;
    for (let index = 0; index < ranges.length; index += 2) {
      result += text.substring(cursor, ranges[index]);
      cursor = ranges[index + 1];
    }
    return result + text.substring(cursor);
  }

  /** 从 index 往 step 方向看同一行里最近的文字：中日韩、其他文字，或到了行边。 */
  private static side(text: string, index: number, step: number, start: number, end: number): number {
    let neutral = 0;
    for (let at = index; at >= start && at < end && neutral <= ReaderInvisibleText.MAX_NEUTRAL; at += step) {
      let code = text.charCodeAt(at);
      if (code === 0x0A || code === 0x0D) return ReaderInvisibleText.SIDE_EDGE;
      if (code >= 0xDC00 && code <= 0xDFFF && at > start) {
        code = text.codePointAt(at - 1) ?? code;
      } else if (code >= 0xD800 && code <= 0xDBFF) {
        code = text.codePointAt(at) ?? code;
      }
      if (ReaderInvisibleText.isCjk(code)) return ReaderInvisibleText.SIDE_CJK;
      if (!ReaderInvisibleText.isNeutral(code)) return ReaderInvisibleText.SIDE_OTHER;
      neutral++;
    }
    return ReaderInvisibleText.SIDE_EDGE;
  }

  /** 汉字、假名、谚文与全角标点。 */
  private static isCjk(code: number): boolean {
    return (code >= 0x2E80 && code <= 0x9FFF) || (code >= 0xAC00 && code <= 0xD7A3) ||
      (code >= 0xF900 && code <= 0xFAFF) || (code >= 0xFE30 && code <= 0xFE4F) ||
      (code >= 0xFF00 && code <= 0xFFEF) || (code >= 0x20000 && code <= 0x3FFFF);
  }

  /** 各种文字共用的标点、数字、空格，看不出挨着的是什么文字，要接着往外看。 */
  private static isNeutral(code: number): boolean {
    if (code < 0x80) return !((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A));
    return (code >= 0xA0 && code <= 0xBF) || (code >= 0x2000 && code <= 0x206F) || code === 0xFEFF;
  }
}
