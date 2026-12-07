import { FrameCallback } from '@kit.ArkUI';
import { CoverDimSettings } from '../../utils/CoverDimSettings';
import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { ThemeImageSlots } from '../../theme/ThemePackRegistry';
import { ThemeImageCrop } from '../../theme/share/ThemePackageFormat';
import { ThemeCroppedImage } from '../theme/ThemeCroppedImage';
import { SharedImageBitmaps } from '../../utils/SharedImageBitmaps';
import image from '@ohos.multimedia.image';

/** 书架点开书时交给阅读页的封面外观与位置，只在进程内经 AppStorage 传递。 */
export interface ShelfOpeningCover {
  bookUrl: string;
  /** 空串表示没有封面，用纯色加首字代替。 */
  cover: ResourceStr;
  /** 主题书框，没有时为空串。 */
  frame: ResourceStr;
  color: string;
  initial: string;
  /** 书架封面在窗口里的位置与尺寸（vp），连同当时的窗口尺寸；宽或高为 0 表示没量到。 */
  boundsX: number;
  boundsY: number;
  boundsWidth: number;
  boundsHeight: number;
  windowWidth: number;
  windowHeight: number;
  /** 书架上这枚封面按 ImageFit.Cover 裁切显示（否则是拉伸铺满）。 */
  cropImage: boolean;
  /** 主题自带的书籍封面（不一定有书框）：深色模式调暗封面时不调暗，和书架一致。 */
  themeCover: boolean;
  /**
   * 书架上这本书是侧转、斜靠的立体书时：bounds 是封面投影后实际占的那块（宽是侧转后变窄的宽度），斜靠的书这块还绕
   * 自己的左上角转了 lean 度（顺时针为正），boundsX/boundsY 是转过之后左上角的位置。整页缩到这块并转同样的角度。
   */
  lean?: number;
  /** 立体书封面侧转前的宽高比：封面图按它裁切后再随 bounds 压窄，与书架上一致。没有时按 bounds 的比例。 */
  coverAspect?: number;
  /**
   * 书架上是侧转的立体书（陪伴书架错落摆放）。整页只能按矩形缩放，转不出侧转的透视，所以开书时由透明变实、关书落地前
   * 淡出，交给垫在后面的书架图里那本立体书，免得侧转角在一帧里消失或出现。
   */
  turned?: boolean;
  /**
   * 书架上这枚封面没有底色（平铺布局关了“显示书籍边框”）：翻开时不垫底色；透明底的封面（主题封面，
   * 或没确认是不透明的图）还不画书脊折痕、转动时不压暗。
   */
  frameless?: boolean;
}

/** 整页缩到封面时要转的角度：立着或平放的书为 0。 */
export function shelfCoverLean(cover: ShelfOpeningCover | null): number {
  return cover && cover.lean ? cover.lean : 0;
}

/** 书架上是侧转的立体书：开书淡入、关书淡出（见 ShelfOpeningCover.turned）。 */
export function shelfCoverTurned(cover: ShelfOpeningCover | null): boolean {
  return !!cover && cover.turned === true;
}

/**
 * 书架上没有底色、封面图又可能是透明底的（见 ShelfOpeningCover.frameless）：只有图案，没有一整块书皮，镂空处
 * 看得见封面后面。主题封面按透明底算；其它封面要等后台解好的位图确认不带透明通道才算整块书皮。
 */
export function shelfCoverSeeThrough(cover: ShelfOpeningCover | null): boolean {
  if (!cover || !cover.frameless || !cover.cover) return false;
  return cover.themeCover || !SharedImageBitmaps.knownOpaque(cover.cover);
}

/**
 * 透明底封面缩回书架时，镂空处先后露出的正文和页底分两段淡掉，落地前只剩封面图案、露出垫着的书架图：
 * 正文在缩小的前半段淡出；页底要垫在合拢中的封面下面当书页，等封面基本合上（200ms 时还差约 22°）再淡。
 * 缩回曲线前快后慢（LinearOutSlowIn 在 275ms 已走完 87%），页底不能拖到落地后才淡：带花边背景图的主题
 * 会看见整页边框围着封面停一下再消失。淡得更早又会露出封面还没合上、底下书页已经没了。
 */
export const SHELF_SEE_THROUGH_TEXT_FADE: number = 250;
export const SHELF_SEE_THROUGH_BACK_DELAY: number = 200;
export const SHELF_SEE_THROUGH_BACK_FADE: number = 150;

/** 侧转立体书开书时整页由透明变实的时长，在放大的开头。 */
export const SHELF_TURNED_FADE_IN: number = 90;
/** 侧转立体书关书时整页淡出的时长，在缩回的末尾。 */
export const SHELF_TURNED_FADE_OUT: number = 140;

