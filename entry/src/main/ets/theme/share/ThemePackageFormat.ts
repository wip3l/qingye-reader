/**
 * .qytheme 主题包的格式定义与纯逻辑（不依赖系统接口，Node 回归脚本可直接加载）。
 *
 * 包是一个 ZIP：manifest.json（格式、版本、名称、作者、所需能力、可选的资源清单）+ theme.json（方案设置、
 * 方案排版、可选的强调规则、字体绑定和包内部件）+ assets/（图片、矢量图和可选字体）。
 *
 * 格式 1 由应用导出：素材按内容哈希命名并逐个登记在清单里。格式 2 面向手写的主题包：清单里的 assets 可以省略，
 * 素材用 assets/ 下的文件名引用，应用导入时自己枚举、嗅探类型并计算摘要；theme.json 的 parts 节能带上
 * 主题自己的配色、素材和令牌，导入后注册为一个主题（ID 为 pack:<packageId>），自定义方案的各部件指向它。
 * 内置主题的素材随应用安装，包里只写部件来源 ID，不复制内置图片，也就不会把付费素材带出去。
 */

export const QYTHEME_FORMAT: string = 'qytheme';
export const QYTHEME_FORMAT_VERSION: number = 2;
export const QYTHEME_EXTENSION: string = '.qytheme';
export const QYTHEME_ASSET_PREFIX: string = 'qytheme-asset:';
/** 安装后的主题包作为主题的 ID 前缀；pack:self 在包内指代这个包自己，导入时换成真正的 ID。 */
export const PACK_THEME_PREFIX: string = 'pack:';
export const PACK_SELF_THEME_ID: string = 'pack:self';

export class ThemePackageFeatures {
  static readonly CUSTOM_SCHEME: string = 'custom-scheme-v1';
  static readonly READER_LAYOUT: string = 'reader-layout-v1';
  static readonly EMPHASIS_RULES: string = 'emphasis-rules-v3';
  static readonly FONTS: string = 'fonts-v1';
  static readonly THEME_PARTS: string = 'theme-parts-v1';
  // 方案自己覆盖的完整配色与强调气泡（customLightPalette 等字段）；老版本不认得这些字段，导入会少颜色。
  static readonly SCHEME_OVERRIDES: string = 'scheme-overrides-v1';
  // 角饰模式只有左上或只有右下一张图；老版本要求两张都在，导入会直接报错，所以只在用到时写进 requires。
  static readonly READER_SINGLE_CORNER: string = 'reader-single-corner-v1';
  // covers 超过 8 张（现在最多 16 张）；老版本最多收 8 张，多了导入直接报错，所以只在用到时写进 requires。
  static readonly BOOK_COVERS_16: string = 'book-covers-16-v1';
  // covers 或 coversDark 超过 16 张（现在各最多 32 张）；只认得 16 张的版本两套都按 16 张查，多了导入直接报错，
  // 所以只在用到时写进 requires。
  static readonly BOOK_COVERS_32: string = 'book-covers-32-v1';
  // 气泡边框用了位图（PNG / WebP / JPG），或只有边框没有端饰；老版本只收 SVG 边框且要求端饰，导入会直接报错，
  // 所以只在用到时写进 requires。拉伸设置（frameSlice 等）老版本会忽略，不用声明。
  static readonly BUBBLE_FRAME: string = 'bubble-frame-v1';
  // 气泡端饰或书架边框用了位图（浅色、深色任意一张）；老版本这两处只收 SVG，导入会直接报错，
  // 所以只在用到时写进 requires。
  static readonly BITMAP_CAP_SHELF_FRAME: string = 'bitmap-cap-shelf-frame-v1';
  // 素材超过 64 个（现在最多 128 个）；老版本最多收 64 个，多了导入直接报错，所以只在用到时写进 requires。
  static readonly ASSETS_128: string = 'assets-128-v1';
  // 素材超过 128 个（现在最多 192 个）；只认得 128 个的版本多了导入直接报错，所以只在用到时写进 requires。
  static readonly ASSETS_192: string = 'assets-192-v1';
  // 卡片、输入框、文字、分割线、强调、按钮、危险色，阅读正文与页眉页脚色，听书天空色与面板底色，
  // 或方案里的这些颜色、启动文案颜色用了 #AARRGGBB；老版本这些只收六位，导入会报错或丢掉颜色，所以只在用到时写进 requires。
  static readonly COLOR_ALPHA: string = 'color-alpha-v1';
  // 导航图标没带书架、发现、我的这三个（只换轻应用、插件页签或“听”“足迹”的图标）；老版本要求三个齐全，
  // 导入会直接报错，所以只在用到时写进 requires。读包时不强求声明。
  static readonly NAVIGATION_PARTIAL: string = 'navigation-partial-v1';
  static readonly KNOWN: string[] = [
    ThemePackageFeatures.CUSTOM_SCHEME,
    ThemePackageFeatures.READER_LAYOUT,
    ThemePackageFeatures.EMPHASIS_RULES,
    ThemePackageFeatures.FONTS,
    ThemePackageFeatures.THEME_PARTS,
    ThemePackageFeatures.SCHEME_OVERRIDES,
    ThemePackageFeatures.READER_SINGLE_CORNER,
    ThemePackageFeatures.BOOK_COVERS_16,
    ThemePackageFeatures.BUBBLE_FRAME,
    ThemePackageFeatures.BITMAP_CAP_SHELF_FRAME,
    ThemePackageFeatures.ASSETS_128,
    ThemePackageFeatures.COLOR_ALPHA,
    ThemePackageFeatures.BOOK_COVERS_32,
    ThemePackageFeatures.ASSETS_192,
    ThemePackageFeatures.NAVIGATION_PARTIAL
  ];
}

export class ThemePackageLimits {
  static readonly MAX_PACKAGE_BYTES: number = 80 * 1024 * 1024;
  static readonly MAX_TOTAL_UNCOMPRESSED: number = 160 * 1024 * 1024;
  /** 不小于 AnimatedImagePolicy.MAX_PLAY_BYTES，能上传播放的动图也能随主题包导出。 */
  static readonly MAX_IMAGE_BYTES: number = 25 * 1024 * 1024;
  static readonly MAX_FONT_BYTES: number = 40 * 1024 * 1024;
  static readonly MAX_VECTOR_BYTES: number = 5 * 1024 * 1024;
  static readonly MAX_JSON_BYTES: number = 1024 * 1024;
  // 素材总数上限。超过 MID_MAX_ASSETS 时清单要声明 assets-192-v1，超过 LEGACY_MAX_ASSETS 时要声明 assets-128-v1。
  static readonly MAX_ASSETS: number = 192;
  // 只认得 assets-128-v1 的版本的素材上限。
  static readonly MID_MAX_ASSETS: number = 128;
  // 老版本应用的素材上限。
  static readonly LEGACY_MAX_ASSETS: number = 64;
  // 素材之外还有 manifest.json、theme.json 和目录条目，留出余量。
  static readonly MAX_ZIP_ENTRIES: number = 208;
  static readonly MAX_RULES: number = 200;
  static readonly MAX_NAME_LENGTH: number = 24;
  static readonly MAX_AUTHOR_LENGTH: number = 24;
  static readonly MAX_DESCRIPTION_LENGTH: number = 120;
  static readonly MAX_VERSION_LENGTH: number = 32;
  // 浅色（covers）和深色（coversDark）各自的上限。
  static readonly MAX_COVERS: number = 32;
  // 只认得 book-covers-16-v1 的版本的上限（两套都查）：任一套超过它时清单要声明 book-covers-32-v1。
  static readonly MID_MAX_COVERS: number = 16;
  // 老版本应用的封面上限：covers 超过它时清单要声明 book-covers-16-v1。
  static readonly LEGACY_MAX_COVERS: number = 8;
  static readonly MAX_STARTUP_TEXT_LENGTH: number = 40;
}

/** 这份清单允许的素材个数：声明了 assets-192-v1 放到 192 个，assets-128-v1 放到 128 个，否则按老版本的 64 个。 */
export function maxAssetsFor(requires: string[]): number {
  if (requires.includes(ThemePackageFeatures.ASSETS_192)) return ThemePackageLimits.MAX_ASSETS;
  return requires.includes(ThemePackageFeatures.ASSETS_128) ? ThemePackageLimits.MID_MAX_ASSETS :
    ThemePackageLimits.LEGACY_MAX_ASSETS;
}

/** 素材数量超出时的提示：没超总上限、只是少声明了功能时说明要声明哪个。 */
export function tooManyAssetsMessage(count: number, requires: string[]): string {
  if (count <= ThemePackageLimits.MAX_ASSETS && !requires.includes(ThemePackageFeatures.ASSETS_192)) {
    if (count > ThemePackageLimits.MID_MAX_ASSETS) {
      return `主题包素材超过 ${ThemePackageLimits.MID_MAX_ASSETS} 个时 requires 要包含 ${ThemePackageFeatures.ASSETS_192}`;
    }
    if (!requires.includes(ThemePackageFeatures.ASSETS_128)) {
      return `主题包素材超过 ${ThemePackageLimits.LEGACY_MAX_ASSETS} 个时 requires 要包含 ${ThemePackageFeatures.ASSETS_128}`;
    }
  }
  return '主题包素材数量超出上限';
}

/** 导出时按素材个数要声明的功能（超过 64 个要 assets-128-v1，再超过 128 个还要 assets-192-v1）。 */
export function assetFeaturesFor(count: number): string[] {
  const features: string[] = [];
  if (count > ThemePackageLimits.LEGACY_MAX_ASSETS) features.push(ThemePackageFeatures.ASSETS_128);
  if (count > ThemePackageLimits.MID_MAX_ASSETS) features.push(ThemePackageFeatures.ASSETS_192);
  return features;
}

export class ThemePackageAssetKinds {
  static readonly IMAGE: string = 'image';
  static readonly FONT: string = 'font';
  static readonly VECTOR: string = 'vector';
}

const IMAGE_EXTENSIONS: string[] = ['png', 'jpg', 'webp', 'gif', 'bmp'];
const FONT_EXTENSIONS: string[] = ['ttf', 'otf', 'ttc'];
const VECTOR_EXTENSIONS: string[] = ['svg'];

export class ThemePackageAsset {
  id: string = '';
  path: string = '';
  kind: string = ThemePackageAssetKinds.IMAGE;
  size: number = 0;
  sha256: string = '';
  // 字体的显示名；图片为空。
  name: string = '';
}

/** 再导出时保留的原始主题包信息，只用于展示。 */
export class ThemePackageCredits {
  packageId: string = '';
  name: string = '';
  author: string = '';
}

export class ThemePackageManifest {
  format: string = QYTHEME_FORMAT;
  formatVersion: number = QYTHEME_FORMAT_VERSION;
  packageId: string = '';
  name: string = '';
  author: string = '';
  exportedAt: number = 0;
  appVersion: string = '';
  requires: string[] = [];
  assets: ThemePackageAsset[] = [];
  // 格式 2 新增：作者自定的版本号与说明，以及部件缺省时回退到的内置主题。
  version: string = '';
  description: string = '';
  baseTheme: string = '';
  // baseTheme 里 plain-default 的含义版本：2 是素笺；没写（素笺之前导出的包、旧版编辑器）指原默认主题。
  baseRevision: number = 0;
  credits: ThemePackageCredits | null = null;
  // 清单里是否写了 assets；没写时由导入方枚举 assets/ 目录补全。
  assetsDeclared: boolean = true;
}

/** 方案排版或强调规则引用到的字体。assetId 为空表示导出时没有附带字体文件。 */
export class ThemePackageFont {
  family: string = '';
  name: string = '';
  assetId: string = '';
}

export class ThemePackageEmphasis {
  enabled: boolean = false;
  // ReaderRegexFontRule 的 JSON 形式（schemaVersion 3）。
  rulesJson: string = '';
}

// ---- 包内部件（格式 2） ----

export class ThemePackagePartColors {
  pageColor: string = '';
  cardColor: string = '';
  inputColor: string = '';
  primaryTextColor: string = '';
  subTextColor: string = '';
  dividerColor: string = '';
  accentColor: string = '';
  buttonColor: string = '';
  dangerColor: string = '';
}

export class ThemePackagePartReader {
  backgroundColor: string = '';
  textColor: string = '';
  subTextColor: string = '';
  contentTone: string = '';
  // 'ornaments'：左上、右下角饰；'image'：整图背景（可再带角饰叠在上面，老版本只显示整图）；
  // 'none'：只有底色；空：沿用基底主题。
  backgroundMode: string = '';
  // 角饰可以只有一张（另一角空着，需要 reader-single-corner-v1）；两张是同一个素材时右下角旋转 180° 显示。
  leading: string = '';
  trailing: string = '';
  image: string = '';
  imageFit: string = 'cover';
  // 左上、右下角饰各自的显示大小，相对默认尺寸（短边 × 0.36，夹在 112–260vp）的倍数；
  // 老版本不认得这两个字段，按 1 显示。
  leadingScale: number = 1;
  trailingScale: number = 1;
  // 左上、右下角饰各自离屏幕边缘的距离，相对默认边距（短边 × 0.025，夹在 8–22vp）的倍数，0 是贴边；
  // 老版本不认得这两个字段，按 1 显示。
  leadingInset: number = 1;
  trailingInset: number = 1;
}

export const READER_ORNAMENT_SCALE_MIN: number = 0.5;
/** 3 倍在手机上已经超过屏幕宽度（默认尺寸是短边的 0.36），显示时夹到短边：角饰最大铺满屏幕宽度。只认到 2 的旧版本应用按 2 显示。 */
export const READER_ORNAMENT_SCALE_MAX: number = 3;
export const READER_ORNAMENT_INSET_MAX: number = 3;

/** 角饰边距倍数：缺省或非法值当 1，0 是贴边；其余夹在 0–3，保留两位小数。 */
export function normalizeOrnamentInset(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value)) return 1;
  const clamped = Math.max(0, Math.min(READER_ORNAMENT_INSET_MAX, value));
  return Math.round(clamped * 100) / 100;
}

/** 缺省、0 或非法值都当 1；其余夹在 0.5–3，保留两位小数。 */
export function normalizeOrnamentScale(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value) || value <= 0) return 1;
  const clamped = Math.max(READER_ORNAMENT_SCALE_MIN, Math.min(READER_ORNAMENT_SCALE_MAX, value));
  return Math.round(clamped * 100) / 100;
}

/** 标题饰图大小倍数的上下限：比正文角饰放得开，放大后仍受版心宽度（左侧时 30%）限制。 */
export const CHAPTER_HEAD_SCALE_MIN: number = 0.5;
export const CHAPTER_HEAD_SCALE_MAX: number = 10;

/** 缺省、0 或非法值都当 1；其余夹在 0.5–10，保留两位小数。 */
export function normalizeChapterHeadScale(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value) || value <= 0) return 1;
  const clamped = Math.max(CHAPTER_HEAD_SCALE_MIN, Math.min(CHAPTER_HEAD_SCALE_MAX, value));
  return Math.round(clamped * 100) / 100;
}

/** 角饰模式只填了左上或右下其中一张。 */
export function readerHasSingleCorner(reader: ThemePackagePartReader | null | undefined): boolean {
  if (!reader || reader.backgroundMode !== 'ornaments') return false;
  return !reader.leading !== !reader.trailing;
}

export function partsUseSingleCorner(parts: ThemePackageParts | null | undefined): boolean {
  if (!parts) return false;
  return (!!parts.light && readerHasSingleCorner(parts.light.reader)) ||
    (!!parts.dark && readerHasSingleCorner(parts.dark.reader));
}

export class ThemePackagePartEmphasis {
  mode: string = '';
  bubbleStyle: string = '';
  color: string = '';
  textColor: string = '';
}

/**
 * 段评气泡（含本章说）的外观，写在每个模式自己的部件里。字段都可以空着：空着的沿用强调气泡样式推出来的样子。
 * 书源设置了段评颜色时仍以书源为准。旧版本应用不认这一节，段评照旧跟强调气泡样式走。
 */
export class ThemePackageCommentBubble {
  /** COMMENT_BUBBLE_SHAPES 之一；空串跟随强调气泡样式。 */
  shape: string = '';
  /** 圆角占气泡高的比例 0–0.5，只对 rounded 有效；负数用默认值。 */
  radius: number = -1;
  fill: string = '';
  stroke: string = '';
  text: string = '';
  /** COMMENT_BUBBLE_ORNAMENTS 之一（'none' 表示不画，'custom' 用 ornamentImage）；空串跟随强调气泡样式。 */
  ornament: string = '';
  ornamentColor: string = '';
  /**
   * 气泡图：整只气泡（含尾巴）的一张透明底图片。包里是素材引用；运行时是本机 URI。'none' 表示这个模式不用图片
   * （另一模式的图不沿用过来）。方案覆盖里只会是 'none' 或 pack:<packageId>（取那个包同一模式的气泡图与拉伸设置）。
   * 写了图片时形状、圆角、描边不再生效，底色只在 imageTint 时用来染色。旧版本应用不认，照旧画形状。
   */
  image: string = '';
  /** 左右拉伸线（占图宽的比例 0–0.49）；只用 left / right，图片按比例缩放，竖直方向不拉伸。null 用默认位置。 */
  imageSlice: ThemePackageBubbleSlice | null = null;
  /** 文字区离四边的比例；文字区的高度对齐气泡高（字号 × 1.32）。null 用默认位置。 */
  imageText: ThemePackageBubbleSlice | null = null;
  /** 中间部分：空串拉伸，'round' 平铺。 */
  imageRepeat: string = '';
  /** 气泡折到两行时前一段：空串裁到文字区底边（不画尾巴），'full' 画整图。 */
  imageBreak: string = '';
  /** 整张图染成底色（fill，没写时用推导出的底色）。 */
  imageTint: boolean = false;
  /** ornament 为 'custom' 时的角标图；方案覆盖里同样写 pack:<packageId>。 */
  ornamentImage: string = '';
  /** 'topLeft' / 'bottomRight'；空串是右上。 */
  ornamentCorner: string = '';
  /** 角标大小倍数 0.5–1.5；负数为 1。 */
  ornamentSize: number = -1;
}

/** outline 是默认的透明描边（颜色跟正文墨色），其余三种是实心气泡。 */
export const COMMENT_BUBBLE_SHAPES: string[] = ['outline', 'pill', 'rounded', 'cut'];
export const COMMENT_BUBBLE_SHAPE_NAMES: string[] = ['描边', '胶囊', '圆角', '切角'];
export const COMMENT_BUBBLE_DEFAULT_RADIUS: number = 0.2;
export const COMMENT_BUBBLE_RADIUS_MAX: number = 0.5;
/** 阅读页内置的小图形，与 ReaderCommentBubblePainter 画得出的一致。 */
export const COMMENT_BUBBLE_ORNAMENTS: string[] = [
  'none', 'star', 'sparkle', 'dot', 'moon', 'leaf', 'sprig', 'rose', 'paw', 'seal', 'diamond', 'pendant', 'scroll',
  'cord', 'signal', 'frame', 'sketch', 'postcard', 'folio', 'custom'
];
export const COMMENT_BUBBLE_ORNAMENT_NAMES: string[] = [
  '无', '星', '小星', '圆点', '月', '叶', '枝', '花', '爪印', '印章', '菱形', '坠饰', '卷轴',
  '绳结', '信号', '内框', '描影', '信封', '书签', '自定义图片'
];
/** 自定义角标图的位置；空串（右上）不写进包。 */
export const COMMENT_ORNAMENT_CORNERS: string[] = ['topLeft', 'topRight', 'bottomRight'];
export const COMMENT_ORNAMENT_CORNER_NAMES: string[] = ['左上', '右上', '右下'];
export const COMMENT_ORNAMENT_SIZE_MIN: number = 0.5;
export const COMMENT_ORNAMENT_SIZE_MAX: number = 1.5;
/** 气泡图在文字区上方、下方最多超出气泡高的比例；超过时编辑器提示可能压到上下行。 */
export const COMMENT_IMAGE_OVERHANG_TOP: number = 0.38;
export const COMMENT_IMAGE_OVERHANG_BOTTOM: number = 0.6;
export const COMMENT_IMAGE_NONE: string = 'none';
export class CommentImageRepeat {
  static readonly ROUND: string = 'round';
}
export class CommentImageBreak {
  static readonly FULL: string = 'full';
}

/** 这份段评设置用的是气泡图（不是 'none'、也不是空串）。 */
export function commentBubbleHasImage(source: ThemePackageCommentBubble | null | undefined): boolean {
  return !!source && typeof source.image === 'string' && !!source.image && source.image !== COMMENT_IMAGE_NONE;
}

/** 默认拉伸线：左右各“图高 × 0.6”，最多各占图宽的 30%（和强调气泡边框一样）。aspect 是图宽 / 图高。 */
export function defaultCommentImageSlice(aspect: number): ThemePackageBubbleSlice {
  const slice = new ThemePackageBubbleSlice();
  const ratio = aspect > 0 && isFinite(aspect) ? aspect : 3;
  const end = Math.round(Math.min(0.6 / ratio, 0.3) * 100) / 100;
  slice.left = end;
  slice.right = end;
  return slice;
}

/** 默认文字区：左右各“图高 × 0.35”最多 25%，上 12%、下 20%（尾巴一般画在下方）。 */
export function defaultCommentImageText(aspect: number): ThemePackageBubbleSlice {
  const box = new ThemePackageBubbleSlice();
  const ratio = aspect > 0 && isFinite(aspect) ? aspect : 3;
  const end = Math.round(Math.min(0.35 / ratio, 0.25) * 100) / 100;
  box.left = end;
  box.right = end;
  box.top = 0.12;
  box.bottom = 0.2;
  return box;
}

export function commentImageSliceOrDefault(source: ThemePackageCommentBubble, aspect: number): ThemePackageBubbleSlice {
  const slice = normalizeBubbleFrameSlice(source.imageSlice);
  if (!slice) return defaultCommentImageSlice(aspect);
  slice.top = 0;
  slice.bottom = 0;
  return slice;
}

export function commentImageTextOrDefault(source: ThemePackageCommentBubble, aspect: number): ThemePackageBubbleSlice {
  return normalizeBubbleFrameSlice(source.imageText) || defaultCommentImageText(aspect);
}

/** 文字区上方、下方超出气泡高的比例 [上, 下]；编辑器用它提示可能压到上下行。 */
export function commentImageOverhang(text: ThemePackageBubbleSlice): number[] {
  const body = Math.max(0.02, 1 - text.top - text.bottom);
  return [text.top / body, text.bottom / body];
}

const COMMENT_BUBBLE_COLOR: RegExp = /^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/;

/** 不认得的形状、图形和颜色都清成空串（沿用），圆角夹到 0–0.5；读包、读本机设置和编辑器都走它。 */
export function normalizeCommentBubble(source: ThemePackageCommentBubble | null | undefined): ThemePackageCommentBubble {
  const result = new ThemePackageCommentBubble();
  if (!source || typeof source !== 'object') return result;
  const text = (value: string | undefined): string => typeof value === 'string' ? value.trim() : '';
  const color = (value: string | undefined): string => {
    const raw = text(value);
    return COMMENT_BUBBLE_COLOR.test(raw) ? raw.toUpperCase() : '';
  };
  const shape = text(source.shape);
  result.shape = COMMENT_BUBBLE_SHAPES.includes(shape) ? shape : '';
  const radius = typeof source.radius === 'number' && isFinite(source.radius) ? source.radius : -1;
  result.radius = radius < 0 ? -1 : Math.round(Math.min(COMMENT_BUBBLE_RADIUS_MAX, radius) * 100) / 100;
  result.fill = color(source.fill);
  result.stroke = color(source.stroke);
  result.text = color(source.text);
  const ornament = text(source.ornament);
  result.ornament = COMMENT_BUBBLE_ORNAMENTS.includes(ornament) ? ornament : '';
  result.ornamentColor = color(source.ornamentColor);
  // 素材引用、本机 URI、'none' 或 pack:<id>，都原样保留；读包时已经校验过引用。
  result.image = limitChars(text(source.image), 2000);
  if (result.image && result.image !== COMMENT_IMAGE_NONE) {
    result.imageSlice = normalizeBubbleFrameSlice(source.imageSlice);
    if (result.imageSlice) {
      result.imageSlice.top = 0;
      result.imageSlice.bottom = 0;
    }
    result.imageText = normalizeBubbleFrameSlice(source.imageText);
    result.imageRepeat = source.imageRepeat === CommentImageRepeat.ROUND ? CommentImageRepeat.ROUND : '';
    result.imageBreak = source.imageBreak === CommentImageBreak.FULL ? CommentImageBreak.FULL : '';
    result.imageTint = source.imageTint === true;
  }
  result.ornamentImage = limitChars(text(source.ornamentImage), 2000);
  const corner = text(source.ornamentCorner);
  result.ornamentCorner = corner === 'topLeft' || corner === 'bottomRight' ? corner : '';
  const size = typeof source.ornamentSize === 'number' && isFinite(source.ornamentSize) ? source.ornamentSize : -1;
  result.ornamentSize = size < 0 ? -1 : Math.round(Math.max(COMMENT_ORNAMENT_SIZE_MIN,
    Math.min(COMMENT_ORNAMENT_SIZE_MAX, size)) * 20) / 20;
  return result;
}

export function commentBubbleIsEmpty(source: ThemePackageCommentBubble | null | undefined): boolean {
  const value = normalizeCommentBubble(source);
  return !value.shape && value.radius < 0 && !value.fill && !value.stroke && !value.text && !value.ornament &&
    !value.ornamentColor && !value.image && !value.ornamentImage && !value.ornamentCorner && value.ornamentSize < 0;
}

/** 气泡图与它的拉伸设置（image 起的六项）从 source 抄到 target。 */
export function copyCommentImage(target: ThemePackageCommentBubble, source: ThemePackageCommentBubble): void {
  target.image = source.image || '';
  target.imageSlice = source.imageSlice ? normalizeBubbleFrameSlice(source.imageSlice) : null;
  target.imageText = source.imageText ? normalizeBubbleFrameSlice(source.imageText) : null;
  target.imageRepeat = source.imageRepeat || '';
  target.imageBreak = source.imageBreak || '';
  target.imageTint = source.imageTint === true;
}

