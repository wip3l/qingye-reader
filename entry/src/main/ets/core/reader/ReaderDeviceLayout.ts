import { ReaderCommentBubbleSize } from './ReaderCommentBubbleSize';
import { ReaderFontWeight } from './ReaderFontWeight';
import { ReaderHorizontalMargin } from './ReaderHorizontalMargin';
import { ReaderInfoBarConfig, ReaderInfoItem, ReaderInfoProgressBar } from './ReaderInfoBarModel';
import { ReaderParagraphIndent } from './ReaderParagraphIndent';

/**
 * 一套排版里随设备保存的参数。翻页、点按区域、屏幕方向、眼动校准等只留在本机；
 * 强调规则与阅读背景本来就是全部设备共用（reader_settings），不放进来。
 */
export class ReaderLayoutValues {
  fontSize: number = 20;
  fontWeight: number = ReaderFontWeight.DEFAULT;
  letterSpacing: number = 0;
  textAlign: string = 'justify';
  lineHeight: number = 12;
  paragraphSpacing: number = 0;
  paragraphIndent: number = ReaderParagraphIndent.DEFAULT;
  marginLeft: number = 18;
  marginRight: number = 18;
  marginTop: number = 18;
  marginBottom: number = 18;
  commentBubbleSize: number = ReaderCommentBubbleSize.DEFAULT;
  extendToStatusBar: boolean = false;
  headerEnabled: boolean = false;
  footerEnabled: boolean = true;
  /** ReaderInfoBarConfig 的 JSON。 */
  infoBar: string = '';
  /** global 跟随全局字体、system 系统字体、custom 导入的字体。 */
  bodyFontMode: string = 'global';
  /** 导入字体的显示名。字体族名由本机文件路径算出，换台设备对不上，只能按名字找。 */
  bodyFontName: string = '';
  titleFontMode: string = 'global';
  titleFontName: string = '';
  titleFontSize: number = 22;
  titleFontWeight: number = 600;
  /** ReaderTitleStyleSettings 的 JSON；空串表示默认样式。 */
  titleStyle: string = '';
}

/** 排版跟随主题时，这台设备别的主题各自记下的排版。 */
export class ReaderLayoutTheme {
  id: string = '';
  layout: ReaderLayoutValues = new ReaderLayoutValues();
}

/** 一台设备存在云端的那份排版（同步类型 reader_layout，标识是同步设备号）。 */
export class ReaderDeviceLayout {
  v: number = 1;
  deviceName: string = '';
  deviceKind: string = 'unknown';
  /** 内容上次变化的时间，不是上传时间；内容没变就不能变，否则每次同步都会重传。 */
  updatedAt: number = 0;
  followsTheme: boolean = true;
  profileId: string = '';
  layout: ReaderLayoutValues = new ReaderLayoutValues();
  themes: ReaderLayoutTheme[] = [];
}

/** 拿别的设备的排版来用时可以分开勾选的三类。 */
export class ReaderLayoutGroups {
  text: boolean = true;
  margin: boolean = true;
  infoBar: boolean = true;

  static of(text: boolean, margin: boolean, infoBar: boolean): ReaderLayoutGroups {
    const groups = new ReaderLayoutGroups();
    groups.text = text;
    groups.margin = margin;
    groups.infoBar = infoBar;
    return groups;
  }
}

/** 换上以后会变的一项。 */
export class ReaderLayoutChange {
  label: string = '';
  before: string = '';
  after: string = '';
}

/** 设备屏幕的大致宽高（vp），只用来画缩略图。 */
export class ReaderLayoutScreen {
  width: number = 360;
  height: number = 780;
}

export class ReaderDeviceLayouts {
  static readonly ENTITY_TYPE: string = 'reader_layout';
  /** 服务端单项上限 64 KB，留出余量；超出时从后往前丢其他主题的排版，当前排版总会保留。 */
  static readonly MAX_BYTES: number = 56 * 1024;
  /** 按本机屏幕算，一行少于这么多字就提醒边距太宽。 */
  static readonly MIN_CHARS_PER_LINE: number = 12;

