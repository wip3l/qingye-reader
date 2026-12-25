import { firstGestureFinger } from '../../utils/GestureFingers';
import { LocalBookService } from '../../core/book/LocalBookService';
import { image } from '@kit.ImageKit';
import { AnimatorResult } from '@kit.ArkUI';
import { ReaderHaptics } from '../../utils/ReaderHaptics';
import { ReaderInputKind } from '../../utils/ReaderInputScopes';
import { applyReaderTurnFrameRate } from '../../utils/ReaderTurnFrameRate';
import { ReaderPageTurnAnimation } from '../../core/reader/ReaderPageTurnAnimation';
import { ReaderEmulationFlipPainter, ReaderEmulationFlipRegion } from '../ReaderEmulationFlipPainter';
import { ReaderLiftTurnGeometry } from '../../core/reader/ReaderLiftTurnGeometry';
import { ReaderLiftTurnSetup, ReaderLiftTurnStage } from '../../core/reader/ReaderLiftTurnNode';
import { ReaderRippleOrigin, ReaderRippleTurnGeometry } from '../../core/reader/ReaderRippleTurnGeometry';
import { ReaderRippleTurnSetup, ReaderRippleTurnStage } from '../../core/reader/ReaderRippleTurnStage';
import { ReaderPageRasterizer } from '../../core/reader/ReaderPageRasterizer';
import { ReaderComicColorSession, ComicColorCandidate } from '@legado/aiengine';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ReaderImageMarker } from '../../core/book/ReaderImageMarker';
import { ReaderAirSwipe } from '../../core/reader/ReaderAirSwipe';
import { ReaderComicProcessing } from '../../core/reader/ReaderComicProcessing';
import { ReaderComicProcessingBadge } from './ReaderComicProcessingBadge';
import { ReaderSpreadSpine, READER_SPREAD_SPINE_WIDTH, readerSpreadSpineRaster } from './ReaderSpreadSpine';
import {
  ReaderComicImageItem, ReaderComicImageSizes, ReaderComicInfoBadge, ReaderComicRetryRegistry, ReaderPendingImageHint
} from './ReaderComicView';

// 推页接缝阴影的宽度（vp），以及被压住那页在完全盖住时浅纱的不透明度；与正文阅读页一致。
const PUSH_SHADOW_SIZE = 18;
const PUSH_SHADE_MAX_OPACITY = 0.45;
// 揭页时移动那格的纸边细线宽度（vp），约等于一个物理像素；与正文阅读页一致。
const REVEAL_EDGE_LINE = 0.4;

/** 阅读页向翻页视图发出的指令（点击翻页、音量键）；视图挂载时填入实现。 */
export class ReaderComicPagedController {
  turn: (direction: number) => void = () => {};
  /** 跨章切换没有成功：从停住的相邻章节退回本话。 */
  cancelCross: () => void = () => {};
}

/**
 * 漫画单页翻页视图。宽屏时两页并排为一个跨页；右→左模式下“下一页”在左边。
 * 只渲染当前跨页和左右各一个。越过本章首尾时：阅读页已预先切好相邻章节的页，那一格直接显示
 * 下一话第一个跨页或上一话最后一个跨页，翻过去后停在那里等阅读页把它设为当前章（onCrossChapter）；
 * 相邻章节还没准备好时那一格显示章节提示卡，松手后由阅读页正常切章（onBoundary）。
 * 相邻格与切换后的当前格使用同一个键，切换前后图片组件原样保留，不会重新加载。
 * 当前页码以阅读页的 pageIndex 为准，视图翻完一页后通过 onPageChanged 回报跨页首页。
 */
@Component
export struct ReaderComicPagedView {
  private processing: ReaderComicProcessing = new ReaderComicProcessing();
  colorSession: ReaderComicColorSession | null = null;
  private colorTimer: number = -1;
  private colorSpread: string = '';