/**
 * 包里某个模式实际用的段评设置：气泡图、角标图各自取这个模式的，没有就用另一种模式的（只给了一种模式时两种都用），
 * 这个模式写了 'none' 时不沿用。其余字段只看这个模式。两种模式都没有任何设置时返回 null。
 */
export function commentBubbleFor(parts: ThemePackageParts | null | undefined,
  dark: boolean): ThemePackageCommentBubble | null {
  if (!parts) return null;
  const ownVariant = dark ? parts.dark : parts.light;
  const otherVariant = dark ? parts.light : parts.dark;
  const own = ownVariant && ownVariant.commentBubble ? normalizeCommentBubble(ownVariant.commentBubble) : null;
  const other = otherVariant && otherVariant.commentBubble ? normalizeCommentBubble(otherVariant.commentBubble) : null;
  if (!own && !other) return null;
  const result = own || new ThemePackageCommentBubble();
  if (!result.image && other && commentBubbleHasImage(other)) copyCommentImage(result, other);
  if (!result.ornamentImage && other && other.ornamentImage) {
    result.ornamentImage = other.ornamentImage;
    if (!result.ornament && other.ornament === 'custom') result.ornament = 'custom';
    if (!result.ornamentCorner) result.ornamentCorner = other.ornamentCorner;
    if (result.ornamentSize < 0) result.ornamentSize = other.ornamentSize;
  }
  return commentBubbleIsEmpty(result) ? null : result;
}

/** 只写设了的字段。 */
export function encodeCommentBubble(source: ThemePackageCommentBubble): Record<string, Object> {
  const value = normalizeCommentBubble(source);
  const record: Record<string, Object> = {};
  if (value.shape) record['shape'] = value.shape;
  if (value.radius >= 0) record['radius'] = value.radius;
  if (value.fill) record['fill'] = value.fill;
  if (value.stroke) record['stroke'] = value.stroke;
  if (value.text) record['text'] = value.text;
  if (value.ornament) record['ornament'] = value.ornament;
  if (value.ornamentColor) record['ornamentColor'] = value.ornamentColor;
  if (value.image) {
    record['image'] = value.image;
    if (value.image !== COMMENT_IMAGE_NONE) {
      if (value.imageSlice) {
        const slice: Record<string, Object> = {};
        slice['left'] = value.imageSlice.left;
        slice['right'] = value.imageSlice.right;
        record['imageSlice'] = slice;
      }
      if (value.imageText) record['imageText'] = JSON.parse(JSON.stringify(value.imageText)) as Object;
      if (value.imageRepeat) record['imageRepeat'] = value.imageRepeat;
      if (value.imageBreak) record['imageBreak'] = value.imageBreak;
      if (value.imageTint) record['imageTint'] = true;
    }
  }
  if (value.ornamentImage) record['ornamentImage'] = value.ornamentImage;
  if (value.ornamentCorner) record['ornamentCorner'] = value.ornamentCorner;
  if (value.ornamentSize >= 0) record['ornamentSize'] = value.ornamentSize;
  return record;
}

export class ThemePackageVariantParts {
  colors: ThemePackagePartColors = new ThemePackagePartColors();
  reader: ThemePackagePartReader = new ThemePackagePartReader();
  emphasis: ThemePackagePartEmphasis = new ThemePackagePartEmphasis();
  // 本机旧记录里没有。
  commentBubble: ThemePackageCommentBubble | null = null;
  /** 标题强调；null 表示主题不设置（标题保持原样）。本机旧记录里没有，旧版本应用不认。 */
  titleEmphasis: ThemePackagePartEmphasis | null = null;
  // 章首装饰，整节不写表示这个模式不设置；本机旧记录里没有。
  chapterHead: ThemePackageChapterHead | null = null;
}

/** 标题强调的气泡样式写成它时，和正文强调用同一套样式与素材。 */
export const TITLE_BUBBLE_SAME_AS_EMPHASIS: string = 'emphasis';
/** 方案自己的标题气泡（包里 titleBubble 那套素材）作为气泡样式时的 ID 后缀：pack:<packageId>:title。 */
export const PACK_TITLE_BUBBLE_SUFFIX: string = ':title';

export function packTitleBubbleStyleId(packThemeIdValue: string): string {
  return `${packThemeIdValue}${PACK_TITLE_BUBBLE_SUFFIX}`;
}

export function isPackTitleBubbleStyle(styleId: string): boolean {
  return isPackThemeId(styleId) && styleId.endsWith(PACK_TITLE_BUBBLE_SUFFIX);
}

export function titleEmphasisIsEmpty(value: ThemePackagePartEmphasis | null | undefined): boolean {
  return !value || !(value.mode || value.bubbleStyle || value.color || value.textColor);
}

/**
 * 章首装饰：章节标题旁的饰图、分段标题第一段（“第十二章”那一行）的颜色，和首字装饰（放大占几行，可垫印章图）。
 * 写在每个模式自己的部件里，字段都可以空着。旧版本应用不认这一节，标题和正文照旧显示。
 */
export class ThemePackageChapterHead {
  /**
   * 饰图：包里是素材引用，运行时是本机 URI。这个模式没写时沿用另一种模式的那张（连同位置和大小，
   * 见 chapterHeadFor）。
   */
  image: string = '';
  /** CHAPTER_HEAD_PLACEMENTS 之一；空串是标题左侧。 */
  placement: string = '';
  /** 饰图大小倍数 0.5–10。左侧时 1 表示和整组标题一样高，上方、下方时 1 表示约一个标题字高。 */
  scale: number = 1;
  /**
   * 上方、下方时饰图的横向对齐：CHAPTER_HEAD_ALIGNS 之一，空串跟着读者的标题对齐。左侧时不用（饰图紧贴标题，
   * 整组跟标题对齐）。旧版本应用不认，按跟随标题显示。
   */
  align: string = '';
  /** 上方、下方时在对齐位置上再左右挪：-1–1，单位是半个版心宽，正数向右；挪不出版心。旧版本应用不认，按 0 显示。 */
  offset: number = 0;
  /**
   * 饰图与标题文字的间距，单位是标题字号，0–CHAPTER_HEAD_GAP_MAX；-1 用默认（上方、下方 0.3，左侧 0.35）。
   * 留给饰图的空白跟着变，不会压到正文。旧版本应用不认，按默认显示。
   */
  gap: number = -1;
  /** 分段标题第一段的颜色（可带透明度）；空串和标题同色。读者没开标题分段时不生效。 */
  numberColor: string = '';
  /**
   * 首字装饰占几行：0 不处理，2–4。这个模式没设时沿用另一种模式的整套首字设置（样式、行数、印章图、字占比，
   * 颜色没另写时也跟着），见 chapterHeadFor。
   */
  dropCapLines: number = 0;
  /**
   * 首字样式：空串下沉（首字占 dropCapLines 行、后文绕排）；DROP_CAP_STYLE_RAISE 放大（首字一样高，但底边对齐
   * 第一行、向上抬出，只有第一行绕排）。不认得的值按下沉；旧版本应用不认这个字段，也按下沉显示。
   */
  dropCapStyle: string = '';
  /** 首字底下的印章图（包里是素材引用，运行时是本机 URI）；空串只放大不垫图。 */
  dropCapImage: string = '';
  /** 首字颜色（可带透明度）；空串和正文同色。 */
  dropCapColor: string = '';
  /** 垫印章图时字高占印章边长的比例 0.4–0.9。 */
  dropCapRatio: number = DROP_CAP_RATIO_DEFAULT;
}

export const DROP_CAP_RATIO_DEFAULT: number = 0.62;
export const DROP_CAP_STYLE_RAISE: string = 'raise';
export const DROP_CAP_LINES_MAX: number = 4;

/** 首字行数：2–4 原样；不认得的值在有印章图时按 2 行，否则不处理。桌面编辑器的工程里行数可能是字符串。 */
export function normalizeDropCapLines(value: number | string | null | undefined, hasImage: boolean): number {
  const lines = Number(value);
  if (lines === 2 || lines === 3 || lines === DROP_CAP_LINES_MAX) return lines;
  return hasImage ? 2 : 0;
}

export function normalizeDropCapStyle(value: string | null | undefined): string {
  return value === DROP_CAP_STYLE_RAISE ? DROP_CAP_STYLE_RAISE : '';
}
export const DROP_CAP_RATIO_MIN: number = 0.4;
export const DROP_CAP_RATIO_MAX: number = 0.9;

export function normalizeDropCapRatio(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value) || value <= 0) return DROP_CAP_RATIO_DEFAULT;
  return Math.round(Math.max(DROP_CAP_RATIO_MIN, Math.min(DROP_CAP_RATIO_MAX, value)) * 100) / 100;
}

/** side：紧贴标题文字、上下居中于整组标题；top / bottom：在标题上方、下方单独占一行，横向按 align 摆。 */
export const CHAPTER_HEAD_PLACEMENTS: string[] = ['side', 'top', 'bottom'];
export const CHAPTER_HEAD_PLACEMENT_NAMES: string[] = ['标题左侧', '标题上方', '标题下方'];
/** 上方、下方饰图的横向对齐；空串跟着读者的标题对齐。 */
export const CHAPTER_HEAD_ALIGNS: string[] = ['', 'left', 'center', 'right'];
export const CHAPTER_HEAD_ALIGN_NAMES: string[] = ['跟随标题', '靠左', '居中', '靠右'];
export const CHAPTER_HEAD_GAP_MAX: number = 2;

export function normalizeChapterHeadAlign(value: string | null | undefined): string {
  return value === 'left' || value === 'center' || value === 'right' ? value : '';
}

/** 左右微调：缺省或非法值当 0，夹在 -1–1，保留两位小数。 */
export function normalizeChapterHeadOffset(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value)) return 0;
  return Math.round(Math.max(-1, Math.min(1, value)) * 100) / 100;
}

/** 与标题的间距：缺省、负数或非法值当 -1（用默认），其余夹在 0–CHAPTER_HEAD_GAP_MAX，保留两位小数。 */
export function normalizeChapterHeadGap(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value) || value < 0) return -1;
  return Math.round(Math.min(CHAPTER_HEAD_GAP_MAX, value) * 100) / 100;
}

/** 间距没设时的默认值（单位标题字号）：左侧略宽一点，竖向排列的标题和图之间不显挤。 */
export function chapterHeadDefaultGap(placement: string): number {
  return placement === 'top' || placement === 'bottom' ? 0.3 : 0.35;
}
/** 方案覆盖里表示“不用章首装饰”（来源主题带了也不显示）。 */
export const CHAPTER_HEAD_NONE: string = 'none';

export function normalizeChapterHead(value: ThemePackageChapterHead | null | undefined): ThemePackageChapterHead {
  const result = new ThemePackageChapterHead();
  if (!value || typeof value !== 'object') return result;
  result.image = typeof value.image === 'string' ? value.image : '';
  result.placement = value.placement === 'top' || value.placement === 'bottom' ? value.placement : '';
  result.scale = normalizeChapterHeadScale(value.scale);
  // 本机旧记录里没有这三项。
  result.align = normalizeChapterHeadAlign(value.align);
  result.offset = normalizeChapterHeadOffset(value.offset);
  result.gap = normalizeChapterHeadGap(value.gap);
  result.numberColor = typeof value.numberColor === 'string' && HEX_COLOR.test(value.numberColor) ?
    value.numberColor.toUpperCase() : '';
  // 本机旧记录里没有首字这几项。只写了印章图没写行数时按 2 行。
  result.dropCapImage = typeof value.dropCapImage === 'string' ? value.dropCapImage : '';
  result.dropCapLines = normalizeDropCapLines(value.dropCapLines, !!result.dropCapImage);
  result.dropCapStyle = normalizeDropCapStyle(value.dropCapStyle);
  result.dropCapColor = typeof value.dropCapColor === 'string' && HEX_COLOR.test(value.dropCapColor) ?
    value.dropCapColor.toUpperCase() : '';
  result.dropCapRatio = normalizeDropCapRatio(value.dropCapRatio);
  return result;
}

export function chapterHeadIsEmpty(value: ThemePackageChapterHead | null | undefined): boolean {
  return !value || !(value.image || value.numberColor || value.dropCapLines > 0 || value.dropCapImage ||
    value.dropCapColor);
}

/**
 * 某个模式下实际用的章首装饰：饰图取这个模式的，没有就用另一种模式的（位置、大小、对齐、微调、间距跟着那张图）；
 * 序号行颜色各模式用各的。什么都没有时返回 null。
 */
export function chapterHeadFor(parts: ThemePackageParts | null | undefined, dark: boolean): ThemePackageChapterHead | null {
  if (!parts) return null;
  const ownVariant = dark ? parts.dark : parts.light;
  const otherVariant = dark ? parts.light : parts.dark;
  const own = normalizeChapterHead(ownVariant ? ownVariant.chapterHead : null);
  const other = normalizeChapterHead(otherVariant ? otherVariant.chapterHead : null);
  const result = new ThemePackageChapterHead();
  const imageSource = own.image ? own : (other.image ? other : null);
  if (imageSource) {
    result.image = imageSource.image;
    result.placement = imageSource.placement;
    result.scale = imageSource.scale;
    result.align = imageSource.align;
    result.offset = imageSource.offset;
    result.gap = imageSource.gap;
  }
  result.numberColor = own.numberColor;
  const capSource = own.dropCapLines > 0 ? own : (other.dropCapLines > 0 ? other : null);
  if (capSource) {
    result.dropCapLines = capSource.dropCapLines;
    result.dropCapStyle = capSource.dropCapStyle;
    result.dropCapImage = capSource.dropCapImage;
    result.dropCapRatio = capSource.dropCapRatio;
    result.dropCapColor = own.dropCapColor || capSource.dropCapColor;
  }
  return chapterHeadIsEmpty(result) ? null : result;
}

export class ThemePackageTtsPanel {
  artwork: string = '';
  skyColor: string = '';
  surfaceColor: string = '';
  glowColor: string = '';
}

/**
 * 首页底栏图标（书架、发现、我的）。SVG 按主题色染色，位图保持原色；选中态图标可选，没给的页签选中时仍用普通图标。
 * listen / footprint 是可选第四个页签“听”“足迹”的图标，可以不给（用基底主题的图标）；旧版本应用会忽略。
 * hub / hubSelected 是“轻应用”页签的图标，plugins 是插件底栏页签的图标，都可选；旧版本应用会忽略。
 * 书架、发现、我的三个普通图标要么都给，要么都不给（只换别的页签时要声明 navigation-partial-v1）。
 * labels 为 'hidden' 时底栏只显示图标。
 * search / searchSelected 是旧版底栏“搜索”页签的图标：读包时照收但不显示；导出时缺了就用发现的图标补上，
 * 旧版本应用要求四个图标齐全才肯导入。
 */
export class ThemePackageNavigation {
  bookshelf: string = '';
  explore: string = '';
  search: string = '';
  mine: string = '';
  bookshelfSelected: string = '';
  exploreSelected: string = '';
  searchSelected: string = '';
  mineSelected: string = '';
  listen: string = '';
  footprint: string = '';
  listenSelected: string = '';
  footprintSelected: string = '';
  hub: string = '';
  hubSelected: string = '';
  labels: string = '';
  // 插件底栏页签的图标。键是插件 ID（这个插件的所有底栏页签）或“插件 ID:页签 ID”（只这一个页签，优先）。
  // 本机旧记录里没有这个字段，读的时候按空的算。
  plugins: Record<string, ThemePackageNavigationPluginIcon> = {};
}

/** 一个插件底栏页签的图标，两张都可选；选中态没给时选中也用 icon，icon 没给时用插件自带的图标。 */
export class ThemePackageNavigationPluginIcon {
  icon: string = '';
  iconSelected: string = '';
}

export const NAVIGATION_ICON_KEYS: string[] = [
  'bookshelf', 'explore', 'search', 'mine', 'bookshelfSelected', 'exploreSelected', 'searchSelected', 'mineSelected',
  'listen', 'footprint', 'listenSelected', 'footprintSelected', 'hub', 'hubSelected'
];

/** 一个包最多给多少个插件页签换图标。 */
export const MAX_NAVIGATION_PLUGIN_ICONS: number = 32;

// 与插件清单的 ID 规则一致（见 pluginengine 的 parsePluginHomeTabId）。
const NAVIGATION_PLUGIN_ID_RE: RegExp = /^[a-z0-9][a-z0-9._-]{2,63}$/;
const NAVIGATION_PLUGIN_TAB_RE: RegExp = /^[a-z0-9][a-z0-9._-]{0,31}$/i;

/** plugins 的键：插件 ID，或“插件 ID:页签 ID”。 */
export function isNavigationPluginKey(key: string): boolean {
  const value = key || '';
  const sep = value.indexOf(':');
  if (sep < 0) return NAVIGATION_PLUGIN_ID_RE.test(value);
  return NAVIGATION_PLUGIN_ID_RE.test(value.substring(0, sep)) &&
    NAVIGATION_PLUGIN_TAB_RE.test(value.substring(sep + 1));
}

/** 至少有一张图的插件页签键，按字母排好。 */
export function navigationPluginKeys(navigation: ThemePackageNavigation | null | undefined): string[] {
  if (!navigation || !navigation.plugins) return [];
  const plugins = navigation.plugins;
  return Object.keys(plugins).filter((key: string): boolean => {
    const item = plugins[key];
    return !!item && (!!item.icon || !!item.iconSelected);
  }).sort();
}

/** 某个插件页签键的普通或选中态图标；没有时空串。 */
export function navigationPluginIcon(navigation: ThemePackageNavigation | null | undefined, key: string,
  selected: boolean): string {
  if (!navigation || !navigation.plugins) return '';
  const item = navigation.plugins[key];
  if (!item) return '';
  return (selected ? item.iconSelected : item.icon) || '';
}

/**
 * 编辑器里的图标格子：普通页签就是 NAVIGATION_ICON_KEYS 里的字段名；插件页签写成 plugin:<键>，
 * 选中态再加 #selected。
 */
export const NAVIGATION_PLUGIN_SLOT_PREFIX: string = 'plugin:';
const NAVIGATION_PLUGIN_SLOT_SELECTED: string = '#selected';

export function navigationPluginSlot(pluginKey: string, selected: boolean): string {
  return `${NAVIGATION_PLUGIN_SLOT_PREFIX}${pluginKey}${selected ? NAVIGATION_PLUGIN_SLOT_SELECTED : ''}`;
}

/** 插件页签格子的键；不是插件页签格子时空串。 */
export function navigationSlotPluginKey(slot: string): string {
  if (!slot || !slot.startsWith(NAVIGATION_PLUGIN_SLOT_PREFIX)) return '';
  let key = slot.substring(NAVIGATION_PLUGIN_SLOT_PREFIX.length);
  if (key.endsWith(NAVIGATION_PLUGIN_SLOT_SELECTED)) {
    key = key.substring(0, key.length - NAVIGATION_PLUGIN_SLOT_SELECTED.length);
  }
  return isNavigationPluginKey(key) ? key : '';
}

export function isNavigationSlot(slot: string): boolean {
  return NAVIGATION_ICON_KEYS.includes(slot) || !!navigationSlotPluginKey(slot);
}

export function navigationSlotSelected(slot: string): boolean {
  return navigationSlotPluginKey(slot) ? slot.endsWith(NAVIGATION_PLUGIN_SLOT_SELECTED) : slot.endsWith('Selected');
}

/** 选中态格子对应的普通图标格子；普通图标格子原样返回。 */
export function navigationSlotNormal(slot: string): string {
  const pluginKey = navigationSlotPluginKey(slot);
  if (pluginKey) return navigationPluginSlot(pluginKey, false);
  return slot.endsWith('Selected') ? slot.substring(0, slot.length - 'Selected'.length) : slot;
}

export function navigationSlotValue(navigation: ThemePackageNavigation | null | undefined, slot: string): string {
  if (!navigation) return '';
  const pluginKey = navigationSlotPluginKey(slot);
  if (pluginKey) return navigationPluginIcon(navigation, pluginKey, navigationSlotSelected(slot));
  if (!NAVIGATION_ICON_KEYS.includes(slot)) return '';
  return (navigation as Object as Record<string, string>)[slot] || '';
}

/** 写一个格子；插件页签两张图都空了就去掉这个键。 */
export function setNavigationSlotValue(navigation: ThemePackageNavigation, slot: string, value: string): void {
  const pluginKey = navigationSlotPluginKey(slot);
  if (pluginKey) {
    // 本机旧记录里没有 plugins。
    if (!navigation.plugins) navigation.plugins = {};
    const item = navigation.plugins[pluginKey] || new ThemePackageNavigationPluginIcon();
    if (navigationSlotSelected(slot)) item.iconSelected = value;
    else item.icon = value;
    if (item.icon || item.iconSelected) navigation.plugins[pluginKey] = item;
    else delete navigation.plugins[pluginKey];
    return;
  }
  if (NAVIGATION_ICON_KEYS.includes(slot)) (navigation as Object as Record<string, string>)[slot] = value;
}

/** 一个图标都没有（labels 不算）。 */
export function navigationIsEmpty(navigation: ThemePackageNavigation | null | undefined): boolean {
  if (!navigation) return true;
  const record = navigation as Object as Record<string, string>;
  return !NAVIGATION_ICON_KEYS.some((key: string): boolean => !!record[key]) &&
    navigationPluginKeys(navigation).length === 0;
}

/** 书架、发现、我的三个普通图标有一个没给：老版本应用要求三个齐全，导出时要声明 navigation-partial-v1。 */
export function navigationLacksBaseIcons(navigation: ThemePackageNavigation | null | undefined): boolean {
  return !navigation || !navigation.bookshelf || !navigation.explore || !navigation.mine;
}

/** 书架、发现、我的三个普通图标只给了一部分（包格式不允许，要么都给，要么都不给）。 */
export function navigationBaseIncomplete(navigation: ThemePackageNavigation | null | undefined): boolean {
  if (!navigation) return false;
  return (!!navigation.bookshelf || !!navigation.explore || !!navigation.mine) && navigationLacksBaseIcons(navigation);
}

/** 带了导航图标但没有书架、发现、我的这三个：导出时要声明 navigation-partial-v1。 */
export function partsUseNavigationPartial(parts: ThemePackageParts | null | undefined): boolean {
  return !!parts && !!parts.navigation && !navigationIsEmpty(parts.navigation) &&
    navigationLacksBaseIcons(parts.navigation);
}

/**
 * 位图素材的显示区域：图片文件不改，显示时把 (x, y, width, height) 这块放大铺满素材位，多出来的部分裁掉。
 * 动图取景用它保住动画（重新编码只能存单帧）。坐标是相对 imageWidth × imageHeight 的像素，只看比例，
 * 所以按任意缩放的同一张图都能用。image 是它所属的素材引用，跟素材位当前的图对不上时整条作废。
 * 旧版本应用不认这些字段，显示整张图。
 */
export class ThemeImageCrop {
  image: string = '';
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
  imageWidth: number = 0;
  imageHeight: number = 0;
}

export class ThemePackageBook {
  covers: string[] = [];
  // 深色模式单独的一套封面，可选：空着时深色也用 covers。旧版本应用不认这个字段，两种模式都显示 covers。
  coversDark: string[] = [];
  shelfFrame: string = '';
  // 深色模式单独的书架边框，可选，规则同文件夹插画。旧版本应用不认，两种模式都显示 shelfFrame。
  shelfFrameDark: string = '';
  shelfFolder: string = '';
  // 深色模式单独的文件夹插画，可选：空着时深色也用 shelfFolder。旧版本应用不认，两种模式都显示 shelfFolder。
  shelfFolderDark: string = '';
  // 按 image 对应到 covers 里的某一张；本机旧记录里没有这两个字段。
  coverCrops: ThemeImageCrop[] = [];
  // 同上，对应 coversDark。
  coverCropsDark: ThemeImageCrop[] = [];
  shelfFolderCrop: ThemeImageCrop | null = null;
  shelfFolderCropDark: ThemeImageCrop | null = null;
  // 这个模式不用书架边框 / 文件夹插画，而不是没给图就沿用基底主题的那张；只在这个模式没有自己的图时起作用。
  // 深色没有自己的图、也没单独选“不用”时跟着浅色。旧版本应用不认，照旧显示基底主题的那张。
  noShelfFrame: boolean = false;
  noShelfFrameDark: boolean = false;
  noShelfFolder: boolean = false;
  noShelfFolderDark: boolean = false;
}

/**
 * 某个模式下实际显示的封面：深色优先用 coversDark，没有就用 covers（老主题包都是这样）；
 * 只给了深色封面时浅色也用它，免得一种模式有主题封面、另一种没有。
 */
export function bookCoversFor(book: ThemePackageBook | null | undefined, dark: boolean): string[] {
  if (!book) return [];
  const light: string[] = Array.isArray(book.covers) ? book.covers : [];
  const night: string[] = Array.isArray(book.coversDark) ? book.coversDark : [];
  if (dark) return night.length > 0 ? night : light;
  return light.length > 0 ? light : night;
}

/** 两套封面都没有。 */
export function bookHasNoCovers(book: ThemePackageBook | null | undefined): boolean {
  return bookCoversFor(book, false).length === 0;
}

/**
 * 写进包的 covers 超过老版本的 8 张上限（只有深色那套时它会写成 covers，一并算）：导出时清单要声明
 * book-covers-16-v1，老版本会提示先更新应用。coversDark 老版本不读，多少张都不用声明。
 */
export function partsUseManyCovers(parts: ThemePackageParts | null | undefined): boolean {
  return !!parts && !!parts.book && bookCoversFor(parts.book, false).length > ThemePackageLimits.LEGACY_MAX_COVERS;
}

/**
 * 写进包的 covers 或 coversDark 超过 16 张：导出时清单要声明 book-covers-32-v1（只认得 16 张的版本两套都查）。
 * 只有深色那套时它写成 covers、不再写 coversDark，和 encodeParts 一致。
 */
export function partsUseCovers32(parts: ThemePackageParts | null | undefined): boolean {
  if (!parts || !parts.book) return false;
  const light = bookCoversFor(parts.book, false).length;
  const dark = parts.book.covers.length > 0 && Array.isArray(parts.book.coversDark) ? parts.book.coversDark.length : 0;
  return Math.max(light, dark) > ThemePackageLimits.MID_MAX_COVERS;
}

/**
 * 某个模式下这一项选了“不用”：这个模式没有自己的图，并且自己选了不用；深色没单独设时跟着浅色
 * （浅色既没图又选了不用，深色也不用）。
 */
