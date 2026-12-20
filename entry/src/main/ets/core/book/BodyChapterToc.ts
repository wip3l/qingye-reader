import { ReaderActionMarker } from '@legado/sourceengine';

/** 判断一行是不是章节名：rawLine 是原始行，candidate 是去掉标记、零宽字符和首尾空白后的行。按行序逐行调用。 */
export type BodyTitleTest = (rawLine: string, candidate: string) => boolean;

/** 一个书源章节正文的扫描结果：正文里出现的章节名，按出现顺序。 */
export class BodyChapterScan {
  /** 章节名行的文字。 */
  heads: string[] = [];
  /** 每个章节名后面到下一个章节名（或章末）之间正文的字数（不算空白）。 */
  chars: number[] = [];
  /** 第一个章节名之前有正文（不算空行和与书源章名相同的行）：这段接在上一章后面。 */
  leading: boolean = false;
}

/** 正文目录的一项：从书源第 sourceIndex 章的第 head 个章节名开始（head 为 -1 表示从这一章开头开始）。 */
export class BodyTocEntry {
  title: string = '';
  sourceIndex: number = 0;
  head: number = -1;
  /** 跨了几个书源章节（合并时大于 1）。 */
  sourceCount: number = 1;
  /** 这一章没缓存，先用书源章名。 */
  uncached: boolean = false;
  /** 书源的分卷标题，原样保留。 */
  volume: boolean = false;
  /** 和别的正文章节共用一个书源章节（书源把几章放在一起）。 */
  split: boolean = false;
}

/** 书源章节在正文目录里的开头方式（Node 检查脚本不认 enum，用常量）。 */
export class BodyChapterStart {
  /** 没扫描（没缓存）或不受影响：照书源章名排章首。 */
  static readonly SOURCE: number = 0;
  /** 接着上一章：章首不排标题，读起来和上一章连成一章。 */
  static readonly CONTINUE: number = 1;
  /** 开头就是正文章名：用这个章名排章首（正文里那一行去掉）。 */
  static readonly PROMOTE: number = 2;
}

export class BodyTocResult {
  entries: BodyTocEntry[] = [];
  /** 下标是书源章节序号。 */
  starts: number[] = [];
  mergedCount: number = 0;
  splitCount: number = 0;
  uncachedCount: number = 0;
}

/**
 * 按正文章名重排目录（只改本机显示）：书源目录、缓存、进度、书签和同步都还按书源章节，这里只算出一份
 * “正文章名 → 书源第几章、第几个章名”的对照。纯逻辑，不依赖 ArkUI。
 */
export class BodyChapterToc {
  /** 同一行里章节名最长多少字；更长的多半是正文句子。 */
  static readonly MAX_TITLE_LENGTH: number = 50;
  private static readonly ZERO_WIDTH: RegExp = /[​-‍⁠﻿]/g;
  private static readonly EDGE_SPACE: RegExp = /^[\s　 ]+|[\s　 ]+$/g;
  /** 分段标记：（上）（下）（1）（2/3）[上] 【一】 之一 之二 上 下，出现在章名末尾。 */
  private static readonly PART_SUFFIX: RegExp =
    /(?:\s*[（(\[【〔]\s*(?:[上中下]|[0-9０-９]+(?:\s*[\/／]\s*[0-9０-９]+)?|[一二三四五六七八九十]+)\s*(?:部分|篇)?\s*[）)\]】〕]|\s*之[一二三四五六七八九十]+|\s+[上中下]|\s*[0-9０-９]+\s*[\/／]\s*[0-9０-９]+)$/;

  /** 去掉交互标记、零宽字符和首尾空白后的行。 */
  static candidateOf(line: string): string {
    return ReaderActionMarker.strip(line || '').replace(BodyChapterToc.ZERO_WIDTH, '')
      .replace(BodyChapterToc.EDGE_SPACE, '');
  }

