import { ThemePackRegistry } from './ThemePackRegistry';
import { ThemeRuntime } from './ThemeRuntime';
import {
  normalizeProgressBar,
  PROGRESS_IMAGE_SLOTS,
  progressBarImage,
  progressBarLayersStretch,
  progressBarStretch,
  setProgressBarImage,
  ThemePackageProgressBar,
  ThemePackageTrackStretch
} from './share/ThemePackageFormat';
import { ImageFileSize } from '../utils/ImageFileSize';
import { BuiltinProgressBars } from './BuiltinProgressBars';

/**
 * 一种模式下实际用的进度条样子：深色没另给的已沿用浅色，图都带上了按高度算好的宽度。
 * 图是主题包的本机文件地址，或内置主题的 $r 资源；没有图时是空串，用 has* 判断。
 */
export class ProgressBarLook {
  thickness: number = 0;
  rest: string = '';
  fill: string = '';
  fillEnd: string = '';
  thumbShape: string = '';
  thumbBorder: string = '';
  thumbImage: ResourceStr = '';
  thumbWidth: number = 0;
  thumbHeight: number = 0;
  lift: boolean = true;
  trackFill: ResourceStr = '';
  trackFillWidth: number = 0;
  trackRest: ResourceStr = '';
  trackRestWidth: number = 0;
  // 有值时那张图整条拉长，没有就按 …Width 左右重复。
  trackFillStretch: ThemePackageTrackStretch | null = null;
  trackRestStretch: ThemePackageTrackStretch | null = null;
  // 单轨道：两张图一样大、上下叠着；trackUnder 时滑块左边也垫着未读那张，trackRestFaded 表示未读那张是已读图褪色来的。
  trackLayers: boolean = false;
  trackUnder: boolean = false;
  trackRestFaded: boolean = false;
  trackHeight: number = 16;
  trackStart: ResourceStr = '';
  trackStartWidth: number = 0;
  trackEnd: ResourceStr = '';
  trackEndWidth: number = 0;
  // 拼进滑块样式缓存的键，同一份样子不重复套属性。
  key: string = '';

  hasThumbImage: boolean = false;
  hasTrackFill: boolean = false;
  hasTrackRest: boolean = false;
  hasTrackStart: boolean = false;
  hasTrackEnd: boolean = false;

  hasTrackImage(): boolean {
    return this.hasTrackFill || this.hasTrackRest;
  }
}

/** 进度条原来的样子：主题没给的那一项照这里画，和没有主题进度条时一模一样。 */
export class ProgressSliderDefaults {
  // 0 表示不设，用系统默认。
  thickness: number = 0;
  trackColor: ResourceColor = '#1A000000';
  selectedColor: ResourceColor = '#007DFF';
  // 空串表示不设。
  blockColor: string = '';
  blockBorderColor: string = '';
  blockBorderWidth: number = 0;
  // 0 表示系统默认大小（OutSet 18vp）。
  blockSize: number = 0;
  // 轨道粗细和未读色固定用这里的（视频叠在画面上，轨道要和画面分得开）。
  fixedTrack: boolean = false;
}

/** 滑块默认大小（SliderStyle.OutSet），算形状滑块和“拿起”放大时用。 */
const SYSTEM_BLOCK_SIZE: number = 18;
/** 轨道图可以是一整条，允许比滑块、两端饰物宽得多。 */
const TRACK_MAX_ASPECT: number = 60;
/** 按住拖动时放大的倍数。 */
const LIFT_SCALE: number = 1.2;

/**
 * 系统 Slider 的主题样式：颜色、粗细、滑块形状或滑块图都在这里套，手势、点按跳转、无障碍仍是系统的。
 * tier 是这个位置能用到几层：1 只用颜色与形状（书架那种细条另走 lineFill）、2 再加滑块图、3 再加轨道图
 * （轨道图由宿主在滑块底下画，见 ProgressTrackImages，这里只把系统轨道设成透明）。
 */
export class ProgressSliderModifier implements AttributeModifier<SliderAttribute> {
  look: ProgressBarLook | null = null;
  defaults: ProgressSliderDefaults = new ProgressSliderDefaults();
  tier: number = 2;

  applyNormalAttribute(instance: SliderAttribute): void {
    this.apply(instance, false);
  }

  applyPressedAttribute(instance: SliderAttribute): void {
    this.apply(instance, true);
  }

