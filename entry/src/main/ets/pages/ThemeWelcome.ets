import { common } from '@kit.AbilityKit';
import { display, router } from '@kit.ArkUI';
import { ThemeDetailScene } from '../components/theme/ThemeDetailScene';
import { ThemeReaderScene } from '../components/theme/ThemeReaderScene';
import { WelcomeShelfStep } from '../components/theme/WelcomeShelfStep';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { BuiltinThemeRegistry } from '../theme/BuiltinThemeRegistry';
import { ThemeAssetRegistry } from '../theme/ThemeAssetRegistry';
import { ThemeColorTokens, ThemeIds, ThemePack } from '../theme/ThemeModels';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppThemeSettingsStore } from '../utils/AppThemeSettingsStore';
import { BookshelfDisplaySettingsStore } from '../utils/BookshelfDisplaySettingsStore';
import { FirstLaunchThemeStore } from '../utils/FirstLaunchThemeStore';
import { FirstThemeApplier } from '../utils/FirstThemeApplier';
import { HdsFeedback } from '../utils/HdsFeedback';
import { HexColor } from '../utils/HexColor';
import { HomeRoute } from '../utils/HomeRoute';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeTrialManager } from '../utils/ThemeTrialManager';

/** 预览按这个宽度排版再整体缩小，字号、间距的比例才和真机上的页面一致。 */
const SCENE_WIDTH: number = 360;
const SCENE_TOP_INSET: number = 28;
/** 预览的高宽比，接近一整屏。屏幕矮放不下时先截掉下半截，截到 MIN 还不够才把整张卡缩小。 */
const CARD_RATIO: number = 2.167;
const CARD_RATIO_MIN: number = 1.6;
const CARD_HEIGHT_MIN: number = 220;
const CARD_RADIUS: number = 20;
/** 选中的那套外面一圈强调色描边，和预览之间留一道缝。 */
const RING_GAP: number = 3;
const RING_WIDTH: number = 2.5;
const PAGE_PADDING: number = 20;
/** 竖屏时内容最宽这么多，平板竖屏上居中。 */
const COLUMN_MAX_WIDTH: number = 640;
const WIDE_PADDING: number = 48;
const WIDE_GAP: number = 48;
const WIDE_COLUMN_MIN: number = 260;
const WIDE_CARD_MAX: number = 300;
/** 卡片下面主题名和一句话说明占的高度。 */
const CARD_LABEL_HEIGHT: number = 56;
const MORE_HEIGHT: number = 72;
const START_HEIGHT: number = 48;
const SPINE_WIDTH: number = 24;

class WelcomeTheme {
  pack: ThemePack;
  note: string;

  constructor(themeId: string, note: string) {
    this.pack = BuiltinThemeRegistry.findById(themeId);
    this.note = note;
  }
}

/** “还有 N 套主题”旁边那排书脊：用各主题的启动插画，高矮不一。 */
class WelcomeSpine {
  themeId: string;
  height: number;

  constructor(themeId: string, height: number) {
    this.themeId = themeId;
    this.height = height;
  }
}

const WELCOME_SPINES: WelcomeSpine[] = [
  new WelcomeSpine(ThemeIds.PLUM_TEA, 54),
  new WelcomeSpine(ThemeIds.MOON_CRANE, 60),
  new WelcomeSpine(ThemeIds.STRAWBERRY_CREAM, 50),
  new WelcomeSpine(ThemeIds.QINGLUAN_WATER, 62),
  new WelcomeSpine(ThemeIds.WARM_PAPER, 52),
  new WelcomeSpine(ThemeIds.STARWISH_MAGIC, 58),
  new WelcomeSpine(ThemeIds.FOREST_MIST, 55)
];

/** 从主题库返回时带的参数：在那里应用了一套主题。 */
class ThemeWelcomeParams {
  themed: boolean = false;
}

/**
 * 首次启动的选择页，两步：
 * 1. 选主题：素笺、简约并排，点哪套整页就换成哪套的颜色，书架和阅读页两边一起切换。
 * 2. 选书架布局：见 WelcomeShelfStep。
 * 什么时候出现见 FirstLaunchThemeStore，选好后做什么见 FirstThemeApplier。
 * 点“进入书架”之前不改应用的设置：页面颜色直接取选中那套的色值，不走 ThemeRuntime 的当前主题。
 * 例外是在主题库里应用过的主题，那时已经换上了，第二步按当前主题画，也没有上一步可退。
 */
