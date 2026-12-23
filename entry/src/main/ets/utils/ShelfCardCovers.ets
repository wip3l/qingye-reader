import { Context } from '@kit.AbilityKit';
import { effectKit } from '@kit.ArkGraphics2D';
import fs from '@ohos.file.fs';
import image from '@ohos.multimedia.image';
import { ShelfParchment, ShelfRgb } from './ShelfParchment';

/** 书架卡片用的一张小封面：文件路径和封面主色（#RRGGBB，取不到为空）。 */
export class ShelfCardCover {
  path: string = '';
  tone: string = '';
}

/**
 * “书架”桌面卡片的封面小图。卡片一次刷新最多收 20 张图、合计 10 MB，封面原图常有几百 KB 到几 MB，十几本原样交过去会超；
 * 这里缩到够桌面显示的大小存进缓存目录，顺便取一次主色给书脊上的书名配字色。文件名带原图路径、大小与修改时间，
 * 换了封面就是另一张；主应用和卡片进程共用这些文件。
 */
export class ShelfCardCovers {
  private static readonly DIR: string = 'shelf_card_covers';
  /** 最长边。封面朝外时约 111vp 高，3.3 倍密度屏上 370px。 */
  private static readonly EDGE: number = 400;
  /** 解不了的格式（SVG 等）原样交出去时允许的大小。 */
  private static readonly RAW_LIMIT: number = 400 * 1024;
  private static readonly KEEP_FILES: number = 160;

  /** 失败时 path 为空，这本书按纯色画。 */
  static async prepare(context: Context, source: string): Promise<ShelfCardCover> {
    const cover = new ShelfCardCover();
    let size = 0;
    try {
      const stat = await fs.stat(source);
      size = stat.size;
      const key = `${source}|${stat.size}:${stat.mtime}|${ShelfCardCovers.EDGE}`;
      const base = `${context.cacheDir}/${ShelfCardCovers.DIR}/` +
        ShelfParchment.hash(key).toString(16).padStart(8, '0') + ShelfParchment.hash(`#${key}`).toString(16).padStart(8, '0');
      const tonePath = `${base}.tone`;
      // 主色文件最后写，它在就说明小图已经写完。
      if (await fs.access(tonePath) && await fs.access(`${base}.img`)) {
        cover.path = `${base}.img`;
        cover.tone = (await fs.readText(tonePath)).trim();
        return cover;
      }
      cover.tone = await ShelfCardCovers.build(source, base);
      cover.path = `${base}.img`;
      return cover;
    } catch (e) {
      console.warn('生成书架卡片封面小图失败:', e);
    }
    if (size > 0 && size <= ShelfCardCovers.RAW_LIMIT) cover.path = source;
    return cover;
  }

  /** 写好小图和主色，返回主色。 */
  private static async build(source: string, base: string): Promise<string> {
    const file = await fs.open(source, fs.OpenMode.READ_ONLY);
    let imageSource: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    try {
      imageSource = image.createImageSource(file.fd);
      const info = await imageSource.getImageInfo();
      const scale = Math.min(1, ShelfCardCovers.EDGE / Math.max(info.size.width, info.size.height, 1));
      pixelMap = await imageSource.createPixelMap({
        desiredSize: {
          width: Math.max(1, Math.round(info.size.width * scale)),
          height: Math.max(1, Math.round(info.size.height * scale))
        }
      });
      const tone = await ShelfCardCovers.measureTone(pixelMap);
      const jpeg = info.mimeType === 'image/jpeg';
      await ShelfCardCovers.write(`${base}.img`, async (fd: number, pixels: image.PixelMap): Promise<void> => {
        const packer = image.createImagePacker();
        try {
          await packer.packToFile(pixels, fd, { format: jpeg ? 'image/jpeg' : 'image/png', quality: jpeg ? 88 : 100 });
        } finally {
          await packer.release();
        }
      }, pixelMap);
      await ShelfCardCovers.write(`${base}.tone`, async (fd: number): Promise<void> => {
        await fs.write(fd, tone);
      }, pixelMap);
      return tone;
    } finally {
      if (pixelMap) await pixelMap.release();
      if (imageSource) await imageSource.release();
      await fs.close(file);
    }
  }

  /** 先写临时文件再改名：主应用和卡片进程可能同时在做同一张。 */
  private static async write(target: string, fill: (fd: number, pixels: image.PixelMap) => Promise<void>,
    pixels: image.PixelMap): Promise<void> {
    const dir = target.substring(0, target.lastIndexOf('/'));
    if (!await fs.access(dir)) {
      try {
        await fs.mkdir(dir);
      } catch (e) {
        if (!await fs.access(dir)) throw new Error(`建立封面小图目录失败: ${String(e)}`);
      }
    }
    const temp = `${target}.${Date.now()}${Math.floor(Math.random() * 10000)}.tmp`;
    const file = await fs.open(temp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      await fill(file.fd, pixels);
    } finally {
      await fs.close(file);
    }
    await fs.rename(temp, target);
  }

  private static async measureTone(pixelMap: image.PixelMap): Promise<string> {
    try {
      const picker = await effectKit.createColorPicker(pixelMap);
      const colors: ShelfRgb[] = [];
      for (const color of picker.getTopProportionColors(6)) {
        if (color && color.alpha > 32) colors.push([color.red, color.green, color.blue]);
      }
      const best = ShelfParchment.pickTone(colors);
      return best ? ShelfParchment.toHex(best) : '';
    } catch (e) {
      console.warn('取书架卡片封面主色失败:', e);
      return '';
    }
  }

  /** 换过很多封面后清掉用不着的小图；keep 是这次刚用到的。 */
  static async trim(context: Context, keep: string[]): Promise<void> {
    const dir = `${context.cacheDir}/${ShelfCardCovers.DIR}`;
    try {
      if (!await fs.access(dir)) return;
      const names = await fs.listFile(dir);
      if (names.length <= ShelfCardCovers.KEEP_FILES) return;
      for (const name of names) {
        const stem = name.substring(0, name.indexOf('.'));
        if (!keep.some((path: string): boolean => path.indexOf(stem) >= 0)) await fs.unlink(`${dir}/${name}`);
      }
    } catch (e) {
      console.warn('清理书架卡片封面小图失败:', e);
    }
  }
}
