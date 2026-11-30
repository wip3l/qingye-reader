import { ReaderMaterialPanel } from './ReaderFloatingMaterialBar';

/**
 * 阅读菜单里浮在底栏上方的圆形快捷钮（朗读、自动滚动）。
 * 与亮度快速调整条用同一种材质底座，内容内缩一圈露出系统材质的细光边，在正文上更容易看出轮廓。
 */
@Component
export struct ReaderQuickActionButton {
  static readonly SIZE: number = 48;
  @Prop icon: Resource = $r('sys.symbol.waveform_1');
  @Prop iconColor: ResourceColor = '#18191C';
  @Prop darkMode: boolean = false;
  @Prop panelColor: string = '';
  @Prop accessibilityLabel: string = '';
  onTap: () => void = (): void => {};

  build() {
    ReaderMaterialPanel({
      panelWidth: ReaderQuickActionButton.SIZE, panelHeight: ReaderQuickActionButton.SIZE,
      cornerRadius: ReaderQuickActionButton.SIZE / 2,
      darkMode: this.darkMode, fallbackColor: this.panelColor
    }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph(this.icon)
          .fontSize(22)
          .fontWeight(FontWeight.Medium)
          .fontColor([this.iconColor])
      }
      .width('100%').height('100%').padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText(this.accessibilityLabel)
      .onClick((): void => this.onTap())
    }
  }
}