@Entry
@Component
struct ThemeWelcomePage {
  @StorageProp('appDarkMode') @Watch('onDarkModeChanged') appDarkMode: boolean = false;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageProp('appThemeId') @Watch('continueIfThemed') appThemeId: string = AppThemeSettingsStore.DEFAULT_THEME_ID;
  @State selectedId: string = ThemeIds.PLAIN_DEFAULT;
  @State scene: string = 'shelf';
  /** theme 或 shelf。 */
  @State step: string = 'theme';
  /** 第二步选中的布局；空串表示还没走到第二步。 */
  @State shelfLayout: string = '';
  /** 在主题库里已经换上的主题；为空时第二步用第一步选中的那套。 */
  @State appliedTheme: ThemePack | null = null;
  @State viewportWidth: number = 0;
  @State viewportHeight: number = 0;
  @State applying: boolean = false;
  private leaving: boolean = false;
  private visible: boolean = false;
  private themes: WelcomeTheme[] = [
    new WelcomeTheme(ThemeIds.PLAIN_DEFAULT, '暖白纸页，远山淡彩'),
    new WelcomeTheme(ThemeIds.MINIMAL, '黑白灰，颜色留给书封')
  ];
  private moreCount: number = Math.max(0, BuiltinThemeRegistry.all().length - this.themes.length);

  aboutToAppear(): void {
    try {
      const screen = display.getDefaultDisplaySync();
      this.viewportWidth = this.getUIContext().px2vp(screen.width);
      this.viewportHeight = this.getUIContext().px2vp(screen.height);
    } catch (e) {
      console.warn('读取屏幕尺寸失败:', e);
    }
  }

  onPageShow(): void {
    this.visible = true;
    this.syncBars();
    this.continueIfThemed();
  }

  onPageHide(): void {
    this.visible = false;
  }

  onBackPress(): boolean {
    if (this.step !== 'shelf' || this.appliedTheme) return this.applying;
    this.backToTheme();
    return true;
  }