  private apply(instance: SliderAttribute, pressed: boolean): void {
    const look = this.look;
    const d = this.defaults;
    const thickness = look && look.thickness > 0 && !d.fixedTrack ? look.thickness : d.thickness;
    if (thickness > 0) instance.trackThickness(thickness);
    if (this.tier >= 3 && look && look.hasTrackImage()) {
      instance.trackColor(Color.Transparent);
      instance.selectedColor(Color.Transparent);
    } else {
      instance.trackColor(look && look.rest && !d.fixedTrack ? look.rest : d.trackColor);
      if (look && look.fill) {
        instance.selectedColor(look.fillEnd ? ThemeProgressBar.gradient(look.fill, look.fillEnd) : look.fill);
      } else {
        instance.selectedColor(d.selectedColor);
      }
    }
    const scale = pressed && look && look.lift ? LIFT_SCALE : 1;
    if (this.tier >= 2 && look && look.hasThumbImage) {
      instance.blockStyle({ type: SliderBlockType.IMAGE, image: look.thumbImage });
      instance.blockSize({ width: look.thumbWidth * scale, height: look.thumbHeight * scale });
      return;
    }
    const size = (d.blockSize > 0 ? d.blockSize : SYSTEM_BLOCK_SIZE) * scale;
    const border = look && look.thumbBorder ? look.thumbBorder : d.blockBorderColor;
    const borderWidth = look && look.thumbBorder ? Math.max(2, d.blockBorderWidth) : d.blockBorderWidth;
    const shape = look ? look.thumbShape : '';
    if (shape === 'capsule' || shape === 'diamond' || shape === 'square') {
      const width = shape === 'capsule' ? size * 1.5 : size;
      instance.blockStyle({ type: SliderBlockType.SHAPE, shape: ThemeProgressBar.shapePath(shape, width, size) });
      instance.blockSize({ width: width, height: size });
      instance.blockColor(d.blockColor || '#FFFFFF');
      instance.blockBorderColor(border || (look ? (look.fillEnd || look.fill) : '') || d.selectedColor);
      instance.blockBorderWidth(Math.max(2, borderWidth));
      return;
    }
    instance.blockStyle({ type: SliderBlockType.DEFAULT });
    // 宽高给 0 时系统用默认大小；从滑块图换回圆形时靠它复原。
    instance.blockSize(d.blockSize > 0 || scale !== 1 ? { width: size, height: size } : { width: 0, height: 0 });
    if (d.blockColor) instance.blockColor(d.blockColor);
    if (border) instance.blockBorderColor(border);
    if (borderWidth > 0) instance.blockBorderWidth(borderWidth);
  }
}

class CachedLook {
  source: ThemePackageProgressBar | null = null;
  look: ProgressBarLook | null = null;
}

/** 当前主题的进度条：主题包的 progressBar，或内置主题自带的（自定义方案按这一模式的“书籍素材”来源）。 */
export class ThemeProgressBar {
  private static looks: Map<string, CachedLook> = new Map<string, CachedLook>();
  private static modifiers: Map<string, ProgressSliderModifier> = new Map<string, ProgressSliderModifier>();

  /** 当前主题这一模式的进度条；主题没给时为 null，调用处照原样画。 */
  static look(dark: boolean): ProgressBarLook | null {
    return ThemeProgressBar.lookOf(ThemeRuntime.progressBarThemeId(dark), dark);
  }

  /** 指定主题的进度条（主题详情、方案编辑器的预览用，不看当前主题）。 */
  static lookOf(themeId: string, dark: boolean): ProgressBarLook | null {
    if (!themeId) return null;
    let source: ThemePackageProgressBar | null = null;
    if (ThemePackRegistry.isPackId(themeId)) {
      const pack = ThemePackRegistry.get(themeId);
      source = pack ? pack.progressBar : null;
    } else {
      source = BuiltinProgressBars.of(themeId);
    }
    if (!source) return null;
    const cacheKey = `${themeId}|${dark ? 1 : 0}`;
    const cached = ThemeProgressBar.looks.get(cacheKey);
    if (cached && cached.source === source) return cached.look;
    const entry = new CachedLook();
    entry.source = source;
    entry.look = ThemeProgressBar.resolve(source, dark, cacheKey);
    ThemeProgressBar.looks.set(cacheKey, entry);
    return entry.look;
  }

  /**
   * 给系统 Slider 套的样式（.attributeModifier(...)）。同样的输入返回同一个对象，免得每次重绘都重套一遍；
   * revision 传调用处的 themeRevision（@StorageProp），换主题时才会在重绘里重新取。
   */
  static slider(tier: number, dark: boolean, defaults: ProgressSliderDefaults, revision: number): ProgressSliderModifier {
    return ThemeProgressBar.sliderOf(ThemeRuntime.progressBarThemeId(dark), tier, dark, defaults, revision);
  }

