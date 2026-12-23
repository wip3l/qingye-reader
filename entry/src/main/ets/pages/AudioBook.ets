import { BookCoverResolver } from '../utils/BookCoverResolver';
import image from '@ohos.multimedia.image';
import { HomeRoute } from '../utils/HomeRoute';
import { RecentReadShortcut } from '../utils/RecentReadShortcut';
import { ShelfCoverLocator } from '../utils/ShelfCoverLocator';
import { AudioSheetTransition, AUDIO_SHEET_ENTER_DURATION, AUDIO_SHEET_EXIT_DURATION } from '../utils/AudioSheetTransition';
import { ThemeBookCoverSettings } from '../utils/ThemeBookCoverSettings';
import { BookCover } from '../components/book/BookCover';
import { NativeSourceService, NativeVoiceOption, Book, BookChapter, BookSource, BookTypeSupport } from '@legado/sourceengine';
import { promptAction, router } from '@kit.ArkUI';
import { common, WantAgent } from '@kit.AbilityKit';
import { BackgroundPermit } from '../utils/BackgroundPermit';
import { avSession } from '../platform/MediaSession';
import { createLaunchAgent } from '../platform/LaunchAgent';
import { AppDatabase } from '../model/data/AppDatabase';
import { ReadBookEngine } from '../core/book/ReadBookEngine';
import { WebBookService } from '../core/book/WebBookService';
import { BookSourceDataUrlSupport } from '../core/book/BookSourceDataUrlSupport';
import { AudioUrlResolver } from '../core/book/AudioUrlResolver';
import { AudioOfflineStore } from '../core/book/AudioOfflineStore';
import { AudioOfflineDownloadPrompt } from '../utils/AudioOfflineDownloadPrompt';
import { AudioOfflineSettingsStore } from '../utils/AudioOfflineSettingsStore';
import { AudioBookSettingsStore } from '../utils/AudioBookSettingsStore';
import { AudioPrefetch } from '../utils/AudioPrefetch';
import { AudioBookAvSessionHolder } from '../utils/AudioBookMediaSession';
import { ReaderCacheBudgetPolicy } from '../core/book/ReaderCacheBudgetPolicy';
import { AudioStartTiming, RemoteAudioPlayback, RemoteAudioPlaybackListener } from '../utils/RemoteAudioPlayback';
import { ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { PlaybackSpeed } from '../utils/PlaybackSpeed';
import { AudioSkipRange } from '../utils/AudioSkipRange';
import { BookCoverCache } from '../utils/BookCoverCache';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ProgressSliderDefaults, ProgressSliderModifier, ThemeProgressBar } from '../theme/ThemeProgressBar';
import { ReaderTtsPlayerPanel } from '../components/ReaderTtsPlayerPanel';
import { TtsCatalogSheet, CatalogTitleDataSource } from '../components/TtsCatalogSheet';
import { BookSourceStageRuntimeHost } from '../components/BookSourceStageRuntimeHost';
import { BookSourceAudioWebRuntimeHost } from '../components/BookSourceAudioWebRuntimeHost';
import { WebBookFetchRuntimeHost } from '../components/WebBookFetchRuntimeHost';
import { HdsFeedback } from '../utils/HdsFeedback';
import { SourceShelfEvents } from '../utils/SourceShelfEvents';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { SearchExplorePendingBook } from '../utils/SearchExplorePendingBook';
import { SearchBookShelfHelper } from '../utils/SearchBookShelfHelper';
import { NewBookGroupStore } from '../utils/NewBookGroupStore';
import { NewBookGroup } from '../utils/NewBookGroup';
import { BookMarkService } from '../core/mark/BookMarkService';
import { PendingTrialBookCleanup } from '../utils/PendingTrialBookCleanup';
import { DialogStyle } from '../theme/DialogStyle';
import { ThemedDialog } from '../utils/ThemedDialog';

/** 书源解析出音频地址的总时限。WebView 嗅探本身最多 15 秒，失败后还会回退 HTTP 规则。 */
const AUDIO_URL_RESOLVE_TIMEOUT_MS = 30000;
/**
 * 本章还剩这么久（按倍速折成实际时间）时先取好下一章的音频地址。章末再取，两章之间要静音好几秒：
 * 熄屏戴蓝牙耳机时音频通路很快转待机，后台任务一旦被挂起应用就被冻住，下一章要到解锁才接上。
 */
const NEXT_CHAPTER_PREFETCH_LEAD_MS = 60000;
// 听书在 BackgroundPermit 里登记用的名字；整个进程只有一个听书播放器，所以各个听书页共用。
const AUDIO_PERMIT_OWNER = 'audiobook';

class AudioBookPlaybackListener implements RemoteAudioPlaybackListener {
  private readonly stateCallback: (state: string) => void;
  private readonly positionCallback: (positionMs: number, durationMs: number) => void;
  private readonly completedCallback: () => void;
  private readonly errorCallback: (message: string) => void;

  constructor(stateCallback: (state: string) => void,
    positionCallback: (positionMs: number, durationMs: number) => void,
    completedCallback: () => void, errorCallback: (message: string) => void) {
    this.stateCallback = stateCallback;
    this.positionCallback = positionCallback;
    this.completedCallback = completedCallback;
    this.errorCallback = errorCallback;
  }

  onStateChanged(state: string): void { this.stateCallback(state); }
  onPositionChanged(positionMs: number, durationMs: number): void {
    this.positionCallback(positionMs, durationMs);
  }
  onPlaybackCompleted(): void { this.completedCallback(); }
  onPlaybackError(message: string): void { this.errorCallback(message); }
}

@Entry
@Component
struct AudioBookPage {
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  // 加密的书源封面解密完成后递增，读取它的封面会重新取到本地文件地址。
  @StorageProp('sourceCoverRevision') sourceCoverRevision: number = 0;
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('launchShortcutNonce') @Watch('openPendingShortcut') launchShortcutNonce: number = 0;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageLink('appThemeBookCoverEnabled') @Watch('onThemeBookCoverChanged')
  themeBookCoverEnabled: boolean = false;
  @StorageLink('appThemeBookFrameEnabled') @Watch('onThemeBookCoverChanged')
  themeBookFrameEnabled: boolean = false;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @State book: Book | null = null;
  /** 从搜索、发现试听的临时书为 false：播放面板右上角显示“加入书架”而不是“下载”。 */
  @State bookOnShelf: boolean = true;
  private addingToShelf: boolean = false;
  @State chapters: BookChapter[] = [];
  /** 已下载音频的章节序号 → 下载时间。 */
  @State offlineChapterDates: Map<number, number> = new Map();
  @State offlineBookBytes: number = 0;
  @StorageLink('shelfUpdateTime') @Watch('onShelfUpdateTimeChanged') shelfUpdateTime: number = 0;
  @StorageLink('audioOfflineRevision') @Watch('onShelfUpdateTimeChanged') audioOfflineRevision: number = 0;
  @State chapterIndex: number = 0;
  @State positionMs: number = 0;
  @State durationMs: number = 0;
  @State playbackState: string = 'idle';
  @State speed: number = 1;
  @State statusText: string = '正在加载听书信息…';
  // 打开页面后读书籍、目录这段时间也算加载中，播放面板据此显示加载状态。
  @State openingBook: boolean = true;
  @State showChapterList: boolean = false;
  @StorageLink('globalTtsAudioCatalogReverseOrder') @Watch('onChapterOrderChanged')
  chapterReverseOrder: boolean = false;
  private voiceDialogSession: SystemDialogSession = new SystemDialogSession();
  @State @Watch('onSystemDialogFlagChanged') showVoiceDialog: boolean = false;
  @State voiceCodeInput: string = '';
  @State audioVoiceCode: string = '';
  @State audioVoiceTitles: string[] = ['默认'];
  @State audioVoiceIndex: number = 0;
  @State sleepMinutes: number = 0;
  @State sleepRemainingSeconds: number = 0;
  @State audioOptionsPanel: number = 0;
  @State viewportHeight: number = 720;
  private bookUrl: string = '';
  @State source: BookSource | null = null;
  private openedWithShelfAnimation: boolean = false;
  private openedFromShortcut: boolean = false;
  private shortcutReplacedPreviousPage: boolean = false;
  /** 从桌面卡片进来、系统正在播打开应用的动画：进场不播转场。 */
  private shortcutEnteredDirectly: boolean = false;
  private closing: boolean = false;
  private playback: RemoteAudioPlayback = RemoteAudioPlayback.get();
  private playbackListener: RemoteAudioPlaybackListener = new AudioBookPlaybackListener(
    (state: string): void => {
      // 刚打开、书还没加载完的页面不处理：挂上播放器时会立刻收到一次"正在播放"，
      // 这时处理会拿空的书名和章节去改通知栏的媒体控件。加载完后由 loadBook 同步一次。
      if (this.handlesPlaybackEvents()) this.onPlaybackStateChanged(state);
    },
    // 切章后新章节地址就绪前，上一章仍在播放；它的进度、播完和报错不能记到新章节头上。
    (positionMs: number, durationMs: number): void => {
      if (this.isPlaybackOnCurrentChapter()) this.onPlaybackPositionChanged(positionMs, durationMs);
    },
    (): void => {
      if (this.isPlaybackOnCurrentChapter()) this.onPlaybackCompleted();
    },
    (message: string): void => {
      if (this.isPlaybackOnCurrentChapter()) this.onPlaybackError(message);
    });
  private progressSaveTimerId: number = -1;
  private progressSaveQueue: Promise<void> = Promise.resolve();
  private sleepTimerId: number = -1;
  private speedSaveTimerId: number = -1;
  private skipSaveTimerId: number = -1;
  /** 本书跳过的片头、片尾秒数，见 AudioSkipRange。 */
  private skipHeadSeconds: number = 0;
  private skipTailSeconds: number = 0;
  /** 从片头之后开始播放的章节；等知道总时长后核对是否够长、再弹提示。-1 表示没有。 */
  private headSkipPendingChapter: number = -1;
  /** 跳片尾进入的下一章跳片头时不再单独提示，跳片尾的提示已经说过了。 */
  private headSkipQuiet: boolean = false;
  private nextHeadSkipQuiet: boolean = false;
  /** 用户点了“听完上集”的章节：这一章不再跳片尾。 */
  private tailSkipDisabledChapter: number = -1;
  private lastObservedPositionMs: number = 0;
  private lastObservedAt: number = 0;
  /** 最近一次跳过，提示还在时可以撤回。 */
  private skipUndoKind: string = '';
  private skipUndoChapter: number = -1;
  private skipUndoDurationMs: number = 0;
  private skipUndoExpiresAt: number = 0;
  private playbackRetryCount: number = 0;
  private chapterDataSource: CatalogTitleDataSource = new CatalogTitleDataSource();
  private chapterScroller: ListScroller = new ListScroller();
  private loadingSerial: number = 0;
  private lastAvSessionPositionUpdateAt: number = 0;
  /** 已提前取过地址的下一章（书地址#序号），每章只取一次。 */
  private nextChapterPrefetchKey: string = '';
  /** 本章播完、正在自动接下一章：系统媒体控件一直报“播放中”，不在两章之间报停止或缓冲。 */
  private autoAdvancing: boolean = false;
  private lastMediaChapterCommandAt: number = 0;
  private floatingSessionOwnerId: string = '';
  private pendingPanelAction: string = '';
  private lastFloatingPositionUpdateAt: number = 0;
  private stopPlaybackPromise: Promise<void> | null = null;
  private pageVisible: boolean = true;
  private latestPositionMs: number = 0;
  private latestDurationMs: number = 0;
  /** 关了自动播放时，打开后停在上次位置、还没点过播放。这时没有播放器，进度也没变，不用存。 */
  private awaitingFirstPlay: boolean = false;
  /** 本页自己的引擎，见 contentEngine。 */
  private ownEngine: ReadBookEngine | null = null;
  private ownEngineOpening: Promise<ReadBookEngine> | null = null;

  aboutToAppear(): void {
    this.syncBars();
    const params = router.getParams() as Record<string, string>;
    this.bookUrl = params?.['bookUrl'] || '';
    this.floatingSessionOwnerId = `audio_${this.bookUrl}`;
    this.pendingPanelAction = params?.['audioPanelAction'] || '';
    this.openedWithShelfAnimation = params?.['shelfBookOpening'] === 'true';
    this.openedFromShortcut = params?.['shortcutEntry'] === 'true';
    this.shortcutReplacedPreviousPage = params?.['shortcutReplace'] === 'true';
    this.shortcutEnteredDirectly = params?.['shortcutDirect'] === 'true';
    // 听书页按播放器进出（见 pageTransition），下面那一页不动；书架那套整页 0 时长转场到这里就不再需要。
    AudioSheetTransition.attach();
    AppStorage.setOrCreate<boolean>('shelfReaderDirectTransition', false);
    this.playback.attach(this.playbackListener);
    if (this.bookUrl && this.playback.bookUrl === this.bookUrl && this.playback.mediaUrl) {
      // 从书架胶囊回到正在播放的这本书：沿用播放器状态，不显示加载中。
      this.playbackState = this.playback.state;
      this.openingBook = false;
    }
    this.loadBook();
  }

