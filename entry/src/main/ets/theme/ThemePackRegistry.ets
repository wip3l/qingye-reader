import {
  isPackThemeId,
  packageIdOfThemeId,
  packReaderBackgroundId,
  packThemeId,
  findImageCrop,
  findShelfBackdrop,
  normalizeOrnamentInset,
  normalizeOrnamentScale,
  shelfBackdropFor,
  SHELF_BACKDROP_ALL,
  normalizeBackdropFillPair,
  normalizeShelfBackdropDisplay,
  ThemeImageCrop,
  ThemePackageBubbleSlice,
  BubbleFrameBreak,
  BubbleFrameRepeat,
  bubbleFrameBandOrDefault,
  bubbleFrameSliceOrDefault,
  normalizeBubbleFrameShift,
  normalizeBubbleFrameGap,
  bubbleFor,
  normalizeCommentBubble,
  commentBubbleFor,
  COMMENT_IMAGE_NONE,
  isPackTitleBubbleStyle,
  packTitleBubbleStyleId,
  titleBubbleFor,
  chapterHeadFor,
  ThemePackageBubble,
  ThemePackageCredits,
  ThemePackageParts,
  ThemePackageShelfBackdrop,
  ThemePackageShelfOrnament,
  ThemePackageProgressBar,
  normalizeProgressBar,
  ThemePackageBackdropFillPair,
  ThemePackageShelfBackdropDisplay,
  ThemePackageVariantParts,
  NAVIGATION_ICON_KEYS,
  navigationPluginIcon,
  navigationPluginKeys,
  navigationPluginSlot,
  ThemePackageNavigation,
  bookFolderOff,
  bookShelfFrameOff
} from './share/ThemePackageFormat';
import { DefaultBaseRevision, ThemePack, ThemeVariant } from './ThemeModels';
import { ImageFileSize } from '../utils/ImageFileSize';

/** 带显示区域的素材位，见 ThemePackRegistry.imageCrop。 */
export class ThemeImageSlots {
  static readonly COVER: string = 'cover';
  static readonly FOLDER: string = 'folder';
  static readonly BACKDROP: string = 'backdrop';
}

/** 正文要画的气泡边框：素材地址与已换成具体值的拉伸设置（缺省都已补上）。 */
export class ResolvedBubbleFrame {
  asset: string = '';
  aspect: number = 3;
  slice: ThemePackageBubbleSlice = new ThemePackageBubbleSlice();
  round: boolean = false;
  cut: boolean = false;
  tint: boolean = false;
  /** 文字带高度是字号的几倍。 */
  band: number = 1.36;
  /** 文字带上下挪动，按字号的比例，正数往下。 */
  shift: number = 0;
  /** 离前字、后字的距离，按字号的比例（见 ThemePackageBubble.frameGapBefore）。 */
  gapBefore: number = 0;
  gapAfter: number = 0;
}

/** 安装在本机的主题包落盘记录（theme_packs/<packageId>/pack.json）：素材引用是包目录下的相对路径。 */
export class ThemePackRecord {
  packageId: string = '';
  name: string = '';
  author: string = '';
  version: string = '';
  description: string = '';
  baseTheme: string = '';
  // baseTheme 里 plain-default 的含义版本；旧记录没有这项，读回时换成原默认主题（见 DefaultBaseRevision）。
  baseRevision: number = DefaultBaseRevision.CURRENT;
  installedAt: number = 0;
  credits: ThemePackageCredits | null = null;
  parts: ThemePackageParts = new ThemePackageParts();
  // 只在本机：编辑器逐个上传导航图标时，没传的页签用这套内置图标（第一次上传时导航来源主题的图标）。
  navFallbackIconPackId: string = '';
  // 只在本机：编辑器只给某种书架布局传了背景、没传通用首页背景时，通用那张继续用这套内置主题的
  // （上传时“首页背景”来源所选的主题），浅色、深色各记各的。
  homeBackdropFallbackLight: string = '';
  homeBackdropFallbackDark: string = '';
  // 编辑器把“取自”主题的阅读背景素材拷进包里的记录，浅色、深色各一份（见 ReaderInheritedCopies）。
  readerInheritedLight: ReaderInheritedCopies | null = null;
  readerInheritedDark: ReaderInheritedCopies | null = null;
}

/**
 * 自定义方案的阅读背景按格子选“不用”时，要把其余跟随的素材（来源主题的整图、角饰）拷进方案自己的包，
 * 这里记下哪几个文件是拷来的、拷自哪个背景素材键：编辑器据此把它们仍显示成“跟随”，
 * 导出时拷自非免费内置主题的文件不随包分享。
 */
export class ReaderInheritedCopies {
  sourceAssetId: string = '';
  leading: string = '';
  trailing: string = '';
  image: string = '';

  static normalize(value: ReaderInheritedCopies | null | undefined): ReaderInheritedCopies | null {
    if (!value || typeof value !== 'object' || typeof value.sourceAssetId !== 'string') return null;
    const copies = new ReaderInheritedCopies();
    copies.sourceAssetId = value.sourceAssetId;
    copies.leading = typeof value.leading === 'string' ? value.leading : '';
    copies.trailing = typeof value.trailing === 'string' ? value.trailing : '';
    copies.image = typeof value.image === 'string' ? value.image : '';
    return copies.leading || copies.trailing || copies.image ? copies : null;
  }

