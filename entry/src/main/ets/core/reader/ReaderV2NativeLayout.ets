import graphicsText from '@ohos.graphics.text';
import hilog from '@ohos.hilog';
import readerNative from 'libreader_native.so';
import { NativeLayoutStore } from '../../utils/NativeLayoutStore';
import { ReaderNativeCompute } from './ReaderNativeCompute';
import { ReaderV2Block } from './ReaderV2Document';
import { ReaderV2ActionHitArea, ReaderV2PageFragment, ReaderV2PageLayout } from './ReaderV2PageLayout';
import {
  ReaderV2LineEngine,
  ReaderV2MeasuredLines,
  ReaderV2PaginationSession,
  ReaderV2Paginator,
  ReaderV2ParagraphSpec
} from './ReaderV2Paginator';
import { ReaderV2SpanStyleRange } from './ReaderV2Style';

/** 交给原生的一种文字样式：graphicsText.TextStyle 里影响断行和行高的字段。 */
class NativeLayoutStyle {
  fontSize: number = 14;
  letterSpacing: number = 0;
  fontFamilies: string[] = [];
  fontWeight: number = 3;
  wght: number = -1;
  halfLeading: boolean = false;
  heightOnly: boolean = false;
  heightScale: number = 1;
  locale: string = '';
  baselineShift: number = 0;
}

/** 交给原生的一个段落。 */
class NativeLayoutParagraph {
  text: string = '';
  width: number = 1;
  align: number = 0;
  direction: number = 1;
  wordBreak: number = 2;
  breakStrategy: number = 0;
  trailingSpaceOptimized: boolean = false;
  lineSpacing: number = -1;
  includeFontPadding: number = -1;
  baseStyle: number = 0;
  wantInk: boolean = false;
  runs: Int32Array = new Int32Array(0);
}

class NativeLayoutInput {
  styles: NativeLayoutStyle[] = [];
  paragraphs: NativeLayoutParagraph[] = [];
}

/** 分页器经 ReaderV2Paginator.lineEngine 调用的原生排版。 */
class ReaderV2NativeLineEngine implements ReaderV2LineEngine {
  enabled(): boolean {
    return NativeLayoutStore.enabled() && ReaderV2NativeLayout.available();
  }

  measure(specs: ReaderV2ParagraphSpec[], wantInk: boolean): Promise<ReaderV2MeasuredLines[]> {
    return ReaderV2NativeLayout.measure(specs, wantInk);
  }
}

/** 影子比对排队的一页：原生分页排出的页，按同一页码与原来的方式排出的比。 */
class ReaderV2ShadowItem {
  session: ReaderV2PaginationSession;
  pageIndex: number;
  // 页一排出就记下：阅读页拿到页以后还会改它（页码索引把上一页的源文结尾延到下一页起点、章末卡片按最新数字
  // 原地重建），对照的会话不经过那些步骤。
  signature: string;
  /** scroll 滚动正文块，count 只定断页，fill 事后补上内容，page 直接排出的页。 */
  kind: string;

  constructor(session: ReaderV2PaginationSession, pageIndex: number, signature: string, kind: string) {
    this.session = session;
    this.pageIndex = pageIndex;
    this.signature = signature;
    this.kind = kind;
  }
}

class ReaderV2ShadowState {
  reference: ReaderV2PaginationSession;
  same: number = 0;
  different: number = 0;
  referenceMs: number = 0;
  kinds: Map<string, number> = new Map<string, number>();

  constructor(reference: ReaderV2PaginationSession) {
    this.reference = reference;
  }
}

/**
 * 正文段落的原生排版（libreader_native.so 的 layoutParagraphs）：与 ArkTS ParagraphBuilder 同一个文字引擎、同一个
 * 全局字体集合，输入取自 ReaderV2Paginator.paragraphSpec，在原生后台线程排，排出的行与 ArkTS 逐行相同。
 *
 * install() 把它装成分页器的 lineEngine，实验室“原生排版”开着时翻页分页用它先量段落（见 ReaderV2Paginator
 * 的 prepareNativePageAsync；滚动阅读的正文块走同一条路，但不用原生量段）。调试包（ReaderNativeCompute.shadow）里原生分页每排出一页，再用原来的方式排同一页
 * 比对，日志标签 ReaderLayoutShadow。
 */