function shelfPartOff(light: string, night: string, lightOff: boolean, nightOff: boolean, dark: boolean): boolean {
  if (dark) return !night && (nightOff || (!light && lightOff));
  return !light && lightOff;
}

/** 某个模式下不显示文件夹插画（选了“不用”），书架上的分组照普通样式画。 */
export function bookFolderOff(book: ThemePackageBook | null | undefined, dark: boolean): boolean {
  return !!book && shelfPartOff(book.shelfFolder || '', book.shelfFolderDark || '', !!book.noShelfFolder,
    !!book.noShelfFolderDark, dark);
}

/** 某个模式下不显示书架边框（选了“不用”）。 */
export function bookShelfFrameOff(book: ThemePackageBook | null | undefined, dark: boolean): boolean {
  return !!book && shelfPartOff(book.shelfFrame || '', book.shelfFrameDark || '', !!book.noShelfFrame,
    !!book.noShelfFrameDark, dark);
}

/**
 * 某个模式下显示的文件夹插画，规则同封面：深色优先用 shelfFolderDark，没有就用 shelfFolder；只给了深色那张时浅色也用它。
 * 选了“不用”时为空（见 bookFolderOff）。
 */
export function bookFolderFor(book: ThemePackageBook | null | undefined, dark: boolean): string {
  if (!book || bookFolderOff(book, dark)) return '';
  const light = book.shelfFolder || '';
  const night = book.shelfFolderDark || '';
  if (dark) return night || light;
  return light || night;
}

/** 某个模式下的书架边框，规则同文件夹插画。 */
export function bookShelfFrameFor(book: ThemePackageBook | null | undefined, dark: boolean): string {
  if (!book || bookShelfFrameOff(book, dark)) return '';
  const light = book.shelfFrame || '';
  const night = book.shelfFrameDark || '';
  if (dark) return night || light;
  return light || night;
}

/** 有边框或文件夹插画选了“不用”（任一模式）。 */
export function bookHasOffParts(book: ThemePackageBook | null | undefined): boolean {
  return !!book && (bookShelfFrameOff(book, false) || bookShelfFrameOff(book, true) ||
    bookFolderOff(book, false) || bookFolderOff(book, true));
}

/** 封面、边框、文件夹插画一样都没有，也没有选“不用”的：整节可以去掉。 */
export function bookIsEmpty(book: ThemePackageBook | null | undefined): boolean {
  return !book || (bookHasNoCovers(book) && !book.shelfFrame && !book.shelfFrameDark && !book.shelfFolder &&
    !book.shelfFolderDark && !bookHasOffParts(book));
}

/**
 * 书架的各种布局，取值同应用的 bookshelfLayoutMode。bookcase（书柜）是后加的：只认前四种的旧版本应用解码时
 * 只读认得的键，会忽略 shelfBackdrop.bookcase，书柜照旧用 all 或 homeBackdrop，所以不用加 requires。
 */
export const SHELF_BACKDROP_LAYOUTS: string[] = ['companion', 'tile', 'loose', 'compact', 'bookcase'];

/**
 * 书架通用背景的键（包里写在 shelfBackdrop.all）：各种布局共用，只在书架页显示，发现、我的页不用。
 * 书架页取图顺序：这种布局专属的 → all → 通用首页背景。旧版本应用不认 all，书架照旧显示通用首页背景。
 */
export const SHELF_BACKDROP_ALL: string = 'all';

/** shelfBackdrop 一节认得的全部键，书架通用在前。 */
export const SHELF_BACKDROP_KEYS: string[] = [SHELF_BACKDROP_ALL, ...SHELF_BACKDROP_LAYOUTS];

/**
 * 书架专属的背景（包里写在 shelfBackdrop.<键>）：layout 是 all（各种布局共用）或某种布局，只在书架页显示，
 * 没写的模式沿用下一级（布局 → all → 通用首页背景）。浅色、深色互不借用。旧版本应用不认这一节，书架照旧显示通用那张。
 */
export class ThemePackageShelfBackdrop {
  layout: string = '';
  light: string = '';
  dark: string = '';
  lightCrop: ThemeImageCrop | null = null;
  darkCrop: ThemeImageCrop | null = null;
}

/**
 * 主题自带的书柜摆件（包里写在 shelfOrnaments.items）。只出现在“摆件设置”的“本主题摆件”一组里，由用户自己摆出；
 * 书柜按“包 + id”记摆没摆、摆在哪，换主题时收起、换回来照原样摆回。旧版本应用不认这一节，直接忽略。
 */
export class ThemePackageShelfOrnament {
  // 包内唯一，小写字母、数字、- 和 _。
  id: string = '';
  name: string = '';
  image: string = '';
  // 深色模式换一张，可选。
  imageDark: string = '';
  // 书柜里的高度（vp），宽度按图片比例。
  height: number = SHELF_ORNAMENT_DEFAULT_HEIGHT;
  // 点一下：none 不动、sway 轻轻晃、hop 弹一下。
  effect: string = 'sway';
  // 深色模式是否调暗；自己发光的摆件写 false。
  dimInDark: boolean = true;
}

export const SHELF_ORNAMENT_MAX: number = 12;
export const SHELF_ORNAMENT_MIN_HEIGHT: number = 40;
export const SHELF_ORNAMENT_MAX_HEIGHT: number = 130;
export const SHELF_ORNAMENT_DEFAULT_HEIGHT: number = 66;
export const SHELF_ORNAMENT_EFFECTS: string[] = ['none', 'sway', 'hop'];

export function isValidShelfOrnamentId(id: string): boolean {
  return /^[a-z0-9][a-z0-9_-]{0,23}$/.test(id || '');
}

/** 摆件高度：不是数字时按默认，超出范围夹到 40–130。 */
export function normalizeShelfOrnamentHeight(value: Object | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value)) return SHELF_ORNAMENT_DEFAULT_HEIGHT;
  return Math.round(Math.max(SHELF_ORNAMENT_MIN_HEIGHT, Math.min(SHELF_ORNAMENT_MAX_HEIGHT, value)));
}

/** 拉长的轨道图两端合起来至少给中间留这么宽（占图宽的比例）。 */
export const PROGRESS_STRETCH_MIN_MIDDLE: number = 0.02;

/** 已读、未读轨道图“整条拉长”的设置：左右两端保持原样，中间拉到轨道那么长。没有这一项就按高度左右重复。 */
export class ThemePackageTrackStretch {
  // 左右两端占图宽的比例；一侧是平的就写 0。
  left: number = 0;
  right: number = 0;
  // 中段整块重复（略微压缩或拉宽到正好铺满），false 是直接拉伸。
  round: boolean = false;
}

/** 两端夹到合法范围；不是对象时返回 null（按重复铺）。 */
export function normalizeTrackStretch(value: ThemePackageTrackStretch | null | undefined): ThemePackageTrackStretch | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const share = (raw: number): number => typeof raw === 'number' && isFinite(raw) ?
    Math.round(Math.max(0, Math.min(1 - PROGRESS_STRETCH_MIN_MIDDLE, raw)) * 10000) / 10000 : 0;
  const result = new ThemePackageTrackStretch();
  result.left = share(value.left);
  result.right = Math.max(0, Math.min(share(value.right),
    Math.round((1 - PROGRESS_STRETCH_MIN_MIDDLE - result.left) * 10000) / 10000));
  result.round = value.round === true;
  return result;
}

/**
 * 进度条（包里写在 progressBar，分 track / thumb / trackImage 三块，都可选）。各处按位置取用：
 * 阅读页跳转条三块都用；听书、朗读、视频的播放进度不用轨道图；书架、听页封面下的细进度条只用 track 的颜色。
 * 给了图用图，没给图用颜色，颜色也没给就跟强调色；深色没另给的沿用浅色。旧版本应用不认这一节，直接忽略。
 */
export class ThemePackageProgressBar {
  // track：轨道粗细（vp，0 = 不改）、未读段颜色、已读段颜色（fillEnd 有值时从 fill 渐变到 fillEnd）。
  thickness: number = 0;
  rest: string = '';
  restDark: string = '';
  fill: string = '';
  fillEnd: string = '';
  fillDark: string = '';
  fillEndDark: string = '';
  // thumb：没给图时的形状（PROGRESS_THUMB_SHAPES，空 = 系统圆形）与描边色；给了图就用图，按 thumbSize 高度缩放。
  thumbShape: string = '';
  thumbBorder: string = '';
  thumbBorderDark: string = '';
  thumbImage: string = '';
  thumbImageDark: string = '';
  thumbSize: number = PROGRESS_THUMB_DEFAULT_SIZE;
  // 按住拖动时滑块放大一点，像被拿起来。
  thumbLift: boolean = true;
  // trackImage：已读、未读两张图，按 trackHeight 高度左右重复，或按各自的 …Stretch 整条拉长；起点、终点各一个小饰物。
  trackFill: string = '';
  trackFillDark: string = '';
  trackRest: string = '';
  trackRestDark: string = '';
  // 跟着各自那张图走：深色没另给图时连同浅色图的设置一起沿用。
  trackFillStretch: ThemePackageTrackStretch | null = null;
  trackFillDarkStretch: ThemePackageTrackStretch | null = null;
  trackRestStretch: ThemePackageTrackStretch | null = null;
  trackRestDarkStretch: ThemePackageTrackStretch | null = null;
  // 单轨道：两张图都是一整条、上下叠在一起，滑块左边露已读那张、右边露未读那张；没给未读图时用已读图褪色变淡。
  // 两层共用一份两端（浅色、深色各一份，深色跟着深色的已读图走），上面各图自己的 …Stretch 不起作用。
  trackLayers: boolean = false;
  trackLayersStretch: ThemePackageTrackStretch | null = null;
  trackLayersDarkStretch: ThemePackageTrackStretch | null = null;
  // 单轨道时滑块左边也垫着未读那张（玻璃管里的液体），默认只露已读那张。
  trackUnder: boolean = false;
  trackHeight: number = PROGRESS_TRACK_DEFAULT_HEIGHT;
  trackStart: string = '';
  trackStartDark: string = '';
  trackEnd: string = '';
  trackEndDark: string = '';
}

export const PROGRESS_THICKNESS_MIN: number = 2;
export const PROGRESS_THICKNESS_MAX: number = 12;
export const PROGRESS_THUMB_MIN_SIZE: number = 20;
export const PROGRESS_THUMB_MAX_SIZE: number = 40;
export const PROGRESS_THUMB_DEFAULT_SIZE: number = 28;
export const PROGRESS_TRACK_MIN_HEIGHT: number = 8;
export const PROGRESS_TRACK_MAX_HEIGHT: number = 24;
export const PROGRESS_TRACK_DEFAULT_HEIGHT: number = 16;
export const PROGRESS_THUMB_SHAPES: string[] = ['circle', 'capsule', 'diamond', 'square'];
export const PROGRESS_THUMB_SHAPE_NAMES: string[] = ['圆', '胶囊', '菱形', '方块'];

function clampProgressNumber(value: Object | null | undefined, min: number, max: number, fallback: number): number {
  if (typeof value !== 'number' || !isFinite(value)) return fallback;
  return Math.round(Math.max(min, Math.min(max, value)));
}

/** 轨道粗细：0 或不是数字表示不改，其余夹到 2–12。 */
export function normalizeProgressThickness(value: Object | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value) || value <= 0) return 0;
  return clampProgressNumber(value, PROGRESS_THICKNESS_MIN, PROGRESS_THICKNESS_MAX, 0);
}

export function normalizeProgressThumbSize(value: Object | null | undefined): number {
  return clampProgressNumber(value, PROGRESS_THUMB_MIN_SIZE, PROGRESS_THUMB_MAX_SIZE, PROGRESS_THUMB_DEFAULT_SIZE);
}

export function normalizeProgressTrackHeight(value: Object | null | undefined): number {
  return clampProgressNumber(value, PROGRESS_TRACK_MIN_HEIGHT, PROGRESS_TRACK_MAX_HEIGHT, PROGRESS_TRACK_DEFAULT_HEIGHT);
}

function progressColor(value: Object | null | undefined): string {
  if (typeof value !== 'string') return '';
  const text = value.trim().replace(/^#/, '');
  return /^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(text) ? `#${text.toUpperCase()}` : '';
}

/** 一个颜色或两个颜色的数组（渐变）拆成起止两个颜色。 */
function progressColorPair(value: Object | null | undefined): string[] {
  if (Array.isArray(value)) {
    const colors = (value as Object[]).map((item: Object): string => progressColor(item)).filter((item: string) => !!item);
    return [colors[0] || '', colors.length > 1 ? colors[1] : ''];
  }
  return [progressColor(value), ''];
}

/** 整理成合法取值；什么都没给时返回 null。 */
export function normalizeProgressBar(source: ThemePackageProgressBar | null | undefined): ThemePackageProgressBar | null {
  if (!source) return null;
  const result = new ThemePackageProgressBar();
  result.thickness = normalizeProgressThickness(source.thickness);
  result.rest = progressColor(source.rest);
  result.restDark = progressColor(source.restDark);
  result.fill = progressColor(source.fill);
  result.fillEnd = result.fill ? progressColor(source.fillEnd) : '';
  result.fillDark = progressColor(source.fillDark);
  result.fillEndDark = result.fillDark ? progressColor(source.fillEndDark) : '';
  result.thumbShape = PROGRESS_THUMB_SHAPES.includes(source.thumbShape) ? source.thumbShape : '';
  result.thumbBorder = progressColor(source.thumbBorder);
  result.thumbBorderDark = progressColor(source.thumbBorderDark);
  result.thumbImage = source.thumbImage || '';
  result.thumbImageDark = source.thumbImageDark || '';
  result.thumbSize = normalizeProgressThumbSize(source.thumbSize);
  result.thumbLift = source.thumbLift !== false;
  result.trackFill = source.trackFill || '';
  result.trackFillDark = source.trackFillDark || '';
  result.trackRest = source.trackRest || '';
  result.trackRestDark = source.trackRestDark || '';
  // 图没了设置也不留；本机旧记录里没有这几项。
  for (const slot of PROGRESS_STRETCH_SLOTS) {
    setProgressBarStretch(result, slot, progressBarImage(result, slot) ? progressBarStretch(source, slot) : null);
  }
  // 切到左右拼接时单轨道的设置也留着，切回来还在；导出只在单轨道时写。
  if (progressBarHasTrackImage(result)) {
    result.trackLayers = source.trackLayers === true;
    result.trackUnder = source.trackUnder === true;
    result.trackLayersStretch = normalizeTrackStretch(source.trackLayersStretch);
    result.trackLayersDarkStretch = result.trackFillDark ? normalizeTrackStretch(source.trackLayersDarkStretch) : null;
  }
  result.trackHeight = normalizeProgressTrackHeight(source.trackHeight);
  result.trackStart = source.trackStart || '';
  result.trackStartDark = source.trackStartDark || '';
  result.trackEnd = source.trackEnd || '';
  result.trackEndDark = source.trackEndDark || '';
  return progressBarIsEmpty(result) ? null : result;
}

/** 颜色、形状、图都没给（粗细、大小这类数值单独不算数）。 */
export function progressBarIsEmpty(value: ThemePackageProgressBar | null | undefined): boolean {
  if (!value) return true;
  return !value.thickness && !value.rest && !value.restDark && !value.fill && !value.fillDark && !value.thumbShape &&
    !value.thumbBorder && !value.thumbBorderDark && !value.thumbImage && !value.thumbImageDark &&
    !value.trackFill && !value.trackFillDark && !value.trackRest && !value.trackRestDark &&
    !value.trackStart && !value.trackStartDark && !value.trackEnd && !value.trackEndDark;
}

/** 有没有已读、未读轨道图（不分浅深）。 */
export function progressBarHasTrackImage(value: ThemePackageProgressBar | null | undefined): boolean {
  return !!value && PROGRESS_STRETCH_SLOTS.some((slot: string): boolean => !!progressBarImage(value, slot));
}

/** 单轨道时这一模式两层共用的两端；没写过两端就整张一起拉。 */
export function progressBarLayersStretch(bar: ThemePackageProgressBar, dark: boolean): ThemePackageTrackStretch {
  return normalizeTrackStretch(dark && bar.trackFillDark ? bar.trackLayersDarkStretch : bar.trackLayersStretch) ||
    new ThemePackageTrackStretch();
}

export function setProgressBarLayersStretch(bar: ThemePackageProgressBar, dark: boolean,
  value: ThemePackageTrackStretch | null): void {
  if (dark) bar.trackLayersDarkStretch = normalizeTrackStretch(value);
  else bar.trackLayersStretch = normalizeTrackStretch(value);
}

/** 这块进度条用到的全部素材引用。 */
export function progressBarAssetRefs(value: ThemePackageProgressBar | null | undefined): string[] {
  if (!value) return [];
  return [value.thumbImage, value.thumbImageDark, value.trackFill, value.trackFillDark, value.trackRest,
    value.trackRestDark, value.trackStart, value.trackStartDark, value.trackEnd, value.trackEndDark]
    .filter((item: string): boolean => !!item);
}

/** 进度条的图片格子（浅色那个字段名，深色在后面加 Dark）。 */
export const PROGRESS_IMAGE_SLOTS: string[] = ['thumbImage', 'trackFill', 'trackRest', 'trackStart', 'trackEnd'];

/** 包里 trackImage.layout 的取值：单轨道（两层叠放）。不写是左右拼接。 */
export const PROGRESS_LAYOUT_LAYERS: string = 'layers';

/** 能整条拉长的轨道图格子。 */
export const PROGRESS_STRETCH_SLOTS: string[] = ['trackFill', 'trackFillDark', 'trackRest', 'trackRestDark'];

/** 这一格的图整条拉长的设置；null 是左右重复。 */
export function progressBarStretch(bar: ThemePackageProgressBar | null | undefined,
  slot: string): ThemePackageTrackStretch | null {
  if (!bar) return null;
  switch (slot) {
    case 'trackFill': return bar.trackFillStretch || null;
    case 'trackFillDark': return bar.trackFillDarkStretch || null;
    case 'trackRest': return bar.trackRestStretch || null;
    case 'trackRestDark': return bar.trackRestDarkStretch || null;
    default: return null;
  }
}

export function setProgressBarStretch(bar: ThemePackageProgressBar, slot: string,
  value: ThemePackageTrackStretch | null): void {
  const stretch = normalizeTrackStretch(value);
  switch (slot) {
    case 'trackFill': bar.trackFillStretch = stretch; break;
    case 'trackFillDark': bar.trackFillDarkStretch = stretch; break;
    case 'trackRest': bar.trackRestStretch = stretch; break;
    case 'trackRestDark': bar.trackRestDarkStretch = stretch; break;
    default: break;
  }
}

/** 按字段名取进度条的一张图（slot 可带 Dark 后缀）。 */
export function progressBarImage(bar: ThemePackageProgressBar | null | undefined, slot: string): string {
  if (!bar) return '';
  switch (slot) {
    case 'thumbImage': return bar.thumbImage;
    case 'thumbImageDark': return bar.thumbImageDark;
    case 'trackFill': return bar.trackFill;
    case 'trackFillDark': return bar.trackFillDark;
    case 'trackRest': return bar.trackRest;
    case 'trackRestDark': return bar.trackRestDark;
    case 'trackStart': return bar.trackStart;
    case 'trackStartDark': return bar.trackStartDark;
    case 'trackEnd': return bar.trackEnd;
    case 'trackEndDark': return bar.trackEndDark;
    default: return '';
  }
}

export function setProgressBarImage(bar: ThemePackageProgressBar, slot: string, value: string): void {
  switch (slot) {
    case 'thumbImage': bar.thumbImage = value; break;
    case 'thumbImageDark': bar.thumbImageDark = value; break;
    case 'trackFill': bar.trackFill = value; break;
    case 'trackFillDark': bar.trackFillDark = value; break;
    case 'trackRest': bar.trackRest = value; break;
    case 'trackRestDark': bar.trackRestDark = value; break;
    case 'trackStart': bar.trackStart = value; break;
    case 'trackStartDark': bar.trackStartDark = value; break;
    case 'trackEnd': bar.trackEnd = value; break;
    case 'trackEndDark': bar.trackEndDark = value; break;
    default: break;
  }
}

/** 与 SHELF_BACKDROP_LAYOUTS 一一对应的名称。 */
export const SHELF_BACKDROP_LAYOUT_NAMES: string[] = ['陪伴', '平铺', '宽松', '紧凑', '书柜'];

/** 认得的书架布局原样返回，其余（含空）返回空串。 */
export function normalizeShelfBackdropLayout(layout: string | null | undefined): string {
  const value = (layout || '').trim().toLowerCase();
  return SHELF_BACKDROP_LAYOUTS.includes(value) ? value : '';
}

/** 同 normalizeShelfBackdropLayout，另外认得 all（书架通用）。 */
export function normalizeShelfBackdropKey(key: string | null | undefined): string {
  const value = (key || '').trim().toLowerCase();
  return SHELF_BACKDROP_KEYS.includes(value) ? value : '';
}

/** 书架背景条目给人看的名称：all 是“书架通用”，布局是“陪伴布局”这样。 */
export function shelfBackdropKeyName(key: string): string {
  if (key === SHELF_BACKDROP_ALL) return '书架通用';
  const name = SHELF_BACKDROP_LAYOUT_NAMES[SHELF_BACKDROP_LAYOUTS.indexOf(key)];
  return name ? `${name}布局` : '';
}

export function findShelfBackdrop(list: ThemePackageShelfBackdrop[] | null | undefined,
  layout: string): ThemePackageShelfBackdrop | null {
  if (!layout || !Array.isArray(list)) return null;
  for (const item of list) {
    if (item && item.layout === layout) return item;
  }
  return null;
}

/**
 * 书架用某种布局、某个模式时的专属背景：先找这种布局的，再找书架通用（all）的；传 all 只取通用那张。
 * 都没有时返回空串（由调用方退回通用首页背景）。layout 为空（不是书架页）时也返回空串。
 */
export function shelfBackdropFor(list: ThemePackageShelfBackdrop[] | null | undefined, layout: string,
  dark: boolean): string {
  const key = normalizeShelfBackdropKey(layout);
  if (!key) return '';
  const own = findShelfBackdrop(list, key);
  const image = own ? ((dark ? own.dark : own.light) || '') : '';
  if (image || key === SHELF_BACKDROP_ALL) return image;
  const all = findShelfBackdrop(list, SHELF_BACKDROP_ALL);
  return all ? ((dark ? all.dark : all.light) || '') : '';
}

/**
 * 书架页的背景怎么显示（包里写在 shelfBackdropDisplay）。没写或 mode 不是 full 时按原来的样子：
 * 按 4 : 5 铺在顶部、向下淡成页面底色。mode 为 full 时书架页铺满整屏（通用和按布局的书架图都这样），
 * 发现、我的页仍只衬在顶部。旧版本应用不认这一节，照旧铺在顶部，所以不用声明 requires。
 * - fit：cover 裁切铺满（position 0~100 沿被裁的轴取景）、contain 完整显示（gap 为 blur 时空白处模糊垫底，
 *   color 露出底色）、fill 拉伸铺满、tile 按原始大小平铺，同阅读背景的整图显示方式。
 * - lightWash / darkWash：0~80，盖在图上的页面底色不透明度（百分比）；blur：0~20，整张背景的模糊半径。
 */
export class ThemePackageShelfBackdropDisplay {
  mode: string = 'full';
  fit: string = 'cover';
  position: number = 50;
  gap: string = 'blur';
  lightWash: number = 30;
  darkWash: number = 45;
  blur: number = 0;
}

export const SHELF_BACKDROP_DISPLAY_FITS: string[] = ['cover', 'contain', 'fill', 'tile'];
export const SHELF_BACKDROP_MAX_WASH: number = 80;
export const SHELF_BACKDROP_MAX_BLUR: number = 20;

function clampDisplayNumber(value: Object | undefined, max: number, fallback: number): number {
  if (typeof value !== 'number' || !isFinite(value)) return fallback;
  return Math.max(0, Math.min(max, Math.round(value)));
}

/** 整理成合法取值；不是全屏（含空）时返回 null，表示按原来的顶部淡出显示。 */
export function normalizeShelfBackdropDisplay(value: ThemePackageShelfBackdropDisplay | Record<string, Object> | null |
  undefined): ThemePackageShelfBackdropDisplay | null {
  if (!value || typeof value !== 'object') return null;
  const record = value as Object as Record<string, Object>;
  if (record['mode'] !== 'full') return null;
  const display = new ThemePackageShelfBackdropDisplay();
  const fit = typeof record['fit'] === 'string' ? record['fit'] as string : '';
  display.fit = SHELF_BACKDROP_DISPLAY_FITS.includes(fit) ? fit : 'cover';
  display.position = clampDisplayNumber(record['position'], 100, 50);
  display.gap = record['gap'] === 'color' ? 'color' : 'blur';
  display.lightWash = clampDisplayNumber(record['lightWash'], SHELF_BACKDROP_MAX_WASH, 30);
  display.darkWash = clampDisplayNumber(record['darkWash'], SHELF_BACKDROP_MAX_WASH, 45);
  display.blur = clampDisplayNumber(record['blur'], SHELF_BACKDROP_MAX_BLUR, 0);
  return display;
}

function encodeShelfBackdropDisplay(display: ThemePackageShelfBackdropDisplay): Record<string, Object> {
  const record: Record<string, Object> = {};
  record['mode'] = 'full';
  record['fit'] = display.fit;
  record['position'] = display.position;
  record['gap'] = display.gap;
  record['lightWash'] = display.lightWash;
  record['darkWash'] = display.darkWash;
  record['blur'] = display.blur;
  return record;
}

/**
 * 不用图片、只铺颜色的背景（书架写在 shelfBackdropFill，页签顶部写在 homeBackdropFill），可以再叠一层内置纹理。
 * - color：#RRGGBB 或带透明度的 #AARRGGBB。
 * - texture：BACKDROP_FILL_TEXTURES 之一，空串表示纯色；纹理是应用自带的可平铺小图（白色提亮、黑色压暗），
 *   strength 0~100 是这层的不透明度。
 * light / dark 只写了一种时两种模式都用它。设了它就不用那一处的背景图。只想让一种模式铺颜色、另一种照旧用图片时，
 * 包里改写 lightOnly 或 darkOnly（读进来是 only 加那一种模式的颜色）：只认 light / dark 的旧版本应用会当作没设，
 * 两种模式都用图片，不会把这个颜色用到另一种模式上。更旧的版本不认整个这一节，同样用图片或页面底色，
 * 所以都不用声明 requires。
 */
export class ThemePackageBackdropFill {
  color: string = '';
  texture: string = '';
  strength: number = 60;
}

export class ThemePackageBackdropFillPair {
  light: ThemePackageBackdropFill | null = null;
  dark: ThemePackageBackdropFill | null = null;
  /** light / dark：只有这种模式铺颜色，另一种用图片；空串时两种模式都铺。 */
  only: string = '';
}

export const BACKDROP_FILL_TEXTURES: string[] = ['xuan', 'kraft', 'linen', 'water', 'crumple', 'grain', 'twill'];
export const BACKDROP_FILL_DEFAULT_STRENGTH: number = 60;

/** 纹理的中文名，编辑器和导入预览用。 */
export function backdropFillTextureName(texture: string): string {
  const names: Record<string, string> = {
    'xuan': '宣纸', 'kraft': '牛皮纸', 'linen': '细麻布', 'water': '水彩', 'crumple': '手揉纸', 'grain': '细噪点', 'twill': '斜纹'
  };
  return names[texture] || '无';
}

function backdropFillColor(value: Object | undefined): string {
  if (typeof value !== 'string') return '';
  const text = value.trim().replace(/^#/, '');
  return /^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(text) ? `#${text.toUpperCase()}` : '';
}

/** 整理成合法取值；没有颜色时返回 null。 */
export function normalizeBackdropFill(value: ThemePackageBackdropFill | Record<string, Object> | null |
  undefined): ThemePackageBackdropFill | null {
  if (!value || typeof value !== 'object') return null;
  const record = value as Object as Record<string, Object>;
  const color = backdropFillColor(record['color']);
  if (!color) return null;
  const fill = new ThemePackageBackdropFill();
  fill.color = color;
  const texture = typeof record['texture'] === 'string' ? record['texture'] as string : '';
  fill.texture = BACKDROP_FILL_TEXTURES.includes(texture) ? texture : '';
  fill.strength = clampDisplayNumber(record['strength'], 100, BACKDROP_FILL_DEFAULT_STRENGTH);
  return fill;
}

/** 没有哪种模式会铺颜色时返回 null。应用里存的（light / dark / only）和包里写的（lightOnly / darkOnly）都认。 */
export function normalizeBackdropFillPair(value: ThemePackageBackdropFillPair | Record<string, Object> | null |
  undefined): ThemePackageBackdropFillPair | null {
  if (!value || typeof value !== 'object') return null;
  const record = value as Object as Record<string, Object>;
  const pair = new ThemePackageBackdropFillPair();
  pair.light = normalizeBackdropFill(record['light'] as Record<string, Object> | undefined);
  pair.dark = normalizeBackdropFill(record['dark'] as Record<string, Object> | undefined);
  if (!pair.light && !pair.dark) {
    return backdropFillPairOf(normalizeBackdropFill(record['lightOnly'] as Record<string, Object> | undefined),
      normalizeBackdropFill(record['darkOnly'] as Record<string, Object> | undefined));
  }
  if (record['only'] === 'light') return backdropFillPairOf(pair.light, null);
  if (record['only'] === 'dark') return backdropFillPairOf(null, pair.dark);
  return pair;
}

/** 按每种模式各自要铺的颜色拼成一对，null 是那种模式用图片；两种都是 null 时返回 null。 */
export function backdropFillPairOf(light: ThemePackageBackdropFill | null,
  dark: ThemePackageBackdropFill | null): ThemePackageBackdropFillPair | null {
  if (!light && !dark) return null;
  const pair = new ThemePackageBackdropFillPair();
  pair.light = light;
  pair.dark = dark;
  pair.only = light && dark ? '' : (light ? 'light' : 'dark');
  return pair;
}

/** 某个模式实际用的颜色背景：这个模式没写就用另一种模式的；另一种模式写明只给自己用时返回 null（用图片）。 */
export function backdropFillFor(pair: ThemePackageBackdropFillPair | null | undefined,
  dark: boolean): ThemePackageBackdropFill | null {
  const normalized = normalizeBackdropFillPair(pair);
  if (!normalized) return null;
  if (normalized.only && normalized.only !== (dark ? 'dark' : 'light')) return null;
  return (dark ? normalized.dark : normalized.light) || (dark ? normalized.light : normalized.dark);
}

function encodeBackdropFill(fill: ThemePackageBackdropFill): Record<string, Object> {
  const record: Record<string, Object> = {};
  record['color'] = fill.color;
  if (fill.texture) {
    record['texture'] = fill.texture;
    record['strength'] = fill.strength;
  }
  return record;
}

/** 写进包里的样子，传入整理过的一对（normalizeBackdropFillPair）。 */
export function encodeBackdropFillPair(pair: ThemePackageBackdropFillPair): Record<string, Object> {
  const record: Record<string, Object> = {};
  if (pair.light) record[pair.only ? 'lightOnly' : 'light'] = encodeBackdropFill(pair.light);
  if (pair.dark) record[pair.only ? 'darkOnly' : 'dark'] = encodeBackdropFill(pair.dark);
  return record;
}

/** 导入预览里的说明：只有一种模式铺颜色时注明是哪种。 */
function backdropFillLabel(name: string, pair: ThemePackageBackdropFillPair): string {
  return pair.only ? `${name}（仅${pair.only === 'dark' ? '深色' : '浅色'}）` : name;
}

export class ThemePackageStartup {
  image: string = '';
  title: string = '';
  subtitle: string = '';
}

/**
 * 气泡边框的拉伸线，都是占原图宽或高的比例：left / right 是两端不拉伸的宽度，top / bottom 是文字行上下
 * 留在外面的高度。阅读页把 top–bottom 之间对齐强调文字那一行，线外的部分照样画出；left–right 之间是中段，
 * 按长度拉伸或平铺，两端按比例缩放保持原样。
 */
export class ThemePackageBubbleSlice {
  left: number = 0;
  right: number = 0;
  top: number = 0;
  bottom: number = 0;
}

export class BubbleFrameRepeat {
  static readonly STRETCH: string = 'stretch';
  static readonly ROUND: string = 'round';
}

export class BubbleFrameBreak {
  /** 换行处每行都画两端。 */
  static readonly FULL: string = 'full';
  /** 换行处不画端头，边框在断开处平切。 */
  static readonly CUT: string = 'cut';
}

export class ThemePackageBubble {
  frame: string = '';
  cap: string = '';
  // 以下四项只对边框有效；缺省时用 bubbleFrameSliceOrDefault 的位置、拉伸、每行两端、保留原色。
  frameSlice: ThemePackageBubbleSlice | null = null;
  frameRepeat: string = '';
  frameBreak: string = '';
  /** 染成气泡底色（强调设置里的底色，浅深各用各的）。 */
  frameTint: boolean = false;
  /**
   * 文字带高度是字号的几倍（BUBBLE_FRAME_BAND_MIN–MAX），0 表示默认 BUBBLE_FRAME_BAND_DEFAULT。图片四周没留边时用它
   * 把气泡收紧。旧版本忽略，照默认画。
   */
  frameBand: number = 0;
  /** 文字带相对字形中心上下挪动多少，按字号的比例，正数往下，最多 ±BUBBLE_FRAME_SHIFT_MAX。 */
  frameShift: number = 0;
  /**
   * 气泡离前面、后面的字多远，按字号的比例（BUBBLE_FRAME_GAP_MIN–MAX），加在边框端头之外；负数往字上压。
   * 气泡在行首、行尾时那一侧不留。旧版本忽略，照 0 画。
   */
  frameGapBefore: number = 0;
  frameGapAfter: number = 0;
}

/** 拉伸线每一项允许的范围：两端合起来、上下合起来都不能吃掉整张图。 */
export const BUBBLE_FRAME_SLICE_MAX: number = 0.49;
export const BUBBLE_FRAME_BAND_DEFAULT: number = 1.36;
export const BUBBLE_FRAME_BAND_MIN: number = 1;
export const BUBBLE_FRAME_BAND_MAX: number = 1.6;
export const BUBBLE_FRAME_SHIFT_MAX: number = 0.2;

/** 存盘用的文字带倍数：不合法或等于默认时为 0，其余夹到范围内、保留两位小数。 */
export function normalizeBubbleFrameBand(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value) || value <= 0) return 0;
  const clamped = Math.round(Math.max(BUBBLE_FRAME_BAND_MIN, Math.min(BUBBLE_FRAME_BAND_MAX, value)) * 100) / 100;
  return Math.abs(clamped - BUBBLE_FRAME_BAND_DEFAULT) < 0.005 ? 0 : clamped;
}

