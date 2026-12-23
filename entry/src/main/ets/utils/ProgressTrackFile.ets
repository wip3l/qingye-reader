import fs from '@ohos.file.fs';
import { image } from '@kit.ImageKit';
import { Context } from '@kit.AbilityKit';
import { ImageFileSize } from './ImageFileSize';
import { ShelfOrnamentImage } from './ShelfOrnamentImage';
import {
  analyseTrackImage,
  clearPlainBackground,
  sharedTrackEnds,
  TrackImageVerdict
} from '../theme/share/ProgressTrackImage';
import { normalizeTrackStretch, ThemePackageTrackStretch } from '../theme/share/ThemePackageFormat';

/** 判断铺法时解码的最长边，再大结论也一样。 */
const ANALYSIS_SIDE: number = 960;
/** 去底色后存下来的图：轨道最高 24vp，这个高度在高分屏上也够清楚。 */
const CLEARED_HEIGHT: number = 200;
const CLEARED_MAX_WIDTH: number = 2400;
const CACHE_LIMIT: number = 32;

class TrackPixels {
  bytes: Uint8Array = new Uint8Array(0);
  width: number = 0;
  height: number = 0;
  premultiplied: boolean = true;
}

/** 进度条轨道图的文件读写：判断铺法、去掉纯色底。计算在 theme/share/ProgressTrackImage。 */
export class ProgressTrackFile {
  private static readonly verdicts: Map<string, TrackImageVerdict> = new Map<string, TrackImageVerdict>();

  /** 这张图该重复还是整条拉长、两端在哪、有没有底色；读不出来时抛错。同一个文件只看一次。 */
  static async analyse(uri: string): Promise<TrackImageVerdict> {
    const cached = ProgressTrackFile.verdicts.get(uri);
    if (cached) return cached;
    const pixels = await ProgressTrackFile.read(uri, ANALYSIS_SIDE);
    const verdict = analyseTrackImage(pixels.bytes, pixels.width, pixels.height, pixels.premultiplied);
    if (ProgressTrackFile.verdicts.size >= CACHE_LIMIT) ProgressTrackFile.verdicts.clear();
    ProgressTrackFile.verdicts.set(uri, verdict);
    return verdict;
  }

  /** 单轨道两层共用的两端：两张都看，没有的那层给空串。读不出来时抛错。 */
  static async sharedEnds(upper: string, lower: string): Promise<ThemePackageTrackStretch> {
    const verdicts: TrackImageVerdict[] = [];
    for (const uri of [upper, lower]) {
      if (uri) verdicts.push(await ProgressTrackFile.analyse(uri));
    }
    const ends = sharedTrackEnds(verdicts, ImageFileSize.aspect(upper || lower));
    const result = new ThemePackageTrackStretch();
    result.left = ends[0];
    result.right = ends[1];
    return normalizeTrackStretch(result) || result;
  }

  /** 去掉四角连进来的纯色底，存成缓存目录里的 PNG 并返回路径；四角不是同一种颜色时返回空串。 */
  static async clearBackground(context: Context, uri: string): Promise<string> {
    const aspect = Math.max(0.01, ImageFileSize.aspect(uri));
    const side = aspect >= 1 ? Math.min(CLEARED_MAX_WIDTH, Math.round(CLEARED_HEIGHT * aspect)) : CLEARED_HEIGHT;
    const pixels = await ProgressTrackFile.read(uri, side);
    const bytes = pixels.bytes;
    if (!clearPlainBackground(bytes, pixels.width, pixels.height)) return '';
    for (let at = 0; at < bytes.length; at += 4) {
      const alpha = bytes[at + 3];
      if (alpha === 255) continue;
      for (let k = 0; k < 3; k++) bytes[at + k] = Math.round(bytes[at + k] * alpha / 255);
    }
    const map = await image.createPixelMap(bytes.buffer as ArrayBuffer, {
      size: { width: pixels.width, height: pixels.height },
      srcPixelFormat: image.PixelMapFormat.RGBA_8888,
      pixelFormat: image.PixelMapFormat.RGBA_8888,
      alphaType: image.AlphaType.PREMUL,
      editable: false
    });
    const packer = image.createImagePacker();
    let data: ArrayBuffer;
    try {
      data = await packer.packToData(map, { format: 'image/png', quality: 100 });
    } finally {
      packer.release();
      ShelfOrnamentImage.release(map);
    }
    const path = `${context.cacheDir}/progress_track_${Date.now()}.png`;
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, data);
    } finally {
      fs.closeSync(file);
    }
    return path;
  }

  /** 解码成一行接一行、没有补齐的 RGBA。 */
  private static async read(uri: string, maxSide: number): Promise<TrackPixels> {
    const map = await ShelfOrnamentImage.decodeUri(uri, maxSide);
    try {
      const info = await map.getImageInfo();
      const result = new TrackPixels();
      result.width = info.size.width;
      result.height = info.size.height;
      result.premultiplied = info.alphaType !== image.AlphaType.UNPREMUL;
      const row = result.width * 4;
      const stride = map.getBytesNumberPerRow();
      if (row <= 0 || result.height <= 0 || stride < row) throw new Error('图片读不出像素');
      const buffer = new ArrayBuffer(map.getPixelBytesNumber());
      await map.readPixelsToBuffer(buffer);
      const bytes = new Uint8Array(buffer);
      if (stride === row) {
        result.bytes = bytes;
        return result;
      }
      result.bytes = new Uint8Array(row * result.height);
      for (let y = 0; y < result.height; y++) {
        result.bytes.set(bytes.subarray(y * stride, y * stride + row), y * row);
      }
      return result;
    } finally {
      ShelfOrnamentImage.release(map);
    }
  }
}