export class ReaderV2NativeLayout {
  private static readonly SHADOW_TAG: string = 'ReaderLayoutShadow';
  /** 每行的字段数，与 text_layout.h 的 kLineFields 相同。 */
  private static readonly LINE_FIELDS: number = 10;
  private static availability: number = -1;
  private static installed: boolean = false;
  private static shadowQueue: ReaderV2ShadowItem[] = [];
  private static shadowTimer: number = -1;
  private static shadowStates: Map<ReaderV2PaginationSession, ReaderV2ShadowState> =
    new Map<ReaderV2PaginationSession, ReaderV2ShadowState>();

  /** 系统排版接口齐全时为空串。 */
  static unavailableReason(): string {
    try {
      if (!readerNative || typeof readerNative.textLayoutUnavailableReason !== 'function') return 'native unavailable';
      return readerNative.textLayoutUnavailableReason();
    } catch (error) {
      return `native error ${(error as Error)?.message ?? ''}`;
    }
  }

  static available(): boolean {
    if (ReaderV2NativeLayout.availability < 0) {
      ReaderV2NativeLayout.availability = ReaderV2NativeLayout.unavailableReason() === '' ? 1 : 0;
    }
    return ReaderV2NativeLayout.availability === 1;
  }

  /** 阅读页打开时调用：装上分页器的原生排版（开关关着时它的 enabled() 为 false，分页照原来的方式）。 */
  static install(): void {
    if (ReaderV2NativeLayout.installed) return;
    ReaderV2NativeLayout.installed = true;
    ReaderV2Paginator.lineEngine = new ReaderV2NativeLineEngine();
    if (ReaderNativeCompute.shadow) {
      ReaderV2Paginator.onNativePage = (session: ReaderV2PaginationSession, page: ReaderV2PageLayout): void => {
        ReaderV2NativeLayout.queueShadow(session, page);
      };
    }
  }

  static async measure(specs: ReaderV2ParagraphSpec[], wantInk: boolean): Promise<ReaderV2MeasuredLines[]> {
    const input = ReaderV2NativeLayout.toInput(specs, wantInk);
    const flat = await readerNative.layoutParagraphs(input.styles, input.paragraphs);
    return ReaderV2NativeLayout.parse(flat, specs.length);
  }

  private static toInput(specs: ReaderV2ParagraphSpec[], wantInk: boolean): NativeLayoutInput {
    const input = new NativeLayoutInput();
    const index: Map<string, number> = new Map<string, number>();
    const styleIndex = (style: graphicsText.TextStyle): number => {
      const converted = ReaderV2NativeLayout.toStyle(style);
      const key = JSON.stringify(converted);
      const known = index.get(key);
      if (known !== undefined) return known;
      index.set(key, input.styles.length);
      input.styles.push(converted);
      return input.styles.length - 1;
    };
    for (const spec of specs) {
      const style = spec.paragraphStyle;
      const paragraph = new NativeLayoutParagraph();
      paragraph.text = spec.text;
      paragraph.width = spec.layoutWidth;
      paragraph.align = Number(style.align ?? graphicsText.TextAlign.START);
      paragraph.direction = Number(style.textDirection ?? graphicsText.TextDirection.LTR);
      paragraph.wordBreak = Number(style.wordBreak ?? graphicsText.WordBreak.BREAK_WORD);
      paragraph.breakStrategy = Number(style.breakStrategy ?? graphicsText.BreakStrategy.GREEDY);
      paragraph.trailingSpaceOptimized = style.trailingSpaceOptimized === true;
      paragraph.lineSpacing = style.lineSpacing === undefined ? -1 : style.lineSpacing;
      paragraph.includeFontPadding = style.includeFontPadding === undefined ? -1 : (style.includeFontPadding ? 1 : 0);
      paragraph.baseStyle = styleIndex(style.textStyle ?? {});
      paragraph.wantInk = wantInk;
      const runs = new Int32Array(spec.runStyles.length * 3);
      for (let run = 0; run < spec.runStyles.length; run++) {
        runs[run * 3] = spec.runStarts[run];
        runs[run * 3 + 1] = spec.runEnds[run];
        runs[run * 3 + 2] = styleIndex(spec.runStyles[run]);
      }
      paragraph.runs = runs;
      input.paragraphs.push(paragraph);
    }
    return input;
  }

