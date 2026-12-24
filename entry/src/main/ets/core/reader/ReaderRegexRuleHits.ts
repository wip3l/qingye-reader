import { PAIR_MAX_PARAGRAPHS, ReaderDialogueMatcher, ReaderDialogueOptions } from './ReaderDialogueMatcher';

/** 一条强调规则里和找命中有关的部分，由 ReaderRegexFontCodec.matchSpecs 从规则拷出来。 */
export class ReaderRuleMatchSpec {
  pattern: string = '';
  /** 空：正则表达式；dialogue：智能对话（ReaderDialogueMatcher）。 */
  matcher: string = '';
  scope: string = 'all';
  /** 命中范围里允许其他规则再上色（对话里的人名）。 */
  nestOthers: boolean = false;
  /** 正则跨段落匹配：分段对正则就像一个普通字，一处命中最多跨 PAIR_MAX_PARAGRAPHS 段。 */
  crossParagraph: boolean = false;
  dialogue: ReaderDialogueOptions = new ReaderDialogueOptions();
}

/**
 * 原生找命中（实验室“快速正则”），宿主启动时装到 ReaderRegexRuleHits.nativeFinder 上（ReaderRegexNative）。
 * 检查脚本里没有装，只走 ArkTS。
 */
export interface ReaderRegexNativeFinder {
  /** 0 关；1 用原生；2 影子对比（结果仍用 ArkTS 的，原生另算一遍比较，只在调试版）。 */
  mode(): number;
  /** 规则写法原生接不接手（按 g 标志）。 */
  supports(pattern: string): boolean;
  /**
   * 与 regexRanges 的 exec 循环相同：在 window 上从 from 起找，只认起点在 acceptEnd 之前的命中，空命中不计入。
   * 返回 [next, 起, 止, 起, 止, …]（window 下标），超时 null，不接手 undefined。
   */
  find(pattern: string, window: string, from: number, acceptEnd: number,
    budgetMs: number): Int32Array | number[] | null | undefined;
  /**
   * 影子对比一条规则的结果：outcome 为 same；diff（detail 写明哪里不同，原生超时也算）；
   * arkts-timeout（ArkTS 超时不出命中、原生在预算内找完，是改进不是差异）。
   */
  report(pattern: string, chars: number, outcome: string, detail: string, arkTsMs: number, nativeMs: number): void;
  /** 一次 collect 的影子对比汇总。 */
  summarize(tally: ReaderRegexShadowTally, chars: number): void;
}

export class ReaderRegexShadowTally {
  rules: number = 0;
  same: number = 0;
  different: number = 0;
  arkTsTimeouts: number = 0;
  arkTsMs: number = 0;
  nativeMs: number = 0;
}

/** 一条正则规则：ArkTS 的 RegExp，以及这次是否交给原生找。 */
class ReaderRuleRegex {
  regex: RegExp;
  pattern: string;
  native: boolean;

  constructor(regex: RegExp, pattern: string, native: boolean) {
    this.regex = regex;
    this.pattern = pattern;
    this.native = native;
  }
}

/** 一处命中。overlay 为 true 时它落在一条 nestOthers 规则的命中里，只换文字颜色和粗细。 */
export class ReaderRuleHit {
  start: number = 0;
  end: number = 0;
  ruleIndex: number = -1;
  overlay: boolean = false;

  constructor(start: number, end: number, ruleIndex: number, overlay: boolean) {
    this.start = start;
    this.end = end;
    this.ruleIndex = ruleIndex;
    this.overlay = overlay;
  }
}

/**
 * 去掉评论气泡后的正文。气泡在显示文本里占着“　12 ”这样几个字，但不是正文：留着的话，
 * 段末挂了气泡的那一段，“。$”“。(?=\n)”这类看段末的正则就配不上。命中的位置再换回显示文本。
 */
class ReaderRuleText {
  text: string = '';
  /** 每个气泡在去掉之后的正文里的位置，以及到它为止一共去掉了多少字。 */
  private cuts: number[] = [];
  private removed: number[] = [];

  constructor(source: string, bubbles: number[][]) {
    let cursor = 0;
    let total = 0;
    for (const bubble of bubbles) {
      const start = Math.max(cursor, bubble[0]);
      if (bubble[1] <= start) continue;
      this.text += source.substring(cursor, start);
      total += bubble[1] - start;
      this.cuts.push(this.text.length);
      this.removed.push(total);
      cursor = bubble[1];
    }
    this.text += source.substring(cursor);
  }

