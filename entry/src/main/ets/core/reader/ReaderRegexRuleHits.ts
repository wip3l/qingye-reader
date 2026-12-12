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
    const startedAt = Date.now();
    const deadline = startedAt + ReaderRegexRuleHits.budgetMs + Math.floor(text.length / 500);
    const result = ReaderRegexRuleHits.rangesWithin(regex, spec.crossParagraph, text, deadline);
    if (result === null) {
      ReaderRegexRuleHits.slowPatterns.add(slowKey);
      console.warn(`[ReaderRegexRuleHits] rule too slow, skipped: chars=${text.length},` +
        `elapsedMs=${Date.now() - startedAt},cross=${spec.crossParagraph},pattern=${spec.pattern.substring(0, 80)}`);
      return [];
    }
    return result;
  }

  /** 超过 deadline 时返回 null。 */
  private static rangesWithin(regex: RegExp, crossParagraph: boolean, text: string,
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
  private static windowedRanges(regex: RegExp, subject: string, layout: string, offset: number,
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
   * （subject 下标），超过 deadline 时返回 -1。
   */
  private static regexRanges(regex: RegExp, window: string, from: number, base: number, acceptEnd: number,
    offset: number, deadline: number, out: number[][]): number {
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

  static collect(specs: ReaderRuleMatchSpec[], text: string, titles: number[][]): ReaderRuleHit[] {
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