  pathOf(slot: string): string {
    if (slot === 'image') return this.image;
    return slot === 'trailing' ? this.trailing : this.leading;
  }

  setPath(slot: string, path: string): void {
    if (slot === 'image') this.image = path;
    else if (slot === 'trailing') this.trailing = path;
    else this.leading = path;
  }
}

export class InstalledThemePackReader {
  // 'ornaments'、'image'、'none'，空表示沿用基底主题。
  mode: string = '';
  leading: string = '';
  trailing: string = '';
  image: string = '';
  imageFit: string = 'cover';
  // 左上、右下角饰各自的显示大小倍数（0.5–3）。
  leadingScale: number = 1;
  trailingScale: number = 1;
  // 左上、右下角饰各自的边距倍数（0–3，0 是贴边）。
  leadingInset: number = 1;
  trailingInset: number = 1;
}

export class InstalledThemePackTtsPanel {
  artwork: string = '';
  skyColor: string = '';
  surfaceColor: string = '';
  glowColor: string = '';
}

/** 某个模式下的包内气泡：素材已换成本机地址，端饰、边框已按 bubbleFor 补上另一种模式的。 */
export class InstalledThemePackBubble {
  frame: string = '';
  cap: string = '';
  // 边框的拉伸设置，原样来自所属那张边框（见 ThemePackageBubble）。
  frameSlice: ThemePackageBubbleSlice | null = null;
  frameRepeat: string = '';
  frameBreak: string = '';
  frameTint: boolean = false;
  frameBand: number = 0;
  frameShift: number = 0;
  frameGapBefore: number = 0;
  frameGapAfter: number = 0;
  private aspectValue: number = 0;

  /** 边框原图的宽 / 高，读不出来时按 3:1；第一次用到时才读文件头。 */
  frameAspect(): number {
    if (this.aspectValue <= 0 && this.frame) {
      const aspect = ImageFileSize.aspect(this.frame);
      this.aspectValue = aspect > 0 ? aspect : 3;
    }
    return this.aspectValue;
  }
}

export class InstalledThemePackStartup {
  image: string = '';
  title: string = '';
  subtitle: string = '';
}

/** 已安装的主题包：主题令牌加各部件素材的本机 URI。素材字段为空表示包里没带，回退到基底主题。 */
export class InstalledThemePack {
  packageId: string = '';
  themeId: string = '';
  name: string = '';
  author: string = '';
  version: string = '';
  description: string = '';
  baseTheme: string = '';
  dir: string = '';
  credits: ThemePackageCredits | null = null;
  pack: ThemePack = new ThemePack();
  readerLight: InstalledThemePackReader = new InstalledThemePackReader();
  readerDark: InstalledThemePackReader = new InstalledThemePackReader();
  ttsLight: InstalledThemePackTtsPanel | null = null;
  ttsDark: InstalledThemePackTtsPanel | null = null;
  navBookshelf: string = '';
  navExplore: string = '';
  navMine: string = '';
  // 第四个页签“听”“足迹”的图标，可选：没给时用基底主题的图标。
  navListen: string = '';
  navFootprint: string = '';
  // 选中态图标，没给的页签选中时用普通图标。
  navBookshelfSelected: string = '';
  navExploreSelected: string = '';
  navMineSelected: string = '';
  navListenSelected: string = '';
  navFootprintSelected: string = '';
  // “轻应用”页签的图标，可选：没给时用内置的轻应用图标。
  navHub: string = '';
  navHubSelected: string = '';
  navHideLabels: boolean = false;
  // 深色模式单独的图标（键同 NAVIGATION_ICON_KEYS），没给的沿用上面那些。
  navDark: Map<string, string> = new Map<string, string>();
  // 插件底栏页签的图标，键是 navigationPluginSlot（插件 ID 或“插件 ID:页签 ID”，选中态带 #selected）。
  // 没给的页签用插件自带的图标。
  navPlugins: Map<string, string> = new Map<string, string>();
  // 深色模式单独的插件页签图标，键同 navPlugins，没给的沿用 navPlugins。
  navPluginsDark: Map<string, string> = new Map<string, string>();
  // 编辑器逐个上传导航图标时可能只有几张：缺的页签用基底主题的这套图标。
  navFallbackIconPackId: string = '';
  covers: string[] = [];
  // 深色模式单独的一套封面；空着时深色也用 covers。
  coversDark: string[] = [];
  shelfFrame: string = '';
  // 深色模式单独的书架边框；空着时深色也用 shelfFrame。
  shelfFrameDark: string = '';
  shelfFolder: string = '';
  // 深色模式单独的文件夹插画；空着时深色也用 shelfFolder。
  shelfFolderDark: string = '';
  // 选了“不用”的模式（见 bookShelfFrameOff / bookFolderOff）：这个模式不画边框、分组不用文件夹插画。
  shelfFrameOffLight: boolean = false;
  shelfFrameOffDark: boolean = false;
  shelfFolderOffLight: boolean = false;
  shelfFolderOffDark: boolean = false;
  // 某个模式既没有图又没选“不用”时接着用的素材 ID（基底主题的），只要有一个模式有图或选了“不用”，
  // 素材 ID 就指向本包，另一个模式靠它退回基底。
  shelfFrameFallbackId: string = '';
  shelfFolderFallbackId: string = '';
  startupLight: InstalledThemePackStartup | null = null;
  startupDark: InstalledThemePackStartup | null = null;
  bubbleLight: InstalledThemePackBubble = new InstalledThemePackBubble();
  bubbleDark: InstalledThemePackBubble = new InstalledThemePackBubble();
  // 标题强调用的端饰与边框，按 titleBubbleFor 补齐两种模式。
  titleBubbleLight: InstalledThemePackBubble = new InstalledThemePackBubble();
  titleBubbleDark: InstalledThemePackBubble = new InstalledThemePackBubble();
  homeBackdropLight: string = '';
  homeBackdropDark: string = '';
  // 按书架布局分别给的背景，素材和区域都已换成本机地址。
  shelfBackdrops: ThemePackageShelfBackdrop[] = [];
  // 书架页背景铺满整屏的设置；null 表示顶部淡出。
  shelfBackdropDisplay: ThemePackageShelfBackdropDisplay | null = null;
  // 书架、页签顶部只铺颜色（可叠纹理）的背景；null 表示用图片。
  shelfBackdropFill: ThemePackageBackdropFillPair | null = null;
  homeBackdropFill: ThemePackageBackdropFillPair | null = null;
  // 书柜摆件，image / imageDark 已换成本机地址；用户在“摆件设置”里自己摆出来（见 ShelfThemeOrnaments）。
  shelfOrnaments: ThemePackageShelfOrnament[] = [];
  // 进度条，图都已换成本机地址；null 表示包里没给（见 ThemeProgressBar）。
  progressBar: ThemePackageProgressBar | null = null;
  // 包里没有通用首页背景时接着用的内置主题（见 ThemePackRecord）。
  homeBackdropFallbackLight: string = '';
  homeBackdropFallbackDark: string = '';
  // 显示区域（动图取景）；image 已换成本机地址，和上面的素材地址对得上。
  coverCrops: ThemeImageCrop[] = [];
  coverCropsDark: ThemeImageCrop[] = [];
  shelfFolderCrop: ThemeImageCrop | null = null;
  shelfFolderCropDark: ThemeImageCrop | null = null;
  homeBackdropLightCrop: ThemeImageCrop | null = null;
  homeBackdropDarkCrop: ThemeImageCrop | null = null;
  logo: string = '';
  preview: string = '';
  appFont: string = '';
  record: ThemePackRecord = new ThemePackRecord();