  static normalize(source: ReaderLayoutValues | null | undefined): ReaderLayoutValues {
    const result = new ReaderLayoutValues();
    if (!source || typeof source !== 'object') return result;
    result.fontSize = ReaderDeviceLayouts.integer(source.fontSize, 14, 50, result.fontSize);
    result.fontWeight = ReaderDeviceLayouts.integer(source.fontWeight, ReaderFontWeight.MIN, ReaderFontWeight.MAX,
      result.fontWeight);
    result.letterSpacing = ReaderDeviceLayouts.integer(source.letterSpacing, 0, 8, result.letterSpacing);
    result.textAlign = source.textAlign === 'start' || source.textAlign === 'end' ? source.textAlign : 'justify';
    result.lineHeight = ReaderDeviceLayouts.integer(source.lineHeight, 0, 52, result.lineHeight);
    result.paragraphSpacing = ReaderDeviceLayouts.integer(source.paragraphSpacing, 0, 32, result.paragraphSpacing);
    result.paragraphIndent = ReaderDeviceLayouts.integer(source.paragraphIndent, 0, 4, result.paragraphIndent);
    result.marginLeft = ReaderDeviceLayouts.integer(source.marginLeft, 0, 80, result.marginLeft);
    result.marginRight = ReaderDeviceLayouts.integer(source.marginRight, 0, 80, result.marginRight);
    result.marginTop = ReaderDeviceLayouts.integer(source.marginTop, 0, 360, result.marginTop);
    result.marginBottom = ReaderDeviceLayouts.integer(source.marginBottom, 0, 360, result.marginBottom);
    result.commentBubbleSize = ReaderDeviceLayouts.integer(source.commentBubbleSize, ReaderCommentBubbleSize.MIN,
      ReaderCommentBubbleSize.MAX, result.commentBubbleSize);
    result.extendToStatusBar = source.extendToStatusBar === true;
    result.headerEnabled = source.headerEnabled === true;
    result.footerEnabled = source.footerEnabled !== false;
    result.infoBar = ReaderDeviceLayouts.info(source.infoBar).serialize();
    result.bodyFontMode = ReaderDeviceLayouts.fontMode(source.bodyFontMode, source.bodyFontName);
    result.bodyFontName = result.bodyFontMode === 'custom' ? ReaderDeviceLayouts.text(source.bodyFontName, 120) : '';
    result.titleFontMode = ReaderDeviceLayouts.fontMode(source.titleFontMode, source.titleFontName);
    result.titleFontName = result.titleFontMode === 'custom' ? ReaderDeviceLayouts.text(source.titleFontName, 120) : '';
    result.titleFontSize = ReaderDeviceLayouts.integer(source.titleFontSize, 14, 50, result.titleFontSize);
    result.titleFontWeight = ReaderDeviceLayouts.integer(source.titleFontWeight, ReaderFontWeight.MIN,
      ReaderFontWeight.MAX, result.titleFontWeight);
    result.titleStyle = typeof source.titleStyle === 'string' ? source.titleStyle : '';
    return result;
  }

  /** 云端或本地存储里的一份；没有排版内容的返回 null。 */
  static parse(source: ReaderDeviceLayout | null | undefined): ReaderDeviceLayout | null {
    if (!source || typeof source !== 'object' || !source.layout || typeof source.layout !== 'object') return null;
    const result = new ReaderDeviceLayout();
    result.deviceName = ReaderDeviceLayouts.text(source.deviceName, 80);
    result.deviceKind = ReaderDeviceLayouts.text(source.deviceKind, 20) || 'unknown';
    result.updatedAt = Math.max(0, Math.floor(Number(source.updatedAt) || 0));
    result.followsTheme = source.followsTheme !== false;
    result.profileId = ReaderDeviceLayouts.text(source.profileId, 160);
    result.layout = ReaderDeviceLayouts.normalize(source.layout);
    const seen = new Set<string>();
    for (const theme of Array.isArray(source.themes) ? source.themes : []) {
      const id = theme ? ReaderDeviceLayouts.text(theme.id, 160) : '';
      if (!id || seen.has(id) || !theme.layout) continue;
      seen.add(id);
      const item = new ReaderLayoutTheme();
      item.id = id;
      item.layout = ReaderDeviceLayouts.normalize(theme.layout);
      result.themes.push(item);
    }
    return result;
  }

