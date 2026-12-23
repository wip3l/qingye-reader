/**
 * 段评画线：不画段末的小气泡，改在有评论的段落文字下画线，点到线上的字打开评论。
 * 这里只有纯规则：哪些段落要画（档位）、线画在哪几个字下（范围）、点在哪里算数，以及线条外观的存取。
 * 气泡、画线、不显示三选一存在 ReaderCommentCardSettings 的段评项里，换样式要重新排版；线条、颜色、档位
 * 单独存一个键，改了只重画正文。
 */

export class ReaderCommentLineSettings {
  /** 画哪些段：hot 热门、more 较多、all 全部。 */
  tier: string = 'hot';
  /** dotted 点线、dashed 虚线、solid 实线、wavy 波浪。 */
  style: string = 'dotted';
  /** text 跟随正文、accent 强调色。 */
  color: string = 'text';
}

/** 交给绘制器的参数，长度都是像素。 */
export class ReaderCommentLineSpec {
  style: string = 'dotted';
  color: number = 0;
  /** 1vp 的像素数，线粗、点距都按它换算，与字号无关。 */
  unitPx: number = 1;
}

/** 一个段落里的一处：要画线的评论入口，或要避开的气泡、按钮。偏移是文档的显示偏移。 */
export class ReaderCommentLineEntry {
  start: number = 0;
  end: number = 0;
  marker: string = '';
  /** 评论条数；书源没给时为 -1。 */
  count: number = -1;
  /** 仍显示在正文里的气泡或按钮，线画到它为止。 */
  obstacle: boolean = false;

  constructor(start: number, end: number, marker: string, count: number, obstacle: boolean = false) {
    this.start = start;
    this.end = end;
    this.marker = marker;
    this.count = count;
    this.obstacle = obstacle;
  }
}

/** 一段要画线的文字。 */
export class ReaderCommentLineRange {
  displayStart: number = 0;
  displayEnd: number = 0;
  marker: string = '';
  count: number = -1;

  constructor(displayStart: number, displayEnd: number, marker: string, count: number) {
    this.displayStart = displayStart;
    this.displayEnd = displayEnd;
    this.marker = marker;
    this.count = count;
  }
}

export class ReaderCommentLine {
  static readonly TIERS: string[] = ['hot', 'more', 'all'];
  static readonly TIER_LABELS: string[] = ['热门', '较多', '全部'];
  static readonly STYLES: string[] = ['dotted', 'dashed', 'solid', 'wavy'];
  static readonly STYLE_LABELS: string[] = ['点线', '虚线', '实线', '波浪'];
  static readonly COLORS: string[] = ['text', 'accent'];
  static readonly COLOR_LABELS: string[] = ['跟随正文', '强调色'];
  static readonly DEFAULT: string = 'hot,dotted,text';
  /** “较多”的条数下限，也是“热门”再少也要有的条数。 */
  static readonly MANY: number = 5;
  /** 热门占一章里有评论段落的比例。 */
  static readonly HOT_SHARE: number = 0.25;
  /** 正文左右各这么宽的一条，点按动作是翻页时点到线也照常翻页。 */
  static readonly EDGE_SHARE: number = 0.2;
  private static readonly BLANK: RegExp = /[\s\u3000\u00A0\u2060\u200B]/;

  static decode(raw: string): ReaderCommentLineSettings {
    const parts = (raw || '').split(',').map((part: string): string => part.trim());
    const settings = new ReaderCommentLineSettings();
    if (ReaderCommentLine.TIERS.includes(parts[0] || '')) settings.tier = parts[0];
    if (ReaderCommentLine.STYLES.includes(parts[1] || '')) settings.style = parts[1];
    if (ReaderCommentLine.COLORS.includes(parts[2] || '')) settings.color = parts[2];
    return settings;
  }

  static encode(tier: string, style: string, color: string): string {
    const settings = ReaderCommentLine.decode(`${tier},${style},${color}`);
    return `${settings.tier},${settings.style},${settings.color}`;
  }

  static normalize(raw: string): string {
    const settings = ReaderCommentLine.decode(raw);
    return ReaderCommentLine.encode(settings.tier, settings.style, settings.color);
  }

