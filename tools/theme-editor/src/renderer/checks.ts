// 编辑中的问题：先做编辑器自己的检查（能精确指到字段），没有错误时再把整包交给应用格式层严格校验。
import { buildFiles, formatSize, isAnimatedImage, MAX_ASSETS, usedAssetPaths, verifyFiles } from '../core/packageIo.ts';
import { getPath, mp, project, type Mode } from './state.ts';
import { assetFields, SECTIONS, sectionOfPath, wanxiangNavIconCount, type Field } from './sections.ts';
import { contrast, isColor, luminance } from './colors.ts';
import { frameAspect, frameLuminance } from './frameStretch.ts';
import { commentImageSettingsOf, commentOverhangWarning } from './commentStretch.ts';
import {
  MAX_NAVIGATION_PLUGIN_ICONS, isNavigationPluginKey
} from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';
import { BASE_EXCLUDED, bubbleMissingIn, effective, themeMissingIn, themeName, THEMES, ttsComplete } from './tokens.ts';
import { APP_LABEL, targetApp } from './target.ts';

export interface Issue {
  level: 'error' | 'warn';
  section: string;
  text: string;
  /** 跳转并聚焦的字段路径（已展开浅深）。 */
  focus: string | null;
}

const MODES: Mode[] = ['light', 'dark'];
const LABEL: Record<Mode, string> = { light: '浅色', dark: '深色' };
const PACKAGE_ID = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/;

/** 位图或 SVG 尺寸与部件规格不符时的提示；没有问题返回空串。 */
export function sizeWarning(field: Field, asset: { kind: string; width: number; height: number; bytes?: Uint8Array; ext?: string }): string {
  if (!asset.width || !asset.height) return '';
  // 动图不能裁（重画只剩第一帧），显示时居中铺满，比例不对也不提醒。
  if (asset.bytes && asset.ext && isAnimatedImage(asset.bytes, asset.ext)) return '';
  if (asset.kind === 'vector') {
    if (field.viewBox && (asset.width !== field.viewBox[0] || asset.height !== field.viewBox[1])) {
      if (field.icon || field.square) return `viewBox 应为 0 0 ${field.viewBox[0]} ${field.viewBox[1]}`;
      if (Math.abs(asset.width / asset.height - field.viewBox[0] / field.viewBox[1]) > 0.02) return `比例应为 ${field.viewBox[0]}:${field.viewBox[1]}`;
    }
    return '';
  }
  if (field.square && Math.abs(asset.width - asset.height) > 2) return '应为正方形';
  if (field.icon && field.target && asset.width < field.target[0] * 0.75) {
    return `小于 ${field.target[0]} × ${field.target[1]}，高分屏上会发虚`;
  }
  // 书架设成全屏时背景图该是竖图：发现、我的页顶部照旧按 4:5 居中裁，不再提醒比例；裁切铺满时太矮的图会被裁掉左右。
  if (field.k && /^(homeBackdrop|shelfBackdrop)\./.test(field.k) && getPath('shelfBackdropDisplay.mode') === 'full') {
    const fit = getPath('shelfBackdropDisplay.fit');
    if ((!fit || fit === 'cover') && asset.height / asset.width < 1.6) return '书架全屏时左右会裁掉一大半，建议用约 9:20 的竖图';
    return '';
  }
  if (field.target && Math.abs(asset.width / asset.height - field.target[0] / field.target[1]) > 0.02) {
    return `比例不是 ${field.target[0]}:${field.target[1]}，会被裁切`;
  }
  return '';
}

