import { WebParseSettingsStore } from '../utils/WebParseSettingsStore';
import { VideoPlayerSettingsStore } from '../utils/VideoPlayerSettingsStore';
import { ReaderRasterAssets } from '../core/reader/ReaderRasterAssets';
import { AppAiHost } from '../utils/AppAiHost';
import { AiAccessPolicy } from '../account/AiAccessPolicy';
import { ComicColorizer } from '@legado/aiengine';
import { AmbientSound } from '../utils/AmbientSound';
import { ImmersiveLightSettingsStore } from '../utils/ImmersiveLightSettingsStore';
import { ReaderCommentCardSettings } from '../utils/ReaderCommentCardSettings';
import { ReaderCommentLine } from '../core/reader/ReaderCommentLine';
import { SmartGripSettingsStore } from '../utils/SmartGripSettingsStore';
import { ReaderNavIndicatorStore } from '../utils/ReaderNavIndicatorStore';
import { FootprintSettingsStore } from '../utils/FootprintSettingsStore';
import { ReaderBackgroundDisplayStore } from '../utils/ReaderBackgroundDisplay';
import { HomeBackdropSettingsStore } from '../utils/HomeBackdropSettingsStore';
import { ShelfBackdropStore } from '../utils/ShelfBackdropStore';
import { AnimatedImagePolicy } from '../utils/AnimatedImagePolicy';
import { HomeTabBarSettingsStore } from '../utils/HomeTabBarSettingsStore';
import { AbilityConstant, UIAbility, Want, Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ReaderNativeCompute, ReaderNativeShadowReport } from '../core/reader/ReaderNativeCompute';
import { UIContext, window } from '@kit.ArkUI';
import { RecentReadShortcut, OPEN_BOOK_SHORTCUT_ACTION, OPEN_SHELF_SHORTCUT_ACTION } from '../utils/RecentReadShortcut';
import { CoverGalleryStore } from '../utils/CoverGalleryStore';
import { CoverFailureStore } from '../utils/CoverFailureStore';
import { BookshelfDisplaySettingsStore } from '../utils/BookshelfDisplaySettingsStore';
import { ShelfCustomOrnamentStore } from '../utils/ShelfCustomOrnamentStore';
import { ShelfThemeOrnaments } from '../utils/ShelfThemeOrnaments';
import { BuiltinShelfOrnaments } from '../theme/BuiltinShelfOrnaments';
import { ShelfPreload } from '../utils/ShelfPreload';
import { ContinueReadingLaunchGuard } from '../utils/ContinueReadingLaunchGuard';
import { SearchExploreSettingsStore } from '../utils/SearchExploreSettingsStore';
import { ReaderSettingsStore } from '../utils/ReaderSettingsStore';
import { AppThemeSettingsStore } from '../utils/AppThemeSettingsStore';
import { CustomThemeSchemeStore } from '../utils/CustomThemeSchemeStore';
import { ThemePackStore } from '../utils/ThemePackStore';
import { AppThemeModeStore } from '../utils/AppThemeModeStore';
import { AppColorModeApplier } from '../utils/AppColorModeApplier';
import { AppIconSettingsStore } from '../utils/AppIconSettingsStore';
import { AppIconManager } from '../utils/AppIconManager';
import { ReaderFontBootstrap } from '../utils/ReaderFontBootstrap';
import { ReaderSystemFontHelper } from '../utils/ReaderSystemFontHelper';
import { TtsSettingsStore } from '../utils/TtsSettingsStore';
import { LocalTtsModels } from '../utils/localtts/LocalTtsModels';
import { LocalTtsSelection } from '../utils/localtts/LocalTtsSelection';
import { TtsTurnFollow } from '../utils/TtsTurnFollow';
import { MimoStore } from '../utils/mimo/MimoStore';
import { CastVoiceStore } from '../utils/mimo/CastVoiceStore';
import { ReaderProgressCheckpoint } from '../utils/ReaderProgressCheckpoint';
import { ReadingContinuation, QYBOOK_UTD } from '../utils/ReadingContinuation';
import { AppIntentActions } from '../utils/AppIntentActions';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ThemeIds } from '../theme/ThemeModels';
import { ThemeTrialManager } from '../utils/ThemeTrialManager';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { MemberSettingsStore } from '../account/MemberSettingsStore';
import { MembershipThemeGuard } from '../account/MembershipThemeGuard';
import { HuaweiAccountService } from '../account/HuaweiAccountService';
import { CloudSyncSettingsStore } from '../account/CloudSyncSettingsStore';
import { CloudSyncCoordinator } from '../account/CloudSyncCoordinator';
import { CloudSyncChangeTracker } from '../account/CloudSyncChangeTracker';
import { StartupCoverTextStore } from '../utils/StartupCoverTextStore';
import { Book, BookSourceRuntimeStore, HtmlTable, NativeRegex, NativeSourceInteraction, NativeTableShadowReport,
  SourceScriptNotice, TlsTrustStore } from '@legado/sourceengine';
import { AppSourceInteraction } from '../utils/AppSourceInteraction';
import { HdsFeedback } from '../utils/HdsFeedback';
import { CrashReportStore } from '../utils/CrashReportStore';
import { CrashContextTrail } from '../utils/CrashContextTrail';
import { AppDatabase } from '../model/data/AppDatabase';
import fs from '@ohos.file.fs';
import { util } from '@kit.ArkTS';
import { FullTextCacheCancelCoordinator } from '../utils/FullTextCacheCancelCoordinator';
import { lanReaderServer } from '../core/lan/LanReaderServer';
import { LanReaderPasswordStore } from '../core/lan/LanReaderPasswordStore';
import { readStatsTracker } from '../core/stats/ReadStatsTracker';
import { ReadStatsSettingsStore } from '../utils/ReadStatsSettingsStore';
import { CloudAutoSync } from '../account/CloudAutoSync';
import { ReaderCacheBudget } from '../core/book/ReaderCacheBudget';
import { NetworkSettingsStore } from '../utils/NetworkSettingsStore';
import { WindowGrayscaleStore } from '../utils/WindowGrayscaleStore';
import { CarScreenState } from '../utils/CarScreenState';
import { FirstLaunchThemeStore } from '../utils/FirstLaunchThemeStore';
import { ListFastParseStore } from '../utils/ListFastParseStore';
import { FastRegexStore } from '../utils/FastRegexStore';
import { NativeLayoutStore } from '../utils/NativeLayoutStore';
import { ReaderRegexNative } from '../core/reader/ReaderRegexNative';
import { AudioOfflineSettingsStore } from '../utils/AudioOfflineSettingsStore';
import { AudioBookSettingsStore } from '../utils/AudioBookSettingsStore';
import { PlaybackLoudnessGain } from '../utils/PlaybackLoudnessGain';
import { SourceFormProfile } from '../core/book/SourceFormProfile';
import { SearchTimeoutMemory } from '../core/book/SearchTimeoutMemory';
import { SourceErrorState } from '../core/book/SourceErrorState';
import { ReaderInputScopes } from '../utils/ReaderInputScopes';
import { ReaderPageTurnSound } from '../utils/ReaderPageTurnSound';
import { WatchRemoteBridge } from '../utils/WatchRemoteBridge';
import { AudioOfflineStore } from '../core/book/AudioOfflineStore';
import { syncDesktopTitleBar, releaseSystemBarListeners } from '../utils/SystemBars';
import { installCookiePort } from '../platform/Cookies';
import { ReaderContentPreprocessor } from '../core/concurrency/ReaderContentPreprocessor';
import { GenericHtmlFallbackTask } from '../core/concurrency/GenericHtmlFallbackTask';
import { WebBookService } from '../core/book/WebBookService';
import { setSpeechCacheDir } from '../platform/SpeechKit';
import { systemBarContentColor } from '../platform/SystemInsets';

