import { ReaderV2LayoutSnapshot, ReaderV2Rect } from './ReaderV2LayoutSnapshot';
import { ReaderV2PageDecoration, ReaderV2PageFragment, ReaderV2PageLayout } from './ReaderV2PageLayout';

/** Space the chapter-head ornament takes from the title group, in pixels. All zero when there is no ornament. */
export class ReaderV2ChapterHeadMetrics {
  widthPx: number = 0;
  heightPx: number = 0;
  /** Gap between the ornament and the title text. */
  gapPx: number = 0;
  /** 'side': width taken from the left of every title line (ornament + gap). */
  reservePx: number = 0;
  /** Added to the title's top / bottom margin so the ornament never overlaps neighbouring content. */
  extraTopPx: number = 0;
  extraBottomPx: number = 0;
}

/**
 * 章首饰图的尺寸与位置。尺寸只由标题字号、分段与否和主题设置决定，不依赖标题实际排出几行，
 * 这样先定下留给饰图的宽度再排标题，不会互相影响。
 *
 * - side：高 = 整组标题按每块一行估出的高度 × 倍数，紧贴标题文字，上下居中于实际的标题组；
 *   比标题组高出的部分平分到标题上下边距里。宽度最多占版心的 30%。
 * - top / bottom：高 = 标题字号 × 0.9 × 倍数，单独占一行（算进标题上 / 下边距）。横向按主题的 align 摆
 *   （空串跟着标题的对齐方式），再按 offset 挪（单位半个版心宽），始终留在版心里。
 * 饰图与标题文字的间距 = 标题字号 × gap，留位跟着变，所以调大间距也不会压到相邻内容。
 */
export class ReaderV2ChapterHeadLayout {
  /** 一行标题的行框高相对字号的估计值（含字体自带的上下留白）。 */
  private static readonly LINE_BOX: number = 1.25;
  private static readonly MAX_SIDE_WIDTH: number = 0.3;

  static metrics(snapshot: ReaderV2LayoutSnapshot, titleBlocks: number, columnWidth: number): ReaderV2ChapterHeadMetrics {
    const result = new ReaderV2ChapterHeadMetrics();
    const head = snapshot.chapterHead;
    if (!head.image || titleBlocks <= 0 || columnWidth <= 1) return result;
    const font = snapshot.titleFontSizePx;
    const aspect = Math.max(0.05, Math.min(20, head.aspect > 0 ? head.aspect : 1));
    const scale = Math.max(0.5, Math.min(10, head.scale > 0 ? head.scale : 1));
    const stacked = head.placement === 'top' || head.placement === 'bottom';
    // 与 ThemePackageFormat.chapterHeadDefaultGap 一致；这里不引用格式层，排版模块保持只依赖阅读器自己的类型。
    const gap = Math.min(2, head.gap >= 0 ? head.gap : (stacked ? 0.3 : 0.35));
    if (head.placement === 'top' || head.placement === 'bottom') {
      // 按标题里最大那一行的字号算：分段时第二行（章名）常被放大，只按第一行（序号）算会出现“章名大、饰图小”。
      const largest = titleBlocks > 1 ? font * Math.max(1, snapshot.titleSecondaryScale) : font;
      let height = largest * 0.9 * scale;
      let width = height * aspect;
      if (width > columnWidth) {
        width = columnWidth;
        height = width / aspect;
      }
      result.widthPx = width;
      result.heightPx = height;
      result.gapPx = font * gap;
      if (head.placement === 'top') result.extraTopPx = height + result.gapPx;
      else result.extraBottomPx = height + result.gapPx;
      return result;
    }
    const nominal = font * ReaderV2ChapterHeadLayout.LINE_BOX + (titleBlocks > 1 ?
      snapshot.titleLineGapPx + font * snapshot.titleSecondaryScale * ReaderV2ChapterHeadLayout.LINE_BOX : 0);
    let height = nominal * scale;
    let width = height * aspect;
    const maxWidth = columnWidth * ReaderV2ChapterHeadLayout.MAX_SIDE_WIDTH;
    if (width > maxWidth) {
      width = maxWidth;
      height = width / aspect;
    }
    result.widthPx = width;
    result.heightPx = height;
    result.gapPx = font * gap;
    result.reservePx = width + result.gapPx;
    const overflow = Math.max(0, (height - nominal) / 2);
    result.extraTopPx = overflow;
    result.extraBottomPx = overflow;
    return result;
  }

  /**
   * Puts the ornament on a finished page (fragments already at their final positions). 'side' needs the whole
   * title group on this page; 'top' needs its first line and 'bottom' its last.
   */
  static place(page: ReaderV2PageLayout, snapshot: ReaderV2LayoutSnapshot, metrics: ReaderV2ChapterHeadMetrics,
    column: ReaderV2Rect): void {
    const head = snapshot.chapterHead;
    if (!head.image || metrics.widthPx <= 0.5 || metrics.heightPx <= 0.5) return;
    let first: ReaderV2PageFragment | null = null;
    let last: ReaderV2PageFragment | null = null;
    for (const fragment of page.fragments) {
      if (!fragment.title || !fragment.paragraph) continue;
      if (!first && !fragment.titleContinuation && fragment.localStart === 0) first = fragment;
      if (fragment.titleEnd) last = fragment;
    }
    let left = column.left;
    if (head.placement === 'top' || head.placement === 'bottom') {
      const free = Math.max(0, column.width() - metrics.widthPx);
      const align = head.align || snapshot.titleAlignment;
      let offsetPx = align === 'center' ? free / 2 : (align === 'right' ? free : 0);
      offsetPx += Math.max(-1, Math.min(1, head.offset)) * column.width() / 2;
      left = column.left + Math.max(0, Math.min(free, offsetPx));
    }
    let top = 0;
    if (head.placement === 'top') {
      if (!first) return;
      top = first.paragraphY - metrics.gapPx - metrics.heightPx;
    } else if (head.placement === 'bottom') {
      if (!last) return;
      top = last.paragraphY + last.paragraphHeight + metrics.gapPx;
    } else {
      if (!first || !last) return;
      top = (first.paragraphY + last.paragraphY + last.paragraphHeight - metrics.heightPx) / 2;
      left = ReaderV2ChapterHeadLayout.sideLeft(page, column, metrics);
    }
    const decoration = new ReaderV2PageDecoration();
    decoration.image = head.image;
    decoration.rect = new ReaderV2Rect(left, top, left + metrics.widthPx, top + metrics.heightPx);
    page.decorations.push(decoration);
  }

  /**
   * 左侧饰图紧贴标题文字：标题段落排在“版心左边 + 让出宽度（+ 标题气泡端饰）”之后，居中 / 靠右时文字在段落里
   * 还有一段偏移，饰图跟着最宽那行左移同样的距离。这样靠左时贴版心，居中时饰图连标题整组居中，靠右时整组靠右。
   */
  private static sideLeft(page: ReaderV2PageLayout, column: ReaderV2Rect, metrics: ReaderV2ChapterHeadMetrics): number {
    let shift = Number.POSITIVE_INFINITY;
    for (const fragment of page.fragments) {
      if (!fragment.title || !fragment.paragraph) continue;
      const count = fragment.paragraph.getLineCount();
      for (let i = 0; i < count; i++) {
        const line = fragment.paragraph.getLineMetrics(i);
        if (line && line.width > 0.5) shift = Math.min(shift, line.left);
      }
    }
    if (!Number.isFinite(shift) || shift <= 0) return column.left;
    return Math.min(column.left + shift, column.right - metrics.widthPx);
  }
}