  /** 主题按标识排序，同样的内容总是得到同样的 JSON；超过上限时丢掉末尾的主题。 */
  static fit(layout: ReaderDeviceLayout, maxBytes: number = ReaderDeviceLayouts.MAX_BYTES): ReaderDeviceLayout {
    layout.themes.sort((left: ReaderLayoutTheme, right: ReaderLayoutTheme): number =>
      left.id < right.id ? -1 : (left.id > right.id ? 1 : 0));
    while (layout.themes.length > 0 && ReaderDeviceLayouts.byteLength(JSON.stringify(layout)) > maxBytes) {
      layout.themes.pop();
    }
    return layout;
  }

  /** 内容指纹，不含 updatedAt；用来判断排版有没有变、是不是已经存到云端。 */
  static contentKey(layout: ReaderDeviceLayout): string {
    const json = JSON.stringify([layout.v, layout.deviceName, layout.deviceKind, layout.followsTheme,
      layout.profileId, layout.layout, layout.themes]);
    let high = 0xdeadbeef;
    let low = 0x41c6ce57;
    for (let index = 0; index < json.length; index++) {
      const code = json.charCodeAt(index);
      high = Math.imul(high ^ code, 2654435761);
      low = Math.imul(low ^ code, 1597334677);
    }
    return `${json.length.toString(36)}-${(high >>> 0).toString(36)}-${(low >>> 0).toString(36)}`;
  }

  static same(left: ReaderLayoutValues, right: ReaderLayoutValues): boolean {
    return JSON.stringify(ReaderDeviceLayouts.normalize(left)) === JSON.stringify(ReaderDeviceLayouts.normalize(right));
  }

  /**
   * 把勾选的几类换到本机排版上，没勾的保持本机的值。
   * 本机没有的导入字体换不了，保持本机原来的字体；availableFonts 是本机字体的显示名。
   */
  static merge(current: ReaderLayoutValues, source: ReaderLayoutValues, groups: ReaderLayoutGroups,
    availableFonts: string[]): ReaderLayoutValues {
    const result = ReaderDeviceLayouts.normalize(current);
    const from = ReaderDeviceLayouts.normalize(source);
    if (groups.text) {
      result.fontSize = from.fontSize;
      result.fontWeight = from.fontWeight;
      result.letterSpacing = from.letterSpacing;
      result.textAlign = from.textAlign;
      result.lineHeight = from.lineHeight;
      result.paragraphSpacing = from.paragraphSpacing;
      result.paragraphIndent = from.paragraphIndent;
      result.commentBubbleSize = from.commentBubbleSize;
      if (from.bodyFontMode !== 'custom' || ReaderDeviceLayouts.findFont(from.bodyFontName, availableFonts) >= 0) {
        result.bodyFontMode = from.bodyFontMode;
        result.bodyFontName = from.bodyFontName;
      }
      if (from.titleFontMode !== 'custom' || ReaderDeviceLayouts.findFont(from.titleFontName, availableFonts) >= 0) {
        result.titleFontMode = from.titleFontMode;
        result.titleFontName = from.titleFontName;
      }
      result.titleFontSize = from.titleFontSize;
      result.titleFontWeight = from.titleFontWeight;
      result.titleStyle = from.titleStyle;
    }
    if (groups.margin) {
      result.marginLeft = from.marginLeft;
      result.marginRight = from.marginRight;
      result.marginTop = from.marginTop;
      result.marginBottom = from.marginBottom;
      result.extendToStatusBar = from.extendToStatusBar;
    }
    if (groups.infoBar) {
      result.headerEnabled = from.headerEnabled;
      result.footerEnabled = from.footerEnabled;
      result.infoBar = from.infoBar;
    }
    return result;
  }

