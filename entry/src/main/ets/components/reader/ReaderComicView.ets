import { ReaderCacheCoordinator } from '../../core/book/ReaderCacheCoordinator';
import { ReaderImageCache } from '../../core/book/ReaderImageCache';
import { ReaderImageRecovery } from '../../core/book/ReaderImageRecovery';
import fs from '@ohos.file.fs';
import { fileUri } from '../../platform/FileUri';
import image from '@ohos.multimedia.image';
import { LocalBookService } from '../../core/book/LocalBookService';
import { ReaderComicColorSession, ComicColorCandidate } from '@legado/aiengine';
import { ReaderImageMarker } from '../../core/book/ReaderImageMarker';
import { ReaderImageResults } from '../../core/book/ReaderImageResults';
import { ReaderImageDimensions } from '../../core/book/ReaderImageDimensions';
import { ReaderContinuousDataSource, ReaderScrollItem } from '../../core/reader/ReaderDataSources';
import { ReaderComicSuperResolution } from '@legado/aiengine';
import { ComicChineseConverter } from '@legado/aiengine';
import { ComicTextLayer, ComicTextPatch } from '@legado/aiengine';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ReaderComicProcessing } from '../../core/reader/ReaderComicProcessing';
import { ReaderComicProcessingBadge } from './ReaderComicProcessingBadge';
import { ComicTrimRect } from '../../core/reader/ReaderComicTrimDetect';
import { ReaderComicTrim } from '../../core/reader/ReaderComicTrim';
import { ReaderComicTrimMode } from '../../core/reader/ReaderComicSettings';

/** 图片宽高比缓存与本地文件尺寸探测，漫画视图和小说滚动模式里的整页插图共用。 */
export class ReaderComicImageSizes {
  private static readonly LIMIT: number = 2048;
  /** source -> 高/宽。 */
  private static readonly ratios: Map<string, number> = new Map<string, number>();
  private static readonly probing: Set<string> = new Set<string>();

  static ratio(source: string): number {
    // 落盘时从文件头读到的尺寸是准的，优先用；其次才是图片组件加载后回报的。
    const exact = ReaderImageDimensions.size(source);
    if (exact) return exact[1] / exact[0];
    return ReaderComicImageSizes.ratios.get(source) || 0;
  }

  static remember(source: string, width: number, height: number): number {
    if (!source || width <= 0 || height <= 0) return 0;
    const ratio = height / width;
    if (!Number.isFinite(ratio) || ratio <= 0) return 0;
    if (ReaderComicImageSizes.ratios.size >= ReaderComicImageSizes.LIMIT) {
      const oldest = ReaderComicImageSizes.ratios.keys().next().value as string | undefined;
      if (oldest !== undefined) ReaderComicImageSizes.ratios.delete(oldest);
    }
    ReaderComicImageSizes.ratios.set(source, ratio);
    return ratio;
  }

  /** 不是本地文件（网络地址或内嵌 data: 数据），不能按文件探测尺寸。 */
  static isRemote(source: string): boolean {
    return /^(?:https?:|data:)/i.test(source || '');
  }

  /** 真正要走网络的地址；data: 内嵌数据不算，出错时不能提示成网络问题。 */
  static isNetwork(source: string): boolean {
    return /^https?:/i.test(source || '');
  }

  static uri(source: string): string {
    if (!source || ReaderImageMarker.failureReason(source) || ReaderImageMarker.pendingRaw(source)) return '';
    if (/^(?:https?:|data:|file:)/i.test(source)) return source;
    try {
      return fileUri.getUriFromPath(source);
    } catch (_) {
      return source;
    }
  }

