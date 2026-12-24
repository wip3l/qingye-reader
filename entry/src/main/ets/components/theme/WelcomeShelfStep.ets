import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeColorTokens, ThemePack } from '../../theme/ThemeModels';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { HexColor } from '../../utils/HexColor';
import { ShelfLayoutMini } from './ShelfLayoutMini';
import { ThemeDetailScene } from './ThemeDetailScene';

/** 预览按这个宽度排版再整体缩小，和选主题那一步相同。 */
const SCENE_WIDTH: number = 360;
const SCENE_TOP_INSET: number = 28;
/** 预览的高宽比：竖屏放得下就尽量大，屏幕矮时截掉下半截。 */
const PREVIEW_RATIO: number = 2.167;
const PREVIEW_RATIO_MIN: number = 1.576;
const PREVIEW_HEIGHT_MIN: number = 220;
const PREVIEW_RADIUS: number = 24;
const WIDE_PREVIEW_MAX: number = 320;
const WIDE_ROW_HEIGHT: number = 88;
const MINI_GAP: number = 8;
const RING_GAP: number = 2.5;
const RING_WIDTH: number = 2;
const BUTTON_HEIGHT: number = 48;

class ShelfLayoutOption {
  id: string;
  title: string;
  note: string;

  constructor(id: string, title: string, note: string) {
    this.id = id;
    this.title = title;
    this.note = note;
  }
}

const SHELF_LAYOUT_OPTIONS: ShelfLayoutOption[] = [
  new ShelfLayoutOption('companion', '陪伴', '打开就能接着读，还有一张阅读小记'),
  new ShelfLayoutOption('tile', '平铺', '一排排封面，一眼认出想看的书'),
  new ShelfLayoutOption('bookcase', '书柜', '书脊立在搁板上，点一本抽出来看'),
  new ShelfLayoutOption('loose', '宽松', '列表带最新章节和更新时间，适合追更'),
  new ShelfLayoutOption('compact', '紧凑', '列表排得密，一屏能放最多本')
];

/** 首次启动的第二步：挑书架布局。大预览用刚选的主题画，点小样换布局；这里只选，应用由 pages/ThemeWelcome 做。 */
@Component
export struct WelcomeShelfStep {
  @Prop themePack: ThemePack = new ThemePack();
  @Prop homeBackdropThemeId: string = '';
  @Prop progressBarThemeId: string = '';
  @Prop dark: boolean = false;
  @Prop wide: boolean = false;
  @Prop viewportHeight: number = 0;
  /** 竖屏时内容列的宽度；宽屏时是左右两栏合起来的宽度。 */
  @Prop contentWidth: number = 0;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop applying: boolean = false;
  /** 主题已经在主题库里换上时，没有上一步可退。 */
  @Prop canGoBack: boolean = true;
  @Link layout: string;
  onBack: () => void = (): void => {};
  onDone: () => void = (): void => {};

  colors(): ThemeColorTokens {
    return this.dark ? this.themePack.dark.colors : this.themePack.light.colors;
  }

  note(): string {
    return SHELF_LAYOUT_OPTIONS.find((option: ShelfLayoutOption): boolean => option.id === this.layout)?.note ?? '';
  }

  /** 预览之外的内容（标题、说明、小样、按钮）占掉多少高度，剩下的给预览。 */
  previewMaxHeight(): number {
    const around = this.wide ? 0 : 38 + 24 + 18 + AppSpacing.XL + 20 + 14 + this.miniHeight() + MINI_GAP + 18 +
      AppSpacing.LG * 2 + BUTTON_HEIGHT;
    return Math.max(PREVIEW_HEIGHT_MIN, this.viewportHeight - this.topInset - this.bottomInset - around);
  }

  previewWidth(): number {
    const limit = this.wide ? Math.min(WIDE_PREVIEW_MAX, this.contentWidth * 0.4) :
      Math.min(SCENE_WIDTH, this.contentWidth);
    return Math.max(80, Math.min(limit, this.previewMaxHeight() / PREVIEW_RATIO_MIN));
  }

