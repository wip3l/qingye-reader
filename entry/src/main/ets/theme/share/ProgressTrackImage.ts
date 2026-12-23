// 进度条轨道图的纯计算：该重复还是整条拉长、两端在哪、去掉纯色底、拉长时怎么切片。
// 应用、桌面主题编辑器和回归脚本共用，只收发像素数组，不碰平台接口。

/** 判断用的高度：先把图按面积平均缩到这么高再看，和原图大小、清晰度无关。 */
const ANALYSIS_HEIGHT: number = 40;
const ANALYSIS_MIN_WIDTH: number = 24;
const ANALYSIS_MAX_WIDTH: number = 480;
/** 窄过这个宽高比的图不会是整条的，一律按重复。 */
const STRETCH_MIN_ASPECT: number = 1.8;
/** 找到的两端各多留一点，圆头收尾的那段弧线不会被拉长。 */
const END_MARGIN: number = 0.02;
/** 单轨道自动找两端时，一端超过图高的这么多倍就不算：那是从头到尾的渐变色，不是端头。 */
const SHARED_END_MAX_HEIGHTS: number = 2.4;
/** 中段平铺时最多切这么多块。 */
const MAX_MIDDLE_PIECES: number = 64;

/** 一张轨道图的判断结果。 */
export class TrackImageVerdict {
  /** 整条拉长（两端有形状或左右接不上），否则左右重复。 */
  stretch: boolean = false;
  /** 自动找到的左右两端，占图宽的比例。 */
  left: number = 0;
  right: number = 0;
  /** 整张图没有一点透明。 */
  opaque: boolean = false;
  /** 不透明，但四角是同一种底色，可以一键去掉。 */
  plainBackground: boolean = false;
}

/** 拉长时的一块：在轨道上从 x 起占 width 宽，里面的整张图按 imageWidth 宽画、左边在 imageX。 */
export class TrackStretchPiece {
  x: number = 0;
  width: number = 0;
  imageX: number = 0;
  imageWidth: number = 0;
}

function median(values: number[]): number {
  if (values.length === 0) return 0;
  const sorted = values.slice().sort((a: number, b: number): number => a - b);
  return sorted[Math.floor(sorted.length / 2)];
}

function average(values: number[], from: number, to: number): number {
  let sum = 0;
  for (let i = from; i < to; i++) sum += values[i];
  return to > from ? sum / (to - from) : 0;
}

/** 按面积平均缩小；像素是 RGBA 四字节，结果 0–1、颜色已乘过透明度（透明处的颜色不掺进来）。 */
function shrink(pixels: Uint8Array, width: number, height: number, outWidth: number, outHeight: number,
  premultiplied: boolean): Float32Array {
  const out = new Float32Array(outWidth * outHeight * 4);
  for (let y = 0; y < outHeight; y++) {
    const y0 = Math.floor(y * height / outHeight);
    const y1 = Math.max(y0 + 1, Math.floor((y + 1) * height / outHeight));
    for (let x = 0; x < outWidth; x++) {
      const x0 = Math.floor(x * width / outWidth);
      const x1 = Math.max(x0 + 1, Math.floor((x + 1) * width / outWidth));
      let r = 0;
      let g = 0;
      let b = 0;
      let a = 0;
      for (let sy = y0; sy < y1; sy++) {
        for (let sx = x0; sx < x1; sx++) {
          const at = (sy * width + sx) * 4;
          const weight = premultiplied ? 1 : pixels[at + 3] / 255;
          r += pixels[at] * weight;
          g += pixels[at + 1] * weight;
          b += pixels[at + 2] * weight;
          a += pixels[at + 3];
        }
      }
      const scale = 1 / ((y1 - y0) * (x1 - x0) * 255);
      const to = (y * outWidth + x) * 4;
      out[to] = r * scale;
      out[to + 1] = g * scale;
      out[to + 2] = b * scale;
      out[to + 3] = a * scale;
    }
  }
  return out;
}

function colorGap(data: Float32Array | Uint8Array, at: number, color: number[], unit: number): number {
  return Math.max(Math.abs(data[at] / unit - color[0]), Math.abs(data[at + 1] / unit - color[1]),
    Math.abs(data[at + 2] / unit - color[2]));
}

/** 四角里至少两角同色时返回这个颜色（0–1），都不同色返回 null。 */
function cornerColor(data: Float32Array | Uint8Array, width: number, height: number, unit: number): number[] | null {
  const corners: number[] = [0, (width - 1) * 4, (height - 1) * width * 4, (height * width - 1) * 4];
  let best: number[] | null = null;
  let bestCount = 1;
  for (const at of corners) {
    const color: number[] = [data[at] / unit, data[at + 1] / unit, data[at + 2] / unit];
    const count = corners.filter((other: number): boolean => colorGap(data, other, color, unit) < 0.12).length;
    if (count > bestCount) {
      best = color;
      bestCount = count;
    }
  }
  return best;
}

