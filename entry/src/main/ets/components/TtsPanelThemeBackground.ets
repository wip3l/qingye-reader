import { image } from '@kit.ImageKit';
import { TtsPanelThemeStyle, TtsPanelThemeStyles } from '../theme/TtsPanelThemeStyles';
import { TtsPanelArtworkCache } from '../utils/TtsPanelArtworkCache';

/**
 * Themed background of the TTS / audiobook player panel.
 *
 * A top-anchored scene sits on its own sky gradient and dissolves into the
 * opaque panel colour, so the controls below always rest on a calm surface
 * whatever the window's aspect ratio. Also used at pane size by the theme
 * previews.
 */
@Component
export struct TtsPanelThemeBackground {
  @Prop themeId: string = '';
  @Prop darkMode: boolean = false;
  /** 朗读面板用预解码好的插画（见 TtsPanelArtworkCache）；主题预览按原地址加载。 */
  @Prop useArtworkCache: boolean = false;
  /** 主题编辑页的素材版本：包里的颜色不是状态变量，改色后靠它重新取样式。 */
  @Prop revision: number = 0;
  @StorageProp('ttsPanelArtworkRevision') artworkRevision: number = 0;

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.style().surfaceColor)

      // 没有插画的主题（简约）整块就是面板底色。
      if (this.style().artwork) {
        Stack({ alignContent: Alignment.Bottom }) {
          if (this.cachedArtwork()) {
            Image(this.cachedArtwork() as image.PixelMap)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Fill)
              .draggable(false)
          } else {
            Image(this.style().artwork)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Fill)
              .syncLoad(true)
              .draggable(false)
          }
          Column()
            .width('100%')
            .height('50%')
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [[this.transparent(this.style().surfaceColor), 0], [this.style().surfaceColor, 1]]
            })
        }
        .width('100%')
        .aspectRatio(TtsPanelThemeStyles.ARTWORK_ASPECT_RATIO)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[this.style().skyColor, 0], [this.style().surfaceColor, 1]]
        })
      }

      Column() {
        Blank()
          .layoutWeight(1)
        Column()
          .width('100%')
          .height('42%')
          .radialGradient({
            center: ['50%', '100%'],
            radius: '70%',
            colors: [[this.style().glowColor, 0], [this.transparent(this.style().glowColor), 1]]
          })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  cachedArtwork(): image.PixelMap | undefined {
    // 读一下版本号：缓存换图后重新取。
    if (!this.useArtworkCache || this.artworkRevision < 0) return undefined;
    return TtsPanelArtworkCache.get(this.style().artwork) ?? undefined;
  }

  style(): TtsPanelThemeStyle {
    if (this.revision < 0) return TtsPanelThemeStyles.resolve('', this.darkMode);
    return TtsPanelThemeStyles.resolve(this.themeId, this.darkMode);
  }

  // Fading to the same hue avoids the grey fringe a plain transparent stop produces.
  transparent(color: string): string {
    return `#00${color.substring(color.length - 6)}`;
  }
}