export default class EntryAbility extends UIAbility {
  private modeDependentThemeKey: string = '';
  private immersiveLightBootstrapPromise: Promise<void> = Promise.resolve();
  private memberSettingsBootstrapPromise: Promise<void> = Promise.resolve();
  private themeBootstrapPromise: Promise<void> = Promise.resolve();
  private readerBootstrapPromise: Promise<void> = Promise.resolve();
  private networkBootstrapPromise: Promise<void> = Promise.resolve();
  private smartGripBootstrapPromise: Promise<void> = Promise.resolve();
  private footprintBootstrapPromise: Promise<void> = Promise.resolve();
  private homeBackdropBootstrapPromise: Promise<void> = Promise.resolve();
  private homeTabBarBootstrapPromise: Promise<void> = Promise.resolve();
  private webParseBootstrapPromise: Promise<void> = Promise.resolve();
  private firstThemeBootstrapPromise: Promise<void> = Promise.resolve();
  /** 这次冷启动是从桌面图标正常打开的，见 onCreate。 */
  private plainLaunch: boolean = false;
  private accountBootstrapPromise: Promise<void> = Promise.resolve();
  private membershipThemeTimer: number = -1;
  private deferredStartupScheduled: boolean = false;
  private mainWindowStage: window.WindowStage | null = null;
  // 系统全局字体的 ID，后台换了手机字体后回到前台靠它发现变化。
  private systemFontId: string = '';

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onCreate');
    ReaderRasterAssets.bindContext(this.context);
    AppStorage.setOrCreate('startupT0', Date.now());
    // 执行任何书源之前装好平台的 Cookie 端口（鸿蒙上不装，内核用 ArkWeb Cookie 库）。
    installCookiePort();
    // 书源正文替换规则改在 TaskPool 里执行，长正则不再卡住界面。
    WebBookService.contentRegexReplacer = ReaderContentPreprocessor.replaceSourceContent;
    // 书源规则取不到目录/正文时按网页结构猜的兜底也放到后台，大网页不再卡死界面。
    WebBookService.genericCatalogLinksBuilder = GenericHtmlFallbackTask.catalogLinks;
    WebBookService.genericContentExtractor = GenericHtmlFallbackTask.readableContent;
    setSpeechCacheDir(this.context.cacheDir);
    // 本次运行的状态（页面、内存采样）先开始记：上次运行的崩溃事件到达时要按进程号取它那次的记录。
    CrashContextTrail.start(this.context);
    // 上次运行的闪退/卡死/被系统结束事件在订阅后由系统投递，越早订阅越早拿到。
    CrashReportStore.start(this.context);
    this.networkBootstrapPromise = NetworkSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复网络设置失败:', error);
    });
    WindowGrayscaleStore.load(this.context).catch((error: Error) => {
      console.warn('恢复墨水屏灰阶设置失败:', error);
    });
    CarScreenState.loadPreview(this.context).catch((error: Error) => {
      console.warn('恢复车机布局预览设置失败:', error);
    });
    ListFastParseStore.load(this.context).catch((error: Error) => {
      console.warn('恢复列表快速解析设置失败:', error);
    });
    FastRegexStore.load(this.context).catch((error: Error) => {
      console.warn('恢复快速正则设置失败:', error);
    });
    NativeLayoutStore.load(this.context).catch((error: Error) => {
      console.warn('恢复原生排版设置失败:', error);
    });
    // 阅读页强调规则（正则字体）找命中也跟着“快速正则”走，开关关着时什么都不做。
    ReaderRegexNative.install();
    AudioOfflineSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复离线音频设置失败:', error);
    });
    AudioBookSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复听书设置失败:', error);
    });
    PlaybackLoudnessGain.load(this.context).catch((error: Error) => {
      console.warn('恢复音量增益设置失败:', error);
    });
    SourceFormProfile.bindContext(this.context);
    SearchTimeoutMemory.bindContext(this.context);
    AppStorage.setOrCreate('appCacheDir', this.context.cacheDir);
    AppStorage.setOrCreate('appFilesDir', this.context.filesDir);
    AppIntentActions.install(this.context);
    RecentReadShortcut.install(this.context, (): window.Window | null =>
      this.mainWindowStage ? this.mainWindowStage.getMainWindowSync() : null);
    try { MimoStore.load(); } catch (_) {}
    // 把多角色朗读的开关状态发布到 AppStorage，朗读设置和播放面板打开时就能读到。
    CastVoiceStore.enabled();
    AppStorage.setOrCreate('pendingBookSourceImportUri', '');
    AppStorage.setOrCreate('pendingBookSourceImportUrl', '');
    AppStorage.setOrCreate('pendingBookSourceImportNonce', 0);
    AppStorage.setOrCreate('bookSourceCheckOpenNonce', 0);
    AppStorage.setOrCreate('shelfUpdateTime', 0);
    AppStorage.setOrCreate('pendingLocalBookImportUri', '');
    AppStorage.setOrCreate('pendingLocalBookImportNonce', 0);
    AppStorage.setOrCreate('pendingLocalBookImportFormat', '');
    AppStorage.setOrCreate('pendingLocalBookImportName', '');
    AppStorage.setOrCreate('globalTtsCapsulePositionX', 16);
    AppStorage.setOrCreate('globalTtsCapsulePositionY', -1);
    AppStorage.setOrCreate('globalTtsTextBefore', '');
    AppStorage.setOrCreate('globalTtsCurrentText', '');
    AppStorage.setOrCreate('globalTtsTextAfter', '');
    AccountSessionStore.initializeStorage();
    AiAccessPolicy.initialize();
    AppAiHost.install();
    this.memberSettingsBootstrapPromise = MemberSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复会员设置失败:', error);
    });
    CloudSyncSettingsStore.initializeStorage();
    CloudSyncChangeTracker.initializeStorage();
    readStatsTracker.init(this.context);
    ReadStatsSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复阅读统计开关失败:', error);
    });
    BookSourceRuntimeStore.install(AppDatabase.getInstance());
    // 要和页面用同一个上下文：filesDir、cacheDir 和首选项按上下文分目录，换成应用级上下文（getApplicationContext）
    // 就写到另一个目录，票夹读不到留下的存根，封面缓存和扫描记录也找不着。
    const pageContext = this.context;
    // 删书前给票夹留封面和划线，再删掉正文目录的扫描记录；这些代码不在启动路径上，用到时再加载。
    AppDatabase.beforeBookDelete = async (book: Book, reason: string): Promise<void> => {
      const toc = await import('../core/book/BodyChapterTocService');
      await toc.BodyChapterTocService.forget(pageContext, book.bookUrl);
      const loader = await import('../core/ticket/ReadingTicketLoader');
      await loader.ReadingTicketLoader.keepForDeletedBook(pageContext, book, reason);
    };
    SourceErrorState.install();
    SourceScriptNotice.setHandler((sourceName: string, message: string): void => {
      HdsFeedback.showToast(sourceName ? `${sourceName}：${message}` : message);
    });
    // 原生书源脚本的提示、刷新发现页、打开网页。
    NativeSourceInteraction.setHandler(new AppSourceInteraction(this.context));
    // 调试版：实验室里“列表快速解析”没开时，列表取字段的原生通道做影子对比（结果仍用原路径的），不一致的规则记进日志，
    // 用 hdc hilog | grep HtmlTableShadow 看。
    if (this.context.applicationInfo.debug) {
      HtmlTable.shadow = true;
      HtmlTable.onShadowReport = (report: NativeTableShadowReport): void => {
        if (report.different === 0 && report.originalRows === report.tableRows) {
          hilog.info(0x0000, 'HtmlTableShadow', 'same %{public}s %{public}s rows=%{public}d cells=%{public}d',
            report.source, report.stage, report.tableRows, report.compared);
          return;
        }
        hilog.warn(0x0000, 'HtmlTableShadow', 'diff %{public}s %{public}s list=%{public}s rows=%{public}d/%{public}d ' +
          'cells=%{public}d/%{public}d %{public}s', report.source, report.stage, report.list, report.originalRows,
          report.tableRows, report.different, report.compared, JSON.stringify(report.fields).substring(0, 1500));
      };
      // 阅读器原生计算（夜间插图、繁→简）同样做影子对比：hdc hilog | grep ReaderNativeShadow。
      ReaderNativeCompute.shadow = true;
      ReaderNativeCompute.onShadowReport = (report: ReaderNativeShadowReport): void => {
        const format = '%{public}s %{public}s native=%{public}dms arkts=%{public}dms %{public}s';
        if (report.same) {
          hilog.info(0x0000, 'ReaderNativeShadow', format, 'same', report.feature, report.nativeMs, report.arkTsMs,
            report.detail);
        } else {
          hilog.warn(0x0000, 'ReaderNativeShadow', format, 'diff', report.feature, report.nativeMs, report.arkTsMs,
            report.detail);
        }
      };
      hilog.info(0x0000, 'ReaderNativeShadow', 'available=%{public}s', String(ReaderNativeCompute.available()));
      // 实验室“快速正则”没开时，书源正文替换、阅读净化与强调规则的正则也让原生算一遍比对（结果仍用 ArkTS 的），
      // 直接写日志：hdc hilog | grep RegexShadow。
      NativeRegex.shadow = true;
    }
    TlsTrustStore.load(this.context).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Load TLS trust settings failed: %{public}s', JSON.stringify(e));
    });
    hilog.info(0x0000, 'testTag', 'StartupTrace onCreate %{public}d', Date.now());
    PersistentStorage.persistProp('appThemeMode', 'system');
    AppThemeModeStore.load(this.context).then((mode: string) => {
      AppThemeModeStore.applyToStorage(mode);
      this.applyThemeColorMode(mode, this.context.config);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync app theme mode failed: %{public}s', JSON.stringify(e));
      this.syncSystemColorMode(this.context.config);
    });
    AppStorage.setOrCreate('readerSystemFontFamily', ReaderSystemFontHelper.FALLBACK_SYSTEM_FONT_FAMILY);
    AppStorage.setOrCreate('readerActiveFontFamily', '');
    AppStorage.setOrCreate('readerFontRegistered', false);
    AppStorage.setOrCreate('systemFontRevision', 0);
    this.systemFontId = this.context.config.fontId || '';
    PersistentStorage.persistProp('readerPageTurnMode', 1);
    PersistentStorage.persistProp('readerPreloadEnabled', true);
    PersistentStorage.persistProp('readerPreloadChapterCount', 1);
    PersistentStorage.persistProp('readerUseTtsQuickAction', true);
    PersistentStorage.persistProp('readerUseAutoScrollQuickAction', true);
    PersistentStorage.persistProp('readerUseChapterQuickJump', true);
    PersistentStorage.persistProp('readerQuickJumpMode', 'chapter');
    PersistentStorage.persistProp('readerQuickJumpExpanded', false);
    PersistentStorage.persistProp('pdfQuickJumpMode', 'page');
    PersistentStorage.persistProp('fullTextCacheCancelNonce', 0);
    PersistentStorage.persistProp('fullTextCacheCancelSignal', '');
    PersistentStorage.persistProp('readerBodyFontMode', 'global');
    PersistentStorage.persistProp('readerBodyFontFamily', '');
    PersistentStorage.persistProp('readerTitleFontMode', 'global');
    PersistentStorage.persistProp('readerTitleFontFamily', '');
    PersistentStorage.persistProp('readerTitleFontSize', 22);
    PersistentStorage.persistProp('readerRegexFontEnabled', false);
    PersistentStorage.persistProp('readerRegexFontPattern', '');
    PersistentStorage.persistProp('readerRegexFontMode', 'global');
    PersistentStorage.persistProp('readerRegexFontFamily', '');
    PersistentStorage.persistProp('readerRegexFontSize', 20);
    PersistentStorage.persistProp('readerRegexShadowColor', '');
    PersistentStorage.persistProp('readerRegexFontRulesRaw', '');
    PersistentStorage.persistProp('lanReaderEnabled', false);
    // Only read here to pick up a plain-text password left by older versions; LanReaderPasswordStore moves it
    // into encrypted storage and stops persisting this entry.
    PersistentStorage.persistProp('lanReaderPassword', '');
    AppStorage.setOrCreate('lanReaderAddress', '');
    AppStorage.setOrCreate('lanReaderStatus', '已关闭');
    AppStorage.setOrCreate('lanReaderToken', '');
    AppStorage.setOrCreate('lanReaderBackgroundStatus', '未启动');
    if (AppStorage.get<number>('statusBarHeight') === undefined) {
      AppStorage.setOrCreate('statusBarHeight', 32);
    }
    if (AppStorage.get<number>('navBarHeight') === undefined) {
      AppStorage.setOrCreate('navBarHeight', 0);
    }
    PersistentStorage.persistProp('bookshelfSortMode', 'recentRead');
    PersistentStorage.persistProp('videoDisplayMode', 'contain');
    PersistentStorage.persistProp('videoPrefetchMode', 'buffer');
    PersistentStorage.persistProp('videoPrefetchWifiOnly', true);
    // 视频页打开得晚，不必挡首帧；改动以 Preferences 为准。
    VideoPlayerSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复视频播放设置失败:', error);
    });
    PersistentStorage.persistProp('ttsPerson', 0);
    PersistentStorage.persistProp('ttsOnline', 1);
    PersistentStorage.persistProp('ttsStyle', '');
    PersistentStorage.persistProp('ttsLanguage', 'zh-CN');
    PersistentStorage.persistProp('ttsSpeed', 1);
    PersistentStorage.persistProp('ttsInstalledVoiceKeys', '');
    PersistentStorage.persistProp('ttsCustomVoiceId', '');
    PersistentStorage.persistProp('ttsCustomVoices', '');
    PersistentStorage.persistProp('ttsCloudVoiceId', '');
    PersistentStorage.persistProp('ttsOfflineSdkModeMigrated', false);
    if (!AppStorage.get<boolean>('ttsOfflineSdkModeMigrated')) {
      if (AppStorage.get<number>('ttsOnline') === 0 &&
        (AppStorage.get<number>('ttsPerson') ?? 0) === 0 &&
        !(AppStorage.get<string>('ttsStyle') || '') &&
        ((AppStorage.get<string>('ttsLanguage') || 'zh-CN') === 'zh-CN')) {
        AppStorage.setOrCreate('ttsOnline', 1);
      }
      AppStorage.setOrCreate('ttsOfflineSdkModeMigrated', true);
    }
    PersistentStorage.persistProp('readerPageTurnAnimation', true);
    PersistentStorage.persistProp('readerPageTurnAnimationType', 1);
    // 旧版音量键/智控键开关，只供 ReaderInputScopes 第一次迁移时兜底读取。
    PersistentStorage.persistProp('readerVolumeTurnPage', false);
    PersistentStorage.persistProp('readerSmartKeyTurnPage', false);
    ReaderInputScopes.load(this.context);
    ReaderPageTurnSound.load(this.context);
    PersistentStorage.persistProp('readerKeepScreenOn', true);
    PersistentStorage.persistProp('readerExtendToStatusBar', false);
    // 开关值由 ReaderNavIndicatorStore 落盘，这里只先给各阅读页一个初值。
    AppStorage.setOrCreate(ReaderNavIndicatorStore.KEY, false);
    ReaderNavIndicatorStore.load(this.context).catch((error: Error) => {
      console.warn('恢复隐藏底部小白条设置失败:', error);
    });
    PersistentStorage.persistProp('readerLastPageViewWidth', 0);
    PersistentStorage.persistProp('readerLastPageViewHeight', 0);
    PersistentStorage.persistProp('bookshelfShowTags', true);
    PersistentStorage.persistProp('bookshelfCategoryExpanded', true);
    PersistentStorage.persistProp('bookshelfShowSource', true);
    PersistentStorage.persistProp('bookshelfShowIntro', true);
    PersistentStorage.persistProp('bookshelfShowFullIntro', false);
    PersistentStorage.persistProp('bookshelfShowProgressBar', false);
    PersistentStorage.persistProp('bookshelfShowLastReadTime', true);
    PersistentStorage.persistProp('bookshelfShowLastReadChapter', false);
    PersistentStorage.persistProp('bookshelfLayoutMode', 'companion');
    PersistentStorage.persistProp('bookshelfLastReadLeafMode', 'adaptive');
    PersistentStorage.persistProp('bookshelfLastReadPinMode', 'large');
    PersistentStorage.persistProp('bookshelfLastReadPinCount', 1);
    PersistentStorage.persistProp('bookshelfBookOpenAnimation', true);
    PersistentStorage.persistProp('bookshelfTypeCategoryEnabled', true);
    PersistentStorage.persistProp('bookshelfShowAllTypeTab', true);
    PersistentStorage.persistProp('bookshelfCompanionStagger', true);
    PersistentStorage.persistProp('bookshelfCompanionCoverShadow', true);
    PersistentStorage.persistProp('bookshelfBookcaseTitleSlip', true);
    PersistentStorage.persistProp('bookshelfBookcaseDecor', true);
    PersistentStorage.persistProp('bookshelfBookcaseTitleStyle', 'slip');
    PersistentStorage.persistProp('bookshelfBookcaseParchment', false);
    PersistentStorage.persistProp('bookshelfBookcaseParchmentTone', 'cover');
    PersistentStorage.persistProp('bookshelfCompanionThemeFolderMode', 'hardcover');
    PersistentStorage.persistProp('bookshelfCompanionAudioStyle', 'record');
    PersistentStorage.persistProp('bookshelfCompanionReadingNote', true);
    PersistentStorage.persistProp('bookshelfTileCoverFrame', true);
    PersistentStorage.persistProp('bookshelfTileGroupMode', 'mixed');
    PersistentStorage.persistProp('bookshelfGreetingMode', 'time');
    PersistentStorage.persistProp('bookshelfGreetingTitle', '');
    PersistentStorage.persistProp('bookshelfGreetingSubtitle', '');
    PersistentStorage.persistProp('bookshelfGreetingSlots', '');
    PersistentStorage.persistProp('bookshelfCompanionSectionTitle', '');
    PersistentStorage.persistProp('bookshelfCoverAlbums', '');
    PersistentStorage.persistProp('bookshelfLightCoverAlbumId', '');
    PersistentStorage.persistProp('bookshelfDarkCoverAlbumId', '');
    PersistentStorage.persistProp('bookshelfCoverApplyScope', 'all');
    PersistentStorage.persistProp('bookshelfCoverTargetBooks', '');
    PersistentStorage.persistProp('bookshelfIgnoreSourceCover', false);
    PersistentStorage.persistProp('bookshelfIgnoreEmptyCoverOnly', false);
    PersistentStorage.persistProp('bookshelfCoverMode', 'sequence');
    // 首帧就要按深色调暗画封面，不等封面设置异步读完。
    PersistentStorage.persistProp('bookshelfDarkCoverDim', false);
    PersistentStorage.persistProp('bookshelfDarkCoverDimLevel', 20);
    PersistentStorage.persistProp('searchExploreShowResultCover', true);
    PersistentStorage.persistProp('searchExploreShowResultCoverBackground', true);
    PersistentStorage.persistProp('searchExploreUseBookshelfCoverGallery', false);
    PersistentStorage.persistProp('searchExploreShowResultTags', true);
    PersistentStorage.persistProp('searchExploreAggregateResults', true);
    PersistentStorage.persistProp('searchResultCategory', 'all');
    PersistentStorage.persistProp('searchResultLayout', 'list');
    PersistentStorage.persistProp('exploreResultLayout', 'list');
    PersistentStorage.persistProp('searchExplorePromptAddToShelfOnBack', true);
    PersistentStorage.persistProp('searchExploreExactSearch', false);
    PersistentStorage.persistProp('searchExploreExactSearchMatchAuthor', true);
    PersistentStorage.persistProp('searchExploreShowSearchProgress', true);
    PersistentStorage.persistProp('searchExploreSimpTradSearch', true);
    PersistentStorage.persistProp('searchExploreSearchConcurrency', 6);
    PersistentStorage.persistProp('searchExploreSelectedSourceGroups', '');
    PersistentStorage.persistProp('searchExploreSourceSort', '');
    PersistentStorage.persistProp('bookSourceOrderRevision', 0);
    PersistentStorage.persistProp('bookSourceSortMode', 'custom');
    PersistentStorage.persistProp('bookSourceSortAscending', false);
    PersistentStorage.persistProp('compatSourceNoticeDismissed', false);
    PersistentStorage.persistProp('appLightAccentColor', '#007DFF');
    PersistentStorage.persistProp('appDarkAccentColor', '#4E9BFF');
    PersistentStorage.persistProp('appLightButtonColor', '#007DFF');
    PersistentStorage.persistProp('appDarkButtonColor', '#3F8CFF');
    // Immersive light strength: adaptive follows the system by default.
    PersistentStorage.persistProp('immersiveLightLevel', 'adaptive');
    PersistentStorage.persistProp('smartGripEnabled', true);
    PersistentStorage.persistProp('footprintMonthCollapsed', false);
    PersistentStorage.persistProp('footprintLayout', '');
    this.smartGripBootstrapPromise = SmartGripSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复智感握姿设置失败:', error);
    });
    this.footprintBootstrapPromise = FootprintSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复足迹页设置失败:', error);
    });
    // 书架背景和首页背景一起在进首页前恢复，免得书架先画主题背景再换成自定义的。
    this.homeBackdropBootstrapPromise = Promise.all([
      HomeBackdropSettingsStore.load(this.context).catch((error: Error) => {
        console.warn('恢复首页背景设置失败:', error);
      }),
      ShelfBackdropStore.load(this.context).catch((error: Error) => {
        console.warn('恢复书架背景设置失败:', error);
      })
    ]).then((): void => {});
    AnimatedImagePolicy.load(this.context).catch((error: Error) => {
      console.warn('恢复动图设置失败:', error);
    });
    ReaderBackgroundDisplayStore.load(this.context).catch((error: Error) => {
      console.warn('恢复阅读背景显示方式失败:', error);
    });
    this.homeTabBarBootstrapPromise = HomeTabBarSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复底栏设置失败:', error);
    });
    // 首页页签数量取决于这个开关，要在加载首页前恢复。
    this.webParseBootstrapPromise = WebParseSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复网页解析开关失败:', error);
    });
    if (!AppStorage.has(ReaderCommentCardSettings.KEY)) {
      AppStorage.setOrCreate(ReaderCommentCardSettings.KEY, ReaderCommentCardSettings.DEFAULT);
    }
    ReaderCommentCardSettings.load(this.context).catch((error: Error) => {
      console.warn('恢复热评卡片设置失败:', error);
    });
    if (!AppStorage.has(ReaderCommentCardSettings.LINE_KEY)) {
      AppStorage.setOrCreate(ReaderCommentCardSettings.LINE_KEY, ReaderCommentLine.DEFAULT);
    }
    ReaderCommentCardSettings.loadLine(this.context).catch((error: Error) => {
      console.warn('恢复段评画线设置失败:', error);
    });
    if (!AppStorage.has(ReaderCommentCardSettings.OPEN_KEY)) {
      AppStorage.setOrCreate(ReaderCommentCardSettings.OPEN_KEY, ReaderCommentCardSettings.OPEN_DEFAULT);
    }
    ReaderCommentCardSettings.loadOpen(this.context).catch((error: Error) => {
      console.warn('恢复评论打开方式失败:', error);
    });
    if (!AppStorage.has(ReaderCommentCardSettings.PANEL_HEIGHT_KEY)) {
      AppStorage.setOrCreate(ReaderCommentCardSettings.PANEL_HEIGHT_KEY, ReaderCommentCardSettings.PANEL_DEFAULT);
    }
    ReaderCommentCardSettings.loadPanelHeight(this.context).catch((error: Error) => {
      console.warn('恢复评论面板高度失败:', error);
    });
    if (!AppStorage.has(ReaderCommentCardSettings.FONT_KEY)) {
      AppStorage.setOrCreate(ReaderCommentCardSettings.FONT_KEY, '');
    }
    ReaderCommentCardSettings.loadFont(this.context).catch((error: Error) => {
      console.warn('恢复热评卡片字体失败:', error);
    });
    if (!AppStorage.has(ReaderCommentCardSettings.SIZE_KEY)) {
      AppStorage.setOrCreate(ReaderCommentCardSettings.SIZE_KEY, ReaderCommentCardSettings.SIZE_DEFAULT);
    }
    ReaderCommentCardSettings.loadSize(this.context).catch((error: Error) => {
      console.warn('恢复热评卡片字号失败:', error);
    });
    this.immersiveLightBootstrapPromise = ImmersiveLightSettingsStore.load(this.context).catch((error: Error) => {
      console.warn('恢复沉浸光感设置失败:', error);
    });
    ImmersiveLightSettingsStore.loadThemeTint(this.context).catch((error: Error) => {
      console.warn('恢复沉浸光感主题色设置失败:', error);
    });
    PersistentStorage.persistProp('appIconId', AppIconSettingsStore.DEFAULT_ICON_ID);
    PersistentStorage.persistProp('explorePlatform', '');
    PersistentStorage.persistProp('exploreSourceUrl', '');
    CoverFailureStore.load(this.context);
    CoverGalleryStore.load(this.context).then((snapshot) => {
      CoverGalleryStore.applyToStorage(snapshot);
      return CoverGalleryStore.save(this.context, snapshot);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync cover gallery settings failed: %{public}s', JSON.stringify(e));
    });
    BookshelfDisplaySettingsStore.load(this.context).then((settings) => {
      BookshelfDisplaySettingsStore.applyToStorage(settings);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync bookshelf display settings failed: %{public}s', JSON.stringify(e));
    });
    // 内置专属主题自带的书柜摆件要从 rawfile 解出来，给了 context 再登记一次（换主题时 sync 也会再跑）。
    BuiltinShelfOrnaments.init(this.context);
    ShelfThemeOrnaments.sync();
    // 用户上传的书柜摆件名单，排书要用它的尺寸；读完会加修订号让书柜重排。
    ShelfCustomOrnamentStore.load(this.context);
    // 书架数据尽早开始读，启动页结束时多半已经读好。
    ShelfPreload.start(this.context);
    SearchExploreSettingsStore.load(this.context).then((settings) => {
      SearchExploreSettingsStore.applyToStorage(settings);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync search explore settings failed: %{public}s', JSON.stringify(e));
    });
    TtsSettingsStore.load(this.context).then((settings) => {
      TtsSettingsStore.applyToStorage(settings);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync tts settings failed: %{public}s', JSON.stringify(e));
    });
    LocalTtsModels.recoverInterruptedLoads(this.context);
    LocalTtsSelection.load(this.context);
    TtsTurnFollow.load(this.context);
    this.accountBootstrapPromise = AccountSessionStore.load(this.context).then(() => {
      AiAccessPolicy.start();
      const userId = AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
      return CloudSyncSettingsStore.load(this.context, userId).then((): void => {});
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Load account session failed: %{public}s', JSON.stringify(e));
    });
    // 要赶在别处写主题设置之前判断是不是全新安装。
    this.firstThemeBootstrapPromise = FirstLaunchThemeStore.load(this.context).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Load first launch theme state failed: %{public}s', JSON.stringify(e));
    });
    // 已安装的主题包要先注册，方案里指向 pack: 的部件来源才能解析，所以排在主题设置之前。
    const appThemePromise = ThemePackStore.loadInstalled(this.context).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Load installed theme packs failed: %{public}s', JSON.stringify(e));
      return 0;
    }).then(() => {
      return AppThemeSettingsStore.load(this.context);
    }).then((settings) => {
      AppThemeSettingsStore.applyToStorage(settings);
      return StartupCoverTextStore.load(this.context);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync app theme settings failed: %{public}s', JSON.stringify(e));
    });
    // The theme affects the first frame.
    this.themeBootstrapPromise = appThemePromise.then(() => {});
    // 新装机记下各项设置的初始内容，首次同步据此不让默认设置覆盖云端。阅读设置按主题存，要等主题恢复。
    this.themeBootstrapPromise.then(() => {
      setTimeout(() => {
        CloudSyncCoordinator.capturePreferenceBaseline(this.context).catch((error: Error) =>
          console.warn('记录新装机设置初始值失败', error.message));
      }, 3000);
    });
    Promise.all([this.themeBootstrapPromise, this.accountBootstrapPromise]).then(() => {
      this.membershipThemeTimer = setInterval(() => {
        MembershipThemeGuard.refresh(this.context).catch((error: Error) => console.warn('主题权益检查失败', error.message));
      }, 60000);
      return MembershipThemeGuard.refresh(this.context);
    }).then(() => {
      // Font and local-book cloud sync waits for the account and stays out of the first frames.
      CloudAutoSync.schedule(this.context, 8000);
    }).catch((error: Error) => console.warn('主题权益初始化检查失败', error.message));
    // Reader preferences and custom font registration are not needed to paint Index/Startup, so the first
    // content does not wait for them. They do wait for the theme: reader settings are kept per theme, and
    // loading before appThemeId is restored would read the default theme's copy (including its global font).
    // 自定义主题每套方案各有一份阅读设置，读取前先恢复正在使用的方案。
    this.readerBootstrapPromise = appThemePromise.then(() => {
      return CustomThemeSchemeStore.restoreActiveSchemeId(this.context).catch((e: Error) => {
        hilog.warn(0x0000, 'testTag', 'Restore custom theme scheme failed: %{public}s', JSON.stringify(e));
      });
    }).then(() => {
      return ReaderSettingsStore.load(this.context);
    }).then((settings) => {
      ReaderSettingsStore.applyToStorage(settings);
      if (AppStorage.get<boolean>('lanReaderEnabled')) {
        return lanReaderServer.start(this.context);
      }
      return LanReaderPasswordStore.restore(this.context);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync reader settings failed: %{public}s', JSON.stringify(e));
    });
    AppIconSettingsStore.load(this.context).then((settings) => {
      AppIconSettingsStore.applyToStorage(settings);
      return AppIconManager.syncCurrentIcon(this.context);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync app icon settings failed: %{public}s', JSON.stringify(e));
    });
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION) {
      ReadingContinuation.accept(this.context, want);
    }
    const launchTarget = this.handleLaunchWant(want);
    // 书架设置“继续阅读”只管从桌面图标的普通冷启动；卡片、快捷方式、接续、小艺意图和外部文件按各自入口打开。
    if (launchParam.launchReason === AbilityConstant.LaunchReason.START_ABILITY && !launchTarget &&
      !this.externalFileUri(want) && Object.keys(this.getLaunchParams(want)).length === 0 &&
      !RecentReadShortcut.isPending()) {
      ShelfPreload.markPlainLaunch();
      this.plainLaunch = true;
    }
  }

  onDestroy(): void {
    AiAccessPolicy.stop();
    if (this.membershipThemeTimer >= 0) clearInterval(this.membershipThemeTimer);
    lanReaderServer.stop().catch(() => undefined);
    WatchRemoteBridge.stop().catch(() => undefined);
    readStatsTracker.flush();
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.mainWindowStage = windowStage;
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    hilog.info(0x0000, 'testTag', 'StartupTrace onWindowStageCreate %{public}d', Date.now());

    Promise.all([this.themeBootstrapPromise, this.immersiveLightBootstrapPromise,
      this.memberSettingsBootstrapPromise, this.networkBootstrapPromise,
      this.smartGripBootstrapPromise, this.homeBackdropBootstrapPromise,
      this.homeTabBarBootstrapPromise, this.footprintBootstrapPromise,
      this.webParseBootstrapPromise, this.firstThemeBootstrapPromise]).finally(() => {
      if (!this.asksFirstTheme()) {
        this.loadStartupContent(windowStage);
        return;
      }
      // 次数先落盘再显示：选择页万一出问题，下次启动也数得到这一次。
      FirstLaunchThemeStore.noteShown(this.context).catch((e: Error) => {
        hilog.warn(0x0000, 'testTag', 'Note first theme page failed: %{public}s', JSON.stringify(e));
      }).finally(() => {
        this.loadStartupContent(windowStage, 'pages/ThemeWelcome');
      });
    });
  }

  /** 全新安装后第一次从桌面打开：先选一套主题再进书架。车机上按默认主题直接进。 */
  private asksFirstTheme(): boolean {
    return this.plainLaunch && FirstLaunchThemeStore.shouldAsk() && !CarScreenState.startsOnCar(this.context);
  }

  /** firstPage 不为空时先进这一页，否则按启动图决定进启动页还是直接进首页。 */
  private loadStartupContent(windowStage: window.WindowStage, firstPage: string = ''): void {
    const darkMode = AppStorage.get<boolean>('appDarkMode') || false;
    const activeThemeId = AppStorage.get<string>(AppThemeSettingsStore.KEY_THEME_ID) ||
      AppThemeSettingsStore.DEFAULT_THEME_ID;
    const customStartupImage = activeThemeId === ThemeIds.CUSTOM ?
      (AppStorage.get<string>(darkMode ?
        AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH :
        AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH) || '') : '';
    const usesSystemStartup = ThemeRuntime.startupThemeId(darkMode) === ThemeIds.PLAIN_DEFAULT &&
      !customStartupImage;
    const hasPendingImport = !!AppStorage.get<string>('pendingBookSourceImportUri') ||
      !!AppStorage.get<string>('pendingLocalBookImportUri');
    const initialPage = firstPage || (usesSystemStartup && !hasPendingImport ? 'pages/Index' : 'pages/Startup');
    windowStage.loadContent(initialPage, (err) => {
      if (err.code) {
        hilog.error(0x0000, 'testTag', 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(0x0000, 'testTag', 'StartupTrace %{public}s content loaded %{public}d',
        initialPage, Date.now());
      try {
        WindowGrayscaleStore.attach(windowStage.getMainWindowSync());
      } catch (error) {
        console.warn('墨水屏灰阶取主窗口失败:', error);
      }
      try {
        CarScreenState.attach(this.context, windowStage.getMainWindowSync());
      } catch (error) {
        console.warn('车机屏检测取主窗口失败:', error);
      }
      try {
        CrashContextTrail.watchPages(windowStage.getMainWindowSync().getUIContext());
      } catch (error) {
        console.warn('记录页面切换失败:', error);
      }
      this.syncStartupWindow(windowStage);
      this.scheduleDeferredStartupInitialization();
    });
  }

  private scheduleDeferredStartupInitialization(): void {
    if (this.deferredStartupScheduled) return;
    this.deferredStartupScheduled = true;
    // Let the first frame commit before registering a potentially large custom font file.
    setTimeout(() => {
      ReaderCacheBudget.scheduleStartupTrim();
      // 与缓存清理同一时机：删掉没有记录的离线音频、过了保留期的半截文件。
      setTimeout(() => {
        AudioOfflineStore.cleanupOrphans().catch((error: Error) => console.warn('清理离线音频残留失败:', error));
      }, 20000);
      // ReaderFontHelper only counts a font as registered when the UIContext registration succeeds, so a null
      // context here always fell back to the theme font when Index (not Startup) was the first page.
      this.readerBootstrapPromise
        .then(() => ReaderFontBootstrap.registerFromSettings(
          this.context, this.mainUIContext(), 'ability-after-first-content'))
        .then(() => {
          // 阅读页单独选的自定义字体等书架首屏忙完再预载，进程内第一次开书就不用在主线程现解析字体文件。
          setTimeout(() => {
            ReaderFontBootstrap.preloadStyledFonts(this.context).catch((e: Error) => {
              hilog.warn(0x0000, 'testTag', 'Reader styled font preload failed: %{public}s', JSON.stringify(e));
            });
          }, 1000);
        })
        .catch((e: Error) => {
          hilog.warn(0x0000, 'testTag', 'Deferred reader bootstrap failed: %{public}s', JSON.stringify(e));
        });
    }, 80);
  }

  private mainUIContext(): UIContext | null {
    if (!this.mainWindowStage) {
      return null;
    }
    try {
      return this.mainWindowStage.getMainWindowSync().getUIContext();
    } catch (e) {
      hilog.warn(0x0000, 'testTag', 'Get main UIContext failed: %{public}s', JSON.stringify(e));
      return null;
    }
  }

  // 接续拉起时系统调这里而不调 onWindowStageCreate；不迁移页面栈，冷启动按普通启动加载首页，
  // 热启动窗口里已有页面就保持原样（书由 onNewWant 里的接续数据打开）。
  onWindowStageRestore(windowStage: window.WindowStage): void {
    hilog.info(0x0000, 'testTag', 'Ability onWindowStageRestore loaded=%{public}s', String(!!this.mainWindowStage));
    if (this.mainWindowStage) return;
    this.onWindowStageCreate(windowStage);
  }

  onWindowStageDestroy(): void {
    releaseSystemBarListeners();
    WindowGrayscaleStore.detach();
    CarScreenState.detach();
    this.mainWindowStage = null;
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    ReaderCacheBudget.scheduleStartupTrim();
    ComicColorizer.setAppForeground(true);
    AmbientSound.setAppForeground(true);
    ReaderPageTurnSound.setAppForeground(true);
    WindowGrayscaleStore.reapply();
    CarScreenState.refresh();
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onForeground');
    readStatsTracker.setAppForeground(true);
    AppStorage.setOrCreate<number>('appLifecycleForegroundRevision', Date.now());
    // 手表翻页打开时注册接收；回前台时重扫一遍已连接的手表（换表、重新配对后 randomId 会变）。
    ReaderInputScopes.load(this.context).then((): Promise<void> => WatchRemoteBridge.sync(this.context))
      .catch((): void => {});
    if (AppStorage.get<boolean>('lanReaderEnabled') && !lanReaderServer.isRunning()) {
      lanReaderServer.start(this.context).catch((e: Error) => {
        hilog.warn(0x0000, 'testTag', 'Restart LAN reader failed: %{public}s', JSON.stringify(e));
      });
    } else if (AppStorage.get<boolean>('lanReaderEnabled')) {
      lanReaderServer.ensureBackgroundTask().catch((e: Error) => {
        hilog.warn(0x0000, 'testTag', 'Renew LAN reader background task failed: %{public}s', JSON.stringify(e));
      });
    }
    ThemeTrialManager.stopIfExpired();
    this.syncSystemColorMode(this.context.config);
    this.syncSystemFont(this.context.config, 'foreground');
    this.accountBootstrapPromise
      .then(() => {
        AiAccessPolicy.start();
        return HuaweiAccountService.renewSession(this.context);
      })
      .then(() => MembershipThemeGuard.refresh(this.context))
      .catch((e: Error) => {
        hilog.warn(0x0000, 'testTag', 'Renew account session failed: %{public}s', JSON.stringify(e));
      })
      .finally(() => {
        // A failed renewal must not skip the file sync; it checks login and membership itself.
        CloudAutoSync.schedule(this.context, 5000);
        setTimeout(() => {
          CloudSyncCoordinator.syncAutomatically(
            this.context, CloudSyncCoordinator.TRIGGER_FOREGROUND).catch((e: Error) => {
            hilog.warn(0x0000, 'testTag', 'Foreground cloud sync failed: %{public}s', JSON.stringify(e));
          });
        }, 1200);
      });
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'testTag', 'Ability onNewWant %{public}s', JSON.stringify(launchParam));
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION) {
      ReadingContinuation.accept(this.context, want);
    }
    let launchTarget = this.handleLaunchWant(want);
    if (launchTarget === 'bookSource' && !WebParseSettingsStore.enabled()) {
      // 规则文件只在网页解析开启后接收。
      AppStorage.setOrCreate('pendingBookSourceImportUri', '');
      HdsFeedback.showToast('请先在“我的 › 在线阅读”里开启网页解析');
      launchTarget = '';
    }
    if (launchTarget && this.mainWindowStage) {
      const targetUrl = launchTarget === 'bookSource' ? 'pages/BookSource' :
        launchTarget === 'themeImport' ? 'pages/ThemeSettings' :
        (launchTarget === 'audioBook' ? 'pages/AudioBook' : 'pages/Startup');
      this.mainWindowStage.getMainWindow().then((mainWindow: window.Window) => {
        const appRouter = mainWindow.getUIContext().getRouter();
        const state = appRouter.getState();
        if (this.routeMatches(state.name, state.path, targetUrl)) {
          return Promise.resolve();
        }
        // 首页在最上层且正是这本书在后台播放：打开首页自己的听书面板。再叠一个听书页的话，
        // 关面板要关两次，新页面在加载完之前被关掉还会把播放和系统媒体控件一起停掉。
        if (launchTarget === 'audioBook' && this.routeMatches(state.name, state.path, 'pages/Index') &&
          AppStorage.get<boolean>('globalTtsActive') === true && AppStorage.get<string>('globalTtsMode') === 'audio' &&
          AppStorage.get<string>('globalTtsBookUrl') === (AppStorage.get<string>('pendingAudioBookUrl') || '')) {
          AppStorage.setOrCreate('globalTtsPanelRequest', Date.now());
          return Promise.resolve();
        }
        if (launchTarget === 'audioBook') {
          return appRouter.pushUrl({
            url: targetUrl,
            params: {
              bookUrl: AppStorage.get<string>('pendingAudioBookUrl') || '',
              audioPanelAction: ''
            }
          });
        }
        return appRouter.pushUrl({ url: targetUrl });
      }).catch((e: Error) => {
        hilog.warn(0x0000, 'testTag', 'Open external file failed: %{public}s', JSON.stringify(e));
      });
    }
  }

  // 跨设备接续：带上在读的书和进度，对端打开到同一位置。
  onContinue(wantParam: Record<string, Object>): Promise<AbilityConstant.OnContinueResult> {
    return ReadingContinuation.collect(this.context, wantParam).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Collect continuation failed: %{public}s', JSON.stringify(e));
    }).then((): AbilityConstant.OnContinueResult => AbilityConstant.OnContinueResult.AGREE);
  }

  onBackground(): void {
    AiAccessPolicy.stop();
    ComicColorizer.setAppForeground(false);
    AmbientSound.setAppForeground(false);
    ReaderPageTurnSound.setAppForeground(false);
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onBackground');
    CrashContextTrail.flush();
    // 能正常退到后台，说明“继续阅读”这次自动开书没有卡死。
    ContinueReadingLaunchGuard.disarm(this.context);
    readStatsTracker.setAppForeground(false);
    // Page.onPageShow is shared by real route returns and a simple Home/lock-screen resume. Publish a
    // background revision so retained pages do not treat the foreground transition as a settings change.
    AppStorage.setOrCreate<number>('appLifecycleBackgroundRevision', Date.now());
    ReaderProgressCheckpoint.request('ability-background').then(() => {
      // Keep the background upload behind the local checkpoint so it cannot publish a stale page number.
      return CloudSyncCoordinator.syncAutomatically(
        this.context, CloudSyncCoordinator.TRIGGER_BACKGROUND);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Background cloud sync failed: %{public}s', JSON.stringify(e));
    });
  }

  onMemoryLevel(level: AbilityConstant.MemoryLevel): void {
    ComicColorizer.onMemoryPressure(level);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.syncSystemColorMode(newConfig);
    CarScreenState.refresh();
    this.syncSystemFont(newConfig, 'configuration-update');
  }

  private syncSystemFont(config: Configuration, source: string): void {
    const fontId = config.fontId || '';
    if (!fontId || fontId === this.systemFontId) {
      return;
    }
    const known = !!this.systemFontId;
    this.systemFontId = fontId;
    if (!known) {
      return;
    }
    // 等阅读设置载入后再处理，回写的系统字体名才不会被启动流程用旧值盖掉。
    // 回调先于 ArkUI 收到这次配置变化（日志里相差约 30ms），延后一点，等它装好新的主题字体再清缓存、重排。
    this.readerBootstrapPromise.then(() => {
      setTimeout(() => {
        ReaderFontBootstrap.onSystemFontChanged(this.context, this.mainUIContext(), source);
      }, 500);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'testTag', 'Sync system font failed: %{public}s', JSON.stringify(e));
    });
  }

  private syncSystemColorMode(config: Configuration): void {
    const mode = AppStorage.get<string>('appThemeMode') || 'system';
    this.applyThemeColorMode(mode, config);
  }

  private applyThemeColorMode(mode: string, config: Configuration): void {
    const normalizedMode = AppThemeModeStore.normalizeMode(mode);
    AppStorage.setOrCreate('appThemeMode', normalizedMode);
    if (normalizedMode === 'dark') {
      AppStorage.setOrCreate('appDarkMode', true);
      this.setApplicationColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      this.refreshModeDependentTheme(true);
      return;
    }
    if (normalizedMode === 'light') {
      AppStorage.setOrCreate('appDarkMode', false);
      this.setApplicationColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      this.refreshModeDependentTheme(false);
      return;
    }
    this.setApplicationColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    const darkMode = config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate('appDarkMode', darkMode);
    this.refreshModeDependentTheme(darkMode);
  }

  private refreshModeDependentTheme(darkMode: boolean): void {
    // Foregrounding the ability does not imply that the effective theme changed.
    // Re-publishing an unchanged custom theme increments themeRevision and forces
    // every visible ArkUI form to rebuild, which can reset native text editors.
    const themeKey = `${ThemeRuntime.currentThemeId()}:${darkMode ? 'dark' : 'light'}`;
    if (this.modeDependentThemeKey === themeKey) {
      return;
    }
    this.modeDependentThemeKey = themeKey;
    AppThemeSettingsStore.reapplyCustomForMode(darkMode);
    ReaderFontBootstrap.applyApplicationFont(this.context, 'mode-dependent-theme');
  }

  private setApplicationColorMode(colorMode: ConfigurationConstant.ColorMode): void {
    AppColorModeApplier.apply(this.context, colorMode);
  }

  private handleLaunchWant(want: Want): string {
    hilog.info(0x0000, 'testTag',
      'Launch want action=%{public}s type=%{public}s uri=%{private}s params=%{public}s',
      want.action || '', want.type || '', want.uri || '', this.wantParameterKeys(want));
    const externalUri = this.externalFileUri(want);
    const externalName = this.externalFileNameHint(want, externalUri);
    const externalFormat = externalUri ? this.externalFileFormat(want, externalUri, externalName) : '';
    if (externalUri && externalFormat === 'qytheme') {
      AppStorage.setOrCreate('pendingThemeImportUri', externalUri);
      const nonce = AppStorage.get<number>('pendingThemeImportNonce') || 0;
      AppStorage.setOrCreate('pendingThemeImportNonce', nonce + 1);
      return 'themeImport';
    }
    if (externalUri && externalFormat === 'qybook') {
      // 碰一碰收到的在线书：加入书架（需本机有对应规则）并打开到对方的阅读位置。
      // 只在网页解析开启时接收；冷启动时开关还在恢复，等它读完再判断。
      const raw = this.readExternalText(externalUri);
      this.webParseBootstrapPromise.finally(() => {
        if (!WebParseSettingsStore.enabled()) {
          HdsFeedback.showToast('请先在“我的 › 在线阅读”里开启网页解析');
        } else if (raw) {
          ReadingContinuation.acceptRaw(this.context, raw);
        }
      });
      return '';
    }
    if (externalUri && externalFormat === 'json') {
      AppStorage.setOrCreate('pendingBookSourceImportUri', externalUri);
      const nonce = AppStorage.get<number>('pendingBookSourceImportNonce') || 0;
      AppStorage.setOrCreate('pendingBookSourceImportNonce', nonce + 1);
      return 'bookSource';
    }
    if (externalUri && (externalFormat === 'txt' || externalFormat === 'epub' || externalFormat === 'mobi' ||
      externalFormat === 'azw3' || externalFormat === 'azw' || externalFormat === 'fb2' || externalFormat === 'fbz' ||
      externalFormat === 'pdf')) {
      AppStorage.setOrCreate('pendingLocalBookImportUri', externalUri);
      AppStorage.setOrCreate('pendingLocalBookImportFormat', externalFormat);
      AppStorage.setOrCreate('pendingLocalBookImportName', externalName);
      const nonce = AppStorage.get<number>('pendingLocalBookImportNonce') || 0;
      AppStorage.setOrCreate('pendingLocalBookImportNonce', nonce + 1);
      return 'localBook';
    }
    const params = this.getLaunchParams(want);
    if (params['bookSourceCheckAction'] === 'open') {
      AppStorage.setOrCreate('bookSourceCheckOpenNonce', Date.now());
      return 'bookSource';
    }
    if (params['audioBookAction'] === 'openPanel' && params['bookUrl']) {
      AppStorage.setOrCreate('pendingAudioBookUrl', params['bookUrl']);
      return 'audioBook';
    }
    if (params['cacheAction'] === 'cancelFullTextCache') {
      FullTextCacheCancelCoordinator.request(params['cacheTaskKey'] || '', params['bookUrl'] || '');
      return '';
    }
    const action = params['shortcutAction'];
    if (action === OPEN_BOOK_SHORTCUT_ACTION) {
      const bookUrl = params['bookUrl'];
      if (bookUrl) {
        RecentReadShortcut.requestBook(bookUrl);
      }
    } else if (action === OPEN_SHELF_SHORTCUT_ACTION) {
      RecentReadShortcut.requestShelf();
    }
    return '';
  }

  private externalFileFormat(want: Want, uri: string, fileNameHint: string): string {
    const uriExtension = this.externalFileExtension(uri);
    const nameExtension = this.externalFileExtension(fileNameHint);
    const extension = this.isSupportedExternalExtension(uriExtension) ? uriExtension : nameExtension;
    if (this.isSupportedExternalExtension(extension)) return extension;
    const type = (want.type || '').toLowerCase();
    // 万象轻页（io.qingye.modular）给同样的扩展名定义了自己的类型名，两个应用都装时文件可能带对方的类型名进来
    if (type === 'io.legado.read.qytheme' || type === 'io.qingye.modular.qytheme') return 'qytheme';
    if (type === QYBOOK_UTD || type === 'io.qingye.modular.qybook') return 'qybook';
    if (type === 'application/json' || type === 'text/json' || type === 'application/x-json' ||
      type === 'general.json') return 'json';
    if (type === 'general.epub' || type === 'application/epub+zip' ||
      type === 'application/x-epub+zip') return 'epub';
    if (type === 'com.amazon.mobi' || type === 'application/x-mobipocket-ebook') return 'mobi';
    if (type === 'com.amazon.azw3' || type === 'application/vnd.amazon.mobi8-ebook' ||
      type === 'application/azw3') return 'azw3';
    if (type === 'com.amazon.azw') return 'azw';
    if (type === 'io.legado.read.fb2' || type === 'io.qingye.modular.fb2' || type === 'application/x-fictionbook+xml' ||
      type === 'application/x-fictionbook' || type === 'text/fb2+xml') return 'fb2';
    if (type === 'io.legado.read.fbz' || type === 'io.qingye.modular.fbz' ||
      type === 'application/x-zip-compressed-fb2') return 'fbz';
    if (type === 'com.adobe.pdf' || type === 'application/pdf') return 'pdf';
    const sniffed = this.sniffExternalFileFormat(uri);
    if (sniffed) return sniffed;
    if (type === 'general.plain-text' || type === 'text/plain' || type === 'general.text') return 'txt';
    return '';
  }

  private externalFileUri(want: Want): string {
    const directUri = this.externalFileUriFromValue(want.uri);
    if (directUri) return directUri;
    const parameters = want.parameters;
    if (!parameters) return '';
    const preferredKeys = ['ability.params.stream', 'ohos.extra.param.key.stream', 'uri', 'fileUri', 'shareUri'];
    for (const key of preferredKeys) {
      const preferredUri = this.externalFileUriFromValue(parameters[key]);
      if (preferredUri) return preferredUri;
    }
    for (const key of Object.keys(parameters)) {
      const candidate = this.externalFileUriFromValue(parameters[key]);
      if (candidate) return candidate;
    }
    return '';
  }

  private externalFileUriFromValue(value: Object | undefined): string {
    if (typeof value === 'string') {
      const text = value.trim();
      if (this.isExternalFileUri(text)) return text;
      if ((text.startsWith('[') && text.endsWith(']')) || (text.startsWith('{') && text.endsWith('}'))) {
        try {
          return this.externalFileUriFromValue(JSON.parse(text) as Object);
        } catch (_) {
        }
      }
      return '';
    }
    if (Array.isArray(value)) {
      const items = value as Object[];
      for (let i = 0; i < items.length; i++) {
        const item: Object = items[i];
        const candidate = this.externalFileUriFromValue(item);
        if (candidate) return candidate;
      }
      return '';
    }
    if (value && typeof value === 'object') {
      const record = value as Record<string, Object>;
      for (const key of Object.keys(record)) {
        const candidate = this.externalFileUriFromValue(record[key]);
        if (candidate) return candidate;
      }
    }
    return '';
  }

  private isExternalFileUri(value: string): boolean {
    const lower = value.toLowerCase();
    return lower.startsWith('file://') || lower.startsWith('datashare://') ||
      lower.startsWith('content://') || value.startsWith('/');
  }

  private externalFileNameHint(want: Want, uri: string): string {
    const uriExtension = this.externalFileExtension(uri);
    if (this.isSupportedExternalExtension(uriExtension)) return this.externalFileName(uri);
    const parameters = want.parameters;
    if (!parameters) return '';
    const preferredKeys = ['fileName', 'filename', 'displayName', 'name', 'title',
      'ohos.extra.param.key.contentTitle'];
    for (const key of preferredKeys) {
      const hint = this.externalFileNameFromValue(parameters[key]);
      if (hint) return hint;
    }
    for (const key of Object.keys(parameters)) {
      const hint = this.externalFileNameFromValue(parameters[key]);
      if (hint) return hint;
    }
    return '';
  }

  private externalFileNameFromValue(value: Object | undefined): string {
    if (typeof value === 'string') {
      const text = value.trim();
      return this.isSupportedExternalExtension(this.externalFileExtension(text)) ?
        this.externalFileName(text) : '';
    }
    if (Array.isArray(value)) {
      const items = value as Object[];
      for (let i = 0; i < items.length; i++) {
        const item: Object = items[i];
        const hint = this.externalFileNameFromValue(item);
        if (hint) return hint;
      }
    }
    return '';
  }

  private sniffExternalFileFormat(uri: string): string {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const buffer = new ArrayBuffer(8192);
      const readLength = fs.readSync(file.fd, buffer, { offset: 0, length: buffer.byteLength });
      if (readLength >= 4) {
        const bytes = new Uint8Array(buffer, 0, readLength);
        if (readLength >= 5 && bytes[0] === 0x25 && bytes[1] === 0x50 && bytes[2] === 0x44 &&
          bytes[3] === 0x46 && bytes[4] === 0x2D) return 'pdf';
        if (bytes[0] === 0x50 && bytes[1] === 0x4B &&
          ((bytes[2] === 0x03 && bytes[3] === 0x04) || (bytes[2] === 0x05 && bytes[3] === 0x06))) {
          return 'epub';
        }
        // PalmDB 头第 60 字节起是类型与创建者标识。
        if (readLength >= 68 && util.TextDecoder.create('utf-8').decodeWithStream(bytes.subarray(60, 68),
          { stream: false }) === 'BOOKMOBI') {
          return 'mobi';
        }
        const text = util.TextDecoder.create('utf-8').decodeWithStream(bytes, { stream: false })
          .replace(/^\uFEFF/, '').trim();
        if (text.startsWith('{') || text.startsWith('[')) return 'json';
        if (text.startsWith('<') && /<FictionBook[\s>]/.test(text)) return 'fb2';
        return 'txt';
      }
    } catch (e) {
      hilog.warn(0x0000, 'testTag', 'Sniff external file failed: %{public}s', JSON.stringify(e));
    } finally {
      if (file) {
        try {
          fs.closeSync(file);
        } catch (_) {
        }
      }
    }
    return '';
  }

  private isSupportedExternalExtension(extension: string): boolean {
    return extension === 'json' || extension === 'txt' || extension === 'epub' || extension === 'mobi' ||
      extension === 'azw3' || extension === 'azw' || extension === 'fb2' || extension === 'fbz' || extension === 'pdf' ||
      extension === 'qytheme' || extension === 'qybook';
  }

  private readExternalText(uri: string): string {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const buffer = new ArrayBuffer(256 * 1024);
      const readLength = fs.readSync(file.fd, buffer, { offset: 0, length: buffer.byteLength });
      return util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(buffer, 0, readLength),
        { stream: false });
    } catch (e) {
      hilog.warn(0x0000, 'testTag', 'Read external text failed: %{public}s', JSON.stringify(e));
      return '';
    } finally {
      if (file) {
        try {
          fs.closeSync(file);
        } catch (_) {
        }
      }
    }
  }

  private externalFileName(uriOrName: string): string {
    const clean = uriOrName.split('?')[0].split('#')[0];
    let decoded = clean;
    try {
      decoded = decodeURIComponent(clean);
    } catch (_) {
    }
    return decoded.substring(Math.max(decoded.lastIndexOf('/'), decoded.lastIndexOf('\\')) + 1);
  }

  private externalFileExtension(uri: string): string {
    const cleanUri = uri.split('?')[0].split('#')[0];
    let decoded = cleanUri;
    try {
      decoded = decodeURIComponent(cleanUri);
    } catch (_) {
    }
    const fileName = decoded.substring(decoded.lastIndexOf('/') + 1).toLowerCase();
    const dot = fileName.lastIndexOf('.');
    return dot >= 0 ? fileName.substring(dot + 1) : '';
  }

  private wantParameterKeys(want: Want): string {
    return want.parameters ? Object.keys(want.parameters).join(',') : '';
  }

  private routeMatches(name: string, path: string, targetUrl: string): boolean {
    const targetName = targetUrl.substring(targetUrl.lastIndexOf('/') + 1);
    return name === targetName || path === targetUrl || path.endsWith(`/${targetName}`);
  }

  private getLaunchParams(want: Want): Record<string, string> {
    const result: Record<string, string> = {};
    const parameters = want.parameters;
    if (!parameters) {
      return result;
    }

    const shortcutAction = parameters['shortcutAction'];
    if (typeof shortcutAction === 'string') {
      result['shortcutAction'] = shortcutAction;
    }
    const bookUrl = parameters['bookUrl'];
    if (typeof bookUrl === 'string') {
      result['bookUrl'] = bookUrl;
    }
    const cacheAction = parameters['cacheAction'];
    if (typeof cacheAction === 'string') {
      result['cacheAction'] = cacheAction;
    }
    const cacheTaskKey = parameters['cacheTaskKey'];
    if (typeof cacheTaskKey === 'string') {
      result['cacheTaskKey'] = cacheTaskKey;
    }
    const bookSourceCheckAction = parameters['bookSourceCheckAction'];
    if (typeof bookSourceCheckAction === 'string') {
      result['bookSourceCheckAction'] = bookSourceCheckAction;
    }
    const audioBookAction = parameters['audioBookAction'];
    if (typeof audioBookAction === 'string') {
      result['audioBookAction'] = audioBookAction;
    }

    const cardParams = parameters['params'];
    if (typeof cardParams === 'string') {
      try {
        const parsed = JSON.parse(cardParams) as Record<string, Object>;
        const parsedAction = parsed['shortcutAction'];
        if (typeof parsedAction === 'string') {
          result['shortcutAction'] = parsedAction;
        }
        const parsedBookUrl = parsed['bookUrl'];
        if (typeof parsedBookUrl === 'string') {
          result['bookUrl'] = parsedBookUrl;
        }
        const parsedCacheAction = parsed['cacheAction'];
        if (typeof parsedCacheAction === 'string') {
          result['cacheAction'] = parsedCacheAction;
        }
        const parsedCacheTaskKey = parsed['cacheTaskKey'];
        if (typeof parsedCacheTaskKey === 'string') {
          result['cacheTaskKey'] = parsedCacheTaskKey;
        }
        const parsedBookSourceCheckAction = parsed['bookSourceCheckAction'];
        if (typeof parsedBookSourceCheckAction === 'string') {
          result['bookSourceCheckAction'] = parsedBookSourceCheckAction;
        }
      } catch (e) {
        hilog.warn(0x0000, 'testTag', 'Parse card params failed: %{public}s', JSON.stringify(e));
      }
    }
    return result;
  }

  private syncStartupWindow(windowStage: window.WindowStage): void {
    setTimeout(() => {
      windowStage.getMainWindow().then((mainWindow) => {
        const darkMode = AppStorage.get<boolean>('appDarkMode') || false;
        const bg = ThemeRuntime.pageColor(darkMode);
        mainWindow.setWindowBackgroundColor(bg);
        mainWindow.setWindowLayoutFullScreen(true);
        mainWindow.setWindowSystemBarEnable(['navigation', 'status']);
        syncDesktopTitleBar(mainWindow, darkMode);
        mainWindow.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          isStatusBarLightIcon: darkMode,
          statusBarContentColor: systemBarContentColor(darkMode, ThemeRuntime.primaryTextColor(darkMode)),
          navigationBarColor: bg,
          isNavigationBarLightIcon: darkMode,
          navigationBarContentColor: ThemeRuntime.primaryTextColor(darkMode)
        });
      }).catch((err: Error) => {
        hilog.warn(0x0000, 'testTag', 'Startup window sync failed: %{public}s', JSON.stringify(err));
      });
    }, 0);
  }

}
