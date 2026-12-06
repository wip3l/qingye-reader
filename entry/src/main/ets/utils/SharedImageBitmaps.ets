import fs from '@ohos.file.fs';
import image from '@ohos.multimedia.image';
import { AnimatedImagePolicy } from './AnimatedImagePolicy';

class SharedImageBitmap {
  bitmap: image.PixelMap;
  width: number;
  height: number;
  /** 图带透明通道（多半是透明底的 PNG）。 */
  alpha: boolean;

  constructor(bitmap: image.PixelMap, width: number, height: number, alpha: boolean) {
    this.bitmap = bitmap;
    this.width = width;
    this.height = height;
    this.alpha = alpha;
  }
}

/**
 * 在后台解码、多处共用的大图位图：阅读背景、开书翻开的封面。
 *
 * 这几张图都是一张 1–2MB 的 PNG，用文件地址加 syncLoad 显示时每个 Image 节点各在主线程解一遍，每次 15–20ms。
 * 阅读页里背景同时挂着好几份（正文底、仿真纸面、翻入页），开书时还要再解一遍封面，全落在开书那几帧里。
 * 这里第一次被问到时用异步接口在后台线程解码，解好后递增 AppStorage `sharedImageBitmapRevision`，读它的组件
 * 改用位图，之后所有节点共用这一份，主线程不再解码。没解好之前调用方照旧用文件地址同步解码，不会闪空。
 *
 * 只处理本机文件地址；资源引用、网络地址和动图（位图只有第一帧，会停住）原样不管。淘汰时不 release：
 * 界面上可能还有 Image 正拿着它画，交给垃圾回收。
 */
export class SharedImageBitmaps {
  static readonly KEY_REVISION: string = 'sharedImageBitmapRevision';
  /** 日夜两张背景加正在开的封面，再留一张余量。 */
  private static readonly MAX_ENTRIES: number = 4;

  private static ready: Map<string, SharedImageBitmap> = new Map();
  private static pending: Set<string> = new Set();
  /** 不处理或解码失败的地址，本进程内不再尝试。 */
  private static skipped: Set<string> = new Set();

  /** 已解好的位图；没有时顺手开始后台解码，返回 null，调用方先用原地址。 */
  static bitmap(src: ResourceStr): image.PixelMap | null {
    const entry = SharedImageBitmaps.entry(src);
    return entry ? entry.bitmap : null;
  }

  /** 已解好的位图宽高比；没有时为 0。 */
  static aspect(src: ResourceStr): number {
    const entry = SharedImageBitmaps.entry(src);
    return entry && entry.height > 0 ? entry.width / entry.height : 0;
  }

  /** 已解好、确定不带透明通道的图；没解好或不处理的地址（网络图、动图）是 false，调用方按“可能透明”对待。 */
  static knownOpaque(src: ResourceStr): boolean {
    const entry = SharedImageBitmaps.entry(src);
    return !!entry && !entry.alpha;
  }

  /** 提前开始后台解码，比如点书的那一刻。 */
  static warm(src: ResourceStr): void {
    if (typeof src !== 'string' || !src) return;
    if (SharedImageBitmaps.ready.has(src) || SharedImageBitmaps.pending.has(src) ||
      SharedImageBitmaps.skipped.has(src)) {
      return;
    }
    if (!SharedImageBitmaps.isLocalFile(src) || AnimatedImagePolicy.mayBeAnimatedFile(src)) {
      SharedImageBitmaps.skipped.add(src);
      return;
    }
    SharedImageBitmaps.pending.add(src);
    SharedImageBitmaps.decode(src).then((entry: SharedImageBitmap): void => {
      SharedImageBitmaps.remember(src, entry);
      SharedImageBitmaps.bumpRevision();
    }).catch((error: Error): void => {
      console.warn('[SharedImageBitmaps] decode failed:', error.message);
      SharedImageBitmaps.skipped.add(src);
    }).finally((): void => {
      SharedImageBitmaps.pending.delete(src);
    });
  }

  private static entry(src: ResourceStr): SharedImageBitmap | null {
    if (typeof src !== 'string' || !src) return null;
    const entry = SharedImageBitmaps.ready.get(src);
    if (entry) {
      // 最近用过的排到最后，淘汰从最久没用的开始。
      SharedImageBitmaps.ready.delete(src);
      SharedImageBitmaps.ready.set(src, entry);
      return entry;
    }
    SharedImageBitmaps.warm(src);
    return null;
  }

  private static async decode(src: string): Promise<SharedImageBitmap> {
    const file = await fs.open(src, fs.OpenMode.READ_ONLY);
    let source: image.ImageSource | null = null;
    try {
      source = image.createImageSource(file.fd);
      const bitmap = await source.createPixelMap();
      const info = await bitmap.getImageInfo();
      const alpha = info.alphaType === image.AlphaType.PREMUL || info.alphaType === image.AlphaType.UNPREMUL;
      return new SharedImageBitmap(bitmap, info.size.width, info.size.height, alpha);
    } finally {
      if (source) await source.release();
      await fs.close(file);
    }
  }

  private static remember(src: string, entry: SharedImageBitmap): void {
    SharedImageBitmaps.ready.set(src, entry);
    while (SharedImageBitmaps.ready.size > SharedImageBitmaps.MAX_ENTRIES) {
      const oldest = SharedImageBitmaps.ready.keys().next().value as string | undefined;
      if (oldest === undefined) break;
      SharedImageBitmaps.ready.delete(oldest);
    }
  }

  private static isLocalFile(src: string): boolean {
    return src.startsWith('/') || src.startsWith('file://');
  }

  /** 解好一张就刷新：开书时要赶在首次布局前换上位图，不能再等。 */
  private static bumpRevision(): void {
    AppStorage.setOrCreate<number>(SharedImageBitmaps.KEY_REVISION,
      (AppStorage.get<number>(SharedImageBitmaps.KEY_REVISION) || 0) + 1);
  }
}