  /** 读取本地图片头信息得到宽高比；远程图片和读取失败返回 0。 */
  static async probe(source: string): Promise<number> {
    const cached = ReaderComicImageSizes.ratio(source);
    if (cached > 0) return cached;
    if (!source || ReaderComicImageSizes.isRemote(source) || ReaderComicImageSizes.probing.has(source)) return 0;
    let path = source;
    if (/^file:/i.test(path)) {
      try {
        path = new fileUri.FileUri(path).path;
      } catch (_) {
        return 0;
      }
    }
    ReaderComicImageSizes.probing.add(source);
    let file: fs.File | null = null;
    let imageSource: image.ImageSource | null = null;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      imageSource = image.createImageSource(file.fd);
      const info = await imageSource.getImageInfo();
      return ReaderComicImageSizes.remember(source, info.size.width, info.size.height);
    } catch (_) {
      return 0;
    } finally {
      ReaderComicImageSizes.probing.delete(source);
      if (imageSource) {
        try {
          await imageSource.release();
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

/** 失败图片的重试入口：图片项挂载时登记，视图按点击位置找到对应项后调用。 */
export class ReaderComicRetryRegistry {
  private readonly handlers: Map<string, () => void> = new Map<string, () => void>();
  private readonly reloaders: Map<string, () => void> = new Map<string, () => void>();
  private readonly imageStates: Map<string, () => number> = new Map<string, () => number>();

  registerState(key: string, state: () => number): void {
    this.imageStates.set(key, state);
  }

  unregisterState(key: string, state: () => number): void {
    if (this.imageStates.get(key) === state) this.imageStates.delete(key);
  }

  /** 0 等待解码或挂载，1 可读，-1 加载失败。 */
  imageState(key: string): number {
    const state = this.imageStates.get(key);
    return state ? state() : 0;
  }

  register(key: string, handler: () => void): void {
    this.handlers.set(key, handler);
  }

  unregister(key: string, handler: () => void): void {
    if (this.handlers.get(key) === handler) this.handlers.delete(key);
  }

  registerReload(key: string, handler: () => void): void {
    this.reloaders.set(key, handler);
  }

  unregisterReload(key: string, handler: () => void): void {
    if (this.reloaders.get(key) === handler) this.reloaders.delete(key);
  }

  /** 不论成功与否重新加载这一项（长按菜单“重新加载”）。 */
  reload(key: string): void {
    const handler = this.reloaders.get(key);
    if (handler) handler();
  }

  /** 该项处于失败状态时重试并返回 true。 */
  retry(key: string): boolean {
    const handler = this.handlers.get(key);
    if (!handler) return false;
    handler();
    return true;
  }
}

/**
 * 一张整页图片。比例未知时先用接近屏宽的短占位，拿到比例后严格按比例给出高度，
 * 每项自己持有比例和失败状态，不需要外部通知列表刷新。
 */
@Component
export struct ReaderComicImageItem {
  @StorageProp('readerAiProcessingIndicatorEnabled') readerAiProcessingIndicatorEnabled: boolean = true;
  @Prop @Watch('onMarkerChanged') marker: string = '';
  @Prop viewWidth: number = 0;
  @Prop viewHeight: number = 0;
  /** 整张图放进一屏（条漫的“适应屏幕”）。 */
  @Prop fitScreen: boolean = false;
  /** 与上一张图片相接时向上多画 1px，避免两项各自取整后露出底色细缝。 */
  @Prop seamOverlap: boolean = false;
  /** 大于 0 时进入翻页模式：整张图等比放进 boxWidth × boxHeight 的框里，不按比例撑高。 */
  @Prop boxWidth: number = 0;
  @Prop boxHeight: number = 0;
  /** 加载中占位里显示的页码，空串不显示。 */
  @Prop pageLabel: string = '';
  @Prop hintColor: string = '#99FFFFFF';
  /** 失败图片登记重试入口用的键；为空时失败提示自身响应点击。 */
  @Prop retryKey: string = '';
  /** 在屏幕上时用端侧超分替换低清原图（会员功能，调用方已判断权限）。 */
  @Prop @Watch('onSuperResolutionChanged') superResolution: boolean = false;
  /** 在屏幕上时识别图中文字，把繁体改写成简体叠在图上（调用方已判断系统能力）。 */
  @Prop @Watch('onTextConvertChanged') textConvert: boolean = false;
  /** 去白边（ReaderComicTrimMode 的取值）。 */
  @Prop @Watch('onTrimChanged') trimMode: string = 'off';
  /** 双页并排时另一页的图片标记：两页取相同的上下裁剪，缩放才一致。 */
  @Prop @Watch('onTrimChanged') trimPartner: string = '';
  /**
   * 按显示大小解码，不按原图分辨率：高分辨率原图整张解码一张就是几十 MB，滑动中首次上屏会掉帧。
   * 条漫打开；翻页模式和小说插图一次只有一两张图，保持原样。
   */
  @Prop resizeDecode: boolean = false;
  /** 画面放大着：在按显示大小解码的图上再叠一层原图分辨率的，放大后看细节不糊。 */
  @Prop @Watch('onSharpChanged') sharp: boolean = false;
  @State private sharpShown: boolean = false;
  /** 原图像素宽度，未知为 0；用来判断按显示大小解码是否真的缩小了。 */
  private pixelWidth: number = 0;
  retryRegistry: ReaderComicRetryRegistry | null = null;
  processing: ReaderComicProcessing | null = null;
  private processingOwner: number = ReaderComicProcessing.owner();
  private enhancing: boolean = false;
  private translating: boolean = false;
  colorSession: ReaderComicColorSession | null = null;
  @State private colorUri: string = '';
  @State private colorShown: boolean = false;
  private colorDecoded: boolean = false;
  private unsubscribeColor: (() => void) | null = null;
  /** 服务器拒绝了这张图（多为签名地址过期）。 */
  onDenied: () => void = () => {};
  @State private ratio: number = 0;
  @State private loaded: boolean = false;
  @State private broken: boolean = false;
  @State private loadToken: number = 0;
  /** 服务器拒绝（401/403），多为签名地址过期，重试无用，需要重新抓取本章。 */
  @State private denied: boolean = false;
  /** 正文获取时这张图已下载/解密失败：只显示原因，不再加载。 */
  @State private failure: string = '';
  /** 超分结果地址；叠在原图上，解码完成后淡入，原图留在下面兜底。 */
  @State private enhancedUri: string = '';
  @State private enhancedShown: boolean = false;
  /** 刚换成超分图时在角上短暂提示一下。 */
  @State private enhancedBadge: boolean = false;
  /** 繁→简文字层，坐标按原图像素；叠在原图和超分图之上。 */
  @State private textPatches: ComicTextPatch[] = [];
  @State private textImageWidth: number = 0;
  @State private textImageHeight: number = 0;
  private textTicket: number = 0;
  private textAttempted: boolean = false;
  /** 白边检测结果（已与并排的另一页合并）；null 为不裁。 */
  @State private trimRect: ComicTrimRect | null = null;
  /** 去白边打开时等检测结果出来再显示图片层，免得先按原图出来再跳一下。 */
  @State private trimReady: boolean = true;
  private trimTicket: number = 0;
  private unsubscribeTrimPartner: (() => void) | null = null;
  private visible: boolean = false;
  /** 仍在列表里（屏幕上或列表预先挂载的相邻项）；超分在此期间都可以进行。 */
  private mounted: boolean = false;
  /** 每次重置加一，旧任务的结果作废。 */
  private enhanceTicket: number = 0;
  private enhanceAttempted: boolean = false;
  /** 当前显示的图片来源；渐进加载还没有结果时为空串，显示加载占位。 */
  @State private source: string = '';
  /** 渐进加载的图片的原始值，订阅 ReaderImageResults 等结果；不是渐进加载时为空串。 */
  private pendingRaw: string = '';
  private releaseCacheFile: (() => void) | null = null;
  private recovering: boolean = false;
  private releaseColorCache: (() => void) | null = null;
  private releaseEnhancedCache: (() => void) | null = null;
  private unsubscribePending: (() => void) | null = null;
  /** 已向 ReaderImageResults 登记为屏幕上正等着的图片。 */
  private pendingVisibleMarked: boolean = false;
  /** 已登记为屏幕附近的图片：条漫列表只挂载可见区及其缓存项，挂载着就说明马上可能看到。 */
  private pendingNearMarked: boolean = false;
  private registeredRetryKey: string = '';
  private readonly retryHandler: () => void = (): void => this.retry();
  private readonly reloadHandler: () => void = (): void => this.reload();
  private readonly imageStateHandler: () => number = (): number =>
    this.broken || !!this.failure ? -1 : (this.loaded ? 1 : 0);
  private registeredReloadKey: string = '';

  aboutToAppear(): void {
    this.mounted = true;
    this.resetForMarker();
    this.unsubscribeColor = this.colorSession?.subscribe((): void => this.syncColor()) || null;
    this.syncColor();
    if (this.retryKey && this.retryRegistry) {
      this.registeredReloadKey = this.retryKey;
      this.retryRegistry.registerReload(this.retryKey, this.reloadHandler);
      this.retryRegistry.registerState(this.retryKey, this.imageStateHandler);
    }
  }

  aboutToDisappear(): void {
    this.unsubscribeColor?.();
    this.unsubscribeColor = null;
    this.mounted = false;
    this.releaseCacheFile?.();
    this.releaseCacheFile = null;
    this.releaseColorCache?.(); this.releaseColorCache = null;
    this.releaseEnhancedCache?.(); this.releaseEnhancedCache = null;
    this.visible = false;
    this.syncProcessing();
    this.releasePending();
    this.enhanceTicket++;
    this.textTicket++;
    this.trimTicket++;
    this.unsubscribeTrimPartner?.();
    this.unsubscribeTrimPartner = null;
    this.unregisterRetry();
    if (this.registeredReloadKey && this.retryRegistry) {
      this.retryRegistry.unregisterReload(this.registeredReloadKey, this.reloadHandler);
      this.retryRegistry.unregisterState(this.registeredReloadKey, this.imageStateHandler);
    }
  }

  /** 长按保存/分享的兜底截取用的组件 id。 */
  static snapshotId(key: string): string {
    return `reader_comic_image_${key}`;
  }

  private reload(): void {
    this.broken = false;
    this.denied = false;
    this.loaded = false;
    this.resetEnhancement();
    this.resetTextLayer();
    this.unregisterRetry();
    this.loadToken++;
  }

  onSuperResolutionChanged(): void {
    this.resetEnhancement();
    this.maybeEnhance();
  }

  private syncColor(): void {
    const uri = this.colorSession?.uri(this.source) || '';
    if (uri && this.colorSession?.moving()) return;
    if (uri !== this.colorUri) { this.releaseColorCache?.(); this.releaseColorCache = ReaderCacheCoordinator.retainFile(uri); this.colorUri = uri; this.colorShown = false; this.colorDecoded = false; }
    else if (uri && this.colorDecoded) this.colorShown = true;
  }

  private resetEnhancement(): void {
    this.releaseEnhancedCache?.(); this.releaseEnhancedCache = null;
    this.enhancing = false;
    this.syncProcessing();
    this.enhanceTicket++;
    this.enhanceAttempted = false;
    this.enhancedUri = '';
    this.enhancedShown = false;
    this.enhancedBadge = false;
  }

  onSharpChanged(): void {
    if (!this.sharp) this.sharpShown = false;
  }

  /** 放大时需要另叠一层原图：图确实被缩小解码了（原图比显示的宽），或者不知道原图多大。 */
  private needsSharpLayer(): boolean {
    if (!this.resizeDecode || !this.sharp || !this.source || this.ratio <= 0) return false;
    return this.pixelWidth <= 0 || this.pixelWidth > vp2px(this.fullWidth()) * 1.05;
  }

  onTextConvertChanged(): void {
    this.resetTextLayer();
    this.maybeConvertText();
  }

  onTrimChanged(): void {
    this.refreshTrim();
  }

  /** 重新取白边检测结果；已缓存时同步生效，否则先藏起图片层等结果。 */
  private refreshTrim(): void {
    const ticket = ++this.trimTicket;
    this.unsubscribeTrimPartner?.();
    this.unsubscribeTrimPartner = null;
    const source = this.source;
    if (ReaderComicTrimMode.normalize(this.trimMode) === ReaderComicTrimMode.OFF || !source || this.failure ||
      !ReaderComicTrim.supported(source)) {
      this.trimRect = null;
      this.trimReady = true;
      return;
    }
    const paired = !!this.trimPartner;
    const partner = paired ? this.trimPartnerSource(ticket) : '';
    const own = ReaderComicTrim.cached(source);
    const other = partner ? ReaderComicTrim.cached(partner) : null;
    if (own !== undefined && other !== undefined) {
      this.trimRect = ReaderComicImageItem.mergeTrim(own, other, paired);
      this.trimReady = true;
      return;
    }
    this.trimReady = false;
    const requests: Promise<ComicTrimRect | null>[] = [ReaderComicTrim.request(source)];
    if (partner) requests.push(ReaderComicTrim.request(partner));
    Promise.all(requests).then((rects: (ComicTrimRect | null)[]): void => {
      if (ticket !== this.trimTicket) return;
      this.trimRect = ReaderComicImageItem.mergeTrim(rects[0], partner ? rects[1] : null, paired);
      this.trimReady = true;
    }).catch((_: Error): void => {
      if (ticket !== this.trimTicket) return;
      this.trimRect = null;
      this.trimReady = true;
    });
  }

  /**
   * 并排另一页的本地图片来源；没有可检测的图返回空串（这一页就不裁上下）。
   * 另一页还在渐进加载时先按空串处理，等它有结果再重新取一次。
   */
  private trimPartnerSource(ticket: number): string {
    const info = ReaderImageMarker.parse(this.trimPartner);
    const raw = ReaderImageMarker.pendingRaw(info.source);
    let source = info.source;
    if (raw) {
      source = ReaderImageResults.current(raw);
      if (!source && ReaderImageResults.isAlive(raw)) {
        this.unsubscribeTrimPartner = ReaderImageResults.subscribe(raw, (_: string): void => {
          if (ticket === this.trimTicket) this.refreshTrim();
        });
      }
    }
    return source && !ReaderImageMarker.failureReason(source) ? source : '';
  }

  /** 双页并排时上下取两页里较少的那份，左右各按各的；单页直接用自己的结果。 */
  static mergeTrim(own: ComicTrimRect | null, other: ComicTrimRect | null, paired: boolean): ComicTrimRect | null {
    if (!own || !paired) return own;
    const rect = new ComicTrimRect(own.left, Math.min(own.top, other ? other.top : 0), own.right,
      Math.min(own.bottom, other ? other.bottom : 0));
    return rect.isEmpty() ? null : rect;
  }

  /**
   * 当前生效的裁剪 [左, 上, 右, 下]（占原图的比例），不裁时为 null。
   * 条漫长图（高超过宽两倍，多是一页切成的几段）不裁上下，免得切断相接的画面。
   */
  private activeCut(): number[] | null {
    const rect = this.trimRect;
    if (!rect || this.ratio <= 0) return null;
    const sidesOnly = this.ratio > 2;
    const top = sidesOnly ? 0 : rect.top;
    const bottom = sidesOnly ? 0 : rect.bottom;
    if (rect.left <= 0 && rect.right <= 0 && top <= 0 && bottom <= 0) return null;
    return [rect.left, top, rect.right, bottom];
  }

  /** 显示用的高宽比：裁掉白边后的比例，不裁时等于原图比例。 */
  private viewRatio(): number {
    const cut = this.activeCut();
    if (!cut) return this.ratio;
    return this.ratio * (1 - cut[1] - cut[3]) / (1 - cut[0] - cut[2]);
  }

  /** 整张原图画出来的宽度：裁剪时比显示区域宽，多出的部分被裁掉。 */
  private fullWidth(): number {
    const cut = this.activeCut();
    return cut ? this.displayWidth() / (1 - cut[0] - cut[2]) : this.displayWidth();
  }

  private fullHeight(): number {
    const cut = this.activeCut();
    const height = this.displayHeight() + this.overlap();
    return cut ? height / (1 - cut[1] - cut[3]) : height;
  }

  /** 图片层（原图、超分、着色）的尺寸与平移；裁剪时整张图放大后挪到被裁区域的位置。 */
  private layerWidth(): Length {
    if (this.activeCut()) return this.fullWidth();
    return this.boxed() ? '100%' : this.imageWidth();
  }

  private layerHeight(): Length {
    if (this.activeCut()) return this.fullHeight();
    return this.boxed() ? '100%' : this.imageHeight() + this.overlap();
  }

  /** 图层在裁剪框里居中排列，平移量把它从居中挪到左上角对齐被裁掉的那块。 */
  private layerShiftX(): number {
    const cut = this.activeCut();
    return cut ? this.fullWidth() * (cut[2] - cut[0]) / 2 : 0;
  }

  private layerShiftY(): number {
    const cut = this.activeCut();
    return cut ? this.fullHeight() * (cut[3] - cut[1]) / 2 : -this.overlap() / 2;
  }

  private layerFit(contain: boolean): ImageFit {
    return !this.activeCut() && contain ? ImageFit.Contain : ImageFit.Fill;
  }

  private resetTextLayer(): void {
    this.translating = false;
    this.syncProcessing();
    this.textTicket++;
    this.textAttempted = false;
    this.textPatches = [];
    this.textImageWidth = 0;
    this.textImageHeight = 0;
  }

  /** 原图显示出来且在屏幕上时排队识别，每张图只试一次；识别不了或没有可改写的字就保持原图。 */
  private maybeConvertText(): void {
    if (!this.textConvert || !this.visible || !this.loaded || this.broken || this.failure ||
      this.textAttempted || this.ratio <= 0 || !this.source) return;
    this.textAttempted = true;
    this.translating = true;
    this.syncProcessing();
    const ticket = ++this.textTicket;
    const active = (): boolean => this.visible && this.textConvert && ticket === this.textTicket;
    ComicChineseConverter.layer(getContext(this), this.source, active).then((layer: ComicTextLayer): void => {
      if (ticket !== this.textTicket || !this.textConvert || layer.imageWidth <= 0 || layer.imageHeight <= 0) return;
      this.textImageWidth = layer.imageWidth;
      this.textImageHeight = layer.imageHeight;
      this.textPatches = layer.patches;
    }).catch((error: Error): void => {
      if (ticket === this.textTicket && error?.message) console.warn(`[ComicText] 繁→简未完成: ${error.message}`);
    }).finally((): void => {
      if (ticket !== this.textTicket) return;
      this.translating = false;
      this.syncProcessing();
    });
  }

  /** 图片实际显示高度（vp）。 */
  private displayHeight(): number {
    if (!this.boxed()) return this.imageHeight();
    return this.ratio > 0 ? this.displayWidth() * this.viewRatio() : this.boxHeight;
  }

  private showEnhancedBadge(): void {
    if (this.enhancedShown) return;
    this.enhancedShown = true;
    if (!this.readerAiProcessingIndicatorEnabled) return;
    this.enhancedBadge = true;
    const ticket = this.enhanceTicket;
    setTimeout(() => {
      if (ticket === this.enhanceTicket) this.enhancedBadge = false;
    }, 1600);
  }

  /**
   * 原图显示出来、比例已知后排队超分，每张图只试一次。列表预先挂载的相邻图也提前处理（排在屏幕上的图之后），
   * 翻到时多半已经好了；被列表回收才作废。
   */
  private maybeEnhance(): void {
    if (!this.superResolution || !this.mounted || !this.loaded || this.broken || this.failure ||
      this.enhanceAttempted || this.ratio <= 0 || !this.source) return;
    this.enhanceAttempted = true;
    this.enhancing = true;
    this.syncProcessing();
    const ticket = ++this.enhanceTicket;
    const source = this.source;
    const active = (): boolean => this.mounted && this.superResolution && ticket === this.enhanceTicket;
    ReaderComicSuperResolution.enhance(source, vp2px(this.fullWidth()), active,
      (): boolean => this.visible).then((uri: string): void => {
      if (uri && ticket === this.enhanceTicket && this.superResolution) {
        this.releaseEnhancedCache?.(); this.releaseEnhancedCache = ReaderCacheCoordinator.retainFile(uri);
        this.enhancedUri = uri;
      }
    }).catch((_: Error): void => {
    }).finally((): void => {
      if (ticket !== this.enhanceTicket) return;
      this.enhancing = false;
      this.syncProcessing();
    });
  }

  private syncProcessing(): void {
    this.processing?.update(this.processingOwner,
      this.visible && this.enhancing, this.visible && this.translating);
  }

  /** 图片实际显示宽度（vp）。 */
  private displayWidth(): number {
    if (!this.boxed()) return this.imageWidth();
    return this.ratio > 0 ? Math.min(this.boxWidth, this.boxHeight / this.viewRatio()) : this.boxWidth;
  }

  onMarkerChanged(): void {
    this.resetForMarker();
  }

  private resetForMarker(): void {
    this.releasePending();
    const info = ReaderImageMarker.parse(this.marker);
    const raw = ReaderImageMarker.pendingRaw(info.source);
    if (!raw) {
      this.applySource(info.source, info.width, info.height);
      return;
    }
    this.pendingRaw = raw;
    let resolved = ReaderImageResults.current(raw);
    // 登记已被清理、或处理被取消：再也等不到结果，按失败提示刷新本章。
    if (!resolved && !ReaderImageResults.isAlive(raw)) resolved = ReaderImageMarker.failureSource('图片加载已中断');
    if (resolved) {
      this.applySource(resolved, info.width, info.height);
      return;
    }
    this.applySource('', info.width, info.height);
    this.unsubscribePending = ReaderImageResults.subscribe(raw, (source: string): void => {
      if (raw !== this.pendingRaw) return;
      this.applySource(source, info.width, info.height);
      this.loadToken++;
      this.syncPendingVisible();
    });
    ReaderImageResults.setNear(raw, true);
    this.pendingNearMarked = true;
    this.syncPendingVisible();
  }

  private releasePending(): void {
    if (this.unsubscribePending) this.unsubscribePending();
    this.unsubscribePending = null;
    if (this.pendingVisibleMarked) ReaderImageResults.setVisible(this.pendingRaw, false);
    this.pendingVisibleMarked = false;
    if (this.pendingNearMarked) ReaderImageResults.setNear(this.pendingRaw, false);
    this.pendingNearMarked = false;
    this.pendingRaw = '';
  }

  /** 渐进加载还没结果的图片在屏幕上时登记为可见，调度时排在最前。 */
  private syncPendingVisible(): void {
    const marked = this.visible && !!this.pendingRaw && !this.source;
    if (marked === this.pendingVisibleMarked) return;
    this.pendingVisibleMarked = marked;
    ReaderImageResults.setVisible(this.pendingRaw, marked);
  }

  private applySource(source: string, width: number, height: number): void {
    this.releaseCacheFile?.();
    this.releaseCacheFile = ReaderCacheCoordinator.retainFile(source);
    ReaderImageCache.touch(source);
    this.colorUri = '';
    this.colorShown = false;
    this.source = source;
    this.syncColor();
    this.failure = ReaderImageMarker.failureReason(source);
    this.loaded = false;
    this.broken = false;
    this.denied = false;
    this.sharpShown = false;
    const exact = ReaderImageDimensions.size(source);
    this.pixelWidth = width > 0 && height > 0 ? width : (exact ? exact[0] : 0);
    this.resetEnhancement();
    this.resetTextLayer();
    this.unregisterRetry();
    this.refreshTrim();
    if (this.failure) {
      this.ratio = 0;
      return;
    }
    let ratio = width > 0 && height > 0 ? height / width : 0;
    if (ratio <= 0) ratio = ReaderComicImageSizes.ratio(this.source);
    this.ratio = ratio;
    if (ratio > 0 || !this.source || ReaderComicImageSizes.isRemote(this.source)) return;
    const expected = this.source;
    ReaderComicImageSizes.probe(expected).then((probed: number): void => {
      if (probed > 0 && expected === this.source && this.ratio <= 0) this.ratio = probed;
    }).catch((_: Error): void => {
    });
  }

  private retry(): void {
    if (!this.broken) return;
    this.broken = false;
    this.loaded = false;
    this.unregisterRetry();
    const expected = this.source;
    if (ReaderImageCache.managed(expected) && !ReaderImageCache.exists(expected)) {
      if (this.recovering) return;
      this.recovering = true;
      ReaderImageRecovery.restore(expected).then((path: string): void => {
        if (!this.mounted || this.source !== expected) return;
        if (path) this.applySource(path, 0, 0);
        else this.broken = true;
        this.loadToken++;
      }).catch((): void => { if (this.source === expected) this.broken = true; })
        .finally((): void => { this.recovering = false; });
      return;
    }
    this.loadToken++;
  }

  private unregisterRetry(): void {
    if (this.registeredRetryKey && this.retryRegistry) {
      this.retryRegistry.unregister(this.registeredRetryKey, this.retryHandler);
    }
    this.registeredRetryKey = '';
  }

  private markBroken(error: ImageError): void {
    if (this.broken) return;
    this.broken = true;
    this.denied = /\b40[13]\b/.test(error?.message || '');
    if (this.denied) this.onDenied();
    if (this.retryKey && this.retryRegistry) {
      this.registeredRetryKey = this.retryKey;
      this.retryRegistry.register(this.retryKey, this.retryHandler);
    }
    const remote = ReaderComicImageSizes.isRemote(this.source);
    const origin = ReaderComicImageSizes.isNetwork(this.source) ? '网络' : (remote ? '内嵌数据' : '本地');
    let exists = false;
    if (!remote && this.source) {
      try {
        exists = fs.accessSync(this.source);
      } catch (_) {
        exists = false;
      }
    }
    console.error(`[ReaderComic] 图片加载失败 来源=${origin} 文件存在=${exists} ` +
      `message=${error?.message || ''} 路径=${remote ? this.source.substring(0, 160) : this.source}`);
  }

  private imageWidth(): number {
    const width = Math.max(1, this.viewWidth);
    if (!this.fitScreen || this.ratio <= 0 || this.viewHeight <= 0) return width;
    return Math.min(width, this.viewHeight / this.viewRatio());
  }

  private imageHeight(): number {
    // 尺寸未知时使用接近图片宽度的短占位，避免解码失败时每张图片都遗留整屏空白。
    if (this.ratio <= 0 || this.viewWidth <= 0) return Math.max(240, this.viewWidth);
    // 条漫常把一页切成很短的图片，已知尺寸后不能再套用占位图的最小高度。
    const height = Math.min(24000, this.imageWidth() * this.viewRatio());
    // ListItem 会分别把浮点 vp 高度转换为物理像素；先对齐到整数像素，避免相邻项反向取整后露底。
    return px2vp(Math.max(1, Math.round(vp2px(height))));
  }

  private overlap(): number {
    return this.seamOverlap && !this.boxed() ? px2vp(1) : 0;
  }

  private boxed(): boolean {
    return this.boxWidth > 0 && this.boxHeight > 0;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.failure) {
        Column({ space: AppSpacing.SM }) {
          Text('⚠ 图片未能显示')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.hintColor)
          Text(this.failure)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.hintColor)
            .opacity(0.8)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
          Text('点右上角刷新本章可重新获取')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.hintColor)
            .opacity(0.6)
        }
        .width('100%')
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        .hitTestBehavior(HitTestMode.None)
      } else {
        // 图片层统一放进一个框：去白边时框按裁后的大小裁切，里面整张图放大后错开，原图、超分、着色、文字层一起对齐。
        Stack() {
          ForEach(this.source ? [this.loadToken] : [], (_token: number) => {
            Image(ReaderComicImageSizes.uri(this.source))
              .width(this.layerWidth())
              .height(this.layerHeight())
              .translate({ x: this.layerShiftX(), y: this.layerShiftY() })
              // 原图比例尚未返回时保持 Contain；比例已知后容器严格等比，Fill 只消除边缘 letterbox。
              .objectFit(this.layerFit(this.boxed() || this.ratio <= 0))
              // 比例已知、图层就是最终大小之后才按显示大小解码；占位阶段按原图解码，免得按占位的小尺寸解出来发糊。
              .autoResize(this.resizeDecode && this.ratio > 0)
              .draggable(false)
              .onComplete((event) => {
                if (!event) return;
                if (event.width > 0 && event.height > 0) {
                  const ratio = ReaderComicImageSizes.remember(this.source, event.width, event.height);
                  // 已有比例时只在明显不符才改：缩小解码回报的尺寸取整后会差一点点，照着改会让列表项高度抖一下。
                  if (ratio > 0 && (this.ratio <= 0 || Math.abs(ratio - this.ratio) > this.ratio * 0.005)) {
                    this.ratio = ratio;
                  }
                  this.loaded = true;
                  this.maybeEnhance();
                  this.maybeConvertText();
                }
              })
              .onError((error: ImageError) => this.markBroken(error))
              .id(this.retryKey ? ReaderComicImageItem.snapshotId(this.retryKey) : '')
          }, (token: number) => `${token}`)

          if (this.needsSharpLayer() && this.loaded && !this.broken) {
            Image(ReaderComicImageSizes.uri(this.source))
              .width(this.layerWidth())
              .height(this.layerHeight())
              .translate({ x: this.layerShiftX(), y: this.layerShiftY() })
              .objectFit(this.layerFit(this.boxed()))
              .autoResize(false)
              .draggable(false)
              .opacity(this.sharpShown ? 1 : 0)
              .hitTestBehavior(HitTestMode.None)
              .onComplete((event) => {
                if (event && event.width > 0 && event.height > 0) this.sharpShown = true;
              })
          }

          if (this.enhancedUri && this.loaded && !this.broken) {
            Image(this.enhancedUri)
              .width(this.layerWidth())
              .height(this.layerHeight())
              .translate({ x: this.layerShiftX(), y: this.layerShiftY() })
              .objectFit(this.layerFit(this.boxed()))
              .draggable(false)
              .opacity(this.enhancedShown ? 1 : 0)
              .animation({ duration: 220, curve: Curve.EaseOut })
              .hitTestBehavior(HitTestMode.None)
              .onComplete((event) => {
                if (event && event.width > 0 && event.height > 0) this.showEnhancedBadge();
              })
              .onError((_: ImageError) => {
                this.enhancedUri = '';
                this.enhancedShown = false;
              })
          }

          if (this.colorUri && this.loaded && !this.broken) {
            Image(this.colorUri)
              .width(this.layerWidth())
              .height(this.layerHeight())
              .translate({ x: this.layerShiftX(), y: this.layerShiftY() })
              .objectFit(this.layerFit(this.boxed()))
              .draggable(false)
              .opacity(this.colorShown ? 1 : 0)
              .hitTestBehavior(HitTestMode.None)
              .onComplete(() => { this.colorDecoded = true; this.syncColor(); })
              .onError(() => { this.colorSession?.failed(this.source); this.colorUri = ''; })
          }

          if (this.textPatches.length > 0 && this.loaded && !this.broken) {
            this.textLayerOverlay()
          }
        }
        .width(this.activeCut() ? this.displayWidth() : '100%')
        .height(this.activeCut() ? this.displayHeight() + this.overlap() : '100%')
        .translate({ y: this.activeCut() ? -this.overlap() / 2 : 0 })
        .clip(!!this.activeCut())
        .opacity(this.trimReady ? 1 : 0)

        if (this.enhancedUri && this.loaded && !this.broken) {
          Text('AI 超分')
            .fontSize(AppFontSize.CAPTION)
            .fontColor('#FFFFFF')
            .backgroundColor('#99000000')
            .borderRadius(10)
            .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: 2, bottom: 2 })
            .position({ x: '100%', y: 0 })
            .markAnchor({ x: '100%', y: 0 })
            .translate({ x: -AppSpacing.SM, y: AppSpacing.SM })
            .opacity(this.enhancedBadge ? 1 : 0)
            .visibility(this.readerAiProcessingIndicatorEnabled ? Visibility.Visible : Visibility.None)
            .animation({ duration: 300, curve: Curve.EaseOut })
            .hitTestBehavior(HitTestMode.None)
        }

