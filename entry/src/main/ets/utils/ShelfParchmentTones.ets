import { effectKit } from '@kit.ArkGraphics2D';
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { fileUri } from '../platform/FileUri';
import { BookCoverCache } from './BookCoverCache';
import { ShelfParchment, ShelfRgb } from './ShelfParchment';

/**
 * 书柜羊皮纸“跟随封面”的纸色来源：每张封面取一次主色（#RRGGBB），记在内存里，并存成缓存目录下的一个小 JSON，
 * 下次启动直接用，不用再解一遍封面。一次只解一张封面、缩到 96px 再取色；还没缓存到本地的网络封面先不取，
 * 等它缓存好、书架重画时再来。主色定了之后通过 onChange 通知书架重画。
 */
export class ShelfParchmentTones {
  private static readonly FILE_NAME: string = 'shelf_parchment_tones.json';
  private static readonly MAX_ENTRIES: number = 2000;
  private static tones: Map<string, string> = new Map<string, string>();
  private static loaded: boolean = false;
  private static loading: Promise<void> | null = null;
  private static queue: string[] = [];
  private static queued: Set<string> = new Set<string>();
  private static working: boolean = false;
  private static saveTimer: number = -1;
  private static listeners: Array<() => void> = [];

  /** 已知的主色；没有返回空串。 */
  static tone(cover: string): string {
    return ShelfParchmentTones.tones.get(cover) ?? '';
  }

  static onChange(listener: () => void): void {
    if (ShelfParchmentTones.listeners.indexOf(listener) < 0) ShelfParchmentTones.listeners.push(listener);
  }

  static offChange(listener: () => void): void {
    ShelfParchmentTones.listeners = ShelfParchmentTones.listeners.filter((item: () => void): boolean => item !== listener);
  }

  /** 要这张封面的主色：已知就什么也不做；否则排队去取，取到后通知。 */
  static request(context: Context, cover: string): void {
    if (!cover || ShelfParchmentTones.tones.has(cover) || ShelfParchmentTones.queued.has(cover)) return;
    ShelfParchmentTones.queued.add(cover);
    ShelfParchmentTones.queue.push(cover);
    ShelfParchmentTones.pump(context);
  }

  private static async ensureLoaded(context: Context): Promise<void> {
    if (ShelfParchmentTones.loaded) return;
    if (!ShelfParchmentTones.loading) {
      ShelfParchmentTones.loading = (async (): Promise<void> => {
        try {
          const path = `${context.cacheDir}/${ShelfParchmentTones.FILE_NAME}`;
          if (await fileIo.access(path)) {
            const text = await fileIo.readText(path);
            const data = JSON.parse(text) as Record<string, string>;
            Object.keys(data).forEach((key: string): void => {
              const value = data[key];
              if (typeof value === 'string' && !ShelfParchmentTones.tones.has(key)) ShelfParchmentTones.tones.set(key, value);
            });
          }
        } catch (error) {
          console.warn('读取羊皮纸纸色缓存失败:', error);
        }
        ShelfParchmentTones.loaded = true;
      })();
    }
    await ShelfParchmentTones.loading;
  }

  private static async pump(context: Context): Promise<void> {
    if (ShelfParchmentTones.working) return;
    ShelfParchmentTones.working = true;
    let changed = false;
    try {
      await ShelfParchmentTones.ensureLoaded(context);
      // 缓存文件里就有的不用再解。
      if (ShelfParchmentTones.queue.some((cover: string): boolean => ShelfParchmentTones.tones.has(cover))) changed = true;
      while (ShelfParchmentTones.queue.length > 0) {
        const cover = ShelfParchmentTones.queue.shift() as string;
        if (ShelfParchmentTones.tones.has(cover)) {
          ShelfParchmentTones.queued.delete(cover);
          continue;
        }
        const tone = await ShelfParchmentTones.measure(context, cover);
        ShelfParchmentTones.queued.delete(cover);
        if (tone === null) continue;
        ShelfParchmentTones.tones.set(cover, tone);
        changed = true;
        // 每解出几张就让书架重画一次，不等整架。
        if (ShelfParchmentTones.queue.length % 6 === 0) {
          ShelfParchmentTones.notify();
          changed = false;
        }
      }
    } finally {
      ShelfParchmentTones.working = false;
    }
    if (changed) ShelfParchmentTones.notify();
    ShelfParchmentTones.scheduleSave(context);
  }

