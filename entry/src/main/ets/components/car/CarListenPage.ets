import { ReaderTtsFloatingSession } from '../../utils/ReaderTtsFloatingSession';
import { ImmersiveMaterialRuntime } from '../../utils/ImmersiveMaterialRuntime';
import { AudioSkipRange } from '../../utils/AudioSkipRange';
import { PlaybackSpeed } from '../../utils/PlaybackSpeed';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { PopupMenuAction } from '../common/PopupMenuAction';

/**
 * 车机听书页：整屏的播放页，按钮按开车时伸手点的大小画（按 1280×720vp 设计，uiScale 缩放）。
 * 左边大封面，右边书名、正在读的句子、进度、五个大按钮和倍速/定时/音色/目录。
 * 只读写 ReaderTtsFloatingSession 发布的全局朗读状态，朗读本身仍由阅读页或听书页驱动；
 * 目录用首页现成的朗读目录半模态（onOpenCatalog）。
 */
@Component
export struct CarListenPage {
  static readonly TIMER_MINUTES: number[] = [15, 30, 60, 90];
  @Prop uiScale: number = 1;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageProp('globalTtsPaused') ttsPaused: boolean = false;
  @StorageProp('globalTtsBusy') ttsBusy: boolean = false;
  @StorageProp('globalTtsStatusText') ttsStatusText: string = '';
  @StorageProp('globalTtsBookName') ttsBookName: string = '';
  @StorageProp('globalTtsCover') ttsCover: ResourceStr = '';
  @StorageProp('globalTtsChapterTitle') ttsChapterTitle: string = '';
  @StorageProp('globalTtsTextBefore') ttsTextBefore: string = '';
  @StorageProp('globalTtsCurrentText') ttsCurrentText: string = '';
  @StorageProp('globalTtsTextAfter') ttsTextAfter: string = '';
  @StorageProp('globalTtsMode') ttsMode: string = '';
  @StorageProp('globalTtsProgress') ttsProgress: number = 0;
  @StorageProp('globalTtsChapterPercent') ttsChapterPercent: number = -1;
  @StorageProp('globalTtsChapterProgress') ttsChapterProgress: string = '';
  @StorageProp('globalTtsCanPrevious') ttsCanPrevious: boolean = false;
  @StorageProp('globalTtsCanNext') ttsCanNext: boolean = false;
  @StorageProp('globalTtsSpeed') ttsSpeed: number = 1;
  @StorageProp('globalTtsTimerMinutes') ttsTimerMinutes: number = 0;
  @StorageProp('globalTtsTimerRemainingSeconds') ttsTimerRemainingSeconds: number = 0;
  @StorageProp('globalTtsAudioPositionMs') ttsAudioPositionMs: number = 0;
  @StorageProp('globalTtsAudioDurationMs') ttsAudioDurationMs: number = 0;
  @StorageProp('globalTtsVoiceCode') ttsVoiceLabel: string = '';
  @StorageProp('globalTtsVoiceRevision') ttsVoiceRevision: number = 0;
  @State showTimerMenu: boolean = false;
  @State showVoiceMenu: boolean = false;
  /** 拖进度条时的预览位置（毫秒），-1 表示没在拖。 */
  @State seekPreviewMs: number = -1;
  @State progressWidth: number = 0;
  onClose: () => void = () => {};
  onOpenCatalog: () => void = () => {};

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeRuntime.pageColor(this.appDarkMode))
      // 封面放大模糊后铺一层淡色，页面跟着书换颜色。
      if (this.ttsCover) {
        Image(this.ttsCover)
          .width('60%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .blur(120 * this.uiScale)
          .opacity(this.appDarkMode ? 0.22 : 0.28)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
          .position({ x: 0, y: 0 })
      }
      Column() {
        this.header()
        Row({ space: 69 * this.uiScale }) {
          this.cover()
          this.detailColumn()
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 27 * this.uiScale })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .padding({
        top: this.topInset + 24 * this.uiScale,
        bottom: this.bottomInset + 30 * this.uiScale,
        left: 53 * this.uiScale,
        right: 53 * this.uiScale
      })
    }
    .width('100%')
    .height('100%')
    .clip(true)
  }

  @Builder
  header() {
    Row({ space: 13 * this.uiScale }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(27 * this.uiScale)
          .fontColor([this.primaryTextColor()])
      }
      .width(64 * this.uiScale)
      .height(64 * this.uiScale)
      .borderRadius(32 * this.uiScale)
      .backgroundColor(this.glassColor())
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityText('收起')
      .onClick(() => this.onClose())
      Text(this.ttsPaused ? '已暂停' : (this.isAudio() ? '正在播放' : '正在朗读'))
        .fontSize(19 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .margin({ left: 5 * this.uiScale })
      Blank()
      if (this.ttsBusy && this.ttsStatusText) {
        Row({ space: 8 * this.uiScale }) {
          LoadingProgress()
            .width(20 * this.uiScale)
            .height(20 * this.uiScale)
            .color(this.subTextColor())
          Text(this.ttsStatusText)
            .fontSize(15 * this.uiScale)
            .fontColor(this.subTextColor())
            .maxLines(1)
        }
      }
    }
    .width('100%')
    .height(64 * this.uiScale)
  }

  @Builder
  cover() {
    Stack() {
      if (this.ttsCover) {
        Image(this.ttsCover)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
      } else {
        Text(this.ttsBookName.substring(0, 1) || '书')
          .fontSize(96 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
      }
    }
    .width(this.coverWidth())
    .height(this.coverWidth() * 4 / 3)
    .borderRadius(15 * this.uiScale)
    .backgroundColor(this.accentColor())
    .clip(true)
    .shadow({ radius: 46 * this.uiScale, color: '#4D46221E', offsetY: 26 * this.uiScale })
    .accessibilityText(`${this.ttsBookName}封面`)
  }

  @Builder
  detailColumn() {
    Column() {
      Text(this.ttsBookName || '正在朗读')
        .fontSize(40 * this.uiScale)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.ttsChapterTitle)
        .fontSize(21 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 9 * this.uiScale })
      if (!this.isAudio() && this.ttsCurrentText.trim()) {
        this.sentenceBox()
      }
      this.progressBlock()
      this.controls()
      this.chips()
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  /** 上一句淡色一行，正在读的句子放大并垫一道主题色底，后面接着显示下文。 */
  @Builder
  sentenceBox() {
    Column() {
      if (this.previousSentence()) {
        Text(this.previousSentence())
          .fontSize(19 * this.uiScale)
          .lineHeight(30 * this.uiScale)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ bottom: 9 * this.uiScale })
      }
      Text() {
        Span(this.ttsCurrentText.trim())
          .fontColor(this.primaryTextColor())
          .fontWeight(FontWeight.Medium)
          .textBackgroundStyle({ color: this.highlightColor(), radius: 4 * this.uiScale })
        Span(this.ttsTextAfter ? this.ttsTextAfter.substring(0, 80) : '')
          .fontColor(this.subTextColor())
      }
      .fontSize(27 * this.uiScale)
      .lineHeight(42 * this.uiScale)
      .maxLines(2)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
    }
    .width('100%')
    .padding({ left: 24 * this.uiScale, right: 24 * this.uiScale, top: 18 * this.uiScale, bottom: 18 * this.uiScale })
    .borderRadius(21 * this.uiScale)
    .backgroundColor(this.glassColor())
    .margin({ top: 24 * this.uiScale })
  }

  @Builder
  progressBlock() {
    Column() {
      Stack({ alignContent: Alignment.Start }) {
        Column()
          .width('100%')
          .height(8 * this.uiScale)
          .borderRadius(4 * this.uiScale)
          .backgroundColor(this.trackColor())
        Column()
          .width(`${this.progressPercent()}%`)
          .height(8 * this.uiScale)
          .borderRadius(4 * this.uiScale)
          .backgroundColor(this.accentColor())
        Column()
          .width(21 * this.uiScale)
          .height(21 * this.uiScale)
          .borderRadius(11 * this.uiScale)
          .backgroundColor('#FFFFFF')
          .shadow({ radius: 7 * this.uiScale, color: '#59283446', offsetY: 3 * this.uiScale })
          .position({ x: this.progressWidth * this.progressPercent() / 100 - 10.5 * this.uiScale })
      }
      .width('100%')
      // 有声书可以拖动定位，热区比进度条高很多；朗读只显示进度。
      .height(36 * this.uiScale)
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width);
        if (Number.isFinite(width) && Math.abs(width - this.progressWidth) > 0.5) this.progressWidth = width;
      })
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 1 })
        .onActionStart((event: GestureEvent) => this.previewSeek(event))
        .onActionUpdate((event: GestureEvent) => this.previewSeek(event))
        .onActionEnd(() => this.commitSeek())
        .onActionCancel(() => {
          this.seekPreviewMs = -1;
        }))
      .accessibilityText(this.progressLeftText())
      Row() {
        Text(this.progressLeftText())
          .fontSize(15 * this.uiScale)
          .fontColor(this.subTextColor())
        Blank()
        Text(this.progressRightText())
          .fontSize(15 * this.uiScale)
          .fontColor(this.subTextColor())
          .maxLines(1)
      }
      .width('100%')
      .margin({ top: 2 * this.uiScale })
    }
    .width('100%')
    .margin({ top: 20 * this.uiScale })
  }

  @Builder
  controls() {
    Row() {
      this.roundButton($r('sys.symbol.backward_end_fill'), () => this.isVideo() ? '上一集' : '上一章', 31,
        () => this.ttsCanPrevious, () => ReaderTtsFloatingSession.previous())
      if (this.isAudio()) {
        this.roundButton($r('sys.symbol.gobackward_15'), () => '后退 15 秒', 35, () => this.ttsAudioDurationMs > 0,
          () => ReaderTtsFloatingSession.seekAudioBy(-AudioSkipRange.SEEK_STEP_MS))
      } else {
        this.sentenceButton(-1)
      }
      Stack() {
        SymbolGlyph(this.ttsPaused ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
          .fontSize(48 * this.uiScale)
          .fontColor([ThemeRuntime.onFillColor(this.accentColor())])
      }
      .width(117 * this.uiScale)
      .height(117 * this.uiScale)
      .borderRadius(59 * this.uiScale)
      .backgroundColor(this.accentColor())
      .shadow({ radius: 30 * this.uiScale, color: '#662E5A88', offsetY: 16 * this.uiScale })
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
      .accessibilityText(this.ttsPaused ? '播放' : '暂停')
      .onClick(() => ReaderTtsFloatingSession.toggle())
      if (this.isAudio()) {
        this.roundButton($r('sys.symbol.goforward_15'), () => '前进 15 秒', 35, () => this.ttsAudioDurationMs > 0,
          () => ReaderTtsFloatingSession.seekAudioBy(AudioSkipRange.SEEK_STEP_MS))
      } else {
        this.sentenceButton(1)
      }
      this.roundButton($r('sys.symbol.forward_end_fill'), () => this.isVideo() ? '下一集' : '下一章', 31,
        () => this.ttsCanNext, () => ReaderTtsFloatingSession.next())
    }
    .width('100%')
    .padding({ left: 8 * this.uiScale, right: 8 * this.uiScale })
    .justifyContent(FlexAlign.SpaceBetween)
    .margin({ top: 20 * this.uiScale })
  }

  @Builder
  roundButton(icon: Resource, label: () => string, iconSize: number, enabled: () => boolean,
    action: () => void) {
    Stack() {
      SymbolGlyph(icon)
        .fontSize(iconSize * this.uiScale)
        .fontColor([this.primaryTextColor()])
    }
    .width(80 * this.uiScale)
    .height(80 * this.uiScale)
    .borderRadius(40 * this.uiScale)
    .backgroundColor(this.glassColor())
    .shadow({ radius: 17 * this.uiScale, color: '#26283446', offsetY: 8 * this.uiScale })
    .opacity(enabled() ? 1 : 0.4)
    .enabled(enabled())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(label())
    .onClick(action)
  }

  /** 点一下按句，长按按段，和播放面板一致。 */
  @Builder
  sentenceButton(direction: number) {
    Column({ space: 2 * this.uiScale }) {
      SymbolGlyph($r('sys.symbol.backward_fill'))
        .fontSize(27 * this.uiScale)
        .fontColor([this.primaryTextColor()])
        .rotate({ angle: direction < 0 ? 0 : 180 })
      Text(direction < 0 ? '上一句' : '下一句')
        .fontSize(12 * this.uiScale)
        .fontColor(this.subTextColor())
        .maxLines(1)
    }
    .width(80 * this.uiScale)
    .height(80 * this.uiScale)
    .borderRadius(40 * this.uiScale)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.glassColor())
    .shadow({ radius: 17 * this.uiScale, color: '#26283446', offsetY: 8 * this.uiScale })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(direction < 0 ? '上一句，长按上一段' : '下一句，长按下一段')
    .gesture(GestureGroup(GestureMode.Exclusive,
      LongPressGesture({ repeat: false, duration: 500 })
        .onAction(() => ReaderTtsFloatingSession.stepSentence(direction, true)),
      TapGesture()
        .onAction(() => ReaderTtsFloatingSession.stepSentence(direction, false))))
  }

  @Builder
  chips() {
    Row({ space: 12 * this.uiScale }) {
      Row({ space: 8 * this.uiScale }) {
        Text(`${PlaybackSpeed.label(this.ttsSpeed || 1)}×`)
          .fontSize(17 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Text('倍速')
          .fontSize(16 * this.uiScale)
          .fontColor(this.subTextColor())
      }
      .listenChip(this.uiScale, this.glassColor())
      .accessibilityText(`倍速 ${PlaybackSpeed.label(this.ttsSpeed || 1)}，点按切换`)
      .onClick(() => ReaderTtsFloatingSession.setSpeed(PlaybackSpeed.nextPreset(this.ttsSpeed || 1)))

      Row({ space: 8 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.timer'))
          .fontSize(21 * this.uiScale)
          .fontColor([this.ttsTimerMinutes > 0 ? this.accentColor() : this.primaryTextColor()])
        Text(this.ttsTimerMinutes > 0 ? `${this.timerRemainingMinutes()} 分钟后停` : '定时')
          .fontSize(16 * this.uiScale)
          .fontColor(this.ttsTimerMinutes > 0 ? this.accentColor() : this.primaryTextColor())
          .maxLines(1)
      }
      .listenChip(this.uiScale, this.glassColor())
      .accessibilityText(this.ttsTimerMinutes > 0 ? `定时关闭，剩 ${this.timerRemainingMinutes()} 分钟` : '定时关闭')
      .bindPopup(this.showTimerMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
        this.timerMenu()
      }, Placement.Top, this.appDarkMode, this.accentColor(), () => {
        this.showTimerMenu = false;
      }))
      .onClick(() => {
        this.showTimerMenu = !this.showTimerMenu;
      })

      if (this.showVoiceChip()) {
        Row({ space: 8 * this.uiScale }) {
          SymbolGlyph($r('sys.symbol.earphone'))
            .fontSize(21 * this.uiScale)
            .fontColor([this.primaryTextColor()])
          Text(this.ttsVoiceLabel || '音色')
            .fontSize(16 * this.uiScale)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 120 * this.uiScale })
        }
        .listenChip(this.uiScale, this.glassColor())
        .accessibilityText(`音色 ${this.ttsVoiceLabel}`)
        .bindPopup(this.showVoiceMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel,
          (): void => {
            this.voiceMenu()
          }, Placement.Top, this.appDarkMode, this.accentColor(), () => {
          this.showVoiceMenu = false;
        }))
        .onClick(() => {
          this.showVoiceMenu = !this.showVoiceMenu;
        })
      }

      Row({ space: 8 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.list_bullet'))
          .fontSize(21 * this.uiScale)
          .fontColor([this.primaryTextColor()])
        Text(this.isVideo() ? '选集' : '目录')
          .fontSize(16 * this.uiScale)
          .fontColor(this.primaryTextColor())
      }
      .listenChip(this.uiScale, this.glassColor())
      .accessibilityText(this.isVideo() ? '选集' : '目录')
      .onClick(() => this.onOpenCatalog())
    }
    .width('100%')
    .margin({ top: 24 * this.uiScale })
  }

  @Builder
  timerMenu() {
    Column({ space: 4 }) {
      ForEach(CarListenPage.TIMER_MINUTES, (minutes: number) => {
        PopupMenuAction($r('sys.symbol.timer'), `${minutes} 分钟后停止`,
          this.ttsTimerMinutes === minutes ? this.accentColor() : this.primaryTextColor(), () => {
            this.showTimerMenu = false;
            ReaderTtsFloatingSession.setTimer(minutes);
          })
      }, (minutes: number) => `${minutes}`)
      if (this.ttsTimerMinutes > 0) {
        PopupMenuAction($r('sys.symbol.xmark'), '关闭定时', this.primaryTextColor(), () => {
          this.showTimerMenu = false;
          ReaderTtsFloatingSession.setTimer(0);
        })
      }
    }
    .width(220)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  voiceMenu() {
    Scroll() {
      Column({ space: 4 }) {
        ForEach(this.voiceTitles(), (title: string, index: number) => {
          PopupMenuAction(index === this.voiceIndex() ? $r('sys.symbol.checkmark') : undefined, title,
            index === this.voiceIndex() ? this.accentColor() : this.primaryTextColor(), () => {
              this.showVoiceMenu = false;
              ReaderTtsFloatingSession.selectTtsVoice(index);
            })
        }, (title: string, index: number) => `${index}:${title}`)
      }
      .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    }
    .width(260)
    .constraintSize({ maxHeight: 360 })
    .scrollBar(BarState.Off)
  }

  // ───────────────────────── 数据 ─────────────────────────

  isAudio(): boolean {
    return this.ttsMode === 'audio' || this.ttsMode === 'video';
  }

  isVideo(): boolean {
    return this.ttsMode === 'video';
  }

  canSeek(): boolean {
    return this.isAudio() && this.ttsAudioDurationMs > 0;
  }

  previousSentence(): string {
    const text = (this.ttsTextBefore || '').trim();
    if (!text) return '';
    // 上文可能是整段，只留最后一句：从倒数第二个句末标点之后截。
    let cut = -1;
    for (let i = text.length - 2; i >= 0; i--) {
      if ('。！？!?…'.indexOf(text.charAt(i)) >= 0) {
        cut = i;
        break;
      }
    }
    return text.substring(cut + 1).trim().slice(-60);
  }

  progressPercent(): number {
    if (this.isAudio() && this.ttsAudioDurationMs > 0) {
      const position = this.seekPreviewMs >= 0 ? this.seekPreviewMs : this.ttsAudioPositionMs;
      return Math.max(0, Math.min(100, position * 100 / this.ttsAudioDurationMs));
    }
    const value = this.ttsChapterPercent >= 0 ? this.ttsChapterPercent : this.ttsProgress;
    return Math.max(0, Math.min(100, value || 0));
  }

  progressLeftText(): string {
    if (this.isAudio() && this.ttsAudioDurationMs > 0) {
      return this.formatTime(this.seekPreviewMs >= 0 ? this.seekPreviewMs : this.ttsAudioPositionMs);
    }
    const percent = Math.round(this.progressPercent());
    return this.ttsChapterPercent >= 0 ? `本章 ${percent}%` : `${percent}%`;
  }

  progressRightText(): string {
    if (this.isAudio() && this.ttsAudioDurationMs > 0) return this.formatTime(this.ttsAudioDurationMs);
    return this.ttsChapterProgress;
  }

  formatTime(ms: number): string {
    const total = Math.max(0, Math.floor(ms / 1000));
    const hours = Math.floor(total / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const seconds = total % 60;
    const mm = hours > 0 ? `${minutes}`.padStart(2, '0') : `${minutes}`;
    const tail = `${mm}:${`${seconds}`.padStart(2, '0')}`;
    return hours > 0 ? `${hours}:${tail}` : tail;
  }

  previewSeek(event: GestureEvent): void {
    if (!this.canSeek() || this.progressWidth <= 0) return;
    const x = event.fingerList.length > 0 ? event.fingerList[0].localX : 0;
    const ratio = Math.max(0, Math.min(1, x / this.progressWidth));
    this.seekPreviewMs = Math.round(ratio * this.ttsAudioDurationMs);
  }

  commitSeek(): void {
    const target = this.seekPreviewMs;
    this.seekPreviewMs = -1;
    if (target >= 0 && this.canSeek()) ReaderTtsFloatingSession.seekAudio(target);
  }

  timerRemainingMinutes(): number {
    return this.ttsTimerRemainingSeconds > 0 ? Math.ceil(this.ttsTimerRemainingSeconds / 60) : this.ttsTimerMinutes;
  }

  showVoiceChip(): boolean {
    return !this.isAudio() && this.voiceTitles().length > 1;
  }

  voiceTitles(): string[] {
    return this.ttsVoiceRevision >= 0 ? ReaderTtsFloatingSession.ttsVoiceTitles() : [];
  }

  voiceIndex(): number {
    return this.ttsVoiceRevision >= 0 ? ReaderTtsFloatingSession.ttsVoiceIndex() : 0;
  }

  // ───────────────────────── 尺寸与配色 ─────────────────────────

  coverWidth(): number {
    return 313 * this.uiScale;
  }

  primaryTextColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.primaryTextColor(this.appDarkMode) : '';
  }

  subTextColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.subTextColor(this.appDarkMode) : '';
  }

  accentColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.accentColor(this.appDarkMode) : '';
  }

  trackColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.dividerColor(this.appDarkMode) : '';
  }

  /** 按钮、句子框用半透明卡片色，透出背后的封面色。 */
  glassColor(): string {
    return this.appDarkMode ? '#1FFFFFFF' : '#C7FFFFFF';
  }

  highlightColor(): string {
    const accent = this.accentColor();
    // 主题色是 #RRGGBB 或 #AARRGGBB，取 RGB 配 18% 透明度。
    const rgb = accent.length === 9 ? accent.substring(3) : (accent.length === 7 ? accent.substring(1) : '2E5A88');
    return `#2E${rgb}`;
  }
}

@Extend(Row)
function listenChip(scale: number, fill: string) {
  .layoutWeight(1)
  .height(56 * scale)
  .borderRadius(17 * scale)
  .justifyContent(FlexAlign.Center)
  .backgroundColor(fill)
  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
}