  /** 比较章名用的键：去掉空白、分段标记和全角数字差异。 */
  static titleKey(title: string): string {
    let text = (title || '').replace(BodyChapterToc.ZERO_WIDTH, '').replace(BodyChapterToc.EDGE_SPACE, '');
    for (let i = 0; i < 2; i++) {
      const next = text.replace(BodyChapterToc.PART_SUFFIX, '');
      if (next === text) break;
      text = next;
    }
    return text.replace(/[\s　 ]+/g, '').replace(/[０-９]/g,
      (char: string): string => String.fromCharCode(char.charCodeAt(0) - 0xFEE0)).toLowerCase();
  }

  /** 合并后的章名：去掉末尾的分段标记（“第11章 灯塔（上）”→“第11章 灯塔”）。 */
  static mergedTitle(title: string): string {
    let text = (title || '').replace(BodyChapterToc.EDGE_SPACE, '');
    for (let i = 0; i < 2; i++) {
      const next = text.replace(BodyChapterToc.PART_SUFFIX, '').replace(BodyChapterToc.EDGE_SPACE, '');
      if (next === text || !next) break;
      text = next;
    }
    return text;
  }

  /**
   * 扫描一个书源章节的正文。isTitle 每章新建一个（规则里有“前一行是分隔线”的状态）。
   * sourceTitle 是书源章名：正文开头重复书源章名、它又不像章节名时，不算“前面有正文”。
   */
  static scan(text: string, isTitle: BodyTitleTest, sourceTitle: string): BodyChapterScan {
    const scan = new BodyChapterScan();
    const sourceKey = BodyChapterToc.titleKey(sourceTitle);
    const source = text || '';
    let start = 0;
    let pendingChars = 0;
    while (start <= source.length) {
      let end = source.indexOf('\n', start);
      if (end < 0) end = source.length;
      const raw = source.substring(start, end).replace(/\r$/, '');
      const candidate = BodyChapterToc.candidateOf(raw);
      start = end + 1;
      if (!candidate) continue;
      // 每个非空行都要交给规则：它记着“前一行是不是分隔线”。
      if (isTitle(raw, candidate) && candidate.length <= BodyChapterToc.MAX_TITLE_LENGTH) {
        if (scan.heads.length > 0) scan.chars[scan.heads.length - 1] = pendingChars;
        scan.heads.push(candidate);
        scan.chars.push(0);
        pendingChars = 0;
        continue;
      }
      const chars = candidate.replace(/[\s　 ]+/g, '').length;
      if (scan.heads.length === 0) {
        if (BodyChapterToc.titleKey(candidate) !== sourceKey && chars > 0) scan.leading = true;
      } else {
        pendingChars += chars;
      }
    }
    if (scan.heads.length > 0) scan.chars[scan.heads.length - 1] = pendingChars;
    return scan;
  }

