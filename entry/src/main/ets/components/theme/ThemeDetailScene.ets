import { ThemePack, ThemeVariant } from '../../theme/ThemeModels';
import { ThemeImageSlots, ThemePackRegistry } from '../../theme/ThemePackRegistry';
import { BuiltinShelfOrnaments } from '../../theme/BuiltinShelfOrnaments';
import { ThemeImageCrop, ThemePackageBackdropFill, ThemePackageShelfOrnament } from '../../theme/share/ThemePackageFormat';
import { ImageFileSize } from '../../utils/ImageFileSize';
import { ThemeCroppedImage } from './ThemeCroppedImage';
import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { ThemeProgressBar } from '../../theme/ThemeProgressBar';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { HexColor } from '../../utils/HexColor';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { TtsPanelThemeBackground } from '../TtsPanelThemeBackground';
import { BookCover } from '../book/BookCover';
import { HomeTabBarSettingsStore } from '../../utils/HomeTabBarSettingsStore';
import { BookTileLayout } from '../../utils/BookTileLayout';
import { ShelfBackdropLook, ShelfBackdropStore } from '../../utils/ShelfBackdropStore';
import { ShelfCustomBackdrop } from '../home/ShelfCustomBackdrop';
import { BackdropFillFade } from '../home/BackdropFillLayer';
import { ShelfParchment } from '../../utils/ShelfParchment';
import { shelfSpineSurface, shelfSpineTitle } from '../home/ShelfCaseSpineArt';
import { ShelfOrnaments } from '../../utils/ShelfOrnaments';
import { ShelfOrnamentView } from '../home/ShelfOrnamentView';
import { BookshelfDisplaySettingsStore } from '../../utils/BookshelfDisplaySettingsStore';

/** 实景预览里的示例书：固定内容，不读用户书架，没拥有的主题也能看。 */
class SceneBook {
  name: string;
  author: string;
  chapter: string;
  latest: string;
  updated: string;
  percent: number;
  isNew: boolean;

  constructor(name: string, author: string, chapter: string, latest: string, updated: string, percent: number,
    isNew: boolean) {
    this.name = name;
    this.author = author;
    this.chapter = chapter;
    this.latest = latest;
    this.updated = updated;
    this.percent = percent;
    this.isNew = isNew;
  }
}

const SCENE_BOOKS: SceneBook[] = [
  new SceneBook('山野来信', '林溪', '第十二章 灯下', '第八十六章 归途', '2小时前', 38, true),
  new SceneBook('长夜微光', '顾北', '第三章 旧码头', '第四十章 潮声', '昨天', 9, false),
  new SceneBook('人间草木', '沈见青', '第二十一章 槐花', '第二十四章 秋分', '3天前', 72, false),
  new SceneBook('海上来客', '陆行舟', '第七章 灯塔', '第一百零二章 靠岸', '5小时前', 15, true),
  new SceneBook('雪国列车', '白榆', '第一章 站台', '第十八章 隧道', '上周', 0, false),
  new SceneBook('松风阁笔谈', '闻一舟', '第五章 听雨', '第三十章 煮茶', '上周', 54, false),
  new SceneBook('远客', '程砚', '第九章 渡口', '第六十章 故人', '11-02', 100, false),
  new SceneBook('雾里行舟', '苏叶', '第二章 晨雾', '第十二章 拢岸', '10-28', 21, false),
  new SceneBook('半窗明月', '季闲', '第四章 更鼓', '第二十章 残棋', '10-20', 63, false)
];

const SCENE_CONTROL_SIZE: number = 40;
const SCENE_TILE_RATIO: number = 0.735;

// 书柜布局的尺寸，同 utils/ShelfBookcaseLayout（那个文件带着书架数据源，这里不引）。
const CASE_PAD: number = 10;
const CASE_WALL: number = 148;
const CASE_BOOK_MAX: number = 138;
const CASE_LEDGE_TOP: number = 8;
const CASE_LEDGE_FRONT: number = 9;
const CASE_LEDGE_OVERLAP: number = 6;
const CASE_ROW_GAP: number = 20;
const CASE_GAP: number = 2;
const CASE_OBJECT_GAP: number = 7;
const CASE_END_WIDTH: number = 20;
const CASE_END_HEIGHT: number = 96;
/** 没有主题封面时书脊的底色（书架上是各书自己的封面）。 */
const CASE_SPINE_COLORS: string[] = ['#5B4A3F', '#2F4858', '#6B3E3E', '#3E5641', '#4A4063', '#7A6145', '#34495E',
  '#5E3A50', '#44525C'];
