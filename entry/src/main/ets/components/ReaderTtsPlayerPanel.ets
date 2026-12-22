import { BookCover } from './book/BookCover';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ProgressSliderDefaults, ProgressSliderModifier, ThemeProgressBar } from '../theme/ThemeProgressBar';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { HdsFeedback } from '../utils/HdsFeedback';
import deviceInfo from '@ohos.deviceInfo';
import { curves, router } from '@kit.ArkUI';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { TtsPanelThemeBackground } from './TtsPanelThemeBackground';
import { ImmersiveMaterialSurface } from './ImmersiveMaterialSurface';
import { PlaybackLoudnessGain } from '../utils/PlaybackLoudnessGain';
import { PlaybackSpeed } from '../utils/PlaybackSpeed';
import { AudioSkipRange } from '../utils/AudioSkipRange';
import { AudioBookSettingsStore } from '../utils/AudioBookSettingsStore';
import { AudioSubtitleView } from './AudioSubtitleView';

/** 顶栏圆形按钮的尺寸。 */
const PANEL_CONTROL_SIZE: number = 40;
/** 听书“简介 | 字幕”切换条的高度。 */
const SUBTITLE_TABS_HEIGHT: number = 30;
/** 朗读卡和听书卡左上角小封面的尺寸。 */
const HERO_COVER_WIDTH: number = 42;
const HERO_COVER_HEIGHT: number = 56;
const HERO_COVER_RADIUS: number = 6;
/** 切换“简介 | 字幕”时页签底色滑动、内容淡入淡出的时长。 */
const SUBTITLE_SWITCH_MS: number = 300;
/** 听书进度滑条的高度：够手指拖动，不带系统默认的上下留白。 */
const AUDIO_PROGRESS_HEIGHT: number = 28;
/** 听书卡片“接下来”：简介收起时的行数、每行高度、最多列几集。 */
const INTRO_COLLAPSED_LINES: number = 3;
const INTRO_LINE_HEIGHT: number = 22;
const UP_NEXT_ROW_HEIGHT: number = 44;
const UP_NEXT_ROW_GAP: number = 4;
const UP_NEXT_HEADER_HEIGHT: number = 26;
const UP_NEXT_MAX: number = 3;
const SECONDARY_TIMER: string = 'timer';
const SECONDARY_SPEED: string = 'speed';
const SECONDARY_CATALOG: string = 'catalog';
const SECONDARY_STOP: string = 'stop';
const SECONDARY_SKIP: string = 'skip';
// 听视频：回到播放页看画面。
const SECONDARY_WATCH: string = 'watch';
/** 跳过提示显示的时长。 */
const SKIP_NOTICE_MS: number = 3000;
/** 定时最后这么多秒按钮和状态行改用危险色，提醒快停了。 */
const TIMER_WARN_SECONDS: number = 60;
/** 定时面板 − / + 一次加减的分钟数。 */
const SLEEP_TIMER_STEP_MINUTES: number = 5;
/** 定时滑条最长分钟数。 */
const SLEEP_TIMER_MAX_MINUTES: number = 180;
/** 滑条前半段 1 分一格到这里，后半段 5 分一格到最长，两段各占一半轨道。 */
const SLEEP_TIMER_FINE_MINUTES: number = 60;
/** 滑条位置的取值范围 0–120：0–60 对应 0–60 分，60–120 对应 60–180 分。 */
const SLEEP_TIMER_SLIDER_MAX: number = SLEEP_TIMER_FINE_MINUTES * 2;
const SLEEP_TIMER_TICKS: number[] = [0, 30, 60, 120, 180];
const SLEEP_TIMER_TICK_WIDTH: number = 28;
const SLEEP_TIMER_TICK_HEIGHT: number = 12;
/** 定时面板 − / + 按钮的直径。 */
const SLEEP_TIMER_STEP_SIZE: number = 30;
/** 定时中间一行（滑条或逐章步进）的高度，两种一样高，切换时面板不跳。 */
const SLEEP_TIMER_ROW_HEIGHT: number = 32;
/** 滑条轨道两端比组件边缘缩进的距离（大约是滑块半径），刻度字按轨道起止对齐要扣掉它。 */
const SLEEP_TIMER_TRACK_INSET: number = 10;

/** 滑条位置 → 分钟：前半段 1 分一格，后半段按 5 分取整。 */
function sleepTimerPositionToMinutes(position: number): number {
  const pos = Math.max(0, Math.min(SLEEP_TIMER_SLIDER_MAX, Number.isFinite(position) ? position : 0));
  if (pos <= SLEEP_TIMER_FINE_MINUTES) return Math.round(pos);
  const coarseRange = SLEEP_TIMER_MAX_MINUTES - SLEEP_TIMER_FINE_MINUTES;
  const minutes = SLEEP_TIMER_FINE_MINUTES +
    (pos - SLEEP_TIMER_FINE_MINUTES) / (SLEEP_TIMER_SLIDER_MAX - SLEEP_TIMER_FINE_MINUTES) * coarseRange;
  return Math.min(SLEEP_TIMER_MAX_MINUTES, Math.round(minutes / 5) * 5);
}

/** 分钟 → 滑条位置，超过最长的按最长画。 */
function sleepTimerMinutesToPosition(minutes: number): number {
  const value = Math.max(0, Math.min(SLEEP_TIMER_MAX_MINUTES, Number.isFinite(minutes) ? minutes : 0));
  if (value <= SLEEP_TIMER_FINE_MINUTES) return value;
  return SLEEP_TIMER_FINE_MINUTES + (value - SLEEP_TIMER_FINE_MINUTES) /
    (SLEEP_TIMER_MAX_MINUTES - SLEEP_TIMER_FINE_MINUTES) * (SLEEP_TIMER_SLIDER_MAX - SLEEP_TIMER_FINE_MINUTES);
}

/**
 * 书架上预先建好、隐藏着的面板和展开期间，正文只放当前句前后这么多字（够铺满朗读卡片），展开结束再换成完整的前后文：
 * 完整的一段有上万字，隐藏时每换一句都要重排一次，展开那几帧也不该承担这次排版。
 */
const OPENING_TEXT_BEFORE_CHARS: number = 600;
const OPENING_TEXT_AFTER_CHARS: number = 900;
/** 截短前文时往前找段落开头最多多带这么多字（再多就不按段落切）。 */
const OPENING_TEXT_PARAGRAPH_SLACK: number = 1200;
/** 换成完整正文后等不到尺寸回调时，最晚这么久再定位一次当前句。 */
const SETTLE_SCROLL_FALLBACK_MS: number = 120;
/** 展开时进度条、播放键、操作行三组弹入：起始缩放、下沉距离、组间错开与弹簧参数。 */
const STEP_IN_SCALE: number = 0.96;
const STEP_IN_OFFSET_Y: number = 32;
const STEP_IN_GAP_MS: number = 40;
const STEP_IN_STIFFNESS: number = 420;
const STEP_IN_DAMPING: number = 36;

