import { router } from '@kit.ArkUI';
import { Bookmark } from '@legado/sourceengine';
import { appDb, ReadStatsRow } from '../../model/data/AppDatabase';
import { readStatsTracker } from '../../core/stats/ReadStatsTracker';
import { ReadStatsBar, ReadStatsRank, ReadStatsSummary } from '../../core/stats/ReadStatsSummary';
import { ReadStatsFold } from '../../core/stats/ReadStatsFold';
import { ReadStatsPosterSession, ReadStatsPosterSnapshot } from '../../core/stats/ReadStatsPosterModel';
import { ReadWorkMergeStore } from '../../utils/ReadWorkMergeStore';
import { AccountSessionStore } from '../../account/AccountSessionStore';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { WebParseSettingsStore } from '../../utils/WebParseSettingsStore';
import { bookmarkPreviewText } from '../../utils/BookmarkPreviewText';
import { BookAnnotation } from '../../model/reader/BookAnnotation';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { BookCover } from '../book/BookCover';

/** 本月日历的一格；day 为 0 是月初前的空位。level 0 没读，1~3 越大读得越久，-1 是还没到的日子。 */
class CarFootprintDay {
  key: string = '';
  day: number = 0;
  level: number = 0;
  durationMs: number = 0;
  today: boolean = false;
}

/**
 * 车机布局的“足迹”：三栏一屏看完——本周阅读（总时长、和上周比、七天柱状、日均/天数/本数），
 * 本月日历热力图和最近书签，读得最多的三本和最近摘录。数据口径与手机版足迹页一致（本周、全部设备）。
 * 按 1280×720vp 设计、uiScale 缩放。
 */
