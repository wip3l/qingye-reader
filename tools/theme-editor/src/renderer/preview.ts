// 实时预览：按应用的布局重画书架、阅读页、朗读面板、启动封面和主题卡片。手机按 360 × 780 vp 绘制再整体缩放。
// 阅读角饰尺寸取 ReaderThemeDecorationLayout（短边 × 0.36，夹在 112–260），朗读面板的分层取 TtsPanelThemeBackground。
import { assetFontFamily, assetUrl, h, PLUGIN_TABS, project, S, type Mode } from './state.ts';
import { baseTheme, bubbleLabel, effective, GENERIC_BUBBLES, type Effective } from './tokens.ts';
import { cssColor, luminance, over, withAlpha } from './colors.ts';
import { NAV_TABS, EXTRA_NAV_TABS, HUB_NAV_TAB } from './sections.ts';
import { frameAspect, frameSettingsOf, frameSpanStyle, tintedUrl } from './frameStretch.ts';
import { commentImageSettingsOf, imageBubble } from './commentStretch.ts';
import { PROGRESS_LAYOUT_LAYERS } from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';
import { readTrackStretch, trackLayerStyle } from './trackStretch.ts';
import { readEnds } from './trackEnds.ts';
import {
  backdropFillFor, bookShelfFrameFor, commentBubbleHasImage, normalizeShelfBackdropDisplay, type ThemePackageBackdropFill,
  type ThemePackageTrackStretch
} from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';

/** 应用自带的纹理素材（BackdropFillLayer），同样按 128 平铺。 */
const TEXTURE_URLS: Record<string, string> = {
  xuan: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_xuan.png', import.meta.url).href,
  kraft: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_kraft.png', import.meta.url).href,
  linen: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_linen.png', import.meta.url).href,
  water: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_water.png', import.meta.url).href,
  crumple: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_crumple.png', import.meta.url).href,
  grain: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_grain.png', import.meta.url).href,
  twill: new URL('../../../../entry/src/main/resources/base/media/shelf_texture_twill.png', import.meta.url).href
};

/** 纯色背景的两层：颜色，再按强度盖一层纹理。 */
function fillLayers(fill: ThemePackageBackdropFill): HTMLElement[] {
  const layers = [h('i', { style: `background:${cssColor(fill.color)}` })];
  const texture = TEXTURE_URLS[fill.texture];
  if (texture && fill.strength > 0) {
    layers.push(h('i', { style: `background:url("${texture}") repeat;background-size:128px 128px;opacity:${fill.strength / 100}` }));
  }
  return layers;
}

export const PHONE_W = 360;
/** 预览正文的行高倍数，同 styles.css 的 .reader .content。 */
const READER_LINE_HEIGHT = 1.8;
export const PHONE_H = 780;
const ORNAMENT = Math.max(112, Math.min(260, PHONE_W * 0.36));
const ORNAMENT_INSET = Math.max(8, Math.min(22, PHONE_W * 0.025));