  private updateColorViewport(): void {
    if (!this.colorSession?.foreground) return;
    if (this.animating || this.dragOffset !== 0) this.colorSession.motion();
    const key = `${this.chapterIndex}_${this.spreadIndex}`;
    if (key !== this.colorSpread) {
      this.colorSpread = key;
      this.colorSession.clearCompare();
    }
    const candidates: ComicColorCandidate[] = [];
    const start = this.spreadIndex * this.spreadSize();
    for (let i = start; i < Math.min(this.pages.length, start + this.spreadSize() * 3); i++) {
      candidates.push(new ComicColorCandidate(ReaderComicColorSession.source(this.pages[i]),
        i < start + this.spreadSize(), i - start, `${i + 1}`));
    }
    this.colorSession.update(candidates);
  }
  controller: ReaderComicPagedController = new ReaderComicPagedController();
  @Prop @Watch('onLayoutChanged') pages: string[] = [];
  @Prop @Watch('onPageIndexChanged') pageIndex: number = 0;
  @Prop @Watch('onLayoutChanged') chapterIndex: number = 0;
  @Prop @Watch('onLayoutChanged') viewWidth: number = 0;
  @Prop @Watch('onLayoutChanged') viewHeight: number = 0;
  @Prop @Watch('onLayoutChanged') dualPage: boolean = false;
  @Prop @Watch('onLayoutChanged') rightToLeft: boolean = false;
  @Prop @Watch('onLayoutChanged') animationType: number = ReaderPageTurnAnimation.SLIDE;
  @Prop darkMode: boolean = false;
  @Prop doubleTapZoom: boolean = true;
  /** 漫画超分（会员功能）。 */
  @Prop superResolution: boolean = false;
  /** 本书繁→简。 */
  @Prop textConvert: boolean = false;
  /** 去白边（ReaderComicTrimMode 的取值）。 */
  @Prop trimMode: string = 'off';
  @Prop surfaceColor: string = '#000000';
  /** 翻页动画里纸张的底色，必须不透明：背景跟随主题时 surfaceColor 是透明色，绘制器会把它当成黑色。 */
  @Prop paperColor: string = '#000000';
  @Prop textColor: string = '#E6E6E6';
  @Prop hintColor: string = '#99FFFFFF';
  @Prop interactive: boolean = true;
  @Prop panDistance: number = 12;
  @Prop transitionOpacity: number = 1;
  /** 相邻章节标题；空串表示该方向没有章节。 */
  @Prop prevChapterTitle: string = '';
  @Prop nextChapterTitle: string = '';
  /** 阅读页预先切好的相邻章节分页；空数组表示还没准备好。 */
  @Prop prevChapterPages: string[] = [];
  @Prop nextChapterPages: string[] = [];
  @Prop infoVisible: boolean = false;
  @Prop infoChapter: string = '';
  @Prop infoPage: string = '';
  @Prop infoTime: string = '';
  @Prop infoBattery: number = -1;
  @Prop infoBottomInset: number = 6;
  /** 角标右边距，阅读页按屏幕圆角算好传入。 */
  @Prop infoRightInset: number = 10;
  onImageLongPress: (source: string, reload: () => void, snapshotId: string) => void = () => {};
  onImageDenied: (chapterIndex: number) => void = () => {};
  onPageChanged: (pageIndex: number) => void = () => {};
  /** 越过本章首尾且相邻章节没准备好：1 为下一话，-1 为上一话，由阅读页正常切章。 */
  onBoundary: (direction: number) => void = () => {};
  /** 已翻到预先装好的相邻章节并停在那里：阅读页把它设为当前章。 */
  onCrossChapter: (direction: number) => void = () => {};
  /** 坐标相对视图左上角。 */
  onTap: (x: number, y: number, width: number, height: number) => void = () => {};
  static readonly MAX_ZOOM: number = 4;
  static readonly DOUBLE_TAP_ZOOM: number = 2;
  @State private spreadIndex: number = 0;
  @State @Watch('drawCurl') private dragOffset: number = 0;
  @State private curlReady: boolean = false;
  @State private curlDirection: number = 0;
  private curlContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private readonly liftStage: ReaderLiftTurnStage = new ReaderLiftTurnStage();
  /** 升起、水波跟手时手指横向走了多远（vp）；那时 dragOffset 是换算过的进度。 */
  private dragTravel: number = 0;
  private readonly rippleStage: ReaderRippleTurnStage = new ReaderRippleTurnStage();
  /** 最近一次点按或拖动按下的位置，以及「水波」这次翻页从哪里荡开。 */
  private ripplePress: ReaderRippleOrigin | null = null;
  private ripplePressAt: number = 0;
  private rippleOrigin: ReaderRippleOrigin | null = null;
  private emulationPainter: ReaderEmulationFlipPainter = new ReaderEmulationFlipPainter();
  private curlFront: image.PixelMap | null = null;
  private curlBack: image.PixelMap | null = null;
  private curlStationary: image.PixelMap | null = null;
  private curlDualPage: boolean = false;
  private curlRegion: number = ReaderEmulationFlipRegion.BOTTOM;
  private captureSerial: number = 0;
  private animationSerial: number = 0;
  private turnAnimator: AnimatorResult | null = null;
  private animationWatchdog: number = -1;
  private captureTask: Promise<void> | null = null;
  private canvasReady: boolean = false;
  @State private zoomScale: number = 1;
  @State private zoomX: number = 0;
  @State private zoomY: number = 0;
  private retryRegistry: ReaderComicRetryRegistry = new ReaderComicRetryRegistry();
  private animating: boolean = false;
  private touchDragged: boolean = false;
  private airSwipe: ReaderAirSwipe = new ReaderAirSwipe();
  private pinching: boolean = false;
  private pinchBaseScale: number = 1;
  private pinchBaseX: number = 0;
  private pinchBaseY: number = 0;
  private pinchFocusX: number = 0;
  private pinchFocusY: number = 0;
  private zoomPanActive: boolean = false;
  private panLastX: number = 0;
  private panLastY: number = 0;
  private panResync: boolean = false;

  aboutToAppear(): void {
    this.colorTimer = setInterval((): void => this.updateColorViewport(), 250);
    this.spreadIndex = this.spreadOf(this.pageIndex);
    this.controller.turn = (direction: number): void => this.turn(direction);
    this.controller.cancelCross = (): void => {
      this.cancelAnimation();
      this.animating = false;
      this.settleBack();
    };
  }

  aboutToDisappear(): void {
    this.cancelAnimation();
    this.clearCurl();
    this.rippleStage.dispose();
    clearInterval(this.colorTimer);
    this.colorSession?.update([]);
    this.colorSession?.touch(false);
    this.controller.turn = () => {};
    this.controller.cancelCross = () => {};
  }

  onLayoutChanged(): void {
    // 章节或分页变了（包括跨章停住后阅读页发布了新章）：停住的位移归零，按新页码重新定位。
    this.cancelAnimation();
    this.clearCurl();
    this.animating = false;
    this.dragOffset = 0;
    this.applyZoom(1, 0, 0);
    this.spreadIndex = this.spreadOf(this.pageIndex);
  }

  onPageIndexChanged(): void {
    if (this.animating) return;
    const target = this.spreadOf(this.pageIndex);
    if (target === this.spreadIndex) return;
    this.clearCurl();
    this.dragOffset = 0;
    this.applyZoom(1, 0, 0);
    this.spreadIndex = target;
  }

  private spreadSize(): number {
    return this.dualPage ? 2 : 1;
  }

  private spreadCount(): number {
    return Math.ceil(this.pages.length / this.spreadSize());
  }

  private spreadOf(pageIndex: number): number {
    const count = this.spreadCount();
    if (count <= 0) return 0;
    return Math.max(0, Math.min(count - 1, Math.floor(Math.max(0, pageIndex) / this.spreadSize())));
  }

  /** 跨页内的页码，按屏幕从左到右排列。 */
  private spreadPages(spread: number): number[] {
    return this.chapterSpreadPages(this.chapterIndex, spread);
  }

  private chapterPages(chapterIndex: number): string[] {
    if (chapterIndex === this.chapterIndex) return this.pages;
    if (chapterIndex === this.chapterIndex - 1) return this.prevChapterPages;
    if (chapterIndex === this.chapterIndex + 1) return this.nextChapterPages;
    return [];
  }

  private chapterSpreadPages(chapterIndex: number, spread: number): number[] {
    const result: number[] = [];
    const first = spread * this.spreadSize();
    const count = this.chapterPages(chapterIndex).length;
    for (let page = first; page < Math.min(count, first + this.spreadSize()); page++) {
      result.push(page);
    }
    return this.rightToLeft ? result.reverse() : result;
  }

  /** 双页并排时同一跨页里另一页的图片标记；单页或另一页不是图片时为空串。 */
  private spreadPartnerMarker(chapterIndex: number, pageIndex: number, spreadPages: number): string {
    if (spreadPages !== 2) return '';
    const first = Math.floor(pageIndex / 2) * 2;
    const partner = (this.chapterPages(chapterIndex)[pageIndex === first ? first + 1 : first] || '').trim();
    return LocalBookService.isEpubImageMarker(partner) ? partner : '';
  }

  /** 越出本章的那一格能否直接显示相邻章节。 */
  private hasNeighbor(direction: number): boolean {
    return direction > 0 ? this.hasChapter(1) && this.nextChapterPages.length > 0 :
      this.hasChapter(-1) && this.prevChapterPages.length > 0;
  }

  /** 相邻章节在这一格显示的跨页序号：下一话第一个，上一话最后一个。 */
  private neighborSpread(direction: number): number {
    if (direction > 0) return 0;
    return Math.max(0, Math.ceil(this.prevChapterPages.length / this.spreadSize()) - 1);
  }

