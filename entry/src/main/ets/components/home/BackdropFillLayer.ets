import { HexColor } from '../../utils/HexColor';

/** 纹理平铺的边长（vp）。素材是 256 像素的可平铺小图，3 倍屏上放大约 1.5 倍，纹理本身是柔的看不出来。 */
export const BACKDROP_TEXTURE_TILE: number = 128;

/** 内置纹理（ThemePackageFormat 的 BACKDROP_FILL_TEXTURES）对应的素材；空串或不认得时为 null。 */
export function backdropTextureResource(texture: string): Resource | null {
  switch (texture) {
    case 'xuan':
      return $r('app.media.shelf_texture_xuan');
    case 'kraft':
      return $r('app.media.shelf_texture_kraft');
    case 'linen':
      return $r('app.media.shelf_texture_linen');
    case 'water':
      return $r('app.media.shelf_texture_water');
    case 'crumple':
      return $r('app.media.shelf_texture_crumple');
    case 'grain':
      return $r('app.media.shelf_texture_grain');
    case 'twill':
      return $r('app.media.shelf_texture_twill');
    default:
      return null;
  }
}

/**
 * 只铺颜色的背景：底色上平铺一层纹理。纹理图里亮处是白色、暗处是黑色、中间透明，
 * 按 strength 的不透明度盖上去，任何底色上都只是提亮或压暗，不改色相。铺满父组件。
 */
@Component
export struct BackdropFillLayer {
  @Prop color: string = '#FFFFFF';
  @Prop texture: string = '';
  /** 0~100，纹理层的不透明度。 */
  @Prop strength: number = 60;

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.color)
      if (backdropTextureResource(this.texture) && this.strength > 0) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundImage(backdropTextureResource(this.texture) as Resource, ImageRepeat.XY)
          .backgroundImageSize({ width: BACKDROP_TEXTURE_TILE, height: BACKDROP_TEXTURE_TILE })
          .opacity(Math.min(100, this.strength) / 100)
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}

/** 页签顶部的纯色背景（预览用）：颜色加纹理，上半段保持原色，往下渐渐淡成页面底色。铺满父组件。 */
@Component
export struct BackdropFillFade {
  @Prop color: string = '#FFFFFF';
  @Prop texture: string = '';
  @Prop strength: number = 60;
  @Prop pageColor: string = '#FFFFFF';

  build() {
    Stack({ alignContent: Alignment.Top }) {
      BackdropFillLayer({ color: this.color, texture: this.texture, strength: this.strength })
        .width('100%')
        .height('100%')
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[HexColor.withOpacity(this.pageColor, 0), 0], [HexColor.withOpacity(this.pageColor, 0), 0.45],
            [this.pageColor, 1]]
        })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