  onDarkModeChanged(): void {
    this.syncBars();
    // 自定义方案的部件浅色、深色可以来自不同主题，要按新的模式重新取。
    if (this.appliedTheme) this.showAppliedTheme();
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.colors().pageColor);
  }

  selected(): WelcomeTheme {
    return this.themes.find((theme: WelcomeTheme): boolean => theme.pack.id === this.selectedId) ?? this.themes[0];
  }

  currentPack(): ThemePack {
    return this.appliedTheme ?? this.selected().pack;
  }

  colors(): ThemeColorTokens {
    const pack = this.currentPack();
    return this.appDarkMode ? pack.dark.colors : pack.light.colors;
  }

  /**
   * 默认主题已经在别处换掉了（试用中的不算）：在主题库里应用的，接着选书架布局；
   * 登录后云端同步来的，书架布局也跟着云端，直接进首页。
   */
  continueIfThemed(): void {
    if (!this.visible || this.applying || this.leaving || this.appliedTheme || ThemeTrialManager.isActive() ||
      this.appThemeId === AppThemeSettingsStore.DEFAULT_THEME_ID) return;
    FirstLaunchThemeStore.finish(getContext(this)).catch((): void => {});
    const params = router.getParams() as ThemeWelcomeParams | undefined;
    if (params?.themed !== true && AccountSessionStore.isLoggedIn()) {
      this.enterHome();
      return;
    }
    this.showAppliedTheme();
  }

  async showAppliedTheme(): Promise<void> {
    try {
      const settings = await AppThemeSettingsStore.load(getContext(this));
      this.appliedTheme = settings.themeId === ThemeIds.CUSTOM ?
        AppThemeSettingsStore.customTheme(settings, this.appDarkMode) : BuiltinThemeRegistry.findById(settings.themeId);
      this.openShelfStep();
    } catch (e) {
      console.error('读取刚换上的主题失败:', e);
      this.enterHome();
    }
  }

  /** 布局默认停在当前的（新装机是陪伴；登录后可能已经是云端的），退回第一步再进来保留刚才选的。 */
  openShelfStep(): void {
    if (!this.shelfLayout) {
      this.shelfLayout = BookshelfDisplaySettingsStore.normalizeLayoutMode(
        AppStorage.get<string>('bookshelfLayoutMode') ?? 'companion');
    }
    this.getUIContext().animateTo({ duration: 260, curve: Curve.Friction }, () => {
      this.step = 'shelf';
    });
    this.syncBars();
  }

  backToTheme(): void {
    if (this.applying) return;
    this.getUIContext().animateTo({ duration: 260, curve: Curve.Friction }, () => {
      this.step = 'theme';
    });
  }

  async enterHome(): Promise<void> {
    if (this.leaving) return;
    this.leaving = true;
    try {
      await HomeRoute.restartAtHome(this.getUIContext().getRouter());
    } catch (e) {
      this.leaving = false;
      console.error('从选主题页进入首页失败:', e);
    }
  }

  select(themeId: string): void {
    if (this.applying || themeId === this.selectedId) return;
    this.getUIContext().animateTo({ duration: 300, curve: Curve.Friction }, () => {
      this.selectedId = themeId;
    });
    this.syncBars();
  }

  async start(): Promise<void> {
    if (this.applying || this.leaving) return;
    this.applying = true;
    const context = getContext(this) as common.UIAbilityContext;
    try {
      await FirstThemeApplier.apply(context, this.getUIContext(), this.appliedTheme ? '' : this.selectedId,
        this.shelfLayout);
    } catch (e) {
      // 没换成也不把人挡在门外，先进书架。
      console.error('首次应用主题和书架布局失败:', e);
      HdsFeedback.showToast('没换成，可以在“我的”里再改主题和书架布局');
      FirstLaunchThemeStore.finish(context).catch((): void => {});
    }
    await this.enterHome();
    this.applying = false;
  }

  openStore(): void {
    if (this.applying || this.leaving) return;
    router.pushUrl({ url: 'pages/ThemeSettings', params: { themeId: '', segment: 'store', fromWelcome: true } })
      .catch((e: Error) => console.error('打开主题库失败:', e));
  }

  /** 横屏的平板、展开的折叠屏：左边文字和按钮，右边两张预览。 */
  wide(): boolean {
    return this.viewportWidth >= 600 && this.viewportWidth > this.viewportHeight;
  }

  topInset(): number {
    return this.statusBarHeight + (this.wide() ? AppSpacing.XL : AppSpacing.XXL);
  }

  bottomInset(): number {
    return this.navBarHeight + AppSpacing.XL;
  }

  columnWidth(): number {
    return Math.min(this.viewportWidth, COLUMN_MAX_WIDTH) - PAGE_PADDING * 2;
  }

  cardGap(): number {
    return this.wide() ? 28 : 14;
  }

  /** 预览之外的内容（标题、切换、更多主题、按钮）占掉多少高度，剩下的给预览。 */
  cardMaxHeight(): number {
    const around = this.wide() ? 0 : 38 + 24 + 20 + 40 + 18 + 22 + MORE_HEIGHT + AppSpacing.LG + START_HEIGHT;
    return Math.max(CARD_HEIGHT_MIN,
      this.viewportHeight - this.topInset() - this.bottomInset() - CARD_LABEL_HEIGHT - around);
  }

  cardWidth(): number {
    const limit = this.wide() ?
      Math.min(WIDE_CARD_MAX, (this.viewportWidth - WIDE_PADDING * 2 - WIDE_GAP - WIDE_COLUMN_MIN - this.cardGap()) / 2) :
      (this.columnWidth() - this.cardGap()) / 2;
    return Math.max(80, Math.min(limit, this.cardMaxHeight() / CARD_RATIO_MIN));
  }

  cardHeight(): number {
    return Math.min(this.cardWidth() * CARD_RATIO, this.cardMaxHeight());
  }

  cardScale(): number {
    return this.cardWidth() / SCENE_WIDTH;
  }

  /** 这一行放得下几本书脊：先留够左边文字的位置。 */
  spineCount(): number {
    const width = this.wide() ? this.viewportWidth - WIDE_PADDING * 2 - WIDE_GAP - this.cardWidth() * 2 - this.cardGap() :
      this.columnWidth();
    return Math.max(3, Math.min(WELCOME_SPINES.length, Math.floor((width - 160) / (SPINE_WIDTH + AppSpacing.XXS))));
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.step === 'shelf') {
        this.shelfStep()
      } else {
        this.themeStep()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().pageColor)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.viewportWidth = Number(newArea.width);
      this.viewportHeight = Number(newArea.height);
    })
  }

  @Builder
  themeStep() {
    Column() {
      if (this.wide()) {
        this.wideContent()
      } else {
        this.tallContent()
      }
    }
    .width('100%')
    .height('100%')
    .transition(TransitionEffect.OPACITY)
  }

  @Builder
  shelfStep() {
    Column() {
      WelcomeShelfStep({
        themePack: this.currentPack(),
        homeBackdropThemeId: this.appliedTheme ? ThemeRuntime.homeBackdropThemeId(this.appDarkMode) : this.selectedId,
        progressBarThemeId: this.appliedTheme ? ThemeRuntime.progressBarThemeId(this.appDarkMode) : this.selectedId,
        dark: this.appDarkMode,
        wide: this.wide(),
        viewportHeight: this.viewportHeight,
        contentWidth: this.wide() ? this.viewportWidth - WIDE_PADDING * 2 : this.columnWidth(),
        topInset: this.topInset(),
        bottomInset: this.bottomInset(),
        applying: this.applying,
        canGoBack: !this.appliedTheme,
        layout: this.shelfLayout,
        onBack: (): void => this.backToTheme(),
        onDone: (): void => {
          this.start();
        }
      })
    }
    .width('100%')
    .height('100%')
    .transition(TransitionEffect.OPACITY)
  }

  @Builder
  tallContent() {
    Column() {
      Scroll() {
        Column() {
          this.heading()
          this.sceneSwitch()
          this.cards()
          this.moreEntry()
        }
        .width(this.columnWidth())
        .padding({ top: this.topInset(), bottom: AppSpacing.LG })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false })
      this.nextButton()
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomInset() })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  wideContent() {
    Row({ space: WIDE_GAP }) {
      Column() {
        Scroll() {
          Column() {
            this.heading()
            this.sceneSwitch()
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        this.moreEntry()
        this.nextButton()
      }
      .layoutWeight(1)
      .height(this.cardHeight() + CARD_LABEL_HEIGHT)
      .alignItems(HorizontalAlign.Start)
      this.cards()
    }
    .width('100%')
    .height('100%')
    .padding({ left: WIDE_PADDING, right: WIDE_PADDING, top: this.topInset(), bottom: this.bottomInset() })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  heading() {
    Text('先挑一套主题')
      .fontSize(AppFontSize.DISPLAY)
      .fontWeight(FontWeight.Bold)
      .lineHeight(38)
      .fontColor(this.colors().primaryTextColor)
    Text('之后随时能在“我的 › 主题”里更换')
      .fontSize(AppFontSize.BODY)
      .lineHeight(20)
      .margin({ top: AppSpacing.XS })
      .fontColor(this.colors().subTextColor)
  }

  @Builder
  sceneSwitch() {
    Row() {
      this.sceneTab('shelf', '书架')
      this.sceneTab('reader', '阅读页')
    }
    .height(40)
    .padding(AppSpacing.XXS)
    .margin({ top: AppSpacing.XXL })
    .borderRadius(20)
    .backgroundColor(this.colors().inputColor)
  }

  @Builder
  sceneTab(scene: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.scene === scene ? this.colors().primaryTextColor : this.colors().subTextColor)
      .textAlign(TextAlign.Center)
      .constraintSize({ minWidth: 76 })
      .height('100%')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(18)
      .backgroundColor(this.scene !== scene ? Color.Transparent :
        (this.appDarkMode ? HexColor.withOpacity('#FFFFFF', 0.16) : '#FFFFFF'))
      .shadow(this.scene === scene && !this.appDarkMode ? { radius: 4, color: '#1F000000', offsetY: 1 } :
        { radius: 0, color: Color.Transparent })
      .accessibilityText(`预览${label}`)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilitySelected(this.scene === scene)
      .onClick(() => {
        this.scene = scene;
      })
  }

  @Builder
  cards() {
    Row({ space: this.cardGap() }) {
      ForEach(this.themes, (theme: WelcomeTheme) => {
        this.card(theme)
      }, (theme: WelcomeTheme) => theme.pack.id)
    }
    .margin({ top: this.wide() ? 0 : 18 })
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  card(theme: WelcomeTheme) {
    Column() {
      Stack() {
        this.cardScene(theme)
        // 没选中的只有一道细边；选中的换成外面一圈强调色。两圈都常在，只换透明度，选中时预览不会挪动。
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(CARD_RADIUS)
          .border({ width: 1, color: this.colors().dividerColor })
          .opacity(this.selectedId === theme.pack.id ? 0 : 1)
          .hitTestBehavior(HitTestMode.None)
        Column()
          .width(this.cardWidth() + (RING_GAP + RING_WIDTH) * 2)
          .height(this.cardHeight() + (RING_GAP + RING_WIDTH) * 2)
          .borderRadius(CARD_RADIUS + RING_GAP + RING_WIDTH)
          .border({ width: RING_WIDTH, color: this.colors().accentColor })
          .opacity(this.selectedId === theme.pack.id ? 1 : 0)
          .hitTestBehavior(HitTestMode.None)
      }
      .width(this.cardWidth())
      .height(this.cardHeight())
      Row({ space: AppSpacing.SM }) {
        Text(theme.pack.name)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().primaryTextColor)
          .maxLines(1)
          .layoutWeight(1)
        SymbolGlyph(this.selectedId === theme.pack.id ? $r('sys.symbol.checkmark_circle_fill') :
          $r('sys.symbol.circle'))
          .fontSize(22)
          .fontColor([this.selectedId === theme.pack.id ? this.colors().accentColor : this.colors().subTextColor])
      }
      .width('100%')
      .margin({ top: AppSpacing.LG })
      Text(theme.note)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.colors().subTextColor)
        .width('100%')
        .margin({ top: AppSpacing.XXS })
        .maxLines(2)
    }
    .width(this.cardWidth())
    .accessibilityGroup(true)
    .accessibilityText(`${theme.pack.name}，${theme.note}`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilitySelected(this.selectedId === theme.pack.id)
    .onClick(() => this.select(theme.pack.id))
  }

  /** 按 360vp 宽排好，再以左上角为中心缩到卡片大小。 */
  @Builder
  cardScene(theme: WelcomeTheme) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.scene === 'shelf') {
        ThemeDetailScene({
          themePack: theme.pack,
          previewDark: this.appDarkMode,
          scene: 'shelf',
          shelfLayout: 'companion',
          homeBackdropThemeId: theme.pack.id,
          progressBarThemeId: theme.pack.id,
          topInset: SCENE_TOP_INSET
        })
          .width(SCENE_WIDTH)
          .height(this.cardHeight() / this.cardScale())
          .scale({ x: this.cardScale(), y: this.cardScale(), centerX: 0, centerY: 0 })
      } else {
        // 字号、行距、边距用主题自己的预设，选好后翻开书就是这个样子。
        ThemeReaderScene({
          themePack: theme.pack,
          previewDark: this.appDarkMode,
          sceneHeight: this.cardHeight() / this.cardScale(),
          fontSize: theme.pack.readerLayout.fontSize,
          lineHeight: theme.pack.readerLayout.fontSize + theme.pack.readerLayout.lineHeight,
          marginLeft: theme.pack.readerLayout.marginLeft,
          marginRight: theme.pack.readerLayout.marginRight,
          showComments: false
        })
          .width(SCENE_WIDTH)
          .height(this.cardHeight() / this.cardScale())
          .scale({ x: this.cardScale(), y: this.cardScale(), centerX: 0, centerY: 0 })
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(CARD_RADIUS)
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  /** 通往主题库的入口。多数主题要点数或会员，这里不写价格，进去后各主题自己标着。 */
  @Builder
  moreEntry() {
    Row() {
      Column({ space: AppSpacing.XXS }) {
        Row({ space: AppSpacing.XS }) {
          Text(`还有 ${this.moreCount} 套主题`)
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors().primaryTextColor)
            .maxLines(1)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([this.colors().subTextColor])
        }
        Text('国风、插画、纸本质感')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.colors().subTextColor)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Row({ space: AppSpacing.XXS }) {
        ForEach(WELCOME_SPINES.slice(0, this.spineCount()), (spine: WelcomeSpine) => {
          Image(ThemeAssetRegistry.startupBackground(spine.themeId, this.appDarkMode))
            .sourceSize({ width: 108, height: 240 })
            .width(SPINE_WIDTH)
            .height(spine.height)
            .objectFit(ImageFit.Cover)
            .borderRadius({ topLeft: 3, topRight: 3 })
            .draggable(false)
        }, (spine: WelcomeSpine) => spine.themeId)
      }
      .height('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .height(MORE_HEIGHT)
    .padding({ left: AppSpacing.XL, right: AppSpacing.LG })
    .margin({ top: this.wide() ? AppSpacing.LG : 22 })
    .borderRadius(16)
    .backgroundColor(this.colors().inputColor)
    .clip(true)
    .accessibilityGroup(true)
    .accessibilityText(`还有 ${this.moreCount} 套主题，打开主题库`)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick(() => this.openStore())
  }

  @Builder
  nextButton() {
    Text('下一步')
      .fontSize(AppFontSize.BODY_LARGE)
      .fontWeight(FontWeight.Medium)
      .fontColor(ThemeRuntime.onFillColor(this.colors().buttonColor))
      .textAlign(TextAlign.Center)
      .width(this.wide() ? '100%' : this.columnWidth())
      .height(START_HEIGHT)
      .margin({ top: AppSpacing.LG })
      .borderRadius(START_HEIGHT / 2)
      .backgroundColor(this.colors().buttonColor)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick(() => this.openShelfStep())
  }
}