/** 封面图排版用的宽高比：立体书用侧转前的比例，其余用量到的 bounds。 */
export function shelfCoverBoxAspect(cover: ShelfOpeningCover | null): number {
  if (!cover) return 0;
  if (cover.coverAspect && cover.coverAspect > 0) return cover.coverAspect;
  return cover.boundsWidth > 0 && cover.boundsHeight > 0 ? cover.boundsWidth / cover.boundsHeight : 0;
}

/** 整页缩到这枚封面时封面图要还原的裁切比例：书架裁切显示时为封面宽高比，拉伸铺满时为 0。 */
export function shelfCoverCropAspect(cover: ShelfOpeningCover | null): number {
  return cover && cover.cropImage ? shelfCoverBoxAspect(cover) : 0;
}

export const SHELF_OPENING_COVER_KEY: string = 'shelfOpeningCover';

/** 翻开后的角度：转到侧面，同时横向缩成书脊，整个过程封面一直贴着书页左边。 */
export const SHELF_COVER_OPEN_ANGLE: number = -90;

/** 打开动画与返回共享转场的时长。 */
export const SHELF_COVER_OPEN_DURATION: number = 500;

/**
 * 放大与缩回用减速曲线：一起步就有明显位移，手指抬起后马上看到书在动。
 * 之前的 EaseInOut 头 100ms 几乎不动，叠加建页面的几十毫秒，看起来像点了没反应。
 */
export const SHELF_COVER_MOTION_CURVE: Curve = Curve.LinearOutSlowIn;

export const SHELF_COVER_CLOSE_DURATION: number = 320;
export const SHELF_COVER_FRAME_RATE: ExpectedFrameRateRange = { min: 60, max: 120, expected: 120 };
/** 仅延后书架刷新，不拦截进度落库；时间戳自动过期，异常退出也不会锁住书架。 */
export const SHELF_BOOK_MOTION_UNTIL_KEY: string = 'shelfBookMotionUntil';
export const SHELF_BOOK_MOTION_SETTLE: number = 60;

/**
 * 自己缩回书架时要摘掉阅读页的共享转场 id。挂过 id 的节点再改成空串不会生效，返回时仍和书架封面配对，
 * 已缩到封面大小的整页又按自身缩放平移飞一次（落在封面坐标两倍处缩没），所以换成一个书架上不存在的 id。
 */
export function detachedShelfSharedCoverId(sharedCoverId: string): string {
  return sharedCoverId ? `${sharedCoverId}#detached` : '';
}

/**
 * 普通阅读页等首页正文排好、画出后的下一个 vsync 才开始放大（见 ReadBook.startShelfOpening）：排版的重活若落在动画中间
 * 会顿一下、文字也是中途才出现。正文迟迟没好（进程内第一次开书、预处理还没缓存）最多等这么久。再开同一本书通常 60ms 左右就绪。
 */
export const SHELF_COVER_OPEN_START_CAP: number = 250;

/** 书架点开书时交给阅读页的首页整张截图（image.PixelMap），阅读页放大期间垫在整页后面，由阅读页取走并释放。 */
export const SHELF_OPENING_BACKDROP_KEY: string = 'shelfOpeningBackdrop';

/**
 * 书架点开书时交给阅读页的"上次关书那一页"的图（image.PixelMap，归 ReaderOpenSnapshotStore 所有，页面不释放），
 * 另以 `${KEY}Meta` 存 "bookUrl\nidentity"。阅读页第一帧就把它盖在正文位置、立刻开始翻开，正文排好后撤掉。
 */
export const SHELF_OPENING_PAGE_SNAPSHOT_KEY: string = 'shelfOpeningPageSnapshot';

/** 下一帧渲染完且有空闲时回调。 */
export class ShelfOpeningIdleStarter extends FrameCallback {
  private start: () => void;

  constructor(start: () => void) {
    super();
    this.start = start;
  }

  onIdle(_timeLeftInNano: number): void {
    this.start();
  }
}

/**
 * 下一个 vsync 一到就回调，不等主线程空闲。阅读页根节点 onAppear 时首帧还在建，这时登记，回调到来时首帧已经交给
 * 渲染线程，动画从第二帧起步，既不会被首帧的重活吃掉一截，也不用等章节排版让出主线程。
 */
export class ShelfOpeningFrameStarter extends FrameCallback {
  private start: () => void;

  constructor(start: () => void) {
    super();
    this.start = start;
  }

  onFrame(_frameTimeInNano: number): void {
    this.start();
  }
}