  /** 命中起点挨着气泡时算在气泡后面，终点挨着气泡时算在气泡前面，两头都不把气泡染进去。 */
  toSource(offset: number, isEnd: boolean): number {
    let low = 0;
    let high = this.cuts.length;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (this.cuts[middle] < offset || (!isEnd && this.cuts[middle] === offset)) low = middle + 1;
      else high = middle;
    }
    return offset + (low > 0 ? this.removed[low - 1] : 0);
  }

  fromSource(offset: number): number {
    let low = 0;
    let high = this.cuts.length;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (this.cuts[middle] + (middle > 0 ? this.removed[middle - 1] : 0) < offset) low = middle + 1;
      else high = middle;
    }
    return low > 0 ? Math.max(this.cuts[low - 1], offset - this.removed[low - 1]) : offset;
  }
}

/**
 * 阅读页和各处预览共用的命中判定。按规则顺序认领：
 * - 和已认领的命中都不重叠的，直接认领。
 * - 规则开了 nestOthers、已认领的重叠命中全落在它里面（且它们自己没开 nestOthers）：它照样认领，
 *   里面那些改成叠加层。所以人名规则排在对话前面时，对话也不会整句丢掉。
 * - 整个落在一条 nestOthers 命中里的：成为叠加层（和别的叠加层重叠的放弃）。
 * - 其余重叠的整段放弃，不拿剩下的半截。
 */
export class ReaderRegexRuleHits {
  static readonly DIALOGUE: string = 'dialogue';

  static isDialogue(matcher: string): boolean {
    return matcher === ReaderRegexRuleHits.DIALOGUE;
  }

  /** titles 是各标题块在显示文本里的 [起, 止) 区间。仅标题要求命中整个落在一个标题里，仅正文要求不碰标题。 */
  static scopeAccepts(scope: string, start: number, end: number, titles: number[][]): boolean {
    if (scope !== 'title' && scope !== 'body') return true;
    let inside = false;
    let touches = false;
    for (const title of titles) {
      if (start < title[1] && end > title[0]) {
        touches = true;
        if (start >= title[0] && end <= title[1]) inside = true;
      }
    }
    return scope === 'title' ? inside : !touches;
  }

  /**
   * 跨段落匹配时代替分段换行的字：长度不变，下标照旧对得上；.、[^】\n] 这类写法都能越过它。
   * 私用区的字，正文里不会有。
   */
  private static readonly PARAGRAPH_JOIN: string = String.fromCharCode(0xE000);

  /**
   * 正则按段落窗口去配，不对整章配：方舟的正则引擎回溯很慢，“.*?”“[^」]*”遇到没闭合的开引号会一路扫到
   * 文本末尾，整章（跨段落时整章是一行）配下来是章长的平方，曾在主线程一次 exec 卡住六秒以上。
   * 每个窗口只认起点落在前 WINDOW_STEP 段的命中，后面再带 WINDOW_CONTEXT 段，跨段命中最多跨
   * PAIR_MAX_PARAGRAPHS 段，看得全；前瞻也能看到后面几段。段数不多于一个窗口时照旧整段文本一起配。
   */
  private static readonly WINDOW_CONTEXT: number = PAIR_MAX_PARAGRAPHS + 1;
  private static readonly WINDOW_STEP: number = 2 * (PAIR_MAX_PARAGRAPHS + 1);

  /**
   * 一条规则在一段文本上配的总时长上限：budgetMs，文本每多 500 字再加 1 毫秒（长章节里正常的长人名表也要时间）。
   * 超过的规则多半写法有大量回溯：这次运行里不再用它，免得每排一章都卡一次。按“正则 + 是否跨段”记，改了正则就重新试。
   */
  static budgetMs: number = 300;
  private static slowPatterns: Set<string> = new Set<string>();

  static readonly MODE_NATIVE: number = 1;
  static readonly MODE_SHADOW: number = 2;
  /** 原生找命中；为空时只用 ArkTS。 */
  static nativeFinder: ReaderRegexNativeFinder | null = null;
  /** 影子对比时这次 collect 的汇总（collect 之外单独调 ranges 时为空）。 */
  private static shadowTally: ReaderRegexShadowTally | null = null;

  /** 检查脚本用：清掉“太慢不再用”的记录。 */
  static resetSlowPatterns(): void {
    ReaderRegexRuleHits.slowPatterns.clear();
  }

