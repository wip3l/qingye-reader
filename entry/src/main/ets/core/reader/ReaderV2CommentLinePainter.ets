import drawing from '@ohos.graphics.drawing';
import common2D from '@ohos.graphics.common2D';
import graphicsText from '@ohos.graphics.text';
import { ReaderCommentLineSpec } from './ReaderCommentLine';
import { ReaderV2Rect } from './ReaderV2LayoutSnapshot';
import { ReaderV2CommentLineMark, ReaderV2PageFragment, ReaderV2PageLayout } from './ReaderV2PageLayout';
import { ReaderRulingSegment, ReaderV2RulingPainter } from './ReaderV2RulingPainter';

/** 点开评论时一行文字的底色框。四个角只有露在外面的才做圆角。 */
export class ReaderCommentFocusRect {
  leftPx: number = 0;
  topPx: number = 0;
  widthPx: number = 0;
  heightPx: number = 0;
  topLeft: boolean = true;
  topRight: boolean = true;
  bottomLeft: boolean = true;
  bottomRight: boolean = true;
  key: string = '';
}

/**
 * 段评画线的绘制与点按判定，坐标都是页内像素。由 ReaderV2PagePainter 调用，常驻页、翻页纹理、双页和滚动模式一致。
 * 线不参与排版，画在字形下方，与自己划的线同一高度；重叠的部分只画自己的线（见 ReaderV2CommentLineMark.pieces）。
 * 同一行已有“文字划线”时往下让开，两条线不叠在一起。
 */
export class ReaderV2CommentLinePainter {
  static paint(canvas: drawing.Canvas, page: ReaderV2PageLayout): void {
    const spec = page.commentLineSpec;
    if (!spec || page.commentLines.length === 0) return;
    const ruled = ReaderV2RulingPainter.segments(page);
    const path = new drawing.Path();
    let empty = true;
    for (const mark of page.commentLines) {
      for (let index = 0; index + 1 < mark.pieces.length; index += 2) {
        for (const box of ReaderV2CommentLinePainter.lineBoxes(page, mark.pieces[index], mark.pieces[index + 1],
          graphicsText.RectHeightStyle.TIGHT)) {
          ReaderV2CommentLinePainter.append(path, spec, box, ReaderV2CommentLinePainter.lineY(page, ruled, box));
          empty = false;
        }
      }
    }
    if (empty) return;
    // 一页的线合成一条路径一次画完：点线一页有几百个点，逐个提交在低端机上看得出掉帧。
    const pen = new drawing.Pen();
    pen.setAntiAlias(true);
    pen.setColor(ReaderV2CommentLinePainter.color(spec.color));
    pen.setStrokeWidth(ReaderV2CommentLinePainter.strokeVp(spec.style) * spec.unitPx);
    pen.setCapStyle(drawing.CapStyle.ROUND_CAP);
    pen.setJoinStyle(drawing.JoinStyle.ROUND_JOIN);
    canvas.attachPen(pen);
    canvas.drawPath(path);
    canvas.detachPen();
  }

  /** 点中的画线段落的入口标记，没点中返回空串。 */
  static hitTest(page: ReaderV2PageLayout, x: number, y: number): string {
    for (const mark of page.commentLines) {
      for (const box of ReaderV2CommentLinePainter.lineBoxes(page, mark.displayStart, mark.displayEnd,
        graphicsText.RectHeightStyle.MAX)) {
        if (box.contains(x, y, 0, 0)) return mark.marker;
      }
    }
    return '';
  }

  /** 一段文字在本页每行一个框。同一行会因字体、字号、标点挤压分成几个框，合成一个，线和底色才不会断开。 */
  static lineBoxes(page: ReaderV2PageLayout, displayStart: number, displayEnd: number,
    heightStyle: graphicsText.RectHeightStyle): ReaderV2Rect[] {
    const result: ReaderV2Rect[] = [];
    for (const fragment of page.fragments) {
      ReaderV2CommentLinePainter.collect(fragment, displayStart, displayEnd, heightStyle, result);
    }
    return result;
  }

  /** 一段画线文字的底色：每行一框，把行下的线也盖进去，上下行首尾相接不重叠（底色半透明，重叠处会变深）。 */
  static focusRects(page: ReaderV2PageLayout, mark: ReaderV2CommentLineMark, padPx: number): ReaderCommentFocusRect[] {
    const result: ReaderCommentFocusRect[] = [];
    const boxes = ReaderV2CommentLinePainter.lineBoxes(page, mark.displayStart, mark.displayEnd,
      graphicsText.RectHeightStyle.TIGHT);
    const ruled = ReaderV2RulingPainter.segments(page);
    let previous: ReaderCommentFocusRect | null = null;
    for (const box of boxes) {
      const rect = new ReaderCommentFocusRect();
      rect.leftPx = Math.round(box.left - padPx);
      rect.topPx = Math.round(box.top - padPx);
      rect.widthPx = Math.round(box.right + padPx) - rect.leftPx;
      rect.heightPx = Math.round(ReaderV2CommentLinePainter.lineY(page, ruled, box) + padPx) - rect.topPx;
      rect.key = `comment_${page.identity}_${mark.displayStart}_${rect.leftPx}_${rect.topPx}`;
      // 行距正常时下一行从上一行的底边接起（上一行要盖全自己的线）；隔得远（行距很大）就各自成框。
      const joint = previous ? previous.topPx + previous.heightPx : 0;
      if (previous && rect.topPx > previous.topPx && rect.topPx - joint < padPx * 2 && joint < rect.topPx + rect.heightPx) {
        rect.heightPx += rect.topPx - joint;
        rect.topPx = joint;
        const right = rect.leftPx + rect.widthPx;
        const previousRight = previous.leftPx + previous.widthPx;
        rect.topLeft = previous.leftPx > rect.leftPx + padPx;
        rect.topRight = previousRight < right - padPx;
        previous.bottomLeft = rect.leftPx > previous.leftPx + padPx;
        previous.bottomRight = right < previousRight - padPx;
      }
      result.push(rect);
      previous = rect;
    }
    return result;
  }