        if (this.broken) {
          Column({ space: AppSpacing.SM }) {
            Text('⚠ 图片加载失败')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.hintColor)
            Text(this.denied ? '图片地址已失效，请点右上角刷新本章' :
              (ReaderComicImageSizes.isNetwork(this.source) ? '网络图片加载失败，点击重试' :
                (ReaderComicImageSizes.isRemote(this.source) ? '内嵌图片数据无法解码，不是支持的图片格式' :
                  '图片缓存缺失，点击重试；仍失败请刷新本章，离线时需联网补全')))
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.hintColor)
              .opacity(0.8)
          }
          .width('100%')
          .onClick(() => this.retry())
        } else if (!this.loaded) {
          Column({ space: AppSpacing.MD }) {
            LoadingProgress()
              .width(28)
              .height(28)
              .color(this.hintColor)
            if (this.pageLabel) {
              Text(this.pageLabel)
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.hintColor)
            }
          }
          .hitTestBehavior(HitTestMode.None)
        }
      }
    }
    .width(this.boxed() ? this.boxWidth : '100%')
    // 列表占位始终等于图片高度；接缝补偿只作用于绘制，不用负 margin 参与 ListItem 测量。
    .height(this.boxed() ? this.boxHeight : this.imageHeight())
    .clip(false)
    .onVisibleAreaChange([0, 0.01], (isVisible: boolean, ratio: number) => {
      const visible = isVisible && ratio > 0;
      if (visible === this.visible) return;
      this.visible = visible;
      this.syncPendingVisible();
      if (visible) {
        this.maybeEnhance();
        this.maybeConvertText();
      } else {
        // 文字识别没等到结果就划走：作废排队的任务，下次出现再排。超分继续在后台做完。
        if (this.textImageWidth <= 0 && this.textAttempted) {
          this.textTicket++;
          this.textAttempted = false;
          this.translating = false;
        }
      }
      this.syncProcessing();
    })
  }

  /** 与图片显示区域等大的文字层；每块用原底色盖住原字，再按原字方向、颜色写简体。 */
  @Builder
  textLayerOverlay() {
    Stack() {
      ForEach(this.textPatches, (patch: ComicTextPatch) => {
        Text(patch.text)
          .position({ x: patch.x * this.textScaleX(), y: patch.y * this.textScaleY() })
          .width(patch.width * this.textScaleX())
          .height(patch.height * this.textScaleY())
          .fontSize(`${patch.fontSize * this.textScaleX()}vp`)
          .maxFontSize(`${patch.fontSize * this.textScaleX()}vp`)
          .minFontSize(`${patch.fontSize * this.textScaleX() * 0.6}vp`)
          .maxLines(patch.lines)
          .heightAdaptivePolicy(TextHeightAdaptivePolicy.LAYOUT_CONSTRAINT_FIRST)
          .lineHeight(`${patch.lineHeight * this.textScaleY()}vp`)
          .textOverflow({ overflow: TextOverflow.Clip })
          .textAlign(TextAlign.Center)
          .align(Alignment.Center)
          .fontWeight(FontWeight.Medium)
          .fontColor(patch.color)
          .backgroundColor(patch.background)
          .padding(0)
      }, (patch: ComicTextPatch) => patch.id)
    }
    .width(this.textLayerWidth())
    .height(this.textLayerHeight())
    .translate({ x: this.activeCut() ? this.layerShiftX() : 0, y: this.activeCut() ? this.layerShiftY() : 0 })
    .hitTestBehavior(HitTestMode.None)
  }

  /** 文字层跟整张原图一样大；去白边时和图片层一起放大错开。 */
  private textLayerWidth(): number {
    return this.activeCut() ? this.fullWidth() : this.displayWidth();
  }

  private textLayerHeight(): number {
    return this.activeCut() ? this.fullHeight() : this.displayHeight();
  }

  private textScaleX(): number {
    return this.textImageWidth > 0 ? this.textLayerWidth() / this.textImageWidth : 0;
  }

  private textScaleY(): number {
    return this.textImageHeight > 0 ? this.textLayerHeight() / this.textImageHeight : 0;
  }
}