  /** 一条规则在 text 里的全部命中（不管范围和重叠）；正则写错、配得太慢时为空。 */
  static ranges(spec: ReaderRuleMatchSpec, text: string): number[][] {
    if (ReaderRegexRuleHits.isDialogue(spec.matcher)) return ReaderDialogueMatcher.ranges(text, spec.dialogue);
    const pattern = (spec.pattern || '').trim();
    if (!pattern) return [];
    const slowKey = `${spec.crossParagraph ? 'x' : '-'}${spec.pattern}`;
    if (ReaderRegexRuleHits.slowPatterns.has(slowKey)) return [];
    let regex: RegExp;
    try {
      regex = new RegExp(spec.pattern, 'g');
    } catch (_) {
      return [];
    }
    const finder = ReaderRegexRuleHits.nativeFinder;
    const mode = finder !== null ? finder.mode() : 0;
    const native = finder !== null && mode !== 0 && finder.supports(spec.pattern);
    const startedAt = Date.now();
    const deadline = startedAt + ReaderRegexRuleHits.budgetFor(text);
    const result = ReaderRegexRuleHits.rangesWithin(
      new ReaderRuleRegex(regex, spec.pattern, native && mode === ReaderRegexRuleHits.MODE_NATIVE),
      spec.crossParagraph, text, deadline);
    if (native && mode === ReaderRegexRuleHits.MODE_SHADOW) {
      ReaderRegexRuleHits.shadowCompare(spec, regex, text, result, Date.now() - startedAt);
    }
    if (result === null) {
      ReaderRegexRuleHits.slowPatterns.add(slowKey);
      console.warn(`[ReaderRegexRuleHits] rule too slow, skipped: chars=${text.length},` +
        `elapsedMs=${Date.now() - startedAt},cross=${spec.crossParagraph},pattern=${spec.pattern.substring(0, 80)}`);
      return [];
    }
    return result;
  }

  private static budgetFor(text: string): number {
    return ReaderRegexRuleHits.budgetMs + Math.floor(text.length / 500);
  }

  /** 影子对比：原生按同样的预算再找一遍，与 ArkTS 的结果比较，交给宿主写日志。 */
  private static shadowCompare(spec: ReaderRuleMatchSpec, regex: RegExp, text: string, expected: number[][] | null,
    arkTsMs: number): void {
    const finder = ReaderRegexRuleHits.nativeFinder;
    if (finder === null) return;
    const startedAt = Date.now();
    let actual: number[][] | null = null;
    try {
      actual = ReaderRegexRuleHits.rangesWithin(new ReaderRuleRegex(regex, spec.pattern, true), spec.crossParagraph,
        text, startedAt + ReaderRegexRuleHits.budgetFor(text));
    } catch (_) {
      actual = null;
    }
    const nativeMs = Date.now() - startedAt;
    const flat = (ranges: number[][] | null): string => ranges === null ? 'timeout' :
      ranges.map((range: number[]): string => `${range[0]}-${range[1]}`).join(',');
    const want = flat(expected);
    const got = flat(actual);
    let outcome = 'same';
    let detail = '';
    if (expected === null && actual !== null) {
      outcome = 'arkts-timeout';
      detail = `native=${actual.length} ranges`;
    } else if (want !== got) {
      outcome = 'diff';
      let at = 0;
      while (at < want.length && at < got.length && want.charCodeAt(at) === got.charCodeAt(at)) at++;
      const from = Math.max(0, at - 40);
      detail = `at=${at} arkts=${want.substring(from, at + 80)} native=${got.substring(from, at + 80)}`;
    }
    const tally = ReaderRegexRuleHits.shadowTally;
    if (tally !== null) {
      tally.rules++;
      if (outcome === 'same') tally.same++;
      else if (outcome === 'diff') tally.different++;
      else tally.arkTsTimeouts++;
      tally.arkTsMs += arkTsMs;
      tally.nativeMs += nativeMs;
    }
    finder.report(spec.pattern, text.length, outcome, detail, arkTsMs, nativeMs);
  }

