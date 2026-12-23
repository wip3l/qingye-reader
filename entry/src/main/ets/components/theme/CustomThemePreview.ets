import { ThemePack, ThemeVariant } from '../../theme/ThemeModels';
import { ResolvedBubbleFrame, ThemeImageSlots, ThemePackRegistry } from '../../theme/ThemePackRegistry';
import { BubbleFrameBreak, BubbleFrameRepeat, ThemeImageCrop, ThemePackageBackdropFill, ThemePackageBubble } from '../../theme/share/ThemePackageFormat';
import { ThemeBubbleFramePreview } from './ThemeBubbleFramePreview';
import { ThemeCroppedImage } from './ThemeCroppedImage';
import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { HexColor } from '../../utils/HexColor';
import { BuiltinThemeRegistry } from '../../theme/BuiltinThemeRegistry';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ReaderSettings } from '../../utils/ReaderSettingsStore';
import { ReaderThemeBackground } from '../ReaderThemeBackground';
import { ThemeStartupCover } from '../ThemeStartupCover';
import { TtsPanelThemeBackground } from '../TtsPanelThemeBackground';
import { BookCover } from '../book/BookCover';
import { HomeTabBarSettingsStore } from '../../utils/HomeTabBarSettingsStore';
import { BackdropFillFade } from '../home/BackdropFillLayer';
import { ThemeDetailScene } from './ThemeDetailScene';
import { ThemeProgressSample } from './ThemeProgressSample';
import { ReaderQuickJumpContent } from '../reader/ReaderQuickJumpContent';
import { ThemeProgressBar } from '../../theme/ThemeProgressBar';
import { ThemeChapterHeadSampleMetrics, ThemeChapterHeadTitle, ThemeDropCapParagraph } from './ThemeChapterHeadSample';
import { normalizeChapterHead, ThemePackageChapterHead } from '../../theme/share/ThemePackageFormat';
import {
  ReaderRegexBubbleStyleResolver,
  ReaderRegexEmphasisContext,
  ReaderRegexFontRule,
  ReaderResolvedRegexEmphasis,
  ReaderTitleEmphasis
} from '../../model/reader/ReaderRegexFontRule';

const READER_SAMPLE_BODY = '清晨的薄雾漫过山谷，窗外的树叶还带着昨夜的雨。远处，风把林间的消息，轻轻送到了窗前。';

// 进度条画面：示例书的章数、听书的总秒数，以及书架细条的已读百分比。
const PROGRESS_CHAPTERS: number = 18;
const PROGRESS_AUDIO_SECONDS: number = 460;
const PROGRESS_LINES: number[] = [37, 82, 12, 64, 28, 93, 46, 71, 20];
// 放得下“书架、听书、阅读页”三块实景的最小高度；再矮（编辑页的小预览、横屏）改成一行一条。
const PROGRESS_SCENE_MIN_HEIGHT: number = 400;
const PROGRESS_THREE_ROWS_MIN_HEIGHT: number = 160;
const PROGRESS_CAPTION_HEIGHT: number = 18;

/** 只读的方案预览；始终使用传入的草稿，不发布全局主题令牌。 */
@Component
export struct CustomThemePreview {
  @Prop themePack: ThemePack = new ThemePack();
  @Prop previewDark: boolean = false;
  @Prop scene: string = 'bookshelf';
  @Prop expanded: boolean = false;
  @Prop startupImagePath: string = '';
  @Prop startupTitle: string = '';
  @Prop startupSubtitle: string = '';
  @Prop startupTitleColor: string = '';
  @Prop startupSubtitleColor: string = '';
  @Prop startupTitleSize: number = 0;
  @Prop startupSubtitleSize: number = 0;
  @Prop ttsThemeId: string = '';
  @Prop homeBackdropThemeId: string = '';
  /** 进度条取自哪套主题：方案这一模式的“书籍素材”来源。 */
  @Prop progressBarThemeId: string = '';
  @Prop readerSettings: ReaderSettings = new ReaderSettings();
  @Prop useReaderProfile: boolean = false;
  // 书架画面按哪种书架布局画：companion / tile / loose / compact。
  @Prop shelfLayout: string = 'companion';
  // 主题卡片画面：方案名、预览图（空时用启动封面）与角标所在的主题 ID（空时不画角标）。
  @Prop schemeName: string = '';
  @Prop cardImagePath: string = '';
  @Prop logoThemeId: string = '';
  // 编辑器的素材版本：调角饰大小、换图时背景 ID 不变，靠它让阅读预览重新取角饰。
  @Prop assetRevision: number = 0;
  // 底栏按“外观 › 底栏”里选的第四个页签画，和首页一致。
  @StorageProp('homeExtraTab') homeExtraTab: string = 'none';
  // 预览框自己的尺寸：书架实景按真实大小排好再整体缩小，需要知道要填满多大。
  @State boxWidth: number = 0;
  @State boxHeight: number = 0;
  // 进度条画面里两条进度条拖到的位置（0–100）。
  @State jumpValue: number = 46;
  @State playValue: number = 42;