  private static lineY(page: ReaderV2PageLayout, ruled: ReaderRulingSegment[], box: ReaderV2Rect): number {
    const base = box.bottom + Math.max(1.5, box.height() * 0.1);
    const spec = page.commentLineSpec;
    const ruling = page.ruling;
    if (!spec || !ruling || ruled.length === 0) return base;
    // 两条线的中心至少隔开这么远才看得清是两条。
    const apart = (ruling.widthPx + ReaderV2CommentLinePainter.strokeVp(spec.style) * spec.unitPx) / 2 + 1.4 * spec.unitPx;
    let y = base;
    for (const segment of ruled) {
      if (segment.right <= box.left || segment.left >= box.right || segment.y <= box.top ||
        segment.y >= box.bottom + box.height()) continue;
      if (Math.abs(segment.y - base) < apart) y = Math.max(y, segment.y + apart);
    }
    return y;
  }

  private static collect(fragment: ReaderV2PageFragment, displayStart: number, displayEnd: number,
    heightStyle: graphicsText.RectHeightStyle, out: ReaderV2Rect[]): void {
    if (!fragment.paragraph || displayEnd <= fragment.displayStart || displayStart >= fragment.displayEnd) return;
    const start = Math.max(0, displayStart - fragment.displayStart);
    const end = Math.min(fragment.localEnd - fragment.localStart, displayEnd - fragment.displayStart);
    if (end <= start) return;
    let current: ReaderV2Rect | null = null;
    for (const box of fragment.paragraph.getRectsForRange({ start: start, end: end },
      graphicsText.RectWidthStyle.TIGHT, heightStyle)) {
      const left = Math.max(fragment.clipRect.left, fragment.paragraphX + box.rect.left);
      const right = Math.min(fragment.clipRect.right, fragment.paragraphX + box.rect.right);
      const top = fragment.paragraphY + box.rect.top;
      const bottom = fragment.paragraphY + box.rect.bottom;
      // 跨页段落的片段只显示裁剪区里的行。
      const middle = (top + bottom) / 2;
      if (right <= left || bottom <= top || middle <= fragment.clipRect.top || middle >= fragment.clipRect.bottom) continue;
      if (current && middle > current.top && middle < current.bottom && left >= current.left) {
        current.top = Math.min(current.top, top);
        current.bottom = Math.max(current.bottom, bottom);
        current.right = Math.max(current.right, right);
        continue;
      }
      current = new ReaderV2Rect(left, top, right, bottom);
      out.push(current);
    }
  }

  private static strokeVp(style: string): number {
    return style === 'dotted' ? 1.6 : (style === 'dashed' ? 1.2 : 1);
  }

  private static append(path: drawing.Path, spec: ReaderCommentLineSpec, box: ReaderV2Rect, y: number): void {
    const unit = spec.unitPx;
    // 圆头会往两端各多出半个线粗，往里收，免得比文字宽。
    const inset = ReaderV2CommentLinePainter.strokeVp(spec.style) * unit / 2;
    const left = box.left + inset;
    const right = box.right - inset;
    if (right <= left) return;
    if (spec.style === 'dotted' || spec.style === 'dashed') {
      // 点就是一小截圆头线，长度给到几乎为零才是圆的。
      const length = (spec.style === 'dotted' ? 0.05 : 5.8) * unit;
      const step = (spec.style === 'dotted' ? 5.6 : 11) * unit;
      for (let x = left; x < right; x += step) {
        path.moveTo(x, y);
        path.lineTo(Math.min(right, x + length), y);
      }
      return;
    }
    path.moveTo(left, y);
    if (spec.style !== 'wavy') {
      path.lineTo(right, y);
      return;
    }
    const half = 5 * unit;
    const height = 2 * unit;
    let up = true;
    for (let x = left; x < right; x += half) {
      const next = Math.min(right, x + half);
      path.quadTo((x + next) / 2, y + (up ? -height : height), next, y);
      up = !up;
    }
  }

  // Pen.setColor(number) only exists from API 18; the colour-object overload works on every supported API.
  private static color(value: number): common2D.Color {
    const color = value >>> 0;
    return {
      alpha: (color >>> 24) & 0xFF,
      red: (color >>> 16) & 0xFF,
      green: (color >>> 8) & 0xFF,
      blue: color & 0xFF
    };
  }
}