  onPageShow(): void {
    this.pageVisible = true;
    this.syncBars();
    this.playback.attach(this.playbackListener);
    // 书还没加载完时不接管：这时的章节号还不对，切章命令会跳到错误的章节。加载完由 loadBook 接管。
    if (this.book && this.playback.bookUrl === this.book.bookUrl) this.claimMediaCommands();
    this.restoreSleepTimerUi();
    this.refreshVoiceSource();
    this.openPendingShortcut();
  }

  onPageHide(): void {
    this.pageVisible = false;
  }

  onBackPress(): boolean {
    this.closePage();
    return true;
  }

  aboutToDisappear(): void {
    AudioSheetTransition.detach();
    this.saveProgressNow(true);
    if (!ReaderTtsFloatingSession.isOwner(this.floatingSessionOwnerId)) {
      this.playback.detach(this.playbackListener);
      this.clearProgressSaveTimer();
    } else {
      this.detachContentEngine();
    }
    this.clearSleepTimer();
  }

  /**
   * 取音频地址用的引擎。共享引擎跟着当前打开的阅读页、视频页走：听书页关掉后在后台接着播，这时打开别的书，
   * 共享引擎就换成了那本书，再按本书的章节序号去取，拿到的是那本书的正文（刷新重取还会删掉它的正文缓存）。
   * 所以离开页面时先复制一份备着（detachContentEngine），共享引擎换了书就改用它，没复制到再另开一个。
   * 共享引擎还是本书时照旧用它：书源要网页验证时只有它能弹出验证页。
   */
  private async contentEngine(book: Book): Promise<ReadBookEngine> {
    const shared = ReadBookEngine.get();
    if (shared.book?.bookUrl === book.bookUrl && shared.chapters.length > 0) return shared;
    if (this.ownEngine) return this.ownEngine;
    let opening = this.ownEngineOpening;
    if (!opening) {
      const worker = ReadBookEngine.createBackgroundWorker();
      opening = worker.openBook(book).then((): ReadBookEngine => {
        this.ownEngine = worker;
        return worker;
      });
      this.ownEngineOpening = opening;
    }
    try {
      return await opening;
    } finally {
      if (this.ownEngineOpening === opening) this.ownEngineOpening = null;
    }
  }

  /** 页面关掉、播放留在后台时调用：趁共享引擎还是本书，连同已取到的章节地址复制一份。 */
  private detachContentEngine(): void {
    if (this.ownEngine || !this.book) return;
    this.ownEngine = ReadBookEngine.forkSession(this.book.bookUrl);
  }

  /** 从底部滑上来、向底部滑下去，与左上角向下箭头的关闭含义一致；只有从桌面卡片进来时直接就位。 */
  pageTransition() {
    PageTransitionEnter({
      type: RouteType.Push,
      duration: this.shortcutEnteredDirectly ? 0 : AUDIO_SHEET_ENTER_DURATION,
      curve: Curve.FastOutSlowIn
    })
      .slide(SlideEffect.Bottom)
    PageTransitionExit({ type: RouteType.Pop, duration: AUDIO_SHEET_EXIT_DURATION, curve: Curve.FastOutLinearIn })
      .slide(SlideEffect.Bottom)
  }