/** 实际用的文字带倍数。 */
export function bubbleFrameBandOrDefault(value: number | null | undefined): number {
  return normalizeBubbleFrameBand(value) || BUBBLE_FRAME_BAND_DEFAULT;
}

export const BUBBLE_FRAME_GAP_MIN: number = -0.2;
export const BUBBLE_FRAME_GAP_MAX: number = 0.6;

export function normalizeBubbleFrameGap(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value)) return 0;
  const clamped = Math.round(Math.max(BUBBLE_FRAME_GAP_MIN, Math.min(BUBBLE_FRAME_GAP_MAX, value)) * 100) / 100;
  return clamped === 0 ? 0 : clamped;
}

export function normalizeBubbleFrameShift(value: number | null | undefined): number {
  if (typeof value !== 'number' || !isFinite(value)) return 0;
  const clamped = Math.round(Math.max(-BUBBLE_FRAME_SHIFT_MAX, Math.min(BUBBLE_FRAME_SHIFT_MAX, value)) * 100) / 100;
  return clamped === 0 ? 0 : clamped;
}

/**
 * 没设拉伸线时的默认位置：上下贴图边，左右各留“图高 × 0.6”，最多各占图宽的 30%。aspect 是原图宽 / 高。
 */
export function defaultBubbleFrameSlice(aspect: number): ThemePackageBubbleSlice {
  const slice = new ThemePackageBubbleSlice();
  const ratio = aspect > 0 && isFinite(aspect) ? aspect : 3;
  const end = Math.min(0.6 / ratio, 0.3);
  slice.left = end;
  slice.right = end;
  return slice;
}

export function normalizeBubbleFrameSlice(slice: ThemePackageBubbleSlice | null | undefined): ThemePackageBubbleSlice | null {
  if (!slice) return null;
  const clamp = (value: number): number =>
    typeof value === 'number' && isFinite(value) ? Math.max(0, Math.min(BUBBLE_FRAME_SLICE_MAX, value)) : 0;
  const result = new ThemePackageBubbleSlice();
  result.left = Math.round(clamp(slice.left) * 10000) / 10000;
  result.right = Math.round(clamp(slice.right) * 10000) / 10000;
  result.top = Math.round(clamp(slice.top) * 10000) / 10000;
  result.bottom = Math.round(clamp(slice.bottom) * 10000) / 10000;
  return result;
}

export function bubbleFrameSliceOrDefault(slice: ThemePackageBubbleSlice | null | undefined,
  aspect: number): ThemePackageBubbleSlice {
  return normalizeBubbleFrameSlice(slice) || defaultBubbleFrameSlice(aspect);
}

function copyBubbleFrame(target: ThemePackageBubble, source: ThemePackageBubble): void {
  target.frame = source.frame;
  target.frameSlice = source.frameSlice ? normalizeBubbleFrameSlice(source.frameSlice) : null;
  target.frameRepeat = source.frameRepeat || '';
  target.frameBreak = source.frameBreak || '';
  target.frameTint = source.frameTint === true;
  target.frameBand = normalizeBubbleFrameBand(source.frameBand);
  target.frameShift = normalizeBubbleFrameShift(source.frameShift);
  target.frameGapBefore = normalizeBubbleFrameGap(source.frameGapBefore);
  target.frameGapAfter = normalizeBubbleFrameGap(source.frameGapAfter);
}

/**
 * 某个模式下实际用的气泡素材：端饰、边框各自取这个模式的，没有就用另一种模式的（只给了一种模式时两种都用它）。
 * 拉伸线、平铺、换行方式、染色跟着所属的那张边框走。两种模式都没有时返回 null。
 */
export function bubbleFor(parts: ThemePackageParts | null | undefined, dark: boolean): ThemePackageBubble | null {
  if (!parts) return null;
  return bubblePairFor(parts.bubble, parts.bubbleDark, dark);
}

/** 标题气泡（titleBubble / titleBubbleDark），规则同 bubbleFor。 */
export function titleBubbleFor(parts: ThemePackageParts | null | undefined, dark: boolean): ThemePackageBubble | null {
  if (!parts) return null;
  return bubblePairFor(parts.titleBubble || null, parts.titleBubbleDark || null, dark);
}

export function titleBubbleDarkDifference(parts: ThemePackageParts | null | undefined): ThemePackageBubble | null {
  return bubblePairDifference(titleBubbleFor(parts, false), titleBubbleFor(parts, true));
}

function bubblePairFor(lightBubble: ThemePackageBubble | null, darkBubble: ThemePackageBubble | null,
  dark: boolean): ThemePackageBubble | null {
  const own = dark ? darkBubble : lightBubble;
  const other = dark ? lightBubble : darkBubble;
  const result = new ThemePackageBubble();
  result.cap = (own && own.cap) || (other && other.cap) || '';
  const frameSource = own && own.frame ? own : (other && other.frame ? other : null);
  if (frameSource) copyBubbleFrame(result, frameSource);
  return result.cap || result.frame ? result : null;
}

function sameBubbleFrame(a: ThemePackageBubble, b: ThemePackageBubble): boolean {
  return a.frame === b.frame && JSON.stringify(normalizeBubbleFrameSlice(a.frameSlice)) ===
    JSON.stringify(normalizeBubbleFrameSlice(b.frameSlice)) && (a.frameRepeat || '') === (b.frameRepeat || '') &&
    (a.frameBreak || '') === (b.frameBreak || '') && (a.frameTint === true) === (b.frameTint === true) &&
    normalizeBubbleFrameBand(a.frameBand) === normalizeBubbleFrameBand(b.frameBand) &&
    normalizeBubbleFrameShift(a.frameShift) === normalizeBubbleFrameShift(b.frameShift) &&
    normalizeBubbleFrameGap(a.frameGapBefore) === normalizeBubbleFrameGap(b.frameGapBefore) &&
    normalizeBubbleFrameGap(a.frameGapAfter) === normalizeBubbleFrameGap(b.frameGapAfter);
}

/**
 * 写进包的深色气泡：只留与浅色不同的那几项（浅色写成 bubble，见 bubbleFor）。两种模式一样时为 null。
 */
export function bubbleDarkDifference(parts: ThemePackageParts | null | undefined): ThemePackageBubble | null {
  return bubblePairDifference(bubbleFor(parts, false), bubbleFor(parts, true));
}

function bubblePairDifference(light: ThemePackageBubble | null, dark: ThemePackageBubble | null): ThemePackageBubble | null {
  if (!light || !dark) return null;
  const result = new ThemePackageBubble();
  if (dark.cap && dark.cap !== light.cap) result.cap = dark.cap;
  if (dark.frame && !sameBubbleFrame(dark, light)) copyBubbleFrame(result, dark);
  return result.cap || result.frame ? result : null;
}

/** 气泡边框是位图，或只有边框没有端饰：导出时清单要声明 bubble-frame-v1。看的是写成 bubble 的浅色那套。 */
export function partsUseBubbleFrameFeature(parts: ThemePackageParts | null | undefined): boolean {
  const bubble = bubbleFor(parts, false);
  if (!bubble || !bubble.frame) return false;
  if (!bubble.cap) return true;
  const extension = assetPathExtension(bubble.frame) || fileExtensionOf(bubble.frame);
  return kindForExtension(extension) === ThemePackageAssetKinds.IMAGE;
}

/**
 * 气泡端饰或书架边框是位图（浅色、深色任意一张）：导出时清单要声明 bitmap-cap-shelf-frame-v1。
 * 认得深色那套字段的老版本同样只收 SVG，所以深色那张是位图也要声明。
 */
export function partsUseBitmapCapOrShelfFrame(parts: ThemePackageParts | null | undefined): boolean {
  if (!parts) return false;
  const bitmap = (path: string): boolean => !!path &&
    kindForExtension(assetPathExtension(path) || fileExtensionOf(path)) === ThemePackageAssetKinds.IMAGE;
  return (!!parts.bubble && bitmap(parts.bubble.cap)) || (!!parts.bubbleDark && bitmap(parts.bubbleDark.cap)) ||
    (!!parts.book && (bitmap(parts.book.shelfFrame) || bitmap(parts.book.shelfFrameDark)));
}

const ALPHA_COLOR: RegExp = /^#[0-9A-Fa-f]{8}$/;

/** 部件里允许带透明度的颜色用了 #AARRGGBB：导出时清单要声明 color-alpha-v1。 */
export function partsUseColorAlpha(parts: ThemePackageParts | null | undefined): boolean {
  if (!parts) return false;
  const values: string[] = [];
  // 桌面编辑器传进来的是 theme.json 里的原始对象，colors、reader 可能没写。
  for (const variant of [parts.light, parts.dark]) {
    const colors = variant?.colors;
    if (colors) {
      values.push(colors.cardColor, colors.inputColor, colors.primaryTextColor, colors.subTextColor, colors.dividerColor,
        colors.accentColor, colors.buttonColor, colors.dangerColor);
    }
    const reader = variant?.reader;
    if (reader) values.push(reader.textColor, reader.subTextColor);
  }
  for (const tts of [parts.ttsPanelLight, parts.ttsPanelDark]) {
    if (tts) values.push(tts.skyColor, tts.surfaceColor);
  }
  return values.some((value: string): boolean => ALPHA_COLOR.test(value || ''));
}

/** 方案设置（theme.json 的 settings）里允许带透明度的颜色用了 #AARRGGBB。 */
export function settingsUseColorAlpha(settings: Record<string, Object> | null | undefined): boolean {
  if (!settings) return false;
  const alpha = (value: Object | undefined): boolean => typeof value === 'string' && ALPHA_COLOR.test(value);
  for (const mode of ['Light', 'Dark']) {
    for (const key of [`custom${mode}AccentColor`, `custom${mode}ButtonColor`, `custom${mode}ReaderTextColor`,
      `custom${mode}ReaderSubTextColor`]) {
      if (alpha(settings[key])) return true;
    }
    for (const key of [`custom${mode}Palette`, `custom${mode}StartupText`]) {
      const nested = settings[key];
      if (nested && typeof nested === 'object') {
        for (const value of Object.values(nested as Record<string, Object>)) {
          if (alpha(value)) return true;
        }
      }
    }
  }
  return ['lightAccentColor', 'darkAccentColor', 'lightButtonColor', 'darkButtonColor']
    .some((key: string): boolean => alpha(settings[key]));
}

function fileExtensionOf(path: string): string {
  const match = /\.([A-Za-z0-9]{2,5})$/.exec(path || '');
  if (!match) return '';
  const extension = match[1].toLowerCase();
  return extension === 'jpeg' ? 'jpg' : extension;
}

/** 主题包自带的部件。素材字段存 qytheme-asset:<id> 引用；为空或为 null 的部件回退到基底主题。 */
export class ThemePackageParts {
  light: ThemePackageVariantParts | null = null;
  dark: ThemePackageVariantParts | null = null;
  ttsPanelLight: ThemePackageTtsPanel | null = null;
  ttsPanelDark: ThemePackageTtsPanel | null = null;
  navigation: ThemePackageNavigation | null = null;
  book: ThemePackageBook | null = null;
  startupLight: ThemePackageStartup | null = null;
  startupDark: ThemePackageStartup | null = null;
  bubble: ThemePackageBubble | null = null;
  // 深色模式单独的气泡素材，可选；端饰、边框按项沿用 bubble（见 bubbleFor）。旧版本应用不认，两种模式都用 bubble。
  bubbleDark: ThemePackageBubble | null = null;
  // 标题强调用的端饰与边框（标题气泡），深色那套按项沿用浅色（见 titleBubbleFor）。本机旧记录里没有，旧版本应用不认。
  titleBubble: ThemePackageBubble | null = null;
  titleBubbleDark: ThemePackageBubble | null = null;
  // 深色模式单独的导航图标，可选；没给的图标沿用 navigation，labels 只看 navigation。旧版本应用不认。
  navigationDark: ThemePackageNavigation | null = null;
  // 首页三个页签顶部的背景图；只写了一种模式时另一种模式不显示背景。
  homeBackdropLight: string = '';
  homeBackdropDark: string = '';
  // 包里写在 homeBackdrop.lightCrop / darkCrop；本机旧记录里没有。
  homeBackdropLightCrop: ThemeImageCrop | null = null;
  homeBackdropDarkCrop: ThemeImageCrop | null = null;
  // 按书架布局分别给的背景，每种布局最多一条；本机旧记录里没有。
  shelfBackdrops: ThemePackageShelfBackdrop[] = [];
  // 书架页背景铺满整屏的设置；null 表示按原来的顶部淡出。本机旧记录里没有。
  shelfBackdropDisplay: ThemePackageShelfBackdropDisplay | null = null;
  // 书架、页签顶部只铺颜色（可叠纹理）的背景，设了就不用那一处的图片；本机旧记录里没有。
  shelfBackdropFill: ThemePackageBackdropFillPair | null = null;
  homeBackdropFill: ThemePackageBackdropFillPair | null = null;
  // 书柜摆件，最多 SHELF_ORNAMENT_MAX 件；本机旧记录里没有。
  shelfOrnaments: ThemePackageShelfOrnament[] = [];
  // 进度条的颜色、滑块和轨道图；本机旧记录里没有。
  progressBar: ThemePackageProgressBar | null = null;
  logo: string = '';
  preview: string = '';
  radius: Record<string, number> | null = null;
  appFont: string = '';
  appFontFamily: string = '';
}

export class ThemePackageTheme {
  // AppThemeSettings 的 JSON 形式，图片路径替换为 qytheme-asset:<id>；格式 2 的手写包可以没有。
  settingsJson: string = '';
  // 方案排版：LAYOUT_KEYS 列出的阅读设置字段。
  layoutJson: string = '';
  emphasis: ThemePackageEmphasis | null = null;
  fonts: ThemePackageFont[] = [];
  parts: ThemePackageParts | null = null;
}

/**
 * 随主题走的阅读排版字段：正文、标题、缩进、边距、段评气泡大小、正文扩展至状态栏、页眉页脚与进度条、
 * 方案字体绑定，与主题排版页能设置的内容一致（强调规则另在 emphasis 里）。翻页和手势不属于主题。
 * 旧版本导入时按自己的列表取字段，多出的键会被忽略。
 */
export const LAYOUT_KEYS: string[] = [
  'fontSize', 'fontWeight', 'letterSpacing', 'textAlign', 'lineHeight', 'paragraphSpacing', 'paragraphIndent',
  'marginLeft', 'marginRight', 'marginTop', 'marginBottom', 'commentBubbleSize', 'extendToStatusBar',
  'readerHeaderEnabled', 'readerHeaderContentMode', 'readerFooterEnabled', 'readerFooterLeftMode',
  'readerFooterProgressMode', 'readerFooterShowProgressBar', 'readerInfoBarConfig',
  'bodyFontMode', 'bodyFontFamily', 'titleFontMode', 'titleFontFamily', 'titleFontSize', 'titleFontWeight', 'titleStyleRaw'
];

/** 方案设置里可能指向本机图片文件的字段。 */
export const IMAGE_SETTING_KEYS: string[] = [
  'customLightStartupImagePath', 'customDarkStartupImagePath', 'customPreviewImagePath',
  'customLightReaderBackgroundAssetId', 'customDarkReaderBackgroundAssetId'
];

export const RADIUS_KEYS: string[] = ['small', 'medium', 'large', 'card', 'button', 'bubble'];

export class ThemeSourceField {
  key: string = '';
  label: string = '';

  constructor(key: string, label: string) {
    this.key = key;
    this.label = label;
  }
}

export const THEME_SOURCE_FIELDS: ThemeSourceField[] = [
  new ThemeSourceField('startupThemeId', '启动封面'),
  new ThemeSourceField('paletteThemeId', '完整配色'),
  new ThemeSourceField('readerThemeId', '阅读背景'),
  new ThemeSourceField('ttsPanelThemeId', '朗读/有声书面板'),
  new ThemeSourceField('bubbleThemeId', '强调气泡'),
  new ThemeSourceField('navigationThemeId', '导航图标'),
  new ThemeSourceField('bookThemeId', '书籍素材'),
  new ThemeSourceField('homeBackdropThemeId', '首页背景'),
  new ThemeSourceField('typographyThemeId', '字体'),
  new ThemeSourceField('layoutThemeId', '阅读排版'),
  new ThemeSourceField('radiusThemeId', '圆角形状')
];

export function assetRef(id: string): string {
  return `${QYTHEME_ASSET_PREFIX}${id}`;
}

export function assetIdFromRef(value: string): string {
  return typeof value === 'string' && value.startsWith(QYTHEME_ASSET_PREFIX) ?
    value.substring(QYTHEME_ASSET_PREFIX.length) : '';
}

/** 本机文件（file:// 或绝对路径）；内置素材是不带斜杠的资源键。 */
export function isLocalFileReference(value: string): boolean {
  return typeof value === 'string' && (value.startsWith('file://') || value.startsWith('/'));
}

// ---- 主题包的主题 ID ----

const PACKAGE_ID_PATTERN: RegExp = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/;

export function isValidPackageId(value: string): boolean {
  return typeof value === 'string' && PACKAGE_ID_PATTERN.test(value) && !value.includes('..');
}

export function packThemeId(packageId: string): string {
  return `${PACK_THEME_PREFIX}${packageId}`;
}

export function isPackThemeId(themeId: string): boolean {
  return typeof themeId === 'string' && themeId.startsWith(PACK_THEME_PREFIX) &&
    isValidPackageId(themeId.substring(PACK_THEME_PREFIX.length).split(':')[0]);
}

/** pack:<packageId> 或 pack:<packageId>:<后缀> 里的 packageId；不是主题包 ID 时返回空串。 */
export function packageIdOfThemeId(themeId: string): string {
  return isPackThemeId(themeId) ? themeId.substring(PACK_THEME_PREFIX.length).split(':')[0] : '';
}