  /** 同 slider，但按指定主题的进度条画。 */
  static sliderOf(themeId: string, tier: number, dark: boolean, defaults: ProgressSliderDefaults,
    revision: number): ProgressSliderModifier {
    const look = ThemeProgressBar.lookOf(themeId, dark);
    const key = `${revision}|${tier}|${look ? look.key : ''}|${defaults.thickness}|${String(defaults.trackColor)}|` +
      `${String(defaults.selectedColor)}|${defaults.blockColor}|${defaults.blockBorderColor}|` +
      `${defaults.blockBorderWidth}|${defaults.blockSize}|${defaults.fixedTrack}`;
    const cached = ThemeProgressBar.modifiers.get(key);
    if (cached) return cached;
    if (ThemeProgressBar.modifiers.size > 48) ThemeProgressBar.modifiers.clear();
    const modifier = new ProgressSliderModifier();
    modifier.look = look;
    modifier.defaults = defaults;
    modifier.tier = tier;
    ThemeProgressBar.modifiers.set(key, modifier);
    return modifier;
  }

  /** 编辑器预览：用方案自己的进度条（图是包内路径，mapUri 换成本机地址），不看当前主题。 */
  static fromSource(source: ThemePackageProgressBar | null, dark: boolean,
    mapUri: (path: string) => string): ProgressBarLook | null {
    const copy = normalizeProgressBar(source);
    if (!copy) return null;
    for (const slot of PROGRESS_IMAGE_SLOTS) {
      for (const name of [slot, `${slot}Dark`]) {
        const path = progressBarImage(copy, name);
        setProgressBarImage(copy, name, path ? mapUri(path) : '');
      }
    }
    return ThemeProgressBar.resolve(copy, dark, `preview|${dark ? 1 : 0}`);
  }

  /** 按给定的样子套（编辑器预览用），不走缓存。 */
  static sliderFor(look: ProgressBarLook | null, tier: number, defaults: ProgressSliderDefaults): ProgressSliderModifier {
    const modifier = new ProgressSliderModifier();
    modifier.look = look;
    modifier.defaults = defaults;
    modifier.tier = tier;
    return modifier;
  }

  /** 细进度条（Progress）已读段的颜色：主题给了就用（两色时渐变），否则用调用处原来的颜色。 */
  static lineFill(dark: boolean, fallback: ResourceColor): ResourceColor | LinearGradient {
    return ThemeProgressBar.lineFillOf(ThemeRuntime.progressBarThemeId(dark), dark, fallback);
  }

  /** 同 lineFill，但按指定主题的进度条取色。 */
  static lineFillOf(themeId: string, dark: boolean, fallback: ResourceColor): ResourceColor | LinearGradient {
    const look = ThemeProgressBar.lookOf(themeId, dark);
    if (!look || !look.fill) return fallback;
    return look.fillEnd ? ThemeProgressBar.gradient(look.fill, look.fillEnd) : look.fill;
  }

  /** 细进度条未读段的颜色。 */
  static lineRest(dark: boolean, fallback: ResourceColor): ResourceColor {
    return ThemeProgressBar.lineRestOf(ThemeRuntime.progressBarThemeId(dark), dark, fallback);
  }

  /** 同 lineRest，但按指定主题的进度条取色。 */
  static lineRestOf(themeId: string, dark: boolean, fallback: ResourceColor): ResourceColor {
    const look = ThemeProgressBar.lookOf(themeId, dark);
    return look && look.rest ? look.rest : fallback;
  }

  static gradient(start: string, end: string): LinearGradient {
    return new LinearGradient([{ color: start, offset: 0 }, { color: end, offset: 1 }]);
  }

  /** 形状滑块的轮廓，坐标按 px（Path 的 commands 用 px）。 */
  static shapePath(shape: string, widthVp: number, heightVp: number): PathAttribute {
    const w = vp2px(widthVp);
    const h = vp2px(heightVp);
    let commands = '';
    if (shape === 'diamond') {
      commands = `M${w / 2} 0 L${w} ${h / 2} L${w / 2} ${h} L0 ${h / 2} Z`;
    } else if (shape === 'capsule') {
      const r = h / 2;
      commands = `M${r} 0 L${w - r} 0 A${r} ${r} 0 0 1 ${w - r} ${h} L${r} ${h} A${r} ${r} 0 0 1 ${r} 0 Z`;
    } else {
      const r = h * 0.22;
      commands = `M${r} 0 L${w - r} 0 Q${w} 0 ${w} ${r} L${w} ${h - r} Q${w} ${h} ${w - r} ${h} ` +
        `L${r} ${h} Q0 ${h} 0 ${h - r} L0 ${r} Q0 0 ${r} 0 Z`;
    }
    return new Path({ width: widthVp, height: heightVp, commands: commands });
  }

