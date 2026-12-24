import image from '@ohos.multimedia.image';
import drawing from '@ohos.graphics.drawing';
import common2D from '@ohos.graphics.common2D';
import { ReaderLiftTurnGeometry, ReaderLiftTurnPose } from './ReaderLiftTurnGeometry';

/** 一级预模糊的页面：比原图小、四周留了透明边，模糊的虚边才画得出来。 */
export class ReaderLiftSoftLevel {
  /** 模糊半径（vp）。 */
  readonly blur: number;
  readonly bitmap: image.PixelMap;
  /** 四周透明边的宽度，按原页面的像素算。 */
  readonly margin: number;
  /** 整张位图相当于原页面多少像素。取整后比页面加两条透明边略大，铺的时候要按它算才对得准。 */
  readonly spanX: number;
  readonly spanY: number;

  constructor(blur: number, bitmap: image.PixelMap, margin: number, spanX: number, spanY: number) {
    this.blur = blur;
    this.bitmap = bitmap;
    this.margin = margin;
    this.spanX = spanX;
    this.spanY = spanY;
  }
}

/**
 * 一页的各级模糊。画面上每一处取相邻两级交叉淡入，合起来就是由近到远逐渐变糊，不用每帧现算模糊。
 * 预先备好的一份会同时被缓存和正在播的翻页拿着，按引用计数释放；建好时算一份引用。
 */
export class ReaderLiftSoftPage {
  readonly levels: ReaderLiftSoftLevel[];
  private holders: number = 1;

  constructor(levels: ReaderLiftSoftLevel[]) {
    this.levels = levels;
  }

  retain(): ReaderLiftSoftPage {
    this.holders++;
    return this;
  }

  release(): void {
    if (--this.holders !== 0) return;
    // 画过的位图要等渲染线程用完才能放。
    setTimeout((): void => {
      for (const level of this.levels) level.bitmap.release().catch((): void => {});
    }, 64);
  }
}

/** 一帧要画的内容。under 为空表示下面那页由界面上的真页面呈现，画布只画压暗、投影和升起的那张。 */
export class ReaderLiftTurnFrame {
  sheet: image.PixelMap | null = null;
  sheetSoft: ReaderLiftSoftPage | null = null;
  under: image.PixelMap | null = null;
  underSoft: ReaderLiftSoftPage | null = null;
  /** 0 平放，1 完全飘走；往回翻时由调用方从 1 走到 0。 */
  progress: number = 0;
  vertical: boolean = false;
  /** 右→左阅读：向右飘走。 */
  mirrored: boolean = false;
  dark: boolean = false;
  /** 纸色。 */
  paper: common2D.Color = { alpha: 255, red: 255, green: 255, blue: 255 };
}

const LEVEL_BLUR: number[] = [2, 4.5, 9, 16];
/** 明暗与纸色沿翻动方向分多少格插值。 */
const TINT_CELLS: number = 16;
/** 渐变蒙版上取几个点来描淡入的快慢。 */
const FADE_STOPS: number = 6;
/** 纸边由外到内的几条线（以那一处的模糊半径为单位）和各自的浓度，与模糊图自己的虚边对得上。 */
const EDGE_STOPS: number[] = [-1.1, -0.45, 0, 0.45, 1.1];
const EDGE_ALPHAS: number[] = [0, 0.2, 0.5, 0.8, 1];
/** 投影边缘在这些位置上取样（以柔边宽度为单位，负数在纸内）。 */
const SHADOW_STOPS: number[] = [-0.5, -0.2, 0.1, 0.4, 0.7, 1, 1.5];

/**
 * 「升起」翻页的绘制：把整页贴图按透视贴到抬起的纸上，越高越糊，并在下面那页落下跟着高度变软的投影。坐标与贴图都是像素。
 * 页面贴图一律用 drawImageRect：渲染服务认得上一帧画过的同一张位图；网格贴图每帧都要把整张位图重新导入一遍，
 * 双页一帧就要多花七八毫秒，所以网格只用来画投影和明暗，引用一张极小的白图。
 */
export class ReaderLiftTurnPainter {
  private static whiteBitmap: image.PixelMap | null = null;
  private readonly matrix: drawing.Matrix = new drawing.Matrix();