/** 主题包阅读背景的素材键：pack:<packageId>:light / :dark。 */
export function packReaderBackgroundId(packageId: string, darkMode: boolean): string {
  return `${packThemeId(packageId)}:${darkMode ? 'dark' : 'light'}`;
}

function stripControlChars(value: string): string {
  let result = '';
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code < 0x20 || code === 0x7F || (code >= 0x200B && code <= 0x200F) || (code >= 0x202A && code <= 0x202E) ||
      (code >= 0x2066 && code <= 0x2069)) {
      continue;
    }
    result += value.charAt(i);
  }
  return result;
}

function limitChars(value: string, max: number): string {
  const chars = Array.from(value);
  return chars.length > max ? chars.slice(0, max).join('') : value;
}

/** 署名只做展示：去掉换行、控制字符和改变书写方向的字符，限制长度。 */
export function sanitizeAuthor(raw: string): string {
  return limitChars(stripControlChars((raw || '').replace(/\s+/g, ' ')).trim(), ThemePackageLimits.MAX_AUTHOR_LENGTH);
}

export function sanitizeThemeName(raw: string): string {
  return limitChars(stripControlChars((raw || '').replace(/\s+/g, ' ')).trim(), ThemePackageLimits.MAX_NAME_LENGTH);
}

export function sanitizeDescription(raw: string): string {
  return limitChars(stripControlChars((raw || '').replace(/\s+/g, ' ')).trim(),
    ThemePackageLimits.MAX_DESCRIPTION_LENGTH);
}

function sanitizeStartupText(raw: string): string {
  return limitChars(stripControlChars((raw || '').replace(/\s+/g, ' ')).trim(),
    ThemePackageLimits.MAX_STARTUP_TEXT_LENGTH);
}

/** 用于导出文件名：去掉文件系统不允许的字符。 */
export function packageFileName(name: string): string {
  const base = sanitizeThemeName(name).replace(/[\\/:*?"<>|]/g, '_').trim() || '主题';
  return `${base}${QYTHEME_EXTENSION}`;
}

export function assetPath(id: string, extension: string): string {
  return `assets/${id}.${extension}`;
}

const ASSET_PATH_PATTERN: RegExp = /^assets\/([A-Za-z0-9][A-Za-z0-9_-]{0,63})\.([a-z0-9]{2,5})$/;

/** 格式 2 的素材路径：assets/ 下一层、安全字符、带认得的扩展名。返回规范扩展名，不合法时返回空串。 */
export function assetPathExtension(path: string): string {
  const match = ASSET_PATH_PATTERN.exec(path || '');
  if (!match) return '';
  const extension = match[2] === 'jpeg' ? 'jpg' : match[2];
  return kindForExtension(extension) ? extension : '';
}

export function isAssetPathReference(value: string): boolean {
  return typeof value === 'string' && value.startsWith('assets/');
}

function svgHead(head: Uint8Array): boolean {
  let text = '';
  let start = 0;
  if (head.length >= 3 && head[0] === 0xEF && head[1] === 0xBB && head[2] === 0xBF) start = 3;
  for (let i = start; i < head.length; i++) {
    text += String.fromCharCode(head[i]);
  }
  const trimmed = text.replace(/^\s+/, '');
  return trimmed.startsWith('<svg') || trimmed.startsWith('<?xml') || trimmed.startsWith('<!--');
}

/** 根据文件头判断素材类型，返回规范扩展名；无法识别时返回空串。 */
export function sniffAssetExtension(head: Uint8Array): string {
  if (head.length >= 8 && head[0] === 0x89 && head[1] === 0x50 && head[2] === 0x4E && head[3] === 0x47) return 'png';
  if (head.length >= 3 && head[0] === 0xFF && head[1] === 0xD8 && head[2] === 0xFF) return 'jpg';
  if (head.length >= 12 && head[0] === 0x52 && head[1] === 0x49 && head[2] === 0x46 && head[3] === 0x46 &&
    head[8] === 0x57 && head[9] === 0x45 && head[10] === 0x42 && head[11] === 0x50) return 'webp';
  if (head.length >= 6 && head[0] === 0x47 && head[1] === 0x49 && head[2] === 0x46 && head[3] === 0x38) return 'gif';
  if (head.length >= 2 && head[0] === 0x42 && head[1] === 0x4D) return 'bmp';
  if (head.length >= 4) {
    if (head[0] === 0x00 && head[1] === 0x01 && head[2] === 0x00 && head[3] === 0x00) return 'ttf';
    if (head[0] === 0x74 && head[1] === 0x72 && head[2] === 0x75 && head[3] === 0x65) return 'ttf';
    if (head[0] === 0x4F && head[1] === 0x54 && head[2] === 0x54 && head[3] === 0x4F) return 'otf';
    if (head[0] === 0x74 && head[1] === 0x74 && head[2] === 0x63 && head[3] === 0x66) return 'ttc';
  }
  if (svgHead(head)) return 'svg';
  return '';
}

export function kindForExtension(extension: string): string {
  if (IMAGE_EXTENSIONS.includes(extension)) return ThemePackageAssetKinds.IMAGE;
  if (FONT_EXTENSIONS.includes(extension)) return ThemePackageAssetKinds.FONT;
  if (VECTOR_EXTENSIONS.includes(extension)) return ThemePackageAssetKinds.VECTOR;
  return '';
}

export function maxBytesForKind(kind: string): number {
  if (kind === ThemePackageAssetKinds.FONT) return ThemePackageLimits.MAX_FONT_BYTES;
  if (kind === ThemePackageAssetKinds.VECTOR) return ThemePackageLimits.MAX_VECTOR_BYTES;
  return ThemePackageLimits.MAX_IMAGE_BYTES;
}

/**
 * 包内 SVG 必须自包含：不得加载外部内容、脚本或引用。与 theme-framework-check 对内置资源的规则一致。
 * 返回错误说明，合法时返回空串。
 */
export function checkSvgSource(text: string): string {
  if (!text || text.length > ThemePackageLimits.MAX_VECTOR_BYTES) return 'SVG 过大';
  const lower = text.toLowerCase();
  if (!lower.includes('<svg')) return '不是 SVG 文件';
  const banned: string[] = ['<script', '<image', '<use', '<filter', '<foreignobject', 'href=', 'url(', 'javascript:',
    '<!entity', '<iframe', '<embed', '<object'];
  for (const token of banned) {
    if (lower.includes(token)) return `SVG 含有不允许的内容（${token}）`;
  }
  return '';
}

function isHex(value: string, minLength: number, maxLength: number): boolean {
  return typeof value === 'string' && value.length >= minLength && value.length <= maxLength &&
    /^[0-9a-f]+$/.test(value);
}

function parseJsonObject(text: string, label: string): Record<string, Object> {
  if (!text || text.length > ThemePackageLimits.MAX_JSON_BYTES) {
    throw new Error(`主题包的${label}缺失或过大`);
  }
  let parsed: Object;
  try {
    parsed = JSON.parse(text) as Object;
  } catch (_) {
    throw new Error(`主题包的${label}已损坏`);
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error(`主题包的${label}已损坏`);
  }
  return parsed as Record<string, Object>;
}

function objectField(record: Record<string, Object>, key: string): Record<string, Object> | null {
  const value = record[key];
  return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, Object> : null;
}

function stringField(record: Record<string, Object>, key: string): string {
  const value = record[key];
  return typeof value === 'string' ? value : '';
}

function numberField(record: Record<string, Object>, key: string): number {
  const value = record[key];
  return typeof value === 'number' && isFinite(value) ? value : 0;
}

export function encodeManifest(manifest: ThemePackageManifest): string {
  const record: Record<string, Object> = {};
  record['format'] = manifest.format;
  record['formatVersion'] = manifest.formatVersion;
  record['packageId'] = manifest.packageId;
  record['name'] = manifest.name;
  record['author'] = manifest.author;
  record['exportedAt'] = manifest.exportedAt;
  record['appVersion'] = manifest.appVersion;
  record['requires'] = manifest.requires;
  if (manifest.formatVersion >= 2) {
    if (manifest.version) record['version'] = manifest.version;
    if (manifest.description) record['description'] = manifest.description;
    if (manifest.baseTheme) record['baseTheme'] = manifest.baseTheme;
    if (manifest.baseRevision > 0) record['baseRevision'] = manifest.baseRevision;
    if (manifest.credits) record['credits'] = manifest.credits;
  }
  record['assets'] = manifest.assets;
  return JSON.stringify(record, null, 2);
}

/** 校验并规范化 manifest.json。格式版本或必需能力超出本版本时提示更新应用。 */
export function decodeManifest(text: string): ThemePackageManifest {
  const record = parseJsonObject(text, '清单');
  if (stringField(record, 'format') !== QYTHEME_FORMAT) {
    throw new Error('这不是轻页主题包');
  }
  const version = numberField(record, 'formatVersion');
  if (version < 1 || Math.floor(version) !== version) {
    throw new Error('主题包版本无效');
  }
  if (version > QYTHEME_FORMAT_VERSION) {
    throw new Error('这个主题包来自更新版本的应用，请先更新应用再导入');
  }
  const manifest = new ThemePackageManifest();
  manifest.formatVersion = version;
  manifest.packageId = limitChars(stringField(record, 'packageId'), 64);
  manifest.name = sanitizeThemeName(stringField(record, 'name')) || '导入的主题';
  manifest.author = sanitizeAuthor(stringField(record, 'author'));
  manifest.exportedAt = numberField(record, 'exportedAt');
  manifest.appVersion = limitChars(stringField(record, 'appVersion'), 32);
  const requires = record['requires'];
  if (!Array.isArray(requires) || requires.length > 16) {
    throw new Error('主题包清单已损坏');
  }
  for (const item of requires as Object[]) {
    if (typeof item !== 'string') {
      throw new Error('主题包清单已损坏');
    }
    if (!ThemePackageFeatures.KNOWN.includes(item)) {
      throw new Error('这个主题包用到了当前版本不支持的功能，请先更新应用再导入');
    }
    manifest.requires.push(item);
  }
  if (!manifest.requires.includes(ThemePackageFeatures.CUSTOM_SCHEME)) {
    throw new Error('主题包清单已损坏');
  }
  if (version >= 2) {
    if (!isValidPackageId(manifest.packageId)) {
      throw new Error('主题包的 packageId 只能用字母、数字、点、连字符和下划线，且不超过 64 个字符');
    }
    manifest.version = limitChars(stripControlChars(stringField(record, 'version')),
      ThemePackageLimits.MAX_VERSION_LENGTH);
    manifest.description = sanitizeDescription(stringField(record, 'description'));
    manifest.baseTheme = limitChars(stringField(record, 'baseTheme'), 64);
    manifest.baseRevision = Math.max(0, Math.floor(numberField(record, 'baseRevision')));
    const credits = objectField(record, 'credits');
    if (credits) {
      manifest.credits = new ThemePackageCredits();
      manifest.credits.packageId = limitChars(stringField(credits, 'packageId'), 64);
      manifest.credits.name = sanitizeThemeName(stringField(credits, 'name'));
      manifest.credits.author = sanitizeAuthor(stringField(credits, 'author'));
    }
  }
  const assets = record['assets'];
  if (assets === undefined || assets === null) {
    if (version < 2) {
      throw new Error('主题包清单已损坏');
    }
    manifest.assetsDeclared = false;
    return manifest;
  }
  if (!Array.isArray(assets)) {
    throw new Error('主题包清单已损坏');
  }
  if (assets.length > maxAssetsFor(manifest.requires)) {
    throw new Error(tooManyAssetsMessage(assets.length, manifest.requires));
  }
  const ids = new Set<string>();
  const paths = new Set<string>();
  for (const item of assets as Object[]) {
    if (!item || typeof item !== 'object') {
      throw new Error('主题包清单已损坏');
    }
    const source = item as Record<string, Object>;
    const asset = new ThemePackageAsset();
    asset.id = stringField(source, 'id');
    asset.kind = stringField(source, 'kind');
    asset.size = numberField(source, 'size');
    asset.sha256 = stringField(source, 'sha256').toLowerCase();
    asset.path = stringField(source, 'path');
    asset.name = limitChars(stripControlChars(stringField(source, 'name')), 60);
    if (version < 2) {
      if (!isHex(asset.id, 16, 64) || ids.has(asset.id) || !isHex(asset.sha256, 64, 64) ||
        !asset.sha256.startsWith(asset.id.substring(0, 16))) {
        throw new Error('主题包清单已损坏');
      }
      const dot = asset.path.lastIndexOf('.');
      const extension = dot > 0 ? asset.path.substring(dot + 1) : '';
      if (asset.path !== assetPath(asset.id, extension) || kindForExtension(extension) !== asset.kind) {
        throw new Error('主题包清单已损坏');
      }
      if (asset.kind === ThemePackageAssetKinds.VECTOR) {
        throw new Error('主题包清单已损坏');
      }
    } else {
      // 手写清单：路径决定类型；摘要与大小可以不写，写了就在导入时核对；ID 由导入方按内容生成。
      const extension = assetPathExtension(asset.path);
      if (!extension || paths.has(asset.path)) {
        throw new Error(`主题包清单里的素材路径不合法：${limitChars(stripControlChars(asset.path), 80)}`);
      }
      const kind = kindForExtension(extension);
      if (asset.kind && asset.kind !== kind) {
        throw new Error('主题包清单已损坏');
      }
      asset.kind = kind;
      if (asset.sha256 && !isHex(asset.sha256, 64, 64)) {
        throw new Error('主题包清单已损坏');
      }
      asset.id = asset.sha256 ? asset.sha256.substring(0, 24) : '';
      if (asset.size < 0 || Math.floor(asset.size) !== asset.size) {
        throw new Error('主题包清单已损坏');
      }
    }
    const maxSize = maxBytesForKind(asset.kind);
    if ((version < 2 && asset.size <= 0) || asset.size > maxSize) {
      throw new Error('主题包素材超出大小上限');
    }
    if (asset.kind === ThemePackageAssetKinds.FONT && !manifest.requires.includes(ThemePackageFeatures.FONTS)) {
      throw new Error('主题包清单已损坏');
    }
    if (asset.id) ids.add(asset.id);
    paths.add(asset.path);
    manifest.assets.push(asset);
  }
  return manifest;
}

export function findAsset(manifest: ThemePackageManifest, id: string): ThemePackageAsset | null {
  for (const asset of manifest.assets) {
    if (asset.id === id) return asset;
  }
  return null;
}

export function findAssetByPath(manifest: ThemePackageManifest, path: string): ThemePackageAsset | null {
  for (const asset of manifest.assets) {
    if (asset.path === path) return asset;
  }
  return null;
}

/** 解析 theme.json 里的素材引用：qytheme-asset:<id>，或格式 2 的 assets/<文件名>。 */
export function resolveAssetRef(manifest: ThemePackageManifest, value: string): ThemePackageAsset | null {
  if (typeof value !== 'string' || !value) return null;
  const id = assetIdFromRef(value);
  if (id) return findAsset(manifest, id);
  if (manifest.formatVersion >= 2 && isAssetPathReference(value)) {
    return findAssetByPath(manifest, value);
  }
  return null;
}

export function encodeTheme(theme: ThemePackageTheme): string {
  const record: Record<string, Object> = {};
  if (theme.settingsJson) record['settings'] = JSON.parse(theme.settingsJson) as Object;
  if (theme.layoutJson) record['layout'] = JSON.parse(theme.layoutJson) as Object;
  if (theme.emphasis) {
    const emphasis: Record<string, Object> = {};
    emphasis['enabled'] = theme.emphasis.enabled;
    emphasis['rules'] = JSON.parse(theme.emphasis.rulesJson) as Object;
    record['emphasis'] = emphasis;
  }
  record['fonts'] = theme.fonts;
  if (theme.parts) record['parts'] = encodeParts(theme.parts);
  return JSON.stringify(record, null, 2);
}

/** 校验 theme.json：只保留认得的字段；引用的素材必须在清单里，且类型对得上。 */
export function decodeTheme(text: string, manifest: ThemePackageManifest): ThemePackageTheme {
  const record = parseJsonObject(text, '主题设置');
  const theme = new ThemePackageTheme();
  const parts = objectField(record, 'parts');
  if (parts) {
    if (!manifest.requires.includes(ThemePackageFeatures.THEME_PARTS) || manifest.formatVersion < 2) {
      throw new Error('主题包清单已损坏');
    }
    theme.parts = decodeParts(parts, manifest);
  }
  const settings = objectField(record, 'settings');
  if (!settings && (!theme.parts || manifest.formatVersion < 2)) {
    throw new Error('主题包的主题设置已损坏');
  }
  if (settings) {
    const settingsRecord = settings;
    for (const key of IMAGE_SETTING_KEYS) {
      const value = settingsRecord[key];
      if (typeof value !== 'string' || !value) continue;
      if (isLocalFileReference(value)) {
        throw new Error('主题包引用了导出设备上的文件，无法导入');
      }
      const asset = resolveAssetRef(manifest, value);
      if (asset) {
        if (asset.kind !== ThemePackageAssetKinds.IMAGE) {
          throw new Error('主题包缺少图片素材');
        }
        settingsRecord[key] = assetRef(asset.id);
      } else if (assetIdFromRef(value) || isAssetPathReference(value)) {
        throw new Error('主题包缺少图片素材');
      } else if (key.endsWith('ImagePath')) {
        // 启动封面只接受包内图片，没有就是空。
        settingsRecord[key] = '';
      }
    }
    if (theme.parts) {
      replaceSelfPackId(settingsRecord, packThemeId(manifest.packageId));
    }
    theme.settingsJson = JSON.stringify(settingsRecord);
  }
  const layout = record['layout'];
  if (layout && typeof layout === 'object' && !Array.isArray(layout)) {
    if (!manifest.requires.includes(ThemePackageFeatures.READER_LAYOUT)) {
      throw new Error('主题包清单已损坏');
    }
    theme.layoutJson = JSON.stringify(pickLayout(layout as Record<string, Object>));
  }
  const emphasis = record['emphasis'];
  if (emphasis && typeof emphasis === 'object' && !Array.isArray(emphasis)) {
    if (!manifest.requires.includes(ThemePackageFeatures.EMPHASIS_RULES)) {
      throw new Error('主题包清单已损坏');
    }
    const emphasisRecord = emphasis as Record<string, Object>;
    const rules = emphasisRecord['rules'];
    if (!Array.isArray(rules) || rules.length > ThemePackageLimits.MAX_RULES) {
      throw new Error('主题包的强调规则已损坏');
    }
    theme.emphasis = new ThemePackageEmphasis();
    theme.emphasis.enabled = emphasisRecord['enabled'] === true;
    theme.emphasis.rulesJson = JSON.stringify(rules);
  }
  const fonts = record['fonts'];
  if (Array.isArray(fonts)) {
    if (fonts.length > ThemePackageLimits.MAX_ASSETS) {
      throw new Error('主题包的字体信息已损坏');
    }
    for (const item of fonts as Object[]) {
      if (!item || typeof item !== 'object') continue;
      const source = item as Record<string, Object>;
      const font = new ThemePackageFont();
      font.family = limitChars(stringField(source, 'family'), 120);
      font.name = limitChars(stripControlChars(stringField(source, 'name')), 60);
      const ref = stringField(source, 'assetId');
      if (!font.family) continue;
      if (ref) {
        const asset = resolveAssetRef(manifest, ref) || findAsset(manifest, ref);
        if (!asset || asset.kind !== ThemePackageAssetKinds.FONT) {
          throw new Error('主题包缺少字体文件');
        }
        font.assetId = asset.id;
      }
      theme.fonts.push(font);
    }
  }
  return theme;
}

/** 方案设置里 pack:self 换成这个包安装后的主题 ID。 */
export function replaceSelfPackId(settings: Record<string, Object>, ownThemeId: string): void {
  if (settings['customBaseThemeId'] === PACK_SELF_THEME_ID) settings['customBaseThemeId'] = ownThemeId;
  for (const modeKey of ['customLightSources', 'customDarkSources']) {
    const sources = objectField(settings, modeKey);
    if (!sources) continue;
    for (const field of THEME_SOURCE_FIELDS) {
      if (sources[field.key] === PACK_SELF_THEME_ID) sources[field.key] = ownThemeId;
    }
  }
  for (const key of ['customLightReaderBackgroundAssetId', 'customDarkReaderBackgroundAssetId']) {
    const value = settings[key];
    if (typeof value === 'string' && value.startsWith(`${PACK_SELF_THEME_ID}:`)) {
      settings[key] = `${ownThemeId}${value.substring(PACK_SELF_THEME_ID.length)}`;
    }
  }
  for (const key of ['customLightEmphasis', 'customDarkEmphasis']) {
    const override = objectField(settings, key);
    if (override && override['bubbleStyle'] === PACK_SELF_THEME_ID) override['bubbleStyle'] = ownThemeId;
    const comment = override ? objectField(override, 'comment') : null;
    if (comment) {
      if (comment['image'] === PACK_SELF_THEME_ID) comment['image'] = ownThemeId;
      if (comment['ornamentImage'] === PACK_SELF_THEME_ID) comment['ornamentImage'] = ownThemeId;
    }
    const title = override ? objectField(override, 'title') : null;
    if (title && title['bubbleStyle'] === `${PACK_SELF_THEME_ID}${PACK_TITLE_BUBBLE_SUFFIX}`) {
      title['bubbleStyle'] = `${ownThemeId}${PACK_TITLE_BUBBLE_SUFFIX}`;
    }
    if (override && override['chapterHead'] === PACK_SELF_THEME_ID) override['chapterHead'] = ownThemeId;
  }
}

/** 导出时的反向替换：方案里指向这个包的来源写成 pack:self。 */
export function replaceOwnPackIdWithSelf(settings: Record<string, Object>, ownThemeId: string): void {
  if (settings['customBaseThemeId'] === ownThemeId) settings['customBaseThemeId'] = PACK_SELF_THEME_ID;
  for (const modeKey of ['customLightSources', 'customDarkSources']) {
    const sources = objectField(settings, modeKey);
    if (!sources) continue;
    for (const field of THEME_SOURCE_FIELDS) {
      if (sources[field.key] === ownThemeId) sources[field.key] = PACK_SELF_THEME_ID;
    }
  }
  for (const key of ['customLightReaderBackgroundAssetId', 'customDarkReaderBackgroundAssetId']) {
    const value = settings[key];
    if (typeof value === 'string' && value.startsWith(`${ownThemeId}:`)) {
      settings[key] = `${PACK_SELF_THEME_ID}${value.substring(ownThemeId.length)}`;
    }
  }
  for (const key of ['customLightEmphasis', 'customDarkEmphasis']) {
    const override = objectField(settings, key);
    if (override && override['bubbleStyle'] === ownThemeId) override['bubbleStyle'] = PACK_SELF_THEME_ID;
    const comment = override ? objectField(override, 'comment') : null;
    if (comment) {
      if (comment['image'] === ownThemeId) comment['image'] = PACK_SELF_THEME_ID;
      if (comment['ornamentImage'] === ownThemeId) comment['ornamentImage'] = PACK_SELF_THEME_ID;
    }
    const title = override ? objectField(override, 'title') : null;
    if (title && title['bubbleStyle'] === `${ownThemeId}${PACK_TITLE_BUBBLE_SUFFIX}`) {
      title['bubbleStyle'] = `${PACK_SELF_THEME_ID}${PACK_TITLE_BUBBLE_SUFFIX}`;
    }
    if (override && override['chapterHead'] === ownThemeId) override['chapterHead'] = PACK_SELF_THEME_ID;
  }
}

// ---- parts 的编解码 ----

const HEX_COLOR: RegExp = /^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/;

function colorField(record: Record<string, Object>, key: string, label: string, allowAlpha: boolean): string {
  const value = stringField(record, key).trim();
  if (!value) return '';
  if (!HEX_COLOR.test(value) || (!allowAlpha && value.length !== 7)) {
    throw new Error(`主题包的${label}.${key} 不是合法的颜色（需要 #RRGGBB${allowAlpha ? ' 或 #AARRGGBB' : ''}）`);
  }
  return value.toUpperCase();
}

function partAssetRef(record: Record<string, Object>, key: string, manifest: ThemePackageManifest,
  kinds: string[], label: string): string {
  const value = stringField(record, key).trim();
  if (!value) return '';
  const asset = resolveAssetRef(manifest, value);
  if (!asset) {
    throw new Error(`主题包的${label}.${key} 引用的素材不存在：${limitChars(stripControlChars(value), 80)}`);
  }
  if (!kinds.includes(asset.kind)) {
    const expected = kinds.includes(ThemePackageAssetKinds.VECTOR) && kinds.length === 1 ? 'SVG' :
      (kinds.includes(ThemePackageAssetKinds.FONT) ? '字体' : '图片');
    throw new Error(`主题包的${label}.${key} 需要${expected}素材`);
  }
  return assetRef(asset.id);
}

/** navigation.plugins：键要是插件 ID 或“插件 ID:页签 ID”，两张图都没给的键不收。 */
function decodeNavigationPlugins(record: Record<string, Object>, manifest: ThemePackageManifest, kinds: string[],
  label: string): Record<string, ThemePackageNavigationPluginIcon> {
  const result: Record<string, ThemePackageNavigationPluginIcon> = {};
  const plugins = objectField(record, 'plugins');
  if (!plugins) return result;
  let count = 0;
  for (const key of Object.keys(plugins)) {
    if (!isNavigationPluginKey(key)) {
      throw new Error(`主题包的${label}.plugins 的键要是插件 ID 或“插件 ID:页签 ID”：${limitChars(stripControlChars(key), 80)}`);
    }
    const entry = objectField(plugins, key);
    if (!entry) {
      throw new Error(`主题包的${label}.plugins.${key} 格式不对`);
    }
    const item = new ThemePackageNavigationPluginIcon();
    item.icon = partAssetRef(entry, 'icon', manifest, kinds, `${label}.plugins.${key}`);
    item.iconSelected = partAssetRef(entry, 'iconSelected', manifest, kinds, `${label}.plugins.${key}`);
    if (!item.icon && !item.iconSelected) continue;
    count++;
    if (count > MAX_NAVIGATION_PLUGIN_ICONS) {
      throw new Error(`主题包的${label}.plugins 最多 ${MAX_NAVIGATION_PLUGIN_ICONS} 个`);
    }
    result[key] = item;
  }
  return result;
}

/** 编码 navigation.plugins：只写有图的键和字段；一个都没有时返回 null。 */
function encodeNavigationPlugins(navigation: ThemePackageNavigation): Record<string, Object> | null {
  const keys = navigationPluginKeys(navigation);
  if (keys.length === 0) return null;
  const result: Record<string, Object> = {};
  for (const key of keys) {
    const item = navigation.plugins[key];
    const entry: Record<string, Object> = {};
    if (item.icon) entry['icon'] = item.icon;
    if (item.iconSelected) entry['iconSelected'] = item.iconSelected;
    result[key] = entry;
  }
  return result;
}

function decodeVariantParts(record: Record<string, Object>, manifest: ThemePackageManifest,
  label: string): ThemePackageVariantParts {
  const result = new ThemePackageVariantParts();
  const colors = objectField(record, 'colors');
  if (colors) {
    result.colors.pageColor = colorField(colors, 'pageColor', `${label}.colors`, false);
    result.colors.cardColor = colorField(colors, 'cardColor', `${label}.colors`, true);
    result.colors.inputColor = colorField(colors, 'inputColor', `${label}.colors`, true);
    result.colors.primaryTextColor = colorField(colors, 'primaryTextColor', `${label}.colors`, true);
    result.colors.subTextColor = colorField(colors, 'subTextColor', `${label}.colors`, true);
    result.colors.dividerColor = colorField(colors, 'dividerColor', `${label}.colors`, true);
    result.colors.accentColor = colorField(colors, 'accentColor', `${label}.colors`, true);
    result.colors.buttonColor = colorField(colors, 'buttonColor', `${label}.colors`, true);
    result.colors.dangerColor = colorField(colors, 'dangerColor', `${label}.colors`, true);
  }
  const reader = objectField(record, 'reader');
  if (reader) {
    const readerLabel = `${label}.reader`;
    result.reader.backgroundColor = colorField(reader, 'backgroundColor', readerLabel, false);
    result.reader.textColor = colorField(reader, 'textColor', readerLabel, true);
    result.reader.subTextColor = colorField(reader, 'subTextColor', readerLabel, true);
    const tone = stringField(reader, 'contentTone').trim();
    if (tone && tone !== 'light' && tone !== 'dark') {
      throw new Error(`主题包的${readerLabel}.contentTone 只能是 light 或 dark`);
    }
    result.reader.contentTone = tone;
    const mode = stringField(reader, 'backgroundMode').trim();
    if (mode && mode !== 'ornaments' && mode !== 'image' && mode !== 'none') {
      throw new Error(`主题包的${readerLabel}.backgroundMode 只能是 ornaments、image 或 none`);
    }
    result.reader.backgroundMode = mode;
    const ornamentKinds: string[] = [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE];
    result.reader.leading = partAssetRef(reader, 'leading', manifest, ornamentKinds, readerLabel);
    result.reader.trailing = partAssetRef(reader, 'trailing', manifest, ornamentKinds, readerLabel);
    result.reader.image = partAssetRef(reader, 'image', manifest, [ThemePackageAssetKinds.IMAGE], readerLabel);
    const fit = stringField(reader, 'imageFit').trim();
    result.reader.imageFit = fit === 'contain' || fit === 'fill' ? fit : 'cover';
    result.reader.leadingScale = normalizeOrnamentScale(numberField(reader, 'leadingScale'));
    result.reader.trailingScale = normalizeOrnamentScale(numberField(reader, 'trailingScale'));
    // 0 是贴边，不能和“没写”混在一起，所以不走 numberField。
    result.reader.leadingInset = normalizeOrnamentInset(reader['leadingInset'] as number | undefined);
    result.reader.trailingInset = normalizeOrnamentInset(reader['trailingInset'] as number | undefined);
    if (mode === 'image' && !result.reader.image) {
      throw new Error(`主题包的${readerLabel} 整图模式需要 image`);
    }
    if (!mode && (result.reader.leading || result.reader.trailing || result.reader.image)) {
      result.reader.backgroundMode = result.reader.image ? 'image' : 'ornaments';
    }
    if (result.reader.backgroundMode === 'ornaments') {
      if (!result.reader.leading && !result.reader.trailing) {
        throw new Error(`主题包的${readerLabel} 角饰模式至少要有 leading 或 trailing 一张图`);
      }
      if (readerHasSingleCorner(result.reader) &&
        !manifest.requires.includes(ThemePackageFeatures.READER_SINGLE_CORNER)) {
        throw new Error(`主题包的${readerLabel} 只有一张角饰时 requires 要包含 ${ThemePackageFeatures.READER_SINGLE_CORNER}`);
      }
    }
  }
  const emphasis = objectField(record, 'emphasis');
  if (emphasis) {
    const emphasisLabel = `${label}.emphasis`;
    const mode = stringField(emphasis, 'mode').trim();
    if (mode && mode !== 'none' && mode !== 'text' && mode !== 'highlight' && mode !== 'bubble') {
      throw new Error(`主题包的${emphasisLabel}.mode 只能是 none、text、highlight 或 bubble`);
    }
    result.emphasis.mode = mode;
    result.emphasis.bubbleStyle = limitChars(stringField(emphasis, 'bubbleStyle').trim(), 40);
    result.emphasis.color = colorField(emphasis, 'color', emphasisLabel, true);
    result.emphasis.textColor = colorField(emphasis, 'textColor', emphasisLabel, true);
  }
  const title = objectField(record, 'titleEmphasis');
  if (title) {
    const titleLabel = `${label}.titleEmphasis`;
    const mode = stringField(title, 'mode').trim();
    if (mode && mode !== 'none' && mode !== 'text' && mode !== 'highlight' && mode !== 'bubble') {
      throw new Error(`主题包的${titleLabel}.mode 只能是 none、text、highlight 或 bubble`);
    }
    const parsed = new ThemePackagePartEmphasis();
    parsed.mode = mode;
    parsed.bubbleStyle = limitChars(stringField(title, 'bubbleStyle').trim(), 40);
    parsed.color = colorField(title, 'color', titleLabel, true);
    parsed.textColor = colorField(title, 'textColor', titleLabel, true);
    result.titleEmphasis = titleEmphasisIsEmpty(parsed) ? null : parsed;
  }
  const head = objectField(record, 'chapterHead');
  if (head) {
    const headLabel = `${label}.chapterHead`;
    // 位置不认得时按标题左侧处理（以后的版本可能加新位置）；颜色、素材写错照样报错。
    const parsed = new ThemePackageChapterHead();
    parsed.image = partAssetRef(head, 'image', manifest,
      [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE], headLabel);
    const placement = stringField(head, 'placement').trim();
    parsed.placement = placement === 'top' || placement === 'bottom' ? placement : '';
    parsed.scale = normalizeChapterHeadScale(numberField(head, 'scale'));
    // 对齐不认得时按跟随标题（以后的版本可能加新值）；没写间距时用默认。
    parsed.align = normalizeChapterHeadAlign(stringField(head, 'align').trim());
    parsed.offset = normalizeChapterHeadOffset(numberField(head, 'offset'));
    parsed.gap = typeof head['gap'] === 'number' ? normalizeChapterHeadGap(numberField(head, 'gap')) : -1;
    parsed.numberColor = colorField(head, 'numberColor', headLabel, true);
    parsed.dropCapImage = partAssetRef(head, 'dropCapImage', manifest,
      [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE], headLabel);
    parsed.dropCapLines = normalizeDropCapLines(numberField(head, 'dropCapLines'), !!parsed.dropCapImage);
    parsed.dropCapStyle = normalizeDropCapStyle(stringField(head, 'dropCapStyle').trim());
    parsed.dropCapColor = colorField(head, 'dropCapColor', headLabel, true);
    parsed.dropCapRatio = normalizeDropCapRatio(numberField(head, 'dropCapRatio'));
    result.chapterHead = chapterHeadIsEmpty(parsed) ? null : parsed;
  }
  const comment = objectField(record, 'commentBubble');
  if (comment) {
    const commentLabel = `${label}.commentBubble`;
    // 形状和图形不认得时按沿用处理（以后的版本可能加新样式）；颜色写错照样报错。
    const parsed = new ThemePackageCommentBubble();
    parsed.shape = stringField(comment, 'shape').trim();
    parsed.radius = typeof comment['radius'] === 'number' ? numberField(comment, 'radius') : -1;
    parsed.fill = colorField(comment, 'fill', commentLabel, true);
    parsed.stroke = colorField(comment, 'stroke', commentLabel, true);
    parsed.text = colorField(comment, 'text', commentLabel, true);
    parsed.ornament = stringField(comment, 'ornament').trim();
    parsed.ornamentColor = colorField(comment, 'ornamentColor', commentLabel, true);
    // 气泡图与角标图：SVG 或位图；旧版本应用不认这些字段，照旧画形状，所以不用声明 requires。
    const artwork: string[] = [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE];
    parsed.image = stringField(comment, 'image').trim() === COMMENT_IMAGE_NONE ? COMMENT_IMAGE_NONE :
      partAssetRef(comment, 'image', manifest, artwork, commentLabel);
    const readBox = (key: string): ThemePackageBubbleSlice | null => {
      const box = objectField(comment, key);
      if (!box) return null;
      const parsedBox = new ThemePackageBubbleSlice();
      parsedBox.left = typeof box['left'] === 'number' ? numberField(box, 'left') : 0;
      parsedBox.right = typeof box['right'] === 'number' ? numberField(box, 'right') : 0;
      parsedBox.top = typeof box['top'] === 'number' ? numberField(box, 'top') : 0;
      parsedBox.bottom = typeof box['bottom'] === 'number' ? numberField(box, 'bottom') : 0;
      return parsedBox;
    };
    parsed.imageSlice = readBox('imageSlice');
    parsed.imageText = readBox('imageText');
    parsed.imageRepeat = stringField(comment, 'imageRepeat').trim();
    parsed.imageBreak = stringField(comment, 'imageBreak').trim();
    parsed.imageTint = comment['imageTint'] === true;
    parsed.ornamentImage = partAssetRef(comment, 'ornamentImage', manifest, artwork, commentLabel);
    parsed.ornamentCorner = stringField(comment, 'ornamentCorner').trim();
    parsed.ornamentSize = typeof comment['ornamentSize'] === 'number' ? numberField(comment, 'ornamentSize') : -1;
    const normalized = normalizeCommentBubble(parsed);
    result.commentBubble = commentBubbleIsEmpty(normalized) ? null : normalized;
  }
  return result;
}

/** 气泡端饰、书架边框能用的素材：清单声明了 bitmap-cap-shelf-frame-v1 才收位图，否则只收 SVG。 */
function bitmapCapShelfFrameKinds(manifest: ThemePackageManifest): string[] {
  return manifest.requires.includes(ThemePackageFeatures.BITMAP_CAP_SHELF_FRAME) ?
    [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE] : [ThemePackageAssetKinds.VECTOR];
}

function decodeBubble(bubble: Record<string, Object>, manifest: ThemePackageManifest,
  label: string = 'parts.bubble', darkVariant: boolean = false, anyArtwork: boolean = false): ThemePackageBubble {
  const result = new ThemePackageBubble();
  // 认得 bubbleDark 的版本都会画位图边框，深色那套不用另外声明。标题气泡是新字段，旧版本整节忽略，素材类型不限。
  const frameFeature = anyArtwork || darkVariant || manifest.requires.includes(ThemePackageFeatures.BUBBLE_FRAME);
  const frameKinds: string[] = frameFeature ? [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE] :
    [ThemePackageAssetKinds.VECTOR];
  result.frame = partAssetRef(bubble, 'frame', manifest, frameKinds, label);
  result.cap = partAssetRef(bubble, 'cap', manifest, anyArtwork ?
    [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE] : bitmapCapShelfFrameKinds(manifest), label);
  if (!result.cap && !(frameFeature && result.frame)) {
    throw new Error(frameFeature ? `主题包的 ${label} 至少要有 cap 或 frame` : `主题包的 ${label} 需要 cap`);
  }
  const slice = objectField(bubble, 'frameSlice');
  if (slice) {
    const parsed = new ThemePackageBubbleSlice();
    parsed.left = numberField(slice, 'left');
    parsed.right = numberField(slice, 'right');
    parsed.top = numberField(slice, 'top');
    parsed.bottom = numberField(slice, 'bottom');
    result.frameSlice = normalizeBubbleFrameSlice(parsed);
  }
  const repeat = stringField(bubble, 'frameRepeat');
  result.frameRepeat = repeat === BubbleFrameRepeat.ROUND || repeat === BubbleFrameRepeat.STRETCH ? repeat : '';
  const lineBreak = stringField(bubble, 'frameBreak');
  result.frameBreak = lineBreak === BubbleFrameBreak.CUT || lineBreak === BubbleFrameBreak.FULL ? lineBreak : '';
  result.frameTint = bubble['frameTint'] === true;
  result.frameBand = normalizeBubbleFrameBand(numberField(bubble, 'frameBand'));
  result.frameShift = normalizeBubbleFrameShift(numberField(bubble, 'frameShift'));
  result.frameGapBefore = normalizeBubbleFrameGap(numberField(bubble, 'frameGapBefore'));
  result.frameGapAfter = normalizeBubbleFrameGap(numberField(bubble, 'frameGapAfter'));
  return result;
}

/** 只写用到的字段；没有边框时拉伸设置也不写。 */
export function encodeBubble(bubble: ThemePackageBubble): Record<string, Object> {
  const record: Record<string, Object> = {};
  if (bubble.cap) record['cap'] = bubble.cap;
  if (bubble.frame) {
    record['frame'] = bubble.frame;
    const slice = normalizeBubbleFrameSlice(bubble.frameSlice);
    if (slice) record['frameSlice'] = JSON.parse(JSON.stringify(slice)) as Object;
    if (bubble.frameRepeat === BubbleFrameRepeat.ROUND) record['frameRepeat'] = BubbleFrameRepeat.ROUND;
    if (bubble.frameBreak === BubbleFrameBreak.CUT) record['frameBreak'] = BubbleFrameBreak.CUT;
    if (bubble.frameTint) record['frameTint'] = true;
    const band = normalizeBubbleFrameBand(bubble.frameBand);
    if (band) record['frameBand'] = band;
    const shift = normalizeBubbleFrameShift(bubble.frameShift);
    if (shift) record['frameShift'] = shift;
    const gapBefore = normalizeBubbleFrameGap(bubble.frameGapBefore);
    if (gapBefore) record['frameGapBefore'] = gapBefore;
    const gapAfter = normalizeBubbleFrameGap(bubble.frameGapAfter);
    if (gapAfter) record['frameGapAfter'] = gapAfter;
  }
  return record;
}

function decodeTtsPanel(record: Record<string, Object> | null, manifest: ThemePackageManifest,
  label: string): ThemePackageTtsPanel | null {
  if (!record) return null;
  const result = new ThemePackageTtsPanel();
  result.artwork = partAssetRef(record, 'artwork', manifest,
    [ThemePackageAssetKinds.IMAGE, ThemePackageAssetKinds.VECTOR], label);
  result.skyColor = colorField(record, 'skyColor', label, true);
  result.surfaceColor = colorField(record, 'surfaceColor', label, true);
  result.glowColor = colorField(record, 'glowColor', label, true);
  if (!result.artwork || !result.skyColor || !result.surfaceColor || !result.glowColor) {
    throw new Error(`主题包的${label} 需要 artwork、skyColor、surfaceColor 和 glowColor`);
  }
  return result;
}

function decodeStartup(record: Record<string, Object> | null, manifest: ThemePackageManifest,
  label: string): ThemePackageStartup | null {
  if (!record) return null;
  const result = new ThemePackageStartup();
  result.image = partAssetRef(record, 'image', manifest, [ThemePackageAssetKinds.IMAGE], label);
  result.title = sanitizeStartupText(stringField(record, 'title'));
  result.subtitle = sanitizeStartupText(stringField(record, 'subtitle'));
  if (!result.image) {
    throw new Error(`主题包的${label} 需要 image`);
  }
  return result;
}

/** 区域落在图内、宽高为正。允许半个像素的取整误差。 */
export function isValidImageCrop(crop: ThemeImageCrop | null | undefined): boolean {
  if (!crop || typeof crop.image !== 'string' || !crop.image) return false;
  const values = [crop.x, crop.y, crop.width, crop.height, crop.imageWidth, crop.imageHeight];
  if (values.some((value: number): boolean => typeof value !== 'number' || !isFinite(value))) return false;
  if (crop.imageWidth <= 0 || crop.imageHeight <= 0 || crop.imageWidth > 100000 || crop.imageHeight > 100000) return false;
  if (crop.width <= 0 || crop.height <= 0 || crop.x < 0 || crop.y < 0) return false;
  return crop.x + crop.width <= crop.imageWidth + 0.5 && crop.y + crop.height <= crop.imageHeight + 0.5;
}

/** 在一组区域里找属于 image 的那条。 */
export function findImageCrop(crops: ThemeImageCrop[] | null | undefined, image: string): ThemeImageCrop | null {
  if (!image || !Array.isArray(crops)) return null;
  for (const crop of crops) {
    if (crop && crop.image === image) return crop;
  }
  return null;
}

/**
 * 去掉对不上素材位当前图片的区域（换了图、删了封面之后留下的），补齐本机旧记录缺的字段。
 * 解码、导出和编辑器改完素材后都走一遍。
 */
export function tidyImageCrops(parts: ThemePackageParts): void {
  const keep = (crop: ThemeImageCrop | null | undefined, image: string): ThemeImageCrop | null =>
    crop && image && crop.image === image && isValidImageCrop(crop) ? crop : null;
  if (parts.book) {
    const book = parts.book;
    const tidy = (covers: string[], source: ThemeImageCrop[]): ThemeImageCrop[] => {
      const crops: ThemeImageCrop[] = [];
      for (const cover of covers) {
        const crop = keep(findImageCrop(source, cover), cover);
        if (crop) crops.push(crop);
      }
      return crops;
    };
    if (!Array.isArray(book.coversDark)) book.coversDark = [];
    book.coverCrops = tidy(book.covers, book.coverCrops);
    book.coverCropsDark = tidy(book.coversDark, book.coverCropsDark);
    book.shelfFolderCrop = keep(book.shelfFolderCrop, book.shelfFolder);
    if (!book.shelfFolderDark) book.shelfFolderDark = '';
    book.shelfFolderCropDark = keep(book.shelfFolderCropDark, book.shelfFolderDark);
  }
  parts.homeBackdropLightCrop = keep(parts.homeBackdropLightCrop, parts.homeBackdropLight || '');
  parts.homeBackdropDarkCrop = keep(parts.homeBackdropDarkCrop, parts.homeBackdropDark || '');
  // 按固定的键顺序（书架通用在前）留下有图的条目，同一个键只留第一条。
  const shelf: ThemePackageShelfBackdrop[] = [];
  for (const layout of SHELF_BACKDROP_KEYS) {
    const item = findShelfBackdrop(parts.shelfBackdrops, layout);
    if (!item || (!item.light && !item.dark)) continue;
    const tidy = new ThemePackageShelfBackdrop();
    tidy.layout = layout;
    tidy.light = item.light || '';
    tidy.dark = item.dark || '';
    tidy.lightCrop = keep(item.lightCrop, tidy.light);
    tidy.darkCrop = keep(item.darkCrop, tidy.dark);
    shelf.push(tidy);
  }
  parts.shelfBackdrops = shelf;
}

function decodeImageCrop(value: Object | undefined, manifest: ThemePackageManifest, label: string): ThemeImageCrop | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'object' || Array.isArray(value)) throw new Error(`主题包的${label} 需要是对象`);
  const record = value as Record<string, Object>;
  const crop = new ThemeImageCrop();
  crop.image = partAssetRef(record, 'image', manifest, [ThemePackageAssetKinds.IMAGE], label);
  crop.x = numberField(record, 'x');
  crop.y = numberField(record, 'y');
  crop.width = numberField(record, 'width');
  crop.height = numberField(record, 'height');
  crop.imageWidth = numberField(record, 'imageWidth');
  crop.imageHeight = numberField(record, 'imageHeight');
  if (!isValidImageCrop(crop)) {
    throw new Error(`主题包的${label} 需要 image、落在 imageWidth × imageHeight 之内的 x、y、width、height`);
  }
  return crop;
}

