import { ProgressBarLook, ProgressSliderDefaults, ProgressSliderModifier, ThemeProgressBar } from '../../theme/ThemeProgressBar';
import { ProgressTrackImages } from '../common/ProgressTrackImages';

/**
 * 主题预览里的一条进度条：按指定主题（而不是当前主题）的样子画，套的样式和听书、阅读页跳转条是同一份。
 * tier 同 ProgressSliderModifier：2 用颜色与滑块图，3 再铺轨道图。
 */
@Component
export struct ThemeProgressSample {
  @Prop themeId: string = '';
  @Prop dark: boolean = false;
  @Prop tier: number = 2;
  /** 主题没给颜色时用的已读色、未读色。 */
  @Prop accentColor: string = '#007DFF';
  @Prop trackColor: string = '#1F000000';
  @Prop interactive: boolean = true;
  /** 编辑器的素材版本：包里的进度条不是状态变量，改完靠它重新取。 */
  @Prop revision: number = 0;
  /** 0–100，拖动后经 onValueChange 交给宿主记住。 */
  @Prop value: number = 0;
  onValueChange: (value: number) => void = (_value: number): void => {};

  private slider(): ProgressSliderModifier {
    const defaults = new ProgressSliderDefaults();
    defaults.trackColor = this.trackColor;
    defaults.selectedColor = this.accentColor;
    if (this.tier >= 3) {
      // 同 ReaderQuickJumpContent.sliderLook。
      defaults.thickness = 4;
      defaults.blockColor = this.dark ? '#191B1F' : '#FFFFFF';
      defaults.blockBorderColor = this.accentColor;
      defaults.blockBorderWidth = 2;
      defaults.blockSize = 18;
    }
    return ThemeProgressBar.sliderOf(this.themeId, this.tier, this.dark, defaults, this.revision);
  }

  private trackLook(): ProgressBarLook | null {
    if (this.tier < 3 || this.revision < 0) return null;
    const look = ThemeProgressBar.lookOf(this.themeId, this.dark);
    return look && look.hasTrackImage() ? look : null;
  }

  build() {
    Stack() {
      if (this.trackLook() !== null) {
        ProgressTrackImages({
          look: this.trackLook() ?? new ProgressBarLook(),
          fraction: this.value / 100,
          inset: (this.trackLook()?.hasThumbImage ? (this.trackLook()?.thumbWidth ?? 18) : 18) / 2
        })
      }
      Slider({ value: this.value, min: 0, max: 100, step: 0.1, style: SliderStyle.OutSet })
        .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
        .width('100%')
        .height(40)
        .attributeModifier(this.slider())
        .showSteps(false)
        .accessibilityText('进度条预览')
        .onChange((value: number) => {
          this.value = value;
          this.onValueChange(value);
        })
    }
    .width('100%')
    .height(40)
    .hitTestBehavior(this.interactive ? HitTestMode.Default : HitTestMode.None)
  }
}