  private static toStyle(style: graphicsText.TextStyle): NativeLayoutStyle {
    const converted = new NativeLayoutStyle();
    converted.fontSize = style.fontSize ?? 14;
    converted.letterSpacing = style.letterSpacing ?? 0;
    converted.fontFamilies = style.fontFamilies ? style.fontFamilies.slice() : [];
    converted.fontWeight = Number(style.fontWeight ?? graphicsText.FontWeight.W400);
    const variations = style.fontVariations ?? [];
    for (const variation of variations) {
      if (variation.axis === 'wght') converted.wght = variation.value;
    }
    converted.halfLeading = style.halfLeading === true;
    converted.heightOnly = style.heightOnly === true;
    converted.heightScale = style.heightScale ?? 1;
    converted.locale = style.locale ?? '';
    converted.baselineShift = style.baselineShift ?? 0;
    return converted;
  }

  /**
   * 原生结果 → 每段的行度量。NDK 的行度量没有基线，取行底 − descent：段落末行的行底多一份留白
   * （includeFontPadding），算出的基线比 ArkTS 的低几个像素，其余各行相同。分页器只在页顶防裁边距
   * （lineTopInkGuard）里用基线，这点差别不改变结果。
   */
  private static parse(flat: Float64Array, count: number): ReaderV2MeasuredLines[] {
    const results: ReaderV2MeasuredLines[] = [];
    const fields = ReaderV2NativeLayout.LINE_FIELDS;
    let at = 0;
    for (let index = 0; index < count; index++) {
      if (at + 3 > flat.length) throw new Error('native layout result truncated');
      const result = new ReaderV2MeasuredLines();
      const lineCount = flat[at];
      at += 3;
      if (at + lineCount * fields > flat.length) throw new Error('native layout result truncated');
      for (let line = 0; line < lineCount; line++) {
        const topHeight = flat[at + 7];
        const height = flat[at + 4];
        const descent = flat[at + 3];
        const metrics: graphicsText.LineMetrics = {
          startIndex: flat[at],
          endIndex: flat[at + 1],
          ascent: flat[at + 2],
          descent: descent,
          height: height,
          width: flat[at + 5],
          left: flat[at + 6],
          baseline: topHeight + height - descent,
          lineNumber: line,
          topHeight: topHeight,
          runMetrics: new Map<number, graphicsText.RunMetrics>()
        };
        result.lines.push(metrics);
        result.inkTops.push(flat[at + 8]);
        result.inkBottoms.push(flat[at + 9]);
        at += fields;
      }
      results.push(result);
    }
    return results;
  }

  // ---- 影子比对（调试包） ----

  private static queueShadow(session: ReaderV2PaginationSession, page: ReaderV2PageLayout): void {
    const kind = session.continuous ? 'scroll' : (page.deferred ? 'count' : (session.origin ? 'fill' : 'page'));
    ReaderV2NativeLayout.shadowQueue.push(new ReaderV2ShadowItem(session.origin ?? session, page.pageIndex,
      ReaderV2NativeLayout.signatureFor(kind, page), kind));
    ReaderV2NativeLayout.scheduleShadow();
  }