  /** 三个普通图标都齐：主题包格式要求的完整导航，只有这样才随分享导出。 */
  hasNavigation(): boolean {
    return !!this.navBookshelf && !!this.navExplore && !!this.navMine;
  }

  hasAnyNavigation(): boolean {
    return !!this.navBookshelf || !!this.navExplore || !!this.navMine || !!this.navListen || !!this.navFootprint ||
      !!this.navHub || !!this.navHubSelected || this.navPlugins.size > 0 || this.navPluginsDark.size > 0;
  }

  /** 端饰和边框有一样就算包内气泡：只有边框时强调文字照样套边框，不画端饰。两种模式的素材互相补齐，看一种就够。 */
  hasBubble(): boolean {
    return !!this.bubbleLight.cap || !!this.bubbleLight.frame;
  }

  bubble(darkMode: boolean): InstalledThemePackBubble {
    return darkMode ? this.bubbleDark : this.bubbleLight;
  }

  /** 标题气泡（titleBubble）有端饰或边框。 */
  hasTitleBubble(): boolean {
    return !!this.titleBubbleLight.cap || !!this.titleBubbleLight.frame;
  }

  titleBubble(darkMode: boolean): InstalledThemePackBubble {
    return darkMode ? this.titleBubbleDark : this.titleBubbleLight;
  }

  /** 气泡样式 pack:<id>:title 用标题气泡，pack:<id> 用强调气泡。 */
  bubbleForStyle(styleId: string, darkMode: boolean): InstalledThemePackBubble {
    return isPackTitleBubbleStyle(styleId) ? this.titleBubble(darkMode) : this.bubble(darkMode);
  }

  hasBubbleForStyle(styleId: string): boolean {
    return isPackTitleBubbleStyle(styleId) ? this.hasTitleBubble() : this.hasBubble();
  }

  shelfFrameFor(darkMode: boolean): string {
    if (this.shelfFrameOff(darkMode)) return '';
    return darkMode ? (this.shelfFrameDark || this.shelfFrame) : (this.shelfFrame || this.shelfFrameDark);
  }

  shelfFrameOff(darkMode: boolean): boolean {
    return darkMode ? this.shelfFrameOffDark : this.shelfFrameOffLight;
  }

  shelfFolderOff(darkMode: boolean): boolean {
    return darkMode ? this.shelfFolderOffDark : this.shelfFolderOffLight;
  }

  reader(darkMode: boolean): InstalledThemePackReader {
    return darkMode ? this.readerDark : this.readerLight;
  }

  /** 某个模式下显示的封面：没有深色那套就用 covers，只有深色那套时浅色也用它（同 bookCoversFor）。 */
  coversFor(darkMode: boolean): string[] {
    if (darkMode) return this.coversDark.length > 0 ? this.coversDark : this.covers;
    return this.covers.length > 0 ? this.covers : this.coversDark;
  }

  /** 某个模式下显示的文件夹插画，规则同封面（同 bookFolderFor）。 */
  shelfFolderFor(darkMode: boolean): string {
    if (this.shelfFolderOff(darkMode)) return '';
    return darkMode ? (this.shelfFolderDark || this.shelfFolder) : (this.shelfFolder || this.shelfFolderDark);
  }