/** 摆件挑哪一件放进预览：按这个顺序取用户摆出来的第一件。 */
const CASE_DECO_ORDER: string[] = ['vase', 'clock', 'candle', 'frame', 'radio', 'globe'];
// 书柜预览摆主题包自带摆件时的 kind（不进摆件串）。
const CASE_PACK_DECO: string = 'pack';
// 同 ShelfOrnamentView：深色模式把摆件压暗一些。
const CASE_DECO_DIM: number[] = [0.9, 0, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 1, 0];
const CASE_DECO_PLAIN: number[] = [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

/** 书柜预览里的一件东西：立着的书 book、平放的书 lying、摆件 deco、书挡 end；x、y 相对这一层的左上角。 */
class SceneCaseItem {
  kind: string = 'book';
  index: number = 0;
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
}

class SceneCaseRow {
  index: number = 0;
  items: SceneCaseItem[] = [];
}

/**
 * 主题详情里的实景预览：书架（各种布局）和听书面板，按真实页面的结构、字号与间距画，内容是固定示例。
 * 真实页面改了版式，这里要跟着改：书架见 components/home/BookshelfPage，听书面板见 components/ReaderTtsPlayerPanel。
 */
@Component
export struct ThemeDetailScene {
  @Prop themePack: ThemePack = new ThemePack();
  @Prop previewDark: boolean = false;
  /** shelf 或 listen。 */
  @Prop scene: string = 'shelf';
  @Prop shelfLayout: string = 'companion';
  @Prop ttsThemeId: string = '';
  /** 空串表示不铺首页背景。 */
  @Prop homeBackdropThemeId: string = '';
  /** 进度细条按哪套主题的进度条取色；空串时用强调色。 */
  @Prop progressBarThemeId: string = '';
  /** 编辑器的素材版本：改进度条颜色时主题 ID 不变，靠它重新取色。 */
  @Prop assetRevision: number = 0;
  /** 书架设置 › 书架背景的实景预览传入；有图或颜色时代替首页背景画在书架画面底下。 */
  @Prop customBackdrop: ShelfBackdropLook = new ShelfBackdropLook();
  /** 全屏预览时让出状态栏和底部小白条。 */
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  /** 只看书架布局时不画底栏，免得盖住下面的书。 */
  @Prop showTabBar: boolean = true;
  // 底栏按“外观 › 底栏”里选的第四个页签画，和首页一致。
  @StorageProp('homeExtraTab') homeExtraTab: string = 'none';
  // 书柜布局按书架设置里的书名样式、羊皮纸、摆件、书挡画，和书架一致。
  @StorageProp('bookshelfBookcaseTitleSlip') caseTitleSlip: boolean = true;
  @StorageProp('bookshelfBookcaseTitleStyle') caseTitleStyle: string = 'slip';
  @StorageProp('bookshelfBookcaseParchment') caseParchment: boolean = false;
  @StorageProp('bookshelfBookcaseDecor') caseDecor: boolean = true;
  @StorageProp('bookshelfBookcaseDecorPieces') caseDecorPieces: string = ShelfOrnaments.ALL;
  @StorageProp('bookshelfBookcaseEnds') caseEnds: boolean = true;
  @StorageProp('bookshelfBookcaseEndStyle') caseEndStyle: string = 'board';
  @StorageProp('readerActiveFontFamily') caseFontFamily: string = '';
  // 画面自己的宽度：平铺网格和书架一样按宽度定列数，宽屏多排几列而不是把封面放大。
  @State sceneWidth: number = 360;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.scene === 'listen') {
        this.listenScene()
      } else {
        this.shelfScene()
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const width = Number(newArea.width);
      if (width > 0 && Math.abs(width - this.sceneWidth) >= 1) this.sceneWidth = width;
    })
    .backgroundColor(this.variant().colors.pageColor)
    .clip(true)
    .accessibilityGroup(true)
    .accessibilityText(`${this.scene === 'listen' ? '听书面板' : '书架'}${this.previewDark ? '深色' : '浅色'}效果预览`)
  }

  variant(): ThemeVariant {
    return this.previewDark ? this.themePack.dark : this.themePack.light;
  }

  font(): string {
    return this.themePack.typography.appFontFamily;
  }

  trackColor(): string {
    return this.previewDark ? '#2D3138' : '#E8EAED';
  }

  // ---------- 书架 ----------

  homeBackdrop(): ResourceStr | null {
    return this.homeBackdropThemeId ?
      ThemeAssetRegistry.homeBackdrop(this.homeBackdropThemeId, this.previewDark, this.shelfLayout) : null;
  }

  /** 主题包的页签顶部纯色背景；设了就不画首页背景图。 */
  homeFill(): ThemePackageBackdropFill | null {
    return this.homeBackdropThemeId ?
      ThemeAssetRegistry.homeBackdropFill(this.homeBackdropThemeId, this.previewDark, this.shelfLayout) : null;
  }

  @Builder
  shelfScene() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.themeFullLook()) {
        ShelfCustomBackdrop({ look: this.themeFullLook() ?? ShelfCustomBackdrop.EMPTY, pageColor: this.variant().colors.pageColor,
          dark: this.previewDark })
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
      } else if (ShelfBackdropStore.hasLook(this.customBackdrop) &&
        (this.customBackdrop.display === ShelfBackdropStore.DISPLAY_FULL || !this.customBackdrop.image)) {
        ShelfCustomBackdrop({ look: this.customBackdrop, pageColor: this.variant().colors.pageColor,
          dark: this.previewDark })
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
      } else if (this.customBackdrop.image) {
        ShelfCustomBackdrop({ look: this.customBackdrop, pageColor: this.variant().colors.pageColor,
          dark: this.previewDark })
          .width('100%')
          .position({ x: 0, y: 0 })
      } else if (this.homeFill()) {
        BackdropFillFade({ color: this.homeFill()?.color ?? '', texture: this.homeFill()?.texture ?? '',
          strength: this.homeFill()?.strength ?? 0, pageColor: this.variant().colors.pageColor })
          .width('100%')
          .aspectRatio(ThemeAssetRegistry.HOME_BACKDROP_ASPECT)
          .position({ x: 0, y: 0 })
      } else if (this.homeBackdrop()) {
        this.backdropLayer()
      }
      Column() {
        this.shelfHeader()
        Column({ space: AppSpacing.MD }) {
          if (this.shelfLayout === 'compact') {
            ForEach(SCENE_BOOKS.slice(0, 6), (book: SceneBook, index: number) => {
              this.compactCard(book, index)
            }, (book: SceneBook) => `compact_${book.name}`)
          } else if (this.shelfLayout === 'loose') {
            ForEach(SCENE_BOOKS.slice(0, 5), (book: SceneBook, index: number) => {
              this.looseCard(book, index)
            }, (book: SceneBook) => `loose_${book.name}`)
          } else if (this.shelfLayout === 'tile') {
            this.tileGrid(0, 3)
          } else if (this.shelfLayout === 'bookcase') {
            this.bookcaseRows()
          } else {
            this.companionGreeting()
            this.companionHero(SCENE_BOOKS[0])
            this.companionDots()
            this.companionNote()
            this.companionSectionHeader()
            this.tileGrid(1, 2)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
        .justifyContent(FlexAlign.Start)
        .alignItems(HorizontalAlign.Start)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      if (this.showTabBar) {
        this.tabBar()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 没有自定义背景、主题包设了书架纯色或把书架背景设成全屏时，按主题的设置铺满整个书架画面。 */
  themeFullLook(): ShelfBackdropLook | null {
    if (ShelfBackdropStore.hasLook(this.customBackdrop) || !this.homeBackdropThemeId) return null;
    const fill = ThemeAssetRegistry.shelfBackdropFill(this.homeBackdropThemeId, this.previewDark);
    if (fill) return ShelfBackdropStore.fillLook(fill);
    const display = ThemeAssetRegistry.shelfBackdropDisplay(this.homeBackdropThemeId);
    const image = display ? this.homeBackdrop() : null;
    return display && typeof image === 'string' && image ?
      ShelfBackdropStore.themeLook(display, image, this.previewDark) : null;
  }

  /** 首页背景：贴顶铺满宽度，和首页一样向下淡成页面底色。 */
  @Builder
  backdropLayer() {
    Stack({ alignContent: Alignment.Top }) {
      if (ThemeAssetRegistry.imageCrop(ThemeImageSlots.BACKDROP, this.homeBackdrop(), this.previewDark,
        this.shelfLayout)) {
        ThemeCroppedImage({ src: this.homeBackdrop() ?? '',
          crop: ThemeAssetRegistry.imageCrop(ThemeImageSlots.BACKDROP, this.homeBackdrop(), this.previewDark,
            this.shelfLayout) ?? new ThemeImageCrop() })
          .width('100%')
          .aspectRatio(ThemeAssetRegistry.HOME_BACKDROP_ASPECT)
      } else {
        Image(this.homeBackdrop() as ResourceStr)
          .width('100%')
          .aspectRatio(ThemeAssetRegistry.HOME_BACKDROP_ASPECT)
          .objectFit(ImageFit.Cover)
          .draggable(false)
      }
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
  shelfHeader() {
    Row({ space: 10 }) {
      // 陪伴布局的顶栏左侧不显示标题，问候语就是标题。
      if (this.shelfLayout !== 'companion') {
        Text('书架')
          .fontFamily(this.font())
          .fontSize(AppFontSize.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.variant().colors.primaryTextColor)
      }
      Blank()
      if (this.shelfLayout === 'companion') {
        this.headerButton($r('sys.symbol.folder'))
      }
      this.headerButton($r('sys.symbol.square_stack_3d'))
      this.headerButton($r('sys.symbol.funnel'))
      this.headerButton($r('sys.symbol.more'))
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: this.topInset })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  headerButton(icon: Resource) {
    Stack() {
      SymbolGlyph(icon)
        .fontSize(20)
        .fontColor([this.variant().colors.primaryTextColor])
    }
    .width(SCENE_CONTROL_SIZE)
    .height(SCENE_CONTROL_SIZE)
    .borderRadius(SCENE_CONTROL_SIZE / 2)
    .backgroundColor(HexColor.withOpacity(this.variant().colors.cardColor, 0.72))
    .border({ width: 0.5, color: HexColor.withOpacity(this.variant().colors.dividerColor, 0.8) })
  }

  coverResource(index: number): ResourceStr {
    const covers = ThemeAssetRegistry.themeBookCovers(this.themePack.book.coverAssetId, this.previewDark);
    return covers.length > 0 ? covers[index % covers.length] : '';
  }

  /** 一本书的封面：主题封面（按书轮换）或普通封面，叠主题书架边框。 */
  @Builder
  cover(book: SceneBook, index: number, radius: number) {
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
          .draggable(false)
      } else {
        BookCover({ name: book.name, useBookshelfCover: false,
          placeholderColor: this.variant().colors.accentColor, cornerRadius: radius })
          .width('100%')
          .height('100%')
      }
      if (this.themePack.book.shelfFrameAssetId) {
        Image(ThemeAssetRegistry.themeShelfFrame(this.themePack.book.shelfFrameAssetId, this.previewDark))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .draggable(false)
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(radius)
    .clip(true)
  }

  @Builder
  progressLine(percent: number) {
    Progress({ value: percent, total: 100, type: ProgressType.Linear })
      .width('100%')
      .height(3)
      .color(this.lineFill())
      .backgroundColor(this.lineRest())
  }

  /** 细条的颜色和真实书架一样：主题进度条给了就用（可渐变），否则已读跟强调色。 */
  lineFill(): ResourceColor | LinearGradient {
    const accent = this.variant().colors.accentColor;
    return this.assetRevision >= 0 ?
      ThemeProgressBar.lineFillOf(this.progressBarThemeId, this.previewDark, accent) : accent;
  }

  lineRest(): ResourceColor {
    return this.assetRevision >= 0 ?
      ThemeProgressBar.lineRestOf(this.progressBarThemeId, this.previewDark, this.trackColor()) : this.trackColor();
  }

  progressText(book: SceneBook): string {
    if (book.percent <= 0) return '未读';
    return book.percent >= 100 ? '已读完' : `${book.percent}% · ${book.chapter}`;
  }

  /** 列表卡片右上角的“新”：贴住卡片角。 */
  @Builder
  newCorner() {
    Text('新')
      .fontSize(AppFontSize.MICRO)
      .fontWeight(FontWeight.Medium)
      .fontColor('#FFFFFF')
      .height(18)
      .padding({ left: 8, right: 8 })
      .borderRadius({ topRight: this.themePack.radius.medium, bottomLeft: 10 })
      .backgroundColor(this.variant().colors.dangerColor)
  }

  /** 紧凑：封面与信息块等高，信息块底部是进度文字加细进度条。 */
  @Builder
  compactCard(book: SceneBook, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Row() {
        Column() {
          this.cover(book, index, 8)
        }
        .width(54)
        .height(74)
        Column({ space: AppSpacing.XXS }) {
          Text(book.name)
            .fontFamily(this.font())
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.variant().colors.primaryTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(book.author)
            .fontFamily(this.font())
            .fontSize(AppFontSize.BODY)
            .fontColor(this.variant().colors.subTextColor)
            .maxLines(1)
            .width('100%')
          Blank()
          Text(this.progressText(book))
            .fontFamily(this.font())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.variant().colors.subTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ bottom: AppSpacing.XXS })
          this.progressLine(book.percent)
        }
        .layoutWeight(1)
        .height(74)
        .margin({ left: AppSpacing.LG })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding(AppSpacing.LG)
      .alignItems(VerticalAlign.Top)
      if (book.isNew) {
        this.newCorner()
      }
    }
    .width('100%')
    .borderRadius(this.themePack.radius.medium)
    .backgroundColor(this.variant().colors.cardColor)
    .clip(true)
  }

  /** 宽松：书名和作者贴顶，最新章节标签贴封面底边，卡片底部是进度条和居中的进度文字。 */
  @Builder
  looseCard(book: SceneBook, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: AppSpacing.MD }) {
        Row() {
          Column() {
            this.cover(book, index, 8)
          }
          .width(66)
          .height(93)
          Column() {
            Text(book.name)
              .fontFamily(this.font())
              .fontSize(AppFontSize.BODY_LARGE)
              .lineHeight(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.variant().colors.primaryTextColor)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            Text(`${book.author} · 连载中`)
              .fontFamily(this.font())
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.variant().colors.subTextColor)
              .maxLines(1)
              .width('100%')
              .margin({ top: 6 })
            Blank()
            Row({ space: 6 }) {
              Text(book.updated)
                .fontFamily(this.font())
                .fontSize(AppFontSize.CAPTION)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.variant().colors.accentColor)
                .maxLines(1)
                .flexShrink(0)
              Text(book.latest)
                .fontFamily(this.font())
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.variant().colors.subTextColor)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
            }
            .height(24)
            .padding({ left: 9, right: 9 })
            .borderRadius(12)
            .backgroundColor(HexColor.withOpacity(this.variant().colors.accentColor, 0.1))
          }
          .layoutWeight(1)
          .height(93)
          .margin({ left: AppSpacing.LG })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        Column({ space: AppSpacing.XS }) {
          this.progressLine(book.percent)
          Text(this.progressText(book))
            .fontFamily(this.font())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.variant().colors.subTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
      }
      .width('100%')
      .padding(AppSpacing.LG)
      if (book.isNew) {
        this.newCorner()
      }
    }
    .width('100%')
    .borderRadius(this.themePack.radius.medium)
    .backgroundColor(this.variant().colors.cardColor)
    .clip(true)
  }

  /** 平铺的一格：封面、两行书名、进度文字和细进度条。 */
  @Builder
  tileBook(book: SceneBook, index: number) {
    Column({ space: AppSpacing.XS }) {
      Column() {
        this.cover(book, index, 8)
      }
      .width('100%')
      .aspectRatio(SCENE_TILE_RATIO)
      .borderRadius(8)
      .shadow({ radius: 8, color: this.previewDark ? '#52000000' : '#24000000', offsetX: 0, offsetY: 3 })
      Text(book.name)
        .fontFamily(this.font())
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .height(36)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.variant().colors.primaryTextColor)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.checkmark_circle'))
          .fontSize(13)
          .fontColor([this.variant().colors.subTextColor])
        Text(book.percent <= 0 ? '未读' : `${book.percent}%`)
          .fontFamily(this.font())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.subTextColor)
          .maxLines(1)
      }
      .width('100%')
      .height(18)
      this.progressLine(book.percent)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  tileColumns(): number {
    return BookTileLayout.columnCount(this.sceneWidth);
  }

  tileColumnsTemplate(): string {
    return new Array<string>(this.tileColumns()).fill('1fr').join(' ');
  }

  /** 从第 from 本起排满 rows 行；示例书不够时从头接着排。 */
  tileIndexes(from: number, rows: number): number[] {
    const indexes: number[] = [];
    for (let offset = 0; offset < rows * this.tileColumns(); offset++) indexes.push(from + offset);
    return indexes;
  }

  /** from、rows 只传固定值：列数在里面读状态，宽度变了格子数才会跟着变。 */
  @Builder
  tileGrid(from: number, rows: number) {
    Grid() {
      ForEach(this.tileIndexes(from, rows), (index: number) => {
        GridItem() {
          this.tileBook(SCENE_BOOKS[index % SCENE_BOOKS.length], index)
        }
      }, (index: number) => `tile_${index}`)
    }
    .width('100%')
    .columnsTemplate(this.tileColumnsTemplate())
    .columnsGap(BookTileLayout.columnGap(this.sceneWidth))
    .rowsGap(AppSpacing.XL)
    .scrollBar(BarState.Off)
    .enableScrollInteraction(false)
    .hitTestBehavior(HitTestMode.None)
  }

  // ---------- 书柜 ----------

  /** 示例书的书脊宽高：按书名散列，和书架按书取宽高一个算法（宽 27–38、高为最高的 78%–100%）。 */
  caseHash(text: string): number {
    let value = 2166136261;
    for (let index = 0; index < text.length; index++) {
      value ^= text.charCodeAt(index);
      value = Math.imul(value, 16777619);
    }
    return value >>> 0;
  }

  /** 预览的主题（主题包或内置专属主题）自带书柜摆件时，书柜预览摆它的第一件（让人看到这套主题带什么），不摆书架设置里的。 */
  casePackOrnament(): ThemePackageShelfOrnament | null {
    if (!this.caseDecor) return null;
    const pack = ThemePackRegistry.isPackId(this.themePack.id) ? ThemePackRegistry.get(this.themePack.id) : null;
    const items = pack ? pack.shelfOrnaments : BuiltinShelfOrnaments.of(this.themePack.id);
    const item = items.length > 0 ? items[0] : null;
    return item && ImageFileSize.aspect(item.image) > 0 ? item : null;
  }

  caseDecoWidth(kind: string): number {
    const item = kind === CASE_PACK_DECO ? this.casePackOrnament() : null;
    return item ? ShelfOrnaments.customWidthOf(ImageFileSize.aspect(item.image), item.height) : ShelfOrnaments.width(kind);
  }

  caseDecoHeight(kind: string): number {
    const item = kind === CASE_PACK_DECO ? this.casePackOrnament() : null;
    return item ? ShelfOrnaments.customHeightOf(ImageFileSize.aspect(item.image), item.height) : ShelfOrnaments.height(kind);
  }

  caseDecoKind(): string {
    if (!this.caseDecor) return '';
    if (this.casePackOrnament()) return CASE_PACK_DECO;
    const shown = ShelfOrnaments.shown(this.caseDecorPieces);
    for (const kind of CASE_DECO_ORDER) {
      if (shown.includes(kind)) return kind;
    }
    return '';
  }

  /**
   * 三层书：第一层末尾放一件摆件，第二层开头平放一摞两本，每层书后留一点空、末尾立书挡（书架设置里关了就不立）。
   * 书按示例书轮流取，封面序号接着往下数，主题封面也跟着轮换。
   */
  caseRows(): SceneCaseRow[] {
    const ledge = Math.max(200, this.sceneWidth - AppSpacing.XL * 2);
    const limit = ledge - CASE_PAD;
    const decoKind = this.caseDecoKind();
    const rows: SceneCaseRow[] = [];
    let next = 0;
    for (let r = 0; r < 3; r++) {
      const row = new SceneCaseRow();
      row.index = r;
      let x = CASE_PAD;
      if (r === 1) {
        const lengths = [112, 102];
        const thickness = [24, 21];
        let top = CASE_WALL;
        for (let k = 0; k < 2; k++) {
          const item = new SceneCaseItem();
          item.kind = 'lying';
          item.index = next++;
          item.width = lengths[k];
          item.height = thickness[k];
          top -= thickness[k];
          item.x = x + k * 5;
          item.y = top;
          row.items.push(item);
        }
        x += lengths[0] + CASE_OBJECT_GAP;
      }
      const decoRoom = r === 0 && decoKind ? this.caseDecoWidth(decoKind) + CASE_OBJECT_GAP : 0;
      const endRoom = this.caseEnds ? CASE_END_WIDTH + CASE_GAP : 0;
      const slack = r === 2 ? 46 : 12;
      for (let guard = 0; guard < 20; guard++) {
        const book = SCENE_BOOKS[next % SCENE_BOOKS.length];
        const hash = this.caseHash(`${book.name}${next}`);
        const width = 27 + hash % 12;
        const height = Math.round(CASE_BOOK_MAX * (0.78 + ((hash >>> 8) % 23) / 100));
        if (x + width > limit - decoRoom - endRoom - slack) break;
        const item = new SceneCaseItem();
        item.kind = 'book';
        item.index = next++;
        item.x = x;
        item.y = CASE_WALL - height;
        item.width = width;
        item.height = height;
        row.items.push(item);
        x += width + CASE_GAP;
      }
      if (decoRoom > 0) {
        const deco = new SceneCaseItem();
        deco.kind = 'deco';
        deco.x = x + CASE_OBJECT_GAP - CASE_GAP;
        deco.width = this.caseDecoWidth(decoKind);
        deco.height = this.caseDecoHeight(decoKind);
        deco.y = CASE_WALL - deco.height;
        row.items.push(deco);
        x = deco.x + deco.width + CASE_GAP;
      }
      if (this.caseEnds) {
        const end = new SceneCaseItem();
        end.kind = 'end';
        end.x = x;
        end.y = CASE_WALL - CASE_END_HEIGHT;
        end.width = CASE_END_WIDTH;
        end.height = CASE_END_HEIGHT;
        row.items.push(end);
      }
      rows.push(row);
    }
    return rows;
  }

  caseRowKey(row: SceneCaseRow): string {
    const items = row.items.map((item: SceneCaseItem) => `${item.kind}${item.x}`).join('_');
    return `case_${row.index}_${items}_${this.caseTitleSlip}${this.caseTitleStyle}${this.caseParchment}` +
      `${this.caseEndStyle}${this.previewDark}${this.themePack.id}${this.themePack.book.coverAssetId}`;
  }

  @Builder
  casePackPiece(width: number, height: number) {
    Image(this.previewDark && this.casePackOrnament()?.imageDark ? this.casePackOrnament()?.imageDark ?? '' :
      this.casePackOrnament()?.image ?? '')
      .width(width)
      .height(height)
      .objectFit(ImageFit.Contain)
      .draggable(false)
      .colorFilter(this.previewDark && this.casePackOrnament()?.dimInDark !== false ? CASE_DECO_DIM : CASE_DECO_PLAIN)
  }

  @Builder
  bookcaseRows() {
    Column({ space: CASE_ROW_GAP }) {
      ForEach(this.caseRows(), (row: SceneCaseRow) => {
        this.caseRow(row)
      }, (row: SceneCaseRow) => this.caseRowKey(row))
    }
    .width('100%')
    .padding({ top: AppSpacing.SM })
  }

  /** 一层：白搁板（上表面一条、前沿一条，颜色同书架），上面摆书、摆件和书挡。 */
  @Builder
  caseRow(row: SceneCaseRow) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Row()
          .width('100%')
          .height(CASE_LEDGE_TOP)
          .linearGradient({ angle: 180, colors: this.previewDark ? [['#303238', 0], ['#45474E', 1]] :
            [['#EFEAE1', 0], ['#FEFDFB', 1]] })
      }
      .width('100%')
      .padding({ left: 4, right: 4 })
      .position({ x: 0, y: CASE_WALL - CASE_LEDGE_OVERLAP })
      Row()
        .width('100%')
        .height(CASE_LEDGE_FRONT)
        .position({ x: 0, y: CASE_WALL - CASE_LEDGE_OVERLAP + CASE_LEDGE_TOP })
        .borderRadius({ bottomLeft: 3, bottomRight: 3 })
        .linearGradient({ angle: 180, colors: this.previewDark ?
          [['#5A5C64', 0], ['#5A5C64', 0.11], ['#3A3C43', 0.12], ['#202226', 1]] :
          [['#FFFFFF', 0], ['#FFFFFF', 0.11], ['#F5F2EC', 0.12], ['#D9D2C6', 1]] })
        .shadow({ radius: 14, color: this.previewDark ? '#B3000000' : '#5C463624', offsetY: 8 })
      ForEach(row.items, (item: SceneCaseItem) => {
        Stack({ alignContent: Alignment.TopStart }) {
          if (item.kind === 'book' || item.kind === 'lying') {
            this.caseSpine(SCENE_BOOKS[item.index % SCENE_BOOKS.length], item.index, item.width, item.height,
              item.kind === 'lying')
          } else if (item.kind === 'deco' && this.caseDecoKind() === CASE_PACK_DECO) {
            this.casePackPiece(item.width, item.height)
          } else if (item.kind === 'deco') {
            ShelfOrnamentView({ kind: this.caseDecoKind(), dark: this.previewDark, still: true,
              accent: this.variant().colors.accentColor })
          } else {
            this.caseBookend()
          }
        }
        .width(item.width)
        .height(item.height)
        .position({ x: item.x, y: item.y })
      }, (item: SceneCaseItem) => `${item.kind}_${item.index}_${item.x}`)
    }
    .width('100%')
    .height(CASE_WALL - CASE_LEDGE_OVERLAP + CASE_LEDGE_TOP + CASE_LEDGE_FRONT)
  }

  casePaper(book: SceneBook): string {
    return ShelfParchment.paletteColor(book.name);
  }

  caseSpineColor(index: number): string {
    return CASE_SPINE_COLORS[index % CASE_SPINE_COLORS.length];
  }

  /**
   * 一本书的书脊，画法同书架：包封面时封面按 Cover 裁进书脊，叠圆柱明暗、两道压槽和书脚暗角；
   * 羊皮纸时是纯色纸面。书名按书架设置的样式写，“书脊显示书名”关了就不写。平放时 width 是书长。
   */
  @Builder
  caseSpine(book: SceneBook, index: number, width: number, height: number, lying: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.caseParchment) {
          shelfSpineSurface({ width: width, height: height, lying: lying, look: ShelfParchment.look(this.casePaper(book)),
            bands: this.caseTitleStyle !== ShelfParchment.STYLE_GILT })
        } else {
          if (this.coverResource(index)) {
            Image(this.coverResource(index))
              .width(width)
              .height(height)
              .objectFit(ImageFit.Cover)
              .draggable(false)
          } else {
            Column()
              .width(width)
              .height(height)
              .backgroundColor(this.caseSpineColor(index))
          }
          Column()
            .width(width)
            .height(height)
            .linearGradient({ angle: lying ? 180 : 90, colors: [['#8F000000', 0], ['#29000000', 0.08], ['#57FFFFFF', 0.21],
              ['#14FFFFFF', 0.36], ['#00000000', 0.56], ['#33000000', 0.84], ['#94000000', 1]] })
          Row()
            .width(lying ? width : Math.max(0.6, width * 0.02))
            .height(lying ? Math.max(0.6, height * 0.02) : height)
            .position({ x: lying ? 0 : width * 0.12, y: lying ? height * 0.12 : 0 })
            .backgroundColor('#29000000')
          Row()
            .width(lying ? width : Math.max(0.6, width * 0.02))
            .height(lying ? Math.max(0.6, height * 0.02) : height)
            .position({ x: lying ? 0 : width * 0.86, y: lying ? height * 0.86 : 0 })
            .backgroundColor('#2E000000')
          if (!lying) {
            Column()
              .width(width)
              .height(height * 0.14)
              .position({ x: 0, y: height * 0.86 })
              .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#57000000', 1]] })
          }
        }
        if (this.caseTitleSlip) {
          shelfSpineTitle({ title: book.name, style: this.caseTitleStyle, width: width, height: height, lying: lying,
            look: ShelfParchment.look(this.caseParchment ? this.casePaper(book) :
              (this.coverResource(index) ? '#3A342E' : this.caseSpineColor(index))),
            paper: this.caseParchment, fontFamily: this.caseFontFamily })
        }
      }
      .width(width)
      .height(height)
      .borderRadius(2)
      .clip(true)
    }
    .width(width)
    .height(height)
    .shadow({ radius: 7, color: this.caseCastColor(), offsetX: 4, offsetY: 2 })
  }

  caseCastColor(): string {
    return this.previewDark ? '#9E000000' : '#5C302418';
  }

  caseTint(alpha: number): string {
    return HexColor.withOpacity(this.variant().colors.accentColor, alpha);
  }

  /** 层末书挡，三种样式同书架（BookshelfPage.shelfCaseBookend）。 */
  @Builder
  caseBookend() {
    if (BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(this.caseEndStyle) === 'metal') {
      Row()
        .width(7)
        .height(CASE_END_HEIGHT)
        .borderRadius({ topLeft: 3.5, topRight: 3.5 })
        .linearGradient({ angle: 90, colors: this.previewDark ?
          [['#2F3236', 0], ['#8C9298', 0.3], ['#5D6268', 0.6], ['#3D4146', 1]] :
          [['#8B9095', 0], ['#E9ECEE', 0.3], ['#C3C8CC', 0.6], ['#9EA3A8', 1]] })
        .shadow({ radius: 4, color: this.caseCastColor(), offsetX: 3, offsetY: 2 })
      Row()
        .width(1)
        .height(CASE_END_HEIGHT - 4)
        .borderRadius(0.5)
        .backgroundColor(this.previewDark ? '#A9AFB5' : '#F7F8F9')
        .opacity(0.8)
        .position({ x: 1, y: 2 })
      Row()
        .width(18)
        .height(2.5)
        .borderRadius({ topRight: 1.25, bottomRight: 1.25 })
        .linearGradient({ angle: 180, colors: this.previewDark ? [['#8C9298', 0], ['#3D4146', 1]] :
          [['#E9ECEE', 0], ['#9EA3A8', 1]] })
        .position({ x: 5, y: CASE_END_HEIGHT - 2.5 })
    } else if (BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(this.caseEndStyle) === 'acrylic') {
      Row()
        .width(16)
        .height(CASE_END_HEIGHT)
        .borderRadius({ topLeft: 4, topRight: 4, bottomLeft: 1, bottomRight: 1 })
        .linearGradient({ angle: 90, colors: [[this.caseTint(this.previewDark ? 0.6 : 0.55), 0],
          [this.caseTint(this.previewDark ? 0.18 : 0.2), 0.22], [this.caseTint(this.previewDark ? 0.18 : 0.2), 0.78],
          [this.caseTint(this.previewDark ? 0.6 : 0.55), 1]] })
        .border({ width: { left: 1, top: 1 }, color: this.previewDark ? '#59FFFFFF' : '#D9FFFFFF',
          radius: { topLeft: 4, topRight: 4, bottomLeft: 1, bottomRight: 1 } })
        .shadow({ radius: 6, color: this.caseCastColor(), offsetX: 3, offsetY: 2 })
      Row()
        .width(2)
        .height(CASE_END_HEIGHT * 0.4)
        .borderRadius(1)
        .linearGradient({ angle: 180, colors: [[this.previewDark ? '#59FFFFFF' : '#D9FFFFFF', 0], ['#00FFFFFF', 1]] })
        .position({ x: 3, y: 4 })
    } else {
      Row()
        .width(4)
        .height(CASE_END_HEIGHT - 3)
        .borderRadius({ topRight: 3 })
        .linearGradient({ angle: 90, colors: this.previewDark ? [['#2A2C31', 0], ['#1F2125', 1]] :
          [['#D8D0C3', 0], ['#C7BEAF', 1]] })
        .position({ x: 11, y: 3 })
        .shadow({ radius: 5, color: this.caseCastColor(), offsetX: 3, offsetY: 2 })
      Row()
        .width(12)
        .height(CASE_END_HEIGHT)
        .borderRadius({ topLeft: 6, topRight: 3 })
        .linearGradient({ angle: 90, colors: this.previewDark ?
          [['#2E3036', 0], ['#5C5F67', 0.18], ['#45484F', 0.62], ['#2E3036', 1]] :
          [['#E2DBCF', 0], ['#FFFFFF', 0.18], ['#F4F1EB', 0.62], ['#E2DBCF', 1]] })
        .border({ width: { top: 1 }, color: this.previewDark ? '#6E717A' : '#FFFFFF',
          radius: { topLeft: 6, topRight: 3 } })
      Row()
        .width(14)
        .height(4)
        .borderRadius({ topRight: 2 })
        .linearGradient({ angle: 180, colors: this.previewDark ? [['#5C5F67', 0], ['#2E3036', 1]] :
          [['#FFFFFF', 0], ['#E2DBCF', 1]] })
        .position({ x: 10, y: CASE_END_HEIGHT - 4 })
    }
  }

  @Builder
  companionGreeting() {
    Column({ space: AppSpacing.XS }) {
      Text('下午好')
        .fontFamily(this.font())
        .fontSize(AppFontSize.HEADLINE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.variant().colors.accentColor)
      Text('今天读了 24 分钟，接着读《山野来信》吧')
        .fontFamily(this.font())
        .fontSize(AppFontSize.BODY)
        .fontColor(this.variant().colors.subTextColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.XS, bottom: AppSpacing.SM })
  }

  /** 陪伴布局顶上那本正在读的书：大封面在左，右边是书名、上次读到的章节和继续阅读。 */
  @Builder
  companionHero(book: SceneBook) {
    Row({ space: AppSpacing.XXL }) {
      Column() {
        this.cover(book, 0, 6)
      }
      .width(104)
      .height(146)
      .borderRadius(6)
      .shadow({ radius: 18, color: this.previewDark ? '#73000000' : '#38000000', offsetX: 6, offsetY: 10 })
      Column() {
        Text(book.name)
          .fontFamily(this.font())
          .fontSize(AppFontSize.HEADLINE)
          .lineHeight(32)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.variant().colors.accentColor)
          .maxLines(2)
          .width('100%')
        Text(`${book.author} 著`)
          .fontFamily(this.font())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.subTextColor)
          .width('100%')
          .margin({ top: AppSpacing.XS })
        Blank()
        Text('上次读到 · 昨天')
          .fontFamily(this.font())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.subTextColor)
          .width('100%')
        Text(book.chapter)
          .fontFamily(this.font())
          .fontSize(AppFontSize.BODY_LARGE)
          .lineHeight(22)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.variant().colors.primaryTextColor)
          .maxLines(1)
          .width('100%')
          .margin({ top: AppSpacing.XS })
        Row({ space: AppSpacing.XS }) {
          Text('继续阅读')
            .fontFamily(this.font())
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.variant().colors.accentColor)
          SymbolGlyph($r('sys.symbol.arrow_right'))
            .fontSize(14)
            .fontColor([this.variant().colors.accentColor])
        }
        .height(34)
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        .borderRadius(17)
        .backgroundColor(HexColor.withOpacity(this.variant().colors.accentColor, 0.12))
        .margin({ top: AppSpacing.MD })
      }
      .layoutWeight(1)
      .height(146)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.XS, bottom: AppSpacing.XL })
  }

  /** 继续阅读轮播下面的圆点。 */
  @Builder
  companionDots() {
    Row({ space: 5 }) {
      Row()
        .width(16)
        .height(5)
        .borderRadius(3)
        .backgroundColor(this.variant().colors.accentColor)
      Row()
        .width(5)
        .height(5)
        .borderRadius(3)
        .backgroundColor(HexColor.withOpacity(this.variant().colors.subTextColor, 0.4))
      Row()
        .width(5)
        .height(5)
        .borderRadius(3)
        .backgroundColor(HexColor.withOpacity(this.variant().colors.subTextColor, 0.4))
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  noteBarHeights(): number[] {
    return [22, 15, 6, 32, 16, 26, 25];
  }

  /** 阅读小记卡片：今日阅读时长和近七天的柱子。 */
  @Builder
  companionNote() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.SM }) {
        SymbolGlyph($r('sys.symbol.book_pages'))
          .fontSize(18)
          .fontColor([this.variant().colors.accentColor])
        Text('阅读小记')
          .fontFamily(this.font())
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.variant().colors.accentColor)
        Blank()
        Text('阅读统计')
          .fontFamily(this.font())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.subTextColor)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(12)
          .fontColor([this.variant().colors.subTextColor])
      }
      .width('100%')
      Row({ space: AppSpacing.LG }) {
        Column({ space: AppSpacing.XS }) {
          Text('今日阅读')
            .fontFamily(this.font())
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.variant().colors.subTextColor)
          Row({ space: AppSpacing.XS }) {
            Text('24')
              .fontFamily(this.font())
              .fontSize(AppFontSize.HEADLINE)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.variant().colors.accentColor)
            Text('分钟')
              .fontFamily(this.font())
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.variant().colors.subTextColor)
          }
          .alignItems(VerticalAlign.Bottom)
        }
        .alignItems(HorizontalAlign.Start)
        Row()
          .width(0.5)
          .height(48)
          .backgroundColor(this.variant().colors.dividerColor)
        Column({ space: AppSpacing.SM }) {
          Row({ space: 4 }) {
            ForEach(this.noteBarHeights(), (barHeight: number, index: number) => {
              Row()
                .width(16)
                .height(barHeight)
                .borderRadius(4)
                .backgroundColor(index === 6 ? this.variant().colors.accentColor :
                  HexColor.withOpacity(this.variant().colors.accentColor, 0.28))
            }, (barHeight: number, index: number) => `note_bar_${index}`)
          }
          .height(32)
          .alignItems(VerticalAlign.Bottom)
          Text('近 7 天 3小时48分 · 已连续读了 22 天')
            .fontFamily(this.font())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.variant().colors.subTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(this.themePack.radius.card)
    .backgroundColor(this.variant().colors.cardColor)
    .margin({ bottom: AppSpacing.SM })
  }

  @Builder
  companionSectionHeader() {
    Row() {
      Text('书架里，还有故事')
        .fontFamily(this.font())
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.variant().colors.primaryTextColor)
      Blank()
      Text(`共 ${SCENE_BOOKS.length} 本`)
        .fontFamily(this.font())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.variant().colors.subTextColor)
    }
    .width('100%')
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS, bottom: AppSpacing.XS })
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

  /** 悬浮底栏：整套导航图标，书架选中。 */
  @Builder
  tabBar() {
    Row() {
      ForEach(this.navigationTabs(), (tabId: string) => {
        Column({ space: 2 }) {
          Image(ThemeAssetRegistry.navigationIcon(this.themePack.navigation.iconPackId, tabId,
            tabId === 'bookshelf', this.previewDark))
            .width(this.hidesLabels() ? 32 : 24)
            .height(this.hidesLabels() ? 32 : 24)
            .fillColor(tabId === 'bookshelf' ? this.variant().colors.accentColor :
              this.variant().colors.subTextColor)
            .draggable(false)
          if (!this.hidesLabels()) {
            Text(this.tabLabel(tabId))
              .fontFamily(this.font())
              .fontSize(AppFontSize.MICRO)
              .fontColor(tabId === 'bookshelf' ? this.variant().colors.accentColor :
                this.variant().colors.subTextColor)
          }
        }
        .layoutWeight(1)
      }, (tabId: string) => tabId)
    }
    .width('calc(100% - 48vp)')
    .height(58)
    .margin({ bottom: AppSpacing.LG + this.bottomInset })
    .alignItems(VerticalAlign.Center)
    .borderRadius(29)
    .backgroundColor(HexColor.withOpacity(this.variant().colors.cardColor, 0.9))
    .border({ width: 0.5, color: HexColor.withOpacity(this.variant().colors.dividerColor, 0.8) })
    .shadow({ radius: 20, color: this.previewDark ? '#66000000' : '#24000000', offsetX: 0, offsetY: 6 })
  }

  // ---------- 听书面板（朗读模式） ----------

  @Builder
  listenScene() {
    Stack({ alignContent: Alignment.TopStart }) {
      TtsPanelThemeBackground({ themeId: this.ttsThemeId, darkMode: this.previewDark })
      Column({ space: AppSpacing.LG }) {
        this.listenHeader()
        this.listenReadingCard()
        this.progressLine(42)
        this.listenMainControls()
        Row() {
          this.listenSecondary($r('sys.symbol.timer'), '定时')
          this.listenSoundAdjust('1.0x')
          this.listenSecondary($r('sys.symbol.list_bullet'), '目录')
          this.listenSecondary($r('sys.symbol.stop_circle'), '停止')
        }
        .width('100%')
        .padding({ top: AppSpacing.XS })
      }
      .width('100%')
      .height('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: this.topInset + 8, bottom: this.bottomInset + 12 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  listenHeader() {
    Row() {
      Stack() {
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(20)
          .fontColor([this.variant().colors.primaryTextColor])
      }
      .width(SCENE_CONTROL_SIZE)
      .height(SCENE_CONTROL_SIZE)
      .borderRadius(SCENE_CONTROL_SIZE / 2)
      .backgroundColor(HexColor.withOpacity(this.variant().colors.cardColor, 0.72))
      .border({ width: 0.5, color: HexColor.withOpacity(this.variant().colors.dividerColor, 0.8) })
      Column({ space: AppSpacing.XXS }) {
        Text(SCENE_BOOKS[0].name)
          .fontFamily(this.font())
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.variant().colors.primaryTextColor)
          .maxLines(1)
        Text('正在朗读')
          .fontFamily(this.font())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.variant().colors.subTextColor)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      Column()
        .width(SCENE_CONTROL_SIZE)
        .height(SCENE_CONTROL_SIZE)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 朗读卡片：小封面和章节名，下面是正文，当前句高亮；底部是音色下拉。 */
  @Builder
  listenReadingCard() {
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.MD }) {
        Column() {
          this.cover(SCENE_BOOKS[0], 0, 6)
        }
        .width(42)
        .height(56)
        Column({ space: AppSpacing.XXS }) {
          Text(SCENE_BOOKS[0].chapter)
            .fontFamily(this.font())
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.variant().colors.primaryTextColor)
            .maxLines(1)
          Text('第 12 / 86 章')
            .fontFamily(this.font())
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.variant().colors.subTextColor)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Column() {
        Text() {
          Span('雨停的时候，檐下还挂着水珠。她把灯芯拨亮了些，翻开那本旧书。')
            .fontColor(this.variant().colors.subTextColor)
          Span('纸页泛黄，墨迹却还清楚。')
            .fontColor(this.variant().colors.primaryTextColor)
            .fontWeight(FontWeight.Medium)
            .textBackgroundStyle({ color: HexColor.withOpacity(this.variant().colors.accentColor, 0.16), radius: 4 })
          Span('窗外起了风，吹得帘子轻轻晃动，她没有抬头。远处传来更鼓，一声，又一声。灯花落了下来，书页翻过去，' +
            '故事才刚刚开始。门外有人收了伞，在阶前跺了跺脚上的泥。来人不再劝，只把一盏新茶搁在案角。')
            .fontColor(this.variant().colors.subTextColor)
        }
        .fontFamily(this.font())
        .fontSize(AppFontSize.BODY_LARGE)
        .lineHeight(28)
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Start)
      .clip(true)
      Row() {
        Text('晓晓 · 温柔女声')
          .fontFamily(this.font())
          .fontSize(AppFontSize.BODY)
          .fontColor(this.variant().colors.primaryTextColor)
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([this.variant().colors.subTextColor])
      }
      .width('100%')
      .height(44)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(this.themePack.radius.medium)
      .backgroundColor(this.previewDark ? '#1FFFFFFF' : '#0F000000')
    }
    .width('100%')
    .layoutWeight(1)
    .padding(AppSpacing.LG)
    .borderRadius(this.themePack.radius.large)
    .backgroundColor(this.previewDark ? '#991C1C1E' : '#B3FFFFFF')
    .border({ width: 0.5, color: this.previewDark ? '#26FFFFFF' : '#E6FFFFFF' })
  }

  /** 主控制区：上一章、大号播放键、下一章。 */
  @Builder
  listenMainControls() {
    Row() {
      Stack() {
        SymbolGlyph($r('sys.symbol.backward_end_fill'))
          .fontSize(30)
          .fontColor([this.variant().colors.primaryTextColor])
      }
      .width(56)
      .height(56)
      Stack() {
        SymbolGlyph($r('sys.symbol.pause_fill'))
          .fontSize(30)
          .fontColor([ThemeRuntime.onAccentColor(this.variant().colors.buttonColor)])
      }
      .width(68)
      .height(68)
      .borderRadius(34)
      .backgroundColor(this.variant().colors.buttonColor)
      .shadow({ radius: 16, color: this.previewDark ? '#66000000' : '#33000000', offsetX: 0, offsetY: 6 })
      Stack() {
        SymbolGlyph($r('sys.symbol.forward_end_fill'))
          .fontSize(30)
          .fontColor([this.variant().colors.primaryTextColor])
      }
      .width(56)
      .height(56)
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceEvenly)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  listenSecondary(icon: Resource, label: string) {
    Column({ space: AppSpacing.XS }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.variant().colors.primaryTextColor])
      Text(label)
        .fontFamily(this.font())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.variant().colors.subTextColor)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(56)
    .justifyContent(FlexAlign.Center)
  }

  /** 倍速格：和播放面板一样用自绘的刻度仪表图标（倍速与音量增益在同一面板）。 */
  @Builder
  listenSoundAdjust(label: string) {
    Column({ space: AppSpacing.XS }) {
      Image($r('app.media.ic_tts_sound_adjust'))
        .width(22)
        .height(22)
        .fillColor(this.variant().colors.primaryTextColor)
      Text(label)
        .fontFamily(this.font())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.variant().colors.subTextColor)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(56)
    .justifyContent(FlexAlign.Center)
  }
}