  /**
   * 整页贴图修成纸片：四角切圆、最外一圈像素透明，斜着贴时边缘才没有锯齿。改的是传入的位图本身；
   * 切掉的地方平放时露出下面同样底色的页面，看不出来。
   */
  static trimSheet(bitmap: image.PixelMap, density: number): void {
    try {
      const size = bitmap.getImageInfoSync().size;
      const canvas = new drawing.Canvas(bitmap);
      const radius = ReaderLiftTurnGeometry.CORNER_VP * density;
      const pen = new drawing.Pen();
      pen.setBlendMode(drawing.BlendMode.CLEAR);
      pen.setStrokeWidth(2);
      canvas.attachPen(pen);
      canvas.drawRect({ left: 0, top: 0, right: size.width, bottom: size.height });
      canvas.detachPen();
      // 四角各清掉方块与四分之一圆之间的那一小片。
      const eraser = new drawing.Brush();
      eraser.setAntiAlias(true);
      eraser.setBlendMode(drawing.BlendMode.DST_OUT);
      eraser.setColor(255, 0, 0, 0);
      canvas.attachBrush(eraser);
      const right = size.width;
      const bottom = size.height;
      const corners: number[][] = [[0, 0, 1, 1], [right, 0, -1, 1], [right, bottom, -1, -1], [0, bottom, 1, -1]];
      for (const corner of corners) {
        const x = corner[0];
        const y = corner[1];
        const dx = corner[2] * radius;
        const dy = corner[3] * radius;
        const path = new drawing.Path();
        path.moveTo(x, y);
        path.lineTo(x + dx, y);
        // 圆弧用三次曲线近似，系数是常用的 0.5523。
        path.cubicTo(x + dx * 0.4477, y, x, y + dy * 0.4477, x, y + dy);
        path.close();
        canvas.drawPath(path);
      }
      canvas.detachBrush();
    } catch (error) {
      console.warn('[LiftTurn] trim sheet failed:', error);
    }
  }

  /**
   * 由整页贴图做出各级模糊；width、height 是页面的像素大小，贴图可以是缩小过的。逐级从上一级缩小、再补上差的那点模糊，
   * 每级都只处理很小的图。onlyUnder 只留下面那页用得到的中间两级；原图没缩小过时第一级仍要做，直接跳着缩会漏掉
   * 笔画，只是做完就放掉。
   */
  static soften(source: image.PixelMap, width: number, height: number, density: number,
    onlyUnder: boolean = false): ReaderLiftSoftPage | null {
    const levels: ReaderLiftSoftLevel[] = [];
    let passing: image.PixelMap | null = null;
    try {
      const shrink = width / Math.max(1, source.getImageInfoSync().size.width);
      let previous = source;
      let previousMargin = 0;
      let previousSpanX = width;
      let previousSpanY = height;
      let previousSigma = 0;
      for (let index = 0; index < LEVEL_BLUR.length; index++) {
        if (onlyUnder && (index === 3 || (index === 0 && shrink > 2.5))) continue;
        const blur = LEVEL_BLUR[index];
        // 圆形取样半径 r 的观感约等于标准差 0.55r 的高斯模糊。
        const sigma = blur * density * 0.55;
        // 越糊越可以缩小：标准差还有约一个像素，放大回去就看不出格子。
        const scale = 1 / Math.max(1, Math.min(16, Math.floor(sigma / 0.95)));
        const margin = Math.ceil((sigma * 2.4 + density) * scale) / scale;
        const columns = Math.max(4, Math.ceil((width + margin * 2) * scale));
        const rows = Math.max(4, Math.ceil((height + margin * 2) * scale));
        const bitmap = ReaderLiftTurnPainter.createBitmap(columns, rows);
        const canvas = new drawing.Canvas(bitmap);
        canvas.clear({ alpha: 0, red: 0, green: 0, blue: 0 });
        const pad = (margin - previousMargin) * scale;
        const target: common2D.Rect = {
          left: pad, top: pad,
          right: pad + previousSpanX * scale, bottom: pad + previousSpanY * scale
        };
        const missing = Math.sqrt(Math.max(0, sigma * sigma - previousSigma * previousSigma)) * scale;
        const brush = new drawing.Brush();
        brush.setImageFilter(drawing.ImageFilter.createBlurImageFilter(missing, missing, drawing.TileMode.DECAL));
        canvas.saveLayer({ left: 0, top: 0, right: columns, bottom: rows }, brush);
        canvas.drawImageRect(previous, target, new drawing.SamplingOptions(drawing.FilterMode.FILTER_MODE_LINEAR));
        canvas.restore();
        if (onlyUnder && index === 0) passing = bitmap; else {
          levels.push(new ReaderLiftSoftLevel(blur, bitmap, margin, columns / scale, rows / scale));
        }
        previous = bitmap;
        previousMargin = margin;
        previousSpanX = columns / scale;
        previousSpanY = rows / scale;
        previousSigma = sigma;
      }
      if (passing) passing.release().catch((): void => {});
      return new ReaderLiftSoftPage(levels);
    } catch (error) {
      console.warn('[LiftTurn] soften failed:', error);
      new ReaderLiftSoftPage(levels).release();
      return null;
    }
  }