  private neighborSpreadPages(direction: number): number[] {
    return this.chapterSpreadPages(this.chapterIndex + direction, this.neighborSpread(direction));
  }

  private slotChapter(spread: number): number {
    if (spread < 0) return this.chapterIndex - 1;
    if (spread >= this.spreadCount()) return this.chapterIndex + 1;
    return this.chapterIndex;
  }

  private slotSpreadIndex(spread: number): number {
    if (spread >= 0 && spread < this.spreadCount()) return spread;
    return this.neighborSpread(spread < 0 ? -1 : 1);
  }

  /**
   * ForEach 同键复用时不会重跑 @Builder，形参也不会重传。格子必须捕获固定的章节/跨页身份，
   * 再按当前章换算位置；捕获 -1 或 spreadCount 会在跨章接管后把已显示的图片移到屏外。
   */
  private relativeSpread(chapterIndex: number, spread: number): number {
    if (chapterIndex < this.chapterIndex) return -1;
    if (chapterIndex > this.chapterIndex) return this.spreadCount();
    return spread;
  }

  /** 格子的键：相邻章节格与它成为当前章后的格子同键，切换时组件得以保留。 */
  private slotKey(spread: number): string {
    if (spread >= 0 && spread < this.spreadCount()) return `${this.chapterIndex}_${this.spreadSize()}_${spread}`;
    const direction = spread < 0 ? -1 : 1;
    if (this.hasNeighbor(direction)) {
      return `${this.chapterIndex + direction}_${this.spreadSize()}_${this.neighborSpread(direction)}`;
    }
    return `card_${this.chapterIndex}_${direction}`;
  }

  private viewW(): number {
    return Math.max(1, this.viewWidth);
  }

  private viewH(): number {
    return Math.max(1, this.viewHeight);
  }

  /** 第 k 个相邻跨页（k = 跨页序号 − 当前序号）在屏幕上的横向位置。 */
  private slotX(spread: number): number {
    const k = spread - this.spreadIndex;
    const direction = this.dragDirection(this.dragOffset) || this.curlDirection;
    if (this.animationType === ReaderPageTurnAnimation.NONE) return 0;
    // 仿真从手势第一帧就使用固定页面；截图尚未就绪时不能借用平移布局。
    if (this.animationType === ReaderPageTurnAnimation.FADE || this.usesCurl()) return 0;
    if (this.animationType === ReaderPageTurnAnimation.STACK) {
      // 下一跨页从上方覆盖；反向翻页时当前跨页移开，露出上一跨页。
      if (direction > 0 && k === 0) return 0;
      if (direction < 0 && k === -1) return 0;
    }
    if (this.animationType === ReaderPageTurnAnimation.REVEAL) {
      // 往后翻时当前跨页滑走、下一跨页原地不动；往前翻时上一跨页盖回来、当前跨页不动。
      if (direction > 0 && k === 1) return 0;
      if (direction < 0 && k === 0) return 0;
    }
    return (this.rightToLeft ? -k : k) * this.viewW() + this.dragOffset;
  }

  private turnProgress(): number {
    return Math.min(1, Math.abs(this.dragOffset) / this.viewW());
  }

  private slotOpacity(spread: number): number {
    const k = spread - this.spreadIndex;
    const direction = this.dragDirection(this.dragOffset) || this.curlDirection;
    if (this.animationType === ReaderPageTurnAnimation.NONE) {
      return k === (this.turnProgress() >= 1 ? direction : 0) ? 1 : 0;
    }
    if (this.curlReady) return k === direction ? 1 : 0;
    if (this.usesCurl()) {
      // 截图期间只显示当前页；截图失败直接提交时仍能保留跨章目标页等待接管。
      return k === (this.turnProgress() >= 1 ? direction : 0) ? 1 : 0;
    }
    if (this.animationType === ReaderPageTurnAnimation.FADE) {
      return k === 0 ? 1 : (k === direction ? this.turnProgress() : 0);
    }
    return k === 0 || k === direction ? 1 : 0;
  }

  private slotZIndex(spread: number): number {
    const k = spread - this.spreadIndex;
    if (this.animationType === ReaderPageTurnAnimation.FADE) return k === 0 ? 0 : 1;
    // 揭页时跟着手指走的那格在上面，它的阴影落在下面那格上。
    if (this.animationType === ReaderPageTurnAnimation.REVEAL) {
      return k === this.revealMovingSlot() ? 2 : (k === 0 ? 1 : 0);
    }
    // 推页时屏幕右侧那格压在上面，它的阴影才能落到左侧那格上；右→左模式下右侧是序号小的一格。
    if (this.animationType === ReaderPageTurnAnimation.PUSH && this.rightToLeft) {
      return k < 0 ? 2 : (k === 0 ? 1 : 0);
    }
    return k > 0 ? 2 : (k === 0 ? 1 : 0);
  }

  /** 揭页时跟着手指走的那格（相对当前跨页的序号）：往后翻是当前跨页，往前翻是上一跨页。 */
  private revealMovingSlot(): number {
    const direction = this.dragDirection(this.dragOffset) || this.curlDirection;
    return direction < 0 ? -1 : 0;
  }

  /** 揭页阴影所在的边：左→右模式落在移动那格右侧，右→左模式落在左侧（下面那格所在的一侧）。 */
  private revealShadowEdge(spread: number): number {
    return this.rightToLeft ? this.slotX(spread) : this.slotX(spread) + this.viewW();
  }

  /** 先截图、再由画布画翻页的动画：3D 仿真、升起与水波。 */
  private usesCurl(): boolean {
    return this.animationType === ReaderPageTurnAnimation.THREE_D || this.usesLift() || this.usesRipple();
  }

  private usesRipple(): boolean {
    return this.animationType === ReaderPageTurnAnimation.RIPPLE;
  }

  private usesLift(): boolean {
    return this.animationType === ReaderPageTurnAnimation.LIFT;
  }

  private snapshotId(spread: number): string {
    return `reader_comic_spread_${this.slotKey(spread)}`;
  }

  private clearCurl(resetGesture: boolean = true): void {
    this.captureSerial++;
    this.captureTask = null;
    this.curlReady = false;
    this.curlDirection = 0;
    const front = this.curlFront;
    const back = this.curlBack;
    const stationary = this.curlStationary;
    this.curlStationary = null;
    this.curlDualPage = false;
    if (resetGesture) {
      this.emulationPainter.clearCorner();
      this.curlRegion = ReaderEmulationFlipRegion.BOTTOM;
    }
    this.curlFront = null;
    this.curlBack = null;
    this.liftStage.close();
    this.rippleStage.close();
    this.rippleOrigin = null;
    if (this.canvasReady) this.curlContext.clearRect(0, 0, this.viewW(), this.viewH());
    // Canvas 的最后一帧提交到渲染线程后再释放位图。
    setTimeout((): void => {
      if (front) front.release().catch(() => {});
      if (back) back.release().catch(() => {});
      if (stationary) stationary.release().catch(() => {});
    }, 48);
  }