/**
 * 不显示任何内容，只在挂载期间把一张渐进加载的图片登记为屏幕附近，让它先于本章其余图片处理。
 * 翻页模式用它覆盖当前跨页之后要预加载的几页。
 */
@Component
export struct ReaderPendingImageHint {
  @Prop raw: string = '';
  private marked: string = '';

  aboutToAppear(): void {
    this.marked = this.raw;
    if (this.marked) ReaderImageResults.setNear(this.marked, true);
  }

  aboutToDisappear(): void {
    if (this.marked) ReaderImageResults.setNear(this.marked, false);
    this.marked = '';
  }

  build() {
    Stack()
      .width(0)
      .height(0)
      .hitTestBehavior(HitTestMode.None)
  }
}

/** 角落信息条：话名、本章页码、时间、电量。 */
@Component
export struct ReaderComicInfoBadge {
  @Prop chapterText: string = '';
  @Prop pageText: string = '';
  @Prop timeText: string = '';
  /** 小于 0 时不画电池。 */
  @Prop battery: number = -1;

  build() {
    Row({ space: AppSpacing.MD }) {
      if (this.chapterText) {
        Text(this.chapterText)
          .fontSize(AppFontSize.MICRO + 1)
          .fontColor('#E6FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 150 })
      }
      if (this.pageText) {
        Text(this.pageText)
          .fontSize(AppFontSize.MICRO + 1)
          .fontColor('#E6FFFFFF')
          .fontFeature('"tnum" on')
      }
      if (this.timeText) {
        Text(this.timeText)
          .fontSize(AppFontSize.MICRO + 1)
          .fontColor('#E6FFFFFF')
          .fontFeature('"tnum" on')
      }
      if (this.battery >= 0) {
        Row() {
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width(`${Math.max(0, Math.min(100, this.battery))}%`)
              .height('100%')
              .backgroundColor('#E6FFFFFF')
              .borderRadius(1)
          }
          .width(17)
          .height(8)
          .padding(1)
          .border({ width: 1, color: '#E6FFFFFF', radius: 2.5 })

          Row()
            .width(1.5)
            .height(3.5)
            .backgroundColor('#E6FFFFFF')
            .borderRadius({ topRight: 1, bottomRight: 1 })
        }
        .alignItems(VerticalAlign.Center)
      }
    }
    .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: 3, bottom: 3 })
    .borderRadius(10)
    .backgroundColor('#8C000000')
    .alignItems(VerticalAlign.Center)
    .hitTestBehavior(HitTestMode.None)
  }
}