  startup(darkMode: boolean): InstalledThemePackStartup | null {
    return (darkMode ? this.startupDark : this.startupLight) || this.startupLight || this.startupDark;
  }

  homeBackdrop(darkMode: boolean): string {
    return darkMode ? this.homeBackdropDark : this.homeBackdropLight;
  }

  /** 某种书架布局专属的背景；没有时为空串。 */
  shelfBackdrop(layout: string, darkMode: boolean): string {
    return shelfBackdropFor(this.shelfBackdrops, layout, darkMode);
  }

  hasShelfBackdrop(darkMode: boolean): boolean {
    return this.shelfBackdrops.some((item: ThemePackageShelfBackdrop): boolean => !!(darkMode ? item.dark : item.light));
  }

  /** 包里没有通用首页背景时接着用哪套内置主题的；没记或包里有通用那张时为空串。 */
  homeBackdropFallback(darkMode: boolean): string {
    if (this.homeBackdrop(darkMode)) return '';
    return darkMode ? this.homeBackdropFallbackDark : this.homeBackdropFallbackLight;
  }

  ttsPanel(darkMode: boolean): InstalledThemePackTtsPanel | null {
    return (darkMode ? this.ttsDark : this.ttsLight) || this.ttsLight || this.ttsDark;
  }
}

/**
 * 进程内的已安装主题包表。冷启动时由 ThemePackStore 在读取主题设置之前填好；BuiltinThemeRegistry 和
 * ThemeAssetRegistry 遇到 pack: 开头的 ID 都到这里取。放在 theme 模块里，页面文件的静态字段不共享。
 */
export class ThemePackRegistry {
  static readonly STORAGE_REVISION: string = 'installedThemePacksRevision';
  private static readonly packs: Map<string, InstalledThemePack> = new Map<string, InstalledThemePack>();

  static isPackId(themeId: string): boolean {
    return isPackThemeId(themeId);
  }

  static themeIdFor(packageId: string): string {
    return packThemeId(packageId);
  }

  /** 认得 pack:<id> 和 pack:<id>:light 这类带后缀的素材键。 */
  /**
   * 气泡样式是主题包且包里有边框时给出正文要画的边框；内置样式的横幅边框不逐行画，返回 null。
   * pack:<id>:title 取包里的标题气泡。
   */
  static bubbleFrame(styleId: string, darkMode: boolean = false): ResolvedBubbleFrame | null {
    if (!ThemePackRegistry.isPackId(styleId)) return null;
    const pack = ThemePackRegistry.get(styleId);
    const bubble = pack ? pack.bubbleForStyle(styleId, darkMode) : null;
    if (!bubble || !bubble.frame) return null;
    const frame = new ResolvedBubbleFrame();
    frame.asset = bubble.frame;
    frame.aspect = bubble.frameAspect();
    frame.slice = bubbleFrameSliceOrDefault(bubble.frameSlice, frame.aspect);
    frame.round = bubble.frameRepeat === BubbleFrameRepeat.ROUND;
    frame.cut = bubble.frameBreak === BubbleFrameBreak.CUT;
    frame.tint = bubble.frameTint;
    frame.band = bubbleFrameBandOrDefault(bubble.frameBand);
    frame.shift = normalizeBubbleFrameShift(bubble.frameShift);
    frame.gapBefore = normalizeBubbleFrameGap(bubble.frameGapBefore);
    frame.gapAfter = normalizeBubbleFrameGap(bubble.frameGapAfter);
    return frame;
  }

  static get(themeId: string): InstalledThemePack | null {
    const packageId = packageIdOfThemeId(themeId);
    return packageId ? (ThemePackRegistry.packs.get(packageId) || null) : null;
  }

  static getByPackageId(packageId: string): InstalledThemePack | null {
    return ThemePackRegistry.packs.get(packageId) || null;
  }

  static has(themeId: string): boolean {
    return ThemePackRegistry.get(themeId) !== null;
  }

  static all(): InstalledThemePack[] {
    const result: InstalledThemePack[] = [];
    ThemePackRegistry.packs.forEach((pack: InstalledThemePack) => {
      result.push(pack);
    });
    return result;
  }

  static register(pack: InstalledThemePack): void {
    ThemePackRegistry.packs.set(pack.packageId, pack);
    ThemePackRegistry.bump();
  }

  static unregister(packageId: string): void {
    if (ThemePackRegistry.packs.delete(packageId)) ThemePackRegistry.bump();
  }

  static clear(): void {
    ThemePackRegistry.packs.clear();
    ThemePackRegistry.bump();
  }