  /** 对方用了、本机没有的导入字体名。 */
  static missingFonts(source: ReaderLayoutValues, availableFonts: string[]): string[] {
    const missing: string[] = [];
    const consider = (mode: string, name: string): void => {
      if (mode !== 'custom' || !name || missing.indexOf(name) >= 0) return;
      if (ReaderDeviceLayouts.findFont(name, availableFonts) < 0) missing.push(name);
    };
    consider(source.bodyFontMode, source.bodyFontName);
    consider(source.titleFontMode, source.titleFontName);
    return missing;
  }

  /** 按显示名找本机字体：不计大小写与文件扩展名。 */
  static findFont(name: string, availableFonts: string[]): number {
    const wanted = ReaderDeviceLayouts.fontKey(name);
    if (!wanted) return -1;
    return availableFonts.findIndex((item: string): boolean => ReaderDeviceLayouts.fontKey(item) === wanted);
  }

  private static fontKey(name: string): string {
    return (name || '').trim().toLowerCase().replace(/\.(ttf|otf|ttc)$/, '');
  }

  /** 列出换上以后会变的项，用词与排版面板一致。 */
  static changes(current: ReaderLayoutValues, next: ReaderLayoutValues): ReaderLayoutChange[] {
    const before = ReaderDeviceLayouts.normalize(current);
    const after = ReaderDeviceLayouts.normalize(next);
    const result: ReaderLayoutChange[] = [];
    const add = (label: string, from: string, to: string): void => {
      if (from === to) return;
      const change = new ReaderLayoutChange();
      change.label = label;
      change.before = from;
      change.after = to;
      result.push(change);
    };
    const pair = (left: number, right: number): string => left === right ? `${left}` : `${left} / ${right}`;
    const onOff = (value: boolean): string => value ? '开' : '关';
    add('字号', `${before.fontSize}`, `${after.fontSize}`);
    add('字体粗细', `${before.fontWeight}`, `${after.fontWeight}`);
    add('字距', `${before.letterSpacing}`, `${after.letterSpacing}`);
    add('行距', `${before.lineHeight}`, `${after.lineHeight}`);
    add('段间距', `${before.paragraphSpacing}`, `${after.paragraphSpacing}`);
    add('首行缩进', `${before.paragraphIndent} 字`, `${after.paragraphIndent} 字`);
    add('对齐', ReaderDeviceLayouts.alignLabel(before.textAlign), ReaderDeviceLayouts.alignLabel(after.textAlign));
    add('正文字体', ReaderDeviceLayouts.fontLabel(before.bodyFontMode, before.bodyFontName),
      ReaderDeviceLayouts.fontLabel(after.bodyFontMode, after.bodyFontName));
    add('标题字体', ReaderDeviceLayouts.fontLabel(before.titleFontMode, before.titleFontName),
      ReaderDeviceLayouts.fontLabel(after.titleFontMode, after.titleFontName));
    add('标题字号', `${before.titleFontSize}`, `${after.titleFontSize}`);
    add('标题粗细', `${before.titleFontWeight}`, `${after.titleFontWeight}`);
    if (before.titleStyle !== after.titleStyle) {
      add('标题样式', before.titleStyle ? '自定义' : '默认', !after.titleStyle ? '默认' :
        (before.titleStyle ? '换一种' : '自定义'));
    }
    add('气泡大小', `${before.commentBubbleSize}%`, `${after.commentBubbleSize}%`);
    add('左右边距', pair(before.marginLeft, before.marginRight), pair(after.marginLeft, after.marginRight));
    add('上下边距', pair(before.marginTop, before.marginBottom), pair(after.marginTop, after.marginBottom));
    add('延伸到状态栏', onOff(before.extendToStatusBar), onOff(after.extendToStatusBar));

    const oldInfo = ReaderDeviceLayouts.info(before.infoBar);
    const newInfo = ReaderDeviceLayouts.info(after.infoBar);
    add('页眉', ReaderDeviceLayouts.slots(before.headerEnabled, oldInfo.headerLeft, oldInfo.headerCenter, oldInfo.headerRight),
      ReaderDeviceLayouts.slots(after.headerEnabled, newInfo.headerLeft, newInfo.headerCenter, newInfo.headerRight));
    add('页脚', ReaderDeviceLayouts.slots(before.footerEnabled, oldInfo.footerLeft, oldInfo.footerCenter, oldInfo.footerRight),
      ReaderDeviceLayouts.slots(after.footerEnabled, newInfo.footerLeft, newInfo.footerCenter, newInfo.footerRight));
    add('页眉页脚字号', pair(oldInfo.headerFontSize, oldInfo.footerFontSize), pair(newInfo.headerFontSize, newInfo.footerFontSize));
    add('进度条', ReaderDeviceLayouts.progressLabel(oldInfo), ReaderDeviceLayouts.progressLabel(newInfo));
    // 位置、内缩、颜色、不透明度、分隔线逐项列出来太长，合成一行。
    if (ReaderDeviceLayouts.infoStyleKey(oldInfo) !== ReaderDeviceLayouts.infoStyleKey(newInfo)) {
      add('页眉页脚位置与颜色', '本机的', '换成它的');
    }
    return result;
  }

