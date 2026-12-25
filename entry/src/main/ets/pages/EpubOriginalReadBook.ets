import { webview } from '@kit.ArkWeb';
import { HomeRoute } from '../utils/HomeRoute';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import image from '@ohos.multimedia.image';
import { window } from '@kit.ArkUI';
import { Book, BookChapter, Bookmark } from '@legado/sourceengine';
import { inputConsumer, KeyEvent as InputKeyEvent } from '../platform/KeyConsumer';
import { KeyCode, Action } from '../platform/InputKeys';
import { ReaderKeyboard, ReaderKeyboardSettings } from '../core/reader/ReaderKeyboard';
import { ReaderAirSwipe } from '../core/reader/ReaderAirSwipe';
import { ReaderKeyboardSettingsStore } from '../utils/ReaderKeyboardSettingsStore';
import { ReaderKeyboardFocus } from '../utils/ReaderKeyboardFocus';
import { ReaderKeyboardFocusAnchor } from '../components/reader/ReaderKeyboardFocusAnchor';
import { SmartControlKey } from '../utils/SmartControlKey';
import { appDb } from '../model/data/AppDatabase';
import { LocalBookService } from '../core/book/LocalBookService';
import { LocalParserProgress, LocalParserProgressHub } from '../core/book/LocalParserProgress';
import { EpubTargetChapter, LocalChapterContentLoader } from '../core/book/LocalChapterContentLoader';
import { EpubChapterPlanner, EpubChapterSegment } from '../core/book/EpubChapterPlanner';
import { EpubConvertResult, EpubHtmlConverter } from '../core/book/EpubHtmlConverter';
import { EpubNoteLink } from '../core/book/EpubNoteLink';
import { EpubOriginalDocument, EpubOriginalPiece } from '../core/book/EpubOriginalDocument';
import { EpubOriginalFont } from '../core/book/EpubOriginalFont';
import { ReaderFontHelper } from '../utils/ReaderFontHelper';
import { ReaderCustomFontData, ReaderCustomFontItem } from '../core/reader/ReaderSettingsModels';
import { EpubDuokanExtensions, EpubDuokanPackage } from '../core/book/EpubDuokanExtensions';
import { util } from '@kit.ArkTS';
import { EpubOriginalPosition, EpubOriginalSpot } from '../core/book/EpubOriginalPosition';
import {
  EpubFixedScriptConfig, EpubOriginalLayoutOptions, EpubOriginalMargins, EpubOriginalScript, EpubOriginalTarget
} from '../core/book/EpubOriginalScript';
import { ReaderImageMarker } from '../core/book/ReaderImageMarker';
import { ReaderNoteContent } from '../components/reader/ReaderNoteContent';
import { EpubOriginalControls } from '../components/reader/EpubOriginalControls';
import { ReaderTocPanel, ReaderTocPanelController } from '../components/reader/ReaderTocPanel';
import { PopupMenuAction } from '../components/common/PopupMenuAction';
import { ReaderLayoutElementSettingsPanel } from '../components/reader/ReaderLayoutElementSettingsPanel';
import { ReaderQuickJumpModel, ReaderQuickJumpTarget } from '../core/reader/ReaderQuickJumpModel';
import { ReaderBrightnessSession } from '../utils/ReaderBrightnessSession';
import { ReaderEyeCareFilter } from '../components/reader/ReaderEyeCareFilter';
import { ReaderEyeCare } from '../utils/ReaderEyeCare';
import { ReaderSettings, ReaderSettingsStore } from '../utils/ReaderSettingsStore';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppThemeModeStore } from '../utils/AppThemeModeStore';
import { AppColorModeApplier } from '../utils/AppColorModeApplier';
import { AppFontSize } from '../theme/AppFontSize';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { WideWindowSheet } from '../utils/WideWindowSheet';
import { ReaderProgressCheckpoint } from '../utils/ReaderProgressCheckpoint';
import { RecentReadShortcut } from '../utils/RecentReadShortcut';
import { ReaderOpenTrace } from '../utils/ReaderOpenTrace';
import { applyReaderSystemBars, syncDesktopTitleBar, syncSystemSafeAreas } from '../utils/SystemBars';
import { readStatsTracker } from '../core/stats/ReadStatsTracker';
import { CloudAutoSync } from '../account/CloudAutoSync';
import { CloudSyncCoordinator } from '../account/CloudSyncCoordinator';
import { waitShelfBookMotion } from '../utils/ShelfBookMotion';
import { RecentReadCardUpdater } from '../utils/RecentReadCardUpdater';
import { WebDavBookService } from '../webdav/WebDavBookService';
import {
  ReaderShelfCoverOpening, SHELF_COVER_OPEN_ANGLE, SHELF_COVER_OPEN_DURATION, SHELF_COVER_OPEN_START_CAP,
  SHELF_COVER_CLOSE_DURATION, SHELF_COVER_FRAME_RATE, SHELF_BOOK_MOTION_UNTIL_KEY, SHELF_BOOK_MOTION_SETTLE,
  detachedShelfSharedCoverId, shelfCoverCropAspect, shelfCoverLean, shelfCoverTurned, shelfCoverSeeThrough, SHELF_SEE_THROUGH_TEXT_FADE,
  SHELF_SEE_THROUGH_BACK_DELAY, SHELF_SEE_THROUGH_BACK_FADE, SHELF_TURNED_FADE_IN,
  SHELF_TURNED_FADE_OUT,
  SHELF_OPENING_BACKDROP_KEY, SHELF_OPENING_COVER_KEY, ShelfOpeningCover, ShelfOpeningFrameStarter,
  SHELF_COVER_MOTION_CURVE, SHELF_OPENING_PAGE_SNAPSHOT_KEY
} from '../components/reader/ReaderShelfCoverOpening';
import { ShelfCoverLocator } from '../utils/ShelfCoverLocator';
import { ReaderOpenSnapshotMeta, ReaderOpenSnapshotStore } from '../core/reader/ReaderOpenSnapshotStore';
import { ReaderRenderFrame } from '../core/reader/ReaderRenderFrame';
import {
  READER_THEME_REVEAL_DURATION,
  ReaderThemeReveal,
  ReaderThemeRevealHelper
} from '../components/reader/ReaderThemeReveal';
import { KnockShare } from '../utils/KnockShare';
import { ReaderInfoBarRow } from '../components/reader/ReaderInfoBar';
import {
  ReaderInfoBarConfig, ReaderInfoBarContext, ReaderInfoBarText, ReaderInfoProgressBar
} from '../core/reader/ReaderInfoBarModel';
import { ReaderInfoBarClock } from '../core/reader/ReaderInfoBarClock';
import { ReaderPageTurnAnimation } from '../core/reader/ReaderPageTurnAnimation';
import { ReaderNightImage } from '../core/reader/ReaderNightImage';
import { TapZoneSettingsDialogContent } from '../components/TapZoneSettingsDialog';
import { ReaderHaptics } from '../utils/ReaderHaptics';
import { ReaderInputKind, ReaderInputScopes } from '../utils/ReaderInputScopes';
import { ReaderPageTurnSound } from '../utils/ReaderPageTurnSound';
import { WatchReaderHost, WatchReaderSnapshot, WatchRemoteBridge } from '../utils/WatchRemoteBridge';
import {
  ReaderSnapshotPageTurn, ReaderSnapshotTurnController, ReaderSnapshotTurnHost
} from '../components/reader/ReaderSnapshotPageTurn';
import lazy { EpubOriginalReadAloud, EpubReadAloudHost, EpubSpeechText } from '../core/book/EpubOriginalReadAloud';
import lazy { EpubOriginalBackgroundHost, EpubOriginalBackgroundSeed } from '../core/book/EpubOriginalBackgroundHost';
import { ReaderTtsPlayerPanel } from '../components/ReaderTtsPlayerPanel';
import { CatalogTitleDataSource, TtsCatalogSheet } from '../components/TtsCatalogSheet';
import { ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { BookCoverResolver } from '../utils/BookCoverResolver';
import { BookCoverCache } from '../utils/BookCoverCache';
import { EpubAudioPlayer, EpubAudioState } from '../utils/EpubAudioPlayer';
import { BookAnnotation, BookAnnotationAnchor, BookAnnotationStyles } from '../model/reader/BookAnnotation';
import { ReaderAnnotationSettings, ReaderAnnotationSettingsStore } from '../utils/ReaderAnnotationSettingsStore';
import { ReaderAnnotationLayer, ReaderAnnotationLayerMode } from '../components/reader/ReaderAnnotationLayer';
import { ReaderAnnotationShare } from '../utils/ReaderAnnotationShare';
import lazy { motion } from '@kit.MultimodalAwarenessKit';
import deviceInfo from '@ohos.deviceInfo';
import { systemBarContentColor } from '../platform/SystemInsets';
import { TtsTurnFollow } from '../utils/TtsTurnFollow';
import { ReaderTtsHoldCapsule } from '../components/reader/ReaderTtsHoldCapsule';
import { ReaderLinkReturnCapsule } from '../components/reader/ReaderLinkReturnCapsule';
import { ReaderRemoteProgressCapsule } from '../components/reader/ReaderRemoteProgressCapsule';
import { BookOrbitProgressSync } from '../opds/BookOrbitProgressSync';
import { BookContentProgress } from '../core/book/BookContentProgress';
import { ReaderImageViewer } from '../components/reader/ReaderImageViewer';
import { ReaderImageViewerSpec } from '../core/reader/ReaderImageViewerSpec';
import { ReaderComicImageExport } from '../core/reader/ReaderComicImageExport';
import { fileUri } from '../platform/FileUri';
import { EpubFixedLayout, EpubFixedPackage, EpubFixedView } from '../core/book/EpubFixedLayout';

/** 本书的文件排版设置与位置（书籍变量）。 */
const SCROLL_KEY = 'epubOriginalScroll';
const ZOOM_KEY = 'epubOriginalZoom';
/** 本书用什么字体代替书里的字体、替换范围（取值见 EpubOriginalFont）。 */
const READER_FONT_KEY = 'epubOriginalReaderFont';
const READER_FONT_SCOPE_KEY = 'epubOriginalFontScope';
const DEFAULT_TAP_ZONES: number[] = [3, 3, 2, 3, 1, 2, 2, 2, 2];
const POSITION_KEY = 'epubOriginalPosition';
/** 书的变量：文件排版认出这本书是固定版式（应用排版据此提示一次）。 */
const FIXED_LAYOUT_KEY = 'epubFixedLayout';
/** 与普通阅读器共用的章内字符偏移（见 ReadBook 的 READER_PROGRESS_OFFSET_KEY）。 */
const NATIVE_OFFSET_KEY = 'readProgressCharOffsetV2';
const NATIVE_OFFSET_CHAPTER_KEY = 'readProgressCharOffsetChapterV2';
const NOTE_POPUP_MAX_CHARS = 320;
/** 章节文档交给网页后这么久还没排好版，就不再一直转圈。 */
const CHAPTER_READY_TIMEOUT_MS = 12000;
/** 翻过章节边界的滑动时长，与章内翻页的滑动接近。 */
const CHAPTER_SLIDE_MS = 260;
const CHAPTER_FADE_MS = 200;
/** 换章时等这么久还没载好才转圈，避免一闪而过的转圈。 */
const SPINNER_DELAY_MS = 400;
const MAX_RESOURCE_BYTES = 64 * 1024 * 1024;
/** 网页换页后等它回报画好的上限；超时当作没换成。 */
const STEP_TIMEOUT_MS = 1000;
/** 翻页时目标章节还没预载好，等这么久载不出来就不播动画，载好后直接显示。 */
const TURN_CHAPTER_TIMEOUT_MS = 2500;
/** 页眉页脚与正文之间的间距（vp），与普通阅读页相同。 */
const INFO_BAR_CONTENT_GAP = 8;
/** 截图翻页层与关书截图都截这一层：网页加页眉页脚。 */
const PAGE_SURFACE_ID = 'epub_original_surface';
const EPUB_KEYBOARD_FOCUS_ID = 'epub_original_keyboard_focus';
/** 朗读换章时等新章显示出来的上限。 */
const TTS_CHAPTER_TIMEOUT_MS = 15000;
/** 朗读要翻到的页还被别的翻页、换章占着时，隔这么久再看一次。 */
const TTS_FOLLOW_RETRY_MS = 250;

/** 网页回报的阅读位置。 */
class EpubOriginalReport {
  snippet: string = '';
  fraction: number = 0;
  page: number = 0;
  count: number = 1;
  scroll: number = 0;
}

/** 网页回报的一个当前屏上的多看画廊：视口内的边界（CSS 像素，即 vp）、停在第几格、共几格。 */
class EpubGalleryZone {
  l: number = 0;
  t: number = 0;
  r: number = 0;
  b: number = 0;
  i: number = 0;
  n: number = 0;
  /** 1 表示这是一段正在放的视频（不是画廊）：在它上面拖动是拖播放进度。 */
  v: number = 0;
}

class EpubGalleryReport {
  moving: number = 0;
  zones: EpubGalleryZone[] = [];
}

/** 文件排版上次保存的位置；offset 与普通阅读器的偏移相同时说明之后没在普通阅读器里读过，可以直接用 snippet。 */
class EpubOriginalSavedPosition {
  chapter: number = -1;
  offset: number = -1;
  snippet: string = '';
  fraction: number = 0;
}

/** 网页脚本调用的宿主对象；方法名见 EpubOriginalScript.HOST_METHODS。回调都推到下一轮再处理，不在网页的同步调用里跑。 */
// 网页选中文字后系统菜单里的“划线”“笔记”。
const EPUB_ANNOTATE_MENU_ID: string = 'epub_annotate';
const EPUB_ANNOTATE_NOTE_MENU_ID: string = 'epub_annotate_note';
const EPUB_EXCERPT_MENU_ID: string = 'epub_excerpt';

/** 交给网页脚本 marks() 的一条划线：紧凑文字与前后文、章内比例和样式（见 EpubOriginalScript）。 */
class EpubAnnotationMark {
  id: number = 0;
  q: string = '';
  p: string = '';
  s: string = '';
  f: number = 0;
  color: string = '';
  style: string = '';
  dot: boolean = false;
}

/** 网页脚本 selection() 的结果。 */
class EpubSelectionInfo {
  text: string = '';
  q: string = '';
  p: string = '';
  s: string = '';
  f: number = 0;
}

/** 网页脚本给的划线位置，都是网页可视区里的比例。 */
class EpubAnnotationBounds {
  top: number = 0;
  bottom: number = 0;
  x: number = 0;
}

class EpubOriginalBridge {
  /** 点到网页里画的划线（见 EpubOriginalScript 的 annoAt）。 */
  onAnnotation: (id: number, bounds: string) => void = (_id: number, _bounds: string): void => {};
  /** 点了插图：图片地址与它在网页视口里的位置、原图尺寸、图注（JSON）。 */
  onImage: (src: string, json: string) => void = (_src: string, _json: string): void => {};
  onReady: (count: number, page: number) => void;
  onPosition: (json: string) => void;
  onTap: (x: number, y: number) => void;
  onLink: (href: string, note: boolean, x: number, y: number) => void;
  onEdge: (direction: number) => void;
  onStepped: (token: number, moved: boolean, page: number, count: number) => void;
  onGallery: (json: string) => void;
  onMedia: (src: string, title: string) => void;

  constructor(onReady: (count: number, page: number) => void, onPosition: (json: string) => void,
    onTap: (x: number, y: number) => void, onLink: (href: string, note: boolean, x: number, y: number) => void,
    onEdge: (direction: number) => void,
    onStepped: (token: number, moved: boolean, page: number, count: number) => void,
    onGallery: (json: string) => void, onMedia: (src: string, title: string) => void) {
    this.onReady = onReady;
    this.onPosition = onPosition;
    this.onTap = onTap;
    this.onLink = onLink;
    this.onEdge = onEdge;
    this.onStepped = onStepped;
    this.onGallery = onGallery;
    this.onMedia = onMedia;
  }

  /** 点了书里的音频卡片（见 EpubOriginalScript 的 setupMedia）。 */
  media(src: string, title: string): void {
    setTimeout((): void => this.onMedia(`${src}`, `${title}`), 0);
  }

  /** 画廊的位置与当前格立即记下（不推迟）：紧接着的下一次滑动要靠它判断归画廊还是翻页。 */
  gallery(json: string): void {
    this.onGallery(`${json}`);
  }

  ready(count: number, page: number): void {
    setTimeout((): void => this.onReady(Number(count) || 1, Number(page) || 0), 0);
  }

  position(json: string): void {
    setTimeout((): void => this.onPosition(`${json}`), 0);
  }

  tap(x: number, y: number): void {
    setTimeout((): void => this.onTap(Number(x), Number(y)), 0);
  }

  image(src: string, json: string): void {
    setTimeout((): void => this.onImage(`${src}`, `${json}`), 0);
  }

  annotation(id: number, bounds: string): void {
    setTimeout((): void => this.onAnnotation(Number(id) || 0, `${bounds}`), 0);
  }

  link(href: string, note: number, x: number, y: number): void {
    setTimeout((): void => this.onLink(`${href}`, Number(note) === 1, Number(x), Number(y)), 0);
  }

  edge(direction: number): void {
    setTimeout((): void => this.onEdge(Number(direction)), 0);
  }

  stepped(token: number, moved: number, page: number, count: number): void {
    const code = Number(moved);
    if (code === 2) console.warn('[EpubOriginal] step settled without a frame');
    setTimeout((): void => this.onStepped(Number(token), code >= 1, Number(page) || 0,
      Number(count) || 1), 0);
  }
}

/** 朗读换章：等哪一章显示出来。 */
class EpubTtsChapterWaiter {
  readonly index: number;
  readonly resolve: (opened: boolean) => void;
  timer: number = -1;

  constructor(index: number, resolve: (opened: boolean) => void) {
    this.index = index;
    this.resolve = resolve;
  }
}

/** 网页换页（step / show）的结果。 */
class EpubStepResult {
  moved: boolean = false;
  page: number = 0;
  count: number = 1;
}

/** 一次截图翻页把底下的内容换到了哪里，取消时据此换回去。 */
class EpubTurnUndo {
  /** page：章内换页；chapter：换了槽位。 */
  kind: string = '';
  page: number = 0;
  slot: number = -1;
}

/**
 * 一个网页组件槽位。两个槽位轮流显示：前面的显示当前章，后面的预载下一章（或正在载入要换过去的章节），
 * 载好后滑动 / 淡入切换，翻过章节边界时不再先白屏再载入。
 */
class EpubWebSlot {
  readonly id: number;
  readonly controller: webview.WebviewController = new webview.WebviewController();
  readonly bridge: EpubOriginalBridge;
  attached: boolean = false;
  /** 声明式 src 的 about:blank 载完之前 loadUrl 会被它顶掉（与 NativeCommentPageView 相同），载完再载章节。 */
  blankReady: boolean = false;
  pendingUrl: string = '';
  url: string = '';
  /** 载入（或正在载入）的章节；-1 表示空。 */
  chapter: number = -1;
  /** 载入时的版式：翻页方式、字号、深浅与页面尺寸；变了就不能直接拿来显示。 */
  layoutKey: string = '';
  /** 载入时停的位置：start / end 的预载可以直接用于翻章。 */
  targetKind: string = '';
  serial: number = 0;
  ready: boolean = false;
  pageIndex: number = 0;
  pageCount: number = 1;
  spot: EpubOriginalSpot = new EpubOriginalSpot();
  /** 当前屏上的多看画廊（见 EpubOriginalScript 的 galleryReport）；galleryKey 是原始回报，画廊换格后页面样子变了。 */
  galleryZones: EpubGalleryZone[] = [];
  galleryKey: string = '';

  constructor(id: number, bridge: EpubOriginalBridge) {
    this.id = id;
    this.bridge = bridge;
  }
}

/**
 * EPUB“文件排版”阅读页：解压目录里的原始 XHTML、CSS、字体、图片原样交给网页组件，按书本身的样式渲染。
 * 章节划分、目录、阅读进度与普通阅读器共用；两边切换时用 EpubOriginalPosition 换算章内位置。
 * 翻页模式用 CSS 多栏分页（见 EpubOriginalScript），滚动模式每章一个长网页。
 */
@Entry
@Component
struct EpubOriginalReadBookPage {
  /** 深色跟随应用全局的日夜模式：深色时页面整体反色，图片保持原样。 */
  @StorageLink('appDarkMode') @Watch('onAppDarkChanged') darkMode: boolean = false;
  // 日夜切换时盖在最上面的窗口截图与揭开进度，见 ReaderThemeReveal。
  @State themeRevealSnapshot: image.PixelMap | null = null;
  @State themeRevealProgress: number = 0;
  @State themeRevealSerial: number = 0;
  private themeRevealCenterX: number = 0;
  private themeRevealCenterY: number = 0;
  private themeRevealDiameter: number = 0;
  @StorageLink('appThemeMode') appThemeMode: string = 'system';
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageLink('launchShortcutNonce') @Watch('onShortcut') shortcutNonce: number = 0;
  @StorageProp('readerSmartKeyTurnSupported') @Watch('updateKeySubscription') smartKeySupported: boolean = false;
  // 页眉页脚与普通阅读页同一组全局设置（布局元素里的“页眉页脚”），在任一边改了另一边都跟着变。
  @StorageLink('readerHeaderEnabled') @Watch('onReaderChromeChanged') readerHeaderEnabled: boolean = false;
  @StorageLink('readerFooterEnabled') @Watch('onReaderChromeChanged') readerFooterEnabled: boolean = true;
  @StorageLink('readerInfoBarConfig') @Watch('onReaderChromeChanged') readerInfoBarConfigRaw: string = '';
  /** 与普通阅读页相同：关闭时阅读中显示状态栏，页眉排在状态栏下面；打开时隐藏状态栏。 */
  @StorageProp('readerExtendToStatusBar') @Watch('onReaderChromeChanged') readerExtendToStatusBar: boolean = false;
  @StorageProp('readerHideNavIndicator') @Watch('applySystemBars') readerHideNavIndicator: boolean = false;
  /** 翻页动画与普通阅读页共用（平移、推页、淡入、叠页、仿真、3D 仿真）；这里是当前方向实际用的那份。 */
  @State pageTurnAnimation: number = ReaderPageTurnAnimation.SLIDE;
  // 横竖屏分开设置翻页动画：两份都留着，视口变化时按宽高重新挑。
  @State pageTurnAnimationSplit: boolean = false;
  @State portraitPageTurnAnimation: number = ReaderPageTurnAnimation.SLIDE;
  @State landscapePageTurnAnimation: number = ReaderPageTurnAnimation.SLIDE;
  // 四侧边距与普通阅读页共用（排版里的左/右/上/下边距），点击区域也是同一个设置。
  @StorageLink('readerMarginLeft') @Watch('onReaderChromeChanged') readerMarginLeft: number = 18;
  @StorageLink('readerMarginRight') @Watch('onReaderChromeChanged') readerMarginRight: number = 18;
  @StorageLink('readerMarginTop') @Watch('onReaderChromeChanged') readerMarginTop: number = 18;
  @StorageLink('readerMarginBottom') @Watch('onReaderChromeChanged') readerMarginBottom: number = 18;
  @StorageLink('readerTapZoneActions') readerTapZoneActions: string = '3,3,2,3,1,2,2,2,2';
  /** 应用的阅读字体文件；空串表示系统字体。 */
  @StorageLink('readerFontFilePath') @Watch('onReaderFontChanged') readerFontFilePath: string = '';
  @StorageLink('readerFontSourceName') readerFontSourceName: string = '系统默认';
  /** 已上传的字体（与应用排版的字体列表同一份）。 */
  @StorageLink('readerCustomFontsRaw') @Watch('onCustomFontsChanged') readerCustomFontsRaw: string = '';
  /** 本书的字体选择与替换范围（EpubOriginalFont）。 */
  @State fontChoice: string = EpubOriginalFont.NONE;
  @State fontScope: string = EpubOriginalFont.SCOPE_BODY;
  private customFontsCacheRaw: string = '';
  private customFontsCache: ReaderCustomFontItem[] = [];
  private systemSerifPathCache: string | undefined = undefined;
  /** 夜间图片（与普通阅读页共用）：深色时插图保持原色、调暗、反色或自动。 */
  @StorageLink('readerNightImageMode') @Watch('onReaderChromeChanged') nightImageMode: string = ReaderNightImage.ORIGINAL;
  // 小说的双翻页开关，应用排版与文件排版共用。
  @StorageProp('readerLandscapeDoublePage') @Watch('onReaderChromeChanged') readerDoublePage: boolean = false;
  @State infoTimeText: string = '';
  @State infoBatteryPercent: number = -1;
  @State title: string = '文件排版';
  @State chapterTitle: string = '';
  /** 当前章是多看全屏页：不显示页眉页脚。 */
  @State fullscreenFront: boolean = false;
  @State chapterIndex: number = 0;
  @State chapterCount: number = 0;
  @State pageIndex: number = 0;
  @State pageCount: number = 1;
  @State @Watch('applySystemBars') ready: boolean = false;
  @State loading: boolean = true;
  @State spinnerVisible: boolean = false;
  /** 前面显示的槽位，以及两个槽位的位移与透明度（切换动画用）。 */
  @State frontSlot: number = 0;
  @State slotX0: number = 0;
  @State slotX1: number = 0;
  @State slotY0: number = 0;
  @State slotY1: number = 0;
  @State slotOpacity0: number = 1;
  @State slotOpacity1: number = 1;
  @State statusText: string = '正在打开…';
  @State failed: boolean = false;
  @State @Watch('onMenuVisibleChange') menuVisible: boolean = false;
  /** 快速跳转撤销：第一次从菜单跳走前的章与位置，关菜单即作废。 */
  @State quickJumpUndoChapter: number = -1;
  private quickJumpUndoSpot: EpubOriginalSpot = new EpubOriginalSpot();
  private quickJumpUndoPage: number = 0;
  @State activePanel: string = '';
  private annotations: BookAnnotation[] = [];
  private annotationSettings: ReaderAnnotationSettings = new ReaderAnnotationSettings();
  private annotationActive: BookAnnotation | null = null;
  @State @Watch('restoreKeyboardFocus') annotationMode: string = '';
  @State annotationColor: string = BookAnnotationStyles.DEFAULT_COLOR;
  @State annotationStyle: string = BookAnnotationStyles.SOLID;
  @State annotationQuote: string = '';
  @State annotationTimeText: string = '';
  @State annotationNoteSaved: string = '';
  @State annotationNoteDraft: string = '';
  @State annotationFocusNote: boolean = false;
  @State annotationAnchorTop: number = 0;
  @State annotationAnchorBottom: number = 0;
  @State annotationAnchorX: number = 0;
  @State annotationAutoPanel: boolean = true;
  @State annotationShowNoteDot: boolean = true;
  @State annotationExcerpt: boolean = false;
  /** 目录 / 书签面板（阅读页通用的 ReaderTocPanel）用的数据。 */
  @State tocChapters: BookChapter[] = [];
  @State bookmarks: Bookmark[] = [];
  @State tocReverseOrder: boolean = false;
  @State showBookmarkActions: boolean = false;
  @State bookmarkActionX: number = 0;
  @State bookmarkActionY: number = 0;
  // 按键翻页按阅读类型生效，EPUB 原版排版算小说。
  @StorageProp('readerVolumeTurnScope') @Watch('updateKeySubscription') volumeTurnScope: number = 0;
  @StorageProp('readerSmartKeyTurnScope') @Watch('updateKeySubscription') smartKeyTurnScope: number = 0;
  @State @Watch('syncLayoutElementDialog') showLayoutElements: boolean = false;
  /** 快速跳转在等确认或正在载入目标章节。 */
  @State jumpBusy: boolean = false;
  @State brightnessValue: number = -1;
  @State lastManualBrightness: number = 50;
  @State brightnessReady: boolean = false;
  @State paged: boolean = true;
  @State zoom: number = 100;
  @State showNotePopup: boolean = false;
  @State showNoteSheet: boolean = false;
  @State noteX: number = 0;
  @State noteY: number = 0;
  @State notePlacement: Placement = Placement.Bottom;
  @State noteLabel: string = '';
  @State noteBlocks: string[] = [];
  @State viewWidth: number = 360;
  @State viewHeight: number = 720;
  @State visible: boolean = true;
  private slots: EpubWebSlot[] = [this.createSlot(0), this.createSlot(1)];
  /** 正在后台载入、载好后要换到前面的槽位；-1 表示没有。 */
  private pendingSlot: number = -1;
  private pendingTransition: string = '';
  private pendingStartedAt: number = 0;
  private transitioning: boolean = false;
  private preloadTimer: number = -1;
  private spinnerTimer: number = -1;
  private tocController: ReaderTocPanelController = new ReaderTocPanelController();
  private pendingBookmark: Bookmark | null = null;
  private book: Book | null = null;
  private bookUrl: string = '';
  private extractRoot: string = '';
  /** OPF 里的多看扩展：全屏页与“~slim”图。 */
  private duokan: EpubDuokanPackage = new EpubDuokanPackage();
  /** 固定版式（pre-paginated）声明；整本都不是时 fixed 为 false。 */
  private fixedPackage: EpubFixedPackage = new EpubFixedPackage();
  private chapters: BookChapter[] = [];
  private documents: Map<string, string> = new Map<string, string>();
  private nativeTexts: Map<number, string> = new Map<number, string>();
  private spot: EpubOriginalSpot = new EpubOriginalSpot();
  /**
   * 开书落定时网页报回的位置（章节 + 首个可见字片段）。恢复进度时网页停在片段所在页的页首，换算出的章内偏移
   * 常和上次存的差几个字；只拿“和存的不一样”判断翻没翻页，打开看一眼就关的书也会刷新阅读时间、挪进继续阅读。
   * 用户摸过页面、按键翻页或换章之前，每次报回都当作开书位置（图片载完重排会再报一次）。
   */
  private openedPositionKey: string = '';
  private navigatedSinceOpen: boolean = false;
  /** 点书内链接跳走后的“返回原处”胶囊：只记第一次跳走前的章节与位置，翻满 3 页或点 × 收起。 */
  @State linkReturnVisible: boolean = false;
  @State linkReturnTurns: number = 0;
  @State linkReturnWhere: string = '';
  @State linkReturnPageText: string = '';
  private linkReturnChapter: number = -1;
  private linkReturnSpot: EpubOriginalSpot = new EpubOriginalSpot();
  private linkReturnKey: string = '';
  private linkReturnSettleUntil: number = 0;
  private linkJumpSerial: number = 0;
  /** BookOrbit 书库里的进度比本机靠后时，页脚上方的提示胶囊；同步的取舍规则在 BookOrbitProgressSync。 */
  @State bookOrbitCapsuleVisible: boolean = false;
  @State bookOrbitCapsuleTitle: string = '';
  @State bookOrbitCapsuleDetail: string = '';
  /** 全书百分比的口径（见 BookContentProgress）确认或变化后加一，页脚和菜单跟着重算。 */
  @State bookContentScaleRevision: number = 0;
  private bookOrbitSync: BookOrbitProgressSync | null = null;
  private bookOrbitSyncStarted: boolean = false;
  private bookOrbitCapsuleTimer: number = -1;
  /** 正在全屏查看的插图；null 为没有打开。 */
  @State imageViewer: ReaderImageViewerSpec | null = null;
  private readyTimer: number = -1;
  /** 上次收起或唤出菜单的时间：网页回报的点按晚一拍到达，紧跟在菜单切换之后的那一下不再重复切换。 */
  private menuToggledAt: number = 0;
  private brightnessSession: ReaderBrightnessSession = new ReaderBrightnessSession();
  private layoutElementDialog: SystemDialogSession = new SystemDialogSession();
  /** 阅读设置里的“屏幕常亮”分钟数，与普通阅读页同一个设置；0 跟随系统。 */
  private screenTimeoutMinutes: number = ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM;
  private screenTimeoutTimer: number = -1;
  private screenTimeoutSerial: number = 0;
  // 翻页按键与普通阅读页共用设置：音量键、智控键（API 26）、键盘按键映射。
  private keyboardSettings: ReaderKeyboardSettings = new ReaderKeyboardSettings();
  private keyboard: ReaderKeyboard = new ReaderKeyboard();
  private keyboardFocus: ReaderKeyboardFocus = new ReaderKeyboardFocus('EpubOriginal');
  private airSwipe: ReaderAirSwipe = new ReaderAirSwipe();
  private volumeUpCallback?: (event: InputKeyEvent) => void;
  private volumeDownCallback?: (event: InputKeyEvent) => void;
  private smartUpCallback?: (event: InputKeyEvent) => void;
  private smartDownCallback?: (event: InputKeyEvent) => void;
  private loadSerial: number = 0;
  private noteSerial: number = 0;
  private alive: boolean = true;
  private watchRemoteHost: WatchReaderHost | null = null;
  private saveTimer: number = -1;
  private saveTask: Promise<void> = Promise.resolve();
  private owner: string = `epub-original-${Date.now()}-${Math.random()}`;
  private shortcutReplace: boolean = false;
  /** 从桌面卡片进来、系统正在播打开应用的动画：进场不播转场。 */
  private shortcutDirect: boolean = false;
  private closing: boolean = false;
  private recentReadCardReloadAt: number = 0;
  private switching: boolean = false;
  private infoBarConfigCacheRaw: string | null = null;
  private infoBarConfigCache: ReaderInfoBarConfig = new ReaderInfoBarConfig();
  private infoBarClock: ReaderInfoBarClock | null = null;
  private turnController: ReaderSnapshotTurnController = new ReaderSnapshotTurnController();
  private turnHost: ReaderSnapshotTurnHost = this.createTurnHost();
  /** 截图翻页进行中：底下的内容由翻页层支配，预载不能动后面的槽位。 */
  private turnActive: boolean = false;
  private turnUndo: EpubTurnUndo = new EpubTurnUndo();
  private stepToken: number = 0;
  private stepWaiters: Map<number, (result: EpubStepResult) => void> =
    new Map<number, (result: EpubStepResult) => void>();
  /** 翻页跨章时等槽位换过来；换成功 true，失败或超时 false。 */
  private cutResolver: ((switched: boolean) => void) | null = null;
  private prewarmTimer: number = -1;
  private tapZoneDialog: SystemDialogSession = new SystemDialogSession();
  @State @Watch('syncTapZoneDialog') showTapZones: boolean = false;
  private chromeTimer: number = -1;
  // 从书架封面翻开的动画，与 PDF 阅读页相同（见 PdfReadBook）。
  @State shelfSharedCoverId: string = '';
  @State shelfCoverVisible: boolean = false;
  @State shelfCoverAngle: number = SHELF_COVER_OPEN_ANGLE;
  @State shelfCoverShade: number = 0.5;
  @State shelfCoverScaleX: number = 0;
  @State shelfCoverFillImage: boolean = false;
  @State shelfCoverCropAspect: number = 0;
  @State shelfCoverFrameVisible: boolean = true;
  @State shelfOpenScaleX: number = 1;
  @State shelfOpenScaleY: number = 1;
  @State shelfOpenTranslateX: number = 0;
  @State shelfOpenTranslateY: number = 0;
  /** 书架上的书斜靠时，整页缩到封面处的同时以左上角为轴转到同样的角度（度，顺时针为正）。 */
  @State shelfOpenLean: number = 0;
  /** 侧转的立体书开书时整页由透明变实、关书落地前淡出（见 ShelfOpeningCover.turned），只在垫着书架图时生效。 */
  @State shelfOpenOpacity: number = 1;
  /**
   * 淡入淡出期间整页先合成一层再算透明度。不合成时透明度分别落在每个子节点上，盖在最上面的封面半透明后，底下的浅色
   * 纸张背景也跟着透出来，封面一片发白（真机录屏）。
   */
  @State shelfTurnedBlend: boolean = false;
  /**
   * 透明底封面缩回书架（见 shelfCoverSeeThrough）：页面层（正文连同它的底色）先淡出，露出另垫的一块页底，页底再淡出，
   * 落地前只剩封面图案。期间整层不铺底色。
   */
  @State shelfCloseSeeThrough: boolean = false;
  @State shelfCloseTextOpacity: number = 1;
  @State shelfCloseBackOpacity: number = 1;
  /** 开书放大、关书缩回时垫在整页后面的书架截图（与 PDF 页、普通阅读页相同）。 */
  @State shelfMotionBackdrop: image.PixelMap | null = null;
  private shelfMotionBackdropHandedOff: boolean = false;
  private openedWithShelfAnimation: boolean = false;
  private shelfOpeningCover: ShelfOpeningCover | null = null;
  private shelfPendingSharedCoverId: string = '';
  private shelfOpenAnimating: boolean = false;
  private shelfOpenStarted: boolean = false;
  private shelfOpenStartTimer: number = -1;
  private directTransitionTimer: number = -1;
  /**
   * 上次关书那一页的图（归 ReaderOpenSnapshotStore 所有，这里不释放）：第一帧盖在正文位置、立刻开始翻开，
   * 正文就绪时比对渲染身份，相同就在下一帧撤掉（像素一致，看不出换），不同立即撤掉；最多盖 4 秒。
   */
  @State shelfOpeningPageSnapshot: image.PixelMap | null = null;
  /** 上面那张图里已带着与现在相同的护眼滤层。 */
  @State shelfOpeningPageSnapshotTinted: boolean = false;
  private shelfOpeningPageSnapshotIdentity: string = '';
  private shelfOpeningPageSnapshotTimer: number = -1;
  // ---- 朗读（EpubOriginalReadAloud）：文字取自网页正文，面板与系统媒体控件和普通阅读页共用 ----
  @State ttsActive: boolean = false;
  @State ttsPaused: boolean = false;
  @State @Watch('restoreKeyboardFocus') showTtsPanel: boolean = false;
  @State showTtsCatalog: boolean = false;
  @State ttsCatalogReverse: boolean = false;
  private readAloud: EpubOriginalReadAloud | null = null;
  /** 打开时这本书正在后台朗读：排好版后接手（见 EpubOriginalReadAloud.attach）。 */
  private adoptReadAloud: EpubOriginalReadAloud | null = null;
  private ttsCatalogSource: CatalogTitleDataSource = new CatalogTitleDataSource();
  private ttsCatalogScroller: ListScroller = new ListScroller();
  /** 每次高亮新的一句加一：翻页截图的身份带上它，旧高亮的截图不会被拿来当起点。 */
  private ttsFocusSerial: number = 0;
  /** 朗读自己发起的翻页，提交时不当成用户翻页。 */
  private ttsTurnAt: number = 0;
  @StorageProp('ttsTurnFollow') ttsTurnFollow: string = TtsTurnFollow.DEFAULT;
  /** 朗读设为不跟随/停留 3 秒后，用户在同一章内翻离了朗读那一页：朗读不再带着翻页，底部出胶囊。 */
  @State ttsViewDetached: boolean = false;
  /** “停留 3 秒后”的计时，胶囊据此画外圈；0 表示没在计时。 */
  @State ttsDetachCountdownKey: number = 0;
  private ttsDetachCountdownSerial: number = 0;
  private ttsDetachCountdownTimer: number = -1;
  /** 按不跟随处理的翻页正在进行：这期间朗读的高亮不触发自动翻页。 */
  private ttsHoldingTurn: boolean = false;
  /** 最近一次按不跟随处理的翻页开始的时间；翻进别的章节换槽位时据此认出是翻页，不是跳转。 */
  private ttsHoldTurnAt: number = 0;
  /** 翻页（含手指拖动）进行中：朗读胶囊这时藏起来，材质不用跟着翻动的正文每帧重算。 */
  @State ttsCapsuleTurnHidden: boolean = false;
  /** 不跟随的翻页进行中到来的最近一句高亮，落定后再标到网页里。 */
  private ttsDeferredMark: number[] | null = null;
  /** 朗读正在念的那句所在页；没有时 -1。 */
  private ttsSpokenPage: number = -1;
  private ttsChapterWaiter: EpubTtsChapterWaiter | null = null;
  // ---- 书里的音频（EpubAudioPlayer）：网页里点卡片开始 / 暂停，菜单里有一枚音乐胶囊 ----
  @State musicState: string = '';
  @State musicTitle: string = '';
  @State musicTime: string = '';
  /** 卡片画成什么样（地址 + 在放 / 暂停）：翻页截图的身份带上它，换了状态不拿旧截图当起点。 */
  private musicPaintKey: string = '';
  private musicUnsubscribe: (() => void) | null = null;
  /** 智感握姿（外观里的总开关）：单手握持时朗读按钮/胶囊移到握持一侧，与普通阅读页一致。 */
  @StorageProp('smartGripEnabled') @Watch('onSmartGripEnabledChanged') smartGripEnabled: boolean = true;
  @State holdingHandSide: number = 0;
  private holdingHandSubscribed: boolean = false;
  private holdingHandCallback: (status: motion.HoldingHandStatus) => void =
    (status: motion.HoldingHandStatus): void => this.onHoldingHandChanged(status);

  aboutToAppear(): void {
    this.alive = true;
    this.musicUnsubscribe = EpubAudioPlayer.subscribe((state: EpubAudioState): void => this.onMusicState(state));
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>;
    this.bookUrl = params?.['bookUrl'] || '';
    this.shortcutReplace = params?.['shortcutEntry'] === 'true' && params?.['shortcutReplace'] === 'true';
    this.shortcutDirect = params?.['shortcutDirect'] === 'true';
    // 这之前不能有 await：第一帧就要缩在书架封面上。
    this.openedWithShelfAnimation = params?.['shelfBookOpening'] === 'true';
    this.shelfSharedCoverId = params?.['shelfSharedCoverId'] || '';
    const openingCover = AppStorage.get<ShelfOpeningCover>(SHELF_OPENING_COVER_KEY);
    this.shelfOpeningCover = this.shelfSharedCoverId && openingCover && openingCover.bookUrl === this.bookUrl ?
      openingCover : null;
    this.prepareShelfOpening();
    this.takeShelfOpeningBackdrop();
    this.takeShelfOpeningPageSnapshot();
    if (!this.shelfOpenAnimating) this.clearDirectTransitionLater();
    // 先认领后台朗读再挂进度：后台看到有页面打开同一本书时，认领过的不会自己停下。
    this.adoptReadAloud = EpubOriginalReadAloud.detachedFor(this.bookUrl);
    this.adoptReadAloud?.claim();
    ReaderProgressCheckpoint.attach(this.owner, (): Promise<void> => this.saveProgress(), (): string => this.bookUrl);
    // 按键翻页、翻页震感、翻页音效按阅读类型存；直接从书架打开时普通阅读页还没读过。
    ReaderInputScopes.load(this.getUIContext().getHostContext() as Context);
    ReaderPageTurnSound.prepare(this.getUIContext().getHostContext() as Context);
    this.open();
  }

  onPageShow(): void {
    this.visible = true;
    KnockShare.attachBook(this.owner, getContext(this), (): Book | null => this.book);
    this.activateBrightness();
    this.applyScreenTimeout();
    this.updateKeySubscription();
    this.restoreKeyboardFocus();
    this.applySystemBars();
    this.syncInfoBarClock();
    if (this.ready) readStatsTracker.setReadingActive(this.bookUrl);
    this.onShortcut();
    this.startHoldingHandTracking();
  }

  onPageHide(): void {
    KnockShare.detach(this.owner);
    this.visible = false;
    this.stopHoldingHandTracking();
    // 没有接系统媒体控件，退到后台或盖上别的页面时音乐先停下，回来再点卡片或胶囊继续。
    EpubAudioPlayer.pause(this.owner);
    this.unregisterHardwareKeys();
    if (this.watchRemoteHost) WatchRemoteBridge.detach(this.watchRemoteHost);
    this.keyboardFocus.cancel();
    this.keyboard.reset();
    this.showLayoutElements = false;
    this.showTapZones = false;
    this.brightnessSession.deactivate();
    this.releaseScreenTimeout();
    this.applySystemBars();
    this.syncInfoBarClock();
    readStatsTracker.setReadingActive('');
    this.flushAndSyncProgress();
  }

  aboutToDisappear(): void {
    KnockShare.detach(this.owner);
    this.stopHoldingHandTracking();
    this.flushAndSyncProgress();
    this.alive = false;
    if (this.watchRemoteHost) WatchRemoteBridge.detach(this.watchRemoteHost);
    this.themeRevealSerial++;
    this.releaseThemeReveal();
    this.musicUnsubscribe?.();
    this.musicUnsubscribe = null;
    EpubAudioPlayer.stop(this.owner);
    this.loadSerial++;
    if (this.readyTimer >= 0) clearTimeout(this.readyTimer);
    if (this.preloadTimer >= 0) clearTimeout(this.preloadTimer);
    if (this.spinnerTimer >= 0) clearTimeout(this.spinnerTimer);
    if (this.prewarmTimer >= 0) clearTimeout(this.prewarmTimer);
    if (this.directTransitionTimer >= 0) {
      clearTimeout(this.directTransitionTimer);
      AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
    }
    if (this.bookOrbitCapsuleTimer >= 0) clearTimeout(this.bookOrbitCapsuleTimer);
    this.infoBarClock?.stop();
    // 还在朗读就交给后台接着念（换读应用排版正文），否则停掉释放。要在作废换章等待之前交接，
    // 正在等页面换章的朗读才会改到后台去换。
    this.handOffReadAloud();
    this.resolveTtsChapter(false);
    this.resolveCut(false);
    for (const waiter of Array.from(this.stepWaiters.values())) waiter(new EpubStepResult());
    this.stepWaiters.clear();
    this.keyboardFocus.cancel();
    this.unregisterHardwareKeys();
    this.showLayoutElements = false;
    this.showTapZones = false;
    this.brightnessSession.deactivate();
    this.releaseScreenTimeout();
    this.dropShelfOpeningPageSnapshot();
    const closeBackdrop = this.shelfMotionBackdrop;
    this.shelfMotionBackdrop = null;
    if (closeBackdrop && !this.shelfMotionBackdropHandedOff) closeBackdrop.release().catch((): void => {});
    this.applySystemBars();
    ReaderProgressCheckpoint.detach(this.owner);
    readStatsTracker.setReadingActive('');
  }

  private onSmartGripEnabledChanged(): void {
    if (!this.smartGripEnabled) {
      this.stopHoldingHandTracking();
      this.holdingHandSide = 0;
    } else {
      this.startHoldingHandTracking();
    }
  }

  private startHoldingHandTracking(): void {
    if (!this.smartGripEnabled || !this.visible || this.holdingHandSubscribed || deviceInfo.sdkApiVersion < 20 ||
      !canIUse('SystemCapability.MultimodalAwareness.Motion')) return;
    try {
      this.holdingHandSubscribed = true;
      motion.on('holdingHandChanged', this.holdingHandCallback);
    } catch (error) {
      this.holdingHandSubscribed = false;
      this.holdingHandSide = 0;
      console.warn('文件排版握姿感知不可用，朗读按钮保持靠右:', error);
    }
  }

  private stopHoldingHandTracking(): void {
    if (!this.holdingHandSubscribed) return;
    this.holdingHandSubscribed = false;
    try {
      // 只取消本页回调，保留其他页面和系统控件的订阅。
      motion.off('holdingHandChanged', this.holdingHandCallback);
    } catch (error) {
      console.warn('释放文件排版握姿监听失败:', error);
    }
  }

  private onHoldingHandChanged(status: motion.HoldingHandStatus): void {
    if (!this.smartGripEnabled || !this.holdingHandSubscribed || !this.visible) return;
    // 双手、未握持和未知状态都保留上次位置，避免放下手机时来回跳。
    if (status !== motion.HoldingHandStatus.LEFT_HAND_HELD &&
      status !== motion.HoldingHandStatus.RIGHT_HAND_HELD) return;
    const side = status === motion.HoldingHandStatus.LEFT_HAND_HELD ? -1 : 1;
    if (side === this.holdingHandSide) return;
    this.getUIContext().animateTo({ duration: 280, curve: Curve.Friction }, (): void => {
      this.holdingHandSide = side;
    });
  }

  onBackPress(): boolean {
    if (this.imageViewer) {
      this.imageViewer = null;
      return true;
    }
    if (this.annotationMode) {
      this.closeAnnotationLayer();
      return true;
    }
    if (this.showTtsCatalog) {
      this.showTtsCatalog = false;
      return true;
    }
    if (this.showTtsPanel) {
      this.closeTtsPanel();
      return true;
    }
    if (this.showTapZones) {
      this.showTapZones = false;
      return true;
    }
    if (this.showLayoutElements) {
      this.showLayoutElements = false;
      return true;
    }
    if (this.showBookmarkActions) {
      this.closeBookmarkActions();
      return true;
    }
    if (this.showNotePopup || this.showNoteSheet) {
      this.showNotePopup = false;
      this.showNoteSheet = false;
      return true;
    }
    if (this.activePanel) {
      this.activePanel = '';
      return true;
    }
    if (this.menuVisible) {
      this.menuVisible = false;
      return true;
    }
    this.close();
    return true;
  }

  private async open(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext();
      if (!context) throw new Error('无法获取应用上下文');
      await appDb.initWithContext(context);
      let book = await appDb.getBook(this.bookUrl);
      if (!book) throw new Error('未找到这本书，请重新导入');
      if (CloudAutoSync.isPlaceholder(book)) {
        this.statusText = '正在从云端下载书籍…';
        book = await CloudAutoSync.ensureBookDownloaded(context, book);
      }
      if (LocalBookService.isWebDavBook(book)) {
        book = await WebDavBookService.ensureCached(context, book, (message: string): void => {
          if (this.alive) this.statusText = message;
        });
      }
      this.statusText = '正在准备书籍…';
      // 解析版本升级后第一次打开要重建目录，说清楚在做什么、做到哪一步。
      const stopWatching = LocalParserProgressHub.watch(book.bookUrl, (progress: LocalParserProgress): void => {
        if (!this.alive) return;
        this.statusText = `正在整理目录：${LocalParserProgress.STEP_LABELS[progress.step] || ''}` +
          (progress.total > 0 && progress.chapters > 0 ? ` ${progress.chapters} / ${progress.total} 章` : '…');
      });
      try {
        if (await LocalBookService.ensureLocalParserCurrent(context, book)) {
          book = await appDb.getBook(this.bookUrl) || book;
        }
      } finally {
        stopWatching();
      }
      if (!this.alive) return;
      if (!LocalBookService.canUseEpubOriginalLayout(book)) throw new Error('这本书不能用文件排版打开');
      if (!LocalBookService.usesEpubOriginalLayout(book)) {
        // 书架上的书籍记录还没刷新（刚在别处关掉了文件排版）：交回普通阅读器。
        this.releaseAdoptReadAloud();
        await this.getUIContext().getRouter().replaceUrl({
          url: 'pages/ReadBook', params: { bookUrl: this.bookUrl, formatChecked: 'true' }
        });
        return;
      }
      this.extractRoot = EpubHtmlConverter.normalizePath(book.getVariable('localExtractRoot'));
      if (!this.extractRoot || !LocalBookService.exists(this.extractRoot)) throw new Error('书籍文件不存在，请重新导入');
      this.chapters = await appDb.getBookChapters(this.bookUrl);
      this.duokan = await this.readDuokanPackage();
      if (!this.alive) return;
      if (this.fixedPackage.fixed && book.getVariable(FIXED_LAYOUT_KEY) !== '1') {
        // 记下来：切到应用排版时提示一次“这本书是固定版式”。
        book.putVariable(FIXED_LAYOUT_KEY, '1');
        appDb.updateBook(book, false, 'epub_fixed_layout').catch((error: Error): void => {
          console.warn('[EpubOriginal] save fixed layout flag failed:', error);
        });
      }
      if (this.chapters.length === 0) throw new Error('这本书没有可阅读的章节');
      this.book = book;
      this.title = book.name || '文件排版';
      this.chapterCount = this.chapters.length;
      this.tocChapters = this.chapters;
      await this.loadReaderSettings(context);
      await this.loadBookmarks();
      this.loadAnnotations();
      this.paged = book.getVariable(SCROLL_KEY) !== '1';
      const zoom = Number(book.getVariable(ZOOM_KEY));
      this.zoom = Number.isFinite(zoom) && zoom >= 50 && zoom <= 250 ? Math.round(zoom) : 100;
      this.fontChoice = EpubOriginalFont.normalize(book.getVariable(READER_FONT_KEY));
      this.fontScope = EpubOriginalFont.normalizeScope(book.getVariable(READER_FONT_SCOPE_KEY));
      const index = Math.max(0, Math.min(this.chapters.length - 1, book.durChapterIndex));
      const target = await this.initialTarget(book, index);
      if (!this.alive) return;
      this.applyChapterState(index);
      this.armReadyTimer(this.frontSlot, this.loadSerial + 1);
      this.loadInto(this.slots[this.frontSlot], index, target);
    } catch (error) {
      if (this.alive) this.fail(error instanceof Error ? error.message : '打开失败');
    }
  }

  /** 打开时的位置：没在普通阅读器里读过就用上次的文字片段，否则从普通阅读器的章内偏移换算。 */
  private async initialTarget(book: Book, index: number): Promise<EpubOriginalTarget> {
    const target = new EpubOriginalTarget();
    const offset = book.getVariable(NATIVE_OFFSET_CHAPTER_KEY) === `${index}` ?
      Number(book.getVariable(NATIVE_OFFSET_KEY)) : -1;
    const saved = this.savedPosition(book);
    if (saved && saved.chapter === index && (offset < 0 || saved.offset === offset) && saved.snippet) {
      target.kind = 'spot';
      target.snippet = saved.snippet;
      target.fraction = saved.fraction;
      return target;
    }
    if (Number.isFinite(offset) && offset > 0) {
      const spot = EpubOriginalPosition.spotAt(await this.nativeText(index), offset);
      if (spot.snippet) {
        target.kind = 'spot';
        target.snippet = spot.snippet;
        target.fraction = spot.fraction;
      }
    }
    return target;
  }

  private savedPosition(book: Book): EpubOriginalSavedPosition | null {
    const raw = book.getVariable(POSITION_KEY);
    if (!raw) return null;
    try {
      const value = JSON.parse(raw) as EpubOriginalSavedPosition;
      const saved = new EpubOriginalSavedPosition();
      saved.chapter = Number(value.chapter);
      saved.offset = Number(value.offset);
      saved.snippet = `${value.snippet || ''}`;
      saved.fraction = Number(value.fraction) || 0;
      return Number.isFinite(saved.chapter) ? saved : null;
    } catch (_) {
      return null;
    }
  }

  /** 快速跳转、亮度、屏幕常亮这些设置与普通阅读页共用；直接从书架进来时普通阅读页还没读过它们。 */
  private async loadReaderSettings(context: Context): Promise<void> {
    try {
      const settings: ReaderSettings = await ReaderSettingsStore.load(context);
      AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP, settings.useChapterQuickJump);
      AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION, settings.useBrightnessQuickAction);
      AppStorage.setOrCreate(ReaderSettingsStore.KEY_QUICK_JUMP_MODE,
        ReaderQuickJumpModel.normalizeMode(settings.quickJumpMode));
      this.screenTimeoutMinutes = ReaderSettingsStore.normalizeScreenTimeoutMinutes(settings.screenTimeoutMinutes);
      this.applyScreenTimeout();
      this.portraitPageTurnAnimation = ReaderPageTurnAnimation.normalize(settings.pageTurnAnimationType);
      this.landscapePageTurnAnimation = ReaderPageTurnAnimation.normalize(settings.landscapePageTurnAnimationType);
      this.pageTurnAnimationSplit = settings.pageTurnAnimationSplit;
      this.syncPageTurnAnimationForViewport();
      if (settings.tapZoneActions) this.readerTapZoneActions = settings.tapZoneActions;
      // 直接从书架进来时普通阅读页没读过字体列表。
      if (!this.readerCustomFontsRaw && settings.customFontsRaw) {
        AppStorage.setOrCreate(ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW, settings.customFontsRaw);
      }
      this.keyboardSettings = await ReaderKeyboardSettingsStore.load(context);
      this.restoreKeyboardFocus();
    } catch (error) {
      console.warn('[EpubOriginal] reader settings failed:', error);
    }
    SmartControlKey.detect().catch((): void => {});
    this.updateKeySubscription();
  }

  // ---- 按键翻页：音量键、智控键与键盘，与普通阅读页同样的设置和时机 ----

  /** 页面可见时才接管音量键、智控键；离开页面立即交还给系统。 */
  updateKeySubscription(): void {
    this.unregisterHardwareKeys();
    this.syncWatchRemoteHost();
    // 朗读时音量键调音量（与普通阅读页相同）。
    if (!this.alive || !this.visible || this.ttsActive) return;
    if (this.volumeTurnOn()) {
      this.volumeUpCallback = (_event: InputKeyEvent): void => this.hardwareTurn(-1);
      this.volumeDownCallback = (_event: InputKeyEvent): void => this.hardwareTurn(1);
      this.subscribeKeys(KeyCode.KEYCODE_VOLUME_UP, KeyCode.KEYCODE_VOLUME_DOWN,
        this.volumeUpCallback, this.volumeDownCallback, '音量键');
    }
    const slideKeys: Array<KeyCode> = SmartControlKey.slideKeys();
    if (this.smartKeyTurnOn() && this.smartKeySupported && slideKeys.length >= 2) {
      this.smartUpCallback = (_event: InputKeyEvent): void => this.hardwareTurn(-1);
      this.smartDownCallback = (_event: InputKeyEvent): void => this.hardwareTurn(1);
      this.subscribeKeys(slideKeys[0], slideKeys[1], this.smartUpCallback, this.smartDownCallback, '智控键');
    }
  }

  private subscribeKeys(up: KeyCode, down: KeyCode, onUp: (event: InputKeyEvent) => void,
    onDown: (event: InputKeyEvent) => void, label: string): void {
    try {
      inputConsumer.on('keyPressed', { key: up, action: Action.DOWN, isRepeat: false }, onUp);
      inputConsumer.on('keyPressed', { key: down, action: Action.DOWN, isRepeat: false }, onDown);
    } catch (error) {
      console.error(`[EpubOriginal] 注册${label}翻页失败:`, error);
    }
  }

  private unregisterHardwareKeys(): void {
    const callbacks: Array<((event: InputKeyEvent) => void) | undefined> =
      [this.volumeUpCallback, this.volumeDownCallback, this.smartUpCallback, this.smartDownCallback];
    for (const callback of callbacks) {
      if (!callback) continue;
      try {
        inputConsumer.off('keyPressed', callback);
      } catch (error) {
        console.warn('[EpubOriginal] 取消按键翻页失败:', error);
      }
    }
    this.volumeUpCallback = undefined;
    this.volumeDownCallback = undefined;
    this.smartUpCallback = undefined;
    this.smartDownCallback = undefined;
  }

  /** 菜单、面板、弹窗开着或正在切换章节时按键不翻页，与普通阅读页一致。 */
  private canTurnByKey(): boolean {
    return this.ready && this.visible && !this.keyTurnCovered() && !this.transitioning && !this.jumpBusy;
  }

  private keyTurnCovered(): boolean {
    return this.menuVisible || !!this.activePanel || this.showNotePopup || this.showNoteSheet ||
      this.showLayoutElements || this.showTapZones || this.showTtsPanel;
  }

  private hardwareTurn(direction: number): void {
    if (!this.canTurnByKey()) return;
    this.turnByKey(direction);
  }

  /** 手表翻页：页面可见时接上，规则与按键翻页相同，朗读时不翻。 */
  private syncWatchRemoteHost(): void {
    if (!this.watchRemoteHost) {
      const host = new WatchReaderHost();
      host.inputKind = (): number => ReaderInputKind.NOVEL;
      host.blockedReason = (): string => {
        if (this.ttsActive) return '手机正在朗读，停止朗读后自动恢复';
        if (this.canTurnByKey()) return '';
        return this.ready && !this.transitioning && !this.jumpBusy ? '手机上菜单或面板开着' : '手机正在加载';
      };
      host.turn = (direction: number): void => {
        if (!this.ttsActive) this.hardwareTurn(direction);
      };
      host.snapshot = (): WatchReaderSnapshot => {
        const pages = this.paged ? Math.max(0, this.pageCount) : 0;
        const page = pages > 0 ? Math.min(pages, this.pageIndex + 1) : 0;
        const snapshot: WatchReaderSnapshot = {
          book: this.title, chapter: this.chapterTitle, page: page, pages: pages,
          progress: this.chapterCount > 0 ? ReaderInfoBarText.bookPercent(this.infoContext()) / 100 : 0
        };
        return snapshot;
      };
      host.onWatchContact = (): void => HdsFeedback.showToast('手表已连上，可以用手表翻页');
      this.watchRemoteHost = host;
    }
    if (this.alive && this.visible) {
      WatchRemoteBridge.attach(this.watchRemoteHost);
      WatchRemoteBridge.sync(this.getUIContext().getHostContext() as Context);
    } else {
      WatchRemoteBridge.detach(this.watchRemoteHost);
    }
  }

  private turnByKey(direction: number): void {
    this.navigatedSinceOpen = true;
    this.refreshScreenTimeout();
    if (this.paged) {
      this.turnController.turn(this.screenDirection(direction > 0 ? 1 : -1));
    } else {
      ReaderHaptics.pageTurned(ReaderInputKind.NOVEL, false);
      this.run(`__legado.screen(${direction > 0 ? 1 : -1})`);
      this.ttsUserMoved();
    }
  }

  /** 隔空滑动：上滑下一页，下滑上一页。滚动模式由网页自己滚；放大的固定版式页面和正在放的视频上竖滑归网页。 */
  private handleAirSwipe(event: TouchEvent): void {
    const enabled = this.paged && this.canTurnByKey() && !this.annotationMode && !this.imageViewer;
    const direction = this.airSwipe.observe(event, enabled);
    if (direction === 0) return;
    const point = event.changedTouches[0];
    const y = point.y - this.webInsetTop();
    if (this.front().galleryZones.some((zone: EpubGalleryZone): boolean => zone.v === 1 &&
      point.x >= zone.l && point.x <= zone.r && y >= zone.t && y <= zone.b)) return;
    this.turnByKey(direction);
  }

  /** 键盘翻页：按键映射与开关在普通阅读页的阅读设置里配置。 */
  private handleKeyboardEvent(event: KeyEvent, fromWeb: boolean): boolean {
    const settings = this.keyboardSettings;
    const direction = ReaderKeyboard.turnDirection(event.keyCode, settings, this.paged && this.fixedRtl());
    if (event.type === KeyType.Up) return this.keyboard.release(event.keyCode, event.deviceId);
    if (event.type !== KeyType.Down) return false;
    const first = this.keyboard.press(event.keyCode, event.deviceId);
    if (!settings.enabled || direction === 0 || ReaderKeyboard.hasModifiers(event)) return false;
    // 面板或输入框里的按键放行（写想法、搜目录还要用方向键和空格）；
    // 焦点在网页上时，连按与面板打开时的按键也吃掉，免得网页自己再滚一次。
    const covered = this.keyTurnCovered() || !!this.annotationMode || !!this.imageViewer;
    if (covered && !fromWeb) return false;
    this.keyboard.consume(event.keyCode, event.deviceId);
    if (first && !covered && this.canTurnByKey()) this.turnByKey(direction);
    return true;
  }

  /** 没开键盘翻页时不动焦点。 */
  restoreKeyboardFocus(): void {
    this.keyboardFocus.restore(this.getUIContext(), EPUB_KEYBOARD_FOCUS_ID,
      (): boolean => this.alive && this.ready && this.visible && this.keyboardSettings.enabled &&
        !this.keyTurnCovered() && !this.annotationMode && !this.imageViewer);
  }

  // ---- 划线：与应用排版同一张表、同一份数据。位置记在应用排版的正文里（nativeText），
  // 网页里按“紧凑文字”找（EpubOriginalScript 的 marks / selection），所以两种排版划的线互相都看得到。

  private async loadAnnotations(): Promise<void> {
    try {
      this.annotationSettings = await ReaderAnnotationSettingsStore.load(getContext(this));
      this.annotationAutoPanel = this.annotationSettings.autoPanel;
      this.annotationShowNoteDot = this.annotationSettings.showNoteDot;
      this.annotations = await appDb.getBookAnnotations(this.bookUrl);
    } catch (error) {
      console.warn('[EpubOriginal] load annotations failed:', error);
    }
    this.refreshAnnotationMarks();
  }

  private refreshAnnotationMarks(): void {
    for (const slot of this.slots) {
      if (slot.ready && slot.chapter >= 0) this.pushAnnotationMarks(slot);
    }
  }

  /** 把这一章的划线交给网页去画；章节没有划线时也要发一次空表，清掉换章前画的线。 */
  private async pushAnnotationMarks(slot: EpubWebSlot): Promise<void> {
    const chapter = slot.chapter;
    const serial = slot.serial;
    const list = this.annotations.filter((annotation: BookAnnotation) => annotation.chapterIndex === chapter);
    const native = list.length > 0 ? await this.nativeText(chapter) : '';
    if (!this.alive || slot.chapter !== chapter || slot.serial !== serial) return;
    const marks: EpubAnnotationMark[] = [];
    for (const annotation of list) {
      const range = native ? BookAnnotationAnchor.resolve(annotation, native) : null;
      const mark = new EpubAnnotationMark();
      mark.id = annotation.id;
      mark.q = EpubOriginalPosition.compactOf(range ? native.substring(range[0], range[1]) : annotation.quote);
      if (!mark.q) continue;
      const prefix = EpubOriginalPosition.compactOf(annotation.prefix);
      mark.p = prefix.substring(Math.max(0, prefix.length - 16));
      mark.s = EpubOriginalPosition.compactOf(annotation.suffix).substring(0, 16);
      mark.f = native.length > 0 ? Math.max(0, Math.min(1, (range ? range[0] : annotation.start) / native.length)) : 0;
      mark.color = annotation.color;
      mark.style = annotation.style;
      mark.dot = this.annotationShowNoteDot && annotation.note.trim().length > 0;
      marks.push(mark);
    }
    this.runInSlot(slot, `__legado.marks(${JSON.stringify(JSON.stringify(marks))})`);
  }

  /**
   * 网页选中文字后的系统菜单，顺序与小说阅读页一致：划线 · 复制 · 笔记 · 摘录 · 系统其余项。
   * 网页里菜单回调给的范围没有意义，选区由脚本取。
   */
  private annotationMenuOptions(slotId: number): EditMenuOptions {
    return {
      onCreateMenu: (items: TextMenuItem[]): TextMenuItem[] => {
        const result: TextMenuItem[] = [{ id: TextMenuItemId.of(EPUB_ANNOTATE_MENU_ID), content: '划线' }];
        const copyItem = items.find((item: TextMenuItem) => item.id.equals(TextMenuItemId.COPY));
        if (copyItem) result.push(copyItem);
        result.push({ id: TextMenuItemId.of(EPUB_ANNOTATE_NOTE_MENU_ID), content: '笔记' });
        result.push({ id: TextMenuItemId.of(EPUB_EXCERPT_MENU_ID), content: '摘录' });
        for (const item of items) {
          if (!item.id.equals(TextMenuItemId.COPY)) result.push(item);
        }
        return result;
      },
      onMenuItemClick: (item: TextMenuItem, _range: TextRange): boolean => {
        const annotate = item.id.equals(TextMenuItemId.of(EPUB_ANNOTATE_MENU_ID));
        const excerpt = item.id.equals(TextMenuItemId.of(EPUB_EXCERPT_MENU_ID));
        if (annotate || excerpt || item.id.equals(TextMenuItemId.of(EPUB_ANNOTATE_NOTE_MENU_ID))) {
          this.annotateSelection(slotId, !annotate && !excerpt, excerpt);
          return true;
        }
        return false;
      }
    };
  }

  private async annotateSelection(slotId: number, withNote: boolean, excerpt: boolean = false): Promise<void> {
    const slot = this.slots[slotId];
    if (!slot.attached || !slot.ready || slot.chapter < 0) return;
    let picked: EpubSelectionInfo | null = null;
    try {
      const result = await slot.controller.runJavaScript(
        'window.__legado && __legado.selection ? __legado.selection() : ""');
      const raw = JSON.parse(result) as string;
      if (typeof raw === 'string' && raw) picked = JSON.parse(raw) as EpubSelectionInfo;
    } catch (error) {
      console.warn('[EpubOriginal] read selection failed:', error);
    }
    if (!picked || !picked.q) {
      HdsFeedback.showToast('这段文字无法划线');
      return;
    }
    await this.createAnnotation(slot, picked, withNote, excerpt);
  }

  /** excerpt 为真时是菜单里的“摘录”：划线同时收进我的摘录，不弹面板。 */
  private async createAnnotation(slot: EpubWebSlot, picked: EpubSelectionInfo, withNote: boolean,
    excerpt: boolean = false): Promise<void> {
    const book = this.book;
    if (!book) return;
    const chapter = slot.chapter;
    const native = await this.nativeText(chapter);
    const fraction = Math.max(0, Math.min(1, Number(picked.f) || 0));
    const located = native ? EpubOriginalPosition.locate(native, `${picked.q}`, `${picked.p || ''}`,
      `${picked.s || ''}`, fraction) : null;
    const annotation = new BookAnnotation();
    annotation.bookUrl = book.bookUrl;
    annotation.bookName = book.name;
    annotation.chapterIndex = chapter;
    annotation.chapterName = this.chapterTitleAt(chapter);
    const overlaps: BookAnnotation[] = [];
    if (located) {
      // 与应用排版相同：和已有划线重叠就合并成一条。
      let start = located[0];
      let end = located[1];
      const chapterAnnotations = this.annotations.filter((item: BookAnnotation) => item.chapterIndex === chapter);
      for (const range of BookAnnotationAnchor.resolveAll(chapterAnnotations, native)) {
        if (range.end <= start || range.start >= end) continue;
        overlaps.push(range.annotation);
        start = Math.min(start, range.start);
        end = Math.max(end, range.end);
      }
      BookAnnotationAnchor.capture(annotation, native, start, end);
    } else {
      // 应用排版的正文里没有这段（例如只在网页里出现的文字）：按网页里的文字记，应用排版里找不到就不画。
      annotation.quote = `${picked.text || ''}`.trim() || `${picked.q}`;
      annotation.prefix = `${picked.p || ''}`;
      annotation.suffix = `${picked.s || ''}`;
      annotation.start = Math.round(fraction * native.length);
      annotation.end = annotation.start + annotation.quote.length;
    }
    const notes: string[] = [];
    let mergedExcerpt = excerpt;
    for (const item of overlaps) {
      if (item.note.trim()) notes.push(item.note.trim());
      if (item.excerpt) mergedExcerpt = true;
    }
    const now = Date.now();
    annotation.color = this.annotationSettings.lastColor;
    annotation.style = this.annotationSettings.lastStyle;
    annotation.note = notes.join('\n');
    annotation.excerpt = mergedExcerpt;
    annotation.createTime = now;
    annotation.updateTime = now;
    try {
      annotation.id = await appDb.insertBookAnnotation(annotation);
      if (annotation.id > 0 && overlaps.length > 0) {
        await appDb.deleteBookAnnotationsById(overlaps.map((item: BookAnnotation): number => item.id));
      }
    } catch (error) {
      console.error('[EpubOriginal] save annotation failed:', error);
    }
    if (annotation.id <= 0) {
      HdsFeedback.showToast('划线保存失败');
      return;
    }
    const removed = new Set<number>(overlaps.map((item: BookAnnotation): number => item.id));
    this.annotations = this.annotations.filter((item: BookAnnotation) => !removed.has(item.id));
    this.annotations.push(annotation);
    if (annotation.excerpt) ReaderAnnotationShare.notifyExcerptsChanged();
    await this.pushAnnotationMarks(slot);
    if (slot.id !== this.frontSlot) return;
    if (excerpt) {
      HdsFeedback.showToast(overlaps.length > 0 ? '已与原有划线合并，并加入摘录' : '已加入摘录');
    } else if (withNote || this.annotationSettings.autoPanel) {
      if (overlaps.length > 0) HdsFeedback.showToast('已与原有划线合并');
      // 等网页画完再量划线的位置。
      setTimeout((): void => {
        this.openAnnotationAt(annotation, ReaderAnnotationLayerMode.PANEL, withNote);
      }, 120);
    } else {
      HdsFeedback.showToast(overlaps.length > 0 ? '已与原有划线合并' : '已划线');
    }
    this.refreshAnnotationMarks();
  }

  /** 点到网页里的划线：有笔记先看笔记，没有就打开面板。 */
  private openAnnotationById(id: number, bounds: string): void {
    const annotation = this.annotations.find((item: BookAnnotation) => item.id === id);
    if (!annotation || this.menuVisible || this.activePanel) return;
    this.openAnnotation(annotation, annotation.note.trim() ? ReaderAnnotationLayerMode.BUBBLE :
      ReaderAnnotationLayerMode.PANEL, false, bounds);
  }

  /** 先向网页要划线的位置再打开弹层。 */
  private async openAnnotationAt(annotation: BookAnnotation, mode: string, focusNote: boolean): Promise<void> {
    let bounds = '';
    const slot = this.front();
    try {
      const result = await slot.controller.runJavaScript(
        `window.__legado && __legado.annoRect ? __legado.annoRect(${annotation.id}) : ""`);
      const raw = JSON.parse(result) as string;
      if (typeof raw === 'string') bounds = raw;
    } catch (error) {
      console.warn('[EpubOriginal] annotation bounds failed:', error);
    }
    if (!this.alive) return;
    this.openAnnotation(annotation, mode, focusNote, bounds);
  }

  private openAnnotation(annotation: BookAnnotation, mode: string, focusNote: boolean, bounds: string): void {
    this.annotationActive = annotation;
    this.annotationColor = annotation.color;
    this.annotationStyle = annotation.style;
    this.annotationQuote = annotation.quote;
    this.annotationNoteSaved = annotation.note;
    this.annotationNoteDraft = annotation.note;
    this.annotationExcerpt = annotation.excerpt;
    this.annotationTimeText = ReaderAnnotationShare.timeLabel(annotation.updateTime || annotation.createTime);
    this.annotationFocusNote = focusNote;
    let parsed: EpubAnnotationBounds | null = null;
    try {
      parsed = bounds ? JSON.parse(bounds) as EpubAnnotationBounds : null;
    } catch (_) {
      parsed = null;
    }
    // 网页铺满整页宽，纵向夹在滚动模式的页眉页脚之间；脚本给的是网页可视区里的比例。
    const top = this.webInsetTop();
    const height = Math.max(1, this.viewHeight - top - this.webInsetBottom());
    if (parsed && Number.isFinite(Number(parsed.top))) {
      this.annotationAnchorTop = top + Number(parsed.top) * height;
      this.annotationAnchorBottom = top + Number(parsed.bottom) * height;
      this.annotationAnchorX = Number(parsed.x) * this.viewWidth;
    } else {
      this.annotationAnchorTop = this.viewHeight * 0.45;
      this.annotationAnchorBottom = this.viewHeight * 0.45;
      this.annotationAnchorX = this.viewWidth / 2;
    }
    this.annotationMode = mode;
  }

  private setAnnotationLook(color: string, style: string): void {
    const annotation = this.annotationActive;
    if (!annotation) return;
    annotation.color = BookAnnotationStyles.normalizeColor(color);
    annotation.style = BookAnnotationStyles.normalizeStyle(style);
    annotation.updateTime = Date.now();
    this.annotationColor = annotation.color;
    this.annotationStyle = annotation.style;
    this.annotationSettings.lastColor = annotation.color;
    this.annotationSettings.lastStyle = annotation.style;
    ReaderAnnotationSettingsStore.save(getContext(this), this.annotationSettings);
    this.saveAnnotation(annotation);
    this.refreshAnnotationMarks();
  }

  private async saveAnnotation(annotation: BookAnnotation): Promise<void> {
    try {
      await appDb.updateBookAnnotation(annotation);
    } catch (error) {
      console.error('[EpubOriginal] save annotation failed:', error);
      HdsFeedback.showToast('划线保存失败');
      return;
    }
    ReaderAnnotationShare.notifyExcerptsChanged();
  }

  private commitAnnotationNote(): void {
    const annotation = this.annotationActive;
    if (!annotation) return;
    const note = this.annotationNoteDraft.replace(/\s+$/, '');
    if (note === annotation.note) return;
    const hadNote = annotation.note.trim().length > 0;
    annotation.note = note;
    annotation.updateTime = Date.now();
    this.annotationNoteSaved = note;
    this.annotationTimeText = ReaderAnnotationShare.timeLabel(annotation.updateTime);
    this.saveAnnotation(annotation);
    if (hadNote !== (note.trim().length > 0)) this.refreshAnnotationMarks();
  }

  private closeAnnotationLayer(): void {
    if (this.annotationMode === ReaderAnnotationLayerMode.PANEL ||
      this.annotationMode === ReaderAnnotationLayerMode.EDITOR) {
      this.commitAnnotationNote();
    }
    this.annotationMode = ReaderAnnotationLayerMode.NONE;
    this.annotationActive = null;
    this.annotationFocusNote = false;
  }

  /** 擦除（面板里）与目录“笔记”页签里的删除共用。 */
  private async deleteAnnotation(annotation: BookAnnotation): Promise<boolean> {
    try {
      await appDb.deleteBookAnnotationsById([annotation.id]);
    } catch (error) {
      console.error('[EpubOriginal] delete annotation failed:', error);
      return false;
    }
    if (this.annotationActive?.id === annotation.id) {
      this.annotationMode = ReaderAnnotationLayerMode.NONE;
      this.annotationActive = null;
    }
    this.annotations = this.annotations.filter((item: BookAnnotation) => item.id !== annotation.id);
    this.refreshAnnotationMarks();
    if (annotation.excerpt) ReaderAnnotationShare.notifyExcerptsChanged();
    return true;
  }

  private isAnnotationMissing(annotation: BookAnnotation): boolean {
    const native = this.nativeTexts.get(annotation.chapterIndex);
    return native !== undefined && !!native && BookAnnotationAnchor.resolve(annotation, native) === null;
  }

  /** 目录“笔记”页签里点一条：与书签相同，按应用排版正文里的位置换成网页里的一段文字跳过去。 */
  private async openAnnotationFromList(annotation: BookAnnotation): Promise<void> {
    this.activePanel = '';
    this.menuVisible = false;
    const chapter = Math.max(0, Math.min(this.chapters.length - 1, annotation.chapterIndex));
    const native = await this.nativeText(chapter);
    const range = native ? BookAnnotationAnchor.resolve(annotation, native) : null;
    const target = new EpubOriginalTarget();
    const spot = EpubOriginalPosition.spotAt(native, range ? range[0] : annotation.start);
    if (spot.snippet) {
      target.kind = 'spot';
      target.snippet = spot.snippet;
      target.fraction = spot.fraction;
    }
    if (!range) HdsFeedback.showToast('原文已变化，已跳到划线原来的大致位置');
    if (!this.alive) return;
    if (chapter === this.chapterIndex) {
      if (target.kind === 'spot') this.run(`__legado.goSpot(${JSON.stringify(target.snippet)}, ${target.fraction})`);
      this.ttsUserMoved();
      return;
    }
    this.showChapter(chapter, target, 'fade');
  }

  @Builder
  annotationLayer() {
    ReaderAnnotationLayer({
      mode: this.annotationMode,
      color: this.annotationColor,
      styleId: this.annotationStyle,
      quote: this.annotationQuote,
      timeText: this.annotationTimeText,
      noteSaved: this.annotationNoteSaved,
      anchorTop: this.annotationAnchorTop,
      anchorBottom: this.annotationAnchorBottom,
      anchorX: this.annotationAnchorX,
      dark: this.darkMode,
      panelColor: this.solidPanelColor(),
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      safeTop: this.readerExtendToStatusBar ? 0 : this.statusBarHeight,
      safeBottom: this.navBarHeight,
      focusNote: this.annotationFocusNote,
      autoPanel: this.annotationAutoPanel,
      showNoteDot: this.annotationShowNoteDot,
      excerpt: this.annotationExcerpt,
      noteDraft: $annotationNoteDraft,
      onClose: (): void => this.closeAnnotationLayer(),
      onColor: (color: string): void => this.setAnnotationLook(color, this.annotationStyle),
      onStyle: (style: string): void => this.setAnnotationLook(this.annotationColor, style),
      onErase: (): void => {
        const annotation = this.annotationActive;
        if (!annotation) return;
        this.deleteAnnotation(annotation).then((deleted: boolean): void => {
          HdsFeedback.showToast(deleted ? '已擦除' : '擦除失败');
        });
      },
      onCopy: (): void => {
        const annotation = this.annotationActive;
        if (annotation) ReaderAnnotationShare.copy(annotation);
      },
      onShare: (): void => {
        const annotation = this.annotationActive;
        if (!annotation) return;
        this.commitAnnotationNote();
        this.closeAnnotationLayer();
        ReaderAnnotationShare.openPoster(annotation, this.book);
      },
      onExcerpt: (): void => {
        const annotation = this.annotationActive;
        if (!annotation) return;
        this.commitAnnotationNote();
        annotation.excerpt = !annotation.excerpt;
        annotation.updateTime = Date.now();
        this.annotationExcerpt = annotation.excerpt;
        this.saveAnnotation(annotation);
        HdsFeedback.showToast(annotation.excerpt ? '已加入摘录' : '已移出摘录');
      },
      onOpenConfig: (): void => {
        this.commitAnnotationNote();
        this.annotationMode = ReaderAnnotationLayerMode.CONFIG;
      },
      onEditNote: (): void => {
        const annotation = this.annotationActive;
        if (annotation) this.openAnnotationAt(annotation, ReaderAnnotationLayerMode.PANEL, true);
      },
      onExpand: (): void => {
        this.annotationMode = ReaderAnnotationLayerMode.EDITOR;
      },
      onEditorDone: (): void => this.closeAnnotationLayer(),
      onAutoPanelChange: (value: boolean): void => {
        this.annotationAutoPanel = value;
        this.annotationSettings.autoPanel = value;
        ReaderAnnotationSettingsStore.save(getContext(this), this.annotationSettings);
      },
      onShowNoteDotChange: (value: boolean): void => {
        this.annotationShowNoteDot = value;
        this.annotationSettings.showNoteDot = value;
        ReaderAnnotationSettingsStore.save(getContext(this), this.annotationSettings);
        this.refreshAnnotationMarks();
      }
    })
      .width('100%')
      .height('100%')
      .position({ x: 0, y: 0 })
      .zIndex(30)
  }

  // ---- 书签：与普通阅读页同一张表；位置记成普通阅读器正文里的偏移，两种排版都能定位 ----

  private async loadBookmarks(): Promise<void> {
    try {
      this.bookmarks = await appDb.getBookmarks(this.bookUrl);
    } catch (error) {
      console.warn('[EpubOriginal] load bookmarks failed:', error);
    }
  }

  private async addBookmark(): Promise<void> {
    if (!this.book || !this.ready) {
      HdsFeedback.showToast('当前没有可添加的阅读位置');
      return;
    }
    const chapter = this.chapterIndex;
    const page = this.pageIndex;
    const spot = this.spot;
    try {
      const offset = spot.snippet ? EpubOriginalPosition.offsetFor(await this.nativeText(chapter), spot) : 0;
      const duplicate = this.bookmarks.some((item: Bookmark): boolean =>
        item.chapterIndex === chapter && Math.abs(item.startPos - offset) < 24);
      if (duplicate) {
        HdsFeedback.showToast('当前阅读位置已添加书签');
        return;
      }
      const bookmark = new Bookmark();
      bookmark.bookUrl = this.book.bookUrl;
      bookmark.bookName = this.book.name;
      bookmark.bookAuthor = this.book.author;
      bookmark.chapterIndex = chapter;
      bookmark.chapterName = this.chapterTitleAt(chapter);
      bookmark.pageIndex = page;
      bookmark.startPos = offset;
      bookmark.endPos = offset;
      bookmark.content = await this.visiblePreview();
      bookmark.createTime = Date.now();
      bookmark.id = await appDb.insertBookmark(bookmark);
      await this.loadBookmarks();
      HdsFeedback.showToast('书签已添加');
    } catch (error) {
      console.error('[EpubOriginal] add bookmark failed:', error);
      HdsFeedback.showToast('添加书签失败');
    }
  }

  private async visiblePreview(): Promise<string> {
    const slot = this.front();
    if (!slot.attached) return '';
    try {
      const result = await slot.controller.runJavaScript('window.__legado ? __legado.preview() : ""');
      const text = JSON.parse(result) as string;
      return typeof text === 'string' ? text : '';
    } catch (error) {
      console.warn('[EpubOriginal] bookmark preview failed:', error);
      return '';
    }
  }

  /** 按书签里的正文偏移定位（普通阅读页加的书签也一样）；没有偏移的旧书签从章首开始。 */
  private async openBookmark(bookmark: Bookmark): Promise<void> {
    this.activePanel = '';
    this.menuVisible = false;
    const chapter = Math.max(0, Math.min(this.chapters.length - 1, bookmark.chapterIndex));
    const target = new EpubOriginalTarget();
    if (bookmark.startPos > 0) {
      const spot = EpubOriginalPosition.spotAt(await this.nativeText(chapter), bookmark.startPos);
      if (spot.snippet) {
        target.kind = 'spot';
        target.snippet = spot.snippet;
        target.fraction = spot.fraction;
      }
    }
    if (!this.alive) return;
    if (chapter === this.chapterIndex) {
      if (target.kind === 'spot') this.run(`__legado.goSpot(${JSON.stringify(target.snippet)}, ${target.fraction})`);
      else this.run('__legado.goPage(0, false)');
      this.ttsUserMoved();
      return;
    }
    this.showChapter(chapter, target, 'fade');
  }

  /** 书签长按菜单（多选、删除）画在整页上，动作回到面板里执行，与普通阅读页相同。 */
  private openBookmarkActions(bookmark: Bookmark, globalX: number, globalY: number): void {
    this.bookmarkActionX = globalX;
    this.bookmarkActionY = globalY;
    this.pendingBookmark = bookmark;
    this.showBookmarkActions = true;
  }

  private closeBookmarkActions(): void {
    this.showBookmarkActions = false;
    this.pendingBookmark = null;
  }

  @Builder
  bookmarkActionMenu() {
    Column() {
      PopupMenuAction($r('sys.symbol.checkmark_circle'), '多选', ThemeRuntime.primaryTextColor(this.darkMode), () => {
        const bookmark = this.pendingBookmark;
        this.closeBookmarkActions();
        if (bookmark) this.tocController.enterBookmarkMultiSelect(bookmark.id);
      })
      PopupMenuAction($r('sys.symbol.trash'), '删除', ThemeRuntime.dangerColor(this.darkMode), () => {
        const bookmark = this.pendingBookmark;
        this.closeBookmarkActions();
        if (bookmark) this.tocController.deleteBookmark(bookmark);
      })
    }
    .width(220)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  /** 与普通阅读页 openCurrentBookDetail 相同的参数，从目录面板顶部的书名进入。 */
  private async openBookDetail(): Promise<void> {
    const book = this.book;
    if (!book) return;
    try {
      await this.saveProgress(true);
      this.activePanel = '';
      await this.getUIContext().getRouter().pushUrl({
        url: 'pages/SearchBookDetail',
        params: {
          bookUrl: book.bookUrl,
          tocUrl: book.tocUrl,
          origin: book.origin,
          originName: book.originName,
          name: book.name,
          author: book.author,
          kind: book.kind,
          status: book.status,
          coverUrl: book.customCoverUrl || book.coverUrl,
          intro: book.customIntro || book.intro,
          latestChapterTitle: book.latestChapterTitle,
          updateTime: book.updateTime,
          wordCount: book.wordCount,
          type: `${book.type}`,
          variable: book.variable,
          readerBookUrl: book.bookUrl,
          promptAddToShelfOnBack: 'false'
        }
      });
    } catch (error) {
      console.error('[EpubOriginal] open book detail failed:', error);
      HdsFeedback.showToast('打开书籍详情失败');
    }
  }

  private volumeTurnOn(): boolean {
    return ReaderInputScopes.includes(this.volumeTurnScope, ReaderInputKind.NOVEL);
  }

  private smartKeyTurnOn(): boolean {
    return ReaderInputScopes.includes(this.smartKeyTurnScope, ReaderInputKind.NOVEL);
  }

  /** 与普通阅读页同一个“小说”类开关；订阅由 scope 的 @Watch 重新决定。 */
  private setVolumeTurnPage(enabled: boolean): void {
    ReaderInputScopes.toggle(this.getUIContext().getHostContext() as Context, ReaderInputScopes.KEY_VOLUME_TURN,
      ReaderInputKind.NOVEL, enabled)
      .catch((error: Error): void => console.error('[EpubOriginal] save volume turn failed:', error));
  }

  private setSmartKeyTurnPage(enabled: boolean): void {
    ReaderInputScopes.toggle(this.getUIContext().getHostContext() as Context, ReaderInputScopes.KEY_SMART_KEY_TURN,
      ReaderInputKind.NOVEL, enabled)
      .catch((error: Error): void => console.error('[EpubOriginal] save smart key turn failed:', error));
  }

  private activateBrightness(): void {
    this.brightnessReady = false;
    this.brightnessSession.activate(this.getUIContext().getHostContext() as Context, (value: number): void => {
      this.brightnessValue = value;
      if (value >= 0) this.lastManualBrightness = value;
      this.brightnessReady = true;
    }, (): void => HdsFeedback.showToast('阅读亮度设置失败，请稍后重试'));
  }

  private setBrightness(value: number, persist: boolean): void {
    this.brightnessValue = value;
    if (value >= 0) this.lastManualBrightness = value;
    this.brightnessSession.set(value, persist);
  }

  /** 与普通阅读页 applyReaderScreenTimeout 相同：0 跟随系统，正数为无操作后保持常亮的分钟数，其余一直常亮。 */
  private applyScreenTimeout(): void {
    if (this.screenTimeoutTimer >= 0) {
      clearTimeout(this.screenTimeoutTimer);
      this.screenTimeoutTimer = -1;
    }
    const serial = ++this.screenTimeoutSerial;
    const minutes = this.screenTimeoutMinutes;
    if (!this.visible || minutes === ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM) {
      this.setKeepScreenOn(false, serial);
      return;
    }
    this.setKeepScreenOn(true, serial);
    if (minutes > 0) {
      this.screenTimeoutTimer = setTimeout((): void => {
        this.screenTimeoutTimer = -1;
        if (serial === this.screenTimeoutSerial) this.setKeepScreenOn(false, serial);
      }, minutes * 60 * 1000);
    }
  }

  /** 有操作时重新计时。 */
  private refreshScreenTimeout(): void {
    if (this.visible && this.screenTimeoutMinutes > 0) this.applyScreenTimeout();
  }

  private releaseScreenTimeout(): void {
    if (this.screenTimeoutTimer >= 0) {
      clearTimeout(this.screenTimeoutTimer);
      this.screenTimeoutTimer = -1;
    }
    this.setKeepScreenOn(false, ++this.screenTimeoutSerial);
  }

  private setKeepScreenOn(enabled: boolean, serial: number): void {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    window.getLastWindow(context).then((mainWindow: window.Window): void => {
      if (serial !== this.screenTimeoutSerial) return;
      mainWindow.setWindowKeepScreenOn(enabled).catch((error: Error): void => {
        console.warn('[EpubOriginal] keep screen on failed:', error);
      });
    }).catch((error: Error): void => { console.warn('[EpubOriginal] window failed:', error); });
  }

  @Builder
  layoutElementDialogContent() {
    ReaderLayoutElementSettingsPanel({
      comicMode: false,
      showReadingActions: true,
      showAutoScrollAction: false,
      dark: this.appDark(),
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      subTextColor: ThemeRuntime.subTextColor(this.darkMode),
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      onClose: (): void => {
        this.showLayoutElements = false;
      }
    })
  }

  syncLayoutElementDialog(): void {
    this.layoutElementDialog.sync(this.getUIContext(), this.showLayoutElements, (): void => {
      this.layoutElementDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.darkMode),
      warnTag: '显示布局元素设置失败:',
      onDismiss: (): void => {
        this.showLayoutElements = false;
      }
    });
  }

  private appDark(): boolean {
    return this.darkMode;
  }

  private openLayoutElements(): void {
    this.activePanel = '';
    this.showLayoutElements = true;
  }

  // ---- 快速跳转：与普通阅读页相同，松手直接跳，胶囊上的撤销键回到第一次跳走前的位置 ----

  private quickJump(mode: string, value: number): void {
    if (this.jumpBusy || !this.ready || this.chapters.length === 0) return;
    const count = this.chapters.length;
    let chapter = this.chapterIndex;
    let ratio = -1;
    if (mode === 'percent') {
      const target = this.percentTarget(value);
      chapter = target.chapterIndex;
      ratio = target.chapterRatio;
    } else if (mode === 'page') {
      const page = Math.max(0, Math.min(Math.round(value), this.pageCount - 1));
      if (page === this.pageIndex) return;
      this.rememberQuickJumpOrigin();
      this.run(`__legado.goPage(${page}, false)`);
      this.ttsUserMoved();
      return;
    } else {
      chapter = Math.max(0, Math.min(count - 1, Math.round(value)));
      if (chapter === this.chapterIndex && this.pageIndex === 0) return;
    }
    this.rememberQuickJumpOrigin();
    const target = new EpubOriginalTarget();
    if (ratio > 0) {
      target.kind = 'spot';
      target.fraction = ratio;
    }
    if (chapter === this.chapterIndex && ratio >= 0) {
      this.run(`__legado.goSpot('', ${ratio})`);
      this.ttsUserMoved();
    } else {
      this.showChapter(chapter, target, 'fade');
    }
  }

  /** 全书百分比对应的章节位置，与页脚、菜单显示的百分比同一口径。 */
  private percentTarget(percent: number): ReaderQuickJumpTarget {
    return ReaderQuickJumpModel.fromPercent(percent, this.chapters.length,
      BookContentProgress.startsOf(this.bookUrl, this.chapters.length));
  }

  /** 这一章在全书里的起止，见 BookContentProgress；空数组表示各章等权。 */
  private bookSpan(chapterIndex: number): number[] {
    return this.bookContentScaleRevision >= 0 ?
      BookContentProgress.span(this.book, chapterIndex, this.chapterCount) : [];
  }

  /** 左右箭头的上一章、下一章也算一次跳转。 */
  private quickJumpStep(direction: number): void {
    const index = this.chapterIndex + direction;
    if (this.jumpBusy || !this.ready || index < 0 || index >= this.chapters.length) return;
    this.rememberQuickJumpOrigin();
    this.goChapter(index);
  }

  private rememberQuickJumpOrigin(): void {
    if (this.quickJumpUndoChapter >= 0) return;
    const spot = new EpubOriginalSpot();
    spot.snippet = this.spot.snippet;
    spot.fraction = this.spot.fraction;
    this.quickJumpUndoSpot = spot;
    this.quickJumpUndoPage = this.pageIndex;
    this.quickJumpUndoChapter = this.chapterIndex;
  }

  private undoQuickJump(): void {
    const chapter = this.quickJumpUndoChapter;
    if (chapter < 0 || this.jumpBusy || !this.ready) return;
    this.quickJumpUndoChapter = -1;
    if (chapter >= this.chapters.length) return;
    const spot = this.quickJumpUndoSpot;
    if (chapter === this.chapterIndex) {
      if (spot.snippet) this.run(`__legado.goSpot(${JSON.stringify(spot.snippet)}, ${spot.fraction})`);
      else this.run(`__legado.goPage(${this.quickJumpUndoPage}, false)`);
      this.ttsUserMoved();
      return;
    }
    const target = new EpubOriginalTarget();
    if (spot.snippet) {
      target.kind = 'spot';
      target.snippet = spot.snippet;
      target.fraction = spot.fraction;
    }
    this.showChapter(chapter, target, 'fade');
  }

  private chapterTitleAt(index: number): string {
    const chapter = this.chapters[index];
    return chapter && chapter.title ? chapter.title : `第${index + 1}章`;
  }

  /** 普通阅读器的章节正文，只用来换算位置。 */
  private async nativeText(index: number): Promise<string> {
    const cached = this.nativeTexts.get(index);
    if (cached !== undefined) return cached;
    let text = '';
    try {
      text = await appDb.getCachedChapterContent(this.bookUrl, index);
      if (!text && this.book && this.chapters[index]) {
        text = await LocalChapterContentLoader.load(this.book, this.chapters[index]);
      }
    } catch (error) {
      console.warn('[EpubOriginal] native text failed:', error);
    }
    if (this.nativeTexts.size >= 4) this.nativeTexts.clear();
    this.nativeTexts.set(index, text || '');
    return text || '';
  }

  private createSlot(id: number): EpubWebSlot {
    const slot = new EpubWebSlot(id, new EpubOriginalBridge(
      (count: number, page: number): void => this.onSlotReady(id, count, page),
      (json: string): void => this.onPosition(id, json),
      (x: number, y: number): void => { if (id === this.frontSlot) this.onTap(x, y); },
      (href: string, note: boolean, x: number, y: number): void => {
        if (id === this.frontSlot) this.onLink(href, note, x, y);
      },
      (direction: number): void => { if (id === this.frontSlot) this.onEdge(direction); },
      (token: number, moved: boolean, page: number, count: number): void => {
        this.onStepped(token, moved, page, count);
      },
      (json: string): void => this.onGallery(id, json),
      (src: string, title: string): void => { if (id === this.frontSlot) this.onMedia(src, title); }));
    slot.bridge.onAnnotation = (annotationId: number, bounds: string): void => {
      if (id === this.frontSlot) this.openAnnotationById(annotationId, bounds);
    };
    slot.bridge.onImage = (src: string, json: string): void => {
      if (id === this.frontSlot) this.openImageViewer(src, json);
    };
    return slot;
  }

  private front(): EpubWebSlot {
    return this.slots[this.frontSlot];
  }

  private back(): EpubWebSlot {
    return this.slots[1 - this.frontSlot];
  }

  private applyChapterState(index: number): void {
    this.chapterIndex = index;
    this.chapterTitle = this.chapterTitleAt(index);
    this.fullscreenFront = this.isFullscreenChapter(index);
  }

  /** 读 OPF 里的多看扩展（全屏页、“~slim”图）；读不到就当没有。 */
  private async readDuokanPackage(): Promise<EpubDuokanPackage> {
    try {
      const container = await LocalChapterContentLoader.readHtmlFile(`${this.extractRoot}/META-INF/container.xml`);
      const opfPath = EpubDuokanExtensions.opfPath(container);
      if (!opfPath || !LocalBookService.exists(`${this.extractRoot}/${opfPath}`)) return new EpubDuokanPackage();
      const opf = await LocalChapterContentLoader.readHtmlFile(`${this.extractRoot}/${opfPath}`);
      this.fixedPackage = EpubFixedLayout.parsePackage(opf, opfPath);
      return EpubDuokanExtensions.parsePackage(opf, opfPath);
    } catch (error) {
      console.warn('[EpubOriginal] read duokan package failed:', error);
      return new EpubDuokanPackage();
    }
  }

  /** 这一章用到的文件（相对解压目录）。 */
  private chapterPaths(index: number): string[] {
    const chapter = this.chapters[index];
    if (!chapter) return [];
    let segments = EpubChapterPlanner.decodeSegments(chapter.variable);
    if (segments.length === 0) {
      const whole = new EpubChapterSegment();
      whole.path = EpubHtmlConverter.normalizePath(EpubHtmlConverter.withoutFragment(chapter.resourceUrl || ''));
      segments = [whole];
    }
    const paths: string[] = [];
    for (const segment of segments) {
      const absolute = EpubHtmlConverter.normalizePath(segment.path);
      if (absolute.startsWith(`${this.extractRoot}/`)) paths.push(absolute.substring(this.extractRoot.length + 1));
    }
    return paths;
  }

  /** 固定版式章节：这一章的文件都是 pre-paginated 页。 */
  private isFixedChapter(index: number): boolean {
    if (!this.fixedPackage.fixed) return false;
    const paths = this.chapterPaths(index);
    return paths.length > 0 && paths.every((path: string): boolean => this.fixedPackage.isFixed(path));
  }

  /** 当前是从右往左翻的固定版式页：点按、按键、滑动的左右方向反过来（翻页层的方向是屏幕上的方向）。 */
  private fixedRtl(): boolean {
    return this.fixedPackage.rtl && this.isFixedChapter(this.chapterIndex);
  }

  /** 阅读方向（1 往后读）↔ 翻页层的屏幕方向；从右往左翻的书两者相反。 */
  private screenDirection(direction: number): number {
    return this.fixedRtl() ? -direction : direction;
  }

  /**
   * 固定版式章节的排页信息：各页大小（页面声明 → 书的统一大小 → 页里唯一那张图的尺寸）与单页、对开两种排法。
   * 整本第一页（封面）单独一屏。
   */
  private async fixedConfig(index: number, pieces: EpubOriginalPiece[]): Promise<EpubFixedScriptConfig> {
    const config = new EpubFixedScriptConfig();
    for (const piece of pieces) {
      let size = EpubFixedLayout.pageSize(piece.html);
      if ((size[0] <= 0 || size[1] <= 0) && this.fixedPackage.width > 0 && this.fixedPackage.height > 0) {
        size = [this.fixedPackage.width, this.fixedPackage.height];
      }
      if (size[0] <= 0 || size[1] <= 0) {
        const image = this.singleImageOf(piece);
        if (image) {
          const natural = await LocalChapterContentLoader.imageSize(`${this.extractRoot}/${image}`);
          if (natural[0] > 0 && natural[1] > 0) size = natural;
        }
      }
      config.pages.push(size);
    }
    const toArray = (view: EpubFixedView): number[] => [view.left, view.right, view.center];
    config.single = EpubFixedLayout.singleViews(pieces.length).map(toArray);
    const cover = pieces.length > 0 && pieces[0].path === this.fixedPackage.firstPath;
    config.spread = EpubFixedLayout.spreadViews(pieces.map((piece: EpubOriginalPiece): string =>
      this.fixedPackage.sideOf(piece.path)), this.fixedPackage.rtl, cover).map(toArray);
    config.canSpread = !this.fixedPackage.noSpread;
    return config;
  }

  /** 页里只有一张图（常见于漫画式绘本）时那张图的路径（相对解压目录）；否则空串。 */
  private singleImageOf(piece: EpubOriginalPiece): string {
    if (EpubHtmlConverter.isImagePath(piece.path)) return piece.path;
    const pattern = /<(?:img|image)\b[^>]*>/gi;
    const tags = piece.html.match(pattern) || [];
    if (tags.length !== 1) return '';
    const src = EpubHtmlConverter.findHtmlAttribute(tags[0], ['src', 'xlink:href', 'href']);
    if (!src || /^(?:data:|https?:)/i.test(src)) return '';
    const resolved = EpubHtmlConverter.resolvePath(EpubOriginalDocument.directoryOf(piece.path),
      EpubHtmlConverter.decodeEntities(src));
    return resolved.replace(/^\/+/, '');
  }

  /** 多看全屏页：这一章的文件都标了 duokan-page-fullscreen（一般是封面）。 */
  private isFullscreenChapter(index: number): boolean {
    if (this.duokan.fullscreen.length === 0) return false;
    const paths = this.chapterPaths(index);
    return paths.length > 0 && paths.every((path: string): boolean => this.duokan.fullscreen.includes(path));
  }

  /** 预载的章节只有在版式完全相同时才能直接拿来显示。 */
  private layoutKey(): string {
    const margins = this.margins();
    return `${this.paged ? 1 : 0}_${this.zoom}_${this.darkMode ? 1 : 0}_${margins.top}_${margins.bottom}_` +
      `${margins.left}_${margins.right}_${this.webInsetTop()}_${this.webInsetBottom()}_${this.readerFontOption()}_` +
      `${this.fontScope}_` +
      `${this.darkMode ? ReaderNightImage.normalize(this.nightImageMode) : ''}_${this.readerDoublePage ? 1 : 0}_` +
      `${Math.round(this.viewWidth)}x${Math.round(this.viewHeight)}`;
  }

  /** 把一章拼好交给某个槽位的网页组件；载好后由 onSlotReady 接着处理。 */
  private async loadInto(slot: EpubWebSlot, index: number, target: EpubOriginalTarget): Promise<void> {
    const chapter = this.chapters[index];
    if (!chapter) return;
    const serial = ++this.loadSerial;
    slot.serial = serial;
    slot.galleryZones = [];
    slot.galleryKey = '';
    slot.chapter = index;
    slot.targetKind = target.kind;
    slot.layoutKey = this.layoutKey();
    slot.ready = false;
    let segments = EpubChapterPlanner.decodeSegments(chapter.variable);
    if (segments.length === 0) {
      const whole = new EpubChapterSegment();
      whole.path = EpubHtmlConverter.normalizePath(EpubHtmlConverter.withoutFragment(chapter.resourceUrl || ''));
      segments = [whole];
    }
    const relative: EpubChapterSegment[] = [];
    const pieces: EpubOriginalPiece[] = [];
    const loaded = new Set<string>();
    for (const segment of segments) {
      const absolute = EpubHtmlConverter.normalizePath(segment.path);
      if (!absolute.startsWith(`${this.extractRoot}/`) || !LocalBookService.exists(absolute)) continue;
      const path = absolute.substring(this.extractRoot.length + 1);
      const piece = new EpubChapterSegment();
      piece.path = path;
      piece.startId = segment.startId;
      piece.endId = segment.endId;
      relative.push(piece);
      if (loaded.has(path)) continue;
      loaded.add(path);
      const file = new EpubOriginalPiece();
      file.path = path;
      if (EpubHtmlConverter.isImagePath(path) && this.fixedPackage.isFixed(path)) {
        // 固定版式里直接放图片的页：图片铺满整页（页面大小就是图片大小）。
        const name = path.substring(path.lastIndexOf('/') + 1);
        file.html = '<html><head></head><body style="margin:0"><img src="' + encodeURIComponent(name) +
          '" style="display:block;width:100%;height:100%"/></body></html>';
      } else if (EpubHtmlConverter.isImagePath(path)) {
        // spine 里直接放图片的书：包一层页面，图片按一屏大小居中。
        const name = path.substring(path.lastIndexOf('/') + 1);
        file.html = `<html><body><div style="text-align:center"><img src="${encodeURIComponent(name)}" ` +
          'style="max-width:100%"/></div></body></html>';
      } else {
        try {
          file.html = await LocalChapterContentLoader.readHtmlFile(absolute);
        } catch (error) {
          console.warn('[EpubOriginal] read chapter file failed:', path, error);
          file.html = '';
        }
      }
      pieces.push(file);
    }
    if (serial !== slot.serial || !this.alive) return;
    const options = new EpubOriginalLayoutOptions();
    options.paged = this.paged;
    options.nativeTurn = true;
    options.readerFont = this.readerFontOption();
    options.readerFontBodyOnly = this.fontScope !== EpubOriginalFont.SCOPE_ALL;
    options.spread = this.readerDoublePage;
    options.forceDark = this.darkMode;
    options.nightImage = this.nightImageMode;
    options.margins = this.margins();
    options.target = target;
    const music = EpubAudioPlayer.state();
    options.mediaSrc = music.src;
    options.mediaState = music.state;
    // 多看全屏页：不留页边距（页眉页脚也不显示，见 fullscreenFront），单张图铺满屏幕，瘦长屏幕换用“~slim”图。
    if (this.isFullscreenChapter(index)) {
      options.fullscreen = true;
      options.margins = EpubOriginalMargins.none();
      for (let i = 0; i < this.duokan.slimFrom.length; i++) {
        options.slimFrom.push(EpubOriginalDocument.urlFor(this.duokan.slimFrom[i]));
        options.slimTo.push(EpubOriginalDocument.urlFor(this.duokan.slimTo[i]));
      }
    }
    let html = '';
    if (this.isFixedChapter(index)) {
      options.fixed = await this.fixedConfig(index, pieces);
      options.fixedBackground = ThemeRuntime.pageColor(this.darkMode);
      if (serial !== slot.serial || !this.alive) return;
      html = EpubOriginalDocument.buildFixed(pieces, EpubOriginalScript.injection(options), chapter.title || this.title);
    } else {
      html = EpubOriginalDocument.build(pieces, relative, EpubOriginalScript.injection(options),
        chapter.title || this.title);
    }
    const url = EpubOriginalDocument.chapterUrl(index, serial);
    // 只留两个槽位正在用的章节文档。
    const keep = this.slots[1 - slot.id].url;
    for (const key of Array.from(this.documents.keys())) {
      if (key !== keep) this.documents.delete(key);
    }
    this.documents.set(url, html);
    slot.url = url;
    this.navigate(slot, url);
  }

  /**
   * 换到某一章：后面的槽位若已预载好同一章、同一种停靠位置且版式没变，直接切过去；
   * 否则先在后面载入，载好再切。切换期间前面的页面一直留在屏幕上。
   */
  private showChapter(index: number, target: EpubOriginalTarget, transition: string): void {
    if (index < 0 || index >= this.chapters.length) return;
    // 同一章重载（改字体、换尺寸）不算翻页。
    if (index !== this.chapterIndex) this.navigatedSinceOpen = true;
    this.showNotePopup = false;
    if (this.preloadTimer >= 0) {
      clearTimeout(this.preloadTimer);
      this.preloadTimer = -1;
    }
    const back = this.back();
    const matches = back.chapter === index && back.layoutKey === this.layoutKey() &&
      (target.kind === 'start' || target.kind === 'end') && back.targetKind === target.kind;
    this.pendingSlot = back.id;
    this.pendingTransition = transition;
    this.pendingStartedAt = Date.now();
    this.loading = true;
    if (matches && back.ready) {
      this.onSlotReady(back.id, back.pageCount, back.pageIndex);
      return;
    }
    this.armSpinner();
    if (matches && back.url) {
      // 预载还在进行：等它载好，不再重载一遍。
      this.armReadyTimer(back.id, back.serial);
      return;
    }
    this.armReadyTimer(back.id, this.loadSerial + 1);
    this.loadInto(back, index, target);
  }

  private armSpinner(): void {
    if (this.spinnerTimer >= 0) clearTimeout(this.spinnerTimer);
    this.spinnerTimer = setTimeout((): void => {
      this.spinnerTimer = -1;
      if (this.alive && this.loading) this.spinnerVisible = true;
    }, SPINNER_DELAY_MS);
  }

  private stopSpinner(): void {
    if (this.spinnerTimer >= 0) {
      clearTimeout(this.spinnerTimer);
      this.spinnerTimer = -1;
    }
    this.loading = false;
    this.spinnerVisible = false;
  }

  /**
   * 网页正文的页边距。翻页模式下网页铺满整屏，上下边距让出页眉页脚（与普通阅读页的占位算法相同），
   * 书的背景一直铺到屏幕边缘；滚动模式下网页本身夹在页眉页脚之间（webInsetTop / webInsetBottom），
   * 免得正文滚到页眉页脚底下。
   */
  private margins(): EpubOriginalMargins {
    const margins = new EpubOriginalMargins();
    margins.left = this.sideMargin(true);
    margins.right = this.sideMargin(false);
    const top = this.verticalMargin(true);
    const bottom = this.verticalMargin(false);
    if (this.paged) {
      margins.top = Math.round(this.headerBand() + top);
      margins.bottom = Math.round(this.footerBand() + bottom);
    } else {
      margins.top = Math.round((this.headerShown() ? 0 : this.headerBand()) + top);
      margins.bottom = Math.round((this.footerShown() ? 0 : this.footerBand()) + bottom);
    }
    return margins;
  }

  /** 左右边距（应用排版的设置值）；两边加起来太宽时按比例收，至少留 120vp 给正文。 */
  private sideMargin(left: boolean): number {
    const rawLeft = Math.max(0, Number(this.readerMarginLeft) || 0);
    const rawRight = Math.max(0, Number(this.readerMarginRight) || 0);
    const allowed = Math.max(0, this.viewWidth - 120);
    const total = rawLeft + rawRight;
    const scale = total > allowed && total > 0 ? allowed / total : 1;
    return Math.round((left ? rawLeft : rawRight) * scale);
  }

  private verticalMargin(top: boolean): number {
    const value = Math.max(0, Number(top ? this.readerMarginTop : this.readerMarginBottom) || 0);
    return Math.min(value, Math.max(0, this.viewHeight * 0.3));
  }

  /**
   * 正文上方让出的高度（不含上边距）：有页眉时到页眉下沿再加一点间距，间距不超过上边距
   * （与普通阅读页相同，上边距调到 0 时正文紧贴页眉）；没有页眉时是状态栏。
   */
  private headerBand(): number {
    if (this.headerShown()) {
      const config = this.infoBarConfig();
      return this.headerTopInset() + config.headerLineHeight() + config.headerExtraHeight() +
        Math.min(4, this.verticalMargin(true));
    }
    return this.readerExtendToStatusBar ? 0 : this.statusBarHeight;
  }

  /** 正文下方让出的高度（不含下边距）：有页脚时到页脚上沿再加间距；没有页脚时让开手势条。 */
  private footerBand(): number {
    const bottom = this.verticalMargin(false);
    if (this.footerShown()) {
      return this.footerBottomInset() + this.footerLineHeight() + this.infoBarConfig().footerExtraHeight() +
        Math.min(INFO_BAR_CONTENT_GAP, bottom);
    }
    const lift = ReaderInfoBarConfig.footerBaseInset(this.navBarHeight);
    return lift + Math.min(Math.max(0, this.navBarHeight - lift), bottom);
  }

  /** 网页此刻是否并排两栏：与 EpubOriginalScript.SPREAD_MEDIA 同一规则（翻页模式下网页铺满本页）。 */
  private spreadActive(): boolean {
    if (!this.paged || !this.readerDoublePage) return false;
    return ReaderPageTurnAnimation.wideViewport(this.viewWidth, this.viewHeight);
  }

  private webInsetTop(): number {
    return !this.paged && this.headerShown() ? Math.round(this.headerBand()) : 0;
  }

  private webInsetBottom(): number {
    return !this.paged && this.footerShown() ? Math.round(this.footerBand()) : 0;
  }

  /**
   * 交给网页样式的字体（EpubOriginalLayoutOptions.readerFont）：书本字体为空串；系统黑体/宋体为 'sans'/'serif'；
   * 字体文件给虚拟站点地址。阅读字体没有文件时用系统黑体；选中的上传字体被删了就退回书本字体（面板也显示书本字体）。
   */
  private readerFontOption(): string {
    const choice = this.fontChoice;
    if (choice === EpubOriginalFont.SERIF) {
      return this.systemSerifPath() ? EpubOriginalDocument.readerFontUrl(EpubOriginalFont.SYSTEM_SERIF_NAME) : choice;
    }
    if (choice === EpubOriginalFont.SANS) return choice;
    if (choice === EpubOriginalFont.READER) {
      const path = this.readerFontFilePath;
      return path && LocalBookService.exists(path) ?
        EpubOriginalDocument.readerFontUrl(EpubOriginalFont.fileNameOfPath(path)) : EpubOriginalFont.SANS;
    }
    const fileName = EpubOriginalFont.fileNameOf(choice);
    return fileName && this.readerFontPath(fileName) ? EpubOriginalDocument.readerFontUrl(fileName) : '';
  }

  /** 已上传的字体，与应用排版字体设置页同样只列文件还在的；页面每次重绘都会问，按原始串缓存。 */
  private customFonts(): ReaderCustomFontItem[] {
    const raw = (this.readerCustomFontsRaw || '').trim();
    if (raw === this.customFontsCacheRaw) return this.customFontsCache;
    let fonts: ReaderCustomFontItem[] = [];
    if (raw) {
      try {
        const parsed = JSON.parse(raw) as ReaderCustomFontData | ReaderCustomFontItem[];
        const source = Array.isArray(parsed) ? parsed as ReaderCustomFontItem[] :
          ((parsed as ReaderCustomFontData).fonts || []);
        fonts = source.filter((item: ReaderCustomFontItem): boolean =>
          !!item && !!item.filePath && LocalBookService.exists(item.filePath));
      } catch (_) {
        fonts = [];
      }
    }
    this.customFontsCacheRaw = raw;
    this.customFontsCache = fonts;
    return fonts;
  }

  /** 虚拟站点里的字体文件名对应的本机路径：阅读字体或某款上传字体；找不到为空串。 */
  private readerFontPath(fileName: string): string {
    if (fileName === EpubOriginalFont.SYSTEM_SERIF_NAME) return this.systemSerifPath();
    const path = this.readerFontFilePath;
    if (path && EpubOriginalFont.fileNameOfPath(path) === fileName && LocalBookService.exists(path)) return path;
    const font = this.customFonts().find((item: ReaderCustomFontItem): boolean =>
      EpubOriginalFont.fileNameOfPath(item.filePath) === fileName);
    return font ? font.filePath : '';
  }

  /** 系统自带的书宋字体文件（见 EpubOriginalFont.SERIF_STACK 为什么不按名字用）；没有为空串。 */
  private systemSerifPath(): string {
    if (this.systemSerifPathCache === undefined) {
      this.systemSerifPathCache = EpubOriginalFont.SYSTEM_SERIF_FILES.find((path: string): boolean =>
        LocalBookService.exists(path)) || '';
    }
    return this.systemSerifPathCache;
  }

  /** 面板“字体”下拉的取值，与 fontChoiceLabels 一一对应。 */
  private fontChoiceValues(): string[] {
    const values: string[] = [EpubOriginalFont.NONE, EpubOriginalFont.READER, EpubOriginalFont.SANS,
      EpubOriginalFont.SERIF];
    for (const font of this.customFonts()) {
      values.push(EpubOriginalFont.fileChoice(EpubOriginalFont.fileNameOfPath(font.filePath)));
    }
    return values;
  }

  private fontChoiceLabels(): string[] {
    const readerName = this.readerFontFilePath ? (this.readerFontSourceName || '自定义字体') : '系统字体';
    const labels: string[] = ['书本字体', `阅读字体（${readerName}）`, '系统黑体', '系统宋体'];
    for (const font of this.customFonts()) {
      labels.push(ReaderFontHelper.resolveDisplayName(font.sourceName || font.familyName, font.filePath));
    }
    return labels;
  }

  private fontChoiceIndex(): number {
    return Math.max(0, this.fontChoiceValues().indexOf(this.fontChoice));
  }

  private setFontChoice(index: number): void {
    const values = this.fontChoiceValues();
    if (index < 0 || index >= values.length || values[index] === this.fontChoice) return;
    this.fontChoice = values[index];
    this.reloadAtCurrentSpot();
    this.scheduleSave();
  }

  private setFontBodyOnly(bodyOnly: boolean): void {
    const scope = bodyOnly ? EpubOriginalFont.SCOPE_BODY : EpubOriginalFont.SCOPE_ALL;
    if (scope === this.fontScope) return;
    this.fontScope = scope;
    if (this.fontChoice) this.reloadAtCurrentSpot();
    this.scheduleSave();
  }

  /** 应用换了阅读字体：本书跟随阅读字体的话按新字体重排。 */
  onReaderFontChanged(): void {
    if (this.fontChoice === EpubOriginalFont.READER) this.onReaderChromeChanged();
  }

  /** 上传字体列表变了（删除、改名）：本书用的是上传字体的话重排，删掉了就退回书本字体。 */
  onCustomFontsChanged(): void {
    if (EpubOriginalFont.fileNameOf(this.fontChoice) && this.ready) this.onReaderChromeChanged();
  }

  private setNightImageMode(mode: string): void {
    const value = ReaderNightImage.normalize(mode);
    if (value === ReaderNightImage.normalize(this.nightImageMode)) return;
    this.nightImageMode = value;
    ReaderSettingsStore.saveNightImageMode(getContext(this), value).catch((error: Error): void => {
      console.warn('[EpubOriginal] save night image mode failed:', error);
    });
  }

  private saveMargins(left: number, right: number, top: number, bottom: number): void {
    ReaderSettingsStore.saveMargins(getContext(this), left, right, top, bottom).catch((error: Error): void => {
      console.warn('[EpubOriginal] save margins failed:', error);
    });
  }

  // ---- 点击区域：与普通阅读页同一个九宫格设置 ----

  private tapZoneActions(): number[] {
    const parts = (this.readerTapZoneActions || '').split(',');
    const result: number[] = [];
    for (let i = 0; i < 9; i++) {
      const value = Number(parts[i]);
      result.push(Number.isFinite(value) && value >= 0 && value <= 3 ? Math.round(value) : DEFAULT_TAP_ZONES[i]);
    }
    return result;
  }

  /** 与普通阅读页“点击区域动作”同样的摘要。 */
  private tapZoneSummary(): string {
    const actions = this.tapZoneActions();
    const count = (action: number): number => actions.filter((value: number): boolean => value === action).length;
    return `菜单${count(1)} · 下一页${count(2)} · 上一页${count(3)} · 无动作${count(0)}`;
  }

  /** x、y 是点按位置占网页宽高的比例。返回 0 无动作、1 菜单、2 下一页、3 上一页。 */
  private tapZoneAction(x: number, y: number): number {
    const column = Math.max(0, Math.min(2, Math.floor(Math.max(0, x) * 3)));
    const row = Math.max(0, Math.min(2, Math.floor(Math.max(0, y) * 3)));
    const zone = row * 3 + column;
    const actions = this.tapZoneActions();
    // 九格里一个“菜单”都没有时保留中间一格呼出菜单，否则再也打不开菜单（与漫画页相同）。
    return zone === 4 && !actions.includes(1) ? 1 : actions[zone];
  }

  private openTapZones(): void {
    this.activePanel = '';
    this.showTapZones = true;
  }

  @Builder
  tapZoneDialogContent() {
    TapZoneSettingsDialogContent({
      onDone: (): void => {
        this.showTapZones = false;
      }
    })
  }

  syncTapZoneDialog(): void {
    this.tapZoneDialog.sync(this.getUIContext(), this.showTapZones, (): void => {
      this.tapZoneDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.darkMode),
      warnTag: '显示点击区域设置失败:',
      onDismiss: (): void => {
        this.showTapZones = false;
      }
    });
  }

  private navigate(slot: EpubWebSlot, url: string): void {
    if (!slot.attached || !slot.blankReady) {
      slot.pendingUrl = url;
      return;
    }
    try {
      slot.controller.loadUrl(url);
    } catch (error) {
      console.warn('[EpubOriginal] load failed:', error);
      this.onSlotFailed(slot.id);
    }
  }

  private flushPendingUrl(slot: EpubWebSlot): void {
    if (!slot.pendingUrl || !slot.attached || !slot.blankReady) return;
    const url = slot.pendingUrl;
    slot.pendingUrl = '';
    this.navigate(slot, url);
  }

  /** serial 是要等的那次载入的序号；之后又有新的载入就不再算超时。 */
  private armReadyTimer(slotId: number, serial: number): void {
    if (this.readyTimer >= 0) clearTimeout(this.readyTimer);
    const slot = this.slots[slotId];
    this.readyTimer = setTimeout((): void => {
      this.readyTimer = -1;
      if (!this.alive || slot.ready || slot.serial > serial) return;
      console.warn('[EpubOriginal] chapter not ready in time:', slot.chapter);
      this.onSlotFailed(slotId);
    }, CHAPTER_READY_TIMEOUT_MS);
  }

  /** 后台载入的章节没出来：第一次打开就报错，之后只提示，留在当前章。 */
  private onSlotFailed(slotId: number): void {
    if (!this.ready) {
      this.fail('文件排版没能打开这一章，可以改用应用排版阅读');
      return;
    }
    if (this.pendingSlot === slotId) {
      this.pendingSlot = -1;
      this.stopSpinner();
      this.resolveCut(false);
      this.resolveTtsChapter(false);
      HdsFeedback.showToast('这一章排版失败');
    }
    this.slots[slotId].chapter = -1;
    this.slots[slotId].ready = false;
  }

  /** 字号、翻页方式、深浅变了：在后面按新版式载入本章，停回原处后淡入。 */
  private reloadAtCurrentSpot(transition: string = 'fade'): void {
    const target = new EpubOriginalTarget();
    target.kind = this.spot.snippet ? 'spot' : 'start';
    target.snippet = this.spot.snippet;
    target.fraction = this.spot.fraction;
    this.showChapter(this.chapterIndex, target, transition);
  }

  // ---- 两个槽位之间的切换 ----

  private onSlotReady(slotId: number, count: number, page: number): void {
    if (!this.alive) return;
    const slot = this.slots[slotId];
    slot.ready = true;
    this.pushAnnotationMarks(slot);
    slot.pageCount = Math.max(1, count);
    slot.pageIndex = Math.max(0, Math.min(slot.pageCount - 1, page));
    if (this.pendingSlot === slotId) {
      this.pendingSlot = -1;
      if (this.readyTimer >= 0) {
        clearTimeout(this.readyTimer);
        this.readyTimer = -1;
      }
      this.transitionTo(slot, this.pendingTransition);
      return;
    }
    if (slotId !== this.frontSlot || slot.chapter !== this.chapterIndex) return;
    // 第一次打开：前面的槽位直接载好。
    this.pageCount = slot.pageCount;
    this.pageIndex = slot.pageIndex;
    this.stopSpinner();
    if (this.readyTimer >= 0) {
      clearTimeout(this.readyTimer);
      this.readyTimer = -1;
    }
    if (!this.ready) {
      this.ready = true;
      this.statusText = '';
      this.restoreKeyboardFocus();
      this.settleShelfOpeningPageSnapshot();
      ReaderOpenTrace.finish(this.bookUrl, 'epub-original-ready');
      this.takeOverReadAloud();
      if (this.visible) readStatsTracker.setReadingActive(this.bookUrl);
      this.startBookOrbitSync().catch((error: Error): void => {
        console.warn('[EpubOriginal] 启动书库进度同步失败:', error);
      });
    }
    this.schedulePreload();
    this.schedulePrewarm();
  }

  /**
   * 把载好的槽位换到前面。next / prev：与章内翻页同向滑动（翻页模式横向、滚动模式纵向），
   * 旧页移出、新页移入；fade：新页在上面淡入。动画结束后旧槽位退到后面，再去预载下一章。
   */
  private transitionTo(slot: EpubWebSlot, transition: string): void {
    const old = this.front();
    this.transitioning = true;
    this.applyChapterState(slot.chapter);
    this.pageIndex = slot.pageIndex;
    this.pageCount = slot.pageCount;
    if (slot.spot.snippet) this.spot = slot.spot;
    const horizontal = this.paged;
    const distance = horizontal ? this.viewWidth : this.viewHeight;
    const sign: number = transition === 'prev' ? -1 : 1;
    const incoming: number = sign * distance;
    const outgoing: number = 0 - incoming;
    const finish = (): void => {
      this.frontSlot = slot.id;
      // 换走的那一章里还在放的视频停下（音频由原生播放器放，换章接着放）。
      if (old.id !== slot.id) this.runInSlot(old, '__legado.pauseVideos && __legado.pauseVideos(false)');
      this.setSlotOffset(old.id, 0, 0, 1);
      this.setSlotOffset(slot.id, 0, 0, 1);
      this.transitioning = false;
      this.stopSpinner();
      this.scheduleSave();
      this.schedulePreload();
      this.schedulePrewarm();
      this.resolveCut(true);
      // 朗读等的就是这一章：交回朗读接着念；否则是用户换了章、改了版式，朗读从新位置重开。
      const waiter = this.ttsChapterWaiter;
      if (waiter && waiter.index === slot.chapter) this.resolveTtsChapter(true);
      // 朗读不跟随：翻页翻进了别的章节，朗读接着念原来那章。
      else if (Date.now() - this.ttsHoldTurnAt < 3000 && this.shouldHoldTtsOnTurn()) this.refreshTtsViewDetached(true);
      else this.ttsUserMoved();
    };
    if (transition === 'cut') {
      // 截图翻页跨章：翻页层的截图盖着，直接换槽位，动画由翻页层播。
      finish();
      return;
    }
    if (transition === 'next' || transition === 'prev') {
      this.setSlotOffset(slot.id, horizontal ? incoming : 0, horizontal ? 0 : incoming, 1);
      this.frontSlot = slot.id;
      this.getUIContext().animateTo({
        duration: CHAPTER_SLIDE_MS, curve: Curve.EaseOut, onFinish: finish
      }, (): void => {
        this.setSlotOffset(slot.id, 0, 0, 1);
        this.setSlotOffset(old.id, horizontal ? outgoing : 0, horizontal ? 0 : outgoing, 1);
      });
      return;
    }
    this.setSlotOffset(slot.id, 0, 0, 0);
    this.frontSlot = slot.id;
    this.getUIContext().animateTo({ duration: CHAPTER_FADE_MS, curve: Curve.EaseOut, onFinish: finish }, (): void => {
      this.setSlotOffset(slot.id, 0, 0, 1);
    });
  }

  private setSlotOffset(slotId: number, x: number, y: number, opacity: number): void {
    if (slotId === 0) {
      this.slotX0 = x;
      this.slotY0 = y;
      this.slotOpacity0 = opacity;
    } else {
      this.slotX1 = x;
      this.slotY1 = y;
      this.slotOpacity1 = opacity;
    }
  }

  /** 当前章排好后，在后面的槽位预载下一章（停在章首），往后翻章时直接滑过去。 */
  private schedulePreload(): void {
    if (this.preloadTimer >= 0) clearTimeout(this.preloadTimer);
    this.preloadTimer = setTimeout((): void => {
      this.preloadTimer = -1;
      if (!this.alive || this.pendingSlot >= 0 || this.transitioning || this.turnActive) return;
      const next = this.chapterIndex + 1;
      const back = this.back();
      if (next >= this.chapters.length) return;
      if (back.chapter === next && back.targetKind === 'start' && back.layoutKey === this.layoutKey() &&
        (back.ready || back.serial === this.loadSerial)) {
        return;
      }
      this.loadInto(back, next, new EpubOriginalTarget());
    }, 300);
  }

  // ---- 截图翻页：与普通阅读页相同的翻页动画（翻页层见 ReaderSnapshotPageTurn） ----

  private createTurnHost(): ReaderSnapshotTurnHost {
    const host = new ReaderSnapshotTurnHost();
    host.capture = (scale: number): Promise<image.PixelMap | null> => this.capturePage(scale);
    host.textureKey = (): string => this.pageTextureKey();
    host.advance = (direction: number): Promise<boolean> => this.advanceForTurn(direction);
    host.revert = (_direction: number): Promise<void> => this.revertTurn();
    host.committed = (_direction: number): void => this.onTurnCommitted();
    host.activeChanged = (active: boolean): void => this.onTurnActiveChanged(active);
    host.claimsDrag = (x: number, y: number, direction: number): boolean =>
      this.galleryClaimsDrag(x, y - this.webInsetTop(), direction);
    return host;
  }

  /** 从画廊上起手横滑：交给网页换卡，不翻页。画廊首尾相接，两个方向都归它；要翻页从画廊外面滑。 */
  private galleryClaimsDrag(x: number, y: number, _direction: number): boolean {
    for (const zone of this.front().galleryZones) {
      if (x < zone.l || x > zone.r || y < zone.t || y > zone.b) continue;
      return zone.n > 1 || zone.v === 1;
    }
    return false;
  }

  private onGallery(slotId: number, json: string): void {
    if (!this.alive) return;
    try {
      const report = JSON.parse(json) as EpubGalleryReport;
      const slot = this.slots[slotId];
      const zones: EpubGalleryZone[] = [];
      for (const item of report.zones || []) {
        const zone = new EpubGalleryZone();
        zone.l = Number(item.l) || 0;
        zone.t = Number(item.t) || 0;
        zone.r = Number(item.r) || 0;
        zone.b = Number(item.b) || 0;
        zone.i = Number(item.i) || 0;
        zone.n = Number(item.n) || 0;
        zone.v = Number(item.v) || 0;
        zones.push(zone);
      }
      slot.galleryZones = zones;
      slot.galleryKey = json;
      // 换格动画落定后当前页样子变了，重新预截翻页起点；动画中途不截。
      if (slotId === this.frontSlot && Number(report.moving) !== 1) this.schedulePrewarm();
    } catch (error) {
      console.warn('[EpubOriginal] bad gallery report:', error);
    }
  }

  /** 截下网页加页眉页脚这一层；菜单、转圈、翻页层都不在里面。 */
  private capturePage(scale: number): Promise<image.PixelMap | null> {
    if (!this.alive || !this.ready || this.closing) return Promise.resolve(null);
    return this.getUIContext().getComponentSnapshot()
      .get(PAGE_SURFACE_ID, { scale: scale, waitUntilRenderFinished: true })
      .catch((error: Error): image.PixelMap | null => {
        console.warn('[EpubOriginal] page snapshot failed:', error);
        return null;
      });
  }

  /** 当前这一页画出来的样子由这些决定；相同就能拿上次翻页留下的截图当起点。 */
  private pageTextureKey(): string {
    if (!this.ready) return '';
    return `${this.frontSlot}|${this.front().serial}|${this.chapterIndex}|${this.pageIndex}/${this.pageCount}|` +
      `${this.layoutKey()}|${this.readerHeaderEnabled}|${this.readerFooterEnabled}|${this.readerInfoBarConfigRaw}|` +
      `${this.infoTimeText}|${this.infoBatteryPercent}|${this.ttsFocusSerial}|${this.front().galleryKey}|` +
      `${this.musicPaintKey}`;
  }

  private waitFrame(): Promise<void> {
    return new Promise<void>((resolve) => setTimeout(resolve, 24));
  }

  /** 让网页执行 step / show（见 EpubOriginalScript），等它换好页并画过一帧。call 里的 TOKEN 换成本次的序号。 */
  private webStep(slot: EpubWebSlot, call: string): Promise<EpubStepResult> {
    const token = ++this.stepToken;
    return new Promise<EpubStepResult>((resolve) => {
      const timer = setTimeout((): void => {
        if (this.stepWaiters.delete(token)) resolve(new EpubStepResult());
      }, STEP_TIMEOUT_MS);
      this.stepWaiters.set(token, (result: EpubStepResult): void => {
        clearTimeout(timer);
        resolve(result);
      });
      const fail = (error: Error): void => {
        console.warn('[EpubOriginal] step failed:', error);
        if (this.stepWaiters.delete(token)) {
          clearTimeout(timer);
          resolve(new EpubStepResult());
        }
      };
      if (!slot.attached) {
        fail(new Error('web not attached'));
        return;
      }
      try {
        slot.controller.runJavaScript(`window.__legado && __legado.${call.replace('TOKEN', `${token}`)}`)
          .catch(fail);
      } catch (error) {
        fail(error as Error);
      }
    });
  }

  private onStepped(token: number, moved: boolean, page: number, count: number): void {
    const waiter = this.stepWaiters.get(token);
    if (!waiter) return;
    this.stepWaiters.delete(token);
    const result = new EpubStepResult();
    result.moved = moved;
    result.page = Math.max(0, page);
    result.count = Math.max(1, count);
    waiter(result);
  }

  private resolveCut(switched: boolean): void {
    const resolver = this.cutResolver;
    this.cutResolver = null;
    if (resolver) resolver(switched);
  }

  /**
   * 翻页层盖着当前页截图时，把底下换到相邻页：章内由网页原地换页；到了章首尾就换槽位到相邻章节
   * （下一章通常已预载好，瞬间换过去；没预载的现载，载太久就不播动画）。
   */
  private async advanceForTurn(screenDirection: number): Promise<boolean> {
    if (!this.alive || !this.ready || !this.paged || this.transitioning || this.pendingSlot >= 0 || this.jumpBusy) {
      return false;
    }
    // 翻页层给的是屏幕方向；从右往左翻的书往右翻才是往后读。
    const direction = this.screenDirection(screenDirection);
    this.showNotePopup = false;
    this.refreshScreenTimeout();
    const slot = this.front();
    const before = this.pageIndex;
    const result = await this.webStep(slot, `step(${direction > 0 ? 1 : -1}, TOKEN)`);
    if (!this.alive || slot.id !== this.frontSlot) return false;
    if (result.moved) {
      this.turnUndo = new EpubTurnUndo();
      this.turnUndo.kind = 'page';
      this.turnUndo.page = before;
      this.turnUndo.slot = slot.id;
      slot.pageIndex = result.page;
      slot.pageCount = result.count;
      this.pageIndex = result.page;
      this.pageCount = result.count;
      // 页脚页码要先画上新值再截图。
      await this.waitFrame();
      return true;
    }
    const index = this.chapterIndex + direction;
    if (index < 0 || index >= this.chapters.length) {
      HdsFeedback.showToast(direction > 0 ? '已经是最后一章' : '已经是第一章');
      return false;
    }
    const target = new EpubOriginalTarget();
    if (direction < 0) target.kind = 'end';
    const switched = await new Promise<boolean>((resolve) => {
      const resolver = (value: boolean): void => resolve(value);
      this.resolveCut(false);
      this.cutResolver = resolver;
      setTimeout((): void => {
        if (this.cutResolver === resolver) this.resolveCut(false);
      }, TURN_CHAPTER_TIMEOUT_MS);
      this.showChapter(index, target, 'cut');
    });
    if (!switched || !this.alive) return false;
    this.turnUndo = new EpubTurnUndo();
    this.turnUndo.kind = 'chapter';
    this.turnUndo.slot = slot.id;
    await this.waitFrame();
    return true;
  }

  /** 取消翻页：章内换回原页；跨了章就把原来的槽位换回前面（它还停在原处，翻页期间不预载）。 */
  private async revertTurn(): Promise<void> {
    const undo = this.turnUndo;
    this.turnUndo = new EpubTurnUndo();
    if (!this.alive) return;
    if (undo.kind === 'page') {
      const slot = this.slots[undo.slot];
      if (slot.id !== this.frontSlot) return;
      const result = await this.webStep(slot, `show(${undo.page}, TOKEN)`);
      if (!this.alive || slot.id !== this.frontSlot) return;
      if (result.moved) {
        slot.pageIndex = result.page;
        slot.pageCount = result.count;
        this.pageIndex = result.page;
        this.pageCount = result.count;
      }
      await this.waitFrame();
      return;
    }
    if (undo.kind !== 'chapter') return;
    const old = this.slots[undo.slot];
    if (old.id === this.frontSlot || old.chapter < 0 || !old.ready) return;
    this.frontSlot = old.id;
    this.applyChapterState(old.chapter);
    this.pageIndex = old.pageIndex;
    this.pageCount = old.pageCount;
    if (old.spot.snippet) this.spot = old.spot;
    this.scheduleSave();
    await this.waitFrame();
  }

  private onTurnCommitted(): void {
    this.turnUndo = new EpubTurnUndo();
    this.scheduleSave();
    if (this.ttsTurnAt > 0 && Date.now() - this.ttsTurnAt < 3000) {
      this.ttsTurnAt = 0;
    } else if (this.shouldHoldTtsOnTurn()) {
      // 朗读不跟随：同一章内翻页不打断朗读（暂停着也不挪位置），只看是否翻离了朗读那一页。
      this.refreshTtsViewDetached(true);
    } else {
      this.ttsUserMoved();
    }
  }

  private onTurnActiveChanged(active: boolean): void {
    this.turnActive = active;
    if (this.ttsCapsuleTurnHidden !== active) this.ttsCapsuleTurnHidden = active;
    if (active) {
      if (!(this.ttsTurnAt > 0 && Date.now() - this.ttsTurnAt < 3000) && this.shouldHoldTtsOnTurn()) {
        this.ttsHoldingTurn = true;
        this.ttsHoldTurnAt = Date.now();
        this.cancelTtsDetachCountdown();
      }
      return;
    }
    if (this.ttsHoldingTurn) {
      this.ttsHoldingTurn = false;
      const mark = this.ttsDeferredMark;
      this.ttsDeferredMark = null;
      if (mark && this.ttsActive) this.ttsFocus(mark[0], mark[1]);
      // 翻页没翻成（拖了又放回）时也要重新判断，计时接着走。
      this.refreshTtsViewDetached(true);
    }
    this.schedulePreload();
    this.schedulePrewarm();
  }

  /** 空闲一会儿后预先截好当前页，下一次翻页起步不用等。 */
  private schedulePrewarm(): void {
    if (this.prewarmTimer >= 0) clearTimeout(this.prewarmTimer);
    this.prewarmTimer = setTimeout((): void => {
      this.prewarmTimer = -1;
      // 朗读时每念一句高亮都会变，预截的图很快过期，翻页时现截。
      if (!this.alive || !this.visible || !this.ready || !this.paged || this.transitioning ||
        this.pendingSlot >= 0 || this.turnActive || this.closing || (this.ttsActive && !this.ttsPaused)) return;
      this.turnController.prewarm();
    }, 450);
  }

  private pageTurnAnimationUsesLandscape(): boolean {
    return ReaderPageTurnAnimation.usesLandscape(this.pageTurnAnimationSplit, this.viewWidth, this.viewHeight);
  }

  private syncPageTurnAnimationForViewport(): void {
    const value = this.pageTurnAnimationUsesLandscape() ?
      this.landscapePageTurnAnimation : this.portraitPageTurnAnimation;
    if (value === this.pageTurnAnimation) return;
    this.pageTurnAnimation = value;
    this.turnController.invalidate();
  }

  /** 与普通阅读页同一组设置：landscape 为 true 时改横屏那份，否则改竖屏（未分开时即唯一一份）。 */
  private setPageTurnAnimation(type: number, landscape: boolean): void {
    const value = ReaderPageTurnAnimation.normalize(type);
    if (landscape) {
      if (value === this.landscapePageTurnAnimation) return;
      this.landscapePageTurnAnimation = value;
      ReaderSettingsStore.savePageTurnAnimationSplit(getContext(this), this.pageTurnAnimationSplit, value)
        .catch((error: Error): void => {
          console.warn('[EpubOriginal] save landscape page turn animation failed:', error);
        });
    } else {
      if (value === this.portraitPageTurnAnimation) return;
      this.portraitPageTurnAnimation = value;
      ReaderSettingsStore.savePageTurnAnimationType(getContext(this), value).catch((error: Error): void => {
        console.warn('[EpubOriginal] save page turn animation failed:', error);
      });
    }
    this.syncPageTurnAnimationForViewport();
    this.schedulePrewarm();
  }

  // 打开时横屏先沿用竖屏那份动画，之后各改各的。
  private setPageTurnAnimationSplit(enabled: boolean): void {
    if (enabled === this.pageTurnAnimationSplit) return;
    if (enabled) this.landscapePageTurnAnimation = this.portraitPageTurnAnimation;
    this.pageTurnAnimationSplit = enabled;
    ReaderSettingsStore.savePageTurnAnimationSplit(getContext(this), enabled, this.landscapePageTurnAnimation)
      .catch((error: Error): void => {
        console.warn('[EpubOriginal] save page turn animation split failed:', error);
      });
    this.syncPageTurnAnimationForViewport();
    this.schedulePrewarm();
  }

  // ---- 页眉页脚：普通阅读页的同一组设置与组件（ReaderInfoBarRow），盖在网页上，翻页截图连同它一起翻 ----

  private infoBarConfig(): ReaderInfoBarConfig {
    if (this.infoBarConfigCacheRaw !== this.readerInfoBarConfigRaw) {
      this.infoBarConfigCacheRaw = this.readerInfoBarConfigRaw;
      this.infoBarConfigCache = ReaderInfoBarConfig.parse(this.readerInfoBarConfigRaw) ?? new ReaderInfoBarConfig();
    }
    return this.infoBarConfigCache;
  }

  private headerShown(): boolean {
    return this.readerHeaderEnabled && this.infoBarConfig().headerVisible();
  }

  private footerShown(): boolean {
    return this.readerFooterEnabled;
  }

  private headerTopInset(): number {
    return this.infoBarConfig().edgeInset(true,
      ReaderInfoBarConfig.headerBaseInset(this.readerExtendToStatusBar, this.statusBarHeight));
  }

  private footerBottomInset(): number {
    return this.infoBarConfig().edgeInset(false, ReaderInfoBarConfig.footerBaseInset(this.navBarHeight));
  }

  private footerLineHeight(): number {
    const size = this.infoBarConfig().footerFontSize;
    try {
      return px2vp(Math.max(1, fp2px(size)));
    } catch (_) {
      return size;
    }
  }

  private infoContext(): ReaderInfoBarContext {
    const context = new ReaderInfoBarContext();
    context.bookName = this.title;
    context.author = this.book?.author || '';
    context.chapterTitle = this.chapterTitle;
    context.chapterIndex = this.chapterIndex;
    context.chapterCount = this.chapterCount;
    context.bookSpan = this.bookSpan(this.chapterIndex);
    context.pageIndex = this.pageIndex;
    context.pageCount = this.pageCount;
    context.timeText = this.infoTimeText;
    context.batteryPercent = this.infoBatteryPercent;
    return context;
  }

  private infoText(item: string): string {
    return ReaderInfoBarText.leading(item, this.infoContext());
  }

  private infoBattery(item: string): number {
    return ReaderInfoBarText.battery(item, this.infoContext());
  }

  private infoProgressValue(): number {
    const context = this.infoContext();
    return this.infoBarConfig().progressScope === ReaderInfoProgressBar.SCOPE_BOOK ?
      ReaderInfoBarText.bookPercent(context) : ReaderInfoBarText.chapterPercent(context);
  }

  private infoSidePadding(header: boolean, left: boolean): number {
    return this.infoBarConfig().sidePadding(header, left, 22, 22, this.viewWidth);
  }

  private infoTextColor(header: boolean): string {
    return this.infoBarConfig().textColor(header, this.darkMode, ThemeRuntime.subTextColor(this.darkMode));
  }

  /** 时间和电量只在页面可见、且槽位用到时才每分钟刷新。 */
  private syncInfoBarClock(): void {
    const needed = this.alive && this.visible &&
      this.infoBarConfig().usesClock(this.readerHeaderEnabled, this.readerFooterEnabled);
    if (!needed) {
      this.infoBarClock?.stop();
      return;
    }
    if (!this.infoBarClock) {
      this.infoBarClock = new ReaderInfoBarClock((): void => {
        this.infoTimeText = ReaderInfoBarClock.timeText();
        this.infoBatteryPercent = ReaderInfoBarClock.batteryPercent();
      });
    }
    this.infoBarClock.start();
  }

  /** 页眉页脚设置变了：占位高度变了就按新边距重排本章，停回原处。几项设置一起写入，合并成一次。 */
  onReaderChromeChanged(): void {
    this.applySystemBars();
    this.syncInfoBarClock();
    this.turnController.invalidate();
    if (this.chromeTimer >= 0) clearTimeout(this.chromeTimer);
    this.chromeTimer = setTimeout((): void => {
      this.chromeTimer = -1;
      if (!this.alive || !this.ready || this.turnActive) return;
      if (this.front().layoutKey !== this.layoutKey()) this.reloadAtCurrentSpot();
      else this.schedulePrewarm();
    }, 160);
  }

  private saveReaderChrome(headerEnabled: boolean, footerEnabled: boolean, infoBarConfig: string): void {
    ReaderSettingsStore.saveReaderChromeSettings(getContext(this), headerEnabled, footerEnabled, infoBarConfig)
      .catch((error: Error): void => {
        console.warn('[EpubOriginal] save header footer failed:', error);
      });
  }

  @Builder
  infoBarAccentLine(progress: boolean) {
    if (progress) {
      // 翻页动画的目标页是换页后立刻截的图：进度条自带的平滑过渡还没走完，截到的是翻页前的进度。
      Progress({ value: this.infoProgressValue(), total: 100, type: ProgressType.Linear })
        .style({ enableSmoothEffect: false })
        .width('100%')
        .height(2)
        .color(ThemeRuntime.accentColor(this.darkMode))
        .backgroundColor(ThemeRuntime.dividerColor(this.darkMode))
    } else {
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(ThemeRuntime.subTextColor(this.darkMode))
        .opacity(0.35)
    }
  }

  @Builder
  headerBar() {
    Column({ space: 3 }) {
      if (this.infoBarConfig().progressBar === ReaderInfoProgressBar.HEADER_TOP) {
        this.infoBarAccentLine(true)
      }
      Row() {
        ReaderInfoBarRow({
          leftText: this.infoText(this.infoBarConfig().headerLeft),
          centerText: this.infoText(this.infoBarConfig().headerCenter),
          rightText: this.infoText(this.infoBarConfig().headerRight),
          leftBattery: this.infoBattery(this.infoBarConfig().headerLeft),
          centerBattery: this.infoBattery(this.infoBarConfig().headerCenter),
          rightBattery: this.infoBattery(this.infoBarConfig().headerRight),
          textSize: this.infoBarConfig().headerFontSize,
          textColor: this.infoTextColor(true),
          textOpacity: this.infoBarConfig().headerOpacity / 100
        })
      }
      .width('100%')
      .height(this.infoBarConfig().headerLineHeight())
      .alignItems(VerticalAlign.Top)

      if (this.infoBarConfig().progressBar === ReaderInfoProgressBar.HEADER) {
        this.infoBarAccentLine(true)
      } else if (this.infoBarConfig().headerDividerVisible()) {
        this.infoBarAccentLine(false)
      }
    }
    .width('100%')
    .padding({
      top: this.headerTopInset(),
      left: this.infoSidePadding(true, true),
      right: this.infoSidePadding(true, false)
    })
    .position({ x: 0, y: 0 })
    // 不挡网页：点在页眉上照样是网页的点按（翻页、呼出菜单）。
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  footerBar() {
    Column({ space: 3 }) {
      if (this.infoBarConfig().progressBar === ReaderInfoProgressBar.FOOTER) {
        this.infoBarAccentLine(true)
      } else if (this.infoBarConfig().footerDivider) {
        this.infoBarAccentLine(false)
      }
      ReaderInfoBarRow({
        leftText: this.infoText(this.infoBarConfig().footerLeft),
        centerText: this.infoText(this.infoBarConfig().footerCenter),
        rightText: this.infoText(this.infoBarConfig().footerRight),
        leftBattery: this.infoBattery(this.infoBarConfig().footerLeft),
        centerBattery: this.infoBattery(this.infoBarConfig().footerCenter),
        rightBattery: this.infoBattery(this.infoBarConfig().footerRight),
        textSize: this.infoBarConfig().footerFontSize,
        textColor: this.infoTextColor(false),
        textOpacity: this.infoBarConfig().footerOpacity / 100
      })
    }
    .width('100%')
    .padding({ left: this.infoSidePadding(false, true), right: this.infoSidePadding(false, false) })
    .position({ left: 0, bottom: this.footerBottomInset() })
    .hitTestBehavior(HitTestMode.Transparent)
  }

  // ---- 网页组件：只放行虚拟站点，书里的文件从解压目录读，其它请求一律拒绝 ----

  private intercept(url: string): WebResourceResponse | null {
    if (!url || url.startsWith('about:')) return null;
    if (EpubOriginalDocument.isReaderFontUrl(url)) {
      let fontName = url.substring(url.lastIndexOf('/') + 1);
      try {
        fontName = decodeURIComponent(fontName);
      } catch (_) {
      }
      const fontPath = this.readerFontPath(fontName);
      if (!fontPath) return this.response('', 'text/plain', 404);
      const fontResponse = new WebResourceResponse();
      fontResponse.setResponseIsReady(false);
      this.fillFile(fontResponse, fontPath, EpubOriginalDocument.mimeType(fontPath)).catch((error: Error): void => {
        console.warn('[EpubOriginal] reader font failed:', error);
        fontResponse.setResponseData('');
        fontResponse.setResponseCode(404);
        fontResponse.setReasonMessage('Not Found');
        fontResponse.setResponseIsReady(true);
      });
      return fontResponse;
    }
    if (EpubOriginalDocument.isChapterUrl(url)) {
      const html = this.documents.get(url.replace(/#.*$/, ''));
      return html !== undefined ? this.response(html, 'text/html', 200) : this.response('', 'text/plain', 404);
    }
    const path = EpubOriginalDocument.pathOf(url);
    if (!path || EpubOriginalDocument.isScript(path)) return this.response('', 'text/plain', 403);
    const response = new WebResourceResponse();
    response.setResponseIsReady(false);
    this.fillResource(response, path).catch((error: Error): void => {
      console.warn('[EpubOriginal] resource failed:', path, error);
      response.setResponseData('');
      response.setResponseCode(404);
      response.setReasonMessage('Not Found');
      response.setResponseIsReady(true);
    });
    return response;
  }

  private response(data: string, mime: string, code: number): WebResourceResponse {
    const response = new WebResourceResponse();
    response.setResponseData(data);
    response.setResponseMimeType(mime);
    response.setResponseEncoding('utf-8');
    response.setResponseCode(code);
    response.setReasonMessage(code === 200 ? 'OK' : 'Blocked');
    return response;
  }

  private async fillResource(response: WebResourceResponse, path: string): Promise<void> {
    const mime = EpubOriginalDocument.mimeType(path);
    if (mime === 'text/css') {
      await this.fillStylesheet(response, `${this.extractRoot}/${path}`);
      return;
    }
    await this.fillFile(response, `${this.extractRoot}/${path}`, mime);
  }

  /** 样式表先还原多看扩展（字体名、出血）再交给网页；里面的相对地址由网页按样式表自己的地址解析。 */
  private async fillStylesheet(response: WebResourceResponse, absolute: string): Promise<void> {
    const stat = await fs.stat(absolute);
    if (!stat.isFile() || stat.size > MAX_RESOURCE_BYTES) throw new Error('not a readable file');
    const file = await fs.open(absolute, fs.OpenMode.READ_ONLY);
    const buffer = new ArrayBuffer(stat.size);
    try {
      if (stat.size > 0) await fs.read(file.fd, buffer, { offset: 0, length: stat.size });
    } finally {
      await fs.close(file);
    }
    const text = util.TextDecoder.create('utf-8', { ignoreBOM: true })
      .decodeToString(new Uint8Array(buffer), { stream: false });
    response.setResponseData(EpubDuokanExtensions.rewriteCss(text));
    response.setResponseMimeType('text/css');
    response.setResponseEncoding('utf-8');
    response.setResponseHeader([{ headerKey: 'Access-Control-Allow-Origin', headerValue: '*' }]);
    response.setResponseCode(200);
    response.setReasonMessage('OK');
    response.setResponseIsReady(true);
  }

  private async fillFile(response: WebResourceResponse, absolute: string, mime: string): Promise<void> {
    const stat = await fs.stat(absolute);
    if (!stat.isFile() || stat.size > MAX_RESOURCE_BYTES) throw new Error('not a readable file');
    const file = await fs.open(absolute, fs.OpenMode.READ_ONLY);
    const buffer = new ArrayBuffer(stat.size);
    try {
      if (stat.size > 0) await fs.read(file.fd, buffer, { offset: 0, length: stat.size });
    } finally {
      await fs.close(file);
    }
    response.setResponseData(buffer);
    response.setResponseMimeType(mime);
    if (EpubOriginalDocument.isText(mime)) response.setResponseEncoding('utf-8');
    response.setResponseHeader([{ headerKey: 'Access-Control-Allow-Origin', headerValue: '*' }]);
    response.setResponseCode(200);
    response.setReasonMessage('OK');
    response.setResponseIsReady(true);
  }

  // ---- 网页回报 ----

  /** 每个槽位都记下自己的位置；只有前面那个的位置才是阅读进度。 */
  private onPosition(slotId: number, json: string): void {
    if (!this.alive) return;
    try {
      const report = JSON.parse(json) as EpubOriginalReport;
      const slot = this.slots[slotId];
      const spot = new EpubOriginalSpot();
      spot.snippet = `${report.snippet || ''}`;
      spot.fraction = Number(report.fraction) || 0;
      slot.spot = spot;
      slot.pageIndex = Math.max(0, Number(report.page) || 0);
      slot.pageCount = Math.max(1, Number(report.count) || 1);
      if (slotId !== this.frontSlot || this.transitioning || this.pendingSlot === slotId) return;
      this.spot = spot;
      this.pageIndex = slot.pageIndex;
      this.pageCount = slot.pageCount;
      if (!this.navigatedSinceOpen) this.openedPositionKey = this.positionKey(this.chapterIndex, spot);
      this.countLinkReturnTurn();
      this.scheduleSave();
      this.schedulePrewarm();
    } catch (error) {
      console.warn('[EpubOriginal] bad position report:', error);
    }
  }

  private onTap(x: number, y: number): void {
    this.refreshScreenTimeout();
    if (Date.now() - this.menuToggledAt < 400 || this.transitioning) return;
    if (this.showNotePopup) {
      this.showNotePopup = false;
      return;
    }
    if (this.menuVisible) {
      this.toggleMenu();
      return;
    }
    // 从右往左翻的固定版式书：九宫格左右镜像，点左边往后读。
    const action = this.tapZoneAction(this.fixedRtl() ? 1 - x : x, y);
    if (action === 1) {
      this.toggleMenu();
    } else if (action === 2 || action === 3) {
      const direction = action === 2 ? 1 : -1;
      if (this.paged) {
        this.turnController.turn(this.screenDirection(direction));
      } else {
        ReaderHaptics.pageTurned(ReaderInputKind.NOVEL, false);
        this.run(`__legado.screen(${direction})`);
        this.ttsUserMoved();
      }
    }
  }

  private onEdge(direction: number): void {
    this.refreshScreenTimeout();
    // 切换动画中、或正在载入时连续翻页只算一次；载入超过几秒还没好（卡住）就允许重新触发。
    if (this.transitioning || (this.pendingSlot >= 0 && Date.now() - this.pendingStartedAt < 3000)) return;
    if (direction > 0) {
      if (this.chapterIndex >= this.chapters.length - 1) {
        HdsFeedback.showToast('已经是最后一章');
        return;
      }
      this.showChapter(this.chapterIndex + 1, new EpubOriginalTarget(), 'next');
      return;
    }
    if (this.chapterIndex <= 0) {
      HdsFeedback.showToast('已经是第一章');
      return;
    }
    const target = new EpubOriginalTarget();
    target.kind = 'end';
    this.showChapter(this.chapterIndex - 1, target, 'prev');
  }

  private onLink(href: string, note: boolean, x: number, y: number): void {
    const path = EpubOriginalDocument.pathOf(href);
    if (!path) {
      HdsFeedback.showToast('暂不支持打开书外的链接');
      return;
    }
    const fragment = EpubOriginalDocument.fragmentOf(href);
    if (note && fragment) {
      this.openNote(path, fragment, x, y);
      return;
    }
    this.jumpTo(path, fragment);
  }

  // ---- 书里的音频 ----

  /** 网页里点了音频卡片：地址换成解压目录里的文件交给播放器；同一段再点就暂停 / 继续。 */
  private onMedia(src: string, title: string): void {
    if (!this.alive || !this.extractRoot) return;
    const path = EpubOriginalDocument.pathOf(src);
    const absolute = path ? `${this.extractRoot}/${path}` : '';
    if (!absolute || !LocalBookService.exists(absolute)) {
      this.getUIContext().getPromptAction().showToast({ message: '找不到这段音频', duration: 1500 });
      return;
    }
    EpubAudioPlayer.toggle(this.owner, src.replace(/#.*$/, ''), absolute, title.trim() || this.title);
  }

  private onMusicState(state: EpubAudioState): void {
    if (!this.alive) return;
    this.musicState = state.state;
    this.musicTitle = state.title;
    this.musicTime = state.duration > 0 ?
      `${EpubOriginalReadBookPage.clock(state.position)} / ${EpubOriginalReadBookPage.clock(state.duration)}` : '';
    const painted = state.state === 'paused' ? 'paused' : (state.state ? 'playing' : '');
    const paintKey = painted ? `${state.src}:${painted}` : '';
    // 两个槽位都推：后面那个预载的章节里可能也有这段音频的卡片。
    const script = `__legado.media && __legado.media(${JSON.stringify(state.src)}, ${JSON.stringify(state.state)}, ` +
      `${Math.round(state.position)}, ${Math.round(state.duration)})`;
    for (const slot of this.slots) this.runInSlot(slot, script);
    if (paintKey !== this.musicPaintKey) {
      this.musicPaintKey = paintKey;
      this.schedulePrewarm();
    }
  }

  private static clock(ms: number): string {
    const total = Math.max(0, Math.floor(ms / 1000));
    const seconds = total % 60;
    return `${Math.floor(total / 60)}:${seconds < 10 ? '0' : ''}${seconds}`;
  }

  private toggleMusic(): void {
    if (this.musicState === 'paused') EpubAudioPlayer.resume();
    else EpubAudioPlayer.pause();
  }

  private runInSlot(slot: EpubWebSlot, script: string): void {
    if (!slot.attached || !slot.url) return;
    try {
      slot.controller.runJavaScript(`window.__legado && ${script}`).catch((error: Error): void => {
        console.warn('[EpubOriginal] script failed:', error);
      });
    } catch (error) {
      console.warn('[EpubOriginal] script failed:', error);
    }
  }

  private run(script: string): void {
    const slot = this.front();
    if (!slot.attached) return;
    try {
      slot.controller.runJavaScript(`window.__legado && ${script}`).catch((error: Error): void => {
        console.warn('[EpubOriginal] script failed:', error);
      });
    } catch (error) {
      console.warn('[EpubOriginal] script failed:', error);
    }
  }

  // ---- 注释与书内跳转 ----

  private openNote(path: string, fragment: string, x: number, y: number): void {
    const book = this.book;
    if (!book) return;
    const serial = ++this.noteSerial;
    LocalChapterContentLoader.loadNote(book, EpubNoteLink.create(path, fragment))
      .then((note: EpubConvertResult | null): void => {
        if (serial !== this.noteSerial || !this.alive) return;
        const blocks = note ? EpubNoteLink.blocks(note.content) : [];
        if (blocks.length === 0) {
          this.jumpTo(path, fragment);
          return;
        }
        this.noteLabel = '';
        this.noteBlocks = blocks;
        const long = (note?.content.length ?? 0) > NOTE_POPUP_MAX_CHARS ||
          blocks.some((block: string): boolean => ReaderImageMarker.isMarker(block));
        if (long) {
          this.showNoteSheet = true;
          return;
        }
        this.noteX = x;
        this.noteY = y;
        this.notePlacement = y > this.viewHeight / 2 ? Placement.Top : Placement.Bottom;
        this.showNotePopup = true;
      }).catch((error: Error): void => {
        console.warn('[EpubOriginal] note failed:', error);
        if (serial === this.noteSerial) HdsFeedback.showToast('注释读取失败');
      });
  }

  private jumpTo(path: string, fragment: string): void {
    const serial = ++this.linkJumpSerial;
    const firstJump = this.linkReturnChapter < 0;
    const originChapter = this.chapterIndex;
    const originSpot = this.spot;
    const where = this.linkWhereText();
    LocalChapterContentLoader.chapterForTarget(this.chapters, `${this.extractRoot}/${path}`, fragment)
      .then((found: EpubTargetChapter): void => {
        const index = found.index;
        if (!this.alive || serial !== this.linkJumpSerial) return;
        if (index < 0) {
          HdsFeedback.showToast('链接指向的内容不在正文里');
          return;
        }
        if (firstJump) {
          this.linkReturnChapter = originChapter;
          this.linkReturnSpot = originSpot;
          this.linkReturnWhere = where[0];
          this.linkReturnPageText = where[1];
        }
        this.linkReturnTurns = 0;
        this.linkReturnKey = '';
        this.linkReturnSettleUntil = Date.now() + 800;
        this.linkReturnVisible = true;
        // 固定版式一个文件是一页：链到文件开头时也要落到那一页，而不是章首。
        const anchor = fragment || (this.isFixedChapter(index) ? `legado-file:${path}` : '');
        if (index === this.chapterIndex && anchor) {
          this.run(`__legado.goAnchor(${JSON.stringify(anchor)})`);
          this.ttsUserMoved();
          return;
        }
        const target = new EpubOriginalTarget();
        target.kind = anchor ? 'anchor' : 'start';
        target.anchor = anchor;
        this.showChapter(index, target, 'fade');
      });
  }

  /** 胶囊上的“原处”：章节名与（翻页阅读时）页码。 */
  private linkWhereText(): string[] {
    const chapter = this.chapterIndex >= 0 && this.chapterIndex < this.chapters.length ?
      this.chapters[this.chapterIndex] : null;
    const title = (chapter?.title || this.title || '').trim();
    return [title, this.paged && this.pageCount > 0 ? `${this.pageIndex + 1}/${this.pageCount}` : ''];
  }

  /** 位置报告里章节或页码变了算翻了一页；刚跳过去、网页还在排版时的几次报告不算。 */
  private countLinkReturnTurn(): void {
    if (!this.linkReturnVisible) return;
    const key = `${this.chapterIndex}:${this.pageIndex}`;
    if (key === this.linkReturnKey) return;
    const first = !this.linkReturnKey;
    this.linkReturnKey = key;
    if (first || Date.now() < this.linkReturnSettleUntil) return;
    this.linkReturnTurns++;
    if (this.linkReturnTurns >= ReaderLinkReturnCapsule.TURN_LIMIT) this.closeLinkReturn();
  }

  private returnFromLink(): void {
    const chapter = this.linkReturnChapter;
    const spot = this.linkReturnSpot;
    this.closeLinkReturn();
    if (chapter < 0 || chapter >= this.chapters.length) return;
    const target = new EpubOriginalTarget();
    if (spot.snippet) {
      target.kind = 'spot';
      target.snippet = spot.snippet;
      target.fraction = spot.fraction;
    }
    if (chapter === this.chapterIndex) {
      if (target.kind === 'spot') this.run(`__legado.goSpot(${JSON.stringify(target.snippet)}, ${target.fraction})`);
      this.ttsUserMoved();
      return;
    }
    this.showChapter(chapter, target, 'fade');
  }

  private closeLinkReturn(): void {
    this.linkJumpSerial++;
    this.linkReturnVisible = false;
    this.linkReturnChapter = -1;
    this.linkReturnSpot = new EpubOriginalSpot();
    this.linkReturnTurns = 0;
    this.linkReturnKey = '';
  }

  // ---- 插图查看 ----

  /** 网页里点了插图：地址换成解压目录里的文件，位置换成窗口坐标，打开查看器。 */
  private openImageViewer(src: string, json: string): void {
    if (this.imageViewer || this.menuVisible || this.annotationMode || !this.extractRoot) return;
    const path = EpubOriginalDocument.pathOf(src);
    const absolute = path ? `${this.extractRoot}/${path}` : '';
    if (!absolute || !LocalBookService.exists(absolute)) return;
    let report: Record<string, Object> = {};
    try {
      report = JSON.parse(json) as Record<string, Object>;
    } catch (_) {
    }
    const spec = new ReaderImageViewerSpec();
    spec.source = absolute;
    spec.uri = fileUri.getUriFromPath(absolute);
    spec.caption = String(report['c'] ?? '');
    spec.x = Number(report['x']) || 0;
    spec.y = (Number(report['y']) || 0) + this.webInsetTop();
    spec.width = Number(report['w']) || 0;
    spec.height = Number(report['h']) || 0;
    spec.naturalWidth = Number(report['nw']) || 0;
    spec.naturalHeight = Number(report['nh']) || 0;
    const drawn = ReaderImageViewerSpec.containRect(spec.x, spec.y, spec.width, spec.height, spec.naturalWidth,
      spec.naturalHeight);
    spec.x = drawn[0];
    spec.y = drawn[1];
    spec.width = drawn[2];
    spec.height = drawn[3];
    this.imageViewer = spec;
  }

  @Builder
  imageViewerLayer(spec: ReaderImageViewerSpec) {
    ReaderImageViewer({
      src: spec.uri,
      caption: spec.caption,
      fromX: spec.x,
      fromY: spec.y,
      fromWidth: spec.width,
      fromHeight: spec.height,
      naturalWidth: spec.naturalWidth,
      naturalHeight: spec.naturalHeight,
      viewWidth: this.viewWidth,
      viewHeight: this.viewHeight,
      topInset: this.statusBarHeight,
      bottomInset: this.navBarHeight,
      darkMode: this.darkMode,
      panelColor: this.solidPanelColor(),
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      dividerColor: this.darkMode ? '#26FFFFFF' : '#14000000',
      onSave: (): void => {
        ReaderComicImageExport.saveToAlbum(this.getUIContext().getHostContext() as common.UIAbilityContext,
          spec.source).then((saved: boolean): void => {
          if (saved) HdsFeedback.showToast('已保存到相册');
        }).catch((error: Error): void => {
          HdsFeedback.showToast(`保存失败：${error.message || '未知错误'}`);
        });
      },
      onShare: (): void => {
        ReaderComicImageExport.share(this.getUIContext().getHostContext() as common.UIAbilityContext, spec.source)
          .catch((error: Error): void => {
            HdsFeedback.showToast(`分享失败：${error.message || '未知错误'}`);
          });
      },
      // 不能按对象比较：@State 里存的是代理，与传进来的 spec 不相等，比较失败会留下一层透明的查看器挡住翻页。
      onClose: (): void => { this.imageViewer = null; }
    })
      .position({ x: 0, y: 0 })
      .width('100%')
      .height('100%')
  }

  private shouldShowLinkReturnCapsule(): boolean {
    return this.linkReturnVisible && this.linkReturnChapter >= 0 && this.ready && !this.menuVisible &&
      !this.showTtsPanel && !this.annotationMode && !this.shouldShowTtsHoldCapsule();
  }

  @Builder
  linkReturnCapsule() {
    ReaderLinkReturnCapsule({
      where: this.linkReturnWhere,
      pageText: this.linkReturnPageText,
      turns: this.linkReturnTurns,
      darkMode: this.darkMode,
      panelColor: this.solidPanelColor(),
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      subTextColor: ThemeRuntime.subTextColor(this.darkMode),
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      onBack: (): void => this.returnFromLink(),
      onClose: (): void => this.closeLinkReturn()
    })
      // 停在页脚上方、正文最后一行之下。
      .position({
        x: (this.viewWidth - ReaderLinkReturnCapsule.WIDTH) / 2,
        y: this.viewHeight - this.footerBand() - ReaderLinkReturnCapsule.HEIGHT - 8
      })
      .visibility(this.ttsCapsuleTurnHidden ? Visibility.Hidden : Visibility.Visible)
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 8 }))
        .animation({ duration: 180, curve: Curve.EaseOut }))
  }

  // ---- BookOrbit 书库进度 ----

  /** 首页载好后启动一次：从 BookOrbit 书库下载的书去取书库里的进度，更靠后就出提示胶囊。 */
  private async startBookOrbitSync(): Promise<void> {
    const book = this.book;
    const context = this.getUIContext().getHostContext();
    if (!book || !context || this.bookOrbitSyncStarted) return;
    this.bookOrbitSyncStarted = true;
    const scale = await BookOrbitProgressSync.prepareScale(context, book, this.chapters);
    if (!this.alive) return;
    if (scale.changed) this.bookContentScaleRevision++;
    if (!scale.covered) return;
    const session = await BookOrbitProgressSync.open(context, book, scale);
    if (!session || !this.alive) return;
    this.bookOrbitSync = session;
    const info = this.infoContext();
    const remote = await session.begin(info.chapterIndex, BookOrbitProgressSync.pageRatio(info),
      ReaderInfoBarText.chapterPercent(info) / 100);
    if (!remote || !this.alive || this.closing) return;
    const position = session.positionOf(remote.fraction);
    this.bookOrbitCapsuleTitle = `书库里读到 ${Math.round(remote.fraction * 100)}%`;
    this.bookOrbitCapsuleDetail = `约第 ${position.chapterIndex + 1} 章${remote.device ? ` · ${remote.device}` : ''}`;
    this.bookOrbitCapsuleVisible = true;
    // 不理会就自己收起；没处理过的提示下次开书还会出（见 BookOrbitProgressSync.finish）。
    this.bookOrbitCapsuleTimer = setTimeout((): void => {
      this.bookOrbitCapsuleTimer = -1;
      this.bookOrbitCapsuleVisible = false;
    }, 12000);
  }

  /** dismissed：用户点了 ×，表示不要书库的位置，之后照常推本机进度。 */
  private closeBookOrbitCapsule(dismissed: boolean): void {
    if (this.bookOrbitCapsuleTimer >= 0) {
      clearTimeout(this.bookOrbitCapsuleTimer);
      this.bookOrbitCapsuleTimer = -1;
    }
    this.bookOrbitCapsuleVisible = false;
    if (dismissed) this.bookOrbitSync?.release();
  }

  private jumpToBookOrbitProgress(): void {
    // 正在换章时先不动，胶囊留着，换完再点。
    if (this.jumpBusy || this.transitioning || this.pendingSlot >= 0) return;
    const session = this.bookOrbitSync;
    const fraction = session ? session.pendingFraction() : -1;
    this.closeBookOrbitCapsule(false);
    if (!session || fraction < 0 || !this.ready || this.chapters.length === 0) return;
    const position = session.positionOf(fraction);
    // 这是用户要的跳转：之后报回的位置不再当作开书位置，照常保存（见 openedPositionKey）。
    this.navigatedSinceOpen = true;
    if (position.chapterIndex === this.chapterIndex) {
      this.run(`__legado.goSpot('', ${position.chapterRatio})`);
      this.ttsUserMoved();
    } else {
      const target = new EpubOriginalTarget();
      if (position.chapterRatio > 0) {
        target.kind = 'spot';
        target.fraction = position.chapterRatio;
      }
      this.showChapter(position.chapterIndex, target, 'fade');
    }
    session.release();
  }

  /**
   * 合书、切排版或退到后台：把本机位置交给同步会话。位置现在就取；关书动画还在走时请求晚一点发，
   * 回调不落进动画里。
   */
  private finishBookOrbitSync(): void {
    const session = this.bookOrbitSync;
    if (!session || !this.ready || this.chapters.length === 0) return;
    const info = this.infoContext();
    const fraction = session.fractionAt(info.chapterIndex, BookOrbitProgressSync.pageRatio(info));
    const send = (): void => {
      session.finish(fraction).catch((): void => {});
    };
    const delay = Math.max(0, (AppStorage.get<number>(SHELF_BOOK_MOTION_UNTIL_KEY) || 0) - Date.now());
    if (delay > 0) setTimeout(send, delay);
    else send();
  }

  private shouldShowBookOrbitCapsule(): boolean {
    return this.bookOrbitCapsuleVisible && this.ready && !this.menuVisible && !this.showTtsPanel &&
      !this.annotationMode;
  }

  @Builder
  bookOrbitCapsule() {
    ReaderRemoteProgressCapsule({
      title: this.bookOrbitCapsuleTitle,
      detail: this.bookOrbitCapsuleDetail,
      darkMode: this.darkMode,
      panelColor: this.solidPanelColor(),
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      subTextColor: ThemeRuntime.subTextColor(this.darkMode),
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      onJump: (): void => this.jumpToBookOrbitProgress(),
      onClose: (): void => this.closeBookOrbitCapsule(true)
    })
      // 与“返回原处”胶囊同一位置（两者不同时显示）。
      .position({
        x: (this.viewWidth - ReaderRemoteProgressCapsule.WIDTH) / 2,
        y: this.viewHeight - this.footerBand() - ReaderRemoteProgressCapsule.HEIGHT - 8
      })
      .visibility(this.ttsCapsuleTurnHidden ? Visibility.Hidden : Visibility.Visible)
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 8 }))
        .animation({ duration: 180, curve: Curve.EaseOut }))
  }

  // ---- 进度 ----

  private scheduleSave(): void {
    if (this.saveTimer >= 0) clearTimeout(this.saveTimer);
    this.saveTimer = setTimeout((): void => {
      this.saveTimer = -1;
      this.saveProgress().catch((error: Error): void => { console.warn('[EpubOriginal] save failed:', error); });
    }, 600);
  }

  private flushAndSyncProgress(): void {
    this.finishBookOrbitSync();
    const context = this.getUIContext().getHostContext();
    this.saveProgress(true).then(async (): Promise<void> => {
      // 同步要在主线程读整个书架：关书时等书回到架上再开始，其余时候立即同步。
      await waitShelfBookMotion();
      if (context) await CloudSyncCoordinator.syncAutomatically(context, CloudSyncCoordinator.TRIGGER_CHANGE);
    }).catch((error: Error): void => { console.warn('[EpubOriginal] progress sync failed:', error); });
  }

  private positionKey(chapter: number, spot: EpubOriginalSpot): string {
    return `${chapter}\n${spot.snippet}`;
  }

  /** 保存进度，同时写好普通阅读器的章内偏移：切回普通阅读器或在别的设备上打开都停在同一处。 */
  // 翻页后的保存很频繁，书架页还挂在阅读页下面：每次都发 shelfUpdateTime 会让它整页重读数据库、重建卡片，
  // 正好落在下一次翻页动画里（真机上一次 20–30ms 的主线程卡顿）。和普通阅读页一样，进度照常写库，
  // 只有离开这本书时（关书、切排版、进详情、退到后台）才通知书架。
  private saveProgress(notifyShelf: boolean = false): Promise<void> {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    if (!this.ready || !this.book || !ReaderProgressCheckpoint.canWrite(this.owner)) return this.saveTask;
    const index = this.chapterIndex;
    const title = this.chapterTitle;
    // 滚动模式的页是一屏，书架进度按同样的页数算。
    const page = this.pageIndex;
    const count = this.pageCount;
    const spot = this.spot;
    const paged = this.paged;
    const zoom = this.zoom;
    const fontChoice = this.fontChoice;
    const fontScope = this.fontScope;
    const timestamp = Date.now();
    const notify = notifyShelf || this.closing;
    const bookUrl = this.bookUrl;
    // 还没收到过位置报回时没有可比的开书位置，当作没动。
    const movedSinceOpen = !!this.openedPositionKey && this.positionKey(index, spot) !== this.openedPositionKey;
    const task = this.saveTask.catch((): void => {}).then(async (): Promise<void> => {
      const latest = await appDb.getBook(bookUrl);
      if (!latest || timestamp < latest.durChapterTime && latest.hasStartedReading()) return;
      const started = latest.hasStartedReading();
      const offset = spot.snippet ? EpubOriginalPosition.offsetFor(await this.nativeText(index), spot) : 0;
      const saved = new EpubOriginalSavedPosition();
      saved.chapter = index;
      saved.offset = offset;
      saved.snippet = spot.snippet;
      saved.fraction = spot.fraction;
      // 书架“最近阅读”排序和置顶优先按 lastReadTime（只更新 durChapterTime 的话，之前在普通阅读器读过的书会停在老位置）。
      // 和普通阅读页一样只在位置变了时刷新：打开看一眼就关的书不挪位，关书缩回时封面还在原处。
      // 还要比开书落定的位置：恢复进度换算出的偏移和存的差几个字不算翻页（见 openedPositionKey）。
      const positionChanged = movedSinceOpen && (!started || latest.durChapterIndex !== index ||
        latest.getVariable(NATIVE_OFFSET_CHAPTER_KEY) !== `${index}` || latest.getVariable(NATIVE_OFFSET_KEY) !== `${offset}`);
      // 没读过的书打开就关：只记版式设置，不标成读过（标了之后书架按导入时间排，会从末尾挪上来）。
      if (!started && !positionChanged) {
        latest.putVariable(ZOOM_KEY, zoom === 100 ? '' : `${zoom}`);
        latest.putVariable(SCROLL_KEY, paged ? '' : '1');
        latest.putVariable(READER_FONT_KEY, fontChoice);
        latest.putVariable(READER_FONT_SCOPE_KEY, fontScope);
        await appDb.updateBookReadingProgress(bookUrl, latest.durChapterTitle, latest.durChapterIndex,
          latest.durChapterPos, latest.durChapterTime, latest.variable, false);
        return;
      }
      const readTime = positionChanged || !latest.durChapterTime ? timestamp : latest.durChapterTime;
      latest.putVariable('readStarted', '1');
      if (positionChanged) latest.putVariable('lastReadTime', `${readTime}`);
      latest.putVariable('readProgressChapterIndex', `${index}`);
      latest.putVariable('readProgressPageCount', `${count}`);
      BookContentProgress.write(latest, index);
      latest.putVariable(NATIVE_OFFSET_KEY, `${offset}`);
      latest.putVariable(NATIVE_OFFSET_CHAPTER_KEY, `${index}`);
      latest.putVariable(POSITION_KEY, JSON.stringify(saved));
      latest.putVariable(SCROLL_KEY, paged ? '' : '1');
      latest.putVariable(ZOOM_KEY, zoom === 100 ? '' : `${zoom}`);
      latest.putVariable(READER_FONT_KEY, fontChoice);
      latest.putVariable(READER_FONT_SCOPE_KEY, fontScope);
      await appDb.updateBookReadingProgress(bookUrl, title, index, page, readTime, latest.variable, positionChanged);
      if (notify) AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      this.reloadRecentReadCard(this.closing);
    });
    this.saveTask = task;
    return task;
  }


  /** 桌面“最近阅读”卡片跟着进度走；翻页保存很频繁，不在退出时每 30 秒最多刷一次。 */
  private reloadRecentReadCard(force: boolean): void {
    const now = Date.now();
    if (!force && now - this.recentReadCardReloadAt < 30000) return;
    this.recentReadCardReloadAt = now;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) return;
    RecentReadCardUpdater.reload(context)
      .catch((error: Error): void => { console.warn('[EpubOriginal] recent card reload failed:', error); });
  }

  // ---- 设置与切换 ----

  private setPaged(paged: boolean): void {
    if (this.paged === paged) return;
    this.paged = paged;
    this.reloadAtCurrentSpot();
    this.scheduleSave();
  }

  private setZoom(zoom: number): void {
    const value = Math.max(50, Math.min(250, Math.round(zoom / 10) * 10));
    if (value === this.zoom) return;
    this.zoom = value;
    // 字号改变后栏数跟着变，重新载入本章再停回原处，页码才准。
    this.reloadAtCurrentSpot();
    this.scheduleSave();
  }

  /** 应用日夜模式变了：页面跟着换深浅（重新载入本章并停回原处）。 */
  onAppDarkChanged(): void {
    this.applySystemBars();
    // 截图盖着时直接换槽位：淡入在截图底下看不见，只会让揭开多等一段。
    if (this.ready && this.alive) this.reloadAtCurrentSpot(this.themeRevealSnapshot ? 'cut' : 'fade');
  }

  /** 与普通阅读页 applyReaderThemeMode 相同：改的是应用全局的日间 / 夜间 / 跟随系统。 */
  private applyThemeMode(nextMode: string, originX: number = -1, originY: number = -1): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const systemDark = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const nextDark = nextMode === 'dark' || (nextMode === 'system' && systemDark);
    // 深浅真的要变时先盖截图，下一帧再切换（与普通阅读页相同，见 ReaderThemeReveal）。
    if (nextDark !== this.darkMode && this.beginThemeReveal(context, originX, originY)) {
      const serial = this.themeRevealSerial;
      ReaderRenderFrame.wait(this.getUIContext(), 50).then((): void => {
        if (serial !== this.themeRevealSerial || !this.alive) return;
        this.commitThemeMode(context, nextMode, nextDark);
        this.finishThemeReveal(serial);
      });
      return;
    }
    this.commitThemeMode(context, nextMode, nextDark);
  }

  private commitThemeMode(context: common.UIAbilityContext, nextMode: string, nextDark: boolean): void {
    // 先同步模式来源，避免 setColorMode 引起的配置更新读到旧值。
    AppThemeModeStore.applyToStorage(nextMode);
    if (this.darkMode !== nextDark) this.darkMode = nextDark;
    AppColorModeApplier.apply(context, AppColorModeApplier.colorModeFor(nextMode));
    AppThemeModeStore.save(context, nextMode).catch((error: Error): void => {
      console.warn('[EpubOriginal] save theme mode failed:', error);
    });
    HdsFeedback.showToast(nextMode === 'light' ? '已切换至日间模式' :
      (nextMode === 'dark' ? '已切换至夜间模式' : '已切换至自动模式'));
  }

  private beginThemeReveal(context: common.UIAbilityContext, originX: number, originY: number): boolean {
    const snapshot = ReaderThemeRevealHelper.capture(context);
    if (!snapshot) return false;
    let left = 0;
    let top = 0;
    let width = this.viewWidth;
    let height = this.viewHeight;
    try {
      const rect = this.getUIContext().getComponentUtils().getRectangleById('epub_original_page_root');
      left = px2vp(rect.windowOffset.x);
      top = px2vp(rect.windowOffset.y);
      width = px2vp(rect.size.width);
      height = px2vp(rect.size.height);
    } catch (_) {
    }
    const centerX = originX >= 0 ? originX - left : width - 48;
    const centerY = originY >= 0 ? originY - top : height - 48;
    const previous = this.themeRevealSnapshot;
    this.themeRevealSerial++;
    this.themeRevealCenterX = centerX;
    this.themeRevealCenterY = centerY;
    this.themeRevealDiameter = ReaderThemeRevealHelper.coverDiameter(centerX, centerY, width, height);
    this.themeRevealProgress = 0;
    this.themeRevealSnapshot = snapshot;
    if (previous) previous.release().catch((): void => {});
    return true;
  }

  /** 本章按新深浅重新载入并换到前面后，从点按处揭开。网页重载比普通正文慢，最多等 2.5 秒。 */
  private async finishThemeReveal(serial: number): Promise<void> {
    await ReaderThemeRevealHelper.waitSettled(this.getUIContext(),
      (): boolean => this.pendingSlot < 0 && !this.transitioning, 2500);
    if (serial !== this.themeRevealSerial || !this.themeRevealSnapshot || !this.alive) return;
    this.getUIContext().animateTo({
      duration: READER_THEME_REVEAL_DURATION,
      curve: Curve.FastOutSlowIn,
      onFinish: (): void => {
        if (serial !== this.themeRevealSerial) return;
        this.releaseThemeReveal();
      }
    }, (): void => {
      this.themeRevealProgress = 1;
    });
  }

  private releaseThemeReveal(): void {
    const snapshot = this.themeRevealSnapshot;
    this.themeRevealSnapshot = null;
    this.themeRevealProgress = 0;
    if (snapshot) snapshot.release().catch((): void => {});
  }

  private toggleDayNight(originX: number = -1, originY: number = -1): void {
    const mode = AppThemeModeStore.normalizeMode(this.appThemeMode);
    const dark = mode === 'dark' || (mode === 'system' && this.darkMode);
    this.applyThemeMode(dark ? 'light' : 'dark', originX, originY);
  }

  /** 关掉文件排版，回到普通阅读器，停在同一处。 */
  private async switchToAppLayout(): Promise<void> {
    if (this.switching) return;
    this.switching = true;
    this.activePanel = '';
    if (this.readAloud?.active()) this.readAloud?.stop();
    try {
      await this.saveProgress(true);
      const latest = await appDb.getBook(this.bookUrl);
      if (latest) {
        // 记住用户选了应用排版；空值会按默认再进文件排版。
        latest.putVariable(LocalBookService.EPUB_ORIGINAL_LAYOUT_KEY, LocalBookService.EPUB_LAYOUT_APP);
        await appDb.updateBook(latest, false);
        // 书架按书籍记录选阅读页，让它重新读一遍，下次从书架打开才不会又进文件排版。
        AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      }
      await this.getUIContext().getRouter().replaceUrl({
        url: 'pages/ReadBook', params: { bookUrl: this.bookUrl, formatChecked: 'true' }
      });
    } catch (error) {
      this.switching = false;
      console.warn('[EpubOriginal] switch to app layout failed:', error);
      HdsFeedback.showToast('切换失败');
    }
  }

  private goChapter(index: number): void {
    if (index < 0 || index >= this.chapters.length) return;
    this.activePanel = '';
    if (index === this.chapterIndex) return;
    // 与快速跳转的左右箭头一致：相邻章滑过去，远处的章淡入。
    const transition = index === this.chapterIndex + 1 ? 'next' : (index === this.chapterIndex - 1 ? 'prev' : 'fade');
    this.showChapter(index, new EpubOriginalTarget(), transition);
  }

  private toggleMenu(): void {
    this.menuToggledAt = Date.now();
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, (): void => {
      this.activePanel = '';
      this.menuVisible = !this.menuVisible;
    });
  }

  private setPanel(panel: string): void {
    if (panel === 'close') {
      this.toggleMenu();
      return;
    }
    this.activePanel = panel;
    this.menuVisible = true;
  }

  private fail(message: string): void {
    this.releaseAdoptReadAloud();
    this.ready = false;
    this.stopSpinner();
    this.failed = true;
    this.statusText = message;
    readStatsTracker.setReadingActive('');
  }

  /** 与 PDF 阅读页一样：正文时隐藏状态栏，菜单出现时一起出来；布局始终全屏，安全区高度不随显隐变化。 */
  onMenuVisibleChange(): void {
    if (!this.menuVisible) this.quickJumpUndoChapter = -1;
    this.restoreKeyboardFocus();
    // 菜单开着时朗读胶囊收起，“停留 3 秒后”也不计时；关上菜单后重新计时。
    if (this.menuVisible) {
      this.cancelTtsDetachCountdown();
    } else if (this.ttsViewDetached) {
      this.restartTtsDetachCountdown();
    }
    this.applySystemBars();
  }

  applySystemBars(): void {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    window.getLastWindow(context).then((mainWindow: window.Window): void => {
      const showStatus = !this.alive || !this.visible || this.menuVisible || !this.ready ||
        !this.readerExtendToStatusBar;
      const dark = this.darkMode;
      mainWindow.setWindowBackgroundColor(ThemeRuntime.pageColor(dark));
      mainWindow.setWindowLayoutFullScreen(true);
      applyReaderSystemBars(mainWindow, showStatus, this.alive && this.visible && this.ready && !this.menuVisible);
      syncDesktopTitleBar(mainWindow, dark);
      syncSystemSafeAreas(mainWindow);
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        isStatusBarLightIcon: dark,
        statusBarContentColor: systemBarContentColor(dark, ThemeRuntime.primaryTextColor(dark)),
        navigationBarColor: '#00000000',
        isNavigationBarLightIcon: dark,
        navigationBarContentColor: ThemeRuntime.primaryTextColor(dark)
      });
    }).catch((error: Error): void => { console.warn('[EpubOriginal] system bars failed:', error); });
  }

  private onShortcut(): void {
    if (this.alive && this.visible && RecentReadShortcut.isPending()) {
      if (RecentReadShortcut.takeIfOpen([this.bookUrl])) return;
      this.saveProgress(true).then((): Promise<boolean> => RecentReadShortcut.openPending(true))
        .catch((error: Error): void => { console.warn('[EpubOriginal] shortcut failed:', error); });
    }
  }

  private async close(): Promise<void> {
    if (this.closing) return;
    this.closing = true;
    // 朗读不停（关掉后在后台接着念），只撤掉高亮，关书截图里不带它。
    if (this.readAloud?.active()) this.ttsClearFocus();
    if (this.shortcutReplace) {
      const shortcutSnapshot = this.captureReaderOpenSnapshot();
      const shortcutSnapshotChapter = this.chapterIndex;
      const shortcutSnapshotIdentity = this.readerOpenSnapshotIdentity();
      try { await this.saveProgress(); } catch (error) { console.warn('[EpubOriginal] exit save failed:', error); }
      this.storeReaderOpenSnapshot(shortcutSnapshot, shortcutSnapshotChapter, shortcutSnapshotIdentity);
      await ReaderOpenSnapshotStore.waitCapture(shortcutSnapshot);
      HomeRoute.replaceWithHome(this.getUIContext().getRouter())
        .catch((): void => { this.getUIContext().getRouter().back(); });
      return;
    }
    // 先收尾没播完的翻开动画，返回转场才有共享 id。与 PDF 页、普通阅读页相同：量得到封面在书架上的位置、
    // 也拿得到垫在后面的首页截图时，整页一段缩回封面格、封面同帧合上（打开的镜像）；否则先合上封面再走共享转场。
    this.finishShelfOpening();
    const openSnapshot = this.captureReaderOpenSnapshot();
    const openSnapshotChapter = this.chapterIndex;
    const openSnapshotIdentity = this.readerOpenSnapshotIdentity();
    const closeTarget = this.openedWithShelfAnimation && this.shelfOpeningCover ?
      ShelfCoverLocator.locate(this.bookUrl) : null;
    const backdrop = closeTarget ? await ShelfCoverLocator.backdrop() : null;
    const selfClose = !!closeTarget && !!backdrop;
    if (selfClose) {
      this.shelfSharedCoverId = detachedShelfSharedCoverId(this.shelfSharedCoverId);
      this.shelfMotionBackdrop = backdrop;
      await ReaderRenderFrame.wait(this.getUIContext());
    }
    const coverClosed = selfClose && closeTarget ? this.closeIntoShelfCover(closeTarget) :
      this.openedWithShelfAnimation ? this.closeShelfCover() : Promise.resolve();
    try { await this.saveProgress(); }
    catch (error) { console.warn('[EpubOriginal] exit save failed:', error); }
    this.storeReaderOpenSnapshot(openSnapshot, openSnapshotChapter, openSnapshotIdentity);
    await coverClosed;
    if (this.openedWithShelfAnimation) {
      AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', true);
      AppStorage.setOrCreate('shelfBookCloseAnimationUrl', this.bookUrl);
      AppStorage.setOrCreate('shelfBookCloseAnimationNonce', Date.now());
    }
    if (selfClose) {
      // 首页先把同一张截图盖在最上面，等自己的封面和进度刷新画好再揭开。
      this.shelfMotionBackdropHandedOff = true;
      AppStorage.setOrCreate<image.PixelMap | null>('shelfReturnBackdrop', this.shelfMotionBackdrop);
    } else {
      // 封面的 SVG 边框不跟着共享转场缩放，见 ReaderShelfCoverOpening.showFrame。
      this.shelfCoverFrameVisible = false;
    }
    this.getUIContext().getRouter().back();
  }

  private closeIntoShelfCover(target: ShelfOpeningCover): Promise<void> {
    this.shelfCoverVisible = true;
    this.shelfCoverFillImage = true;
    this.shelfCoverCropAspect = shelfCoverCropAspect(target);
    AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY,
      Date.now() + SHELF_COVER_OPEN_DURATION + SHELF_BOOK_MOTION_SETTLE);
    return new Promise<void>((resolve: () => void): void => {
      this.getUIContext().animateTo({
        duration: SHELF_COVER_OPEN_DURATION, curve: SHELF_COVER_MOTION_CURVE,
        expectedFrameRateRange: SHELF_COVER_FRAME_RATE, onFinish: resolve
      }, (): void => {
        this.shelfOpenScaleX = target.boundsWidth / target.windowWidth;
        this.shelfOpenScaleY = target.boundsHeight / target.windowHeight;
        this.shelfOpenTranslateX = target.boundsX;
        this.shelfOpenTranslateY = target.boundsY;
        this.shelfOpenLean = shelfCoverLean(target);
        this.shelfCoverAngle = 0;
        this.shelfCoverScaleX = 1;
        this.shelfCoverShade = 0;
      });
      if (!shelfCoverTurned(target) && this.shelfMotionBackdrop && this.shelfOpeningCover &&
        shelfCoverSeeThrough(this.shelfOpeningCover)) {
        // 透明底封面：镂空处透出的页面先淡、垫着的页底后淡，露出书架图，落地时和书架上一样只剩图案。
        this.shelfCloseSeeThrough = true;
        this.getUIContext().animateTo({
          duration: SHELF_SEE_THROUGH_TEXT_FADE, curve: Curve.EaseInOut, expectedFrameRateRange: SHELF_COVER_FRAME_RATE
        }, (): void => {
          this.shelfCloseTextOpacity = 0;
        });
        this.getUIContext().animateTo({
          duration: SHELF_SEE_THROUGH_BACK_FADE, delay: SHELF_SEE_THROUGH_BACK_DELAY, curve: Curve.EaseInOut,
          expectedFrameRateRange: SHELF_COVER_FRAME_RATE
        }, (): void => {
          this.shelfCloseBackOpacity = 0;
        });
      }
      if (shelfCoverTurned(target) && this.shelfMotionBackdrop) {
        // 落地前淡出，露出垫在后面书架图里那本侧转的书，不在最后一帧从正面跳成侧转。
        this.shelfTurnedBlend = true;
        this.getUIContext().animateTo({
          duration: SHELF_TURNED_FADE_OUT, delay: SHELF_COVER_OPEN_DURATION - SHELF_TURNED_FADE_OUT,
          curve: Curve.Linear, expectedFrameRateRange: SHELF_COVER_FRAME_RATE
        }, (): void => {
          this.shelfOpenOpacity = 0;
        });
      }
    });
  }

  pageTransition() {
    if (this.openedWithShelfAnimation || AppStorage.get<boolean>('shelfReaderDirectTransition') === true) {
      PageTransitionEnter({ type: RouteType.Push, duration: 0 })
      PageTransitionExit({ type: RouteType.Pop, duration: 0 })
    } else if (this.shortcutDirect) {
      PageTransitionEnter({ type: RouteType.Push, duration: 0 })
    }
  }

  /**
   * 没有放大动画时（量不到封面位置、关了开书动画）撤掉“直接转场”的标记。首页和这一页的转场要到首帧画出时才取它，
   * 一进来就撤会按默认转场整页滑进来；等转场取过再撤。
   */
  private clearDirectTransitionLater(): void {
    this.directTransitionTimer = setTimeout((): void => {
      this.directTransitionTimer = -1;
      if (!this.closing) AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
    }, SHELF_COVER_OPEN_DURATION + 100);
  }

  private prepareShelfOpening(): void {
    const cover = this.shelfOpeningCover;
    if (!this.openedWithShelfAnimation || !cover || cover.boundsWidth <= 0 || cover.boundsHeight <= 0 ||
      cover.windowWidth <= cover.boundsWidth || cover.windowHeight <= cover.boundsHeight) {
      return;
    }
    this.shelfPendingSharedCoverId = this.shelfSharedCoverId;
    this.shelfSharedCoverId = '';
    this.shelfOpenScaleX = cover.boundsWidth / cover.windowWidth;
    this.shelfOpenScaleY = cover.boundsHeight / cover.windowHeight;
    this.shelfOpenTranslateX = cover.boundsX;
    this.shelfOpenTranslateY = cover.boundsY;
    this.shelfOpenLean = shelfCoverLean(cover);
    this.shelfOpenOpacity = shelfCoverTurned(cover) ? 0 : 1;
    this.shelfTurnedBlend = shelfCoverTurned(cover);
    this.shelfCoverAngle = 0;
    this.shelfCoverScaleX = 1;
    this.shelfCoverShade = 0;
    this.shelfCoverFillImage = true;
    this.shelfCoverCropAspect = shelfCoverCropAspect(cover);
    this.shelfCoverVisible = true;
    this.shelfOpenAnimating = true;
  }

  private startShelfOpening(): void {
    if (!this.shelfOpenAnimating || this.shelfOpenStarted || this.shelfOpenStartTimer >= 0) return;
    const begin = (): void => this.beginShelfOpening();
    this.shelfOpenStartTimer = setTimeout(begin, SHELF_COVER_OPEN_START_CAP);
    try {
      this.getUIContext().postFrameCallback(new ShelfOpeningFrameStarter(begin));
    } catch (error) {
      begin();
    }
  }

  private beginShelfOpening(): void {
    if (this.shelfOpenStartTimer >= 0) { clearTimeout(this.shelfOpenStartTimer); this.shelfOpenStartTimer = -1; }
    if (!this.shelfOpenAnimating || this.shelfOpenStarted) return;
    this.shelfOpenStarted = true;
    AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY,
      Date.now() + SHELF_COVER_OPEN_DURATION + SHELF_BOOK_MOTION_SETTLE);
    this.getUIContext().animateTo({
      duration: SHELF_COVER_OPEN_DURATION, curve: SHELF_COVER_MOTION_CURVE,
      expectedFrameRateRange: SHELF_COVER_FRAME_RATE, onFinish: (): void => this.finishShelfOpening()
    }, (): void => {
      this.shelfOpenScaleX = 1;
      this.shelfOpenScaleY = 1;
      this.shelfOpenTranslateX = 0;
      this.shelfOpenTranslateY = 0;
      this.shelfOpenLean = 0;
      this.shelfCoverAngle = SHELF_COVER_OPEN_ANGLE;
      this.shelfCoverScaleX = 0;
      this.shelfCoverShade = 0.5;
    });
    if (this.shelfOpenOpacity < 1) {
      this.getUIContext().animateTo({
        duration: SHELF_TURNED_FADE_IN, curve: Curve.Linear, expectedFrameRateRange: SHELF_COVER_FRAME_RATE,
        onFinish: (): void => {
          if (this.shelfOpenOpacity >= 1) this.shelfTurnedBlend = false;
        }
      }, (): void => {
        this.shelfOpenOpacity = 1;
      });
    }
  }

  private finishShelfOpening(): void {
    if (!this.shelfOpenAnimating) return;
    if (this.shelfOpenStartTimer >= 0) { clearTimeout(this.shelfOpenStartTimer); this.shelfOpenStartTimer = -1; }
    this.shelfOpenAnimating = false;
    this.dropShelfOpeningBackdrop();
    AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
    this.shelfOpenScaleX = 1;
    this.shelfOpenScaleY = 1;
    this.shelfOpenTranslateX = 0;
    this.shelfOpenTranslateY = 0;
    this.shelfOpenLean = 0;
    this.shelfOpenOpacity = 1;
    this.shelfTurnedBlend = false;
    if (this.shelfCoverAngle === SHELF_COVER_OPEN_ANGLE) this.shelfCoverVisible = false;
    this.shelfCoverFillImage = false;
    if (this.shelfPendingSharedCoverId) {
      this.shelfSharedCoverId = this.shelfPendingSharedCoverId;
      this.shelfPendingSharedCoverId = '';
    }
  }

  /**
   * 取走书架点开时截的首页图，放大期间垫在整页后面（关书缩回时也用同一个位置）；
   * 没在放大（量不到封面位置、动画关闭）就直接释放。
   */
  private takeShelfOpeningBackdrop(): void {
    const backdrop = AppStorage.get<image.PixelMap | null>(SHELF_OPENING_BACKDROP_KEY) || null;
    if (!backdrop) return;
    AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_BACKDROP_KEY, null);
    if (this.shelfOpenAnimating && !this.shelfMotionBackdrop) {
      this.shelfMotionBackdrop = backdrop;
    } else {
      backdrop.release().catch((): void => {});
    }
  }

  /** 放大结束后整页已盖满窗口，撤下书架图；隔一会儿再释放，免得当前帧还在画它。 */
  private dropShelfOpeningBackdrop(): void {
    const backdrop = this.shelfMotionBackdrop;
    if (!backdrop || this.shelfMotionBackdropHandedOff) return;
    this.shelfMotionBackdrop = null;
    setTimeout((): void => { backdrop.release().catch((): void => {}); }, 120);
  }

  /** 取书架或桌面卡片交来的上一页的图：是这本书、且确实在做翻开动画（或由卡片直接打开）才用。 */
  private takeShelfOpeningPageSnapshot(): void {
    const pixelMap = AppStorage.get<image.PixelMap | null>(SHELF_OPENING_PAGE_SNAPSHOT_KEY) || null;
    const meta = AppStorage.get<string>(`${SHELF_OPENING_PAGE_SNAPSHOT_KEY}Meta`) || '';
    AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_PAGE_SNAPSHOT_KEY, null);
    AppStorage.setOrCreate<string>(`${SHELF_OPENING_PAGE_SNAPSHOT_KEY}Meta`, '');
    if (!pixelMap || !(this.shelfOpenAnimating || this.shortcutDirect)) return;
    const separator = meta.indexOf('\n');
    if (separator < 0 || meta.substring(0, separator) !== this.bookUrl) return;
    const identity = meta.substring(separator + 1);
    // 关书截图可能已带着当时的护眼滤层：与现在一致就在盖图期间藏起实时滤层，免得叠两层发黄；不一致就不用这张图。
    const eyeCareTint = ReaderEyeCare.snapshotTint(identity);
    if (eyeCareTint === ReaderEyeCare.SNAPSHOT_MISMATCH) return;
    this.shelfOpeningPageSnapshotTinted = eyeCareTint === ReaderEyeCare.SNAPSHOT_TINTED;
    this.shelfOpeningPageSnapshotIdentity = identity;
    this.shelfOpeningPageSnapshot = pixelMap;
    this.shelfOpeningPageSnapshotTimer = setTimeout((): void => {
      this.shelfOpeningPageSnapshotTimer = -1;
      this.dropShelfOpeningPageSnapshot();
    }, 4000);
  }

  /** 正文就绪：图与现在要画的一致就等这一帧画出来再撤，不一致立即撤。 */
  private settleShelfOpeningPageSnapshot(): void {
    if (!this.shelfOpeningPageSnapshot) return;
    const same = this.readerOpenSnapshotIdentity() === this.shelfOpeningPageSnapshotIdentity;
    ReaderOpenTrace.mark(this.bookUrl, 'page-snapshot-settled', same ? 'same' : 'different');
    if (!same) {
      this.dropShelfOpeningPageSnapshot();
      return;
    }
    try {
      this.getUIContext().postFrameCallback(new ShelfOpeningFrameStarter((): void => this.dropShelfOpeningPageSnapshot()));
    } catch (_) {
      this.dropShelfOpeningPageSnapshot();
    }
  }

  private dropShelfOpeningPageSnapshot(): void {
    if (this.shelfOpeningPageSnapshotTimer >= 0) {
      clearTimeout(this.shelfOpeningPageSnapshotTimer);
      this.shelfOpeningPageSnapshotTimer = -1;
    }
    this.shelfOpeningPageSnapshot = null;
    this.shelfOpeningPageSnapshotIdentity = '';
  }

  /** 这一页此刻的渲染身份：关书时随图存下，下次打开正文就绪时比对。 */
  private readerOpenSnapshotIdentity(): string {
    // 不带章内位置：就绪时 spot 还没从网页回报，而位置本身由保存的进度决定，书架已按章节核对过。
    return `${this.chapterIndex}|${this.zoom}|${this.paged}|${this.darkMode}|${ReaderEyeCare.snapshotTag()}`;
  }

  /** 关书时把当前页整张离屏截下来（与首页截图并行），下次从书架打开先盖它。 */
  private captureReaderOpenSnapshot(): Promise<image.PixelMap | null> {
    if (!this.ready || this.failed || this.shelfOpenAnimating) return Promise.resolve(null);
    return this.getUIContext().getComponentSnapshot().get('epub_original_root', { scale: 1, waitUntilRenderFinished: true })
      .catch((error: Error): image.PixelMap | null => {
        console.warn('[OpenSnapshot] capture failed:', error);
        return null;
      });
  }

  /** 进度已保存后登记这张图；chapterIndex 要与保存的进度一致，书架按它判断图是否还成立。 */
  private storeReaderOpenSnapshot(capture: Promise<image.PixelMap | null>, chapterIndex: number, identity: string): void {
    const meta = new ReaderOpenSnapshotMeta();
    meta.bookUrl = this.bookUrl;
    meta.chapterIndex = chapterIndex;
    meta.identity = identity;
    meta.dark = this.darkMode;
    meta.themeRevision = AppStorage.get<number>('themeRevision') || 0;
    const context = getContext(this);
    capture.then((pixelMap: image.PixelMap | null): void => {
      if (pixelMap) ReaderOpenSnapshotStore.save(context, meta, pixelMap);
    });
  }

  private closeShelfCover(): Promise<void> {
    if (!this.shelfOpeningCover) return Promise.resolve();
    this.shelfCoverVisible = true;
    AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY,
      Date.now() + SHELF_COVER_CLOSE_DURATION + SHELF_COVER_OPEN_DURATION + SHELF_BOOK_MOTION_SETTLE);
    return new Promise<void>((resolve: () => void): void => {
      this.getUIContext().animateTo({
        duration: SHELF_COVER_CLOSE_DURATION, curve: Curve.Friction,
        expectedFrameRateRange: SHELF_COVER_FRAME_RATE, onFinish: resolve
      }, (): void => {
        this.shelfCoverAngle = 0;
        this.shelfCoverScaleX = 1;
        this.shelfCoverShade = 0;
      });
    });
  }

  // ---- 朗读：文字取自网页正文，念到哪句高亮哪句并翻页跟随；面板、音色与系统媒体控件和普通阅读页共用 ----

  private ensureReadAloud(): EpubOriginalReadAloud {
    if (!this.readAloud) this.readAloud = new EpubOriginalReadAloud(this.readAloudHost());
    return this.readAloud;
  }

  /** 这一页给朗读的内容与动作：网页正文、高亮翻页、按页算的进度。 */
  private readAloudHost(): EpubReadAloudHost {
    const host: EpubReadAloudHost = {
      context: (): common.UIAbilityContext => this.getUIContext().getHostContext() as common.UIAbilityContext,
      bookUrl: (): string => this.bookUrl,
      bookName: (): string => this.book?.name || this.title,
      author: (): string => this.book?.author || '',
      chapterIndex: (): number => this.chapterIndex,
      chapterTitles: (): string[] => this.ttsChapterTitles(),
      chapterProgress: (): number => Math.min(1, (Math.max(0, this.pageIndex) + 1) / Math.max(1, this.pageCount)),
      positionLabel: (): string => `第 ${this.pageIndex + 1}/${Math.max(1, this.pageCount)} 页`,
      cover: (): ResourceStr => this.ttsCover(),
      coverRaw: (): ResourceStr => BookCoverResolver.first(this.book, this.darkMode),
      speech: (): Promise<EpubSpeechText | null> => this.ttsSpeech(),
      focus: (start: number, end: number, _text: string): void => this.ttsFocus(start, end),
      clearFocus: (): void => this.ttsClearFocus(),
      openChapter: (index: number): Promise<boolean> => this.ttsOpenChapter(index),
      openMimoSettings: (): void => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/MimoSettings' }).catch((error: Error): void => {
          console.warn('[EpubOriginal] open MiMo settings failed:', error);
        });
      },
      changed: (): void => this.onTtsStateChanged(),
      stopped: (): void => {}
    };
    return host;
  }

  /** 页面关掉时：还在朗读就交给后台接着念，否则释放。 */
  private handOffReadAloud(): void {
    this.releaseAdoptReadAloud();
    const tts = this.readAloud;
    this.readAloud = null;
    if (!tts) return;
    if (!tts.active() || !this.book || this.chapters.length === 0) {
      tts.shutdown();
      return;
    }
    const seed = new EpubOriginalBackgroundSeed();
    seed.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    seed.ui = this.getUIContext();
    seed.book = this.book;
    seed.chapters = this.chapters;
    seed.chapterIndex = this.chapterIndex;
    seed.spot = this.spot;
    seed.cover = this.ttsCover();
    seed.coverRaw = BookCoverResolver.first(this.book, this.darkMode);
    seed.ownerId = tts.ownerId;
    tts.detach(new EpubOriginalBackgroundHost(seed));
  }

  /** 排好版了：把后台在念的这本书接回来，从正在念的那句接着念、高亮并翻到那里。 */
  private takeOverReadAloud(): void {
    const tts = this.adoptReadAloud;
    this.adoptReadAloud = null;
    if (!tts) return;
    if (this.readAloud && this.readAloud !== tts) this.readAloud.shutdown();
    this.readAloud = tts;
    tts.attach(this.readAloudHost()).catch((error: Error): void => {
      console.warn('[EpubOriginal] take over read aloud failed:', error);
    });
  }

  private releaseAdoptReadAloud(): void {
    this.adoptReadAloud?.unclaim();
    this.adoptReadAloud = null;
  }

  private ttsTitles: string[] = [];

  private ttsChapterTitles(): string[] {
    if (this.ttsTitles.length !== this.chapters.length) {
      this.ttsTitles = this.chapters.map((chapter: BookChapter, index: number): string =>
        chapter.title || `第${index + 1}章`);
    }
    return this.ttsTitles;
  }

  /** 朗读面板与目录用的封面：书架当前显示的那张，加密的书源封面先换成缓存的解密图。 */
  private ttsCover(): ResourceStr {
    const raw = BookCoverResolver.first(this.book, this.darkMode);
    if (typeof raw !== 'string' || !raw) return raw;
    const context = getContext(this);
    return BookCoverCache.resolveCachedCover(context, raw) || BookCoverCache.displayCover(context, raw);
  }

  private onTtsStateChanged(): void {
    const tts = this.readAloud;
    const active = !!tts && tts.active();
    const wasPaused = this.ttsPaused;
    this.ttsActive = active;
    this.ttsPaused = !!tts && (tts.paused || !tts.speaking);
    if (!active) {
      this.clearTtsViewDetached();
    } else if (this.ttsViewDetached && wasPaused !== this.ttsPaused) {
      if (this.ttsPaused) this.cancelTtsDetachCountdown(); else this.restartTtsDetachCountdown();
    }
    if (!active) {
      this.showTtsCatalog = false;
      if (this.showTtsPanel) this.closeTtsPanel();
    }
    this.updateKeySubscription();
    this.schedulePrewarm();
  }

  /** 朗读按钮、胶囊、“更多操作”：打开朗读面板，没在念就从当前屏开始念。 */
  private openTtsPanel(): void {
    if (!this.ready || this.failed) return;
    if (this.isFixedChapter(this.chapterIndex)) {
      HdsFeedback.showToast('固定版式的页面暂不支持朗读');
      return;
    }
    const tts = this.ensureReadAloud();
    tts.prepare();
    this.activePanel = '';
    this.menuVisible = false;
    if (!tts.active()) {
      tts.start(-1, true).catch((error: Error): void => console.warn('[EpubOriginal] tts start failed:', error));
    }
    this.getUIContext().animateTo({ duration: 280, curve: Curve.Friction }, (): void => {
      this.showTtsPanel = true;
    });
  }

  private closeTtsPanel(): void {
    this.showTtsCatalog = false;
    this.getUIContext().animateTo({ duration: 190, curve: Curve.EaseIn }, (): void => {
      this.showTtsPanel = false;
    });
  }

  private openTtsCatalog(): void {
    const titles = ReaderTtsFloatingSession.catalogTitles();
    if (titles.length === 0) {
      HdsFeedback.showToast('暂未获取到朗读目录');
      return;
    }
    this.ttsCatalogSource.replace(this.ttsCatalogReverse ? titles.slice().reverse() : titles);
    this.showTtsCatalog = true;
    this.scrollTtsCatalogToCurrent();
  }

  private toggleTtsCatalogOrder(): void {
    this.ttsCatalogReverse = !this.ttsCatalogReverse;
    const titles = ReaderTtsFloatingSession.catalogTitles();
    this.ttsCatalogSource.replace(this.ttsCatalogReverse ? titles.slice().reverse() : titles);
    this.scrollTtsCatalogToCurrent();
  }

  private scrollTtsCatalogToCurrent(): void {
    setTimeout((): void => {
      if (!this.showTtsCatalog) return;
      try {
        this.ttsCatalogScroller.scrollToIndex(this.ttsCatalogDisplayIndex(ReaderTtsFloatingSession.catalogIndex()),
          false, ScrollAlign.CENTER);
      } catch (_) {
      }
    }, 0);
  }

  /** 目录正序 / 倒序显示时，显示位置与章节序号互换（两个方向的换算相同）。 */
  private ttsCatalogDisplayIndex(index: number): number {
    const count = ReaderTtsFloatingSession.catalogCount();
    return this.ttsCatalogReverse ? count - 1 - index : index;
  }

  private waitMs(ms: number): Promise<void> {
    return new Promise<void>((resolve) => setTimeout(resolve, ms));
  }

  /** 取前面网页里要念的文字；正在换章、翻页时等它落定再取。 */
  private async ttsSpeech(): Promise<EpubSpeechText | null> {
    for (let i = 0; i < 60 && this.alive && (this.transitioning || this.pendingSlot >= 0 || this.turnActive); i++) {
      await this.waitMs(50);
    }
    const slot = this.front();
    if (!this.alive || !this.ready || !slot.attached || !slot.ready) return null;
    try {
      const result = await slot.controller.runJavaScript(
        'window.__legado && __legado.speechInfo ? __legado.speechInfo() : ""');
      const raw = JSON.parse(result) as string;
      if (typeof raw !== 'string' || !raw) return null;
      const value = JSON.parse(raw) as EpubSpeechText;
      const speech = new EpubSpeechText();
      speech.text = `${value.text || ''}`;
      speech.start = Math.max(0, Number(value.start) || 0);
      speech.breaks = Array.isArray(value.breaks) ?
        value.breaks.map((item: number): number => Number(item) || 0) : [];
      return speech;
    } catch (error) {
      console.warn('[EpubOriginal] read speech text failed:', error);
      return null;
    }
  }

  /** 高亮正在念的那句；翻页模式下它到了下一页就翻过去（用户能看到时播翻页动画）。 */
  private ttsFocus(start: number, end: number): void {
    if (this.ttsHoldingTurn) {
      this.ttsDeferredMark = [start, end];
      return;
    }
    const slot = this.front();
    if (!this.alive || !slot.attached) return;
    const serial = ++this.ttsFocusSerial;
    const color = EpubOriginalScript.ttsMarkColor(ThemeRuntime.accentColor(this.darkMode), this.darkMode);
    const script = `window.__legado && __legado.ttsMark ? __legado.ttsMark(${Math.round(start)}, ${Math.round(end)}, ` +
      `${JSON.stringify(color)}, ${this.darkMode ? 'true' : 'false'}) : ""`;
    try {
      slot.controller.runJavaScript(script).then((result: string): void => {
        if (serial !== this.ttsFocusSerial || slot.id !== this.frontSlot) return;
        let page = -1;
        try {
          const raw = JSON.parse(result) as string;
          if (typeof raw === 'string' && raw) page = Number((JSON.parse(raw) as EpubOriginalReport).page);
        } catch (_) {
          page = -1;
        }
        if (Number.isFinite(page)) {
          this.ttsSpokenPage = page;
          this.ttsFollowPage(page, serial, 0);
        }
      }).catch((error: Error): void => console.warn('[EpubOriginal] tts mark failed:', error));
    } catch (error) {
      console.warn('[EpubOriginal] tts mark failed:', error);
    }
  }

  private ttsFollowPage(page: number, serial: number, attempt: number): void {
    if (this.alive && serial === this.ttsFocusSerial && (this.ttsViewDetached || this.ttsHoldingTurn)) {
      // 不跟随翻页：只高亮不翻页；念到用户正在看的这一页时恢复跟随。
      if (!this.ttsHoldingTurn && page === this.pageIndex) this.clearTtsViewDetached();
      return;
    }
    if (!this.alive || serial !== this.ttsFocusSerial || !this.paged || page < 0 || page === this.pageIndex) return;
    if (this.transitioning || this.pendingSlot >= 0 || this.turnActive || this.turnController.busy() || this.jumpBusy) {
      if (attempt < 12) {
        setTimeout((): void => this.ttsFollowPage(page, serial, attempt + 1), TTS_FOLLOW_RETRY_MS);
      }
      return;
    }
    if (this.visible && !this.closing && !this.showTtsPanel && page === this.pageIndex + 1) {
      this.ttsTurnAt = Date.now();
      // 与普通阅读页的朗读翻页一样不震动。
      this.turnController.turn(1, true);
      return;
    }
    // 看不到页面（面板盖着、退到后台）或隔了不止一页：直接换过去。
    this.run(`__legado.goPage(${page}, false)`);
  }

  /** 用户自己翻页、跳转、改了版式：不跟随状态结束，朗读从新位置重开（暂停着就记下新位置）。 */
  private ttsUserMoved(): void {
    this.clearTtsViewDetached();
    this.readAloud?.userMoved();
  }

  /** 这次翻页是否按“不跟随/停留 3 秒后”处理：翻页模式下、引擎还握着语音（含读者已在别的章节）。 */
  private shouldHoldTtsOnTurn(): boolean {
    const tts = this.readAloud;
    return TtsTurnFollow.normalize(this.ttsTurnFollow) !== TtsTurnFollow.NOW && this.paged && !!tts &&
      tts.speechChapter() >= 0;
  }

  private refreshTtsViewDetached(restartCountdown: boolean): void {
    const tts = this.readAloud;
    const speechChapter = tts ? tts.speechChapter() : -1;
    // 朗读在念别的章节：那一章的页码对这一章没有意义。
    if (speechChapter >= 0 && speechChapter !== this.chapterIndex) this.ttsSpokenPage = -1;
    const away = speechChapter >= 0 && (speechChapter !== this.chapterIndex ||
      (this.ttsSpokenPage >= 0 && this.ttsSpokenPage !== this.pageIndex));
    if (!away) {
      this.clearTtsViewDetached();
      return;
    }
    this.ttsViewDetached = true;
    if (restartCountdown) this.restartTtsDetachCountdown();
  }

  private clearTtsViewDetached(): void {
    this.cancelTtsDetachCountdown();
    if (this.ttsViewDetached) this.ttsViewDetached = false;
  }

  private restartTtsDetachCountdown(): void {
    this.cancelTtsDetachCountdown();
    if (TtsTurnFollow.normalize(this.ttsTurnFollow) !== TtsTurnFollow.DELAY || !this.ttsViewDetached ||
      this.menuVisible || this.ttsPaused) return;
    this.ttsDetachCountdownSerial++;
    this.ttsDetachCountdownKey = this.ttsDetachCountdownSerial;
    this.ttsDetachCountdownTimer = setTimeout((): void => {
      this.ttsDetachCountdownTimer = -1;
      this.ttsDetachCountdownKey = 0;
      if (!this.alive || !this.visible || !this.ttsViewDetached || this.menuVisible || this.ttsPaused ||
        this.turnActive || this.transitioning) return;
      this.ttsListenHere();
    }, TtsTurnFollow.DELAY_MS);
  }

  private cancelTtsDetachCountdown(): void {
    if (this.ttsDetachCountdownTimer >= 0) {
      clearTimeout(this.ttsDetachCountdownTimer);
      this.ttsDetachCountdownTimer = -1;
    }
    if (this.ttsDetachCountdownKey !== 0) this.ttsDetachCountdownKey = 0;
  }

  /** 胶囊“从本页听”与 3 秒计时走完：从当前这一页读起，暂停着也直接开播。 */
  private ttsListenHere(): void {
    this.clearTtsViewDetached();
    const tts = this.readAloud;
    if (!tts) return;
    const wasPaused = tts.paused;
    tts.userMoved();
    if (wasPaused) {
      tts.toggle().catch((error: Error): void => console.warn('[EpubOriginal] listen here failed:', error));
    }
  }

  /** 胶囊“回到朗读处”：翻回朗读正在念的那一页（在别的章节时先打开那一章），恢复跟随。 */
  private ttsReturnToSpoken(): void {
    if (this.turnActive || this.transitioning) return;
    const tts = this.readAloud;
    const speechChapter = tts ? tts.speechChapter() : -1;
    if (tts && speechChapter >= 0 && speechChapter !== this.chapterIndex) {
      this.clearTtsViewDetached();
      this.ttsOpenChapter(speechChapter).then((opened: boolean): void => {
        if (opened) tts.refocus();
      });
      return;
    }
    const page = this.ttsSpokenPage;
    this.clearTtsViewDetached();
    if (page >= 0 && page !== this.pageIndex) this.run(`__legado.goPage(${page}, false)`);
  }

  private shouldShowTtsHoldCapsule(): boolean {
    return this.ttsViewDetached && this.ttsActive && this.ready && !this.menuVisible && !this.showTtsPanel &&
      !this.annotationMode;
  }

  /** 胶囊压在页脚正中（左右的进度、时间照常露出）；没有页脚时停在手势条上方。 */
  private ttsHoldCapsuleTop(): number {
    const height = ReaderTtsHoldCapsule.HEIGHT;
    if (!this.footerShown()) return this.viewHeight - this.navBarHeight - height - 12;
    const footerHeight = this.footerLineHeight() + this.infoBarConfig().footerExtraHeight();
    const footerCenter = this.footerBottomInset() + footerHeight / 2;
    return Math.min(this.viewHeight - footerCenter - height / 2, this.viewHeight - height - 4);
  }

  @Builder
  ttsHoldCapsule() {
    ReaderTtsHoldCapsule({
      countdownKey: this.ttsDetachCountdownKey,
      countdownMs: TtsTurnFollow.DELAY_MS,
      darkMode: this.darkMode,
      panelColor: this.solidPanelColor(),
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      dividerColor: this.darkMode ? '#26FFFFFF' : '#14000000',
      onBack: (): void => this.ttsReturnToSpoken(),
      onListenHere: (): void => this.ttsListenHere()
    })
      .position({ x: (this.viewWidth - ReaderTtsHoldCapsule.WIDTH) / 2, y: this.ttsHoldCapsuleTop() })
      .visibility(this.ttsCapsuleTurnHidden ? Visibility.Hidden : Visibility.Visible)
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 8 }))
        .animation({ duration: 180, curve: Curve.EaseOut }))
  }

  private ttsClearFocus(): void {
    this.ttsFocusSerial++;
    this.ttsSpokenPage = -1;
    for (const slot of this.slots) {
      if (!slot.attached) continue;
      try {
        slot.controller.runJavaScript('window.__legado && __legado.ttsClear && __legado.ttsClear()')
          .catch((): void => {});
      } catch (_) {
      }
    }
  }

  /** 朗读换章：换到那一章开头，等它显示出来（用户看得到时与翻章一样滑过去）。 */
  private ttsOpenChapter(index: number): Promise<boolean> {
    if (!this.alive || !this.ready || index < 0 || index >= this.chapters.length) return Promise.resolve(false);
    // 朗读把页面带去别的章节（读者不在下一章时朗读换章、目录选章、回到朗读处）：不跟随状态随之结束。
    this.clearTtsViewDetached();
    return new Promise<boolean>((resolve) => {
      this.resolveTtsChapter(false);
      const waiter = new EpubTtsChapterWaiter(index, resolve);
      this.ttsChapterWaiter = waiter;
      waiter.timer = setTimeout((): void => {
        if (this.ttsChapterWaiter === waiter) this.resolveTtsChapter(false);
      }, TTS_CHAPTER_TIMEOUT_MS);
      const animate = this.visible && !this.closing && !this.showTtsPanel;
      const transition = !animate ? 'cut' :
        (index === this.chapterIndex + 1 ? 'next' : (index === this.chapterIndex - 1 ? 'prev' : 'fade'));
      this.showChapter(index, new EpubOriginalTarget(), transition);
    });
  }

  private resolveTtsChapter(opened: boolean): void {
    const waiter = this.ttsChapterWaiter;
    this.ttsChapterWaiter = null;
    if (!waiter) return;
    if (waiter.timer >= 0) clearTimeout(waiter.timer);
    waiter.resolve(opened);
  }

  @Builder
  ttsPlayerPanel() {
    ReaderTtsPlayerPanel({
      sharedMotionId: '',
      darkMode: this.darkMode,
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      playButtonColor: ThemeRuntime.buttonColor(this.darkMode),
      primaryTextColor: ThemeRuntime.primaryTextColor(this.darkMode),
      subTextColor: ThemeRuntime.subTextColor(this.darkMode),
      panelColor: this.solidPanelColor(),
      backgroundThemeId: ThemeRuntime.ttsPanelThemeId(this.darkMode),
      topInset: this.statusBarHeight,
      bottomInset: this.navBarHeight,
      viewportHeight: this.viewHeight,
      onClose: (): void => this.closeTtsPanel(),
      onOpenCatalog: (): void => this.openTtsCatalog()
    })
  }

  @Builder
  ttsCatalogContent() {
    TtsCatalogSheet({
      bookUrl: this.bookUrl,
      darkMode: this.darkMode,
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      primaryTextColor: ThemeRuntime.primaryTextColor(this.darkMode),
      subTextColor: ThemeRuntime.subTextColor(this.darkMode),
      controlIconColor: ThemeRuntime.primaryTextColor(this.darkMode),
      bookName: this.title,
      bookInitial: (this.title || '书').substring(0, 1),
      cover: this.ttsCover(),
      bookSubtitle: this.book?.author || '',
      count: ReaderTtsFloatingSession.catalogCount(),
      currentDisplayIndex: this.ttsCatalogDisplayIndex(ReaderTtsFloatingSession.catalogIndex()),
      reverseOrder: this.ttsCatalogReverse,
      bottomInset: this.navBarHeight,
      viewportHeight: this.viewHeight,
      scroller: this.ttsCatalogScroller,
      source: this.ttsCatalogSource,
      isCached: (_displayIndex: number): boolean => false,
      onToggleOrder: (): void => this.toggleTtsCatalogOrder(),
      onSelect: (displayIndex: number): void => {
        this.showTtsCatalog = false;
        ReaderTtsFloatingSession.selectCatalogIndex(this.ttsCatalogDisplayIndex(displayIndex));
      },
      onClose: (): void => {
        this.showTtsCatalog = false;
      }
    })
  }

  private ttsCatalogSheetOptions(): SheetOptions {
    return this.wideSheet(ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      height: TtsCatalogSheet.sheetHeight(this.viewHeight),
      dragBar: false,
      showClose: false,
      onWillDismiss: (): void => {
        this.showTtsCatalog = false;
      },
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.darkMode, ThemeRuntime.accentColor(this.darkMode)));
  }

  /** 半模态在宽窗口里靠右或限宽，与普通阅读页一致，见 WideWindowSheet。 */
  private wideSheet(options: SheetOptions): SheetOptions {
    return WideWindowSheet.apply(options, this.viewWidth, this.viewHeight);
  }

  // ---- 界面 ----

  private progressText(): string {
    if (!this.ready) return '';
    // 两种翻页方式都按页显示（滚动模式一屏算一页），与普通阅读页的菜单读数一致。
    return `${this.chapterTitle} · 第 ${this.pageIndex + 1}/${this.pageCount} 页`;
  }

  private sheetOptions(onDisappear: () => void): SheetOptions {
    return this.wideSheet(ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      onDisappear: onDisappear
    }, this.darkMode, ThemeRuntime.accentColor(this.darkMode)));
  }

  /** 浮层面板配色与普通阅读页相同的取法（这一页的面板跟随应用日夜模式）。 */
  private solidPanelColor(): string {
    return this.darkMode ? '#191B1F' : '#FFFFFF';
  }

  private tocSelectedColor(): string {
    const color = ThemeRuntime.accentColor(this.darkMode);
    if (/^#[0-9A-Fa-f]{6}$/.test(color)) return `#${this.darkMode ? '40' : '29'}${color.substring(1)}`;
    return ThemeRuntime.accentSurfaceColor(this.darkMode);
  }

  /** 目录 / 书签面板：与普通阅读页同一个 ReaderTocPanel，搜索、倒序、跳章、书签多选都一样。 */
  @Builder
  tocPanel() {
    ReaderTocPanel({
      chapters: $tocChapters,
      bookmarks: $bookmarks,
      reverseOrder: $tocReverseOrder,
      currentChapterIndex: this.chapterIndex,
      dark: this.darkMode,
      textColor: ThemeRuntime.primaryTextColor(this.darkMode),
      subTextColor: ThemeRuntime.subTextColor(this.darkMode),
      accentColor: ThemeRuntime.accentColor(this.darkMode),
      swipeButtonColor: ThemeRuntime.buttonColor(this.darkMode),
      panelColor: this.solidPanelColor(),
      solidPanelColor: this.solidPanelColor(),
      panelBorderColor: this.darkMode ? '#26FFFFFF' : '#14000000',
      panelShadowColor: this.darkMode ? '#66000000' : '#1F000000',
      selectedColor: this.tocSelectedColor(),
      panelWidth: EpubOriginalControls.panelWidthFor(this.viewWidth),
      panelHeight: EpubOriginalControls.tocPanelHeight(this.viewHeight, this.navBarHeight > 0 ? this.navBarHeight : 8),
      book: this.book,
      controller: this.tocController,
      chapterTitle: (index: number): string => this.chapterTitleAt(index),
      onClose: (): void => { this.activePanel = ''; },
      onOpenBookDetail: (): void => { this.openBookDetail(); },
      onJumpToChapter: (index: number): void => {
        this.activePanel = '';
        this.menuVisible = false;
        this.goChapter(index);
      },
      onJumpToBookmark: (bookmark: Bookmark): void => { this.openBookmark(bookmark); },
      // 本地书的目录来自书里的导航文件，没有可刷新的远端。
      onLoadBookmarks: (): void => { this.loadBookmarks(); },
      onShowBookmarkActions: (bookmark: Bookmark, globalX: number, globalY: number): void =>
        this.openBookmarkActions(bookmark, globalX, globalY),
      annotationsProvider: (): BookAnnotation[] => this.annotations,
      annotationMissing: (annotation: BookAnnotation): boolean => this.isAnnotationMissing(annotation),
      onJumpToAnnotation: (annotation: BookAnnotation): void => {
        this.openAnnotationFromList(annotation);
      },
      onDeleteAnnotation: (annotation: BookAnnotation): Promise<boolean> => this.deleteAnnotation(annotation)
    })
  }

  @Builder
  notePopupContent() {
    ReaderNoteContent({ label: this.noteLabel, blocks: this.noteBlocks, dark: this.darkMode, sheet: false,
      popupWidth: Math.min(320, Math.max(200, this.viewWidth - 48)) })
  }

  @Builder
  noteSheetContent() {
    ReaderNoteContent({ label: this.noteLabel, blocks: this.noteBlocks, dark: this.darkMode, sheet: true,
      topGap: WideWindowSheet.topGap(this.viewWidth, this.viewHeight) })
  }

  @Builder
  webSlot(slotId: number) {
    Web({ src: 'about:blank', controller: this.slots[slotId].controller, incognitoMode: true })
      .width('100%')
      .height('100%')
      .translate({ x: slotId === 0 ? this.slotX0 : this.slotX1, y: slotId === 0 ? this.slotY0 : this.slotY1 })
      .opacity(slotId === 0 ? this.slotOpacity0 : this.slotOpacity1)
      .zIndex(slotId === this.frontSlot ? 1 : 0)
      .hitTestBehavior(slotId === this.frontSlot ? HitTestMode.Default : HitTestMode.None)
      .backgroundColor(this.darkMode ? '#141414' : '#FFFFFF')
      // 浅色时书的颜色由它自己的样式决定；应用夜间模式时由注入的反色样式转成深色。
      .darkMode(WebDarkMode.Off)
      .forceDarkAccess(false)
      .javaScriptAccess(true)
      .fileAccess(false)
      .domStorageAccess(false)
      .databaseAccess(false)
      .geolocationAccess(false)
      .multiWindowAccess(false)
      .allowWindowOpenMethod(false)
      .imageAccess(true)
      .textZoomRatio(this.zoom)
      .overScrollMode(OverScrollMode.NEVER)
      .horizontalScrollBarAccess(false)
      .verticalScrollBarAccess(!this.paged)
      .editMenuOptions(this.annotationMenuOptions(slotId))
      .javaScriptProxy({
        object: this.slots[slotId].bridge,
        name: EpubOriginalScript.HOST_NAME,
        methodList: EpubOriginalScript.HOST_METHODS,
        controller: this.slots[slotId].controller
      })
      .onKeyPreIme((event: KeyEvent): boolean => this.handleKeyboardEvent(event, true))
      .onPermissionRequest((event: OnPermissionRequestEvent): void => event.request.deny())
      .onAlert((event: OnAlertEvent): boolean => { event.result.handleCancel(); return true; })
      .onConfirm((event: OnConfirmEvent): boolean => { event.result.handleCancel(); return true; })
      .onPrompt((event: OnPromptEvent): boolean => { event.result.handleCancel(); return true; })
      .onLoadIntercept((event?: OnLoadInterceptEvent): boolean => {
        const url = event?.data?.getRequestUrl() || '';
        // 只允许载入拼好的章节文档；书里的链接由脚本拦下交给页面处理。
        return !(url.startsWith('about:') || EpubOriginalDocument.isChapterUrl(url));
      })
      .onInterceptRequest((event?: OnInterceptRequestEvent): WebResourceResponse | null =>
        this.intercept(event?.request?.getRequestUrl() || ''))
      .onControllerAttached((): void => {
        const slot = this.slots[slotId];
        slot.attached = true;
        this.flushPendingUrl(slot);
      })
      .onPageEnd((event: OnPageEndEvent): void => {
        const slot = this.slots[slotId];
        if (slot.blankReady || !event.url.startsWith('about:')) return;
        slot.blankReady = true;
        this.flushPendingUrl(slot);
      })
      .onErrorReceive((event: OnErrorReceiveEvent): void => {
        if (event.request.isMainFrame() && EpubOriginalDocument.isChapterUrl(event.request.getRequestUrl())) {
          this.onSlotFailed(slotId);
        }
      })
  }

  build() {
    Stack() {
      if (this.shelfMotionBackdrop) {
        Image(this.shelfMotionBackdrop)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .syncLoad(true)
          .draggable(false)
      }
    Stack({ alignContent: Alignment.TopStart }) {
      // 透明底封面缩回时替整层垫的页底，在正文层淡掉之后再淡出。
      if (this.shelfCloseSeeThrough) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.darkMode ? '#141414' : '#FFFFFF')
          .opacity(this.shelfCloseBackOpacity)
          .hitTestBehavior(HitTestMode.None)
      }
      // 正文层：网页加页眉页脚，截图翻页截的就是这一层。
      Stack({ alignContent: Alignment.TopStart }) {
        // 两个网页组件放在自己的一层里、顺序固定（换前后时不重建组件），用 zIndex 让前面的盖住后面的；
        // zIndex 只在这一层里比较，菜单、转圈、封面动画都在这一层之上。只有前面的接收触摸。
        // 滚动模式下网页夹在页眉页脚之间，正文不会滚到它们底下。
        Stack() {
          this.webSlot(0)
          this.webSlot(1)
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.webInsetTop(), bottom: this.webInsetBottom() })

        if (this.ready && this.headerShown() && !this.fullscreenFront) {
          this.headerBar()
        }
        if (this.ready && this.footerShown() && !this.fullscreenFront) {
          this.footerBar()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.darkMode ? '#141414' : '#FFFFFF')
      .opacity(this.shelfCloseTextOpacity)
      .id(PAGE_SURFACE_ID)
      // 触摸照常交给网页（点按、链接、长按选字），这里只把横向拖动转给翻页层跟手。
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Down && this.ready) this.navigatedSinceOpen = true;
        if (this.paged && this.ready && !this.menuVisible) this.turnController.touch(event);
        this.handleAirSwipe(event);
      })

      ReaderSnapshotPageTurn({
        host: this.turnHost,
        controller: this.turnController,
        animationType: this.pageTurnAnimation,
        viewWidth: this.viewWidth,
        viewHeight: this.viewHeight,
        darkMode: this.darkMode,
        paperColor: this.darkMode ? '#141414' : '#FFFFFF',
        spread: this.spreadActive()
      })
      // 调用处不能加 width/height 之类的属性：自定义组件带属性会多包一层默认可点的节点，整屏挡住网页的点按和滑动。

      if (this.spinnerVisible && this.ready && !this.failed) {
        LoadingProgress().width(32).height(32).color(ThemeRuntime.accentColor(this.darkMode))
          .position({ x: this.viewWidth / 2 - 16, y: this.viewHeight / 2 - 16 })
          .hitTestBehavior(HitTestMode.None)
      }

      if (!this.ready) {
        Column({ space: 16 }) {
          if (!this.failed) { LoadingProgress().width(36).height(36).color(ThemeRuntime.accentColor(this.darkMode)) }
          Text(this.statusText).fontSize(AppFontSize.BODY).fontColor(ThemeRuntime.primaryTextColor(this.darkMode))
            .textAlign(TextAlign.Center)
          if (this.failed) {
            Button('返回书架').backgroundColor(ThemeRuntime.accentColor(this.darkMode))
              .fontColor(ThemeRuntime.onFillColor(ThemeRuntime.accentColor(this.darkMode))).onClick((): void => { this.close(); })
            if (this.book || this.bookUrl) {
              Button('改用应用排版打开').backgroundColor(ThemeRuntime.accentSurfaceColor(this.darkMode))
                .fontColor(ThemeRuntime.accentColor(this.darkMode)).onClick((): void => { this.switchToAppLayout(); })
            }
          }
        }.padding(24).width('100%').height('100%').justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeRuntime.pageColor(this.darkMode))
      }

      EpubOriginalControls({ darkMode: this.darkMode, bookTitle: this.title, progressLabel: this.progressText(),
        menuVisible: this.menuVisible && this.ready, activePanel: this.activePanel, ready: this.ready,
        busy: this.jumpBusy || this.loading,
        chapterIndex: this.chapterIndex, chapterCount: this.chapterCount,
        pageIndex: this.pageIndex, pageCount: this.pageCount,
        bookSpan: this.bookSpan(this.chapterIndex),
        chapterOfPercent: (percent: number): number => this.percentTarget(percent).chapterIndex,
        paged: this.paged, zoom: this.zoom,
        brightnessValue: this.brightnessValue, lastManualBrightness: this.lastManualBrightness,
        brightnessReady: this.brightnessReady,
        tocContent: (): void => { this.tocPanel(); },
        titleOf: (index: number): string => this.chapterTitleAt(index),
        onClose: (): void => { this.close(); },
        onPanelChange: (panel: string): void => { this.setPanel(panel); },
        quickJumpUndoChapter: this.quickJumpUndoChapter,
        onQuickJump: (mode: string, value: number): void => { this.quickJump(mode, value); },
        onQuickJumpUndo: (): void => { this.undoQuickJump(); },
        onStep: (direction: number): void => { this.quickJumpStep(direction); },
        onPagedChange: (paged: boolean): void => { this.setPaged(paged); },
        onZoomChange: (zoom: number): void => { this.setZoom(zoom); },
        onDayNight: (x: number, y: number): void => { this.toggleDayNight(x, y); },
        onAutoMode: (x: number, y: number): void => { this.applyThemeMode('system', x, y); },
        onBrightnessChange: (value: number, persist: boolean): void => { this.setBrightness(value, persist); },
        onLayoutElements: (): void => { this.openLayoutElements(); },
        onAddBookmark: (): void => { this.addBookmark(); },
        volumeTurnPage: this.volumeTurnOn(), smartKeyTurnPage: this.smartKeyTurnOn(),
        smartKeySupported: this.smartKeySupported,
        onVolumeTurnChange: (enabled: boolean): void => { this.setVolumeTurnPage(enabled); },
        onSmartKeyTurnChange: (enabled: boolean): void => { this.setSmartKeyTurnPage(enabled); },
        portraitPageTurnAnimation: this.portraitPageTurnAnimation,
        landscapePageTurnAnimation: this.landscapePageTurnAnimation,
        pageTurnAnimationSplit: this.pageTurnAnimationSplit,
        pageTurnAnimationLandscapeNow: this.pageTurnAnimationUsesLandscape(),
        onPageTurnAnimationSplitChange: (enabled: boolean): void => { this.setPageTurnAnimationSplit(enabled); },
        headerBaseInset: ReaderInfoBarConfig.headerBaseInset(this.readerExtendToStatusBar, this.statusBarHeight),
        onPageTurnAnimationChange: (type: number, landscape: boolean): void => {
          this.setPageTurnAnimation(type, landscape);
        },
        margins: [this.readerMarginLeft, this.readerMarginRight, this.readerMarginTop, this.readerMarginBottom],
        onMarginsChange: (left: number, right: number, top: number, bottom: number): void => {
          this.saveMargins(left, right, top, bottom);
        },
        tapZoneSummary: this.tapZoneSummary(),
        onTapZones: (): void => { this.openTapZones(); },
        fontLabels: this.fontChoiceLabels(),
        fontSelected: this.fontChoiceIndex(),
        fontBodyOnly: this.fontScope !== EpubOriginalFont.SCOPE_ALL,
        onFontSelect: (index: number): void => { this.setFontChoice(index); },
        onFontBodyOnlyChange: (bodyOnly: boolean): void => { this.setFontBodyOnly(bodyOnly); },
        nightImageMode: ReaderNightImage.normalize(this.nightImageMode),
        onNightImageModeChange: (mode: string): void => { this.setNightImageMode(mode); },
        onReaderChromeChange: (headerEnabled: boolean, footerEnabled: boolean, infoBarConfig: string): void => {
          this.saveReaderChrome(headerEnabled, footerEnabled, infoBarConfig);
        },
        onAppLayout: (): void => { this.switchToAppLayout(); },
        ttsActive: this.ttsActive,
        ttsPaused: this.ttsPaused,
        ttsSubtitle: `${this.chapterIndex + 1}/${Math.max(1, this.chapterCount)}章`,
        onTtsOpen: (): void => { this.openTtsPanel(); },
        onTtsToggle: (): void => { this.readAloud?.toggle(); },
        onTtsStop: (): void => { this.readAloud?.stop(); },
        musicState: this.musicState,
        musicTitle: this.musicTitle,
        musicTime: this.musicTime,
        holdingHandSide: this.holdingHandSide,
        onMusicToggle: (): void => { this.toggleMusic(); },
        onMusicStop: (): void => { EpubAudioPlayer.stop(); } })

      Column()
        .width(1)
        .height(1)
        .position({ x: this.bookmarkActionX, y: this.bookmarkActionY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showBookmarkActions, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel,
          (): void => {
            this.bookmarkActionMenu()
          }, Placement.BottomLeft, this.darkMode, ThemeRuntime.accentColor(this.darkMode), () => {
            if (this.showBookmarkActions) this.closeBookmarkActions();
          }))

      Column()
        .width(1)
        .height(1)
        .position({ x: this.noteX, y: this.noteY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showNotePopup, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel,
          (): void => {
            this.notePopupContent()
          }, this.notePlacement, this.darkMode, ThemeRuntime.accentColor(this.darkMode), () => {
            this.showNotePopup = false;
          }))

      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showNoteSheet, this.noteSheetContent(),
          this.sheetOptions((): void => { this.showNoteSheet = false; }))

      if (this.shouldShowTtsHoldCapsule()) {
        this.ttsHoldCapsule()
      } else if (this.shouldShowLinkReturnCapsule()) {
        this.linkReturnCapsule()
      } else if (this.shouldShowBookOrbitCapsule()) {
        this.bookOrbitCapsule()
      }

      if (this.imageViewer) {
        this.imageViewerLayer(this.imageViewer)
      }

      if (this.showTtsPanel) {
        this.ttsPlayerPanel()
      }

      if (this.annotationMode) {
        this.annotationLayer()
      }

      // 朗读目录：系统半模态，挂在 1×1 节点上（与普通阅读页相同）。
      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.showTtsCatalog && this.showTtsPanel, this.ttsCatalogContent(), this.ttsCatalogSheetOptions())

      if (this.shelfOpeningPageSnapshot) {
        Image(this.shelfOpeningPageSnapshot)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .syncLoad(true)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.shelfOpeningCover) {
        ReaderShelfCoverOpening({ angle: this.shelfCoverAngle, shade: this.shelfCoverShade,
          scaleX: this.shelfCoverScaleX, fillImage: this.shelfCoverFillImage,
          cropAspect: this.shelfCoverCropAspect, showFrame: this.shelfCoverFrameVisible,
          cover: this.shelfOpeningCover })
          .width('100%')
          .height('100%')
          .visibility(this.shelfCoverVisible ? Visibility.Visible : Visibility.Hidden)
          .hitTestBehavior(HitTestMode.None)
      }
      ReaderKeyboardFocusAnchor({ anchorId: EPUB_KEYBOARD_FOCUS_ID })
      // 护眼滤层在最上面，正文、菜单、面板一起变暖。
      ReaderEyeCareFilter({ dark: this.darkMode,
        suppressed: this.shelfOpeningPageSnapshot !== null && this.shelfOpeningPageSnapshotTinted })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.shelfCloseSeeThrough ? Color.Transparent : (this.darkMode ? '#141414' : '#FFFFFF'))
    .id('epub_original_root')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .scale({ x: this.shelfOpenScaleX, y: this.shelfOpenScaleY, centerX: 0, centerY: 0 })
    .translate({ x: this.shelfOpenTranslateX, y: this.shelfOpenTranslateY })
    .rotate({ angle: this.shelfOpenLean, centerX: 0, centerY: 0 })
    .opacity(this.shelfMotionBackdrop ? this.shelfOpenOpacity : 1)
    .renderGroup(this.shelfTurnedBlend)
    .sharedTransition(this.shelfSharedCoverId, {
      duration: SHELF_COVER_OPEN_DURATION, curve: Curve.EaseInOut, type: SharedTransitionEffectType.Exchange
    })
    .onAppear((): void => { this.startShelfOpening(); })
    // 网页没有焦点时（刚打开、收起菜单之后）由整页接住按键。网页有焦点时两处都会收到同一次按下，
    // 网页在前，ReaderKeyboard.press 只认第一次，不会翻两页。
    .onKeyPreIme((event: KeyEvent): boolean => this.handleKeyboardEvent(event, false))
    .onSizeChange((_before: SizeOptions, after: SizeOptions): void => {
      // 关书缩回期间不更新：缩放不改布局尺寸，但别让收尾的尺寸回调触发重排。
      if (this.closing) return;
      this.viewWidth = Number(after.width) || this.viewWidth;
      this.viewHeight = Number(after.height) || this.viewHeight;
      this.syncPageTurnAnimationForViewport();
    })
      if (this.themeRevealSnapshot) {
        // 按切换序号重建：连续点按时换上新截图，旧动画的结束回调按序号作废。
        ForEach([this.themeRevealSerial], (_serial: number) => {
          ReaderThemeReveal({
            snapshot: this.themeRevealSnapshot,
            centerX: this.themeRevealCenterX,
            centerY: this.themeRevealCenterY,
            diameter: this.themeRevealDiameter,
            progress: this.themeRevealProgress
          })
            .transition(TransitionEffect.IDENTITY)
        }, (serial: number) => `${serial}`)
      }
    }
    .id('epub_original_page_root')
    .width('100%')
    .height('100%')
    .backgroundColor(this.shelfMotionBackdrop ? ThemeRuntime.pageColor(this.darkMode) : Color.Transparent)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