/**
 * 看一张轨道图该怎么铺。pixels 是 RGBA 四字节、一行接一行没有补齐；premultiplied 表示颜色已乘过透明度。
 * 左右两列接得上、或中间断成一粒一粒的是循环图案；两端收窄或左右接不上的是一整条。
 */
export function analyseTrackImage(pixels: Uint8Array, width: number, height: number,
  premultiplied: boolean = false): TrackImageVerdict {
  const verdict = new TrackImageVerdict();
  if (width < 1 || height < 1 || pixels.length < width * height * 4) return verdict;
  const aspect = width / height;
  const w = Math.max(ANALYSIS_MIN_WIDTH, Math.min(ANALYSIS_MAX_WIDTH, Math.round(ANALYSIS_HEIGHT * aspect)));
  const h = ANALYSIS_HEIGHT;
  const data = shrink(pixels, width, height, w, h, premultiplied);

  let lowest = 1;
  for (let i = 3; i < data.length; i += 4) lowest = Math.min(lowest, data[i]);
  verdict.opaque = lowest > 0.98;
  if (verdict.opaque) {
    // 纯色底当成透明来看，两端的形状才认得出来。
    const background = cornerColor(data, w, h, 1);
    if (background) {
      verdict.plainBackground = true;
      for (let at = 0; at < data.length; at += 4) {
        if (colorGap(data, at, background, 1) < 0.1) data.fill(0, at, at + 4);
      }
    }
  }

  const cover: number[] = [];
  for (let x = 0; x < w; x++) {
    let sum = 0;
    for (let y = 0; y < h; y++) sum += data[(y * w + x) * 4 + 3];
    cover.push(sum / h);
  }
  const columnGap = (a: number, b: number): number => {
    let sum = 0;
    for (let y = 0; y < h; y++) {
      for (let k = 0; k < 4; k++) sum += Math.abs(data[(y * w + a) * 4 + k] - data[(y * w + b) * 4 + k]);
    }
    return sum / h / 4;
  };
  const neighbours: number[] = [];
  for (let x = 0; x < w - 1; x++) neighbours.push(columnGap(x, x + 1));
  const seam = columnGap(0, w - 1);
  const middle = cover.slice(Math.floor(w * 0.2), Math.ceil(w * 0.8));
  const full = Math.max(0.01, median(middle));
  const solid = middle.reduce((a: number, b: number): number => Math.min(a, b), 1) > 0.55 * full;
  const edge = Math.max(1, Math.floor(w / 60));
  const thinnest = Math.min(average(cover, 0, edge), average(cover, w - edge, w)) / full;
  verdict.stretch = aspect >= STRETCH_MIN_ASPECT &&
    ((solid && thinnest < 0.7) || seam > Math.max(0.09, median(neighbours) * 5));

  // 两端：取中间那段的典型一列，从中间往外走，直到和它差得多为止。
  const lo = Math.floor(w * 0.4);
  const hi = Math.ceil(w * 0.6);
  const typical = new Float32Array(h * 4);
  for (let i = 0; i < typical.length; i++) {
    const samples: number[] = [];
    for (let x = lo; x < hi; x++) samples.push(data[(Math.floor(i / 4) * w + x) * 4 + i % 4]);
    typical[i] = median(samples);
  }
  const raw: number[] = [];
  for (let x = 0; x < w; x++) {
    let sum = 0;
    for (let i = 0; i < typical.length; i++) {
      sum += Math.abs(data[(Math.floor(i / 4) * w + x) * 4 + i % 4] - typical[i]);
    }
    raw.push(sum / h / 4);
  }
  const reach = Math.max(1, Math.floor(w / 50));
  const smooth = raw.map((_: number, x: number): number =>
    average(raw, Math.max(0, x - reach), Math.min(w, x + reach + 1)));
  const inner = smooth.slice(lo, hi).sort((a: number, b: number): number => a - b);
  const limit = Math.max(0.035, inner[Math.floor(inner.length * 0.9)] * 1.35);
  let from = lo;
  let to = hi - 1;
  while (from > 0 && smooth[from - 1] < limit) from--;
  while (to < w - 1 && smooth[to + 1] < limit) to++;
  verdict.left = from > 0 ? from / w + END_MARGIN : 0;
  verdict.right = to < w - 1 ? (w - 1 - to) / w + END_MARGIN : 0;
  return verdict;
}

/** 两头都收口的整条图：第一次传这样的图默认用单轨道。花边（重复）和只有一头的半截图不是。 */
export function isWholeTrackImage(verdict: TrackImageVerdict): boolean {
  return verdict.stretch && verdict.left > 0 && verdict.right > 0;
}