  private static createBitmap(width: number, height: number): image.PixelMap {
    const options: image.InitializationOptions = {
      size: { width: width, height: height },
      pixelFormat: image.PixelMapFormat.RGBA_8888,
      alphaType: image.AlphaType.PREMUL,
      editable: true
    };
    // 交给渲染服务反复画的位图要用 DMA 内存：堆内存的会在它那边留下释放不掉的显存副本。
    try {
      const bitmap = image.createPixelMapUsingAllocatorSync(options, image.AllocatorType.DMA);
      if (bitmap) return bitmap;
    } catch (_) {
    }
    return image.createPixelMapSync(new ArrayBuffer(width * height * 4), options);
  }

  /** 网格用的小白图。故意用普通内存：这么小会直接随绘制指令带过去，不用每帧映射一块缓冲。 */
  private static white(): image.PixelMap {
    let bitmap = ReaderLiftTurnPainter.whiteBitmap;
    if (!bitmap) {
      bitmap = image.createPixelMapSync(new Uint8Array(8 * 8 * 4).fill(255).buffer, {
        size: { width: 8, height: 8 },
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        alphaType: image.AlphaType.PREMUL,
        editable: false
      });
      ReaderLiftTurnPainter.whiteBitmap = bitmap;
    }
    return bitmap;
  }

  paint(canvas: drawing.Canvas, frame: ReaderLiftTurnFrame, width: number, height: number, density: number): void {
    const sheet = frame.sheet;
    if (!sheet || width <= 0 || height <= 0) return;
    const pose = ReaderLiftTurnGeometry.pose(width, height, frame.vertical, density, frame.progress);
    const full: common2D.Rect = { left: 0, top: 0, right: width, bottom: height };
    const sampling = new drawing.SamplingOptions(drawing.FilterMode.FILTER_MODE_LINEAR);
    if (frame.under) canvas.drawImageRect(frame.under, full, sampling);
    if (frame.progress >= 1) return;
    if (frame.progress <= 0) {
      canvas.drawImageRect(sheet, full, sampling);
      return;
    }
    if (frame.underSoft) this.paintUnderBlur(canvas, frame.underSoft, pose, frame.mirrored, full, sampling);
    const dim = pose.underDim(frame.dark);
    if (dim > 0.002) canvas.drawColor(Math.round(dim * 255), 0, 0, 0);
    this.paintShadow(canvas, pose, frame.mirrored, frame.dark);
    this.paintSheet(canvas, sheet, frame.sheetSoft, pose, frame.mirrored);
    this.paintTint(canvas, pose, frame);
    this.paintEdge(canvas, pose, frame.mirrored, frame.dark);
  }