/**
 * 条漫视图：整章图片上下相接。滚动、章节边界拉动和点击都经由覆盖在列表上的交互层，
 * 由阅读页决定点击是翻屏还是呼出菜单；滚动器和数据源归阅读页所有，进度恢复直接操作它们。
 */
@Component
export struct ReaderComicView {
  private processing: ReaderComicProcessing = new ReaderComicProcessing();
  colorSession: ReaderComicColorSession | null = null;
  private colorTimer: number = -1;
  private colorStart: number = 0;
  private colorEnd: number = 0;
  private colorOffset: number = 0;
  private colorDirection: number = 1;

  aboutToAppear(): void {
    this.colorTimer = setInterval((): void => this.updateColorViewport(), 250);
  }

  aboutToDisappear(): void {
    clearInterval(this.colorTimer);
    this.colorSession?.update([]);
    this.colorSession?.touch(false);
  }

  private updateColorViewport(): void {
    if (!this.colorSession || !this.colorSession.foreground || this.viewWidth <= 0 || this.viewHeight <= 0) return;
    const offset = this.scroller.currentOffset().yOffset;
    if (Math.abs(offset - this.colorOffset) > 0.5) {
      this.colorDirection = offset > this.colorOffset ? 1 : -1;
      this.colorSession.motion();
    }
    this.colorOffset = offset;
    const candidates: ComicColorCandidate[] = [];
    const height = Math.max(1, this.viewHeight);
    let first = this.colorEnd;
    let last = this.colorStart;
    for (let index = this.colorStart; index <= this.colorEnd && candidates.length < 32; index++) {
      const item = this.dataSource.itemAt(index);
      if (!item?.isPage()) continue;
      const rect = this.scroller.getItemRect(index);
      const top = (rect.y - height / 2) * this.zoomScale + height / 2 + this.zoomY;
      const bottom = top + rect.height * this.zoomScale;
      if (rect.height <= 0 || bottom <= 0 || top >= height) continue;
      first = Math.min(first, index);
      last = Math.max(last, index);
      const center = (Math.max(0, top) + Math.min(height, bottom)) / 2;
      candidates.push(new ComicColorCandidate(ReaderComicColorSession.source(item.text), true,
        Math.abs(center - height / 2), `${item.pageIndex + 1}`));
    }
    let ahead = 0;
    let index = (this.colorDirection > 0 ? last : first) + this.colorDirection;
    while (index >= 0 && index < this.dataSource.totalCount() && ahead < height * 2 && candidates.length < 32) {
      const item = this.dataSource.itemAt(index);
      if (item?.isPage()) {
        const info = ReaderImageMarker.parse(item.text);
        const source = ReaderComicColorSession.source(item.text);
        const ratio = info.width > 0 ? info.height / info.width : ReaderComicImageSizes.ratio(source) || 1.5;
        const imageHeight = Math.max(px2vp(1), Math.min(24000, this.viewWidth * ratio));
        ahead += (this.fitScreen ? Math.min(height, imageHeight) : imageHeight) * this.zoomScale + this.pageGap;
        candidates.push(new ComicColorCandidate(ReaderComicColorSession.source(item.text), false, ahead,
          `${item.pageIndex + 1}`));
      } else ahead += 150;
      index += this.colorDirection;
    }
    this.colorSession.update(candidates);
  }
  scroller: ListScroller = new ListScroller();
  dataSource: ReaderContinuousDataSource = new ReaderContinuousDataSource();
  /** 长按图片：source 为图片地址，reload 让这一项重新加载。 */
  /** 长按图片：source 为图片地址，reload 让这一项重新加载，snapshotId 是这张图的组件 id。 */
  onImageLongPress: (source: string, reload: () => void, snapshotId: string) => void = () => {};
  /** 某章的图片被服务器拒绝（多为签名地址过期）。 */
  onImageDenied: (chapterIndex: number) => void = () => {};
  /** 章节标题，用于章节之间的分隔卡。 */
  chapterTitle: (chapterIndex: number) => string = () => '';
  @Prop @Watch('onViewportChanged') viewWidth: number = 0;
  @Prop viewHeight: number = 0;
  /** 双击放大/还原。关闭后单击不必等待双击判定，响应更快；双指缩放始终可用。 */
  @Prop doubleTapZoom: boolean = true;
  /** 自动滚动期间双击控制暂停/继续，结束后恢复双击缩放。 */
  @Prop autoScrollActive: boolean = false;
  /** 自动滚动按单击暂停：单击要即时到达阅读页，不挂系统双击手势（它会让单击等过双击窗口）。 */
  @Prop autoScrollTapPause: boolean = false;
  onAutoScrollToggle: () => void = () => {};
  onManualInteraction: () => void = () => {};
  /** 自动滚动中拖动画面：true 按住不推进，false 松手后从新位置继续。未放大时由 onPanStart/onPanEnd 处理。 */
  onDragHold: (holding: boolean) => void = () => {};
  /** 漫画超分（会员功能）。 */
  @Prop superResolution: boolean = false;
  @Prop textConvert: boolean = false;
  /** 去白边（ReaderComicTrimMode 的取值）。 */
  @Prop trimMode: string = 'off';
  @Prop surfaceColor: string = '#000000';
  @Prop textColor: string = '#E6E6E6';
  @Prop hintColor: string = '#99FFFFFF';
  @Prop pageGap: number = 0;
  @Prop fitScreen: boolean = false;
  /** 关闭时移除交互层，列表按原生方式滚动（加载、切章过程中使用）。 */
  @Prop interactive: boolean = true;
  @Prop panDistance: number = 12;
  @Prop transitionY: number = 0;
  @Prop transitionOpacity: number = 1;
  /** 信息条画在交互层下面：盖在视图上方的任何铺满容器都会截走点击和拖动。 */
  @Prop infoVisible: boolean = false;
  @Prop infoChapter: string = '';
  @Prop infoPage: string = '';
  @Prop infoTime: string = '';
  @Prop infoBattery: number = -1;
  @Prop infoBottomInset: number = 6;
  /** 角标右边距，阅读页按屏幕圆角算好传入。 */
  @Prop infoRightInset: number = 10;
  onVisibleRangeChange: (start: number, end: number) => void = () => {};
  onReachEnd: () => void = () => {};
  onListAppear: () => void = () => {};
  /** 坐标相对视图左上角。 */
  onTap: (x: number, y: number, width: number, height: number) => void = () => {};
  /** 手指按下立即停止阅读页驱动的翻屏动画，不等拖动手势识别。 */
  onTouchStart: () => void = () => {};
  onPanStart: () => void = () => {};
  onPanUpdate: (event: GestureEvent) => void = () => {};
  onPanEnd: (event: GestureEvent) => void = () => {};
  onPanCancel: () => void = () => {};
  /** 缩放倍数变化（1 为未缩放），阅读页据此把“翻一屏”换算成列表内的距离。 */
  onZoomChanged: (scale: number) => void = () => {};
  retryRegistry: ReaderComicRetryRegistry = new ReaderComicRetryRegistry();
  static readonly MAX_ZOOM: number = 4;
  static readonly DOUBLE_TAP_ZOOM: number = 2;
  // 缩放以视图中心为基点作用在列表上，平移在缩放之后叠加：屏幕点 = 中心 + 倍数 × (列表点 − 中心) + 平移。
  @State private zoomScale: number = 1;
  @State private zoomX: number = 0;
  @State private zoomY: number = 0;
  private reportedZoom: number = 1;
  private pinching: boolean = false;
  private pinchBaseScale: number = 1;
  private pinchBaseX: number = 0;
  private pinchBaseY: number = 0;
  private pinchFocusX: number = 0;
  private pinchFocusY: number = 0;
  private panInProgress: boolean = false;
  /** 本次拖动由缩放平移处理，不交给阅读页（阅读页的拖动带章节边界拉动）。 */
  private zoomPanActive: boolean = false;
  private panLastX: number = 0;
  private panLastY: number = 0;
  private panResync: boolean = false;
  /** 本次触摸已经开始拖动；松手时不能再当作点击处理。 */
  private touchDragged: boolean = false;

