import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';

/**
 * 浅色、深色的来源不一样时放在来源选择下面的一行：左边说另一种模式现在用什么，右边点一下把它也改成当前这种。
 * 书架设置 › 书架背景和主题编辑器的书架背景、页签顶部背景共用。左右边距由调用方给。
 */
@Component
export struct OtherModeSourceRow {
  /** 正在编辑的是深色：这一行说的就是浅色。 */
  @Prop editDark: boolean = false;
  @Prop otherLabel: string = '';
  @Prop currentLabel: string = '';
  @Prop subTextColor: string = '#99000000';
  @Prop accentColor: string = '#007DFF';
  onApply: () => void = (): void => {};

  build() {
    Row({ space: AppSpacing.MD }) {
      Text(`${this.otherName()}现在是${this.otherLabel}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .layoutWeight(1)
      Text(`也改成${this.currentLabel}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.accentColor)
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
    .onClick(() => this.onApply())
    .accessibilityText(`${this.otherName()}现在是${this.otherLabel}，点按也改成${this.currentLabel}`)
  }

  otherName(): string {
    return this.editDark ? '浅色' : '深色';
  }
}