  /** 下面那页挨着纸的地方也糊一点，随翻过去慢慢清楚。清楚的底图已经在下面，这里只叠模糊的两级。 */
  private paintUnderBlur(canvas: drawing.Canvas, soft: ReaderLiftSoftPage, pose: ReaderLiftTurnPose,
    mirrored: boolean, full: common2D.Rect, sampling: drawing.SamplingOptions): void {
    const columns = 12;
    const rows = 20;
    let lower = 0;
    for (const level of soft.levels) {
      if (level.blur < 4 || level.blur > 10) continue;
      const vertices: number[] = [];
      const colors: number[] = [];
      let visible = false;
      for (let row = 0; row <= rows; row++) {
        const y = pose.height * row / rows;
        for (let column = 0; column <= columns; column++) {
          const x = pose.width * column / columns;
          pose.sampleShadow(mirrored ? pose.width - x : x, y);
          const weight = ReaderLiftTurnGeometry.clamp01((pose.underBlur() - lower) / (level.blur - lower));
          if (weight > 0.004) visible = true;
          vertices.push(x, y);
          colors.push(ReaderLiftTurnPainter.color(weight, 255, 255, 255));
        }
      }
      if (visible) {
        // 先铺好每处露多少，再只在铺过的地方画图。
        canvas.saveLayer(full, null);
        ReaderLiftTurnPainter.mesh(canvas, columns, rows, vertices, colors);
        const brush = new drawing.Brush();
        brush.setBlendMode(drawing.BlendMode.SRC_IN);
        canvas.attachBrush(brush);
        canvas.drawImageRect(level.bitmap, ReaderLiftTurnPainter.levelRect(level), sampling);
        canvas.detachBrush();
        canvas.restore();
      }
      lower = level.blur;
    }
  }

  /** 投影：网格线顺着投影的边走、按那一处的软硬拉开，边缘再硬也有足够的点。 */
  private paintShadow(canvas: drawing.Canvas, pose: ReaderLiftTurnPose, mirrored: boolean, dark: boolean): void {
    if (pose.shadowPresence() < 0.004) return;
    const alongExtent = pose.vertical ? pose.height : pose.width;
    const acrossExtent = pose.vertical ? pose.width : pose.height;
    const alongScale = pose.scale * pose.cos;
    const alongCenter = pose.vertical ? pose.centerY : pose.centerX;
    const acrossCenter = pose.vertical ? pose.centerX : pose.centerY;
    const alongDrift = pose.vertical ? 0.1 : 0.02;
    const acrossDrift = pose.vertical ? 0.02 : 0.1;
    // 每条横线在翻动方向上的屏幕位置。
    const lines: number[] = [];
    const stops = SHADOW_STOPS.length;
    const near = pose.heightAt(0);
    const far = pose.heightAt(alongExtent);
    const nearEdge = alongCenter - alongExtent / 2 * alongScale + alongDrift * near;
    const farEdge = alongCenter + alongExtent / 2 * alongScale + alongDrift * far;
    for (let index = stops - 1; index >= 0; index--) {
      lines.push(nearEdge - SHADOW_STOPS[index] * pose.shadowSoftness(near));
    }
    for (let index = 1; index < 4; index++) {
      lines.push(nearEdge + (farEdge - nearEdge) * index / 4);
    }
    for (let index = 0; index < stops; index++) {
      lines.push(farEdge + SHADOW_STOPS[index] * pose.shadowSoftness(far));
    }
    const vertices: number[] = [];
    const colors: number[] = [];
    // 日间的影子偏暖，落在米色纸上才不发灰、发绿。
    const red = dark ? 0 : 49;
    const green = dark ? 0 : 19;
    const blue = 0;
    const halfAcross = acrossExtent / 2 * pose.scale;
    // 离投影边缘的距离按纸面两个方向里缩得更狠的那个折算，横过来的软边因此要按倾角拉长，铺窄了影子会被切出直边。
    const acrossStretch = 1 / Math.max(0.2, pose.cos);
    const acrossCells = stops * 2 - 1;
    for (let line = 0; line < lines.length; line++) {
      // 两头的软边很宽时，近的那组线会伸进另一组里；保持先后顺序，格子不会翻面叠两遍。
      const along = line > 0 ? Math.max(lines[line], lines[line - 1]) : lines[line];
      lines[line] = along;
      // 两端的软边按这条线所在那处纸的高度铺。
      const share = ReaderLiftTurnGeometry.clamp01((along - nearEdge) / Math.max(1, farEdge - nearEdge));
      const loft = near + (far - near) * share;
      const soft = pose.shadowSoftness(loft) * acrossStretch;
      const middle = acrossCenter + acrossDrift * loft;
      for (let index = 0; index <= acrossCells; index++) {
        // 横着的宽页面上软边会比半页还宽，两侧各自停在中线，不然中间那块要叠着画两遍。
        const across = index < stops ? Math.min(middle, middle - halfAcross - SHADOW_STOPS[stops - 1 - index] * soft) :
          Math.max(middle, middle + halfAcross + SHADOW_STOPS[index - stops] * soft);
        const x = pose.vertical ? across : along;
        const y = pose.vertical ? along : across;
        pose.sampleShadow(x, y);
        vertices.push(mirrored ? pose.width - x : x, y);
        colors.push(ReaderLiftTurnPainter.color(pose.shadow(dark), red, green, blue));
      }
    }
    ReaderLiftTurnPainter.mesh(canvas, acrossCells, lines.length - 1, vertices, colors);
  }