  /**
   * 按扫描结果排出正文目录。scans[i] 为 null 表示第 i 章没缓存；volumes[i] 为 true 表示是书源的分卷标题。
   * - 开头没有章名（或章名前还有正文）的章节接到上一项后面；上一项没缓存或是分卷时自己起一项，用书源章名。
   * - 开头的章名和上一项同名（分成上下两半、每半都写了章名）也接到上一项后面。
   * - 后面紧跟着另一个章名、自己下面没有正文的章名（书源加的“第13-14章 合并更新”这类）不单独成章。
   */
  static build(titles: string[], scans: (BodyChapterScan | null)[], volumes: boolean[]): BodyTocResult {
    const result = new BodyTocResult();
    const count = titles.length;
    const sourceUse: number[] = [];
    for (let i = 0; i < count; i++) {
      sourceUse.push(0);
      result.starts.push(BodyChapterStart.SOURCE);
    }
    const entries = result.entries;
    const last = (): BodyTocEntry | null => entries.length > 0 ? entries[entries.length - 1] : null;
    const canContinue = (entry: BodyTocEntry | null): boolean => !!entry && !entry.uncached && !entry.volume;
    const extend = (entry: BodyTocEntry, sourceIndex: number): void => {
      const span = entry.sourceIndex + entry.sourceCount - 1;
      if (sourceIndex > span) entry.sourceCount = sourceIndex - entry.sourceIndex + 1;
    };
    for (let i = 0; i < count; i++) {
      const title = titles[i] || '';
      if (volumes[i]) {
        const entry = new BodyTocEntry();
        entry.title = title;
        entry.sourceIndex = i;
        entry.volume = true;
        entries.push(entry);
        continue;
      }
      const scan = i < scans.length ? scans[i] : null;
      if (!scan) {
        const entry = new BodyTocEntry();
        entry.title = title;
        entry.sourceIndex = i;
        entry.uncached = true;
        entries.push(entry);
        result.uncachedCount++;
        continue;
      }
      const heads = BodyChapterToc.keptHeads(scan);
      const previous = last();
      if (heads.length === 0 || scan.leading) {
        if (canContinue(previous) && previous) {
          extend(previous, i);
          result.starts[i] = BodyChapterStart.CONTINUE;
        } else {
          const entry = new BodyTocEntry();
          entry.title = title;
          entry.sourceIndex = i;
          entries.push(entry);
          sourceUse[i]++;
        }
      }
      for (let k = 0; k < heads.length; k++) {
        const ordinal = heads[k];
        const head = scan.heads[ordinal];
        const before = last();
        const atStart = k === 0 && !scan.leading;
        if (atStart && canContinue(before) && before &&
          BodyChapterToc.titleKey(head) === BodyChapterToc.titleKey(before.title) && before.sourceIndex < i) {
          // 上一项的后半段又写了一遍同一个章名。
          extend(before, i);
          result.starts[i] = BodyChapterStart.CONTINUE;
          continue;
        }
        const entry = new BodyTocEntry();
        entry.title = head;
        entry.sourceIndex = i;
        entry.head = ordinal;
        entries.push(entry);
        sourceUse[i]++;
        if (atStart) result.starts[i] = BodyChapterStart.PROMOTE;
      }
    }
    for (const entry of entries) {
      if (entry.volume || entry.uncached) continue;
      if (entry.sourceCount > 1) {
        result.mergedCount++;
        entry.title = BodyChapterToc.mergedTitle(entry.title);
      }
    }
    for (const entry of entries) {
      if (!entry.volume && !entry.uncached && sourceUse[entry.sourceIndex] > 1) entry.split = true;
    }
    for (let i = 0; i < count; i++) {
      if (sourceUse[i] > 1) result.splitCount++;
    }
    return result;
  }

  /** 留下来当章节的章名序号：下面没有正文、后面又紧跟着章名的不算。 */
  static keptHeads(scan: BodyChapterScan): number[] {
    const kept: number[] = [];
    for (let k = 0; k < scan.heads.length; k++) {
      if (k + 1 < scan.heads.length && (scan.chars[k] || 0) === 0) continue;
      kept.push(k);
    }
    return kept;
  }

  /**
   * 排版正文（buildPagedSourceText 的结果）里各章名行的位置，下标对应扫描时的章名序号，找不到为 -1。
   * 排版正文经过替换净化、简繁转换，按顺序找同名的行；一个都对不上而数量相同时按顺序对应。
   */
  static locateHeads(pagedText: string, scan: BodyChapterScan, isTitle: BodyTitleTest): number[] {
    const found: number[] = [];
    const foundKeys: string[] = [];
    const source = pagedText || '';
    let start = 0;
    while (start <= source.length) {
      let end = source.indexOf('\n', start);
      if (end < 0) end = source.length;
      const raw = source.substring(start, end);
      const candidate = BodyChapterToc.candidateOf(raw);
      if (candidate && isTitle(raw, candidate) && candidate.length <= BodyChapterToc.MAX_TITLE_LENGTH) {
        const indent = /^[\s　 ]*/.exec(raw);
        found.push(start + (indent ? indent[0].length : 0));
        foundKeys.push(BodyChapterToc.titleKey(candidate));
      }
      start = end + 1;
    }
    const offsets: number[] = scan.heads.map((): number => -1);
    let cursor = 0;
    let matched = 0;
    for (let k = 0; k < scan.heads.length; k++) {
      const key = BodyChapterToc.titleKey(scan.heads[k]);
      for (let j = cursor; j < found.length; j++) {
        if (foundKeys[j] === key) {
          offsets[k] = found[j];
          cursor = j + 1;
          matched++;
          break;
        }
      }
    }
    if (matched === 0 && found.length === scan.heads.length) {
      return found.slice();
    }
    return offsets;
  }