  private prepareCurl(direction: number): Promise<void> {
    if (!this.usesCurl() || direction === 0) return Promise.resolve();
    if (this.curlDirection === direction && this.captureTask) return this.captureTask;
    this.clearCurl(false);
    this.curlDirection = direction;
    const serial = this.captureSerial;
    this.captureTask = this.captureCurl(direction, serial);
    return this.captureTask;
  }

  private usesDoublePageCurl(direction: number): boolean {
    if (this.animationType !== ReaderPageTurnAnimation.THREE_D || !this.dualPage ||
      this.spreadPages(this.spreadIndex).length !== 2) return false;
    const target = this.spreadIndex + direction;
    const pages = target >= 0 && target < this.spreadCount() ? this.spreadPages(target) :
      (this.hasNeighbor(direction) ? this.neighborSpreadPages(direction) : []);
    // 奇数尾页当前按整屏显示，不能将一张完整漫画截成两张纸。
    return pages.length === 2;
  }

  /** 当前跨页（offset 为 0）或相邻跨页是不是两页并排。 */
  private spreadIsPair(offset: number): boolean {
    const target = this.spreadIndex + offset;
    if (target >= 0 && target < this.spreadCount()) return this.spreadPages(target).length === 2;
    return this.hasNeighbor(offset) && this.neighborSpreadPages(offset).length === 2;
  }

  private async cropCurlHalf(bitmap: image.PixelMap, right: boolean): Promise<void> {
    const info = await bitmap.getImageInfo();
    const split = Math.floor(info.size.width / 2);
    if (split < 1) throw new Error('漫画双页快照宽度不足');
    await bitmap.crop({ x: right ? split : 0, y: 0,
      size: { width: right ? info.size.width - split : split, height: info.size.height } });
  }

  private async captureCurl(direction: number, serial: number): Promise<void> {
    let front: image.PixelMap | null = null;
    let back: image.PixelMap | null = null;
    let stationary: image.PixelMap | null = null;
    const dual = this.usesDoublePageCurl(direction);
    const physicalDirection = this.rightToLeft ? -direction : direction;
    try {
      // 等待相邻页和 Canvas 完成布局；截取未做位移/透明度变换的内层节点。
      await new Promise<void>((resolve) => setTimeout(resolve, 16));
      if (serial !== this.captureSerial) return;
      const snapshot = this.getUIContext().getComponentSnapshot();
      front = await snapshot.get(this.snapshotId(this.spreadIndex));
      if (serial !== this.captureSerial) return;
      back = await snapshot.get(this.snapshotId(this.spreadIndex + direction));
      if (serial !== this.captureSerial) return;
      if (dual) {
        stationary = await front.clone();
        if (serial !== this.captureSerial) return;
        await this.cropCurlHalf(stationary, physicalDirection < 0);
        if (serial !== this.captureSerial) return;
        await this.cropCurlHalf(front, physicalDirection > 0);
        if (serial !== this.captureSerial) return;
        await this.cropCurlHalf(back, physicalDirection < 0);
        if (serial !== this.captureSerial) return;
      }
      this.curlFront = front;
      this.curlBack = back;
      this.curlStationary = stationary;
      this.curlDualPage = dual;
      stationary = null;
      front = null;
      back = null;
      if (this.usesLift()) this.openLift(direction);
      if (this.usesRipple()) this.openRipple(direction);
      this.curlReady = true;
      this.drawCurl();
    } catch (error) {
      // 截图不可用时由 animateOffset 直接完成翻页，不能临时改用平移。
      console.warn('漫画翻页截图失败:', error);
    } finally {
      if (front) front.release().catch(() => {});
      if (back) back.release().catch(() => {});
      if (stationary) stationary.release().catch(() => {});
    }
  }

  /** 双页中缝画在截图节点外面，升起、水波翻的是整张，要跟着走，补进贴图里。 */
  private paintSpines(direction: number, density: number): void {
    const spine = readerSpreadSpineRaster((this.viewW() - READER_SPREAD_SPINE_WIDTH) / 2, density, this.darkMode);
    if (this.curlFront && this.spreadIsPair(0)) ReaderPageRasterizer.paintSpine(this.curlFront, spine);
    if (this.curlBack && this.spreadIsPair(direction)) ReaderPageRasterizer.paintSpine(this.curlBack, spine);
  }

  private openRipple(direction: number): void {
    const density = this.getUIContext().vp2px(1);
    this.paintSpines(direction, density);
    const setup = new ReaderRippleTurnSetup();
    setup.oldPage = this.curlFront;
    setup.newPage = this.curlBack;
    setup.width = this.viewW();
    setup.height = this.viewH();
    setup.density = density;
    setup.origin = this.rippleTurnOrigin(direction);
    setup.dark = this.darkMode;
    this.rippleStage.open(setup);
  }

  private noteRipplePress(x: number, y: number): void {
    this.ripplePress = new ReaderRippleOrigin(x, y);
    this.ripplePressAt = Date.now();
  }

  /** 从点按或拖动按下的地方荡开；按键、遥控没有按下的地方，从翻页那一侧的中间。 */
  private rippleTurnOrigin(direction: number): ReaderRippleOrigin {
    if (!this.rippleOrigin) {
      const press = this.ripplePress;
      const pressed = press !== null && (this.dragOffset !== 0 ||
        Date.now() - this.ripplePressAt < ReaderRippleTurnGeometry.PRESS_VALID_MS);
      this.rippleOrigin = press && pressed ? press : ReaderRippleTurnGeometry.restingOrigin(this.viewW(), this.viewH(),
        false, direction, this.rightToLeft);
    }
    return this.rippleOrigin;
  }

  private openLift(direction: number): void {
    const density = this.getUIContext().vp2px(1);
    this.paintSpines(direction, density);
    const setup = new ReaderLiftTurnSetup();
    setup.front = this.curlFront;
    setup.back = this.curlBack;
    setup.direction = direction;
    setup.width = this.viewW();
    setup.height = this.viewH();
    setup.density = density;
    setup.mirrored = this.rightToLeft;
    setup.paper = this.paperColor;
    setup.dark = this.darkMode;
    this.liftStage.open(setup);
  }

