import { Context } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import image from '@ohos.multimedia.image';
import { fileUri } from '../platform/FileUri';

class ShelfCoverThumbEntry {
  /** 缩略图的 file:// 地址；不需要缩、还没生成或生成失败时为空，照原图显示。 */
  thumb: string = '';
  pending: boolean = false;
  /** 缩略图在后台解好的位图，书架上用这张图的书共用；没解好或被淘汰时为 null。 */
  bitmap: image.PixelMap | null = null;
  bitmapPending: boolean = false;
}

/**
 * 书架上主题封面的缩略图。
 *
 * 主题包的封面常是 1024x1536 级别的 PNG，书架上一本书只有三百来像素宽。书架封面为了关书落地、分组开合不闪空书
 * 是同步解码的，一张原图在主线程上要解 20ms 上下、占 6MB；陪伴书架往下滑新露出一行三本书，每本还要连轮播的下一张
 * 一起解，一帧就是四五十毫秒。这里在后台把这类大图缩成最长边 MAX_EDGE 的小图存进缓存目录，书架改显示小图。
 *
 * 只用在书架格子里的封面（coverView）：开书翻开的封面、阅读页扉页仍用原图。动图、带取景区域的图、资源引用、
 * 网络地址和本来就不大的图原样返回。生成好之前先显示原图；生成后递增 AppStorage `shelfCoverThumbRevision`，
 * 书架读它重新取地址。缩略图文件名带原图路径、大小与修改时间，主题包换了图就是另一张。
 */
export class ShelfCoverThumbs {
  static readonly KEY_REVISION: string = 'shelfCoverThumbRevision';
  private static readonly DIR: string = 'shelf_cover_thumbs';
  /** 最长边。够三列书架、陪伴书架继续阅读大卡在 3 倍密度屏上的显示尺寸。 */
  private static readonly MAX_EDGE: number = 720;
  /** 原图最长边不超过 MAX_EDGE 的这个倍数就不缩，省得缩出一张差不多大的图。 */
  private static readonly SKIP_RATIO: number = 1.25;

  /** 同时留着的缩略图位图上限：一张 480x720 约 1.4MB，主题封面一般不到十张。 */
  private static readonly MAX_BITMAPS: number = 24;

  private static entries: Map<string, ShelfCoverThumbEntry> = new Map();
  /** 有位图的条目，按最近使用排序（最久没用的在前）。 */
  private static bitmapOrder: Map<string, ShelfCoverThumbEntry> = new Map();
  private static revisionTimer: number = -1;

  /**
   * 书架封面 Image 用的地址。每张原图在进程里只同步查一次磁盘（stat + 看缩略图在不在），之后走内存表。
   */
  static display(context: Context, src: string): string {
    const known = ShelfCoverThumbs.entries.get(src);
    if (known) return known.thumb || src;
    const entry = new ShelfCoverThumbEntry();
    ShelfCoverThumbs.entries.set(src, entry);
    const path = ShelfCoverThumbs.localPath(src);
    if (!path) return src;
    let stat: fs.Stat;
    try {
      stat = fs.statSync(path);
    } catch (_) {
      return src;
    }
    const kind = ShelfCoverThumbs.sourceKind(path);
    if (!kind) return src;
    const base = `${context.cacheDir}/${ShelfCoverThumbs.DIR}/` +
      ShelfCoverThumbs.hashName(`${path}|${stat.size}:${stat.mtime}|${ShelfCoverThumbs.MAX_EDGE}`);
    for (const ext of ['.jpg', '.png']) {
      if (ShelfCoverThumbs.exists(base + ext)) {
        entry.thumb = fileUri.getUriFromPath(base + ext);
        return entry.thumb;
      }
    }
    entry.pending = true;
    ShelfCoverThumbs.build(path, base, kind).then((thumb: string): void => {
      entry.thumb = thumb;
      if (thumb) ShelfCoverThumbs.bumpRevision();
    }).catch((error: Error): void => {
      console.warn('生成书架封面缩略图失败:', error.message);
    }).finally((): void => {
      entry.pending = false;
    });
    return src;
  }

