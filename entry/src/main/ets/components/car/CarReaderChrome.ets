import { ThemeRuntime } from '../../theme/ThemeRuntime';

/**
 * 车机布局下阅读页的菜单：顶部一条（返回、书名与进度、书签、设置），底部一条大按钮
 * （上一章、目录、朗读、字号、夜间、下一章）。按 1280×720vp 设计、uiScale 缩放，配色跟阅读主题。
 * 只负责画；动作都由阅读页传进来，位置与进出场在阅读页调用处。
 */
@Component
export struct CarReaderChrome {
  @Prop uiScale: number = 1;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop showBottom: boolean = true;
  @Prop dark: boolean = false;
  @Prop iconColor: string = '#1F2329';
  @Prop accent: string = '#2E5A88';
  @Prop bookName: string = '';
  @Prop subtitle: string = '';
  @Prop bookmarked: boolean = false;
  @Prop dayNightIcon: Resource = $r('sys.symbol.moon');
  @Prop dayNightLabel: string = '夜间';
  @Prop canPrevious: boolean = true;
  @Prop canNext: boolean = true;
  @Prop ttsAvailable: boolean = true;
  onBack: () => void = () => {};
  onBookmark: () => void = () => {};
  onSettings: () => void = () => {};
  onPrevious: () => void = () => {};
  onNext: () => void = () => {};
  onToc: () => void = () => {};
  onTts: () => void = () => {};
  onTypography: () => void = () => {};
  onDayNight: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.topBar()
      }
      .width('100%')
      .padding({ top: this.topInset + 21 * this.uiScale, left: 32 * this.uiScale, right: 32 * this.uiScale })
      .position({ x: 0, y: 0 })
      .hitTestBehavior(HitTestMode.Transparent)
      if (this.showBottom) {
        Column() {
          this.bottomBar()
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ bottom: this.bottomInset + 21 * this.uiScale })
        .position({ x: 0, y: '100%' })
        .translate({ y: '-100%' })
        .hitTestBehavior(HitTestMode.Transparent)
        .transition(TransitionEffect.translate({ y: this.bottomInset + 130 * this.uiScale })
          .combine(TransitionEffect.OPACITY).animation({ duration: 240, curve: Curve.Friction }))
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  topBar() {
    Row({ space: 11 * this.uiScale }) {
      this.iconButton(() => $r('sys.symbol.chevron_left'), () => '返回', () => this.onBack())
      Column({ space: 3 * this.uiScale }) {
        Text(this.bookName)
          .fontSize(20 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.iconColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitle)
          .fontSize(13 * this.uiScale)
          .fontColor(this.iconColor)
          .opacity(0.68)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      this.iconButton(() => this.bookmarked ? $r('sys.symbol.bookmark_fill') : $r('sys.symbol.bookmark'),
        () => this.bookmarked ? '删除书签' : '添加书签', () => this.onBookmark(), () => this.bookmarked)
      this.iconButton(() => $r('sys.symbol.gearshape'), () => '阅读设置', () => this.onSettings())
    }
    .width('100%')
    .height(75 * this.uiScale)
    .padding({ left: 11 * this.uiScale, right: 11 * this.uiScale })
    .borderRadius(27 * this.uiScale)
    .backgroundColor(this.barColor())
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    .shadow({ radius: 32 * this.uiScale, color: this.dark ? '#59000000' : '#33283446', offsetY: 16 * this.uiScale })
  }

  @Builder
  bottomBar() {
    Row() {
      this.textButton(() => $r('sys.symbol.chevron_left'), () => '上一章', () => this.canPrevious, () => this.onPrevious())
      this.textButton(() => $r('sys.symbol.list_bullet'), () => '目录', () => true, () => this.onToc())
      Row({ space: 9 * this.uiScale }) {
        SymbolGlyph($r('sys.symbol.headphones'))
          .fontSize(27 * this.uiScale)
          .fontColor([ThemeRuntime.onFillColor(this.accent)])
        Text('朗读')
          .fontSize(20 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeRuntime.onFillColor(this.accent))
      }
      .width(187 * this.uiScale)
      .height(64 * this.uiScale)
      .borderRadius(32 * this.uiScale)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.accent)
      .shadow({ radius: 19 * this.uiScale, color: '#552E5A88', offsetY: 10 * this.uiScale })
      .opacity(this.ttsAvailable ? 1 : 0.4)
      .enabled(this.ttsAvailable)
      .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.95 })
      .accessibilityText('朗读')
      .onClick(() => this.onTts())
      this.textButton(() => $r('sys.symbol.textformat'), () => '字号', () => true, () => this.onTypography())
      this.textButton(() => this.dayNightIcon, () => this.dayNightLabel, () => true, () => this.onDayNight())
      this.textButton(() => $r('sys.symbol.chevron_right'), () => '下一章', () => this.canNext, () => this.onNext())
    }
    .width(827 * this.uiScale)
    .constraintSize({ maxWidth: '96%' })
    .height(91 * this.uiScale)
    .padding({ left: 16 * this.uiScale, right: 16 * this.uiScale })
    .justifyContent(FlexAlign.SpaceBetween)
    .borderRadius(32 * this.uiScale)
    .backgroundColor(this.barColor())
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    .shadow({ radius: 32 * this.uiScale, color: this.dark ? '#59000000' : '#33283446', offsetY: 16 * this.uiScale })
  }

  /** 图标、文字、可用与高亮都传取值函数：按值传进 @Builder 的参数不会随状态刷新。 */
  @Builder
  iconButton(icon: () => Resource, label: () => string, action: () => void, active: () => boolean = () => false) {
    Stack() {
      SymbolGlyph(icon())
        .fontSize(27 * this.uiScale)
        .fontColor([active() ? this.accent : this.iconColor])
    }
    .width(59 * this.uiScale)
    .height(59 * this.uiScale)
    .borderRadius(30 * this.uiScale)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(label())
    .onClick(action)
  }

  @Builder
  textButton(icon: () => Resource, label: () => string, enabled: () => boolean, action: () => void) {
    Column({ space: 6 * this.uiScale }) {
      SymbolGlyph(icon())
        .fontSize(27 * this.uiScale)
        .fontColor([this.iconColor])
      Text(label())
        .fontSize(15 * this.uiScale)
        .fontColor(this.iconColor)
        .maxLines(1)
    }
    .constraintSize({ minWidth: 80 * this.uiScale })
    .height(72 * this.uiScale)
    .padding({ left: 6 * this.uiScale, right: 6 * this.uiScale })
    .justifyContent(FlexAlign.Center)
    .borderRadius(20 * this.uiScale)
    .opacity(enabled() ? 1 : 0.35)
    .enabled(enabled())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(label())
    .onClick(action)
  }

  barColor(): string {
    return this.dark ? '#D92A2C30' : '#DBFFFFFF';
  }
}