  /**
   * 已安装主题包里某张图的显示区域。slot 是 ThemeImageSlots 之一，src 是素材的本机地址；没有区域时返回 null。
   * 首页背景两种模式可能用同一张图、各取各的区域，优先取 darkMode 对应的那条。
   */
  static imageCrop(slot: string, src: string, darkMode: boolean = false, shelfLayout: string = ''): ThemeImageCrop | null {
    if (!src) return null;
    let found: ThemeImageCrop | null = null;
    ThemePackRegistry.packs.forEach((pack: InstalledThemePack) => {
      if (found) return;
      // 书架页按布局取的背景：同一张图可以既是通用背景又是某个布局的专属图，先看这个布局自己记的区域。
      // 布局没有专属图时书架用书架通用（all）那张，再看它记的区域。
      if (slot === ThemeImageSlots.BACKDROP && shelfLayout) {
        for (const key of shelfLayout === SHELF_BACKDROP_ALL ? [shelfLayout] : [shelfLayout, SHELF_BACKDROP_ALL]) {
          const item = findShelfBackdrop(pack.shelfBackdrops, key);
          const own = item ? (darkMode ? item.darkCrop : item.lightCrop) : null;
          if (item && (darkMode ? item.dark : item.light) === src) {
            found = own && own.image === src ? own : null;
            return;
          }
        }
      }
      if (slot === ThemeImageSlots.COVER) {
        // 同一张图可以同时在浅色和深色两套封面里，各取各的区域。
        found = findImageCrop(darkMode ? pack.coverCropsDark : pack.coverCrops, src) ||
          findImageCrop(darkMode ? pack.coverCrops : pack.coverCropsDark, src);
      } else if (slot === ThemeImageSlots.FOLDER) {
        const first = darkMode ? pack.shelfFolderCropDark : pack.shelfFolderCrop;
        const second = darkMode ? pack.shelfFolderCrop : pack.shelfFolderCropDark;
        if (first && first.image === src) found = first;
        else if (second && second.image === src) found = second;
      } else if (slot === ThemeImageSlots.BACKDROP) {
        const first = darkMode ? pack.homeBackdropDarkCrop : pack.homeBackdropLightCrop;
        const second = darkMode ? pack.homeBackdropLightCrop : pack.homeBackdropDarkCrop;
        if (first && first.image === src) found = first;
        else if (second && second.image === src) found = second;
      }
    });
    return found;
  }

  private static resolveCrop(crop: ThemeImageCrop | null, uri: (value: string) => string): ThemeImageCrop | null {
    if (!crop) return null;
    const image = uri(crop.image);
    if (!image) return null;
    const resolved = new ThemeImageCrop();
    resolved.image = image;
    resolved.x = crop.x;
    resolved.y = crop.y;
    resolved.width = crop.width;
    resolved.height = crop.height;
    resolved.imageWidth = crop.imageWidth;
    resolved.imageHeight = crop.imageHeight;
    return resolved;
  }

  private static bump(): void {
    AppStorage.setOrCreate(ThemePackRegistry.STORAGE_REVISION,
      (AppStorage.get<number>(ThemePackRegistry.STORAGE_REVISION) || 0) + 1);
  }

  /** 把一套导航图标里的插件页签图标换成本机地址，按 navigationPluginSlot 放进 target。 */
  private static collectPluginIcons(navigation: ThemePackageNavigation, target: Map<string, string>,
    uri: (value: string) => string): void {
    for (const key of navigationPluginKeys(navigation)) {
      const normal = uri(navigationPluginIcon(navigation, key, false));
      const selected = uri(navigationPluginIcon(navigation, key, true));
      if (normal) target.set(navigationPluginSlot(key, false), normal);
      if (selected) target.set(navigationPluginSlot(key, true), selected);
    }
  }