  /**
   * 第 sourceIndex 章 offset 处属于正文目录的哪一项；headOffsets 是 locateHeads 的结果（不知道时传空数组，
   * 这时只按章首算）。
   */
  static entryAt(result: BodyTocResult, sourceIndex: number, headOffsets: number[], offset: number): number {
    const entries = result.entries;
    let reached = -1;
    for (let k = 0; k < headOffsets.length; k++) {
      if (headOffsets[k] >= 0 && headOffsets[k] <= offset) reached = k;
    }
    let best = -1;
    let firstOfSource = true;
    for (let i = 0; i < entries.length; i++) {
      const entry = entries[i];
      if (entry.sourceIndex > sourceIndex) break;
      if (entry.sourceIndex < sourceIndex || entry.head <= reached) {
        best = i;
      } else if (firstOfSource && result.starts[sourceIndex] === BodyChapterStart.PROMOTE) {
        // 开头的章名排成了章首，章首就属于它。
        best = i;
      }
      if (entry.sourceIndex === sourceIndex) firstOfSource = false;
    }
    return Math.max(0, best);
  }

  /** 第 sourceIndex 章开头所在的正文目录项。 */
  static entryOfSource(result: BodyTocResult, sourceIndex: number): number {
    return BodyChapterToc.entryAt(result, sourceIndex, [], 0);
  }

  /** 正文按码点数的长度，和数据库里 length(content) 的算法一致：表情、生僻字在 JS 里占两个单位，直接比 length 对不上。 */
  static storedLength(text: string): number {
    const source = text || '';
    let count = source.length;
    for (let i = 0; i + 1 < source.length; i++) {
      const high = source.charCodeAt(i);
      if (high < 0xD800 || high > 0xDBFF) continue;
      const low = source.charCodeAt(i + 1);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        count--;
        i++;
      }
    }
    return count;
  }

  /** 书源放在正文最前面的“章评”入口，没有时为空串。 */
  private static leadingCommentAction(source: string): string {
    const action = ReaderActionMarker.findFirst(source);
    return action && action.start === 0 && action.data.title === '章评' ? action.marker : '';
  }

  /**
   * 正文开头的章名排成章首时，正文里从开头到这个章名行（含）都去掉：前面只有空行、书源章名和没有正文的章名。
   * 最前面的“章评”入口留着，排版时挂到章首标题上。找不到这一行时原样返回。
   */
  static bodyAfterHead(text: string, ordinal: number, isTitle: BodyTitleTest): string {
    const source = text || '';
    let start = 0;
    let seen = -1;
    while (start <= source.length) {
      let end = source.indexOf('\n', start);
      if (end < 0) end = source.length;
      const raw = source.substring(start, end).replace(/\r$/, '');
      const candidate = BodyChapterToc.candidateOf(raw);
      start = end + 1;
      if (!candidate) continue;
      if (isTitle(raw, candidate) && candidate.length <= BodyChapterToc.MAX_TITLE_LENGTH) {
        seen++;
        if (seen === ordinal) {
          return BodyChapterToc.leadingCommentAction(source) +
            source.substring(Math.min(start, source.length)).replace(/^\s*\n/, '');
        }
      }
    }
    return source;
  }

  /** 正文目录项在书源章节里的起点；head 找不到位置时为 0（章首）。 */
  static entryOffset(entry: BodyTocEntry, headOffsets: number[]): number {
    if (entry.head < 0) return 0;
    const offset = entry.head < headOffsets.length ? headOffsets[entry.head] : -1;
    return offset >= 0 ? offset : 0;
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

  /** 书源章名像是被拆开的一半（带“（上）”“(1/2)”之类）：用来决定要不要提示试试按正文分章。 */
  static looksLikePart(title: string): boolean {
    const text = (title || '').replace(BodyChapterToc.EDGE_SPACE, '');
    return !!text && BodyChapterToc.PART_SUFFIX.test(text);
  }
}