/**
 * 叠在阅读页最上层的封面。打开时阅读页整页从书架封面的位置放大（只做缩放，不重新排版），
 * 这一层同时沿左侧书脊翻开，翻开的过程中就能看到下面的正文；返回时先合上，再由共享转场缩回书架。
 */
@Component
export struct ReaderShelfCoverOpening {
  @Prop angle: number = 0;
  @Prop shade: number = 0;
  /** 横向缩放，以书脊为轴：和转角一起收到 0，翻开时不必再淡出。 */
  @Prop scaleX: number = 1;
  /**
   * 打开时整页按封面比例非等比缩放，封面图拉伸铺满，缩放后正好还原书架上的样子；
   * 返回时整页是满屏，改用裁切铺满，避免封面被拉长。
   */
  @Prop fillImage: boolean = false;
  /**
   * 书框是 SVG，返回的共享转场里不跟着整页缩放，而是按书架封面的目标尺寸画在左上角，飞行全程多出一个小框。
   * 合上后、缩回书架前隐藏，到书架上由格子自己的书框接上。
   */
  @Prop showFrame: boolean = true;
  /**
   * 书架封面裁切显示时它的宽高比（见 shelfCoverCropAspect）。整页按封面比例非等比缩放，图若只是拉伸铺满，
   * 缩到格子里是整张图被压扁，和书架上裁掉两边的样子不一样，落地一换成书架就跳一下；这时把图按缩放前的
   * 坐标放大到“缩放后正好是裁切铺满”，超出部分裁掉。
   */
  @Prop cropAspect: number = 0;
  @State imageAspect: number = 0;
  /** 封面在后台解好时递增，改用共用位图（书架点书时已开始解，见 SharedImageBitmaps）。 */
  @StorageProp('sharedImageBitmapRevision') sharedBitmapRevision: number = 0;
  /** 这一层自己的尺寸（vp），量到之前用书架交来的窗口尺寸。 */
  @State layerWidth: number = 0;
  @State layerHeight: number = 0;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('bookshelfDarkCoverDim') darkCoverDim: boolean = false;
  @StorageProp('bookshelfDarkCoverDimLevel') darkCoverDimLevel: number = 20;
  cover: ShelfOpeningCover = {
    bookUrl: '', cover: '', frame: '', color: '#007DFF', initial: '书',
    boundsX: 0, boundsY: 0, boundsWidth: 0, boundsHeight: 0, windowWidth: 0, windowHeight: 0, cropImage: false,
    themeCover: false
  };

  /** 图宽高比与封面宽高比之比，大于 1 时图比封面宽、左右裁掉，小于 1 时上下裁掉；不需要裁切时为 1。 */
  croppedImageRatio(): number {
    const aspect = this.imageAspect > 0 ? this.imageAspect : this.bitmapAspect();
    if (!this.fillImage || this.cropAspect <= 0 || aspect <= 0) return 1;
    return aspect / this.cropAspect;
  }

  dimOpacity(): number {
    return CoverDimSettings.opacity(this.appDarkMode, this.darkCoverDim, this.darkCoverDimLevel);
  }

  /** 主题包动图封面取景时记下的显示区域。 */
  themeCrop(): ThemeImageCrop | null {
    return this.cover.themeCover ?
      ThemeAssetRegistry.imageCrop(ThemeImageSlots.COVER, this.cover.cover, this.appDarkMode) : null;
  }

  /** 书架上这枚封面的宽高比：整页非等比缩成封面时，区域按它排才和书架上一致。 */
  shelfCoverAspect(): number {
    return shelfCoverBoxAspect(this.cover);
  }

  /**
   * 书框按书架封面的比例排的那块高度（宽同这一层）。内置书框是不带 preserveAspectRatio 的 SVG，ImageFit.Fill
   * 拉不动它：直接铺满整屏时按自身比例居中，上下留空，整页再非等比缩成封面后书框又扁又偏。所以先按封面比例画，
   * 再纵向拉到整层，缩成封面时正好是书架上的样子。量不到时返回 0，退回铺满。
   */
  frameBoxHeight(): number {
    const width = this.layerWidth > 0 ? this.layerWidth : this.cover.windowWidth;
    const aspect = this.shelfCoverAspect();
    return width > 0 && aspect > 0 ? width / aspect : 0;
  }

  frameScaleY(): number {
    const height = this.layerHeight > 0 ? this.layerHeight : this.cover.windowHeight;
    const boxHeight = this.frameBoxHeight();
    return boxHeight > 0 && height > 0 ? height / boxHeight : 1;
  }