  /**
   * 由落盘记录和基底主题拼出可用的主题包。resolveUri 把包内相对路径换成本机 file:// URI。
   * 部件缺省时沿用基底主题的令牌，这样只带配色的包也能完整显示。
   */
  static build(record: ThemePackRecord, base: ThemePack, resolveUri: (relativePath: string) => string):
    InstalledThemePack {
    const parts = record.parts;
    const themeId = packThemeId(record.packageId);
    const uri = (value: string): string => value ? resolveUri(value) : '';
    const installed = new InstalledThemePack();
    installed.packageId = record.packageId;
    installed.themeId = themeId;
    installed.name = record.name;
    installed.author = record.author;
    installed.version = record.version;
    installed.description = record.description;
    installed.baseTheme = record.baseTheme;
    installed.credits = record.credits;
    installed.record = record;

    const pack = base;
    pack.id = themeId;
    pack.name = record.name;
    pack.description = record.description || (record.author ? `${record.author} 制作的主题包` : '导入的主题包');

    ThemePackRegistry.applyVariant(pack.light, parts.light, installed.readerLight, record.packageId, false, uri);
    ThemePackRegistry.applyVariant(pack.dark, parts.dark, installed.readerDark, record.packageId, true, uri);
    ThemePackRegistry.applyCommentBubble(pack.light, parts, false, uri);
    ThemePackRegistry.applyCommentBubble(pack.dark, parts, true, uri);
    ThemePackRegistry.applyChapterHead(pack.light, parts, false, uri);
    ThemePackRegistry.applyChapterHead(pack.dark, parts, true, uri);

    if (parts.ttsPanelLight) {
      installed.ttsLight = new InstalledThemePackTtsPanel();
      installed.ttsLight.artwork = uri(parts.ttsPanelLight.artwork);
      installed.ttsLight.skyColor = parts.ttsPanelLight.skyColor;
      installed.ttsLight.surfaceColor = parts.ttsPanelLight.surfaceColor;
      installed.ttsLight.glowColor = parts.ttsPanelLight.glowColor;
    }
    if (parts.ttsPanelDark) {
      installed.ttsDark = new InstalledThemePackTtsPanel();
      installed.ttsDark.artwork = uri(parts.ttsPanelDark.artwork);
      installed.ttsDark.skyColor = parts.ttsPanelDark.skyColor;
      installed.ttsDark.surfaceColor = parts.ttsPanelDark.surfaceColor;
      installed.ttsDark.glowColor = parts.ttsPanelDark.glowColor;
    }
    if (parts.navigation) {
      installed.navBookshelf = uri(parts.navigation.bookshelf);
      installed.navExplore = uri(parts.navigation.explore);
      installed.navMine = uri(parts.navigation.mine);
      installed.navBookshelfSelected = uri(parts.navigation.bookshelfSelected || '');
      installed.navExploreSelected = uri(parts.navigation.exploreSelected || '');
      installed.navMineSelected = uri(parts.navigation.mineSelected || '');
      installed.navListen = uri(parts.navigation.listen || '');
      installed.navFootprint = uri(parts.navigation.footprint || '');
      installed.navListenSelected = uri(parts.navigation.listenSelected || '');
      installed.navFootprintSelected = uri(parts.navigation.footprintSelected || '');
      // 本机旧版记录里没有轻应用和插件页签的图标。
      installed.navHub = uri(parts.navigation.hub || '');
      installed.navHubSelected = uri(parts.navigation.hubSelected || '');
      ThemePackRegistry.collectPluginIcons(parts.navigation, installed.navPlugins, uri);
      installed.navHideLabels = parts.navigation.labels === 'hidden';
      // 本机旧版记录里没有深色图标。
      const navigationDark = parts.navigationDark ? parts.navigationDark as Object as Record<string, string> : null;
      if (navigationDark) {
        for (const key of NAVIGATION_ICON_KEYS) {
          const resolved = uri(navigationDark[key] || '');
          if (resolved) installed.navDark.set(key, resolved);
        }
      }
      if (parts.navigationDark) {
        ThemePackRegistry.collectPluginIcons(parts.navigationDark, installed.navPluginsDark, uri);
      }
      installed.navFallbackIconPackId = record.navFallbackIconPackId || pack.navigation.iconPackId;
      if (installed.hasAnyNavigation()) pack.navigation.iconPackId = themeId;
    }
    if (parts.book) {
      for (const cover of parts.book.covers) {
        const resolved = uri(cover);
        if (resolved) installed.covers.push(resolved);
      }
      installed.shelfFrame = uri(parts.book.shelfFrame);
      installed.shelfFrameDark = uri(parts.book.shelfFrameDark || '');
      installed.shelfFolder = uri(parts.book.shelfFolder);
      for (const cover of parts.book.covers) {
        const crop = ThemePackRegistry.resolveCrop(findImageCrop(parts.book.coverCrops, cover), uri);
        if (crop) installed.coverCrops.push(crop);
      }
      // 本机旧版记录里没有深色封面字段。
      for (const cover of parts.book.coversDark || []) {
        const resolved = uri(cover);
        if (resolved) installed.coversDark.push(resolved);
        const crop = ThemePackRegistry.resolveCrop(findImageCrop(parts.book.coverCropsDark, cover), uri);
        if (crop) installed.coverCropsDark.push(crop);
      }
      installed.shelfFolderCrop = parts.book.shelfFolderCrop && parts.book.shelfFolderCrop.image === parts.book.shelfFolder ?
        ThemePackRegistry.resolveCrop(parts.book.shelfFolderCrop, uri) : null;
      // 本机旧版记录里没有深色文件夹插画字段。
      installed.shelfFolderDark = uri(parts.book.shelfFolderDark || '');
      const folderCropDark = parts.book.shelfFolderCropDark;
      installed.shelfFolderCropDark = folderCropDark && folderCropDark.image === parts.book.shelfFolderDark ?
        ThemePackRegistry.resolveCrop(folderCropDark, uri) : null;
      installed.shelfFrameOffLight = bookShelfFrameOff(parts.book, false);
      installed.shelfFrameOffDark = bookShelfFrameOff(parts.book, true);
      installed.shelfFolderOffLight = bookFolderOff(parts.book, false);
      installed.shelfFolderOffDark = bookFolderOff(parts.book, true);
      if (pack.book.shelfFrameAssetId !== themeId) installed.shelfFrameFallbackId = pack.book.shelfFrameAssetId;
      if (pack.book.shelfFolderAssetId !== themeId) installed.shelfFolderFallbackId = pack.book.shelfFolderAssetId;
      if (installed.coversFor(false).length > 0) pack.book.coverAssetId = themeId;
      if (installed.shelfFrame || installed.shelfFrameDark || installed.shelfFrameOffLight ||
        installed.shelfFrameOffDark) {
        pack.book.shelfFrameAssetId = themeId;
      }
      if (installed.shelfFolder || installed.shelfFolderDark || installed.shelfFolderOffLight ||
        installed.shelfFolderOffDark) {
        pack.book.shelfFolderAssetId = themeId;
      }
    }
    if (parts.startupLight) {
      installed.startupLight = new InstalledThemePackStartup();
      installed.startupLight.image = uri(parts.startupLight.image);
      installed.startupLight.title = parts.startupLight.title;
      installed.startupLight.subtitle = parts.startupLight.subtitle;
    }
    if (parts.startupDark) {
      installed.startupDark = new InstalledThemePackStartup();
      installed.startupDark.image = uri(parts.startupDark.image);
      installed.startupDark.title = parts.startupDark.title;
      installed.startupDark.subtitle = parts.startupDark.subtitle;
    }
    if (installed.startupLight || installed.startupDark) pack.startup.styleId = themeId;
    // 本机旧版记录里没有深色气泡和拉伸设置字段，bubbleFor 都按缺省补齐。
    installed.bubbleLight = ThemePackRegistry.resolveBubble(bubbleFor(parts, false), uri);
    installed.bubbleDark = ThemePackRegistry.resolveBubble(bubbleFor(parts, true), uri);
    installed.titleBubbleLight = ThemePackRegistry.resolveBubble(titleBubbleFor(parts, false), uri);
    installed.titleBubbleDark = ThemePackRegistry.resolveBubble(titleBubbleFor(parts, true), uri);
    // 包里有标题气泡、标题强调又没指定样式时用它。
    if (installed.hasTitleBubble()) {
      for (const variant of [pack.light, pack.dark]) {
        if (!variant.regexEmphasis.title.bubbleStyle) variant.regexEmphasis.title.bubbleStyle = packTitleBubbleStyleId(themeId);
      }
    }
    if (installed.hasBubble()) {
      pack.light.regexEmphasis.bubbleStyle = themeId;
      pack.dark.regexEmphasis.bubbleStyle = themeId;
    }
    // 本机旧版记录里没有这两个字段。
    installed.homeBackdropLight = uri(parts.homeBackdropLight || '');
    installed.homeBackdropDark = uri(parts.homeBackdropDark || '');
    const lightCrop = parts.homeBackdropLightCrop || null;
    const darkCrop = parts.homeBackdropDarkCrop || null;
    installed.homeBackdropLightCrop = lightCrop && lightCrop.image === parts.homeBackdropLight ?
      ThemePackRegistry.resolveCrop(lightCrop, uri) : null;
    installed.homeBackdropDarkCrop = darkCrop && darkCrop.image === parts.homeBackdropDark ?
      ThemePackRegistry.resolveCrop(darkCrop, uri) : null;
    // 本机旧版记录里没有按布局的背景。
    for (const item of parts.shelfBackdrops || []) {
      const resolved = new ThemePackageShelfBackdrop();
      resolved.layout = item.layout;
      resolved.light = uri(item.light || '');
      resolved.dark = uri(item.dark || '');
      resolved.lightCrop = item.lightCrop && item.lightCrop.image === item.light ?
        ThemePackRegistry.resolveCrop(item.lightCrop, uri) : null;
      resolved.darkCrop = item.darkCrop && item.darkCrop.image === item.dark ?
        ThemePackRegistry.resolveCrop(item.darkCrop, uri) : null;
      if (resolved.light || resolved.dark) installed.shelfBackdrops.push(resolved);
    }
    installed.shelfBackdropDisplay = normalizeShelfBackdropDisplay(parts.shelfBackdropDisplay);
    installed.shelfBackdropFill = normalizeBackdropFillPair(parts.shelfBackdropFill);
    installed.homeBackdropFill = normalizeBackdropFillPair(parts.homeBackdropFill);
    // 本机旧版记录里没有书柜摆件。
    for (const item of parts.shelfOrnaments || []) {
      const resolved = new ThemePackageShelfOrnament();
      resolved.id = item.id;
      resolved.name = item.name || '';
      resolved.image = uri(item.image || '');
      resolved.imageDark = uri(item.imageDark || '');
      resolved.height = item.height;
      resolved.effect = item.effect;
      resolved.dimInDark = item.dimInDark !== false;
      if (resolved.id && resolved.image) installed.shelfOrnaments.push(resolved);
    }
    // 本机旧版记录里没有进度条。
    const bar = normalizeProgressBar(parts.progressBar);
    if (bar) {
      bar.thumbImage = uri(bar.thumbImage);
      bar.thumbImageDark = uri(bar.thumbImageDark);
      bar.trackFill = uri(bar.trackFill);
      bar.trackFillDark = uri(bar.trackFillDark);
      bar.trackRest = uri(bar.trackRest);
      bar.trackRestDark = uri(bar.trackRestDark);
      bar.trackStart = uri(bar.trackStart);
      bar.trackStartDark = uri(bar.trackStartDark);
      bar.trackEnd = uri(bar.trackEnd);
      bar.trackEndDark = uri(bar.trackEndDark);
    }
    installed.progressBar = bar;
    installed.homeBackdropFallbackLight = record.homeBackdropFallbackLight || '';
    installed.homeBackdropFallbackDark = record.homeBackdropFallbackDark || '';
    installed.logo = uri(parts.logo);
    installed.preview = uri(parts.preview);
    installed.appFont = uri(parts.appFont);
    if (parts.appFontFamily) pack.typography.appFontFamily = parts.appFontFamily;
    if (parts.radius) {
      const radius = parts.radius;
      if (radius['small'] !== undefined) pack.radius.small = radius['small'];
      if (radius['medium'] !== undefined) pack.radius.medium = radius['medium'];
      if (radius['large'] !== undefined) pack.radius.large = radius['large'];
      if (radius['card'] !== undefined) pack.radius.card = radius['card'];
      if (radius['button'] !== undefined) pack.radius.button = radius['button'];
      if (radius['bubble'] !== undefined) pack.radius.bubble = radius['bubble'];
    }
    installed.pack = pack;
    return installed;
  }

