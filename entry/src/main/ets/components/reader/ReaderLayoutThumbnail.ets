import { ReaderDeviceLayouts, ReaderLayoutScreen, ReaderLayoutValues } from '../../core/reader/ReaderDeviceLayout';
import { ReaderInfoBarConfig, ReaderInfoBarContext, ReaderInfoBarText } from '../../core/reader/ReaderInfoBarModel';
import { ThemeRuntime } from '../../theme/ThemeRuntime';

const THUMB_TITLE: string = '第一章 风起';
const THUMB_PARAGRAPHS: string[] = [
  '窗外的风掠过树梢，纸页在指尖轻轻翻动。夜色渐深，故事也在这一刻慢慢展开。',
  '他停在灯下，听见远处传来的脚步声，像是某个被遗忘的约定终于抵达。巷口的灯还亮着，风吹起门前的帘子，带来一点潮湿的木香，也带来了山那边的消息。',
  '“你终于来了。”老人放下手里的茶杯，抬头望向门外。那一瞬间，远山与长夜都安静下来。',
  '少年没有回答，只将那封折了许多次的信轻轻放在桌上。灯影落在纸面上，像一条缓缓流动的河。',
  '他记得离开时也是这样的夜晚，雨刚停，石板路上倒映着星光。如今再回到这里，一切似乎都没有改变。',
  '屋外的风又起了。故事还长，而这不过是第一章。'
];

/** 一套排版的缩略图：按设备屏幕形状和真实参数排一页，再等比缩到 boxWidth × boxHeight 以内。 */
@Component
export struct ReaderLayoutThumbnail {
  @Prop layout: ReaderLayoutValues = new ReaderLayoutValues();
  @Prop deviceKind: string = 'phone';
  @Prop boxWidth: number = 92;
  @Prop boxHeight: number = 96;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;

  private screen(): ReaderLayoutScreen {
    return ReaderDeviceLayouts.screen(this.deviceKind);
  }

  private ratio(): number {
    const screen = this.screen();
    return Math.min(this.boxWidth / screen.width, this.boxHeight / screen.height);
  }

  private info(): ReaderInfoBarConfig {
    return ReaderDeviceLayouts.info(this.layout.infoBar);
  }

  private headerVisible(): boolean {
    return this.layout.headerEnabled && this.info().headerHasContent();
  }

  private statusHeight(): number {
    return this.layout.extendToStatusBar ? 8 : 32;
  }

  private bodyTop(): number {
    return this.statusHeight() + this.layout.marginTop + (this.headerVisible() ? this.info().headerFontSize * 1.4 : 0);
  }

  private bodyBottom(): number {
    return 8 + this.layout.marginBottom + (this.layout.footerEnabled ? this.info().footerFontSize * 1.4 : 0);
  }

  /** 平板一页放得下很多字，示例段落循环着用，够盖住整页即可。 */
  private paragraphs(): string[] {
    const screen = this.screen();
    const perLine = Math.max(4, ReaderDeviceLayouts.charsPerLine(this.layout, screen.width));
    const lineHeight = Math.max(1, this.layout.fontSize * 1.17 + this.layout.lineHeight);
    let lines = Math.ceil(screen.height / lineHeight);
    const result: string[] = [];
    for (let index = 0; lines > 0 && index < 24; index++) {
      const paragraph = THUMB_PARAGRAPHS[index % THUMB_PARAGRAPHS.length];
      result.push('　'.repeat(this.layout.paragraphIndent) + paragraph);
      lines -= Math.ceil((paragraph.length + this.layout.paragraphIndent) / perLine);
    }
    return result;
  }

  private context(): ReaderInfoBarContext {
    const context = new ReaderInfoBarContext();
    context.bookName = '风起时';
    context.author = '佚名';
    context.chapterTitle = THUMB_TITLE;
    context.chapterCount = 36;
    context.pageCount = 12;
    context.timeText = '21:40';
    context.batteryPercent = 80;
    return context;
  }

  private bodyAlign(): TextAlign {
    if (this.layout.textAlign === 'start') return TextAlign.Start;
    return this.layout.textAlign === 'end' ? TextAlign.End : TextAlign.JUSTIFY;
  }

  private scaled(value: number): string {
    return `${value * this.ratio()}vp`;
  }

  @Builder
  infoRow(items: string[], fontSize: number) {
    Row() {
      ForEach(items, (item: string, index: number) => {
        Text(ReaderInfoBarText.of(item, this.context()))
          .fontSize(this.scaled(fontSize))
          .fontColor(ThemeRuntime.readerSubTextColor(this.appDarkMode))
          .maxLines(1)
          .textAlign(index === 0 ? TextAlign.Start : (index === 1 ? TextAlign.Center : TextAlign.End))
          .layoutWeight(1)
      }, (item: string, index: number) => `${index}_${item}`)
    }
    .width('100%')
    .padding({ left: this.scaled(this.info().followMargin ? this.layout.marginLeft : 28),
      right: this.scaled(this.info().followMargin ? this.layout.marginRight : 28) })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Text(THUMB_TITLE)
          .fontSize(this.scaled(this.layout.titleFontSize))
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeRuntime.readerTextColor(this.appDarkMode))
          .margin({ bottom: this.scaled(this.layout.lineHeight + 8) })
        ForEach(this.paragraphs(), (paragraph: string) => {
          Text(paragraph)
            .fontSize(this.scaled(this.layout.fontSize))
            .lineHeight(this.scaled(this.layout.fontSize * 1.17 + this.layout.lineHeight))
            .letterSpacing(this.scaled(this.layout.letterSpacing))
            .fontColor(ThemeRuntime.readerTextColor(this.appDarkMode))
            .textAlign(this.bodyAlign())
            .width('100%')
            .margin({ bottom: this.scaled(this.layout.paragraphSpacing) })
        }, (paragraph: string, index: number) => `${index}_${paragraph.length}`)
      }
      .alignItems(HorizontalAlign.Start)
      .width(this.scaled(Math.max(24, this.screen().width - this.layout.marginLeft - this.layout.marginRight)))
      .height(this.scaled(Math.max(24, this.screen().height - this.bodyTop() - this.bodyBottom())))
      .position({ x: this.scaled(this.layout.marginLeft), y: this.scaled(this.bodyTop()) })
      .clip(true)

      if (this.headerVisible()) {
        Column() {
          this.infoRow([this.info().headerLeft, this.info().headerCenter, this.info().headerRight],
            this.info().headerFontSize)
        }
        .position({ x: 0, y: this.scaled(this.statusHeight()) })
      }
      if (this.layout.footerEnabled) {
        Column() {
          this.infoRow([this.info().footerLeft, this.info().footerCenter, this.info().footerRight],
            this.info().footerFontSize)
        }
        .position({ x: 0, y: this.scaled(this.screen().height - 8 - this.info().footerFontSize * 1.4) })
      }
    }
    .width(this.scaled(this.screen().width))
    .height(this.scaled(this.screen().height))
    .borderRadius(5)
    .border({ width: 0.5, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
    .backgroundColor(ThemeRuntime.readerBackgroundColor(this.appDarkMode))
    .clip(true)
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no-hide-descendants')
  }
}