  static summary(layout: ReaderLayoutValues): string {
    const margin = layout.marginLeft === layout.marginRight ? `${layout.marginLeft}` :
      `${layout.marginLeft} / ${layout.marginRight}`;
    return `字号 ${layout.fontSize} · 行距 ${layout.lineHeight} · 左右边距 ${margin}`;
  }

  /** 在 width（vp）宽的屏幕上，这套排版一行放得下多少个汉字。fontScale 是系统字体大小倍数。 */
  static charsPerLine(layout: ReaderLayoutValues, width: number, fontScale: number = 1): number {
    const size = layout.fontSize * (fontScale > 0 ? fontScale : 1);
    if (width <= 0 || size <= 0) return 0;
    const left = ReaderHorizontalMargin.effective(layout.marginLeft, layout.marginRight, width, layout.fontSize, true);
    const right = ReaderHorizontalMargin.effective(layout.marginLeft, layout.marginRight, width, layout.fontSize, false);
    return Math.max(0, Math.floor((width - left - right + layout.letterSpacing) / (size + layout.letterSpacing)));
  }

  /** 换上对方的边距后一行字太少，而且比本机现在还少：默认不勾“边距”。 */
  static marginTooWide(current: ReaderLayoutValues, source: ReaderLayoutValues, width: number,
    fontScale: number = 1): boolean {
    const chars = ReaderDeviceLayouts.charsPerLine(source, width, fontScale);
    return chars > 0 && chars < ReaderDeviceLayouts.MIN_CHARS_PER_LINE &&
      source.marginLeft + source.marginRight > current.marginLeft + current.marginRight;
  }

  static kindLabel(kind: string): string {
    if (kind === 'tablet') return '平板';
    if (kind === 'foldable') return '折叠屏';
    if (kind === '2in1') return '电脑';
    return kind === 'phone' ? '手机' : '设备';
  }

  static screen(kind: string): ReaderLayoutScreen {
    const screen = new ReaderLayoutScreen();
    if (kind === 'tablet' || kind === '2in1') {
      screen.width = kind === 'tablet' ? 1200 : 1280;
      screen.height = 800;
    } else if (kind === 'foldable') {
      screen.width = 746;
      screen.height = 800;
    }
    return screen;
  }

