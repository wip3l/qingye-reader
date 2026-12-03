import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';

/**
 * 朗读面板插画的预解码缓存。
 *
 * 主题包里的面板插画是张大图，面板挂上那一帧再同步解码，点伴生条到展开动画开始会明显顿一下。
 * 首页一出现伴生条就在后台按面板宽度把它解码成 PixelMap，面板直接画这张图。
 * 只缓存当前主题、当前深浅色的那一张；内置插画（应用资源，大多是 SVG）、SVG 文件和动图不缓存，仍由 Image 自己加载。
 */
export class TtsPanelArtworkCache {
  /** 缓存换了一张图时加一，面板背景据此重新取图。 */
  static readonly REVISION_KEY: string = 'ttsPanelArtworkRevision';
  /** 换下来的旧图晚这么久再释放：这一帧可能还在画它。 */
  private static readonly RELEASE_DELAY_MS: number = 1000;
  private static cachedUri: string = '';
  private static cachedWidth: number = 0;
  private static pixelMap: image.PixelMap | null = null;
  private static pendingUri: string = '';
  private static pendingWidth: number = 0;
  /** 解码失败或不适合缓存的地址，免得每次开面板都再试。 */
  private static skippedUri: string = '';

  /** 这张插画已解码好的 PixelMap；没有时返回 null，由调用方按原地址加载。 */
  static get(artwork: ResourceStr): image.PixelMap | null {
    if (typeof artwork !== 'string' || !artwork) return null;
    return artwork === TtsPanelArtworkCache.cachedUri ? TtsPanelArtworkCache.pixelMap : null;
  }

  /** 后台把插画按 widthPx 宽解码好；同一张、同样宽已缓存或正在解码时什么都不做。 */
  static preload(artwork: ResourceStr, widthPx: number): void {
    if (typeof artwork !== 'string' || !artwork || /\.svg(\?|#|$)/i.test(artwork)) return;
    const width = Math.max(1, Math.round(widthPx));
    if (artwork === TtsPanelArtworkCache.skippedUri) return;
    if (artwork === TtsPanelArtworkCache.cachedUri && width === TtsPanelArtworkCache.cachedWidth) return;
    if (artwork === TtsPanelArtworkCache.pendingUri && width === TtsPanelArtworkCache.pendingWidth) return;
    TtsPanelArtworkCache.pendingUri = artwork;
    TtsPanelArtworkCache.pendingWidth = width;
    TtsPanelArtworkCache.decode(artwork, width).then((pixelMap: image.PixelMap | null): void => {
      const stillWanted = TtsPanelArtworkCache.pendingUri === artwork && TtsPanelArtworkCache.pendingWidth === width;
      if (stillWanted) {
        TtsPanelArtworkCache.pendingUri = '';
        TtsPanelArtworkCache.pendingWidth = 0;
      }
      if (!pixelMap) {
        if (stillWanted) TtsPanelArtworkCache.skippedUri = artwork;
        return;
      }
      if (!stillWanted) {
        pixelMap.release().catch((): void => {});
        return;
      }
      const previous = TtsPanelArtworkCache.pixelMap;
      TtsPanelArtworkCache.pixelMap = pixelMap;
      TtsPanelArtworkCache.cachedUri = artwork;
      TtsPanelArtworkCache.cachedWidth = width;
      AppStorage.setOrCreate<number>(TtsPanelArtworkCache.REVISION_KEY,
        (AppStorage.get<number>(TtsPanelArtworkCache.REVISION_KEY) || 0) + 1);
      if (previous) {
        setTimeout((): void => {
          previous.release().catch((): void => {});
        }, TtsPanelArtworkCache.RELEASE_DELAY_MS);
      }
    });
  }

  private static async decode(uri: string, widthPx: number): Promise<image.PixelMap | null> {
    let file: fs.File | null = null;
    let source: image.ImageSource | null = null;
    try {
      file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      source = image.createImageSource(file.fd);
      // 动图解成一帧就不会动了，留给 Image 自己播。
      if (await source.getFrameCount() > 1) return null;
      const info = await source.getImageInfo();
      const sourceWidth = info.size.width;
      const sourceHeight = info.size.height;
      if (sourceWidth <= 0 || sourceHeight <= 0) return null;
      // 只缩不放：原图比面板窄时按原尺寸解码。
      const width = Math.min(sourceWidth, widthPx);
      const height = Math.max(1, Math.round(width * sourceHeight / sourceWidth));
      return await source.createPixelMap({ desiredSize: { width: width, height: height } });
    } catch (error) {
      console.warn('预解码朗读面板插画失败:', error);
      return null;
    } finally {
      if (source) {
        try {
          await source.release();
        } catch (_) {
        }
      }
      if (file) {
        try {
          fs.closeSync(file);
        } catch (_) {
        }
      }
    }
  }
}