  /** 封面图交给 Image 的内容：后台解好了用共用位图，同一张图开书过程中不再在主线程解（含尺寸变化后的重解）。 */
  coverContent(): image.PixelMap | ResourceStr {
    if (this.sharedBitmapRevision < 0) return this.cover.cover;
    return SharedImageBitmaps.bitmap(this.cover.cover) ?? this.cover.cover;
  }

  /**
   * 没有底色、封面图又可能是透明底的：只有图案本身，没有一整块书皮。主题封面按透明底算；其它封面要等后台
   * 解好的位图确认不带透明通道才当成整块书皮——没确认前先不画折痕和压暗，晚几帧补上看不出来，反过来
   * 透明封面开头闪一块黑框很显眼。
   */
  bareCover(): boolean {
    // 读一下位图版本：后台解好、确认不透明后重新判断。
    return this.sharedBitmapRevision >= 0 && shelfCoverSeeThrough(this.cover);
  }

  /** 用位图显示时 onComplete 不一定回报尺寸，宽高比从共用位图取。 */
  bitmapAspect(): number {
    return this.sharedBitmapRevision >= 0 ? SharedImageBitmaps.aspect(this.cover.cover) : 0;
  }

  @Builder
  frameLayer() {
    if (this.frameBoxHeight() > 0) {
      Image(this.cover.frame)
        .width('100%')
        .height(this.frameBoxHeight())
        .position({ x: 0, y: 0 })
        .scale({ x: 1, y: this.frameScaleY(), centerX: 0, centerY: 0 })
        .objectFit(ImageFit.Fill)
        .syncLoad(true)
        .draggable(false)
        .visibility(this.showFrame ? Visibility.Visible : Visibility.Hidden)
    } else {
      Image(this.cover.frame)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Fill)
        .syncLoad(true)
        .draggable(false)
        .visibility(this.showFrame ? Visibility.Visible : Visibility.Hidden)
    }
  }

  build() {
    Stack() {
      if (this.cover.cover && this.themeCrop()) {
        ThemeCroppedImage({ src: this.cover.cover, crop: this.themeCrop() ?? new ThemeImageCrop(), syncLoad: true,
          boxAspect: this.shelfCoverAspect() })
          .width('100%')
          .height('100%')
      } else if (this.cover.cover) {
        Image(this.coverContent())
          .width('100%')
          .height('100%')
          .objectFit(this.fillImage ? ImageFit.Fill : ImageFit.Cover)
          .scale({ x: Math.max(1, this.croppedImageRatio()), y: Math.max(1, 1 / this.croppedImageRatio()) })
          // 同步解码：异步加载时首帧只有底色，书架格子上会先闪一块纯色再出封面。书架点书时已在后台解码（SharedImageBitmaps），
          // 多半赶在首次布局前换成位图；没赶上才在首帧里解。
          .syncLoad(true)
          .draggable(false)
          // 和书架上一样调暗，翻开与缩回时封面亮度不跳；主题封面不调暗。压在图片自己的颜色上，透明底的封面不多出深色底。
          .colorFilter(CoverDimSettings.filter(this.cover.themeCover ? 0 : this.dimOpacity()))
          .onComplete((event) => {
            if (event && event.width > 0 && event.height > 0) this.imageAspect = event.width / event.height;
          })
      } else {
        Column() {
          Text(this.cover.initial)
            .fontSize(96)
            .fontColor('#FFFFFF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.cover.color)
        // 首字色块不透明，调暗照旧盖一层。
        if (!this.cover.themeCover && this.dimOpacity() > 0) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#000000')
            .opacity(this.dimOpacity())
        }
      }
      if (this.cover.frame) {
        this.frameLayer()
      }
      // 书脊的折痕阴影；透明底的封面没有书皮，画上去只是一道脏印。
      if (!this.bareCover()) {
        Column()
          .width(18)
          .height('100%')
          .position({ x: 0, y: 0 })
          .linearGradient({ angle: 90, colors: [['#55000000', 0], ['#00000000', 1]] })
      }
      // 转向侧面时背光变暗；透明底的封面不压暗，否则转动时露出一块黑色方框。
      if (!this.bareCover()) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000')
          .opacity(this.shade)
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .onAreaChange((_old: Area, area: Area) => {
      this.layerWidth = Number(area.width);
      this.layerHeight = Number(area.height);
    })
    .backgroundColor(this.cover.color)
    // 用系统默认视距：真机上自定义视距几乎看不出透视，默认值下外边缘转向眼前时明显变高。
    .rotate({ x: 0, y: 1, z: 0, angle: this.angle, centerX: 0, centerY: '50%' })
    .scale({ x: this.scaleX, y: 1, centerX: 0, centerY: '50%' })
    .hitTestBehavior(HitTestMode.Block)
  }
}