export function editorIssues(): Issue[] {
  const p = project();
  const out: Issue[] = [];
  const add = (level: Issue['level'], focus: string | null, text: string, section?: string): void => {
    out.push({ level, section: section || (focus ? sectionOfPath(focus) : 'assets'), text, focus });
  };
  const m = p.manifest;
  if (!m.name.trim()) add('error', 'm.name', '还没有主题名称');
  if (!PACKAGE_ID.test(m.packageId) || m.packageId.includes('..')) add('error', 'm.packageId', 'packageId 只能用字母、数字、点、连字符和下划线，且以字母或数字开头');
  if (!THEMES.some((t) => t.id === m.baseTheme)) add('warn', 'm.baseTheme', `基底主题 ${m.baseTheme} 不是内置主题，预览按默认主题显示`);
  else if (BASE_EXCLUDED.includes(m.baseTheme)) add('warn', 'm.baseTheme', `「${themeName(m.baseTheme)}」不能作基底，没拥有它的人导入时会换成默认主题，请改选别的基底`);
  else if (themeMissingIn(m.baseTheme)) {
    add('warn', 'm.baseTheme', `${themeMissingIn(m.baseTheme)}没有「${themeName(m.baseTheme)}」，在那边导入时基底会换成默认主题`);
  }
  targetIssues(p, add);

  for (const s of SECTIONS) {
    for (const f of s.fields) {
      if (f.type !== 'color' || !f.k) continue;
      const modes: (Mode | null)[] = f.k.includes('{m}') ? MODES : [null];
      for (const mode of modes) {
        const path = mode ? mp(f.k, mode) : f.k;
        const value = getPath(path);
        if (value && !isColor(value, !!f.alpha)) {
          add('error', path, `${mode ? LABEL[mode] : ''}${s.name}·${f.label}：“${value}” 不是合法颜色（${f.alpha ? '#RRGGBB 或 #AARRGGBB' : '#RRGGBB'}）`);
        }
      }
    }
  }

  for (const mode of MODES) {
    const L = LABEL[mode];
    const reader = (p.parts[mode] && p.parts[mode].reader) || {};
    // 角饰可以只有一角（导出时自动声明 reader-single-corner-v1），两角都空才不行。
    if (reader.backgroundMode === 'ornaments' && !reader.leading && !reader.trailing) {
      add('error', `${mode}.reader.leading`, `${L}阅读页：角饰模式至少要左上或右下一张图`);
    }
    if (reader.backgroundMode === 'image' && !reader.image) add('error', `${mode}.reader.image`, `${L}阅读页：整图模式需要一张图`);
    const e = effective(mode);
    if (isColor(e.reader.textColor, true) && isColor(e.reader.backgroundColor, false)) {
      const ratio = contrast(e.reader.textColor, e.reader.backgroundColor);
      if (ratio < 4.5) add('warn', `${mode}.reader.textColor`, `${L}正文与阅读底色对比度 ${ratio.toFixed(1)}，低于 4.5`);
    }
    if (isColor(e.c.primaryTextColor, true) && isColor(e.c.pageColor, false)) {
      const ratio = contrast(e.c.primaryTextColor, e.c.pageColor);
      if (ratio < 4.5) add('warn', `${mode}.colors.primaryTextColor`, `${L}主文字与页面对比度 ${ratio.toFixed(1)}，低于 4.5`);
    }
    if (isColor(e.c.subTextColor, true) && isColor(e.c.pageColor, false) && contrast(e.c.subTextColor, e.c.pageColor) < 3) {
      add('warn', `${mode}.colors.subTextColor`, `${L}副文字与页面对比度低于 3`);
    }
    const tts = (p.parts.ttsPanel && p.parts.ttsPanel[mode]) || {};
    const ttsKeys = ['artwork', 'skyColor', 'surfaceColor', 'glowColor'];
    const ttsFilled = ttsKeys.filter((k) => tts[k]).length;
    if (ttsFilled > 0 && !ttsComplete(tts)) {
      add('error', `ttsPanel.${mode}.${ttsKeys.find((k) => !tts[k])}`, `${L}朗读面板：插画和三种颜色要填齐`);
    }
    // 朗读面板的文字用阅读配色的文字色；只做了一种模式的面板时，另一种模式的文字落在它上面可能看不清。
    if (e.tts && isColor(e.tts.surfaceColor, true) && isColor(e.reader.textColor, true)) {
      const ratio = contrast(e.reader.textColor, e.tts.surfaceColor);
      if (ratio < 4.5) {
        const borrowed = !ttsComplete(tts);
        add('warn', `ttsPanel.${mode}.surfaceColor`, borrowed
          ? `${L}沿用了另一种模式的朗读面板，${L}正文色在面板底色上对比度只有 ${ratio.toFixed(1)}，建议补一套${L}面板`
          : `${L}朗读面板底色与${L}正文色对比度 ${ratio.toFixed(1)}，低于 4.5`);
      }
    }
    const startup = (p.parts.startup && p.parts.startup[mode]) || {};
    if ((startup.title || startup.subtitle) && !startup.image) add('error', `startup.${mode}.image`, `${L}启动封面写了文案但没有图`);
  }

  const nav = p.parts.navigation || {};
  const navKeys = ['bookshelf', 'explore', 'mine'];
  const navCount = navKeys.filter((k) => nav[k]).length;
  if (navCount > 0 && navCount < 3) add('error', `navigation.${navKeys.find((k) => !nav[k])}`, `导航图标要三个都有（现在 ${navCount} 个）`);
  const extraKeys = ['listen', 'footprint', 'hub'];
  const extraLabel: Record<string, string> = { listen: '听', footprint: '足迹', hub: '轻应用' };
  const plugins: Record<string, any> = nav.plugins && typeof nav.plugins === 'object' ? nav.plugins : {};
  const darkPlugins: Record<string, any> = p.parts.navigationDark && p.parts.navigationDark.plugins &&
    typeof p.parts.navigationDark.plugins === 'object' ? p.parts.navigationDark.plugins : {};
  const pluginKeys = [...new Set([...Object.keys(plugins), ...Object.keys(darkPlugins)])];
  const pluginIcons = Object.keys(plugins).filter((k) => plugins[k] && (plugins[k].icon || plugins[k].iconSelected));
  const anyIcon = [...navKeys, ...extraKeys].some((k) => nav[k] || nav[`${k}Selected`]) || pluginIcons.length > 0;
  if (navCount === 0 && anyIcon) {
    add('warn', 'navigation.bookshelf', '没给书架、发现、我的三个普通图标：这三个页签用基底主题的图标，导出会声明 navigation-partial-v1，旧版本应用会提示先更新');
  }
  if (!anyIcon && nav.labels) add('error', 'navigation.bookshelf', '只设了底栏文字，没有任何导航图标');
  for (const extra of navKeys.concat(extraKeys)) {
    if (nav[`${extra}Selected`] && !nav[extra] && (extraKeys.includes(extra) || navCount === 0)) {
      add('warn', `navigation.${extra}Selected`, `给了“${extraLabel[extra] || extra}”的选中态，普通态会用${extra === 'hub' ? '应用自带' : '基底主题'}的图标，两张可能对不上`);
    }
  }
  if (pluginKeys.length > MAX_NAVIGATION_PLUGIN_ICONS) {
    add('error', 'navigation.plugins', `插件页签图标最多 ${MAX_NAVIGATION_PLUGIN_ICONS} 个（现在 ${pluginKeys.length} 个）`, 'nav');
  }
  for (const key of pluginKeys) {
    if (!isNavigationPluginKey(key)) add('error', 'navigation.plugins', `插件页签图标的键“${key}”格式不对`, 'nav');
    const entry = plugins[key] || {};
    if (entry.iconSelected && !entry.icon) {
      add('warn', 'navigation.plugins', `插件页签“${key}”只给了选中态，普通态会用插件自带的图标，两张可能对不上`, 'nav');
    }
    if (!entry.icon && !entry.iconSelected) {
      add('warn', 'navigation.plugins', darkPlugins[key] && (darkPlugins[key].icon || darkPlugins[key].iconSelected)
        ? `插件页签“${key}”只给了深色图标，浅色时用插件自带的图标` : `插件页签“${key}”还没有图标，导出时不写`, 'nav');
    }
  }
  for (const [owner, label] of [['bubble', '气泡边框'], ['bubbleDark', '深色气泡边框'], ['titleBubble', '标题气泡边框'],
    ['titleBubbleDark', '深色标题气泡边框']] as [string, string][]) {
    const bubble = p.parts[owner];
    const frame = bubble && bubble.frame;
    if (!frame) continue;
    const frameAsset = p.assets.get(frame);
    if (frameAsset && frameAsset.ext === 'jpg') add('warn', `${owner}.frame`, `${label}是不透明的 JPG，正文里会露出底色，建议换透明底的 PNG 或 SVG`);
    if (!bubble.frameSlice) add('warn', `${owner}.frame`, `${label}的拉伸区域没调过，会按默认位置拉伸（左右各留图高的 0.6 倍）`);
  }
  // 深色沿用浅色边框、又没开染色时，看浅色边框在深色纸面上是否还看得清（对比度按 3:1 估）。
  const lightBubble = p.parts.bubble || {};
  const darkBubble = p.parts.bubbleDark || {};
  if (lightBubble.frame && !darkBubble.frame && lightBubble.frameTint !== true) {
    const lum = frameLuminance(lightBubble.frame);
    const paper = effective('dark').reader.backgroundColor;
    if (lum >= 0 && isColor(paper, false)) {
      const paperLum = luminance(paper);
      const ratio = (Math.max(lum, paperLum) + 0.05) / (Math.min(lum, paperLum) + 0.05);
      if (ratio < 3) {
        add('warn', 'bubbleDark.frame', `深色模式沿用浅色气泡边框，和深色阅读底色的对比度只有 ${ratio.toFixed(1)}，可能看不清。可以上传深色边框，或打开“染成气泡底色”`);
      }
    }
  }
  // 标题饰图：不透明 JPG 会在纸面上露出方形底色。
  for (const mode of MODES) {
    const head = p.parts[mode] && p.parts[mode].chapterHead;
    const headAsset = head && head.image ? p.assets.get(head.image) : null;
    if (headAsset && headAsset.ext === 'jpg') add('warn', `${mode}.chapterHead.image`, `${LABEL[mode]}标题饰图是不透明的 JPG，标题旁会露出方形底色`);
    const capAsset = head && head.dropCapImage ? p.assets.get(head.dropCapImage) : null;
    if (capAsset && capAsset.ext === 'jpg') add('warn', `${mode}.chapterHead.dropCapImage`, `${LABEL[mode]}首字印章图是不透明的 JPG，纸面上会露出方形底色`);
  }
  // 段评气泡图：不透明 JPG、文字区上下超出太多（可能压到上下行）。
  for (const mode of MODES) {
    const comment = p.parts[mode] && p.parts[mode].commentBubble;
    const image = comment && comment.image;
    if (!image) continue;
    const imageAsset = p.assets.get(image);
    if (imageAsset && imageAsset.ext === 'jpg') add('warn', `${mode}.commentBubble.image`, `${LABEL[mode]}段评气泡图是不透明的 JPG，正文里会露出方形底色`);
    const reach = commentOverhangWarning(commentImageSettingsOf(comment, frameAspect(image)).text);
    if (reach) add('warn', `${mode}.commentBubble.image`, `${LABEL[mode]}段评气泡图：${reach}`);
  }
  const bookCovers = ((p.parts.book && p.parts.book.covers) || []).length;
  const bookCoversDark = ((p.parts.book && p.parts.book.coversDark) || []).length;
  if (bookCovers > 0 && bookCoversDark > 0 && bookCovers !== bookCoversDark) {
    add('warn', 'book.coversDark', `深色封面 ${bookCoversDark} 张、默认封面 ${bookCovers} 张：张数不同时，同一本书切换深浅色会换成另一幅画`);
  }

  for (const { field } of assetFields()) {
    if (!field.k) continue;
    const modes: (Mode | '')[] = field.k.includes('{m}') ? MODES : [''];
    for (const mode of modes) {
      const path = mode ? mp(field.k, mode) : field.k;
      const value = getPath(path);
      const refs: string[] = Array.isArray(value) ? value : (value ? [value] : []);
      for (const ref of refs) {
        const asset = p.assets.get(ref);
        if (!asset) {
          add('error', path, `${ref.substring(7)} 不在素材库里，重新上传或移除这个引用`);
          continue;
        }
        if (field.kinds && !field.kinds.includes(asset.kind) && field.type !== 'covers') add('error', path, `${ref.substring(7)} 的类型不能用在这里`);
        const warn = sizeWarning(field, asset);
        if (warn) add('warn', path, `${ref.substring(7)}：${warn}`);
      }
    }
  }

  const used = usedAssetPaths(p);
  let total = 0;
  for (const ref of used) total += p.assets.get(ref)?.bytes.length || 0;
  if (used.length > MAX_ASSETS) add('error', null, `素材超过 ${MAX_ASSETS} 个（现在 ${used.length} 个）`, 'assets');
  if (total > 78 * 1024 * 1024) add('error', null, `素材合计 ${formatSize(total)}，整包会超过 80 MB`, 'assets');
  return out;
}

