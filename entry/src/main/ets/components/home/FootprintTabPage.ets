import { WebParseSettingsStore } from '../../utils/WebParseSettingsStore';
import { router } from '@kit.ArkUI';
import { Bookmark } from '@legado/sourceengine';
import { appDb, ReadStatsRow } from '../../model/data/AppDatabase';
import { readStatsTracker } from '../../core/stats/ReadStatsTracker';
import { ReadStatsBar, ReadStatsRank, ReadStatsSummary } from '../../core/stats/ReadStatsSummary';
import { ReadStatsFold } from '../../core/stats/ReadStatsFold';
import { ReadWorkMergeStore } from '../../utils/ReadWorkMergeStore';
import { ReadStatsPosterSession, ReadStatsPosterSnapshot } from '../../core/stats/ReadStatsPosterModel';
import { AccountSessionStore } from '../../account/AccountSessionStore';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { bookmarkPreviewText } from '../../utils/BookmarkPreviewText';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { CollapsingHeader } from '../../utils/CollapsingHeader';
import { HeaderBackdrop } from '../common/HeaderBackdrop';
import { HomeThemeBackdrop } from './HomeThemeBackdrop';
import { BookCover } from '../book/BookCover';
import { ImmersiveMaterialSurface } from '../ImmersiveMaterialSurface';
import { BookAnnotation } from '../../model/reader/BookAnnotation';
import { FootprintLayout } from '../../utils/FootprintLayout';
import { FootprintSettingsStore } from '../../utils/FootprintSettingsStore';
import { BookMark, BookMarkRules, BookMarkStatus } from '../../model/book/BookMark';
import { BookMarkService } from '../../core/mark/BookMarkService';
import { BookMarkStars } from '../book/BookMarkStars';
import { ReadingTicketCard } from '../ticket/ReadingTicketCard';
import { ReadingTicket } from '../../core/ticket/ReadingTicket';
import { ReadingTicketLoader } from '../../core/ticket/ReadingTicketLoader';
import { TicketAlbumStore } from '../../utils/TicketAlbumStore';

/** 本月日历的一格；day 为 0 是月初前的空位。level 0 没读，1~3 越大读得越久，-1 是还没到的日子。 */
class FootprintDay {
  key: string = '';
  day: number = 0;
  level: number = 0;
  durationMs: number = 0;
  today: boolean = false;
}

/**
 * 首页第四个页签“足迹”：本周阅读（全部设备）、本月日历、读得最多的书、最近摘录和最近书签。
 * 显示哪几块、顺序和条数由“足迹页内容”设置决定（FootprintLayout）。
 */