/** 定时剩余时间：不足一小时 mm:ss，否则 h:mm:ss。 */
function formatTimerRemaining(seconds: number): string {
  const total = Math.max(0, Math.floor(seconds));
  const hours = Math.floor(total / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  const secs = total % 60;
  const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
  return hours > 0 ? `${hours}:${pad(minutes)}:${pad(secs)}` : `${pad(minutes)}:${pad(secs)}`;
}

@Component
export struct ReaderTtsPlayerPanel {
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('mimoEnabled') mimoEnabled: boolean = false;
  @StorageProp('mimoMulti') mimoMulti: boolean = false;
  /** 多角色朗读（离线/自定义音色发声）开着：同样显示当前说话人和纠正入口。 */
  @StorageProp('castVoiceEnabled') castVoiceEnabled: boolean = false;
  @StorageProp('mimoCurrentRole') mimoCurrentRole: string = '';
  @StorageProp('mimoReadingStatus') mimoReadingStatus: string = '';
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  /** 阅读页朗读胶囊与面板的一镜到底（geometryTransition）id；空表示不用。 */
  @Prop sharedMotionId: string = '';
  /** 宿主自己负责面板的出现、裁切与形变（书架伴生条展开），面板不再带出场转场。 */
  @Prop hostDrivenMotion: boolean = false;
  /** 宿主展开到一半时置 true，进度条、播放键、操作行依次弹入；收起后置 false 复位。其他宿主保持默认。 */
  @Prop @Watch('onStepInVisibleChanged') stepInVisible: boolean = true;
  /** 封面正由宿主画的飞行封面代替时隐藏自己的封面（只改透明度，不动布局）。 */
  @Prop heroCoverHidden: boolean = false;
  /** 封面在面板里的位置、大小和圆角（面板坐标），宿主据此算飞行终点。 */
  onHeroCoverMeasured: (x: number, y: number, width: number, height: number, radius: number) => void =
    (): void => {};
  @StorageProp('themeRevision') themeRevision: number = 0;
  @Prop darkMode: boolean = false;
  @Prop accentColor: ResourceColor = '#5B8F86';
  @Prop playButtonColor: ResourceColor = '#5B8F86';
  @Prop primaryTextColor: ResourceColor = '#18191C';
  @Prop subTextColor: ResourceColor = '#71747A';
  @Prop panelColor: ResourceColor = '#F7F7F7';
  // Theme whose panel artwork is drawn behind the controls; empty keeps the plain glass surface.
  @Prop backgroundThemeId: string = '';
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop viewportHeight: number = 720;
  /** 宿主的展开动画结束后置 true；之前（含隐藏着预先建好时）正文只放当前句附近一小段。其他宿主保持默认。 */
  @Prop @Watch('onMotionSettledChanged') motionSettled: boolean = true;
  onClose: () => void = () => {};
  onOpenCatalog: () => void = () => {};
  // 书架上的面板脱离了阅读页，朗读模式下给一个回到正文的入口；阅读页自己的面板不显示。
  @Prop showOpenReader: boolean = false;
  onOpenReader: () => void = () => {};
  onOpenVoice: () => void = () => ReaderTtsFloatingSession.openVoice();
  /** 听书页的离线下载入口（下载、边听边下设置）。 */
  onOpenDownload: () => void = () => {};
  onTogglePlayback: () => void = () => {
    ReaderTtsFloatingSession.toggle();
  };
  // 听书页自己的书籍信息与播放状态。共享会话要等第一章音频地址取到后才发布，失败时又会被清掉，
  // 这段时间面板仍显示这本书和加载/失败提示，而不是朗读模式的占位文字。
  @Prop hostAudioPage: boolean = false;
  @Prop hostBookName: string = '';
  @Prop @Watch('onSubtitleBookChanged') hostBookUrl: string = '';
  /** 听书页自己发布播放会话用的主人 id；会话主人不是它时，会话里的目录和进度属于别的内容。 */
  @Prop hostSessionOwnerId: string = '';
  @Prop hostChapterTitle: string = '';
  @Prop hostIntro: string = '';
  @Prop hostCover: ResourceStr = '';
  @Prop hostPlaying: boolean = false;
  @Prop hostStatusText: string = '';
  @Prop hostBusy: boolean = false;
  @Prop hostVoiceTitles: string[] = [];
  @Prop hostVoiceIndex: number = 0;
  /** 在线有声书显示"下载"：听书页自己，或书架胶囊打开的面板（听书页发布了离线信息时）。 */
  @Prop hostDownloadAvailable: boolean = false;
  /** 试听、还没加入书架的有声书把右上角的“下载”换成“加入书架”。 */
  @Prop hostOnShelf: boolean = true;
  onAddToShelf: () => void = () => {};
  onSelectHostVoice: (index: number) => void = () => {};

  @StorageLink('globalTtsPaused') globalTtsPaused: boolean = false;
  @StorageProp('globalTtsBookUrl') @Watch('onSubtitleBookChanged') globalTtsBookUrl: string = '';
  /** 目录换了（标题、缓存标记）时变；“接下来”按它和章节名重新取。 */
  @StorageProp('globalTtsCatalogRevision') globalTtsCatalogRevision: number = 0;
  @StorageProp('globalTtsActive') globalTtsActive: boolean = false;
  @State readyBookCover: ResourceStr = '';
  @StorageLink('globalTtsBookName') globalTtsBookName: string = '';
  @StorageLink('globalTtsChapterTitle') globalTtsChapterTitle: string = '';
  @StorageLink('globalTtsMode') globalTtsMode: string = '';
  @StorageLink('globalTtsVoiceCode') globalTtsVoiceCode: string = '';
  @StorageLink('globalTtsCover') globalTtsCover: ResourceStr = '';
  @StorageLink('globalTtsCoverFrame') globalTtsCoverFrame: ResourceStr = '';
  @StorageLink('globalTtsContent') globalTtsContent: string = '';
  @StorageLink('globalTtsTextBefore') @Watch('onCurrentTextChanged') globalTtsTextBefore: string = '';
  @StorageLink('globalTtsCurrentText') @Watch('onCurrentTextChanged') globalTtsCurrentText: string = '';
  @StorageLink('globalTtsTextAfter') @Watch('onCurrentTextChanged') globalTtsTextAfter: string = '';
  @StorageLink('globalTtsChapterProgress') globalTtsChapterProgress: string = '';
  @StorageLink('globalTtsProgress') globalTtsProgress: number = 0;
  @StorageLink('globalTtsSpeed') globalTtsSpeed: number = 1;
  @StorageLink('globalTtsTimerMinutes') globalTtsTimerMinutes: number = 0;
  @StorageLink('globalTtsTimerRemainingSeconds') globalTtsTimerRemainingSeconds: number = 0;
  // 按章定时：还剩几章（含正在读的这一章）、开始时的章数；持有方支持时面板才给“按章节”。
  @StorageProp('globalTtsTimerChapters') globalTtsTimerChapters: number = 0;
  @StorageProp('globalTtsTimerChaptersTotal') globalTtsTimerChaptersTotal: number = 0;
  @StorageProp('globalTtsChapterTimerSupported') globalTtsChapterTimerSupported: boolean = false;
  @StorageLink('globalTtsCanPrevious') globalTtsCanPrevious: boolean = false;
  @StorageLink('globalTtsCanNext') globalTtsCanNext: boolean = false;
  @StorageLink('globalTtsAudioPositionMs') globalTtsAudioPositionMs: number = 0;
  @StorageLink('globalTtsAudioDurationMs') globalTtsAudioDurationMs: number = 0;
  @StorageProp('globalTtsAudioSkipHead') globalTtsAudioSkipHead: number = 0;
  @StorageProp('globalTtsAudioSkipTail') globalTtsAudioSkipTail: number = 0;
  @StorageProp('globalTtsAudioSkipNotice') globalTtsAudioSkipNotice: string = '';
  @StorageProp('globalTtsAudioSkipUndo') globalTtsAudioSkipUndo: string = '';
  @StorageProp('globalTtsAudioSkipNoticeSerial') @Watch('onSkipNoticeChanged') globalTtsAudioSkipNoticeSerial: number = 0;
  @StorageLink('globalTtsVoiceRevision') globalTtsVoiceRevision: number = 0;
  @StorageLink('globalTtsStatusText') globalTtsStatusText: string = '';
  @StorageLink('globalTtsBusy') globalTtsBusy: boolean = false;
  /** 朗读主人支持按原文位置重新开读时为 true：显示上一句/下一句，正文可以点句跳读。 */
  @StorageProp('globalTtsSentenceControl') globalTtsSentenceControl: boolean = false;
  @StorageProp('ttsLoudnessGain') ttsLoudnessGain: number = 0;
  @StorageProp('audioLoudnessGain') audioLoudnessGain: number = 0;
  @StorageProp('ttsLoudnessGainSupported') ttsLoudnessGainSupported: boolean = true;
  @StorageProp('audioLoudnessGainSupported') audioLoudnessGainSupported: boolean = true;
  /** 0 关闭，1 定时，2 倍速与音量增益，4 跳过片头片尾。 */
  @State optionsPanel: number = 0;
  /** 拖动增益滑条时只改显示，松手才下发；-1 表示没在拖。 */
  @State gainDraft: number = -1;
  /** 拖动倍速滑条时的显示值；-1 表示没在拖。 */
  @State speedDraft: number = -1;
  /** 拖动定时滑条时将要设的分钟数，没在拖时为 -1。 */
  @State timerDraft: number = -1;
  @State audioVoiceMenuRevision: number = 0;
  private textScroller: Scroller = new Scroller();
  private readingTextController: TextController = new TextController();
  private readingViewportHeight: number = 0;
  private textUpdateTimer: number = -1;
  /** 展开动画期间已经把当前句定位过一次：之后的尺寸变化不再跟，动画结束换完整正文时再定位。 */
  private openingTextPositioned: boolean = false;
  /** 刚换成完整正文：下一次正文尺寸回调里立即定位，不再等定时器，少一帧停在旧位置。 */
  private settleScrollPending: boolean = false;
  private settleScrollTimer: number = -1;
  /**
   * 换完整正文前当前句所在行的中心离视口顶部多远（vp）；换完按它摆，当前句在屏幕上不动。NaN 表示没有，按居中摆。
   */
  private settleAnchorY: number = NaN;
  /** 卡片里放的是完整前后文（展开停稳后），否则是当前句附近的一段。 */
  @State fullTextShown: boolean = true;
  /**
   * 换完整正文前先在看不见的地方排一遍要补到前面的那几段（截短处总在段落开头），量出高度，
   * 换正文和把滚动位置下移这么多放在同一帧，当前句不动，也不会有一帧露出别处的文字。
   */
  @State prefixMeasureText: string = '';
  private prefixMeasureStart: number = 0;
  private prefixMeasureTimer: number = -1;
  /** 三组弹入的进度：0 在起点（透明、缩小、下沉），1 在原位。 */
  @State stepInProgress: number = 1;
  @State stepInMain: number = 1;
  @State stepInActions: number = 1;
  private rootGlobalX: number = 0;
  private rootGlobalY: number = 0;
  private heroGlobalX: number = 0;
  private heroGlobalY: number = 0;
  private heroWidth: number = 0;
  private heroHeight: number = 0;
  private heroRadius: number = 0;
  @State skipNoticeVisible: boolean = false;
  /** 听书封面下面显示字幕（true）还是简介。 */
  @State subtitleTab: boolean = false;
  /** 听书简介展开成全文（此时不列“接下来”）。换书时收起。 */
  @State introExpanded: boolean = false;
  /** 简介区的宽、简介下面能放“接下来”的高，量出来决定要不要“展开”、列几集。 */
  @State introWidth: number = 0;
  @State upNextAreaHeight: number = 0;
  private skipNoticeTimer: number = -1;

  aboutToAppear(): void {
    this.fullTextShown = this.motionSettled;
    this.onSubtitleBookChanged();
    this.scrollToCurrentSentence(false);
    if (!this.stepInVisible) this.resetStepIn();
  }

  onStepInVisibleChanged(): void {
    if (!this.stepInVisible) {
      this.resetStepIn();
      return;
    }
    const ui = this.getUIContext();
    const spring = (delay: number): AnimateParam => ({
      curve: curves.interpolatingSpring(0, 1, STEP_IN_STIFFNESS, STEP_IN_DAMPING),
      delay: delay
    });
    ui.animateTo(spring(0), (): void => { this.stepInProgress = 1; });
    ui.animateTo(spring(STEP_IN_GAP_MS), (): void => { this.stepInMain = 1; });
    ui.animateTo(spring(STEP_IN_GAP_MS * 2), (): void => { this.stepInActions = 1; });
  }

  private resetStepIn(): void {
    this.getUIContext().animateTo({ duration: 0 }, (): void => {
      this.stepInProgress = 0;
      this.stepInMain = 0;
      this.stepInActions = 0;
    });
  }

  /** 面板根节点或封面的位置变了：两者都按布局位置算，宿主的缩放、平移不影响差值。 */
  private reportHeroCover(): void {
    if (this.heroWidth <= 0 || this.heroHeight <= 0) return;
    this.onHeroCoverMeasured(this.heroGlobalX - this.rootGlobalX, this.heroGlobalY - this.rootGlobalY,
      this.heroWidth, this.heroHeight, this.heroRadius);
  }

  aboutToDisappear(): void {
    if (this.textUpdateTimer >= 0) clearTimeout(this.textUpdateTimer);
    this.textUpdateTimer = -1;
    if (this.skipNoticeTimer >= 0) clearTimeout(this.skipNoticeTimer);
    this.skipNoticeTimer = -1;
    if (this.settleScrollTimer >= 0) clearTimeout(this.settleScrollTimer);
    this.settleScrollTimer = -1;
    this.clearPrefixMeasure();
  }

  onMotionSettledChanged(): void {
    if (!this.motionSettled) {
      this.clearPrefixMeasure();
      this.fullTextShown = false;
      this.openingTextPositioned = false;
      this.settleAnchorY = NaN;
      return;
    }
    // 截短过才需要重新定位：正文变长后当前句在 Scroll 里的位置变了。
    if (this.globalTtsTextBefore.length <= OPENING_TEXT_BEFORE_CHARS &&
      this.globalTtsTextAfter.length <= OPENING_TEXT_AFTER_CHARS) {
      this.fullTextShown = true;
      return;
    }
    const start = this.openingTextBeforeStart();
    if (start > 0 && this.globalTtsTextBefore.charAt(start - 1) === '\n' && this.readingViewportHeight > 0) {
      this.prefixMeasureStart = start;
      this.prefixMeasureText = this.globalTtsTextBefore.substring(0, start - 1);
      // 量不到（比如面板正被藏起）就照旧直接换。
      this.prefixMeasureTimer = setTimeout((): void => {
        this.prefixMeasureTimer = -1;
        if (this.prefixMeasureText) this.showFullText();
      }, SETTLE_SCROLL_FALLBACK_MS);
      return;
    }
    this.showFullText();
  }

  private clearPrefixMeasure(): void {
    if (this.prefixMeasureTimer >= 0) clearTimeout(this.prefixMeasureTimer);
    this.prefixMeasureTimer = -1;
    this.prefixMeasureText = '';
  }

  /** 补到前面的那几段排好了：同一帧换上完整正文并把滚动位置下移它的高度。 */
  onPrefixMeasured(height: number): void {
    if (!this.prefixMeasureText || !this.motionSettled || this.fullTextShown) return;
    if (height <= 0 || this.openingTextBeforeStart() !== this.prefixMeasureStart) {
      this.showFullText();
      return;
    }
    let offset = NaN;
    try {
      offset = this.textScroller.currentOffset().yOffset;
    } catch (_) {}
    if (!Number.isFinite(offset)) {
      this.showFullText();
      return;
    }
    this.showFullText();
    try {
      this.textScroller.scrollTo({ xOffset: 0, yOffset: offset + height, animation: false });
    } catch (_) {}
  }

  /** 换成完整前后文；换完在正文尺寸回调里按换之前当前句在屏幕上的高度摆（已经摆好时不会再动）。 */
  private showFullText(): void {
    this.clearPrefixMeasure();
    if (this.fullTextShown) return;
    // 此时还没重排，排版与滚动位置都还是截短的那份：记下当前句在屏幕上的高度，换完照着摆，免得落地后整块跳一下。
    this.settleAnchorY = this.currentLineScreenY(this.openingTextBeforeStart());
    this.fullTextShown = true;
    // 还没跑的定位是按截短正文排的，换完正文由下面的尺寸回调或兜底定时器定位。
    if (this.textUpdateTimer >= 0) clearTimeout(this.textUpdateTimer);
    this.textUpdateTimer = -1;
    this.settleScrollPending = true;
    if (this.settleScrollTimer >= 0) clearTimeout(this.settleScrollTimer);
    this.settleScrollTimer = setTimeout(() => {
      this.settleScrollTimer = -1;
      if (!this.settleScrollPending) return;
      this.settleScrollPending = false;
      this.scrollToCurrentSentence(false);
    }, SETTLE_SCROLL_FALLBACK_MS);
  }

  /**
   * 朗读卡片正文或其视口尺寸变了。视口变了（预建/展开期间音色行、角色行晚到把卡片挤矮）总要重新居中，
   * 否则展开期间按旧高度摆着，落地换完整正文时才按新高度居中，当前句会整行跳一下。
   */
  onReadingAreaChanged(viewportChanged: boolean): void {
    if (this.settleScrollPending) {
      this.settleScrollPending = false;
      this.positionCurrentSentence(false);
      return;
    }
    if (!viewportChanged && !this.motionSettled && this.openingTextPositioned) return;
    this.scrollToCurrentSentence(false);
  }

  /**
   * 展开动画期间前文从哪个字开始显示；不截短时为 0。尽量从段落开头切（往前找换行），
   * 这样切开处以后的折行和完整正文一模一样，换完整正文时只是前面多出几段。
   */
  private openingTextBeforeStart(): number {
    const text = this.globalTtsTextBefore;
    if (text.length <= OPENING_TEXT_BEFORE_CHARS) return 0;
    let start = text.length - OPENING_TEXT_BEFORE_CHARS;
    const lineBreak = text.lastIndexOf('\n', start - 1);
    if (lineBreak >= 0 && start - (lineBreak + 1) <= OPENING_TEXT_PARAGRAPH_SLACK) return lineBreak + 1;
    // 不从代理对中间切开。
    if (/[\uDC00-\uDFFF]/.test(text.charAt(start))) start++;
    return start;
  }

  /** 卡片里实际显示的前文：展开动画期间只取紧挨当前句的一段。 */
  displayTextBefore(): string {
    if (this.fullTextShown) return this.globalTtsTextBefore;
    const start = this.openingTextBeforeStart();
    return start > 0 ? this.globalTtsTextBefore.substring(start) : this.globalTtsTextBefore;
  }

  /** 卡片里实际显示的后文；前文、当前句都还没有时显示整段内容或占位字。 */
  displayTextAfter(): string {
    const text = this.globalTtsTextAfter || (!this.globalTtsTextBefore && !this.globalTtsCurrentText ?
      (this.globalTtsContent || '正在准备当前朗读内容…') : '');
    if (this.fullTextShown || text.length <= OPENING_TEXT_AFTER_CHARS) return text;
    let end = OPENING_TEXT_AFTER_CHARS;
    if (/[\uD800-\uDBFF]/.test(text.charAt(end - 1))) end--;
    return text.substring(0, end);
  }

  onSkipNoticeChanged(): void {
    if (this.skipNoticeTimer >= 0) clearTimeout(this.skipNoticeTimer);
    this.skipNoticeVisible = !!this.globalTtsAudioSkipNotice;
    this.skipNoticeTimer = setTimeout(() => {
      this.skipNoticeTimer = -1;
      this.skipNoticeVisible = false;
    }, SKIP_NOTICE_MS);
  }

  onCurrentTextChanged(): void {
    this.settleAnchorY = NaN;
    this.scrollToCurrentSentence(true);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.darkMode ? '#52000000' : '#26000000')
        .onClick(() => this.close())

      Stack({ alignContent: Alignment.TopStart }) {
        // 空 id 时解析为默认主题的面板插画，背景始终是清晰的插画而不是封面模糊。
        TtsPanelThemeBackground({ themeId: this.backgroundThemeId, darkMode: this.darkMode, useArtworkCache: true })

        Column({ space: AppSpacing.LG }) {
          this.header()

          if (this.isAudio()) {
            this.audioHero()
          } else {
            this.readingCard()
          }

          if (!this.isAudio() && this.statusText()) {
            this.statusLine()
          }

          if (this.isAudio()) {
            Column() {
              this.audioProgress()
            }
            .width('100%')
            .opacity(this.stepInProgress)
            .scale(this.stepInScale(this.stepInProgress))
            .translate({ y: this.stepInOffset(this.stepInProgress) })
          } else if (this.globalTtsProgress > 0) {
            Progress({ value: this.globalTtsProgress, total: 100, type: ProgressType.Linear })
              .width('100%')
              .height(3)
              .color(this.accentColor)
              .backgroundColor(ThemeRuntime.hairlineColor(this.darkMode))
              .opacity(this.stepInProgress)
              .scale(this.stepInScale(this.stepInProgress))
              .translate({ y: this.stepInOffset(this.stepInProgress) })
          }

          Column() {
            this.mainControls()
          }
          .width('100%')
          .opacity(this.stepInMain)
          .scale(this.stepInScale(this.stepInMain))
          .translate({ y: this.stepInOffset(this.stepInMain) })

          if (this.optionsPanel === 1) {
            this.timerOptions()
          } else if (this.optionsPanel === 2) {
            this.speedOptions()
          } else if (this.optionsPanel === 4 && this.isAudio()) {
            this.skipOptions()
          }

          Column() {
            this.secondaryActions()
          }
          .width('100%')
          .opacity(this.stepInActions)
          .scale(this.stepInScale(this.stepInActions))
          .translate({ y: this.stepInOffset(this.stepInActions) })
        }
        .width('100%')
        .height('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: this.topInset + 8, bottom: this.bottomInset + 12 })
      }
      .width('100%')
      .height('100%')
      .transition(this.hostDrivenMotion || this.sharedMotionId ? TransitionEffect.IDENTITY :
        TransitionEffect.translate({ y: 520 })
          .combine(TransitionEffect.opacity(0))
          .animation({ duration: 280, curve: Curve.Friction }))
    }
    .width('100%')
    .height('100%')
    .borderRadius(this.sharedMotionId ? 24 : 0)
    .clip(!!this.sharedMotionId)
    .geometryTransition(this.sharedMotionId)
    .transition(this.sharedMotionId ? TransitionEffect.opacity(0.99) : TransitionEffect.IDENTITY)
    .onAreaChange((_oldArea: Area, area: Area): void => {
      this.rootGlobalX = Number(area.globalPosition.x ?? 0);
      this.rootGlobalY = Number(area.globalPosition.y ?? 0);
      this.reportHeroCover();
    })
  }

  stepInScale(value: number): ScaleOptions {
    const scale = STEP_IN_SCALE + (1 - STEP_IN_SCALE) * value;
    return { x: scale, y: scale };
  }

  stepInOffset(value: number): number {
    return STEP_IN_OFFSET_Y * (1 - value);
  }

  @Builder
  header() {
    Row() {
      this.circleButton($r('sys.symbol.chevron_down'), '收起播放面板', () => this.close())
      Column({ space: AppSpacing.XXS }) {
        Text(this.hostBookName || this.globalTtsBookName || (this.isAudio() ? '听书' : '快速朗读'))
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.headerSubtitle())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
      .alignItems(HorizontalAlign.Center)
      // 在线有声书的下载放在右上角；没有时用等宽占位让标题真正居中。
      if (this.hostDownloadAvailable && this.isAudio() && !this.hostOnShelf) {
        this.circleButton($r('sys.symbol.bookshelf_badge_plus'), '加入书架', () => this.onAddToShelf())
      } else if (this.hostDownloadAvailable && this.isAudio()) {
        this.circleButton($r('sys.symbol.download'), '下载', () => this.onOpenDownload())
      } else {
        Column()
          .width(PANEL_CONTROL_SIZE)
          .height(PANEL_CONTROL_SIZE)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  circleButton(icon: Resource, label: string, action: () => void) {
    ImmersiveMaterialSurface({
      surfaceWidth: PANEL_CONTROL_SIZE,
      surfaceHeight: PANEL_CONTROL_SIZE,
      darkMode: this.darkMode,
      fallbackColor: ThemeRuntime.cardColor(this.darkMode),
      glowColor: this.accentGlowColor()
    }) {
      Stack() {
        SymbolGlyph(icon)
          .fontSize(20)
          .fontColor([this.primaryTextColor])
      }
      .width('100%')
      .height('100%')
      .accessibilityText(label)
      .onClick(() => action())
    }
  }

  /**
   * 听书：与朗读页同款的玻璃卡。上面一行是小封面、章节名、集数和“简介 | 字幕”，下面是字幕或简介；
   * 不再放居中大封面，面板顶部的主题插画不被挡住。
   */
  @Builder
  audioHero() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.MD }) {
        this.heroCover()
        Column({ space: AppSpacing.XXS }) {
          Text(this.audioChapterTitle())
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.audioChapterProgress())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.subtitleAvailable()) {
          this.subtitleTabs()
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 跳过片头片尾的提示叠在简介底部：放在简介区域里面，撤回按钮才点得到，也不挤动下面的进度条。
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.subtitleAvailable() && this.subtitleTab) {
          AudioSubtitleView({
            darkMode: this.darkMode,
            accentColor: this.accentColor,
            primaryTextColor: this.primaryTextColor,
            subTextColor: this.subTextColor
          })
        } else if (this.introExpanded) {
          Column() {
            Scroll() {
              this.introText(false)
            }
            .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
            .width('100%')
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
            this.introToggle()
          }
          .width('100%')
          .height('100%')
        } else {
          this.introWithUpNext()
        }

        if (this.skipNoticeVisible && this.globalTtsAudioSkipNotice) {
          this.skipNotice()
        }
      }
      .layoutWeight(1)
      .width('100%')
      // 内容比分到的高度多时裁掉，不压到下面的进度条。
      .clip(true)

      if (this.statusText()) {
        this.statusLine()
      }

      if (this.showAudioVoiceRow()) {
        Row() {
          this.audioVoiceSelect()
        }
        .width('100%')
      }
    }
    .layoutWeight(1)
    .width('100%')
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(this.glassCardColor())
    .border({ width: 0.5, color: this.glassCardBorderColor() })
  }

  @Builder
  introText(collapsed: boolean) {
    Text(this.introContent())
      .fontSize(AppFontSize.BODY)
      .lineHeight(INTRO_LINE_HEIGHT)
      .fontColor(this.subTextColor)
      .maxLines(collapsed ? INTRO_COLLAPSED_LINES : Number.MAX_SAFE_INTEGER)
      .textOverflow({ overflow: collapsed ? TextOverflow.Ellipsis : TextOverflow.None })
      .copyOption(CopyOptions.LocalDevice)
      .textSelectable(collapsed ? TextSelectableMode.UNSELECTABLE : TextSelectableMode.SELECTABLE_FOCUSABLE)
      .width('100%')
  }

  @Builder
  introToggle() {
    Row() {
      Text(this.introExpanded ? '收起' : '展开')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.accentColor)
        .padding({ left: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
        .onClick(() => {
          this.getUIContext().animateTo({ duration: 260, curve: Curve.Friction }, () => {
            this.introExpanded = !this.introExpanded;
          });
        })
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
  }

  /**
   * 简介收成三行（长了带“展开”），下面列接下来几集：点一下就从那集播，“全部 N 集”打开目录；
   * 最底下一行本集还剩多久。列几集按量到的剩余高度算，放不下一整行就不列。
   */
  @Builder
  introWithUpNext() {
    Column({ space: AppSpacing.SM }) {
      Column() {
        this.introText(true)
        if (this.introOverflows()) {
          this.introToggle()
        }
      }
      .width('100%')
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width);
        if (width > 0 && Math.abs(width - this.introWidth) > 0.5) this.introWidth = width;
      })

      Column() {
        if (this.upNextVisibleCount() > 0) {
          Column({ space: UP_NEXT_ROW_GAP }) {
            Row() {
              Text('接下来')
                .fontSize(AppFontSize.BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.primaryTextColor)
              Blank()
              Text(`全部 ${ReaderTtsFloatingSession.catalogCount()} ${this.chapterUnit()} ›`)
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor)
                .padding({ left: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
                .onClick(() => this.onOpenCatalog())
            }
            .width('100%')
            .height(UP_NEXT_HEADER_HEIGHT)

            ForEach(this.upNextIndexes(), (index: number) => {
              this.upNextRow(index)
            }, (index: number) => `${index}:${ReaderTtsFloatingSession.catalogTitleAt(index)}`)
          }
          .width('100%')
        }
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
      .onAreaChange((_old: Area, area: Area) => {
        const height = Number(area.height);
        if (height >= 0 && Math.abs(height - this.upNextAreaHeight) > 0.5) this.upNextAreaHeight = height;
      })

      if (this.chapterRemainingText()) {
        Text(this.chapterRemainingText())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
          .width('100%')
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  upNextRow(index: number) {
    Row({ space: AppSpacing.MD }) {
      Text(`${index + 1}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .constraintSize({ minWidth: 26 })
        .maxLines(1)
      Text(ReaderTtsFloatingSession.catalogTitleAt(index))
        .fontSize(AppFontSize.BODY)
        .fontColor(this.primaryTextColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Stack() {
        SymbolGlyph($r('sys.symbol.play_fill'))
          .fontSize(10)
          .fontColor([Color.White])
      }
      .width(22)
      .height(22)
      .borderRadius(11)
      .backgroundColor(this.playButtonColor)
    }
    .width('100%')
    .height(UP_NEXT_ROW_HEIGHT)
    .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
    .borderRadius(UP_NEXT_ROW_HEIGHT / 3)
    .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
    .accessibilityText(`播放第 ${index + 1} ${this.chapterUnit()}，${ReaderTtsFloatingSession.catalogTitleAt(index)}`)
    .onClick(() => ReaderTtsFloatingSession.selectCatalogIndex(index))
  }

  /** 听书封面下面的“简介 | 字幕”切换。选了哪个按书记住。 */
  @Builder
  subtitleTabs() {
    Row({ space: AppSpacing.XXS }) {
      this.subtitleTabItem('简介', false)
      this.subtitleTabItem('字幕', true)
    }
    .height(SUBTITLE_TABS_HEIGHT)
    .padding(3)
    .borderRadius(SUBTITLE_TABS_HEIGHT / 2)
    .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
  }

  @Builder
  subtitleTabItem(label: string, subtitle: boolean) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontWeight(this.subtitleTab === subtitle ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.subtitleTab === subtitle ? this.primaryTextColor : this.subTextColor)
      .height('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
      .borderRadius((SUBTITLE_TABS_HEIGHT - 6) / 2)
      .backgroundColor(this.subtitleTab === subtitle ? ThemeRuntime.cardColor(this.darkMode) : Color.Transparent)
      .shadow(this.subtitleTab === subtitle ?
        { radius: 4, color: this.darkMode ? '#40000000' : '#1A000000', offsetX: 0, offsetY: 1 } :
        { radius: 0, color: Color.Transparent })
      .accessibilityText(subtitle ? 'AI 字幕' : '书籍简介')
      .accessibilitySelected(this.subtitleTab === subtitle)
      .onClick(() => this.selectSubtitleTab(subtitle))
  }

  /** 朗读：当前朗读文字放在玻璃卡片里，上下文浅色，当前句高亮并自动居中。 */
  @Builder
  readingCard() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.MD }) {
        this.heroCover()
        Column({ space: AppSpacing.XXS }) {
          Text(this.hostChapterTitle || this.globalTtsChapterTitle || '正在朗读')
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.globalTtsChapterProgress || '')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.showOpenReader) {
          this.openReaderButton()
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Stack({ alignContent: Alignment.TopStart }) {
        Scroll(this.textScroller) {
          Text(undefined, { controller: this.readingTextController }) {
            Span(this.displayTextBefore())
              .fontColor(this.subTextColor)
            Span(this.globalTtsCurrentText)
              .fontColor(this.primaryTextColor)
              .fontWeight(FontWeight.Medium)
              .textBackgroundStyle({ color: ThemeRuntime.accentSurfaceColor(this.darkMode), radius: 4 })
            Span(this.displayTextAfter())
              .fontColor(this.subTextColor)
          }
          .fontSize(AppFontSize.BODY_LARGE)
          .lineHeight(28)
          .wordBreak(WordBreak.NORMAL)
          .width('100%')
          .constraintSize({ maxWidth: 840 })
          // 点某一句从那句开始读；拖动翻看由外层 Scroll 处理，不会触发点按。
          .onClick((event: ClickEvent) => this.onReadingTextTap(event))
          .onAreaChange((oldArea: Area, area: Area): void => {
            if (oldArea.width !== area.width || oldArea.height !== area.height) {
              this.onReadingAreaChanged(false);
            }
          })
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        .onAreaChange((_oldArea: Area, area: Area): void => {
          const height = Number(area.height);
          if (this.readingViewportHeight === height) return;
          const firstMeasure = this.readingViewportHeight <= 0;
          this.readingViewportHeight = height;
          if (firstMeasure) {
            this.scrollToCurrentSentence(false);
          } else {
            this.onReadingAreaChanged(true);
          }
        })

        // 换完整正文前量前面要补的那几段有多高：同样的字号、行高、宽度，看不见也不占位置。
        if (this.prefixMeasureText) {
          Scroll() {
            Text(this.prefixMeasureText)
              .fontSize(AppFontSize.BODY_LARGE)
              .lineHeight(28)
              .wordBreak(WordBreak.NORMAL)
              .width('100%')
              .constraintSize({ maxWidth: 840 })
              .onAreaChange((_oldArea: Area, area: Area): void => {
                this.onPrefixMeasured(Number(area.height));
              })
          }
          .width('100%')
          .height(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
          .visibility(Visibility.Hidden)
          .hitTestBehavior(HitTestMode.None)
        }
      }
      .layoutWeight(1)
      .width('100%')

      // MiMo sits in the same voice list as regular voices, so switching works both ways here.
      if (this.hasTtsVoices()) {
        Row() {
          this.ttsVoiceSelect()
        }
        .width('100%')
      }
      if (this.mimoEnabled || this.castVoiceEnabled) {
        Row({ space: AppSpacing.SM }) {
          Text(this.mimoReadingStatus || this.mimoCurrentRole ||
            (this.mimoMulti || this.castVoiceEnabled ? '自动识别人物' : '单音色朗读'))
            .fontSize(AppFontSize.CAPTION).fontColor(this.subTextColor).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.mimoMulti || this.castVoiceEnabled) {
            Button('这句不对？').height(30).fontSize(AppFontSize.CAPTION).fontColor(this.subTextColor)
              .backgroundColor(Color.Transparent)
              .onClick(() => router.pushUrl({ url: this.castVoiceEnabled ? 'pages/CastBookRoles' : 'pages/MimoBookRoles' }))
            Button('本书角色').height(30).fontSize(AppFontSize.CAPTION)
              .fontColor(this.primaryTextColor).backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
              .onClick(() => router.pushUrl({ url: this.castVoiceEnabled ? 'pages/CastBookRoles' : 'pages/MimoBookRoles' }))
          }
        }.width('100%').padding({ left: AppSpacing.XS })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(this.glassCardColor())
    .border({ width: 0.5, color: this.glassCardBorderColor() })
  }

  /** 朗读卡与听书卡共用的半透明底色：透出主题插画，又压得住文字。 */
  glassCardColor(): ResourceColor {
    return this.darkMode ? '#991C1C1E' : '#B3FFFFFF';
  }

  glassCardBorderColor(): ResourceColor {
    return this.darkMode ? '#26FFFFFF' : '#E6FFFFFF';
  }

  @Builder
  openReaderButton() {
    Row({ space: AppSpacing.XXS }) {
      SymbolGlyph($r('sys.symbol.book'))
        .fontSize(15)
        .fontColor([this.accentColor])
      Text('回到正文')
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.accentColor)
        .maxLines(1)
    }
    .height(32)
    .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
    .borderRadius(16)
    .backgroundColor(ThemeRuntime.accentSurfaceColor(this.darkMode))
    .alignItems(VerticalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText('回到正文')
    .onClick(() => {
      this.optionsPanel = 0;
      this.onOpenReader();
    })
  }

  /** 卡片左上角的小封面；书架开合动画按它量出的位置和尺寸飞过来。 */
  @Builder
  heroCover() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.coverBookUrl()) {
        BookCover({ bookUrl: this.coverBookUrl(), name: this.hostAudioPage ? this.hostBookName : this.globalTtsBookName,
          placeholderColor: this.accentColor, cornerRadius: HERO_COVER_RADIUS,
          onReadyCover: (cover: ResourceStr): void => { this.readyBookCover = cover; }
        })
      } else {
        Text(this.coverInitial())
          .fontSize(16)
          .fontColor(ThemeRuntime.onFillColor(this.accentColor))
      }
    }
    .width(HERO_COVER_WIDTH)
    .height(HERO_COVER_HEIGHT)
    .borderRadius(HERO_COVER_RADIUS)
    .clip(true)
    .backgroundColor(this.coverBackdropColor())
    .opacity(this.heroCoverHidden ? 0 : 1)
    .onAreaChange((_oldArea: Area, area: Area): void => {
      this.heroGlobalX = Number(area.globalPosition.x ?? 0);
      this.heroGlobalY = Number(area.globalPosition.y ?? 0);
      this.heroWidth = Number(area.width);
      this.heroHeight = Number(area.height);
      this.heroRadius = HERO_COVER_RADIUS;
      this.reportHeroCover();
    })
  }

  /**
   * 有封面时垫输入框色：透明底的封面图会透出这层，强调色太亮太抢；
   * 没有封面时显示的是首字占位，白字要配强调色底。
   */
  private coverBackdropColor(): ResourceColor {
    if (this.themeRevision < 0 || !this.coverBookUrl()) return this.accentColor;
    return ThemeRuntime.inputColor(this.darkMode);
  }

  @Builder
  statusLine() {
    Row({ space: AppSpacing.SM }) {
      if (this.isBusy()) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color(this.accentColor)
      }
      Text(this.statusText())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.isBusy() ? this.primaryTextColor : ThemeRuntime.dangerColor(this.darkMode))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.SM, bottom: AppSpacing.SM })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(ThemeRuntime.hairlineColor(this.darkMode))
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.statusText())
  }

  /** 主控制区：上一章、[后退 15 秒 / 上一句]、大号播放键、[前进 15 秒 / 下一句]、下一章。 */
  @Builder
  mainControls() {
    Row() {
      this.chapterButton(false)
      if (this.isAudio()) {
        this.seekStepButton(-1)
      } else if (this.globalTtsSentenceControl) {
        this.sentenceStepButton(-1)
      }
      Stack({ alignContent: Alignment.Center }) {
        Circle().width(68).height(68).fill(this.playButtonColor)
        if (this.isBusy()) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(ThemeRuntime.onAccentColor())
        } else {
          SymbolGlyph(this.isPaused() ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
            .id(`shared_tts_panel_playback_${this.isPaused()}`)
            .fontSize(30)
            .fontColor([ThemeRuntime.onAccentColor()])
        }
      }
      .width(68)
      .height(68)
      .borderRadius(34)
      .shadow({ radius: 16, color: this.darkMode ? '#66000000' : '#33000000', offsetX: 0, offsetY: 6 })
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
      .accessibilityText(this.isBusy() ? '正在加载' : (this.isPaused() ? '播放' : '暂停'))
      .onClick(() => {
        if (!this.isBusy()) this.onTogglePlayback();
      })
      if (this.isAudio()) {
        this.seekStepButton(1)
      } else if (this.globalTtsSentenceControl) {
        this.sentenceStepButton(1)
      }
      this.chapterButton(true)
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceEvenly)
    .alignItems(VerticalAlign.Center)
  }

  /**
   * 上一章/下一章。可用状态在 Builder 内直接读状态变量：按值传进来的参数不会随状态刷新，
   * 面板先于章节信息打开时按钮会一直停在不可用。
   */
  @Builder
  chapterButton(forward: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(forward ? $r('sys.symbol.forward_end_fill') : $r('sys.symbol.backward_end_fill'))
        .fontSize(30)
        .fontColor([this.chapterEnabled(forward) ? this.primaryTextColor : this.subTextColor])
    }
    .width(56)
    .height(56)
    .opacity(this.chapterEnabled(forward) ? 1 : 0.4)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .accessibilityText(forward ? (this.isVideo() ? '下一集' : '下一章') : (this.isVideo() ? '上一集' : '上一章'))
    .onClick(() => {
      if (!this.chapterEnabled(forward)) return;
      if (forward) {
        ReaderTtsFloatingSession.next();
      } else {
        ReaderTtsFloatingSession.previous();
      }
    })
  }

  /**
   * 前进/后退一次 15 秒。还不知道总时长（缓冲中、没点过播放）时不能用。
   * direction：-1 后退，1 前进。
   */
  @Builder
  seekStepButton(direction: number) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(direction < 0 ? $r('sys.symbol.gobackward_15') : $r('sys.symbol.goforward_15'))
        .fontSize(28)
        .fontColor([this.globalTtsAudioDurationMs > 0 ? this.primaryTextColor : this.subTextColor])
    }
    .width(48)
    .height(56)
    .opacity(this.globalTtsAudioDurationMs > 0 ? 1 : 0.4)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .accessibilityText(direction < 0 ? '后退 15 秒' : '前进 15 秒')
    .onClick(() => {
      if (this.globalTtsAudioDurationMs <= 0) return;
      ReaderTtsFloatingSession.seekAudioBy(direction * AudioSkipRange.SEEK_STEP_MS);
    })
  }

  /** 朗读的上一句/下一句：点一下按句，长按按段。direction：-1 往前，1 往后。 */
  @Builder
  sentenceStepButton(direction: number) {
    Column({ space: 1 }) {
      SymbolGlyph($r('sys.symbol.backward_fill'))
        .fontSize(22)
        .fontColor([this.primaryTextColor])
        .rotate({ angle: direction < 0 ? 0 : 180 })
      Text(direction < 0 ? '上一句' : '下一句')
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor)
        .maxLines(1)
    }
    .width(52)
    .height(56)
    .justifyContent(FlexAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .accessibilityText(direction < 0 ? '上一句，长按上一段' : '下一句，长按下一段')
    .gesture(GestureGroup(GestureMode.Exclusive,
      LongPressGesture({ repeat: false, duration: 500 })
        .onAction(() => ReaderTtsFloatingSession.stepSentence(direction, true)),
      TapGesture()
        .onAction(() => ReaderTtsFloatingSession.stepSentence(direction, false))))
  }

  /**
   * 底部一排：定时、倍速（含音量增益）、[跳过]、目录、停止。跳过只有听书有；
   * 在线有声书的下载在顶栏右边，音色统一使用内容下方的整行下拉框。
   */
  @Builder
  secondaryActions() {
    Row() {
      this.timerItem()
      this.secondaryItem(SECONDARY_SPEED)
      if (this.isVideo()) {
        this.secondaryItem(SECONDARY_WATCH)
      } else if (this.isAudio()) {
        this.secondaryItem(SECONDARY_SKIP)
      }
      this.secondaryItem(SECONDARY_CATALOG)
      this.secondaryItem(SECONDARY_STOP)
    }
    .width('100%')
    .padding({ top: AppSpacing.XS })
  }

  /**
   * 文字和高亮在 Builder 内按类型现读状态变量，剩余定时、倍速等变化后立即刷新。
   * 倍速格的面板里同时有倍速和音量增益，图标用自绘的刻度仪表：指针表示快慢，表盘四段由细到粗表示响度。
   * 线宽按系统符号（约 1.5/24）取平均，改图时要和旁边的系统图标并排对比。
   */
  @Builder
  secondaryItem(kind: string) {
    Column({ space: AppSpacing.XS }) {
      if (kind === SECONDARY_SPEED) {
        // 开着音量增益时，增益值作为小角标挂在图标右上角，文字只写倍速，免得“1.3x·+9”一串符号挤在一起。
        // 角标用 position 叠在 22vp 占位外，不改变这一格的高度。
        Stack({ alignContent: Alignment.TopStart }) {
          Image($r('app.media.ic_tts_sound_adjust'))
            .width(22)
            .height(22)
            .fillColor(this.secondaryColor(kind, true))
          if (this.gainActive()) {
            // 定位子组件的可用宽度仍受 22vp 的 Stack 限制，两位数“+12”会被挤成两行；
            // 外面套一层定宽 Row 给出足够宽度，角标单行、靠左贴着图标。
            Row() {
              Text(`+${this.gainStored()}`)
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeRuntime.onFillColor(this.accentColor))
                .fontFeature('"tnum" on')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.None })
                .height(13)
                .constraintSize({ minWidth: 13 })
                .textAlign(TextAlign.Center)
                .padding({ left: 3.5, right: 3.5 })
                .borderRadius(6.5)
                .backgroundColor(this.accentColor)
            }
            .width(32)
            .justifyContent(FlexAlign.Start)
            .position({ x: 15, y: -7 })
            .hitTestBehavior(HitTestMode.None)
          }
        }
        .width(22)
        .height(22)
      } else {
        SymbolGlyph(this.secondaryIcon(kind))
          .fontSize(22)
          .fontColor([this.secondaryColor(kind, true)])
      }
      Text(this.secondaryLabel(kind))
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.secondaryColor(kind, false))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(56)
    .justifyContent(FlexAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(kind === SECONDARY_SPEED && this.gainActive() ?
      `${this.secondaryLabel(kind)}，音量增益 ${this.gainStored()} 分贝` : this.secondaryLabel(kind))
    .onClick(() => this.onSecondaryTap(kind))
  }

  /**
   * 定时按钮：开着定时时文字是分秒倒计时，图标外圈细环按“剩余 / 总时长”变短。
   * 细环叠在图标的 22vp 占位外面，不改变这一格的高度，和同排其他按钮的文字保持对齐。
   */
  @Builder
  timerItem() {
    Column({ space: AppSpacing.XS }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.timerActive()) {
          Progress({ value: this.timerRingValue(), total: this.timerRingTotal(), type: ProgressType.Ring })
            .width(32)
            .height(32)
            .color(this.timerColor())
            .backgroundColor(ThemeRuntime.hairlineColor(this.darkMode))
            .style({ strokeWidth: 2 })
            .hitTestBehavior(HitTestMode.None)
        }
        SymbolGlyph($r('sys.symbol.timer'))
          .fontSize(this.timerActive() ? 17 : 22)
          .fontColor([this.timerActive() ? this.timerColor() : this.secondaryColor(SECONDARY_TIMER, true)])
      }
      .width(22)
      .height(22)
      Text(this.secondaryLabel(SECONDARY_TIMER))
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(this.timerActive() ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.timerActive() ? this.timerColor() : this.secondaryColor(SECONDARY_TIMER, false))
        .fontFeature('"tnum" on')
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(56)
    .justifyContent(FlexAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(this.chapterTimerActive() ? `定时，${this.secondaryLabel(SECONDARY_TIMER)}` :
      (this.timerActive() ? `定时，剩余 ${formatTimerRemaining(this.globalTtsTimerRemainingSeconds)}` : '定时'))
    .onClick(() => this.onSecondaryTap(SECONDARY_TIMER))
  }

  /**
   * 定时：标题行、中间一行、两行快捷档（上行时长、下行章节）。时长和章节只能开一种，开了一种另一种自动关掉。
   * 中间一行跟着开着的那种变：按章定时时是“− N 章 +”逐章加减，否则是 0–180 分的滑条（最左是关闭，
   * 前半段 1 分一格、后半段 5 分一格，拖动中只改显示、松手才开始计时，开着定时时滑块跟着剩余时间走）。
   * 两种中间行高度相同，切换时面板不跳。没有章节概念的播放（视频听、远程音频）不出章节那一行。
   */
  @Builder
  timerOptions() {
    Column({ space: AppSpacing.SM }) {
      if (this.chapterTimerActive()) {
        this.chapterTimerHeader()
        this.chapterTimerStepper()
      } else {
        this.minuteTimerHeader()
        this.minuteTimerSlider()
      }
      Row({ space: AppSpacing.SM }) {
        this.timerChip(0, '关闭')
        this.timerChip(15, '15分')
        this.timerChip(30, '30分')
        this.timerChip(60, '60分')
      }
      .width('100%')
      if (this.globalTtsChapterTimerSupported) {
        Row({ space: AppSpacing.SM }) {
          this.chapterTimerChip(1)
          this.chapterTimerChip(2)
          this.chapterTimerChip(3)
          this.chapterTimerChip(5)
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  /** 按章节的标题行：读完第几章后暂停、右边是还剩几章。 */
  @Builder
  chapterTimerHeader() {
    Row({ space: AppSpacing.SM }) {
      Text('定时')
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor)
      Text(this.chapterTimerEndText())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.secondaryLabel(SECONDARY_TIMER))
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.accentColor)
        .maxLines(1)
    }
    .width('100%')
  }

  /** 按章节的中间行：− 章数 + 一次加减一章，减到 0 关闭（中间行随即换回滑条）；下面一行小字说明停在哪。 */
  @Builder
  chapterTimerStepper() {
    Column() {
      Row({ space: AppSpacing.XL }) {
        this.chapterTimerStepButton(-1)
        Text(this.chapterCountLabel(this.globalTtsTimerChapters))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor)
          .fontFeature('"tnum" on')
          .textAlign(TextAlign.Center)
          .constraintSize({ minWidth: 88 })
        this.chapterTimerStepButton(1)
      }
      .width('100%')
      .height(SLEEP_TIMER_ROW_HEIGHT)
      .justifyContent(FlexAlign.Center)

      Text(`到时暂停在下一${this.chapterUnit()}开头，点继续接着听`)
        .fontSize(9)
        .fontColor(this.subTextColor)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .width('100%')
        .height(SLEEP_TIMER_TICK_HEIGHT)
    }
    .width('100%')
  }

  @Builder
  chapterTimerStepButton(direction: number) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(direction < 0 ? $r('sys.symbol.minus') : $r('sys.symbol.plus'))
        .fontSize(16)
        .fontColor([this.chapterTimerStepEnabled(direction) ? this.primaryTextColor : this.subTextColor])
    }
    .width(SLEEP_TIMER_STEP_SIZE)
    .height(SLEEP_TIMER_STEP_SIZE)
    .borderRadius(SLEEP_TIMER_STEP_SIZE / 2)
    .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
    .opacity(this.chapterTimerStepEnabled(direction) ? 1 : 0.5)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(direction < 0 ? `少一${this.chapterUnit()}` : `多一${this.chapterUnit()}`)
    .onClick(() => {
      if (!this.chapterTimerStepEnabled(direction)) return;
      this.setChapterTimer(Math.max(0, this.globalTtsTimerChapters) + direction);
    })
  }

  @Builder
  chapterTimerChip(chapters: number) {
    Text(chapters === 1 ? `本${this.chapterUnit()}` : `${chapters} ${this.chapterUnit()}`)
      .fontSize(AppFontSize.CAPTION)
      .fontWeight(this.globalTtsTimerChapters === chapters ? FontWeight.Bold : FontWeight.Regular)
      .fontColor(this.globalTtsTimerChapters === chapters ? ThemeRuntime.onFillColor(this.accentColor) : this.primaryTextColor)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(30)
      .borderRadius(ThemeRuntime.buttonRadius())
      .backgroundColor(this.globalTtsTimerChapters === chapters ? this.accentColor :
        ThemeRuntime.softFillColor(this.darkMode))
      .accessibilityText(chapters === 1 ? `读完本${this.chapterUnit()}后停止` :
        `读完 ${chapters} ${this.chapterUnit()}后停止`)
      .onClick(() => this.setChapterTimer(chapters))
  }

  /** 按时长的标题行：左边几点停止，右边剩余时间（拖动时是将要设的分钟数）。 */
  @Builder
  minuteTimerHeader() {
    Row({ space: AppSpacing.SM }) {
      Text('定时')
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor)
      Text(this.timerEndText())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .fontFeature('"tnum" on')
        .maxLines(1)
        .layoutWeight(1)
      Text(this.timerValueText())
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(this.timerValueOff() ? FontWeight.Regular : FontWeight.Bold)
        .fontColor(this.timerValueOff() ? this.subTextColor :
          (this.timerDraft < 0 && this.timerWarning() ? this.timerColor() : this.accentColor))
        .fontFeature('"tnum" on')
        .maxLines(1)
    }
    .width('100%')
  }

  /** 按时长的中间行：− 滑条 +，下面是刻度字。 */
  @Builder
  minuteTimerSlider() {
    Column() {
      Row({ space: AppSpacing.SM }) {
        this.timerStepButton(-1)
        Slider({
          value: sleepTimerMinutesToPosition(this.timerSliderMinutes()),
          min: 0,
          max: SLEEP_TIMER_SLIDER_MAX,
          step: 1
        })
          .layoutWeight(1)
          .height(SLEEP_TIMER_ROW_HEIGHT)
          .selectedColor(this.accentColor)
          .trackColor(ThemeRuntime.inputColor(this.darkMode))
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .accessibilityText('定时')
          .onChange((value: number, mode: SliderChangeMode) => {
            const minutes = sleepTimerPositionToMinutes(value);
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.timerDraft = -1;
              ReaderTtsFloatingSession.setTimer(minutes);
            } else {
              this.timerDraft = minutes;
            }
          })
        this.timerStepButton(1)
      }
      .width('100%')
      .height(SLEEP_TIMER_ROW_HEIGHT)

      // 刻度字：和上面一行同结构，两侧让出步进按钮加滑条轨道的内缩，中间这一格正好是轨道的起止，
      // 字按百分比放在里面。这一格的宽度由 layoutWeight 定下来，百分比才是相对轨道算的。
      Row({ space: AppSpacing.SM }) {
        Column().width(SLEEP_TIMER_STEP_SIZE + SLEEP_TIMER_TRACK_INSET).height(SLEEP_TIMER_TICK_HEIGHT)
        Stack({ alignContent: Alignment.TopStart }) {
          ForEach(SLEEP_TIMER_TICKS, (minutes: number) => {
            Text(minutes > 0 ? `${minutes}` : '关')
              .width(SLEEP_TIMER_TICK_WIDTH)
              .fontSize(9)
              .fontColor(this.subTextColor)
              .fontFeature('"tnum" on')
              .textAlign(TextAlign.Center)
              .position({ x: `${sleepTimerMinutesToPosition(minutes) / SLEEP_TIMER_SLIDER_MAX * 100}%` })
              .markAnchor({ x: SLEEP_TIMER_TICK_WIDTH / 2 })
          }, (minutes: number) => `${minutes}`)
        }
        .layoutWeight(1)
        .height(SLEEP_TIMER_TICK_HEIGHT)
        Column().width(SLEEP_TIMER_STEP_SIZE + SLEEP_TIMER_TRACK_INSET).height(SLEEP_TIMER_TICK_HEIGHT)
      }
      .width('100%')
      .height(SLEEP_TIMER_TICK_HEIGHT)
      .accessibilityLevel('no')
    }
    .width('100%')
  }

  /** direction：-1 少 5 分钟（不够扣就关掉），1 多 5 分钟（没开定时就开 5 分钟）。 */
  @Builder
  timerStepButton(direction: number) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(direction < 0 ? $r('sys.symbol.minus') : $r('sys.symbol.plus'))
        .fontSize(16)
        .fontColor([this.timerStepEnabled(direction) ? this.primaryTextColor : this.subTextColor])
    }
    .width(30)
    .height(30)
    .borderRadius(15)
    .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
    .opacity(this.timerStepEnabled(direction) ? 1 : 0.5)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(direction < 0 ? `定时减少 ${SLEEP_TIMER_STEP_MINUTES} 分钟` : `定时增加 ${SLEEP_TIMER_STEP_MINUTES} 分钟`)
    .onClick(() => {
      if (!this.timerStepEnabled(direction)) return;
      this.timerDraft = -1;
      ReaderTtsFloatingSession.extendTimer(direction * SLEEP_TIMER_STEP_MINUTES);
    })
  }

  /**
   * 倍速：滑条 0.05 一格，两侧按钮微调，下面是快捷档；再往下是音量增益，两者都是调声音，放在一个面板里。
   * 朗读换倍速要从当前句重新合成，拖动中只改显示、松手才下发；有声书边拖边变速。
   */
  @Builder
  speedOptions() {
    Column({ space: AppSpacing.SM }) {
      Row() {
        Text('倍速')
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor)
          .layoutWeight(1)
        Text(`${PlaybackSpeed.label(this.speedShown())}x`)
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor)
      }
      .width('100%')

      Row({ space: AppSpacing.SM }) {
        this.speedStepButton(-1)
        Slider({
          value: this.speedShown(),
          min: PlaybackSpeed.MIN,
          max: PlaybackSpeed.MAX,
          step: PlaybackSpeed.STEP
        })
          .layoutWeight(1)
          .selectedColor(this.accentColor)
          .trackColor(ThemeRuntime.inputColor(this.darkMode))
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .accessibilityText('倍速')
          .onChange((value: number, mode: SliderChangeMode) => {
            const speed = PlaybackSpeed.normalize(value);
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.speedDraft = -1;
              this.commitSpeed(speed);
            } else {
              this.speedDraft = speed;
              if (this.isAudio()) this.commitSpeed(speed);
            }
          })
        this.speedStepButton(1)
      }
      .width('100%')

      Row({ space: AppSpacing.SM }) {
        ForEach(PlaybackSpeed.PRESETS, (value: number) => {
          this.speedChip(value)
        }, (value: number) => value.toString())
      }
      .width('100%')

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.darkMode))
        .margin({ top: AppSpacing.XS, bottom: AppSpacing.XS })
      this.gainOptions()
    }
    .width('100%')
  }

  /** direction：-1 减一格，1 加一格。可用状态在这里现读，倍速变化后立即刷新。 */
  @Builder
  speedStepButton(direction: number) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(direction < 0 ? $r('sys.symbol.minus') : $r('sys.symbol.plus'))
        .fontSize(16)
        .fontColor([this.speedStepEnabled(direction) ? this.primaryTextColor : this.subTextColor])
    }
    .width(30)
    .height(30)
    .borderRadius(15)
    .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
    .opacity(this.speedStepEnabled(direction) ? 1 : 0.5)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(direction < 0 ? '降低倍速' : '提高倍速')
    .onClick(() => {
      if (!this.speedStepEnabled(direction)) return;
      this.speedDraft = -1;
      this.commitSpeed(PlaybackSpeed.normalize(this.globalTtsSpeed + direction * PlaybackSpeed.STEP));
    })
  }

  @Builder
  speedChip(value: number) {
    Text(`${PlaybackSpeed.label(value)}x`)
      .fontSize(AppFontSize.CAPTION)
      .fontWeight(PlaybackSpeed.same(this.speedShown(), value) ? FontWeight.Bold : FontWeight.Regular)
      .fontColor(PlaybackSpeed.same(this.speedShown(), value) ? ThemeRuntime.onFillColor(this.accentColor) : this.primaryTextColor)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(30)
      .borderRadius(ThemeRuntime.buttonRadius())
      .backgroundColor(PlaybackSpeed.same(this.speedShown(), value) ? this.accentColor :
        (ThemeRuntime.softFillColor(this.darkMode)))
      .accessibilityText(`倍速 ${PlaybackSpeed.label(value)}`)
      .onClick(() => {
        this.speedDraft = -1;
        this.commitSpeed(value);
      })
  }

  /** 音量增益：滑条到 24 dB，放在倍速面板下半部分；朗读和有声书各存一个值。 */
  @Builder
  gainOptions() {
    Column({ space: AppSpacing.SM }) {
      Row() {
        Text('音量增益')
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor)
          .layoutWeight(1)
        Text(this.gainSupported() ? this.gainValueText(this.gainShown()) : '不可用')
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(this.gainShown() > 0 && this.gainSupported() ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.gainShown() > 0 && this.gainSupported() ? this.accentColor : this.subTextColor)
      }
      .width('100%')

      Row({ space: AppSpacing.SM }) {
        SymbolGlyph($r('sys.symbol.speaker_wave_2'))
          .fontSize(16)
          .fontColor([this.subTextColor])
        Slider({ value: this.gainShown(), min: 0, max: PlaybackLoudnessGain.MAX_DB, step: 1 })
          .layoutWeight(1)
          .selectedColor(this.accentColor)
          .trackColor(ThemeRuntime.inputColor(this.darkMode))
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .enabled(this.gainSupported())
          .accessibilityText('音量增益')
          .onChange((value: number, mode: SliderChangeMode) => {
            const gain = Math.round(value);
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.gainDraft = -1;
              PlaybackLoudnessGain.set(this.gainKind(), gain);
            } else {
              this.gainDraft = gain;
            }
          })
        SymbolGlyph($r('sys.symbol.speaker_wave_3'))
          .fontSize(18)
          .fontColor([this.subTextColor])
      }
      .width('100%')
      .opacity(this.gainSupported() ? 1 : 0.5)

      if (this.gainHint()) {
        Text(this.gainHint())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.gainSupported() ? ThemeRuntime.warningColor(this.darkMode) : this.subTextColor)
          .width('100%')
          .maxLines(2)
      }
    }
    .width('100%')
  }

  /** 跳过片头片尾：两行用 ± 调整，“设为当前”取播放位置；只对这本书生效，规则见 AudioSkipRange。 */
  @Builder
  skipOptions() {
    Column({ space: AppSpacing.SM }) {
      Row() {
        Text('跳过片头片尾')
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor)
          .layoutWeight(1)
        Text('仅本书')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
      }
      .width('100%')

      this.skipRow(true)
      this.skipRow(false)

      Text('从章节开头播放时跳过片头；剩余不到片尾时长时直接播下一章')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .width('100%')
        .maxLines(2)
    }
    .width('100%')
  }

  @Builder
  skipRow(head: boolean) {
    Row({ space: AppSpacing.SM }) {
      Text(head ? '片头' : '片尾')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor)
        .width(32)
      Row({ space: AppSpacing.XS }) {
        this.skipStepButton(head, -1)
        Text(this.skipSeconds(head) > 0 ? AudioSkipRange.label(this.skipSeconds(head)) : '不跳过')
          .fontSize(AppFontSize.BODY)
          .fontWeight(this.skipSeconds(head) > 0 ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.skipSeconds(head) > 0 ? this.primaryTextColor : this.subTextColor)
          .fontFeature('"tnum" on')
          .textAlign(TextAlign.Center)
          .width(64)
        this.skipStepButton(head, 1)
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      Text('设为当前')
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.accentColor)
        .height(30)
        .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
        .borderRadius(15)
        .backgroundColor(ThemeRuntime.cardColor(this.darkMode))
        .opacity(this.globalTtsAudioDurationMs > 0 ? 1 : 0.5)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
        .accessibilityText(head ? '把当前位置设为片头结束' : '把当前位置设为片尾开始')
        .onClick(() => this.setSkipToCurrent(head))
    }
    .width('100%')
    .height(44)
    .padding({ left: AppSpacing.MD, right: AppSpacing.SM })
    .borderRadius(ThemeRuntime.buttonRadius())
    .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
  }

  /** direction：-1 减 5 秒，1 加 5 秒。 */
  @Builder
  skipStepButton(head: boolean, direction: number) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(direction < 0 ? $r('sys.symbol.minus') : $r('sys.symbol.plus'))
        .fontSize(16)
        .fontColor([this.skipStepEnabled(head, direction) ? this.primaryTextColor : this.subTextColor])
    }
    .width(30)
    .height(30)
    .borderRadius(15)
    .backgroundColor(ThemeRuntime.cardColor(this.darkMode))
    .opacity(this.skipStepEnabled(head, direction) ? 1 : 0.5)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(`${head ? '片头' : '片尾'}${direction < 0 ? '减少' : '增加'} ${AudioSkipRange.STEP_SECONDS} 秒`)
    .onClick(() => {
      if (!this.skipStepEnabled(head, direction)) return;
      this.changeSkip(head, this.skipSeconds(head) + direction * AudioSkipRange.STEP_SECONDS);
    })
  }

  /** 跳过后的提示：文字加可选的撤回按钮，3 秒后消失。 */
  @Builder
  skipNotice() {
    Row({ space: AppSpacing.MD }) {
      Text(this.globalTtsAudioSkipNotice)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.darkMode ? '#18191C' : '#FFFFFF')
        .maxLines(1)
      if (this.globalTtsAudioSkipUndo) {
        Text(this.globalTtsAudioSkipUndo)
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.darkMode ? '#18191C' : '#FFFFFF')
          .height(26)
          .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
          .borderRadius(13)
          .backgroundColor(this.darkMode ? '#1F000000' : '#33FFFFFF')
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
          .onClick(() => {
            this.skipNoticeVisible = false;
            ReaderTtsFloatingSession.undoAudioSkip();
          })
      }
    }
    .height(36)
    .padding({ left: AppSpacing.LG, right: this.globalTtsAudioSkipUndo ? AppSpacing.SM : AppSpacing.LG })
    .borderRadius(18)
    .backgroundColor(this.darkMode ? '#E6FFFFFF' : '#D118191C')
    .margin({ bottom: AppSpacing.SM })
    .alignItems(VerticalAlign.Center)
    .transition(TransitionEffect.opacity(0).combine(TransitionEffect.translate({ y: 6 }))
      .animation({ duration: 180, curve: Curve.EaseOut }))
  }

  /** 倒计时中档位都不高亮（剩余时间已不等于档位），没开定时时“关闭”高亮。 */
  @Builder
  timerChip(minutes: number, label: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontWeight(this.timerChipSelected(minutes) ? FontWeight.Bold : FontWeight.Regular)
      .fontColor(this.timerChipSelected(minutes) ? ThemeRuntime.onFillColor(this.accentColor) : this.primaryTextColor)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(30)
      .borderRadius(ThemeRuntime.buttonRadius())
      .backgroundColor(this.timerChipSelected(minutes) ? this.accentColor :
        (ThemeRuntime.softFillColor(this.darkMode)))
      .accessibilityText(minutes > 0 ? `定时 ${minutes} 分钟` : '关闭定时')
      .onClick(() => {
        this.timerDraft = -1;
        // 按章定时开着时“关闭”关的是章数；setTimer(>0) 自己会清掉章数。
        if (minutes <= 0 && this.chapterTimerActive()) {
          this.setChapterTimer(0);
        } else {
          ReaderTtsFloatingSession.setTimer(minutes);
        }
      })
  }

  @Builder
  ttsVoiceSelect() {
    if (deviceInfo.sdkApiVersion >= 26) {
      // The API 26 Select paints its own component surface, so the speaker mark has to
      // sit inside that surface instead of beside it, matching the shelf sort chip.
      Stack({ alignContent: Alignment.Start }) {
        this.ttsVoiceSelectControl(34, ThemeRuntime.softFillColor(this.darkMode))
        SymbolGlyph($r('sys.symbol.speaker_wave_3'))
          .fontSize(17)
          .fontColor([this.accentColor])
          .width(22)
          .margin({ left: AppSpacing.LG })
          .hitTestBehavior(HitTestMode.None)
      }
      .layoutWeight(1)
      .width('100%')
      .height(44)
    } else {
      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.speaker_wave_3'))
          .fontSize(17)
          .fontColor([this.accentColor])
          .width(24)
        this.ttsVoiceSelectControl(0, Color.Transparent)
      }
      .layoutWeight(1)
      .width('100%')
      .height(44)
      .padding({ left: AppSpacing.LG, right: AppSpacing.MD })
      .borderRadius(ThemeRuntime.mediumRadius())
      .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
      .border({ width: ThemeRuntime.glassBorderWidth('button'),
        color: ThemeRuntime.glassBorderColor(this.darkMode, 'button') })
    }
  }

  @Builder
  ttsVoiceSelectControl(leadingInset: number, surfaceColor: ResourceColor) {
    Select(this.ttsVoiceOptions())
      .id(`shared_tts_voice_${this.globalTtsVoiceRevision}_${ReaderTtsFloatingSession.ttsVoiceIndex()}`)
      .selected(ReaderTtsFloatingSession.ttsVoiceIndex())
      .value(this.globalTtsVoiceCode)
      .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
      .optionFont({ family: this.applicationFontFamily })
      .selectedOptionFont({ family: this.applicationFontFamily })
      .fontColor(this.primaryTextColor)
      // The API 26 branch fills its Stack by width; inside the legacy Row the
      // layoutWeight owns the main axis and this width is ignored, so both
      // branches can share one definition.
      .width('100%')
      .layoutWeight(1)
      .height(44)
      .padding({ left: leadingInset, right: 0 })
      .backgroundColor(surfaceColor)
      .borderRadius(ThemeRuntime.mediumRadius())
      .border({ width: 0 })
      .optionBgColor(Color.Transparent)
      .divider(null)
      .optionFontColor(this.primaryTextColor)
      .selectedOptionFontColor(this.accentColor)
      .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.darkMode))
      // API 26 以下保留这里的半透明底色与显式磨砂；API 26+ 由后面的修饰器接管：
      // 弱/均衡使用对应底色与模糊，跟随系统/强清除底色和模糊，交给系统材质绘制。
      .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.darkMode, ''))
      .menuBackgroundBlurStyle(BlurStyle.COMPONENT_THICK)
      .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel, this.darkMode, this.panelColor))
      .onSelect((index: number) => ReaderTtsFloatingSession.selectTtsVoice(index))
  }

  ttsVoiceOptions(): SelectOption[] {
    return ReaderTtsFloatingSession.ttsVoiceTitles().map((title: string): SelectOption => ({ value: title }));
  }

  @Builder
  audioVoiceSelect() {
    if (deviceInfo.sdkApiVersion >= 26) {
      // The API 26 Select paints its own component surface, so the speaker mark has to
      // sit inside that surface instead of beside it, matching the shelf sort chip.
      Stack({ alignContent: Alignment.Start }) {
        this.audioVoiceSelectControl(34, ThemeRuntime.softFillColor(this.darkMode))
        SymbolGlyph($r('sys.symbol.speaker_wave_3'))
          .fontSize(17)
          .fontColor([this.accentColor])
          .width(22)
          .margin({ left: AppSpacing.LG })
          .hitTestBehavior(HitTestMode.None)
      }
      .layoutWeight(1)
      .width('100%')
      .height(44)
    } else {
      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.speaker_wave_3'))
          .fontSize(17)
          .fontColor([this.accentColor])
          .width(24)
        this.audioVoiceSelectControl(0, Color.Transparent)
      }
      .layoutWeight(1)
      .width('100%')
      .height(44)
      .padding({ left: AppSpacing.LG, right: AppSpacing.MD })
      .borderRadius(ThemeRuntime.mediumRadius())
      .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
      .border({ width: ThemeRuntime.glassBorderWidth('button'),
        color: ThemeRuntime.glassBorderColor(this.darkMode, 'button') })
    }
  }

  @Builder
  audioVoiceSelectControl(leadingInset: number, surfaceColor: ResourceColor) {
    Select(this.audioVoiceOptions())
      .id(`shared_audio_voice_${this.globalTtsVoiceRevision}_${this.audioVoiceMenuRevision}_${this.audioVoiceSelectedIndex()}`)
      .selected(this.audioVoiceSelectedIndex())
      .value(this.hostAudioPage ? (this.hostVoiceTitles[this.hostVoiceIndex] || '默认') : this.globalTtsVoiceCode)
      .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
      .optionFont({ family: this.applicationFontFamily })
      .selectedOptionFont({ family: this.applicationFontFamily })
      .fontColor(this.primaryTextColor)
      // The API 26 branch fills its Stack by width; inside the legacy Row the
      // layoutWeight owns the main axis and this width is ignored, so both
      // branches can share one definition.
      .width('100%')
      .layoutWeight(1)
      .height(44)
      .padding({ left: leadingInset, right: 0 })
      .backgroundColor(surfaceColor)
      .borderRadius(ThemeRuntime.mediumRadius())
      .border({ width: 0 })
      .optionBgColor(Color.Transparent)
      .divider(null)
      .optionFontColor(this.primaryTextColor)
      .selectedOptionFontColor(this.accentColor)
      .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.darkMode))
      // API 26 以下保留这里的半透明底色与显式磨砂；API 26+ 由后面的修饰器接管：
      // 弱/均衡使用对应底色与模糊，跟随系统/强清除底色和模糊，交给系统材质绘制。
      .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.darkMode, ''))
      .menuBackgroundBlurStyle(BlurStyle.COMPONENT_THICK)
      .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel, this.darkMode, this.panelColor))
      .onSelect((index: number) => this.selectAudioVoiceOption(index))
  }

  audioVoiceOptions(): SelectOption[] {
    const options = this.audioVoiceTitles().map((title: string): SelectOption => ({ value: title }));
    options.push({ value: '自定义音色代码…' });
    return options;
  }

  selectAudioVoiceOption(index: number): void {
    if (index === this.audioVoiceTitles().length) {
      // 仅重设原生控件的当前值，不通过 ForEach 销毁、重建菜单节点。
      this.audioVoiceMenuRevision++;
      this.onOpenVoice();
    } else if (this.hostAudioPage) {
      this.onSelectHostVoice(index);
    } else {
      ReaderTtsFloatingSession.selectTtsVoice(index);
    }
  }

  audioVoiceTitles(): string[] {
    return this.hostAudioPage ? this.hostVoiceTitles : ReaderTtsFloatingSession.ttsVoiceTitles();
  }

  audioVoiceSelectedIndex(): number {
    return this.hostAudioPage ? this.hostVoiceIndex : ReaderTtsFloatingSession.ttsVoiceIndex();
  }

  @Builder
  audioProgress() {
    // 时间放在滑条两端，整条只占一行高度，省下的空间留给封面和字幕。
    Row({ space: AppSpacing.MD }) {
      Text(this.formatAudioDuration(this.globalTtsAudioPositionMs))
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .fontFeature('"tnum" on')
        .constraintSize({ minWidth: 34 })
        .textAlign(TextAlign.Start)
      // 还不知道总时长（缓冲中，或关了自动播放、还没点播放）时进度条留空、不能拖，左边照样显示已听到的位置。
      Slider({ value: this.globalTtsAudioDurationMs > 0 ? this.globalTtsAudioPositionMs : 0, min: 0,
        max: Math.max(1, this.globalTtsAudioDurationMs), step: 1000 })
        .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
        .layoutWeight(1)
        .height(AUDIO_PROGRESS_HEIGHT)
        .showTips(true)
        .enabled(this.globalTtsAudioDurationMs > 0)
        .attributeModifier(this.audioProgressLook())
        .onChange((value: number, mode: SliderChangeMode) => {
          this.globalTtsAudioPositionMs = value;
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            ReaderTtsFloatingSession.seekAudio(value);
          }
        })
      Text(this.globalTtsAudioDurationMs > 0 ? this.formatAudioDuration(this.globalTtsAudioDurationMs) : '--:--')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .fontFeature('"tnum" on')
        .constraintSize({ minWidth: 34 })
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  close(): void {
    this.optionsPanel = 0;
    this.onClose();
  }

  /** 听视频和听书用同一套界面：大封面、进度条、前进后退 15 秒。 */
  isAudio(): boolean {
    return this.hostAudioPage || this.globalTtsMode === 'audio' || this.globalTtsMode === 'video';
  }

  isVideo(): boolean {
    return !this.hostAudioPage && this.globalTtsMode === 'video';
  }

  audioChapterTitle(): string {
    return this.hostChapterTitle || this.globalTtsChapterTitle || '正在获取章节…';
  }

  /** 听书卡片里章节名下面的集数（“194/4523集”）。 */
  audioChapterProgress(): string {
    return this.globalTtsChapterProgress.replace(/章$/, this.chapterUnit());
  }

  /** 顶栏第二行：章节名和集数都在卡片里，这里只说在做什么，与朗读页的“正在朗读”一致。 */
  headerSubtitle(): string {
    if (!this.isAudio()) return '正在朗读';
    return this.isVideo() ? '正在听视频' : '正在听书';
  }

  /** 字幕只给有声书：听视频时没有这个页签。 */
  subtitleAvailable(): boolean {
    return this.isAudio() && !this.isVideo() && !!this.coverBookUrl();
  }

  selectSubtitleTab(subtitle: boolean): void {
    if (this.subtitleTab === subtitle) return;
    // 放进动画里切换：页签底色平滑过去，简介和字幕淡入淡出。
    this.getUIContext().animateTo({ duration: SUBTITLE_SWITCH_MS, curve: Curve.Friction }, () => {
      this.subtitleTab = subtitle;
    });
    AudioBookSettingsStore.saveSubtitleTab(getContext(this), this.coverBookUrl(), subtitle)
      .catch((error: Error) => console.warn('保存字幕页签失败:', error));
  }

  onSubtitleBookChanged(): void {
    this.subtitleTab = AudioBookSettingsStore.subtitleTab(this.coverBookUrl());
    this.introExpanded = false;
  }

  isPaused(): boolean {
    return this.hostAudioPage ? !this.hostPlaying : this.globalTtsPaused;
  }

  isBusy(): boolean {
    return this.hostAudioPage ? this.hostBusy : this.globalTtsBusy;
  }

  statusText(): string {
    return this.hostAudioPage ? this.hostStatusText : this.globalTtsStatusText;
  }

  coverSource(): ResourceStr {
    return this.coverBookUrl() ? this.readyBookCover : (this.globalTtsCover || this.hostCover);
  }

  coverBookUrl(): string {
    return this.hostAudioPage ? this.hostBookUrl : this.globalTtsBookUrl;
  }

  /** 朗读卡片里点到的字换算成面板文字里的位置，交给朗读主人找到那一句重新开读。 */
  onReadingTextTap(event: ClickEvent): void {
    if (this.isAudio() || !this.globalTtsSentenceControl || !this.globalTtsCurrentText) return;
    try {
      const ui = this.getUIContext();
      const position = this.readingTextController.getLayoutManager()
        .getGlyphPositionAtCoordinate(ui.vp2px(event.x), ui.vp2px(event.y));
      // 展开动画期间前文是截短的，换算回完整前文里的位置。
      const fullBefore = this.globalTtsTextBefore.length;
      const shownBefore = this.displayTextBefore().length;
      ReaderTtsFloatingSession.jumpToPanelText(position.position + fullBefore - shownBefore, fullBefore);
    } catch (error) {
      console.warn('朗读面板点句跳读失败:', error);
    }
  }

  /** 书源提供了多个音色，或简介里说明了音色代码时才显示音色下拉（里面有“自定义音色代码”）。 */
  showAudioVoiceRow(): boolean {
    if (this.isVideo()) return false;
    return this.globalTtsVoiceRevision >= 0 &&
      (this.audioVoiceTitles().length > 1 || /音色/.test(this.hostIntro || this.globalTtsContent || ''));
  }

  skipSeconds(head: boolean): number {
    return AudioSkipRange.normalize(head ? this.globalTtsAudioSkipHead : this.globalTtsAudioSkipTail);
  }

  skipStepEnabled(head: boolean, direction: number): boolean {
    const value = this.skipSeconds(head);
    return direction < 0 ? value > 0 : value < AudioSkipRange.MAX_SECONDS;
  }

  changeSkip(head: boolean, seconds: number): void {
    const value = AudioSkipRange.normalize(seconds);
    ReaderTtsFloatingSession.setAudioSkip(head ? value : this.skipSeconds(true), head ? this.skipSeconds(false) : value);
  }

  /** 片头取当前位置；片尾取“总时长 − 当前位置”。还不知道总时长时不处理。 */
  setSkipToCurrent(head: boolean): void {
    const duration = this.globalTtsAudioDurationMs;
    if (duration <= 0) return;
    const position = Math.max(0, Math.min(this.globalTtsAudioPositionMs, duration));
    this.changeSkip(head, (head ? position : duration - position) / 1000);
  }

  hasTtsVoices(): boolean {
    // 先读修订号登记依赖：音色列表在面板打开后才发布时，这里会跟着重新判断。
    return this.globalTtsVoiceRevision >= 0 && ReaderTtsFloatingSession.ttsVoiceTitles().length > 0;
  }

  chapterEnabled(forward: boolean): boolean {
    return forward ? this.globalTtsCanNext : this.globalTtsCanPrevious;
  }

  speedShown(): number {
    return this.speedDraft > 0 ? this.speedDraft : PlaybackSpeed.normalize(this.globalTtsSpeed);
  }

  speedStepEnabled(direction: number): boolean {
    return direction < 0 ? this.globalTtsSpeed > PlaybackSpeed.MIN + 0.001 :
      this.globalTtsSpeed < PlaybackSpeed.MAX - 0.001;
  }

  commitSpeed(value: number): void {
    if (PlaybackSpeed.same(this.globalTtsSpeed, value)) return;
    ReaderTtsFloatingSession.setSpeed(value);
  }

  gainKind(): string {
    return this.isAudio() ? PlaybackLoudnessGain.AUDIO : PlaybackLoudnessGain.TTS;
  }

  gainStored(): number {
    return this.isAudio() ? this.audioLoudnessGain : this.ttsLoudnessGain;
  }

  gainShown(): number {
    return this.gainDraft >= 0 ? this.gainDraft : this.gainStored();
  }

  gainSupported(): boolean {
    return this.isAudio() ? this.audioLoudnessGainSupported : this.ttsLoudnessGainSupported;
  }

  gainActive(): boolean {
    return this.gainSupported() && this.gainStored() > 0;
  }

  gainValueText(gain: number): string {
    return gain > 0 ? `+${gain} dB` : '关闭';
  }

  gainHint(): string {
    if (!this.gainSupported()) {
      if (this.isAudio()) {
        return PlaybackLoudnessGain.avPlayerSupported() ? '当前音频不支持音量增益' :
          '当前系统版本不支持有声书音量增益';
      }
      return '当前朗读方式不支持音量增益，可换用其他音色后再试';
    }
    return this.gainShown() > PlaybackLoudnessGain.SAFE_DB ? '增益较高，人声可能破音，建议先调大系统音量' : '';
  }

  secondaryIcon(kind: string): Resource {
    if (kind === SECONDARY_TIMER) return $r('sys.symbol.timer');
    if (kind === SECONDARY_CATALOG) return $r('sys.symbol.list_bullet');
    if (kind === SECONDARY_SKIP) return $r('sys.symbol.arrow_right_to_line');
    if (kind === SECONDARY_WATCH) return $r('sys.symbol.video');
    return $r('sys.symbol.stop_circle');
  }

  /** 有定时在走：分钟定时或按章定时。 */
  timerActive(): boolean {
    return this.minuteTimerActive() || this.chapterTimerActive();
  }

  minuteTimerActive(): boolean {
    return this.globalTtsTimerMinutes > 0 && this.globalTtsTimerRemainingSeconds > 0;
  }

  chapterTimerActive(): boolean {
    return this.globalTtsChapterTimerSupported && this.globalTtsTimerChapters > 0;
  }

  /** 有声书按“集”数，朗读按“章”数。 */
  chapterUnit(): string {
    return this.isAudio() ? '集' : '章';
  }

  introContent(): string {
    return this.globalTtsContent || this.hostIntro || '暂无书籍简介';
  }

  /** 简介按收起时的宽度排超过三行才给“展开”。 */
  introOverflows(): boolean {
    if (this.introWidth <= 0) return false;
    try {
      const size = this.getUIContext().getMeasureUtils().measureTextSize({
        textContent: this.introContent(),
        fontSize: AppFontSize.BODY,
        lineHeight: INTRO_LINE_HEIGHT,
        constraintWidth: this.introWidth
      });
      const height = this.getUIContext().px2vp(Number(size.height));
      return height > INTRO_LINE_HEIGHT * INTRO_COLLAPSED_LINES + 2;
    } catch (_) {
      return this.introContent().length > 60;
    }
  }

  /** 当前这集后面的几集（目录下标）。读章节名和目录版本，换集、换目录时跟着刷新。 */
  upNextIndexes(): number[] {
    const revision = this.globalTtsCatalogRevision;
    const title = this.hostChapterTitle || this.globalTtsChapterTitle;
    if (revision < 0 || title === undefined) return [];
    const count = this.upNextVisibleCount();
    const current = ReaderTtsFloatingSession.catalogIndex();
    const result: number[] = [];
    for (let i = 1; i <= count; i++) result.push(current + i);
    return result;
  }

  /**
   * 浮动会话的目录和进度是不是这个面板的：朗读面板跟着会话走，总是；听书页要等它自己接上会话。
   * 听书页还在加载目录、还没开播时，会话仍是别的书或插件节目的，不能拿它列“接下来”、算本集剩余。
   * 读会话开关、书地址和目录修订号，会话换主人、接上本书或发布目录时跟着重算。
   */
  upNextSessionMatchesHost(): boolean {
    if (!this.hostAudioPage) return true;
    const active = this.globalTtsActive;
    const bookUrl = this.globalTtsBookUrl;
    const revision = this.globalTtsCatalogRevision;
    if (!active || bookUrl === undefined || revision < 0 || !this.hostSessionOwnerId) return false;
    return ReaderTtsFloatingSession.currentOwnerId() === this.hostSessionOwnerId;
  }

  upNextVisibleCount(): number {
    const title = this.hostChapterTitle || this.globalTtsChapterTitle;
    if (title === undefined) return 0;
    if (!this.upNextSessionMatchesHost()) return 0;
    const total = ReaderTtsFloatingSession.catalogCount();
    const current = ReaderTtsFloatingSession.catalogIndex();
    if (total <= 0 || current < 0) return 0;
    const fits = Math.floor((this.upNextAreaHeight - UP_NEXT_HEADER_HEIGHT) / (UP_NEXT_ROW_HEIGHT + UP_NEXT_ROW_GAP));
    return Math.max(0, Math.min(UP_NEXT_MAX, fits, total - 1 - current));
  }

  /** “本集还剩 1:32:29”；时长未知时为空。 */
  chapterRemainingText(): string {
    if (!this.upNextSessionMatchesHost()) return '';
    const duration = this.globalTtsAudioDurationMs;
    if (duration <= 0) return '';
    const left = Math.max(0, duration - this.globalTtsAudioPositionMs);
    return `本${this.chapterUnit()}还剩 ${this.formatAudioDuration(left)}`;
  }

  chapterCountLabel(chapters: number): string {
    return chapters === 1 ? `本${this.chapterUnit()}` : `${chapters} ${this.chapterUnit()}`;
  }

  /** 标题行：知道目录时写“读完第 N 章后停止”，否则按还剩几章说。 */
  chapterTimerEndText(): string {
    if (!this.chapterTimerActive()) return `读完几${this.chapterUnit()}后暂停`;
    const position = ReaderTtsFloatingSession.catalogPosition();
    const last = position[0] + this.globalTtsTimerChapters;
    if (position[1] > 0 && last <= position[1]) return `读完第 ${last} ${this.chapterUnit()}后暂停`;
    return this.globalTtsTimerChapters === 1 ? `读完本${this.chapterUnit()}后暂停` :
      `再读 ${this.globalTtsTimerChapters} ${this.chapterUnit()}后暂停`;
  }

  chapterTimerStepEnabled(direction: number): boolean {
    if (direction < 0) return this.chapterTimerActive();
    return this.globalTtsTimerChapters < ReaderTtsFloatingSession.CHAPTER_TIMER_MAX;
  }

  setChapterTimer(chapters: number): void {
    const next = Math.max(0, Math.min(ReaderTtsFloatingSession.CHAPTER_TIMER_MAX, chapters));
    this.timerDraft = -1;
    ReaderTtsFloatingSession.setChapterTimer(next);
    HdsFeedback.showToast(next <= 0 ? '已关闭定时' : (next === 1 ? `读完本${this.chapterUnit()}后暂停` :
      `读完 ${next} ${this.chapterUnit()}后暂停`));
  }

  /** 定时按钮外圈细环：分钟定时按剩余秒数，按章定时按剩余章数。 */
  timerRingValue(): number {
    return this.chapterTimerActive() ? this.globalTtsTimerChapters : this.timerRemainingShown();
  }

  timerRingTotal(): number {
    return this.chapterTimerActive() ?
      Math.max(1, this.globalTtsTimerChaptersTotal, this.globalTtsTimerChapters) : this.timerTotalSeconds();
  }

  timerWarning(): boolean {
    return this.minuteTimerActive() && this.globalTtsTimerRemainingSeconds <= TIMER_WARN_SECONDS;
  }

  timerColor(): ResourceColor {
    return this.timerWarning() ? ThemeRuntime.dangerColor(this.darkMode) : this.accentColor;
  }

  /** 恢复的定时可能只知道剩余秒数，总时长取两者较大值，细环不会超过一圈。 */
  timerTotalSeconds(): number {
    return Math.max(1, this.globalTtsTimerMinutes * 60, this.globalTtsTimerRemainingSeconds);
  }

  timerRemainingShown(): number {
    return Math.min(this.timerTotalSeconds(), Math.max(0, this.globalTtsTimerRemainingSeconds));
  }

  timerEndClock(): string {
    return this.clockAfterSeconds(this.globalTtsTimerRemainingSeconds);
  }

  clockAfterSeconds(seconds: number): string {
    const end = new Date(Date.now() + seconds * 1000);
    const hours = end.getHours();
    const minutes = end.getMinutes();
    return `${hours < 10 ? '0' : ''}${hours}:${minutes < 10 ? '0' : ''}${minutes}`;
  }

  timerChipSelected(minutes: number): boolean {
    return minutes === 0 && !this.minuteTimerActive() && !this.chapterTimerActive() && this.timerDraft < 0;
  }

  /** 滑块所在的分钟数：拖动中是草稿，开着定时是剩余分钟（向上取整），否则 0。 */
  timerSliderMinutes(): number {
    if (this.timerDraft >= 0) return this.timerDraft;
    return this.minuteTimerActive() ? Math.ceil(this.globalTtsTimerRemainingSeconds / 60) : 0;
  }

  timerValueOff(): boolean {
    return this.timerDraft >= 0 ? this.timerDraft <= 0 : !this.minuteTimerActive();
  }

  timerValueText(): string {
    if (this.timerDraft >= 0) return this.timerDraft > 0 ? `${this.timerDraft} 分` : '关闭';
    return this.minuteTimerActive() ? `剩余 ${formatTimerRemaining(this.globalTtsTimerRemainingSeconds)}` : '关闭';
  }

  timerEndText(): string {
    if (this.timerDraft > 0) return `${this.clockAfterSeconds(this.timerDraft * 60)} 停止`;
    if (this.timerDraft < 0 && this.minuteTimerActive()) return `${this.timerEndClock()} 停止`;
    return '';
  }

  timerStepEnabled(direction: number): boolean {
    if (direction < 0) return this.minuteTimerActive();
    return !this.minuteTimerActive() || this.globalTtsTimerRemainingSeconds < SLEEP_TIMER_MAX_MINUTES * 60;
  }

  secondaryLabel(kind: string): string {
    if (kind === SECONDARY_TIMER) {
      if (this.chapterTimerActive()) {
        return this.globalTtsTimerChapters === 1 ? `本${this.chapterUnit()}后停` :
          `还剩 ${this.globalTtsTimerChapters} ${this.chapterUnit()}`;
      }
      return this.minuteTimerActive() ? formatTimerRemaining(this.globalTtsTimerRemainingSeconds) : '定时';
    }
    if (kind === SECONDARY_SPEED) {
      return `${PlaybackSpeed.label(this.globalTtsSpeed)}x`;
    }
    if (kind === SECONDARY_SKIP) {
      if (this.skipSeconds(true) > 0) return `片头${AudioSkipRange.label(this.skipSeconds(true))}`;
      if (this.skipSeconds(false) > 0) return `片尾${AudioSkipRange.label(this.skipSeconds(false))}`;
      return '跳过';
    }
    if (kind === SECONDARY_CATALOG) return this.isVideo() ? '选集' : '目录';
    if (kind === SECONDARY_WATCH) return '看画面';
    return '停止';
  }

  secondaryColor(kind: string, icon: boolean): ResourceColor {
    if (kind === SECONDARY_STOP) return ThemeRuntime.dangerColor(this.darkMode);
    let active = false;
    if (kind === SECONDARY_TIMER) {
      active = this.globalTtsTimerMinutes > 0 || this.chapterTimerActive() || this.optionsPanel === 1;
    } else if (kind === SECONDARY_SPEED) {
      active = Math.abs(this.globalTtsSpeed - 1) > 0.01 || this.gainActive() || this.optionsPanel === 2;
    } else if (kind === SECONDARY_SKIP) {
      active = this.skipSeconds(true) > 0 || this.skipSeconds(false) > 0 || this.optionsPanel === 4;
    }
    if (active) return this.accentColor;
    return icon ? this.primaryTextColor : this.subTextColor;
  }

  onSecondaryTap(kind: string): void {
    if (kind === SECONDARY_TIMER) {
      this.timerDraft = -1;
      this.optionsPanel = this.optionsPanel === 1 ? 0 : 1;
    } else if (kind === SECONDARY_SPEED) {
      this.speedDraft = -1;
      this.gainDraft = -1;
      this.optionsPanel = this.optionsPanel === 2 ? 0 : 2;
    } else if (kind === SECONDARY_SKIP) {
      this.optionsPanel = this.optionsPanel === 4 ? 0 : 4;
    } else if (kind === SECONDARY_CATALOG) {
      this.onOpenCatalog();
    } else if (kind === SECONDARY_WATCH) {
      this.close();
      ReaderTtsFloatingSession.watchVideo();
    } else {
      this.close();
      ReaderTtsFloatingSession.stop();
    }
  }

  coverInitial(): string {
    const name = this.hostBookName || this.globalTtsBookName;
    return name ? name.substring(0, 1) : '书';
  }

  accentGlowColor(): string {
    return `#40${ThemeRuntime.accentColor(this.darkMode).substring(1)}`;
  }

  scrollToCurrentSentence(smooth: boolean): void {
    if (this.textUpdateTimer >= 0) clearTimeout(this.textUpdateTimer);
    this.textUpdateTimer = setTimeout(() => {
      this.textUpdateTimer = -1;
      this.positionCurrentSentence(smooth);
    }, 0);
  }

  /**
   * 当前句第一个字所在行的中心在正文里的纵坐标（vp），按眼下的排版算；找不到为 NaN。
   * 各行起点递增，按二分查找定位那一行，长段落也只取十几行的度量。
   */
  private currentLineCenter(shownBeforeLength: number): number {
    if (!this.globalTtsCurrentText) return NaN;
    try {
      const manager = this.readingTextController.getLayoutManager();
      const firstSpokenCharacter = this.globalTtsCurrentText.search(/\S/);
      const focusOffset = shownBeforeLength + Math.max(0, firstSpokenCharacter);
      let low = 0;
      let high = manager.getLineCount() - 1;
      while (low <= high) {
        const middle = (low + high) >> 1;
        const line = manager.getLineMetrics(middle);
        if (focusOffset < line.startIndex) {
          high = middle - 1;
        } else if (focusOffset >= line.endIndex) {
          low = middle + 1;
        } else {
          return this.getUIContext().px2vp(line.baseline - line.ascent + line.height / 2);
        }
      }
    } catch (_) {}
    return NaN;
  }

  /** 当前句所在行的中心离视口顶部多远（vp）；beforeStart 是排版里前文从哪个字开始。 */
  private currentLineScreenY(beforeStart: number): number {
    const center = this.currentLineCenter(this.globalTtsTextBefore.length - beforeStart);
    if (!Number.isFinite(center)) return NaN;
    try {
      return center - this.textScroller.currentOffset().yOffset;
    } catch (_) {
      return NaN;
    }
  }

  /** 把当前句所在行滚到卡片中间；刚换完整正文时摆回换之前它在屏幕上的高度。 */
  positionCurrentSentence(smooth: boolean): void {
    if (this.isAudio() || !this.globalTtsCurrentText || this.readingViewportHeight <= 0) return;
    const lineCenter = this.currentLineCenter(this.displayTextBefore().length);
    if (!Number.isFinite(lineCenter)) return;
    const anchorY = this.motionSettled && Number.isFinite(this.settleAnchorY) &&
      this.settleAnchorY >= 0 && this.settleAnchorY <= this.readingViewportHeight ?
      this.settleAnchorY : this.readingViewportHeight / 2;
    this.settleAnchorY = NaN;
    try {
      this.textScroller.scrollTo({
        xOffset: 0,
        yOffset: Math.max(0, lineCenter - anchorY),
        animation: smooth ? { duration: 180, curve: Curve.EaseOut } : false
      });
    } catch (_) {
      return;
    }
    if (!this.motionSettled) this.openingTextPositioned = true;
  }

  /** 有声书播放进度用主题进度条的颜色与滑块图（不铺轨道图）。 */
  private audioProgressLook(): ProgressSliderModifier {
    const defaults = new ProgressSliderDefaults();
    defaults.trackColor = ThemeRuntime.inputColor(this.darkMode);
    defaults.selectedColor = this.accentColor;
    return ThemeProgressBar.slider(2, this.darkMode, defaults, this.themeRevision);
  }

  formatAudioDuration(valueMs: number): string {
    const totalSeconds = Math.max(0, Math.floor((valueMs || 0) / 1000));
    const hours = Math.floor(totalSeconds / 3600);
    const minutes = Math.floor((totalSeconds % 3600) / 60);
    const seconds = totalSeconds % 60;
    const mm = minutes.toString().padStart(2, '0');
    const ss = seconds.toString().padStart(2, '0');
    return hours > 0 ? `${hours}:${mm}:${ss}` : `${minutes}:${ss}`;
  }
}
