import { SourceGroupSortList } from '../components/book/SourceGroupSortList';
import { BookSourceExport } from '../utils/BookSourceExport';
import { MultiSelectActionBar, MultiSelectBarAction } from '../components/common/MultiSelectActionBar';
import { NativeSourceService, NativeSourceSpec, BookSource, SearchBook, BookListRule, SearchRule, ExploreRule, BookInfoRule, TocRule, ContentRule, HttpClient, HttpResponse, RawHttpTextClient, VerificationSupport, TlsTrustStore, BookSourceLoginItem, BookSourceScriptRunner, BookSourceLoginCrypto, BookSourceExecutionJournal, BookSourceRuntimeRouter, SourceRuntimeDecision, SourceRuntimeStage, AnalyzeUrl, sleepMs } from '@legado/sourceengine';
import { AppCookies } from '../platform/Cookies';
import { router, promptAction } from '@kit.ArkUI';
import { AppDatabase, BookSourcePositionUpdate } from '../model/data/AppDatabase';
import { SearchCoordinator, SearchProgress, SearchSourceResult } from '../core/book/SearchCoordinator';
import { syncSystemBars } from '../utils/SystemBars';
import { SearchExploreSettingsStore } from '../utils/SearchExploreSettingsStore';
import { ImmersiveBackButton } from '../components/ImmersiveBackButton';
import { ImmersiveMaterialSurface } from '../components/ImmersiveMaterialSurface';
import { ImmersiveHeaderAction } from '../components/ImmersiveHeaderAction';
import { BookSourceStageRuntimeHost } from '../components/BookSourceStageRuntimeHost';
import { WebBookFetchRuntimeHost } from '../components/WebBookFetchRuntimeHost';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import { util } from '@kit.ArkTS';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { BookSourceGroupStore } from '../utils/BookSourceGroupStore';
import { ResponsiveManagerListLayout } from '../utils/ResponsiveManagerListLayout';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import deviceInfo from '@ohos.deviceInfo';
import { HdsListItem, HdsSwipeActionOptions } from '../platform/Hds';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { VirtualListScrollbar } from '../utils/VirtualListScrollbar';
import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { BackgroundPermit } from '../utils/BackgroundPermit';
import { notificationManager } from '@kit.NotificationKit';
import commonEventManager from '@ohos.commonEventManager';
import { BookSourceLoginWebRuntime, LoginCookieOperation, LoginRuntimeStep } from '../core/book/BookSourceLoginWebRuntime';
import { ExploreResultCache } from '../utils/ExploreResultCache';
import {
  ExploreReadingValidationProgress,
  ExploreReadingValidationResult,
  ExploreReadingValidator
} from '../core/book/ExploreReadingValidator';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ListDissolve, ListDissolveParticles } from '../utils/ListDissolve';
import { DeleteParticleBurst, DeleteParticleLayer } from '../components/common/DeleteParticles';
import { AdaptiveSwitch } from '../components/AdaptiveSwitch';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { CollapsingHeader } from '../utils/CollapsingHeader';
import { HeaderBackdrop } from '../components/common/HeaderBackdrop';
import { PopupMenuAction, PopupMenuHeader } from '../components/common/PopupMenuAction';
import { saveDocuments, selectDocuments, writeTextFile } from '../platform/Files';
import { DialogButtonRole, DialogStyle } from '../theme/DialogStyle';
import { ThemedDialog } from '../utils/ThemedDialog';

const BOOK_SOURCE_IMPORT_FILE_LIMIT_BYTES = 25 * 1024 * 1024;
const BOOK_SOURCE_IMPORT_MAX_FILES = 50;
const BOOK_SOURCE_IMPORT_TIMEOUT_MS = 20000;
const BOOK_SOURCE_IMPORT_URL_RETRY_COUNT = 3;
const BOOK_SOURCE_WEB_IMPORT_RETRY_COUNT = 3;
const BOOK_SOURCE_CHECK_KEYWORD = '斗破苍穹';
const BOOK_SOURCE_CHECK_CANCEL_EVENT: string = 'com.legado.harmony.action.BOOK_SOURCE_CHECK_CANCEL';
const BOOK_SOURCE_CHECK_NOTIFICATION_INTERVAL_MS: number = 1000;
const BOOK_SOURCE_CHECK_NOTIFICATION_ID: number = 2701;

class BookSourceListDataSource implements IDataSource {
  private sources: BookSource[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.sources.length; }
  getData(index: number): BookSource { return this.sources[index]; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  replace(sources: BookSource[], force: boolean = false): void {
    if (!force && this.sources.length === sources.length &&
      this.sources.every((source: BookSource, index: number) => source === sources[index])) return;
    this.sources = [...sources];
    for (const listener of this.listeners) listener.onDataReloaded();
  }

  /** 拖动排序过程中的单步移动，走 onDataMove 让 List 保留挤压动画而不整表重载。 */
  move(from: number, to: number): void {
    if (from === to || from < 0 || to < 0 || from >= this.sources.length || to >= this.sources.length) return;
    const moved = this.sources.splice(from, 1)[0];
    this.sources.splice(to, 0, moved);
    for (const listener of this.listeners) listener.onDataMove(from, to);
  }

  orderedUrls(): string[] {
    return this.sources.map((source: BookSource) => source.bookSourceUrl);
  }

  /** 这些书源的内容变了（对象已原地改过）：只让对应的行重取键、重画，不整表重载。 */
  changed(urls: Map<string, number>): void {
    if (urls.size === 0) return;
    for (let index = 0; index < this.sources.length; index++) {
      if (!urls.has(this.sources[index].bookSourceUrl)) continue;
      for (const listener of this.listeners) listener.onDataChange(index);
    }
  }

  /** 删除这些书源，逐条走 onDataDelete 让 List 播补位动画；数量多时退回整表重载。 */
  remove(urls: Set<string>): void {
    if (urls.size > 50) {
      this.sources = this.sources.filter((source: BookSource) => !urls.has(source.bookSourceUrl));
      for (const listener of this.listeners) listener.onDataReloaded();
      return;
    }
    for (let index = this.sources.length - 1; index >= 0; index--) {
      if (!urls.has(this.sources[index].bookSourceUrl)) continue;
      this.sources.splice(index, 1);
      for (const listener of this.listeners) listener.onDataDelete(index);
    }
  }

  hasSameOrder(urls: string[]): boolean {
    return urls.length === this.sources.length &&
      urls.every((url: string, index: number) => url === this.sources[index].bookSourceUrl);
  }
}

class BookSourceCheckUiUpdate {
  bookSourceUrl: string = '';
  validationStatus: number = BookSource.VALIDATION_UNCHECKED;
  detail: string = '';
}

class BookSourceImportParseResult {
  sources: BookSource[] = [];
  nativeProblem: string = '';
  // 导入成功但写法会静默失效的提示，只列第一份书源的第一条。
  nativeWarning: string = '';
}

// 头部里类型分段和兼容书源提示条的高度，列表顶部避让按它们计算。
const SOURCE_FORMAT_BAR_HEIGHT: number = 44;
const SOURCE_FORMAT_BAR_PADDING: number = 6;
const SOURCE_FORMAT_INDICATOR_WIDTH: number = 18;
const COMPAT_SOURCE_NOTICE_HEIGHT: number = 44;
const SOURCE_SEARCH_ROW_HEIGHT: number = 40 + AppSpacing.MD * 2;
// 与左侧返回钮、ImmersiveHeaderAction 同尺寸。
const SOURCE_HEADER_CONTROL_SIZE: number = ImmersiveHeaderAction.SIZE;
const SOURCE_SEARCH_INPUT_KEY: string = 'book_source_search_input';

interface BookSourceHeaderButtonOptions {
  icon: Resource;
  active: boolean;
  label: string;
  badge: string;
  busy: boolean;
  onTap: () => void;
}

@Entry
@Component
struct BookSourcePage {
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageLink('appLightButtonColor') appLightButtonColor: string = '#007DFF';
  @StorageLink('appDarkButtonColor') appDarkButtonColor: string = '#3F8CFF';
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageLink('pendingBookSourceImportNonce') @Watch('onPendingBookSourceImportChanged')
  pendingBookSourceImportNonce: number = 0;
  @StorageLink('bookSourceCheckOpenNonce') @Watch('onBookSourceCheckOpenRequested')
  bookSourceCheckOpenNonce: number = 0;
  @State allSources: BookSource[] = [];
  @State sources: BookSource[] = [];
  @State visibleSources: BookSource[] = [];
  /** 正在消散的书源 URL，见 ListDissolve。 */
  @State dissolvingSourceUrls: string[] = [];
  /** dissolvingSourceUrls 的普通集合副本：批量删除时可能上千项，查找和追加都走它，不去逐项读状态代理。 */
  private dissolvingSourceSet: Set<string> = new Set<string>();
  @State deleteParticleBursts: DeleteParticleBurst[] = [];
  private sourceDeleteInFlight: boolean = false;
  private sourceListDataSource: BookSourceListDataSource = new BookSourceListDataSource();
  /** 列表行的登录状态，见 listSourceLoggedIn。 */
  private sourceLoginStatusCache: Map<string, boolean> = new Map<string, boolean>();
  private sourceSearchTimer: number = -1;
  private bottomSourceUrlSet: Set<string> = new Set<string>();
  private bottomSourceUrlSetOf: string[] | null = null;
  @State sourceListViewportHeight: number = 0;
  @State sourceFirstVisibleIndex: number = 0;
  @State sourceVisibleItemCount: number = 1;
  @State sourceScrollbarDragging: boolean = false;
  @State sourceScrollbarDragOffset: number = 0;
  @State sourceHeaderCollapse: number = 0;
  @State sourceGroups: string[] = [];
  @State isLoading: boolean = false;
  @State searchText: string = '';
  @State activeSourceGroup: string = '__all__';
  private importUrlDialogSession: SystemDialogSession = new SystemDialogSession();
  private batchDeleteDialogSession: SystemDialogSession = new SystemDialogSession();
  private sourceGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private checkProgressDialogSession: SystemDialogSession = new SystemDialogSession();
  private importingDialogSession: SystemDialogSession = new SystemDialogSession();
  private batchOperatingDialogSession: SystemDialogSession = new SystemDialogSession();
  private checkOptionsDialogSession: SystemDialogSession = new SystemDialogSession();
  private sourceLoginUiDialogSession: SystemDialogSession = new SystemDialogSession();
  private importSourceSelectionDialogSession: SystemDialogSession = new SystemDialogSession();
  private sourceDeleteDialogSession: SystemDialogSession = new SystemDialogSession();
  private renameSourceGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private deleteSourceGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private addSourceGroupDialogSession: SystemDialogSession = new SystemDialogSession();
  private sourceGroupManagerDialogSession: SystemDialogSession = new SystemDialogSession();
  @State showSourceFilterMenu: boolean = false;
  @State sourceFormatFilter: string = 'all';
  @State sourceFormatBarWidth: number = 0;
  @StorageLink('compatSourceNoticeDismissed') compatSourceNoticeDismissed: boolean = false;
  @State sourceEnabledFilter: string = 'all';
  @State sourceExplorePageFilter: string = 'all';
  @State sourceExploreEnabledFilter: string = 'all';
  @State sourceLoginFilter: string = 'all';
  @State sourceValidationFilter: string = 'all';
  // 排序方式：custom 自定义拖动，added 加入时间，name 名称，updated 更新时间。
  @StorageLink('bookSourceSortMode') @Watch('applySourceFilters') sourceSortMode: string = 'custom';
  @StorageLink('bookSourceSortAscending') @Watch('applySourceFilters') sourceSortAscending: boolean = false;
  // 顶栏“更多”菜单：'' 为主菜单，'sort' 为排序子页。
  @State showSourceMoreMenu: boolean = false;
  @State sourceMoreMenuPage: string = '';
  // 搜索条默认收起，点顶栏搜索按钮展开；有关键词时保持展开。
  @State sourceSearchOpen: boolean = false;
  private sourceAddedTimes: Map<string, number> = new Map<string, number>();
  @State bottomSourceUrls: string[] = [];
  @State showAddDialog: boolean = false;
  @State @Watch('syncImportUrlDialog') showImportUrlDialog: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showImportSourceSelectionDialog: boolean = false;
  @State pendingImportSources: BookSource[] = [];
  // 导入选择弹窗：一次可能几千个书源，列表懒加载，勾选状态放 Set 按地址查。
  // Set 本身不被观察，改动后递增 importSelectionRevision，读勾选状态的地方都经过它才会刷新。
  private importSourceDataSource: BookSourceListDataSource = new BookSourceListDataSource();
  private importSelectedUrls: Set<string> = new Set<string>();
  @State importSelectionRevision: number = 0;
  // 导入时是否沿用书源文件里的分组；一次导入（含一次多选的多个文件）只问一次，本页内记住上次的选择。
  @State importKeepSourceGroups: boolean = true;
  @State selectionMode: boolean = false;
  @State selectedSourceUrls: string[] = [];
  @State @Watch('syncBatchDeleteDialog') showBatchDeleteDialog: boolean = false;
  @State @Watch('syncGroupDialog') showGroupDialog: boolean = false;
  @State showMoreActionDialog: boolean = false;
  @State showSourceActionDialog: boolean = false;
  @State @Watch('syncSourceLoginUiDialog') showSourceLoginUiDialog: boolean = false;
  @State sourceLoginItems: BookSourceLoginItem[] = [];
  @State isExecutingLoginAction: boolean = false;
  /** 登录弹窗标题与底部按钮的实测高度（随字体缩放变化），用来给中间表单留出剩余高度。 */
  @State sourceLoginTitleHeight: number = 30;
  @State sourceLoginFooterHeight: number = 42;
  /** 导入选择弹窗列表上方、下方两段的实测高度（随字体与显示缩放变化），用来给中间列表留出剩余高度。 */
  @State importSelectionHeaderHeight: number = 110;
  @State importSelectionFooterHeight: number = 110;
  @State loginRuntimeActive: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showSourceDeleteDialog: boolean = false;
  @State showSourceGroupToolsMenu: boolean = false;
  @State showSourceGroupActionMenu: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showRenameSourceGroupDialog: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showDeleteSourceGroupDialog: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showAddSourceGroupDialog: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showSourceGroupManagerDialog: boolean = false;
  @State pendingSourceGroup: string = '';
  @State renameSourceGroupInput: string = '';
  @State newSourceGroupInput: string = '';
  @State actionSourceUrl: string = '';
  @State actionSourceDetail: BookSource | null = null;
  @State contextMenuX: number = 16;
  @State contextMenuY: number = 96;
  @State contextViewportWidth: number = 360;
  @State contextViewportHeight: number = 720;
  @State groupNameInput: string = '';
  @State groupActionSourceUrl: string = '';
  @State draggingSourceUrl: string = '';
  private sourceReorderStartIndex: number = -1;
  @State importUrl: string = '';
  @State @Watch('syncIsImporting') isImporting: boolean = false;
  @State @Watch('syncIsBatchOperating') isBatchOperating: boolean = false;
  @State batchOperationText: string = '正在操作书源...';
  @State @Watch('syncCheckDialog') showCheckDialog: boolean = false;
  @State @Watch('syncCheckOptionsDialog') showCheckOptionsDialog: boolean = false;
  @State isCheckingSources: boolean = false;
  @State checkDone: number = 0;
  @State checkTotal: number = 0;
  @State checkOkCount: number = 0;
  @State checkFailedCount: number = 0;
  @State checkNoResultCount: number = 0;
  @State checkNeedVerificationCount: number = 0;
  @State checkTemporaryErrorCount: number = 0;
  @State checkBadUrls: string[] = [];
  @State checkResultDetails: string[] = [];
  @State checkTlsTrustHosts: string[] = [];
  @State checkTlsRetrySourceUrls: string[] = [];
  @State checkStatus: string = '';
  @State checkInvalidAction: string = 'none';
  @State checkValidationMode: string = 'search';
  @State checkAutoHandledCount: number = 0;
  @State checkBackgroundMode: boolean = false;
  @State webImportActive: boolean = false;
  private sourceListScroller: Scroller = new Scroller();
  private sourceScrollbarPointerAnchor: number = 0;
  private sourceScrollbarPendingIndex: number = -1;
  private sourceScrollbarPendingAtEnd: boolean = false;
  private sourceScrollbarUpdateTimer: number = -1;
  private hasShownOnce: boolean = false;
  private sourceOrderSaving: boolean = false;
  private checkCoordinator: SearchCoordinator | null = null;
  private checkExploreValidator: ExploreReadingValidator | null = null;
  private checkTaskSerial: number = 0;
  private checkNotificationLastAt: number = 0;
  private checkBackgroundRunning: boolean = false;
  private checkCancelAgent: WantAgent | null = null;
  private checkCancelSubscriber: commonEventManager.CommonEventSubscriber | null = null;
  private checkUiUpdates: BookSourceCheckUiUpdate[] = [];
  private checkUiFlushTimer: number = -1;
  // 校验状态随界面刷新一起成批写库；收尾刷新书源列表前要等它写完。
  private checkStatusWrite: Promise<void> = Promise.resolve();
  private pageVisible: boolean = true;
  private selectedSourceUrlsSnapshot: string[] = [];
  private selectedSourceUrlLookup: Set<string> = new Set<string>();
  private sourceSelectionAreas: Map<string, number[]> = new Map<string, number[]>();
  private sourceDragVisited: Set<string> = new Set<string>();
  private sourceDragSelectValue: boolean = true;
  private sourceSelectionDragging: boolean = false;
  private sourceSelectionLastX: number = 0;
  private sourceSelectionLastY: number = 0;
  private sourceSelectionAutoScrollId: number = -1;
  private sourceSelectionAutoDirection: number = 0;
  private sourceSelectionViewportTop: number = 0;
  private sourceSelectionViewportBottom: number = 0;
  private sourceSelectionSuppressClickUntil: number = 0;
  private webImportController: webview.WebviewController = new webview.WebviewController();
  private webImportTargetUrl: string = '';
  private webImportStarted: boolean = false;
  private webImportResolve: ((value: string) => void) | null = null;
  private webImportReject: ((reason: Error) => void) | null = null;
  private webImportTimeoutId: number = -1;
  private webImportDownloadDelegate: webview.WebDownloadDelegate | null = null;
  private webImportDownloadItem: webview.WebDownloadItem | null = null;
  private webImportDownloadPath: string = '';
  private loginRuntimeController: webview.WebviewController = new webview.WebviewController();
  private loginRuntimeSource: BookSource | null = null;
  private loginRuntimeBaseSource: BookSource | null = null;
  private loginRuntimeAction: string = '';
  private loginRuntimeJournal: BookSourceExecutionJournal = new BookSourceExecutionJournal();
  private loginRuntimeDecision: SourceRuntimeDecision | null = null;
  private loginRuntimeCookies: Record<string, string> = {};
  private loginRuntimeCookieUrls: string[] = [];
  private loginRuntimeRequestCount: number = 0;
  private loginRuntimeFixedNow: number = 0;
  private loginRuntimeRandomSeed: number = 1;
  private loginRuntimeCookieSnapshots: Record<string, string> = {};
  private loginRuntimeAwaitingBrowser: boolean = false;
  private loginRuntimeBrowserToken: string = '';
  private loginRuntimeBrowserUrl: string = '';
  private loginRuntimeStepRunning: boolean = false;
  private loginRuntimeReady: boolean = false;
  private loginRuntimeResolve: ((value: LoginRuntimeStep) => void) | null = null;
  private loginRuntimeReject: ((reason: Error) => void) | null = null;
  private loginRuntimeTimeoutId: number = -1;
  private loginRuntimeWebViewPageResolve: (() => void) | null = null;
  private pendingOpenLoginSourceUrl: string = '';
  private pendingOpenLoginHandled: boolean = false;

  aboutToAppear() {
    this.syncBars();
    const params = router.getParams() as Record<string, string>;
    this.pendingOpenLoginSourceUrl = params ? String(params['openLoginSourceUrl'] || '').trim() : '';
    this.pendingOpenLoginHandled = false;
    this.loadSources().then(() => {
      return this.openPendingReaderSourceLogin();
    }).catch((error: Error) => {
      console.warn('从阅读页打开书源登录失败:', error);
    });
    this.handlePendingBookSourceImport();
    this.ensureBookSourceCheckCancelSubscriber();
    this.resumeLoginRuntimeBrowserAwait();
  }

  aboutToDisappear(): void {
    if (this.sourceSearchTimer >= 0) {
      clearTimeout(this.sourceSearchTimer);
      this.sourceSearchTimer = -1;
    }
    this.stopSourceSelectionAutoScroll();
    this.finishWebImport('', '网页取数已取消');
    if (!this.loginRuntimeAwaitingBrowser) {
      this.finishLoginRuntime(null, '登录动作已取消');
    }
    if (!this.isCheckingSources) {
      this.releaseBookSourceCheckCancelSubscriber();
    }
  }

  onPendingBookSourceImportChanged(): void {
    this.handlePendingBookSourceImport();
  }

  onBookSourceCheckOpenRequested(): void {
    if (this.isCheckingSources || this.checkBackgroundMode) {
      this.showCheckDialog = true;
    }
  }

  onPageShow(): void {
    this.pageVisible = true;
    this.syncBars();
    this.resumeLoginRuntimeBrowserAwait();
    this.handlePendingBookSourceImport();
    if (!this.hasShownOnce) {
      this.hasShownOnce = true;
      return;
    }
    this.refreshSources();
  }

  onPageHide(): void {
    this.stopSourceSelectionAutoScroll();
    this.pageVisible = false;
    if (!this.isCheckingSources) {
      this.releaseBookSourceCheckCancelSubscriber();
    }
  }

  async refreshSources(): Promise<void> {
    const hadSources = this.sources.length > 0;
    const firstIndex = this.sourceFirstVisibleIndex;
    const firstSourceUrl = this.sources[firstIndex]?.bookSourceUrl;
    const visibleCount = this.sourceVisibleItemCount;
    const scrollOffset = hadSources ? this.sourceListScroller.currentOffset().yOffset : 0;
    const headerCollapse = this.sourceHeaderCollapse;
    await this.loadSources(true);
    if (!hadSources || this.sources.length === 0) return;

    // 编辑可能改变排序或筛选结果，优先定位原来的首个可见书源，移除时退回相邻位置。
    const anchorIndex = this.sources.findIndex((source: BookSource) => source.bookSourceUrl === firstSourceUrl);
    const targetIndex = anchorIndex >= 0 ? anchorIndex : Math.min(firstIndex, this.sources.length - 1);
    this.sourceFirstVisibleIndex = targetIndex;
    this.sourceVisibleItemCount = visibleCount;
    this.sourceHeaderCollapse = headerCollapse;
    setTimeout(() => {
      if (!this.pageVisible || this.sources.length === 0) return;
      if (anchorIndex === firstIndex) {
        // 顺序未变时保留像素偏移，避免首行被截断的部分在返回后跳动。
        this.sourceListScroller.scrollTo({ xOffset: 0, yOffset: scrollOffset, animation: false });
      } else {
        this.sourceListScroller.scrollToIndex(targetIndex + this.sourceListLaneCount(), false, ScrollAlign.START);
      }
    }, 0);
  }

  async loadSources(preserveViewport: boolean = false) {
    // 返回页面时原位刷新，避免加载占位销毁 List 及其滚动状态。
    this.isLoading = !preserveViewport || this.sources.length === 0;
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      this.sourceLoginStatusCache.clear();
      this.allSources = await db.getBookSourceSummaries();
      this.sourceAddedTimes = await db.getBookSourceAddedTimes();
      this.bottomSourceUrls = await db.getBottomBookSourceUrls();
      this.sourceGroups = await BookSourceGroupStore.load(getContext(this), this.sourceGroupsFromSources());
      this.ensureActiveSourceGroup();
      this.applySourceFilters();
    } catch (e) {
      console.error('加载书源失败:', e);
    } finally {
      this.isLoading = false;
    }
  }

