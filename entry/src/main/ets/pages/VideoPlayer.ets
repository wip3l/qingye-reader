import { common } from '@kit.AbilityKit';
import { router, window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { Book, BookChapter, BookSource } from '@legado/sourceengine';
import { AppCookies } from '../platform/Cookies';
import { AppDatabase } from '../model/data/AppDatabase';
import { ReadBookEngine } from '../core/book/ReadBookEngine';
import { WebBookService } from '../core/book/WebBookService';
import { HdsFeedback } from '../utils/HdsFeedback';
import { HomeRoute } from '../utils/HomeRoute';
import { RecentReadShortcut } from '../utils/RecentReadShortcut';
import { ReaderHaptics } from '../utils/ReaderHaptics';
import { ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { syncSystemBars } from '../utils/SystemBars';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { BookCatalogRefresh, BookCatalogRefreshResult } from '../core/book/BookCatalogRefresh';
import { ImmersiveBackButton } from '../components/ImmersiveBackButton';
import { ReaderProgressCheckpoint } from '../utils/ReaderProgressCheckpoint';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ProgressSliderDefaults, ProgressSliderModifier, ThemeProgressBar } from '../theme/ThemeProgressBar';
import { VideoPlaybackSource, VideoPlaybackSupport, VideoPlaylistMode } from '../core/book/VideoPlaybackSupport';
import { VideoAvSession, VideoAvSessionListener } from '../utils/VideoAvSession';
import { MixedVideoChapter } from '../core/book/MixedVideoChapter';
import { MixedVideoProgress } from '../utils/MixedVideoProgress';
import { VideoListenSession, VideoListenSnapshot } from '../utils/VideoListenSession';
import { BookCover } from '../components/book/BookCover';
import { AudioOfflineStore } from '../core/book/AudioOfflineStore';
import { VideoPlayerSettingsStore } from '../utils/VideoPlayerSettingsStore';
import { VideoEpisodeCache } from '../utils/VideoEpisodeCache';
import { ReaderMaterialPanel } from '../components/reader/ReaderFloatingMaterialBar';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { PopupMenuAction } from '../components/common/PopupMenuAction';

/** 每次尝试创建独立实例，让旧组件回调携带旧编号。 */
class VideoNativeAttempt {
  id: number;
  url: string;
  // 列表里的稳定标识：提前准备的下一集换成当前集时 id 会改，key 不变，画面组件和它的 Surface 才不会被重建。
  key: number;
  controller: VideoController = new VideoController();
  // 书源给了请求头时改用 AVPlayer 播到 XComponent 上；没有请求头仍用 Video 组件。
  session: VideoAvSession | null = null;
  surface: XComponentController | null = null;
  /** 已经换下去还在回调，被强行停掉过（只停一次、只记一次日志）。 */
  silenced: boolean = false;
  constructor(id: number, url: string, key: number) { this.id = id; this.url = url; this.key = key; }
}

/**
 * 提前准备的下一集。先在后台取好播放地址；“缓冲开头”时再开一个 AVPlayer 准备好（画到垫在下面、
 * 看不见的 Surface 上），切过去时直接换上来；“缓冲整集”先把整集下载到本机（VideoEpisodeCache），
 * 下好后垫底的播放器从本机文件准备。
 */
class VideoEpisodePrefetch {
  index: number;
  chapterUrl: string;
  service: WebBookService | null = null;
  timerId: number = -1;
  result: VideoPlaybackSource | null = null;
  fetchedAt: number = 0;
  // 取地址失败、或准备好的播放器出错：这一集不再提前准备，切过去时照常现取。
  failed: boolean = false;
  attempt: VideoNativeAttempt | null = null;
  bufferTried: boolean = false;
  /** 提前准备的播放器已就绪时报的时长（秒）；还没就绪为 -1。 */
  preparedSec: number = -1;
  videoWidth: number = 0;
  videoHeight: number = 0;
  // 缓冲整集：downloadSerial 变了就让进行中的下载停下；localPath 是下好的本机文件。
  downloadTried: boolean = false;
  downloading: boolean = false;
  downloadFailed: boolean = false;
  downloadSerial: number = 0;
  localPath: string = '';
  received: number = 0;
  total: number = 0;
  fraction: number = -1;
  // 网络是否允许缓冲，几秒查一次（进度回调很密，每次都查系统网络太费）。
  netAllowed: boolean = false;
  netCheckedAt: number = 0;
  constructor(index: number, chapterUrl: string) { this.index = index; this.chapterUrl = chapterUrl; }
}

class VideoWebAttempt {
  id: number;
  url: string;
  controller: webview.WebviewController = new webview.WebviewController();
  attached: boolean = false;
  constructor(id: number, url: string) { this.id = id; this.url = url; }
}

interface VideoPlayerParams {
  bookUrl?: string;
  chapterIndex?: string;
  shelfBookOpening?: string;
  shortcutReplace?: string;
  shortcutDirect?: string;
}

/** 选集列表的数据源：集数可能上千，用懒加载避免一次创建全部条目。 */
class EpisodeDataSource implements IDataSource {
  private titles: string[] = [];
  private listeners: DataChangeListener[] = [];

  replace(titles: string[]): void {
    this.titles = titles;
    for (const listener of this.listeners) listener.onDataReloaded();
  }

  totalCount(): number {
    return this.titles.length;
  }

  getData(index: number): string {
    return this.titles[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }
}

const SPEEDS: number[] = [0.75, 1, 1.25, 1.5, 1.75, 2];
// Video 组件的 currentProgressRate 只接受这几档，别的值不生效；选了 1.5× 就改用 AVPlayer 播。
const VIDEO_COMPONENT_SPEEDS: number[] = [0.75, 1, 1.25, 1.75, 2];
const SLEEP_TIMER_MINUTES: number[] = [15, 30, 45, 60, 90];
// 播放器面板浮在视频上，始终用深色沉浸光感，不跟随应用日夜；文字固定白色，免得自定义主题色在深色玻璃上看不清。
const PANEL_TEXT: string = '#FFFFFF';
const PANEL_SUB_TEXT: string = '#B3FFFFFF';
const PANEL_SELECTED: string = '#24FFFFFF';
/** 没有系统材质（API 26 以下）时的实色底。 */
const PANEL_FALLBACK: string = '#26282D';
const PANEL_RADIUS: number = 28;
const LAST_EPISODE_TEXT: string = '已播完最后一集';
const EPISODE_NOTE_MS: number = 2500;
const OPTIONS_HEADER_HEIGHT: number = 44;

/** 听视频时倍速可以随意调；回到画面时取最接近的一档。 */
function nearestSpeed(value: number): number {
  let best = 1;
  for (const speed of SPEEDS) {
    if (Math.abs(speed - value) < Math.abs(best - value)) best = speed;
  }
  return best;
}
const CONTROLS_HIDE_DELAY_MS: number = 4000;
// 长按画面临时加速：按住 0.4 秒起效，松手恢复所选速度，不落库。
// 一般升到 2×；按住往上滑超过 40vp 升到 3×，滑回来回到 2×。原本已选 2× 时直接用 3×。
// 3× 只有 AVPlayer 支持，系统 Video 组件最高 2×，那条路径上不会升到 3×。
const BOOST_PRESS_MS: number = 400;
const BOOST_SPEED: number = 2;
const BOOST_SPEED_HIGH: number = 3;
const BOOST_SLIDE_UP_VP: number = 40;
const DISPLAY_MODES: string[] = ['contain', 'none', 'cover', 'fill'];
// 网络流还没报过进度时，恢复跳转最多等这么久，再改用关键帧跳转重试。
const RESUME_WAIT_MS: number = 15000;
// 该推进却一直不动：先提示缓冲，再重新取地址从原位置接着播，同一集最多自动重来两次。
const STALL_HINT_MS: number = 8000;
const STALL_RELOAD_MS: number = 25000;
const MAX_STALL_RELOADS: number = 2;
// 暂停超过这么久再继续，带时效的播放地址多半已过期，直接重新取地址。
const PAUSE_REFRESH_MS: number = 10 * 60 * 1000;
// 播放出错后自动重来的等待时间，条数即同一集最多自动重来几次。网络流频繁拖动时，
// 源站可能短时间拒绝新连接：立刻重来往往再撞一次，隔一会儿再连才接得上。
const ERROR_RETRY_DELAYS_MS: number[] = [1000, 2500, 5000];
// 提前准备下一集：本集播过一半且剩不到 5 分钟时先取下一集的播放地址（url 档，长剧不会过早取到快过期的地址）；
// buffer 档再在剩 30 秒内把下一集开头缓冲好。取到的地址超过 10 分钟没用上就作废，和暂停后重取地址一个口径。
// full 档播过一半就取地址并把下一集整集下载到本机，下好后同样在剩 30 秒内从本机文件准备好；
// 书源接管播放列表的、下载失败的，退回 buffer 档的做法。
const PREFETCH_MODES: string[] = ['url', 'buffer', 'full', 'off'];
// 面板里的三行：“提前缓冲”一行管 buffer、full 两档，选中后下面再分“开头 | 整集”。
const PREFETCH_GROUPS: string[] = ['url', 'buffer', 'off'];
const PREFETCH_URL_LEAD_SEC: number = 300;
const PREFETCH_BUFFER_LEAD_SEC: number = 30;
const PREFETCH_RESOLVE_TIMEOUT_MS: number = 30000;

// 视频画面上的中性控件；图标保持高对比度，点击区域不少于 44vp。
@Extend(Button)
function playerIconButton() {
  .width(44)
  .height(44)
  .padding(0)
  .borderRadius(22)
  .backgroundColor(Color.Transparent)
}

/**
 * 视频类书籍（短剧等）的播放页：全屏播放，页内切换集数。
 * 播放地址由书源的 content.video 给出，每集单独取；快播完时提前取好下一集（见 VideoEpisodePrefetch），
 * 带时效的地址放久了不用。
 */
@Entry
@Component
struct VideoPlayerPage {
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('launchShortcutNonce') @Watch('openPendingShortcut') launchShortcutNonce: number = 0;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageLink('videoDisplayMode') displayMode: string = 'contain';
  @StorageLink('videoPrefetchMode') prefetchMode: string = 'buffer';
  @StorageLink('videoPrefetchWifiOnly') prefetchWifiOnly: boolean = true;
  /** 已提前取好地址的那一集，选集面板据此标“已就绪”；没有为 -1。 */
  @State prefetchReadyIndex: number = -1;
  // 连播与预加载面板底部的下一集状态；prefetchProgress 小于 0 时不画进度条。
  @State prefetchStatus: string = '';
  @State prefetchSizeText: string = '';
  @State prefetchProgress: number = -1;
  /** 提前准备的下一集播放器（垫在当前画面下面、不显示）的 key；没有为 -1。 */
  @State warmKey: number = -1;
  @State bookName: string = '';
  @State episodeTitle: string = '';
  @State episodeIndex: number = 0;
  @State episodeCount: number = 0;
  @State videoUrl: string = '';
  @State statusText: string = '正在加载...';
  @State @Watch('syncKeepScreenOn') isPlaying: boolean = false;
  @State positionSec: number = 0;
  @State durationSec: number = 0;
  @State speed: number = 1;
  // 长按临时倍速，0 表示没在加速；播放器实际速度见 effectiveSpeed()。
  @State boostSpeed: number = 0;
  @State boostPulse: number = 0;
  @State @Watch('syncStatusBar') showControls: boolean = true;
  @State showEpisodes: boolean = false;
  @State episodesRefreshing: boolean = false;
  /** 选集刷新状态，显示在集数的位置；为空时显示“共 N 集”。 */
  @State episodeNote: string = '';
  @State episodeNoteColor: string = '';
  private episodeNoteTimer: number = -1;
  @State showDisplayModes: boolean = false;
  @State playerOptionsMode: string = 'display';
  /** 播放器设置浮卡里可滚动内容的实测高度；材质面板要明确的高，量到之前按条目数估。 */
  @State optionsContentHeight: number = 0;
  @State optionsMeasuredMode: string = '';
  @State showListenTimerMenu: boolean = false;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @State viewportWidth: number = 360;
  @State viewportHeight: number = 640;
  @State bottomBarHeight: number = 140;
  @State autoNext: boolean = true;
  @State @Watch('onLandscapeChanged') landscape: boolean = false;
  @State seeking: boolean = false;
  @State nativeAttempts: VideoNativeAttempt[] = [];
  @State webAttempts: VideoWebAttempt[] = [];
  @State @Watch('onPlayModeChange') webMode: boolean = false;
  @State @Watch('syncStatusBar') webFullscreen: boolean = false;
  @State webStatus: string = '';
  @State videoPageUrl: string = '';
  /** 当前这集由书源接管播放列表请求（content.playlist）；没有时为 null。 */
  private videoPlaylist: VideoPlaylistMode | null = null;
  /** 整集没下成的那一集（章节地址），见 startPrefetch。 */
  private downloadFailedUrl: string = '';
  /** Video 组件播不下去（直播、反复读流出错）后改用 AVPlayer 的那一集；换到别的集时清掉。 */
  private avEpisode: number = -1;
  @State @Watch('syncKeepScreenOn') playbackFailed: boolean = false;
  @State @Watch('syncKeepScreenOn') playbackReady: boolean = false;
  @State resumeNotice: string = '';
  @State resumeSeekPending: boolean = false;
  @State resumeFailedSec: number = -1;
  @State avVideoWidth: number = 0;
  @State avVideoHeight: number = 0;
  // 熄屏听视频：画面换成封面和控件，声音交给 VideoListenSession，锁屏或离开本页都继续。
  // 下面这些都是共享播放会话发布的状态，听视频时就是这部剧的。
  @State @Watch('onPlayModeChange') listening: boolean = false;
  @StorageProp('videoListenBookUrl') @Watch('onListenBookChanged') listenBookUrl: string = '';
  @StorageProp('videoListenEpisodeIndex') @Watch('onListenEpisodeChanged') listenEpisodeIndex: number = -1;
  @StorageProp('globalTtsPaused') listenPaused: boolean = false;
  @StorageProp('globalTtsBusy') listenBusy: boolean = false;
  @StorageProp('globalTtsStatusText') listenStatus: string = '';
  @StorageProp('globalTtsAudioPositionMs') @Watch('onListenPositionChanged') listenPositionMs: number = 0;
  @StorageProp('globalTtsAudioDurationMs') listenDurationMs: number = 0;
  @StorageProp('globalTtsSpeed') listenSpeed: number = 1;
  @StorageProp('globalTtsTimerMinutes') listenTimerMinutes: number = 0;
  @StorageProp('globalTtsTimerRemainingSeconds') listenTimerRemaining: number = 0;
  @State listenSeekSec: number = -1;
  private controller: VideoController = new VideoController();
  private fullScreenHandler: FullScreenExitHandler | null = null;
  /** 当前已交给窗口的状态栏显隐；null 表示还没设置过（刚进页面或回到前台）。 */
  private statusBarShown: boolean | null = null;
  /** 监听避让区的窗口：状态栏被别处放出来时收回（见 onSystemAvoidAreaChange）。 */
  private avoidAreaWindow: window.Window | null = null;
  private statusBarReassertAt: number = 0;
  private readonly systemAvoidAreaChanged = (options: window.AvoidAreaOptions): void => {
    this.onSystemAvoidAreaChange(options);
  };
  private activeAttemptId: number = 0;
  private attemptKeySeq: number = 0;
  private prefetch: VideoEpisodePrefetch | null = null;
  // 正在播的这一集来自整集缓存时的本机文件；换集或离开时删掉。
  private playingLocalPath: string = '';
  // 从别的档点回“提前缓冲”时用上次选的开头或整集（只记在本次播放页里，默认开头）。
  private lastBufferMode: string = 'buffer';
  private prefetchStatusAt: number = 0;
  private contentService: WebBookService | null = null;
  private resolveTimerId: number = -1;
  private seekTimerId: number = -1;
  private lastNativePositionSec: number = -1;
  /** 上次记作“有进度”时的位置，卡顿看门狗用。 */
  private progressMarkSec: number = -1;
  /**
   * 页面记着“没在播”时，播放器实际进度的参照点（位置与时刻）。进度照常往前走就说明开播回调丢了或暂停没生效：
   * 页面可见就按在播处理（按钮、常亮、看门狗跟上），不可见就再暂停一次。
   */
  private unreportedRefSec: number = -1;
  private unreportedRefAt: number = 0;
  // 合并连续点按的目标，同一时刻只向播放器提交一次 seek，避免旧回调覆盖新目标。
  private pendingSeekSec: number = -1;
  private issuedSeekSec: number = -1;
  // 网络流上精确跳转可能很慢，恢复进度时第二次改用关键帧跳转，确认时的容差相应放宽。
  private seekAccurate: boolean = true;
  private resumeTargetSec: number = -1;
  private resumeSeekRetried: boolean = false;
  private resumeWaitStartedAt: number = 0;
  // 播放器重新准备时用户处于暂停：记下位置，等按播放时再跳过去。
  private deferredResumeSec: number = -1;
  private stallTimerId: number = -1;
  private lastProgressAt: number = 0;
  private stallReloads: number = 0;
  // 自动恢复（出错重试、卡住重载）时的位置；从这里稳定往后播满 30 秒，才把本集的自动恢复额度还回去。
  private recoveryFromSec: number = -1;
  private stallHintShown: boolean = false;
  private playIntent: boolean = false;
  private pausedAt: number = 0;
  private episodeScroller: Scroller = new Scroller();
  private episodeData: EpisodeDataSource = new EpisodeDataSource();
  private book: Book | null = null;
  private source: BookSource | null = null;
  private chapters: BookChapter[] = [];
  // 图文书里的视频章：选集只列视频章，进度记在 MixedVideoProgress，不改书的阅读进度，也不重开阅读引擎。
  private mixed: boolean = false;
  private loadSerial: number = 0;
  private hideTimerId: number = -1;
  private boostPulseTimerId: number = -1;
  private boostTouchStartY: number = -1;
  private resumeSec: number = 0;
  /** 本集已自动重来的次数；恢复后稳定播满 30 秒、换集或手动重试时清零。 */
  private errorRetries: number = 0;
  private errorRetryTimerId: number = -1;
  private lastSavedSec: number = -1;
  /** 上次刷新阅读时间时的集数与秒数：没换集、没播动（打开就退、加载失败）就不刷新，书架“最近阅读”不挪位。 */
  private progressStampIndex: number = -1;
  private progressStampPos: number = -1;
  private playerPageVisible: boolean = false;
  private keepScreenOnApplied: boolean = false;
  private keepScreenOnSerial: number = 0;
  private orientationSerial: number = 0;
  private manualLandscapeRequested: boolean = false;
  // 从书架带开书动画进来时，书架那层“正在打开书籍”要等这里通知才会收起，否则返回后一直转圈。
  private openedWithShelfAnimation: boolean = false;
  /** 由桌面卡片等入口换掉了原来的页面，下面可能没有首页，返回时要回到首页。 */
  private shortcutReplacedPage: boolean = false;
  /** 从桌面卡片进来、系统正在播打开应用的动画：进场不播转场。 */
  private shortcutEnteredDirectly: boolean = false;
  private openedBookUrl: string = '';
  // 当前这一集的书源请求头，转为听视频时一起交过去。
  private videoHeaders: Record<string, string> = {};
  // 听视频时最近报到的位置；会话被别处停掉后，按这里接着看。
  private lastListenSec: number = 0;
  // 正在从听视频切回画面，这期间会话停止的通知不当成被别处停掉。
  private resumingWatch: boolean = false;

  aboutToAppear(): void {
    if (DISPLAY_MODES.indexOf(this.displayMode) < 0) this.displayMode = 'contain';
    if (PREFETCH_MODES.indexOf(this.prefetchMode) < 0) this.prefetchMode = 'buffer';
    // 上次没删掉的整集缓存（闪退、被杀）。
    VideoEpisodeCache.clearAll();
    const params = router.getParams() as VideoPlayerParams;
    const bookUrl = params && params.bookUrl ? params.bookUrl : '';
    const requestedIndex = params && params.chapterIndex !== undefined && params.chapterIndex !== '' ?
      Number(params.chapterIndex) : -1;
    this.openedWithShelfAnimation = !!params && params.shelfBookOpening === 'true';
    this.shortcutReplacedPage = !!params && params.shortcutReplace === 'true';
    this.shortcutEnteredDirectly = !!params && params.shortcutDirect === 'true';
    this.openedBookUrl = bookUrl;
    // 视频出声前先让朗读/听书暂停，离开播放页时再接着播；等视频开播后再停就晚了，见 suspendForOtherAudio。
    // 正在听的就是这部剧时不暂停：加载完由 takeOverListening 接过位置，声音一直放到画面接上。
    if (!VideoListenSession.get().isListening(bookUrl)) {
      ReaderTtsFloatingSession.suspendForOtherAudio().catch((error: Error) => {
        console.warn('[VideoPlayer] pause tts failed:', error.message);
      });
    }
    this.loadBook(bookUrl, requestedIndex);
  }

  aboutToDisappear(): void {
    if (this.listening) {
      VideoListenSession.get().setHost(null);
      if (this.book && VideoListenSession.get().isListening(this.book.bookUrl)) {
        HdsFeedback.showToast('声音继续在后台播放');
      }
    }
    this.playerPageVisible = false;
    this.orientationSerial++;
    this.loadSerial++;
    this.cancelResolve();
    this.clearHideTimer();
    this.clearEpisodeNoteTimer();
    this.endBoost();
    this.saveProgress(true);
    this.dropPrefetch();
    this.stopPlayback();
    this.releaseLocalEpisode();
    ReaderTtsFloatingSession.resumeAfterOtherAudio();
    this.syncKeepScreenOn();
    this.unwatchAvoidArea();
    this.leaveImmersive();
    this.requestShelfCloseAnimation();
  }

  onPageShow(): void {
    this.playerPageVisible = true;
    this.enterImmersive();
    this.syncKeepScreenOn();
    this.applyPreferredOrientation(window.Orientation.AUTO_ROTATION_RESTRICTED);
    for (const attempt of this.webAttempts) {
      if (attempt.attached) {
        try { attempt.controller.onActive(); } catch (_) {}
      }
    }
    this.openPendingShortcut();
  }

  /** 停在播放页时点了桌面卡片：就是这部剧便留在原处，是别的书就换过去（进度和播放在离开时收尾）。 */
  openPendingShortcut(): void {
    if (!this.playerPageVisible || !RecentReadShortcut.isPending()) return;
    if (RecentReadShortcut.takeIfOpen([this.openedBookUrl, this.book ? this.book.bookUrl : ''])) return;
    RecentReadShortcut.openPending(true).catch((error: Error): void => {
      console.error('[VideoPlayer] open shortcut failed:', error.message);
    });
  }

  pageTransition() {
    if (this.shortcutEnteredDirectly) {
      PageTransitionEnter({ type: RouteType.Push, duration: 0 })
    }
  }

  onPageHide(): void {
    this.showDisplayModes = false;
    this.playerPageVisible = false;
    this.unwatchAvoidArea();
    this.orientationSerial++;
    // 切后台时 Video 不一定回调 onPause，这里也记下暂停时刻，回来久了再播会先重取地址。
    if (this.currentAttempt() && this.pausedAt <= 0) this.pausedAt = Date.now();
    this.playIntent = false;
    this.endBoost();
    try { this.nativePause(); } catch (_) {}
    this.pauseWeb();
    this.clearHideTimer();
    this.saveProgress(true);
    // 返回上一页时，上一页的 onPageShow 在这里之后、本页 aboutToDisappear 之前；在这里交还常亮，
    // 才不会把阅读页按亮屏时间设置刚开启的常亮又关掉。
    this.syncKeepScreenOn();
  }

  onBackPress(): boolean {
    if (this.exitWebFullscreen()) return true;
    if (this.showDisplayModes) {
      this.closeDisplayModes();
      return true;
    }
    if (this.showEpisodes) {
      this.showEpisodes = false;
      return true;
    }
    if (this.webMode) {
      const attempt = this.webAttempts[0];
      try {
        if (attempt && attempt.attached && attempt.controller.accessBackward()) {
          attempt.controller.backward();
          return true;
        }
      } catch (_) {}
    }
    if (this.manualLandscapeRequested) {
      this.setLandscape(false);
      return true;
    }
    this.requestShelfCloseAnimation();
    if (this.shortcutReplacedPage) {
      const appRouter = this.getUIContext().getRouter();
      HomeRoute.replaceWithHome(appRouter).catch((): void => { appRouter.back(); });
      return true;
    }
    return false;
  }

  private requestShelfCloseAnimation(): void {
    if (!this.openedWithShelfAnimation) {
      return;
    }
    this.openedWithShelfAnimation = false;
    AppStorage.setOrCreate('shelfBookCloseAnimationUrl', this.openedBookUrl);
    AppStorage.setOrCreate('shelfBookCloseAnimationNonce', Date.now());
  }

  private enterImmersive(): void {
    window.getLastWindow(getContext(this)).then((mainWindow: window.Window): void => {
      if (!this.playerPageVisible) return;
      mainWindow.setWindowLayoutFullScreen(true);
      this.statusBarShown = null;
      this.applyStatusBar(mainWindow);
      this.watchAvoidArea(mainWindow);
    }).catch((error: Error): void => {
      console.warn('[VideoPlayer] enter immersive failed:', error.message);
    });
  }

  private watchAvoidArea(mainWindow: window.Window): void {
    if (this.avoidAreaWindow === mainWindow) return;
    this.unwatchAvoidArea();
    try {
      mainWindow.on('avoidAreaChange', this.systemAvoidAreaChanged);
      this.avoidAreaWindow = mainWindow;
    } catch (error) {
      console.warn('[VideoPlayer] watch avoid area failed:', (error as Error).message);
    }
  }

  private unwatchAvoidArea(): void {
    if (!this.avoidAreaWindow) return;
    try {
      this.avoidAreaWindow.off('avoidAreaChange', this.systemAvoidAreaChanged);
    } catch (_) {}
    this.avoidAreaWindow = null;
  }

  /**
   * 本页该收起状态栏时它却出现了（避让区顶上多出一块）：被盖住的页面换配色时重设系统栏、转屏后系统放出状态栏等，
   * 都会绕过本页记的 statusBarShown。这里收回去；半秒内只收一次，系统坚持显示时不会来回打架。
   */
  private onSystemAvoidAreaChange(options: window.AvoidAreaOptions): void {
    if (options.type !== window.AvoidAreaType.TYPE_SYSTEM) return;
    if (!this.playerPageVisible || this.wantStatusBar() || options.area.topRect.height <= 0) return;
    const now = Date.now();
    if (now - this.statusBarReassertAt < 500) return;
    this.statusBarReassertAt = now;
    this.statusBarShown = null;
    this.syncStatusBar();
  }

  /** 横竖屏切换后重新下发一次显隐，不靠记下的状态（转屏时系统可能把状态栏放出来）。 */
  private onLandscapeChanged(): void {
    this.statusBarShown = null;
    this.syncStatusBar();
  }

  /**
   * 竖屏时状态栏跟控件一起出现、一起收起（听视频和网页播放一直显示）；横屏顶栏没给状态栏留位置，始终收起。
   * 导航条始终收起。顶栏的留白按“忽略可见性”的状态栏高度算，显隐时画面不跳。
   */
  private wantStatusBar(): boolean {
    if (this.landscape) return false;
    if (this.webMode) return !this.webFullscreen;
    return this.listening || this.showControls;
  }

  private syncStatusBar(): void {
    if (!this.playerPageVisible || this.wantStatusBar() === this.statusBarShown) return;
    window.getLastWindow(getContext(this)).then((mainWindow: window.Window): void => {
      this.applyStatusBar(mainWindow);
    }).catch((error: Error): void => {
      console.warn('[VideoPlayer] sync status bar failed:', error.message);
    });
  }

  private applyStatusBar(mainWindow: window.Window): void {
    if (!this.playerPageVisible) return;
    const show = this.wantStatusBar();
    if (show === this.statusBarShown) return;
    this.statusBarShown = show;
    mainWindow.setWindowSystemBarEnable(show ? ['status'] : []).catch((error: Error): void => {
      console.warn('[VideoPlayer] toggle status bar failed:', error.message);
    });
    if (show) {
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        isStatusBarLightIcon: true,
        statusBarContentColor: '#FFFFFF'
      }).catch((error: Error): void => {
        console.warn('[VideoPlayer] status bar color failed:', error.message);
      });
    }
  }

  private onPlayModeChange(): void {
    this.syncKeepScreenOn();
    this.syncStatusBar();
  }

  private leaveImmersive(): void {
    const dark = this.appDarkMode;
    window.getLastWindow(getContext(this)).then((mainWindow: window.Window): void => {
      if (this.playerPageVisible) return;
      mainWindow.setPreferredOrientation(window.Orientation.AUTO_ROTATION_RESTRICTED).catch((error: Error): void => {
        console.warn('[VideoPlayer] restore orientation failed:', error.message);
      });
      syncSystemBars(getContext(this), dark, ThemeRuntime.pageColor(dark));
    }).catch((error: Error): void => {
      console.warn('[VideoPlayer] leave immersive failed:', error.message);
    });
  }

  /**
   * 播放中（含首次加载、网页播放）保持屏幕常亮，暂停、播完、出错或页面隐藏时交还系统息屏。
   * 网页播放拿不到播放状态，页面可见时一直常亮。
   */
  private syncKeepScreenOn(): void {
    // 听视频时交还息屏，用户可以直接锁屏。
    const wanted = this.playerPageVisible && !this.listening &&
      (this.webMode || this.isPlaying || (!this.playbackReady && !this.playbackFailed));
    if (wanted === this.keepScreenOnApplied) return;
    this.keepScreenOnApplied = wanted;
    const serial = ++this.keepScreenOnSerial;
    window.getLastWindow(getContext(this)).then((mainWindow: window.Window): Promise<void> | undefined => {
      if (serial !== this.keepScreenOnSerial) return undefined;
      return mainWindow.setWindowKeepScreenOn(wanted);
    }).catch((error: Error): void => {
      console.warn('[VideoPlayer] keep screen on failed:', error.message);
    });
  }

  private setLandscape(enabled: boolean): void {
    this.manualLandscapeRequested = enabled;
    // 手动切换立即生效，之后仍可跟随系统旋转，不能把窗口永久限制在横屏或竖屏。
    this.applyPreferredOrientation(enabled ? window.Orientation.USER_ROTATION_LANDSCAPE :
      window.Orientation.USER_ROTATION_PORTRAIT);
    this.scheduleHideControls();
  }

  private applyPreferredOrientation(preferred: window.Orientation): void {
    const serial = ++this.orientationSerial;
    window.getLastWindow(getContext(this)).then((mainWindow: window.Window) => {
      if (!this.playerPageVisible || serial !== this.orientationSerial) return;
      return mainWindow.setPreferredOrientation(preferred);
    }).catch((error: Error): void => {
      console.warn('[VideoPlayer] rotate failed:', error.message);
    });
  }

  private async loadBook(bookUrl: string, requestedIndex: number): Promise<void> {
    const serial = ++this.loadSerial;
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const stored = await db.getBook(bookUrl);
      if (!stored) {
        this.statusText = '没有找到这部剧，请重新从详情页打开';
        return;
      }
      this.bookName = stored.name;
      this.source = stored.origin ? await db.getBookSource(stored.origin) : null;
      if (!this.source) {
        this.statusText = '对应的书源已被删除';
        return;
      }
      this.mixed = MixedVideoChapter.isMixedBook(stored);
      if (this.mixed) {
        await this.loadMixedBook(stored, requestedIndex, serial);
        return;
      }
      // 选集沿用阅读引擎的目录加载与缓存；首次打开时由它去取并保存。
      const engine = ReadBookEngine.get();
      await engine.openBook(stored);
      if (serial !== this.loadSerial) return;
      this.book = engine.book && engine.book.bookUrl === stored.bookUrl ? engine.book : stored;
      this.progressStampIndex = this.book.durChapterIndex;
      this.progressStampPos = this.book.durChapterPos;
      this.chapters = engine.chapters.slice();
      this.episodeCount = this.chapters.length;
      this.episodeData.replace(this.chapters.map((chapter: BookChapter): string => chapter.title || ''));
      if (this.chapters.length === 0) {
        this.statusText = AppStorage.get<string>('bookSourceStageLastError') || '没有取到选集';
        return;
      }
      const listened = await this.takeOverListening(stored.bookUrl);
      if (serial !== this.loadSerial) return;
      if (listened) {
        await this.playEpisode(listened.episodeIndex, listened.positionSec);
        return;
      }
      const sameEpisode = requestedIndex < 0 || requestedIndex === this.book.durChapterIndex;
      const index = requestedIndex >= 0 ? requestedIndex : this.book.durChapterIndex;
      // durChapterPos 对视频类书籍记的是播放到的秒数。
      await this.playEpisode(index, sameEpisode ? Math.max(0, this.book.durChapterPos) : 0);
    } catch (e) {
      if (serial !== this.loadSerial) return;
      console.warn('[VideoPlayer] load failed:', (e as Error).message);
      this.statusText = `加载失败：${(e as Error).message || '未知错误'}`;
    }
  }

  /**
   * 图文书里的视频章：从阅读页进来时阅读引擎正开着这本书，直接用它的目录（不能重开，会打断阅读页的会话）；
   * 否则读库里的目录。requestedIndex 是章节序号，换算成视频章列表里的位置。
   */
  private async loadMixedBook(stored: Book, requestedIndex: number, serial: number): Promise<void> {
    const engine = ReadBookEngine.get();
    const all: BookChapter[] = engine.book && engine.book.bookUrl === stored.bookUrl && engine.chapters.length > 0 ?
      engine.chapters.slice() : await AppDatabase.getInstance().getBookChapters(stored.bookUrl);
    if (serial !== this.loadSerial) return;
    this.book = stored;
    this.chapters = all.filter((chapter: BookChapter): boolean => BookChapter.isVideoChapter(chapter));
    this.episodeCount = this.chapters.length;
    this.episodeData.replace(this.chapters.map((chapter: BookChapter): string => chapter.title || ''));
    if (this.chapters.length === 0) {
      this.statusText = '这本书没有视频章节';
      return;
    }
    const listened = await this.takeOverListening(stored.bookUrl);
    if (serial !== this.loadSerial) return;
    if (listened) {
      await this.playEpisode(listened.episodeIndex, listened.positionSec);
      return;
    }
    const position = Math.max(0, this.chapters.findIndex((chapter: BookChapter): boolean =>
      chapter.index === requestedIndex));
    const resume = await MixedVideoProgress.get(getContext(this), stored.bookUrl, this.chapters[position].url);
    if (serial !== this.loadSerial) return;
    await this.playEpisode(position, resume);
  }

  /** isReload：卡住或暂停太久后重新取地址，沿用本集的重试额度与网页地址。 */
  private async playEpisode(index: number, resumeSec: number = 0, isRetry: boolean = false,
    isReload: boolean = false): Promise<void> {
    const book = this.book;
    const source = this.source;
    if (!book || !source || this.chapters.length === 0) return;
    const target = Math.max(0, Math.min(index, this.chapters.length - 1));
    const chapter = this.chapters[target];
    const sameEpisode = target === this.episodeIndex;
    const previousPageUrl = (isRetry || isReload) && sameEpisode ? this.videoPageUrl : '';
    // 切到提前准备好的那一集就直接用；本集重试、重载时留着它；切到别的集就作废。
    const prefetch = this.prefetch;
    const prefetched = !isRetry && !isReload && prefetch !== null && prefetch.index === target &&
      prefetch.chapterUrl === chapter.url && prefetch.result !== null &&
      (!!prefetch.localPath || !this.prefetchUrlExpired(prefetch)) ? prefetch : null;
    if (prefetch && !prefetched && !(sameEpisode && prefetch.index === target + 1)) this.dropPrefetch();
    this.saveProgress(true);
    this.cancelResolve();
    this.stopPlayback();
    if (prefetched) {
      this.prefetch = null;
      this.prefetchReadyIndex = -1;
      this.clearPrefetchTimer(prefetched);
    }
    const serial = ++this.loadSerial;
    if (!isReload || !sameEpisode) {
      if (!isRetry || !sameEpisode) this.errorRetries = 0;
      this.stallReloads = 0;
    }
    this.resumeFailedSec = -1;
    this.deferredResumeSec = -1;
    this.resumeTargetSec = -1;
    this.pausedAt = 0;
    this.episodeIndex = target;
    this.episodeTitle = chapter.title;
    this.positionSec = VideoPlaybackSupport.position(resumeSec);
    this.durationSec = 0;
    this.isPlaying = false;
    this.videoUrl = '';
    this.videoPlaylist = null;
    this.videoPageUrl = previousPageUrl;
    this.playbackFailed = false;
    this.playbackReady = false;
    this.resumeSeekPending = false;
    this.resumeSec = this.positionSec;
    this.showControls = true;
    this.seeking = false;
    this.recoveryFromSec = isRetry || isReload ? this.positionSec : -1;
    if (!this.mixed) {
      book.durChapterIndex = target;
      book.durChapterTitle = chapter.title;
      book.durChapterPos = Math.floor(this.positionSec);
    }
    this.lastSavedSec = -1;
    this.saveProgress(true);
    let result = new VideoPlaybackSource();
    if (prefetched && prefetched.result) {
      result = prefetched.result;
      console.info(`[VideoPlayer] use prefetched episode=${target} ageMs=${Date.now() - prefetched.fetchedAt} ` +
        `warm=${prefetched.attempt !== null} prepared=${prefetched.preparedSec}`);
    } else {
      this.statusText = '正在获取播放地址...';
      const service = new WebBookService();
      this.contentService = service;
      try {
        result = await Promise.race([
          service.getVideoContent(source, book, chapter,
            (): boolean => serial !== this.loadSerial || this.contentService !== service),
          new Promise<VideoPlaybackSource>((_resolve, reject): void => {
            this.resolveTimerId = setTimeout((): void => {
              service.cancelPendingRequests();
              reject(new Error('获取播放地址超过 30 秒，请重试'));
            }, 30000);
          })
        ]);
      } catch (e) {
        result.error = (e as Error).message || '获取播放地址失败';
      }
      if (serial !== this.loadSerial) return;
      this.cancelResolve();
    }
    this.videoPageUrl = result.pageUrl || previousPageUrl;
    if (!result.url) {
      this.statusText = result.error || '没有取到播放地址';
      this.playbackFailed = true;
      this.showControls = true;
      return;
    }
    this.statusText = '正在缓冲...';
    // 先于 videoUrl 赋值：“听”按钮看它决定显不显示。
    this.videoPlaylist = result.playlist;
    this.videoUrl = result.url;
    const headers = result.headers || {};
    this.videoHeaders = headers;
    const warm = prefetched ? prefetched.attempt : null;
    if (prefetched && warm && warm.session && this.nativeAttempts.indexOf(warm) >= 0) {
      this.useLocalEpisode(VideoEpisodeCache.isLocal(warm.url) ? warm.url : '', prefetched);
      this.promoteWarm(prefetched, warm, warm.session);
      return;
    }
    if (warm && warm.session) warm.session.release();
    // 整集已经下到本机：直接从文件播，不用再连网。
    const localPath = prefetched ? prefetched.localPath : '';
    this.useLocalEpisode(localPath, prefetched);
    if (localPath) {
      const local = new VideoNativeAttempt(++this.activeAttemptId, localPath, ++this.attemptKeySeq);
      local.surface = new XComponentController();
      local.session = new VideoAvSession(localPath, {}, this.speed, this.avListener(local));
      console.info(`[VideoPlayer] play local episode=${target} resume=${this.resumeSec}`);
      this.controller = local.controller;
      this.avVideoWidth = 0;
      this.avVideoHeight = 0;
      this.nativeAttempts = [local];
      local.session.open();
      this.startStallWatch();
      this.scheduleHideControls();
      return;
    }
    const attempt = new VideoNativeAttempt(++this.activeAttemptId, result.url, ++this.attemptKeySeq);
    // 只有 User-Agent 时媒体服务器几乎不校验，仍用 Video 组件；有 Referer、Cookie 等才必须带上。
    // 书源要接管播放列表（content.playlist）时也用 AVPlayer：分片要带上书源请求头，Video 组件不发请求头。
    // 直播、反复读流出错在 Video 组件里播不下去（见 onVideoError），同一集改用 AVPlayer 重播。
    const forceAv = this.avEpisode === target || VIDEO_COMPONENT_SPEEDS.indexOf(this.speed) < 0;
    if (!forceAv) this.avEpisode = -1;
    if (result.playlist || forceAv ||
      Object.keys(headers).some((name: string): boolean => name.toLowerCase() !== 'user-agent')) {
      attempt.surface = new XComponentController();
      attempt.session = new VideoAvSession(result.url, headers, this.speed, this.avListener(attempt), result.playlist);
    }
    console.info(`[VideoPlayer] play episode=${target} resume=${this.resumeSec} reload=${isReload} ` +
      `retry=${isRetry} headers=${Object.keys(headers).length}`);
    this.controller = attempt.controller;
    this.avVideoWidth = 0;
    this.avVideoHeight = 0;
    // 本集重试、重载时，提前准备的下一集还垫在下面，留着它的画面组件。
    const kept = this.prefetch ? this.prefetch.attempt : null;
    this.nativeAttempts = kept && this.nativeAttempts.indexOf(kept) >= 0 ? [kept, attempt] : [attempt];
    if (attempt.session) attempt.session.open();
    this.startStallWatch();
    this.scheduleHideControls();
  }

  private avListener(attempt: VideoNativeAttempt): VideoAvSessionListener {
    return {
      onPrepared: (duration: number): void => {
        const warm = this.warmPrefetchOf(attempt);
        if (warm) {
          // 还没轮到它播：记下时长，换上来时再按准备好处理。
          warm.preparedSec = Math.max(0, duration);
          console.info(`[VideoPlayer] next episode buffered episode=${warm.index} duration=${duration}`);
          this.refreshPrefetchStatus();
          return;
        }
        if (this.isCurrentNative(attempt)) this.onVideoPrepared(duration);
      },
      onStart: (): void => this.handleNativeStart(attempt),
      onPause: (): void => this.handleNativePause(attempt),
      onUpdate: (seconds: number): void => {
        if (this.isCurrentNative(attempt)) this.onVideoUpdated(seconds);
        else if (!this.warmPrefetchOf(attempt)) this.silenceStrayAttempt(attempt, 'update');
      },
      onSeeked: (seconds: number): void => {
        if (this.isCurrentNative(attempt)) this.onVideoSeeked(seconds);
      },
      onFinish: (): void => {
        if (this.isCurrentNative(attempt) && this.playerPageVisible) this.onVideoFinished();
      },
      onError: (code: number): void => {
        const warm = this.warmPrefetchOf(attempt);
        if (warm) {
          // 地址多半有问题：这一集不再提前准备，切过去时照常现取。
          console.warn(`[VideoPlayer] next episode buffer failed episode=${warm.index} code=${code}`);
          warm.failed = true;
          warm.result = null;
          this.prefetchReadyIndex = -1;
          this.discardWarm(warm);
          return;
        }
        if (this.isCurrentNative(attempt)) this.onVideoError(code);
      },
      onVideoSize: (width: number, height: number): void => {
        const warm = this.warmPrefetchOf(attempt);
        if (warm) {
          warm.videoWidth = width;
          warm.videoHeight = height;
          return;
        }
        if (!this.isCurrentNative(attempt)) return;
        this.avVideoWidth = width;
        this.avVideoHeight = height;
      }
    };
  }

  /** 正在播的这一集；nativeAttempts 里可能还垫着提前准备的下一集。 */
  private currentAttempt(): VideoNativeAttempt | null {
    for (const attempt of this.nativeAttempts) {
      if (attempt.id === this.activeAttemptId) return attempt;
    }
    return null;
  }

  private currentSession(): VideoAvSession | null {
    const attempt = this.currentAttempt();
    return attempt && attempt.session ? attempt.session : null;
  }

  private warmPrefetchOf(attempt: VideoNativeAttempt): VideoEpisodePrefetch | null {
    const prefetch = this.prefetch;
    return prefetch && prefetch.attempt === attempt ? prefetch : null;
  }

  private prefetchExpired(prefetch: VideoEpisodePrefetch): boolean {
    // 整集在下或已下好：用的是本机文件，地址过不过期无所谓。
    if (prefetch.localPath || prefetch.downloading) return false;
    return this.prefetchUrlExpired(prefetch);
  }

  /** 只看取到的地址过没过期。整集还没下完就切过去时播的是这个地址，要按它判断。 */
  private prefetchUrlExpired(prefetch: VideoEpisodePrefetch): boolean {
    return prefetch.result !== null && Date.now() - prefetch.fetchedAt > PAUSE_REFRESH_MS;
  }

  /** 播放进度推进时调用：到点就提前取下一集的地址，buffer 档再提前把开头缓冲好。 */
  private maybePrefetchNext(): void {
    if (this.showDisplayModes && this.playerOptionsMode === 'auto' && Date.now() - this.prefetchStatusAt > 1000) {
      this.refreshPrefetchStatus();
    }
    if (this.prefetchMode === 'off' || this.listening || this.webMode || !this.playerPageVisible ||
      !this.playbackReady || this.durationSec <= 0) return;
    const next = this.episodeIndex + 1;
    if (next >= this.chapters.length) return;
    const remaining = this.durationSec - this.positionSec;
    const full = this.prefetchMode === 'full';
    if (this.positionSec < this.durationSec / 2 || (!full && remaining > PREFETCH_URL_LEAD_SEC)) return;
    let prefetch = this.prefetch;
    if (prefetch && (prefetch.index !== next || this.prefetchExpired(prefetch))) {
      this.dropPrefetch();
      prefetch = null;
    }
    if (!prefetch) {
      this.startPrefetch(next);
      return;
    }
    const result = prefetch.result;
    if (!result) return;
    if (full && prefetch.downloading && !this.prefetchNetAllowed(prefetch)) {
      // 换到了不允许缓冲的网络：先停下，网络合适了再从头下。
      this.cancelDownload(prefetch);
      this.refreshPrefetchStatus();
    }
    // 书源接管播放列表的不整集下载（分片要经本机代理处理），按缓冲开头的做法。
    const downloadable = !result.playlist && !prefetch.downloadFailed;
    if (full && downloadable && !prefetch.downloadTried && !prefetch.attempt && this.prefetchNetAllowed(prefetch)) {
      this.startDownload(prefetch, result);
      return;
    }
    if (remaining > PREFETCH_BUFFER_LEAD_SEC || prefetch.attempt || prefetch.bufferTried) return;
    if (prefetch.localPath) {
      this.startWarmPlayer(prefetch);
    } else if ((this.prefetchMode === 'buffer' || (full && !downloadable)) && this.prefetchNetAllowed(prefetch)) {
      this.startWarmPlayer(prefetch);
    }
  }

  private prefetchNetAllowed(prefetch: VideoEpisodePrefetch): boolean {
    const now = Date.now();
    if (now - prefetch.netCheckedAt > 3000) {
      prefetch.netCheckedAt = now;
      prefetch.netAllowed = this.prefetchBufferAllowed();
    }
    return prefetch.netAllowed;
  }

  /** 缓冲整集：把下一集下载到本机，进度写进面板状态。 */
  private startDownload(prefetch: VideoEpisodePrefetch, result: VideoPlaybackSource): void {
    prefetch.downloadTried = true;
    prefetch.downloading = true;
    prefetch.received = 0;
    prefetch.total = 0;
    prefetch.fraction = -1;
    const serial = ++prefetch.downloadSerial;
    const stale = (): boolean => this.prefetch !== prefetch || prefetch.downloadSerial !== serial;
    // 暂停或切到后台时没有播放进度来检查网络，下载自己看着：换到不允许缓冲的网络就停下。
    const halted = (): boolean => stale() || !this.prefetchNetAllowed(prefetch);
    const startedAt = Date.now();
    console.info(`[VideoPlayer] download next episode=${prefetch.index}`);
    this.refreshPrefetchStatus();
    VideoEpisodeCache.download(result.url, result.headers || {}, halted,
      (received: number, total: number, fraction: number): void => {
        if (stale()) return;
        prefetch.received = received;
        prefetch.total = total;
        prefetch.fraction = fraction;
        if (Date.now() - this.prefetchStatusAt > 400) this.refreshPrefetchStatus();
      })
      .then((path: string): void => {
        if (stale()) {
          VideoEpisodeCache.remove(path);
          return;
        }
        prefetch.downloading = false;
        prefetch.localPath = path;
        console.info(`[VideoPlayer] downloaded next episode=${prefetch.index} bytes=${prefetch.received} ` +
          `costMs=${Date.now() - startedAt}`);
        this.refreshPrefetchStatus();
      })
      .catch((error: Error): void => {
        if (stale()) return;
        // 断网、换网时先报错的可能是请求本身，所以这里现查一次网络。
        prefetch.netCheckedAt = 0;
        if (error.message === VideoEpisodeCache.CANCELED || !this.prefetchNetAllowed(prefetch)) {
          this.cancelDownload(prefetch);
          this.refreshPrefetchStatus();
          return;
        }
        prefetch.downloading = false;
        prefetch.downloadFailed = true;
        this.downloadFailedUrl = prefetch.chapterUrl;
        console.warn(`[VideoPlayer] download next episode failed episode=${prefetch.index}:`, error.message);
        this.refreshPrefetchStatus();
      });
  }

  /** 停下进行中的整集下载，下次条件合适时可以重新下；已下好的文件不动。 */
  private cancelDownload(prefetch: VideoEpisodePrefetch): void {
    if (!prefetch.downloading) return;
    prefetch.downloadSerial++;
    prefetch.downloading = false;
    prefetch.downloadTried = false;
  }

  /** 正在播的这一集换成 path（空串表示不是本机文件），之前那一集的本机文件删掉。 */
  private useLocalEpisode(path: string, prefetch: VideoEpisodePrefetch | null): void {
    if (prefetch && path && prefetch.localPath === path) prefetch.localPath = '';
    if (this.playingLocalPath && this.playingLocalPath !== path) VideoEpisodeCache.remove(this.playingLocalPath);
    this.playingLocalPath = path;
  }

  private releaseLocalEpisode(): void {
    if (this.playingLocalPath) VideoEpisodeCache.remove(this.playingLocalPath);
    this.playingLocalPath = '';
  }

  /** 面板底部的下一集状态：只在 buffer、full 两档显示。 */
  private refreshPrefetchStatus(): void {
    this.prefetchStatusAt = Date.now();
    let status = '';
    let size = '';
    let progress = -1;
    const mode = this.prefetchMode;
    const prefetch = this.prefetch && this.prefetch.index === this.episodeIndex + 1 ? this.prefetch : null;
    const hasNext = this.episodeIndex + 1 < this.chapters.length;
    if ((mode === 'buffer' || mode === 'full') && hasNext && !this.webMode) {
      if (prefetch && prefetch.localPath) {
        status = '整集已存好，断网也能看';
        size = this.formatMegabytes(prefetch.received);
        progress = 1;
      } else if (prefetch && prefetch.downloading) {
        status = prefetch.fraction >= 0 ? `整集缓冲中 ${Math.floor(prefetch.fraction * 100)}%` : '整集缓冲中';
        size = prefetch.total > 0 ?
          `${this.formatMegabytes(prefetch.received)} / ${this.formatMegabytes(prefetch.total)}` :
          this.formatMegabytes(prefetch.received);
        progress = Math.max(0, prefetch.fraction);
      } else if (prefetch && prefetch.attempt) {
        status = prefetch.preparedSec >= 0 ? '开头已缓冲好' : '正在缓冲开头';
      } else if (!(prefetch ? this.prefetchNetAllowed(prefetch) : this.prefetchBufferAllowed())) {
        status = '用流量时只取地址';
      } else if (mode === 'full' && prefetch && (prefetch.downloadFailed || (prefetch.result && prefetch.result.playlist))) {
        status = '这一集存不了整集，剩 30 秒时缓冲开头';
      } else {
        status = mode === 'full' ? '本集播到一半开始缓冲整集' : '本集剩 30 秒时开始缓冲开头';
      }
    }
    this.prefetchStatus = status;
    this.prefetchSizeText = size;
    this.prefetchProgress = progress;
  }

  private formatMegabytes(bytes: number): string {
    return `${(Math.max(0, bytes) / 1024 / 1024).toFixed(1)} MB`;
  }

  private prefetchBufferAllowed(): boolean {
    const network = AudioOfflineStore.network();
    return network !== 'none' && (!this.prefetchWifiOnly || network !== 'cellular');
  }

  private startPrefetch(index: number): void {
    const book = this.book;
    const source = this.source;
    const chapter = this.chapters[index];
    if (!book || !source || !chapter) return;
    const prefetch = new VideoEpisodePrefetch(index, chapter.url);
    // 地址过期会重新准备这一集；之前整集没下成（太大、格式存不了）的不再从头下一遍。
    prefetch.downloadFailed = this.downloadFailedUrl === chapter.url;
    // 后台准备不能弹验证页打断正在看的这一集；要验证的书源等切过去时再照常取。
    const service = new WebBookService().setSourceInteraction((): boolean => false);
    prefetch.service = service;
    this.prefetch = prefetch;
    const startedAt = Date.now();
    prefetch.timerId = setTimeout((): void => {
      prefetch.timerId = -1;
      if (this.prefetch !== prefetch || prefetch.result) return;
      prefetch.failed = true;
      prefetch.service = null;
      service.cancelPendingRequests();
    }, PREFETCH_RESOLVE_TIMEOUT_MS);
    service.getVideoContent(source, book, chapter, (): boolean => this.prefetch !== prefetch || prefetch.failed)
      .then((result: VideoPlaybackSource): void => {
        if (this.prefetch !== prefetch || prefetch.failed) return;
        this.clearPrefetchTimer(prefetch);
        prefetch.service = null;
        if (!result.url) {
          prefetch.failed = true;
          console.warn(`[VideoPlayer] prefetch failed episode=${index} error=${result.error}`);
          return;
        }
        prefetch.result = result;
        prefetch.fetchedAt = Date.now();
        this.prefetchReadyIndex = index;
        console.info(`[VideoPlayer] prefetched episode=${index} costMs=${Date.now() - startedAt}`);
      })
      .catch((error: Error): void => {
        if (this.prefetch !== prefetch) return;
        this.clearPrefetchTimer(prefetch);
        prefetch.service = null;
        prefetch.failed = true;
        console.warn(`[VideoPlayer] prefetch failed episode=${index}:`, error.message);
      });
  }

  private clearPrefetchTimer(prefetch: VideoEpisodePrefetch): void {
    if (prefetch.timerId >= 0) clearTimeout(prefetch.timerId);
    prefetch.timerId = -1;
  }

  /** 下一集开一个 AVPlayer 先准备好：垫在当前画面下面不显示，准备完把第一帧画好、开头缓冲着。 */
  private startWarmPlayer(prefetch: VideoEpisodePrefetch): void {
    const result = prefetch.result;
    if (!result) return;
    prefetch.bufferTried = true;
    // 整集下好了就从本机文件准备，不带请求头、不走播放列表代理。
    const local = prefetch.localPath;
    const url = local || result.url;
    // id 用 -1：在换上来之前，它的回调都不会被当成当前这一集的。
    const attempt = new VideoNativeAttempt(-1, url, ++this.attemptKeySeq);
    attempt.surface = new XComponentController();
    const session = local ?
      new VideoAvSession(local, {}, this.effectiveSpeed(), this.avListener(attempt), null, true) :
      new VideoAvSession(result.url, result.headers || {}, this.effectiveSpeed(),
        this.avListener(attempt), result.playlist, true);
    attempt.session = session;
    prefetch.attempt = attempt;
    this.warmKey = attempt.key;
    // 排在前面的先画，压在当前这一集的画面下面。
    this.nativeAttempts = [attempt].concat(this.nativeAttempts);
    console.info(`[VideoPlayer] buffer next episode=${prefetch.index} local=${!!local}`);
    session.open();
    this.refreshPrefetchStatus();
  }

  /** 准备好的下一集播放器换成当前这一集。调用前已 stopPlayback（留下了它）、状态已重置。 */
  private promoteWarm(prefetch: VideoEpisodePrefetch, attempt: VideoNativeAttempt, session: VideoAvSession): void {
    attempt.id = ++this.activeAttemptId;
    session.setSpeed(this.effectiveSpeed());
    this.controller = attempt.controller;
    this.avVideoWidth = prefetch.videoWidth;
    this.avVideoHeight = prefetch.videoHeight;
    this.nativeAttempts = [attempt];
    this.warmKey = -1;
    this.startStallWatch();
    this.scheduleHideControls();
    if (prefetch.preparedSec >= 0) this.onVideoPrepared(prefetch.preparedSec);
  }

  /** 释放提前准备的播放器，地址留着（url 档、换到流量网络时用）。 */
  private discardWarm(prefetch: VideoEpisodePrefetch): void {
    const attempt = prefetch.attempt;
    prefetch.attempt = null;
    prefetch.preparedSec = -1;
    if (!attempt) return;
    if (attempt.session) attempt.session.release();
    this.nativeAttempts = this.nativeAttempts.filter((item: VideoNativeAttempt): boolean => item !== attempt);
    if (this.warmKey === attempt.key) this.warmKey = -1;
  }

  private dropPrefetch(): void {
    const prefetch = this.prefetch;
    this.prefetch = null;
    this.prefetchReadyIndex = -1;
    if (!prefetch) return;
    this.clearPrefetchTimer(prefetch);
    prefetch.downloadSerial++;
    prefetch.downloading = false;
    if (prefetch.localPath && prefetch.localPath !== this.playingLocalPath) VideoEpisodeCache.remove(prefetch.localPath);
    prefetch.localPath = '';
    if (prefetch.service) prefetch.service.cancelPendingRequests();
    prefetch.service = null;
    // 先摘掉 this.prefetch 再释放：释放时的回调不再当成提前准备的那一集。
    const attempt = prefetch.attempt;
    prefetch.attempt = null;
    if (attempt) {
      if (attempt.session) attempt.session.release();
      this.nativeAttempts = this.nativeAttempts.filter((item: VideoNativeAttempt): boolean => item !== attempt);
      if (this.warmKey === attempt.key) this.warmKey = -1;
    }
  }

  private nativeStart(): void {
    this.playIntent = true;
    const session = this.currentSession();
    if (session) session.start();
    else this.controller.start();
  }

  private nativePause(): void {
    const session = this.currentSession();
    if (session) session.pause();
    else this.controller.pause();
  }

  private nativeSeek(seconds: number, accurate: boolean): void {
    const session = this.currentSession();
    if (session) session.seek(seconds, accurate);
    else this.controller.setCurrentTime(seconds, accurate ? SeekMode.Accurate : SeekMode.ClosestKeyframe);
  }

  private handleNativeStart(attempt: VideoNativeAttempt): void {
    if (!this.isCurrentNative(attempt)) {
      this.silenceStrayAttempt(attempt, 'start');
      return;
    }
    if (!this.playerPageVisible) {
      // 暂停偶尔不生效（刚开播就叫停）：onVideoUpdated 里看到进度还在走会再停一次。
      console.warn(`[VideoPlayer] started while page hidden, pause attempt=${attempt.id}`);
      try {
        if (attempt.session) attempt.session.pause();
        else attempt.controller.pause();
      } catch (_) {}
      this.isPlaying = false;
      return;
    }
    this.unreportedRefSec = -1;
    // 看视频途中用户又从胶囊继续了朗读/听书：视频再播时重新让它暂停，离开播放页时照样恢复。
    ReaderTtsFloatingSession.suspendForOtherAudio().catch((error: Error) => {
      console.warn('[VideoPlayer] pause tts failed:', error.message);
    });
    this.isPlaying = true;
    this.pausedAt = 0;
    this.lastProgressAt = Date.now();
    if (!this.stallHintShown) this.statusText = '';
    this.scheduleHideControls();
  }

  /**
   * 已经换下去的播放器还在开播或报进度：停掉它。换集、重试时旧的 Video 组件偶尔没随组件销毁停下来，
   * 就会在后台接着出声，屏幕上新的那个还黑着、按钮也是暂停。提前准备的下一集不算，它本来就垫在下面。
   */
  private silenceStrayAttempt(attempt: VideoNativeAttempt, from: string): void {
    if (this.warmPrefetchOf(attempt)) {
      try { if (attempt.session) attempt.session.pause(); } catch (_) {}
      return;
    }
    if (attempt.silenced) return;
    attempt.silenced = true;
    console.warn(`[VideoPlayer] stray player ${from}, stop attempt=${attempt.id} active=${this.activeAttemptId}`);
    try {
      if (attempt.session) attempt.session.release();
      else attempt.controller.stop();
    } catch (_) {}
  }

  /** 页面记着没在播，播放器的进度却一直在走（见 unreportedRefSec）。 */
  private checkUnreportedPlayback(): void {
    if (this.isPlaying || this.lastNativePositionSec < 0) {
      this.unreportedRefSec = -1;
      return;
    }
    const now = Date.now();
    const position = this.lastNativePositionSec;
    const elapsedSec = (now - this.unreportedRefAt) / 1000;
    // 往回走或一下跳太远是跳转，不是在播：重新取参照点。
    if (this.unreportedRefSec < 0 || position < this.unreportedRefSec ||
      position - this.unreportedRefSec > elapsedSec * Math.max(1, this.effectiveSpeed()) * 1.5 + 1) {
      this.unreportedRefSec = position;
      this.unreportedRefAt = now;
      return;
    }
    if (position - this.unreportedRefSec < 1.5 || elapsedSec < 1.5) return;
    this.unreportedRefSec = -1;
    const attempt = this.currentAttempt();
    if (!attempt) return;
    if (this.playerPageVisible) {
      console.warn(`[VideoPlayer] playing without start callback, adopt attempt=${attempt.id} position=${position}`);
      this.handleNativeStart(attempt);
      this.playIntent = true;
    } else {
      console.warn(`[VideoPlayer] still playing while page hidden, pause again attempt=${attempt.id}`);
      try { this.nativePause(); } catch (_) {}
    }
  }

  private handleNativePause(attempt: VideoNativeAttempt): void {
    if (!this.isCurrentNative(attempt)) return;
    this.unreportedRefSec = -1;
    this.isPlaying = false;
    this.endBoost();
    // 用户暂停、系统因音频焦点暂停都不算卡住。
    this.playIntent = false;
    this.pausedAt = Date.now();
    this.showControls = true;
    this.saveProgress(true);
  }

  /** 进度落库与重试时使用的位置：跳转目标、恢复目标优先于播放器暂时报的位置。 */
  private durablePositionSec(): number {
    if (this.pendingSeekSec >= 0) return this.pendingSeekSec;
    if (this.resumeSeekPending && this.resumeTargetSec >= 0) return this.resumeTargetSec;
    if (this.deferredResumeSec >= 0) return this.deferredResumeSec;
    if (this.resumeFailedSec >= 0) return this.resumeFailedSec;
    return this.positionSec;
  }

  private stopStallWatch(): void {
    if (this.stallTimerId >= 0) clearTimeout(this.stallTimerId);
    this.stallTimerId = -1;
  }

  private startStallWatch(): void {
    this.stopStallWatch();
    this.lastProgressAt = Date.now();
    this.stallHintShown = false;
    const attemptId = this.activeAttemptId;
    const tick = (): void => {
      this.stallTimerId = -1;
      if (attemptId !== this.activeAttemptId) return;
      this.checkStall();
      if (attemptId === this.activeAttemptId && this.stallTimerId < 0) this.stallTimerId = setTimeout(tick, 1000);
    };
    this.stallTimerId = setTimeout(tick, 1000);
  }

  // Video 组件没有缓冲事件：等待起播或播放中，进度长时间不动就视为卡住。
  private checkStall(): void {
    const expectingProgress = !this.playbackReady || this.isPlaying || this.playIntent;
    if (this.webMode || !this.currentAttempt() || this.playbackFailed || !this.playerPageVisible ||
      this.seeking || !expectingProgress) {
      this.lastProgressAt = Date.now();
      return;
    }
    const stalledMs = Date.now() - this.lastProgressAt;
    if (stalledMs >= STALL_RELOAD_MS) {
      this.reloadAfterStall();
      return;
    }
    if (stalledMs >= STALL_HINT_MS && !this.stallHintShown && (!this.statusText || !this.playbackReady)) {
      this.stallHintShown = true;
      this.statusText = '网络较慢，正在缓冲...';
      this.showControls = true;
    }
  }

  private markProgress(): void {
    this.lastProgressAt = Date.now();
    if (!this.stallHintShown) return;
    this.stallHintShown = false;
    if (this.statusText === '网络较慢，正在缓冲...') this.statusText = '';
  }

  private reloadAfterStall(): void {
    const position = this.durablePositionSec();
    console.warn(`[VideoPlayer] stalled episode=${this.episodeIndex} position=${position} ` +
      `ready=${this.playbackReady} reloads=${this.stallReloads}`);
    if (this.stallReloads >= MAX_STALL_RELOADS) {
      this.saveProgress(true);
      this.stopPlayback();
      this.videoUrl = '';
      this.playbackFailed = true;
      this.showControls = true;
      this.statusText = '网络较慢，视频一直没能加载出来';
      return;
    }
    this.stallReloads++;
    this.playEpisode(this.episodeIndex, position, false, true);
  }

  private cancelResolve(): void {
    if (this.resolveTimerId >= 0) clearTimeout(this.resolveTimerId);
    this.resolveTimerId = -1;
    if (this.contentService) this.contentService.cancelPendingRequests();
    this.contentService = null;
  }

  private isCurrentNative(attempt: VideoNativeAttempt): boolean {
    return !this.webMode && attempt.id === this.activeAttemptId && this.nativeAttempts.indexOf(attempt) >= 0;
  }

  private isCurrentWeb(attempt: VideoWebAttempt): boolean {
    return this.webMode && attempt.id === this.activeAttemptId;
  }

  private exitWebFullscreen(): boolean {
    const wasFullscreen = this.webFullscreen;
    const handler = this.fullScreenHandler;
    this.fullScreenHandler = null;
    this.webFullscreen = false;
    if (handler) { try { handler.exitFullScreen(); } catch (_) {} }
    return wasFullscreen;
  }

  private pauseWeb(): void {
    this.exitWebFullscreen();
    for (const attempt of this.webAttempts) {
      if (!attempt.attached) continue;
      try { attempt.controller.pauseAllMedia(); attempt.controller.onInactive(); } catch (_) {}
    }
    if (this.webAttempts.length > 0) AppCookies.saveSync();
  }

  private clearErrorRetry(): void {
    if (this.errorRetryTimerId >= 0) clearTimeout(this.errorRetryTimerId);
    this.errorRetryTimerId = -1;
  }

  private stopPlayback(): void {
    this.clearErrorRetry();
    this.showDisplayModes = false;
    this.resumeNotice = '';
    this.stopStallWatch();
    this.playIntent = false;
    this.stallHintShown = false;
    this.clearSeekTimer();
    this.resumeSeekPending = false;
    this.pendingSeekSec = -1;
    this.issuedSeekSec = -1;
    this.lastNativePositionSec = -1;
    this.progressMarkSec = -1;
    this.playbackReady = false;
    this.activeAttemptId++;
    this.clearHideTimer();
    this.endBoost();
    this.exitWebFullscreen();
    try { this.controller.stop(); } catch (_) {}
    for (const attempt of this.webAttempts) {
      if (attempt.attached) {
        try { attempt.controller.stopAllMedia(); attempt.controller.onInactive(); } catch (_) {}
      }
    }
    if (this.webAttempts.length > 0) AppCookies.saveSync();
    // 提前准备的下一集留着：切到它时直接换上来，本集重试时也还用得上；不要它时由 dropPrefetch 释放。
    const warm = this.prefetch ? this.prefetch.attempt : null;
    for (const attempt of this.nativeAttempts) {
      if (attempt === warm) continue;
      // Video 组件也逐个停：只停 this.controller 时，它若已指向别的尝试，旧组件移出界面后可能还在出声。
      if (attempt.session) {
        attempt.session.release();
      } else {
        try { attempt.controller.stop(); } catch (_) {}
      }
    }
    this.unreportedRefSec = -1;
    this.nativeAttempts = warm && this.nativeAttempts.indexOf(warm) >= 0 ? [warm] : [];
    this.webAttempts = [];
    this.webMode = false;
    this.isPlaying = false;
  }

  private openWebPlayback(automatic: boolean = false): void {
    if (!this.videoPageUrl || this.webMode) return;
    this.saveProgress(true);
    this.dropPrefetch();
    this.stopPlayback();
    this.videoUrl = '';
    this.webMode = true;
    this.webStatus = '网页加载中…';
    this.statusText = '';
    this.showEpisodes = false;
    this.webAttempts = [new VideoWebAttempt(++this.activeAttemptId, this.videoPageUrl)];
    ReaderTtsFloatingSession.suspendForOtherAudio().catch((): void => {});
    if (automatic) HdsFeedback.showToast('原生播放不可用，已切换网页播放');
  }

  private retryWebPlayback(): void {
    this.stopPlayback();
    this.openWebPlayback();
  }

  /** 正在听这部剧：停掉声音，接过听到的集和位置，连播和倍速也跟着回来。 */
  private async takeOverListening(bookUrl: string): Promise<VideoListenSnapshot | null> {
    const snapshot = await VideoListenSession.get().takeOver(bookUrl);
    if (!snapshot) return null;
    this.speed = nearestSpeed(snapshot.speed);
    this.autoNext = snapshot.autoNext;
    return snapshot;
  }

  /**
   * 网页播放拿不到声音，取地址或缓冲还没好时也没有可交出去的地址。
   * 书源接管播放列表（content.playlist）的视频，听视频的播放器还不会走本机代理，先不提供。
   */
  private canListen(): boolean {
    return !this.webMode && !this.listening && !!this.videoUrl && !this.playbackFailed && !this.videoPlaylist &&
      this.currentAttempt() !== null && !!this.book && !!this.source && this.chapters.length > 0;
  }

  private startListening(): void {
    const book = this.book;
    const source = this.source;
    if (!this.canListen() || !book || !source) {
      HdsFeedback.showToast('视频开始播放后才能转为听视频');
      return;
    }
    const position = this.durablePositionSec();
    const url = this.videoUrl;
    const headers = this.videoHeaders;
    this.saveProgress(true);
    this.cancelResolve();
    // 听视频由 VideoListenSession 自己取下一集；画面不显示，垫着的播放器也没处画。
    this.dropPrefetch();
    this.stopPlayback();
    // 之后回到画面要重新取地址（听的时候可能已经换了集或地址过期）。
    this.videoUrl = '';
    this.statusText = '';
    this.showEpisodes = false;
    this.showControls = true;
    this.listening = true;
    this.lastListenSec = position;
    this.listenSeekSec = -1;
    if (this.manualLandscapeRequested) this.setLandscape(false);
    const session = VideoListenSession.get();
    session.start({
      context: getContext(this) as common.UIAbilityContext,
      book: book,
      source: source,
      chapters: this.chapters,
      mixed: this.mixed,
      episodeIndex: this.episodeIndex,
      url: url,
      headers: headers,
      positionSec: position,
      speed: this.speed,
      autoNext: this.autoNext
    }).then((): void => {
      if (this.listening) session.setHost((): void => this.resumeWatching());
    }).catch((error: Error): void => {
      console.warn('[VideoPlayer] start listening failed:', error.message);
    });
    HdsFeedback.showToast('已转为听视频，可以锁屏');
  }

  private resumeWatching(): void {
    const book = this.book;
    if (!book || !this.listening || this.resumingWatch) return;
    this.resumingWatch = true;
    this.takeOverListening(book.bookUrl).then((snapshot: VideoListenSnapshot | null): void => {
      this.resumingWatch = false;
      this.listening = false;
      if (snapshot) {
        this.playEpisode(snapshot.episodeIndex, snapshot.positionSec);
      } else {
        this.playEpisode(this.episodeIndex, this.lastListenSec);
      }
    }).catch((error: Error): void => {
      this.resumingWatch = false;
      console.warn('[VideoPlayer] resume watching failed:', error.message);
    });
  }

  /** 听视频被别处停掉（面板停止、开始听书或朗读）：回到画面的暂停状态，点播放从听到的位置接着看。 */
  onListenBookChanged(): void {
    if (!this.listening || this.resumingWatch) return;
    const book = this.book;
    if (book && this.listenBookUrl === book.bookUrl) return;
    this.listening = false;
    this.positionSec = this.lastListenSec;
    this.durationSec = 0;
    this.showControls = true;
    this.statusText = '已停止听视频，点播放接着看';
  }

  onListenEpisodeChanged(): void {
    if (!this.listening) return;
    const index = this.listenEpisodeIndex;
    if (index < 0 || index >= this.chapters.length || index === this.episodeIndex) return;
    this.episodeIndex = index;
    this.episodeTitle = this.chapters[index].title;
    this.lastListenSec = 0;
  }

  onListenPositionChanged(): void {
    if (this.listening && this.listenPositionMs > 0) this.lastListenSec = Math.floor(this.listenPositionMs / 1000);
  }

  private backFromPlayer(): void {
    if (!this.onBackPress()) this.getUIContext().getRouter().back();
  }

  private saveProgress(force: boolean = false): void {
    const book = this.book;
    // 听视频时进度由 VideoListenSession 记，这里的位置是转过去之前的，不能覆盖它。
    if (!book || this.seeking || this.listening) return;
    const second = Math.floor(this.pendingSeekSec >= 0 ? this.pendingSeekSec : this.positionSec);
    // 播放中每 10 秒落一次库，切集、离开页面时立即保存。
    if (!force && Math.abs(second - this.lastSavedSec) < 10) return;
    this.lastSavedSec = second;
    // 恢复跳转没成功（或等用户按播放再跳）时，实际位置追上已存进度前不覆盖它，免得卡住退出再进就从头播。
    const holdSec = Math.max(this.resumeFailedSec, this.deferredResumeSec);
    const held = holdSec >= 0 && !(this.pendingSeekSec >= 0) && second < holdSec - 3;
    const reliable = !this.webMode && this.playbackReady && !this.resumeSeekPending && !held;
    if (this.mixed) {
      const chapter = this.chapters[this.episodeIndex];
      if (reliable && chapter) {
        MixedVideoProgress.put(getContext(this), book.bookUrl, chapter.url, second).catch((error: Error): void => {
          console.warn('[VideoPlayer] save mixed progress failed:', error.message);
        });
      }
      return;
    }
    if (reliable) book.durChapterPos = second;
    if (book.durChapterIndex !== this.progressStampIndex || book.durChapterPos !== this.progressStampPos ||
      !book.durChapterTime) {
      this.progressStampIndex = book.durChapterIndex;
      this.progressStampPos = book.durChapterPos;
      book.durChapterTime = Date.now();
    }
    AppDatabase.getInstance().updateBook(book, false).catch((error: Error): void => {
      console.warn('[VideoPlayer] save progress failed:', error.message);
    });
  }

  private onVideoPrepared(duration: number): void {
    // 同一个播放器再次准备（切后台被系统回收后恢复等）会回到 0 秒：跳回刚才的位置，不能从头播。
    const reprepared = this.playbackReady;
    const target = reprepared ? this.durablePositionSec() : this.resumeSec;
    const shouldStart = this.playerPageVisible && (!reprepared || this.isPlaying || this.playIntent);
    this.playbackReady = true;
    this.durationSec = Math.max(0, duration);
    this.statusText = '';
    this.stallHintShown = false;
    this.lastProgressAt = Date.now();
    this.resumeSec = 0;
    console.info(`[VideoPlayer] prepared duration=${duration} target=${target} reprepared=${reprepared}`);
    if (reprepared) {
      this.clearSeekTimer();
      this.resumeSeekPending = false;
      this.pendingSeekSec = -1;
      this.issuedSeekSec = -1;
      this.isPlaying = false;
    }
    // AVPlayer 准备好时报的时长为 0 就是直播：直播不能跳转（401 the seek time is out of seekable ranges），
    // 卡住重载、重试后都从直播当前位置播。Video 组件准备时偶尔报 0，仍按原来的规则续播。
    const live = this.durationSec <= 0 && this.currentSession() !== null;
    const resumable = target > 1 && !live && (this.durationSec <= 0 || target < this.durationSec - 3);
    if (!resumable) {
      this.positionSec = 0;
    } else if (reprepared && !shouldStart) {
      this.positionSec = target;
      this.deferredResumeSec = target;
    } else {
      this.positionSec = target;
      this.beginResumeSeek(target);
    }
    if (shouldStart) this.nativeStart();
  }

  private beginResumeSeek(target: number): void {
    this.deferredResumeSec = -1;
    this.resumeFailedSec = -1;
    this.resumeSeekPending = true;
    this.resumeTargetSec = target;
    this.resumeSeekRetried = false;
    this.resumeWaitStartedAt = Date.now();
    this.issueSeek(target);
  }

  private canSeek(): boolean {
    return !this.webMode && this.playbackReady && !this.playbackFailed && !this.resumeSeekPending &&
      this.durationSec > 0 && this.currentAttempt() !== null;
  }

  private clearSeekTimer(): void {
    if (this.seekTimerId >= 0) clearTimeout(this.seekTimerId);
    this.seekTimerId = -1;
  }

  private issueSeek(seconds: number, accurate: boolean = true): void {
    this.unreportedRefSec = -1;
    this.issuedSeekSec = seconds;
    this.seekAccurate = accurate;
    this.lastNativePositionSec = -1;
    this.progressMarkSec = -1;
    this.armSeekTimer();
    try {
      this.nativeSeek(seconds, accurate);
    } catch (_) {
      this.clearSeekTimer();
      this.recoverUnconfirmedSeek();
    }
  }

  private armSeekTimer(): void {
    this.clearSeekTimer();
    const attemptId = this.activeAttemptId;
    // onSeeked 是原生进度条的回调；控制器跳转以 onUpdate 到达目标为准，不能无限等待回调。
    this.seekTimerId = setTimeout((): void => {
      if (attemptId !== this.activeAttemptId) return;
      this.seekTimerId = -1;
      this.recoverUnconfirmedSeek();
    }, 3000);
  }

  // 关键帧跳转会落在目标前几秒；目标较小时收窄容差，免得把起播时的 0 秒附近误当成已跳到。
  private seekToleranceSec(): number {
    return this.seekAccurate ? 2 : Math.max(2, Math.min(10, this.issuedSeekSec * 0.3));
  }

  private recoverUnconfirmedSeek(): void {
    if (this.pendingSeekSec >= 0 && this.pendingSeekSec !== this.issuedSeekSec) {
      this.issueSeek(this.pendingSeekSec);
      return;
    }
    if (this.resumeSeekPending && this.resumeTargetSec >= 0) {
      const target = this.resumeTargetSec;
      // 播放器还没报过任何进度，多半仍在缓冲，先继续等。
      if (this.lastNativePositionSec < 0 && Date.now() - this.resumeWaitStartedAt < RESUME_WAIT_MS) {
        this.armSeekTimer();
        return;
      }
      if (!this.resumeSeekRetried) {
        this.resumeSeekRetried = true;
        console.warn(`[VideoPlayer] resume seek to ${target} unconfirmed, retry on keyframe`);
        this.issueSeek(target, false);
        return;
      }
      // 两次都没跳到：已存进度保持不动，提示用户可以手动跳过去。
      console.warn(`[VideoPlayer] resume seek to ${target} failed, actual=${this.lastNativePositionSec}`);
      this.resumeSeekPending = false;
      this.resumeTargetSec = -1;
      this.resumeFailedSec = target;
      this.pendingSeekSec = -1;
      this.issuedSeekSec = -1;
      if (!this.seeking && this.lastNativePositionSec >= 0) this.positionSec = this.lastNativePositionSec;
      this.resumeNotice = `没能跳到上次的 ${this.formatTime(target)}`;
      this.showControls = true;
      this.scheduleHideControls();
      return;
    }
    this.resumeSeekPending = false;
    this.pendingSeekSec = -1;
    this.issuedSeekSec = -1;
    if (!this.seeking && this.lastNativePositionSec >= 0) this.positionSec = this.lastNativePositionSec;
    // 没收到目标位置时不提示“已恢复”，也不把猜测值落库；后续 onUpdate 继续跟随实际播放。
  }

  private seekTo(seconds: number): void {
    if (!this.canSeek()) return;
    this.resumeNotice = '';
    this.resumeFailedSec = -1;
    this.deferredResumeSec = -1;
    this.pendingSeekSec = Math.min(this.durationSec, VideoPlaybackSupport.position(seconds));
    this.positionSec = this.pendingSeekSec;
    if (this.issuedSeekSec < 0) {
      this.issueSeek(this.pendingSeekSec);
    }
    // 即使跳转后立刻返回，也保存用户刚选择的位置；拖动预览不会落库。
    this.saveProgress(true);
    this.scheduleHideControls();
  }

  private seekBy(seconds: number): void {
    this.seekTo((this.pendingSeekSec >= 0 ? this.pendingSeekSec : this.positionSec) + seconds);
  }

  private restartPlayback(): void {
    if (!this.canSeek()) return;
    this.seekTo(0);
    this.nativeStart();
  }

  private jumpToFailedResume(): void {
    const target = this.resumeFailedSec;
    if (target < 0 || !this.canSeek()) return;
    this.seekTo(target);
  }

  private onVideoUpdated(seconds: number): void {
    if (!this.playbackReady || !Number.isFinite(seconds)) return;
    this.lastNativePositionSec = VideoPlaybackSupport.position(seconds);
    // 和上次记作“有进度”的位置比，不和上一次回调比：AVPlayer 约每 0.1 秒报一次，相邻两次永远差不到 0.2 秒，
    // 看门狗会以为一直没动，每 25 秒重载一次。
    if (this.progressMarkSec < 0 || Math.abs(this.lastNativePositionSec - this.progressMarkSec) >= 0.2) {
      this.progressMarkSec = this.lastNativePositionSec;
      this.markProgress();
    }
    if (this.issuedSeekSec >= 0) {
      if (Math.abs(this.lastNativePositionSec - this.issuedSeekSec) <= this.seekToleranceSec()) {
        this.onVideoSeeked(seconds);
      }
      return;
    }
    if (this.seeking) return;
    this.checkUnreportedPlayback();
    this.positionSec = VideoPlaybackSupport.position(seconds);
    if (this.resumeFailedSec >= 0 && this.positionSec >= this.resumeFailedSec - 3) this.resumeFailedSec = -1;
    if (this.recoveryFromSec >= 0 && this.positionSec >= this.recoveryFromSec + 30) {
      // 一集很长时偶尔卡一次不该耗尽额度：恢复后已正常播了一段，再遇到问题仍可自动重来。
      this.recoveryFromSec = -1;
      this.errorRetries = 0;
      this.stallReloads = 0;
    }
    this.saveProgress();
    this.maybePrefetchNext();
  }

  private onVideoSeeked(seconds: number): void {
    // 原生进度条的旧回调可能晚于新的控制器跳转，只接受当前目标附近的实际进度。
    if (!Number.isFinite(seconds) || this.issuedSeekSec < 0 ||
      Math.abs(seconds - this.issuedSeekSec) > this.seekToleranceSec()) return;
    if (this.pendingSeekSec >= 0 && this.pendingSeekSec !== this.issuedSeekSec) {
      this.issueSeek(this.pendingSeekSec);
      return;
    }
    this.clearSeekTimer();
    const resumed = this.resumeSeekPending;
    this.resumeSeekPending = false;
    this.resumeTargetSec = -1;
    this.pendingSeekSec = -1;
    this.issuedSeekSec = -1;
    if (!this.seeking) this.positionSec = VideoPlaybackSupport.position(seconds);
    if (resumed) {
      this.resumeNotice = `已恢复到 ${this.formatTime(seconds)}`;
      this.showControls = true;
      this.scheduleHideControls();
    }
    this.saveProgress(true);
  }

  private onVideoFinished(): void {
    this.isPlaying = false;
    this.playIntent = false;
    this.resumeFailedSec = -1;
    this.deferredResumeSec = -1;
    this.positionSec = this.durationSec;
    this.saveProgress(true);
    if (this.autoNext && this.episodeIndex < this.chapters.length - 1) {
      this.playEpisode(this.episodeIndex + 1);
      return;
    }
    this.showControls = true;
    this.statusText = this.episodeIndex >= this.chapters.length - 1 ? LAST_EPISODE_TEXT : '';
  }

  private onVideoError(code: number): void {
    const position = this.durablePositionSec();
    const session = this.currentSession();
    // Video 组件每次播放都会设置“不循环”，直播会被系统拒绝（5400103：Can not SetLooping, it is live-stream），
    // 组件随即自己停掉。已经准备好、时长为 0 的就是直播：这一集改用 AVPlayer 重播，不算一次重试。
    if (!session && code === 5400103 && this.playbackReady && this.durationSec <= 0 &&
      this.avEpisode !== this.episodeIndex) {
      console.warn(`[VideoPlayer] live stream in Video component, replay with AVPlayer episode=${this.episodeIndex}`);
      this.avEpisode = this.episodeIndex;
      this.playEpisode(this.episodeIndex, 0, false, true);
      return;
    }
    // 停止播放会关掉本机代理会话，原因要先取出来。
    const playlistError = session ? session.playlistError() : '';
    this.saveProgress(true);
    this.stopPlayback();
    this.videoUrl = '';
    this.playbackFailed = true;
    this.statusText = playlistError || VideoPlaybackSupport.failureText(code);
    console.warn(`[VideoPlayer] playback error code=${code}, episode=${this.episodeIndex}, ` +
      `retries=${this.errorRetries}, av=${!!session}, position=${position}, playlist=${playlistError}`);
    if (VideoPlaybackSupport.unsupported(code) && this.videoPageUrl && this.playerPageVisible) {
      this.openWebPlayback(true);
      return;
    }
    this.isPlaying = false;
    this.showControls = true;
    // 读流出错、超时、断网都隔一会儿重新取地址从原位置接着播；拒绝访问这类重来也没用的只重取一次。
    const maxRetries = VideoPlaybackSupport.unsupported(code) ? 0 :
      VideoPlaybackSupport.retryOnce(code) ? 1 : ERROR_RETRY_DELAYS_MS.length;
    if (this.errorRetries >= maxRetries) return;
    // Video 组件出错时拿不到具体原因，也没法控制拖动后的重新连接；第二次起这一集改用 AVPlayer。
    if (!session && this.errorRetries >= 1) this.avEpisode = this.episodeIndex;
    const delay = ERROR_RETRY_DELAYS_MS[Math.min(this.errorRetries, ERROR_RETRY_DELAYS_MS.length - 1)];
    this.errorRetries++;
    this.playbackFailed = false;
    this.statusText = `播放中断，正在重新连接（${this.errorRetries}/${maxRetries}）…`;
    const episode = this.episodeIndex;
    const serial = this.loadSerial;
    this.errorRetryTimerId = setTimeout((): void => {
      this.errorRetryTimerId = -1;
      if (serial !== this.loadSerial || episode !== this.episodeIndex || this.webMode) return;
      this.playEpisode(episode, position, true);
    }, delay);
  }

  private togglePlay(): void {
    if (!this.videoUrl) {
      this.playEpisode(this.episodeIndex, this.durablePositionSec());
      return;
    }
    if (this.isPlaying) {
      this.playIntent = false;
      this.saveProgress(true);
      this.nativePause();
    } else if (!this.playingLocalPath && this.pausedAt > 0 && Date.now() - this.pausedAt > PAUSE_REFRESH_MS) {
      // 暂停太久，带时效的播放地址多半已过期，继续播会卡住：重新取地址从原位置接着播。播的是存好的本机文件时不用，
      // 重新取反而要联网，还会把文件删掉。
      this.playEpisode(this.episodeIndex, this.durablePositionSec(), false, true);
      return;
    } else {
      if (this.deferredResumeSec >= 0 && this.playbackReady) this.beginResumeSeek(this.deferredResumeSec);
      this.nativeStart();
    }
    this.scheduleHideControls();
  }

  private toggleControls(): void {
    this.showControls = !this.showControls;
    if (this.showControls) this.scheduleHideControls();
    else this.clearHideTimer();
  }

  private clearHideTimer(): void {
    if (this.hideTimerId >= 0) {
      clearTimeout(this.hideTimerId);
      this.hideTimerId = -1;
    }
  }

  private scheduleHideControls(): void {
    this.clearHideTimer();
    this.hideTimerId = setTimeout((): void => {
      this.hideTimerId = -1;
      if (this.isPlaying && !this.showEpisodes && !this.showDisplayModes && !this.seeking) {
        this.showControls = false;
        this.resumeNotice = '';
      }
    }, CONTROLS_HIDE_DELAY_MS);
  }

  private openPlaybackSpeeds(): void {
    this.openDisplayModes();
    this.playerOptionsMode = 'speed';
  }

  private openAutoPlayOptions(): void {
    this.openDisplayModes();
    this.playerOptionsMode = 'auto';
    this.refreshPrefetchStatus();
  }

  private setAutoNext(enabled: boolean): void {
    if (this.autoNext === enabled) return;
    this.autoNext = enabled;
    if (this.listening) VideoListenSession.get().setAutoNext(enabled);
  }

  private selectPrefetchMode(mode: string): void {
    if (PREFETCH_MODES.indexOf(mode) < 0 || this.prefetchMode === mode) return;
    this.prefetchMode = mode;
    this.persistSetting(VideoPlayerSettingsStore.savePrefetchMode(getContext(this), mode));
    const prefetch = this.prefetch;
    if (mode === 'full') {
      // 重新选“整集”就再试一次之前没下成的。
      this.downloadFailedUrl = '';
      if (prefetch && prefetch.downloadFailed) {
        prefetch.downloadFailed = false;
        prefetch.downloadTried = false;
      }
    }
    if (mode === 'off') this.dropPrefetch();
    else if (mode !== 'full' && prefetch) {
      this.cancelDownload(prefetch);
      if (mode === 'url') {
        this.discardWarm(prefetch);
        prefetch.bufferTried = false;
        if (prefetch.localPath) {
          VideoEpisodeCache.remove(prefetch.localPath);
          prefetch.downloadTried = false;
        }
        prefetch.localPath = '';
      }
    }
    this.refreshPrefetchStatus();
  }

  private setPrefetchWifiOnly(enabled: boolean): void {
    if (this.prefetchWifiOnly === enabled) return;
    this.prefetchWifiOnly = enabled;
    this.persistSetting(VideoPlayerSettingsStore.savePrefetchWifiOnly(getContext(this), enabled));
    const prefetch = this.prefetch;
    if (prefetch) {
      prefetch.netCheckedAt = 0;
      const allowed = this.prefetchNetAllowed(prefetch);
      // 下好的本机文件不再耗流量，留着它和从它准备的播放器。
      if (!allowed && prefetch.attempt && !VideoEpisodeCache.isLocal(prefetch.attempt.url)) this.discardWarm(prefetch);
      if (!allowed) this.cancelDownload(prefetch);
    }
    this.refreshPrefetchStatus();
  }

  private persistSetting(write: Promise<void>): void {
    write.catch((error: Error): void => {
      console.warn('[VideoPlayer] save setting failed:', error.message);
      HdsFeedback.showToast('设置保存失败，请重试');
    });
  }

  private prefetchGroupOf(mode: string): string {
    return mode === 'full' ? 'buffer' : mode;
  }

  private selectPrefetchGroup(group: string): void {
    if (group !== 'buffer') {
      this.selectPrefetchMode(group);
    } else if (this.prefetchGroupOf(this.prefetchMode) !== 'buffer') {
      this.selectPrefetchMode(this.lastBufferMode);
    }
  }

  private selectBufferMode(mode: string): void {
    this.lastBufferMode = mode;
    this.selectPrefetchMode(mode);
  }

  private prefetchModeTitle(group: string): string {
    switch (group) {
      case 'url': return '只取播放地址';
      case 'buffer': return '提前缓冲';
      default: return '不提前';
    }
  }

  private prefetchModeHint(group: string): string {
    switch (group) {
      case 'url': return '快播完时先取下一集地址，不耗视频流量';
      case 'buffer': return this.prefetchMode === 'full' ?
        '本集播到一半就把下一集整集存好，断网也能看完；一集约 10–40 MB' :
        '本集剩 30 秒时预载下一集开头，几 MB 流量，切集几乎不用等';
      default: return '和以前一样，切到下一集时再取';
    }
  }

  private selectSpeed(speed: number): void {
    if (SPEEDS.indexOf(speed) < 0) return;
    this.speed = speed;
    if (this.listening) {
      ReaderTtsFloatingSession.setSpeed(speed);
      this.closeDisplayModes();
      return;
    }
    const session = this.currentSession();
    if (session) session.setSpeed(this.effectiveSpeed());
    this.closeDisplayModes();
    // 系统 Video 组件放不了这一档：本集从当前位置改用 AVPlayer 重新加载。
    if (!session && this.videoUrl && !this.webMode && VIDEO_COMPONENT_SPEEDS.indexOf(speed) < 0) {
      this.avEpisode = this.episodeIndex;
      this.playEpisode(this.episodeIndex, this.durablePositionSec(), false, true);
    }
  }

  private effectiveSpeed(): number {
    return this.boostSpeed > 0 ? this.boostSpeed : this.speed;
  }

  /** 长按能升到的最高速度：AVPlayer 到 3×，系统 Video 组件到 2×。 */
  private maxBoostSpeed(): number {
    return this.currentSession() ? BOOST_SPEED_HIGH : BOOST_SPEED;
  }

  private beginBoost(): void {
    if (this.boostSpeed > 0 || this.webMode || !this.isPlaying || !this.playbackReady || this.seeking) return;
    const target = this.speed >= BOOST_SPEED ? BOOST_SPEED_HIGH : BOOST_SPEED;
    if (target > this.maxBoostSpeed() || target <= this.speed) return;
    this.clearHideTimer();
    this.setBoostSpeed(target);
    ReaderHaptics.uiTick();
    this.boostPulse = 0;
    if (this.boostPulseTimerId < 0) {
      this.boostPulseTimerId = setInterval((): void => {
        this.boostPulse = (this.boostPulse + 1) % 3;
      }, 300);
    }
  }

  /** 加速中手指上下移动：越过上滑线升到 3×，滑回来回到 2×；原本就从 2× 起步的不再变。 */
  private updateBoostBySlide(currentY: number): void {
    if (this.boostSpeed <= 0 || this.boostTouchStartY < 0 || this.speed >= BOOST_SPEED) return;
    if (this.maxBoostSpeed() < BOOST_SPEED_HIGH) return;
    const target = this.boostTouchStartY - currentY > BOOST_SLIDE_UP_VP ? BOOST_SPEED_HIGH : BOOST_SPEED;
    if (target === this.boostSpeed) return;
    this.setBoostSpeed(target);
    ReaderHaptics.uiTick();
  }

  private endBoost(): void {
    this.boostTouchStartY = -1;
    if (this.boostPulseTimerId >= 0) {
      clearInterval(this.boostPulseTimerId);
      this.boostPulseTimerId = -1;
    }
    if (this.boostSpeed <= 0) return;
    this.setBoostSpeed(0);
    if (this.showControls) this.scheduleHideControls();
  }

  private setBoostSpeed(value: number): void {
    this.boostSpeed = value;
    // 系统 Video 组件跟随 currentProgressRate 绑定的状态；AVPlayer 要显式设置。
    const session = this.currentSession();
    if (session) session.setSpeed(this.effectiveSpeed());
  }

  private boostHint(): string {
    const canSlide = this.boostSpeed === BOOST_SPEED && this.speed < BOOST_SPEED &&
      this.maxBoostSpeed() >= BOOST_SPEED_HIGH;
    return `${this.boostSpeed}× 倍速播放中${canSlide ? ' · 上滑 3×' : ''}`;
  }

  /** 图文书是从阅读页进来的话，目录归下面的阅读页管，由它的“刷新目录”更新。 */
  private canRefreshEpisodes(): boolean {
    const book = this.book;
    return !!book && !!this.source && ReaderProgressCheckpoint.activeBookUrl() !== book.bookUrl;
  }

  /** 重新取一遍选集；正在播的画面、声音不受影响。 */
  private async refreshEpisodes(): Promise<void> {
    const book = this.book;
    if (!book || this.episodesRefreshing) return;
    this.episodesRefreshing = true;
    this.showEpisodeNote('正在刷新…', ThemeRuntime.accentColor(true), false);
    const result = await BookCatalogRefresh.refresh(book);
    this.episodesRefreshing = false;
    if (this.book !== book) {
      this.showEpisodeNote('', '', false);
      return;
    }
    if (!result.ok) {
      this.showEpisodeNote(`刷新失败：${result.message}`, ThemeRuntime.dangerColor(true), true);
      return;
    }
    const added = result.changed ? this.applyRefreshedEpisodes(book, result) : 0;
    if (added > 0) {
      this.showEpisodeNote(`新增 ${added} 集`, ThemeRuntime.successColor(true), true);
    } else if (result.changed) {
      this.showEpisodeNote('已更新', ThemeRuntime.successColor(true), true);
    } else {
      this.showEpisodeNote('没有变化', PANEL_SUB_TEXT, true);
    }
  }

  /** 换上新的选集，正在播的那一集对到新目录里的位置；返回多出来的集数。 */
  private applyRefreshedEpisodes(book: Book, result: BookCatalogRefreshResult): number {
    const next = this.mixed ? result.chapters.filter((chapter: BookChapter): boolean =>
      BookChapter.isVideoChapter(chapter)) : result.chapters.slice();
    if (next.length === 0) return 0;
    const added = Math.max(0, next.length - this.chapters.length);
    const previous = this.episodeIndex;
    const index = BookCatalogRefresh.positionOf(next, this.chapters[previous], previous);
    const prefetch = this.prefetch;
    // 提前准备好的下一集只在位置和地址都没变时留着。
    if (prefetch && (index !== previous || !next[prefetch.index] || next[prefetch.index].url !== prefetch.chapterUrl)) {
      this.dropPrefetch();
    }
    if (this.avEpisode >= 0) this.avEpisode = this.avEpisode === previous ? index : -1;
    BookCatalogRefresh.mergeInto(book, result);
    this.chapters = next;
    this.episodeCount = next.length;
    this.episodeIndex = index;
    this.episodeTitle = next[index].title;
    this.episodeData.replace(next.map((chapter: BookChapter): string => chapter.title || ''));
    if (this.statusText === LAST_EPISODE_TEXT && index < next.length - 1) this.statusText = '';
    if (!this.mixed) {
      // 阅读引擎还留着旧目录，下次打开这部剧要按库里的重读。
      ReadBookEngine.discardSession(book.bookUrl);
      if (index !== previous && !this.listening) {
        book.durChapterIndex = index;
        book.durChapterTitle = next[index].title;
        this.saveProgress(true);
      }
    }
    if (this.listening) VideoListenSession.get().replaceCatalog(result);
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    return added;
  }

  /** autoClear 时停留一会儿后换回“共 N 集”。 */
  private showEpisodeNote(text: string, color: string, autoClear: boolean): void {
    this.clearEpisodeNoteTimer();
    this.episodeNote = text;
    this.episodeNoteColor = color;
    if (!autoClear) return;
    this.episodeNoteTimer = setTimeout((): void => {
      this.episodeNoteTimer = -1;
      this.episodeNote = '';
    }, EPISODE_NOTE_MS);
  }

  private clearEpisodeNoteTimer(): void {
    if (this.episodeNoteTimer >= 0) clearTimeout(this.episodeNoteTimer);
    this.episodeNoteTimer = -1;
  }

  private openEpisodes(): void {
    this.showDisplayModes = false;
    this.showEpisodes = true;
    this.clearHideTimer();
    setTimeout((): void => {
      this.episodeScroller.scrollToIndex(Math.max(0, this.episodeIndex - 8));
    }, 60);
  }

  /**
   * 播放进度：主题给了已读色和滑块图就用（按深色那套，画面是暗的）；轨道粗细和未读色照旧，
   * 拖动时轨道加粗、滑块放大，好和画面分开。
   */
  private progressLook(seeking: boolean): ProgressSliderModifier {
    const defaults = new ProgressSliderDefaults();
    defaults.fixedTrack = true;
    defaults.thickness = seeking ? 6 : 3;
    defaults.blockSize = seeking ? 18 : 12;
    defaults.trackColor = '#55FFFFFF';
    defaults.selectedColor = '#FFFFFF';
    defaults.blockColor = '#FFFFFF';
    return ThemeProgressBar.slider(2, true, defaults, this.themeRevision);
  }

  private formatTime(seconds: number): string {
    const total = Math.max(0, Math.floor(seconds));
    const minute = Math.floor(total / 60);
    const second = total % 60;
    return `${minute < 10 ? '0' : ''}${minute}:${second < 10 ? '0' : ''}${second}`;
  }

  private videoObjectFit(): ImageFit {
    switch (this.displayMode) {
      case 'none': return ImageFit.None;
      case 'cover': return ImageFit.Cover;
      case 'fill': return ImageFit.Fill;
      default: return ImageFit.Contain;
    }
  }

  /** AVPlayer 画面没有 objectFit，按显示方式自己算 XComponent 的尺寸（vp），外层裁切。 */
  private avSurfaceSize(): number[] {
    const boxWidth = this.viewportWidth;
    const boxHeight = this.viewportHeight;
    if (this.avVideoWidth <= 0 || this.avVideoHeight <= 0 || this.displayMode === 'fill') return [boxWidth, boxHeight];
    const ui = this.getUIContext();
    const width = ui.px2vp(this.avVideoWidth);
    const height = ui.px2vp(this.avVideoHeight);
    if (this.displayMode === 'none') return [width, height];
    const scale = this.displayMode === 'cover' ? Math.max(boxWidth / width, boxHeight / height) :
      Math.min(boxWidth / width, boxHeight / height);
    return [width * scale, height * scale];
  }

  private displayModeTitle(mode: string): string {
    switch (mode) {
      case 'none': return '原始大小';
      case 'cover': return '铺满屏幕';
      case 'fill': return '拉伸铺满';
      default: return '适应屏幕';
    }
  }

  private displayModeHint(mode: string): string {
    switch (mode) {
      case 'none': return '不缩放，居中显示，超出部分裁切';
      case 'cover': return '保持比例铺满，裁切部分边缘';
      case 'fill': return '填满屏幕，画面可能变形';
      default: return '保持比例，完整显示，允许黑边';
    }
  }

  private openDisplayModes(): void {
    if (this.webMode) return;
    this.playerOptionsMode = 'display';
    this.showEpisodes = false;
    this.showControls = true;
    this.showDisplayModes = true;
    this.clearHideTimer();
  }

  private closeDisplayModes(): void {
    this.showDisplayModes = false;
    this.scheduleHideControls();
  }

  private selectDisplayMode(mode: string): void {
    if (DISPLAY_MODES.indexOf(mode) < 0) return;
    // 只更新绘制方式，保留 Video 实例、控制器和当前播放进度。
    this.displayMode = mode;
    this.persistSetting(VideoPlayerSettingsStore.saveDisplayMode(getContext(this), mode));
    this.closeDisplayModes();
  }

  @Builder
  playerIcon(icon: Resource, label: string, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph(icon).fontSize(22).fontColor([Color.White])
    }
    .playerIconButton()
    .accessibilityText(label)
    .onClick(action)
  }

  @Builder
  seekButton(forward: boolean) {
    Button({ type: ButtonType.Normal }) {
      // 数字轮廓与圆弧共用坐标，避免符号字体和正文字体的基线、字面框不同。
      Image(forward ? $r('app.media.ic_video_forward_15') : $r('app.media.ic_video_rewind_15'))
        .width(36).height(36).objectFit(ImageFit.Contain)
    }
    .playerIconButton()
    .enabled(this.canSeek())
    .opacity(this.canSeek() ? 1 : 0.4)
    .accessibilityText(forward ? '快进15秒' : '后退15秒')
    .onClick(() => this.seekBy(forward ? 15 : -15))
  }

  @Builder
  topBar() {
    Column({ space: AppSpacing.SM }) {
      Row({ space: AppSpacing.SM }) {
        this.playerIcon($r('sys.symbol.chevron_left'), '返回', () => this.backFromPlayer())
        Column() {
          Text(this.bookName)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`${this.episodeTitle}${this.episodeCount > 0 ? ` · 共 ${this.episodeCount} 集` : ''}`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor('#CCFFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.canListen()) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 2 }) {
              SymbolGlyph($r('sys.symbol.earphone')).fontSize(18).fontColor([Color.White])
              Text('听').fontSize(AppFontSize.BODY).fontColor(Color.White)
            }
          }
            .playerIconButton()
            .width(56)
            .accessibilityText('熄屏听视频：只播声音，可以锁屏或离开播放页')
            .onClick(() => this.startListening())
        }
        Button({ type: ButtonType.Normal }) {
          Text(this.autoNext ? '连播 开' : '连播 关').fontSize(AppFontSize.BODY).fontColor(Color.White)
        }
          .playerIconButton()
          .width(76)
          .accessibilityText(`连播与预加载，自动连播${this.autoNext ? '已开启' : '已关闭'}`)
          .onClick(() => this.openAutoPlayOptions())
        Button({ type: ButtonType.Normal }) {
          Text('选集').fontSize(AppFontSize.BODY).fontColor(Color.White)
        }
          .playerIconButton().width(52).accessibilityText('选集')
          .onClick(() => this.openEpisodes())
      }.width('100%')
      if (this.resumeNotice) {
        Row({ space: AppSpacing.SM }) {
          SymbolGlyph($r('sys.symbol.clock')).fontSize(16).fontColor([Color.White])
          Text(this.resumeNotice).fontSize(AppFontSize.CAPTION).fontColor(Color.White)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button(this.resumeFailedSec >= 0 ? '跳过去' : '从头播放', { type: ButtonType.Normal })
            .fontSize(AppFontSize.CAPTION).fontColor(Color.White)
            .height(44).padding({ left: AppSpacing.MD, right: AppSpacing.MD })
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.resumeFailedSec >= 0) this.jumpToFailedResume();
              else this.restartPlayback();
            })
        }
        .width(Math.min(300, this.viewportWidth - AppSpacing.LG * 2))
        .padding({ left: AppSpacing.LG, right: AppSpacing.XS })
        .borderRadius(12).backgroundColor('#CC252B30')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: this.statusBarHeight + AppSpacing.MD,
      bottom: AppSpacing.XL })
    .linearGradient({ direction: GradientDirection.Bottom, colors: [['#B3000000', 0], ['#00000000', 1]] })
    .position({ left: 0, top: 0 })
  }

  @Builder
  bottomBar() {
    Column({ space: AppSpacing.SM }) {
      Row({ space: AppSpacing.MD }) {
        Text(this.formatTime(this.positionSec))
          .fontSize(AppFontSize.CAPTION)
          .fontColor('#FFFFFF')
        // 点轨道任意位置松手即跳转（Click 模式同样走下面的 seekTo）；拖动时轨道加粗、滑块上方显示时间气泡。
        // 轨道只有几 vp 粗，高度给到 36vp 作为点按热区。
        Slider({ value: this.positionSec, min: 0, max: Math.max(1, this.durationSec), step: 1 })
          .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK_UP)
          .enabled(this.canSeek())
          .accessibilityText('播放进度')
          .layoutWeight(1)
          .height(36)
          .attributeModifier(this.progressLook(this.seeking))
          .showTips(this.seeking, this.formatTime(this.positionSec))
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
              this.seeking = true;
              this.positionSec = value;
              this.resumeNotice = '';
              this.clearHideTimer();
              return;
            }
            this.seeking = false;
            this.seekTo(value);
          })
        Text(this.formatTime(this.durationSec))
          .fontSize(AppFontSize.CAPTION)
          .fontColor('#FFFFFF')
      }
      .width('100%')

      // Flex 的纵向默认测量会吃满可用高度，导致整个底栏撑到标题区。
      // 两种布局都采用按内容测量的 Row / Column，按钮行有明确高度。
      if (this.viewportWidth < 600) {
        Column({ space: AppSpacing.MD }) {
          this.transportControls()
          this.playbackTools()
        }.width('100%').alignItems(HorizontalAlign.Center)
      } else {
        Row() {
          this.transportControls()
          this.playbackTools()
        }.width('100%').height(54).justifyContent(FlexAlign.SpaceBetween)
      }
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XL,
      bottom: this.navBarHeight + AppSpacing.LG })
    .linearGradient({ direction: GradientDirection.Top, colors: [['#B3000000', 0], ['#00000000', 1]] })
    .position({ left: 0, bottom: 0 })
    .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
      this.bottomBarHeight = Number(newValue.height);
    })
  }

  @Builder
  transportControls() {
    Row({ space: AppSpacing.LG }) {
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.backward_end_fill')).fontSize(22).fontColor([Color.White])
      }
        .playerIconButton().enabled(this.episodeIndex > 0)
        .opacity(this.episodeIndex > 0 ? 1 : 0.4).accessibilityText('上一集')
        .onClick(() => this.playEpisode(this.episodeIndex - 1))
      this.seekButton(false)
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph(this.isPlaying ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
          .fontSize(26).fontColor([Color.White])
      }
        .playerIconButton().width(54).height(54).borderRadius(27).backgroundColor('#33FFFFFF')
        .accessibilityText(this.isPlaying ? '暂停' : '播放')
        .onClick(() => this.togglePlay())
      this.seekButton(true)
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.forward_end_fill')).fontSize(22).fontColor([Color.White])
      }
        .playerIconButton().enabled(this.episodeIndex < this.episodeCount - 1)
        .opacity(this.episodeIndex < this.episodeCount - 1 ? 1 : 0.4).accessibilityText('下一集')
        .onClick(() => this.playEpisode(this.episodeIndex + 1))
    }.height(54)
  }

  @Builder
  playbackTools() {
    Row({ space: AppSpacing.MD }) {
      Button({ type: ButtonType.Normal }) {
        Text(`${this.speed}×`).fontSize(AppFontSize.BODY).fontColor(Color.White)
      }
        .playerIconButton().width(54)
        .accessibilityText(`播放速度，当前${this.speed}倍`)
        .onClick(() => this.openPlaybackSpeeds())
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
          .fontSize(22).fontColor([Color.White])
      }
        .playerIconButton()
        .accessibilityText(`画面显示，当前${this.displayModeTitle(this.displayMode)}`)
        .onClick(() => this.openDisplayModes())
      Button({ type: ButtonType.Normal }) {
        Text(this.landscape ? '竖屏' : '横屏').fontSize(AppFontSize.BODY).fontColor(Color.White)
      }
        .playerIconButton().width(52)
        .accessibilityText(this.landscape ? '切换竖屏' : '切换横屏')
        .onClick(() => this.setLandscape(!this.landscape))
    }.height(44)
  }

  @Builder
  optionSwitchRow(title: string, hint: string, isOn: boolean, onChange: (value: boolean) => void) {
    Row({ space: AppSpacing.MD }) {
      Column({ space: AppSpacing.XS }) {
        Text(title).fontSize(AppFontSize.BODY).fontColor(PANEL_TEXT)
        Text(hint).fontSize(AppFontSize.CAPTION).fontColor(PANEL_SUB_TEXT)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(ThemeRuntime.buttonColor(true))
        .accessibilityText(title)
        .onChange((value: boolean) => onChange(value))
    }.width('100%').constraintSize({ minHeight: 44 }).padding(AppSpacing.LG)
  }

  @Builder
  autoPlayOptions() {
    this.optionSwitchRow('自动连播', '本集结束后接着放下一集', this.autoNext,
      (value: boolean): void => this.setAutoNext(value))
    Text('提前准备下一集')
      .fontSize(AppFontSize.CAPTION)
      .fontColor(PANEL_SUB_TEXT)
      .width('100%')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.XS })
    ForEach(PREFETCH_GROUPS, (group: string) => {
      Column() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: AppSpacing.MD }) {
            Column({ space: AppSpacing.XS }) {
              Text(this.prefetchModeTitle(group))
                .fontSize(AppFontSize.BODY)
                .fontColor(PANEL_TEXT)
              Text(this.prefetchModeHint(group))
                .fontSize(AppFontSize.CAPTION)
                .fontColor(PANEL_SUB_TEXT)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(18)
              .fontColor([PANEL_TEXT])
              .visibility(this.prefetchGroupOf(this.prefetchMode) === group ? Visibility.Visible : Visibility.Hidden)
          }.width('100%').padding(AppSpacing.LG)
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .accessibilityText(`${this.prefetchModeTitle(group)}，${this.prefetchModeHint(group)}` +
          `${this.prefetchGroupOf(this.prefetchMode) === group ? '，已选中' : ''}`)
        .onClick(() => this.selectPrefetchGroup(group))
        if (group === 'buffer' && this.prefetchGroupOf(this.prefetchMode) === 'buffer') {
          Row({ space: 3 }) {
            this.bufferSegment('buffer', '开头')
            this.bufferSegment('full', '整集')
          }
          .padding(3)
          .borderRadius(10)
          .backgroundColor('rgba(255,255,255,0.10)')
          .margin({ left: AppSpacing.LG, right: AppSpacing.LG, bottom: AppSpacing.MD })
          .width(`calc(100% - ${AppSpacing.LG * 2}vp)`)
        }
      }
      .width('100%')
      .borderRadius(12)
      .clip(true)
      .backgroundColor(this.prefetchGroupOf(this.prefetchMode) === group ?
        PANEL_SELECTED : Color.Transparent)
    }, (group: string): string => group)
    if (this.prefetchMode === 'buffer' || this.prefetchMode === 'full') {
      this.optionSwitchRow('仅 WLAN 时缓冲', '用流量时只取地址', this.prefetchWifiOnly,
        (value: boolean): void => this.setPrefetchWifiOnly(value))
      if (this.prefetchStatus) {
        Column({ space: 7 }) {
          Row({ space: AppSpacing.SM }) {
            Text(`下一集 · ${this.prefetchStatus}`)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(PANEL_TEXT)
              .layoutWeight(1)
            if (this.prefetchSizeText) {
              Text(this.prefetchSizeText)
                .fontSize(AppFontSize.CAPTION)
                .fontColor(PANEL_SUB_TEXT)
            }
          }.width('100%')
          if (this.prefetchProgress >= 0) {
            Stack({ alignContent: Alignment.Start }) {
              Row().width('100%').height(4).borderRadius(2)
                .backgroundColor('rgba(255,255,255,0.14)')
              Row().width(`${Math.round(this.prefetchProgress * 100)}%`).height(4).borderRadius(2)
                .backgroundColor(ThemeRuntime.accentColor(true))
            }.width('100%')
          }
        }
        .width('100%')
        .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: 10, bottom: 10 })
        .borderRadius(12)
        .backgroundColor(PANEL_SELECTED)
        .margin({ top: AppSpacing.XS })
        .accessibilityText(`下一集，${this.prefetchStatus}${this.prefetchSizeText ? '，' + this.prefetchSizeText : ''}`)
      }
    }
  }

  @Builder
  bufferSegment(mode: string, label: string) {
    Button(label, { type: ButtonType.Normal })
      .layoutWeight(1)
      .height(36)
      .borderRadius(8)
      .fontSize(AppFontSize.BODY)
      .fontWeight(this.prefetchMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.prefetchMode === mode ? PANEL_TEXT :
        PANEL_SUB_TEXT)
      .backgroundColor(this.prefetchMode === mode ? 'rgba(255,255,255,0.24)' : Color.Transparent)
      .shadow(this.prefetchMode === mode ? { radius: 4, color: 'rgba(0,0,0,0.12)', offsetY: 1 } :
        { radius: 0, color: Color.Transparent })
      .accessibilityText(`缓冲${label}${this.prefetchMode === mode ? '，已选中' : ''}`)
      .onClick(() => this.selectBufferMode(mode))
  }

  @Builder
  displayModePanel() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#33000000')
        .onClick(() => this.closeDisplayModes())
      Column() {
        // 系统材质跟着所在区域的深浅模式走；白天模式下浅色材质叠深色底会发灰发脏，这里把面板固定成深色模式。
        WithTheme({ colorMode: ThemeColorMode.DARK }) {
          ReaderMaterialPanel({ panelWidth: this.optionsPanelWidth(), panelHeight: this.optionsPanelHeight(),
            cornerRadius: PANEL_RADIUS, darkMode: true, fallbackColor: PANEL_FALLBACK }) {
            Column({ space: AppSpacing.XS }) {
              Row() {
                Text(this.playerOptionsMode === 'speed' ? '播放速度' :
                  this.playerOptionsMode === 'auto' ? '连播与预加载' : '画面显示')
                  .fontSize(AppFontSize.BODY_LARGE)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(PANEL_TEXT)
                  .layoutWeight(1)
                Button({ type: ButtonType.Normal }) {
                  SymbolGlyph($r('sys.symbol.xmark'))
                    .fontSize(18)
                    .fontColor([PANEL_TEXT])
                }
                .width(44).height(44)
                .backgroundColor(Color.Transparent)
                .accessibilityText('关闭播放器设置')
                .onClick(() => this.closeDisplayModes())
              }.height(OPTIONS_HEADER_HEIGHT).padding({ left: AppSpacing.LG })
              Scroll() {
                Column({ space: AppSpacing.XS }) {
                  if (this.playerOptionsMode === 'auto') {
                    this.autoPlayOptions()
                  } else if (this.playerOptionsMode === 'speed') {
                    ForEach(SPEEDS, (speed: number) => {
                      Button({ type: ButtonType.Normal }) {
                        Row({ space: AppSpacing.MD }) {
                          Text(`${speed}×`).fontSize(AppFontSize.BODY)
                            .fontColor(PANEL_TEXT).layoutWeight(1)
                          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18)
                            .fontColor([PANEL_TEXT])
                            .visibility(this.speed === speed ? Visibility.Visible : Visibility.Hidden)
                        }.width('100%').padding(AppSpacing.LG)
                      }
                      .width('100%').constraintSize({ minHeight: 44 }).borderRadius(12)
                      .backgroundColor(this.speed === speed ? PANEL_SELECTED : Color.Transparent)
                      .accessibilityText(`${speed}倍${this.speed === speed ? '，已选中' : ''}`)
                      .onClick(() => this.selectSpeed(speed))
                    }, (speed: number): string => `${speed}`)
                  } else {
                    ForEach(DISPLAY_MODES, (mode: string) => {
                      Button({ type: ButtonType.Normal }) {
                        Row({ space: AppSpacing.MD }) {
                          Column({ space: AppSpacing.XS }) {
                            Text(this.displayModeTitle(mode))
                              .fontSize(AppFontSize.BODY)
                              .fontColor(PANEL_TEXT)
                            Text(this.displayModeHint(mode))
                              .fontSize(AppFontSize.CAPTION)
                              .fontColor(PANEL_SUB_TEXT)
                          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                          SymbolGlyph($r('sys.symbol.checkmark'))
                            .fontSize(18)
                            .fontColor([PANEL_TEXT])
                            .visibility(this.displayMode === mode ? Visibility.Visible : Visibility.Hidden)
                        }.width('100%').padding(AppSpacing.LG)
                      }
                      .width('100%')
                      .borderRadius(12)
                      .backgroundColor(this.displayMode === mode ? PANEL_SELECTED : Color.Transparent)
                      .accessibilityText(`${this.displayModeTitle(mode)}，${this.displayModeHint(mode)}${this.displayMode === mode ? '，已选中' : ''}`)
                      .onClick(() => this.selectDisplayMode(mode))
                    }, (mode: string): string => mode)
                  }
                }
                .width('100%')
                .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
                  const height = Math.ceil(Number(size.height ?? 0));
                  if (height > 0 && (height !== this.optionsContentHeight ||
                    this.optionsMeasuredMode !== this.playerOptionsMode)) {
                    this.optionsContentHeight = height;
                    this.optionsMeasuredMode = this.playerOptionsMode;
                  }
                })
              }
              .width('100%')
              .layoutWeight(1)
              .scrollBar(BarState.Auto)
            }
            .width('100%')
            .height('100%')
            .padding(AppSpacing.MD)
          }
        }
      }
      .position({ right: AppSpacing.LG, bottom: this.bottomBarHeight + AppSpacing.SM })
    }.width('100%').height('100%')
  }

  private optionsPanelWidth(): number {
    return Math.min(300, this.viewportWidth - AppSpacing.XL * 2);
  }

  /** 浮卡高度 = 标题行 + 内容；内容量到之前按条目估一个，超出可用高度时内容在卡里滚动。 */
  private optionsPanelHeight(): number {
    let content = this.optionsMeasuredMode === this.playerOptionsMode ? this.optionsContentHeight : 0;
    if (content <= 0) {
      content = this.playerOptionsMode === 'speed' ? SPEEDS.length * 48 :
        this.playerOptionsMode === 'auto' ? 420 : DISPLAY_MODES.length * 72;
    }
    const maxContent = Math.max(64, this.viewportHeight - this.bottomBarHeight - this.statusBarHeight - 80);
    return AppSpacing.MD * 2 + OPTIONS_HEADER_HEIGHT + AppSpacing.XS + Math.min(content, maxContent);
  }

  private listenShownSec(): number {
    return this.listenSeekSec >= 0 ? this.listenSeekSec : Math.max(0, this.listenPositionMs / 1000);
  }

  private listenStateText(): string {
    if (this.listenStatus) return this.listenStatus;
    if (this.listenBusy) return '正在缓冲…';
    if (this.listenPaused) return '已暂停';
    return '正在听视频 · 画面已关闭，可以锁屏';
  }

  private listenSpeedLabel(): string {
    return `${Number(this.listenSpeed.toFixed(2))}×`;
  }

  private listenTimerLabel(): string {
    if (this.listenTimerMinutes <= 0 || this.listenTimerRemaining <= 0) return '定时';
    return `定时 ${this.formatTime(this.listenTimerRemaining)}`;
  }

  @Builder
  listenTimerMenu() {
    Column({ space: 4 }) {
      ForEach(SLEEP_TIMER_MINUTES, (minutes: number) => {
        PopupMenuAction($r('sys.symbol.timer'), `${minutes} 分钟后停止`,
          this.listenTimerMinutes === minutes ? ThemeRuntime.accentColor(true) : PANEL_TEXT, () => {
            this.showListenTimerMenu = false;
            ReaderTtsFloatingSession.setTimer(minutes);
          })
      }, (minutes: number) => `${minutes}`)
      if (this.listenTimerMinutes > 0) {
        PopupMenuAction($r('sys.symbol.xmark'), '关闭定时', PANEL_TEXT, () => {
          this.showListenTimerMenu = false;
          ReaderTtsFloatingSession.setTimer(0);
        })
      }
    }
    .width(220)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  private listenCoverWidth(): number {
    const byHeight = (this.viewportHeight - this.statusBarHeight - this.navBarHeight - 380) * 0.75;
    return Math.max(96, Math.min(200, this.viewportWidth * 0.5, byHeight));
  }

  /** 听视频画面：封面和集名居中，下面是进度、播放控制和倍速、定时、看画面。 */
  @Builder
  listenView() {
    Stack({ alignContent: Alignment.Top }) {
      Column({ space: AppSpacing.LG }) {
        Stack() {
          BookCover({
            bookUrl: this.book ? this.book.bookUrl : '',
            name: this.bookName,
            placeholderColor: '#4A4F57',
            cornerRadius: 14,
            decodeWidth: 300,
            decodeHeight: 400
          })
        }
        .width(this.listenCoverWidth())
        .height(this.listenCoverWidth() * 4 / 3)
        .borderRadius(14)
        .clip(true)
        .shadow({ radius: 24, color: '#80000000', offsetX: 0, offsetY: 10 })

        Column({ space: AppSpacing.XS }) {
          Text(this.episodeTitle || `第${this.episodeIndex + 1}集`)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
          Text(this.bookName)
            .fontSize(AppFontSize.CAPTION)
            .fontColor('#B3FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Center)
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL })

        Row({ space: AppSpacing.SM }) {
          if (this.listenBusy) {
            LoadingProgress().width(16).height(16).color(Color.White)
          } else {
            SymbolGlyph($r('sys.symbol.earphone')).fontSize(14).fontColor(['#CCFFFFFF'])
          }
          Text(this.listenStateText())
            .fontSize(AppFontSize.CAPTION)
            .fontColor('#E6FFFFFF')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
        .borderRadius(16)
        .backgroundColor('#1FFFFFFF')
        .constraintSize({ maxWidth: this.viewportWidth - AppSpacing.XL * 2 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ top: this.statusBarHeight + 64, bottom: this.navBarHeight + 220 })

      this.topBar()
      this.listenControls()
    }
    .width('100%')
    .height('100%')
    .linearGradient({ direction: GradientDirection.Bottom, colors: [['#FF24272D', 0], ['#FF111214', 0.7]] })
  }

  @Builder
  listenControls() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.MD }) {
        Text(this.formatTime(this.listenShownSec()))
          .fontSize(AppFontSize.CAPTION)
          .fontColor('#FFFFFF')
        // 没有时长时上限是 1 秒，续播位置会被截成 1 并回调一次“拖动结束”，当成拖到第 1 秒去定位。
        Slider({ value: this.listenDurationMs > 0 ? this.listenShownSec() : 0, min: 0,
          max: Math.max(1, this.listenDurationMs / 1000), step: 1 })
          .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK_UP)
          .enabled(this.listenDurationMs > 0 && !this.listenBusy)
          .accessibilityText('播放进度')
          .layoutWeight(1)
          .height(36)
          .attributeModifier(this.progressLook(this.listenSeekSec >= 0))
          .onChange((value: number, mode: SliderChangeMode) => {
            if (this.listenDurationMs <= 0) {
              this.listenSeekSec = -1;
              return;
            }
            if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
              this.listenSeekSec = value;
              return;
            }
            this.listenSeekSec = -1;
            ReaderTtsFloatingSession.seekAudio(value * 1000);
          })
        Text(this.formatTime(this.listenDurationMs / 1000))
          .fontSize(AppFontSize.CAPTION)
          .fontColor('#FFFFFF')
      }
      .width('100%')

      Row({ space: AppSpacing.LG }) {
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.backward_end_fill')).fontSize(22).fontColor([Color.White])
        }
          .playerIconButton().enabled(this.episodeIndex > 0)
          .opacity(this.episodeIndex > 0 ? 1 : 0.4).accessibilityText('上一集')
          .onClick(() => ReaderTtsFloatingSession.previous())
        Button({ type: ButtonType.Normal }) {
          Image($r('app.media.ic_video_rewind_15')).width(36).height(36).objectFit(ImageFit.Contain)
        }
          .playerIconButton().enabled(this.listenDurationMs > 0)
          .opacity(this.listenDurationMs > 0 ? 1 : 0.4).accessibilityText('后退15秒')
          .onClick(() => ReaderTtsFloatingSession.seekAudioBy(-15000))
        Button({ type: ButtonType.Normal }) {
          if (this.listenBusy) {
            LoadingProgress().width(28).height(28).color(Color.White)
          } else {
            SymbolGlyph(this.listenPaused ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
              .fontSize(26).fontColor([Color.White])
          }
        }
          .playerIconButton().width(54).height(54).borderRadius(27).backgroundColor('#33FFFFFF')
          .accessibilityText(this.listenBusy ? '正在加载' : (this.listenPaused ? '播放' : '暂停'))
          .onClick(() => {
            if (this.listenBusy) return;
            ReaderTtsFloatingSession.toggle().catch((error: Error) => {
              console.warn('[VideoPlayer] toggle listening failed:', error.message);
            });
          })
        Button({ type: ButtonType.Normal }) {
          Image($r('app.media.ic_video_forward_15')).width(36).height(36).objectFit(ImageFit.Contain)
        }
          .playerIconButton().enabled(this.listenDurationMs > 0)
          .opacity(this.listenDurationMs > 0 ? 1 : 0.4).accessibilityText('快进15秒')
          .onClick(() => ReaderTtsFloatingSession.seekAudioBy(15000))
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.forward_end_fill')).fontSize(22).fontColor([Color.White])
        }
          .playerIconButton().enabled(this.episodeIndex < this.episodeCount - 1)
          .opacity(this.episodeIndex < this.episodeCount - 1 ? 1 : 0.4).accessibilityText('下一集')
          .onClick(() => ReaderTtsFloatingSession.next())
      }
      .height(54)

      Row({ space: AppSpacing.SM }) {
        Text(this.listenSpeedLabel())
          .fontSize(AppFontSize.BODY)
          .fontColor(Color.White)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(40)
          .borderRadius(12)
          .backgroundColor('#1FFFFFFF')
          .accessibilityText(`播放速度，当前${this.listenSpeedLabel()}`)
          .onClick(() => this.openPlaybackSpeeds())
        Text(this.listenTimerLabel())
          .fontSize(AppFontSize.BODY)
          .fontColor(this.listenTimerMinutes > 0 ? '#8FD0FF' : '#FFFFFF')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(40)
          .borderRadius(12)
          .backgroundColor('#1FFFFFFF')
          .accessibilityText(this.listenTimerLabel())
          .bindPopup(this.showListenTimerMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel,
            (): void => {
              this.listenTimerMenu()
            }, Placement.Top, true, ThemeRuntime.accentColor(true), () => {
              this.showListenTimerMenu = false;
            }))
          .onClick(() => {
            this.showListenTimerMenu = !this.showListenTimerMenu;
          })
        Text('看画面')
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor('#16181B')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(40)
          .borderRadius(12)
          .backgroundColor(Color.White)
          .accessibilityText('看画面，从当前位置接着看')
          .onClick(() => this.resumeWatching())
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XL, bottom: this.navBarHeight + AppSpacing.LG })
    .position({ left: 0, bottom: 0 })
  }

  private episodeReady(index: number): boolean {
    return index === this.prefetchReadyIndex && index !== this.episodeIndex;
  }

  private nextEpisodeReady(): boolean {
    return this.prefetchReadyIndex >= 0 && this.prefetchReadyIndex === this.episodeIndex + 1;
  }

  @Builder
  episodePanel() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#4D000000')
        .onClick(() => {
          this.showEpisodes = false;
          this.scheduleHideControls();
        })
      Column() {
        WithTheme({ colorMode: ThemeColorMode.DARK }) {
          ReaderMaterialPanel({ panelWidth: this.episodePanelWidth(), panelHeight: this.episodePanelHeight(),
            cornerRadius: PANEL_RADIUS, darkMode: true, fallbackColor: PANEL_FALLBACK }) {
            Column() {
              Row({ space: AppSpacing.XS }) {
                Text() {
                  Span('选集 · ')
                  Span(this.episodeNote || `共 ${this.episodeCount} 集`)
                    .fontColor(this.episodeNote ? this.episodeNoteColor : PANEL_TEXT)
                }
                  .fontSize(AppFontSize.BODY_LARGE)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(PANEL_TEXT)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                if (this.nextEpisodeReady()) {
                  SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(14)
                    .fontColor([ThemeRuntime.accentColor(true)])
                  Text('下一集已就绪').fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.accentColor(true))
                }
                if (this.canRefreshEpisodes()) {
                  ImmersiveBackButton({
                    icon: $r('sys.symbol.arrow_clockwise'),
                    iconOffsetX: 0,
                    iconColor: PANEL_TEXT,
                    darkMode: true,
                    buttonSize: 34,
                    containerWidth: 34,
                    containerHeight: 34,
                    startInset: 0,
                    materialScale: 0.7,
                    compactLayout: true,
                    accessibilityLabel: this.episodesRefreshing ? '正在刷新目录' : '刷新目录',
                    iconSpinning: this.episodesRefreshing,
                    onBack: () => {
                      this.refreshEpisodes();
                    }
                  })
                    .margin({ left: AppSpacing.MD })
                }
              }
              .width('100%')
              .constraintSize({ minHeight: 34 })
              .padding({ left: AppSpacing.XL, right: AppSpacing.LG, top: AppSpacing.LG, bottom: AppSpacing.MD })
              List({ space: AppSpacing.MD, scroller: this.episodeScroller }) {
                LazyForEach(this.episodeData, (title: string, index: number) => {
                  ListItem() {
                    Row({ space: 2 }) {
                      if (this.episodeReady(index)) {
                        SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(12)
                          .fontColor([ThemeRuntime.accentColor(true)])
                      }
                      Text(title || `第${index + 1}集`)
                        .fontSize(AppFontSize.BODY)
                        .fontColor(this.episodeReady(index) ? ThemeRuntime.accentColor(true) :
                          PANEL_TEXT)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .fontWeight(index === this.episodeIndex ? FontWeight.Medium : FontWeight.Normal)
                        .flexShrink(1)
                    }
                      .justifyContent(FlexAlign.Center)
                      .width('100%')
                      .height(40)
                      .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
                      .borderRadius(10)
                      .backgroundColor(index === this.episodeIndex ? PANEL_SELECTED :
                        this.episodeReady(index) ? ThemeRuntime.accentSurfaceColor(true) : Color.Transparent)
                      .accessibilityText(`${title || `第${index + 1}集`}${index === this.episodeIndex ? '，正在播放' :
                        this.episodeReady(index) ? '，已提前准备好' : ''}`)
                      .onClick(() => {
                        this.showEpisodes = false;
                        if (this.listening) {
                          if (index !== this.episodeIndex) VideoListenSession.get().playEpisode(index, 0);
                        } else if (index !== this.episodeIndex) {
                          this.playEpisode(index);
                        } else {
                          this.scheduleHideControls();
                        }
                      })
                  }
                }, (title: string, index: number): string =>
                `${index}_${title}_${index === this.episodeIndex ? 'on' : 'off'}_${this.episodeReady(index) ? 'ready' : ''}`)
              }
              .lanes(this.landscape ? 6 : 4, AppSpacing.MD)
              .width('100%')
              .layoutWeight(1)
              .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.LG })
              .scrollBar(BarState.Auto)
            }
            .width('100%')
            .height('100%')
          }
        }
      }
      .margin({ bottom: this.navBarHeight + AppSpacing.MD })
    }
    .width('100%')
    .height('100%')
  }

  /** 选集面板四边留空悬浮；宽屏不铺满，免得一行太长。 */
  private episodePanelWidth(): number {
    return Math.min(this.viewportWidth - 20, 760);
  }

  private episodePanelHeight(): number {
    return Math.round(Math.min(this.viewportHeight * 0.55,
      this.viewportHeight - this.statusBarHeight - this.navBarHeight - 64));
  }

  @Builder
  webPlayback() {
    Column() {
      if (!this.webFullscreen) {
        Row({ space: AppSpacing.SM }) {
          this.playerIcon($r('sys.symbol.chevron_left'), '返回', () => this.backFromPlayer())
          Text(`${this.bookName} · ${this.episodeTitle}`)
            .fontColor(Color.White).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          Button({ type: ButtonType.Normal }) {
            Text('选集').fontSize(AppFontSize.BODY).fontColor(Color.White)
          }
            .playerIconButton().width(52).accessibilityText('选集')
            .onClick(() => this.openEpisodes())
        }.padding(AppSpacing.MD).width('100%')
        Text('网页播放 · 进度与连播由网站控制')
          .fontSize(AppFontSize.CAPTION).fontColor(Color.White)
        Row({ space: AppSpacing.SM }) {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.backward_end_fill')).fontSize(22).fontColor([Color.White])
          }
            .playerIconButton().enabled(this.episodeIndex > 0).accessibilityText('上一集')
            .onClick(() => this.playEpisode(this.episodeIndex - 1))
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.forward_end_fill')).fontSize(22).fontColor([Color.White])
          }
            .playerIconButton().enabled(this.episodeIndex < this.episodeCount - 1).accessibilityText('下一集')
            .onClick(() => this.playEpisode(this.episodeIndex + 1))
          this.playerIcon($r('sys.symbol.play_fill'), '重试原生播放',
            () => this.playEpisode(this.episodeIndex, this.durablePositionSec()))
          this.playerIcon($r('sys.symbol.arrow_clockwise'), '刷新网页', () => this.retryWebPlayback())
        }.padding(AppSpacing.SM).width('100%').justifyContent(FlexAlign.SpaceAround)
        if (this.webStatus) {
          Text(this.webStatus).fontSize(AppFontSize.CAPTION).fontColor(Color.White).padding(AppSpacing.SM)
        }
      }
      ForEach(this.webAttempts, (attempt: VideoWebAttempt) => {
        Web({ src: attempt.url, controller: attempt.controller })
          .width('100%').layoutWeight(1)
          .javaScriptAccess(true).domStorageAccess(true)
          .fileAccess(false).mediaPlayGestureAccess(true)
          .onControllerAttached(() => {
            attempt.attached = true;
            if (!this.isCurrentWeb(attempt) || !this.playerPageVisible) {
              try { attempt.controller.pauseAllMedia(); attempt.controller.onInactive(); } catch (_) {}
            }
          })
          .onLoadIntercept((event?: OnLoadInterceptEvent): boolean => {
            if (!this.isCurrentWeb(attempt)) return true;
            const target = event ? event.data.getRequestUrl() : '';
            // 仅允许正常网页跳转；不自动拉起外部客户端，也不转发媒体请求头。
            return !!target && target !== 'about:blank' && !VideoPlaybackSupport.httpUrl(target);
          })
          .onPageBegin(() => {
            if (this.isCurrentWeb(attempt)) this.webStatus = '网页加载中…';
          })
          .onPageEnd(() => {
            if (!this.isCurrentWeb(attempt)) return;
            if (this.webStatus === '网页加载中…') this.webStatus = '';
            if (!this.playerPageVisible) this.pauseWeb();
          })
          .onErrorReceive((event: OnErrorReceiveEvent) => {
            if (this.isCurrentWeb(attempt) && event.request.isMainFrame()) {
              this.webStatus = '网页加载失败，可刷新网页或重试原生播放';
            }
          })
          .onHttpErrorReceive((event: OnHttpErrorReceiveEvent) => {
            if (this.isCurrentWeb(attempt) && event.request.isMainFrame()) {
              this.webStatus = '网页访问失败，请检查登录状态或刷新网页';
            }
          })
          .onFullScreenEnter((event: FullScreenEnterEvent) => {
            if (!this.isCurrentWeb(attempt) || !this.playerPageVisible) {
              event.handler.exitFullScreen();
              return;
            }
            this.fullScreenHandler = event.handler;
            this.webFullscreen = true;
          })
          .onFullScreenExit(() => {
            if (!this.isCurrentWeb(attempt)) return;
            this.fullScreenHandler = null;
            this.webFullscreen = false;
          })
      }, (attempt: VideoWebAttempt): string => `${attempt.id}`)
    }
    .width('100%').height('100%')
    .padding({ top: this.webFullscreen ? 0 : this.statusBarHeight,
      bottom: this.webFullscreen ? 0 : this.navBarHeight })
  }

  build() {
    Stack() {
      if (this.webMode) {
        this.webPlayback()
      } else if (this.listening) {
        this.listenView()
      } else {
        ForEach(this.nativeAttempts, (attempt: VideoNativeAttempt) => {
          if (attempt.session && attempt.surface) {
            Stack() {
              XComponent({ type: XComponentType.SURFACE, controller: attempt.surface })
                .onLoad(() => {
                  if (attempt.session && attempt.surface) {
                    attempt.session.attachSurface(attempt.surface.getXComponentSurfaceId());
                  }
                })
                .width(this.avSurfaceSize()[0])
                .height(this.avSurfaceSize()[1])
            }
            .width('100%')
            .height('100%')
            .clip(true)
            .backgroundColor(Color.Black)
            // 提前准备的下一集：画好第一帧垫在下面，换成当前集之前不显示。
            .opacity(attempt.key === this.warmKey ? 0 : 1)
            .hitTestBehavior(HitTestMode.None)
          } else {
            Video({ src: attempt.url, controller: attempt.controller, currentProgressRate: this.effectiveSpeed() })
              .width('100%')
              .height('100%')
              .controls(false)
              .autoPlay(false)
              .loop(false)
              .objectFit(this.videoObjectFit())
              .backgroundColor(Color.Black)
              .onPrepared((event: PreparedInfo) => {
                if (!this.isCurrentNative(attempt)) return;
                this.onVideoPrepared(event.duration);
              })
              .onStart(() => this.handleNativeStart(attempt))
              .onPause(() => this.handleNativePause(attempt))
              .onUpdate((event: PlaybackInfo) => {
                if (!this.isCurrentNative(attempt)) {
                  this.silenceStrayAttempt(attempt, 'update');
                  return;
                }
                this.onVideoUpdated(event.time);
              })
              .onSeeked((event: PlaybackInfo) => {
                if (!this.isCurrentNative(attempt)) return;
                this.onVideoSeeked(event.time);
              })
              .onFinish(() => {
                if (!this.isCurrentNative(attempt) || !this.playerPageVisible) return;
                this.onVideoFinished();
              })
              .onError((error?: BusinessError) => {
                if (this.isCurrentNative(attempt)) this.onVideoError(error ? error.code : 0);
              })
          }
        }, (attempt: VideoNativeAttempt): string => `${attempt.key}`)

        // 点画面显示或隐藏操作栏，双击暂停或继续，长按临时加速（松手恢复）。
        // 长按手势本身不报移动，上滑升速靠 onTouch 跟踪手指位置；抬起、取消时也在这里收尾。
        Column()
          .width('100%')
          .height('100%')
          .onTouch((event: TouchEvent) => {
            const touch = event.touches.length > 0 ? event.touches[0] : null;
            if (event.type === TouchType.Down) {
              this.boostTouchStartY = touch ? touch.y : -1;
            } else if (event.type === TouchType.Move) {
              if (touch) this.updateBoostBySlide(touch.y);
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.endBoost();
            }
          })
          .gesture(GestureGroup(GestureMode.Exclusive,
            TapGesture({ count: 2 }).onAction(() => this.togglePlay()),
            TapGesture({ count: 1 }).onAction(() => this.toggleControls()),
            LongPressGesture({ duration: BOOST_PRESS_MS })
              .onAction(() => this.beginBoost())
              .onActionEnd(() => this.endBoost())
              .onActionCancel(() => this.endBoost())))

        if (this.seeking && this.durationSec > 0) {
          Text(`${this.formatTime(this.positionSec)} / ${this.formatTime(this.durationSec)}`)
            .fontSize(26)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: AppSpacing.SM })
            .borderRadius(12)
            .backgroundColor('#73000000')
            .hitTestBehavior(HitTestMode.None)
        }

        if (this.boostSpeed > 0) {
          Column() {
            Row({ space: AppSpacing.SM }) {
              Row() {
                ForEach([0, 1, 2], (index: number) => {
                  Text('›')
                    .fontSize(AppFontSize.BODY_LARGE)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Color.White)
                    .opacity(this.boostPulse === index ? 1 : 0.35)
                }, (index: number): string => `${index}`)
              }
              Text(this.boostHint()).fontSize(AppFontSize.BODY).fontColor(Color.White)
            }
            .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.SM, bottom: AppSpacing.SM })
            .borderRadius(18)
            .backgroundColor('#99000000')
            .accessibilityText(this.boostHint())
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .position({ left: 0, top: this.statusBarHeight + AppSpacing.LG })
          .hitTestBehavior(HitTestMode.None)
          .transition(TransitionEffect.OPACITY.animation({ duration: 160 }))
        }

        if (this.statusText) {
          Column({ space: AppSpacing.MD }) {
            Text(this.statusText)
              .fontSize(AppFontSize.BODY)
              .fontColor('#FFFFFF')
              .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
              .borderRadius(12)
              .backgroundColor('#80000000')
            if (this.playbackFailed) {
              Row({ space: AppSpacing.MD }) {
                Button('重试').onClick(() => this.playEpisode(this.episodeIndex, this.durablePositionSec()))
                if (this.videoPageUrl) {
                  Button('网页播放').onClick(() => this.openWebPlayback())
                }
              }
            }
          }.padding(AppSpacing.LG)
        }

        // 两条操作栏各自贴边放在点按层之上：栏内按钮能收到点击，栏外的画面区域仍由点按层处理。
        // 不能给操作栏设 HitTestMode.Block，它会连栏内的按钮一起挡掉。
        // 长按加速时先把操作栏让开，松手后照原样回来。
        if (this.showControls && this.boostSpeed <= 0) {
          this.topBar()
          this.bottomBar()
        }
      }

      if (this.showEpisodes) {
        this.episodePanel()
      }
      if (this.showDisplayModes && !this.webMode) {
        this.displayModePanel()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
      const width = Number(newValue.width);
      const height = Number(newValue.height);
      if (width > 0 && height > 0) {
        this.viewportWidth = width;
        this.viewportHeight = height;
        this.landscape = width > height;
      }
    })
  }
}
