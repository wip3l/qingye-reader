import { ShelfCoverDecode } from '../../utils/ShelfCoverDecode';
import { WebParseSettingsStore } from '../../utils/WebParseSettingsStore';
import { MultiSelectActionBar, MultiSelectBarAction } from '../common/MultiSelectActionBar';
import { SharedElementMotion } from '../../utils/SharedElementMotion';
import { ShelfCoverLocator, ShelfCoverLook } from '../../utils/ShelfCoverLocator';
import { ShelfBookPerspective, ShelfBookShape, ShelfPulledFlatShape, ShelfPulledShape } from '../../utils/ShelfBookPerspective';
import { applyReaderTurnFrameRate } from '../../utils/ReaderTurnFrameRate';
import {
  ShelfBookcaseLayout, ShelfCaseDrag, ShelfCaseItem, ShelfCaseOptions, ShelfCasePlanner, ShelfCasePlanResult, ShelfCaseRow,
  ShelfCaseRowDataSource, ShelfCaseSpot
} from '../../utils/ShelfBookcaseLayout';
import { ShelfCaseArrangeStore } from '../../utils/ShelfCaseArrangeStore';
import { ShelfRefreshCheckStore } from '../../utils/ShelfRefreshCheckStore';
import { ShelfHintBubble, ShelfOrnamentDrag, ShelfOrnaments } from '../../utils/ShelfOrnaments';
import { ShelfOrnamentView } from './ShelfOrnamentView';
import { ShelfRecordDisc } from './ShelfRecordDisc';
import { AmbientSound } from '../../utils/AmbientSound';
import { AmbientSoundStyles } from '../../utils/AmbientSoundStyles';
import { ShelfBook3dStage } from '../../utils/ShelfBook3dStage';
import { ShelfCaseMultiPushPlan, ShelfCasePush, ShelfCasePushPlanner, ShelfCaseSpan, ShelfCaseSway } from '../../utils/ShelfCasePush';
import { PdfPagePosition } from '../../core/book/pdf/PdfModels';
import {
  SHELF_COVER_OPEN_DURATION, SHELF_COVER_OPEN_START_CAP, SHELF_BOOK_MOTION_UNTIL_KEY, SHELF_BOOK_MOTION_SETTLE,
  SHELF_OPENING_BACKDROP_KEY, SHELF_OPENING_COVER_KEY, SHELF_OPENING_PAGE_SNAPSHOT_KEY, ShelfOpeningCover
} from '../reader/ReaderShelfCoverOpening';
import { ReaderOpenSnapshot, ReaderOpenSnapshotStore } from '../../core/reader/ReaderOpenSnapshotStore';
import { ReaderEyeCare } from '../../utils/ReaderEyeCare';
import { SharedElementBounds } from '../../utils/SharedElementBounds';
import { DeleteParticles, DeleteParticleLayer, DeleteParticleBurst } from '../common/DeleteParticles';
import { BookshelfCoverBadges } from '../BookshelfCoverBadges';
import { BookshelfCoverBadgeSettings } from '../../utils/BookshelfCoverBadgeSettings';
import {
  AnimatorResult, componentUtils, curves, FrameCallback, LengthMetrics, PathShape, RectShape, router, window
} from '@kit.ArkUI';
import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { BackgroundPermit } from '../../utils/BackgroundPermit';
import { notificationManager } from '@kit.NotificationKit';
import deviceInfo from '@ohos.deviceInfo';
import image from '@ohos.multimedia.image';
import fs from '@ohos.file.fs';
import { fileUri } from '../../platform/FileUri';
import picker from '@ohos.file.picker';
import { Book, BookChapter, BookGroup, SearchBook, BookTypeSupport, sleepMs } from '@legado/sourceengine';
import { ReaderSmoothMotion } from '../../core/reader/ReaderSmoothMotion';
import { AppDatabase } from '../../model/data/AppDatabase';
import { SearchCoordinator, SearchProgress } from '../../core/book/SearchCoordinator';
import { CUSTOM_INTRO_SOURCE_KEY, NetworkIntroCandidate, NetworkIntroSearch } from '../../core/book/NetworkIntroSearch';
import { ReadBookEngine } from '../../core/book/ReadBookEngine';
import { BatchSourceSwitch, BatchSwitchItem } from '../../core/book/BatchSourceSwitch';
import { AudioOfflineStore } from '../../core/book/AudioOfflineStore';
import { ReaderCacheBudgetPolicy } from '../../core/book/ReaderCacheBudgetPolicy';
import { AudioOfflineDownloadPrompt } from '../../utils/AudioOfflineDownloadPrompt';
import { ImmersiveBackButton } from '../../components/ImmersiveBackButton';
import { ImmersiveMaterialSurface } from '../../components/ImmersiveMaterialSurface';
import { ImmersiveHeaderAction } from '../../components/ImmersiveHeaderAction';
import { ImmersiveMaterialRuntime } from '../../utils/ImmersiveMaterialRuntime';
import { CollapsingHeader } from '../../utils/CollapsingHeader';
import { HeaderBackdrop } from '../common/HeaderBackdrop';
import { HomeThemeBackdrop } from './HomeThemeBackdrop';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { SourceShelfEvents } from '../../utils/SourceShelfEvents';
import { BookDisplayHelper } from '../../utils/BookDisplayHelper';
import { ReaderReplaceRuleStore } from '../../utils/ReaderReplaceRuleStore';
import { BookTileLayout } from '../../utils/BookTileLayout';
import { WindowWidthTracker } from '../../utils/WindowWidthTracker';
import { AnimatedImagePolicy } from '../../utils/AnimatedImagePolicy';
import { ShelfCoverThumbs } from '../../utils/ShelfCoverThumbs';
import { SharedImageBitmaps } from '../../utils/SharedImageBitmaps';
import { BookCoverCache } from '../../utils/BookCoverCache';
import { CoverAlbum, CoverGallerySettings } from '../../utils/CoverGallerySettings';
import { BookshelfDisplaySettingsStore } from '../../utils/BookshelfDisplaySettingsStore';
import { BookshelfStateStore } from '../../utils/BookshelfStateStore';
import { SearchExplorePendingBook } from '../../utils/SearchExplorePendingBook';
import { BookshelfSortHelper } from '../../utils/BookshelfSortHelper';
import { ShelfCoverSlots } from '../../utils/ShelfCoverSlots';
import { ShelfPreload, ShelfSnapshot } from '../../utils/ShelfPreload';
import { ShelfUpdateBadge } from '../../utils/ShelfUpdateBadge';
import { RecentReadCarousel } from './RecentReadCarousel';
import { ShelfReadingNoteCard } from './ShelfReadingNoteCard';
import { ShelfGreetingEditor } from './ShelfGreetingEditor';
import { ShelfSectionTitleEditor } from './ShelfSectionTitleEditor';
import { ShelfGreetingSlot, ShelfGreetingTemplate, ShelfGreetingValues } from '../../utils/ShelfGreetingTemplate';
import { CategorySwipePager } from './CategorySwipePager';
import { ShelfCategoryMaterial } from './ShelfCategoryMaterial';
import { SearchExploreSettingsStore } from '../../utils/SearchExploreSettingsStore';
import { AppThemeSettingsStore } from '../../utils/AppThemeSettingsStore';
import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { ThemeImageSlots } from '../../theme/ThemePackRegistry';
import { ThemeImageCrop } from '../../theme/share/ThemePackageFormat';
import { ThemeCroppedImage } from '../theme/ThemeCroppedImage';
import { ThemeBookCoverSettings } from '../../utils/ThemeBookCoverSettings';
import { CoverDimSettings } from '../../utils/CoverDimSettings';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { ThemeProgressBar } from '../../theme/ThemeProgressBar';
import { HexColor } from '../../utils/HexColor';
import { ShelfBackdropLook, ShelfBackdropStore } from '../../utils/ShelfBackdropStore';
import { ShelfParchment, ShelfParchmentLook } from '../../utils/ShelfParchment';
import { ShelfFolderLook, ShelfFolderLooks } from '../../utils/ShelfFolderLook';
import { ShelfParchmentTones } from '../../utils/ShelfParchmentTones';
import { shelfParchmentCover, shelfSpineSurface, shelfSpineTitle } from './ShelfCaseSpineArt';
import { BookContentProgress } from '../../core/book/BookContentProgress';
import { LocalBookFile, LocalBookScanResult, LocalBookService } from '../../core/book/LocalBookService';
import { BookChangeSourceDialog } from '../../components/BookChangeSourceDialog';
import { SystemDialogSession } from '../../utils/SystemDialogSession';
import { ReaderOpenTrace } from '../../utils/ReaderOpenTrace';
import { FullTextCacheCancelCoordinator, FullTextCacheCancelSignal } from '../../utils/FullTextCacheCancelCoordinator';
import { ShelfCategoryPage, ShelfTileSortEntry, ShelfBookDataSource, ShelfTileEntryDataSource,
  GalleryCoverDataSource } from '../../core/book/ShelfDataSources';
import { PrivateShelfStore } from '../../utils/PrivateShelfStore';
import { BiometricAuth, BiometricAuthOutcome } from '../../utils/BiometricAuth';
import { RecentReadCardUpdater } from '../../utils/RecentReadCardUpdater';
import { AppFontSize } from '../../theme/AppFontSize';
import { ReaderChapterRange } from '../../core/reader/ReaderChapterRange';
import { CacheCoverage, CacheProgressView, CacheTaskProgress } from '../../core/reader/CacheCoverage';
import { CacheCoverageCard } from '../common/CacheCoverageCard';
import { AppSpacing } from '../../theme/AppSpacing';
import { CloudAutoSync } from '../../account/CloudAutoSync';
import { WlanTransferSheet } from './WlanTransferSheet';
import { wlanTransferServer } from '../../core/lan/WlanTransferServer';
import { CloudDownloadQueue } from '../../account/CloudDownloadQueue';
import { PopupMenuAction } from '../common/PopupMenuAction';
import { ReaderHaptics } from '../../utils/ReaderHaptics';
import { BookMarkService } from '../../core/mark/BookMarkService';
import { BookMark, BookMarkStatus } from '../../model/book/BookMark';
import { BookMarkSheet } from '../book/BookMarkSheet';
import { ReadingTicketLoader } from '../../core/ticket/ReadingTicketLoader';
import { TicketAlbumStore } from '../../utils/TicketAlbumStore';
import { BookIdentity } from '../../utils/BookIdentity';
import { copyFile, selectDocuments } from '../../platform/Files';
import { compareText } from '../../platform/TextCompare';
import { PlatformInfo } from '../../platform/PlatformInfo';
import { DialogStyle } from '../../theme/DialogStyle';
import { ThemedDialog } from '../../utils/ThemedDialog';

const SHELF_FULL_TEXT_CACHE_NOTIFICATION_INTERVAL_MS: number = 5000;
/** 有声书同时下载的章数。 */
const SHELF_AUDIO_DOWNLOAD_CONCURRENCY: number = 2;
/**
 * 书架检查更新同时刷新的书数，每路各用一个后台引擎。耗时主要在等网络，并发能把总时长压到接近最慢的几本。
 * 同一书源最多同时刷 SHELF_REFRESH_PER_SOURCE 本，没填 concurrentRate 的书源也不至于被一下子打满。
 */
const SHELF_REFRESH_CONCURRENCY: number = 6;
const SHELF_REFRESH_PER_SOURCE: number = 2;
/** 启动后的静默检查跳过这么久之内检查过的书；手动下拉仍全部检查。 */
const SHELF_SILENT_REFRESH_RECHECK_MS: number = 6 * 60 * 60 * 1000;
/** 回到前台时离上次书架检查超过这么久，再静默检查一次（冷启动那次之外）。 */
const SHELF_FOREGROUND_REFRESH_MS: number = 2 * 60 * 60 * 1000;
/** 首帧书架出来后至少等这么久才开始静默检查。 */
const SHELF_SILENT_REFRESH_START_DELAY_MS: number = 3000;
/** 手指离开、滚动停下满这么久才算书架静止；静默检查只在静止时派新书。 */
const SHELF_SILENT_REFRESH_IDLE_MS: number = 1500;
/**
 * 单本检查更新的时长上限。网络请求有自己的超时，但网页解析、书源脚本卡住时不会结束，那一路会一直占着、进度停住；
 * 超时就算这本失败，这一路丢掉旧引擎（它可能还卡在这本书上）换个新的接着查。
 */
const SHELF_REFRESH_BOOK_TIMEOUT_MS: number = 60000;
/** 单本查了这么久，封面圆钮显示秒数、清单里给出“跳过”。 */
const SHELF_REFRESH_STUCK_MS: number = 15000;
/** 最近一次检查更新失败的原因，封面显示红色“!”；下次检查成功或点开这本书时清除。 */
const SHELF_REFRESH_ERROR_VARIABLE: string = 'shelfRefreshError';
const SHELF_REFRESH_STUCK_COLOR: string = '#E6E08A00';
const SHELF_REFRESH_ERROR_COLOR: string = '#E5484D';
/** 胶囊清单的三段：正在检查、有更新、失败。 */
const SHELF_REFRESH_SECTION_ACTIVE: number = 0;
const SHELF_REFRESH_SECTION_UPDATED: number = 1;
const SHELF_REFRESH_SECTION_FAILED: number = 2;
/** 批量自动换源时清单里的三段：正在找、已换、未找到。 */
const SHELF_SWITCH_SECTION_ACTIVE: number = 3;
const SHELF_SWITCH_SECTION_DONE: number = 4;
const SHELF_SWITCH_SECTION_MISSING: number = 5;
const SHELF_COVER_INITIAL_PREFETCH_COUNT: number = 16;
const SHELF_COVER_UPDATE_BATCH_MS: number = 48;
const LATEST_READ_TILE_CACHE_SIZE: number = 6;
const SHELF_SEARCH_INPUT_KEY: string = 'bookshelf_search_input';
/**
 * 分组开合：和隐私书架进出一样整页缩放、交叉淡入淡出。分组页是盖在书架上的独立一层，书架不拆；打开时书架放大到
 * ZOOM_LARGE 淡出，分组页从 ZOOM_SMALL 浮起；返回反过来。曲线与隐私书架相同。
 */
const SHELF_GROUP_ZOOM_IN_DURATION: number = 420;
const SHELF_GROUP_ZOOM_OUT_DURATION: number = 340;
const SHELF_GROUP_ZOOM_LARGE: number = 1.06;
const SHELF_GROUP_ZOOM_SMALL: number = 0.94;
/** 要浮起的那一层等待期间的透明度：不是 0，渲染服务在等待时就把它画好，开动第一帧不卡（0 时整层被跳过，第一帧要画 40ms）。 */
const SHELF_GROUP_PAGE_PREPARE_OPACITY: number = 0.01;
/**
 * 打开分组时等分组页这一屏封面解码完再浮起，最多等这么久（主题的大封面图后台解码要一两百毫秒）；
 * 分组页开头几十毫秒几乎透明，晚一点解码完的封面看不出来。
 */
const SHELF_GROUP_COVER_WAIT: number = 150;
/** 动画回调丢失（切到后台等）时的兜底收尾。 */
const SHELF_GROUP_MOTION_WATCHDOG: number = 2400;
/** 请系统按高刷跑，不然会先掉到 60Hz。 */
const SHELF_GROUP_FRAME_RATE: ExpectedFrameRateRange = { min: 60, max: 120, expected: 120 };
/** 隐私书架进出的时长；进入前先等一帧让隐私书架层建好。 */
const PRIVATE_SHELF_ENTER_DURATION: number = 420;
const PRIVATE_SHELF_EXIT_DURATION: number = 340;
const PRIVATE_SHELF_PREMOUNT_DELAY: number = 16;

/** 书柜里给一本书备 3D 场景的一次准备（见 BookshelfPage.prepareShelfCase3d）。 */
class ShelfCasePrep {
  key: string = '';
  at: number = 0;
  /** 备好的时刻；没备好为 0。 */
  readyAt: number = 0;
  done: Promise<boolean> = Promise.resolve(false);
}

/** 关书挪位时单独飞的平面封面：按 width/height 排版，只用缩放平移从 from 走到 to，由 tileGroupFlyProgress 驱动。 */
/** 某份书架数组挑出的最近阅读书（平铺置顶卡），见 getLatestReadTileBooks。 */
class LatestReadTileCacheEntry {
  books: Book[];
  count: number;
  held: number;
  result: Book[];

  constructor(books: Book[], count: number, held: number, result: Book[]) {
    this.books = books;
    this.count = count;
    this.held = held;
    this.result = result;
  }
}

class TileGroupFlyer {
  key: string = '';
  cover: ResourceStr = '';
  /** 主题封面在书架上是拉伸铺满的，飞行时一样。 */
  fill: boolean = false;
  color: ResourceColor = '';
  /** 主题边框，书架上的封面套着，飞行时也套，落地不再冒出一圈框。 */
  frame: ResourceStr = '';
  initial: string = '';
  width: number = 0;
  height: number = 0;
  fromX: number = 0;
  fromY: number = 0;
  fromScaleX: number = 1;
  fromScaleY: number = 1;
  toX: number = 0;
  toY: number = 0;
  toScaleX: number = 1;
  toScaleY: number = 1;
  /**
   * 陪伴布局飞整本立体书（书口、底板、书脊高光、角标都跟着走）：两头各有书架上那本书的排版参数，
   * 按起点和终点的样子各画一本，同一条路径上前后叠着交替淡入淡出。为空时飞上面那张平面封面。
   */
  book: Book | undefined = undefined;
  hardFrom: TileGroupBookPose | undefined = undefined;
  hardTo: TileGroupBookPose | undefined = undefined;
  /**
   * 书柜布局飞一条和架上一样的书脊（封面、明暗、书名签）：起点、终点是书脊在页面里的位置和大小。
   * 两头一立一躺时同样按起点、终点的样子各画一条，交替淡入淡出。
   */
  spineFrom: SharedElementBounds | undefined = undefined;
  spineTo: SharedElementBounds | undefined = undefined;
  /** 书柜里两头都是抽出（展开）的样子：飞的是抽出的整本书，spineFrom、spineTo 是它书脊那一块的位置。 */
  pulled: boolean = false;
}

/** 书架上一本立体书的排版：舞台左上角（相对书架根节点，vp）、封面宽高、侧转角度与厚度、以书底中点为轴的斜靠角度。 */
class TileGroupBookPose {
  stageX: number = 0;
  stageY: number = 0;
  coverWidth: number = 0;
  coverHeight: number = 0;
  angle: number = 24;
  depth: number = 0.2;
  lean: number = 0;
}

/** 下一帧开始渲染时回调。 */
class ShelfGroupNextFrame extends FrameCallback {
  private next: () => void;

  constructor(next: () => void) {
    super();
    this.next = next;
  }

  onFrame(_frameTimeInNano: number): void {
    this.next();
  }
}
/** 下拉偏移回退超过这个距离（vp）才算往回推，避免手指抖动时提示闪烁。 */
const SHELF_REFRESH_PULL_DIRECTION_SLOP: number = 2;
/** 与 Refresh.refreshOffset 一致：下拉超过这个距离松手才刷新。 */
const SHELF_REFRESH_TRIGGER_OFFSET: number = 64;
/** 翻书指示（书本 30 + 间距 4 + 一行说明）的高度，用于在露出的空隙里居中。 */
const SHELF_REFRESH_INDICATOR_HEIGHT: number = 50;
const SHELF_REFRESH_CAPSULE_HEIGHT: number = 32;
/** 输入停顿这么久才按新关键词重新筛选，连续打字时不必每个字都重建列表。 */
const SHELF_SEARCH_APPLY_DELAY_MS: number = 200;
/** 标签、书源筛选键的前缀，后面跟 encodeURIComponent 过的名字，避免名字里的逗号打乱键列表。 */
const SHELF_FILTER_TAG_PREFIX: string = 'tag:';
const SHELF_FILTER_ORIGIN_PREFIX: string = 'src:';
const SHELF_DAY_MS: number = 24 * 60 * 60 * 1000;
let bookshelfColdStartRefreshStarted: boolean = false;

/** 标签、书源筛选子页里的一项：筛选键、显示名与当前书架里的本数。 */
class ShelfFilterOption {
  key: string = '';
  label: string = '';
  count: number = 0;
}

/** 检查更新时正在查的一本书，封面圆钮与胶囊清单按 startedAt 算已用时。 */
class ShelfRefreshActiveBook {
  book: Book;
  startedAt: number;

  constructor(book: Book, startedAt: number) {
    this.book = book;
    this.startedAt = startedAt;
  }
}

/** 本轮检查更新失败的一本书，胶囊清单里列出，点一行去换源。 */
class ShelfRefreshFailure {
  book: Book;
  reason: string;

  constructor(book: Book, reason: string) {
    this.book = book;
    this.reason = reason;
  }
}

/** 本轮查到新章节的一本书，胶囊清单里列出，点一行去读。newChapters 为 0 表示比不出新增几章（如首次检查）。 */
class ShelfRefreshUpdate {
  book: Book;
  newChapters: number;
  latestTitle: string;

  constructor(book: Book, newChapters: number, latestTitle: string) {
    this.book = book;
    this.newChapters = newChapters;
    this.latestTitle = latestTitle;
  }
}

/** 一本书的检查结果；abandoned 表示超时或被跳过，引擎可能还卡在这本书上。 */
class ShelfRefreshResult {
  update: ShelfRefreshUpdate | null;
  error: string;
  abandoned: boolean;

  constructor(update: ShelfRefreshUpdate | null, error: string, abandoned: boolean) {
    this.update = update;
    this.error = error;
    this.abandoned = abandoned;
  }
}

interface ShelfFullTextCacheTask {
  taskId: number;
  bookUrl: string;
  bookName: string;
  taskKey: string;
  createdAt: number;
  cancelRequested: boolean;
  cancelSeenNonce: number;
  notificationLastAt: number;
  cancelAgent: WantAgent | null;
  done: number;
  total: number;
  status: string;
  coverPixelMap: image.PixelMap | null;
  notificationFailureHintShown: boolean;
  engine: ReadBookEngine | null;
  stoppingNotificationTask: Promise<void> | null;
  /** Chapter indexes to cache, in order. Empty means the whole book. */
  chapterIndexes: number[];
  /** Shown in the notification title: 全文 or 章节. */
  scopeLabel: string;
  /** 有声书下载：用户同意过用移动网络；为 false 时离开 Wi-Fi 就暂停等待。 */
  allowCellular: boolean;
  /** 正在第几章、失败几章、估剩余时间，给缓存弹窗的分布条用。 */
  progress: CacheTaskProgress;
}

/** 首页"书架"页签：书架展示、分组与排序、封面加载、更新检查、全文缓存与书籍操作。 */
@Component
export struct BookshelfPage {
  // 首页被盖住时封面改后台解码，见 ShelfCoverDecode。
  @StorageProp('shelfCoverAsyncDecode') shelfCoverAsyncDecode: boolean = false;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  /** 标题下方“全部 / 网络 / 本地”胶囊的高度。 */
  /** 立体书舞台比封面高出的一截，留给书底的底板。斜靠以舞台底边中点为轴，算封面四角时要用同一个数。 */
  static readonly SHELF_HARDCOVER_STAGE_PAD: number = 4;
  static readonly SCOPE_TABS_HEIGHT: number = 44;
  /** 书柜常驻分类栏的高度、每项文字左右的点按留白，和按阅读状态分时的各项。 */
  static readonly CASE_TABS_HEIGHT: number = 48;
  static readonly CASE_TAB_PADDING: number = 9;
  /** 选中的分类里没有书时，那句提示占的高度。 */
  static readonly CASE_EMPTY_HEIGHT: number = 180;
  static readonly CASE_STATUS_IDS: string[] = ['all', 'reading', 'unread', 'done'];
  static readonly SCOPE_TABS_PADDING: number = 6;
  static readonly SCOPE_TAB_INDICATOR_WIDTH: number = 18;
  /** “全部页分组：顶部一排”里每个小文件夹的宽度，高度随封面比例。 */
  static readonly TILE_GROUP_CHIP_WIDTH: number = 76;
  /** 分类栏按书籍类型切换，没有书的类型不显示；隐私书架不在栏里，双击书架顶部进出。 */
  static readonly TYPE_TAB_IDS: string[] = ['all', 'text', 'image', 'audio', 'video'];
  /**
   * 弹窗里直接列出的筛选组：来源、连载状态、阅读状态（我的标记）、阅读进度、最近阅读与更新。
   * 阅读状态是用户在标记里选的，进度按阅读位置自动算，两组名字刻意错开（“在读”只属于阅读状态）。
   * 标签和书源的选项随书架内容变化，键带前缀，放在弹窗的二级页里。
   */
  static readonly FILTER_SOURCE_KEYS: string[] = ['network', 'local'];
  static readonly FILTER_STATUS_KEYS: string[] = ['finished', 'ongoing'];
  static readonly FILTER_MARK_KEYS: string[] = ['markWant', 'markReading', 'markFatten', 'markRead', 'markDropped',
    'markNone'];
  /** 与 FILTER_MARK_KEYS 一一对应；没有标记或没标状态的书算“未标记”。 */
  static readonly FILTER_MARK_STATUSES: number[] = [BookMarkStatus.WANT, BookMarkStatus.READING, BookMarkStatus.FATTEN,
    BookMarkStatus.READ, BookMarkStatus.DROPPED, BookMarkStatus.NONE];
  static readonly FILTER_PROGRESS_KEYS: string[] = ['unread', 'reading', 'readDone'];
  static readonly FILTER_READ_TIME_KEYS: string[] = ['read7d', 'read30d', 'stale90d'];
  static readonly FILTER_UPDATE_KEYS: string[] = ['updated'];
  static readonly FILTER_GROUPS: string[][] = [BookshelfPage.FILTER_SOURCE_KEYS, BookshelfPage.FILTER_STATUS_KEYS,
    BookshelfPage.FILTER_MARK_KEYS, BookshelfPage.FILTER_PROGRESS_KEYS, BookshelfPage.FILTER_READ_TIME_KEYS,
    BookshelfPage.FILTER_UPDATE_KEYS];
  static readonly FILTER_GROUP_LABELS: string[] = ['来源', '连载', '阅读状态', '进度', '最近阅读', '更新'];
  /** 标签、书源二级页里选项区域的最大高度，超出后在区域内滚动。 */
  static readonly FILTER_SUBPAGE_MAX_HEIGHT: number = 360;
  /** 标题行下方书架搜索栏的高度。 */
  static readonly SEARCH_BAR_HEIGHT: number = 40;
  /** 顶部筛选和更多操作圆形按钮的高度。 */
  static readonly HEADER_CONTROL_SIZE: number = 40;
  /** 顶部下拉菜单（沉浸光感弹出层）的圆角、内边距和菜单项高度。 */
  static readonly MENU_RADIUS: number = ImmersiveMaterialRuntime.POPUP_MENU_RADIUS;
  static readonly MENU_PADDING: number = ImmersiveMaterialRuntime.POPUP_MENU_PADDING;
  static readonly MENU_ITEM_HEIGHT: number = 44;
  /** 书脊缓存层比书脊多出的范围：上面给更新角标，右边给投影。 */
  static readonly SHELF_CASE_CACHE_TOP: number = 12;
  static readonly SHELF_CASE_CACHE_SIDE: number = 10;
  /** 手动摆放拖动时列表多缓存几层、最多带着滚几层：拿起的那一层滚出缓存会被回收，手势跟着断。 */
  static readonly SHELF_CASE_DRAG_ROWS: number = 9;
  /** 书柜里抽出一本书时转到的角度，以及抽出时封面相对书脊高度的宽度。 */
  static readonly SHELF_CASE_PULL_TURN: number = 72;
  static readonly SHELF_CASE_PULL_COVER_RATIO: number = 0.69;
  /** 没下载的书：羊皮纸书脊、封面灰多少、多不透明（包封面的走 coverView：全灰、六成）。 */
  static readonly SHELF_CASE_CLOUD_PAPER_GRAY: number = 0.6;
  static readonly SHELF_CASE_CLOUD_PAPER_ALPHA: number = 0.75;
  /** 羊皮纸封面截图的高度（vp），宽按封面比例；放大到整屏时也不糊。 */
  static readonly SHELF_CASE_PARCHMENT_SHOT_HEIGHT: number = 320;
  // 加密的书源封面解密完成后递增，读取它的封面会重新取到本地文件地址。
  @StorageProp('sourceCoverRevision') sourceCoverRevision: number = 0;
  /** 动图开关切换或第一帧静图生成后递增，封面地址重新经过 AnimatedImagePolicy。 */
  @StorageProp('animatedImageRevision') animatedImageRevision: number = 0;
  /** 主题封面缩略图生成后递增，书架格子里的主题封面重新经过 ShelfCoverThumbs。 */
  @StorageProp('shelfCoverThumbRevision') shelfCoverThumbRevision: number = 0;
  @Prop statusBarHeight: number = 0;
  @Prop navBarHeight: number = 0;
  @Link isBookMultiSelect: boolean;
  @Link @Watch('onActiveShelfGroupChanged') activeShelfGroupId: number;
  /** 首页每次“进入书架”（切回书架页签、从别的页面返回首页）加一，沉浸书架据此收起顶栏和底栏。 */
  @Prop @Watch('onShelfEnterTick') shelfEnterTick: number = 0;
  @StorageLink('appThemeBookCoverEnabled') themeBookCoverEnabled: boolean = false;
  @StorageLink('appThemeBookFrameEnabled') themeBookFrameEnabled: boolean = false;
  @StorageLink('appThemeId') appThemeId: string = AppThemeSettingsStore.DEFAULT_THEME_ID;
  @StorageLink('appCustomBaseThemeId') appCustomBaseThemeId: string = AppThemeSettingsStore.DEFAULT_THEME_ID;
  @State books: Book[] = [];
  @StorageLink('cloudDownloadQueueRaw') cloudDownloadQueueRaw: string = '[]';
  @StorageLink('cloudDownloadStatus') cloudDownloadStatus: string = '';
  private cloudBookOpenRequest: number = 0;
  @State allBooks: Book[] = [];
  private latestReadTileCache: LatestReadTileCacheEntry[] = [];
  /** 书柜布局每个分类页、分组页排好的一层层，跟着 shelfCategoryPage 的签名一起重排。 */
  private shelfCaseSources: Map<ShelfCategoryPage, ShelfCaseRowDataSource> = new Map<ShelfCategoryPage, ShelfCaseRowDataSource>();
  private normalizedBookNames: Map<string, string> = new Map<string, string>();
  @State shelfCategoryRevision: number = 0;
  @State privateShelfRevealed: boolean = false;
  private shelfCategoryPages: Map<string, ShelfCategoryPage> = new Map();
  /** 'all' 为普通书架，'private' 为隐私书架。 */
  @State @Watch('onShelfCasePageChanged') shelfScope: string = 'all';
  /** 当前有书的类型，决定分类栏显示哪几项；“全部”总在第一位。 */
  @State shelfTypeTabIds: string[] = ['all'];
  /** 分类栏的实际宽度：沉浸材质底板需要具体数值。 */
  @State shelfScopeTabsWidth: number = 0;
  /** 分类栏上的触点，转给下层材质底板画跟手光晕。 */
  @State shelfScopeTabsTouching: boolean = false;
  @State shelfScopeTabsTouchX: number = 0;
  @State shelfScopeTabsTouchY: number = 0;
  @StorageLink('bookshelfCategoryExpanded') shelfCategoryExpanded: boolean = true;
  @State shelfCategoryAnimating: boolean = false;
  private shelfCategoryAnimationSerial: number = 0;
  private shelfCategoryAnimationWatchdog: number = -1;
  @StorageLink('privateShelfEnabled') @Watch('onPrivateShelfEnabledChanged') privateShelfEnabled: boolean = false;
  @StorageLink('privateShelfHasPassword') privateShelfHasPassword: boolean = false;
  @StorageLink('privateShelfBiometric') privateShelfBiometric: boolean = false;
  @State privateShelfBiometricUsable: boolean = false;
  private privateShelfBiometricPending: boolean = false;
  /** 横滑到隐私书架时手指还在屏幕上，这时拉起系统认证框会被立即取消，等抬手再拉起。 */
  private privateShelfBiometricQueued: boolean = false;
  private shelfContentTouching: boolean = false;
  /** 最近一次触摸或滚动书架的时间，静默检查据此等书架静止。 */
  private shelfLastInteractionAt: number = 0;
  /**
   * 书架列表/网格最近一次滚动的时间，停止滚动时清零。不是状态变量：只影响滚动中新建的格子（见 shelfCoverSync），
   * 已经显示的格子不因开始、停止滚动而重绘。按时间判断，程序跳转滚动位置没有停止回调也不会一直算作滚动中。
   */
  private shelfScrolledAt: number = 0;
  @State privateShelfPasswordInput: string = '';
  @State privateShelfPasswordError: string = '';
  private privateShelfUnlockDialogSession: SystemDialogSession = new SystemDialogSession();
  private changeSourceDialogSession: SystemDialogSession = new SystemDialogSession();
  @State showShelfMoreMenu: boolean = false;
  /** 更多菜单内的二级页：空串、layout 或 sort。 */
  @State shelfMoreMenuPage: string = '';
  @State showShelfFilterMenu: boolean = false;
  /** 筛选弹窗当前页：空串为主页，'tag' / 'origin' 为标签、书源二级页。 */
  @State shelfFilterMenuPage: string = '';
  /** 分类栏选中的书籍类型，只在本次运行内保留（切换页签不丢，重启后回到“全部”）。 */
  @StorageLink('bookshelfTypeTab') @Watch('onShelfCasePageChanged') shelfTypeTab: string = 'all';
  /** 书柜常驻分类栏按阅读状态分时选中的一项（CASE_STATUS_IDS），同样只在本次运行内保留。 */
  @StorageLink('bookshelfCaseStatusTab') shelfCaseStatusTab: string = 'all';
  /** 书柜往上滑过分类栏：列表里那一份藏起来，标题下面另画一份停着。 */
  @State shelfCaseTabsDocked: boolean = false;
  @State showShelfCaseTabsMenu: boolean = false;
  /** 从书柜顶上的大书打开的那本：关书时缩回大书，不去找架上的书脊。 */
  private shelfHeroOpenUrl: string = '';
  /** 最近一次量开书、关书位置（measureShelfOpeningBounds）取的是不是“继续阅读”那一枚封面。 */
  private shelfOpeningLatest: boolean = false;
  /** 筛选条件（FILTER_GROUPS 里的键）逗号分隔，同样只在本次运行内保留。 */
  @StorageLink('bookshelfFilterKeys') shelfFilterKeys: string = '';
  /** 作品标记键 → 阅读状态，供“阅读状态”筛选用；标记保存后按 bookMarkRevision 重读。 */
  private shelfMarkStatuses: Map<string, number> = new Map();
  private shelfMarkStatusesLoaded: boolean = false;
  @StorageProp('bookMarkRevision') @Watch('onShelfBookMarkRevision') shelfBookMarkRevision: number = 0;
  /** 书架搜索栏是否展开、框里的原始输入；同样只在本次运行内保留，主页返回键会先收起它。 */
  @StorageLink('bookshelfSearchActive') @Watch('onShelfSearchActiveChanged') shelfSearchActive: boolean = false;
  @StorageLink('bookshelfSearchKeyword') @Watch('onShelfSearchKeywordChanged') shelfSearchKeyword: string = '';
  /** 实际参与筛选的关键词（转小写、空白归一），输入停顿后才从 shelfSearchKeyword 同步过来。 */
  @State shelfAppliedSearchKeyword: string = '';
  private shelfSearchApplyTimer: number = -1;
  /** 标题下拉的分组菜单。 */
  @State showShelfGroupMenu: boolean = false;
  @State shelfGroups: BookGroup[] = [];
  @State shelfScopeTransitionX: number = 0;
  @State shelfScopeTransitionScale: number = 1;
  @State shelfScopeTransitionOpacity: number = 1;
  /** 隐私书架单独一层盖在分类页上；进出时挂上/卸下，0 为普通书架，1 为隐私书架完全展开。 */
  @State privateShelfLayerMounted: boolean = false;
  @State privateShelfLayerProgress: number = 0;
  /** 进入动画走完后隐藏底下的分类页，退出动画开始前再显示。 */
  @State privateShelfLayerCovering: boolean = false;
  @StorageLink('bookshelfGroupBackRequest') @Watch('onTileGroupBackRequested') tileGroupBackRequest: number = 0;
  @StorageLink('bookshelfGroupTransitionActive') tileGroupAnimating: boolean = false;
  /** 是从书架上的分组文件夹点进来的：返回时缩回那个文件夹（tileGroupOriginX/Y），否则以屏幕中心缩放。 */
  @State tileGroupHasOrigin: boolean = false;
  private tileGroupOriginGroupId: number = 0;
  private tileGroupOriginViewportKey: string = '';
  private tileGroupOriginX: number = 0;
  private tileGroupOriginY: number = 0;
  /** 关书挪位时盖着的旧书架截图里那本书的封面先藏起来（只藏封面图）。 */
  @State tileGroupHiddenCovers: string[] = [];
  /** 关书挪位时单独飞的封面。 */
  @State tileGroupFlyers: TileGroupFlyer[] = [];
  @State tileGroupFlyProgress: number = 0;
  /** 飞整本立体书时目的地那本整本藏起来（书口、底板都藏），只藏封面图会先露出一本空壳。 */
  @State tileGroupHiddenBooks: string[] = [];
  /** 整本书飞行时叠在上面、按终点样子画的那本的不透明度，与下面按起点样子画的那本的不透明度。 */
  @State tileGroupFlyFront: number = 0;
  @State tileGroupFlyBack: number = 1;
  /**
   * 分组页那一层显示的分组（0 为没有这一层）。平铺布局的分组页盖在书架上，书架底层不拆、停在进入前的分组上：
   * 打开不用销毁书架，返回不用重建、滚回。返回动画结束后才卸下这一层。
   */
  @State tileGroupLayerGroupId: number = 0;
  /** 分组页那一层的分类页（键见 tileGroupPageKey），换分组或这一层卸下时清空。 */
  private tileGroupPages: Map<string, ShelfCategoryPage> = new Map();
  /** 书架底层显示的分组：进入分组页前所在的分组（0 或 -1）。 */
  private tileGroupBaseGroupId: number = 0;
  /** 分组页那一层的标题栏毛玻璃按它自己的滚动显现。 */
  @State tileGroupBackdropReveal: number = 0;
  /** 两层的缩放：分组页从 ZOOM_SMALL 浮起，书架从 ZOOM_LARGE 落回。 */
  @State tileGroupShelfScale: number = 1;
  @State tileGroupPageScale: number = 1;
  /** 缩放中心（相对书架根节点，vp）。 */
  @State tileGroupZoomX: number = 0;
  @State tileGroupZoomY: number = 0;
  /** 打开分组时为真：分组页挂上的本地封面登记进 tileGroupPendingCovers，后台解码完移出，都解码完分组页才浮起。 */
  private tileGroupAwaitCovers: boolean = false;
  private tileGroupPendingCovers: Set<string> = new Set();
  @State tileGroupShelfOpacity: number = 1;
  @State tileGroupPageOpacity: number = 1;
  @State shelfReorderCurtain: image.PixelMap | undefined = undefined;
  @State shelfReorderCurtainOpacity: number = 1;
  /**
   * 挪位幕布的兜底撤除：幕布不拦触摸，万一中途卡住（动画结束回调没来、读书架迟迟不返回），
   * 用户只会看到一张静止的旧书架图，怎么滑都不动，只能杀进程。到点不管挪位走到哪一步都撤掉。
   */
  private shelfReorderCurtainWatchdog: number = -1;
  private static readonly SHELF_REORDER_CURTAIN_MAX: number = 2500;
  /** 关书回到书架到挪位动画结束；期间不在 loadBooks 里放掉按住的阅读时间。 */
  private shelfReturnMotionActive: boolean = false;
  /**
   * 关书回来到挪位结束之间锁住书架的滚动和左右切分类。截图幕布、转回架上的书和飞行的书都是按屏幕坐标摆的，
   * 书架一滚它们就和下面对不上：幕布叠着滚动中的书架出重影，书飞到滚动前量的位置。动画一般一秒内结束，
   * 最长锁 SHELF_RETURN_SCROLL_LOCK_MAX 兜底，卡住了也不会一直滑不动。
   */
  @State shelfReturnScrollLocked: boolean = false;
  private shelfReturnScrollLockTimer: number = -1;
  private static readonly SHELF_RETURN_SCROLL_LOCK_MAX: number = 3000;
  /** 第几轮挪位；被打断的那一轮收尾时不去撤后来那一轮的图层。 */
  private shelfReorderSerial: number = 0;
  /**
   * 最近从书架点开的书。读完回来它的卡片会因进度变化整体重建，封面后台解码要空一两帧；这一本改成同步解码。
   * 只限这一本：整屏都同步解码会在滚动时堵主线程。
   */
  private shelfLastOpenedBookUrl: string = '';
  /**
   * 多图封面轮播现在停在第几张（键 `${bookUrl}#theme` / `${bookUrl}#gallery`）。重建的轮播从这张接着放；
   * 不轮播的“继续阅读”卡片、开书翻开的封面、关书落地与挪位飞行的封面都取这张，书从格子挪进卡片时不换图。
   */
  private shelfCarouselShown: Map<string, number> = new Map<string, number>();
  /** 点开的这本书从翻开到关书挪位结束都不自动轮播：翻开、合上、落地、飞到新位置看到的是同一张。 */
  @State shelfCarouselHeldBook: string = '';
  private tileGroupPendingBack: boolean = false;
  /** 已开始但还没切过去的目标分组（-1 表示没有）；兜底收尾时直接切过去，不让点击落空。 */
  private tileGroupPendingTarget: number = -1;
  private tileGroupMotionGeneration: number = 0;
  private tileGroupMotionWatchdog: number = -1;
  @State selectedBookUrls: string[] = [];
  @State showMultiSelectMoreMenu: boolean = false;
  /**
   * 平铺/陪伴书架多选时文件夹默认照常收起，“全选”只管外面这层；打开后把文件夹摊开、按分组分段列出所有书。
   * 每次进多选都回到收起。
   */
  @State multiSelectExpandFolders: boolean = false;
  private batchExportDialogSession: SystemDialogSession = new SystemDialogSession();
  @State showBookGroupPicker: boolean = false;
  @State groupPickerSingleBookUrl: string = '';
  private addBookGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private renameBookGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private deleteBookGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private batchDeleteDialogSession: SystemDialogSession = new SystemDialogSession();
  private deleteBookDialogSession: SystemDialogSession = new SystemDialogSession();
  private editBookInfoDialogSession: SystemDialogSession = new SystemDialogSession();
  private greetingEditorDialogSession: SystemDialogSession = new SystemDialogSession();
  private sectionTitleEditorDialogSession: SystemDialogSession = new SystemDialogSession();
  private tagDialogSession: SystemDialogSession = new SystemDialogSession();
  private customCoverDialogSession: SystemDialogSession = new SystemDialogSession();
  @State showAddBookGroupDialog: boolean = false;
  /** 新建分组弹窗是从“移动到分组”打开的：建好后把待移动的书移进去，不切换当前分组。 */
  private addBookGroupThenAssign: boolean = false;
  @State newBookGroupName: string = '';
  @State showBookGroupActionMenu: boolean = false;
  @State showRenameBookGroupDialog: boolean = false;
  @State renameBookGroupName: string = '';
  @State pendingBookGroup: BookGroup | null = null;
  @State showDeleteBookGroupDialog: boolean = false;
  @State pendingDeleteBookGroup: BookGroup | null = null;
  private privateBookGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  /** 等确认整组移入隐私书架的分组与要移的书（弹窗打开时取好，确认时只移这些）。 */
  @State pendingPrivateBookGroup: BookGroup | null = null;
  @State pendingPrivateGroupBooks: Book[] = [];
  @State showBatchDeleteDialog: boolean = false;
  /** 第一次读出书架之前为 true：这时还不知道有没有书，不能显示“暂无书籍”。 */
  @State isLoading: boolean = true;
  /** 第一次读书架超过半秒才显示“加载中”，读得快时不闪一下。 */
  @State shelfLoadingHintVisible: boolean = false;
  private shelfLoadingHintTimer: number = -1;
  private shelfFirstLoadDone: boolean = false;
  @State showDeleteDialog: boolean = false;
  @State showActionDialog: boolean = false;
  /** 长按菜单里“单独设置封面”是否展开了二级选项。 */
  @State bookActionCoverExpanded: boolean = false;
  /** 书柜长按菜单里点进了“摆放”：整张菜单换成五种摆放的列表。 */
  @State bookActionPoseOpen: boolean = false;
  @State showEditBookInfoDialog: boolean = false;
  @State editingBookName: string = '';
  @State editingBookAuthor: string = '';
  @State editingBookIntro: string = '';
  /** 编辑框里的简介最近一次从哪个书源填进来；保存时内容没再改动就记下这个来源。 */
  private editingIntroFilledText: string = '';
  private editingIntroFilledSource: string = '';
  @State showTagDialog: boolean = false;
  private cacheDialogSession: SystemDialogSession = new SystemDialogSession();
  private chapterCacheDialogSession: SystemDialogSession = new SystemDialogSession();
  @State @Watch('onBookshelfSystemDialogFlagChanged') showCacheDialog: boolean = false;
  @State @Watch('onBookshelfSystemDialogFlagChanged') showChapterCacheDialog: boolean = false;
  @State showNetworkCoverDialog: boolean = false;
  @State networkCoverTargetBook: Book | null = null;
  @State networkCoverCandidates: SearchBook[] = [];
  @State networkCoverSearching: boolean = false;
  @State networkCoverStatus: string = '';
  @State showCustomNetworkCoverDialog: boolean = false;
  @State showNetworkIntroSheet: boolean = false;
  @State networkIntroTargetBook: Book | null = null;
  @State networkIntroCandidates: NetworkIntroCandidate[] = [];
  @State networkIntroSearching: boolean = false;
  @State networkIntroStatus: string = '';
  @State networkIntroExpandedKey: string = '';
  @State networkIntroFetchingKey: string = '';
  @State networkIntroUseCover: boolean = false;
  /** apply：选中即存进书里；fill：填回“编辑书籍信息”的简介框，由用户改完再保存。 */
  private networkIntroMode: string = 'apply';
  private networkIntroCoordinator: SearchCoordinator | null = null;
  private networkIntroSearchToken: number = 0;
  private networkIntroSeen: Set<string> = new Set();
  @State customNetworkCoverUrl: string = '';
  @State showGalleryCoverSheet: boolean = false;
  @State galleryCoverTargetBook: Book | null = null;
  @State galleryCoverAlbums: CoverAlbum[] = [];
  @State galleryCoverAlbumId: string = '';
  /** 这本书当前显示的图集图片：直接用图集时是图片地址，从图集复制过的单独封面记来源地址的哈希。 */
  @State galleryCoverCurrentUri: string = '';
  @State galleryCoverCurrentHash: string = '';
  private galleryCoverSource: GalleryCoverDataSource = new GalleryCoverDataSource();
  private galleryCoverApplying: boolean = false;
  @State pendingDeleteBook: Book | null = null;
  @State pendingActionBook: Book | null = null;
  /** 长按的这本已有标记：菜单项显示“编辑标记”。打开菜单时异步查，查到前按“添加标记”。 */
  @State pendingActionHasMark: boolean = false;
  @State showBookMarkSheet: boolean = false;
  @State bookMarkSheetFocused: boolean = false;
  private bookMarkDraft: BookMark = new BookMark();
  private bookMarkKnownTags: string[] = [];
  private bookMarkExisting: boolean = false;
  private bookMarkCoverBookUrl: string = '';
  private bookMarkCoverOrigin: string = '';
  private bookMarkSheetOpening: boolean = false;
  @State @Watch('syncChangeSourceDialog') showShelfChangeSourceDialog: boolean = false;
  private shelfChangeSourceTarget: Book | null = null;
  @State contextMenuX: number = 16;
  @State contextMenuY: number = 96;
  @State contextViewportWidth: number = 360;
  @State contextViewportHeight: number = 720;
  // 陪伴布局的书按这个宽度算好尺寸、按值传进 shelfHardcoverBook，宽度变了已建好的格子不会跟着变，
  // 所以陪伴布局的渲染 key 里带上它，变化时重载数据源让格子重建（见 onShelfTileViewportWidthChanged）。
  // 普通平铺的格子按百分比和宽高比排，换列数只需重新排版，不重建。
  @State @Watch('onShelfTileViewportWidthChanged') shelfTileViewportWidth: number = 360;
  private shelfWindowWidthTracker: WindowWidthTracker | null = null;
  @State cacheTargetBook: Book | null = null;
  @State cacheChapters: BookChapter[] = [];
  /** 缓存弹窗分布条下的本次进度，只跟弹窗正在看的那本书。 */
  @State cacheProgressView: CacheProgressView = new CacheProgressView();
  @State cacheStatus: string = '';
  @State cacheRangeDraft: string = '';
  @State isCaching: boolean = false;
  @State activeFullTextCacheBookUrls: string[] = [];
  @State isCacheTocLoading: boolean = false;
  @State isShelfRefreshing: boolean = false;
  @State shelfRefreshStatus: RefreshStatus = RefreshStatus.Inactive;
  @State shelfRefreshPrompt: string = '下拉检查更新';
  /** 下拉途中手指往回推时收起提示，再往下拉才重新显示。 */
  @State shelfRefreshPullRetracting: boolean = false;
  private shelfRefreshPullPeak: number = 0;
  private shelfRefreshPullTrough: number = 0;
  /** Refresh 当前下拉距离，驱动翻书指示的翻开程度。 */
  @State shelfRefreshPullOffset: number = 0;
  /**
   * 进度胶囊：松手后书架立刻弹回，检查在后台进行，进度显示在顶栏下方的胶囊里。
   * 胶囊跟标题行一起收起/展开；收起期间检查完成时结果先留着（summaryPending），等标题行完整展开再显示。
   */
  @State shelfRefreshCapsuleVisible: boolean = false;
  @State shelfRefreshCapsuleDone: boolean = false;
  /** 本轮要检查的书数与已检查数；总数为 0 表示只刷本地书，胶囊显示转圈。 */
  @State shelfRefreshTotal: number = 0;
  @State shelfRefreshChecked: number = 0;
  /** 完成或本地刷新时的胶囊文字；检查中由 total/checked 拼出。 */
  @State shelfRefreshCapsuleText: string = '';
  @State shelfRefreshCapsuleSubText: string = '';
  /**
   * 在书架上直接导入本地书（“⋯”菜单›导入书籍›本地文件、空书架按钮）：不离开书架，进度和结果显示在顶栏下方的胶囊里，
   * 和刷新胶囊同时出现时排在它下面。有重复或失败的文件时点完成胶囊看明细。
   */
  @State shelfImportCapsuleVisible: boolean = false;
  @State shelfImportRunning: boolean = false;
  @State shelfImportDoneCount: number = 0;
  @State shelfImportTotal: number = 0;
  @State shelfImportCurrentName: string = '';
  @State shelfImportSummary: string = '';
  @State shelfImportSubText: string = '';
  @State shelfImportCapsuleWidth: number = 0;
  private shelfImportDetails: string[] = [];
  private shelfImportCapsuleTimer: number = -1;
  /** 本次运行里在书架上导入的书：宽松/紧凑卡片右上角标“新”，点开读过就去掉。 */
  @State shelfJustImportedUrls: string[] = [];
  /** WLAN 传书面板：开着服务才运行。分组和隐私书架按打开面板时的位置放，与本地导入一致。 */
  @State showWlanTransferSheet: boolean = false;
  private wlanTransferReloadTimer: number = -1;
  private wlanTransferPendingOpen: string = '';
  @State shelfRefreshCapsuleScale: number = 1;
  /** 胶囊内容实测宽度，沉浸材质底板只接受具体宽度。 */
  @State shelfRefreshCapsuleWidth: number = 0;
  private shelfRefreshSummaryPending: boolean = false;
  private shelfRefreshCapsuleTimer: number = -1;
  /** 正在查的书（最多 SHELF_REFRESH_CONCURRENCY 本），封面圆钮与胶囊清单都读它。 */
  @State shelfRefreshActive: ShelfRefreshActiveBook[] = [];
  /** 本轮失败的书，胶囊清单里列出。 */
  @State shelfRefreshFailures: ShelfRefreshFailure[] = [];
  /** 本轮查到新章节的书，按查完先后排，胶囊清单里列出。 */
  @State shelfRefreshUpdates: ShelfRefreshUpdate[] = [];
  /** 本轮失败、还没落库重载的书；封面“!”在检查进行中就能显示。 */
  @State shelfRefreshFailedUrls: string[] = [];
  /** 检查进行中每秒更新一次，只有封面圆钮和清单里的已用秒数读它。 */
  @State shelfRefreshNow: number = 0;
  @State shelfRefreshSheetVisible: boolean = false;
  /**
   * 批量自动换源：借用检查更新的胶囊和清单。active 期间胶囊与清单显示换源内容，下一次检查更新开始时让回去。
   * items 是执行器状态的副本，每次变化整份换新（行的 key 带状态与说明）。
   */
  @State batchSwitchActive: boolean = false;
  @State batchSwitchRunning: boolean = false;
  @State batchSwitchItems: BatchSwitchItem[] = [];
  private batchSwitch: BatchSourceSwitch | null = null;
  private batchSwitchSyncTimer: number = -1;
  /** 导入备份后从数据备份页发来的“自动换源”请求（时间戳）。 */
  @StorageLink('shelfBatchSwitchRequest') @Watch('onBatchSwitchRequest') shelfBatchSwitchRequest: number = 0;
  private shelfRefreshTicker: number = -1;
  /** 正在查的书各自的放弃入口：超时与清单里的“跳过”都走这里。 */
  private shelfRefreshCancels: Map<string, (reason: string) => void> = new Map();
  @State editingTags: string[] = [];
  @State tagInput: string = '';
  @State shelfCoverMap: Map<string, string> = new Map();
  @State shelfCoverRenderVersions: Map<string, number> = new Map();
  private shelfCoverRawUrls: Map<string, string> = new Map();
  /**
   * 网络封面在磁盘上的缓存文件（没有时为 ''），构建卡片时同步查一次就记住。冷启动时 shelfCoverMap 是空的，
   * 不先查磁盘的话每张卡先按网络地址加载，异步查到缓存后再换成本地文件重新解码，且每批换图都让整屏封面重算。
   */
  private shelfCoverDiskHits: Map<string, string> = new Map();
  private shelfCoverCacheRevision: number = 0;
  private shelfCoverBookTasks: Set<string> = new Set();
  private pendingShelfCoverUpdates: Map<string, string> = new Map();
  private shelfCoverUpdateTimer: number = -1;
  /** 正在消散的书：卡片淡出、缩小、模糊，动画结束后才真正从列表里拿掉。 */
  @State shelfDissolvingUrls: string[] = [];
  @State shelfDissolveBursts: DeleteParticleBurst[] = [];
  /** 正在消散的文件夹（删除分组时）。 */
  @State shelfDissolvingGroupIds: number[] = [];
  /** 已从书架上拿掉、库里还在逐本删的书；删完前中途重读书架时跳过它们，免得已散掉的书又冒出来。 */
  private shelfRemovingUrls: Set<string> = new Set();
  @StorageLink('shelfUpdateTime') @Watch('onShelfChanged') shelfUpdateTime: number = 0;
  /** 后台提前整理完一本本地书（见 LocalParserUpgrader）：`时间\n书地址`。 */
  @StorageProp('localParserUpgradedBook') @Watch('onLocalParserUpgraded') localParserUpgraded: string = '';
  @StorageLink('bookshelfSortMode') sortMode: string = 'recentRead';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('bookshelfShowTags') bookshelfShowTags: boolean = true;
  @StorageLink('bookshelfCoverBadges') @Watch('refreshOfflineBookUrls') bookshelfCoverBadges: string = BookshelfCoverBadgeSettings.DEFAULT;
  /** 边听边下完成一章、删除离线音频后更新，封面"离线"标识据此刷新。 */
  @StorageLink('audioOfflineRevision') @Watch('refreshOfflineBookUrls') audioOfflineRevision: number = 0;
  /** 封面"离线"标识变化时加一；集合本身不是状态变量。 */
  @State offlineBookRevision: number = 0;
  private offlineBookUrls: Set<string> = new Set<string>();
  @StorageLink('bookshelfShowIntro') bookshelfShowIntro: boolean = true;
  @StorageLink('bookshelfShowFullIntro') bookshelfShowFullIntro: boolean = false;
  @StorageLink('bookshelfShowProgressBar') bookshelfShowProgressBar: boolean = false;
  @StorageLink('bookshelfShowLastReadTime') bookshelfShowLastReadTime: boolean = true;
  @StorageLink('bookshelfShowLastReadChapter') bookshelfShowLastReadChapter: boolean = false;
  /** 替换净化规则载入或改动后加一，书架上按规则净化过的章节名跟着重算。 */
  @State shelfTitleRulesRevision: number = 0;
  @StorageProp('readerReplaceRulesUpdateTime') @Watch('onShelfTitleRulesChanged') shelfTitleRulesUpdateTime: number = 0;
  @StorageLink('bookshelfLayoutMode') @Watch('onShelfLayoutModeChanged') bookshelfLayoutMode: string = 'companion';
  /** 书架设置 › 书架背景改动后加一（ShelfBackdropStore）。 */
  @StorageProp('shelfBackdropRevision') shelfBackdropRevision: number = 0;
  @StorageLink('bookshelfLastReadLeafMode') bookshelfLastReadLeafMode: string = 'adaptive';
  @StorageLink('bookshelfLastReadPinMode') @Watch('onLastReadPinModeChanged') bookshelfLastReadPinMode: string = 'large';
  @StorageLink('bookshelfLastReadPinCount') @Watch('onLastReadPinModeChanged') bookshelfLastReadPinCount: number = 1;
  @StorageLink('bookshelfBookOpenAnimation') bookshelfBookOpenAnimation: boolean = true;
  /** 书架设置“书籍分类”：关闭后没有分类栏和展开按钮，所有书按“全部”平铺。 */
  @StorageLink('bookshelfTypeCategoryEnabled') @Watch('onShelfTypeCategorySettingChanged')
  bookshelfTypeCategoryEnabled: boolean = true;
  /** 书架设置“显示全部分类”：关闭后分类栏只列有书的类型。 */
  @StorageLink('bookshelfShowAllTypeTab') @Watch('onShelfTypeCategorySettingChanged')
  bookshelfShowAllTypeTab: boolean = true;
  /** 书架设置（书柜布局）：“顶部继续阅读”“常驻分类栏”，和分类栏按什么分（status 阅读状态、type 书籍类型）。 */
  @StorageLink('bookshelfBookcaseHero') bookshelfBookcaseHero: boolean = false;
  @StorageLink('bookshelfBookcaseTabs') @Watch('onShelfTypeCategorySettingChanged') bookshelfBookcaseTabs: boolean = false;
  @StorageLink('bookshelfBookcaseTabsBy') @Watch('onShelfTypeCategorySettingChanged')
  bookshelfBookcaseTabsBy: string = 'status';
  @StorageProp('headerFrosted') headerFrosted: boolean = true;
  /** 书架设置“错落摆放”：关闭后陪伴网格里的书一样大、全部立正。 */
  @StorageLink('bookshelfCompanionStagger') @Watch('onCompanionStaggerChanged')
  bookshelfCompanionStagger: boolean = true;
  /** 书架设置“封面阴影”：关闭后陪伴布局的书不再投下阴影，封面也去掉斜向打光，书脊与压槽保留。 */
  @StorageLink('bookshelfCompanionCoverShadow') @Watch('onCompanionStaggerChanged')
  bookshelfCompanionCoverShadow: boolean = true;
  /**
   * 书架设置（书柜布局）：“书脊显示书名”（键名沿用旧的“书名签”开关）与书名样式、“羊皮纸书封”与纸色来源、“摆件”。
   * 都进分层的 key，改了整架重画。
   */
  @StorageLink('bookshelfBookcaseTitleSlip') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseTitleSlip: boolean = true;
  @StorageLink('bookshelfBookcaseDecor') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseDecor: boolean = true;
  /** 摆出哪几件摆件、各自摆在哪（见 ShelfOrnaments）：改了要重新排书。 */
  @StorageLink('bookshelfBookcaseDecorPieces') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseDecorPieces: string = ShelfOrnaments.ALL;
  @StorageLink('bookshelfBookcaseDecorPlaces') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseDecorPlaces: string = '';
  /** 用户摆件的名单（ShelfCustomOrnamentStore）读进来或改了大小、删了：也要重新排书。 */
  @StorageProp('shelfCustomOrnamentRevision') @Watch('onCompanionStaggerChanged')
  shelfCustomOrnamentRevision: number = 0;
  /** 摆件的互动开关：长按拖动、闹钟走时、点按动效、点收音机开关背景声。 */
  @StorageLink('bookshelfBookcaseDecorDrag') bookshelfBookcaseDecorDrag: boolean = true;
  /** 书柜的“书的摆放”（整齐时都竖放）、“每层留白”、“每层空位”、“没放满的层放书挡”：改了重新排书。 */
  @StorageLink('bookshelfBookcaseTidy') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseTidy: boolean = false;
  @StorageLink('bookshelfBookcaseSlack') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseSlack: string = 'some';
  @StorageLink('bookshelfBookcaseSpacing') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseSpacing: string = 'scatter';
  @StorageLink('bookshelfBookcaseEnds') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseEnds: boolean = true;
  /** 书挡样式（board 同材板挡、metal 拉丝金属、acrylic 磨砂亚克力）：只换画法，不用重新排书。 */
  @StorageLink('bookshelfBookcaseEndStyle') bookshelfBookcaseEndStyle: string = 'board';
  /** 书架设置里“恢复默认摆放”以后变：重新排书。 */
  @StorageProp('shelfCaseArrangeRevision') @Watch('onCompanionStaggerChanged')
  shelfCaseArrangeRevision: number = 0;
  @StorageLink('bookshelfBookcaseDecorClockLive') bookshelfBookcaseDecorClockLive: boolean = true;
  @StorageLink('bookshelfBookcaseDecorEffects') bookshelfBookcaseDecorEffects: boolean = true;
  @StorageLink('bookshelfBookcaseDecorSound') bookshelfBookcaseDecorSound: boolean = true;
  @StorageProp('ambientSoundOn') ambientSoundOn: boolean = false;
  @StorageProp('ambientSoundPreparing') ambientSoundPreparing: boolean = false;
  @StorageProp('ambientSoundStyle') ambientSoundStyle: string = 'rain';
  /**
   * 正被拖着的那件摆件：架上那件先藏起来，页面最上层另画一件跟着手指走（位置是根节点里的 vp），
   * shelfDecoLift 是浮起的程度 0–1，shelfDecoMark 是它会落下的那一层上的落点影子。
   */
  @State shelfDecoDragKind: string = '';
  @State shelfDecoDragPage: string = '';
  @State shelfDecoFlyX: number = 0;
  @State shelfDecoFlyY: number = 0;
  @State shelfDecoLift: number = 0;
  @State shelfDecoMarkX: number = 0;
  @State shelfDecoMarkY: number = 0;
  /**
   * 手动摆放时正被拖着的那件（件 key，见 ShelfCaseArrangeStore）：架上那件藏起来，页面最上层画它的截图跟着手指走；
   * 别的东西按预排的位置平移让位（shelfCaseShifts，改了就加 shelfCaseShiftRevision），层不重建，手势不断。
   * shelfCaseDropGroup 是停够了时间、松手就会放进去的书盒（分组 id），没有为 -1。
   */
  @State shelfCaseDragPiece: string = '';
  @State shelfCaseDragPage: string = '';
  @State shelfCaseFlyX: number = 0;
  @State shelfCaseFlyY: number = 0;
  @State shelfCaseFlyW: number = 0;
  @State shelfCaseFlyH: number = 0;
  @State shelfCaseLift: number = 0;
  @State shelfCaseFlyFade: number = 1;
  @State shelfCaseFlyImage: image.PixelMap | undefined = undefined;
  @State shelfCaseShiftRevision: number = 0;
  @State shelfCaseDropGroup: number = -1;
  /** 长按菜单里改了一本书的摆放：加一，选中态和说明跟着重画。 */
  @State shelfCasePoseRevision: number = 0;
  private shelfCaseShifts: Map<string, ShelfCaseSpot> = new Map<string, ShelfCaseSpot>();
  private shelfCaseDrag: ShelfCaseDrag | null = null;
  private shelfCaseScrollTimer: number = -1;
  /** 刚因长按弹过菜单的时刻：长按后松手系统还会补一次点按，这一下不当点书。 */
  private shelfCaseMenuAt: number = 0;
  /** 刚在书柜里一件东西上长按到点的时刻：外层的空白处长按据此让开。 */
  private shelfPiecePressAt: number = 0;
  /** 相框里现在摆的那张封面（图片地址）；空串是相框自带的风景。只在内存里，重开应用回到风景。 */
  @State shelfFrameCover: string = '';
  /** 收音机旁边的提示气泡：sound 背景声开了（点它换一种）、off 关了、disabled 设置里关着；空串不显示。 */
  @State shelfDecoHint: string = '';
  @State shelfDecoBubble: ShelfHintBubble = new ShelfHintBubble();
  /** 抽出的那本书旁边的“再点一下打开”气泡：给哪本书定的位置，和位置。 */
  @State shelfBookBubbleUrl: string = '';
  /** 抽出的是还没下载的云端书：再点一下是下载（下载好了接着打开）。 */
  @State shelfBookBubbleCloud: boolean = false;
  @State shelfBookBubble: ShelfHintBubble = new ShelfHintBubble();
  /** 这个气泡跟着书架滚到标题栏时淡掉的程度，1 是完整显示（见 scrollShelfCasePulled）。 */
  @State shelfBookBubbleClear: number = 1;
  /** 书柜里文件夹的样式（书架设置“文件夹样式”）：改了整架重画。 */
  @StorageLink('bookshelfBookcaseFolderStyle') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseFolderStyle: string = 'filebox';
  /** 文件夹盒面用不用主题的文件夹图片（书架设置“文件夹使用主题图片”）；关掉一律按主题色。 */
  @StorageLink('bookshelfBookcaseFolderThemeImage') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseFolderThemeImage: boolean = true;
  /** 书架设置的“操作提示”：关掉后上面两个气泡都不出现。 */
  @StorageLink('bookshelfBookcaseHints') bookshelfBookcaseHints: boolean = true;
  private shelfDecoDrag: ShelfOrnamentDrag | null = null;
  private shelfDecoScrollTimer: number = -1;
  private shelfDecoHintTimer: number = -1;
  @StorageLink('bookshelfBookcaseTitleStyle') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseTitleStyle: string = 'slip';
  @StorageLink('bookshelfBookcaseRecordTitle') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseRecordTitle: string = 'bar';
  @StorageLink('bookshelfBookcaseParchment') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseParchment: boolean = false;
  @StorageLink('bookshelfBookcaseParchmentTone') @Watch('onCompanionStaggerChanged')
  bookshelfBookcaseParchmentTone: string = 'cover';
  /** 书脊书名、羊皮纸封面的字体跟随阅读页当前字体；没有自定义字体时为空串，用系统字体。 */
  @StorageProp('readerActiveFontFamily') shelfReaderFontFamily: string = '';
  /** 羊皮纸“跟随封面”的封面主色陆续取到时加一，书脊、封面的纸色跟着重画。 */
  @State shelfParchmentRevision: number = 0;
  private shelfParchmentTimer: number = -1;
  private shelfParchmentListener: () => void = (): void => {
    if (this.shelfParchmentTimer >= 0) return;
    this.shelfParchmentTimer = setTimeout((): void => {
      this.shelfParchmentTimer = -1;
      this.shelfParchmentRevision++;
    }, 120);
  };
  /** 最近在读的那本（羊皮纸书柜里露出丝带书签）：按书架数组认缓存。 */
  private shelfCaseRibbonBooks: Book[] | null = null;
  private shelfCaseRibbonUrl: string = '';
  /** 羊皮纸封面截成的图（给 3D 书贴、给阅读页放大缩回）：是哪本书、按哪套样式截的、文件在哪。 */
  private shelfCaseParchmentBook: string = '';
  private shelfCaseParchmentKey: string = '';
  private shelfCaseParchmentFile: string = '';
  /** 没有封面的书现画的首字封面（给 3D 书贴、给阅读页放大缩回）：是哪本书、按多高的书和哪套样子画的、文件在哪。 */
  private shelfCaseInitialBook: string = '';
  private shelfCaseInitialUnit: number = 0;
  private shelfCaseInitialKey: string = '';
  private shelfCaseInitialFile: string = '';
  /**
   * 套了主题书框的 3D 封面贴图（封面加书框离屏画成一张）：按“原封面文件|书框”记最近几张，抽过的书再抽不用重画。
   * Map 的先后就是用的先后，超出上限删最久没用的那张。
   */
  private shelfCaseFramedFiles: Map<string, string> = new Map<string, string>();
  /** 眼下交给 3D 场景贴着的封面贴图文件（见 shelfCaseFramedTexture 里换新文件名）。 */
  private shelfCase3dCoverInUse: string = '';
  /** 相机这次打开的时刻：刚打开要等一会儿才出第一帧。 */
  private shelfCase3dWokeAt: number = 0;
  /** 封面图的宽高比，按封面文件（或资源）记（见 shelfCaseCoverAspect）。 */
  private shelfCaseCoverAspects: Map<string, number> = new Map<string, number>();
  /** 平面画法抽出的书的投影，按尺寸、进度记（见 shelfCasePulledShape）。 */
  private shelfCasePulledShapes: Map<string, ShelfPulledShape> = new Map<string, ShelfPulledShape>();
  private static readonly SHELF_CASE_FRAMED_KEEP: number = 8;
  /**
   * 书柜里抽出来的那本书：点一下书脊先抽出来露出封面（shelfCasePullTurn 是转出来的角度，逐帧推到 SHELF_CASE_PULL_TURN），
   * 再点一下才打开；点别处、滚动、进多选都放回去。
   */
  @State shelfCasePulledUrl: string = '';
  @State shelfCasePullTurn: number = 0;
  private shelfCasePulledBook: Book | null = null;
  private shelfCasePullAnimator: AnimatorResult | null = null;
  private shelfCasePullSerial: number = 0;
  /**
   * 抽出来的那本用 3D 画（见 ShelfBook3dStage）：shelfCase3dUrl 是 3D 场景当前给哪本书用，为空时（封面贴不上、
   * 场景建不起来）抽出的书退回平面拼面的画法。shift、lift 是抽出到头时 3D 书往右、往上挪的距离（书高为 1）。
   */
  @State @Watch('onShelfCase3dUrlChanged') shelfCase3dUrl: string = '';
  /**
   * 3D 画面常驻在书架页最上层（放进书架列表的某一层里画不出来，真机实测），场景建好后才挂上，不抽书时透明。
   * 位置按抽出那本书的书脊在页面里量到的位置定：以书脊中心为中心。
   */
  @State shelfCase3dReady: boolean = false;
  /**
   * 3D 场景的相机开没开。相机开着时画面组件每一帧都要重画（真机测到每帧占主线程近 4ms，滑书架因此掉帧），
   * 透明、设成不可见、从页面上卸掉都不管用，所以只在要用的那一段开着：贴好封面准备显示、抽出着、开关书衔接；
   * 书放回去一小会儿后关掉。
   */
  @State shelfCase3dLive: boolean = false;
  private shelfCase3dIdleTimer: number = -1;
  @State shelfCase3dBoxX: number = 0;
  @State shelfCase3dBoxY: number = 0;
  @State shelfCase3dBoxW: number = 10;
  @State shelfCase3dBoxH: number = 10;
  /** 3D 画面顶上裁掉的高度：跟着书架滚到标题栏那里时，像架上的书一样从标题栏底下过去（见 scrollShelfCasePulled）。 */
  @State shelfCase3dClipTop: number = 0;
  /** onWillScroll 里已经替抽出的书挪了、列表还没报实际滚了多少的那一段。 */
  private shelfCaseScrollAhead: number = 0;
  /** 下拉刷新把列表往下推了多少、左右滑分类把这一页横挪了多少：都不算列表滚动，抽出的书按每次差多少跟着挪。 */
  private shelfCaseRefreshY: number = 0;
  private shelfCaseSwipeX: number = 0;
  /** 抽出时 3D 画面相对它那一层的位置（见 checkShelfCaseSeat）。 */
  private shelfCaseSeat: number[] = [];
  private shelfCaseSeatTimer: number = -1;
  /** 正在放回去的那一段动画的序号：放回途中又来的“放回去”（滚动时每帧都来）不从头再放。 */
  private shelfCasePutBackSerial: number = -1;
  /** 刚从抽出的样子换回书脊的书、换回的时刻：这几条书脊的封面同步解码，不然换回的那一帧是一条白书脊。 */
  private shelfCaseSpinesBack: string[] = [];
  private shelfCaseSpinesBackAt: number = 0;
  /** 书在滚动途中放回去了：预先抽出的几本等书架停稳再出来。 */
  private shelfCaseRestoreOnStop: boolean = false;
  private shelfCase3d: ShelfBook3dStage = new ShelfBook3dStage();
  private shelfCase3dShift: number = 0;
  /** 3D 书抽出到头时往右挪的距离（vp，往左为负）：接点按的区域要跟着挪，不然点在书上会点到后面的摆件。 */
  @State shelfCase3dShiftVp: number = 0;
  private shelfCase3dLift: number = 0;
  /**
   * 抽出的书把同一层两侧的东西挤开（见 ShelfCasePush）：件 key → 抽出到头时挪多少、第几个被推到。实际挪的距离跟着
   * 抽出进度走、转正时收回（关书时垫在阅读页后面的书架图里它们就在原位），所以开书、关书、各种放回都自然对上。
   * shelfCasePushOut 为 true 时是在往外抽（带一点回弹），放回时没有。平面画法的书自己挪的距离记在 shelfCasePullPlanShift。
   */
  private shelfCasePushes: Map<string, ShelfCasePush> = new Map<string, ShelfCasePush>();
  @State shelfCasePushRevision: number = 0;
  private shelfCasePushOut: boolean = true;
  private shelfCasePullPlanShift: number = 0;
  /** 3D 书抽出到头时占的那一段相对书脊左边的范围（vp），关书转回架上时按它再挤开一次。 */
  private shelfCasePushReach: number[] = [];
  /**
   * 被推到的书轻晃一下：件 key → 晃到最大的角度（度，正往右倒），shelfCaseWobbleDelays 记它晚多久开始晃，
   * shelfCaseWobbleSide 记往哪边倒（转轴在那一侧的书底角）。角度按 shelfCaseSwayClock（从抽出开始的毫秒数）现算，
   * 只有在晃的几本读这个量，逐帧推它时别的件不跟着重画。
   */
  private shelfCaseWobbles: Map<string, number> = new Map<string, number>();
  private shelfCaseWobbleDelays: Map<string, number> = new Map<string, number>();
  private shelfCaseWobbleSide: Map<string, number> = new Map<string, number>();
  @State shelfCaseWobbleRevision: number = 0;
  @State shelfCaseSwayClock: number = -1;
  private shelfCaseSwayAnimator: AnimatorResult | null = null;
  private shelfCaseSpineShot: number = 0;
  private shelfCaseSpineFile: string = '';
  private shelfCaseSpinePlainFile: string = '';
  private shelfCaseCloudFile: string = '';
  private shelfCaseCloudKey: string = '';
  private shelfCasePrep: ShelfCasePrep | null = null;
  private shelfCasePrepChain: Promise<boolean> = Promise.resolve(true);
  private shelfCasePressTimer: number = -1;
  private shelfCasePressX: number = 0;
  private shelfCasePressY: number = 0;
  private shelfCaseSpinePressAt: number = 0;
  /** 贴到 3D 书上的封面是原图的一份拷贝（见 shelfCaseCoverTexture）：原图地址、拷贝的地址。 */
  private shelfCaseCoverSource: string = '';
  private shelfCaseCoverFile: string = '';
  /**
   * 开书、关书与 3D 书的衔接。shelfCaseFace 是“转正”的进度（0 是抽出的样子，1 是封面正对着、立着），阅读页从转正后的
   * 封面放大、缩回到它上面。shelfCase3dBook 等记下场景现在贴的是哪本书、按多大的书脊摆的：开书后书放回架上但场景留着，
   * 关书时直接摆成转正的样子接住阅读页（shelfCaseReturnUrl），再转回架上。shelfCaseFaceUrl 不为空时在转正的位置垫一张
   * 平面封面：回到书架的头几帧 3D 画面可能还没画出来，靠它顶着。
   */
  @State shelfCaseFace: number = 0;
  private shelfCase3dBook: string = '';
  private shelfCase3dLying: boolean = false;
  private shelfCase3dWidth: number = 0;
  private shelfCase3dHeight: number = 0;
  private shelfCaseOpening: boolean = false;
  private shelfCaseStowTimer: number = -1;
  private shelfCaseReturnUrl: string = '';
  private shelfCaseReturnTimer: number = -1;
  @State shelfCaseFaceUrl: string = '';
  /**
   * 转正后打开的平放的书：开书后放回架上时这条书脊先隐着，关书回来再显示。书架被阅读页盖住后不再重画，关书时截的
   * 书架图就是放回时的样子；书脊若在，3D 书立着接住阅读页的那几帧，它两头会从转正的封面后面露出来，同一本书既立着又躺着。
   */
  @State shelfCaseAwayUrl: string = '';
  @State shelfCaseFaceX: number = 0;
  @State shelfCaseFaceY: number = 0;
  @State shelfCaseFaceW: number = 10;
  @State shelfCaseFaceH: number = 10;
  @State shelfCaseHintHidden: boolean = false;
  /**
   * 书是在哪一页（分类页、分组页、隐私书架）抽出来的。3D 画面、提示条挂在整个书架页最上层，不跟着某一页走：
   * 换了页就把书放回去（onShelfCasePageChanged 等），显示条件里也再按这个对一遍，不让它悬在别的页上挡住那里的书。
   */
  @State shelfCasePulledPage: string = '';
  /**
   * 书架设置“预先抽出最近阅读”：书柜里最近读的几本（0–2）一直抽出一半露出封面，点一下就打开。点别的书抽出时
   * 先推回去（shelfCasePrePullShown 为 false），读完回到书架、换页、改设置时再抽出来。几本共用一个抽出角度，
   * 用平面画法（投影按 3D 书算，停的位置一样）：3D 场景只有一个，留给点开抽出的那本。
   */
  @StorageLink('bookshelfBookcasePrePull') @Watch('onShelfCasePrePullSettingChanged') bookshelfBookcasePrePull: number = 0;
  /** 封面标识“未读样式”：dot 时书柜书脊顶上的未读数也换成红点。 */
  @StorageProp('bookshelfUnreadBadgeStyle') shelfUnreadBadgeStyle: string = 'number';
  @State shelfCasePrePullShown: boolean = true;
  @State shelfCasePrePullTurn: number = BookshelfPage.SHELF_CASE_PULL_TURN;
  private shelfCasePrePullAnimator: AnimatorResult | null = null;
  private shelfCasePrePullSerial: number = 0;
  private shelfCasePrePullRows: ShelfCaseRow[] | null = null;
  private shelfCasePrePullKey: string = '';
  private shelfCasePrePullUrlList: string[] = [];
  /**
   * 预先抽出的书同样挤开同一层两侧的书和摆件（见 ShelfCasePushPlanner.planMany）：按页记，层的数组、抽出的书或
   * 书架宽度变了才重算。挪的距离跟着预先抽出的进度走，推回去时一起合拢。
   */
  private shelfCasePrePushPlans: Map<string, ShelfCaseMultiPushPlan> = new Map<string, ShelfCaseMultiPushPlan>();
  private shelfCasePrePushKeys: Map<string, string> = new Map<string, string>();
  private shelfCasePrePushRows: Map<string, ShelfCaseRow[]> = new Map<string, ShelfCaseRow[]>();
  private shelfCasePrePullOut: boolean = true;
  /**
   * 点开抽出来读的书，读完它就是最近阅读时，关书不插回去再抽出来，从转正直接转到抽出的样子停住。一开始转架上这一格就
   * 换成预先抽出的平面画法，停住后不用再换：立着的书由它自己从正对着转开（见 ShelfBookPerspective.pulled 的 face）；
   * 平放的书转的时候带着 90° 的转角，平面矩阵画不准，仍由 3D 书转，平面画法垫在下面、最后一点接上。
   * shelfCaseLanding 为 true 的这一段里，预先抽出的进度（另一本预先抽出的书、两侧让位）跟着转正进度一起走
   * （见 applyShelfCaseStage）。shelfCaseLandUrl 是这本书：书架还没按新的阅读时间刷新，先把它算作最近阅读，刷新完清掉。
   * shelfCaseLandSpan 是封面正对着时比停住的位置多挪的那一截（vp）。
   */
  @State shelfCaseLanding: boolean = false;
  private shelfCaseLandUrl: string = '';
  private shelfCaseLandSpan: number = 0;
  /**
   * 预先抽出（含固定展开）的立着的书，关书也和点开抽出的一样：阅读页缩回正对着的封面，再转到抽出的样子。书架被阅读页
   * 盖住后先把架上这一本转正（shelfCasePreFace 为 1，关书时截的书架图里它才是正的），关书落地后转回 0。只有它自己转，
   * 两侧和别的抽出的书不动。平放的书转的时候平面矩阵画不准，仍是淡入淡出（见 shelfCasePrePulledLanding）。
   * shelfCasePreFaceBlend：打开时阅读页拿的是原封面、架上画的是羊皮纸，落地时仍要淡过去。
   */
  @State shelfCasePreFaceUrl: string = '';
  @State shelfCasePreFace: number = 0;
  private shelfCasePreFaceBlend: boolean = false;
  private shelfCasePreFaceTimer: number = -1;
  private shelfCasePreFaceSerial: number = 0;
  private shelfCasePreFaceAnimator: AnimatorResult | null = null;
  /** 书架设置“分组插画”：主题分组插画做成精装书（hardcover，默认）、不用插画只叠组里的书（stack）或只显示插画（image）。 */
  @StorageLink('bookshelfCompanionThemeFolderMode') @Watch('onCompanionStaggerChanged')
  bookshelfCompanionThemeFolderMode: string = 'hardcover';
  /** 书架设置“有声书展示”：陪伴布局里有声书画成唱片封套（record，默认）或和其他书一样的立体书（book）。 */
  @StorageLink('bookshelfCompanionAudioStyle') @Watch('onCompanionStaggerChanged')
  bookshelfCompanionAudioStyle: string = 'record';
  /** 书架设置“显示书籍边框”：关闭后平铺布局的封面没有描边、投影与底色，透明底的主题封面直接放在书架上。 */
  @StorageLink('bookshelfTileCoverFrame') @Watch('onCompanionStaggerChanged') bookshelfTileCoverFrame: boolean = true;
  /** 书架设置“全部页分组”：平铺布局根视图的分组收成书上方一排（row）、和书混排（mixed）或不放（off）。 */
  @StorageLink('bookshelfTileGroupMode') @Watch('onLastReadPinModeChanged') bookshelfTileGroupMode: string = 'mixed';
  /** 书架设置“阅读小记”：关闭后陪伴布局不显示阅读小记卡片。 */
  @StorageLink('bookshelfCompanionReadingNote') bookshelfCompanionReadingNote: boolean = true;
  /** 书架设置“沉浸书架”：进入书架时按钮行和底栏收起，手指往下滑才出现，往上滑在列表顶部也收起。 */
  @StorageLink('bookshelfImmersive') @Watch('onShelfImmersiveChanged') bookshelfImmersive: boolean = false;
  /** 沉浸时的顶部按钮：pull 只在顶部下拉时出现、几秒后收起；menu 右上角只留一个菜单按钮。 */
  @StorageLink('bookshelfImmersiveButtons') @Watch('onShelfImmersiveButtonsChanged') bookshelfImmersiveButtons: string = 'pull';
  /** 下拉显示时按钮行下方的自动收起倒计时细线：1 为刚出现，缩到 0 时收起。 */
  @State shelfAutoHideProgress: number = 0;
  @State shelfAutoHideLineVisible: boolean = false;
  /** 只留菜单按钮时，滚动中按钮变淡。 */
  @State shelfSoloMenuScrolling: boolean = false;
  /** 只留菜单按钮时的一级菜单。 */
  @State showShelfSoloMenu: boolean = false;
  /** 陪伴布局左上角问候语：time 内置按时段，custom 用户自写两行（可含占位符），off 不显示。 */
  @StorageLink('bookshelfGreetingMode') bookshelfGreetingMode: string = 'time';
  @StorageLink('bookshelfGreetingTitle') bookshelfGreetingTitle: string = '';
  @StorageLink('bookshelfGreetingSubtitle') bookshelfGreetingSubtitle: string = '';
  @StorageLink('bookshelfGreetingSlots') bookshelfGreetingSlots: string = '';
  private greetingSlotsCacheKey: string = '';
  private greetingSlotsCache: ShelfGreetingSlot[] = [];
  @StorageLink('bookshelfCompanionSectionTitle') bookshelfCompanionSectionTitle: string = '';
  @StorageProp('accountDisplayName') accountDisplayName: string = '';
  /** 阅读小记读出的今日时长，问候语 {今日阅读} 直接用。 */
  @StorageProp('shelfTodayReadMs') shelfTodayReadMs: number = 0;
  @StorageLink('bookshelfCoverAlbums') @Watch('onShelfCoverSettingsChanged') bookshelfCoverAlbums: string = '';
  @StorageLink('bookshelfLightCoverAlbumId') @Watch('onShelfCoverSettingsChanged') bookshelfLightCoverAlbumId: string = '';
  @StorageLink('bookshelfDarkCoverAlbumId') @Watch('onShelfCoverSettingsChanged') bookshelfDarkCoverAlbumId: string = '';
  @StorageLink('bookshelfCoverApplyScope') @Watch('onShelfCoverSettingsChanged') bookshelfCoverApplyScope: string = 'all';
  @StorageLink('bookshelfCoverTargetBooks') @Watch('onShelfCoverSettingsChanged') bookshelfCoverTargetBooks: string = '';
  @StorageLink('bookshelfCoverReplaceAlbum') @Watch('onShelfCoverSettingsChanged') bookshelfCoverReplaceAlbum: boolean = false;
  @StorageLink('bookshelfCoverAlbumMix') @Watch('onShelfCoverSettingsChanged') bookshelfCoverAlbumMix: boolean = false;
  @StorageLink('bookshelfCoverFallback') @Watch('onShelfCoverSettingsChanged') bookshelfCoverFallback: string = 'text';
  /** 有封面地址被确认取不到（或又取到了）：重新取图，取不到的书改用兜底封面。 */
  @StorageProp('coverFailureRevision') @Watch('onCoverFailureRevision') coverFailureRevision: number = 0;
  @StorageLink('bookshelfCoverMode') @Watch('onShelfCoverSettingsChanged') bookshelfCoverMode: string = 'sequence';
  @StorageProp('bookshelfDarkCoverDim') bookshelfDarkCoverDim: boolean = false;
  @StorageProp('bookshelfDarkCoverDimLevel') bookshelfDarkCoverDimLevel: number = 20;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageLink('appLightButtonColor') appLightButtonColor: string = '#007DFF';
  @StorageLink('appDarkButtonColor') appDarkButtonColor: string = '#3F8CFF';
  @StorageLink('fullTextCacheCancelNonce') @Watch('onFullTextCacheCancelNonceChanged') fullTextCacheCancelNonce: number = 0;
  @StorageLink('fullTextCacheCancelSignal') @Watch('onFullTextCacheCancelSignalChanged') fullTextCacheCancelSignal: string = '';
  @StorageLink('audioOfflineDownloadRequest') @Watch('onAudioOfflineDownloadRequest') audioOfflineDownloadRequest: string = '';
  @StorageLink('shelfBookCloseAnimationNonce') @Watch('onShelfBookCloseAnimationRequested')
  shelfBookCloseAnimationNonce: number = 0;
  @StorageLink('shelfBookCloseAnimationUrl') shelfBookCloseAnimationUrl: string = '';
  private loadTimer: number = -1;
  private cacheTocLoadToken: number = 0;
  private cacheTocLoadBookUrl: string = '';
  private cacheTocLoadPromise: Promise<boolean> | null = null;
  private cacheDialogOpenedAt: number = 0;
  private fullTextCacheTasks: Map<string, ShelfFullTextCacheTask> = new Map();
  /** 清单按它分进行中/已结束两种排法，要能触发刷新。 */
  @State shelfRefreshRunning: boolean = false;
  /** 上一次书架检查（静默或下拉）结束的时间。 */
  private shelfLastRefreshAt: number = 0;
  private shelfForegroundRefreshTimer: number = -1;
  @StorageProp('appLifecycleForegroundRevision') @Watch('onShelfAppForeground') shelfForegroundRevision: number = 0;
  private fullTextCacheTaskId: number = 0;
  private fullTextCacheCancelRequested: boolean = false;
  private fullTextCacheCancelSeenNonce: number = 0;
  private fullTextCacheNotificationLastAt: number = 0;
  private fullTextCacheBackgroundRunning: boolean = false;
  private fullTextCacheCancelAgent: WantAgent | null = null;
  private fullTextCacheDone: number = 0;
  private fullTextCacheTotal: number = 0;
  private fullTextCacheStatus: string = '';
  private fullTextCacheBookName: string = '';
  private fullTextCacheNotificationSlotReady: boolean = false;
  private fullTextCacheNotificationFailureHintShown: boolean = false;
  private shelfBookRoutePending: boolean = false;
  private shelfBookReturnRefreshTimer: number = -1;
  private shelfScopeSwapTimer: number = -1;
  private shelfScopeFinishTimer: number = -1;
  private shelfScopeSwitchAnimating: boolean = false;
  private privateShelfLayerTimer: number = -1;
  private privateShelfLayerGeneration: number = 0;
  private suppressShelfBookClickUntil: number = 0;
  private pendingShelfSortTimer: number = -1;
  private pendingShelfSortMode: string = '';
  private networkCoverCoordinator: SearchCoordinator | null = null;
  private networkCoverSearchToken: number = 0;
  private shelfLoadSerial: number = 0;
  /** 分组与分类栏类型已从偏好恢复；恢复前的变化不写回，避免覆盖上次的选择。 */
  private shelfStateRestored: boolean = false;
  private shelfCategoryExpandedRestored: boolean = false;
  private localBookIntroMigrationQueue: Book[] = [];
  private localBookIntroMigrationRunning: boolean = false;
  private localBookIntroMigrationGeneration: number = 0;
  private shelfComponentActive: boolean = false;
  private shelfUpdateAcknowledgedAt: Map<string, number> = new Map();
  /** 陪伴布局每本书高矮、侧转、斜靠取值用的种子，按书的地址记（见 shelfBookJitterSeed）。 */
  private shelfJitterSeeds: Map<string, number> = new Map();

  private readonly shelfCoverLocate = (bookUrl: string): ShelfOpeningCover | null => this.locateShelfCover(bookUrl);
  private readonly shelfCoverLookup = (bookUrl: string): ShelfCoverLook | null => this.shelfCoverLook(bookUrl);
  /** 首页根节点整张截图（含标签栏），阅读页放大、缩回时垫在后面；被盖住的页面照样能离屏截图。 */
  private readonly shelfBackdropSnapshot = (): Promise<image.PixelMap> =>
    this.getUIContext().getComponentSnapshot().get('home_root', { scale: 1, waitUntilRenderFinished: true });
  /**
   * 手指按下时提前截的首页图：点开书时多半已经截好，推阅读页前不必再等一次截图。
   * 没点开的（滚动、长按）在松手后不久释放；按下超过 SHELF_OPENING_BACKDROP_FRESH 的也不再用，避免画面已变。
   */
  private shelfOpeningBackdropPending: Promise<image.PixelMap | null> | null = null;
  private shelfOpeningBackdropRequestedAt: number = 0;
  private shelfOpeningBackdropDiscardTimer: number = -1;
  private static readonly SHELF_OPENING_BACKDROP_FRESH: number = 400;
  /** 点开时截图还没回来，最多再等这么久；超时就不垫背景（和以前一样纯色），不让截图拖慢打开。 */
  private static readonly SHELF_OPENING_BACKDROP_WAIT: number = 100;
  /** 阅读页自己缩回后多久刷新书架（首页盖图挡着）。 */
  private static readonly SHELF_RETURN_QUICK_REFRESH: number = 120;
  /** 书柜关书：阅读页落在转正的 3D 书上之后停这么久，再让书转回架上。 */
  private static readonly SHELF_CASE_RETURN_HOLD: number = 140;
  /** 关书停到抽出（展开）的样子：平放的书最后转这么一点时，3D 画面淡成垫在下面的平面画法。 */
  private static readonly SHELF_CASE_LAND_FADE: number = 0.04;
  /** 关书后立着的书从正对着转到抽出的样子用多久。 */
  private static readonly SHELF_CASE_LAND_TURN: number = 340;
  /** 阅读页开始缩回这么久以后（缩回共 500ms，进度已存好）查这本读完停在哪。 */
  private static readonly SHELF_CASE_STAY_CHECK: number = 320;
  /** 点开书这么久以后（阅读页已放大到整屏）再动架上那本。 */
  private static readonly SHELF_CASE_COVERED_DELAY: number = 600;
  /** 刷新通知发出后首页 120ms 揭开盖图，再稍等一点开始挪位。 */
  private static readonly SHELF_REORDER_START_DELAY: number = 150;
  private static readonly SHELF_REORDER_DURATION: number = 450;
  private static readonly SHELF_REORDER_CURTAIN_FADE: number = 220;

  aboutToAppear() {
    this.shelfComponentActive = true;
    ShelfCoverLocator.register(this.shelfCoverLocate, this.shelfBackdropSnapshot, this.shelfCoverLookup);
    ReaderOpenSnapshotStore.prepare(getContext(this)).catch((): void => {});
    ShelfParchmentTones.onChange(this.shelfParchmentListener);
    // 开书时要据此判断关书截图里有没有护眼滤层，先读好。
    ReaderEyeCare.load(getContext(this));
    this.shelfAppliedSearchKeyword = BookshelfPage.normalizeShelfSearchText(this.shelfSearchKeyword);
    this.reloadDisplaySettings();
    // 换主题、切深浅色会重建书架页，当前分组由首页留着：停在分组页里重建时没有“分组变了”的通知，要自己挂上分组页那一层，
    // 不然书架层藏着、分组页又没有，只剩背景。
    this.syncTileGroupLayer();
    if (!ShelfCaseArrangeStore.isLoaded()) {
      ShelfCaseArrangeStore.load(getContext(this)).then((): void => {
        // 手动的先后、各层与每本书的摆放读到以后重排一遍（没摆过时排出来一样，不必重排）。
        if (this.shelfComponentActive && ShelfCaseArrangeStore.isCustomized()) {
          this.reorderShelfForSortMode(this.sortMode);
        }
      });
    }
    this.seedShelfViewportWidth();
    // 转屏时先按窗口变化量改列数，第一帧就按新列数排，不等 onAreaChange 晚一帧再换。
    this.shelfWindowWidthTracker = new WindowWidthTracker(this.getUIContext(), (delta: number): void => {
      this.shelfTileViewportWidth = Math.max(1, this.shelfTileViewportWidth + delta);
    });
    this.shelfWindowWidthTracker.start();
    const snapshot = ShelfPreload.take();
    if (snapshot) {
      // 排序和分类栏展开状态已由预读（或上一个书架页实例）放进 AppStorage。
      this.shelfCategoryExpandedRestored = true;
      this.adoptShelfSnapshot(snapshot);
    } else {
      this.restoreShelfCategoryExpanded();
      this.restoreSortModeAndLoad();
    }
    this.shelfLoadingHintTimer = setTimeout((): void => {
      this.shelfLoadingHintTimer = -1;
      if (this.isLoading) this.shelfLoadingHintVisible = true;
    }, 500);
    ReaderReplaceRuleStore.load(getContext(this)).then((): void => {
      this.shelfTitleRulesRevision++;
    }).catch((error: Error): void => {
      console.warn('书架载入替换净化规则失败:', error);
    });
  }

  onShelfTitleRulesChanged(): void {
    this.shelfTitleRulesRevision++;
  }

  /** 书架上显示的章节名：按替换净化规则处理书源原始章节名，与阅读页一致。 */
  shelfChapterTitle(book: Book, title: string): string {
    const text = (title || '').trim();
    // 读一次 revision，规则载入或改动后重算。
    return this.shelfTitleRulesRevision >= 0 ? ReaderReplaceRuleStore.displayTitle(text, book).trim() : text;
  }

  aboutToDisappear(): void {
    this.shelfComponentActive = false;
    this.stopWlanTransfer();
    this.endShelfDecoDrag(true);
    if (this.shelfDecoHintTimer >= 0) clearTimeout(this.shelfDecoHintTimer);
    this.shelfDecoHintTimer = -1;
    this.putBackShelfCaseBook(false);
    this.clearShelfCaseReturn();
    this.shelfCase3dBook = '';
    this.cancelShelfCasePress();
    this.shelfCasePrep = null;
    this.stopShelfCaseSway();
    if (this.shelfCase3dIdleTimer >= 0) clearTimeout(this.shelfCase3dIdleTimer);
    this.shelfCase3dIdleTimer = -1;
    if (this.shelfCaseSeatTimer >= 0) clearTimeout(this.shelfCaseSeatTimer);
    this.shelfCaseSeatTimer = -1;
    this.shelfCase3d.destroy();
    if (this.shelfCaseSpineFile) {
      fs.unlink(this.shelfCaseSpineFile).catch((): void => {});
      this.shelfCaseSpineFile = '';
    }
    if (this.shelfCaseSpinePlainFile) {
      fs.unlink(this.shelfCaseSpinePlainFile).catch((): void => {});
      this.shelfCaseSpinePlainFile = '';
    }
    if (this.shelfCaseCloudFile) {
      fs.unlink(this.shelfCaseCloudFile).catch((): void => {});
      this.shelfCaseCloudFile = '';
      this.shelfCaseCloudKey = '';
    }
    if (this.shelfCaseCoverFile) {
      fs.unlink(this.shelfCaseCoverFile).catch((): void => {});
      this.shelfCaseCoverFile = '';
      this.shelfCaseCoverSource = '';
    }
    if (this.shelfCaseParchmentFile) {
      fs.unlink(this.shelfCaseParchmentFile).catch((): void => {});
      this.shelfCaseParchmentFile = '';
      this.shelfCaseParchmentBook = '';
      this.shelfCaseParchmentKey = '';
    }
    if (this.shelfCaseInitialFile) {
      fs.unlink(this.shelfCaseInitialFile).catch((): void => {});
      this.shelfCaseInitialFile = '';
      this.shelfCaseInitialBook = '';
      this.shelfCaseInitialKey = '';
    }
    this.shelfCaseFramedFiles.forEach((file: string): void => {
      fs.unlink(file).catch((): void => {});
    });
    this.shelfCaseFramedFiles.clear();
    ShelfParchmentTones.offChange(this.shelfParchmentListener);
    if (this.shelfParchmentTimer >= 0) {
      clearTimeout(this.shelfParchmentTimer);
      this.shelfParchmentTimer = -1;
    }
    this.shelfWindowWidthTracker?.stop();
    this.shelfWindowWidthTracker = null;
    this.batchSwitch?.stop();
    if (this.shelfLoadingHintTimer >= 0) {
      clearTimeout(this.shelfLoadingHintTimer);
      this.shelfLoadingHintTimer = -1;
    }
    this.stopShelfRefreshTicker();
    this.stopShelfAutoHide();
    if (this.shelfSoloDimTimer >= 0) {
      clearTimeout(this.shelfSoloDimTimer);
      this.shelfSoloDimTimer = -1;
    }
    ShelfCoverLocator.unregister(this.shelfCoverLocate);
    this.discardShelfOpeningBackdrop();
    this.cancelTileGroupMotion();
    this.stopShelfCategoryAnimation();
    this.cloudBookOpenRequest++;
    this.cancelShelfBookOpening();
    this.cancelNetworkCoverSearch();
    this.cancelNetworkIntroSearch();
    this.clearShelfScopeTransition();
    this.clearPrivateShelfLayerTimer();
    this.shelfCoverCacheRevision++;
    this.localBookIntroMigrationGeneration++;
    this.localBookIntroMigrationQueue = [];
    this.shelfCoverBookTasks.clear();
    this.pendingShelfCoverUpdates.clear();
    if (this.shelfCoverUpdateTimer >= 0) {
      clearTimeout(this.shelfCoverUpdateTimer);
      this.shelfCoverUpdateTimer = -1;
    }
    if (this.pendingShelfSortTimer >= 0) {
      clearTimeout(this.pendingShelfSortTimer);
      this.pendingShelfSortTimer = -1;
    }
    this.pendingShelfSortMode = '';
    if (this.shelfSearchApplyTimer >= 0) {
      clearTimeout(this.shelfSearchApplyTimer);
      this.shelfSearchApplyTimer = -1;
    }
  }

  /** 换分类、进出隐私书架：抽出来的书直接放回去。 */
  onShelfCasePageChanged(): void {
    this.putBackShelfCaseBook(false);
    this.restoreShelfCasePrePull(true);
  }

  /** 列表布局里分组只是筛选，没有分组页那一层；换到平铺类布局时同一个分组变成分组页，要当场挂上。 */
  onShelfLayoutModeChanged(): void {
    this.syncTileGroupLayer();
    // 常驻分类栏只在书柜里有：进出书柜时分类页要跟着换（按阅读状态分时只有一页）。
    if (this.bookshelfBookcaseTabs) this.onShelfTypeCategorySettingChanged();
  }

  onActiveShelfGroupChanged(): void {
    this.putBackShelfCaseBook(false);
    this.restoreShelfCasePrePull(true);
    // 平铺布局进出分组页时书架底层的分组不变：不作废书架的分类页，不然书架整屏重建，正是开合要省掉的。
    const tileGroupMove = this.isTileLayout() && (this.activeShelfGroupId > 0 || this.tileGroupLayerGroupId > 0);
    this.syncTileGroupLayer();
    this.applyShelfScope(!tileGroupMove);
    // A group switch changes the visible snapshot while the shelf's LazyForEach data sources
    // are retained.  Replacing them here (and forcing a reload) prevents a retained list/grid
    // from continuing to render the books from the previous group.
    this.reloadShelfDataSources(true, !tileGroupMove);
    // 分组页的标题栏不收起，沉浸时底栏另记一份收起量；进分组页先收起，回到书架换回书架的收起量。
    this.tileGroupBarCollapse = this.shelfImmersiveActive() ? CollapsingHeader.DISTANCE : 0;
    this.reportShelfBarCollapse();
    if (this.shelfStateRestored) {
      BookshelfStateStore.saveActiveGroupId(getContext(this), this.activeShelfGroupId).catch((e: Error) => {
        console.warn('保存书架分组状态失败:', e);
      });
    }
  }

  onShelfBookCloseAnimationRequested(): void {
    if (!this.shelfBookCloseAnimationUrl) {
      return;
    }
    this.closeShelfBook(this.shelfBookCloseAnimationUrl);
  }

  async reloadDisplaySettings(): Promise<void> {
    try {
      const settings = await BookshelfDisplaySettingsStore.load(getContext(this));
      this.bookshelfShowTags = settings.showTags;
      this.bookshelfCoverBadges = settings.coverBadges;
      this.bookshelfShowIntro = settings.showIntro;
      this.bookshelfShowFullIntro = settings.showFullIntro;
      this.bookshelfShowProgressBar = settings.showProgressBar;
      this.bookshelfShowLastReadTime = settings.showLastReadTime;
      this.bookshelfShowLastReadChapter = settings.showLastReadChapter;
      this.bookshelfLayoutMode = settings.layoutMode;
      this.bookshelfLastReadLeafMode = settings.lastReadLeafMode;
      this.bookshelfLastReadPinMode = settings.lastReadPinMode;
      this.bookshelfLastReadPinCount = settings.lastReadPinCount;
      this.bookshelfBookOpenAnimation = settings.bookOpenAnimation;
      this.bookshelfTypeCategoryEnabled = settings.typeCategoryEnabled;
      this.bookshelfShowAllTypeTab = settings.showAllTypeTab;
      this.bookshelfCompanionStagger = settings.companionStagger;
      this.bookshelfCompanionCoverShadow = settings.companionCoverShadow;
      this.bookshelfBookcaseTitleSlip = settings.bookcaseTitleSlip;
      this.bookshelfBookcaseDecor = settings.bookcaseDecor;
      this.bookshelfBookcaseDecorPieces = settings.bookcaseDecorPieces;
      this.bookshelfBookcaseDecorPlaces = settings.bookcaseDecorPlaces;
      this.bookshelfBookcaseDecorDrag = settings.bookcaseDecorDrag;
      this.bookshelfBookcaseDecorClockLive = settings.bookcaseDecorClockLive;
      this.bookshelfBookcaseDecorEffects = settings.bookcaseDecorEffects;
      this.bookshelfBookcaseDecorSound = settings.bookcaseDecorSound;
      this.bookshelfBookcaseHints = settings.bookcaseHints;
      this.bookshelfBookcasePrePull = settings.bookcasePrePull;
      this.bookshelfBookcaseHero = settings.bookcaseHero;
      this.bookshelfBookcaseTabs = settings.bookcaseTabs;
      this.bookshelfBookcaseTabsBy = settings.bookcaseTabsBy;
      this.bookshelfBookcaseFolderStyle = settings.bookcaseFolderStyle;
      this.bookshelfBookcaseFolderThemeImage = settings.bookcaseFolderThemeImage;
      // 背景声的设置由 AmbientSound 直接从 AppStorage 读。
      AppStorage.setOrCreate('ambientSoundStyle', settings.ambientSoundStyle);
      AppStorage.setOrCreate('ambientSoundVolume', settings.ambientSoundVolume);
      AppStorage.setOrCreate('ambientSoundDuck', settings.ambientSoundDuck);
      this.bookshelfBookcaseTitleStyle = settings.bookcaseTitleStyle;
      this.bookshelfBookcaseRecordTitle = settings.bookcaseRecordTitle;
      this.bookshelfBookcaseParchment = settings.bookcaseParchment;
      this.bookshelfBookcaseParchmentTone = settings.bookcaseParchmentTone;
      this.bookshelfCompanionThemeFolderMode = settings.companionThemeFolderMode;
      this.bookshelfCompanionAudioStyle = settings.companionAudioStyle;
      this.bookshelfCompanionReadingNote = settings.companionReadingNote;
      this.bookshelfTileCoverFrame = settings.tileCoverFrame;
      this.bookshelfGreetingMode = settings.greetingMode;
      this.bookshelfGreetingTitle = settings.greetingTitle;
      this.bookshelfGreetingSubtitle = settings.greetingSubtitle;
      this.bookshelfGreetingSlots = settings.greetingSlots;
      this.bookshelfCompanionSectionTitle = settings.companionSectionTitle;
      // 记住打开分组只在冷启动时读一次，这里只放进 AppStorage，免得长按改问候语等按内存值保存时把它冲掉。
      AppStorage.setOrCreate('bookshelfRememberGroup', settings.rememberGroup);
      this.bookshelfImmersiveButtons = settings.immersiveButtons;
      this.bookshelfImmersive = settings.immersive;
      // 书架挂载（冷启动）时直接从收起状态开始；书还没读出来时 shelfHeaderCollapseValue 为 0，读出来后首帧就是收起的。
      if (settings.immersive) this.collapseShelfChromeForImmersive(false);
    } catch (e) {
      console.warn('恢复书架显示设置失败:', e);
    }
  }

  onShelfChanged(): void {
    this.scheduleLoadBooks();
  }

  /**
   * 后台整理完一本本地书，目录、章数、阅读位置都换了：只把这一本换成库里的新记录，不整架重读。
   * 不换的话，之后在书架上改这本书（分组、置顶）会把旧的章节位置写回去。关书挪位、分组开合期间稍后再换。
   */
  onLocalParserUpgraded(): void {
    const bookUrl = this.localParserUpgraded.split('\n')[1] || '';
    if (!bookUrl || !this.allBooks.some((item: Book): boolean => item.bookUrl === bookUrl)) return;
    const swap = (): void => {
      if (this.shelfReturnMotionActive || this.tileGroupAnimating || this.shelfReorderCurtain) {
        setTimeout(swap, 1500);
        return;
      }
      AppDatabase.getInstance().getBook(bookUrl).then((fresh: Book | null): void => {
        if (!fresh || !this.allBooks.some((item: Book): boolean => item.bookUrl === bookUrl)) return;
        this.allBooks = this.allBooks.map((item: Book): Book => item.bookUrl === bookUrl ? fresh : item);
        this.applyShelfScope();
        this.reloadShelfDataSources(true);
      }).catch((error: Error): void => console.warn('换上整理后的本地书记录失败:', error));
    };
    swap();
  }

  /** 有离线内容的书：下载过音频，或有手动缓存的正文、漫画。只有封面标识里放了"离线"才查。 */
  refreshOfflineBookUrls(): void {
    if (BookshelfCoverBadgeSettings.location(this.bookshelfCoverBadges, 'offline') < 0) {
      if (this.offlineBookUrls.size > 0) {
        this.offlineBookUrls = new Set<string>();
        this.offlineBookRevision++;
      }
      return;
    }
    AppDatabase.getInstance().getOfflineBookUrls().then((urls: string[]): void => {
      this.offlineBookUrls = new Set<string>(urls);
      this.offlineBookRevision++;
    }).catch((error: Error) => console.warn('读取离线书籍失败:', error));
  }

  hasOfflineContent(book: Book): boolean {
    return this.offlineBookRevision >= 0 && !!book.bookUrl && this.offlineBookUrls.has(book.bookUrl);
  }

  // 置顶开关决定平铺数据源里是否剔除上次阅读的书，切换后立即重建，避免同一本书出现两次或消失。
  onLastReadPinModeChanged(): void {
    this.reloadShelfDataSources(true);
  }

  // 书的高矮、斜靠、分组叠法与投影都跟着“错落摆放”“封面阴影”“分组插画”变；渲染键带上开关值，重建数据源让已有的书和分组按新样式重画。
  onCompanionStaggerChanged(): void {
    this.reloadShelfDataSources(true);
  }

  onShelfTileViewportWidthChanged(): void {
    // 只有陪伴布局的格子与书柜的分层要按新宽度重建；普通平铺重排数据源、重建整架书要半秒多，转屏时旧列数会停在屏上。
    if (this.isCompanionLayout() || this.isBookcaseLayout()) this.reloadShelfDataSources(true);
  }

  /** 陪伴布局的渲染 key 带上书架宽度，宽度变了格子才会重建；其他布局不随宽度重建。 */
  shelfTileWidthKey(): string {
    return this.isCompanionLayout() ? `_vw_${Math.round(this.shelfTileViewportWidth)}` : '';
  }

  /**
   * 书架挂载时先按窗口宽度估一个格子宽度。默认的 360vp 比多数手机窄，冷启动第一屏的书按它建好后，
   * 量到真实宽度前会小一圈；先估准了，量到时多半不变，也就不用重建。
   */
  seedShelfViewportWidth(): void {
    try {
      const ui = this.getUIContext();
      const windowRect = window.findWindow(ui.getWindowName() || '').getWindowProperties().windowRect;
      const width = ui.px2vp(windowRect.width);
      if (width > 0) {
        this.contextViewportWidth = width;
        this.shelfTileViewportWidth = width;
      }
    } catch (_error) {
      // 取不到窗口时沿用默认值，等量到真实宽度再重建。
    }
  }

  onShelfTypeCategorySettingChanged(): void {
    this.applyShelfScope();
    this.reloadShelfDataSources(true);
  }

  onPrivateShelfEnabledChanged(): void {
    if (!this.privateShelfEnabled) this.privateShelfRevealed = false;
    if (!this.privateShelfEnabled && this.shelfScope === 'private') {
      this.setShelfPage(this.shelfTypeTab);
    }
  }

  /** 不清已解析好的封面，只让读封面的地方重算一遍：取不到的那几本换成兜底，其余不闪。 */
  async loadShelfMarkStatuses(): Promise<void> {
    const statuses: Map<string, number> = new Map();
    try {
      const marks = await AppDatabase.getInstance().getAllBookMarks();
      marks.forEach((mark: BookMark) => {
        if (mark.workKey && mark.status !== BookMarkStatus.NONE) statuses.set(mark.workKey, mark.status);
      });
    } catch (e) {
      console.warn('读取书籍标记状态失败:', e);
      return;
    }
    this.shelfMarkStatuses = statuses;
    this.shelfMarkStatusesLoaded = true;
  }

  async onShelfBookMarkRevision(): Promise<void> {
    await this.loadShelfMarkStatuses();
    if ((this.shelfCaseTabsOn() && !this.shelfCaseTabsByType()) ||
      this.shelfFilterKeyList().some((key: string) => BookshelfPage.FILTER_MARK_KEYS.indexOf(key) >= 0)) {
      this.applyShelfScope();
      this.reloadShelfDataSources(true);
      this.refreshShelfCoverCache(this.books);
    }
  }

  shelfBookMarkStatus(book: Book): number {
    const key = BookIdentity.markKeyOf(book);
    return key ? (this.shelfMarkStatuses.get(key) || BookMarkStatus.NONE) : BookMarkStatus.NONE;
  }

  onCoverFailureRevision(): void {
    this.shelfCoverMap = new Map(this.shelfCoverMap);
  }

  onShelfCoverSettingsChanged(): void {
    this.shelfCoverMap = new Map();
    this.shelfCoverRawUrls.clear();
    this.shelfCoverDiskHits.clear();
    this.refreshShelfCoverCache(this.books);
  }

  async loadBooks(forceDataSourceReload: boolean = false): Promise<void> {
    const loadSerial = ++this.shelfLoadSerial;
    // 这次读库已包含此前的全部写入：挂着的延时重读（多半是同一操作 shelfUpdateTime 触发的 onShelfChanged）
    // 再跑一遍只是把整架读库、排序、数据源重建和封面预取重做一次。
    if (this.loadTimer >= 0) {
      clearTimeout(this.loadTimer);
      this.loadTimer = -1;
    }
    // 没经过关书动画回到书架（打开失败、阅读页被换成别的页再返回）时，按住的阅读时间在这里放掉。
    if (!this.shelfReturnMotionActive && Number(router.getLength()) <= 1) {
      BookshelfSortHelper.releaseReadTimes();
      this.shelfCarouselHeldBook = '';
    }
    // Returning from the reader refreshes shelf metadata. Do not cover an already-rendered shelf
    // with the initial loading placeholder; that one-frame replacement is perceived as a flash.
    // 只有第一次读书架用占位；之后书架是空的也照常显示“暂无书籍”，重读时不来回切换。
    const needsInitialPlaceholder = !this.shelfFirstLoadDone;
    let keepPlaceholder = false;
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      await PrivateShelfStore.load(getContext(this));
      if (!this.shelfMarkStatusesLoaded) await this.loadShelfMarkStatuses();
      const readStartedAt = Date.now();
      const storedBooks = await db.getAllBooks();
      const visibleStored = this.shelfRemovingUrls.size === 0 ? storedBooks :
        storedBooks.filter((book: Book) => !this.shelfRemovingUrls.has(book.bookUrl));
      const loadedBooks = SearchExplorePendingBook.filterShelfBooks(visibleStored);
      const loadedGroups = await db.getCustomBookGroups();
      // 在书架首次显示前排好“固定”封面序号；暂时隐藏的网页书源书也算在内，免得开关一次就重新编号。
      await ShelfCoverSlots.sync(getContext(this),
        storedBooks.filter((book: Book) => !SearchExplorePendingBook.isPendingAddToShelf(book)));
      if (loadSerial !== this.shelfLoadSerial) return;
      if (!this.shelfStateRestored) {
        let rememberGroup = false;
        try {
          rememberGroup = (await BookshelfDisplaySettingsStore.load(getContext(this))).rememberGroup;
        } catch (e) {
          console.warn('读取记住打开分组设置失败:', e);
        }
        if (rememberGroup) {
          try {
            this.activeShelfGroupId = await BookshelfStateStore.loadActiveGroupId(getContext(this));
          } catch (e) {
            console.warn('恢复书架分组状态失败:', e);
          }
          try {
            // 在首帧书架出现前恢复，分类页直接停在上次的类型；该类型暂时没书时由 activeShelfTypeTab 回退显示。
            const typeTab = await BookshelfStateStore.loadTypeTab(getContext(this));
            if (BookshelfPage.TYPE_TAB_IDS.indexOf(typeTab) >= 0) this.shelfTypeTab = typeTab;
          } catch (e) {
            console.warn('恢复书架分类状态失败:', e);
          }
        } else {
          // “记住打开分组”关闭：每次冷启动都从书架首页开始（不在分组里、分类停在“全部”或第一个分类）。
          // 同时把记录改成首页，之后再打开开关时不会跳回很久以前的分组；运行期间照常记录。
          this.shelfTypeTab = 'all';
          BookshelfStateStore.saveActiveGroupId(getContext(this), 0).catch((): void => {});
          BookshelfStateStore.saveTypeTab(getContext(this), 'all').catch((): void => {});
        }
        if (loadSerial !== this.shelfLoadSerial) return;
        this.shelfStateRestored = true;
      }
      // A query started before the click can finish during the flight. Keep the shared cover's node stable.
      if (this.shelfBookMotionDelay() > 0) {
        keepPlaceholder = true;
        this.scheduleLoadBooks();
        return;
      }
      this.commitShelfData(loadedBooks, loadedGroups, forceDataSourceReload, false);
      ShelfPreload.remember(storedBooks, loadedGroups, readStartedAt);
      RecentReadCardUpdater.shelfChanged(getContext(this) as common.UIAbilityContext, loadedBooks);
    } catch (e) {
      if (loadSerial === this.shelfLoadSerial) console.error('加载书籍失败:', e);
    } finally {
      if (needsInitialPlaceholder && !keepPlaceholder && loadSerial === this.shelfLoadSerial) {
        this.shelfFirstLoadDone = true;
        this.isLoading = false;
      }
    }
  }

  /**
   * 把一份完整的书架数据换上去。mounting 为 true 表示正在书架页挂载（首页构建途中）：
   * 这时不改首页持有的分组、不向首页汇报底栏，返回 false 说明还有这类事没做，要再照常读一遍。
   */
  private commitShelfData(loadedBooks: Book[], loadedGroups: BookGroup[], forceDataSourceReload: boolean,
    mounting: boolean): boolean {
    // Commit the complete snapshot together. In particular, never expose a new expanded card while the retained
    // LazyForEach data source still contains entries from the previous shelf generation.
    let settled = true;
    this.allBooks = loadedBooks;
    this.shelfGroups = loadedGroups;
    if (this.activeShelfGroupId > 0 && !this.shelfGroups.some((group: BookGroup) => group.groupId === this.activeShelfGroupId)) {
      if (mounting) {
        settled = false;
      } else {
        this.activeShelfGroupId = 0;
      }
    }
    this.applyShelfScope();
    // 只留菜单按钮时标题行高度不变，书读出来后补报一次底栏状态（冷启动时底栏已收起）。
    // 挂载时不用报：reloadDisplaySettings 读完设置会收起并汇报，那时书已经在了。
    if (!mounting && this.shelfImmersiveActive()) this.reportShelfBarCollapse();
    this.reloadShelfDataSources(forceDataSourceReload);
    this.refreshOfflineBookUrls();
    this.refreshShelfCoverCache(this.books);
    this.scheduleLocalBookIntroMigration(loadedBooks);
    this.scheduleColdStartBookshelfRefresh(loadedBooks);
    return settled;
  }

  /** 书架页挂载时用现成的书架数据，第一帧就是书，不经过占位。 */
  private adoptShelfSnapshot(snapshot: ShelfSnapshot): void {
    if (snapshot.startup && snapshot.rememberGroup && snapshot.activeGroupId !== this.activeShelfGroupId) {
      // 回到上次的分组要改首页持有的状态并连带汇报底栏，不能在首页构建途中做，晚一拍和书一起换上。
      setTimeout((): void => {
        if (!this.shelfComponentActive || this.shelfFirstLoadDone) return;
        this.activeShelfGroupId = snapshot.activeGroupId;
        this.applyShelfSnapshot(snapshot, false);
      }, 0);
      return;
    }
    this.applyShelfSnapshot(snapshot, true);
  }

  private applyShelfSnapshot(snapshot: ShelfSnapshot, mounting: boolean): void {
    this.shelfLoadSerial++;
    if (snapshot.startup) {
      if (snapshot.rememberGroup) {
        if (BookshelfPage.TYPE_TAB_IDS.indexOf(snapshot.typeTab) >= 0 && this.shelfTypeTab !== snapshot.typeTab) {
          this.shelfTypeTab = snapshot.typeTab;
        }
      } else {
        // “记住打开分组”关闭：每次冷启动都从书架首页开始，记录也改成首页（同 loadBooks）。
        if (this.shelfTypeTab !== 'all') this.shelfTypeTab = 'all';
        BookshelfStateStore.saveActiveGroupId(getContext(this), 0).catch((): void => {});
        BookshelfStateStore.saveTypeTab(getContext(this), 'all').catch((): void => {});
      }
    }
    this.shelfStateRestored = true;
    const settled = this.commitShelfData(SearchExplorePendingBook.filterShelfBooks(snapshot.storedBooks),
      snapshot.groups, false, mounting);
    this.shelfFirstLoadDone = true;
    this.isLoading = false;
    // 预读的书架不带书籍标记：读进来后把按标记分的（书柜的“已读完”、筛选）重算一次。
    if (!this.shelfMarkStatusesLoaded) this.onShelfBookMarkRevision();
    // 不是刚读出来的（首页重建、从快捷方式开书后才回到书架）只是垫着，随后照常重读。
    if (!snapshot.fresh || !settled) this.scheduleLoadBooks();
  }

  /**
   * 让分类页按新数据重建：各页的列表、平铺数据源在 shelfCategoryPage 里按签名重算，这里只作废签名。
   * force 是旧时书架另有一套整架数据源时用的，现在作废签名本来就会整份替换。
   */
  reloadShelfDataSources(_force: boolean = false, invalidatePages: boolean = true): void {
    if (invalidatePages) this.shelfCategoryRevision++;
  }

  shelfBookMotionDelay(): number {
    return Math.max(0, (AppStorage.get<number>(SHELF_BOOK_MOTION_UNTIL_KEY) || 0) - Date.now());
  }

  scheduleLoadBooks(): void {
    if (this.loadTimer >= 0) {
      clearTimeout(this.loadTimer);
      this.loadTimer = -1;
    }
    // The return timer already reloads the latest database snapshot, including saves made during the flight.
    if (this.shelfBookReturnRefreshTimer >= 0) return;
    this.loadTimer = setTimeout(() => {
      this.loadTimer = -1;
      if (this.shelfBookMotionDelay() > 0 || this.shelfBookReturnRefreshTimer >= 0) {
        if (this.shelfBookReturnRefreshTimer < 0) this.scheduleLoadBooks();
        return;
      }
      this.loadBooks();
    }, Math.max(80, this.shelfBookMotionDelay()));
  }

  scheduleColdStartBookshelfRefresh(loadedBooks: Book[]): void {
    if (bookshelfColdStartRefreshStarted || loadedBooks.length === 0) {
      return;
    }
    bookshelfColdStartRefreshStarted = true;
    // Run once per process after the first local shelf snapshot is visible. The refresh deliberately
    // has no spinner or toast so cold startup remains responsive.
    // 书架设置“自动获取更新”关闭时跳过（只在网页解析开启时显示，关闭网页解析时在线书本就不在书架上）。
    // 目录解析在主线程上，开头几秒和手指在书架上时都不开始，免得和首屏、滑动抢帧。
    setTimeout(async () => {
      await this.waitForShelfIdle();
      if (!this.shelfComponentActive) {
        bookshelfColdStartRefreshStarted = false;
        return;
      }
      try {
        const settings = await BookshelfDisplaySettingsStore.load(getContext(this));
        if (!settings.autoRefresh) {
          console.info('[ShelfRefresh] cold-start silent refresh skipped: auto refresh off');
          return;
        }
      } catch (e) {
        console.warn('[ShelfRefresh] read auto refresh setting failed:', e);
      }
      console.info('[ShelfRefresh] cold-start silent refresh started');
      this.refreshBookshelfToc(true).then(() => {
        console.info('[ShelfRefresh] cold-start silent refresh finished');
      }).catch((e: Error) => {
        console.error('[ShelfRefresh] cold-start silent refresh failed:', e);
      });
    }, SHELF_SILENT_REFRESH_START_DELAY_MS);
  }

  /**
   * 回到前台：冷启动那次检查已经跑过、离上次检查超过 SHELF_FOREGROUND_REFRESH_MS、停在书架这一页（没开着书）时，
   * 再静默检查一次。条件和冷启动那次一样：等几秒、等书架静止、看“自动获取更新”。
   */
  onShelfAppForeground(): void {
    if (!bookshelfColdStartRefreshStarted || this.shelfLastRefreshAt <= 0) return;
    if (this.shelfForegroundRefreshTimer >= 0 || this.shelfRefreshRunning) return;
    if (Date.now() - this.shelfLastRefreshAt < SHELF_FOREGROUND_REFRESH_MS) return;
    this.shelfForegroundRefreshTimer = setTimeout(async (): Promise<void> => {
      await this.waitForShelfIdle();
      this.shelfForegroundRefreshTimer = -1;
      if (!this.shelfComponentActive || this.shelfRefreshRunning || Number(router.getLength()) > 1) return;
      if (Date.now() - this.shelfLastRefreshAt < SHELF_FOREGROUND_REFRESH_MS) return;
      try {
        const settings = await BookshelfDisplaySettingsStore.load(getContext(this));
        if (!settings.autoRefresh) return;
      } catch (e) {
        console.warn('[ShelfRefresh] read auto refresh setting failed:', e);
      }
      console.info('[ShelfRefresh] foreground silent refresh started');
      this.refreshBookshelfToc(true).catch((e: Error) => {
        console.error('[ShelfRefresh] foreground silent refresh failed:', e);
      });
    }, SHELF_SILENT_REFRESH_START_DELAY_MS);
  }

  /** 书架静止（没在触摸、滚动停下满 SHELF_SILENT_REFRESH_IDLE_MS）时返回；书架页卸载时也立即返回。 */
  async waitForShelfIdle(): Promise<void> {
    while (this.shelfComponentActive) {
      const quietFor = Date.now() - this.shelfLastInteractionAt;
      if (!this.shelfContentTouching && quietFor >= SHELF_SILENT_REFRESH_IDLE_MS) return;
      const wait = this.shelfContentTouching ? 300 : Math.max(100, SHELF_SILENT_REFRESH_IDLE_MS - quietFor);
      await new Promise<void>((resolve: () => void) => setTimeout(resolve, wait));
    }
  }

  async deleteBook(book: Book) {
    // 消散动画与删库同时进行；封面缓存等动画播完再清，否则封面会先变回占位图。
    const dissolve = this.dissolveShelfBooks([book]);
    try {
      const db = AppDatabase.getInstance();
      CloudAutoSync.onBookRemoved(getContext(this), book).catch(() => undefined);
      SourceShelfEvents.removed(book);
      // 删库在前：删书前票夹要从本地书文件里留一份封面。
      await db.deleteBook(book.bookUrl, 'bookshelf_user_delete');
      LocalBookService.deleteLocalBookFiles(getContext(this), book).catch(() => undefined);
      await dissolve;
      this.commitShelfBookRemoval([book.bookUrl]);
      this.deleteBookCoverCache(book);
      HdsFeedback.showToast(`已删除《${book.name}》`);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      await this.loadBooks();
    } catch (e) {
      console.error('删除书籍失败:', e);
      this.shelfDissolvingUrls = this.shelfDissolvingUrls.filter((url: string) => url !== book.bookUrl);
      HdsFeedback.showToast('删除失败');
    }
  }

  isShelfBookDissolving(bookUrl: string): boolean {
    return this.shelfDissolvingUrls.length > 0 && this.shelfDissolvingUrls.indexOf(bookUrl) >= 0;
  }

  shelfDissolveScale(bookUrl: string): number {
    return this.isShelfBookDissolving(bookUrl) ? 0.9 : 1;
  }

  shelfCardElementId(book: Book, scope: string): string {
    return `shelf_book_card_${scope}${encodeURIComponent(book.bookUrl)}`;
  }

  /**
   * 当前分类页上这本书看得见的那张卡片（相对书架根节点，vp）。先找继续阅读卡片里的封面，再找格子或列表行；
   * 滚出屏幕、只在相邻分类页里的不算，这些书不播粒子，直接随列表一起删掉。
   */
  locateShelfDissolveTarget(book: Book, pageKey: string): DeleteParticleBurst | undefined {
    const viewportWidth = this.contextViewportWidth;
    const viewportHeight = this.contextViewportHeight;
    // 书柜的大书只是另摆的一份，先找架上那本。
    const order: boolean[] = this.isBookcaseLayout() ? [false, true] : [true, false];
    for (const latest of order) {
      const scope = this.shelfCoverScope(pageKey, latest);
      const coverId = this.shelfCoverElementId(book, scope);
      const bounds = (latest ? undefined : this.measureTileGroupRect(this.shelfCardElementId(book, scope))) ||
        this.measureTileGroupRect(coverId);
      if (!bounds || bounds.width < 4 || bounds.height < 4) continue;
      if (viewportWidth > 0 && (bounds.x + bounds.width <= 0 || bounds.x >= viewportWidth)) continue;
      if (viewportHeight > 0 && (bounds.y + bounds.height <= 0 || bounds.y >= viewportHeight)) continue;
      const burst = new DeleteParticleBurst();
      burst.x = bounds.x;
      burst.y = bounds.y;
      burst.width = bounds.width;
      burst.height = bounds.height;
      burst.coverId = coverId;
      return burst;
    }
    return undefined;
  }

  /** 让这些书的卡片散成颗粒，等卡片淡出完再返回；看不见的书不等。 */
  async dissolveShelfBooks(books: Book[]): Promise<void> {
    if (books.length === 0) return;
    const pageKey = this.shelfPageKey();
    const targets: DeleteParticleBurst[] = [];
    for (const book of books) {
      if (targets.length >= 16) break;
      const target = this.locateShelfDissolveTarget(book, pageKey);
      if (target) targets.push(target);
    }
    const urls = books.map((book: Book) => book.bookUrl);
    if (targets.length === 0) {
      this.shelfDissolvingUrls = [...this.shelfDissolvingUrls, ...urls];
      return;
    }
    const ui = this.getUIContext();
    const fallback = this.appDarkMode ? ['#C8CCD2', '#8A9099', '#5F6670'] : ['#5F6670', '#9AA0A6', '#C4C8CE'];
    const colors = await Promise.all(targets.map((target: DeleteParticleBurst) =>
      DeleteParticles.pickColors(ui, target.coverId, fallback)));
    const ids: number[] = [];
    targets.forEach((target: DeleteParticleBurst, index: number) => {
      target.id = DeleteParticles.newId();
      target.colors = colors[index];
      target.count = DeleteParticles.particleCount(target.width, target.height, targets.length);
      ids.push(target.id);
    });
    this.shelfDissolveBursts = [...this.shelfDissolveBursts, ...targets];
    this.getUIContext().animateTo({ duration: DeleteParticles.FADE_MS, curve: Curve.EaseIn }, () => {
      this.shelfDissolvingUrls = [...this.shelfDissolvingUrls, ...urls];
    });
    setTimeout(() => {
      this.shelfDissolveBursts = this.shelfDissolveBursts.filter((burst: DeleteParticleBurst) => ids.indexOf(burst.id) < 0);
    }, DeleteParticles.LAYER_MS);
    await sleepMs(DeleteParticles.FADE_MS);
  }

  /** 消散完的书先从内存里拿掉并让其余卡片补位，库里的最新数据随后由 loadBooks 补齐。 */
  commitShelfBookRemoval(urls: string[]): void {
    this.getUIContext().animateTo({ duration: 320, curve: Curve.FastOutSlowIn }, () => {
      this.allBooks = this.allBooks.filter((book: Book) => urls.indexOf(book.bookUrl) < 0);
      this.applyShelfScope();
      this.reloadShelfDataSources();
    });
    // 被拿掉的格子在补位动画里还会播一段系统默认的消失转场，期间节点仍在画；消散状态要等这段结束再清，
    // 否则透明度先回到 1，已经散掉的封面会重新露出来再淡出。
    setTimeout(() => {
      this.shelfDissolvingUrls = this.shelfDissolvingUrls.filter((url: string) => urls.indexOf(url) < 0);
    }, 600);
  }

  showDeleteConfirm(book: Book) {
    this.pendingDeleteBook = book;
    this.openDeleteBookDialog();
  }

  showBookActions(book: Book, event?: GestureEvent): void {
    this.captureContextMenuAnchor(event);
    this.pendingActionBook = book;
    this.bookActionCoverExpanded = false;
    this.bookActionPoseOpen = false;
    this.pendingActionHasMark = false;
    this.showActionDialog = true;
    BookMarkService.markOf(book).then((mark: BookMark | null): void => {
      if (this.pendingActionBook === book) this.pendingActionHasMark = mark !== null;
    }).catch((error: Error): void => console.warn('读取书籍标记失败:', error.message));
  }

  /** 长按菜单“添加标记/编辑标记”：和详情页同一个标记面板，草稿准备好再升起（面板只在打开时读一次初值）。 */
  async openShelfBookMarkSheet(book: Book): Promise<void> {
    if (this.bookMarkSheetOpening || this.showBookMarkSheet) return;
    if (!BookMarkService.keyOf(book)) {
      HdsFeedback.showToast('这本书缺少书名，无法标记');
      return;
    }
    this.bookMarkSheetOpening = true;
    try {
      const existing = await BookMarkService.markOf(book);
      this.bookMarkKnownTags = await BookMarkService.knownTags();
      this.bookMarkDraft = await BookMarkService.prepareDraft(book, existing);
      this.bookMarkExisting = existing !== null;
      this.bookMarkCoverBookUrl = book.bookUrl;
      this.bookMarkCoverOrigin = book.origin;
      this.bookMarkSheetFocused = false;
      this.showBookMarkSheet = true;
    } catch (error) {
      console.warn('准备标记面板失败:', error);
      HdsFeedback.showToast('打开标记失败');
    } finally {
      this.bookMarkSheetOpening = false;
    }
  }

  async saveShelfBookMark(draft: BookMark): Promise<void> {
    try {
      const wasRead = this.bookMarkExisting && this.bookMarkDraft.status === BookMarkStatus.READ;
      const saved = await BookMarkService.save(draft);
      if (saved && !wasRead && saved.status === BookMarkStatus.READ) {
        // 书架上不放出票动画（会被底栏压住），票照常收进票夹。
        const context = getContext(this);
        await TicketAlbumStore.load(context);
        const ticket = await ReadingTicketLoader.loadOne(context, saved);
        HdsFeedback.showToast(ticket && ticket.number > 0 ?
          `标记已保存 · 第 ${ticket.number} 张票已收进票夹` : '标记已保存');
      } else if (saved) {
        HdsFeedback.showToast('标记已保存');
      } else if (this.bookMarkExisting) {
        HdsFeedback.showToast('已删除标记');
      }
    } catch (error) {
      console.error('保存书籍标记失败:', error);
      HdsFeedback.showToast('保存失败，请重试');
    }
  }

  async deleteShelfBookMark(): Promise<void> {
    try {
      await BookMarkService.remove(this.bookMarkDraft.workKey);
      HdsFeedback.showToast('已删除标记');
    } catch (error) {
      console.error('删除书籍标记失败:', error);
      HdsFeedback.showToast('删除失败，请重试');
    }
  }

  @Builder
  shelfBookMarkSheet() {
    BookMarkSheet({
      initial: this.bookMarkDraft,
      knownCategories: this.bookMarkKnownTags,
      existing: this.bookMarkExisting,
      coverBookUrl: this.bookMarkCoverBookUrl,
      coverOrigin: this.bookMarkCoverOrigin,
      onSave: (mark: BookMark): void => {
        this.saveShelfBookMark(mark);
      },
      onDelete: (): void => {
        this.deleteShelfBookMark();
      },
      onClose: (): void => {
        this.showBookMarkSheet = false;
      },
      onFocusModeChange: (focused: boolean): void => {
        this.bookMarkSheetFocused = focused;
      }
    })
  }

  /** 与详情页一致：写短评时拉到最高档，RESIZE_ONLY 让面板让出键盘。 */
  shelfBookMarkSheetOptions(): SheetOptions {
    const options: SheetOptions = {
      detents: ['78%', SheetSize.LARGE],
      detentSelection: this.bookMarkSheetFocused ? SheetSize.LARGE : '78%',
      keyboardAvoidMode: SheetKeyboardAvoidMode.RESIZE_ONLY,
      dragBar: true,
      showClose: false,
      backgroundColor: Color.Transparent,
      blurStyle: BlurStyle.NONE,
      borderWidth: 0,
      radius: { topLeft: 28, topRight: 28, bottomLeft: 28, bottomRight: 28 },
      shadow: { radius: 0, color: Color.Transparent },
      onDisappear: () => {
        this.showBookMarkSheet = false;
        this.bookMarkSheetFocused = false;
      }
    };
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, options,
      this.appDarkMode, this.accentColor());
  }

  async saveLocalBookSource(book: Book): Promise<void> {
    try {
      const savedUri = await LocalBookService.exportSourceFile(getContext(this), book);
      if (savedUri) {
        HdsFeedback.showToast(`已保存《${book.name}》源文件`);
      }
    } catch (e) {
      console.error('保存本地书籍源文件失败:', e);
      HdsFeedback.showToast(`保存失败：${e instanceof Error ? e.message : String(e)}`);
    }
  }

  async toggleBookPinned(book: Book): Promise<void> {
    const nextPinned = !book.isPinned;
    const modifiedTime = Date.now();
    try {
      await AppDatabase.getInstance().setBookPinned(book.bookUrl, nextPinned, modifiedTime);
      book.isPinned = nextPinned;
      book.shelfModifiedTime = modifiedTime;
      this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === book.bookUrl ? book : item);
      this.applyShelfScope();
      this.reloadShelfDataSources(true);
      HdsFeedback.showToast(nextPinned ? `已置顶《${book.name}》` : `已取消置顶《${book.name}》`);
    } catch (e) {
      console.error('更新书籍置顶状态失败:', e);
      HdsFeedback.showToast(nextPinned ? '置顶失败' : '取消置顶失败');
    }
  }

  async toggleBookPrivate(book: Book): Promise<void> {
    const nextPrivate = !book.isPrivate;
    try {
      await AppDatabase.getInstance().setBookPrivate(book.bookUrl, nextPrivate);
      book.isPrivate = nextPrivate;
      this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === book.bookUrl ? book : item);
      this.applyShelfScope();
      this.reloadShelfDataSources(true);
      // 桌面“最近阅读”卡片不应再展示刚移入隐私书架的书。
      RecentReadCardUpdater.reload(getContext(this) as common.UIAbilityContext).catch((e: Error) => {
        console.warn('刷新最近阅读卡片失败:', e);
      });
      HdsFeedback.showToast(nextPrivate ? `已将《${book.name}》移入隐私书架` : `已将《${book.name}》移出隐私书架`);
    } catch (e) {
      console.error('更新书籍隐私状态失败:', e);
      HdsFeedback.showToast(nextPrivate ? '标记为隐私失败' : '取消隐私失败');
    }
  }

  private async restoreShelfCategoryExpanded(): Promise<void> {
    try {
      // 当前值来自旧版 PersistentStorage，偏好里还没有时沿用它。
      const expanded = await BookshelfStateStore.loadCategoryExpanded(getContext(this), this.shelfCategoryExpanded);
      // 读偏好期间用户已经手动展开/收起过时，以手动操作为准。
      if (this.shelfComponentActive && !this.shelfCategoryExpandedRestored) this.shelfCategoryExpanded = expanded;
    } catch (e) {
      console.warn('恢复书架分类栏展开状态失败:', e);
    } finally {
      this.shelfCategoryExpandedRestored = true;
    }
  }

  private async restoreSortModeAndLoad(): Promise<void> {
    try {
      // Use the current AppStorage value as a migration fallback for installations that
      // previously relied only on PersistentStorage before the explicit Preferences key existed.
      const storageMode = AppStorage.get<string>('bookshelfSortMode');
      const fallbackMode = BookshelfStateStore.normalizeSortMode(storageMode || this.sortMode);
      const mode = await BookshelfStateStore.loadSortMode(getContext(this), fallbackMode);
      if (this.shelfComponentActive) {
        this.sortMode = mode;
      }
    } catch (e) {
      console.warn('恢复书架排序设置失败:', e);
    } finally {
      if (this.shelfComponentActive) {
        this.scheduleLoadBooks();
      }
    }
  }

  scheduleLocalBookIntroMigration(books: Book[]): void {
    this.localBookIntroMigrationQueue = books.filter((book: Book) =>
      LocalBookService.isLocalBook(book) &&
      (book.getVariable('localContentIntroVersion') !== '6' || !book.intro.trim()));
    if (!this.shelfComponentActive || this.localBookIntroMigrationQueue.length === 0 ||
      this.localBookIntroMigrationRunning) return;
    const generation = ++this.localBookIntroMigrationGeneration;
    this.localBookIntroMigrationRunning = true;
    setTimeout(() => this.runLocalBookIntroMigration(generation), 120);
  }

  async runLocalBookIntroMigration(generation: number): Promise<void> {
    try {
      while (generation === this.localBookIntroMigrationGeneration &&
        this.localBookIntroMigrationQueue.length > 0) {
        const book = this.localBookIntroMigrationQueue.shift();
        if (!book) break;
        try {
          const changed = await LocalBookService.ensureContentIntro(book);
          if (changed && generation === this.localBookIntroMigrationGeneration) {
            this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === book.bookUrl ? book : item);
            this.applyShelfScope();
          }
        } catch (e) {
          console.warn('后台生成本地书籍简介失败:', book.name, e);
        }
        // Keep migrations behind user input and list animation work.
        await new Promise<void>((resolve: () => void) => setTimeout(() => resolve(), 16));
      }
    } finally {
      this.localBookIntroMigrationRunning = false;
      if (this.shelfComponentActive && this.localBookIntroMigrationQueue.length > 0) {
        this.scheduleLocalBookIntroMigration(this.localBookIntroMigrationQueue);
      }
    }
  }

  closeBookActions(): void {
    this.showActionDialog = false;
    this.pendingActionBook = null;
    this.bookActionCoverExpanded = false;
    this.bookActionPoseOpen = false;
  }

  openShelfBookDetail(book: Book): void {
    router.pushUrl({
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
        promptAddToShelfOnBack: 'false'
      }
    });
  }

  openShelfChangeSource(book: Book): void {
    if (!book.name.trim() || LocalBookService.isLocalBook(book)) {
      HdsFeedback.showToast('当前书籍不支持换源');
      return;
    }
    this.shelfChangeSourceTarget = book;
    this.showShelfChangeSourceDialog = true;
  }

  async openNetworkCoverPicker(book: Book): Promise<void> {
    const keyword = (book.name || '').trim();
    if (!keyword) {
      HdsFeedback.showToast('书名为空，无法搜索封面');
      return;
    }
    this.cancelNetworkCoverSearch();
    this.networkCoverTargetBook = book;
    this.networkCoverCandidates = [];
    this.networkCoverSearching = true;
    this.networkCoverStatus = '正在从启用的书源中搜索...';
    this.showNetworkCoverDialog = true;
    const token = this.networkCoverSearchToken;
    const coordinator = new SearchCoordinator(SearchExploreSettingsStore.getSearchConcurrency());
    this.networkCoverCoordinator = coordinator;
    try {
      await AppDatabase.getInstance().initWithContext(getContext(this));
      const results = await coordinator.search(keyword, (progress: SearchProgress) => {
        if (token !== this.networkCoverSearchToken || this.networkCoverCoordinator !== coordinator) return;
        const incoming = progress.finished ? progress.results : (progress.deltaResults || []);
        if (incoming.length > 0) {
          this.appendNetworkCoverCandidates(incoming);
        }
        this.networkCoverStatus = progress.finished ?
          `搜索完成，找到 ${this.networkCoverCandidates.length} 个可选封面` :
          `${progress.status}，可选封面 ${this.networkCoverCandidates.length} 个`;
        if (progress.finished) this.networkCoverSearching = false;
      }, {
        exactMatch: true,
        exactMatchAuthor: false
      });
      if (token !== this.networkCoverSearchToken || this.networkCoverCoordinator !== coordinator) return;
      this.appendNetworkCoverCandidates(results);
      this.networkCoverSearching = false;
      this.networkCoverStatus = this.networkCoverCandidates.length > 0 ?
        `搜索完成，找到 ${this.networkCoverCandidates.length} 个可选封面` : '搜索完成，未找到带封面的书籍';
    } catch (e) {
      if (token !== this.networkCoverSearchToken) return;
      console.error('搜索网络封面失败:', e);
      this.networkCoverSearching = false;
      this.networkCoverStatus = '搜索网络封面失败，请稍后重试';
    } finally {
      if (token === this.networkCoverSearchToken && this.networkCoverCoordinator === coordinator) {
        this.networkCoverCoordinator = null;
      }
    }
  }

  appendNetworkCoverCandidates(results: SearchBook[]): void {
    const merged = this.networkCoverCandidates.slice();
    const coverUrls = new Set<string>(merged.map((item: SearchBook) => item.coverUrl));
    for (const result of results) {
      const coverUrl = (result.coverUrl || '').trim();
      if (!/^https?:\/\//i.test(coverUrl) || coverUrls.has(coverUrl)) continue;
      result.coverUrl = coverUrl;
      merged.push(result);
      coverUrls.add(coverUrl);
      if (merged.length >= 90) break;
    }
    this.networkCoverCandidates = merged;
  }

  async applyNetworkCover(candidate: SearchBook): Promise<void> {
    const target = this.networkCoverTargetBook;
    const coverUrl = (candidate.coverUrl || '').trim();
    if (!target || !coverUrl) return;
    try {
      const db = AppDatabase.getInstance();
      const current = await db.getBook(target.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        this.closeNetworkCoverPicker();
        return;
      }
      const previousCover = current.customCoverUrl;
      current.customCoverUrl = coverUrl;
      await db.updateBook(current);
      this.removeLocalBookCoverFile(previousCover, coverUrl);
      this.applyShelfBookCoverState(current);
      this.closeNetworkCoverPicker();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('网络封面已启用');
    } catch (e) {
      console.error('应用网络封面失败:', e);
      HdsFeedback.showToast('应用网络封面失败');
    }
  }

  async restoreDefaultBookCover(book: Book): Promise<void> {
    if (!book.customCoverUrl) return;
    try {
      const db = AppDatabase.getInstance();
      const current = await db.getBook(book.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        return;
      }
      const previousCover = current.customCoverUrl;
      current.customCoverUrl = '';
      await db.updateBook(current);
      this.removeLocalBookCoverFile(previousCover, '');
      this.applyShelfBookCoverState(current);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('已恢复默认封面');
    } catch (e) {
      console.error('恢复默认封面失败:', e);
      HdsFeedback.showToast('恢复默认封面失败');
    }
  }

  /**
   * 获取网络简介：和网络封面一样按书名精确搜启用的书源，搜索结果自带的简介按内容合并成候选。
   * mode 为 fill 时从“编辑书籍信息”进来，选中的简介填回编辑框，关面板后重新打开编辑弹窗。
   */
  async openNetworkIntroPicker(book: Book, mode: string = 'apply', name: string = '', author: string = ''): Promise<void> {
    const keyword = (name || book.name || '').trim();
    if (!keyword) {
      HdsFeedback.showToast('书名为空，无法搜索简介');
      if (mode === 'fill') this.resumeEditBookInfoDialog();
      return;
    }
    const wantedAuthor = mode === 'fill' ? author : book.author;
    this.cancelNetworkIntroSearch();
    this.networkIntroMode = mode;
    this.networkIntroTargetBook = book;
    this.networkIntroCandidates = [];
    this.networkIntroSeen.clear();
    this.networkIntroExpandedKey = '';
    this.networkIntroFetchingKey = '';
    this.networkIntroUseCover = false;
    this.networkIntroSearching = true;
    this.networkIntroStatus = '正在从启用的书源中搜索...';
    this.showNetworkIntroSheet = true;
    const token = this.networkIntroSearchToken;
    const coordinator = new SearchCoordinator(SearchExploreSettingsStore.getSearchConcurrency());
    this.networkIntroCoordinator = coordinator;
    try {
      await AppDatabase.getInstance().initWithContext(getContext(this));
      const results = await coordinator.search(keyword, (progress: SearchProgress) => {
        if (token !== this.networkIntroSearchToken || this.networkIntroCoordinator !== coordinator) return;
        const incoming = progress.finished ? progress.results : (progress.deltaResults || []);
        if (incoming.length > 0) this.appendNetworkIntroCandidates(incoming, wantedAuthor);
        this.networkIntroStatus = progress.finished ? this.networkIntroDoneStatus() :
          `${progress.status}，找到 ${this.networkIntroCandidates.length} 段简介`;
        if (progress.finished) this.networkIntroSearching = false;
      }, {
        exactMatch: true,
        exactMatchAuthor: false
      });
      if (token !== this.networkIntroSearchToken || this.networkIntroCoordinator !== coordinator) return;
      this.appendNetworkIntroCandidates(results, wantedAuthor);
      this.networkIntroSearching = false;
      this.networkIntroStatus = this.networkIntroDoneStatus();
    } catch (e) {
      if (token !== this.networkIntroSearchToken) return;
      console.error('搜索网络简介失败:', e);
      this.networkIntroSearching = false;
      this.networkIntroStatus = '搜索网络简介失败，请稍后重试';
    } finally {
      if (token === this.networkIntroSearchToken && this.networkIntroCoordinator === coordinator) {
        this.networkIntroCoordinator = null;
      }
    }
  }

  networkIntroDoneStatus(): string {
    return this.networkIntroCandidates.length > 0 ?
      `搜索完成，找到 ${this.networkIntroCandidates.length} 段简介` : '搜索完成，没有找到带简介的同名书';
  }

  /** 进度回调和最终结果会给出同一批书，按书源+地址去重，免得“另 N 个书源相同”算重。 */
  appendNetworkIntroCandidates(results: SearchBook[], author: string): void {
    const fresh: SearchBook[] = [];
    for (const result of results) {
      const id = `${result.origin}\n${result.bookUrl}`;
      if (this.networkIntroSeen.has(id)) continue;
      this.networkIntroSeen.add(id);
      fresh.push(result);
    }
    if (fresh.length === 0) return;
    this.networkIntroCandidates = NetworkIntroSearch.merge(this.networkIntroCandidates, fresh, author);
  }

  /** 点开一段简介；搜索列表里的看着被截短了，就去这个书源的详情页取完整的。 */
  async expandNetworkIntro(candidate: NetworkIntroCandidate): Promise<void> {
    if (this.networkIntroExpandedKey === candidate.key) return;
    this.networkIntroExpandedKey = candidate.key;
    this.networkIntroUseCover = false;
    if (candidate.completed || !NetworkIntroSearch.looksTruncated(candidate.intro)) return;
    const token = this.networkIntroSearchToken;
    this.networkIntroFetchingKey = candidate.key;
    let full = '';
    try {
      full = await NetworkIntroSearch.fetchFullIntro(candidate);
    } catch (e) {
      console.warn('读取完整简介失败:', e);
    }
    if (token !== this.networkIntroSearchToken) return;
    if (this.networkIntroFetchingKey === candidate.key) this.networkIntroFetchingKey = '';
    this.networkIntroCandidates = this.networkIntroCandidates.map((item: NetworkIntroCandidate): NetworkIntroCandidate => {
      if (item.key !== candidate.key) return item;
      const next = NetworkIntroSearch.copy(item);
      next.completed = true;
      if (full) next.intro = full;
      return next;
    });
  }

  networkIntroHasCover(candidate: NetworkIntroCandidate): boolean {
    return /^https?:\/\//i.test((candidate.book.coverUrl || '').trim());
  }

  async applyNetworkIntro(candidate: NetworkIntroCandidate): Promise<void> {
    const target = this.networkIntroTargetBook;
    const intro = candidate.intro;
    const sourceName = (candidate.book.originName || '').trim();
    if (!target || !intro || this.networkIntroFetchingKey === candidate.key) return;
    if (this.networkIntroMode === 'fill') {
      this.editingBookIntro = intro;
      this.editingIntroFilledText = intro;
      this.editingIntroFilledSource = sourceName;
      this.closeNetworkIntroPicker();
      return;
    }
    const coverUrl = this.networkIntroUseCover && this.networkIntroHasCover(candidate) ?
      (candidate.book.coverUrl || '').trim() : '';
    try {
      const db = AppDatabase.getInstance();
      const current = await db.getBook(target.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        this.closeNetworkIntroPicker();
        return;
      }
      current.customIntro = intro;
      current.putVariable(CUSTOM_INTRO_SOURCE_KEY, sourceName);
      const previousCover = current.customCoverUrl;
      if (coverUrl) current.customCoverUrl = coverUrl;
      await db.updateBook(current);
      if (coverUrl) {
        this.removeLocalBookCoverFile(previousCover, coverUrl);
        this.applyShelfBookCoverState(current);
      } else {
        this.allBooks = this.allBooks.map((book: Book) => book.bookUrl === current.bookUrl ? current : book);
        this.applyShelfScope();
      }
      this.closeNetworkIntroPicker();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast(coverUrl ? '简介和封面已更新' : '简介已更新');
    } catch (e) {
      console.error('应用网络简介失败:', e);
      HdsFeedback.showToast('应用网络简介失败');
    }
  }

  /** 去掉自定义简介，回到导入时解析出的那段（TXT 多半就是空的）。 */
  async restoreOriginalIntro(book: Book): Promise<void> {
    if (!book.customIntro) return;
    try {
      const db = AppDatabase.getInstance();
      const current = await db.getBook(book.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        return;
      }
      current.customIntro = '';
      current.putVariable(CUSTOM_INTRO_SOURCE_KEY, '');
      await db.updateBook(current);
      this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === current.bookUrl ? current : item);
      this.applyShelfScope();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('已恢复原简介');
    } catch (e) {
      console.error('恢复原简介失败:', e);
      HdsFeedback.showToast('恢复原简介失败');
    }
  }

  closeNetworkIntroPicker(): void {
    const resumeEdit = this.networkIntroMode === 'fill' && this.networkIntroTargetBook !== null;
    this.cancelNetworkIntroSearch();
    this.showNetworkIntroSheet = false;
    this.networkIntroTargetBook = null;
    this.networkIntroCandidates = [];
    this.networkIntroSeen.clear();
    this.networkIntroStatus = '';
    this.networkIntroExpandedKey = '';
    this.networkIntroFetchingKey = '';
    this.networkIntroUseCover = false;
    this.networkIntroMode = 'apply';
    // 等半模态收起再弹回编辑框，免得系统对话框压在面板的退场动画上。
    if (resumeEdit) setTimeout(() => this.resumeEditBookInfoDialog(), 320);
  }

  cancelNetworkIntroSearch(): void {
    this.networkIntroSearchToken++;
    this.networkIntroCoordinator?.cancel();
    this.networkIntroCoordinator = null;
    this.networkIntroSearching = false;
  }

  /** 编辑弹窗里点“从书源获取”：先收起弹窗（保留已输入的内容），再打开简介面板。 */
  searchIntroFromEditDialog(): void {
    const book = this.pendingActionBook;
    if (!book) return;
    this.showEditBookInfoDialog = false;
    this.editBookInfoDialogSession.close(this.getUIContext());
    setTimeout(() => {
      this.openNetworkIntroPicker(book, 'fill', this.editingBookName.trim(), this.editingBookAuthor.trim());
    }, 0);
  }

  resumeEditBookInfoDialog(): void {
    if (!this.pendingActionBook) return;
    this.openEditBookInfoDialog();
  }

  /** 上传本地图片作封面：复制进沙箱后写入 customCoverUrl，与网络封面同一优先级。 */
  async pickLocalBookCover(book: Book): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['图片|.jpg,.jpeg,.png,.webp,.gif,.bmp,.heic,.heif'];
      const result = await selectDocuments(getContext(this), options);
      if (!result || result.length === 0 || !result[0]) return;
      const source = result[0];
      // 动图原样复制、书架上照常播放；太大的拒收，免得一屏解码拖慢书架。
      const oversize = await AnimatedImagePolicy.oversizeAnimatedMessage(source);
      if (oversize) {
        HdsFeedback.showToast(oversize);
        return;
      }
      const db = AppDatabase.getInstance();
      const current = await db.getBook(book.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        return;
      }
      const dir = this.localBookCoverDir();
      if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
      const match = /\.(jpe?g|png|webp|gif|bmp|heic|heif)$/i.exec(decodeURIComponent(source));
      const ext = match ? `.${match[1].toLowerCase()}` : '.jpg';
      const destUri = fileUri.getUriFromPath(`${dir}/${Date.now()}${ext}`);
      await copyFile(source, destUri);
      const previousCover = current.customCoverUrl;
      current.customCoverUrl = destUri;
      await db.updateBook(current);
      this.removeLocalBookCoverFile(previousCover, destUri);
      this.applyShelfBookCoverState(current);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('本地封面已启用');
    } catch (e) {
      console.error('设置本地封面失败:', e);
      HdsFeedback.showToast('设置本地封面失败');
    }
  }

  localBookCoverDir(): string {
    return `${getContext(this).filesDir}/book_covers`;
  }

  /** 从图集选择：列出图集管理里导入的图片，默认打开当前配色在用的图集。 */
  openGalleryCoverPicker(book: Book): void {
    const albums = CoverGallerySettings.parseAlbums(this.bookshelfCoverAlbums);
    const activeId = CoverGallerySettings.selectedAlbumId(this.appDarkMode, this.bookshelfLightCoverAlbumId,
      this.bookshelfDarkCoverAlbumId);
    const active = CoverGallerySettings.getAlbum(albums, activeId);
    const firstFilled = albums.find((album: CoverAlbum): boolean => album.covers.length > 0);
    const initial = active && active.covers.length > 0 ? active : (firstFilled || albums[0]);
    this.galleryCoverTargetBook = book;
    this.galleryCoverAlbums = albums;
    this.galleryCoverCurrentHash = this.galleryCoverHashOfCustom(book.customCoverUrl || '');
    const shown = BookDisplayHelper.hasCustomCover(book) ? [] : this.rawShelfCoverList(book);
    this.galleryCoverCurrentUri = shown.length === 1 ? shown[0] : '';
    this.selectGalleryCoverAlbum(initial ? initial.id : '');
    this.showGalleryCoverSheet = true;
  }

  selectGalleryCoverAlbum(albumId: string): void {
    this.galleryCoverAlbumId = albumId;
    const album = CoverGallerySettings.getAlbum(this.galleryCoverAlbums, albumId);
    this.galleryCoverSource.replace(album ? album.covers : []);
  }

  closeGalleryCoverPicker(): void {
    this.showGalleryCoverSheet = false;
    this.galleryCoverTargetBook = null;
    this.galleryCoverAlbums = [];
    this.galleryCoverAlbumId = '';
    this.galleryCoverCurrentUri = '';
    this.galleryCoverCurrentHash = '';
    this.galleryCoverSource.replace([]);
  }

  galleryCoverSelectedCount(): number {
    const album = CoverGallerySettings.getAlbum(this.galleryCoverAlbums, this.galleryCoverAlbumId);
    return album ? album.covers.length : 0;
  }

  galleryCoverHasImages(): boolean {
    return this.galleryCoverAlbums.some((album: CoverAlbum): boolean => album.covers.length > 0);
  }

  isGalleryCoverCurrent(uri: string): boolean {
    if (this.galleryCoverCurrentHash) return this.galleryCoverHash(uri) === this.galleryCoverCurrentHash;
    return !!this.galleryCoverCurrentUri && uri === this.galleryCoverCurrentUri;
  }

  /** 复制进 book_covers 的图集图片文件名带来源地址的哈希（album_<哈希>_<时间>），用来在弹层里标出“当前”。 */
  galleryCoverHash(uri: string): string {
    let hash = 17;
    for (let index = 0; index < uri.length; index++) hash = (hash * 31 + uri.charCodeAt(index)) & 0x7FFFFFFF;
    return hash.toString(36);
  }

  galleryCoverHashOfCustom(customCoverUrl: string): string {
    const match = /\/album_([0-9a-z]+)_\d+\.[a-z]+$/i.exec(customCoverUrl);
    return match ? match[1] : '';
  }

  openCoverGalleryManager(): void {
    this.closeGalleryCoverPicker();
    router.pushUrl({ url: 'pages/CoverGalleryManager' });
  }

  /** 选中的图集图片复制一份作单独封面：之后删图集或图集里的图，这本书的封面不受影响。 */
  async applyGalleryCover(source: string): Promise<void> {
    const target = this.galleryCoverTargetBook;
    if (!target || !source || this.galleryCoverApplying) return;
    this.galleryCoverApplying = true;
    try {
      const oversize = await AnimatedImagePolicy.oversizeAnimatedMessage(source);
      if (oversize) {
        HdsFeedback.showToast(oversize);
        return;
      }
      const db = AppDatabase.getInstance();
      const current = await db.getBook(target.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        this.closeGalleryCoverPicker();
        return;
      }
      const dir = this.localBookCoverDir();
      if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
      const match = /\.(jpe?g|png|webp|gif|bmp|heic|heif)$/i.exec(decodeURIComponent(source));
      const ext = match ? `.${match[1].toLowerCase()}` : '.jpg';
      const destUri = fileUri.getUriFromPath(`${dir}/album_${this.galleryCoverHash(source)}_${Date.now()}${ext}`);
      try {
        await copyFile(source.startsWith('/') ? fileUri.getUriFromPath(source) : source, destUri);
      } catch (e) {
        console.warn('复制图集封面失败:', e);
        HdsFeedback.showToast('这张图片已不存在，请在图集管理里重新导入');
        return;
      }
      const previousCover = current.customCoverUrl;
      current.customCoverUrl = destUri;
      await db.updateBook(current);
      this.removeLocalBookCoverFile(previousCover, destUri);
      this.applyShelfBookCoverState(current);
      this.closeGalleryCoverPicker();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('已使用图集封面');
    } catch (e) {
      console.error('使用图集封面失败:', e);
      HdsFeedback.showToast('使用图集封面失败');
    } finally {
      this.galleryCoverApplying = false;
    }
  }

  /** 换掉或恢复封面后，删掉不再使用的本地上传封面文件。 */
  removeLocalBookCoverFile(previous: string, next: string): void {
    const prefix = `${fileUri.getUriFromPath(this.localBookCoverDir())}/`;
    if (!previous || previous === next || !previous.startsWith(prefix)) return;
    try {
      fs.unlinkSync(new fileUri.FileUri(previous).path);
    } catch (e) {
      console.warn('删除旧本地封面失败:', e);
    }
  }

  applyShelfBookCoverState(current: Book): void {
    this.allBooks = this.allBooks.map((book: Book) => book.bookUrl === current.bookUrl ? current : book);
    this.applyShelfScope();
    this.bumpShelfBookCoverRenderVersion(current.bookUrl);
    this.shelfCoverMap = new Map();
    this.shelfCoverRawUrls.clear();
    this.shelfCoverDiskHits.clear();
    this.refreshShelfCoverCache(this.books);
  }

  bumpShelfBookCoverRenderVersion(bookUrl: string): void {
    const versions = new Map<string, number>(this.shelfCoverRenderVersions);
    versions.set(bookUrl, (versions.get(bookUrl) || 0) + 1);
    this.shelfCoverRenderVersions = versions;
  }

  shelfBookRenderKey(book: Book, prefix: string): string {
    // LazyForEach keeps an item node when its key is unchanged. Reading progress is persisted into a fresh Book
    // snapshot while the URL/pin/cover identity remains stable, so include the progress checkpoint in the key or
    // the retained card keeps rendering the old percentage until the whole bookshelf is recreated. Name and author
    // are part of the key for the same reason: editing a local book's info would otherwise leave the old card.
    const progressChapterIndex = book.getVariable('readProgressChapterIndex');
    const progressPageCount = book.getVariable('readProgressPageCount');
    return `${prefix}_${book.bookUrl}_pin_${book.isPinned ? '1' : '0'}_name_${book.name}_${book.author}_` +
      `read_${book.durChapterTime}_${book.durChapterIndex}_${book.durChapterPos}_` +
      `${book.totalChapterNum}_${book.getVariable('readStarted')}_` +
      `badges_${book.getVariable('shelfHasUpdate')}_${book.origin}_${book.originName}_` +
      `${progressChapterIndex}_${progressPageCount}_${book.getVariable(BookContentProgress.VARIABLE_KEY)}_cover_${this.shelfCoverRenderVersions.get(book.bookUrl) || 0}_` +
      `stagger_${this.bookshelfCompanionStagger ? '1' : '0'}_shadow_${this.bookshelfCompanionCoverShadow ? '1' : '0'}_` +
      `audio_${this.bookshelfCompanionAudioStyle}_` +
      `frame_${this.bookshelfTileCoverFrame ? '1' : '0'}${this.shelfTileWidthKey()}`;
  }

  openCustomNetworkCoverDialog(): void {
    if (!this.networkCoverTargetBook) return;
    this.customNetworkCoverUrl = this.networkCoverTargetBook.customCoverUrl || '';
    this.showNetworkCoverDialog = false;
    this.openCustomCoverDialog();
  }

  async applyCustomNetworkCover(): Promise<void> {
    const target = this.networkCoverTargetBook;
    const coverUrl = (this.customNetworkCoverUrl || '').trim();
    if (!target) return;
    if (!/^https?:\/\/[^\s]+$/i.test(coverUrl)) {
      HdsFeedback.showToast('请输入有效的 http 或 https 图片链接');
      return;
    }
    try {
      const db = AppDatabase.getInstance();
      const current = await db.getBook(target.bookUrl);
      if (!current) {
        HdsFeedback.showToast('书籍已不在书架中');
        this.closeNetworkCoverPicker();
        return;
      }
      const previousCover = current.customCoverUrl;
      current.customCoverUrl = coverUrl;
      await db.updateBook(current);
      this.removeLocalBookCoverFile(previousCover, coverUrl);
      this.applyShelfBookCoverState(current);
      this.closeNetworkCoverPicker();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('自定义封面已启用');
    } catch (e) {
      console.error('应用自定义封面失败:', e);
      HdsFeedback.showToast('应用自定义封面失败');
    }
  }

  closeNetworkCoverPicker(): void {
    this.cancelNetworkCoverSearch();
    this.showNetworkCoverDialog = false;
    this.closeCustomCoverDialog();
    this.networkCoverTargetBook = null;
    this.networkCoverCandidates = [];
    this.networkCoverStatus = '';
    this.networkCoverSearching = false;
    this.customNetworkCoverUrl = '';
  }

  cancelNetworkCoverSearch(): void {
    this.networkCoverSearchToken++;
    this.networkCoverCoordinator?.cancel();
    this.networkCoverCoordinator = null;
    this.networkCoverSearching = false;
  }

  networkCoverColumnCount(): number {
    const horizontalPadding = 32;
    const targetCardWidth = 108;
    const preferredColumnGap = 8;
    const contentWidth = Math.max(1, this.contextViewportWidth - horizontalPadding);
    const fittedCount = Math.round(
      (contentWidth + preferredColumnGap) / (targetCardWidth + preferredColumnGap)
    );
    return Math.max(3, Math.min(24, fittedCount));
  }

  networkCoverColumnsTemplate(): string {
    const columnCount = this.networkCoverColumnCount();
    let template = '1fr';
    for (let index = 1; index < columnCount; index++) {
      template += ' 1fr';
    }
    return template;
  }

  networkCoverColumnGap(): number {
    const horizontalPadding = 32;
    const targetCardWidth = 108;
    const columnCount = this.networkCoverColumnCount();
    const contentWidth = Math.max(1, this.contextViewportWidth - horizontalPadding);
    const fittedGap = columnCount > 1 ?
      (contentWidth - targetCardWidth * columnCount) / (columnCount - 1) : 8;
    return Math.max(8, Math.min(12, fittedGap));
  }

  networkCoverRowGap(): number {
    return this.networkCoverColumnGap() + 2;
  }

  captureContextMenuAnchor(event?: GestureEvent): void {
    const finger = event && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (finger) {
      this.contextMenuX = finger.globalX;
      this.contextMenuY = finger.globalY;
    }
  }

  updateContextViewport(area: Area): void {
    const width = this.areaDimension(area.width);
    const height = this.areaDimension(area.height);
    if ((width > 0 && Math.abs(width - this.contextViewportWidth) > 1) ||
      (height > 0 && Math.abs(height - this.contextViewportHeight) > 1)) {
      // 旋转或窗口缩放后原卡片坐标失效，安全退回整页淡出，不收向旧位置。
      this.tileGroupHasOrigin = false;
    }
    if (width > 0) {
      this.contextViewportWidth = width;
      this.shelfTileViewportWidth = width;
    }
    if (height > 0) this.contextViewportHeight = height;
  }

  areaDimension(value: Length): number {
    if (typeof value === 'number') return Number.isFinite(value) ? value : 0;
    const parsed = Number.parseFloat(`${value}`);
    return Number.isFinite(parsed) ? parsed : 0;
  }

  deleteBookCoverCache(book: Book): void {
    const context = getContext(this);
    const covers = [
      ...BookDisplayHelper.decodeCoverList(book.customCoverUrl),
      ...BookDisplayHelper.decodeCoverList(book.coverUrl)
    ];
    for (const cover of covers) {
      BookCoverCache.deleteCachedCover(context, cover);
    }
    const nextMap: Map<string, string> = new Map(this.shelfCoverMap);
    const coverCount = Math.max(1, BookDisplayHelper.getCoverList(book).length);
    for (let i = 0; i < coverCount; i++) {
      const key = this.shelfCoverKey(book, i);
      nextMap.delete(key);
      this.shelfCoverRawUrls.delete(key);
    }
    for (const cover of covers) this.shelfCoverDiskHits.delete(cover);
    this.shelfCoverMap = nextMap;
  }

  async refreshShelfCoverCache(books: Book[]): Promise<void> {
    const revision = ++this.shelfCoverCacheRevision;
    this.shelfCoverBookTasks.clear();
    this.pendingShelfCoverUpdates.clear();
    if (this.shelfCoverUpdateTimer >= 0) {
      clearTimeout(this.shelfCoverUpdateTimer);
      this.shelfCoverUpdateTimer = -1;
    }
    // Only warm the initial viewport. Remaining covers are scheduled from coverView.onAppear.
    const initialBooks = books.slice(0, SHELF_COVER_INITIAL_PREFETCH_COUNT);
    const tasks: Promise<void>[] = initialBooks.map(async (book: Book): Promise<void> => {
      const taskKey = `${revision}:${book.bookUrl}`;
      this.shelfCoverBookTasks.add(taskKey);
      try {
        const updates = await this.resolveShelfBookCoverUpdates(book, revision);
        this.queueShelfCoverUpdates(updates, revision);
      } finally {
        this.shelfCoverBookTasks.delete(taskKey);
      }
    });
    try {
      await Promise.all(tasks);
    } catch (e) {
      console.warn('预缓存首屏书架封面失败:', e);
    }
  }

  ensureShelfBookCoverCache(book: Book): void {
    const revision = this.shelfCoverCacheRevision;
    const taskKey = `${revision}:${book.bookUrl}`;
    if (this.shelfCoverBookTasks.has(taskKey)) return;
    this.shelfCoverBookTasks.add(taskKey);
    this.resolveShelfBookCoverUpdates(book, revision)
      .then((updates: Map<string, string>) => this.queueShelfCoverUpdates(updates, revision))
      .catch((e: Error) => console.warn('缓存可见书籍封面失败:', e))
      .finally(() => this.shelfCoverBookTasks.delete(taskKey));
  }

  async resolveShelfBookCoverUpdates(book: Book, revision: number): Promise<Map<string, string>> {
    const updates: Map<string, string> = new Map();
    if (revision !== this.shelfCoverCacheRevision) return updates;
    const covers = CoverGallerySettings.getDisplayCoverList(
      book,
      this.appDarkMode,
      this.bookshelfCoverAlbums,
      this.bookshelfLightCoverAlbumId,
      this.bookshelfDarkCoverAlbumId,
      this.bookshelfCoverApplyScope,
      this.bookshelfCoverTargetBooks,
      this.bookshelfCoverMode,
      this.bookshelfCoverReplaceAlbum,
      this.bookshelfCoverAlbumMix,
      this.bookshelfCoverFallback
    );
    const context = getContext(this);
    for (let i = 0; i < covers.length; i++) {
      if (revision !== this.shelfCoverCacheRevision) return new Map();
      const raw = covers[i];
      if (!raw) continue;
      if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
        // 本地封面直接交给 Image；文件不在本机（如安卓备份带来的路径）时记为取不到，改用兜底。
        await BookCoverCache.checkLocalCover(context, raw);
        continue;
      }
      const key = this.shelfCoverKey(book, i);
      if (this.shelfCoverMap.get(key) && this.shelfCoverRawUrls.get(key) === raw) continue;
      // 构建时已按磁盘缓存显示，再写进 shelfCoverMap 只会让整屏封面白算一遍。
      if (this.shelfCoverDiskHit(raw)) continue;
      try {
        const local = await BookCoverCache.resolveCachedCoverAsync(context, raw) ||
          await BookCoverCache.resolveCover(context, raw);
        if (revision !== this.shelfCoverCacheRevision) return new Map();
        if (local && local !== raw) {
          this.shelfCoverRawUrls.set(key, raw);
          this.shelfCoverDiskHits.set(raw, local);
          updates.set(key, local);
        }
      } catch (e) {
        console.warn('缓存书架封面失败:', e);
      }
    }
    return updates;
  }

  queueShelfCoverUpdates(updates: Map<string, string>, revision: number): void {
    if (revision !== this.shelfCoverCacheRevision || updates.size === 0) return;
    updates.forEach((value: string, key: string) => this.pendingShelfCoverUpdates.set(key, value));
    if (this.shelfCoverUpdateTimer >= 0) return;
    this.shelfCoverUpdateTimer = setTimeout(() => {
      this.shelfCoverUpdateTimer = -1;
      if (revision !== this.shelfCoverCacheRevision || this.pendingShelfCoverUpdates.size === 0) return;
      const nextMap = new Map(this.shelfCoverMap);
      this.pendingShelfCoverUpdates.forEach((value: string, key: string) => nextMap.set(key, value));
      this.pendingShelfCoverUpdates.clear();
      this.shelfCoverMap = nextMap;
    }, SHELF_COVER_UPDATE_BATCH_MS);
  }

  /** 标题行收起量，0 为完整显示，CollapsingHeader.DISTANCE 为完全收起；类型页签不收起。 */
  @State @Watch('onShelfHeaderCollapseChanged') shelfHeaderCollapse: number = 0;
  // 顶栏毛玻璃按列表实际滚动距离显现，见 CollapsingHeader.backdropReveal。
  @State shelfHeaderBackdropReveal: number = 0;
  // 当前页滚了多远，只记到问候语淡完为止，再往下不刷新，见 shelfGreetingOpacity。
  @State shelfGreetingScroll: number = 0;
  onHeaderCollapseChange: (progress: number) => void = () => {};
  /** 沉浸书架时分组页底栏的收起量（分组页标题栏不收起），0 到 CollapsingHeader.DISTANCE。 */
  private tileGroupBarCollapse: number = 0;
  /** 关书动画期间进入书架，收起推迟到挪位结束。 */
  private shelfImmersivePendingCollapse: boolean = false;
  /** 沉浸时顶部下拉多远放出按钮行和底栏，比刷新阈值小得多。 */
  private static readonly IMMERSIVE_REVEAL_PULL: number = 12;
  /** 沉浸时底栏的收起量，0 到 CollapsingHeader.DISTANCE；按钮行另算，往回滑只放出底栏。 */
  private shelfBarCollapse: number = 0;
  private shelfAutoHideTimer: number = -1;
  private shelfAutoHideStartTimer: number = -1;
  private shelfSoloDimTimer: number = -1;
  /** 下拉显示的按钮行停留多久没碰就收起。 */
  private static readonly IMMERSIVE_AUTO_HIDE_MS: number = 4000;
  /** 一级菜单收起后再弹二级菜单的间隔，两个气泡挂在同一个按钮上，太快会互相打断。 */
  private static readonly SOLO_MENU_SWAP_DELAY: number = 160;
  private shelfListScroller: ListScroller = new ListScroller();
  private shelfTileScroller: Scroller = new Scroller();

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 底色与主题背景图只此一份、常驻最底层：书架和分组页两层都是透明的，开合时缩放淡出的只有内容。
      // 早先开合前后在层里层外来回挂背景，每次重挂都要重新解码、取景先按拉伸排一帧、动图从头播，会闪一下。
      this.shelfBackgroundLayer()
      // 书架一直在底下，分组页打开后藏起来（不排版、不拆）；分组页另成一层盖在上面。
      Stack() {
        this.shelfPageBody()
      }
      .width('100%')
      .height('100%')
      .scale({ x: this.tileGroupShelfScale, y: this.tileGroupShelfScale,
        centerX: this.tileGroupZoomX, centerY: this.tileGroupZoomY })
      .opacity(this.tileGroupShelfOpacity)
      // 开合时整层画成一张再缩放淡出：两整层带阴影的书一起半透明缩放，渲染服务每帧重画两层要 25–50ms。
      .renderGroup(this.tileGroupAnimating)
      .visibility(this.isTileGroupPage() && !this.tileGroupAnimating ? Visibility.None : Visibility.Visible)
      .hitTestBehavior(this.isTileGroupPage() ? HitTestMode.None : HitTestMode.Default)
      // 在分组页里切到列表布局时分组变成书架的筛选，这一层不再显示。
      if (this.tileGroupLayerGroupId > 0 && this.isTileLayout()) {
        Stack() {
          this.tileGroupPageBody()
        }
        .width('100%')
        .height('100%')
        .scale({ x: this.tileGroupPageScale, y: this.tileGroupPageScale,
          centerX: this.tileGroupZoomX, centerY: this.tileGroupZoomY })
        .opacity(this.tileGroupPageOpacity)
        .renderGroup(this.tileGroupAnimating)
        .hitTestBehavior(this.isTileGroupPage() ? HitTestMode.Default : HitTestMode.None)
      }
      if (this.shelfReorderCurtain) {
        // 关书回来挪位时盖着的旧书架截图，在飞行封面下面淡出。
        Image(this.shelfReorderCurtain)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .syncLoad(true)
          .opacity(this.shelfReorderCurtainOpacity)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no-hide-descendants')
      }
      if (this.tileGroupFlyers.length > 0) {
        this.tileGroupFlyerLayer()
      }
      if (this.shelfDissolveBursts.length > 0) {
        DeleteParticleLayer({ bursts: this.shelfDissolveBursts })
      }

      if (this.books.length > 0 && this.shouldShowShelfRefreshStatus()) {
        this.shelfRefreshPullIndicator()
      }
      if (this.shelfRefreshCapsuleVisible) {
        this.shelfRefreshCapsule()
      }
      if (this.shelfImportCapsuleVisible) {
        this.shelfImportCapsule()
      }

      // 长按菜单的锚点：放在手指位置的 1×1 节点，弹出层贴着它弹出。
      Column()
        .width(1)
        .height(1)
        .position({ x: this.contextMenuX, y: this.contextMenuY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showActionDialog, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
          this.bookActionMenu()
        }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
          if (this.showActionDialog) this.closeBookActions();
        }))

      Column()
        .width(1)
        .height(1)
        .position({ x: this.contextMenuX, y: this.contextMenuY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showBookGroupActionMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
          this.bookGroupActionMenu()
        }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
          if (this.showBookGroupActionMenu) this.closeBookGroupActionMenu();
        }))

      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.showBookGroupPicker, this.bookGroupPickerDialog(), this.bookGroupPickerSheetOptions())

      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.showGalleryCoverSheet, this.galleryCoverSheet(), this.galleryCoverSheetOptions())

      // 一个组件只认最后一个 bindSheet：每个半模态各挂一个空节点，别和根节点上的网络封面面板叠在一起。
      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.showNetworkIntroSheet, this.networkIntroSheet(), this.networkIntroSheetOptions())

      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showBookMarkSheet, this.shelfBookMarkSheet(), this.shelfBookMarkSheetOptions())

      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.showWlanTransferSheet, this.wlanTransferSheet(), this.wlanTransferSheetOptions())

      if (this.isBookMultiSelect) {
        this.bookMultiSelectBar()
      }
      if (this.shelfCase3dReady && this.shelfCase3d.scene && this.isBookcaseLayout()) {
        Component3D({ scene: this.shelfCase3d.scene, modelType: ModelType.TEXTURE })
          .width(this.shelfCase3dBoxW)
          .height(this.shelfCase3dBoxH)
          .position({ x: this.shelfCase3dBoxX, y: this.shelfCase3dBoxY })
          .clipShape(new RectShape({ width: this.shelfCase3dBoxW, height: this.shelfCase3dBoxH })
            .offset({ x: 0, y: this.shelfCase3dClipTop }))
          .opacity(this.shelfCase3dOpacity())
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.shelfCaseFaceUrl && this.shelfCasePulledBook && this.isBookcaseLayout() &&
        this.shelfCasePulledPage === this.shelfPageKey()) {
        // 关书时盖在转正的 3D 书上面的平面封面，和阅读页缩回来的那张封面一样大、一样裁：阅读页落地时底下就是同一张图，
        // 不换层；转回架上的头一小段随转正进度淡掉，3D 书在动起来的过程中接上（见 shelfCaseFaceAlpha）。
        Stack() {
          if (this.shelfCaseParchment() && this.shelfCaseParchmentBook === this.shelfCasePulledBook.bookUrl &&
            this.shelfCaseParchmentFile) {
            // 羊皮纸：垫的就是阅读页缩回来的那张截图，一模一样。
            Image(`file://${this.shelfCaseParchmentFile}`)
              .width(this.shelfCaseFaceW)
              .height(this.shelfCaseFaceH)
              .objectFit(ImageFit.Fill)
              .syncLoad(true)
          } else if (this.shelfCaseInitialUri(this.shelfCasePulledBook)) {
            // 没有封面的书：同样垫那张现画的首字封面，书框另套（阅读页也是分开画的）。
            Image(this.shelfCaseInitialUri(this.shelfCasePulledBook))
              .width(this.shelfCaseFaceW)
              .height(this.shelfCaseFaceH)
              .objectFit(ImageFit.Fill)
              .syncLoad(true)
            if (this.activeThemeShelfFrame()) {
              Image(this.activeThemeShelfFrame())
                .width(this.shelfCaseFaceW)
                .height(this.shelfCaseFaceH)
                .objectFit(ImageFit.Fill)
                .syncLoad(true)
            }
          } else {
            this.coverView(this.shelfCasePulledBook, this.shelfCaseFaceW, this.shelfCaseFaceH,
              this.shelfCoverCropsImage(this.shelfCasePulledBook, this.shelfPageKey(), false) ? ImageFit.Cover : ImageFit.Fill,
              false, false, '', 0, -1, true, true, false)
          }
        }
        .width(this.shelfCaseFaceW)
        .height(this.shelfCaseFaceH)
        .position({ x: this.shelfCaseFaceX, y: this.shelfCaseFaceY })
        .opacity(this.shelfCaseFaceAlpha())
        .hitTestBehavior(HitTestMode.None)
      }
      if (this.shelfDecoDragKind && this.isBookcaseLayout() && this.shelfDecoDragPage === this.shelfPageKey()) {
        this.shelfDecoFlyer()
      }
      if (this.shelfCaseDragPiece && this.isBookcaseLayout() && this.shelfCaseDragPage === this.shelfPageKey()) {
        this.shelfCaseFlyer()
      }
      if (this.bookshelfBookcaseHints && this.shelfCasePulledUrl && this.shelfBookBubbleUrl === this.shelfCasePulledUrl &&
        this.isBookcaseLayout() && !this.isBookMultiSelect && !this.shelfCaseHintHidden &&
        this.shelfCasePulledPage === this.shelfPageKey()) {
        this.shelfHintBubble(false)
      }
      if (this.shelfDecoHint && this.isBookcaseLayout() && !this.isBookMultiSelect) {
        this.shelfHintBubble(true)
      }
      if (this.tileGroupAnimating) {
        // 拦住动画中重复点书或长按，系统返回仍由请求回调排队处理。
        Column().width('100%').height('100%').hitTestBehavior(HitTestMode.Block)
      }
    }
    .width('100%')
    .height('100%')
    .id('bookshelf_motion_root')
    .onAreaChange((_oldValue: Area, newValue: Area) => this.updateContextViewport(newValue))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet(this.showNetworkCoverDialog, this.networkCoverSheet(), this.networkCoverSheetOptions())
  }

  @Builder
  shelfPageBody() {
    // 底色和主题背景图由根部的 shelfBackgroundLayer 垫着；下面的列表和网格要用 shelfSurfaceColor 透出它。
    Column() {
      Column() {
      // 列表上滑时标题行收起：外层按收起量变矮并裁剪，标题行贴底上移并淡出。
      Stack({ alignContent: Alignment.Bottom }) {
        Row() {
          if (this.isBookMultiSelect) {
            // 多选时大标题直接写已选本数，比状态行里的小字醒目。
            Text(this.multiSelectTitleText())
              .fontSize(AppFontSize.DISPLAY)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.primaryTextColor())
              .maxLines(1)
          } else if (!this.shelfSoloMenuMode() && !this.isCompanionLayout()) {
            this.shelfGroupSwitcher()
          } else if (!this.shelfSoloMenuMode() && this.shelfBaseGroupId() === -1) {
            // 陪伴布局左上角不放标题，分组改由右侧图标切换；只有“未分组”没有单独的分组页，留个名字说明当前在看什么。
            Text(this.shelfGroupTitle())
              .fontSize(AppFontSize.TITLE)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.primaryTextColor())
              .maxLines(1)
          }

          if (this.isBookMultiSelect) {
            Blank()
            ImmersiveHeaderAction({
              label: '取消',
              accessibilityLabel: '退出多选',
              onTap: () => this.exitBookMultiSelect()
            })
          } else if (this.shelfSoloMenuMode()) {
            Blank()
            this.shelfSoloMenuButton()
          } else {
            Blank()

            if (this.isCompanionLayout()) {
              this.shelfGroupButton()
            }
            if (this.bookshelfTypeCategoryEnabled && !this.shelfCaseTabsOn()) {
              this.shelfCategoryButton()
            }
            this.shelfFilterButton()
            this.shelfMoreButton(false)
          }
        }
        .width('100%')
        .height(56 + this.statusBarHeight)
        .padding({
          left: AppSpacing.XL,
          right: AppSpacing.XL,
          top: this.statusBarHeight
        })
        .alignItems(VerticalAlign.Center)
        .opacity(this.shelfSoloMenuMode() ? (this.shelfSoloMenuScrolling ? 0.35 : 1) :
          CollapsingHeader.contentOpacity(this.shelfHeaderCollapseValue()))
        .hitTestBehavior(CollapsingHeader.acceptsTouch(this.shelfHeaderCollapseValue()) ? HitTestMode.Default : HitTestMode.None)
        // 标题栏里的按钮各自响应单击，双击只在空白处和标题文字上生效。
        .gesture(TapGesture({ count: 2 }).onAction(() => this.toggleShelfPrivateByHeaderDoubleTap()))
        .onTouch((event: TouchEvent) => {
          // 下拉显示的按钮行被碰到就重新计时。
          if (event.type === TouchType.Down && this.shelfAutoHideLineVisible && this.shelfImmersivePullMode()) {
            this.startShelfAutoHide();
          }
        })

        if (this.shelfAutoHideLineVisible && this.shelfImmersivePullMode()) {
          Row()
            .width(`calc(100% - ${AppSpacing.XL * 2}vp)`)
            .height(2)
            .borderRadius(1)
            .backgroundColor(this.accentColor())
            .opacity(0.5 * CollapsingHeader.contentOpacity(this.shelfHeaderCollapseValue()))
            .scale({ x: this.shelfAutoHideProgress, centerX: 0 })
            .margin({ bottom: 2 })
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }
      }
      .width('100%')
      .height(56 + this.statusBarHeight - this.shelfHeaderCollapseValue())
      .clip(!this.shelfCategoryAnimating)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        // 沉浸时底栏和按钮行分开收放，底栏按自己的收起量报。
        if (this.shelfImmersiveActive()) {
          this.reportShelfBarCollapse();
          return;
        }
        this.onHeaderCollapseChange((56 + this.statusBarHeight - Number(newArea.height)) /
          CollapsingHeader.DISTANCE);
      })

      if (this.shelfSearchActive) {
        this.shelfSearchBar()
      }

      if (this.showsShelfScopeTabs() && this.shelfCategoryExpanded) {
        this.shelfScopeTabs()
      }

      if (this.isBookMultiSelect) {
        this.bookSelectionStatusBar()
      }

      }
      .width('100%')
      .position({ x: 0, y: 0 })
      .zIndex(5)

      if (this.showsShelfScopeTabs()) {
        ShelfCategoryMaterial({
          expanded: this.shelfCategoryExpanded,
          viewportWidth: this.contextViewportWidth,
          side: AppSpacing.XL,
          top: this.statusBarHeight + 56 +
            (this.shelfSearchActive ? BookshelfPage.SEARCH_BAR_HEIGHT + AppSpacing.MD : 0),
          buttonTop: this.statusBarHeight + 8,
          // 只留菜单按钮时没有分类按钮，收起状态不画按钮底板。
          collapsedButton: !this.shelfSoloMenuMode(),
          darkMode: this.appDarkMode, surfaceColor: this.cardColor(), accentColor: this.accentGlowColor(),
          touching: this.shelfScopeTabsTouching && this.shelfCategoryExpanded,
          touchX: this.shelfScopeTabsTouchX, touchY: this.shelfScopeTabsTouchY
        }).position({ x: 0, y: 0 })
          .translate({ y: -this.shelfHeaderCollapseValue() })
          .opacity(this.shelfCategoryExpanded ? 1 : CollapsingHeader.contentOpacity(this.shelfHeaderCollapseValue()))
          .zIndex(4)
      }

      if (this.shelfCaseTabsDockShown()) {
        Column() {
          this.shelfCaseTabsBar('', true)
        }
        .width('100%')
        // 只留菜单按钮时停在圆钮左边，和它同一行。
        .padding({ left: ShelfBookcaseLayout.SIDE, right: this.shelfSoloMenuMode() ?
          AppSpacing.XL + BookshelfPage.HEADER_CONTROL_SIZE + AppSpacing.SM : ShelfBookcaseLayout.SIDE })
        .position({ x: 0, y: this.shelfCaseTabsTop() })
        .zIndex(5)

        // 顶部磨砂关掉时标题下面没有底，书从后面滚过去会和字叠在一起：从屏幕顶边垫一层页面色到分类栏下沿。
        // 只垫分类栏那一条的话，书会从它上面、状态栏后面露出来。
        if (!this.headerFrosted) {
          Column()
            .width('100%')
            .height(this.shelfHeaderBackdropHeight())
            .backgroundColor(HexColor.withOpacity(this.pageColor(), 0.96))
            .position({ x: 0, y: 0 })
            .zIndex(3)
            .hitTestBehavior(HitTestMode.None)
            .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.Friction }))
        }
      }

      // 分类栏停着时毛玻璃铺满整条，过了底边再淡出：在栏里就淡掉的话，书和摆件会清楚地露在指示条后面。
      HeaderBackdrop({ backdropHeight: this.shelfHeaderBackdropHeight() +
        (this.headerFrosted && this.shelfCaseTabsDockShown() ? CollapsingHeader.SCRIM_FADE_HEIGHT : 0),
        statusBarHeight: this.statusBarHeight,
        backdropColor: ThemeRuntime.topBarColor(this.appDarkMode),
        reveal: this.shelfHasThemeBackdrop() ? this.shelfHeaderBackdropReveal : 1 })
        .width('100%')
        .position({ x: 0, y: 0 })
        .zIndex(3)

      if (this.isLoading) {
        Column() {
          if (this.shelfLoadingHintVisible) {
            LoadingProgress()
              .width(40)
              .height(40)
            Text('加载中...')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .margin({ top: AppSpacing.MD })
          }
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.bookshelfTopOverlayHeight() })
        .justifyContent(FlexAlign.Center)

      } else {
        // 隐私书架期间分类页停在原来的类型上，退出时直接露出来。
        CategorySwipePager({
          pageKeys: this.shelfPageOrder(),
          selectedIndex: Math.max(0, this.shelfPageOrder().indexOf(this.activeShelfTypeTab())),
          swipeEnabled: !this.isBookMultiSelect && this.shelfScope !== 'private' && !this.shelfReturnScrollLocked,
          swipeExcludedGestureTag: 'recentReadCarouselPan',
          canSelect: (key: string): boolean => this.canSelectShelfPage(key),
          onSelect: (key: string): void => this.setShelfPage(key),
          onSettled: (): void => {
            if (this.shelfScope !== 'private') this.privateShelfRevealed = false;
            this.updateShelfCaseTabsDock(this.shelfPageKey());
          },
          onSwipe: (): void => this.markShelfScopePanGesture(240),
          onPageMoved: (key: string, x: number): void => this.swipeShelfCasePulled(key, x),
          pageContent: (key: string) => { this.shelfCategoryContent(key); }
        })
        .translate({ x: this.shelfScopeTransitionX })
        .scale({
          x: this.shelfScopeTransitionScale * this.privateShelfOuterScale(),
          y: this.shelfScopeTransitionScale * this.privateShelfOuterScale()
        })
        .opacity(this.shelfScopeTransitionOpacity * (1 - this.privateShelfLayerProgress))
        .visibility(this.privateShelfLayerCovering ? Visibility.Hidden : Visibility.Visible)
        .hitTestBehavior(this.shelfScope === 'private' ? HitTestMode.None : HitTestMode.Default)

        if (this.privateShelfLayerMounted) {
          // 外层是 Column：不脱离排版的话会排在分类页下面、整层落在屏幕外。
          Column() {
            this.shelfCategoryContent('private')
          }
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
          .clip(true)
          .scale({ x: this.privateShelfInnerScale(), y: this.privateShelfInnerScale() })
          .opacity(this.privateShelfLayerProgress)
          .hitTestBehavior(this.shelfScope === 'private' ? HitTestMode.Default : HitTestMode.None)
        }
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    .onTouch((event: TouchEvent) => this.onShelfBodyTouch(event))
  }

  onShelfBodyTouch(event: TouchEvent): void {
    this.shelfLastInteractionAt = Date.now();
    if (event.type === TouchType.Down) {
      this.shelfContentTouching = true;
      // 按在书柜的书脊上是抽书，抽出来再点才开书（那时 3D 书转正，按下时截的图也用不上）：不白截整页。
      // 书脊的 onTouch 先于这里触发。
      if (!this.isBookcaseLayout() || Date.now() - this.shelfCaseSpinePressAt > 80) {
        this.prewarmShelfOpeningBackdrop();
      }
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.shelfContentTouching = false;
      if (this.privateShelfBiometricQueued) {
        this.privateShelfBiometricQueued = false;
        this.startPrivateShelfBiometricUnlock(false);
      }
    }
  }

  /** 分组页那一层：返回键、分组名、本数和更多按钮，下面是这个分组的书（标题栏不随滚动收起）。 */
  @Builder
  tileGroupPageBody() {
    Column() {
      Column() {
        Row() {
          if (this.isBookMultiSelect) {
            // 多选时从文件夹点进来接着挑：留着返回键回书架，已选的书不丢。
            ImmersiveBackButton({
              iconColor: this.primaryTextColor(),
              darkMode: this.appDarkMode,
              buttonSize: 40,
              containerWidth: 56,
              materialScale: 0.83,
              compactLayout: true,
              onBack: () => this.exitTileGroupPage()
            })
            Row({ space: AppSpacing.SM }) {
              Text(this.multiSelectTitleText())
                .fontSize(AppFontSize.TITLE)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.primaryTextColor())
                .maxLines(1)
                .flexShrink(0)
              Text(this.tileGroupLayerName())
                .fontSize(AppFontSize.BODY)
                .fontColor(this.subTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)
            ImmersiveHeaderAction({
              label: '取消',
              accessibilityLabel: '退出多选',
              onTap: () => this.exitBookMultiSelect()
            })
          } else {
            ImmersiveBackButton({
              iconColor: this.primaryTextColor(),
              darkMode: this.appDarkMode,
              buttonSize: 40,
              containerWidth: 56,
              materialScale: 0.83,
              compactLayout: true,
              onBack: () => this.exitTileGroupPage()
            })
            Text(this.tileGroupLayerName())
              .fontSize(AppFontSize.TITLE)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.primaryTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Blank()
            // 按这一层自己的书数：返回时当前分组已切回书架，this.books 不再是这个分组的书。
            Text(this.shelfBooksForPage(this.tileGroupLayerKey()).length > 0 ?
              `${this.shelfBooksForPage(this.tileGroupLayerKey()).length}本` : '')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .margin({ right: AppSpacing.MD })
            this.shelfMoreButton(true)
          }
        }
        .width('100%')
        .height(56 + this.statusBarHeight)
        .padding({ left: 0, right: AppSpacing.XL, top: this.statusBarHeight })
        .alignItems(VerticalAlign.Center)

        if (this.isBookMultiSelect) {
          this.bookSelectionStatusBar()
        }
      }
      .width('100%')
      .position({ x: 0, y: 0 })
      .zIndex(5)

      HeaderBackdrop({ backdropHeight: this.statusBarHeight + 56,
        statusBarHeight: this.statusBarHeight,
        backdropColor: ThemeRuntime.topBarColor(this.appDarkMode),
        reveal: this.shelfHasThemeBackdrop() ? this.tileGroupBackdropReveal : 1 })
        .width('100%')
        .position({ x: 0, y: 0 })
        .zIndex(3)

      Column() {
        this.shelfCategoryContent(this.tileGroupLayerKey())
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    .onTouch((event: TouchEvent) => this.onShelfBodyTouch(event))
  }

  /** 书架与分组页共用的底色和主题背景图，排版与两层一致（同样只向底部延伸安全区）。 */
  @Builder
  shelfBackgroundLayer() {
    Column() {
      HomeThemeBackdrop({ shelfLayout: this.bookshelfLayoutMode, forShelf: true })
        .position({ x: 0, y: 0 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  tileGroupFlyerLayer() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.tileGroupFlyers, (flyer: TileGroupFlyer) => {
        if (flyer.book && flyer.hardFrom && flyer.hardTo) {
          // 下面一本按起点的样子画，上面一本按终点的样子画，走同一条路径；上面那本先淡入盖住，下面那本再淡出。
          this.tileGroupHardcoverFlyer(flyer.book, flyer.hardFrom, flyer.hardTo, flyer.hardFrom, false)
          this.tileGroupHardcoverFlyer(flyer.book, flyer.hardFrom, flyer.hardTo, flyer.hardTo, true)
        } else if (flyer.book && flyer.spineFrom && flyer.spineTo && flyer.pulled) {
          if (this.shelfCaseSpineTurns(flyer.spineFrom, flyer.spineTo)) {
            this.tileGroupPulledFlyer(flyer.book, flyer.spineFrom, flyer.spineTo, flyer.spineFrom, false)
          }
          this.tileGroupPulledFlyer(flyer.book, flyer.spineFrom, flyer.spineTo, flyer.spineTo, true)
        } else if (flyer.book && flyer.spineFrom && flyer.spineTo) {
          if (this.shelfCaseSpineTurns(flyer.spineFrom, flyer.spineTo)) {
            this.tileGroupSpineFlyer(flyer.book, flyer.spineFrom, flyer.spineTo, flyer.spineFrom, false)
          }
          this.tileGroupSpineFlyer(flyer.book, flyer.spineFrom, flyer.spineTo, flyer.spineTo, true)
        } else {
        Stack() {
          if (flyer.cover && flyer.fill && this.themeImageCrop(ThemeImageSlots.COVER, flyer.cover)) {
            ThemeCroppedImage({ src: flyer.cover,
              crop: this.themeImageCrop(ThemeImageSlots.COVER, flyer.cover) ?? new ThemeImageCrop(),
              syncLoad: this.coverSyncLoadable(flyer.cover) })
              .width('100%')
              .height('100%')
          } else if (flyer.cover) {
            Image(flyer.cover)
              .width('100%')
              .height('100%')
              .objectFit(flyer.fill ? ImageFit.Fill : ImageFit.Cover)
              // fill 是主题封面，不调暗。
              .colorFilter(CoverDimSettings.filter(flyer.fill ? 0 : this.shelfCoverDimOpacity()))
              .syncLoad(this.coverSyncLoadable(flyer.cover))
              .draggable(false)
          } else {
            Text(flyer.initial)
              .fontSize(28)
              .fontColor('#FFFFFF')
            if (!flyer.fill && this.shelfCoverDimOpacity() > 0) {
              this.shelfCoverDimLayer()
            }
          }
          if (flyer.frame) {
            Image(flyer.frame)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Fill)
              .syncLoad(true)
              .draggable(false)
          }
        }
        .width(flyer.width)
        .height(flyer.height)
        .backgroundColor(flyer.color)
        .borderRadius(8)
        .clip(true)
        .position({ x: 0, y: 0 })
        .scale({ x: this.tileGroupFlyValue(flyer.fromScaleX, flyer.toScaleX),
          y: this.tileGroupFlyValue(flyer.fromScaleY, flyer.toScaleY), centerX: 0, centerY: 0 })
        .translate({ x: this.tileGroupFlyValue(flyer.fromX, flyer.toX), y: this.tileGroupFlyValue(flyer.fromY, flyer.toY) })
        }
      }, (flyer: TileGroupFlyer): string => flyer.key)
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
  }

  /**
   * 按 pose 的排版画一本完整的立体书，从 from 的舞台飞到 to 的舞台：最里层按书底中点斜靠（与格子里一致），
   * 中间一层以左上角缩放到两头的封面大小，最外层平移。旋转、缩放、平移都由 tileGroupFlyProgress 插值。
   */
  /** 起点和终点一条立着、一条躺着（或大小不一样）：要画两条交替。 */
  shelfCaseSpineTurns(from: SharedElementBounds, to: SharedElementBounds): boolean {
    return Math.abs(from.width - to.width) > 1 || Math.abs(from.height - to.height) > 1;
  }

  /**
   * 书柜布局关书后挪位时飞的那条书脊：按 look 的大小画一条和架上一样的书脊，中心沿起点中心到终点中心走。
   * 大小不变时只画终点那一条；一立一躺时起点那条在下、终点那条在上，上面的先淡入、下面的再淡出。
   */
  @Builder
  tileGroupSpineFlyer(book: Book, from: SharedElementBounds, to: SharedElementBounds, look: SharedElementBounds,
    front: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfCaseSpineLook(book, '', look.width, look.height, look.width > look.height, false)
    }
    .width(look.width)
    .height(look.height)
    .borderRadius(2)
    .shadow({ radius: 7, color: this.shelfCaseCastColor(), offsetX: 4, offsetY: 2 })
    .position({ x: 0, y: 0 })
    .translate({
      x: this.tileGroupFlyValue(from.x + (from.width - look.width) / 2, to.x + (to.width - look.width) / 2),
      y: this.tileGroupFlyValue(from.y + (from.height - look.height) / 2, to.y + (to.height - look.height) / 2)
    })
    .opacity(!this.shelfCaseSpineTurns(from, to) ? 1 : (front ? this.tileGroupFlyFront : this.tileGroupFlyBack))
    .hitTestBehavior(HitTestMode.None)
  }

  /** 同 tileGroupSpineFlyer，飞的是抽出（展开）的整本书；from、to、look 都是它书脊那一块。 */
  @Builder
  tileGroupPulledFlyer(book: Book, from: SharedElementBounds, to: SharedElementBounds, look: SharedElementBounds,
    front: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (look.width > look.height) {
        this.shelfCasePulledFlat(book, '', look.width, look.height, true, false)
      } else {
        this.shelfCasePulled(book, '', look.width, look.height, 0, true, false)
      }
    }
    .width(look.width)
    .height(look.height)
    .position({ x: 0, y: 0 })
    .translate({
      x: this.tileGroupFlyValue(from.x + (from.width - look.width) / 2, to.x + (to.width - look.width) / 2),
      y: this.tileGroupFlyValue(from.y + (from.height - look.height) / 2, to.y + (to.height - look.height) / 2)
    })
    .opacity(!this.shelfCaseSpineTurns(from, to) ? 1 : (front ? this.tileGroupFlyFront : this.tileGroupFlyBack))
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  tileGroupHardcoverFlyer(book: Book, from: TileGroupBookPose, to: TileGroupBookPose, pose: TileGroupBookPose,
    front: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.isShelfRecord(book)) {
            this.shelfRecordSleeve(book, '', pose.coverWidth, pose.angle, false, false, true)
          } else {
            this.shelfHardcoverBook(book, '', pose.coverWidth, pose.coverHeight, false, false, pose.angle, pose.depth,
              true)
          }
        }
        .rotate({ angle: this.tileGroupFlyValue(from.lean, to.lean), centerX: '50%', centerY: '100%' })
      }
      .scale({
        x: this.tileGroupFlyValue(from.coverWidth / pose.coverWidth, to.coverWidth / pose.coverWidth),
        y: this.tileGroupFlyValue(from.coverHeight / pose.coverHeight, to.coverHeight / pose.coverHeight),
        centerX: 0, centerY: 0
      })
    }
    .position({ x: 0, y: 0 })
    .translate({ x: this.tileGroupFlyValue(from.stageX, to.stageX), y: this.tileGroupFlyValue(from.stageY, to.stageY) })
    .opacity(front ? this.tileGroupFlyFront : this.tileGroupFlyBack)
  }

  /** 换源：系统对话框，API 26+ 是沉浸光感表面。 */
  @Builder
  changeSourceDialogContent() {
    BookChangeSourceDialog({
      targetBook: this.shelfChangeSourceTarget,
      onSwitched: (switched: Book): void => {
        AppStorage.setOrCreate('shelfUpdateTime', Date.now());
        this.loadBooks();
      },
      onClosed: (): void => {
        this.showShelfChangeSourceDialog = false;
        this.shelfChangeSourceTarget = null;
      }
    })
  }

  syncChangeSourceDialog(): void {
    this.changeSourceDialogSession.sync(this.getUIContext(), this.showShelfChangeSourceDialog, (): void => {
      this.changeSourceDialogContent();
    }, {
      autoCancel: true,
      onDismiss: (): void => { this.showShelfChangeSourceDialog = false; },
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示换源弹窗失败:'
    });
  }

  /** 标题即分组切换：显示当前分组名，点开下拉选分组，旁边是当前视图的本数。 */
  @Builder
  shelfCategoryContent(pageKey: string) {
    if (this.shelfBooksForPage(pageKey).length === 0 && !this.shelfCaseHeadStays(pageKey)) {
          Column() {
            SymbolGlyph($r('sys.symbol.bookshelf'))
              .fontSize(56)
              .fontColor([this.subTextColor()])
              .opacity(0.5)
              .margin({ bottom: AppSpacing.XL })
            Text('暂无书籍')
              .fontSize(AppFontSize.BODY_LARGE)
              .fontColor(this.subTextColor())
            Text(this.shelfScopeEmptyHint(pageKey))
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .margin({ top: AppSpacing.MD })
            if (this.shelfEmptyShowsImport()) {
              Button() {
                Row({ space: AppSpacing.SM }) {
                  SymbolGlyph($r('sys.symbol.square_and_arrow_down'))
                    .fontSize(18)
                    .fontColor([ThemeRuntime.onFillColor(this.accentColor())])
                  Text('导入本地书')
                    .fontSize(AppFontSize.BODY_LARGE)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
                }
                .padding({ left: 24, right: 24 })
              }
              .type(ButtonType.Capsule)
              .height(44)
              .backgroundColor(this.accentColor())
              .margin({ top: AppSpacing.XXL })
              .accessibilityText('导入本地书')
              .onClick(() => this.startShelfLocalImport())
              Text('WebDAV · OPDS 书库')
                .fontSize(AppFontSize.BODY)
                .fontColor(this.accentColor())
                .height(40)
                .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
                .margin({ top: AppSpacing.SM })
                .accessibilityText('从 WebDAV 或 OPDS 书库导入')
                .onClick(() => {
                  this.shelfMoreMenuPage = 'import';
                  if (this.shelfSoloMenuMode()) {
                    this.openShelfMenuFromSolo('import');
                  } else {
                    this.showShelfMoreMenu = true;
                  }
                })
            }
          }
          .width('100%')
          .height('100%')
          .padding({ top: this.bookshelfTopOverlayHeight(pageKey) })
          .justifyContent(FlexAlign.Center)
        } else {
          Refresh({ refreshing: $$this.isShelfRefreshing, builder: this.shelfRefreshBuilder }) {
            if (this.isBookcaseLayout()) {
              this.shelfBookcaseList(pageKey)
            } else if (this.isTileLayout()) {
              this.shelfTileGrid(pageKey)
            } else {
              List({ scroller: this.shelfListScrollerForPage(pageKey), space: AppSpacing.MD }) {
              ListItem() {
                Row()
                  .height(this.bookshelfTopOverlayHeight(pageKey))
              }

              LazyForEach(this.shelfListBookDataSource(pageKey), (book: Book) => {
                ListItem() {
                  Row() {
                    if (this.isBookMultiSelect) {
                      Toggle({ type: ToggleType.Checkbox, isOn: this.isBookSelected(book.bookUrl) })
                        .selectedColor(this.buttonColor())
                        .margin({ right: AppSpacing.LG })
                        .onChange((isOn: boolean) => {
                          this.setBookSelected(book.bookUrl, isOn);
                        })
                    }
                    Column() {
                      if (this.isCompactLayout()) {
                        this.compactBookContent(book, pageKey)
                      } else {
                        this.looseBookContent(book, pageKey)
                      }
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                    .backgroundColor(this.shelfListCardColor())
                    .borderRadius(ThemeRuntime.mediumRadius())
                    .clip(true)
                    .border({ width: ThemeRuntime.glassBorderWidth(), color: this.glassBorderColor() })
                    .shadow({ radius: ThemeRuntime.glassShadowRadius(), color: this.glassShadowColor(), offsetX: ThemeRuntime.glassShadowOffsetX(), offsetY: ThemeRuntime.glassShadowOffsetY() })
                    .gesture(
                      LongPressGesture({ repeat: false })
                        .onAction((event: GestureEvent) => {
                          if (!this.isBookMultiSelect) {
                            this.showBookActions(book, event);
                          }
                        })
                    )
                    .onClick((event: ClickEvent) => {
                      if (this.consumeShelfSwipeClick()) {
                        return;
                      }
                      if (this.isBookMultiSelect) {
                        this.toggleSelectedBook(book.bookUrl);
                        return;
                      }
                      this.openShelfBook(book, event.windowX, event.windowY);
                    })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  .id(this.shelfCardElementId(book, this.shelfCoverScope(pageKey, false)))
                  .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
                  .scale({ x: this.isShelfBookDissolving(book.bookUrl) ? 0.96 : 1,
                    y: this.isShelfBookDissolving(book.bookUrl) ? 0.96 : 1 })
                  .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
                  .hitTestBehavior(this.isShelfBookDissolving(book.bookUrl) ? HitTestMode.None : HitTestMode.Default)
                }
              }, (book: Book) => this.shelfBookRenderKey(book, `list_${pageKey}`))

              ListItem() {
                Column()
                  .height(this.bookshelfListBottomInset())
              }
            }
            .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
            .width('100%')
            .height('100%')
            .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
            .backgroundColor(this.shelfSurfaceColor())
            .enableScrollInteraction(!this.shelfReturnScrollLocked)
            .onAppear(() => this.restoreShelfPageScroll(pageKey, false))
            .onDidScroll((delta: number) => {
              this.shelfScrolledAt = Date.now();
              if (pageKey === this.shelfPageKey()) {
                const page = this.shelfCategoryPage(pageKey);
                page.listOffset = page.listScroller.currentOffset().yOffset;
                this.onShelfListScroll(delta, page.listOffset,
                  BookshelfPage.pastScrollEnd(page.listScroller, page.listOffset));
              }
            })
            .onScrollStop(() => {
              this.shelfScrolledAt = 0;
              if (pageKey === this.shelfPageKey()) this.onShelfListScrollStop(this.shelfListScrollerForPage(pageKey).currentOffset().yOffset);
            })
              .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
            }
          }
          .layoutWeight(1)
          .backgroundColor(this.shelfSurfaceColor())
          .refreshOffset(SHELF_REFRESH_TRIGGER_OFFSET)
          .onStateChange((state: RefreshStatus) => {
            if (pageKey === this.shelfPageKey()) this.updateShelfRefreshPrompt(state);
          })
          .onOffsetChange((offset: number) => {
            if (pageKey !== this.shelfPageKey()) return;
            this.shelfRefreshPullOffset = offset;
            this.pullShelfCaseWithRefresh(offset, pageKey);
            this.trackShelfRefreshPullOffset(offset);
            this.revealShelfChromeOnPull(offset);
          })
          .onRefreshing(() => {
            if (pageKey === this.shelfPageKey()) this.onShelfPullRefresh();
          })
          // 长按书与书之间的空白处：书、文件夹、问候语各自的长按在子组件上，先于这里响应。
          .gesture(LongPressGesture({ repeat: false }).onAction((event: GestureEvent) => this.onShelfBlankLongPress(event)))
        }
  }

  /**
   * 外层的长按：书柜里书、书盒、摆件的长按是“拿起再拖”的连续手势，拿起以后要等拖动或松手才算完，
   * 外层这个 500ms 的长按照样会到点触发。刚在一件东西上长按过（或正拖着）就不是长按空白处。
   */
  onShelfBlankLongPress(event?: GestureEvent): void {
    if (this.shelfCaseDrag || this.shelfDecoDrag || this.shelfCaseDragPiece || this.shelfDecoDragKind) return;
    if (Date.now() - this.shelfPiecePressAt < 1500) return;
    this.showShelfBlankMenu(event);
  }

  /**
   * 书架空白处长按：换书架背景、进书架设置。书柜每层空位散开、按在某一层上时，再多两项：这一层靠左收拢、重新散开
   * （每点一次换一种散法）。
   */
  async showShelfBlankMenu(event?: GestureEvent): Promise<void> {
    if (this.isBookMultiSelect || this.tileGroupAnimating) return;
    const pageKey = this.shelfPageKey();
    const row = BookshelfDisplaySettingsStore.normalizeBookcaseSpacing(this.bookshelfBookcaseSpacing) !== 'left' &&
      this.shelfCaseCanArrange(pageKey) ? this.shelfCaseRowAt(event, pageKey) : -1;
    const color = this.primaryTextColor();
    try {
      const result = row >= 0 ? await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: '书架',
        buttons: [{ text: '更换书架背景', color: color }, { text: '书架设置', color: color },
          { text: '这一层靠左收拢', color: color }, { text: '这一层重新散开', color: color }]
      }) : await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: '书架',
        buttons: [{ text: '更换书架背景', color: color }, { text: '书架设置', color: color }]
      });
      if (result.index >= 2) {
        this.respaceShelfCaseRow(pageKey, row, result.index === 3);
        return;
      }
      router.pushUrl({ url: result.index === 0 ? 'pages/ShelfBackdropSettings' : 'pages/BookshelfSettings' });
    } catch (_) {
    }
  }

  /** 长按处是书柜的哪一层（拿手指的窗口坐标比各层的位置，层上方的空隙也算这一层）；没按在层上返回 -1。 */
  shelfCaseRowAt(event: GestureEvent | undefined, pageKey: string): number {
    const finger = event && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (!finger || !this.isBookcaseLayout()) return -1;
    const ui = this.getUIContext();
    const count = this.shelfCaseRowDataSource(pageKey).shelfCount();
    for (let row = 0; row < count; row++) {
      try {
        const rect = ui.getComponentUtils().getRectangleById(this.shelfCaseRowId(row, pageKey));
        if (rect.size.width <= 0 || rect.size.height <= 0) continue;
        const top = ui.px2vp(rect.windowOffset.y);
        if (finger.globalY >= top - ShelfBookcaseLayout.ROW_GAP && finger.globalY <= top + ui.px2vp(rect.size.height)) {
          return row;
        }
      } catch (_) {
        // 这一层没建出来（滚出了屏幕）。
      }
    }
    return -1;
  }

  /**
   * 一层靠左收拢（scatter 为 false）或重新散开：这一页记下的空位里只换这一层的，其余各层照眼前的位置记下。
   * 不在手动排序时和拖动一样先改成手动排序。
   */
  respaceShelfCaseRow(pageKey: string, row: number, scatter: boolean): void {
    this.pushBackShelfCasePrePull();
    const source = this.shelfCaseRowDataSource(pageKey);
    const planner = source.planner;
    const rows = source.keyRows();
    if (!planner || row < 0 || row >= rows.length) return;
    const gaps = source.gapMap();
    rows[row].forEach((key: string): void => {
      gaps.delete(key);
    });
    if (scatter) {
      planner.scatterGaps(rows[row], row, undefined, Date.now() % 100000 + 1).forEach((gap: number, key: string): void => {
        gaps.set(key, gap);
      });
    }
    const switched = this.sortMode !== 'manual';
    if (switched) this.seedShelfManualOrder();
    ShelfCaseArrangeStore.saveRows(getContext(this), pageKey, rows, gaps);
    if (switched) {
      this.persistShelfSortMode('manual');
      this.reorderShelfForSortMode('manual');
      HdsFeedback.showToast('已改为手动排序');
    } else {
      this.shelfCategoryRevision++;
    }
    this.getUIContext().animateTo({ duration: 320, curve: curves.springMotion(0.36, 0.9) }, (): void => {
      this.shelfCategoryPage(pageKey);
    });
    ReaderHaptics.uiTick();
  }

  @Builder
  shelfGroupSwitcher() {
    Row({ space: AppSpacing.XS }) {
      Text(this.shelfGroupTitle())
        .fontSize(AppFontSize.DISPLAY)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
      SymbolGlyph(this.showShelfGroupMenu ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor([this.showShelfGroupMenu ? this.accentColor() : this.secondaryTextColor()])
      Text(this.shelfHeaderCountText())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.secondaryTextColor())
        .maxLines(1)
        .margin({ left: AppSpacing.XS })
    }
    // 窄屏上右侧按钮放不下时，标题这一段先收缩（分组名省略）。
    .flexShrink(1)
    .height(44)
    .alignItems(VerticalAlign.Center)
    .bindPopup(this.showShelfGroupMenu, this.shelfMenuPopupOptions((): void => {
      this.shelfGroupDropdown()
    }, Placement.BottomLeft, () => {
      this.showShelfGroupMenu = false;
    }))
    .accessibilityText(`${this.shelfGroupTitle()}，切换分组`)
    .onClick(() => {
      this.showShelfGroupMenu = !this.showShelfGroupMenu;
      this.showShelfMoreMenu = false;
      this.showShelfFilterMenu = false;
    })
  }

  /** 陪伴布局右侧的分组图标，弹出与标题下拉相同的分组菜单。 */
  @Builder
  shelfGroupButton() {
    Row() {
      this.shelfHeaderCircleButton($r('sys.symbol.folder'), this.showShelfGroupMenu || this.shelfBaseGroupId() !== 0,
        `切换分组，当前${this.shelfGroupTitle()}`, () => {
          this.showShelfGroupMenu = !this.showShelfGroupMenu;
          this.showShelfMoreMenu = false;
          this.showShelfFilterMenu = false;
        })
    }
    .margin({ right: 10 })
    .bindPopup(this.showShelfGroupMenu, this.shelfMenuPopupOptions((): void => {
      this.shelfGroupDropdown()
    }, Placement.BottomRight, () => {
      this.showShelfGroupMenu = false;
    }))
  }

  /**
   * 分组下拉菜单里置顶分组排在前面，其余保持原有顺序。书全在另一侧书架（普通/隐私）的分组不列出，
   * 免得整组移入隐私书架后普通书架的菜单里还露着组名；空分组和当前所在的分组照常列出。
   */
  shelfGroupsPinnedFirst(): BookGroup[] {
    const privateScope = this.shelfScope === 'private';
    const here = new Set<number>();
    const there = new Set<number>();
    for (const book of this.allBooks) {
      if (book.group > 0) (book.isPrivate === privateScope ? here : there).add(book.group);
    }
    const groups = this.shelfGroups.filter((group: BookGroup): boolean => here.has(group.groupId) ||
      !there.has(group.groupId) || group.groupId === this.activeShelfGroupId);
    const pinned = groups.filter((group: BookGroup): boolean => group.pinned === true);
    if (pinned.length === 0) return groups;
    return pinned.concat(groups.filter((group: BookGroup): boolean => group.pinned !== true));
  }

  /** 书架标题栏上的分组名（书架底层那一层所在的分组）。 */
  shelfGroupTitle(): string {
    const groupId = this.shelfBaseGroupId();
    if (groupId === 0) {
      return '书架';
    }
    if (groupId === -1) {
      return '未分组';
    }
    return this.activeShelfGroupName();
  }

  @Builder
  shelfGroupDropdown() {
    Column() {
      Scroll() {
        Column({ space: AppSpacing.XXS }) {
          this.shelfGroupMenuItem('全部书籍', 0)
          ForEach(this.shelfGroupsPinnedFirst(), (group: BookGroup) => {
            this.shelfGroupMenuItem(group.groupName, group.groupId, group)
          }, (group: BookGroup) => `${group.groupId}_${group.groupName}_${group.pinned ? '1' : '0'}`)
          this.shelfGroupMenuItem('未分组', -1)
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: 320 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS, left: 12, right: 12 })

      Row({ space: AppSpacing.SM }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(18)
          .fontColor([this.accentColor()])
        Text('新建分组')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.accentColor())
      }
      .width('100%')
      .height(BookshelfPage.MENU_ITEM_HEIGHT)
      .padding({ left: 12, right: 12 })
      .borderRadius(this.shelfMenuItemRadius())
      .onClick(() => {
        this.showShelfGroupMenu = false;
        this.openAddBookGroupDialog();
      })

      if (this.shelfGroups.length > 0) {
        Text('长按分组可置顶、重命名或删除')
          .fontSize(AppFontSize.MICRO)
          .fontColor(this.secondaryTextColor())
          .width('100%')
          .padding({ left: 12, top: AppSpacing.XXS, bottom: AppSpacing.XS })
      }
    }
    .width(220)
    .padding(BookshelfPage.MENU_PADDING)
  }

  @Builder
  shelfGroupMenuItem(label: string, groupId: number, group?: BookGroup) {
    Row({ space: AppSpacing.SM }) {
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(this.activeShelfGroupId === groupId ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeShelfGroupId === groupId ? this.accentColor() : this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (group?.pinned) {
        SymbolGlyph($r('sys.symbol.pin'))
          .fontSize(13)
          .fontColor([this.secondaryTextColor()])
          .accessibilityText('已置顶')
      }
      Text(`${this.shelfGroupBookCount(groupId)}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.secondaryTextColor())
      if (this.activeShelfGroupId === groupId) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([this.accentColor()])
      }
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .backgroundColor(this.activeShelfGroupId === groupId ? this.selectedSoftBackgroundColor() : '#00000000')
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.showShelfGroupMenu = false;
      this.selectShelfGroup(groupId);
    })
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction((event: GestureEvent) => {
          if (!group) {
            return;
          }
          this.captureContextMenuAnchor(event);
          this.showShelfGroupMenu = false;
          this.pendingBookGroup = group;
          this.showBookGroupActionMenu = true;
        })
    )
  }

  /** 菜单里每个分组的本数：只看当前是普通还是隐私书架，不受类型和筛选影响。 */
  shelfGroupBookCount(groupId: number): number {
    const privateScope = this.shelfScope === 'private';
    let count = 0;
    for (const book of this.allBooks) {
      if (book.isPrivate !== privateScope) continue;
      if (groupId === 0 || (groupId === -1 ? book.group <= 0 : book.group === groupId)) {
        count++;
      }
    }
    return count;
  }

  /** 书架根视图（平铺/陪伴、不在搜索）且这一页确实有文件夹时才给“展开文件夹”开关。 */
  showsMultiSelectExpandSwitch(): boolean {
    const key = this.shelfPageKey();
    if (!this.isTileLayout() || this.tileGroupFoldersOff() || this.pageGroupId(key) !== 0 ||
      this.shelfAppliedSearchKeyword) return false;
    return this.getTileFolderGroups(this.shelfBooksForPage(key)).length > 0;
  }

  multiSelectTitleText(): string {
    return `已选 ${this.selectedBookUrls.length} 本`;
  }

  /** “展开文件夹”胶囊的宽度：悬浮材质只接受具体数值，按开关 + 间距 + 五个汉字 + 两侧留白算。 */
  multiSelectExpandCapsuleWidth(): number {
    return 15 + 28 + 7 + AppFontSize.BODY * 5 + 15;
  }

  multiSelectFoldersCollapsed(): boolean {
    return this.showsMultiSelectExpandSwitch() && !this.multiSelectExpandFolders;
  }

  /** 收着文件夹时按钮写“全选外层”，免得以为连文件夹里的也选了。 */
  multiSelectToggleAllText(): string {
    if (this.areAllBooksSelected()) return '取消全选';
    return this.multiSelectFoldersCollapsed() ? '全选外层' : '全选';
  }

  /**
   * 多选工具行：已选本数放在大标题里，这一行只放两颗沉浸光感胶囊（与右上角“取消”同一种材质），
   * 主题背景图和滚过去的封面上也看得清。左边“展开文件夹”只在书架根视图有文件夹时出现。
   */
  @Builder
  bookSelectionStatusBar() {
    Row() {
      if (this.showsMultiSelectExpandSwitch()) {
        ImmersiveMaterialSurface({
          surfaceWidth: this.multiSelectExpandCapsuleWidth(),
          surfaceHeight: ImmersiveHeaderAction.SIZE,
          darkMode: this.appDarkMode,
          fallbackColor: ThemeRuntime.cardColor(this.appDarkMode),
          glowColor: `#40${ThemeRuntime.accentColor(this.appDarkMode).substring(1)}`
        }) {
          Row({ space: 7 }) {
            Stack({ alignContent: this.multiSelectExpandFolders ? Alignment.End : Alignment.Start }) {
              Column()
                .width(12)
                .height(12)
                .borderRadius(6)
                .backgroundColor(this.multiSelectExpandFolders ? ThemeRuntime.onFillColor(this.accentColor()) : '#FFFFFF')
                .shadow({ radius: 2, color: '#33000000', offsetY: 1 })
            }
            .width(28)
            .height(16)
            .padding(2)
            .borderRadius(8)
            .backgroundColor(this.multiSelectExpandFolders ? this.accentColor() :
              (this.appDarkMode ? '#4DFFFFFF' : '#33000000'))
            .animation({ duration: 160, curve: Curve.FastOutSlowIn })

            Text('展开文件夹')
              .fontSize(AppFontSize.BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.primaryTextColor())
              .maxLines(1)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityGroup(true)
          .accessibilityText('展开文件夹')
          .accessibilityRole(AccessibilityRoleType.TOGGLER)
          .accessibilityChecked(this.multiSelectExpandFolders)
          .onClick(() => this.toggleMultiSelectExpandFolders())
        }
      }

      Blank()

      ImmersiveHeaderAction({
        label: this.multiSelectToggleAllText(),
        tint: this.accentColor(),
        onTap: () => this.toggleAllBooks()
      })
    }
    .width('100%')
    .height(42)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    .alignItems(VerticalAlign.Center)
  }

  /** 底栏上方的提示：有选中的书不在眼前这一页（收在文件夹里或在别的分组页），批量操作会一起处理。 */
  multiSelectOffscreenHint(): string {
    const offscreen = this.multiSelectOffscreenBooks();
    if (offscreen.length === 0) return '';
    return `另有 ${offscreen.length} 本选中的书在${this.multiSelectPlacesText(offscreen)}，操作会一起处理`;
  }

  /** 多选底栏：共用的多选底栏放“分组 / 删除 / 更多”，“另有 N 本…”提示浮在底栏上方。 */
  @Builder
  bookMultiSelectBar() {
    Column({ space: AppSpacing.SM }) {
      if (this.multiSelectOffscreenHint().length > 0) {
        Column() {
          Text(this.multiSelectOffscreenHint())
            .width('100%')
            .fontSize(AppFontSize.CAPTION)
            .lineHeight(18)
            .fontColor(this.secondaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: 6, bottom: 6 })
            .borderRadius(8)
            .backgroundColor(this.cardColor())
        }
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
      }
      // “更多”菜单挂在底栏外层，TopRight 正好指向最右边的“更多”。
      Column() {
        MultiSelectActionBar({
          actions: this.bookMultiSelectActions(),
          bottomInset: this.navBarHeight,
          onAction: (key: string) => this.onBookMultiSelectAction(key)
        })
      }
      .width('100%')
      .bindPopup(this.isBookMultiSelect && this.showMultiSelectMoreMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
        this.multiSelectMoreMenu()
      }, Placement.TopRight, this.appDarkMode, this.accentColor(), () => {
        this.showMultiSelectMoreMenu = false;
      }))
    }
    .width('100%')
    .alignSelf(ItemAlign.End)
  }

  bookMultiSelectActions(): MultiSelectBarAction[] {
    const any = this.selectedBookUrls.length > 0;
    return [
      MultiSelectBarAction.of('group', '分组', $r('sys.symbol.folder'), any),
      MultiSelectBarAction.of('delete', '删除', $r('sys.symbol.trash'), any, true),
      MultiSelectBarAction.of('more', '更多', $r('sys.symbol.more'), any)
    ];
  }

  onBookMultiSelectAction(key: string): void {
    if (this.selectedBookUrls.length === 0) return;
    if (key === 'group') {
      this.groupPickerSingleBookUrl = '';
      this.showBookGroupPicker = true;
    } else if (key === 'delete') {
      this.openBatchDeleteDialog();
    } else if (key === 'more') {
      this.showMultiSelectMoreMenu = true;
    }
  }

  /** 多选底栏“更多”菜单：系统菜单贴着按钮向上弹出。 */
  @Builder
  multiSelectMoreMenu() {
    Scroll() {
      Column() {
        if (this.privateShelfEnabled) {
          this.contextActionItem(this.shelfScope === 'private' ? $r('sys.symbol.lock_open') : $r('sys.symbol.lock'),
            this.shelfScope === 'private' ? '取消隐私' : '标记为隐私', this.primaryTextColor(), () => {
              this.showMultiSelectMoreMenu = false;
              this.setSelectedBooksPrivate(this.shelfScope !== 'private');
            })
        }
        // 选中的书里没有网络书籍时置灰且不可点。
        this.contextActionItem($r('sys.symbol.arrow_left_arrow_right'), '自动换源',
          this.selectedWebBooks().length > 0 ? this.primaryTextColor() : this.subTextColor(), () => {
            const targets = this.selectedWebBooks();
            if (targets.length === 0) return;
            this.showMultiSelectMoreMenu = false;
            this.exitBookMultiSelect();
            this.startBatchSourceSwitch(targets);
          })
        // 选中的书里没有本地书籍时置灰且不可点。
        this.contextActionItem($r('sys.symbol.arrow_right_up_and_square'), '保存源文件',
          this.selectedLocalBooks().length > 0 ? this.primaryTextColor() : this.subTextColor(), () => {
            if (this.selectedLocalBooks().length === 0) return;
            this.showMultiSelectMoreMenu = false;
            this.openBatchExportDialog();
          })

      }
      .width('100%')
    }
    .width(176)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  /** 书籍长按菜单：系统菜单，API 26+ 挂沉浸光感材质。 */
  @Builder
  bookActionMenu() {
    Scroll() {
      Column() {
        if (this.pendingActionBook && this.isBookcaseLayout() && !BookTypeSupport.isAudio(this.pendingActionBook)) {
          if (this.bookActionPoseOpen) {
            this.shelfCasePosePane(this.pendingActionBook)
          } else {
            this.shelfCasePoseRow(this.pendingActionBook)
          }
        }
        if (this.pendingActionBook && !this.bookActionPoseOpen) {
          if (this.hasShelfRefreshError(this.pendingActionBook) && !LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.shelfRefreshErrorAction(this.shelfRefreshErrorReason(this.pendingActionBook))
          }
          if (!LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.shelfCheckUpdateAction(this.pendingActionBook.canUpdate)
          }
          this.contextActionItem($r('sys.symbol.info_circle'), '查看书籍详情', this.primaryTextColor(), () => {
            if (this.pendingActionBook) {
              const book = this.pendingActionBook;
              this.closeBookActions();
              this.openShelfBookDetail(book);
            }
          })
          this.contextActionItem($r('sys.symbol.pin'), this.pendingActionBook.isPinned ? '取消置顶' : '置顶',
            this.primaryTextColor(), () => {
              if (this.pendingActionBook) {
                const book = this.pendingActionBook;
                this.closeBookActions();
                this.toggleBookPinned(book);
              }
            })
          if (!LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.contextActionItem($r('sys.symbol.arrow_left_arrow_right'), '换源', this.primaryTextColor(), () => {
              if (this.pendingActionBook) {
                const book = this.pendingActionBook;
                this.closeBookActions();
                this.openShelfChangeSource(book);
              }
            })
          }
          if (!LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.contextActionItem($r('sys.symbol.download'), '缓存', this.primaryTextColor(), () => {
              if (this.pendingActionBook) {
                const book = this.pendingActionBook;
                this.showActionDialog = false;
                setTimeout(() => {
                  this.openCacheDialog(book);
                }, 0);
              }
            })
          }
          PopupMenuAction($r('sys.symbol.picture'), '单独设置封面', this.primaryTextColor(), () => {
            this.bookActionCoverExpanded = !this.bookActionCoverExpanded;
          }, true, this.bookActionCoverExpanded ? '▾' : '▸', this.subTextColor())
          if (this.bookActionCoverExpanded) {
            Column() {
              this.contextActionItem($r('sys.symbol.picture_badge_arrow_down'), '获取网络封面', this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.closeBookActions();
                  this.openNetworkCoverPicker(book);
                }
              })
              this.contextActionItem($r('sys.symbol.picture_badge_arrowshape_turn_right_up'), '上传本地图片', this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.closeBookActions();
                  setTimeout(() => {
                    this.pickLocalBookCover(book);
                  }, 0);
                }
              })
              this.contextActionItem($r('sys.symbol.square_grid_2x2'), '从图集选择', this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.closeBookActions();
                  this.openGalleryCoverPicker(book);
                }
              })
            }
            .width('100%')
            .padding({ left: 16 })
          }
          if (this.pendingActionBook.customCoverUrl) {
            this.contextActionItem($r('sys.symbol.minus_circle'), '恢复默认封面',
              this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.closeBookActions();
                  this.restoreDefaultBookCover(book);
                }
              })
          }
          if (LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.contextActionItem($r('sys.symbol.doc_text'), '获取网络简介', this.primaryTextColor(), () => {
              if (this.pendingActionBook) {
                const book = this.pendingActionBook;
                this.closeBookActions();
                this.openNetworkIntroPicker(book);
              }
            })
            if (this.pendingActionBook.customIntro) {
              this.contextActionItem($r('sys.symbol.arrow_counterclockwise'), '恢复原简介', this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.closeBookActions();
                  this.restoreOriginalIntro(book);
                }
              })
            }
          }
          if (LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.contextActionItem($r('sys.symbol.square_and_pencil'), '编辑书籍信息',
              this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  this.editingBookName = this.pendingActionBook.name;
                  this.editingBookAuthor = this.pendingActionBook.author;
                  this.editingBookIntro = this.pendingActionBook.customIntro ||
                    NetworkIntroSearch.cleanIntro(this.pendingActionBook.intro);
                  this.editingIntroFilledText = '';
                  this.editingIntroFilledSource = '';
                  this.showActionDialog = false;
                  this.openEditBookInfoDialog();
                }
              })
          }
          if (LocalBookService.isLocalBook(this.pendingActionBook)) {
            this.contextActionItem($r('sys.symbol.arrow_right_up_and_square'), '保存源文件',
              this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.showActionDialog = false;
                  setTimeout(() => {
                    this.saveLocalBookSource(book);
                  }, 0);
                }
              })
          }
          this.contextActionItem($r('sys.symbol.folder'), '移动分组', this.primaryTextColor(), () => {
            if (this.pendingActionBook) {
              const bookUrl = this.pendingActionBook.bookUrl;
              this.showActionDialog = false;
              this.pendingActionBook = null;
              this.groupPickerSingleBookUrl = bookUrl;
              this.showBookGroupPicker = true;
            }
          })
          if (this.privateShelfEnabled) {
            this.contextActionItem(this.pendingActionBook.isPrivate ? $r('sys.symbol.lock_open') : $r('sys.symbol.lock'),
              this.pendingActionBook.isPrivate ? '取消隐私' : '标记为隐私', this.primaryTextColor(), () => {
                if (this.pendingActionBook) {
                  const book = this.pendingActionBook;
                  this.closeBookActions();
                  this.toggleBookPrivate(book);
                }
              })
          }
          this.contextActionItem($r('sys.symbol.star'), this.pendingActionHasMark ? '编辑标记' : '添加标记',
            this.primaryTextColor(), () => {
              if (this.pendingActionBook) {
                const book = this.pendingActionBook;
                this.closeBookActions();
                // 等菜单气泡收起再升面板。
                setTimeout(() => {
                  this.openShelfBookMarkSheet(book);
                }, 0);
              }
            })
          this.contextActionItem($r('sys.symbol.bookmark'), '自定义标签', this.primaryTextColor(), () => {
            if (this.pendingActionBook) {
              this.editingTags = BookDisplayHelper.getBookTags(this.pendingActionBook);
              this.tagInput = '';
            }
            this.showActionDialog = false;
            this.openTagDialog();
          })
          this.contextActionItem($r('sys.symbol.checkmark_circle'), '多选', this.primaryTextColor(), () => {
            if (this.pendingActionBook) {
              const bookUrl = this.pendingActionBook.bookUrl;
              this.closeBookActions();
              this.enterBookMultiSelect(bookUrl);
            }
          })
          this.contextActionItem($r('sys.symbol.trash'), '移出书架', ThemeRuntime.dangerColor(this.appDarkMode), () => {
            if (this.pendingActionBook) {
              const book = this.pendingActionBook;
              this.closeBookActions();
              this.showDeleteConfirm(book);
            }
          })
        }

      }
      .width('100%')
    }
    .width(176)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  /** 获取网络封面：半模态弹层，API 26+ 挂沉浸光感材质。 */
  @Builder
  networkCoverSheet() {
    Column() {
      Row() {
        Column() {
          Text('获取网络封面')
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text(`《${this.networkCoverTargetBook?.name || ''}》`)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row({ space: AppSpacing.MD }) {
          Button('自定义链接')
            .height(36)
            .fontSize(AppFontSize.CAPTION)
            .backgroundColor(this.buttonColor())
            .fontColor(ThemeRuntime.onAccentColor())
            .onClick(() => this.openCustomNetworkCoverDialog())
          Button('取消')
            .height(36)
            .backgroundColor(this.inputColor())
            .fontColor(this.primaryTextColor())
            .onClick(() => this.closeNetworkCoverPicker())
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: AppSpacing.MD }) {
        if (this.networkCoverSearching) {
          LoadingProgress()
            .width(18)
            .height(18)
        }
        Text(this.networkCoverStatus || '正在准备搜索...')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(2)
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: AppSpacing.LG, bottom: 10 })

      if (this.networkCoverCandidates.length === 0 && !this.networkCoverSearching) {
        Column({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.square_grid_2x2'))
            .fontSize(42)
            .fontColor([this.subTextColor()])
          Text('未找到可用的网络封面')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
        }
        .width('100%')
        .height(220)
        .justifyContent(FlexAlign.Center)
      } else {
        Grid() {
          ForEach(this.networkCoverCandidates, (candidate: SearchBook) => {
            GridItem() {
              Column() {
                Stack() {
                  Column() {
                    Text((candidate.name || '书').substring(0, 1))
                      .fontSize(28)
                      .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
                  }
                  .width('100%')
                  .aspectRatio(0.72)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor(this.accentColor())

                  Image(this.imageCover(candidate.coverUrl))
                    .width('100%')
                    .height('100%')
                    .objectFit(ImageFit.Cover)
                }
                .width('100%')
                .aspectRatio(0.72)
                .borderRadius(7)
                .clip(true)
                .backgroundColor(this.inputColor())

                Text(candidate.name || '未知书名')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.primaryTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: AppSpacing.SM })
                Text(candidate.originName || candidate.author || '启用书源')
                  .fontSize(AppFontSize.MICRO)
                  .fontColor(this.subTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: AppSpacing.XXS })
              }
              .width('100%')
              .padding(5)
              .borderRadius(ThemeRuntime.mediumRadius())
              .backgroundColor(this.glassCardColor())
              .border({ width: ThemeRuntime.glassBorderWidth(), color: this.glassBorderColor() })
              .onClick(() => this.applyNetworkCover(candidate))
            }
          }, (candidate: SearchBook) => candidate.coverUrl)
          GridItem() {
            Column()
              .height(68)
          }
          .columnStart(0)
          .columnEnd(this.networkCoverColumnCount() - 1)
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .columnsTemplate(this.networkCoverColumnsTemplate())
        .columnsGap(this.networkCoverColumnGap())
        .rowsGap(this.networkCoverRowGap())
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: Math.max(this.navBarHeight, 12) + 12 })
  }

  /** 获取网络简介：与网络封面同款半模态，候选是一段段简介，点开看全文再采用。 */
  @Builder
  networkIntroSheet() {
    Column() {
      Row() {
        Column() {
          Text('获取网络简介')
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text(this.networkIntroSubtitle())
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('取消')
          .height(36)
          .backgroundColor(this.inputColor())
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeNetworkIntroPicker())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: AppSpacing.MD }) {
        if (this.networkIntroSearching) {
          LoadingProgress()
            .width(18)
            .height(18)
        }
        Text(this.networkIntroStatus || '正在准备搜索...')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(2)
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: AppSpacing.LG, bottom: 10 })

      if (this.networkIntroCandidates.length === 0 && !this.networkIntroSearching) {
        Column({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.doc_text'))
            .fontSize(42)
            .fontColor([this.subTextColor()])
          Text('没有找到可用的网络简介')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
        }
        .width('100%')
        .height(220)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: AppSpacing.MD }) {
          ForEach(this.networkIntroCandidates, (candidate: NetworkIntroCandidate) => {
            ListItem() {
              this.networkIntroCard(candidate)
            }
          }, (candidate: NetworkIntroCandidate) =>
            `${candidate.key}_${candidate.sourceCount}_${candidate.completed ? 1 : 0}_${candidate.authorMatched ? 1 : 0}`)
          ListItem() {
            Column()
              .height(68)
          }
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: Math.max(this.navBarHeight, 12) + 12 })
  }

  @Builder
  networkIntroCard(candidate: NetworkIntroCandidate) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Text(candidate.book.originName || '启用书源')
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        if (this.networkIntroTargetHasAuthor()) {
          Text(candidate.authorMatched ? '作者一致' : '仅书名一致')
            .fontSize(AppFontSize.MICRO)
            .fontWeight(FontWeight.Medium)
            .fontColor(candidate.authorMatched ? ThemeRuntime.successColor(this.appDarkMode) :
              ThemeRuntime.warningColor(this.appDarkMode))
            .backgroundColor(candidate.authorMatched ? ThemeRuntime.successSurfaceColor(this.appDarkMode) :
              this.inputColor())
            .borderRadius(5)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .flexShrink(0)
        }
        if (candidate.sourceCount > 1) {
          Text(`另 ${candidate.sourceCount - 1} 个书源相同`)
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.subTextColor())
            .maxLines(1)
            .flexShrink(0)
        }
        Blank()
        Text(`${candidate.intro.length} 字`)
          .fontSize(AppFontSize.MICRO)
          .fontColor(this.subTextColor())
          .flexShrink(0)
      }
      .width('100%')

      Text(candidate.book.author ? `${candidate.book.name} · ${candidate.book.author}` : candidate.book.name)
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(candidate.intro)
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(20)
        .fontColor(this.networkIntroExpandedKey === candidate.key ? this.primaryTextColor() : this.secondaryTextColor())
        .maxLines(this.networkIntroExpandedKey === candidate.key ? 400 : 3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (this.networkIntroFetchingKey === candidate.key) {
        Row({ space: 6 }) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(this.accentColor())
          Text('正在读取完整简介…')
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.accentColor())
        }
        .width('100%')
      }

      if (this.networkIntroExpandedKey === candidate.key) {
        Row({ space: AppSpacing.MD }) {
          if (this.networkIntroMode === 'apply' && this.networkIntroHasCover(candidate)) {
            Row({ space: 6 }) {
              Checkbox()
                .select(this.networkIntroUseCover)
                .selectedColor(this.buttonColor())
                .width(16)
                .height(16)
                .onChange((value: boolean) => {
                  this.networkIntroUseCover = value;
                })
              Text('同时用这本的封面')
                .fontSize(AppFontSize.MICRO)
                .fontColor(this.secondaryTextColor())
                .onClick(() => {
                  this.networkIntroUseCover = !this.networkIntroUseCover;
                })
            }
          }
          Blank()
          Button(this.networkIntroMode === 'fill' ? '填入简介' : '使用这段简介')
            .height(32)
            .fontSize(AppFontSize.CAPTION)
            .backgroundColor(this.buttonColor())
            .fontColor(ThemeRuntime.onAccentColor())
            .enabled(this.networkIntroFetchingKey !== candidate.key)
            .opacity(this.networkIntroFetchingKey === candidate.key ? 0.45 : 1)
            .onClick(() => this.applyNetworkIntro(candidate))
        }
        .width('100%')
        .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.glassCardColor())
    .border({
      width: this.networkIntroExpandedKey === candidate.key ? 1.5 : ThemeRuntime.glassBorderWidth(),
      color: this.networkIntroExpandedKey === candidate.key ? this.accentColor() : this.glassBorderColor()
    })
    .onClick(() => this.expandNetworkIntro(candidate))
  }

  networkIntroSubtitle(): string {
    const book = this.networkIntroTargetBook;
    if (!book) return '';
    const name = this.networkIntroMode === 'fill' ? (this.editingBookName.trim() || book.name) : book.name;
    const author = this.networkIntroMode === 'fill' ? this.editingBookAuthor.trim() : book.author;
    return author ? `《${name}》· ${author}` : `《${name}》`;
  }

  networkIntroTargetHasAuthor(): boolean {
    const book = this.networkIntroTargetBook;
    if (!book) return false;
    return !!(this.networkIntroMode === 'fill' ? this.editingBookAuthor.trim() : book.author);
  }

  networkIntroSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      detents: ['72%', SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      scrollSizeMode: ScrollSizeMode.CONTINUOUS,
      onWillDismiss: (): void => this.closeNetworkIntroPicker(),
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.appDarkMode, this.accentColor());
  }

  networkCoverSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      detents: ['72%', SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      scrollSizeMode: ScrollSizeMode.CONTINUOUS,
      // 只有下滑、点遮罩或返回才走这里；切到自定义链接弹窗是页面主动收起，不清空目标书籍。
      onWillDismiss: (): void => this.closeNetworkCoverPicker(),
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.appDarkMode, this.accentColor());
  }

  galleryCoverSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      detents: ['72%', SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      scrollSizeMode: ScrollSizeMode.CONTINUOUS,
      onWillDismiss: (): void => this.closeGalleryCoverPicker(),
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.appDarkMode, this.accentColor());
  }

  /** 从图集选择：顶部图集胶囊、下面封面网格，点一张即用上；当前显示的那张描边标“当前”。 */
  @Builder
  galleryCoverSheet() {
    Column() {
      Row() {
        Column() {
          Text('从图集选择')
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text(`《${this.galleryCoverTargetBook?.name || ''}》`)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('取消')
          .height(36)
          .backgroundColor(this.inputColor())
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeGalleryCoverPicker())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (!this.galleryCoverHasImages()) {
        Column({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.square_grid_2x2'))
            .fontSize(42)
            .fontColor([this.subTextColor()])
          Text('还没有图集图片')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
          Text('在“书架设置 › 图集管理”里新建图集并导入图片后，就能在这里给单本书选封面。')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .textAlign(TextAlign.Center)
          Button('去图集管理')
            .height(36)
            .fontSize(AppFontSize.CAPTION)
            .backgroundColor(this.buttonColor())
            .fontColor(ThemeRuntime.onAccentColor())
            .margin({ top: AppSpacing.SM })
            .onClick(() => this.openCoverGalleryManager())
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Row({ space: AppSpacing.SM }) {
            ForEach(this.galleryCoverAlbums, (album: CoverAlbum) => {
              Row({ space: 4 }) {
                Text(album.name)
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(album.id === this.galleryCoverAlbumId ? ThemeRuntime.onAccentColor() : this.primaryTextColor())
                Text(`${album.covers.length}`)
                  .fontSize(AppFontSize.MICRO)
                  .fontColor(album.id === this.galleryCoverAlbumId ? ThemeRuntime.onAccentColor() : this.subTextColor())
                  .opacity(album.id === this.galleryCoverAlbumId ? 0.8 : 1)
              }
              .height(30)
              .padding({ left: 12, right: 12 })
              .borderRadius(15)
              .backgroundColor(album.id === this.galleryCoverAlbumId ? this.buttonColor() : this.inputColor())
              .onClick(() => this.selectGalleryCoverAlbum(album.id))
            }, (album: CoverAlbum) => album.id)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')
        .margin({ top: AppSpacing.LG, bottom: 10 })

        if (this.galleryCoverSelectedCount() === 0) {
          Column() {
            Text('这个图集还没有图片')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.secondaryTextColor())
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Grid() {
            LazyForEach(this.galleryCoverSource, (cover: string) => {
              GridItem() {
                Stack({ alignContent: Alignment.TopEnd }) {
                  Image(this.imageCover(cover))
                    .width('100%')
                    .height('100%')
                    .objectFit(ImageFit.Cover)
                    .borderRadius(7)
                    .backgroundColor(this.inputColor())
                  if (this.isGalleryCoverCurrent(cover)) {
                    Text('当前')
                      .fontSize(AppFontSize.MICRO)
                      .fontColor(ThemeRuntime.onAccentColor())
                      .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                      .borderRadius(6)
                      .backgroundColor(this.buttonColor())
                      .margin({ top: 6, right: 6 })
                  }
                }
                .width('100%')
                .aspectRatio(0.72)
                .borderRadius(9)
                .padding(this.isGalleryCoverCurrent(cover) ? 2 : 0)
                .border({ width: this.isGalleryCoverCurrent(cover) ? 2 : 0, color: this.accentColor() })
                .onClick(() => this.applyGalleryCover(cover))
              }
            }, (cover: string) => `${this.galleryCoverAlbumId}|${cover}`)
          }
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .columnsTemplate(this.networkCoverColumnsTemplate())
          .columnsGap(this.networkCoverColumnGap())
          .rowsGap(this.networkCoverRowGap())
          .layoutWeight(1)
          .width('100%')
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: Math.max(this.navBarHeight, 12) + 12 })
  }

  /** 移动到分组：内容高度的半模态弹层。 */
  bookGroupPickerSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      onWillDismiss: (): void => this.closeBookGroupPicker(),
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.appDarkMode, this.accentColor());
  }

  @Builder
  batchExportDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('保存源文件').fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Bold).fontColor(this.primaryTextColor())
      Text(`只能保存本地书籍的源文件，缓存书籍无法保存。将导出选中的 ${this.selectedLocalBooks().length} 本本地书籍。`)
        .fontSize(AppFontSize.BODY).fontColor(this.secondaryTextColor()).textAlign(TextAlign.Center)
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode)).fontColor(this.primaryTextColor())
          .onClick(() => this.closeBatchExportDialog())
        Button('确认', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.closeBatchExportDialog();
            this.exportSelectedLocalBooks();
          })
      }.width('100%')
    }
    .padding(22)
  }

  openBatchExportDialog(): void {
    this.batchExportDialogSession.open(this.getUIContext(), (): void => {
      this.batchExportDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示保存源文件弹窗失败:'
    });
  }

  closeBatchExportDialog(): void {
    this.batchExportDialogSession.close(this.getUIContext());
  }

  @Builder
  bookGroupPickerDialog() {
    Column({ space: AppSpacing.SM }) {
      Text('移动到分组')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .height(32)
        .textAlign(TextAlign.Center)
      Scroll() {
        Column({ space: AppSpacing.XS }) {
          this.bookGroupPickerItem('未分组', 0)
          ForEach(this.shelfGroups, (group: BookGroup) => {
            this.bookGroupPickerItem(group.groupName, group.groupId)
          }, (group: BookGroup) => `picker_${group.groupId}`)
          Row({ space: AppSpacing.SM }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(16)
              .fontColor([this.accentColor()])
            Text('新建分组')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.accentColor())
          }
          .width('100%')
          .height(38)
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
          .borderRadius(ThemeRuntime.mediumRadius())
          .backgroundColor(this.glassCardColor())
          .accessibilityText('新建分组并移入')
          .onClick(() => {
            // 只收起弹层、不走 closeBookGroupPicker，单本移动的目标书还要留给新分组用。
            this.showBookGroupPicker = false;
            this.openAddBookGroupDialog(true);
          })
        }
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .constraintSize({ maxHeight: 360 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: Math.max(this.navBarHeight, 12) + 12 })
  }

  @Builder
  bookGroupPickerItem(label: string, groupId: number) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.primaryTextColor())
      .width('100%')
      .height(38)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.mediumRadius())
      .backgroundColor(this.glassCardColor())
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .onClick(() => this.assignSelectedBooksToGroup(groupId))
  }

  @Builder
  addBookGroupDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text(this.addBookGroupThenAssign ? '新建分组并移入' : '新增书籍分组').fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Bold).fontColor(this.primaryTextColor())
      TextInput({ placeholder: '输入分组名称', text: this.newBookGroupName })
        .width('100%').height(42).backgroundColor(DialogStyle.rowFill(this.appDarkMode)).fontColor(this.primaryTextColor())
        .borderRadius(ThemeRuntime.mediumRadius()).onChange((value: string) => this.newBookGroupName = value)
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode)).fontColor(this.primaryTextColor())
          .onClick(() => this.closeAddBookGroupDialog())
        Button(this.addBookGroupThenAssign ? '新建并移入' : '新增', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode)).enabled(!!this.newBookGroupName.trim())
          .onClick(() => this.addShelfBookGroup())
      }.width('100%')
    }    .padding(22)
  }

  openAddBookGroupDialog(thenAssign: boolean = false): void {
    this.addBookGroupThenAssign = thenAssign;
    this.newBookGroupName = '';
    this.showAddBookGroupDialog = true;
    this.addBookGroupDialogSession.open(this.getUIContext(), (): void => {
      this.addBookGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示新增分组弹窗失败:'
    });
  }

  closeAddBookGroupDialog(): void {
    if (this.addBookGroupThenAssign) {
      this.addBookGroupThenAssign = false;
      this.groupPickerSingleBookUrl = '';
    }
    this.showAddBookGroupDialog = false;
    this.addBookGroupDialogSession.close(this.getUIContext());
  }


  @Builder
  bookGroupActionMenu() {
    Scroll() {
      Column() {
        this.contextActionItem($r('sys.symbol.pin'), this.pendingBookGroup?.pinned ? '取消置顶' : '置顶',
          this.primaryTextColor(), () => {
            const group = this.pendingBookGroup;
            this.showBookGroupActionMenu = false;
            if (group) this.toggleBookGroupPinned(group);
          })
        this.contextActionItem($r('sys.symbol.square_and_pencil'), '重命名', this.primaryTextColor(), () => {
          this.renameBookGroupName = this.pendingBookGroup?.groupName || '';
          this.showBookGroupActionMenu = false;
          this.openRenameBookGroupDialog();
        })
        if (this.privateShelfEnabled) {
          // 整组移入先确认（一次动很多本、文件夹会从普通书架消失）；已在隐私书架里验证过身份，移出直接做。
          this.contextActionItem(this.shelfScope === 'private' ? $r('sys.symbol.lock_open') : $r('sys.symbol.lock'),
            this.shelfScope === 'private' ? '移出隐私书架' : '移入隐私书架', this.primaryTextColor(), () => {
              const group = this.pendingBookGroup;
              this.showBookGroupActionMenu = false;
              if (!group) return;
              if (this.shelfScope === 'private') this.setBookGroupPrivate(group, this.bookGroupScopeBooks(group.groupId, true), false);
              else this.openPrivateBookGroupDialog(group);
            })
        }
        this.contextActionItem($r('sys.symbol.trash'), '删除', ThemeRuntime.dangerColor(this.appDarkMode), () => {
          this.pendingDeleteBookGroup = this.pendingBookGroup;
          this.showBookGroupActionMenu = false;
          this.openDeleteBookGroupDialog();
        })

      }
      .width('100%')
    }
    .width(176)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  renameBookGroupDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('重命名分组').fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Bold).fontColor(this.primaryTextColor())
      TextInput({ placeholder: '输入分组名称', text: this.renameBookGroupName })
        .width('100%').height(42).backgroundColor(DialogStyle.rowFill(this.appDarkMode)).fontColor(this.primaryTextColor())
        .borderRadius(ThemeRuntime.mediumRadius()).onChange((value: string) => this.renameBookGroupName = value)
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode)).fontColor(this.primaryTextColor())
          .onClick(() => this.closeRenameBookGroupDialog())
        Button('保存', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode)).enabled(!!this.renameBookGroupName.trim())
          .onClick(() => this.renameShelfBookGroup())
      }.width('100%')
    }    .padding(22)
  }

  openRenameBookGroupDialog(): void {
    this.showRenameBookGroupDialog = true;
    this.renameBookGroupDialogSession.open(this.getUIContext(), (): void => {
      this.renameBookGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示重命名分组弹窗失败:'
    });
  }


  @Builder
  deleteBookGroupDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('删除分组').fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Bold).fontColor(this.primaryTextColor())
      Text(`删除“${this.pendingDeleteBookGroup?.groupName || ''}”后，分组内书籍将移到未分组。`)
        .fontSize(AppFontSize.BODY).fontColor(this.secondaryTextColor()).textAlign(TextAlign.Center)
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode)).fontColor(this.primaryTextColor())
          .onClick(() => this.closeDeleteBookGroupDialog())
        Button('删除', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode)).onClick(() => this.deleteShelfBookGroup())
      }.width('100%')
    }    .padding(22)
  }

  openDeleteBookGroupDialog(): void {
    this.showDeleteBookGroupDialog = true;
    this.deleteBookGroupDialogSession.open(this.getUIContext(), (): void => {
      this.deleteBookGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示删除分组弹窗失败:'
    });
  }

  /** 这个分组里普通书架（privateScope=false）或隐私书架（true）上的书。 */
  bookGroupScopeBooks(groupId: number, privateScope: boolean): Book[] {
    return this.allBooks.filter((book: Book): boolean => book.group === groupId && book.isPrivate === privateScope);
  }

  @Builder
  privateBookGroupDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text(`把“${this.pendingPrivateBookGroup?.groupName || ''}”移入隐私书架？`)
        .fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Bold).fontColor(this.primaryTextColor())
        .textAlign(TextAlign.Center)
      Text(`分组里 ${this.pendingPrivateGroupBooks.length} 本书会一起藏进隐私书架，普通书架不再显示这个文件夹。双击书架顶部可进入隐私书架查看。`)
        .fontSize(AppFontSize.BODY).fontColor(this.secondaryTextColor()).textAlign(TextAlign.Center)
      Row({ space: 6 }) {
        ForEach(this.pendingPrivateGroupBooks.slice(0, 5), (book: Book) => {
          Stack() {
            this.coverView(book, 34, 46, ImageFit.Cover, false, false, '', 3, -1, false, false, false, false)
          }
          .width(34)
          .height(46)
          .borderRadius(3)
          .clip(true)
          .shadow({ radius: 4, color: '#26000000', offsetY: 1 })
        }, (book: Book) => book.bookUrl)
        if (this.pendingPrivateGroupBooks.length > 5) {
          Text(`+${this.pendingPrivateGroupBooks.length - 5}`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.secondaryTextColor())
            .textAlign(TextAlign.Center)
            .width(34)
            .height(46)
            .borderRadius(6)
            .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        }
      }
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode)).fontColor(this.primaryTextColor())
          .onClick(() => this.closePrivateBookGroupDialog())
        Button('移入', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            const group = this.pendingPrivateBookGroup;
            const books = this.pendingPrivateGroupBooks;
            this.closePrivateBookGroupDialog();
            if (group) this.setBookGroupPrivate(group, books, true);
          })
      }.width('100%')
    }
    .padding(22)
  }

  openPrivateBookGroupDialog(group: BookGroup): void {
    const books = this.sortBooks(this.bookGroupScopeBooks(group.groupId, false));
    if (books.length === 0) {
      HdsFeedback.showToast('这个分组在普通书架上没有书');
      return;
    }
    this.pendingPrivateBookGroup = group;
    this.pendingPrivateGroupBooks = books;
    this.privateBookGroupDialogSession.open(this.getUIContext(), (): void => {
      this.privateBookGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示移入隐私书架弹窗失败:',
      onDismiss: () => this.closePrivateBookGroupDialog()
    });
  }

  closePrivateBookGroupDialog(): void {
    this.privateBookGroupDialogSession.close(this.getUIContext());
    this.pendingPrivateBookGroup = null;
    this.pendingPrivateGroupBooks = [];
  }

  /**
   * 整组移入/移出隐私书架：只改当前这一侧书架上这组的书（同“标记为隐私”）。移走后这一侧的文件夹没书了，
   * 先散掉再重读；分组本身、名字和置顶不变，两侧书架共用。
   */
  async setBookGroupPrivate(group: BookGroup, books: Book[], nextPrivate: boolean): Promise<void> {
    const targets = books.filter((book: Book): boolean => book.isPrivate !== nextPrivate);
    if (targets.length === 0) return;
    const dissolve = this.dissolveShelfGroupFolder(group.groupId);
    const db = AppDatabase.getInstance();
    let changed = 0;
    for (const book of targets) {
      try {
        await db.setBookPrivate(book.bookUrl, nextPrivate);
        book.isPrivate = nextPrivate;
        changed++;
      } catch (e) {
        console.error('整组更新书籍隐私状态失败:', book.name, e);
      }
    }
    await dissolve;
    await this.loadBooks();
    // 同删除分组：文件夹格子被拿掉时还会播系统默认的消失转场，消散状态等它结束再清。
    setTimeout(() => {
      this.shelfDissolvingGroupIds = this.shelfDissolvingGroupIds.filter((id: number) => id !== group.groupId);
    }, 600);
    // 桌面“最近阅读”卡片跟着隐私状态变。
    RecentReadCardUpdater.reload(getContext(this) as common.UIAbilityContext).catch((e: Error) => {
      console.warn('刷新最近阅读卡片失败:', e);
    });
    const failed = targets.length - changed;
    const summary = nextPrivate ? `已将 ${changed} 本书移入隐私书架` : `已将 ${changed} 本书移出隐私书架`;
    HdsFeedback.showToast(failed > 0 ? `${summary}，${failed} 本失败` : summary);
  }


  @Builder
  batchDeleteBooksDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('批量删除').fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Bold).fontColor(this.primaryTextColor())
      Text(`确定从书架移除选中的 ${this.selectedBookUrls.length} 本书吗？`)
        .fontSize(AppFontSize.BODY).fontColor(this.secondaryTextColor()).textAlign(TextAlign.Center)
      if (this.multiSelectFolderBreakdownText().length > 0) {
        Text(this.multiSelectFolderBreakdownText())
          .fontSize(AppFontSize.CAPTION).fontColor(this.subTextColor()).textAlign(TextAlign.Center)
          .lineHeight(18).margin({ top: -AppSpacing.SM })
      }
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode)).fontColor(this.primaryTextColor())
          .onClick(() => this.closeBatchDeleteDialog())
        Button('删除', { type: ButtonType.Normal }).layoutWeight(1).height(42).borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode)).onClick(() => this.deleteSelectedBooks())
      }.width('100%')
    }    .padding(22)
  }

  openBatchDeleteDialog(): void {
    this.showBatchDeleteDialog = true;
    this.batchDeleteDialogSession.open(this.getUIContext(), (): void => {
      this.batchDeleteBooksDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示批量删除弹窗失败:'
    });
  }

  closeBatchDeleteDialog(): void {
    this.showBatchDeleteDialog = false;
    this.batchDeleteDialogSession.close(this.getUIContext());
  }

  @Builder
  deleteBookDialogContent() {
    Column() {
      Text('确认删除')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.LG })

      Text(`确定要将《${this.pendingDeleteBook?.name || ''}》从书架移除吗？`)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.secondaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.XXL })

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeDeleteBookDialog())

        Button('删除')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode))
          .onClick(() => {
            if (this.pendingDeleteBook) {
              const book = this.pendingDeleteBook;
              this.closeDeleteBookDialog();
              this.pendingDeleteBook = null;
              this.deleteBook(book);
            }
          })
      }
      .width('100%')
    }
    .padding(AppSpacing.XXXL)
  }

  openDeleteBookDialog(): void {
    this.showDeleteDialog = true;
    this.deleteBookDialogSession.open(this.getUIContext(), (): void => {
      this.deleteBookDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示删除确认弹窗失败:'
    });
  }

  closeDeleteBookDialog(): void {
    this.showDeleteDialog = false;
    this.deleteBookDialogSession.close(this.getUIContext());
  }

  @Builder
  editBookInfoDialogContent() {
    Column() {
      Text('编辑书籍信息')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: 18 })

      Text('书名')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .width('100%')
        .margin({ bottom: AppSpacing.SM })

      TextInput({ placeholder: '请输入书名', text: this.editingBookName })
        .width('100%')
        .height(44)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => {
          this.editingBookName = value;
        })

      Text('作者')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .width('100%')
        .margin({ top: 14, bottom: AppSpacing.SM })

      TextInput({ placeholder: '请输入作者（可留空）', text: this.editingBookAuthor })
        .width('100%')
        .height(44)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => {
          this.editingBookAuthor = value;
        })

      Row({ space: AppSpacing.SM }) {
        Text('简介')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.secondaryTextColor())
        if (this.editingBookIntro.trim()) {
          Text(`${this.editingBookIntro.trim().length} 字`)
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.subTextColor())
        }
        Blank()
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(14)
            .fontColor([this.accentColor()])
          Text('从书源获取')
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
        }
        .padding({ top: 4, bottom: 4, left: 6 })
        .onClick(() => this.searchIntroFromEditDialog())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 10, bottom: AppSpacing.XS })

      TextArea({ placeholder: '暂无简介，可手动填写或从书源获取', text: this.editingBookIntro })
        .width('100%')
        .height(132)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => {
          this.editingBookIntro = value;
        })

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeEditBookInfoDialog())

        Button('保存')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .enabled(!!this.editingBookName.trim())
          .opacity(this.editingBookName.trim() ? 1 : 0.45)
          .onClick(() => this.saveLocalBookInfo())
      }
      .width('100%')
      .margin({ top: 22 })
    }
    .padding(AppSpacing.XXL)
  }

  openEditBookInfoDialog(): void {
    this.showEditBookInfoDialog = true;
    this.editBookInfoDialogSession.open(this.getUIContext(), (): void => {
      this.editBookInfoDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示编辑书籍信息弹窗失败:'
    });
  }

  @Builder
  tagDialogContent() {
    Column() {
      Text('自定义标签')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: 14 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.editingTags, (tag: string, index: number) => {
            Row() {
              Text(tag)
                .fontSize(AppFontSize.BODY)
                .fontColor(BookDisplayHelper.getTagTextColor(index, this.appDarkMode))
              Text('×')
                .fontSize(AppFontSize.BODY)
                .fontColor(BookDisplayHelper.getTagTextColor(index, this.appDarkMode))
                .margin({ left: AppSpacing.SM })
            }
            .padding({ left: 10, right: AppSpacing.MD, top: 5, bottom: 5 })
            .attributeModifier(BookDisplayHelper.getTagModifier(index, this.appDarkMode))
            .margin({ right: AppSpacing.MD, bottom: AppSpacing.MD })
            .onClick(() => {
              this.removeEditingTag(tag);
            })
          })
        }
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Auto)
      .width('100%')
      .constraintSize({ minHeight: 40, maxHeight: 220 })
      .margin({ bottom: AppSpacing.LG })

      Row() {
        TextInput({ placeholder: '输入标签', text: this.tagInput })
          .height(40)
          .layoutWeight(1)
          .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .placeholderColor(this.subTextColor())
          .borderRadius(ThemeRuntime.mediumRadius())
          .onChange((value: string) => {
            this.tagInput = value;
          })

        Button('添加')
          .height(40)
          .margin({ left: AppSpacing.MD })
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.addEditingTag();
          })
      }
      .width('100%')
      .margin({ bottom: 18 })

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.closeTagDialog();
          })

        Button('保存')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.saveCustomTags();
          })
      }
      .width('100%')
    }
    .padding(18)
  }

  openTagDialog(): void {
    this.showTagDialog = true;
    this.tagDialogSession.open(this.getUIContext(), (): void => {
      this.tagDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示自定义标签弹窗失败:'
    });
  }

  closeTagDialog(): void {
    this.showTagDialog = false;
    this.pendingActionBook = null;
    this.tagDialogSession.close(this.getUIContext());
  }

  @Builder
  customCoverDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('使用自定义链接')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Text(`《${this.networkCoverTargetBook?.name || ''}》`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      TextInput({ placeholder: '请输入图片 URL', text: this.customNetworkCoverUrl })
        .type(InputType.Normal)
        .width('100%')
        .height(44)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => {
          this.customNetworkCoverUrl = value;
        })
      Text('仅支持 http 或 https 图片链接，图片是否可用由网络资源决定。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.closeCustomCoverDialog();
            this.showNetworkCoverDialog = true;
          })
        Button('设为封面', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .enabled(/^https?:\/\/[^\s]+$/i.test(this.customNetworkCoverUrl.trim()))
          .onClick(() => this.applyCustomNetworkCover())
      }
      .width('100%')
    }
    .padding(AppSpacing.XXL)
  }

  openCustomCoverDialog(): void {
    this.showCustomNetworkCoverDialog = true;
    // 取消按钮需回退到封面选择面板，蒙层关闭无对应流程，禁用 autoCancel。
    this.customCoverDialogSession.open(this.getUIContext(), (): void => {
      this.customCoverDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示自定义封面弹窗失败:'
    });
  }

  closeCustomCoverDialog(): void {
    this.showCustomNetworkCoverDialog = false;
    this.customCoverDialogSession.close(this.getUIContext());
  }


  selectShelfGroup(groupId: number): void {
    if (this.activeShelfGroupId === groupId) {
      this.applyShelfScope();
      return;
    }
    if (this.shelfScopeSwitchAnimating) {
      return;
    }
    if (this.isTileLayout()) {
      if (!this.tileGroupAnimating) this.changeTileGroup(groupId);
      return;
    }
    const currentIndex = this.shelfGroupOrderIndex(this.activeShelfGroupId);
    const nextIndex = this.shelfGroupOrderIndex(groupId);
    const outgoingX = nextIndex >= currentIndex ? -36 : 36;
    this.animateShelfContentUpdate(() => {
      this.activeShelfGroupId = groupId;
    }, outgoingX);
  }

  shelfGroupOrderIndex(groupId: number): number {
    if (groupId === 0) {
      return 0;
    }
    if (groupId === -1) {
      return this.shelfGroups.length + 1;
    }
    const index = this.shelfGroups.findIndex((group: BookGroup) => group.groupId === groupId);
    return index >= 0 ? index + 1 : 0;
  }

  isTileGroupPage(): boolean {
    return this.isTileLayout() && this.activeShelfGroupId > 0;
  }

  activeShelfGroupName(): string {
    const group = this.shelfGroups.find((item: BookGroup) => item.groupId === this.activeShelfGroupId);
    return group ? group.groupName : '书籍分组';
  }

  captureSharedElementBounds(id: string, fallback: SharedElementBounds | undefined,
    touchX: number, touchY: number, rootId: string = 'bookshelf_motion_root'): SharedElementBounds {
    let measured = fallback;
    try {
      // 滚动不一定触发 onAreaChange；点击时读取真实窗口坐标，避免从旧位置飞出。
      const ui = this.getUIContext();
      const rect = ui.getComponentUtils().getRectangleById(id);
      if (rect.size.width > 0 && rect.size.height > 0) {
        const root = ui.getComponentUtils().getRectangleById(rootId);
        const originX = root.size.width > 0 ? root.windowOffset.x : 0;
        const originY = root.size.height > 0 ? root.windowOffset.y : 0;
        measured = new SharedElementBounds(ui.px2vp(rect.windowOffset.x - originX),
          ui.px2vp(rect.windowOffset.y - originY), ui.px2vp(rect.size.width), ui.px2vp(rect.size.height));
      }
    } catch (error) {
      // LazyForEach 已回收源节点时使用最后有效位置。
    }
    return SharedElementBounds.resolve(measured, touchX, touchY, this.contextViewportWidth, this.contextViewportHeight);
  }

  /**
   * 点分组卡片打开分组页：和隐私书架进出一样整页缩放、交叉淡入淡出，缩放中心是点的这个文件夹。
   */
  openTileGroupPage(groupId: number, pageKey: string, touchX: number, touchY: number): void {
    if (this.tileGroupAnimating || this.consumeShelfSwipeClick()) return;
    this.putBackShelfCaseBook(false);
    this.showShelfGroupMenu = false;
    this.showShelfMoreMenu = false;
    this.showShelfFilterMenu = false;
    const generation = this.beginTileGroupMotion(groupId);
    const folder = this.measureTileGroupRect(this.tileGroupElementId(groupId, pageKey));
    this.tileGroupHasOrigin = folder !== undefined;
    this.tileGroupOriginGroupId = groupId;
    this.tileGroupOriginViewportKey = this.tileGroupViewportKey();
    if (folder) {
      this.tileGroupOriginX = folder.x + folder.width / 2;
      this.tileGroupOriginY = folder.y + folder.height / 2;
    }
    this.zoomTileGroup(groupId, generation, folder !== undefined);
  }

  /** 返回书架：缩回进来时那个文件夹；窗口变了、分组没了或是从菜单进来的，以屏幕中心缩放。 */
  leaveTileGroupPage(): void {
    const target = this.tileGroupBaseGroupId;
    const generation = this.beginTileGroupMotion(target);
    const toFolder = this.tileGroupHasOrigin && this.activeShelfGroupId === this.tileGroupOriginGroupId &&
      this.tileGroupOriginViewportKey === this.tileGroupViewportKey() &&
      this.shelfGroups.some((group: BookGroup): boolean => group.groupId === this.tileGroupOriginGroupId);
    this.zoomTileGroup(target, generation, toFolder);
  }

  /**
   * 从分组菜单等处切换分组：书架打开某个分组时以屏幕中心缩放；分组页里回到书架时若有来处就缩回那个文件夹；
   * 书架底层换个分组（全部 / 未分组）或分组页换个分组时不用开合，直接换。
   */
  changeTileGroup(groupId: number): void {
    if (groupId > 0 && !this.isTileGroupPage()) {
      this.tileGroupHasOrigin = false;
      this.zoomTileGroup(groupId, this.beginTileGroupMotion(groupId), false);
    } else if (groupId <= 0 && this.isTileGroupPage()) {
      this.leaveTileGroupPage();
    } else {
      this.applyTileGroupTarget(groupId);
    }
  }

  /**
   * 开合：两层本来就不带底色和主题背景图（由 shelfBackgroundLayer 常驻垫着），缩放的只有内容。打开时在书架上面建分组页
   * （透明、停在起点），等这一屏封面解码完；返回时把藏着的书架显出来（只排版、不重建），等它画出来。然后两层一口气走完。
   * 建页时主线程堵着、动画也画不出帧（真机实测整段冻住），所以动画不提前开始。
   */
  zoomTileGroup(groupId: number, generation: number, fromFolder: boolean): void {
    const entering = groupId > 0;
    this.tileGroupZoomX = fromFolder ? this.tileGroupOriginX : this.contextViewportWidth / 2;
    this.tileGroupZoomY = fromFolder ? this.tileGroupOriginY : this.contextViewportHeight / 2;
    const run = (): void => {
      this.getUIContext().animateTo({
        duration: entering ? SHELF_GROUP_ZOOM_IN_DURATION : SHELF_GROUP_ZOOM_OUT_DURATION,
        curve: curves.cubicBezierCurve(0.2, 0, 0, 1), expectedFrameRateRange: SHELF_GROUP_FRAME_RATE,
        onFinish: (): void => this.finishTileGroupMotion(generation)
      }, (): void => {
        this.tileGroupShelfScale = entering ? SHELF_GROUP_ZOOM_LARGE : 1;
        this.tileGroupShelfOpacity = entering ? 0 : 1;
        this.tileGroupPageScale = entering ? 1 : SHELF_GROUP_ZOOM_SMALL;
        this.tileGroupPageOpacity = entering ? 1 : 0;
      });
    };
    if (entering) {
      this.tileGroupPageScale = SHELF_GROUP_ZOOM_SMALL;
      this.tileGroupPageOpacity = SHELF_GROUP_PAGE_PREPARE_OPACITY;
      this.beginTileGroupCoverWait(groupId);
      this.applyTileGroupTarget(groupId);
      this.afterTileGroupCoversReady(generation, run);
    } else {
      this.tileGroupShelfScale = SHELF_GROUP_ZOOM_LARGE;
      this.tileGroupShelfOpacity = SHELF_GROUP_PAGE_PREPARE_OPACITY;
      this.applyTileGroupTarget(groupId);
      this.afterTileGroupFrames(generation, 2, run);
    }
  }

  /**
   * 打开分组：封面换成磁盘缓存后在后台解码，分组页建好后等这一屏都解码完再开始动画。同步解码一屏要在主线程上
   * 堵几百毫秒。
   */
  beginTileGroupCoverWait(groupId: number): void {
    this.warmTileGroupCovers(groupId);
    this.tileGroupPendingCovers.clear();
    this.tileGroupAwaitCovers = true;
  }

  /** 分组页挂上的封面（见 coverView）都解码完、再等一帧画出来后执行；没缓存的网络封面不等，最多等 SHELF_GROUP_COVER_WAIT。 */
  afterTileGroupCoversReady(generation: number, run: () => void, maxWait: number = SHELF_GROUP_COVER_WAIT): void {
    const deadline = Date.now() + maxWait;
    const check = (): void => {
      if (this.tileGroupPendingCovers.size === 0 || Date.now() >= deadline) {
        this.tileGroupAwaitCovers = false;
        this.tileGroupPendingCovers.clear();
        this.afterTileGroupFrames(generation, 1, run);
        return;
      }
      this.afterTileGroupFrames(generation, 1, check);
    };
    // 建页这一帧里封面才挂上、登记成待解码。
    this.afterTileGroupFrames(generation, 2, check);
  }

  /** 只登记后台解码的本地封面：同步解码的挂上就画好了，网络封面不等。 */
  noteTileGroupCoverMounted(book: Book, src: string, sync: boolean): void {
    if (this.tileGroupAwaitCovers && !sync && this.coverSyncLoadable(src)) this.tileGroupPendingCovers.add(book.bookUrl);
  }

  tileGroupElementId(groupId: number, pageKey: string): string {
    return `shelf_group_${pageKey}_${groupId}`;
  }

  tileGroupFlyValue(from: number, to: number): number {
    return from + (to - from) * this.tileGroupFlyProgress;
  }

  /** 尺寸、布局或状态栏变了，书架上量到的位置和缓存的落点都作废。 */
  tileGroupViewportKey(): string {
    return `${Math.round(this.contextViewportWidth)}x${Math.round(this.contextViewportHeight)}|` +
      `${this.bookshelfLayoutMode}|${Math.round(this.statusBarHeight)}`;
  }

  /** 相对书架根节点的位置（vp）；量不到时为空，不像 captureSharedElementBounds 那样回退到手指位置。 */
  measureTileGroupRect(id: string): SharedElementBounds | undefined {
    try {
      const ui = this.getUIContext();
      const rect = ui.getComponentUtils().getRectangleById(id);
      if (rect.size.width <= 0 || rect.size.height <= 0) return undefined;
      const root = ui.getComponentUtils().getRectangleById('bookshelf_motion_root');
      const originX = root.size.width > 0 ? root.windowOffset.x : 0;
      const originY = root.size.height > 0 ? root.windowOffset.y : 0;
      return new SharedElementBounds(ui.px2vp(rect.windowOffset.x - originX), ui.px2vp(rect.windowOffset.y - originY),
        ui.px2vp(rect.size.width), ui.px2vp(rect.size.height));
    } catch (error) {
      return undefined;
    }
  }

  /** 关书挪位用的平面封面：按较大那头的尺寸排版，只用缩放平移从 from 走到 to。 */
  makeTileGroupFlyer(book: Book, from: SharedElementBounds, to: SharedElementBounds): TileGroupFlyer {
    const flyer = new TileGroupFlyer();
    const base = from.width >= to.width ? from : to;
    flyer.key = book.bookUrl;
    const cover = this.galleryCoverShown(book);
    flyer.cover = cover ? this.imageCover(cover) : '';
    // 有图时垫和书架封面一样的底色（透明底的封面图露出来的是它），没图时才是首字色块。
    flyer.color = flyer.cover ? this.shelfCoverBackdropColor() : this.getBookColor(book.name);
    flyer.frame = this.activeThemeShelfFrame();
    flyer.initial = book.name ? book.name.substring(0, 1) : '书';
    flyer.width = base.width;
    flyer.height = base.height;
    flyer.fromX = from.x;
    flyer.fromY = from.y;
    flyer.fromScaleX = from.width / base.width;
    flyer.fromScaleY = from.height / base.height;
    flyer.toX = to.x;
    flyer.toY = to.y;
    flyer.toScaleX = to.width / base.width;
    flyer.toScaleY = to.height / base.height;
    return flyer;
  }

  beginTileGroupMotion(targetGroupId: number): number {
    const generation = ++this.tileGroupMotionGeneration;
    // 进出分组页：在分组页里抽出来的书不收回去，3D 的书会留在书架上那一层的位置，把那里的书挡住（真机实测）。
    this.putBackShelfCaseBook(false);
    this.tileGroupAnimating = true;
    this.tileGroupPendingTarget = targetGroupId;
    if (this.tileGroupMotionWatchdog >= 0) clearTimeout(this.tileGroupMotionWatchdog);
    this.tileGroupMotionWatchdog = setTimeout((): void => this.finishTileGroupMotion(generation),
      SHELF_GROUP_MOTION_WATCHDOG);
    return generation;
  }

  /** 切换当前分组。进入分组页时挂上分组页那一层（换了分组就换一套分类页），书架底层记住进来前的分组。 */
  applyTileGroupTarget(groupId: number): void {
    this.tileGroupPendingTarget = -1;
    if (groupId > 0 && this.isTileLayout()) {
      if (this.activeShelfGroupId <= 0) this.tileGroupBaseGroupId = this.activeShelfGroupId;
      this.mountTileGroupLayer(groupId);
    }
    this.activeShelfGroupId = groupId;
  }

  mountTileGroupLayer(groupId: number): void {
    if (this.tileGroupLayerGroupId === groupId) return;
    this.tileGroupPages = new Map();
    this.tileGroupBackdropReveal = 0;
    this.tileGroupLayerGroupId = groupId;
  }

  /** 没在开合时，分组页那一层跟着当前分组：启动时恢复到分组页、书架页重建、换布局、分组被删等都走这里。 */
  syncTileGroupLayer(): void {
    if (this.tileGroupAnimating) return;
    if (this.isTileGroupPage()) {
      this.mountTileGroupLayer(this.activeShelfGroupId);
    } else if (this.tileGroupLayerGroupId > 0) {
      this.tileGroupLayerGroupId = 0;
      this.tileGroupPages = new Map();
    }
  }

  /** 等 frames 帧（0 则立即）后执行；被新一轮动画取代时作废。帧回调拿不到时最多等 80ms。 */
  afterTileGroupFrames(generation: number, frames: number, run: () => void): void {
    if (frames <= 0) {
      run();
      return;
    }
    let done = false;
    let remaining = frames;
    const fire = (): void => {
      if (done || generation !== this.tileGroupMotionGeneration) return;
      done = true;
      run();
    };
    const tick = (): void => {
      remaining--;
      if (remaining > 0) post();
      else fire();
    };
    const post = (): void => {
      try {
        this.getUIContext().postFrameCallback(new ShelfGroupNextFrame(tick));
      } catch (error) {
        fire();
      }
    };
    setTimeout(fire, 80);
    post();
  }

  async snapshotTileGroupElement(id: string, waitRender: boolean = false): Promise<image.PixelMap | undefined> {
    try {
      return waitRender ?
        await this.getUIContext().getComponentSnapshot().get(id, { scale: 1, waitUntilRenderFinished: true }) :
        await this.getUIContext().getComponentSnapshot().get(id);
    } catch (error) {
      return undefined;
    }
  }

  /** 截图从界面上撤下后过一会儿再释放，免得当前帧还在画它。 */
  releaseTileGroupShot(shot: image.PixelMap | undefined): void {
    if (!shot) return;
    setTimeout((): void => {
      shot.release().catch((): void => {});
    }, 300);
  }

  finishTileGroupMotion(generation: number): void {
    if (generation !== this.tileGroupMotionGeneration) return;
    // 收尾后这一轮的迟到回调（首帧、动画结束）一律作废。
    this.tileGroupMotionGeneration++;
    if (this.tileGroupMotionWatchdog >= 0) clearTimeout(this.tileGroupMotionWatchdog);
    this.tileGroupMotionWatchdog = -1;
    // 首帧回调卡住时也要切到用户选的页面，不能一直锁住书架。
    if (this.tileGroupPendingTarget >= 0) this.applyTileGroupTarget(this.tileGroupPendingTarget);
    this.clearTileGroupMotionLayers();
    if (!this.isTileGroupPage()) this.tileGroupHasOrigin = false;
    this.tileGroupAnimating = false;
    // 返回动画走完、画面静止后才卸下分组页那一层，销毁它的那一帧看不出来。
    this.syncTileGroupLayer();
    if (this.tileGroupPendingBack) {
      this.tileGroupPendingBack = false;
      this.exitTileGroupPage();
    }
  }

  /** 背景放回两层里，两层都回到原大、不透明（书架在分组页下面时是藏着的）。 */
  clearTileGroupMotionLayers(): void {
    this.tileGroupShelfScale = 1;
    this.tileGroupPageScale = 1;
    this.tileGroupAwaitCovers = false;
    this.tileGroupPendingCovers.clear();
    this.tileGroupShelfOpacity = 1;
    this.tileGroupPageOpacity = 1;
  }

  cancelTileGroupMotion(): void {
    this.tileGroupMotionGeneration++;
    if (this.tileGroupMotionWatchdog >= 0) clearTimeout(this.tileGroupMotionWatchdog);
    this.tileGroupMotionWatchdog = -1;
    this.tileGroupPendingTarget = -1;
    this.tileGroupPendingBack = false;
    this.clearTileGroupMotionLayers();
    this.tileGroupAnimating = false;
    this.syncTileGroupLayer();
  }

  onTileGroupBackRequested(): void {
    if (this.activeShelfGroupId > 0 || this.tileGroupPendingTarget > 0) this.exitTileGroupPage();
  }

  exitTileGroupPage(): void {
    if (this.tileGroupAnimating) {
      this.tileGroupPendingBack = true;
      return;
    }
    this.showShelfGroupMenu = false;
    this.showShelfMoreMenu = false;
    this.selectShelfGroup(0);
  }

  enterBookMultiSelect(initialBookUrl: string): void {
    this.isBookMultiSelect = true;
    this.multiSelectExpandFolders = false;
    this.selectedBookUrls = initialBookUrl ? [initialBookUrl] : [];
    this.showShelfMoreMenu = false;
    this.showShelfFilterMenu = false;
    this.showShelfGroupMenu = false;
  }

  exitBookMultiSelect(): void {
    this.isBookMultiSelect = false;
    this.selectedBookUrls = [];
    this.showBookGroupPicker = false;
    this.groupPickerSingleBookUrl = '';
    this.showMultiSelectMoreMenu = false;
    this.closeBatchDeleteDialog();
    this.closeBatchExportDialog();
  }

  selectedWebBooks(): Book[] {
    return this.allBooks.filter((book: Book) =>
      this.selectedBookUrls.includes(book.bookUrl) && !LocalBookService.isLocalBook(book));
  }

  selectedLocalBooks(): Book[] {
    return this.allBooks.filter((book: Book) =>
      this.selectedBookUrls.includes(book.bookUrl) && LocalBookService.isLocalBook(book));
  }

  async setSelectedBooksPrivate(nextPrivate: boolean): Promise<void> {
    const urls = [...this.selectedBookUrls];
    const targets = this.allBooks.filter((book: Book) =>
      urls.includes(book.bookUrl) && book.isPrivate !== nextPrivate);
    const db = AppDatabase.getInstance();
    let changed = 0;
    for (const book of targets) {
      try {
        await db.setBookPrivate(book.bookUrl, nextPrivate);
        book.isPrivate = nextPrivate;
        changed++;
      } catch (e) {
        console.error('批量更新书籍隐私状态失败:', book.name, e);
      }
    }
    this.exitBookMultiSelect();
    await this.loadBooks(true);
    RecentReadCardUpdater.reload(getContext(this) as common.UIAbilityContext).catch((e: Error) => {
      console.warn('刷新最近阅读卡片失败:', e);
    });
    const failed = targets.length - changed;
    const summary = nextPrivate ? `已将 ${changed} 本书移入隐私书架` : `已将 ${changed} 本书移出隐私书架`;
    HdsFeedback.showToast(failed > 0 ? `${summary}，${failed} 本失败` : summary);
  }

  async exportSelectedLocalBooks(): Promise<void> {
    const targets = this.selectedLocalBooks();
    if (targets.length === 0) return;
    try {
      const result = await LocalBookService.exportSourceFiles(getContext(this), targets);
      if (!result) return;
      this.exitBookMultiSelect();
      const failed = result.failedNames.length;
      if (result.savedCount === 0) {
        HdsFeedback.showToast('保存失败：源文件不存在或已被清理');
      } else {
        HdsFeedback.showToast(failed > 0 ?
          `已保存 ${result.savedCount} 本书的源文件，${failed} 本失败` :
          `已保存 ${result.savedCount} 本书的源文件`);
      }
    } catch (e) {
      console.error('批量保存本地书籍源文件失败:', e);
      HdsFeedback.showToast(`保存失败：${e instanceof Error ? e.message : String(e)}`);
    }
  }

  closeBookGroupPicker(): void {
    this.showBookGroupPicker = false;
    this.groupPickerSingleBookUrl = '';
  }

  toggleSelectedBook(bookUrl: string): void {
    this.setBookSelected(bookUrl, !this.isBookSelected(bookUrl));
  }

  isBookSelected(bookUrl: string): boolean {
    return this.selectedBookUrls.includes(bookUrl);
  }

  setBookSelected(bookUrl: string, selected: boolean): void {
    if (selected) {
      if (!this.isBookSelected(bookUrl)) {
        this.selectedBookUrls = this.selectedBookUrls.concat([bookUrl]);
      }
      return;
    }
    this.selectedBookUrls = this.selectedBookUrls.filter((url: string) => url !== bookUrl);
  }

  /**
   * “全选”管的书：书架根视图收着文件夹时只算外面这层（未分组的和置顶到外层的），文件夹里的书靠整夹勾选或进去挑；
   * 其余情况（列表布局、分组页、摊开文件夹、搜索）是当前页的书。
   */
  multiSelectVisibleBooks(): Book[] {
    const key = this.shelfPageKey();
    if (this.isTileLayout() && this.shouldUseTileGroupFolders(key)) {
      return this.shelfBooksForPage(key).filter((book: Book): boolean => book.isPinned || book.group <= 0 ||
        !this.shelfGroups.some((group: BookGroup): boolean => group.groupId === book.group));
    }
    return this.isTileLayout() ? this.shelfBooksForPage(key) : this.books;
  }

  multiSelectSelectedCount(books: Book[]): number {
    if (this.selectedBookUrls.length === 0) return 0;
    const selected = new Set<string>(this.selectedBookUrls);
    return books.filter((book: Book): boolean => selected.has(book.bookUrl)).length;
  }

  /** 文件夹的勾选状态：0 一本没选，1 选了一部分，2 全选。 */
  folderSelectState(groupId: number, pageKey: string): number {
    const books = this.getTileGroupBooks(groupId, this.shelfBooksForPage(pageKey));
    const count = this.multiSelectSelectedCount(books);
    if (count === 0) return 0;
    return count >= books.length ? 2 : 1;
  }

  toggleFolderSelection(groupId: number, pageKey: string): void {
    const urls = this.getTileGroupBooks(groupId, this.shelfBooksForPage(pageKey)).map((book: Book): string => book.bookUrl);
    if (urls.length === 0) return;
    if (this.folderSelectState(groupId, pageKey) === 2) {
      const drop = new Set<string>(urls);
      this.selectedBookUrls = this.selectedBookUrls.filter((url: string): boolean => !drop.has(url));
      return;
    }
    const merged = new Set<string>(this.selectedBookUrls);
    urls.forEach((url: string): void => {
      merged.add(url);
    });
    this.selectedBookUrls = Array.from(merged);
  }

  toggleMultiSelectExpandFolders(): void {
    this.multiSelectExpandFolders = !this.multiSelectExpandFolders;
    // 换了排法，回到顶上，免得停在原来位置对不上内容。
    const page = this.shelfCategoryPage(this.shelfPageKey());
    page.tileOffset = 0;
    try {
      page.tileScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    } catch (_) {
      // 网格还没挂上时不用滚。
    }
  }

  /** 选中了但不在当前这一页的书（在收起的文件夹里，或在别的分组页），用于底栏提示和删除确认。 */
  multiSelectOffscreenBooks(): Book[] {
    if (this.selectedBookUrls.length === 0) return [];
    const visible = new Set<string>(this.multiSelectVisibleBooks().map((book: Book): string => book.bookUrl));
    const selected = new Set<string>(this.selectedBookUrls);
    return this.allBooks.filter((book: Book): boolean => selected.has(book.bookUrl) && !visible.has(book.bookUrl));
  }

  /** 选中的书分在哪几个文件夹：“「玄幻」「都市」等 3 个文件夹”，不在文件夹里的记作“书架外层”。 */
  multiSelectPlacesText(books: Book[]): string {
    const names: string[] = [];
    books.forEach((book: Book): void => {
      const group = book.group > 0 ? this.shelfGroups.find((item: BookGroup): boolean => item.groupId === book.group) : undefined;
      const name = group ? `「${group.groupName}」` : '书架外层';
      if (!names.includes(name)) names.push(name);
    });
    if (names.length <= 2) return names.join('');
    return `${names.slice(0, 2).join('')}等 ${names.length} 处`;
  }

  /** 删除确认里“其中 N 本在文件夹里：玄幻 3 本，都市 2 本”。 */
  multiSelectFolderBreakdownText(): string {
    const selected = new Set<string>(this.selectedBookUrls);
    const counts = new Map<number, number>();
    this.allBooks.forEach((book: Book): void => {
      if (!selected.has(book.bookUrl) || book.group <= 0) return;
      if (!this.shelfGroups.some((group: BookGroup): boolean => group.groupId === book.group)) return;
      counts.set(book.group, (counts.get(book.group) ?? 0) + 1);
    });
    if (counts.size === 0) return '';
    let total = 0;
    const parts: string[] = [];
    this.shelfGroups.forEach((group: BookGroup): void => {
      const count = counts.get(group.groupId) ?? 0;
      if (count <= 0) return;
      total += count;
      if (parts.length < 4) parts.push(`${group.groupName} ${count} 本`);
    });
    const more = counts.size > 4 ? ' 等' : '';
    return `其中 ${total} 本在文件夹里：${parts.join('，')}${more}。`;
  }

  areAllBooksSelected(): boolean {
    const books = this.multiSelectVisibleBooks();
    return books.length > 0 && this.multiSelectSelectedCount(books) >= books.length;
  }

  toggleAllBooks(): void {
    const visibleUrls = this.multiSelectVisibleBooks().map((book: Book) => book.bookUrl);
    if (this.areAllBooksSelected()) {
      const drop = new Set<string>(visibleUrls);
      this.selectedBookUrls = this.selectedBookUrls.filter((url: string) => !drop.has(url));
      return;
    }
    // 只加上这一页的书，文件夹里或别的分组页里已经选的保留。
    const merged = new Set<string>(this.selectedBookUrls);
    visibleUrls.forEach((url: string): void => {
      merged.add(url);
    });
    this.selectedBookUrls = Array.from(merged);
  }

  async addShelfBookGroup(): Promise<void> {
    const name = this.newBookGroupName.trim();
    if (!name) return;
    const db = AppDatabase.getInstance();
    const group = await db.addBookGroup(name);
    if (!group) {
      HdsFeedback.showToast('分组名称已存在');
      return;
    }
    const thenAssign = this.addBookGroupThenAssign;
    // 先清标记再关弹窗，关弹窗时不清掉单本移动的目标书。
    this.addBookGroupThenAssign = false;
    this.closeAddBookGroupDialog();
    this.newBookGroupName = '';
    this.shelfGroups = await db.getCustomBookGroups();
    if (thenAssign) {
      await this.assignSelectedBooksToGroup(group.groupId);
      return;
    }
    this.selectShelfGroup(group.groupId);
  }

  closeBookGroupActionMenu(): void {
    this.showBookGroupActionMenu = false;
    this.pendingBookGroup = null;
  }

  closeRenameBookGroupDialog(): void {
    this.showRenameBookGroupDialog = false;
    this.renameBookGroupDialogSession.close(this.getUIContext());
    this.renameBookGroupName = '';
    this.pendingBookGroup = null;
  }

  async renameShelfBookGroup(): Promise<void> {
    const group = this.pendingBookGroup;
    const name = this.renameBookGroupName.trim();
    if (!group || !name) return;
    const renamed = await AppDatabase.getInstance().renameBookGroup(group.groupId, name);
    if (!renamed) {
      HdsFeedback.showToast('分组名称已存在');
      return;
    }
    this.closeRenameBookGroupDialog();
    await this.loadBooks();
    HdsFeedback.showToast('分组已重命名');
  }

  async toggleBookGroupPinned(group: BookGroup): Promise<void> {
    const nextPinned = !group.pinned;
    try {
      await AppDatabase.getInstance().setBookGroupPinned(group.groupId, nextPinned);
      await this.loadBooks();
      HdsFeedback.showToast(nextPinned ? `已置顶分组《${group.groupName}》` : `已取消置顶分组《${group.groupName}》`);
    } catch (e) {
      console.error('更新分组置顶状态失败:', e);
      HdsFeedback.showToast(nextPinned ? '置顶失败' : '取消置顶失败');
    }
  }

  closeDeleteBookGroupDialog(): void {
    this.showDeleteBookGroupDialog = false;
    this.deleteBookGroupDialogSession.close(this.getUIContext());
    this.pendingDeleteBookGroup = null;
    this.pendingBookGroup = null;
  }

  async deleteShelfBookGroup(): Promise<void> {
    const group = this.pendingDeleteBookGroup;
    if (!group) return;
    // 先关掉确认框露出书架，文件夹消散与删库同时进行；播完再重读，里面的书回到未分组。
    this.closeDeleteBookGroupDialog();
    const dissolve = this.dissolveShelfGroupFolder(group.groupId);
    try {
      await AppDatabase.getInstance().deleteBookGroup(group.groupId);
    } catch (e) {
      console.error('删除分组失败:', e);
      await dissolve;
      this.shelfDissolvingGroupIds = this.shelfDissolvingGroupIds.filter((id: number) => id !== group.groupId);
      HdsFeedback.showToast('删除分组失败');
      return;
    }
    if (this.activeShelfGroupId === group.groupId) this.activeShelfGroupId = -1;
    await dissolve;
    await this.loadBooks();
    // 文件夹格子被拿掉时还会播一段系统默认的消失转场，消散状态等它结束再清（同 commitShelfBookRemoval）。
    setTimeout(() => {
      this.shelfDissolvingGroupIds = this.shelfDissolvingGroupIds.filter((id: number) => id !== group.groupId);
    }, 600);
    HdsFeedback.showToast('分组已删除，书籍已移到未分组');
  }

  isShelfGroupDissolving(groupId: number): boolean {
    return this.shelfDissolvingGroupIds.length > 0 && this.shelfDissolvingGroupIds.indexOf(groupId) >= 0;
  }

  /** 当前页上看得见这个文件夹时让它散成颗粒（颜色取文件夹画面的主色），等淡出完再返回；看不见就直接返回。 */
  async dissolveShelfGroupFolder(groupId: number): Promise<void> {
    // 等确认框退场，否则消散被遮罩挡住。
    await sleepMs(240);
    const elementId = this.tileGroupElementId(groupId, this.shelfPageKey());
    const bounds = this.measureTileGroupRect(elementId);
    if (!bounds || bounds.width < 4 || bounds.height < 4) return;
    if (this.contextViewportWidth > 0 && (bounds.x + bounds.width <= 0 || bounds.x >= this.contextViewportWidth)) return;
    if (this.contextViewportHeight > 0 && (bounds.y + bounds.height <= 0 || bounds.y >= this.contextViewportHeight)) return;
    const ui = this.getUIContext();
    const burst = new DeleteParticleBurst();
    burst.x = bounds.x;
    burst.y = bounds.y;
    burst.width = bounds.width;
    burst.height = bounds.height;
    burst.id = DeleteParticles.newId();
    burst.colors = await DeleteParticles.pickColors(ui, elementId,
      this.appDarkMode ? ['#C8CCD2', '#8A9099', '#5F6670'] : ['#5F6670', '#9AA0A6', '#C4C8CE']);
    burst.count = DeleteParticles.particleCount(burst.width, burst.height, 1);
    this.shelfDissolveBursts = [...this.shelfDissolveBursts, burst];
    ui.animateTo({ duration: DeleteParticles.FADE_MS, curve: Curve.EaseIn }, () => {
      this.shelfDissolvingGroupIds = [...this.shelfDissolvingGroupIds, groupId];
    });
    setTimeout(() => {
      this.shelfDissolveBursts = this.shelfDissolveBursts.filter((item: DeleteParticleBurst) => item.id !== burst.id);
    }, DeleteParticles.LAYER_MS);
    await sleepMs(DeleteParticles.FADE_MS);
  }

  async assignSelectedBooksToGroup(groupId: number): Promise<void> {
    const singleBookUrl = this.groupPickerSingleBookUrl;
    const targetUrls = singleBookUrl ? [singleBookUrl] : [...this.selectedBookUrls];
    if (targetUrls.length === 0) return;
    const count = targetUrls.length;
    const db = AppDatabase.getInstance();
    await db.updateBooksGroup(targetUrls, groupId);
    if (this.isBookMultiSelect) {
      this.exitBookMultiSelect();
    } else {
      this.closeBookGroupPicker();
    }
    await this.loadBooks();
    const groupName = groupId === 0 ? '未分组' :
      (this.shelfGroups.find((group: BookGroup) => group.groupId === groupId)?.groupName || '指定分组');
    HdsFeedback.showToast(count === 1 ? `已移动到“${groupName}”` : `已将 ${count} 本书移动到“${groupName}”`);
  }

  async deleteSelectedBooks(): Promise<void> {
    const urls = [...this.selectedBookUrls];
    const targets = this.allBooks.filter((book: Book) => urls.includes(book.bookUrl));
    const db = AppDatabase.getInstance();
    const context = getContext(this);
    // 先关掉确认框露出书架，选中的书在多选状态下原地消散，播完就退出多选、补位。
    // 逐本删库（删前留票夹存根、存统计快照、清章节与缓存）本地书多时要好几秒，不能让书架停在一片空位上等它。
    this.closeBatchDeleteDialog();
    targets.forEach((book: Book) => this.shelfRemovingUrls.add(book.bookUrl));
    await this.dissolveShelfBooks(targets);
    this.exitBookMultiSelect();
    this.commitShelfBookRemoval(urls);
    const failed: Book[] = [];
    const deleted: Book[] = [];
    for (const book of targets) {
      try {
        CloudAutoSync.onBookRemoved(context, book).catch(() => undefined);
        SourceShelfEvents.removed(book);
        // 删库在前：删书前票夹要从本地书文件里留一份封面。
        await db.deleteBook(book.bookUrl, 'bookshelf_batch_delete');
        LocalBookService.deleteLocalBookFiles(context, book).catch(() => undefined);
        deleted.push(book);
      } catch (e) {
        console.error('批量删除书籍失败:', book.bookUrl, e);
        failed.push(book);
      }
    }
    // 封面缓存等删完再清：票夹存根要用它，且此时补位动画早已播完。
    for (const book of deleted) this.deleteBookCoverCache(book);
    targets.forEach((book: Book) => this.shelfRemovingUrls.delete(book.bookUrl));
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    await this.loadBooks();
    HdsFeedback.showToast(failed.length === 0 ? `已删除 ${deleted.length} 本书` :
      `已删除 ${deleted.length} 本，${failed.length} 本删除失败`);
  }


  /** 书架标题行实际生效的收起量：没有可滚动的列表时标题行始终完整显示（分组页的标题栏不收起）。 */
  shelfHeaderCollapseValue(): number {
    return !this.isLoading && this.books.length > 0 && !this.isBookMultiSelect ? this.shelfHeaderCollapse : 0;
  }

  /** 列表越过底部、正在回弹的那一段（内容不够一屏时往上推全在这一段里）。 */
  static pastScrollEnd(scroller: Scroller, offset: number): boolean {
    return offset > 0 && scroller.isAtEnd();
  }

  onShelfListScroll(delta: number, offset: number, pastEnd: boolean = false): void {
    this.shelfLastInteractionAt = Date.now();
    const reveal = CollapsingHeader.backdropReveal(offset);
    if (reveal !== this.shelfHeaderBackdropReveal) this.shelfHeaderBackdropReveal = reveal;
    const scrolled = BookshelfPage.greetingScroll(offset);
    if (scrolled !== this.shelfGreetingScroll) this.shelfGreetingScroll = scrolled;
    if (this.shelfCategoryAnimating) return;
    if (this.shelfImmersiveActive()) {
      // 底部回弹往回走不算往回滑：不然上推刚把底栏收起，回弹又把它放出来，底栏收到一半折回去。
      if (pastEnd && delta < 0) return;
      this.onShelfImmersiveScroll(delta, offset);
      return;
    }
    // 标题行（连带底栏）跟着实际滚动距离收放，越过底部的上推和回弹都不是滚动：
    // 内容不够一屏时，上推会把底栏收起、松手回弹又放出来。
    if (pastEnd) return;
    const next = CollapsingHeader.next(this.shelfHeaderCollapse, delta, offset);
    if (next !== this.shelfHeaderCollapse) {
      this.shelfHeaderCollapse = next;
    }
  }

  /**
   * 沉浸时的滚动。收起量不受列表顶部限制（在顶部往上推也收起），所以按已滚过整段收起距离算。
   * 底栏上滑收起、往回滑放出；按钮行只跟着上滑收起，往回滑不出来，要在顶部下拉（revealShelfChromeOnPull）。
   * 只留菜单按钮时按钮行不收，滚动中变淡。
   */
  onShelfImmersiveScroll(delta: number, offset: number): void {
    const cap = Math.max(offset, CollapsingHeader.DISTANCE);
    const bar = CollapsingHeader.next(this.shelfBarCollapse, delta, cap);
    if (bar !== this.shelfBarCollapse) {
      this.shelfBarCollapse = bar;
      this.reportShelfBarCollapse();
    }
    if (this.bookshelfImmersiveButtons === 'menu') {
      this.markShelfSoloScrolling();
      return;
    }
    if (delta > 0) {
      const next = CollapsingHeader.next(this.shelfHeaderCollapse, delta, cap);
      if (next !== this.shelfHeaderCollapse) {
        this.shelfHeaderCollapse = next;
        this.stopShelfAutoHide();
      }
    }
  }

  /** 沉浸书架生效：多选和书架内搜索时顶栏照常固定显示。 */
  shelfImmersiveActive(): boolean {
    return this.bookshelfImmersive && !this.isBookMultiSelect && !this.shelfSearchActive;
  }

  /** 沉浸且顶部按钮为“下拉显示”。 */
  shelfImmersivePullMode(): boolean {
    return this.shelfImmersiveActive() && this.bookshelfImmersiveButtons !== 'menu';
  }

  /** 沉浸且顶部按钮为“只留菜单按钮”；分组页那一层有自己的标题栏，不算。 */
  shelfSoloMenuMode(): boolean {
    return this.shelfImmersiveActive() && this.bookshelfImmersiveButtons === 'menu' && !this.isTileGroupPage();
  }

  onShelfEnterTick(): void {
    // 阅读页没有按关书动画回来（被别的页面替换等）：别让那条书脊一直隐着。
    this.shelfCaseAwayUrl = '';
    if (this.shelfCasePreFaceUrl !== this.shelfCaseReturnUrl) this.clearShelfCasePreFace();
    if (!this.shelfImmersiveActive()) return;
    // 关书缩回、挪位期间书架上盖着截图，等揭开后再收，免得栏在盖图揭开那一下闪出来又滑走。
    if (this.shelfReturnMotionActive) {
      this.shelfImmersivePendingCollapse = true;
      return;
    }
    this.collapseShelfChromeForImmersive(true);
  }

  onShelfImmersiveChanged(): void {
    if (this.bookshelfImmersive) return;
    // 关掉沉浸后标题行回到按滚动距离收起的规则：在顶部附近的直接展开。
    this.shelfImmersivePendingCollapse = false;
    this.stopShelfAutoHide();
    this.showShelfSoloMenu = false;
    this.tileGroupBarCollapse = 0;
    this.shelfBarCollapse = 0;
    const page = this.shelfCategoryPage(this.shelfPageKey());
    const offset = Math.max(0, this.isTileLayout() ? page.tileOffset : page.listOffset);
    if (this.shelfHeaderCollapse > offset) {
      animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
        this.shelfHeaderCollapse = Math.min(this.shelfHeaderCollapse, offset);
      });
    }
    this.reportShelfBarCollapse();
  }

  onShelfImmersiveButtonsChanged(): void {
    this.showShelfSoloMenu = false;
    if (!this.shelfImmersiveActive()) return;
    this.collapseShelfChromeForImmersive(true);
  }

  onShelfSearchActiveChanged(): void {
    if (this.shelfSearchActive) {
      // 搜索时顶栏固定显示（只留菜单按钮时换回完整按钮行）。
      this.stopShelfAutoHide();
      this.showShelfSoloMenu = false;
      if (this.bookshelfImmersive && this.shelfHeaderCollapse > 0) {
        animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
          this.shelfHeaderCollapse = 0;
        });
      }
      return;
    }
    if (this.shelfImmersivePullMode() && this.shelfHeaderCollapse === 0) this.startShelfAutoHide();
  }

  /** 进入书架时收起底栏；下拉显示同时收起按钮行，只留菜单按钮时按钮行（那一个圆钮）保持显示。 */
  collapseShelfChromeForImmersive(animated: boolean): void {
    this.shelfImmersivePendingCollapse = false;
    this.stopShelfAutoHide();
    if (this.isTileGroupPage()) {
      this.tileGroupBarCollapse = CollapsingHeader.DISTANCE;
      this.reportShelfBarCollapse();
      return;
    }
    this.shelfBarCollapse = CollapsingHeader.DISTANCE;
    const headerTarget = this.bookshelfImmersiveButtons === 'menu' ? 0 : CollapsingHeader.DISTANCE;
    if (this.shelfHeaderCollapse !== headerTarget) {
      if (animated) {
        animateTo({ duration: 250, curve: Curve.FastOutSlowIn }, () => {
          this.shelfHeaderCollapse = headerTarget;
        });
      } else {
        this.shelfHeaderCollapse = headerTarget;
      }
    }
    this.reportShelfBarCollapse();
  }

  /** 沉浸时在列表顶部往下拉：先放出底栏（下拉显示还放出按钮行并开始倒计时），继续拉到原来的距离照常刷新。 */
  revealShelfChromeOnPull(offset: number): void {
    if (!this.shelfImmersiveActive() || offset < BookshelfPage.IMMERSIVE_REVEAL_PULL) return;
    if (this.shelfBarCollapse > 0) {
      this.shelfBarCollapse = 0;
      this.reportShelfBarCollapse();
    }
    if (this.bookshelfImmersiveButtons === 'menu' || this.shelfHeaderCollapse <= 0) return;
    animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
      this.shelfHeaderCollapse = 0;
    });
    this.startShelfAutoHide();
  }

  /**
   * 下拉显示的按钮行自动收起：细线 4 秒缩到头时收起。碰按钮行重新计时；到点时开着它的菜单就再等一轮。
   */
  startShelfAutoHide(): void {
    this.stopShelfAutoHide();
    this.shelfAutoHideLineVisible = true;
    animateTo({ duration: 0 }, () => {
      this.shelfAutoHideProgress = 1;
    });
    // 下一帧再开始缩短，免得和上面置满合成一次赋值。
    this.shelfAutoHideStartTimer = setTimeout((): void => {
      this.shelfAutoHideStartTimer = -1;
      animateTo({ duration: BookshelfPage.IMMERSIVE_AUTO_HIDE_MS, curve: Curve.Linear }, () => {
        this.shelfAutoHideProgress = 0;
      });
    }, 16);
    this.shelfAutoHideTimer = setTimeout((): void => {
      this.shelfAutoHideTimer = -1;
      if (!this.shelfComponentActive || !this.shelfImmersivePullMode() || this.shelfHeaderCollapse > 0) {
        this.stopShelfAutoHide();
        return;
      }
      if (this.showShelfGroupMenu || this.showShelfFilterMenu || this.showShelfMoreMenu) {
        this.startShelfAutoHide();
        return;
      }
      this.stopShelfAutoHide();
      animateTo({ duration: 250, curve: Curve.FastOutSlowIn }, () => {
        this.shelfHeaderCollapse = CollapsingHeader.DISTANCE;
      });
    }, BookshelfPage.IMMERSIVE_AUTO_HIDE_MS);
  }

  stopShelfAutoHide(): void {
    if (this.shelfAutoHideTimer >= 0) {
      clearTimeout(this.shelfAutoHideTimer);
      this.shelfAutoHideTimer = -1;
    }
    if (this.shelfAutoHideStartTimer >= 0) {
      clearTimeout(this.shelfAutoHideStartTimer);
      this.shelfAutoHideStartTimer = -1;
    }
    if (this.shelfAutoHideLineVisible) this.shelfAutoHideLineVisible = false;
  }

  /** 只留菜单按钮时滚动中把圆钮调淡，停下 300ms 后恢复。 */
  markShelfSoloScrolling(): void {
    if (!this.shelfSoloMenuScrolling) {
      animateTo({ duration: 150, curve: Curve.EaseOut }, () => {
        this.shelfSoloMenuScrolling = true;
      });
    }
    if (this.shelfSoloDimTimer >= 0) clearTimeout(this.shelfSoloDimTimer);
    this.shelfSoloDimTimer = setTimeout((): void => {
      this.shelfSoloDimTimer = -1;
      animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
        this.shelfSoloMenuScrolling = false;
      });
    }, 300);
  }

  /** 沉浸时分组页的滚动：标题栏不动，只收放底栏。 */
  onTileGroupBarScroll(delta: number, offset: number, pastEnd: boolean = false): void {
    if (!this.shelfImmersiveActive()) return;
    if (pastEnd && delta < 0) return;
    const next = CollapsingHeader.next(this.tileGroupBarCollapse, delta, Math.max(offset, CollapsingHeader.DISTANCE));
    if (next === this.tileGroupBarCollapse) return;
    this.tileGroupBarCollapse = next;
    this.reportShelfBarCollapse();
  }

  onTileGroupBarScrollStop(): void {
    if (!this.shelfImmersiveActive()) return;
    const target = CollapsingHeader.settle(this.tileGroupBarCollapse, CollapsingHeader.DISTANCE);
    if (target === this.tileGroupBarCollapse) return;
    this.tileGroupBarCollapse = target;
    this.reportShelfBarCollapse();
  }

  /**
   * 报给首页的底栏收起量。非沉浸时就是标题行的收起量（平时由标题行 onAreaChange 报，进出分组页时补报，
   * 分组页沿用书架的值，和以前一样）；沉浸时底栏单独记，书架和分组页各一份，没有书时不收。
   */
  reportShelfBarCollapse(): void {
    let value = this.shelfHeaderCollapseValue();
    if (this.shelfImmersiveActive()) {
      value = this.isTileGroupPage() ? this.tileGroupBarCollapse :
        (!this.isLoading && this.books.length > 0 ? this.shelfBarCollapse : 0);
    }
    this.onHeaderCollapseChange(value / CollapsingHeader.DISTANCE);
  }

  onShelfListScrollStop(offset: number): void {
    if (this.shelfCategoryAnimating) return;
    if (this.shelfImmersiveActive()) {
      const bar = CollapsingHeader.settle(this.shelfBarCollapse, CollapsingHeader.DISTANCE);
      if (bar !== this.shelfBarCollapse) {
        this.shelfBarCollapse = bar;
        this.reportShelfBarCollapse();
      }
      // 下拉显示：按钮行停在半截时直接收起（往上滑就收回）。
      if (this.bookshelfImmersiveButtons !== 'menu' && this.shelfHeaderCollapse > 0 &&
        this.shelfHeaderCollapse < CollapsingHeader.DISTANCE) {
        animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
          this.shelfHeaderCollapse = CollapsingHeader.DISTANCE;
        });
      }
      return;
    }
    const target = CollapsingHeader.settle(this.shelfHeaderCollapse, offset);
    if (target !== this.shelfHeaderCollapse) {
      animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
        this.shelfHeaderCollapse = target;
      });
    }
  }

  /** 列表顶部留白按标题行完整显示时的高度预留，不随收起变化，避免滚动中列表跳动。分组页那一层只有标题栏。 */
  bookshelfTopOverlayHeight(pageKey: string = ''): number {
    let height = this.statusBarHeight + 56;
    if (this.isTileGroupPageKey(pageKey)) {
      return height + (this.isBookMultiSelect ? 42 : 0);
    }
    if (this.shelfSearchActive) {
      height += BookshelfPage.SEARCH_BAR_HEIGHT + AppSpacing.MD;
    }
    if (this.showsShelfScopeTabs()) {
      height += (BookshelfPage.SCOPE_TABS_HEIGHT + AppSpacing.MD) * (this.shelfCategoryExpanded ? 1 : 0);
    }
    if (this.isBookMultiSelect) {
      height += 42;
    }
    return height;
  }

  shelfHeaderBackdropHeight(): number {
    if (this.shelfCaseTabsDockShown()) {
      return this.shelfSoloMenuMode() ? this.statusBarHeight + 56 :
        this.shelfCaseTabsTop() + BookshelfPage.CASE_TABS_HEIGHT;
    }
    // 只留菜单按钮时标题行只剩一个自带底板的圆钮，顶栏不铺磨砂，内容一直透到状态栏下。
    if (this.shelfSoloMenuMode()) return this.statusBarHeight;
    // 搜索框的底边不包含下面的间距和沉浸光感分类栏。
    return this.statusBarHeight + 56 - this.shelfHeaderCollapseValue() +
      (this.shelfSearchActive ? BookshelfPage.SEARCH_BAR_HEIGHT : 0);
  }

  bookshelfTileTopSpacerHeight(books: Book[] = this.books, pageKey: string = ''): number {
    const gridTopPadding = 10;
    const comfortableGap = 12;
    // Grid 会在顶部占位项与首行之间继续添加 rowsGap，需要从占位高度中抵消。
    return Math.max(0, this.bookshelfTopOverlayHeight(pageKey) + comfortableGap -
      gridTopPadding - this.shelfTileGridRowGap(books, pageKey));
  }

  bookshelfListBottomInset(): number {
    const comfortableGap = 20;
    // 底栏上方有“另有 N 本…”提示时再让出一行提示的高度。
    const multiSelectBarHeight = this.isBookMultiSelect ?
      MultiSelectActionBar.HEIGHT + 16 + (this.multiSelectOffscreenHint().length > 0 ? 44 : 0) : 0;
    if (deviceInfo.sdkApiVersion < 23) {
      return comfortableGap + multiSelectBarHeight;
    }
    if (this.isBookMultiSelect) {
      return Math.max(this.navBarHeight, 8) + comfortableGap + multiSelectBarHeight;
    }
    const floatingTabHeight = 56;
    return floatingTabHeight + Math.max(this.navBarHeight, 8) + comfortableGap;
  }

  getBookColor(name: string): string {
    return BookDisplayHelper.initialCoverColor(name);
  }

  getDisplayTags(book: Book): string[] {
    const tags = BookDisplayHelper.getBookTags(book);
    return tags;
  }

  getShelfAuthorText(book: Book): string {
    return book.author || '作者未知';
  }

  /**
   * Second info line of the compact/loose shelf row: "<x小时前> · <最新章节名>".
   * The old "作者 · 最后更新 xxx" single line is split so the update time gets its own row and
   * can carry the latest chapter title. It shares the author line's font and colour.
   * 没有更新时间时补“最新”前缀：书源章节名常常只有“第N章”，单独显示会被误读成“共N章”。
   */
  getShelfUpdateLineText(book: Book): string {
    const timeText = BookDisplayHelper.getLastUpdateRelativeText(book);
    const chapterText = this.shelfChapterTitle(book, book.latestChapterTitle);
    if (timeText && chapterText) {
      return `${timeText} · ${chapterText}`;
    }
    if (chapterText) {
      return `最新 · ${chapterText}`;
    }
    return timeText;
  }

  getShelfLatestChapterTitle(book: Book): string {
    return this.shelfChapterTitle(book, book.latestChapterTitle);
  }

  /** 宽松布局的作者信息行：作者 · 书源 · 字数。书源已在封面角标上显示时不重复。 */
  getLooseShelfMetaText(book: Book): string {
    const parts: string[] = [this.getShelfAuthorText(book)];
    const origin = this.shelfBookOriginName(book);
    if (origin && BookshelfCoverBadgeSettings.location(this.bookshelfCoverBadges, 'source') < 0) {
      parts.push(origin);
    }
    const words = this.formatShelfWordCount(book.wordCount);
    if (words) {
      parts.push(words);
    }
    return parts.join(' · ');
  }

  /** 书源给的字数可能是纯数字，也可能已带“万字”等单位；纯数字才换算。 */
  formatShelfWordCount(raw: string): string {
    const text = (raw || '').trim();
    if (!/^\d+$/.test(text)) {
      return text;
    }
    const count = Number.parseInt(text);
    if (!Number.isFinite(count) || count <= 0) {
      return '';
    }
    if (count < 10000) {
      return `${count}字`;
    }
    const wan = count / 10000;
    return wan >= 100 ? `${Math.round(wan)}万字` : `${Math.round(wan * 10) / 10}万字`;
  }

  /** 封面角标没放“书籍更新标识”时，在宽松/紧凑卡片右上角补一个“新”。 */
  shouldShowShelfCardUpdateCorner(book: Book): boolean {
    return this.shelfCardUpdateCornerForUpdate(book) || this.shelfJustImportedUrls.includes(book.bookUrl);
  }

  shelfCardUpdateCornerForUpdate(book: Book): boolean {
    return this.hasShelfBookUpdate(book) &&
      BookshelfCoverBadgeSettings.location(this.bookshelfCoverBadges, 'update') < 0;
  }

  @Builder
  looseLatestChapterRow(book: Book) {
    Row({ space: 6 }) {
      if (this.getShelfLatestChapterTitle(book) || BookDisplayHelper.getLastUpdateRelativeText(book)) {
        Row({ space: 6 }) {
          Text(BookDisplayHelper.getLastUpdateRelativeText(book) || '最新')
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
            .maxLines(1)
            .flexShrink(0)
          if (this.getShelfLatestChapterTitle(book)) {
            Text(this.getShelfLatestChapterTitle(book))
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.secondaryTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
          }
        }
        .height(24)
        .padding({ left: 9, right: 9 })
        .borderRadius(12)
        .backgroundColor(HexColor.withOpacity(this.accentColor(), 0.1))
        .alignItems(VerticalAlign.Center)
        .flexShrink(1)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 列表卡片右上角的“新”：贴住卡片角，外侧圆角跟卡片一致，只在内侧左下留圆角。 */
  @Builder
  shelfCardUpdateCorner(book: Book) {
    Text('新')
      .fontSize(AppFontSize.MICRO)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.shelfCardUpdateCornerForUpdate(book) ? ThemeRuntime.onAccentColor() :
        ThemeRuntime.onFillColor(this.accentColor()))
      .height(this.shelfCardUpdateCornerHeight())
      .padding({ left: 8, right: 8 })
      .borderRadius({ topRight: ThemeRuntime.mediumRadius(), bottomLeft: 10 })
      // 有新章节用红色；刚在书架上导入的书用强调色，和“有更新”区分开。
      .backgroundColor(this.shelfCardUpdateCornerForUpdate(book) ? ThemeRuntime.dangerColor(this.appDarkMode) :
        this.accentColor())
  }

  shelfCardUpdateCornerHeight(): number {
    return 20;
  }

  // --- 书架行排版尺寸 ---------------------------------------------------------
  // 封面需要「顶部对齐书名、底部对齐最后一行文字」，所以下面这些行高必须是确定值：
  // 先用它们算出信息块总高度，再把封面高度设成同一个值，两端自然像素对齐。
  // 信息块内部恒有一个 Blank()，所以某本书没有更新行时，尾部仍会被顶到底部。

  shelfRowSpace(): number {
    return 4;
  }

  shelfTitleLineHeight(): number {
    return 20;
  }

  /** 作者名、更新时间行、宽松布局的阅读进度：字号 14。 */
  shelfTextLineHeight(): number {
    return 19;
  }

  /** 紧凑布局在关闭进度条时显示的阅读进度：字号 12。 */
  shelfSmallTextLineHeight(): number {
    return 16;
  }

  shelfProgressPanelHeight(): number {
    return this.shelfSmallTextLineHeight() + 4 + 3;
  }

  /** 信息块最后一行的高度——封面底部与它对齐。 */
  shelfInfoTailHeight(): number {
    return this.bookshelfShowProgressBar ? this.shelfProgressPanelHeight() : this.shelfSmallTextLineHeight();
  }

  /** 紧凑布局信息块高度 = 标题行 + 作者行 + 更新行 + 尾部行 + 4 个行间距。 */
  shelfCompactInfoHeight(): number {
    return this.shelfTitleLineHeight() + this.shelfTextLineHeight() + this.shelfTextLineHeight() +
      this.shelfInfoTailHeight() + this.shelfRowSpace() * 4;
  }

  /** 宽松布局信息块（= 封面）高度。进度条开着时没有进度行，这份高度留给书名第二行，见 looseBookContent。 */
  shelfLooseInfoHeight(): number {
    return this.shelfTitleLineHeight() + this.shelfTextLineHeight() + this.shelfTextLineHeight() +
      this.shelfTextLineHeight() + this.shelfRowSpace() * 4;
  }

  /** 封面沿用 7:9 的书籍比例，高度跟随信息块，宽度按比例推导。 */
  shelfCoverWidth(infoHeight: number): number {
    return Math.round(infoHeight * 7 / 9);
  }

  isCompactLayout(): boolean {
    return this.bookshelfLayoutMode !== 'loose';
  }

  isTileLayout(): boolean {
    return this.bookshelfLayoutMode === 'tile' || this.isCompanionLayout() || this.isBookcaseLayout();
  }

  /**
   * 书柜布局沿用平铺的数据源、分组文件夹与分组页，只是不用网格：按书脊宽度一层层摆上搁板（见 ShelfBookcaseLayout），
   * 分组画成开窗书盒，有声书画成唱片封套。不显示继续阅读置顶。
   */
  isBookcaseLayout(): boolean {
    return this.bookshelfLayoutMode === 'bookcase';
  }

  /** 陪伴布局沿用平铺的网格与分组文件夹，只在根视图顶部换成问候、继续阅读轮播与阅读小记。 */
  isCompanionLayout(): boolean {
    return this.bookshelfLayoutMode === 'companion';
  }

  /** 搜索时把分组文件夹摊开，命中的书直接排出来，不会被折进文件夹里；多选时由“展开文件夹”开关决定。 */
  shouldUseTileGroupFolders(pageKey: string = ''): boolean {
    return this.isTileLayout() && !this.tileGroupFoldersOff() && this.pageGroupId(pageKey) === 0 &&
      !this.shelfAppliedSearchKeyword && !(this.isBookMultiSelect && this.multiSelectExpandFolders);
  }

  /** 平铺布局选了“全部页分组：不显示”：根视图摊开所有书，分组只从左上角切换。陪伴与书柜不受这项影响。 */
  tileGroupFoldersOff(): boolean {
    return this.bookshelfLayoutMode === 'tile' && this.bookshelfTileGroupMode === 'off';
  }

  /** 平铺布局“全部页分组：顶部一排”：文件夹不进网格，收成书上方一排可横滑的小文件夹。 */
  tileGroupRowMode(): boolean {
    return this.bookshelfLayoutMode === 'tile' && this.bookshelfTileGroupMode === 'row';
  }

  /**
   * 顶部一排插在网格条目里的位置：置顶的书之后，再补满那一行（中号“上次阅读置顶”跨两列，旁边空着的格子先排书），
   * 整行的分组横排从新的一行开始，不在书中间留空格。
   */
  tileGroupRowInsertIndex(entries: ShelfTileSortEntry[], books: Book[], pageKey: string): number {
    const columns = Math.max(1, this.shelfTileColumnCount());
    let column = 0;
    const place = (span: number): void => {
      if (column + span > columns) column = 0;
      column += span;
      if (column >= columns) column = 0;
    };
    if (this.shouldShowLatestExpandedTileBook(pageKey) && !this.isLatestTileCardLarge()) {
      this.getLatestReadTileBooks(books).forEach((): void => place(Math.min(2, columns)));
    }
    let index = 0;
    while (index < entries.length && entries[index].pinned) {
      place(1);
      index++;
    }
    while (index < entries.length && column !== 0) {
      place(1);
      index++;
    }
    return index;
  }

  /**
   * 文件夹右上角的红色角标：组里的书未读章数合起来（超过 99 写 99+），未读样式是红点时只画红点；章数为 0 但有书查到更新也画红点。
   * 封面标识里“更新”“未读”都没放到任何角时不画。返回空串表示不画，“•”表示红点。
   */
  tileGroupBadgeText(groupId: number, pageKey: string): string {
    const showUnread = BookshelfCoverBadgeSettings.location(this.bookshelfCoverBadges, 'unread') >= 0;
    const showUpdate = BookshelfCoverBadgeSettings.location(this.bookshelfCoverBadges, 'update') >= 0;
    if (!showUnread && !showUpdate) return '';
    let unread = 0;
    let updated = false;
    this.getTileGroupBooks(groupId, this.shelfBooksForPage(pageKey)).forEach((book: Book): void => {
      if (book.totalChapterNum > 0) unread += book.getUnreadChapterNum();
      if (!updated && this.hasShelfBookUpdate(book)) updated = true;
    });
    if (showUnread && unread > 0) {
      return this.shelfUnreadBadgeStyle === 'dot' ? '•' : BookshelfCoverBadgeSettings.unreadText(unread);
    }
    return updated ? '•' : '';
  }

  /** 多选里打开了“展开文件夹”的书架根视图：书按分组分段排，每段前面一行分组名。 */
  shouldUseMultiSelectSections(pageKey: string = ''): boolean {
    return this.isTileLayout() && !this.tileGroupFoldersOff() && this.pageGroupId(pageKey) === 0 && !this.shelfAppliedSearchKeyword &&
      this.isBookMultiSelect && this.multiSelectExpandFolders;
  }

  /** “展开文件夹”时的分段：未分组（含分组已不存在的书）在前，其后按分组顺序，段内沿用当前排序。 */
  getMultiSelectSectionEntries(books: Book[], viewKey: string): ShelfTileSortEntry[] {
    const entries: ShelfTileSortEntry[] = [];
    const pushSection = (groupId: number, name: string, sectionBooks: Book[]): void => {
      if (sectionBooks.length === 0) return;
      const header = new ShelfTileSortEntry();
      header.kind = 'header';
      header.key = `msec_${viewKey}_${groupId}`;
      header.name = name;
      header.originalOrder = groupId;
      entries.push(header);
      sectionBooks.forEach((book: Book): void => {
        const entry = new ShelfTileSortEntry();
        entry.kind = 'book';
        entry.key = `msbook_${viewKey}_${book.bookUrl}`;
        entry.book = book;
        entries.push(entry);
      });
    };
    const unique = this.getTileBooksWithoutLatest(books, [], viewKey);
    pushSection(0, '未分组', unique.filter((book: Book): boolean => book.group <= 0 ||
      !this.shelfGroups.some((group: BookGroup): boolean => group.groupId === book.group)));
    this.getTileFolderGroups(unique).forEach((group: BookGroup): void => {
      pushSection(group.groupId, group.groupName, unique.filter((book: Book): boolean => book.group === group.groupId));
    });
    return entries;
  }

  /** 分段标题那一行的书：分组 id 0 是“未分组”。 */
  multiSelectSectionBooks(groupId: number, pageKey: string): Book[] {
    const books = this.shelfBooksForPage(pageKey);
    if (groupId > 0) return books.filter((book: Book): boolean => book.group === groupId);
    return books.filter((book: Book): boolean => book.group <= 0 ||
      !this.shelfGroups.some((group: BookGroup): boolean => group.groupId === book.group));
  }

  getUngroupedTileBooks(): Book[] {
    return this.books.filter((book: Book) => book.group <= 0 ||
      !this.shelfGroups.some((group: BookGroup) => group.groupId === book.group));
  }

  getLatestReadTileBook(books: Book[] = this.books): Book | null {
    return BookshelfSortHelper.getPinnedRecentReadBooks(books, 1)[0] ?? null;
  }

  getLatestReadTileBooks(books: Book[] = this.books): Book[] {
    const count = this.isBookcaseLayout() || this.isLatestTileCardLarge() ?
      BookshelfDisplaySettingsStore.normalizeLastReadPinCount(this.bookshelfLastReadPinCount) : 1;
    // 平铺的每个格子构建时都要问一次（行距、补位），书多时每次整架排序会随格子数成倍放大。
    // 书架数组都是整份换新、不原地改，按数组本身、条数和按住的阅读时间认缓存。
    const held = BookshelfSortHelper.heldRevision;
    const hit = this.latestReadTileCache.find((entry: LatestReadTileCacheEntry): boolean =>
      entry.books === books && entry.count === count && entry.held === held);
    if (hit) return hit.result;
    const entry = new LatestReadTileCacheEntry(books, count, held,
      BookshelfSortHelper.getPinnedRecentReadBooks(books, count));
    this.latestReadTileCache = [entry, ...this.latestReadTileCache.slice(0, LATEST_READ_TILE_CACHE_SIZE - 1)];
    return entry.result;
  }

  /** 书柜顶上的问候语：只在书架的分类页（不在分组页、多选、搜索时）显示。 */
  shouldShowShelfCaseGreeting(pageKey: string): boolean {
    return this.isBookcaseLayout() && this.bookshelfGreetingMode !== 'off' && this.pageGroupId(pageKey) === 0 &&
      !this.isBookMultiSelect && !this.shelfAppliedSearchKeyword;
  }

  /** 书柜顶上的“继续阅读”大书：和问候语在同样的页上显示，一本都没读过时没有。书在搁板上照样留着。 */
  shouldShowShelfCaseHero(pageKey: string): boolean {
    return this.isBookcaseLayout() && this.bookshelfBookcaseHero && this.pageGroupId(pageKey) === 0 &&
      !this.isBookMultiSelect && !this.shelfAppliedSearchKeyword && this.shelfCaseHeroBooks(pageKey).length > 0;
  }

  /** 大书取最近阅读的几本，换阅读状态时不变。 */
  shelfCaseHeroBooks(pageKey: string): Book[] {
    return this.getLatestReadTileBooks(this.shelfCategoryPage(pageKey).baseBooks);
  }

  shouldShowLatestExpandedTileBook(pageKey: string = ''): boolean {
    return this.isTileLayout() && !this.isBookcaseLayout() &&
      (this.isCompanionLayout() || this.bookshelfLastReadPinMode !== 'off') &&
      this.pageGroupId(pageKey) === 0 &&
      !this.isBookMultiSelect && !this.shelfAppliedSearchKeyword;
  }

  isLatestTileCardLarge(): boolean {
    return this.isCompanionLayout() || this.bookshelfLastReadPinMode === 'large';
  }

  getTileBooksWithoutLatest(books: Book[], latest: Book[] = this.getLatestReadTileBooks(books), pageKey: string = ''): Book[] {
    const uniqueBooks: Book[] = [];
    const seenBookUrls = new Set<string>();
    books.forEach((book: Book) => {
      const bookUrl = (book.bookUrl || '').trim();
      if (bookUrl && seenBookUrls.has(bookUrl)) return;
      if (bookUrl) seenBookUrls.add(bookUrl);
      uniqueBooks.push(book);
    });
    if (!this.shouldShowLatestExpandedTileBook(pageKey)) {
      return uniqueBooks;
    }
    const latestUrls = new Set<string>(latest.map((book: Book): string => book.bookUrl.trim()));
    return uniqueBooks.filter((book: Book) => !latestUrls.has((book.bookUrl || '').trim()));
  }

  getTileFolderGroups(books: Book[] = this.books): BookGroup[] {
    const visibleGroupIds = new Set<number>();
    books.forEach((book: Book) => {
      if (book.group > 0) {
        visibleGroupIds.add(book.group);
      }
    });
    return this.shelfGroups.filter((group: BookGroup) => visibleGroupIds.has(group.groupId));
  }

  getSortedTileRootEntries(books: Book[] = this.books, mode: string = this.sortMode,
    viewKey: string = this.shelfViewKey()): ShelfTileSortEntry[] {
    // The expanded recent-read card and the ordinary grid must be derived from the same snapshot.
    // Reading-page return updates allBooks/books in separate reactive assignments; consulting allBooks here used
    // to let the new expanded card coexist with the old ordinary entry for one retained data-source generation.
    const latestBooks = this.getLatestReadTileBooks(books);
    // 只在分类页签名变化时由 shelfCategoryPage 调用一次，不另做缓存（缓存键要把整架书拼成串，和重算差不多贵）。
    const groupIds = new Set<number>(this.shelfGroups.map((group: BookGroup): number => group.groupId));
    const groupBooksById = new Map<number, Book[]>();
    const rootBooks: Book[] = [];
    books.forEach((book: Book): void => {
      const grouped = book.group > 0 && groupIds.has(book.group);
      if (grouped) {
        const list = groupBooksById.get(book.group);
        if (list) list.push(book);
        else groupBooksById.set(book.group, [book]);
      }
      if (book.isPinned || !grouped) rootBooks.push(book);
    });
    const entries: ShelfTileSortEntry[] = [];
    // 置顶书籍在“全部”平铺页作为根级快捷项展示；它仍保留原分组归属，进入分组后也可找到。
    const ungroupedBooks = this.getTileBooksWithoutLatest(rootBooks, latestBooks);
    ungroupedBooks.forEach((book: Book, index: number) => {
      const entry = new ShelfTileSortEntry();
      entry.kind = 'book';
      entry.key = `book_${viewKey}_${book.bookUrl}`;
      entry.book = book;
      entry.readTime = this.getBookReadTime(book);
      entry.addTime = this.getBookAddTime(book);
      entry.updateTime = this.shelfUpdateSortTime(book);
      entry.name = this.normalizeBookName(book.name);
      entry.pinned = book.isPinned;
      entry.originalOrder = index;
      entries.push(entry);
    });

    const bookOffset = ungroupedBooks.length;
    this.getTileFolderGroups(books).forEach((group: BookGroup, index: number) => {
      const groupBooks = groupBooksById.get(group.groupId) || [];
      const entry = new ShelfTileSortEntry();
      entry.kind = 'group';
      entry.key = `group_${viewKey}_${group.groupId}`;
      entry.group = group;
      entry.readTime = this.latestTileGroupReadTime(groupBooks);
      entry.addTime = this.latestTileGroupAddTime(groupBooks);
      entry.updateTime = groupBooks.reduce((latest: number, book: Book): number =>
        Math.max(latest, this.shelfUpdateSortTime(book)), 0);
      entry.name = this.normalizeBookName(group.groupName);
      // 置顶分组和置顶书籍同属最前一档，档内按当前排序方式排。
      entry.pinned = group.pinned === true;
      entry.originalOrder = bookOffset + index;
      entries.push(entry);
    });

    entries.sort((a: ShelfTileSortEntry, b: ShelfTileSortEntry) => this.compareTileRootEntry(a, b, mode));
    return entries;
  }

  shelfListBookDataSource(pageKey: string = this.shelfPageKey()): ShelfBookDataSource {
    return this.shelfCategoryPage(pageKey).listSource;
  }

  shelfTileBookDataSource(pageKey: string = this.shelfPageKey()): ShelfBookDataSource {
    return this.shelfCategoryPage(pageKey).tileSource;
  }

  shelfTileEntryDataSource(pageKey: string = this.shelfPageKey()): ShelfTileEntryDataSource {
    return this.shelfCategoryPage(pageKey).entrySource;
  }

  latestTileGroupReadTime(books: Book[]): number {
    let latest = 0;
    books.forEach((book: Book) => {
      latest = Math.max(latest, this.getBookReadTime(book));
    });
    return latest;
  }

  latestTileGroupAddTime(books: Book[]): number {
    let latest = 0;
    books.forEach((book: Book) => {
      latest = Math.max(latest, this.getBookAddTime(book));
    });
    return latest;
  }

  compareTileRootEntry(a: ShelfTileSortEntry, b: ShelfTileSortEntry, mode: string = this.sortMode): number {
    if (mode === 'manual') {
      const diff = BookshelfPage.compareManualRank(ShelfBookcaseLayout.pieceKey(a), ShelfBookcaseLayout.pieceKey(b));
      if (diff !== 0) return diff;
      // 都没排过（新加的）：接在末尾，按加入先后，最新加的最后。
      if (ShelfCaseArrangeStore.hasOrder() && a.addTime !== b.addTime) return a.addTime - b.addTime;
      return b.readTime - a.readTime || a.originalOrder - b.originalOrder;
    }
    if (a.pinned !== b.pinned) {
      return a.pinned ? -1 : 1;
    }
    if (mode === 'name') {
      const nameDiff = compareText(a.name, b.name, 'zh-Hans-CN-u-co-pinyin');
      return nameDiff !== 0 ? nameDiff : a.originalOrder - b.originalOrder;
    }
    const timeDiff = mode === 'recentUpdate' ? b.updateTime - a.updateTime :
      (mode === 'recentAdd' ? b.addTime - a.addTime : b.readTime - a.readTime);
    if (timeDiff !== 0) {
      return timeDiff;
    }
    if (mode === 'recentUpdate') {
      // 与 sortBooks 一致：都没有未读更新（或同一批查到更新）的按最近阅读、再按加入时间排。
      const readDiff = b.readTime - a.readTime || b.addTime - a.addTime;
      if (readDiff !== 0) {
        return readDiff;
      }
    }
    const nameDiff = compareText(a.name, b.name, 'zh-Hans-CN-u-co-pinyin');
    return nameDiff !== 0 ? nameDiff : a.originalOrder - b.originalOrder;
  }

  getTileGroupBooks(groupId: number, books: Book[] = this.books): Book[] {
    return books.filter((book: Book) => book.group === groupId);
  }

  getTileGroupPreviewBooks(groupId: number, books: Book[] = this.books): Book[] {
    return this.getTileGroupBooks(groupId, books).slice(0, 4);
  }

  shelfTileColumnCount(): number {
    return BookTileLayout.columnCount(this.shelfTileViewportWidth);
  }

  shelfTileColumnsTemplate(): string {
    const columnCount = this.shelfTileColumnCount();
    let template = '1fr';
    for (let index = 1; index < columnCount; index++) {
      template += ' 1fr';
    }
    return template;
  }

  shelfTileColumnGap(): number {
    return BookTileLayout.columnGap(this.shelfTileViewportWidth);
  }

  shelfTileRowGap(): number {
    return Math.max(24, Math.min(30, this.shelfTileColumnGap() + 8));
  }

  shelfTileGridRowGap(books: Book[] = this.books, pageKey: string = ''): number {
    // 轮播卡片在 deck 内上下各留 10vp；圆点行上下对称，下方也只需 10vp。
    // 普通书籍项补回剩余行距，不改变后续书籍行之间的距离。陪伴布局顶部有多块整行内容，统一用小行距。
    if (this.shouldShowLatestExpandedTileBook(pageKey) && this.isCompanionLayout()) return 10;
    return this.shouldShowLatestExpandedTileBook(pageKey) && this.isLatestTileCardLarge() &&
      this.getLatestReadTileBooks(books).length > 1 ? 10 : this.shelfTileRowGap();
  }

  shelfTileExpandedCoverAspectRatio(): number {
    const columnCount = this.shelfTileColumnCount();
    const columnGap = this.shelfTileColumnGap();
    const contentWidth = BookTileLayout.contentWidth(this.shelfTileViewportWidth);
    const columnWidth = Math.max(1, (contentWidth - columnGap * (columnCount - 1)) / columnCount);
    const expandedWidth = columnWidth * 2 + columnGap;
    // 普通封面的宽高比为 0.735；跨两列后根据实际列宽换算，确保上下边缘完全对齐。
    return expandedWidth * 0.735 / columnWidth;
  }

  @Builder
  shelfTileGrid(pageKey: string) {
    Grid(this.shelfTileScrollerForPage(pageKey)) {
      GridItem() {
        Row()
          .height(this.bookshelfTileTopSpacerHeight(this.shelfBooksForPage(pageKey), pageKey))
      }
      .columnStart(0)
      .columnEnd(this.shelfTileColumnCount() - 1)

      if (this.shouldShowLatestExpandedTileBook(pageKey)) {
        if (this.isCompanionLayout()) {
          if (this.bookshelfGreetingMode !== 'off') {
          GridItem() {
            Column() {
              this.shelfCompanionGreeting(pageKey)
              if (!this.bookshelfCompanionReadingNote) {
                // 小记卡片关闭时仍挂一个不占位的实例，问候语的 {今日阅读} 继续有数可用。
                ShelfReadingNoteCard({
                  refreshKey: this.shelfCompanionNoteRefreshKey(this.shelfBooksForPage(pageKey)),
                  appDarkMode: this.appDarkMode,
                  collapsed: true
                })
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .columnStart(0)
          .columnEnd(this.shelfTileColumnCount() - 1)
          }

          if (this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey)).length > 0) {
          GridItem() {
            RecentReadCarousel({
              books: this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey)),
              cardHeight: this.shelfCompanionHeroHeight(),
              accentColor: this.accentColor(),
              secondaryColor: this.subTextColor(),
              itemWidthRatio: 1,
              slotRadius: 0,
              renderKey: (book: Book): string => this.shelfBookRenderKey(book, `companion_card_${pageKey}`),
              cardContent: (book: Book) => {
                this.shelfCompanionHeroCard(book, pageKey)
              },
              onOpen: (book: Book, event: GestureEvent): void => this.openRecentCarouselBook(book, event),
              onLongPress: (book: Book, event: GestureEvent): void => this.showBookActions(book, event)
            })
          }
          .columnStart(0)
          .columnEnd(this.shelfTileColumnCount() - 1)
          }

          if (this.bookshelfCompanionReadingNote) {
          GridItem() {
            ShelfReadingNoteCard({
              refreshKey: this.shelfCompanionNoteRefreshKey(this.shelfBooksForPage(pageKey)),
              appDarkMode: this.appDarkMode
            })
          }
          .columnStart(0)
          .columnEnd(this.shelfTileColumnCount() - 1)
          }

          if (this.shelfBooksForPage(pageKey).length > this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey)).length) {
          GridItem() {
            this.shelfCompanionSectionHeader(pageKey)
          }
          .columnStart(0)
          .columnEnd(this.shelfTileColumnCount() - 1)
          }
        } else if (this.isLatestTileCardLarge()) {
          if (this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey)).length > 0) {
          GridItem() {
            RecentReadCarousel({
              books: this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey)),
              cardHeight: Math.max(146, this.shelfTileLatestCardHeight()),
              accentColor: this.accentColor(),
              secondaryColor: this.subTextColor(),
              renderKey: (book: Book): string => this.shelfBookRenderKey(book, `latest_card_${pageKey}`),
              cardContent: (book: Book) => {
                this.shelfTileLatestCard(book, pageKey)
              },
              onOpen: (book: Book, event: GestureEvent): void => this.openRecentCarouselBook(book, event),
              onLongPress: (book: Book, event: GestureEvent): void => this.showBookActions(book, event)
            })
          }
          // 占满整行：宽屏列数多于三列时，旁边若再排一本书，卡片与封面高度对不齐。
          .columnStart(0)
          .columnEnd(this.shelfTileColumnCount() - 1)
          }
        } else {
          ForEach(this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey)), (book: Book) => {
          GridItem() {
            this.shelfTileExpandedBook(book, pageKey)
          }
          .columnStart(0)
          .columnEnd(1)
          }, (book: Book) => this.shelfBookRenderKey(book, `expanded_${pageKey}`))
        }
      }

      if (this.shouldUseMultiSelectSections(pageKey)) {
        LazyForEach(this.shelfTileEntryDataSource(pageKey), (entry: ShelfTileSortEntry) => {
          if (entry.kind === 'header') {
            GridItem() {
              this.multiSelectSectionHeader(entry, pageKey)
            }
            .columnStart(0)
            .columnEnd(this.shelfTileColumnCount() - 1)
          } else {
            GridItem() {
              if (entry.book) {
                this.shelfTileBook(entry.book, pageKey)
              }
            }
            .padding({ bottom: this.shelfTileRowGap() - this.shelfTileGridRowGap(this.shelfBooksForPage(pageKey), pageKey) })
          }
        }, (entry: ShelfTileSortEntry) => entry.book ? this.shelfBookRenderKey(entry.book, entry.key) :
          `${entry.key}_cols_${this.shelfTileColumnCount()}`)
      } else if (this.shouldUseTileGroupFolders(pageKey)) {
        LazyForEach(this.shelfTileEntryDataSource(pageKey), (entry: ShelfTileSortEntry) => {
          if (entry.kind === 'grouprow') {
            GridItem() {
              this.shelfTileGroupRow(pageKey)
            }
            .columnStart(0)
            .columnEnd(this.shelfTileColumnCount() - 1)
          } else {
            GridItem() {
              if (entry.kind === 'group' && entry.group) {
                this.shelfTileGroupFolder(entry.group, pageKey)
              } else if (entry.book) {
                this.shelfTileBook(entry.book, pageKey)
              }
            }
            .padding({ bottom: this.shelfTileRowGap() - this.shelfTileGridRowGap(this.shelfBooksForPage(pageKey), pageKey) })
          }
        }, (entry: ShelfTileSortEntry) => entry.book ?
          this.shelfBookRenderKey(entry.book, entry.key) :
          `${entry.key}_stagger_${this.bookshelfCompanionStagger ? '1' : '0'}_` +
            `folder_${this.bookshelfCompanionThemeFolderMode}_` +
            `shadow_${this.bookshelfCompanionCoverShadow ? '1' : '0'}_frame_${this.bookshelfTileCoverFrame ? '1' : '0'}_` +
            `pin_${entry.pinned ? '1' : '0'}${this.shelfTileWidthKey()}` +
            (entry.group ? `_badge_${this.tileGroupBadgeText(entry.group.groupId, pageKey)}` : '') +
            `_cols_${this.shelfTileColumnCount()}`)
      } else {
        LazyForEach(this.shelfTileBookDataSource(pageKey), (book: Book) => {
          GridItem() {
            this.shelfTileBook(book, pageKey)
          }
          .padding({ bottom: this.shelfTileRowGap() - this.shelfTileGridRowGap(this.shelfBooksForPage(pageKey), pageKey) })
        }, (book: Book) => this.shelfBookRenderKey(book, `tile_${pageKey}`))
      }

      GridItem() {
        Column()
          .height(this.bookshelfListBottomInset())
      }
      .columnStart(0)
      .columnEnd(this.shelfTileColumnCount() - 1)
    }
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .width('100%')
    .height('100%')
    .columnsTemplate(this.shelfTileColumnsTemplate())
    .columnsGap(this.shelfTileColumnGap())
    .rowsGap(this.shelfTileGridRowGap(this.shelfBooksForPage(pageKey), pageKey))
    .padding({ left: BookTileLayout.SIDE_PADDING, right: BookTileLayout.SIDE_PADDING, top: 10 })
    .backgroundColor(this.shelfSurfaceColor())
    .scrollBar(BarState.Off)
    .cachedCount(4)
    .enableScrollInteraction(!this.shelfReturnScrollLocked)
    .onAppear(() => this.restoreShelfPageScroll(pageKey, true))
    .onDidScroll((delta: number) => {
      this.shelfScrolledAt = Date.now();
      if (!this.tileGroupAnimating && pageKey === this.shelfPageKey()) {
        const page = this.shelfCategoryPage(pageKey);
        page.tileOffset = page.tileScroller.currentOffset().yOffset;
        if (this.isTileGroupPageKey(pageKey)) {
          // 分组页的标题栏不收起，只让毛玻璃按滚动显现。
          const reveal = CollapsingHeader.backdropReveal(page.tileOffset);
          if (reveal !== this.tileGroupBackdropReveal) this.tileGroupBackdropReveal = reveal;
          this.shelfLastInteractionAt = Date.now();
          this.onTileGroupBarScroll(delta, page.tileOffset, BookshelfPage.pastScrollEnd(page.tileScroller, page.tileOffset));
        } else {
          this.onShelfListScroll(delta, page.tileOffset, BookshelfPage.pastScrollEnd(page.tileScroller, page.tileOffset));
        }
      }
    })
    .onScrollStop(() => {
      this.shelfScrolledAt = 0;
      if (!this.tileGroupAnimating && pageKey === this.shelfPageKey() && !this.isTileGroupPageKey(pageKey)) {
        this.onShelfListScrollStop(this.shelfTileScrollerForPage(pageKey).currentOffset().yOffset);
      } else if (!this.tileGroupAnimating && pageKey === this.shelfPageKey()) {
        this.onTileGroupBarScrollStop();
      }
    })
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = this.areaDimension(newValue.width);
      if (width > 0 && Math.abs(width - this.shelfTileViewportWidth) >= 1) {
        this.shelfTileViewportWidth = width;
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  shelfBookcaseList(pageKey: string) {
    List({ scroller: this.shelfTileScrollerForPage(pageKey), space: ShelfBookcaseLayout.ROW_GAP }) {
      ListItem() {
        Row()
          .height(Math.max(0, this.bookshelfTopOverlayHeight(pageKey) + 4 - ShelfBookcaseLayout.ROW_GAP))
      }

      if (this.shouldShowShelfCaseGreeting(pageKey)) {
        // 问候语和陪伴布局共用一套（按时段、自定义、不显示），长按同样能改。
        ListItem() {
          Column() {
            this.shelfCompanionGreeting(pageKey)
            // 书柜没有阅读小记卡片：挂一个不占位的实例，问候语的 {今日阅读} 照样有数可用。
            ShelfReadingNoteCard({
              refreshKey: this.shelfCompanionNoteRefreshKey(this.shelfBooksForPage(pageKey)),
              appDarkMode: this.appDarkMode,
              collapsed: true
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: ShelfBookcaseLayout.PAD - AppSpacing.XS, top: AppSpacing.XS })
        }
      }

      if (this.shouldShowShelfCaseHero(pageKey)) {
        ListItem() {
          Column() {
            RecentReadCarousel({
              books: this.shelfCaseHeroBooks(pageKey),
              cardHeight: this.shelfCompanionHeroHeight(),
              accentColor: this.accentColor(),
              secondaryColor: this.subTextColor(),
              itemWidthRatio: 1,
              slotRadius: 0,
              renderKey: (book: Book): string => this.shelfBookRenderKey(book, `case_hero_${pageKey}`),
              cardContent: (book: Book) => {
                this.shelfCaseHeroCard(book, pageKey)
              },
              onOpen: (book: Book, event: GestureEvent): void => this.openRecentCarouselBook(book, event),
              onLongPress: (book: Book, event: GestureEvent): void => this.showBookActions(book, event)
            })
          }
          // 比列表两侧各宽出一个留白，和屏幕一样宽：轮播按卡片裁切，文字后面的淡化不能在留白处切出一道边。
          // 超出列表项的内容从左边排起，往左挪回一个留白才居中。
          .width(`calc(100% + ${ShelfBookcaseLayout.SIDE * 2}vp)`)
          .offset({ x: -ShelfBookcaseLayout.SIDE })
        }
      }

      if (this.shouldShowShelfCaseTabs(pageKey)) {
        ListItem() {
          this.shelfCaseTabsBar(pageKey, false)
        }
        .opacity(this.shelfCaseTabsDocked && pageKey === this.shelfPageKey() ? 0 : 1)
        // 退出多选、关掉设置再打开时重新挂上来：看一眼该停着还是跟着列表。
        .onAppear(() => {
          setTimeout((): void => this.updateShelfCaseTabsDock(pageKey), 60);
        })
      }

      if (this.shelfCaseHeadStays(pageKey) && this.shelfBooksForPage(pageKey).length === 0) {
        ListItem() {
          Column({ space: AppSpacing.MD }) {
            SymbolGlyph($r('sys.symbol.bookshelf'))
              .fontSize(40)
              .fontColor([this.subTextColor()])
              .opacity(0.5)
            Text(this.shelfScopeEmptyHint(pageKey))
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .textShadow(this.shelfTextHalo())
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(BookshelfPage.CASE_EMPTY_HEIGHT)
          .justifyContent(FlexAlign.Center)
        }
      }

      LazyForEach(this.shelfCaseRowDataSource(pageKey), (row: ShelfCaseRow) => {
        ListItem() {
          if (row.header) {
            this.multiSelectSectionHeader(row.header, pageKey)
          } else {
            this.shelfCaseRowView(row, pageKey)
          }
        }
      }, (row: ShelfCaseRow) => row.key)

      ListItem() {
        Column()
          .height(this.shelfCaseBottomInset(pageKey))
      }
    }
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .width('100%')
    .height('100%')
    .padding({ left: ShelfBookcaseLayout.SIDE, right: ShelfBookcaseLayout.SIDE })
    .backgroundColor(this.shelfSurfaceColor())
    .scrollBar(BarState.Off)
    .cachedCount(this.shelfCaseDragPiece ? BookshelfPage.SHELF_CASE_DRAG_ROWS + 3 : 3)
    // 拖摆件、拖书时列表不跟着手指滚，只在拖到上下边缘时由 autoScrollShelfDeco / autoScrollShelfCase 带着滚。
    .enableScrollInteraction(!this.shelfDecoDragKind && !this.shelfCaseDragPiece && !this.shelfReturnScrollLocked)
    // 按组件边界裁（默认按内容区，左右各缩进一个内边距）：烛台摆在层的两端时，暖光不在内边距那里被齐齐切掉。
    .clipContent(ContentClipMode.BOUNDARY)
    .onAppear(() => this.restoreShelfPageScroll(pageKey, true))
    .onScrollIndex((start: number) => {
      this.shelfCategoryPage(pageKey).firstItem = start;
    })
    // 点书与书之间的空白处，把抽出来的书放回去。
    .onClick(() => this.putBackShelfCaseBook())
    .onWillScroll((offset: number) => this.scrollShelfCasePulled(offset, false, pageKey))
    .onDidScroll((delta: number) => {
      this.shelfScrolledAt = Date.now();
      this.scrollShelfCasePulled(delta, true, pageKey);
      if (Math.abs(delta) > 1) {
        this.putBackShelfCaseBook();
        // 收音机的气泡是按点的那一刻量的位置摆的，书架一滚就收起。
        if (this.shelfDecoHint && !this.shelfDecoDrag) this.showShelfDecoHint('', 0);
      }
      if (!this.tileGroupAnimating && pageKey === this.shelfPageKey()) {
        const page = this.shelfCategoryPage(pageKey);
        page.tileOffset = page.tileScroller.currentOffset().yOffset;
        if (this.isTileGroupPageKey(pageKey)) {
          const reveal = CollapsingHeader.backdropReveal(page.tileOffset);
          if (reveal !== this.tileGroupBackdropReveal) this.tileGroupBackdropReveal = reveal;
          this.shelfLastInteractionAt = Date.now();
          this.onTileGroupBarScroll(delta, page.tileOffset, BookshelfPage.pastScrollEnd(page.tileScroller, page.tileOffset));
        } else {
          this.onShelfListScroll(delta, page.tileOffset, BookshelfPage.pastScrollEnd(page.tileScroller, page.tileOffset));
          this.updateShelfCaseTabsDock(pageKey);
        }
      }
    })
    .onScrollStop(() => {
      this.shelfScrolledAt = 0;
      if (this.shelfCaseRestoreOnStop) this.restoreShelfCasePrePull();
      if (!this.tileGroupAnimating && pageKey === this.shelfPageKey() && !this.isTileGroupPageKey(pageKey)) {
        this.onShelfListScrollStop(this.shelfTileScrollerForPage(pageKey).currentOffset().yOffset);
        // 标题行停在半截时会再收起或展开一段，停靠的位置跟着变。
        this.updateShelfCaseTabsDock(pageKey);
      } else if (!this.tileGroupAnimating && pageKey === this.shelfPageKey()) {
        this.onTileGroupBarScrollStop();
      }
    })
    .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
      const width = this.areaDimension(newValue.width ?? 0);
      if (width > 0 && Math.abs(width - this.shelfTileViewportWidth) >= 1) {
        this.shelfTileViewportWidth = width;
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  /**
   * 一层搁板：没有柜框，只有一条薄板。先画板的上表面和前沿，再把这一层的东西按 x 摆上去，
   * 书底压进上表面 LEDGE_OVERLAP，看起来是立在板上。
   */
  @Builder
  shelfCaseRowView(row: ShelfCaseRow, pageKey: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Row()
          .width('100%')
          .height(ShelfBookcaseLayout.LEDGE_TOP)
          .linearGradient({ angle: 180, colors: this.appDarkMode ? [['#303238', 0], ['#45474E', 1]] :
            [['#EFEAE1', 0], ['#FEFDFB', 1]] })
      }
      .width('100%')
      .padding({ left: 4, right: 4 })
      .position({ x: 0, y: ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.LEDGE_OVERLAP })
      Row()
        .width('100%')
        .height(ShelfBookcaseLayout.LEDGE_FRONT)
        .position({ x: 0, y: ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.LEDGE_OVERLAP +
          ShelfBookcaseLayout.LEDGE_TOP })
        .borderRadius({ bottomLeft: 3, bottomRight: 3 })
        .linearGradient({ angle: 180, colors: this.appDarkMode ?
          [['#5A5C64', 0], ['#5A5C64', 0.11], ['#3A3C43', 0.12], ['#202226', 1]] :
          [['#FFFFFF', 0], ['#FFFFFF', 0.11], ['#F5F2EC', 0.12], ['#D9D2C6', 1]] })
        .shadow({ radius: 14, color: this.appDarkMode ? '#B3000000' : '#5C463624', offsetY: 8 })
      ForEach(row.items, (item: ShelfCaseItem) => {
        this.shelfCaseItemView(item, pageKey)
      }, (item: ShelfCaseItem) => `${item.key}_${item.x}`)
    }
    .id(this.shelfCaseRowId(row.index, pageKey))
    .width('100%')
    .height(ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.LEDGE_OVERLAP + ShelfBookcaseLayout.LEDGE_TOP +
      ShelfBookcaseLayout.LEDGE_FRONT)
  }

  /**
   * 层末书挡，三种样式（书架设置“书挡样式”），都跟着日夜换色：
   * - board 同材板挡：和搁板同一块哑光板折起来，正面一道竖向高光，右边露出板厚，脚往外伸一截；
   * - metal 拉丝金属：一片弯折的钢板，正面一条细亮边，脚是一道薄片；
   * - acrylic 磨砂亚克力：染一点主题色的半透明厚片，两侧边缘颜色深、左上角透光。
   * 高度都是 END_HEIGHT，左上角是斜靠的书搭上来的地方。
   */
  @Builder
  shelfCaseBookend() {
    if (BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(this.bookshelfBookcaseEndStyle) === 'metal') {
      Row()
        .width(7)
        .height(ShelfBookcaseLayout.END_HEIGHT)
        .borderRadius({ topLeft: 3.5, topRight: 3.5 })
        .linearGradient({ angle: 90, colors: this.appDarkMode ?
          [['#2F3236', 0], ['#8C9298', 0.3], ['#5D6268', 0.6], ['#3D4146', 1]] :
          [['#8B9095', 0], ['#E9ECEE', 0.3], ['#C3C8CC', 0.6], ['#9EA3A8', 1]] })
        .shadow({ radius: 4, color: this.shelfCaseCastColor(), offsetX: 3, offsetY: 2 })
      Row()
        .width(1)
        .height(ShelfBookcaseLayout.END_HEIGHT - 4)
        .borderRadius(0.5)
        .backgroundColor(this.appDarkMode ? '#A9AFB5' : '#F7F8F9')
        .opacity(0.8)
        .position({ x: 1, y: 2 })
      Row()
        .width(18)
        .height(2.5)
        .borderRadius({ topRight: 1.25, bottomRight: 1.25 })
        .linearGradient({ angle: 180, colors: this.appDarkMode ? [['#8C9298', 0], ['#3D4146', 1]] :
          [['#E9ECEE', 0], ['#9EA3A8', 1]] })
        .position({ x: 5, y: ShelfBookcaseLayout.END_HEIGHT - 2.5 })
    } else if (BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(this.bookshelfBookcaseEndStyle) === 'acrylic') {
      Row()
        .width(16)
        .height(ShelfBookcaseLayout.END_HEIGHT)
        .borderRadius({ topLeft: 4, topRight: 4, bottomLeft: 1, bottomRight: 1 })
        .linearGradient({ angle: 90, colors: [[this.shelfCaseTint(this.appDarkMode ? 0.6 : 0.55), 0],
          [this.shelfCaseTint(this.appDarkMode ? 0.18 : 0.2), 0.22], [this.shelfCaseTint(this.appDarkMode ? 0.18 : 0.2), 0.78],
          [this.shelfCaseTint(this.appDarkMode ? 0.6 : 0.55), 1]] })
        .border({ width: { left: 1, top: 1 }, color: this.appDarkMode ? '#59FFFFFF' : '#D9FFFFFF',
          radius: { topLeft: 4, topRight: 4, bottomLeft: 1, bottomRight: 1 } })
        .shadow({ radius: 6, color: this.shelfCaseCastColor(), offsetX: 3, offsetY: 2 })
      Row()
        .width(2)
        .height(ShelfBookcaseLayout.END_HEIGHT * 0.4)
        .borderRadius(1)
        .linearGradient({ angle: 180, colors: [[this.appDarkMode ? '#59FFFFFF' : '#D9FFFFFF', 0], ['#00FFFFFF', 1]] })
        .position({ x: 3, y: 4 })
    } else {
      Row()
        .width(4)
        .height(ShelfBookcaseLayout.END_HEIGHT - 3)
        .borderRadius({ topRight: 3 })
        .linearGradient({ angle: 90, colors: this.appDarkMode ? [['#2A2C31', 0], ['#1F2125', 1]] :
          [['#D8D0C3', 0], ['#C7BEAF', 1]] })
        .position({ x: 11, y: 3 })
        .shadow({ radius: 5, color: this.shelfCaseCastColor(), offsetX: 3, offsetY: 2 })
      Row()
        .width(12)
        .height(ShelfBookcaseLayout.END_HEIGHT)
        .borderRadius({ topLeft: 6, topRight: 3 })
        .linearGradient({ angle: 90, colors: this.appDarkMode ?
          [['#2E3036', 0], ['#5C5F67', 0.18], ['#45484F', 0.62], ['#2E3036', 1]] :
          [['#E2DBCF', 0], ['#FFFFFF', 0.18], ['#F4F1EB', 0.62], ['#E2DBCF', 1]] })
        .border({ width: { top: 1 }, color: this.appDarkMode ? '#6E717A' : '#FFFFFF',
          radius: { topLeft: 6, topRight: 3 } })
      Row()
        .width(14)
        .height(4)
        .borderRadius({ topRight: 2 })
        .linearGradient({ angle: 180, colors: this.appDarkMode ? [['#5C5F67', 0], ['#2E3036', 1]] :
          [['#FFFFFF', 0], ['#E2DBCF', 1]] })
        .position({ x: 10, y: ShelfBookcaseLayout.END_HEIGHT - 4 })
    }
  }

  /** 主题色加透明度，给磨砂亚克力书挡染色。 */
  shelfCaseTint(alpha: number): string {
    const color = this.accentColor();
    const hex = color.length === 7 ? color.substring(1) : (color.length === 9 ? color.substring(3) : '2F7D86');
    const a = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).toUpperCase().padStart(2, '0');
    return `#${a}${hex}`;
  }

  shelfCaseCastColor(): string {
    return this.appDarkMode ? '#9E000000' : '#5C302418';
  }

  /** 斜靠的书以书底右角为轴往右倒，书底右角落在 x + 书宽·cos 处。 */
  shelfCaseLeanX(item: ShelfCaseItem): number {
    if (!item.book || item.angle <= 0) return item.x;
    const width = ShelfBookcaseLayout.spineWidth(item.book);
    return item.x + width * Math.cos(item.angle * Math.PI / 180) - width;
  }

  /** 平放一摞里第 layer 本的上沿（这一层的坐标）。 */
  shelfCaseLieTop(item: ShelfCaseItem, layer: number): number {
    let bottom = 0;
    for (let index = 0; index <= layer && index < item.thicks.length; index++) bottom += item.thicks[index];
    return ShelfBookcaseLayout.WALL_HEIGHT - bottom;
  }

  @Builder
  shelfCaseItemView(item: ShelfCaseItem, pageKey: string) {
    if (item.kind === 'book' && item.book && this.shelfCasePulledUrl === item.book.bookUrl && !this.isBookMultiSelect) {
      // 抽出来的那本：立正、压在这一层其他东西上面，舞台往右多留出封面的位置。
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.shelfCase3dUrl === item.book.bookUrl) {
          this.shelfCasePulled3d(item.book, pageKey, ShelfBookcaseLayout.spineWidth(item.book), item.height, false)
        } else {
          this.shelfCasePulled(item.book, pageKey, ShelfBookcaseLayout.spineWidth(item.book), item.height, item.x, false, true)
        }
      }
      .width(this.shelfCasePulledWidth(item.book, item.height))
      .height(item.height)
      .position({ x: ShelfBookcaseLayout.PAD + item.x, y: ShelfBookcaseLayout.WALL_HEIGHT - item.height })
      // 书往两边让位时挪的是里面那层，这一格留在原位：自己不接点按，不然会挡住挪到这里来的别的书（并排预先抽出两本时，
      // 右边那本的空格子正压在左边那本的封面上，左边那本点不开）。
      .hitTestBehavior(HitTestMode.None)
      .zIndex(10)
    } else if (item.kind === 'book' && item.book && this.shelfCasePrePulled(item.book, pageKey)) {
      // 预先抽出的最近阅读：平面画法，几本一起抽出、一起推回；点一下就打开。
      Stack({ alignContent: Alignment.TopStart }) {
        this.shelfCasePulled(item.book, pageKey, ShelfBookcaseLayout.spineWidth(item.book), item.height, item.x, true, true)
      }
      .width(this.shelfCasePulledWidth(item.book, item.height))
      .height(item.height)
      .position({ x: ShelfBookcaseLayout.PAD + item.x, y: ShelfBookcaseLayout.WALL_HEIGHT - item.height })
      // 书往两边让位时挪的是里面那层，这一格留在原位：自己不接点按，不然会挡住挪到这里来的别的书（并排预先抽出两本时，
      // 右边那本的空格子正压在左边那本的封面上，左边那本点不开）。
      .hitTestBehavior(HitTestMode.None)
      // 自己不带变换，开书、关书按它的位置加上抽出的投影算封面落在哪（见 shelfCasePrePulledLanding）。
      .id(this.shelfCoverElementId(item.book, this.shelfCoverScope(pageKey, false)) + '_pre')
      .opacity(this.shelfCasePulledFlying(item.book) ? 0 : 1)
      .zIndex(9)
    } else if (item.kind === 'book' && item.book) {
      // 一条书脊叠着封面、明暗、压槽、书名好几层：整条缓存成一张图，滑动时渲染服务只画这一张。缓存按节点的范围裁，
      // 所以外面这层比书脊大一圈——上面留出更新角标、右边留出投影，书脊贴在左下角，位置和以前一样。
      Stack({ alignContent: Alignment.BottomStart }) {
        Stack() {
          this.shelfCaseSpine(item.book, pageKey, ShelfBookcaseLayout.spineWidth(item.book), item.height, false, item.x)
        }
        .width(ShelfBookcaseLayout.spineWidth(item.book))
        .height(item.height)
        .id(this.shelfCasePieceId(item.pieces[0] ?? '', pageKey))
      }
      .width(ShelfBookcaseLayout.spineWidth(item.book) + BookshelfPage.SHELF_CASE_CACHE_SIDE)
      .height(item.height + BookshelfPage.SHELF_CASE_CACHE_TOP)
      .position({ x: ShelfBookcaseLayout.PAD + this.shelfCaseLeanX(item),
        y: ShelfBookcaseLayout.WALL_HEIGHT - item.height - BookshelfPage.SHELF_CASE_CACHE_TOP })
      .translate({ x: this.shelfCaseShiftX(item.pieces[0] ?? '', pageKey), y: this.shelfCaseShiftY(item.pieces[0] ?? '', pageKey) })
      // 斜靠的轴还是书脊的右下角；被抽出的书挤到时晃一下，转轴在倒向那一侧的书底角。
      .rotate({ angle: item.angle + this.shelfCaseWobbleAngle(item.pieces[0] ?? ''),
        centerX: item.angle > 0 ? ShelfBookcaseLayout.spineWidth(item.book) :
          this.shelfCaseWobbleCenter(item.pieces[0] ?? '', ShelfBookcaseLayout.spineWidth(item.book)),
        centerY: '100%' })
      .renderGroup(true)
      .opacity(this.shelfCasePieceHidden(item.pieces[0] ?? '', pageKey) ? 0 : 1)
    } else if (item.kind === 'lie') {
      ForEach(item.books, (book: Book, layer: number) => {
        if (this.shelfCasePulledUrl === book.bookUrl && !this.isBookMultiSelect) {
          // 展开的那本：抬起来压在这一摞其他书上面。这一格往上多占出封面露出来的高度，上面盖一块接点按的区域：
          // 点露出来的封面也是点这本书。它要排在最上面——下面那枚量位置用的透明封面自己会接住点按、挡住排在它前面的节点
          // （真机实测：垫在底下时点封面落到了列表上，书被放了回去）。
          Stack({ alignContent: Alignment.BottomStart }) {
            if (this.shelfCase3dUrl === book.bookUrl) {
              this.shelfCasePulled3d(book, pageKey, item.lengths[layer], item.thicks[layer], true)
            } else {
              this.shelfCasePulledFlat(book, pageKey, item.lengths[layer], item.thicks[layer], false, true)
            }
            Column()
              .width('100%')
              .height(this.shelfCaseLieCoverRise(item.lengths[layer], book) + 10)
              .position({ x: 0, y: 0 })
              .onClick((): void => this.openPulledShelfCaseBook(book, -1, -1))
          }
          .width(item.lengths[layer])
          .height(item.thicks[layer] + this.shelfCaseLieCoverRise(item.lengths[layer], book) + 10)
          .position({ x: ShelfBookcaseLayout.PAD + item.x + item.shifts[layer],
            y: this.shelfCaseLieTop(item, layer) - this.shelfCaseLieCoverRise(item.lengths[layer], book) - 10 })
          .zIndex(10)
        } else if (this.shelfCasePrePulled(book, pageKey)) {
          // 预先抽出的平放的书：和点开展开的一样，只是用平面画法、点露出来的封面直接打开。
          Stack({ alignContent: Alignment.BottomStart }) {
            this.shelfCasePulledFlat(book, pageKey, item.lengths[layer], item.thicks[layer], true, true)
            Column()
              .width('100%')
              .height(this.shelfCaseLieCoverRise(item.lengths[layer], book) + 10)
              .position({ x: 0, y: 0 })
              .onClick((): void => this.openPrePulledShelfCaseBook(book, -1, -1))
          }
          .width(item.lengths[layer])
          .height(item.thicks[layer] + this.shelfCaseLieCoverRise(item.lengths[layer], book) + 10)
          .position({ x: ShelfBookcaseLayout.PAD + item.x + item.shifts[layer],
            y: this.shelfCaseLieTop(item, layer) - this.shelfCaseLieCoverRise(item.lengths[layer], book) - 10 })
          .translate({ y: this.shelfCaseLieLift(item, layer, pageKey) })
          // 关书后 3D 书还在转：垫在下面的这本先不露。
          .opacity(this.shelfCasePulledFlying(book) ||
            (this.shelfCaseTurning(book) && this.shelfCaseFace > BookshelfPage.SHELF_CASE_LAND_FADE) ? 0 : 1)
          .zIndex(9)
        } else {
          Stack() {
            this.shelfCaseSpine(book, pageKey, item.lengths[layer], item.thicks[layer], true, item.x + item.shifts[layer])
          }
          .width(item.lengths[layer])
          .height(item.thicks[layer])
          .id(this.shelfCasePieceId(`b:${book.bookUrl}`, pageKey))
          .position({ x: ShelfBookcaseLayout.PAD + item.x + item.shifts[layer], y: this.shelfCaseLieTop(item, layer) })
          .translate({ x: this.shelfCaseShiftX(`b:${book.bookUrl}`, pageKey),
            y: this.shelfCaseLieLift(item, layer, pageKey) + this.shelfCaseShiftY(`b:${book.bookUrl}`, pageKey) })
          .opacity(this.shelfCasePieceHidden(`b:${book.bookUrl}`, pageKey) || this.shelfCaseAwayUrl === book.bookUrl ? 0 : 1)
          .zIndex(this.shelfCaseLieLift(item, layer, pageKey) < 0 ? 11 : 0)
        }
      }, (book: Book) => book.bookUrl)
    } else if (item.kind === 'rec' && item.book) {
      Stack() {
        this.shelfCaseRecord(item.book, pageKey)
      }
      .width(ShelfBookcaseLayout.REC_WIDTH)
      .height(ShelfBookcaseLayout.REC_SLEEVE)
      .id(this.shelfCasePieceId(item.pieces[0] ?? '', pageKey))
      .position({ x: ShelfBookcaseLayout.PAD + item.x, y: ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.REC_SLEEVE })
      .translate({ x: this.shelfCaseShiftX(item.pieces[0] ?? '', pageKey), y: this.shelfCaseShiftY(item.pieces[0] ?? '', pageKey) })
      .opacity(this.shelfCasePieceHidden(item.pieces[0] ?? '', pageKey) ? 0 : 1)
    } else if (item.kind === 'box' && item.group) {
      Stack() {
        this.shelfCaseBox(item.group, pageKey, item.width)
      }
      .width(item.width)
      .height(ShelfBookcaseLayout.BOX_HEIGHT)
      // 拿着书在书盒上停够了时间：书盒微微放大、描一圈强调色，松手就放进去。
      .scale({ x: this.shelfCaseDropGroup === item.group.groupId ? 1.08 : 1,
        y: this.shelfCaseDropGroup === item.group.groupId ? 1.08 : 1, centerX: '50%', centerY: '100%' })
      .borderRadius(4)
      .border({ width: this.shelfCaseDropGroup === item.group.groupId ? 2 : 0, color: this.accentColor() })
      .id(this.shelfCasePieceId(item.pieces[0] ?? '', pageKey))
      .position({ x: ShelfBookcaseLayout.PAD + item.x, y: ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.BOX_HEIGHT })
      .translate({ x: this.shelfCaseShiftX(item.pieces[0] ?? '', pageKey), y: this.shelfCaseShiftY(item.pieces[0] ?? '', pageKey) })
      .opacity(this.shelfCasePieceHidden(item.pieces[0] ?? '', pageKey) ? 0 : 1)
    } else if (item.kind === 'deco') {
      // 摆件落在板上的一小团影子。
      Row()
        .width(item.width * 0.86)
        .height(6)
        .borderRadius(3)
        .radialGradient({ center: [item.width * 0.43, 3], radius: item.width * 0.43,
          colors: [[this.appDarkMode ? '#73000000' : '#42302418', 0], ['#00302418', 1]] })
        .position({ x: ShelfBookcaseLayout.PAD + item.x + item.width * 0.1, y: ShelfBookcaseLayout.WALL_HEIGHT - 4 })
        .translate({ x: this.shelfCaseShiftX(`d:${item.deco}`, pageKey), y: this.shelfCaseShiftY(`d:${item.deco}`, pageKey) })
        .opacity(this.shelfDecoLifted(item.deco, pageKey) || this.shelfCasePieceHidden(`d:${item.deco}`, pageKey) ? 0 : 1)
        .hitTestBehavior(HitTestMode.None)
      Stack({ alignContent: Alignment.TopStart }) {
        ShelfOrnamentView({
          kind: item.deco,
          dark: this.appDarkMode,
          clockLive: this.bookshelfBookcaseDecorClockLive,
          effects: this.bookshelfBookcaseDecorEffects,
          playing: this.ambientSoundOn,
          accent: this.buttonColor(),
          frameCover: this.shelfFrameCover,
          // 被拿起来的那件留在架上的本体不响应点按：长按后不拖就松手时，系统还会补一次点击。
          still: this.isBookMultiSelect || this.shelfDecoLifted(item.deco, pageKey) ||
            this.shelfCasePieceHidden(`d:${item.deco}`, pageKey),
          onTap: (kind: string): void => this.onShelfDecoTap(kind)
        })
      }
      .width(item.width)
      .height(item.height)
      .position({ x: ShelfBookcaseLayout.PAD + item.x, y: ShelfBookcaseLayout.WALL_HEIGHT - item.height })
      // 烛台的暖光要盖到两边的书脊上。
      .zIndex(item.deco === 'candle' ? 1 : 0)
      .id(this.shelfDecoElementId(item.deco, pageKey))
      .translate({ x: this.shelfCaseShiftX(`d:${item.deco}`, pageKey), y: this.shelfCaseShiftY(`d:${item.deco}`, pageKey) })
      .opacity(this.shelfDecoLifted(item.deco, pageKey) || this.shelfCasePieceHidden(`d:${item.deco}`, pageKey) ? 0 : 1)
      // 长按拿起、接着拖：手势挂在摆件自己身上，先于列表的滚动响应。长按后没拖就松手、或手势被打断，都按放回原处处理。
      .gesture(GestureGroup(GestureMode.Sequence,
        LongPressGesture({ repeat: false, duration: 380 })
          .onAction((): void => this.beginShelfDecoDrag(item, pageKey)),
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: 1 })
          .onActionUpdate((event: GestureEvent): void => this.moveShelfDeco(event))
          .onActionEnd((): void => this.endShelfDecoDrag(false)))
        .onCancel((): void => this.endShelfDecoDrag(true)))
    } else if (item.kind === 'end') {
      // 没放满的层末尾立一个书挡，斜靠的最后一本书就靠在它上沿。
      Stack({ alignContent: Alignment.TopStart }) {
        this.shelfCaseBookend()
      }
      .width(24)
      .height(ShelfBookcaseLayout.END_HEIGHT)
      .position({ x: ShelfBookcaseLayout.PAD + item.x, y: ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.END_HEIGHT })
      .translate({ x: this.shelfCaseShiftX(this.shelfCaseEndKey(item.row, item), pageKey),
        y: this.shelfCaseShiftY(this.shelfCaseEndKey(item.row, item), pageKey) })
      .opacity(this.shelfCaseEndHidden(this.shelfCaseEndKey(item.row, item), pageKey) ? 0 : 1)
      .hitTestBehavior(HitTestMode.None)
    }
  }

  shelfDecoElementId(kind: string, pageKey: string): string {
    return `shelf_deco_${pageKey}_${kind}`;
  }

  shelfDecoLifted(kind: string, pageKey: string): boolean {
    return this.shelfDecoDragKind === kind && this.shelfDecoDragPage === pageKey;
  }

  /**
   * 点相框换一张画：最近读过的几本书的封面挨个换，换完一轮回到相框自带的风景。
   * 只取公开书架上有封面图的书（隐私书架的书不往外摆），用书自己的封面，不用主题封面。
   */
  nextShelfFrameCover(): string {
    const covers: string[] = [];
    const recent = this.allBooks.filter((book: Book): boolean => !book.isPrivate && book.durChapterTime > 0)
      .sort((a: Book, b: Book): number => b.durChapterTime - a.durChapterTime);
    for (const book of recent) {
      const cover = this.galleryCoverShown(book);
      const source = cover ? this.imageCover(cover) : '';
      if (source && !covers.includes(source)) covers.push(source);
      if (covers.length >= 3) break;
    }
    const index = covers.indexOf(this.shelfFrameCover);
    return index + 1 < covers.length ? covers[index + 1] : '';
  }

  /** 点摆件：动效在摆件自己身上，这里管相框换画和收音机开关背景声。 */
  onShelfDecoTap(kind: string): void {
    if (kind === 'frame' && this.bookshelfBookcaseDecorEffects) {
      this.shelfFrameCover = this.nextShelfFrameCover();
      return;
    }
    if (kind !== 'radio') return;
    this.putBackShelfCaseBook();
    if (!this.bookshelfBookcaseDecorSound) {
      this.showShelfDecoHint('disabled', 2000);
      return;
    }
    const on = AmbientSound.toggle(getContext(this));
    this.showShelfDecoHint(on ? 'sound' : 'off', on ? 3200 : 1300);
  }

  /** 提示条上的“换一种”：切到下一种自然声并存下。 */
  switchShelfAmbientStyle(): void {
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.ambientSoundStyle = AmbientSoundStyles.next(settings.ambientSoundStyle);
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    BookshelfDisplaySettingsStore.save(getContext(this), settings).catch((e: Error): void => {
      console.warn('保存背景声设置失败:', e);
    });
    AmbientSound.settingsChanged();
    this.showShelfDecoHint('sound', 3200);
  }

  /**
   * 气泡该摆在哪：贴着物件上沿（top），上面挨着顶栏放不下时改到物件下沿（bottom）下面；
   * 靠近屏幕两边时气泡往里收，尖角仍指着物件的中线。
   */
  shelfBubbleSpot(centerX: number, top: number, bottom: number, pageKey: string): ShelfHintBubble {
    const spot = new ShelfHintBubble();
    const half = 66;
    spot.x = Math.max(half + 8, Math.min(Math.max(half + 8, this.contextViewportWidth - half - 8), centerX));
    spot.arrow = Math.max(-half + 16, Math.min(half - 16, centerX - spot.x));
    spot.below = top - 36 < this.bookshelfTopOverlayHeight(pageKey);
    spot.y = spot.below ? bottom : top;
    return spot;
  }

  /** 抽出一本书前调用（那时书脊还在架上，量得到）：定好“再点一下打开”气泡的位置。 */
  placeShelfBookBubble(book: Book, lying: boolean): void {
    this.shelfBookBubbleUrl = '';
    if (!this.bookshelfBookcaseHints) return;
    const pageKey = this.shelfPageKey();
    const spot = this.measureTileGroupRect(this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, false)));
    if (!spot) return;
    if (lying) {
      // 平放的书：封面在这一条书脊上方斜着露出来。
      this.shelfBookBubble = this.shelfBubbleSpot(spot.x + spot.width / 2,
        spot.y - this.shelfCaseLieCoverRise(spot.width, book) - 14, spot.y + spot.height + 12, pageKey);
    } else {
      // 立着的书：封面往右转出来，气泡往封面那边偏一点；书被拉近后比原来的书顶高出一截。
      this.shelfBookBubble = this.shelfBubbleSpot(spot.x + spot.width / 2 + spot.height * 0.22,
        spot.y - spot.height * 0.09 - 12, spot.y + spot.height + 14, pageKey);
    }
    this.shelfBookBubbleClear = 1;
    this.shelfBookBubbleCloud = CloudAutoSync.isPlaceholder(book);
    this.shelfBookBubbleUrl = book.bookUrl;
  }

  /** 收音机旁边的气泡；kind 为空串是收起。设置里关了操作提示、收音机量不到位置时不显示。 */
  showShelfDecoHint(kind: string, ms: number): void {
    if (this.shelfDecoHintTimer >= 0) clearTimeout(this.shelfDecoHintTimer);
    this.shelfDecoHintTimer = -1;
    if (kind) {
      const pageKey = this.shelfPageKey();
      const spot = this.bookshelfBookcaseHints ?
        this.measureTileGroupRect(this.shelfDecoElementId('radio', pageKey)) : undefined;
      if (!spot) {
        this.shelfDecoHint = '';
        return;
      }
      this.shelfDecoBubble = this.shelfBubbleSpot(spot.x + spot.width / 2, spot.y - 14,
        spot.y + spot.height + 12, pageKey);
    }
    this.shelfDecoHint = kind;
    if (!kind || ms <= 0) return;
    this.shelfDecoHintTimer = setTimeout((): void => {
      this.shelfDecoHintTimer = -1;
      this.shelfDecoHint = '';
    }, ms);
  }

  /** 长按摆件：拿起来。设置里关了拖动时，按长按书架空白处处理。 */
  beginShelfDecoDrag(item: ShelfCaseItem, pageKey: string): void {
    this.shelfPiecePressAt = Date.now();
    if (this.isBookMultiSelect || this.tileGroupAnimating || this.shelfDecoDrag || this.shelfDecoDragKind) return;
    if (!this.bookshelfBookcaseDecorDrag) {
      this.showShelfBlankMenu();
      return;
    }
    // 手动排序时摆件和书一样是层里的一件，拖动时别的东西让位；其余排序下摆件记“第几层、离左边多远”，自由摆。
    if (this.sortMode === 'manual' && this.shelfCaseCanArrange(pageKey)) {
      this.beginShelfCaseDrag(`d:${item.deco}`, pageKey);
      return;
    }
    const bounds = this.measureTileGroupRect(this.shelfDecoElementId(item.deco, pageKey));
    if (!bounds) return;
    this.putBackShelfCaseBook(false);
    const drag = new ShelfOrnamentDrag();
    drag.kind = item.deco;
    drag.pageKey = pageKey;
    drag.startRow = item.row;
    drag.startX = item.x;
    drag.rectX = bounds.x;
    drag.rectY = bounds.y;
    drag.startScroll = this.shelfTileScrollerForPage(pageKey).currentOffset().yOffset;
    drag.shelves = Math.max(1, this.shelfCaseRowDataSource(pageKey).shelfCount());
    drag.row = item.row;
    drag.x = item.x;
    this.shelfDecoDrag = drag;
    this.shelfDecoFlyX = bounds.x;
    this.shelfDecoFlyY = bounds.y;
    this.shelfDecoMarkX = bounds.x;
    this.shelfDecoMarkY = bounds.y + item.height;
    this.shelfDecoLift = 0;
    this.shelfDecoDragPage = pageKey;
    this.shelfDecoDragKind = item.deco;
    this.getUIContext().animateTo({ duration: 240, curve: curves.springMotion(0.3, 0.7) }, (): void => {
      this.shelfDecoLift = 1;
    });
    ReaderHaptics.uiTick();
    this.showShelfDecoHint('', 0);
    this.shelfDecoScrollTimer = setInterval((): void => this.autoScrollShelfDeco(), 16);
  }

  moveShelfDeco(event: GestureEvent): void {
    if (this.shelfCaseDrag) {
      this.moveShelfCaseDrag(event);
      return;
    }
    const drag = this.shelfDecoDrag;
    if (!drag) return;
    drag.offsetX = event.offsetX;
    drag.offsetY = event.offsetY;
    this.shelfDecoFlyX = drag.rectX + drag.offsetX;
    this.shelfDecoFlyY = drag.rectY + drag.offsetY;
    this.updateShelfDecoTarget();
  }

  /** 按手指挪动的距离（加上这期间书架滚过的距离）算出它眼下会落在哪一层、离左边多远。 */
  updateShelfDecoTarget(): void {
    const drag = this.shelfDecoDrag;
    if (!drag) return;
    const scrolled = this.shelfTileScrollerForPage(drag.pageKey).currentOffset().yOffset - drag.startScroll;
    const width = ShelfOrnaments.width(drag.kind);
    const content = ShelfBookcaseLayout.contentWidth(this.shelfTileViewportWidth);
    const row = Math.max(0, Math.min(drag.shelves - 1,
      drag.startRow + Math.round((drag.offsetY + scrolled) / ShelfBookcaseLayout.ROW_PITCH)));
    // 一层上的摆件够多了就不再往上放，留在上一个能放的那一层。
    if (row === drag.row || this.shelfCaseRowDataSource(drag.pageKey).decoWidthOnShelf(row, drag.kind) + width +
      ShelfOrnaments.ROW_GAP <= content - ShelfOrnaments.ROW_SPARE) {
      drag.row = row;
    }
    drag.x = Math.max(0, Math.min(Math.max(0, content - width), drag.startX + drag.offsetX));
    this.shelfDecoMarkX = drag.rectX + (drag.x - drag.startX);
    this.shelfDecoMarkY = drag.rectY + ShelfOrnaments.height(drag.kind) +
      (drag.row - drag.startRow) * ShelfBookcaseLayout.ROW_PITCH - scrolled;
  }

  /** 拖到书架上下边缘时带着列表滚。拿起来的那一层要留在列表的缓存范围里（滚出去被回收，手势就断了），所以一次拖动最多滚两层多。 */
  autoScrollShelfDeco(): void {
    const drag = this.shelfDecoDrag;
    if (!drag) return;
    const center = drag.rectY + drag.offsetY + ShelfOrnaments.height(drag.kind) / 2;
    const top = this.bookshelfTopOverlayHeight(drag.pageKey) + 36;
    const bottom = this.contextViewportHeight - this.bookshelfListBottomInset() - 36;
    const step = center < top ? -7 : (center > bottom ? 7 : 0);
    if (step === 0) return;
    const scroller = this.shelfTileScrollerForPage(drag.pageKey);
    const offset = scroller.currentOffset().yOffset;
    if (Math.abs(offset + step - drag.startScroll) > ShelfBookcaseLayout.ROW_PITCH * 2.6) return;
    scroller.scrollBy(0, step);
    this.updateShelfDecoTarget();
  }

  /** 松手放下；cancelled 时（没拖就松手、手势被打断、页面要走）放回原处。 */
  endShelfDecoDrag(cancelled: boolean): void {
    if (this.shelfCaseDrag) {
      this.endShelfCaseDrag(cancelled);
      return;
    }
    const drag = this.shelfDecoDrag;
    if (!drag) return;
    this.shelfDecoDrag = null;
    if (this.shelfDecoScrollTimer >= 0) clearInterval(this.shelfDecoScrollTimer);
    this.shelfDecoScrollTimer = -1;
    if (!this.shelfComponentActive) {
      this.shelfDecoDragKind = '';
      this.shelfDecoDragPage = '';
      return;
    }
    const scrolled = this.shelfTileScrollerForPage(drag.pageKey).currentOffset().yOffset - drag.startScroll;
    let targetX = drag.rectX;
    let targetY = drag.rectY - scrolled;
    if (!cancelled && (drag.row !== drag.startRow || Math.abs(drag.x - drag.startX) >= 3)) {
      const room = ShelfBookcaseLayout.contentWidth(this.shelfTileViewportWidth) - ShelfOrnaments.width(drag.kind);
      const places = ShelfOrnaments.withPlace(this.bookshelfBookcaseDecorPlaces, drag.kind, drag.row,
        room > 0 ? drag.x / room : 0);
      this.bookshelfBookcaseDecorPlaces = places;
      const settings = BookshelfDisplaySettingsStore.fromStorage();
      settings.bookcaseDecorPlaces = places;
      BookshelfDisplaySettingsStore.applyToStorage(settings);
      BookshelfDisplaySettingsStore.save(getContext(this), settings).catch((e: Error): void => {
        console.warn('保存摆件位置失败:', e);
      });
      // 马上按新位置重排一遍，看它实际落在哪（会贴到最近的两本书之间），浮着的那件就飞到那里。
      this.shelfCategoryRevision++;
      this.shelfCategoryPage(drag.pageKey);
      const landed = this.shelfCaseRowDataSource(drag.pageKey).findDeco(drag.kind);
      if (landed) {
        targetX = drag.rectX + (landed.x - drag.startX);
        targetY = drag.rectY + (landed.row - drag.startRow) * ShelfBookcaseLayout.ROW_PITCH - scrolled;
      }
      ReaderHaptics.uiTick();
    }
    this.getUIContext().animateTo({ duration: 240, curve: Curve.FastOutSlowIn, onFinish: (): void => {
      if (this.shelfDecoDrag) return;
      this.shelfDecoDragKind = '';
      this.shelfDecoDragPage = '';
    } }, (): void => {
      this.shelfDecoFlyX = targetX;
      this.shelfDecoFlyY = targetY;
      this.shelfDecoMarkX = targetX;
      this.shelfDecoMarkY = targetY + ShelfOrnaments.height(drag.kind);
      this.shelfDecoLift = 0;
    });
  }

  /** 书柜里一件东西的节点 id（量位置、截图用）。 */
  shelfCasePieceId(piece: string, pageKey: string): string {
    return `shelf_case_piece_${pageKey}_${ShelfBookcaseLayout.hash(piece)}`;
  }

  shelfCaseRowId(index: number, pageKey: string): string {
    return `shelf_case_row_${pageKey}_${index}`;
  }

  /** 这一页现在能不能手动摆：书柜布局、不在多选、没在搜索或筛选（那时排出来的只是一部分书）。 */
  shelfCaseCanArrange(pageKey: string): boolean {
    return this.isBookcaseLayout() && !this.isBookMultiSelect && !this.shelfAppliedSearchKeyword &&
      !this.shelfNarrowed(pageKey) && !this.tileGroupAnimating && pageKey === this.shelfPageKey();
  }

  /** 手动排序时这一页记下的各层；不在手动排序、或这一页现在不能手动摆时为 null（按先后自动装层）。 */
  shelfCaseManualRows(pageKey: string): string[][] | null {
    if (this.sortMode !== 'manual' || this.isBookMultiSelect || this.shelfAppliedSearchKeyword ||
      this.shelfNarrowed(pageKey)) {
      return null;
    }
    return ShelfCaseArrangeStore.rowsOf(pageKey);
  }

  shelfCaseOptions(pageKey: string): ShelfCaseOptions {
    const options = new ShelfCaseOptions();
    options.tidy = this.bookshelfBookcaseTidy;
    options.slack = BookshelfDisplaySettingsStore.normalizeBookcaseSlack(this.bookshelfBookcaseSlack);
    options.ends = this.bookshelfBookcaseEnds;
    options.poses = ShelfCaseArrangeStore.posesMap();
    options.rows = this.shelfCaseManualRows(pageKey);
    options.spacing = BookshelfDisplaySettingsStore.normalizeBookcaseSpacing(this.bookshelfBookcaseSpacing);
    options.gaps = options.rows ? ShelfCaseArrangeStore.gapsOf(pageKey) : null;
    options.openReach = (book: Book, height: number): number => this.shelfCaseOpenSpan(book, height)[1] -
      ShelfBookcaseLayout.spineWidth(book);
    if (this.shelfCaseFolderStyle() === 'band') {
      options.boxWidth = (group: BookGroup): number =>
        this.shelfCaseBandSlot(this.shelfCaseFolderPreview(group, pageKey).length);
    }
    return options;
  }

  shelfCasePieceHidden(piece: string, pageKey: string): boolean {
    return this.shelfCaseDragPiece === piece && this.shelfCaseDragPage === pageKey;
  }

  /** 拖动时别的东西让位挪开的距离；读一下 shelfCaseShiftRevision，挪动时跟着重画。 */
  shelfCaseShift(key: string, pageKey: string): ShelfCaseSpot | undefined {
    if (this.shelfCaseShiftRevision < 0 || this.shelfCaseDragPage !== pageKey) return undefined;
    return this.shelfCaseShifts.get(key);
  }

  shelfCaseShiftX(key: string, pageKey: string): number {
    const shift = this.shelfCaseShift(key, pageKey);
    return (shift ? shift.x : 0) + this.shelfCasePushX(key, pageKey);
  }

  /** 抽出的书挤开它时这件东西现在挪了多少；没被挤到时不读抽出进度，别的件不跟着每帧重画。 */
  shelfCasePushX(key: string, pageKey: string): number {
    let x = 0;
    const pre = this.shelfCasePrePushOf(key, pageKey);
    if (pre) {
      x += pre.dx * ShelfCasePushPlanner.amount(this.shelfCasePullProgress(true), pre.rank, this.shelfCasePrePullOut);
    }
    if (this.shelfCasePushRevision < 0) return x;
    const push = this.shelfCasePushes.get(key);
    if (!push || this.shelfCasePulledPage !== pageKey) return x;
    return x + push.dx * ShelfCasePushPlanner.amount(this.shelfCasePullProgress(), push.rank, this.shelfCasePushOut) *
      (1 - this.shelfCaseFace);
  }

  /** 预先抽出的书把这件东西挤开多少（到头时）；没开预先抽出、多选、拖动摆放时为空。 */
  shelfCasePrePushOf(key: string, pageKey: string): ShelfCasePush | undefined {
    if (!this.shelfCasePrePullShown || this.isBookMultiSelect || this.shelfCaseDragPiece) return undefined;
    return this.shelfCasePrePushPlan(pageKey).pushes.get(key);
  }

  /** 预先抽出的那本书自己挪多少（到头时，vp）：被挤到层端时往左让，左边还有别的抽出的书时被它推着往右。 */
  shelfCasePrePulledShift(book: Book, height: number, itemX: number, pageKey: string): number {
    const plan = this.shelfCasePrePushPlan(pageKey);
    const shift = plan.shifts.get(`b:${book.bookUrl}`);
    if (shift !== undefined) return shift;
    // 参与挤开却没记挪动：挤开两侧就放得下，不用挪。固定展开的书层里已经留了位置，只在伸出层右端时往左让。
    if (this.shelfCasePoseOf(book) !== 'open' && this.shelfCasePrePullUrls(pageKey).includes(book.bookUrl)) return 0;
    return this.shelfCasePullShift(book, height, itemX);
  }

  shelfCasePrePushPlan(pageKey: string): ShelfCaseMultiPushPlan {
    const empty = new ShelfCaseMultiPushPlan();
    // 固定展开的书层里已经给封面留了位置，只算“预先抽出”的最近阅读。
    const urls = this.shelfCasePrePullUrls(pageKey);
    if (urls.length === 0) return empty;
    const page = (this.isTileGroupPageKey(pageKey) ? this.tileGroupPages : this.shelfCategoryPages).get(pageKey);
    const source = page ? this.shelfCaseSources.get(page) : undefined;
    if (!source) return empty;
    const rows = source.allRows();
    const width = ShelfBookcaseLayout.contentWidth(this.shelfTileViewportWidth);
    // 换羊皮纸、书框时封面宽高比会变，占的宽度跟着变。
    const key = `${urls.join('|')}:${width}:${this.shelfCaseParchment()}:${!!this.activeThemeShelfFrame()}`;
    const kept = this.shelfCasePrePushPlans.get(pageKey);
    if (kept && this.shelfCasePrePushRows.get(pageKey) === rows && this.shelfCasePrePushKeys.get(pageKey) === key) {
      return kept;
    }
    const plan = new ShelfCaseMultiPushPlan();
    for (const row of rows) {
      if (row.header) continue;
      const spans: ShelfCaseSpan[] = [];
      const pulled: number[] = [];
      const leads: number[] = [];
      const reaches: number[] = [];
      row.items.forEach((item: ShelfCaseItem): void => {
        const span = new ShelfCaseSpan();
        if (item.kind === 'deco') span.keys = [`d:${item.deco}`];
        else if (item.kind === 'end') span.keys = [this.shelfCaseEndKey(item.row, item)];
        else span.keys = item.pieces.slice();
        if (span.keys.length === 0) return;
        const book = item.kind === 'book' ? item.book : undefined;
        if (book && urls.includes(book.bookUrl) && !item.open && this.shelfCasePoseOf(book) !== 'open') {
          const reach = this.shelfCaseOpenSpan(book, item.height);
          span.left = item.x;
          span.right = item.x + ShelfBookcaseLayout.spineWidth(book);
          pulled.push(spans.length);
          leads.push(reach[0]);
          reaches.push(reach[1]);
        } else {
          span.left = item.kind === 'book' ? this.shelfCaseLeanX(item) : item.x;
          span.right = span.left + item.width;
          span.sways = item.kind === 'book' && item.angle <= 0;
        }
        spans.push(span);
      });
      if (pulled.length === 0) continue;
      const one = ShelfCasePushPlanner.planMany(spans, pulled, leads, reaches, width);
      one.pushes.forEach((push: ShelfCasePush, k: string): void => {
        plan.pushes.set(k, push);
      });
      one.shifts.forEach((shift: number, k: string): void => {
        plan.shifts.set(k, shift);
      });
    }
    this.shelfCasePrePushPlans.set(pageKey, plan);
    this.shelfCasePrePushRows.set(pageKey, rows);
    this.shelfCasePrePushKeys.set(pageKey, key);
    return plan;
  }

  shelfCaseWobbleAngle(key: string): number {
    if (this.shelfCaseWobbleRevision < 0) return 0;
    const peak = this.shelfCaseWobbles.get(key);
    if (peak === undefined) return 0;
    return ShelfCaseSway.angle(this.shelfCaseSwayClock - (this.shelfCaseWobbleDelays.get(key) ?? 0), peak);
  }

  /** 晃的转轴：往右倒绕书底右角（书脊宽），往左倒绕书底左角。 */
  shelfCaseWobbleCenter(key: string, width: number): number {
    if (this.shelfCaseWobbleRevision < 0) return width;
    return (this.shelfCaseWobbleSide.get(key) ?? 1) < 0 ? 0 : width;
  }

  /**
   * 抽出的书要占这一层的 [lo, hi]（层里坐标，不含 PAD）：算两侧怎么让，记下来。返回书本身要挪多少（vp，往左为负）。
   */
  planShelfCasePush(book: Book, lo: number, hi: number): number {
    const key = `b:${book.bookUrl}`;
    const row = this.shelfCaseRowDataSource(this.shelfPageKey()).rowWith(key);
    const spans: ShelfCaseSpan[] = [];
    let index = 0;
    if (row) {
      row.items.forEach((item: ShelfCaseItem): void => {
        if (item.pieces.includes(key)) {
          index = spans.length;
          return;
        }
        const span = new ShelfCaseSpan();
        if (item.kind === 'deco') span.keys = [`d:${item.deco}`];
        else if (item.kind === 'end') span.keys = [this.shelfCaseEndKey(item.row, item)];
        else span.keys = item.pieces.slice();
        span.left = item.kind === 'book' ? this.shelfCaseLeanX(item) : item.x;
        span.right = span.left + item.width;
        span.sways = item.kind === 'book' && item.angle <= 0;
        if (span.keys.length > 0) spans.push(span);
      });
    }
    const plan = row ? ShelfCasePushPlanner.plan(spans, index, lo, hi,
      ShelfBookcaseLayout.contentWidth(this.shelfTileViewportWidth)) : undefined;
    this.shelfCasePushes = plan ? plan.pushes : new Map<string, ShelfCasePush>();
    this.shelfCasePushOut = true;
    this.shelfCasePushRevision++;
    return plan ? plan.shift : 0;
  }

  /** 最先被推到的两三本立着的书轻晃一下再站稳，时间对着它开始挪的那一刻。 */
  swayShelfCasePushed(): void {
    this.stopShelfCaseSway();
    let end = 0;
    this.shelfCasePushes.forEach((push: ShelfCasePush, key: string): void => {
      if (!push.sways || push.rank > 2) return;
      this.shelfCaseWobbles.set(key, (push.dx > 0 ? 1 : -1) * (2.6 - push.rank * 0.7));
      this.shelfCaseWobbleDelays.set(key, ShelfCaseSway.delay(push.rank));
      this.shelfCaseWobbleSide.set(key, push.dx > 0 ? 1 : -1);
      end = Math.max(end, ShelfCaseSway.delay(push.rank) + ShelfCaseSway.DURATION);
    });
    if (end <= 0) return;
    // 先让晃的几本读到时钟（记下依赖），之后逐帧只重画这几本。
    this.shelfCaseSwayClock = 0;
    this.shelfCaseWobbleRevision++;
    try {
      const animator = this.getUIContext().createAnimator({
        duration: end, easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: 0, end: end
      });
      this.shelfCaseSwayAnimator = animator;
      animator.onFrame = (value: number): void => {
        if (this.shelfCaseSwayAnimator === animator) this.shelfCaseSwayClock = value;
      };
      animator.onFinish = (): void => {
        if (this.shelfCaseSwayAnimator !== animator) return;
        this.shelfCaseSwayAnimator = null;
        this.shelfCaseSwayClock = -1;
      };
      animator.play();
    } catch (error) {
      this.shelfCaseSwayAnimator = null;
      this.shelfCaseSwayClock = -1;
    }
  }

  private stopShelfCaseSway(): void {
    const animator = this.shelfCaseSwayAnimator;
    this.shelfCaseSwayAnimator = null;
    try {
      animator?.cancel();
    } catch (_) {
      // 已经结束。
    }
    this.shelfCaseWobbles.clear();
    this.shelfCaseWobbleDelays.clear();
    if (this.shelfCaseSwayClock !== -1) this.shelfCaseSwayClock = -1;
  }

  clearShelfCasePush(): void {
    if (this.shelfCasePushes.size === 0 && this.shelfCaseWobbles.size === 0) return;
    this.shelfCasePushes = new Map<string, ShelfCasePush>();
    this.stopShelfCaseSway();
    this.shelfCaseWobbleSide.clear();
    this.shelfCasePullPlanShift = 0;
    this.shelfCasePushRevision++;
    this.shelfCaseWobbleRevision++;
  }

  shelfCaseShiftY(key: string, pageKey: string): number {
    const shift = this.shelfCaseShift(key, pageKey);
    return shift ? shift.y : 0;
  }

  /** 一层上的书挡在让位表里的 key（一层可以有好几个）。 */
  shelfCaseEndKey(row: number, item: ShelfCaseItem): string {
    return `end:${row}:${item.key}`;
  }

  /** 预排里这个书挡没有了：原来的先藏起来。 */
  shelfCaseEndHidden(key: string, pageKey: string): boolean {
    const shift = this.shelfCaseShift(key, pageKey);
    return !!shift && shift.row < 0;
  }

  /** 一件东西在层里画在哪（层里坐标，含搁板左边的 PAD）：立着的书是书脊本身（不算斜靠），平放的书是它那一层。 */
  shelfCasePieceSpot(item: ShelfCaseItem, piece: string): ShelfCaseSpot {
    const spot = new ShelfCaseSpot();
    spot.row = item.row;
    if (item.kind === 'lie') {
      const layer = Math.max(0, item.pieces.indexOf(piece));
      spot.x = ShelfBookcaseLayout.PAD + item.x + (item.shifts[layer] ?? 0);
      spot.y = this.shelfCaseLieTop(item, layer);
    } else if (item.kind === 'book') {
      spot.x = ShelfBookcaseLayout.PAD + this.shelfCaseLeanX(item);
      spot.y = ShelfBookcaseLayout.WALL_HEIGHT - item.height;
    } else {
      spot.x = ShelfBookcaseLayout.PAD + item.x;
      spot.y = ShelfBookcaseLayout.WALL_HEIGHT - item.height;
    }
    return spot;
  }

  /** 一层层排好的东西里，每一件（和每个书挡 end:层:序号）画在哪。 */
  shelfCaseSpots(rows: ShelfCaseItem[][]): Map<string, ShelfCaseSpot> {
    const spots = new Map<string, ShelfCaseSpot>();
    rows.forEach((items: ShelfCaseItem[], row: number): void => {
      for (const item of items) {
        if (item.kind === 'end') {
          const spot = new ShelfCaseSpot();
          spot.row = row;
          spot.x = ShelfBookcaseLayout.PAD + item.x;
          spots.set(this.shelfCaseEndKey(row, item), spot);
          continue;
        }
        for (const piece of item.pieces) {
          const spot = this.shelfCasePieceSpot(item, piece);
          spot.row = row;
          spots.set(piece, spot);
        }
      }
    });
    return spots;
  }

  /** 拿起时眼前的各层（每层的东西）。 */
  shelfCaseCurrentItems(pageKey: string): ShelfCaseItem[][] {
    return this.shelfCaseRowDataSource(pageKey).allRows()
      .filter((row: ShelfCaseRow): boolean => !row.header)
      .map((row: ShelfCaseRow): ShelfCaseItem[] => row.items);
  }

  /**
   * 长按书柜里的一件（书、平放的一本、唱片、书盒、手动排序下的摆件）：能手动摆时拿起来跟着手指走，
   * 不能摆（多选、搜索、筛选）时照旧弹长按菜单。拿起后没拖就松手，由 endShelfCaseDrag 放回去再弹菜单。
   */
  beginShelfCaseDrag(piece: string, pageKey: string, event?: GestureEvent): void {
    this.shelfPiecePressAt = Date.now();
    if (this.isBookMultiSelect || this.shelfCaseDrag || this.shelfDecoDrag || this.shelfDecoDragKind) return;
    const source = this.shelfCaseRowDataSource(pageKey);
    const item = source.findPiece(piece);
    if (!item) return;
    if (!this.shelfCaseCanArrange(pageKey) || !source.planner) {
      this.showShelfCasePieceMenu(item, piece, event);
      return;
    }
    const row = this.measureTileGroupRect(this.shelfCaseRowId(item.row, pageKey));
    if (!row) {
      this.showShelfCasePieceMenu(item, piece, event);
      return;
    }
    this.putBackShelfCaseBook(false);
    const spot = this.shelfCasePieceSpot(item, piece);
    const drag = new ShelfCaseDrag();
    drag.piece = piece;
    drag.pageKey = pageKey;
    drag.book = item.kind === 'lie' ? item.books[Math.max(0, item.pieces.indexOf(piece))] : item.book;
    drag.group = item.group;
    drag.deco = item.deco;
    drag.event = event;
    drag.start = source.keyRows();
    drag.base = drag.start.map((keys: string[]): string[] => keys.filter((key: string): boolean => key !== piece));
    drag.startRow = item.row;
    drag.startX = spot.x - ShelfBookcaseLayout.PAD;
    for (const items of this.shelfCaseCurrentItems(pageKey)) {
      for (const one of items) if (one.kind !== 'end' && one.pieces.length > 0) drag.lefts.set(one.pieces[0], one.x);
    }
    // 从一摞里抽出一本：剩下的那摞留在原处（它的第一件可能换了）。
    if (item.kind === 'lie' && item.pieces[0] === piece && item.pieces.length > 1) drag.lefts.set(item.pieces[1], item.x);
    if (item.kind === 'lie') {
      const layer = Math.max(0, item.pieces.indexOf(piece));
      drag.width = item.lengths[layer];
      drag.height = item.thicks[layer];
    } else {
      drag.width = item.kind === 'book' && item.book ? ShelfBookcaseLayout.spineWidth(item.book) : item.width;
      drag.height = item.height;
    }
    drag.originX = row.x;
    drag.originY = row.y;
    drag.rectX = row.x + spot.x;
    drag.rectY = row.y + spot.y;
    drag.startScroll = this.shelfTileScrollerForPage(pageKey).currentOffset().yOffset;
    let shot: image.PixelMap | undefined = undefined;
    if (item.kind !== 'deco') {
      try {
        shot = this.getUIContext().getComponentSnapshot().getSync(this.shelfCasePieceId(piece, pageKey));
      } catch (e) {
        shot = undefined;
      }
    }
    this.shelfCaseDrag = drag;
    this.shelfCaseShifts = new Map<string, ShelfCaseSpot>();
    this.shelfCaseShiftRevision++;
    this.shelfCaseFlyImage = shot;
    this.shelfCaseFlyW = drag.width;
    this.shelfCaseFlyH = drag.height;
    this.shelfCaseFlyX = drag.rectX;
    this.shelfCaseFlyY = drag.rectY;
    this.shelfCaseFlyFade = 1;
    this.shelfCaseLift = 0;
    this.shelfCaseDragPage = pageKey;
    this.shelfCaseDragPiece = piece;
    this.pushBackShelfCasePrePull(false);
    this.getUIContext().animateTo({ duration: 240, curve: curves.springMotion(0.3, 0.7) }, (): void => {
      this.shelfCaseLift = 1;
    });
    ReaderHaptics.uiTick();
    this.showShelfDecoHint('', 0);
    if (this.shelfCaseScrollTimer >= 0) clearInterval(this.shelfCaseScrollTimer);
    this.shelfCaseScrollTimer = setInterval((): void => this.autoScrollShelfCase(), 16);
  }

  /** 不能拖时（或长按后没拖就松手）弹的长按菜单：书和唱片是书的菜单，书盒是分组菜单，摆件没有。 */
  showShelfCasePieceMenu(item: ShelfCaseItem, piece: string, event?: GestureEvent): void {
    if (this.isBookMultiSelect) return;
    this.shelfCaseMenuAt = Date.now();
    if (item.kind === 'box' && item.group) {
      this.captureContextMenuAnchor(event);
      this.pendingBookGroup = item.group;
      this.showBookGroupActionMenu = true;
      return;
    }
    const book = item.kind === 'lie' ? item.books[Math.max(0, item.pieces.indexOf(piece))] : item.book;
    if (book) this.showBookActions(book, event);
  }

  moveShelfCaseDrag(event: GestureEvent): void {
    const drag = this.shelfCaseDrag;
    if (!drag) return;
    drag.offsetX = event.offsetX;
    drag.offsetY = event.offsetY;
    if (Math.abs(drag.offsetX) > 4 || Math.abs(drag.offsetY) > 4) drag.moved = true;
    this.shelfCaseFlyX = drag.rectX + drag.offsetX;
    this.shelfCaseFlyY = drag.rectY + drag.offsetY;
    this.updateShelfCaseTarget();
  }

  shelfCaseScrolled(drag: ShelfCaseDrag): number {
    return this.shelfTileScrollerForPage(drag.pageKey).currentOffset().yOffset - drag.startScroll;
  }

  /** 拿着的书停在哪个书盒上（页面根节点里的中心点落在书盒里）；没有返回 -1。 */
  shelfCaseGroupUnder(drag: ShelfCaseDrag): number {
    if (!drag.piece.startsWith('b:') || this.isTileGroupPageKey(drag.pageKey)) return -1;
    const centerX = this.shelfCaseFlyX + drag.width / 2;
    const centerY = this.shelfCaseFlyY + drag.height / 2;
    const scrolled = this.shelfCaseScrolled(drag);
    for (const items of this.shelfCaseCurrentItems(drag.pageKey)) {
      for (const item of items) {
        if (item.kind !== 'box' || !item.group) continue;
        const key = `g:${item.group.groupId}`;
        const x = drag.originX + ShelfBookcaseLayout.PAD + item.x + this.shelfCaseShiftX(key, drag.pageKey);
        const y = drag.originY + (item.row - drag.startRow) * ShelfBookcaseLayout.ROW_PITCH - scrolled +
          ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.BOX_HEIGHT + this.shelfCaseShiftY(key, drag.pageKey);
        if (centerX > x - 6 && centerX < x + item.width + 6 &&
          centerY > y - 6 && centerY < y + ShelfBookcaseLayout.BOX_HEIGHT + 6) {
          return item.group.groupId;
        }
      }
    }
    return -1;
  }

  clearShelfCaseGroupHover(drag: ShelfCaseDrag): void {
    if (drag.overTimer >= 0) clearTimeout(drag.overTimer);
    drag.overTimer = -1;
    drag.overGroup = -1;
    if (this.shelfCaseDropGroup >= 0) this.setShelfCaseDropGroup(-1);
  }

  /**
   * 书盒亮起、熄灭用显式动画，不在书盒上挂 .animation()：那个属性每次重算（抽书挤开时每一件的平移都要重算）
   * 都会把整页刷一遍，3D 书的相机开着时每刷一遍还要等 3D 画面同步（真机每次约 8ms），抽书起步被拖慢。
   */
  setShelfCaseDropGroup(group: number): void {
    if (this.shelfCaseDropGroup === group) return;
    this.getUIContext().animateTo({ duration: 180, curve: Curve.FastOutSlowIn }, (): void => {
      this.shelfCaseDropGroup = group;
    });
  }

  /**
   * 按手指挪动的距离（加上这期间书架滚过的距离）算出眼下会落在哪一层的哪两件之间，预排一遍，
   * 别的东西按预排的位置挪开让位（层不重建，只是平移）。停在书盒上 420ms 后书盒亮起，松手就放进那个分组。
   */
  updateShelfCaseTarget(): void {
    const drag = this.shelfCaseDrag;
    const planner = drag ? this.shelfCaseRowDataSource(drag.pageKey).planner : null;
    if (!drag || !planner) return;
    const group = this.shelfCaseGroupUnder(drag);
    if (group >= 0) {
      if (drag.overGroup !== group) {
        this.clearShelfCaseGroupHover(drag);
        drag.overGroup = group;
        drag.overTimer = setTimeout((): void => {
          drag.overTimer = -1;
          if (this.shelfCaseDrag === drag && drag.overGroup === group) {
            this.setShelfCaseDropGroup(group);
            ReaderHaptics.uiTick();
          }
        }, 420);
      }
      return;
    }
    if (drag.overGroup >= 0) this.clearShelfCaseGroupHover(drag);
    const scrolled = this.shelfCaseScrolled(drag);
    const row = Math.max(0, Math.min(drag.base.length,
      drag.startRow + Math.round((drag.offsetY + scrolled) / ShelfBookcaseLayout.ROW_PITCH)));
    const center = drag.startX + drag.offsetX + drag.width / 2;
    // 空位散开时拖到哪停哪：别的东西尽量留在拿起时的位置，拿着的这件落在松手的地方，压到的往右推。
    const free = planner.options.spacing !== 'left';
    const left = Math.max(0, Math.round(drag.startX + drag.offsetX));
    const index = row < drag.base.length ? planner.dropIndex(drag.base[row], center, row,
      free ? planner.gapsFromLefts(drag.base[row], row, drag.lefts) : undefined) : 0;
    if (row === drag.targetRow && index === drag.targetIndex &&
      (!free || Math.abs(left - drag.lastLeft) < 2)) {
      return;
    }
    drag.targetRow = row;
    drag.targetIndex = index;
    drag.lastLeft = left;
    const preview = drag.base.map((keys: string[]): string[] => keys.slice());
    if (row >= preview.length) preview.push([drag.piece]);
    else preview[row].splice(index, 0, drag.piece);
    drag.preview = planner.cascade(preview, row);
    const lefts = new Map<string, number>(drag.lefts);
    lefts.set(drag.piece, left);
    const current = this.shelfCaseCurrentItems(drag.pageKey);
    const laid: ShelfCaseItem[][] = drag.preview.map((keys: string[], at: number): ShelfCaseItem[] => {
      // 没动过的层（和拿起时一样、又不是拿起或放下的那层）照眼前的摆，不用重排。
      if (free && at !== row && at < current.length && at < drag.start.length &&
        keys.join('|') === drag.start[at].join('|')) {
        return current[at];
      }
      const rowGaps = free ? planner.gapsFromLefts(keys, at, lefts) : ShelfCasePlanner.PACKED;
      return planner.layoutRow(keys, planner.options.ends, at, rowGaps).items;
    });
    // 实际排出来的空位（放不下时收过）才是松手后记下的。
    drag.previewGaps = new Map<string, number>();
    laid.forEach((items: ShelfCaseItem[]): void => items.forEach((item: ShelfCaseItem): void => {
      if (item.gap > 0 && item.pieces.length > 0) drag.previewGaps.set(item.pieces[0], item.gap);
    }));
    const now = this.shelfCaseSpots(current);
    const next = this.shelfCaseSpots(laid);
    const shifts = new Map<string, ShelfCaseSpot>();
    now.forEach((spot: ShelfCaseSpot, key: string): void => {
      if (key === drag.piece) return;
      const to = next.get(key);
      const shift = new ShelfCaseSpot();
      if (!to) {
        // 书挡：预排里这一层没有了就藏起来。
        shift.row = -1;
      } else {
        shift.x = to.x - spot.x;
        shift.y = (to.row - spot.row) * ShelfBookcaseLayout.ROW_PITCH + to.y - spot.y;
      }
      if (shift.row < 0 || shift.x !== 0 || shift.y !== 0) shifts.set(key, shift);
    });
    this.getUIContext().animateTo({ duration: 220, curve: curves.springMotion(0.32, 0.9) }, (): void => {
      this.shelfCaseShifts = shifts;
      this.shelfCaseShiftRevision++;
    });
  }

  /**
   * 拖到书架上下边缘时带着列表滚。拿起来的那一层要留在列表的缓存范围里（滚出去被回收，手势就断了）：拖动时列表多缓存几层，
   * 一次拖动最多滚出九层。
   */
  autoScrollShelfCase(): void {
    const drag = this.shelfCaseDrag;
    if (!drag) return;
    const center = this.shelfCaseFlyY + drag.height / 2;
    const top = this.bookshelfTopOverlayHeight(drag.pageKey) + 36;
    const bottom = this.contextViewportHeight - this.bookshelfListBottomInset() - 36;
    const step = center < top ? -8 : (center > bottom ? 8 : 0);
    if (step === 0) return;
    const scroller = this.shelfTileScrollerForPage(drag.pageKey);
    const offset = scroller.currentOffset().yOffset;
    if (Math.abs(offset + step - drag.startScroll) > ShelfBookcaseLayout.ROW_PITCH * BookshelfPage.SHELF_CASE_DRAG_ROWS) {
      return;
    }
    scroller.scrollBy(0, step);
    this.updateShelfCaseTarget();
  }

  /** 第一次手动摆之前：先后从眼前这个排序的顺序开始（根视图的书和书盒在前，其余的书接着按这个排序）。 */
  seedShelfManualOrder(): void {
    if (ShelfCaseArrangeStore.hasOrder()) return;
    const mode = this.sortMode === 'manual' ? 'recentRead' : this.sortMode;
    const sorted = this.sortBooks(this.allBooks, mode);
    const keys: string[] = this.getSortedTileRootEntries(sorted.filter((book: Book): boolean => !book.isPrivate), mode, 'all')
      .map((entry: ShelfTileSortEntry): string => ShelfBookcaseLayout.pieceKey(entry));
    sorted.forEach((book: Book): void => {
      keys.push(ShelfCaseArrangeStore.pieceKeyOfBook(book.bookUrl));
    });
    ShelfCaseArrangeStore.startOrder(getContext(this), keys);
  }

  /** 松手。cancelled：长按后没拖就松手（放回去、弹长按菜单），或手势被打断、页面要走（放回去）。 */
  endShelfCaseDrag(cancelled: boolean): void {
    const drag = this.shelfCaseDrag;
    if (!drag) return;
    this.shelfCaseDrag = null;
    if (this.shelfCaseScrollTimer >= 0) clearInterval(this.shelfCaseScrollTimer);
    this.shelfCaseScrollTimer = -1;
    const accepted = this.shelfCaseDropGroup;
    this.clearShelfCaseGroupHover(drag);
    if (!this.shelfComponentActive) {
      this.clearShelfCaseDragState();
      return;
    }
    const scrolled = this.shelfCaseScrolled(drag);
    if (!cancelled && accepted >= 0 && drag.book) {
      this.dropShelfCaseBookIntoGroup(drag, accepted, scrolled);
      return;
    }
    const rows = drag.preview.filter((keys: string[]): boolean => keys.length > 0);
    const planner = this.shelfCaseRowDataSource(drag.pageKey).planner;
    const free = !!planner && planner.options.spacing !== 'left';
    const moved = free && drag.moved && Math.abs(drag.offsetX) >= 3;
    const changed = !cancelled && drag.targetRow >= 0 &&
      (moved || JSON.stringify(rows) !== JSON.stringify(drag.start));
    if (!changed) {
      this.flyShelfCasePieceTo(drag.rectX, drag.rectY - scrolled);
      if (!drag.moved) {
        const item = this.shelfCaseRowDataSource(drag.pageKey).findPiece(drag.piece);
        if (item) this.showShelfCasePieceMenu(item, drag.piece, drag.event);
      }
      return;
    }
    const context = getContext(this);
    const switched = this.sortMode !== 'manual';
    if (switched) this.seedShelfManualOrder();
    ShelfCaseArrangeStore.saveRows(context, drag.pageKey, rows, free ? drag.previewGaps : undefined);
    // 马上按新的各层重排：层重建在新位置上，让位的平移同时清掉；浮着的那件飞到它落下的地方再现身。
    this.shelfCaseShifts = new Map<string, ShelfCaseSpot>();
    this.shelfCaseShiftRevision++;
    if (switched) {
      this.persistShelfSortMode('manual');
      this.reorderShelfForSortMode('manual');
      HdsFeedback.showToast('已改为手动排序');
    } else {
      this.shelfCategoryRevision++;
    }
    this.shelfCategoryPage(drag.pageKey);
    let targetX = drag.rectX;
    let targetY = drag.rectY - scrolled;
    const landed = this.shelfCaseRowDataSource(drag.pageKey).findPiece(drag.piece);
    if (landed) {
      const spot = this.shelfCasePieceSpot(landed, drag.piece);
      targetX = drag.originX + spot.x;
      targetY = drag.originY + (landed.row - drag.startRow) * ShelfBookcaseLayout.ROW_PITCH - scrolled + spot.y;
    }
    ReaderHaptics.uiTick();
    this.flyShelfCasePieceTo(targetX, targetY);
  }

  /** 浮着的那件落回 (x, y)，落稳后架上那件现身。 */
  flyShelfCasePieceTo(x: number, y: number): void {
    this.getUIContext().animateTo({ duration: 240, curve: Curve.FastOutSlowIn, onFinish: (): void => {
      if (this.shelfCaseDrag) return;
      this.clearShelfCaseDragState();
    } }, (): void => {
      this.shelfCaseFlyX = x;
      this.shelfCaseFlyY = y;
      this.shelfCaseLift = 0;
      this.shelfCaseShifts = new Map<string, ShelfCaseSpot>();
      this.shelfCaseShiftRevision++;
    });
  }

  clearShelfCaseDragState(): void {
    this.shelfCaseDragPiece = '';
    this.shelfCaseDragPage = '';
    this.shelfCaseFlyImage = undefined;
    this.setShelfCaseDropGroup(-1);
    this.shelfCaseShifts = new Map<string, ShelfCaseSpot>();
    this.shelfCaseShiftRevision++;
  }

  /** 松手时停在亮起的书盒上：这本书缩进书盒、移到那个分组。 */
  dropShelfCaseBookIntoGroup(drag: ShelfCaseDrag, groupId: number, scrolled: number): void {
    const book = drag.book as Book;
    let targetX = this.shelfCaseFlyX;
    let targetY = this.shelfCaseFlyY;
    for (const items of this.shelfCaseCurrentItems(drag.pageKey)) {
      for (const item of items) {
        if (item.kind !== 'box' || !item.group || item.group.groupId !== groupId) continue;
        targetX = drag.originX + ShelfBookcaseLayout.PAD + item.x + (item.width - drag.width) / 2;
        targetY = drag.originY + (item.row - drag.startRow) * ShelfBookcaseLayout.ROW_PITCH - scrolled +
          ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.BOX_HEIGHT / 2 - drag.height / 2;
      }
    }
    ReaderHaptics.uiTick();
    // 架上那本一直藏着，等书架按新分组重新读完（它从这一页消失）再收起拖动状态，不在中间闪回原处。
    this.getUIContext().animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, (): void => {
      this.shelfCaseFlyX = targetX;
      this.shelfCaseFlyY = targetY;
      this.shelfCaseLift = 0;
      this.shelfCaseFlyFade = 0;
      this.shelfCaseShifts = new Map<string, ShelfCaseSpot>();
      this.shelfCaseShiftRevision++;
    });
    const name = this.shelfGroups.find((group: BookGroup): boolean => group.groupId === groupId)?.groupName || '分组';
    AppDatabase.getInstance().updateBooksGroup([book.bookUrl], groupId).then(async (): Promise<void> => {
      await this.loadBooks();
      if (!this.shelfCaseDrag) this.clearShelfCaseDragState();
      HdsFeedback.showToast(`已放进“${name}”`);
    }).catch((e: Error): void => {
      console.warn('拖进分组失败:', e.message);
      if (!this.shelfCaseDrag) this.clearShelfCaseDragState();
      HdsFeedback.showToast('放进分组失败');
    });
  }

  /** 长按菜单顶上的“摆放”：自动（空串）、竖放、斜靠、平放。选了马上重排，菜单不收，下面的说明跟着换。 */
  setShelfCaseBookPose(book: Book, pose: string): void {
    ShelfCaseArrangeStore.setPose(getContext(this), book.bookUrl, pose);
    this.shelfCategoryRevision++;
    this.shelfCategoryPage(this.shelfPageKey());
    this.shelfCasePoseRevision++;
  }

  shelfCasePoseOf(book: Book): string {
    return this.shelfCasePoseRevision >= 0 ? ShelfCaseArrangeStore.poseOf(book.bookUrl) : '';
  }

  /** 书柜长按菜单顶上的一行“摆放　展开 ›”：点进去换成五种摆放的列表（shelfCasePosePane）。 */
  @Builder
  shelfCasePoseRow(book: Book) {
    Column() {
      Row({ space: 10 }) {
        Stack() {
          this.shelfCasePoseIcon(this.shelfCasePoseOf(book), this.primaryTextColor())
        }
        .width(22)
        .scale({ x: 0.78, y: 0.78 })
        Text('摆放')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
        Text(this.shelfCasePoseLabel(this.shelfCasePoseOf(book)))
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
        Text('›')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.subTextColor())
      }
      .width('100%')
      .height(44)
      .padding({ left: 12, right: 12 })
      .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
      .stateStyles({
        normal: {
          .backgroundColor(Color.Transparent)
        },
        pressed: {
          .backgroundColor('#1A808080')
        }
      })
      .accessibilityText(`摆放，${this.shelfCasePoseLabel(this.shelfCasePoseOf(book))}`)
      .onClick(() => {
        this.bookActionPoseOpen = true;
      })
      Divider()
        .strokeWidth(0.5)
        .color(this.appDarkMode ? '#26FFFFFF' : '#14000000')
        .margin({ left: 12, right: 12, top: 2, bottom: 2 })
    }
    .width('100%')
  }

  /** 点进“摆放”后的整张菜单：顶上“‹ 摆放”返回，下面五项竖着排，每项一句说明，选中的带勾；选完回到上一级。 */
  @Builder
  shelfCasePosePane(book: Book) {
    Column() {
      Row({ space: 6 }) {
        Text('‹')
          .fontSize(20)
          .fontColor(this.subTextColor())
          .width(18)
          .textAlign(TextAlign.Center)
        Text('摆放')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
      }
      .width('100%')
      .height(42)
      .padding({ left: 8, right: 12 })
      .accessibilityText('返回')
      .onClick(() => {
        this.bookActionPoseOpen = false;
      })
      ForEach(['', 'stand', 'lean', 'lie', 'open'], (pose: string) => {
        Row({ space: 10 }) {
          this.shelfCasePoseIcon(pose, this.shelfCasePoseOf(book) === pose ? this.accentColor() : this.primaryTextColor())
          Column({ space: 1 }) {
            Text(this.shelfCasePoseLabel(pose))
              .fontSize(AppFontSize.BODY)
              .fontWeight(this.shelfCasePoseOf(book) === pose ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.shelfCasePoseOf(book) === pose ? this.accentColor() : this.primaryTextColor())
            Text(this.shelfCasePoseNote(book, pose))
              .fontSize(AppFontSize.MICRO)
              .fontColor(this.subTextColor())
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          if (this.shelfCasePoseOf(book) === pose) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(16)
              .fontColor([this.accentColor()])
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .borderRadius(12)
        .backgroundColor(this.shelfCasePoseOf(book) === pose ? this.selectedSoftBackgroundColor() : Color.Transparent)
        .accessibilityText(this.shelfCasePoseLabel(pose))
        .onClick(() => {
          this.setShelfCaseBookPose(book, pose);
          setTimeout(() => {
            this.bookActionPoseOpen = false;
          }, 220);
        })
      }, (pose: string) => pose || 'auto')
      if (this.shelfCasePoseWarn(book)) {
        Text(this.shelfCasePoseWarn(book))
          .fontSize(AppFontSize.MICRO)
          .lineHeight(15)
          .fontColor(this.subTextColor())
          .width('100%')
          .padding({ left: 10, right: 10, top: 6, bottom: 4 })
      }
    }
    .width('100%')
  }

  /** 列表里每种摆放下面的一句：“自动”说现在按什么摆。 */
  shelfCasePoseNote(book: Book, pose: string): string {
    if (pose === 'stand') return '立着';
    if (pose === 'lean') return '靠着右边的书';
    if (pose === 'lie') return '连着的摞成一摞';
    if (pose === 'open') return '点一下就打开';
    if (this.bookshelfBookcaseTidy) return '跟着整齐，竖放';
    const item = this.shelfCaseRowDataSource(this.shelfPageKey()).findPiece(`b:${book.bookUrl}`);
    const now = !item ? '' : (item.kind === 'lie' ? 'lie' : (item.open ? 'open' : (item.angle > 0 ? 'lean' : 'stand')));
    return now ? `现在是${this.shelfCasePoseLabel(now)}` : '按书自己定';
  }

  /** 选了斜靠却没靠上时列表底下补一句。 */
  shelfCasePoseWarn(book: Book): string {
    const want = this.shelfCasePoseOf(book);
    if (want !== 'lean') return '';
    const item = this.shelfCaseRowDataSource(this.shelfPageKey()).findPiece(`b:${book.bookUrl}`);
    const now = !item ? '' : (item.kind === 'lie' ? 'lie' : (item.angle > 0 ? 'lean' : 'stand'));
    return now && now !== 'lean' ? '右边没有立着的书或书挡，先立着放。' : '';
  }

  shelfCasePoseLabel(pose: string): string {
    if (pose === 'stand') return '竖放';
    if (pose === 'lean') return '斜靠';
    if (pose === 'lie') return '平放';
    if (pose === 'open') return '展开';
    return '自动';
  }

  /** 摆放选项上的小图：几条书脊竖着、斜着、摞着，展开是一条书脊带着斜出来的封面。 */
  @Builder
  shelfCasePoseIcon(pose: string, color: ResourceColor) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (pose === 'stand') {
        Rect().width(7).height(20).radius(1.4).fill(color).position({ x: 7, y: 1 })
        Rect().width(7).height(17).radius(1.4).fill(color).opacity(0.45).position({ x: 16, y: 4 })
      } else if (pose === 'lean') {
        Rect().width(7).height(19).radius(1.4).fill(color).position({ x: 8, y: 3 })
          .rotate({ angle: 16, centerX: 7, centerY: 19 })
        Rect().width(7).height(20).radius(1.4).fill(color).opacity(0.45).position({ x: 18, y: 2 })
      } else if (pose === 'lie') {
        Rect().width(24).height(6).radius(1.4).fill(color).position({ x: 3, y: 15 })
        Rect().width(21).height(6).radius(1.4).fill(color).opacity(0.45).position({ x: 5, y: 9 })
      } else if (pose === 'open') {
        Rect().width(5).height(20).radius(1.2).fill(color).opacity(0.55).position({ x: 4, y: 1 })
        Polygon({ width: 18, height: 22 })
          .points([[0, 2], [16, 0], [16, 20], [0, 18]])
          .fill(color)
          .position({ x: 9, y: 0 })
      } else {
        Rect().width(6).height(18).radius(1.2).fill(color).opacity(0.9).position({ x: 2, y: 3 })
        Rect().width(6).height(16).radius(1.2).fill(color).opacity(0.55).position({ x: 10, y: 5 })
          .rotate({ angle: 14, centerX: 6, centerY: 16 })
        Rect().width(12).height(5).radius(1.2).fill(color).opacity(0.9).position({ x: 17, y: 16 })
        Rect().width(10).height(5).radius(1.2).fill(color).opacity(0.55).position({ x: 18, y: 11 })
      }
    }
    .width(30)
    .height(22)
  }

  /** 拖着的那件：截图（摆件直接画一件）浮在页面最上层，下面一道落点的光。 */
  @Builder
  shelfCaseFlyer() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfCaseFlyImage) {
        Image(this.shelfCaseFlyImage)
          .width(this.shelfCaseFlyW)
          .height(this.shelfCaseFlyH)
          .objectFit(ImageFit.Fill)
          .borderRadius(2)
      } else if (this.shelfCaseDragPiece.startsWith('d:')) {
        ShelfOrnamentView({
          kind: this.shelfCaseDragPiece.substring(2),
          dark: this.appDarkMode,
          clockLive: this.bookshelfBookcaseDecorClockLive,
          effects: this.bookshelfBookcaseDecorEffects,
          playing: this.ambientSoundOn,
          accent: this.buttonColor(),
          frameCover: this.shelfFrameCover
        })
      } else {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(3)
          .backgroundColor(this.buttonColor())
      }
    }
    .width(this.shelfCaseFlyW)
    .height(this.shelfCaseFlyH)
    .position({ x: this.shelfCaseFlyX, y: this.shelfCaseFlyY })
    .translate({ y: -10 * this.shelfCaseLift })
    .scale({ x: (1 + 0.08 * this.shelfCaseLift) * (0.4 + 0.6 * this.shelfCaseFlyFade),
      y: (1 + 0.08 * this.shelfCaseLift) * (0.4 + 0.6 * this.shelfCaseFlyFade), centerX: '50%', centerY: '50%' })
    .rotate({ angle: this.shelfCaseDragPiece.startsWith('d:') ? -3 * this.shelfCaseLift : 0, centerX: '50%', centerY: '100%' })
    .opacity(this.shelfCaseFlyFade)
    .shadow({ radius: 6 + 14 * this.shelfCaseLift, color: this.appDarkMode ? '#99000000' : '#47302418',
      offsetX: 3 + 5 * this.shelfCaseLift, offsetY: 3 + 9 * this.shelfCaseLift })
    .hitTestBehavior(HitTestMode.None)
  }

  shelfDecoBubbleText(): string {
    if (this.shelfDecoHint === 'sound') {
      return AmbientSoundStyles.label(this.ambientSoundStyle) + (this.ambientSoundPreparing ? ' · 准备中' : '');
    }
    return this.shelfDecoHint === 'off' ? '已关闭' : '背景声没有开启';
  }

  /**
   * 贴着物件的提示气泡，尖角指着它。sound 为 false 是抽出的那本书旁边的“再点一下打开”（点它也能打开），
   * 为 true 是收音机旁边的：背景声开着时写当前是哪一种，点它换下一种。
   */
  @Builder
  shelfHintBubble(sound: boolean) {
    Stack({ alignContent: (sound ? this.shelfDecoBubble.below : this.shelfBookBubble.below) ? Alignment.Top :
      Alignment.Bottom }) {
      Row()
        .width(10)
        .height(10)
        .borderRadius(2)
        .backgroundColor(this.cardColor())
        .border({ width: ThemeRuntime.glassBorderWidth(), color: this.glassBorderColor() })
        .rotate({ angle: 45 })
        .translate({ x: sound ? this.shelfDecoBubble.arrow : this.shelfBookBubble.arrow,
          y: (sound ? this.shelfDecoBubble.below : this.shelfBookBubble.below) ? -5 : 5 })
      Row({ space: 6 }) {
        if (sound && this.shelfDecoHint === 'sound') {
          Text('♪')
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.buttonColor())
        }
        Text(sound ? this.shelfDecoBubbleText() : (this.shelfBookBubbleCloud ? '再点一下下载' : '再点一下打开'))
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
        if (sound && this.shelfDecoHint === 'sound') {
          Text('换一种')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.buttonColor())
            .padding({ left: 7 })
            .border({ width: { left: 0.5 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
        }
      }
      .padding({ left: 11, right: 11, top: 6, bottom: 6 })
      .borderRadius(13)
      .backgroundColor(this.cardColor())
      .border({ width: ThemeRuntime.glassBorderWidth(), color: this.glassBorderColor() })
      .shadow({ radius: 12, color: this.appDarkMode ? '#99000000' : '#40302418', offsetY: 5 })
    }
    .position({ x: sound ? this.shelfDecoBubble.x : this.shelfBookBubble.x,
      y: sound ? this.shelfDecoBubble.y : this.shelfBookBubble.y })
    .markAnchor({ x: '50%', y: (sound ? this.shelfDecoBubble.below : this.shelfBookBubble.below) ? '0%' : '100%' })
    .opacity(sound ? 1 : this.shelfCasePullProgress() * this.shelfBookBubbleClear)
    .hitTestBehavior((sound ? this.shelfDecoHint !== 'sound' : this.shelfBookBubbleClear < 1) ? HitTestMode.None :
      HitTestMode.Default)
    .transition(TransitionEffect.OPACITY.animation({ duration: 180 }))
    .onClick((): void => {
      if (sound) {
        this.switchShelfAmbientStyle();
      } else if (this.shelfCasePulledBook) {
        this.openPulledShelfCaseBook(this.shelfCasePulledBook, -1, -1);
      }
    })
  }

  /** 拖动时浮在最上层的那件摆件，和它会落下的那一层搁板上的一道亮痕（深色书架上影子看不见，用按钮色）。 */
  @Builder
  shelfDecoFlyer() {
    Row()
      .width(ShelfOrnaments.width(this.shelfDecoDragKind) * 0.9)
      .height(4)
      .borderRadius(2)
      .backgroundColor(this.buttonColor())
      .shadow({ radius: 10, color: this.buttonColor() })
      .position({ x: this.shelfDecoMarkX + ShelfOrnaments.width(this.shelfDecoDragKind) * 0.05,
        y: this.shelfDecoMarkY - 4 })
      .opacity(0.6 * this.shelfDecoLift)
      .hitTestBehavior(HitTestMode.None)
    Stack({ alignContent: Alignment.TopStart }) {
      ShelfOrnamentView({
        kind: this.shelfDecoDragKind,
        dark: this.appDarkMode,
        clockLive: this.bookshelfBookcaseDecorClockLive,
        effects: this.bookshelfBookcaseDecorEffects,
        playing: this.ambientSoundOn,
        accent: this.buttonColor(),
        frameCover: this.shelfFrameCover
      })
    }
    .width(ShelfOrnaments.width(this.shelfDecoDragKind))
    .height(ShelfOrnaments.height(this.shelfDecoDragKind))
    .position({ x: this.shelfDecoFlyX, y: this.shelfDecoFlyY })
    .translate({ y: -12 * this.shelfDecoLift })
    .scale({ x: 1 + 0.12 * this.shelfDecoLift, y: 1 + 0.12 * this.shelfDecoLift, centerX: '50%', centerY: '100%' })
    .rotate({ angle: -4 * this.shelfDecoLift, centerX: '50%', centerY: '100%' })
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 书脊上的书名：去掉括号里的版本说明（（精校版）、【完结】等）、空白与标点，书名签上一格都不浪费；
   * 全去光了就用原名。
   */
  shelfCaseSpineTitle(book: Book): string {
    const name = this.shelfTileBookDisplayName(book) || '书';
    const trimmed = name.replace(/[（(【\[〔《<][^）)】\]〕》>]*[）)】\]〕》>]/g, '')
      .replace(/[\s\p{P}\p{S}]/gu, '');
    const title = trimmed || name;
    // 西文书名整行转着排，不用换；中文书名逐字竖排，字母拼的罗马数字并成一格。
    return ShelfParchment.isLatinTitle(title) ? title : ShelfParchment.foldRomanNumerals(title);
  }

  /** 书脊上书名的样式；“书脊显示书名”关着时为空串。 */
  shelfCaseTitleStyle(): string {
    return this.bookshelfBookcaseTitleSlip ? this.bookshelfBookcaseTitleStyle : '';
  }

  /** 有声书（唱片封套）的书名放法：bar 封套底条、slip 侧标题签、tab 顶部标签；书脊不显示书名时为空串，唱片上也不画。 */
  shelfCaseRecordTitle(): string {
    return this.shelfCaseTitleStyle() ?
      BookshelfDisplaySettingsStore.normalizeRecordTitle(this.bookshelfBookcaseRecordTitle) : '';
  }

  shelfCaseParchment(): boolean {
    return this.bookshelfBookcaseParchment && this.isBookcaseLayout();
  }

  /** 这本书在书架上显示的封面地址（主题封面或图集里正停着的那张）；资源图等拿不到地址的返回空串。 */
  shelfCaseCoverAddress(book: Book): string {
    let source: ResourceStr = '';
    if (this.shouldUseThemeBookCoverFor(book)) {
      source = this.themeCoverShown(book);
    } else {
      const cover = this.galleryCoverShown(book);
      source = cover ? this.imageCover(cover) : '';
    }
    return typeof source === 'string' ? source : '';
  }

  /** 原封面主色（#RRGGBB），还没取到时排队去取并返回空串；读 shelfParchmentRevision，取到后重画。 */
  shelfCaseCoverTone(book: Book): string {
    if (this.shelfParchmentRevision < 0) return '';
    const source = this.shelfCaseCoverAddress(book);
    if (!source) return '';
    const tone = ShelfParchmentTones.tone(source);
    if (!tone) ShelfParchmentTones.request(getContext(this), source);
    return tone;
  }

  /** 羊皮纸的纸色：跟随封面时由封面主色调出（还没取到先用色板），否则按书从色板里分配。 */
  shelfCasePaper(book: Book): string {
    if (this.bookshelfBookcaseParchmentTone === 'palette') return ShelfParchment.paletteColor(book.bookUrl);
    return ShelfParchment.paperFromTone(this.shelfCaseCoverTone(book), book.bookUrl);
  }

  /** 书脊、封面的一套颜色：羊皮纸按纸色；包原封面时按封面主色（素印的字色、柔边，皮标的皮色），没取到按深底处理。 */
  shelfCaseLook(book: Book): ShelfParchmentLook {
    if (this.shelfCaseParchment()) return ShelfParchment.look(this.shelfCasePaper(book));
    return ShelfParchment.look(this.shelfCaseCoverTone(book) || '#3A342E');
  }

  /** 羊皮纸书柜里最近在读的那本露出一截丝带书签。 */
  shelfCaseRibbon(book: Book): boolean {
    if (!this.shelfCaseParchment()) return false;
    if (this.shelfCaseRibbonBooks !== this.allBooks) {
      this.shelfCaseRibbonBooks = this.allBooks;
      let latest: Book | null = null;
      for (const item of this.allBooks) {
        if (item.durChapterTime > 0 && (!latest || item.durChapterTime > latest.durChapterTime)) latest = item;
      }
      this.shelfCaseRibbonUrl = latest ? latest.bookUrl : '';
    }
    return this.shelfCaseRibbonUrl === book.bookUrl;
  }

  /** 书脊书名与羊皮纸封面的字体：阅读页当前字体，没有自定义字体时用系统字体。 */
  shelfCaseFontFamily(): string {
    return this.shelfReaderFontFamily || '';
  }

  shelfCaseAuthor(book: Book): string {
    return (book.author || '').replace(/\s+/g, ' ').trim();
  }

  /** 书脊上的书名（四种样式之一）。 */
  @Builder
  shelfCaseTitleArt(book: Book, width: number, height: number, lying: boolean) {
    if (this.shelfCaseTitleStyle()) {
      shelfSpineTitle({
        title: this.shelfCaseSpineTitle(book), style: this.shelfCaseTitleStyle(), width: width, height: height,
        lying: lying, look: this.shelfCaseLook(book), paper: this.shelfCaseParchment(),
        fontFamily: this.shelfCaseFontFamily()
      })
    }
  }

  /** 羊皮纸书脊的纸面；烫金样式的金线由书名那一层画，这里不再压线。 */
  @Builder
  shelfCasePaperSpine(book: Book, width: number, height: number, lying: boolean) {
    shelfSpineSurface({
      width: width, height: height, lying: lying, look: this.shelfCaseLook(book),
      bands: this.shelfCaseTitleStyle() !== ShelfParchment.STYLE_GILT
    })
  }

  /** 羊皮纸封面（抽出来露出的那一面、垫着接关书的那一面、截给 3D 书和阅读页的那一张都用它）。 */
  @Builder
  shelfCaseParchmentCoverArt(book: Book, width: number, height: number) {
    shelfParchmentCover({
      title: this.shelfCaseSpineTitle(book), author: this.shelfCaseAuthor(book),
      style: this.shelfCaseTitleStyle() || ShelfParchment.STYLE_PRINT, width: width, height: height,
      look: this.shelfCaseLook(book), fontFamily: this.shelfCaseFontFamily(), ribbon: this.shelfCaseRibbon(book)
    })
  }

  /**
   * 抽出来的书的封面一面：羊皮纸时画纸面封面，否则是原封面。measureScope 不为空时带量位置的 id
   * （开书从它放大），与原来 coverView 的写法一致。
   */
  @Builder
  shelfCaseCoverFace(book: Book, width: number, height: number, measureScope: string) {
    if (this.shelfCaseParchment()) {
      Stack() {
        this.shelfCaseParchmentCoverArt(book, width, height)
      }
      .width(width)
      .height(height)
      // 没下载的书和架上那条羊皮纸书脊一样灰。
      .grayscale(CloudAutoSync.isPlaceholder(book) ? BookshelfPage.SHELF_CASE_CLOUD_PAPER_GRAY : 0)
      .opacity(CloudAutoSync.isPlaceholder(book) ? BookshelfPage.SHELF_CASE_CLOUD_PAPER_ALPHA : 1)
      .id(measureScope ? this.shelfCoverElementId(book, measureScope) : '')
      .onAppear(() => this.ensureShelfBookCoverCache(book))
    } else {
      this.coverView(book, width, height, ImageFit.Cover, false, !!measureScope, measureScope, 0, -1, true, true, false)
    }
  }

  /** 这一页预先抽出的书：按最近阅读取这一页书柜里立着、平放着的书（不含唱片封套），按层的数组认缓存。 */
  shelfCasePrePullUrls(pageKey: string): string[] {
    const count = BookshelfDisplaySettingsStore.normalizeBookcasePrePull(this.bookshelfBookcasePrePull);
    if (count <= 0 || !this.isBookcaseLayout()) return [];
    // 直接取已有的页，不在构建中途重排这一页。
    const page = (this.isTileGroupPageKey(pageKey) ? this.tileGroupPages : this.shelfCategoryPages).get(pageKey);
    const source = page ? this.shelfCaseSources.get(page) : undefined;
    if (!source) return [];
    const rows = source.allRows();
    const key = `${pageKey}:${count}:${BookshelfSortHelper.heldRevision}:${this.shelfCaseLandUrl}`;
    if (rows === this.shelfCasePrePullRows && key === this.shelfCasePrePullKey) return this.shelfCasePrePullUrlList;
    const books: Book[] = [];
    for (const row of rows) {
      for (const item of row.items) {
        if (item.kind === 'book' && item.book) books.push(item.book);
        else if (item.kind === 'lie') books.push(...item.books);
      }
    }
    // 刚读完、书架还没刷新的那本排最前（见 shelfCaseLandUrl）。
    const land = this.shelfCaseLandUrl;
    const picked = books.filter((book: Book): boolean => book.bookUrl === land || BookshelfSortHelper.getBookReadTime(book) > 0)
      .sort((a: Book, b: Book): number => (b.bookUrl === land ? 1 : 0) - (a.bookUrl === land ? 1 : 0) ||
        BookshelfSortHelper.getBookReadTime(b) - BookshelfSortHelper.getBookReadTime(a))
      .slice(0, count).map((book: Book): string => book.bookUrl);
    this.shelfCasePrePullRows = rows;
    this.shelfCasePrePullKey = key;
    this.shelfCasePrePullUrlList = picked;
    return picked;
  }

  /**
   * 这本书此刻按“预先抽出”画：最近阅读的那几本，以及摆放设成“展开”的书（层里给它留了封面的位置，一直开着）。
   * 点开抽出的那本、多选、拖动摆放时都不算。
   */
  shelfCasePrePulled(book: Book, pageKey: string): boolean {
    if (!this.shelfCasePrePullShown || this.isBookMultiSelect || this.shelfCaseDragPiece ||
      this.shelfCasePulledUrl === book.bookUrl) {
      return false;
    }
    if (this.shelfCasePoseOf(book) === 'open' && !BookTypeSupport.isAudio(book)) return true;
    return this.shelfCasePrePullUrls(pageKey).includes(book.bookUrl);
  }

  onShelfCasePrePullSettingChanged(): void {
    // 点开的书还在外面：预先抽出的先不算抽着，不然两侧会被挤开两次；那本放回去时再抽出来。
    if (this.shelfCasePulledUrl) this.pushBackShelfCasePrePull(false);
    this.restoreShelfCasePrePull(true);
  }

  /** 把预先抽出的几本推回去（点别的书抽出、拖动摆放、收拢一层时）。animated 为 false 时直接收起。 */
  pushBackShelfCasePrePull(animated: boolean = true): void {
    this.settleShelfCaseLanding();
    if (!this.shelfCasePrePullShown) return;
    // 没开“预先抽出”时抽着的只有固定展开的书，它们有自己的位置，不收；拖动、多选时由 shelfCasePrePulled 换回书脊。
    if (BookshelfDisplaySettingsStore.normalizeBookcasePrePull(this.bookshelfBookcasePrePull) <= 0) return;
    if (!animated || this.shelfCasePrePullTurn <= 0) {
      this.shelfCasePrePullSerial++;
      try {
        this.shelfCasePrePullAnimator?.cancel();
      } catch (_) {
        // 已经结束。
      }
      this.shelfCasePrePullShown = false;
      this.shelfCasePrePullTurn = 0;
      return;
    }
    this.shelfCasePrePullOut = false;
    this.animateShelfCasePrePull(0, 220, (): void => {
      this.noteShelfCaseSpinesBack(this.shelfCasePrePullUrls(this.shelfPageKey()));
      this.shelfCasePrePullShown = false;
    });
  }

  private noteShelfCaseSpinesBack(urls: string[]): void {
    this.shelfCaseSpinesBack = urls;
    this.shelfCaseSpinesBackAt = Date.now();
  }

  /** 读完回到书架、换页、改设置时把最近阅读的几本重新抽出来；already 为 true 时已经抽着的不再重转一遍。 */
  restoreShelfCasePrePull(already: boolean = false): void {
    this.shelfCaseRestoreOnStop = false;
    // 关书后正转到抽出的样子，预先抽出的进度由它带着走。
    if (this.shelfCaseLanding) return;
    if (this.shelfCasePrePullShown && already &&
      this.shelfCasePrePullTurn >= BookshelfPage.SHELF_CASE_PULL_TURN) {
      return;
    }
    if (this.bookshelfBookcasePrePull <= 0 || !this.isBookcaseLayout() || this.shelfCasePulledUrl) {
      // 点开抽出的那本还在外面：等它放回去时再抽（见 putBackShelfCaseBook）。
      if (this.bookshelfBookcasePrePull <= 0) {
        this.shelfCasePrePullShown = true;
        this.shelfCasePrePullTurn = BookshelfPage.SHELF_CASE_PULL_TURN;
      }
      return;
    }
    if (!this.shelfCasePrePullShown) {
      this.shelfCasePrePullTurn = 0;
      this.shelfCasePrePullShown = true;
    }
    this.shelfCasePrePullOut = true;
    this.animateShelfCasePrePull(BookshelfPage.SHELF_CASE_PULL_TURN, 320, (): void => {});
  }

  private animateShelfCasePrePull(target: number, duration: number, onDone: () => void): void {
    const serial = ++this.shelfCasePrePullSerial;
    try {
      this.shelfCasePrePullAnimator?.cancel();
    } catch (_) {
      // 上一段已经结束。
    }
    const finish = (): void => {
      if (serial !== this.shelfCasePrePullSerial) return;
      this.shelfCasePrePullTurn = target;
      onDone();
    };
    try {
      const animator = this.getUIContext().createAnimator({
        duration: duration, easing: 'cubic-bezier(0.2, 0.85, 0.25, 1)', delay: 0, fill: 'forwards',
        direction: 'normal', iterations: 1, begin: this.shelfCasePrePullTurn, end: target
      });
      this.shelfCasePrePullAnimator = animator;
      animator.onFrame = (value: number): void => {
        if (serial !== this.shelfCasePrePullSerial) return;
        this.shelfCasePrePullTurn = value;
      };
      animator.onFinish = finish;
      animator.play();
    } catch (error) {
      finish();
    }
  }

  /** 点预先抽出的书：已经露着封面，直接打开（从这块封面放大）。 */
  openPrePulledShelfCaseBook(book: Book, touchX: number, touchY: number): void {
    if (this.consumeShelfSwipeClick()) return;
    if (Date.now() - this.shelfCaseMenuAt < 600 || this.shelfCaseDragPiece) return;
    if (this.isBookMultiSelect) {
      this.toggleSelectedBook(book.bookUrl);
      return;
    }
    if (this.shelfCaseOpening) return;
    this.settleShelfCaseLanding();
    if (this.shelfCasePulledUrl) this.putBackShelfCaseBook(false);
    this.openShelfBook(book, touchX, touchY);
  }

  /** 抽出来的书上的点按：预先抽出的直接打开，点开抽出的走原来的“再点一下打开”。 */
  shelfCaseTapPulled(book: Book, event: GestureEvent, pre: boolean): void {
    if (!pre) {
      this.shelfCaseTapBook(book, event, true);
      return;
    }
    const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    this.openPrePulledShelfCaseBook(book, finger ? finger.globalX : this.contextViewportWidth / 2,
      finger ? finger.globalY : this.contextViewportHeight / 2);
  }

  /** pullable：书脊（立着的、平放的）先抽出来或展开，再点才打开；唱片封套一点就开。 */
  shelfCaseTapBook(book: Book, event: GestureEvent, pullable: boolean = false, lying: boolean = false,
    width: number = 0, height: number = 0, itemX: number = 0): void {
    if (this.consumeShelfSwipeClick()) return;
    // 长按弹菜单、或拿起来又放回去以后，系统补的那一下点按不算。
    if (Date.now() - this.shelfCaseMenuAt < 600 || this.shelfCaseDragPiece) return;
    if (this.isBookMultiSelect) {
      this.toggleSelectedBook(book.bookUrl);
      return;
    }
    if (pullable && this.shelfCasePulledUrl !== book.bookUrl) {
      this.pullShelfCaseBook(book, lying, width, height, itemX);
      return;
    }
    const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    this.openPulledShelfCaseBook(book, finger ? finger.globalX : this.contextViewportWidth / 2,
      finger ? finger.globalY : this.contextViewportHeight / 2);
  }

  /** 抽出来的书的封面多宽；给了 book 时按它封面图的宽高比算（和 3D 书一样），不给按通常的比例。 */
  shelfCasePullCoverWidth(height: number, book?: Book): number {
    return Math.round(height * (book ? this.shelfCaseCoverAspect(book) : BookshelfPage.SHELF_CASE_PULL_COVER_RATIO));
  }

  /**
   * 这本书抽出来后封面的宽高比（宽/高），和 3D 书贴的那张一致：羊皮纸封面、套书框的封面是固定比例，其余按封面图自己的。
   * 只读一次图片头，按封面文件（或资源）记着；封面还没存到本地时按固定比例。
   */
  shelfCaseCoverAspect(book: Book): number {
    const usual = BookshelfPage.SHELF_CASE_PULL_COVER_RATIO;
    if (this.shelfCaseParchment() || this.activeThemeShelfFrame()) return usual;
    const resource = this.shelfCase3dResourceCover(book);
    const path = resource ? '' : this.shelfCase3dCoverPath(book);
    if (!resource && !path) return usual;
    const key = resource ? `resource:${resource.id}:${JSON.stringify(resource.params || [])}` : path;
    const kept = this.shelfCaseCoverAspects.get(key);
    if (kept !== undefined) return kept;
    let aspect = usual;
    let source: image.ImageSource | undefined = undefined;
    try {
      if (resource) {
        const manager = getContext(this).resourceManager;
        const params: Object[] = resource.params ? resource.params as Object[] : [];
        // 30000 是 $rawfile，其余按媒体资源读（同 shelfCaseResourceTexture）。
        const bytes: Uint8Array = resource.type === 30000 && typeof params[0] === 'string' ?
          manager.getRawFileContentSync(params[0] as string) : manager.getMediaContentSync(resource.id);
        source = image.createImageSource(bytes.slice().buffer as ArrayBuffer);
      } else {
        // 地址里的中文、空格是百分号转义的，文件接口要还原后的路径。
        source = image.createImageSource(decodeURIComponent(path));
      }
      const size = source.getImageInfoSync().size;
      if (size.width > 0 && size.height > 0) aspect = ShelfBook3dStage.clampAspect(size.width / size.height);
    } catch (error) {
      // 读不出来：按固定比例。
    }
    source?.release().catch((): void => {});
    if (this.shelfCaseCoverAspects.size > 256) this.shelfCaseCoverAspects.clear();
    this.shelfCaseCoverAspects.set(key, aspect);
    return aspect;
  }

  /** 抽出与转正合成一个量：0 在架上，1 抽出（展开）到头，2 转正。 */
  private shelfCaseStage(): number {
    return this.shelfCasePullProgress() + this.shelfCaseFace;
  }

  private applyShelfCaseStage(stage: number): void {
    this.shelfCaseFace = Math.max(0, Math.min(1, stage - 1));
    this.shelfCasePullTurn = Math.max(0, Math.min(1, stage)) * BookshelfPage.SHELF_CASE_PULL_TURN;
    if (this.shelfCaseLanding) {
      this.shelfCasePrePullTurn = (1 - this.shelfCaseFace) * BookshelfPage.SHELF_CASE_PULL_TURN;
    }
    if (this.shelfCase3dUrl) {
      this.shelfCase3d.pose(this.shelfCasePullProgress(), this.shelfCase3dShift, this.shelfCase3dLift, this.shelfCaseFace);
    }
  }

  /** 把转出来的角度逐帧推到 target；带透视的矩阵交给系统插值形状不可靠，所以每帧自己算。 */
  private animateShelfCasePull(target: number, duration: number, onDone: () => void): void {
    // 3D 的书起步放缓：一开始和架子上的书脊重合，慢慢转开，换成 3D 的那一下看不出来。
    this.animateShelfCaseStage(target / BookshelfPage.SHELF_CASE_PULL_TURN, duration,
      this.shelfCase3dUrl ? 'cubic-bezier(0.4, 0, 0.2, 1)' : 'cubic-bezier(0.2, 0.85, 0.25, 1)', onDone);
  }

  /**
   * 逐帧把 shelfCaseStage 推到 target（0–2）。被下一段动画顶掉时 onDone 不会来。
   * fast 为 true 时申请高刷：关书时手指不在屏幕上，不申请系统只给 60Hz。
   */
  private animateShelfCaseStage(target: number, duration: number, easing: string, onDone: () => void,
    fast: boolean = false): void {
    const serial = ++this.shelfCasePullSerial;
    try {
      this.shelfCasePullAnimator?.cancel();
    } catch (_) {
      // 上一段已经结束。
    }
    const finish = (): void => {
      if (serial !== this.shelfCasePullSerial) return;
      this.applyShelfCaseStage(target);
      onDone();
    };
    try {
      const animator = this.getUIContext().createAnimator({
        duration: duration, easing: easing, delay: 0, fill: 'forwards',
        direction: 'normal', iterations: 1, begin: this.shelfCaseStage(), end: target
      });
      this.shelfCasePullAnimator = animator;
      animator.onFrame = (value: number): void => {
        if (serial !== this.shelfCasePullSerial) return;
        this.applyShelfCaseStage(value);
      };
      animator.onFinish = finish;
      if (fast) applyReaderTurnFrameRate(animator);
      animator.play();
    } catch (error) {
      finish();
    }
  }

  /**
   * 3D 书能用的封面：沙箱里的本地图片文件。系统的 3D 贴图接口不认带包名的 file:// 地址，要换成绝对路径；
   * 资源、网络地址（还没缓存）贴不了，返回空串，这本书用平面画法。没有封面的书另画一张（见 shelfCaseInitialTexture）。
   */
  shelfCase3dCoverPath(book: Book): string {
    let source: ResourceStr = '';
    if (this.shouldUseThemeBookCoverFor(book)) {
      source = this.themeCoverShown(book);
    } else {
      const cover = this.galleryCoverShown(book);
      source = cover ? this.imageCover(cover) : '';
    }
    if (typeof source !== 'string' || !source) return '';
    const path = source.replace(/^file:\/\/[^/]*/, '');
    return path.startsWith('/') ? path : '';
  }

  /**
   * 没下载的书给 3D 书的封面：按架上书脊的样子（封面 coverView 全灰、六成不透明；羊皮纸见 SHELF_CASE_CLOUD_PAPER_*）
   * 叠在页面底色上离屏画一张。同一张封面沿用上一张，换了就用没用过的文件名（3D 引擎按地址缓存贴图）、删掉上一张。
   * 画不出来返回空串，照旧贴彩色封面。
   */
  async shelfCaseCloudTexture(source: string, parchment: boolean): Promise<string> {
    const key = `${source}|${parchment}|${this.pageColor()}`;
    if (key === this.shelfCaseCloudKey && this.shelfCaseCloudFile) return this.shelfCaseCloudFile;
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let file: fs.File | undefined = undefined;
    try {
      const info = await image.createImageSource(source).getImageInfo();
      const ui = this.getUIContext();
      // 按原图像素画，长边最多 400vp，够 3D 书用。
      const scale = Math.min(1, 400 / Math.max(1, ui.px2vp(Math.max(info.size.width, info.size.height))));
      const width = Math.max(1, Math.round(ui.px2vp(info.size.width) * scale));
      const height = Math.max(1, Math.round(ui.px2vp(info.size.height) * scale));
      const gray = parchment ? BookshelfPage.SHELF_CASE_CLOUD_PAPER_GRAY : 1;
      const alpha = parchment ? BookshelfPage.SHELF_CASE_CLOUD_PAPER_ALPHA : 0.6;
      pixelMap = await ui.getComponentSnapshot().createFromBuilder((): void => {
        this.shelfCaseCloudCoverArt(`file://${source}`, width, height, gray, alpha);
      }, 16, true);
      const previous = this.shelfCaseCloudFile;
      const path = `${getContext(this).cacheDir}/shelf_case_cloud_${Date.now()}_${++this.shelfCaseSpineShot}.png`;
      file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      packer = image.createImagePacker();
      await packer.packToFile(pixelMap, file.fd, { format: 'image/png', quality: 100 });
      this.shelfCaseCloudKey = key;
      this.shelfCaseCloudFile = path;
      if (previous) {
        fs.unlink(previous).catch((): void => {});
      }
      return path;
    } catch (error) {
      console.warn('画没下载的书的灰封面失败:', error);
      return '';
    } finally {
      try {
        if (file) fs.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      try {
        await packer?.release();
        await pixelMap?.release();
      } catch (_) {
        // 已经释放。
      }
    }
  }

  @Builder
  shelfCaseCloudCoverArt(uri: string, width: number, height: number, gray: number, alpha: number) {
    Stack() {
      Image(uri)
        .width(width)
        .height(height)
        .objectFit(ImageFit.Fill)
        .syncLoad(true)
        .grayscale(gray)
        .opacity(alpha)
    }
    .width(width)
    .height(height)
    .backgroundColor(this.pageColor())
  }

  /**
   * 不带明暗的书脊（封面、书名签）离屏画一张，给 3D 书脊垫底（见 ShelfBook3dStage 的两层书脊）：书脊转开以后明暗
   * 由 3D 灯光给，转到封面那条棱上和封面接得上。羊皮纸书脊另有画法，不分层。封面没解码好、画不出来返回空串，
   * 3D 书脊照旧只贴架上那条的截图。每次用没用过的文件名（3D 引擎按地址缓存贴图），删掉上一张。
   */
  async shelfCasePlainSpineTexture(book: Book, width: number, height: number, lying: boolean): Promise<string> {
    if (this.shelfCaseParchment()) return '';
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let file: fs.File | undefined = undefined;
    try {
      pixelMap = await this.getUIContext().getComponentSnapshot().createFromBuilder((): void => {
        this.shelfCasePlainSpineArt(book, width, height, lying);
      }, 16, true);
      const previous = this.shelfCaseSpinePlainFile;
      const path = `${getContext(this).cacheDir}/shelf_case_spine_plain_${Date.now()}_${++this.shelfCaseSpineShot}.png`;
      this.shelfCaseSpinePlainFile = path;
      if (previous) {
        fs.unlink(previous).catch((): void => {});
      }
      file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      packer = image.createImagePacker();
      await packer.packToFile(pixelMap, file.fd, { format: 'image/png', quality: 100 });
      return path;
    } catch (error) {
      console.warn('画不带明暗的书脊失败:', error);
      return '';
    } finally {
      try {
        if (file) fs.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      try {
        await packer?.release();
        await pixelMap?.release();
      } catch (_) {
        // 已经释放。
      }
    }
  }

  @Builder
  shelfCasePlainSpineArt(book: Book, width: number, height: number, lying: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfCaseSpineLook(book, '', width, height, lying, false, false)
    }
    .width(width)
    .height(height)
  }

  /**
   * 把架子上这本书的书脊（封面、明暗、书名签）截下来存成图片，给 3D 书的书脊当贴图；截不到返回空串。
   * 每次用一个没用过的文件名：3D 引擎按地址缓存贴图，同一个地址换了内容它仍然拿旧图（真机实测：轮换着用几个
   * 文件名时，书脊贴成了之前另一本书的，横放书脊的旧图还会被拉成竖条纹）。上一次的文件随手删掉。
   */
  async shelfCaseSpineTexture(book: Book): Promise<string> {
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let file: fs.File | undefined = undefined;
    try {
      pixelMap = await this.getUIContext().getComponentSnapshot().get(this.shelfCaseSpineSnapId(book));
      const previous = this.shelfCaseSpineFile;
      const path = `${getContext(this).cacheDir}/shelf_case_spine_${Date.now()}_${++this.shelfCaseSpineShot}.png`;
      this.shelfCaseSpineFile = path;
      if (previous) {
        fs.unlink(previous).catch((): void => {});
      }
      file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      packer = image.createImagePacker();
      await packer.packToFile(pixelMap, file.fd, { format: 'image/png', quality: 100 });
      return path;
    } catch (error) {
      console.warn('截书脊失败:', error);
      return '';
    } finally {
      try {
        if (file) fs.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      try {
        await packer?.release();
        await pixelMap?.release();
      } catch (_) {
        // 已经释放。
      }
    }
  }

  /**
   * 3D 书的封面贴图用原图的一份拷贝，每换一本书换一个没用过的文件名：3D 引擎按地址缓存贴图，回头再抽之前抽过的书时，
   * 同一个地址拿到的可能是已经释放的旧图，贴不上就退回平面画法了。连着抽同一本沿用上一份；拷不了返回空串，
   * 调用方直接拿原图去贴。封面地址是从 file:// 地址里截出来的，文件名里的中文、空格还是百分号转义的，
   * 3D 引擎认这种写法，文件接口不认（真机实测报找不到文件），拷之前先还原。
   */
  /** 书架上正显示的主题封面是应用资源（内置主题包）时返回它，否则为空。 */
  shelfCase3dResourceCover(book: Book): Resource | null {
    if (!this.shouldUseThemeBookCoverFor(book)) return null;
    const source = this.themeCoverShown(book);
    if (!source || typeof source === 'string') return null;
    const resource = source as Resource;
    return typeof resource.id === 'number' ? resource : null;
  }

  /**
   * 把应用资源里的封面图写成缓存文件给 3D 书贴：3D 引擎只认文件路径。同一张资源沿用上一份文件；
   * 换了图就用一个没用过的文件名（3D 引擎按地址缓存贴图），删掉上一份。读不出来返回空串。
   */
  async shelfCaseResourceTexture(resource: Resource): Promise<string> {
    const key = `resource:${resource.bundleName}:${resource.moduleName}:${resource.id}:${JSON.stringify(resource.params || [])}`;
    if (key === this.shelfCaseCoverSource && this.shelfCaseCoverFile) return this.shelfCaseCoverFile;
    let file: fs.File | undefined = undefined;
    try {
      const context = getContext(this);
      const params: Object[] = resource.params ? resource.params as Object[] : [];
      const rawName: string = params.length > 0 && typeof params[0] === 'string' ? params[0] as string : '';
      // 30000 是 $rawfile，其余按媒体资源读。
      const bytes: Uint8Array = resource.type === 30000 && rawName ?
        await context.resourceManager.getRawFileContent(rawName) :
        await context.resourceManager.getMediaContent(resource);
      if (!bytes || bytes.length === 0) return '';
      const path = `${context.cacheDir}/shelf_case_cover_${Date.now()}_${++this.shelfCaseSpineShot}` +
        BookshelfPage.imageSuffixOf(bytes);
      file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      await fs.write(file.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
      const previous = this.shelfCaseCoverFile;
      this.shelfCaseCoverSource = key;
      this.shelfCaseCoverFile = path;
      if (previous) {
        fs.unlink(previous).catch((): void => {});
      }
      return path;
    } catch (error) {
      console.warn('写出主题封面失败:', error);
      return '';
    } finally {
      if (file) fs.close(file).catch((): void => {});
    }
  }

  /** 按文件头认图片格式，给缓存文件起扩展名（3D 引擎按扩展名挑解码器）。 */
  static imageSuffixOf(bytes: Uint8Array): string {
    if (bytes.length >= 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) return '.png';
    if (bytes.length >= 3 && bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) return '.jpg';
    if (bytes.length >= 12 && bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) return '.webp';
    if (bytes.length >= 3 && bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46) return '.gif';
    return '.png';
  }

  async shelfCaseCoverTexture(source: string): Promise<string> {
    if (source === this.shelfCaseCoverSource && this.shelfCaseCoverFile) return this.shelfCaseCoverFile;
    try {
      const dot = source.lastIndexOf('.');
      const suffix = dot > source.lastIndexOf('/') && source.length - dot <= 6 ? source.substring(dot) : '';
      const path = `${getContext(this).cacheDir}/shelf_case_cover_${Date.now()}_${++this.shelfCaseSpineShot}${suffix}`;
      let file = source;
      try {
        file = decodeURIComponent(source);
      } catch (_) {
        // 不是转义过的地址，按原样用。
      }
      await fs.copyFile(file, path);
      const previous = this.shelfCaseCoverFile;
      this.shelfCaseCoverSource = source;
      this.shelfCaseCoverFile = path;
      if (previous) {
        fs.unlink(previous).catch((): void => {});
      }
      return path;
    } catch (error) {
      console.warn('拷贝封面失败:', error);
      return '';
    }
  }

  /**
   * 把这本书的羊皮纸封面离屏画一张存成图片：3D 书的封面贴它，开书、关书时阅读页从它放大、缩回到它上面，
   * 垫着接关书的平面封面也是它，几处看到的是同一张。样式、纸色、字体、丝带都没变时沿用上一张；
   * 换了就用一个没用过的文件名（3D 引擎按地址缓存贴图），删掉上一张。画不出来返回空串。
   */
  async shelfCaseParchmentTexture(book: Book): Promise<string> {
    const height = BookshelfPage.SHELF_CASE_PARCHMENT_SHOT_HEIGHT;
    const width = Math.round(height * BookshelfPage.SHELF_CASE_PULL_COVER_RATIO);
    const key = [this.shelfCaseTitleStyle(), this.shelfCasePaper(book), this.shelfCaseFontFamily(),
      this.shelfCaseRibbon(book) ? 'r' : '', this.shelfCaseSpineTitle(book), this.shelfCaseAuthor(book)].join('|');
    if (this.shelfCaseParchmentBook === book.bookUrl && this.shelfCaseParchmentKey === key && this.shelfCaseParchmentFile) {
      return this.shelfCaseParchmentFile;
    }
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let file: fs.File | undefined = undefined;
    try {
      pixelMap = await this.getUIContext().getComponentSnapshot().createFromBuilder((): void => {
        this.shelfCaseParchmentCoverArt(book, width, height);
      }, 60, true);
      const path = `${getContext(this).cacheDir}/shelf_case_parchment_${Date.now()}_${++this.shelfCaseSpineShot}.png`;
      file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      packer = image.createImagePacker();
      await packer.packToFile(pixelMap, file.fd, { format: 'image/png', quality: 100 });
      const previous = this.shelfCaseParchmentFile;
      this.shelfCaseParchmentFile = path;
      this.shelfCaseParchmentBook = book.bookUrl;
      this.shelfCaseParchmentKey = key;
      if (previous && previous !== path) {
        fs.unlink(previous).catch((): void => {});
      }
      return path;
    } catch (error) {
      console.warn('画羊皮纸封面失败:', error);
      return '';
    } finally {
      try {
        if (file) fs.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      try {
        await packer?.release();
        await pixelMap?.release();
      } catch (_) {
        // 已经释放。
      }
    }
  }

  /** 这本书在书柜里画的是首字色块：没有封面图，也没用主题封面（条件同 coverView）。羊皮纸书柜的书画的是纸面封面。 */
  shelfCaseInitialCover(book: Book): boolean {
    return !this.shelfCaseParchment() && !this.shouldUseThemeBookCoverFor(book) && this.getShelfCoverList(book).length === 0;
  }

  /** 首字封面的样子：字、底色、深色模式压暗多少。 */
  private shelfCaseInitialKeyOf(book: Book, unit: number): string {
    return [this.getBookColor(book.name), book.name ? book.name.substring(0, 1) : '书', this.shelfCoverDimOpacity(), unit].join('|');
  }

  /** 这本书现画好的首字封面（file:// 地址）；没画过、样子变了或现在有封面了为空，用到的地方照旧自己画首字色块。 */
  shelfCaseInitialUri(book: Book): string {
    return this.shelfCaseInitialFile && this.shelfCaseInitialBook === book.bookUrl && this.shelfCaseInitialCover(book) &&
      this.shelfCaseInitialKey === this.shelfCaseInitialKeyOf(book, this.shelfCaseInitialUnit) ?
      `file://${this.shelfCaseInitialFile}` : '';
  }

  /**
   * 没有封面的书没有图片可贴：把书架上那张首字色块离屏画一张存成图片，当它的封面文件用。3D 书贴它的拷贝，
   * 开书、关书时阅读页从它放大、缩回到它上面，垫着接关书的平面封面也是它，字的大小位置处处一样。
   * unit 是书在架上的高度（平放的书是书长），字按它放大到和架上一样的比例；深色模式的压暗画在图里。
   * 同一本书样子没变时沿用上一张，换了就用没用过的文件名、删掉上一张。画不出来返回空串，退回平面画法。
   */
  async shelfCaseInitialTexture(book: Book, unit: number): Promise<string> {
    const key = this.shelfCaseInitialKeyOf(book, unit);
    if (this.shelfCaseInitialBook === book.bookUrl && this.shelfCaseInitialKey === key && this.shelfCaseInitialFile) {
      return this.shelfCaseInitialFile;
    }
    const height = BookshelfPage.SHELF_CASE_PARCHMENT_SHOT_HEIGHT;
    const width = Math.round(height * BookshelfPage.SHELF_CASE_PULL_COVER_RATIO);
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let file: fs.File | undefined = undefined;
    try {
      pixelMap = await this.getUIContext().getComponentSnapshot().createFromBuilder((): void => {
        this.shelfCaseInitialArt(book, width, height, 28 * height / unit);
      }, 16, true);
      const path = `${getContext(this).cacheDir}/shelf_case_initial_${Date.now()}_${++this.shelfCaseSpineShot}.png`;
      file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      packer = image.createImagePacker();
      await packer.packToFile(pixelMap, file.fd, { format: 'image/png', quality: 100 });
      const previous = this.shelfCaseInitialFile;
      this.shelfCaseInitialFile = path;
      this.shelfCaseInitialBook = book.bookUrl;
      this.shelfCaseInitialUnit = unit;
      this.shelfCaseInitialKey = key;
      if (previous) {
        fs.unlink(previous).catch((): void => {});
      }
      return path;
    } catch (error) {
      console.warn('画首字封面失败:', error);
      return '';
    } finally {
      try {
        if (file) fs.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      try {
        await packer?.release();
        await pixelMap?.release();
      } catch (_) {
        // 已经释放。
      }
    }
  }

  /** 和 coverView 里没有封面时的首字色块一样，只是按比例放大。 */
  @Builder
  shelfCaseInitialArt(book: Book, width: number, height: number, fontSize: number) {
    Stack() {
      Column() {
        Text(book.name ? book.name.substring(0, 1) : '书')
          .fontSize(fontSize)
          .fontColor('#FFFFFF')
      }
      .width(width)
      .height(height)
      .backgroundColor(this.getBookColor(book.name))
      .justifyContent(FlexAlign.Center)
      if (this.shelfCoverDimOpacity() > 0) {
        this.shelfCoverDimLayer()
      }
    }
    .width(width)
    .height(height)
  }

  /**
   * 开着主题书框时 3D 书的封面贴图：封面文件按封面比例铺满、上面套书框，离屏画成一张（和平面画法、架上看到的一样）。
   * 最近几张按封面文件和书框记着（见 shelfCaseFramedFiles）。两张图都同步解码，离屏只等一帧；存成 JPEG（不透明，
   * 比 PNG 快得多）。真机量过：等 120ms + PNG 时每次抽书多出约 250ms。画不出来返回空串，照旧贴不带框的封面。
   */
  async shelfCaseFramedTexture(coverPath: string, frame: ResourceStr): Promise<string> {
    const frameKey = typeof frame === 'string' ? frame : `${(frame as Resource).bundleName}/${(frame as Resource).id}`;
    const key = `${coverPath}|${frameKey}`;
    const kept = this.shelfCaseFramedFiles.get(key);
    if (kept) {
      this.shelfCaseFramedFiles.delete(key);
      if (kept === this.shelfCase3dCoverInUse) {
        this.shelfCaseFramedFiles.set(key, kept);
        return kept;
      }
      // 3D 引擎按地址缓存贴图，贴过又释放掉的地址再拿来贴可能拿到已释放的旧图：拷一份换个没用过的名字（拷贝只要几毫秒，
      // 重画一张要七八十毫秒）。
      const fresh = `${getContext(this).cacheDir}/shelf_case_framed_${Date.now()}_${++this.shelfCaseSpineShot}.jpg`;
      try {
        await fs.copyFile(kept, fresh);
        fs.unlink(kept).catch((): void => {});
        this.shelfCaseFramedFiles.set(key, fresh);
        return fresh;
      } catch (error) {
        // 文件没了：下面重画。
      }
    }
    const height = BookshelfPage.SHELF_CASE_PARCHMENT_SHOT_HEIGHT;
    const width = Math.round(height * BookshelfPage.SHELF_CASE_PULL_COVER_RATIO);
    const uri = coverPath.startsWith('file://') ? coverPath : `file://${coverPath}`;
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let file: fs.File | undefined = undefined;
    try {
      pixelMap = await this.getUIContext().getComponentSnapshot().createFromBuilder((): void => {
        this.shelfCaseFramedArt(uri, frame, width, height);
      }, 16, true);
      const path = `${getContext(this).cacheDir}/shelf_case_framed_${Date.now()}_${++this.shelfCaseSpineShot}.jpg`;
      file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      packer = image.createImagePacker();
      await packer.packToFile(pixelMap, file.fd, { format: 'image/jpeg', quality: 92 });
      this.shelfCaseFramedFiles.set(key, path);
      while (this.shelfCaseFramedFiles.size > BookshelfPage.SHELF_CASE_FRAMED_KEEP) {
        const oldest = this.shelfCaseFramedFiles.keys().next().value as string;
        const stale = this.shelfCaseFramedFiles.get(oldest);
        this.shelfCaseFramedFiles.delete(oldest);
        if (stale) fs.unlink(stale).catch((): void => {});
      }
      return path;
    } catch (error) {
      console.warn('画带书框的封面失败:', error);
      return '';
    } finally {
      try {
        if (file) fs.closeSync(file);
      } catch (_) {
        // 已经关了。
      }
      try {
        await packer?.release();
        await pixelMap?.release();
      } catch (_) {
        // 已经释放。
      }
    }
  }

  @Builder
  shelfCaseFramedArt(uri: string, frame: ResourceStr, width: number, height: number) {
    Stack() {
      Image(uri)
        .width(width)
        .height(height)
        .objectFit(ImageFit.Cover)
        .syncLoad(true)
      Image(frame)
        .width(width)
        .height(height)
        .objectFit(ImageFit.Fill)
        .syncLoad(true)
    }
    .width(width)
    .height(height)
    .backgroundColor(this.inputColor())
  }

  /** 3D 画面的大小（vp）：以书脊中心为中心，留够封面转出来（平放的书是抬起来）的位置。 */
  shelfCase3dBoxWidth(width: number, height: number, lying: boolean): number {
    return Math.round(lying ? width * 1.3 : height * 2);
  }

  shelfCase3dBoxHeight(width: number, height: number, lying: boolean): number {
    // 平放的书开书前要立起来（书底落在原来书脊的中线上），画面往上、往下各留一个多书长。
    return Math.round(lying ? width * ShelfBook3dStage.LIE_VIEW : height * ShelfBook3dStage.STAND_VIEW);
  }

  /**
   * 抽出（展开）一本书：先让 3D 场景贴好这本书的封面、定好比例，再开始转；贴不上就用平面画法。
   * 准备只要几十毫秒，这期间架子上的书脊不动。width、height 是书脊在架子上的宽高（平放的书是书长和书厚）。
   */
  pullShelfCaseBook(book: Book, lying: boolean = false, width: number = 0, height: number = 0, itemX: number = 0): void {
    this.settleShelfCaseLanding();
    const serial = ++this.shelfCasePullSerial;
    // 预先抽出的几本先推回去，只抽出点的这一本。
    this.pushBackShelfCasePrePull();
    // 已经抽着另一本：先让它直接回位。3D 场景只有一个，马上要换成这本书的封面，不能还留在那本书上。
    if (this.shelfCasePulledUrl) {
      this.shelfCasePulledUrl = '';
      this.shelfCase3dUrl = '';
      this.shelfCasePullTurn = 0;
    }
    this.clearShelfCaseReturn();
    this.clearShelfCasePush();
    this.shelfCasePushReach = [];
    this.shelfCaseFace = 0;
    this.shelfCaseOpening = false;
    this.shelfCaseHintHidden = false;
    const start = (use3d: boolean): void => {
      if (serial !== this.shelfCasePullSerial) return;
      if (!use3d && !lying && width > 0 && height > 0) {
        // 平面画法：和 3D 书占一样宽，同样挤开两侧。
        const span = this.shelfCaseOpenSpan(book, height);
        this.shelfCasePullPlanShift = this.planShelfCasePush(book, itemX + span[0], itemX + span[1]);
      }
      this.placeShelfBookBubble(book, lying);
      // 换一本：原来那本直接回位，不等它慢慢转回去。
      this.shelfCasePulledBook = book;
      this.shelfCasePulledPage = this.shelfPageKey();
      this.shelfCasePullTurn = 0;
      this.shelfCaseFace = 0;
      this.shelfCase3dUrl = use3d ? book.bookUrl : '';
      this.shelfCasePulledUrl = book.bookUrl;
      this.shelfCaseSwipeX = 0;
      this.shelfCaseSeat = use3d ? this.shelfCaseSeatOf(book) : [];
      this.shelfCasePushOut = true;
      this.swayShelfCasePushed();
      this.animateShelfCasePull(BookshelfPage.SHELF_CASE_PULL_TURN, use3d ? 440 : 320, (): void => {});
    };
    if (width <= 0 || height <= 0) {
      start(false);
      return;
    }
    // 按住书脊时多半已经备好了（见 onShelfCaseSpineTouch），这里接着用；没备的现在备。
    const prep = this.prepareShelfCase3d(book, lying, width, height);
    prep.done.then((ready: boolean): void => {
      if (serial !== this.shelfCasePullSerial) return;
      // 准备完之后场景又被别的书占了（另一只手指按着别的书）：这次用平面画法。
      const spot = ready && this.shelfCasePrep === prep ? this.measureTileGroupRect(this.shelfCoverElementId(book,
        this.shelfCoverScope(this.shelfPageKey(), false))) : undefined;
      if (!spot) {
        start(false);
        return;
      }
      const unit = lying ? width : height;
      const boxHeight = this.shelfCase3dBoxH;
      this.shelfCase3dShiftVp = 0;
      if (lying) {
        this.shelfCase3dShift = 0;
        this.shelfCase3dLift = ShelfBook3dStage.LIE_LIFT / unit;
      } else {
        // 书转出封面后在屏幕上占的那一段：两侧的东西让出来；右边让到这一层右端还不够时整本往左挪。
        const span = this.shelfCase3d.pulledSpan();
        this.shelfCasePushReach = [width / 2 + span[0] * unit - 3, width / 2 + span[1] * unit + 3];
        const shiftVp = this.planShelfCasePush(book, itemX + this.shelfCasePushReach[0], itemX + this.shelfCasePushReach[1]);
        // 3D 里的挪动是拉近之前的，屏幕上看到的要除掉拉近放大的那一圈。
        this.shelfCase3dShift = shiftVp / (unit * ShelfBook3dStage.forwardScale(boxHeight / unit));
        this.shelfCase3dShiftVp = shiftVp;
        // 书被拉近后整体放大了一圈，底边会往下多出一截：抬起同样的高度，书底仍然落在搁板上。
        this.shelfCase3dLift = ShelfBook3dStage.standingLift(unit, boxHeight / unit);
      }
      // 按下以后书架挪过（准备期间位置变了）：按现在的位置摆，当作刚摆好。
      const boxX = spot.x + spot.width / 2 - this.shelfCase3dBoxW / 2;
      const boxY = spot.y + spot.height / 2 - boxHeight / 2;
      const moved = Math.abs(boxX - this.shelfCase3dBoxX) > 0.5 || Math.abs(boxY - this.shelfCase3dBoxY) > 0.5;
      this.shelfCase3dBoxX = boxX;
      this.shelfCase3dBoxY = boxY;
      this.shelfCase3dClipTop = 0;
      this.wakeShelfCase3d();
      this.shelfCase3dBook = book.bookUrl;
      this.shelfCase3dLying = lying;
      this.shelfCase3dWidth = width;
      this.shelfCase3dHeight = height;
      // 等新封面、新位置画出一帧再显出来，不然会闪一下上一本书；相机刚打开要多等一会儿才出第一帧。
      // 已经过去的时间算在里面（按住书脊时就备好、相机也早开了的，松手时一般已经画过了）。
      const now = Date.now();
      const drawn = (moved ? now : prep.readyAt) + 34;
      setTimeout((): void => start(true), Math.max(0, Math.max(drawn, this.shelfCase3dWokeAt + 84) - now));
    });
  }

  /** 同一本书在这段时间内按下时备好的场景，松手抽出时直接用（比关相机的 1200ms 短，相机还开着）。 */
  private static readonly SHELF_CASE_PREP_FRESH: number = 1000;

  private shelfCasePrepKey(book: Book, lying: boolean, width: number, height: number): string {
    return `${this.shelfPageKey()}|${book.bookUrl}|${lying ? 1 : 0}|${width}|${height}`;
  }

  /**
   * 让 3D 场景给这本书备好：贴封面（含书框）、贴书脊截图、建模、对着书脊摆好位置、开相机。同一本书刚备过的直接沿用。
   * 场景只有一个，前一次还没备完时排在它后面，免得两本书的贴图、网格交错。done 为 false 时用平面画法。
   */
  prepareShelfCase3d(book: Book, lying: boolean, width: number, height: number): ShelfCasePrep {
    const key = this.shelfCasePrepKey(book, lying, width, height);
    const held = this.shelfCasePrep;
    if (held && held.key === key && Date.now() - held.at < BookshelfPage.SHELF_CASE_PREP_FRESH) return held;
    const prep = new ShelfCasePrep();
    prep.key = key;
    prep.at = Date.now();
    this.shelfCasePrep = prep;
    prep.done = this.shelfCasePrepChain.then((): Promise<boolean> => this.stageShelfCase3d(book, lying, width, height, prep))
      .catch((error: Error): boolean => {
        console.warn('准备 3D 书失败:', error);
        return false;
      });
    this.shelfCasePrepChain = prep.done;
    return prep;
  }

  private async stageShelfCase3d(book: Book, lying: boolean, width: number, height: number, prep: ShelfCasePrep): Promise<boolean> {
    // 排队期间又换了一本：这次不用备了。
    if (this.shelfCasePrep !== prep) return false;
    // 羊皮纸：3D 书的封面贴图是现画的羊皮纸封面截图（开书、关书时阅读页放大缩回的也是这张），不用原封面文件。
    const parchment = this.shelfCaseParchment();
    // 内置主题的封面是应用资源，没有文件路径：先拷成缓存文件再贴（见 shelfCaseResourceTexture）。
    const resourceCover = !parchment ? this.shelfCase3dResourceCover(book) : null;
    // 没有封面的书：现画一张首字封面当封面文件。
    const initial = !resourceCover && this.shelfCaseInitialCover(book);
    const path = parchment ? 'parchment' : (resourceCover ? 'resource' : (initial ? 'initial' : this.shelfCase3dCoverPath(book)));
    // 书脊现在在页面里的位置：3D 画面要对着它摆。量不到（已滚出去等）就用平面画法。
    const spot = path ? this.measureTileGroupRect(this.shelfCoverElementId(book,
      this.shelfCoverScope(this.shelfPageKey(), false))) : undefined;
    if (!path || !spot) {
      if (parchment) this.shelfCaseParchmentTexture(book).catch((): void => {});
      return false;
    }
    // 书高为 1：立着的书按书脊高，平放的书按书长。
    const unit = lying ? width : height;
    const thick = (lying ? height : width) / unit;
    const boxWidth = this.shelfCase3dBoxWidth(width, height, lying);
    const boxHeight = this.shelfCase3dBoxHeight(width, height, lying);
    // 场景马上换成这本书的贴图，原来记的那本不能再接关书了。
    this.shelfCase3dBook = '';
    this.shelfCaseAwayUrl = '';
    // 相机现在就开：刚打开要等一会儿才出第一帧，和下面贴图、建模同时等。没抽出来的话过一会儿照样关掉。
    this.wakeShelfCase3d();
    try {
      // 开着主题书框：架上、平面画法的封面都套着框，3D 书的封面也要有，贴封面加书框画成的那张（按原封面记着，
      // 抽过的书再抽不用重画，也不用先拷原封面）。
      const frame = parchment ? '' : this.activeThemeShelfFrame();
      const coverStep: Promise<string> = parchment ? this.shelfCaseParchmentTexture(book) :
        (resourceCover ? this.shelfCaseResourceTexture(resourceCover) :
          (initial ? this.shelfCaseInitialTexture(book, unit) : Promise.resolve(path)).then((cover: string): Promise<string> =>
            !cover || frame ? Promise.resolve(cover) : this.shelfCaseCoverTexture(cover)));
      // 封面（含套框）和书脊截图互不依赖，同时做。
      const framedStep: Promise<string> = coverStep.then((cover: string): Promise<string> => !cover || !frame ?
        Promise.resolve(cover) : this.shelfCaseFramedTexture(cover, frame).then((framed: string): Promise<string> =>
          framed ? Promise.resolve(framed) : (resourceCover ? Promise.resolve(cover) : this.shelfCaseCoverTexture(cover))));
      // 没下载的书：封面和架上那条书脊一样灰（书脊截图本来就是灰的）。
      const coverReady: Promise<string> = !CloudAutoSync.isPlaceholder(book) ? framedStep :
        framedStep.then((cover: string): Promise<string> => !cover ? Promise.resolve(cover) :
          this.shelfCaseCloudTexture(cover, parchment).then((muted: string): string => muted || cover));
      const textures = await Promise.all([coverReady, this.shelfCaseSpineTexture(book),
        this.shelfCasePlainSpineTexture(book, width, height, lying)]);
      const coverCopy = textures[0];
      if ((parchment || resourceCover || initial) && !coverCopy) return false;
      if (this.shelfCasePrep !== prep || this.shelfCase3dUrl) return false;
      this.shelfCase3dCoverInUse = coverCopy || path;
      const ready = await this.shelfCase3d.prepare(coverCopy || path, textures[1], thick, lying, boxHeight / unit, textures[2]);
      if (!ready) return false;
    } finally {
      // 只是按了一下、没有抽出来（滑走了、长按了、贴不上）：过一会儿照样关相机。
      if (!this.shelfCase3dUrl) this.sleepShelfCase3dLater();
    }
    this.shelfCase3dBoxW = boxWidth;
    this.shelfCase3dBoxH = boxHeight;
    this.shelfCase3dBoxX = spot.x + spot.width / 2 - boxWidth / 2;
    this.shelfCase3dBoxY = spot.y + spot.height / 2 - boxHeight / 2;
    this.shelfCase3dClipTop = 0;
    this.shelfCase3dReady = true;
    prep.readyAt = Date.now();
    return true;
  }

  /** 手指按在书脊上（不是抽出来那本）：停住一小会儿没挪就先备 3D 场景，松手时书马上就能转出来。 */
  onShelfCaseSpineTouch(event: TouchEvent, book: Book, lying: boolean, width: number, height: number): void {
    if (event.type === TouchType.Down) {
      this.cancelShelfCasePress();
      if (this.shelfCasePulledUrl === book.bookUrl || this.isBookMultiSelect || this.shelfCaseDragPiece) return;
      // 这一下点下去是抽书、不是开书：书架页不用先截整页图（见 onShelfBodyTouch）。
      this.shelfCaseSpinePressAt = Date.now();
      const touch = event.touches.length > 0 ? event.touches[0] : undefined;
      this.shelfCasePressX = touch ? touch.windowX : 0;
      this.shelfCasePressY = touch ? touch.windowY : 0;
      if (width <= 0 || height <= 0 || this.shelfCase3dUrl || this.shelfCaseOpening || this.shelfCaseReturnUrl) return;
      this.shelfCasePressTimer = setTimeout((): void => {
        this.shelfCasePressTimer = -1;
        if (this.shelfCase3dUrl || this.shelfCaseOpening || this.shelfCaseReturnUrl || this.shelfCaseDragPiece) return;
        this.prepareShelfCase3d(book, lying, width, height);
      }, BookshelfPage.SHELF_CASE_PRESS_SETTLE);
      return;
    }
    if (event.type === TouchType.Move) {
      const touch = event.touches.length > 0 ? event.touches[0] : undefined;
      if (touch && Math.hypot(touch.windowX - this.shelfCasePressX, touch.windowY - this.shelfCasePressY) > 6) {
        this.cancelShelfCasePress();
      }
      return;
    }
    this.cancelShelfCasePress();
  }

  /** 按下后手指停住这么久（ms）才开始备：滑动的手指一般这时已经挪开了，不白做。 */
  private static readonly SHELF_CASE_PRESS_SETTLE: number = 30;

  private cancelShelfCasePress(): void {
    if (this.shelfCasePressTimer >= 0) clearTimeout(this.shelfCasePressTimer);
    this.shelfCasePressTimer = -1;
  }

  /** 相机过一会儿关掉；到时候有书正用着 3D（shelfCase3dUrl 不为空）就不关，等它放回去时再排。 */
  private sleepShelfCase3dLater(): void {
    if (this.shelfCase3dIdleTimer >= 0) clearTimeout(this.shelfCase3dIdleTimer);
    this.shelfCase3dIdleTimer = setTimeout((): void => {
      this.shelfCase3dIdleTimer = -1;
      if (this.shelfCase3dUrl) return;
      this.shelfCase3dLive = false;
      this.shelfCase3d.setActive(false);
    }, 1200);
  }

  /**
   * 打开 3D 场景的相机（马上要用它）。同时重新排一次关相机：抽书要等新封面画出一帧才显出来，这几十毫秒里被滑动、
   * 点别的书打断时 shelfCase3dUrl 一直没变过，不会再排关相机，相机就一直开着——场景每帧都渲染，静止的书架也跟着
   * 每秒重画几十帧，滑动时还和书架抢 GPU。到点时书正用着 3D 就不关（见 sleepShelfCase3dLater）。
   */
  wakeShelfCase3d(): void {
    this.shelfCase3d.setActive(true);
    if (!this.shelfCase3dLive) {
      this.shelfCase3dLive = true;
      this.shelfCase3dWokeAt = Date.now();
    }
    this.sleepShelfCase3dLater();
  }

  /** 3D 书不再显示后过一会儿关掉相机；留一小段是因为开书、换一本书时马上又要用。 */
  onShelfCase3dUrlChanged(): void {
    if (this.shelfCase3dUrl) {
      this.wakeShelfCase3d();
      return;
    }
    this.sleepShelfCase3dLater();
  }

  /**
   * 书架滚动时，抽出来的书跟着它那一层走。3D 画面、关书垫的平面封面、提示气泡都在页面最上层，不在列表里，要自己挪。
   * 列表排版前（onWillScroll）先按将要滚的距离挪，和架子在同一帧动；排版后（onDidScroll，did 为 true）按实际滚的
   * 距离补上差的那点。备好场景、还没抽出来的那一小会儿（相机开着）也要跟，不然书会在原处冒出来。
   */
  scrollShelfCasePulled(offset: number, did: boolean, pageKey: string): void {
    if ((!this.shelfCasePulledUrl && !this.shelfCase3dLive) || pageKey !== this.shelfPageKey()) {
      this.shelfCaseScrollAhead = 0;
      return;
    }
    const move = did ? offset - this.shelfCaseScrollAhead : offset;
    this.shelfCaseScrollAhead = did ? 0 : this.shelfCaseScrollAhead + offset;
    this.moveShelfCasePulled(0, -move, pageKey);
  }

  /** 下拉刷新：外层的 Refresh 把整个列表往下推、松手弹回，列表自己没有滚动。和滚动一样把书放回去。 */
  pullShelfCaseWithRefresh(offset: number, pageKey: string): void {
    const move = offset - this.shelfCaseRefreshY;
    this.shelfCaseRefreshY = offset;
    if (!this.shelfCasePulledUrl && !this.shelfCase3dLive) return;
    this.moveShelfCasePulled(0, move, pageKey);
    if (Math.abs(move) > 1) this.putBackShelfCaseBook();
  }

  /** 左右滑分类：x 是这一页离原位多远。跟着横挪并放回去；真换了页由 onShelfCasePageChanged 直接收掉。 */
  swipeShelfCasePulled(pageKey: string, x: number): void {
    if (!this.shelfCasePulledUrl || pageKey !== this.shelfCasePulledPage) {
      this.shelfCaseSwipeX = 0;
      return;
    }
    const move = x - this.shelfCaseSwipeX;
    this.shelfCaseSwipeX = x;
    this.moveShelfCasePulled(move, 0, pageKey);
    if (Math.abs(move) > 1) this.putBackShelfCaseBook();
  }

  private moveShelfCasePulled(dx: number, dy: number, pageKey: string): void {
    if (Math.abs(dx) < 0.01 && Math.abs(dy) < 0.01) return;
    this.shelfCase3dBoxX += dx;
    this.shelfCase3dBoxY += dy;
    if (this.shelfCaseFaceUrl) {
      this.shelfCaseFaceX += dx;
      this.shelfCaseFaceY += dy;
    }
    const header = this.shelfCaseTabsDockShown() ? this.shelfHeaderBackdropHeight() :
      this.shelfSoloMenuMode() ? this.statusBarHeight : this.bookshelfTopOverlayHeight(pageKey) -
        (this.isTileGroupPageKey(pageKey) ? 0 : this.shelfHeaderCollapseValue());
    if (this.shelfBookBubbleUrl) {
      this.shelfBookBubble.x += dx;
      this.shelfBookBubble.y += dy;
      // 气泡滑到标题栏那里就淡掉：它能点，压在标题栏的按钮上会挡住它们。
      this.shelfBookBubbleClear = Math.max(0, Math.min(1,
        (this.shelfBookBubble.y - (this.shelfBookBubble.below ? 0 : 36) - header) / 12 + 1));
    }
    this.shelfCase3dClipTop = Math.max(0, Math.min(this.shelfCase3dBoxH, header - this.shelfCase3dBoxY));
  }

  /** 抽出的书那一格左上角离 3D 画面左上角多远；它不在架上、那一层没画出来时为空。 */
  private shelfCaseSeatOf(book: Book): number[] {
    const pageKey = this.shelfPageKey();
    const item = this.shelfCaseRowDataSource(pageKey).findPiece(`b:${book.bookUrl}`);
    const row = item ? this.measureTileGroupRect(this.shelfCaseRowId(item.row, pageKey)) : undefined;
    if (!item || !row) return [];
    return [this.shelfCase3dBoxX - row.x - item.x, this.shelfCase3dBoxY - row.y];
  }

  /**
   * 书架重排（检查更新后换了次序、窗口变宽等）以后看一眼：抽出的书已经不在原来那一格了就直接放回去，不让 3D 画面
   * 留在原处。重排可能发生在构建途中，所以等这一轮过了再看。正在放回、正在开书或关书的由各自的流程收尾。
   */
  private checkShelfCaseSeat(): void {
    if (this.shelfCaseSeatTimer >= 0 || !this.shelfCasePulledUrl) return;
    this.shelfCaseSeatTimer = setTimeout((): void => {
      this.shelfCaseSeatTimer = -1;
      const book = this.shelfCasePulledBook;
      if (!book || !this.shelfCasePulledUrl || !this.shelfCase3dUrl || this.shelfCaseSeat.length !== 2 ||
        this.shelfCaseOpening || this.shelfCaseReturnUrl || this.shelfCaseStowTimer >= 0 ||
        this.shelfCasePutBackSerial === this.shelfCasePullSerial || this.shelfCasePulledPage !== this.shelfPageKey()) {
        return;
      }
      const seat = this.shelfCaseSeatOf(book);
      if (seat.length === 2 && Math.abs(seat[0] - this.shelfCaseSeat[0]) < 4 &&
        Math.abs(seat[1] - this.shelfCaseSeat[1]) < 4) {
        return;
      }
      this.dropShelfCaseBook();
    }, 32);
  }

  /** 书架上面的东西要变高变矮（展开分类栏、搜索框）或重排了：点开抽出的书直接放回去。 */
  private dropShelfCaseBook(): void {
    if (!this.shelfCasePulledUrl) return;
    this.putBackShelfCaseBook(false);
    this.restoreShelfCasePrePull(true);
  }

  /** 放回去：转回书脊朝外再换回普通书脊。animated 为 false 时直接换回（开书、切布局、离开页面）。 */
  putBackShelfCaseBook(animated: boolean = true): void {
    if (this.shelfCaseStowTimer >= 0) {
      clearTimeout(this.shelfCaseStowTimer);
      this.shelfCaseStowTimer = -1;
    }
    if (this.shelfCaseLanding) {
      // 关书后正要停在抽出的样子：它本来就要留在外面，点空白处不用放回去；换页等直接摆好。
      if (!animated) this.settleShelfCaseLanding();
      return;
    }
    if (!this.shelfCasePulledUrl) return;
    const done = (): void => {
      this.noteShelfCaseSpinesBack([this.shelfCasePulledUrl]);
      this.shelfCasePulledUrl = '';
      this.shelfCase3dUrl = '';
      this.shelfCasePulledBook = null;
      this.shelfCasePullTurn = 0;
      this.shelfCaseFace = 0;
      this.shelfCaseFaceUrl = '';
      this.shelfCaseOpening = false;
      this.shelfCaseHintHidden = false;
      this.clearShelfCasePush();
    };
    if (!animated) {
      this.shelfCasePullSerial++;
      done();
      return;
    }
    if (this.shelfCasePutBackSerial === this.shelfCasePullSerial) return;
    this.shelfCasePushOut = false;
    // 转正时盖着的平面封面随转正进度淡掉（见 shelfCaseFaceAlpha），放回后再撤。
    // 从转正的样子放回去要多转一段，时间按路程加长。
    const far = this.shelfCaseFace > 0.5;
    this.animateShelfCasePull(0, this.shelfCase3dUrl ? (far ? 520 : 360) : 220, (): void => {
      done();
      // 点开抽出的那本放回去了：预先抽出的几本再出来。书架还在滚就等它停：滚动途中换画法、解码封面会掉帧。
      if (this.shelfScrolledAt > 0 && Date.now() - this.shelfScrolledAt < 150) this.shelfCaseRestoreOnStop = true;
      else this.restoreShelfCasePrePull();
    });
    this.shelfCasePutBackSerial = this.shelfCasePullSerial;
  }

  /**
   * 打开抽出来的书（或一点就开的唱片）。3D 的书先转正（平放的书立起来），阅读页再从这块正面的封面放大：
   * 从侧着的书直接换成一张正面的封面会跳一下，平放的书尤其明显。书等阅读页盖上来之后再放回去，场景留着接关书。
   */
  openPulledShelfCaseBook(book: Book, touchX: number, touchY: number): void {
    if (this.shelfCaseOpening) return;
    this.settleShelfCaseLanding();
    if (this.shelfCasePulledUrl && this.shelfCasePulledUrl !== book.bookUrl) this.putBackShelfCaseBook(false);
    const turnToFace = this.shelfCasePulledUrl === book.bookUrl && this.shelfCase3dUrl === book.bookUrl &&
      this.bookOpenAnimationEnabled() && !this.shelfBookRoutePending && !CloudAutoSync.isPlaceholder(book) &&
      !BookTypeSupport.isAudio(book);
    if (!turnToFace) {
      this.openShelfBook(book, touchX, touchY);
      if (this.shelfCasePulledUrl) {
        this.shelfCaseStowTimer = setTimeout((): void => {
          this.shelfCaseStowTimer = -1;
          this.putBackShelfCaseBook(false);
        }, 600);
      }
      return;
    }
    this.shelfCaseOpening = true;
    this.shelfCaseHintHidden = true;
    // 按下时提前截的首页图里书还是侧着的，不用它。
    this.discardShelfOpeningBackdrop();
    this.animateShelfCaseStage(2, this.shelfCase3dLying ? 260 : 170, 'cubic-bezier(0.3, 0, 0.3, 1)', (): void => {
      this.openShelfBook(book, -1, -1);
      const lying = this.shelfCase3dLying;
      this.shelfCaseStowTimer = setTimeout((): void => {
        this.shelfCaseStowTimer = -1;
        this.putBackShelfCaseBook(false);
        if (lying) this.shelfCaseAwayUrl = book.bookUrl;
      }, 600);
    });
  }

  /**
   * 关书时盖在 3D 书上的平面封面的不透明度：转正时（shelfCaseFace 为 1）完全盖住，转回架上的头四分之一段淡掉。
   * 平面封面和 3D 书贴图的取景、清晰度不完全一样，一帧之内换过去看得出来跳一下；书已经在动时交接就看不出。
   * 停到抽出的样子时，立着的书底下垫的就是同一张平面封面：一转开就撤，淡出反而有重影。
   */
  shelfCaseFaceAlpha(): number {
    if (this.shelfCaseLanding && !this.shelfCase3dUrl) return this.shelfCaseFace >= 1 ? 1 : 0;
    const span = 0.25;
    const t = Math.max(0, Math.min(1, (this.shelfCaseFace - 1 + span) / span));
    return t * t * (3 - 2 * t);
  }

  /** 3D 书转正后封面占的那一块（相对书架根节点，vp）。 */
  shelfCaseFacingRect(): SharedElementBounds | undefined {
    if (!this.shelfCase3dReady || this.shelfCase3dWidth <= 0 || this.shelfCase3dHeight <= 0) return undefined;
    const unit = this.shelfCase3dLying ? this.shelfCase3dWidth : this.shelfCase3dHeight;
    const part = this.shelfCase3d.facing(this.shelfCase3dShift, this.shelfCase3dLift);
    const centerX = this.shelfCase3dBoxX + this.shelfCase3dBoxW / 2;
    const centerY = this.shelfCase3dBoxY + this.shelfCase3dBoxH / 2;
    return new SharedElementBounds(centerX + part[0] * unit, centerY + part[1] * unit, part[2] * unit, part[3] * unit);
  }

  /**
   * 书柜布局里阅读页放大、缩回对着的那一块（窗口坐标）。有 3D 书接着时是它转正后的封面；没有时（封面贴不上、
   * 场景已经给别的书用了）量到的是架上一条窄书脊，换成立在书脊位置的一块封面大小，并按“侧转的书”处理：
   * 落地前淡出，露出垫在后面的书脊，不把封面压扁成一条。
   */
  applyShelfCaseOpeningBounds(book: Book, opening: ShelfOpeningCover): void {
    if (!this.isBookcaseLayout()) return;
    const ui = this.getUIContext();
    const facing = this.shelfCase3dUrl === book.bookUrl && this.shelfCasePulledUrl === book.bookUrl &&
      this.shelfCaseFace >= 1 ? this.shelfCaseFacingRect() : undefined;
    if (facing) {
      try {
        const windowRect = window.findWindow(ui.getWindowName() || '').getWindowProperties().windowRect;
        const root = ui.getComponentUtils().getRectangleById('bookshelf_motion_root');
        if (windowRect.width <= 0 || windowRect.height <= 0 || root.size.width <= 0) return;
        opening.boundsX = ui.px2vp(root.windowOffset.x) + facing.x;
        opening.boundsY = ui.px2vp(root.windowOffset.y) + facing.y;
        opening.boundsWidth = facing.width;
        opening.boundsHeight = facing.height;
        opening.windowWidth = ui.px2vp(windowRect.width);
        opening.windowHeight = ui.px2vp(windowRect.height);
        opening.cropImage = this.shelfCoverCropsImage(book, this.shelfPageKey(), false);
        opening.coverAspect = facing.width / facing.height;
        opening.frameless = false;
        opening.turned = false;
        opening.lean = 0;
      } catch (error) {
        // 量不到根节点：沿用量到的位置。
      }
      return;
    }
    if (opening.boundsWidth > 0 && opening.boundsHeight > 0 && this.shelfCasePulledUrl !== book.bookUrl &&
      this.shelfCasePrePulled(book, this.shelfPageKey())) {
      this.shelfCasePrePulledLanding(book, opening);
      if (opening.boundsX < 0 || opening.boundsX + opening.boundsWidth > opening.windowWidth + 1) {
        opening.boundsWidth = 0;
        opening.boundsHeight = 0;
      }
      return;
    }
    if (opening.boundsWidth <= 0 || opening.boundsHeight <= 0 || this.shelfCasePulledUrl === book.bookUrl) {
      return;
    }
    const lying = opening.boundsWidth > opening.boundsHeight;
    const height = lying ? opening.boundsWidth : opening.boundsHeight;
    const width = Math.round(height * BookshelfPage.SHELF_CASE_PULL_COVER_RATIO);
    const x = lying ? opening.boundsX + (opening.boundsWidth - width) / 2 : opening.boundsX;
    const y = opening.boundsY + opening.boundsHeight - height;
    opening.boundsX = Math.max(0, Math.min(opening.windowWidth - width, x));
    opening.boundsY = Math.max(0, Math.min(opening.windowHeight - height, y));
    opening.boundsWidth = width;
    opening.boundsHeight = height;
    opening.coverAspect = width / height;
    opening.turned = true;
  }

  /**
   * 预先抽出（含固定展开）的书：量到的是封面那块变换前的矩形，比转出来的封面宽、位置也偏。立着的书按外层的位置加上
   * shelfCasePulled 的投影，算出封面四角再取最贴近的矩形；平放的书沿用量到的那块。两种都按侧转的书
   * 淡入淡出，落地前露出垫在后面的书架上的那本。关书时已经转正的（见 shelfCasePreFaceUrl）四角就是个矩形，
   * 阅读页的封面和它重合，不用淡。
   */
  private shelfCasePrePulledLanding(book: Book, opening: ShelfOpeningCover): void {
    opening.turned = true;
    opening.lean = 0;
    const pageKey = this.shelfPageKey();
    const item = this.shelfCaseRowDataSource(pageKey).findPiece(`b:${book.bookUrl}`);
    if (!item || item.kind !== 'book') return;
    const ui = this.getUIContext();
    let anchor: componentUtils.ComponentInfo | undefined = undefined;
    try {
      anchor = ui.getComponentUtils().getRectangleById(
        this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, false)) + '_pre');
    } catch (error) {
      return;
    }
    if (!anchor || anchor.size.width <= 0 || anchor.size.height <= 0) return;
    const height = item.height;
    const shape = this.shelfCasePulledShape(book, height, true);
    if (shape.coverQuad.length !== 8) return;
    const progress = this.shelfCasePullProgress(true);
    const originX = ui.px2vp(anchor.windowOffset.x) +
      this.shelfCasePrePulledShift(book, height, item.x, pageKey) * progress;
    const originY = ui.px2vp(anchor.windowOffset.y);
    const quad: number[] = [];
    for (let index = 0; index < 8; index += 2) {
      quad.push(originX + shape.coverQuad[index]);
      quad.push(originY + shape.coverQuad[index + 1]);
    }
    const landing = ShelfBookPerspective.coverLanding(quad, 0);
    if (landing[2] <= 0 || landing[3] <= 0) return;
    opening.boundsX = landing[0];
    opening.boundsY = landing[1];
    opening.boundsWidth = landing[2];
    opening.boundsHeight = landing[3];
    opening.coverAspect = this.shelfCasePullCoverWidth(height, book) / height;
    if (this.shelfCaseDrawFace(book, true) >= 1) opening.turned = this.shelfCasePreFaceBlend;
  }

  /** 点开的是预先抽出的立着的书：等阅读页盖住书架，把架上这一本转正，关书时好接着（见 shelfCasePreFaceUrl）。 */
  private faceShelfCaseWhenCovered(book: Book): void {
    this.clearShelfCasePreFace();
    const pageKey = this.shelfPageKey();
    if (!this.isBookcaseLayout() || !this.shelfCasePrePulled(book, pageKey) ||
      this.shelfCaseRowDataSource(pageKey).findPiece(`b:${book.bookUrl}`)?.kind !== 'book') {
      return;
    }
    const blend = this.shelfCaseParchment() && !(this.shelfCaseParchmentBook === book.bookUrl && this.shelfCaseParchmentFile);
    const home = router.getState().index;
    const face = (): void => {
      this.shelfCasePreFaceTimer = -1;
      if (this.shelfBookRoutePending) {
        this.shelfCasePreFaceTimer = setTimeout(face, BookshelfPage.SHELF_CASE_COVERED_DELAY);
        return;
      }
      // 阅读页没打开，或者已经关了：书架正看得见，不动它。
      if (router.getState().index <= home || !this.shelfCasePrePulled(book, this.shelfPageKey())) return;
      this.shelfCasePreFaceBlend = blend;
      this.shelfCaseLandSpan = 0;
      this.shelfCasePreFace = 1;
      this.shelfCasePreFaceUrl = book.bookUrl;
    };
    this.shelfCasePreFaceTimer = setTimeout(face, BookshelfPage.SHELF_CASE_COVERED_DELAY);
  }

  /** 转正的那本预先抽出的书直接摆回抽出的样子（转完了、被打断、阅读页没按关书动画回来）。 */
  private clearShelfCasePreFace(): void {
    if (this.shelfCasePreFaceTimer >= 0) {
      clearTimeout(this.shelfCasePreFaceTimer);
      this.shelfCasePreFaceTimer = -1;
    }
    this.shelfCasePreFaceSerial++;
    try {
      this.shelfCasePreFaceAnimator?.cancel();
    } catch (_) {
      // 已经结束。
    }
    this.shelfCasePreFaceAnimator = null;
    this.shelfCasePreFace = 0;
    this.shelfCasePreFaceUrl = '';
  }

  private clearShelfCaseReturn(): void {
    this.clearShelfCasePreFace();
    if (this.shelfCaseReturnTimer >= 0) {
      clearTimeout(this.shelfCaseReturnTimer);
      this.shelfCaseReturnTimer = -1;
    }
    this.shelfCaseReturnUrl = '';
    this.shelfCaseFaceUrl = '';
  }

  /**
   * 阅读页要关了，来问这本书在哪：3D 场景还贴着这本书（它是从书柜里抽出来打开的）时，把它摆成转正的样子接着，
   * 阅读页缩回到这块封面上，随后 playShelfCaseReturn 让它转回架上。书脊量不到、尺寸对不上就不接。
   * 预先抽出（含固定展开）的书读的时候已经转正，阅读页缩回那张平面封面，随后 playShelfCasePreReturn 把它转开。
   */
  prepareShelfCaseReturn(book: Book): void {
    if (this.shelfCasePreFaceUrl === book.bookUrl && this.isBookcaseLayout() && this.bookOpenAnimationEnabled() &&
      this.shelfCasePrePulled(book, this.shelfPageKey())) {
      this.expectShelfCaseReturn(book.bookUrl);
      return;
    }
    this.clearShelfCaseReturn();
    this.settleShelfCaseLanding();
    if (!this.isBookcaseLayout() || this.isBookMultiSelect || !this.bookOpenAnimationEnabled()) return;
    if (this.shelfCase3dBook !== book.bookUrl || !this.shelfCase3dReady || !this.shelfCase3d.scene) return;
    const still = this.shelfCasePulledUrl === book.bookUrl && this.shelfCase3dUrl === book.bookUrl;
    if (!still) {
      // 预先抽出的书没来得及转正（刚打开就关）或是平放的：阅读页直接缩回它抽出的封面，淡过去（见 shelfCasePrePulledLanding）。
      if (this.shelfCasePulledUrl || this.shelfCasePrePulled(book, this.shelfPageKey())) return;
      const spot = this.measureTileGroupRect(this.shelfCoverElementId(book,
        this.shelfCoverScope(this.shelfPageKey(), false)));
      if (!spot || Math.abs(spot.width - this.shelfCase3dWidth) > 1.5 ||
        Math.abs(spot.height - this.shelfCase3dHeight) > 1.5) {
        return;
      }
      this.shelfCase3dBoxX = spot.x + spot.width / 2 - this.shelfCase3dBoxW / 2;
      this.shelfCase3dBoxY = spot.y + spot.height / 2 - this.shelfCase3dBoxH / 2;
      this.shelfCase3dClipTop = 0;
    }
    // 转回架上的途中两侧先让开、书落位后合拢：挤开的量随转正收回，此刻（转正）都在原位，和阅读页后面垫的书架图一致。
    this.clearShelfCasePush();
    const placed = this.shelfCasePushReach.length === 2 && !this.shelfCase3dLying ?
      this.shelfCaseRowDataSource(this.shelfPageKey()).findPiece(`b:${book.bookUrl}`) : null;
    if (placed && placed.kind === 'book') {
      const shiftVp = this.planShelfCasePush(book, placed.x + this.shelfCasePushReach[0], placed.x + this.shelfCasePushReach[1]);
      this.shelfCasePushOut = false;
      const unit = this.shelfCase3dHeight;
      this.shelfCase3dShift = shiftVp / (unit * ShelfBook3dStage.forwardScale(this.shelfCase3dBoxH / unit));
      this.shelfCase3dShiftVp = shiftVp;
    }
    const facing = this.shelfCaseFacingRect();
    if (!facing || facing.x + facing.width <= 0 || facing.y + facing.height <= 0 ||
      facing.x >= this.contextViewportWidth || facing.y >= this.contextViewportHeight) {
      return;
    }
    if (this.shelfCaseStowTimer >= 0) {
      clearTimeout(this.shelfCaseStowTimer);
      this.shelfCaseStowTimer = -1;
    }
    this.shelfCasePullSerial++;
    this.wakeShelfCase3d();
    this.shelfCasePulledBook = book;
    this.shelfCasePulledPage = this.shelfPageKey();
    this.shelfCase3dUrl = book.bookUrl;
    this.shelfCasePulledUrl = book.bookUrl;
    this.shelfCaseOpening = false;
    this.shelfCaseHintHidden = true;
    this.applyShelfCaseStage(2);
    this.shelfCaseFaceX = facing.x;
    this.shelfCaseFaceY = facing.y;
    this.shelfCaseFaceW = facing.width;
    this.shelfCaseFaceH = facing.height;
    this.shelfCaseFaceUrl = book.bookUrl;
    this.expectShelfCaseReturn(book.bookUrl);
    // 平放的书停下前要一直用 3D 画，落地后再定。
    if (this.shelfCase3dLying) return;
    // 进度在阅读页缩回的同时就存好了：查好它读完是不是停在抽出的样子，是的话趁阅读页还盖着先换好画法。落地后才换，
    // 重建这一格要占掉两三帧，封面会愣一下才转（真机实测：落地到开始转 140ms，先换好是 75ms）。
    const waiting = (): boolean => this.shelfCaseReturnUrl === book.bookUrl && this.shelfCasePulledUrl === book.bookUrl;
    setTimeout((): void => {
      if (!waiting()) return;
      this.shelfCaseEndsPulled(book.bookUrl).then((stay: boolean): void => {
        if (stay && waiting()) this.beginShelfCaseLanding(book);
      }).catch((): void => {
        // 落地后还会再查一次。
      });
    }, BookshelfPage.SHELF_CASE_STAY_CHECK);
  }

  /** 架上这本已经摆正等着阅读页缩回来。阅读页最后没有按关书动画回来（比如被别的页面替换掉）时，别让书一直悬在那里。 */
  private expectShelfCaseReturn(bookUrl: string): void {
    if (this.shelfCaseReturnTimer >= 0) clearTimeout(this.shelfCaseReturnTimer);
    this.shelfCaseReturnUrl = bookUrl;
    this.shelfCaseReturnTimer = setTimeout((): void => {
      this.shelfCaseReturnTimer = -1;
      if (this.shelfCaseReturnUrl !== bookUrl) return;
      this.clearShelfCaseReturn();
      this.putBackShelfCaseBook(false);
    }, 4000);
  }

  /**
   * 关书的这本书读完就是“预先抽出”的最近阅读：停在抽出的样子，不放回去。刷新后要挪到别处的（按最近阅读排序、
   * 第一次读的书）也一样，由 playShelfReorder 让抽出的整本书飞过去。阅读页在发出关书通知前已经存好进度。
   */
  private async shelfCaseEndsPulled(bookUrl: string): Promise<boolean> {
    if (!this.isBookcaseLayout() ||
      BookshelfDisplaySettingsStore.normalizeBookcasePrePull(this.bookshelfBookcasePrePull) <= 0) {
      return false;
    }
    const db = AppDatabase.getInstance();
    await db.initWithContext(getContext(this));
    const fresh = await db.getBook(bookUrl);
    if (!fresh) return false;
    return BookshelfSortHelper.withReadTime<boolean>(bookUrl, BookshelfSortHelper.getSavedReadTime(fresh),
      (): boolean => this.shelfCasePrePullUrls(this.shelfPageKey()).includes(bookUrl));
  }

  /**
   * 书柜里抽出着（预先抽出、固定展开）的这本书，书脊那一块现在的位置（相对书架根节点，vp，含让位）；宽大于高是平放的。
   * 按所在那一层的位置和排好的坐标算：书自己带着投影矩阵，量出来不准。没抽着、那一层没画出来或不在屏幕内时为空。
   */
  shelfCasePulledSpot(book: Book): SharedElementBounds | undefined {
    const pageKey = this.shelfPageKey();
    if (!this.isBookcaseLayout() || !this.shelfCasePrePulled(book, pageKey)) return undefined;
    const item = this.shelfCaseRowDataSource(pageKey).findPiece(`b:${book.bookUrl}`);
    const row = item ? this.measureTileGroupRect(this.shelfCaseRowId(item.row, pageKey)) : undefined;
    if (!item || !row) return undefined;
    const layer = item.kind === 'lie' ? item.books.findIndex((one: Book): boolean => one.bookUrl === book.bookUrl) : -1;
    if (item.kind !== 'book' && layer < 0) return undefined;
    const spot = layer >= 0 ?
      new SharedElementBounds(row.x + ShelfBookcaseLayout.PAD + item.x + item.shifts[layer],
        row.y + this.shelfCaseLieTop(item, layer) + this.shelfCaseLieLift(item, layer, pageKey),
        item.lengths[layer], item.thicks[layer]) :
      new SharedElementBounds(row.x + ShelfBookcaseLayout.PAD + item.x +
        this.shelfCasePrePulledShift(book, item.height, item.x, pageKey) * this.shelfCasePullProgress(true),
        row.y + ShelfBookcaseLayout.WALL_HEIGHT - item.height, ShelfBookcaseLayout.spineWidth(item.book ?? book), item.height);
    return spot.x >= 0 && spot.y >= 0 && spot.x + spot.width <= this.contextViewportWidth + 1 &&
      spot.y + spot.height <= this.contextViewportHeight + 1 ? spot : undefined;
  }

  /** 抽出的这本书正飞向新位置：目的地那本先藏着，落地再露出来。 */
  shelfCasePulledFlying(book: Book): boolean {
    return this.tileGroupHiddenBooks.length > 0 && this.tileGroupHiddenBooks.includes(book.bookUrl);
  }

  /** 这本书关书后正从正对着转到抽出的样子（见 shelfCaseLanding）。 */
  shelfCaseTurning(book: Book): boolean {
    return this.shelfCaseLanding && this.shelfCaseLandUrl === book.bookUrl;
  }

  /** 3D 画面的不透明度：没有书在用时不显示；平放的书停到展开的样子时，最后一点淡掉，露出垫在下面的平面画法。 */
  shelfCase3dOpacity(): number {
    if (!this.shelfCase3dUrl || this.isBookMultiSelect || this.shelfCasePulledPage !== this.shelfPageKey()) return 0;
    return this.shelfCaseLanding ? Math.min(1, this.shelfCaseFace / BookshelfPage.SHELF_CASE_LAND_FADE) : 1;
  }

  /**
   * 开始停到抽出的样子：架上这一格换成预先抽出的平面画法（此刻封面正对着，和阅读页落地的封面重合），两侧改由预先抽出的
   * 让位表来挤（此刻都在原位）。立着的书从这里起不再用 3D 画面。
   */
  private beginShelfCaseLanding(book: Book): void {
    const pageKey = this.shelfPageKey();
    this.clearShelfCasePush();
    this.shelfCasePrePullSerial++;
    try {
      this.shelfCasePrePullAnimator?.cancel();
    } catch (_) {
      // 已经结束。
    }
    this.shelfCaseLandUrl = book.bookUrl;
    this.shelfCasePrePullShown = true;
    this.shelfCasePrePullOut = true;
    this.shelfCasePrePullTurn = 0;
    this.shelfCaseLanding = true;
    this.shelfCasePulledUrl = '';
    this.shelfCaseLandSpan = 0;
    if (this.shelfCase3dLying) return;
    this.shelfCase3dUrl = '';
    const item = this.shelfCaseRowDataSource(pageKey).findPiece(`b:${book.bookUrl}`);
    const quad = item ? this.shelfCasePulledShape(book, item.height, true).coverQuad : [];
    if (!item || quad.length !== 8) return;
    const spineX = this.shelfCase3dBoxX + (this.shelfCase3dBoxW - this.shelfCase3dWidth) / 2;
    this.shelfCaseLandSpan = this.shelfCaseFaceX - spineX - quad[0] -
      this.shelfCasePrePulledShift(book, item.height, item.x, pageKey);
  }

  /** 停到抽出的样子：转完了，或转到一半被打断（换页、又点开了书）直接摆好。 */
  private settleShelfCaseLanding(): void {
    this.clearShelfCasePreFace();
    if (!this.shelfCaseLanding) return;
    this.shelfCasePullSerial++;
    try {
      this.shelfCasePullAnimator?.cancel();
    } catch (_) {
      // 已经结束。
    }
    this.shelfCasePrePullTurn = BookshelfPage.SHELF_CASE_PULL_TURN;
    this.shelfCaseFace = 0;
    this.shelfCasePullTurn = 0;
    this.shelfCaseFaceUrl = '';
    this.shelfCase3dUrl = '';
    this.shelfCasePulledBook = null;
    this.shelfCaseHintHidden = false;
    this.shelfCaseLanding = false;
  }

  /**
   * 关书落在转正的 3D 书上之后：撤掉首页的盖图，停一下，再让书转回架上（平放的书躺回那一摞），转完才刷新、挪位。
   * 读完就该预先抽出的书不放回去，直接停在抽出的样子（见 shelfCaseEndsPulled）。
   * 中途被点别处、滚动打断时由那边负责放回，这里按时长兜底，刷新一定会做。
   */
  private playShelfCaseReturn(bookUrl: string, refresh: () => void): void {
    const lying = this.shelfCase3dLying;
    const turnBack = lying ? 620 : 520;
    // 多半落地前就查好、换好画法了（见 prepareShelfCaseReturn）。没有的话，停着的这一会儿里算好放回去还是停在抽出的
    // 样子；读库迟迟不回来就照旧放回去。
    const landing = (): boolean => this.shelfCaseLanding && this.shelfCaseLandUrl === bookUrl;
    const stays = landing() ? Promise.resolve(true) : Promise.race<boolean>([
      this.shelfCaseEndsPulled(bookUrl).catch((error: Error): boolean => {
        console.warn('判断关书后是否停在抽出的样子失败:', error);
        return false;
      }),
      new Promise<boolean>((resolve: (value: boolean) => void): void => {
        setTimeout((): void => resolve(false), BookshelfPage.SHELF_CASE_RETURN_HOLD + 160);
      })
    ]);
    const done = this.beginShelfCaseReturnMotion(bookUrl, BookshelfPage.SHELF_CASE_RETURN_HOLD + turnBack, refresh);
    const finish = (): void => done(false);
    const landed = (): void => done(true);
    const settle = (stay: boolean): void => {
      const book = this.shelfCasePulledBook;
      if (this.shelfCaseReturnUrl !== bookUrl || (this.shelfCasePulledUrl !== bookUrl && !landing()) || !book) {
        finish();
        return;
      }
      if (stay || landing()) {
        if (!landing()) this.beginShelfCaseLanding(book);
        const serial = this.shelfCasePullSerial;
        // 架上换画法要重建这一格，等它画出来再开始转，开头不掉帧；这期间画面不变（封面盖在上面）。
        this.waitShelfFrames(2).then((): void => {
          if (serial !== this.shelfCasePullSerial || !this.shelfCaseLanding) return;
          this.animateShelfCaseStage(1, lying ? 420 : BookshelfPage.SHELF_CASE_LAND_TURN, 'cubic-bezier(0.4, 0, 0.2, 1)', (): void => {
            this.settleShelfCaseLanding();
            this.waitShelfFrames(2).then(landed);
          }, true);
        });
        return;
      }
      // 平面封面不在这里撤：它随转正进度淡掉，转完由 putBackShelfCaseBook 撤下。
      this.animateShelfCaseStage(0, turnBack, 'cubic-bezier(0.4, 0, 0.2, 1)', (): void => {
        this.putBackShelfCaseBook(false);
        // 等架上那条书脊重新画出来再刷新：挪位（playShelfReorder）先要量这本书现在在哪，刚放回去的这一帧量到的还是
        // 抽出状态下那块量位置用的封面，会当成书挪了位置，再飞一次封面（真机实测：翻过页再关书，书回到架上后又飞一次）。
        this.waitShelfFrames(2).then(landed);
      });
    };
    let started = false;
    const start = (): void => {
      if (started) return;
      started = true;
      stays.then(settle);
      setTimeout(finish, turnBack + 560);
    };
    const timer = setTimeout(start, BookshelfPage.SHELF_CASE_RETURN_HOLD);
    this.shelfBookReturnRefreshTimer = timer;
    // 停顿是留给 3D 画面出第一帧的：立着的书停到抽出的样子不用 3D，知道结果就接着转，封面落地后不愣一下。
    stays.then((stay: boolean): void => {
      if (stay && !lying && this.shelfBookReturnRefreshTimer === timer) start();
    });
  }

  /**
   * 关书落地后书架自己接着动（转回架上、转到抽出的样子）：不要首页的盖图，并把刷新的期限推到大约动完。返回收尾：
   * landed 为 true 是动完了，false 是接不上或按时长兜底；刷新只做一次。
   */
  private beginShelfCaseReturnMotion(bookUrl: string, duration: number, refresh: () => void): (landed: boolean) => void {
    if (this.shelfCaseReturnTimer >= 0) {
      clearTimeout(this.shelfCaseReturnTimer);
      this.shelfCaseReturnTimer = -1;
    }
    const motionUntil = Date.now() + duration + SHELF_BOOK_MOTION_SETTLE;
    AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY, motionUntil);
    // 阅读页留给首页的盖图是关书那刻截的，点开抽出的书那时还在架上（被盖住的书架页不重画，截不到转正的书），盖上去封面
    // 会消失一下，也会挡住接着的转动；书架此刻的样子和阅读页落地的那一帧一样，不用盖。它在这一轮里紧接着才交到首页，
    // 所以先说好不要盖（见 Index.onShelfReturnBackdropChanged），下一轮再释放。只在下一轮撤不够：中间画了一帧就闪一下。
    AppStorage.setOrCreate<boolean>('shelfReturnSelfDrawn', true);
    setTimeout((): void => {
      AppStorage.setOrCreate<boolean>('shelfReturnSelfDrawn', false);
      const stale = AppStorage.get<image.PixelMap | null>('shelfReturnBackdrop') || null;
      if (!stale) return;
      AppStorage.setOrCreate<image.PixelMap | null>('shelfReturnBackdrop', null);
      setTimeout((): void => { stale.release().catch((): void => {}); }, 200);
    }, 0);
    let refreshed = false;
    return (landed: boolean): void => {
      // 转完了就不用再等到预估的时刻：停在抽出样子的这条路比预估短，不提前放开，接着的刷新会被推迟，书架先按旧顺序
      // 露一下再挪位。期间有别的动作改过这个时刻时不动它。
      if (landed && AppStorage.get<number>(SHELF_BOOK_MOTION_UNTIL_KEY) === motionUntil) {
        AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY, Date.now());
      }
      if (refreshed) return;
      refreshed = true;
      if (this.shelfCaseReturnUrl === bookUrl) this.shelfCaseReturnUrl = '';
      refresh();
    };
  }

  /** 关书落在转正的那本预先抽出的书上之后：接着把它转到抽出的样子（和 playShelfCaseReturn 停在抽出的样子同一段转动）。 */
  private playShelfCasePreReturn(bookUrl: string, refresh: () => void): void {
    const turn = BookshelfPage.SHELF_CASE_LAND_TURN;
    const done = this.beginShelfCaseReturnMotion(bookUrl, BookshelfPage.SHELF_CASE_RETURN_HOLD + turn, refresh);
    // 转到一半被打断（换页、又点开了书）时直接摆好，这里按时长兜底，刷新一定会做。
    setTimeout((): void => done(false), BookshelfPage.SHELF_CASE_RETURN_HOLD + turn + 560);
    const serial = ++this.shelfCasePreFaceSerial;
    const finish = (): void => {
      if (serial !== this.shelfCasePreFaceSerial) return;
      this.clearShelfCasePreFace();
      this.waitShelfFrames(2).then((): void => done(true));
    };
    // 书架重新露出来的头一帧很长，等它画出来再转，开头不掉帧。
    this.waitShelfFrames(2).then((): void => {
      if (serial !== this.shelfCasePreFaceSerial) return;
      try {
        const animator = this.getUIContext().createAnimator({
          duration: turn, easing: 'cubic-bezier(0.4, 0, 0.2, 1)', delay: 0, fill: 'forwards',
          direction: 'normal', iterations: 1, begin: 1, end: 0
        });
        this.shelfCasePreFaceAnimator = animator;
        animator.onFrame = (value: number): void => {
          if (serial === this.shelfCasePreFaceSerial) this.shelfCasePreFace = Math.max(0, Math.min(1, value));
        };
        animator.onFinish = finish;
        applyReaderTurnFrameRate(animator);
        animator.play();
      } catch (error) {
        finish();
      }
    });
  }

  /** pre 为 true 时按预先抽出的那几本的进度算（见 shelfCasePrePullTurn）。 */
  shelfCasePulledShape(book: Book, height: number, pre: boolean = false): ShelfPulledShape {
    // 抽出来的书一次重画要取好几次（两个面的矩阵与是否画），展开的书一直在架上：同一尺寸、同一进度只算一次。
    const width = ShelfBookcaseLayout.spineWidth(book);
    const coverWidth = this.shelfCasePullCoverWidth(height, book);
    const progress = this.shelfCaseDrawProgress(book, pre);
    const face = this.shelfCaseDrawFace(book, pre);
    const density = this.getUIContext().vp2px(1);
    const key = `${width}|${coverWidth}|${height}|${progress}|${density}|${face}`;
    const kept = this.shelfCasePulledShapes.get(key);
    if (kept) return kept;
    const shape = ShelfBookPerspective.pulled(width, coverWidth, height, progress, density, face);
    if (this.shelfCasePulledShapes.size > 64) this.shelfCasePulledShapes.clear();
    this.shelfCasePulledShapes.set(key, shape);
    return shape;
  }

  /** 书脊那一块变换前的外形：左下角按 spineCut 斜着裁掉（见 ShelfPulledShape）。 */
  shelfCasePulledSpinePath(book: Book, width: number, height: number, pre: boolean): string {
    const ui = this.getUIContext();
    const right = ui.vp2px(width);
    const cut = this.shelfCasePulledShape(book, height, pre).spineCut;
    return `M0 0 L${right} 0 L${right} ${ui.vp2px(height)} L0 ${ui.vp2px(height - cut)} Z`;
  }

  /** 平放的书展开时朝上的封面：按书长当封面的高来算宽；给了 book 时按它封面图的宽高比。 */
  shelfCaseFlatCoverWidth(length: number, book?: Book): number {
    return this.shelfCasePullCoverWidth(length, book);
  }

  shelfCasePulledFlatShape(book: Book, length: number, thick: number, pre: boolean = false): ShelfPulledFlatShape {
    return ShelfBookPerspective.pulledFlat(length, thick, this.shelfCaseFlatCoverWidth(length, book),
      this.shelfCaseFlatCoverBoxY(book, length, thick), this.shelfCaseDrawProgress(book, pre), this.getUIContext().vp2px(1));
  }

  /** 平放的书展开时横放封面那块框的上沿：框里转过来的竖封面仍落在书脊正中（开书量位置用的就是它）。 */
  shelfCaseFlatCoverBoxY(book: Book, length: number, thick: number): number {
    return (thick - this.shelfCaseFlatCoverWidth(length, book)) / 2;
  }

  /** 平放的一摞里展开了下面某一本时，压在它上面的书跟着抬起的高度（负数往上），给露出来的封面让位。 */
  shelfCaseLieLift(item: ShelfCaseItem, layer: number, pageKey: string): number {
    if (this.isBookMultiSelect) return 0;
    const pulled = this.shelfCasePulledUrl ?
      item.books.findIndex((book: Book): boolean => book.bookUrl === this.shelfCasePulledUrl) : -1;
    if (pulled < 0) {
      // 预先抽出的（平面画法）展开在这一摞里时同样让位。
      const pre = item.books.findIndex((book: Book): boolean => this.shelfCasePrePulled(book, pageKey));
      if (pre < 0 || layer <= pre) return 0;
      return -(this.shelfCaseLieCoverRise(item.lengths[pre], item.books[pre]) + 10) * this.shelfCasePullProgress(true);
    }
    if (layer <= pulled) return 0;
    // 转正（立起来）时上面的书落回原位，被立着的封面挡在后面：关书时垫在阅读页后面的书架图里它们就在原位，
    // 回到书架那一下才不会跳；随后书躺回去的过程中再抬起来让位。
    return -(this.shelfCaseLieCoverRise(item.lengths[pulled], item.books[pulled]) + 10) * this.shelfCasePullProgress() * (1 - this.shelfCaseFace);
  }

  /** 平放的书展开后，朝上的封面比书脊高出多少。 */
  shelfCaseLieCoverRise(length: number, book: Book): number {
    return ShelfBookPerspective.pulledFlatRise(this.shelfCaseFlatCoverWidth(length, book));
  }

  /** 抽出的进度 0–1；pre 为 true 时是预先抽出的那几本的。 */
  shelfCasePullProgress(pre: boolean = false): number {
    return Math.max(0, Math.min(1, (pre ? this.shelfCasePrePullTurn : this.shelfCasePullTurn) /
      BookshelfPage.SHELF_CASE_PULL_TURN));
  }

  /** 平面画法的这本书抽出了多少：关书后正转过来的那本已经抽出到头，只差把封面转开（见 shelfCaseDrawFace）。 */
  shelfCaseDrawProgress(book: Book, pre: boolean): number {
    return pre && this.shelfCaseTurning(book) ? 1 : this.shelfCasePullProgress(pre);
  }

  shelfCaseDrawFace(book: Book, pre: boolean): number {
    if (!pre) return 0;
    if (this.shelfCaseTurning(book)) return this.shelfCaseFace;
    return this.shelfCasePreFaceUrl === book.bookUrl ? this.shelfCasePreFace : 0;
  }

  /**
   * 立着的书抽出到头时占的那一段，从书脊左边算起 [左, 右]（vp，两头各留 3vp），和 3D 书挤开两侧用的一样：
   * 预先抽出的按它挤开两侧，固定展开的在层里按它留位置。
   */
  shelfCaseOpenSpan(book: Book, height: number): number[] {
    const width = ShelfBookcaseLayout.spineWidth(book);
    const span = ShelfBook3dStage.standingSpan(width / height, this.shelfCaseCoverAspect(book),
      this.shelfCase3dBoxHeight(width, height, false) / height);
    return [width / 2 + span[0] * height - 3, width / 2 + span[1] * height + 3];
  }

  /** 立着的书抽出来后接点按的宽度：到看得见的封面右边为止，不盖住旁边的书脊。 */
  shelfCasePulledWidth(book: Book, height: number): number {
    return this.shelfCaseOpenSpan(book, height)[1] - 3;
  }

  /** 封面转出来会伸出这一层右端时，整本往左让。 */
  shelfCasePullShift(book: Book, height: number, itemX: number): number {
    const over = itemX + this.shelfCaseOpenSpan(book, height)[1] - 3 -
      ShelfBookcaseLayout.contentWidth(this.shelfTileViewportWidth);
    return over > 0 ? -(over + 6) : 0;
  }

  /**
   * 抽出来的书（平面画法）的书脊底子：羊皮纸纸面，或包着的原封面加圆脊明暗。立着的书转出来时圆脊明暗跟着淡掉，
   * 和 3D 书的书脊一样（见 ShelfBook3dStage 的 SHADE_FADE）。
   */
  @Builder
  shelfCaseSpineBase(book: Book, width: number, height: number, lying: boolean, pre: boolean) {
    if (this.shelfCaseParchment()) {
      this.shelfCasePaperSpine(book, width, height, lying)
    } else {
      this.coverView(book, width, height, ImageFit.Cover, false, false, '', 0, -1, true, true, false)
      Column()
        .width(width)
        .height(height)
        .linearGradient({ angle: lying ? 180 : 90, colors: [['#8F000000', 0], ['#29000000', 0.08], ['#57FFFFFF', 0.21],
          ['#14FFFFFF', 0.36], ['#00000000', 0.56], ['#33000000', 0.84], ['#94000000', 1]] })
        .opacity(lying ? 1 : 1 - ShelfBook3dStage.SHADE_FADE(this.shelfCaseDrawProgress(book, pre)))
        .hitTestBehavior(HitTestMode.None)
    }
  }

  /**
   * 抽出来的立着的书：封面、书脊两个面，各套上 ShelfBookPerspective.pulled 算的矩阵（矩阵以各自左上角为原点，
   * 先用 scale 把变换中心挪过去）。书脊转成窄窄一条并随进度压暗。抬起、放大都在投影里，和 3D 书停在同一个位置。
   * 封面这块带量位置的 id，再点一下开书就从它放大。live 为 false 是关书后挪位时飞着的那一本：不带 id，让位已算在飞的位置里。
   */
  @Builder
  shelfCasePulled(book: Book, pageKey: string, width: number, height: number, itemX: number, pre: boolean, live: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (live && pre && (this.shelfCaseTurning(book) || this.shelfCasePreFaceUrl === book.bookUrl)) {
        // 正对着时书底下有一团影子（和 3D 书的一样），跟着转开淡掉。
        this.shelfCaseFloorShadow(book, width, height, true)
      }
      if (this.shelfCasePulledShape(book, height, pre).coverShown) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.shelfCaseCoverFace(book, this.shelfCasePullCoverWidth(height, book), height,
            live ? this.shelfCoverScope(pageKey, false) : '')
          Column()
            .width(this.shelfCasePullCoverWidth(height, book))
            .height(height)
            .linearGradient({ angle: 90, colors: [['#52000000', 0], ['#3DFFFFFF', 0.035], ['#00FFFFFF', 0.09],
              ['#00000000', 0.6], ['#2E000000', 1]] })
            .opacity(1 - this.shelfCaseDrawFace(book, pre))
            .hitTestBehavior(HitTestMode.None)
        }
        .width(this.shelfCasePullCoverWidth(height, book))
        .height(height)
        .position({ x: width, y: 0 })
        .borderRadius({ topRight: 3, bottomRight: 3 })
        .clip(true)
        // 正对着时和阅读页落地的封面一样，没有明暗、投影，随转开出现。
        .shadow({ radius: 14 * (1 - this.shelfCaseDrawFace(book, pre)), color: this.shelfCaseCastColor(),
          offsetX: 7 * (1 - this.shelfCaseDrawFace(book, pre)), offsetY: 5 * (1 - this.shelfCaseDrawFace(book, pre)) })
        .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
        .transform(this.shelfCasePulledShape(book, height, pre).coverMatrix)
      }
      Stack({ alignContent: Alignment.TopStart }) {
        this.shelfCaseSpineBase(book, width, height, false, pre)
        this.shelfCaseTitleArt(book, width, height, false)
        // 书脊转到侧面背光，压暗。
        Column()
          .width(width)
          .height(height)
          .backgroundColor('#000000')
          .opacity(0.14 * this.shelfCaseDrawProgress(book, pre))
          .hitTestBehavior(HitTestMode.None)
      }
      .width(width)
      .height(height)
      .position({ x: 0, y: 0 })
      // 抽出来的书脊不裁书顶的弧：弧在右上角收进去的那一块会在书脊和封面相接处留一个缺口。
      .clipShape(new PathShape({ commands: this.shelfCasePulledSpinePath(book, width, height, pre) }))
      .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
      .transform(this.shelfCasePulledShape(book, height, pre).spineMatrix)
    }
    .width(this.shelfCasePulledWidth(book, height))
    .height(height)
    .translate({ x: !live ? 0 : (pre ? this.shelfCasePrePulledShift(book, height, itemX, pageKey) :
      this.shelfCasePullPlanShift) * this.shelfCaseDrawProgress(book, pre) +
      this.shelfCaseLandSpan * this.shelfCaseDrawFace(book, pre) })
    .accessibilityText(pre ? `${book.name}，点一下打开` : `${book.name}，再点一下打开`)
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false })
          .onAction((event: GestureEvent) => {
            if (!this.isBookMultiSelect) this.showBookActions(book, event);
          }),
        TapGesture()
          .onAction((event: GestureEvent) => this.shelfCaseTapPulled(book, event, pre))
      ),
      GestureMask.IgnoreInternal
    )
  }

  /**
   * 展开的平放的书：书脊仍朝外，整本抬起一点；朝上的封面从书脊上沿往后露出来（封面这块按竖着的封面排版、
   * 带量位置的 id，矩阵把它放倒），和书脊等长。压在它上面的书跟着抬起（见 shelfCaseLieLift）。再点一下开书从封面这块放大。
   */
  @Builder
  shelfCasePulledFlat(book: Book, pageKey: string, length: number, thick: number, pre: boolean, live: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfCasePulledFlatShape(book, length, thick, pre).shown) {
        // 竖着排的封面先在横放的框里转成书头在左、书脊一边在下，框的矩阵只压扁、收远边，平移由最外层做
        // （见 ShelfBookPerspective.pulledFlat）。
        Stack({ alignContent: Alignment.TopStart }) {
          Stack({ alignContent: Alignment.TopStart }) {
            Stack({ alignContent: Alignment.TopStart }) {
              this.shelfCaseCoverFace(book, this.shelfCaseFlatCoverWidth(length, book), length,
                live ? this.shelfCoverScope(pageKey, false) : '')
              Column()
                .width(this.shelfCaseFlatCoverWidth(length, book))
                .height(length)
                .linearGradient({ angle: 90, colors: [['#47000000', 0], ['#33FFFFFF', 0.04], ['#00FFFFFF', 0.1],
                  ['#00000000', 0.6], ['#33000000', 1]] })
                .hitTestBehavior(HitTestMode.None)
            }
            .width(this.shelfCaseFlatCoverWidth(length, book))
            .height(length)
            .position({ x: (length - this.shelfCaseFlatCoverWidth(length, book)) / 2,
              y: (this.shelfCaseFlatCoverWidth(length, book) - length) / 2 })
            .rotate({ angle: -90, centerX: '50%', centerY: '50%' })
          }
          .width(length)
          .height(this.shelfCaseFlatCoverWidth(length, book))
          .clip(true)
          .shadow({ radius: 12, color: this.shelfCaseCastColor(), offsetX: 5, offsetY: 4 })
          .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
          .transform(this.shelfCasePulledFlatShape(book, length, thick, pre).coverMatrix)
        }
        .width(length)
        .height(this.shelfCaseFlatCoverWidth(length, book))
        .position({ x: 0, y: this.shelfCaseFlatCoverBoxY(book, length, thick) })
        .translate({ x: this.shelfCasePulledFlatShape(book, length, thick, pre).coverX,
          y: this.shelfCasePulledFlatShape(book, length, thick, pre).coverY })
      }
      Stack({ alignContent: Alignment.TopStart }) {
        this.shelfCaseSpineBase(book, length, thick, true, pre)
        this.shelfCaseTitleArt(book, length, thick, true)
      }
      .width(length)
      .height(thick)
      // 展开时书脊两端不裁弧，和上面露出来的封面等长、角对角。
      .borderRadius(2)
      .clip(true)
      .shadow({ radius: 8, color: this.shelfCaseCastColor(), offsetX: 3, offsetY: 4 })
      // 抬起来以后书脊斜对着眼睛，压扁一点；横向和封面近边一样长。
      .scale({ x: this.shelfCasePulledFlatShape(book, length, thick, pre).spineScaleX,
        y: this.shelfCasePulledFlatShape(book, length, thick, pre).spineScaleY })
    }
    .width(length)
    .height(thick)
    .translate({ y: this.shelfCasePulledFlatShape(book, length, thick, pre).offsetY })
    .accessibilityText(pre ? `${book.name}，点一下打开` : `${book.name}，再点一下打开`)
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false })
          .onAction((event: GestureEvent) => {
            if (!this.isBookMultiSelect) this.showBookActions(book, event);
          }),
        TapGesture()
          .onAction((event: GestureEvent) => this.shelfCaseTapPulled(book, event, pre))
      ),
      GestureMask.IgnoreInternal
    )
  }

  /** 3D 书落在搁板上的一团影子，随抽出的进度出现；turning 为 true 时是关书后正转到抽出的样子，随转开淡掉。 */
  @Builder
  shelfCaseFloorShadow(book: Book, width: number, height: number, turning: boolean) {
    Row()
      .width(width + this.shelfCasePullCoverWidth(height) * 0.9)
      .height(12)
      .borderRadius(6)
      .radialGradient({ center: [(width + this.shelfCasePullCoverWidth(height) * 0.9) / 2, 6],
        radius: (width + this.shelfCasePullCoverWidth(height) * 0.9) / 2,
        colors: [[this.appDarkMode ? '#99000000' : '#52302418', 0], ['#00302418', 1]] })
      .position({ x: -width * 0.3, y: height - 6 })
      .opacity(turning ? this.shelfCaseDrawFace(book, true) : this.shelfCasePullProgress())
      .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 抽出来（展开）的书用 3D 画时，这本书在架子上留下的东西：3D 画面在页面最上层（见 build 里的 Component3D），
   * 这里只有一枚透明的封面用来量位置——再点一下开书时从它那里放大，位置取 3D 书封面转出来后大致所在的地方——
   * 以及接点按的区域。width、height 是书脊在架子上的宽高（平放的书是书长和书厚）。
   */
  @Builder
  shelfCasePulled3d(book: Book, pageKey: string, width: number, height: number, lying: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() {
        this.shelfCaseCoverFace(book, lying ? this.shelfCaseFlatCoverWidth(width) : this.shelfCasePullCoverWidth(height),
          lying ? width : height, this.shelfCoverScope(pageKey, false))
      }
      .width(lying ? this.shelfCaseFlatCoverWidth(width) : this.shelfCasePullCoverWidth(height))
      .height(lying ? width : height)
      .position({ x: lying ? (width - this.shelfCaseFlatCoverWidth(width)) / 2 : width / 2 + 6,
        y: lying ? (height - width) / 2 - 16 : -10 })
      .opacity(0)
      // 比看得见的封面宽：连里面的封面也不接点按，不然会挡住右边挨着的书脊。
      .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
      if (!lying) {
        this.shelfCaseFloorShadow(book, width, height, false)
      }
    }
    .width(lying ? width : this.shelfCasePulledWidth(book, height))
    .height(height)
    // 3D 书在这一层右端会整本往左让，点按区域跟着它挪；平放的书不挪。
    .translate({ x: lying ? 0 : this.shelfCase3dShiftVp * this.shelfCasePullProgress() })
    .accessibilityText(`${book.name}，再点一下打开`)
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false })
          .onAction((event: GestureEvent) => {
            if (!this.isBookMultiSelect) this.showBookActions(book, event);
          }),
        TapGesture()
          .onAction((event: GestureEvent) => this.shelfCaseTapBook(book, event, true))
      ),
      GestureMask.IgnoreInternal
    )
  }

  /**
   * 书脊本身的样子（封面、明暗、压槽、书名签），单独一层：抽出来时把这一层截下来贴到 3D 书的书脊上，两边看到的内容
   * 才一样。live 为 true 是架上那一条，带量位置和截图用的 id；为 false 是挪位时飞着的那一条，不带 id、封面同步解码。
   * shade 为 false 时不画圆柱明暗、书沟和书脚暗角：给 3D 书脊垫底的那一层（见 shelfCasePlainSpineTexture）。
   */
  @Builder
  shelfCaseSpineLook(book: Book, pageKey: string, width: number, height: number, lying: boolean, live: boolean,
    shade: boolean = true) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfCaseParchment()) {
        // 羊皮纸：纯色纸面，不加载封面图。量位置的 id 与包封面时一致，开书、关书照样量这一条。
        Stack({ alignContent: Alignment.TopStart }) {
          this.shelfCasePaperSpine(book, width, height, lying)
        }
        .width(width)
        .height(height)
        .borderRadius(2)
        .clip(true)
        .id(live ? this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, false)) : '')
        .grayscale(CloudAutoSync.isPlaceholder(book) ? BookshelfPage.SHELF_CASE_CLOUD_PAPER_GRAY : 0)
        .opacity(live && this.tileGroupHiddenCovers.length > 0 && this.tileGroupHiddenCovers.includes(book.bookUrl) ? 0 :
          (CloudAutoSync.isPlaceholder(book) ? BookshelfPage.SHELF_CASE_CLOUD_PAPER_ALPHA : 1))
        .onAppear(() => this.ensureShelfBookCoverCache(book))
      } else {
        Stack({ alignContent: Alignment.TopStart }) {
          this.coverView(book, width, height, ImageFit.Cover, false, live, live ? this.shelfCoverScope(pageKey, false) : '',
            0, -1, !live, true, false)
          if (!shade) {
            // 垫底那层不要明暗。
          } else if (this.shelfCaseHardcover(width, height, lying)) {
            this.shelfCaseHardSpineShade(width, height, lying)
          } else {
            this.shelfCaseSoftSpineShade(width, height, lying)
          }
          if (shade && !lying) {
            Column()
              .width(width)
              .height(height * 0.14)
              .position({ x: 0, y: height * 0.86 })
              .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#57000000', 1]] })
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width(width)
        .height(height)
        .borderRadius(2)
        .clip(true)
      }

      if (this.shelfCaseParchment() && this.shelfCaseRibbon(book) && !lying) {
        // 最近在读的那本：书脊上沿露出一截丝带书签。
        Column()
          .width(4)
          .height(16)
          .position({ x: Math.round(width * 0.62), y: 0 })
          .linearGradient({ angle: 90, colors: [['#7D1414', 0], ['#C8302A', 0.45], ['#8F1A17', 1]] })
          .shadow({ radius: 1.5, color: '#59000000', offsetX: 1, offsetY: 1 })
          .hitTestBehavior(HitTestMode.None)
      }
      this.shelfCaseTitleArt(book, width, height, lying)
    }
    .width(width)
    .height(height)
    .id(live ? this.shelfCaseSpineSnapId(book) : '')
  }

  @Builder
  shelfCaseSpineCrease(width: number, height: number, lying: boolean, at: number) {
    Row()
      .width(lying ? width : Math.max(1, width * 0.03))
      .height(lying ? Math.max(1, height * 0.03) : height)
      .position({ x: lying ? 0 : width * at, y: lying ? height * at : 0 })
      .linearGradient({ angle: lying ? 180 : 90, colors: [['#33FFFFFF', 0], ['#33FFFFFF', 0.45], ['#24000000', 0.55],
        ['#24000000', 1]] })
      .hitTestBehavior(HitTestMode.None)
  }

  /** 厚书按精装画（和抽出来的 3D 书同一个比例，见 ShelfBook3dStage.isHardcover）。平放时 height 是书厚、width 是书长。 */
  shelfCaseHardcover(width: number, height: number, lying: boolean): boolean {
    return lying ? ShelfBook3dStage.isHardcover(height / Math.max(1, width)) :
      ShelfBook3dStage.isHardcover(width / Math.max(1, height));
  }

  /**
   * 精装书脊：圆脊的明暗；两边靠书板处各一道书沟（暗线带一道亮边）；书头、书尾包边鼓起一点——一道亮弧、下面一道压线。
   * 平放时整套转 90°。
   */
  @Builder
  shelfCaseHardSpineShade(width: number, height: number, lying: boolean) {
    Column()
      .width(width)
      .height(height)
      .linearGradient({ angle: lying ? 180 : 90, colors: [['#99000000', 0], ['#2E000000', 0.07], ['#5CFFFFFF', 0.22],
        ['#14FFFFFF', 0.38], ['#00000000', 0.56], ['#38000000', 0.84], ['#9E000000', 1]] })
      .hitTestBehavior(HitTestMode.None)
    // 书架上每条书脊都有这一套，滑动时整行新建：直接写节点，不套 ForEach（每个 ForEach 还要多建一层并生成键）。
    this.shelfCaseSpineGroove(width, height, lying, 0.055)
    this.shelfCaseSpineGroove(width, height, lying, 0.925)
    this.shelfCaseSpineHeadcap(width, height, lying, 0)
    this.shelfCaseSpineHeadcap(width, height, lying, 1)
  }

  @Builder
  shelfCaseSpineGroove(width: number, height: number, lying: boolean, at: number) {
    Row()
      .width(lying ? width : Math.max(1.2, width * 0.04))
      .height(lying ? Math.max(1.2, height * 0.04) : height)
      .position({ x: lying ? 0 : width * at, y: lying ? height * at : 0 })
      .linearGradient({ angle: lying ? 180 : 90, colors: [['#4D000000', 0], ['#1F000000', 0.55], ['#29FFFFFF', 1]] })
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  shelfCaseSpineHeadcap(width: number, height: number, lying: boolean, end: number) {
    Column()
      .width(lying ? 5 : width)
      .height(lying ? height : 5)
      .position({ x: lying ? (end === 0 ? 0 : width - 5) : 0, y: lying ? 0 : (end === 0 ? 0 : height - 5) })
      .linearGradient({ angle: lying ? (end === 0 ? 90 : 270) : (end === 0 ? 180 : 0),
        colors: [['#47FFFFFF', 0], ['#14FFFFFF', 0.55], ['#38000000', 0.8], ['#00000000', 1]] })
      .hitTestBehavior(HitTestMode.None)
  }

  /** 平装书脊：平的，只在两侧折过去的地方暗下去；靠两侧各一道折痕（细亮线挨着细暗线）。 */
  @Builder
  shelfCaseSoftSpineShade(width: number, height: number, lying: boolean) {
    Column()
      .width(width)
      .height(height)
      .linearGradient({ angle: lying ? 180 : 90, colors: [['#85000000', 0], ['#2B000000', 0.06], ['#1FFFFFFF', 0.12],
        ['#0DFFFFFF', 0.5], ['#14000000', 0.88], ['#30000000', 0.94], ['#8A000000', 1]] })
      .hitTestBehavior(HitTestMode.None)
    this.shelfCaseSpineCrease(width, height, lying, 0.1)
    this.shelfCaseSpineCrease(width, height, lying, 0.87)
    // 书顶封皮切口一道细亮线。
    Column()
      .width(lying ? 1 : width)
      .height(lying ? height : 1)
      .position({ x: 0, y: 0 })
      .backgroundColor('#2EFFFFFF')
      .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 一本书的书脊：圆脊，封面整幅包上去（coverView 按 Cover 居中裁，开书、关书量的就是这块）。上面叠圆柱明暗、
   * 两道压槽和书脚暗角；书名写在题签式的纸签上（书架设置“书名签”可关）。书顶是平的，和抽出来的 3D 书一致。
   * 平放时书名横排。
   */
  @Builder
  shelfCaseSpine(book: Book, pageKey: string, width: number, height: number, lying: boolean, itemX: number = 0) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfCaseSpineLook(book, pageKey, width, height, lying, true)

      if (CloudAutoSync.isPlaceholder(book)) {
        this.shelfCaseCloudMark(book, lying ? width - 18 : (width - 12) / 2, lying ? (height - 12) / 2 : height - 16)
      }
      if (!lying && this.hasShelfBookUpdate(book) && this.shelfUnreadBadgeStyle === 'dot') {
        // 封面标识“未读样式”选红点：书脊顶上也只留一个红点。
        Column()
          .width(11)
          .height(11)
          .borderRadius(6)
          .backgroundColor('#D8452F')
          .border({ width: 1.5, color: '#FFFFFF' })
          .position({ x: '50%', y: -5 })
          .translate({ x: '-50%' })
          .shadow({ radius: 3, color: '#4D000000', offsetY: 1 })
      } else if (!lying && this.hasShelfBookUpdate(book)) {
        Text(book.totalChapterNum > 0 && book.getUnreadChapterNum() > 0 ? `${Math.min(99, book.getUnreadChapterNum())}` : '')
          .constraintSize({ minWidth: 15 })
          .height(15)
          .padding({ left: 4, right: 4 })
          .borderRadius(8)
          .backgroundColor('#D8452F')
          .fontColor('#FFFFFF')
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
          .position({ x: '50%', y: -7 })
          .translate({ x: '-50%' })
          .shadow({ radius: 3, color: '#4D000000', offsetY: 1 })
      }
      if (this.isBookMultiSelect) {
        this.shelfCaseSelectMark(this.isBookSelected(book.bookUrl), lying ? width - 40 : (width - 18) / 2,
          lying ? (height - 18) / 2 : height - 38)
      }
    }
    .width(width)
    .height(height)
    .borderRadius(2)
    .border({ width: this.isBookSelected(book.bookUrl) ? 2 : 0, color: this.accentColor() })
    .shadow({ radius: 7, color: this.shelfCaseCastColor(), offsetX: 4, offsetY: 2 })
    // 挪位时这本书的书脊正飞过来（tileGroupHiddenBooks）：整条先藏着，不然目的地先露出一条没有封面的空书脊。
    .opacity(this.isShelfBookDissolving(book.bookUrl) ||
      (this.tileGroupHiddenBooks.length > 0 && this.tileGroupHiddenBooks.includes(book.bookUrl)) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
    .hitTestBehavior(this.isShelfBookDissolving(book.bookUrl) ? HitTestMode.None : HitTestMode.Default)
    .accessibilityText(book.name)
    .onTouch((event: TouchEvent): void => this.onShelfCaseSpineTouch(event, book, lying, width, height))
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        // 长按拿起、接着拖到别处（见 beginShelfCaseDrag）；拿起后没拖就松手弹长按菜单。
        GestureGroup(GestureMode.Sequence,
          LongPressGesture({ repeat: false, duration: 380 })
            .onAction((event: GestureEvent) => this.beginShelfCaseDrag(`b:${book.bookUrl}`, pageKey, event)),
          PanGesture({ fingers: 1, direction: PanDirection.All, distance: 1 })
            .onActionUpdate((event: GestureEvent): void => this.moveShelfCaseDrag(event))
            .onActionEnd((): void => this.endShelfCaseDrag(false)))
          .onCancel((): void => this.endShelfCaseDrag(true)),
        TapGesture()
          .onAction((event: GestureEvent) => this.shelfCaseTapBook(book, event, true, lying, width, height, itemX))
      ),
      GestureMask.IgnoreInternal
    )
  }

  shelfCaseSpineSnapId(book: Book): string {
    return `shelf_case_spine_${this.shelfPageKey()}_${encodeURIComponent(book.bookUrl)}`;
  }

  /** 还在云端的书：书脊底部一个小云标（排队或下载中换成转圈），点书照常下载。 */
  @Builder
  shelfCaseCloudMark(book: Book, x: number, y: number) {
    Stack() {
      if (CloudDownloadQueue.position(this.cloudDownloadQueueRaw, `book:${book.bookUrl}`) >= 0) {
        LoadingProgress()
          .width(12)
          .height(12)
          .color('#FFFFFF')
      } else {
        SymbolGlyph($r('sys.symbol.cloud_and_arrow_down'))
          .fontSize(11)
          .fontColor(['#E6FFFFFF'])
      }
    }
    .width(12)
    .height(12)
    .position({ x: x, y: y })
    .hitTestBehavior(HitTestMode.None)
    .accessibilityText(`${book.name}在云端，${this.cloudBookStatus(book)}`)
  }

  @Builder
  shelfCaseSelectMark(selected: boolean, x: number, y: number) {
    Stack({ alignContent: Alignment.Center }) {
      if (selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(10)
          .fontColor(['#FFFFFF'])
      }
    }
    .width(18)
    .height(18)
    .borderRadius(9)
    .backgroundColor(selected ? this.buttonColor() : ThemeRuntime.glassPanelColor(this.appDarkMode))
    .border({ width: 1, color: selected ? this.buttonColor() : this.glassBorderColor() })
    .position({ x: x, y: y })
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 有声书：一张方封套（就是封面），右边露出半张带纹路的黑胶唱片，唱片心是这本书的封面，在听这本书时转。
   * 书名有三种放法（见 shelfCaseRecordTitle）：底条压在封套底边并带耳机标；侧标题签借书脊书名的画法竖在封套左侧，
   * “有声”角标让到右下；顶部标签是从封套上沿露出的一张纸签，画在封套后面。占位都不变。
   */
  @Builder
  shelfCaseRecord(book: Book, pageKey: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() {
        // 唱片心是这本书的封面，在听这本书时按 33⅓ 转转（见 ShelfRecordDisc）；书柜里的唱片小，唱片心放大到一半直径并带刻线，转起来看得出。
        ShelfRecordDisc({
          bookUrl: book.bookUrl, discSize: ShelfBookcaseLayout.REC_DISC, castRadius: 7,
          castColor: this.shelfCaseCastColor(), castOffsetX: 4, castOffsetY: 2,
          labelRatio: ShelfBookcaseLayout.REC_LABEL_RATIO, spinDuration: ShelfBookcaseLayout.REC_SPIN_MS, marked: true
        }) {
          this.coverView(book, Math.round(ShelfBookcaseLayout.REC_DISC * ShelfBookcaseLayout.REC_LABEL_RATIO),
            Math.round(ShelfBookcaseLayout.REC_DISC * ShelfBookcaseLayout.REC_LABEL_RATIO), ImageFit.Cover, false, false,
            '', 0, -1, false, true, false)
        }
      }
      .position({ x: ShelfBookcaseLayout.REC_WIDTH - ShelfBookcaseLayout.REC_DISC,
        y: ShelfBookcaseLayout.REC_SLEEVE - ShelfBookcaseLayout.REC_DISC - 4 })

      if (this.shelfCaseRecordTitle() === 'tab') {
        Row() {
          Text(this.shelfTileBookDisplayName(book))
            .fontSize(9)
            .fontWeight(FontWeight.Medium)
            .fontColor('#2A241C')
            .fontFamily(this.shelfCaseFontFamily())
            .letterSpacing(0.5)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .height(16)
        .constraintSize({ maxWidth: 70 })
        .padding({ left: 7, right: 7, bottom: 1 })
        .position({ x: 7, y: -14 })
        .borderRadius({ topLeft: 4, topRight: 4 })
        .linearGradient({ angle: 180, colors: [['#F9F4E7', 0], ['#EBE2CF', 1]] })
        .border({ width: 0.5, color: '#99503C23' })
        .shadow({ radius: 2.5, color: '#66000000', offsetY: -0.5 })
        .hitTestBehavior(HitTestMode.None)
      }

      Stack({ alignContent: Alignment.BottomStart }) {
        this.coverView(book, ShelfBookcaseLayout.REC_SLEEVE, ShelfBookcaseLayout.REC_SLEEVE, ImageFit.Cover, false, true,
          this.shelfCoverScope(pageKey, false), 2, -1, false, true, false)
        Column()
          .width(ShelfBookcaseLayout.REC_SLEEVE)
          .height(ShelfBookcaseLayout.REC_SLEEVE)
          .borderRadius(2)
          .linearGradient({ angle: 100, colors: [['#3DFFFFFF', 0], ['#00FFFFFF', 0.3], ['#00000000', 0.68],
            ['#42000000', 1]] })
          .hitTestBehavior(HitTestMode.None)
        if (this.shelfCaseRecordTitle() === 'bar') {
          Row({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.headphones'))
              .fontSize(9)
              .fontColor(['#FFFFFF'])
            Text(this.shelfTileBookDisplayName(book))
              .fontSize(9.5)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .fontFamily(this.shelfCaseFontFamily())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width(ShelfBookcaseLayout.REC_SLEEVE)
          .height(21)
          .padding({ left: 5, right: 6, top: 3 })
          .borderRadius({ bottomLeft: 2, bottomRight: 2 })
          .linearGradient({ angle: 180, colors: [['#0012100E', 0], ['#C712100E', 0.42], ['#D612100E', 1]] })
          .hitTestBehavior(HitTestMode.None)
        } else {
          if (this.shelfCaseRecordTitle() === 'slip') {
            // 借书脊书名的画法：当成封套左侧一条 24 宽的竖条来排。高度报得比封套高一截，题签能多排两个字，整体再往上提一点。
            Stack({ alignContent: Alignment.TopStart }) {
              shelfSpineTitle({
                title: this.shelfCaseSpineTitle(book), style: this.shelfCaseTitleStyle(), width: 24, height: 108,
                lying: false, look: this.shelfCaseLook(book), paper: false, fontFamily: this.shelfCaseFontFamily(),
                plain: true
              })
            }
            .width(24)
            .height(108)
            .position({ x: 6, y: -5 })
            .hitTestBehavior(HitTestMode.None)
          }
          Row() {
            Row({ space: 2 }) {
              SymbolGlyph($r('sys.symbol.headphones'))
                .fontSize(9)
                .fontColor(['#FFFFFF'])
              Text('有声')
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
            }
            .height(15)
            .padding({ left: 5, right: 6 })
            .borderRadius(8)
            .backgroundColor('#B812100E')
          }
          .width(ShelfBookcaseLayout.REC_SLEEVE)
          .padding({ left: 5, right: 5, bottom: 5 })
          .justifyContent(this.shelfCaseRecordTitle() === 'slip' ? FlexAlign.End : FlexAlign.Start)
          .hitTestBehavior(HitTestMode.None)
        }
      }
      .width(ShelfBookcaseLayout.REC_SLEEVE)
      .height(ShelfBookcaseLayout.REC_SLEEVE)
      .borderRadius(2)
      .border({ width: this.isBookSelected(book.bookUrl) ? 2 : 0, color: this.accentColor() })
      .shadow({ radius: 8, color: this.shelfCaseCastColor(), offsetX: 5, offsetY: 2 })
      if (this.isBookMultiSelect) {
        this.shelfCaseSelectMark(this.isBookSelected(book.bookUrl), 5, 5)
      }
    }
    .width(ShelfBookcaseLayout.REC_WIDTH)
    .height(ShelfBookcaseLayout.REC_SLEEVE)
    .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
    .hitTestBehavior(this.isShelfBookDissolving(book.bookUrl) ? HitTestMode.None : HitTestMode.Default)
    .accessibilityText(`${book.name}，有声书`)
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        GestureGroup(GestureMode.Sequence,
          LongPressGesture({ repeat: false, duration: 380 })
            .onAction((event: GestureEvent) => this.beginShelfCaseDrag(`b:${book.bookUrl}`, pageKey, event)),
          PanGesture({ fingers: 1, direction: PanDirection.All, distance: 1 })
            .onActionUpdate((event: GestureEvent): void => this.moveShelfCaseDrag(event))
            .onActionEnd((): void => this.endShelfCaseDrag(false)))
          .onCancel((): void => this.endShelfCaseDrag(true)),
        TapGesture()
          .onAction((event: GestureEvent) => this.shelfCaseTapBook(book, event))
      ),
      GestureMask.IgnoreInternal
    )
  }

  /** 书盒开窗里第 index 本小书脊的宽度：最多三本，均分窗宽。 */
  shelfCaseBoxMiniWidth(count: number): number {
    const shown = Math.max(1, Math.min(3, count));
    return (ShelfBookcaseLayout.BOX_WIDTH - 16 - 6 - (shown - 1)) / shown;
  }

  shelfCaseBoxMiniHeight(book: Book): number {
    return Math.round((ShelfBookcaseLayout.BOX_HEIGHT - 60) * (0.86 + (ShelfBookcaseLayout.hash(book.bookUrl) % 10) / 100));
  }

  shelfCaseFolderStyle(): string {
    return ShelfFolderLooks.normalizeStyle(this.bookshelfBookcaseFolderStyle);
  }

  /** 设置里开着“文件夹使用主题图片”，主题也带了这张图（自定义方案没有选“不用”）：盒面铺这张图，不用纯色。 */
  shelfCaseFolderTextured(): boolean {
    if (!this.bookshelfBookcaseFolderThemeImage) return false;
    const folder = this.activeThemeShelfFolder();
    return typeof folder !== 'string' || folder.length > 0;
  }

  /** 文件夹的一套用色：盒面铺主题图片时字压在暗底上，否则由主题强调色和书架底色调出来。 */
  shelfCaseFolderLook(): ShelfFolderLook {
    return ShelfFolderLooks.of(ThemeRuntime.accentColor(this.appDarkMode),
      ThemeRuntime.homeSurfaceColor(this.appDarkMode, this.bookshelfLayoutMode), this.appDarkMode,
      this.shelfCaseFolderTextured());
  }

  shelfCaseFolderCount(group: BookGroup, pageKey: string): number {
    return this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)).length;
  }

  /** 本数；正在检查更新时显示还在检查的本数。 */
  shelfCaseFolderCountText(group: BookGroup, pageKey: string): string {
    const checking = this.shelfRefreshActiveInGroup(group.groupId, pageKey);
    return checking > 0 ? `检查 ${checking}` : `${this.shelfCaseFolderCount(group, pageKey)} 本`;
  }

  shelfCaseFolderPreview(group: BookGroup, pageKey: string): Book[] {
    return this.getTileGroupPreviewBooks(group.groupId, this.shelfBooksForPage(pageKey)).slice(0, 3);
  }

  /** 函套题签上竖着写的分组名：最多六个字，多了末尾用省略号。 */
  shelfCaseFolderTagChars(name: string): string[] {
    const chars = Array.from((name || '').trim());
    return chars.length <= 6 ? chars : chars.slice(0, 5).concat(['…']);
  }

  /** 文件夹的盒面：主题的文件夹图片（按主题给的取景盖满，没有取景就居中裁满），或一块主题色；上面压一层左右明暗。 */
  @Builder
  shelfCaseFolderSurface(width: number, height: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfCaseFolderTextured()) {
        if (this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder())) {
          ThemeCroppedImage({ src: this.activeThemeShelfFolder(),
            crop: this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder()) as ThemeImageCrop })
        } else {
          Image(this.activeThemeShelfFolder())
            .width(width)
            .height(height)
            .objectFit(ImageFit.Cover)
            .draggable(false)
        }
      } else {
        Column()
          .width(width)
          .height(height)
          .backgroundColor(this.shelfCaseFolderLook().body)
      }
      Column()
        .width(width)
        .height(height)
        .linearGradient({ angle: 90, colors: [['#38000000', 0], ['#2EFFFFFF', 0.1], ['#08FFFFFF', 0.45],
          ['#0F000000', 0.8], ['#3D000000', 1]] })
        .hitTestBehavior(HitTestMode.None)
    }
    .width(width)
    .height(height)
  }

  /** 文件夹里露出来的一本小书脊：羊皮纸书封开着时是纸面，否则是封面加一层圆脊明暗。 */
  @Builder
  shelfCaseFolderMini(book: Book, width: number, height: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfCaseParchment()) {
        this.shelfCasePaperSpine(book, width, height, false)
      } else {
        this.coverView(book, width, height, ImageFit.Cover, false, false, '', 0, -1, false, true, false)
        Column()
          .width(width)
          .height(height)
          .linearGradient({ angle: 90, colors: [['#8F000000', 0], ['#4DFFFFFF', 0.22], ['#00000000', 0.56],
            ['#8F000000', 1]] })
      }
    }
    .width(width)
    .height(height)
    .borderRadius({ topLeft: 3, topRight: 3 })
    .clip(true)
  }

  /** 书盒：盒面上方是写组名的标签槽，中间开一扇窗，窗里立着组里前三本书的书脊，下面一枚本数。 */
  @Builder
  shelfCaseFolderWindow(group: BookGroup, pageKey: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfCaseFolderSurface(ShelfBookcaseLayout.BOX_WIDTH, ShelfBookcaseLayout.BOX_HEIGHT)
    }
    .width(ShelfBookcaseLayout.BOX_WIDTH)
    .height(ShelfBookcaseLayout.BOX_HEIGHT)
    .borderRadius({ topLeft: 4, topRight: 4, bottomLeft: 2, bottomRight: 2 })
    .clip(true)
    .shadow({ radius: 8, color: this.shelfCaseCastColor(), offsetX: 5, offsetY: 2 })
    Text(group.groupName)
      .width(ShelfBookcaseLayout.BOX_WIDTH - 14)
      .height(15)
      .position({ x: 7, y: 8 })
      .padding({ left: 3, right: 3 })
      .maxFontSize(8.5)
      .minFontSize(6)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.shelfCaseFolderLook().insideInk)
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .backgroundColor(this.shelfCaseFolderLook().inside)
      .borderRadius(3)
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.shelfCaseFolderPreview(group, pageKey), (book: Book, index: number) => {
        Stack() {
          this.shelfCaseFolderMini(book, this.shelfCaseBoxMiniWidth(3), this.shelfCaseBoxMiniHeight(book))
        }
        .position({ x: 3 + index * (this.shelfCaseBoxMiniWidth(3) + 1),
          y: ShelfBookcaseLayout.BOX_HEIGHT - 60 - this.shelfCaseBoxMiniHeight(book) })
      }, (book: Book) => book.bookUrl)
      Column()
        .width('100%')
        .height(9)
        .linearGradient({ angle: 180, colors: [['#6B000000', 0], ['#00000000', 1]] })
    }
    .width(ShelfBookcaseLayout.BOX_WIDTH - 16)
    .height(ShelfBookcaseLayout.BOX_HEIGHT - 60)
    .position({ x: 8, y: 30 })
    .borderRadius(5)
    .clip(true)
    .backgroundColor(this.shelfCaseFolderLook().inside)
    Row() {
      Row({ space: 2 }) {
        if (group.pinned) {
          SymbolGlyph($r('sys.symbol.pin'))
            .fontSize(8)
            .fontColor([this.shelfCaseFolderLook().accentInk])
        }
        Text(this.shelfCaseFolderCountText(group, pageKey))
          .fontSize(9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.shelfCaseFolderLook().accentInk)
          .maxLines(1)
      }
      .height(16)
      .padding({ left: 7, right: 7 })
      .borderRadius(8)
      .backgroundColor(this.shelfCaseFolderLook().accent)
    }
    .width(ShelfBookcaseLayout.BOX_WIDTH)
    .justifyContent(FlexAlign.Center)
    .position({ x: 0, y: ShelfBookcaseLayout.BOX_HEIGHT - 24 })
  }

  /** 函套：布面书匣，竖着的题签写分组名，右侧露出一截书口，小印章是本数。 */
  @Builder
  shelfCaseFolderSlipcase(group: BookGroup, pageKey: string) {
    // 侧面的书口：一道道纸页，两条线是书与书之间的缝。
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width(15)
        .height(ShelfBookcaseLayout.BOX_HEIGHT - 5)
        .linearGradient({ angle: 90, repeating: true, colors: [['#F4EEE0', 0], ['#F4EEE0', 0.08], ['#D9CFBB', 0.08],
          ['#D9CFBB', 0.133]] })
      Column()
        .width(15)
        .height(ShelfBookcaseLayout.BOX_HEIGHT - 5)
        .linearGradient({ angle: 90, colors: [['#73000000', 0], ['#00000000', 0.35]] })
      Row().width(15).height(2).backgroundColor('#47000000').position({ x: 0, y: 38 })
      Row().width(15).height(2).backgroundColor('#47000000').position({ x: 0, y: 81 })
    }
    .width(15)
    .height(ShelfBookcaseLayout.BOX_HEIGHT - 5)
    .position({ x: ShelfBookcaseLayout.BOX_WIDTH - 15, y: 5 })
    .borderRadius({ topRight: 2, bottomRight: 1 })
    .clip(true)
    .opacity(this.appDarkMode ? 0.88 : 1)
    .shadow({ radius: 6, color: this.shelfCaseCastColor(), offsetX: 4, offsetY: 2 })
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfCaseFolderSurface(51, ShelfBookcaseLayout.BOX_HEIGHT)
      Row().width(43).height(1).backgroundColor(this.shelfCaseFolderLook().ink).opacity(0.28).position({ x: 4, y: 6 })
      Row().width(43).height(1).backgroundColor(this.shelfCaseFolderLook().ink).opacity(0.28)
        .position({ x: 4, y: ShelfBookcaseLayout.BOX_HEIGHT - 7 })
      Column() {
        ForEach(this.shelfCaseFolderTagChars(group.groupName), (char: string) => {
          Text(char)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor('#2A241C')
            .lineHeight(12.5)
            .fontFamily(this.shelfCaseFontFamily())
        }, (char: string, index: number) => `${index}_${char}`)
      }
      .width(17)
      .padding({ top: 5, bottom: 4 })
      .position({ x: 9, y: 12 })
      .linearGradient({ angle: 180, colors: [['#F9F4E7', 0], ['#EBE2CF', 1]] })
      .border({ width: 0.8, color: this.shelfCaseFolderLook().accent })
      .borderRadius(1)
      .shadow({ radius: 2.5, color: '#66000000', offsetY: 1 })
      if (group.pinned) {
        SymbolGlyph($r('sys.symbol.pin'))
          .fontSize(8)
          .fontColor([this.shelfCaseFolderLook().ink])
          .position({ x: 36, y: 12 })
      }
      Text(this.shelfRefreshActiveInGroup(group.groupId, pageKey) > 0 ?
        `${this.shelfRefreshActiveInGroup(group.groupId, pageKey)}` : `${this.shelfCaseFolderCount(group, pageKey)}`)
        .constraintSize({ minWidth: 14 })
        .height(14)
        .padding({ left: 2, right: 2 })
        .fontSize(8.5)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.shelfCaseFolderLook().accentInk)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .borderRadius(3)
        .backgroundColor(this.shelfCaseFolderLook().accent)
        .position({ x: 30, y: ShelfBookcaseLayout.BOX_HEIGHT - 25 })
    }
    .width(51)
    .height(ShelfBookcaseLayout.BOX_HEIGHT)
    .borderRadius({ topLeft: 3, topRight: 1, bottomLeft: 2, bottomRight: 1 })
    .clip(true)
    .shadow({ radius: 6, color: this.shelfCaseCastColor(), offsetX: 3, offsetY: 2 })
  }

  /** 杂志盒正面的轮廓：左低右高的斜口（px）。 */
  shelfCaseFileboxFront(): string {
    const unit = this.getUIContext().vp2px(1);
    const width = ShelfBookcaseLayout.BOX_WIDTH * unit;
    const height = ShelfBookcaseLayout.BOX_HEIGHT * unit;
    return `M0 ${56 * unit} L${width} ${22 * unit} L${width} ${height} L0 ${height} Z`;
  }

  /** 杂志盒：斜口的文件盒，组里前三本书从上面露出来，正面插着写分组名的标签。 */
  @Builder
  shelfCaseFolderFilebox(group: BookGroup, pageKey: string) {
    ForEach(this.shelfCaseFolderPreview(group, pageKey), (book: Book, index: number) => {
      Stack() {
        this.shelfCaseFolderMini(book, 17, 116 - ShelfBookcaseLayout.hash(book.bookUrl) % 9 - index * 7)
      }
      .position({ x: 5 + index * 18,
        y: ShelfBookcaseLayout.BOX_HEIGHT - (116 - ShelfBookcaseLayout.hash(book.bookUrl) % 9 - index * 7) })
    }, (book: Book) => book.bookUrl)
    // 盒子的投影单画：正面那块按斜口裁过，裁过的节点投不出影子。
    Row()
      .width(ShelfBookcaseLayout.BOX_WIDTH - 6)
      .height(ShelfBookcaseLayout.BOX_HEIGHT - 60)
      .position({ x: 3, y: 58 })
      .backgroundColor(this.shelfCaseFolderLook().shade)
      .shadow({ radius: 8, color: this.shelfCaseCastColor(), offsetX: 5, offsetY: 2 })
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfCaseFolderSurface(ShelfBookcaseLayout.BOX_WIDTH, ShelfBookcaseLayout.BOX_HEIGHT)
    }
    .width(ShelfBookcaseLayout.BOX_WIDTH)
    .height(ShelfBookcaseLayout.BOX_HEIGHT)
    .clipShape(new PathShape({ commands: this.shelfCaseFileboxFront() }))
    // 斜口上沿的一道亮边。
    Row()
      .width(72.7)
      .height(1.2)
      .backgroundColor('#66FFFFFF')
      .position({ x: 0, y: 56 })
      .rotate({ angle: -28.4, centerX: 0, centerY: '50%' })
      .hitTestBehavior(HitTestMode.None)
    Text(group.groupName)
      .width(ShelfBookcaseLayout.BOX_WIDTH - 18)
      .height(19)
      .position({ x: 9, y: 66 })
      .padding({ left: 2, right: 2 })
      // 标签只有四个字宽：名字长就缩小字号放全，缩到最小还放不下才省略。
      .maxFontSize(9)
      .minFontSize(6)
      .fontWeight(FontWeight.Medium)
      .fontColor('#2A241C')
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .linearGradient({ angle: 180, colors: [['#F9F4E7', 0], ['#EBE2CF', 1]] })
      .border({ width: 1.2, color: this.shelfCaseFolderLook().shade })
      .borderRadius(2)
      .shadow({ radius: 2, color: '#59000000', offsetY: 1 })
    Row()
      .width(14)
      .height(14)
      .borderRadius(7)
      .backgroundColor(this.shelfCaseFolderLook().inside)
      .border({ width: 0.5, color: '#40FFFFFF' })
      .position({ x: 12, y: ShelfBookcaseLayout.BOX_HEIGHT - 26 })
    Row({ space: 2 }) {
      if (group.pinned) {
        SymbolGlyph($r('sys.symbol.pin'))
          .fontSize(8)
          .fontColor([this.shelfCaseFolderLook().ink])
      }
      Text(this.shelfCaseFolderCountText(group, pageKey))
        .fontSize(9)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.shelfCaseFolderLook().ink)
        .maxLines(1)
    }
    .width(ShelfBookcaseLayout.BOX_WIDTH - 36)
    .justifyContent(FlexAlign.End)
    .position({ x: 28, y: ShelfBookcaseLayout.BOX_HEIGHT - 25 })
    .opacity(0.9)
  }

  /** 束带里第 index 本书的宽、高、左边位置。 */
  shelfCaseBandWidth(index: number): number {
    return index === 0 ? 20 : (index === 1 ? 21 : 19);
  }

  shelfCaseBandHeight(index: number): number {
    return index === 0 ? 118 : (index === 1 ? 126 : 110);
  }

  shelfCaseBandLeft(index: number): number {
    return index === 0 ? 0 : (index === 1 ? 21 : 43);
  }

  /** 束带里 count 本书立在一起有多宽。 */
  shelfCaseBandSpan(count: number): number {
    const last = Math.max(0, Math.min(3, count) - 1);
    return this.shelfCaseBandLeft(last) + this.shelfCaseBandWidth(last);
  }

  /** 束带在一层里占的宽度：三本时和别的样式一样宽，少于三本按书收窄，左右各留 1。 */
  shelfCaseBandSlot(count: number): number {
    return count >= 3 || count <= 0 ? ShelfBookcaseLayout.BOX_WIDTH : this.shelfCaseBandSpan(count) + 2;
  }

  /** 带子比书两边各宽 3，居中；只有一本时放宽到 40，写得下两三个字。 */
  shelfCaseBandStrap(count: number): number {
    return Math.max(this.shelfCaseBandSpan(count) + 6, 40);
  }

  /**
   * 束带：不要盒子，组里前三本书立在一起，用一条带子捆住，带子上写分组名，右上角是本数。
   * 书居中放在占位里，带子和本数按露出的本数定宽、定位置，书少时不往外支出一截。
   */
  @Builder
  shelfCaseFolderBand(group: BookGroup, pageKey: string, slot: number) {
    ForEach(this.shelfCaseFolderPreview(group, pageKey), (book: Book, index: number) => {
      Stack() {
        this.shelfCaseFolderMini(book, this.shelfCaseBandWidth(index), this.shelfCaseBandHeight(index))
      }
      .position({ x: (slot - this.shelfCaseBandSpan(this.shelfCaseFolderPreview(group, pageKey).length)) / 2 +
        this.shelfCaseBandLeft(index), y: ShelfBookcaseLayout.BOX_HEIGHT - this.shelfCaseBandHeight(index) })
      .shadow({ radius: 6, color: this.shelfCaseCastColor(), offsetX: 4, offsetY: 2 })
    }, (book: Book) => book.bookUrl)
    Stack({ alignContent: Alignment.Center }) {
      if (this.shelfCaseFolderTextured()) {
        this.shelfCaseFolderSurface(this.shelfCaseBandStrap(this.shelfCaseFolderPreview(group, pageKey).length), 22)
        Column().width('100%').height('100%').backgroundColor('#59000000')
      } else {
        Column().width('100%').height('100%').backgroundColor(this.shelfCaseFolderLook().accent)
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({ angle: 180, colors: [['#38FFFFFF', 0], ['#00FFFFFF', 0.3], ['#2E000000', 1]] })
      }
      Text(group.groupName)
        .width(this.shelfCaseBandStrap(this.shelfCaseFolderPreview(group, pageKey).length) - 8)
        .fontSize(9.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.shelfCaseFolderTextured() ? '#FFFFFF' : this.shelfCaseFolderLook().accentInk)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(this.shelfCaseBandStrap(this.shelfCaseFolderPreview(group, pageKey).length))
    .height(22)
    .position({ x: (slot - this.shelfCaseBandStrap(this.shelfCaseFolderPreview(group, pageKey).length)) / 2, y: 62 })
    .borderRadius(2)
    .clip(true)
    .shadow({ radius: 4, color: '#59000000', offsetY: 2 })
    Row({ space: 2 }) {
      if (group.pinned) {
        SymbolGlyph($r('sys.symbol.pin'))
          .fontSize(8)
          .fontColor([this.shelfCaseFolderLook().accentInk])
      }
      Text(this.shelfRefreshActiveInGroup(group.groupId, pageKey) > 0 ?
        `${this.shelfRefreshActiveInGroup(group.groupId, pageKey)}` : `${this.shelfCaseFolderCount(group, pageKey)}`)
        .fontSize(9)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.shelfCaseFolderLook().accentInk)
        .maxLines(1)
    }
    .constraintSize({ minWidth: 16 })
    .height(16)
    .padding({ left: 4, right: 4 })
    .justifyContent(FlexAlign.Center)
    .borderRadius(8)
    .backgroundColor(this.shelfCaseFolderLook().accent)
    .shadow({ radius: 3, color: '#59000000', offsetY: 1 })
    // 本数贴在最后一本书的右上角。
    .position({ x: (slot + this.shelfCaseBandSpan(this.shelfCaseFolderPreview(group, pageKey).length)) / 2 - 14, y: -6 })
  }

  /**
   * 书柜里的文件夹（分组）：四种样式按书架设置“文件夹样式”选——书盒、函套、杂志盒、束带，占的位置一样大。
   * 盒面优先铺主题的文件夹图片，没有就按主题色取色（见 shelfCaseFolderLook）。点开、长按与平铺的文件夹相同。
   */
  @Builder
  shelfCaseBox(group: BookGroup, pageKey: string, slot: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfCaseFolderStyle() === 'window') {
        this.shelfCaseFolderWindow(group, pageKey)
      } else if (this.shelfCaseFolderStyle() === 'slipcase') {
        this.shelfCaseFolderSlipcase(group, pageKey)
      } else if (this.shelfCaseFolderStyle() === 'band') {
        this.shelfCaseFolderBand(group, pageKey, slot)
      } else {
        this.shelfCaseFolderFilebox(group, pageKey)
      }
      if (this.isBookMultiSelect) {
        this.shelfFolderSelectMark(group, pageKey)
      }
    }
    .width(slot)
    .height(ShelfBookcaseLayout.BOX_HEIGHT)
    .id(this.tileGroupElementId(group.groupId, pageKey))
    .opacity(this.isShelfGroupDissolving(group.groupId) ? 0 : 1)
    .scale({ x: this.isShelfGroupDissolving(group.groupId) ? 0.9 : 1, y: this.isShelfGroupDissolving(group.groupId) ? 0.9 : 1 })
    .blur(this.isShelfGroupDissolving(group.groupId) ? 16 : 0)
    .hitTestBehavior(this.isShelfGroupDissolving(group.groupId) ? HitTestMode.None : HitTestMode.Default)
    .accessibilityText(`${group.groupName}，共 ${this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)).length} 本`)
    .gesture(GestureGroup(GestureMode.Sequence,
      LongPressGesture({ repeat: false, duration: 380 })
        .onAction((event: GestureEvent) => this.beginShelfCaseDrag(`g:${group.groupId}`, pageKey, event)),
      PanGesture({ fingers: 1, direction: PanDirection.All, distance: 1 })
        .onActionUpdate((event: GestureEvent): void => this.moveShelfCaseDrag(event))
        .onActionEnd((): void => this.endShelfCaseDrag(false)))
      .onCancel((): void => this.endShelfCaseDrag(true)))
    .onClick((event: ClickEvent) => {
      if (Date.now() - this.shelfCaseMenuAt < 600 || this.shelfCaseDragPiece) return;
      this.openTileGroupPage(group.groupId, pageKey, event.windowX, event.windowY);
    })
  }

  @Builder
  shelfTileExpandedBook(book: Book, pageKey: string) {
    Column({ space: AppSpacing.XS }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Row({ space: AppSpacing.XXS }) {
          Stack({ alignContent: Alignment.TopStart }) {
            this.coverView(book, '100%', '100%', ImageFit.Fill, true, true, this.shelfCoverScope(pageKey, false))
          }
          .layoutWeight(1)
          .height('100%')
          .borderRadius({ topLeft: 7, bottomLeft: 7 })
          .clip(true)

          Column() {
            this.shelfLastReadLeaf(book)
          }
          .layoutWeight(1)
          .height('100%')
          .padding({ left: 7, right: 7, top: 7, bottom: AppSpacing.SM })
          .backgroundColor(this.shelfTilePageColor())
          .borderRadius({ topRight: 7, bottomRight: 7 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        // 描边与投影跟“显示书籍边框”走，和下面格子里的书一致。
        .border({ width: this.bookshelfTileCoverFrame ? ThemeRuntime.glassBorderWidth() : 0, color: this.glassBorderColor() })
        .borderRadius(7)
        .shadow(this.shelfTileFrameShadow())
        .clip(true)

        if (this.isBookMultiSelect) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.isBookSelected(book.bookUrl)) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(12)
                .fontColor(['#FFFFFF'])
            }
          }
          .width(22)
          .height(22)
          .backgroundColor(this.isBookSelected(book.bookUrl) ? this.buttonColor() :
            ThemeRuntime.glassPanelColor(this.appDarkMode))
          .border({ width: 1, color: this.isBookSelected(book.bookUrl) ? this.buttonColor() : this.glassBorderColor() })
          .borderRadius(11)
          .margin({ left: AppSpacing.SM, top: AppSpacing.SM })
        }
      }
      .width('100%')
      .aspectRatio(this.shelfTileExpandedCoverAspectRatio())
      .border({ width: this.isBookSelected(book.bookUrl) ? 2 : 0, color: this.accentColor() })
      .borderRadius(7)

      Row({ space: AppSpacing.XS }) {
        Text(this.shelfTileBookDisplayName(book))
          .fontSize(AppFontSize.CAPTION)
          .lineHeight(18)
          .height(36)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .textShadow(this.shelfTextHalo())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)
          .layoutWeight(1)
      }
      .width('100%')
      .height(36)
      .alignItems(VerticalAlign.Center)

      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.checkmark_circle'))
          .fontSize(13)
          .fontColor([this.subTextColor()])
        Text(this.bookshelfShowProgressBar ? this.getReadProgressPercentText(book) : this.getShelfProgressText(book))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .textShadow(this.shelfTextHalo())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(18)
      .alignItems(VerticalAlign.Bottom)

      if (this.bookshelfShowProgressBar) {
        Progress({ value: this.getReadProgressValue(book), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(3)
          .color(this.readLineFill())
          .backgroundColor(this.readLineRest())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
    .hitTestBehavior(this.isShelfBookDissolving(book.bookUrl) ? HitTestMode.None : HitTestMode.Default)
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false })
          .onAction((event: GestureEvent) => {
            if (!this.isBookMultiSelect) {
              this.showBookActions(book, event);
            }
          }),
        TapGesture()
          .onAction((event: GestureEvent) => {
            if (this.consumeShelfSwipeClick()) {
              return;
            }
            if (this.isBookMultiSelect) {
              this.toggleSelectedBook(book.bookUrl);
              return;
            }
            const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
            this.openShelfBook(book, finger ? finger.globalX : this.contextViewportWidth / 2,
              finger ? finger.globalY : this.contextViewportHeight / 2);
          })
      ),
      GestureMask.IgnoreInternal
    )
  }

  // “大”样式的中央卡片；外层轮播统一处理横滑、点击和长按。
  // 卡片高度跟着封面定死，书名两行、作者、章节和进度条刚好放满（行高大的主题字体也放得下），再加一行会挤掉进度条。
  @Builder
  shelfTileLatestCard(book: Book, pageKey: string) {
    Row({ space: AppSpacing.LG }) {
      Column() {
        Text(this.shelfTileBookDisplayName(book))
          .width('100%')
          .fontSize(AppFontSize.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)

        if ((book.author || '').trim()) {
          Text((book.author || '').trim())
            .width('100%')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: AppSpacing.XS })
        }

        Blank()
          .layoutWeight(1)

        Text(this.shelfLatestCardChapterText(book))
          .width('100%')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ bottom: AppSpacing.SM })

        Progress({ value: this.getReadProgressValue(book), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(4)
          .color(this.readLineFill())
          .backgroundColor(this.readLineRest())
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ top: AppSpacing.XS, bottom: AppSpacing.XS })
      .alignItems(HorizontalAlign.Start)

      Stack({ alignContent: Alignment.TopStart }) {
        this.coverView(book, '100%', '100%', ImageFit.Cover, false, true, this.shelfCoverScope(pageKey, true),
          8, -1, false, this.bookshelfTileCoverFrame)
      }
      .height('100%')
      .aspectRatio(0.735)
      .borderRadius(6)
      .clip(true)
      // 关掉“显示书籍边框”时封面不描边、不垫底色，和下面格子里的封面一致。
      .border({ width: this.bookshelfTileCoverFrame ? ThemeRuntime.glassBorderWidth() : 0, color: this.glassBorderColor() })
    }
    .width('100%')
    .height('100%')
    .padding(AppSpacing.XL)
    .backgroundColor(this.glassCardColor())
    .borderRadius(ThemeRuntime.cardRadius())
    // 卡片外侧描边也跟“显示书籍边框”走；卡片底色和投影保留，卡片仍是一块整体。
    .border({ width: this.bookshelfTileCoverFrame ? ThemeRuntime.glassBorderWidth() : 0, color: this.glassBorderColor() })
    .shadow({ radius: ThemeRuntime.glassShadowRadius(), color: this.glassShadowColor(),
      offsetX: ThemeRuntime.glassShadowOffsetX(), offsetY: ThemeRuntime.glassShadowOffsetY() })
    .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
  }

  shelfTileColumnWidth(): number {
    const columnCount = this.shelfTileColumnCount();
    const columnGap = this.shelfTileColumnGap();
    const contentWidth = BookTileLayout.contentWidth(this.shelfTileViewportWidth);
    return Math.max(1, (contentWidth - columnGap * (columnCount - 1)) / columnCount);
  }

  shelfTileLatestCardHeight(): number {
    // 封面约占一列宽度的七成，卡片高度随之换算，宽屏多列时也不会被拉得过高。
    return Math.round(this.shelfTileColumnWidth() * 0.7 / 0.735) + AppSpacing.XL * 2;
  }

  openRecentCarouselBook(book: Book, event: GestureEvent): void {
    if (this.consumeShelfSwipeClick()) return;
    const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    // 书柜里点大书：架上抽出着的书放回去。
    if (this.isBookcaseLayout()) this.putBackShelfCaseBook();
    this.openShelfBook(book, finger ? finger.globalX : this.contextViewportWidth / 2,
      finger ? finger.globalY : this.contextViewportHeight / 2, this.isBookcaseLayout());
  }

  shelfCompanionReadingBookName(pageKey: string): string {
    const latest = this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey));
    return latest.length > 0 ? latest[0].name : '';
  }

  shelfCompanionGreetingLines(pageKey: string): string[] {
    const now = new Date();
    if (this.bookshelfGreetingMode !== 'custom') return ShelfGreetingTemplate.defaultLines(now.getHours());
    const values = new ShelfGreetingValues();
    values.hour = now.getHours();
    values.minute = now.getMinutes();
    values.date = now;
    values.nickname = this.accountDisplayName;
    values.todayReadMs = this.shelfTodayReadMs;
    values.readingBookName = this.shelfCompanionReadingBookName(pageKey);
    return ShelfGreetingTemplate.slotLines(this.shelfGreetingSlots(), values);
  }

  /** 自定义问候语的时段列表；这一帧里两行文字各取一次，设置没变就不重复解析。 */
  shelfGreetingSlots(): ShelfGreetingSlot[] {
    const key = `${this.bookshelfGreetingSlots}\u0000${this.bookshelfGreetingTitle}\u0000${this.bookshelfGreetingSubtitle}`;
    if (key !== this.greetingSlotsCacheKey) {
      this.greetingSlotsCacheKey = key;
      this.greetingSlotsCache = ShelfGreetingTemplate.parseSlots(
        this.bookshelfGreetingSlots, this.bookshelfGreetingTitle, this.bookshelfGreetingSubtitle);
    }
    return this.greetingSlotsCache;
  }

  private static greetingScroll(offset: number): number {
    return Math.round(Math.max(0, Math.min(offset, CollapsingHeader.DISTANCE + CollapsingHeader.TUCK_FADE_DISTANCE)));
  }

  /** 顶部磨砂关着时，问候语滑到标题行后面就淡出，免得和标题的字叠在一起；开着时有毛玻璃挡住，不用淡。 */
  shelfGreetingOpacity(pageKey: string): number {
    // shelfGreetingScroll 只用来在滚动时触发刷新；位置取这一页自己记的，左右切页、列表重建后也对得上。
    if (this.headerFrosted || this.shelfGreetingScroll < 0) return 1;
    // 只留菜单按钮时标题行没有字，当成已经收起。
    return CollapsingHeader.tuckedOpacity(this.shelfCategoryPages.get(pageKey)?.tileOffset ?? 0,
      this.shelfSoloMenuMode() ? CollapsingHeader.DISTANCE : this.shelfHeaderCollapseValue());
  }

  /** 长按问候语直接改文案，不用进书架设置。 */
  @Builder
  shelfCompanionGreeting(pageKey: string) {
    Column({ space: AppSpacing.XS }) {
      Text(this.shelfCompanionGreetingLines(pageKey)[0])
        .fontSize(AppFontSize.HEADLINE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.accentColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.shelfCompanionGreetingLines(pageKey)[1]) {
        Text(this.shelfCompanionGreetingLines(pageKey)[1])
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.XS, bottom: AppSpacing.SM })
    .opacity(this.shelfGreetingOpacity(pageKey))
    .gesture(LongPressGesture().onAction(() => this.openGreetingEditor(pageKey)))
  }

  openGreetingEditor(pageKey: string): void {
    if (this.isBookMultiSelect) return;
    const draft = ShelfGreetingTemplate.defaultDraft(new Date().getHours());
    const slots = ShelfGreetingTemplate.serializeSlots(this.bookshelfGreetingMode === 'custom' ?
      this.shelfGreetingSlots() : [new ShelfGreetingSlot(0, draft[0], draft[1])]);
    const readingBookName = this.shelfCompanionReadingBookName(pageKey);
    this.greetingEditorDialogSession.open(this.getUIContext(), (): void => {
      this.greetingEditorDialogContent(slots, readingBookName);
    }, {
      // 写到一半误触蒙层或返回键不能丢稿，只能点取消或保存关闭。
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示问候语编辑弹窗失败:'
    });
  }

  @Builder
  greetingEditorDialogContent(slots: string, readingBookName: string) {
    ShelfGreetingEditor({
      appDarkMode: this.appDarkMode,
      initialSlots: slots,
      nickname: this.accountDisplayName,
      todayReadMs: this.shelfTodayReadMs,
      readingBookName: readingBookName,
      onSave: (nextSlots: string, nextTitle: string, nextSubtitle: string): void =>
        this.saveGreeting('custom', nextTitle, nextSubtitle, nextSlots),
      onSaveDefault: (): void => this.saveGreeting('time', '', '', ''),
      onCancel: (): void => this.greetingEditorDialogSession.close(this.getUIContext())
    })
  }

  saveGreeting(mode: string, title: string, subtitle: string, slots: string): void {
    this.greetingEditorDialogSession.close(this.getUIContext());
    BookshelfDisplaySettingsStore.saveGreeting(getContext(this), mode, title, subtitle, slots).catch((e: Error) => {
      console.warn('保存问候语失败:', e);
      HdsFeedback.showToast('问候语保存失败');
    });
  }

  openSectionTitleEditor(): void {
    if (this.isBookMultiSelect) return;
    const title = this.bookshelfCompanionSectionTitle;
    this.sectionTitleEditorDialogSession.open(this.getUIContext(), (): void => {
      this.sectionTitleEditorDialogContent(title);
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示书架标题编辑弹窗失败:'
    });
  }

  @Builder
  sectionTitleEditorDialogContent(title: string) {
    ShelfSectionTitleEditor({
      appDarkMode: this.appDarkMode,
      initialTitle: title,
      onSave: (nextTitle: string): void => {
        this.sectionTitleEditorDialogSession.close(this.getUIContext());
        BookshelfDisplaySettingsStore.saveCompanionSectionTitle(getContext(this), nextTitle).catch((e: Error) => {
          console.warn('保存书架标题失败:', e);
          HdsFeedback.showToast('书架标题保存失败');
        });
      },
      onCancel: (): void => this.sectionTitleEditorDialogSession.close(this.getUIContext())
    })
  }

  /** 陪伴布局的继续阅读卡片，和书柜顶上的大书（书更大一点，下面紧跟着分类栏，少留些空）。 */
  shelfCompanionHeroHeight(): number {
    return this.isBookcaseLayout() ? 226 : 228;
  }

  /** 卡片底部多留出底板与投影的位置，轮播槽位按圆角裁切，投影不能贴边。 */
  shelfCompanionCoverHeight(): number {
    if (this.isBookcaseLayout()) return 200;
    return this.shelfCompanionHeroHeight() - AppSpacing.XS - AppSpacing.XXL * 2 + AppSpacing.XS;
  }

  shelfCompanionCoverWidth(): number {
    return Math.round(this.shelfCompanionCoverHeight() * 0.735);
  }

  shelfCompanionReadTimeText(book: Book): string {
    const readTime = this.getBookReadTime(book);
    if (readTime <= 0) return '';
    const date = new Date(readTime);
    const now = new Date();
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    const clock = `${pad(date.getHours())}:${pad(date.getMinutes())}`;
    if (date.toDateString() === now.toDateString()) return `今天 ${clock}`;
    const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    if (date.toDateString() === yesterday.toDateString()) return `昨天 ${clock}`;
    return `${date.getMonth() + 1}月${date.getDate()}日 ${clock}`;
  }

  /**
   * “当前章/总章数 · 章节名”，如“11/1234 · 第11章 夜雨”。章节名多半自带“第N章”，序号只用分数形式给出；
   * 总章数未知时只放章节名，PDF 与未开始读的书沿用原来的说法。
   */
  shelfCompanionChapterText(book: Book): string {
    const title = this.getReadChapterText(book);
    if (LocalBookService.isPdfBook(book) || !title) return this.getLastReadChapterText(book);
    if (!this.hasKnownReadProgressTotal(book)) return title;
    return `${book.durChapterIndex + 1}/${book.totalChapterNum} · ${title}`;
  }

  shelfCompanionNoteRefreshKey(books: Book[]): string {
    return this.getLatestReadTileBooks(books)
      .map((book: Book): string => `${book.bookUrl}:${this.getBookReadTime(book)}`).join('|');
  }

  /**
   * 书页条纹按像素宽度换算成渐变比例，三种纸色交替，重复铺满整个书页侧面。
   * 平放的书正对着书口，等宽的条纹太像栅格，换成一组疏密不匀的。
   */
  shelfHardcoverPageStripes(width: number, uneven: boolean = false): Array<[ResourceColor, number]> {
    const unit = 1 / Math.max(1, width);
    const colors = this.appDarkMode ? ['#D2C9B9', '#A99D88', '#C3B8A5'] : ['#F6EFE2', '#D9CDB7', '#EFE6D5'];
    if (uneven) {
      return [[colors[0], 0], [colors[0], unit * 1.2], [colors[1], unit * 1.2], [colors[1], unit * 1.6],
        [colors[2], unit * 1.6], [colors[2], unit * 3], [colors[1], unit * 3], [colors[1], unit * 3.3],
        [colors[0], unit * 3.3], [colors[0], unit * 4.3], [colors[2], unit * 4.3], [colors[2], unit * 5.2],
        [colors[1], unit * 5.2], [colors[1], unit * 5.5]];
    }
    return [[colors[0], 0], [colors[0], unit], [colors[1], unit], [colors[1], unit * 1.6],
      [colors[2], unit * 1.6], [colors[2], unit * 2.4]];
  }

  /** 书脊阴影宽度与压槽宽度按封面宽度缩放，网格里的小书与继续阅读的大书比例一致。 */
  shelfHardcoverSpineWidth(coverWidth: number): number {
    return Math.max(6, Math.round(coverWidth * 0.11));
  }

  shelfHardcoverHingeWidth(coverWidth: number): number {
    return Math.max(2, Math.round(coverWidth * 0.03));
  }

  /**
   * 封面面板上的打光：斜向明暗、高光带、书脊阴影、压槽与顶边亮线，盖在封面图或分组拼图上面。
   * 关闭“封面阴影”时去掉斜向明暗与高光带，封面颜色接近原图；书脊与压槽保留，仍看得出是精装书。
   */
  @Builder
  shelfHardcoverCoverLight(coverWidth: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shelfHardcoverShaded()) {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 118,
            colors: [['#3DFFFFFF', 0], ['#00FFFFFF', 0.34], ['#00000000', 0.6], ['#42000000', 1]]
          })
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 104,
            colors: [['#00FFFFFF', 0.4], ['#1FFFFFFF', 0.47], ['#00FFFFFF', 0.54]]
          })
      }
      Column()
        .width(this.shelfHardcoverSpineWidth(coverWidth))
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#80000000', 0], ['#2E000000', 0.35], ['#29FFFFFF', 0.7], ['#00000000', 1]]
        })
      Column()
        .width(this.shelfHardcoverHingeWidth(coverWidth))
        .height('100%')
        .position({ x: this.shelfHardcoverSpineWidth(coverWidth), y: 0 })
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#61000000', 0], ['#33FFFFFF', 0.6], ['#00000000', 1]]
        })
      Column()
        .width('100%')
        .height(1)
        .backgroundColor('#38FFFFFF')
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  /** 立体书要不要打光和投影：陪伴布局看“封面阴影”，书柜顶上的大书一直有。 */
  shelfHardcoverShaded(): boolean {
    return this.bookshelfCompanionCoverShadow || this.isBookcaseLayout();
  }

  /** 封面面板的落地投影：大而淡，按封面宽度缩放。关闭“封面阴影”时不投影。 */
  shelfHardcoverCoverShadow(coverWidth: number): ShadowOptions {
    if (!this.shelfHardcoverShaded()) return { radius: 0, color: Color.Transparent };
    return {
      radius: Math.round(coverWidth * 0.19), color: this.appDarkMode ? '#99000000' : '#5250341A',
      offsetX: Math.round(coverWidth * 0.085), offsetY: Math.round(coverWidth * 0.115)
    };
  }

  /** 书口贴着书底的接触投影。关闭“封面阴影”时不投影。 */
  shelfHardcoverSideShadow(): ShadowOptions {
    if (!this.shelfHardcoverShaded()) return { radius: 0, color: Color.Transparent };
    return { radius: 6, color: '#47000000', offsetX: 3, offsetY: 4 };
  }

  /**
   * angle 是侧转角度，depthRatio 是厚度占封面宽度的比例。继续阅读的大书 36°/0.24，网格与分组里的小书默认 24°/0.2。
   * 关闭错落摆放时所有书都平放：封面正对，右边露出封面宽度 6% 的书页。书柜顶上的大书没有这个开关，一直侧转 29°。
   */
  shelfBookShape(coverWidth: number, coverHeight: number, angle: number, depthRatio: number): ShelfBookShape {
    if (!this.bookshelfCompanionStagger && !this.isBookcaseLayout()) {
      return ShelfBookPerspective.flat(coverWidth, coverHeight, 0.06);
    }
    return ShelfBookPerspective.shape(coverWidth, coverHeight, angle, depthRatio, this.getUIContext().vp2px(1));
  }

  /** 书口上的书页：一层纸纹，再叠前后与上下两层明暗。靠封面的一头暗，往外渐亮。 */
  @Builder
  shelfHardcoverPagesFace(width: number, uneven: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Right,
          repeating: true,
          colors: this.shelfHardcoverPageStripes(width, uneven)
        })
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#6B000000', 0], ['#14000000', 0.45], ['#4DFFFFFF', 0.82], ['#1F000000', 1]]
        })
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#38FFFFFF', 0], ['#00FFFFFF', 0.3], ['#00000000', 0.75], ['#38000000', 1]]
        })
    }
    .width('100%')
    .height('100%')
  }

  /** 书口：整面先铺硬壳色，书页缩进一圈盖在上面；贴着书底的接触投影挂在这一层。侧转与平放共用，位置都取自 shelfBookShape。 */
  @Builder
  shelfHardcoverSide(coverWidth: number, coverHeight: number, angle: number, depthRatio: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() {
        this.shelfHardcoverPagesFace(this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).pagesWidth,
          this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).flat)
      }
      .width(this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).pagesWidth)
      .height(coverHeight - this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).pageInset * 2)
      .position({
        x: this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).pagesX,
        y: this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).pageInset
      })
    }
    .width(this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).depth)
    .height(coverHeight)
    .position({ x: this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).sideX, y: 0 })
    .backgroundColor(this.shelfHardcoverBoardColor())
    .shadow(this.shelfHardcoverSideShadow())
    .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
    .transform(this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).sideMatrix)
  }

  /**
   * 立着的精装书，绕竖轴侧转：封面近大远小，右侧书口是一个往里收的面，两头露出硬壳的厚度，中间是带明暗的书页。
   * 封面和书口各是一个矩形，套上 ShelfBookPerspective 算好的矩阵变成投影后的四边形；矩阵以左上角为原点，
   * 所以先用 scale 把变换中心挪到左上角。封面仍走 coverView，开书动画按原作用域定位。
   * flying 是关书挪位时飞行层里画的那本：不挂 id 与共享转场、不跟着藏起来，封面同步解码。
   */
  @Builder
  shelfHardcoverBook(book: Book, idScope: string, coverWidth: number, coverHeight: number,
    animateCovers: boolean = false, selected: boolean = false, angle: number = 24, depthRatio: number = 0.2,
    flying: boolean = false) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfHardcoverSide(coverWidth, coverHeight, angle, depthRatio)

      // 封面：大而淡的落地投影挂在这一层。
      Stack({ alignContent: Alignment.TopStart }) {
        // 圆角交给外面的封面面板裁，封面图自己不再裁 8vp，否则四角会露出下面的深色底板。
        this.coverView(book, '100%', '100%', ImageFit.Cover, animateCovers, !flying, idScope, 0,
          this.shelfHardcoverSpineWidth(coverWidth) + this.shelfHardcoverHingeWidth(coverWidth), flying)
        this.shelfHardcoverCoverLight(coverWidth)
      }
      .width(coverWidth)
      .height(coverHeight)
      .position({ x: this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).coverX, y: 0 })
      .borderRadius({ topLeft: 2, bottomLeft: 2, topRight: 3, bottomRight: 3 })
      .border({ width: selected ? 2 : 0, color: this.accentColor() })
      .backgroundColor(this.shelfHardcoverBoardColor())
      .clip(true)
      .shadow(this.shelfHardcoverCoverShadow(coverWidth))
      .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
      .transform(this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).coverMatrix)
    }
    // 整本书的舞台自己没有变换，继续阅读卡片里的书按它量位置再算封面四角（见 shelfOpeningCoverQuad）。
    .id(flying ? '' : `${this.shelfCoverElementId(book, idScope)}_stage`)
    .width(this.shelfBookShape(coverWidth, coverHeight, angle, depthRatio).stageWidth)
    .height(coverHeight + BookshelfPage.SHELF_HARDCOVER_STAGE_PAD)
    .opacity(!flying && this.tileGroupHiddenBooks.length > 0 && this.tileGroupHiddenBooks.includes(book.bookUrl) &&
      !this.isShelfCaseHeroScope(idScope) ? 0 : 1)
  }

  /**
   * 陪伴书架的有声书：方封套（就是封面）里滑出半张黑胶。封套与唱片排在同一块平面上，套 shelfRecordShape 的矩阵，
   * 和旁边的立体书一样侧转；错落摆放关掉或 angle 为 0 时正对着。封面仍走 coverView（开书动画按原作用域定位），
   * 角上不标“书/声”类型（形状已经说明是有声书）。唱片心是这本书的封面，在听这本书时转（见 ShelfRecordDisc）。
   * 舞台挂 _stage 的 id，继续阅读卡片里按它量位置；flying 同 shelfHardcoverBook。
   */
  @Builder
  shelfRecordSleeve(book: Book, idScope: string, size: number, angle: number, animateCovers: boolean = false,
    selected: boolean = false, flying: boolean = false) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack() {
          ShelfRecordDisc({
            bookUrl: flying ? '' : book.bookUrl, discSize: this.shelfRecordDiscSize(size),
            castRadius: this.shelfHardcoverShaded() ? Math.round(size * 0.08) : 0,
            castColor: this.appDarkMode ? '#80000000' : '#47281A0D'
          }) {
            this.coverView(book, Math.round(this.shelfRecordDiscSize(size) * 0.4),
              Math.round(this.shelfRecordDiscSize(size) * 0.4), ImageFit.Cover, false, false, '', 0, -1, flying,
              true, false)
          }
        }
        .position({
          x: size + this.shelfRecordReach(size) - this.shelfRecordDiscSize(size),
          y: (size - this.shelfRecordDiscSize(size)) / 2
        })

        // 封套边缘压在唱片上的一道影。
        Column()
          .width(Math.max(6, Math.round(size * 0.12)))
          .height(this.shelfRecordDiscSize(size) - 6)
          .position({ x: size - 1, y: (size - this.shelfRecordDiscSize(size)) / 2 + 3 })
          .borderRadius({ topRight: size, bottomRight: size })
          .linearGradient({ direction: GradientDirection.Right, colors: [['#8C000000', 0], ['#00000000', 1]] })
          .hitTestBehavior(HitTestMode.None)

        Stack({ alignContent: Alignment.TopStart }) {
          this.coverView(book, '100%', '100%', ImageFit.Cover, animateCovers, !flying, idScope, 0, 0, flying,
            true, true, false)
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({ angle: 100, colors: [['#38FFFFFF', 0], ['#00FFFFFF', 0.3], ['#00000000', 0.66],
              ['#3D000000', 1]] })
            .hitTestBehavior(HitTestMode.None)
          Column()
            .width('100%')
            .height(1)
            .backgroundColor('#40FFFFFF')
            .hitTestBehavior(HitTestMode.None)
        }
        .width(size)
        .height(size)
        .borderRadius(2)
        .border({ width: selected ? 2 : 0, color: this.accentColor() })
        .backgroundColor(this.shelfHardcoverBoardColor())
        .clip(true)
        .shadow(this.shelfHardcoverCoverShadow(size))
      }
      .width(size + this.shelfRecordReach(size))
      .height(size)
      .position({ x: this.shelfRecordShape(size, angle).coverX, y: 0 })
      .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
      .transform(this.shelfRecordShape(size, angle).coverMatrix)
    }
    .id(flying ? '' : `${this.shelfCoverElementId(book, idScope)}_stage`)
    .width(this.shelfRecordShape(size, angle).stageWidth)
    .height(size + BookshelfPage.SHELF_HARDCOVER_STAGE_PAD)
    .opacity(!flying && this.tileGroupHiddenBooks.length > 0 && this.tileGroupHiddenBooks.includes(book.bookUrl) &&
      !this.isShelfCaseHeroScope(idScope) ? 0 : 1)
  }

  /**
   * 分组里扇形张开的书比单本书小一圈，张开后两侧只略微探进列间距。
   * 关闭错落摆放时三本书向右上阶梯错开，每本缩小一点，整叠约等于一本书的占位。
   * 错开只有几 vp 时后两本只露出一条细缝，看着像描边错位而不像摞在一起的书。
   */
  shelfFolderBookWidth(): number {
    if (!this.bookshelfCompanionStagger) {
      return Math.max(32, this.shelfTileHardcoverWidth() - Math.round(this.shelfFolderStackStep() * 1.2));
    }
    return Math.max(32, Math.round(this.shelfTileHardcoverWidth() * 0.76));
  }

  /** 关闭错落摆放时每本书向右上错开的距离，按单本书宽度缩放。 */
  shelfFolderStackStep(): number {
    return Math.max(5, Math.round(this.shelfTileHardcoverWidth() * 0.075));
  }

  shelfFolderBookHeight(): number {
    return Math.round(this.shelfFolderBookWidth() / 0.735);
  }

  /** 槽位 0 是正中立着的那本，1 向左倒、2 向右倒；先画后面两本，正中那本盖在最上面。 */
  shelfFolderFanSlots(previewBooks: Book[]): number[] {
    const count = Math.min(3, previewBooks.length);
    return count >= 3 ? [2, 1, 0] : (count === 2 ? [1, 0] : (count === 1 ? [0] : []));
  }

  shelfFolderFanAngle(slot: number): number {
    if (!this.bookshelfCompanionStagger) return 0;
    return slot === 1 ? -7 : (slot === 2 ? 7 : 0);
  }

  /** 关闭错落摆放时不张开：三本立正，后面的依次向右上错开一个台阶，露出书头和书页侧面。 */
  shelfFolderFanShift(slot: number): number {
    if (!this.bookshelfCompanionStagger) return (slot - 1) * this.shelfFolderStackStep();
    return slot === 1 ? -5 : (slot === 2 ? 5 : 0);
  }

  shelfFolderFanRise(slot: number): number {
    if (!this.bookshelfCompanionStagger) return slot * this.shelfFolderStackStep();
    return 0;
  }

  /** 后面的书压暗，叠出前后层次；阶梯叠放露出的部分少，压得比扇形更重一些才分得清。 */
  shelfFolderBackShade(slot: number): string {
    if (!this.bookshelfCompanionStagger) return slot === 2 ? '#4D000000' : '#29000000';
    return slot === 2 ? '#33000000' : '#1F000000';
  }

  @Builder
  shelfFolderFanBook(book: Book, elementId: string, slot: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.shelfHardcoverSide(this.shelfFolderBookWidth(), this.shelfFolderBookHeight(), 24, 0.2)

      Stack({ alignContent: Alignment.TopStart }) {
        this.coverView(book, '100%', '100%', ImageFit.Cover, true, false, '', 0,
          this.shelfHardcoverSpineWidth(this.shelfFolderBookWidth()) + this.shelfHardcoverHingeWidth(this.shelfFolderBookWidth()))
        this.shelfHardcoverCoverLight(this.shelfFolderBookWidth())
        if (slot > 0) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.shelfFolderBackShade(slot))
            .hitTestBehavior(HitTestMode.None)
        }
      }
      .width(this.shelfFolderBookWidth())
      .height(this.shelfFolderBookHeight())
      .position({ x: this.shelfBookShape(this.shelfFolderBookWidth(), this.shelfFolderBookHeight(), 24, 0.2).coverX, y: 0 })
      .borderRadius({ topLeft: 2, bottomLeft: 2, topRight: 3, bottomRight: 3 })
      .backgroundColor(this.shelfHardcoverBoardColor())
      .clip(true)
      .shadow(this.shelfHardcoverCoverShadow(this.shelfFolderBookWidth()))
      .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
      .transform(this.shelfBookShape(this.shelfFolderBookWidth(), this.shelfFolderBookHeight(), 24, 0.2).coverMatrix)
    }
    .width(this.shelfBookShape(this.shelfFolderBookWidth(), this.shelfFolderBookHeight(), 24, 0.2).stageWidth)
    .height(this.shelfFolderBookHeight() + 4)
    .position({
      x: Math.round((this.shelfTileColumnWidth() -
        this.shelfBookShape(this.shelfFolderBookWidth(), this.shelfFolderBookHeight(), 24, 0.2).stageWidth) / 2) +
        this.shelfFolderFanShift(slot),
      y: this.shelfTileHardcoverHeight() - this.shelfFolderBookHeight() - this.shelfFolderFanRise(slot)
    })
    // 以书底中点为轴张开，三本书的书底仍落在同一条线上。
    .rotate({ angle: this.shelfFolderFanAngle(slot), centerX: '50%', centerY: '100%' })
  }

  /**
   * 主题文件夹插画：本身画好了书柜、书箱或封面，不再包成精装书（书页、书脊、压槽都不画），只铺满外层并补上斜光；
   * 斜光与高光带跟着“封面阴影”开关走。外层负责尺寸、圆角、裁切与投影。
   */
  @Builder
  shelfThemeFolderArt() {
    if (this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder())) {
      ThemeCroppedImage({ src: this.activeThemeShelfFolder(),
        crop: this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder()) as ThemeImageCrop })
        .width('100%')
        .height('100%')
    } else {
      Image(this.activeThemeShelfFolder())
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Fill)
    }
    if (this.bookshelfCompanionCoverShadow) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 118,
          colors: [['#33FFFFFF', 0], ['#00FFFFFF', 0.34], ['#00000000', 0.6], ['#29000000', 1]]
        })
        .hitTestBehavior(HitTestMode.None)
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 104,
          colors: [['#00FFFFFF', 0.4], ['#1FFFFFFF', 0.47], ['#00FFFFFF', 0.54]]
        })
        .hitTestBehavior(HitTestMode.None)
    }
    Column()
      .width('100%')
      .height(1)
      .backgroundColor('#4DFFFFFF')
      .hitTestBehavior(HitTestMode.None)
  }

  /** 主题分组插画的摆法（书架设置“分组插画”）；没有主题插画时为空串，分组照常张开组里的书。 */
  themeShelfFolderMode(): string {
    if (!this.useThemeShelfFolder()) return '';
    const mode = this.bookshelfCompanionThemeFolderMode;
    return mode === 'stack' || mode === 'image' ? mode : 'hardcover';
  }

  /** 陪伴布局的分组画不画主题插画：“分组插画”选叠书时不用插画，照普通分组把组里的书叠起来。 */
  shelfFolderUsesThemeArt(): boolean {
    const mode = this.themeShelfFolderMode();
    return mode.length > 0 && mode !== 'stack';
  }

  /**
   * 陪伴布局的分组：最多三本精装书以书底为轴扇形张开（关闭错落摆放时向右上阶梯错开）。有主题插画时
   * 按“分组插画”：叠书时不用插画，与普通分组一样；仅插画时插画平放、占一本书的位置；精装书时插画当封面，
   * 整组画成一本精装书。打开分组时按 elementId 量这叠书的中心，作为整页缩放的中心。
   */
  @Builder
  shelfHardcoverFolder(previewBooks: Book[], elementId: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.themeShelfFolderMode() === 'image') {
        // 仅插画：插画平放，占一本书的整体宽度（封面加书口），不画书页与书脊，也不侧转。
        Stack({ alignContent: Alignment.TopStart }) {
          this.shelfThemeFolderArt()
        }
        .width(this.shelfBookShape(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2).stageWidth)
        .height(this.shelfTileHardcoverHeight())
        .position({
          x: Math.round((this.shelfTileColumnWidth() -
            this.shelfBookShape(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2).stageWidth) / 2),
          y: 0
        })
        .borderRadius({ topLeft: 2, bottomLeft: 2, topRight: 3, bottomRight: 3 })
        .clip(true)
        .shadow(this.shelfHardcoverCoverShadow(this.shelfTileHardcoverWidth()))
      } else if (this.shelfFolderUsesThemeArt() || previewBooks.length === 0) {
        // “分组插画”选精装书时插画当封面做成一本精装书；空分组没有单本封面可张开，做成一本空的精装书。
        Stack({ alignContent: Alignment.TopStart }) {
          this.shelfHardcoverSide(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2)
          Stack({ alignContent: Alignment.TopStart }) {
            if (this.shelfFolderUsesThemeArt() &&
              this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder())) {
              ThemeCroppedImage({ src: this.activeThemeShelfFolder(),
                crop: this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder()) as ThemeImageCrop })
                .width('100%')
                .height('100%')
            } else if (this.shelfFolderUsesThemeArt()) {
              Image(this.activeThemeShelfFolder())
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Fill)
            } else {
              Column()
                .width('100%')
                .height('100%')
                .backgroundColor(this.shelfHardcoverBoardColor())
            }
            this.shelfHardcoverCoverLight(this.shelfTileHardcoverWidth())
          }
          .width(this.shelfTileHardcoverWidth())
          .height(this.shelfTileHardcoverHeight())
          .position({ x: this.shelfBookShape(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2).coverX, y: 0 })
          .borderRadius({ topLeft: 2, bottomLeft: 2, topRight: 3, bottomRight: 3 })
          .backgroundColor(this.shelfHardcoverBoardColor())
          .clip(true)
          .shadow(this.shelfHardcoverCoverShadow(this.shelfTileHardcoverWidth()))
          .scale({ x: 1, y: 1, centerX: 0, centerY: 0 })
          .transform(this.shelfBookShape(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2).coverMatrix)
        }
        .width(this.shelfBookShape(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2).stageWidth)
        .height(this.shelfTileHardcoverHeight() + 4)
        .position({
          x: Math.round((this.shelfTileColumnWidth() -
            this.shelfBookShape(this.shelfTileHardcoverWidth(), this.shelfTileHardcoverHeight(), 24, 0.2).stageWidth) / 2),
          y: 0
        })
      } else {
        ForEach(this.shelfFolderFanSlots(previewBooks), (slot: number) => {
          this.shelfFolderFanBook(previewBooks[slot], elementId, slot)
        }, (slot: number) => this.shelfBookRenderKey(previewBooks[slot], `group_fan_${elementId}_${slot}`))
      }
    }
    .id(elementId)
    .width('100%')
    .height(this.shelfTileHardcoverHeight() + 4)
  }

  /** 陪伴布局的网格书：整本书（封面加书页与底板）正好占满一列宽度。 */
  shelfTileHardcoverWidth(): number {
    return Math.max(40, Math.floor((this.shelfTileColumnWidth() - 3) / 1.1));
  }

  shelfTileHardcoverHeight(): number {
    return Math.round(this.shelfTileHardcoverWidth() / 0.735);
  }

  /** 按书的地址取一个固定的数，同一本书每次都是同样的高矮和倾斜，刷新书架时不会跳。 */
  shelfBookJitterSeed(book: Book): number {
    const key = book.bookUrl || book.name || '';
    // 建一本书的格子要取十来次（高矮、侧转、厚度、斜靠各几处），按地址记下来，不必每次逐字算。
    const cached = this.shelfJitterSeeds.get(key);
    if (cached !== undefined) return cached;
    let hash = 0;
    for (let index = 0; index < key.length; index++) {
      hash = (hash * 31 + key.charCodeAt(index)) | 0;
    }
    if (this.shelfJitterSeeds.size > 2048) this.shelfJitterSeeds.clear();
    this.shelfJitterSeeds.set(key, Math.abs(hash));
    return Math.abs(hash);
  }

  /** 书架上的书不一样高：在单本最大尺寸的 82%–100% 之间取几档。 */
  shelfTileBookScale(book: Book): number {
    if (!this.bookshelfCompanionStagger) return 1;
    const scales = [1, 0.92, 0.86, 0.96, 0.82, 1, 0.89];
    return scales[this.shelfBookJitterSeed(book) % scales.length];
  }

  /** 一半的书立正，另一半以书底为轴斜靠，最多 5°。 */
  shelfTileBookLean(book: Book): number {
    if (!this.bookshelfCompanionStagger) return 0;
    const angles = [0, -3, 0, 4, 0, -2, 0, 5, -4, 0, 2.5];
    return angles[Math.floor(this.shelfBookJitterSeed(book) / 7) % angles.length];
  }

  /** 错落摆放时每本书侧转的角度不同：有的几乎正对着，有的转得能看见一大截书口。 */
  shelfTileBookTurn(book: Book): number {
    if (!this.bookshelfCompanionStagger) return 24;
    const turns = [24, 14, 32, 20, 36, 10, 28];
    return turns[Math.floor(this.shelfBookJitterSeed(book) / 77) % turns.length];
  }

  /** 错落摆放时书有厚有薄，厚度占封面宽度的 12%–30%。侧转角度与厚度取同一套档位，投影后都不超出一列的宽度。 */
  shelfTileBookDepth(book: Book): number {
    if (!this.bookshelfCompanionStagger) return 0.2;
    const depths = [0.2, 0.14, 0.26, 0.3, 0.12, 0.22, 0.17];
    return depths[Math.floor(this.shelfBookJitterSeed(book) / 539) % depths.length];
  }

  shelfTileBookCoverWidth(book: Book): number {
    if (this.isShelfRecord(book)) return this.shelfTileRecordSize();
    return Math.round(this.shelfTileHardcoverWidth() * this.shelfTileBookScale(book));
  }

  shelfTileBookCoverHeight(book: Book): number {
    if (this.isShelfRecord(book)) return this.shelfTileRecordSize();
    return Math.round(this.shelfTileBookCoverWidth(book) / 0.735);
  }

  /**
   * 陪伴布局里的有声书画成唱片封套（封套里滑出半张黑胶），不画成立体书；分组扇形里仍按书画。书柜顶上的大书也一样，
   * 和架上的唱片封套一致。
   */
  isShelfRecord(book: Book): boolean {
    return BookTypeSupport.isAudio(book) &&
      (this.isBookcaseLayout() || (this.isCompanionLayout() && this.bookshelfCompanionAudioStyle !== 'book'));
  }

  /** 唱片从封套开口滑出来的长度占唱片直径的比例。 */
  static readonly SHELF_RECORD_OUT: number = 0.38;

  shelfRecordDiscSize(size: number): number {
    return Math.round(size * 0.92);
  }

  shelfRecordReach(size: number): number {
    return Math.round(this.shelfRecordDiscSize(size) * BookshelfPage.SHELF_RECORD_OUT);
  }

  /** 网格里的封套：正对着摆时封套加露出的唱片正好占满一列；唱片都一样大，不跟着书错落高矮。 */
  shelfTileRecordSize(): number {
    const column = this.shelfTileColumnWidth() - 4;
    return Math.max(36, Math.floor(column / (1 + 0.92 * BookshelfPage.SHELF_RECORD_OUT)));
  }

  /** 继续阅读大卡里的封套：比大书窄一点，给右边的文字留出位置。 */
  shelfCompanionRecordSize(): number {
    return Math.round(this.shelfCompanionCoverWidth() * 0.8);
  }

  /** 封套和书一样侧转（错落摆放关掉、或 angle 为 0 时正对着）。 */
  shelfRecordShape(size: number, angle: number): ShelfBookShape {
    return ShelfBookPerspective.sleeve(size, this.bookshelfCompanionStagger ? angle : 0, this.shelfRecordReach(size),
      this.getUIContext().vp2px(1));
  }

  /** 网格书或继续阅读卡片里这一本的排版：书按立体书，有声书按封套（大卡里的封套正对着）。 */
  shelfItemCoverWidth(book: Book, latest: boolean): number {
    if (latest) return this.isShelfRecord(book) ? this.shelfCompanionRecordSize() : this.shelfCompanionCoverWidth();
    return this.shelfTileBookCoverWidth(book);
  }

  shelfItemCoverHeight(book: Book, latest: boolean): number {
    if (latest) return this.isShelfRecord(book) ? this.shelfCompanionRecordSize() : this.shelfCompanionCoverHeight();
    return this.shelfTileBookCoverHeight(book);
  }

  shelfItemTurn(book: Book, latest: boolean): number {
    if (latest) return this.isShelfRecord(book) ? 0 : (this.isBookcaseLayout() ? 29 : 36);
    return this.shelfTileBookTurn(book);
  }

  shelfItemDepth(book: Book, latest: boolean): number {
    return latest ? 0.24 : this.shelfTileBookDepth(book);
  }

  shelfItemShapeOf(book: Book, coverWidth: number, coverHeight: number, angle: number, depth: number): ShelfBookShape {
    if (this.isShelfRecord(book)) return this.shelfRecordShape(coverWidth, angle);
    return this.shelfBookShape(coverWidth, coverHeight, angle, depth);
  }

  shelfItemShape(book: Book, latest: boolean): ShelfBookShape {
    return this.shelfItemShapeOf(book, this.shelfItemCoverWidth(book, latest), this.shelfItemCoverHeight(book, latest),
      this.shelfItemTurn(book, latest), this.shelfItemDepth(book, latest));
  }

  /** 平铺封面的圆角：不显示边框时收小一点，普通封面看起来更像一张书皮。 */
  shelfTileCoverRadius(): number {
    return this.bookshelfTileCoverFrame ? 8 : 6;
  }

  /** 平铺封面与分组文件夹的投影，跟“显示书籍边框”一起关掉。 */
  shelfTileFrameShadow(): ShadowOptions {
    if (!this.bookshelfTileCoverFrame) return { radius: 0, color: Color.Transparent };
    return { radius: ThemeRuntime.glassShadowRadius(), color: this.glassShadowColor(),
      offsetX: ThemeRuntime.glassShadowOffsetX(), offsetY: ThemeRuntime.glassShadowOffsetY() };
  }

  shelfHardcoverBoardColor(): string {
    return this.appDarkMode ? '#17120F' : '#3B332B';
  }

  @Builder
  shelfCompanionHeroCard(book: Book, pageKey: string) {
    Row({ space: AppSpacing.XXL }) {
      if (this.isShelfRecord(book)) {
        // 有声书：封套正对着、唱片抽出来一截，封套底边和大书的书底对齐。
        Stack({ alignContent: Alignment.BottomStart }) {
          this.shelfRecordSleeve(book, this.shelfCoverScope(pageKey, true), this.shelfCompanionRecordSize(), 0)
        }
        .width(this.shelfRecordShape(this.shelfCompanionRecordSize(), 0).stageWidth)
        .height(this.shelfCompanionCoverHeight() + BookshelfPage.SHELF_HARDCOVER_STAGE_PAD)
      } else {
        this.shelfHardcoverBook(book, this.shelfCoverScope(pageKey, true), this.shelfCompanionCoverWidth(),
          this.shelfCompanionCoverHeight(), false, false, 36, 0.24)
      }

      Column() {
        Text(this.shelfTileBookDisplayName(book))
          .width('100%')
          .fontSize(AppFontSize.HEADLINE)
          .lineHeight(32)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)

        Text(`${(book.author || '').trim() || '作者未知'} 著`)
          .width('100%')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: AppSpacing.XS })

        Blank()
          .layoutWeight(1)

        Text(this.shelfCompanionReadTimeText(book) ? `上次读到 · ${this.shelfCompanionReadTimeText(book)}` : '上次读到')
          .width('100%')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)

        Text(this.shelfCompanionChapterText(book))
          .width('100%')
          .fontSize(AppFontSize.BODY_LARGE)
          .lineHeight(22)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)
          .margin({ top: AppSpacing.XS })

        Row({ space: AppSpacing.XS }) {
          Text(this.shelfContinueActionText(book))
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
          SymbolGlyph($r('sys.symbol.arrow_right'))
            .fontSize(14)
            .fontColor([this.accentColor()])
        }
        .height(34)
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        .borderRadius(17)
        .backgroundColor(this.selectedSoftBackgroundColor())
        .margin({ top: AppSpacing.MD })
      }
      .layoutWeight(1)
      .height(this.shelfCompanionCoverHeight())
      .alignItems(HorizontalAlign.Start)
      .padding({ top: AppSpacing.XXS })
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.XS, bottom: AppSpacing.XXL * 2 - AppSpacing.XS })
    .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
  }

  /**
   * 书柜顶上的大书：左边立体书（有声书是唱片封套），右边书名、作者、读到哪、进度和继续按钮，整张卡都能点。
   * 主题首页图或书架背景从后面透出来，文字后面垫一团页面色，免得画面压住字。
   */
  @Builder
  shelfCaseHeroCard(book: Book, pageKey: string) {
    Row({ space: AppSpacing.XXL }) {
      if (this.isShelfRecord(book)) {
        Stack({ alignContent: Alignment.BottomStart }) {
          this.shelfRecordSleeve(book, this.shelfCoverScope(pageKey, true), this.shelfCompanionRecordSize(), 0)
        }
        .width(this.shelfRecordShape(this.shelfCompanionRecordSize(), 0).stageWidth)
        .height(this.shelfCompanionCoverHeight() + BookshelfPage.SHELF_HARDCOVER_STAGE_PAD)
        .zIndex(1)
      } else {
        Stack({ alignContent: Alignment.TopStart }) {
          this.shelfHardcoverBook(book, this.shelfCoverScope(pageKey, true), this.shelfCompanionCoverWidth(),
            this.shelfCompanionCoverHeight(), false, false, this.shelfItemTurn(book, true), this.shelfItemDepth(book, true))
        }
        .zIndex(1)
      }

      Stack({ alignContent: Alignment.Start }) {
        // 垫在书和唱片后面，自己够宽：按文字列的宽度画的话，左右没淡完就断了，在唱片上切出一道边。
        // 外面这层和文字列一样最宽 360，宽屏上淡化才跟着文字居中。
        Stack() {
          if (this.shelfHasThemeBackdrop()) {
            Column()
              .width(200)
              .height(200)
              .radialGradient({
                center: ['50%', '50%'],
                radius: 100,
                colors: [[HexColor.withOpacity(this.pageColor(), 0.9), 0], [HexColor.withOpacity(this.pageColor(), 0.84), 0.5],
                  [HexColor.withOpacity(this.pageColor(), 0), 1]]
              })
              .scale({ x: 1.45, y: 1.02 })
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width('100%')
        .height('100%')
        .constraintSize({ maxWidth: 360 })
        .hitTestBehavior(HitTestMode.None)

        Column({ space: AppSpacing.SM }) {
          Text(this.shelfTileBookDisplayName(book))
            .width('100%')
            .fontSize(22)
            .lineHeight(29)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_WORD)

          Text((book.author || '').trim() || '作者未知')
            .width('100%')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.secondaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.shelfLatestCardChapterText(book))
            .width('100%')
            .fontSize(AppFontSize.CAPTION)
            .lineHeight(17)
            .fontColor(this.secondaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_WORD)

          if (this.hasKnownReadProgressTotal(book)) {
            Row({ space: AppSpacing.MD }) {
              Progress({ value: this.getReadProgressValue(book), total: 100, type: ProgressType.Linear })
                .layoutWeight(1)
                .height(4)
                .color(this.readLineFill())
                .backgroundColor(this.readLineRest())
              Text(`${Math.floor(this.getReadProgressValue(book))}%`)
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.secondaryTextColor())
                .maxLines(1)
            }
            .width('100%')
          }

          Row({ space: AppSpacing.XS }) {
            Text(this.shelfContinueActionText(book))
              .fontSize(AppFontSize.BODY_LARGE)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeRuntime.onFillColor(this.buttonColor()))
              .maxLines(1)
            SymbolGlyph($r('sys.symbol.arrow_right'))
              .fontSize(15)
              .fontColor([ThemeRuntime.onFillColor(this.buttonColor())])
          }
          .height(40)
          .padding({ left: 18, right: 18 })
          .borderRadius(20)
          .backgroundColor(this.buttonColor())
          .margin({ top: AppSpacing.SM })
        }
        .width('100%')
        // 宽屏上进度条不跟着拉满一整行。
        .constraintSize({ maxWidth: 360 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .height(this.shelfCompanionCoverHeight())
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: ShelfBookcaseLayout.SIDE + ShelfBookcaseLayout.PAD, right: ShelfBookcaseLayout.SIDE + ShelfBookcaseLayout.PAD,
      top: AppSpacing.XS })
    .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
  }

  /** 长按标题直接改文案，不用进书架设置。 */
  @Builder
  shelfCompanionSectionHeader(pageKey: string) {
    Row() {
      Text(BookshelfDisplaySettingsStore.companionSectionTitleText(this.bookshelfCompanionSectionTitle))
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
        .gesture(LongPressGesture().onAction(() => this.openSectionTitleEditor()))
      Blank()
      Text(`共 ${this.shelfBooksForPage(pageKey).length} 本`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
    }
    .width('100%')
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.MD, bottom: AppSpacing.XS })
  }

  /**
   * “全部页分组：顶部一排”（排在置顶的书后面的一整行）：分组标题、横滑的小文件夹，最后是下面书籍的标题。小文件夹沿用 shelfFolderPreview（主题文件夹图、
   * 打开分组从这枚缩放）。“书籍”标题往下挪进网格行距里，贴着下面的书，和上面的文件夹拉开。
   */
  @Builder
  shelfTileGroupRow(pageKey: string) {
    Column() {
      Row() {
        Text('分组')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Blank()
        Text(`${this.shelfCategoryPage(pageKey).rowGroups.length} 个`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
      .width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS })

      Scroll() {
        Row({ space: AppSpacing.MD }) {
          ForEach(this.shelfCategoryPage(pageKey).rowGroups, (group: BookGroup) => {
            this.shelfTileGroupChip(group, pageKey)
          }, (group: BookGroup) => `row_${pageKey}_${group.groupId}_${group.groupName}_` +
            `${group.pinned ? '1' : '0'}_${this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)).length}_` +
            `${this.bookshelfCompanionThemeFolderMode}_${this.bookshelfTileCoverFrame ? '1' : '0'}`)
        }
        .padding({ left: BookTileLayout.SIDE_PADDING, right: BookTileLayout.SIDE_PADDING, top: AppSpacing.SM,
          bottom: AppSpacing.MD })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      // 横排滑到头再交给外层，分类页仍能左右切换。
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
      .align(Alignment.Start)
      // 横排贴到屏幕两边滑出，不被网格的左右留白截断。
      .width(this.shelfTileViewportWidth)
      .margin({ left: -BookTileLayout.SIDE_PADDING, top: AppSpacing.XS })

      if (this.shelfCategoryPage(pageKey).rootBookCount > 0) {
        Row() {
          Text('书籍')
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Blank()
          Text(`共 ${this.shelfCategoryPage(pageKey).rootBookCount} 本`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
        .width('100%')
        .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
        .offset({ y: Math.max(0, this.shelfTileGridRowGap(this.shelfBooksForPage(pageKey), pageKey) - AppSpacing.SM) })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 文件夹右上角的红色角标（见 tileGroupBadgeText），压在文件夹边上、伸出一点。 */
  @Builder
  shelfFolderUnreadBadge(groupId: number, pageKey: string) {
    if (this.tileGroupBadgeText(groupId, pageKey) === '•') {
      Column()
        .width(12)
        .height(12)
        .borderRadius(6)
        .backgroundColor('#E33E38')
        .border({ width: 1.5, color: '#FFFFFF' })
        .shadow({ radius: 3, color: '#40000000', offsetY: 1 })
        .position({ right: -3, top: -3 })
        .hitTestBehavior(HitTestMode.Transparent)
        .accessibilityText('有更新')
    } else if (this.tileGroupBadgeText(groupId, pageKey).length > 0) {
      Text(this.tileGroupBadgeText(groupId, pageKey))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .height(19)
        .constraintSize({ minWidth: 19 })
        .padding({ left: 5, right: 5 })
        .borderRadius(10)
        .backgroundColor('#E33E38')
        .border({ width: 1.5, color: '#FFFFFF' })
        .shadow({ radius: 4, color: '#40000000', offsetY: 1 })
        .position({ right: -6, top: -6 })
        .hitTestBehavior(HitTestMode.Transparent)
        .accessibilityText(`${this.tileGroupBadgeText(groupId, pageKey)}章未读`)
    }
  }

  @Builder
  shelfTileGroupChip(group: BookGroup, pageKey: string) {
    Column({ space: AppSpacing.XS }) {
      Stack({ alignContent: Alignment.TopStart }) {
        this.shelfFolderPreview(this.getTileGroupPreviewBooks(group.groupId, this.shelfBooksForPage(pageKey)),
          this.tileGroupElementId(group.groupId, pageKey))
        if (this.isBookMultiSelect) {
          this.shelfFolderSelectMark(group, pageKey)
        }
        this.shelfFolderUnreadBadge(group.groupId, pageKey)
      }
      .width('100%')

      Row({ space: 3 }) {
        if (group.pinned) {
          SymbolGlyph($r('sys.symbol.pin'))
            .fontSize(11)
            .fontColor([this.accentColor()])
            .accessibilityText('已置顶')
        }
        Text(group.groupName)
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        Blank()
        Text(this.isBookMultiSelect && this.folderSelectState(group.groupId, pageKey) > 0 ?
          `${this.multiSelectSelectedCount(this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)))}/` +
            `${this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)).length}` :
          `${this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)).length}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.isBookMultiSelect && this.folderSelectState(group.groupId, pageKey) > 0 ?
            this.accentColor() : this.subTextColor())
      }
      .width('100%')
    }
    .width(BookshelfPage.TILE_GROUP_CHIP_WIDTH)
    .opacity(this.isShelfGroupDissolving(group.groupId) ? 0 : 1)
    .hitTestBehavior(this.isShelfGroupDissolving(group.groupId) ? HitTestMode.None : HitTestMode.Default)
    .accessibilityText(`${group.groupName}，共 ${this.getTileGroupBooks(group.groupId,
      this.shelfBooksForPage(pageKey)).length} 本`)
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction((event: GestureEvent) => {
          if (this.isBookMultiSelect) return;
          this.captureContextMenuAnchor(event);
          this.pendingBookGroup = group;
          this.showBookGroupActionMenu = true;
        })
    )
    .onClick((event: ClickEvent) => this.openTileGroupPage(group.groupId, pageKey, event.windowX, event.windowY))
  }

  @Builder
  shelfFolderPreview(previewBooks: Book[], elementId: string) {
      Stack() {
        if (this.useThemeShelfFolder() && this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder())) {
          ThemeCroppedImage({ src: this.activeThemeShelfFolder(),
            crop: this.themeImageCrop(ThemeImageSlots.FOLDER, this.activeThemeShelfFolder()) as ThemeImageCrop })
            .width('100%')
            .height('100%')
        } else if (this.useThemeShelfFolder()) {
          Image(this.activeThemeShelfFolder())
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Fill)
        } else {
          Grid() {
            ForEach(previewBooks, (book: Book) => {
              GridItem() {
                // 小封面不带角标（挤不下，书源名只剩“…”）；更新与未读合计到文件夹右上角的红色角标。
                this.coverView(book, '100%', '100%', ImageFit.Cover, true, false, '', 8, -1, false, true, false)
              }
            }, (book: Book) => this.shelfBookRenderKey(book, `group_${elementId}`))
          }
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .width('100%')
          .height('100%')
          .columnsTemplate('1fr 1fr')
          .rowsTemplate('1fr 1fr')
          .columnsGap(AppSpacing.SM)
          .rowsGap(AppSpacing.SM)
          .padding(AppSpacing.MD)
          .backgroundColor(this.glassCardColor())
          .scrollBar(BarState.Off)
        }
      }
      .id(elementId)
      .width('100%')
      .aspectRatio(0.735)
      .borderRadius(this.bookshelfTileCoverFrame ? 7 : 6)
      .clip(true)
      .border({ width: this.bookshelfTileCoverFrame ? ThemeRuntime.glassBorderWidth() : 0, color: this.glassBorderColor() })
      .shadow(this.shelfTileFrameShadow())

  }

  @Builder
  multiSelectSectionHeader(entry: ShelfTileSortEntry, pageKey: string) {
    Row() {
      Text(`${entry.name} · ${this.multiSelectSectionBooks(entry.originalOrder, pageKey).length} 本`)
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.multiSelectSelectedCount(this.multiSelectSectionBooks(entry.originalOrder, pageKey)) > 0) {
        Text(`已选 ${this.multiSelectSelectedCount(this.multiSelectSectionBooks(entry.originalOrder, pageKey))}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.accentColor())
      }
    }
    .width('100%')
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.SM })
    .alignItems(VerticalAlign.Center)
  }

  /** 多选时文件夹左上角的整夹勾选：空、半选（横线）、全选（对勾），位置与单本书的勾选圈一致。 */
  @Builder
  shelfFolderSelectMark(group: BookGroup, pageKey: string) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.folderSelectState(group.groupId, pageKey) === 2) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(12)
          .fontColor(['#FFFFFF'])
      } else if (this.folderSelectState(group.groupId, pageKey) === 1) {
        SymbolGlyph($r('sys.symbol.minus'))
          .fontSize(12)
          .fontColor(['#FFFFFF'])
      }
    }
    .width(22)
    .height(22)
    .backgroundColor(this.folderSelectState(group.groupId, pageKey) > 0 ? this.buttonColor() :
      ThemeRuntime.glassPanelColor(this.appDarkMode))
    .border({ width: 1, color: this.folderSelectState(group.groupId, pageKey) > 0 ? this.buttonColor() :
      this.glassBorderColor() })
    .borderRadius(11)
    .margin({ left: AppSpacing.SM, top: AppSpacing.SM })
    // 勾选圈比看上去大一圈的点按区域，点它整夹勾选，点文件夹其他地方照常进分组页接着挑。
    .responseRegion({ x: -AppSpacing.SM, y: -AppSpacing.SM, width: 22 + AppSpacing.SM * 3, height: 22 + AppSpacing.SM * 3 })
    .accessibilityText(this.folderSelectState(group.groupId, pageKey) === 2 ? `取消选择${group.groupName}里的书` :
      `选择${group.groupName}里的全部书`)
    .onClick(() => this.toggleFolderSelection(group.groupId, pageKey))
  }

  @Builder
  shelfTileGroupFolder(group: BookGroup, pageKey: string) {
    Column({ space: AppSpacing.XS }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.isCompanionLayout()) {
          Column() {
            this.shelfHardcoverFolder(this.getTileGroupPreviewBooks(group.groupId, this.shelfBooksForPage(pageKey)),
              this.tileGroupElementId(group.groupId, pageKey))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          // 与单本书一样，书底下留出底板与落地投影。
          .margin({ bottom: AppSpacing.SM })
        } else {
          // Use one outer surface for both the themed folder artwork and the
          // four-cover preview so folders carry the same radius, border and shadow
          // weight as ordinary shelf cards.
          this.shelfFolderPreview(this.getTileGroupPreviewBooks(group.groupId, this.shelfBooksForPage(pageKey)),
            this.tileGroupElementId(group.groupId, pageKey))
        }
        if (this.isBookMultiSelect) {
          this.shelfFolderSelectMark(group, pageKey)
        }
        if (!this.isCompanionLayout()) {
          this.shelfFolderUnreadBadge(group.groupId, pageKey)
        }
      }
      .width('100%')

      Text(group.groupName)
        .width('100%')
        .height(36)
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row({ space: 5 }) {
        if (this.shelfRefreshActiveInGroup(group.groupId, pageKey) > 0) {
          LoadingProgress()
            .width(13)
            .height(13)
            .color(this.accentColor())
          Text(`${this.shelfRefreshActiveInGroup(group.groupId, pageKey)} 本检查中`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.accentColor())
        } else {
          if (group.pinned) {
            SymbolGlyph($r('sys.symbol.pin'))
              .fontSize(12)
              .fontColor([this.accentColor()])
              .accessibilityText('已置顶')
          }
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(13)
            .fontColor([this.subTextColor()])
          if (this.isBookMultiSelect && this.folderSelectState(group.groupId, pageKey) > 0) {
            Text(`已选 ${this.multiSelectSelectedCount(this.getTileGroupBooks(group.groupId,
              this.shelfBooksForPage(pageKey)))}/${this.getTileGroupBooks(group.groupId,
              this.shelfBooksForPage(pageKey)).length}`)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.accentColor())
          } else {
            Text(`共 ${this.getTileGroupBooks(group.groupId, this.shelfBooksForPage(pageKey)).length} 本`)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
          }
        }
      }
      .width('100%')
      .height(18)
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.isShelfGroupDissolving(group.groupId) ? 0 : 1)
    .scale({ x: this.isShelfGroupDissolving(group.groupId) ? 0.9 : 1, y: this.isShelfGroupDissolving(group.groupId) ? 0.9 : 1 })
    .blur(this.isShelfGroupDissolving(group.groupId) ? 16 : 0)
    // 与单本书的格子一样整格缓存，扇形三本书的节点更多。
    .renderGroup(this.isCompanionLayout())
    .hitTestBehavior(this.isShelfGroupDissolving(group.groupId) ? HitTestMode.None : HitTestMode.Default)
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction((event: GestureEvent) => {
          if (this.isBookMultiSelect) return;
          this.captureContextMenuAnchor(event);
          this.pendingBookGroup = group;
          this.showBookGroupActionMenu = true;
        })
    )
    .onClick((event: ClickEvent) => this.openTileGroupPage(group.groupId, pageKey, event.windowX, event.windowY))
  }

  shelfRefreshActiveInGroup(groupId: number, pageKey: string): number {
    if (this.shelfRefreshActive.length === 0) return 0;
    const urls = new Set<string>(this.getTileGroupBooks(groupId, this.shelfBooksForPage(pageKey))
      .map((book: Book): string => book.bookUrl));
    return this.shelfRefreshActive.filter((item: ShelfRefreshActiveBook): boolean => urls.has(item.book.bookUrl)).length;
  }

  @Builder
  shelfTileSelectMark(book: Book) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.isBookSelected(book.bookUrl)) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(12)
          .fontColor(['#FFFFFF'])
      }
    }
      .width(22)
      .height(22)
      .backgroundColor(this.isBookSelected(book.bookUrl) ? this.buttonColor() :
        ThemeRuntime.glassPanelColor(this.appDarkMode))
      .border({ width: 1, color: this.isBookSelected(book.bookUrl) ? this.buttonColor() : this.glassBorderColor() })
      .borderRadius(11)
      .margin({ left: AppSpacing.SM, top: AppSpacing.SM })
  }

  @Builder
  shelfTileBook(book: Book, pageKey: string) {
    Column({ space: AppSpacing.XS }) {
      if (this.isCompanionLayout()) {
        Stack({ alignContent: Alignment.TopStart }) {
          // 书底对齐在同一条线上，高矮与斜靠各不相同，排出来错落一些。
          Stack() {
            if (this.isShelfRecord(book)) {
              this.shelfRecordSleeve(book, this.shelfCoverScope(pageKey, false), this.shelfTileBookCoverWidth(book),
                this.shelfTileBookTurn(book), true, this.isBookSelected(book.bookUrl))
            } else {
              this.shelfHardcoverBook(book, this.shelfCoverScope(pageKey, false), this.shelfTileBookCoverWidth(book),
                this.shelfTileBookCoverHeight(book), true, this.isBookSelected(book.bookUrl),
                this.shelfTileBookTurn(book), this.shelfTileBookDepth(book))
            }
          }
          .position({
            x: Math.round((this.shelfTileColumnWidth() - this.shelfItemShape(book, false).stageWidth) / 2),
            y: this.shelfTileHardcoverHeight() - this.shelfTileBookCoverHeight(book)
          })
          .rotate({ angle: this.shelfTileBookLean(book), centerX: '50%', centerY: '100%' })
          if (this.isBookMultiSelect) {
            this.shelfTileSelectMark(book)
          }
        }
        // 格子没有变换：斜靠的书按它量位置，再按上面的排版参数算封面四角（见 shelfOpeningCoverQuad）。
        .id(`${this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, false))}_slot`)
        .width('100%')
        .height(this.shelfTileHardcoverHeight() + 4)
        // 书底下要留出底板与落地投影，书名不能压在投影上。
        .margin({ bottom: AppSpacing.SM })
      } else {
      Stack({ alignContent: Alignment.TopStart }) {
        this.coverView(book, '100%', '100%', ImageFit.Cover, true, true, this.shelfCoverScope(pageKey, false),
          this.shelfTileCoverRadius(), -1, false, this.bookshelfTileCoverFrame)

        if (this.isBookMultiSelect) {
          this.shelfTileSelectMark(book)
        }

      }
      .width('100%')
      .aspectRatio(0.735)
      // 不显示边框时只在多选选中时描主题色边，否则看不出选了哪本。
      .border({
        width: this.isBookSelected(book.bookUrl) ? 2 : (this.bookshelfTileCoverFrame ? ThemeRuntime.glassBorderWidth() : 0),
        color: this.isBookSelected(book.bookUrl) ? this.accentColor() : this.glassBorderColor()
      })
      .borderRadius(this.shelfTileCoverRadius())
      .shadow(this.shelfTileFrameShadow())
      }

      Row({ space: AppSpacing.XS }) {
        if (this.isShelfRecord(book)) {
          // 唱片封套不再标“声”，书名前带一个小耳机标。
          Text() {
            SymbolSpan($r('sys.symbol.headphones'))
              .fontSize(11)
              .fontColor([this.accentColor()])
            Span(` ${this.shelfTileBookDisplayName(book)}`)
          }
          .fontSize(AppFontSize.CAPTION)
          .lineHeight(18)
          .height(36)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .textShadow(this.shelfTextHalo())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)
          .layoutWeight(1)
        } else {
          Text(this.shelfTileBookDisplayName(book))
            .fontSize(AppFontSize.CAPTION)
            .lineHeight(18)
            .height(36)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .textShadow(this.shelfTextHalo())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_WORD)
            .layoutWeight(1)
        }
      }
      .width('100%')
      .height(36)
      .alignItems(VerticalAlign.Center)

      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.checkmark_circle'))
          .fontSize(13)
          .fontColor([this.subTextColor()])
        Text(this.bookshelfShowProgressBar ? this.getReadProgressPercentText(book) : this.getShelfProgressText(book))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .textShadow(this.shelfTextHalo())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(18)
      .alignItems(VerticalAlign.Bottom)

      if (this.bookshelfShowProgressBar) {
        Progress({ value: this.getReadProgressValue(book), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(3)
          .color(this.readLineFill())
          .backgroundColor(this.readLineRest())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .id(this.shelfCardElementId(book, this.shelfCoverScope(pageKey, false)))
    .opacity(this.isShelfBookDissolving(book.bookUrl) ? 0 : 1)
    .scale({ x: this.shelfDissolveScale(book.bookUrl), y: this.shelfDissolveScale(book.bookUrl) })
    .blur(this.isShelfBookDissolving(book.bookUrl) ? 16 : 0)
    // 陪伴布局的一格有三十来个渲染节点（书口纸纹、打光渐变、两层投影、角标），展开屏一屏几十格，
    // 滑动时渲染服务每帧逐个重画，单帧 12ms 左右。整格缓存成一张图后滑动只贴图，真机降到 7ms 左右，
    // 投影也在缓存里，画面不变。格子内容变了（进度、角标、检查中）渲染服务会自己重建这张图。
    .renderGroup(this.isCompanionLayout())
    .hitTestBehavior(this.isShelfBookDissolving(book.bookUrl) ? HitTestMode.None : HitTestMode.Default)
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false })
          .onAction((event: GestureEvent) => {
            if (!this.isBookMultiSelect) {
              this.showBookActions(book, event);
            }
          }),
        TapGesture()
          .onAction((event: GestureEvent) => {
            if (this.consumeShelfSwipeClick()) {
              return;
            }
            if (this.isBookMultiSelect) {
              this.toggleSelectedBook(book.bookUrl);
              return;
            }
            const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
            this.openShelfBook(book, finger ? finger.globalX : this.contextViewportWidth / 2,
              finger ? finger.globalY : this.contextViewportHeight / 2);
          })
      ),
      GestureMask.IgnoreInternal
    )
  }

  cloudBookStatus(book: Book): string {
    const position = CloudDownloadQueue.position(this.cloudDownloadQueueRaw, `book:${book.bookUrl}`);
    if (position === 0) return this.cloudDownloadStatus || '等待下载';
    if (position > 0) return `排队 ${position}`;
    return '点击下载';
  }

  /** 单本下载后打开；连续点选多本时只下载，避免完成时抢占阅读页。 */
  async openCloudPlaceholder(book: Book, touchX: number, touchY: number): Promise<void> {
    const key = `book:${book.bookUrl}`;
    if (CloudDownloadQueue.position(this.cloudDownloadQueueRaw, key) >= 0) {
      HdsFeedback.showToast(this.cloudBookStatus(book));
      return;
    }
    const request = ++this.cloudBookOpenRequest;
    const openWhenReady = this.cloudDownloadQueueRaw === '[]';
    const context = getContext(this);
    const route = router.getState();
    try {
      const download = CloudDownloadQueue.enqueue<Book>(key, async (): Promise<Book> => {
        return await CloudAutoSync.ensureBookDownloaded(context, book,
          (done: number, total: number): void => {
            CloudDownloadQueue.status(key, total > 0 ?
              `下载 ${Math.min(100, Math.floor(done * 100 / total))}%` : '下载中');
          },
          (seconds: number): void => { CloudDownloadQueue.status(key, `${seconds}秒后继续`); });
      });
      if (!openWhenReady) HdsFeedback.showToast(`《${book.name}》已加入下载队列`);
      const ready = await download;
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      if (this.shelfComponentActive) await this.loadBooks();
      if (openWhenReady && request === this.cloudBookOpenRequest && this.shelfComponentActive &&
        router.getState().index === route.index && router.getState().path === route.path) {
        this.openShelfBook(ready, touchX, touchY);
      } else {
        HdsFeedback.showToast(`《${book.name}》下载完成`);
      }
    } catch (e) {
      const message = e instanceof Error ? e.message : '';
      HdsFeedback.showToast(message || '云端书籍下载失败，请稍后重试');
    }
  }

  /** fromHero：从书柜顶上的大书打开（其他布局的继续阅读卡片不用传，那里同一本书只有一枚封面）。 */
  openShelfBook(book: Book, touchX: number, touchY: number, fromHero: boolean = false): void {
    if (this.shelfBookRoutePending) {
      return;
    }
    this.shelfHeroOpenUrl = fromHero ? book.bookUrl : '';
    if (CloudAutoSync.isPlaceholder(book)) {
      this.openCloudPlaceholder(book, touchX, touchY);
      return;
    }
    this.cloudBookOpenRequest++;
    this.shelfLastOpenedBookUrl = book.bookUrl;
    this.shelfCarouselHeldBook = book.bookUrl;
    if (this.shelfJustImportedUrls.includes(book.bookUrl)) {
      this.shelfJustImportedUrls = this.shelfJustImportedUrls.filter((url: string): boolean => url !== book.bookUrl);
    }
    if (this.bookOpenAnimationEnabled()) {
      AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY,
        Date.now() + SHELF_COVER_OPEN_START_CAP + SHELF_COVER_OPEN_DURATION + SHELF_BOOK_MOTION_SETTLE);
      // 读完回来才挪位（playShelfReorder），阅读期间书架怎么刷新这本书都留在点开的那一格。
      BookshelfSortHelper.holdReadTime(book);
    }
    this.acknowledgeShelfBookUpdate(book, true);
    if (BookTypeSupport.isAudio(book)) {
      this.openShelfAudioBook(book);
      return;
    }
    // PDFs go straight to their own page (the text reader would first spend a database lookup on the format),
    // with the same cover-open animation parameters as other books.
    const pdf = LocalBookService.isPdfBook(book);
    ReaderOpenTrace.begin(book.bookUrl);
    this.shelfBookRoutePending = true;
    AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', true);
    let backdropWanted = false;
    let windowWidthPx = 0;
    let windowHeightPx = 0;
    if (this.bookOpenAnimationEnabled()) {
      // 位置要在点击的这一刻量，截图可以慢一步。
      const opening = this.shelfOpeningCover(book, touchX, touchY);
      AppStorage.setOrCreate<ShelfOpeningCover>(SHELF_OPENING_COVER_KEY, opening);
      // 从大书打开、关书也缩回大书的，架上预先抽出的那本不用转正。
      if (this.shelfHeroOpenUrl === book.bookUrl) this.clearShelfCasePreFace();
      else this.faceShelfCaseWhenCovered(book);
      backdropWanted = ShelfCoverLocator.usable(opening);
      windowWidthPx = Math.round(this.getUIContext().vp2px(opening.windowWidth));
      windowHeightPx = Math.round(this.getUIContext().vp2px(opening.windowHeight));
    }
    const url = pdf ? 'pages/PdfReadBook' :
      (LocalBookService.usesEpubOriginalLayout(book) ? 'pages/EpubOriginalReadBook' : 'pages/ReadBook');
    const push = (backdrop: image.PixelMap | null, pageShot: ReaderOpenSnapshot | null): void => {
      // 阅读页放大期间把这张首页图垫在整页后面，书架看起来是被翻开的书慢慢盖住，而不是一点就变成纯色。
      AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_BACKDROP_KEY, backdrop);
      // 上次关书那一页的图：阅读页第一帧就盖在正文位置，不等正文排好就开始翻开。
      AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_PAGE_SNAPSHOT_KEY, pageShot ? pageShot.pixelMap : null);
      AppStorage.setOrCreate<string>(`${SHELF_OPENING_PAGE_SNAPSHOT_KEY}Meta`,
        pageShot ? `${pageShot.meta.bookUrl}\n${pageShot.meta.identity}` : '');
      ReaderOpenTrace.mark(book.bookUrl, 'route-requested',
        `${backdrop ? 'backdrop' : 'no-backdrop'} ${pageShot ? 'page-snapshot' : 'no-page-snapshot'}`);
      // Router owns the entire shared transition, including its reverse. No intermediate overlay or timer.
      router.pushUrl({
        url: url,
        params: {
          bookUrl: book.bookUrl,
          formatChecked: 'true',
          shelfBookOpening: this.bookOpenAnimationEnabled() ? 'true' : 'false',
          shelfSharedCoverId: this.bookOpenAnimationEnabled() ? SharedElementMotion.coverId('shelf', book.origin, book.bookUrl) : ''
        }
      }).then(() => {
        this.shelfBookRoutePending = false;
      }).catch((error: Error) => {
        AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
        const stale = AppStorage.get<image.PixelMap | null>(SHELF_OPENING_BACKDROP_KEY) || null;
        AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_BACKDROP_KEY, null);
        if (stale) stale.release().catch((): void => {});
        AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_PAGE_SNAPSHOT_KEY, null);
        console.error('打开阅读页失败:', error);
        ReaderOpenTrace.cancel(book.bookUrl, 'route-failed');
        this.cancelShelfBookOpening();
      });
    };
    if (!backdropWanted) {
      this.discardShelfOpeningBackdrop();
      push(null, null);
      return;
    }
    // 两张图并行取：首页截图多半按下时已截好；上一页的图同一进程再开直接在内存里，否则解码一张 JPEG。
    const pageShot = ReaderOpenSnapshotStore.open(getContext(this), book.bookUrl, book.durChapterIndex,
      windowWidthPx, windowHeightPx, this.appDarkMode, this.themeRevision, BookshelfPage.SHELF_OPENING_BACKDROP_WAIT);
    this.takeShelfOpeningBackdrop().then((backdrop: image.PixelMap | null): void => {
      pageShot.then((shot: ReaderOpenSnapshot | null): void => push(backdrop, shot));
    }).catch((): void => push(null, null));
  }

  /**
   * 有声书直接进听书页：听书页按播放器从底部滑上来、收下去，不做封面翻开，也就不要首页截图和整页 0 时长转场。
   * 还判断不出类型的（书源没声明、第一次打开）仍走阅读页，由它查到是有声书后转过去。
   * shelfBookOpening 让听书页关闭时通知书架放开按住的阅读时间、按新进度挪位。
   */
  private openShelfAudioBook(book: Book): void {
    this.shelfBookRoutePending = true;
    AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
    this.discardShelfOpeningBackdrop();
    router.pushUrl({
      url: 'pages/AudioBook',
      params: { bookUrl: book.bookUrl, shelfBookOpening: this.bookOpenAnimationEnabled() ? 'true' : 'false' }
    }).then((): void => {
      this.shelfBookRoutePending = false;
    }).catch((error: Error): void => {
      console.error('打开听书页失败:', error);
      this.cancelShelfBookOpening();
    });
  }

  /**
   * 书籍打开动画开着且本平台做得出来。安卓上量不到封面位置（componentUtils 缺失），整页截图还会卡住渲染
   * 好几秒（ArkUI-X 截图等渲染线程超时），所以一律直接打开。
   */
  bookOpenAnimationEnabled(): boolean {
    return this.bookshelfBookOpenAnimation && !PlatformInfo.ANDROID;
  }

  /** 手指按下时先截一张首页；正在截或刚截过的沿用。 */
  prewarmShelfOpeningBackdrop(): void {
    if (!this.bookOpenAnimationEnabled() || this.shelfBookRoutePending || this.isBookMultiSelect) return;
    if (this.shelfOpeningBackdropPending &&
      Date.now() - this.shelfOpeningBackdropRequestedAt < BookshelfPage.SHELF_OPENING_BACKDROP_FRESH) {
      return;
    }
    this.discardShelfOpeningBackdrop();
    this.shelfOpeningBackdropRequestedAt = Date.now();
    this.shelfOpeningBackdropPending = this.shelfBackdropSnapshot().catch((error: Error): image.PixelMap | null => {
      console.warn('书架背景截图失败:', error);
      return null;
    });
    this.shelfOpeningBackdropDiscardTimer = setTimeout((): void => {
      this.shelfOpeningBackdropDiscardTimer = -1;
      this.discardShelfOpeningBackdrop();
    }, BookshelfPage.SHELF_OPENING_BACKDROP_FRESH + 600);
  }

  /** 丢掉提前截的图（还在截的等它回来再释放）。 */
  discardShelfOpeningBackdrop(): void {
    if (this.shelfOpeningBackdropDiscardTimer >= 0) {
      clearTimeout(this.shelfOpeningBackdropDiscardTimer);
      this.shelfOpeningBackdropDiscardTimer = -1;
    }
    const pending = this.shelfOpeningBackdropPending;
    this.shelfOpeningBackdropPending = null;
    if (pending) {
      pending.then((shot: image.PixelMap | null): void => {
        if (shot) shot.release().catch((): void => {});
      });
    }
  }

  /**
   * 点开书时拿首页截图：按下时截的还新鲜就用它，否则现截；最多等 SHELF_OPENING_BACKDROP_WAIT，
   * 超时返回 null 先推阅读页，迟到的截图直接释放。
   */
  takeShelfOpeningBackdrop(): Promise<image.PixelMap | null> {
    if (!this.shelfOpeningBackdropPending ||
      Date.now() - this.shelfOpeningBackdropRequestedAt >= BookshelfPage.SHELF_OPENING_BACKDROP_FRESH) {
      this.discardShelfOpeningBackdrop();
      this.shelfOpeningBackdropRequestedAt = Date.now();
      this.shelfOpeningBackdropPending = this.shelfBackdropSnapshot().catch((): image.PixelMap | null => null);
    }
    if (this.shelfOpeningBackdropDiscardTimer >= 0) {
      clearTimeout(this.shelfOpeningBackdropDiscardTimer);
      this.shelfOpeningBackdropDiscardTimer = -1;
    }
    const pending = this.shelfOpeningBackdropPending;
    this.shelfOpeningBackdropPending = null;
    if (!pending) return Promise.resolve(null);
    return new Promise<image.PixelMap | null>((resolve: (value: image.PixelMap | null) => void): void => {
      let settled = false;
      const timer = setTimeout((): void => {
        if (settled) return;
        settled = true;
        resolve(null);
        pending.then((shot: image.PixelMap | null): void => {
          if (shot) shot.release().catch((): void => {});
        });
      }, BookshelfPage.SHELF_OPENING_BACKDROP_WAIT);
      pending.then((shot: image.PixelMap | null): void => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        resolve(shot);
      });
    });
  }

  /**
   * 阅读页返回前问书架：这本书的封面现在在哪（读过的书会从格子移进继续阅读卡片）。量不到或不在屏幕内返回空，
   * 阅读页就退回“合上再由共享转场缩回”的老路。
   */
  locateShelfCover(bookUrl: string): ShelfOpeningCover | null {
    if (!this.shelfComponentActive || !bookUrl) return null;
    const book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    if (!book) return null;
    // 书柜里从大书打开的缩回大书；大书已经不在屏幕上（换了页、滚走了）时和架上打开的一样。
    if (this.shelfHeroOpenUrl === bookUrl && !this.shelfCaseHeroOnScreen(book)) this.shelfHeroOpenUrl = '';
    if (this.shelfHeroOpenUrl === bookUrl) this.clearShelfCaseReturn();
    else this.prepareShelfCaseReturn(book);
    const cover = this.shelfOpeningCover(book, -1, -1);
    if (cover.boundsWidth > 0 && cover.boundsHeight > 0) return cover;
    // 落点不在屏幕内：阅读页走共享转场，架上转正的那本不等它了。
    if (this.shelfCasePreFaceUrl === bookUrl) this.clearShelfCaseReturn();
    return null;
  }

  /** 书柜顶上的大书里这本书的封面整个在屏幕上。 */
  private shelfCaseHeroOnScreen(book: Book): boolean {
    if (!this.isBookcaseLayout()) return false;
    const rect = this.measureTileGroupRect(this.shelfCoverElementId(book, this.shelfCoverScope(this.shelfPageKey(), true)));
    return !!rect && rect.width > 0 && rect.height > 0 && rect.x >= 0 && rect.y >= 0 &&
      rect.x + rect.width <= this.contextViewportWidth + 1 && rect.y + rect.height <= this.contextViewportHeight + 1;
  }

  /** 阅读页扉页的书封跟书架一致：同一张图（多图取轮播正停着的那张）、同一个主题书框，没有封面时为空。 */
  shelfCoverLook(bookUrl: string): ShelfCoverLook | null {
    const book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    if (!book) return null;
    const cover: ResourceStr = this.shouldUseThemeBookCoverFor(book) ? this.themeCoverShown(book) :
      this.galleryCoverShown(book);
    return { cover: cover, frame: this.activeThemeShelfFrame() };
  }

  /** 阅读页翻开的封面与书架上看到的一致：开着主题边框时带书框，多图取轮播正停着的那张，没有封面时用首字色块。 */
  shelfOpeningCover(book: Book, touchX: number = -1, touchY: number = -1): ShelfOpeningCover {
    const opening: ShelfOpeningCover = {
      bookUrl: book.bookUrl, cover: '', frame: '', color: this.getBookColor(book.name),
      initial: book.name ? book.name.substring(0, 1) : '书',
      boundsX: 0, boundsY: 0, boundsWidth: 0, boundsHeight: 0, windowWidth: 0, windowHeight: 0, cropImage: false,
      themeCover: false
    };
    this.shelfOpeningLatest = false;
    this.measureShelfOpeningBounds(book, opening, touchX, touchY);
    // 书柜顶上的大书画的是原封面，和陪伴布局的大书一样放大、缩回，不走书脊、羊皮纸、3D 书那一套。
    const fromHero = this.isBookcaseLayout() && this.shelfOpeningLatest;
    if (!fromHero) this.applyShelfCaseOpeningBounds(book, opening);
    if (this.shouldUseThemeBookCoverFor(book)) {
      opening.cover = this.themeCoverShown(book);
      // 不显示边框时书架上的主题封面没有底色，翻开的封面也不垫，不然起步那一帧闪出一块灰。
      opening.color = opening.frameless ? '#00000000' : this.inputColor();
      opening.themeCover = true;
    } else {
      const cover = this.galleryCoverShown(book);
      opening.cover = cover ? this.imageCover(cover) : '';
      // 有图时垫和书架封面一样的底色（透明底的封面图露出来的是它）；按书名取的颜色只给没有封面的首字色块。
      if (opening.cover) opening.color = opening.frameless ? '#00000000' : this.inputColor();
    }
    // 羊皮纸书柜：翻开、合上的是抽出来时截的那张羊皮纸封面，和 3D 书、垫着的封面同一张。
    if (!fromHero && this.shelfCaseParchment() && this.shelfCaseParchmentBook === book.bookUrl &&
      this.shelfCaseParchmentFile) {
      opening.cover = `file://${this.shelfCaseParchmentFile}`;
      opening.themeCover = false;
      opening.frameless = false;
      opening.color = this.shelfCasePaper(book);
    }
    // 书柜里没有封面的书：翻开、合上的是给 3D 书现画的那张首字封面，和 3D 书、垫着的封面同一张。
    const initialUri = this.isBookcaseLayout() && !fromHero ? this.shelfCaseInitialUri(book) : '';
    if (initialUri) {
      opening.cover = initialUri;
      // 深色模式的压暗已经画在图里，阅读页不再压一遍。
      opening.themeCover = true;
    }
    // 书柜里抽出来的 3D 书、平面画法的封面、关书时垫着的平面封面都套着主题书框（见 shelfCaseFramedTexture），翻开、
    // 合上的这张也要套，不然开书起步、关书落地到 3D 书接上之间是一张光封面，框突然出现。羊皮纸书柜的书不套框。
    opening.frame = this.isBookcaseLayout() && !fromHero && this.shelfCaseParchment() ? '' : this.activeThemeShelfFrame();
    // 翻开的封面放大到整屏，用的是原图；趁阅读页还在建，先在后台解码好，首帧不在主线程解。
    SharedImageBitmaps.warm(opening.cover);
    return opening;
  }

  /**
   * 量出书架封面在窗口里的位置与窗口尺寸（vp），阅读页据此从封面处放大。
   * 同一本书可能同时出现在书架格子和继续阅读卡片里，取包含点击位置的那一枚；
   * 封面被滚出窗口或量不到时保持 0，阅读页退回到由共享转场飞封面的方式。
   */
  measureShelfOpeningBounds(book: Book, opening: ShelfOpeningCover, touchX: number, touchY: number): void {
    try {
      const ui = this.getUIContext();
      const windowRect = window.findWindow(ui.getWindowName() || '').getWindowProperties().windowRect;
      if (windowRect.width <= 0 || windowRect.height <= 0) return;
      const touchPxX = touchX >= 0 ? ui.vp2px(touchX) : -1;
      const touchPxY = touchY >= 0 ? ui.vp2px(touchY) : -1;
      let picked: componentUtils.ComponentInfo | undefined = undefined;
      let pickedLatest = false;
      const pageKey = this.shelfPageKey();
      // 点大书右边的文字、按钮时触点不在封面上，架上的书脊又排在前面：从大书打开的先认大书。
      const order: boolean[] = this.shelfHeroOpenUrl === book.bookUrl ? [true, false] : [false, true];
      for (const latest of order) {
        const rect = this.shelfCoverRect(ui, book, this.shelfCoverScope(pageKey, latest));
        if (!rect) continue;
        const x = rect.windowOffset.x;
        const y = rect.windowOffset.y;
        const width = rect.size.width;
        const height = rect.size.height;
        // 预先抽出的书靠近层端时整本往里挪，量到的是挪之前的位置，可能伸出屏幕；真正的位置由
        // shelfCasePrePulledLanding 另算，算完再看在不在屏幕内（见 applyShelfCaseOpeningBounds）。
        const shifted = !latest && this.isBookcaseLayout() && this.shelfCasePrePulled(book, pageKey);
        if (width <= 0 || height <= 0 || y < 0 || width >= windowRect.width || height >= windowRect.height ||
          y + height > windowRect.height + 1 || (!shifted && (x < 0 || x + width > windowRect.width + 1))) {
          continue;
        }
        const touched = touchPxX >= x && touchPxX <= x + width && touchPxY >= y && touchPxY <= y + height;
        if (touched || !picked) {
          picked = rect;
          pickedLatest = latest;
        }
        if (touched) break;
      }
      if (!picked) return;
      this.shelfOpeningLatest = pickedLatest;
      opening.cropImage = this.shelfCoverCropsImage(book, pageKey, pickedLatest);
      // 平铺、宽松、紧凑和“继续阅读”卡片的封面都跟“显示书籍边框”；陪伴布局的精装书不受影响。
      opening.frameless = this.bookshelfLayoutMode !== 'companion' && !this.isBookcaseLayout() &&
        !this.bookshelfTileCoverFrame;
      opening.boundsX = ui.px2vp(picked.windowOffset.x);
      opening.boundsY = ui.px2vp(picked.windowOffset.y);
      opening.boundsWidth = ui.px2vp(picked.size.width);
      opening.boundsHeight = ui.px2vp(picked.size.height);
      opening.windowWidth = ui.px2vp(windowRect.width);
      opening.windowHeight = ui.px2vp(windowRect.height);
      this.applyShelfOpeningCoverLanding(ui, book, opening, pageKey, pickedLatest);
    } catch (error) {
      // LazyForEach 已回收源节点等情况：没有位置就由共享转场飞封面。
    }
  }

  /**
   * 错落摆放的立体书：封面在窗口里是个侧转（网格里还斜靠）的四边形，按排版参数算出它的四个角（vp，左上起顺时针）。
   * 按 id 量封面节点得到的是它变换前的那块，比侧转后的封面宽、位置也偏，关书落在那上面再换成书架上的书会跳一下。
   * 锚点量的是自己没有变换的节点（网格里是书所在的格子，继续阅读卡片里是整本书的舞台），不依赖系统对变换后节点的
   * 测量口径。平放的书和其他布局返回 undefined，沿用量到的矩形。
   */
  shelfOpeningCoverQuad(ui: UIContext, book: Book, pageKey: string, latest: boolean): number[] | undefined {
    const turned = this.isCompanionLayout() ? this.bookshelfCompanionStagger : (latest && this.isBookcaseLayout());
    if (!turned) return undefined;
    const coverHeight = this.shelfItemCoverHeight(book, latest);
    const shape = this.shelfItemShape(book, latest);
    if (shape.flat || shape.coverQuad.length !== 8) return undefined;
    const coverId = this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, latest));
    let anchor: componentUtils.ComponentInfo | undefined = undefined;
    try {
      anchor = ui.getComponentUtils().getRectangleById(`${coverId}${latest ? '_stage' : '_slot'}`);
    } catch (error) {
      return undefined;
    }
    if (!anchor || anchor.size.width <= 0 || anchor.size.height <= 0) return undefined;
    let originX = ui.px2vp(anchor.windowOffset.x);
    let originY = ui.px2vp(anchor.windowOffset.y);
    let lean = 0;
    if (!latest) {
      // 与 shelfTileBook 里这本书在格子中的位置、斜靠一致。
      originX += Math.round((this.shelfTileColumnWidth() - shape.stageWidth) / 2);
      originY += this.shelfTileHardcoverHeight() - coverHeight;
      lean = this.shelfTileBookLean(book);
    }
    return ShelfBookPerspective.coverQuadInWindow(shape, coverHeight + BookshelfPage.SHELF_HARDCOVER_STAGE_PAD,
      originX, originY, lean);
  }

  /**
   * 算得出四角、且四角都在窗口里、与量到的封面是同一处时，把 bounds 换成封面实际占的那块（斜靠的书带上角度），
   * 并记下封面侧转前的宽高比，封面图的裁切才和书架上一致。
   */
  applyShelfOpeningCoverLanding(ui: UIContext, book: Book, opening: ShelfOpeningCover, pageKey: string,
    latest: boolean): void {
    const quad = this.shelfOpeningCoverQuad(ui, book, pageKey, latest);
    if (!quad) return;
    let minX = quad[0];
    let maxX = quad[0];
    let minY = quad[1];
    let maxY = quad[1];
    for (let index = 2; index < quad.length; index += 2) {
      minX = Math.min(minX, quad[index]);
      maxX = Math.max(maxX, quad[index]);
      minY = Math.min(minY, quad[index + 1]);
      maxY = Math.max(maxY, quad[index + 1]);
    }
    if (!(minX >= -1 && minY >= -1 && maxX <= opening.windowWidth + 1 && maxY <= opening.windowHeight + 1)) return;
    // 锚点量错（比如节点还没排好）时四角会落到别处，这时宁可按量到的矩形缩放。
    const centerX = (minX + maxX) / 2;
    const centerY = (minY + maxY) / 2;
    if (centerX < opening.boundsX - opening.boundsWidth || centerX > opening.boundsX + opening.boundsWidth * 2 ||
      centerY < opening.boundsY - opening.boundsHeight || centerY > opening.boundsY + opening.boundsHeight * 2) {
      return;
    }
    const lean = latest ? 0 : this.shelfTileBookLean(book);
    const landing = ShelfBookPerspective.coverLanding(quad, lean);
    if (landing[2] <= 0 || landing[3] <= 0) return;
    opening.boundsX = landing[0];
    opening.boundsY = landing[1];
    opening.boundsWidth = landing[2];
    opening.boundsHeight = landing[3];
    opening.lean = lean;
    opening.turned = true;
    opening.coverAspect = this.shelfItemCoverWidth(book, latest) / this.shelfItemCoverHeight(book, latest);
  }

  /**
   * 量位置用的元素 id 按分类页和位置区分：分类页是 Swiper 且缓存相邻页，同一本书会在“全部”和“小说”等页各有一份，
   * 继续阅读卡片里也有一份；只查当前页的格子和卡片，避免查到相邻页那份而退回旧动画。
   * 共享转场 id 各处相同：读过的书回到书架时会移进继续阅读卡片、离开格子，返回转场靠卡片那一枚接住。
   */
  shelfCoverScope(pageKey: string, latest: boolean): string {
    return `${latest ? 'latest_' : ''}${pageKey}_`;
  }

  /** 书柜顶上那一枚封面：关书挪位飞的是架上的书脊，它不跟着藏起来。 */
  isShelfCaseHeroScope(idScope: string): boolean {
    return this.isBookcaseLayout() && idScope.startsWith('latest_');
  }

  /**
   * 这枚封面在书架上是否按 ImageFit.Cover 裁切显示，与 coverView 各调用处一致：继续阅读大卡片不轮播、按 Cover；
   * 小号继续阅读格（shelfTileExpandedBook）拉伸铺满；其余格子与列表里主题封面拉伸、普通封面按 Cover。
   */
  shelfCoverCropsImage(book: Book, pageKey: string, latest: boolean): boolean {
    if (latest) return true;
    if (this.shouldUseThemeBookCoverFor(book)) return false;
    if (this.shouldShowLatestExpandedTileBook(pageKey) && !this.isLatestTileCardLarge() &&
      this.getLatestReadTileBooks(this.shelfBooksForPage(pageKey))
        .some((item: Book): boolean => item.bookUrl === book.bookUrl)) {
      return false;
    }
    return true;
  }

  /** 读过的书只在继续阅读卡片里、不在格子里，按 id 查不到时可能直接抛错；每处单独兜住，不影响另一处。 */
  shelfCoverRect(ui: UIContext, book: Book, scope: string): componentUtils.ComponentInfo | undefined {
    try {
      return ui.getComponentUtils().getRectangleById(this.shelfCoverElementId(book, scope));
    } catch (error) {
      return undefined;
    }
  }

  shelfCoverElementId(book: Book, scope: string): string {
    return `shelf_book_cover_${scope}${encodeURIComponent(book.bookUrl)}`;
  }

  hasShelfBookUpdate(book: Book): boolean {
    return ShelfUpdateBadge.has(book);
  }

  /** “最近更新”排序用的时间：只有还带更新角标的书才算，读过新章节后归 0，回到按最近阅读排的那一段。 */
  shelfUpdateSortTime(book: Book): number {
    return this.hasShelfBookUpdate(book) ? Math.max(1, BookshelfSortHelper.getBookUpdateTime(book)) : 0;
  }

  acknowledgeShelfBookUpdate(book: Book, deferVisual: boolean = false): void {
    if (!book.bookUrl) {
      return;
    }
    // Remember the click while a background refresh may still be in flight, so that refresh cannot
    // write the badge back after the user has already entered this book.
    this.shelfUpdateAcknowledgedAt.set(book.bookUrl, Date.now());
    if (this.hasShelfRefreshError(book)) {
      const bookUrl = book.bookUrl;
      if (deferVisual) {
        // 与更新角标一样等开书动作过去再改状态，免得点开时整个书架重建。
        setTimeout((): void => this.clearShelfRefreshError(bookUrl), this.shelfBookMotionDelay() + 120);
      } else {
        this.clearShelfRefreshError(bookUrl);
      }
    }
    // 库里的角标不看内存里有没有：检查更新时这本刚查到新章节只写了库，书架列表要等整轮查完才重载，
    // 这时点开书内存里还没有角标，只按内存判断就不会去清，读完回来重载就冒出来。persist 自己会先查库。
    this.persistShelfBookUpdateAcknowledgement(book.bookUrl).catch((e: Error) => {
      console.error('清除书架更新标记失败:', book.name, e);
    });
    if (!this.hasShelfBookUpdate(book)) {
      return;
    }
    if (!deferVisual) {
      this.applyShelfBookUpdateAcknowledgement(book.bookUrl);
      return;
    }
    // 点开书时立刻改内存里的书列表，路由会在建阅读页之前先把整个书架同步重建、重排（点击事件里约 20ms）。
    // 封面马上就被阅读页盖住，角标晚些去掉看不出来；若动作窗口内已从库里重载过（角标已清），这里什么都不做。
    setTimeout((): void => {
      if (!this.shelfComponentActive) return;
      this.applyShelfBookUpdateAcknowledgement(book.bookUrl);
    }, this.shelfBookMotionDelay() + 120);
  }

  private applyShelfBookUpdateAcknowledgement(bookUrl: string): void {
    const book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    if (!book || !this.hasShelfBookUpdate(book)) return;
    book.putVariable(ShelfUpdateBadge.VARIABLE, '');
    this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === bookUrl ? book : item);
    this.applyShelfScope();
    this.reloadShelfDataSources(true);
  }

  async persistShelfBookUpdateAcknowledgement(bookUrl: string): Promise<void> {
    const db = AppDatabase.getInstance();
    await db.initWithContext(getContext(this));
    const current = await db.getBook(bookUrl);
    if (!current || !this.hasShelfBookUpdate(current)) {
      return;
    }
    current.putVariable(ShelfUpdateBadge.VARIABLE, '');
    await db.updateBook(current, false, 'shelf_update_badge_acknowledged');
  }

  closeShelfBook(bookUrl: string): void {
    this.cancelShelfBookOpening();
    // 关书截图已经截完：3D 书接着的话这一格本来就按抽出的画，没接住的话书脊马上回来。
    this.shelfCaseAwayUrl = '';
    // 落地前已经换好画法、等着转开的那本（见 prepareShelfCaseReturn）接着用。
    const landing = this.shelfCaseLanding && this.shelfCaseLandUrl === bookUrl;
    if (!landing) this.shelfCaseLandUrl = '';
    if (this.loadTimer >= 0) {
      clearTimeout(this.loadTimer);
      this.loadTimer = -1;
    }
    AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY,
      Date.now() + SHELF_COVER_OPEN_DURATION + SHELF_BOOK_MOTION_SETTLE);
    this.shelfReturnMotionActive = true;
    this.lockShelfReturnScroll();
    const refresh = (): void => {
      this.shelfBookReturnRefreshTimer = -1;
      this.playShelfReorder(bookUrl)
        .catch((error: Error) => {
          console.warn('返回书架时刷新进度失败:', error);
          this.clearShelfReorderLayers();
        })
        .finally((): void => {
          // 首页盖着阅读页留下的书架截图，等这次重建画出来再揭开；挪位中途出错也照样报（已报过的再报一次无妨）。
          AppStorage.setOrCreate<number>('shelfReturnRefreshNonce', Date.now());
          BookshelfSortHelper.releaseReadTimes();
          this.shelfReturnMotionActive = false;
          this.unlockShelfReturnScroll();
          this.shelfCarouselHeldBook = '';
          // 书架已按新的阅读时间刷新，刚读完的这本自己就排在最近阅读里了。
          if (this.shelfCaseLandUrl === bookUrl) this.shelfCaseLandUrl = '';
          // 点别的书抽出时推回去的最近阅读，读完回来按新的先后再抽出来。
          this.restoreShelfCasePrePull(true);
          if (this.shelfImmersivePendingCollapse) {
            // 首页盖图在刷新通知后约 120ms 揭开，揭开后再收。
            setTimeout((): void => {
              if (this.shelfImmersivePendingCollapse && !this.shelfReturnMotionActive && this.shelfImmersiveActive()) {
                this.collapseShelfChromeForImmersive(true);
              }
            }, BookshelfPage.SHELF_RETURN_QUICK_REFRESH + 80);
          }
        });
    };
    if (this.shelfCaseReturnUrl === bookUrl && (this.shelfCasePulledUrl === bookUrl || landing)) {
      this.playShelfCaseReturn(bookUrl, (): void => {
        this.shelfBookReturnRefreshTimer = -1;
        refresh();
      });
      return;
    }
    if (this.shelfCaseReturnUrl === bookUrl && this.shelfCasePreFaceUrl === bookUrl) {
      this.playShelfCasePreReturn(bookUrl, refresh);
      return;
    }
    this.clearShelfCaseReturn();
    // This notification arrives after the cover has closed, immediately before router.back().
    // 阅读页自己缩回时（随后交来首页盖图）返回转场是 0 时长，很快就能刷新；否则等共享转场飞完，保持源节点不动。
    // 盖图在同一轮里紧接着交来，下一轮才看得到；期限仍从此刻算。
    const closedAt = Date.now();
    this.shelfBookReturnRefreshTimer = setTimeout((): void => {
      const selfClosed = !!AppStorage.get<image.PixelMap | null>('shelfReturnBackdrop');
      const refreshAt = closedAt + (selfClosed ? BookshelfPage.SHELF_RETURN_QUICK_REFRESH :
        SHELF_COVER_OPEN_DURATION + SHELF_BOOK_MOTION_SETTLE);
      AppStorage.setOrCreate<number>(SHELF_BOOK_MOTION_UNTIL_KEY, refreshAt);
      this.shelfBookReturnRefreshTimer = setTimeout(refresh, Math.max(0, refreshAt - Date.now()));
    }, 0);
  }

  /**
   * 关书落地后把读过的书挪到新位置：先用当前书架的截图盖住，在它下面放开按住的阅读时间、按新顺序重建
   * （新位置在屏幕外就先滚回顶部），再让一枚封面从原来那一格飞到新位置，截图同时淡出。
   * 位置没变、量不到、截不到图时直接刷新。首页的盖图在这之后才揭开，下面的重排与滚动都看不见。
   * 整个过程书架锁着不能滚（见 shelfReturnScrollLocked）。
   */
  async playShelfReorder(bookUrl: string): Promise<void> {
    const serial = ++this.shelfReorderSerial;
    // 后来又开了一轮（又关了一本书）时本轮停下，图层归新的那一轮管。
    const abandoned = (): boolean => serial !== this.shelfReorderSerial;
    const held = BookshelfSortHelper.heldReadTime(bookUrl);
    const book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    // 书柜里抽出着的书按书脊那一块量，抽出的整本飞过去；其他的量封面。
    const pulledFrom = held !== undefined && book ? this.shelfCasePulledSpot(book) : undefined;
    const from = pulledFrom || (held !== undefined && book ? this.measureShelfReorderCover(book, false) : undefined);
    const fromPose = from && book ? this.measureShelfReorderBook(book, false) : undefined;
    let fresh: Book | undefined = undefined;
    if (from && book) {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      fresh = await db.getBook(bookUrl) || undefined;
    }
    BookshelfSortHelper.releaseReadTimes();
    const moved = !!fresh && held !== undefined && BookshelfSortHelper.getBookReadTime(fresh) > held;
    // 等书架画完再截：刚从阅读页退回、还没画出书时截到的只有背景，盖上去就是一整屏空书架。
    const curtain = moved ? await this.snapshotTileGroupElement('bookshelf_motion_root', true) : undefined;
    if (!moved || !curtain || !book || !from || !this.shelfComponentActive) {
      this.releaseTileGroupShot(curtain);
      await this.loadBooks(true);
      // 首页盖着阅读页留下的书架截图，等这次重建画出来再揭开。
      AppStorage.setOrCreate<number>('shelfReturnRefreshNonce', Date.now());
      return;
    }
    this.shelfReorderCurtain = curtain;
    this.shelfReorderCurtainOpacity = 1;
    this.armShelfReorderCurtainWatchdog(curtain);
    this.tileGroupHiddenCovers = [bookUrl];
    await this.waitShelfFrames(1);
    await this.loadBooks(true);
    await this.waitShelfFrames(2);
    if (abandoned()) return;
    let pulledTo = pulledFrom ? this.shelfCasePulledSpot(book) : undefined;
    let to = pulledTo || this.measureShelfReorderCover(book, true);
    // 书柜按阅读状态分类时，读过的书可能已经不在这一类里：没有新位置可去，列表留在原处。
    if (!to && (this.shelfCaseStatus() === 'all' ||
      this.shelfBooksForPage(this.shelfPageKey()).some((item: Book): boolean => item.bookUrl === bookUrl))) {
      // 新位置滚出了屏幕（多半是列表往下翻过，书挪到了最前面）：截图挡着时滚回顶部再量。
      try {
        if (this.isTileLayout()) this.shelfTileScroller.scrollEdge(Edge.Top);
        else this.shelfListScroller.scrollEdge(Edge.Top);
      } catch (_) {
      }
      await this.waitShelfFrames(2);
      if (abandoned()) return;
      pulledTo = pulledFrom ? this.shelfCasePulledSpot(book) : undefined;
      to = pulledTo || this.measureShelfReorderCover(book, true);
    }
    const current = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl) || book;
    const travels = !!to && (Math.abs(to.x - from.x) > 1 || Math.abs(to.y - from.y) > 1);
    let hardcover = false;
    if (to && travels) {
      this.tileGroupFlyProgress = 0;
      const flyer = this.makeShelfReorderFlyer(current, from, to);
      // 陪伴布局飞整本立体书：两头都量得到才飞，目的地整本藏起来，不再先露出一本没有封面的空壳。
      const hardTo = fromPose ? this.measureShelfReorderBook(current, true) : undefined;
      if (fromPose && hardTo) {
        flyer.book = current;
        flyer.hardFrom = fromPose;
        flyer.hardTo = hardTo;
        hardcover = true;
        this.tileGroupFlyFront = 0;
        this.tileGroupFlyBack = 1;
        this.tileGroupHiddenBooks = [bookUrl];
      } else if (this.isBookcaseLayout()) {
        // 书柜布局飞一条和架上一样的书脊，不飞平面封面：封面裁成一条、没有书名签，落地再变回书脊会跳一下。
        // 两头一立一躺时和整本立体书一样，起点、终点的样子交替淡入淡出。
        flyer.book = current;
        flyer.spineFrom = from;
        flyer.spineTo = to;
        flyer.pulled = !!pulledFrom && !!pulledTo;
        hardcover = true;
        this.tileGroupFlyFront = 0;
        this.tileGroupFlyBack = 1;
        this.tileGroupHiddenBooks = [bookUrl];
      }
      this.tileGroupFlyers = [flyer];
    } else {
      // 位置没变（多半本来就排在最前）就没有飞行封面顶替它：趁截图还盖着先把封面放出来，
      // 否则截图淡出时露出的是一本没有封面的空书，淡完才补上。
      this.tileGroupHiddenCovers = [];
    }
    AppStorage.setOrCreate<number>('shelfReturnRefreshNonce', Date.now());
    // 首页盖图在刷新通知后 120ms 揭开，揭开时下面就是这张一模一样的截图，再开始飞。
    await new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, BookshelfPage.SHELF_REORDER_START_DELAY);
    });
    if (abandoned()) return;
    if (travels) {
      // 截图比封面早一点淡完：飞到一半时下面已经是新顺序的书架，只有这一本还在路上。
      this.getUIContext().animateTo({ duration: BookshelfPage.SHELF_REORDER_CURTAIN_FADE, curve: Curve.EaseOut },
        (): void => {
          this.shelfReorderCurtainOpacity = 0;
        });
      await new Promise<void>((resolve: () => void): void => {
        // 结束回调没来（切后台等）也不能一直等着，按时长兜底。
        const fallback = setTimeout(resolve, BookshelfPage.SHELF_REORDER_DURATION + 300);
        this.getUIContext().animateTo({ duration: BookshelfPage.SHELF_REORDER_DURATION,
          curve: curves.cubicBezierCurve(0.2, 0, 0, 1), expectedFrameRateRange: SHELF_GROUP_FRAME_RATE,
          onFinish: (): void => { clearTimeout(fallback); resolve(); } }, (): void => {
          this.tileGroupFlyProgress = 1;
        });
        if (hardcover) {
          // 起点与终点的书侧转角度、厚度不同：飞到前半程按终点样子画的那本淡入盖住，随后下面那本淡出。
          this.getUIContext().animateTo({ duration: Math.round(BookshelfPage.SHELF_REORDER_DURATION * 0.4),
            delay: Math.round(BookshelfPage.SHELF_REORDER_DURATION * 0.08), curve: Curve.EaseInOut }, (): void => {
            this.tileGroupFlyFront = 1;
          });
          this.getUIContext().animateTo({ duration: Math.round(BookshelfPage.SHELF_REORDER_DURATION * 0.3),
            delay: Math.round(BookshelfPage.SHELF_REORDER_DURATION * 0.45), curve: Curve.EaseIn }, (): void => {
            this.tileGroupFlyBack = 0;
          });
        }
      });
    } else {
      await new Promise<void>((resolve: () => void): void => {
        const fallback = setTimeout(resolve, BookshelfPage.SHELF_REORDER_CURTAIN_FADE + 300);
        this.getUIContext().animateTo({ duration: BookshelfPage.SHELF_REORDER_CURTAIN_FADE, curve: Curve.EaseOut,
          onFinish: (): void => { clearTimeout(fallback); resolve(); } }, (): void => {
          this.shelfReorderCurtainOpacity = 0;
        });
      });
    }
    if (abandoned()) return;
    // 封面先在新位置露出来，下一帧再撤飞行封面，中间不空一帧。
    this.tileGroupHiddenCovers = [];
    this.tileGroupHiddenBooks = [];
    await this.waitShelfFrames(1);
    if (serial === this.shelfReorderSerial) this.clearShelfReorderLayers();
  }

  lockShelfReturnScroll(): void {
    if (this.shelfReturnScrollLockTimer >= 0) clearTimeout(this.shelfReturnScrollLockTimer);
    this.shelfReturnScrollLocked = true;
    this.shelfReturnScrollLockTimer = setTimeout((): void => {
      this.shelfReturnScrollLockTimer = -1;
      this.shelfReturnScrollLocked = false;
    }, BookshelfPage.SHELF_RETURN_SCROLL_LOCK_MAX);
  }

  unlockShelfReturnScroll(): void {
    if (this.shelfReturnScrollLockTimer >= 0) {
      clearTimeout(this.shelfReturnScrollLockTimer);
      this.shelfReturnScrollLockTimer = -1;
    }
    this.shelfReturnScrollLocked = false;
  }

  armShelfReorderCurtainWatchdog(curtain: image.PixelMap): void {
    if (this.shelfReorderCurtainWatchdog >= 0) clearTimeout(this.shelfReorderCurtainWatchdog);
    this.shelfReorderCurtainWatchdog = setTimeout((): void => {
      this.shelfReorderCurtainWatchdog = -1;
      // 后来又盖了新的幕布就归新的那一轮管。
      if (this.shelfReorderCurtain !== curtain) return;
      console.warn('关书挪位超时，撤掉书架幕布');
      this.clearShelfReorderLayers();
    }, BookshelfPage.SHELF_REORDER_CURTAIN_MAX);
  }

  clearShelfReorderLayers(): void {
    if (this.shelfReorderCurtainWatchdog >= 0) {
      clearTimeout(this.shelfReorderCurtainWatchdog);
      this.shelfReorderCurtainWatchdog = -1;
    }
    this.tileGroupHiddenCovers = [];
    this.tileGroupHiddenBooks = [];
    this.tileGroupFlyers = [];
    this.tileGroupFlyProgress = 0;
    this.tileGroupFlyFront = 0;
    this.tileGroupFlyBack = 1;
    const shot = this.shelfReorderCurtain;
    this.shelfReorderCurtain = undefined;
    setTimeout((): void => this.releaseTileGroupShot(shot), 200);
  }

  /**
   * 这本书在当前分类页上看得见的那枚封面（相对书架根节点，vp）。同一本书可能同时在格子和继续阅读卡片里：
   * 挪位前优先取格子（点开的那一格），挪位后优先取卡片（新位置）。
   */
  measureShelfReorderCover(book: Book, preferLatest: boolean): SharedElementBounds | undefined {
    const pageKey = this.shelfPageKey();
    // 书柜顶上的大书只是另摆的一份，挪位的是架上的书脊。
    const order: boolean[] = this.isBookcaseLayout() ? [false] : (preferLatest ? [true, false] : [false, true]);
    for (const latest of order) {
      const rect = this.measureTileGroupRect(this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, latest)));
      if (rect && rect.x >= 0 && rect.y >= 0 && rect.x + rect.width <= this.contextViewportWidth + 1 &&
        rect.y + rect.height <= this.contextViewportHeight + 1) {
        return rect;
      }
    }
    return undefined;
  }

  /**
   * 陪伴布局里这本书在当前分类页上看得见的那本立体书的排版与舞台位置（相对书架根节点，vp），取法与
   * measureShelfReorderCover 相同。锚点与 shelfOpeningCoverQuad 一样量自己没有变换的节点：继续阅读卡片是整本书的舞台，
   * 网格是书所在的格子，再按 shelfTileBook 里的摆法算出舞台左上角和斜靠角度。其他布局返回 undefined。
   */
  measureShelfReorderBook(book: Book, preferLatest: boolean): TileGroupBookPose | undefined {
    if (!this.isCompanionLayout()) return undefined;
    const pageKey = this.shelfPageKey();
    const order: boolean[] = preferLatest ? [true, false] : [false, true];
    for (const latest of order) {
      const coverId = this.shelfCoverElementId(book, this.shelfCoverScope(pageKey, latest));
      const anchor = this.measureTileGroupRect(`${coverId}${latest ? '_stage' : '_slot'}`);
      if (!anchor) continue;
      const pose = new TileGroupBookPose();
      pose.coverWidth = this.shelfItemCoverWidth(book, latest);
      pose.coverHeight = this.shelfItemCoverHeight(book, latest);
      pose.angle = this.shelfItemTurn(book, latest);
      pose.depth = this.shelfItemDepth(book, latest);
      if (pose.coverWidth <= 0 || pose.coverHeight <= 0) continue;
      const shape = this.shelfItemShapeOf(book, pose.coverWidth, pose.coverHeight, pose.angle, pose.depth);
      pose.stageX = anchor.x;
      pose.stageY = anchor.y;
      if (!latest) {
        pose.stageX += Math.round((this.shelfTileColumnWidth() - shape.stageWidth) / 2);
        pose.stageY += this.shelfTileHardcoverHeight() - pose.coverHeight;
        pose.lean = this.shelfTileBookLean(book);
      }
      const stageHeight = pose.coverHeight + BookshelfPage.SHELF_HARDCOVER_STAGE_PAD;
      if (pose.stageX >= -1 && pose.stageY >= -1 && pose.stageX + shape.stageWidth <= this.contextViewportWidth + 1 &&
        pose.stageY + stageHeight <= this.contextViewportHeight + 1) {
        return pose;
      }
    }
    return undefined;
  }

  makeShelfReorderFlyer(book: Book, from: SharedElementBounds, to: SharedElementBounds): TileGroupFlyer {
    const flyer = this.makeTileGroupFlyer(book, from, to);
    if (this.shouldUseThemeBookCoverFor(book)) {
      const cover = this.themeCoverShown(book);
      if (cover) {
        flyer.cover = cover;
        flyer.fill = true;
        flyer.color = this.shelfCoverBackdropColor();
      }
    }
    return flyer;
  }

  waitShelfFrames(frames: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      let remaining = Math.max(1, frames);
      let done = false;
      const finish = (): void => {
        if (done) return;
        done = true;
        resolve();
      };
      const tick = (): void => {
        remaining--;
        if (remaining > 0) post();
        else finish();
      };
      const post = (): void => {
        try {
          this.getUIContext().postFrameCallback(new ShelfGroupNextFrame(tick));
        } catch (error) {
          finish();
        }
      };
      // 页面不在前台时帧回调不来，兜底不卡住。
      setTimeout(finish, 60 * Math.max(1, frames));
      post();
    });
  }

  cancelShelfBookOpening(): void {
    if (this.shelfBookReturnRefreshTimer >= 0) {
      clearTimeout(this.shelfBookReturnRefreshTimer);
      this.shelfBookReturnRefreshTimer = -1;
    }
    this.shelfBookRoutePending = false;
  }

  @Builder
  compactBookContent(book: Book, pageKey: string) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: AppSpacing.MD }) {
        Row() {
          // 封面高度 = 信息块高度，顶部对齐书名行、底部对齐进度条底部。
          this.coverView(book, this.shelfCoverWidth(this.shelfCompactInfoHeight()),
            this.shelfCompactInfoHeight(), ImageFit.Cover, true, true, this.shelfCoverScope(pageKey, false),
            8, -1, false, this.bookshelfTileCoverFrame)

          Column({ space: this.shelfRowSpace() }) {
            Row({ space: AppSpacing.SM }) {
              Text(this.shelfTileBookDisplayName(book))
                .fontSize(AppFontSize.BODY_LARGE)
                .lineHeight(this.shelfTitleLineHeight())
                .fontWeight(FontWeight.Bold)
                .fontColor(this.primaryTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
                // 右上角“新”标识会压到书名末尾，有标识时让出位置。
                .margin({ right: this.shouldShowShelfCardUpdateCorner(book) ? 18 : 0 })

            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(this.getShelfAuthorText(book))
              .fontSize(AppFontSize.BODY)
              .lineHeight(this.shelfTextLineHeight())
              .fontColor(this.secondaryTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')

            if (this.getShelfUpdateLineText(book)) {
              Text(this.getShelfUpdateLineText(book))
                .fontSize(AppFontSize.BODY)
                .lineHeight(this.shelfTextLineHeight())
                .fontColor(this.secondaryTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }

            // 恒定的 Blank：某本书没有更新行时由它吸收多余空间，尾部仍被顶到底部。
            Blank()

            if (this.bookshelfShowProgressBar) {
              this.readProgressPanel(book)
            } else {
              Row() {
                Text(this.getShelfProgressText(book))
                  .fontSize(AppFontSize.CAPTION)
                  .lineHeight(this.shelfSmallTextLineHeight())
                  .fontColor(this.subTextColor())
              }
            }
          }
          .layoutWeight(1)
          .height(this.shelfCompactInfoHeight())
          .margin({ left: AppSpacing.LG })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        this.bookExtraContent(book)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(AppSpacing.LG)

      if (this.shouldShowShelfCardUpdateCorner(book)) {
        this.shelfCardUpdateCorner(book)
      }
    }
    .width('100%')
  }

  @Builder
  looseBookContent(book: Book, pageKey: string) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: AppSpacing.MD }) {
        Row() {
          // 封面高度 = 信息块高度，顶部对齐书名行、底部对齐阅读进度行。
          this.coverView(book, this.shelfCoverWidth(this.shelfLooseInfoHeight()),
            this.shelfLooseInfoHeight(), ImageFit.Cover, true, true, this.shelfCoverScope(pageKey, false),
            8, -1, false, this.bookshelfTileCoverFrame)

          // 分层排：书名和作者信息贴顶，最新章节标签（进度条关着时再加进度行）贴封面底边，空白只留在中间。
          // 高度预算（封面 93）：进度条开着 = 书名两行 40 + 6 + 信息行 16 + 标签 24 = 86；
          // 关着 = 书名一行 20 + 6 + 16 + 标签 24 + 4 + 进度 19 = 89。
          Column() {
            Text(this.shelfTileBookDisplayName(book))
              .fontSize(AppFontSize.BODY_LARGE)
              .lineHeight(this.shelfTitleLineHeight())
              .fontWeight(FontWeight.Bold)
              .fontColor(this.primaryTextColor())
              .maxLines(this.bookshelfShowProgressBar ? 2 : 1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              // 右上角“新”标识会压到书名第一行末尾，有标识时书名右侧让出位置。
              .padding({ right: this.shouldShowShelfCardUpdateCorner(book) ? 18 : 0 })

            Text(this.getLooseShelfMetaText(book))
              .fontSize(AppFontSize.CAPTION)
              .lineHeight(this.shelfSmallTextLineHeight())
              .fontColor(this.subTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 6 })

            Blank()

            if (this.getShelfLatestChapterTitle(book) || BookDisplayHelper.getLastUpdateRelativeText(book)) {
              this.looseLatestChapterRow(book)
            }

            // 进度条开着时下方面板已带百分比，这里不再重复。
            if (!this.bookshelfShowProgressBar) {
              Text(this.getShelfProgressText(book))
                .fontSize(AppFontSize.BODY)
                .lineHeight(this.shelfTextLineHeight())
                .fontColor(this.secondaryTextColor())
                .maxLines(1)
                .margin({ top: this.shelfRowSpace() })
            }
          }
          .layoutWeight(1)
          .height(this.shelfLooseInfoHeight())
          .margin({ left: AppSpacing.LG })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        this.bookExtraContent(book)

        if (this.bookshelfShowProgressBar) {
          this.looseReadProgressPanel(book)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(AppSpacing.LG)

      if (this.shouldShowShelfCardUpdateCorner(book)) {
        this.shelfCardUpdateCorner(book)
      }
    }
    .width('100%')
  }

  @Builder
  bookExtraContent(book: Book) {
    if (this.bookshelfShowIntro && this.getBookIntroText(book)) {
      Text(this.getBookIntroText(book))
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .lineHeight(18)
        .maxLines(LocalBookService.isLocalBook(book) ? 2 : (this.bookshelfShowFullIntro ? 999 : 2))
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxHeight: LocalBookService.isLocalBook(book) ? 36 : 10000 })
        .clip(true)
        .width('100%')
    }

    if (this.bookshelfShowTags && this.getDisplayTags(book).length > 0) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(this.getDisplayTags(book), (tag: string, index: number) => {
          this.tagChip(tag, index, 11)
        })
      }
      .width('100%')
    }
  }

  getBookIntroText(book: Book): string {
    const rawIntro = LocalBookService.isLocalBook(book) ? book.intro : book.getDisplayIntro();
    const intro = (rawIntro || '')
      .replace(/\s+/g, ' ')
      .trim();
    if (LocalBookService.isLocalBook(book) && intro.length > 52) {
      return `${intro.substring(0, 52).trim()}…`;
    }
    return intro;
  }

  /** 书架可见时按 wanted 决定同步解码；被盖住时一律后台解码。now 为 true 时滚动中也同步（见 shelfCaseSpineJustBack）。 */
  shelfCoverSync(wanted: boolean, now: boolean = false): boolean {
    if (now) return !this.shelfCoverAsyncDecode;
    // 滚动中新露出的格子也后台解码：网格提前几行预建，解码完时格子多半还没滑进屏幕，同步解码却会把一整行书的
    // 封面挤进同一帧。关书落地、分组开合时不在滚动，照旧同步。
    return wanted && !this.shelfCoverAsyncDecode && Date.now() - this.shelfScrolledAt > 150;
  }

  /** 这本书刚从抽出的样子换回书脊：只有一两条窄书脊，当场解码。 */
  shelfCaseSpineJustBack(book: Book): boolean {
    return this.shelfCaseSpinesBack.includes(book.bookUrl) && Date.now() - this.shelfCaseSpinesBackAt < 400;
  }

  /** 书架格子里的主题封面换成缩略图的共用位图（见 ShelfCoverThumbs）；开书翻开的封面、扉页仍用原图。 */
  shelfThemeCoverImage(cover: ResourceStr): image.PixelMap | ResourceStr {
    if (typeof cover !== 'string' || this.shelfCoverThumbRevision < 0) return cover;
    return ShelfCoverThumbs.content(getContext(this), cover);
  }

  @Builder
  coverView(book: Book, width: Length, height: Length, imageFit: ImageFit, animateCovers: boolean = true, measure: boolean = true,
    idScope: string = '', radius: number = 8, spineInset: number = -1, syncDecode: boolean = false,
    backdrop: boolean = true, badges: boolean = true, typeBadge: boolean = true) {
    Stack() {
      if (this.shouldUseThemeBookCoverFor(book)) {
        if ((this.activeThemeBookCovers(book).length === 1 || !animateCovers) &&
          this.themeImageCrop(ThemeImageSlots.COVER, this.themeCoverShown(book))) {
          // 主题包动图封面取景时只记了显示区域，按区域画。不轮播的地方取轮播正停着的那张，书挪进卡片不换图。
          ThemeCroppedImage({ src: this.themeCoverShown(book),
            crop: this.themeImageCrop(ThemeImageSlots.COVER, this.themeCoverShown(book)) as ThemeImageCrop,
            syncLoad: this.shelfCoverSync(syncDecode || !this.tileGroupAwaitCovers, this.shelfCaseSpineJustBack(book)),
            onLoaded: () => this.tileGroupPendingCovers.delete(book.bookUrl),
            onFailed: () => this.tileGroupPendingCovers.delete(book.bookUrl) })
            .width(width)
            .height(height)
            .onAppear(() => {
              if (this.tileGroupAwaitCovers && !syncDecode) this.tileGroupPendingCovers.add(book.bookUrl);
            })
        } else if (this.activeThemeBookCovers(book).length === 1 || !animateCovers) {
          Image(this.shelfThemeCoverImage(this.themeCoverShown(book)))
            .width(width)
            .height(height)
            .objectFit(animateCovers ? ImageFit.Fill : imageFit)
            // 返回书架后进度变了的卡片会整体重建，封面异步加载会先空一帧；本地封面同步解码，让关书动画落地后无缝。
            // 打开分组时例外：分组页一屏的主题封面在后台解码，解码完分组页才浮起（见 afterTileGroupCoversReady）。
            .syncLoad(this.shelfCoverSync(syncDecode || !this.tileGroupAwaitCovers, this.shelfCaseSpineJustBack(book)))
            .onAppear(() => {
              if (this.tileGroupAwaitCovers && !syncDecode) this.tileGroupPendingCovers.add(book.bookUrl);
            })
            .onComplete(() => this.tileGroupPendingCovers.delete(book.bookUrl))
            .onError(() => {
              this.tileGroupPendingCovers.delete(book.bookUrl);
              ShelfCoverThumbs.failed(this.shelfThemeCoverImage(this.themeCoverShown(book)));
            })
        } else {
          Swiper() {
            ForEach(this.activeThemeBookCovers(book), (cover: ResourceStr, index: number) => {
              if (this.themeImageCrop(ThemeImageSlots.COVER, cover)) {
                ThemeCroppedImage({ src: cover, crop: this.themeImageCrop(ThemeImageSlots.COVER, cover) ?? new ThemeImageCrop(),
                  syncLoad: this.shelfCoverSync(!this.tileGroupAwaitCovers),
                  onLoaded: () => {
                    if (index === 0) this.tileGroupPendingCovers.delete(`${book.bookUrl}#theme`);
                  },
                  onFailed: () => {
                    if (index === 0) this.tileGroupPendingCovers.delete(`${book.bookUrl}#theme`);
                  } })
                  .width(width)
                  .height(height)
                  .onAppear(() => {
                    if (this.tileGroupAwaitCovers && index === 0) this.tileGroupPendingCovers.add(`${book.bookUrl}#theme`);
                  })
              } else {
                Image(this.shelfThemeCoverImage(cover))
                  .width(width)
                  .height(height)
                  .objectFit(ImageFit.Fill)
                  // 返回书架后进度变了的卡片会整体重建，封面异步加载会先空一帧；本地封面同步解码，让关书动画落地后无缝。
                  // 打开分组时改后台解码，分组页等开头显示的第一张解码完再浮起。
                  .syncLoad(this.shelfCoverSync(!this.tileGroupAwaitCovers))
                  .onAppear(() => {
                    if (this.tileGroupAwaitCovers && index === 0) this.tileGroupPendingCovers.add(`${book.bookUrl}#theme`);
                  })
                  .onComplete(() => {
                    if (index === 0) this.tileGroupPendingCovers.delete(`${book.bookUrl}#theme`);
                  })
                  .onError(() => {
                    if (index === 0) this.tileGroupPendingCovers.delete(`${book.bookUrl}#theme`);
                    ShelfCoverThumbs.failed(this.shelfThemeCoverImage(cover));
                  })
              }
            }, (cover: ResourceStr, index: number) => `${book.bookUrl}_theme_${index}_${this.themeCoverKey(cover)}`)
          }
          .width(width)
          .height(height)
          // 重建时接着上次停的那张放；点开的书在开书到挪位结束前不轮播。
          .index(this.shelfCarouselIndex(book, 'theme', this.activeThemeBookCovers(book).length))
          .onChange((index: number) => this.noteShelfCarouselIndex(book, 'theme', index))
          .autoPlay(this.shelfCarouselHeldBook !== book.bookUrl)
          .interval(this.themeBookCoverInterval(book))
          .indicator(false)
          .loop(true)
        }
      } else if (this.getShelfCoverList(book).length === 0) {
        Column() {
          Text(book.name ? book.name.substring(0, 1) : '书')
            .fontSize(28)
            .fontColor('#FFFFFF')
        }
        .width(width)
        .height(height)
        .backgroundColor(this.getBookColor(book.name))
        .justifyContent(FlexAlign.Center)
        // 首字色块不透明，深色模式调暗照旧盖一层；封面图自己用滤镜压暗（见 shelfCoverDimFilter）。
        if (this.shelfCoverDimOpacity() > 0) {
          this.shelfCoverDimLayer()
        }
      } else if (this.getShelfCoverList(book).length === 1 || !animateCovers) {
        Image(this.imageCover(this.getShelfCover(book, animateCovers)))
          .width(width)
          .height(height)
          .objectFit(imageFit)
          .colorFilter(this.shelfCoverDimFilter())
          // 分组开合时新建的封面同步解码：陪伴布局的书底板和书页先画出来，封面晚一两帧就是一本空书一闪。
          .syncLoad(this.shelfCoverSync(this.shelfCoverSyncLoad(this.imageCover(this.getShelfCover(book, animateCovers)),
            syncDecode || book.bookUrl === this.shelfLastOpenedBookUrl),
            this.shelfCaseSpineJustBack(book) && this.coverSyncLoadable(this.imageCover(this.getShelfCover(book, animateCovers)))))
          // 打开分组时分组页的封面在后台解码，解码完才淡入（见 afterTileGroupCoversReady）。
          .onAppear(() => this.noteTileGroupCoverMounted(book, this.imageCover(this.getShelfCover(book, animateCovers)),
            this.shelfCoverSyncLoad(this.imageCover(this.getShelfCover(book, animateCovers)),
            syncDecode || book.bookUrl === this.shelfLastOpenedBookUrl)))
          .onComplete(() => this.tileGroupPendingCovers.delete(book.bookUrl))
          .onError(() => this.tileGroupPendingCovers.delete(book.bookUrl))
      } else {
        Swiper() {
          ForEach(this.getShelfCoverList(book), (cover: string) => {
            Image(this.imageCover(cover))
              .width(width)
              .height(height)
              .objectFit(imageFit)
              .colorFilter(this.shelfCoverDimFilter())
              // 返回书架后进度变了的卡片会整体重建，封面异步加载会先空一帧；本地封面同步解码，让关书动画落地后无缝。
              .syncLoad(this.shelfCoverSync(this.coverSyncLoadable(this.imageCover(cover))))
          }, (cover: string) => cover)
        }
        .width(width)
        .height(height)
        .index(this.shelfCarouselIndex(book, 'gallery', this.getShelfCoverList(book).length))
        .onChange((index: number) => this.noteShelfCarouselIndex(book, 'gallery', index))
        .autoPlay(this.shelfCarouselHeldBook !== book.bookUrl)
        .interval(3500)
        .indicator(false)
        .loop(true)
      }
      // 主题边框不论封面来源都套，不跟着封面调暗：深色边框是单独画的。
      if (this.activeThemeShelfFrame()) {
        Image(this.activeThemeShelfFrame())
          .width(width)
          .height(height)
          .objectFit(ImageFit.Fill)
          // 刚关上的那本和封面同一帧画出来，不然落地、刷新重建时边框晚一两帧才出现。其余的照旧后台解码：一屏书脊
          // 宽窄不一，每种尺寸都要单独解码一次。
          .syncLoad(this.shelfCoverSync(syncDecode || book.bookUrl === this.shelfLastOpenedBookUrl,
            this.shelfCaseSpineJustBack(book)))
          .hitTestBehavior(HitTestMode.None)
      }
      if (CloudAutoSync.isPlaceholder(book) && badges) {
        // 云端占位书显示当前进度或排队位置，其他书仍可继续点选下载。书柜的书脊改在底部画小云标。
        Stack({ alignContent: Alignment.Center }) {
          if (CloudDownloadQueue.position(this.cloudDownloadQueueRaw, `book:${book.bookUrl}`) >= 0) {
            Text(this.cloudBookStatus(book))
              .fontSize(AppFontSize.MICRO)
              .fontColor('#FFFFFF')
              .maxLines(2)
              .textAlign(TextAlign.Center)
          } else {
            SymbolGlyph($r('sys.symbol.download'))
              .fontSize(16)
              .fontColor(['#FFFFFF'])
          }
        }
        .width(CloudDownloadQueue.position(this.cloudDownloadQueueRaw, `book:${book.bookUrl}`) >= 0 ?
          (typeof width === 'number' ? Math.min(width, 64) : 64) : 32)
        .height(32)
        .borderRadius(16)
        .backgroundColor('#73000000')
        .accessibilityText(`${book.name}在云端，${this.cloudBookStatus(book)}`)
      }
      // 分组卡片里的小封面（measure 为 false）不标，分组卡片的本数行另显示“N 本检查中”。
      if (measure && this.shelfRefreshActiveStart(book.bookUrl) > 0) {
        this.shelfRefreshCoverChip(book.bookUrl)
      } else if (measure && this.hasShelfRefreshError(book)) {
        this.shelfRefreshCoverError()
      }
      // 书柜的书脊太窄，四角标识放不下，更新数由书脊顶上的小红签显示。
      if (badges) {
        BookshelfCoverBadges({
          configuration: this.bookshelfCoverBadges,
          typeLabel: typeBadge ? this.bookTypeBadgeText(book) : '', typeColor: this.bookTypeBadgeColor(book),
          sourceText: LocalBookService.isLocalBook(book) ? '本地' : (book.originName || book.origin || '').trim(),
          unreadCount: book.totalChapterNum > 0 ? book.getUnreadChapterNum() : 0,
          updated: this.hasShelfBookUpdate(book), pinned: book.isPinned, offline: this.hasOfflineContent(book),
          selecting: this.isBookMultiSelect, spineInset: spineInset
        })
      }
    }
    .id(measure ? this.shelfCoverElementId(book, idScope) : '')
    .sharedTransition(measure && this.bookOpenAnimationEnabled() ? SharedElementMotion.coverId('shelf', book.origin, book.bookUrl) : '', {
      duration: SHELF_COVER_OPEN_DURATION, curve: Curve.EaseInOut, type: SharedTransitionEffectType.Exchange
    })
    .width(width)
    .height(height)
    .borderRadius(radius)
    .clip(true)
    // 关掉“显示书籍边框”时不垫底色，透明底的主题封面直接露出书架背景或卡片。
    .backgroundColor(backdrop ? this.inputColor() : Color.Transparent)
    .grayscale(CloudAutoSync.isPlaceholder(book) ? 1 : 0)
    .opacity(measure && this.tileGroupHiddenCovers.length > 0 && this.tileGroupHiddenCovers.includes(book.bookUrl) &&
      !this.isShelfCaseHeroScope(idScope) ? 0 : (CloudAutoSync.isPlaceholder(book) ? 0.6 : 1))
    .onAppear(() => this.ensureShelfBookCoverCache(book))
  }

  bookTypeBadgeText(book: Book): string {
    if (BookTypeSupport.isVideo(book)) return '视';
    if (BookTypeSupport.isAudio(book)) return '声';
    if (BookTypeSupport.isImage(book)) return '漫';
    return '书';
  }

  bookTypeBadgeColor(book: Book): string {
    if (BookTypeSupport.isVideo(book)) return '#D64560';
    if (BookTypeSupport.isAudio(book)) return '#D9822B';
    if (BookTypeSupport.isImage(book)) return '#8B5CF6';
    return '#3978C5';
  }

  /**
   * 主题封面、书架边框、文件夹插画都从主题包注册表现查，不经过任何状态变量；编辑方案增删图片后注册表已换新，
   * 不读 themeRevision 的话点“应用主题”回来书架不会重画，要重启才变。读它把这几处挂到主题重新发布上。
   */
  private themeAssetsLive(): boolean {
    return this.themeRevision >= 0;
  }

  /** 这本书的轮播现在停在第几张；没记过或张数变了从第一张开始。 */
  shelfCarouselIndex(book: Book, kind: string, count: number): number {
    const index = this.shelfCarouselShown.get(`${book.bookUrl}#${kind}`);
    return index !== undefined && index >= 0 && index < count ? index : 0;
  }

  noteShelfCarouselIndex(book: Book, kind: string, index: number): void {
    this.shelfCarouselShown.set(`${book.bookUrl}#${kind}`, index);
  }

  /** 主题封面里书架上正显示的那张（轮播停着的那张）。 */
  themeCoverShown(book: Book): ResourceStr {
    const covers = this.activeThemeBookCovers(book);
    return covers.length > 0 ? covers[this.shelfCarouselIndex(book, 'theme', covers.length)] : '';
  }

  /** 书自带或图集封面里书架上正显示的那张（未转本地的原始地址，调用方再过 imageCover）。 */
  galleryCoverShown(book: Book): string {
    const covers = this.getShelfCoverList(book);
    return covers.length > 0 ? covers[this.shelfCarouselIndex(book, 'gallery', covers.length)] : '';
  }

  /** 书架封面图下面垫的底色：同 coverView 的 backdrop，平铺类布局关掉“显示书籍边框”时不垫。 */
  shelfCoverBackdropColor(): string {
    return this.bookshelfLayoutMode !== 'companion' && !this.isBookcaseLayout() && !this.bookshelfTileCoverFrame ? '#00000000' :
      this.inputColor();
  }

  activeThemeBookCovers(book: Book): ResourceStr[] {
    if (!this.themeAssetsLive()) return [];
    const covers = ThemeBookCoverSettings.covers(book, this.appDarkMode, this.bookshelfCoverMode);
    if (this.animatedImageRevision < 0) return covers;
    const context = getContext(this);
    return covers.map((cover: ResourceStr): ResourceStr =>
      typeof cover === 'string' ? AnimatedImagePolicy.display(context, cover) : cover);
  }

  /** 深色模式调暗封面的遮罩不透明度，0 表示不调暗。 */
  shelfCoverDimOpacity(): number {
    return CoverDimSettings.opacity(this.appDarkMode, this.bookshelfDarkCoverDim, this.bookshelfDarkCoverDimLevel);
  }

  /**
   * 深色模式调暗封面图用的颜色滤镜（不调暗时是原样）。压在图片自己的颜色上：透明底的 PNG 封面盖黑色
   * 半透明层会在镂空处露出一块深色矩形。主题封面不调暗，不挂这个滤镜。
   */
  shelfCoverDimFilter(): number[] {
    return CoverDimSettings.filter(this.shelfCoverDimOpacity());
  }

  /** 只给不透明的首字色块用；封面图用 shelfCoverDimFilter。 */
  @Builder
  shelfCoverDimLayer() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('#000000')
      .opacity(this.shelfCoverDimOpacity())
      .hitTestBehavior(HitTestMode.None)
  }

  shouldUseThemeBookCover(): boolean {
    return this.themeAssetsLive() && ThemeBookCoverSettings.enabled(this.appDarkMode, this.themeBookCoverEnabled);
  }

  /** 单本书是否显示主题封面：统一封面用主题封面时除单独设置过封面的书都用，否则只在没有封面时兜底（文件夹插画仍看 shouldUseThemeBookCover）。 */
  shouldUseThemeBookCoverFor(book: Book): boolean {
    if (!this.themeAssetsLive() || BookDisplayHelper.hasCustomCover(book)) return false;
    if (this.themeBookCoverEnabled) return ThemeBookCoverSettings.enabled(this.appDarkMode, true);
    // 只给没有封面的书用主题封面：这本书取不到别的图才用。
    return this.bookshelfCoverFallback === 'theme' && ThemeBookCoverSettings.enabled(this.appDarkMode, true) &&
      this.rawShelfCoverList(book).length === 0;
  }

  /** 轮播项 key 里代表封面图本身的那段：深浅色各有一套封面的主题切换模式时，靠它让轮播换图。 */
  themeCoverKey(cover: ResourceStr): string {
    return typeof cover === 'string' ? cover : `${(cover as Resource).id}`;
  }

  themeBookCoverInterval(book: Book): number {
    return ThemeBookCoverSettings.interval(book);
  }

  /** “主题边框”开着时的书框，所有封面都套；关着或主题没有边框时为空。 */
  activeThemeShelfFrame(): ResourceStr {
    if (!this.themeAssetsLive()) return '';
    return ThemeBookCoverSettings.frameIf(this.appDarkMode, this.themeBookFrameEnabled);
  }

  /** 主题包动图封面、文件夹插画取景时记下的显示区域；没有时按原来的方式整张显示。 */
  themeImageCrop(slot: string, src: ResourceStr): ThemeImageCrop | null {
    if (!this.themeAssetsLive()) return null;
    return ThemeAssetRegistry.imageCrop(slot, src, this.appDarkMode);
  }

  /** 分组用主题文件夹插画：开着主题封面，且主题有这张图（自定义方案可以选“不用”，这时照普通分组画）。 */
  useThemeShelfFolder(): boolean {
    if (!this.shouldUseThemeBookCover()) return false;
    const folder = this.activeThemeShelfFolder();
    return typeof folder !== 'string' || folder.length > 0;
  }

  activeThemeShelfFolder(): ResourceStr {
    if (!this.themeAssetsLive()) return '';
    return ThemeAssetRegistry.themeShelfFolder(ThemeRuntime.bookTokens(this.appDarkMode).shelfFolderAssetId,
      this.appDarkMode);
  }

  /** Image 能直接加载的封面地址；加密的书源封面在解密完成前为空。 */
  imageCover(raw: string): string {
    if (this.sourceCoverRevision < 0 || this.animatedImageRevision < 0) return raw;
    const context = getContext(this);
    return AnimatedImagePolicy.display(context, BookCoverCache.displayCover(context, raw));
  }

  /** 只有本地文件和资源能同步解码：网络地址同步加载会在主线程上下载，一屏没缓存的封面就能把界面卡死。 */
  coverSyncLoadable(src: ResourceStr): boolean {
    if (typeof src !== 'string') return true;
    return !!src && !src.startsWith('http://') && !src.startsWith('https://');
  }

  shelfCoverSyncLoad(src: string, syncDecode: boolean): boolean {
    return syncDecode && this.coverSyncLoadable(src);
  }

  /**
   * 分组页建起来之前，把头几屏书的封面换成磁盘上已有的缓存。文件夹里只露三四本，其余的书架上没显示过，
   * 封面还是网络地址：建好后才换成缓存文件、一本本重新加载闪一下。只查磁盘、不下载。
   */
  warmTileGroupCovers(groupId: number): void {
    const privateScope = this.shelfScope === 'private';
    const columns = Math.max(1, this.shelfTileColumnCount());
    const rows = Math.ceil(Math.max(1, this.contextViewportHeight) / Math.max(1, this.shelfTileColumnWidth())) + 1;
    const books = this.sortBooks(this.allBooks.filter((book: Book): boolean =>
      book.group === groupId && book.isPrivate === privateScope)).slice(0, columns * rows);
    const context = getContext(this);
    let nextMap: Map<string, string> | null = null;
    for (const book of books) {
      const covers = this.rawShelfCoverList(book);
      for (let i = 0; i < covers.length; i++) {
        const raw = covers[i];
        if (!raw || (!raw.startsWith('http://') && !raw.startsWith('https://'))) continue;
        const key = this.shelfCoverKey(book, i);
        if (this.shelfCoverMap.get(key) && this.shelfCoverRawUrls.get(key) === raw) continue;
        const local = BookCoverCache.resolveCachedCover(context, raw);
        if (!local || local === raw) continue;
        if (!nextMap) nextMap = new Map(this.shelfCoverMap);
        this.shelfCoverRawUrls.set(key, raw);
        nextMap.set(key, local);
      }
    }
    if (nextMap) this.shelfCoverMap = nextMap;
  }

  rawShelfCoverList(book: Book): string[] {
    return CoverGallerySettings.getDisplayCoverList(
      book,
      this.appDarkMode,
      this.bookshelfCoverAlbums,
      this.bookshelfLightCoverAlbumId,
      this.bookshelfDarkCoverAlbumId,
      this.bookshelfCoverApplyScope,
      this.bookshelfCoverTargetBooks,
      this.bookshelfCoverMode,
      this.bookshelfCoverReplaceAlbum,
      this.bookshelfCoverAlbumMix,
      this.bookshelfCoverFallback
    );
  }

  getShelfCover(book: Book, animateCovers: boolean = true): string {
    const covers = this.getShelfCoverList(book);
    // 不轮播的地方（继续阅读卡片等）取轮播正停着的那张，书从格子挪过去不换图。
    return covers.length > 0 ? (animateCovers ? BookDisplayHelper.pickCover(covers) :
      covers[this.shelfCarouselIndex(book, 'gallery', covers.length)]) : '';
  }

  getShelfCoverList(book: Book): string[] {
    const covers = this.rawShelfCoverList(book);
    const displayCovers: string[] = [];
    for (let i = 0; i < covers.length; i++) {
      const raw = covers[i];
      const key = this.shelfCoverKey(book, i);
      const cached = this.shelfCoverRawUrls.get(key) === raw ? (this.shelfCoverMap.get(key) || '') : '';
      displayCovers.push(cached || this.shelfCoverDiskHit(raw) || raw);
    }
    return displayCovers;
  }

  /** 网络封面已缓存到磁盘时的本地地址；只查一次磁盘（不下载），查不到记为 ''，下载完由 shelfCoverMap 换上。 */
  shelfCoverDiskHit(raw: string): string {
    if (!raw || (!raw.startsWith('http://') && !raw.startsWith('https://'))) return '';
    const known = this.shelfCoverDiskHits.get(raw);
    if (known !== undefined) return known;
    let local = '';
    try {
      local = BookCoverCache.resolveCachedCover(getContext(this), raw);
    } catch (_error) {
      local = '';
    }
    if (local === raw) local = '';
    if (this.shelfCoverDiskHits.size >= 4096) this.shelfCoverDiskHits.clear();
    this.shelfCoverDiskHits.set(raw, local);
    return local;
  }

  shelfCoverKey(book: Book, index: number): string {
    return `${book.bookUrl}#${index}`;
  }

  @Builder
  tagChip(tag: string, index: number, fontSize: number) {
    Text(tag)
      .fontSize(fontSize)
      .fontColor(BookDisplayHelper.getTagTextColor(index, this.appDarkMode))
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: 3, bottom: 3 })
      .attributeModifier(BookDisplayHelper.getTagModifier(index, this.appDarkMode))
      .margin({ left: AppSpacing.XS, bottom: AppSpacing.SM })
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  actionItem(label: string, color: string, action: () => void) {
    Button(label)
      .width('100%')
      .height(44)
      .margin({ top: AppSpacing.SM })
      .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
      .fontColor(color)
      .onClick(action)
  }


  onBookshelfSystemDialogFlagChanged(): void {
    if (!this.showCacheDialog) this.cacheDialogSession.close(this.getUIContext());
    if (!this.showChapterCacheDialog) this.chapterCacheDialogSession.close(this.getUIContext());
  }

  @Builder
  cacheDialogContent() {
    Column() {
      Text(`${this.cacheTargetIsAudio() ? '下载' : '缓存'}《${this.cacheTargetBook?.name || '当前书籍'}》`)
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.MD })

      if (this.shelfCacheMenuStatus()) {
        Text(this.shelfCacheMenuStatus())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ bottom: AppSpacing.MD })
      }

      if (this.cacheChapters.length > 0) {
        CacheCoverageCard({
          darkMode: this.appDarkMode,
          fractions: CacheCoverage.fractions(this.cacheChapters),
          chapterCount: this.cacheChapters.length,
          cachedCount: CacheCoverage.cachedCount(this.cacheChapters),
          readingIndex: this.readingPositionCacheStart(),
          running: this.cacheTargetRunning(),
          progress: this.cacheProgressView,
          verb: this.cacheTargetIsAudio() ? '下载' : '缓存',
          statusOverride: this.shelfCacheStatusOverride()
        })
          .margin({ bottom: AppSpacing.XS })
      }

      if (this.cacheTargetRunning()) {
        Button(this.cacheTargetIsAudio() ? '停止下载' : '停止缓存')
          .width('100%')
          .height(44)
          .margin({ top: 10 })
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor())
          .backgroundColor(DialogStyle.tint(this.accentColor(), this.appDarkMode))
          .enabled(this.cacheStatus !== '正在停止缓存…')
          .onClick(() => this.stopCacheTargetTask())
      } else {
        this.actionItem(this.cacheTargetIsAudio() ? '下载全部音频' : '缓存全文', this.primaryTextColor(), () => {
          this.cacheWholeBook();
        })
      }
      this.readingPositionCacheItem()
      this.actionItem(this.cacheTargetIsAudio() ? '下载指定章节' : '缓存指定章节', this.primaryTextColor(), () => {
        this.showCacheDialog = false;
        this.showChapterCacheDialog = true;
        if (this.cacheTargetBook) {
          this.loadCacheChapters(this.cacheTargetBook);
        }
        this.chapterCacheDialogSession.open(this.getUIContext(), (): void => {
          this.chapterCacheDialogContent();
        }, {
          autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
          warnTag: '显示章节缓存弹窗失败:'
        });
      })
      this.actionItem(this.cacheTargetIsAudio() ? '删除已下载音频' : '清除已缓存章节', ThemeRuntime.dangerColor(this.appDarkMode), () => {
        this.clearCachedChapters();
      })

      Button('取消')
        .width('100%')
        .height(44)
        .margin({ top: 10 })
        .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
        .fontColor(this.primaryTextColor())
        .onClick(() => {
          this.closeCacheDialog();
        })
    }
    .padding({ left: 18, right: 18, top: 18, bottom: 18 })
  }

  // 与阅读页缓存弹窗的"从阅读位置缓存"一致：从这本书的阅读进度所在章缓存到末尾，已缓存的跳过。
  @Builder
  readingPositionCacheItem() {
    Button() {
      Column({ space: 1 }) {
        Text(this.cacheTargetIsAudio() ? '从阅读位置下载' : '从阅读位置缓存')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
        if (this.cacheChapters.length > 0) {
          Text(this.readingPositionCacheHint())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
      }
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height(this.cacheChapters.length > 0 ? 52 : 44)
    .margin({ top: AppSpacing.SM })
    .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
    .enabled(!this.isCacheTargetBookCaching())
    .opacity(this.isCacheTargetBookCaching() ? 0.5 : 1)
    .onClick(() => {
      this.cacheFromReadingPosition();
    })
  }

  private readingPositionCacheStart(): number {
    const index = this.cacheTargetBook?.durChapterIndex || 0;
    return Math.max(0, Math.min(index, this.cacheChapters.length - 1));
  }

  private readingPositionCacheHint(): string {
    const audio = this.cacheTargetIsAudio();
    return ReaderChapterRange.fromPositionHint(this.cacheChapters, this.readingPositionCacheStart(),
      audio ? '待下载' : '待缓存', audio ? '已全部下载' : '已全部缓存');
  }

  async cacheFromReadingPosition(): Promise<void> {
    if (Date.now() - this.cacheDialogOpenedAt < 300) return;
    const book = this.cacheTargetBook;
    if (!book) return;
    if (this.cacheChapters.length === 0 && !await this.loadCacheChapters(book)) return;
    const indexes = ReaderChapterRange.uncachedFrom(this.cacheChapters, this.readingPositionCacheStart());
    if (indexes.length === 0) {
      HdsFeedback.showToast(this.cacheTargetIsAudio() ? '阅读位置之后的章节均已下载' : '阅读位置之后的章节均已缓存');
      return;
    }
    const caching = this.isBookCaching(book);
    await this.startScopedShelfCache(indexes, '章节');
    if (!caching && this.isBookCaching(book)) this.closeCacheDialog();
  }

  @Builder
  chapterCacheDialogContent() {
    Column() {
      Row() {
        Text(this.cacheTargetIsAudio() ? '选择章节下载' : '选择章节缓存')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
        ImmersiveBackButton({
          icon: $r('sys.symbol.xmark'),
          iconOffsetX: 0,
          iconColor: this.primaryTextColor(),
          darkMode: this.appDarkMode,
          buttonSize: 40,
          containerWidth: 40,
          containerHeight: 40,
          startInset: 0,
          materialScale: 0.83,
          compactLayout: true,
          accessibilityLabel: '关闭',
          onBack: () => this.closeCacheDialog()
        })
      }
      .width('100%')
      .height(46)
      .alignItems(VerticalAlign.Center)

      if (this.cacheStatus) {
        Text(this.cacheStatus)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
          .width('100%')
          .margin({ bottom: AppSpacing.MD })
      }

      Row({ space: AppSpacing.MD }) {
        TextInput({ placeholder: '章节范围，如 1-10、1,3,5-8', text: this.cacheRangeDraft })
          .type(InputType.Normal)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.primaryTextColor())
          .placeholderColor(this.subTextColor())
          .layoutWeight(1)
          .height(42)
          .padding({ left: 10, right: 10 })
          .backgroundColor(ThemeRuntime.softFillColor(this.appDarkMode))
          .borderRadius(ThemeRuntime.mediumRadius())
          .enabled(!this.isCacheTocLoading)
          .onChange((value: string) => {
            this.cacheRangeDraft = value;
          })
        Button(this.cacheTargetIsAudio() ? '下载' : '缓存')
          .width(96)
          .height(42)
          .fontSize(AppFontSize.BODY)
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .enabled(this.cacheChapters.length > 0)
          .onClick(() => this.cacheChapterRange())
      }
      .width('100%')
      .margin({ bottom: AppSpacing.MD })

      List({ space: AppSpacing.XXS }) {
        ForEach(this.cacheChapters, (chapter: BookChapter, index: number) => {
          ListItem() {
            Row({ space: AppSpacing.MD }) {
              Text(chapter.title)
                .fontSize(AppFontSize.BODY_LARGE)
                .fontColor(chapter.cacheDate > 0 ? this.cachedChapterTextColor() : this.primaryTextColor())
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (chapter.cacheDate > 0) {
                Text(this.cacheTargetIsAudio() ? '已下载' : '已缓存')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(ThemeRuntime.successColor(this.appDarkMode))
                  .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: AppSpacing.XXS, bottom: AppSpacing.XXS })
                  .backgroundColor(ThemeRuntime.successSurfaceColor(this.appDarkMode))
                  .borderRadius(ThemeRuntime.smallRadius())
              }
            }
            .width('100%')
            .padding({ left: AppSpacing.XXS, right: AppSpacing.XXS, top: AppSpacing.LG, bottom: AppSpacing.LG })
            .onClick(() => {
              this.cacheSingleChapter(index);
            })
          }
        })
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .height(380)
    }
    .padding({ left: 18, right: 18, top: 18, bottom: 18 })
  }

  @Builder
  contextActionItem(icon: Resource, label: string, color: string, action: () => void) {
    PopupMenuAction(icon, label, color, action)
  }

  /** 长按菜单第一行：检查失败的原因，点整行去换源，右侧“忽略”只清掉这次的标记（只有一个书源时换不了）。 */
  @Builder
  shelfRefreshErrorAction(reason: string) {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(18)
        .fontColor([SHELF_REFRESH_ERROR_COLOR])
        .width(22)
      Text(`检查失败：${reason}，去换源`)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(SHELF_REFRESH_ERROR_COLOR)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text('忽略')
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(SHELF_REFRESH_ERROR_COLOR)
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(12)
        .backgroundColor('#1FE5484D')
        .onClick(() => {
          if (!this.pendingActionBook) return;
          const book = this.pendingActionBook;
          this.closeBookActions();
          this.clearShelfRefreshError(book.bookUrl);
          this.shelfRefreshFailures = this.shelfRefreshFailures.filter((item: ShelfRefreshFailure): boolean =>
            item.book.bookUrl !== book.bookUrl);
          this.reloadShelfDataSources(true);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 12, right: 8 })
    .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    .stateStyles({
      normal: {
        .backgroundColor(Color.Transparent)
      },
      pressed: {
        .backgroundColor('#1A808080')
      }
    })
    .onClick(() => {
      if (!this.pendingActionBook) return;
      const book = this.pendingActionBook;
      this.closeBookActions();
      this.openShelfChangeSource(book);
    })
  }

  /** 长按菜单的“检查更新”开关：关掉后书架刷新跳过这本，也不再标检查失败。开关只做显示，点整行切换。 */
  @Builder
  shelfCheckUpdateAction(enabled: boolean) {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.bell_slash'))
        .fontSize(18)
        .fontColor([this.primaryTextColor()])
        .width(22)
      Text('检查更新')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: enabled })
        .selectedColor(this.buttonColor())
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 8 })
    .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    .stateStyles({
      normal: {
        .backgroundColor(Color.Transparent)
      },
      pressed: {
        .backgroundColor('#1A808080')
      }
    })
    .onClick(() => {
      if (!this.pendingActionBook) return;
      const book = this.pendingActionBook;
      this.closeBookActions();
      this.setBookCanUpdate(book, !book.canUpdate);
    })
  }

  async setBookCanUpdate(book: Book, canUpdate: boolean): Promise<void> {
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const current = await db.getBook(book.bookUrl);
      if (!current) return;
      current.canUpdate = canUpdate;
      current.shelfModifiedTime = Date.now();
      if (!canUpdate) current.putVariable(SHELF_REFRESH_ERROR_VARIABLE, '');
      await db.updateBook(current, true, 'shelf_can_update');
      book.canUpdate = canUpdate;
      book.shelfModifiedTime = current.shelfModifiedTime;
      if (!canUpdate) {
        book.putVariable(SHELF_REFRESH_ERROR_VARIABLE, '');
        this.shelfRefreshFailedUrls = this.shelfRefreshFailedUrls.filter((url: string): boolean => url !== book.bookUrl);
        this.shelfRefreshFailures = this.shelfRefreshFailures.filter((item: ShelfRefreshFailure): boolean =>
          item.book.bookUrl !== book.bookUrl);
      }
      this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === book.bookUrl ? book : item);
      this.reloadShelfDataSources(true);
      HdsFeedback.showToast(canUpdate ? `《${book.name}》会参与检查更新` : `刷新书架时将跳过《${book.name}》`);
    } catch (e) {
      console.error('更新书籍检查更新开关失败:', book.name, e);
      HdsFeedback.showToast('设置失败');
    }
  }

  addEditingTag(): void {
    const tag = this.tagInput.trim();
    if (!tag || this.editingTags.includes(tag)) {
      this.tagInput = '';
      return;
    }
    this.editingTags = [...this.editingTags, tag];
    this.tagInput = '';
  }

  removeEditingTag(tag: string): void {
    this.editingTags = this.editingTags.filter(item => item !== tag);
  }

  async saveCustomTags(): Promise<void> {
    if (!this.pendingActionBook) return;
    this.addEditingTag();
    const book = this.pendingActionBook;
    const sourceTags = BookDisplayHelper.splitTags(book.kind, '');
    const customTags = this.editingTags.filter(tag => !sourceTags.includes(tag));
    const hiddenTags = sourceTags
      .filter(tag => !this.editingTags.includes(tag))
      .map(tag => `!${tag}`);
    book.customTag = BookDisplayHelper.joinTags([...customTags, ...hiddenTags]);
    await this.updateShelfBook(book);
    // 标签和书籍标记共用一套：这部作品有标记时一并改掉。
    await BookMarkService.syncTagsFromShelf(book);
    this.closeTagDialog();
    HdsFeedback.showToast('标签已保存');
  }

  closeEditBookInfoDialog(): void {
    this.showEditBookInfoDialog = false;
    this.editBookInfoDialogSession.close(this.getUIContext());
    this.editingBookName = '';
    this.editingBookAuthor = '';
    this.editingBookIntro = '';
    this.editingIntroFilledText = '';
    this.editingIntroFilledSource = '';
    this.pendingActionBook = null;
  }

  /** 编辑框里的简介和导入时解析出的一样（或清空）就不另存；改过的存进自定义简介，来源只在没再改动时保留。 */
  applyEditedIntro(book: Book): void {
    const intro = NetworkIntroSearch.normalizeManual(this.editingBookIntro);
    const original = NetworkIntroSearch.cleanIntro(book.intro);
    if (intro === (book.customIntro || original)) return;
    if (!intro || intro === original) {
      book.customIntro = '';
      book.putVariable(CUSTOM_INTRO_SOURCE_KEY, '');
      return;
    }
    let source = '';
    if (intro === NetworkIntroSearch.normalizeManual(this.editingIntroFilledText)) {
      source = this.editingIntroFilledSource;
    }
    book.customIntro = intro;
    book.putVariable(CUSTOM_INTRO_SOURCE_KEY, source);
  }

  async saveLocalBookInfo(): Promise<void> {
    const target = this.pendingActionBook;
    const name = this.editingBookName.trim();
    const author = this.editingBookAuthor.trim();
    if (!target || !LocalBookService.isLocalBook(target)) {
      this.closeEditBookInfoDialog();
      return;
    }
    if (!name) {
      HdsFeedback.showToast('书名不能为空');
      return;
    }
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const book = await db.getBook(target.bookUrl);
      if (!book || !LocalBookService.isLocalBook(book)) {
        HdsFeedback.showToast('书籍已不在书架中');
        this.closeEditBookInfoDialog();
        return;
      }
      book.name = name;
      book.author = author;
      this.applyEditedIntro(book);
      book.putVariable('localMetadataCustomized', '1');
      book.putVariable('localCustomName', name);
      book.putVariable('localCustomAuthor', author);
      await db.updateBook(book);
      await db.updateBookBookmarkMetadata(book.bookUrl, name, author);
      this.allBooks = this.allBooks.map((item: Book) => item.bookUrl === book.bookUrl ? book : item);
      this.applyShelfScope();
      this.closeEditBookInfoDialog();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('书籍信息已保存');
    } catch (e) {
      console.error('保存本地书籍信息失败:', e);
      HdsFeedback.showToast('保存失败');
    }
  }

  /** 有声书的"缓存"是把音频下载到本地，界面文字跟着改成"下载"。 */
  cacheTargetIsAudio(): boolean {
    return !!this.cacheTargetBook && BookTypeSupport.isAudio(this.cacheTargetBook);
  }

  /** "N章已缓存 M章待缓存"；有声书说已下载。 */
  cacheSummaryText(chapters: BookChapter[]): string {
    const cachedCount = this.countCachedChapters(chapters);
    const word = this.cacheTargetIsAudio() ? '下载' : '缓存';
    return `${cachedCount}章已${word} ${chapters.length - cachedCount}章待${word}`;
  }

  private showCacheFeedback(message: string): void {
    HdsFeedback.showToast(message);
  }

  async openCacheDialog(book: Book): Promise<void> {
    this.cacheTargetBook = book;
    this.cacheChapters = [];
    this.cacheStatus = this.isBookCaching(book) ? this.currentFullTextCacheDialogStatus(book) : '正在加载目录...';
    const runningTask = this.getShelfFullTextCacheTask(book.bookUrl);
    this.cacheProgressView = runningTask ? runningTask.progress.view(true) : new CacheProgressView();
    this.cacheRangeDraft = '';
    this.cacheDialogOpenedAt = Date.now();
    this.showCacheDialog = true;
    this.cacheDialogSession.open(this.getUIContext(), (): void => {
      this.cacheDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示缓存弹窗失败:'
    });
    // The catalog is loaded even while a background task runs so the panel can show which chapters
    // are already cached; the task uses its own engine, so this cannot disturb it.
    this.loadCacheChapters(book);
  }

  applyShelfScope(invalidatePages: boolean = true): void {
    if (invalidatePages) this.shelfCategoryRevision++;
    this.refreshShelfTypeTabs();
    this.books = this.sortBooks(this.booksForShelfScope(this.shelfScope));
    if (this.books.length === 0) {
      this.showShelfMoreMenu = false;
    }
  }

  /**
   * 按普通书架（当前分组）里实际有的类型重建分类栏。当前类型没书时只在显示上回到第一项
   * （见 activeShelfTypeTab），不改写用户选的类型：书架数据一时不全也不会把选择丢掉。
   * 关闭“书籍分类”时只有“全部”一页；关闭“显示全部分类”时去掉“全部”，一本书都没有时仍留着它当空页。
   */
  refreshShelfTypeTabs(): void {
    let ids: string[] = ['all'];
    if (this.bookshelfTypeCategoryEnabled && (!this.shelfCaseTabsOn() || this.shelfCaseTabsByType())) {
      const present: boolean[] = BookshelfPage.TYPE_TAB_IDS.map((): boolean => false);
      for (const book of this.allBooks) {
        if (!book.isPrivate && this.matchesShelfGroup(book, this.shelfBaseGroupId())) {
          present[BookshelfPage.TYPE_TAB_IDS.indexOf(this.shelfBookType(book))] = true;
        }
      }
      const typeIds: string[] = BookshelfPage.TYPE_TAB_IDS.filter((_id: string, index: number) =>
        index === 0 ? this.bookshelfShowAllTypeTab : present[index]);
      if (typeIds.length > 0) ids = typeIds;
    }
    if (ids.join(',') !== this.shelfTypeTabIds.join(',')) {
      this.shelfTypeTabIds = ids;
    }
  }

  /** 实际显示的分类：选中的类型不在分类栏里时按第一项（通常是“全部”）显示。 */
  activeShelfTypeTab(): string {
    return this.shelfTypeTabIds.indexOf(this.shelfTypeTab) >= 0 ? this.shelfTypeTab : (this.shelfTypeTabIds[0] || 'all');
  }

  /** 标题旁的书本数；隐私书架不在分类栏里，在这里标出当前位置。 */
  shelfHeaderCountText(): string {
    const count = this.books.length > 0 ? `${this.books.length}本` : '分组';
    return this.shelfScope === 'private' ? `隐私 · ${count}` : count;
  }

  shelfScopeEmptyHint(pageKey: string = this.shelfPageKey()): string {
    if (this.shelfAppliedSearchKeyword) {
      const hint = `没有找到与“${this.shelfSearchKeyword.trim()}”相关的书籍`;
      return this.shelfFilterKeyList().length > 0 ? `${hint}，也可以清除筛选条件再试` : hint;
    }
    if (pageKey === 'private') {
      return '长按书籍并选择“标记为隐私”，即可移入隐私书架';
    }
    if (this.shelfFilterKeyList().length > 0) {
      return '没有符合筛选条件的书籍，可在右上角筛选里调整';
    }
    if (this.shelfNarrowed(pageKey)) {
      const status = this.shelfCaseStatus();
      return status === 'unread' ? '书都翻开过了，没有未读的' :
        (status === 'done' ? '读完的书会放在这里' : '还没有在读的书，挑一本开始吧');
    }
    return WebParseSettingsStore.enabled() ? '搜索书籍或添加本地书籍吧' : '添加本地书籍吧';
  }

  booksForShelfScope(scope: string): Book[] {
    return this.allBooks.filter((book: Book) => this.isInShelfView(book, scope) &&
      this.matchesShelfFilters(book) && this.matchesShelfSearch(book) &&
      (scope === 'private' || this.matchesShelfCaseStatus(book)));
  }

  /** 当前书架页（普通/隐私、分组、分类栏类型）里的书，不看筛选和关键词。 */
  isInShelfView(book: Book, scope: string): boolean {
    const privateScope = scope === 'private';
    // 隐私书籍只出现在隐私书架里；隐私书架关闭后它们继续隐藏。
    if (book.isPrivate !== privateScope || !this.matchesShelfGroup(book)) return false;
    const typeTab = this.activeShelfTypeTab();
    return privateScope || typeTab === 'all' || this.shelfBookType(book) === typeTab;
  }

  matchesShelfGroup(book: Book, groupId: number = this.activeShelfGroupId): boolean {
    return groupId === 0 || (groupId === -1 ? book.group <= 0 : book.group === groupId);
  }

  /** 书架底层显示的分组：平铺布局打开分组页时停在进入前的分组上，分组页另成一层。 */
  shelfBaseGroupId(): number {
    return this.isTileGroupPage() ? this.tileGroupBaseGroupId : this.activeShelfGroupId;
  }

  /** 分组页那一层的分类页键 `g<分组>:<类型>`；书架底层直接用类型（或 'private'）作键。 */
  tileGroupPageKey(groupId: number): string {
    return `g${groupId}:${this.shelfScope === 'private' ? 'private' : this.activeShelfTypeTab()}`;
  }

  tileGroupLayerKey(): string {
    return this.tileGroupPageKey(this.tileGroupLayerGroupId);
  }

  tileGroupLayerName(): string {
    const group = this.shelfGroups.find((item: BookGroup) => item.groupId === this.tileGroupLayerGroupId);
    return group ? group.groupName : '书籍分组';
  }

  isTileGroupPageKey(key: string): boolean {
    return /^g\d+:/.test(key);
  }

  /** 这个分类页显示的分组：分组页的键里带着分组，其余是书架底层的分组。 */
  pageGroupId(key: string): number {
    return this.isTileGroupPageKey(key) ? Number(key.substring(1, key.indexOf(':'))) : this.shelfBaseGroupId();
  }

  pageTypeKey(key: string): string {
    return this.isTileGroupPageKey(key) ? key.substring(key.indexOf(':') + 1) : key;
  }

  /** 与书籍角标同一优先级：视频 > 有声 > 漫画 > 小说。 */
  shelfBookType(book: Book): string {
    if (BookTypeSupport.isVideo(book)) return 'video';
    if (BookTypeSupport.isAudio(book)) return 'audio';
    if (BookTypeSupport.isImage(book)) return 'image';
    return 'text';
  }

  shelfTypeTabLabel(type: string): string {
    if (type === 'text') return '小说';
    if (type === 'image') return '漫画';
    if (type === 'audio') return '有声书';
    if (type === 'video') return '视频';
    return '全部';
  }

  shelfFilterKeyList(): string[] {
    if (!this.shelfFilterKeys) {
      return [];
    }
    return BookshelfPage.canonicalShelfFilterKeys(this.shelfFilterKeys.split(','));
  }

  /** 固定键按 FILTER_GROUPS 的顺序排在前，标签、书源键按选中先后排在后，去重并丢掉不认识的键。 */
  static canonicalShelfFilterKeys(keys: string[]): string[] {
    const result: string[] = [];
    BookshelfPage.FILTER_GROUPS.forEach((group: string[]) => {
      group.forEach((key: string) => {
        if (keys.indexOf(key) >= 0) result.push(key);
      });
    });
    keys.forEach((key: string) => {
      if (BookshelfPage.isDynamicShelfFilterKey(key) && result.indexOf(key) < 0) result.push(key);
    });
    return result;
  }

  static isDynamicShelfFilterKey(key: string): boolean {
    return (key.startsWith(SHELF_FILTER_TAG_PREFIX) && key.length > SHELF_FILTER_TAG_PREFIX.length) ||
      (key.startsWith(SHELF_FILTER_ORIGIN_PREFIX) && key.length > SHELF_FILTER_ORIGIN_PREFIX.length);
  }

  static shelfFilterKeyFor(prefix: string, value: string): string {
    return `${prefix}${encodeURIComponent(value)}`;
  }

  /** 标签、书源键里的名字；固定键原样返回。 */
  static shelfFilterKeyValue(key: string): string {
    const prefix = key.startsWith(SHELF_FILTER_TAG_PREFIX) ? SHELF_FILTER_TAG_PREFIX :
      (key.startsWith(SHELF_FILTER_ORIGIN_PREFIX) ? SHELF_FILTER_ORIGIN_PREFIX : '');
    if (!prefix) return key;
    try {
      return decodeURIComponent(key.substring(prefix.length));
    } catch (e) {
      return key.substring(prefix.length);
    }
  }

  /** 键所属的组：固定组用下标，标签为 'tag'，书源为 'origin'。 */
  static shelfFilterGroupOf(key: string): string {
    if (key.startsWith(SHELF_FILTER_TAG_PREFIX)) return 'tag';
    if (key.startsWith(SHELF_FILTER_ORIGIN_PREFIX)) return 'origin';
    const index = BookshelfPage.FILTER_GROUPS.findIndex((group: string[]) => group.indexOf(key) >= 0);
    return `${index}`;
  }

  /**
   * 同一组里选的多项取并集，各组之间取交集；某组一项都没选就不按这组限制。
   * 例：网络 + 已完结 = 网络书里已完结的；网络 + 本地 = 不限来源；标签选“玄幻”“都市”= 带其中任一个标签。
   */
  matchesShelfFilters(book: Book): boolean {
    const keys = this.shelfFilterKeyList();
    if (keys.length === 0) {
      return true;
    }
    const groups: string[] = [];
    keys.forEach((key: string) => {
      const group = BookshelfPage.shelfFilterGroupOf(key);
      if (groups.indexOf(group) < 0) groups.push(group);
    });
    const now = Date.now();
    return groups.every((group: string) => keys.some((key: string) =>
      BookshelfPage.shelfFilterGroupOf(key) === group && this.matchesShelfFilterKey(key, book, now)));
  }

  matchesShelfFilterKey(key: string, book: Book, now: number): boolean {
    if (key.startsWith(SHELF_FILTER_TAG_PREFIX)) {
      return BookDisplayHelper.getBookTags(book).indexOf(BookshelfPage.shelfFilterKeyValue(key)) >= 0;
    }
    if (key.startsWith(SHELF_FILTER_ORIGIN_PREFIX)) {
      return this.shelfBookOriginName(book) === BookshelfPage.shelfFilterKeyValue(key);
    }
    if (key === 'network' || key === 'local') return (LocalBookService.isLocalBook(book) ? 'local' : 'network') === key;
    if (key === 'finished' || key === 'ongoing') return (this.isShelfBookFinished(book) ? 'finished' : 'ongoing') === key;
    const markIndex = BookshelfPage.FILTER_MARK_KEYS.indexOf(key);
    if (markIndex >= 0) return this.shelfBookMarkStatus(book) === BookshelfPage.FILTER_MARK_STATUSES[markIndex];
    if (BookshelfPage.FILTER_PROGRESS_KEYS.indexOf(key) >= 0) return this.shelfReadProgressKey(book) === key;
    if (key === 'updated') return this.hasShelfBookUpdate(book);
    const readTime = this.getBookReadTime(book);
    if (key === 'read7d') return readTime > 0 && now - readTime <= 7 * SHELF_DAY_MS;
    if (key === 'read30d') return readTime > 0 && now - readTime <= 30 * SHELF_DAY_MS;
    if (key === 'stale90d') {
      // 从没打开过的书按加入书架的时间算，方便一起清理放了很久没看的书。
      const lastTouched = readTime > 0 ? readTime : this.getBookAddTime(book);
      return lastTouched <= 0 || now - lastTouched > 90 * SHELF_DAY_MS;
    }
    return false;
  }

  /** 书源筛选只看网络书，按书源名归并；本地书的书源名是文件来源，不参与。 */
  shelfBookOriginName(book: Book): string {
    if (LocalBookService.isLocalBook(book)) return '';
    return (book.originName || book.origin || '').trim();
  }

  /** 当前书架页里出现过的标签，按本数从多到少；已选但当前页没有的标签也留着，方便取消。 */
  shelfTagFilterOptions(): ShelfFilterOption[] {
    return this.buildShelfFilterOptions(SHELF_FILTER_TAG_PREFIX, (book: Book) => BookDisplayHelper.getBookTags(book));
  }

  shelfOriginFilterOptions(): ShelfFilterOption[] {
    return this.buildShelfFilterOptions(SHELF_FILTER_ORIGIN_PREFIX, (book: Book) => {
      const name = this.shelfBookOriginName(book);
      return name ? [name] : [];
    });
  }

  buildShelfFilterOptions(prefix: string, valuesOf: (book: Book) => string[]): ShelfFilterOption[] {
    const counts: Map<string, number> = new Map();
    this.allBooks.forEach((book: Book) => {
      if (!this.isInShelfView(book, this.shelfScope)) return;
      const seen: string[] = [];
      valuesOf(book).forEach((raw: string) => {
        const value = raw.trim();
        if (!value || seen.indexOf(value) >= 0) return;
        seen.push(value);
        counts.set(value, (counts.get(value) || 0) + 1);
      });
    });
    this.shelfFilterKeyList().forEach((key: string) => {
      if (key.startsWith(prefix)) {
        const value = BookshelfPage.shelfFilterKeyValue(key);
        if (!counts.has(value)) counts.set(value, 0);
      }
    });
    const options: ShelfFilterOption[] = [];
    counts.forEach((count: number, value: string) => {
      const option = new ShelfFilterOption();
      option.key = BookshelfPage.shelfFilterKeyFor(prefix, value);
      option.label = value;
      option.count = count;
      options.push(option);
    });
    options.sort((a: ShelfFilterOption, b: ShelfFilterOption) => b.count !== a.count ? b.count - a.count :
      compareText(a.label, b.label, 'zh-Hans-CN-u-co-pinyin'));
    return options;
  }

  /** 与书籍卡片上的“未读 / N章未读 / 已读完”一致。 */
  shelfReadProgressKey(book: Book): string {
    if (!Book.hasStartedReading(book)) {
      return 'unread';
    }
    return this.getReadProgressValue(book) >= 100 ? 'readDone' : 'reading';
  }

  /** 转小写、去掉首尾空白、中间连续空白并成一个空格；空格分开的每个词都要命中。 */
  static normalizeShelfSearchText(text: string): string {
    return (text || '').trim().toLowerCase().split(/\s+/).filter((term: string) => term.length > 0).join(' ');
  }

  /** 关键词按书名、作者、书源名和标签（含自定义标签）匹配，不区分大小写，忽略字段里的空白。 */
  matchesShelfSearch(book: Book): boolean {
    const keyword = this.shelfAppliedSearchKeyword;
    if (!keyword) {
      return true;
    }
    const fields: string[] = [book.name || '', book.author || '', book.originName || '',
      ...BookDisplayHelper.getBookTags(book)];
    const text = fields.join('|').toLowerCase().replace(/\s+/g, '');
    return keyword.split(' ').every((term: string) => text.indexOf(term) >= 0);
  }

  onShelfSearchKeywordChanged(): void {
    if (this.shelfSearchApplyTimer >= 0) {
      clearTimeout(this.shelfSearchApplyTimer);
      this.shelfSearchApplyTimer = -1;
    }
    // 清空时立即恢复全部书籍；打字时等输入停顿再筛。
    if (!this.shelfSearchKeyword.trim()) {
      this.applyShelfSearchKeyword();
      return;
    }
    this.shelfSearchApplyTimer = setTimeout(() => {
      this.shelfSearchApplyTimer = -1;
      this.applyShelfSearchKeyword();
    }, SHELF_SEARCH_APPLY_DELAY_MS);
  }

  applyShelfSearchKeyword(): void {
    const next = BookshelfPage.normalizeShelfSearchText(this.shelfSearchKeyword);
    if (next === this.shelfAppliedSearchKeyword) {
      return;
    }
    this.shelfAppliedSearchKeyword = next;
    this.applyShelfScope();
    this.reloadShelfDataSources(true);
    this.refreshShelfCoverCache(this.books);
    this.scrollShelfToTop();
  }

  scrollShelfToTop(): void {
    try {
      if (this.isTileLayout()) {
        this.shelfTileScroller.scrollEdge(Edge.Top);
      } else {
        this.shelfListScroller.scrollEdge(Edge.Top);
      }
    } catch (e) {
      // 筛完没有书时列表不在，滚动控制器没挂上，不需要滚。
    }
  }

  openShelfSearch(): void {
    this.showShelfFilterMenu = false;
    if (this.shelfSearchActive) {
      this.getUIContext().getFocusController().requestFocus(SHELF_SEARCH_INPUT_KEY);
      return;
    }
    this.dropShelfCaseBook();
    this.getUIContext().animateTo({
      duration: 240,
      curve: Curve.EaseOut,
      onFinish: (): void => {
        // 等搜索栏展开后再唤起键盘，避免键盘挤压布局打断入场动画。
        if (this.shelfComponentActive && this.shelfSearchActive) {
          this.getUIContext().getFocusController().requestFocus(SHELF_SEARCH_INPUT_KEY);
        }
      }
    }, (): void => {
      this.shelfSearchActive = true;
    });
  }

  closeShelfSearch(): void {
    this.dropShelfCaseBook();
    this.getUIContext().getFocusController().clearFocus();
    this.shelfSearchKeyword = '';
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, (): void => {
      this.shelfSearchActive = false;
    });
  }

  /** 来源只筛了本地时，下拉刷新改为重新扫描本地书。 */
  shelfShowsLocalOnly(): boolean {
    const keys = this.shelfFilterKeyList();
    return this.shelfScope !== 'private' && keys.indexOf('local') >= 0 && keys.indexOf('network') < 0;
  }

  /** 书架结果缓存按完整筛选条件区分；单本书的节点身份不跟着分类改变。 */
  shelfViewKey(): string {
    return `${this.shelfScope}-${this.activeShelfTypeTab()}-${this.shelfFilterKeys}-${this.shelfAppliedSearchKeyword}` +
      `-${this.shelfCaseStatus()}`;
  }

  shelfBookViewPrefix(layout: string): string {
    // 同一本书跨分类、筛选保留已解码封面；普通/隐私书架和不同布局仍隔离。
    return `${layout}_${this.shelfScope}`;
  }

  shelfCategoryPage(key: string): ShelfCategoryPage {
    const pages = this.isTileGroupPageKey(key) ? this.tileGroupPages : this.shelfCategoryPages;
    let page = pages.get(key);
    if (!page) {
      page = new ShelfCategoryPage();
      pages.set(key, page);
    }
    const groupId = this.pageGroupId(key);
    const type = this.pageTypeKey(key);
    const privateAllowed = this.privateShelfEnabled &&
      (!this.privateShelfHasPassword || this.privateShelfRevealed || this.shelfScope === 'private');
    const signature = `${this.shelfCategoryRevision}:${groupId}:${this.sortMode}:` +
      `${this.bookshelfLayoutMode}:${this.bookshelfLastReadPinMode}:${this.bookshelfLastReadPinCount}:` +
      `${this.isBookMultiSelect}:${this.multiSelectExpandFolders}:${this.shelfFilterKeys}:${this.bookshelfTileGroupMode}:` +
      `${this.shelfAppliedSearchKeyword}:${privateAllowed}` +
      (this.shelfCaseTabsOn() ? `:${this.shelfCaseTabsByType() ? 'type' : this.shelfCaseStatus()}` : '') +
      (this.isBookcaseLayout() ? `:${Math.round(this.shelfTileViewportWidth)}` : '') +
      // 顶部一排插在哪一格要按列数算，列数变了重排。
      (this.tileGroupRowMode() ? `:c${this.shelfTileColumnCount()}` : '');
    if (signature !== page.signature) {
      page.signature = signature;
      page.baseBooks = type === 'private' && !privateAllowed ? [] : this.sortBooks(this.allBooks.filter((book: Book): boolean =>
        book.isPrivate === (type === 'private') && this.matchesShelfGroup(book, groupId) &&
        (type === 'all' || type === 'private' || this.shelfBookType(book) === type) &&
        this.matchesShelfFilters(book) && this.matchesShelfSearch(book)));
      page.books = type === 'private' || this.shelfCaseStatus() === 'all' ? page.baseBooks :
        page.baseBooks.filter((book: Book): boolean => this.matchesShelfCaseStatus(book));
      this.countShelfCaseTabs(page, groupId, type);
      page.rowGroups = [];
      page.rootBookCount = 0;
      if (!this.isTileLayout()) page.listSource.replace(page.books, true);
      else if (this.isBookcaseLayout()) {
        const plan = this.packShelfCase(page.books, key);
        this.shelfCaseSource(page).replace(plan.rows, plan.planner);
        this.checkShelfCaseSeat();
      }
      else if (this.shouldUseMultiSelectSections(key)) {
        page.entrySource.replace(this.getMultiSelectSectionEntries(page.books, key), true);
      } else if (this.shouldUseTileGroupFolders(key)) {
        let entries = this.getSortedTileRootEntries(page.books, this.sortMode, key);
        if (this.tileGroupRowMode()) {
          // 顶部一排：文件夹按同样的排序（置顶在前）摆进横排，横排作为整行条目插在置顶的书后面。
          page.rowGroups = entries.filter((entry: ShelfTileSortEntry): boolean => entry.kind === 'group' && !!entry.group)
            .map((entry: ShelfTileSortEntry): BookGroup => entry.group as BookGroup);
          entries = entries.filter((entry: ShelfTileSortEntry): boolean => entry.kind !== 'group');
          if (page.rowGroups.length > 0) {
            const pageBooks = page.books;
            const row = new ShelfTileSortEntry();
            row.kind = 'grouprow';
            // 横排整格复用，键里带上各分组的名字、置顶、本数和角标，变了才重建。
            row.key = `grouprow_${key}_` + page.rowGroups.map((group: BookGroup): string =>
              `${group.groupId}.${group.groupName}.${group.pinned ? 1 : 0}.` +
                `${this.getTileGroupBooks(group.groupId, pageBooks).length}.${this.tileGroupBadgeText(group.groupId, key)}`)
              .join(',');
            const rowIndex = this.tileGroupRowInsertIndex(entries, page.books, key);
            entries.splice(rowIndex, 0, row);
            // 横排下面“书籍”标题数的是排在它后面的书；置顶的书和上次阅读置顶在横排上面。
            page.rootBookCount = entries.length - rowIndex - 1;
            row.key += `_${page.rootBookCount}`;
          }
        }
        page.entrySource.replace(entries, true);
      } else page.tileSource.replace(this.getTileBooksWithoutLatest(page.books,
        this.getLatestReadTileBooks(page.books), key), true);
    }
    if (key === this.shelfPageKey()) {
      this.shelfListScroller = page.listScroller;
      this.shelfTileScroller = page.tileScroller;
    }
    return page;
  }

  shelfBooksForPage(key: string): Book[] { return this.shelfCategoryPage(key).books; }

  shelfCaseSource(page: ShelfCategoryPage): ShelfCaseRowDataSource {
    let source = this.shelfCaseSources.get(page);
    if (!source) {
      source = new ShelfCaseRowDataSource();
      this.shelfCaseSources.set(page, source);
    }
    return source;
  }

  shelfCaseRowDataSource(pageKey: string): ShelfCaseRowDataSource {
    return this.shelfCaseSource(this.shelfCategoryPage(pageKey));
  }

  /**
   * 书柜的一层层：和平铺取同样的条目（根视图有分组书盒，多选“展开文件夹”时分段），再按书脊宽度装层；
   * 手动排序时照这一页记下的各层放（见 shelfCaseManualRows）。
   */
  packShelfCase(books: Book[], key: string): ShelfCasePlanResult {
    let entries: ShelfTileSortEntry[] = [];
    if (this.shouldUseMultiSelectSections(key)) {
      entries = this.getMultiSelectSectionEntries(books, key);
    } else if (this.shouldUseTileGroupFolders(key)) {
      entries = this.getSortedTileRootEntries(books, this.sortMode, key);
    } else {
      entries = this.getTileBooksWithoutLatest(books, [], key).map((book: Book): ShelfTileSortEntry => {
        const entry = new ShelfTileSortEntry();
        entry.kind = 'book';
        entry.key = `book_${key}_${book.bookUrl}`;
        entry.book = book;
        return entry;
      });
    }
    return ShelfBookcaseLayout.plan(entries, this.shelfTileViewportWidth,
      `case_${key}_${this.bookshelfBookcaseTitleSlip ? this.bookshelfBookcaseTitleStyle + this.shelfCaseRecordTitle() : 'n'}` +
        `${this.bookshelfBookcaseDecor ? 'd' : 'n'}${this.shelfCaseFolderStyle()}${this.bookshelfBookcaseFolderThemeImage ? 'i' : 'c'}${this.bookshelfBookcaseParchment ?
          `p${this.bookshelfBookcaseParchmentTone}` : ''}` +
        `${this.bookshelfBookcaseDecor ? `o${this.shelfCustomOrnamentRevision}` : ''}`,
      // 摆件只摆在书架上；文件夹页通常只有一两层书，不摆。
      (book: Book): string => this.shelfBookRenderKey(book, 'case'),
      this.bookshelfBookcaseDecor && !this.isTileGroupPageKey(key) ?
        ShelfOrnaments.places(this.bookshelfBookcaseDecorPieces, this.bookshelfBookcaseDecorPlaces) : [],
      this.shelfCaseOptions(key));
  }

  shelfListScrollerForPage(key: string): ListScroller { return this.shelfCategoryPage(key).listScroller; }

  shelfTileScrollerForPage(key: string): Scroller { return this.shelfCategoryPage(key).tileScroller; }

  restoreShelfPageScroll(key: string, tile: boolean): void {
    const page = this.shelfCategoryPage(key);
    const offset = tile ? page.tileOffset : page.listOffset;
    if (offset <= 0) return;
    setTimeout((): void => {
      if (!this.shelfComponentActive) return;
      try {
        if (tile) page.tileScroller.scrollTo({ xOffset: 0, yOffset: offset, animation: false });
        else page.listScroller.scrollTo({ xOffset: 0, yOffset: offset, animation: false });
      } catch (_) {
        // 页已被原生懒加载回收时保留记录，下一次挂载再恢复。
      }
    }, 0);
  }

  canSelectShelfPage(key: string): boolean {
    return !this.isBookMultiSelect && !this.isTileGroupPage() && this.shelfPageOrder().includes(key);
  }

  /** 当前所在页：分组页、分类栏里的类型，或隐私书架 'private'。 */
  shelfPageKey(): string {
    if (this.isTileGroupPage()) return this.tileGroupPageKey(this.activeShelfGroupId);
    return this.shelfScope === 'private' ? 'private' : this.activeShelfTypeTab();
  }

  /** 左右滑动的页序：分类栏里显示的类型。隐私书架不在页序里，只能双击顶部进出。 */
  shelfPageOrder(): string[] {
    return [...this.shelfTypeTabIds];
  }

  setShelfPage(page: string): void {
    const toPrivate = page === 'private' && this.privateShelfEnabled;
    const nextScope = toPrivate ? 'private' : 'all';
    // 按阅读状态分类时只有“全部”一页，从隐私书架回来不改写用户选的类型。
    const nextType = toPrivate || (this.shelfCaseTabsOn() && !this.shelfCaseTabsByType()) ? this.shelfTypeTab :
      (this.shelfTypeTabIds.indexOf(page) >= 0 ? page : 'all');
    if (this.shelfScope === nextScope && this.shelfTypeTab === nextType) return;
    const typeChanged = this.shelfTypeTab !== nextType;
    const scopeChanged = this.shelfScope !== nextScope;
    this.shelfScope = nextScope;
    this.shelfTypeTab = nextType;
    if (scopeChanged) {
      if (!toPrivate) this.privateShelfRevealed = false;
      this.animatePrivateShelfLayer(toPrivate);
    }
    // 只记类型；隐私书架不记，下次打开回到普通书架。
    if (typeChanged && this.shelfStateRestored) {
      BookshelfStateStore.saveTypeTab(getContext(this), nextType).catch((e: Error) => {
        console.warn('保存书架分类状态失败:', e);
      });
    }
    this.showShelfMoreMenu = false;
    this.showShelfFilterMenu = false;
    this.applyShelfScope(false);
    this.shelfCategoryPage(this.shelfPageKey());
    // 保留仍在进行的封面任务，避免连续切分类反复失效并重新发起相同请求。
    this.books.slice(0, SHELF_COVER_INITIAL_PREFETCH_COUNT)
      .forEach((book: Book): void => this.ensureShelfBookCoverCache(book));
  }



  markShelfScopePanGesture(durationMs: number): void {
    this.suppressShelfBookClickUntil = Date.now() + durationMs;
  }

  consumeShelfSwipeClick(): boolean {
    if (Date.now() > this.suppressShelfBookClickUntil) {
      this.suppressShelfBookClickUntil = 0;
      return false;
    }
    this.suppressShelfBookClickUntil = 0;
    return true;
  }

  /** 隐私书架唯一的入口：双击顶部标题栏进入（有密码先验证），在隐私书架里双击回到原来的分类。 */
  toggleShelfPrivateByHeaderDoubleTap(): void {
    if (!this.privateShelfEnabled || this.shelfScopeSwapTimer >= 0 || this.shelfScopeFinishTimer >= 0) return;
    if (this.shelfScope === 'private') {
      this.setShelfPage(this.activeShelfTypeTab());
      return;
    }
    if (this.isBookMultiSelect || this.isTileGroupPage()) return;
    if (this.privateShelfHasPassword && !this.privateShelfRevealed) {
      if (this.privateShelfUnlockDialogSession.isOpen() || this.privateShelfBiometricPending ||
        this.privateShelfBiometricQueued) return;
      if (!this.privateShelfBiometric || !BiometricAuth.isAvailable()) this.openPrivateShelfUnlockDialog();
      else if (this.shelfContentTouching) this.privateShelfBiometricQueued = true;
      else this.startPrivateShelfBiometricUnlock(false);
      return;
    }
    this.setShelfPage('private');
  }

  /** 分类栏点选类型；在隐私书架里点任一类型都回到普通书架的该类型。 */
  switchShelfScopeBySelection(page: string): void {
    if (this.shelfScopeSwapTimer >= 0 || this.shelfScopeFinishTimer >= 0) {
      return;
    }
    if (this.shelfScope !== 'private' && page === this.activeShelfTypeTab()) {
      return;
    }
    if (this.canSelectShelfPage(page)) this.setShelfPage(page);
  }

  /**
   * 隐私书架进出：进入时普通书架向外放大淡出，隐私书架从稍小处浮起；退出反过来。
   * 进入先挂上隐私书架层按起点画一帧再动，免得建列表那一帧吃掉动画开头。
   */
  animatePrivateShelfLayer(enter: boolean): void {
    this.clearPrivateShelfLayerTimer();
    const generation = ++this.privateShelfLayerGeneration;
    if (enter) {
      this.privateShelfLayerMounted = true;
      this.privateShelfLayerTimer = setTimeout(() => {
        this.privateShelfLayerTimer = -1;
        if (generation !== this.privateShelfLayerGeneration) return;
        this.getUIContext().animateTo({
          duration: PRIVATE_SHELF_ENTER_DURATION, curve: curves.cubicBezierCurve(0.2, 0, 0, 1),
          expectedFrameRateRange: SHELF_GROUP_FRAME_RATE
        }, () => {
          this.privateShelfLayerProgress = 1;
        });
        this.privateShelfLayerTimer = setTimeout(() => {
          this.privateShelfLayerTimer = -1;
          if (generation === this.privateShelfLayerGeneration) this.privateShelfLayerCovering = true;
        }, PRIVATE_SHELF_ENTER_DURATION);
      }, PRIVATE_SHELF_PREMOUNT_DELAY);
      return;
    }
    this.privateShelfLayerCovering = false;
    this.getUIContext().animateTo({
      duration: PRIVATE_SHELF_EXIT_DURATION, curve: curves.cubicBezierCurve(0.2, 0, 0, 1),
      expectedFrameRateRange: SHELF_GROUP_FRAME_RATE
    }, () => {
      this.privateShelfLayerProgress = 0;
    });
    // 不靠 onFinish 卸下：切到后台时回调可能丢，隐私书架层会一直挂着。
    this.privateShelfLayerTimer = setTimeout(() => {
      this.privateShelfLayerTimer = -1;
      if (generation === this.privateShelfLayerGeneration) this.privateShelfLayerMounted = false;
    }, PRIVATE_SHELF_EXIT_DURATION);
  }

  clearPrivateShelfLayerTimer(): void {
    if (this.privateShelfLayerTimer >= 0) {
      clearTimeout(this.privateShelfLayerTimer);
      this.privateShelfLayerTimer = -1;
    }
  }

  /** 普通书架：隐私书架展开时向外放大。 */
  privateShelfOuterScale(): number {
    return 1 + 0.06 * this.privateShelfLayerProgress;
  }

  /** 隐私书架：从 0.94 浮到原大。 */
  privateShelfInnerScale(): number {
    return 0.94 + 0.06 * this.privateShelfLayerProgress;
  }

  @Builder
  privateShelfUnlockDialogContent() {
    Column() {
      Text('隐私书架')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: 18 })

      TextInput({ placeholder: '请输入隐私书架密码', text: this.privateShelfPasswordInput })
        .type(InputType.Password)
        .width('100%')
        .height(44)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => {
          this.privateShelfPasswordInput = value;
          this.privateShelfPasswordError = '';
        })
        .onSubmit(() => this.submitPrivateShelfUnlock())

      if (this.privateShelfPasswordError) {
        Text(this.privateShelfPasswordError)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
          .width('100%')
          .margin({ top: AppSpacing.MD })
      }

      if (this.privateShelfBiometricUsable) {
        Text('使用指纹或人脸')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.buttonColor())
          .padding({ top: AppSpacing.MD, bottom: AppSpacing.SM })
          .margin({ top: AppSpacing.SM })
          .onClick(() => this.startPrivateShelfBiometricUnlock(true))
      }

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closePrivateShelfUnlockDialog())

        Button('确定')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .enabled(this.privateShelfPasswordInput.length > 0)
          .opacity(this.privateShelfPasswordInput.length > 0 ? 1 : 0.45)
          .onClick(() => this.submitPrivateShelfUnlock())
      }
      .width('100%')
      .margin({ top: 22 })
    }
    .padding(AppSpacing.XXL)
  }

  openPrivateShelfUnlockDialog(error: string = ''): void {
    this.privateShelfPasswordInput = '';
    this.privateShelfPasswordError = error;
    this.privateShelfBiometricUsable = this.privateShelfBiometric && BiometricAuth.isAvailable();
    this.privateShelfUnlockDialogSession.open(this.getUIContext(), (): void => {
      this.privateShelfUnlockDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示隐私书架密码弹窗失败:'
    });
  }

  closePrivateShelfUnlockDialog(): void {
    this.privateShelfUnlockDialogSession.close(this.getUIContext());
    this.privateShelfPasswordInput = '';
    this.privateShelfPasswordError = '';
  }

  async submitPrivateShelfUnlock(): Promise<void> {
    const input = this.privateShelfPasswordInput;
    if (!input) return;
    let passed = false;
    try {
      passed = await PrivateShelfStore.verifyPassword(getContext(this), input);
    } catch (e) {
      console.warn('校验隐私书架密码失败:', e);
    }
    if (!passed) {
      this.privateShelfPasswordError = '密码不正确';
      return;
    }
    this.closePrivateShelfUnlockDialog();
    this.revealPrivateShelfAfterUnlock();
  }

  /** 系统认证框盖在最上层；从密码框里发起时密码框保留，没通过还能接着输密码。 */
  async startPrivateShelfBiometricUnlock(fromPasswordDialog: boolean): Promise<void> {
    if (this.privateShelfBiometricPending) return;
    this.privateShelfBiometricPending = true;
    let outcome = BiometricAuthOutcome.FAILED;
    try {
      outcome = await BiometricAuth.authenticate('进入隐私书架', fromPasswordDialog ? undefined : '使用密码');
    } finally {
      this.privateShelfBiometricPending = false;
    }
    if (outcome === BiometricAuthOutcome.SUCCESS) {
      this.closePrivateShelfUnlockDialog();
      this.revealPrivateShelfAfterUnlock();
      return;
    }
    if (fromPasswordDialog) {
      if (outcome === BiometricAuthOutcome.FAILED) this.privateShelfPasswordError = '未通过验证，请输入密码';
      return;
    }
    // 关掉认证框也给密码框：带锁屏密码的认证框没有“使用密码”按钮，关掉就是改用密码的唯一途径。
    this.openPrivateShelfUnlockDialog(outcome === BiometricAuthOutcome.FAILED ? '未通过验证，请输入密码' : '');
  }

  revealPrivateShelfAfterUnlock(): void {
    if (this.privateShelfEnabled && this.shelfScope !== 'private' && !this.shelfScopeSwitchAnimating) {
      this.privateShelfRevealed = true;
      this.setShelfPage('private');
    }
  }



  animateShelfContentUpdate(update: () => void, outgoingX: number): void {
    this.clearShelfScopeTransition(false);
    this.shelfScopeSwitchAnimating = true;
    animateTo({ duration: 110, curve: Curve.EaseIn }, () => {
      this.shelfScopeTransitionX = outgoingX;
      this.shelfScopeTransitionScale = 0.988;
      this.shelfScopeTransitionOpacity = 0.16;
    });
    this.shelfScopeSwapTimer = setTimeout(() => {
      this.shelfScopeSwapTimer = -1;
      update();
      this.shelfScopeTransitionX = -outgoingX;
      this.shelfScopeTransitionScale = 0.988;
      this.shelfScopeTransitionOpacity = 0.16;
      animateTo({ duration: 210, curve: Curve.Friction }, () => {
        this.shelfScopeTransitionX = 0;
        this.shelfScopeTransitionScale = 1;
        this.shelfScopeTransitionOpacity = 1;
      });
      this.shelfScopeFinishTimer = setTimeout(() => {
        this.shelfScopeFinishTimer = -1;
        this.shelfScopeSwitchAnimating = false;
      }, 230);
    }, 115);
  }

  clearShelfScopeTransition(resetVisuals: boolean = true): void {
    if (this.shelfScopeSwapTimer >= 0) {
      clearTimeout(this.shelfScopeSwapTimer);
      this.shelfScopeSwapTimer = -1;
    }
    if (this.shelfScopeFinishTimer >= 0) {
      clearTimeout(this.shelfScopeFinishTimer);
      this.shelfScopeFinishTimer = -1;
    }
    this.shelfScopeSwitchAnimating = false;
    if (resetVisuals) {
      this.shelfScopeTransitionX = 0;
      this.shelfScopeTransitionScale = 1;
      this.shelfScopeTransitionOpacity = 1;
    }
  }

  /**
   * Closing the panel never stops a running cache task. Range and single-chapter caching now run as
   * background tasks, so the panel is only a launcher and can always be dismissed.
   */
  closeCacheDialog(): void {
    this.showCacheDialog = false;
    this.showChapterCacheDialog = false;
    this.cacheTargetBook = null;
    this.cacheChapters = [];
    this.cacheStatus = '';
    this.cacheRangeDraft = '';
    this.isCacheTocLoading = false;
    this.cacheTocLoadToken++;
    this.cacheTocLoadBookUrl = '';
    this.cacheTocLoadPromise = null;
    this.pendingActionBook = null;
  }

  isCacheTargetBookCaching(): boolean {
    return this.isBookCaching(this.cacheTargetBook);
  }

  isBookCaching(book: Book | null): boolean {
    const bookUrl = book?.bookUrl || '';
    return !!bookUrl && this.fullTextCacheTasks.has(bookUrl);
  }

  currentFullTextCacheDialogStatus(book: Book): string {
    const task = this.getShelfFullTextCacheTask(book.bookUrl);
    if (task) {
      return task.status || this.shelfFullTextCacheProgressText(task);
    }
    return '正在加载目录...';
  }

  setFullTextCacheStatus(task: ShelfFullTextCacheTask, status: string): void {
    task.status = status;
    if (this.cacheTargetBook?.bookUrl && this.cacheTargetBook.bookUrl === task.bookUrl) {
      this.cacheStatus = status;
      this.cacheProgressView = task.progress.view(this.isShelfFullTextCacheTaskActive(task));
    }
  }

  /** 弹窗里判断“正在缓存”读这个 @State，任务表本身不触发重绘，任务结束时按钮才能换回来。 */
  cacheTargetRunning(): boolean {
    const bookUrl = this.cacheTargetBook?.bookUrl || '';
    return !!bookUrl && this.activeFullTextCacheBookUrls.includes(bookUrl);
  }

  /** 缓存弹窗标题下那行：缓存中说明在后台；平时有提示就写提示，否则解释分布条的深浅。 */
  shelfCacheMenuStatus(): string {
    const book = this.cacheTargetBook;
    const task = book && this.cacheTargetRunning() ? this.getShelfFullTextCacheTask(book.bookUrl) : null;
    if (task) {
      if (task.status === '正在停止缓存…') return task.status;
      const label = task.scopeLabel === '音频' ? '全部音频' : task.scopeLabel;
      return `${label} · 后台进行中，关掉弹窗也不停`;
    }
    if (this.cacheChapters.length > 0 &&
      (!this.cacheStatus || this.cacheStatus === this.cacheSummaryText(this.cacheChapters))) {
      return this.cacheTargetIsAudio() ? '深色是已下载的章节，浅色还要联网' : '深色是已缓存的章节，浅色还要联网';
    }
    return this.cacheStatus;
  }

  /** 有声书下载中的状态（已收到多少数据、在等 Wi-Fi）代替“正在下载第几章”那行。 */
  shelfCacheStatusOverride(): string {
    const book = this.cacheTargetBook;
    const task = book ? this.getShelfFullTextCacheTask(book.bookUrl) : null;
    if (!task || !task.scopeLabel.startsWith('音频')) return '';
    return task.status === '正在停止缓存…' ? '' : task.status;
  }

  stopCacheTargetTask(): void {
    const book = this.cacheTargetBook;
    const task = book ? this.getShelfFullTextCacheTask(book.bookUrl) : null;
    if (!task) return;
    this.beginStoppingShelfFullTextCache(task, AppStorage.get<number>('fullTextCacheCancelNonce') || 0, true);
  }

  onFullTextCacheCancelNonceChanged(): void {
    const nonce = this.fullTextCacheCancelNonce || 0;
    if (!this.isCaching || nonce <= 0) {
      return;
    }
    const signal = this.parseFullTextCacheCancelSignal();
    if (signal) {
      const task = this.findShelfFullTextCacheTaskBySignal(signal);
      if (!task || task.cancelSeenNonce === signal.nonce) {
        return;
      }
      this.beginStoppingShelfFullTextCache(task, signal.nonce, true);
      return;
    }
    let stopped = false;
    this.fullTextCacheTasks.forEach((task: ShelfFullTextCacheTask) => {
      if (task.cancelSeenNonce !== nonce) {
        this.beginStoppingShelfFullTextCache(task, nonce, false);
        stopped = true;
      }
    });
    if (stopped) {
      HdsFeedback.showToast('正在停止缓存…');
    }
  }

  onFullTextCacheCancelSignalChanged(): void {
    const signal = this.parseFullTextCacheCancelSignal();
    if (!signal || !this.isCaching) {
      return;
    }
    const task = this.findShelfFullTextCacheTaskBySignal(signal);
    if (!task || task.cancelSeenNonce === signal.nonce) {
      return;
    }
    this.beginStoppingShelfFullTextCache(task, signal.nonce, true);
  }

  async loadCacheChapters(book: Book, forceRefresh: boolean = false): Promise<boolean> {
    if (!book.bookUrl) {
      this.cacheStatus = '书籍地址为空';
      return false;
    }
    if (!forceRefresh && this.cacheTocLoadPromise && this.cacheTocLoadBookUrl === book.bookUrl) {
      return await this.cacheTocLoadPromise;
    }
    if (!forceRefresh && this.cacheTargetBook?.bookUrl === book.bookUrl && this.cacheChapters.length > 0) {
      return true;
    }
    const token = ++this.cacheTocLoadToken;
    this.cacheTocLoadBookUrl = book.bookUrl;
    this.isCacheTocLoading = true;
    if (this.cacheChapters.length === 0) {
      this.cacheStatus = '正在加载目录...';
    }
    const task = this.loadCacheChaptersInternal(book, token);
    this.cacheTocLoadPromise = task;
    try {
      return await task;
    } finally {
      if (token === this.cacheTocLoadToken) {
        this.isCacheTocLoading = false;
        this.cacheTocLoadPromise = null;
      }
    }
  }

  async loadCacheChaptersInternal(book: Book, token: number): Promise<boolean> {
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const engine = ReadBookEngine.createBackgroundWorker();
      await engine.openBook(book);
      await engine.syncChapterCacheDates();
      if (token !== this.cacheTocLoadToken || this.cacheTargetBook?.bookUrl !== book.bookUrl ||
        engine.book?.bookUrl !== book.bookUrl) {
        return false;
      }
      const chapters = [...engine.chapters];
      this.cacheChapters = chapters;
      // A running background task owns the status line; its per-chapter progress is more useful
      // than the catalog summary, and the list already marks every cached chapter.
      if (this.isBookCaching(book)) {
        return chapters.length > 0;
      }
      if (chapters.length > 0) {
        this.cacheStatus = this.cacheSummaryText(chapters);
      } else {
        this.cacheStatus = '暂未获取到目录';
      }
      return chapters.length > 0;
    } catch (e) {
      console.error('加载缓存目录失败:', e);
      if (token === this.cacheTocLoadToken && this.cacheTargetBook?.bookUrl === book.bookUrl &&
        !this.isBookCaching(book)) {
        this.cacheStatus = '目录加载失败，请稍后重试';
        HdsFeedback.showToast('目录加载失败');
      }
      return false;
    }
  }

  async cacheWholeBook(): Promise<void> {
    if (!this.cacheTargetBook || this.isCacheTargetBookCaching()) {
      return;
    }
    if (Date.now() - this.cacheDialogOpenedAt < 300) {
      return;
    }
    const book = this.cacheTargetBook;
    if (!book.origin || book.origin === 'local') {
      HdsFeedback.showToast('本地书籍无需缓存');
      return;
    }
    if (BookTypeSupport.isAudio(book)) {
      const network = await AudioOfflineDownloadPrompt.prepare(this.getUIContext(), this.appDarkMode);
      if (network === AudioOfflineDownloadPrompt.CANCEL) return;
      this.closeCacheDialog();
      this.showCacheFeedback('已转入后台下载，可在通知栏取消');
      this.startShelfCacheTask(book, [], '音频', network === AudioOfflineDownloadPrompt.CELLULAR);
      return;
    }
    this.closeCacheDialog();
    this.showCacheFeedback('已转入后台缓存，可在通知栏取消');
    const task = this.createShelfFullTextCacheTask(book, ++this.fullTextCacheTaskId);
    this.runShelfFullTextCache(book, task).catch((error: Error) => {
      console.error('书架全文缓存任务失败:', error);
      this.setFullTextCacheStatus(task, '全文缓存失败');
      this.showCacheFeedback('全文缓存失败');
      this.publishShelfFullTextCacheNotification(task, '全文缓存失败', this.shelfFullTextCacheProgressText(task), false)
        .catch((e: Error) => {
          console.warn('更新书架缓存失败通知失败:', e);
        });
      this.finishShelfFullTextCacheTask(task);
      this.stopShelfFullTextCacheBackgroundRunning().catch((e: Error) => {
        console.warn('停止书架全文缓存后台任务失败:', e);
      });
    });
  }

  async runShelfFullTextCache(book: Book, task: ShelfFullTextCacheTask): Promise<void> {
    this.registerShelfFullTextCacheTask(task);
    this.setFullTextCacheStatus(task, `${task.scopeLabel}缓存后台进行中`);
    try {
      await this.startShelfFullTextCacheBackgroundRunning(book);
      await this.refreshFullTextCacheCover(book, task);
      if (await this.prepareShelfFullTextCacheNotification()) {
        await this.publishShelfFullTextCacheNotification(task, '准备缓存章节',
          this.shelfFullTextCacheProgressText(task), true);
      }
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const freshBook = await db.getBook(book.bookUrl) || book;
      const engine = ReadBookEngine.createBackgroundWorker();
      task.engine = engine;
      if (this.shouldCancelShelfFullTextCache(task)) {
        this.setFullTextCacheStatus(task, '缓存已取消');
        if (task.stoppingNotificationTask) await task.stoppingNotificationTask;
        await this.publishShelfFullTextCacheNotification(task, '缓存已停止',
          this.shelfFullTextCacheProgressText(task), false);
        return;
      }
      await engine.openBook(freshBook);
      await engine.syncChapterCacheDates();
      if (!this.isShelfFullTextCacheTaskActive(task)) {
        return;
      }
      if (this.shouldCancelShelfFullTextCache(task)) {
        this.setFullTextCacheStatus(task, '缓存已取消');
        if (task.stoppingNotificationTask) await task.stoppingNotificationTask;
        await this.publishShelfFullTextCacheNotification(task, '缓存已停止',
          this.shelfFullTextCacheProgressText(task), false);
        return;
      }
      const total = engine.chapters.length;
      if (total === 0) {
        task.total = 0;
        task.done = 0;
        this.setFullTextCacheStatus(task, '暂无可缓存章节');
        await this.publishShelfFullTextCacheNotification(task, '暂无可缓存章节',
          this.shelfFullTextCacheProgressText(task), false);
        return;
      }
      // A scoped task caches only the requested chapters but still reports progress against that
      // subset, so the notification percentage matches what the user asked for.
      const targets = this.shelfFullTextCacheTargetIndexes(task, total);
      task.total = targets.length;
      task.done = 0;
      task.progress.begin(targets, engine.chapters);
      if (targets.length === 0) {
        this.setFullTextCacheStatus(task, '所选章节均已缓存');
        await this.publishShelfFullTextCacheNotification(task, '所选章节均已缓存',
          this.shelfFullTextCacheProgressText(task), false);
        return;
      }

      await this.publishShelfFullTextCacheProgress(task, true);

      const audio = BookTypeSupport.isAudio(freshBook);
      engine.audioAllowCellular = task.allowCellular;
      // 有声书同时下两章：地址在引擎里排队取，下载本身并行。大文件一章要下很久，
      // 所以每秒刷新状态（通知栏仍按间隔节流），显示已收到的数据量或正在等 Wi-Fi。
      const concurrency = audio ? SHELF_AUDIO_DOWNLOAD_CONCURRENCY : 1;
      const progressTimer = audio ? setInterval((): void => {
        this.setFullTextCacheStatus(task, this.shelfAudioDownloadStatus(task, engine));
        this.publishShelfFullTextCacheProgress(task, false).catch(() => {});
      }, 1000) : -1;
      try {
        for (let position = 0; position < targets.length; position += concurrency) {
          if (!this.isShelfFullTextCacheTaskActive(task) || this.shouldCancelShelfFullTextCache(task)) {
            break;
          }
          const batch = targets.slice(position, position + concurrency)
            .filter((index: number): boolean => !!engine.chapters[index]);
          if (batch.length === 0) {
            continue;
          }
          const wasCached = batch.map((i: number): boolean => engine.chapters[i].cacheDate > 0);
          task.progress.beforeChapter(batch[0], wasCached.every((cached: boolean): boolean => cached));
          this.setFullTextCacheStatus(task, audio ? this.shelfAudioDownloadStatus(task, engine) :
            `正在缓存 ${position + 1}/${targets.length}`);
          const results = await Promise.all(batch.map(async (i: number): Promise<boolean> => {
            try {
              return await engine.cacheChapter(i, (): boolean => this.shouldCancelShelfFullTextCache(task));
            } catch (e) {
              if (!this.shouldCancelShelfFullTextCache(task)) console.error('缓存章节失败:', i, e);
              return false;
            }
          }));
          for (const ok of results) {
            if (ok) task.done++;
          }
          if (engine.lastCacheError) throw new Error(engine.lastCacheError);
          if (!this.shouldCancelShelfFullTextCache(task)) {
            results.forEach((ok: boolean, i: number): void => task.progress.afterChapter(ok, wasCached[i]));
          }
          this.syncCacheDialogChapterState(task, engine.chapters);
          if (this.shouldCancelShelfFullTextCache(task)) break;
          await this.publishShelfFullTextCacheProgress(task, false);
          // 阅读页正在自动滚动时两章之间多歇一会儿，见 ReaderSmoothMotion。
          await ReaderSmoothMotion.breathe();
        }
      } finally {
        if (progressTimer >= 0) clearInterval(progressTimer);
      }

      if (!this.isShelfFullTextCacheTaskActive(task)) {
        return;
      }
      const canceled = this.shouldCancelShelfFullTextCache(task);
      await engine.syncChapterCacheDates();
      // 受保护或直播流的章节不可能下载成功，单独说明，免得用户以为是网络问题反复重试。
      const unsupportedNote = engine.audioUnsupportedCount > 0 ?
        `，其中 ${engine.audioUnsupportedCount} 章为受保护音频或直播流，无法离线` : '';
      this.setFullTextCacheStatus(task, canceled ? '缓存已取消' : (task.done === task.total ? `缓存完成：${task.done}/${task.total}` : `缓存结束，${task.total - task.done} 章未完成${unsupportedNote}`));
      this.syncCacheDialogChapterState(task, engine.chapters);
      this.finishCacheDialogSummary(task);
      if (canceled && task.stoppingNotificationTask) await task.stoppingNotificationTask;
      await this.publishShelfFullTextCacheNotification(
        task,
        canceled ? '缓存已停止' : (task.done === task.total ? `${task.scopeLabel}缓存完成` : '部分章节未完成'),
        this.shelfFullTextCacheProgressText(task),
        false
      );
      this.showCacheFeedback(canceled ? '缓存已停止' : `缓存完成 ${task.done}/${task.total}`);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    } catch (error) {
      if (!task.cancelRequested) {
        const message = error instanceof Error ? error.message : '缓存任务执行失败';
        throw new Error(message);
      }
      if (task.stoppingNotificationTask) await task.stoppingNotificationTask;
      this.setFullTextCacheStatus(task, '缓存已取消');
      await this.publishShelfFullTextCacheNotification(task, '缓存已停止',
        this.shelfFullTextCacheProgressText(task), false);
      HdsFeedback.showToast('缓存已停止');
    } finally {
      this.finishShelfFullTextCacheTask(task);
      await this.stopShelfFullTextCacheBackgroundRunning();
    }
  }

  /**
   * Whole-book tasks cache every chapter; scoped tasks cache only the requested indexes and skip
   * out-of-range entries that no longer exist after a catalog refresh.
   */
  shelfFullTextCacheTargetIndexes(task: ShelfFullTextCacheTask, total: number): number[] {
    if (task.chapterIndexes.length === 0) {
      const all: number[] = [];
      for (let i = 0; i < total; i++) all.push(i);
      return all;
    }
    const result: number[] = [];
    for (const index of task.chapterIndexes) {
      if (index >= 0 && index < total) result.push(index);
    }
    return result;
  }

  countCachedChaptersIn(chapters: BookChapter[], indexes: number[]): number {
    let count = 0;
    for (const index of indexes) {
      const chapter = chapters[index];
      if (chapter && chapter.cacheDate > 0) {
        count++;
      }
    }
    return count;
  }

  /**
   * Mirrors the background task's progress into an open chapter panel. The task owns a separate
   * engine, so its chapter objects are not the ones the panel renders.
   */
  syncCacheDialogChapterState(task: ShelfFullTextCacheTask, taskChapters: BookChapter[]): void {
    if (!(this.showChapterCacheDialog || this.showCacheDialog) || this.cacheTargetBook?.bookUrl !== task.bookUrl ||
      this.cacheChapters.length === 0) {
      return;
    }
    this.cacheProgressView = task.progress.view(this.isShelfFullTextCacheTaskActive(task));
    let changed = false;
    for (const chapter of this.cacheChapters) {
      const taskChapter = taskChapters[chapter.index];
      if (!taskChapter || taskChapter.cacheDate <= 0 || chapter.cacheDate > 0) continue;
      chapter.cacheDate = taskChapter.cacheDate;
      changed = true;
    }
    if (changed) {
      this.cacheChapters = [...this.cacheChapters];
    }
  }

  /** Hands the status line back to the catalog summary once the background task has finished. */
  finishCacheDialogSummary(task: ShelfFullTextCacheTask): void {
    if (!this.showChapterCacheDialog || this.cacheTargetBook?.bookUrl !== task.bookUrl ||
      this.cacheChapters.length === 0) {
      return;
    }
    this.cacheStatus = this.cacheSummaryText(this.cacheChapters);
  }

  createShelfFullTextCacheTask(book: Book, taskId: number, chapterIndexes: number[] = [],
    scopeLabel: string = '全文', allowCellular: boolean = false): ShelfFullTextCacheTask {
    const bookUrl = book.bookUrl || '';
    return {
      taskId: taskId,
      bookUrl: bookUrl,
      bookName: book.name || '书籍',
      taskKey: this.buildFullTextCacheTaskKey(book, taskId),
      createdAt: Date.now(),
      cancelRequested: false,
      cancelSeenNonce: AppStorage.get<number>('fullTextCacheCancelNonce') || 0,
      notificationLastAt: 0,
      cancelAgent: null,
      done: 0,
      total: 0,
      status: '',
      coverPixelMap: null,
      notificationFailureHintShown: false,
      engine: null,
      stoppingNotificationTask: null,
      chapterIndexes: chapterIndexes,
      scopeLabel: scopeLabel,
      allowCellular: allowCellular,
      progress: new CacheTaskProgress()
    };
  }

  registerShelfFullTextCacheTask(task: ShelfFullTextCacheTask): void {
    this.fullTextCacheTasks.set(task.bookUrl, task);
    FullTextCacheCancelCoordinator.register(task.taskKey, task.bookUrl,
      (signal: FullTextCacheCancelSignal): void => {
        if (FullTextCacheCancelCoordinator.matches(signal, task.taskKey, task.bookUrl)) {
          this.beginStoppingShelfFullTextCache(task, signal.nonce, true);
        }
      });
    this.syncShelfFullTextCacheTaskState();
  }

  finishShelfFullTextCacheTask(task: ShelfFullTextCacheTask): void {
    FullTextCacheCancelCoordinator.unregister(task.taskKey);
    const current = this.fullTextCacheTasks.get(task.bookUrl);
    if (current && current.taskKey === task.taskKey) {
      this.fullTextCacheTasks.delete(task.bookUrl);
    }
    task.engine = null;
    task.stoppingNotificationTask = null;
    this.releaseFullTextCacheCover(task);
    this.syncShelfFullTextCacheTaskState();
  }

  syncShelfFullTextCacheTaskState(): void {
    this.activeFullTextCacheBookUrls = Array.from(this.fullTextCacheTasks.keys());
    this.isCaching = this.activeFullTextCacheBookUrls.length > 0;
  }

  getShelfFullTextCacheTask(bookUrl: string): ShelfFullTextCacheTask | null {
    return bookUrl ? this.fullTextCacheTasks.get(bookUrl) || null : null;
  }

  isShelfFullTextCacheTaskActive(task: ShelfFullTextCacheTask): boolean {
    const current = this.fullTextCacheTasks.get(task.bookUrl);
    return !!current && current.taskKey === task.taskKey;
  }

  findShelfFullTextCacheTaskBySignal(signal: FullTextCacheCancelSignal): ShelfFullTextCacheTask | null {
    if (signal.taskKey) {
      for (const task of this.fullTextCacheTasks.values()) {
        if (task.taskKey === signal.taskKey) {
          return task;
        }
      }
    }
    return signal.bookUrl ? this.getShelfFullTextCacheTask(signal.bookUrl) : null;
  }

  beginStoppingShelfFullTextCache(task: ShelfFullTextCacheTask, nonce: number, showHint: boolean): void {
    if (!this.isShelfFullTextCacheTaskActive(task) || task.cancelRequested) return;
    task.cancelRequested = true;
    task.cancelSeenNonce = nonce;
    this.setFullTextCacheStatus(task, '正在停止缓存…');
    task.engine?.cancelPendingRequests();
    task.stoppingNotificationTask = this.publishShelfFullTextCacheNotification(task, '正在停止缓存…',
      this.shelfFullTextCacheProgressText(task), true).catch((error: Error) => {
      console.warn('更新正在停止缓存通知失败:', error);
    });
    if (showHint) HdsFeedback.showToast('正在停止缓存…');
  }

  shouldCancelShelfFullTextCache(task: ShelfFullTextCacheTask): boolean {
    if (task.cancelRequested) {
      return true;
    }
    const nonce = AppStorage.get<number>('fullTextCacheCancelNonce') || 0;
    if (nonce > 0 && nonce !== task.cancelSeenNonce) {
      const signal = this.parseFullTextCacheCancelSignal();
      if (signal && !this.isCurrentFullTextCacheSignal(task, signal)) {
        task.cancelSeenNonce = signal.nonce;
        return false;
      }
      if (!signal || this.isCurrentFullTextCacheSignal(task, signal)) {
        this.beginStoppingShelfFullTextCache(task, signal ? signal.nonce : nonce, false);
        return true;
      }
    }
    return false;
  }

  parseFullTextCacheCancelSignal(): FullTextCacheCancelSignal | null {
    const raw = this.fullTextCacheCancelSignal || AppStorage.get<string>('fullTextCacheCancelSignal') || '';
    if (!raw.trim()) {
      return null;
    }
    return FullTextCacheCancelCoordinator.parse(raw);
  }

  isCurrentFullTextCacheSignal(task: ShelfFullTextCacheTask, signal: FullTextCacheCancelSignal): boolean {
    if (signal.taskKey && task.taskKey && signal.taskKey === task.taskKey) {
      return true;
    }
    return !!signal.bookUrl && signal.bookUrl === task.bookUrl;
  }

  countCachedChapters(chapters: BookChapter[]): number {
    let count = 0;
    for (const chapter of chapters) {
      if (chapter.cacheDate > 0) {
        count++;
      }
    }
    return count;
  }

  shelfFullTextCacheProgressText(task: ShelfFullTextCacheTask): string {
    const total = Math.max(task.total, 0);
    if (total === 0) {
      return '正在准备缓存章节（0%）';
    }
    const done = Math.max(0, Math.min(task.done, total));
    const percent = Math.floor((done / total) * 100);
    return `已缓存 ${done}/${total} 章（${percent}%）`;
  }

  shelfFullTextCacheNotificationTitle(task: ShelfFullTextCacheTask): string {
    return `缓存${task.scopeLabel}：${task.bookName || '书籍'}`;
  }

  shelfFullTextCacheDisplayText(text: string, additionalText: string, ongoing: boolean): string {
    if (!ongoing || !additionalText || text.includes(additionalText)) {
      return text;
    }
    return `${text} · ${additionalText}`;
  }

  shelfFullTextCacheNormalContent(task: ShelfFullTextCacheTask, text: string, additionalText: string,
    ongoing: boolean): notificationManager.NotificationBasicContent {
    const normalContent: notificationManager.NotificationBasicContent = {
      title: this.shelfFullTextCacheNotificationTitle(task),
      text: this.shelfFullTextCacheDisplayText(text, additionalText, ongoing),
      additionalText: additionalText
    };
    if (task.coverPixelMap) {
      normalContent.lockscreenPicture = task.coverPixelMap;
    }
    return normalContent;
  }

  applyShelfFullTextCacheCoverToRequest(task: ShelfFullTextCacheTask,
    request: notificationManager.NotificationRequest): void {
    if (!task.coverPixelMap) {
      return;
    }
    request.smallIcon = task.coverPixelMap;
    request.largeIcon = task.coverPixelMap;
  }

  async publishShelfFullTextCacheProgress(task: ShelfFullTextCacheTask, force: boolean): Promise<void> {
    const now = Date.now();
    if (!force && now - task.notificationLastAt < SHELF_FULL_TEXT_CACHE_NOTIFICATION_INTERVAL_MS) {
      return;
    }
    task.notificationLastAt = now;
    // 有声书的状态里有已下载数据量、是否在等 Wi-Fi，比固定文字有用。
    await this.publishShelfFullTextCacheNotification(task,
      task.scopeLabel.startsWith('音频') && task.status ? task.status : '全文缓存后台进行中',
      this.shelfFullTextCacheProgressText(task), true);
  }

  /** 有声书下载中的状态：等网络时说明在等什么，否则显示正在下第几章、本批已收到多少数据。 */
  shelfAudioDownloadStatus(task: ShelfFullTextCacheTask, engine: ReadBookEngine): string {
    if (engine.audioWaitingNetwork) {
      return task.allowCellular ? '已暂停：等待网络恢复' : '已暂停：等待连接 Wi-Fi';
    }
    let received = 0;
    engine.audioProgress.forEach((bytes: number): void => {
      received += bytes;
    });
    const position = Math.min(task.total, task.done + 1);
    return received > 0 ? `正在下载 ${position}/${task.total} · ${ReaderCacheBudgetPolicy.formatBytes(received)}` :
      `正在下载 ${position}/${task.total}`;
  }

  async publishShelfFullTextCacheNotification(task: ShelfFullTextCacheTask, text: string, additionalText: string,
    ongoing: boolean): Promise<void> {
    try {
      const request: notificationManager.NotificationRequest = {
        id: this.fullTextCacheNotificationId(task.bookUrl),
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        isOngoing: ongoing,
        tapDismissed: false,
        isAlertOnce: true,
        deliveryTime: task.createdAt,
        showDeliveryTime: false,
        wantAgent: await this.getShelfFullTextCacheOpenWantAgent(task),
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: this.shelfFullTextCacheNormalContent(task, text, additionalText, ongoing)
        }
      };
      if (!ongoing) {
        request.autoDeletedTime = Date.now() + 5000;
      }
      request.label = this.fullTextCacheNotificationLabel(task.bookUrl);
      this.applyShelfFullTextCacheCoverToRequest(task, request);
      if (ongoing) {
        request.actionButtons = [{
          title: '停止缓存',
          wantAgent: await this.getShelfFullTextCacheCancelWantAgent(task)
        }];
      }
      await notificationManager.publish(request);
    } catch (error) {
      console.warn('发布书架全文缓存通知失败:', error);
      try {
        await this.publishBasicShelfFullTextCacheNotification(task, text, additionalText, ongoing);
      } catch (fallbackError) {
        console.warn('发布书架全文缓存基础通知失败:', fallbackError);
        try {
          await this.publishMinimalShelfFullTextCacheNotification(task, text, additionalText, ongoing);
        } catch (minimalError) {
          console.warn('发布书架全文缓存最小通知失败:', minimalError);
          this.showShelfFullTextCacheNotificationFailureHint(task, minimalError);
        }
      }
    }
  }

  async publishBasicShelfFullTextCacheNotification(task: ShelfFullTextCacheTask, text: string, additionalText: string,
    ongoing: boolean): Promise<void> {
    const request: notificationManager.NotificationRequest = {
      id: this.fullTextCacheNotificationId(task.bookUrl),
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: ongoing,
      tapDismissed: false,
      isAlertOnce: true,
      deliveryTime: task.createdAt,
      showDeliveryTime: false,
      wantAgent: await this.getShelfFullTextCacheOpenWantAgent(task),
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: this.shelfFullTextCacheNormalContent(task, text, additionalText, ongoing)
      }
    };
    if (!ongoing) {
      request.autoDeletedTime = Date.now() + 5000;
    }
    request.label = this.fullTextCacheNotificationLabel(task.bookUrl);
    if (ongoing) {
      request.actionButtons = [{
        title: '停止缓存',
        wantAgent: await this.getShelfFullTextCacheCancelWantAgent(task)
      }];
    }
    this.applyShelfFullTextCacheCoverToRequest(task, request);
    await notificationManager.publish(request);
  }

  async publishMinimalShelfFullTextCacheNotification(task: ShelfFullTextCacheTask, text: string, additionalText: string,
    ongoing: boolean): Promise<void> {
    const request: notificationManager.NotificationRequest = {
      id: this.fullTextCacheNotificationId(task.bookUrl),
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: ongoing,
      tapDismissed: false,
      isAlertOnce: true,
      deliveryTime: task.createdAt,
      showDeliveryTime: false,
      wantAgent: await this.getShelfFullTextCacheOpenWantAgent(task),
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: this.shelfFullTextCacheNormalContent(task, text, additionalText, ongoing)
      }
    };
    if (!ongoing) {
      request.autoDeletedTime = Date.now() + 5000;
    }
    request.label = this.fullTextCacheNotificationLabel(task.bookUrl);
    this.applyShelfFullTextCacheCoverToRequest(task, request);
    await notificationManager.publish(request);
  }

  async refreshFullTextCacheCover(book: Book, task: ShelfFullTextCacheTask): Promise<void> {
    this.releaseFullTextCacheCover(task);
    const raw = this.getShelfCover(book);
    if (!raw) {
      return;
    }
    try {
      const coverPath = await BookCoverCache.prepareCoverFile(getContext(this), raw);
      if (!coverPath) {
        return;
      }
      task.coverPixelMap = await this.createFullTextCacheCoverPixelMap(coverPath);
    } catch (error) {
      console.warn('解析缓存通知封面失败:', error);
    }
  }

  async createFullTextCacheCoverPixelMap(path: string): Promise<image.PixelMap | null> {
    let file: fs.File | null = null;
    let source: image.ImageSource | null = null;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      source = image.createImageSource(file.fd);
      return await source.createPixelMap({
        desiredSize: {
          width: 128,
          height: 128
        }
      });
    } catch (error) {
      console.warn('创建缓存通知封面 PixelMap 失败:', error);
      return null;
    } finally {
      if (source) {
        try {
          await source.release();
        } catch (e) {
        }
      }
      if (file) {
        try {
          fs.closeSync(file);
        } catch (e) {
        }
      }
    }
  }

  releaseFullTextCacheCover(task: ShelfFullTextCacheTask): void {
    if (!task.coverPixelMap) {
      return;
    }
    try {
      task.coverPixelMap.release().catch((e: Error) => {
        console.warn('释放缓存通知封面失败:', e);
      });
    } catch (e) {
      console.warn('释放缓存通知封面失败:', e);
    }
    task.coverPixelMap = null;
  }

  async prepareShelfFullTextCacheNotification(): Promise<boolean> {
    try {
      if (!await notificationManager.isNotificationEnabled()) {
        try {
          await notificationManager.requestEnableNotification(getContext(this) as common.UIAbilityContext);
        } catch (error) {
          console.warn('请求通知权限失败:', error);
          HdsFeedback.showToast('通知权限未开启，缓存仍会继续');
          return false;
        }
      }
      if (!await notificationManager.isNotificationEnabled()) {
        HdsFeedback.showToast('通知权限未开启，缓存仍会继续');
        return false;
      }
      if (!this.fullTextCacheNotificationSlotReady) {
        await notificationManager.addSlot(notificationManager.SlotType.SERVICE_INFORMATION);
        this.fullTextCacheNotificationSlotReady = true;
      }
      return true;
    } catch (error) {
      console.warn('准备书架缓存通知失败:', error);
      this.showShelfFullTextCacheNotificationFailureHint(null, error);
      return false;
    }
  }

  showShelfFullTextCacheNotificationFailureHint(task: ShelfFullTextCacheTask | null, error: Object): void {
    if (task) {
      if (task.notificationFailureHintShown) {
        return;
      }
      task.notificationFailureHintShown = true;
    } else if (this.fullTextCacheNotificationFailureHintShown) {
      return;
    } else {
      this.fullTextCacheNotificationFailureHintShown = true;
    }
    console.warn('书架缓存通知不可用:', error);
    HdsFeedback.showToast(this.shelfFullTextCacheNotificationFailureMessage(error));
  }

  shelfFullTextCacheNotificationFailureMessage(error: Object): string {
    const code = this.notificationErrorCode(error);
    if (code === 1600004 || code === 1600020) {
      return '通知权限未开启，缓存仍会继续';
    }
    if (code === 1600005) {
      return '通知类别已关闭，请检查应用通知设置';
    }
    if (code === 1600009) {
      return '通知发送过快，缓存仍会继续';
    }
    return code > 0 ? `通知发布失败(${code})` : '通知发布失败，请检查应用通知权限';
  }

  notificationErrorCode(error: Object): number {
    const record = error as Record<string, Object>;
    const code = record['code'];
    return typeof code === 'number' ? code as number : 0;
  }

  async getShelfFullTextCacheCancelWantAgent(task: ShelfFullTextCacheTask): Promise<WantAgent> {
    if (task.cancelAgent) {
      return task.cancelAgent;
    }
    const context = getContext(this) as common.UIAbilityContext;
    task.cancelAgent = await wantAgent.getWantAgent({
      wants: [{
        bundleName: context.abilityInfo.bundleName,
        abilityName: 'EntryAbility',
        parameters: {
          cacheAction: 'cancelFullTextCache',
          cacheTaskId: task.taskId,
          cacheTaskKey: task.taskKey,
          bookUrl: task.bookUrl
        }
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: this.fullTextCacheCancelRequestCode(task.bookUrl),
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    return task.cancelAgent;
  }

  async getShelfFullTextCacheOpenWantAgent(task: ShelfFullTextCacheTask): Promise<WantAgent> {
    const context = getContext(this) as common.UIAbilityContext;
    return await wantAgent.getWantAgent({
      wants: [{
        bundleName: context.abilityInfo.bundleName,
        abilityName: 'EntryAbility',
        parameters: {
          bookUrl: task.bookUrl
        }
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: this.fullTextCacheOpenRequestCode(task.bookUrl),
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
  }

  async startShelfFullTextCacheBackgroundRunning(book: Book): Promise<void> {
    if (this.fullTextCacheBackgroundRunning) {
      return;
    }
    try {
      const agent = await this.createShelfFullTextCacheOpenWantAgent(book);
      // 没申请到时登记仍然保留，许可那边会自己重试。
      this.fullTextCacheBackgroundRunning = true;
      await BackgroundPermit.acquire(getContext(this) as common.UIAbilityContext, 'shelf-cache', 'dataTransfer', agent);
    } catch (error) {
      console.warn('启动书架全文缓存后台任务失败:', error);
    }
  }

  async stopShelfFullTextCacheBackgroundRunning(): Promise<void> {
    if (!this.fullTextCacheBackgroundRunning || this.fullTextCacheTasks.size > 0) {
      return;
    }
    this.fullTextCacheBackgroundRunning = false;
    try {
      await BackgroundPermit.release('shelf-cache');
    } catch (error) {
      console.warn('停止书架全文缓存后台任务失败:', error);
    }
  }

  async createShelfFullTextCacheOpenWantAgent(book: Book): Promise<WantAgent> {
    const context = getContext(this) as common.UIAbilityContext;
    return await wantAgent.getWantAgent({
      wants: [{
        bundleName: context.abilityInfo.bundleName,
        abilityName: 'EntryAbility',
        parameters: {
          bookUrl: book.bookUrl || ''
        }
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: this.fullTextCacheOpenRequestCode(book.bookUrl || ''),
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
  }

  buildFullTextCacheTaskKey(book: Book, taskId: number): string {
    return `${this.fullTextCacheHash(book.bookUrl || book.name || 'book')}_${taskId}`;
  }

  fullTextCacheNotificationId(bookUrl: string): number {
    return 260100 + (this.fullTextCacheHash(bookUrl || this.fullTextCacheBookName || 'book') % 100000);
  }

  fullTextCacheCancelRequestCode(bookUrl: string): number {
    return 360100 + (this.fullTextCacheHash(bookUrl || this.fullTextCacheBookName || 'book') % 100000);
  }

  fullTextCacheOpenRequestCode(bookUrl: string): number {
    return 460100 + (this.fullTextCacheHash(bookUrl || this.fullTextCacheBookName || 'book') % 100000);
  }

  fullTextCacheNotificationLabel(bookUrl: string): string {
    return `full_text_cache_${this.fullTextCacheHash(bookUrl || this.fullTextCacheBookName || 'book')}`;
  }

  fullTextCacheHash(value: string): number {
    let hash = 0;
    for (let i = 0; i < value.length; i++) {
      hash = ((hash << 5) - hash) + value.charCodeAt(i);
      hash |= 0;
    }
    return Math.abs(hash);
  }

  parseChapterRange(raw: string, total: number): number[] {
    const value = (raw || '').trim();
    if (!value || total <= 0) return [];
    const normalized = value.replace(/[，、；;]/g, ',').replace(/[～至]/g, '-');
    const result = new Set<number>();
    for (const part of normalized.split(/[\s,]+/)) {
      if (!part) continue;
      const range = part.match(/^(\d+)\s*-\s*(\d+)$/);
      if (range) {
        const start = Number.parseInt(range[1], 10);
        const end = Number.parseInt(range[2], 10);
        if (start < 1 || end < 1 || start > total || end > total) return [];
        const low = Math.min(start, end);
        const high = Math.max(start, end);
        for (let chapterNumber = low; chapterNumber <= high; chapterNumber++) {
          result.add(chapterNumber - 1);
        }
        continue;
      }
      if (!/^\d+$/.test(part)) return [];
      const chapterNumber = Number.parseInt(part, 10);
      if (chapterNumber < 1 || chapterNumber > total) return [];
      result.add(chapterNumber - 1);
    }
    return Array.from(result).sort((left: number, right: number) => left - right);
  }

  /**
   * Range and single-chapter caching both run as background tasks. They used to await every chapter
   * on the UI thread, which blocked the panel and made it unclosable for the whole download.
   */
  async cacheChapterRange(): Promise<void> {
    const total = this.cacheChapters.length;
    const indexes = this.parseChapterRange(this.cacheRangeDraft, total);
    if (indexes.length === 0) {
      HdsFeedback.showToast(`请输入有效章节范围（1-${total}）`);
      return;
    }
    await this.startScopedShelfCache(indexes, '章节');
  }

  async cacheSingleChapter(index: number): Promise<void> {
    await this.startScopedShelfCache([index], '章节');
  }

  async startScopedShelfCache(indexes: number[], scopeLabel: string): Promise<void> {
    const book = this.cacheTargetBook;
    if (!book || indexes.length === 0) {
      return;
    }
    if (this.isBookCaching(book)) {
      this.showCacheFeedback('该书正在后台缓存，请稍候');
      return;
    }
    if (!book.origin || book.origin === 'local') {
      HdsFeedback.showToast('本地书籍无需缓存');
      return;
    }
    const audio = BookTypeSupport.isAudio(book);
    const network = audio ? await AudioOfflineDownloadPrompt.prepare(this.getUIContext(), this.appDarkMode, indexes.length) :
      AudioOfflineDownloadPrompt.WIFI;
    if (network === AudioOfflineDownloadPrompt.CANCEL) return;
    // The panel stays open so progress and the "已缓存" marks stay visible; closing it is the
    // user's choice and never interrupts the task.
    this.showCacheFeedback(`已转入后台${audio ? '下载' : '缓存'} ${indexes.length} 章，可在通知栏取消`);
    this.startShelfCacheTask(book, indexes, audio ? '音频章节' : scopeLabel, network === AudioOfflineDownloadPrompt.CELLULAR);
  }

  /** 听书页的"下载"把请求交给这里，与书架菜单里的下载走同一个后台任务。 */
  onAudioOfflineDownloadRequest(): void {
    const request = AudioOfflineDownloadPrompt.parse(this.audioOfflineDownloadRequest);
    if (!request) return;
    AppStorage.setOrCreate(AudioOfflineDownloadPrompt.ACK_KEY, request.nonce);
    this.startRequestedAudioDownload(request.bookUrl, request.chapterIndexes, request.allowCellular).catch((error: Error) => {
      console.error('启动听书页下载任务失败:', error);
      this.showCacheFeedback('下载失败');
    });
  }

  async startRequestedAudioDownload(bookUrl: string, indexes: number[], allowCellular: boolean): Promise<void> {
    const db = AppDatabase.getInstance();
    await db.initWithContext(getContext(this));
    const book = await db.getBook(bookUrl);
    if (!book || !book.origin || book.origin === 'local') {
      this.showCacheFeedback('书架里没有这本书，加入书架后再下载');
      return;
    }
    if (this.isBookCaching(book)) {
      this.showCacheFeedback('该书正在后台下载，请稍候');
      return;
    }
    this.showCacheFeedback(indexes.length > 0 ? `已转入后台下载 ${indexes.length} 章，可在通知栏取消` :
      '已转入后台下载，可在通知栏取消');
    this.startShelfCacheTask(book, indexes, indexes.length > 0 ? '音频章节' : '音频', allowCellular);
  }

  startShelfCacheTask(book: Book, indexes: number[], scopeLabel: string, allowCellular: boolean = false): void {
    const task = this.createShelfFullTextCacheTask(book, ++this.fullTextCacheTaskId, indexes, scopeLabel, allowCellular);
    this.runShelfFullTextCache(book, task).catch((error: Error) => {
      console.error('书架指定章节缓存任务失败:', error);
      // 空间不足、达到离线音频上限要让用户知道原因，其他失败统一提示。
      const reason = error?.message === AudioOfflineStore.STORAGE_FAILURE || error?.message === AudioOfflineStore.CAP_REACHED ?
        error.message : '缓存失败';
      this.setFullTextCacheStatus(task, reason);
      this.showCacheFeedback(reason);
      this.publishShelfFullTextCacheNotification(task, reason,
        this.shelfFullTextCacheProgressText(task), false).catch((e: Error) => {
        console.warn('更新书架缓存失败通知失败:', e);
      });
      this.finishShelfFullTextCacheTask(task);
      this.stopShelfFullTextCacheBackgroundRunning().catch((e: Error) => {
        console.warn('停止书架缓存后台任务失败:', e);
      });
    });
  }

  async clearCachedChapters(): Promise<void> {
    if (!this.cacheTargetBook) {
      return;
    }
    if (this.isCacheTargetBookCaching()) {
      HdsFeedback.showToast('缓存进行中，稍后再清除');
      return;
    }
    const book = this.cacheTargetBook;
    if (!book.bookUrl) {
      HdsFeedback.showToast('书籍地址为空');
      return;
    }
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      await db.deleteBookCachedContent(book.bookUrl);
      const audio = BookTypeSupport.isAudio(book);
      if (audio) await AudioOfflineStore.clearBook(book.bookUrl);
      const engine = ReadBookEngine.get();
      if (engine.book?.bookUrl === book.bookUrl) {
        engine.clearCurrentBookMemoryCache();
        await engine.syncChapterCacheDates();
        this.cacheChapters = [...engine.chapters];
      } else {
        for (const chapter of this.cacheChapters) {
          chapter.cacheDate = 0;
        }
        this.cacheChapters = [...this.cacheChapters];
      }
      this.cacheStatus = audio ? '已删除已下载音频' : '已清除缓存章节';
      this.showCacheFeedback(this.cacheStatus);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    } catch (e) {
      console.error('清除缓存章节失败:', e);
      this.cacheStatus = '清除缓存失败';
      this.showCacheFeedback('清除缓存失败');
    }
  }

  /** 下拉松手：书架立刻弹回，检查放到后台；已在检查（含冷启动静默刷新）时只亮出胶囊并弹一下。 */
  onShelfPullRefresh(): void {
    // 等 Refresh 把 refreshing 双向写成 true 之后再收回，否则可能被它覆盖、列表停在下拉位置。
    setTimeout(() => {
      this.isShelfRefreshing = false;
    }, 0);
    if (this.shelfRefreshRunning) {
      this.showShelfRefreshCapsule();
      this.bumpShelfRefreshCapsule();
      return;
    }
    this.refreshBookshelfToc();
  }

  async refreshBookshelfToc(silent: boolean = false): Promise<void> {
    if (this.batchSwitchRunning) {
      // 胶囊正被批量换源占着，换完再查。
      if (!silent) {
        this.showShelfRefreshCapsule();
        this.bumpShelfRefreshCapsule();
      }
      return;
    }
    if (this.shelfRefreshRunning) {
      if (!silent) {
        this.showShelfRefreshCapsule();
        this.bumpShelfRefreshCapsule();
      }
      return;
    }
    if (!silent && this.shelfShowsLocalOnly()) {
      await this.refreshLocalBooks();
      return;
    }
    const shelfBooks = silent ? [...this.allBooks] : [...this.books];
    let skippedFinished = 0;
    const checkedSince = Date.now() - SHELF_SILENT_REFRESH_RECHECK_MS;
    // 只认书架检查成功的时间（见 ShelfRefreshCheckStore）：开书、加书架、云同步恢复不算查过。
    const checkedTimes = silent ? await ShelfRefreshCheckStore.load(getContext(this)) : new Map<string, number>();
    if (this.shelfRefreshRunning || this.batchSwitchRunning) return;
    const targets = shelfBooks.filter((book: Book) => {
      if (!book.bookUrl || LocalBookService.isLocalBook(book) || !book.canUpdate) return false;
      // 静默检查不重查不久前查过的书：书多时频繁开关软件，每次都整架重查会让启动后一直卡。
      if (silent && ShelfRefreshCheckStore.checkedAt(checkedTimes, book.bookUrl) > checkedSince) return false;
      if (this.isFinishedBook(book)) {
        skippedFinished++;
        return false;
      }
      return true;
    });
    if (targets.length === 0) {
      this.shelfLastRefreshAt = Date.now();
      if (!silent && shelfBooks.length > 0) {
        HdsFeedback.showToast(skippedFinished > 0 ? `没有可刷新的连载书籍，已跳过${skippedFinished}本完结` :
          '没有可刷新的网络书籍');
      }
      return;
    }
    this.shelfRefreshRunning = true;
    this.batchSwitchActive = false;
    this.batchSwitchItems = [];
    this.shelfRefreshTotal = targets.length;
    this.shelfRefreshChecked = 0;
    this.shelfRefreshActive = [];
    this.shelfRefreshFailures = [];
    this.shelfRefreshUpdates = [];
    this.shelfRefreshFailedUrls = [];
    this.startShelfRefreshTicker();
    if (!silent) {
      this.showShelfRefreshCapsule();
    }
    const refreshStartedAt = Date.now();
    let updated = 0;
    let failed = 0;
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const pending: Book[] = [...targets];
      const sourceActive: Map<string, number> = new Map();
      let waiters: (() => void)[] = [];
      const takeNext = (): Book | null => {
        const index = pending.findIndex((book: Book): boolean =>
          (sourceActive.get(book.origin) || 0) < SHELF_REFRESH_PER_SOURCE);
        if (index < 0) return null;
        const book = pending.splice(index, 1)[0];
        sourceActive.set(book.origin, (sourceActive.get(book.origin) || 0) + 1);
        return book;
      };
      const release = (origin: string): void => {
        sourceActive.set(origin, Math.max(0, (sourceActive.get(origin) || 0) - 1));
        const woken = waiters;
        waiters = [];
        woken.forEach((wake: () => void) => wake());
      };
      const runWorker = async (): Promise<void> => {
        // 每路一个引擎：引擎持有当前书的目录与会话，不能在两本书之间共用。
        let engine = ReadBookEngine.createShelfRefreshWorker();
        engine.chapterUpdateBatchTime = refreshStartedAt;
        while (pending.length > 0) {
          // 静默检查时手指在书架上就先不派新书，已在查的照常跑完。
          if (silent) await this.waitForShelfIdle();
          if (pending.length === 0) break;
          const shelfBook = takeNext();
          if (!shelfBook) {
            // 剩下的书所属书源都已满额，等任意一本刷完再挑。
            await new Promise<void>((resolve: () => void) => {
              waiters.push(resolve);
            });
            continue;
          }
          this.beginShelfRefreshBook(shelfBook);
          try {
            const result = await this.runShelfRefreshBook(engine, db, shelfBook, refreshStartedAt);
            if (result.abandoned) {
              // 旧引擎可能还卡在这本书上，丢给它自己跑完，这一路换新的。
              engine = ReadBookEngine.createShelfRefreshWorker();
              engine.chapterUpdateBatchTime = refreshStartedAt;
            }
            if (result.error) {
              failed++;
              console.error('刷新书架目录失败:', shelfBook.name, result.error);
              await this.recordShelfRefreshFailure(db, shelfBook, result.error);
            } else {
              if (!result.abandoned) ShelfRefreshCheckStore.mark(shelfBook.bookUrl, Date.now());
              if (result.update) {
                updated++;
                this.shelfRefreshUpdates = [...this.shelfRefreshUpdates, result.update];
              }
            }
          } finally {
            this.shelfRefreshChecked++;
            this.endShelfRefreshBook(shelfBook.bookUrl);
            release(shelfBook.origin);
          }
        }
      };
      const workers: Promise<void>[] = [];
      const workerCount = Math.min(SHELF_REFRESH_CONCURRENCY, targets.length);
      for (let i = 0; i < workerCount; i++) {
        workers.push(runWorker());
      }
      await Promise.all(workers);
      await this.loadBooks();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      this.finishShelfRefreshCapsule(updated > 0 ? `${updated} 本有更新` : '没有新章节',
        failed > 0 ? ` · ${failed} 本失败` : '');
    } catch (e) {
      console.error('刷新书架失败:', e);
      if (this.shelfRefreshCapsuleVisible) {
        this.hideShelfRefreshCapsule();
        HdsFeedback.showToast('书架刷新失败');
      }
    } finally {
      this.shelfLastRefreshAt = Date.now();
      ShelfRefreshCheckStore.flush(getContext(this)).catch((): void => {});
      this.shelfRefreshRunning = false;
      this.shelfRefreshStatus = RefreshStatus.Inactive;
      this.shelfRefreshActive = [];
      this.shelfRefreshCancels.clear();
      this.stopShelfRefreshTicker();
    }
  }

  /** 刷一本书，带超时与手动跳过；被放弃时 refreshShelfBookToc 仍在后台跑，晚到的结果照常落库。 */
  async runShelfRefreshBook(engine: ReadBookEngine, db: AppDatabase, shelfBook: Book,
    refreshStartedAt: number): Promise<ShelfRefreshResult> {
    let timer: number = -1;
    const cancelled = new Promise<ShelfRefreshResult>((resolve: (result: ShelfRefreshResult) => void) => {
      const cancel = (reason: string): void => resolve(new ShelfRefreshResult(null, reason, true));
      this.shelfRefreshCancels.set(shelfBook.bookUrl, cancel);
      timer = setTimeout(() => cancel(`${Math.round(SHELF_REFRESH_BOOK_TIMEOUT_MS / 1000)} 秒未返回`),
        SHELF_REFRESH_BOOK_TIMEOUT_MS);
    });
    const work = this.refreshShelfBookToc(engine, db, shelfBook, refreshStartedAt)
      .then((update: ShelfRefreshUpdate | null): ShelfRefreshResult => new ShelfRefreshResult(update, '', false))
      .catch((e: Error): ShelfRefreshResult => new ShelfRefreshResult(null, this.shelfRefreshErrorText(e), false));
    try {
      return await Promise.race([work, cancelled]);
    } finally {
      clearTimeout(timer);
      this.shelfRefreshCancels.delete(shelfBook.bookUrl);
    }
  }

  shelfRefreshErrorText(e: Error): string {
    const message = (e && e.message ? e.message : `${e}`).replace(/\s+/g, ' ').trim();
    if (!message || message === 'undefined' || message === '[object Object]') return '书源出错';
    return message.length > 24 ? `${message.substring(0, 24)}…` : message;
  }

  /** 记下失败原因：落库给下次打开书架用，同时立刻在封面上标出。 */
  async recordShelfRefreshFailure(db: AppDatabase, shelfBook: Book, reason: string): Promise<void> {
    this.shelfRefreshFailures = [...this.shelfRefreshFailures, new ShelfRefreshFailure(shelfBook, reason)];
    if (!this.shelfRefreshFailedUrls.includes(shelfBook.bookUrl)) {
      this.shelfRefreshFailedUrls = [...this.shelfRefreshFailedUrls, shelfBook.bookUrl];
    }
    try {
      const current = await db.getBook(shelfBook.bookUrl);
      if (!current) return;
      current.putVariable(SHELF_REFRESH_ERROR_VARIABLE, reason);
      await db.updateBook(current, false, 'shelf_refresh_failed');
    } catch (e) {
      console.error('记录书架检查失败原因失败:', shelfBook.name, e);
    }
  }

  beginShelfRefreshBook(book: Book): void {
    this.shelfRefreshActive = [...this.shelfRefreshActive, new ShelfRefreshActiveBook(book, Date.now())];
  }

  endShelfRefreshBook(bookUrl: string): void {
    this.shelfRefreshActive = this.shelfRefreshActive.filter((item: ShelfRefreshActiveBook): boolean =>
      item.book.bookUrl !== bookUrl);
  }

  /** 清单里的“跳过”：这本算失败，这一路马上去查下一本。 */
  skipShelfRefreshBook(bookUrl: string): void {
    const cancel = this.shelfRefreshCancels.get(bookUrl);
    if (cancel) cancel('已跳过');
  }

  startShelfRefreshTicker(): void {
    this.stopShelfRefreshTicker();
    this.shelfRefreshNow = Date.now();
    this.shelfRefreshTicker = setInterval(() => {
      this.shelfRefreshNow = Date.now();
    }, 1000);
  }

  stopShelfRefreshTicker(): void {
    if (this.shelfRefreshTicker >= 0) {
      clearInterval(this.shelfRefreshTicker);
      this.shelfRefreshTicker = -1;
    }
  }

  /** 正在查时返回开始时间，否则 0。 */
  shelfRefreshActiveStart(bookUrl: string): number {
    const item = this.shelfRefreshActive.find((entry: ShelfRefreshActiveBook): boolean => entry.book.bookUrl === bookUrl);
    return item ? item.startedAt : 0;
  }

  shelfRefreshElapsed(startedAt: number): number {
    return startedAt > 0 ? Math.max(0, this.shelfRefreshNow - startedAt) : 0;
  }

  shelfRefreshElapsedText(startedAt: number): string {
    return `${Math.floor(this.shelfRefreshElapsed(startedAt) / 1000)}秒`;
  }

  shelfRefreshErrorReason(book: Book): string {
    const failure = this.shelfRefreshFailures.find((item: ShelfRefreshFailure): boolean =>
      item.book.bookUrl === book.bookUrl);
    if (failure && this.shelfRefreshFailedUrls.includes(book.bookUrl)) return failure.reason;
    return book.getVariable(SHELF_REFRESH_ERROR_VARIABLE) || '';
  }

  hasShelfRefreshError(book: Book): boolean {
    // 关了“检查更新”的书不参与刷新，旧的失败标记也不再显示。
    if (!book.canUpdate) return false;
    return this.shelfRefreshFailedUrls.includes(book.bookUrl) || !!book.getVariable(SHELF_REFRESH_ERROR_VARIABLE);
  }

  /** 点开书或换源后清掉失败标记。 */
  clearShelfRefreshError(bookUrl: string): void {
    this.shelfRefreshFailedUrls = this.shelfRefreshFailedUrls.filter((url: string): boolean => url !== bookUrl);
    const book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    if (book && book.getVariable(SHELF_REFRESH_ERROR_VARIABLE)) {
      book.putVariable(SHELF_REFRESH_ERROR_VARIABLE, '');
    }
    const persist = async (): Promise<void> => {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const current = await db.getBook(bookUrl);
      if (!current || !current.getVariable(SHELF_REFRESH_ERROR_VARIABLE)) return;
      current.putVariable(SHELF_REFRESH_ERROR_VARIABLE, '');
      await db.updateBook(current, false, 'shelf_refresh_error_cleared');
    };
    persist().catch((e: Error) => console.error('清除书架检查失败标记失败:', bookUrl, e));
  }

  /** 刷新一本书的目录并记下检查结果与更新角标；这次发现新章节时返回新增章数与最新章名，否则 null。 */
  async refreshShelfBookToc(engine: ReadBookEngine, db: AppDatabase, shelfBook: Book,
    refreshStartedAt: number): Promise<ShelfRefreshUpdate | null> {
    const freshBook = await db.getBook(shelfBook.bookUrl) || shelfBook;
    const beforeUpdateTime = BookshelfSortHelper.getBookUpdateTime(freshBook);
    const beforeChapterCount = freshBook.totalChapterNum;
    const hadPendingUpdate = this.hasShelfBookUpdate(freshBook);
    await engine.openBook(freshBook);
    if (!engine.source) throw new Error('书源不存在或已删除');
    await engine.refreshToc();
    // 没取到目录时引擎保留旧目录、不报错；这里要算作失败标出原因，不能当成“检查过、没有新章节”。
    if (engine.lastTocRefreshError || engine.chapters.length === 0) {
      throw new Error(engine.lastTocRefreshError || '没有取到目录');
    }
    const refreshedBook = await db.getBook(shelfBook.bookUrl);
    if (!refreshedBook) return null;
    refreshedBook.lastCheckTime = Date.now();
    refreshedBook.lastCheckCount = engine.chapters.length;
    if (engine.chapters.length > 0) {
      refreshedBook.totalChapterNum = engine.chapters.length;
      refreshedBook.latestChapterTitle = engine.chapters[engine.chapters.length - 1].title;
    }
    const hasNewUpdate = BookshelfSortHelper.getBookUpdateTime(refreshedBook) > beforeUpdateTime;
    const acknowledgedAt = this.shelfUpdateAcknowledgedAt.get(refreshedBook.bookUrl) || 0;
    const keepPendingUpdate = hadPendingUpdate && acknowledgedAt === 0;
    const keepNewUpdate = hasNewUpdate && acknowledgedAt < refreshStartedAt;
    refreshedBook.putVariable(ShelfUpdateBadge.VARIABLE,
      keepPendingUpdate || keepNewUpdate ? '1' : '');
    refreshedBook.putVariable(SHELF_REFRESH_ERROR_VARIABLE, '');
    await db.updateBook(refreshedBook);
    if (!hasNewUpdate) return null;
    const newChapters = beforeChapterCount > 0 ? Math.max(0, engine.chapters.length - beforeChapterCount) : 0;
    return new ShelfRefreshUpdate(refreshedBook, newChapters,
      ReaderReplaceRuleStore.displayTitle((refreshedBook.latestChapterTitle || '').trim(), refreshedBook));
  }

  /** 带刷新失败标记的网络书：清单里“全部自动换源”的对象。 */
  shelfRepairTargets(): Book[] {
    return this.allBooks.filter((book: Book): boolean =>
      !!book.bookUrl && !LocalBookService.isLocalBook(book) && this.hasShelfRefreshError(book));
  }

  /** 数据备份页导入完成后请求自动换源：书源不在本机的书，加上已标失败的书。 */
  onBatchSwitchRequest(): void {
    if (this.shelfBatchSwitchRequest <= 0) return;
    this.shelfBatchSwitchRequest = 0;
    const collect = async (): Promise<void> => {
      await this.loadBooks();
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const known = await db.getBookSourceAddedTimes();
      this.startBatchSourceSwitch(this.allBooks.filter((book: Book): boolean =>
        !!book.bookUrl && !LocalBookService.isLocalBook(book) &&
          (!known.has(book.origin) || this.hasShelfRefreshError(book))));
    };
    collect().catch((e: Error) => console.error('准备批量换源失败:', e));
  }

  /** 给一批书自动找新书源并换过去；进度在胶囊里，点开是清单。 */
  async startBatchSourceSwitch(books: Book[]): Promise<void> {
    if (this.batchSwitchRunning) {
      HdsFeedback.showToast('正在自动换源');
      return;
    }
    if (this.shelfRefreshRunning) {
      HdsFeedback.showToast('正在检查更新，查完再换源');
      return;
    }
    const targets = books.filter((book: Book): boolean => !!book.bookUrl && !LocalBookService.isLocalBook(book));
    if (targets.length === 0) {
      HdsFeedback.showToast('没有需要换源的网络书籍');
      return;
    }
    const runner = new BatchSourceSwitch(getContext(this), targets, (): void => this.scheduleBatchSwitchSync(),
      (previousUrl: string, _book: Book): void => {
        this.shelfRefreshFailedUrls = this.shelfRefreshFailedUrls.filter((url: string): boolean => url !== previousUrl);
        this.shelfRefreshFailures = this.shelfRefreshFailures.filter((item: ShelfRefreshFailure): boolean =>
          item.book.bookUrl !== previousUrl);
      });
    this.batchSwitch = runner;
    this.batchSwitchActive = true;
    this.batchSwitchRunning = true;
    this.shelfRefreshTotal = targets.length;
    this.shelfRefreshChecked = 0;
    this.syncBatchSwitchItems();
    this.startShelfRefreshTicker();
    this.showShelfRefreshCapsule();
    try {
      await runner.run();
    } catch (e) {
      console.error('批量换源失败:', e);
    } finally {
      this.batchSwitchRunning = false;
      this.stopShelfRefreshTicker();
      this.syncBatchSwitchItems();
    }
    try {
      await this.loadBooks();
    } catch (e) {
      console.error('批量换源后重载书架失败:', e);
    }
    const switched = runner.count(BatchSwitchItem.SWITCHED);
    const missing = runner.count(BatchSwitchItem.MISSING);
    const left = runner.count(BatchSwitchItem.QUEUED);
    this.finishShelfRefreshCapsule(switched > 0 ? `已换 ${switched} 本` : '没有换成',
      `${missing > 0 ? ` · 未找到 ${missing}` : ''}${left > 0 ? ` · 未处理 ${left}` : ''}`);
  }

  stopBatchSourceSwitch(): void {
    this.batchSwitch?.stop();
  }

  /** 执行器的进度回调很密（每搜完一个书源一次），合并成每 120ms 最多刷一次。 */
  scheduleBatchSwitchSync(): void {
    if (this.batchSwitchSyncTimer >= 0) return;
    this.batchSwitchSyncTimer = setTimeout(() => {
      this.batchSwitchSyncTimer = -1;
      this.syncBatchSwitchItems();
    }, 120);
  }

  syncBatchSwitchItems(): void {
    const runner = this.batchSwitch;
    if (!runner) return;
    this.batchSwitchItems = runner.items.map((item: BatchSwitchItem): BatchSwitchItem => {
      const copy = new BatchSwitchItem(item.book);
      copy.state = item.state;
      copy.detail = item.detail;
      copy.startedAt = item.startedAt;
      copy.switched = item.switched;
      return copy;
    });
    this.shelfRefreshChecked = runner.count(BatchSwitchItem.SWITCHED) + runner.count(BatchSwitchItem.MISSING);
  }

  batchSwitchItemsOf(state: number): BatchSwitchItem[] {
    return this.batchSwitchItems.filter((item: BatchSwitchItem): boolean => item.state === state);
  }

  /** 清单里点已换或未找到的书：打开换源面板，自己挑书源。 */
  openBatchSwitchItem(item: BatchSwitchItem): void {
    const url = (item.switched || item.book).bookUrl;
    const book = this.allBooks.find((entry: Book): boolean => entry.bookUrl === url) || item.switched || item.book;
    this.closeShelfRefreshSheet();
    setTimeout(() => this.openShelfChangeSource(book), 0);
  }

  async refreshLocalBooks(): Promise<void> {
    if (this.batchSwitchRunning) return;
    this.batchSwitchActive = false;
    this.shelfRefreshRunning = true;
    this.shelfRefreshTotal = 0;
    this.shelfRefreshChecked = 0;
    this.shelfRefreshCapsuleText = '正在刷新本地书籍';
    this.showShelfRefreshCapsule();
    try {
      await this.loadBooks();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      this.finishShelfRefreshCapsule('本地书架已刷新', '');
    } catch (e) {
      console.error('刷新本地书籍失败:', e);
      this.hideShelfRefreshCapsule();
      HdsFeedback.showToast('本地书架刷新失败');
    } finally {
      this.shelfRefreshRunning = false;
      this.shelfRefreshStatus = RefreshStatus.Inactive;
    }
  }

  /** 胶囊跟随的标题行收起量；分组页标题栏不收起。 */
  shelfRefreshCapsuleCollapse(): number {
    return this.isTileGroupPage() ? 0 : this.shelfHeaderCollapseValue();
  }

  showShelfRefreshCapsule(): void {
    this.clearShelfRefreshCapsuleTimer();
    this.shelfRefreshSummaryPending = false;
    this.shelfRefreshCapsuleDone = false;
    if (this.shelfRefreshCapsuleVisible) return;
    animateTo({ curve: curves.springMotion(0.42, 0.82) }, () => {
      this.shelfRefreshCapsuleVisible = true;
    });
  }

  /** 显示完成结果；标题行收着（胶囊随之隐藏）时先挂起，等标题行完整展开再显示。 */
  finishShelfRefreshCapsule(text: string, subText: string): void {
    if (!this.shelfRefreshCapsuleVisible) return;
    this.shelfRefreshCapsuleText = text;
    this.shelfRefreshCapsuleSubText = subText;
    this.shelfRefreshCapsuleDone = true;
    if (this.shelfRefreshCapsuleCollapse() >= CollapsingHeader.DISTANCE / 2) {
      this.shelfRefreshSummaryPending = true;
      return;
    }
    this.revealShelfRefreshSummary();
  }

  revealShelfRefreshSummary(): void {
    this.shelfRefreshSummaryPending = false;
    this.bumpShelfRefreshCapsule();
    this.clearShelfRefreshCapsuleTimer();
    // 清单开着时等它关掉再收（见 closeShelfRefreshSheet）；有更新或失败的书多留一会儿，方便点开看是哪几本。
    if (this.shelfRefreshSheetVisible) return;
    this.shelfRefreshCapsuleTimer = setTimeout(() => {
      this.shelfRefreshCapsuleTimer = -1;
      this.hideShelfRefreshCapsule();
    }, this.shelfRefreshFailures.length > 0 || this.shelfRefreshUpdates.length > 0 || this.batchSwitchActive ?
      4000 : 2400);
  }

  hideShelfRefreshCapsule(): void {
    this.clearShelfRefreshCapsuleTimer();
    this.shelfRefreshSummaryPending = false;
    if (!this.shelfRefreshCapsuleVisible) return;
    animateTo({ duration: 240, curve: Curve.FastOutSlowIn }, () => {
      this.shelfRefreshCapsuleVisible = false;
    });
  }

  clearShelfRefreshCapsuleTimer(): void {
    if (this.shelfRefreshCapsuleTimer >= 0) {
      clearTimeout(this.shelfRefreshCapsuleTimer);
      this.shelfRefreshCapsuleTimer = -1;
    }
  }

  bumpShelfRefreshCapsule(): void {
    if (!this.shelfRefreshCapsuleVisible) return;
    animateTo({
      duration: 140, curve: Curve.FastOutSlowIn, onFinish: () => {
        animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
          this.shelfRefreshCapsuleScale = 1;
        });
      }
    }, () => {
      this.shelfRefreshCapsuleScale = 1.08;
    });
  }

  onShelfHeaderCollapseChanged(): void {
    if (this.shelfRefreshSummaryPending && this.shelfRefreshCapsuleCollapse() === 0) {
      this.revealShelfRefreshSummary();
    }
  }

  isFinishedBook(book: Book): boolean {
    return this.shelfBookStatusMarker(book) === 'finished';
  }

  /** 从分类、书源状态和自定义标签里读出的完结标记：'finished'、'ongoing'，读不出时为空串。 */
  shelfBookStatusMarker(book: Book): string {
    const kind = `${book.kind || ''}`;
    const text = `${kind},${book.status || ''},${book.customTag || ''}`.replace(/\s+/g, '');
    if (!text.replace(/,/g, '')) {
      return '';
    }
    if (/(连载中|連載中|连载|連載|未完结|未完結|未完|更新中|ongoing|serializing)/i.test(text)) {
      return 'ongoing';
    }
    // 状态和自定义标签按含字判断；分类里常塞着一串标签（聚合书源尤其多），只认整个标签就是“完结”一类的，
    // 免得“全本推荐”“完本神作”之类的分类名把连载书当成完结、检查更新时跳过。
    const marks = `${book.status || ''},${book.customTag || ''}`.replace(/\s+/g, '');
    if (/(已完结|已完結|完结|完結|完本|全本|完$|completed|complete|finished)/i.test(marks)) return 'finished';
    const finishedTag = /^(状态[:：]?)?(已完结|已完結|完结|完結|已完本|完本|全本|已完|completed|complete|finished)$/i;
    return kind.split(/[,，、|/;；\s]+/).some((tag: string): boolean => finishedTag.test(tag.trim())) ?
      'finished' : '';
  }

  /** 书源标了完结算已完结；本地书是完整文件，除非标了连载也算已完结；其余都算连载中。 */
  isShelfBookFinished(book: Book): boolean {
    const marker = this.shelfBookStatusMarker(book);
    if (marker) {
      return marker === 'finished';
    }
    return LocalBookService.isLocalBook(book);
  }

  trackShelfRefreshPullOffset(offset: number): void {
    if (this.isShelfRefreshing) {
      return;
    }
    if (this.shelfRefreshStatus !== RefreshStatus.Drag && this.shelfRefreshStatus !== RefreshStatus.OverDrag) {
      return;
    }
    if (this.shelfRefreshPullRetracting) {
      if (offset > this.shelfRefreshPullTrough + SHELF_REFRESH_PULL_DIRECTION_SLOP) {
        this.shelfRefreshPullRetracting = false;
        this.shelfRefreshPullPeak = offset;
      } else {
        this.shelfRefreshPullTrough = Math.min(this.shelfRefreshPullTrough, offset);
      }
    } else if (this.shelfRefreshStatus === RefreshStatus.Drag &&
      offset < this.shelfRefreshPullPeak - SHELF_REFRESH_PULL_DIRECTION_SLOP) {
      // 只收起“下拉检查更新”；“松手检查更新”阶段往回推仍会刷新，提示要留着。
      this.shelfRefreshPullRetracting = true;
      this.shelfRefreshPullTrough = offset;
    } else {
      this.shelfRefreshPullPeak = Math.max(this.shelfRefreshPullPeak, offset);
    }
  }

  resetShelfRefreshPullTracking(): void {
    this.shelfRefreshPullPeak = 0;
    this.shelfRefreshPullTrough = 0;
    this.shelfRefreshPullRetracting = false;
  }

  updateShelfRefreshPrompt(state: RefreshStatus): void {
    if (state === RefreshStatus.Inactive || state === RefreshStatus.Done || state === RefreshStatus.Refresh) {
      this.resetShelfRefreshPullTracking();
    }
    if (state === RefreshStatus.Inactive) {
      this.shelfRefreshPullOffset = 0;
      this.pullShelfCaseWithRefresh(0, this.shelfPageKey());
    }
    if (state === RefreshStatus.OverDrag && this.shelfRefreshStatus === RefreshStatus.Drag) {
      ReaderHaptics.uiTick();
    }
    this.shelfRefreshStatus = state;
    if (this.shelfRefreshRunning) {
      this.shelfRefreshPrompt = '正在检查';
      return;
    }
    if (state === RefreshStatus.Refresh || state === RefreshStatus.Done) {
      // 松手后书架立刻弹回，提示停在“松手”那一句跟着淡出。
      return;
    }
    const localOnly = this.shelfShowsLocalOnly();
    if (state === RefreshStatus.OverDrag) {
      this.shelfRefreshPrompt = localOnly ? '松手刷新' : '松手检查更新';
    } else {
      this.shelfRefreshPrompt = localOnly ? '下拉刷新' : '下拉检查更新';
    }
  }

  shouldShowShelfRefreshStatus(): boolean {
    if (this.shelfRefreshPullRetracting) return false;
    if (this.shelfRefreshStatus === RefreshStatus.Drag || this.shelfRefreshStatus === RefreshStatus.OverDrag) {
      return true;
    }
    // 弹回途中按下拉距离淡出，回到原位即消失。
    return (this.shelfRefreshStatus === RefreshStatus.Refresh || this.shelfRefreshStatus === RefreshStatus.Done) &&
      this.shelfRefreshPullOffset > 1;
  }

  /** 翻书指示：0 合拢，1 到达松手线完全翻开。 */
  shelfRefreshPullProgress(): number {
    return Math.max(0, Math.min(1, this.shelfRefreshPullOffset / SHELF_REFRESH_TRIGGER_OFFSET));
  }

  shelfRefreshPullOver(): boolean {
    return this.shelfRefreshStatus === RefreshStatus.OverDrag ||
      this.shelfRefreshPullOffset >= SHELF_REFRESH_TRIGGER_OFFSET;
  }

  shelfRefreshIndicatorColor(): ResourceColor {
    return this.shelfRefreshPullOver() ? this.accentColor() : this.secondaryTextColor();
  }

  async updateShelfBook(book: Book): Promise<void> {
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      await db.updateBook(book);
      this.books = this.books.map((item: Book) => item.bookUrl === book.bookUrl ? book : item);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    } catch (e) {
      console.error('更新书籍失败:', e);
      HdsFeedback.showToast('保存失败');
    }
  }

  cachedChapterTextColor(): string {
    return this.appDarkMode ? '#DDEFE5' : '#244B35';
  }

  @Builder
  shelfRefreshBuilder() {
    // Refresh translates its builder back to y=0 during Done. The bookshelf header is an
    // immersive glass overlay, so a visible builder would travel through that overlay. Keep the
    // layout placeholder here and render the status in a fixed sibling below the full header.
    Row()
      .height(48)
      .width('100%')
      .opacity(0)
  }

  /** 翻书指示的一页：从书脊处按下拉进度展开到 angle 度。angle 只传常量，进度在这里读状态。 */
  @Builder
  shelfRefreshFanPage(angle: number) {
    Column()
      .width(2)
      .height(16)
      .borderRadius(1)
      .backgroundColor(this.shelfRefreshIndicatorColor())
      .rotate({ angle: angle * this.shelfRefreshPullProgress(), centerX: '50%', centerY: '100%' })
      .margin({ bottom: 3 })
  }

  @Builder
  shelfRefreshPullIndicator() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.Bottom }) {
        this.shelfRefreshFanPage(-62)
        this.shelfRefreshFanPage(-31)
        this.shelfRefreshFanPage(0)
        this.shelfRefreshFanPage(31)
        this.shelfRefreshFanPage(62)
        Row()
          .width(26)
          .height(2.4)
          .borderRadius(1.2)
          .backgroundColor(this.shelfRefreshIndicatorColor())
      }
      .width(36)
      .height(30)
      Text(this.shelfRefreshPrompt)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.secondaryTextColor())
        .maxLines(1)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    // 指示放在顶栏下方露出的空隙里居中，不随 Refresh 的 builder 穿过毛玻璃顶栏。
    .position({
      x: 0,
      y: this.bookshelfTopOverlayHeight(this.shelfPageKey()) +
        Math.max(0, (this.shelfRefreshPullOffset - SHELF_REFRESH_INDICATOR_HEIGHT) / 2)
    })
    .opacity(Math.min(1, this.shelfRefreshPullProgress() * 1.4))
    .zIndex(3)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }

  /** 进度胶囊文字：检查中显示进度，完成或只刷本地书时显示 shelfRefreshCapsuleText。 */
  shelfRefreshCapsuleLabel(): string {
    if (this.shelfRefreshCapsuleDone || this.shelfRefreshTotal <= 0) return this.shelfRefreshCapsuleText;
    if (this.batchSwitchActive) {
      const switched = this.batchSwitchItemsOf(BatchSwitchItem.SWITCHED).length;
      return `正在换源 ${this.shelfRefreshChecked}/${this.shelfRefreshTotal}${switched > 0 ? ` · 已换 ${switched}` : ''}`;
    }
    return `检查更新 ${this.shelfRefreshChecked}/${this.shelfRefreshTotal}`;
  }

  @Builder
  shelfRefreshCapsule() {
    Row() {
      Stack() {
        ImmersiveMaterialSurface({
          surfaceWidth: Math.max(SHELF_REFRESH_CAPSULE_HEIGHT, this.shelfRefreshCapsuleWidth),
          surfaceHeight: SHELF_REFRESH_CAPSULE_HEIGHT,
          darkMode: this.appDarkMode,
          fallbackColor: this.cardColor(),
          glowColor: this.accentGlowColor()
        }) {
          Row().width('100%').height('100%')
        }
        Row({ space: AppSpacing.SM }) {
          if (this.shelfRefreshCapsuleDone) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor([this.accentColor()])
          } else if (this.shelfRefreshTotal > 0) {
            Progress({ value: this.shelfRefreshChecked, total: this.shelfRefreshTotal, type: ProgressType.Ring })
              .width(16)
              .height(16)
              .color(this.accentColor())
              .style({ strokeWidth: 2.4 })
          } else {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(this.accentColor())
          }
          Text(this.shelfRefreshCapsuleLabel())
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
          if (this.shelfRefreshCapsuleDone && this.shelfRefreshCapsuleSubText) {
            Text(this.shelfRefreshCapsuleSubText)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.secondaryTextColor())
              .maxLines(1)
          }
          if (this.shelfRefreshTotal > 0) {
            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(12)
              .fontColor([this.secondaryTextColor()])
              .rotate({ angle: this.shelfRefreshSheetVisible ? 180 : 0 })
              .animation({ duration: 200, curve: Curve.FastOutSlowIn })
          }
        }
        .height(SHELF_REFRESH_CAPSULE_HEIGHT)
        .padding({ left: 10, right: this.shelfRefreshTotal > 0 ? 10 : 14 })
        .alignItems(VerticalAlign.Center)
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          const width = this.areaDimension(newValue.width);
          if (width > 0 && Math.abs(width - this.shelfRefreshCapsuleWidth) >= 0.5) {
            this.shelfRefreshCapsuleWidth = width;
          }
        })
      }
      .scale({ x: this.shelfRefreshCapsuleScale, y: this.shelfRefreshCapsuleScale })
      // 只有胶囊本身可点（展开清单）；标题行收着、胶囊淡没时不挡住下面的书。
      .hitTestBehavior(this.shelfRefreshTotal > 0 &&
        this.shelfRefreshCapsuleCollapse() < CollapsingHeader.DISTANCE / 2 ? HitTestMode.Default : HitTestMode.None)
      .onClick(() => this.toggleShelfRefreshSheet())
      .bindPopup(this.shelfRefreshSheetVisible, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel,
        (): void => {
          this.shelfRefreshSheet()
        }, Placement.Bottom, this.appDarkMode, this.accentColor(), () => {
          if (this.shelfRefreshSheetVisible) this.closeShelfRefreshSheet();
        }))
      .accessibilityText(this.shelfRefreshCapsuleLabel() +
        (this.shelfRefreshCapsuleDone ? this.shelfRefreshCapsuleSubText : ''))
      .accessibilityDescription(this.shelfRefreshTotal <= 0 ? '' :
        (this.batchSwitchActive ? '点按查看正在找、已换和未找到的书' : '点按查看正在检查、有更新和失败的书'))
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    // 跟标题行一起收起：同步上移收起量，并用标题文字同一条淡出曲线，不会滑进状态栏。
    .position({ x: 0, y: this.bookshelfTopOverlayHeight(this.shelfPageKey()) + AppSpacing.SM })
    .translate({ y: -this.shelfRefreshCapsuleCollapse() })
    .opacity(CollapsingHeader.contentOpacity(this.shelfRefreshCapsuleCollapse()))
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -10 }))
      .combine(TransitionEffect.scale({ x: 0.88, y: 0.88, centerX: '50%', centerY: '0%' })))
    .zIndex(3)
    // 整行自身不接触摸，只有胶囊接（见上）。
    .hitTestBehavior(HitTestMode.None)
  }

  toggleShelfRefreshSheet(): void {
    if (this.shelfRefreshSheetVisible) {
      this.closeShelfRefreshSheet();
      return;
    }
    if (this.shelfRefreshTotal <= 0) return;
    // 清单开着时结果胶囊不自动收起，关掉清单后再收。
    this.clearShelfRefreshCapsuleTimer();
    this.shelfRefreshSheetVisible = true;
  }

  closeShelfRefreshSheet(): void {
    this.shelfRefreshSheetVisible = false;
    if (this.shelfRefreshCapsuleDone && !this.shelfRefreshRunning && this.shelfRefreshCapsuleVisible &&
      !this.shelfRefreshSummaryPending && this.shelfRefreshCapsuleTimer < 0) {
      this.shelfRefreshCapsuleTimer = setTimeout(() => {
        this.shelfRefreshCapsuleTimer = -1;
        this.hideShelfRefreshCapsule();
      }, 1200);
    }
  }

  /** 正在查的书按开始时间排，最久的在上面。 */
  shelfRefreshActiveSorted(): ShelfRefreshActiveBook[] {
    return [...this.shelfRefreshActive].sort((a: ShelfRefreshActiveBook, b: ShelfRefreshActiveBook): number =>
      a.startedAt - b.startedAt);
  }

  shelfRefreshQueuedCount(): number {
    return Math.max(0, this.shelfRefreshTotal - this.shelfRefreshChecked - this.shelfRefreshActive.length);
  }

  shelfRefreshStuckColor(): string {
    return this.appDarkMode ? '#F0A63A' : '#C77700';
  }

  /** 封面正中的检查圆钮：转圈，查得久了变橙并显示秒数。bookUrl 只作查找键，状态在这里现读。 */
  @Builder
  shelfRefreshCoverChip(bookUrl: string) {
    Row({ space: 4 }) {
      LoadingProgress()
        .width(16)
        .height(16)
        .color('#FFFFFF')
      if (this.shelfRefreshElapsed(this.shelfRefreshActiveStart(bookUrl)) >= SHELF_REFRESH_STUCK_MS) {
        Text(this.shelfRefreshElapsedText(this.shelfRefreshActiveStart(bookUrl)))
          .fontSize(AppFontSize.MICRO)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .fontFeature('"tnum" on')
          .maxLines(1)
      }
    }
    .height(28)
    .constraintSize({ minWidth: 28 })
    .padding({ left: 6, right: 6 })
    .borderRadius(14)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.shelfRefreshElapsed(this.shelfRefreshActiveStart(bookUrl)) >= SHELF_REFRESH_STUCK_MS ?
      SHELF_REFRESH_STUCK_COLOR : '#73000000')
    .hitTestBehavior(HitTestMode.None)
    .transition(TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.6, y: 0.6 }))
      .animation({ duration: 200, curve: Curve.FastOutSlowIn }))
    .accessibilityText(`正在检查更新，已用${this.shelfRefreshElapsedText(this.shelfRefreshActiveStart(bookUrl))}`)
  }

  @Builder
  shelfRefreshCoverError() {
    Text('!')
      .width(22)
      .height(22)
      .borderRadius(11)
      .textAlign(TextAlign.Center)
      .fontSize(14)
      .fontWeight(FontWeight.Bold)
      .fontColor('#FFFFFF')
      .backgroundColor(SHELF_REFRESH_ERROR_COLOR)
      .hitTestBehavior(HitTestMode.None)
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.4, y: 0.4 }))
        .animation({ duration: 240, curve: curves.springMotion(0.36, 0.7) }))
      .accessibilityText('上次检查更新失败，长按可换源')
  }

  @Builder
  shelfRefreshThumb(book: Book) {
    Stack() {
      if (this.getShelfCoverList(book).length === 0) {
        Text(book.name ? book.name.substring(0, 1) : '书')
          .fontSize(12)
          .fontColor('#FFFFFF')
      } else {
        Image(this.imageCover(this.getShelfCover(book, false)))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .colorFilter(this.shelfCoverDimFilter())
      }
    }
    .width(24)
    .height(32)
    .borderRadius(3)
    .clip(true)
    .backgroundColor(this.getShelfCoverList(book).length === 0 ? this.getBookColor(book.name) : this.inputColor())
  }

  shelfRefreshSheetHeaderLeft(section: number): string {
    if (section === SHELF_SWITCH_SECTION_ACTIVE) {
      const queued = this.batchSwitchItemsOf(BatchSwitchItem.QUEUED).length;
      if (!this.batchSwitchRunning) return `未处理 ${queued}`;
      return `正在找 ${this.batchSwitchItemsOf(BatchSwitchItem.WORKING).length}${queued > 0 ? ` · 排队 ${queued}` : ''}`;
    }
    if (section === SHELF_SWITCH_SECTION_DONE) return `已换 ${this.batchSwitchItemsOf(BatchSwitchItem.SWITCHED).length}`;
    if (section === SHELF_SWITCH_SECTION_MISSING) return `未找到 ${this.batchSwitchItemsOf(BatchSwitchItem.MISSING).length}`;
    if (section === SHELF_REFRESH_SECTION_FAILED) return `失败 ${this.shelfRefreshFailures.length}`;
    if (section === SHELF_REFRESH_SECTION_UPDATED) return `有更新 ${this.shelfRefreshUpdates.length}`;
    return `正在检查 ${this.shelfRefreshActive.length}`;
  }

  shelfRefreshSheetHeaderRight(section: number): string {
    if (section === SHELF_SWITCH_SECTION_ACTIVE) return '';
    if (section === SHELF_SWITCH_SECTION_DONE) return '点一行重新选源';
    if (section === SHELF_SWITCH_SECTION_MISSING) return '点一行手动换源';
    if (section === SHELF_REFRESH_SECTION_FAILED) return '点一行去换源';
    if (section === SHELF_REFRESH_SECTION_UPDATED) return '点一行去读';
    return this.shelfRefreshRunning ? `排队 ${this.shelfRefreshQueuedCount()}` : '';
  }

  /** 段标题右侧换成按钮时的文字：失败段是“全部自动换源”，换源进行中是“停止”；空串表示这一段没有按钮。 */
  shelfRefreshSheetHeaderAction(section: number): string {
    if (section === SHELF_REFRESH_SECTION_FAILED) return this.shelfRefreshRunning ? '' : '全部自动换源';
    if (section === SHELF_SWITCH_SECTION_ACTIVE) return this.batchSwitchRunning ? '停止' : '';
    return '';
  }

  onShelfRefreshSheetHeaderAction(section: number): void {
    if (section === SHELF_SWITCH_SECTION_ACTIVE) {
      this.stopBatchSourceSwitch();
      return;
    }
    this.startBatchSourceSwitch(this.shelfRepairTargets());
  }

  /** 上面还有别的段时画一条分隔线：进行中“有更新”排在“正在检查”下面，“失败”排在前两段下面。 */
  shelfRefreshSheetHeaderDivided(section: number): boolean {
    if (section === SHELF_SWITCH_SECTION_DONE) {
      return this.batchSwitchRunning || this.batchSwitchItemsOf(BatchSwitchItem.QUEUED).length > 0;
    }
    if (section === SHELF_SWITCH_SECTION_MISSING) {
      return this.batchSwitchRunning || this.batchSwitchItemsOf(BatchSwitchItem.QUEUED).length > 0 ||
        this.batchSwitchItemsOf(BatchSwitchItem.SWITCHED).length > 0;
    }
    if (section === SHELF_REFRESH_SECTION_UPDATED) return this.shelfRefreshRunning;
    if (section === SHELF_REFRESH_SECTION_FAILED) return this.shelfRefreshRunning || this.shelfRefreshUpdates.length > 0;
    return false;
  }

  /** 按值传给 @Builder 的字符串只取首次建出时的值，数字会停住；这里只收固定的段号，计数和分隔线在内部读状态。 */
  @Builder
  shelfRefreshSheetHeader(section: number) {
    Row() {
      Text(this.shelfRefreshSheetHeaderLeft(section))
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.secondaryTextColor())
      Blank()
      if (this.shelfRefreshSheetHeaderAction(section)) {
        Text(this.shelfRefreshSheetHeaderAction(section))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(section === SHELF_REFRESH_SECTION_FAILED ? ThemeRuntime.onFillColor(this.accentColor()) : this.accentColor())
          .padding({ left: 10, right: 10, top: 3, bottom: 3 })
          .borderRadius(12)
          .backgroundColor(section === SHELF_REFRESH_SECTION_FAILED ? this.accentColor() : Color.Transparent)
          .border({ width: section === SHELF_REFRESH_SECTION_FAILED ? 0 : 1, color: this.glassBorderColor() })
          .onClick(() => this.onShelfRefreshSheetHeaderAction(section))
      } else {
        Text(this.shelfRefreshSheetHeaderRight(section))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.secondaryTextColor())
      }
    }
    .width('100%')
    .padding({ top: this.shelfRefreshSheetHeaderDivided(section) ? 8 : 4, bottom: 4 })
    .margin({ top: this.shelfRefreshSheetHeaderDivided(section) ? 4 : 0 })
    .border({
      width: { top: this.shelfRefreshSheetHeaderDivided(section) ? 0.5 : 0 },
      color: this.glassBorderColor()
    })
  }

  /** 清单里点有更新的书：用重载后的书架对象打开，从上次读到的位置接着读。 */
  openShelfRefreshUpdatedBook(item: ShelfRefreshUpdate): void {
    const book = this.allBooks.find((entry: Book): boolean => entry.bookUrl === item.book.bookUrl) || item.book;
    this.closeShelfRefreshSheet();
    setTimeout(() => this.openShelfBook(book, this.contextViewportWidth / 2, this.contextViewportHeight / 2), 0);
  }

  @Builder
  batchSwitchRow(item: BatchSwitchItem) {
    Row({ space: AppSpacing.SM }) {
      this.shelfRefreshThumb(item.switched || item.book)
      Column() {
        Text(item.book.name)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(item.detail)
          .fontSize(AppFontSize.MICRO)
          .fontColor(item.state === BatchSwitchItem.MISSING ? SHELF_REFRESH_ERROR_COLOR : this.secondaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (item.state === BatchSwitchItem.WORKING) {
        Text(this.shelfRefreshElapsedText(item.startedAt))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.secondaryTextColor())
          .fontFeature('"tnum" on')
      } else if (item.state === BatchSwitchItem.MISSING) {
        SymbolGlyph($r('sys.symbol.arrow_left_arrow_right'))
          .fontSize(14)
          .fontColor([this.secondaryTextColor()])
      }
    }
    .width('100%')
    .height(44)
    .onClick(() => {
      if (item.state === BatchSwitchItem.SWITCHED || item.state === BatchSwitchItem.MISSING) {
        this.openBatchSwitchItem(item);
      }
    })
    .accessibilityText(`${item.book.name}，${item.detail}`)
  }

  /** 批量自动换源的清单：正在找（可停止）、已换（点一行重新选源）、未找到（点一行手动换源）。 */
  @Builder
  batchSwitchSheetBody() {
    if (this.batchSwitchRunning || this.batchSwitchItemsOf(BatchSwitchItem.QUEUED).length > 0) {
      this.shelfRefreshSheetHeader(SHELF_SWITCH_SECTION_ACTIVE)
    }
    ForEach(this.batchSwitchItemsOf(BatchSwitchItem.WORKING), (item: BatchSwitchItem) => {
      this.batchSwitchRow(item)
    }, (item: BatchSwitchItem) => `working_${item.book.bookUrl}_${item.detail}`)
    if (this.batchSwitchItemsOf(BatchSwitchItem.SWITCHED).length > 0) {
      this.shelfRefreshSheetHeader(SHELF_SWITCH_SECTION_DONE)
      ForEach(this.batchSwitchItemsOf(BatchSwitchItem.SWITCHED), (item: BatchSwitchItem) => {
        this.batchSwitchRow(item)
      }, (item: BatchSwitchItem) => `switched_${item.book.bookUrl}`)
    }
    if (this.batchSwitchItemsOf(BatchSwitchItem.MISSING).length > 0) {
      this.shelfRefreshSheetHeader(SHELF_SWITCH_SECTION_MISSING)
      ForEach(this.batchSwitchItemsOf(BatchSwitchItem.MISSING), (item: BatchSwitchItem) => {
        this.batchSwitchRow(item)
      }, (item: BatchSwitchItem) => `missing_${item.book.bookUrl}`)
    }
  }

  /**
   * 点胶囊展开的清单。进行中：正在查的书（查久了可跳过）、已查到新章节的书、失败的书；
   * 结束后“正在检查”整段收掉，有更新的书排最前（点一行去读），失败的书在后（点一行去换源）。
   */
  @Builder
  shelfRefreshSheet() {
    Scroll() {
      Column() {
        if (this.batchSwitchActive) {
          this.batchSwitchSheetBody()
        } else {
        if (this.shelfRefreshRunning) {
          this.shelfRefreshSheetHeader(SHELF_REFRESH_SECTION_ACTIVE)
          if (this.shelfRefreshActive.length === 0) {
            Text('正在准备…')
              .width('100%')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.secondaryTextColor())
              .padding({ top: 4, bottom: 6 })
          }
        } else if (this.shelfRefreshUpdates.length === 0 && this.shelfRefreshFailures.length === 0) {
          Text('全部查完，没有新章节')
            .width('100%')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.secondaryTextColor())
            .padding({ top: 6, bottom: 6 })
        }
        ForEach(this.shelfRefreshActiveSorted(), (item: ShelfRefreshActiveBook) => {
          Row({ space: AppSpacing.SM }) {
            this.shelfRefreshThumb(item.book)
            Column() {
              Text(item.book.name)
                .fontSize(AppFontSize.BODY)
                .fontColor(this.primaryTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text((item.book.originName || item.book.origin || '').trim())
                .fontSize(AppFontSize.MICRO)
                .fontColor(this.secondaryTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text(this.shelfRefreshElapsedText(item.startedAt))
              .fontSize(AppFontSize.CAPTION)
              .fontWeight(this.shelfRefreshElapsed(item.startedAt) >= SHELF_REFRESH_STUCK_MS ? FontWeight.Medium :
                FontWeight.Regular)
              .fontColor(this.shelfRefreshElapsed(item.startedAt) >= SHELF_REFRESH_STUCK_MS ?
                this.shelfRefreshStuckColor() : this.secondaryTextColor())
              .fontFeature('"tnum" on')
            if (this.shelfRefreshElapsed(item.startedAt) >= SHELF_REFRESH_STUCK_MS) {
              Text('跳过')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.accentColor())
                .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                .borderRadius(12)
                .border({ width: 1, color: this.glassBorderColor() })
                .onClick(() => this.skipShelfRefreshBook(item.book.bookUrl))
                .accessibilityText(`跳过${item.book.name}`)
            }
          }
          .width('100%')
          .height(44)
        }, (item: ShelfRefreshActiveBook) => `active_${item.book.bookUrl}`)
        if (this.shelfRefreshUpdates.length > 0) {
          this.shelfRefreshSheetHeader(SHELF_REFRESH_SECTION_UPDATED)
          ForEach(this.shelfRefreshUpdates, (item: ShelfRefreshUpdate) => {
            Row({ space: AppSpacing.SM }) {
              this.shelfRefreshThumb(item.book)
              Column() {
                Text(item.book.name)
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.primaryTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.latestTitle || (item.book.originName || item.book.origin || '').trim())
                  .fontSize(AppFontSize.MICRO)
                  .fontColor(this.secondaryTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              if (item.newChapters > 0) {
                Text(`+${item.newChapters} 章`)
                  .fontSize(AppFontSize.MICRO)
                  .fontColor(this.accentColor())
                  .fontFeature('"tnum" on')
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(10)
                  .backgroundColor(HexColor.withOpacity(this.accentColor(), 0.12))
              }
            }
            .width('100%')
            .height(44)
            .onClick(() => this.openShelfRefreshUpdatedBook(item))
            .accessibilityText(item.newChapters > 0 ? `${item.book.name}，新增${item.newChapters}章，${item.latestTitle}` :
              `${item.book.name}，有更新，${item.latestTitle}`)
          }, (item: ShelfRefreshUpdate) => `updated_${item.book.bookUrl}_${item.newChapters}`)
        }
        if (this.shelfRefreshFailures.length > 0) {
          this.shelfRefreshSheetHeader(SHELF_REFRESH_SECTION_FAILED)
          ForEach(this.shelfRefreshFailures, (item: ShelfRefreshFailure) => {
            Row({ space: AppSpacing.SM }) {
              this.shelfRefreshThumb(item.book)
              Column() {
                Text(item.book.name)
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.primaryTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(`${(item.book.originName || item.book.origin || '').trim()} · ${item.reason}`)
                  .fontSize(AppFontSize.MICRO)
                  .fontColor(SHELF_REFRESH_ERROR_COLOR)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              SymbolGlyph($r('sys.symbol.arrow_left_arrow_right'))
                .fontSize(14)
                .fontColor([this.secondaryTextColor()])
            }
            .width('100%')
            .height(44)
            .onClick(() => {
              const book = item.book;
              this.closeShelfRefreshSheet();
              setTimeout(() => this.openShelfChangeSource(book), 0);
            })
          }, (item: ShelfRefreshFailure) => `failed_${item.book.bookUrl}`)
        }
        }
      }
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.SM, bottom: AppSpacing.SM })
    }
    .width(Math.min(340, this.contextViewportWidth - 32))
    .constraintSize({ maxHeight: 420 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
  }

  /** 从筛选菜单的“搜索书架”展开，边输入边筛当前书架；“取消”清空关键词并收起。 */
  @Builder
  shelfSearchBar() {
    Row({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.SM }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
        TextInput({ text: this.shelfSearchKeyword, placeholder: '书名、作者、书源或标签' })
          .key(SHELF_SEARCH_INPUT_KEY)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.primaryTextColor())
          .placeholderColor(this.subTextColor())
          .caretColor(this.accentColor())
          .layoutWeight(1)
          .height(BookshelfPage.SEARCH_BAR_HEIGHT)
          .padding({ left: 0, right: 0 })
          .backgroundColor(Color.Transparent)
          .enterKeyType(EnterKeyType.Search)
          .onChange((value: string): void => {
            this.shelfSearchKeyword = value;
          })
          .onSubmit((): void => {
            this.getUIContext().getFocusController().clearFocus();
          })
        if (this.shelfSearchKeyword) {
          Text('×')
            .fontSize(AppFontSize.TITLE)
            .fontColor(this.subTextColor())
            .width(32)
            .height(BookshelfPage.SEARCH_BAR_HEIGHT)
            .textAlign(TextAlign.Center)
            .accessibilityText('清空关键词')
            .onClick((): void => {
              this.shelfSearchKeyword = '';
              focusControl.requestFocus(SHELF_SEARCH_INPUT_KEY);
            })
        }
      }
      .layoutWeight(1)
      .height(BookshelfPage.SEARCH_BAR_HEIGHT)
      .padding({ left: AppSpacing.LG, right: AppSpacing.SM })
      .borderRadius(BookshelfPage.SEARCH_BAR_HEIGHT / 2)
      .backgroundColor(this.cardColor())

      Text('取消')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
        .height(BookshelfPage.SEARCH_BAR_HEIGHT)
        .accessibilityText('取消搜索书架')
        .onClick(() => this.closeShelfSearch())
    }
    .width('100%')
    .height(BookshelfPage.SEARCH_BAR_HEIGHT)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    .margin({ bottom: AppSpacing.MD })
    .alignItems(VerticalAlign.Center)
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -12 }))
      .combine(TransitionEffect.scale({ x: 0.96, y: 0.96, centerX: '50%', centerY: '0%' })))
  }

  stopShelfCategoryAnimation(): void {
    this.shelfCategoryAnimationSerial++;
    if (this.shelfCategoryAnimationWatchdog >= 0) {
      clearTimeout(this.shelfCategoryAnimationWatchdog);
      this.shelfCategoryAnimationWatchdog = -1;
    }
    this.shelfCategoryAnimating = false;
  }

  toggleShelfCategory(): void {
    this.stopShelfCategoryAnimation();
    const serial = this.shelfCategoryAnimationSerial;
    const expanded = !this.shelfCategoryExpanded;
    this.shelfCategoryExpandedRestored = true;
    BookshelfStateStore.saveCategoryExpanded(getContext(this), expanded).catch((e: Error) => {
      console.warn('保存书架分类栏展开状态失败:', e);
    });
    // 冷启动为收起状态时，首次展开前也有确定的材质宽度。
    this.shelfScopeTabsWidth = Math.max(1, this.contextViewportWidth - AppSpacing.XL * 2);
    this.shelfCategoryAnimating = true;
    this.dropShelfCaseBook();
    const finish = (): void => {
      if (serial === this.shelfCategoryAnimationSerial) this.stopShelfCategoryAnimation();
    };
    this.shelfCategoryAnimationWatchdog = setTimeout(finish, 700);
    try {
      this.getUIContext().animateTo({ duration: 420, curve: Curve.Friction, onFinish: finish }, () => {
        // 原生共享元素同时接管两个材质节点的位置/尺寸和书架顶部留白。
        this.shelfCategoryExpanded = expanded;
      });
    } catch (error) {
      this.shelfCategoryExpanded = expanded;
      finish();
    }
  }

  @Builder
  shelfCategoryButtonMaterial() {
    ImmersiveMaterialSurface({
      surfaceWidth: BookshelfPage.HEADER_CONTROL_SIZE,
      surfaceHeight: BookshelfPage.HEADER_CONTROL_SIZE,
      darkMode: this.appDarkMode,
      fallbackColor: this.cardColor(),
      glowColor: this.accentGlowColor()
    }) {
      Row().width('100%').height('100%')
    }
  }

  @Builder
  shelfCategoryButton() {
    Stack() {
      Row() {
        this.shelfCategoryButtonMaterial()
      }
      .opacity(this.shelfCategoryExpanded ? 1 : 0)
      .animation({ duration: 140, curve: Curve.EaseOut })
      SymbolGlyph($r('sys.symbol.square_stack_3d'))
        .fontSize(20)
        .fontColor([this.primaryTextColor()])
        .hitTestBehavior(HitTestMode.None)
    }
    .width(BookshelfPage.HEADER_CONTROL_SIZE)
    .height(BookshelfPage.HEADER_CONTROL_SIZE)
    .margin({ right: 10 })
    .accessibilityText(this.shelfCategoryExpanded ? '收起分类' : '展开分类')
    .onClick(() => this.toggleShelfCategory())
  }

  /** 书架底层的分类栏（分组页那一层没有分类栏）。 */
  showsShelfScopeTabs(): boolean {
    return this.bookshelfTypeCategoryEnabled && !this.isBookMultiSelect && !this.shelfCaseTabsOn();
  }

  /** 书柜的常驻分类栏开着：标题行的分类按钮和展开式分类栏都由它代替。 */
  shelfCaseTabsOn(): boolean {
    return this.isBookcaseLayout() && this.bookshelfBookcaseTabs;
  }

  /** 常驻分类栏按书籍类型分；关掉“书籍分类”后没有类型可分，一律按阅读状态。 */
  shelfCaseTabsByType(): boolean {
    return this.bookshelfTypeCategoryEnabled && this.bookshelfBookcaseTabsBy === 'type';
  }

  /** 眼下按哪个阅读状态分；没有常驻分类栏或按类型分时是 'all'。 */
  shelfCaseStatus(): string {
    return this.shelfCaseTabsOn() && !this.shelfCaseTabsByType() ? this.shelfCaseStatusTab : 'all';
  }

  /**
   * 一本书算哪个阅读状态：标记过“读完”的算已读完；没翻开过的算未读；读到最后而且书已完结的算已读完；
   * 其余都是在读（连载追到最新章也是在读，和筛选里的“读到最新”不同）。
   */
  shelfCaseStatusOf(book: Book): string {
    if (this.shelfBookMarkStatus(book) === BookMarkStatus.READ) return 'done';
    const progress = this.shelfReadProgressKey(book);
    if (progress === 'unread') return 'unread';
    return progress === 'readDone' && this.isShelfBookFinished(book) ? 'done' : 'reading';
  }

  matchesShelfCaseStatus(book: Book): boolean {
    const status = this.shelfCaseStatus();
    return status === 'all' || this.shelfCaseStatusOf(book) === status;
  }

  /** 这一页只列了一部分书（筛选、或选了某个阅读状态）：不能手动摆，也不套手动摆好的各层。 */
  shelfNarrowed(pageKey: string): boolean {
    return this.shelfFilterKeyList().length > 0 ||
      (this.pageTypeKey(pageKey) !== 'private' && this.shelfCaseStatus() !== 'all');
  }

  /** 分类栏各项的本数，和这一页所在的书架里有没有书；跟着分类页一起算，构建时直接取。 */
  countShelfCaseTabs(page: ShelfCategoryPage, groupId: number, type: string): void {
    page.tabCounts = new Map<string, number>();
    page.hasShelfBooks = false;
    if (!this.shelfCaseTabsOn() || type === 'private') return;
    const add = (id: string): void => {
      page.tabCounts.set(id, (page.tabCounts.get(id) || 0) + 1);
    };
    const byType = this.shelfCaseTabsByType();
    for (const book of this.allBooks) {
      if (book.isPrivate || !this.matchesShelfGroup(book, groupId)) continue;
      page.hasShelfBooks = true;
      if (!byType || !this.matchesShelfFilters(book) || !this.matchesShelfSearch(book)) continue;
      add('all');
      add(this.shelfBookType(book));
    }
    if (byType) return;
    for (const book of page.baseBooks) {
      add('all');
      add(this.shelfCaseStatusOf(book));
    }
  }

  /** 常驻分类栏在书架的分类页上显示；分组页、隐私书架、多选时没有。 */
  shouldShowShelfCaseTabs(pageKey: string): boolean {
    return this.shelfCaseTabsOn() && !this.isBookMultiSelect && !this.isTileGroupPageKey(pageKey) &&
      this.pageTypeKey(pageKey) !== 'private';
  }

  /** 选中的分类里没有书，但书架上有：大书和分类栏照常显示，下面写一句提示，不换成整页的空书架。 */
  shelfCaseHeadStays(pageKey: string): boolean {
    return this.shouldShowShelfCaseTabs(pageKey) && this.shelfCategoryPage(pageKey).hasShelfBooks;
  }

  shelfCaseTabIds(): string[] {
    return this.shelfCaseTabsByType() ? this.shelfTypeTabIds : BookshelfPage.CASE_STATUS_IDS;
  }

  shelfCaseTabLabel(id: string): string {
    if (id === 'reading') return '在读';
    if (id === 'unread') return '未读';
    if (id === 'done') return '已读完';
    return this.shelfTypeTabLabel(id);
  }

  isShelfCaseTabSelected(id: string): boolean {
    return (this.shelfCaseTabsByType() ? this.activeShelfTypeTab() : this.shelfCaseStatus()) === id;
  }

  /** 停在标题下面的那一份画的总是当前页。 */
  private shelfCaseTabsPage(pageKey: string, docked: boolean): string {
    return docked ? this.shelfPageKey() : pageKey;
  }

  shelfCaseTabsMenuShown(pageKey: string, docked: boolean): boolean {
    return this.showShelfCaseTabsMenu && docked === this.shelfCaseTabsDockShown() &&
      (docked || pageKey === this.shelfPageKey());
  }

  /**
   * 书柜的常驻分类栏。列表里一份、停在标题下面时另画一份（docked），两份一样宽，换过去看不出来。
   * 类型多、本数多时放不下，可以左右滑。
   */
  @Builder
  shelfCaseTabsBar(pageKey: string, docked: boolean) {
    Row() {
      Scroll() {
        Row() {
          ForEach(this.shelfCaseTabIds(), (id: string) => {
            Row() {
              Row({ space: 3 }) {
                Text(this.shelfCaseTabLabel(id))
                  .fontSize(15)
                  .fontWeight(this.isShelfCaseTabSelected(id) ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.isShelfCaseTabSelected(id) ? this.accentColor() : this.secondaryTextColor())
                  .textShadow(this.shelfTextHalo())
                  .maxLines(1)
                Text(`${this.shelfCategoryPage(this.shelfCaseTabsPage(pageKey, docked)).tabCounts.get(id) || 0}`)
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.isShelfCaseTabSelected(id) ? this.accentColor() : this.secondaryTextColor())
                  .textShadow(this.shelfTextHalo())
                  .maxLines(1)
              }
              .height('100%')
              .alignItems(VerticalAlign.Center)
              // 指示条画成下边框，跟文字一样宽（放一根 100% 宽的条会把这一项撑满整行）；上面垫同样高，文字仍居中。
              .padding({ top: 3 })
              .border({ width: { bottom: 3 }, color: this.isShelfCaseTabSelected(id) ? this.accentColor() : Color.Transparent })
            }
            .height('100%')
            .padding({ left: BookshelfPage.CASE_TAB_PADDING, right: BookshelfPage.CASE_TAB_PADDING })
            .accessibilityText(`${this.shelfCaseTabLabel(id)}，` +
              `${this.shelfCategoryPage(this.shelfCaseTabsPage(pageKey, docked)).tabCounts.get(id) || 0} 本`)
            .accessibilitySelected(this.isShelfCaseTabSelected(id))
            .onClick(() => this.selectShelfCaseTab(id))
          }, (id: string) => id)
        }
        .height('100%')
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .layoutWeight(1)
      .height('100%')

      Stack() {
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(15)
          .fontColor([this.secondaryTextColor()])
      }
      .width(40)
      .height('100%')
      .accessibilityText('换一种分类')
      .onClick(() => {
        this.showShelfCaseTabsMenu = !this.showShelfCaseTabsMenu;
      })
      .bindPopup(this.shelfCaseTabsMenuShown(pageKey, docked), this.shelfMenuPopupOptions((): void => {
        this.shelfCaseTabsMenu()
      }, Placement.BottomRight, () => {
        this.showShelfCaseTabsMenu = false;
      }))
    }
    .width('100%')
    .height(BookshelfPage.CASE_TABS_HEIGHT)
    // 第一项的文字和标题、搁板上的书对齐。
    .padding({ left: Math.max(0, ShelfBookcaseLayout.PAD - BookshelfPage.CASE_TAB_PADDING) })
    .border({ width: { bottom: 0.5 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
  }

  @Builder
  shelfCaseTabsMenu() {
    Column({ space: AppSpacing.XXS }) {
      this.shelfCaseTabsMenuItem('按阅读状态', 'status')
      if (this.bookshelfTypeCategoryEnabled) {
        this.shelfCaseTabsMenuItem('按类型', 'type')
      }
      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ top: AppSpacing.XXS, bottom: AppSpacing.XXS, left: 12, right: 12 })
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.funnel'))
          .fontSize(17)
          .fontColor([this.secondaryTextColor()])
        Text('更多筛选…')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
      }
      .width('100%')
      .height(BookshelfPage.MENU_ITEM_HEIGHT)
      .padding({ left: 12, right: 12 })
      .borderRadius(this.shelfMenuItemRadius())
      .onClick(() => this.openShelfFilterFromTabs())
    }
    .width(188)
    .padding(BookshelfPage.MENU_PADDING)
  }

  @Builder
  shelfCaseTabsMenuItem(label: string, by: string) {
    Row() {
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(this.shelfCaseTabsByType() === (by === 'type') ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.shelfCaseTabsByType() === (by === 'type') ? this.accentColor() : this.primaryTextColor())
        .layoutWeight(1)
      if (this.shelfCaseTabsByType() === (by === 'type')) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([this.accentColor()])
      }
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .onClick(() => this.setShelfCaseTabsBy(by))
  }

  setShelfCaseTabsBy(by: string): void {
    this.showShelfCaseTabsMenu = false;
    const next = BookshelfDisplaySettingsStore.normalizeBookcaseTabsBy(by);
    if ((next === 'type') === this.shelfCaseTabsByType()) return;
    this.dropShelfCaseBook();
    this.shelfCaseStatusTab = 'all';
    // 分类页由 onShelfTypeCategorySettingChanged 跟着换。
    this.bookshelfBookcaseTabsBy = next;
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.bookcaseTabsBy = next;
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    BookshelfDisplaySettingsStore.save(getContext(this), settings).catch((e: Error) => {
      console.warn('保存书柜分类方式失败:', e);
    });
    this.settleShelfCaseTabs();
  }

  /** 从分类栏菜单打开筛选弹窗：它挂在标题行的筛选按钮上，标题行收着时先放出来。 */
  openShelfFilterFromTabs(): void {
    this.showShelfCaseTabsMenu = false;
    if (this.shelfSoloMenuMode()) {
      this.openShelfMenuFromSolo('filter');
      return;
    }
    const collapsed = this.shelfHeaderCollapse > 0;
    if (collapsed) {
      animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
        this.shelfHeaderCollapse = 0;
      });
    }
    setTimeout((): void => {
      if (!this.shelfComponentActive) return;
      this.shelfFilterMenuPage = '';
      this.showShelfFilterMenu = true;
      if (this.shelfImmersivePullMode()) this.startShelfAutoHide();
    }, BookshelfPage.SOLO_MENU_SWAP_DELAY + (collapsed ? 100 : 0));
  }

  selectShelfCaseTab(id: string): void {
    if (this.shelfCaseTabsByType()) {
      if (id === this.activeShelfTypeTab()) return;
      // 停着换类型：换过去的那一页也从分类栏停住的地方开始，栏不跳。
      if (this.shelfCaseTabsDockShown()) this.startShelfCasePageDocked(id);
      this.switchShelfScopeBySelection(id);
      this.settleShelfCaseTabs();
      return;
    }
    if (id === this.shelfCaseStatusTab) return;
    this.putBackShelfCaseBook(false);
    this.shelfCaseStatusTab = id;
    this.applyShelfScope();
    this.reloadShelfDataSources(true);
    this.restoreShelfCasePrePull(true);
    this.refreshShelfCoverCache(this.books);
    // 停着换状态：回到这一类的第一本，分类栏还停在原处。
    if (this.shelfCaseTabsDockShown()) this.scrollShelfCaseToTabs(this.shelfPageKey());
    this.settleShelfCaseTabs();
  }

  /** 换过去的那一页还停在大书那里时，先滚到分类栏停住的位置；那一页没挂上来时记下位置，挂载时恢复。 */
  private startShelfCasePageDocked(pageKey: string): void {
    const current = this.shelfCategoryPage(this.shelfPageKey());
    let offset = 0;
    try {
      const rect = current.tileScroller.getItemRect(this.shelfCaseTabsIndex(this.shelfPageKey()));
      offset = rect.height > 0 ? current.tileOffset + rect.y - this.shelfCaseTabsTop() : current.tileOffset;
    } catch (_) {
      return;
    }
    const page = this.shelfCategoryPage(pageKey);
    if (page.tileOffset >= offset) return;
    page.tileOffset = offset;
    this.scrollShelfCaseToTabs(pageKey);
  }

  private scrollShelfCaseToTabs(pageKey: string): void {
    try {
      this.shelfTileScrollerForPage(pageKey).scrollToIndex(this.shelfCaseTabsIndex(pageKey), false, ScrollAlign.START,
        { extraOffset: LengthMetrics.vp(-this.shelfCaseTabsTop()) });
    } catch (_) {
      // 那一页没挂上来：挂载时按记下的位置恢复。
    }
  }

  /** 换分类后列表长短变了，排完版再看分类栏停不停。 */
  private settleShelfCaseTabs(): void {
    setTimeout((): void => {
      if (this.shelfComponentActive) this.updateShelfCaseTabsDock(this.shelfPageKey());
    }, 60);
  }

  /** 分类栏在书柜列表里排第几项：顶上的留白之后，问候语、大书各占一项。 */
  shelfCaseTabsIndex(pageKey: string): number {
    return 1 + (this.shouldShowShelfCaseGreeting(pageKey) ? 1 : 0) + (this.shouldShowShelfCaseHero(pageKey) ? 1 : 0);
  }

  /** 分类栏停住时的上沿：跟着标题行收起往上走；只留菜单按钮时和那个圆钮同一行。 */
  shelfCaseTabsTop(): number {
    if (this.shelfSoloMenuMode()) return this.statusBarHeight + (56 - BookshelfPage.CASE_TABS_HEIGHT) / 2;
    return this.statusBarHeight + 56 - this.shelfHeaderCollapseValue() +
      (this.shelfSearchActive ? BookshelfPage.SEARCH_BAR_HEIGHT + AppSpacing.MD : 0);
  }

  /**
   * 书柜列表末尾的留白。有常驻分类栏时至少补到能让它停在标题下面：书少的分类不够滚，
   * 停着换过去分类栏会往下掉，手指刚点的地方就跑开了。
   */
  shelfCaseBottomInset(pageKey: string): number {
    const inset = this.bookshelfListBottomInset();
    if (!this.shouldShowShelfCaseTabs(pageKey)) return inset;
    const docked = this.statusBarHeight + (this.shelfSoloMenuMode() ? (56 - BookshelfPage.CASE_TABS_HEIGHT) / 2 : 0);
    const gap = ShelfBookcaseLayout.ROW_GAP;
    const rows = this.shelfBooksForPage(pageKey).length === 0 ? BookshelfPage.CASE_EMPTY_HEIGHT + gap :
      this.shelfCaseRowDataSource(pageKey).totalCount() * ShelfBookcaseLayout.ROW_PITCH;
    return Math.max(inset, this.contextViewportHeight - docked - BookshelfPage.CASE_TABS_HEIGHT - rows - gap);
  }

  shelfCaseTabsDockShown(): boolean {
    return this.shelfCaseTabsDocked && this.shouldShowShelfCaseTabs(this.shelfPageKey());
  }

  updateShelfCaseTabsDock(pageKey: string): void {
    if (pageKey !== this.shelfPageKey()) return;
    let docked = false;
    if (this.shouldShowShelfCaseTabs(pageKey)) {
      const index = this.shelfCaseTabsIndex(pageKey);
      try {
        const rect = this.shelfTileScrollerForPage(pageKey).getItemRect(index);
        // 滚出列表的那一项量出来是空的：排在最上面的已经是它或它后面的，就是停着。
        docked = rect.height > 0 ? rect.y <= this.shelfCaseTabsTop() + 0.5 :
          this.shelfCategoryPage(pageKey).firstItem >= index;
      } catch (_) {
        docked = false;
      }
    }
    if (docked !== this.shelfCaseTabsDocked) this.shelfCaseTabsDocked = docked;
  }

  @Builder
  shelfScopeTabs() {
    Row() {
      if (this.shelfScopeTabsWidth > 0) {
          Stack({ alignContent: Alignment.BottomStart }) {
            Row() {
              ForEach(this.shelfTypeTabIds, (id: string) => {
                Text(this.shelfTypeTabLabel(id))
                  .fontSize(AppFontSize.BODY_LARGE)
                  .fontWeight(this.isShelfTypeTabSelected(id) ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.isShelfTypeTabSelected(id) ? this.accentColor() : this.secondaryTextColor())
                  .animation({ duration: 180, curve: Curve.Friction })
                  .textAlign(TextAlign.Center)
                  .layoutWeight(1)
                  .height('100%')
                  .accessibilityText(this.shelfTypeTabLabel(id))
                  .accessibilitySelected(this.isShelfTypeTabSelected(id))
                  .onClick(() => this.switchShelfScopeBySelection(id))
              }, (id: string) => id)
            }
            .width('100%')
            .height('100%')
            .padding({ left: BookshelfPage.SCOPE_TABS_PADDING, right: BookshelfPage.SCOPE_TABS_PADDING })

            // 选中指示条：在选中项文字下方滑动，停在隐私书架时隐藏。
            Row()
              .width(BookshelfPage.SCOPE_TAB_INDICATOR_WIDTH)
              .height(3)
              .borderRadius(1.5)
              .backgroundColor(this.accentColor())
              .opacity(this.shelfScopeTabHighlighted() ? 1 : 0)
              .translate({ x: this.shelfScopeTabIndicatorX(), y: -5 })
              .animation({ curve: curves.springMotion(0.3, 1) })
              .hitTestBehavior(HitTestMode.None)
          }
          .width('100%')
          .height('100%')
      }
    }
    .width(`calc(100% - ${AppSpacing.XL * 2}vp)`)
    .height(BookshelfPage.SCOPE_TABS_HEIGHT)
    .borderRadius(BookshelfPage.SCOPE_TABS_HEIGHT / 2)
    .transition(TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut }))
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
    .hitTestBehavior(this.shelfCategoryExpanded && !this.shelfCategoryAnimating ? HitTestMode.Default : HitTestMode.None)
    .accessibilityLevel(this.shelfCategoryExpanded && !this.shelfCategoryAnimating ? 'auto' : 'no-hide-descendants')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.shelfScopeTabsTouching = false;
      } else if (event.touches.length > 0) {
        this.shelfScopeTabsTouchX = event.touches[0].x;
        this.shelfScopeTabsTouchY = event.touches[0].y;
        this.shelfScopeTabsTouching = true;
      }
    })
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = Math.floor(Number(newValue.width));
      if (Number.isFinite(width) && width > 0 && width !== this.shelfScopeTabsWidth) {
        this.shelfScopeTabsWidth = width;
      }
    })
  }

  /** 分类栏与结果同步切换，指示条由原生弹簧动画衔接。 */
  shelfScopeTabIndex(): number {
    const index = this.shelfTypeTabIds.indexOf(this.shelfPageKey());
    return index >= 0 ? index : 0;
  }

  shelfScopeTabHighlighted(): boolean {
    return this.shelfTypeTabIds.indexOf(this.shelfPageKey()) >= 0;
  }

  isShelfTypeTabSelected(id: string): boolean {
    return this.shelfScopeTabHighlighted() && this.shelfTypeTabIds[this.shelfScopeTabIndex()] === id;
  }

  /** 指示条居中在选中项下方；各项等宽平分分类栏去掉两侧留白后的宽度。 */
  shelfScopeTabIndicatorX(): number {
    const count = Math.max(1, this.shelfTypeTabIds.length);
    const itemWidth = (this.shelfScopeTabsWidth - BookshelfPage.SCOPE_TABS_PADDING * 2) / count;
    return BookshelfPage.SCOPE_TABS_PADDING + itemWidth * this.shelfScopeTabIndex() +
      (itemWidth - BookshelfPage.SCOPE_TAB_INDICATOR_WIDTH) / 2;
  }

  /** 顶部沉浸控件的触摸光晕。 */
  accentGlowColor(): string {
    return `#40${this.accentColor().substring(1)}`;
  }

  @Builder
  shelfHeaderCircleButton(icon: Resource, active: boolean, label: string, onTap: () => void) {
    ImmersiveMaterialSurface({
      surfaceWidth: BookshelfPage.HEADER_CONTROL_SIZE,
      surfaceHeight: BookshelfPage.HEADER_CONTROL_SIZE,
      darkMode: this.appDarkMode,
      fallbackColor: this.cardColor(),
      glowColor: this.accentGlowColor()
    }) {
      Stack() {
        SymbolGlyph(icon)
          .fontSize(20)
          .fontColor([active ? this.accentColor() : this.primaryTextColor()])
      }
      .width('100%')
      .height('100%')
      .accessibilityText(label)
      .onClick(() => onTap())
    }
  }

  @Builder
  shelfFilterButton() {
    Row() {
      this.shelfHeaderCircleButton($r('sys.symbol.funnel'),
        this.showShelfFilterMenu || this.shelfFilterKeyList().length > 0, this.shelfFilterAccessibilityText(), () => {
          this.showShelfFilterMenu = !this.showShelfFilterMenu;
          this.shelfFilterMenuPage = '';
          this.showShelfMoreMenu = false;
          this.showShelfGroupMenu = false;
        })
    }
    .margin({ right: 10 })
    .bindPopup(this.showShelfFilterMenu, this.shelfMenuPopupOptions((): void => {
      this.shelfFilterDropdown()
    }, Placement.BottomRight, () => {
      this.showShelfFilterMenu = false;
      this.shelfFilterMenuPage = '';
    }))
  }

  shelfFilterAccessibilityText(): string {
    const keys = this.shelfFilterKeyList();
    return keys.length === 0 ? '筛选' :
      `筛选，当前${keys.map((key: string) => this.shelfFilterLabel(key)).join('、')}`;
  }

  @Builder
  shelfFilterDropdown() {
    if (this.shelfFilterMenuPage === 'tag') {
      this.shelfFilterSubpage('标签', SHELF_FILTER_TAG_PREFIX, this.shelfTagFilterOptions(), '当前书架的书没有标签')
    } else if (this.shelfFilterMenuPage === 'origin') {
      this.shelfFilterSubpage('书源', SHELF_FILTER_ORIGIN_PREFIX, this.shelfOriginFilterOptions(), '当前书架没有网络书籍')
    } else {
      this.shelfFilterMainPage()
    }
  }

  @Builder
  shelfFilterMainPage() {
    Column({ space: AppSpacing.XXS }) {
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(17)
          .fontColor([this.shelfSearchActive ? this.accentColor() : this.secondaryTextColor()])
        Text('搜索书架')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.shelfSearchActive ? this.accentColor() : this.primaryTextColor())
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([this.secondaryTextColor()])
      }
      .width('100%')
      .height(BookshelfPage.MENU_ITEM_HEIGHT)
      .padding({ left: 12, right: 12 })
      .borderRadius(this.shelfMenuItemRadius())
      .alignItems(VerticalAlign.Center)
      .accessibilityText('搜索书架')
      .onClick(() => this.openShelfSearch())

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ top: AppSpacing.XXS, left: 12, right: 12 })

      ForEach(BookshelfPage.FILTER_GROUP_LABELS, (label: string, index: number) => {
        this.filterSectionLabel(label)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(BookshelfPage.FILTER_GROUPS[index], (key: string) => {
            this.filterChip(key)
          }, (key: string) => key)
        }
        .width('100%')
        .padding({ left: 12, right: 4 })
      }, (label: string) => label)

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ left: 12, right: 12 })
      this.filterSubpageEntry('标签', 'tag', SHELF_FILTER_TAG_PREFIX)
      this.filterSubpageEntry('书源', 'origin', SHELF_FILTER_ORIGIN_PREFIX)

      if (this.shelfFilterKeyList().length > 0) {
        Divider()
          .strokeWidth(0.5)
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS, left: 12, right: 12 })
        Text('清除筛选')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.secondaryTextColor())
          .width('100%')
          .height(BookshelfPage.MENU_ITEM_HEIGHT)
          .textAlign(TextAlign.Center)
          .borderRadius(this.shelfMenuItemRadius())
          .onClick(() => this.setShelfFilterKeys([]))
      }
    }
    .width(248)
    .padding(BookshelfPage.MENU_PADDING)
  }

  /** 主页上的“标签 ›”“书源 ›”：右侧显示已选的名字，点进二级页。 */
  @Builder
  filterSubpageEntry(title: string, page: string, prefix: string) {
    Row({ space: AppSpacing.SM }) {
      Text(title)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
      Text(this.shelfFilterSelectedSummary(prefix))
        .fontSize(AppFontSize.BODY)
        .fontColor(this.shelfFilterSelectedSummary(prefix) === '不限' ? this.secondaryTextColor() : this.accentColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([this.secondaryTextColor()])
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .alignItems(VerticalAlign.Center)
    .accessibilityText(`${title}筛选，${this.shelfFilterSelectedSummary(prefix)}`)
    .onClick(() => {
      this.shelfFilterMenuPage = page;
    })
  }

  @Builder
  shelfFilterSubpage(title: string, prefix: string, options: ShelfFilterOption[], emptyText: string) {
    Column({ space: AppSpacing.XXS }) {
      Row({ space: AppSpacing.SM }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(16)
          .fontColor([this.primaryTextColor()])
        Text(title)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
      }
      .width('100%')
      .height(BookshelfPage.MENU_ITEM_HEIGHT)
      .padding({ left: 12, right: 12 })
      .borderRadius(this.shelfMenuItemRadius())
      .alignItems(VerticalAlign.Center)
      .accessibilityText(`返回筛选，当前为${title}`)
      .onClick(() => {
        this.shelfFilterMenuPage = '';
      })

      if (options.length === 0) {
        Text(emptyText)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.secondaryTextColor())
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: AppSpacing.LG, bottom: AppSpacing.LG })
      } else {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(options, (option: ShelfFilterOption) => {
              this.filterCountChip(option)
            }, (option: ShelfFilterOption) => option.key)
          }
          .width('100%')
          .padding({ left: 12, right: 4, top: AppSpacing.XS })
        }
        .width('100%')
        .constraintSize({ maxHeight: BookshelfPage.FILTER_SUBPAGE_MAX_HEIGHT })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
      }

      if (this.shelfFilterKeysWithPrefix(prefix).length > 0) {
        Divider()
          .strokeWidth(0.5)
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS, left: 12, right: 12 })
        Text(`清除${title}筛选`)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.secondaryTextColor())
          .width('100%')
          .height(BookshelfPage.MENU_ITEM_HEIGHT)
          .textAlign(TextAlign.Center)
          .borderRadius(this.shelfMenuItemRadius())
          .onClick(() => this.setShelfFilterKeys(this.shelfFilterKeyList()
            .filter((key: string) => !key.startsWith(prefix))))
      }
    }
    .width(248)
    .padding(BookshelfPage.MENU_PADDING)
  }

  /** 标签、书源小块：名字后跟本数。 */
  @Builder
  filterCountChip(option: ShelfFilterOption) {
    Text() {
      Span(option.label)
      Span(` ${option.count}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.isShelfFilterSelected(option.key) ?
          ThemeRuntime.selectedChipSubTextColor(this.appDarkMode, this.secondaryTextColor()) : this.secondaryTextColor())
        .fontWeight(FontWeight.Regular)
    }
    .fontSize(AppFontSize.BODY)
    .fontWeight(this.isShelfFilterSelected(option.key) ? FontWeight.Medium : FontWeight.Regular)
    .fontColor(this.isShelfFilterSelected(option.key) ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
      this.primaryTextColor())
    .maxLines(1)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .constraintSize({ maxWidth: 216 })
    .height(32)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(16)
    .backgroundColor(this.isShelfFilterSelected(option.key) ?
      ThemeRuntime.selectedChipColor(this.appDarkMode, ThemeRuntime.selectedFillColor(this.appDarkMode)) :
      ThemeRuntime.softFillColor(this.appDarkMode))
    .margin({ right: AppSpacing.SM, bottom: AppSpacing.SM })
    .accessibilityText(`${option.label}，${option.count}本`)
    .accessibilitySelected(this.isShelfFilterSelected(option.key))
    .onClick(() => this.toggleShelfFilter(option.key))
  }

  shelfFilterKeysWithPrefix(prefix: string): string[] {
    return this.shelfFilterKeyList().filter((key: string) => key.startsWith(prefix));
  }

  shelfFilterSelectedSummary(prefix: string): string {
    const keys = this.shelfFilterKeysWithPrefix(prefix);
    return keys.length === 0 ? '不限' : keys.map((key: string) => BookshelfPage.shelfFilterKeyValue(key)).join('、');
  }

  @Builder
  filterSectionLabel(label: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.secondaryTextColor())
      .width('100%')
      .padding({ left: 12, top: AppSpacing.SM, bottom: AppSpacing.XXS })
  }

  /** 多选：点一项切换选中，菜单保持打开。 */
  @Builder
  filterChip(key: string) {
    Text(this.shelfFilterLabel(key))
      .fontSize(AppFontSize.BODY)
      .fontWeight(this.isShelfFilterSelected(key) ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.isShelfFilterSelected(key) ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
        this.primaryTextColor())
      .maxLines(1)
      .height(32)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(16)
      .backgroundColor(this.isShelfFilterSelected(key) ?
        ThemeRuntime.selectedChipColor(this.appDarkMode, ThemeRuntime.selectedFillColor(this.appDarkMode)) :
        ThemeRuntime.softFillColor(this.appDarkMode))
      .margin({ right: AppSpacing.SM, bottom: AppSpacing.SM })
      .accessibilityText(this.shelfFilterLabel(key))
      .accessibilitySelected(this.isShelfFilterSelected(key))
      .onClick(() => this.toggleShelfFilter(key))
  }

  shelfFilterLabel(key: string): string {
    if (key === 'network') return '网络';
    if (key === 'local') return '本地';
    if (key === 'finished') return '已完结';
    if (key === 'ongoing') return '连载中';
    const markIndex = BookshelfPage.FILTER_MARK_KEYS.indexOf(key);
    if (markIndex >= 0) {
      const status = BookshelfPage.FILTER_MARK_STATUSES[markIndex];
      return status === BookMarkStatus.NONE ? '未标记' : BookMarkStatus.label(status);
    }
    // 进度按阅读位置算：连载书读到最新一章也是“读到最新”，和标记里的“读过”不是一回事。
    if (key === 'unread') return '未开始';
    if (key === 'reading') return '读了一部分';
    if (key === 'readDone') return '读到最新';
    if (key === 'updated') return '有更新';
    if (key === 'read7d') return '一周内';
    if (key === 'read30d') return '一月内';
    if (key === 'stale90d') return '三个月没读';
    return BookshelfPage.shelfFilterKeyValue(key);
  }

  isShelfFilterSelected(key: string): boolean {
    return this.shelfFilterKeyList().indexOf(key) >= 0;
  }

  toggleShelfFilter(key: string): void {
    const keys = this.shelfFilterKeyList();
    const index = keys.indexOf(key);
    if (index >= 0) {
      keys.splice(index, 1);
    } else {
      keys.push(key);
    }
    this.setShelfFilterKeys(keys);
  }

  setShelfFilterKeys(keys: string[]): void {
    const next = BookshelfPage.canonicalShelfFilterKeys(keys).join(',');
    if (next === this.shelfFilterKeys) {
      return;
    }
    this.shelfFilterKeys = next;
    this.applyShelfScope();
    this.reloadShelfDataSources(true);
    this.refreshShelfCoverCache(this.books);
  }

  /**
   * 书架和分组页的标题栏各有一个；只有当前那一层的按钮挂菜单，免得两处同时弹出。
   * @Builder 按值传参不随状态刷新，所以只传固定的“属于哪一层”，当前在哪一层在这里现读。
   */
  /**
   * 沉浸书架“只留菜单按钮”：右上角一个圆钮，点开一级菜单（分组、分类栏、筛选、布局、排序）；
   * 选分组、筛选、布局、排序时收起一级菜单，再在同一个按钮上弹出原来那几个按钮的菜单。有筛选时亮红点。
   */
  @Builder
  shelfSoloMenuButton() {
    Row() {
      Row() {
        Row() {
          Stack({ alignContent: Alignment.TopEnd }) {
            this.shelfHeaderCircleButton($r('sys.symbol.more'), this.showShelfSoloMenu, this.shelfSoloMenuAccessibilityText(),
              () => {
                this.showShelfSoloMenu = !this.showShelfSoloMenu;
                this.showShelfGroupMenu = false;
                this.showShelfFilterMenu = false;
                this.showShelfMoreMenu = false;
              })
            if (this.shelfFilterKeyList().length > 0) {
              Row()
                .width(9)
                .height(9)
                .borderRadius(4.5)
                .backgroundColor(ThemeRuntime.dangerColor(this.appDarkMode))
                .border({ width: 1.5, color: this.cardColor() })
                .margin({ top: 3, right: 3 })
                .hitTestBehavior(HitTestMode.None)
            }
          }
          .width(BookshelfPage.HEADER_CONTROL_SIZE)
          .height(BookshelfPage.HEADER_CONTROL_SIZE)
          .bindPopup(this.showShelfSoloMenu, this.shelfMenuPopupOptions((): void => {
            this.shelfSoloDropdown()
          }, Placement.BottomRight, () => {
            this.showShelfSoloMenu = false;
          }))
        }
        .bindPopup(this.showShelfMoreMenu && this.shelfSoloMenuMode(), this.shelfMenuPopupOptions((): void => {
          this.shelfMoreDropdown()
        }, Placement.BottomRight, () => {
          this.showShelfMoreMenu = false;
        }))
      }
      .bindPopup(this.showShelfFilterMenu && this.shelfSoloMenuMode(), this.shelfMenuPopupOptions((): void => {
        this.shelfFilterDropdown()
      }, Placement.BottomRight, () => {
        this.showShelfFilterMenu = false;
        this.shelfFilterMenuPage = '';
      }))
    }
    .bindPopup(this.showShelfGroupMenu && this.shelfSoloMenuMode(), this.shelfMenuPopupOptions((): void => {
      this.shelfGroupDropdown()
    }, Placement.BottomRight, () => {
      this.showShelfGroupMenu = false;
    }))
  }

  shelfSoloMenuAccessibilityText(): string {
    const count = this.shelfFilterKeyList().length;
    return count > 0 ? `书架操作，已筛选 ${count} 项` : '书架操作';
  }

  @Builder
  shelfSoloDropdown() {
    Column({ space: AppSpacing.XXS }) {
      this.shelfImportEntryItem((): void => this.openShelfMenuFromSolo('import'))
      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ top: AppSpacing.XXS, bottom: AppSpacing.XXS, left: 12, right: 12 })
      this.shelfSoloMenuItem('分组', this.shelfBaseGroupId() === 0 ? '全部书籍' : this.shelfGroupTitle(),
        $r('sys.symbol.folder'), false, true, (): void => this.openShelfMenuFromSolo('group'))
      if (this.bookshelfTypeCategoryEnabled && !this.shelfCaseTabsOn()) {
        this.shelfSoloMenuItem('分类栏', this.shelfCategoryExpanded ? '已展开' : '已收起',
          $r('sys.symbol.square_stack_3d'), false, false, (): void => {
            this.showShelfSoloMenu = false;
            this.toggleShelfCategory();
          })
      }
      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ top: AppSpacing.XXS, bottom: AppSpacing.XXS, left: 12, right: 12 })
      this.shelfSoloMenuItem('筛选',
        this.shelfFilterKeyList().length > 0 ? `已筛选 ${this.shelfFilterKeyList().length} 项` : '未筛选',
        $r('sys.symbol.funnel'), this.shelfFilterKeyList().length > 0, true, (): void => this.openShelfMenuFromSolo('filter'))
      this.shelfSoloMenuItem('布局', this.shelfLayoutModeLabel(), $r('sys.symbol.square_grid_2x2'), false, true,
        (): void => this.openShelfMenuFromSolo('layout'))
      this.shelfSoloMenuItem('排序', this.sortModeLabel(), $r('sys.symbol.text_arrow_up_and_down'), false, true,
        (): void => this.openShelfMenuFromSolo('sort'))
    }
    .width(224)
    .padding(BookshelfPage.MENU_PADDING)
  }

  @Builder
  shelfSoloMenuItem(label: string, value: string, icon: Resource, highlight: boolean, chevron: boolean,
    action: () => void) {
    Row({ space: AppSpacing.SM }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([this.primaryTextColor()])
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
        .layoutWeight(1)
      Text(value)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(highlight ? this.accentColor() : this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 96 })
      if (chevron) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(12)
          .fontColor([this.subTextColor()])
      }
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .accessibilityText(`${label}：${value}`)
    .onClick(() => action())
  }

  /** 从一级菜单进分组、筛选、布局、排序：先收一级菜单，稍后在同一个圆钮上弹出对应菜单。 */
  openShelfMenuFromSolo(page: string): void {
    this.showShelfSoloMenu = false;
    setTimeout((): void => {
      if (!this.shelfComponentActive || !this.shelfSoloMenuMode()) return;
      if (page === 'group') {
        this.showShelfGroupMenu = true;
      } else if (page === 'filter') {
        this.shelfFilterMenuPage = '';
        this.showShelfFilterMenu = true;
      } else {
        this.shelfMoreMenuPage = page;
        this.showShelfMoreMenu = true;
      }
    }, BookshelfPage.SOLO_MENU_SWAP_DELAY);
  }

  shelfLayoutModeLabel(): string {
    if (this.isBookcaseLayout()) return '书柜';
    return this.isCompanionLayout() ? '陪伴' : (this.bookshelfLayoutMode === 'tile' ? '平铺' :
      (this.bookshelfLayoutMode === 'loose' ? '宽松' : '紧凑'));
  }

  @Builder
  shelfMoreButton(onGroupLayer: boolean) {
    Row() {
      this.shelfHeaderCircleButton($r('sys.symbol.more'), this.showShelfMoreMenu, '更多操作', () => {
        this.shelfMoreMenuPage = '';
        this.showShelfMoreMenu = !this.showShelfMoreMenu;
        this.showShelfFilterMenu = false;
        this.showShelfGroupMenu = false;
      })
    }
    .bindPopup(this.showShelfMoreMenu && onGroupLayer === this.isTileGroupPage(),this.shelfMenuPopupOptions((): void => {
      this.shelfMoreDropdown()
    }, Placement.BottomRight, () => {
      this.showShelfMoreMenu = false;
    }))
  }

  @Builder
  shelfMoreDropdown() {
    Column({ space: AppSpacing.XXS }) {
      if (this.shelfMoreMenuPage !== '') {
        Row({ space: AppSpacing.SM }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(14)
            .fontColor([this.primaryTextColor()])
          Text(this.shelfMoreMenuPage === 'layout' ? '布局' : (this.shelfMoreMenuPage === 'import' ? '导入书籍' : '排序'))
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
        }
        .width('100%')
        .height(BookshelfPage.MENU_ITEM_HEIGHT)
        .padding({ left: 12, right: 12 })
        .accessibilityText('返回更多操作')
        .onClick(() => { this.shelfMoreMenuPage = ''; })
        Divider().color(ThemeRuntime.hairlineColor(this.appDarkMode))
      }
      if (this.shelfMoreMenuPage === 'import') {
        this.shelfImportMenuItem('本地文件', 'TXT · EPUB · MOBI · PDF · ZIP', $r('sys.symbol.doc_text'), (): void => {
          this.showShelfMoreMenu = false;
          this.startShelfLocalImport();
        })
        this.shelfImportMenuItem('WLAN 传书', '电脑或平板用浏览器把书传进来', $r('sys.symbol.wifi'), (): void => {
          this.showShelfMoreMenu = false;
          this.openWlanTransfer();
        })
        this.shelfImportMenuItem('WebDAV', '', $r('sys.symbol.externaldrive'), (): void => {
          this.openShelfImportPage('pages/WebDav');
        })
        this.shelfImportMenuItem('OPDS 书库', '', $r('sys.symbol.bookshelf'), (): void => {
          this.openShelfImportPage('pages/OpdsServers');
        })
        this.shelfImportMenuItem('BookOrbit', '', $r('sys.symbol.star_planet'), (): void => {
          this.openShelfImportPage('pages/OpdsServers', 'bookorbit');
        })
      } else if (this.shelfMoreMenuPage === 'layout') {
        this.layoutDropdownItem('紧凑', 'compact', $r('sys.symbol.list_bullet'))
        this.layoutDropdownItem('宽松', 'loose', $r('sys.symbol.bookshelf'))
        this.layoutDropdownItem('平铺', 'tile', $r('sys.symbol.square_grid_2x2'))
        this.layoutDropdownItem('陪伴', 'companion', $r('sys.symbol.book_pages'))
        this.layoutDropdownItem('书柜', 'bookcase', $r('sys.symbol.books_vertical_fill'))
      } else if (this.shelfMoreMenuPage === 'sort') {
        this.sortDropdownItem('新阅读', 'recentRead')
        this.sortDropdownItem('新加入', 'recentAdd')
        this.sortDropdownItem('最近更新', 'recentUpdate')
        this.sortDropdownItem('名称', 'name')
        this.sortDropdownItem('手动', 'manual')
      } else {
        this.shelfImportEntryItem((): void => { this.shelfMoreMenuPage = 'import'; })
        Divider()
          .strokeWidth(0.5)
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ top: AppSpacing.XXS, bottom: AppSpacing.XXS, left: 12, right: 12 })
        this.shelfMoreMenuItem('布局', this.shelfLayoutModeLabel(), $r('sys.symbol.square_grid_2x2'), 'layout')
        this.shelfMoreMenuItem('排序', this.sortModeLabel(), $r('sys.symbol.text_arrow_up_and_down'), 'sort')
      }
    }
    .width(224)
    .padding(BookshelfPage.MENU_PADDING)
  }

  /** “⋯”菜单第一项：进“导入书籍”二级菜单。 */
  @Builder
  shelfImportEntryItem(action: () => void) {
    Row({ space: AppSpacing.SM }) {
      SymbolGlyph($r('sys.symbol.square_and_arrow_down'))
        .fontSize(18)
        .fontColor([this.accentColor()])
      Text('导入书籍')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.accentColor())
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(12)
        .fontColor([this.accentColor()])
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .accessibilityText('导入书籍')
    .onClick(() => action())
  }

  @Builder
  shelfImportMenuItem(label: string, desc: string, icon: Resource, action: () => void) {
    Row({ space: AppSpacing.SM }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([this.primaryTextColor()])
      Column() {
        Text(label)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
        if (desc) {
          Text(desc)
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.subTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (!desc) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(12)
          .fontColor([this.subTextColor()])
      }
    }
    .width('100%')
    .constraintSize({ minHeight: BookshelfPage.MENU_ITEM_HEIGHT })
    .padding({ left: 12, right: 12, top: desc ? 6 : 0, bottom: desc ? 6 : 0 })
    .borderRadius(this.shelfMenuItemRadius())
    .accessibilityText(desc ? `${label}，${desc}` : label)
    .onClick(() => action())
  }

  openShelfImportPage(url: string, kind: string = ''): void {
    this.showShelfMoreMenu = false;
    if (kind) {
      router.pushUrl({ url: url, params: { kind: kind } });
    } else {
      router.pushUrl({ url: url });
    }
  }

  /** 导入的书要放进的分组：正在看某个具体分组（含平铺的分组页）就放进去，“全部”和“未分组”不动。 */
  shelfImportTargetGroupId(): number {
    const groupId = this.isTileGroupPage() ? this.tileGroupLayerGroupId : this.activeShelfGroupId;
    return groupId > 0 && this.shelfGroups.some((group: BookGroup) => group.groupId === groupId) ? groupId : 0;
  }

  async startShelfLocalImport(): Promise<void> {
    if (this.shelfImportRunning) {
      HdsFeedback.showToast('正在导入，请稍候');
      return;
    }
    const context = getContext(this);
    let selected: LocalBookFile[] = [];
    try {
      selected = await LocalBookService.chooseBookFiles(context);
    } catch (e) {
      console.error('书架导入选择文件失败:', e);
      HdsFeedback.showToast('无法打开文件选择');
      return;
    }
    if (selected.length === 0 || !this.shelfComponentActive) return;
    // 选完文件时的分组和书架范围：导入要几秒，期间切走也按开始时的位置放。
    const groupId = this.shelfImportTargetGroupId();
    const privateScope = this.shelfScope === 'private';
    this.shelfImportRunning = true;
    this.shelfImportTotal = selected.length;
    this.shelfImportDoneCount = 0;
    this.shelfImportCurrentName = '';
    this.shelfImportSummary = '';
    this.shelfImportSubText = '';
    this.shelfImportDetails = [];
    this.showShelfImportCapsule();
    try {
      const result = await LocalBookService.importSelectedFiles(context, selected,
        (done: number, total: number, name: string): void => {
          this.shelfImportDoneCount = done;
          this.shelfImportTotal = total;
          this.shelfImportCurrentName = name;
        });
      const db = AppDatabase.getInstance();
      if (result.importedUrls.length > 0) {
        if (groupId > 0) await db.updateBooksGroup(result.importedUrls, groupId);
        if (privateScope) {
          for (const url of result.importedUrls) await db.setBookPrivate(url, true);
        }
        const marked = this.shelfJustImportedUrls.filter((url: string) => !result.importedUrls.includes(url));
        this.shelfJustImportedUrls = marked.concat(result.importedUrls);
      }
      await this.loadBooks();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      CloudAutoSync.schedule(context);
      this.finishShelfImport(result);
    } catch (e) {
      console.error('书架导入本地书失败:', e);
      this.hideShelfImportCapsule();
      HdsFeedback.showToast('导入失败，请重新选择文件');
    } finally {
      this.shelfImportRunning = false;
    }
  }

  openWlanTransfer(): void {
    if (this.showWlanTransferSheet) return;
    // 随回调一起带着：面板关掉后最后一本可能才导完，那时书架也许已经切到别的分组。
    const groupId = this.shelfImportTargetGroupId();
    const isPrivate = this.shelfScope === 'private';
    this.wlanTransferPendingOpen = '';
    wlanTransferServer.setImportListener((result: LocalBookScanResult): void => {
      this.onWlanTransferImported(result, groupId, isPrivate).catch((e: Error) => console.error('WLAN 传书入架失败:', e));
    });
    wlanTransferServer.start(getContext(this)).catch((e: Error) => {
      console.error('WLAN 传书启动失败:', e);
      HdsFeedback.showToast('WLAN 传书开启失败');
    });
    this.showWlanTransferSheet = true;
  }

  /** 面板收起（完成、关闭、下滑、返回）或书架页销毁时停服务。 */
  stopWlanTransfer(): void {
    this.flushWlanTransferReload();
    wlanTransferServer.setImportListener(null);
    wlanTransferServer.stop().catch((e: Error) => console.error('WLAN 传书停止失败:', e));
  }

  /** 每传完一本：放进打开面板时所在的分组/隐私书架，标“新”，书架攒半秒刷新一次（连着传多本时不逐本重排）。 */
  async onWlanTransferImported(result: LocalBookScanResult, groupId: number, isPrivate: boolean): Promise<void> {
    const db = AppDatabase.getInstance();
    if (groupId > 0) await db.updateBooksGroup(result.importedUrls, groupId);
    if (isPrivate) {
      for (const url of result.importedUrls) await db.setBookPrivate(url, true);
    }
    const marked = this.shelfJustImportedUrls.filter((url: string) => !result.importedUrls.includes(url));
    this.shelfJustImportedUrls = marked.concat(result.importedUrls);
    if (this.wlanTransferReloadTimer >= 0) clearTimeout(this.wlanTransferReloadTimer);
    this.wlanTransferReloadTimer = setTimeout(() => {
      this.wlanTransferReloadTimer = -1;
      this.reloadShelfAfterWlanTransfer();
    }, 500);
  }

  /** 面板收起或点“打开”时，攒着没做的那次刷新马上做，不能随定时器一起丢掉。 */
  flushWlanTransferReload(): void {
    if (this.wlanTransferReloadTimer < 0) return;
    clearTimeout(this.wlanTransferReloadTimer);
    this.wlanTransferReloadTimer = -1;
    this.reloadShelfAfterWlanTransfer();
  }

  reloadShelfAfterWlanTransfer(): void {
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    CloudAutoSync.schedule(getContext(this));
    if (!this.shelfComponentActive) return;
    this.loadBooks().catch((e: Error) => console.error('WLAN 传书刷新书架失败:', e));
  }

  @Builder
  wlanTransferSheet() {
    WlanTransferSheet({
      darkMode: this.appDarkMode,
      bottomInset: this.navBarHeight,
      onOpenBook: (bookUrl: string): void => {
        this.wlanTransferPendingOpen = bookUrl;
        this.showWlanTransferSheet = false;
      },
      onClose: (): void => {
        this.showWlanTransferSheet = false;
      }
    })
  }

  wlanTransferSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      detents: ['80%', SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      onDisappear: (): void => {
        this.showWlanTransferSheet = false;
        this.stopWlanTransfer();
        const url = this.wlanTransferPendingOpen;
        this.wlanTransferPendingOpen = '';
        if (url) this.openWlanTransferredBook(url).catch((e: Error) => console.error('打开传入的书失败:', e));
      }
    }, this.appDarkMode, this.accentColor());
  }

  /** 面板上点“打开”：等面板收起、书架刷新到这本书再按普通点书打开。 */
  async openWlanTransferredBook(bookUrl: string): Promise<void> {
    let book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    if (!book) {
      await this.loadBooks();
      book = this.allBooks.find((item: Book): boolean => item.bookUrl === bookUrl);
    }
    if (!book) {
      HdsFeedback.showToast('书架上没找到这本书');
      return;
    }
    // 不给点按位置：开书动画按这本书在书架上的封面位置起步，找不到就走默认。
    this.openShelfBook(book, -1, -1);
  }

  finishShelfImport(result: LocalBookScanResult): void {
    this.shelfImportSummary = result.imported > 0 ? `已导入 ${result.imported} 本` :
      (result.duplicates.length > 0 ? '都已在书架' : '没有导入');
    const parts: string[] = [];
    if (result.imported > 0 && result.duplicates.length > 0) parts.push(`${result.duplicates.length} 本已在书架`);
    if (result.failed > 0) parts.push(`${result.failed} 个失败`);
    this.shelfImportSubText = parts.length > 0 ? ` · ${parts.join(' · ')}` : '';
    this.shelfImportDetails = result.duplicates.map((name: string): string => `已在书架：${name}`)
      .concat(result.failures);
    this.clearShelfImportCapsuleTimer();
    this.shelfImportCapsuleTimer = setTimeout(() => {
      this.shelfImportCapsuleTimer = -1;
      this.hideShelfImportCapsule();
    }, this.shelfImportDetails.length > 0 ? 5000 : 2400);
  }

  showShelfImportCapsule(): void {
    this.clearShelfImportCapsuleTimer();
    if (this.shelfImportCapsuleVisible) return;
    animateTo({ curve: curves.springMotion(0.42, 0.82) }, () => {
      this.shelfImportCapsuleVisible = true;
    });
  }

  hideShelfImportCapsule(): void {
    this.clearShelfImportCapsuleTimer();
    if (!this.shelfImportCapsuleVisible) return;
    animateTo({ duration: 240, curve: Curve.FastOutSlowIn }, () => {
      this.shelfImportCapsuleVisible = false;
    });
  }

  clearShelfImportCapsuleTimer(): void {
    if (this.shelfImportCapsuleTimer >= 0) {
      clearTimeout(this.shelfImportCapsuleTimer);
      this.shelfImportCapsuleTimer = -1;
    }
  }

  shelfImportCapsuleLabel(): string {
    if (!this.shelfImportRunning) return this.shelfImportSummary;
    return `正在导入 ${Math.min(this.shelfImportDoneCount + 1, this.shelfImportTotal)}/${this.shelfImportTotal}`;
  }

  showShelfImportDetails(): void {
    if (this.shelfImportRunning || this.shelfImportDetails.length === 0) return;
    this.clearShelfImportCapsuleTimer();
    const details = this.shelfImportDetails.slice(0, 20);
    const more = this.shelfImportDetails.length - details.length;
    ThemedDialog.showDialog(this.getUIContext(), {
      title: this.shelfImportSummary,
      message: details.join('\n') + (more > 0 ? `\n……还有 ${more} 条` : ''),
      buttons: [{ text: '知道了', color: this.accentColor() }]
    }, this.appDarkMode).then((): void => this.hideShelfImportCapsule(), (): void => this.hideShelfImportCapsule());
  }

  /** 空书架提示下放“导入本地书”：筛选或搜索出来的空结果不放。 */
  shelfEmptyShowsImport(): boolean {
    return !this.isBookMultiSelect && !this.shelfSearchKeyword && !this.shelfNarrowed(this.shelfPageKey());
  }

  @Builder
  shelfImportCapsule() {
    Row() {
      Stack() {
        ImmersiveMaterialSurface({
          surfaceWidth: Math.max(SHELF_REFRESH_CAPSULE_HEIGHT, this.shelfImportCapsuleWidth),
          surfaceHeight: SHELF_REFRESH_CAPSULE_HEIGHT,
          darkMode: this.appDarkMode,
          fallbackColor: this.cardColor(),
          glowColor: this.accentGlowColor()
        }) {
          Row().width('100%').height('100%')
        }
        Row({ space: AppSpacing.SM }) {
          if (!this.shelfImportRunning) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor([this.accentColor()])
          } else if (this.shelfImportTotal > 1) {
            Progress({ value: this.shelfImportDoneCount, total: this.shelfImportTotal, type: ProgressType.Ring })
              .width(16)
              .height(16)
              .color(this.accentColor())
              .style({ strokeWidth: 2.4 })
          } else {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(this.accentColor())
          }
          Text(this.shelfImportCapsuleLabel())
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
          if (this.shelfImportRunning ? !!this.shelfImportCurrentName : !!this.shelfImportSubText) {
            Text(this.shelfImportRunning ? this.shelfImportCurrentName : this.shelfImportSubText)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.secondaryTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 150 })
          }
          if (!this.shelfImportRunning && this.shelfImportDetails.length > 0) {
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(12)
              .fontColor([this.secondaryTextColor()])
          }
        }
        .height(SHELF_REFRESH_CAPSULE_HEIGHT)
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          const width = this.areaDimension(newValue.width);
          if (width > 0 && Math.abs(width - this.shelfImportCapsuleWidth) >= 0.5) {
            this.shelfImportCapsuleWidth = width;
          }
        })
      }
      .hitTestBehavior(!this.shelfImportRunning && this.shelfImportDetails.length > 0 &&
        this.shelfRefreshCapsuleCollapse() < CollapsingHeader.DISTANCE / 2 ? HitTestMode.Default : HitTestMode.None)
      .onClick(() => this.showShelfImportDetails())
      .accessibilityText(this.shelfImportCapsuleLabel() +
        (this.shelfImportRunning ? this.shelfImportCurrentName : this.shelfImportSubText))
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    // 和刷新胶囊同一位置；两个同时在时排到它下面。
    .position({ x: 0, y: this.bookshelfTopOverlayHeight(this.shelfPageKey()) + AppSpacing.SM +
      (this.shelfRefreshCapsuleVisible ? SHELF_REFRESH_CAPSULE_HEIGHT + AppSpacing.SM : 0) })
    .translate({ y: -this.shelfRefreshCapsuleCollapse() })
    .opacity(CollapsingHeader.contentOpacity(this.shelfRefreshCapsuleCollapse()))
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -10 }))
      .combine(TransitionEffect.scale({ x: 0.88, y: 0.88, centerX: '50%', centerY: '0%' })))
    .zIndex(3)
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  shelfMoreMenuItem(label: string, value: string, icon: Resource, page: string) {
    Row({ space: AppSpacing.SM }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([this.primaryTextColor()])
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
        .layoutWeight(1)
      Text(value)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(12)
        .fontColor([this.subTextColor()])
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .accessibilityText(`${label}：${value}`)
    .onClick(() => { this.shelfMoreMenuPage = page; })
  }

  shelfMenuPopupOptions(builder: CustomBuilder, placement: Placement, onHidden: () => void): CustomPopupOptions {
    return ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, builder, placement, this.appDarkMode, this.accentColor(), onHidden);
  }

  shelfMenuItemRadius(): number {
    return BookshelfPage.MENU_RADIUS - BookshelfPage.MENU_PADDING;
  }

  @Builder
  layoutDropdownItem(label: string, mode: string, icon: Resource) {
    Row({ space: 10 }) {
      SymbolGlyph(icon)
        .fontSize(17)
        .fontColor([this.bookshelfLayoutMode === mode ? this.accentColor() : this.secondaryTextColor()])
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(this.bookshelfLayoutMode === mode ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.bookshelfLayoutMode === mode ? this.accentColor() : this.primaryTextColor())
        .layoutWeight(1)

      if (this.bookshelfLayoutMode === mode) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([this.accentColor()])
      }
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .backgroundColor(this.bookshelfLayoutMode === mode ? this.selectedSoftBackgroundColor() : '#00000000')
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.applyBookshelfLayoutMode(mode))
  }

  applyBookshelfLayoutMode(mode: string): void {
    const next = mode === 'loose' || mode === 'tile' || mode === 'companion' || mode === 'bookcase' ? mode : 'compact';
    this.bookshelfLayoutMode = next;
    // The tile data source excludes the expanded recent-read book only in tile mode.
    // Rebuild it immediately when switching layouts so a compact-mode cache entry
    // cannot be rendered alongside the expanded tile card.
    this.reloadShelfDataSources(true);
    this.showShelfMoreMenu = false;
    this.showShelfFilterMenu = false;
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.layoutMode = next;
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    BookshelfDisplaySettingsStore.save(getContext(this), settings).catch((e: Error) => {
      console.warn('保存书架布局失败:', e);
      HdsFeedback.showToast('布局保存失败');
    });
  }

  @Builder
  sortDropdownItem(label: string, mode: string) {
    Row() {
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(this.sortMode === mode ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.sortMode === mode ? this.accentColor() : this.primaryTextColor())
        .layoutWeight(1)

      if (this.sortMode === mode) {
        Text('✓')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.accentColor())
      }
    }
    .width('100%')
    .height(BookshelfPage.MENU_ITEM_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.shelfMenuItemRadius())
    .backgroundColor(this.sortMode === mode ? this.selectedSoftBackgroundColor() : '#00000000')
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.applyShelfSortMode(mode);
    })
  }

  sortModeLabel(): string {
    if (this.sortMode === 'recentUpdate') return '最近更新';
    if (this.sortMode === 'recentAdd') {
      return '新加入';
    }
    if (this.sortMode === 'name') {
      return '名称';
    }
    if (this.sortMode === 'manual') return '手动';
    return '新阅读';
  }

  selectedSoftBackgroundColor(): string {
    const color = this.accentColor();
    return `#1A${color.substring(1)}`;
  }

  applyShelfSortMode(mode: string): void {
    const next = BookshelfStateStore.normalizeSortMode(mode);
    this.showShelfMoreMenu = false;
    if (this.sortMode === next) {
      // Migrate installations that previously kept this value only in AppStorage.
      this.persistShelfSortMode(next);
      if (this.pendingShelfSortTimer >= 0) {
        clearTimeout(this.pendingShelfSortTimer);
        this.pendingShelfSortTimer = -1;
      }
      this.pendingShelfSortMode = '';
      // 'recentRead' is the default and therefore the mode the user re-taps most often. Re-selecting
      // the already-active mode must still visibly re-sort: a silent return made "点了排序没反应" look
      // like the sort itself was broken whenever the retained snapshot was stale for any reason.
      this.reorderShelfForSortMode(next);
      this.scheduleLoadBooks();
      return;
    }
    if (this.shelfScopeSwitchAnimating) {
      this.pendingShelfSortMode = next;
      if (this.pendingShelfSortTimer >= 0) {
        clearTimeout(this.pendingShelfSortTimer);
      }
      this.pendingShelfSortTimer = setTimeout(() => {
        this.pendingShelfSortTimer = -1;
        const pending = this.pendingShelfSortMode;
        this.pendingShelfSortMode = '';
        if (pending) {
          this.applyShelfSortMode(pending);
        }
      }, 280);
      return;
    }
    if (this.pendingShelfSortTimer >= 0) {
      clearTimeout(this.pendingShelfSortTimer);
      this.pendingShelfSortTimer = -1;
    }
    this.pendingShelfSortMode = '';
    // 第一次选手动排序：先后从眼前这个排序开始。
    if (next === 'manual') this.seedShelfManualOrder();
    this.persistShelfSortMode(next);
    this.reorderShelfForSortMode(next);
    // The synchronous reorder only re-sorts the snapshot the shelf already holds. Follow it with a
    // DB-backed reload so a snapshot that went stale (e.g. a missed progress notification while the
    // shelf was covered by the reader) cannot keep rendering yesterday's order.
    this.scheduleLoadBooks();
  }

  /**
   * Re-derive the visible shelf order for the newly selected sort mode.
   *
   * This deliberately does not go through animateShelfContentUpdate(): that helper drives the
   * scope-switch slide transition, so reusing it for sorting routed a plain reorder through a
   * 115ms delay plus a second animation frame, and re-entrant selections landed in the
   * shelfScopeSwitchAnimating branch instead of applying. A sort is a one-shot content swap,
   * it must be applied synchronously to both rendered layouts (compact/loose list + tile grid).
   */
  private reorderShelfForSortMode(mode: string): void {
    this.shelfCategoryRevision++;
    this.sortMode = mode;
    const source = this.booksForShelfScope(this.shelfScope);
    const sorted = this.sortBooks(source, mode);
    // 分类页的数据源由 shelfCategoryPage 按新签名（含排序方式）重建。
    this.books = sorted;
  }

  private persistShelfSortMode(mode: string): void {
    BookshelfStateStore.saveSortMode(getContext(this), mode).catch((e: Error) => {
      console.warn('保存书架排序设置失败:', e);
    });
  }

  /**
   * 手动排序的先后（见 ShelfCaseArrangeStore）：按排好的名次，还没排过的（新加的书、新建的分组）接在末尾。
   * 手动排序不看置顶：先后就是用户自己摆的。两边都没排过时返回 0，由调用方按加入时间（早的在前）接着比。
   */
  static compareManualRank(a: string, b: string): number {
    const rankA = ShelfCaseArrangeStore.rank(a);
    const rankB = ShelfCaseArrangeStore.rank(b);
    if (rankA === rankB) return 0;
    if (rankA < 0) return 1;
    if (rankB < 0) return -1;
    return rankA - rankB;
  }

  sortBooks(books: Book[], mode: string = this.sortMode): Book[] {
    const sorted = [...books];
    sorted.sort((a: Book, b: Book) => {
      if (mode === 'manual') {
        return BookshelfPage.compareManualRank(ShelfCaseArrangeStore.pieceKeyOfBook(a.bookUrl),
          ShelfCaseArrangeStore.pieceKeyOfBook(b.bookUrl)) ||
          (ShelfCaseArrangeStore.hasOrder() ? this.getBookAddTime(a) - this.getBookAddTime(b) : 0) ||
          BookshelfSortHelper.compareRecentRead(a, b);
      }
      if (a.isPinned !== b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      if (mode === 'recentRead') {
        return BookshelfSortHelper.compareRecentRead(a, b);
      }
      if (mode === 'name') {
        return this.compareBookName(a, b);
      }
      if (mode === 'recentUpdate') {
        // 带更新角标的在前、按查到更新的时间排；其余（以及同一批查到更新的）按最近阅读排。
        return this.shelfUpdateSortTime(b) - this.shelfUpdateSortTime(a) ||
          BookshelfSortHelper.compareRecentRead(a, b) || this.compareBookName(a, b);
      }
      return this.getBookAddTime(b) - this.getBookAddTime(a);
    });
    return sorted;
  }

  compareBookName(a: Book, b: Book): number {
    const nameA = this.normalizeBookName(a.name);
    const nameB = this.normalizeBookName(b.name);
    const nameDiff = compareText(nameA, nameB, 'zh-Hans-CN-u-co-pinyin');
    if (nameDiff !== 0) {
      return nameDiff;
    }
    return this.getBookAddTime(b) - this.getBookAddTime(a);
  }

  normalizeBookName(name?: string): string {
    if (!name) {
      return '';
    }
    // 按书名排序时每次比较都要整理两边的书名，书多时同一个名字会被整理几十次。
    const cached = this.normalizedBookNames.get(name);
    if (cached !== undefined) return cached;
    const normalized = name
      .trim()
      .replace(/^[《〈「『“"'(\[【\s]+/g, '')
      .replace(/[》〉」』”"')\]】\s]+$/g, '');
    if (this.normalizedBookNames.size >= 4096) this.normalizedBookNames.clear();
    this.normalizedBookNames.set(name, normalized);
    return normalized;
  }

  shelfTileBookDisplayName(book: Book): string {
    const title = (book?.name || '').trim();
    if (title) {
      return title;
    }
    const bookUrl = (book?.bookUrl || '').trim();
    if (!bookUrl) {
      return '未知书名';
    }
    const candidate = bookUrl.split(/[/?#]/).filter((part: string) => part).pop() || '';
    if (!candidate) {
      return '未知书名';
    }
    const rawTitle = (() => {
      try {
        return decodeURIComponent(candidate);
      } catch (_error) {
        return candidate;
      }
    })();
    return rawTitle.replace(/\.[^./\\]*$/, '').trim() || '未知书名';
  }

  getBookAddTime(book: Book): number {
    return BookshelfSortHelper.getBookAddTime(book);
  }

  getBookReadTime(book: Book): number {
    return BookshelfSortHelper.getBookReadTime(book);
  }

  parseBookTime(value: string): number {
    return BookshelfSortHelper.parseBookTime(value);
  }

  getShelfProgressText(book: Book): string {
    if (!Book.hasStartedReading(book)) {
      return '未读';
    }
    if (!this.hasKnownReadProgressTotal(book)) return '进度未知';
    return book.getUnreadChapterNum() > 0 ? this.getReadProgressPercentText(book) :
      (this.getReadProgressValue(book) >= 100 ? '已读完' : '阅读中');
  }

  hasKnownReadProgressTotal(book: Book): boolean {
    return Number.isFinite(book.totalChapterNum) && book.totalChapterNum > 0 &&
      Number.isFinite(book.durChapterIndex) && book.durChapterIndex >= 0 &&
      book.durChapterIndex < book.totalChapterNum;
  }

  getReadProgressValue(book: Book): number {
    if (LocalBookService.isPdfBook(book)) {
      return Math.floor(PdfPagePosition.percent(book.durChapterIndex, book.totalChapterNum, book.hasStartedReading()) * 10) / 10;
    }
    if (!this.hasKnownReadProgressTotal(book)) {
      return 0;
    }
    if (!Book.hasStartedReading(book)) {
      return 0;
    }
    // 与 BookOrbit 书库同步进度的书按内容多少折算，和书库显示的一致。
    const contentPercent = BookContentProgress.percent(book);
    if (contentPercent >= 0) return Math.floor(contentPercent * 10) / 10;
    const chapterIndex = Math.min(Math.max(book.durChapterIndex, 0), book.totalChapterNum - 1);
    const progressChapterIndex = Number.parseInt(book.getVariable('readProgressChapterIndex'));
    const currentChapterPageCount = Number.parseInt(book.getVariable('readProgressPageCount'));
    // Unknown/mismatched pagination only proves that earlier chapters were passed.
    let currentChapterProgress = 0;
    if (progressChapterIndex === chapterIndex && Number.isFinite(currentChapterPageCount) &&
      currentChapterPageCount > 0 && Number.isFinite(book.durChapterPos)) {
      const currentPageNumber = Math.min(Math.max(book.durChapterPos + 1, 1), currentChapterPageCount);
      currentChapterProgress = currentPageNumber / currentChapterPageCount;
    }
    const readChapterCount = Math.min(chapterIndex + currentChapterProgress, book.totalChapterNum);
    return Math.floor(readChapterCount * 1000 / book.totalChapterNum) / 10;
  }

  getReadProgressPercentText(book: Book): string {
    if (!this.hasKnownReadProgressTotal(book)) return '进度未知';
    const progress = this.getReadProgressValue(book);
    if (progress <= 0) {
      return '已读0%';
    }
    if (progress >= 100) {
      return '已读100%';
    }
    return progress % 1 === 0 ? `已读${progress.toFixed(0)}%` : `已读${progress.toFixed(1)}%`;
  }

  getLastReadTimeText(book: Book): string {
    const readTime = this.getBookReadTime(book);
    if (readTime <= 0) {
      return '未读';
    }
    return this.formatShelfTime(readTime);
  }

  formatShelfTime(time: number): string {
    const date = new Date(time);
    if (Number.isNaN(date.getTime())) {
      return '未知';
    }
    const now = new Date();
    const dateStart = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
    const nowStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const dayDiff = Math.floor((nowStart - dateStart) / 86400000);
    const timeText = `${this.padTime(date.getHours())}:${this.padTime(date.getMinutes())}`;
    if (dayDiff === 0) {
      return `今天 ${timeText}`;
    }
    if (dayDiff === 1) {
      return `昨天 ${timeText}`;
    }
    if (date.getFullYear() === now.getFullYear()) {
      return `${date.getMonth() + 1}-${this.padTime(date.getDate())} ${timeText}`;
    }
    return `${date.getFullYear()}-${this.padTime(date.getMonth() + 1)}-${this.padTime(date.getDate())} ${timeText}`;
  }

  padTime(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  @Builder
  readProgressPanel(book: Book) {
    Column({ space: AppSpacing.XS }) {
      Text(this.getReadProgressInfoText(book))
        .fontSize(AppFontSize.CAPTION)
        // 行高固定，shelfProgressPanelHeight() 才能算出与封面一致的高度。
        .lineHeight(this.shelfSmallTextLineHeight())
        .fontColor(this.subTextColor())
        .width('100%')
        .textAlign(TextAlign.Start)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Progress({ value: this.getReadProgressValue(book), total: 100, type: ProgressType.Linear })
        .visibility(this.hasKnownReadProgressTotal(book) ? Visibility.Visible : Visibility.Hidden)
        .width('100%')
        .height(3)
        .color(this.readLineFill())
        .backgroundColor(this.readLineRest())
    }
    .width('100%')
  }

  @Builder
  looseReadProgressPanel(book: Book) {
    Column({ space: AppSpacing.XS }) {
      Progress({ value: this.getReadProgressValue(book), total: 100, type: ProgressType.Linear })
        .visibility(this.hasKnownReadProgressTotal(book) ? Visibility.Visible : Visibility.Hidden)
        .width('100%')
        .height(3)
        .color(this.readLineFill())
        .backgroundColor(this.readLineRest())

      Text(this.getReadProgressInfoText(book))
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
  }

  getReadProgressInfoText(book: Book): string {
    if (!Book.hasStartedReading(book)) {
      return '未读';
    }
    const parts: string[] = [this.getReadProgressPercentText(book)];
    if (this.bookshelfShowLastReadTime) {
      parts.push(this.getLastReadTimeText(book));
    }
    if (this.bookshelfShowLastReadChapter) {
      const chapterText = this.getReadChapterText(book);
      if (chapterText) {
        parts.push(chapterText);
      }
    }
    return parts.join(' · ');
  }

  getReadChapterText(book: Book): string {
    if (!Book.hasStartedReading(book)) {
      return '';
    }
    return this.shelfChapterTitle(book, book.durChapterTitle);
  }

  getLastReadChapterText(book: Book): string {
    if (LocalBookService.isPdfBook(book)) return book.hasStartedReading() ? `第 ${book.durChapterIndex + 1} 页` : '尚未阅读';
    if (!Book.hasStartedReading(book)) {
      return '尚未阅读';
    }
    const chapterNumber = book.durChapterIndex >= 0 ? book.durChapterIndex + 1 : -1;
    const chapterTitle = this.getReadChapterText(book);
    if (chapterNumber > 0 && chapterTitle) {
      return `第${chapterNumber}章 · ${chapterTitle}`;
    }
    if (chapterNumber > 0) {
      return `第${chapterNumber}章`;
    }
    return chapterTitle || '尚未记录章节';
  }

  getLastReadChapterNumberText(book: Book): string {
    if (LocalBookService.isPdfBook(book)) return book.hasStartedReading() ? `第 ${book.durChapterIndex + 1} 页` : '尚未阅读';
    if (!Book.hasStartedReading(book)) {
      return '尚未阅读';
    }
    return book.durChapterIndex >= 0 ? `第${book.durChapterIndex + 1}章` : '章节号未知';
  }

  getLastReadChapterNameText(book: Book): string {
    if (!Book.hasStartedReading(book)) {
      return '尚未记录章节';
    }
    const originalTitle = this.getReadChapterText(book).replace(/\s+/g, ' ').trim();
    if (!originalTitle) {
      return '章节名未知';
    }
    let title = originalTitle;
    const chineseChapterPrefix =
      /^第\s*[0-9０-９零〇○一二三四五六七八九十百千万亿两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*(?:章|回|节|話|话|集|篇|幕)\s*(?:[·•:：、.．\-—]+\s*)?/;
    const englishChapterPrefix =
      /^(?:chapter|chap\.?|ch\.?)\s*[0-9０-９]+\s*(?:[·•:：、.．\-—]+\s*)?/i;
    // Some sources return duplicated prefixes such as “第233章 第233章 寒山奇石”.
    // Strip at most a few leading ordinals while preserving the stored chapter title itself.
    for (let index = 0; index < 3; index++) {
      const stripped = title.replace(chineseChapterPrefix, '').replace(englishChapterPrefix, '').trim();
      if (stripped === title) break;
      title = stripped;
      if (!title) break;
    }
    return title || '章节名未知';
  }

  getLastReadPagePreviewText(book: Book): string {
    const text = book.getVariable('lastReadPageText').trim();
    return text || '再次阅读后，将在这里显示上次阅读页的正文内容。';
  }

  getLastReadPageNumberText(book: Book): string {
    if (LocalBookService.isPdfBook(book)) return `${book.durChapterIndex + 1}/${book.totalChapterNum}`;
    const pageCount = Number.parseInt(book.getVariable('readProgressPageCount'));
    const pageNumber = Math.max(1, book.durChapterPos + 1);
    return pageCount > 0 ? `${Math.min(pageNumber, pageCount)}/${pageCount}` : `${pageNumber}`;
  }

  getLastReadLeafContentMode(book: Book): string {
    if (this.bookshelfLastReadLeafMode === 'bookInfo' || this.bookshelfLastReadLeafMode === 'contentPreview') {
      return this.bookshelfLastReadLeafMode;
    }
    // 有声与视频没有可预览的正文。
    if (BookTypeSupport.isAudio(book) || BookTypeSupport.isVideo(book) || LocalBookService.isPdfBook(book)) {
      return 'bookInfo';
    }
    if (this.isShelfComicBook(book) && this.getLastReadPageImage(book)) {
      return 'comicPreview';
    }
    return 'contentPreview';
  }

  /** “大”置顶卡片进度条上的那行：读到 / 听到 / 看到哪一章；还没开始、或没记下章节时照原样显示状态，不加前缀。 */
  shelfLatestCardChapterText(book: Book): string {
    const title = this.getReadChapterText(book);
    if (!title && (!Book.hasStartedReading(book) || book.durChapterIndex < 0)) return this.getLastReadChapterText(book);
    const action = BookTypeSupport.isAudio(book) ? '听到' :
      BookTypeSupport.isVideo(book) || this.isShelfComicBook(book) ? '看到' : '读到';
    return `${action} ${title || this.getLastReadChapterText(book)}`;
  }

  /** 陪伴布局继续卡片上的动作文案按书的类型区分：有声书是听、视频是观看、漫画是翻看、其余是读。 */
  shelfContinueActionText(book: Book): string {
    if (BookTypeSupport.isAudio(book)) return '继续收听';
    if (BookTypeSupport.isVideo(book)) return '继续观看';
    if (this.isShelfComicBook(book)) return '继续翻看';
    return '继续阅读';
  }

  isShelfComicBook(book: Book): boolean {
    if (book.origin === 'local') {
      return BookTypeSupport.isImage(book);
    }
    return BookTypeSupport.isImage(book) || book.getVariable('readerComicManualMode') === 'comic' ||
      book.getVariable('readerComicAutoDetected') === '1' || book.getVariable('readerComicMode') === '1';
  }

  getLastReadPageImage(book: Book): string {
    const source = book.getVariable('lastReadPageImage').trim();
    if (!source || /^(?:https?:|data:|file:)/i.test(source)) {
      return source;
    }
    try {
      return fileUri.getUriFromPath(source);
    } catch (_) {
      return source;
    }
  }

  @Builder
  shelfLastReadLeaf(book: Book) {
    if (this.getLastReadLeafContentMode(book) === 'bookInfo') {
      this.shelfLastReadBookInfo(book)
    } else if (this.getLastReadLeafContentMode(book) === 'comicPreview') {
      Image(this.getLastReadPageImage(book))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
        .draggable(false)
    } else {
      Text(this.getLastReadPagePreviewText(book))
        .width('100%')
        .layoutWeight(1)
        .fontSize(4.8)
        .lineHeight(7.5)
        .fontColor(this.shelfTilePageTextColor())
        .textAlign(TextAlign.JUSTIFY)
        .wordBreak(WordBreak.BREAK_WORD)
        .maxLines(16)
        .textOverflow({ overflow: TextOverflow.Clip })
        .margin({ top: AppSpacing.XS })

      Text(this.getLastReadPageNumberText(book))
        .width('100%')
        .fontSize(5)
        .fontColor(this.shelfTilePageSubTextColor())
        .textAlign(TextAlign.End)
    }
  }

  @Builder
  shelfLastReadBookInfo(book: Book) {
    Column() {
      Text(this.shelfTileBookDisplayName(book))
        .width('100%')
        .fontSize(AppFontSize.MICRO)
        .lineHeight(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.shelfTilePageTextColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text((book.author || '').trim() || '作者未知')
        .width('100%')
        .fontSize(7)
        .lineHeight(10)
        .fontColor(this.shelfTilePageSubTextColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 5 })

      Blank()
        .layoutWeight(1)

      Text(this.getLastReadChapterNumberText(book))
        .width('100%')
        .fontSize(8)
        .lineHeight(11)
        .fontColor(this.shelfTilePageTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text(this.getLastReadChapterNameText(book))
        .width('100%')
        .fontSize(8)
        .lineHeight(11)
        .fontColor(this.shelfTilePageTextColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 1 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  shelfTilePageColor(): string {
    return this.appDarkMode ? '#242321' : '#F8F4E9';
  }

  shelfTilePageTextColor(): string {
    return this.appDarkMode ? '#D8D3C8' : '#3E3A33';
  }

  shelfTilePageSubTextColor(): string {
    return this.appDarkMode ? '#8F8A82' : '#8A8378';
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  shelfSurfaceColor(): string {
    return this.shelfCustomBackdropLook() ? '#00000000' :
      ThemeRuntime.homeSurfaceColor(this.appDarkMode, this.bookshelfLayoutMode);
  }

  /**
   * 书架页（含分组页）当前有没有背景图：书架设置里的自定义背景，或主题背景（主题可以按书架布局单独配图，
   * 所以要带上当前布局问）。
   */
  shelfHasThemeBackdrop(): boolean {
    return !!this.shelfCustomBackdropLook() || ThemeRuntime.hasHomeBackdrop(this.appDarkMode, this.bookshelfLayoutMode);
  }

  /**
   * 书架设置里的自定义背景，或主题包设了全屏的书架背景（见 ShelfBackdropStore.resolve）；
   * 读 shelfBackdropRevision、themeRevision 让设置或主题改动后跟着刷新。
   */
  shelfCustomBackdropLook(): ShelfBackdropLook | null {
    if (this.shelfBackdropRevision < 0 || this.themeRevision < 0) return null;
    return ShelfBackdropStore.resolve(this.appDarkMode, this.bookshelfLayoutMode);
  }

  /** 自定义背景铺满全屏时，直接压在图上的书名加一圈页面底色的光晕，免得被画面吃掉。 */
  shelfTextHalo(): ShadowOptions {
    const look = this.shelfCustomBackdropLook();
    // 纯色背景上书名本来就清楚，不用光晕。
    if (!look || look.display !== ShelfBackdropStore.DISPLAY_FULL || !look.image) {
      return { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 };
    }
    return { radius: 6, color: HexColor.withOpacity(this.pageColor(), 0.95), offsetX: 0, offsetY: 0 };
  }

  /** 紧凑、宽松布局的卡片：自定义背景全屏时稍微透一点，看得到背景。 */
  shelfListCardColor(): string {
    const look = this.shelfCustomBackdropLook();
    if (look && look.display === ShelfBackdropStore.DISPLAY_FULL) {
      return HexColor.withOpacity(this.glassCardColor(), 0.86);
    }
    return this.glassCardColor();
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  inputColor(): string {
    return ThemeRuntime.inputColor(this.appDarkMode);
  }

  glassCardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  glassBorderColor(): string {
    return this.appDarkMode ? '#262A31' : '#FFFFFF';
  }

  glassShadowColor(): string {
    return '#00000000';
  }

  sourceTagBackgroundColor(): string {
    return this.selectedSoftBackgroundColor();
  }

  sourceTagTextColor(): string {
    return this.appDarkMode ? '#8A8F98' : this.accentColor();
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  secondaryTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  /** 封面下阅读进度细条的已读色：主题进度条给了就用（可渐变），否则跟强调色。 */
  readLineFill(): ResourceColor | LinearGradient {
    return this.themeRevision >= 0 ? ThemeProgressBar.lineFill(this.appDarkMode, this.accentColor()) : this.accentColor();
  }

  readLineRest(): ResourceColor {
    return ThemeProgressBar.lineRest(this.appDarkMode, this.appDarkMode ? '#2D3138' : '#E8EAED');
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
  }
}