function encodeImageCrop(crop: ThemeImageCrop): Record<string, Object> {
  const record: Record<string, Object> = {};
  record['image'] = crop.image;
  record['x'] = crop.x;
  record['y'] = crop.y;
  record['width'] = crop.width;
  record['height'] = crop.height;
  record['imageWidth'] = crop.imageWidth;
  record['imageHeight'] = crop.imageHeight;
  return record;
}

export function decodeParts(record: Record<string, Object>, manifest: ThemePackageManifest): ThemePackageParts {
  const parts = new ThemePackageParts();
  const light = objectField(record, 'light');
  const dark = objectField(record, 'dark');
  if (light) parts.light = decodeVariantParts(light, manifest, 'parts.light');
  if (dark) parts.dark = decodeVariantParts(dark, manifest, 'parts.dark');
  const tts = objectField(record, 'ttsPanel');
  if (tts) {
    parts.ttsPanelLight = decodeTtsPanel(objectField(tts, 'light'), manifest, 'parts.ttsPanel.light');
    parts.ttsPanelDark = decodeTtsPanel(objectField(tts, 'dark'), manifest, 'parts.ttsPanel.dark');
    if (!parts.ttsPanelLight && !parts.ttsPanelDark) {
      throw new Error('主题包的 parts.ttsPanel 至少要有 light 或 dark');
    }
  }
  const navigation = objectField(record, 'navigation');
  if (navigation) {
    parts.navigation = new ThemePackageNavigation();
    const icon: string[] = [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE];
    const result = parts.navigation as Object as Record<string, string>;
    for (const key of NAVIGATION_ICON_KEYS) {
      result[key] = partAssetRef(navigation, key, manifest, icon, 'parts.navigation');
    }
    parts.navigation.plugins = decodeNavigationPlugins(navigation, manifest, icon, 'parts.navigation');
    parts.navigation.labels = stringField(navigation, 'labels').trim() === 'hidden' ? 'hidden' : '';
    // 书架、发现、我的要么三个都给，要么都不给（只换轻应用、插件页签或“听”“足迹”的图标，其余用基底主题的）。
    if (navigationBaseIncomplete(parts.navigation)) {
      throw new Error('主题包的 parts.navigation 需要 bookshelf、explore、mine 三个图标');
    }
    if (navigationIsEmpty(parts.navigation)) {
      throw new Error('主题包的 parts.navigation 至少要有一个图标');
    }
    // 深色那套每个图标都可选，没给的沿用上面这套；没有 navigation 时整节不读。
    const navigationDark = objectField(record, 'navigationDark');
    if (navigationDark) {
      const dark = new ThemePackageNavigation();
      const darkResult = dark as Object as Record<string, string>;
      for (const key of NAVIGATION_ICON_KEYS) {
        darkResult[key] = partAssetRef(navigationDark, key, manifest, icon, 'parts.navigationDark');
      }
      dark.plugins = decodeNavigationPlugins(navigationDark, manifest, icon, 'parts.navigationDark');
      parts.navigationDark = navigationIsEmpty(dark) ? null : dark;
    }
  }
  const book = objectField(record, 'book');
  if (book) {
    parts.book = new ThemePackageBook();
    const decodeCovers = (key: string): string[] => {
      const refs: string[] = [];
      const covers = book[key];
      if (covers === undefined) return refs;
      if (!Array.isArray(covers) || covers.length > ThemePackageLimits.MAX_COVERS) {
        throw new Error(`主题包的 parts.book.${key} 最多 ${ThemePackageLimits.MAX_COVERS} 张`);
      }
      for (let i = 0; i < covers.length; i++) {
        const holder: Record<string, Object> = {};
        holder['cover'] = (covers as Object[])[i];
        const ref = partAssetRef(holder, 'cover', manifest, [ThemePackageAssetKinds.IMAGE], `parts.book.${key}[${i}]`);
        if (ref) refs.push(ref);
      }
      return refs;
    };
    const decodeCoverCrops = (key: string): ThemeImageCrop[] => {
      const crops: ThemeImageCrop[] = [];
      const source = book[key];
      if (source === undefined) return crops;
      if (!Array.isArray(source) || source.length > ThemePackageLimits.MAX_COVERS) {
        throw new Error(`主题包的 parts.book.${key} 最多 ${ThemePackageLimits.MAX_COVERS} 条`);
      }
      for (let i = 0; i < source.length; i++) {
        const crop = decodeImageCrop((source as Object[])[i], manifest, `parts.book.${key}[${i}]`);
        if (crop) crops.push(crop);
      }
      return crops;
    };
    parts.book.covers = decodeCovers('covers');
    parts.book.coversDark = decodeCovers('coversDark');
    if (Math.max(parts.book.covers.length, parts.book.coversDark.length) > ThemePackageLimits.MID_MAX_COVERS &&
      !manifest.requires.includes(ThemePackageFeatures.BOOK_COVERS_32)) {
      throw new Error(`主题包的 parts.book.covers、coversDark 超过 ${ThemePackageLimits.MID_MAX_COVERS} 张时 requires 要包含 ` +
        ThemePackageFeatures.BOOK_COVERS_32);
    }
    if (parts.book.covers.length > ThemePackageLimits.LEGACY_MAX_COVERS &&
      !manifest.requires.includes(ThemePackageFeatures.BOOK_COVERS_16) &&
      !manifest.requires.includes(ThemePackageFeatures.BOOK_COVERS_32)) {
      throw new Error(`主题包的 parts.book.covers 超过 ${ThemePackageLimits.LEGACY_MAX_COVERS} 张时 requires 要包含 ` +
        ThemePackageFeatures.BOOK_COVERS_16);
    }
    const shelfFrameKinds = bitmapCapShelfFrameKinds(manifest);
    parts.book.shelfFrame = partAssetRef(book, 'shelfFrame', manifest, shelfFrameKinds, 'parts.book');
    parts.book.shelfFrameDark = partAssetRef(book, 'shelfFrameDark', manifest, shelfFrameKinds, 'parts.book');
    parts.book.shelfFolder = partAssetRef(book, 'shelfFolder', manifest, [ThemePackageAssetKinds.IMAGE], 'parts.book');
    parts.book.shelfFolderDark = partAssetRef(book, 'shelfFolderDark', manifest, [ThemePackageAssetKinds.IMAGE],
      'parts.book');
    parts.book.coverCrops = decodeCoverCrops('coverCrops');
    parts.book.coverCropsDark = decodeCoverCrops('coverCropsDark');
    parts.book.shelfFolderCrop = decodeImageCrop(book['shelfFolderCrop'], manifest, 'parts.book.shelfFolderCrop');
    parts.book.shelfFolderCropDark = decodeImageCrop(book['shelfFolderCropDark'], manifest,
      'parts.book.shelfFolderCropDark');
    parts.book.noShelfFrame = book['noShelfFrame'] === true && !parts.book.shelfFrame;
    parts.book.noShelfFrameDark = book['noShelfFrameDark'] === true && !parts.book.shelfFrameDark;
    parts.book.noShelfFolder = book['noShelfFolder'] === true && !parts.book.shelfFolder;
    parts.book.noShelfFolderDark = book['noShelfFolderDark'] === true && !parts.book.shelfFolderDark;
    if (bookIsEmpty(parts.book)) {
      parts.book = null;
    }
  }
  const startup = objectField(record, 'startup');
  if (startup) {
    parts.startupLight = decodeStartup(objectField(startup, 'light'), manifest, 'parts.startup.light');
    parts.startupDark = decodeStartup(objectField(startup, 'dark'), manifest, 'parts.startup.dark');
    if (!parts.startupLight && !parts.startupDark) {
      throw new Error('主题包的 parts.startup 至少要有 light 或 dark');
    }
  }
  const bubble = objectField(record, 'bubble');
  if (bubble) {
    parts.bubble = decodeBubble(bubble, manifest);
  }
  const bubbleDark = objectField(record, 'bubbleDark');
  if (bubbleDark) {
    parts.bubbleDark = decodeBubble(bubbleDark, manifest, 'parts.bubbleDark', true);
  }
  const titleBubble = objectField(record, 'titleBubble');
  if (titleBubble) {
    parts.titleBubble = decodeBubble(titleBubble, manifest, 'parts.titleBubble', true, true);
  }
  const titleBubbleDark = objectField(record, 'titleBubbleDark');
  if (titleBubbleDark) {
    parts.titleBubbleDark = decodeBubble(titleBubbleDark, manifest, 'parts.titleBubbleDark', true, true);
  }
  const homeBackdrop = objectField(record, 'homeBackdrop');
  if (homeBackdrop) {
    const image: string[] = [ThemePackageAssetKinds.IMAGE];
    parts.homeBackdropLight = partAssetRef(homeBackdrop, 'light', manifest, image, 'parts.homeBackdrop');
    parts.homeBackdropDark = partAssetRef(homeBackdrop, 'dark', manifest, image, 'parts.homeBackdrop');
    if (!parts.homeBackdropLight && !parts.homeBackdropDark) {
      throw new Error('主题包的 parts.homeBackdrop 至少要有 light 或 dark');
    }
    parts.homeBackdropLightCrop = decodeImageCrop(homeBackdrop['lightCrop'], manifest, 'parts.homeBackdrop.lightCrop');
    parts.homeBackdropDarkCrop = decodeImageCrop(homeBackdrop['darkCrop'], manifest, 'parts.homeBackdrop.darkCrop');
  }
  parts.logo = partAssetRef(record, 'logo', manifest, [ThemePackageAssetKinds.VECTOR, ThemePackageAssetKinds.IMAGE],
    'parts');
  parts.preview = partAssetRef(record, 'preview', manifest, [ThemePackageAssetKinds.IMAGE], 'parts');
  const shelfBackdrop = objectField(record, 'shelfBackdrop');
  if (shelfBackdrop) {
    const image: string[] = [ThemePackageAssetKinds.IMAGE];
    for (const layout of SHELF_BACKDROP_KEYS) {
      const entry = objectField(shelfBackdrop, layout);
      if (!entry) continue;
      const label = `parts.shelfBackdrop.${layout}`;
      const item = new ThemePackageShelfBackdrop();
      item.layout = layout;
      item.light = partAssetRef(entry, 'light', manifest, image, label);
      item.dark = partAssetRef(entry, 'dark', manifest, image, label);
      if (!item.light && !item.dark) {
        throw new Error(`主题包的 ${label} 至少要有 light 或 dark`);
      }
      item.lightCrop = decodeImageCrop(entry['lightCrop'], manifest, `${label}.lightCrop`);
      item.darkCrop = decodeImageCrop(entry['darkCrop'], manifest, `${label}.darkCrop`);
      parts.shelfBackdrops.push(item);
    }
  }
  const shelfBackdropDisplay = record['shelfBackdropDisplay'];
  if (shelfBackdropDisplay !== undefined && shelfBackdropDisplay !== null) {
    if (typeof shelfBackdropDisplay !== 'object' || Array.isArray(shelfBackdropDisplay)) {
      throw new Error('主题包的 parts.shelfBackdropDisplay 要是对象');
    }
    parts.shelfBackdropDisplay = normalizeShelfBackdropDisplay(shelfBackdropDisplay as Record<string, Object>);
  }
  for (const key of ['shelfBackdropFill', 'homeBackdropFill']) {
    const fill = record[key];
    if (fill === undefined || fill === null) continue;
    if (typeof fill !== 'object' || Array.isArray(fill)) throw new Error(`主题包的 parts.${key} 要是对象`);
    const pair = normalizeBackdropFillPair(fill as Record<string, Object>);
    if (key === 'shelfBackdropFill') parts.shelfBackdropFill = pair;
    else parts.homeBackdropFill = pair;
  }
  parts.shelfOrnaments = decodeShelfOrnaments(record['shelfOrnaments'], manifest);
  parts.progressBar = decodeProgressBar(record['progressBar'], manifest);
  const radius = objectField(record, 'radius');
  if (radius) {
    const result: Record<string, number> = {};
    for (const key of RADIUS_KEYS) {
      const value = radius[key];
      if (value === undefined) continue;
      if (typeof value !== 'number' || !isFinite(value) || value < 0 || value > 48) {
        throw new Error(`主题包的 parts.radius.${key} 需要 0 到 48 之间的数字`);
      }
      result[key] = Math.round(value);
    }
    parts.radius = result;
  }
  const typography = objectField(record, 'typography');
  if (typography) {
    parts.appFont = partAssetRef(typography, 'appFont', manifest, [ThemePackageAssetKinds.FONT], 'parts.typography');
    parts.appFontFamily = limitChars(stripControlChars(stringField(typography, 'appFontFamily')), 120);
    if (parts.appFont && !manifest.requires.includes(ThemePackageFeatures.FONTS)) {
      throw new Error('主题包清单已损坏');
    }
  }
  tidyImageCrops(parts);
  return parts;
}