  private static notify(): void {
    ShelfParchmentTones.listeners.forEach((listener: () => void): void => {
      try {
        listener();
      } catch (error) {
        console.warn('羊皮纸纸色通知失败:', error);
      }
    });
  }

  /** 取一张封面的主色：成功返回 #RRGGBB；封面坏了返回空串（记下来不再试）；暂时取不到（网络封面没缓存）返回 null。 */
  private static async measure(context: Context, cover: string): Promise<string | null> {
    let source: image.ImageSource | null = null;
    let file: fileIo.File | null = null;
    let pixelMap: image.PixelMap | null = null;
    try {
      let resolved = cover;
      if (/^https?:\/\//i.test(cover)) {
        resolved = await BookCoverCache.resolveCachedCoverAsync(context, cover);
        if (!resolved || /^https?:\/\//i.test(resolved)) return null;
      }
      if (resolved.startsWith('data:')) {
        const comma = resolved.indexOf(',');
        if (comma < 0) return '';
        const helper = new util.Base64Helper();
        const bytes = helper.decodeSync(resolved.substring(comma + 1));
        source = image.createImageSource(bytes.buffer as ArrayBuffer);
      } else {
        const path = resolved.startsWith('file:') ? new fileUri.FileUri(resolved).path : resolved;
        if (!path.startsWith('/')) return null;
        file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
        source = image.createImageSource(file.fd);
      }
      const info = await source.getImageInfo();
      const scale = Math.min(1, 96 / Math.max(1, Math.max(info.size.width, info.size.height)));
      pixelMap = await source.createPixelMap({ desiredSize: {
        width: Math.max(1, Math.round(info.size.width * scale)), height: Math.max(1, Math.round(info.size.height * scale))
      } });
      const picker = await effectKit.createColorPicker(pixelMap);
      const colors: ShelfRgb[] = [];
      for (const color of picker.getTopProportionColors(6)) {
        if (color && color.alpha > 32) colors.push([color.red, color.green, color.blue]);
      }
      const best = ShelfParchment.pickTone(colors);
      return best ? ShelfParchment.toHex(best) : '';
    } catch (error) {
      return '';
    } finally {
      try {
        if (file) fileIo.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      if (source) source.release();
      if (pixelMap) pixelMap.release();
    }
  }

  private static scheduleSave(context: Context): void {
    if (ShelfParchmentTones.saveTimer >= 0) clearTimeout(ShelfParchmentTones.saveTimer);
    ShelfParchmentTones.saveTimer = setTimeout((): void => {
      ShelfParchmentTones.saveTimer = -1;
      const data: Record<string, string> = {};
      const keys = Array.from(ShelfParchmentTones.tones.keys());
      keys.slice(Math.max(0, keys.length - ShelfParchmentTones.MAX_ENTRIES)).forEach((key: string): void => {
        data[key] = ShelfParchmentTones.tones.get(key) ?? '';
      });
      const path = `${context.cacheDir}/${ShelfParchmentTones.FILE_NAME}`;
      let file: fileIo.File | null = null;
      try {
        file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        fileIo.writeSync(file.fd, JSON.stringify(data));
      } catch (error) {
        console.warn('保存羊皮纸纸色缓存失败:', error);
      } finally {
        try {
          if (file) fileIo.closeSync(file);
        } catch (_) {
          // 已经关了。
        }
      }
    }, 1500);
  }
}