  private static scheduleShadow(): void {
    if (ReaderV2NativeLayout.shadowTimer >= 0 || ReaderV2NativeLayout.shadowQueue.length === 0) return;
    // 原来的方式整页同步排，一页十来毫秒：一次只比一页，隔开一点，不和翻页抢主线程。
    ReaderV2NativeLayout.shadowTimer = setTimeout((): void => {
      ReaderV2NativeLayout.shadowTimer = -1;
      try {
        ReaderV2NativeLayout.compareNextShadow();
      } catch (error) {
        hilog.error(0x0000, ReaderV2NativeLayout.SHADOW_TAG, 'failed %{public}s',
          (error as Error)?.message ?? `${error}`);
      }
      ReaderV2NativeLayout.scheduleShadow();
    }, 400);
  }

  private static compareNextShadow(): void {
    const item = ReaderV2NativeLayout.shadowQueue.shift();
    if (!item) return;
    const session = item.session;
    let state = ReaderV2NativeLayout.shadowStates.get(session);
    if (!state) {
      while (ReaderV2NativeLayout.shadowStates.size >= 4) {
        const oldest = ReaderV2NativeLayout.shadowStates.keys().next().value as ReaderV2PaginationSession | undefined;
        if (!oldest) break;
        ReaderV2NativeLayout.shadowStates.delete(oldest);
      }
      state = new ReaderV2ShadowState(new ReaderV2PaginationSession(session.document, session.snapshot,
        session.regexStyles));
      state.reference.continuous = session.continuous;
      ReaderV2NativeLayout.shadowStates.set(session, state);
    }
    const reference = state.reference;
    const target = item.pageIndex;
    // 跳着开书（深位置）时前面的页一次排一页地补上，补到这一页再比。
    if (reference.pageSet.pages.length < target && !reference.pageSet.complete) {
      state.referenceMs += ReaderV2NativeLayout.appendReference(reference);
      ReaderV2NativeLayout.shadowQueue.unshift(item);
      return;
    }
    if (reference.pageSet.pages.length === target && !reference.pageSet.complete) {
      state.referenceMs += ReaderV2NativeLayout.appendReference(reference);
    }
    const expected = target < reference.pageSet.pages.length ? reference.pageSet.pages[target] : null;
    const actual = item.signature;
    const wanted = expected ? ReaderV2NativeLayout.signatureFor(item.kind, expected) : 'missing';
    state.kinds.set(item.kind, (state.kinds.get(item.kind) ?? 0) + 1);
    if (actual === wanted) {
      state.same++;
    } else {
      state.different++;
      hilog.warn(0x0000, ReaderV2NativeLayout.SHADOW_TAG, 'diff chapter=%{public}d page=%{public}d %{public}s',
        session.document.chapterIndex, target, ReaderV2NativeLayout.firstDifference(wanted, actual));
    }
    const done = session.pageSet.complete && target === session.pageSet.pages.length - 1;
    if (done || ReaderV2NativeLayout.shadowQueue.length === 0 || (state.same + state.different) % 10 === 0) {
      hilog.info(0x0000, ReaderV2NativeLayout.SHADOW_TAG,
        'summary %{public}s chapter=%{public}d pages=%{public}d same=%{public}d diff=%{public}d complete=%{public}s ' +
          'referenceMs=%{public}d',
        Array.from(state.kinds.entries()).map((entry: [string, number]): string => `${entry[0]}:${entry[1]}`).join(','),
        session.document.chapterIndex, state.same + state.different, state.same, state.different, done ? 'yes' : 'no', state.referenceMs);
    }
  }

  /** 只定了断页的页没有显示内容，只比断页位置。 */
  private static signatureFor(kind: string, page: ReaderV2PageLayout): string {
    return kind === 'count' ? ['break', page.pageIndex, page.displayStart, page.displayEnd, page.sourceStart,
      page.sourceEnd].join(' ') : ReaderV2NativeLayout.pageSignature(page);
  }

