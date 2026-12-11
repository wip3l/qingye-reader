import { ProgressBarLook, ThemeProgressBar } from '../../theme/ThemeProgressBar';

/**
 * 主题进度条的轨道图（C 层）：铺在系统 Slider 底下，Slider 自己的轨道设成透明只管手势。
 * 已读段、未读段各按轨道高度左右平铺，起点、终点的小饰物压在两端。inset 是滑块半宽，系统轨道从这里开始。
 */
@Component
export struct ProgressTrackImages {
  @Prop look: ProgressBarLook = new ProgressBarLook();
  /** 已读比例 0–1。 */
  @Prop fraction: number = 0;
  @Prop inset: number = 9;

  build() {
    Stack() {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          if (this.look.hasTrackRest) {
            Row()
              .width('100%')
              .height(this.look.trackHeight)
              .backgroundImage(this.look.trackRest, ImageRepeat.X)
              .backgroundImageSize({ width: this.look.trackRestWidth, height: this.look.trackHeight })
          }
          if (this.look.hasTrackFill) {
            Row()
              .width(`${Math.max(0, Math.min(1, this.fraction)) * 100}%`)
              .height(this.look.trackHeight)
              .backgroundImage(this.look.trackFill, ImageRepeat.X)
              .backgroundImageSize({ width: this.look.trackFillWidth, height: this.look.trackHeight })
          }
        }
        .layoutWeight(1)
        .height(this.look.trackHeight)
        .clip(true)
      }
      .width('100%')
      .padding({ left: this.inset, right: this.inset })

      if (this.look.hasTrackStart || this.look.hasTrackEnd) {
        Row() {
          if (this.look.hasTrackStart) {
            Image(this.look.trackStart)
              .width(this.look.trackStartWidth)
              .height(ThemeProgressBar.endHeight(this.look))
              .objectFit(ImageFit.Contain)
          }
          Blank().layoutWeight(1)
          if (this.look.hasTrackEnd) {
            Image(this.look.trackEnd)
              .width(this.look.trackEndWidth)
              .height(ThemeProgressBar.endHeight(this.look))
              .objectFit(ImageFit.Contain)
          }
        }
        .width('100%')
        .padding({
          left: Math.max(0, this.inset - this.look.trackStartWidth / 2),
          right: Math.max(0, this.inset - this.look.trackEndWidth / 2)
        })
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