  /** 超过 deadline 时返回 null。 */
  private static rangesWithin(regex: ReaderRuleRegex, crossParagraph: boolean, text: string,
    deadline: number): number[][] | null {
    if (!crossParagraph || text.indexOf('\n') < 0) {
      return ReaderRegexRuleHits.windowedRanges(regex, text, text, 0, deadline);
    }
    const joined = text.split('\n').join(ReaderRegexRuleHits.PARAGRAPH_JOIN);
    const found = ReaderRegexRuleHits.windowedRanges(regex, joined, text, 0, deadline);
    if (found === null) return null;
    const result: number[][] = [];
    for (const range of found) {
      const start = range[0];
      const end = range[1];
      const breakAt = text.indexOf('\n', start);
      if (breakAt < 0 || breakAt >= end) {
        result.push(range);
      } else if (ReaderDialogueMatcher.paragraphCount(text, start, end) <= PAIR_MAX_PARAGRAPHS) {
        ReaderDialogueMatcher.pushByParagraph(text, start, end, result);
      } else {
        // 跨得太多（多半是 【.*】 这类贪婪写法从第一个配到最后一个）：这一处按不跨段重新配。
        const piece = text.substring(start, end);
        const inner = ReaderRegexRuleHits.windowedRanges(regex, piece, piece, start, deadline);
        if (inner === null) return null;
        for (const range of inner) result.push(range);
      }
    }
    return result;
  }

  /**
   * regex 带 g，在 subject 上配；layout 和 subject 等长，用它的换行分段落窗口（跨段时 subject 里的换行已换掉）。
   * 结果的下标加上 offset，空命中跳过，超过 deadline 时返回 null。
   */
  private static windowedRanges(regex: ReaderRuleRegex, subject: string, layout: string, offset: number,
    deadline: number): number[][] | null {
    const starts: number[] = [0];
    for (let at = layout.indexOf('\n'); at >= 0; at = layout.indexOf('\n', at + 1)) starts.push(at + 1);
    const step = ReaderRegexRuleHits.WINDOW_STEP;
    const span = step + ReaderRegexRuleHits.WINDOW_CONTEXT;
    const result: number[][] = [];
    if (starts.length <= span) {
      const done = ReaderRegexRuleHits.regexRanges(regex, subject, 0, 0, subject.length + 1, offset, deadline, result);
      return done < 0 ? null : result;
    }
    let cursor = 0;
    for (let first = 0; first < starts.length; first += step) {
      const acceptEnd = first + step < starts.length ? starts[first + step] : subject.length + 1;
      if (cursor >= acceptEnd) continue;
      const last = Math.min(starts.length, first + span);
      // 窗口带上前一段末尾的换行：^ 不会在窗口开头误配，后顾也看得到分段，和整段文本一起配时一样。
      const windowStart = first > 0 ? starts[first] - 1 : 0;
      const windowEnd = last < starts.length ? starts[last] : subject.length;
      const from = Math.max(cursor, starts[first]);
      const next = ReaderRegexRuleHits.regexRanges(regex, subject.substring(windowStart, windowEnd),
        from - windowStart, windowStart, acceptEnd, offset, deadline, result);
      if (next < 0) return null;
      cursor = Math.max(cursor, next);
    }
    return result;
  }

  /**
   * regex 带 g，从 from 起在 window 上配；window 是 subject 从 base 开始的一截，只认起点在 acceptEnd
   * （subject 下标）之前的命中，放进 out（subject 下标加 offset，空命中不放）。返回下一处该从哪接着配
   * （subject 下标），超过 deadline 时返回 -1。交给原生时结果相同（PCRE2 按 JS 语义改写后执行），
   * 原生不接手这段文本时照旧用 ArkTS。
   */
  private static regexRanges(rule: ReaderRuleRegex, window: string, from: number, base: number, acceptEnd: number,
    offset: number, deadline: number, out: number[][]): number {
    const finder = ReaderRegexRuleHits.nativeFinder;
    if (rule.native && finder !== null) {
      const found = finder.find(rule.pattern, window, from, acceptEnd - base, deadline - Date.now());
      if (found === null) return -1;
      if (found !== undefined) {
        for (let index = 1; index + 1 < found.length; index += 2) {
          out.push([base + found[index] + offset, base + found[index + 1] + offset]);
        }
        return base + found[0];
      }
    }
    const regex = rule.regex;
    let next = base + from;
    regex.lastIndex = from;
    let match = regex.exec(window);
    while (match) {
      if (Date.now() > deadline) return -1;
      const start = match.index;
      if (base + start >= acceptEnd) break;
      const end = start + match[0].length;
      if (end > start) {
        out.push([base + start + offset, base + end + offset]);
        next = base + end;
      } else {
        // 空命中不放进结果，但后面的窗口也得从它后面接着配，同一处不会被前后两个窗口各认一次。
        next = base + start + 1;
        if (start >= window.length) break;
        regex.lastIndex = Math.max(regex.lastIndex + 1, start + 1);
      }
      match = regex.exec(window);
    }
    return Date.now() > deadline ? -1 : next;
  }