  previewHeight(): number {
    return Math.min(this.previewMaxHeight(), this.previewWidth() * PREVIEW_RATIO);
  }

  previewScale(): number {
    return this.previewWidth() / SCENE_WIDTH;
  }

  miniRatio(): number {
    if (this.wide) return 0.9;
    const count = SHELF_LAYOUT_OPTIONS.length;
    return Math.max(0.5, Math.min(1,
      (this.contentWidth - MINI_GAP * (count - 1)) / count / ShelfLayoutMini.WIDTH));
  }

  miniHeight(): number {
    return ShelfLayoutMini.HEIGHT * this.miniRatio();
  }

  pick(id: string): void {
    if (!this.applying) this.layout = id;
  }

  build() {
    if (this.wide) {
      this.wideContent()
    } else {
      this.tallContent()
    }
  }

  @Builder
  tallContent() {
    Column() {
      Scroll() {
        Column() {
          this.heading()
          this.preview()
          Text(this.note())
            .fontSize(AppFontSize.BODY)
            .lineHeight(20)
            .fontColor(this.colors().subTextColor)
            .textAlign(TextAlign.Center)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: AppSpacing.XL })
          Row() {
            ForEach(SHELF_LAYOUT_OPTIONS, (option: ShelfLayoutOption) => {
              this.miniOption(option)
            }, (option: ShelfLayoutOption) => option.id)
          }
          .width('100%')
          .margin({ top: 14 })
          .justifyContent(FlexAlign.SpaceBetween)
        }
        .width(this.contentWidth)
        .padding({ top: this.topInset, bottom: AppSpacing.LG })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false })
      Column() {
        this.buttons()
      }
      .width(this.contentWidth)
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomInset })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  wideContent() {
    Row() {
      Column() {
        this.heading()
        Scroll() {
          Column({ space: AppSpacing.SM }) {
            ForEach(SHELF_LAYOUT_OPTIONS, (option: ShelfLayoutOption) => {
              this.rowOption(option)
            }, (option: ShelfLayoutOption) => option.id)
          }
          .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .margin({ top: AppSpacing.XL })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false })
        this.buttons()
      }
      .layoutWeight(1)
      .height(this.previewHeight())
      .margin({ right: AppSpacing.XXXL * 2 })
      this.preview()
    }
    .width(this.contentWidth)
    .height('100%')
    .padding({ top: this.topInset, bottom: this.bottomInset })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  heading() {
    Text('再挑一种书架')
      .fontSize(AppFontSize.DISPLAY)
      .fontWeight(FontWeight.Bold)
      .lineHeight(38)
      .fontColor(this.colors().primaryTextColor)
      .width('100%')
    Text('之后随时能在“我的 › 书架设置”里更换')
      .fontSize(AppFontSize.BODY)
      .lineHeight(20)
      .margin({ top: AppSpacing.XS })
      .fontColor(this.colors().subTextColor)
      .width('100%')
  }

  @Builder
  preview() {
    Stack({ alignContent: Alignment.TopStart }) {
      ThemeDetailScene({
        themePack: this.themePack,
        previewDark: this.dark,
        scene: 'shelf',
        shelfLayout: this.layout,
        homeBackdropThemeId: this.homeBackdropThemeId,
        progressBarThemeId: this.progressBarThemeId,
        topInset: SCENE_TOP_INSET,
        showTabBar: false
      })
        .width(SCENE_WIDTH)
        .height(this.previewHeight() / this.previewScale())
        .scale({ x: this.previewScale(), y: this.previewScale(), centerX: 0, centerY: 0 })
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(PREVIEW_RADIUS)
        .border({ width: 1, color: this.colors().dividerColor })
    }
    .width(this.previewWidth())
    .height(this.previewHeight())
    .borderRadius(PREVIEW_RADIUS)
    .clip(true)
    .shadow({ radius: 32, color: this.dark ? '#66000000' : '#1F282014', offsetY: 14 })
    .margin({ top: this.wide ? 0 : 18 })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  miniOption(option: ShelfLayoutOption) {
    Column() {
      Stack() {
        this.mini(option)
        // 选中的在外面多一圈强调色；两圈都常在，只换透明度，小样不会挪动。
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(ShelfLayoutMini.RADIUS * this.miniRatio())
          .border({ width: 1, color: this.colors().dividerColor })
          .opacity(this.layout === option.id ? 0 : 1)
          .hitTestBehavior(HitTestMode.None)
        Column()
          .width(ShelfLayoutMini.WIDTH * this.miniRatio() + (RING_GAP + RING_WIDTH) * 2)
          .height(this.miniHeight() + (RING_GAP + RING_WIDTH) * 2)
          .borderRadius(ShelfLayoutMini.RADIUS * this.miniRatio() + RING_GAP + RING_WIDTH)
          .border({ width: RING_WIDTH, color: this.colors().accentColor })
          .opacity(this.layout === option.id ? 1 : 0)
          .hitTestBehavior(HitTestMode.None)
      }
      .width(ShelfLayoutMini.WIDTH * this.miniRatio())
      .height(this.miniHeight())
      Text(option.title)
        .fontSize(AppFontSize.BODY)
        .lineHeight(18)
        .fontWeight(this.layout === option.id ? FontWeight.Bold : FontWeight.Regular)
        .fontColor(this.layout === option.id ? this.colors().primaryTextColor : this.colors().subTextColor)
        .maxLines(1)
        .margin({ top: MINI_GAP })
    }
    .accessibilityGroup(true)
    .accessibilityText(`${option.title}，${option.note}`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilitySelected(this.layout === option.id)
    .onClick(() => this.pick(option.id))
  }

  @Builder
  rowOption(option: ShelfLayoutOption) {
    Row({ space: AppSpacing.XL }) {
      this.mini(option)
      Column({ space: AppSpacing.XXS }) {
        Text(option.title)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().primaryTextColor)
          .maxLines(1)
        Text(option.note)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.colors().subTextColor)
          .maxLines(2)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph(this.layout === option.id ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
        .fontSize(22)
        .fontColor([this.layout === option.id ? this.colors().accentColor : this.colors().subTextColor])
    }
    .width('100%')
    .height(WIDE_ROW_HEIGHT)
    .padding({ left: AppSpacing.LG, right: AppSpacing.XL })
    .borderRadius(18)
    .backgroundColor(this.layout === option.id ? HexColor.withOpacity(this.colors().accentColor, 0.12) :
      Color.Transparent)
    .accessibilityGroup(true)
    .accessibilityText(`${option.title}，${option.note}`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilitySelected(this.layout === option.id)
    .onClick(() => this.pick(option.id))
  }

  @Builder
  mini(option: ShelfLayoutOption) {
    ShelfLayoutMini({
      layout: option.id,
      dark: this.dark,
      colors: this.colors(),
      coverAssetId: this.themePack.book.coverAssetId,
      ratio: this.miniRatio()
    })
  }

  @Builder
  buttons() {
    Row({ space: AppSpacing.LG }) {
      if (this.canGoBack) {
        Stack() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(20)
            .fontColor([this.colors().primaryTextColor])
        }
        .width(BUTTON_HEIGHT)
        .height(BUTTON_HEIGHT)
        .borderRadius(BUTTON_HEIGHT / 2)
        .backgroundColor(this.colors().inputColor)
        .accessibilityText('返回选主题')
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick(() => this.onBack())
      }
      Text('进入书架')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.onFillColor(this.colors().buttonColor))
        .textAlign(TextAlign.Center)
        .layoutWeight(1)
        .height(BUTTON_HEIGHT)
        .borderRadius(BUTTON_HEIGHT / 2)
        .backgroundColor(this.colors().buttonColor)
        .opacity(this.applying ? 0.6 : 1)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick(() => this.onDone())
    }
    .width('100%')
    .margin({ top: AppSpacing.LG })
  }
}