  private static resolve(source: ThemePackageProgressBar, dark: boolean, cacheKey: string): ProgressBarLook {
    const pick = (light: string, night: string): string => dark && night ? night : light;
    const look = new ProgressBarLook();
    look.thickness = source.thickness;
    look.rest = pick(source.rest, source.restDark);
    if (dark && source.fillDark) {
      look.fill = source.fillDark;
      look.fillEnd = source.fillEndDark;
    } else {
      look.fill = source.fill;
      look.fillEnd = source.fillEnd;
    }
    look.thumbShape = source.thumbShape;
    look.thumbBorder = pick(source.thumbBorder, source.thumbBorderDark);
    const thumb = pick(source.thumbImage, source.thumbImageDark);
    const fill = pick(source.trackFill, source.trackFillDark);
    const rest = pick(source.trackRest, source.trackRestDark);
    const start = pick(source.trackStart, source.trackStartDark);
    const end = pick(source.trackEnd, source.trackEndDark);
    look.thumbImage = ThemeProgressBar.image(thumb);
    look.hasThumbImage = !!thumb;
    look.thumbHeight = source.thumbSize;
    look.thumbWidth = thumb ? Math.round(source.thumbSize * ThemeProgressBar.aspectOf(thumb)) : 0;
    look.lift = source.thumbLift;
    look.trackHeight = source.trackHeight;
    look.trackFill = ThemeProgressBar.image(fill);
    look.hasTrackFill = !!fill;
    look.trackRest = ThemeProgressBar.image(rest);
    look.hasTrackRest = !!rest;
    look.trackStart = ThemeProgressBar.image(start);
    look.hasTrackStart = !!start;
    look.trackEnd = ThemeProgressBar.image(end);
    look.hasTrackEnd = !!end;
    const endHeight = ThemeProgressBar.endHeight(look);
    look.trackFillWidth = fill ? source.trackHeight * ThemeProgressBar.aspectOf(fill, TRACK_MAX_ASPECT) : 0;
    look.trackRestWidth = rest ? source.trackHeight * ThemeProgressBar.aspectOf(rest, TRACK_MAX_ASPECT) : 0;
    // 拉伸设置跟着图走：深色另给了图就用深色那份。
    look.trackFillStretch = progressBarStretch(source, dark && source.trackFillDark ? 'trackFillDark' : 'trackFill');
    look.trackRestStretch = progressBarStretch(source, dark && source.trackRestDark ? 'trackRestDark' : 'trackRest');
    if (source.trackLayers) {
      look.trackLayers = true;
      look.trackUnder = source.trackUnder;
      look.trackFillStretch = progressBarLayersStretch(source, dark);
      look.trackRestStretch = look.trackFillStretch;
      if (fill) look.trackRestWidth = look.trackFillWidth;
      if (fill && !rest) {
        look.trackRest = look.trackFill;
        look.hasTrackRest = true;
        look.trackRestFaded = true;
      }
    }
    look.trackStartWidth = start ? endHeight * ThemeProgressBar.aspectOf(start) : 0;
    look.trackEndWidth = end ? endHeight * ThemeProgressBar.aspectOf(end) : 0;
    look.key = `${cacheKey}|${look.thickness}|${look.rest}|${look.fill}|${look.fillEnd}|${look.thumbShape}|` +
      `${look.thumbBorder}|${thumb}|${look.thumbWidth}x${look.thumbHeight}|${look.lift}|${fill}|${rest}`;
    return look;
  }

  /** 轨道两端饰物的高度：比轨道图略高一点。 */
  static endHeight(look: ProgressBarLook): number {
    return Math.round(look.trackHeight * 1.25);
  }

  /** 引用换成能直接给组件的图：内置的 media: 引用换成资源，其余是本机文件地址原样用。 */
  private static image(ref: string): ResourceStr {
    if (!ref || !BuiltinProgressBars.isMedia(ref)) return ref;
    const resource = BuiltinProgressBars.resource(ref);
    return resource ? resource : '';
  }

  /** 图片宽高比；读不出来（素材坏了）按 1，夹在 0.25 和 max 之间免得撑出怪尺寸。 */
  private static aspectOf(uri: string, max: number = 8): number {
    const aspect = BuiltinProgressBars.isMedia(uri) ? BuiltinProgressBars.aspect(uri) : ImageFileSize.aspect(uri);
    if (!(aspect > 0)) return 1;
    return Math.max(0.25, Math.min(max, aspect));
  }
}
