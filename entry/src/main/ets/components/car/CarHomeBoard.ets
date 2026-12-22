import { router } from '@kit.ArkUI';
import { Book, BookTypeSupport } from '@legado/sourceengine';
import { appDb } from '../../model/data/AppDatabase';
import { BookContentProgress } from '../../core/book/BookContentProgress';
import { LocalBookService } from '../../core/book/LocalBookService';
import { ReaderTtsFloatingSession } from '../../utils/ReaderTtsFloatingSession';
import { ReaderReplaceRuleStore } from '../../utils/ReaderReplaceRuleStore';
import { WebParseSettingsStore } from '../../utils/WebParseSettingsStore';
import { ImmersiveMaterialRuntime } from '../../utils/ImmersiveMaterialRuntime';
import { AudioSkipRange } from '../../utils/AudioSkipRange';
import { PlaybackSpeed } from '../../utils/PlaybackSpeed';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { PopupMenuAction } from '../common/PopupMenuAction';
import { BookCover } from '../book/BookCover';

/** 车机布局按 1280×720vp 设计，实际窗口按比例放大缩小（超级桌面白名单窗口在不同车机上的 vp 尺寸不一样）。 */
export function carScale(width: number, height: number): number {
  const scale = Math.min(width / 1280, height / 720);
  return Math.max(0.72, Math.min(1.6, Number.isFinite(scale) && scale > 0 ? scale : 1));
}

export class CarNavItem {
  id: string = '';
  title: string = '';
  icon: Resource = $r('sys.symbol.house');
  activeIcon: Resource = $r('sys.symbol.house_fill');
}

/** 车机布局左侧的竖排导航：首页在最上，“我的”贴底。 */
@Component
export struct CarNavRail {
  @Prop items: CarNavItem[] = [];
  @Prop bottomItem: CarNavItem = new CarNavItem();
  @Prop activeId: string = '';
  @Prop uiScale: number = 1;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  onSelect: (id: string) => void = () => {};

  build() {
    Column({ space: 14 * this.uiScale }) {
      ForEach(this.items, (item: CarNavItem) => {
        this.railItem(item)
      }, (item: CarNavItem) => `${item.id}:${item.title}`)
      Blank()
      this.railItem(this.bottomItem)
    }
    .width(112 * this.uiScale)
    .height('100%')
    .padding({ top: this.topInset + 32 * this.uiScale, bottom: this.bottomInset + 26 * this.uiScale })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  railItem(item: CarNavItem) {
    Column({ space: 6 * this.uiScale }) {
      SymbolGlyph(this.activeId === item.id ? item.activeIcon : item.icon)
        .fontSize(29 * this.uiScale)
        .fontColor([this.activeId === item.id ? this.accentColor() : this.idleColor()])
      Text(item.title)
        .fontSize(15 * this.uiScale)
        .fontWeight(this.activeId === item.id ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeId === item.id ? this.accentColor() : this.idleColor())
        .maxLines(1)
    }
    .width(84 * this.uiScale)
    .height(78 * this.uiScale)
    .justifyContent(FlexAlign.Center)
    .borderRadius(22 * this.uiScale)
    .backgroundColor(this.activeId === item.id ? ThemeRuntime.cardColor(this.appDarkMode) : Color.Transparent)
    .shadow(this.activeId === item.id ? {
      radius: 16 * this.uiScale, color: this.themeRevision >= 0 ? '#262E5A88' : '#262E5A88', offsetY: 6 * this.uiScale
    } : { radius: 0, color: Color.Transparent })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .accessibilityText(item.title)
    .accessibilitySelected(this.activeId === item.id)
    .onClick(() => this.onSelect(item.id))
  }

  accentColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.accentColor(this.appDarkMode) : '';
  }

  idleColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.subTextColor(this.appDarkMode) : '';
  }
}

/**
 * 车机首页（方案 A“听书优先”）：左边一张正在朗读/上次读的书的大卡片，按钮按开车时伸手点的大小画；
 * 右边是最近阅读的 3×2 封面。没有在朗读时卡片给“继续收听”（打开阅读页并直接开始朗读）和“继续阅读”。
 */