  private static levelRect(level: ReaderLiftSoftLevel): common2D.Rect {
    return { left: -level.margin, top: -level.margin, right: level.spanX - level.margin,
      bottom: level.spanY - level.margin };
  }

  /** 纸面：一次透视变换里先铺清楚的原图，再把各级模糊按离书面的高度渐变着盖上去。 */
  private paintSheet(canvas: drawing.Canvas, sheet: image.PixelMap, soft: ReaderLiftSoftPage | null,
    pose: ReaderLiftTurnPose, mirrored: boolean): void {
    const width = pose.width;
    const height = pose.height;
    const corners: common2D.Point[] = [{ x: 0, y: 0 }, { x: width, y: 0 }, { x: width, y: height }, { x: 0, y: height }];
    const placed: common2D.Point[] = corners.map((corner: common2D.Point): common2D.Point => {
      const paperX = mirrored ? width - corner.x : corner.x;
      const x = pose.screenX(paperX, corner.y);
      return { x: mirrored ? width - x : x, y: pose.screenY(paperX, corner.y) };
    });
    if (!this.matrix.setPolyToPoly(corners, placed, 4)) return;
    const sampling = new drawing.SamplingOptions(drawing.FilterMode.FILTER_MODE_LINEAR);
    canvas.save();
    canvas.concatMatrix(this.matrix);
    canvas.drawImageRect(sheet, { left: 0, top: 0, right: width, bottom: height }, sampling);
    const levels = soft ? soft.levels : [];
    for (let index = 0; index < levels.length; index++) {
      this.paintLevel(canvas, levels[index], pose, mirrored, index > 0 ? levels[index - 1].blur : 0,
        index + 1 < levels.length ? levels[index + 1].blur : -1, sampling);
    }
    canvas.restore();
  }

  /**
   * 盖上一级模糊：从 lower 到这一级之间淡入（先快后慢，底下更清楚的笔画还在，匀速淡入看着偏清楚），到了就完全盖住
   * 下面几级；超过 upper（下一级已经完全盖住）的部分不用画。
   */
  private paintLevel(canvas: drawing.Canvas, level: ReaderLiftSoftLevel, pose: ReaderLiftTurnPose,
    mirrored: boolean, lower: number, upper: number, sampling: drawing.SamplingOptions): void {
    const extent = pose.vertical ? pose.height : pose.width;
    const margin = level.margin;
    if (pose.blurAt(extent) <= lower + 0.05) return;
    const begin = pose.blurAt(0) >= lower ? -margin : pose.alongOfBlur(lower);
    const end = upper > 0 && pose.blurAt(extent) > upper ? pose.alongOfBlur(upper) + 1 : extent + margin;
    if (end - begin < 1) return;
    // 平行于翻动方向的坐标换到贴图上：右→左阅读时左右颠倒。
    const from = mirrored ? extent - end : begin;
    const to = mirrored ? extent - begin : end;
    const bounds: common2D.Rect = pose.vertical ?
      { left: -margin, top: from, right: pose.width + margin, bottom: to } :
      { left: from, top: -margin, right: to, bottom: pose.height + margin };
    const fadeEnd = Math.min(extent, pose.alongOfBlur(level.blur));
    const faded = pose.blurAt(0) < level.blur && fadeEnd > begin;
    canvas.save();
    canvas.clipRect(bounds, drawing.ClipOp.INTERSECT, false);
    if (!faded) {
      canvas.drawImageRect(level.bitmap, ReaderLiftTurnPainter.levelRect(level), sampling);
      canvas.restore();
      return;
    }
    const start = Math.max(0, begin);
    const colors: number[] = [];
    const positions: number[] = [];
    for (let index = 0; index <= FADE_STOPS; index++) {
      // 淡入开头变化最快，点往前挤。
      const share = Math.pow(index / FADE_STOPS, 1.6);
      const blur = pose.blurAt(start + (fadeEnd - start) * share);
      const alpha = Math.pow(ReaderLiftTurnGeometry.clamp01((blur - lower) / (level.blur - lower)), 0.6);
      colors.push(ReaderLiftTurnPainter.color(alpha, 255, 255, 255));
      positions.push(share);
    }
    const at = (along: number): common2D.Point => {
      const local = mirrored ? extent - along : along;
      return pose.vertical ? { x: 0, y: local } : { x: local, y: 0 };
    };
    canvas.saveLayer(bounds, null);
    canvas.drawImageRect(level.bitmap, ReaderLiftTurnPainter.levelRect(level), sampling);
    const brush = new drawing.Brush();
    brush.setBlendMode(drawing.BlendMode.DST_IN);
    brush.setShaderEffect(drawing.ShaderEffect.createLinearGradient(at(start), at(fadeEnd), colors,
      drawing.TileMode.CLAMP, positions));
    canvas.attachBrush(brush);
    // 比图大一圈：蒙版没盖到的地方会原样留下来。
    canvas.drawRect({ left: bounds.left - margin, top: bounds.top - margin, right: bounds.right + margin,
      bottom: bounds.bottom + margin });
    canvas.detachBrush();
    canvas.restore();
    canvas.restore();
  }