  private isImagePage(page: string): boolean {
    return LocalBookService.isEpubImageMarker((page || '').trim());
  }

  private seamOverlap(index: number): boolean {
    const previous = this.dataSource.getData(index - 1);
    return this.pageGap <= 0 && index > 0 && previous.isPage() && this.isImagePage(previous.text);
  }

  onViewportChanged(): void {
    this.resetZoom(false);
  }

  private zoomed(): boolean {
    return this.zoomScale > 1.001;
  }

  private centerX(): number {
    return Math.max(1, this.viewWidth) / 2;
  }

  private centerY(): number {
    return Math.max(1, this.viewHeight) / 2;
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  private applyZoom(scale: number, x: number, y: number): void {
    let nextScale = this.clamp(scale, 1, ReaderComicView.MAX_ZOOM);
    if (nextScale <= 1.001) nextScale = 1;
    const boundX = (nextScale - 1) * this.centerX();
    const boundY = (nextScale - 1) * this.centerY();
    this.zoomScale = nextScale;
    this.zoomX = this.clamp(x, -boundX, boundX);
    this.zoomY = this.clamp(y, -boundY, boundY);
    if (Math.abs(this.reportedZoom - nextScale) > 0.001) {
      this.reportedZoom = nextScale;
      this.onZoomChanged(nextScale);
    }
  }

  /** 把缩放前位于 origin 的点放到 focus 处，同时从 base 状态缩放到 nextScale（双指移动时兼作平移）。 */
  private zoomAround(focusX: number, focusY: number, originX: number, originY: number, baseScale: number,
    baseX: number, baseY: number, nextScale: number): void {
    const scale = this.clamp(nextScale, 1, ReaderComicView.MAX_ZOOM);
    const ratio = scale / Math.max(0.001, baseScale);
    const x = focusX - this.centerX() - ratio * (originX - this.centerX() - baseX);
    const y = focusY - this.centerY() - ratio * (originY - this.centerY() - baseY);
    this.applyZoom(scale, x, y);
  }

  private resetZoom(animated: boolean): void {
    if (!this.zoomed() && this.zoomX === 0 && this.zoomY === 0) return;
    if (animated) {
      animateTo({ duration: 220, curve: Curve.Friction }, () => this.applyZoom(1, 0, 0));
    } else {
      this.applyZoom(1, 0, 0);
    }
  }

  private tapPoint(event: GestureEvent): number[] {
    const finger = event.fingerList && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    return finger ? [finger.localX, finger.localY] : [this.centerX(), this.centerY()];
  }

  /** 点击手势默认不限制移动距离，拖动松手时也会识别成点击；拖过的触摸一律不算点击。 */
  private handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) this.colorSession?.touch(true);
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.colorSession?.touch(false);
    if (event.type === TouchType.Down && event.touches.length <= 1) {
      this.touchDragged = false;
      this.onTouchStart();
      // 透明交互层截住了触摸，底下 List 收不到按下事件，不能自动停止上一轮惯性。
      // 原位无动画 scrollTo 会停止原生动画；只在按下时读取位置，不在拖动帧里追逐绝对目标。
      try {
        const offset = this.scroller.currentOffset();
        this.scroller.scrollTo({ xOffset: offset.xOffset, yOffset: offset.yOffset, animation: false });
      } catch (error) {
        console.warn('停止漫画惯性滚动失败:', error);
      }
    }
  }

  private handleDoubleTap(event: GestureEvent): void {
    if (this.touchDragged) return;
    if (this.autoScrollActive) {
      this.onAutoScrollToggle();
      return;
    }
    if (this.zoomed()) {
      this.resetZoom(true);
      return;
    }
    const point = this.tapPoint(event);
    animateTo({ duration: 220, curve: Curve.Friction }, () => {
      this.zoomAround(point[0], point[1], point[0], point[1], 1, 0, 0, ReaderComicView.DOUBLE_TAP_ZOOM);
    });
  }

  private handleLongPress(event: GestureEvent): void {
    if (this.pinching) return;
    this.onManualInteraction();
    this.touchDragged = true;
    const point = this.tapPoint(event);
    const listX = this.centerX() + (point[0] - this.centerX() - this.zoomX) / this.zoomScale;
    const listY = this.centerY() + (point[1] - this.centerY() - this.zoomY) / this.zoomScale;
    try {
      const index = this.scroller.getItemIndex(listX, listY);
      const item = this.dataSource.itemAt(index);
      if (!item || !item.isPage() || !this.isImagePage(item.text)) return;
      const key = item.key;
      this.onImageLongPress(ReaderImageMarker.parse(item.text.trim()).source,
        (): void => this.retryRegistry.reload(key), ReaderComicImageItem.snapshotId(key));
    } catch (_) {
    }
  }

  private handleSingleTap(event: GestureEvent): void {
    if (this.touchDragged) return;
    const point = this.tapPoint(event);
    const width = Math.max(1, this.viewWidth);
    const height = Math.max(1, this.viewHeight);
    // 交互层盖住了失败提示：只有点中提示文字所在的居中一小块才重试，其余位置照常翻屏或呼出菜单，
    // 否则整章图片都失败时屏幕再也点不出菜单。命中测试换算回缩放前的列表坐标。
    const listX = this.centerX() + (point[0] - this.centerX() - this.zoomX) / this.zoomScale;
    const listY = this.centerY() + (point[1] - this.centerY() - this.zoomY) / this.zoomScale;
    try {
      const index = this.scroller.getItemIndex(listX, listY);
      if (index >= 0) {
        const rect = this.scroller.getItemRect(index);
        const nearHint = Math.abs(listY - (rect.y + rect.height / 2)) <= 44 &&
          Math.abs(listX - (rect.x + rect.width / 2)) <= rect.width * 0.35;
        if (nearHint && this.retryRegistry.retry(this.dataSource.getData(index).key)) return;
      }
    } catch (_) {
    }
    this.onTap(point[0], point[1], width, height);
  }

  private handlePinchStart(event: GestureEvent): void {
    this.onManualInteraction();
    this.pinching = true;
    this.touchDragged = true;
    // 先落下的手指可能已经触发了阅读页的拖动；交给缩放之后不能再滚列表或拉动切章。
    if (this.panInProgress && !this.zoomPanActive) {
      this.onPanCancel();
      this.zoomPanActive = true;
    }
    this.panResync = true;
    this.pinchBaseScale = this.zoomScale;
    this.pinchBaseX = this.zoomX;
    this.pinchBaseY = this.zoomY;
    this.pinchFocusX = event.pinchCenterX;
    this.pinchFocusY = event.pinchCenterY;
  }

  private handlePinchUpdate(event: GestureEvent): void {
    if (!this.pinching) return;
    this.zoomAround(event.pinchCenterX, event.pinchCenterY, this.pinchFocusX, this.pinchFocusY,
      this.pinchBaseScale, this.pinchBaseX, this.pinchBaseY, this.pinchBaseScale * event.scale);
  }

  private handlePinchEnd(): void {
    if (!this.pinching) return;
    this.pinching = false;
    this.panResync = true;
    if (this.zoomScale < 1.05) this.resetZoom(true);
  }

  private handlePanStart(): void {
    // 拖动不再暂停自动滚动：松手后从拖到的位置接着滚。
    this.panInProgress = true;
    this.touchDragged = true;
    this.panLastX = 0;
    this.panLastY = 0;
    this.panResync = false;
    this.zoomPanActive = this.zoomed() || this.pinching;
    if (!this.zoomPanActive) this.onPanStart();
    else this.onDragHold(true);
  }

  private handlePanUpdate(event: GestureEvent): void {
    if (!this.zoomPanActive) {
      this.onPanUpdate(event);
      return;
    }
    // 双指期间平移由捏合中心负责；松开一指后从当前位置重新计增量，避免画面跳动。
    if (this.pinching || this.panResync) {
      this.panLastX = event.offsetX;
      this.panLastY = event.offsetY;
      this.panResync = this.pinching;
      return;
    }
    const dx = event.offsetX - this.panLastX;
    const dy = event.offsetY - this.panLastY;
    this.panLastX = event.offsetX;
    this.panLastY = event.offsetY;
    this.panZoomed(dx, dy);
  }

  private handlePanEnd(event: GestureEvent): void {
    const zoomPan = this.zoomPanActive;
    this.panInProgress = false;
    this.zoomPanActive = false;
    if (!zoomPan) {
      this.onPanEnd(event);
      return;
    }
    if (!this.pinching && this.zoomed() && Math.abs(event.velocityY) > 120) {
      this.scroller.fling(event.velocityY / this.zoomScale);
    }
    this.onDragHold(false);
  }

  private handlePanCancel(): void {
    const zoomPan = this.zoomPanActive;
    this.panInProgress = false;
    this.zoomPanActive = false;
    if (!zoomPan) this.onPanCancel();
    else this.onDragHold(false);
  }

  /**
   * 放大后的拖动：横向只移动画面；纵向优先滚动列表，列表到顶/到底后才移动画面，
   * 反向拖动时先把画面移回居中再滚列表，这样章首和章末被放大裁掉的部分也能看到。
   */
  private panZoomed(dx: number, dy: number): void {
    const boundX = (this.zoomScale - 1) * this.centerX();
    const boundY = (this.zoomScale - 1) * this.centerY();
    this.zoomX = this.clamp(this.zoomX + dx, -boundX, boundX);
    let remaining = dy;
    if (remaining > 0 && this.zoomY < 0) {
      const used = Math.min(remaining, -this.zoomY);
      this.zoomY += used;
      remaining -= used;
    } else if (remaining < 0 && this.zoomY > 0) {
      const used = Math.max(remaining, -this.zoomY);
      this.zoomY += used;
      remaining -= used;
    }
    if (Math.abs(remaining) < 0.01) return;
    let atTop = false;
    let atEnd = false;
    try {
      atTop = (Number(this.scroller.currentOffset().yOffset) || 0) <= 0.5;
      atEnd = this.scroller.isAtEnd();
    } catch (_) {
    }
    if ((remaining > 0 && atTop) || (remaining < 0 && atEnd)) {
      this.zoomY = this.clamp(this.zoomY + remaining, -boundY, boundY);
      return;
    }
    this.scroller.scrollBy(0, -remaining / this.zoomScale);
  }

  @Builder
  interactionLayer(doubleTap: boolean) {
    if (doubleTap) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .onTouch((event: TouchEvent) => this.handleTouch(event))
        .gesture(
          GestureGroup(GestureMode.Parallel,
            GestureGroup(GestureMode.Exclusive,
              TapGesture({ count: 2, distanceThreshold: this.panDistance })
                .onAction((event: GestureEvent) => this.handleDoubleTap(event)),
              TapGesture({ count: 1, distanceThreshold: this.panDistance })
                .onAction((event: GestureEvent) => this.handleSingleTap(event))
            ),
            LongPressGesture({ duration: 500 })
              .onAction((event: GestureEvent) => this.handleLongPress(event)),
            PinchGesture({ fingers: 2 })
              .onActionStart((event: GestureEvent) => this.handlePinchStart(event))
              .onActionUpdate((event: GestureEvent) => this.handlePinchUpdate(event))
              .onActionEnd(() => this.handlePinchEnd())
              .onActionCancel(() => this.handlePinchEnd()),
            PanGesture({ direction: PanDirection.All, distance: this.panDistance })
              .onActionStart(() => this.handlePanStart())
              .onActionUpdate((event: GestureEvent) => this.handlePanUpdate(event))
              .onActionEnd((event: GestureEvent) => this.handlePanEnd(event))
              .onActionCancel(() => this.handlePanCancel())
          )
        )
    } else {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .onTouch((event: TouchEvent) => this.handleTouch(event))
        .gesture(
          GestureGroup(GestureMode.Parallel,
            TapGesture({ count: 1, distanceThreshold: this.panDistance })
              .onAction((event: GestureEvent) => this.handleSingleTap(event)),
            LongPressGesture({ duration: 500 })
              .onAction((event: GestureEvent) => this.handleLongPress(event)),
            PinchGesture({ fingers: 2 })
              .onActionStart((event: GestureEvent) => this.handlePinchStart(event))
              .onActionUpdate((event: GestureEvent) => this.handlePinchUpdate(event))
              .onActionEnd(() => this.handlePinchEnd())
              .onActionCancel(() => this.handlePinchEnd()),
            PanGesture({ direction: PanDirection.All, distance: this.panDistance })
              .onActionStart(() => this.handlePanStart())
              .onActionUpdate((event: GestureEvent) => this.handlePanUpdate(event))
              .onActionEnd((event: GestureEvent) => this.handlePanEnd(event))
              .onActionCancel(() => this.handlePanCancel())
          )
        )
    }
  }

  /** 两话之间的分隔卡；下一话还没装进列表时显示加载状态。 */
  @Builder
  chapterSeparator(item: ReaderScrollItem) {
    Column({ space: AppSpacing.MD }) {
      Text('本话完')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.hintColor)
      Text(this.chapterTitle(item.chapterIndex))
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
      if (item.pending) {
        Row({ space: AppSpacing.MD }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.hintColor)
          Text('正在加载下一话')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.hintColor)
        }
      } else if (item.failed) {
        Text('下一话加载失败，继续上拉重试')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.hintColor)
      }
    }
    .width('100%')
    .height(item.pending || item.failed ? 200 : 150)
    .padding({ left: 40, right: 40 })
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack() {
      List({ space: this.pageGap, scroller: this.scroller }) {
        LazyForEach(this.dataSource, (item: ReaderScrollItem, index: number) => {
          ListItem() {
            if (!item.isPage()) {
              this.chapterSeparator(item)
            } else if (this.isImagePage(item.text)) {
              ReaderComicImageItem({
                marker: item.text.trim(),
                colorSession: this.colorSession,
                viewWidth: this.viewWidth,
                viewHeight: this.viewHeight,
                fitScreen: this.fitScreen,
                seamOverlap: this.seamOverlap(index),
                pageLabel: `${item.pageIndex + 1}`,
                hintColor: this.hintColor,
                retryKey: item.key,
                superResolution: this.superResolution,
                textConvert: this.textConvert,
                trimMode: this.trimMode,
                resizeDecode: true,
                sharp: this.zoomScale > 1.001,
                retryRegistry: this.retryRegistry,
                processing: this.processing,
                onDenied: (): void => this.onImageDenied(item.chapterIndex)
              })
            } else {
              Text(LocalBookService.stripEpubImageMarkers(item.text).trim())
                .fontSize(AppFontSize.BODY_LARGE)
                .lineHeight(AppFontSize.BODY_LARGE * 1.7)
                .fontColor(this.textColor)
                .width('100%')
                .padding({ left: AppSpacing.XXXL, right: AppSpacing.XXXL, top: 56, bottom: 56 })
                .constraintSize({ minHeight: Math.max(200, this.viewHeight * 0.5) })
            }
          }
          .width('100%')
        }, (item: ReaderScrollItem) => item.key)
      }
      .width('100%')
      .height('100%')
      // 上一话装到列表前面、远处的章节从前面移除时，正在看的内容保持不动。
      .maintainVisibleContentPosition(true)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .scrollBar(BarState.Off)
      // 预先构建视口外的若干项，网络图片提前开始下载，快速下滑时少见空白占位。
      // 只保留少量相邻图片组件；整话网络缓存由阅读器的章节预缓存统一调度。
      .cachedCount(2)
      .scale({ x: this.zoomScale, y: this.zoomScale })
      .translate({ x: this.zoomX, y: this.zoomY + this.transitionY })
      .opacity(this.transitionOpacity)
      .onScrollIndex((start: number, end: number) => {
        this.colorStart = start;
        this.colorEnd = end;
        this.updateColorViewport();
        this.onVisibleRangeChange(start, end);
      })
      .onReachEnd(() => this.onReachEnd())
      .onAppear(() => this.onListAppear())

      if (this.infoVisible) {
        ReaderComicInfoBadge({
          chapterText: this.infoChapter,
          pageText: this.infoPage,
          timeText: this.infoTime,
          battery: this.infoBattery
        })
          .position({ right: this.infoRightInset, bottom: this.infoBottomInset })
          .hitTestBehavior(HitTestMode.None)
      }

      ReaderComicProcessingBadge({ processing: this.processing, colorSession: this.colorSession })
        .position({ right: this.infoRightInset, bottom: this.infoBottomInset + (this.infoVisible ? 30 : 0) })
        .hitTestBehavior(HitTestMode.None)

      if (this.interactive) {
        this.interactionLayer(this.autoScrollActive ? !this.autoScrollTapPause : this.doubleTapZoom)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.surfaceColor)
    .clip(true)
  }
}