  /**
   * 书架封面 Image 的内容：缩略图解好了用共用位图，否则同 display。
   *
   * 书多时同一张主题封面挂在很多本书上，用文件地址时每个 Image 节点各在主线程同步解一遍：滑动起步、点书时书架重建、
   * 轮播自动换下一张（静止时也在换）都会卡一下。位图在后台解一次，所有书共用，主线程不再解码。
   */
  static content(context: Context, src: string): image.PixelMap | string {
    const shown = ShelfCoverThumbs.display(context, src);
    const entry = ShelfCoverThumbs.entries.get(src);
    if (!entry || !entry.thumb) return shown;
    if (entry.bitmap) {
      ShelfCoverThumbs.bitmapOrder.delete(src);
      ShelfCoverThumbs.bitmapOrder.set(src, entry);
      return entry.bitmap;
    }
    if (!entry.bitmapPending) ShelfCoverThumbs.decodeBitmap(src, entry);
    return shown;
  }

  /** 显示缩略图出错（比如缓存目录被系统清掉）时调用：这张原图本进程内改回显示原图。 */
  static failed(displayed: image.PixelMap | ResourceStr): void {
    if (!displayed) return;
    for (const item of ShelfCoverThumbs.entries.entries()) {
      const entry = item[1];
      if ((typeof displayed === 'string' && entry.thumb === displayed) || entry.bitmap === displayed) {
        entry.thumb = '';
        entry.bitmap = null;
        ShelfCoverThumbs.bitmapOrder.delete(item[0]);
        ShelfCoverThumbs.bumpRevision();
      }
    }
  }

  private static decodeBitmap(src: string, entry: ShelfCoverThumbEntry): void {
    entry.bitmapPending = true;
    const thumb = entry.thumb;
    ShelfCoverThumbs.decodeFile(thumb).then((bitmap: image.PixelMap): void => {
      if (entry.thumb !== thumb) return;
      entry.bitmap = bitmap;
      ShelfCoverThumbs.bitmapOrder.set(src, entry);
      // 淘汰时不 release：界面上可能还有封面正拿着它画，交给垃圾回收。
      while (ShelfCoverThumbs.bitmapOrder.size > ShelfCoverThumbs.MAX_BITMAPS) {
        const oldest = ShelfCoverThumbs.bitmapOrder.keys().next().value as string | undefined;
        if (oldest === undefined) break;
        const dropped = ShelfCoverThumbs.bitmapOrder.get(oldest);
        if (dropped) dropped.bitmap = null;
        ShelfCoverThumbs.bitmapOrder.delete(oldest);
      }
      ShelfCoverThumbs.bumpRevision();
    }).catch((error: Error): void => {
      console.warn('解码书架封面缩略图失败:', error.message);
    }).finally((): void => {
      entry.bitmapPending = false;
    });
  }

  private static async decodeFile(uri: string): Promise<image.PixelMap> {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
    let source: image.ImageSource | null = null;
    try {
      source = image.createImageSource(file.fd);
      return await source.createPixelMap();
    } finally {
      if (source) await source.release();
      await fs.close(file);
    }
  }