  /**
   * 纸面的明暗：倾斜的地方压暗一点，抬高的地方蒙上淡淡的纸色（空气感），夜间还要整体提亮——夜间投影看不出来，
   * 抬起的那张靠自己变亮才和下面分得开。两样合成一层半透明的颜色，边缘跟着那一处的模糊一起变软。
   */
  private paintTint(canvas: drawing.Canvas, pose: ReaderLiftTurnPose, frame: ReaderLiftTurnFrame): void {
    const extent = pose.vertical ? pose.height : pose.width;
    const span = pose.vertical ? pose.width : pose.height;
    const dark = frame.dark;
    const base = dark ? 0.1 * ReaderLiftTurnGeometry.smooth(0, 0.3, pose.progress) : 0;
    const lift = dark ? 51 : 0;
    const paper = [frame.paper.red, frame.paper.green, frame.paper.blue];
    const warm = dark ? [1, 1, 1] : [0.8, 0.92, 1.06];
    const lines: number[] = [];
    const edges: number[] = [];
    const softAt = (along: number): number => Math.max(0.6, pose.blurAt(along)) * pose.density;
    const near = softAt(0);
    const far = softAt(extent);
    for (let index = 0; index < EDGE_STOPS.length; index++) {
      lines.push(EDGE_STOPS[index] * near);
      edges.push(EDGE_ALPHAS[index]);
    }
    for (let index = 1; index < TINT_CELLS; index++) {
      lines.push(extent * index / TINT_CELLS);
      edges.push(1);
    }
    for (let index = EDGE_STOPS.length - 1; index >= 0; index--) {
      lines.push(extent - EDGE_STOPS[index] * far);
      edges.push(EDGE_ALPHAS[index]);
    }
    const vertices: number[] = [];
    const colors: number[] = [];
    const cells = EDGE_STOPS.length * 2 - 1;
    for (let line = 0; line < lines.length; line++) {
      const along = lines[line];
      const soft = softAt(along);
      const veil = base + 0.3 * Math.pow(Math.min(1, pose.loftAt(along)), 1.6);
      const shade = pose.tiltShade(along, dark);
      const alpha = 1 - (1 - veil) * (1 - shade);
      const tone = paper.map((value: number, channel: number): number => alpha < 0.002 ? 0 :
        Math.max(0, Math.min(255, ((value + lift * veil) * (1 - shade * warm[channel]) - (1 - alpha) * value) / alpha)));
      for (let index = 0; index <= cells; index++) {
        const first = index < EDGE_STOPS.length;
        const stop = first ? index : cells - index;
        const across = first ? EDGE_STOPS[stop] * soft : span - EDGE_STOPS[stop] * soft;
        const x = pose.screenX(pose.vertical ? across : along, pose.vertical ? along : across);
        vertices.push(frame.mirrored ? pose.width - x : x,
          pose.screenY(pose.vertical ? across : along, pose.vertical ? along : across));
        colors.push(ReaderLiftTurnPainter.color(alpha * edges[line] * EDGE_ALPHAS[stop], tone[0], tone[1], tone[2]));
      }
    }
    ReaderLiftTurnPainter.mesh(canvas, cells, lines.length - 1, vertices, colors);
  }

