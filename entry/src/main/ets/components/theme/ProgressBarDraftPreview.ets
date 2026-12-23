import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppSpacing } from '../../theme/AppSpacing';
import { ProgressBarLook, ProgressSliderDefaults, ProgressSliderModifier, ThemeProgressBar } from '../../theme/ThemeProgressBar';
import { ThemePackageProgressBar } from '../../theme/share/ThemePackageFormat';
import { ProgressTrackImages } from '../common/ProgressTrackImages';

/** 正在编辑的进度条：按阅读页跳转条的样子画，可以拖。不看当前主题。 */
@Component
export struct ProgressBarDraftPreview {
  @Prop bar: ThemePackageProgressBar = new ThemePackageProgressBar();
  /** 方案里还没设过进度条时为 false，按系统原样画。 */
  @Prop hasBar: boolean = true;
  @Prop dark: boolean = false;
  /** 没设已读颜色时跟的强调色。 */
  @Prop accentColor: string = '#007DFF';
  @State private value: number = 46;
  mapUri: (path: string) => string = (path: string): string => path;

  private look(): ProgressBarLook | null {
    return this.hasBar ? ThemeProgressBar.fromSource(this.bar, this.dark, this.mapUri) : null;
  }

  private trackLook(): ProgressBarLook | null {
    const look = this.look();
    return look && look.hasTrackImage() ? look : null;
  }

  private slider(): ProgressSliderModifier {
    const defaults = new ProgressSliderDefaults();
    defaults.thickness = 4;
    defaults.trackColor = this.dark ? '#33FFFFFF' : '#1F000000';
    defaults.selectedColor = this.accentColor;
    defaults.blockColor = '#FFFFFF';
    defaults.blockBorderColor = this.accentColor;
    defaults.blockBorderWidth = 2;
    defaults.blockSize = 18;
    return ThemeProgressBar.sliderFor(this.look(), 3, defaults);
  }

  build() {
    Stack() {
      if (this.trackLook() !== null) {
        ProgressTrackImages({
          look: this.trackLook() as ProgressBarLook,
          fraction: this.value / 100,
          inset: ((this.trackLook() as ProgressBarLook).hasThumbImage ?
            (this.trackLook() as ProgressBarLook).thumbWidth : 18) / 2
        })
      }
      Slider({ value: this.value, min: 0, max: 100, step: 1 })
        .width('100%')
        .height(44)
        .attributeModifier(this.slider())
        .accessibilityText('进度条预览')
        .onChange((value: number) => {
          this.value = value;
        })
    }
    .width('100%')
    .height(44)
    .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.dark ? '#1E2124' : '#F7F5F0')
  }
}