  /** 对照会话用原来的方式排一页，返回耗时。 */
  private static appendReference(reference: ReaderV2PaginationSession): number {
    const startedAt = Date.now();
    ReaderV2Paginator.appendPages(reference, 1);
    return Date.now() - startedAt;
  }

  private static firstDifference(wanted: string, actual: string): string {
    const left = wanted.split('\n');
    const right = actual.split('\n');
    let first = -1;
    let count = 0;
    for (let index = 0; index < Math.max(left.length, right.length); index++) {
      if (left[index] === right[index]) continue;
      count++;
      if (first < 0) first = index;
    }
    if (first < 0) return 'same';
    return `lines=${count}/${Math.max(left.length, right.length)} first=${first} old=[${(left[first] ?? '')
      .substring(0, 600)}] native=[${(right[first] ?? '').substring(0, 600)}]`;
  }

  /** 页面里与排版有关的数据逐项写成文本（显示用的段落取行数、段高和每行起止）。 */
  private static pageSignature(page: ReaderV2PageLayout): string {
    const parts: string[] = [];
    parts.push(['page', page.pageIndex, page.displayStart, page.displayEnd, page.sourceStart, page.sourceEnd,
      page.lineStretchPx, page.contentBottomPx, page.chapterEndWrapTop, page.chapterEndMode, page.fragments.length,
      page.actions.length, page.decorations.length, page.selectionText.length, page.selectionX, page.selectionY,
      page.selectionWidth, page.selectionHeight, page.identity].join(' '));
    for (const fragment of page.fragments) parts.push(ReaderV2NativeLayout.fragmentSignature(fragment));
    for (const action of page.actions) {
      parts.push(['action', action.actionId, ReaderV2NativeLayout.rect(action)].join(' '));
    }
    for (const decoration of page.decorations) {
      parts.push(['decoration', decoration.kind, decoration.image, decoration.rect.left, decoration.rect.top,
        decoration.rect.right, decoration.rect.bottom, decoration.color, decoration.radius, decoration.group,
        decoration.frame, decoration.glyphX, decoration.glyphY, decoration.glyph ? decoration.glyph.getHeight() : -1].join(' '));
    }
    return parts.join('\n');
  }

  private static rect(action: ReaderV2ActionHitArea): string {
    return `${action.rect.left},${action.rect.top},${action.rect.right},${action.rect.bottom}`;
  }

  private static fragmentSignature(fragment: ReaderV2PageFragment): string {
    const values: (string | number | boolean)[] = ['fragment', fragment.blockIndex, fragment.localStart,
      fragment.localEnd, fragment.displayStart, fragment.displayEnd, fragment.paragraphX, fragment.paragraphY,
      fragment.paragraphHeight, fragment.clipRect.left, fragment.clipRect.top, fragment.clipRect.right,
      fragment.clipRect.bottom, fragment.title, fragment.titleEnd, fragment.titleContinuation, fragment.fixedGapBefore,
      fragment.leadReservePx, fragment.dropCapTopPx, fragment.dropCapBoxPx, fragment.dropCapSpanPx,
      fragment.blockContinuation, fragment.selectionPageStart, fragment.selectionPageEnd, fragment.selectionBreakAfter,
      fragment.selectionRuns.length, fragment.fontStrokes.length, fragment.regexRanges.join(','),
      fragment.regexBubbleSegments.length, fragment.commentBubbleSegments.length, fragment.imageSource,
      fragment.card ? fragment.card.height : -1];
    const paragraph = fragment.paragraph;
    if (paragraph) {
      values.push(paragraph.getLineCount(), paragraph.getHeight(), paragraph.getLongestLine());
      for (const line of paragraph.getLineMetrics()) {
        values.push(`${line.startIndex}-${line.endIndex}@${line.topHeight}+${line.height}`);
      }
    }
    for (const segment of fragment.regexBubbleSegments) values.push(JSON.stringify(segment));
    for (const segment of fragment.commentBubbleSegments) values.push(JSON.stringify(segment));
    return values.join(' ');
  }
}