  /** 网格贴图只认画刷，不挂画刷不保证画得出来。 */
  private static mesh(canvas: drawing.Canvas, columns: number, rows: number, vertices: number[],
    colors: number[]): void {
    const brush = new drawing.Brush();
    brush.setAntiAlias(true);
    canvas.attachBrush(brush);
    canvas.drawPixelMapMesh(ReaderLiftTurnPainter.white(), columns, rows, vertices, 0, colors, 0);
    canvas.detachBrush();
  }

  /** 纸边一根细线，贴着书面的那一头最清楚，往抬高处跟着变糊的纸边一起淡掉。 */
  private paintEdge(canvas: drawing.Canvas, pose: ReaderLiftTurnPose, mirrored: boolean, dark: boolean): void {
    const strength = (dark ? 0.1 : 0.13) * ReaderLiftTurnGeometry.smooth(0, 0.08, pose.progress);
    if (strength < 0.004) return;
    const corner = ReaderLiftTurnGeometry.CORNER_VP * pose.density;
    const width = pose.width;
    const height = pose.height;
    const path = new drawing.Path();
    const points: number[][] = [
      [corner, 0], [width - corner, 0], [width, 0], [width, corner], [width, height - corner], [width, height],
      [width - corner, height], [corner, height], [0, height], [0, height - corner], [0, corner], [0, 0], [corner, 0]
    ];
    const screen: number[][] = points.map((point: number[]): number[] => {
      const x = pose.screenX(point[0], point[1]);
      return [mirrored ? width - x : x, pose.screenY(point[0], point[1])];
    });
    path.moveTo(screen[0][0], screen[0][1]);
    for (let index = 1; index < screen.length; index += 3) {
      path.lineTo(screen[index][0], screen[index][1]);
      path.quadTo(screen[index + 1][0], screen[index + 1][1], screen[index + 2][0], screen[index + 2][1]);
    }
    path.close();
    const extent = pose.vertical ? height : width;
    const start = pose.vertical ? pose.screenY(width / 2, 0) : pose.screenX(0, height / 2);
    const end = pose.vertical ? pose.screenY(width / 2, height) : pose.screenX(width, height / 2);
    if (end - start < 1) return;
    const shades: number[] = [];
    const positions: number[] = [];
    const tone = dark ? 255 : 0;
    for (let index = 0; index <= 8; index++) {
      const along = extent * index / 8;
      const at = pose.vertical ? pose.screenY(width / 2, along) : pose.screenX(along, height / 2);
      positions.push(ReaderLiftTurnGeometry.clamp01((at - start) / (end - start)));
      shades.push(ReaderLiftTurnPainter.color(strength *
        (1 - ReaderLiftTurnGeometry.smooth(0.1, 0.55, pose.loftAt(along))), tone, tone, tone));
    }
    const from: common2D.Point = pose.vertical ? { x: 0, y: start } : { x: mirrored ? width - start : start, y: 0 };
    const to: common2D.Point = pose.vertical ? { x: 0, y: end } : { x: mirrored ? width - end : end, y: 0 };
    const pen = new drawing.Pen();
    pen.setAntiAlias(true);
    pen.setStrokeWidth(Math.max(1.5, pose.density));
    pen.setShaderEffect(drawing.ShaderEffect.createLinearGradient(from, to, shades, drawing.TileMode.CLAMP, positions));
    canvas.attachPen(pen);
    canvas.drawPath(path);
    canvas.detachPen();
  }

  private static color(alpha: number, red: number, green: number, blue: number): number {
    const a = Math.round(ReaderLiftTurnGeometry.clamp01(alpha) * 255);
    return ((a << 24) | (Math.round(red) << 16) | (Math.round(green) << 8) | Math.round(blue)) >>> 0;
  }
}
