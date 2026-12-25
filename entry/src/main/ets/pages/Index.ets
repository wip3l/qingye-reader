import { AnimatorResult, FrameNode, curves, router, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { webview } from '@kit.ArkWeb';
import { WebRuntimeAvailability } from '../utils/WebRuntimeAvailability';
// HdsTabs 带专属属性，编译器要求它直接从组件库引入；其余 HDS 符号走 platform/Hds。安卓构建会改写这一行。
// 延迟加载：安卓上没有这个系统包，静态引用会在启动时终止进程；HdsTabs 只在 supportsHdsTabs() 为真时用到。
import lazy { HdsTabs } from '@kit.UIDesignKit';
import type { HdsTabsController as KitTabsController } from '@kit.UIDesignKit';
import { HdsTabsController } from '../platform/Hds';
import lazy { motion } from '@kit.MultimodalAwarenessKit';
import { Book, BookChapter, BookSourceStageWebRuntime } from '@legado/sourceengine';
import { AppDatabase } from '../model/data/AppDatabase';
import { WebBookFetchRuntimeHost } from '../components/WebBookFetchRuntimeHost';
import image from '@ohos.multimedia.image';
import { BookSourceAudioWebRuntimeHost } from '../components/BookSourceAudioWebRuntimeHost';
import { syncSystemSafeAreas, syncDesktopTitleBar } from '../utils/SystemBars';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { HdsFeedback } from '../utils/HdsFeedback';
import { CrashReportStore } from '../utils/CrashReportStore';
import { RecentReadShortcut } from '../utils/RecentReadShortcut';
import { ReaderOpenTrace } from '../utils/ReaderOpenTrace';
import { ThemeAssetRegistry } from '../theme/ThemeAssetRegistry';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { DeviceLayoutRecord } from '../account/DeviceLayoutStore';
import { DeviceLayoutFirstSyncChooser } from '../components/reader/DeviceLayoutFirstSyncChooser';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { CloudSyncCoordinator } from '../account/CloudSyncCoordinator';
import { AudioOfflineCatalogInfo, ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { ReaderTtsPlayerPanel } from '../components/ReaderTtsPlayerPanel';
import { HomeTtsAccessory } from '../components/home/HomeTtsAccessory';
import { BookCover } from '../components/book/BookCover';
import { TtsPanelMotionController, TtsPanelMotionState } from '../components/tts/TtsPanelMotion';
import { ReaderMaterialPanel } from '../components/reader/ReaderFloatingMaterialBar';
import { TtsCatalogSheet, CatalogTitleDataSource } from '../components/TtsCatalogSheet';
import { BlankTabPage } from '../components/home/HomeTabShells';
import { ShelfCoverDecode } from '../utils/ShelfCoverDecode';
import { BookshelfPage } from '../components/home/BookshelfPage';
import { ExplorePage } from '../components/home/ExplorePage';
import { SearchPage } from '../components/home/SearchPage';
import { SettingsPage } from '../components/home/SettingsTabPage';
import { ListenTabPage } from '../components/home/ListenTabPage';
import { FootprintTabPage } from '../components/home/FootprintTabPage';
import { HomeTabBarSettingsStore } from '../utils/HomeTabBarSettingsStore';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { AudioSheetTransition, AUDIO_SHEET_ENTER_DURATION, AUDIO_SHEET_EXIT_DURATION } from '../utils/AudioSheetTransition';
import { BookMarkService } from '../core/mark/BookMarkService';
import { systemBarContentColor } from '../platform/SystemInsets';
import { ThemedDialog } from '../utils/ThemedDialog';
import { TtsPanelArtworkCache } from '../utils/TtsPanelArtworkCache';
import { TtsPanelThemeStyles } from '../theme/TtsPanelThemeStyles';
import { CarHomeBoard, CarNavItem, CarNavRail, carScale } from '../components/car/CarHomeBoard';
import { CarListenPage } from '../components/car/CarListenPage';
import { CarExplorePage } from '../components/car/CarExplorePage';
import { CarFootprintPage } from '../components/car/CarFootprintPage';
import { CarMinePage } from '../components/car/CarMinePage';
import { CarScreenState } from '../utils/CarScreenState';
import { LocalParserUpgrader } from '../core/book/LocalParserUpgrader';

/** 见 Index.webHostsMounted：进程里首页第一次出现时等这么久再挂隐藏的网页宿主，之后重建首页直接挂。 */
const INDEX_WEB_HOSTS_DELAY_MS: number = 600;
let indexWebHostsReady: boolean = false;

@Entry
@Component
struct Index {
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageProp('immersiveThemeTint') immersiveThemeTint: boolean = false;
  @StorageProp('smartGripEnabled') smartGripEnabled: boolean = true;
  /** 底栏样式：floating 悬浮（系统支持 HDS 页签时）/ flat 平铺。 */
  @StorageProp('homeTabBarStyle') @Watch('onHomeTabBarStyleChanged') homeTabBarStyle: string = 'floating';
  /** 平铺底栏底色不透明度 0~100 与磨砂开关。 */
  @StorageProp('homeTabBarFlatOpacity') homeTabBarFlatOpacity: number = 100;
  @StorageProp('homeTabBarFlatFrosted') homeTabBarFlatFrosted: boolean = false;
  /** 平铺底栏滑动收起：打开后和悬浮底栏一样，列表上滑过阈值收起、回到上方再出来。 */
  @StorageProp('homeTabBarFlatAutoHide') @Watch('onFlatAutoHideChanged') homeTabBarFlatAutoHide: boolean = false;
  @StorageProp('homeTabBarFloatingAdaptive') homeTabBarFloatingAdaptive: boolean = true;
  /** 书架设置“沉浸书架”：书架页签上的底栏（悬浮或平铺）跟着书架按钮行收起，进入书架时先收起。 */
  @StorageProp('bookshelfImmersive') @Watch('onFlatAutoHideChanged') bookshelfImmersive: boolean = false;
  /** 每次进入书架加一，交给书架组件收起按钮行和底栏。 */
  @State shelfEnterTick: number = 0;
  /** 首页因为推了别的页面而隐藏（不是应用退到后台），回来时算一次“进入书架”。 */
  private homeHiddenByRoute: boolean = false;
  /** 第四个页签：none / listen / footprint，放在发现和我的之间。 */
  @StorageProp('homeExtraTab') @Watch('onHomeExtraTabChanged') homeExtraTab: string = 'none';
  /** 我的 › 在线阅读：网页解析关闭时没有发现页签和搜索层，后面的页签各往前挪一位。 */
  @StorageProp('webParseEnabled') @Watch('onWebParseEnabledChanged') webParseEnabled: boolean = false;
  /** 方案 B：由原生页签容器统一执行连续横移，不再叠加页面入场动画。 */
  static readonly TAB_SWITCH_DURATION: number = 320;
  static readonly COMPAT_ACCESSORY_HEIGHT: number = 56;
  static readonly COMPAT_ACCESSORY_MARGIN: number = 12;
  /** 悬浮底栏高度；并成一行时伴生条和页签圆钮都用这个高度。 */
  static readonly FLOATING_TAB_BAR_HEIGHT: number = 56;
  /** 悬浮底栏“自适应宽度”下每个页签占的宽度，两侧再各留一点内边距。 */
  static readonly FLOATING_TAB_ITEM_WIDTH: number = 72;
  static readonly FLOATING_TAB_BAR_PADDING: number = 8;
  /** 缩成圆钮时，其余页签图标向当前图标收拢的间距。 */
  static readonly FLOATING_TAB_GATHER_STEP: number = 18;
  /**
   * 悬浮底栏“跳一下”，照原来系统悬浮底栏在真机上逐帧量出的动作：点页签松手后整条上跳约 15vp，
   * 同时宽收到 0.95、高拉到 1.05，再落回并略压过头；收起先上跳约 12vp、宽收到 0.93，再缩到一半、
   * 下沉并淡出；放出从一半大小淡入上升，冲过原位约 15vp 再落回。
   */
  static readonly FLOATING_TAB_BAR_HOP: number = 15;
  static readonly FLOATING_TAB_BAR_HIDE_HOP: number = 12;
  /** 整条收起后停在原位下方多远、缩到多大（透明度为 0）。 */
  static readonly FLOATING_TAB_BAR_HIDDEN_DROP: number = 28;
  static readonly FLOATING_TAB_BAR_HIDDEN_SCALE: number = 0.5;
  /** 平铺底栏图标加文字那一行的高度，下面再接导航条留白。 */
  static readonly FLAT_TAB_BAR_HEIGHT: number = 50;
  static readonly FLAT_TAB_BAR_SLIDE_DURATION: number = 260;
  static readonly ACCESSORY_HEIGHT: number = 48;
  static readonly ACCESSORY_GAP: number = 8;
  static readonly ACCESSORY_SIDE_MARGIN: number = 16;
  static readonly ACCESSORY_MAX_WIDTH: number = 480;
  static readonly SEARCH_LAYER_FADE_DURATION: number = 200;
  private stageRuntimeController: webview.WebviewController = new webview.WebviewController();
  @State stageRuntimeMounted: boolean = true;
  /**
   * 三个隐藏的网页运行环境（书源脚本、网页取数、音频解析）首帧后再挂：进程里第一个 Web 组件要在主线程
   * 初始化网页引擎，放在首帧里会拖慢冷启动出书架。用到它们的地方本来就会等宿主就绪（几秒上限）。
   */
  @State webHostsMounted: boolean = indexWebHostsReady;
  private stageRuntimeResetScheduled: boolean = false;
  private stageRuntimeDisappearing: boolean = false;
  private stageRuntimeAttachRetryId: number = -1;
  private shortcutRoutingActive: boolean = false;
  private webParseNoticePrompted: boolean = false;
  /** 新设备第一次同步后问“用哪台设备的排版”。 */
  @State layoutChoices: DeviceLayoutRecord[] = [];
  private layoutChoiceDialog: SystemDialogSession = new SystemDialogSession();
  /** 上次运行留下、还没提示过的崩溃记录 id；系统在启动后才投递事件，所以要监听变化。 */
  @StorageLink('crashReportPendingNotice') @Watch('onCrashReportNoticeChanged') crashReportPendingNotice: string = '';
  private crashReportPrompting: boolean = false;
  private cloudSyncDebounceTimer: number = -1;
  @State @Watch('onCurrentIndexChanged') currentIndex: number = 0;
  /** 发现页第一次打开后常驻，切走只停用不销毁，回来时直接显示已加载的分类和列表。 */
  @State exploreTabMounted: boolean = false;
  /** 发现页里的搜索层：点发现页搜索框或外部要求搜索时打开，取消/返回收起。 */
  @StorageLink('homeSearchActive') @Watch('onHomeSearchActiveChanged') homeSearchActive: boolean = false;
  /** “我的”页的设置搜索层（SettingsSearchLayer）。 */
  @StorageLink('mineSearchActive') mineSearchActive: boolean = false;
  /** 搜索层第一次打开后常驻，收起只隐藏，关键词与结果保留。 */
  @State searchLayerMounted: boolean = false;
  /** 搜索层淡出期间仍可见，淡完再隐藏，不再参与绘制。 */
  @State searchLayerFading: boolean = false;
  private searchLayerFadeTimer: number = -1;
  /** 原生切换完成前保留出入两页，避免离场内容提前变成空白。 */
  @State homeTransitionFrom: number = -1;
  @State homeTransitionTo: number = -1;
  private homeTransitionTimer: number = -1;
  private homeTransitionStartedAt: number = 0;
  @State hdsMaterialRenderBranch: boolean = false;
  @State bookshelfMultiSelectActive: boolean = false;
  @State bookshelfActiveGroupId: number = 0;
  private immersiveTabsController: HdsTabsController = new HdsTabsController();
  private compatTabsController: TabsController = new TabsController();
  /** 悬浮底栏已收起（列表下滑过阈值）：有伴生条时缩成圆钮，没有时整条滑出屏幕。 */
  @State immersiveTabBarHidden: boolean = false;
  /** 底栏“跳一下”叠加在收放状态上的上移量与横竖缩放。 */
  @State floatingTabBarLift: number = 0;
  @State floatingTabBarScaleX: number = 1;
  @State floatingTabBarScaleY: number = 1;
  /** 底栏收起/放出的关键帧播到什么时候（Date.now()）；这之前反向就从当前画面直接过渡。 */
  private floatingBarMotionUntil: number = 0;
  /** 平铺底栏是否已滑走；伴生条据此落到底部。位移和透明度由 flatTabBarShift 逐帧写给页签控制器。 */
  @State flatTabBarHidden: boolean = false;
  private flatTabBarShift: number = 0;
  private flatTabBarAnimator: AnimatorResult | null = null;
  // 每页单独保存进度，常驻的发现页不能改变当前页的底栏；发现页里的搜索层另记一份。
  private tabHeaderCollapseProgress: number[] = [0, 0, 0, 0];
  private searchHeaderCollapseProgress: number = 0;
  @State bottomBarCollapseProgress: number = 0;
  @StorageLink('themeRevision') @Watch('onThemeRevisionChanged') themeRevision: number = 0;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageProp('navIndicatorHeight') navIndicatorHeight: number = 0;
  @StorageLink('appDarkMode') @Watch('onAppDarkModeChanged') appDarkMode: boolean = false;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageLink('launchShortcutNonce') @Watch('onLaunchShortcutChanged') launchShortcutNonce: number = 0;
  @StorageLink('singleSourceSearchNonce') @Watch('onSingleSourceSearchRequested') singleSourceSearchNonce: number = 0;
  @StorageLink('globalSearchPendingNonce') @Watch('onGlobalSearchRequested') globalSearchPendingNonce: number = 0;
  @StorageLink('homeTabRequestNonce') @Watch('onHomeTabRequested') homeTabRequestNonce: number = 0;
  @StorageLink('bookSourceExploreRefreshNonce') @Watch('onBookSourceExploreRefreshRequested')
  bookSourceExploreRefreshNonce: number = 0;
  @StorageLink('cloudSyncDataChangeRevision') @Watch('onCloudSyncDataChanged')
  cloudSyncDataRevision: number = 0;
  @StorageLink('cloudSyncPreferenceChangeRevision') @Watch('onCloudSyncDataChanged')
  cloudSyncPreferenceRevision: number = 0;
  @StorageLink('cloudSyncApplicationPreferenceChangeRevision') @Watch('onCloudSyncDataChanged')
  cloudSyncApplicationPreferenceRevision: number = 0;
  @StorageLink('cloudSyncBookSourceChangeRevision') @Watch('onCloudSyncDataChanged')
  cloudSyncBookSourceRevision: number = 0;
  @StorageLink('globalTtsActive') @Watch('onGlobalTtsActiveChanged') globalTtsActive: boolean = false;
  @StorageLink('globalTtsPaused') globalTtsPaused: boolean = false;
  @StorageLink('globalTtsBookName') globalTtsBookName: string = '';
  @StorageProp('globalTtsBookUrl') globalTtsBookUrl: string = '';
  @StorageLink('globalTtsCover') globalTtsCover: ResourceStr = '';
  @StorageLink('globalTtsChapterTitle') globalTtsChapterTitle: string = '';
  @StorageLink('globalTtsMode') globalTtsMode: string = '';
  @StorageLink('globalTtsPanelRequest') @Watch('onGlobalTtsPanelRequest') globalTtsPanelRequest: number = 0;
  @StorageLink('globalTtsCatalogRevision') @Watch('onGlobalTtsCatalogRevisionChanged') globalTtsCatalogRevision: number = 0;
  @StorageLink('globalTtsChapterProgress') globalTtsChapterProgress: string = '';
  @StorageLink('globalTtsBusy') globalTtsBusy: boolean = false;
  /** 播放面板展开动效（见 TtsPanelMotion）：书架上面板预先建好隐藏着，展开只推进度。 */
  @State globalTtsMotion: TtsPanelMotionState = new TtsPanelMotionState();
  private globalTtsMotionCtl: TtsPanelMotionController = new TtsPanelMotionController(
    (): TtsPanelMotionState => this.globalTtsMotion, (): UIContext => this.getUIContext(),
    (): number => this.globalTtsAccessoryTop());
  @State showGlobalTtsCatalog: boolean = false;
  @StorageLink('globalTtsAudioCatalogReverseOrder') @Watch('onGlobalTtsCatalogOrderChanged')
  globalTtsCatalogReverseOrder: boolean = false;
  @State globalTtsViewportWidth: number = 360;
  @State globalTtsViewportHeight: number = 720;
  /** 窗口在车机屏上（CarScreenState）；实验室“车机布局预览”打开时手机横屏、平板也按车机排。 */
  @StorageProp('carScreenOnCar') carScreenOnCar: boolean = false;
  @StorageProp('labCarLayoutPreview') labCarLayoutPreview: boolean = false;
  /** 车机布局左侧导航选中项：'car_home' 是车机首页，其余是 homeTabIds() 里的页签。 */
  @State carSection: string = 'car_home';
  @State carHomeRefreshTick: number = 0;
  /** 车机听书页盖在车机外壳上；朗读结束或离开车机布局时自动收起。 */
  @State carListenOpen: boolean = false;
  /** 列表下滑后底栏藏起，伴生条落到底栏那一行、旁边留当前页签的圆钮；回到上方再分成两行。 */
  @State globalTtsBarMerged: boolean = false;
  /**
   * 伴生条并进底栏那一行分两步，各是一段动画：先让出圆钮的位置、改成圆钮的高度（Docked，布局），
   * 等底栏缩成圆钮让开后再落进那一行（Drop，0 在上方、1 在那一行，只是位移）。平时两者都跟 globalTtsBarMerged 一致。
   */
  @State globalTtsAccessoryDocked: boolean = false;
  @State globalTtsAccessoryDrop: number = 0;
  /** 伴生条跟着底栏“跳一下”的上移量与横竖缩放。 */
  @State globalTtsAccessoryLift: number = 0;
  @State globalTtsAccessoryScaleX: number = 1;
  @State globalTtsAccessoryScaleY: number = 1;
  /**
   * 握持手：-1 左手，1 右手，0 未知。打开智感握姿时，宽屏上悬浮底栏和伴生条那一行贴到握持手一侧；
   * 未知时居中（并成一行时页签圆钮按左手放）。
   */
  @State globalTtsHandSide: number = 0;
  private homeHoldingHandSubscribed: boolean = false;
  private homeHoldingHandCallback: (status: motion.HoldingHandStatus) => void =
    (status: motion.HoldingHandStatus): void => this.onHomeHoldingHandChanged(status);
  private globalTtsCatalogScroller: ListScroller = new ListScroller();
  private globalTtsCatalogSource: CatalogTitleDataSource = new CatalogTitleDataSource();

  aboutToAppear() {
    this.shortcutRoutingActive = true;
    if (!this.webHostsMounted) {
      setTimeout((): void => {
        indexWebHostsReady = true;
        this.webHostsMounted = true;
      }, INDEX_WEB_HOSTS_DELAY_MS);
    }
    this.stageRuntimeDisappearing = false;
    this.scheduleStageRuntimeAttachFallback(0);
    BookSourceStageWebRuntime.get().setResetHandler((): void => this.resetStageRuntimeHost(),
      this.stageRuntimeController);
    hilog.info(0x0000, 'testTag', 'StartupTrace Index aboutToAppear %{public}d', Date.now());
    this.syncHomeSystemBars();
    // 书籍标记的标签补到书架上还没有标签的同一部作品；放在首屏之后，不占冷启动。
    setTimeout((): void => BookMarkService.fillMissingShelfTagsOnce(getContext(this)), 3000);
    // 解析版本升级后，旧版导入的本地书趁首页空闲提前重建目录，打开时不用再等。
    LocalParserUpgrader.start(getContext(this), (): boolean => this.shortcutRoutingActive);
    this.openPendingShortcut();
    // 冷启动时小艺等入口先写好搜索词。Tabs 还没建，控制器切页签会被忽略，直接以发现页签为初始页并打开搜索层，
    // 搜索层首次挂载时自己取走搜索词。
    if ((AppStorage.get<string>('globalSearchPendingKeyword') || '').trim() && this.webParseEnabled) {
      this.currentIndex = this.exploreTabIndex();
      this.exploreTabMounted = true;
      this.openHomeSearchLayer();
    }
  }

  /** 上次给首页设系统栏时的深浅色（1 深 0 浅），-1 表示要重设；见 finishHomeTabSwitch。 */
  private homeBarsSyncedDark: number = -1;

  onPageShow(): void {
    // 书架重新可见：之后新建的封面恢复同步解码（关书落地时卡片重建不闪空图）。
    ShelfCoverDecode.setCovered(false);
    // 在后台就被卡片打开的书盖住了：那时没有 onPageHide，这里按从那一页返回算。
    if (RecentReadShortcut.takeHomeCovered()) this.homeHiddenByRoute = true;
    this.shortcutRoutingActive = true;
    // 后台来的请求通常在页面露出来之前就已跳走（RecentReadShortcut.routeUnclaimed）；
    // 那时没跳成的（拿不到路由等），页面重新可见时在这里补上。
    this.openPendingShortcut();
    hilog.info(0x0000, 'testTag', 'StartupTrace Index onPageShow %{public}d', Date.now());
    this.syncHomeSystemBars();
    if (this.carLayoutActive()) this.carHomeRefreshTick++;
    this.promptWebParseNotice();
    this.promptCrashReport();
    // 等首屏和书架刷新过去再查，不占冷启动的时间。
    setTimeout((): void => { this.promptDeviceLayoutChoice(); }, 1200);
    this.syncHomeHoldingHandTracking();
    // ReadBook is pushed over the retained Index route. Its final progress notification can arrive while the
    // bookshelf component is covered, so the storage watcher may already have been consumed before the route is
    // visible again. Publish a strictly monotonic refresh revision on page-show to force the retained shelf to
    // reload the committed Book snapshot without requiring a tab switch.
    if (this.currentIndex === 0) {
      const previousShelfUpdate = AppStorage.get<number>('shelfUpdateTime') || 0;
      AppStorage.setOrCreate('shelfUpdateTime', Math.max(Date.now(), previousShelfUpdate + 1));
      // 从阅读页、设置页等返回书架；应用从后台切回来不算。
      if (this.homeHiddenByRoute) this.shelfEnterTick++;
    }
    this.homeHiddenByRoute = false;
  }

  /** 网页解析开着但当前版本的须知还没同意（升级用户或须知改版）：每次启动提醒一次，同意或关闭后不再出现。 */
  promptWebParseNotice(): void {
    if (this.webParseNoticePrompted || AppStorage.get<boolean>('webParseNoticePending') !== true) return;
    this.webParseNoticePrompted = true;
    setTimeout((): void => {
      if (AppStorage.get<boolean>('webParseNoticePending') !== true || !this.shortcutRoutingActive) return;
      router.pushUrl({ url: 'pages/WebParseNotice', params: { mode: 'accept' } }).catch(() => {});
    }, 600);
  }

  /** 新设备第一次同步完、排版还没改过时问一次用哪台设备的排版；不用问时什么也不做。 */
  private async promptDeviceLayoutChoice(): Promise<void> {
    if (!this.shortcutRoutingActive || !!this.crashReportPendingNotice || AppStorage.get<boolean>('webParseNoticePending') === true ||
      this.layoutChoiceDialog.isOpen()) return;
    try {
      const choices = await DeviceLayoutFirstSyncChooser.choices(getContext(this));
      if (choices.length === 0 || !this.shortcutRoutingActive || this.layoutChoiceDialog.isOpen()) return;
      this.layoutChoices = choices;
      this.layoutChoiceDialog.open(this.getUIContext(), (): void => {
        this.deviceLayoutChoiceContent();
      }, {
        autoCancel: true,
        maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
        warnTag: '显示设备排版选择失败:',
        onDismiss: (): void => {
          DeviceLayoutFirstSyncChooser.skip(getContext(this)).catch(() => {});
        }
      });
    } catch (e) {
      console.warn('读取可选的设备排版失败:', e);
    }
  }

  @Builder
  deviceLayoutChoiceContent() {
    DeviceLayoutFirstSyncChooser({
      records: this.layoutChoices,
      onClose: (): void => this.layoutChoiceDialog.close(this.getUIContext())
    })
  }

  onCrashReportNoticeChanged(): void {
    this.promptCrashReport();
  }

  /** 上次闪退、卡死或在前台被系统结束：首页可见时提示一次，可直接打开那条记录；网页解析须知优先。 */
  promptCrashReport(): void {
    if (this.crashReportPrompting || !this.crashReportPendingNotice || !this.shortcutRoutingActive ||
      AppStorage.get<boolean>('webParseNoticePending') === true) return;
    this.crashReportPrompting = true;
    setTimeout((): void => {
      const id = this.crashReportPendingNotice;
      const summary = id && this.shortcutRoutingActive ? CrashReportStore.summaryOf(id) : null;
      if (summary === null) {
        this.crashReportPrompting = false;
        return;
      }
      CrashReportStore.clearPendingNotice();
      const title = summary.kind === 'freeze' ? '轻页上次卡住后被关闭' :
        (summary.kind === 'killed' ? '轻页上次在使用中被系统关闭' : '轻页上次意外退出了');
      ThemedDialog.showDialog(this.getUIContext(), {
        title: title,
        message: (summary.nativeLayoutOff ? '当时正在用“原生排版”，已自动关闭它，正文改回原来的排版方式；' +
          '想再用可以到“我的 › 实验室”打开。\n' : '') +
          '本机留下了一条崩溃记录。方便的话，可以把它分享给开发者帮助找到原因；' +
          '以后也能在“关于 › 交流与反馈 › 崩溃记录”里查看。',
        buttons: [
          { text: '知道了', color: ThemeRuntime.subTextColor(this.appDarkMode) },
          { text: '查看记录', color: ThemeRuntime.accentColor(this.appDarkMode) }
        ]
      }).then((result) => {
        if (result.index === 1) router.pushUrl({ url: 'pages/CrashReportDetail', params: { id: id } }).catch(() => {});
      }).catch(() => {}).finally(() => {
        this.crashReportPrompting = false;
      });
    }, 1200);
  }

  onAppDarkModeChanged(): void {
    this.clearHomeTabSwitch();
    this.hdsMaterialRenderBranch = !this.hdsMaterialRenderBranch;
    this.syncHomeSystemBars();
    this.preloadTtsPanelArtwork();
  }

  onLaunchShortcutChanged(): void {
    if (!this.shortcutRoutingActive) {
      return;
    }
    this.openPendingShortcut();
  }

  onPageHide(): void {
    // 被别的页面盖住后系统栏可能被改过，回来后切页签要照常重设。
    this.homeBarsSyncedDark = -1;
    this.shortcutRoutingActive = false;
    this.homeHiddenByRoute = Number(router.getLength()) > 1;
    // 被阅读页、设置页盖住时书架封面改后台解码，见 ShelfCoverDecode。
    ShelfCoverDecode.setCovered(this.homeHiddenByRoute);
    this.syncHomeHoldingHandTracking();
  }

  aboutToDisappear(): void {
    this.clearHomeTabSwitch();
    this.flatTabBarAnimator?.cancel();
    this.flatTabBarAnimator = null;
    this.shortcutRoutingActive = false;
    this.syncHomeHoldingHandTracking();
    this.stageRuntimeDisappearing = true;
    if (this.stageRuntimeAttachRetryId >= 0) clearTimeout(this.stageRuntimeAttachRetryId);
    this.stageRuntimeAttachRetryId = -1;
    BookSourceStageWebRuntime.get().clearResetHandler(this.stageRuntimeController);
    BookSourceStageWebRuntime.get().detach(this.stageRuntimeController);
  }

  private adoptStageRuntimeController(): void {
    if (this.stageRuntimeDisappearing) return;
    if (this.stageRuntimeAttachRetryId >= 0) clearTimeout(this.stageRuntimeAttachRetryId);
    this.stageRuntimeAttachRetryId = -1;
    BookSourceStageWebRuntime.get().attach(this.stageRuntimeController);
    BookSourceStageWebRuntime.get().setResetHandler((): void => this.resetStageRuntimeHost(),
      this.stageRuntimeController);
  }

  private scheduleStageRuntimeAttachFallback(attempt: number): void {
    if (this.stageRuntimeDisappearing) return;
    this.stageRuntimeAttachRetryId = setTimeout((): void => {
      if (this.stageRuntimeDisappearing) return;
      try {
        // A successful getWebId proves the controller is associated with a Web component. On
        // some routed/hidden Web nodes ArkWeb omits onControllerAttached — including nodes
        // rebuilt by resetStageRuntimeHost() — so treat this poll as the authoritative attach path.
        this.stageRuntimeController.getWebId();
        this.adoptStageRuntimeController();
        return;
      } catch (_) {}
      if (attempt < 100) this.scheduleStageRuntimeAttachFallback(attempt + 1);
    }, attempt === 0 ? 0 : 100);
  }

  resetStageRuntimeHost(): void {
    if (this.stageRuntimeResetScheduled) return;
    this.stageRuntimeResetScheduled = true;
    if (this.stageRuntimeAttachRetryId >= 0) clearTimeout(this.stageRuntimeAttachRetryId);
    this.stageRuntimeAttachRetryId = -1;
    const previous = this.stageRuntimeController;
    BookSourceStageWebRuntime.get().detach(previous);
    this.stageRuntimeMounted = false;
    // Let ArkUI commit the unmounted branch before constructing the replacement controller.
    setTimeout(() => {
      this.stageRuntimeController = new webview.WebviewController();
      this.stageRuntimeMounted = true;
      this.stageRuntimeResetScheduled = false;
      this.scheduleStageRuntimeAttachFallback(0);
    }, 50);
  }

  onSingleSourceSearchRequested(): void {
    const sourceUrl = AppStorage.get<string>('singleSourceSearchUrl') || '';
    if (!sourceUrl) {
      return;
    }
    if (!this.webParseEnabled) return;
    this.bookshelfMultiSelectActive = false;
    this.selectHomeTab(this.exploreTabIndex());
    this.openHomeSearchLayer();
    this.syncHomeSystemBars();
  }

  onGlobalSearchRequested(): void {
    const keyword = AppStorage.get<string>('globalSearchPendingKeyword') || '';
    if (!keyword.trim()) {
      return;
    }
    if (!this.webParseEnabled) return;
    this.bookshelfMultiSelectActive = false;
    this.selectHomeTab(this.exploreTabIndex());
    this.openHomeSearchLayer();
    this.syncHomeSystemBars();
  }

  openHomeSearchLayer(): void {
    this.exploreTabMounted = true;
    this.searchLayerMounted = true;
    if (!this.homeSearchActive) this.homeSearchActive = true;
  }

  onHomeSearchActiveChanged(): void {
    if (this.searchLayerFadeTimer >= 0) clearTimeout(this.searchLayerFadeTimer);
    this.searchLayerFadeTimer = -1;
    if (this.homeSearchActive) {
      this.exploreTabMounted = true;
      this.searchLayerMounted = true;
      this.searchLayerFading = false;
    } else {
      this.searchLayerFading = true;
      this.searchLayerFadeTimer = setTimeout((): void => {
        this.searchLayerFadeTimer = -1;
        this.searchLayerFading = false;
      }, Index.SEARCH_LAYER_FADE_DURATION);
    }
    try {
      // 冷启动时 aboutToAppear 里就会打开搜索层，那时底栏还没建好；建好后 onAppear 会再同步一次。
      this.syncBottomBarCollapse(true);
    } catch (e) {
    }
  }

  homeSearchLayerActive(): boolean {
    return this.homeSearchActive && this.homeTabIsActive(this.exploreTabIndex());
  }

  /** 书架多选和发现页的搜索层都是整页，底栏收起。 */
  homeTabBarHidden(): boolean {
    return this.bookshelfMultiSelectActive || this.homeSearchLayerActive() ||
      (this.mineSearchActive && this.currentIndex === this.mineTabIndex());
  }

  onSearchHeaderCollapseChange(progress: number): void {
    if (!Number.isFinite(progress)) return;
    this.searchHeaderCollapseProgress = Math.max(0, Math.min(1, progress));
    if (this.currentIndex === this.exploreTabIndex() && this.homeSearchActive) {
      this.syncBottomBarCollapse();
    }
  }

  /** 其他页面（如使用说明里的“去搜索”）退回首页时要求切到指定页签。 */
  onHomeTabRequested(): void {
    const requested = AppStorage.get<number>('homeTabRequestIndex') ?? -1;
    if (requested < 0 || requested > 3) {
      return;
    }
    // 请求方按书架/发现/我的三个页签编号，“我的”在有第四个页签时顺延；3 = 足迹页签（请求方先确认底栏开了足迹）。
    if (requested === 3 && this.extraTabId() !== HomeTabBarSettingsStore.EXTRA_FOOTPRINT) return;
    const index = requested === 3 ? this.extraTabIndex() :
      (requested === 2 ? this.mineTabIndex() : (requested === 1 ? this.exploreTabIndex() : requested));
    if (index < 0) return;
    this.bookshelfMultiSelectActive = false;
    this.selectHomeTab(index);
    this.syncHomeSystemBars();
  }

  onCurrentIndexChanged(): void {
    if (this.currentIndex === this.exploreTabIndex()) {
      this.exploreTabMounted = true;
    }
    if (this.currentIndex === 0) this.shelfEnterTick++;
    // 离开“我的”时设置搜索层随页签一起撤掉。
    if (this.currentIndex !== this.mineTabIndex() && this.mineSearchActive) this.mineSearchActive = false;
    // 书架保留列表与滚动位置，底栏沿用该页的收起进度；重建的第四个页签和“我的”重置。
    if (this.currentIndex > 0 && this.currentIndex !== this.exploreTabIndex()) {
      this.tabHeaderCollapseProgress[this.currentIndex] = 0;
    }
    this.syncBottomBarCollapse(true);
  }

  onTabHeaderCollapseChange(index: number, progress: number): void {
    if (!Number.isFinite(progress)) return;
    this.tabHeaderCollapseProgress[index] = Math.max(0, Math.min(1, progress));
    if (index === this.currentIndex && !(index === this.exploreTabIndex() && this.homeSearchActive)) {
      this.syncBottomBarCollapse();
    }
  }

  syncBottomBarCollapse(resetImmersiveState: boolean = false): void {
    this.bottomBarCollapseProgress = this.currentIndex === this.exploreTabIndex() && this.homeSearchActive ?
      this.searchHeaderCollapseProgress : (this.tabHeaderCollapseProgress[this.currentIndex] || 0);
    if (this.useFloatingTabs()) {
      // 收起、展开使用不同阈值，避免在临界位置来回收放。
      const threshold = !resetImmersiveState && this.immersiveTabBarHidden ? 0.25 : 0.5;
      const hidden = this.bottomBarCollapseProgress >= threshold;
      if (!resetImmersiveState && hidden === this.immersiveTabBarHidden) return;
      this.applyFloatingBarHidden(hidden);
    } else if (this.flatTabBarAutoHides()) {
      // 和悬浮底栏同一套阈值：收起、展开分开，停在临界位置时不来回抖。
      const threshold = !resetImmersiveState && this.flatTabBarHidden ? 0.25 : 0.5;
      this.setFlatTabBarHidden(this.bottomBarCollapseProgress >= threshold, resetImmersiveState);
    } else {
      // 平铺底栏默认固定显示，列表滚动时不收起。
      this.bottomBarCollapseProgress = 0;
      this.setFlatTabBarHidden(false, true, false);
    }
  }

  /** 平铺底栏滑出/滑回：整条连同导航条留白一起下移并淡出，内容区高度不变（滑动收起时底栏盖在页面上）。 */
  setFlatTabBarHidden(hidden: boolean, force: boolean = false, animated: boolean = true): void {
    if (!force && hidden === this.flatTabBarHidden) return;
    if (hidden !== this.flatTabBarHidden) {
      if (animated) {
        this.getUIContext().animateTo({ duration: Index.FLAT_TAB_BAR_SLIDE_DURATION, curve: Curve.Friction },
          (): void => {
            this.flatTabBarHidden = hidden;
          });
      } else {
        this.flatTabBarHidden = hidden;
      }
    }
    const target = hidden ? 1 : 0;
    if (this.flatTabBarAnimator) {
      this.flatTabBarAnimator.cancel();
      this.flatTabBarAnimator = null;
    }
    if (!animated || this.flatTabBarShift === target) {
      this.applyFlatTabBarShift(target);
      return;
    }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: Index.FLAT_TAB_BAR_SLIDE_DURATION, easing: 'friction', delay: 0, fill: 'forwards',
        direction: 'normal', iterations: 1, begin: this.flatTabBarShift, end: target
      });
      this.flatTabBarAnimator = animator;
      animator.onFrame = (value: number): void => {
        if (this.flatTabBarAnimator === animator) this.applyFlatTabBarShift(value);
      };
      animator.onFinish = (): void => {
        if (this.flatTabBarAnimator !== animator) return;
        this.flatTabBarAnimator = null;
        this.applyFlatTabBarShift(target);
      };
      animator.onCancel = (): void => {};
      animator.play();
    } catch (error) {
      this.flatTabBarAnimator = null;
      this.applyFlatTabBarShift(target);
    }
  }

  applyFlatTabBarShift(shift: number): void {
    this.flatTabBarShift = Math.max(0, Math.min(1, shift));
    try {
      // 切到悬浮底栏后平铺页签已卸载，控制器没有绑定对象，这时只记下状态。
      this.compatTabsController.setTabBarTranslate({ y: this.compatTabBarHeight() * this.flatTabBarShift });
      this.compatTabsController.setTabBarOpacity(1 - this.flatTabBarShift);
    } catch (error) {
    }
  }

  onFlatAutoHideChanged(): void {
    if (this.useFloatingTabs()) return;
    this.syncBottomBarCollapse(true);
  }

  onBookSourceExploreRefreshRequested(): void {
    if (this.bookSourceExploreRefreshNonce <= 0 || !this.webParseEnabled) return;
    this.bookshelfMultiSelectActive = false;
    this.selectHomeTab(this.exploreTabIndex());
    this.syncHomeSystemBars();
  }

  onThemeRevisionChanged(): void {
    this.clearHomeTabSwitch();
    this.hdsMaterialRenderBranch = !this.hdsMaterialRenderBranch;
    this.syncHomeSystemBars();
    this.preloadTtsPanelArtwork();
  }

  onCloudSyncDataChanged(): void {
    if (this.cloudSyncDebounceTimer >= 0) {
      clearTimeout(this.cloudSyncDebounceTimer);
    }
    this.cloudSyncDebounceTimer = setTimeout(() => {
      this.cloudSyncDebounceTimer = -1;
      CloudSyncCoordinator.syncAutomatically(
        getContext(this), CloudSyncCoordinator.TRIGGER_CHANGE).catch((error: Error) => {
        console.warn('数据变更后自动同步失败:', error);
      });
    }, 15 * 1000);
  }

  onGlobalTtsActiveChanged(): void {
    if (!this.globalTtsActive) {
      this.carListenOpen = false;
      this.showGlobalTtsCatalog = false;
      this.globalTtsMotionCtl.reset();
    } else {
      this.preloadTtsPanelArtwork();
    }
    // 伴生条出现或消失时重新套用底栏宽度和收起状态。
    this.syncBottomBarCollapse(true);
    this.syncHomeHoldingHandTracking();
  }

  /**
   * 宽屏上底栏贴握持手一侧；朗读时并成一行的页签圆钮也跟握持手左右（手机上也是）。
   * 手机上没在朗读时，底栏左、中、右三个位置重合，不用订阅。
   */
  private syncHomeHoldingHandTracking(): void {
    const wanted = this.smartGripEnabled && this.shortcutRoutingActive && this.useFloatingTabs() &&
      (this.globalTtsActive || !this.homeBarSidesCoincide()) &&
      canIUse('SystemCapability.MultimodalAwareness.Motion');
    if (wanted === this.homeHoldingHandSubscribed) return;
    try {
      if (wanted) {
        this.homeHoldingHandSubscribed = true;
        motion.on('holdingHandChanged', this.homeHoldingHandCallback);
      } else {
        this.homeHoldingHandSubscribed = false;
        // 只取消首页的回调，阅读页自己的订阅不受影响。
        motion.off('holdingHandChanged', this.homeHoldingHandCallback);
      }
    } catch (error) {
      this.homeHoldingHandSubscribed = false;
      console.warn('首页握姿感知不可用，页签圆钮保持在左侧:', error);
    }
  }

  private onHomeHoldingHandChanged(status: motion.HoldingHandStatus): void {
    if (!this.homeHoldingHandSubscribed) return;
    // 双手、未握持和未知都保留上次位置，放下手机时不来回跳。
    if (status !== motion.HoldingHandStatus.LEFT_HAND_HELD &&
      status !== motion.HoldingHandStatus.RIGHT_HAND_HELD) return;
    const side = status === motion.HoldingHandStatus.LEFT_HAND_HELD ? -1 : 1;
    if (side === this.globalTtsHandSide) return;
    this.getUIContext().animateTo({ duration: 280, curve: Curve.Friction }, (): void => {
      this.globalTtsHandSide = side;
    });
  }

  onBackPress(): boolean {
    if (this.showGlobalTtsCatalog) {
      this.closeGlobalTtsCatalog();
      return true;
    }
    if (this.globalTtsMotion.open) {
      this.closeGlobalTtsPanel();
      return true;
    }
    if (this.carListenOpen) {
      this.closeCarListen();
      return true;
    }
    // “我的”页的设置搜索层开着时，返回键先收起它。
    if (this.currentIndex === this.mineTabIndex() && this.mineSearchActive) {
      this.mineSearchActive = false;
      return true;
    }
    // 发现页的搜索层开着时，返回键先收起它回到发现内容。
    if (this.currentIndex === this.exploreTabIndex() && this.homeSearchActive) {
      this.homeSearchActive = false;
      return true;
    }
    // 发现页“榜单总览”点进了某个榜单时，返回键先回到总览。
    if (this.currentIndex === this.exploreTabIndex() && !this.carLayoutActive() &&
      AppStorage.get<boolean>('exploreOverviewDrillActive') &&
      AppStorage.get<string>('exploreResultLayout') === 'overview') {
      AppStorage.setOrCreate('exploreOverviewDrillActive', false);
      return true;
    }
    // 书架搜索栏开着时，返回键先清空关键词并收起它。
    if (this.currentIndex === 0 && AppStorage.get<boolean>('bookshelfSearchActive')) {
      AppStorage.setOrCreate('bookshelfSearchKeyword', '');
      AppStorage.setOrCreate('bookshelfSearchActive', false);
      return true;
    }
    if (this.carLayoutActive() && this.carSection !== 'car_home') {
      this.bookshelfMultiSelectActive = false;
      this.selectCarSection('car_home');
      return true;
    }
    if (this.currentIndex !== 0) {
      this.bookshelfMultiSelectActive = false;
      this.selectHomeTab(0);
      this.syncHomeSystemBars();
      return true;
    }
    if (this.currentIndex === 0 &&
      (this.bookshelfActiveGroupId > 0 || AppStorage.get<boolean>('bookshelfGroupTransitionActive'))) {
      AppStorage.setOrCreate('bookshelfGroupBackRequest',
        (AppStorage.get<number>('bookshelfGroupBackRequest') || 0) + 1);
      return true;
    }
    return false;
  }

  openGlobalTtsPanel(atOnce: boolean = false): void {
    if (!this.globalTtsActive) return;
    this.preloadTtsPanelArtwork();
    if (atOnce) this.globalTtsMotionCtl.openAtOnce();
    else this.globalTtsMotionCtl.open();
  }

  /** 伴生条往上拖、面板往下拉：只在静止时接（收着或完全展开）。 */
  ttsPanelDragGesture(): GestureType {
    return PanGesture({ direction: PanDirection.Vertical, distance: 8 })
      .onActionStart((): void => {
        if (this.showGlobalTtsCatalog || !this.globalTtsActive) return;
        if (!this.globalTtsMotion.shown) this.preloadTtsPanelArtwork();
        this.globalTtsMotionCtl.dragStart(true);
      })
      .onActionUpdate((event: GestureEvent): void => this.globalTtsMotionCtl.dragUpdate(event.offsetY))
      .onActionEnd((event: GestureEvent): void => {
        if (!this.globalTtsMotionCtl.dragEnd(event.velocityY)) this.showGlobalTtsCatalog = false;
      })
      .onActionCancel((): void => {
        this.globalTtsMotionCtl.dragEnd(0);
      });
  }

  /** 伴生条在时就把朗读面板插画按屏宽解码好，开面板那一帧不用再同步解码（见 TtsPanelArtworkCache）。 */
  private preloadTtsPanelArtwork(): void {
    if (!this.globalTtsActive) return;
    try {
      const style = TtsPanelThemeStyles.resolve(ThemeRuntime.ttsPanelThemeId(this.appDarkMode), this.appDarkMode);
      TtsPanelArtworkCache.preload(style.artwork, this.getUIContext().vp2px(this.globalTtsViewportWidth));
    } catch (error) {
      console.warn('预加载朗读面板插画失败:', error);
    }
  }

  /** 通知栏媒体控件、桌面卡片点进来，首页在最上层时，直接打开这里的听书面板，不再另开一个听书页叠在上面。 */
  onGlobalTtsPanelRequest(): void {
    const atOnce = AppStorage.get<boolean>('globalTtsPanelAtOnce') === true;
    AppStorage.setOrCreate('globalTtsPanelAtOnce', false);
    if (this.globalTtsPanelRequest <= 0 || !this.globalTtsActive) return;
    this.showGlobalTtsCatalog = false;
    if (this.carLayoutActive()) {
      this.openCarListen();
      return;
    }
    if (!this.globalTtsMotion.open) this.openGlobalTtsPanel(atOnce);
  }

  closeGlobalTtsPanel(): void {
    this.showGlobalTtsCatalog = false;
    this.globalTtsMotionCtl.close();
  }

  /**
   * 后台朗读的阅读页已离开路由栈，这里按书架直接打开的方式重新进入正文；
   * 新阅读页会作为镜像接上正在进行的朗读。
   */
  openGlobalTtsReader(): void {
    const bookUrl = AppStorage.get<string>('globalTtsBookUrl') || '';
    if (!bookUrl) {
      HdsFeedback.showToast('暂未获取到朗读中的书籍');
      return;
    }
    this.closeGlobalTtsPanel();
    ReaderOpenTrace.begin(bookUrl);
    AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', true);
    ReaderOpenTrace.mark(bookUrl, 'direct-open');
    ReaderOpenTrace.mark(bookUrl, 'route-requested');
    router.pushUrl({
      url: 'pages/ReadBook',
      params: {
        bookUrl: bookUrl,
        shelfBookOpening: 'false'
      }
    }).catch((error: Error) => {
      AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
      console.error('从朗读面板回到正文失败:', error);
      ReaderOpenTrace.cancel(bookUrl, 'route-failed');
    });
  }

  openGlobalTtsCatalog(): void {
    const titles = ReaderTtsFloatingSession.catalogTitles();
    if (titles.length === 0) {
      HdsFeedback.showToast('暂未获取到听书目录');
      return;
    }
    this.globalTtsCatalogSource.replace(this.globalTtsCatalogReverseOrder ? titles.slice().reverse() : titles);
    this.openGlobalTtsCatalogWithFreshCacheFlags();
  }

  /**
   * The shelf holds no chapter list of its own, so the cache snapshot is rebuilt
   * from the database before the sheet appears — otherwise the chips would show
   * whatever the publishing page last reported.
   */
  private openGlobalTtsCatalogWithFreshCacheFlags(): void {
    const ownerId = ReaderTtsFloatingSession.currentOwnerId();
    const bookUrl = AppStorage.get<string>('globalTtsBookUrl') || '';
    // 听视频的选集没有缓存标记；图文书的选集只列视频章，按位置套全部章节的标记也对不上。
    if (!ownerId || !bookUrl || this.globalTtsMode === 'video') {
      this.presentGlobalTtsCatalog();
      return;
    }
    // 有声书的"已下载"只看离线音频，正文缓存里的地址文本不算；由听书页重新读一次。
    const audioOffline = this.globalAudioOffline();
    if (audioOffline) {
      audioOffline.refresh().catch((error: Error) => console.warn('刷新听书目录下载标记失败:', error))
        .finally(() => this.presentGlobalTtsCatalog());
      return;
    }
    AppDatabase.getInstance().getBookChapters(bookUrl)
      .then((chapters: BookChapter[]): void => {
        ReaderTtsFloatingSession.updateCatalogCachedFlags(ownerId, this.chapterCachedFlagsOf(chapters));
        this.presentGlobalTtsCatalog();
      })
      .catch((error: Error) => {
        console.warn('刷新听书目录缓存标记失败:', error);
        this.presentGlobalTtsCatalog();
      });
  }

  private presentGlobalTtsCatalog(): void {
    animateTo({ duration: 280, curve: Curve.Friction }, () => {
      this.showGlobalTtsCatalog = true;
    });
    setTimeout(() => {
      if (!this.showGlobalTtsCatalog) return;
      try {
        this.globalTtsCatalogScroller.scrollToIndex(
          this.globalTtsCatalogDisplayIndex(ReaderTtsFloatingSession.catalogIndex()), false, ScrollAlign.CENTER);
      } catch (_) {}
    }, 0);
  }

  /**
   * Positional, to line up with how every publisher builds the titles array
   * (`chapters.map(title)`) — the rest of the reader treats array position as the
   * canonical chapter index too.
   */
  private chapterCachedFlagsOf(chapters: BookChapter[]): boolean[] {
    const flags: boolean[] = [];
    for (let index = 0; index < chapters.length; index++) {
      flags.push(chapters[index].cacheDate > 0);
    }
    return flags;
  }

  /** 听书会话发布的离线信息；朗读会话或没有发布时为 null。读修订号是为了让界面随它刷新。 */
  globalAudioOffline(): AudioOfflineCatalogInfo | null {
    return this.globalTtsCatalogRevision >= 0 && this.globalTtsMode === 'audio' ?
      ReaderTtsFloatingSession.audioOfflineInfo() : null;
  }

  onGlobalTtsCatalogRevisionChanged(): void {
    if (!this.showGlobalTtsCatalog) return;
    const titles = ReaderTtsFloatingSession.catalogTitles();
    if (titles.length === 0) return;
    // 重载后键里带的标记变了的行才会重建，下载完成的章节马上显示"已下载"。
    this.globalTtsCatalogSource.replace(this.globalTtsCatalogReverseOrder ? titles.slice().reverse() : titles);
  }

  closeGlobalTtsCatalog(): void {
    animateTo({ duration: 210, curve: Curve.EaseIn }, () => {
      this.showGlobalTtsCatalog = false;
    });
  }

  onGlobalTtsCatalogOrderChanged(): void {
    const titles = ReaderTtsFloatingSession.catalogTitles();
    if (titles.length === 0) return;
    this.globalTtsCatalogSource.replace(this.globalTtsCatalogReverseOrder ? titles.slice().reverse() : titles);
    this.scrollGlobalTtsCatalogToCurrent();
  }

  selectGlobalTtsCatalog(index: number): void {
    this.closeGlobalTtsCatalog();
    ReaderTtsFloatingSession.selectCatalogIndex(this.globalTtsCatalogCanonicalIndex(index));
  }

  globalTtsCatalogCanonicalIndex(displayIndex: number): number {
    const count = ReaderTtsFloatingSession.catalogCount();
    return this.globalTtsCatalogReverseOrder ? count - 1 - displayIndex : displayIndex;
  }

  globalTtsCatalogDisplayIndex(canonicalIndex: number): number {
    const count = ReaderTtsFloatingSession.catalogCount();
    return this.globalTtsCatalogReverseOrder ? count - 1 - canonicalIndex : canonicalIndex;
  }

  toggleGlobalTtsCatalogOrder(): void {
    this.globalTtsCatalogReverseOrder = !this.globalTtsCatalogReverseOrder;
  }

  scrollGlobalTtsCatalogToCurrent(): void {
    setTimeout(() => {
      if (!this.showGlobalTtsCatalog) return;
      try {
        this.globalTtsCatalogScroller.scrollToIndex(
          this.globalTtsCatalogDisplayIndex(ReaderTtsFloatingSession.catalogIndex()), false, ScrollAlign.CENTER);
      } catch (_) {}
    }, 0);
  }

  globalTtsCapsuleTransition(): TransitionEffect {
    const appear = TransitionEffect.scale({ x: 0.84, y: 0.84, centerX: '50%', centerY: '50%' })
      .combine(TransitionEffect.opacity(0))
      .animation({ duration: 240, curve: Curve.Friction });
    const disappear = TransitionEffect.scale({ x: 0.9, y: 0.9, centerX: '50%', centerY: '50%' })
      .combine(TransitionEffect.opacity(0))
      .animation({ duration: 170, curve: Curve.EaseIn });
    return TransitionEffect.asymmetric(appear, disappear);
  }

  globalTtsPanelTransition(): TransitionEffect {
    const appear = TransitionEffect.translate({ y: 52 })
      .combine(TransitionEffect.scale({ x: 0.985, y: 0.985, centerX: '50%', centerY: '100%' }))
      .combine(TransitionEffect.opacity(0))
      .animation({ duration: 300, curve: Curve.Friction });
    const disappear = TransitionEffect.translate({ y: 28 })
      .combine(TransitionEffect.scale({ x: 0.99, y: 0.99, centerX: '50%', centerY: '100%' }))
      .combine(TransitionEffect.opacity(0))
      .animation({ duration: 190, curve: Curve.EaseIn });
    return TransitionEffect.asymmetric(appear, disappear);
  }

  async openPendingShortcut(): Promise<void> {
    if (!RecentReadShortcut.isPending()) {
      return;
    }
    try {
      await RecentReadShortcut.openPending();
    } catch (e) {
      console.error('打开最近阅读快捷项失败:', e);
    }
  }

  // 阅读页关闭动画结束时交来的书架截图：重新显示的首页头几帧封面图还没加载，随后进度刷新又会重建卡片，
  // 这段时间把截图盖在最上层，刷新画出来后揭开；兜底最多盖 1.5 秒。
  @StorageLink('shelfReturnBackdrop') @Watch('onShelfReturnBackdropChanged') shelfReturnBackdrop: image.PixelMap | null = null;
  @StorageLink('shelfReturnRefreshNonce') @Watch('onShelfReturnRefreshed') shelfReturnRefreshNonce: number = 0;
  @State shelfReturnBackdropShown: boolean = false;
  private shelfReturnBackdropTimer: number = -1;

  onShelfReturnBackdropChanged(): void {
    if (!this.shelfReturnBackdrop) {
      this.shelfReturnBackdropShown = false;
      return;
    }
    // 书柜里转正的书自己接住了封面：这张截图里书还插在架上，盖上去封面会消失一下。截图由书架释放。
    if (AppStorage.get<boolean>('shelfReturnSelfDrawn') === true) return;
    this.shelfReturnBackdropShown = true;
    this.armShelfReturnBackdropDrop(1500);
  }

  onShelfReturnRefreshed(): void {
    // 刷新后的书架再给两帧把封面画出来。
    if (this.shelfReturnBackdropShown) this.armShelfReturnBackdropDrop(120);
  }

  private armShelfReturnBackdropDrop(delayMs: number): void {
    if (this.shelfReturnBackdropTimer >= 0) clearTimeout(this.shelfReturnBackdropTimer);
    this.shelfReturnBackdropTimer = setTimeout((): void => {
      this.shelfReturnBackdropTimer = -1;
      this.dropShelfReturnBackdropNow();
    }, delayMs);
  }

  /**
   * 手指一按下就揭开：截图不拦触摸，底下的分类 Swiper 会照常响应滑动，但画面还是静止的截图，
   * 揭开时已经切完，用户看到的就是"切换动画丢了"。按下即揭开，宁可偶尔看到一两帧封面重载。
   */
  private dropShelfReturnBackdropNow(): void {
    if (this.shelfReturnBackdropTimer >= 0) {
      clearTimeout(this.shelfReturnBackdropTimer);
      this.shelfReturnBackdropTimer = -1;
    }
    const backdrop = this.shelfReturnBackdrop;
    if (!this.shelfReturnBackdropShown && !backdrop) return;
    this.shelfReturnBackdropShown = false;
    this.shelfReturnBackdrop = null;
    // 这一帧可能还在画它，晚一点再释放。
    if (backdrop) setTimeout((): void => { backdrop.release().catch((): void => {}); }, 200);
  }

  pageTransition() {
    if (AppStorage.get<boolean>('shelfReaderDirectTransition') === true) {
      PageTransitionExit({ type: RouteType.Push, duration: 0 })
      PageTransitionEnter({ type: RouteType.Pop, duration: 0 })
    } else if (AudioSheetTransition.active()) {
      // 听书页从底部盖上来、再收下去，首页垫在下面不动。
      PageTransitionExit({ type: RouteType.Push, duration: AUDIO_SHEET_ENTER_DURATION }).opacity(1)
      PageTransitionEnter({ type: RouteType.Pop, duration: AUDIO_SHEET_EXIT_DURATION }).opacity(1)
    }
    if (RecentReadShortcut.isHomeCovered()) {
      // 从桌面卡片打开的书直接就位（写在最后，盖过上面的退出转场）；返回时的转场不变。
      PageTransitionExit({ type: RouteType.Push, duration: 0 })
    }
  }

  build() {
    Stack() {
      if (this.carLayoutActive()) {
        this.carShell()
      } else if (this.useFloatingTabs()) {
        if (this.hdsMaterialRenderBranch) {
          this.immersiveTabs()
        } else {
          this.immersiveTabs()
        }
      } else {
        this.compatTabs()
      }
      if (!this.carLayoutActive() && this.useFloatingTabs() && !this.homeTabBarHidden()) {
        // 底色、图标都从 ThemeRuntime 现取，换主题、切深浅色时跟页签容器一样换分支整个重建。
        if (this.hdsMaterialRenderBranch) {
          this.floatingTabBar()
        } else {
          this.floatingTabBar()
        }
      }
      if (this.globalTtsActive) {
        this.globalTtsPanelLayer()
      }
      if (this.globalTtsActive && !this.homeTabBarHidden() && !this.carLayoutActive()) {
        if (this.useFloatingTabs()) {
          this.globalTtsAccessory()
        } else {
          this.globalTtsCompatAccessory()
        }
      }
      if (this.globalTtsActive) {
        this.globalTtsFlyingCover()
      }
      // 朗读目录：系统半模态，挂在 1×1 节点上。
      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.globalTtsActive && (this.globalTtsMotion.open || this.carListenShown()) &&
          this.showGlobalTtsCatalog,
          this.globalTtsCatalogOverlay(), this.ttsCatalogSheetOptions())
      if (this.webHostsMounted && this.stageRuntimeMounted && WebRuntimeAvailability.isAvailable()) {
        Web({ src: 'about:blank', controller: this.stageRuntimeController })
          .width(1)
          // 隐藏的脚本运行环境，不参与焦点；安卓上 Web 拿到焦点会吞掉返回键。
          .focusable(false)
          .height(1)
          .opacity(0.01)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .mixedMode(MixedMode.All)
          .onControllerAttached(() => {
            this.adoptStageRuntimeController();
          })
          .onPageBegin(() => {
            BookSourceStageWebRuntime.get().setReady(false, this.stageRuntimeController);
          })
          .onPageEnd(() => {
            BookSourceStageWebRuntime.get().setReady(true, this.stageRuntimeController);
          })
      }
      if (this.webHostsMounted) {
        WebBookFetchRuntimeHost()
        // 书架后台下载有声书时，网页规则的音频地址要靠它解析；听书页打开时用听书页自己的。
        BookSourceAudioWebRuntimeHost()
      }
      if (this.shelfReturnBackdropShown && this.shelfReturnBackdrop) {
        Image(this.shelfReturnBackdrop)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .syncLoad(true)
          .draggable(false)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .hitTestBehavior(HitTestMode.None)
      }
    }
    // 阅读页关闭动画会对首页整张离屏截图垫在自己后面（见 ShelfCoverLocator）。
    .id('home_root')
    .width('100%')
    .height('100%')
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down && this.shelfReturnBackdropShown) this.dropShelfReturnBackdropNow();
    })
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = typeof newValue.width === 'number' ? newValue.width : Number.parseFloat(`${newValue.width}`);
      const height = typeof newValue.height === 'number' ? newValue.height : Number.parseFloat(`${newValue.height}`);
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.globalTtsViewportWidth) > 0.5) {
        this.globalTtsViewportWidth = width;
        // 旋转、折叠屏开合后宽窄屏可能变了，是否需要跟握持手也跟着变。
        this.syncHomeHoldingHandTracking();
        this.preloadTtsPanelArtwork();
      }
      if (Number.isFinite(height) && height > 0) this.globalTtsViewportHeight = height;
    })
  }

  /**
   * 自绘悬浮底栏，和朗读伴生条同一个材质组件（ReaderMaterialPanel），两条底色出自同一个公式。
   * 收起：有伴生条时收窄成当前页签的圆钮，伴生条同时落到旁边；没有时整条滑出屏幕底部。
   * 位置和宽高直接读状态：@Builder 按值传入的数字在状态变化后不会刷新。
   */
  @Builder
  floatingTabBar() {
    // 三层各管一件事：外层定位定尺寸，中层管收起/放出，内层管“跳一下”。
    // 动画进行中别的状态（切页签、宽度、握持手）让外层重新取值时，不会顺带把收放和上跳的动画打断。
    Column() {
      Column() {
        Stack() {
          ReaderMaterialPanel({
            panelWidth: this.floatingTabBarWidth(),
            panelHeight: Index.FLOATING_TAB_BAR_HEIGHT,
            cornerRadius: Index.FLOATING_TAB_BAR_HEIGHT / 2,
            darkMode: this.appDarkMode,
            fallbackColor: ThemeRuntime.cardColor(this.appDarkMode)
          }) {
            // 点击要挂在材质里面：材质底板是一个单页签 Tabs，挂在外层会被它的页签栏接走。
            // 按下时材质自己的光效在手指下亮一团光，这就是原来系统底栏的按压效果。
            Stack() {
              ForEach(this.homeTabIds(), (tabId: string, index: number) => {
                this.floatingTabHitArea(tabId, index)
              }, (tabId: string) => tabId)
            }
            .width('100%')
            .height('100%')
          }
          // 图标画在材质上面：放在材质里会被按压光一起提亮成一片白。
          Stack() {
            ForEach(this.homeTabIds(), (tabId: string, index: number) => {
              this.floatingTabItem(tabId, index)
            }, (tabId: string) => tabId)
          }
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.Transparent)
          .accessibilityLevel('no-hide-descendants')
        }
        .width('100%')
        .height('100%')
        .translate({ y: this.floatingTabBarLift })
        .scale({ x: this.floatingTabBarScaleX, y: this.floatingTabBarScaleY })
      }
      .width('100%')
      .height('100%')
      .translate({ y: this.floatingTabBarSlidAway() ? Index.FLOATING_TAB_BAR_HIDDEN_DROP : 0 })
      .scale(this.floatingTabBarSlidAway() ?
        { x: Index.FLOATING_TAB_BAR_HIDDEN_SCALE, y: Index.FLOATING_TAB_BAR_HIDDEN_SCALE } : { x: 1, y: 1 })
      .opacity(this.floatingTabBarSlidAway() ? 0 : 1)
    }
    .width(this.floatingTabBarWidth())
    .height(Index.FLOATING_TAB_BAR_HEIGHT)
    .position({ x: this.floatingTabBarLeft(), y: this.globalTtsTabBarTop() })
    .hitTestBehavior(this.floatingTabBarSlidAway() ? HitTestMode.None : HitTestMode.Default)
  }

  /** 缩成圆钮时文字收起高度，图标随之落到圆心。SVG 图标按选中态染色，位图保持原色。只画，不接触摸。 */
  @Builder
  floatingTabItem(tabId: string, index: number) {
    Column({ space: this.navigationHidesLabels() || this.globalTtsBarMerged ? 0 : AppSpacing.XXS }) {
      Image(this.navigationIcon(tabId, index))
        .width(this.navigationHidesLabels() ? 30 : 24)
        .height(this.navigationHidesLabels() ? 30 : 24)
        .fillColor(this.homeTabIsActive(index) ? this.tabBarActiveColor() : this.tabBarTextColor())
        .draggable(false)
      if (!this.navigationHidesLabels()) {
        Text(this.homeTabTitle(tabId))
          .fontSize(11)
          .lineHeight(14)
          .height(this.globalTtsBarMerged ? 0 : 14)
          .opacity(this.globalTtsBarMerged ? 0 : 1)
          .maxLines(1)
          .fontColor(this.homeTabIsActive(index) ? this.tabBarActiveColor() : this.tabBarTextColor())
      }
    }
    .width(this.floatingTabItemWidth())
    .height(Index.FLOATING_TAB_BAR_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .position({ x: this.floatingTabItemLeft(index), y: 0 })
    .opacity(this.floatingTabItemShown(index) ? 1 : 0)
    .scale(this.floatingTabItemShown(index) ? { x: 1, y: 1 } : { x: 0.6, y: 0.6 })
    .hitTestBehavior(HitTestMode.None)
  }

  /** 页签的点按区域，和上面画的图标同位置同大小。 */
  @Builder
  floatingTabHitArea(tabId: string, index: number) {
    Column()
      .width(this.floatingTabItemWidth())
      .height(Index.FLOATING_TAB_BAR_HEIGHT)
      .position({ x: this.floatingTabItemLeft(index), y: 0 })
      .hitTestBehavior(this.floatingTabItemShown(index) ? HitTestMode.Default : HitTestMode.None)
      .accessibilityText(this.globalTtsBarMerged ? '展开底栏' : this.homeTabTitle(tabId))
      .onTouch((event: TouchEvent) => this.onFloatingTabTouch(event))
      .onClick(() => this.onFloatingTabClick(index))
  }

  /**
   * 播放面板层：朗读开始就建好、隐藏着。外框从伴生条的位置长到全屏，面板内容始终按全屏排版，
   * 只随外框宽度整体缩放、贴外框底边，展开时不重新排版。下面垫一层书架压暗。
   */
  @Builder
  globalTtsPanelLayer() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Black)
      .opacity(TtsPanelMotionController.DIM_MAX * this.globalTtsMotion.progress)
      .visibility(this.globalTtsMotion.shown ? Visibility.Visible : Visibility.Hidden)
      .hitTestBehavior(HitTestMode.None)
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() {
        ReaderTtsPlayerPanel({
          hostDrivenMotion: true,
          stepInVisible: this.globalTtsMotion.stepIn,
          heroCoverHidden: !this.globalTtsMotion.resting,
          onHeroCoverMeasured: (x: number, y: number, width: number, height: number, radius: number): void =>
            this.globalTtsMotionCtl.onHeroMeasured(x, y, width, height, radius),
          darkMode: this.appDarkMode,
          accentColor: this.tabBarActiveColor(),
          playButtonColor: ThemeRuntime.buttonColor(this.appDarkMode),
          primaryTextColor: ThemeRuntime.primaryTextColor(this.appDarkMode),
          subTextColor: ThemeRuntime.subTextColor(this.appDarkMode),
          panelColor: ThemeRuntime.glassPanelColor(this.appDarkMode, '', 'panel'),
          backgroundThemeId: ThemeRuntime.ttsPanelThemeId(this.appDarkMode),
          topInset: this.statusBarHeight,
          bottomInset: this.navBarHeight,
          viewportHeight: this.globalTtsViewportHeight,
          motionSettled: this.globalTtsMotion.settled,
          onClose: () => this.closeGlobalTtsPanel(),
          onOpenCatalog: () => this.openGlobalTtsCatalog(),
          hostDownloadAvailable: this.globalAudioOffline() !== null,
          hostOnShelf: this.globalAudioOffline()?.onShelf ?? true,
          onAddToShelf: () => this.globalAudioOffline()?.addToShelf(),
          onOpenDownload: () => this.globalAudioOffline()?.openDownload(this.getUIContext()),
          showOpenReader: this.globalTtsMode !== 'audio' && this.globalTtsMode !== 'video',
          onOpenReader: () => this.openGlobalTtsReader()
        })
      }
      .width(this.globalTtsViewportWidth)
      .height(this.globalTtsViewportHeight)
      .scale({
        x: this.globalTtsPanelScale(),
        y: this.globalTtsPanelScale(),
        centerX: 0,
        centerY: this.globalTtsViewportHeight
      })
      .translate({ y: this.globalTtsPanelBoxHeight() - this.globalTtsViewportHeight })
    }
    .width(this.globalTtsPanelBoxWidth())
    .height(this.globalTtsPanelBoxHeight())
    .position({ x: this.globalTtsPanelBoxLeft(), y: this.globalTtsPanelBoxTop() })
    .borderRadius(this.globalTtsPanelBoxRadius())
    .clip(true)
    .visibility(this.globalTtsMotion.shown ? Visibility.Visible : Visibility.Hidden)
    .gesture(this.ttsPanelDragGesture())
  }

  globalTtsPanelLerp(from: number, to: number): number {
    return TtsPanelMotionController.lerp(from, to, this.globalTtsMotion.progress);
  }

  globalTtsPanelBoxLeft(): number {
    return this.globalTtsPanelLerp(this.globalTtsAccessoryLeft(), 0);
  }

  globalTtsPanelBoxTop(): number {
    return this.globalTtsPanelLerp(this.globalTtsAccessoryTop(), 0);
  }

  globalTtsPanelBoxWidth(): number {
    return this.globalTtsPanelLerp(this.globalTtsAccessoryWidth(), this.globalTtsViewportWidth);
  }

  globalTtsPanelBoxHeight(): number {
    return this.globalTtsPanelLerp(this.globalTtsAccessoryHeight(), this.globalTtsViewportHeight);
  }

  globalTtsPanelBoxRadius(): number {
    return this.globalTtsPanelLerp(this.globalTtsAccessoryHeight() / 2, 0);
  }

  /** 内容按外框宽度缩放：和外框尺寸一样随进度线性变化，弹簧插值时不会和外框错开。 */
  globalTtsPanelScale(): number {
    return this.globalTtsViewportWidth > 0 ? this.globalTtsPanelBoxWidth() / this.globalTtsViewportWidth : 1;
  }

  /**
   * 飞行封面：从伴生条的圆盘飞到面板里的封面。展开、收起、拖动期间显示，完全展开停住后交还面板自己的封面。
   * 一直挂着只切显隐，封面图不用每次重新加载。
   */
  @Builder
  globalTtsFlyingCover() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.globalTtsBookUrl) {
        BookCover({
          bookUrl: this.globalTtsBookUrl,
          name: this.globalTtsBookName,
          placeholderColor: this.tabBarActiveColor(),
          cornerRadius: 0,
          // 圆盘里不画主题边框，飞到面板封面的过程中再渐显出来，落地时和面板自己的封面接上。
          themeFrameOpacity: this.globalTtsPanelLerp(0, 1),
          decodeWidth: 168,
          decodeHeight: 224
        })
      } else {
        Text((this.globalTtsBookName || '书').substring(0, 1))
          .fontSize(16)
          .fontColor(ThemeRuntime.onFillColor(this.tabBarActiveColor()))
      }
    }
    .width(this.globalTtsPanelLerp(HomeTtsAccessory.DISC_SIZE, this.globalTtsMotion.heroWidth))
    .height(this.globalTtsPanelLerp(HomeTtsAccessory.DISC_SIZE, this.globalTtsMotion.heroHeight))
    .position({
      x: this.globalTtsPanelLerp(this.globalTtsDiscLeft(), this.globalTtsMotion.heroX),
      y: this.globalTtsPanelLerp(this.globalTtsDiscTop(), this.globalTtsMotion.heroY)
    })
    .borderRadius(this.globalTtsPanelLerp(HomeTtsAccessory.DISC_SIZE / 2, this.globalTtsMotion.heroRadius))
    .clip(true)
    .backgroundColor(this.globalTtsBookUrl ? ThemeRuntime.inputColor(this.appDarkMode) : this.tabBarActiveColor())
    .visibility(this.globalTtsFlyingCoverShown() ? Visibility.Visible : Visibility.Hidden)
    .hitTestBehavior(HitTestMode.None)
  }

  globalTtsFlyingCoverShown(): boolean {
    return this.globalTtsMotion.shown && !this.globalTtsMotion.resting && this.globalTtsMotion.heroWidth > 0;
  }

  /** 伴生条里圆盘的位置：左侧留 AppSpacing.SM，垂直居中。 */
  globalTtsDiscLeft(): number {
    return this.globalTtsAccessoryLeft() + AppSpacing.SM;
  }

  globalTtsDiscTop(): number {
    return this.globalTtsAccessoryTop() + (this.globalTtsAccessoryHeight() - HomeTtsAccessory.DISC_SIZE) / 2;
  }

  /**
   * 伴生条本体；悬浮底栏与旧底栏共用。展开播放面板时它浮在面板外框上面先淡出，封面交给飞行封面；
   * 面板完全展开后藏起来，不占触摸。可以按住往上拖出面板。
   * 位置和宽高必须在这里直接读状态：@Builder 按值传入的数字在状态变化后不会刷新。
   * 三层各管一段动画，互不打断：外层定横向位置和宽度，从上方的位置一直盖到底栏那一行（不接触摸）；
   * 中层管高度和落进那一行的位移；内层管跟着底栏“跳一下”。
   */
  @Builder
  globalTtsAccessory() {
    Column() {
      Column() {
        Column() {
          ReaderMaterialPanel({
            panelWidth: this.globalTtsAccessoryWidth(),
            panelHeight: this.globalTtsAccessoryHeight(),
            cornerRadius: this.globalTtsAccessoryHeight() / 2,
            darkMode: this.appDarkMode,
            fallbackColor: ThemeRuntime.cardColor(this.appDarkMode)
          }) {
            HomeTtsAccessory({
              accentColor: this.tabBarActiveColor(),
              coverBackdropColor: ThemeRuntime.inputColor(this.appDarkMode),
              textColor: ThemeRuntime.primaryTextColor(this.appDarkMode),
              subTextColor: ThemeRuntime.subTextColor(this.appDarkMode),
              trackColor: ThemeRuntime.hairlineColor(this.appDarkMode),
              coverHidden: this.globalTtsMotion.shown && this.globalTtsMotion.heroWidth > 0,
              onOpen: (): void => this.openGlobalTtsPanel()
            })
          }
        }
        .width('100%')
        .height('100%')
        .translate({ y: this.globalTtsAccessoryLift })
        .scale({ x: this.globalTtsAccessoryScaleX, y: this.globalTtsAccessoryScaleY })
      }
      .width('100%')
      .height(this.globalTtsAccessoryHeight())
      .borderRadius(this.globalTtsAccessoryHeight() / 2)
      .translate({ y: this.globalTtsAccessoryDropOffset() })
      .enabled(!this.globalTtsMotion.shown || this.globalTtsMotionCtl.isDragging())
      .gesture(this.ttsPanelDragGesture())
    }
    .width(this.globalTtsAccessoryWidth())
    .height(this.globalTtsAccessorySpanHeight())
    .position({ x: this.globalTtsAccessoryLeft(), y: this.globalTtsAccessorySlotTop() })
    .hitTestBehavior(HitTestMode.Transparent)
    .opacity(this.globalTtsMotion.sourceFade)
    .visibility(this.globalTtsMotion.resting ? Visibility.Hidden : Visibility.Visible)
  }

  /** 平铺底栏：贴在底栏正上方、左右与底栏对齐；底栏滑动收起时伴生条落到导航条上方。 */
  @Builder
  globalTtsCompatAccessory() {
    Stack() {
      this.globalTtsAccessory()
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  compatTabBarHeight(): number {
    return Index.FLAT_TAB_BAR_HEIGHT + this.compatTabSafeHeight();
  }

  currentHomeTabId(): string {
    return this.homeTabIdAt(this.currentIndex);
  }

  homeTabIdAt(index: number): string {
    if (index === this.exploreTabIndex()) return 'explore';
    if (index === this.mineTabIndex()) return 'mine';
    if (index === this.extraTabIndex()) return this.extraTabId();
    return 'bookshelf';
  }

  /** 有伴生条时底栏和伴生条用同一个宽度，左右对齐。 */
  globalTtsRowWidth(): number {
    return Math.max(0, Math.min(Index.ACCESSORY_MAX_WIDTH,
      this.globalTtsViewportWidth - Index.ACCESSORY_SIDE_MARGIN * 2));
  }

  /**
   * 底栏这一行的左边。打开智感握姿时，宽屏上悬浮底栏和伴生条那一行贴到握持手一侧，边距 16；
   * 手机上这一行本来就是屏宽减两侧边距，三种结果相同。
   */
  globalTtsRowLeft(): number {
    return this.homeBarLeftFor(this.globalTtsHandSide, this.globalTtsRowWidth());
  }

  /** 宽为 width 的底栏贴在 side 一侧（-1 左、1 右、0 居中）时的左边；窄屏或没开智感握姿时一律居中。 */
  homeBarLeftFor(side: number, width: number): number {
    const free = Math.max(0, this.globalTtsViewportWidth - width);
    if (!this.globalTtsFollowsHand() || side === 0 || this.homeBarSidesCoincide()) return free / 2;
    return side < 0 ? Math.min(Index.ACCESSORY_SIDE_MARGIN, free / 2) :
      Math.max(free / 2, free - Index.ACCESSORY_SIDE_MARGIN);
  }

  /** 悬浮底栏会不会跟手（平铺底栏不跟）。 */
  globalTtsFollowsHand(): boolean {
    return this.smartGripEnabled && this.useFloatingTabs();
  }

  /** 屏宽只容得下一条伴生条时（手机）不跟手：自适应宽度下底栏虽然窄，也不左右挪。 */
  homeBarSidesCoincide(): boolean {
    return this.globalTtsViewportWidth - this.globalTtsRowWidth() <= Index.ACCESSORY_SIDE_MARGIN * 2 + 1;
  }

  immersiveTabsKey(): string {
    return `home_immersive_tabs_${this.themeRevision}_${this.appDarkMode ? 'dark' : 'light'}_${this.extraTabId()}_${this.webParseEnabled ? 'web' : 'local'}`;
  }

  // HdsTabs 要的是系统包里的类型。platform/Hds 在鸿蒙上转出的就是它，这处转换不改变任何值；
  // 安卓上 platform/Hds 是替身，类型对不上，但那里不会走到 HdsTabs 分支。
  kitTabsController(): KitTabsController {
    return this.immersiveTabsController as Object as KitTabsController;
  }

  /** 悬浮底栏展开时的宽度：朗读时或关了“自适应宽度”和伴生条同宽；否则按页签数定宽，不超过伴生条。 */
  floatingTabBarExpandedWidth(): number {
    const rowWidth = this.globalTtsRowWidth();
    if (this.globalTtsActive || !this.homeTabBarFloatingAdaptive) return rowWidth;
    return Math.min(rowWidth,
      this.homeTabIds().length * Index.FLOATING_TAB_ITEM_WIDTH + Index.FLOATING_TAB_BAR_PADDING * 2);
  }

  /** 缩成圆钮时就是圆钮大小。 */
  floatingTabBarWidth(): number {
    return this.globalTtsBarMerged ? Index.FLOATING_TAB_BAR_HEIGHT : this.floatingTabBarExpandedWidth();
  }

  floatingTabBarLeft(): number {
    return this.globalTtsBarMerged ? this.globalTtsTabButtonLeft() :
      this.homeBarLeftFor(this.globalTtsHandSide, this.floatingTabBarExpandedWidth());
  }

  /** 没有伴生条时，收起是整条滑出屏幕底部。 */
  floatingTabBarSlidAway(): boolean {
    return this.immersiveTabBarHidden && !this.globalTtsBarMerged;
  }

  floatingTabItemWidth(): number {
    const count = Math.max(1, this.homeTabIds().length);
    return Math.max(0, this.floatingTabBarExpandedWidth() - Index.FLOATING_TAB_BAR_PADDING * 2) / count;
  }

  /** 页签在底栏里的横向位置：展开时均分；缩成圆钮时当前页签落到圆心，其余向它收拢。 */
  floatingTabItemLeft(index: number): number {
    const itemWidth = this.floatingTabItemWidth();
    if (!this.globalTtsBarMerged) return Index.FLOATING_TAB_BAR_PADDING + index * itemWidth;
    return Index.FLOATING_TAB_BAR_HEIGHT / 2 - itemWidth / 2 +
      (index - this.currentIndex) * Index.FLOATING_TAB_GATHER_STEP;
  }

  /** 缩成圆钮时只留当前页签。 */
  floatingTabItemShown(index: number): boolean {
    return !this.globalTtsBarMerged || index === this.currentIndex;
  }

  onFloatingTabClick(index: number): void {
    if (this.globalTtsBarMerged) {
      this.expandHomeTabBarFromMerged();
      return;
    }
    this.selectHomeTab(index);
  }

  /** 松手就跳，不等点击判定，和原来系统底栏一样快。缩成圆钮时点开另有展开动画。 */
  private onFloatingTabTouch(event: TouchEvent): void {
    if (event.type === TouchType.Up && !this.globalTtsBarMerged) this.playFloatingTabBarHop();
  }

  /**
   * 点页签松手后整条底栏上跳、略收窄拉高，再落回并略压过头。点当前页签也跳。
   * 有伴生条时它晚 30ms 跟着跳 13vp，像叠在一起的一摞被颠了一下；跳得比底栏少，两条之间始终留着缝。
   */
  private playFloatingTabBarHop(): void {
    if (this.globalTtsActive) {
      this.getUIContext().keyframeAnimateTo({ iterations: 1, delay: 30 }, [
        {
          duration: 210, curve: Curve.Friction, event: (): void => {
            this.globalTtsAccessoryLift = -13;
            this.globalTtsAccessoryScaleX = 0.97;
            this.globalTtsAccessoryScaleY = 1.03;
          }
        },
        {
          duration: 180, curve: Curve.EaseInOut, event: (): void => {
            this.globalTtsAccessoryLift = 0.8;
            this.globalTtsAccessoryScaleX = 1;
            this.globalTtsAccessoryScaleY = 1;
          }
        },
        {
          duration: 100, curve: Curve.EaseOut, event: (): void => {
            this.globalTtsAccessoryLift = 0;
          }
        }
      ]);
    }
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      {
        duration: 210, curve: Curve.Friction, event: (): void => {
          this.floatingTabBarLift = -Index.FLOATING_TAB_BAR_HOP;
          this.floatingTabBarScaleX = 0.95;
          this.floatingTabBarScaleY = 1.05;
        }
      },
      {
        duration: 180, curve: Curve.EaseInOut, event: (): void => {
          this.floatingTabBarLift = 0.8;
          this.floatingTabBarScaleX = 1;
          this.floatingTabBarScaleY = 1;
        }
      },
      {
        duration: 100, curve: Curve.EaseOut, event: (): void => {
          this.floatingTabBarLift = 0;
        }
      }
    ]);
  }

  globalTtsTabBarTop(): number {
    return this.globalTtsViewportHeight - this.floatingBarBottomMargin() - Index.FLOATING_TAB_BAR_HEIGHT;
  }

  globalTtsAccessoryWidth(): number {
    if (!this.useFloatingTabs()) {
      return Math.max(0, this.globalTtsViewportWidth - Index.COMPAT_ACCESSORY_MARGIN * 2);
    }
    return this.globalTtsAccessoryDocked ?
      Math.max(0, this.globalTtsRowWidth() - Index.FLOATING_TAB_BAR_HEIGHT - Index.ACCESSORY_GAP) :
      this.globalTtsRowWidth();
  }

  globalTtsAccessoryHeight(): number {
    if (!this.useFloatingTabs()) return Index.COMPAT_ACCESSORY_HEIGHT;
    return this.globalTtsAccessoryDocked ? Index.FLOATING_TAB_BAR_HEIGHT : Index.ACCESSORY_HEIGHT;
  }

  globalTtsAccessoryLeft(): number {
    if (!this.useFloatingTabs()) return Index.COMPAT_ACCESSORY_MARGIN;
    if (this.globalTtsAccessoryDocked && this.globalTtsHandSide <= 0) {
      return this.globalTtsRowLeft() + Index.FLOATING_TAB_BAR_HEIGHT + Index.ACCESSORY_GAP;
    }
    return this.globalTtsRowLeft();
  }

  globalTtsAccessoryTop(): number {
    if (!this.useFloatingTabs()) {
      const barHeight = this.flatTabBarHidden ? this.compatTabSafeHeight() : this.compatTabBarHeight();
      return this.globalTtsViewportHeight - barHeight - Index.COMPAT_ACCESSORY_HEIGHT - Index.COMPAT_ACCESSORY_MARGIN;
    }
    return this.globalTtsAccessorySlotTop() + this.globalTtsAccessoryDropOffset();
  }

  /** 伴生条在底栏上方时的顶边；外层容器从这里一直盖到底栏那一行。 */
  globalTtsAccessorySlotTop(): number {
    if (!this.useFloatingTabs()) return this.globalTtsAccessoryTop();
    return this.globalTtsTabBarTop() - Index.ACCESSORY_GAP - Index.ACCESSORY_HEIGHT;
  }

  globalTtsAccessorySpanHeight(): number {
    if (!this.useFloatingTabs()) return this.globalTtsAccessoryHeight();
    return Index.ACCESSORY_HEIGHT + Index.ACCESSORY_GAP + Index.FLOATING_TAB_BAR_HEIGHT;
  }

  /** 落进底栏那一行的位移：上方位置到底栏顶边正好是间隙加伴生条高。 */
  globalTtsAccessoryDropOffset(): number {
    if (!this.useFloatingTabs()) return 0;
    return this.globalTtsAccessoryDrop * (Index.ACCESSORY_GAP + Index.ACCESSORY_HEIGHT);
  }

  globalTtsTabButtonLeft(): number {
    return this.globalTtsHandSide > 0 ?
      this.globalTtsRowLeft() + this.globalTtsRowWidth() - Index.FLOATING_TAB_BAR_HEIGHT : this.globalTtsRowLeft();
  }

  /** 点圆钮：放出底栏、伴生条回到上方，下次滚过阈值再收。 */
  expandHomeTabBarFromMerged(): void {
    this.applyFloatingBarHidden(false);
  }

  /**
   * 悬浮底栏收起/放出。底栏和伴生条都是自绘的：有伴生条时底栏收窄成当前页签的圆钮，伴生条并进那一行；
   * 没有伴生条时底栏缩小、下沉并淡出。收起前先上跳一下，放出时冲过原位再落回。
   * 关键帧的状态在调用时就已写好（延时只推迟画面），动画途中再滚动也不会重复触发。
   */
  private applyFloatingBarHidden(hidden: boolean): void {
    const merged = hidden && this.globalTtsActive;
    if (hidden === this.immersiveTabBarHidden && merged === this.globalTtsBarMerged) return;
    const ui = this.getUIContext();
    const now = Date.now();
    if (hidden !== this.immersiveTabBarHidden && now < this.floatingBarMotionUntil) {
      // 上一段收放还没播完就要反过来（快速上下滑）：不再从头播上跳，从当前画面用弹簧直接回到目标。
      this.floatingBarMotionUntil = 0;
      this.settleFloatingBar(hidden, merged, curves.springMotion(0.36, 0.9));
      return;
    }
    if (hidden && !this.immersiveTabBarHidden) {
      this.floatingBarMotionUntil = now + (merged ? 670 : 310);
      ui.keyframeAnimateTo({ iterations: 1 }, [
        {
          duration: 210, curve: Curve.FastOutSlowIn, event: (): void => {
            this.floatingTabBarLift = -Index.FLOATING_TAB_BAR_HIDE_HOP;
            this.floatingTabBarScaleX = 0.93;
            this.floatingTabBarScaleY = 1;
          }
        },
        {
          // 缩成圆钮要收的宽度多，给长一点；整条收起是很快地缩小沉下去。
          duration: merged ? 280 : 100, curve: merged ? Curve.Friction : Curve.EaseIn, event: (): void => {
            this.floatingTabBarLift = 0;
            this.floatingTabBarScaleX = 1;
            this.floatingTabBarScaleY = 1;
            this.immersiveTabBarHidden = true;
            this.globalTtsBarMerged = merged;
          }
        }
      ]);
      if (merged) this.dockGlobalTtsAccessory();
      return;
    }
    if (!hidden) {
      // 从圆钮放出：伴生条先升起，底栏晚 150ms 再从圆钮里撑开，免得从伴生条底下穿过去。
      const fromMerged = this.globalTtsBarMerged;
      this.floatingBarMotionUntil = now + (fromMerged ? 580 : 410);
      if (fromMerged) this.undockGlobalTtsAccessory();
      ui.keyframeAnimateTo({ iterations: 1, delay: fromMerged ? 150 : 0 }, [
        {
          // 原来的放出是近乎匀速地长大上升，到位时正好冲到最高。
          duration: fromMerged ? 240 : 220, curve: Curve.EaseOut, event: (): void => {
            this.immersiveTabBarHidden = false;
            this.globalTtsBarMerged = false;
            this.floatingTabBarLift = fromMerged ? -13 : -Index.FLOATING_TAB_BAR_HOP;
            this.floatingTabBarScaleX = 1;
            this.floatingTabBarScaleY = 1.05;
          }
        },
        {
          duration: 190, curve: Curve.EaseInOut, event: (): void => {
            this.floatingTabBarLift = 0;
            this.floatingTabBarScaleY = 1;
          }
        }
      ]);
      return;
    }
    // 已收起时朗读开始或停止：圆钮与整条收起之间直接过渡。
    this.settleFloatingBar(hidden, merged, Curve.Friction, 320);
  }

  /** 底栏和伴生条一段动画直接到收起/放出的最终状态，不带上跳。 */
  private settleFloatingBar(hidden: boolean, merged: boolean, curve: Curve | ICurve, duration?: number): void {
    this.getUIContext().animateTo({ duration: duration, curve: curve }, (): void => {
      this.immersiveTabBarHidden = hidden;
      this.floatingTabBarLift = 0;
      this.floatingTabBarScaleX = 1;
      this.floatingTabBarScaleY = 1;
      this.globalTtsBarMerged = merged;
      this.globalTtsAccessoryDocked = merged;
      this.globalTtsAccessoryDrop = merged ? 1 : 0;
      this.globalTtsAccessoryLift = 0;
      this.globalTtsAccessoryScaleX = 1;
      this.globalTtsAccessoryScaleY = 1;
    });
  }

  /**
   * 收起时伴生条并进底栏那一行，时间都从收起开始算：晚 30ms 跟底栏一起往上跳，停在高处等底栏缩成圆钮；
   * 230ms 起让出圆钮的位置、改成圆钮的高度，350ms 起加速落进那一行，落地压扁一点再弹回。
   */
  private dockGlobalTtsAccessory(): void {
    const ui = this.getUIContext();
    ui.keyframeAnimateTo({ iterations: 1, delay: 30 }, [
      {
        duration: 210, curve: Curve.FastOutSlowIn, event: (): void => {
          this.globalTtsAccessoryLift = -10;
          this.globalTtsAccessoryScaleX = 0.97;
          this.globalTtsAccessoryScaleY = 1;
        }
      },
      {
        // 停在跳起的高度，等底栏让开。
        duration: 110, curve: Curve.Linear, event: (): void => {
          this.globalTtsAccessoryLift = -10;
        }
      },
      {
        duration: 220, curve: Curve.EaseIn, event: (): void => {
          this.globalTtsAccessoryLift = 3;
          this.globalTtsAccessoryScaleX = 1;
        }
      },
      {
        duration: 80, curve: Curve.EaseOut, event: (): void => {
          this.globalTtsAccessoryLift = 1;
          this.globalTtsAccessoryScaleY = 0.95;
        }
      },
      {
        duration: 160, curve: Curve.EaseInOut, event: (): void => {
          this.globalTtsAccessoryLift = 0;
          this.globalTtsAccessoryScaleY = 1;
        }
      }
    ]);
    ui.animateTo({ delay: 230, duration: 240, curve: Curve.Friction }, (): void => {
      this.globalTtsAccessoryDocked = true;
    });
    ui.animateTo({ delay: 350, duration: 220, curve: Curve.EaseIn }, (): void => {
      this.globalTtsAccessoryDrop = 1;
    });
  }

  /** 从圆钮放出时伴生条先升回上方并略冲过头，升过底栏顶后再让回横向位置。 */
  private undockGlobalTtsAccessory(): void {
    const ui = this.getUIContext();
    ui.animateTo({ duration: 240, curve: Curve.EaseOut }, (): void => {
      this.globalTtsAccessoryDrop = 0;
    });
    ui.animateTo({ delay: 100, duration: 240, curve: Curve.FastOutSlowIn }, (): void => {
      this.globalTtsAccessoryDocked = false;
    });
    ui.keyframeAnimateTo({ iterations: 1 }, [
      {
        duration: 240, curve: Curve.EaseOut, event: (): void => {
          this.globalTtsAccessoryLift = -9;
          this.globalTtsAccessoryScaleX = 1;
          this.globalTtsAccessoryScaleY = 1;
        }
      },
      {
        duration: 120, curve: Curve.Linear, event: (): void => {
          this.globalTtsAccessoryLift = -9;
        }
      },
      {
        duration: 200, curve: Curve.EaseInOut, event: (): void => {
          this.globalTtsAccessoryLift = 0;
        }
      }
    ]);
  }

  @Builder
  globalTtsCatalogOverlay() {
    TtsCatalogSheet({
      bookUrl: this.globalTtsBookUrl,
      darkMode: this.appDarkMode,
      accentColor: this.tabBarActiveColor(),
      primaryTextColor: ThemeRuntime.primaryTextColor(this.appDarkMode),
      subTextColor: ThemeRuntime.subTextColor(this.appDarkMode),
      controlIconColor: ThemeRuntime.primaryTextColor(this.appDarkMode),
      bookName: this.globalTtsBookName,
      bookInitial: this.globalTtsCatalogInitial(),
      cover: this.globalTtsCover,
      // 听书页发布了作者就显示作者，与听书页的目录一致；朗读会话只有书名和封面，退回正在读的章节。
      bookSubtitle: this.globalAudioOffline()?.author || this.globalTtsChapterTitle,
      cachedLabel: this.globalAudioOffline()?.cachedLabel || '已缓存',
      noteText: this.globalAudioOffline()?.summary || '',
      actionLabel: this.globalAudioOffline() !== null ? '下载' : '',
      onAction: () => this.globalAudioOffline()?.openDownload(this.getUIContext()),
      onLongPress: this.globalAudioOffline() !== null ? (displayIndex: number): void => {
        this.globalAudioOffline()?.chapterAction(this.getUIContext(), this.globalTtsCatalogCanonicalIndex(displayIndex));
      } : null,
      count: ReaderTtsFloatingSession.catalogCount(),
      currentDisplayIndex: this.globalTtsCatalogDisplayIndex(ReaderTtsFloatingSession.catalogIndex()),
      reverseOrder: this.globalTtsCatalogReverseOrder,
      bottomInset: this.navBarHeight,
      viewportHeight: this.globalTtsViewportHeight,
      scroller: this.globalTtsCatalogScroller,
      source: this.globalTtsCatalogSource,
      isCached: (displayIndex: number): boolean => this.isGlobalTtsCatalogChapterCached(displayIndex),
      onToggleOrder: () => this.toggleGlobalTtsCatalogOrder(),
      onSelect: (displayIndex: number) => this.selectGlobalTtsCatalog(displayIndex),
      onClose: () => this.closeGlobalTtsCatalog()
    })
  }

  ttsCatalogSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      height: TtsCatalogSheet.sheetHeight(this.globalTtsViewportHeight),
      dragBar: false,
      showClose: false,
      onWillDismiss: (): void => {
        this.closeGlobalTtsCatalog();
      },
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.appDarkMode, this.tabBarActiveColor());
  }

  globalTtsCatalogInitial(): string {
    const name = (this.globalTtsBookName || '书').trim();
    return name.length > 0 ? name.substring(0, 1) : '书';
  }

  isGlobalTtsCatalogChapterCached(displayIndex: number): boolean {
    return ReaderTtsFloatingSession.catalogCachedFlag(this.globalTtsCatalogCanonicalIndex(displayIndex));
  }

  prepareHomeTabSwitch(from: number, to: number): boolean {
    if (from === to || to < 0 || to > this.mineTabIndex()) return true;
    if (this.homeTransitionTo !== to || this.homeTransitionFrom !== from) {
      if (this.homeTransitionTimer >= 0) clearTimeout(this.homeTransitionTimer);
      this.homeTransitionTimer = -1;
      this.homeTransitionFrom = from;
      this.homeTransitionTo = to;
      this.homeTransitionStartedAt = Date.now();
    }
    if (to === this.exploreTabIndex()) this.exploreTabMounted = true;
    return true;
  }

  homeTabIsMounted(index: number): boolean {
    // 书架从首页启动起常驻。销毁后在转场开始时重建，会先滑入空数据/加载占位，
    // 再跳成书籍列表；只延长离场保留时间无法避免返回时的这一闪烁。
    // 书籍与显示设置仍由 BookshelfPage 的 StorageLink/Watch 接收更新。
    return index === 0 || index === this.currentIndex || index === this.homeTransitionFrom ||
      index === this.homeTransitionTo;
  }

  homeTabIsActive(index: number): boolean {
    return index === (this.homeTransitionTo >= 0 ? this.homeTransitionTo : this.currentIndex);
  }

  finishHomeTabSwitch(index: number): void {
    // 快速连点时，前一次原生动画的结束通知不能覆盖最后一次选择。
    if (this.homeTransitionTo >= 0 && index !== this.homeTransitionTo) return;
    this.currentIndex = index;
    // 页签自己不改系统栏：首页一直显示着、配色没变时，切页签不再重设一遍窗口（好几次跨进程调用）。
    if (this.homeBarsSyncedDark !== (this.appDarkMode ? 1 : 0)) this.syncHomeSystemBars();
    if (this.homeTransitionTimer >= 0) clearTimeout(this.homeTransitionTimer);
    const remaining = Math.max(0, Index.TAB_SWITCH_DURATION - (Date.now() - this.homeTransitionStartedAt));
    this.homeTransitionTimer = setTimeout((): void => {
      this.homeTransitionTimer = -1;
      this.homeTransitionFrom = -1;
      this.homeTransitionTo = -1;
    }, remaining);
  }

  selectHomeTab(index: number): void {
    if (this.carLayoutActive()) {
      const ids = this.homeTabIds();
      if (index >= 0 && index < ids.length) this.selectCarSection(ids[index]);
      return;
    }
    const from = this.homeTransitionTo >= 0 ? this.homeTransitionTo : this.currentIndex;
    if (index === from) return;
    this.prepareHomeTabSwitch(from, index);
    // 使用控制器保留原生切换动画；直接改 index 会跳过内容滑移。
    if (this.useFloatingTabs()) this.immersiveTabsController.changeIndex(index);
    else this.compatTabsController.changeIndex(index);
  }

  clearHomeTabSwitch(): void {
    if (this.homeTransitionTimer >= 0) clearTimeout(this.homeTransitionTimer);
    this.homeTransitionTimer = -1;
    this.homeTransitionFrom = -1;
    this.homeTransitionTo = -1;
  }

  supportsImmersiveTabs(): boolean {
    return ImmersiveMaterialRuntime.supportsHdsTabs();
  }

  /** 悬浮底栏要系统支持；用户选了平铺或系统不支持时走平铺底栏。 */
  useFloatingTabs(): boolean {
    return this.supportsImmersiveTabs() &&
      HomeTabBarSettingsStore.normalizeStyle(this.homeTabBarStyle) === HomeTabBarSettingsStore.STYLE_FLOATING;
  }

  /**
   * 平铺底栏不透明度低于 100 时盖在页面上，页面内容（含主题背景图）一直铺到屏幕底；100 时和原来一样上下分开排。
   * 各页签列表末尾已按悬浮底栏留了 56 + 导航条的空白，比平铺底栏高，不用另外让位。
   */
  compatTabBarTranslucent(): boolean {
    return HomeTabBarSettingsStore.normalizeFlatOpacity(this.homeTabBarFlatOpacity) < 100;
  }

  /** 滑动收起时底栏也盖在页面上，滑走后底下露出的是页面内容而不是一条空白。 */
  compatTabBarOverlap(): boolean {
    return this.compatTabBarTranslucent() || this.flatTabBarAutoHides();
  }

  /** 平铺底栏当前页签是否随滚动收起：打开了“滑动收起”，或在书架页签上且打开了沉浸书架。 */
  flatTabBarAutoHides(): boolean {
    return this.homeTabBarFlatAutoHide || (this.bookshelfImmersive && this.currentIndex === 0);
  }

  extraTabId(): string {
    return HomeTabBarSettingsStore.normalizeExtraTab(this.homeExtraTab) === HomeTabBarSettingsStore.EXTRA_NONE ? '' :
      this.homeExtraTab;
  }

  /** 发现页签的位置；网页解析关闭时没有这个页签，返回 -1。 */
  exploreTabIndex(): number {
    return this.webParseEnabled ? 1 : -1;
  }

  /** 第四个页签（听/足迹）紧跟在发现后面；没有发现页签时紧跟书架。只在 extraTabId() 非空时有意义。 */
  extraTabIndex(): number {
    return this.webParseEnabled ? 2 : 1;
  }

  /** “我的”总在最后：前面是书架，以及可能有的发现和第四个页签。 */
  mineTabIndex(): number {
    return 1 + (this.webParseEnabled ? 1 : 0) + (this.extraTabId() ? 1 : 0);
  }

  /** 开关一般在“我的 › 在线阅读”里改，回到首页时仍停在“我的”；发现页和搜索层随页签一起撤掉。 */
  onWebParseEnabledChanged(): void {
    this.clearHomeTabSwitch();
    if (!this.webParseEnabled) {
      if (this.homeSearchActive) this.homeSearchActive = false;
      this.exploreTabMounted = false;
      this.searchLayerMounted = false;
    }
    if (this.currentIndex > 0) this.currentIndex = this.mineTabIndex();
    this.tabHeaderCollapseProgress = [this.tabHeaderCollapseProgress[0], 0, 0, 0];
    this.searchHeaderCollapseProgress = 0;
  }

  onHomeTabBarStyleChanged(): void {
    this.clearHomeTabSwitch();
    this.immersiveTabBarHidden = false;
    this.globalTtsBarMerged = false;
    this.globalTtsAccessoryDocked = false;
    this.globalTtsAccessoryDrop = 0;
    this.setFlatTabBarHidden(false, true, false);
    this.syncHomeHoldingHandTracking();
  }

  /** 一般是在“我的 › 外观”里改的，回到首页时仍停在“我的”。 */
  onHomeExtraTabChanged(): void {
    this.clearHomeTabSwitch();
    if (this.currentIndex >= this.extraTabIndex()) {
      this.currentIndex = this.mineTabIndex();
    }
    this.tabHeaderCollapseProgress = [this.tabHeaderCollapseProgress[0],
      this.webParseEnabled ? this.tabHeaderCollapseProgress[1] : 0, 0, 0];
  }

  /** 发现页签：发现内容常驻，搜索层盖在上面，收起时只隐藏。 */
  @Builder
  exploreTabContent() {
    Stack() {
      if (this.exploreTabMounted) {
        ExplorePage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          isActive: this.homeTabIsActive(this.exploreTabIndex()) && !this.homeSearchActive,
          onHeaderCollapseChange: (progress: number) => this.onTabHeaderCollapseChange(this.exploreTabIndex(), progress)
        })
      } else {
        BlankTabPage()
      }
      if (this.searchLayerMounted) {
        SearchPage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          isActive: this.homeSearchLayerActive(),
          onHeaderCollapseChange: (progress: number) => this.onSearchHeaderCollapseChange(progress)
        })
          .opacity(this.homeSearchActive ? 1 : 0)
          .animation({ duration: Index.SEARCH_LAYER_FADE_DURATION, curve: Curve.FastOutSlowIn })
          .hitTestBehavior(this.homeSearchActive ? HitTestMode.Default : HitTestMode.None)
          .visibility(this.homeSearchActive || this.searchLayerFading ? Visibility.Visible : Visibility.Hidden)
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 第四个页签（听/足迹）：和“我的”一样只在显示时挂载。 */
  @Builder
  extraTabContent() {
    if (this.homeTabIsMounted(this.extraTabIndex())) {
      if (this.extraTabId() === HomeTabBarSettingsStore.EXTRA_LISTEN) {
        ListenTabPage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          onHeaderCollapseChange: (progress: number) => this.onTabHeaderCollapseChange(this.extraTabIndex(), progress)
        })
      } else {
        FootprintTabPage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          onHeaderCollapseChange: (progress: number) => this.onTabHeaderCollapseChange(this.extraTabIndex(), progress)
        })
      }
    } else {
      BlankTabPage()
    }
  }

  extraTabTitle(): string {
    return this.extraTabId() === HomeTabBarSettingsStore.EXTRA_LISTEN ? '听' : '足迹';
  }

  /** 底栏页签顺序：书架、[发现]、[听/足迹]、我的。 */
  homeTabIds(): string[] {
    const ids: string[] = ['bookshelf'];
    if (this.webParseEnabled) ids.push('explore');
    const extra = this.extraTabId();
    if (extra) ids.push(extra);
    ids.push('mine');
    return ids;
  }

  homeTabTitle(tabId: string): string {
    if (tabId === 'bookshelf') return '书架';
    if (tabId === 'explore') return '发现';
    if (tabId === 'mine') return '我的';
    return this.extraTabTitle();
  }

  @Builder
  homeTabBody(tabId: string) {
    if (tabId === 'bookshelf') {
      if (this.homeTabIsMounted(0)) {
        BookshelfPage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          isBookMultiSelect: $bookshelfMultiSelectActive,
          activeShelfGroupId: $bookshelfActiveGroupId,
          shelfEnterTick: this.shelfEnterTick,
          onHeaderCollapseChange: (progress: number) => this.onTabHeaderCollapseChange(0, progress)
        })
      } else {
        BlankTabPage()
      }
    } else if (tabId === 'explore') {
      this.exploreTabContent()
    } else if (tabId === 'mine') {
      if (this.homeTabIsMounted(this.mineTabIndex())) {
        SettingsPage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          onHeaderCollapseChange: (progress: number) => this.onTabHeaderCollapseChange(this.mineTabIndex(), progress)
        })
      } else {
        BlankTabPage()
      }
    } else {
      this.extraTabContent()
    }
  }

  /**
   * 车机布局：车机屏是横向宽屏，底栏换成左侧竖排导航，多出一个“首页”（CarHomeBoard，朗读/最近阅读）。
   * 只在 Car Kit 报告窗口在车机屏上（超级桌面全屏要华为白名单）或实验室预览打开、且窗口够宽的横屏时启用；
   * 手机比例的车机竖窗仍走手机界面。各页签内容沿用手机版组件，只换外壳。
   */
  carLayoutActive(): boolean {
    // 读两个 @StorageProp 让状态变化时重新渲染；判断本身在 CarScreenState，阅读页共用。
    if (!this.carScreenOnCar && !this.labCarLayoutPreview) return false;
    return CarScreenState.layoutFits(this.globalTtsViewportWidth, this.globalTtsViewportHeight);
  }

  carListenShown(): boolean {
    return this.carListenOpen && this.globalTtsActive && this.carLayoutActive();
  }

  openCarListen(): void {
    if (!this.globalTtsActive) return;
    animateTo({ duration: 320, curve: curves.springMotion(0.42, 0.9) }, () => {
      this.carListenOpen = true;
    });
  }

  closeCarListen(): void {
    this.showGlobalTtsCatalog = false;
    animateTo({ duration: 260, curve: Curve.EaseIn }, () => {
      this.carListenOpen = false;
    });
  }

  carUiScale(): number {
    return carScale(this.globalTtsViewportWidth, this.globalTtsViewportHeight);
  }

  selectCarSection(id: string): void {
    if (id === this.carSection) {
      // 再点一下当前项：首页、足迹重读数据，发现页刚验证过网页时重取当前分类。
      this.carHomeRefreshTick++;
      return;
    }
    this.carSection = id;
    if (id === 'car_home') {
      this.carHomeRefreshTick++;
      return;
    }
    const index = this.homeTabIds().indexOf(id);
    if (index < 0) return;
    // 车机外壳里没有 Tabs，直接改选中项；homeTabIsMounted 按它决定建哪个页签的内容。
    if (index === this.exploreTabIndex()) this.exploreTabMounted = true;
    this.clearHomeTabSwitch();
    this.currentIndex = index;
    this.syncHomeSystemBars();
  }

  carNavItems(): CarNavItem[] {
    const items: CarNavItem[] = [this.carNavItem('car_home')];
    this.homeTabIds().forEach((tabId: string): void => {
      if (tabId !== 'mine') items.push(this.carNavItem(tabId));
    });
    return items;
  }

  carNavItem(id: string): CarNavItem {
    const item = new CarNavItem();
    item.id = id;
    item.title = id === 'car_home' ? '首页' : this.homeTabTitle(id);
    if (id === 'car_home') {
      item.icon = $r('sys.symbol.house');
      item.activeIcon = $r('sys.symbol.house_fill');
    } else if (id === 'bookshelf') {
      item.icon = $r('sys.symbol.books_vertical_fill');
      item.activeIcon = $r('sys.symbol.books_vertical_fill');
    } else if (id === 'explore') {
      item.icon = $r('sys.symbol.compass');
      item.activeIcon = $r('sys.symbol.compass');
    } else if (id === 'mine') {
      item.icon = $r('sys.symbol.person');
      item.activeIcon = $r('sys.symbol.person');
    } else if (id === HomeTabBarSettingsStore.EXTRA_LISTEN) {
      item.icon = $r('sys.symbol.headphones');
      item.activeIcon = $r('sys.symbol.headphones');
    } else {
      item.icon = $r('sys.symbol.clock');
      item.activeIcon = $r('sys.symbol.clock');
    }
    return item;
  }

  carActiveSection(): string {
    if (this.carSection === 'car_home') return 'car_home';
    return this.homeTabIds().indexOf(this.carSection) >= 0 ? this.carSection : 'car_home';
  }

  @Builder
  carShell() {
    Stack() {
      this.carShellBody()
      if (this.carListenShown()) {
        CarListenPage({
          uiScale: this.carUiScale(),
          topInset: this.statusBarHeight,
          bottomInset: this.navBarHeight,
          onClose: () => this.closeCarListen(),
          onOpenCatalog: () => this.openGlobalTtsCatalog()
        })
          .transition(TransitionEffect.move(TransitionEdge.BOTTOM).combine(TransitionEffect.OPACITY))
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 车机布局的发现：车机版发现内容，搜索层和手机版一样盖在上面。 */
  @Builder
  carExploreContent() {
    Stack() {
      CarExplorePage({
        uiScale: this.carUiScale(),
        topInset: this.statusBarHeight,
        bottomInset: this.navBarHeight,
        refreshTick: this.carHomeRefreshTick
      })
      if (this.searchLayerMounted) {
        SearchPage({
          statusBarHeight: this.statusBarHeight,
          navBarHeight: this.navBarHeight,
          isActive: this.homeSearchLayerActive(),
          onHeaderCollapseChange: (progress: number) => this.onSearchHeaderCollapseChange(progress)
        })
          .opacity(this.homeSearchActive ? 1 : 0)
          .animation({ duration: Index.SEARCH_LAYER_FADE_DURATION, curve: Curve.FastOutSlowIn })
          .hitTestBehavior(this.homeSearchActive ? HitTestMode.Default : HitTestMode.None)
          .visibility(this.homeSearchActive || this.searchLayerFading ? Visibility.Visible : Visibility.Hidden)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  carShellBody() {
    Row() {
      CarNavRail({
        items: this.carNavItems(),
        bottomItem: this.carNavItem('mine'),
        activeId: this.carActiveSection(),
        uiScale: this.carUiScale(),
        topInset: this.statusBarHeight,
        bottomInset: this.navBarHeight,
        onSelect: (id: string) => this.selectCarSection(id)
      })
      Stack() {
        if (this.carActiveSection() === 'car_home') {
          CarHomeBoard({
            viewWidth: this.globalTtsViewportWidth,
            viewHeight: this.globalTtsViewportHeight,
            topInset: this.statusBarHeight,
            bottomInset: this.navBarHeight,
            uiScale: this.carUiScale(),
            refreshTick: this.carHomeRefreshTick,
            onOpenPlayer: () => this.openCarListen()
          })
        } else if (this.carActiveSection() === 'explore') {
          this.carExploreContent()
        } else if (this.carActiveSection() === HomeTabBarSettingsStore.EXTRA_FOOTPRINT) {
          CarFootprintPage({
            uiScale: this.carUiScale(),
            topInset: this.statusBarHeight,
            bottomInset: this.navBarHeight,
            refreshTick: this.carHomeRefreshTick
          })
        } else if (this.carActiveSection() === 'mine') {
          CarMinePage({
            uiScale: this.carUiScale(),
            topInset: this.statusBarHeight,
            bottomInset: this.navBarHeight
          })
        } else {
          this.homeTabBody(this.carActiveSection())
        }
      }
      .layoutWeight(1)
      .height('100%')
      .align(Alignment.TopStart)
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeRuntime.pageColor(this.appDarkMode))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  immersiveTabs() {
    HdsTabs({ barPosition: BarPosition.End, index: this.currentIndex, controller: this.kitTabsController() }) {
      // 页签用 ForEach 按列表生成：三页签时若在“我的”前面留一个空的 if 分支，
      // 系统更新页签栏项时会错位一格，选中态图标和文字颜色对不上。
      ForEach(this.homeTabIds(), (tabId: string, index: number) => {
        TabContent() {
          this.homeTabBody(tabId)
        }
        .height('100%')
        .align(tabId === 'bookshelf' || tabId === 'explore' ? Alignment.Center : Alignment.TopStart)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
        .tabBar(this.bottomTabBar(tabId, this.homeTabTitle(tabId), index))
      }, (tabId: string) => tabId)
    }
    .key(this.immersiveTabsKey())
    // 系统悬浮底栏的底色由系统材质决定，叠不上主题色，和自绘的朗读伴生条对不齐；
    // HdsTabs 只用来切页签内容，底栏藏起不用，换成自绘的 floatingTabBar。
    .barHeight(0)
    .barOverlap(true)
    // 不加圆角：屏幕/窗口的圆角由系统裁，内容再裁一层会在截图和圆角较小的屏上把顶部背景两角切掉。
    .clip(true)
    .scrollable(false)
    // 主题/深浅色切换会重建 HdsTabs，新实例需要重新应用显隐状态。
    .onAppear(() => this.syncBottomBarCollapse(true))
    .animationDuration(Index.TAB_SWITCH_DURATION)
    .onContentWillChange((from: number, to: number): boolean => this.prepareHomeTabSwitch(from, to))
    .onAnimationStart((from: number, to: number): void => {
      this.prepareHomeTabSwitch(from, to);
    })
    .onChange((index: number): void => this.finishHomeTabSwitch(index))
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeRuntime.pageColor(this.appDarkMode))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  compatTabs() {
    Tabs({ barPosition: BarPosition.End, index: this.currentIndex, controller: this.compatTabsController }) {
      ForEach(this.homeTabIds(), (tabId: string, index: number) => {
        TabContent() {
          this.homeTabBody(tabId)
        }
        .height('100%')
        .align(tabId === 'bookshelf' || tabId === 'explore' ? Alignment.Center : Alignment.TopStart)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
        .tabBar(this.compatTabBar(tabId, this.homeTabTitle(tabId), index))
      }, (tabId: string) => tabId)
    }
    .barMode(BarMode.Fixed)
    // 第四个页签增减时整个重建，页签数和选中项才不会错位。主题重新发布、切深浅色也整个重建，和悬浮底栏一样：
    // 书架、发现常驻不卸载，页面颜色、主题背景图大多从 ThemeRuntime 现取，不重建就一直是旧主题，要重启才变。
    .key(`home_compat_tabs_${this.themeRevision}_${this.appDarkMode ? 'dark' : 'light'}_${this.extraTabId()}_` +
      `${this.webParseEnabled ? 'web' : 'local'}`)
    .barHeight(this.homeTabBarHidden() ? 0 : this.compatTabBarHeight())
    .barOverlap(this.compatTabBarOverlap())
    .barBackgroundColor(HomeTabBarSettingsStore.flatBarColor(ThemeRuntime.cardColor(this.appDarkMode),
      this.homeTabBarFlatOpacity))
    // 页签栏盖在内容上时系统默认加一层带底色的模糊，关掉后磨砂只按用户开关做纯模糊。
    .barBackgroundBlurStyle(BlurStyle.NONE)
    .barBackgroundEffect(HomeTabBarSettingsStore.flatBarFrostEffect(
      this.homeTabBarFlatFrosted && this.compatTabBarTranslucent()))
    .scrollable(false)
    // 切换样式或重建 Tabs 后，新实例要重新套用收起状态。
    .onAppear(() => this.syncBottomBarCollapse(true))
    .animationDuration(Index.TAB_SWITCH_DURATION)
    .onContentWillChange((from: number, to: number): boolean => this.prepareHomeTabSwitch(from, to))
    .onAnimationStart((from: number, to: number): void => {
      this.prepareHomeTabSwitch(from, to);
    })
    .onChange((index: number): void => this.finishHomeTabSwitch(index))
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeRuntime.pageColor(this.appDarkMode))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  // SVG 图标按 iconStyle 染色，位图保持原色（系统只给 SVG 填色）。
  bottomTabBar(tabId: string, title: string, index: number): BottomTabBarStyle {
    const selectedColor = this.bottomTabBarColor(index, true);
    const unselectedColor = this.bottomTabBarColor(index, false);
    return BottomTabBarStyle.of(this.navigationIcon(tabId, index), this.navigationHidesLabels() ? '' : title)
      .labelStyle({
        font: { size: 11 },
        selectedColor: selectedColor,
        unselectedColor: unselectedColor
      })
      .iconStyle({
        selectedColor: selectedColor,
        unselectedColor: unselectedColor
      })
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: 0, bottom: 0 })
      .layoutMode(LayoutMode.VERTICAL)
      .verticalAlign(VerticalAlign.Center);
  }

  @Builder
  compatTabBar(tabId: string, title: string, index: number) {
    Column() {
      Column({ space: AppSpacing.XXS }) {
        Column() {
          Image(this.navigationIcon(tabId, index))
            .width(this.navigationHidesLabels() ? 28 : 22)
            .height(this.navigationHidesLabels() ? 28 : 22)
            .fillColor(this.currentIndex === index ? this.tabBarActiveColor() : this.tabBarTextColor())
        }
        .width(this.navigationHidesLabels() ? 30 : 24)
        .height(this.navigationHidesLabels() ? 30 : 24)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        if (!this.navigationHidesLabels()) {
          Text(title)
            .fontSize(AppFontSize.MICRO)
            .lineHeight(14)
            .height(14)
            .fontColor(this.currentIndex === index ? this.tabBarActiveColor() : this.tabBarTextColor())
        }
      }
      .width('100%')
      .height(Index.FLAT_TAB_BAR_HEIGHT)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height(this.compatTabBarHeight())
    .padding({ bottom: this.compatTabSafeHeight() })
    .justifyContent(FlexAlign.End)
    .alignItems(HorizontalAlign.Center)
  }

  syncHomeSystemBars(): void {
    const dark = this.appDarkMode ? 1 : 0;
    window.getLastWindow(getContext(this)).then((mainWindow: window.Window) => {
      this.homeBarsSyncedDark = dark;
      const bg = ThemeRuntime.pageColor(this.appDarkMode);
      mainWindow.setWindowBackgroundColor(bg);
      mainWindow.setWindowLayoutFullScreen(true);
      mainWindow.setWindowSystemBarEnable(['navigation', 'status']);
      syncDesktopTitleBar(mainWindow, this.appDarkMode);
      syncSystemSafeAreas(mainWindow);
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        isStatusBarLightIcon: this.appDarkMode,
        statusBarContentColor: systemBarContentColor(this.appDarkMode, ThemeRuntime.primaryTextColor(this.appDarkMode)),
        navigationBarColor: '#00000000',
        isNavigationBarLightIcon: this.appDarkMode,
        navigationBarContentColor: ThemeRuntime.primaryTextColor(this.appDarkMode)
      });
    }).catch((err: Error) => {
      console.error('同步首页系统栏颜色失败:', err);
    });
  }

  tabBarActiveColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  tabBarTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  /**
   * 悬浮底栏页签的染色。有选中态图标的主题在切换开始时就换图，悬浮底栏收到新样式后按切换前的选中项重绘，
   * 之后不再纠正，染色会一直慢一拍（停在书架时亮的是上一个页签）。所以这类主题的选中/未选中两种颜色
   * 都按应用自己的选中状态给同一个值，不用系统的选中项；没有选中态图标的主题照旧交给系统。
   */
  bottomTabBarColor(index: number, forSelected: boolean): string {
    if (!ThemeAssetRegistry.navigationHasSelectedIcons(ThemeRuntime.iconPackId())) {
      return forSelected ? this.tabBarActiveColor() : this.tabBarTextColor();
    }
    return this.homeTabIsActive(index) ? this.tabBarActiveColor() : this.tabBarTextColor();
  }

  // 选中态跟内容切换同时换图（homeTabIsActive 在转场开始时就指向目标页签）。没有选中态图标的主题
  // 不读页签状态，切换页签时底栏样式不会被重设。
  navigationIcon(tabId: string, index: number): ResourceStr {
    // 第四个页签（听 / 足迹）也由图标包提供：内置主题各有一套，主题包没给时用基底主题的。
    const iconPackId = ThemeRuntime.iconPackId();
    const selected = ThemeAssetRegistry.navigationHasSelectedIcons(iconPackId) && this.homeTabIsActive(index);
    // 同理，只有带深色图标的主题包才读深浅色，其余主题切换深浅色时不重设底栏。
    const dark = ThemeAssetRegistry.navigationHasDarkIcons(iconPackId) && this.appDarkMode;
    return ThemeAssetRegistry.navigationIcon(iconPackId, tabId, selected, dark);
  }

  navigationHidesLabels(): boolean {
    return ThemeAssetRegistry.navigationHidesLabels(ThemeRuntime.iconPackId());
  }

  floatingBarBottomMargin(): number {
    return this.navBarHeight > 0 ? this.navBarHeight : 8;
  }

  /** 有底部导航条时只让出导航条，没有时（三键导航或取不到）沿用整块底部避让区。 */
  compatTabSafeHeight(): number {
    if (this.navIndicatorHeight > 0) return this.navIndicatorHeight;
    return this.navBarHeight > 0 ? this.navBarHeight : 24;
  }

}