  private drawCurl(): void {
    if (this.liftStage.ready()) {
      this.liftStage.draw(this.turnProgress());
      return;
    }
    if (this.rippleStage.ready()) {
      this.rippleStage.draw(this.turnProgress());
      return;
    }
    if (!this.canvasReady || !this.curlReady || !this.curlFront || !this.curlBack) return;
    // 绘制器接收物理翻动方向；RTL 时与阅读顺序相反，图片本身不做镜像。
    const direction = this.rightToLeft ? -this.curlDirection : this.curlDirection;
    this.emulationPainter.draw(this.curlContext, this.curlFront, this.curlBack,
      this.viewW(), this.viewH(), this.turnProgress(), direction, this.curlRegion,
      this.curlDualPage, this.viewW() / 2, this.viewW() / 2, 1 / this.getUIContext().vp2px(1), this.paperColor,
      this.darkMode);
    if (this.curlDualPage && this.curlStationary) {
      // 绘制器先清空画布并画折页，再把静止半页放到纸背下面，底层其余部分显示目标页。
      const stationaryX = direction > 0 ? 0 : this.viewW() / 2;
      this.curlContext.save();
      this.curlContext.globalCompositeOperation = 'destination-over';
      this.curlContext.drawImage(this.curlStationary, stationaryX, 0, this.viewW() / 2, this.viewH());
      this.curlContext.fillStyle = this.paperColor;
      this.curlContext.fillRect(stationaryX, 0, this.viewW() / 2, this.viewH());
      this.curlContext.restore();
    }
  }

  private cancelAnimation(): void {
    this.animationSerial++;
    clearTimeout(this.animationWatchdog);
    const animator = this.turnAnimator;
    this.turnAnimator = null;
    if (animator) animator.cancel();
  }