  /** bubbles 是评论气泡在 text 里的 [起, 止) 区间，按位置排好（ReaderV2Document.bubbleRanges）；找命中时当它们不存在。 */
  static collect(specs: ReaderRuleMatchSpec[], text: string, titles: number[][],
    bubbles: number[][] = []): ReaderRuleHit[] {
    if (bubbles.length > 0) {
      const plain = new ReaderRuleText(text, bubbles);
      return ReaderRegexRuleHits.collect(specs, plain.text, titles.map((range: number[]): number[] =>
        [plain.fromSource(range[0]), plain.fromSource(range[1])])).map((hit: ReaderRuleHit): ReaderRuleHit =>
        new ReaderRuleHit(plain.toSource(hit.start, false), plain.toSource(hit.end, true), hit.ruleIndex, hit.overlay));
    }
    const finder = ReaderRegexRuleHits.nativeFinder;
    const tally = finder !== null && finder.mode() === ReaderRegexRuleHits.MODE_SHADOW ?
      new ReaderRegexShadowTally() : null;
    ReaderRegexRuleHits.shadowTally = tally;
    try {
      return ReaderRegexRuleHits.collectHits(specs, text, titles);
    } finally {
      ReaderRegexRuleHits.shadowTally = null;
      if (finder !== null && tally !== null && tally.rules > 0) finder.summarize(tally, text.length);
    }
  }

  private static collectHits(specs: ReaderRuleMatchSpec[], text: string, titles: number[][]): ReaderRuleHit[] {
    const primaries: ReaderRuleHit[] = [];
    const overlays: ReaderRuleHit[] = [];
    for (let ruleIndex = 0; ruleIndex < specs.length; ruleIndex++) {
      const spec = specs[ruleIndex];
      for (const range of ReaderRegexRuleHits.ranges(spec, text)) {
        const start = range[0];
        const end = range[1];
        if (!ReaderRegexRuleHits.scopeAccepts(spec.scope, start, end, titles)) continue;
        const first = ReaderRegexRuleHits.firstOverlap(primaries, start);
        let last = first;
        while (last < primaries.length && primaries[last].start < end) last++;
        if (last === first) {
          primaries.splice(first, 0, new ReaderRuleHit(start, end, ruleIndex, false));
          continue;
        }
        if (spec.nestOthers && ReaderRegexRuleHits.canWrap(primaries, first, last, start, end, specs)) {
          const inner = primaries.splice(first, last - first, new ReaderRuleHit(start, end, ruleIndex, false));
          for (const hit of inner) ReaderRegexRuleHits.addOverlay(overlays, hit.start, hit.end, hit.ruleIndex);
          continue;
        }
        const host = primaries[first];
        if (last === first + 1 && specs[host.ruleIndex].nestOthers && start >= host.start && end <= host.end) {
          ReaderRegexRuleHits.addOverlay(overlays, start, end, ruleIndex);
        }
      }
    }
    const result = primaries.concat(overlays);
    result.sort((left: ReaderRuleHit, right: ReaderRuleHit): number =>
      left.start - right.start || (left.overlay ? 1 : 0) - (right.overlay ? 1 : 0));
    return result;
  }

  private static canWrap(primaries: ReaderRuleHit[], first: number, last: number, start: number, end: number,
    specs: ReaderRuleMatchSpec[]): boolean {
    for (let index = first; index < last; index++) {
      const hit = primaries[index];
      if (hit.start < start || hit.end > end || specs[hit.ruleIndex].nestOthers) return false;
    }
    return true;
  }

  private static addOverlay(overlays: ReaderRuleHit[], start: number, end: number, ruleIndex: number): void {
    const first = ReaderRegexRuleHits.firstOverlap(overlays, start);
    if (first < overlays.length && overlays[first].start < end) return;
    overlays.splice(first, 0, new ReaderRuleHit(start, end, ruleIndex, true));
  }

  /** hits 按起点排好且互不重叠（终点也就排好了）：第一个终点在 start 之后的位置。 */
  private static firstOverlap(hits: ReaderRuleHit[], start: number): number {
    let low = 0;
    let high = hits.length;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (hits[middle].end <= start) low = middle + 1;
      else high = middle;
    }
    return low;
  }
}