@Component
export struct FootprintTabPage {
  static readonly HEADER_CONTROL_SIZE: number = 40;
  static readonly CHART_HEIGHT: number = 88;
  static readonly BOOKMARK_CARD_HEIGHT: number = 148;
  static readonly MARK_CARD_HEIGHT: number = 158;
  /** 按设置里最多的条数取，显示时再截。 */
  static readonly EXCERPT_LOAD_LIMIT: number = 20;
  static readonly EXCERPT_CARD_HEIGHT: number = 168;
  /** 日历颜色分档：20 分钟、1 小时。 */
  static readonly LEVEL_STEPS_MS: number[] = [20 * 60000, 60 * 60000];
  @Prop statusBarHeight: number = 0;
  @Prop navBarHeight: number = 0;
  /** 底栏没开足迹页签时，足迹以独立页打开（pages/Footprint），标题前加返回钮。 */
  @Prop showBack: boolean = false;
  onHeaderCollapseChange: (progress: number) => void = () => {};
  @State headerCollapse: number = 0;
  @State headerBackdropReveal: number = 0;
  @State summary: ReadStatsSummary = new ReadStatsSummary();
  @State lastWeekMs: number = 0;
  @State monthDays: FootprintDay[] = [];
  @State monthTitle: string = '';
  @State bookmarks: Bookmark[] = [];
  @State excerpts: BookAnnotation[] = [];
  @State excerptsLoaded: boolean = false;
  /** 阅读页、我的摘录改了摘录后加一，这里重读最近摘录。 */
  @StorageProp('excerptRevision') @Watch('onExcerptRevision') excerptRevision: number = 0;
  @State marks: BookMark[] = [];
  @State marksLoaded: boolean = false;
  /** 详情页、我的标记改了标记后加一，这里重读最近标记。 */
  @StorageProp('bookMarkRevision') @Watch('onBookMarkRevision') bookMarkRevision: number = 0;
  @State loading: boolean = true;
  @State todayKey: string = '';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageProp('readStatsRecording') readStatsRecording: boolean = true;
  /** 本月日历卡收起与否，在 EntryAbility 里持久化。 */
  @StorageLink('footprintMonthCollapsed') monthCollapsed: boolean = false;
  @StorageProp('footprintLayout') @Watch('onLayoutChanged') layoutRaw: string = '';
  /** “最近的票”：默认不显示，打开这块才读。 */
  @State tickets: ReadingTicket[] = [];
  @State ticketsLoaded: boolean = false;
  @State ticketStyle: string = TicketAlbumStore.STYLE_PAPER;
  private scroller: Scroller = new Scroller();
  private alive: boolean = false;
  private ownerId: string = '';
  private openingShare: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
  }

  async load(): Promise<void> {
    const now = Date.now();
    this.todayKey = ReadStatsSummary.dayKey(now);
    try {
      const context = getContext(this);
      await appDb.init(context);
      await AccountSessionStore.load(context);
      const ownerId = AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
      await readStatsTracker.flushAndWait();
      // 一次查出上周一到本月底，再分别算本周、上周和本月日历。
      const week = ReadStatsSummary.range('week', now);
      const lastWeekAnchor = ReadStatsSummary.shift('week', now, -1);
      const lastWeek = ReadStatsSummary.range('week', lastWeekAnchor);
      const month = ReadStatsSummary.range('month', now);
      const startKey = lastWeek.startKey < month.startKey ? lastWeek.startKey : month.startKey;
      const endKey = week.endKey > month.endKey ? week.endKey : month.endKey;
      const rows = await appDb.getReadStatsByDayRange(startKey, endKey, '', ownerId);
      const bookmarks = await appDb.getAllBookmarks(FootprintTabPage.EXCERPT_LOAD_LIMIT);
      const excerpts = await appDb.getExcerptAnnotations(FootprintTabPage.EXCERPT_LOAD_LIMIT);
      const marks = await appDb.getAllBookMarks(FootprintTabPage.EXCERPT_LOAD_LIMIT);
      const fold = await ReadStatsFold.load(context);
      const merges = await ReadWorkMergeStore.load(context);
      if (!this.alive) return;
      this.excerpts = excerpts;
      this.excerptsLoaded = true;
      this.marks = marks;
      this.marksLoaded = true;
      this.ownerId = ownerId;
      this.summary = ReadStatsSummary.calculate(rows, 'week', now, now, fold, merges);
      this.lastWeekMs = ReadStatsSummary.calculate(rows, 'week', lastWeekAnchor, now).totalMs;
      this.monthDays = this.buildMonth(rows, month.startTs, now);
      this.monthTitle = `${new Date(now).getMonth() + 1} 月足迹`;
      this.bookmarks = bookmarks.slice(0, FootprintTabPage.EXCERPT_LOAD_LIMIT);
    } catch (error) {
      console.warn('读取足迹失败:', error);
    } finally {
      if (this.alive) this.loading = false;
    }
    this.loadTickets();
  }

  onExcerptRevision(): void {
    this.loadExcerpts();
  }

  onBookMarkRevision(): void {
    this.loadMarks();
    this.loadTickets();
  }

  onLayoutChanged(): void {
    if (!this.ticketsLoaded) this.loadTickets();
  }

  async loadTickets(): Promise<void> {
    if (!this.layout().isVisible(FootprintLayout.TICKET)) return;
    try {
      const context = getContext(this);
      await TicketAlbumStore.load(context);
      const tickets = await ReadingTicketLoader.loadAll(context);
      if (!this.alive) return;
      this.ticketStyle = TicketAlbumStore.currentStyle();
      this.tickets = tickets;
      this.ticketsLoaded = true;
      const shown = tickets.slice(0, this.layout().limit(FootprintLayout.TICKET));
      if (ReadingTicketLoader.pendingAccents(shown) > 0) {
        await ReadingTicketLoader.fillAccents(context, shown, shown.length, (): void => {
          if (this.alive) this.tickets = tickets.slice();
        }, (): boolean => this.alive);
      }
    } catch (error) {
      console.warn('读取最近的票失败:', error);
    }
  }

  openTicketAlbum(): void {
    router.pushUrl({ url: 'pages/TicketAlbum' }).catch((error: Error) => {
      console.error('打开票夹失败:', error);
    });
  }

  openTicket(ticket: ReadingTicket): void {
    router.pushUrl({ url: 'pages/TicketDetail', params: { workKey: ticket.workKey } }).catch((error: Error) => {
      console.error('打开票根失败:', error);
    });
  }

  async loadMarks(): Promise<void> {
    try {
      await appDb.init(getContext(this));
      const marks = await appDb.getAllBookMarks(FootprintTabPage.EXCERPT_LOAD_LIMIT);
      if (this.alive) {
        this.marks = marks;
        this.marksLoaded = true;
      }
    } catch (error) {
      console.warn('读取书籍标记失败:', error);
    }
  }

  async loadExcerpts(): Promise<void> {
    try {
      await appDb.init(getContext(this));
      const excerpts = await appDb.getExcerptAnnotations(FootprintTabPage.EXCERPT_LOAD_LIMIT);
      if (this.alive) this.excerpts = excerpts;
    } catch (error) {
      console.warn('读取摘录失败:', error);
    }
  }

  private buildMonth(rows: ReadStatsRow[], monthStartTs: number, now: number): FootprintDay[] {
    const totals = new Map<string, number>();
    rows.forEach((row: ReadStatsRow): void => {
      if (row.durationMs > 0) totals.set(row.dayKey, (totals.get(row.dayKey) || 0) + row.durationMs);
    });
    const first = new Date(monthStartTs);
    const days: FootprintDay[] = [];
    // 周一开头，和本周柱状图一致。
    const leading = (first.getDay() + 6) % 7;
    for (let i = 0; i < leading; i++) {
      const blank = new FootprintDay();
      blank.key = `blank${i}`;
      days.push(blank);
    }
    const count = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
    const todayKey = ReadStatsSummary.dayKey(now);
    for (let day = 1; day <= count; day++) {
      const ts = new Date(first.getFullYear(), first.getMonth(), day).getTime();
      const item = new FootprintDay();
      item.key = ReadStatsSummary.dayKey(ts);
      item.day = day;
      item.today = item.key === todayKey;
      item.durationMs = totals.get(item.key) || 0;
      item.level = item.key > todayKey ? -1 : this.levelOf(item.durationMs);
      days.push(item);
    }
    return days;
  }

  private levelOf(ms: number): number {
    if (ms <= 0) return 0;
    if (ms < FootprintTabPage.LEVEL_STEPS_MS[0]) return 1;
    return ms < FootprintTabPage.LEVEL_STEPS_MS[1] ? 2 : 3;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      HomeThemeBackdrop({ visibleHeight: this.statusBarHeight + 330, strength: 0.85 })

      Scroll(this.scroller) {
        Column({ space: AppSpacing.LG }) {
          Row()
            .width('100%')
            .height(56 + this.statusBarHeight)

          if (this.layout().visibleOrder().length === 0) {
            this.emptyLayoutCard()
          } else {
            ForEach(this.layout().visibleOrder(), (id: string) => {
              this.section(id)
            }, (id: string) => id)
          }

          Row()
            .width('100%')
            .height(56 + Math.max(this.navBarHeight, 8) + 20)
        }
        .width('calc(100% - 32vp)')
        .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
        .justifyContent(FlexAlign.Start)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .backgroundColor(ThemeRuntime.homeSurfaceColor(this.appDarkMode))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
      .onDidScroll((_xOffset: number, yOffset: number) => {
        const reveal = CollapsingHeader.backdropReveal(this.scroller.currentOffset().yOffset);
        if (reveal !== this.headerBackdropReveal) this.headerBackdropReveal = reveal;
        this.headerCollapse = CollapsingHeader.next(this.headerCollapse, yOffset,
          this.scroller.currentOffset().yOffset);
      })
      .onScrollStop(() => {
        const target = CollapsingHeader.settle(this.headerCollapse, this.scroller.currentOffset().yOffset);
        if (target !== this.headerCollapse) {
          animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
            this.headerCollapse = target;
          });
        }
      })

      HeaderBackdrop({ backdropHeight: this.statusBarHeight + 56 - this.headerCollapse,
        statusBarHeight: this.statusBarHeight,
        backdropColor: ThemeRuntime.topBarColor(this.appDarkMode),
        reveal: ThemeRuntime.hasHomeBackdrop(this.appDarkMode) ? this.headerBackdropReveal : 1 })
        .width('100%')

      Column() {
        Row({ space: 10 }) {
          if (this.showBack) {
            this.headerButton($r('sys.symbol.chevron_left'), '返回', () => router.back())
          }
          Text('足迹')
            .fontSize(AppFontSize.DISPLAY)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
            .layoutWeight(1)
          this.headerButton($r('sys.symbol.share'), '分享本周阅读海报', () => this.shareWeek())
          this.headerButton($r('sys.symbol.timer'), '完整阅读统计', () => this.openStats())
          this.headerButton($r('sys.symbol.dot_grid_2x2'), '设置足迹页内容', () => this.openLayoutSettings())
        }
        .width('100%')
        .height(56 + this.statusBarHeight)
        .alignItems(VerticalAlign.Center)
        .padding({ left: this.showBack ? AppSpacing.LG : AppSpacing.XL, right: AppSpacing.LG, top: this.statusBarHeight })
        .opacity(CollapsingHeader.contentOpacity(this.headerCollapse))
        .hitTestBehavior(CollapsingHeader.acceptsTouch(this.headerCollapse) ? HitTestMode.Default : HitTestMode.None)
      }
      .width('100%')
      .height(56 + this.statusBarHeight - this.headerCollapse)
      .clip(true)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.onHeaderCollapseChange((56 + this.statusBarHeight - Number(newArea.height)) /
          CollapsingHeader.DISTANCE);
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeRuntime.pageColor(this.appDarkMode))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  layout(): FootprintLayout {
    return FootprintLayout.parse(this.layoutRaw);
  }

  /** 一块内容；外层 Column 让块内标题和卡片之间、块与块之间的间距都一样。 */
  @Builder
  section(id: string) {
    Column({ space: AppSpacing.LG }) {
      if (id === FootprintLayout.WEEK) {
        this.weekCard()
      } else if (id === FootprintLayout.MONTH) {
        this.monthCard()
      } else if (id === FootprintLayout.RANK) {
        if (this.summary.items.length > 0) {
          this.sectionHeader('读得最多')
          Column() {
            ForEach(this.summary.items.slice(0, this.layout().limit(FootprintLayout.RANK)), (item: ReadStatsRank) => {
              this.rankRow(item)
            }, (item: ReadStatsRank) => `${item.bookKey}:${item.name}:${item.durationMs}:${item.onShelf}`)
          }
          .width('100%')
          .padding({ top: AppSpacing.XS, bottom: AppSpacing.XS })
          .borderRadius(ThemeRuntime.cardRadius())
          .clip(true)
          .backgroundColor(this.cardColor())
        }
      } else if (id === FootprintLayout.EXCERPT) {
        if (this.excerptsLoaded) {
          this.sectionHeaderWithMore('最近摘录', '我的摘录', () => this.openExcerpts())
          if (this.excerpts.length > 0) {
            List({ space: AppSpacing.MD }) {
              ForEach(this.excerpts.slice(0, this.layout().limit(FootprintLayout.EXCERPT)), (excerpt: BookAnnotation) => {
                ListItem() {
                  this.excerptCard(excerpt)
                }
              }, (excerpt: BookAnnotation) => `${excerpt.id}|${excerpt.updateTime}|${excerpt.color}`)
            }
            .listDirection(Axis.Horizontal)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .width('100%')
            .height(FootprintTabPage.EXCERPT_CARD_HEIGHT)
          } else {
            this.excerptEmptyCard()
          }
        }
      } else if (id === FootprintLayout.MARK) {
        if (this.marksLoaded) {
          this.sectionHeaderWithMore('我的标记', '全部', () => this.openMarks())
          if (this.marks.length > 0) {
            List({ space: AppSpacing.MD }) {
              ForEach(this.marks.slice(0, this.layout().limit(FootprintLayout.MARK)), (mark: BookMark) => {
                ListItem() {
                  this.markCard(mark)
                }
              }, (mark: BookMark) => `${mark.workKey}|${mark.updateTime}`)
            }
            .listDirection(Axis.Horizontal)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .width('100%')
            .height(FootprintTabPage.MARK_CARD_HEIGHT)
          } else {
            this.markEmptyCard()
          }
        }
      } else if (id === FootprintLayout.TICKET) {
        if (this.ticketsLoaded) {
          this.sectionHeaderWithMore('最近的票', '票夹', () => this.openTicketAlbum())
          if (this.tickets.length > 0) {
            Scroll() {
              Row({ space: AppSpacing.MD }) {
                ForEach(this.tickets.slice(0, this.layout().limit(FootprintLayout.TICKET)), (ticket: ReadingTicket) => {
                  Column() {
                    ReadingTicketCard({
                      ticket: ticket,
                      ticketStyle: this.ticketStyle,
                      cardWidth: 120,
                      notchColor: ThemeRuntime.pageColor(this.appDarkMode),
                      thumbnail: true
                    })
                  }
                  .accessibilityGroup(true)
                  .accessibilityText(`${ticket.bookName}的票`)
                  .onClick(() => this.openTicket(ticket))
                }, (ticket: ReadingTicket) =>
                  `${ticket.workKey}|${ticket.status}|${ticket.number}|${ticket.totalMs}|${ticket.rating}|${ticket.accent}|` +
                  `${this.ticketStyle}`)
              }
              .alignItems(VerticalAlign.Top)
              .padding({ top: AppSpacing.XS, bottom: AppSpacing.LG })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .width('100%')
            .align(Alignment.TopStart)
          } else {
            Text('把书标成“读过”“在读”或“弃读”，就会在这里出一张票。')
              .fontSize(AppFontSize.BODY)
              .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
              .width('100%')
              .padding(AppSpacing.LG)
              .borderRadius(ThemeRuntime.cardRadius())
              .backgroundColor(this.cardColor())
              .onClick(() => this.openTicketAlbum())
          }
        }
      } else if (id === FootprintLayout.BOOKMARK) {
        if (this.bookmarks.length > 0) {
          this.sectionHeader('最近书签')
          List({ space: AppSpacing.MD }) {
            ForEach(this.bookmarks.slice(0, this.layout().limit(FootprintLayout.BOOKMARK)), (bookmark: Bookmark) => {
              ListItem() {
                this.bookmarkCard(bookmark)
              }
            }, (bookmark: Bookmark) => `${bookmark.id}`)
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .width('100%')
          .height(FootprintTabPage.BOOKMARK_CARD_HEIGHT)
        }
      }
    }
    .width('100%')
  }

  /** 所有内容都关掉了。 */
  @Builder
  emptyLayoutCard() {
    Column({ space: AppSpacing.MD }) {
      SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
        .fontSize(32)
        .fontColor([this.subTextColor()])
      Text('足迹页的内容都关掉了')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
      Text('去设置内容')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.accentColor())
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: AppSpacing.SM })
        .borderRadius(18)
        .backgroundColor(this.accentTint('1F'))
        .onClick(() => this.openLayoutSettings())
    }
    .width('100%')
    .padding({ top: 40, bottom: 40 })
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  openLayoutSettings(): void {
    router.pushUrl({ url: 'pages/FootprintLayoutSettings' }).catch((error: Error) => {
      console.error('打开足迹页内容设置失败:', error);
    });
  }

  /** 和书架、发现顶栏的圆钮同一种沉浸光感材质、同样 40 大小。 */
  @Builder
  headerButton(icon: Resource, label: string, action: () => void) {
    ImmersiveMaterialSurface({
      surfaceWidth: FootprintTabPage.HEADER_CONTROL_SIZE,
      surfaceHeight: FootprintTabPage.HEADER_CONTROL_SIZE,
      darkMode: this.appDarkMode,
      fallbackColor: this.cardColor(),
      glowColor: this.accentTint('40')
    }) {
      Stack() {
        SymbolGlyph(icon)
          .fontSize(20)
          .fontColor([this.primaryTextColor()])
      }
      .width('100%')
      .height('100%')
      .accessibilityText(label)
      .onClick(() => action())
    }
  }

  /** 本周：大字总时长 + 和上周比，柱状图，下面一行日均/天数/本数。 */
  @Builder
  weekCard() {
    Column({ space: AppSpacing.LG }) {
      Column({ space: AppSpacing.XS }) {
        Row({ space: AppSpacing.SM }) {
          Text('本周阅读')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
          if (!this.readStatsRecording) {
            Text('已暂停记录')
              .fontSize(AppFontSize.MICRO)
              .fontColor(ThemeRuntime.warningColor(this.appDarkMode))
              .padding({ left: 8, right: 8, top: 1, bottom: 1 })
              .borderRadius(10)
              .backgroundColor('#24E89725')
          }
        }
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Text(this.loading ? '—' : this.durationText(this.summary.totalMs))
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
            .margin({ right: AppSpacing.MD })
          if (!this.loading && this.compareText()) {
            Text(this.compareText())
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.accentColor())
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(10)
              .backgroundColor(this.accentTint('1F'))
          }
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Row({ space: AppSpacing.SM }) {
        ForEach(this.summary.bars, (bar: ReadStatsBar) => {
          Column({ space: AppSpacing.XS }) {
            Blank()
            Column()
              .width('70%')
              .constraintSize({ maxWidth: 24 })
              .height(this.barHeight(bar))
              .borderRadius(7)
              .backgroundColor(bar.key === this.todayKey ? this.accentColor() : this.accentTint('40'))
            Text(bar.label)
              .fontSize(AppFontSize.MICRO)
              .fontColor(bar.key === this.todayKey ? this.accentColor() : this.subTextColor())
          }
          .layoutWeight(1)
          .height('100%')
          .alignItems(HorizontalAlign.Center)
          .accessibilityText(`周${bar.label} ${ReadStatsSummary.duration(bar.durationMs)}`)
        }, (bar: ReadStatsBar) => `${bar.key}|${bar.durationMs}`)
      }
      .width('100%')
      .height(FootprintTabPage.CHART_HEIGHT + 20)

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))

      Row() {
        this.statCell('日均', 'average')
        this.statCell('读书天数', 'days')
        this.statCell('读过', 'books')
      }
      .width('100%')
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .onClick(() => this.openStats())
  }

  // 按值传入 @Builder 的参数不会随状态刷新：首次渲染时还在加载，传进来的“—”会一直留着。
  // 所以只传固定的统计项，数值在 builder 内读状态。
  @Builder
  statCell(label: string, kind: string) {
    Column({ space: AppSpacing.XXS }) {
      Text(label)
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor())
      Text(this.statValue(kind))
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  private statValue(kind: string): string {
    if (this.loading) return '—';
    if (kind === 'average') return this.durationText(this.summary.averageMs);
    if (kind === 'days') return `${this.summary.activeDays} 天`;
    return `${this.summary.items.length} 本`;
  }

  /** 本月日历：每天一格，颜色越深读得越久，今天加圈。 */
  @Builder
  monthCard() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.SM }) {
        Text(this.monthTitle)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
        if (this.monthCollapsed) {
          Text(this.monthSummaryText())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .maxLines(1)
        } else {
          this.monthLegend()
        }
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(16)
          .fontColor([this.subTextColor()])
          .rotate({ angle: this.monthCollapsed ? 0 : 180 })
      }
      .width('100%')
      .height(24)
      .accessibilityGroup(true)
      .accessibilityText(`${this.monthTitle}，${this.monthCollapsed ? '已收起，点按展开' : '已展开，点按收起'}`)
      .onClick(() => this.toggleMonthCollapsed())

      if (!this.monthCollapsed) {
        Grid() {
          ForEach(this.monthDays, (item: FootprintDay) => {
            GridItem() {
              this.dayCell(item)
            }
          }, (item: FootprintDay) => `${item.key}|${item.level}|${item.today}`)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
        .columnsGap(5)
        .rowsGap(5)
        .width('100%')
        .layoutDirection(GridDirection.Row)
        .transition(TransitionEffect.OPACITY)
      }
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .clip(true)
  }

  @Builder
  monthLegend() {
    Row({ space: 4 }) {
      Text('少')
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor())
      ForEach([0, 1, 2, 3], (level: number) => {
        Column()
          .width(10)
          .height(10)
          .borderRadius(3)
          .backgroundColor(this.levelColor(level))
      }, (level: number) => `${level}`)
      Text('多')
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor())
    }
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  dayCell(item: FootprintDay) {
    Stack() {
      if (item.day > 0) {
        Text(`${item.day}`)
          .fontSize(10)
          .fontColor(item.level >= 2 ? '#FFFFFF' : this.subTextColor())
      }
    }
    .width('100%')
    .aspectRatio(1)
    .borderRadius(6)
    .backgroundColor(item.day <= 0 ? Color.Transparent :
      (item.level < 0 ? this.futureDayColor() : this.levelColor(item.level)))
    .border({ width: item.today ? 2 : 0, color: this.primaryTextColor() })
    .accessibilityText(item.day > 0 ?
      `${item.day} 日 ${item.durationMs > 0 ? ReadStatsSummary.duration(item.durationMs) : '没有阅读'}` : '')
  }

  @Builder
  sectionHeader(title: string) {
    Text(title)
      .fontSize(AppFontSize.TITLE)
      .fontWeight(FontWeight.Bold)
      .fontColor(this.primaryTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
  }

  @Builder
  sectionHeaderWithMore(title: string, moreLabel: string, action: () => void) {
    Row() {
      Text(title)
        .fontSize(AppFontSize.TITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .layoutWeight(1)
      Row({ space: 2 }) {
        Text(moreLabel)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([this.subTextColor()])
      }
      .padding({ left: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
      .accessibilityGroup(true)
      .accessibilityText(moreLabel)
      .onClick(action)
    }
    .width('100%')
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
    .alignItems(VerticalAlign.Center)
  }

  /** 摘录卡：左边划线颜色的竖条 + 原文，有想法再带一行，底下书名章节。 */
  @Builder
  excerptCard(excerpt: BookAnnotation) {
    Row({ space: AppSpacing.MD }) {
      Column()
        .width(3)
        .height('100%')
        .borderRadius(1.5)
        .backgroundColor(excerpt.color)
      Column({ space: AppSpacing.XS }) {
        Text(excerpt.quote)
          .fontSize(AppFontSize.BODY)
          .lineHeight(21)
          .fontColor(this.primaryTextColor())
          .maxLines(excerpt.note.trim() ? 4 : 5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)
          .width('100%')
        Blank()
        if (excerpt.note.trim()) {
          Text(`想法：${excerpt.note.trim()}`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        Text(excerpt.chapterName ? `${excerpt.bookName} · ${excerpt.chapterName}` : excerpt.bookName)
          .fontSize(AppFontSize.MICRO)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .height('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width(232)
    .height(FootprintTabPage.EXCERPT_CARD_HEIGHT)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.LG, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .accessibilityGroup(true)
    .accessibilityText(`${excerpt.quote}，出自${excerpt.bookName}`)
    .onClick(() => this.openExcerpt(excerpt))
  }

  /** 标记卡：小封面、书名和星级，下面是短评；没写短评时显示状态和标签。 */
  @Builder
  markCard(mark: BookMark) {
    Column({ space: AppSpacing.SM }) {
      Row({ space: AppSpacing.MD }) {
        Stack() {
          BookCover({
            bookUrl: mark.bookUrl,
            origin: mark.origin,
            coverUrl: mark.coverUrl,
            name: mark.bookName,
            author: mark.author,
            placeholderColor: this.accentColor(),
            cornerRadius: 4,
            decodeWidth: 96,
            decodeHeight: 128
          })
        }
        .width(40)
        .height(54)
        .borderRadius(4)
        .clip(true)
        Column({ space: AppSpacing.XS }) {
          Text(mark.bookName)
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (mark.rating > 0) {
            BookMarkStars({
              rating: mark.rating,
              starSize: 12,
              darkMode: this.appDarkMode,
              emptyColor: ThemeRuntime.softFillColor(this.appDarkMode)
            })
          } else if (mark.status !== BookMarkStatus.NONE) {
            Text(BookMarkStatus.label(mark.status))
              .fontSize(AppFontSize.MICRO + 1)
              .fontColor(this.accentColor())
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Text(this.markSnippet(mark))
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontColor(this.subTextColor())
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_WORD)
        .width('100%')
    }
    .width(168)
    .height(FootprintTabPage.MARK_CARD_HEIGHT)
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .accessibilityGroup(true)
    .accessibilityText(`${mark.bookName}，${mark.rating > 0 ?
      `${BookMarkRules.ratingText(mark.rating)} 星` : '未打分'}，${this.markSnippet(mark)}`)
    .onClick(() => {
      BookMarkService.openDetail(mark);
    })
  }

  markSnippet(mark: BookMark): string {
    if (mark.review.trim()) return mark.review.trim();
    const parts: string[] = [];
    if (mark.rating > 0) parts.push(BookMarkRules.ratingLabel(mark.rating));
    if (mark.rating > 0 && mark.status !== BookMarkStatus.NONE) parts.push(BookMarkStatus.label(mark.status));
    if (mark.categories.length > 0) parts.push(mark.categories.join('、'));
    return parts.join(' · ') || '还没写短评';
  }

  /** 还没有标记时告诉在哪里标。 */
  @Builder
  markEmptyCard() {
    Row({ space: AppSpacing.LG }) {
      SymbolGlyph($r('sys.symbol.star'))
        .fontSize(24)
        .fontColor([this.accentColor()])
      Text('在书籍详情页点星星打分、写短评，标记过的书会收在这里')
        .fontSize(AppFontSize.BODY)
        .lineHeight(20)
        .fontColor(this.subTextColor())
        .layoutWeight(1)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .onClick(() => this.openMarks())
  }

  /** 还没有摘录时告诉怎么收。 */
  @Builder
  excerptEmptyCard() {
    Row({ space: AppSpacing.LG }) {
      SymbolGlyph($r('sys.symbol.star'))
        .fontSize(24)
        .fontColor([this.accentColor()])
      Text('阅读时选中文字点“摘录”，喜欢的句子和段落会收在这里')
        .fontSize(AppFontSize.BODY)
        .lineHeight(20)
        .fontColor(this.subTextColor())
        .layoutWeight(1)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .onClick(() => this.openExcerpts())
  }

  @Builder
  rankRow(item: ReadStatsRank) {
    Row({ space: AppSpacing.LG }) {
      Stack() {
        BookCover({
          bookUrl: item.bookUrl,
          coverUrl: item.coverUrl,
          name: item.name,
          author: item.author,
          useBookshelfCover: item.onShelf,
          placeholderColor: this.accentColor(),
          cornerRadius: 4,
          decodeWidth: 96,
          decodeHeight: 128
        })
      }
      .width(36)
      .height(48)
      .borderRadius(4)
      .clip(true)
      .opacity(item.onShelf ? 1 : 0.55)
      Column({ space: AppSpacing.SM }) {
        Row({ space: AppSpacing.SM }) {
          Text(item.name)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (!item.onShelf) {
            Text('本机未上架')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .maxLines(1)
              .flexShrink(0)
          }
          Blank()
          Text(ReadStatsSummary.duration(item.durationMs))
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.primaryTextColor())
        }
        .width('100%')
        Progress({ value: Math.max(0, Math.min(100, item.percent)), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(4)
          .color(this.accentColor())
          .backgroundColor(ThemeRuntime.hairlineColor(this.appDarkMode))
          .style({ strokeWidth: 4, strokeRadius: 2 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: AppSpacing.SM })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(`${item.name}，${item.onShelf ? '' : '本机未上架，'}${ReadStatsSummary.duration(item.durationMs)}，占本周 ${Math.round(item.percent)}%`)
    .onClick(() => this.openRankItem(item))
  }

  /**
   * 书架上的书直接回到阅读页；统计里还有、本机书架没有的（已移出书架、别的设备读的、没加书架就读的）
   * 按书名发起全局搜索，结果里能看到各规则的版本再决定是否加回书架；网页解析关闭时只提示不在书架。
   */
  openRankItem(item: ReadStatsRank): void {
    if (item.onShelf && item.bookUrl) {
      this.openBook(item.bookUrl);
      return;
    }
    const name = (item.name || '').trim();
    if (!name || name === '书名未留存') {
      HdsFeedback.showToast('这本书不在本机书架，书名也没有留存');
      return;
    }
    if (!WebParseSettingsStore.enabled()) {
      HdsFeedback.showToast('这本书不在本机书架');
      return;
    }
    const nonce = AppStorage.get<number>('globalSearchPendingNonce') || 0;
    AppStorage.setOrCreate('globalSearchPendingKeyword', name);
    AppStorage.setOrCreate('globalSearchPendingNonce', nonce + 1);
  }

  /** 书签摘句卡：大引号 + 原文，下面是书名和章节。 */
  @Builder
  bookmarkCard(bookmark: Bookmark) {
    Column({ space: AppSpacing.XS }) {
      Text('“')
        .fontSize(34)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.accentTint('80'))
        .height(26)
      Text(bookmarkPreviewText(bookmark.content) || bookmark.chapterName || '书签')
        .fontSize(AppFontSize.BODY)
        .lineHeight(20)
        .fontColor(this.primaryTextColor())
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .layoutWeight(1)
      Text(bookmark.chapterName ? `${bookmark.bookName} · ${bookmark.chapterName}` : bookmark.bookName)
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.subTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width(200)
    .height(FootprintTabPage.BOOKMARK_CARD_HEIGHT)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.SM, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .onClick(() => {
      if (bookmark.bookUrl) this.openBook(bookmark.bookUrl);
    })
  }

  /** 收起后标题右边写本月读了几天，展开看日历。 */
  monthSummaryText(): string {
    const days = this.monthDays.filter((item: FootprintDay): boolean => item.day > 0 && item.durationMs > 0).length;
    return days > 0 ? `${days} 天有阅读` : '本月还没有阅读';
  }

  toggleMonthCollapsed(): void {
    this.getUIContext().animateTo({ duration: 260, curve: Curve.Friction }, (): void => {
      this.monthCollapsed = !this.monthCollapsed;
    });
    FootprintSettingsStore.saveMonthCollapsed(getContext(this), this.monthCollapsed).catch((error: Error) => {
      console.warn('保存日历收起状态失败:', error);
    });
  }

  compareText(): string {
    const diff = this.summary.totalMs - this.lastWeekMs;
    if (this.summary.totalMs <= 0 && this.lastWeekMs <= 0) return '';
    if (Math.abs(diff) < 60000) return '和上周持平';
    return `比上周${diff > 0 ? '多' : '少'} ${ReadStatsSummary.duration(Math.abs(diff))}`;
  }

  barHeight(bar: ReadStatsBar): number {
    let max = 0;
    this.summary.bars.forEach((item: ReadStatsBar): void => { max = Math.max(max, item.durationMs); });
    if (max <= 0 || bar.durationMs <= 0) return 4;
    return Math.max(4, Math.round(FootprintTabPage.CHART_HEIGHT * bar.durationMs / max));
  }

  durationText(ms: number): string {
    if (ms <= 0) return '0分钟';
    return ReadStatsSummary.duration(ms);
  }

  openStats(): void {
    router.pushUrl({ url: 'pages/ReadingStats' });
  }

  /** 复用阅读统计的海报页，范围是本周、全部设备。 */
  async shareWeek(): Promise<void> {
    if (this.loading || this.openingShare) return;
    if (this.summary.totalMs <= 0) {
      HdsFeedback.showToast('本周还没有阅读记录');
      return;
    }
    const account = AccountSessionStore.account();
    const now = Date.now();
    const range = ReadStatsSummary.range('week', now);
    const start = new Date(range.startTs);
    const end = new Date(range.endTs);
    const period = `${start.getFullYear()}年${start.getMonth() + 1}月${start.getDate()}日 — ` +
      `${start.getFullYear() !== end.getFullYear() ? `${end.getFullYear()}年` : ''}${end.getMonth() + 1}月${end.getDate()}日`;
    this.openingShare = true;
    ReadStatsPosterSession.put(ReadStatsPosterSnapshot.capture(this.summary, this.ownerId, 'week', period, '全部设备',
      this.ownerId ? account.displayName : '', this.ownerId ? account.avatarUrl : ''));
    try {
      await router.pushUrl({ url: 'pages/ReadingStatsShare' });
    } catch (_) {
      ReadStatsPosterSession.take();
      HdsFeedback.showToast('打开分享页面失败，请重试');
    } finally {
      this.openingShare = false;
    }
  }

  openMarks(): void {
    router.pushUrl({ url: 'pages/BookMarkList' }).catch((error: Error) => {
      console.error('打开我的标记失败:', error);
    });
  }

  openExcerpts(): void {
    router.pushUrl({ url: 'pages/ExcerptList' }).catch((error: Error) => {
      console.error('打开我的摘录失败:', error);
    });
  }

  /** 书还在书架上就回到原文；书已删了（摘录留着）打开我的摘录看全文。 */
  async openExcerpt(excerpt: BookAnnotation): Promise<void> {
    let onShelf = false;
    try {
      onShelf = !!(await appDb.getBook(excerpt.bookUrl));
    } catch (_) {
    }
    if (!onShelf) {
      this.openExcerpts();
      return;
    }
    router.pushUrl({ url: 'pages/ReadBook', params: { bookUrl: excerpt.bookUrl, annotationId: `${excerpt.id}` } })
      .catch((error: Error) => {
        console.error('从足迹打开摘录失败:', error);
      });
  }

  /** 阅读页按书的进度打开，有声书、视频和 PDF 由阅读页自己转过去。 */
  openBook(bookUrl: string): void {
    router.pushUrl({ url: 'pages/ReadBook', params: { bookUrl: bookUrl } }).catch((error: Error) => {
      console.error('从足迹打开书籍失败:', error);
    });
  }

  levelColor(level: number): string {
    if (level <= 0) return ThemeRuntime.hairlineColor(this.appDarkMode);
    if (level === 1) return this.accentTint('40');
    return level === 2 ? this.accentTint('99') : this.accentColor();
  }

  futureDayColor(): string {
    return this.appDarkMode ? '#0DFFFFFF' : '#08000000';
  }

  /** 强调色加透明度（两位十六进制），强调色不是 #RRGGBB 时退回分隔线色。 */
  accentTint(alpha: string): string {
    const color = this.accentColor();
    return /^#[0-9A-Fa-f]{6}$/.test(color) ? `#${alpha}${color.substring(1)}` : ThemeRuntime.hairlineColor(this.appDarkMode);
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }
}