const svgUrl = (svg: string): string => `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
const DEFAULT_NAV: Record<string, string> = {
  bookshelf: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M4 3h4v18H4zM10 3h4v18h-4zM16.5 4.2l3.8-1 3.2 16.6-3.8 1z"/></svg>',
  explore: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm4.5 5.5-2.8 6.2-6.2 2.8 2.8-6.2z"/></svg>',
  mine: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 3a4.5 4.5 0 1 1 0 9 4.5 4.5 0 0 1 0-9zM3 21c0-4.4 4-7 9-7s9 2.6 9 7z"/></svg>',
  listen: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 3.5A8.5 8.5 0 0 0 3.5 12v2.2h1.6V12a6.9 6.9 0 0 1 13.8 0v2.2h1.6V12A8.5 8.5 0 0 0 12 3.5zM5.5 13h1a2 2 0 0 1 2 2v3.5a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2V15a2 2 0 0 1 2-2zm12 0h1a2 2 0 0 1 2 2v3.5a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2V15a2 2 0 0 1 2-2z"/></svg>',
  hub: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z"/></svg>',
  plugin: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M10 3a2 2 0 0 1 4 0v2h4a1 1 0 0 1 1 1v4h-2a2 2 0 0 0 0 4h2v4a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1v-4h2a2 2 0 0 0 0-4H5V6a1 1 0 0 1 1-1h4z"/></svg>',
  footprint: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M4.7 11.5h2.6a1.2 1.2 0 0 1 1.2 1.2v6.6a1.2 1.2 0 0 1-1.2 1.2H4.7a1.2 1.2 0 0 1-1.2-1.2v-6.6a1.2 1.2 0 0 1 1.2-1.2zm6-8h2.6a1.2 1.2 0 0 1 1.2 1.2v14.6a1.2 1.2 0 0 1-1.2 1.2h-2.6a1.2 1.2 0 0 1-1.2-1.2V4.7a1.2 1.2 0 0 1 1.2-1.2zm6 4h2.6a1.2 1.2 0 0 1 1.2 1.2v10.6a1.2 1.2 0 0 1-1.2 1.2h-2.6a1.2 1.2 0 0 1-1.2-1.2V8.7a1.2 1.2 0 0 1 1.2-1.2z"/></svg>'
};

/** 沿用基底主题的图片：编辑器不带内置素材，画成占位并写明来源。 */
function placeholder(label: string, cls = ''): HTMLElement {
  return h('div', { class: `ph ${cls}` }, h('span', {}, label));
}

const usesBaseArt = (): boolean => baseTheme().id !== 'plain-default';
/** 基底主题这个部件有自己的插画（简约没有文件夹、启动和听书插画）。 */
const baseHasArt = (part: 'folder' | 'startup' | 'tts'): boolean => usesBaseArt() && !baseTheme().noArt?.includes(part);

function themeVars(mode: Mode, e: Effective): string {
  const c = e.c;
  const r = e.reader;
  const vars: Record<string, string> = {
    // 卡片、文字等可带透明度（#AARRGGBB 转 CSS）；强调、按钮、危险色同应用一样先叠到页面底色上。
    '--p-page': c.pageColor, '--p-card': cssColor(c.cardColor), '--p-input': cssColor(c.inputColor),
    '--p-text': cssColor(c.primaryTextColor), '--p-sub': cssColor(c.subTextColor), '--p-divider': cssColor(c.dividerColor),
    '--p-accent': over(c.accentColor, c.pageColor), '--p-button': over(c.buttonColor, c.pageColor),
    '--p-danger': over(c.dangerColor, c.pageColor), '--p-rbg': r.backgroundColor, '--p-rtext': cssColor(r.textColor),
    '--p-rsub': cssColor(r.subTextColor),
    '--p-em': cssColor(e.e.color), '--p-em-text': cssColor(e.e.textColor)
  };
  for (const [key, value] of Object.entries(e.radius)) vars[`--p-r-${key}`] = `${value}px`;
  if (e.tts) {
    vars['--p-tsky'] = cssColor(e.tts.skyColor);
    vars['--p-tsurf'] = cssColor(e.tts.surfaceColor);
    vars['--p-tglow'] = cssColor(e.tts.glowColor);
  } else {
    vars['--p-tsky'] = cssColor(c.cardColor);
    vars['--p-tsurf'] = c.pageColor;
    vars['--p-tglow'] = 'transparent';
  }
  const p = project().parts;
  const packFont = assetFontFamily(p.typography && p.typography.appFont);
  const family = packFont || (p.typography && p.typography.appFontFamily) || '';
  if (family) vars['--p-font'] = `"${family}", var(--f-ui)`;
  void mode;
  return Object.entries(vars).map(([k, v]) => `${k}:${v}`).join(';');
}

function statusBar(darkContent: boolean): HTMLElement {
  return h('div', { class: 'statusbar', style: `color:${darkContent ? '#FFFFFF' : '#111111'}` },
    h('span', {}, '9:41'), h('span', { class: 'sb-icons' }, h('i'), h('i'), h('b')));
}

/**
 * 动图取景记下的显示区域（book.coverCrops、book.shelfFolderCrop、homeBackdrop.lightCrop / darkCrop）换成 CSS，
 * 效果同应用的 ThemeCroppedImage：区域等比盖满、居中、裁掉多余。区域不属于这张图时返回空串。
 */
function cropStyle(crop: any, ref: string): string {
  if (!crop || !ref || crop.image !== ref) return '';
  const { x, y, width, height, imageWidth, imageHeight } = crop;
  if (!(imageWidth > 0 && imageHeight > 0 && width > 0 && height > 0)) return '';
  const pct = (value: number, total: number): string => `${Math.max(0, value / total * 100).toFixed(4)}%`;
  return `object-fit:cover;object-view-box:inset(${pct(y, imageHeight)} ${pct(imageWidth - x - width, imageWidth)} ` +
    `${pct(imageHeight - y - height, imageHeight)} ${pct(x, imageWidth)});`;
}

function coverCropStyle(crops: any, ref: string): string {
  const list: any[] = Array.isArray(crops) ? crops : [];
  return cropStyle(list.find((crop) => crop && crop.image === ref), ref);
}

/** 正在画的那块屏幕是浅色还是深色：renderScreen 一进来就设好，书架上的封面按它选浅色或深色那套。 */
let screenMode: Mode = 'light';

/**
 * 某个模式下显示的封面和对应的显示区域，同应用的 bookCoversFor：深色优先用 coversDark，没有就用 covers；
 * 只填了深色那套时浅色也用它。
 */
function coversFor(book: any, mode: Mode): { covers: string[]; crops: any } {
  const usable = (list: any): string[] => (Array.isArray(list) ? list : []).filter((ref: string) => assetUrl(ref));
  const light = usable(book.covers);
  const dark = usable(book.coversDark);
  const useDark = mode === 'dark' ? dark.length > 0 : light.length === 0;
  return useDark ? { covers: dark, crops: book.coverCropsDark } : { covers: light, crops: book.coverCrops };
}

const BOOKS: [string, string][] = [['山海拾遗', '读到 12%'], ['夜航船', '读到 58%'], ['长安客', '未读'], ['北窗', '读到 3%'], ['雾港来信', '更新 2 章']];

function coverTile(index: number, title: string): HTMLElement {
  const book = project().parts.book || {};
  const { covers, crops } = coversFor(book, screenMode);
  const frame = assetUrl(bookShelfFrameFor(book, screenMode === 'dark'));
  const tile = h('div', { class: 'bk', 'data-sec': 'book' });
  if (covers.length) {
    const ref = covers[index % covers.length];
    tile.append(h('img', { class: 'cv', src: assetUrl(ref), alt: '', style: coverCropStyle(crops, ref) }), h('div', { class: 'ttl' }, title));
  } else if (usesBaseArt()) {
    tile.append(placeholder(`沿用「${baseTheme().name}」封面`, 'fill'));
  } else {
    tile.append(h('div', { class: 'plain' }, h('b', {}, title)));
  }
  if (frame) tile.append(h('img', { class: 'fr', src: frame, alt: '' }));
  return tile;
}

/** 预览“插件”页签用的键：浅色或深色那套里排第一的插件页签图标键，没有时为空。 */
function firstPluginKey(): string {
  const keys = [project().parts.navigation, project().parts.navigationDark]
    .flatMap((nav: any) => (nav && nav.plugins && typeof nav.plugins === 'object' ? Object.keys(nav.plugins) : []));
  return [...new Set(keys)].sort()[0] || '';
}

/** 预览“插件”页签下面的字：键里的页签 ID，或插件 ID 的最后一段。 */
function pluginTabLabel(): string {
  const key = firstPluginKey();
  if (!key) return '插件';
  const known = PLUGIN_TABS.get(key);
  if (known) return known.title.substring(0, 6);
  const sep = key.indexOf(':');
  const name = sep >= 0 ? key.substring(sep + 1) : key.substring(key.lastIndexOf('.') + 1);
  return name.substring(0, 6) || '插件';
}

/** 底栏一个页签的图标：SVG 用遮罩按文字色着色，位图原样显示，和应用一致。 */
function navIcon(key: string, selected: boolean): HTMLElement {
  const nav = project().parts.navigation || {};
  const darkNav = screenMode === 'dark' ? project().parts.navigationDark || {} : {};
  // 插件页签：画包里第一个插件键的图标（同应用 pluginTabIcon，没有时用插件自带的，这里画通用拼图）。
  const pluginKey = key === 'plugin' ? firstPluginKey() : '';
  const own = key === 'plugin' ? ((nav.plugins || {})[pluginKey] || {}) : nav;
  const darkOwn = key === 'plugin' ? ((darkNav.plugins || {})[pluginKey] || {}) : darkNav;
  const normalKey = key === 'plugin' ? 'icon' : key;
  const selectedKey = key === 'plugin' ? 'iconSelected' : `${key}Selected`;
  let normal = own[normalKey] || '';
  let active = own[selectedKey] || '';
  // 深色那套优先；给了深色普通图标却没给深色选中态时，选中也用深色普通图标（同应用 navigationIcon）。
  if (darkOwn[normalKey]) {
    normal = darkOwn[normalKey];
    active = darkOwn[selectedKey] || '';
  } else if (darkOwn[selectedKey]) {
    active = darkOwn[selectedKey];
  }
  const ref = (selected && active) || normal || '';
  const url = assetUrl(ref);
  if (url && project().assets.get(ref)?.kind === 'image') return h('img', { class: 'ico', src: url, alt: '' });
  // 主题没给这个插件页签图标时，读过插件包就画插件自带的（同应用：没有主题图标用插件的）。
  const fromPlugin = !url && key === 'plugin' ? PLUGIN_TABS.get(pluginKey) : undefined;
  if (fromPlugin && !fromPlugin.svg) return h('img', { class: 'ico', src: fromPlugin.url, alt: '' });
  if (fromPlugin) return h('i', { class: 'ico', style: `--m:url("${fromPlugin.url}")` });
  return h('i', { class: 'ico', style: `--m:url("${url || svgUrl(DEFAULT_NAV[key])}")` });
}

/**
 * 首页背景（HomeThemeBackdrop）：贴顶、4:5 铺满宽度，向下淡成页面底色。书架整张显示；发现、我的只衬标题区，
 * 高度和不透明度取各页传给组件的值，渐变停点照搬组件。浅深色不互相借用。
 */
function homeBackdrop(mode: Mode, e: Effective, visibleHeight: number, strength: number, shelfLayout = ''): HTMLElement | null {
  // 书架画面传当前布局：这种布局单独配了图就用它，再看书架背景（all），都没有和其他页签一样用页签顶部那张
  // （同应用的 shelfBackdropFor + homeBackdrop）。
  const shelfParts = project().parts.shelfBackdrop || {};
  const own = shelfLayout ? shelfParts[shelfLayout] || {} : {};
  const all = shelfLayout ? shelfParts.all || {} : {};
  // 纯色背景优先于图片（同应用 ShelfBackdropStore.resolve / ThemeAssetRegistry.homeBackdropFill）：书架纯色铺满整页；
  // 页签顶部纯色在书架这种布局有专属图时让给图。
  const shelfFill = shelfLayout ? backdropFillFor(project().parts.shelfBackdropFill, mode === 'dark') : null;
  if (shelfFill) return h('div', { class: 'hbg hbg-full', 'data-sec': 'shelfBackdrop' }, ...fillLayers(shelfFill));
  const homeFill = backdropFillFor(project().parts.homeBackdropFill, mode === 'dark');
  if (homeFill && !assetUrl(own[mode]) && !assetUrl(all[mode])) {
    const page = cssColor(e.c.pageColor);
    return h('div', { class: 'hbg', 'data-sec': 'homeBackdrop', style: visibleHeight ? `height:${visibleHeight}px` : 'aspect-ratio:4 / 5' },
      h('div', { class: 'hbg-fill', style: `opacity:${strength}` }, ...fillLayers(homeFill)),
      h('i', { style: `background:linear-gradient(transparent, transparent 45%, ${page})` }));
  }
  const parts = assetUrl(own[mode]) ? own : assetUrl(all[mode]) ? all : project().parts.homeBackdrop || {};
  const sec = shelfLayout && parts !== project().parts.homeBackdrop ? 'shelfBackdrop' : 'homeBackdrop';
  const url = assetUrl(parts[mode]);
  if (!url) return null;
  // 书架设成全屏（ShelfCustomBackdrop）：铺满画面，显示方式同阅读背景，再盖淡化层和顶部一段渐变。
  const full = shelfLayout ? normalizeShelfBackdropDisplay(project().parts.shelfBackdropDisplay) : null;
  if (full) {
    const wash = mode === 'dark' ? full.darkWash : full.lightWash;
    const mix = (percent: number): string => `color-mix(in srgb, ${e.c.pageColor} ${percent}%, transparent)`;
    const blur = full.blur ? `filter:blur(${full.blur}px);transform:scale(${1 + full.blur * 0.012});` : '';
    const layers: HTMLElement[] = [];
    if (full.fit === 'tile') {
      layers.push(h('b', { class: 'hbg-tile', style: `background-image:url("${url}");${blur}` }));
    } else {
      if (full.fit === 'contain' && full.gap === 'blur') {
        layers.push(h('img', { src: url, alt: '', class: 'hbg-gap' }));
      }
      const fit = full.fit === 'contain' ? 'contain' : full.fit === 'fill' ? 'fill' : 'cover';
      layers.push(h('img', { src: url, alt: '', style: `object-fit:${fit};object-position:${full.position}% ${full.position}%;${blur}` }));
    }
    layers.push(h('i', { style: `background:${mix(wash)}` }));
    layers.push(h('i', { class: 'hbg-scrim', style: `background:linear-gradient(${mix(55)}, ${mix(20)} 60%, transparent)` }));
    return h('div', { class: 'hbg hbg-full', 'data-sec': sec, style: `background:${e.c.pageColor}` }, ...layers);
  }
  const crop = cropStyle(parts[`${mode}Crop`], parts[mode]);
  const stops = mode === 'dark' ? [[0.25, 0], [0.55, 38], [0.9, 70], [1, 100]] : [[0.1, 0], [0.3, 38], [0.85, 72], [1, 100]];
  const gradient = stops.map(([a, at]) => `color-mix(in srgb, ${e.c.pageColor} ${Math.round(a * 100)}%, transparent) ${at}%`).join(', ');
  return h('div', { class: 'hbg', 'data-sec': sec, style: visibleHeight ? `height:${visibleHeight}px` : 'aspect-ratio:4 / 5' },
    h('img', { src: url, alt: '', style: `opacity:${strength};${crop}` }), h('i', { style: `background:linear-gradient(${gradient})` }));
}

/** 首页三个页签共用的骨架：背景、状态栏、内容、底栏（当前页签用选中态图标）。 */
function homeScreen(mode: Mode, e: Effective, tab: number, cls: string, backdrop: HTMLElement | null, ...content: HTMLElement[]): HTMLElement {
  const s = h('div', { class: `scr home ${cls}` });
  if (backdrop) s.append(backdrop);
  s.append(statusBar(luminance(e.c.pageColor) < 0.25));
  s.append(h('div', { class: 'home-body' }, ...content));
  const nav = project().parts.navigation || {};
  // 包里一个导航图标都没给时，底栏整套沿用基底主题，包括要不要文字。
  const ownNav = Object.entries(nav).some(([key, value]) => key !== 'labels' &&
    (typeof value === 'string' ? !!value : Object.keys(value || {}).length > 0));
  const iconsOnly = ownNav ? nav.labels === 'hidden' && !!nav.bookshelf : !!baseTheme().iconsOnly;
  const bar = h('div', { class: `navbar${iconsOnly ? ' icons-only' : ''}`, 'data-sec': 'nav' });
  // 第四个页签排在“我的”前面；包里没给它的图标时应用用基底主题的，这里画默认图标。
  const selectedKey = NAV_TABS[tab][0];
  const extra = [...EXTRA_NAV_TABS, HUB_NAV_TAB, ['plugin', pluginTabLabel()] as [string, string]]
    .find(([key]) => key === S.ui.extraTab);
  const tabs = extra ? [NAV_TABS[0], NAV_TABS[1], extra, NAV_TABS[2]] : NAV_TABS;
  tabs.forEach(([key, label]) => {
    bar.append(h('div', { class: `it${key === selectedKey ? ' on' : ''}` }, navIcon(key, key === selectedKey), iconsOnly ? null : label));
  });
  s.append(bar);
  return s;
}

function folderArt(): HTMLElement {
  const book = project().parts.book || {};
  // 同应用的 bookFolderFor：深色优先用深色那张，没有就用默认的；只填了深色那张时浅色也用它。
  const light = assetUrl(book.shelfFolder) ? book.shelfFolder : '';
  const dark = assetUrl(book.shelfFolderDark) ? book.shelfFolderDark : '';
  const useDark = screenMode === 'dark' ? !!dark : !light;
  const ref = useDark ? dark : light;
  if (ref) {
    return h('img', { class: 'cv', src: assetUrl(ref), alt: '',
      style: cropStyle(useDark ? book.shelfFolderCropDark : book.shelfFolderCrop, ref) });
  }
  return baseHasArt('folder') ? placeholder(`沿用「${baseTheme().name}」文件夹`, 'fill') : h('div', { class: 'plain folder' }, h('b', {}, '分组'));
}

function shelfHeader(): HTMLElement[] {
  return [
    h('div', { class: 'hd', 'data-sec': 'colors' }, h('b', {}, '书架'), h('span', { class: 'hd-acts' }, '整理', h('i', { class: 'dots' }))),
    h('div', { class: 'search', 'data-sec': 'colors' }, '搜索书架里的书')
  ];
}

/** 平铺：上次阅读卡 + 三列封面网格，分组是一张文件夹插画。 */
function shelfTile(): HTMLElement[] {
  const recentCover = coverTile(1, '夜航船');
  recentCover.classList.add('mini');
  const grid = h('div', { class: 'grid' });
  BOOKS.forEach(([title, sub], i) => grid.append(h('div', { class: 'cell' }, coverTile(i, title), h('div', { class: 'gname' }, title), h('div', { class: 'gsub' }, sub))));
  grid.append(h('div', { class: 'cell' }, h('div', { class: 'bk', 'data-sec': 'book' }, folderArt()), h('div', { class: 'gname' }, '收藏夹'), h('div', { class: 'gsub' }, '8 本')));
  return [...shelfHeader(),
    h('div', { class: 'recent', 'data-sec': 'colors' }, recentCover,
      h('div', { class: 'rc-body' }, h('div', { class: 't' }, '夜航船'), h('div', { class: 's' }, '第十七章 · 灯下'), h('div', { class: 'bar' }, h('i'))),
      h('span', { class: 'go' }, '继续阅读')),
    h('div', { class: 'sec-title', 'data-sec': 'colors' }, '全部书籍', h('span', {}, '6')),
    grid];
}

const LIST_BOOKS: [string, string, string, string][] = [
  ['夜航船', '张岱', '最新：第二百零三章 归舟', '读到 58%'], ['山海拾遗', '佚名', '最新：卷九 大荒北经', '读到 12%'],
  ['长安客', '沈三白', '已完结 · 共 86 章', '未读'], ['北窗', '林间', '更新 2 章：第四十一章 雪夜', '读到 3%'], ['雾港来信', '海生', '最新：番外 灯塔', '读到 91%']
];

/** 紧凑 / 宽松：一本一张卡片，封面按 7:9 跟着信息块高度走；宽松多一行、进度单独成行。 */
function shelfList(loose: boolean): HTMLElement[] {
  const rows = h('div', { class: `list${loose ? ' loose' : ''}` });
  LIST_BOOKS.forEach(([title, author, update, progress], i) => {
    const cover = coverTile(i, title);
    cover.classList.add('lc');
    rows.append(h('div', { class: 'row-card', 'data-sec': 'colors' }, cover,
      h('div', { class: 'row-info' }, h('b', {}, title), h('span', {}, author), h('span', {}, update),
        loose ? h('span', { class: 'prog-line' }, progress) : h('span', { class: 'prog-tag' }, progress))));
  });
  return [...shelfHeader(), rows];
}

/** 书柜的示例书：书名、书脊宽、书高（应用里宽 27–38、高为最高 138 的 78%–100%，按书散列）。 */
const CASE_BOOKS: [string, number, number][] = [
  ['山海拾遗', 31, 128], ['夜航船', 28, 116], ['长安客', 35, 134], ['北窗', 27, 108], ['雾港来信', 33, 124],
  ['松风阁笔谈', 30, 119], ['青灯志异', 36, 131], ['旧城往事', 29, 112], ['星海归航', 34, 126], ['长夜渡', 32, 121],
  ['半窗明月', 28, 114], ['远客', 37, 133]
];
const CASE_SPINE_COLORS = ['#5B4A3F', '#2F4858', '#6B3E3E', '#3E5641', '#4A4063', '#7A6145', '#34495E', '#5E3A50'];
// 尺寸同应用 ShelfBookcaseLayout：一层放书高 148，书底压进搁板上表面 6，搁板上表面 8、前沿 9。
const CASE_WALL = 148;
const CASE_PAD = 10;
const CASE_END_W = 20;

/** 一本书的书脊：封面按 cover 裁进书脊，叠圆柱明暗和两道压槽，书名写在题签上（应用里书名样式由用户在书架设置里选）。 */
function caseSpine(index: number, title: string, x: number, y: number, w: number, hgt: number, lying = false): HTMLElement {
  const { covers } = coversFor(project().parts.book || {}, screenMode);
  const spine = h('div', { class: `sp${lying ? ' lying' : ''}`, 'data-sec': 'book',
    style: `left:${x}px;top:${y}px;width:${w}px;height:${hgt}px;background-color:${CASE_SPINE_COLORS[index % CASE_SPINE_COLORS.length]}` });
  if (covers.length) spine.append(h('img', { src: assetUrl(covers[index % covers.length]), alt: '' }));
  spine.append(h('i', { class: 'groove' }), h('span', { class: 'slip' }, lying ? title : title.slice(0, Math.max(2, Math.floor((hgt - 28) / 11)))));
  return spine;
}

/**
 * 书柜：白搁板（上表面一条、前沿一条）上立着书脊，第二层开头平放一摞，每层末尾立一块书挡，和应用 BookshelfPage 的书柜布局
 * 同一套层次。主题的封面贴在书脊上；摆件、书名样式、羊皮纸是用户在书架设置里选的，不归主题包，这里只画默认样子。
 */
function shelfBookcase(): HTMLElement[] {
  const limit = PHONE_W - 24 - CASE_PAD;
  const rows: HTMLElement[] = [];
  let next = 0;
  for (let r = 0; r < 3; r++) {
    const row = h('div', { class: 'case-row' }, h('i', { class: 'lt' }), h('i', { class: 'lf' }));
    let x = CASE_PAD;
    if (r === 1) {
      const a = CASE_BOOKS[next % CASE_BOOKS.length];
      row.append(caseSpine(next, a[0], x, CASE_WALL - 24, 112, 24, true));
      next++;
      const b = CASE_BOOKS[next % CASE_BOOKS.length];
      row.append(caseSpine(next, b[0], x + 5, CASE_WALL - 45, 102, 21, true));
      next++;
      x += 112 + 7;
    }
    const slack = r === 2 ? 46 : 12;
    for (let guard = 0; guard < 20; guard++) {
      const [title, w, hgt] = CASE_BOOKS[next % CASE_BOOKS.length];
      if (x + w > limit - CASE_END_W - 2 - slack) break;
      row.append(caseSpine(next, title, x, CASE_WALL - hgt, w, hgt));
      next++;
      x += w + 2;
    }
    row.append(h('i', { class: 'case-end', style: `left:${x}px` }));
    rows.push(row);
  }
  return [...shelfHeader(), h('div', { class: 'case' }, ...rows)];
}

/** 精装书：深色底板 + 书页 + 封面压槽，和应用陪伴布局的 shelfHardcoverBook 同一套层次。 */
function hardcover(index: number, title: string, scale = 1, lean = 0, art?: HTMLElement): HTMLElement {
  const book = h('div', { class: 'hc', 'data-sec': 'book', style: `--s:${scale};transform:rotate(${lean}deg)` });
  const cover = art ? h('div', { class: 'bk hc-cover' }, art) : coverTile(index, title);
  cover.classList.add('hc-cover');
  book.append(h('i', { class: 'hc-board' }), h('i', { class: 'hc-pages' }), cover, h('i', { class: 'hc-spine' }));
  return book;
}

/**
 * 陪伴：问候、继续阅读大卡（立体书）、阅读小记，下面是错落的精装书网格；分组是文件夹插画做封面的精装书。
 * 配色跟应用 BookshelfPage 的 shelfCompanionGreeting / shelfCompanionHeroCard 与 ShelfReadingNoteCard 一致：
 * 问候大字、书名、“继续阅读”、小记标题与今日分钟数用强调色，“继续阅读”是强调色 10% 底的胶囊（不用按钮色）。
 */
function shelfCompanion(): HTMLElement[] {
  const hero = h('div', { class: 'cp-hero', 'data-sec': 'colors' }, hardcover(1, '夜航船'),
    h('div', { class: 'cp-info' }, h('b', {}, '夜航船'), h('small', {}, '张岱 著'), h('i', { class: 'gap' }),
      h('small', {}, '上次读到 · 今天 20:50'), h('span', { class: 'ch' }, '68/524 · 第十七章 灯下'),
      h('span', { class: 'go' }, '继续阅读 →')));
  const days = [22, 40, 15, 0, 55, 30, 46];
  const note = h('div', { class: 'cp-note', 'data-sec': 'colors' },
    h('div', { class: 'cp-note-hd' }, h('b', {}, '阅读小记'), h('span', {}, '阅读统计 ›')),
    h('div', { class: 'cp-note-bd' },
      h('div', { class: 'cp-today' }, h('small', {}, '今日阅读'), h('div', {}, h('b', {}, '46'), h('span', {}, '分钟'))),
      h('div', { class: 'cp-trend' },
        h('div', { class: 'cp-bars' }, ...days.map((m, i) => h('i', { class: i === days.length - 1 ? 'today' : '', style: `height:${Math.max(8, m * 1.6)}%` }))),
        h('span', {}, '近 7 天 3小时28分 · 已连续读了 5 天'))));
  const scales = [1, 0.94, 0.9, 0.97, 0.88];
  const leans = [0, -2, 0, 2.5, 0];
  const grid = h('div', { class: 'grid cp-grid' });
  BOOKS.forEach(([title, sub], i) => grid.append(h('div', { class: 'cell' }, hardcover(i, title, scales[i], leans[i]),
    h('div', { class: 'gname' }, title), h('div', { class: 'gsub' }, sub))));
  grid.append(h('div', { class: 'cell' }, hardcover(0, '收藏夹', 1, 0, folderArt()), h('div', { class: 'gname' }, '收藏夹'), h('div', { class: 'gsub' }, '8 本')));
  return [
    h('div', { class: 'hd cp-top' }, h('span'), h('span', { class: 'hd-acts' }, h('i', { class: 'folder-ico' }), h('i', { class: 'dots' }))),
    h('div', { class: 'cp-greet', 'data-sec': 'colors' }, h('b', {}, '晚上好，慢慢读。'), h('span', {}, '泡杯茶，故事还在原处等你。')),
    hero, note,
    h('div', { class: 'sec-title cp-sec', 'data-sec': 'colors' }, '书架里，还有故事', h('span', {}, `共 ${BOOKS.length} 本`)),
    grid];
}

function screenShelf(mode: Mode, e: Effective): HTMLElement {
  const layout = S.ui.shelfLayout;
  const content = layout === 'companion' ? shelfCompanion() : layout === 'tile' ? shelfTile() :
    layout === 'bookcase' ? shelfBookcase() : shelfList(layout === 'loose');
  return homeScreen(mode, e, 0, `shelf shelf-${layout}`, homeBackdrop(mode, e, 0, 1, layout), ...content);
}

function screenExplore(mode: Mode, e: Effective): HTMLElement {
  const chips = ['推荐', '玄幻', '历史', '悬疑', '言情', '出版'];
  const books: [string, string][] = [['长夜渡', '一叶舟 · 古风'], ['星海归航', '北辰 · 科幻'], ['旧城往事', '林间 · 都市'], ['青灯志异', '佚名 · 悬疑']];
  const list = h('div', { class: 'ex-list' });
  books.forEach(([title, meta], i) => list.append(h('div', { class: 'row-card', 'data-sec': 'colors' }, coverTile(i + 2, title),
    h('div', { class: 'row-info' }, h('b', {}, title), h('span', {}, meta), h('span', {}, '一句话简介：风起于青萍之末。')))));
  return homeScreen(mode, e, 1, 'explore', homeBackdrop(mode, e, 30 + 250, 0.7),
    h('div', { class: 'hd', 'data-sec': 'colors' }, h('b', {}, '发现'), h('span', { class: 'hd-acts' }, '书源')),
    h('div', { class: 'chips', 'data-sec': 'colors' }, ...chips.map((c, i) => h('span', { class: i === 0 ? 'on' : '' }, c))),
    h('div', { class: 'sec-title', 'data-sec': 'colors' }, '本周热读'),
    list);
}

function screenMine(mode: Mode, e: Effective): HTMLElement {
  const group = (rows: string[]): HTMLElement => h('div', { class: 'mine-group', 'data-sec': 'colors' },
    ...rows.map((r) => h('div', {}, r, h('i', { class: 'chev' }))));
  return homeScreen(mode, e, 2, 'mine', homeBackdrop(mode, e, 30 + 330, 0.85),
    h('div', { class: 'profile', 'data-sec': 'colors' }, h('i', { class: 'avatar' }),
      h('div', {}, h('b', {}, '书友 0571'), h('span', {}, '已读 128 本 · 累计 312 小时'))),
    h('div', { class: 'stats', 'data-sec': 'colors' }, ...[['46', '今日分钟'], ['5', '连续天数'], ['12', '本月本数']].map(([v, l]) => h('div', {}, h('b', {}, v), h('span', {}, l)))),
    group(['主题', '阅读设置', '朗读与有声书']),
    group(['书源管理', '同步与备份', '帮助']));
}

function emphasis(text: string, e: Effective, fontPx: number = 19): HTMLElement | string {
  if (e.e.mode === 'none') return text;
  if (e.e.mode === 'bubble') {
    const bubble = e.b || {};
    const span = h('span', { class: 'em-bubble', 'data-sec': 'emphasis' });
    if (e.e.bubble === 'pack') {
      const cap = assetUrl(bubble.cap);
      const frameStyle = bubble.frame ?
        frameSpanStyle(bubble.frame, frameSettingsOf(bubble, frameAspect(bubble.frame)), fontPx, e.e.color) : '';
      if (frameStyle) {
        // 同应用：边框按行画在文字外面，端饰在边框外侧。
        const framed = h('span', { class: 'em-frame', style: frameStyle }, text);
        const wrap = h('span', { class: 'em-framed', 'data-sec': 'emphasis', style: `color:${cssColor(e.e.textColor)}` });
        if (cap) wrap.append(h('img', { class: 'bcap', src: cap, alt: '' }));
        wrap.append(framed);
        if (cap) wrap.append(h('img', { class: 'bcap r', src: cap, alt: '' }));
        return wrap;
      }
      if (cap) span.append(h('img', { class: 'bcap', src: cap, alt: '' }));
      span.append(text);
      if (cap) span.append(h('img', { class: 'bcap r', src: cap, alt: '' }));
    } else {
      span.append(text);
      span.title = `气泡样式：${bubbleLabel(e.e.bubble)}${GENERIC_BUBBLES.includes(e.e.bubble) ? '' : '（主题专属，端饰在应用内显示）'}`;
    }
    return span;
  }
  return h('span', { class: e.e.mode === 'highlight' ? 'em-highlight' : 'em-text', 'data-sec': 'emphasis' }, text);
}

/**
 * 章节标题按主题的标题强调画（相当于读者选了“跟随主题”）：颜色写进 --p-em / --p-em-text 盖住正文强调的；
 * 气泡样式自动时有标题气泡就用它，否则和正文强调同一套。
 */
function titleEmphasis(text: string, e: Effective, fontPx: number): HTMLElement | string {
  const t = e.title;
  if (!t.mode || t.mode === 'none') return text;
  const color = t.color || e.e.color;
  const textColor = t.textColor || e.e.textColor;
  let bubble = e.e.bubble;
  let art = e.b;
  if (t.mode === 'bubble') {
    const style = t.bubbleStyle;
    if ((!style && e.tb) || (style && style.endsWith(':title'))) {
      bubble = 'pack';
      art = e.tb;
    } else if (style && style !== 'emphasis') {
      bubble = style;
      art = null;
    }
  }
  const view = { ...e, e: { ...e.e, mode: t.mode, bubble, color, textColor }, b: art } as Effective;
  return h('span', { class: 'title-em', 'data-sec': 'title', style: `--p-em:${cssColor(color)};--p-em-text:${cssColor(textColor)}` },
    emphasis(text, view, fontPx));
}

/** 两色按比例混合（#RRGGBB / #AARRGGBB，忽略透明度），同应用 ReaderRegexBubbleStyleResolver.mix。 */
function mixColor(base: string, over: string, ratio: number): string {
  const rgb = (hex: string): number[] => {
    const v = (hex || '').replace('#', '').slice(-6);
    return [0, 2, 4].map((i) => parseInt(v.substring(i, i + 2), 16) || 0);
  };
  const a = rgb(base);
  const b = rgb(over);
  return '#' + a.map((x, i) => Math.round(x + (b[i] - x) * ratio).toString(16).padStart(2, '0')).join('').toUpperCase();
}

const COMMENT_ORNAMENT_GLYPH: Record<string, string> = {
  star: '✦', sparkle: '✧', dot: '●', moon: '☾', leaf: '❦', sprig: '❧', rose: '✿', paw: '❁', seal: '■',
  diamond: '◆', pendant: '◇', scroll: '❍', cord: '—', signal: '▮', frame: '▢', sketch: '✎', postcard: '✉', folio: '❖'
};

/**
 * 段评气泡的近似样子：包里写了的颜色、形状、角标照写；没写时包内气泡按强调底色推导（同应用），
 * 内置气泡样式的配色表不在编辑器里，用中性灰示意，应用内按样式显示。
 */
function commentBubble(count: string, e: Effective, fontSize = 19): HTMLElement {
  const t = e.comment;
  const dark = e.mode === 'dark';
  const paper = e.reader.backgroundColor;
  let fill = '#8A9099';
  let stroke = '#6F757E';
  let text = '#FFFFFF';
  let radius = '0.5em';
  let title = '段评气泡：跟随气泡样式（应用内按样式显示）';
  if (e.e.bubble === 'pack') {
    fill = mixColor(paper, e.e.color, dark ? 0.3 : 0.18);
    stroke = e.e.color;
    text = e.e.textColor;
    radius = '0.3em';
    title = '段评气泡：跟随包内气泡的强调配色';
  } else if (e.e.bubble === 'capsule' && !t.shape) {
    fill = 'transparent';
    stroke = withAlpha(e.reader.textColor, dark ? 140 : 115);
    text = stroke;
    radius = '0.4em';
  }
  if (t.shape === 'outline') {
    fill = 'transparent';
    stroke = t.stroke || withAlpha(e.reader.textColor, dark ? 140 : 115);
    text = t.text || stroke;
    radius = '0.4em';
  } else {
    if (t.shape === 'pill') radius = '0.66em';
    else if (t.shape === 'rounded') radius = `${(t.radius >= 0 ? t.radius : 0.2) * 1.32}em`;
    else if (t.shape === 'cut') radius = '0';
    if (t.fill) fill = t.fill;
    if (t.stroke) stroke = t.stroke;
    if (t.text) text = t.text;
  }
  if (t.shape || t.fill || t.stroke || t.text || t.ornament) title = '段评气泡（包里的设置）';
  const customOrnament = t.ornament === 'custom' && t.ornamentImage ?
    { ref: t.ornamentImage, corner: t.ornamentCorner, size: t.ornamentSize, tint: t.ornamentColor } : null;
  if (commentBubbleHasImage(t)) {
    // 同应用：段评字号比正文小 5，气泡大小默认 80%。
    const bubbleFont = Math.max(10, fontSize - 5) * 0.8;
    const imageFill = t.fill || (e.e.bubble === 'capsule' ? e.e.color : fill);
    return imageBubble(t.image, commentImageSettingsOf(t, frameAspect(t.image)), count, bubbleFont, text, imageFill, true,
      customOrnament);
  }
  const span = h('span', {
    class: `cmt${t.shape === 'cut' ? ' cut' : ''}`, 'data-sec': 'emphasis', title,
    style: `background:${cssColor(fill)};border-color:${cssColor(stroke)};color:${cssColor(text)};border-radius:${radius}`
  }, count);
  const glyph = t.ornament && t.ornament !== 'none' ? COMMENT_ORNAMENT_GLYPH[t.ornament] : '';
  if (glyph) span.append(h('i', { class: 'cmt-orn', style: `color:${cssColor(t.ornamentColor || stroke)}` }, glyph));
  if (customOrnament && assetUrl(customOrnament.ref)) {
    span.append(h('img', { class: 'cmt-orn-img', alt: '',
      src: customOrnament.tint ? tintedUrl(assetUrl(customOrnament.ref), customOrnament.tint) : assetUrl(customOrnament.ref),
      style: `width:${0.62 * (customOrnament.size > 0 ? customOrnament.size : 1) * 1.32}em;height:auto;` +
        `${customOrnament.corner === 'topLeft' ? 'left:-.3em' : 'right:-.3em'};` +
        `${customOrnament.corner === 'bottomRight' ? 'bottom:-.3em' : 'top:-.45em'}` }));
  }
  return span;
}

/**
 * 章节标题连同章首饰图，尺寸同应用 ReaderV2ChapterHeadLayout：左侧时高 = 一行标题的行框（字号 × 1.25）× 倍数、
 * 最宽占版心 30%；上方、下方时高 = 最大那行的字号 × 0.9 × 倍数（这里标题只有一行）。序号行颜色要读者开了标题分段才生效，预览里染在“第十七章”上示意。
 */
function chapterTitle(e: Effective, fontPx: number, columnWidth: number): HTMLElement {
  const head = e.head;
  // 标题强调会给整个标题换文字色，这时序号行颜色不单独示意。
  const plain = !e.title.mode || e.title.mode === 'none';
  const title = h('h2', {}, head && head.numberColor && plain ?
    h('span', {}, h('span', { style: `color:${cssColor(head.numberColor)}` }, '第十七章'), ' 灯下') :
    titleEmphasis('第十七章 灯下', e, fontPx));
  const url = head ? assetUrl(head.image) : '';
  if (!head || !url) return title;
  const scale = head.scale > 0 ? head.scale : 1;
  const stacked = head.placement === 'top' || head.placement === 'bottom';
  const gap = head.gap >= 0 ? head.gap : (stacked ? 0.3 : 0.35);
  const wrap = h('div', { class: `chapter-head ${head.placement || 'side'}`, 'data-sec': 'chapterHead',
    style: `gap:${fontPx * gap}px` });
  if (stacked) {
    // 横向对齐（预览里标题靠左，跟随标题按靠左），再按微调平移半个版心宽的若干倍；预览不夹到版心里。
    const self = head.align === 'center' ? 'center' : (head.align === 'right' ? 'flex-end' : 'flex-start');
    const shift = (head.offset || 0) * columnWidth / 2;
    const img = h('img', { src: url, alt: '', style: `height:${fontPx * 0.9 * scale}px;max-width:100%;` +
      `align-self:${self};transform:translateX(${shift}px)` });
    if (head.placement === 'top') wrap.append(img, title);
    else wrap.append(title, img);
    return wrap;
  }
  wrap.append(h('img', { src: url, alt: '', style: `height:${fontPx * 1.25 * scale}px;max-width:${columnWidth * 0.3}px` }), title);
  return wrap;
}

/**
 * 首字装饰：方框高 = (行数 − 1) × 行距 + 1.04 个字号（同应用 ReaderV2Paginator.resolveDropCap），浮在段落左上角；
 * 放大样式方框一样大，但放进第一行、底边对齐文字，把第一行撑高（向上抬出），后面的行不绕排。
 * 垫印章图时字高按字占比，只放大时字撑满方框。没设首字时返回 null。
 */
function dropCap(char: string, e: Effective, fontPx: number): HTMLElement | null {
  const head = e.head;
  if (!head || head.dropCapLines < 2) return null;
  const box = (head.dropCapLines - 1) * fontPx * READER_LINE_HEIGHT + fontPx * 1.04;
  const url = assetUrl(head.dropCapImage);
  const size = url ? box * (head.dropCapRatio > 0 ? head.dropCapRatio : 0.62) : box / 1.04;
  const raised = head.dropCapStyle === 'raise';
  const place = raised ? 'float:none;display:inline-flex;vertical-align:text-bottom;' :
    `margin-top:${fontPx * (READER_LINE_HEIGHT - 1.04) / 2}px;`;
  const style = `width:${box}px;height:${box}px;font-size:${size}px;${place}` +
    (head.dropCapColor ? `color:${cssColor(head.dropCapColor)};` : '') + (url ? `background-image:url("${url}")` : '');
  return h('span', { class: 'drop-cap', 'data-sec': 'chapterHead', style }, char);
}

function readerBody(e: Effective): HTMLElement {
  const r = e.reader;
  const p = project();
  const s = h('div', { class: 'scr reader', 'data-sec': 'reader' });
  if (r.source === 'pack' && r.mode === 'image') {
    const url = assetUrl(r.image);
    if (url) s.append(h('img', { class: 'bgimg', src: url, style: `object-fit:${r.imageFit === 'fill' ? 'fill' : r.imageFit}`, alt: '' }));
  }
  // 整图模式也可以带角饰，叠在整图上面。
  if (r.source === 'pack' && (r.mode === 'ornaments' || r.mode === 'image')) {
    // 同 ReaderThemeDecorationLayout.size：倍数乘在默认尺寸上，最大到短边（铺满屏幕宽度）；两角同一张图时右下角旋转 180°。
    const sized = (scale: number): string => {
      const size = scale === 1 ? ORNAMENT : Math.min(ORNAMENT * scale, PHONE_W);
      return `width:${size}px;height:${size}px`;
    };
    const mirrored = !!r.leading && r.trailing === r.leading;
    // 同 ReaderThemeDecorationLayout.inset：倍数乘在默认边距上，0 是贴边。
    const li = ORNAMENT_INSET * r.leadingInset;
    const ti = ORNAMENT_INSET * r.trailingInset;
    if (assetUrl(r.leading)) s.append(h('img', { class: 'orn l', src: assetUrl(r.leading), style: `${sized(r.leadingScale)};left:${li}px;top:${li}px`, alt: '' }));
    if (assetUrl(r.trailing)) s.append(h('img', { class: 'orn t', src: assetUrl(r.trailing), style: `${sized(r.trailingScale)};right:${ti}px;bottom:${ti}px${mirrored ? ';transform:rotate(180deg)' : ''}`, alt: '' }));
  }
  if (r.source === 'base-art') {
    const style = `width:${ORNAMENT}px;height:${ORNAMENT}px`;
    s.append(h('div', { class: 'orn-ph', style: `${style};left:${ORNAMENT_INSET}px;top:${ORNAMENT_INSET}px` }, `「${baseTheme().name}」角饰`));
    s.append(h('div', { class: 'orn-ph', style: `${style};right:${ORNAMENT_INSET}px;bottom:${ORNAMENT_INSET}px` }, '应用内显示'));
  }
  s.append(statusBar(r.contentTone === 'dark'));
  s.append(h('div', { class: 'rhead' }, '第十七章 灯下'));
  const layout = p.layout || {};
  const fontSize = typeof layout.fontSize === 'number' && layout.fontSize >= 12 && layout.fontSize <= 40 ? layout.fontSize : 19;
  const margin = typeof layout.marginLeft === 'number' ? Math.max(8, Math.min(48, layout.marginLeft)) : 20;
  const content = h('div', { class: 'content', style: `font-size:${fontSize}px;padding:6px ${margin}px` },
    chapterTitle(e, Math.round(fontSize * 1.3), PHONE_W - margin * 2));
  const cap = dropCap('船', e, fontSize);
  // 同应用：做首字的段落去掉段首缩进，绕排的几行都紧贴首字方框。
  const p1 = h('p', cap ? { style: 'text-indent:0' } : {});
  if (cap) p1.append(cap);
  p1.append(`${cap ? '' : '船'}过石桥时，舱里的灯忽然暗了一下。老周把书合上，抬头看了看窗外的水色，`);
  p1.append(emphasis('“今晚风大，怕是要靠岸了。”', e, fontSize), commentBubble('23', e, fontSize));
  const p2 = h('p', {}, '阿遥没有应声，只把那页折了个角。她记得母亲说过，');
  p2.append(emphasis('“夜里读书，读到哪儿就算到哪儿。”', e, fontSize), '水声一阵紧过一阵，像是有人在船底翻书。');
  const p3 = h('p', {}, '岸上的灯笼一盏一盏亮起来，映在河面上，碎成许多小小的金色鳞片。她伸手去碰，只碰到了凉。',
    commentBubble('6', e, fontSize));
  const p4 = h('p', {}, '老周又把书翻开，从折角的那一页读起。');
  content.append(p1, p2, p3, p4);
  s.append(content);
  s.append(h('div', { class: 'rfoot', style: `left:${margin}px;right:${margin}px` }, h('span', {}, '夜航船 · 3/14'), h('span', {}, '21:40  82%')));
  return s;
}

function screenTts(e: Effective): HTMLElement {
  const s = h('div', { class: 'scr tts' });
  s.append(readerBody(e));
  s.append(h('div', { class: 'dim' }));
  const sheet = h('div', { class: 'sheet', 'data-sec': 'tts' });
  if (e.tts) {
    const art = h('div', { class: 'art' }, h('img', { src: assetUrl(e.tts.artwork), alt: '' }), h('div', { class: 'art-fade' }));
    sheet.append(art, h('div', { class: 'glow' }));
  } else if (baseHasArt('tts')) {
    sheet.append(h('div', { class: 'art' }, placeholder(`沿用「${baseTheme().name}」面板插画`, 'fill')));
  }
  sheet.append(h('div', { class: 'ctl' },
    h('div', {}, h('div', { class: 't' }, '夜航船'), h('div', { class: 's' }, '第十七章 灯下 · 晓晓')),
    h('div', { class: 'prog' }, h('i')), h('div', { class: 'times' }, h('span', {}, '03:12'), h('span', {}, '07:40')),
    h('div', { class: 'btns' }, h('span'), h('span'), h('span', { class: 'play' }), h('span'), h('span'))));
  s.append(sheet);
  return s;
}

/** 进度条在当前模式下的样子（同应用 ThemeProgressBar：深色没另给的沿用浅色）；包里没写时为 null。 */
export interface BarLook {
  thickness: number; rest: string; fill: string; fillEnd: string; shape: string; border: string;
  thumb: string; size: number; trackFill: string; trackRest: string; trackStart: string; trackEnd: string; height: number;
  /** 有值时那张图整条拉长，null 是左右重复；宽高比用来算两端多宽。 */
  fillStretch: ThemePackageTrackStretch | null; fillAspect: number;
  restStretch: ThemePackageTrackStretch | null; restAspect: number;
  /** 单轨道：两层用同一份两端叠着；under 时滑块左边也垫着下层，restFaded 是没给下层、拿上层褪色变淡。 */
  layers: boolean; under: boolean; restFaded: boolean;
}

/** 单轨道：两层对齐到同一大小、同一两端，没给下层时用褪色的上层。 */
export function layeredLook(look: BarLook, ends: ThemePackageTrackStretch): BarLook {
  const faded = !!look.trackFill && !look.trackRest;
  return {
    ...look, layers: true, restFaded: faded, fillStretch: ends, restStretch: ends,
    trackRest: faded ? look.trackFill : look.trackRest, restAspect: look.trackFill ? look.fillAspect : look.restAspect
  };
}

export function barLook(mode: Mode): BarLook | null {
  const bar = project().parts.progressBar;
  if (!bar || typeof bar !== 'object') return null;
  const t = bar.track || {};
  const th = bar.thumb || {};
  const im = bar.trackImage || {};
  const dark = mode === 'dark';
  const pick = (light: string | undefined, night: string | undefined): string => (dark && night ? night : light || '');
  const darkFill = dark && !!t.fillDark;
  const fillKey = dark && im.fillDark ? 'fillDark' : 'fill';
  const restKey = dark && im.restDark ? 'restDark' : 'rest';
  const look: BarLook = {
    thickness: typeof t.thickness === 'number' && t.thickness > 0 ? Math.max(2, Math.min(12, t.thickness)) : 0,
    rest: pick(t.rest, t.restDark),
    fill: darkFill ? t.fillDark : t.fill || '',
    fillEnd: darkFill ? t.fillEndDark || '' : (t.fill ? t.fillEnd || '' : ''),
    shape: th.shape || '',
    border: pick(th.border, th.borderDark),
    thumb: assetUrl(pick(th.image, th.imageDark)),
    size: typeof th.size === 'number' ? Math.max(20, Math.min(40, th.size)) : 28,
    trackFill: assetUrl(im[fillKey]),
    trackRest: assetUrl(im[restKey]),
    fillStretch: readTrackStretch(im[`${fillKey}Stretch`]),
    fillAspect: frameAspect(im[fillKey]),
    restStretch: readTrackStretch(im[`${restKey}Stretch`]),
    restAspect: frameAspect(im[restKey]),
    trackStart: assetUrl(pick(im.start, im.startDark)),
    trackEnd: assetUrl(pick(im.end, im.endDark)),
    height: typeof im.height === 'number' ? Math.max(8, Math.min(24, im.height)) : 16,
    layers: false, under: im.under === true || im.under === 'true', restFaded: false
  };
  if (im.layout !== PROGRESS_LAYOUT_LAYERS || (!look.trackFill && !look.trackRest)) return look;
  return layeredLook(look, readEnds(im[`${fillKey === 'fillDark' ? 'layersDark' : 'layers'}Stretch`]));
}

function barFill(look: BarLook | null): string {
  if (!look || !look.fill) return 'var(--p-accent)';
  return look.fillEnd ? `linear-gradient(90deg, ${cssColor(look.fill)}, ${cssColor(look.fillEnd)})` : cssColor(look.fill);
}

const BAR_REST = 'color-mix(in srgb, var(--p-rtext) 18%, transparent)';

/**
 * 一条主题进度条。tier 同应用：1 只用颜色与形状，2 再加滑块图，3 再加轨道图。
 * 没有滑块图时按圆形 18px（或胶囊、菱形、方块），轨道从滑块中心开始。
 */
export function themedBar(look: BarLook | null, tier: number, fraction: number, baseThickness = 4): HTMLElement {
  const wrap = h('div', { class: 'pbar' });
  const thumbUrl = tier >= 2 && look ? look.thumb : '';
  const inset = (thumbUrl && look ? look.size : 18) / 2;
  const pct = `${(fraction * 100).toFixed(1)}%`;
  if (tier >= 3 && look && (look.trackFill || look.trackRest)) {
    const lane = h('div', { class: 'lane', style: `left:${inset}px;right:${inset}px;height:${look.height}px;margin-top:${-look.height / 2}px` });
    // 已读图整条拉长时，未读图只露滑块后面那段，免得圆头底下露出它的方角；单轨道要求垫着时从头铺。
    if (look.trackRest) {
      const behind = look.layers && look.under;
      lane.append(h('i', { style: `${trackLayerStyle(look.trackRest, look.restAspect, look.restStretch, look.height)};width:100%` +
        (look.trackFill && look.fillStretch && !behind ? `;clip-path:inset(0 0 0 ${pct})` : '') +
        (look.restFaded ? ';filter:grayscale(1);opacity:.38' : '') }));
    }
    if (look.trackFill) {
      lane.append(h('i', { style: `${trackLayerStyle(look.trackFill, look.fillAspect, look.fillStretch, look.height)};width:100%;` +
        `clip-path:inset(0 ${(100 - fraction * 100).toFixed(1)}% 0 0)` }));
    }
    wrap.append(lane);
    const endH = Math.round(look.height * 1.25);
    if (look.trackStart) wrap.append(h('img', { class: 'pend', src: look.trackStart, alt: '', style: `height:${endH}px;left:${inset}px;transform:translate(-50%,-50%)` }));
    if (look.trackEnd) wrap.append(h('img', { class: 'pend', src: look.trackEnd, alt: '', style: `height:${endH}px;right:${inset}px;transform:translate(50%,-50%)` }));
  } else {
    const thick = look && look.thickness ? look.thickness : baseThickness;
    const rest = look && look.rest ? cssColor(look.rest) : BAR_REST;
    wrap.append(h('div', { class: 'ptrack', style: `left:${inset}px;right:${inset}px;height:${thick}px;margin-top:${-thick / 2}px;background:${rest}` },
      h('i', { style: `width:${pct};background:${barFill(look)}` })));
  }
  const left = `calc(${inset}px + (100% - ${inset * 2}px) * ${fraction.toFixed(3)})`;
  if (thumbUrl && look) {
    wrap.append(h('img', { class: 'pthumb', src: thumbUrl, alt: '', style: `height:${look.size}px;left:${left}` }));
  } else {
    const shape = look ? look.shape : '';
    const border = look && look.border ? cssColor(look.border) : (look && look.fill ? cssColor(look.fillEnd || look.fill) : 'var(--p-accent)');
    const w = shape === 'capsule' ? 27 : (shape === 'diamond' ? 13 : 18);
    const hgt = shape === 'diamond' ? 13 : 18;
    const radius = shape === 'square' ? '4px' : (shape === 'diamond' ? '2px' : '9px');
    const turn = shape === 'diamond' ? ' rotate(45deg)' : '';
    wrap.append(h('span', { class: 'pknob', style: `width:${w}px;height:${hgt}px;border-radius:${radius};border-color:${border};left:${left};transform:translate(-50%,-50%)${turn}` }));
  }
  return wrap;
}

/** 书架、听页封面下的细进度条：只用颜色。 */
function thinLine(look: BarLook | null, fraction: number): HTMLElement {
  const rest = look && look.rest ? cssColor(look.rest) : BAR_REST;
  return h('div', { class: 'pline', style: `background:${rest}` }, h('i', { style: `width:${(fraction * 100).toFixed(0)}%;background:${barFill(look)}` }));
}

function screenProgress(mode: Mode, e: Effective): HTMLElement {
  const look = barLook(mode);
  const s = h('div', { class: 'scr progress' });
  s.append(readerBody(e), h('div', { class: 'dim' }));
  const cards = h('div', { class: 'pcards', 'data-sec': 'progress' },
    h('div', { class: 'pcard' },
      h('div', { class: 'pcap' }, h('span', {}, '听书进度'), h('span', {}, '03:12 / 07:40')),
      themedBar(look, 2, 0.42)),
    h('div', { class: 'pcard' },
      h('div', { class: 'pcap' }, h('span', {}, '书架、听页的细进度条'), h('span', {}, '只用颜色')),
      h('div', { class: 'plines' }, thinLine(look, 0.37), thinLine(look, 0.82), thinLine(look, 0.08))));
  const menu = h('div', { class: 'pmenu', 'data-sec': 'progress' },
    h('div', { class: 'pjump' }, h('span', {}, '上一章'), themedBar(look, 3, 0.46), h('span', {}, '下一章')),
    h('div', { class: 'pcap center' }, '第 17 章 灯下 · 46.0%'),
    h('div', { class: 'picons' }, h('span'), h('span'), h('span'), h('span')));
  s.append(cards, menu);
  return s;
}

function screenStartup(e: Effective): HTMLElement {
  const s = h('div', { class: 'scr startup', 'data-sec': 'startup' });
  const p = project().parts;
  if (e.startup && assetUrl(e.startup.image)) {
    s.append(h('img', { src: assetUrl(e.startup.image), alt: '' }));
    if (e.startup.title || e.startup.subtitle) {
      s.append(h('div', { class: 'txt' }, e.startup.title ? h('b', {}, e.startup.title) : null, e.startup.subtitle ? h('span', {}, e.startup.subtitle) : null));
    }
  } else {
    s.append(placeholder(usesBaseArt() && !baseHasArt('startup') ? '走系统启动页，没有启动封面' :
      `沿用「${baseTheme().name}」的启动页`, 'fill dark'));
  }
  void p;
  s.prepend(statusBar(true));
  return s;
}

function screenCard(e: Effective): HTMLElement {
  const p = project();
  const s = h('div', { class: 'scr cards' });
  s.append(statusBar(luminance(e.c.pageColor) < 0.25));
  s.append(h('div', { class: 'hd' }, h('b', {}, '主题')));
  const previewUrl = assetUrl(p.parts.preview) || (e.startup ? assetUrl(e.startup.image) : '');
  const logo = assetUrl(p.parts.logo);
  const mine = h('div', { class: 'tcard', 'data-sec': 'brand' },
    h('div', { class: 'pv' }, previewUrl ? h('img', { class: 'p', src: previewUrl, alt: '' }) : h('div', { class: 'swatch' }, h('i', { style: 'background:var(--p-page)' }), h('i', { style: 'background:var(--p-card)' }), h('i', { style: 'background:var(--p-accent)' })),
      logo ? h('img', { class: 'logo', src: logo, alt: '' }) : null),
    h('div', { class: 'nm' }, p.manifest.name || '未命名主题', h('small', {}, p.manifest.author ? `${p.manifest.author} · 自定义方案` : '自定义方案')));
  const other = h('div', { class: 'tcard other' }, h('div', { class: 'pv' }), h('div', { class: 'nm' }, baseTheme().name, h('small', {}, '内置')));
  s.append(h('div', { class: 'row' }, mine, other));
  s.append(h('div', { class: 'detail', 'data-sec': 'meta' },
    h('b', {}, p.manifest.name || '未命名主题'),
    h('div', {}, p.manifest.description || '（没有说明）'),
    h('div', { class: 'chips' }, ...describe().map((label) => h('i', {}, label))),
    h('div', { class: 'apply' }, '应用主题')));
  return s;
}

/** 主题详情里列出的部件（对应 describeParts）。 */
export function describe(): string[] {
  const p = project().parts;
  const out: string[] = [];
  const has = (o: any): boolean => !!o && Object.values(o).some((v) => v !== '' && v !== null && v !== undefined);
  if (has(p.light && p.light.colors) || has(p.dark && p.dark.colors)) out.push('界面配色');
  if ((['light', 'dark'] as Mode[]).some((m) => p[m] && p[m].reader && (p[m].reader.backgroundMode || p[m].reader.backgroundColor))) out.push('阅读背景');
  if (has(p.light && p.light.emphasis) || has(p.dark && p.dark.emphasis) || (p.bubble && p.bubble.cap)) out.push('正文强调');
  if (p.ttsPanel && (has(p.ttsPanel.light) || has(p.ttsPanel.dark))) out.push('朗读面板');
  if (p.navigation && has(p.navigation)) out.push('导航图标');
  if (p.book && ((p.book.covers || []).length || (p.book.coversDark || []).length || p.book.shelfFrame || p.book.shelfFrameDark || p.book.shelfFolder || p.book.shelfFolderDark)) out.push('书籍素材');
  if (p.startup && ((p.startup.light && p.startup.light.image) || (p.startup.dark && p.startup.dark.image))) out.push('启动封面');
  if (p.homeBackdrop && (p.homeBackdrop.light || p.homeBackdrop.dark)) out.push('页签顶部背景');
  if (Object.values(p.shelfBackdrop || {}).some((entry: any) => entry && (entry.light || entry.dark))) out.push('书架背景');
  if (p.progressBar && ['track', 'thumb', 'trackImage'].some((k) => has(p.progressBar[k]))) out.push('进度条');
  if (p.logo) out.push('主题标识');
  if (p.typography && (p.typography.appFont || p.typography.appFontFamily)) out.push('界面字体');
  if (p.radius && Object.keys(p.radius).some((k) => typeof p.radius[k] === 'number')) out.push('圆角');
  return out;
}

export function renderScreen(mode: Mode): HTMLElement {
  screenMode = mode;
  const e = effective(mode);
  const screen = S.ui.screen;
  const content = screen === 'reader' ? readerBody(e) : screen === 'tts' ? screenTts(e)
    : screen === 'progress' ? screenProgress(mode, e)
    : screen === 'startup' ? screenStartup(e) : screen === 'card' ? screenCard(e)
    : screen === 'explore' ? screenExplore(mode, e)
    : screen === 'mine' ? screenMine(mode, e) : screenShelf(mode, e);
  const phone = h('div', { class: `phone ${mode}`, style: `${themeVars(mode, e)};width:${PHONE_W}px;height:${PHONE_H}px` }, content);
  phone.querySelectorAll(`[data-sec="${S.ui.section}"]`).forEach((el) => el.classList.add('focus'));
  return phone;
}