  async openPendingReaderSourceLogin(): Promise<void> {
    if (this.pendingOpenLoginHandled || !this.pendingOpenLoginSourceUrl) return;
    this.pendingOpenLoginHandled = true;
    const sourceUrl = this.pendingOpenLoginSourceUrl;
    this.pendingOpenLoginSourceUrl = '';
    const source = await AppDatabase.getInstance().getBookSource(sourceUrl);
    if (!source || !this.sourceNeedsLogin(source)) {
      HdsFeedback.showToast('未找到可用的书源登录配置');
      return;
    }
    this.actionSourceUrl = source.bookSourceUrl;
    this.actionSourceDetail = source;
    await this.openActionSourceLogin();
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      WebBookFetchRuntimeHost()
      Column() {
        Column() {
          if (this.sourceSearchOpen) {
            Row({ space: AppSpacing.MD }) {
              Row() {
                SymbolGlyph($r('sys.symbol.magnifyingglass'))
                  .fontSize(18)
                  .fontColor([this.secondaryTextColor()])
                  .margin({ left: AppSpacing.LG })
                  .hitTestBehavior(HitTestMode.None)
                TextInput({ placeholder: '书源名称、地址或分组', text: this.searchText })
                  .key(SOURCE_SEARCH_INPUT_KEY)
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(AppFontSize.BODY_LARGE)
                  .backgroundColor(Color.Transparent)
                  .fontColor(this.primaryTextColor())
                  .placeholderColor(this.secondaryTextColor())
                  .padding({ left: AppSpacing.MD, right: AppSpacing.LG })
                  .onChange((value: string) => {
                    this.searchText = value;
                    this.scheduleSourceSearch();
                  })
              }
                .height(40)
                .borderRadius(20)
                .backgroundColor(this.inputColor())
                .layoutWeight(1)

              Text('取消')
                .fontSize(AppFontSize.BODY_LARGE)
                .fontColor(this.primaryTextColor())
                .height(40)
                .accessibilityText('取消搜索书源')
                .onClick(() => this.closeSourceSearch())
            }
            .width('100%')
            .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
            .opacity(this.sourceHeaderRowOpacity(56, SOURCE_SEARCH_ROW_HEIGHT))
            .hitTestBehavior(this.sourceHeaderRowHitTest(56, SOURCE_SEARCH_ROW_HEIGHT))
            .transition(TransitionEffect.OPACITY
              .combine(TransitionEffect.translate({ y: -12 }))
              .combine(TransitionEffect.scale({ x: 0.96, y: 0.96, centerX: '50%', centerY: '0%' })))
          }

          if (!this.selectionMode) {
            // 类型切换栏独立悬浮，这里仅保留展开时的占位，避免列表随收起跳动。
            Row()
              .width('100%')
              .height(SOURCE_FORMAT_BAR_HEIGHT + AppSpacing.MD)
              .hitTestBehavior(HitTestMode.None)
            if (this.showCompatSourceNotice()) {
              this.compatSourceNoticeBar()
            }
          }

        }
        .width('100%')
        .translate({ y: -this.sourceHeaderCollapseValue() })
        .zIndex(2)

        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(40)
              .height(40)
            Text('加载中...')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .margin({ top: AppSpacing.MD })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.sources.length === 0) {
          Column() {
            Text(this.emptySourceTitle())
              .fontSize(AppFontSize.BODY_LARGE)
              .fontColor(this.subTextColor())
            Text(this.emptySourceDescription())
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .margin({ top: AppSpacing.MD })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          Stack({ alignContent: Alignment.TopEnd }) {
            List({ space: AppSpacing.MD, scroller: this.sourceListScroller }) {
            ForEach(this.sourceListSpacerKeys(), (_spacerKey: string) => {
              ListItem() {
                Row()
                  .height(this.sourceListTopInset())
                  .hitTestBehavior(HitTestMode.None)
              }
            }, (spacerKey: string) => spacerKey)

            LazyForEach(this.currentSourceListDataSource(), (source: BookSource) => {
              if (deviceInfo.sdkApiVersion >= 26) {
                HdsListItem({
                  customItemBuilder: () => {
                    this.sourceSwipeCard(source)
                  },
                  swipeActionOptions: this.sourceSwipeActions(source)
                })
              } else {
              // 两个并列 if 会让每个条目下挂两个分支节点，onMove 拖动排序要求条目只有一个子节点，所以用 else。
              ListItem() {
                Row() {
                  if (this.selectionMode) {
                    this.sourceSelectionSafeArea(source)
                  }

                  if (this.sourceDragEnabled()) {
                    Stack({ alignContent: Alignment.Center }) {
                      Text('☰')
                        .fontSize(AppFontSize.SUBTITLE)
                        .fontColor(this.subTextColor())
                    }
                    .width(52)
                    .height(56)
                    .margin({ left: -8, right: AppSpacing.XS })
                    .hitTestBehavior(HitTestMode.Transparent)
                    .accessibilityText(`长按拖动排序：${source.bookSourceName}`)
                  }

                  this.sourceSummary(source)
                }
                .width('100%')
                .padding(AppSpacing.LG)
                .backgroundColor(this.glassCardColor())
                .borderRadius(ThemeRuntime.mediumRadius())
                .border({ width: ThemeRuntime.glassBorderWidth(), color: this.glassBorderColor() })
                .shadow({ radius: ThemeRuntime.glassShadowRadius(), color: this.glassShadowColor(), offsetX: ThemeRuntime.glassShadowOffsetX(), offsetY: ThemeRuntime.glassShadowOffsetY() })
                .opacity(this.isSourceDissolving(source) ? 0 : (source.enabled ? 1 : 0.45))
                .scale(ListDissolve.scale(this.isSourceDissolving(source)))
                .blur(ListDissolve.blur(this.isSourceDissolving(source)))
                .hitTestBehavior(this.isSourceDissolving(source) ? HitTestMode.None : HitTestMode.Default)
                .id(this.sourceCardElementId(source.bookSourceUrl))
                .onClick(() => {
                  if (this.isBatchOperating) {
                    return;
                  }
                  if (this.selectionMode) {
                    if (Date.now() < this.sourceSelectionSuppressClickUntil) return;
                    this.toggleSourceSelected(source.bookSourceUrl);
                  }
                })
              }
              .width('100%')
              .borderRadius(ThemeRuntime.mediumRadius())
              .clip(true)
              .onAreaChange((_oldValue: Area, area: Area) => {
                if (this.selectionMode) this.rememberSourceSelectionArea(source.bookSourceUrl, area);
              })
              .swipeAction(this.selectionMode || source.isLocked ? {} : {
                end: {
                  builder: () => {
                    this.sourceFallbackSwipeActions(source)
                  },
                  actionAreaDistance: 128,
                  onAction: () => {
                    if (!this.selectionMode && !this.isBatchOperating) this.deleteSourceFromSwipe(source);
                  }
                },
                edgeEffect: SwipeEdgeEffect.Spring
              })
              }
            }, (source: BookSource) => this.sourceListItemKey(source))
              // List 自带的 onItemDragStart 只给一张悬浮预览，其他条目不让位、拖到边缘也不滚动；
              // LazyForEach.onMove 由 List 原地抬起条目、挤压让位并在边缘自动滚动，和分组排序的手感一致。
              .onMove(this.sourceDragEnabled() ?
                (from: number, to: number) => this.moveSourceDuringDrag(from, to) : undefined, {
                onDragStart: (index: number) => this.beginSourceReorderDrag(index),
                onDrop: (index: number) => {
                  this.finishSourceReorderDrag(index);
                }
              })

            ForEach(this.sourceListSpacerKeys(), (_spacerKey: string) => {
              ListItem() {
                Row()
                  .height(this.sourceListBottomInset())
                  .hitTestBehavior(HitTestMode.None)
              }
            }, (spacerKey: string) => `${spacerKey}_bottom`)
            }
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
            .width('100%')
            .height('100%')
            .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
            .lanes(ResponsiveManagerListLayout.laneCount(this.contextViewportWidth),
              ResponsiveManagerListLayout.gutter(this.contextViewportWidth))
            .scrollBar(BarState.Off)
            .cachedCount(8)
            .clip(true)
            .onDidScroll((delta: number) => {
              this.onSourceListScroll(delta);
            })
            .onScrollStop(() => {
              this.onSourceListScrollStop();
            })
            .onScrollIndex((start: number, end: number) => {
              // 顶部 spacer 按列数占满一整行，源条目索引 = ListItem 索引 - 列数（单列时退化为 -1）。
              this.sourceFirstVisibleIndex = Math.max(0, start - this.sourceListLaneCount());
              this.sourceVisibleItemCount = Math.max(1, end - start + 1);
            })

            // 展开时止于搜索框底边；收起后由同一层过渡为状态栏渐变。
            HeaderBackdrop({ backdropHeight: this.sourceHeaderBackdropHeight(),
              statusBarHeight: this.statusBarHeight, backdropColor: ThemeRuntime.topBarColor(this.appDarkMode) })
              .width('100%')
              .position({ x: 0, y: 0 })
              .zIndex(1)

            this.sourceVirtualScrollbar()
          }
          .width('100%')
          .layoutWeight(1)
          .margin({ top: -this.sourceListTopInset() })
          .zIndex(0)
          .onAreaChange((_oldValue: Area, newValue: Area) => {
            this.sourceListViewportHeight = Number(newValue.height);
            this.sourceSelectionViewportTop = Number(newValue.globalPosition.y);
            this.sourceSelectionViewportBottom = this.sourceSelectionViewportTop + Number(newValue.height);
          })
        }

        if (this.selectionMode) {
          // “更多”菜单挂在底栏外层，TopRight 正好指向最右边的“更多”。
          Column() {
            MultiSelectActionBar({
              actions: this.sourceBatchActions(),
              bottomInset: this.navBarHeight,
              onAction: (key: string) => this.onSourceBatchAction(key)
            })
          }
          .width('100%')
          .bindPopup(this.showMoreActionDialog, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
            this.batchMorePopupMenu()
          }, Placement.TopRight, this.appDarkMode, this.accentColor(), () => {
            this.showMoreActionDialog = false;
          }))
        }
      }
      .width('100%')
      .height('100%')
      .padding({ top: 56 + this.statusBarHeight })
      .backgroundColor(this.pageColor())

      if (!this.selectionMode) {
        Column() {
          this.sourceFormatBar()
        }
        .width('100%')
        .position({ x: 0, y: this.sourceFormatBarTop() })
        // 与页面内容同级，按声明顺序悬浮；后续菜单和遮罩必须覆盖分类栏。
        .zIndex(0)
      }

      this.bookSourceTitleBar()

      if (!this.selectionMode && !this.isImporting && !this.isBatchOperating) {
        this.addSourceFloatingButton()
      }

      Column()
        .width(1)
        .height(1)
        .position({ x: this.contextMenuX, y: this.contextMenuY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showSourceActionDialog, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
          this.sourceActionDialog()
        }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
          this.showSourceActionDialog = false;
        }))

      Column()
        .width(1)
        .height(1)
        .position({ x: this.contextMenuX, y: this.contextMenuY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showSourceGroupActionMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
          this.sourceGroupActionMenu()
        }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
          this.showSourceGroupActionMenu = false;
        }))

      if (this.webImportActive) {
        Web({ src: 'about:blank', controller: this.webImportController })
          .width(1)
          .height(1)
          .opacity(0.01)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .mixedMode(MixedMode.All)
          .onControllerAttached(() => {
            this.startWebImportDownload();
          })
      }

      // Full source-rule scripts need a host owned by this visible route. The host can rebuild
      // itself between large user libraries without depending on the hidden home page lifecycle.
      BookSourceStageRuntimeHost()

      // Keep one JS runtime mounted for the lifetime of this page. Creating a new
      // controller for every click can fire onControllerAttached before about:blank
      // is ready, leaving runJavaScript pending forever on some Harmony devices.
      Web({ src: 'about:blank', controller: this.loginRuntimeController })
        .width(1)
        .height(1)
        .opacity(0.01)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onPageBegin(() => {
          this.loginRuntimeReady = false;
        })
        .onPageEnd(() => {
          this.loginRuntimeReady = true;
          const pageResolve = this.loginRuntimeWebViewPageResolve;
          this.loginRuntimeWebViewPageResolve = null;
          if (pageResolve) pageResolve();
          this.continueLoginRuntime();
        })

      if (this.deleteParticleBursts.length > 0) {
        DeleteParticleLayer({ bursts: this.deleteParticleBursts })
      }
    }
    .id('book_source_root')
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .onAreaChange((_oldValue: Area, newValue: Area) => this.updateContextViewport(newValue))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  bookSourceTitleBar() {
    Row() {
      if (this.selectionMode) {
        // 多选顶栏：左“完成”退出，中间已选数量，右“全选”。
        ImmersiveHeaderAction({
          label: '完成',
          actionEnabled: !this.isBatchOperating,
          accessibilityLabel: '退出多选',
          onTap: () => this.exitSelectionMode()
        })
          .margin({ left: AppSpacing.XL })
        Text(this.selectedSourceUrls.length > 0 ? `已选 ${this.selectedSourceUrls.length} 个书源` : '选择书源')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .layoutWeight(1)
        ImmersiveHeaderAction({
          label: this.isAllSelected() ? '取消全选' : '全选',
          tint: this.accentColor(),
          actionEnabled: !this.isBatchOperating,
          onTap: () => this.toggleAllSources()
        })
      } else {
        ImmersiveBackButton({ iconColor: this.primaryTextColor(), darkMode: this.appDarkMode,
          buttonSize: 40, containerWidth: 56, materialScale: 0.83, compactLayout: true,
          onBack: () => router.back() })

        Text('书源管理')
          .fontSize(AppFontSize.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        this.sourceHeaderCircleButton({ icon: $r('sys.symbol.magnifyingglass'),
          active: this.sourceSearchOpen || this.searchText.trim().length > 0,
          label: '搜索书源', badge: '', busy: false, onTap: () => {
            this.toggleSourceSearch();
          } })
        this.sourceFilterButton()
        this.sourceMoreButton()
      }
    }
    .width('100%')
    .height(56 + this.statusBarHeight)
    .padding({ right: AppSpacing.XL, top: this.statusBarHeight })
    .alignItems(VerticalAlign.Center)
    .position({ x: 0, y: 0 })
    .translate({ y: -Math.min(56, this.sourceHeaderCollapseValue()) })
    .opacity(this.sourceHeaderRowOpacity(0, 56))
    .hitTestBehavior(this.sourceHeaderRowHitTest(0, 56))
  }

  @Builder
  addSourceFloatingButton() {
    Stack() {
      ImmersiveMaterialSurface({
        surfaceWidth: 52,
        surfaceHeight: 52,
        darkMode: this.appDarkMode,
        fallbackColor: this.cardColor(),
        glowColor: `#40${this.accentColor().substring(1)}`
      }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(25)
          .fontColor([this.accentColor()])
      }
    }
    .width(52)
    .height(52)
    .margin({ right: AppSpacing.XXL, bottom: this.navBarHeight + 22 })
    .accessibilityText('新增书源')
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .translate({ y: (52 + this.navBarHeight + 38) * this.sourceChromeCollapseProgress() })
    .opacity(1 - this.sourceChromeCollapseProgress())
    .hitTestBehavior(this.sourceChromeCollapseProgress() < 0.5 ? HitTestMode.Default : HitTestMode.None)
    .onClick(() => {
      this.showAddDialog = true;
    })
    .bindPopup(this.showAddDialog, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
      this.addSourceDropdown()
    }, Placement.TopRight, this.appDarkMode, this.accentColor(), () => {
      this.showAddDialog = false;
    }))
  }

  @Builder
  addSourceDropdown() {
    Scroll() {
      Column() {
        this.popupActionItem($r('sys.symbol.plus'), '新建原生书源', this.primaryTextColor(), () => {
          this.showAddDialog = false;
          router.pushUrl({
            url: 'pages/NativeSourceEdit',
            params: { bookSourceUrl: '' }
          });
        }, '推荐')
        this.popupActionItem($r('sys.symbol.plus'), '新建兼容书源', this.primaryTextColor(), () => {
          this.showAddDialog = false;
          router.pushUrl({
            url: 'pages/BookSourceEdit',
            params: { bookSourceUrl: '' }
          });
        })
        this.popupActionItem($r('sys.symbol.arrow_right_up_and_square'), '从 URL 导入', this.primaryTextColor(), () => {
          this.showAddDialog = false;
          this.showImportUrlDialog = true;
        })
        this.popupActionItem($r('sys.symbol.download'), '从文件导入', this.primaryTextColor(), () => {
          this.showAddDialog = false;
          this.importFromFile();
        })
        Text('书源由你自行提供，请确认你有权访问对应的网页')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('100%')
          .padding({ left: 12, right: 12, top: AppSpacing.SM, bottom: AppSpacing.SM })

      }
      .width('100%')
    }
    .width(188)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  sourceBatchActions(): MultiSelectBarAction[] {
    const any = this.selectedSourceUrls.length > 0 && !this.isBatchOperating;
    return [
      MultiSelectBarAction.of('enable', '启用', $r('sys.symbol.checkmark_circle'), any),
      MultiSelectBarAction.of('disable', '禁用', $r('sys.symbol.minus_circle'), any),
      MultiSelectBarAction.of('group', '分组', $r('sys.symbol.folder'), any),
      MultiSelectBarAction.of('delete', '删除', $r('sys.symbol.trash'), any, true),
      MultiSelectBarAction.of('more', '更多', $r('sys.symbol.more'), any)
    ];
  }

  onSourceBatchAction(key: string): void {
    if (this.selectedSourceUrls.length === 0 || this.isBatchOperating) return;
    if (key === 'enable') {
      this.batchSetEnabled(true);
    } else if (key === 'disable') {
      this.batchSetEnabled(false);
    } else if (key === 'group') {
      this.groupNameInput = this.commonSelectedGroupName();
      this.showGroupDialog = true;
    } else if (key === 'delete') {
      this.showBatchDeleteDialog = true;
    } else if (key === 'more') {
      this.showMoreActionDialog = true;
    }
  }

  @Builder
  batchMorePopupMenu() {
    Scroll() {
      Column() {
        PopupMenuHeader(`已选择 ${this.selectedSourceUrls.length} 个书源`, this.subTextColor())
        this.popupActionItem($r('sys.symbol.checkmark_shield'), '校验所选', this.primaryTextColor(), () => {
          this.showMoreActionDialog = false;
          this.checkSelectedSources();
        })
        this.popupActionItem($r('sys.symbol.checkmark_circle'), '启用发现', this.primaryTextColor(), () => {
          this.showMoreActionDialog = false;
          this.batchSetExploreEnabled(true);
        })
        this.popupActionItem($r('sys.symbol.minus_circle'), '禁用发现', this.primaryTextColor(), () => {
          this.showMoreActionDialog = false;
          this.batchSetExploreEnabled(false);
        })
        this.popupActionItem($r('sys.symbol.lock'), '锁定', this.primaryTextColor(), () => {
          this.showMoreActionDialog = false;
          this.batchSetLocked(true);
        })
        this.popupActionItem($r('sys.symbol.lock_open'), '解锁', this.primaryTextColor(), () => {
          this.showMoreActionDialog = false;
          this.batchSetLocked(false);
        })
        this.popupActionItem($r('sys.symbol.download'), '导出 JSON', this.primaryTextColor(), () => {
          this.showMoreActionDialog = false;
          this.exportSelectedSources();
        })
      }
      .width('100%')
    }
    .width(188)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  popupActionItem(icon: Resource, label: string, color: string, action: () => void, badge: string = '') {
    PopupMenuAction(icon, label, color, action, true, badge, this.accentColor())
  }

  /** 从 URL 导入书源 */
  @Builder
  importUrlDialogContent() {
    Column() {
      Text('从URL导入')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.XL })

      TextInput({ placeholder: '请输入书源URL', text: this.importUrl })
        .width('100%')
        .height(48)
        .borderRadius(ThemeRuntime.mediumRadius())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.placeholderTextColor())
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        .margin({ bottom: AppSpacing.MD })
        .onChange((value: string) => {
          this.importUrl = value;
        })

      Text('地址由你自行提供，请确认你有权使用其中的书源并访问对应的网页')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .margin({ bottom: AppSpacing.XL })

      Row() {
        Button('取消')
          .width('45%')
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showImportUrlDialog = false;
            this.importUrl = '';
          })

        Button('导入')
          .width('45%')
          .height(44)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.importFromUrl();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .padding(AppSpacing.XXXL)
  }

  /** 批量删除确认 */
  @Builder
  batchDeleteDialogContent() {
    Column() {
      Text('确认删除')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.LG })

      Text(`确定删除已选择的 ${this.selectedSourceUrls.length} 个书源吗？删除后不可恢复。`)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.secondaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.XXL })

      Row() {
        Button('取消')
          .width('45%')
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showBatchDeleteDialog = false;
          })

        Button('删除')
          .width('45%')
          .height(44)
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode))
          .onClick(() => {
            this.showBatchDeleteDialog = false;
            this.batchDeleteSelectedSources();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .padding(AppSpacing.XXXL)
  }

  /** 设置书源分组 */
  @Builder
  sourceGroupDialogContent() {
    Column() {
      Text('设置书源分组')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.LG })

      Text(this.groupActionSourceUrl ? `书源：${this.actionGroupingSourceName()}` :
        `已选择 ${this.selectedSourceUrls.length} 个书源`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.LG })

      TextInput({ placeholder: '输入新分组名称，留空为未分组', text: this.groupNameInput })
        .width('100%')
        .height(44)
        .borderRadius(ThemeRuntime.mediumRadius())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.placeholderTextColor())
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        .onChange((value: string) => {
          this.groupNameInput = value;
        })

      if (this.getSourceGroups().length > 0) {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.getSourceGroups(), (group: string) => {
              Text(group)
                .fontSize(AppFontSize.BODY)
                .fontColor(this.secondaryTextColor())
                .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
                .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
                .borderRadius(ThemeRuntime.buttonRadius())
                .margin({ right: AppSpacing.MD, top: AppSpacing.MD })
                .onClick(() => {
                  this.groupNameInput = group;
                })
            })
          }
          .width('100%')
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .width('100%')
        .constraintSize({ maxHeight: 240 })
        .scrollBar(BarState.Off)
      }

      Row() {
        Button('取消')
          .width('45%')
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.closeSourceGroupDialog();
          })

        Button('保存')
          .width('45%')
          .height(44)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.applySelectedSourceGroup();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .margin({ top: AppSpacing.XL })
    }
    .width('100%')
    .padding(AppSpacing.XXXL)
  }

  /** 校验进度与结果 */
  @Builder
  checkProgressDialogContent() {
    Column() {
      Text(this.isCheckingSources ? '正在校验书源' : '校验完成')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.LG })

      if (this.isCheckingSources) {
        LoadingProgress()
          .width(42)
          .height(42)
          .color(this.accentColor())
          .margin({ bottom: AppSpacing.LG })
      }

      Text(this.checkDialogStatusText())
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.LG })

      Progress({ value: this.checkDone, total: Math.max(this.checkTotal, 1), type: ProgressType.Linear })
        .width('100%')
        .height(8)
        .color(this.buttonColor())
        .backgroundColor(this.inputColor())
        .margin({ bottom: AppSpacing.LG })

      Text(`${this.checkDone}/${this.checkTotal}`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .margin({ bottom: this.isCheckingSources ? 0 : 12 })

      if (this.isCheckingSources) {
        Row({ space: AppSpacing.MD }) {
          Button('取消', { type: ButtonType.Normal })
            .layoutWeight(1)
            .height(42)
            .borderRadius(ThemeRuntime.buttonRadius())
            .fontSize(AppFontSize.BODY)
            .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
            .fontColor(this.primaryTextColor())
            .onClick(() => {
              this.cancelBookSourceCheck(true);
            })

          Button('后台', { type: ButtonType.Normal })
            .layoutWeight(1)
            .height(42)
            .borderRadius(ThemeRuntime.buttonRadius())
            .fontSize(AppFontSize.BODY)
            .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
            .fontColor(DialogStyle.text('primary', this.appDarkMode))
            .onClick(() => {
              this.continueBookSourceCheckInBackground();
            })
        }
        .width('100%')
        .margin({ top: AppSpacing.XL })
      }

      if (!this.isCheckingSources) {
        if (this.checkResultDetails.length > 0) {
          Scroll() {
            Column() {
              ForEach(this.checkResultDetails, (name: string, index: number) => {
                Text(name)
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.subTextColor())
                  .width('100%')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ bottom: index === this.checkResultDetails.length - 1 ? 0 : 6 })
              }, (name: string, index: number) => `${index}-${name}`)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .width('100%')
          .height(Math.min(this.checkResultDetails.length * 40 + 20, 160))
          .padding(AppSpacing.MD)
          .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
          .borderRadius(ThemeRuntime.mediumRadius())
          .margin({ bottom: AppSpacing.XL })
          .scrollBar(BarState.Off)
        }

        if (this.checkTlsTrustHosts.length > 0) {
          Button(`信任证书并重试（${this.checkTlsTrustHosts.length} 个主机）`, { type: ButtonType.Normal })
            .width('100%')
            .height(42)
            .borderRadius(ThemeRuntime.buttonRadius())
            .fontSize(AppFontSize.BODY)
            .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
            .fontColor(DialogStyle.text('danger', this.appDarkMode))
            .margin({ bottom: AppSpacing.MD })
            .onClick(() => {
              this.trustCheckCertificateHostsAndRetry();
            })
        }

        Row({ space: AppSpacing.MD }) {
          if (this.checkInvalidAction === 'none') {
            Button('禁用失败项', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(42)
              .borderRadius(ThemeRuntime.buttonRadius())
              .fontSize(AppFontSize.CAPTION)
              .enabled(this.checkBadUrls.length > 0 && !this.isBatchOperating)
              .backgroundColor(DialogStyle.fill(this.checkBadUrls.length > 0 && !this.isBatchOperating ? 'primary' : 'cancel', this.appDarkMode))
              .fontColor(this.checkBadUrls.length > 0 && !this.isBatchOperating ? DialogStyle.text('primary', this.appDarkMode) : this.subTextColor())
              .onClick(() => {
                this.disableFailedCheckedSources();
              })

            Button('删除失败项', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(42)
              .borderRadius(ThemeRuntime.buttonRadius())
              .fontSize(AppFontSize.CAPTION)
              .enabled(this.checkBadUrls.length > 0 && !this.isBatchOperating)
              .backgroundColor(DialogStyle.fill(this.checkBadUrls.length > 0 && !this.isBatchOperating ? 'danger' : 'cancel', this.appDarkMode))
              .fontColor(this.checkBadUrls.length > 0 && !this.isBatchOperating ? DialogStyle.text('danger', this.appDarkMode) : this.subTextColor())
              .onClick(() => {
                this.deleteFailedCheckedSources();
              })
          }

          Button('关闭', { type: ButtonType.Normal })
            .layoutWeight(1)
            .height(42)
            .borderRadius(ThemeRuntime.buttonRadius())
            .fontSize(AppFontSize.CAPTION)
            .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
            .fontColor(this.primaryTextColor())
            .onClick(() => {
              this.showCheckDialog = false;
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }
    }
    .width('100%')
    .padding(AppSpacing.XXXL)
    .alignItems(HorizontalAlign.Center)
  }

  /** 导入中 */
  @Builder
  importingDialogContent() {
    Column() {
      LoadingProgress()
        .width(46)
        .height(46)
        .color(this.accentColor())

      Text('正在导入书源...')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .margin({ top: AppSpacing.LG })

      Text('请稍候')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .margin({ top: AppSpacing.SM })
    }
    .width('100%')
    .padding({ left: AppSpacing.XXXL, right: AppSpacing.XXXL, top: AppSpacing.XXXL, bottom: AppSpacing.XXXL })
    .alignItems(HorizontalAlign.Center)
  }

  /** 批量操作中 */
  @Builder
  batchOperatingDialogContent() {
    Column() {
      LoadingProgress()
        .width(46)
        .height(46)
        .color(this.accentColor())

      Text(this.batchOperationText)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .margin({ top: AppSpacing.LG })

      Text('请稍候')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .margin({ top: AppSpacing.SM })
    }
    .width('100%')
    .padding({ left: AppSpacing.XXXL, right: AppSpacing.XXXL, top: AppSpacing.XXXL, bottom: AppSpacing.XXXL })
    .alignItems(HorizontalAlign.Center)
  }

  syncImportUrlDialog(): void {
    this.importUrlDialogSession.sync(this.getUIContext(), this.showImportUrlDialog, (): void => {
      this.importUrlDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示从URL导入弹窗失败:',
      onDismiss: (): void => {
        this.showImportUrlDialog = false;
      }
    });
  }

  syncBatchDeleteDialog(): void {
    this.batchDeleteDialogSession.sync(this.getUIContext(), this.showBatchDeleteDialog, (): void => {
      this.batchDeleteDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示批量删除弹窗失败:',
      onDismiss: (): void => {
        this.showBatchDeleteDialog = false;
      }
    });
  }

  syncGroupDialog(): void {
    this.sourceGroupDialogSession.sync(this.getUIContext(), this.showGroupDialog, (): void => {
      this.sourceGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示设置分组弹窗失败:',
      onDismiss: (): void => {
        this.closeSourceGroupDialog();
      }
    });
  }

  syncCheckDialog(): void {
    this.checkProgressDialogSession.sync(this.getUIContext(), this.showCheckDialog, (): void => {
      this.checkProgressDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示校验进度弹窗失败:'
    });
  }

  syncIsImporting(): void {
    this.importingDialogSession.sync(this.getUIContext(), this.isImporting, (): void => {
      this.importingDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示导入进度弹窗失败:'
    });
  }

  syncIsBatchOperating(): void {
    this.batchOperatingDialogSession.sync(this.getUIContext(), this.isBatchOperating, (): void => {
      this.batchOperatingDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示批量操作进度弹窗失败:'
    });
  }

  syncCheckOptionsDialog(): void {
    this.checkOptionsDialogSession.sync(this.getUIContext(), this.showCheckOptionsDialog, (): void => {
      this.checkOptionsDialog();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示校验设置弹窗失败:',
      onDismiss: (): void => {
        this.showCheckOptionsDialog = false;
      }
    });
  }

  syncSourceLoginUiDialog(): void {
    this.sourceLoginUiDialogSession.sync(this.getUIContext(), this.showSourceLoginUiDialog, (): void => {
      this.sourceLoginUiDialog();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示登录与接口弹窗失败:'
    });
  }

  @Builder
  checkOptionsDialog() {
    Column({ space: AppSpacing.LG }) {
      Text('校验设置')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')

      Text(this.checkValidationMode === 'exploreReading' ?
        '逐源运行发现、详情、目录与首个非付费章节。登录、验证、VIP 或付费内容只会提示用户处理。' :
        '只有明确的请求或规则错误会标记为失败并参与自动处理；无结果、需要验证和暂时异常不会被禁用或删除。')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .width('100%')

      Row({ space: AppSpacing.MD }) {
        this.checkModeOption('search', '搜索能力')
        this.checkModeOption('exploreReading', '发现/阅读链路')
      }
      .width('100%')

      if (this.checkValidationMode === 'search') {
        this.checkActionOption('仅校验', '记录各类校验状态，校验完成后再手动处理', 'none')
        this.checkActionOption('自动禁用', '仅禁用明确失败的书源，可稍后重新启用', 'disable')
        this.checkActionOption('自动删除', '仅删除明确失败的书源，此操作不可恢复', 'delete', true)
      }

      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showCheckOptionsDialog = false;
          })

        Button('开始校验')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill(this.checkStartRole(), this.appDarkMode))
          .fontColor(DialogStyle.text(this.checkStartRole(), this.appDarkMode))
          .onClick(() => {
            this.startCheckEnabledSources(this.checkValidationMode === 'exploreReading' ?
              'none' : this.checkInvalidAction);
          })
      }
      .width('100%')
      .margin({ top: AppSpacing.XS })
    }
    .width('100%')
    .padding(AppSpacing.XL)
  }

  /** 开始校验：搜索校验并删除失效书源时按删除类按钮显示。 */
  checkStartRole(): DialogButtonRole {
    return this.checkValidationMode === 'search' && this.checkInvalidAction === 'delete' ? 'danger' : 'primary';
  }

  @Builder
  checkModeOption(value: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.checkValidationMode === value ? DialogStyle.text('primary', this.appDarkMode) : this.primaryTextColor())
      .layoutWeight(1)
      .height(38)
      .textAlign(TextAlign.Center)
      .borderRadius(ThemeRuntime.mediumRadius())
      .backgroundColor(this.checkValidationMode === value ? DialogStyle.fill('primary', this.appDarkMode) : DialogStyle.rowFill(this.appDarkMode))
      .onClick(() => {
        this.checkValidationMode = value;
        if (value === 'exploreReading') this.checkInvalidAction = 'none';
      })
  }

  @Builder
  checkActionOption(title: string, description: string, action: string, danger: boolean = false) {
    Row() {
      Text(this.checkInvalidAction === action ? '●' : '○')
        .fontSize(AppFontSize.TITLE)
        .fontColor(this.checkInvalidAction === action ?
          (danger ? '#B71C1C' : this.accentColor()) : this.subTextColor())
        .width(28)

      Column() {
        Text(title)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(danger ? '#B71C1C' : this.primaryTextColor())
        Text(description)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .margin({ top: AppSpacing.XXS })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.checkInvalidAction === action ? DialogStyle.fill(danger ? 'danger' : 'primary', this.appDarkMode) : DialogStyle.rowFill(this.appDarkMode))
    .border({
      width: this.checkInvalidAction === action ? 1 : 0.5,
      color: this.checkInvalidAction === action ? (danger ? '#B71C1C' : this.accentColor()) : this.glassBorderColor()
    })
    .onClick(() => {
      this.checkInvalidAction = action;
    })
  }

  @Builder
  sourceActionDialog() {
    Scroll() {
      Column() {
        this.contextActionItem($r('sys.symbol.magnifyingglass'), '搜索', this.primaryTextColor(),
          () => this.openActionSourceSearch())
        if (this.actionSourceIsNative()) {
          this.contextActionItem($r('sys.symbol.gearshape'), '书源设置', this.primaryTextColor(),
            () => this.openActionSourceSettings())
        }
        if (this.actionSourceNeedsLogin() && !this.actionSourceIsNative()) {
          this.contextActionItem($r('sys.symbol.gearshape'), '书源设置', this.primaryTextColor(),
            () => this.openActionSourceLogin())
        }
        this.contextActionItem($r('sys.symbol.checkmark_shield'), '校验', this.primaryTextColor(),
          () => this.checkActionSource())
        this.contextActionItem($r('sys.symbol.gearshape'), '调试', this.primaryTextColor(),
          () => this.openActionSourceDebug())
        if (this.actionSourceTlsTrusted()) {
          this.contextActionItem($r('sys.symbol.checkmark_shield'), '取消证书信任', '#B26A00',
            () => this.revokeActionSourceTlsTrust())
        }
        this.contextActionItem($r('sys.symbol.pin'), this.actionSourcePinned() ? '取消置顶' : '置顶',
          this.primaryTextColor(), () => this.toggleActionSourcePinned())
        this.contextActionItem($r('sys.symbol.chevron_down'), this.actionSourceAtBottom() ? '取消置底' : '置底',
          this.primaryTextColor(), () => this.toggleActionSourceBottom())
        this.contextActionItem($r('sys.symbol.lock'), this.actionSourceLocked() ? '解锁' : '锁定',
          this.primaryTextColor(), () => this.toggleActionSourceLocked())
        if (!this.actionSourceLocked()) {
          this.contextActionItem($r('sys.symbol.folder'), '分组', this.primaryTextColor(),
            () => this.openActionSourceGroup())
          this.contextActionItem($r('sys.symbol.square_and_pencil'), '修改', this.primaryTextColor(),
            () => this.openActionSourceEdit())
          this.contextActionItem(this.actionSourceEnabled() ? $r('sys.symbol.minus_circle') :
            $r('sys.symbol.checkmark_circle'), this.actionSourceEnabled() ? '禁用' : '启用', this.primaryTextColor(),
            () => this.toggleActionSourceEnabled())
        }
        this.contextActionItem($r('sys.symbol.list_bullet'), '多选', this.primaryTextColor(),
          () => this.enterActionSourceSelection())
        if (!this.actionSourceLocked()) {
          this.contextActionItem($r('sys.symbol.trash'), '删除', ThemeRuntime.dangerColor(this.appDarkMode), () => {
              this.showSourceActionDialog = false;
              this.openSourceDeleteDialog();
            })
        }

      }
      .width('100%')
    }
    .width(188)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  sourceLoginUiDialog() {
    Column() {
      Text(`${this.actionSourceName()} · 登录与接口`)
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ bottom: AppSpacing.LG })
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          this.sourceLoginTitleHeight = Number(newValue.height);
        })

      Scroll() {
        Column({ space: AppSpacing.MD }) {
          ForEach(this.sourceLoginItems, (item: BookSourceLoginItem, index: number) => {
            if (this.isSourceLoginInput(item)) {
              Column({ space: AppSpacing.XS }) {
                Text(item.name)
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.subTextColor())
                  .width('100%')
                Row({ space: AppSpacing.MD }) {
                  TextInput({ text: item.value, placeholder: item.placeholder || item.name })
                    .type(item.type.toLowerCase() === 'password' ? InputType.Password : InputType.Normal)
                    .layoutWeight(1)
                    .height(42)
                    .borderRadius(ThemeRuntime.mediumRadius())
                    .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
                    .fontColor(this.primaryTextColor())
                    .placeholderColor(this.placeholderTextColor())
                    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
                    .enabled(!this.isExecutingLoginAction)
                    .onChange((value: string) => {
                      this.updateSourceLoginInput(index, value);
                    })
                  if (item.action) {
                    Button(this.isExecutingLoginAction ? '执行中' : '执行', { type: ButtonType.Normal })
                      .width(68)
                      .height(42)
                      .fontSize(AppFontSize.BODY)
                      .fontColor(this.primaryTextColor())
                      .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
                      .enabled(!this.isExecutingLoginAction)
                      .onClick(() => {
                        this.executeSourceLoginAction(item);
                      })
                  }
                }
                .width('100%')
              }
              .width('100%')
            } else if (this.isSourceLoginToggle(item)) {
              Row({ space: AppSpacing.LG }) {
                Column({ space: AppSpacing.XXS }) {
                  Text(this.sourceLoginItemDisplayName(item))
                    .fontSize(AppFontSize.BODY)
                    .fontColor(this.primaryTextColor())
                    .width('100%')
                  Text(this.sourceLoginToggleOn(item) ? '已开启' : '已关闭')
                    .fontSize(AppFontSize.CAPTION)
                    .fontColor(this.sourceLoginToggleOn(item) ? this.accentColor() : this.subTextColor())
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                AdaptiveSwitch({
                  isOn: this.sourceLoginToggleOn(item),
                  switchEnabled: !this.isExecutingLoginAction,
                  onChange: (isOn: boolean) => {
                    this.updateSourceLoginToggle(index, isOn);
                  }
                })
              }
              .width('100%')
              .height(48)
              .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
              .borderRadius(ThemeRuntime.mediumRadius())
              .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
            } else if (this.isSourceLoginSelect(item)) {
              Row({ space: AppSpacing.LG }) {
                Text(this.sourceLoginItemDisplayName(item))
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.primaryTextColor())
                  .layoutWeight(1)
                  .maxLines(2)
                Select(this.sourceLoginSelectOptions(item))
                  .font({ family: this.applicationFontFamily })
                  .optionFont({ family: this.applicationFontFamily })
                  .selectedOptionFont({ family: this.applicationFontFamily })
                  .selected(this.sourceLoginSelectIndex(item))
                  .value(this.sourceLoginChoiceValue(item))
                  .fontColor(this.primaryTextColor())
                  .selectedOptionFontColor(this.accentColor())
                  .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
                  .divider(null)
                  .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
                  .menuBackgroundBlurStyle(BlurStyle.NONE)
                  .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
                  .enabled(!this.isExecutingLoginAction)
                  .onSelect((selectedIndex: number) => {
                    this.updateSourceLoginSelect(index, selectedIndex);
                  })
              }
              .width('100%')
              .height(48)
              .padding({ left: AppSpacing.LG, right: AppSpacing.MD })
              .borderRadius(ThemeRuntime.mediumRadius())
              .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
            } else {
              Button(this.isExecutingLoginAction && item.action ? `执行中 · ${item.name}` :
                this.sourceLoginButtonLabel(item),
                { type: ButtonType.Normal })
                .width('100%')
                .height(40)
                .fontSize(AppFontSize.BODY)
                .fontColor(item.action ? this.primaryTextColor() : this.subTextColor())
                .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
                .enabled(!!item.action && !this.isExecutingLoginAction)
                .onClick(() => {
                  this.executeSourceLoginAction(item);
                })
            }
          }, (item: BookSourceLoginItem, index: number) => this.sourceLoginItemRenderKey(item, index))
        }
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      // 系统对话框超高会直接裁掉底部，且自适应高度的 Column 里 flexShrink 不生效，
      // 所以按窗口高度减去标题和按钮的实测高度给表单定上限，按钮始终留在对话框内。
      .constraintSize({ maxHeight: this.sourceLoginScrollMaxHeight() })
      .scrollBar(BarState.Off)

      Row({ space: AppSpacing.MD }) {
        Button('关闭')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.saveSourceLoginInputs();
            this.showSourceLoginUiDialog = false;
            this.sourceLoginItems = [];
            this.actionSourceUrl = '';
            this.actionSourceDetail = null;
            this.invalidateSourceLoginStatus();
          })

        if (this.sourceLoginSupportsConfirmAction(this.actionSourceDetail)) {
          Button(this.isExecutingLoginAction ? '登录中...' : '确认登录')
            .layoutWeight(1)
            .height(42)
            .fontSize(AppFontSize.BODY)
            .fontColor(DialogStyle.text('primary', this.appDarkMode))
            .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
            .enabled(!this.isExecutingLoginAction)
            .onClick(() => {
              this.confirmSourceLoginInputs();
            })
        }
      }
      .width('100%')
      .margin({ top: AppSpacing.LG })
      .onAreaChange((_oldValue: Area, newValue: Area) => {
        this.sourceLoginFooterHeight = Number(newValue.height);
      })
    }
    .width('100%')
    .padding(AppSpacing.XXL)
  }

  sourceLoginScrollMaxHeight(): number {
    const available = ImmersiveMaterialRuntime.dialogContentMaxHeight() - AppSpacing.XXL * 2 -
      this.sourceLoginTitleHeight - AppSpacing.LG - this.sourceLoginFooterHeight - AppSpacing.LG;
    return Math.max(96, Math.min(430, Math.floor(available)));
  }

  @Builder
  contextActionItem(icon: Resource, label: string, color: string, action: () => void) {
    PopupMenuAction(icon, label, color, action)
  }

  /** 名称独占主行；次要信息允许换行，不再从右侧挤占名称宽度。 */
  @Builder
  sourceSummary(source: BookSource) {
    Column({ space: AppSpacing.XS }) {
      Row() {
        Text(source.bookSourceName)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (source.isPinned) {
          this.sourceStatusIcon($r('sys.symbol.pin'), this.accentColor(), '已置顶')
        }
        if (source.isLocked) {
          this.sourceStatusIcon($r('sys.symbol.lock'), this.subTextColor(), '已锁定')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        if (this.sourceFormatFilter === 'all') {
          this.sourceMetadataText(source.sourceFormat === 'native' ? '原生' : '兼容', this.subTextColor())
        }
        if (source.bookSourceGroup && source.bookSourceGroup !== this.activeSourceGroup) {
          Text(source.bookSourceGroup)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.secondaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 120 })
            .margin({ right: AppSpacing.MD, bottom: AppSpacing.XXS })
            .accessibilityText('分组：' + source.bookSourceGroup)
        }
        this.sourceMetadataText(this.sourceValidationStatusLabel(source.validationStatus),
          this.sourceValidationStatusColor(source.validationStatus))
        if (this.sourceNeedsLogin(source)) {
          this.sourceMetadataText(this.listSourceLoggedIn(source) ? '已登录' : '待登录',
            this.listSourceLoggedIn(source) ? this.subTextColor() : ThemeRuntime.dangerColor(this.appDarkMode))
        }
        // 默认启用状态不再反复占位，关闭的能力仍明确显示。
        if (!source.enabled) {
          this.sourceMetadataText('已禁用', ThemeRuntime.dangerColor(this.appDarkMode))
        }
        if (!source.enabledExplore) {
          this.sourceMetadataText('发现关闭', this.subTextColor())
        }
        if (this.isSourceAtBottom(source)) {
          this.sourceMetadataText('已置底', this.subTextColor())
        }
      }
      .width('100%')

      Text(source.bookSourceUrl)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .gesture(LongPressGesture({ repeat: false }).onAction((event: GestureEvent) => {
      if (!this.selectionMode && !this.isBatchOperating) this.openSourceActions(source, event);
    }))
  }

  @Builder
  sourceMetadataText(label: string, color: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(color)
      .maxLines(1)
      .margin({ right: AppSpacing.MD, bottom: AppSpacing.XXS })
  }

  @Builder
  sourceStatusIcon(icon: Resource, color: string, accessibilityLabel: string) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(icon)
        .fontSize(16)
        .fontColor([color])
    }
    .width(24)
    .height(24)
    .borderRadius(12)
    .backgroundColor(this.inputColor())
    .margin({ left: AppSpacing.SM })
    .accessibilityText(accessibilityLabel)
  }

  sourceValidationStatusLabel(validationStatus: number): string {
    if (validationStatus === BookSource.VALIDATION_PASSED) return '通过';
    if (validationStatus === BookSource.VALIDATION_FAILED) return '失败';
    if (validationStatus === BookSource.VALIDATION_NO_RESULTS) return '无结果';
    if (validationStatus === BookSource.VALIDATION_NEEDS_VERIFICATION) return '需要验证';
    if (validationStatus === BookSource.VALIDATION_TEMPORARY_ERROR) return '暂时异常';
    return '未校验';
  }

  sourceValidationStatusColor(validationStatus: number): string {
    if (validationStatus === BookSource.VALIDATION_PASSED) return ThemeRuntime.successColor(this.appDarkMode);
    if (validationStatus === BookSource.VALIDATION_FAILED) return ThemeRuntime.dangerColor(this.appDarkMode);
    if (validationStatus === BookSource.VALIDATION_NO_RESULTS) return '#8A6D3B';
    if (validationStatus === BookSource.VALIDATION_NEEDS_VERIFICATION) return '#1565C0';
    if (validationStatus === BookSource.VALIDATION_TEMPORARY_ERROR) return '#F57C00';
    return this.subTextColor();
  }

  @Builder
  sourceDisableSwipeAction(source: BookSource) {
    Column({ space: AppSpacing.XS }) {
      SymbolGlyph(source.enabled ? $r('sys.symbol.minus_circle') : $r('sys.symbol.checkmark_circle'))
        .fontSize(22)
        .fontColor(['#FFFFFF'])
      Text(source.enabled ? '禁用' : '启用')
        .fontSize(AppFontSize.CAPTION)
        .fontColor('#FFFFFF')
    }
    .width(64)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.buttonColor())
    .onClick(() => {
      if (!this.selectionMode && !this.isBatchOperating) this.toggleSourceEnabled(source);
    })
  }

  @Builder
  sourceSwipeCard(source: BookSource) {
    Row() {
      if (this.selectionMode) {
        this.sourceSelectionSafeArea(source)
      }
      if (this.sourceDragEnabled()) {
        Stack({ alignContent: Alignment.Center }) {
          Text('☰')
            .fontSize(AppFontSize.SUBTITLE)
            .fontColor(this.subTextColor())
        }
        .width(52)
        .height(56)
        .margin({ left: -8, right: AppSpacing.XS })
        .hitTestBehavior(HitTestMode.Transparent)
        .accessibilityText(`长按拖动排序：${source.bookSourceName}`)
      }
      this.sourceSummary(source)
    }
    .width('100%')
    .padding(AppSpacing.LG)
    .backgroundColor(this.glassCardColor())
    .borderRadius(ThemeRuntime.mediumRadius())
    .opacity(this.isSourceDissolving(source) ? 0 : (source.enabled ? 1 : 0.45))
    .scale(ListDissolve.scale(this.isSourceDissolving(source)))
    .blur(ListDissolve.blur(this.isSourceDissolving(source)))
    .hitTestBehavior(this.isSourceDissolving(source) ? HitTestMode.None : HitTestMode.Default)
    .id(this.sourceCardElementId(source.bookSourceUrl))
    .onClick(() => {
      if (this.isBatchOperating) return;
      if (this.selectionMode) {
        this.toggleSourceSelected(source.bookSourceUrl)
      } else {
        this.openSourceActions(source)
      }
    })
  }

  private sourceSwipeActions(source: BookSource): HdsSwipeActionOptions {
    if (this.selectionMode || source.isLocked) return { icons: [] };
    return { icons: [
      { icon: new SymbolGlyphModifier(source.enabled ? $r('sys.symbol.minus_circle') : $r('sys.symbol.checkmark_circle')), backgroundColor: this.buttonColor(), iconOptions: { accessibilityText: source.enabled ? '禁用书源' : '启用书源' }, onAction: () => this.toggleSourceEnabled(source) },
      { icon: new SymbolGlyphModifier($r('sys.symbol.trash')), backgroundColor: ThemeRuntime.dangerColor(this.appDarkMode), iconOptions: { accessibilityText: '删除书源' }, onAction: () => this.deleteSourceFromSwipe(source) }
    ] };
  }

  @Builder
  sourceFallbackSwipeActions(source: BookSource) {
    Row() {
      this.sourceDisableSwipeAction(source)
      this.sourceDeleteSwipeAction(source)
    }
    .height('100%')
  }

  @Builder
  sourceDeleteSwipeAction(source: BookSource) {
    Column({ space: AppSpacing.XS }) {
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(22)
        .fontColor(['#FFFFFF'])
      Text('删除')
        .fontSize(AppFontSize.CAPTION)
        .fontColor('#FFFFFF')
    }
    .width(64)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeRuntime.dangerColor(this.appDarkMode))
    .onClick(() => {
      if (!this.selectionMode && !this.isBatchOperating) this.deleteSourceFromSwipe(source);
    })
  }

  @Builder
  sourceDeleteDialogContent() {
    Column() {
      Text('删除书源')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)

      Text(`确定删除“${this.actionSourceName()}”吗？删除后不可恢复。`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: AppSpacing.LG, bottom: AppSpacing.XXL })

      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showSourceDeleteDialog = false;
            this.actionSourceUrl = '';
          })

        Button('删除')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode))
          .onClick(() => {
            this.deleteActionSource();
          })
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  @Builder
  sourceVirtualScrollbar() {
    if (this.sourceShouldShowVirtualScrollbar()) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column()
          .width(3)
          .height(this.sourceScrollbarViewportHeight())
          .borderRadius(2)
          .backgroundColor(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ right: AppSpacing.XXS })
          .hitTestBehavior(HitTestMode.None)
        Column()
          .width(this.sourceScrollbarDragging ? 6 : 4)
          .height(this.sourceScrollbarThumbLength())
          .borderRadius(3)
          .backgroundColor(this.appDarkMode ? '#BFD5D8DE' : '#A87A6F63')
          .margin({ right: AppSpacing.XXS })
          .translate({ y: this.sourceDisplayedScrollbarThumbOffset() })
          .hitTestBehavior(HitTestMode.None)
      }
      .width(24)
      .height(this.sourceScrollbarViewportHeight())
      .translate({ y: this.sourceListTopInset() - this.sourceHeaderCollapseValue() })
      .zIndex(10)
      .gesture(
        GestureGroup(GestureMode.Exclusive,
          PanGesture({ direction: PanDirection.Vertical, distance: 1 })
            .onActionStart((event: GestureEvent) => this.beginSourceScrollbarDrag(event))
            .onActionUpdate((event: GestureEvent) => this.updateSourceScrollbarDrag(event))
            .onActionEnd((event: GestureEvent) => this.endSourceScrollbarDrag(event))
            .onActionCancel(() => this.cancelSourceScrollbarDrag()),
          TapGesture().onAction((event: GestureEvent) => this.jumpSourceScrollbarToPointer(event))
        )
      )
    }
  }

  sourceShouldShowVirtualScrollbar(): boolean {
    return this.sourceScrollbarViewportHeight() > 0 && this.sources.length > this.sourceVisibleItemCount;
  }

  sourceScrollbarViewportHeight(): number {
    return Math.max(0, this.sourceListViewportHeight - this.sourceListTopInset() + this.sourceHeaderCollapseValue());
  }

  sourceScrollbarThumbLength(): number {
    return VirtualListScrollbar.thumbLength(this.sourceScrollbarViewportHeight(),
      this.sources.length, this.sourceVisibleItemCount);
  }

  sourceScrollbarThumbOffset(): number {
    return VirtualListScrollbar.thumbOffset(this.sourceScrollbarViewportHeight(),
      this.sourceScrollbarThumbLength(), this.sources.length,
      this.sourceFirstVisibleIndex, this.sourceVisibleItemCount);
  }

  sourceDisplayedScrollbarThumbOffset(): number {
    return this.sourceScrollbarDragging ? this.sourceScrollbarDragOffset : this.sourceScrollbarThumbOffset();
  }

  sourceScrollbarPointerY(event: GestureEvent): number {
    const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    return finger ? finger.localY : 0;
  }

  beginSourceScrollbarDrag(event: GestureEvent): void {
    const thumbLength = this.sourceScrollbarThumbLength();
    const currentOffset = this.sourceScrollbarThumbOffset();
    const pointerY = this.sourceScrollbarPointerY(event);
    this.sourceScrollbarDragging = true;
    this.sourceScrollbarDragOffset = currentOffset;
    if (pointerY >= currentOffset && pointerY <= currentOffset + thumbLength) {
      this.sourceScrollbarPointerAnchor = pointerY - currentOffset;
    } else {
      this.sourceScrollbarPointerAnchor = thumbLength / 2;
      this.updateSourceScrollbarFromPointer(pointerY);
    }
  }

  updateSourceScrollbarDrag(event: GestureEvent): void {
    if (!this.sourceScrollbarDragging) return;
    this.updateSourceScrollbarFromPointer(this.sourceScrollbarPointerY(event));
  }

  endSourceScrollbarDrag(event: GestureEvent): void {
    if (!this.sourceScrollbarDragging) return;
    this.updateSourceScrollbarFromPointer(this.sourceScrollbarPointerY(event));
    this.sourceScrollbarDragging = false;
  }

  cancelSourceScrollbarDrag(): void {
    this.sourceScrollbarDragging = false;
  }

  jumpSourceScrollbarToPointer(event: GestureEvent): void {
    this.sourceScrollbarPointerAnchor = this.sourceScrollbarThumbLength() / 2;
    this.updateSourceScrollbarFromPointer(this.sourceScrollbarPointerY(event));
  }

  updateSourceScrollbarFromPointer(pointerY: number): void {
    const thumbLength = this.sourceScrollbarThumbLength();
    const viewportHeight = this.sourceScrollbarViewportHeight();
    const offset = VirtualListScrollbar.clampThumbOffset(viewportHeight, thumbLength,
      pointerY - this.sourceScrollbarPointerAnchor);
    this.sourceScrollbarDragOffset = offset;
    // 滑块到底时直接滚到列表底部，否则按首行定位。
    const atEnd = VirtualListScrollbar.reachesEnd(viewportHeight, thumbLength, offset);
    const targetIndex = atEnd ? Math.max(0, this.sources.length - 1) :
      VirtualListScrollbar.firstVisibleIndex(viewportHeight, thumbLength,
        this.sources.length, this.sourceVisibleItemCount, offset);
    this.sourceFirstVisibleIndex = targetIndex;
    this.queueSourceScrollbarTarget(targetIndex, atEnd);
  }

  queueSourceScrollbarTarget(targetIndex: number, atEnd: boolean = false): void {
    this.sourceScrollbarPendingIndex = targetIndex;
    this.sourceScrollbarPendingAtEnd = atEnd;
    if (this.sourceScrollbarUpdateTimer >= 0) return;
    this.sourceScrollbarUpdateTimer = setTimeout(() => {
      this.sourceScrollbarUpdateTimer = -1;
      const pending = this.sourceScrollbarPendingIndex;
      this.sourceScrollbarPendingIndex = -1;
      if (pending < 0 || this.sources.length === 0) return;
      const target = Math.max(0, Math.min(pending, this.sources.length - 1));
      try {
        if (this.sourceScrollbarPendingAtEnd) {
          this.sourceListScroller.scrollEdge(Edge.Bottom);
          return;
        }
        // 顶部 spacer 按列数占满一整行，源条目索引与 ListItem 索引相差一个列数。
        this.sourceListScroller.scrollToIndex(target + this.sourceListLaneCount(), false, ScrollAlign.START);
      } catch (e) {
        console.warn('拖动书源滚动条定位失败:', e);
      }
    }, 16);
  }

  sourceListTopInset(): number {
    // 列表留白和头部占位保持展开时的尺寸；仅平移悬浮控件，避免滚动时列表跳动。
    // 普通模式只有一行分组/类型组合栏；多选模式的计数和全选都在顶栏里。
    let extra = 0;
    if (!this.selectionMode) {
      extra += SOURCE_FORMAT_BAR_HEIGHT + AppSpacing.MD;
      if (this.showCompatSourceNotice()) extra += COMPAT_SOURCE_NOTICE_HEIGHT + AppSpacing.MD;
    }
    return 56 + this.statusBarHeight + this.sourceSearchRowHeight() + extra;
  }

  sourceSearchRowHeight(): number {
    return this.sourceSearchOpen ? SOURCE_SEARCH_ROW_HEIGHT : 0;
  }

  sourceHeaderCollapsibleHeight(): number {
    // 分组/类型组合栏整体常驻，收起距离只包含标题、搜索框和兼容提示。
    const pinnedHeight = this.selectionMode ? 0 : SOURCE_FORMAT_BAR_HEIGHT + AppSpacing.MD;
    return this.sourceListTopInset() - this.statusBarHeight - pinnedHeight;
  }

  sourceHeaderBackdropHeight(): number {
    // 多选时没有光感组合栏，仍遮挡选择计数行。
    if (this.selectionMode) return this.sourceListTopInset();
    // 搜索行包含底部 MD 留白；遮罩精确停在输入框下沿，不能包含这段留白。
    return this.statusBarHeight + Math.max(0,
      56 + (this.sourceSearchOpen ? SOURCE_SEARCH_ROW_HEIGHT - AppSpacing.MD : 0) - this.sourceHeaderCollapseValue());
  }

  sourceFormatBarTop(): number {
    return this.statusBarHeight + Math.max(0, 56 + this.sourceSearchRowHeight() - this.sourceHeaderCollapseValue());
  }

  sourceHeaderCollapseValue(): number {
    return !this.isLoading && this.sources.length > 0 && !this.selectionMode ?
      Math.min(this.sourceHeaderCollapse, this.sourceHeaderCollapsibleHeight()) : 0;
  }

  sourceChromeCollapseProgress(): number {
    return this.sourceHeaderCollapseValue() / this.sourceHeaderCollapsibleHeight();
  }

  sourceHeaderRowOpacity(top: number, height: number): number {
    return CollapsingHeader.rowOpacity(this.sourceHeaderCollapseValue(), top, height);
  }

  sourceHeaderRowHitTest(top: number, height: number): HitTestMode {
    return this.sourceHeaderRowOpacity(top, height) > 0.5 ? HitTestMode.Default : HitTestMode.None;
  }

  onSourceListScroll(delta: number): void {
    if (this.selectionMode || this.isLoading) return;
    this.sourceHeaderCollapse = CollapsingHeader.next(this.sourceHeaderCollapseValue(), delta,
      this.sourceListScroller.currentOffset().yOffset, this.sourceHeaderCollapsibleHeight());
  }

  onSourceListScrollStop(): void {
    if (this.selectionMode || this.isLoading) return;
    const target = CollapsingHeader.settle(this.sourceHeaderCollapseValue(),
      this.sourceListScroller.currentOffset().yOffset, this.sourceHeaderCollapsibleHeight());
    if (target !== this.sourceHeaderCollapse) {
      animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
        this.sourceHeaderCollapse = target;
      });
    }
  }

  // 列表底部避让：右下角悬浮新增按钮（52 高，底边距 navBarHeight+22）必须完整让出，
  // 否则最后一条卡片被按钮盖住，左滑露出的操作键无法点按。
  sourceListBottomInset(): number {
    return Math.max(20, this.navBarHeight + 88);
  }

  // List.lanes 的列数。多列时一行放多个 ListItem，顶部/底部避让 spacer 必须按列数占满整行，
  // 否则第一行卡片会钻到悬浮头部下面、最后一行卡片会缺少底部避让而被裁切。
  sourceListLaneCount(): number {
    return ResponsiveManagerListLayout.laneCount(this.contextViewportWidth);
  }

  sourceListSpacerKeys(): string[] {
    const laneCount = this.sourceListLaneCount();
    const keys: string[] = [];
    for (let i = 0; i < laneCount; i++) {
      keys.push(`source_list_spacer_${i}`);
    }
    return keys;
  }

  @Builder
  importSourceSelectionDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Column({ space: AppSpacing.LG }) {
        Text('选择要导入的书源')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .width('100%')
          .textAlign(TextAlign.Center)

        Text(`共 ${this.pendingImportSources.length} 个书源，已选择 ${this.importSelectedCount()} 个`)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.secondaryTextColor())
          .width('100%')
          .textAlign(TextAlign.Center)

        Row() {
          Toggle({ type: ToggleType.Checkbox, isOn: this.areAllImportSourcesSelected() })
            .selectedColor(this.buttonColor())
            .onChange((isOn: boolean) => {
              // ArkUI may invoke onChange again while the controlled `isOn`
              // value is being refreshed. Only handle a genuine user change;
              // otherwise a single-item toggle could clear every selection.
              if (isOn !== this.areAllImportSourcesSelected()) {
                this.selectAllImportSources(isOn);
              }
            })
          Text(this.areAllImportSourcesSelected() ? '取消全选' : '全选')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.accentColor())
            .margin({ left: AppSpacing.MD })
          Blank().layoutWeight(1)
        }
        .width('100%')
      }
      .width('100%')
      .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
        this.importSelectionHeaderHeight = Number(newValue.height);
      })

      List({ space: AppSpacing.SM }) {
        LazyForEach(this.importSourceDataSource, (source: BookSource) => {
          ListItem() {
            Row() {
              Toggle({ type: ToggleType.Checkbox, isOn: this.isImportSourceSelected(source) })
                .selectedColor(this.buttonColor())
                .onChange((isOn: boolean) => {
                  // Ignore callbacks caused by the controlled value being
                  // re-rendered after another checkbox changes.
                  if (isOn !== this.isImportSourceSelected(source)) {
                    this.setImportSourceSelected(source, isOn);
                  }
                })
              Column() {
                Text(source.bookSourceName || '未命名书源')
                  .fontSize(AppFontSize.BODY_LARGE)
                  .fontColor(this.primaryTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(source.bookSourceUrl || '')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.subTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: AppSpacing.XXS })
              }
              .layoutWeight(1)
              .margin({ left: AppSpacing.MD })
            }
            .width('100%')
            .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: AppSpacing.MD, bottom: AppSpacing.MD })
            .borderRadius(ThemeRuntime.mediumRadius())
            .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
          }
        }, (source: BookSource) => source.bookSourceUrl)
      }
      .width('100%')
      // 系统对话框超高会直接裁掉底部，所以按窗口高度减去上下两段的实测高度给列表定上限。
      .constraintSize({ maxHeight: this.importSelectionListMaxHeight() })
      .cachedCount(4)
      .scrollBar(BarState.Off)

      Column({ space: AppSpacing.LG }) {
        if (this.importSourceGroupNames(this.pendingImportSources).length > 0) {
          Row() {
            Toggle({ type: ToggleType.Checkbox, isOn: this.importKeepSourceGroups })
              .selectedColor(this.buttonColor())
              .onChange((isOn: boolean) => {
                if (isOn !== this.importKeepSourceGroups) {
                  this.importKeepSourceGroups = isOn;
                }
              })
            Column() {
              Text('保留书源自带的分组')
                .fontSize(AppFontSize.BODY)
                .fontColor(this.primaryTextColor())
              Text(this.importSourceGroupSummary(this.pendingImportSources))
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: AppSpacing.XXS })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: AppSpacing.MD })
          }
          .width('100%')
          .onClick(() => {
            this.importKeepSourceGroups = !this.importKeepSourceGroups;
          })
        }

        Row({ space: AppSpacing.MD }) {
          Button('取消', { type: ButtonType.Normal })
            .layoutWeight(1)
            .height(42)
            .borderRadius(ThemeRuntime.buttonRadius())
            .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
            .fontColor(this.primaryTextColor())
            .onClick(() => this.cancelImportSourceSelection())
          Button('导入所选', { type: ButtonType.Normal })
            .layoutWeight(1)
            .height(42)
            .borderRadius(ThemeRuntime.buttonRadius())
            .enabled(this.importSelectedCount() > 0 && !this.isImporting)
            .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
            .fontColor(DialogStyle.text('primary', this.appDarkMode))
            .onClick(() => this.confirmImportSourceSelection())
        }
        .width('100%')
      }
      .width('100%')
      .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
        this.importSelectionFooterHeight = Number(newValue.height);
      })
    }    .constraintSize({ maxWidth: 520 })
    .padding(AppSpacing.XXL)
  }

  importSelectionListMaxHeight(): number {
    const available = ImmersiveMaterialRuntime.dialogContentMaxHeight() - AppSpacing.XXL * 2 -
      this.importSelectionHeaderHeight - AppSpacing.LG - this.importSelectionFooterHeight - AppSpacing.LG;
    return Math.max(96, Math.min(360, Math.floor(available)));
  }


  @Builder
  sourceFormatBar() {
    Row() {
      if (this.sourceFormatBarWidth > 0) {
        ImmersiveMaterialSurface({
          surfaceWidth: this.sourceFormatBarWidth,
          surfaceHeight: SOURCE_FORMAT_BAR_HEIGHT,
          darkMode: this.appDarkMode,
          fallbackColor: this.cardColor(),
          glowColor: `#40${this.accentColor().substring(1)}`
        }) {
          Row() {
            Row({ space: AppSpacing.XS }) {
              Text(this.sourceGroupLabel())
                .fontSize(AppFontSize.BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.activeSourceGroup === '__all__' ? this.primaryTextColor() : this.accentColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              SymbolGlyph(this.showSourceGroupToolsMenu ? $r('sys.symbol.chevron_up') :
                $r('sys.symbol.chevron_down'))
                .fontSize(12)
                .fontColor([this.secondaryTextColor()])
            }
            .width(Math.min(140, Math.max(88, this.sourceFormatBarWidth * 0.32)))
            .height('100%')
            .padding({ left: AppSpacing.XL, right: AppSpacing.MD })
            .alignItems(VerticalAlign.Center)
            .accessibilityGroup(true)
            .accessibilityText(`当前分组：${this.sourceGroupLabel()}，切换分组`)
            .bindPopup(this.showSourceGroupToolsMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
              this.sourceGroupToolsMenu()
            }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
              this.showSourceGroupToolsMenu = false;
            }))
            .onClick(() => {
              this.showSourceGroupToolsMenu = !this.showSourceGroupToolsMenu;
            })

            Divider()
              .vertical(true)
              .height(18)
              .strokeWidth(1)
              .color(ThemeRuntime.hairlineColor(this.appDarkMode))

            Row() {
              ForEach(['all', 'native', 'compat'], (format: string) => {
                Column({ space: 3 }) {
                  Text(format === 'all' ? '全部' : (format === 'native' ? '原生' : '兼容'))
                    .fontSize(AppFontSize.BODY_LARGE)
                    .fontWeight(this.sourceFormatFilter === format ? FontWeight.Medium : FontWeight.Regular)
                    .fontColor(this.sourceFormatFilter === format ? this.accentColor() : this.secondaryTextColor())
                    .maxLines(1)
                  Row()
                    .width(SOURCE_FORMAT_INDICATOR_WIDTH)
                    .height(3)
                    .borderRadius(1.5)
                    .backgroundColor(this.accentColor())
                    .opacity(this.sourceFormatFilter === format ? 1 : 0)
                    .scale({ x: this.sourceFormatFilter === format ? 1 : 0.4, y: 1 })
                    .animation({ duration: 220, curve: Curve.Friction })
                }
                .height('100%')
                .layoutWeight(1)
                .padding({ top: AppSpacing.SM })
                .justifyContent(FlexAlign.Center)
                .accessibilityGroup(true)
                .accessibilityText(format === 'all' ? '全部书源' : (format === 'native' ? '原生书源' : '兼容书源'))
                .accessibilitySelected(this.sourceFormatFilter === format)
                .onClick(() => {
                  if (this.sourceFormatFilter === format) return;
                  this.showSourceGroupToolsMenu = false;
                  this.sourceFormatFilter = format;
                  this.applySourceFilters();
                })
              }, (format: string) => format)
            }
            .layoutWeight(1)
            .height('100%')
            .padding({ left: SOURCE_FORMAT_BAR_PADDING, right: SOURCE_FORMAT_BAR_PADDING })
          }
          .width('100%')
          .height('100%')
        }
      }
    }
    .width(`calc(100% - ${AppSpacing.XL * 2}vp)`)
    .height(SOURCE_FORMAT_BAR_HEIGHT)
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = Math.floor(Number(newValue.width));
      if (Number.isFinite(width) && width > 0 && width !== this.sourceFormatBarWidth) {
        this.sourceFormatBarWidth = width;
      }
    })
  }

  @Builder
  sourceHeaderCircleButton($$: BookSourceHeaderButtonOptions) {
    Stack({ alignContent: Alignment.TopEnd }) {
      ImmersiveMaterialSurface({
        surfaceWidth: SOURCE_HEADER_CONTROL_SIZE,
        surfaceHeight: SOURCE_HEADER_CONTROL_SIZE,
        darkMode: this.appDarkMode,
        fallbackColor: this.cardColor(),
        glowColor: `#40${this.accentColor().substring(1)}`
      }) {
        Stack() {
          // 与共用的顶栏圆钮 ImmersiveHeaderAction 同字号。
          SymbolGlyph($$.icon)
            .fontSize(22)
            .fontColor([$$.active ? this.accentColor() : this.primaryTextColor()])
        }
        .width('100%')
        .height('100%')
      }
      if ($$.badge) {
        Text($$.badge)
          .fontSize(10)
          .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
          .constraintSize({ minWidth: 16 })
          .height(16)
          .padding({ left: 4, right: 4 })
          .textAlign(TextAlign.Center)
          .borderRadius(8)
          .backgroundColor(this.accentColor())
          .hitTestBehavior(HitTestMode.None)
      } else if ($$.busy) {
        // 校验进行中的提示点。
        Row()
          .width(8)
          .height(8)
          .margin({ top: 4, right: 4 })
          .borderRadius(4)
          .backgroundColor(this.accentColor())
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width(SOURCE_HEADER_CONTROL_SIZE)
    .height(SOURCE_HEADER_CONTROL_SIZE)
    .margin({ left: AppSpacing.MD })
    .accessibilityGroup(true)
    .accessibilityText($$.label)
    .onClick(() => $$.onTap())
  }

  @Builder
  sourceFilterButton() {
    Row() {
      this.sourceHeaderCircleButton({ icon: $r('sys.symbol.funnel'),
        active: this.showSourceFilterMenu || this.hasActiveSourceFilters(),
        label: this.hasActiveSourceFilters() ? `筛选，已启用 ${this.activeSourceFilterCount()} 项` : '筛选书源',
        badge: this.hasActiveSourceFilters() ? `${this.activeSourceFilterCount()}` : '', busy: false, onTap: () => {
          this.showSourceMoreMenu = false;
          this.showSourceFilterMenu = !this.showSourceFilterMenu;
        } })
    }
    .bindPopup(this.showSourceFilterMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
      this.sourceFilterMenu()
    }, Placement.BottomRight, this.appDarkMode, this.accentColor(), () => {
      this.showSourceFilterMenu = false;
    }))
  }

  /** 与书架筛选菜单一致：分组标题加小块，点选切换，菜单保持打开。 */
  @Builder
  sourceFilterMenu() {
    Column({ space: AppSpacing.XXS }) {
      Scroll() {
        Column({ space: AppSpacing.XXS }) {
          this.sourceFilterSectionLabel('书源状态')
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sourceFilterChip('enabled', 'yes', '已启用')
            this.sourceFilterChip('enabled', 'no', '未启用')
          }
          .width('100%')
          .padding({ left: 12, right: 4 })

          this.sourceFilterSectionLabel('校验状态')
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sourceFilterChip('validation', 'unchecked', '未校验')
            this.sourceFilterChip('validation', 'passed', '通过')
            this.sourceFilterChip('validation', 'failed', '失败')
            this.sourceFilterChip('validation', 'noResults', '无结果')
            this.sourceFilterChip('validation', 'needsVerification', '需要验证')
            this.sourceFilterChip('validation', 'temporaryError', '暂时异常')
          }
          .width('100%')
          .padding({ left: 12, right: 4 })

          this.sourceFilterSectionLabel('发现页面')
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sourceFilterChip('explorePage', 'yes', '有发现页')
            this.sourceFilterChip('explorePage', 'no', '无发现页')
          }
          .width('100%')
          .padding({ left: 12, right: 4 })

          this.sourceFilterSectionLabel('发现状态')
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sourceFilterChip('exploreEnabled', 'yes', '已启用')
            this.sourceFilterChip('exploreEnabled', 'no', '未启用')
          }
          .width('100%')
          .padding({ left: 12, right: 4 })

          this.sourceFilterSectionLabel('登录要求')
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sourceFilterChip('login', 'yes', '需要登录')
            this.sourceFilterChip('login', 'no', '无需登录')
          }
          .width('100%')
          .padding({ left: 12, right: 4 })
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: Math.max(160, ImmersiveMaterialRuntime.popupMenuMaxHeight() - 96) })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)

      if (this.hasActiveSourceFilters()) {
        Divider()
          .strokeWidth(0.5)
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS, left: 12, right: 12 })
        Text(`清除筛选（当前 ${this.sources.length}/${this.allSources.length}）`)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.secondaryTextColor())
          .width('100%')
          .height(44)
          .textAlign(TextAlign.Center)
          .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
          .onClick(() => this.resetSourceFilters())
      }
    }
    .width(248)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  sourceFilterSectionLabel(label: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.secondaryTextColor())
      .width('100%')
      .padding({ left: 12, top: AppSpacing.SM, bottom: AppSpacing.XXS })
  }

  /** 每组单选：点已选中的一项回到“不限”。 */
  @Builder
  sourceFilterChip(filterKey: string, value: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontWeight(this.sourceFilterValue(filterKey) === value ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.sourceFilterValue(filterKey) === value ?
        ThemeRuntime.selectedChipTextColor(this.appDarkMode) : this.primaryTextColor())
      .maxLines(1)
      .height(32)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(16)
      .backgroundColor(this.sourceFilterValue(filterKey) === value ?
        ThemeRuntime.selectedChipColor(this.appDarkMode, ThemeRuntime.selectedFillColor(this.appDarkMode)) :
        ThemeRuntime.softFillColor(this.appDarkMode))
      .margin({ right: AppSpacing.SM, bottom: AppSpacing.SM })
      .accessibilityText(label)
      .accessibilitySelected(this.sourceFilterValue(filterKey) === value)
      .onClick(() => this.setSourceFilterValue(filterKey,
        this.sourceFilterValue(filterKey) === value ? 'all' : value))
  }

  @Builder
  sourceMoreButton() {
    Row() {
      this.sourceHeaderCircleButton({ icon: $r('sys.symbol.more'),
        active: this.showSourceMoreMenu || this.activeSourceSortMode() !== 'custom',
        label: `更多操作，${this.sourceSortSummary()}${this.isCheckingSources ? '，正在校验' : ''}`, badge: '',
        busy: this.isCheckingSources, onTap: () => {
          this.sourceMoreMenuPage = '';
          this.showSourceFilterMenu = false;
          this.showSourceMoreMenu = !this.showSourceMoreMenu;
        } })
    }
    .bindPopup(this.showSourceMoreMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
      this.sourceMoreMenu()
    }, Placement.BottomRight, this.appDarkMode, this.accentColor(), () => {
      this.showSourceMoreMenu = false;
      this.sourceMoreMenuPage = '';
    }))
  }

  @Builder
  sourceMoreMenu() {
    if (this.sourceMoreMenuPage === 'sort') {
      this.sourceSortMenu()
    } else {
      Column() {
        Row({ space: AppSpacing.MD }) {
          SymbolGlyph($r('sys.symbol.sort'))
            .fontSize(20)
            .fontColor([this.primaryTextColor()])
          Text('排序')
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.primaryTextColor())
          Text(this.activeSourceSortMode() === 'custom' ? '自定义' :
            `${this.sourceSortModeLabel(this.activeSourceSortMode())} · ${this.sourceSortDirectionLabel(this.sourceSortAscending)}`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.activeSourceSortMode() === 'custom' ? this.subTextColor() : this.accentColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.End)
            .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(14)
            .fontColor([this.subTextColor()])
        }
        .width('100%')
        .height(48)
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
        .accessibilityGroup(true)
        .accessibilityText(`排序，${this.sourceSortSummary()}`)
        .stateStyles({
          normal: { .backgroundColor(Color.Transparent) },
          pressed: { .backgroundColor('#1A808080') }
        })
        .onClick(() => {
          this.sourceMoreMenuPage = 'sort';
        })

        Divider()
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS })

        this.contextActionItem($r('sys.symbol.checkmark_shield'),
          this.isCheckingSources ? `校验中 ${this.checkDone}/${this.checkTotal}` : '校验书源', this.primaryTextColor(), () => {
            this.showSourceMoreMenu = false;
            if (this.isCheckingSources) {
              // 校验中再点打开进度，与通知栏入口一致。
              this.showCheckDialog = true;
            } else {
              this.openCheckOptions();
            }
          })
        this.contextActionItem($r('sys.symbol.checkmark_square_on_square'), '多选', this.primaryTextColor(), () => {
          this.showSourceMoreMenu = false;
          if (!this.isBatchOperating) this.enterSelectionMode();
        })
      }
      .width(Math.min(272, Math.max(220, this.contextViewportWidth - AppSpacing.XL * 2)))
      .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    }
  }

  toggleSourceSearch(): void {
    this.showSourceMoreMenu = false;
    if (this.sourceSearchOpen) {
      if (this.searchText.trim()) {
        this.getUIContext().getFocusController().requestFocus(SOURCE_SEARCH_INPUT_KEY);
      } else {
        this.closeSourceSearch();
      }
      return;
    }
    // 与书架搜索栏一致：搜索行淡入下滑，头部留白、悬浮格式栏和遮罩随同一动画过渡。
    this.getUIContext().animateTo({
      duration: 240,
      curve: Curve.EaseOut,
      onFinish: (): void => {
        // 等搜索栏展开后再唤起键盘，避免键盘挤压布局打断入场动画。
        if (this.pageVisible && this.sourceSearchOpen) {
          this.getUIContext().getFocusController().requestFocus(SOURCE_SEARCH_INPUT_KEY);
        }
      }
    }, (): void => {
      this.sourceSearchOpen = true;
      this.sourceHeaderCollapse = 0;
    });
  }

  closeSourceSearch(): void {
    this.getUIContext().getFocusController().clearFocus();
    // 先在动画外清空关键词，列表数据重载不进入收起动画。
    if (this.searchText) {
      this.searchText = '';
      this.searchSources();
    }
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, (): void => {
      this.sourceSearchOpen = false;
    });
  }

  @Builder
  sourceSortMenu() {
    Column() {
      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(16)
          .fontColor([this.primaryTextColor()])
        Text('排序')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
      }
      .width('100%')
      .height(44)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .accessibilityGroup(true)
      .accessibilityText('返回更多操作')
      .onClick(() => {
        this.sourceMoreMenuPage = '';
      })
      Divider()
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ bottom: AppSpacing.XS })
      this.sourceSortMenuCaption('排序方式')
      ForEach(['custom', 'added', 'name', 'updated'], (mode: string) => {
        this.sourceSortMenuChoice(this.sourceSortModeLabel(mode), this.activeSourceSortMode() === mode, () => {
          this.selectSourceSortMode(mode);
        })
      }, (mode: string) => mode)

      if (this.activeSourceSortMode() === 'custom') {
        this.sourceSortMenuHint('长按左侧把手拖动调整顺序；新加入的书源排在置顶书源之后。')
      } else {
        Divider()
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS })
        this.sourceSortMenuCaption('顺序')
        // 名称默认 A→Z 在上，时间默认最新在前在上。
        this.sourceSortMenuChoice(this.sourceSortDirectionLabel(this.activeSourceSortMode() === 'name'),
          this.sourceSortAscending === (this.activeSourceSortMode() === 'name'), () => {
            this.selectSourceSortDirection(this.activeSourceSortMode() === 'name');
          })
        this.sourceSortMenuChoice(this.sourceSortDirectionLabel(this.activeSourceSortMode() !== 'name'),
          this.sourceSortAscending === (this.activeSourceSortMode() !== 'name'), () => {
            this.selectSourceSortDirection(this.activeSourceSortMode() !== 'name');
          })
        this.sourceSortMenuHint('置顶书源始终在最前，置底书源始终在最后；此排序下不能拖动。')
      }
    }
    .width(Math.min(260, Math.max(200, this.contextViewportWidth - AppSpacing.XL * 2)))
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  sourceSortMenuCaption(label: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.SM, bottom: AppSpacing.XXS })
  }

  @Builder
  sourceSortMenuHint(text: string) {
    Text(text)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XS, bottom: AppSpacing.SM })
  }

  @Builder
  sourceSortMenuChoice(label: string, selected: boolean, action: () => void) {
    Row({ space: AppSpacing.MD }) {
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(selected ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(selected ? this.accentColor() : this.primaryTextColor())
        .maxLines(1)
        .layoutWeight(1)
      if (selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .fontColor([this.accentColor()])
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    .accessibilityGroup(true)
    .accessibilityText(label)
    .accessibilitySelected(selected)
    .stateStyles({
      normal: { .backgroundColor(Color.Transparent) },
      pressed: { .backgroundColor('#1A808080') }
    })
    .onClick(() => action())
  }

  sourceGroupLabel(): string {
    if (this.activeSourceGroup === '__all__') return '全部分组';
    if (this.activeSourceGroup === '__ungrouped__') return '未分组';
    return this.activeSourceGroup;
  }

  /** 只在「兼容」分段下提示，用户关掉后不再出现。 */
  showCompatSourceNotice(): boolean {
    return this.sourceFormatFilter === 'compat' && !this.compatSourceNoticeDismissed;
  }

  @Builder
  compatSourceNoticeBar() {
    Row({ space: AppSpacing.MD }) {
      Text('兼容书源格式已过时，仍可正常使用。新书源建议使用原生格式。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.secondaryTextColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.xmark'))
        .fontSize(16)
        .fontColor([this.subTextColor()])
        .width(28)
        .height(40)
        .accessibilityText('关闭提示')
        .onClick(() => {
          this.compatSourceNoticeDismissed = true;
        })
    }
    .height(COMPAT_SOURCE_NOTICE_HEIGHT)
    .padding({ left: AppSpacing.LG, right: AppSpacing.SM })
    .borderRadius(ThemeRuntime.smallRadius())
    .backgroundColor(this.inputColor())
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
    .opacity(this.sourceHeaderRowOpacity(56 + this.sourceSearchRowHeight(),
      COMPAT_SOURCE_NOTICE_HEIGHT + AppSpacing.MD))
    .hitTestBehavior(this.sourceHeaderRowHitTest(56 + this.sourceSearchRowHeight(),
      COMPAT_SOURCE_NOTICE_HEIGHT + AppSpacing.MD))
  }

  @Builder
  sourceGroupToolsMenu() {
    Column() {
      Scroll() {
        Column() {
          this.sourceGroupMenuChoice('全部分组', '__all__')
          ForEach(this.getSourceGroups(), (group: string) => {
            this.sourceGroupMenuChoice(group, group)
          }, (group: string) => group)
          this.sourceGroupMenuChoice('未分组', '__ungrouped__')
        }
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .width('100%')
      .constraintSize({ maxHeight: Math.max(88,
        Math.min(264, ImmersiveMaterialRuntime.popupMenuMaxHeight() - 148)) })
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)

      Divider()
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS })

      this.contextActionItem($r('sys.symbol.list_bullet'), '分组管理', this.primaryTextColor(), () => {
        this.showSourceGroupToolsMenu = false;
        this.openSourceGroupManagerDialog();
      })
      this.contextActionItem($r('sys.symbol.trash'), '清除空分组', this.primaryTextColor(), () => {
        this.showSourceGroupToolsMenu = false;
        this.clearEmptySourceGroups();
      })
      this.contextActionItem($r('sys.symbol.plus'), '新建分组', this.primaryTextColor(), () => {
        this.showSourceGroupToolsMenu = false;
        this.newSourceGroupInput = '';
        this.openAddSourceGroupDialog();
      })
    }
    .width(Math.min(260, Math.max(188, this.contextViewportWidth - AppSpacing.XL * 2)))
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  sourceGroupManagerDialogContent() {
    Column() {
      Row() {
        Text('分组管理')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
        Text('新建')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.accentColor())
          .padding({ left: AppSpacing.MD, right: AppSpacing.XXS, top: AppSpacing.MD, bottom: AppSpacing.MD })
          .onClick(() => {
            this.newSourceGroupInput = '';
            this.openAddSourceGroupDialog();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.getSourceGroups().length === 0) {
        Column({ space: AppSpacing.MD }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(30)
            .fontColor([this.subTextColor()])
          Text('暂无书源分组')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.subTextColor())
        }
        .width('100%')
        .height(150)
        .justifyContent(FlexAlign.Center)
      } else {
        Text('拖动左侧手柄调整顺序，发现和搜索页同步生效')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .margin({ top: AppSpacing.XS, bottom: AppSpacing.MD })
        SourceGroupSortList({
          groups: this.sourceGroups,
          groupCount: (group: string): number => this.sourceGroupCount(group),
          onRename: (group: string): void => this.openManagedSourceGroupRename(group),
          onDelete: (group: string): void => this.openManagedSourceGroupDelete(group),
          onReorder: (groups: string[]): Promise<boolean> => this.saveSourceGroupOrder(groups)
        })
        .enabled(!this.isBatchOperating)
      }

      Row({ space: AppSpacing.MD }) {
        Button('关闭', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showSourceGroupManagerDialog = false;
          })

      }
      .width('100%')
      .margin({ top: AppSpacing.XL })
    }    .constraintSize({ maxWidth: 520 })
    .padding(AppSpacing.XXL)
  }


  @Builder
  sourceGroupMenuChoice(label: string, groupKey: string) {
    Row({ space: AppSpacing.MD }) {
      Text(label)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(this.activeSourceGroup === groupKey ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeSourceGroup === groupKey ? this.accentColor() : this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.activeSourceGroup === groupKey) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .fontColor([this.accentColor()])
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    .accessibilityGroup(true)
    .accessibilityText(label)
    .accessibilitySelected(this.activeSourceGroup === groupKey)
    .stateStyles({
      normal: { .backgroundColor(Color.Transparent) },
      pressed: { .backgroundColor('#1A808080') }
    })
    .onClick(() => {
      this.showSourceGroupToolsMenu = false;
      this.selectSourceGroup(groupKey);
    })
  }

  @Builder
  sourceGroupActionMenu() {
    Scroll() {
      Column() {
        this.contextActionItem($r('sys.symbol.square_and_pencil'), '重命名', this.primaryTextColor(), () => {
            this.renameSourceGroupInput = this.pendingSourceGroup;
            this.showSourceGroupActionMenu = false;
            this.openRenameSourceGroupDialog();
          })
        this.contextActionItem($r('sys.symbol.trash'), '删除', ThemeRuntime.dangerColor(this.appDarkMode), () => {
            this.showSourceGroupActionMenu = false;
            this.openDeleteSourceGroupDialog();
          })

      }
      .width('100%')
    }
    .width(188)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  addSourceGroupDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('新增书源分组')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())

      TextInput({ placeholder: '输入分组名称', text: this.newSourceGroupInput })
        .width('100%')
        .height(42)
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .fontColor(this.primaryTextColor())
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => this.newSourceGroupInput = value)

      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeAddSourceGroupDialog())
        Button('新增', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .enabled(!!this.newSourceGroupInput.trim() && !this.isBatchOperating)
          .onClick(() => this.addSourceGroup())
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  @Builder
  renameSourceGroupDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('重命名书源分组')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())

      TextInput({ placeholder: '输入分组名称', text: this.renameSourceGroupInput })
        .width('100%')
        .height(42)
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .fontColor(this.primaryTextColor())
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => this.renameSourceGroupInput = value)

      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeRenameSourceGroupDialog())
        Button('保存', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .enabled(!!this.renameSourceGroupInput.trim() && !this.isBatchOperating)
          .onClick(() => this.renameSourceGroup())
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  @Builder
  deleteSourceGroupDialogContent() {
    Column({ space: AppSpacing.XL }) {
      Text('删除书源分组')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
      Text(`删除“${this.pendingSourceGroup}”后，分组内书源将移到未分组，书源本身不会删除。`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.secondaryTextColor())
        .textAlign(TextAlign.Center)
      Row({ space: AppSpacing.LG }) {
        Button('取消', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeDeleteSourceGroupDialog())
        Button('删除', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode))
          .enabled(!this.isBatchOperating)
          .onClick(() => this.deleteSourceGroup())
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  onSystemDialogFlagChanged(): void {
    if (!this.showImportSourceSelectionDialog) this.importSourceSelectionDialogSession.close(this.getUIContext());
    if (!this.showSourceDeleteDialog) this.sourceDeleteDialogSession.close(this.getUIContext());
    if (!this.showRenameSourceGroupDialog) this.renameSourceGroupDialogSession.close(this.getUIContext());
    if (!this.showDeleteSourceGroupDialog) this.deleteSourceGroupDialogSession.close(this.getUIContext());
    if (!this.showAddSourceGroupDialog) this.addSourceGroupDialogSession.close(this.getUIContext());
    if (!this.showSourceGroupManagerDialog) this.sourceGroupManagerDialogSession.close(this.getUIContext());
  }

  openImportSourceSelectionDialog(): void {
    this.showImportSourceSelectionDialog = true;
    this.importSourceSelectionDialogSession.open(this.getUIContext(), (): void => {
      this.importSourceSelectionDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示导入选择弹窗失败:'
    });
  }

  openSourceDeleteDialog(): void {
    this.showSourceDeleteDialog = true;
    this.sourceDeleteDialogSession.open(this.getUIContext(), (): void => {
      this.sourceDeleteDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示删除书源弹窗失败:'
    });
  }

  openRenameSourceGroupDialog(): void {
    this.showRenameSourceGroupDialog = true;
    this.renameSourceGroupDialogSession.open(this.getUIContext(), (): void => {
      this.renameSourceGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示重命名分组弹窗失败:'
    });
  }

  openDeleteSourceGroupDialog(): void {
    this.showDeleteSourceGroupDialog = true;
    this.deleteSourceGroupDialogSession.open(this.getUIContext(), (): void => {
      this.deleteSourceGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示删除分组弹窗失败:'
    });
  }

  openAddSourceGroupDialog(): void {
    this.showAddSourceGroupDialog = true;
    this.addSourceGroupDialogSession.open(this.getUIContext(), (): void => {
      this.addSourceGroupDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示新增分组弹窗失败:'
    });
  }

  openSourceGroupManagerDialog(): void {
    this.showSourceGroupManagerDialog = true;
    this.sourceGroupManagerDialogSession.open(this.getUIContext(), (): void => {
      this.sourceGroupManagerDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示分组管理弹窗失败:'
    });
  }


  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  glassCardColor(): string {
    return this.cardColor();
  }

  inputColor(): string {
    return ThemeRuntime.inputColor(this.appDarkMode);
  }

  glassInputColor(): string {
    return this.cardColor();
  }

  glassBorderColor(): string {
    return this.appDarkMode ? '#262A31' : '#FFFFFF';
  }

  glassShadowColor(): string {
    return '#00000000';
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

  placeholderTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
  }

  searchSources(): void {
    if (this.sourceSearchTimer >= 0) {
      clearTimeout(this.sourceSearchTimer);
      this.sourceSearchTimer = -1;
    }
    this.applySourceFilters();
  }

  /** 输入时停顿一下再筛：几千个书源每敲一个字都整份筛选、排序、重建可见行，连续输入会一卡一卡。 */
  scheduleSourceSearch(): void {
    if (this.sourceSearchTimer >= 0) clearTimeout(this.sourceSearchTimer);
    this.sourceSearchTimer = setTimeout((): void => {
      this.sourceSearchTimer = -1;
      this.applySourceFilters();
    }, 180);
  }

  rememberSourceSelectionArea(sourceUrl: string, area: Area): void {
    const position = area.globalPosition;
    this.sourceSelectionAreas.set(sourceUrl, [Number(position.x), Number(position.y),
      Number(position.x) + Number(area.width), Number(position.y) + Number(area.height)]);
  }

  @Builder
  sourceSelectionSafeArea(source: BookSource) {
    Stack({ alignContent: Alignment.Center }) {
      Toggle({ type: ToggleType.Checkbox, isOn: this.isSourceSelected(source.bookSourceUrl) })
        .selectedColor(this.buttonColor())
        .hitTestBehavior(HitTestMode.None)
    }
    .width(56)
    .height(64)
    .margin({ left: -10, right: AppSpacing.XXS })
    .priorityGesture(
      GestureGroup(GestureMode.Exclusive,
        PanGesture({ direction: PanDirection.Vertical, distance: 2 })
          .onActionStart((event: GestureEvent) => this.beginSourceSlideSelection(event))
          .onActionUpdate((event: GestureEvent) => this.updateSourceSlideSelection(event))
          .onActionEnd(() => this.endSourceSlideSelection())
          .onActionCancel(() => this.endSourceSlideSelection()),
        TapGesture().onAction(() => {
          if (!this.isBatchOperating) {
            this.sourceSelectionSuppressClickUntil = Date.now() + 240;
            this.toggleSourceSelected(source.bookSourceUrl);
          }
        })
      ),
      GestureMask.IgnoreInternal
    )
  }

  beginSourceSlideSelection(event: GestureEvent): void {
    if (!this.selectionMode || this.isBatchOperating) return;
    this.sourceDragVisited.clear();
    const sourceUrl = this.sourceAtGesture(event);
    if (!sourceUrl) return;
    this.sourceSelectionDragging = true;
    this.captureSourceSelectionPoint(event);
    this.sourceDragSelectValue = !this.isSourceSelected(sourceUrl);
    this.applySourceSlideSelection(sourceUrl);
    this.updateSourceSelectionAutoScroll();
  }

  updateSourceSlideSelection(event: GestureEvent): void {
    if (!this.selectionMode || this.isBatchOperating) return;
    this.captureSourceSelectionPoint(event);
    this.applySourceSlideSelection(this.sourceAtGesture(event));
    this.updateSourceSelectionAutoScroll();
  }

  endSourceSlideSelection(): void {
    this.sourceSelectionSuppressClickUntil = Date.now() + 240;
    this.sourceSelectionDragging = false;
    this.sourceDragVisited.clear();
    this.stopSourceSelectionAutoScroll();
  }

  sourceAtGesture(event: GestureEvent): string {
    const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (!finger) return '';
    return this.sourceAtPoint(finger.globalX, finger.globalY);
  }

  sourceAtPoint(globalX: number, globalY: number): string {
    for (const source of this.visibleSources) {
      const area = this.sourceSelectionAreas.get(source.bookSourceUrl);
      if (area && globalX >= area[0] && globalX <= area[2] &&
        globalY >= area[1] && globalY <= area[3]) return source.bookSourceUrl;
    }
    return '';
  }

  applySourceSlideSelection(sourceUrl: string): void {
    if (!sourceUrl || this.sourceDragVisited.has(sourceUrl)) return;
    this.sourceDragVisited.add(sourceUrl);
    this.setSourceSelected(sourceUrl, this.sourceDragSelectValue);
  }

  captureSourceSelectionPoint(event: GestureEvent): void {
    const finger = event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (!finger) return;
    this.sourceSelectionLastX = finger.globalX;
    this.sourceSelectionLastY = finger.globalY;
  }

  updateSourceSelectionAutoScroll(): void {
    if (!this.sourceSelectionDragging || this.sourceSelectionViewportBottom <= this.sourceSelectionViewportTop) {
      this.stopSourceSelectionAutoScroll();
      return;
    }
    const edgeSize = 72;
    let direction = 0;
    if (this.sourceSelectionLastY <= this.sourceSelectionViewportTop + edgeSize) direction = -1;
    if (this.sourceSelectionLastY >= this.sourceSelectionViewportBottom - edgeSize) direction = 1;
    if (direction === this.sourceSelectionAutoDirection && this.sourceSelectionAutoScrollId >= 0) return;
    this.stopSourceSelectionAutoScroll();
    if (direction === 0 || this.sourceSelectionReachedBoundary(direction)) return;
    this.sourceSelectionAutoDirection = direction;
    this.sourceSelectionAutoScrollId = setInterval(() => {
      if (!this.sourceSelectionDragging || this.sourceSelectionReachedBoundary(direction)) {
        this.stopSourceSelectionAutoScroll();
        return;
      }
      this.sourceListScroller.scrollBy(0, direction * 12);
      setTimeout(() => {
        if (!this.sourceSelectionDragging) return;
        this.applySourceSlideSelection(this.sourceAtPoint(
          this.sourceSelectionLastX, this.sourceSelectionLastY));
      }, 0);
    }, 24);
  }

  sourceSelectionReachedBoundary(direction: number): boolean {
    if (direction < 0) return this.sourceFirstVisibleIndex <= 0;
    return this.visibleSources.length >= this.sources.length &&
      this.sourceFirstVisibleIndex + this.sourceVisibleItemCount >= this.visibleSources.length;
  }

  stopSourceSelectionAutoScroll(): void {
    if (this.sourceSelectionAutoScrollId >= 0) {
      clearInterval(this.sourceSelectionAutoScrollId);
      this.sourceSelectionAutoScrollId = -1;
    }
    this.sourceSelectionAutoDirection = 0;
  }

  selectSourceGroup(groupKey: string): void {
    if (this.activeSourceGroup === groupKey) {
      return;
    }
    this.activeSourceGroup = groupKey;
    this.applySourceFilters();
  }

  openSourceGroupActions(group: string, event?: GestureEvent): void {
    const finger = event && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (finger) {
      this.contextMenuX = finger.globalX;
      this.contextMenuY = finger.globalY;
    }
    this.pendingSourceGroup = group;
    this.showSourceGroupActionMenu = true;
  }

  closeSourceGroupActions(): void {
    this.showSourceGroupActionMenu = false;
    this.pendingSourceGroup = '';
  }

  closeRenameSourceGroupDialog(): void {
    this.showRenameSourceGroupDialog = false;
    this.renameSourceGroupInput = '';
    this.pendingSourceGroup = '';
  }

  closeDeleteSourceGroupDialog(): void {
    this.showDeleteSourceGroupDialog = false;
    this.pendingSourceGroup = '';
  }

  closeAddSourceGroupDialog(): void {
    this.showAddSourceGroupDialog = false;
    this.newSourceGroupInput = '';
  }

  sourceGroupCount(group: string): number {
    return this.allSources.filter((source: BookSource) =>
      (source.bookSourceGroup || '').trim() === group).length;
  }


  async saveSourceGroupOrder(groups: string[]): Promise<boolean> {
    try {
      this.sourceGroups = await BookSourceGroupStore.reorder(getContext(this), groups);
      return true;
    } catch (e) {
      console.error('保存书源分组顺序失败:', e);
      HdsFeedback.showToast('保存分组顺序失败');
      return false;
    }
  }

  openManagedSourceGroupRename(group: string): void {
    this.pendingSourceGroup = group;
    this.renameSourceGroupInput = group;
    this.openRenameSourceGroupDialog();
  }

  openManagedSourceGroupDelete(group: string): void {
    this.pendingSourceGroup = group;
    this.openDeleteSourceGroupDialog();
  }

  async addSourceGroup(): Promise<void> {
    const groupName = this.newSourceGroupInput.trim();
    if (!groupName || this.isBatchOperating) {
      return;
    }
    if (this.getSourceGroups().includes(groupName)) {
      HdsFeedback.showToast('分组名称已存在');
      return;
    }
    this.isBatchOperating = true;
    try {
      this.sourceGroups = await BookSourceGroupStore.add(getContext(this), groupName, this.sourceGroups);
      this.activeSourceGroup = groupName;
      this.applySourceFilters();
      this.closeAddSourceGroupDialog();
      HdsFeedback.showToast('书源分组已新增');
    } catch (e) {
      console.error('新增书源分组失败:', e);
      HdsFeedback.showToast('新增分组失败');
    } finally {
      this.isBatchOperating = false;
    }
  }


  async reconcileSourceGroups(): Promise<void> {
    try {
      this.sourceGroups = await BookSourceGroupStore.load(getContext(this), this.sourceGroupsFromSources());
      this.ensureActiveSourceGroup();
      this.applySourceFilters();
    } catch (e) {
      console.warn('清理空书源分组失败:', e);
    }
  }

  async clearEmptySourceGroups(): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    this.isBatchOperating = true;
    this.batchOperationText = '正在清除空分组...';
    try {
      // 书源导入、分组修改或删除后，内存中的 allSources 可能尚未完成同步。
      // 清理前重新读取数据库，避免把仍在使用的分组误判为空，或漏掉刚产生的空分组。
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      this.allSources = await db.getBookSourceSummaries();
      this.sourceGroups = await BookSourceGroupStore.load(
        getContext(this), this.sourceGroupsFromSources());
      this.ensureActiveSourceGroup();
      this.applySourceFilters();

      const occupiedGroups = this.sourceGroupsFromSources();
      const emptyGroups = this.getSourceGroups().filter((group: string) => !occupiedGroups.includes(group));
      if (emptyGroups.length === 0) {
        HdsFeedback.showToast('没有空分组');
        return;
      }

      let groups = this.sourceGroups;
      for (const group of emptyGroups) {
        groups = await BookSourceGroupStore.remove(getContext(this), group, groups);
      }
      this.sourceGroups = groups;
      this.ensureActiveSourceGroup();
      this.applySourceFilters();
      HdsFeedback.showToast(`已清除 ${emptyGroups.length} 个空分组`);
    } catch (e) {
      console.error('清除空书源分组失败:', e);
      HdsFeedback.showToast('清除空分组失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async renameSourceGroup(): Promise<void> {
    const oldName = this.pendingSourceGroup;
    const newName = this.renameSourceGroupInput.trim();
    if (!oldName || !newName || this.isBatchOperating) {
      return;
    }
    if (oldName === newName) {
      this.closeRenameSourceGroupDialog();
      return;
    }
    if (this.getSourceGroups().includes(newName)) {
      HdsFeedback.showToast('分组名称已存在');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = '正在重命名书源分组...';
    try {
      const db = AppDatabase.getInstance();
      const groupedSources = this.allSources.filter((source: BookSource) =>
        (source.bookSourceGroup || '').trim() === oldName);
      for (const source of groupedSources) {
        source.bookSourceGroup = newName;
        await db.updateBookSourceGroupMembership(source.bookSourceUrl, newName);
      }
      this.sourceGroups = await BookSourceGroupStore.rename(
        getContext(this), oldName, newName, this.sourceGroups);
      if (this.activeSourceGroup === oldName) {
        this.activeSourceGroup = newName;
      }
      this.showRenameSourceGroupDialog = false;
      this.renameSourceGroupInput = '';
      this.pendingSourceGroup = '';
      await this.loadSources();
      HdsFeedback.showToast('书源分组已重命名');
    } catch (e) {
      console.error('重命名书源分组失败:', e);
      HdsFeedback.showToast('重命名失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async deleteSourceGroup(): Promise<void> {
    const groupName = this.pendingSourceGroup;
    if (!groupName || this.isBatchOperating) {
      return;
    }
    this.isBatchOperating = true;
    this.batchOperationText = '正在删除书源分组...';
    try {
      const db = AppDatabase.getInstance();
      const groupedSources = this.allSources.filter((source: BookSource) =>
        (source.bookSourceGroup || '').trim() === groupName);
      for (const source of groupedSources) {
        source.bookSourceGroup = '';
        await db.updateBookSourceGroupMembership(source.bookSourceUrl, '');
      }
      // 分组列表留到重读完再换：分组管理里被删的那行要等进度框退场后才消散（见 SourceGroupSortList）。
      const groups = await BookSourceGroupStore.remove(getContext(this), groupName, this.sourceGroups);
      if (this.activeSourceGroup === groupName) {
        this.activeSourceGroup = '__ungrouped__';
      }
      this.showDeleteSourceGroupDialog = false;
      this.pendingSourceGroup = '';
      await this.loadSources();
      if (this.sourceGroups.includes(groupName)) this.sourceGroups = groups;
      HdsFeedback.showToast('分组已删除，书源已移到未分组');
    } catch (e) {
      console.error('删除书源分组失败:', e);
      HdsFeedback.showToast('删除分组失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  /** 拖动抬起：记住被拖书源和起点，拖动过程只改列表顺序，松手后再按起点和终点写库。 */
  beginSourceReorderDrag(index: number): void {
    if (!this.sourceDragEnabled() || this.isBatchOperating || this.sourceOrderSaving ||
      index < 0 || index >= this.visibleSources.length) {
      this.draggingSourceUrl = '';
      this.sourceReorderStartIndex = -1;
      return;
    }
    this.draggingSourceUrl = this.visibleSources[index].bookSourceUrl;
    this.sourceReorderStartIndex = index;
  }

  moveSourceDuringDrag(from: number, to: number): void {
    if (from === to || from < 0 || to < 0 ||
      from >= this.visibleSources.length || to >= this.visibleSources.length) return;
    if (!this.draggingSourceUrl) this.beginSourceReorderDrag(from);
    if (!this.draggingSourceUrl) return;
    const next = this.visibleSources.slice();
    const moved = next.splice(from, 1)[0];
    next.splice(to, 0, moved);
    this.visibleSources = next;
    this.sourceListDataSource.move(from, to);
  }

  async finishSourceReorderDrag(_index: number): Promise<void> {
    const startIndex = this.sourceReorderStartIndex;
    const draggedUrl = this.draggingSourceUrl;
    this.sourceReorderStartIndex = -1;
    if (startIndex < 0 || !draggedUrl) return;
    const endIndex = this.visibleSources.findIndex((source: BookSource) => source.bookSourceUrl === draggedUrl);
    let handled = endIndex < 0 || endIndex === startIndex;
    if (!handled) handled = await this.moveVisibleSourceTo(startIndex, endIndex);
    this.draggingSourceUrl = '';
    if (!handled) {
      // 没能保存（正在批量操作或上一次保存未完成），把拖动中的临时顺序退回真实顺序。
      this.visibleSources = this.sources;
      this.sourceListDataSource.replace(this.visibleSources, true);
    }
  }

  async moveVisibleSourceTo(from: number, to: number): Promise<boolean> {
    if (this.isBatchOperating || this.sourceOrderSaving || from < 0 ||
      from >= this.visibleSources.length || this.sources.length < 2) {
      return false;
    }
    const draggedUrl = this.draggingSourceUrl || this.visibleSources[from].bookSourceUrl;
    const sourceIndex = this.sources.findIndex((source: BookSource) => source.bookSourceUrl === draggedUrl);
    if (sourceIndex < 0) return false;
    const targetIndex = Math.max(0, Math.min(to, this.sources.length - 1));
    if (sourceIndex === targetIndex) return true;

    const reordered = this.sources.slice();
    const moved = reordered.splice(sourceIndex, 1)[0];
    reordered.splice(targetIndex, 0, moved);

    const filteredUrls = new Set<string>(this.sources.map((source: BookSource) => source.bookSourceUrl));
    const nextAllSources = this.allSources.slice();
    let orderedIndex = 0;
    for (let index = 0; index < nextAllSources.length; index++) {
      if (filteredUrls.has(nextAllSources[index].bookSourceUrl)) {
        nextAllSources[index] = reordered[orderedIndex++];
      }
    }
    // 手动拖离底部组时解除置底，避免拖动成功后又被排序规则拉回。
    const leavesBottomGroup = this.isSourceAtBottom(moved) &&
      targetIndex < this.sources.filter((source: BookSource) => !this.isSourceAtBottom(source)).length;
    return this.applyAndPersistSourceOrder(nextAllSources, '排序已保存', leavesBottomGroup ? {
      bookSourceUrl: moved.bookSourceUrl, isPinned: false, isBottom: false
    } : undefined);
  }

  async applyAndPersistSourceOrder(nextSources: BookSource[], successMessage: string = '',
    position?: BookSourcePositionUpdate): Promise<boolean> {
    if (this.isBatchOperating || this.sourceOrderSaving || nextSources.length === 0) return false;
    const previousSources = this.allSources.slice();
    const previousOrders = previousSources.map((source: BookSource) => source.customOrder);
    const previousBottomUrls = this.bottomSourceUrls;
    if (position) {
      this.bottomSourceUrls = previousBottomUrls.filter((url: string) => url !== position.bookSourceUrl);
      if (position.isBottom && !position.isPinned) {
        this.bottomSourceUrls = this.bottomSourceUrls.concat([position.bookSourceUrl]);
      }
      nextSources = nextSources.map((source: BookSource): BookSource => {
        if (source.bookSourceUrl !== position.bookSourceUrl) return source;
        const copy = this.copyBookSourceRuntime(source);
        copy.sourceFormat = source.sourceFormat;
        copy.isPinned = position.isPinned;
        return copy;
      });
    }
    const orderedSources = nextSources.filter((source: BookSource) => source.isPinned)
      .concat(nextSources.filter((source: BookSource) => !source.isPinned && !this.isSourceAtBottom(source)))
      .concat(nextSources.filter((source: BookSource) => this.isSourceAtBottom(source)));
    const restoreFirstIndex = this.sourceFirstVisibleIndex;
    const restoreVisibleCount = this.sourceVisibleItemCount;
    const previousVisibleUrls = this.sourceListDataSource.orderedUrls();
    for (let index = 0; index < orderedSources.length; index++) {
      orderedSources[index].customOrder = index;
    }
    // Publish the drop result before touching the database. Waiting for the write first leaves LazyForEach on
    // its old order and makes a successful drag look as if it was ignored.
    this.allSources = [...orderedSources];
    this.applySourceFilters();
    // 拖动排序松手时列表已经是最终顺序，这时不再按索引回滚视口，避免松手后列表跳动一下。
    this.restoreSourceListViewport(restoreFirstIndex, restoreVisibleCount,
      !this.sourceListDataSource.hasSameOrder(previousVisibleUrls));
    this.sourceOrderSaving = true;
    try {
      await AppDatabase.getInstance().updateBookSourceOrders(
        orderedSources.map((source: BookSource) => source.bookSourceUrl), position);
      const revision = AppStorage.get<number>('bookSourceOrderRevision') || 0;
      AppStorage.setOrCreate('bookSourceOrderRevision', revision + 1);
      if (successMessage) HdsFeedback.showToast(successMessage);
    } catch (e) {
      console.error('保存书源排序失败:', e);
      HdsFeedback.showToast('保存排序失败');
      for (let index = 0; index < previousSources.length; index++) {
        previousSources[index].customOrder = previousOrders[index];
      }
      this.bottomSourceUrls = previousBottomUrls;
      this.allSources = [...previousSources];
      this.applySourceFilters();
      this.restoreSourceListViewport(restoreFirstIndex, restoreVisibleCount);
    } finally {
      this.sourceOrderSaving = false;
    }
    return true;
  }

  restoreSourceListViewport(firstIndex: number, visibleCount: number, scroll: boolean = true): void {
    if (this.sources.length === 0) return;
    const targetIndex = Math.max(0, Math.min(firstIndex, this.sources.length - 1));
    this.visibleSources = this.sources;
    this.sourceFirstVisibleIndex = targetIndex;
    this.sourceVisibleItemCount = Math.max(1, visibleCount);
    if (!scroll) return;
    setTimeout(() => {
      if (targetIndex < this.visibleSources.length) {
        this.sourceListScroller.scrollToIndex(targetIndex + this.sourceListLaneCount(), false, ScrollAlign.START);
      }
    }, 0);
  }

  reapplySourceFiltersPreservingViewport(): void {
    const restoreFirstIndex = this.sourceFirstVisibleIndex;
    const restoreVisibleCount = this.sourceVisibleItemCount;
    this.applySourceFilters();
    this.restoreSourceListViewport(restoreFirstIndex, restoreVisibleCount);
  }

  sourceFilterValue(filterKey: string): string {
    switch (filterKey) {
      case 'enabled': return this.sourceEnabledFilter;
      case 'explorePage': return this.sourceExplorePageFilter;
      case 'exploreEnabled': return this.sourceExploreEnabledFilter;
      case 'login': return this.sourceLoginFilter;
      case 'validation': return this.sourceValidationFilter;
      default: return 'all';
    }
  }

  setSourceFilterValue(filterKey: string, value: string): void {
    if (filterKey === 'validation') {
      const allowed = ['unchecked', 'passed', 'failed', 'noResults', 'needsVerification', 'temporaryError'];
      this.sourceValidationFilter = allowed.includes(value) ? value : 'all';
      this.applySourceFilters();
      return;
    }
    const normalized = value === 'yes' || value === 'no' ? value : 'all';
    switch (filterKey) {
      case 'enabled': this.sourceEnabledFilter = normalized; break;
      case 'explorePage': this.sourceExplorePageFilter = normalized; break;
      case 'exploreEnabled': this.sourceExploreEnabledFilter = normalized; break;
      case 'login': this.sourceLoginFilter = normalized; break;
      default: return;
    }
    this.applySourceFilters();
  }

  resetSourceFilters(): void {
    this.sourceEnabledFilter = 'all';
    this.sourceExplorePageFilter = 'all';
    this.sourceExploreEnabledFilter = 'all';
    this.sourceLoginFilter = 'all';
    this.sourceValidationFilter = 'all';
    this.applySourceFilters();
  }

  activeSourceFilterCount(): number {
    let count = 0;
    if (this.sourceEnabledFilter !== 'all') count++;
    if (this.sourceExplorePageFilter !== 'all') count++;
    if (this.sourceExploreEnabledFilter !== 'all') count++;
    if (this.sourceLoginFilter !== 'all') count++;
    if (this.sourceValidationFilter !== 'all') count++;
    return count;
  }

  hasActiveSourceFilters(): boolean {
    return this.activeSourceFilterCount() > 0;
  }

  sourceHasExplorePage(source: BookSource): boolean {
    return !!String(source.exploreUrl || '').trim();
  }

  isSourceAtBottom(source: BookSource): boolean {
    if (source.isPinned) return false;
    // 排序比较时每次比较要问好几回，按数组建一次 Set；置底名单总是整份换新，不原地改。
    const urls = this.bottomSourceUrls;
    if (this.bottomSourceUrlSetOf !== urls || this.bottomSourceUrlSet.size !== urls.length) {
      this.bottomSourceUrlSet = new Set<string>(urls);
      this.bottomSourceUrlSetOf = urls;
    }
    return this.bottomSourceUrlSet.has(source.bookSourceUrl);
  }

  applySourceFilters(): void {
    this.sourceHeaderCollapse = 0;
    const keyword = this.searchText.trim().toLowerCase();
    let filtered: BookSource[] = this.allSources;
    if (this.activeSourceGroup === '__ungrouped__') {
      filtered = filtered.filter((source: BookSource) => !(source.bookSourceGroup || '').trim());
    } else if (this.activeSourceGroup !== '__all__') {
      filtered = filtered.filter((source: BookSource) =>
        (source.bookSourceGroup || '').trim() === this.activeSourceGroup);
    }
    if (this.sourceFormatFilter !== 'all') {
      const expectNative = this.sourceFormatFilter === 'native';
      filtered = filtered.filter((source: BookSource) => (source.sourceFormat === 'native') === expectNative);
    }
    if (this.sourceEnabledFilter !== 'all') {
      const expected = this.sourceEnabledFilter === 'yes';
      filtered = filtered.filter((source: BookSource) => source.enabled === expected);
    }
    if (this.sourceExplorePageFilter !== 'all') {
      const expected = this.sourceExplorePageFilter === 'yes';
      filtered = filtered.filter((source: BookSource) => this.sourceHasExplorePage(source) === expected);
    }
    if (this.sourceExploreEnabledFilter !== 'all') {
      const expected = this.sourceExploreEnabledFilter === 'yes';
      filtered = filtered.filter((source: BookSource) => source.enabledExplore === expected);
    }
    if (this.sourceLoginFilter !== 'all') {
      const expected = this.sourceLoginFilter === 'yes';
      filtered = filtered.filter((source: BookSource) => this.sourceNeedsLogin(source) === expected);
    }
    if (this.sourceValidationFilter !== 'all') {
      const expected = this.sourceValidationStatusForFilter(this.sourceValidationFilter);
      filtered = filtered.filter((source: BookSource) => source.validationStatus === expected);
    }
    if (keyword) {
      filtered = filtered.filter((source: BookSource) => {
        const searchable = `${source.bookSourceName || ''}\n${source.bookSourceUrl || ''}\n${source.bookSourceGroup || ''}`;
        return searchable.toLowerCase().includes(keyword);
      });
    }
    this.sources = this.sortFilteredSources(filtered);
    this.visibleSources = this.sources;
    this.sourceListDataSource.replace(this.visibleSources, true);
    this.sourceFirstVisibleIndex = 0;
    this.sourceVisibleItemCount = 1;
    this.pruneSelectedSources();
  }

  sortFilteredSources(filtered: BookSource[]): BookSource[] {
    return filtered.slice().sort((left: BookSource, right: BookSource): number => {
      if (left.isPinned !== right.isPinned) return left.isPinned ? -1 : 1;
      if (this.isSourceAtBottom(left) !== this.isSourceAtBottom(right)) {
        return this.isSourceAtBottom(left) ? 1 : -1;
      }
      const mode = this.activeSourceSortMode();
      if (mode === 'custom') return left.customOrder - right.customOrder;
      let diff = 0;
      if (mode === 'name') {
        diff = (left.bookSourceName || '').localeCompare(right.bookSourceName || '');
      } else if (mode === 'added') {
        diff = (this.sourceAddedTimes.get(left.bookSourceUrl) || 0) -
          (this.sourceAddedTimes.get(right.bookSourceUrl) || 0);
      } else {
        diff = (left.lastUpdateTime || 0) - (right.lastUpdateTime || 0);
      }
      if (diff !== 0) return this.sourceSortAscending ? diff : -diff;
      // 同一批导入的加入时间相同，按自定义顺序保持文件里的先后。
      return left.customOrder - right.customOrder;
    });
  }

  activeSourceSortMode(): string {
    const mode = this.sourceSortMode;
    return mode === 'added' || mode === 'name' || mode === 'updated' ? mode : 'custom';
  }

  /** 只有自定义排序下拖动结果才对应真实顺序，其他排序拖动会把临时顺序写成自定义顺序。 */
  sourceDragEnabled(): boolean {
    return !this.selectionMode && this.activeSourceSortMode() === 'custom';
  }

  sourceSortModeLabel(mode: string): string {
    if (mode === 'added') return '加入时间';
    if (mode === 'name') return '名称';
    if (mode === 'updated') return '更新时间';
    return '自定义（拖动）';
  }

  sourceSortDirectionLabel(ascending: boolean): string {
    if (this.activeSourceSortMode() === 'name') return ascending ? 'A→Z' : 'Z→A';
    return ascending ? '最早在前' : '最新在前';
  }

  sourceSortSummary(): string {
    const mode = this.activeSourceSortMode();
    if (mode === 'custom') return '自定义排序';
    return `按${this.sourceSortModeLabel(mode)}排序，${this.sourceSortDirectionLabel(this.sourceSortAscending)}`;
  }

  selectSourceSortMode(mode: string): void {
    if (this.activeSourceSortMode() === mode) return;
    // 时间默认最新在前，名称默认 A→Z。
    this.sourceSortAscending = mode === 'name';
    this.sourceSortMode = mode;
  }

  selectSourceSortDirection(ascending: boolean): void {
    this.sourceSortAscending = ascending;
  }

  sourceValidationStatusForFilter(value: string): number {
    if (value === 'passed') return BookSource.VALIDATION_PASSED;
    if (value === 'failed') return BookSource.VALIDATION_FAILED;
    if (value === 'noResults') return BookSource.VALIDATION_NO_RESULTS;
    if (value === 'needsVerification') return BookSource.VALIDATION_NEEDS_VERIFICATION;
    if (value === 'temporaryError') return BookSource.VALIDATION_TEMPORARY_ERROR;
    return BookSource.VALIDATION_UNCHECKED;
  }

  currentSourceListDataSource(): BookSourceListDataSource {
    return this.sourceListDataSource;
  }

  ensureActiveSourceGroup(): void {
    if (this.activeSourceGroup === '__all__') {
      return;
    }
    if (this.activeSourceGroup === '__ungrouped__') {
      return;
    }
    if (!this.getSourceGroups().includes(this.activeSourceGroup)) {
      this.activeSourceGroup = '__all__';
    }
  }

  emptySourceTitle(): string {
    if (this.searchText.trim()) {
      return '未找到匹配书源';
    }
    if (this.hasActiveSourceFilters()) {
      return '筛选条件下暂无书源';
    }
    if (this.activeSourceGroup !== '__all__') {
      return '当前分组暂无书源';
    }
    return '暂无书源';
  }

  emptySourceDescription(): string {
    if (this.searchText.trim()) {
      return '请尝试其他关键词';
    }
    if (this.hasActiveSourceFilters()) {
      return '请调整或重置筛选条件';
    }
    if (this.activeSourceGroup !== '__all__') {
      return '可切换其他分组查看';
    }
    return '点击右下角"+"添加书源';
  }

  sourceNeedsLogin(source: BookSource): boolean {
    // 原生书源是否需要登录只看定义里的 login，不从规则文本里猜。
    if (source.sourceFormat === 'native') return !!String(source.loginUrl || '').trim();
    const loginUrl = String(source.loginUrl || '').trim();
    const loginUi = String(source.loginUi || '').trim();
    const loginCheckJs = String(source.loginCheckJs || '').trim();
    const loginHeader = String(source.loginHeader || '').trim();
    if (loginUrl || loginUi || loginCheckJs || loginHeader) {
      return true;
    }
    const rules = `${source.jsLib || ''}\n${source.searchUrl || ''}\n${source.exploreUrl || ''}\n` +
      `${source.bookInfoRule?.init || ''}\n${source.tocRule?.chapterList || ''}\n${source.contentRule?.content || ''}`;
    return /loginCheck|loginUrl|loginUi|book-source-login|请先登[录陆]|需要登[录陆]|账号登[录陆]|网页登录|登[录陆]后/i.test(rules);
  }

  sourceLoggedIn(source: BookSource): boolean {
    if (!this.sourceNeedsLogin(source)) {
      return false;
    }
    if (String(source.loginHeader || '').trim()) {
      return true;
    }
    const loginUrl = VerificationSupport.resolveBookSourceLoginUrl(source);
    const urls = [
      String(source.loginUrl || '').trim(),
      loginUrl,
      this.sourceUrlOrigin(loginUrl),
      String(source.bookSourceUrl || '').trim(),
      this.sourceUrlOrigin(String(source.bookSourceUrl || '').trim())
    ];
    for (const url of urls) {
      if (url && this.hasLoginCookie(AppCookies.getCookie(url))) {
        return true;
      }
    }
    return false;
  }

  /**
   * 列表行用的登录状态：sourceLoggedIn 要解析登录地址（可能执行书源脚本）并同步读好几次 Cookie，
   * 键函数和行内容每画一行要调三次，滑动和搜索时会掉帧。按书源记住，重读书源或登录弹窗关闭时作废。
   */
  listSourceLoggedIn(source: BookSource): boolean {
    const key = `${source.bookSourceUrl}\n${source.loginHeader || ''}`;
    const known = this.sourceLoginStatusCache.get(key);
    if (known !== undefined) return known;
    const loggedIn = this.sourceLoggedIn(source);
    this.sourceLoginStatusCache.set(key, loggedIn);
    return loggedIn;
  }

  /** 登录状态可能变了：作废列表行的登录状态并让可见行重画。 */
  invalidateSourceLoginStatus(): void {
    this.sourceLoginStatusCache.clear();
    this.sourceListDataSource.replace(this.visibleSources, true);
  }

  hasLoginCookie(cookie: string): boolean {
    return VerificationSupport.hasEffectiveLoginCookie(cookie);
  }

  sourceUrlOrigin(url: string): string {
    const match = (url || '').match(/^(https?:\/\/[^/]+)/i);
    return match && match[1] ? match[1] : '';
  }

  async openSourceActions(source: BookSource, event?: GestureEvent): Promise<void> {
    const finger = event && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (finger) {
      this.contextMenuX = finger.globalX;
      this.contextMenuY = finger.globalY;
    }
    this.actionSourceUrl = source.bookSourceUrl;
    this.actionSourceDetail = null;
    this.showSourceDeleteDialog = false;
    this.showSourceActionDialog = true;
    const detail = await AppDatabase.getInstance().getBookSource(source.bookSourceUrl);
    if (this.actionSourceUrl === source.bookSourceUrl) {
      this.actionSourceDetail = detail;
    }
  }

  updateContextViewport(area: Area): void {
    const width = Number(area.width);
    const height = Number(area.height);
    if (Number.isFinite(width) && width > 0) this.contextViewportWidth = width;
    if (Number.isFinite(height) && height > 0) this.contextViewportHeight = height;
  }

  closeSourceActions(): void {
    this.showSourceActionDialog = false;
    this.actionSourceUrl = '';
    this.actionSourceDetail = null;
  }

  enterActionSourceSelection(): void {
    const sourceUrl = this.actionSourceUrl;
    if (!sourceUrl) {
      return;
    }
    this.showSourceActionDialog = false;
    this.actionSourceUrl = '';
    this.actionSourceDetail = null;
    this.showAddDialog = false;
    this.showMoreActionDialog = false;
    this.selectionMode = true;
    this.selectedSourceUrls = [sourceUrl];
  }

  actionSource(): BookSource | null {
    if (this.actionSourceDetail && this.actionSourceDetail.bookSourceUrl === this.actionSourceUrl) {
      return this.actionSourceDetail;
    }
    return this.sources.find((source: BookSource) => source.bookSourceUrl === this.actionSourceUrl) || null;
  }

  actionSourceName(): string {
    const source = this.actionSource();
    return source ? (source.bookSourceName || source.bookSourceUrl) : '当前书源';
  }

  actionSourceNeedsLogin(): boolean {
    const source = this.actionSource();
    return source ? this.sourceNeedsLogin(source) : false;
  }

  actionSourceLoggedIn(): boolean {
    const source = this.actionSource();
    return source ? this.sourceLoggedIn(source) : false;
  }

  actionSourceEnabled(): boolean {
    const source = this.actionSource();
    return source ? source.enabled : false;
  }

  actionSourceLocked(): boolean {
    const source = this.actionSource();
    return source ? source.isLocked : false;
  }

  actionSourcePinned(): boolean {
    const source = this.actionSource();
    return source ? source.isPinned : false;
  }

  actionSourceAtBottom(): boolean {
    const source = this.actionSource();
    return source ? this.isSourceAtBottom(source) : false;
  }

  actionSourceTlsTrusted(): boolean {
    const source = this.actionSource();
    return source ? TlsTrustStore.isTrustedUrl(source.bookSourceUrl) : false;
  }

  async revokeActionSourceTlsTrust(): Promise<void> {
    const source = this.actionSource();
    if (!source) return;
    const host = TlsTrustStore.hostFromUrl(source.bookSourceUrl);
    this.closeSourceActions();
    if (!host) return;
    try {
      await TlsTrustStore.revokeHost(getContext(this) as common.UIAbilityContext, host);
      HdsFeedback.showToast(`已恢复 ${host} 的严格证书校验`);
    } catch (e) {
      console.error('取消证书信任失败:', e);
      HdsFeedback.showToast('取消证书信任失败');
    }
  }

  async toggleActionSourcePinned(): Promise<void> {
    const source = this.actionSource();
    if (!source || this.isBatchOperating || this.sourceOrderSaving) return;
    const sourceUrl = source.bookSourceUrl;
    const pinned = !source.isPinned;
    this.closeSourceActions();
    const currentIndex = this.allSources.findIndex((item: BookSource) => item.bookSourceUrl === sourceUrl);
    if (currentIndex < 0) return;
    const next = this.allSources.slice();
    const moved = next.splice(currentIndex, 1)[0];
    if (pinned) {
      next.unshift(moved);
    } else {
      const pinnedCount = next.filter((item: BookSource) => item.isPinned).length;
      next.splice(pinnedCount, 0, moved);
    }
    await this.applyAndPersistSourceOrder(next, pinned ? '书源已置顶' : '已取消置顶', {
      bookSourceUrl: sourceUrl, isPinned: pinned, isBottom: false
    });
  }

  async toggleActionSourceBottom(): Promise<void> {
    const source = this.actionSource();
    if (!source || this.isBatchOperating || this.sourceOrderSaving) return;
    const sourceUrl = source.bookSourceUrl;
    const bottom = !this.isSourceAtBottom(source);
    this.closeSourceActions();
    const currentIndex = this.allSources.findIndex((item: BookSource) => item.bookSourceUrl === sourceUrl);
    if (currentIndex < 0) return;
    const next = this.allSources.slice();
    const moved = next.splice(currentIndex, 1)[0];
    if (bottom) {
      next.push(moved);
    } else {
      // 取消置底后停在普通书源末尾、其余置底书源之前，不跳到列表顶部。
      const firstBottom = next.findIndex((item: BookSource) => this.isSourceAtBottom(item));
      next.splice(firstBottom < 0 ? next.length : firstBottom, 0, moved);
    }
    await this.applyAndPersistSourceOrder(next, bottom ? '书源已置底' : '已取消置底', {
      bookSourceUrl: sourceUrl, isPinned: false, isBottom: bottom
    });
  }

  openActionSourceGroup(): void {
    const source = this.actionSource();
    if (!source) return;
    if (source.isLocked) {
      this.closeSourceActions();
      HdsFeedback.showToast('请先解锁书源');
      return;
    }
    const sourceUrl = source.bookSourceUrl;
    const groupName = source.bookSourceGroup || '';
    this.closeSourceActions();
    this.groupActionSourceUrl = sourceUrl;
    this.groupNameInput = groupName;
    this.showGroupDialog = true;
  }

  async toggleActionSourceLocked(): Promise<void> {
    const source = this.actionSource();
    if (!source || this.isBatchOperating) return;
    const locked = !source.isLocked;
    await AppDatabase.getInstance().setBookSourceLocked(source.bookSourceUrl, locked);
    source.isLocked = locked;
    this.closeSourceActions();
    await this.loadSources();
    HdsFeedback.showToast(locked ? '书源已锁定' : '书源已解锁');
  }

  openActionSourceSearch(): void {
    const source = this.actionSource();
    if (!source) {
      this.closeSourceActions();
      HdsFeedback.showToast('书源不存在');
      return;
    }
    const nonce = AppStorage.get<number>('singleSourceSearchNonce') || 0;
    AppStorage.setOrCreate('singleSourceSearchUrl', source.bookSourceUrl);
    AppStorage.setOrCreate('singleSourceSearchName', source.bookSourceName || source.bookSourceUrl);
    AppStorage.setOrCreate('singleSourceSearchNonce', nonce + 1);
    this.closeSourceActions();
    router.back();
  }

  async openActionSourceLogin(): Promise<void> {
    const summary = this.actionSource();
    if (!summary) {
      return;
    }
    const source = await AppDatabase.getInstance().getBookSource(summary.bookSourceUrl);
    if (!source || !this.sourceNeedsLogin(source)) {
      HdsFeedback.showToast('书源不存在');
      return;
    }
    this.showSourceActionDialog = false;
    const dynamicLoginUi = BookSourceScriptRunner.dynamicLoginUiScript(source);
    let loginItems: BookSourceLoginItem[] = [];
    try {
      loginItems = await this.resolveSourceLoginItems(source);
    } catch (error) {
      this.actionSourceUrl = '';
      HdsFeedback.showToast(`登录界面脚本执行失败：${this.importErrorMessage(error as Object)}`);
      return;
    }
    if (loginItems.length > 0) {
      const loginInfo = BookSourceLoginWebRuntime.parseRecord(source.loginInfo);
      let compatibilityValueSeeded = false;
      for (const item of loginItems) {
        const compatibilityDefault = this.sourceLoginCompatibilityDefault(source, item);
        if (compatibilityDefault && loginInfo[item.name] === undefined) {
          loginInfo[item.name] = compatibilityDefault;
          compatibilityValueSeeded = true;
        }
        if ((this.isSourceLoginInput(item) || this.isSourceLoginChoice(item)) &&
          loginInfo[item.name] !== undefined) {
          item.value = loginInfo[item.name];
        } else if (this.isSourceLoginChoice(item) && !item.value) {
          item.value = item.defaultValue || (item.chars.length > 0 ? item.chars[0] : '');
        }
      }
      this.hydrateSourceLoginItemStates(source, loginItems);
      this.actionSourceDetail = source;
      this.sourceLoginItems = loginItems;
      if (compatibilityValueSeeded) {
        source.loginInfo = BookSourceLoginWebRuntime.mergeRecord(source.loginInfo, loginInfo);
        await AppDatabase.getInstance().updateBookSourceLoginRuntime(source.bookSourceUrl,
          source.variable, source.loginHeader, source.loginInfo);
      }
      this.showSourceLoginUiDialog = true;
      return;
    }
    if (dynamicLoginUi) {
      this.actionSourceUrl = '';
      HdsFeedback.showToast('登录界面脚本未返回有效控件，请检查书源 loginUi 配置');
      return;
    }
    const loginEntryUrl = VerificationSupport.resolveBookSourceLoginUrl(source) ||
      VerificationSupport.pickVerificationUrl(source, source.bookSourceUrl);
    if (!loginEntryUrl || !/^https?:\/\//i.test(loginEntryUrl)) {
      this.actionSourceUrl = '';
      HdsFeedback.showToast('未找到可用的网页登录地址，请检查书源登录配置');
      return;
    }
    this.openSourceLoginBrowser(source, loginEntryUrl, `${source.bookSourceName || '书源'} 登录`, true);
  }

  async resolveSourceLoginItems(source: BookSource): Promise<BookSourceLoginItem[]> {
    const dynamicScript = BookSourceScriptRunner.dynamicLoginUiScript(source);
    if (!dynamicScript) return BookSourceScriptRunner.loginItems(source);
    const staticItems = BookSourceScriptRunner.loginItems(source);
    if (staticItems.length > 0) return staticItems;
    const result = await this.runSourceLoginAction(source, dynamicScript);
    if (result.errorMessage) throw new Error(result.errorMessage);
    return BookSourceScriptRunner.parseLoginItems(result.resultValue);
  }

  sourceLoginCompatibilityDefault(source: BookSource, item: BookSourceLoginItem): string {
    // Login values and API credentials must come from the user/imported source. The application
    // never supplies a service-specific default credential.
    return '';
  }

  async executeSourceLoginAction(item: BookSourceLoginItem): Promise<void> {
    const currentSource = this.actionSourceDetail;
    if (!currentSource || !item.action || this.isExecutingLoginAction) return;
    if (BookSourceRuntimeRouter.isDirectUrlAction(item.action)) {
      this.showSourceLoginUiDialog = false;
      this.sourceLoginItems = [];
      this.openSourceLoginBrowser(currentSource, item.action.trim(),
        `${currentSource.bookSourceName || '书源'} · ${item.name}`, /(?:登录|login)/i.test(item.name));
      return;
    }
    this.isExecutingLoginAction = true;
    this.syncSourceLoginInfo(currentSource);
    try {
      let source = currentSource;
      const persistedSource = await AppDatabase.getInstance().getBookSource(currentSource.bookSourceUrl);
      if (persistedSource) {
        const inputValues = BookSourceLoginWebRuntime.parseRecord(currentSource.loginInfo);
        persistedSource.loginInfo = BookSourceLoginWebRuntime.mergeRecord(persistedSource.loginInfo, inputValues);
        source = persistedSource;
        this.actionSourceDetail = source;
      }
      const previousVariable = source.variable || '';
      const result = await this.runSourceLoginAction(source, item.action);
      if (result.errorMessage) throw new Error(result.errorMessage);
      source.variable = result.variable;
      source.loginHeader = result.loginHeader;
      source.loginInfo = result.loginInfo;
      await AppDatabase.getInstance().updateBookSourceLoginRuntime(source.bookSourceUrl,
        source.variable, source.loginHeader, source.loginInfo);
      if (this.shouldInvalidateExploreAfterLoginAction(item, result)) {
        await this.invalidateRuntimeExplore(source);
      }
      if (result.refreshLoginRequested) {
        const refreshedItems = await this.resolveSourceLoginItems(source);
        this.sourceLoginItems = refreshedItems;
        this.refreshSourceLoginItemsFromRuntime(source);
      }
      this.hydrateSourceLoginItemStates(source, this.sourceLoginItems, result.toastMessage, item.name);
      this.sourceLoginItems = this.sourceLoginItems.slice();
      this.markSourceLoginCompleted(item, result);
      if (result.toastMessage) {
        HdsFeedback.showToast(result.toastMessage.trim() || '操作成功');
      } else if (result.variable !== previousVariable && result.variable.trim()) {
        HdsFeedback.showToast(/token/i.test(`${item.name}\n${item.action}`) ? 'Token 已获取并保存到书源变量' : '书源变量已更新');
      } else if (result.logMessage) {
        HdsFeedback.showToast(result.logMessage.trim());
      } else if (!result.requestedSearchKeyword && !result.refreshExploreRequested &&
        !result.requestedUrl && !result.requestedHtml) {
        HdsFeedback.showToast('操作已执行，书源没有返回提示信息');
      }
      if (result.requestedSearchKeyword) {
        this.openRuntimeSourceSearch(source, result.requestedSearchKeyword);
        return;
      }
      if (result.refreshExploreRequested) {
        await this.refreshRuntimeExplore(source);
        return;
      }
      if (result.requestedUrl || result.requestedHtml) {
        this.showSourceLoginUiDialog = false;
        this.sourceLoginItems = [];
        const isLogin = /(?:登录|login)/i.test(item.name) ||
          /\/login(?:\.html)?(?:[?#]|$)/i.test(result.requestedUrl);
        this.openSourceLoginBrowser(source, result.requestedUrl || 'about:blank',
          result.requestedTitle || `${source.bookSourceName || '书源'} · ${item.name}`, isLogin,
          '', result.requestedHtml, result.requestedInjectJs);
        return;
      }
      this.actionSourceDetail = source;
      if (this.sourceLoginItems.length > 0) {
        this.refreshSourceLoginItemsFromRuntime(source);
        this.showSourceLoginUiDialog = true;
      }
    } catch (error) {
      console.error('[SourceLoginRuntime] action failed:', currentSource.bookSourceName, item.name,
        this.importErrorMessage(error as Object));
      const missing = BookSourceRuntimeRouter.missingCapabilityMessage(this.loginRuntimeDecision);
      HdsFeedback.showToast(`登录动作失败：${this.importErrorMessage(error as Object)}${missing ? `\n${missing}` : ''}`);
    } finally {
      this.isExecutingLoginAction = false;
    }
  }

  isSourceLoginInput(item: BookSourceLoginItem): boolean {
    const type = (item.type || '').toLowerCase();
    return type === 'text' || type === 'password' || type === 'email' || type === 'number' || type === 'input';
  }

  isSourceLoginToggle(item: BookSourceLoginItem): boolean {
    return (item.type || '').toLowerCase() === 'toggle';
  }

  isSourceLoginSelect(item: BookSourceLoginItem): boolean {
    return (item.type || '').toLowerCase() === 'select';
  }

  isSourceLoginChoice(item: BookSourceLoginItem): boolean {
    return this.isSourceLoginToggle(item) || this.isSourceLoginSelect(item);
  }

  sourceLoginItemDisplayName(item: BookSourceLoginItem): string {
    const viewName = (item.viewName || '').trim().replace(/^(['"])(.*)\1$/, '$2').trim();
    return viewName || item.name;
  }

  sourceLoginChoiceValue(item: BookSourceLoginItem): string {
    return (item.value || item.defaultValue || (item.chars.length > 0 ? item.chars[0] : '')).trim();
  }

  sourceLoginToggleOn(item: BookSourceLoginItem): boolean {
    const value = this.sourceLoginChoiceValue(item);
    if (item.chars.length > 1) return value === item.chars[1];
    return /^(?:true|1|on|yes|enabled|enable|开启|已开启|✅)$/i.test(value);
  }

  sourceLoginSelectOptions(item: BookSourceLoginItem): SelectOption[] {
    const options: SelectOption[] = [];
    for (const value of item.chars) options.push({ value: value });
    if (options.length === 0) options.push({ value: this.sourceLoginChoiceValue(item) || '未设置' });
    return options;
  }

  sourceLoginSelectIndex(item: BookSourceLoginItem): number {
    const index = item.chars.indexOf(this.sourceLoginChoiceValue(item));
    return index >= 0 ? index : 0;
  }

  sourceLoginButtonLabel(item: BookSourceLoginItem): string {
    return item.status ? `${item.name} · ${item.status}` : item.name;
  }

  sourceLoginItemRenderKey(item: BookSourceLoginItem, index: number): string {
    let renderState = '';
    if (this.isSourceLoginChoice(item)) {
      renderState = this.sourceLoginChoiceValue(item);
    } else if (!this.isSourceLoginInput(item)) {
      renderState = item.status || '';
    }
    return `${index}_${item.name}_${item.type}_${item.action}_${renderState}`;
  }

  updateSourceLoginToggle(index: number, isOn: boolean): void {
    if (index < 0 || index >= this.sourceLoginItems.length) return;
    const item = this.sourceLoginItems[index];
    const offValue = item.chars.length > 0 ? item.chars[0] : 'false';
    const onValue = item.chars.length > 1 ? item.chars[1] : 'true';
    this.updateSourceLoginChoice(index, isOn ? onValue : offValue);
  }

  updateSourceLoginSelect(index: number, selectedIndex: number): void {
    if (index < 0 || index >= this.sourceLoginItems.length) return;
    const item = this.sourceLoginItems[index];
    if (selectedIndex < 0 || selectedIndex >= item.chars.length) return;
    this.updateSourceLoginChoice(index, item.chars[selectedIndex]);
  }

  updateSourceLoginChoice(index: number, value: string): void {
    if (index < 0 || index >= this.sourceLoginItems.length) return;
    const items = this.sourceLoginItems.slice();
    const copy = this.copySourceLoginItem(items[index]);
    copy.value = value;
    items[index] = copy;
    this.sourceLoginItems = items;
    const source = this.actionSourceDetail;
    if (!source) return;
    this.syncSourceLoginInfo(source);
    AppDatabase.getInstance().updateBookSourceLoginRuntime(source.bookSourceUrl,
      source.variable, source.loginHeader, source.loginInfo).catch((error: Object): void => {
      console.warn('保存书源登录选项失败:', error);
    });
    if (copy.action) this.executeSourceLoginAction(copy);
  }

  copySourceLoginItem(item: BookSourceLoginItem): BookSourceLoginItem {
    const copy = new BookSourceLoginItem();
    copy.name = item.name;
    copy.type = item.type;
    copy.action = item.action;
    copy.value = item.value;
    copy.placeholder = item.placeholder;
    copy.viewName = item.viewName;
    copy.chars = item.chars.slice();
    copy.defaultValue = item.defaultValue;
    copy.status = item.status;
    return copy;
  }

  markSourceLoginCompleted(item: BookSourceLoginItem, result: LoginRuntimeStep): void {
    if (!/(?:登录|login)/i.test(`${item.name}\n${item.action}`)) return;
    const message = result.toastMessage || '';
    if (result.errorMessage || /(?:失败|错误|未登录|请先|请输入)/.test(message)) return;
    const operations = BookSourceLoginWebRuntime.parseCookieOperations(result.cookieOperations);
    const hasLoginCookie = operations.some((operation: LoginCookieOperation): boolean =>
      operation.operation === 'set' && operation.value.includes('='));
    if (!(result.loginHeader || '').trim() && !hasLoginCookie && !/(?:成功|欢迎回来|已登录)/.test(message)) return;
    AppStorage.setOrCreate('pendingVerificationUrl', '');
    AppStorage.setOrCreate('pendingVerificationTitle', '');
    AppStorage.setOrCreate('verificationCompletedAt', Date.now());
    this.invalidateSourceLoginStatus();
  }

  updateSourceLoginInput(index: number, value: string): void {
    if (index < 0 || index >= this.sourceLoginItems.length) return;
    const items = this.sourceLoginItems.slice();
    const copy = this.copySourceLoginItem(items[index]);
    copy.value = value;
    items[index] = copy;
    this.sourceLoginItems = items;
  }

  /**
   * A loginUi with only input fields has no action button; Android Legado runs the loginUrl
   * script's `login()` function when the user confirms the dialog. Mirror that: show a confirm
   * button only when the source's loginUrl JavaScript actually defines `login`.
   */
  sourceLoginSupportsConfirmAction(source: BookSource | null): boolean {
    if (!source) return false;
    const hasInput = this.sourceLoginItems.some((item: BookSourceLoginItem): boolean =>
      this.isSourceLoginInput(item) || this.isSourceLoginChoice(item));
    if (!hasInput) return false;
    const js = `${source.loginUrl || ''}`;
    return /\bfunction\s+login\s*\(/.test(js) || /\blogin\s*=\s*function\b/.test(js);
  }

  async confirmSourceLoginInputs(): Promise<void> {
    const source = this.actionSourceDetail;
    if (!source || this.isExecutingLoginAction) return;
    this.syncSourceLoginInfo(source);
    const item = new BookSourceLoginItem();
    item.name = '登录';
    item.type = 'button';
    item.action = `if(typeof login==='function'){login();}'';`;
    await this.executeSourceLoginAction(item);
  }

  syncSourceLoginInfo(source: BookSource): void {
    const values = BookSourceLoginWebRuntime.parseRecord(source.loginInfo);
    for (const item of this.sourceLoginItems) {
      if ((this.isSourceLoginInput(item) || this.isSourceLoginChoice(item)) && item.name) {
        values[item.name] = item.value || item.defaultValue || '';
      }
    }
    source.loginInfo = BookSourceLoginWebRuntime.mergeRecord(source.loginInfo, values);
  }

  refreshSourceLoginItemsFromRuntime(source: BookSource): void {
    const values = BookSourceLoginWebRuntime.parseRecord(source.loginInfo);
    const items = this.sourceLoginItems.slice();
    for (let index = 0; index < items.length; index++) {
      const item = items[index];
      if ((!this.isSourceLoginInput(item) && !this.isSourceLoginChoice(item)) ||
        values[item.name] === undefined) continue;
      const copy = this.copySourceLoginItem(item);
      copy.value = values[item.name];
      items[index] = copy;
    }
    this.sourceLoginItems = items;
  }

  hydrateSourceLoginItemStates(source: BookSource, items: BookSourceLoginItem[],
    toastMessage: string = '', targetName: string = ''): void {
    const states: Record<string, string> = {};
    this.appendSourceLoginStateValues(states, BookSourceLoginWebRuntime.parseRecord(source.loginInfo), '', 0);
    this.appendSourceLoginStateValues(states, BookSourceLoginWebRuntime.runtimeState(source.loginInfo), '', 0);
    this.appendSourceLoginVariableValues(states, source.variable || '');
    const toastStatus = this.sourceLoginStatusFromToast(toastMessage);
    for (const item of items) {
      if (this.isSourceLoginChoice(item) || this.isSourceLoginInput(item)) continue;
      item.status = this.sourceLoginStoredButtonStatus(item, states);
      if (!item.status && source.variable.trim().length > 60 &&
        /(?:邀请码.*注册|注册.*token)/i.test(item.name)) item.status = '已获取';
      if (toastStatus && targetName && item.name === targetName && !item.status) item.status = toastStatus;
    }
  }

  appendSourceLoginVariableValues(states: Record<string, string>, raw: string): void {
    const value = (raw || '').trim();
    if (!value) return;
    try {
      const parsed = JSON.parse(value) as Object;
      this.appendSourceLoginStateValues(states, parsed, 'variable', 0);
    } catch (_) {
      const parts = value.split(/&&|[&;,\n]/);
      for (const part of parts) {
        const match = part.match(/^\s*([^=:]+)\s*[=:]\s*(.*?)\s*$/);
        if (!match) continue;
        const key = this.normalizeSourceLoginStateKey(match[1]);
        if (key) states[key] = match[2] || '';
      }
    }
  }

  appendSourceLoginStateValues(states: Record<string, string>, value: Object,
    parentKey: string, depth: number): void {
    if (depth > 6 || value === null || value === undefined) return;
    if (Array.isArray(value)) {
      const values = value as Object[];
      for (const item of values) this.appendSourceLoginStateValues(states, item, parentKey, depth + 1);
      return;
    }
    if (typeof value !== 'object') {
      const normalized = this.normalizeSourceLoginStateKey(parentKey);
      if (normalized) states[normalized] = String(value);
      return;
    }
    const record = value as Record<string, Object>;
    const recordKeys = Object.keys(record);
    for (const key of recordKeys) {
      const childKey = parentKey ? `${parentKey}.${key}` : key;
      const child = record[key];
      if (child !== null && child !== undefined && typeof child === 'object') {
        this.appendSourceLoginStateValues(states, child, childKey, depth + 1);
      } else {
        const normalized = this.normalizeSourceLoginStateKey(childKey);
        if (normalized) states[normalized] = String(child === null || child === undefined ? '' : child);
        const shortKey = this.normalizeSourceLoginStateKey(key);
        if (shortKey) states[shortKey] = String(child === null || child === undefined ? '' : child);
      }
    }
  }

  normalizeSourceLoginStateKey(value: string): string {
    return (value || '').toLowerCase().replace(/[\s\p{P}\p{S}]/gu, '');
  }

  sourceLoginStoredButtonStatus(item: BookSourceLoginItem, states: Record<string, string>): string {
    const name = this.normalizeSourceLoginStateKey(item.name);
    const action = (item.action || '').toLowerCase();
    const choiceStatus = this.sourceLoginStoredChoiceStatus(action, states);
    if (choiceStatus) return choiceStatus;
    const switchLike = name.includes('开关') || name.includes('同步') || name.includes('显示') ||
      name.includes('简介') || name.includes('网络模式') ||
      /toggle|switch|paracomment|closeimg|set_info|ste\s*\(/i.test(action);
    if (!switchLike) return '';
    const aliases: string[] = [];
    if (name.includes('段评')) aliases.push('段评开关', 'yunpara', 'fqpara', 'paras');
    if (name.includes('图片')) aliases.push('显示图片', '图片开关', 'closeimg', 'close_img');
    if (name.includes('简介')) aliases.push('完整简介', '简介开关', 'info');
    if (name.includes('同步')) aliases.push('同步书架', 'booksync', 'book_sync');
    if (name.includes('目录')) aliases.push('目录显示来源', '目录显示来源开关');
    if (name.includes('网络')) aliases.push('网络模式');
    if (name.includes('下载')) aliases.push('fqdown', 'txt下载开关');
    const switchArgument = action.match(/\b(?:switchsetting|toggle|switch)\s*\(\s*(['"])(.*?)\1/i);
    if (switchArgument && switchArgument[2]) aliases.push(switchArgument[2]);
    aliases.push(item.name.replace(/开关/g, ''), item.name);
    for (const alias of aliases) {
      const normalizedAlias = this.normalizeSourceLoginStateKey(alias);
      if (!normalizedAlias) continue;
      const stateKeys = Object.keys(states);
      for (const key of stateKeys) {
        if (key !== normalizedAlias && !key.endsWith(normalizedAlias) && !normalizedAlias.endsWith(key)) continue;
        return this.sourceLoginStatusLabel(states[key], key.includes('closeimg'));
      }
    }
    return '';
  }

  sourceLoginStoredChoiceStatus(action: string, states: Record<string, string>): string {
    let stateKey = '';
    let expectedValue = '';
    let match = action.match(/\bsettype\s*\(\s*(['"])(.*?)\1/i);
    if (match && match[2] !== undefined) {
      stateKey = 'type';
      expectedValue = match[2];
    } else {
      match = action.match(/\bsetorder\s*\(\s*(['"]?)([^,'"\s)]+)\1/i);
      if (match && match[2] !== undefined) {
        stateKey = 'order';
        expectedValue = match[2];
      } else {
        match = action.match(/\bsetgender\s*\(\s*(['"]?)([^,'"\s)]+)\1/i);
        if (match && match[2] !== undefined) {
          stateKey = 'gender';
          expectedValue = match[2];
        } else {
          match = action.match(/\bsource\.put\s*\(\s*(['"])(.*?)\1\s*,\s*(['"]?)([^,'"\s)]+)\3/i);
          if (match && match[2] !== undefined && match[4] !== undefined) {
            stateKey = match[2];
            expectedValue = match[4];
          }
        }
      }
    }
    const normalizedKey = this.normalizeSourceLoginStateKey(stateKey);
    if (!normalizedKey || states[normalizedKey] === undefined) return '';
    const stored = String(states[normalizedKey] || '').trim().toLowerCase();
    const expected = String(expectedValue || '').trim().toLowerCase();
    return stored === expected ? '已选' : '';
  }

  sourceLoginStatusLabel(value: string, inverted: boolean = false): string {
    const normalized = (value || '').trim().toLowerCase();
    let enabled = false;
    let recognized = true;
    if (/^(?:true|1|on|yes|enabled|enable|开启|已开启|✅)$/.test(normalized)) enabled = true;
    else if (/^(?:false|0|off|no|disabled|disable|关闭|已关闭|❌)$/.test(normalized)) enabled = false;
    else recognized = false;
    if (recognized) {
      if (inverted) enabled = !enabled;
      return enabled ? '已开启' : '已关闭';
    }
    if (!normalized || normalized === 'undefined' || normalized === 'null') return '';
    return value.length > 16 ? '' : value;
  }

  sourceLoginStatusFromToast(message: string): string {
    const text = (message || '').replace(/\s+/g, '');
    if (!text) return '';
    if (/已关闭|❌.*关闭|不显示|已精简|停止同步/.test(text)) return '已关闭';
    if (/已开启|✅.*开启|显示文中图片|已恢复.*简介|自动同步/.test(text)) return '已开启';
    const mode = text.match(/(?:切换为|设置[^为]*为)[：:\s]*([^，。\n]{1,12})(?:模式)?/);
    return mode ? mode[1].replace(/模式$/, '').trim() : '';
  }

  openRuntimeSourceSearch(source: BookSource, keyword: string): void {
    const value = (keyword || '').trim();
    if (!value) return;
    const nonce = AppStorage.get<number>('singleSourceSearchNonce') || 0;
    AppStorage.setOrCreate('singleSourceSearchUrl', source.bookSourceUrl);
    AppStorage.setOrCreate('singleSourceSearchName', source.bookSourceName || source.bookSourceUrl);
    AppStorage.setOrCreate('singleSourceSearchKeyword', value);
    AppStorage.setOrCreate('singleSourceSearchNonce', nonce + 1);
    this.showSourceLoginUiDialog = false;
    this.sourceLoginItems = [];
    router.back();
  }

  async refreshRuntimeExplore(source: BookSource): Promise<void> {
    await this.invalidateRuntimeExplore(source);
    this.showSourceLoginUiDialog = false;
    this.sourceLoginItems = [];
    router.back();
  }

  shouldInvalidateExploreAfterLoginAction(item: BookSourceLoginItem, result: LoginRuntimeStep): boolean {
    const action = `${item.name}\n${item.action}`;
    if (!/(?:登[录陆]|退出|注销|令牌|token)/i.test(action)) return false;
    const outcome = `${result.resultValue || ''}\n${result.toastMessage || ''}`.trim();
    if (/失败|无效|未登[录陆]|请先|错误|异常/i.test(outcome)) return false;
    return /^(?:true|1)(?:\s|$)/i.test(outcome) ||
      /登[录陆]成功|令牌已生效|已退出|已注销|已清除.*(?:登录|令牌|凭证|状态)/i.test(outcome);
  }

  async invalidateRuntimeExplore(source: BookSource): Promise<void> {
    try {
      await ExploreResultCache.clearSource(getContext(this), source.bookSourceUrl);
    } catch (error) {
      console.warn('清理发现缓存失败，将继续请求刷新:', error);
    }
    const nonce = AppStorage.get<number>('bookSourceExploreRefreshNonce') || 0;
    AppStorage.setOrCreate('bookSourceExploreRefreshSourceUrl', source.bookSourceUrl);
    AppStorage.setOrCreate('exploreSourceUrl', source.bookSourceUrl);
    AppStorage.setOrCreate('bookSourceExploreRefreshNonce', nonce + 1);
  }

  saveSourceLoginInputs(): void {
    const source = this.actionSourceDetail;
    if (!source) return;
    this.syncSourceLoginInfo(source);
    AppDatabase.getInstance().updateBookSourceLoginRuntime(source.bookSourceUrl,
      source.variable, source.loginHeader, source.loginInfo).catch((error: Object): void => {
      console.warn('保存书源登录输入失败:', error);
    });
  }

  runSourceLoginAction(source: BookSource, action: string): Promise<LoginRuntimeStep> {
    if (this.loginRuntimeResolve || this.loginRuntimeReject) {
      return Promise.reject(new Error('已有登录动作正在执行'));
    }
    const decision = BookSourceRuntimeRouter.decide(SourceRuntimeStage.LOGIN,
      `${source.jsLib || ''}\n${source.loginUrl || ''}\n${action || ''}`);
    this.loginRuntimeDecision = decision;
    if (decision.capabilities.usesUnmanagedNetwork) {
      return Promise.reject(new Error('登录脚本包含未受执行日志保护的浏览器网络请求，请改用 java.ajax'));
    }
    this.loginRuntimeSource = source;
    this.loginRuntimeBaseSource = this.copyBookSourceRuntime(source);
    this.loginRuntimeAction = action;
    this.loginRuntimeJournal.reset();
    this.loginRuntimeCookies = {};
    this.loginRuntimeCookieUrls = [];
    this.loginRuntimeRequestCount = 0;
    this.loginRuntimeFixedNow = Date.now();
    this.loginRuntimeRandomSeed = Math.max(1, Math.floor(Math.random() * 0x7fffffff));
    this.loginRuntimeCookieSnapshots = {};
    this.loginRuntimeAwaitingBrowser = false;
    this.loginRuntimeBrowserToken = '';
    this.loginRuntimeBrowserUrl = '';
    this.loginRuntimeStepRunning = false;
    return new Promise<LoginRuntimeStep>((resolve, reject) => {
      this.loginRuntimeResolve = resolve;
      this.loginRuntimeReject = reject;
      this.loginRuntimeActive = true;
      this.armLoginRuntimeTimeout();
      if (this.loginRuntimeReady) this.continueLoginRuntime();
    });
  }

  armLoginRuntimeTimeout(): void {
    if (this.loginRuntimeTimeoutId >= 0) clearTimeout(this.loginRuntimeTimeoutId);
    this.loginRuntimeTimeoutId = setTimeout(() => {
      const message = this.loginRuntimeReady ? '登录脚本执行超时' : '登录脚本运行环境未就绪';
      this.finishLoginRuntime(null, message);
    }, 60000);
  }

  continueLoginRuntime(): void {
    if (!this.loginRuntimeActive || this.loginRuntimeStepRunning || !this.loginRuntimeSource) return;
    this.loginRuntimeStepRunning = true;
    this.executeLoginRuntimeStep().catch((error: Object): void => {
      this.finishLoginRuntime(null, this.importErrorMessage(error));
    });
  }

  async executeLoginRuntimeStep(): Promise<void> {
    const source = this.loginRuntimeSource;
    const baseSource = this.loginRuntimeBaseSource;
    if (!source || !baseSource || !this.loginRuntimeActive) return;
    const script = BookSourceLoginWebRuntime.buildScript(baseSource, this.loginRuntimeAction,
      this.loginRuntimeJournal.responses, this.loginRuntimeCookies,
      this.loginRuntimeFixedNow, this.loginRuntimeRandomSeed,
      this.loginRuntimeJournal.appliedOperations('cookie'));
    const raw = await this.runLoginRuntimeScript(script);
    const step = BookSourceLoginWebRuntime.parseResult(raw);
    this.applyLoginCookieOperations(step.cookieOperations);
    if (step.pendingCrypto) {
      const responseKey = `crypto:${step.pendingCrypto}`;
      if (!this.loginRuntimeJournal.hasResponse(responseKey)) {
        const response = await BookSourceLoginCrypto.execute(step.pendingCrypto);
        if (!this.loginRuntimeActive) return;
        this.loginRuntimeJournal.recordResponse(responseKey, response);
      }
      this.loginRuntimeStepRunning = false;
      this.continueLoginRuntime();
      return;
    }
    if (step.pendingCookie) {
      this.snapshotLoginRuntimeCookie(step.pendingCookie);
      this.loginRuntimeCookies[step.pendingCookie] = AppCookies.getCookie(step.pendingCookie);
      if (!this.loginRuntimeCookieUrls.includes(step.pendingCookie)) {
        this.loginRuntimeCookieUrls.push(step.pendingCookie);
      }
      this.loginRuntimeStepRunning = false;
      this.continueLoginRuntime();
      return;
    }
    if (step.pendingWebView) {
      const responseKey = `webview:${step.pendingWebView}`;
      if (!this.loginRuntimeJournal.hasResponse(responseKey)) {
        const response = await this.evaluateLoginRuntimeWebView(step.pendingWebView);
        if (!this.loginRuntimeActive) return;
        this.loginRuntimeJournal.recordResponse(responseKey, response);
      }
      this.loginRuntimeReady = false;
      try {
        this.loginRuntimeController.loadUrl('about:blank');
      } catch (_) {}
      this.loginRuntimeStepRunning = false;
      return;
    }
    if (step.pendingAjax) {
      if (this.loginRuntimeJournal.hasResponse(step.pendingAjax)) {
        this.loginRuntimeStepRunning = false;
        this.continueLoginRuntime();
        return;
      }
      this.loginRuntimeRequestCount++;
      if (this.loginRuntimeRequestCount > 12) {
        this.finishLoginRuntime(null, '登录脚本网络请求次数过多');
        return;
      }
      if (!this.loginRuntimeJournal.markRequestStarted(step.pendingAjax)) {
        this.finishLoginRuntime(null, '登录脚本重复请求未完成，已停止以避免重复提交');
        return;
      }
      const requestSource = this.copyBookSourceRuntime(baseSource);
      requestSource.variable = step.variable;
      requestSource.loginHeader = step.loginHeader;
      requestSource.loginInfo = step.loginInfo;
      this.snapshotLoginRuntimeRequestCookie(step.pendingAjax);
      const response = await this.fetchLoginRuntimeRequest(requestSource, step.pendingAjax);
      if (!this.loginRuntimeActive) return;
      if (!response.success && response.statusCode === 521) {
        this.finishLoginRuntime(null, '接口请求失败（HTTP 521）：服务端源站当前离线，请稍后重试');
        return;
      }
      if (!response.success && !response.body) {
        this.finishLoginRuntime(null, response.error || `HTTP ${response.statusCode}`);
        return;
      }
      this.loginRuntimeJournal.recordResponse(step.pendingAjax, response.body || '');
      for (const key of this.loginRuntimeCookieUrls) {
        this.loginRuntimeCookies[key] = AppCookies.getCookie(key);
      }
      this.loginRuntimeStepRunning = false;
      this.continueLoginRuntime();
      return;
    }
    if (step.pendingBrowserAwait) {
      this.suspendLoginRuntimeForBrowser(step);
      return;
    }
    if (step.errorMessage) {
      this.finishLoginRuntime(step, step.errorMessage);
      return;
    }
    this.finishLoginRuntime(step);
  }

  copyBookSourceRuntime(source: BookSource): BookSource {
    const copy = new BookSource();
    copy.bookSourceUrl = source.bookSourceUrl;
    copy.bookSourceName = source.bookSourceName;
    copy.bookSourceType = source.bookSourceType;
    copy.bookSourceGroup = source.bookSourceGroup;
    copy.bookSourceComment = source.bookSourceComment;
    copy.loginUrl = source.loginUrl;
    copy.loginUi = source.loginUi;
    copy.loginCheckJs = source.loginCheckJs;
    copy.loginHeader = source.loginHeader;
    copy.loginInfo = source.loginInfo;
    copy.rawSourceJson = source.rawSourceJson;
    copy.bookUrlPattern = source.bookUrlPattern;
    copy.searchUrl = source.searchUrl;
    copy.exploreUrl = source.exploreUrl;
    copy.jsLib = source.jsLib;
    copy.header = source.header;
    copy.bookListRule = source.bookListRule;
    copy.searchRule = source.searchRule;
    copy.exploreRule = source.exploreRule;
    copy.bookInfoRule = source.bookInfoRule;
    copy.tocRule = source.tocRule;
    copy.contentRule = source.contentRule;
    copy.variableComment = source.variableComment;
    copy.variable = source.variable;
    copy.lastUpdateTime = source.lastUpdateTime;
    copy.respondTime = source.respondTime;
    copy.customOrder = source.customOrder;
    copy.customButton = source.customButton;
    copy.eventListener = source.eventListener;
    copy.isPinned = source.isPinned;
    copy.enabled = source.enabled;
    copy.enabledExplore = source.enabledExplore;
    copy.isLocked = source.isLocked;
    copy.validationStatus = source.validationStatus;
    copy.weight = source.weight;
    copy.concurrentRate = source.concurrentRate;
    copy.enabledCookieJar = source.enabledCookieJar;
    return copy;
  }

  runLoginRuntimeScript(script: string): Promise<string> {
    return new Promise<string>((resolve, reject) => {
      let completed = false;
      const timeoutId = setTimeout(() => {
        if (completed) return;
        completed = true;
        this.loginRuntimeReady = false;
        try {
          this.loginRuntimeController.loadUrl('about:blank');
        } catch (_) {}
        reject(new Error('登录脚本引擎响应超时'));
      }, 15000);
      this.loginRuntimeController.runJavaScript(script)
        .then((result: string): void => {
          if (completed) return;
          completed = true;
          clearTimeout(timeoutId);
          resolve(result);
        })
        .catch((error: Object): void => {
          if (completed) return;
          completed = true;
          clearTimeout(timeoutId);
          reject(error);
        });
    });
  }

  async evaluateLoginRuntimeWebView(rawRequest: string): Promise<string> {
    let url = '';
    let script = '';
    try {
      const request = JSON.parse(rawRequest || '{}') as Record<string, Object>;
      url = String(request['url'] || '');
      script = String(request['script'] || '');
    } catch (_) {}
    if (!/^https?:\/\//i.test(url)) throw new Error('java.webView 地址无效');
    await new Promise<void>((resolve, reject) => {
      let completed = false;
      const timer = setTimeout(() => {
        if (completed) return;
        completed = true;
        this.loginRuntimeWebViewPageResolve = null;
        reject(new Error('java.webView 页面加载超时'));
      }, 20000);
      this.loginRuntimeWebViewPageResolve = (): void => {
        if (completed) return;
        completed = true;
        clearTimeout(timer);
        resolve();
      };
      this.loginRuntimeReady = false;
      try {
        this.loginRuntimeController.loadUrl(url);
      } catch (error) {
        completed = true;
        clearTimeout(timer);
        this.loginRuntimeWebViewPageResolve = null;
        reject(error as Error);
      }
    });
    const raw = await this.loginRuntimeController.runJavaScript(script || 'document.documentElement.outerHTML');
    const value = String(raw || '');
    if (value.startsWith('"') && value.endsWith('"')) {
      try {
        return String(JSON.parse(value) || '');
      } catch (_) {}
    }
    return value;
  }

  fetchLoginRuntimeRequest(source: BookSource, requestUrl: string): Promise<HttpResponse> {
    const client = new HttpClient(15000);
    return new Promise<HttpResponse>((resolve) => {
      let completed = false;
      const timeoutId = setTimeout(() => {
        if (completed) return;
        completed = true;
        client.cancelAll();
        resolve({
          url: requestUrl,
          statusCode: 0,
          headers: {},
          body: '',
          success: false,
          error: '登录请求超时，请检查网络或切换书源线路'
        });
      }, 20000);
      new AnalyzeUrl(source, client).fetch(requestUrl)
        .then((response: HttpResponse): void => {
          if (completed) return;
          completed = true;
          clearTimeout(timeoutId);
          if ((response.body || '').length > 8 * 1024 * 1024) {
            resolve({
              url: response.url,
              statusCode: response.statusCode,
              headers: response.headers,
              body: '',
              success: false,
              error: '登录响应过大'
            });
            return;
          }
          resolve(response);
        })
        .catch((error: Object): void => {
          if (completed) return;
          completed = true;
          clearTimeout(timeoutId);
          resolve({
            url: requestUrl,
            statusCode: 0,
            headers: {},
            body: '',
            success: false,
            error: this.importErrorMessage(error)
          });
        });
    });
  }

  applyLoginCookieOperations(raw: string): void {
    const operations: LoginCookieOperation[] = BookSourceLoginWebRuntime.parseCookieOperations(raw);
    for (const operation of operations) {
      const payload = `${operation.operation}\n${operation.url}\n${operation.name}\n${operation.value}`;
      if (!this.loginRuntimeJournal.markOperationApplied('cookie', payload)) continue;
      this.snapshotLoginRuntimeCookie(operation.url);
      if (operation.operation === 'set') {
        AppCookies.setCookies(operation.url, operation.value);
      } else if (operation.operation === 'replace') {
        AppCookies.replaceCookies(operation.url, operation.value);
      } else if (operation.operation === 'remove') {
        AppCookies.removeCookie(operation.url, operation.name || undefined);
      }
      this.loginRuntimeCookies[operation.url] = AppCookies.getCookie(operation.url);
      if (!this.loginRuntimeCookieUrls.includes(operation.url)) {
        this.loginRuntimeCookieUrls.push(operation.url);
      }
    }
    if (operations.length > 0) AppCookies.saveAsync();
  }

  snapshotLoginRuntimeCookie(url: string): void {
    const key = (url || '').trim();
    if (!key || this.loginRuntimeCookieSnapshots[key] !== undefined) return;
    this.loginRuntimeCookieSnapshots[key] = AppCookies.getCookie(key);
  }

  snapshotLoginRuntimeRequestCookie(requestUrl: string): void {
    const match = (requestUrl || '').match(/^https?:\/\/[^\s,]+/i);
    if (!match || !match[0]) return;
    const url = match[0];
    this.snapshotLoginRuntimeCookie(url);
    if (!this.loginRuntimeCookieUrls.includes(url)) this.loginRuntimeCookieUrls.push(url);
    const origin = url.match(/^(https?:\/\/[^/?#]+)/i);
    if (origin && origin[1] && !this.loginRuntimeCookieUrls.includes(origin[1])) {
      this.snapshotLoginRuntimeCookie(origin[1]);
      this.loginRuntimeCookieUrls.push(origin[1]);
    }
  }

  rollbackLoginRuntimeCookies(): void {
    const urls = Object.keys(this.loginRuntimeCookieSnapshots);
    for (const url of urls) {
      AppCookies.removeCookie(url);
      const snapshot = this.loginRuntimeCookieSnapshots[url] || '';
      if (snapshot) AppCookies.setCookies(url, snapshot);
    }
    AppCookies.saveSync();
  }

  suspendLoginRuntimeForBrowser(step: LoginRuntimeStep): void {
    const source = this.loginRuntimeSource;
    if (!source || !step.pendingBrowserAwait) {
      this.finishLoginRuntime(null, '浏览器等待参数无效');
      return;
    }
    if (this.loginRuntimeTimeoutId >= 0) clearTimeout(this.loginRuntimeTimeoutId);
    this.loginRuntimeTimeoutId = -1;
    const token = `${Date.now()}_${Math.floor(Math.random() * 1000000000)}`;
    this.loginRuntimeAwaitingBrowser = true;
    this.loginRuntimeBrowserToken = token;
    this.loginRuntimeBrowserUrl = step.pendingBrowserAwait;
    this.loginRuntimeStepRunning = false;
    AppStorage.setOrCreate('bookSourceBrowserAwaitResultToken', '');
    AppStorage.setOrCreate('bookSourceBrowserAwaitResultBody', '');
    AppStorage.setOrCreate('bookSourceBrowserAwaitResultError', '');
    this.showSourceLoginUiDialog = false;
    this.openSourceLoginBrowser(source, step.pendingBrowserAwait,
      step.pendingBrowserTitle || `${source.bookSourceName || '书源'} 网页操作`, false, token);
  }

  resumeLoginRuntimeBrowserAwait(): void {
    if (!this.loginRuntimeAwaitingBrowser || !this.loginRuntimeBrowserToken || !this.loginRuntimeActive) return;
    const resultToken = AppStorage.get<string>('bookSourceBrowserAwaitResultToken') || '';
    if (resultToken !== this.loginRuntimeBrowserToken) return;
    const body = AppStorage.get<string>('bookSourceBrowserAwaitResultBody') || '';
    const error = AppStorage.get<string>('bookSourceBrowserAwaitResultError') || '';
    AppStorage.setOrCreate('bookSourceBrowserAwaitResultToken', '');
    AppStorage.setOrCreate('bookSourceBrowserAwaitResultBody', '');
    AppStorage.setOrCreate('bookSourceBrowserAwaitResultError', '');
    const browserUrl = this.loginRuntimeBrowserUrl;
    this.loginRuntimeAwaitingBrowser = false;
    this.loginRuntimeBrowserToken = '';
    this.loginRuntimeBrowserUrl = '';
    if (error) {
      this.finishLoginRuntime(null, error);
      return;
    }
    // startBrowserAwait() resumes through deterministic script replay. Refresh every Cookie URL
    // observed before suspension so the resumed pass sees credentials created by the browser,
    // instead of the deliberately cleared pre-login snapshot.
    for (const url of this.loginRuntimeCookieUrls) {
      this.loginRuntimeCookies[url] = AppCookies.getCookie(url);
    }
    if (browserUrl) {
      this.loginRuntimeCookies[browserUrl] = AppCookies.getCookie(browserUrl);
      if (!this.loginRuntimeCookieUrls.includes(browserUrl)) this.loginRuntimeCookieUrls.push(browserUrl);
    }
    this.loginRuntimeJournal.recordResponse(`browser:${browserUrl}`, body);
    this.loginRuntimeStepRunning = false;
    this.armLoginRuntimeTimeout();
    this.continueLoginRuntime();
  }

  finishLoginRuntime(result: LoginRuntimeStep | null, errorMessage: string = ''): void {
    if (!this.loginRuntimeResolve && !this.loginRuntimeReject) return;
    const failed = !!errorMessage || !!result?.errorMessage;
    if (failed) this.rollbackLoginRuntimeCookies();
    if (this.loginRuntimeTimeoutId >= 0) clearTimeout(this.loginRuntimeTimeoutId);
    const resolve = this.loginRuntimeResolve;
    const reject = this.loginRuntimeReject;
    this.loginRuntimeResolve = null;
    this.loginRuntimeReject = null;
    this.loginRuntimeTimeoutId = -1;
    this.loginRuntimeSource = null;
    this.loginRuntimeBaseSource = null;
    this.loginRuntimeAction = '';
    this.loginRuntimeCookies = {};
    this.loginRuntimeCookieUrls = [];
    this.loginRuntimeRequestCount = 0;
    this.loginRuntimeFixedNow = 0;
    this.loginRuntimeRandomSeed = 1;
    this.loginRuntimeCookieSnapshots = {};
    this.loginRuntimeAwaitingBrowser = false;
    this.loginRuntimeBrowserToken = '';
    this.loginRuntimeBrowserUrl = '';
    this.loginRuntimeStepRunning = false;
    this.loginRuntimeActive = false;
    this.loginRuntimeJournal.reset();
    if (errorMessage || result?.errorMessage) {
      if (reject) reject(new Error(errorMessage || result?.errorMessage || '登录动作失败'));
    } else if (result && resolve) {
      resolve(result);
    }
  }

  openSourceLoginBrowser(source: BookSource, url: string, title: string, requireLoginCookie: boolean,
    awaitToken: string = '', html: string = '', injectJs: string = ''): void {
    if (/^https?:\/\//i.test(url || '')) VerificationSupport.requestVerification(url, title, source);
    let payloadToken = '';
    // java.showBrowser(url, null, preloadJs) may carry no HTML at all. The preload script is the
    // only channel through which token-based web login pages can hand credentials back (they are
    // not cookie sessions), so it must survive even without a payload document.
    if (html || injectJs) {
      payloadToken = `${Date.now()}_${Math.floor(Math.random() * 1000000000)}`;
      AppStorage.setOrCreate('bookSourceBrowserPayloadToken', payloadToken);
      AppStorage.setOrCreate('bookSourceBrowserPayloadHtml', html);
      AppStorage.setOrCreate('bookSourceBrowserPayloadBaseUrl', url || 'about:blank');
      AppStorage.setOrCreate('bookSourceBrowserPayloadInjectJs', injectJs || '');
    }
    this.actionSourceUrl = '';
    router.pushUrl({
      url: 'pages/VerifyWeb',
      params: {
        url: url,
        title: title,
        requireLoginCookie: requireLoginCookie ? 'true' : 'false',
        bookSourceBrowserAwaitToken: awaitToken,
        bookSourceBrowserPayloadToken: payloadToken,
        bookSourceVariable: source.variable || ''
      }
    });
  }

  openActionSourceEdit(): void {
    const source = this.actionSource();
    if (!source) {
      return;
    }
    if (source.isLocked) {
      this.closeSourceActions();
      HdsFeedback.showToast('请先解锁书源');
      return;
    }
    this.closeSourceActions();
    router.pushUrl({
      url: source.sourceFormat === 'native' ? 'pages/NativeSourceEdit' : 'pages/BookSourceEdit',
      params: { bookSourceUrl: source.bookSourceUrl }
    });
  }

  actionSourceIsNative(): boolean {
    const source = this.actionSource();
    return !!source && source.sourceFormat === 'native';
  }

  openActionSourceSettings(): void {
    const source = this.actionSource();
    if (!source) return;
    this.closeSourceActions();
    router.pushUrl({
      url: 'pages/NativeSourceSettings',
      params: { bookSourceUrl: source.bookSourceUrl }
    });
  }

  openActionSourceDebug(): void {
    const source = this.actionSource();
    if (!source) {
      this.closeSourceActions();
      HdsFeedback.showToast('书源不存在');
      return;
    }
    this.closeSourceActions();
    router.pushUrl({
      url: 'pages/BookSourceDebug',
      params: { bookSourceUrl: source.bookSourceUrl }
    });
  }

  async toggleActionSourceEnabled(): Promise<void> {
    const source = this.actionSource();
    if (!source) {
      return;
    }
    this.closeSourceActions();
    await this.toggleSourceEnabled(source);
  }

  async toggleSourceEnabled(source: BookSource): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    if (source.isLocked) {
      HdsFeedback.showToast('锁定的书源不能修改');
      return;
    }
    const enabled = !source.enabled;
    source.enabled = enabled;
    await this.updateSource(source);
    this.allSources = this.allSources.map((item: BookSource) =>
      item.bookSourceUrl === source.bookSourceUrl ? source : item);
    this.reapplySourceFiltersPreservingViewport();
    await ExploreResultCache.invalidateSources(getContext(this), [source.bookSourceUrl]);
    HdsFeedback.showToast(enabled ? '书源已启用' : '书源已禁用');
  }

  async deleteSourceFromSwipe(source: BookSource): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    if (source.isLocked) {
      HdsFeedback.showToast('锁定的书源不能删除');
      return;
    }
    // 滑动删除与长按菜单共用同一二次确认弹窗，避免误触直接删除。
    this.actionSourceUrl = source.bookSourceUrl;
    this.openSourceDeleteDialog();
  }

  async deleteActionSource(): Promise<void> {
    const source = this.actionSource();
    if (!source || this.isBatchOperating) {
      return;
    }
    if (source.isLocked) {
      this.showSourceDeleteDialog = false;
      HdsFeedback.showToast('锁定的书源不能删除');
      return;
    }
    this.showSourceDeleteDialog = false;
    if (this.sourceDeleteInFlight) return;
    // 单个删除很快，不弹“正在删除”进度框（它的遮罩会盖住消散），删库与消散同时进行。
    this.sourceDeleteInFlight = true;
    const url = source.bookSourceUrl;
    try {
      await this.dissolveSources([url], async (): Promise<void> => {
        await AppDatabase.getInstance().deleteBookSource(url);
        await ExploreResultCache.invalidateSources(getContext(this), [url]);
      });
      this.selectedSourceUrls = this.selectedSourceUrls.filter((item: string) => item !== url);
      this.actionSourceUrl = '';
      await sleepMs(ListDissolve.CLOSE_MS);
      await this.reconcileSourceGroups();
      HdsFeedback.showToast('书源已删除');
    } catch (e) {
      console.error('删除书源失败:', e);
      HdsFeedback.showToast('删除书源失败');
    } finally {
      this.sourceDeleteInFlight = false;
    }
  }

  sourceCardElementId(url: string): string {
    return `book_source_card_${encodeURIComponent(url)}`;
  }

  sourceDeleteParticles(): ListDissolveParticles {
    const particles = new ListDissolveParticles();
    particles.rootId = 'book_source_root';
    particles.colors = [this.accentColor(), this.primaryTextColor(), this.subTextColor()];
    particles.elementIdOf = (url: string): string => this.sourceCardElementId(url);
    particles.show = (bursts: DeleteParticleBurst[]): void => {
      this.deleteParticleBursts = [...this.deleteParticleBursts, ...bursts];
    };
    particles.hide = (ids: number[]): void => {
      this.deleteParticleBursts = this.deleteParticleBursts.filter((burst: DeleteParticleBurst) => ids.indexOf(burst.id) < 0);
    };
    return particles;
  }

  isSourceDissolving(source: BookSource): boolean {
    // 读 length 是为了让条目依赖这个状态，判定本身查集合。
    return this.dissolvingSourceUrls.length > 0 && this.dissolvingSourceSet.has(source.bookSourceUrl);
  }

  private setDissolvingSourceUrls(next: string[]): void {
    this.dissolvingSourceSet = new Set<string>(next);
    this.dissolvingSourceUrls = next;
  }

  /**
   * 被删的书源先消散，播完从列表里拿掉并补位。work 与消散同时执行（单个删除时删库），批量删除时库已删完、不传。
   * work 失败时恢复原样并把错误抛给调用方。
   */
  async dissolveSources(urls: string[], work?: () => Promise<void>): Promise<void> {
    const ui = this.getUIContext();
    // 三个入口都是从弹窗里确认的（删除确认、批量进度、校验结果），等弹窗退场再开始。
    const fade = ListDissolve.fadeOutBatch(ui, urls, (batch: string[]) => {
      this.setDissolvingSourceUrls(Array.from(this.dissolvingSourceSet).concat(batch));
    }, this.sourceDeleteParticles(), ListDissolve.AFTER_DIALOG_MS);
    try {
      if (work) await work();
    } catch (e) {
      await fade;
      this.setDissolvingSourceUrls(ListDissolve.without(Array.from(this.dissolvingSourceSet), urls));
      throw e as Error;
    }
    await fade;
    const removed = new Set<string>(urls);
    ListDissolve.commit(ui, () => {
      this.sourceListDataSource.remove(removed);
      this.allSources = this.allSources.filter((item: BookSource) => !removed.has(item.bookSourceUrl));
      this.sources = this.sources.filter((item: BookSource) => !removed.has(item.bookSourceUrl));
      this.visibleSources = this.visibleSources.filter((item: BookSource) => !removed.has(item.bookSourceUrl));
    }, () => {
      this.setDissolvingSourceUrls(ListDissolve.without(Array.from(this.dissolvingSourceSet), urls));
    });
  }

  enterSelectionMode(): void {
    this.sourceHeaderCollapse = 0;
    this.showAddDialog = false;
    this.selectionMode = true;
    this.selectedSourceUrls = [];
  }

  exitSelectionMode(): void {
    this.stopSourceSelectionAutoScroll();
    this.selectionMode = false;
    this.selectedSourceUrls = [];
    this.showBatchDeleteDialog = false;
    this.showMoreActionDialog = false;
  }

  sourceListItemKey(source: BookSource): string {
    const loginStatus = this.sourceNeedsLogin(source) ? (this.listSourceLoggedIn(source) ? 'logged' : 'unlogged') : 'none';
    const positionStatus = `${source.isPinned ? 'pinned' : 'normal'}_${this.isSourceAtBottom(source) ? 'bottom' : 'middle'}`;
    return `${source.bookSourceUrl}_${source.sourceFormat}_${source.bookSourceGroup || ''}_${source.enabled ? '1' : '0'}_${source.enabledExplore ? '1' : '0'}_${source.isLocked ? 'locked' : 'unlocked'}_${source.validationStatus}_${source.bookSourceName || ''}_${loginStatus}_${positionStatus}_${this.selectionMode ? 'select' : 'normal'}`;
  }

  isSourceSelected(bookSourceUrl: string): boolean {
    return this.getSelectedSourceUrlLookup().has(bookSourceUrl);
  }

  getSelectedSourceUrlLookup(): Set<string> {
    if (this.selectedSourceUrlsSnapshot !== this.selectedSourceUrls) {
      this.selectedSourceUrlsSnapshot = this.selectedSourceUrls;
      this.selectedSourceUrlLookup = new Set<string>(this.selectedSourceUrls);
    }
    return this.selectedSourceUrlLookup;
  }

  setSourceSelected(bookSourceUrl: string, selected: boolean): void {
    if (selected) {
      if (!this.isSourceSelected(bookSourceUrl)) {
        this.selectedSourceUrls = this.selectedSourceUrls.concat([bookSourceUrl]);
      }
      return;
    }
    this.selectedSourceUrls = this.selectedSourceUrls.filter((url: string) => url !== bookSourceUrl);
  }

  toggleSourceSelected(bookSourceUrl: string): void {
    this.setSourceSelected(bookSourceUrl, !this.isSourceSelected(bookSourceUrl));
  }

  isAllSelected(): boolean {
    if (this.sources.length === 0) return false;
    const selected = this.getSelectedSourceUrlLookup();
    return this.sources.every((source: BookSource) => selected.has(source.bookSourceUrl));
  }

  selectAllSources(): void {
    const selected = new Set<string>(this.selectedSourceUrls);
    for (const source of this.sources) {
      selected.add(source.bookSourceUrl);
    }
    this.selectedSourceUrls = Array.from(selected.values());
  }

  toggleAllSources(): void {
    if (this.isAllSelected()) {
      const filteredUrls = new Set<string>(this.sources.map((source: BookSource) => source.bookSourceUrl));
      this.selectedSourceUrls = this.selectedSourceUrls.filter((url: string) => !filteredUrls.has(url));
      return;
    }
    this.selectAllSources();
  }

  pruneSelectedSources(): void {
    if (this.selectedSourceUrls.length === 0) {
      return;
    }
    const existingUrls = new Set<string>(this.allSources.map((source: BookSource) => source.bookSourceUrl));
    this.selectedSourceUrls = this.selectedSourceUrls.filter((url: string) => existingUrls.has(url));
  }

  getSelectedSources(): BookSource[] {
    const selected = this.getSelectedSourceUrlLookup();
    return this.allSources.filter((source: BookSource) => selected.has(source.bookSourceUrl));
  }

  getSelectedMutableSources(): BookSource[] {
    return this.getSelectedSources().filter((source: BookSource) => !source.isLocked);
  }

  getSourceGroups(): string[] {
    return this.sourceGroups.slice();
  }

  sourceGroupsFromSources(): string[] {
    const groups: string[] = [];
    for (const source of this.allSources) {
      const group = (source.bookSourceGroup || '').trim();
      if (group && !groups.includes(group)) {
        groups.push(group);
      }
    }
    return groups.sort((a: string, b: string) => a.localeCompare(b));
  }

  commonSelectedGroupName(): string {
    const selected = this.getSelectedSources();
    if (selected.length === 0) {
      return '';
    }
    const first = selected[0].bookSourceGroup || '';
    for (const source of selected) {
      if ((source.bookSourceGroup || '') !== first) {
        return '';
      }
    }
    return first;
  }

  groupingSources(): BookSource[] {
    if (this.groupActionSourceUrl) {
      const source = this.allSources.find((item: BookSource) =>
        item.bookSourceUrl === this.groupActionSourceUrl);
      return source ? [source] : [];
    }
    return this.getSelectedSources();
  }

  mutableGroupingSources(): BookSource[] {
    return this.groupingSources().filter((source: BookSource) => !source.isLocked);
  }

  actionGroupingSourceName(): string {
    const source = this.groupingSources()[0];
    return source ? (source.bookSourceName || source.bookSourceUrl) : '当前书源';
  }

  closeSourceGroupDialog(): void {
    this.showGroupDialog = false;
    this.groupActionSourceUrl = '';
  }

  async applySelectedSourceGroup(): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const selectedSources = this.mutableGroupingSources();
    if (selectedSources.length === 0) {
      HdsFeedback.showToast('所选书源均已锁定');
      return;
    }

    const groupName = this.groupNameInput.trim();
    const isNewUserGroup = !!groupName && !this.getSourceGroups().includes(groupName);
    this.isBatchOperating = true;
    this.batchOperationText = '正在设置分组...';
    try {
      const db = AppDatabase.getInstance();
      for (const source of selectedSources) {
        source.bookSourceGroup = groupName;
        await db.updateBookSourceListFields(source.bookSourceUrl, { bookSourceGroup: groupName });
      }
      if (groupName) {
        this.sourceGroups = await BookSourceGroupStore.add(
          getContext(this), groupName, this.sourceGroups, isNewUserGroup);
      }
      this.sources = this.sources.map((source: BookSource) => {
        if (this.isSourceSelected(source.bookSourceUrl) && !source.isLocked) {
          source.bookSourceGroup = groupName;
        }
        return source;
      });
      this.ensureActiveSourceGroup();
      this.applySourceFilters();
      this.closeSourceGroupDialog();
      HdsFeedback.showToast(groupName ? `已加入分组：${groupName}` : '已移出分组');
    } catch (e) {
      console.error('设置书源分组失败:', e);
      HdsFeedback.showToast('设置分组失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async batchSetEnabled(enabled: boolean): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const selectedSources = this.getSelectedMutableSources();
    if (selectedSources.length === 0) {
      HdsFeedback.showToast('所选书源均已锁定');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = enabled ? '正在启用书源...' : '正在禁用书源...';
    try {
      const db = AppDatabase.getInstance();
      for (const source of selectedSources) {
        source.enabled = enabled;
        await db.updateBookSourceListFields(source.bookSourceUrl, { enabled: enabled ? 1 : 0 });
      }
      await ExploreResultCache.invalidateSources(getContext(this),
        selectedSources.map((source: BookSource): string => source.bookSourceUrl));
      this.reapplySourceFiltersPreservingViewport();
      HdsFeedback.showToast(`已${enabled ? '启用' : '禁用'} ${selectedSources.length} 个书源`);
    } catch (e) {
      console.error('批量更新书源失败:', e);
      HdsFeedback.showToast('批量操作失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async batchSetExploreEnabled(enabled: boolean): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const selectedSources = this.getSelectedMutableSources();
    if (selectedSources.length === 0) {
      HdsFeedback.showToast('所选书源均已锁定');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = enabled ? '正在启用发现...' : '正在禁用发现...';
    try {
      const db = AppDatabase.getInstance();
      for (const source of selectedSources) {
        source.enabledExplore = enabled;
        await db.updateBookSourceListFields(source.bookSourceUrl, { enabledExplore: enabled ? 1 : 0 });
      }
      await ExploreResultCache.invalidateSources(getContext(this),
        selectedSources.map((source: BookSource): string => source.bookSourceUrl));
      this.reapplySourceFiltersPreservingViewport();
      HdsFeedback.showToast(`已${enabled ? '启用' : '禁用'} ${selectedSources.length} 个书源的发现`);
    } catch (e) {
      console.error('批量更新发现状态失败:', e);
      HdsFeedback.showToast('批量操作失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async batchSetLocked(locked: boolean): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const selectedSources = this.getSelectedSources()
      .filter((source: BookSource) => source.isLocked !== locked);
    if (selectedSources.length === 0) {
      HdsFeedback.showToast(locked ? '所选书源均已锁定' : '所选书源均已解锁');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = locked ? '正在锁定书源...' : '正在解锁书源...';
    try {
      const db = AppDatabase.getInstance();
      for (const source of selectedSources) {
        await db.setBookSourceLocked(source.bookSourceUrl, locked);
        source.isLocked = locked;
      }
      this.reapplySourceFiltersPreservingViewport();
      HdsFeedback.showToast(`已${locked ? '锁定' : '解锁'} ${selectedSources.length} 个书源`);
    } catch (e) {
      console.error(`批量${locked ? '锁定' : '解锁'}书源失败:`, e);
      await this.loadSources();
      HdsFeedback.showToast(`批量${locked ? '锁定' : '解锁'}失败`);
    } finally {
      this.isBatchOperating = false;
    }
  }

  async batchDeleteSelectedSources(): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const selectedUrls = this.getSelectedMutableSources().map((source: BookSource) => source.bookSourceUrl);
    if (selectedUrls.length === 0) {
      HdsFeedback.showToast('所选书源均已锁定');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = '正在删除书源...';
    try {
      const db = AppDatabase.getInstance();
      for (const url of selectedUrls) {
        await db.deleteBookSource(url);
      }
      await ExploreResultCache.invalidateSources(getContext(this), selectedUrls);
      // 先关掉进度框露出列表，选中的书源在多选状态下消散、补位；条目 key 带多选状态，补位放完再退出多选并重读。
      this.isBatchOperating = false;
      await this.dissolveSources(selectedUrls);
      this.selectedSourceUrls = [];
      await sleepMs(ListDissolve.CLOSE_MS + 40);
      this.selectionMode = false;
      // 原位重读：普通重读会先切到“加载中”占位，补位刚放完列表会整个闪一下。
      await this.loadSources(true);
      HdsFeedback.showToast(`已删除 ${selectedUrls.length} 个书源`);
    } catch (e) {
      console.error('批量删除书源失败:', e);
      HdsFeedback.showToast('批量删除失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async updateSource(source: BookSource) {
    try {
      const db = AppDatabase.getInstance();
      await db.updateBookSourceListFields(source.bookSourceUrl, {
        bookSourceGroup: source.bookSourceGroup || '',
        enabled: source.enabled ? 1 : 0,
        enabledExplore: source.enabledExplore ? 1 : 0
      });
    } catch (e) {
      console.error('更新书源失败:', e);
    }
  }

  openCheckOptions(): void {
    if (this.selectionMode) {
      return;
    }
    if (this.isCheckingSources) {
      HdsFeedback.showToast('正在校验中');
      return;
    }
    this.showCheckOptionsDialog = true;
  }

  async startCheckEnabledSources(action: string = 'none'): Promise<void> {
    if (this.selectionMode) {
      return;
    }
    if (this.isCheckingSources) {
      HdsFeedback.showToast('正在校验中');
      return;
    }

    this.checkInvalidAction = action === 'disable' || action === 'delete' ? action : 'none';
    this.showCheckOptionsDialog = false;

    // 只取列表字段，完整书源在校验轮到时再读，见 loadSourceForCheck。
    const summaries = await AppDatabase.getInstance().getBookSourceSummaries();
    const enabledSources = summaries.filter((source: BookSource) => source.enabled);
    if (enabledSources.length === 0) {
      HdsFeedback.showToast('暂无启用书源');
      return;
    }

    await this.startCheckSources(enabledSources, action);
  }

  async checkActionSource(): Promise<void> {
    const summary = this.actionSource();
    this.closeSourceActions();
    if (!summary) {
      HdsFeedback.showToast('书源不存在');
      return;
    }
    if (this.isCheckingSources) {
      HdsFeedback.showToast('正在校验中');
      return;
    }
    const source = await AppDatabase.getInstance().getBookSource(summary.bookSourceUrl);
    if (!source) {
      HdsFeedback.showToast('书源不存在');
      return;
    }
    await this.startCheckSources([source], 'none');
  }

  async checkSelectedSources(): Promise<void> {
    if (this.isCheckingSources) {
      HdsFeedback.showToast('正在校验中');
      return;
    }
    const selectedUrls = new Set<string>(this.selectedSourceUrls);
    if (selectedUrls.size === 0) {
      HdsFeedback.showToast('请先选择书源');
      return;
    }

    try {
      const summaries = await AppDatabase.getInstance().getBookSourceSummaries();
      const targetSources = summaries.filter((source: BookSource) => selectedUrls.has(source.bookSourceUrl));
      if (targetSources.length === 0) {
        HdsFeedback.showToast('所选书源不存在');
        return;
      }
      await this.startCheckSources(targetSources, 'none');
    } catch (e) {
      console.error('加载所选书源失败:', e);
      HdsFeedback.showToast('加载所选书源失败');
    }
  }

  async startCheckSources(targetSources: BookSource[], action: string = 'none'): Promise<void> {
    if (targetSources.length === 0) {
      return;
    }

    const taskSerial = ++this.checkTaskSerial;
    const validationMode = this.checkValidationMode;
    this.checkInvalidAction = validationMode === 'search' && (action === 'disable' || action === 'delete') ?
      action : 'none';
    this.showCheckOptionsDialog = false;
    this.showCheckDialog = true;
    this.isCheckingSources = true;
    this.checkBackgroundMode = false;
    this.checkDone = 0;
    this.checkTotal = targetSources.length;
    this.checkOkCount = 0;
    this.checkFailedCount = 0;
    this.checkNoResultCount = 0;
    this.checkNeedVerificationCount = 0;
    this.checkTemporaryErrorCount = 0;
    this.checkBadUrls = [];
    this.checkResultDetails = [];
    this.checkTlsTrustHosts = [];
    this.checkTlsRetrySourceUrls = [];
    this.resetCheckedSourceUiUpdates();
    this.checkAutoHandledCount = 0;
    this.checkStatus = validationMode === 'exploreReading' ?
      `准备检查 ${targetSources.length} 个书源的发现/阅读链路` : `准备校验 ${targetSources.length} 个书源`;
    this.checkNotificationLastAt = 0;
    this.checkCancelAgent = null;
    await this.ensureBookSourceCheckCancelSubscriber();
    if (taskSerial !== this.checkTaskSerial || !this.isCheckingSources) {
      return;
    }
    // 一开始就申请后台任务：没点“后台”直接回桌面时，应用不会被冻住、校验停在半路。只校验一个书源时不申请，免得通知栏闪一下。
    if (targetSources.length > 1) {
      await this.startBookSourceCheckBackgroundRunning();
      if (taskSerial !== this.checkTaskSerial || !this.isCheckingSources) {
        return;
      }
    }
    const loadSource = (summary: BookSource): Promise<BookSource | null> => this.loadSourceForCheck(summary);

    try {
      if (validationMode === 'exploreReading') {
        const validator = new ExploreReadingValidator();
        this.checkExploreValidator = validator;
        await validator.validateSources(targetSources, (progress: ExploreReadingValidationProgress): void => {
          if (taskSerial !== this.checkTaskSerial || !this.isCheckingSources) {
            return;
          }
          this.checkDone = progress.done;
          this.checkTotal = progress.total;
          this.checkStatus = `${progress.sourceName} · ${progress.stage}（${progress.done}/${progress.total}）`;
          if (this.checkBackgroundMode) {
            this.publishBookSourceCheckProgress(false).catch((e: Error) => {
              console.warn('更新书源发现/阅读校验通知失败:', e);
            });
          }
        }, async (source: BookSource, result: ExploreReadingValidationResult): Promise<void> => {
          if (taskSerial !== this.checkTaskSerial || !this.isCheckingSources) return;
          await this.handleExploreReadingCompletion(source, result);
        }, loadSource);
      } else {
        const coordinator = new SearchCoordinator(SearchExploreSettingsStore.getSearchConcurrency());
        this.checkCoordinator = coordinator;
        await coordinator.search(BOOK_SOURCE_CHECK_KEYWORD, (progress: SearchProgress) => {
          if (taskSerial !== this.checkTaskSerial || !this.isCheckingSources) {
            return;
          }
          this.checkDone = progress.done;
          this.checkTotal = progress.total;
          this.checkStatus = this.formatCheckProgressStatus(progress);
          if (this.checkBackgroundMode) {
            this.publishBookSourceCheckProgress(false).catch((e: Error) => {
              console.warn('更新书源校验通知失败:', e);
            });
          }
        }, {
          onSourceComplete: async (source: BookSource, result: SearchSourceResult) => {
            if (taskSerial !== this.checkTaskSerial || !this.isCheckingSources) {
              return;
            }
            await this.handleCheckedSourceCompletion(source, result);
          },
          targetSources: targetSources,
          loadSource: loadSource,
          validationOnly: true
        });
      }

      if (taskSerial !== this.checkTaskSerial) {
        return;
      }
      this.flushCheckedSourceUiUpdates();
      this.checkDone = targetSources.length;
      this.checkTotal = targetSources.length;
      this.checkStatus = this.checkResultText();
    } catch (e) {
      if (taskSerial !== this.checkTaskSerial) {
        return;
      }
      console.error('校验书源失败:', e);
      this.checkStatus = '校验失败，请稍后重试';
      HdsFeedback.showToast('校验失败');
    } finally {
      if (taskSerial !== this.checkTaskSerial) {
        return;
      }
      this.flushCheckedSourceUiUpdates();
      await this.checkStatusWrite;
      const finishedInBackground = this.checkBackgroundMode;
      this.checkCoordinator = null;
      this.checkExploreValidator = null;
      this.isCheckingSources = false;
      if (this.checkInvalidAction !== 'none') {
        await this.loadSources();
      }
      if (finishedInBackground) {
        await this.publishBookSourceCheckNotification('书源校验完成', this.checkResultText(), false);
      }
      this.checkBackgroundMode = false;
      await this.stopBookSourceCheckBackgroundRunning();
      if (!this.pageVisible) {
        this.releaseBookSourceCheckCancelSubscriber();
      }
    }
  }

  /**
   * 校验列表里是只带列表字段的轻量记录，轮到某个书源时才读完整规则和脚本库，校验完就丢掉。
   * 书源在校验中途被删了返回 null，校验跳过它。
   */
  async loadSourceForCheck(summary: BookSource): Promise<BookSource | null> {
    return await AppDatabase.getInstance().getBookSource(summary.bookSourceUrl);
  }

  cancelBookSourceCheck(showToast: boolean): void {
    if (!this.isCheckingSources) {
      return;
    }
    const wasBackground = this.checkBackgroundMode;
    this.checkTaskSerial++;
    if (this.checkCoordinator) {
      this.checkCoordinator.cancel();
      this.checkCoordinator = null;
    }
    if (this.checkExploreValidator) {
      this.checkExploreValidator.cancel();
      this.checkExploreValidator = null;
    }
    this.flushCheckedSourceUiUpdates();
    this.isCheckingSources = false;
    this.checkBackgroundMode = false;
    this.checkStatus = `校验已取消（${this.checkDone}/${this.checkTotal}）`;
    if (showToast) {
      HdsFeedback.showToast('已停止书源校验');
    }
    if (this.checkInvalidAction !== 'none') {
      this.loadSources().catch((e: Error) => {
        console.warn('取消校验后刷新书源失败:', e);
      });
    }
    if (wasBackground) {
      this.publishBookSourceCheckNotification('书源校验已取消', this.bookSourceCheckProgressText(), false)
        .catch((e: Error) => {
          console.warn('更新书源校验取消通知失败:', e);
        });
    }
    this.stopBookSourceCheckBackgroundRunning().catch((e: Error) => {
      console.warn('停止书源校验后台任务失败:', e);
    });
    if (!this.pageVisible) {
      this.releaseBookSourceCheckCancelSubscriber();
    }
  }

  async continueBookSourceCheckInBackground(): Promise<void> {
    if (!this.isCheckingSources) {
      return;
    }
    this.checkBackgroundMode = true;
    this.showCheckDialog = false;
    HdsFeedback.showToast('书源校验将在后台继续，可在通知栏取消');
    await this.startBookSourceCheckBackgroundRunning();
    await this.requestBookSourceCheckNotificationEnabled();
    if (this.isCheckingSources && this.checkBackgroundMode) {
      await this.publishBookSourceCheckProgress(true);
    }
  }

  bookSourceCheckProgressText(): string {
    const total = Math.max(0, this.checkTotal);
    if (total === 0) {
      return '正在准备校验书源（0%）';
    }
    const done = Math.max(0, Math.min(this.checkDone, total));
    const percent = Math.floor((done / total) * 100);
    return `已校验 ${done}/${total}（${percent}%）`;
  }

  async publishBookSourceCheckProgress(force: boolean): Promise<void> {
    const now = Date.now();
    if (!force && now - this.checkNotificationLastAt < BOOK_SOURCE_CHECK_NOTIFICATION_INTERVAL_MS) {
      return;
    }
    this.checkNotificationLastAt = now;
    await this.publishBookSourceCheckNotification(
      this.checkStatus || '书源校验后台进行中',
      this.bookSourceCheckProgressText(),
      true
    );
  }

  async publishBookSourceCheckNotification(text: string, additionalText: string, ongoing: boolean): Promise<void> {
    try {
      const request: notificationManager.NotificationRequest = {
        id: BOOK_SOURCE_CHECK_NOTIFICATION_ID,
        label: 'book_source_check',
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        isOngoing: ongoing,
        tapDismissed: false,
        isAlertOnce: true,
        wantAgent: await this.getBookSourceCheckOpenWantAgent(),
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '书源校验',
            text: text,
            additionalText: additionalText
          }
        }
      };
      if (ongoing) {
        request.actionButtons = [{
          title: '取消',
          wantAgent: await this.getBookSourceCheckCancelWantAgent()
        }];
      } else {
        request.autoDeletedTime = Date.now() + 5000;
      }
      await notificationManager.publish(request);
    } catch (e) {
      console.warn('发布书源校验通知失败:', e);
    }
  }

  async requestBookSourceCheckNotificationEnabled(): Promise<void> {
    try {
      if (await notificationManager.isNotificationEnabled()) {
        return;
      }
      await notificationManager.requestEnableNotification(getContext(this) as common.UIAbilityContext);
    } catch (e) {
      console.warn('请求书源校验通知权限失败:', e);
    }
  }

  async getBookSourceCheckOpenWantAgent(): Promise<WantAgent> {
    const context = getContext(this) as common.UIAbilityContext;
    return await wantAgent.getWantAgent({
      wants: [{
        bundleName: context.abilityInfo.bundleName,
        abilityName: 'EntryAbility',
        parameters: {
          bookSourceCheckAction: 'open'
        }
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 2702,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
  }

  async getBookSourceCheckCancelWantAgent(): Promise<WantAgent> {
    if (this.checkCancelAgent) {
      return this.checkCancelAgent;
    }
    this.checkCancelAgent = await wantAgent.getWantAgent({
      wants: [{
        action: BOOK_SOURCE_CHECK_CANCEL_EVENT
      }],
      actionType: wantAgent.OperationType.SEND_COMMON_EVENT,
      requestCode: 2703,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    return this.checkCancelAgent;
  }

  async ensureBookSourceCheckCancelSubscriber(): Promise<void> {
    if (this.checkCancelSubscriber) {
      return;
    }
    try {
      const subscriber = await commonEventManager.createSubscriber({
        events: [BOOK_SOURCE_CHECK_CANCEL_EVENT]
      });
      this.checkCancelSubscriber = subscriber;
      commonEventManager.subscribe(subscriber,
        (error: Error | null, _data: commonEventManager.CommonEventData) => {
          if (error) {
            console.warn('接收书源校验取消事件失败:', error);
            return;
          }
          this.cancelBookSourceCheck(false);
        });
    } catch (e) {
      console.warn('注册书源校验取消事件失败:', e);
    }
  }

  releaseBookSourceCheckCancelSubscriber(): void {
    if (!this.checkCancelSubscriber) {
      return;
    }
    const subscriber = this.checkCancelSubscriber;
    this.checkCancelSubscriber = null;
    commonEventManager.unsubscribe(subscriber, (error: Error | null) => {
      if (error) {
        console.warn('注销书源校验取消事件失败:', error);
      }
    });
  }

  async startBookSourceCheckBackgroundRunning(): Promise<void> {
    if (this.checkBackgroundRunning) {
      return;
    }
    try {
      const agent = await this.getBookSourceCheckOpenWantAgent();
      // 没申请到时登记仍然保留，许可那边会自己重试。
      this.checkBackgroundRunning = true;
      await BackgroundPermit.acquire(getContext(this) as common.UIAbilityContext, 'source-check', 'dataTransfer', agent);
    } catch (e) {
      console.warn('启动书源校验后台任务失败:', e);
    }
  }

  async stopBookSourceCheckBackgroundRunning(): Promise<void> {
    if (!this.checkBackgroundRunning) {
      return;
    }
    this.checkBackgroundRunning = false;
    try {
      await BackgroundPermit.release('source-check');
    } catch (e) {
      console.warn('停止书源校验后台任务失败:', e);
    }
  }

  async handleExploreReadingCompletion(source: BookSource, result: ExploreReadingValidationResult): Promise<void> {
    const compatibleResult: SearchSourceResult = {
      books: [],
      validationStatus: result.validationStatus,
      reason: result.reason
    };
    await this.handleCheckedSourceCompletion(source, compatibleResult, true);
  }

  async handleCheckedSourceCompletion(source: BookSource, result: SearchSourceResult,
    includePassedDetail: boolean = false): Promise<void> {
    source.validationStatus = result.validationStatus;
    this.recordCertificateTrustCandidate(source, result.reason || '');
    let detail = '';
    if (source.validationStatus !== BookSource.VALIDATION_PASSED || includePassedDetail) {
      const sourceName = source.bookSourceName || source.bookSourceUrl;
      detail = result.reason ?
        `${sourceName}：${this.sourceValidationStatusLabel(source.validationStatus)}（${result.reason}）` :
        `${sourceName}：${this.sourceValidationStatusLabel(source.validationStatus)}`;
    }
    this.queueCheckedSourceUiUpdate(source.bookSourceUrl, source.validationStatus, detail);
    if (source.validationStatus === BookSource.VALIDATION_PASSED) {
      this.checkOkCount++;
      return;
    }
    if (source.validationStatus === BookSource.VALIDATION_FAILED) {
      this.checkFailedCount++;
    } else if (source.validationStatus === BookSource.VALIDATION_NO_RESULTS) {
      this.checkNoResultCount++;
    } else if (source.validationStatus === BookSource.VALIDATION_NEEDS_VERIFICATION) {
      this.checkNeedVerificationCount++;
    } else if (source.validationStatus === BookSource.VALIDATION_TEMPORARY_ERROR) {
      this.checkTemporaryErrorCount++;
    }
    if (source.validationStatus !== BookSource.VALIDATION_FAILED) {
      return;
    }
    if (!this.checkBadUrls.includes(source.bookSourceUrl)) {
      this.checkBadUrls = [...this.checkBadUrls, source.bookSourceUrl];
    }
    if (this.checkInvalidAction === 'none') {
      return;
    }
    if (source.isLocked) {
      return;
    }

    try {
      const db = AppDatabase.getInstance();
      if (this.checkInvalidAction === 'disable') {
        source.enabled = false;
        source.lastUpdateTime = Date.now();
        await db.updateBookSource(source);
        this.sources = this.sources.map((item: BookSource) =>
          item.bookSourceUrl === source.bookSourceUrl ? source : item);
      } else if (this.checkInvalidAction === 'delete') {
        await db.deleteBookSource(source.bookSourceUrl);
        await ExploreResultCache.invalidateSources(getContext(this), [source.bookSourceUrl]);
        this.sources = this.sources.filter((item: BookSource) => item.bookSourceUrl !== source.bookSourceUrl);
        this.allSources = this.allSources.filter((item: BookSource) => item.bookSourceUrl !== source.bookSourceUrl);
        this.visibleSources = this.visibleSources.filter(
          (item: BookSource) => item.bookSourceUrl !== source.bookSourceUrl);
      }
      this.checkAutoHandledCount++;
    } catch (e) {
      console.error(`自动${this.checkInvalidAction === 'delete' ? '删除' : '禁用'}无效书源失败:`, e);
    }
  }

  queueCheckedSourceUiUpdate(bookSourceUrl: string, validationStatus: number, detail: string): void {
    const update = new BookSourceCheckUiUpdate();
    update.bookSourceUrl = bookSourceUrl;
    update.validationStatus = validationStatus;
    update.detail = detail;
    this.checkUiUpdates.push(update);
    if (this.checkUiFlushTimer >= 0) return;
    this.checkUiFlushTimer = setTimeout(() => this.flushCheckedSourceUiUpdates(), 300);
  }

  /** 接在上一批之后写，前后两批不会乱序；写失败只记日志，界面上的状态照常更新。 */
  persistCheckedSourceStatuses(statusByUrl: Map<string, number>): void {
    this.checkStatusWrite = this.checkStatusWrite.then(async (): Promise<void> => {
      try {
        await AppDatabase.getInstance().updateBookSourceValidationStatuses(statusByUrl);
      } catch (e) {
        console.error('保存书源校验状态失败:', e);
      }
    });
  }

  resetCheckedSourceUiUpdates(): void {
    if (this.checkUiFlushTimer >= 0) clearTimeout(this.checkUiFlushTimer);
    this.checkUiFlushTimer = -1;
    this.checkUiUpdates = [];
  }

  flushCheckedSourceUiUpdates(): void {
    if (this.checkUiFlushTimer >= 0) clearTimeout(this.checkUiFlushTimer);
    this.checkUiFlushTimer = -1;
    if (this.checkUiUpdates.length === 0) return;
    const updates = this.checkUiUpdates;
    this.checkUiUpdates = [];
    const statusByUrl = new Map<string, number>();
    const details: string[] = [];
    for (const update of updates) {
      statusByUrl.set(update.bookSourceUrl, update.validationStatus);
      if (update.detail) details.push(update.detail);
    }
    this.persistCheckedSourceStatuses(statusByUrl);
    this.allSources = this.allSources.map((item: BookSource) => {
      const status = statusByUrl.get(item.bookSourceUrl);
      if (status === undefined) return item;
      item.validationStatus = status;
      return item;
    });
    if (details.length > 0) {
      this.checkResultDetails = this.checkResultDetails.concat(details);
    }
    if (this.sourceValidationFilter !== 'all') {
      this.applySourceFilters();
      this.sourceListDataSource.replace(this.visibleSources, true);
      return;
    }
    this.sources = this.sources.map((item: BookSource) => {
      const status = statusByUrl.get(item.bookSourceUrl);
      if (status !== undefined) item.validationStatus = status;
      return item;
    });
    this.visibleSources = this.visibleSources.map((item: BookSource) => {
      const status = statusByUrl.get(item.bookSourceUrl);
      if (status !== undefined) item.validationStatus = status;
      return item;
    });
    // 校验中每 300ms 刷一次：顺序没变，只重画状态变了的行；整表重载会让可见行和缓存行全部重建。
    this.sourceListDataSource.changed(statusByUrl);
  }

  checkSummaryText(): string {
    return `已校验 ${this.checkTotal} 个书源${this.checkAutoActionSummary()}`;
  }

  checkDialogStatusText(): string {
    if (this.isCheckingSources) return this.checkStatus || '准备中...';
    if (/^校验(?:失败|已取消)/.test(this.checkStatus || '')) return this.checkStatus;
    return this.checkResultText();
  }

  recordCertificateTrustCandidate(source: BookSource, reason: string): void {
    const host = TlsTrustStore.certificateErrorHost(reason, source.bookSourceUrl);
    if (!host || TlsTrustStore.isTrustedHost(host)) return;
    if (!this.checkTlsTrustHosts.includes(host)) {
      this.checkTlsTrustHosts = [...this.checkTlsTrustHosts, host];
    }
    if (!this.checkTlsRetrySourceUrls.includes(source.bookSourceUrl)) {
      this.checkTlsRetrySourceUrls = [...this.checkTlsRetrySourceUrls, source.bookSourceUrl];
    }
  }

  async trustCheckCertificateHostsAndRetry(): Promise<void> {
    if (this.isCheckingSources || this.checkTlsTrustHosts.length === 0) return;
    const hosts = [...this.checkTlsTrustHosts];
    const retryUrls = new Set<string>(this.checkTlsRetrySourceUrls);
    const confirmation = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '信任证书风险提示',
      message: `系统无法验证以下主机的身份：\n${hosts.join('\n')}\n\n` +
        '继续后，仅在本设备上对这些精确主机跳过证书校验。连接可能被冒充或监听；只有在你确认书源和网络可信时才继续。',
      buttons: [
        { text: '保持安全', color: this.subTextColor() },
        { text: '信任并重试', color: '#B26A00' }
      ]
    });
    if (confirmation.index !== 1) return;
    try {
      await TlsTrustStore.trustHosts(getContext(this) as common.UIAbilityContext, hosts);
      const allSources = await AppDatabase.getInstance().getAllBookSources();
      const retrySources = allSources.filter((source: BookSource) => retryUrls.has(source.bookSourceUrl));
      if (retrySources.length === 0) {
        HdsFeedback.showToast('已保存证书信任，但原书源已不存在');
        this.checkTlsTrustHosts = [];
        this.checkTlsRetrySourceUrls = [];
        return;
      }
      HdsFeedback.showToast(`已仅信任 ${hosts.length} 个主机，正在重新校验`);
      await this.startCheckSources(retrySources, 'none');
    } catch (e) {
      console.error('保存证书信任失败:', e);
      HdsFeedback.showToast('保存证书信任失败');
    }
  }

  formatCheckProgressStatus(progress: SearchProgress): string {
    const verifyText = progress.needVerification ? '；有书源需要网页验证' : '';
    return `已校验 ${progress.done}/${progress.total}${this.checkAutoActionSummary()}${verifyText}`;
  }

  checkAutoActionSummary(): string {
    if (this.checkInvalidAction === 'disable') {
      return `，已自动禁用 ${this.checkAutoHandledCount} 个`;
    }
    if (this.checkInvalidAction === 'delete') {
      return `，已自动删除 ${this.checkAutoHandledCount} 个`;
    }
    return '';
  }

  checkResultText(): string {
    if (this.checkTotal === 0) {
      return '没有需要校验的书源';
    }
    return `通过 ${this.checkOkCount}，失败 ${this.checkFailedCount}，无结果 ${this.checkNoResultCount}，` +
      `需要验证 ${this.checkNeedVerificationCount}，暂时异常 ${this.checkTemporaryErrorCount}` +
      this.checkAutoActionSummary();
  }

  async disableFailedCheckedSources(): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const lockedUrls = new Set(this.allSources.filter((source: BookSource) => source.isLocked)
      .map((source: BookSource) => source.bookSourceUrl));
    const failedUrls = this.checkBadUrls.filter((url: string) => !lockedUrls.has(url));
    if (failedUrls.length === 0) {
      HdsFeedback.showToast('明确失败的书源均已锁定，未执行禁用');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = '正在禁用书源...';
    try {
      const db = AppDatabase.getInstance();
      for (const url of failedUrls) {
        const source = await db.getBookSource(url);
        if (source) {
          source.enabled = false;
          source.lastUpdateTime = Date.now();
          await db.updateBookSource(source);
        }
      }
      const disabledCount = failedUrls.length;
      this.showCheckDialog = false;
      await this.loadSources();
      HdsFeedback.showToast(`已禁用 ${disabledCount} 个明确失败的书源`);
    } catch (e) {
      console.error('禁用异常书源失败:', e);
      HdsFeedback.showToast('禁用失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async deleteFailedCheckedSources(): Promise<void> {
    if (this.isBatchOperating) {
      return;
    }
    const lockedUrls = new Set(this.allSources.filter((source: BookSource) => source.isLocked)
      .map((source: BookSource) => source.bookSourceUrl));
    const failedUrls = this.checkBadUrls.filter((url: string) => !lockedUrls.has(url));
    if (failedUrls.length === 0) {
      HdsFeedback.showToast('明确失败的书源均已锁定，未执行删除');
      return;
    }

    this.isBatchOperating = true;
    this.batchOperationText = '正在删除书源...';
    try {
      const db = AppDatabase.getInstance();
      for (const url of failedUrls) {
        await db.deleteBookSource(url);
      }
      await ExploreResultCache.invalidateSources(getContext(this), failedUrls);
      this.checkBadUrls = [];
      this.showCheckDialog = false;
      this.isBatchOperating = false;
      await this.dissolveSources(failedUrls);
      await sleepMs(ListDissolve.CLOSE_MS + 40);
      await this.loadSources(true);
      HdsFeedback.showToast(`已删除 ${failedUrls.length} 个明确失败的书源`);
    } catch (e) {
      console.error('删除异常书源失败:', e);
      HdsFeedback.showToast('删除失败');
    } finally {
      this.isBatchOperating = false;
    }
  }

  async importFromFile() {
    try {
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = BOOK_SOURCE_IMPORT_MAX_FILES;
      options.fileSuffixFilters = ['JSON|.json', '文本|.txt'];
      const pickerResult: Array<string> = await selectDocuments(getContext(this), options);

      if (!pickerResult || pickerResult.length === 0) {
        return;
      }

      this.isImporting = true;
      if (pickerResult.length === 1) {
        const content = await this.readTextFile(pickerResult[0]);
        if (!content.trim()) {
          HdsFeedback.showToast('文件内容为空');
          return;
        }
        await this.importSourcesFromJson(content);
        return;
      }
      await this.importSourcesFromFiles(pickerResult);
    } catch (e) {
      console.error('从文件导入失败:', e);
      const errMsg = this.importErrorMessage(e as Object);
      HdsFeedback.showToast(`导入失败: ${errMsg}`);
    } finally {
      this.isImporting = false;
    }
  }

  // 多个文件合并成一次导入：坏文件只跳过并提示文件名，不影响其余文件。
  async importSourcesFromFiles(uris: string[]): Promise<void> {
    const sources: BookSource[] = [];
    const failedFiles: string[] = [];
    let nativeProblem = '';
    let nativeWarning = '';
    for (const uri of uris) {
      const name = this.importFileDisplayName(uri);
      try {
        const content = await this.readTextFile(uri);
        if (!content.trim()) {
          failedFiles.push(`${name}（内容为空）`);
          continue;
        }
        const result = this.parseImportSources(content);
        if (result.nativeProblem) {
          nativeProblem = result.nativeProblem;
        }
        if (result.nativeWarning && !nativeWarning) {
          nativeWarning = result.nativeWarning;
        }
        if (result.sources.length === 0 && !result.nativeProblem) {
          failedFiles.push(`${name}（无有效书源）`);
          continue;
        }
        for (const source of result.sources) {
          sources.push(source);
        }
      } catch (e) {
        console.error('读取书源文件失败:', name, e);
        failedFiles.push(`${name}（${this.importErrorMessage(e as Object)}）`);
      }
    }

    const notices: string[] = [];
    if (failedFiles.length > 0) {
      const shown = failedFiles.slice(0, 3).join('、');
      const more = failedFiles.length > 3 ? ` 等 ${failedFiles.length} 个文件` : '';
      notices.push(`已跳过 ${shown}${more}`);
    }
    if (nativeProblem) {
      notices.push(`原生书源未导入，${nativeProblem}`);
    }
    if (nativeWarning) {
      notices.push(`提示：${nativeWarning}`);
    }
    if (notices.length > 0) {
      HdsFeedback.showToast(notices.join('\n'));
    }
    if (sources.length === 0) {
      if (notices.length === 0) {
        HdsFeedback.showToast('未找到有效的书源');
      }
      return;
    }
    await this.presentImportedSources(sources);
  }

  importFileDisplayName(uri: string): string {
    const segment = uri.split('?')[0].split('/').pop() || uri;
    try {
      return decodeURIComponent(segment);
    } catch (e) {
      return segment;
    }
  }

  async handlePendingBookSourceImport(): Promise<void> {
    if (this.isImporting) return;
    const uri = AppStorage.get<string>('pendingBookSourceImportUri') || '';
    const onlineUrl = AppStorage.get<string>('pendingBookSourceImportUrl') || '';
    if (!uri && !onlineUrl) return;
    AppStorage.setOrCreate('pendingBookSourceImportUri', '');
    AppStorage.setOrCreate('pendingBookSourceImportUrl', '');
    this.isImporting = true;
    try {
      const content = onlineUrl ? await this.fetchImportUrlBody(onlineUrl) : await this.readTextFile(uri);
      if (!content.trim()) {
        HdsFeedback.showToast('文件内容为空');
        return;
      }
      await this.importSourcesFromJson(content);
    } catch (e) {
      console.error('打开 JSON 书源文件失败:', e);
      const message = this.importErrorMessage(e as Object);
      HdsFeedback.showToast(`导入失败: ${message}`);
    } finally {
      this.isImporting = false;
      if (AppStorage.get<string>('pendingBookSourceImportUri') ||
        AppStorage.get<string>('pendingBookSourceImportUrl')) {
        this.handlePendingBookSourceImport();
      }
    }
  }

  async exportSelectedSources(): Promise<void> {
    if (this.selectedSourceUrls.length === 0 || this.isBatchOperating) {
      HdsFeedback.showToast('请先选择书源');
      return;
    }
    const selectedLookup = this.getSelectedSourceUrlLookup();
    const selectedSummaries = this.sources.filter((source: BookSource) =>
      selectedLookup.has(source.bookSourceUrl));
    if (selectedSummaries.length === 0) {
      HdsFeedback.showToast('未找到可导出的书源');
      return;
    }

    try {
      const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      options.newFileNames = [`qingye-book-source-${this.exportTimestamp()}.json`];
      options.fileSuffixChoices = ['JSON 文件|.json'];
      const result = await saveDocuments(getContext(this), options);
      if (!result || result.length === 0) {
        return;
      }

      this.isBatchOperating = true;
      this.batchOperationText = '正在导出书源...';
      const selected: BookSource[] = [];
      const db = AppDatabase.getInstance();
      for (const summary of selectedSummaries) {
        const source = await db.getBookSource(summary.bookSourceUrl);
        if (source) selected.push(source);
      }
      const exported = selected.map((source: BookSource): Object => this.bookSourceExportObject(source));
      const json = JSON.stringify(exported, null, 2);
      await writeTextFile(getContext(this), result[0], json);
      HdsFeedback.showToast(`已导出 ${selected.length} 个书源`);
    } catch (e) {
      console.error('导出书源失败:', e);
      const message = e instanceof Error ? e.message : String(e);
      HdsFeedback.showToast(`导出失败: ${message}`);
    } finally {
      this.isBatchOperating = false;
      this.batchOperationText = '正在操作书源...';
    }
  }

  exportTimestamp(): string {
    const date = new Date();
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    return `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}-` +
      `${pad(date.getHours())}${pad(date.getMinutes())}`;
  }

  bookSourceExportObject(source: BookSource): Object {
    return BookSourceExport.toObject(source);
  }

  async readTextFile(filePath: string): Promise<string> {
    let file: fs.File | null = null;
    try {
      const stat = await fs.stat(filePath);
      if (stat.size <= 0) {
        return '';
      }
      if (stat.size > BOOK_SOURCE_IMPORT_FILE_LIMIT_BYTES) {
        throw new Error('文件过大，请选择 25MB 以内的书源文件');
      }

      file = await fs.open(filePath, fs.OpenMode.READ_ONLY);
      const buffer = new ArrayBuffer(stat.size);
      await fs.read(file.fd, buffer, { offset: 0, length: stat.size });
      const text = util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(buffer), { stream: false });
      return text.replace(/^\uFEFF/, '');
    } finally {
      if (file) {
        await fs.close(file);
      }
    }
  }

  async importFromUrl() {
    this.hideKeyboard();
    const url = this.importUrl.trim();
    if (!url) {
      HdsFeedback.showToast('请输入URL');
      return;
    }

    try {
      this.isImporting = true;
      const content = await this.fetchImportUrlBody(url);
      await this.importSourcesFromJson(content);
      this.showImportUrlDialog = false;
      this.importUrl = '';
    } catch (e) {
      console.error('从URL导入失败:', e);
      const errMsg = this.importErrorMessage(e as Object);
      HdsFeedback.showToast(`导入失败: ${errMsg}`);
    } finally {
      this.isImporting = false;
    }
  }

  async fetchImportUrlBody(url: string): Promise<string> {
    let lastError = '';
    let webFallbackError = '';
    const candidates = this.importUrlCandidates(url);
    const directAttempts = Math.min(BOOK_SOURCE_IMPORT_URL_RETRY_COUNT, candidates.length);
    for (let attempt = 0; attempt < directAttempts; attempt++) {
      const requestUrl = candidates[attempt];
      const response = await new HttpClient(BOOK_SOURCE_IMPORT_TIMEOUT_MS).execute({
        url: requestUrl,
        method: 'GET',
        headers: {
          'Accept': 'application/json,text/plain,*/*'
        },
        connectTimeout: BOOK_SOURCE_IMPORT_TIMEOUT_MS,
        readTimeout: BOOK_SOURCE_IMPORT_TIMEOUT_MS,
        maxResponseBytes: BOOK_SOURCE_IMPORT_FILE_LIMIT_BYTES
      });
      if (this.isValidBookSourceJson(response.body)) {
        return response.body.replace(/^\uFEFF/, '');
      }
      const reason = response.success ? '响应内容不是有效书源JSON' :
        (response.error || `HTTP ${response.statusCode}`);
      lastError = `${this.importUrlHost(requestUrl)}: ${reason}`;
      if (reason.includes('2300056') || reason.toLowerCase().includes('failed to receive data from the peer')) {
        break;
      }
      if (attempt + 1 < directAttempts) {
        await new Promise<void>((resolve) => setTimeout(resolve, (attempt + 1) * 300));
      }
    }

    const plainHttpUrl = candidates.find((candidate: string) => /^http:\/\//i.test(candidate));
    if (plainHttpUrl) {
      try {
        const body = await RawHttpTextClient.get(plainHttpUrl, BOOK_SOURCE_IMPORT_FILE_LIMIT_BYTES,
          BOOK_SOURCE_IMPORT_TIMEOUT_MS);
        if (this.isValidBookSourceJson(body)) return body.replace(/^\uFEFF/, '');
        lastError = `${this.importUrlHost(plainHttpUrl)}: TCP兜底响应不是有效书源JSON`;
      } catch (tcpError) {
        lastError = `${this.importUrlHost(plainHttpUrl)}: ${this.importErrorMessage(tcpError as Object)}`;
      }
    }

    const webCandidates = candidates.length > 0 ? candidates : [url];
    for (let attempt = 0; attempt < BOOK_SOURCE_WEB_IMPORT_RETRY_COUNT; attempt++) {
      const webRequestUrl = webCandidates[attempt % webCandidates.length];
      try {
        const body = await this.fetchImportUrlViaWeb(webRequestUrl);
        if (this.isValidBookSourceJson(body)) return body.replace(/^\uFEFF/, '');
        webFallbackError = '网页取数失败: 浏览器下载内容不是有效书源JSON';
        lastError = `${this.importUrlHost(webRequestUrl)}: ${webFallbackError}`;
      } catch (webError) {
        webFallbackError = `网页取数失败: ${this.importErrorMessage(webError as Object)}`;
        lastError = `${this.importUrlHost(webRequestUrl)}: ${webFallbackError}`;
      }
      if (attempt + 1 < BOOK_SOURCE_WEB_IMPORT_RETRY_COUNT) {
        await new Promise<void>((resolve) => setTimeout(resolve, (attempt + 1) * 350));
      }
    }

    for (const requestUrl of candidates) {
      try {
        const body = await this.fetchImportUrlViaDownload(requestUrl);
        if (this.isValidBookSourceJson(body)) return body.replace(/^\uFEFF/, '');
        lastError = `${this.importUrlHost(requestUrl)}: 下载内容不是有效书源JSON`;
      } catch (downloadError) {
        const downloadMessage = this.importErrorMessage(downloadError as Object);
        const combinedMessage = webFallbackError ? `${webFallbackError}；${downloadMessage}` : downloadMessage;
        lastError = `${this.importUrlHost(requestUrl)}: ${combinedMessage}`;
      }
    }
    throw new Error(lastError || '获取书源失败');
  }

  fetchImportUrlViaWeb(url: string): Promise<string> {
    const origin = this.importUrlOrigin(url);
    if (!origin) return Promise.reject(new Error('网页取数仅支持 HTTP/HTTPS 地址'));
    if (this.webImportResolve || this.webImportReject) {
      return Promise.reject(new Error('已有网页取数任务正在运行'));
    }
    this.webImportController = new webview.WebviewController();
    this.webImportTargetUrl = url;
    this.webImportStarted = false;
    return new Promise<string>((resolve, reject) => {
      this.webImportResolve = resolve;
      this.webImportReject = reject;
      this.webImportTimeoutId = setTimeout(() => {
        this.finishWebImport('', '浏览器内核下载超时');
      }, BOOK_SOURCE_IMPORT_TIMEOUT_MS);
      this.webImportActive = true;
    });
  }

  startWebImportDownload(): void {
    if (!this.webImportActive || this.webImportStarted || !this.webImportTargetUrl) return;
    this.webImportStarted = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const suffix = `${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
      this.webImportDownloadPath = `${context.cacheDir}/book_source_web_import_${suffix}.json`;
      const delegate = new webview.WebDownloadDelegate();
      delegate.onBeforeDownload((item: webview.WebDownloadItem): void => {
        if (!this.webImportActive) {
          try {
            item.cancel();
          } catch (_) {
          }
          return;
        }
        this.webImportDownloadItem = item;
        const totalBytes = item.getTotalBytes();
        if (totalBytes > BOOK_SOURCE_IMPORT_FILE_LIMIT_BYTES) {
          this.finishWebImport('', '浏览器下载文件过大，请使用 25MB 以内的书源文件');
          return;
        }
        try {
          item.start(this.webImportDownloadPath);
        } catch (startError) {
          this.finishWebImport('', `浏览器下载启动失败: ${this.importErrorMessage(startError as Object)}`);
        }
      });
      delegate.onDownloadFinish((item: webview.WebDownloadItem): void => {
        if (!this.webImportActive) return;
        const filePath = item.getFullPath() || this.webImportDownloadPath;
        this.readTextFile(filePath)
          .then((body: string): void => {
            this.finishWebImport(body);
          })
          .catch((readError: Object): void => {
            this.finishWebImport('', `读取浏览器下载文件失败: ${this.importErrorMessage(readError)}`);
          });
      });
      delegate.onDownloadFailed((item: webview.WebDownloadItem): void => {
        if (!this.webImportActive) return;
        this.finishWebImport('', `浏览器内核下载失败 (${item.getLastErrorCode()})`);
      });
      this.webImportDownloadDelegate = delegate;
      this.webImportController.setDownloadDelegate(delegate);
      // Navigate like a normal browser address-bar request. The server's attachment
      // response then naturally enters WebDownloadDelegate.
      this.webImportController.loadUrl(this.webImportTargetUrl);
    } catch (error) {
      this.finishWebImport('', `浏览器内核下载启动失败: ${this.importErrorMessage(error as Object)}`);
    }
  }

  finishWebImport(body: string = '', errorMessage: string = ''): void {
    if (!this.webImportResolve && !this.webImportReject) return;
    if (this.webImportTimeoutId >= 0) clearTimeout(this.webImportTimeoutId);
    if (errorMessage && this.webImportDownloadItem) {
      try {
        this.webImportDownloadItem.cancel();
      } catch (_) {
      }
    }
    const resolve = this.webImportResolve;
    const reject = this.webImportReject;
    const downloadPath = this.webImportDownloadPath;
    this.webImportResolve = null;
    this.webImportReject = null;
    this.webImportTimeoutId = -1;
    this.webImportStarted = false;
    this.webImportTargetUrl = '';
    this.webImportDownloadDelegate = null;
    this.webImportDownloadItem = null;
    this.webImportDownloadPath = '';
    this.webImportActive = false;
    if (downloadPath) {
      try {
        fs.unlinkSync(downloadPath);
      } catch (_) {
      }
    }
    if (errorMessage) {
      if (reject) reject(new Error(errorMessage));
    } else if (resolve) {
      resolve(body);
    }
  }

  async fetchImportUrlViaDownload(url: string): Promise<string> {
    const context = getContext(this) as common.UIAbilityContext;
    const suffix = `${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
    const filePath = `${context.cacheDir}/book_source_import_${suffix}.json`;
    let task: request.DownloadTask | null = null;
    try {
      task = await request.downloadFile(context, {
        url: url,
        header: {
          'Accept': 'application/json,text/plain,*/*',
          'User-Agent': 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) AppleWebKit/537.36 Safari/537.36'
        },
        enableMetered: true,
        enableRoaming: true,
        filePath: filePath,
        background: false,
        title: '导入书源'
      });
      await this.waitForImportDownload(task);
      return await this.readTextFile(filePath);
    } finally {
      if (task) {
        try {
          await task.delete();
        } catch (_) {
        }
      }
      try {
        fs.unlinkSync(filePath);
      } catch (_) {
      }
    }
  }

  waitForImportDownload(task: request.DownloadTask): Promise<void> {
    return new Promise<void>((resolve, reject) => {
      let settled = false;
      const finish = (errorMessage: string = ''): void => {
        if (settled) return;
        settled = true;
        clearTimeout(timeoutId);
        try {
          task.off('complete', onComplete);
          task.off('fail', onFail);
        } catch (_) {
        }
        if (errorMessage) reject(new Error(errorMessage));
        else resolve();
      };
      const onComplete = (): void => finish();
      const onFail = (errorCode: number): void => finish(this.downloadServiceErrorMessage(errorCode));
      const timeoutId = setTimeout(() => finish('下载服务超时'), BOOK_SOURCE_IMPORT_TIMEOUT_MS);
      try {
        task.on('complete', onComplete);
        task.on('fail', onFail);
      } catch (subscribeError) {
        finish(this.importErrorMessage(subscribeError as Object));
        return;
      }
      task.query().then((info: request.DownloadInfo): void => {
        if (info.status === request.SESSION_SUCCESSFUL) finish();
        else if (info.status === request.SESSION_FAILED) finish(this.downloadServiceErrorMessage(info.failedReason));
      }).catch((queryError: Object): void => {
        if (!settled) console.warn('查询书源下载状态失败:', queryError);
      });
    });
  }

  downloadServiceErrorMessage(errorCode: number): string {
    if (errorCode === 8) return '下载服务未知错误 (8)';
    return `下载服务失败 (${errorCode})`;
  }

  importUrlCandidates(url: string): string[] {
    const raw = (url || '').trim();
    if (!raw) return [];
    const candidates: string[] = [raw];
    if (/^http:\/\//i.test(raw)) {
      const secure = `https://${raw.substring('http://'.length)}`;
      if (!candidates.includes(secure)) candidates.push(secure);
    }
    return candidates;
  }

  importUrlHost(url: string): string {
    const match = (url || '').match(/^https?:\/\/([^/?#]+)/i);
    return match ? match[1] : '书源地址';
  }

  importUrlOrigin(url: string): string {
    const match = (url || '').match(/^(https?:\/\/[^/?#]+)/i);
    return match ? match[1] : '';
  }

  looksLikeBookSourceJson(body: string): boolean {
    const text = (body || '').replace(/^\uFEFF/, '').replace(/^\s+/, '');
    return text.startsWith('[') || text.startsWith('{');
  }

  isValidBookSourceJson(body: string): boolean {
    if (!this.looksLikeBookSourceJson(body)) return false;
    try {
      const parsed = JSON.parse((body || '').replace(/^\uFEFF/, '')) as Object;
      return Array.isArray(parsed) || (!!parsed && typeof parsed === 'object');
    } catch (_) {
      return false;
    }
  }

  hideKeyboard(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (_) {
    }
  }

  importErrorMessage(error: Object): string {
    if (error instanceof Error && this.isReadableErrorText(error.message)) return error.message;
    if (typeof error === 'string' && this.isReadableErrorText(error as string)) return error as string;
    if (error && typeof error === 'object') {
      const record = error as Record<string, Object>;
      const rawMessage = record['message'] || record['msg'] || record['reason'];
      let message = typeof rawMessage === 'string' ? (rawMessage as string).trim() : '';
      if (!this.isReadableErrorText(message) && rawMessage && typeof rawMessage === 'object') {
        const nested = rawMessage as Record<string, Object>;
        message = String(nested['message'] || nested['msg'] || nested['reason'] || '').trim();
      }
      const code = String(record['code'] || record['errorCode'] || '').trim();
      if (this.isReadableErrorText(message)) return code ? `${message} (${code})` : message;
      try {
        const json = JSON.stringify(error);
        if (json && json !== '{}') return json;
      } catch (_) {
      }
    }
    const fallback = String(error || '').trim();
    return this.isReadableErrorText(fallback) ? fallback : '未知错误';
  }

  isReadableErrorText(value: string): boolean {
    const text = (value || '').trim().toLowerCase();
    return !!text && !text.includes('[object object]') && text !== 'object object' && text !== '{}';
  }

  async importSourcesFromJson(json: string) {
    try {
      const result = this.parseImportSources(json);
      if (result.nativeProblem) {
        HdsFeedback.showToast(`原生书源未导入，${result.nativeProblem}`);
        if (result.sources.length === 0) return;
      } else if (result.nativeWarning) {
        HdsFeedback.showToast(`提示：${result.nativeWarning}`);
      }
      await this.presentImportedSources(result.sources);
    } catch (e) {
      console.error('解析书源失败:', e);
      const errMsg = this.importErrorMessage(e as Object);
      HdsFeedback.showToast(`书源格式错误: ${errMsg}`);
    }
  }

  // 只解析不落库；JSON 本身不合法时直接抛出，由调用方决定怎么提示。
  parseImportSources(json: string): BookSourceImportParseResult {
    console.log('开始解析JSON，长度:', json.length);
    const result = new BookSourceImportParseResult();

    const parsed: Object = JSON.parse(json);
    console.log('JSON解析成功，类型:', typeof parsed);

    // 处理 {"value": [...]} 结构
    let items: Record<string, Object>[] = [];
    if (Array.isArray(parsed)) {
      items = parsed as Record<string, Object>[];
    } else if (typeof parsed === 'object') {
      const obj = parsed as Record<string, Object>;
      if (Array.isArray(obj['value'])) {
        items = obj['value'] as Record<string, Object>[];
      } else if (obj['bookSourceUrl'] || NativeSourceSpec.isDefinitionObject(obj)) {
        items = [obj];
      }
    }

    console.log('待解析书源数量:', items.length);

    for (const item of items) {
      if (NativeSourceSpec.isDefinitionObject(item)) {
        // 原生书源在导入时就完成整份校验，写法有误的直接给出原因，不留到使用时才失败。
        try {
          result.sources.push(NativeSourceService.importObject(item));
          const warnings = NativeSourceSpec.warningsOf(item);
          if (warnings.length > 0 && !result.nativeWarning) {
            result.nativeWarning = `${String(item['name'] || '原生书源')}：${warnings[0]}` +
              (warnings.length > 1 ? `（另有 ${warnings.length - 1} 条，可在编辑页「校验」查看）` : '');
          }
        } catch (e) {
          result.nativeProblem = `${String(item['name'] || '原生书源')}：${(e as Error).message || '定义不合法'}`;
        }
        continue;
      }
      const source = this.parseBookSource(item);
      if (source.bookSourceUrl) {
        result.sources.push(source);
      }
    }
    console.log('解析到书源数量:', result.sources.length);
    return result;
  }

  async presentImportedSources(parsedSources: BookSource[]): Promise<void> {
    // 同地址只保留最后出现的一条，否则选择框按地址勾选时会对不上数量。
    const byUrl = new Map<string, BookSource>();
    for (const source of parsedSources) {
      byUrl.delete(source.bookSourceUrl);
      byUrl.set(source.bookSourceUrl, source);
    }
    const sources = Array.from(byUrl.values());

    if (sources.length === 0) {
      HdsFeedback.showToast('未找到有效的书源');
      return;
    }

    // Multiple sources require an explicit choice so a large import does not
    // unexpectedly add every source to the local database.
    if (sources.length > 1) {
      this.pendingImportSources = sources;
      this.importSourceDataSource.replace(sources, true);
      this.importSelectedUrls = new Set<string>(sources.map((source: BookSource) => source.bookSourceUrl));
      this.importSelectionRevision++;
      this.openImportSourceSelectionDialog();
      return;
    }

    let keepGroups = true;
    if (this.importSourceGroupNames(sources).length > 0) {
      // 单个书源不经过选择框，单独问一次；先收起“正在导入”框，免得两个框叠在一起。
      const wasImporting = this.isImporting;
      this.isImporting = false;
      const choice = await this.askKeepImportSourceGroups(sources);
      if (choice === null) return;
      this.isImporting = wasImporting;
      keepGroups = choice;
    }
    await this.persistImportedSources(sources, keepGroups);
  }

  // 书源里自带的分组名（去重、去空白），用来判断要不要问“是否保留分组”。
  importSourceGroupNames(sources: BookSource[]): string[] {
    const groups: string[] = [];
    for (const source of sources) {
      const group = (source.bookSourceGroup || '').trim();
      if (group && !groups.includes(group)) {
        groups.push(group);
      }
    }
    return groups;
  }

  importSourceGroupSummary(sources: BookSource[]): string {
    const groups = this.importSourceGroupNames(sources);
    const localGroups = new Set<string>(this.sourceGroupsFromSources().concat(this.sourceGroups));
    const newCount = groups.filter((group: string) => !localGroups.has(group)).length;
    const shown = groups.slice(0, 3).map((group: string) => `「${group}」`).join('');
    const more = groups.length > 3 ? ` 等 ${groups.length} 个分组` : '';
    const newText = newCount > 0 ? `，其中 ${newCount} 个是新分组` : '';
    return `${shown}${more}${newText}；不保留时，已有书源沿用本地分组，新书源不分组`;
  }

  // 返回 null 表示用户取消了这次导入。
  async askKeepImportSourceGroups(sources: BookSource[]): Promise<boolean | null> {
    try {
      const confirmation = await ThemedDialog.showDialog(this.getUIContext(), {
        title: '保留原分组？',
        message: `书源自带分组 ${this.importSourceGroupSummary(sources)}。`,
        buttons: [
          { text: '不保留', color: this.subTextColor() },
          { text: '保留', color: this.accentColor() }
        ]
      });
      this.importKeepSourceGroups = confirmation.index === 1;
      return this.importKeepSourceGroups;
    } catch (e) {
      return null;
    }
  }

  async persistImportedSources(sources: BookSource[], keepGroups: boolean = true): Promise<void> {
    const db = AppDatabase.getInstance();
    await db.initWithContext(getContext(this));
    if (!keepGroups) {
      // 不沿用文件里的分组：覆盖已有书源时保留用户在本地设的分组，新书源放进未分组。
      const localGroups = new Map<string, string>();
      for (const local of this.allSources) {
        localGroups.set(local.bookSourceUrl, local.bookSourceGroup || '');
      }
      for (const source of sources) {
        source.bookSourceGroup = localGroups.get(source.bookSourceUrl) ?? '';
      }
    }
    let importCount = 0;
    let failedCount = 0;
    let lockedCount = 0;
    let lastInsertError = '';
    const storedUrls: string[] = [];
    // 整批新书源排在置顶书源之后，并保持文件里的先后顺序。
    const reservedOrders = await db.reserveTopBookSourceOrders(sources
      .filter((source: BookSource) => !!source.bookSourceUrl && !!source.bookSourceName)
      .map((source: BookSource) => source.bookSourceUrl));
    for (const source of sources) {
      if (source.bookSourceUrl && source.bookSourceName) {
        try {
          const reservedOrder = reservedOrders.get(source.bookSourceUrl);
          const stored = await db.insertBookSource(source, reservedOrder === undefined ? -1 : reservedOrder);
          if (stored) {
            storedUrls.push(source.bookSourceUrl);
            if (!await this.verifyImportedBookSource(db, source)) {
              throw new Error('写入后校验失败，书源内容未完整保存');
            }
            importCount++;
          } else {
            lockedCount++;
          }
        } catch (insertErr) {
          failedCount++;
          lastInsertError = this.importErrorMessage(insertErr as Object);
          console.error('插入书源失败:', source.bookSourceName, insertErr);
        }
      }
    }

    // 同地址书源被覆盖或重新导入后，旧的发现结果不能继续命中。
    await ExploreResultCache.invalidateSources(getContext(this), storedUrls);
    if (importCount === 0) {
      if (lockedCount > 0 && failedCount === 0) {
        HdsFeedback.showToast(`未导入：${lockedCount} 个同地址书源已锁定，请先解锁后重试`);
        return;
      }
      throw new Error(lastInsertError || '书源未能写入本地数据库');
    }

    const loginCount = sources.filter((source: BookSource) => this.sourceNeedsLogin(source)).length;
    const loginMessage = loginCount > 0 ? `，其中 ${loginCount} 个需要登录` : '';
    const failedMessage = failedCount > 0 ? `，${failedCount} 个失败` : '';
    const lockedMessage = lockedCount > 0 ? `，${lockedCount} 个已锁定未覆盖` : '';
    HdsFeedback.showToast(`成功导入 ${importCount} 个书源${failedMessage}${lockedMessage}${loginMessage}`);
    await this.loadSources();
  }

  /** 读 importSelectionRevision 让调用处随勾选变化刷新；按地址查 Set，不随书源数变慢。 */
  isImportSourceSelected(source: BookSource): boolean {
    return this.importSelectionRevision >= 0 && this.importSelectedUrls.has(source.bookSourceUrl);
  }

  importSelectedCount(): number {
    return this.importSelectionRevision >= 0 ? this.importSelectedUrls.size : 0;
  }

  setImportSourceSelected(source: BookSource, selected: boolean): void {
    const url = source.bookSourceUrl;
    if (selected === this.importSelectedUrls.has(url)) return;
    if (selected) {
      this.importSelectedUrls.add(url);
    } else {
      this.importSelectedUrls.delete(url);
    }
    this.importSelectionRevision++;
  }

  areAllImportSourcesSelected(): boolean {
    return this.pendingImportSources.length > 0 && this.importSelectedCount() === this.pendingImportSources.length;
  }

  selectAllImportSources(selected: boolean): void {
    this.importSelectedUrls = selected ?
      new Set<string>(this.pendingImportSources.map((source: BookSource) => source.bookSourceUrl)) : new Set<string>();
    this.importSelectionRevision++;
  }

  cancelImportSourceSelection(): void {
    this.showImportSourceSelectionDialog = false;
    this.pendingImportSources = [];
    this.importSourceDataSource.replace([], true);
    this.importSelectedUrls = new Set<string>();
    this.importSelectionRevision++;
  }

  async confirmImportSourceSelection(): Promise<void> {
    if (this.importSelectedUrls.size === 0 || this.isImporting) return;
    const selected = this.pendingImportSources.filter((source: BookSource) =>
      this.importSelectedUrls.has(source.bookSourceUrl));
    if (selected.length === 0) return;
    this.isImporting = true;
    try {
      const keepGroups = this.importKeepSourceGroups ||
        this.importSourceGroupNames(this.pendingImportSources).length === 0;
      await this.persistImportedSources(selected, keepGroups);
      this.cancelImportSourceSelection();
    } catch (e) {
      console.error('导入所选书源失败:', e);
      HdsFeedback.showToast(`导入失败: ${this.importErrorMessage(e as Object)}`);
    } finally {
      this.isImporting = false;
    }
  }

  parseBookSource(obj: Record<string, Object>): BookSource {
    const source = new BookSource();
    source.bookSourceUrl = obj['bookSourceUrl'] as string || '';
    source.bookSourceName = obj['bookSourceName'] as string || '';
    source.bookSourceType = Number(obj['bookSourceType'] || 0);
    source.bookSourceGroup = obj['bookSourceGroup'] as string || '';
    source.bookSourceComment = obj['bookSourceComment'] as string || '';
    source.loginUrl = obj['loginUrl'] as string || '';
    source.loginUi = obj['loginUi'] as string || '';
    source.loginCheckJs = obj['loginCheckJs'] as string || '';
    source.loginHeader = obj['loginHeader'] as string || '';
    source.loginInfo = String(obj['loginInfo'] || '');
    source.rawSourceJson = JSON.stringify(obj);
    source.bookUrlPattern = obj['bookUrlPattern'] as string || '';
    source.searchUrl = obj['searchUrl'] as string || '';
    source.exploreUrl = obj['exploreUrl'] as string || '';
    source.jsLib = obj['jsLib'] as string || '';
    source.header = obj['header'] as string || '';
    source.variableComment = obj['variableComment'] as string || '';
    source.variable = obj['variable'] as string || '';
    source.enabledCookieJar = obj['enabledCookieJar'] !== false;
    source.enabled = obj['enabled'] !== false;
    source.enabledExplore = obj['enabledExplore'] !== false;
    source.isPinned = obj['isPinned'] === true;
    source.isLocked = obj['isLocked'] === true || obj['locked'] === true;
    source.weight = (obj['weight'] as number) || 0;
    source.concurrentRate = obj['concurrentRate'] as string || '';
    source.lastUpdateTime = Number(obj['lastUpdateTime'] || Date.now());
    if (!Number.isFinite(source.lastUpdateTime)) source.lastUpdateTime = Date.now();
    source.respondTime = Number(obj['respondTime'] || 180000);
    if (!Number.isFinite(source.respondTime)) source.respondTime = 180000;
    source.customOrder = Math.floor(Number(obj['customOrder'] || 0));
    source.customButton = obj['customButton'] === true;
    source.eventListener = obj['eventListener'] === true;

    // 解析 searchRule (ruleSearch)
    const ruleSearch = obj['ruleSearch'];
    if (ruleSearch && typeof ruleSearch === 'string') {
      const fields = this.parseCompactRule(ruleSearch as string);
      const rule = new SearchRule();
      this.applyRuleToSearchRule(fields, rule);
      source.searchRule = rule;
    } else if (ruleSearch && typeof ruleSearch === 'object') {
      source.searchRule = ruleSearch as SearchRule;
    } else if (obj['searchRule'] && typeof obj['searchRule'] === 'object') {
      source.searchRule = obj['searchRule'] as SearchRule;
    }

    // 解析 exploreRule (ruleExplore)
    const ruleExplore = obj['ruleExplore'];
    if (ruleExplore && typeof ruleExplore === 'string') {
      const fields = this.parseCompactRule(ruleExplore as string);
      const rule = new ExploreRule();
      this.applyRuleToSearchRule(fields, rule);
      source.exploreRule = rule;
    } else if (ruleExplore && typeof ruleExplore === 'object' && !Array.isArray(ruleExplore)) {
      source.exploreRule = ruleExplore as ExploreRule;
    } else if (obj['exploreRule'] && typeof obj['exploreRule'] === 'object') {
      source.exploreRule = obj['exploreRule'] as ExploreRule;
    }

    // 解析 bookInfoRule (ruleBookInfo)
    const ruleBookInfo = obj['ruleBookInfo'];
    if (ruleBookInfo && typeof ruleBookInfo === 'string') {
      const fields = this.parseCompactRule(ruleBookInfo as string);
      const rule = new BookInfoRule();
      this.applyRuleToBookInfoRule(fields, rule);
      source.bookInfoRule = rule;
    } else if (ruleBookInfo && typeof ruleBookInfo === 'object') {
      source.bookInfoRule = ruleBookInfo as BookInfoRule;
    } else if (obj['bookInfoRule'] && typeof obj['bookInfoRule'] === 'object') {
      source.bookInfoRule = obj['bookInfoRule'] as BookInfoRule;
    }

    // 解析 tocRule (ruleToc)
    const ruleToc = obj['ruleToc'];
    if (ruleToc && typeof ruleToc === 'string') {
      const fields = this.parseCompactRule(ruleToc as string);
      const rule = new TocRule();
      this.applyRuleToTocRule(fields, rule);
      source.tocRule = rule;
    } else if (ruleToc && typeof ruleToc === 'object') {
      source.tocRule = ruleToc as TocRule;
    } else if (obj['tocRule'] && typeof obj['tocRule'] === 'object') {
      source.tocRule = obj['tocRule'] as TocRule;
    }

    // 解析 contentRule (ruleContent)
    const ruleContent = obj['ruleContent'];
    if (ruleContent && typeof ruleContent === 'string') {
      const fields = this.parseCompactRule(ruleContent as string);
      const rule = new ContentRule();
      this.applyRuleToContentRule(fields, rule);
      source.contentRule = rule;
    } else if (ruleContent && typeof ruleContent === 'object') {
      source.contentRule = ruleContent as ContentRule;
    } else if (obj['contentRule'] && typeof obj['contentRule'] === 'object') {
      source.contentRule = obj['contentRule'] as ContentRule;
    }

    return source;
  }

  async verifyImportedBookSource(db: AppDatabase, expected: BookSource): Promise<boolean> {
    const actual = await db.getBookSource(expected.bookSourceUrl);
    if (!actual) return false;
    // 原生书源的定义整体在 jsLib 里；规则对象不参与执行，读库时还会补上占位标记，逐项比较必然不一致。
    if (NativeSourceService.isNative(expected)) {
      return actual.jsLib === expected.jsLib &&
        actual.loginUrl === expected.loginUrl &&
        actual.header === expected.header &&
        actual.searchUrl === expected.searchUrl &&
        actual.exploreUrl === expected.exploreUrl;
    }
    return actual.rawSourceJson === expected.rawSourceJson &&
      actual.jsLib === expected.jsLib &&
      actual.loginUrl === expected.loginUrl &&
      actual.loginUi === expected.loginUi &&
      actual.header === expected.header &&
      actual.searchUrl === expected.searchUrl &&
      actual.exploreUrl === expected.exploreUrl &&
      this.ruleContainsImportedFields(actual.searchRule, expected.searchRule) &&
      this.ruleContainsImportedFields(actual.exploreRule, expected.exploreRule) &&
      this.ruleContainsImportedFields(actual.bookInfoRule, expected.bookInfoRule) &&
      this.ruleContainsImportedFields(actual.tocRule, expected.tocRule) &&
      this.ruleContainsImportedFields(actual.contentRule, expected.contentRule) &&
      actual.respondTime === expected.respondTime &&
      actual.customButton === expected.customButton &&
      actual.eventListener === expected.eventListener;
  }

  ruleContainsImportedFields(actual: Object, expected: Object): boolean {
    const actualRecord = actual as Record<string, Object>;
    const expectedRecord = expected as Record<string, Object>;
    for (const key of Object.keys(expectedRecord)) {
      if (JSON.stringify(actualRecord[key]) !== JSON.stringify(expectedRecord[key])) return false;
    }
    return true;
  }

  parseCompactRule(ruleStr: string): Record<string, string> {
    const result: Record<string, string> = {};

    let content = ruleStr.trim();
    if (content.startsWith('@{')) {
      content = content.substring(2);
    }
    if (content.endsWith('}')) {
      content = content.substring(0, content.length - 1);
    }

    let depth = 0;
    let inString = false;
    let stringChar = '';
    let inJsValue = false; // 是否在 @js: 值内部

    const pairs: string[] = [];
    let current = '';

    for (let i = 0; i < content.length; i++) {
      const ch = content[i];

      if (inString) {
        current += ch;
        if (ch === '\\') {
          i++;
          if (i < content.length) current += content[i];
        } else if (ch === stringChar) {
          inString = false;
        }
        continue;
      }

      if (ch === '"' || ch === "'") {
        inString = true;
        stringChar = ch;
        current += ch;
        continue;
      }

      if (ch === '(' || ch === '[' || ch === '{') {
        depth++;
        current += ch;
        continue;
      }

      if (ch === ')' || ch === ']' || ch === '}') {
        if (depth > 0) depth--;
        current += ch;
        continue;
      }

      // 检测当前是否在 @js: 值中（值以 @js: 开头时禁用分号拆分）
      if (!inJsValue && current.trim().includes('=@js:')) {
        inJsValue = true;
      }

      // 在非 @js: 值中，分号且深度为0时作为分隔符
      if (ch === ';' && depth === 0 && !inJsValue) {
        pairs.push(current.trim());
        current = '';
        continue;
      }

      // 在 @js: 值中，分号+换行可能表示新字段开始
      if (ch === ';' && depth === 0 && inJsValue) {
        // 检查后续是否是新字段: ;\s*keyword=
        const rest = content.substring(i + 1);
        const nextFieldMatch = rest.match(/^\s*(\w+)=/);
        if (nextFieldMatch) {
          // 是新字段开始，结束当前 @js: 值
          pairs.push(current.trim());
          current = '';
          inJsValue = false;
          // 跳过空白
          while (i + 1 < content.length && (content[i + 1] === ' ' || content[i + 1] === '\n' || content[i + 1] === '\r')) {
            i++;
          }
          continue;
        }
      }

      current += ch;
    }

    if (current.trim()) {
      pairs.push(current.trim());
    }

    for (const pair of pairs) {
      const eqIdx = pair.indexOf('=');
      if (eqIdx > 0) {
        const field = pair.substring(0, eqIdx).trim();
        let value = pair.substring(eqIdx + 1).trim();

        if ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'"))) {
          value = value.substring(1, value.length - 1);
        }

        result[field] = value;
      }
    }

    return result;
  }

  applyRuleToSearchRule(fields: Record<string, string>, rule: SearchRule): void {
    rule.bookList = fields['bookList'] || fields['booklist'] || '';
    rule.name = fields['name'] || '';
    rule.author = fields['author'] || '';
    rule.coverUrl = fields['coverUrl'] || '';
    rule.intro = fields['intro'] || fields['desc'] || '';
    rule.kind = fields['kind'] || '';
    rule.status = fields['status'] || '';
    rule.lastChapter = fields['lastChapter'] || fields['lastchapter'] || '';
    rule.bookUrl = fields['bookUrl'] || fields['bookurl'] || '';
    rule.wordCount = fields['wordCount'] || fields['wordcount'] || '';
  }

  applyRuleToTocRule(fields: Record<string, string>, rule: TocRule): void {
    rule.chapterList = fields['chapterList'] || fields['chapterlist'] || '';
    rule.chapterName = fields['chapterName'] || fields['chaptername'] || '';
    rule.chapterUrl = fields['chapterUrl'] || fields['chapterurl'] || '';
    rule.nextTocUrl = fields['nextTocUrl'] || fields['nexttocurl'] || '';
    rule.isVip = fields['isVip'] || fields['isvip'] || '';
    rule.isPay = fields['isPay'] || fields['ispay'] || '';
    rule.updateTime = fields['updateTime'] || fields['updatetime'] || '';
  }

  applyRuleToContentRule(fields: Record<string, string>, rule: ContentRule): void {
    rule.content = fields['content'] || '';
    rule.title = fields['title'] || '';
    rule.images = fields['images'] || '';
    rule.sourceRegex = fields['sourceRegex'] || fields['sourceregex'] || '';
    rule.audioUrl = fields['audioUrl'] || fields['audiourl'] || '';
    rule.nextContentUrl = fields['nextContentUrl'] || fields['nextcontenturl'] || '';
    rule.replaceRegex = fields['replaceRegex'] || fields['replaceregex'] || '';
    rule.imageDecode = fields['imageDecode'] || fields['imagedecode'] || '';
    rule.imageStyle = fields['imageStyle'] || fields['imagestyle'] || '';
    rule.payAction = fields['payAction'] || fields['payaction'] || '';
    rule.callBackJs = fields['callBackJs'] || fields['callbackjs'] || '';
  }

  applyRuleToBookInfoRule(fields: Record<string, string>, rule: BookInfoRule): void {
    rule.init = fields['init'] || '';
    rule.name = fields['name'] || '';
    rule.author = fields['author'] || '';
    rule.coverUrl = fields['coverUrl'] || '';
    rule.intro = fields['intro'] || fields['desc'] || '';
    rule.kind = fields['kind'] || '';
    rule.lastChapter = fields['lastChapter'] || fields['lastchapter'] || '';
    rule.wordCount = fields['wordCount'] || fields['wordcount'] || '';
    rule.updateTime = fields['updateTime'] || fields['updatetime'] || '';
    rule.tocUrl = fields['tocUrl'] || fields['tocurl'] || '';
  }
}
