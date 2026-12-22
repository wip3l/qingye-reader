import { AppFontSize } from '../../theme/AppFontSize';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { ReaderMaterialPanel } from './ReaderFloatingMaterialBar';

/**
 * 开书时书库里的进度比本机靠后，停在页脚上方的提示胶囊：点“跳过去”跳到那个位置，× 表示不要。
 * 不挡正文、不拦翻页，过一会儿由阅读页收起。取进度、换算位置、跳转都由阅读页负责。
 */
@Component
export struct ReaderRemoteProgressCapsule {
  static readonly WIDTH: number = 308;
  static readonly HEIGHT: number = 52;

  /** 如“书库里读到 62%”。 */
  @Prop title: string = '';
  /** 如“约第 31 章 · Kindle”。 */
  @Prop detail: string = '';
  @Prop darkMode: boolean = false;
  @Prop panelColor: ResourceColor = '#FFFFFF';
  @Prop textColor: ResourceColor = '#E6000000';
  @Prop subTextColor: ResourceColor = '#99000000';
  @Prop accentColor: ResourceColor = '#3A7BD5';
  onJump: () => void = (): void => {};
  onClose: () => void = (): void => {};

  build() {
    ReaderMaterialPanel({
      panelWidth: ReaderRemoteProgressCapsule.WIDTH,
      panelHeight: ReaderRemoteProgressCapsule.HEIGHT,
      cornerRadius: ReaderRemoteProgressCapsule.HEIGHT / 2,
      darkMode: this.darkMode,
      fallbackColor: this.panelColor
    }) {
      this.capsuleBody()
    }
  }

  @Builder
  capsuleBody() {
    Row() {
      SymbolGlyph($r('sys.symbol.icloud'))
        .fontSize(20)
        .fontColor([this.accentColor])
        .margin({ left: 16, right: 10 })
      Column({ space: 1 }) {
        Text(this.title)
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.detail) {
          Text(this.detail)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .accessibilityGroup(true)

      Button('跳过去', { type: ButtonType.Capsule, stateEffect: true })
        .height(34)
        .padding({ left: 14, right: 14 })
        .margin({ left: 8 })
        .fontSize(AppFontSize.BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.onFillColor(this.accentColor))
        .backgroundColor(this.accentColor)
        .accessibilityText(`跳到${this.title}`)
        .onClick(() => this.onJump())

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(15)
          .fontColor([this.subTextColor])
      }
      .width(32)
      .height(32)
      .margin({ left: 2, right: 8 })
      .backgroundColor(Color.Transparent)
      .accessibilityText('不跳，留在这里')
      .onClick(() => this.onClose())
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Center)
  }
}