/**
 * 单轨道两层共用的左右两端 [左, 右]：两层各自找到的取宽的那个，端头才不会有一层被拉变形。
 * aspect 是叠放后的宽高比（按上层），下层会按上层的大小对齐。
 */
export function sharedTrackEnds(verdicts: TrackImageVerdict[], aspect: number): number[] {
  const longest = SHARED_END_MAX_HEIGHTS / Math.max(0.01, aspect);
  const usable = (share: number): number => share > longest ? 0 : share;
  let left = 0;
  let right = 0;
  for (const verdict of verdicts) {
    left = Math.max(left, usable(verdict.left));
    right = Math.max(right, usable(verdict.right));
  }
  return [left, right];
}

/**
 * 去掉从四边连进来的纯色底，直接改 pixels（RGBA 四字节、颜色没有乘过透明度）。
 * 交界处按混了多少底色还原颜色和透明度，不留一圈黑边或白边。四角不是同一种底色时返回 false，什么都不改。
 */
export function clearPlainBackground(pixels: Uint8Array, width: number, height: number): boolean {
  if (width < 1 || height < 1 || pixels.length < width * height * 4) return false;
  const background = cornerColor(pixels, width, height, 255);
  if (!background) return false;
  const total = width * height;
  const seen = new Uint8Array(total);
  // 每个像素最多进一次队，直接按总数开。
  const queue = new Int32Array(total);
  let tail = 0;
  const put = (index: number, limit: number): void => {
    if (seen[index] || colorGap(pixels, index * 4, background, 255) >= limit) return;
    seen[index] = 1;
    queue[tail++] = index;
  };
  for (let x = 0; x < width; x++) {
    put(x, 0.12);
    put(total - width + x, 0.12);
  }
  for (let y = 0; y < height; y++) {
    put(y * width, 0.12);
    put(y * width + width - 1, 0.12);
  }
  for (let head = 0; head < tail; head++) {
    const index = queue[head];
    if (colorGap(pixels, index * 4, background, 255) >= 0.16) continue;
    const x = index % width;
    if (x > 0) put(index - 1, 0.3);
    if (x < width - 1) put(index + 1, 0.3);
    if (index >= width) put(index - width, 0.3);
    if (index < total - width) put(index + width, 0.3);
  }
  for (let i = 0; i < tail; i++) {
    const at = queue[i] * 4;
    const alpha = Math.max(0, Math.min(1, (colorGap(pixels, at, background, 255) - 0.06) / 0.24));
    for (let k = 0; k < 3; k++) {
      const value = alpha > 0 ? (pixels[at + k] - (1 - alpha) * background[k] * 255) / alpha : 0;
      pixels[at + k] = Math.max(0, Math.min(255, Math.round(value)));
    }
    pixels[at + 3] = Math.round(alpha * 255);
  }
  return tail > 0;
}

/**
 * 整条拉长时怎么切：lane 是轨道长，natural 是图按轨道高度缩放后的宽。先排中段、再排两端（两端画在上面），
 * 中段往右多画半个单位压在下一块底下，避免取整后露缝。两端加起来比轨道还长时一起缩短。
 */
export function trackStretchPieces(lane: number, natural: number, left: number, right: number,
  round: boolean): TrackStretchPiece[] {
  const pieces: TrackStretchPiece[] = [];
  if (!(lane > 0) || !(natural > 0)) return pieces;
  const add = (x: number, width: number, imageX: number, imageWidth: number): void => {
    const piece = new TrackStretchPiece();
    piece.x = x;
    piece.width = width;
    piece.imageX = imageX;
    piece.imageWidth = imageWidth;
    pieces.push(piece);
  };
  const ends = (left + right) * natural;
  const fit = ends > lane ? lane / ends : 1;
  const startWidth = left * natural * fit;
  const endWidth = right * natural * fit;
  const middle = lane - startWidth - endWidth;
  const share = 1 - left - right;
  if (middle > 0.01 && share > 0) {
    const count = round ? Math.max(1, Math.min(MAX_MIDDLE_PIECES, Math.round(middle / (share * natural)))) : 1;
    const each = middle / count;
    const imageWidth = each / share;
    for (let i = 0; i < count; i++) {
      const x = startWidth + each * i;
      const covered = i < count - 1 || endWidth > 0;
      add(x, covered ? each + 0.5 : each, x - left * imageWidth, imageWidth);
    }
  }
  if (startWidth > 0) add(0, startWidth, 0, natural * fit);
  if (endWidth > 0) add(lane - endWidth, endWidth, lane - natural * fit, natural * fit);
  return pieces;
}