/** 格式层报错里的字段路径 → 部件。 */
function sectionOfMessage(message: string): string {
  const rules: [RegExp, string][] = [
    [/parts\.(light|dark)\.colors/, 'colors'], [/parts\.(light|dark)\.reader/, 'reader'], [/parts\.(light|dark)\.(emphasis|commentBubble)|parts\.bubble/, 'emphasis'],
    [/parts\.(light|dark)\.chapterHead/, 'chapterHead'],
    [/ttsPanel/, 'tts'], [/shelfBackdrop/, 'shelfBackdrop'], [/homeBackdrop/, 'homeBackdrop'], [/navigation/, 'nav'], [/parts\.book/, 'book'], [/startup/, 'startup'], [/radius|typography/, 'shape'],
    [/logo|preview/, 'brand'], [/packageId|名称|清单/, 'meta']
  ];
  for (const [pattern, id] of rules) if (pattern.test(message)) return id;
  return 'assets';
}

/** 用应用格式层把整包走一遍；通过返回 null。 */
export async function strictIssue(): Promise<Issue | null> {
  const p = project();
  try {
    const files = await buildFiles(p);
    const theme = JSON.parse(new TextDecoder().decode(files.get('theme.json')));
    if (!theme.parts && !theme.settings) return { level: 'error', section: 'colors', text: '主题还是空的：至少设置一个部件', focus: null };
    await verifyFiles(files);
    return null;
  } catch (error) {
    const text = error instanceof Error ? error.message : String(error);
    return { level: 'error', section: sectionOfMessage(text), text, focus: null };
  }
}

/** 和目标应用有关的提示：两个应用的包格式一样，但内置主题、气泡样式和底栏页签不同。 */
function targetIssues(p: any, add: (level: Issue['level'], focus: string | null, text: string, section?: string) => void): void {
  for (const mode of MODES as Mode[]) {
    for (const key of ['emphasis', 'titleEmphasis']) {
      const style = p.parts[mode] && p.parts[mode][key] && p.parts[mode][key].bubbleStyle;
      const missing = style && style !== 'emphasis' ? bubbleMissingIn(style) : '';
      if (missing) {
        add('warn', `${mode}.${key}.bubbleStyle`, `${mode === 'light' ? '浅色' : '深色'}${key === 'emphasis' ? '正文' : '标题'}强调的气泡样式在${missing}里没有，那边会换成通用样式`);
      }
    }
  }
  const wanxiangIcons = wanxiangNavIconCount();
  if (targetApp() === 'oss' && wanxiangIcons > 0) {
    add('warn', 'navigation.plugins', `包里有 ${wanxiangIcons} 张轻应用或插件页签图标，${APP_LABEL.oss}不显示，只原样保留`, 'nav');
  }
}