  audioPanelTransition(): TransitionEffect {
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

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ReaderTtsPlayerPanel({
        darkMode: this.appDarkMode,
        accentColor: this.accentColor(),
        playButtonColor: ThemeRuntime.buttonColor(this.appDarkMode),
        primaryTextColor: this.primaryTextColor(),
        subTextColor: this.subTextColor(),
        panelColor: ThemeRuntime.glassPanelColor(this.appDarkMode, '', 'panel'),
        backgroundThemeId: ThemeRuntime.ttsPanelThemeId(this.appDarkMode),
        topInset: this.statusBarHeight,
        bottomInset: this.navBarHeight,
        viewportHeight: this.viewportHeight,
        hostAudioPage: true,
        hostBookName: this.book?.name || '',
        hostChapterTitle: this.currentChapter()?.title || '',
        hostIntro: this.book ? this.displayIntro() : '',
        hostBookUrl: this.bookUrl,
        hostSessionOwnerId: this.floatingSessionOwnerId,
        hostCover: this.book ? this.panelCover() : '',
        hostPlaying: this.isPlaying(),
        hostStatusText: this.panelStatusText(),
        hostBusy: this.isPanelBusy(),
        hostVoiceTitles: this.audioVoiceTitles,
        hostVoiceIndex: this.audioVoiceIndex,
        onSelectHostVoice: (index: number) => this.selectVoice(index),
        onClose: () => this.closePage(),
        onOpenVoice: () => this.openVoiceDialog(),
        onOpenCatalog: () => this.openChapterList(),
        hostDownloadAvailable: !!this.book && this.book.origin !== 'local',
        hostOnShelf: !this.book || this.bookOnShelf,
        onAddToShelf: () => {
          this.addBookToShelf().catch((error: Error) => console.warn('听书页加入书架失败:', error));
        },
        onOpenDownload: () => {
          this.openOfflineMenu(this.getUIContext()).catch((error: Error) => console.warn('打开离线下载菜单失败:', error));
        },
        onTogglePlayback: () => {
          this.togglePlayback();
        }
      })

      // 朗读目录：系统半模态，挂在 1×1 节点上。
      Column()
        .width(1)
        .height(1)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(this.showChapterList, this.chapterListOverlay(), this.ttsCatalogSheetOptions())
      BookSourceStageRuntimeHost()
      BookSourceAudioWebRuntimeHost()
      WebBookFetchRuntimeHost()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const height = typeof newValue.height === 'number' ? newValue.height : Number.parseFloat(`${newValue.height}`);
      if (Number.isFinite(height) && height > 0) this.viewportHeight = height;
    })
  }

  @Builder
  audioPlayerHeader() {
    Row({ space: AppSpacing.LG }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle().width(38).height(38).fill(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        SymbolGlyph($r('sys.symbol.speaker_wave_3'))
          .fontSize(19)
          .fontColor([this.accentColor()])
      }
      Column({ space: AppSpacing.XXS }) {
        Text(this.book?.name || '快速听书')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.currentChapter()?.title || this.statusText)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(20)
        .fontColor([this.primaryTextColor()])
        .width(38)
        .height(38)
        .onClick(() => this.closePage())
    }
    .width('100%')
  }

  @Builder
  audioIntroCard() {
    Column({ space: AppSpacing.MD }) {
      Stack({ alignContent: Alignment.Center }) {
        BookCover({ bookUrl: this.bookUrl, origin: this.book?.origin || '',
          name: this.book?.name || '', author: this.book?.author || '',
          coverUrl: this.book?.coverUrl || '', customCoverUrl: this.book?.customCoverUrl || '',
          placeholderColor: this.accentColor(), cornerRadius: 12 })
          .width('58%')
          .height('88%')
          .constraintSize({ maxWidth: 260, maxHeight: 360 })
      }
      .width('100%')
      .height(Math.min(250, Math.max(130,
        (this.viewportHeight - this.statusBarHeight - this.navBarHeight) * 0.32)))
      .padding(AppSpacing.MD)
      .borderRadius(14)
      .clip(true)
      Scroll() {
        Text(this.displayIntro())
          .fontSize(AppFontSize.BODY_LARGE)
          .lineHeight(25)
          .fontColor(this.primaryTextColor())
          .copyOption(CopyOptions.LocalDevice)
          .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
          .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
      .scrollBar(BarState.Auto)
    }
    .layoutWeight(1)
    .width('100%')
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
  }

  @Builder
  audioPanelControls() {
    Row() {
      this.audioPanelControl($r('sys.symbol.timer'), this.sleepMinutes > 0 ?
        `${Math.max(1, Math.ceil(this.sleepRemainingSeconds / 60))}分` : '定时', true,
        () => this.audioOptionsPanel = this.audioOptionsPanel === 1 ? 0 : 1)
      this.audioChapterControl($r('sys.symbol.arrow_left'), '上一章', -1)
      this.audioPlaybackControl()
      this.audioChapterControl($r('sys.symbol.arrow_right'), '下一章', 1)
      this.audioPanelControl($r('sys.symbol.hourglass'), `${PlaybackSpeed.label(this.speed)}x`, true,
        () => this.audioOptionsPanel = this.audioOptionsPanel === 2 ? 0 : 2)
    }
    .width('100%')
  }

  @Builder
  audioPanelControl(icon: Resource, label: string, enabled: boolean, action: () => void) {
    Column({ space: AppSpacing.SM }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle().width(38).height(38).fill(ThemeRuntime.hairlineColor(this.appDarkMode))
        SymbolGlyph(icon).fontSize(19).fontColor([enabled ? this.primaryTextColor() : this.subTextColor()])
      }
      Text(label).fontSize(AppFontSize.MICRO).fontColor(this.subTextColor())
    }
    .layoutWeight(1)
    .height(68)
    .justifyContent(FlexAlign.Center)
    .opacity(enabled ? 1 : 0.45)
    .onClick(() => { if (enabled) action(); })
  }

  @Builder
  audioChapterControl(icon: Resource, label: string, offset: number) {
    Column({ space: AppSpacing.SM }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle().width(38).height(38).fill(ThemeRuntime.hairlineColor(this.appDarkMode))
        SymbolGlyph(icon)
          .fontSize(19)
          .fontColor([(offset < 0 ? this.chapterIndex > 0 : this.chapterIndex < this.chapters.length - 1) ?
            this.primaryTextColor() : this.subTextColor()])
      }
      Text(label).fontSize(AppFontSize.MICRO).fontColor(this.subTextColor())
    }
    .layoutWeight(1)
    .height(68)
    .justifyContent(FlexAlign.Center)
    .opacity((offset < 0 ? this.chapterIndex > 0 : this.chapterIndex < this.chapters.length - 1) ? 1 : 0.45)
    .onClick(() => {
      const enabled = offset < 0 ? this.chapterIndex > 0 : this.chapterIndex < this.chapters.length - 1;
      if (enabled) this.changeChapter(offset);
    })
  }

  @Builder
  audioPlaybackControl() {
    Column({ space: AppSpacing.SM }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle().width(46).height(46).fill(this.accentColor())
        SymbolGlyph(this.isPlaying() ? $r('sys.symbol.pause') : $r('sys.symbol.play'))
          .fontSize(23)
          .fontColor([ThemeRuntime.onFillColor(this.accentColor())])
      }
      Text(this.playbackState === 'loading' ? '加载中' : (this.isPlaying() ? '暂停' : '播放'))
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor())
    }
    .layoutWeight(1)
    .height(68)
    .justifyContent(FlexAlign.Center)
    .opacity(this.playbackState === 'loading' ? 0.55 : 1)
    .onClick(() => { if (this.playbackState !== 'loading') this.togglePlayback(); })
  }


  onSystemDialogFlagChanged(): void {
    if (!this.showVoiceDialog) this.voiceDialogSession.close(this.getUIContext());
  }

  openVoiceCodeDialog(): void {
    this.showVoiceDialog = true;
    const content: CustomBuilder = (): void => {
      this.voiceCodeDialogContent();
    };
    this.voiceDialogSession.open(this.getUIContext(), content, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示音色代码弹窗失败:'
    });
  }

  @Builder
  audioPanelActions() {
    Row({ space: AppSpacing.MD }) {
      Button(`音色 · ${this.currentVoiceCode()}`)
        .layoutWeight(1)
        .height(40)
        .backgroundColor(this.inputColor())
        .fontColor(this.primaryTextColor())
        .onClick(() => this.openVoiceDialog())
      Button('目录跳转')
        .layoutWeight(1)
        .height(40)
        .backgroundColor(this.inputColor())
        .fontColor(this.primaryTextColor())
        .onClick(() => this.openChapterList())
    }
    .width('100%')
  }

  @Builder
  voiceCodeDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text('听书音色代码')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
      Text('填写书源详情中列出的数字音色代码；留空使用书源默认音色')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
      TextInput({ text: this.voiceCodeInput, placeholder: '留空使用书源默认音色' })
        .type(InputType.Number)
        .height(44)
        .width('100%')
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .fontColor(this.primaryTextColor())
        .onChange((value: string) => {
          this.voiceCodeInput = value;
        })
      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showVoiceDialog = false;
          })
        Button('保存并重新加载')
          .layoutWeight(1)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => this.saveVoiceCode())
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  @Builder
  coverSection() {
    Column() {
      BookCover({ bookUrl: this.bookUrl, origin: this.book?.origin || '',
        name: this.book?.name || '', author: this.book?.author || '',
        coverUrl: this.book?.coverUrl || '', customCoverUrl: this.book?.customCoverUrl || '',
        placeholderColor: this.accentColor(), cornerRadius: 16 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  chapterSection() {
    Column() {
      Text(this.currentChapter()?.title || '正在获取目录...')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
      Text(this.chapters.length > 0 ? `${this.chapterIndex + 1} / ${this.chapters.length}` : '- / -')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .margin({ top: AppSpacing.SM })
    }
    .width('100%')
    .margin({ top: AppSpacing.XXXL })
  }

  @Builder
  progressSection() {
    Column() {
      Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs), step: 1000 })
        .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
        .width('100%')
        .showTips(true)
        .attributeModifier(this.progressLook())
        .onChange((value: number, mode: SliderChangeMode) => {
          this.positionMs = value;
          this.latestPositionMs = value;
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.playback.seek(value);
            this.scheduleProgressSave();
          }
        })
      Row() {
        Text(this.formatDuration(this.positionMs))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
        Blank()
        Text(this.formatDuration(this.durationMs))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  playbackControls() {
    Row() {
      Button('上一章')
        .height(44)
        .fontSize(AppFontSize.BODY)
        .enabled(this.chapterIndex > 0)
        .backgroundColor(this.inputColor())
        .fontColor(this.primaryTextColor())
        .onClick(() => this.changeChapter(-1))
      Button(this.isPlaying() ? '暂停' : (this.playbackState === 'loading' ? '加载中' : '播放'))
        .width(100)
        .height(52)
        .fontSize(AppFontSize.SUBTITLE)
        .enabled(this.chapters.length > 0 && this.playbackState !== 'loading')
        .backgroundColor(this.accentColor())
        .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
        .onClick(() => this.togglePlayback())
      Button('下一章')
        .height(44)
        .fontSize(AppFontSize.BODY)
        .enabled(this.chapterIndex < this.chapters.length - 1)
        .backgroundColor(this.inputColor())
        .fontColor(this.primaryTextColor())
        .onClick(() => this.changeChapter(1))
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceAround)
    .alignItems(VerticalAlign.Center)
    .margin({ top: AppSpacing.XXL })
  }

  @Builder
  speedSection() {
    Row({ space: AppSpacing.MD }) {
      ForEach(PlaybackSpeed.PRESETS, (value: number) => {
        this.audioSpeedChip(value)
      }, (value: number) => value.toString())
    }
    .width('100%')
  }

  @Builder
  sleepSection() {
    Row({ space: AppSpacing.SM }) {
      this.audioTimerChip(0, '关闭')
      this.audioTimerChip(15, '15分')
      this.audioTimerChip(30, '30分')
      this.audioTimerChip(60, '60分')
      this.audioTimerChip(90, '90分')
      this.audioTimerChip(120, '120分')
    }
    .width('100%')
  }

  @Builder
  audioSpeedChip(value: number) {
    Text(`${PlaybackSpeed.label(value)}x`)
      .fontSize(AppFontSize.CAPTION)
      .fontWeight(Math.abs(this.speed - value) < 0.01 ? FontWeight.Bold : FontWeight.Regular)
      .fontColor(Math.abs(this.speed - value) < 0.01 ? ThemeRuntime.onFillColor(this.accentColor()) : this.primaryTextColor())
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(30)
      .borderRadius(15)
      .backgroundColor(Math.abs(this.speed - value) < 0.01 ? this.accentColor() :
        (ThemeRuntime.softFillColor(this.appDarkMode)))
      .onClick(() => this.changeSpeed(value))
  }

  @Builder
  audioTimerChip(minutes: number, label: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontWeight(this.sleepMinutes === minutes ? FontWeight.Bold : FontWeight.Regular)
      .fontColor(this.sleepMinutes === minutes ? ThemeRuntime.onFillColor(this.accentColor()) : this.primaryTextColor())
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(30)
      .borderRadius(15)
      .backgroundColor(this.sleepMinutes === minutes ? this.accentColor() :
        (ThemeRuntime.softFillColor(this.appDarkMode)))
      .onClick(() => this.setSleepTimer(minutes))
  }

  @Builder
  chapterListOverlay() {
    TtsCatalogSheet({
      bookUrl: this.bookUrl,
      darkMode: this.appDarkMode,
      accentColor: this.accentColor(),
      primaryTextColor: this.primaryTextColor(),
      subTextColor: this.subTextColor(),
      controlIconColor: this.primaryTextColor(),
      bookName: this.book?.name || '',
      bookInitial: this.bookInitial(),
      cover: this.displayCover(),
      bookSubtitle: this.book?.author || '',
      count: this.chapters.length,
      currentDisplayIndex: this.chapterDisplayIndex(this.chapterIndex),
      reverseOrder: this.chapterReverseOrder,
      bottomInset: this.navBarHeight,
      viewportHeight: this.viewportHeight,
      scroller: this.chapterScroller,
      source: this.chapterDataSource,
      cachedLabel: '已下载',
      actionLabel: this.book && this.book.origin !== 'local' ? '下载' : '',
      noteText: this.offlineSummaryText(),
      onLongPress: (displayIndex: number) => {
        this.openChapterOfflineMenu(this.getUIContext(), this.chapterCanonicalIndex(displayIndex))
          .catch((error: Error) => console.warn('打开本章离线菜单失败:', error));
      },
      isCached: (displayIndex: number): boolean =>
        this.isChapterCached(this.chapterCanonicalIndex(displayIndex)),
      onAction: () => {
        this.openOfflineMenu(this.getUIContext()).catch((error: Error) => console.warn('打开离线下载菜单失败:', error));
      },
      onToggleOrder: () => this.toggleChapterOrder(),
      onSelect: (displayIndex: number) => this.selectChapter(this.chapterCanonicalIndex(displayIndex)),
      onClose: () => this.closeChapterList()
    })
  }

  ttsCatalogSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      height: TtsCatalogSheet.sheetHeight(this.viewportHeight),
      dragBar: false,
      showClose: false,
      onWillDismiss: (): void => {
        this.closeChapterList();
      },
      onWillSpringBackWhenDismiss: (): void => {}
    }, this.appDarkMode, this.accentColor());
  }

  async loadBook(): Promise<void> {
    const serial = ++this.loadingSerial;
    if (!this.bookUrl) {
      this.openingBook = false;
      this.playbackState = 'error';
      this.statusText = '书籍地址为空';
      return;
    }
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      let storedBook = await db.getBook(this.bookUrl);
      if (!storedBook || serial !== this.loadingSerial) {
        if (!storedBook) {
          this.playbackState = 'error';
          this.statusText = '书籍不存在，请重新从搜索结果打开';
        }
        return;
      }
      this.source = storedBook.origin ? await db.getBookSource(storedBook.origin) : null;
      if (this.source && BookSourceDataUrlSupport.sourceUsesGySearch(this.source) &&
        (!/(?:音色配置|真人音色|AI音色)/.test(storedBook.intro || '') ||
          !/(?:数据来源|当前模式)/.test(storedBook.intro || ''))) {
        storedBook = await new WebBookService().getBookInfo(this.source, storedBook);
        if (serial !== this.loadingSerial) return;
        await db.updateBook(storedBook, false);
      }
      BookTypeSupport.applyBookType(storedBook, this.source);
      storedBook.type = storedBook.type || BookTypeSupport.AUDIO;
      this.book = storedBook;
      this.bookOnShelf = !SearchExplorePendingBook.isPendingAddToShelf(storedBook);
      this.audioVoiceCode = storedBook.getVariable('custom') || '';
      this.refreshVoiceOptions();
      this.speed = this.savedSpeed(storedBook);
      this.skipHeadSeconds = AudioSkipRange.parse(storedBook.getVariable(AudioSkipRange.HEAD_KEY));
      this.skipTailSeconds = AudioSkipRange.parse(storedBook.getVariable(AudioSkipRange.TAIL_KEY));
      const engine = ReadBookEngine.get();
      const requestedBookUrl = storedBook.bookUrl;
      await engine.openBook(storedBook);
      if (serial !== this.loadingSerial || engine.book?.bookUrl !== requestedBookUrl) return;
      this.book = engine.book || storedBook;
      BookTypeSupport.applyBookType(this.book, this.source);
      if (BookTypeSupport.isAudio(this.book) && this.book.type !== BookTypeSupport.AUDIO) {
        this.book.type |= BookTypeSupport.AUDIO;
      }
      this.chapters = engine.chapters;
      this.refreshChapterDataSource();
      this.refreshOfflineChapters();
      this.chapterIndex = this.clampChapterIndex(this.book.durChapterIndex);
      if (this.playback.bookUrl === this.book.bookUrl) {
        // 播放器正在播这本书：跟着它的章节走，书架上切过章、进度还没落库时也不会错位。
        this.chapterIndex = this.clampChapterIndex(this.playback.chapterIndex);
      }
      this.claimMediaCommands();
      await db.updateBook(this.book, false);
      if (this.chapters.length === 0) {
        this.playbackState = 'error';
        this.statusText = '未获取到听书目录';
        return;
      }
      if (this.playback.matches(this.book.bookUrl, this.chapterIndex)) {
        this.positionMs = this.playback.positionMs;
        this.durationMs = this.playback.durationMs;
        this.latestPositionMs = this.playback.positionMs;
        this.latestDurationMs = this.playback.durationMs;
        this.playbackState = this.playback.state;
        this.speed = this.playback.speed;
        this.statusText = this.stateLabel(this.playback.state);
        this.publishFloatingSession();
        // 接管正在播的会话：用加载好的书和章节刷新通知栏，后台许可已在，只同步状态和心跳。
        if (this.isPlaying()) {
          this.startAudioBackground().catch((error: Error) => console.warn('接管听书后台播放失败:', error));
        } else {
          this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PAUSE).catch(() => {});
        }
      } else if (AudioBookSettingsStore.autoPlay()) {
        await this.playCurrentChapter(this.book.durChapterPos);
      } else {
        await this.stageWithoutPlaying(this.book.durChapterPos);
      }
      this.applyPendingPanelAction();
    } catch (error) {
      this.playbackState = 'error';
      this.statusText = `打开听书失败：${this.errorMessage(error)}`;
      console.error('打开听书失败:', error);
    } finally {
      this.openingBook = false;
    }
  }

  async saveVoiceCode(): Promise<void> {
    const book = this.book;
    if (!book) return;
    const value = (this.voiceCodeInput || '').trim();
    book.putVariable('custom', value);
    this.audioVoiceCode = value;
    this.refreshVoiceOptions();
    if (book.intro && value) {
      book.intro = book.intro.replace(/(音色配置\s*[：:]\s*)[^\s\n]+/, `$1${value}`);
    }
    this.book = book;
    await this.queueBookStateSave(book);
    const engine = ReadBookEngine.get();
    if (engine.book && engine.book.bookUrl === book.bookUrl) {
      engine.book.putVariable('custom', value);
      engine.clearCurrentBookMemoryCache();
    }
    const ownEngine = this.ownEngine;
    if (ownEngine && ownEngine.book) {
      ownEngine.book.putVariable('custom', value);
      ownEngine.clearCurrentBookMemoryCache();
    }
    this.showVoiceDialog = false;
    this.statusText = value ? `正在切换音色 ${value}...` : '正在恢复书源默认音色...';
    this.publishFloatingSession();
    await this.playCurrentChapter(0, true);
  }

  /**
   * 关了自动播放时打开有声书：停在上次的位置等用户点播放，不取音频地址也不建播放器。
   * 播放面板的切章、倍速、定时都走共享会话，所以照样以暂停状态发布；别的书或朗读还在播时先停掉，
   * 否则面板上的按钮会去控制那一本。
   */
  private async stageWithoutPlaying(startPositionMs: number): Promise<void> {
    await ReaderTtsFloatingSession.stopOther(this.floatingSessionOwnerId);
    this.awaitingFirstPlay = true;
    this.latestPositionMs = Math.max(0, startPositionMs);
    this.latestDurationMs = 0;
    this.positionMs = this.latestPositionMs;
    this.durationMs = 0;
    this.playbackState = 'idle';
    this.statusText = this.stateLabel('idle');
    this.publishFloatingSession();
  }

  async playCurrentChapter(startPositionMs: number = 0, forceRefresh: boolean = false): Promise<void> {
    const book = this.book;
    const chapter = this.currentChapter();
    if (!book || !chapter) return;
    this.awaitingFirstPlay = false;
    const serial = ++this.loadingSerial;
    const chapterIndex = this.chapterIndex;
    const timing = new AudioStartTiming(chapterIndex);
    let timedOut = false;
    // 被新的选章取代或超时后，书源请求在取消检查点停下，不再占着书源的请求频率额度。
    const cancelled = (): boolean => timedOut || serial !== this.loadingSerial;
    // 从章首开始播放时直接从片头之后开始；这一章够不够长要等播放器报出总时长再核对。
    const skipHead = startPositionMs <= 0 && this.skipHeadSeconds > 0;
    if (skipHead) startPositionMs = this.skipHeadSeconds * 1000;
    this.headSkipPendingChapter = skipHead ? chapterIndex : -1;
    this.headSkipQuiet = this.nextHeadSkipQuiet;
    this.nextHeadSkipQuiet = false;
    this.lastObservedPositionMs = Math.max(0, startPositionMs);
    this.lastObservedAt = Date.now();
    this.latestPositionMs = Math.max(0, startPositionMs);
    this.latestDurationMs = 0;
    if (this.pageVisible) {
      this.positionMs = this.latestPositionMs;
      this.durationMs = 0;
    }
    this.playbackRetryCount = forceRefresh ? this.playbackRetryCount : 0;
    this.statusText = forceRefresh ? '正在刷新音频地址…' : '正在获取音频地址…';
    this.playbackState = 'loading';
    this.syncFloatingStatus();
    try {
      // 上一章若还在缓冲，立即作废，免得它在新章节地址就绪前先响起来。
      await this.playback.abortPendingLoad();
      await ReaderTtsFloatingSession.stopOther(this.floatingSessionOwnerId);
      if (serial !== this.loadingSerial) return;
      // 已下载的章节直接播本地文件。本地播放出错时的自动重试带 forceRefresh，会改走在线地址。
      const localPath = forceRefresh ? '' : await AudioOfflineStore.localFile(book.bookUrl, chapterIndex, chapter.url,
        chapter.title, book.getVariable('custom') || '');
      if (serial !== this.loadingSerial) return;
      if (localPath) {
        timing.mark('offline-file');
        await this.playback.play(book.bookUrl, chapterIndex, localPath, {}, startPositionMs, this.speed, timing);
      } else {
        const engine = await this.contentEngine(book);
        if (serial !== this.loadingSerial) return;
        const content = await this.withAudioResolveTimeout(
          forceRefresh ? engine.reloadContent(chapterIndex, cancelled) : engine.loadContent(chapterIndex, cancelled),
          (): void => {
            timedOut = true;
          });
        timing.mark('resolve-url');
        if (serial !== this.loadingSerial) return;
        const url = AudioUrlResolver.resolveAudioUrl(content, chapter.url || book.bookUrl || this.source?.bookSourceUrl || '');
        if (!url) throw new Error(AudioUrlResolver.invalidAudioAddressMessage(content, engine.contentError(chapterIndex)));
        const headers = AudioUrlResolver.audioHeaders(url, this.source, content);
        await this.playback.play(book.bookUrl, chapterIndex, url, headers, startPositionMs, this.speed, timing);
      }
      if (serial !== this.loadingSerial) return;
      this.statusText = '正在播放';
      this.publishFloatingSession();
      AudioPrefetch.get().schedule(book, chapterIndex);
      this.saveProgressNow();
    } catch (error) {
      if (serial !== this.loadingSerial) return;
      // 超时再自动刷新重试一遍通常还是超时，让用户看到原因后自己点播放重试。
      if (timedOut) this.playbackRetryCount = Math.max(this.playbackRetryCount, 1);
      this.onPlaybackError(this.errorMessage(error));
    }
  }

  private async withAudioResolveTimeout(task: Promise<string>, onTimeout: () => void): Promise<string> {
    let timerId: number = -1;
    const timeout = new Promise<string>((_resolve, reject): void => {
      timerId = setTimeout((): void => {
        timerId = -1;
        onTimeout();
        reject(new Error(`获取音频地址超时（超过 ${AUDIO_URL_RESOLVE_TIMEOUT_MS / 1000} 秒），可点播放重试`));
      }, AUDIO_URL_RESOLVE_TIMEOUT_MS);
    });
    try {
      return await Promise.race([task, timeout]);
    } finally {
      if (timerId >= 0) clearTimeout(timerId);
    }
  }

  /** 播放器里装的是否就是页面当前选中的章节。切章后新地址就绪前，播放器里还是上一章。 */
  private handlesPlaybackEvents(): boolean {
    return !!this.book && (!this.playback.bookUrl || this.playback.bookUrl === this.book.bookUrl);
  }

  private isPlaybackOnCurrentChapter(): boolean {
    return !!this.book && this.playback.bookUrl === this.book.bookUrl &&
      this.playback.chapterIndex === this.chapterIndex;
  }

  async togglePlayback(): Promise<void> {
    try {
      if (this.isPlaying()) await this.playback.pause();
      else if (this.playback.matches(this.book?.bookUrl || '', this.chapterIndex)) await this.playback.resume();
      else await this.playCurrentChapter(this.latestPositionMs);
    } catch (error) {
      this.onPlaybackError(this.errorMessage(error));
    }
  }

  async changeChapter(offset: number): Promise<void> {
    await this.selectChapter(this.chapterIndex + offset);
  }

  openChapterList(): void {
    this.refreshChapterDataSource();
    // Re-snapshot at open time so the cache chip reflects chapters cached while this
    // session has been running, instead of the state at session publish time.
    ReaderTtsFloatingSession.updateCatalogCachedFlags(
      this.floatingSessionOwnerId, this.chapterCachedFlags());
    this.refreshOfflineChapters();
    animateTo({ duration: 280, curve: Curve.Friction }, () => {
      this.showChapterList = true;
    });
    this.scrollChapterListToCurrent();
  }

  chapterCanonicalIndex(displayIndex: number): number {
    return this.chapterReverseOrder ? this.chapters.length - 1 - displayIndex : displayIndex;
  }

  refreshChapterDataSource(): void {
    const titles = this.chapters.map((chapter: BookChapter): string => chapter.title || '');
    this.chapterDataSource.replace(this.chapterReverseOrder ? titles.slice().reverse() : titles);
  }

  onChapterOrderChanged(): void {
    this.refreshChapterDataSource();
    this.scrollChapterListToCurrent();
  }

  toggleChapterOrder(): void {
    this.chapterReverseOrder = !this.chapterReverseOrder;
  }

  chapterDisplayIndex(canonicalIndex: number): number {
    return this.chapterReverseOrder ? this.chapters.length - 1 - canonicalIndex : canonicalIndex;
  }

  scrollChapterListToCurrent(): void {
    setTimeout(() => {
      if (!this.showChapterList || this.chapters.length === 0) return;
      try {
        this.chapterScroller.scrollToIndex(
          this.chapterDisplayIndex(this.chapterIndex), false, ScrollAlign.CENTER);
      } catch (_) {}
    }, 0);
  }

  closeChapterList(): void {
    animateTo({ duration: 210, curve: Curve.EaseIn }, () => {
      this.showChapterList = false;
    });
  }

  async selectChapter(index: number, startPositionMs: number = 0): Promise<void> {
    if (index < 0 || index >= this.chapters.length || index === this.chapterIndex) {
      this.closeChapterList();
      return;
    }
    if (index !== this.tailSkipDisabledChapter) this.tailSkipDisabledChapter = -1;
    // 上一章还在取地址或缓冲时也允许直接改选：playCurrentChapter 让旧加载失效并取消它的书源请求。
    // 以前这里会锁住切章，慢书源上点了没反应，只能等它加载完或超时。
    // saveProgressNow 在第一个 await 之前就记下了当前章节和进度，所以可以先发出再改 chapterIndex。
    const savePrevious = this.saveProgressNow(true);
    this.chapterIndex = index;
    this.positionMs = 0;
    this.durationMs = 0;
    this.latestPositionMs = 0;
    this.latestDurationMs = 0;
    this.closeChapterList();
    await Promise.all([savePrevious, this.playCurrentChapter(startPositionMs)]);
  }

  handleMediaChapterCommand(offset: number): void {
    const now = Date.now();
    if (now - this.lastMediaChapterCommandAt < 1000) return;
    this.lastMediaChapterCommandAt = now;
    this.changeChapter(offset).catch((error: Error) => {
      console.warn('处理锁屏切章命令失败:', error);
    });
  }

  onPlaybackStateChanged(state: string): void {
    this.playbackState = state;
    this.statusText = this.stateLabel(state);
    this.syncFloatingStatus();
    // 自动接下一章的空档（本章 completed → 取地址 → 新播放器 loading/prepared）不改系统媒体状态，
    // 一直是“播放中”；报成停止会让系统认为播放结束，熄屏时更容易收回后台播放。
    const advancing = this.autoAdvancing || (state === 'completed' && this.chapterIndex < this.chapters.length - 1);
    if (state !== 'completed' && state !== 'loading' && state !== 'initialized' && state !== 'prepared') {
      this.autoAdvancing = false;
    }
    if (advancing && (state === 'completed' || state === 'loading' || state === 'initialized' || state === 'prepared')) {
      return;
    }
    if (state === 'playing') {
      this.publishFloatingSession();
      this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PLAY).catch(() => {});
      this.startAudioBackground().catch((error: Error) => {
        console.warn('启动听书后台播放失败:', error);
      });
    } else if (state === 'paused' || state === 'stopped') {
      this.updateFloatingSession();
      this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PAUSE).catch(() => {});
    } else if (state === 'loading' || state === 'initialized' || state === 'prepared') {
      this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_BUFFERING).catch(() => {});
    } else if (state === 'completed') {
      this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_STOP).catch(() => {});
    } else if (state === 'error' || state === 'idle') {
      ReaderTtsFloatingSession.clear(this.floatingSessionOwnerId);
      // STOP only changes the visible playback state; it does not remove the session from
      // system media controls. An idle/error player has no background work left, so release
      // the shared AVSession completely and prevent stale audiobook metadata from surviving.
      this.stopAudioBackground().catch((error: Error) => {
        console.warn('清理已停止的听书媒体会话失败:', error);
      });
    }
  }

  onPlaybackPositionChanged(positionMs: number, durationMs: number): void {
    if (this.applySkipRange(positionMs, durationMs)) return;
    this.latestPositionMs = positionMs;
    this.latestDurationMs = durationMs;
    if (this.pageVisible) {
      this.positionMs = positionMs;
      this.durationMs = durationMs;
    }
    this.scheduleProgressSave();
    this.prefetchNextChapterNearEnd(positionMs, durationMs);
    const now = Date.now();
    if (now - this.lastFloatingPositionUpdateAt >= 1000) {
      this.lastFloatingPositionUpdateAt = now;
      this.updateFloatingSession();
    }
    if (now - this.lastAvSessionPositionUpdateAt >= 5000) {
      this.lastAvSessionPositionUpdateAt = now;
      this.updateAudioAvSessionState(this.isPlaying() ? avSession.PlaybackState.PLAYBACK_STATE_PLAY :
        avSession.PlaybackState.PLAYBACK_STATE_PAUSE).catch(() => {});
    }
  }

  /**
   * 本章快播完时把下一章的音频地址取进引擎缓存，章末切章时直接命中，不再静音等书源。
   * 下一章已下载到本地就不用取。只取不播；地址过期时切章后的播放出错会照常带 forceRefresh 重取。
   */
  private prefetchNextChapterNearEnd(positionMs: number, durationMs: number): void {
    const book = this.book;
    const next = this.chapterIndex + 1;
    if (!book || book.origin === 'local' || durationMs <= 0 || !this.isPlaying() || next >= this.chapters.length) return;
    const key = `${book.bookUrl}#${next}`;
    if (this.nextChapterPrefetchKey === key) return;
    let endMs = durationMs;
    if (this.tailSkipDisabledChapter !== this.chapterIndex &&
      AudioSkipRange.fits(durationMs, this.skipHeadSeconds, this.skipTailSeconds)) {
      endMs = durationMs - this.skipTailSeconds * 1000;
    }
    if ((endMs - positionMs) / Math.max(0.5, this.speed) > NEXT_CHAPTER_PREFETCH_LEAD_MS) return;
    this.nextChapterPrefetchKey = key;
    const chapter = this.chapters[next];
    (async (): Promise<void> => {
      if (await AudioOfflineStore.localFile(book.bookUrl, next, chapter.url, chapter.title,
        book.getVariable('custom') || '')) return;
      const engine = await this.contentEngine(book);
      if (this.book !== book) return;
      await engine.peekContent(next);
    })().catch((error: Error) => {
      console.warn('提前获取下一章音频地址失败:', error);
    });
  }

  /**
   * 进度回调里处理跳过：从片头之后开始的章节报出总时长后，太短就退回章首，否则提示已跳过；
   * 正常播放越过片尾起点时直接进下一章。返回 true 表示已经切走，这次回调不再往下处理。
   */
  private applySkipRange(positionMs: number, durationMs: number): boolean {
    const previous = this.lastObservedPositionMs;
    const now = Date.now();
    const elapsedMs = now - this.lastObservedAt;
    this.lastObservedPositionMs = positionMs;
    this.lastObservedAt = now;
    if (durationMs <= 0) return false;
    const fits = AudioSkipRange.fits(durationMs, this.skipHeadSeconds, this.skipTailSeconds);
    if (this.headSkipPendingChapter === this.chapterIndex) {
      this.headSkipPendingChapter = -1;
      if (!fits) {
        this.seekTo(0);
        return true;
      }
      if (!this.headSkipQuiet) {
        this.offerSkipUndo('head', durationMs);
        ReaderTtsFloatingSession.showAudioSkipNotice(this.floatingSessionOwnerId,
          `已跳过片头 ${AudioSkipRange.label(this.skipHeadSeconds)}`, '从头听');
      }
    }
    if (!fits || !this.isPlaying() || this.chapterIndex >= this.chapters.length - 1 ||
      this.tailSkipDisabledChapter === this.chapterIndex ||
      !AudioSkipRange.crossedTail(previous, positionMs, durationMs, this.skipTailSeconds, elapsedMs, this.speed)) {
      return false;
    }
    // 按章定时到数：片尾不放了，和自然放完一样停在下一集开头。这里不经过 onPlaybackCompleted，要自己数。
    if (ReaderTtsFloatingSession.finishChapterForTimer(this.floatingSessionOwnerId)) {
      // 先改到下一集：旧播放器之后的进度回调不再算这一集的，不会再次触发跳片尾。
      this.holdAtNextChapterForTimer();
      this.playback.pause()
        .then((): void => {
          // 暂停事件会把状态文字改成“已暂停”，写回定时停下的提示。
          this.statusText = '已听完定好的集数，点播放听下一集';
          this.syncFloatingStatus();
        })
        .catch((error: Error) => console.warn('按章定时跳过片尾时暂停失败:', error));
      return true;
    }
    this.offerSkipUndo('tail', durationMs);
    this.nextHeadSkipQuiet = true;
    ReaderTtsFloatingSession.showAudioSkipNotice(this.floatingSessionOwnerId, '已跳过片尾', '听完上集');
    this.selectChapter(this.chapterIndex + 1).catch((error: Error) => console.warn('跳过片尾切章失败:', error));
    return true;
  }

  private offerSkipUndo(kind: string, durationMs: number): void {
    this.skipUndoKind = kind;
    this.skipUndoChapter = this.chapterIndex;
    this.skipUndoDurationMs = durationMs;
    // 面板上的提示显示 3 秒，这里多留一点，免得刚好点在消失前一刻却没反应。
    this.skipUndoExpiresAt = Date.now() + 5000;
  }

  /** 撤回最近一次跳过：片头回到章首；片尾回到上一章的片尾起点，并且那一章不再跳片尾。 */
  undoSkip(): void {
    const kind = this.skipUndoKind;
    const chapter = this.skipUndoChapter;
    this.skipUndoKind = '';
    if (!kind || Date.now() > this.skipUndoExpiresAt) return;
    if (kind === 'head') {
      if (chapter === this.chapterIndex) this.seekTo(0);
      return;
    }
    if (chapter !== this.chapterIndex - 1) return;
    this.headSkipPendingChapter = -1;
    this.tailSkipDisabledChapter = chapter;
    // 起点至少 1 毫秒：从 0 开始会被当成章首再跳一次片头。
    const start = Math.max(1, this.skipUndoDurationMs - this.skipTailSeconds * 1000);
    this.selectChapter(chapter, start).catch((error: Error) => console.warn('撤回跳过片尾失败:', error));
  }

  /** 页面进度条、面板、通知栏的定位都走这里。 */
  seekTo(positionMs: number): void {
    const target = Math.max(0, Math.min(positionMs, this.latestDurationMs || positionMs));
    this.latestPositionMs = target;
    this.lastObservedPositionMs = target;
    this.lastObservedAt = Date.now();
    if (this.pageVisible) this.positionMs = target;
    this.playback.seek(target);
    this.scheduleProgressSave();
  }

  /** 前进/后退：按播放器的实时位置算，停在章末前 1 秒，免得直接触发播完。 */
  seekBy(deltaMs: number): void {
    if (!this.book || !this.playback.matches(this.book.bookUrl, this.chapterIndex)) return;
    const duration = this.playback.durationMs || this.latestDurationMs;
    let target = Math.max(0, this.playback.positionMs + deltaMs);
    if (duration > 0) target = Math.min(target, Math.max(0, duration - 1000));
    this.seekTo(target);
  }

  /** 面板改了片头片尾：立即生效，写库合并成停手后的一次。 */
  changeSkipRange(headSeconds: number, tailSeconds: number): void {
    this.skipHeadSeconds = AudioSkipRange.normalize(headSeconds);
    this.skipTailSeconds = AudioSkipRange.normalize(tailSeconds);
    ReaderTtsFloatingSession.updateAudioSkip(this.floatingSessionOwnerId, this.skipHeadSeconds, this.skipTailSeconds);
    const book = this.book;
    if (!book) return;
    const head = this.skipHeadSeconds > 0 ? String(this.skipHeadSeconds) : '';
    const tail = this.skipTailSeconds > 0 ? String(this.skipTailSeconds) : '';
    book.putVariable(AudioSkipRange.HEAD_KEY, head);
    book.putVariable(AudioSkipRange.TAIL_KEY, tail);
    const engineBook = ReadBookEngine.get().book;
    if (engineBook && engineBook !== book && engineBook.bookUrl === book.bookUrl) {
      engineBook.putVariable(AudioSkipRange.HEAD_KEY, head);
      engineBook.putVariable(AudioSkipRange.TAIL_KEY, tail);
    }
    if (this.skipSaveTimerId >= 0) clearTimeout(this.skipSaveTimerId);
    this.skipSaveTimerId = setTimeout(() => {
      this.skipSaveTimerId = -1;
      this.queueBookStateSave(book).catch((error: Error) => console.warn('保存跳过片头片尾失败:', error));
    }, 400);
  }

  onPlaybackCompleted(): void {
    this.saveProgressNow(true);
    if (this.chapterIndex < this.chapters.length - 1) {
      if (ReaderTtsFloatingSession.finishChapterForTimer(this.floatingSessionOwnerId)) {
        this.holdAtNextChapterForTimer();
        return;
      }
      this.autoAdvancing = true;
      this.selectChapter(this.chapterIndex + 1);
    } else {
      this.statusText = '已播放完全部章节';
      ReaderTtsFloatingSession.clear(this.floatingSessionOwnerId);
      this.stopAudioBackground().catch(() => {});
    }
  }

  /**
   * 按章定时到数：这一集已经放完，选中下一集但不播放，进度记在下一集开头；点播放时
   * togglePlayback 发现播放器里不是这一集，从头播放它。
   */
  holdAtNextChapterForTimer(): void {
    this.autoAdvancing = false;
    this.chapterIndex = this.chapterIndex + 1;
    this.positionMs = 0;
    this.durationMs = 0;
    this.latestPositionMs = 0;
    this.latestDurationMs = 0;
    this.saveProgressNow(true);
    this.statusText = '已听完定好的集数，点播放听下一集';
    this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PAUSE).catch(() => {});
    this.updateFloatingSession();
    this.syncFloatingStatus();
    HdsFeedback.showToast('已听完定好的集数，已暂停');
  }

  onPlaybackError(message: string): void {
    if (this.playbackRetryCount < 1 && this.book && this.currentChapter()) {
      this.playbackRetryCount++;
      this.playCurrentChapter(this.latestPositionMs, true);
      return;
    }
    if (this.autoAdvancing) {
      this.autoAdvancing = false;
      this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PAUSE).catch(() => {});
    }
    this.playbackState = 'error';
    this.statusText = `播放失败：${message}`;
    this.syncFloatingStatus();
    HdsFeedback.showToast(this.statusText);
  }

  changeSpeed(value: number): void {
    const speed = PlaybackSpeed.normalize(value);
    this.speed = speed;
    this.playback.setSpeed(speed);
    const book = this.book;
    if (book) {
      book.putVariable('audioSpeed', String(speed));
      // 拖动倍速滑条时每一格都会进来，合并成停手后的一次写库。
      if (this.speedSaveTimerId >= 0) clearTimeout(this.speedSaveTimerId);
      this.speedSaveTimerId = setTimeout(() => {
        this.speedSaveTimerId = -1;
        this.queueBookStateSave(book).catch((error: Error) => {
          console.warn('保存听书倍速失败:', error);
        });
      }, 300);
    }
    this.updateFloatingSession();
  }

  setSleepTimer(minutes: number): void {
    this.clearSleepTimer();
    this.sleepMinutes = minutes;
    this.playback.setSleepTimer(minutes);
    this.sleepRemainingSeconds = this.playback.sleepRemainingSeconds();
    this.updateFloatingSession();
    if (minutes <= 0) return;
    this.startSleepTimerUi();
  }

  /** 在剩余时间上加时（负数缩短），总时长一起变；没有进行中的定时就新开一个。 */
  extendSleepTimer(minutes: number): void {
    if (minutes === 0) return;
    if (this.sleepMinutes <= 0 || this.playback.sleepRemainingSeconds() <= 0) {
      if (minutes > 0) this.setSleepTimer(minutes);
      return;
    }
    this.playback.extendSleepTimer(minutes);
    this.sleepMinutes += minutes;
    this.sleepRemainingSeconds = this.playback.sleepRemainingSeconds();
    ReaderTtsFloatingSession.updateTimer(this.floatingSessionOwnerId, this.sleepMinutes, this.sleepRemainingSeconds);
    HdsFeedback.showToast(minutes > 0 ? `已延长 ${minutes} 分钟` : `已缩短 ${-minutes} 分钟`);
  }

  startSleepTimerUi(): void {
    this.sleepTimerId = setInterval(() => {
      this.sleepRemainingSeconds = this.playback.sleepRemainingSeconds();
      if (this.sleepRemainingSeconds <= 0) {
        this.clearSleepTimer();
        this.sleepMinutes = 0;
        ReaderTtsFloatingSession.updateTimer(this.floatingSessionOwnerId, 0, 0);
        HdsFeedback.showToast('定时停止已生效');
        return;
      }
      // 暂停时没有播放进度回调带着刷新，播放面板的分秒倒计时要靠这里每秒发布。
      ReaderTtsFloatingSession.updateTimer(this.floatingSessionOwnerId, this.sleepMinutes, this.sleepRemainingSeconds);
    }, 1000);
  }

  restoreSleepTimerUi(): void {
    const remaining = this.playback.sleepRemainingSeconds();
    if (remaining <= 0) return;
    this.sleepRemainingSeconds = remaining;
    this.sleepMinutes = Math.max(1, Math.ceil(remaining / 60));
    this.clearSleepTimer();
    this.sleepRemainingSeconds = remaining;
    this.startSleepTimerUi();
  }

  async closePage(): Promise<void> {
    if (this.closing) return;
    this.closing = true;
    // 从书架打开的：回到书架后要按新进度刷新、重建卡片，封面图会重新加载暗一下。和阅读页一样截一张书架图
    // 交给首页盖着，刷新画好再揭开（Index.shelfReturnBackdrop）。截图与保存进度并行。
    const returnToShelf = this.openedWithShelfAnimation && !(this.openedFromShortcut && this.shortcutReplacedPreviousPage);
    const backdropTask: Promise<image.PixelMap | null> = returnToShelf ? ShelfCoverLocator.backdrop() : Promise.resolve(null);
    await this.leavePlayback();
    const backdrop = await backdropTask;
    if (this.openedWithShelfAnimation) {
      AppStorage.setOrCreate('shelfBookCloseAnimationUrl', this.bookUrl);
      AppStorage.setOrCreate('shelfBookCloseAnimationNonce', Date.now());
    }
    // 紧跟关书通知交出：书架据此判断是否走快速刷新。首页一拿到就盖上，与下面露出来的书架是同一张画面。
    if (backdrop) AppStorage.setOrCreate<image.PixelMap | null>('shelfReturnBackdrop', backdrop);
    try {
      if (this.openedFromShortcut && this.shortcutReplacedPreviousPage) {
        await HomeRoute.replaceWithHome(this.getUIContext().getRouter());
      } else {
        router.back();
      }
    } catch (error) {
      this.closing = false;
      console.error('退出听书页失败:', error);
    }
  }

  /** 离开这一页前：存进度，正在播的留在后台接着播，没在播的停掉。 */
  private async leavePlayback(): Promise<void> {
    await this.saveProgressNow(true);
    // 只看是不是这本书在播。页面还没加载完就被关掉时章节号还是默认值，按章节比对会误判成没在播，
    // 把播放和系统媒体控件一起停掉。
    const keepPlaying = !!this.bookUrl && this.playback.bookUrl === this.bookUrl && !!this.playback.mediaUrl &&
      this.playback.state !== 'idle' && this.playback.state !== 'error' && this.playback.state !== 'completed';
    if (keepPlaying) {
      this.detachContentEngine();
      this.publishFloatingSession();
    } else {
      await this.stopAudioPlayback();
    }
  }

  /** 停在听书页时点了桌面卡片：就是这本书便留在原处；是别的书，按关掉这一页处理后换过去。 */
  async openPendingShortcut(): Promise<void> {
    if (!this.pageVisible || this.closing || !RecentReadShortcut.isPending()) return;
    if (RecentReadShortcut.takeIfOpen([this.bookUrl, this.book ? this.book.bookUrl : ''])) return;
    this.closing = true;
    let opened = false;
    try {
      await this.leavePlayback();
      opened = await RecentReadShortcut.openPending(true);
    } catch (error) {
      console.error('从听书页打开别的书失败:', error);
    }
    if (!opened) this.closing = false;
  }

  async stopAudioPlayback(): Promise<void> {
    if (this.stopPlaybackPromise) {
      await this.stopPlaybackPromise;
      return;
    }
    const task = this.performStopAudioPlayback();
    this.stopPlaybackPromise = task;
    try {
      await task;
    } finally {
      this.stopPlaybackPromise = null;
    }
  }

  private async performStopAudioPlayback(): Promise<void> {
    // 停止后播放器的位置会清零，先把当前进度存下来，下次打开才能接着听。
    if (this.playback.matches(this.book?.bookUrl || '', this.chapterIndex) && this.latestPositionMs > 0) {
      await this.saveProgressNow(true);
    }
    this.clearProgressSaveTimer();
    this.loadingSerial++;
    AudioPrefetch.get().cancel();
    await this.playback.stop();
    await this.stopAudioBackground();
    ReaderTtsFloatingSession.clear(this.floatingSessionOwnerId);
    this.playbackState = 'idle';
    this.statusText = '已停止听书';
  }

  async openVoiceDialog(): Promise<void> {
    this.voiceCodeInput = this.book?.getVariable('custom') || '';
    await this.refreshVoiceSource();
    this.openVoiceCodeDialog();
  }

  async refreshVoiceSource(): Promise<void> {
    // 听书会话可能在书源更新之前就已经打开（后台一直在播），这里重新读一次书源，
    // 否则拿到的还是旧定义，看不到新声明的音色列表。
    try {
      const origin = this.book?.origin || '';
      const latest = origin ? await AppDatabase.getInstance().getBookSource(origin) : null;
      if (latest && this.book?.origin === origin) {
        this.source = latest;
        this.refreshVoiceOptions();
        this.publishVoiceChoices();
      }
    } catch (e) {
      console.warn('刷新书源失败:', e);
    }
  }

  sourceVoices(): NativeVoiceOption[] {
    return NativeSourceService.voices(this.source);
  }

  /** 音色列表，最前面加一项「默认」（不指定音色）。 */
  voiceChoices(): NativeVoiceOption[] {
    const choices: NativeVoiceOption[] = [{ id: '', name: '默认' }];
    const voices = choices.concat(this.sourceVoices());
    if (this.audioVoiceCode && !voices.some((voice: NativeVoiceOption): boolean => voice.id === this.audioVoiceCode)) {
      voices.push({ id: this.audioVoiceCode, name: this.audioVoiceCode });
    }
    return voices;
  }

  currentVoiceIndex(): number {
    return Math.max(0, this.voiceChoices().findIndex((voice: NativeVoiceOption): boolean =>
      voice.id === this.audioVoiceCode));
  }

  selectVoice(index: number): void {
    const voice = this.voiceChoices()[index];
    if (!voice || voice.id === this.audioVoiceCode) return;
    this.voiceCodeInput = voice.id;
    this.saveVoiceCode().catch((error: Error) => {
      console.warn('切换听书音色失败:', error);
      HdsFeedback.showToast('切换音色失败，请重试');
    });
  }

  publishVoiceChoices(): void {
    ReaderTtsFloatingSession.configureTtsVoices(
      this.floatingSessionOwnerId,
      this.voiceChoices().map((voice: NativeVoiceOption): string => voice.name),
      this.currentVoiceIndex(),
      (index: number) => this.selectVoice(index)
    );
  }

  refreshVoiceOptions(): void {
    const titles = this.voiceChoices().map((voice: NativeVoiceOption): string => voice.name);
    // 与 TTS 一样，仅在音色变化时更新选项，播放进度刷新不向 Select 反复传入新数组。
    if (titles.length !== this.audioVoiceTitles.length ||
      titles.some((title: string, index: number): boolean => title !== this.audioVoiceTitles[index])) {
      this.audioVoiceTitles = titles;
    }
    this.audioVoiceIndex = this.currentVoiceIndex();
  }

  currentVoiceCode(): string {
    const code = this.book?.getVariable('custom') || '';
    if (!code) return '默认';
    const voice = this.sourceVoices().find((item: NativeVoiceOption): boolean => item.id === code);
    return voice ? voice.name : code;
  }

  displayIntro(): string {
    const value = this.book?.customIntro || this.book?.intro || '暂无书籍简介';
    return value.replace(/&lrm;|&nbsp;/gi, '').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]+>/g, '').trim();
  }

  applyPendingPanelAction(): void {
    const action = this.pendingPanelAction;
    this.pendingPanelAction = '';
    if (action === 'voice') this.openVoiceDialog();
  }

  publishFloatingSession(): void {
    const book = this.book;
    if (!book || !this.floatingSessionOwnerId || (!this.playback.mediaUrl && !this.awaitingFirstPlay)) return;
    ReaderTtsFloatingSession.attach(
      this.floatingSessionOwnerId,
      book.bookUrl,
      book.name || '正在听书',
      this.currentChapter()?.title || '',
      !this.isPlaying(),
      () => this.togglePlayback(),
      () => !this.isPlaying(),
      () => this.stopAudioPlayback()
    );
    ReaderTtsFloatingSession.configureControls(
      this.floatingSessionOwnerId,
      () => { this.handleMediaChapterCommand(-1); },
      () => { this.handleMediaChapterCommand(1); },
      (value: number) => this.changeSpeed(value),
      (minutes: number) => this.setSleepTimer(minutes)
    );
    ReaderTtsFloatingSession.configureChapterTimer(this.floatingSessionOwnerId, true);
    ReaderTtsFloatingSession.configureTimerExtend(this.floatingSessionOwnerId,
      (minutes: number) => this.extendSleepTimer(minutes));
    ReaderTtsFloatingSession.configureAudioControls(
      this.floatingSessionOwnerId,
      this.currentVoiceCode(),
      () => this.openFloatingPanel('voice'),
      (positionMs: number) => this.seekTo(positionMs)
    );
    ReaderTtsFloatingSession.configureAudioSkip(
      this.floatingSessionOwnerId,
      this.skipHeadSeconds,
      this.skipTailSeconds,
      (headSeconds: number, tailSeconds: number) => this.changeSkipRange(headSeconds, tailSeconds),
      (deltaMs: number) => this.seekBy(deltaMs),
      () => this.undoSkip()
    );
    this.publishVoiceChoices();
    ReaderTtsFloatingSession.configureCatalog(
      this.floatingSessionOwnerId,
      this.chapters.map((chapter: BookChapter) => chapter.title),
      this.chapterIndex,
      (index: number) => {
        this.selectChapter(index).catch((error: Error) => console.warn('听书目录跳转失败:', error));
      },
      this.chapterCachedFlags()
    );
    this.publishAudioOffline();
    this.updateFloatingSession();
  }

  updateFloatingSession(): void {
    if (!ReaderTtsFloatingSession.isOwner(this.floatingSessionOwnerId) || !this.book) return;
    ReaderTtsFloatingSession.update(
      this.floatingSessionOwnerId,
      this.book.name || '正在听书',
      this.currentChapter()?.title || '',
      !this.isPlaying()
    );
    ReaderTtsFloatingSession.updateDetails(
      this.floatingSessionOwnerId,
      this.displayIntro(), '', '', '', this.panelCover(),
      this.activeThemeShelfFrame(),
      `${this.chapterIndex + 1}/${Math.max(1, this.chapters.length)}章`,
      this.speed, this.sleepMinutes, this.sleepRemainingSeconds,
      this.chapterIndex > 0, this.chapterIndex < this.chapters.length - 1
    );
    ReaderTtsFloatingSession.updateAudioProgress(
      this.floatingSessionOwnerId, this.latestPositionMs, this.latestDurationMs);
    ReaderTtsFloatingSession.updateCatalogIndex(this.floatingSessionOwnerId, this.chapterIndex);
    this.syncFloatingStatus();
  }

  /** 读书籍目录、取音频地址、播放器缓冲都算加载中。 */
  isPanelBusy(): boolean {
    return this.openingBook || this.playbackState === 'loading' || this.playbackState === 'initialized' ||
      this.playbackState === 'prepared';
  }

  /** 播放面板上的提示：加载中显示进行到哪一步，失败时显示原因，正常播放或暂停时不显示。 */
  panelStatusText(): string {
    return this.isPanelBusy() || this.playbackState === 'error' ? this.statusText : '';
  }

  /** 共享会话已发布时（如切章缓冲），书架上的播放面板和胶囊也显示同样的加载状态。 */
  syncFloatingStatus(): void {
    ReaderTtsFloatingSession.updateStatus(this.floatingSessionOwnerId, this.panelStatusText(), this.isPanelBusy());
  }

  openFloatingPanel(action: string): void {
    router.pushUrl({
      url: 'pages/AudioBook',
      params: { bookUrl: this.bookUrl, audioPanelAction: action }
    }).catch((error: Error) => console.warn('打开听书设置面板失败:', error));
  }

  scheduleProgressSave(): void {
    if (this.progressSaveTimerId >= 0) return;
    this.progressSaveTimerId = setTimeout(() => {
      this.progressSaveTimerId = -1;
      this.saveProgressNow();
    }, 5000);
  }

  async saveProgressNow(notifyShelf: boolean = false): Promise<void> {
    const book = this.book;
    const chapter = this.currentChapter();
    // 没点过播放就关掉不算听过，不刷新最近阅读时间，免得书架按最近阅读排序时被顶上去。
    if (!book || !chapter || this.awaitingFirstPlay) return;
    const chapterIndex = this.chapterIndex;
    const chapterPosition = Math.max(0, Math.floor(this.latestPositionMs || this.positionMs));
    const chapterTitle = chapter.title;
    const chapterTime = Date.now();
    book.durChapterIndex = chapterIndex;
    book.durChapterPos = chapterPosition;
    book.durChapterTitle = chapterTitle;
    book.durChapterTime = chapterTime;
    book.putVariable('readStarted', '1');
    book.putVariable('lastReadTime', String(chapterTime));
    const bookUrl = book.bookUrl;
    const variable = book.variable;
    const syncRelevant = !!book.origin && book.origin !== 'local';
    const previous = this.progressSaveQueue.catch(() => {});
    const next = previous.then(async () => {
      await AppDatabase.getInstance().updateBookReadingProgress(
        bookUrl, chapterTitle, chapterIndex, chapterPosition, chapterTime, variable,
        syncRelevant && notifyShelf);
      if (notifyShelf) AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    });
    this.progressSaveQueue = next;
    try {
      await next;
    } catch (error) {
      console.warn('保存听书进度失败:', error);
    }
  }

  queueBookStateSave(book: Book): Promise<void> {
    const previous = this.progressSaveQueue.catch(() => {});
    const next = previous.then(async () => {
      await AppDatabase.getInstance().updateBook(book, false);
    });
    this.progressSaveQueue = next;
    return next;
  }

  currentChapter(): BookChapter | null {
    return this.chapterIndex >= 0 && this.chapterIndex < this.chapters.length ? this.chapters[this.chapterIndex] : null;
  }

  clampChapterIndex(index: number): number {
    if (this.chapters.length === 0) return 0;
    return Math.max(0, Math.min(index || 0, this.chapters.length - 1));
  }

  isPlaying(): boolean {
    return this.playbackState === 'playing';
  }

  savedSpeed(book: Book): number {
    const value = Number(book.getVariable('audioSpeed') || 1);
    return PlaybackSpeed.normalize(value);
  }

  displayCover(): ResourceStr {
    const raw = BookCoverResolver.first(this.book, this.appDarkMode);
    return typeof raw === 'string' && this.sourceCoverRevision >= 0 ? BookCoverCache.displayCover(getContext(this), raw) : raw;
  }

  onThemeBookCoverChanged(): void {
    this.updateFloatingSession();
  }

  panelCover(): ResourceStr {
    return this.displayCover();
  }

  /** 主题边框不论封面来源都套，开关见主题页“主题边框”。 */
  activeThemeShelfFrame(): ResourceStr {
    return ThemeBookCoverSettings.frameIf(this.appDarkMode);
  }

  formatDuration(valueMs: number): string {
    const totalSeconds = Math.max(0, Math.floor((valueMs || 0) / 1000));
    const hours = Math.floor(totalSeconds / 3600);
    const minutes = Math.floor((totalSeconds % 3600) / 60);
    const seconds = totalSeconds % 60;
    const mm = minutes.toString().padStart(2, '0');
    const ss = seconds.toString().padStart(2, '0');
    return hours > 0 ? `${hours}:${mm}:${ss}` : `${minutes}:${ss}`;
  }

  stateLabel(state: string): string {
    if (state === 'playing') return '正在播放';
    if (state === 'paused' || state === 'stopped') return '已暂停';
    if (state === 'loading' || state === 'initialized' || state === 'prepared') return '正在缓冲音频…';
    if (state === 'completed') return '本章播放完成';
    if (state === 'error') return '播放失败，可点击播放重试';
    return '准备播放';
  }

  errorMessage(error: Object): string {
    if (error instanceof Error) return error.message || String(error);
    return String(error || '未知错误');
  }

  // 后台播放许可、媒体会话和保活心跳都存在 AudioBookAvSessionHolder 里，整个进程只有一份。
  // 以前每个听书页各记一份：重新打开听书页后，新页面以为还没申请，会重设共享会话（书还没加载完，
  // 标题为空、没有上一章下一章）；旧页面的心跳还在用旧章节刷新会话，通知栏控件就乱了。
  // 许可本身由 BackgroundPermit 统一管理（缓存、规则校验、局域网服务也在用），这里只登记和释放“听书”这一方。
  startAudioBackground(): Promise<void> {
    AudioBookAvSessionHolder.backgroundDesired = true;
    // 没申请到时也要有心跳：它每 30 秒再试一次，并把许可那边重试的结果同步回来。
    this.startAudioBackgroundHeartbeat();
    return this.enqueueAudioBackground((): Promise<void> => this.performStartAudioBackground());
  }

  stopAudioBackground(): Promise<void> {
    AudioBookAvSessionHolder.backgroundDesired = false;
    this.stopAudioBackgroundHeartbeat();
    return this.enqueueAudioBackground((): Promise<void> => this.performStopAudioBackground());
  }

  private enqueueAudioBackground(task: () => Promise<void>): Promise<void> {
    const next = AudioBookAvSessionHolder.backgroundQueue.then(task);
    AudioBookAvSessionHolder.backgroundQueue = next.catch((error: Error): void => {
      console.warn('处理听书后台任务失败:', error);
    });
    return AudioBookAvSessionHolder.backgroundQueue;
  }

  private async performStartAudioBackground(): Promise<void> {
    // 排队期间又被停止了：交给后面排着的停止处理。
    if (!AudioBookAvSessionHolder.backgroundDesired) return;
    AudioBookAvSessionHolder.backgroundStarting = true;
    try {
      const agent = await this.createAudioWantAgent();
      if (AudioBookAvSessionHolder.session) {
        await this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PLAY);
      } else {
        await this.startAudioAvSession(agent);
      }
      AudioBookAvSessionHolder.backgroundRunning = await BackgroundPermit.acquire(
        getContext(this) as common.UIAbilityContext, AUDIO_PERMIT_OWNER, 'audioPlayback', agent);
      if (!AudioBookAvSessionHolder.backgroundRunning) {
        console.warn(`申请听书后台任务未成功，稍后重试: ${BackgroundPermit.debugState()}`);
      }
    } catch (error) {
      console.warn('申请听书后台任务失败:', error);
    } finally {
      AudioBookAvSessionHolder.backgroundStarting = false;
    }
  }

  private async performStopAudioBackground(): Promise<void> {
    // 排队期间又开始播放了：会话和许可都留着，后面排着的启动会接着用。
    if (AudioBookAvSessionHolder.backgroundDesired) return;
    await this.releaseAudioAvSession();
    AudioBookAvSessionHolder.backgroundRunning = false;
    await BackgroundPermit.release(AUDIO_PERMIT_OWNER);
  }

  /** 心跳只有一个，每次都交给当前接管播放器的页面处理，旧页面不会再用旧章节刷新会话。 */
  startAudioBackgroundHeartbeat(): void {
    if (AudioBookAvSessionHolder.heartbeatId >= 0) return;
    AudioBookAvSessionHolder.heartbeatId = setInterval((): void => {
      const commands = AudioBookAvSessionHolder.commands;
      if (!commands) return;
      commands.keepAlive().catch((error: Error) => {
        console.warn('听书后台播放保活失败:', error);
      });
    }, 30000);
  }

  stopAudioBackgroundHeartbeat(): void {
    if (AudioBookAvSessionHolder.heartbeatId < 0) return;
    clearInterval(AudioBookAvSessionHolder.heartbeatId);
    AudioBookAvSessionHolder.heartbeatId = -1;
  }

  async keepAudioBackgroundAlive(): Promise<void> {
    const state = this.playback.state;
    if (!AudioBookAvSessionHolder.backgroundDesired || !this.playback.mediaUrl || state === 'idle' || state === 'error') {
      this.stopAudioBackgroundHeartbeat();
      return;
    }
    // 许可可能被系统取消，或上次没申请到、后来重试成功了：按实际情况对齐。
    if (!AudioBookAvSessionHolder.backgroundStarting) {
      AudioBookAvSessionHolder.backgroundRunning = BackgroundPermit.satisfies(AUDIO_PERMIT_OWNER);
    }
    if (!AudioBookAvSessionHolder.backgroundRunning && !AudioBookAvSessionHolder.backgroundStarting) {
      // 暂停着时不去申请：系统可能正是因为没有声音才收回的，继续播放时会重新申请。
      if (state !== 'paused' && state !== 'stopped' && state !== 'completed') await this.startAudioBackground();
      return;
    }
    if (!AudioBookAvSessionHolder.session) {
      const agent = await this.createAudioWantAgent();
      await this.startAudioAvSession(agent);
    }
    await this.updateAudioAvSessionState(state === 'playing' ?
      avSession.PlaybackState.PLAYBACK_STATE_PLAY : avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
  }

  async releaseAudioAvSession(): Promise<void> {
    const session = AudioBookAvSessionHolder.session;
    AudioBookAvSessionHolder.session = null;
    AudioBookAvSessionHolder.mediaCover.clear();
    if (session) {
      this.unregisterAudioAvSessionCommands(session);
      try {
        await session.setAVPlaybackState({ state: avSession.PlaybackState.PLAYBACK_STATE_STOP });
      } catch (error) {
        console.warn('标记听书媒体会话停止失败:', error);
      }
      try {
        await session.deactivate();
      } catch (error) {
        console.warn('停用听书媒体会话失败:', error);
      }
      try {
        await session.destroy();
      } catch (error) {
        console.warn('销毁听书媒体会话失败:', error);
      }
    }
  }

  async startAudioAvSession(agent: WantAgent): Promise<void> {
    if (AudioBookAvSessionHolder.sessionStarting) return;
    AudioBookAvSessionHolder.sessionStarting = true;
    try {
      let session = AudioBookAvSessionHolder.session;
      if (!session) {
        session = await this.createAudioAvSession();
        AudioBookAvSessionHolder.session = session;
        // 回调转发给 AudioBookAvSessionHolder.commands，只在建会话时注册一次。
        this.registerAudioAvSessionCommands(session);
      }
      await session.setLaunchAbility(agent);
      await session.setAVQueueTitle(this.book?.name || '听书');
      await session.setAVMetadata(this.audioAvMetadata());
      await session.setExtras({
        bookUrl: this.bookUrl,
        chapterIndex: this.chapterIndex,
        chapterTitle: this.currentChapter()?.title || ''
      });
      await this.updateAudioAvSessionState(avSession.PlaybackState.PLAYBACK_STATE_PLAY);
      await session.activate();
    } finally {
      AudioBookAvSessionHolder.sessionStarting = false;
    }
  }

  /**
   * 一个 Ability 只能有一个媒体会话。刚从朗读切过来时，朗读的会话可能还没销毁完，
   * 建会话会报"session is existed"，稍等再试几次。
   */
  private async createAudioAvSession(): Promise<avSession.AVSession> {
    for (let attempt = 0; ; attempt++) {
      try {
        return await avSession.createAVSession(getContext(this), 'LegadoAudioBook', 'audio');
      } catch (error) {
        if (attempt >= 3 || !this.errorMessage(error as Object).includes('existed')) throw error as Error;
        await new Promise<void>((resolve: () => void): number => setTimeout(resolve, 300 * (attempt + 1)));
      }
    }
  }

  registerAudioAvSessionCommands(session: avSession.AVSession): void {
    this.claimMediaCommands();
    session.on('play', (): void => AudioBookAvSessionHolder.commands?.play());
    session.on('pause', (): void => AudioBookAvSessionHolder.commands?.pause());
    session.on('stop', (): void => AudioBookAvSessionHolder.commands?.stop());
    session.on('playNext', (): void => AudioBookAvSessionHolder.commands?.next());
    session.on('playPrevious', (): void => AudioBookAvSessionHolder.commands?.previous());
    session.on('seek', (time: number): void => AudioBookAvSessionHolder.commands?.seek(time));
    // 回调参数按文档是秒；没给就按面板上的 15 秒。
    session.on('fastForward', (time?: number): void =>
      AudioBookAvSessionHolder.commands?.seekBy(time && time > 0 ? time * 1000 : AudioSkipRange.SEEK_STEP_MS));
    session.on('rewind', (time?: number): void =>
      AudioBookAvSessionHolder.commands?.seekBy(-(time && time > 0 ? time * 1000 : AudioSkipRange.SEEK_STEP_MS)));
    session.on('setSpeed', (speed: number): void => AudioBookAvSessionHolder.commands?.setSpeed(speed));
  }

  /** 这个页面接管播放器时调用，之后系统媒体控制的命令都由它处理。 */
  claimMediaCommands(): void {
    AudioBookAvSessionHolder.commands = {
      play: (): void => {
        this.playback.resume().catch((error: Error) => {
          this.onPlaybackError(this.errorMessage(error));
        });
      },
      pause: (): void => {
        this.playback.pause().catch(() => {});
      },
      stop: (): void => {
        this.stopAudioPlayback().catch(() => {});
      },
      next: (): void => this.handleMediaChapterCommand(1),
      previous: (): void => this.handleMediaChapterCommand(-1),
      seek: (time: number): void => this.seekTo(time),
      seekBy: (deltaMs: number): void => this.seekBy(deltaMs),
      setSpeed: (speed: number): void => this.changeSpeed(speed),
      keepAlive: (): Promise<void> => this.keepAudioBackgroundAlive(),
      refreshMetadata: async (): Promise<void> => {
        const session = AudioBookAvSessionHolder.session;
        if (session && this.handlesPlaybackEvents()) await session.setAVMetadata(this.audioAvMetadata());
      }
    };
  }

  unregisterAudioAvSessionCommands(session: avSession.AVSession): void {
    try { session.off('play'); } catch (_) {}
    try { session.off('pause'); } catch (_) {}
    try { session.off('stop'); } catch (_) {}
    try { session.off('playNext'); } catch (_) {}
    try { session.off('playPrevious'); } catch (_) {}
    try { session.off('seek'); } catch (_) {}
    try { session.off('fastForward'); } catch (_) {}
    try { session.off('rewind'); } catch (_) {}
    try { session.off('setSpeed'); } catch (_) {}
  }

  async updateAudioAvSessionState(state: avSession.PlaybackState): Promise<void> {
    // 会话可能是之前那个听书页建的；接管播放器的新页面也要能更新它的标题和播放状态。
    const session = AudioBookAvSessionHolder.session;
    if (!session) return;
    try {
      await session.setAVMetadata(this.audioAvMetadata());
      await session.setAVPlaybackState({
        state: state,
        speed: this.speed,
        position: { elapsedTime: this.latestPositionMs, updateTime: Date.now() },
        bufferedTime: this.latestDurationMs,
        loopMode: avSession.LoopMode.LOOP_MODE_SEQUENCE,
        activeItemId: this.chapterIndex
      });
      if (state === avSession.PlaybackState.PLAYBACK_STATE_PLAY ||
        state === avSession.PlaybackState.PLAYBACK_STATE_BUFFERING) await session.activate();
    } catch (error) {
      console.warn('更新听书媒体控制状态失败:', error);
    }
  }

  audioAvMetadata(): avSession.AVMetadata {
    const chapter = this.currentChapter();
    const metadata: avSession.AVMetadata = {
      assetId: `${this.bookUrl}_${this.chapterIndex}`,
      title: chapter?.title || this.book?.name || '听书',
      subtitle: this.book?.name || '',
      artist: this.book?.author || this.book?.originName || '听书',
      author: this.book?.author || '',
      album: this.book?.name || '听书',
      duration: this.latestDurationMs,
      previousAssetId: this.chapterIndex > 0 ? `${this.bookUrl}_${this.chapterIndex - 1}` : '',
      nextAssetId: this.chapterIndex < this.chapters.length - 1 ? `${this.bookUrl}_${this.chapterIndex + 1}` : '',
      avQueueName: this.book?.name || '听书',
      avQueueId: this.bookUrl || 'audio_book'
    };
    const cover = BookCoverResolver.first(this.book, this.appDarkMode);
    const session = AudioBookAvSessionHolder.session;
    const image = AudioBookAvSessionHolder.mediaCover.getImage(getContext(this), this.bookUrl, cover, (): void => {
      if (!session || session !== AudioBookAvSessionHolder.session) return;
      // 始终从当前接管页面取最新章节和状态，不让旧页面的下载回调覆盖媒体信息。
      AudioBookAvSessionHolder.commands?.refreshMetadata().catch((error: Error) => {
        console.warn('更新听书媒体封面失败:', error);
      });
    });
    if (image) {
      metadata.mediaImage = image;
      metadata.avQueueImage = image;
    }
    return metadata;
  }

  async createAudioWantAgent(): Promise<WantAgent> {
    const context = getContext(this) as common.UIAbilityContext;
    return await createLaunchAgent(context, 1101, {
      audioBookAction: 'openPanel',
      bookUrl: this.bookUrl
    });
  }

  clearProgressSaveTimer(): void {
    if (this.progressSaveTimerId >= 0) clearTimeout(this.progressSaveTimerId);
    this.progressSaveTimerId = -1;
  }

  clearSleepTimer(): void {
    if (this.sleepTimerId >= 0) clearInterval(this.sleepTimerId);
    this.sleepTimerId = -1;
    this.sleepRemainingSeconds = 0;
  }

  pageColor(): string { return ThemeRuntime.pageColor(this.appDarkMode); }
  cardColor(): string { return ThemeRuntime.cardColor(this.appDarkMode); }
  inputColor(): string { return ThemeRuntime.inputColor(this.appDarkMode); }
  primaryTextColor(): string { return ThemeRuntime.primaryTextColor(this.appDarkMode); }
  secondaryTextColor(): string { return ThemeRuntime.subTextColor(this.appDarkMode); }
  subTextColor(): string { return ThemeRuntime.subTextColor(this.appDarkMode); }
  accentColor(): string { return ThemeRuntime.accentColor(this.appDarkMode); }

  /** 播放进度用主题进度条的颜色与滑块图（不铺轨道图）。 */
  private progressLook(): ProgressSliderModifier {
    const defaults = new ProgressSliderDefaults();
    defaults.trackColor = this.inputColor();
    defaults.selectedColor = this.accentColor();
    return ThemeProgressBar.slider(2, this.appDarkMode, defaults, this.themeRevision);
  }

  bookInitial(): string {
    const name = (this.book?.name || '书').trim();
    return name.length > 0 ? name.substring(0, 1) : '书';
  }

  /**
   * 目录里的"已下载"标记。只看离线音频，不看 chapter.cacheDate：
   * 播放时取到的地址文本也会进正文缓存并改写 cacheDate，但那样断网照样播不了。
   */
  isChapterCached(canonicalIndex: number): boolean {
    if (!this.book || this.book.origin === 'local') return false;
    return this.offlineChapterDates.has(canonicalIndex);
  }

  async refreshOfflineChapters(): Promise<void> {
    const book = this.book;
    const bookUrl = book?.bookUrl || '';
    if (!book || !bookUrl || book.origin === 'local') return;
    try {
      const dates = await AudioOfflineStore.downloadedDates(bookUrl,
        this.chapters.map((chapter: BookChapter): string => chapter.url),
        this.chapters.map((chapter: BookChapter): string => chapter.title), book.getVariable('custom') || '');
      const bytes = await AudioOfflineStore.bookBytes(bookUrl);
      if (this.book?.bookUrl !== bookUrl) return;
      this.offlineChapterDates = dates;
      this.offlineBookBytes = bytes;
      this.refreshChapterDataSource();
      ReaderTtsFloatingSession.updateCatalogCachedFlags(this.floatingSessionOwnerId, this.chapterCachedFlags());
      this.publishAudioOffline();
    } catch (error) {
      console.warn('读取已下载音频章节失败:', error);
    }
  }

  /** 把离线信息交给浮动会话，书架胶囊打开的播放面板和目录才有同样的下载入口和标记。 */
  publishAudioOffline(): void {
    const book = this.book;
    if (!book || book.origin === 'local') {
      ReaderTtsFloatingSession.configureAudioOffline(this.floatingSessionOwnerId, null);
      return;
    }
    ReaderTtsFloatingSession.configureAudioOffline(this.floatingSessionOwnerId, {
      author: book.author || '',
      cachedLabel: '已下载',
      summary: this.offlineSummaryText(),
      onShelf: this.bookOnShelf,
      addToShelf: (): void => {
        this.addBookToShelf().catch((error: Error) => console.warn('听书页加入书架失败:', error));
      },
      openDownload: (ui: UIContext): void => {
        this.openOfflineMenu(ui).catch((error: Error) => console.warn('打开离线下载菜单失败:', error));
      },
      chapterAction: (ui: UIContext, canonicalIndex: number): void => {
        this.openChapterOfflineMenu(ui, canonicalIndex)
          .catch((error: Error) => console.warn('打开本章离线菜单失败:', error));
      },
      refresh: (): Promise<void> => this.refreshOfflineChapters()
    });
  }

  /**
   * 试听的临时书转正入架，和详情页“加入书架”一样套新书默认分组、带上标记标签。
   * 书架已有同一作品的别的来源时只提示，不在播放中换源。
   */
  async addBookToShelf(): Promise<void> {
    const book = this.book;
    if (!book || this.bookOnShelf || this.addingToShelf) return;
    this.addingToShelf = true;
    try {
      const context = getContext(this);
      const db = AppDatabase.getInstance();
      await db.initWithContext(context);
      const sameWork = await SearchBookShelfHelper.findSameWorkShelfBook(book, book.bookUrl);
      if (sameWork) {
        HdsFeedback.showToast(`书架已有《${sameWork.name || book.name}》（来源：${sameWork.originName || '其他书源'}）`);
        return;
      }
      const groupName = await NewBookGroupStore.apply(context, book);
      SourceShelfEvents.added(book);
      SearchExplorePendingBook.clearPendingAddToShelf(book);
      const engineBook = ReadBookEngine.get().book;
      if (engineBook && engineBook !== book && engineBook.bookUrl === book.bookUrl) {
        engineBook.group = book.group;
        SearchExplorePendingBook.clearPendingAddToShelf(engineBook);
      }
      await BookMarkService.carryTagsToShelfBook(book);
      await db.updateBook(book, true, 'audio_panel_add_to_shelf');
      // 详情页“不加入”后留着等停播再删的临时书，现在不用删了。
      PendingTrialBookCleanup.cancel(book.bookUrl);
      this.bookOnShelf = true;
      this.publishAudioOffline();
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast(NewBookGroup.addedToast(groupName));
    } catch (error) {
      console.error('听书页加入书架失败:', error);
      HdsFeedback.showToast('加入书架失败');
    } finally {
      this.addingToShelf = false;
    }
  }

  onShelfUpdateTimeChanged(): void {
    // 书架上的下载任务结束、删除已下载音频、边听边下完成一章后都会通知。
    this.refreshOfflineChapters();
    if (!this.bookOnShelf) this.recheckBookOnShelf();
  }

  /** 试听中从详情页等别处加入了书架，面板右上角换回“下载”。 */
  private async recheckBookOnShelf(): Promise<void> {
    const book = this.book;
    if (!book || this.addingToShelf) return;
    try {
      const stored = await AppDatabase.getInstance().getBook(book.bookUrl);
      if (!stored || SearchExplorePendingBook.isPendingAddToShelf(stored) || this.book !== book) return;
      book.group = stored.group;
      SearchExplorePendingBook.clearPendingAddToShelf(book);
      this.bookOnShelf = true;
      this.publishAudioOffline();
    } catch (error) {
      console.warn('读取书架状态失败:', error);
    }
  }

  /** 目录摘要行的离线说明。 */
  offlineSummaryText(): string {
    if (this.offlineChapterDates.size === 0) return '';
    return `已下载 ${this.offlineChapterDates.size} 章 · ${ReaderCacheBudgetPolicy.formatBytes(this.offlineBookBytes)}`;
  }

  /** 听书页的离线入口：批量下载、边听边下设置、删除。目录头和播放面板的"下载"都打开它。 */
  async openOfflineMenu(ui: UIContext): Promise<void> {
    const book = this.book;
    if (!book || book.origin === 'local' || this.chapters.length === 0) return;
    const nextCount = Math.min(20, this.chapters.length - this.chapterIndex);
    const prefetch = AudioOfflineStore.prefetchCount();
    const all: promptAction.Button = { text: '下载全部章节', color: this.accentColor() };
    const next: promptAction.Button = { text: `从本章起下载 ${nextCount} 章`, color: this.accentColor() };
    const auto: promptAction.Button = {
      text: prefetch > 0 ? `边听边下：已开启（后 ${prefetch} 章）` : '边听边下：已关闭',
      color: this.accentColor()
    };
    const remove: promptAction.Button = {
      text: `删除已下载音频（${this.offlineChapterDates.size} 章）`,
      color: ThemeRuntime.dangerColor(this.appDarkMode)
    };
    let index = -1;
    try {
      const result: promptAction.ActionMenuSuccessResponse = await ThemedDialog.showActionMenu(ui, {
        title: this.offlineSummaryText() || '离线下载',
        buttons: this.offlineChapterDates.size > 0 ? [all, next, auto, remove] : [all, next, auto]
      });
      index = result.index;
    } catch (_) {
      return;
    }
    if (index === 2) {
      await this.openPrefetchMenu(ui);
    } else if (index === 3) {
      await this.deleteOfflineAudio(ui, book.bookUrl);
    } else if (index === 0) {
      await this.requestOfflineDownload(ui, []);
    } else if (index === 1) {
      const indexes: number[] = [];
      for (let i = this.chapterIndex; i < this.chapterIndex + nextCount; i++) indexes.push(i);
      await this.requestOfflineDownload(ui, indexes);
    }
  }

  async openPrefetchMenu(ui: UIContext): Promise<void> {
    const options = AudioOfflineSettingsStore.PREFETCH_OPTIONS;
    const current = AudioOfflineStore.prefetchCount();
    const buttons: promptAction.Button[] = options.map((count: number): promptAction.Button => ({
      text: `${count === current ? '✓ ' : ''}${count > 0 ? `提前下载后 ${count} 章` : '关闭'}`,
      color: count === current ? this.accentColor() : this.primaryTextColor()
    }));
    let index = -1;
    try {
      const result: promptAction.ActionMenuSuccessResponse = await ThemedDialog.showActionMenu(ui, {
        title: '边听边下：支持移动网络，会消耗流量；听完自动删除，手动下载的不受影响',
        buttons: [buttons[0], buttons[1], buttons[2], buttons[3]]
      });
      index = result.index;
    } catch (_) {
      return;
    }
    if (index < 0 || index >= options.length) return;
    await AudioOfflineSettingsStore.savePrefetch(ui.getHostContext() as common.Context, options[index]);
    if (options[index] <= 0) {
      AudioPrefetch.get().cancel();
      HdsFeedback.showToast('已关闭边听边下');
    } else {
      HdsFeedback.showToast(`已开启边听边下：提前下载后 ${options[index]} 章，移动网络也会下载`);
      if (this.book && this.playback.matches(this.book.bookUrl, this.chapterIndex)) {
        AudioPrefetch.get().schedule(this.book, this.chapterIndex);
      }
    }
  }

  /** 目录里长按某一章：下载或删除这一章。 */
  async openChapterOfflineMenu(ui: UIContext, canonicalIndex: number): Promise<void> {
    const book = this.book;
    const chapter = canonicalIndex >= 0 && canonicalIndex < this.chapters.length ? this.chapters[canonicalIndex] : null;
    if (!book || !chapter || book.origin === 'local') return;
    const downloaded = this.offlineChapterDates.has(canonicalIndex);
    let index = -1;
    try {
      const result: promptAction.ActionMenuSuccessResponse = await ThemedDialog.showActionMenu(ui, {
        title: chapter.title || `第${canonicalIndex + 1}章`,
        buttons: [downloaded ? { text: '删除本章音频', color: ThemeRuntime.dangerColor(this.appDarkMode) } :
          { text: '下载本章', color: this.accentColor() }]
      });
      index = result.index;
    } catch (_) {
      return;
    }
    if (index !== 0) return;
    if (!downloaded) {
      await this.requestOfflineDownload(ui, [canonicalIndex]);
      return;
    }
    try {
      await AudioOfflineStore.clearChapter(book.bookUrl, canonicalIndex);
      HdsFeedback.showToast('已删除本章音频');
      AudioPrefetch.notifyChanged();
    } catch (error) {
      console.warn('删除本章音频失败:', error);
      HdsFeedback.showToast('删除本章音频失败');
    }
  }

  async requestOfflineDownload(ui: UIContext, indexes: number[]): Promise<void> {
    const book = this.book;
    if (!book) return;
    const network = await AudioOfflineDownloadPrompt.prepare(ui, this.appDarkMode, indexes.length);
    if (network === AudioOfflineDownloadPrompt.CANCEL) return;
    if (!await AudioOfflineDownloadPrompt.send(book.bookUrl, indexes, network === AudioOfflineDownloadPrompt.CELLULAR)) {
      HdsFeedback.showToast('请回到书架，长按本书选择“缓存”下载');
    }
  }

  async deleteOfflineAudio(ui: UIContext, bookUrl: string): Promise<void> {
    try {
      const result = await ThemedDialog.showDialog(ui, {
        title: '删除已下载音频？',
        message: '删除本书下载到本地的音频文件，之后收听需要联网。',
        buttons: [{ text: '取消', color: this.subTextColor() },
          { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
      });
      if (result.index !== 1) return;
      const removed = await AudioOfflineStore.clearBook(bookUrl);
      HdsFeedback.showToast(`已删除 ${removed} 章音频`);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    } catch (error) {
      console.warn('删除已下载音频失败:', error);
      HdsFeedback.showToast('删除已下载音频失败');
    }
  }

  chapterCachedFlags(): boolean[] {
    const flags: boolean[] = [];
    for (let index = 0; index < this.chapters.length; index++) {
      flags.push(this.isChapterCached(index));
    }
    return flags;
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }
}