function decodeShelfOrnaments(value: Object | null | undefined, manifest: ThemePackageManifest): ThemePackageShelfOrnament[] {
  const result: ThemePackageShelfOrnament[] = [];
  if (value === undefined || value === null) return result;
  if (typeof value !== 'object' || Array.isArray(value)) throw new Error('主题包的 parts.shelfOrnaments 要是对象');
  const items = (value as Record<string, Object>)['items'];
  if (items === undefined || items === null) return result;
  if (!Array.isArray(items)) throw new Error('主题包的 parts.shelfOrnaments.items 要是数组');
  if (items.length > SHELF_ORNAMENT_MAX) {
    throw new Error(`主题包的书柜摆件最多 ${SHELF_ORNAMENT_MAX} 件`);
  }
  // 只收位图：ArkUI 的 Image 画 SVG 时渐变会只剩一个颜色，编辑器上传 SVG 时先画成 PNG。
  const kinds = [ThemePackageAssetKinds.IMAGE];
  (items as Object[]).forEach((raw: Object, index: number): void => {
    const label = `parts.shelfOrnaments.items[${index}]`;
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error(`主题包的 ${label} 要是对象`);
    const entry = raw as Record<string, Object>;
    const item = new ThemePackageShelfOrnament();
    item.id = stringField(entry, 'id').trim();
    if (!isValidShelfOrnamentId(item.id)) {
      throw new Error(`主题包的 ${label}.id 要是 1–24 个小写字母、数字、- 或 _`);
    }
    if (result.some((other: ThemePackageShelfOrnament): boolean => other.id === item.id)) {
      throw new Error(`主题包的书柜摆件 id 重复：${item.id}`);
    }
    item.name = limitChars(stripControlChars(stringField(entry, 'name')).trim(), 8);
    item.image = partAssetRef(entry, 'image', manifest, kinds, label);
    if (!item.image) throw new Error(`主题包的 ${label} 缺少 image`);
    item.imageDark = partAssetRef(entry, 'imageDark', manifest, kinds, label);
    item.height = normalizeShelfOrnamentHeight(entry['height']);
    const effect = stringField(entry, 'effect');
    item.effect = SHELF_ORNAMENT_EFFECTS.includes(effect) ? effect : 'sway';
    item.dimInDark = entry['dimInDark'] !== false;
    result.push(item);
  });
  return result;
}

function decodeTrackStretch(record: Record<string, Object>, key: string, label: string): ThemePackageTrackStretch | null {
  const raw = record[key];
  if (raw === undefined || raw === null) return null;
  if (typeof raw !== 'object' || Array.isArray(raw)) throw new Error(`主题包的 ${label}.${key} 要是对象`);
  const item = raw as Record<string, Object>;
  const stretch = new ThemePackageTrackStretch();
  stretch.left = item['left'] as number;
  stretch.right = item['right'] as number;
  stretch.round = item['repeat'] === BubbleFrameRepeat.ROUND;
  return normalizeTrackStretch(stretch);
}

function encodeTrackStretch(value: ThemePackageTrackStretch): Record<string, Object> {
  const record: Record<string, Object> = {};
  record['left'] = value.left;
  record['right'] = value.right;
  if (value.round) record['repeat'] = BubbleFrameRepeat.ROUND;
  return record;
}

function decodeProgressBar(value: Object | null | undefined, manifest: ThemePackageManifest): ThemePackageProgressBar | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'object' || Array.isArray(value)) throw new Error('主题包的 parts.progressBar 要是对象');
  const record = value as Record<string, Object>;
  const section = (key: string): Record<string, Object> => {
    const raw = record[key];
    if (raw === undefined || raw === null) return {};
    if (typeof raw !== 'object' || Array.isArray(raw)) throw new Error(`主题包的 parts.progressBar.${key} 要是对象`);
    return raw as Record<string, Object>;
  };
  // 只收位图，理由同书柜摆件。
  const kinds = [ThemePackageAssetKinds.IMAGE];
  const result = new ThemePackageProgressBar();
  const track = section('track');
  result.thickness = normalizeProgressThickness(track['thickness']);
  result.rest = progressColor(track['rest']);
  result.restDark = progressColor(track['restDark']);
  // fill 也可以直接写成两个颜色的数组；单独写了 fillEnd 时以它为准。
  const fill = progressColorPair(track['fill']);
  result.fill = fill[0];
  result.fillEnd = result.fill ? (progressColor(track['fillEnd']) || fill[1]) : '';
  const fillDark = progressColorPair(track['fillDark']);
  result.fillDark = fillDark[0];
  result.fillEndDark = result.fillDark ? (progressColor(track['fillEndDark']) || fillDark[1]) : '';
  const thumb = section('thumb');
  const label = 'parts.progressBar';
  const shape = stringField(thumb, 'shape');
  result.thumbShape = PROGRESS_THUMB_SHAPES.includes(shape) ? shape : '';
  result.thumbBorder = progressColor(thumb['border']);
  result.thumbBorderDark = progressColor(thumb['borderDark']);
  result.thumbImage = partAssetRef(thumb, 'image', manifest, kinds, `${label}.thumb`);
  result.thumbImageDark = partAssetRef(thumb, 'imageDark', manifest, kinds, `${label}.thumb`);
  result.thumbSize = normalizeProgressThumbSize(thumb['size']);
  result.thumbLift = thumb['lift'] !== false;
  const image = section('trackImage');
  const imageLabel = `${label}.trackImage`;
  result.trackFill = partAssetRef(image, 'fill', manifest, kinds, imageLabel);
  result.trackFillDark = partAssetRef(image, 'fillDark', manifest, kinds, imageLabel);
  result.trackRest = partAssetRef(image, 'rest', manifest, kinds, imageLabel);
  result.trackRestDark = partAssetRef(image, 'restDark', manifest, kinds, imageLabel);
  // 图没给时设置跟着作废，这里写了也不留。
  if (result.trackFill) result.trackFillStretch = decodeTrackStretch(image, 'fillStretch', imageLabel);
  if (result.trackFillDark) result.trackFillDarkStretch = decodeTrackStretch(image, 'fillDarkStretch', imageLabel);
  if (result.trackRest) result.trackRestStretch = decodeTrackStretch(image, 'restStretch', imageLabel);
  if (result.trackRestDark) result.trackRestDarkStretch = decodeTrackStretch(image, 'restDarkStretch', imageLabel);
  if (stringField(image, 'layout') === PROGRESS_LAYOUT_LAYERS && progressBarHasTrackImage(result)) {
    result.trackLayers = true;
    result.trackUnder = image['under'] === true;
    result.trackLayersStretch = decodeTrackStretch(image, 'layersStretch', imageLabel);
    if (result.trackFillDark) result.trackLayersDarkStretch = decodeTrackStretch(image, 'layersDarkStretch', imageLabel);
  }
  result.trackHeight = normalizeProgressTrackHeight(image['height']);
  result.trackStart = partAssetRef(image, 'start', manifest, kinds, imageLabel);
  result.trackStartDark = partAssetRef(image, 'startDark', manifest, kinds, imageLabel);
  result.trackEnd = partAssetRef(image, 'end', manifest, kinds, imageLabel);
  result.trackEndDark = partAssetRef(image, 'endDark', manifest, kinds, imageLabel);
  return progressBarIsEmpty(result) ? null : result;
}

function encodeProgressBar(value: ThemePackageProgressBar): Record<string, Object> {
  const record: Record<string, Object> = {};
  const track: Record<string, Object> = {};
  if (value.thickness) track['thickness'] = value.thickness;
  if (value.rest) track['rest'] = value.rest;
  if (value.restDark) track['restDark'] = value.restDark;
  if (value.fill) track['fill'] = value.fill;
  if (value.fill && value.fillEnd) track['fillEnd'] = value.fillEnd;
  if (value.fillDark) track['fillDark'] = value.fillDark;
  if (value.fillDark && value.fillEndDark) track['fillEndDark'] = value.fillEndDark;
  if (Object.keys(track).length > 0) record['track'] = track;
  const thumb: Record<string, Object> = {};
  if (value.thumbShape) thumb['shape'] = value.thumbShape;
  if (value.thumbBorder) thumb['border'] = value.thumbBorder;
  if (value.thumbBorderDark) thumb['borderDark'] = value.thumbBorderDark;
  if (value.thumbImage) thumb['image'] = value.thumbImage;
  if (value.thumbImageDark) thumb['imageDark'] = value.thumbImageDark;
  if (Object.keys(thumb).length > 0) {
    thumb['size'] = normalizeProgressThumbSize(value.thumbSize);
    thumb['lift'] = value.thumbLift !== false;
    record['thumb'] = thumb;
  }
  const image: Record<string, Object> = {};
  const images: string[][] = [['fill', value.trackFill], ['fillDark', value.trackFillDark], ['rest', value.trackRest],
    ['restDark', value.trackRestDark], ['start', value.trackStart], ['startDark', value.trackStartDark],
    ['end', value.trackEnd], ['endDark', value.trackEndDark]];
  for (const pair of images) {
    if (pair[1]) image[pair[0]] = pair[1];
  }
  if (Object.keys(image).length > 0) {
    const keys: string[] = ['fillStretch', 'fillDarkStretch', 'restStretch', 'restDarkStretch'];
    PROGRESS_STRETCH_SLOTS.forEach((slot: string, index: number): void => {
      const stretch = progressBarImage(value, slot) ? normalizeTrackStretch(progressBarStretch(value, slot)) : null;
      if (stretch) image[keys[index]] = encodeTrackStretch(stretch);
    });
    if (value.trackLayers && progressBarHasTrackImage(value)) {
      image['layout'] = PROGRESS_LAYOUT_LAYERS;
      const light = normalizeTrackStretch(value.trackLayersStretch);
      if (light) image['layersStretch'] = encodeTrackStretch(light);
      const dark = value.trackFillDark ? normalizeTrackStretch(value.trackLayersDarkStretch) : null;
      if (dark) image['layersDarkStretch'] = encodeTrackStretch(dark);
      if (value.trackUnder) image['under'] = true;
    }
    image['height'] = normalizeProgressTrackHeight(value.trackHeight);
    record['trackImage'] = image;
  }
  return record;
}

function encodeVariantParts(variant: ThemePackageVariantParts): Record<string, Object> {
  const record: Record<string, Object> = {};
  record['colors'] = JSON.parse(JSON.stringify(variant.colors)) as Object;
  record['reader'] = JSON.parse(JSON.stringify(variant.reader)) as Object;
  record['emphasis'] = JSON.parse(JSON.stringify(variant.emphasis)) as Object;
  if (variant.commentBubble && !commentBubbleIsEmpty(variant.commentBubble)) {
    record['commentBubble'] = encodeCommentBubble(variant.commentBubble);
  }
  const title = variant.titleEmphasis;
  if (title && !titleEmphasisIsEmpty(title)) {
    const titleRecord: Record<string, Object> = {};
    if (title.mode) titleRecord['mode'] = title.mode;
    if (title.bubbleStyle) titleRecord['bubbleStyle'] = title.bubbleStyle;
    if (title.color) titleRecord['color'] = title.color;
    if (title.textColor) titleRecord['textColor'] = title.textColor;
    record['titleEmphasis'] = titleRecord;
  }
  const head = variant.chapterHead ? normalizeChapterHead(variant.chapterHead) : null;
  if (head && !chapterHeadIsEmpty(head)) {
    const headRecord: Record<string, Object> = {};
    if (head.image) {
      headRecord['image'] = head.image;
      if (head.placement) headRecord['placement'] = head.placement;
      if (head.scale !== 1) headRecord['scale'] = head.scale;
      if (head.align) headRecord['align'] = head.align;
      if (head.offset !== 0) headRecord['offset'] = head.offset;
      if (head.gap >= 0) headRecord['gap'] = head.gap;
    }
    if (head.numberColor) headRecord['numberColor'] = head.numberColor;
    if (head.dropCapLines > 0) {
      headRecord['dropCapLines'] = head.dropCapLines;
      if (head.dropCapStyle) headRecord['dropCapStyle'] = head.dropCapStyle;
      if (head.dropCapImage) {
        headRecord['dropCapImage'] = head.dropCapImage;
        if (head.dropCapRatio !== DROP_CAP_RATIO_DEFAULT) headRecord['dropCapRatio'] = head.dropCapRatio;
      }
    }
    if (head.dropCapColor) headRecord['dropCapColor'] = head.dropCapColor;
    record['chapterHead'] = headRecord;
  }
  return record;
}

export function encodeParts(parts: ThemePackageParts): Record<string, Object> {
  const record: Record<string, Object> = {};
  if (parts.light) record['light'] = encodeVariantParts(parts.light);
  if (parts.dark) record['dark'] = encodeVariantParts(parts.dark);
  if (parts.ttsPanelLight || parts.ttsPanelDark) {
    const tts: Record<string, Object> = {};
    if (parts.ttsPanelLight) tts['light'] = JSON.parse(JSON.stringify(parts.ttsPanelLight)) as Object;
    if (parts.ttsPanelDark) tts['dark'] = JSON.parse(JSON.stringify(parts.ttsPanelDark)) as Object;
    record['ttsPanel'] = tts;
  }
  if (parts.navigation) {
    const navigation = JSON.parse(JSON.stringify(parts.navigation)) as Record<string, Object>;
    // 旧版本应用还有“搜索”页签，要求四个图标都在：用发现的图标顶上。
    if (!navigation['search']) {
      navigation['search'] = navigation['explore'] || '';
      if (!navigation['searchSelected']) navigation['searchSelected'] = navigation['exploreSelected'] || '';
    }
    // 没有插件页签图标时不写 plugins（本机旧记录里也没有这个字段）。
    const plugins = encodeNavigationPlugins(parts.navigation);
    if (plugins) navigation['plugins'] = plugins;
    else delete navigation['plugins'];
    record['navigation'] = navigation as Object;
    if (parts.navigationDark && !navigationIsEmpty(parts.navigationDark)) {
      const dark: Record<string, Object> = {};
      const source = parts.navigationDark as Object as Record<string, string>;
      for (const key of NAVIGATION_ICON_KEYS) {
        if (source[key]) dark[key] = source[key];
      }
      const darkPlugins = encodeNavigationPlugins(parts.navigationDark);
      if (darkPlugins) dark['plugins'] = darkPlugins;
      record['navigationDark'] = dark;
    }
  }
  if (parts.book) {
    const book: Record<string, Object> = {};
    // 只有深色封面时写成 covers：显示效果一样（浅色本来就借用它），旧版本应用也认得。
    const onlyDark = parts.book.covers.length === 0;
    const covers = bookCoversFor(parts.book, false);
    const coversDark: string[] = onlyDark ? [] : (parts.book.coversDark || []);
    const encodeCrops = (list: string[], source: ThemeImageCrop[]): Record<string, Object>[] => {
      const crops: Record<string, Object>[] = [];
      for (const cover of list) {
        const crop = findImageCrop(source, cover);
        if (isValidImageCrop(crop)) crops.push(encodeImageCrop(crop as ThemeImageCrop));
      }
      return crops;
    };
    book['covers'] = covers.slice();
    if (coversDark.length > 0) book['coversDark'] = coversDark.slice();
    // 书架边框、文件夹插画同理：只有深色那张时写成 shelfFrame / shelfFolder（浅色选了“不用”时除外）。
    const frameLightOff = !parts.book.shelfFrame && !!parts.book.noShelfFrame;
    const folderLightOff = !parts.book.shelfFolder && !!parts.book.noShelfFolder;
    const shelfFrame = bookShelfFrameFor(parts.book, false);
    const shelfFrameDark = parts.book.shelfFrame || frameLightOff ? (parts.book.shelfFrameDark || '') : '';
    if (shelfFrame) book['shelfFrame'] = shelfFrame;
    if (shelfFrameDark && shelfFrameDark !== shelfFrame) book['shelfFrameDark'] = shelfFrameDark;
    if (frameLightOff) book['noShelfFrame'] = true;
    if (!parts.book.shelfFrameDark && parts.book.noShelfFrameDark) book['noShelfFrameDark'] = true;
    if (folderLightOff) book['noShelfFolder'] = true;
    if (!parts.book.shelfFolderDark && parts.book.noShelfFolderDark) book['noShelfFolderDark'] = true;
    const onlyDarkFolder = !parts.book.shelfFolder && !folderLightOff;
    const shelfFolder = bookFolderFor(parts.book, false);
    const shelfFolderDark = onlyDarkFolder ? '' : (parts.book.shelfFolderDark || '');
    if (shelfFolder) book['shelfFolder'] = shelfFolder;
    if (shelfFolderDark) book['shelfFolderDark'] = shelfFolderDark;
    const coverCrops = encodeCrops(covers, onlyDark ? parts.book.coverCropsDark : parts.book.coverCrops);
    if (coverCrops.length > 0) book['coverCrops'] = coverCrops;
    const coverCropsDark = encodeCrops(coversDark, parts.book.coverCropsDark);
    if (coverCropsDark.length > 0) book['coverCropsDark'] = coverCropsDark;
    const folderCrop = onlyDarkFolder ? parts.book.shelfFolderCropDark : parts.book.shelfFolderCrop;
    if (folderCrop && folderCrop.image === shelfFolder && isValidImageCrop(folderCrop)) {
      book['shelfFolderCrop'] = encodeImageCrop(folderCrop);
    }
    const folderCropDark = parts.book.shelfFolderCropDark;
    if (shelfFolderDark && folderCropDark && folderCropDark.image === shelfFolderDark && isValidImageCrop(folderCropDark)) {
      book['shelfFolderCropDark'] = encodeImageCrop(folderCropDark);
    }
    record['book'] = book;
  }
  if (parts.startupLight || parts.startupDark) {
    const startup: Record<string, Object> = {};
    if (parts.startupLight) startup['light'] = JSON.parse(JSON.stringify(parts.startupLight)) as Object;
    if (parts.startupDark) startup['dark'] = JSON.parse(JSON.stringify(parts.startupDark)) as Object;
    record['startup'] = startup;
  }
  // 浅色那套写成 bubble（只给了深色时就是深色那套），深色只写不同的那几项。
  const lightBubble = bubbleFor(parts, false);
  if (lightBubble) record['bubble'] = encodeBubble(lightBubble);
  const darkBubble = bubbleDarkDifference(parts);
  if (darkBubble) record['bubbleDark'] = encodeBubble(darkBubble);
  const lightTitleBubble = titleBubbleFor(parts, false);
  if (lightTitleBubble) record['titleBubble'] = encodeBubble(lightTitleBubble);
  const darkTitleBubble = titleBubbleDarkDifference(parts);
  if (darkTitleBubble) record['titleBubbleDark'] = encodeBubble(darkTitleBubble);
  if (parts.homeBackdropLight || parts.homeBackdropDark) {
    const homeBackdrop: Record<string, Object> = {};
    if (parts.homeBackdropLight) homeBackdrop['light'] = parts.homeBackdropLight;
    if (parts.homeBackdropDark) homeBackdrop['dark'] = parts.homeBackdropDark;
    const lightCrop = parts.homeBackdropLightCrop;
    if (lightCrop && lightCrop.image === parts.homeBackdropLight && isValidImageCrop(lightCrop)) {
      homeBackdrop['lightCrop'] = encodeImageCrop(lightCrop);
    }
    const darkCrop = parts.homeBackdropDarkCrop;
    if (darkCrop && darkCrop.image === parts.homeBackdropDark && isValidImageCrop(darkCrop)) {
      homeBackdrop['darkCrop'] = encodeImageCrop(darkCrop);
    }
    record['homeBackdrop'] = homeBackdrop;
  }
  const shelfBackdrop: Record<string, Object> = {};
  for (const layout of SHELF_BACKDROP_KEYS) {
    const item = findShelfBackdrop(parts.shelfBackdrops, layout);
    if (!item || (!item.light && !item.dark)) continue;
    const entry: Record<string, Object> = {};
    if (item.light) entry['light'] = item.light;
    if (item.dark) entry['dark'] = item.dark;
    if (item.lightCrop && item.lightCrop.image === item.light && isValidImageCrop(item.lightCrop)) {
      entry['lightCrop'] = encodeImageCrop(item.lightCrop);
    }
    if (item.darkCrop && item.darkCrop.image === item.dark && isValidImageCrop(item.darkCrop)) {
      entry['darkCrop'] = encodeImageCrop(item.darkCrop);
    }
    shelfBackdrop[layout] = entry;
  }
  if (Object.keys(shelfBackdrop).length > 0) record['shelfBackdrop'] = shelfBackdrop;
  const shelfDisplay = normalizeShelfBackdropDisplay(parts.shelfBackdropDisplay);
  if (shelfDisplay) record['shelfBackdropDisplay'] = encodeShelfBackdropDisplay(shelfDisplay);
  const shelfFill = normalizeBackdropFillPair(parts.shelfBackdropFill);
  if (shelfFill) record['shelfBackdropFill'] = encodeBackdropFillPair(shelfFill);
  const homeFill = normalizeBackdropFillPair(parts.homeBackdropFill);
  if (homeFill) record['homeBackdropFill'] = encodeBackdropFillPair(homeFill);
  const ornaments = (parts.shelfOrnaments || []).filter((item: ThemePackageShelfOrnament): boolean => !!item.image);
  if (ornaments.length > 0) {
    record['shelfOrnaments'] = {
      items: ornaments.map((item: ThemePackageShelfOrnament): Record<string, Object> => {
        const entry: Record<string, Object> = {};
        entry['id'] = item.id;
        if (item.name) entry['name'] = item.name;
        entry['image'] = item.image;
        if (item.imageDark) entry['imageDark'] = item.imageDark;
        entry['height'] = normalizeShelfOrnamentHeight(item.height);
        entry['effect'] = SHELF_ORNAMENT_EFFECTS.includes(item.effect) ? item.effect : 'sway';
        entry['dimInDark'] = item.dimInDark !== false;
        return entry;
      })
    } as Record<string, Object>;
  }
  const progressBar = normalizeProgressBar(parts.progressBar);
  if (progressBar) record['progressBar'] = encodeProgressBar(progressBar);
  if (parts.logo) record['logo'] = parts.logo;
  if (parts.preview) record['preview'] = parts.preview;
  if (parts.radius) record['radius'] = parts.radius;
  if (parts.appFont || parts.appFontFamily) {
    const typography: Record<string, Object> = {};
    if (parts.appFont) typography['appFont'] = parts.appFont;
    if (parts.appFontFamily) typography['appFontFamily'] = parts.appFontFamily;
    record['typography'] = typography;
  }
  return record;
}