  private static resolveBubble(source: ThemePackageBubble | null,
    uri: (value: string) => string): InstalledThemePackBubble {
    const bubble = new InstalledThemePackBubble();
    if (!source) return bubble;
    bubble.cap = uri(source.cap || '');
    bubble.frame = uri(source.frame || '');
    if (bubble.frame) {
      bubble.frameSlice = source.frameSlice || null;
      bubble.frameRepeat = source.frameRepeat || '';
      bubble.frameBreak = source.frameBreak || '';
      bubble.frameTint = source.frameTint === true;
      bubble.frameBand = source.frameBand || 0;
      bubble.frameShift = source.frameShift || 0;
      bubble.frameGapBefore = source.frameGapBefore || 0;
      bubble.frameGapAfter = source.frameGapAfter || 0;
    }
    return bubble;
  }

  private static applyVariant(variant: ThemeVariant, source: ThemePackageVariantParts | null,
    reader: InstalledThemePackReader, packageId: string, darkMode: boolean,
    uri: (value: string) => string): void {
    if (!source) return;
    const colors = source.colors;
    if (colors) {
      if (colors.pageColor) variant.colors.pageColor = colors.pageColor;
      if (colors.cardColor) variant.colors.cardColor = colors.cardColor;
      if (colors.inputColor) variant.colors.inputColor = colors.inputColor;
      if (colors.primaryTextColor) variant.colors.primaryTextColor = colors.primaryTextColor;
      if (colors.subTextColor) variant.colors.subTextColor = colors.subTextColor;
      if (colors.dividerColor) variant.colors.dividerColor = colors.dividerColor;
      if (colors.accentColor) variant.colors.accentColor = colors.accentColor;
      if (colors.buttonColor) variant.colors.buttonColor = colors.buttonColor;
      if (colors.dangerColor) variant.colors.dangerColor = colors.dangerColor;
    }
    const readerParts = source.reader;
    if (readerParts) {
      if (readerParts.backgroundColor) variant.reader.backgroundColor = readerParts.backgroundColor;
      if (readerParts.textColor) variant.reader.textColor = readerParts.textColor;
      if (readerParts.subTextColor) variant.reader.subTextColor = readerParts.subTextColor;
      if (readerParts.contentTone) variant.reader.contentTone = readerParts.contentTone;
      const mode = readerParts.backgroundMode || '';
      reader.mode = mode;
      reader.leading = uri(readerParts.leading || '');
      reader.trailing = uri(readerParts.trailing || '');
      reader.image = uri(readerParts.image || '');
      reader.imageFit = readerParts.imageFit || 'cover';
      reader.leadingScale = normalizeOrnamentScale(readerParts.leadingScale);
      reader.trailingScale = normalizeOrnamentScale(readerParts.trailingScale);
      reader.leadingInset = normalizeOrnamentInset(readerParts.leadingInset);
      reader.trailingInset = normalizeOrnamentInset(readerParts.trailingInset);
      if (mode === 'none') {
        variant.reader.backgroundAssetId = '';
      } else if (mode === 'ornaments' || mode === 'image') {
        variant.reader.backgroundAssetId = packReaderBackgroundId(packageId, darkMode);
        variant.reader.backgroundImageFit = reader.imageFit;
      }
    }
    const emphasis = source.emphasis;
    if (emphasis) {
      if (emphasis.mode) variant.regexEmphasis.emphasisMode = emphasis.mode;
      if (emphasis.bubbleStyle) variant.regexEmphasis.bubbleStyle = emphasis.bubbleStyle;
      if (emphasis.color) variant.regexEmphasis.emphasisColor = emphasis.color;
      if (emphasis.textColor) variant.regexEmphasis.emphasisTextColor = emphasis.textColor;
    }
    // 包写了标题强调就整组换成包的（没写的字段为空，不沿用基底主题）；本机旧记录里没有。
    const title = source.titleEmphasis;
    if (title) {
      variant.regexEmphasis.title.mode = title.mode || '';
      variant.regexEmphasis.title.bubbleStyle = title.bubbleStyle || '';
      variant.regexEmphasis.title.color = title.color || '';
      variant.regexEmphasis.title.textColor = title.textColor || '';
    }
  }

  /**
   * 段评设置按模式取（气泡图、角标图只给了一种模式时两种都用，见 commentBubbleFor），素材换成本机 URI。
   * 本机旧版记录里没有这一节，这时沿用基底主题的。
   */
  private static applyCommentBubble(variant: ThemeVariant, parts: ThemePackageParts, darkMode: boolean,
    uri: (value: string) => string): void {
    const comment = commentBubbleFor(parts, darkMode);
    if (!comment) return;
    if (comment.image && comment.image !== COMMENT_IMAGE_NONE) comment.image = uri(comment.image);
    comment.ornamentImage = uri(comment.ornamentImage);
    variant.regexEmphasis.commentBubble = normalizeCommentBubble(comment);
  }

  /** 章首装饰按模式取（饰图只给了一种模式时两种都用，见 chapterHeadFor），素材换成本机 URI。 */
  private static applyChapterHead(variant: ThemeVariant, parts: ThemePackageParts, darkMode: boolean,
    uri: (value: string) => string): void {
    const head = chapterHeadFor(parts, darkMode);
    if (!head) return;
    head.image = uri(head.image);
    head.dropCapImage = uri(head.dropCapImage);
    variant.regexEmphasis.chapterHead = head;
  }
}