  /**
   * 生成缩略图，返回 file:// 地址；原图不大时返回空串。没有透明通道的输出 JPEG（解码最快），可能带透明的输出 PNG。
   */
  private static async build(path: string, base: string, kind: string): Promise<string> {
    const source = image.createImageSource(path);
    let pixelMap: image.PixelMap | null = null;
    try {
      const info = await source.getImageInfo();
      const longest = Math.max(info.size.width, info.size.height, 1);
      if (longest <= ShelfCoverThumbs.MAX_EDGE * ShelfCoverThumbs.SKIP_RATIO) return '';
      const scale = ShelfCoverThumbs.MAX_EDGE / longest;
      pixelMap = await source.createPixelMap({
        desiredSize: {
          width: Math.max(1, Math.round(info.size.width * scale)),
          height: Math.max(1, Math.round(info.size.height * scale))
        }
      });
      const opaque = kind === 'opaque';
      const target = base + (opaque ? '.jpg' : '.png');
      const dir = target.substring(0, target.lastIndexOf('/'));
      if (!ShelfCoverThumbs.exists(dir)) fs.mkdirSync(dir, true);
      const temp = `${target}.tmp`;
      const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      const packer = image.createImagePacker();
      try {
        await packer.packToFile(pixelMap, file.fd,
          { format: opaque ? 'image/jpeg' : 'image/png', quality: opaque ? 92 : 100 });
      } finally {
        fs.closeSync(file);
        await packer.release();
      }
      fs.renameSync(temp, target);
      return fileUri.getUriFromPath(target);
    } finally {
      if (pixelMap) await pixelMap.release();
      await source.release();
    }
  }

  /**
   * 只看文件头决定要不要缩、输出什么格式：'opaque' = JPEG 或不带透明的 PNG（灰度/真彩色），'alpha' = 其余 PNG、
   * 静态 WebP；GIF、动态 WebP 和认不出的格式返回空串不处理（动图交给 AnimatedImagePolicy）。
   */
  private static sourceKind(path: string): string {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const buffer = new ArrayBuffer(32);
      const read = fs.readSync(file.fd, buffer, { offset: 0, length: 32 });
      const head = new Uint8Array(buffer, 0, read);
      if (head.length >= 3 && head[0] === 0xFF && head[1] === 0xD8 && head[2] === 0xFF) return 'opaque';
      if (head.length >= 26 && head[0] === 0x89 && head[1] === 0x50 && head[2] === 0x4E && head[3] === 0x47) {
        // IHDR 颜色类型：0 灰度、2 真彩色不带透明通道（tRNS 透明色极少见，忽略）。
        const colorType = head[25];
        return colorType === 0 || colorType === 2 ? 'opaque' : 'alpha';
      }
      const webp = head.length >= 21 && head[0] === 0x52 && head[1] === 0x49 && head[2] === 0x46 && head[3] === 0x46 &&
        head[8] === 0x57 && head[9] === 0x45 && head[10] === 0x42 && head[11] === 0x50;
      if (webp) {
        const vp8x = head[12] === 0x56 && head[13] === 0x50 && head[14] === 0x38 && head[15] === 0x58;
        return vp8x && (head[20] & 0x02) !== 0 ? '' : 'alpha';
      }
      return '';
    } catch (_) {
      return '';
    } finally {
      if (file) {
        try {
          fs.closeSync(file);
        } catch (_) {
        }
      }
    }
  }

  private static localPath(src: string): string {
    if (!src) return '';
    if (src.startsWith('/')) return src;
    if (!src.startsWith('file://')) return '';
    try {
      return new fileUri.FileUri(src).path;
    } catch (_) {
      return '';
    }
  }

  private static hashName(text: string): string {
    let h1 = 0x811c9dc5;
    let h2 = 0x01000193;
    for (let i = 0; i < text.length; i++) {
      const c = text.charCodeAt(i);
      h1 = Math.imul(h1 ^ c, 16777619) >>> 0;
      h2 = Math.imul(h2 + c, 2246822519) >>> 0;
    }
    return `${h1.toString(16).padStart(8, '0')}${h2.toString(16).padStart(8, '0')}`;
  }

  private static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (_) {
      return false;
    }
  }

  /** 一屏封面陆续生成缩略图时合并成一次刷新。 */
  private static bumpRevision(): void {
    if (ShelfCoverThumbs.revisionTimer !== -1) return;
    ShelfCoverThumbs.revisionTimer = setTimeout(() => {
      ShelfCoverThumbs.revisionTimer = -1;
      AppStorage.setOrCreate<number>(ShelfCoverThumbs.KEY_REVISION,
        (AppStorage.get<number>(ShelfCoverThumbs.KEY_REVISION) || 0) + 1);
    }, 300);
  }
}
