import { CacheCoverage, CacheProgressView } from '../../core/reader/CacheCoverage';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { HexColor } from '../../utils/HexColor';

/**
 * 缓存弹窗里的全书分布条：整本书分成若干格，深色已缓存、浅色还要联网，正在缓存的那格用强调色，
 * 三角标出读到哪里；后台任务在跑时下方再写本次进度、正在第几章和大约还剩多久。
 * 阅读页（ReaderCacheDialogContent）和书架长按书籍的缓存弹窗共用。
 */
@Component
export struct CacheCoverageCard {
  @Prop darkMode: boolean = false;
  /** 每格已缓存比例，见 CacheCoverage.fractions。 */
  @Prop fractions: number[] = [];
  @Prop chapterCount: number = 0;
  @Prop cachedCount: number = 0;
  /** 读到的章节下标，-1 不标。 */
  @Prop readingIndex: number = -1;
  @Prop running: boolean = false;
  @Prop progress: CacheProgressView = new CacheProgressView();
  /** “缓存”或“下载”（有声书）。 */
  @Prop verb: string = '缓存';
  /** 有声书下载时的状态（已收到多少数据、在等 Wi-Fi），有它就代替“正在下载第几章”那行。 */
  @Prop statusOverride: string = '';

  build() {
    Column() {
      Row({ space: 6 }) {
        Text(`已${this.verb}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subColor())
        Text(`${this.cachedCount}`)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .fontFeature('"tnum" on')
        Text(`/ ${this.chapterCount} 章`)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subColor())
      }
      .alignItems(VerticalAlign.Bottom)
      .width('100%')

      Stack({ alignContent: Alignment.TopStart }) {
        if (this.readingIndex >= 0 && this.chapterCount > 0) {
          this.readingMarker()
        }
        Row({ space: 2 }) {
          ForEach(this.fractions, (fraction: number, index: number) => {
            Column()
              .layoutWeight(1)
              .height(22)
              .borderRadius(2)
              .backgroundColor(this.cellColor(fraction, index))
          }, (fraction: number, index: number): string =>
            `${index}_${Math.round(fraction * 20)}_${index === this.liveCell() ? 1 : 0}`)
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .width('100%')
      .margin({ top: 8 })

      Row() {
        Text('第1章')
          .fontSize(10)
          .fontColor(this.subColor())
        Blank()
        if (this.chapterCount >= 3) {
          Text(`第${Math.ceil(this.chapterCount / 2)}章`)
            .fontSize(10)
            .fontColor(this.subColor())
          Blank()
        }
        Text(`第${this.chapterCount}章`)
          .fontSize(10)
          .fontColor(this.subColor())
      }
      .width('100%')
      .margin({ top: 5 })

      if (this.running) {
        Divider()
          .strokeWidth(0.5)
          .color(ThemeRuntime.hairlineColor(this.darkMode))
          .margin({ top: 9, bottom: 8 })
        Text(this.taskLine())
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')
        if (this.nowLine()) {
          Text(this.nowLine())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subColor())
            .width('100%')
            .margin({ top: 3 })
            .maxLines(2)
        }
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius(18)
    .backgroundColor(this.darkMode ? '#14FFFFFF' : '#8CFFFFFF')
  }

  /** 三角加“读到这里”；读到的位置在右半边时字放到三角左边，免得出框。 */
  @Builder
  readingMarker() {
    if (this.readingRatio() <= 0.6) {
      Row({ space: 3 }) {
        Polygon({ width: 8, height: 6 })
          .points([[0, 0], [8, 0], [4, 6]])
          .fill(this.accentColor())
        Text('读到这里')
          .fontSize(10)
          .fontColor(this.accentColor())
      }
      .position({ x: `${(this.readingRatio() * 100).toFixed(2)}%`, y: 0 })
      .markAnchor({ x: 4, y: 0 })
    } else {
      Row({ space: 3 }) {
        Text('读到这里')
          .fontSize(10)
          .fontColor(this.accentColor())
        Polygon({ width: 8, height: 6 })
          .points([[0, 0], [8, 0], [4, 6]])
          .fill(this.accentColor())
      }
      .position({ x: `${(this.readingRatio() * 100).toFixed(2)}%`, y: 0 })
      .markAnchor({ x: '100%', y: 0 })
      .translate({ x: 4 })
    }
  }

  /** 三角对准读到的那一格的中间。 */
  private readingRatio(): number {
    const cells = this.fractions.length;
    const cell = CacheCoverage.cellOf(this.readingIndex, this.chapterCount);
    if (cells === 0 || cell < 0) return 0;
    return (cell + 0.5) / cells;
  }

  private liveCell(): number {
    return this.running ? CacheCoverage.cellOf(this.progress.liveIndex, this.chapterCount) : -1;
  }

  private cellColor(fraction: number, index: number): ResourceColor {
    if (index === this.liveCell()) return this.accentColor();
    const base = this.textColor();
    if (fraction >= 1) return HexColor.multiplyOpacity(base, 0.82);
    if (fraction > 0) return HexColor.multiplyOpacity(base, 0.24 + fraction * 0.5);
    return HexColor.multiplyOpacity(base, this.darkMode ? 0.16 : 0.12);
  }

  private taskLine(): string {
    const total = Math.max(0, this.progress.total);
    if (total === 0) return `正在准备${this.verb}章节`;
    const done = Math.min(this.progress.done, total);
    return `本次 ${done} / ${total} 章 · ${Math.floor(done / total * 100)}%`;
  }

  private nowLine(): string {
    if (this.statusOverride) return this.statusOverride;
    const parts: string[] = [];
    if (this.progress.liveIndex >= 0 && this.progress.total > 0) {
      parts.push(`正在${this.verb} 第${this.progress.liveIndex + 1}章`);
    }
    if (this.progress.eta) parts.push(this.progress.eta);
    if (this.progress.failed > 0) parts.push(`${this.progress.failed} 章没取到`);
    return parts.join(' · ');
  }

  private textColor(): string {
    return ThemeRuntime.primaryTextColor(this.darkMode);
  }

  private subColor(): string {
    return ThemeRuntime.subTextColor(this.darkMode);
  }

  private accentColor(): string {
    return ThemeRuntime.accentColor(this.darkMode);
  }
}