  private async animateOffset(target: number, onFinish: () => void): Promise<void> {
    this.cancelAnimation();
    const serial = this.animationSerial;
    this.animating = true;
    if (this.animationType !== ReaderPageTurnAnimation.NONE) {
      await this.prepareCurl(this.dragDirection(target || this.dragOffset));
    }
    if (serial !== this.animationSerial) return;
    const finish = (): void => {
      if (serial !== this.animationSerial) return;
      this.cancelAnimation();
      this.dragOffset = target;
      onFinish();
    };
    if (this.animationType === ReaderPageTurnAnimation.NONE || (this.usesCurl() && !this.curlReady)) {
      finish();
      return;
    }
    let duration = this.usesCurl() ? 320 : 240;
    let easing = 'ease-out';
    if (this.animationType === ReaderPageTurnAnimation.THREE_D) {
      if (target === 0) {
        duration = Math.max(80, Math.min(180, Math.round(180 * this.turnProgress())));
        easing = 'cubic-bezier(0.65, 0, 0.35, 1)';
      } else {
        const released = this.emulationPainter.flatRemainingFraction(
          this.curlDualPage ? this.viewW() / 2 : this.viewW(), this.curlDualPage ? this.viewW() / 2 : 0);
        const fraction = released >= 0 ? released : 1 - this.turnProgress();
        duration = Math.max(180, Math.round(400 * Math.pow(Math.max(0, fraction), 0.6)));
        easing = 'cubic-bezier(0.3, 0.4, 0.7, 1)';
      }
    } else if (this.usesLift()) {
      const left = Math.abs(target - this.dragOffset) / this.viewW();
      const fromRest = target !== 0 && left > 0.98;
      duration = fromRest ? ReaderLiftTurnGeometry.DURATION : ReaderLiftTurnGeometry.releaseDuration(left);
      easing = fromRest ? ReaderLiftTurnGeometry.TAP_EASING : ReaderLiftTurnGeometry.RELEASE_EASING;
    } else if (this.usesRipple()) {
      duration = ReaderRippleTurnGeometry.releaseDuration(Math.abs(target - this.dragOffset) / this.viewW());
      easing = target === 0 ? ReaderRippleTurnGeometry.CANCEL_EASING : ReaderRippleTurnGeometry.TAP_EASING;
    }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: duration, easing: easing, delay: 0, fill: 'forwards',
        direction: 'normal', iterations: 1, begin: this.dragOffset, end: target
      });
      this.turnAnimator = animator;
      applyReaderTurnFrameRate(animator);
      animator.onFrame = (offset: number): void => {
        if (serial !== this.animationSerial) return;
        this.dragOffset = offset;
      };
      animator.onFinish = finish;
      this.animationWatchdog = setTimeout(finish, duration + 100);
      animator.play();
    } catch (error) {
      console.warn('漫画翻页动画失败:', error);
      finish();
    }
  }

  /** 翻到 direction 方向时当前跨页要移到的位置。 */
  private turnOffset(direction: number): number {
    return (this.rightToLeft ? direction : -direction) * this.viewW();
  }

  /** 手指横向位移对应的阅读方向：左→右模式向左拖是下一页，右→左模式相反。 */
  private dragDirection(offsetX: number): number {
    if (offsetX === 0) return 0;
    const leftward = offsetX < 0;
    return this.rightToLeft ? (leftward ? -1 : 1) : (leftward ? 1 : -1);
  }

  private hasChapter(direction: number): boolean {
    return direction > 0 ? !!this.nextChapterTitle : !!this.prevChapterTitle;
  }

  private turn(direction: number): void {
    if (this.animating || this.pages.length === 0 || direction === 0) return;
    const target = this.spreadIndex + direction;
    if (target < 0 || target >= this.spreadCount()) {
      if (this.hasNeighbor(direction)) {
        this.applyZoom(1, 0, 0);
        this.animateCross(direction);
      } else {
        this.onBoundary(direction);
      }
      return;
    }
    this.applyZoom(1, 0, 0);
    this.animateTurn(direction);
  }

  /** 翻进预先装好的相邻章节后停住，等阅读页发布新章（onLayoutChanged）或取消（cancelCross）。 */
  private animateCross(direction: number): void {
    ReaderHaptics.pageTurned(ReaderInputKind.COMIC, true);
    this.animateOffset(this.turnOffset(direction), (): void => {
      this.onCrossChapter(direction);
    });
  }

  private animateTurn(direction: number): void {
    ReaderHaptics.pageTurned(ReaderInputKind.COMIC, false);
    this.animateOffset(this.turnOffset(direction), (): void => this.finishTurn(direction));
  }

  private finishTurn(direction: number): void {
    // 先换当前序号再归零位移：相邻格按新序号重新定位后恰好落在动画终点，不会闪动。
    this.clearCurl();
    this.spreadIndex = Math.max(0, Math.min(this.spreadCount() - 1, this.spreadIndex + direction));
    this.dragOffset = 0;
    this.animating = false;
    this.onPageChanged(this.spreadIndex * this.spreadSize());
  }

  private settleBack(): void {
    if (this.dragOffset === 0 || (this.usesCurl() && !this.curlReady)) {
      // 尚未显示卷页时取消手势，直接丢弃待完成截图，不再等待截图后补播回弹。
      this.cancelAnimation();
      this.clearCurl();
      this.dragOffset = 0;
      this.animating = false;
      return;
    }
    this.animateOffset(0, (): void => {
      this.clearCurl();
      this.animating = false;
    });
  }

  private zoomed(): boolean {
    return this.zoomScale > 1.001;
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  private applyZoom(scale: number, x: number, y: number): void {
    let nextScale = this.clamp(scale, 1, ReaderComicPagedView.MAX_ZOOM);
    if (nextScale <= 1.001) nextScale = 1;
    const boundX = (nextScale - 1) * this.viewW() / 2;
    const boundY = (nextScale - 1) * this.viewH() / 2;
    this.zoomScale = nextScale;
    this.zoomX = this.clamp(x, -boundX, boundX);
    this.zoomY = this.clamp(y, -boundY, boundY);
  }

  /** 把缩放前位于 origin 的点放到 focus 处，同时从 base 状态缩放到 nextScale。 */
  private zoomAround(focusX: number, focusY: number, originX: number, originY: number, baseScale: number,
    baseX: number, baseY: number, nextScale: number): void {
    const scale = this.clamp(nextScale, 1, ReaderComicPagedView.MAX_ZOOM);
    const ratio = scale / Math.max(0.001, baseScale);
    const centerX = this.viewW() / 2;
    const centerY = this.viewH() / 2;
    this.applyZoom(scale, focusX - centerX - ratio * (originX - centerX - baseX),
      focusY - centerY - ratio * (originY - centerY - baseY));
  }

  private tapPoint(event: GestureEvent): number[] {
    const finger = event.fingerList && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    return finger ? [finger.localX, finger.localY] : [this.viewW() / 2, this.viewH() / 2];
  }

  private retryKey(pageIndex: number): string {
    return `${this.chapterIndex}_${pageIndex}`;
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) this.colorSession?.touch(true);
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.colorSession?.touch(false);
    if (event.type === TouchType.Down && event.touches.length <= 1) this.touchDragged = false;
    // 隔空滑动：上滑下一页，下滑上一页；放大后竖滑是挪画面，不翻页。
    const airTurn = this.airSwipe.observe(event, !this.zoomed() && !this.pinching);
    if (airTurn !== 0) {
      this.touchDragged = true;
      this.emulationPainter.clearCorner();
      this.turn(airTurn);
    }
  }

  private handleDoubleTap(event: GestureEvent): void {
    if (this.touchDragged || this.animating) return;
    if (this.zoomed()) {
      animateTo({ duration: 220, curve: Curve.Friction }, () => this.applyZoom(1, 0, 0));
      return;
    }
    const point = this.tapPoint(event);
    animateTo({ duration: 220, curve: Curve.Friction }, () => {
      this.zoomAround(point[0], point[1], point[0], point[1], 1, 0, 0, ReaderComicPagedView.DOUBLE_TAP_ZOOM);
    });
  }

  /** 预加载范围里还在渐进加载的图片：登记为屏幕附近，先于本章其余图片处理。 */
  private prefetchPendingRaws(): string[] {
    return this.prefetchMarkerSources().map((source: string): string => ReaderImageMarker.pendingRaw(source))
      .filter((raw: string): boolean => !!raw);
  }

  private prefetchMarkerSources(): string[] {
    const result: string[] = [];
    const first = (this.spreadIndex + 2) * this.spreadSize();
    // 本话剩下的页不够时接着预取下一话（第一个跨页已在相邻格里显示，从它之后开始）。
    const nextStart = this.spreadSize();
    const total = this.pages.length + Math.max(0, this.nextChapterPages.length - nextStart);
    // 固定的小窗口只提升附近图片的调度优先级，不决定整话缓存范围。
    for (let page = first; page < Math.min(total, first + 5); page++) {
      const text = (page < this.pages.length ? this.pages[page] :
        this.nextChapterPages[nextStart + page - this.pages.length] || '').trim();
      if (!LocalBookService.isEpubImageMarker(text)) continue;
      result.push(ReaderImageMarker.parse(text).source);
    }
    return result;
  }

  private handleLongPress(event: GestureEvent): void {
    if (this.pinching || this.animating) return;
    this.touchDragged = true;
    const point = this.tapPoint(event);
    const centerX = this.viewW() / 2;
    const slotX = centerX + (point[0] - centerX - this.zoomX) / this.zoomScale;
    const pages = this.spreadPages(this.spreadIndex);
    if (pages.length === 0) return;
    const boxWidth = this.viewW() / pages.length;
    const pageIndex = pages[Math.max(0, Math.min(pages.length - 1, Math.floor(slotX / boxWidth)))];
    const text = (this.pages[pageIndex] || '').trim();
    if (!LocalBookService.isEpubImageMarker(text)) return;
    const key = this.retryKey(pageIndex);
    this.onImageLongPress(ReaderImageMarker.parse(text).source, (): void => this.retryRegistry.reload(key),
      ReaderComicImageItem.snapshotId(key));
  }

  private handleSingleTap(event: GestureEvent): void {
    if (this.touchDragged || this.animating) return;
    const point = this.tapPoint(event);
    // 失败提示被交互层盖住：点中某页居中的提示文字才重试，其余位置交给阅读页翻页或呼出菜单。
    const centerX = this.viewW() / 2;
    const centerY = this.viewH() / 2;
    const slotX = centerX + (point[0] - centerX - this.zoomX) / this.zoomScale;
    const slotY = centerY + (point[1] - centerY - this.zoomY) / this.zoomScale;
    const pages = this.spreadPages(this.spreadIndex);
    if (pages.length > 0 && Math.abs(slotY - centerY) <= 44) {
      const boxWidth = this.viewW() / pages.length;
      const column = Math.max(0, Math.min(pages.length - 1, Math.floor(slotX / boxWidth)));
      const nearHint = Math.abs(slotX - (column + 0.5) * boxWidth) <= boxWidth * 0.35;
      if (nearHint && this.retryRegistry.retry(this.retryKey(pages[column]))) return;
    }
    this.noteRipplePress(point[0], point[1]);
    this.onTap(point[0], point[1], this.viewW(), this.viewH());
  }

  private handlePinchStart(event: GestureEvent): void {
    if (this.animating) return;
    this.pinching = true;
    this.touchDragged = true;
    this.panResync = true;
    if (this.dragOffset !== 0) {
      this.clearCurl();
      this.dragOffset = 0;
    }
    this.zoomPanActive = true;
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
    if (this.zoomScale < 1.05) {
      animateTo({ duration: 200, curve: Curve.Friction }, () => this.applyZoom(1, 0, 0));
    }
  }

  private handlePanStart(event?: GestureEvent): void {
    this.touchDragged = true;
    this.panLastX = 0;
    this.panLastY = 0;
    this.panResync = false;
    this.zoomPanActive = this.zoomed() || this.pinching;
    if (event && !this.animating && !this.zoomPanActive) {
      // 手势认出来时手指已经走了一小段，退回按下的地方。
      const point = this.tapPoint(event);
      this.noteRipplePress(point[0] - event.offsetX, point[1] - event.offsetY);
    }
    if (!this.animating && !this.zoomPanActive && this.animationType === ReaderPageTurnAnimation.THREE_D) {
      this.emulationPainter.clearCorner();
      const y = event ? this.tapPoint(event)[1] : this.viewH();
      this.curlRegion = y < this.viewH() / 3 ? ReaderEmulationFlipRegion.TOP :
        (y > this.viewH() * 2 / 3 ? ReaderEmulationFlipRegion.BOTTOM : ReaderEmulationFlipRegion.MIDDLE);
      if (event) this.updateCurlFinger(event);
    }
  }

  private updateCurlFinger(event: GestureEvent): void {
    const finger = firstGestureFinger(event);
    if (this.animationType !== ReaderPageTurnAnimation.THREE_D || !finger) return;
    this.emulationPainter.dragCorner(finger.localX, finger.localY);
  }

  private handlePanUpdate(event: GestureEvent): void {
    if (this.animating) return;
    // 还可能是隔空滑动：抬手时由 handleTouch 翻页，先不跟手。
    if (!this.zoomPanActive && this.dragOffset === 0 && this.airSwipe.pending(event.offsetX)) return;
    if (!this.zoomPanActive) {
      // 本章首尾外没有章节可去时加阻尼，提示卡只露出一部分。
      const direction = this.dragDirection(event.offsetX);
      const target = this.spreadIndex + direction;
      const outside = target < 0 || target >= this.spreadCount();
      this.prepareCurl(direction);
      this.updateCurlFinger(event);
      const offset = this.clamp(outside && !this.hasChapter(direction) ? event.offsetX * 0.3 : event.offsetX,
        -this.viewW(), this.viewW());
      this.dragTravel = offset;
      this.dragOffset = this.usesLift() ? this.liftDragOffset(offset, direction) :
        (this.usesRipple() ? this.rippleDragOffset(offset, direction) : offset);
      return;
    }
    if (this.pinching || this.panResync) {
      this.panLastX = event.offsetX;
      this.panLastY = event.offsetY;
      this.panResync = this.pinching;
      return;
    }
    const boundX = (this.zoomScale - 1) * this.viewW() / 2;
    const boundY = (this.zoomScale - 1) * this.viewH() / 2;
    this.zoomX = this.clamp(this.zoomX + event.offsetX - this.panLastX, -boundX, boundX);
    this.zoomY = this.clamp(this.zoomY + event.offsetY - this.panLastY, -boundY, boundY);
    this.panLastX = event.offsetX;
    this.panLastY = event.offsetY;
  }

  /** 「升起」跟手：换算成让抬起的那条边跟着手指走的进度，再按翻页距离表示。 */
  private liftDragOffset(offset: number, direction: number): number {
    const progress = ReaderLiftTurnGeometry.progressForDrag(this.viewW(), this.viewH(), false,
      Math.abs(offset) / this.viewW(), direction < 0);
    return Math.sign(offset) * this.viewW() * (direction < 0 ? 1 - progress : progress);
  }

  /** 「水波」跟手：圈边停在离按下处与手指走过的距离一样远的地方，再按翻页距离表示。 */
  private rippleDragOffset(offset: number, direction: number): number {
    const origin = this.rippleTurnOrigin(direction);
    return Math.sign(offset) * this.viewW() * ReaderRippleTurnGeometry.progressForDrag(offset,
      ReaderRippleTurnGeometry.reach(this.viewW(), this.viewH(), origin.x, origin.y));
  }

  private handlePanEnd(event: GestureEvent): void {
    const zoomPan = this.zoomPanActive;
    this.zoomPanActive = false;
    if (zoomPan || this.animating) return;
    this.emulationPainter.releaseCorner();
    // 升起、水波时 dragOffset 是换算过的进度，翻不翻仍按手指走了多远判断。
    const offset = (this.usesLift() || this.usesRipple()) && this.dragOffset !== 0 ? this.dragTravel : this.dragOffset;
    const direction = this.dragDirection(offset);
    const flung = Math.abs(event.velocityX) > 500 && Math.sign(event.velocityX) === Math.sign(offset);
    if (direction === 0 || (Math.abs(offset) < this.viewW() * 0.18 && !flung)) {
      this.settleBack();
      return;
    }
    const target = this.spreadIndex + direction;
    if (target >= 0 && target < this.spreadCount()) {
      this.animateTurn(direction);
      return;
    }
    if (this.hasNeighbor(direction)) {
      this.animateCross(direction);
      return;
    }
    this.settleBack();
    if (this.hasChapter(direction)) this.onBoundary(direction);
  }

  private handlePanCancel(): void {
    const zoomPan = this.zoomPanActive;
    this.zoomPanActive = false;
    if (!zoomPan && !this.animating) {
      this.emulationPainter.releaseCorner();
      this.settleBack();
    }
  }

  /**
   * 按值 @Builder 只接收固定的章节、页号和跨页页数；图片来源和尺寸从当前状态读取。
   * 避免跨章后仍引用旧分页，也避免书架共享转场的小尺寸一直留在已建好的格子里。
   */
  @Builder
  pageView(chapterIndex: number, pageIndex: number, spreadPages: number) {
    if (LocalBookService.isEpubImageMarker((this.chapterPages(chapterIndex)[pageIndex] || '').trim())) {
      ReaderComicImageItem({
        marker: (this.chapterPages(chapterIndex)[pageIndex] || '').trim(),
        colorSession: this.colorSession,
        viewWidth: this.viewW() / spreadPages,
        viewHeight: this.viewH(),
        boxWidth: this.viewW() / spreadPages,
        boxHeight: this.viewH(),
        pageLabel: `${pageIndex + 1}`,
        hintColor: this.hintColor,
        retryKey: `${chapterIndex}_${pageIndex}`,
        superResolution: this.superResolution,
        textConvert: this.textConvert,
        trimMode: this.trimMode,
        trimPartner: this.spreadPartnerMarker(chapterIndex, pageIndex, spreadPages),
        retryRegistry: this.retryRegistry,
        processing: this.processing,
        onDenied: (): void => this.onImageDenied(chapterIndex)
      })
    } else {
      Text(LocalBookService.stripEpubImageMarkers(this.chapterPages(chapterIndex)[pageIndex] || '').trim())
        .fontSize(AppFontSize.BODY_LARGE)
        .lineHeight(AppFontSize.BODY_LARGE * 1.7)
        .fontColor(this.textColor)
        .width(this.viewW() / spreadPages)
        .height(this.viewH())
        .padding({ left: AppSpacing.XXXL, right: AppSpacing.XXXL, top: 56, bottom: 56 })
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }

  @Builder
  boundaryCard(direction: number) {
    Column({ space: AppSpacing.LG }) {
      Text(direction > 0 ? '本话完' : '本话开头')
        .fontSize(AppFontSize.TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor)
      if (this.hasChapter(direction)) {
        Text(direction > 0 ? '继续翻页进入下一话' : '继续翻页回到上一话')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.hintColor)
        Text(direction > 0 ? this.nextChapterTitle : this.prevChapterTitle)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.textColor)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
      } else {
        Text(direction > 0 ? '已经是最后一话' : '已经是第一话')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.hintColor)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 40, right: 40 })
    .justifyContent(FlexAlign.Center)
  }

  /** 推页：左侧那格随被盖住的比例蒙一层纱，右侧那格在左边缘向外投阴影。 */
  @Builder
  pushShade(spread: number) {
    if (this.slotX(spread) < 0) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.darkMode ? Color.Black : Color.White)
        .opacity(PUSH_SHADE_MAX_OPACITY * Math.min(1, -this.slotX(spread) / this.viewW()))
        .hitTestBehavior(HitTestMode.None)
    } else if (this.slotX(spread) > 0) {
      Column()
        .width(PUSH_SHADOW_SIZE)
        .height('100%')
        .position({ x: -PUSH_SHADOW_SIZE, y: 0 })
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#00000000', 0], [this.darkMode ? '#66000000' : '#2E000000', 1]]
        })
        .opacity(Math.min(1, (this.viewW() - this.slotX(spread)) / PUSH_SHADOW_SIZE))
        .hitTestBehavior(HitTestMode.None)
    }
  }

  /** 揭页：跟着手指走的那格在边缘外侧投一道柔和阴影，落在下面那格上；边缘内侧画一根极细的纸边。 */
  @Builder
  revealShadow(spread: number) {
    if (spread - this.spreadIndex === this.revealMovingSlot() && this.slotX(spread) !== 0) {
      Column()
        .width(ReaderPageTurnAnimation.REVEAL_SHADOW_SIZE)
        .height('100%')
        .position({ x: this.rightToLeft ? -ReaderPageTurnAnimation.REVEAL_SHADOW_SIZE : this.viewW(), y: 0 })
        .linearGradient({
          direction: this.rightToLeft ? GradientDirection.Left : GradientDirection.Right,
          colors: ReaderPageTurnAnimation.revealShadowColors(this.darkMode)
        })
        .opacity(ReaderPageTurnAnimation.revealShadowOpacity(this.revealShadowEdge(spread), this.viewW()))
        .hitTestBehavior(HitTestMode.None)
      Column()
        .width(REVEAL_EDGE_LINE)
        .height('100%')
        .position({ x: this.rightToLeft ? 0 : this.viewW() - REVEAL_EDGE_LINE, y: 0 })
        .backgroundColor(ReaderPageTurnAnimation.revealEdgeColor(this.darkMode))
        .opacity(ReaderPageTurnAnimation.revealShadowOpacity(this.revealShadowEdge(spread), this.viewW()))
        .hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  slot(chapterIndex: number, spread: number) {
    Stack() {
      Stack() {
        if (this.chapterPages(chapterIndex).length > 0) {
          Row() {
            ForEach(this.chapterSpreadPages(chapterIndex, spread), (pageIndex: number) => {
              this.pageView(chapterIndex, pageIndex, this.chapterSpreadPages(chapterIndex, spread).length)
            }, (pageIndex: number) => `${pageIndex}_${this.chapterSpreadPages(chapterIndex, spread).length}`)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          this.boundaryCard(chapterIndex < this.chapterIndex ? -1 : 1)
        }
      }
      .width(this.viewW())
      .height(this.viewH())
      .backgroundColor(this.surfaceColor)
      .id(this.snapshotId(this.relativeSpread(chapterIndex, spread)))
      // 双页中缝：漫画整屏铺满，中缝从屏幕顶端贯穿到底；放在截图节点外，翻页纹理自己画中缝，不会叠两道。
      if (this.chapterSpreadPages(chapterIndex, spread).length === 2) {
        ReaderSpreadSpine({ dark: this.darkMode })
          .height(this.viewH())
      }
      if (this.animationType === ReaderPageTurnAnimation.PUSH) {
        this.pushShade(this.relativeSpread(chapterIndex, spread))
      }
      if (this.animationType === ReaderPageTurnAnimation.REVEAL) {
        this.revealShadow(this.relativeSpread(chapterIndex, spread))
      }
    }
    .width(this.viewW())
    .height(this.viewH())
    .position({ x: this.slotX(this.relativeSpread(chapterIndex, spread)), y: 0 })
    .opacity(this.slotOpacity(this.relativeSpread(chapterIndex, spread)))
    .zIndex(this.slotZIndex(this.relativeSpread(chapterIndex, spread)))
    .scale(chapterIndex === this.chapterIndex && spread === this.spreadIndex ?
      { x: this.zoomScale, y: this.zoomScale } : { x: 1, y: 1 })
    .translate(chapterIndex === this.chapterIndex && spread === this.spreadIndex ?
      { x: this.zoomX, y: this.zoomY } : { x: 0, y: 0 })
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
              .onActionStart((event: GestureEvent) => this.handlePanStart(event))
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
              .onActionStart((event: GestureEvent) => this.handlePanStart(event))
              .onActionUpdate((event: GestureEvent) => this.handlePanUpdate(event))
              .onActionEnd((event: GestureEvent) => this.handlePanEnd(event))
              .onActionCancel(() => this.handlePanCancel())
          )
        )
    }
  }

  build() {
    Stack() {
      Stack() {
        ForEach([this.spreadIndex - 1, this.spreadIndex, this.spreadIndex + 1], (spread: number) => {
          this.slot(this.slotChapter(spread), this.slotSpreadIndex(spread))
        }, (spread: number) => this.slotKey(spread))
        if (this.usesLift()) {
          NodeContainer(this.liftStage.controller)
            .width(this.viewW())
            .height(this.viewH())
            .position({ x: 0, y: 0 })
            .opacity(this.curlReady ? 1 : 0)
            .zIndex(3)
            .hitTestBehavior(HitTestMode.None)
        }
        if (this.usesRipple()) {
          Stack() {
            ContentSlot(this.rippleStage.content)
          }
          .width(this.viewW())
          .height(this.viewH())
          .position({ x: 0, y: 0 })
          .opacity(this.curlReady ? 1 : 0)
          .zIndex(3)
          .hitTestBehavior(HitTestMode.None)
        }
        Canvas(this.curlContext)
          .width(this.viewW())
          .height(this.viewH())
          .position({ x: 0, y: 0 })
          .opacity(this.curlReady ? 1 : 0)
          .zIndex(3)
          .hitTestBehavior(HitTestMode.None)
          .onReady(() => {
            this.canvasReady = true;
            this.drawCurl();
          })
      }
      .width('100%')
      .height('100%')
      .opacity(this.transitionOpacity)

      ForEach(this.prefetchPendingRaws(), (raw: string) => {
        ReaderPendingImageHint({ raw: raw })
      }, (raw: string) => raw)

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
        this.interactionLayer(this.doubleTapZoom)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.surfaceColor)
    .clip(true)
  }
}