  static timeLabel(timestamp: number, now: number): string {
    if (timestamp <= 0) return '';
    const time = new Date(timestamp);
    const today = new Date(now);
    if (now - timestamp >= 0 && now - timestamp < 60 * 1000) return '刚刚';
    const clock = `${`${time.getHours()}`.padStart(2, '0')}:${`${time.getMinutes()}`.padStart(2, '0')}`;
    const startOfToday = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime();
    if (timestamp >= startOfToday && timestamp < startOfToday + 24 * 60 * 60 * 1000) return `今天 ${clock}`;
    if (timestamp < startOfToday && timestamp >= startOfToday - 24 * 60 * 60 * 1000) return `昨天 ${clock}`;
    const date = `${time.getMonth() + 1}月${time.getDate()}日`;
    return time.getFullYear() === today.getFullYear() ? date : `${time.getFullYear()}年${date}`;
  }

  static info(raw: string): ReaderInfoBarConfig {
    return ReaderInfoBarConfig.parse(raw) || new ReaderInfoBarConfig();
  }

  private static alignLabel(align: string): string {
    if (align === 'start') return '左对齐';
    return align === 'end' ? '右对齐' : '两端对齐';
  }

  static fontLabel(mode: string, name: string): string {
    if (mode === 'system') return '系统字体';
    return mode === 'custom' && name ? name : '跟随全局字体';
  }

  private static slots(enabled: boolean, left: string, center: string, right: string): string {
    if (!enabled) return '关闭';
    const labels: string[] = [];
    for (const item of [left, center, right]) {
      const index = ReaderInfoItem.VALUES.indexOf(item);
      if (item !== ReaderInfoItem.NONE && index >= 0) labels.push(ReaderInfoItem.LABELS[index]);
    }
    return labels.length > 0 ? labels.join('、') : '不显示内容';
  }

  private static progressLabel(info: ReaderInfoBarConfig): string {
    const index = ReaderInfoProgressBar.VALUES.indexOf(info.progressBar);
    if (index <= 0) return ReaderInfoProgressBar.LABELS[0];
    const scope = ReaderInfoProgressBar.SCOPE_VALUES.indexOf(info.progressScope);
    return `${ReaderInfoProgressBar.LABELS[index]} · ${ReaderInfoProgressBar.SCOPE_LABELS[Math.max(0, scope)]}`;
  }

  private static infoStyleKey(info: ReaderInfoBarConfig): string {
    return JSON.stringify([info.headerColor, info.footerColor, info.headerColorDark, info.footerColorDark,
      info.headerOpacity, info.footerOpacity, info.followMargin, info.headerOffset, info.footerOffset,
      info.headerInsetLeft, info.headerInsetRight, info.footerInsetLeft, info.footerInsetRight,
      info.headerDivider, info.footerDivider]);
  }

  private static fontMode(mode: string, name: string): string {
    if (mode === 'system') return 'system';
    return mode === 'custom' && typeof name === 'string' && !!name.trim() ? 'custom' : 'global';
  }

  private static integer(value: number, min: number, max: number, fallback: number): number {
    if (typeof value !== 'number' || !Number.isFinite(value)) return fallback;
    return Math.max(min, Math.min(max, Math.round(value)));
  }

  private static text(value: string, maxLength: number): string {
    return typeof value === 'string' ? value.trim().substring(0, maxLength) : '';
  }

  private static byteLength(value: string): number {
    let bytes = 0;
    for (let index = 0; index < value.length; index++) {
      const code = value.charCodeAt(index);
      // 代理对两个码元合计 4 字节。
      bytes += code < 0x80 ? 1 : (code < 0x800 || (code >= 0xD800 && code <= 0xDFFF) ? 2 : 3);
    }
    return bytes;
  }
}