/** parts 里引用到的全部素材引用（去重，顺序稳定）。 */
export function partsAssetRefs(parts: ThemePackageParts): string[] {
  const refs: string[] = [];
  const add = (value: string): void => {
    if (value && !refs.includes(value)) refs.push(value);
  };
  for (const variant of [parts.light, parts.dark]) {
    if (!variant) continue;
    add(variant.reader.leading);
    add(variant.reader.trailing);
    add(variant.reader.image);
    const comment = variant.commentBubble;
    if (comment) {
      if (comment.image && comment.image !== COMMENT_IMAGE_NONE) add(comment.image);
      add(comment.ornamentImage || '');
    }
    if (variant.chapterHead) {
      add(variant.chapterHead.image || '');
      add(variant.chapterHead.dropCapImage || '');
    }
  }
  for (const tts of [parts.ttsPanelLight, parts.ttsPanelDark]) {
    if (tts) add(tts.artwork);
  }
  for (const set of [parts.navigation, parts.navigationDark]) {
    if (!set) continue;
    // 本机旧版记录里没有选中态字段和 plugins。
    const navigation = set as Object as Record<string, string>;
    for (const key of NAVIGATION_ICON_KEYS) add(navigation[key] || '');
    for (const key of navigationPluginKeys(set)) {
      add(navigationPluginIcon(set, key, false));
      add(navigationPluginIcon(set, key, true));
    }
  }
  if (parts.book) {
    for (const cover of parts.book.covers) add(cover);
    // 本机旧版记录里没有深色封面字段。
    for (const cover of parts.book.coversDark || []) add(cover);
    add(parts.book.shelfFrame);
    add(parts.book.shelfFrameDark || '');
    add(parts.book.shelfFolder);
    add(parts.book.shelfFolderDark || '');
  }
  for (const startup of [parts.startupLight, parts.startupDark]) {
    if (startup) add(startup.image);
  }
  for (const bubble of [parts.bubble, parts.bubbleDark, parts.titleBubble || null, parts.titleBubbleDark || null]) {
    if (!bubble) continue;
    add(bubble.frame);
    add(bubble.cap);
  }
  // 本机旧版记录里没有这两个字段。
  add(parts.homeBackdropLight || '');
  add(parts.homeBackdropDark || '');
  for (const item of parts.shelfBackdrops || []) {
    add(item.light || '');
    add(item.dark || '');
  }
  // 本机旧记录里没有书柜摆件。
  for (const item of parts.shelfOrnaments || []) {
    add(item.image || '');
    add(item.imageDark || '');
  }
  // 本机旧记录里没有进度条。
  progressBarAssetRefs(parts.progressBar).forEach(add);
  add(parts.logo);
  add(parts.preview);
  add(parts.appFont);
  return refs;
}

/** 换掉插件页签图标的引用，顺带去掉两张图都空的键（本机旧记录里没有 plugins，补成空的）。 */
function mapNavigationPlugins(navigation: ThemePackageNavigation,
  swap: (value: string) => string): Record<string, ThemePackageNavigationPluginIcon> {
  const result: Record<string, ThemePackageNavigationPluginIcon> = {};
  for (const key of navigationPluginKeys(navigation)) {
    const item = new ThemePackageNavigationPluginIcon();
    item.icon = swap(navigationPluginIcon(navigation, key, false));
    item.iconSelected = swap(navigationPluginIcon(navigation, key, true));
    result[key] = item;
  }
  return result;
}

/** 把 parts 里的素材引用按映射表换掉（导出时换成 assets/ 路径，安装时换成本机 URI）。 */
export function mapPartsAssetRefs(parts: ThemePackageParts, map: (ref: string) => string): ThemePackageParts {
  const copy = JSON.parse(JSON.stringify(parts)) as ThemePackageParts;
  const swap = (value: string): string => value ? map(value) : '';
  for (const variant of [copy.light, copy.dark]) {
    if (!variant) continue;
    variant.reader.leading = swap(variant.reader.leading);
    variant.reader.trailing = swap(variant.reader.trailing);
    variant.reader.image = swap(variant.reader.image);
    const comment = variant.commentBubble;
    if (comment) {
      // 本机旧记录里没有这两个字段。
      if (comment.image && comment.image !== COMMENT_IMAGE_NONE) comment.image = swap(comment.image);
      comment.ornamentImage = swap(comment.ornamentImage || '');
    }
    // 本机旧记录里没有章首装饰。
    if (variant.chapterHead) {
      variant.chapterHead.image = swap(variant.chapterHead.image || '');
      variant.chapterHead.dropCapImage = swap(variant.chapterHead.dropCapImage || '');
    } else {
      variant.chapterHead = null;
    }
  }
  for (const tts of [copy.ttsPanelLight, copy.ttsPanelDark]) {
    if (tts) tts.artwork = swap(tts.artwork);
  }
  if (copy.navigation) {
    const navigation = copy.navigation as Object as Record<string, string>;
    for (const key of NAVIGATION_ICON_KEYS) navigation[key] = swap(navigation[key] || '');
    copy.navigation.plugins = mapNavigationPlugins(copy.navigation, swap);
  }
  if (copy.navigationDark) {
    const navigation = copy.navigationDark as Object as Record<string, string>;
    for (const key of NAVIGATION_ICON_KEYS) navigation[key] = swap(navigation[key] || '');
    copy.navigationDark.plugins = mapNavigationPlugins(copy.navigationDark, swap);
  } else {
    copy.navigationDark = null;
  }
  if (copy.book) {
    copy.book.covers = copy.book.covers.map((cover: string): string => swap(cover));
    copy.book.coversDark = (copy.book.coversDark || []).map((cover: string): string => swap(cover));
    copy.book.shelfFrame = swap(copy.book.shelfFrame);
    copy.book.shelfFrameDark = swap(copy.book.shelfFrameDark || '');
    copy.book.shelfFolder = swap(copy.book.shelfFolder);
    copy.book.shelfFolderDark = swap(copy.book.shelfFolderDark || '');
    // 本机旧记录里没有这两个字段。
    const swapCrop = (crop: ThemeImageCrop): ThemeImageCrop => {
      crop.image = swap(crop.image);
      return crop;
    };
    copy.book.coverCrops = (copy.book.coverCrops || []).map(swapCrop);
    copy.book.coverCropsDark = (copy.book.coverCropsDark || []).map(swapCrop);
    if (copy.book.shelfFolderCrop) copy.book.shelfFolderCrop.image = swap(copy.book.shelfFolderCrop.image);
    else copy.book.shelfFolderCrop = null;
    if (copy.book.shelfFolderCropDark) copy.book.shelfFolderCropDark.image = swap(copy.book.shelfFolderCropDark.image);
    else copy.book.shelfFolderCropDark = null;
  }
  for (const startup of [copy.startupLight, copy.startupDark]) {
    if (startup) startup.image = swap(startup.image);
  }
  if (copy.bubble) {
    copy.bubble.frame = swap(copy.bubble.frame);
    copy.bubble.cap = swap(copy.bubble.cap);
  }
  if (copy.bubbleDark) {
    copy.bubbleDark.frame = swap(copy.bubbleDark.frame);
    copy.bubbleDark.cap = swap(copy.bubbleDark.cap);
  } else {
    copy.bubbleDark = null;
  }
  // 本机旧记录里没有标题气泡。
  for (const key of ['titleBubble', 'titleBubbleDark']) {
    const holder = copy as Object as Record<string, ThemePackageBubble | null | undefined>;
    const bubble = holder[key];
    if (bubble) {
      bubble.frame = swap(bubble.frame);
      bubble.cap = swap(bubble.cap);
    } else {
      holder[key] = null;
    }
  }
  copy.homeBackdropLight = swap(copy.homeBackdropLight || '');
  copy.homeBackdropDark = swap(copy.homeBackdropDark || '');
  if (copy.homeBackdropLightCrop) copy.homeBackdropLightCrop.image = swap(copy.homeBackdropLightCrop.image);
  else copy.homeBackdropLightCrop = null;
  if (copy.homeBackdropDarkCrop) copy.homeBackdropDarkCrop.image = swap(copy.homeBackdropDarkCrop.image);
  else copy.homeBackdropDarkCrop = null;
  copy.shelfBackdrops = (copy.shelfBackdrops || []).map((item: ThemePackageShelfBackdrop): ThemePackageShelfBackdrop => {
    item.light = swap(item.light || '');
    item.dark = swap(item.dark || '');
    if (item.lightCrop) item.lightCrop.image = swap(item.lightCrop.image);
    else item.lightCrop = null;
    if (item.darkCrop) item.darkCrop.image = swap(item.darkCrop.image);
    else item.darkCrop = null;
    return item;
  });
  // 本机旧记录里没有。
  copy.shelfBackdropDisplay = normalizeShelfBackdropDisplay(copy.shelfBackdropDisplay);
  copy.shelfBackdropFill = normalizeBackdropFillPair(copy.shelfBackdropFill);
  copy.homeBackdropFill = normalizeBackdropFillPair(copy.homeBackdropFill);
  // 本机旧记录里没有书柜摆件。
  copy.shelfOrnaments = (copy.shelfOrnaments || []).map((item: ThemePackageShelfOrnament): ThemePackageShelfOrnament => {
    item.image = swap(item.image || '');
    item.imageDark = swap(item.imageDark || '');
    return item;
  });
  // 本机旧记录里没有进度条。
  const bar = copy.progressBar;
  if (bar) {
    bar.thumbImage = swap(bar.thumbImage || '');
    bar.thumbImageDark = swap(bar.thumbImageDark || '');
    bar.trackFill = swap(bar.trackFill || '');
    bar.trackFillDark = swap(bar.trackFillDark || '');
    bar.trackRest = swap(bar.trackRest || '');
    bar.trackRestDark = swap(bar.trackRestDark || '');
    bar.trackStart = swap(bar.trackStart || '');
    bar.trackStartDark = swap(bar.trackStartDark || '');
    bar.trackEnd = swap(bar.trackEnd || '');
    bar.trackEndDark = swap(bar.trackEndDark || '');
  } else {
    copy.progressBar = null;
  }
  copy.logo = swap(copy.logo);
  copy.preview = swap(copy.preview);
  copy.appFont = swap(copy.appFont);
  return copy;
}

/** 导入预览里列出的部件名称。 */
export function describeParts(parts: ThemePackageParts): string[] {
  const items: string[] = [];
  if (parts.light || parts.dark) {
    const modes: string[] = [];
    if (parts.light) modes.push('浅色');
    if (parts.dark) modes.push('深色');
    items.push(`${modes.join('与')}配色`);
  }
  const readerModes: string[] = [];
  for (const variant of [parts.light, parts.dark]) {
    if (variant && variant.reader.backgroundMode && variant.reader.backgroundMode !== 'none') {
      const reader = variant.reader;
      readerModes.push(reader.backgroundMode !== 'image' ? '角饰' :
        (reader.leading || reader.trailing ? '整图+角饰' : '整图'));
    }
  }
  if (readerModes.length > 0) items.push(`阅读背景（${readerModes.join('、')}）`);
  if (parts.ttsPanelLight || parts.ttsPanelDark) items.push('朗读/有声书面板插画');
  if (parts.navigation) items.push(parts.navigationDark ? '导航图标（含深色）' : '导航图标');
  if (parts.book) {
    const book: string[] = [];
    const lightCovers = bookCoversFor(parts.book, false).length;
    const darkCovers = parts.book.covers.length > 0 ? (parts.book.coversDark || []).length : 0;
    if (lightCovers > 0 && darkCovers > 0) book.push(`封面 浅色 ${lightCovers} 张、深色 ${darkCovers} 张`);
    else if (lightCovers > 0) book.push(`封面 ${lightCovers} 张`);
    if (parts.book.shelfFrame && parts.book.shelfFrameDark) book.push('书架边框（浅色、深色）');
    else if (parts.book.shelfFrame || parts.book.shelfFrameDark) book.push('书架边框');
    if (parts.book.shelfFolder && parts.book.shelfFolderDark) book.push('文件夹插画（浅色、深色）');
    else if (parts.book.shelfFolder || parts.book.shelfFolderDark) book.push('文件夹插画');
    if (bookShelfFrameOff(parts.book, false) || bookShelfFrameOff(parts.book, true)) book.push('不用书架边框');
    if (bookFolderOff(parts.book, false) || bookFolderOff(parts.book, true)) book.push('不用文件夹插画');
    if (book.length > 0) items.push(book.join('、'));
  }
  if (parts.startupLight || parts.startupDark) items.push('启动封面');
  const bubble = bubbleFor(parts, false);
  if (bubble) {
    const name = bubble.cap && bubble.frame ? '强调气泡端饰与边框' : (bubble.frame ? '强调气泡边框' : '强调气泡端饰');
    items.push(bubbleDarkDifference(parts) ? `${name}（含深色）` : name);
  }
  if ((parts.light && parts.light.titleEmphasis) || (parts.dark && parts.dark.titleEmphasis) || titleBubbleFor(parts, false)) {
    const titleBubble = titleBubbleFor(parts, false);
    items.push(titleBubble ? (titleBubbleDarkDifference(parts) ? '标题强调与标题气泡（含深色）' : '标题强调与标题气泡') :
      '标题强调');
  }
  const lightHead = chapterHeadFor(parts, false);
  const darkHead = chapterHeadFor(parts, true);
  if (lightHead || darkHead) {
    const hasImage = !!((lightHead && lightHead.image) || (darkHead && darkHead.image));
    const hasColor = !!((lightHead && lightHead.numberColor) || (darkHead && darkHead.numberColor));
    const hasCap = !!((lightHead && lightHead.dropCapLines > 0) || (darkHead && darkHead.dropCapLines > 0));
    const names: string[] = [];
    if (hasImage) names.push('标题饰图');
    if (hasColor) names.push('序号行颜色');
    if (hasCap) names.push('首字装饰');
    items.push(`章首装饰（${names.join('、')}）`);
  }
  if ((parts.light && parts.light.commentBubble) || (parts.dark && parts.dark.commentBubble)) {
    items.push(commentBubbleHasImage(commentBubbleFor(parts, false)) || commentBubbleHasImage(commentBubbleFor(parts, true)) ?
      '段评气泡（含气泡图）' : '段评气泡');
  }
  if (parts.homeBackdropLight || parts.homeBackdropDark) {
    const modes: string[] = [];
    if (parts.homeBackdropLight) modes.push('浅色');
    if (parts.homeBackdropDark) modes.push('深色');
    items.push(`首页背景（${modes.join('、')}）`);
  }
  const shelfLayouts: string[] = [];
  for (const item of parts.shelfBackdrops || []) {
    if (item.light || item.dark) shelfLayouts.push(shelfBackdropKeyName(item.layout));
  }
  if (shelfLayouts.length > 0) items.push(`书架背景（${shelfLayouts.join('、')}）`);
  if (parts.shelfBackdropDisplay && (parts.homeBackdropLight || parts.homeBackdropDark || shelfLayouts.length > 0)) {
    items.push('书架背景全屏');
  }
  const shelfFill = normalizeBackdropFillPair(parts.shelfBackdropFill);
  if (shelfFill) items.push(backdropFillLabel('书架背景纯色', shelfFill));
  const homeFill = normalizeBackdropFillPair(parts.homeBackdropFill);
  if (homeFill) items.push(backdropFillLabel('页签顶部纯色', homeFill));
  const ornamentCount = (parts.shelfOrnaments || []).length;
  if (ornamentCount > 0) items.push(`书柜摆件 ${ornamentCount} 件`);
  const bar = parts.progressBar;
  if (bar && !progressBarIsEmpty(bar)) {
    const layers: string[] = [];
    if (bar.thickness || bar.rest || bar.restDark || bar.fill || bar.fillDark || bar.thumbShape) layers.push('颜色');
    if (bar.thumbImage || bar.thumbImageDark) layers.push('滑块图');
    if (bar.trackFill || bar.trackFillDark || bar.trackRest || bar.trackRestDark || bar.trackStart || bar.trackEnd) {
      layers.push('轨道图');
    }
    items.push(layers.length > 0 ? `进度条（${layers.join('、')}）` : '进度条');
  }
  if (parts.logo) items.push('主题标识');
  if (parts.radius) items.push('圆角');
  if (parts.appFont || parts.appFontFamily) items.push('界面字体');
  return items;
}

/** 从阅读设置取出随主题走的排版字段。 */
export function pickLayout(source: Record<string, Object>): Record<string, Object> {
  const layout: Record<string, Object> = {};
  for (const key of LAYOUT_KEYS) {
    const value = source[key];
    // Structured title settings must travel as complete JSON, never a truncated short label.
    if (key === 'titleStyleRaw' && typeof value === 'string' && value.length > 8000) continue;
    if (typeof value === 'number' ? isFinite(value) : (typeof value === 'string' || typeof value === 'boolean')) {
      layout[key] = typeof value === 'string' ?
        limitChars(value, key === 'readerInfoBarConfig' || key === 'titleStyleRaw' ? 8000 : 200) : value;
    }
  }
  return layout;
}

/** 把排版字段写回阅读设置；类型与目标字段不同的值忽略，交给阅读设置的规范化处理范围。 */
export function applyLayout(target: Record<string, Object>, layout: Record<string, Object>): void {
  for (const key of LAYOUT_KEYS) {
    const value = layout[key];
    if (value === undefined || value === null) continue;
    if (typeof target[key] === typeof value) {
      target[key] = value;
    }
  }
}

export class SourceRestriction {
  // 被替换掉的部件，用于预览提示，例如「深色 · 强调气泡（月鹤）」。
  replaced: string[] = [];
  // 来自更新版本、本机没有的部件。
  unknown: string[] = [];
}

/**
 * 导入方无权使用的部件来源换成可用的主题。canUse 判断主题是否免费或已获得，known 判断本机是否认得这个主题 ID，
 * themeName 用于提示文案，fallback 是替代用的免费主题。
 */
export function restrictSources(settings: Record<string, Object>, canUse: (themeId: string) => boolean,
  known: (themeId: string) => boolean, themeName: (themeId: string) => string,
  fallback: string): SourceRestriction {
  const result = new SourceRestriction();
  const base = settings['customBaseThemeId'];
  if (typeof base !== 'string' || !known(base) || !canUse(base)) {
    settings['customBaseThemeId'] = fallback;
  }
  const modes: string[] = ['customLightSources', 'customDarkSources'];
  for (const modeKey of modes) {
    const sources = settings[modeKey];
    if (!sources || typeof sources !== 'object' || Array.isArray(sources)) {
      continue;
    }
    const record = sources as Record<string, Object>;
    const modeLabel = modeKey === 'customLightSources' ? '浅色' : '深色';
    for (const field of THEME_SOURCE_FIELDS) {
      const value = record[field.key];
      if (typeof value !== 'string' || !value) continue;
      if (!known(value)) {
        record[field.key] = fallback;
        result.unknown.push(`${modeLabel} · ${field.label}`);
      } else if (!canUse(value)) {
        record[field.key] = fallback;
        result.replaced.push(`${modeLabel} · ${field.label}（${themeName(value)}）`);
      }
    }
  }
  return result;
}

/**
 * 主题包里没写的部件取自 baseTheme，导入后整套基底资源都会随包生效。导入方没有这套主题时，与部件来源同一规则换成
 * fallback，否则只写一个 baseTheme 就能拿到付费主题的封面、角饰和图标。主题包 ID 作基底、或本机不认得的主题也换成
 * fallback（后者记进 unknown）。会直接改写 manifest.baseTheme。
 */
export function restrictBaseTheme(manifest: ThemePackageManifest, canUse: (themeId: string) => boolean,
  known: (themeId: string) => boolean, themeName: (themeId: string) => string, fallback: string): SourceRestriction {
  const result = new SourceRestriction();
  const base = (manifest.baseTheme || '').trim();
  if (!base || base === fallback) {
    manifest.baseTheme = fallback;
    return result;
  }
  if (isPackThemeId(base)) {
    manifest.baseTheme = fallback;
  } else if (!known(base)) {
    manifest.baseTheme = fallback;
    result.unknown.push('包里没设计的部件（基底主题）');
  } else if (!canUse(base)) {
    manifest.baseTheme = fallback;
    result.replaced.push(`包里没设计的部件（基底主题：${themeName(base)}）`);
  }
  return result;
}

export class RuleMergeResult {
  rulesJson: string = '[]';
  added: number = 0;
  skipped: number = 0;
}

/** 包内强调规则追加到已有规则之后：表达式相同的跳过，新加的规则换新 ID，避免与已有规则冲突。 */
export function mergeRules(existingJson: string, incomingJson: string, idSeed: number): RuleMergeResult {
  const existing = parseRuleArray(existingJson);
  const incoming = parseRuleArray(incomingJson);
  const patterns = new Set<string>();
  for (const rule of existing) {
    patterns.add(ruleString(rule, 'pattern').trim());
  }
  const result = new RuleMergeResult();
  const merged: Record<string, Object>[] = existing.slice();
  for (const rule of incoming) {
    const pattern = ruleString(rule, 'pattern').trim();
    if (!pattern || patterns.has(pattern) || merged.length >= ThemePackageLimits.MAX_RULES) {
      result.skipped++;
      continue;
    }
    patterns.add(pattern);
    const copy: Record<string, Object> = {};
    for (const key of Object.keys(rule)) {
      copy[key] = rule[key];
    }
    copy['id'] = `rule_${idSeed}_${result.added}`;
    copy['expanded'] = false;
    merged.push(copy);
    result.added++;
  }
  result.rulesJson = JSON.stringify(merged);
  return result;
}

function parseRuleArray(text: string): Record<string, Object>[] {
  if (!text) return [];
  try {
    const parsed = JSON.parse(text) as Object;
    const list = Array.isArray(parsed) ? parsed as Object[] :
      (parsed && typeof parsed === 'object' && Array.isArray((parsed as Record<string, Object>)['rules']) ?
        (parsed as Record<string, Object>)['rules'] as Object[] : []);
    const rules: Record<string, Object>[] = [];
    for (const item of list) {
      if (item && typeof item === 'object' && !Array.isArray(item)) {
        rules.push(item as Record<string, Object>);
      }
    }
    return rules;
  } catch (_) {
    return [];
  }
}

function ruleString(rule: Record<string, Object>, key: string): string {
  const value = rule[key];
  return typeof value === 'string' ? value : '';
}

/**
 * 把排版和规则里的字体名从导出设备的名字换成本机安装后的名字。
 * 没能安装的自定义字体退回跟随全局字体，并记下字体显示名用于提示。
 */
export function remapFonts(layout: Record<string, Object> | null, rules: Record<string, Object>[],
  installed: Map<string, string>, displayNames: Map<string, string>): string[] {
  const missing: string[] = [];
  const remap = (holder: Record<string, Object>, modeKey: string, familyKey: string): void => {
    if (holder[modeKey] !== 'custom') return;
    const family = typeof holder[familyKey] === 'string' ? holder[familyKey] as string : '';
    const next = installed.get(family);
    if (next) {
      holder[familyKey] = next;
      return;
    }
    holder[modeKey] = 'global';
    holder[familyKey] = '';
    const name = displayNames.get(family) || family;
    if (name && !missing.includes(name)) missing.push(name);
  };
  if (layout) {
    remap(layout, 'bodyFontMode', 'bodyFontFamily');
    remap(layout, 'titleFontMode', 'titleFontFamily');
  }
  for (const rule of rules) {
    remap(rule, 'fontMode', 'fontFamily');
  }
  return missing;
}
