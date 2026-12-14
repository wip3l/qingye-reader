import { LengthMetrics } from '@kit.ArkUI';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { BACKDROP_FILL_TEXTURES, backdropFillTextureName } from '../../theme/share/ThemePackageFormat';
import { AdaptiveColorPicker } from '../AdaptiveColorPicker';
import { BackdropFillLayer } from '../home/BackdropFillLayer';

/** 浅色、深色各七个常用底色（米白、雾蓝、藕粉、豆青、牛皮纸、灰蓝、缁胭）。 */
const LIGHT_FILL_PRESETS: string[] = ['#F3EEE4', '#E6ECF0', '#EEE2DE', '#E2E9DD', '#F1E4CC', '#DCE2EE', '#E0CDCF'];
const DARK_FILL_PRESETS: string[] = ['#1D1E21', '#1C2730', '#2A2220', '#212820', '#2B251D', '#1A2032', '#3C2629'];

/**
 * 纯色背景的编辑控件：底色（常用色加自定义，带透明度）、纹理（无加内置几种，格子里按当前底色预览）、纹理强度。
 * 书架设置 › 书架背景和主题编辑器的书架背景、页签顶部背景共用。只管显示和回调，存哪里由调用方定。
 * 强度滑条拖动途中 commit 为 false（只预览），松手为 true。
 */
@Component
export struct BackdropFillEditor {
  @Prop color: string = '#F3EEE4';
  @Prop texture: string = '';
  @Prop strength: number = 60;
  /** 编辑的是深色那套：决定常用色给哪一组。 */
  @Prop editDark: boolean = false;
  @Prop appDarkMode: boolean = false;
  @Prop accentColor: string = '#007DFF';
  onColorChange: (color: string) => void = (_color: string): void => {};
  onTextureChange: (texture: string) => void = (_texture: string): void => {};
  onStrengthChange: (strength: number, commit: boolean) => void = (_strength: number, _commit: boolean): void => {};

  build() {
    Column() {
      Column({ space: AppSpacing.MD }) {
        Row() {
          Text(`底色 · ${this.editDark ? '深色' : '浅色'}`)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.primaryTextColor())
          Blank()
          Text('可带透明度')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
        .width('100%')
        Row({ space: AppSpacing.MD }) {
          ForEach(this.presets(), (preset: string) => {
            this.presetSwatch(preset)
          }, (preset: string) => preset)
        }
        .width('100%')
        AdaptiveColorPicker({
          value: this.color,
          placeholder: this.color,
          appDarkMode: this.appDarkMode,
          accentColor: this.accentColor,
          allowAlpha: true,
          optionTitle: '自定义颜色',
          onColorChange: (color: string) => this.onColorChange(color)
        })
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.XS })

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.appDarkMode))
        .width('calc(100% - 32vp)')

      Column({ space: AppSpacing.MD }) {
        Text('纹理')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(10), cross: LengthMetrics.vp(10) } }) {
          ForEach(this.textures(), (texture: string) => {
            this.textureTile(texture)
          }, (texture: string) => `tex_${texture}`)
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })

      if (this.texture) {
        Divider()
          .strokeWidth(0.5)
          .color(ThemeRuntime.hairlineColor(this.appDarkMode))
          .width('calc(100% - 32vp)')
        Column({ space: AppSpacing.XS }) {
          Row() {
            Text('纹理强度')
              .fontSize(AppFontSize.BODY_LARGE)
              .fontColor(this.primaryTextColor())
            Blank()
            Text('调低更素净')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
          }
          .width('100%')
          Row({ space: AppSpacing.MD }) {
            Slider({ value: this.strength, min: 0, max: 100, step: 1 })
              .layoutWeight(1)
              .height(36)
              .selectedColor(this.accentColor)
              .blockColor(this.accentColor)
              .trackColor(this.appDarkMode ? '#33FFFFFF' : '#1F000000')
              .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
              .accessibilityText('纹理强度')
              .onChange((next: number, mode: SliderChangeMode) => {
                this.onStrengthChange(Math.round(next), mode === SliderChangeMode.End || mode === SliderChangeMode.Click);
              })
            Text(`${this.strength}%`)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .width(36)
              .textAlign(TextAlign.End)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.SM })
      }
    }
    .width('100%')
  }

  @Builder
  presetSwatch(preset: string) {
    Stack() {
      Row()
        .width(28)
        .height(28)
        .borderRadius(14)
        .backgroundColor(preset)
        .border({ width: 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
    }
    .width(36)
    .height(36)
    .borderRadius(18)
    .border({ width: 2, color: this.sameColor(preset) ? this.accentColor : Color.Transparent })
    .onClick(() => this.onColorChange(preset))
    .accessibilityText(`底色 ${preset}`)
    .accessibilitySelected(this.sameColor(preset))
  }

  @Builder
  textureTile(texture: string) {
    Column({ space: AppSpacing.XS }) {
      Stack() {
        BackdropFillLayer({ color: this.color, texture: texture, strength: Math.max(this.strength, 40) })
          .width('100%')
          .height('100%')
      }
      .width(46)
      .height(46)
      .borderRadius(10)
      .clip(true)
      .border({
        width: this.texture === texture ? 2 : 0.5,
        color: this.texture === texture ? this.accentColor : ThemeRuntime.hairlineColor(this.appDarkMode)
      })
      Text(backdropFillTextureName(texture))
        .fontSize(AppFontSize.MICRO)
        .fontColor(this.texture === texture ? this.accentColor : this.subTextColor())
        .maxLines(1)
    }
    .width(52)
    .onClick(() => this.onTextureChange(texture))
    .accessibilityText(`纹理 ${backdropFillTextureName(texture)}`)
    .accessibilitySelected(this.texture === texture)
  }

  presets(): string[] {
    return this.editDark ? DARK_FILL_PRESETS : LIGHT_FILL_PRESETS;
  }

  textures(): string[] {
    return [''].concat(BACKDROP_FILL_TEXTURES);
  }

  sameColor(preset: string): boolean {
    return preset.toUpperCase() === (this.color || '').toUpperCase();
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }
}