@Component
export struct CarFootprintPage {
  static readonly WEEKDAYS: string[] = ['一', '二', '三', '四', '五', '六', '日'];
  /** 日历颜色分档：20 分钟、1 小时，和手机版一致。 */
  static readonly LEVEL_STEPS_MS: number[] = [20 * 60000, 60 * 60000];
  @Prop uiScale: number = 1;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  /** 页签重新显示（从别的页回来、点导航的“足迹”）时加一，重读统计。 */
  @Prop @Watch('onRefresh') refreshTick: number = 0;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @State loading: boolean = true;
  @State summary: ReadStatsSummary = new ReadStatsSummary();
  @State lastWeekMs: number = 0;
  @State monthDays: CarFootprintDay[] = [];
  @State monthTitle: string = '';
  @State todayKey: string = '';
  @State bookmark: Bookmark | null = null;
  @State excerpt: BookAnnotation | null = null;
  private ownerId: string = '';
  private alive: boolean = false;
  private loadVersion: number = 0;
  private openingShare: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
  }

  onRefresh(): void {
    this.load();
  }

  async load(): Promise<void> {
    const version = ++this.loadVersion;
    const now = Date.now();
    try {
      const context = getContext(this);
      await appDb.init(context);
      await AccountSessionStore.load(context);
      const ownerId = AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
      await readStatsTracker.flushAndWait();
      const week = ReadStatsSummary.range('week', now);
      const lastWeekAnchor = ReadStatsSummary.shift('week', now, -1);
      const lastWeek = ReadStatsSummary.range('week', lastWeekAnchor);
      const month = ReadStatsSummary.range('month', now);
      const startKey = lastWeek.startKey < month.startKey ? lastWeek.startKey : month.startKey;
      const endKey = week.endKey > month.endKey ? week.endKey : month.endKey;
      const rows = await appDb.getReadStatsByDayRange(startKey, endKey, '', ownerId);
      const bookmarks = await appDb.getAllBookmarks();
      const excerpts = await appDb.getExcerptAnnotations(1);
      const fold = await ReadStatsFold.load(context);
      const merges = await ReadWorkMergeStore.load(context);
      if (!this.alive || version !== this.loadVersion) return;
      this.ownerId = ownerId;
      this.todayKey = ReadStatsSummary.dayKey(now);
      this.summary = ReadStatsSummary.calculate(rows, 'week', now, now, fold, merges);
      this.lastWeekMs = ReadStatsSummary.calculate(rows, 'week', lastWeekAnchor, now).totalMs;
      this.monthDays = this.buildMonth(rows, month.startTs, now);
      this.monthTitle = `${new Date(now).getMonth() + 1} 月足迹`;
      this.bookmark = bookmarks.length > 0 ? bookmarks[0] : null;
      this.excerpt = excerpts.length > 0 ? excerpts[0] : null;
    } catch (error) {
      console.warn('[CarFootprint] 读取足迹失败:', error);
    } finally {
      if (this.alive && version === this.loadVersion) this.loading = false;
    }
  }

  private buildMonth(rows: ReadStatsRow[], monthStartTs: number, now: number): CarFootprintDay[] {
    const totals = new Map<string, number>();
    rows.forEach((row: ReadStatsRow): void => {
      if (row.durationMs > 0) totals.set(row.dayKey, (totals.get(row.dayKey) || 0) + row.durationMs);
    });
    const first = new Date(monthStartTs);
    const days: CarFootprintDay[] = [];
    const leading = (first.getDay() + 6) % 7;
    for (let i = 0; i < leading; i++) {
      const blank = new CarFootprintDay();
      blank.key = `blank${i}`;
      days.push(blank);
    }
    const count = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
    const todayKey = ReadStatsSummary.dayKey(now);
    for (let day = 1; day <= count; day++) {
      const item = new CarFootprintDay();
      item.key = ReadStatsSummary.dayKey(new Date(first.getFullYear(), first.getMonth(), day).getTime());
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
    if (ms < CarFootprintPage.LEVEL_STEPS_MS[0]) return 1;
    return ms < CarFootprintPage.LEVEL_STEPS_MS[1] ? 2 : 3;
  }

  build() {
    Column({ space: 19 * this.uiScale }) {
      Row({ space: 11 * this.uiScale }) {
        Text('足迹')
          .fontSize(35 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Blank()
        this.headerButton($r('sys.symbol.share'), '本周海报', () => this.shareWeek())
        this.headerButton($r('sys.symbol.timer'), '完整统计', () => this.open('pages/ReadingStats'))
        this.headerButton($r('sys.symbol.dot_grid_2x2'), '', () => this.open('pages/FootprintLayoutSettings'),
          '设置足迹页内容')
      }
      .width('100%')
      .height(64 * this.uiScale)

      Row({ space: 19 * this.uiScale }) {
        this.weekCard()
        Column({ space: 19 * this.uiScale }) {
          this.monthCard()
          this.bookmarkCard()
        }
        .width(320 * this.uiScale)
        .height('100%')
        Column({ space: 19 * this.uiScale }) {
          this.rankCard()
          this.excerptCard()
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .height('100%')
    .padding({
      top: this.topInset + 29 * this.uiScale,
      bottom: this.bottomInset + 32 * this.uiScale,
      right: 43 * this.uiScale,
      left: 16 * this.uiScale
    })
  }

  @Builder
  headerButton(icon: Resource, label: string, action: () => void, accessibility: string = '') {
    Row({ space: 8 * this.uiScale }) {
      SymbolGlyph(icon)
        .fontSize(20 * this.uiScale)
        .fontColor([this.primaryTextColor()])
      if (label) {
        Text(label)
          .fontSize(16 * this.uiScale)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
      }
    }
    .height(48 * this.uiScale)
    .constraintSize({ minWidth: 48 * this.uiScale })
    .padding({ left: (label ? 19 : 0) * this.uiScale, right: (label ? 19 : 0) * this.uiScale })
    .justifyContent(FlexAlign.Center)
    .borderRadius(24 * this.uiScale)
    .backgroundColor(this.cardColor())
    .shadow({ radius: 12 * this.uiScale, color: this.appDarkMode ? '#33000000' : '#14283446', offsetY: 5 * this.uiScale })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .accessibilityText(accessibility || label)
    .onClick(action)
  }

  // ───────────────────────── 本周阅读 ─────────────────────────

  @Builder
  weekCard() {
    Column() {
      Text('本周阅读')
        .fontSize(16 * this.uiScale)
        .fontColor(this.subTextColor())
      Row({ space: 4 * this.uiScale }) {
        if (this.totalHours() > 0) {
          Text(`${this.totalHours()}`)
            .bigNumber(this.uiScale, this.primaryTextColor())
          Text('小时')
            .unitText(this.uiScale, this.primaryTextColor())
            .margin({ right: 7 * this.uiScale, bottom: 7 * this.uiScale })
        }
        Text(`${this.totalMinutes()}`)
          .bigNumber(this.uiScale, this.primaryTextColor())
        Text('分')
          .unitText(this.uiScale, this.primaryTextColor())
      }
      .alignItems(VerticalAlign.Bottom)
      .margin({ top: 9 * this.uiScale })
      if (this.compareText()) {
        Text(this.compareText())
          .fontSize(14 * this.uiScale)
          .fontColor(this.accentColor())
          .backgroundColor(this.accentSurfaceColor())
          .borderRadius(999)
          .padding({ left: 12 * this.uiScale, right: 12 * this.uiScale, top: 5 * this.uiScale, bottom: 5 * this.uiScale })
          .margin({ top: 12 * this.uiScale })
      }
      Blank()
      Row({ space: 9 * this.uiScale }) {
        ForEach(this.summary.bars, (bar: ReadStatsBar) => {
          Column({ space: 8 * this.uiScale }) {
            Column() {
              Column()
                .width(31 * this.uiScale)
                .height(this.barHeight(bar))
                .borderRadius(8 * this.uiScale)
                .backgroundColor(bar.key === this.todayKey ? this.accentColor() :
                  (bar.durationMs > 0 ? this.accentTint('40') : this.trackColor()))
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.End)
            .alignItems(HorizontalAlign.Center)
            Text(bar.label)
              .fontSize(14 * this.uiScale)
              .fontWeight(bar.key === this.todayKey ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(bar.key === this.todayKey ? this.accentColor() : this.subTextColor())
          }
          .layoutWeight(1)
          .height('100%')
          .accessibilityGroup(true)
          .accessibilityText(`星期${bar.label}，${this.durationText(bar.durationMs)}`)
        }, (bar: ReadStatsBar) => `${bar.key}:${bar.durationMs}`)
      }
      .width('100%')
      .height(this.chartHeight() + 22 * this.uiScale)
      Divider()
        .strokeWidth(1)
        .color(this.trackColor())
        .margin({ top: 20 * this.uiScale, bottom: 17 * this.uiScale })
      Row() {
        this.statCell('average')
        this.statCell('days')
        this.statCell('books')
      }
      .width('100%')
    }
    .width(400 * this.uiScale)
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 29 * this.uiScale, right: 29 * this.uiScale, top: 27 * this.uiScale, bottom: 24 * this.uiScale })
    .carCard(this.uiScale, this.cardColor(), this.appDarkMode)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText(`本周阅读 ${this.durationText(this.summary.totalMs)}，打开完整统计`)
    .onClick(() => this.open('pages/ReadingStats'))
  }

  /** 数值在这里按 this.summary 现算：按值传进 @Builder 的字符串不会随状态刷新。 */
  @Builder
  statCell(kind: string) {
    Column({ space: 4 * this.uiScale }) {
      Text(kind === 'average' ? '日均' : (kind === 'days' ? '读书天数' : '读过'))
        .fontSize(13 * this.uiScale)
        .fontColor(this.subTextColor())
      Text(this.statValue(kind))
        .fontSize(21 * this.uiScale)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  // ───────────────────────── 本月日历 ─────────────────────────

  @Builder
  monthCard() {
    Column() {
      Row() {
        Text(this.monthTitle || '本月足迹')
          .fontSize(20 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Blank()
        Text(this.monthSummaryText())
          .fontSize(14 * this.uiScale)
          .fontColor(this.subTextColor())
      }
      .width('100%')
      Row() {
        ForEach(CarFootprintPage.WEEKDAYS, (day: string) => {
          Text(day)
            .width(this.cellSize())
            .textAlign(TextAlign.Center)
            .fontSize(12 * this.uiScale)
            .fontColor(this.subTextColor())
        }, (day: string) => day)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .margin({ top: 15 * this.uiScale, bottom: 7 * this.uiScale })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(this.monthDays, (day: CarFootprintDay, index: number) => {
          Stack() {
            if (day.day > 0) {
              Text(`${day.day}`)
                .fontSize(13 * this.uiScale)
                .fontColor(this.dayTextColor(day))
            }
          }
          .width(this.cellSize())
          .height(this.cellSize())
          .margin({ right: index % 7 === 6 ? 0 : this.cellGap(), bottom: this.cellGap() })
          .borderRadius(9 * this.uiScale)
          .backgroundColor(day.day <= 0 ? Color.Transparent : this.dayColor(day))
          .borderWidth(day.today ? 2 * this.uiScale : 0)
          .borderColor(this.accentColor())
          .accessibilityText(day.day > 0 ? `${day.day} 日，${day.level < 0 ? '未到' : this.durationText(day.durationMs)}` : '')
        }, (day: CarFootprintDay) => `${day.key}:${day.level}`)
      }
      .width('100%')
      Row({ space: 5 * this.uiScale }) {
        Text('少')
          .fontSize(12 * this.uiScale)
          .fontColor(this.subTextColor())
        ForEach([0, 1, 2, 3], (level: number) => {
          Column()
            .width(14 * this.uiScale)
            .height(14 * this.uiScale)
            .borderRadius(4 * this.uiScale)
            .backgroundColor(this.levelColor(level))
        }, (level: number) => `${level}`)
        Text('多')
          .fontSize(12 * this.uiScale)
          .fontColor(this.subTextColor())
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 7 * this.uiScale })
    }
    .width('100%')
    .padding({ left: 27 * this.uiScale, right: 27 * this.uiScale, top: 24 * this.uiScale, bottom: 20 * this.uiScale })
    .carCard(this.uiScale, this.cardColor(), this.appDarkMode)
  }

  @Builder
  bookmarkCard() {
    Stack({ alignContent: Alignment.TopStart }) {
      Text('“')
        .fontSize(100 * this.uiScale)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.trackColor())
        .position({ x: '100%', y: -12 * this.uiScale })
        .translate({ x: -66 * this.uiScale })
      Column() {
        Text('最近书签')
          .fontSize(20 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        if (this.bookmark) {
          Text(bookmarkPreviewText(this.bookmark.content) || this.bookmark.chapterName || '书签')
            .fontSize(17 * this.uiScale)
            .lineHeight(28 * this.uiScale)
            .fontColor(this.primaryTextColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 12 * this.uiScale })
          Blank()
          Text(this.bookmark.chapterName ? `${this.bookmark.bookName} · ${this.bookmark.chapterName}` :
            this.bookmark.bookName)
            .fontSize(13 * this.uiScale)
            .fontColor(this.subTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Text(this.loading ? '' : '阅读时加的书签会出现在这里')
            .fontSize(15 * this.uiScale)
            .fontColor(this.subTextColor())
            .margin({ top: 12 * this.uiScale })
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .clip(true)
    .padding({ left: 27 * this.uiScale, right: 27 * this.uiScale, top: 21 * this.uiScale, bottom: 21 * this.uiScale })
    .borderRadius(27 * this.uiScale)
    .backgroundColor(this.cardColor())
    .shadow({ radius: 32 * this.uiScale, color: this.appDarkMode ? '#40000000' : '#1A283446', offsetY: 14 * this.uiScale })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText('最近书签')
    .onClick(() => {
      if (this.bookmark && this.bookmark.bookUrl) this.openBook(this.bookmark.bookUrl);
    })
  }

  // ───────────────────────── 读得最多与摘录 ─────────────────────────

  @Builder
  rankCard() {
    Column({ space: 16 * this.uiScale }) {
      Text('读得最多')
        .fontSize(20 * this.uiScale)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
      if (this.summary.items.length > 0) {
        ForEach(this.summary.items.slice(0, 3), (item: ReadStatsRank) => {
          this.rankRow(item)
        }, (item: ReadStatsRank) => `${item.workKey || item.bookKey}:${item.durationMs}`)
      } else {
        Text(this.loading ? '' : '本周还没有阅读记录')
          .fontSize(15 * this.uiScale)
          .fontColor(this.subTextColor())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 27 * this.uiScale, right: 27 * this.uiScale, top: 24 * this.uiScale, bottom: 24 * this.uiScale })
    .carCard(this.uiScale, this.cardColor(), this.appDarkMode)
  }

  @Builder
  rankRow(item: ReadStatsRank) {
    Row({ space: 15 * this.uiScale }) {
      Stack() {
        BookCover({
          bookUrl: item.bookUrl,
          coverUrl: item.coverUrl,
          name: item.name,
          author: item.author,
          useBookshelfCover: item.onShelf,
          placeholderColor: this.accentColor(),
          cornerRadius: 6 * this.uiScale,
          decodeWidth: 120,
          decodeHeight: 160
        })
      }
      .width(44 * this.uiScale)
      .height(59 * this.uiScale)
      .borderRadius(6 * this.uiScale)
      .clip(true)
      .flexShrink(0)
      Column({ space: 8 * this.uiScale }) {
        Row({ space: 8 * this.uiScale }) {
          Text(item.name)
            .fontSize(18 * this.uiScale)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(this.durationText(item.durationMs))
            .fontSize(14 * this.uiScale)
            .fontColor(this.subTextColor())
            .maxLines(1)
        }
        .width('100%')
        Stack({ alignContent: Alignment.Start }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.trackColor())
          Column()
            .width(`${Math.max(2, Math.min(100, item.percent))}%`)
            .height('100%')
            .borderRadius(3 * this.uiScale)
            .backgroundColor(this.accentColor())
        }
        .width('100%')
        .height(5 * this.uiScale)
        .borderRadius(3 * this.uiScale)
        .clip(true)
      }
      .layoutWeight(1)
    }
    .width('100%')
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(`${item.name}，${this.durationText(item.durationMs)}，占本周 ${Math.round(item.percent)}%`)
    .onClick(() => this.openRankItem(item))
  }

  @Builder
  excerptCard() {
    Column() {
      Row() {
        Text('最近摘录')
          .fontSize(20 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Blank()
        Row({ space: 2 * this.uiScale }) {
          Text('我的摘录')
            .fontSize(14 * this.uiScale)
            .fontColor(this.accentColor())
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(14 * this.uiScale)
            .fontColor([this.accentColor()])
        }
        .accessibilityText('我的摘录')
        .onClick(() => this.open('pages/ExcerptList'))
      }
      .width('100%')
      if (this.excerpt) {
        Text(this.excerpt.quote)
          .fontSize(18 * this.uiScale)
          .lineHeight(30 * this.uiScale)
          .fontColor(this.primaryTextColor())
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 15 * this.uiScale })
          .border({ width: { left: 4 * this.uiScale }, color: { left: this.excerpt.color || this.accentColor() } })
          .margin({ top: 15 * this.uiScale })
        Blank()
        Text(this.excerpt.chapterName ? `${this.excerpt.bookName} · ${this.excerpt.chapterName}` :
          this.excerpt.bookName)
          .fontSize(13 * this.uiScale)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      } else {
        Text(this.loading ? '' : '阅读时划线并收进摘录，会出现在这里')
          .fontSize(15 * this.uiScale)
          .fontColor(this.subTextColor())
          .margin({ top: 12 * this.uiScale })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 27 * this.uiScale, right: 27 * this.uiScale, top: 23 * this.uiScale, bottom: 21 * this.uiScale })
    .carCard(this.uiScale, this.cardColor(), this.appDarkMode)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText('最近摘录')
    .onClick(() => {
      if (this.excerpt) this.openExcerpt(this.excerpt);
    })
  }

  // ───────────────────────── 动作 ─────────────────────────

  open(url: string): void {
    router.pushUrl({ url: url }).catch((error: Error) => {
      console.warn(`[CarFootprint] 打开 ${url} 失败:`, error);
    });
  }

  openBook(bookUrl: string): void {
    router.pushUrl({ url: 'pages/ReadBook', params: { bookUrl: bookUrl } }).catch((error: Error) => {
      console.warn('[CarFootprint] 打开书籍失败:', error);
    });
  }

  /** 不在书架的书交给全局搜索，和手机版足迹页一致。 */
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

  /** 书还在书架上就回到原文；书已删了打开我的摘录。 */
  async openExcerpt(excerpt: BookAnnotation): Promise<void> {
    let onShelf = false;
    try {
      onShelf = !!(await appDb.getBook(excerpt.bookUrl));
    } catch (_) {
    }
    if (!onShelf) {
      this.open('pages/ExcerptList');
      return;
    }
    router.pushUrl({ url: 'pages/ReadBook', params: { bookUrl: excerpt.bookUrl, annotationId: `${excerpt.id}` } })
      .catch((error: Error) => {
        console.warn('[CarFootprint] 打开摘录失败:', error);
      });
  }

  /** 复用阅读统计的海报页，范围是本周、全部设备。 */
  async shareWeek(): Promise<void> {
    if (this.loading || this.openingShare) return;
    if (this.summary.totalMs <= 0) {
      HdsFeedback.showToast('本周还没有阅读记录');
      return;
    }
    const account = AccountSessionStore.account();
    const range = ReadStatsSummary.range('week', Date.now());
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

  // ───────────────────────── 计算 ─────────────────────────

  statValue(kind: string): string {
    if (kind === 'average') return this.durationText(this.summary.averageMs);
    if (kind === 'days') return `${this.summary.activeDays} 天`;
    return `${this.summary.items.length} 本`;
  }

  totalHours(): number {
    return Math.floor(Math.max(0, this.summary.totalMs) / 3600000);
  }

  totalMinutes(): number {
    return Math.floor(Math.max(0, this.summary.totalMs) / 60000) % 60;
  }

  compareText(): string {
    const diff = this.summary.totalMs - this.lastWeekMs;
    if (this.summary.totalMs <= 0 && this.lastWeekMs <= 0) return '';
    if (Math.abs(diff) < 60000) return '和上周持平';
    return `比上周${diff > 0 ? '多' : '少'} ${ReadStatsSummary.duration(Math.abs(diff))}`;
  }

  monthSummaryText(): string {
    const days = this.monthDays.filter((item: CarFootprintDay): boolean => item.day > 0 && item.durationMs > 0).length;
    return days > 0 ? `${days} 天有阅读` : '本月还没有阅读';
  }

  chartHeight(): number {
    return 170 * this.uiScale;
  }

  barHeight(bar: ReadStatsBar): number {
    let max = 0;
    this.summary.bars.forEach((item: ReadStatsBar): void => {
      max = Math.max(max, item.durationMs);
    });
    const minimum = 6 * this.uiScale;
    if (max <= 0 || bar.durationMs <= 0) return minimum;
    return Math.max(minimum, Math.round(this.chartHeight() * bar.durationMs / max));
  }

  durationText(ms: number): string {
    return ms <= 0 ? '0分钟' : ReadStatsSummary.duration(ms);
  }

  /** 日历格边长：卡片内宽 320 − 2×27，七格六个间隔。 */
  cellSize(): number {
    // 少 1vp 余量：七格正好等于行宽时，小数误差会把第七格挤到下一行。
    return (266 * this.uiScale - this.cellGap() * 6 - 1) / 7;
  }

  cellGap(): number {
    return 6 * this.uiScale;
  }

  dayColor(day: CarFootprintDay): string {
    if (day.level < 0) return this.appDarkMode ? '#0DFFFFFF' : '#08000000';
    return this.levelColor(day.level);
  }

  dayTextColor(day: CarFootprintDay): string {
    if (day.level < 0) return this.subTextColor();
    return day.level >= 3 ? '#FFFFFF' : this.primaryTextColor();
  }

  levelColor(level: number): string {
    if (level <= 0) return this.trackColor();
    if (level === 1) return this.accentTint('40');
    return level === 2 ? this.accentTint('99') : this.accentColor();
  }

  accentTint(alpha: string): string {
    const color = this.accentColor();
    return /^#[0-9A-Fa-f]{6}$/.test(color) ? `#${alpha}${color.substring(1)}` : this.trackColor();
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

  trackColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.dividerColor(this.appDarkMode) : '';
  }
}

@Extend(Column)
function carCard(scale: number, color: string, dark: boolean) {
  .borderRadius(27 * scale)
  .backgroundColor(color)
  .shadow({ radius: 32 * scale, color: dark ? '#40000000' : '#1A283446', offsetY: 14 * scale })
}

@Extend(Text)
function bigNumber(scale: number, color: string) {
  .fontSize(56 * scale)
  .fontWeight(FontWeight.Bold)
  .fontColor(color)
  .lineHeight(60 * scale)
}

@Extend(Text)
function unitText(scale: number, color: string) {
  .fontSize(20 * scale)
  .fontWeight(FontWeight.Bold)
  .fontColor(color)
  .margin({ bottom: 7 * scale })
}