  /** 入口文字末尾的条数，“99+”算 100；没写条数为 -1。 */
  static countOf(label: string): number {
    const match = (label || '').trim().match(/(99\+|\d+)\s*$/);
    if (!match) return -1;
    return match[1] === '99+' ? 100 : Number.parseInt(match[1], 10);
  }

  /**
   * 一章里画线要达到的条数。counts 是整章各段的条数，没写条数的（-1）和 0 条的不参与排名。
   * 热门取条数最多的约四分之一，同时不少于 MANY 条；条数并列在这条界线上时会一起画。
   */
  static threshold(tier: string, counts: number[]): number {
    if (tier === 'all') return 1;
    if (tier === 'more') return ReaderCommentLine.MANY;
    const ranked = counts.filter((count: number): boolean => count > 0)
      .sort((left: number, right: number): number => right - left);
    if (ranked.length === 0) return ReaderCommentLine.MANY;
    const keep = Math.max(1, Math.round(ranked.length * ReaderCommentLine.HOT_SHARE));
    return Math.max(ReaderCommentLine.MANY, ranked[keep - 1]);
  }

  /** 书源没给条数时无从比较，照画；写明 0 条的不画。 */
  static visible(count: number, threshold: number): boolean {
    return count < 0 || (count > 0 && count >= threshold);
  }

  /**
   * 一个段落里各入口对应的文字。入口跟在它评论的文字后面，所以取上一个入口之后到这个入口之前；
   * 入口写在段首、前面没有文字时取它后面的文字。首尾空白（段首缩进）不画，仍显示着的气泡和按钮下面不画。
   * 紧挨着的几个入口评论的是同一段文字，点开第一个，条数取最大的。
   */
  static ranges(text: string, blockStart: number, blockEnd: number,
    entries: ReaderCommentLineEntry[]): ReaderCommentLineRange[] {
    const result: ReaderCommentLineRange[] = [];
    let pieces: ReaderCommentLineRange[] = [];
    let latest: ReaderCommentLineRange[] = [];
    let leading: ReaderCommentLineEntry | null = null;
    let cursor = blockStart;
    const collect = (from: number, to: number): void => {
      let start = Math.max(blockStart, from);
      let end = Math.min(blockEnd, to);
      while (start < end && ReaderCommentLine.BLANK.test(text.charAt(start))) start++;
      while (end > start && ReaderCommentLine.BLANK.test(text.charAt(end - 1))) end--;
      if (end > start) pieces.push(new ReaderCommentLineRange(start, end, '', -1));
    };
    const assign = (entry: ReaderCommentLineEntry): void => {
      for (const piece of pieces) {
        piece.marker = entry.marker;
        piece.count = entry.count;
        result.push(piece);
      }
      latest = pieces;
      pieces = [];
    };
    for (const entry of entries) {
      collect(cursor, entry.start);
      cursor = Math.max(cursor, entry.end);
      if (entry.obstacle) continue;
      if (pieces.length > 0) {
        assign(entry);
      } else if (latest.length > 0) {
        for (const range of latest) range.count = Math.max(range.count, entry.count);
      } else if (!leading) {
        leading = entry;
      }
    }
    if (leading && result.length === 0) {
      collect(cursor, blockEnd);
      assign(leading);
    }
    return result;
  }

  /** 从 [start, end) 里去掉 covered 各段（成对的 [开始, 结束)），返回剩下的各段。 */
  static subtract(start: number, end: number, covered: number[]): number[] {
    let rest: number[] = [start, end];
    for (let index = 0; index + 1 < covered.length; index += 2) {
      const from = covered[index];
      const to = covered[index + 1];
      const next: number[] = [];
      for (let piece = 0; piece + 1 < rest.length; piece += 2) {
        if (to <= rest[piece] || from >= rest[piece + 1]) {
          next.push(rest[piece], rest[piece + 1]);
          continue;
        }
        if (from > rest[piece]) next.push(rest[piece], from);
        if (to < rest[piece + 1]) next.push(to, rest[piece + 1]);
      }
      rest = next;
    }
    return rest;
  }

  /** 点到线上时要不要打开评论：两侧各留一条照常翻页，点按动作不是翻页的地方都可以点。 */
  static tapOpens(x: number, width: number, turnsPage: boolean): boolean {
    if (!turnsPage || width <= 0) return true;
    return x >= width * ReaderCommentLine.EDGE_SHARE && x <= width * (1 - ReaderCommentLine.EDGE_SHARE);
  }
}
