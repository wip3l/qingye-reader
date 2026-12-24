import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';

/** 窗口矮于这个高度（手机横屏）时收紧，给评论多留地方。 */
const COMPACT_HEIGHT: number = 420;
const CLOSE_SIZE: number = 44;

/** 宽窗口里评论面板的顶部：条数、点开的那段原文和关闭按钮。面板会盖住一部分正文，原文在这里还能看到。 */
@Component
export struct ReaderCommentSheetHeader {
  @Prop title: string = '段评';
  @Prop quote: string = '';
  @Prop dark: boolean = false;
  /** 靠右的侧栏上面没有拖动条，要多留一点。 */
  @Prop topGap: number = 0;
  @Prop windowHeight: number = 0;
  onClose: () => void = (): void => {};

  private compact(): boolean {
    return this.windowHeight > 0 && this.windowHeight < COMPACT_HEIGHT;
  }

  build() {
    Row({ space: AppSpacing.LG }) {
      Column({ space: AppSpacing.XXS }) {
        Text(this.title)
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.quote) {
          Text(this.quote)
            .fontSize(AppFontSize.BODY)
            .lineHeight(21)
            .fontColor(ThemeRuntime.subTextColor(this.dark))
            .maxLines(this.compact() ? 1 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Stack() {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(18)
          .fontColor([ThemeRuntime.primaryTextColor(this.dark)])
      }
      .width(CLOSE_SIZE)
      .height(CLOSE_SIZE)
      .borderRadius(CLOSE_SIZE / 2)
      .backgroundColor(ThemeRuntime.softFillColor(this.dark))
      .id('reader_comment_sheet_close')
      .accessibilityText('关闭评论')
      .onClick(() => this.onClose())
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: AppSpacing.XXXL, right: AppSpacing.XXL, top: AppSpacing.MD + (this.compact() ? 0 : this.topGap),
      bottom: this.compact() ? AppSpacing.MD : AppSpacing.LG })
    .border({ width: { bottom: 0.5 }, color: ThemeRuntime.hairlineColor(this.dark) })
  }
}