@Component
export struct CarHomeBoard {
  static readonly TIMER_MINUTES: number[] = [15, 30, 60, 90];
  @Prop viewWidth: number = 1280;
  @Prop viewHeight: number = 720;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop uiScale: number = 1;
  /** 首页重新显示（从阅读页回来、点导航的“首页”）时加一，重读书架拿最新进度。 */
  @Prop @Watch('onShelfUpdated') refreshTick: number = 0;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageProp('shelfUpdateTime') @Watch('onShelfUpdated') shelfUpdateTime: number = 0;
  @StorageProp('readerReplaceRulesUpdateTime') @Watch('onTitleRulesChanged') titleRulesUpdateTime: number = 0;
  @StorageProp('globalTtsActive') @Watch('onShelfUpdated') ttsActive: boolean = false;
  @StorageProp('globalTtsPaused') ttsPaused: boolean = false;
  @StorageProp('globalTtsBookName') ttsBookName: string = '';
  @StorageProp('globalTtsBookUrl') ttsBookUrl: string = '';
  @StorageProp('globalTtsCover') ttsCover: ResourceStr = '';
  @StorageProp('globalTtsChapterTitle') ttsChapterTitle: string = '';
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
  @StorageProp('globalTtsAudioDurationMs') ttsAudioDurationMs: number = 0;
  @State books: Book[] = [];
  @State loaded: boolean = false;
  @State titleRulesRevision: number = 0;
  @State showTimerMenu: boolean = false;
  /** 车机布局里打开车机听书页；没给时退回首页的播放面板。 */
  onOpenPlayer: (() => void) | null = null;
  private alive: boolean = false;
  private loadVersion: number = 0;
  private routePending: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.loadBooks();
    ReaderReplaceRuleStore.load(getContext(this)).then((): void => {
      this.titleRulesRevision++;
    }).catch((error: Error): void => console.warn('[CarHome] 载入替换净化规则失败:', error));
  }

  aboutToDisappear(): void {
    this.alive = false;
  }

  onShelfUpdated(): void {
    this.loadBooks();
  }

  onTitleRulesChanged(): void {
    this.titleRulesRevision++;
  }

  async loadBooks(): Promise<void> {
    const version = ++this.loadVersion;
    try {
      await appDb.init(getContext(this));
      const books = (await appDb.getAllBooks())
        .filter((book: Book): boolean => !book.pendingAddToShelf && !book.isPrivate &&
          WebParseSettingsStore.visibleBook(book.origin))
        .sort((a: Book, b: Book): number => (b.durChapterTime || 0) - (a.durChapterTime || 0));
      if (!this.alive || version !== this.loadVersion) return;
      this.books = books.slice(0, 8);
    } catch (error) {
      console.warn('[CarHome] 读取书架失败:', error);
    } finally {
      if (this.alive && version === this.loadVersion) this.loaded = true;
    }
  }

  build() {
    Row({ space: 28 * this.uiScale }) {
      this.playCard()
      this.recentPanel()
    }
    .width('100%')
    .height('100%')
    .padding({
      top: this.topInset + 37 * this.uiScale,
      bottom: this.bottomInset + 37 * this.uiScale,
      right: 42 * this.uiScale,
      left: 12 * this.uiScale
    })
    .alignItems(VerticalAlign.Top)
  }

  // ───────────────────────── 左：正在朗读 / 上次读的书 ─────────────────────────

  @Builder
  playCard() {
    Column() {
      Row({ space: 32 * this.uiScale }) {
        this.cardCover()
        Column() {
          Text(this.ttsActive ? (this.ttsPaused ? '已暂停' : '正在朗读') : (this.heroBook() ? '上次读到' : '书架'))
            .fontSize(15 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentColor())
            .backgroundColor(this.accentSurfaceColor())
            .borderRadius(999)
            .padding({ left: 12 * this.uiScale, right: 12 * this.uiScale, top: 5 * this.uiScale, bottom: 5 * this.uiScale })
          Text(this.cardTitle())
            .fontSize(37 * this.uiScale)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 18 * this.uiScale })
          if (this.cardAuthor()) {
            Text(this.cardAuthor())
              .fontSize(17 * this.uiScale)
              .fontColor(this.subTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 8 * this.uiScale })
          }
          Text(this.cardChapter())
            .fontSize(21 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 22 * this.uiScale })
          Blank()
          Stack({ alignContent: Alignment.Start }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor(this.trackColor())
            Column()
              .width(`${this.cardPercent()}%`)
              .height('100%')
              .backgroundColor(this.accentColor())
          }
          .width('100%')
          .height(7 * this.uiScale)
          .borderRadius(4 * this.uiScale)
          .clip(true)
          .accessibilityText(`进度 ${Math.round(this.cardPercent())}%`)
          Row() {
            Text(this.cardPercentText())
              .fontSize(15 * this.uiScale)
              .fontColor(this.subTextColor())
            Blank()
            Text(this.cardPercentDetail())
              .fontSize(15 * this.uiScale)
              .fontColor(this.subTextColor())
              .maxLines(1)
          }
          .width('100%')
          .margin({ top: 9 * this.uiScale })
        }
        .layoutWeight(1)
        .height(this.coverHeight())
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (this.ttsActive && this.sentenceText()) {
        Text() {
          Span(this.ttsCurrentText.trim())
            .fontColor(this.primaryTextColor())
            .decoration({ type: TextDecorationType.None })
          Span(this.ttsTextAfter ? this.ttsTextAfter.trim().substring(0, 60) : '')
            .fontColor(this.subTextColor())
        }
        .width('100%')
        .fontSize(19 * this.uiScale)
        .lineHeight(30 * this.uiScale)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 19 * this.uiScale, right: 19 * this.uiScale, top: 11 * this.uiScale, bottom: 11 * this.uiScale })
        .borderRadius(17 * this.uiScale)
        .backgroundColor(this.softFillColor())
        .margin({ top: 20 * this.uiScale })
      }

      Blank()
      if (this.ttsActive) {
        this.playControls()
        this.playChips()
      } else if (this.heroBook()) {
        this.resumeButtons()
      } else if (this.loaded) {
        Text('书架里还没有书。停车后在手机上加书，回到这里就能接着听。')
          .fontSize(17 * this.uiScale)
          .fontColor(this.subTextColor())
          .width('100%')
      }
    }
    .width(this.cardWidth())
    .height('100%')
    .padding({ left: 37 * this.uiScale, right: 37 * this.uiScale, top: 35 * this.uiScale, bottom: 32 * this.uiScale })
    .borderRadius(30 * this.uiScale)
    .backgroundColor(this.cardColor())
    .shadow({ radius: 40 * this.uiScale, color: this.appDarkMode ? '#40000000' : '#1F283446', offsetY: 18 * this.uiScale })
  }

  @Builder
  cardCover() {
    Stack() {
      if (this.ttsActive && this.ttsCover) {
        Image(this.ttsCover)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
          .backgroundColor(this.softFillColor())
      } else if (this.heroBook()) {
        BookCover({
          bookUrl: this.heroBook()!.bookUrl,
          origin: this.heroBook()!.origin,
          coverUrl: this.heroBook()!.coverUrl || '',
          customCoverUrl: this.heroBook()!.customCoverUrl || '',
          name: this.heroBook()!.name,
          author: this.heroBook()!.author,
          placeholderColor: this.accentColor(),
          cornerRadius: 10 * this.uiScale,
          decodeWidth: 300,
          decodeHeight: 400
        })
      } else {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.softFillColor())
      }
    }
    .width(this.coverWidth())
    .height(this.coverHeight())
    .borderRadius(10 * this.uiScale)
    .clip(true)
    .shadow({ radius: 24 * this.uiScale, color: '#40281E14', offsetY: 12 * this.uiScale })
    .accessibilityText(this.ttsActive ? '打开播放页' : '继续阅读')
    .onClick(() => {
      if (this.ttsActive) {
        this.openPlayerPanel();
      } else if (this.heroBook()) {
        this.openBook(this.heroBook()!, false);
      }
    })
  }

  @Builder
  playControls() {
    Row() {
      this.roundButton($r('sys.symbol.backward_end_fill'), () => this.isVideo() ? '上一集' : '上一章', 29,
        () => this.ttsCanPrevious, () => ReaderTtsFloatingSession.previous())
      if (this.isAudio()) {
        this.roundButton($r('sys.symbol.gobackward_15'), () => '后退 15 秒', 33, () => this.ttsAudioDurationMs > 0,
          () => ReaderTtsFloatingSession.seekAudioBy(-AudioSkipRange.SEEK_STEP_MS))
      } else {
        this.sentenceButton(-1)
      }
      Stack() {
        SymbolGlyph(this.ttsPaused ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
          .fontSize(42 * this.uiScale)
          .fontColor([ThemeRuntime.onFillColor(this.accentColor())])
      }
      .width(106 * this.uiScale)
      .height(106 * this.uiScale)
      .borderRadius(53 * this.uiScale)
      .linearGradient({ angle: 160, colors: [[this.accentColor(), 0], [this.accentColor(), 1]] })
      .shadow({ radius: 26 * this.uiScale, color: '#552E5A88', offsetY: 12 * this.uiScale })
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.92 })
      .accessibilityText(this.ttsPaused ? '播放' : '暂停')
      .onClick(() => ReaderTtsFloatingSession.toggle())
      if (this.isAudio()) {
        this.roundButton($r('sys.symbol.goforward_15'), () => '前进 15 秒', 33, () => this.ttsAudioDurationMs > 0,
          () => ReaderTtsFloatingSession.seekAudioBy(AudioSkipRange.SEEK_STEP_MS))
      } else {
        this.sentenceButton(1)
      }
      this.roundButton($r('sys.symbol.forward_end_fill'), () => this.isVideo() ? '下一集' : '下一章', 29,
        () => this.ttsCanNext, () => ReaderTtsFloatingSession.next())
    }
    .width('100%')
    .padding({ left: 5 * this.uiScale, right: 5 * this.uiScale })
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  roundButton(icon: Resource, label: () => string, iconSize: number, enabled: () => boolean,
    action: () => void) {
    Stack() {
      SymbolGlyph(icon)
        .fontSize(iconSize * this.uiScale)
        .fontColor([this.primaryTextColor()])
    }
    .width(75 * this.uiScale)
    .height(75 * this.uiScale)
    .borderRadius(38 * this.uiScale)
    .backgroundColor(this.softFillColor())
    .opacity(enabled() ? 1 : 0.4)
    .enabled(enabled())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(label())
    .onClick(action)
  }

  /** 朗读的上一句/下一句：点一下按句，长按按段，和播放面板一致。 */
  @Builder
  sentenceButton(direction: number) {
    Column({ space: 2 * this.uiScale }) {
      SymbolGlyph($r('sys.symbol.backward_fill'))
        .fontSize(24 * this.uiScale)
        .fontColor([this.primaryTextColor()])
        .rotate({ angle: direction < 0 ? 0 : 180 })
      Text(direction < 0 ? '上一句' : '下一句')
        .fontSize(12 * this.uiScale)
        .fontColor(this.subTextColor())
        .maxLines(1)
    }
    .width(75 * this.uiScale)
    .height(75 * this.uiScale)
    .borderRadius(38 * this.uiScale)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.softFillColor())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(direction < 0 ? '上一句，长按上一段' : '下一句，长按下一段')
    .gesture(GestureGroup(GestureMode.Exclusive,
      LongPressGesture({ repeat: false, duration: 500 })
        .onAction(() => ReaderTtsFloatingSession.stepSentence(direction, true)),
      TapGesture()
        .onAction(() => ReaderTtsFloatingSession.stepSentence(direction, false))))
  }

  @Builder
  playChips() {
    Row({ space: 11 * this.uiScale }) {
      Row({ space: 8 * this.uiScale }) {
        Text(`${PlaybackSpeed.label(this.ttsSpeed || 1)}×`)
          .fontSize(17 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Text('倍速')
          .fontSize(16 * this.uiScale)
          .fontColor(this.subTextColor())
      }
      .chipStyle(this.uiScale, this.softFillColor())
      .accessibilityText(`倍速 ${PlaybackSpeed.label(this.ttsSpeed || 1)}，点按切换`)
      .onClick(() => ReaderTtsFloatingSession.setSpeed(PlaybackSpeed.nextPreset(this.ttsSpeed || 1)))

      Row({ space: 8 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.timer'))
          .fontSize(21 * this.uiScale)
          .fontColor([this.ttsTimerMinutes > 0 ? this.accentColor() : this.primaryTextColor()])
        Text(this.ttsTimerMinutes > 0 ? `剩 ${this.timerRemainingMinutes()} 分钟` : '定时')
          .fontSize(16 * this.uiScale)
          .fontColor(this.ttsTimerMinutes > 0 ? this.accentColor() : this.primaryTextColor())
          .maxLines(1)
      }
      .chipStyle(this.uiScale, this.softFillColor())
      .accessibilityText(this.ttsTimerMinutes > 0 ? `定时关闭，剩 ${this.timerRemainingMinutes()} 分钟` : '定时关闭')
      .bindPopup(this.showTimerMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
        this.timerMenu()
      }, Placement.Top, this.appDarkMode, this.accentColor(), () => {
        this.showTimerMenu = false;
      }))
      .onClick(() => {
        this.showTimerMenu = !this.showTimerMenu;
      })

      Row({ space: 8 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.list_bullet'))
          .fontSize(21 * this.uiScale)
          .fontColor([this.primaryTextColor()])
        Text('播放页')
          .fontSize(16 * this.uiScale)
          .fontColor(this.primaryTextColor())
      }
      .chipStyle(this.uiScale, this.softFillColor())
      .accessibilityText('打开播放页')
      .onClick(() => this.openPlayerPanel())
    }
    .width('100%')
    .margin({ top: 26 * this.uiScale })
  }

  @Builder
  timerMenu() {
    Column({ space: 4 }) {
      ForEach(CarHomeBoard.TIMER_MINUTES, (minutes: number) => {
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

  /** 没在朗读：继续收听（朗读接着上次的位置开始，有声书进听书页）与继续阅读。 */
  @Builder
  resumeButtons() {
    Row({ space: 14 * this.uiScale }) {
      Row({ space: 10 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.headphones'))
          .fontSize(25 * this.uiScale)
          .fontColor([ThemeRuntime.onFillColor(this.accentColor())])
        Text('继续收听')
          .fontSize(21 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
      }
      .layoutWeight(1)
      .height(66 * this.uiScale)
      .borderRadius(33 * this.uiScale)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.accentColor())
      .shadow({ radius: 20 * this.uiScale, color: '#552E5A88', offsetY: 10 * this.uiScale })
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.95 })
      .accessibilityText('继续收听')
      .onClick(() => this.openBook(this.heroBook()!, true))

      Row({ space: 10 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.book'))
          .fontSize(25 * this.uiScale)
          .fontColor([this.accentColor()])
        Text('继续阅读')
          .fontSize(21 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor())
      }
      .layoutWeight(1)
      .height(66 * this.uiScale)
      .borderRadius(33 * this.uiScale)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.accentSurfaceColor())
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.95 })
      .accessibilityText('继续阅读')
      .onClick(() => this.openBook(this.heroBook()!, false))
    }
    .width('100%')
  }

  // ───────────────────────── 右：最近阅读 ─────────────────────────

  @Builder
  recentPanel() {
    Column() {
      Row() {
        Text('最近阅读')
          .fontSize(25 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Blank()
      }
      .width('100%')
      .height(43 * this.uiScale)
      if (this.loaded && this.gridBooks().length === 0) {
        Text('读过的书会出现在这里')
          .fontSize(17 * this.uiScale)
          .fontColor(this.subTextColor())
          .margin({ top: 20 * this.uiScale })
      }
      Grid() {
        ForEach(this.gridBooks(), (book: Book) => {
          GridItem() {
            this.gridBook(book)
          }
        }, (book: Book) => book.bookUrl)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .rowsTemplate('1fr 1fr')
      .columnsGap(24 * this.uiScale)
      .rowsGap(22 * this.uiScale)
      .layoutWeight(1)
      .width('100%')
      .margin({ top: 13 * this.uiScale })
      .scrollBar(BarState.Off)
    }
    .layoutWeight(1)
    .height('100%')
  }

  @Builder
  gridBook(book: Book) {
    Column({ space: 8 * this.uiScale }) {
      Stack() {
        BookCover({
          bookUrl: book.bookUrl,
          origin: book.origin,
          coverUrl: book.coverUrl || '',
          customCoverUrl: book.customCoverUrl || '',
          name: book.name,
          author: book.author,
          placeholderColor: this.accentColor(),
          cornerRadius: 9 * this.uiScale,
          decodeWidth: 240,
          decodeHeight: 320
        })
      }
      .width(this.gridCoverWidth())
      .height(this.gridCoverWidth() * 4 / 3)
      .borderRadius(9 * this.uiScale)
      .clip(true)
      .shadow({ radius: 18 * this.uiScale, color: '#33281E14', offsetY: 9 * this.uiScale })
      Text(book.name)
        .fontSize(17 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.gridCoverWidth())
      Text(this.bookNote(book))
        .fontSize(13 * this.uiScale)
        .fontColor(this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(this.gridCoverWidth())
        .margin({ top: -3 * this.uiScale })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
    .accessibilityText(`${book.name}，${this.bookNote(book)}`)
    .onClick(() => this.openBook(book, false))
  }

  // ───────────────────────── 数据与动作 ─────────────────────────

  heroBook(): Book | null {
    if (this.ttsActive && this.ttsBookUrl) {
      const playing = this.books.find((book: Book): boolean => book.bookUrl === this.ttsBookUrl);
      if (playing) return playing;
    }
    const started = this.books.find((book: Book): boolean => Book.hasStartedReading(book));
    return started || (this.books.length > 0 ? this.books[0] : null);
  }

  gridBooks(): Book[] {
    const hero = this.heroBook();
    const heroUrl = this.ttsActive ? this.ttsBookUrl : (hero ? hero.bookUrl : '');
    return this.books.filter((book: Book): boolean => book.bookUrl !== heroUrl).slice(0, 6);
  }

  cardTitle(): string {
    if (this.ttsActive) return this.ttsBookName || '正在朗读';
    const hero = this.heroBook();
    return hero ? hero.name : '还没有书';
  }

  cardAuthor(): string {
    const hero = this.heroBook();
    if (this.ttsActive) return hero && hero.bookUrl === this.ttsBookUrl ? (hero.author || '') : '';
    return hero ? (hero.author || '') : '';
  }

  cardChapter(): string {
    if (this.ttsActive) return this.ttsChapterTitle;
    const hero = this.heroBook();
    return hero ? this.chapterTitle(hero) : '';
  }

  cardPercent(): number {
    if (this.ttsActive) {
      const value = this.ttsChapterPercent >= 0 ? this.ttsChapterPercent : this.ttsProgress;
      return Math.max(0, Math.min(100, value || 0));
    }
    const hero = this.heroBook();
    return hero ? this.bookPercent(hero) : 0;
  }

  cardPercentText(): string {
    const percent = Math.round(this.cardPercent());
    if (this.ttsActive) return this.ttsChapterPercent >= 0 ? `本章 ${percent}%` : `${percent}%`;
    return `全书 ${percent}%`;
  }

  cardPercentDetail(): string {
    if (this.ttsActive) return this.ttsChapterProgress;
    const hero = this.heroBook();
    if (!hero || hero.totalChapterNum <= 0) return '';
    return `第 ${Math.min(hero.totalChapterNum, hero.durChapterIndex + 1)} / ${hero.totalChapterNum} 章`;
  }

  sentenceText(): string {
    return (this.ttsCurrentText || '').trim();
  }

  chapterTitle(book: Book): string {
    const text = (book.durChapterTitle || '').trim();
    return this.titleRulesRevision >= 0 ? ReaderReplaceRuleStore.displayTitle(text, book) : text;
  }

  bookPercent(book: Book): number {
    if (book.totalChapterNum <= 0 || !Book.hasStartedReading(book)) return 0;
    const contentPercent = BookContentProgress.percent(book);
    if (contentPercent >= 0) return contentPercent;
    return Math.max(0, Math.min(100, (book.durChapterIndex + 1) * 100 / book.totalChapterNum));
  }

  bookNote(book: Book): string {
    if (!Book.hasStartedReading(book)) return '未开始';
    const title = this.chapterTitle(book);
    return title ? `读到 ${title}` : `读到 ${Math.round(this.bookPercent(book))}%`;
  }

  isAudio(): boolean {
    return this.ttsMode === 'audio' || this.ttsMode === 'video';
  }

  isVideo(): boolean {
    return this.ttsMode === 'video';
  }

  timerRemainingMinutes(): number {
    return this.ttsTimerRemainingSeconds > 0 ? Math.ceil(this.ttsTimerRemainingSeconds / 60) : this.ttsTimerMinutes;
  }

  openPlayerPanel(): void {
    if (this.onOpenPlayer) {
      this.onOpenPlayer();
      return;
    }
    AppStorage.setOrCreate('globalTtsPanelRequest', (AppStorage.get<number>('globalTtsPanelRequest') || 0) + 1);
  }

  /**
   * 打开一本书。listen 为真时：有声书进听书页；文字书进阅读页并让它载入后直接开始朗读（startTts）。
   * PDF、文件排版的 EPUB 进各自的页面，那里没有朗读，就只是打开。
   */
  openBook(book: Book, listen: boolean): void {
    if (this.routePending) return;
    this.routePending = true;
    let url = 'pages/ReadBook';
    const params: Record<string, string> = { 'bookUrl': book.bookUrl };
    if (BookTypeSupport.isAudio(book)) {
      url = 'pages/AudioBook';
    } else if (LocalBookService.isPdfBook(book)) {
      url = 'pages/PdfReadBook';
      params['formatChecked'] = 'true';
    } else if (LocalBookService.usesEpubOriginalLayout(book)) {
      url = 'pages/EpubOriginalReadBook';
      params['formatChecked'] = 'true';
    } else {
      params['formatChecked'] = 'true';
      if (listen) params['startTts'] = 'true';
    }
    router.pushUrl({ url: url, params: params }).then((): void => {
      this.routePending = false;
    }).catch((error: Error): void => {
      this.routePending = false;
      console.error('[CarHome] 打开书籍失败:', error);
    });
  }

  // ───────────────────────── 尺寸与配色 ─────────────────────────

  cardWidth(): number {
    return Math.min(548 * this.uiScale, Math.max(380 * this.uiScale, (this.viewWidth - 112 * this.uiScale) * 0.47));
  }

  coverWidth(): number {
    return 200 * this.uiScale;
  }

  coverHeight(): number {
    return 267 * this.uiScale;
  }

  /** 3 列 2 行放得下的最大封面宽：宽度按列分，高度扣掉标题行和每格的书名、进度两行。 */
  gridCoverWidth(): number {
    const panelWidth = this.viewWidth - 112 * this.uiScale - this.cardWidth() - (28 + 42 + 12) * this.uiScale;
    const byWidth = (panelWidth - 2 * 24 * this.uiScale) / 3;
    const panelHeight = this.viewHeight - this.topInset - this.bottomInset - 74 * this.uiScale - 56 * this.uiScale;
    const rowHeight = (panelHeight - 22 * this.uiScale) / 2 - 56 * this.uiScale;
    const byHeight = rowHeight * 3 / 4;
    return Math.max(60, Math.min(byWidth, byHeight));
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

  accentSurfaceColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) : '';
  }

  cardColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.cardColor(this.appDarkMode) : '';
  }

  softFillColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.softFillColor(this.appDarkMode) : '';
  }

  trackColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.dividerColor(this.appDarkMode) : '';
  }
}

@Extend(Row)
function chipStyle(scale: number, fill: string) {
  .layoutWeight(1)
  .height(54 * scale)
  .borderRadius(17 * scale)
  .justifyContent(FlexAlign.Center)
  .backgroundColor(fill)
  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
}