  build() {
    Stack() {
      if (this.scene === 'startup') {
        ThemeStartupCover({
          themeId: this.themePack.startup.styleId,
          darkMode: this.previewDark,
          compact: !this.expanded,
          animated: false,
          customImagePath: this.startupImagePath,
          titleOverride: this.startupTitle,
          subtitleOverride: this.startupSubtitle,
          explicitText: true,
          titleColor: this.startupTitleColor,
          subtitleColor: this.startupSubtitleColor,
          titleSize: this.startupTitleSize,
          subtitleSize: this.startupSubtitleSize
        })
      } else if (this.scene === 'reader') {
        this.readerPreview()
      } else if (this.scene === 'tts') {
        this.ttsPreview()
      } else if (this.scene === 'card') {
        this.cardPreview()
      } else if (this.scene === 'progress') {
        this.progressPreview()
      } else if (this.scene !== 'explore' && this.scene !== 'mine') {
        this.shelfScene()
      } else {
        if (this.homeFill()) {
          BackdropFillFade({ color: this.homeFill()?.color ?? '', texture: this.homeFill()?.texture ?? '',
            strength: this.homeFill()?.strength ?? 0, pageColor: this.variant().colors.pageColor })
            .width('100%')
            .aspectRatio(ThemeAssetRegistry.HOME_BACKDROP_ASPECT)
            .position({ x: 0, y: 0 })
        } else if (this.homeBackdrop()) {
          this.homeBackdropLayer()
        }
        Column({ space: AppSpacing.MD }) {
          if (this.scene === 'explore') {
            this.explorePreview()
          } else {
            this.minePreview()
          }
          this.navigationBar()
        }
        .width('100%')
        .height('100%')
        .padding(AppSpacing.LG)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.variant().colors.pageColor)
    .borderRadius(this.themePack.radius.card)
    .clip(true)
    .accessibilityText(`${this.previewDark ? '深色' : '浅色'}主题效果预览`)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.boxWidth = Number(newArea.width);
      this.boxHeight = Number(newArea.height);
    })
  }

  /** 小预览里书架实景缩到一半：按两倍大的画布排版，能看到顶栏、头几本书和底栏。 */
  shelfSceneScale(): number {
    return this.expanded ? 1 : 0.5;
  }

  /**
   * 书架画面用主题详情那套实景（各种布局的版式、字号、间距都按真实书架画），不另画一套示意。
   * 先按 1/缩放 倍的画布排好，再以左上角为中心整体缩小填满预览框。
   */
  @Builder
  shelfScene() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.boxWidth > 0 && this.boxHeight > 0) {
        ThemeDetailScene({
          themePack: this.themePack,
          previewDark: this.previewDark,
          scene: 'shelf',
          shelfLayout: this.shelfLayout,
          homeBackdropThemeId: this.homeBackdropThemeId,
          progressBarThemeId: this.progressBarThemeId,
          assetRevision: this.assetRevision
        })
          .width(this.boxWidth / this.shelfSceneScale())
          .height(this.boxHeight / this.shelfSceneScale())
          .scale({ x: this.shelfSceneScale(), y: this.shelfSceneScale(), centerX: 0, centerY: 0 })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  variant(): ThemeVariant {
    return this.previewDark ? this.themePack.dark : this.themePack.light;
  }

  /** 书架画面按所选书架布局取背景（主题可以按布局单独配图），发现、我的用通用那张。 */
  backdropShelfLayout(): string {
    return this.scene === 'explore' || this.scene === 'mine' ? '' : this.shelfLayout;
  }

  homeBackdrop(): ResourceStr | null {
    return this.homeBackdropThemeId ?
      ThemeAssetRegistry.homeBackdrop(this.homeBackdropThemeId, this.previewDark, this.backdropShelfLayout()) : null;
  }

  homeFill(): ThemePackageBackdropFill | null {
    return this.homeBackdropThemeId ?
      ThemeAssetRegistry.homeBackdropFill(this.homeBackdropThemeId, this.previewDark, this.backdropShelfLayout()) : null;
  }

  /** 首页背景图本身，按素材比例铺满宽度。 */
  @Builder
  homeBackdropImage() {
    if (ThemeAssetRegistry.imageCrop(ThemeImageSlots.BACKDROP, this.homeBackdrop(), this.previewDark,
      this.backdropShelfLayout())) {
      ThemeCroppedImage({ src: this.homeBackdrop() ?? '',
        crop: ThemeAssetRegistry.imageCrop(ThemeImageSlots.BACKDROP, this.homeBackdrop(),
          this.previewDark, this.backdropShelfLayout()) ?? new ThemeImageCrop() })
        .width('100%')
        .aspectRatio(ThemeAssetRegistry.HOME_BACKDROP_ASPECT)
    } else {
      Image(this.homeBackdrop() ?? '')
        .width('100%')
        .aspectRatio(ThemeAssetRegistry.HOME_BACKDROP_ASPECT)
        .objectFit(ImageFit.Cover)
        .draggable(false)
    }
  }

  /** 首页背景：贴顶铺满宽度，和首页一样向下淡成页面底色。 */
  @Builder
  homeBackdropLayer() {
    Stack({ alignContent: Alignment.Top }) {
      this.homeBackdropImage()
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[HexColor.withOpacity(this.variant().colors.pageColor, this.previewDark ? 0.4 : 0.2), 0],
            [this.variant().colors.pageColor, 1]]
        })
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  titleRow(title: string, trailing: string) {
    Row() {
      Text(title)
        .fontFamily(this.themePack.typography.appFontFamily)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.variant().colors.primaryTextColor)
        .layoutWeight(1)
      if (trailing) {
        Text(trailing)
          .fontFamily(this.themePack.typography.appFontFamily)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.accentColor)
      }
    }
    .width('100%')
  }

  coverResource(index: number): ResourceStr {
    const covers = ThemeAssetRegistry.themeBookCovers(this.themePack.book.coverAssetId, this.previewDark);
    return covers.length > 0 ? covers[index % covers.length] : '';
  }

  /** 一本书的封面：主题封面（按书轮播）或普通封面，叠主题书架边框。 */
  @Builder
  coverTile(name: string, index: number, coverWidth: number) {
    Stack() {
      if (ThemeAssetRegistry.imageCrop(ThemeImageSlots.COVER, this.coverResource(index), this.previewDark)) {
        ThemeCroppedImage({ src: this.coverResource(index),
          crop: ThemeAssetRegistry.imageCrop(ThemeImageSlots.COVER, this.coverResource(index),
            this.previewDark) as ThemeImageCrop })
          .width('100%')
          .height('100%')
      } else if (this.coverResource(index)) {
        Image(this.coverResource(index))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
      } else {
        BookCover({ name: name, useBookshelfCover: false,
          placeholderColor: this.variant().colors.accentColor,
          cornerRadius: this.themePack.radius.small })
          .width('100%')
          .height('100%')
      }
      if (this.themePack.book.shelfFrameAssetId) {
        Image(ThemeAssetRegistry.themeShelfFrame(this.themePack.book.shelfFrameAssetId, this.previewDark))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
      }
    }
    .width(coverWidth)
    .height(coverWidth * 1.42)
    .borderRadius(this.themePack.radius.small)
    .clip(true)
  }

  @Builder
  smallText(text: string, color: string) {
    Text(text)
      .fontFamily(this.themePack.typography.appFontFamily)
      .fontSize(AppFontSize.MICRO)
      .fontColor(color)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  /** 和应用里的选中小块一致（ThemeRuntime.selectedChipColor），颜色取正在预览的主题。 */
  activeChipColor(): string {
    const accent = this.variant().colors.accentColor;
    return HexColor.isNeutral(accent) ? accent : HexColor.withOpacity(accent, 0.14);
  }

  activeChipTextColor(): string {
    const accent = this.variant().colors.accentColor;
    return HexColor.isNeutral(accent) ? HexColor.onFill(accent) : accent;
  }

  @Builder
  chip(label: string, active: boolean) {
    Text(label)
      .fontFamily(this.themePack.typography.appFontFamily)
      .fontSize(AppFontSize.MICRO)
      .fontColor(active ? this.activeChipTextColor() : this.variant().colors.subTextColor)
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XXS, bottom: AppSpacing.XXS })
      .borderRadius(this.themePack.radius.button)
      .backgroundColor(active ? this.activeChipColor() :
        this.variant().colors.cardColor)
  }

  @Builder
  bookRow(name: string, index: number, detail: string) {
    Row({ space: AppSpacing.MD }) {
      this.coverTile(name, index, this.expanded ? 36 : 28)
      Column({ space: AppSpacing.XXS }) {
        Text(name)
          .fontFamily(this.themePack.typography.appFontFamily)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.primaryTextColor)
        this.smallText(detail, this.variant().colors.subTextColor)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }

  @Builder
  explorePreview() {
    Column({ space: AppSpacing.MD }) {
      this.titleRow('发现', '')
      Row({ space: AppSpacing.SM }) {
        this.chip('推荐', true)
        this.chip('排行', false)
        this.chip('完本', false)
      }
      Column({ space: AppSpacing.MD }) {
        this.bookRow('长夜微光', 1, '悬疑 · 连载中')
        this.bookRow('人间草木', 2, '散文 · 已完结')
      }
      .width('100%')
      .padding(AppSpacing.MD)
      .borderRadius(this.themePack.radius.card)
      .backgroundColor(this.variant().colors.cardColor)
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .clip(true)
  }

  @Builder
  mineRow(label: string, last: boolean) {
    Row() {
      Text(label)
        .fontFamily(this.themePack.typography.appFontFamily)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.variant().colors.primaryTextColor)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(12)
        .fontColor([this.variant().colors.subTextColor])
    }
    .width('100%')
    .height(30)
    .border({ width: { bottom: last ? 0 : 1 }, color: this.variant().colors.dividerColor })
  }

  @Builder
  minePreview() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.MD }) {
        Column()
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor(HexColor.withOpacity(this.variant().colors.accentColor, 0.3))
        Column({ space: AppSpacing.XXS }) {
          Text('读书人')
            .fontFamily(this.themePack.typography.appFontFamily)
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.variant().colors.primaryTextColor)
          this.smallText('累计阅读 128 小时', this.variant().colors.subTextColor)
        }
        .alignItems(HorizontalAlign.Start)
      }
      Column() {
        this.mineRow('主题', false)
        this.mineRow('阅读设置', false)
        this.mineRow('外观', true)
      }
      .width('100%')
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
      .borderRadius(this.themePack.radius.card)
      .backgroundColor(this.variant().colors.cardColor)
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .clip(true)
  }

  selectedTab(): string {
    if (this.scene === 'explore' || this.scene === 'mine') return this.scene;
    return 'bookshelf';
  }

  hidesLabels(): boolean {
    return ThemeAssetRegistry.navigationHidesLabels(this.themePack.navigation.iconPackId);
  }

  tabLabel(tabId: string): string {
    if (tabId === 'explore') return '发现';
    if (tabId === 'mine') return '我的';
    if (tabId === 'listen') return '听';
    if (tabId === 'footprint') return '足迹';
    return '书架';
  }

  navigationTabs(): string[] {
    const extra = HomeTabBarSettingsStore.normalizeExtraTab(this.homeExtraTab);
    return extra === HomeTabBarSettingsStore.EXTRA_NONE ? ['bookshelf', 'explore', 'mine'] :
      ['bookshelf', 'explore', extra, 'mine'];
  }

  @Builder
  navigationBar() {
    Row() {
      ForEach(this.navigationTabs(), (tabId: string) => {
        Column({ space: 2 }) {
          Image(ThemeAssetRegistry.navigationIcon(this.themePack.navigation.iconPackId, tabId,
            tabId === this.selectedTab(), this.previewDark))
            .width(this.hidesLabels() ? 26 : 20)
            .height(this.hidesLabels() ? 26 : 20)
            .fillColor(tabId === this.selectedTab() ? this.variant().colors.accentColor :
              this.variant().colors.subTextColor)
          if (!this.hidesLabels()) {
            Text(this.tabLabel(tabId))
              .fontFamily(this.themePack.typography.appFontFamily)
              .fontSize(9)
              .fontColor(tabId === this.selectedTab() ? this.variant().colors.accentColor :
                this.variant().colors.subTextColor)
          }
        }
        .layoutWeight(1)
      }, (tabId: string) => `${tabId}_${this.selectedTab()}`)
    }
    .width('100%')
    .height(this.hidesLabels() ? 40 : 44)
    .alignItems(VerticalAlign.Center)
    .borderRadius(this.themePack.radius.medium)
    .backgroundColor(this.variant().colors.cardColor)
  }

  /** 主题页上这套方案的卡片：预览图（没有时用启动封面）、名字与角标。 */
  @Builder
  cardPreview() {
    Column() {
      Column({ space: AppSpacing.SM }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          if (this.cardImagePath) {
            Image(this.cardImagePath)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
          } else {
            ThemeStartupCover({
              themeId: this.themePack.startup.styleId,
              darkMode: this.previewDark,
              compact: true,
              animated: false,
              customImagePath: this.startupImagePath,
              titleOverride: this.startupTitle,
              subtitleOverride: this.startupSubtitle,
              explicitText: true,
              titleColor: this.startupTitleColor,
              subtitleColor: this.startupSubtitleColor,
              titleSize: this.startupTitleSize,
              subtitleSize: this.startupSubtitleSize
            })
          }
          if (this.logoThemeId) {
            Image(ThemeAssetRegistry.themeLogo(this.logoThemeId))
              .width(24)
              .height(24)
              .padding(3)
              .borderRadius(12)
              .backgroundColor(this.variant().colors.cardColor)
              .margin(AppSpacing.SM)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .borderRadius(this.themePack.radius.card)
        .clip(true)
        Text(this.schemeName || '自定义主题')
          .fontFamily(this.themePack.typography.appFontFamily)
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.variant().colors.primaryTextColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .height('100%')
      .aspectRatio(0.62)
      .padding(AppSpacing.SM)
      .borderRadius(this.themePack.radius.card)
      .backgroundColor(this.variant().colors.cardColor)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .padding(AppSpacing.LG)
    .alignItems(HorizontalAlign.Center)
  }

  readerFontSize(): number {
    const size = this.useReaderProfile ? this.readerSettings.fontSize : this.themePack.readerLayout.fontSize;
    return size * (this.expanded ? 1 : 0.72);
  }

  /** 示意正文的段首缩进：方案有自己的排版时按它的缩进字符数，否则两个字。 */
  readerSampleText(): string {
    const indent = this.useReaderProfile ? Math.max(0, Math.min(4, Math.round(this.readerSettings.paragraphIndent))) : 2;
    return '　'.repeat(indent) + READER_SAMPLE_BODY;
  }

  readerBodyFontFamily(): string {
    return this.useReaderProfile && this.readerSettings.bodyFontMode !== 'device' && this.readerSettings.bodyFontFamily ?
      this.readerSettings.bodyFontFamily : this.themePack.typography.appFontFamily;
  }

  readerLineHeight(): number {
    return this.readerFontSize() + (this.useReaderProfile ?
      this.readerSettings.lineHeight : this.themePack.readerLayout.lineHeight) * 0.65;
  }

  readerLetterSpacing(): number {
    return this.useReaderProfile ? this.readerSettings.letterSpacing : this.themePack.readerLayout.letterSpacing;
  }

  /** 方案这个模式的章首装饰（标题饰图、序号行颜色、首字）；没设时各字段为空。 */
  chapterHead(): ThemePackageChapterHead {
    return normalizeChapterHead(this.variant().regexEmphasis.chapterHead);
  }

  readerSampleAlign(): TextAlign {
    if (!this.useReaderProfile) return TextAlign.JUSTIFY;
    if (this.readerSettings.textAlign === 'start') return TextAlign.Start;
    return this.readerSettings.textAlign === 'end' ? TextAlign.End : TextAlign.JUSTIFY;
  }

  @Builder
  readerPreview() {
    Stack({ alignContent: Alignment.TopStart }) {
      ReaderThemeBackground({
        surfaceColor: this.variant().reader.backgroundColor,
        backgroundAssetId: this.variant().reader.backgroundAssetId,
        compact: !this.expanded,
        decorationSignature: `${this.assetRevision}|` +
          ThemeAssetRegistry.readerDecorationSignature(this.variant().reader.backgroundAssetId)
      })
      Column({ space: AppSpacing.MD }) {
        // 方案有自己的排版时，页眉跟着它的开关显示。
        if (!this.useReaderProfile || this.readerSettings.readerHeaderEnabled) {
          Row() {
            Text('山野来信')
              .layoutWeight(1)
              .fontSize(AppFontSize.MICRO)
              .fontColor(this.variant().reader.subTextColor)
            Text('第十二章')
              .fontSize(AppFontSize.MICRO)
              .fontColor(this.variant().reader.subTextColor)
          }
          .width('100%')
        }
        // 章首装饰按方案自己的画（相当于读者开着“标题装饰”和“首字装饰”）。
        ThemeChapterHeadTitle({
          head: this.chapterHead(),
          numberText: '第十二章',
          titleSize: this.readerFontSize() + 2,
          fontFamily: this.themePack.typography.appFontFamily,
          titleWeight: FontWeight.Medium
        }) {
          this.titleSample()
        }
        if (ThemeChapterHeadSampleMetrics.dropCapApplies(this.chapterHead(), READER_SAMPLE_BODY)) {
          ThemeDropCapParagraph({
            text: READER_SAMPLE_BODY,
            head: this.chapterHead(),
            fontSize: this.readerFontSize(),
            lineHeight: this.readerLineHeight(),
            fontFamily: this.readerBodyFontFamily(),
            textColor: this.variant().reader.textColor,
            letterSpacing: this.readerLetterSpacing(),
            textAlign: this.readerSampleAlign(),
            maxLines: this.expanded ? 12 : 3,
            capFontFamily: this.themePack.typography.appFontFamily,
            capFontWeight: FontWeight.Medium
          })
        } else {
          Text(this.readerSampleText())
            .textAlign(this.readerSampleAlign())
            .fontFamily(this.readerBodyFontFamily())
            .fontSize(this.readerFontSize())
            .lineHeight(this.readerLineHeight())
            .letterSpacing(this.readerLetterSpacing())
            .fontColor(this.variant().reader.textColor)
            .width('100%')
            .maxLines(this.expanded ? 12 : 3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        this.emphasisSample()
      }
      .width('100%')
      .padding({
        left: this.useReaderProfile ? this.readerSettings.marginLeft : this.themePack.readerLayout.marginLeft,
        right: this.useReaderProfile ? this.readerSettings.marginRight : this.themePack.readerLayout.marginRight,
        top: AppSpacing.LG,
        bottom: AppSpacing.LG
      })
      .alignItems(HorizontalAlign.Start)
      if (this.useReaderProfile && this.readerSettings.readerFooterEnabled) {
        Row() {
          Text('风从山间来')
            .layoutWeight(1)
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.variant().reader.subTextColor)
          Text('3 / 18')
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.variant().reader.subTextColor)
        }
        .width('100%')
        .padding({ left: this.readerSettings.marginLeft, right: this.readerSettings.marginRight })
        .position({ left: 0, bottom: AppSpacing.SM })
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 强调示例按方案实际的强调方式、气泡样式与端饰绘制，和主题详情页的阅读页预览同一套解析。 */
  @Builder
  emphasisSample() {
    if (this.emphasisFrame()) {
      // 包内气泡有边框：文字行内的 Span 画不出逐行拉伸的边框，改用和编辑器小样同一套画法。
      ThemeBubbleFramePreview({
        uri: this.emphasisFrame()?.asset ?? '',
        capUri: this.emphasisCapUri(),
        settings: this.emphasisFrameSettings(),
        leadText: '她在扉页写下：',
        emphasisText: '把时光，留给阅读',
        textColor: this.emphasisStyle().textColor,
        bubbleColor: this.emphasisStyle().backgroundColor,
        paperColor: '#00000000',
        normalTextColor: this.variant().reader.textColor,
        fontSize: this.readerFontSize(),
        lineHeight: this.readerFontSize() * 1.8,
        fontFamily: this.themePack.typography.appFontFamily,
        indentChars: 0,
        paddingX: 0,
        paddingY: 0,
        cornerRadius: 0
      })
    } else {
      this.emphasisTextSample()
    }
  }

  /** 章节标题按方案的标题强调画（相当于读者选了“跟随主题”）；主题不设置时就是普通标题。 */
  @Builder
  titleSample() {
    if (!this.titleStyle()) {
      Text('风从山间来')
        .fontFamily(this.themePack.typography.appFontFamily)
        .fontSize(this.readerFontSize() + 2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.variant().reader.textColor)
        .width('100%')
    } else if (this.titleFrame()) {
      ThemeBubbleFramePreview({
        uri: this.titleFrame()?.asset ?? '',
        capUri: this.titleCapUri(),
        settings: this.frameSettingsOf(this.titleFrame()),
        leadText: '',
        emphasisText: '风从山间来',
        textColor: (this.titleStyle() as ReaderResolvedRegexEmphasis).textColor,
        bubbleColor: (this.titleStyle() as ReaderResolvedRegexEmphasis).backgroundColor,
        paperColor: '#00000000',
        normalTextColor: this.variant().reader.textColor,
        fontSize: this.readerFontSize() + 2,
        lineHeight: (this.readerFontSize() + 2) * 1.8,
        fontFamily: this.themePack.typography.appFontFamily,
        indentChars: 0,
        paddingX: 0,
        paddingY: 0,
        cornerRadius: 0
      })
    } else {
      Text() {
        if ((this.titleStyle() as ReaderResolvedRegexEmphasis).bubbleDecorationEnabled && this.titleCapUri()) {
          ContainerSpan() {
            ImageSpan(this.titleCapUri())
              .width(this.readerFontSize() + 2)
              .height(this.readerFontSize() + 2)
              .objectFit(ImageFit.Contain)
              .verticalAlign(ImageSpanAlignment.CENTER)
            Span('风从山间来')
              .fontColor((this.titleStyle() as ReaderResolvedRegexEmphasis).textColor)
            ImageSpan(this.titleCapUri())
              .width(this.readerFontSize() + 2)
              .height(this.readerFontSize() + 2)
              .objectFit(ImageFit.Contain)
              .verticalAlign(ImageSpanAlignment.CENTER)
              .rotate({ angle: 180 })
          }
          .textBackgroundStyle(this.backgroundOf(this.titleStyle() as ReaderResolvedRegexEmphasis))
        } else {
          ContainerSpan() {
            Span('风从山间来')
              .fontColor((this.titleStyle() as ReaderResolvedRegexEmphasis).textColor)
          }
          .textBackgroundStyle(this.backgroundOf(this.titleStyle() as ReaderResolvedRegexEmphasis))
        }
      }
      .fontFamily(this.themePack.typography.appFontFamily)
      .fontSize(this.readerFontSize() + 2)
      .fontWeight(FontWeight.Medium)
      .lineHeight((this.readerFontSize() + 2) * 1.8)
      .width('100%')
    }
  }

  /** 方案这个模式的标题强调解析结果；不设置时为 null。 */
  titleStyle(): ReaderResolvedRegexEmphasis | null {
    const variant = this.variant();
    const rule = new ReaderRegexFontRule();
    rule.emphasisMode = ReaderTitleEmphasis.THEME;
    const plan = ReaderTitleEmphasis.plan(rule, variant.regexEmphasis.title, this.emphasisContext());
    return plan ? ReaderRegexBubbleStyleResolver.resolve(plan.rule, plan.context, false) : null;
  }

  titleFrame(): ResolvedBubbleFrame | null {
    const style = this.titleStyle();
    if (!style || !style.bubbleDecorationEnabled) return null;
    return ThemePackRegistry.bubbleFrame(style.bubbleStyleId, this.previewDark);
  }

  titleCapUri(): string {
    const style = this.titleStyle();
    if (!style || !ThemeAssetRegistry.hasRegexBubbleCap(style.bubbleStyleId, this.previewDark)) return '';
    const cap = ThemeAssetRegistry.regexBubbleCap(style.bubbleStyleId, this.previewDark);
    return typeof cap === 'string' ? cap : '';
  }

  frameSettingsOf(frame: ResolvedBubbleFrame | null): ThemePackageBubble {
    const settings = new ThemePackageBubble();
    if (!frame) return settings;
    settings.frameSlice = frame.slice;
    settings.frameRepeat = frame.round ? BubbleFrameRepeat.ROUND : '';
    settings.frameBreak = frame.cut ? BubbleFrameBreak.CUT : '';
    settings.frameTint = frame.tint;
    settings.frameBand = frame.band;
    settings.frameShift = frame.shift;
    settings.frameGapBefore = frame.gapBefore;
    settings.frameGapAfter = frame.gapAfter;
    return settings;
  }

  backgroundOf(style: ReaderResolvedRegexEmphasis): TextBackgroundStyle {
    if (!style.backgroundEnabled) return {};
    return {
      color: style.backgroundColor,
      radius: {
        topLeft: style.radiusTopLeft,
        topRight: style.radiusTopRight,
        bottomLeft: style.radiusBottomLeft,
        bottomRight: style.radiusBottomRight
      }
    };
  }

  /** 方案的强调用的是包内气泡且包里有边框时给出边框；只在气泡模式下画。 */
  emphasisFrame(): ResolvedBubbleFrame | null {
    if (this.emphasisStyle().mode === 'none' || !this.emphasisStyle().bubbleDecorationEnabled) return null;
    return ThemePackRegistry.bubbleFrame(this.variant().regexEmphasis.bubbleStyle, this.previewDark);
  }

  emphasisCapUri(): string {
    if (!this.hasBubbleCap()) return '';
    const cap = ThemeAssetRegistry.regexBubbleCap(this.variant().regexEmphasis.bubbleStyle, this.previewDark);
    return typeof cap === 'string' ? cap : '';
  }

  emphasisFrameSettings(): ThemePackageBubble {
    const settings = new ThemePackageBubble();
    const frame = this.emphasisFrame();
    if (!frame) return settings;
    settings.frameSlice = frame.slice;
    settings.frameRepeat = frame.round ? BubbleFrameRepeat.ROUND : '';
    settings.frameBreak = frame.cut ? BubbleFrameBreak.CUT : '';
    settings.frameTint = frame.tint;
    settings.frameBand = frame.band;
    settings.frameShift = frame.shift;
    settings.frameGapBefore = frame.gapBefore;
    settings.frameGapAfter = frame.gapAfter;
    return settings;
  }

  @Builder
  emphasisTextSample() {
    Text() {
      Span('她在扉页写下：')
        .fontColor(this.variant().reader.textColor)
      if (this.emphasisStyle().mode === 'none') {
        Span('把时光，留给阅读')
          .fontColor(this.variant().reader.textColor)
      } else if (this.emphasisStyle().bubbleDecorationEnabled && this.hasBubbleCap()) {
        ContainerSpan() {
          ImageSpan(ThemeAssetRegistry.regexBubbleCap(this.variant().regexEmphasis.bubbleStyle, this.previewDark))
            .width(this.readerFontSize())
            .height(this.readerFontSize())
            .objectFit(ImageFit.Contain)
            .verticalAlign(ImageSpanAlignment.CENTER)
          Span('把时光，留给阅读')
            .fontColor(this.emphasisStyle().textColor)
            .textShadow(this.emphasisShadow())
          ImageSpan(ThemeAssetRegistry.regexBubbleCap(this.variant().regexEmphasis.bubbleStyle, this.previewDark))
            .width(this.readerFontSize())
            .height(this.readerFontSize())
            .objectFit(ImageFit.Contain)
            .verticalAlign(ImageSpanAlignment.CENTER)
            .rotate({ angle: 180 })
        }
        .textBackgroundStyle(this.emphasisBackground())
      } else {
        ContainerSpan() {
          Span('把时光，留给阅读')
            .fontColor(this.emphasisStyle().textColor)
            .textShadow(this.emphasisShadow())
        }
        .textBackgroundStyle(this.emphasisBackground())
      }
    }
    .fontSize(this.readerFontSize())
    .lineHeight(this.readerFontSize() * 1.8)
    .fontFamily(this.themePack.typography.appFontFamily)
    .width('100%')
    .maxLines(2)
  }

  emphasisStyle(): ReaderResolvedRegexEmphasis {
    // 预览画的是方案自己选的气泡，权益检查留给阅读页。
    return ReaderRegexBubbleStyleResolver.resolve(null, this.emphasisContext(), false);
  }

  emphasisContext(): ReaderRegexEmphasisContext {
    const variant = this.variant();
    const context = new ReaderRegexEmphasisContext();
    context.inheritedMode = variant.regexEmphasis.emphasisMode;
    context.inheritedBubbleStyleId = variant.regexEmphasis.bubbleStyle;
    context.inheritedColor = variant.regexEmphasis.emphasisColor;
    context.inheritedTextColor = variant.regexEmphasis.emphasisTextColor;
    context.accentColor = variant.colors.accentColor;
    context.surfaceColor = variant.reader.backgroundColor;
    context.normalTextColor = variant.reader.textColor;
    context.darkMode = variant.reader.contentTone === 'dark';
    return context;
  }

  hasBubbleCap(): boolean {
    return ThemeAssetRegistry.hasRegexBubbleCap(this.variant().regexEmphasis.bubbleStyle, this.previewDark);
  }

  emphasisBackground(): TextBackgroundStyle {
    const style = this.emphasisStyle();
    if (!style.backgroundEnabled) return {};
    return {
      color: style.backgroundColor,
      radius: {
        topLeft: style.radiusTopLeft,
        topRight: style.radiusTopRight,
        bottomLeft: style.radiusBottomLeft,
        bottomRight: style.radiusBottomRight
      }
    };
  }

  emphasisShadow(): ShadowOptions | ShadowOptions[] {
    const style = this.emphasisStyle();
    if (style.textShadows.length > 0) return style.textShadows;
    return {
      radius: style.textShadowRadius,
      color: style.textShadowColor,
      offsetX: style.textShadowOffsetX,
      offsetY: style.textShadowOffsetY
    };
  }

  // ---- 进度条画面 ----

  /** 阅读页的浮层按阅读背景的深浅走，浅色方案配深色阅读背景时跳转条也是深色那套。 */
  readerDark(): boolean {
    return this.variant().reader.contentTone === 'dark';
  }

  // 下面几个颜色同阅读页的菜单面板（ReadBook 的 readerPanel*、readerChapterTrackColor）。
  readerPanelColor(): string {
    return this.readerDark() ? '#191B1F' : '#FFFFFF';
  }

  readerPanelTextColor(): string {
    return this.readerDark() ? '#F2F3F5' : '#202124';
  }

  readerPanelSubTextColor(): string {
    return this.readerDark() ? '#BCC1CA' : '#535963';
  }

  readerTrackColor(): string {
    return this.readerDark() ? '#2EFFFFFF' : '#1F000000';
  }

  readerAccentColor(): string {
    return (this.readerDark() ? this.themePack.dark : this.themePack.light).colors.accentColor;
  }

  /** 三处用到的层数不一样：书架细条只用颜色，听书加滑块图，阅读页跳转条再加轨道图。 */
  @Builder
  progressPreview() {
    if (this.boxHeight >= PROGRESS_SCENE_MIN_HEIGHT) {
      Column({ space: AppSpacing.MD }) {
        this.progressShelfPart()
        this.progressListenPart()
        this.progressReaderPart()
      }
      .width('100%')
      .height('100%')
      .padding(AppSpacing.MD)
    } else if (this.boxHeight > 0) {
      this.progressRows()
    }
  }

  /** 说明行。颜色在里面按状态取：当参数传进来的切浅深色时不会刷新。 */
  @Builder
  progressCaption(place: string, layers: string, onListenPanel: boolean) {
    Row({ space: AppSpacing.MD }) {
      Text(place)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(onListenPanel ? this.ttsTextColor() : this.variant().colors.primaryTextColor)
        .maxFontScale(1.15)
        .maxLines(1)
      Text(layers)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(onListenPanel ? this.ttsTextColor() : this.variant().colors.subTextColor)
        .maxFontScale(1.15)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .height(PROGRESS_CAPTION_HEIGHT)
  }

  partRadius(): number {
    return Math.max(8, this.themePack.radius.card - AppSpacing.SM);
  }

  /** 书架那块一行放几本：封面约 66 宽，宽屏多放几本而不是把封面放大。 */
  progressCoverCount(): number {
    const inner = this.boxWidth - AppSpacing.MD * 2 - AppSpacing.LG * 2;
    return Math.max(4, Math.min(PROGRESS_LINES.length, Math.floor((inner + 10) / 76)));
  }

  progressCoverWidth(): number {
    const count = this.progressCoverCount();
    const inner = this.boxWidth - AppSpacing.MD * 2 - AppSpacing.LG * 2;
    return Math.max(40, Math.min(76, Math.floor((inner - 10 * (count - 1)) / count)));
  }

  /** 书架那块的高度要算死：底下衬的首页背景按素材比例画，比内容高，不定高会把这块撑开。 */
  progressShelfHeight(): number {
    return AppSpacing.MD + PROGRESS_CAPTION_HEIGHT + AppSpacing.MD + Math.ceil(this.progressCoverWidth() * 1.42) +
      AppSpacing.SM + 3 + AppSpacing.LG;
  }

  @Builder
  progressLine(percent: number) {
    Progress({ value: percent, total: 100, type: ProgressType.Linear })
      .width('100%')
      .height(3)
      .color(this.assetRevision >= 0 ? ThemeProgressBar.lineFillOf(this.progressBarThemeId, this.previewDark,
        this.variant().colors.accentColor) : this.variant().colors.accentColor)
      .backgroundColor(ThemeProgressBar.lineRestOf(this.progressBarThemeId, this.previewDark,
        this.previewDark ? '#2D3138' : '#E8EAED'))
  }

  @Builder
  progressShelfPart() {
    Stack({ alignContent: Alignment.Top }) {
      // 淡淡衬一层首页背景：盖得太重会看不清细条的未读色。
      if (!this.homeFill() && this.homeBackdrop()) {
        Column() {
          this.homeBackdropImage()
        }
        .width('100%')
        .opacity(0.28)
        .position({ x: 0, y: 0 })
      }
      Column({ space: AppSpacing.MD }) {
        this.progressCaption('书架、听页', '只用颜色', false)
        Row() {
          ForEach(PROGRESS_LINES.slice(0, this.progressCoverCount()), (percent: number, index: number) => {
            Column({ space: AppSpacing.SM }) {
              this.coverTile('山野来信', index, this.progressCoverWidth())
              this.progressLine(percent)
            }
            .width(this.progressCoverWidth())
          }, (_percent: number, index: number) => `progress_cover_${index}_${this.progressCoverWidth()}`)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.LG })
    }
    .width('100%')
    .height(this.progressShelfHeight())
    .borderRadius(this.partRadius())
    .backgroundColor(this.variant().colors.cardColor)
    .clip(true)
  }

  audioTime(seconds: number): string {
    const total = Math.max(0, Math.round(seconds));
    return `${Math.floor(total / 60).toString().padStart(2, '0')}:${(total % 60).toString().padStart(2, '0')}`;
  }

  @Builder
  progressListenPart() {
    Stack() {
      TtsPanelThemeBackground({ themeId: this.ttsThemeId, darkMode: this.previewDark, revision: this.assetRevision })
      Column() {
        this.progressCaption('听书、朗读、视频', '颜色和滑块图', true)
        ThemeProgressSample({
          themeId: this.progressBarThemeId,
          dark: this.previewDark,
          tier: 2,
          accentColor: this.variant().colors.accentColor,
          trackColor: this.variant().colors.inputColor,
          revision: this.assetRevision,
          value: this.playValue,
          onValueChange: (value: number): void => {
            this.playValue = value;
          }
        })
        Row() {
          Text(this.audioTime(PROGRESS_AUDIO_SECONDS * this.playValue / 100))
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.ttsTextColor())
          Blank()
          Text(this.audioTime(PROGRESS_AUDIO_SECONDS))
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.ttsTextColor())
        }
        .width('100%')
      }
      .width('calc(100% - 16vp)')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.MD })
      .backgroundColor(this.glassTint())
      .backdropBlur(this.themePack.glass.enabled ? this.themePack.glass.panel.blurRadius : 0)
      .borderRadius(Math.max(8, this.partRadius() - AppSpacing.XS))
    }
    .width('100%')
    .height(104)
    .borderRadius(this.partRadius())
    .clip(true)
  }

  @Builder
  readerBackdrop(compact: boolean) {
    ReaderThemeBackground({
      surfaceColor: this.variant().reader.backgroundColor,
      backgroundAssetId: this.variant().reader.backgroundAssetId,
      compact: compact,
      decorationSignature: `${this.assetRevision}|` +
        ThemeAssetRegistry.readerDecorationSignature(this.variant().reader.backgroundAssetId)
    })
  }

  @Builder
  progressReaderPart() {
    Stack({ alignContent: Alignment.Bottom }) {
      this.readerBackdrop(false)
      Column({ space: AppSpacing.MD }) {
        // 说明靠右放：左上角常有主题角饰。
        Row({ space: AppSpacing.MD }) {
          Text('阅读页跳转条')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.variant().reader.textColor)
          Text('颜色、滑块图和轨道图')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.variant().reader.subTextColor)
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        Text('　　' + READER_SAMPLE_BODY)
          .fontFamily(this.readerBodyFontFamily())
          .fontSize(AppFontSize.BODY_LARGE)
          .lineHeight(28)
          .fontColor(this.variant().reader.textColor)
          .textAlign(TextAlign.JUSTIFY)
          .width('100%')
          .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
      }
      .width('100%')
      .height('100%')
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD })
      .hitTestBehavior(HitTestMode.None)
      this.progressReaderPanel()
    }
    .width('100%')
    .layoutWeight(1)
    .borderRadius(this.partRadius())
    .clip(true)
  }

  /** 阅读页的底部菜单面板：上面是真实的跳转条，下面一排按钮只是示意。 */
  @Builder
  progressReaderPanel() {
    Column() {
      Column() {
        ReaderQuickJumpContent({
          mode: 'percent',
          value: this.jumpValue,
          chapterCount: PROGRESS_CHAPTERS,
          currentChapter: Math.min(PROGRESS_CHAPTERS - 1, Math.floor(this.jumpValue / 100 * PROGRESS_CHAPTERS)),
          valueLabel: `${this.jumpValue.toFixed(1)}% · 全书`,
          dark: this.readerDark(),
          textColor: this.readerPanelTextColor(),
          subTextColor: this.readerPanelSubTextColor(),
          accentColor: this.readerAccentColor(),
          trackColor: this.readerTrackColor(),
          thumbColor: this.readerPanelColor(),
          progressBarThemeId: this.progressBarThemeId,
          onChange: (value: number, _mode: SliderChangeMode): void => {
            this.jumpValue = value;
          },
          onStep: (direction: number): void => {
            this.jumpValue = Math.max(0, Math.min(100, this.jumpValue + direction * 100 / PROGRESS_CHAPTERS));
          }
        })
      }
      .width('100%')
      .height(54)
      Divider()
        .strokeWidth(0.5)
        .color(this.readerDark() ? '#26FFFFFF' : '#14000000')
        .margin({ left: 20, right: 20 })
      Row() {
        ForEach([$r('sys.symbol.list_bullet'), $r('sys.symbol.gearshape'), $r('sys.symbol.textformat'),
          $r('sys.symbol.moon')], (icon: Resource) => {
          Column() {
            SymbolGlyph(icon)
              .fontSize(24)
              .fontColor([this.readerPanelTextColor()])
          }
          .layoutWeight(1)
        }, (_icon: Resource, index: number) => `progress_menu_${index}`)
      }
      .width('100%')
      .height(52)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('calc(100% - 20vp)')
    .constraintSize({ maxWidth: 520 })
    .margin({ bottom: 10 })
    .borderRadius(28)
    .backgroundColor(this.readerPanelColor())
    .shadow({ radius: 20, color: this.readerDark() ? '#66000000' : '#1F000000', offsetX: 0, offsetY: 6 })
  }

  /**
   * 编辑页的小预览：一行一条，收矮后只留跳转条和听书。
   * 这里不接拖动，左右滑留给换画面。
   */
  @Builder
  progressRows() {
    Stack() {
      this.readerBackdrop(true)
      Column({ space: AppSpacing.MD }) {
        this.progressSampleRow('跳转条', 3)
        this.progressSampleRow('听书', 2)
        if (this.boxHeight >= PROGRESS_THREE_ROWS_MIN_HEIGHT) {
          Row({ space: AppSpacing.LG }) {
            this.progressRowLabel('书架')
            ForEach(PROGRESS_LINES.slice(0, 3), (percent: number) => {
              Column() {
                this.progressLine(percent)
              }
              .layoutWeight(1)
            }, (percent: number) => `progress_row_line_${percent}`)
          }
          .width('100%')
          .height(44)
          .padding({ left: AppSpacing.LG, right: AppSpacing.XL })
          .borderRadius(22)
          .backgroundColor(this.readerPanelColor())
        }
      }
      .width('100%')
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  progressRowLabel(label: string) {
    Text(label)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.readerPanelSubTextColor())
      .width(44)
  }

  @Builder
  progressSampleRow(label: string, tier: number) {
    Row() {
      this.progressRowLabel(label)
      Column() {
        ThemeProgressSample({
          themeId: this.progressBarThemeId,
          dark: this.readerDark(),
          tier: tier,
          accentColor: this.readerAccentColor(),
          trackColor: this.readerTrackColor(),
          interactive: false,
          revision: this.assetRevision,
          value: tier === 3 ? this.jumpValue : this.playValue
        })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height(44)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(22)
    .backgroundColor(this.readerPanelColor())
  }

  @Builder
  ttsPreview() {
    Stack() {
      TtsPanelThemeBackground({ themeId: this.ttsThemeId, darkMode: this.previewDark, revision: this.assetRevision })
      Column({ space: AppSpacing.LG }) {
        Text('正在朗读 · 山野来信')
          .fontColor(this.ttsTextColor())
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
        Text('第十二章　风从山间来')
          .fontColor(this.ttsTextColor())
          .fontSize(AppFontSize.CAPTION)
        Row({ space: AppSpacing.XXXL }) {
          SymbolGlyph($r('sys.symbol.backward_end_fill'))
            .fontColor([this.ttsTextColor()])
            .fontSize(20)
          SymbolGlyph($r('sys.symbol.pause_fill'))
            .fontSize(26)
            .fontColor([ThemeRuntime.onAccentColor()])
            .padding(AppSpacing.LG)
            .borderRadius(this.themePack.radius.button)
            .backgroundColor(this.variant().colors.buttonColor)
          SymbolGlyph($r('sys.symbol.forward_end_fill'))
            .fontColor([this.ttsTextColor()])
            .fontSize(20)
        }
      }
      .width('calc(100% - 32vp)')
      .padding(AppSpacing.XL)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.glassTint())
      .backdropBlur(this.themePack.glass.enabled ? this.themePack.glass.panel.blurRadius : 0)
      .borderRadius(this.themePack.glass.panel.cornerRadius)
    }
    .width('100%')
    .height('100%')
  }

  ttsTextColor(): string {
    return this.previewDark ? BuiltinThemeRegistry.findById(this.ttsThemeId).dark.reader.textColor :
      BuiltinThemeRegistry.findById(this.ttsThemeId).light.reader.textColor;
  }

  glassTint(): string {
    const tint = this.previewDark ? this.themePack.glass.darkTintOpacity : this.themePack.glass.lightTintOpacity;
    const alpha = this.themePack.glass.enabled ? Math.round(tint * 2.55) : 255;
    const ttsTheme = BuiltinThemeRegistry.findById(this.ttsThemeId);
    const color = this.previewDark ? ttsTheme.dark.colors.cardColor : ttsTheme.light.colors.cardColor;
    return `#${alpha.toString(16).padStart(2, '0')}${color.substring(color.length - 6)}`;
  }
}
