// 生效令牌：包里填了的用包里的，没填的回退到基底主题（规则与 ThemePackRegistry 拼装主题时一致）。
import data from '../core/builtinThemes.json';
import { S, project, type Mode } from './state.ts';
import { appsNote, availableInTarget, missingApps } from './target.ts';
import {
  bubbleFor, chapterHeadFor, commentBubbleFor, normalizeCommentBubble, normalizeOrnamentInset, normalizeOrnamentScale, titleBubbleFor,
  type ThemePackageChapterHead, type ThemePackageCommentBubble
} from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';

export interface BaseVariant {
  colors: Record<string, string>;
  reader: { backgroundColor: string; hasArtwork: boolean; textColor: string; subTextColor: string; contentTone: string };
  emphasis: { mode: string; bubbleStyle: string; color: string; textColor: string };
}

export interface BaseTheme {
  id: string;
  name: string;
  fontFamily: string;
  iconPack: string;
  /** 免费主题：导入的人一定有，作基底不会被换掉。 */
  free?: boolean;
  /** 底栏只显示图标（包里没给导航图标时沿用）。 */
  iconsOnly?: boolean;
  /** 没有插画的部件：分组文件夹、启动封面、听书面板。 */
  noArt?: ('folder' | 'startup' | 'tts')[];
  light: BaseVariant;
  dark: BaseVariant;
  radius: Record<string, number>;
  /** 哪些应用内置了这套主题（oss 开源轻页、wanxiang 万象轻页）。 */
  apps: string[];
}

export const THEMES: BaseTheme[] = (data as any).themes;
export const BUBBLES: { id: string; label: string; apps: string[] }[] = (data as any).bubbles;
export const GENERIC_BUBBLES = ['qq-soft', 'qq-solid', 'capsule', 'paper', 'neon'];
/** 不能作基底的主题：曜金藏书、星穹御藏是终身超级会员领取型（应用里的“超级会员专属”分组），不面向主题作者。 */
export const BASE_EXCLUDED = ['obsidian-archive', 'celestial-vault'];

/** 基底主题下拉：默认主题在前；付费主题导入者没有时，应用把基底换回默认主题。只列目标应用（两者通用时两个应用都）内置的主题。 */
export function baseThemeOptions(): [string, string][] {
  return THEMES.filter((t) => !BASE_EXCLUDED.includes(t.id) && availableInTarget(t.apps))
    .map((t) => [t.id, t.free ? `${t.name}（免费，所有人都能用）` : `${t.name}（导入者需拥有）`] as [string, string]);
}

/** 气泡样式下拉：只列目标应用里有的。 */
export function bubbleOptions(): [string, string][] {
  return BUBBLES.filter((b) => availableInTarget(b.apps)).map((b) => [b.id, b.label] as [string, string]);
}

/** 基底主题在目标应用里缺哪些应用（空串表示都有）。 */
export function themeMissingIn(id: string): string {
  const theme = THEMES.find((t) => t.id === id);
  return theme ? missingApps(theme.apps) : '';
}

export function bubbleMissingIn(id: string): string {
  const bubble = BUBBLES.find((b) => b.id === id);
  return bubble ? missingApps(bubble.apps) : '';
}

/** 下拉里出现不可选的值时的说明文字，如“月下鹤（仅开源轻页）”。 */
export function optionFallbackLabel(id: string): string {
  const theme = THEMES.find((t) => t.id === id);
  if (theme) return `${theme.name}（${appsNote(theme.apps) || '不可选'}）`;
  const bubble = BUBBLES.find((b) => b.id === id);
  if (bubble) return `${bubble.label}（${appsNote(bubble.apps) || '不可选'}）`;
  return `${id}（不可选）`;
}

export function baseTheme(): BaseTheme {
  const id = S.project ? S.project.manifest.baseTheme : '';
  return THEMES.find((t) => t.id === id) || THEMES[0];
}

export function themeName(id: string): string {
  const theme = THEMES.find((t) => t.id === id);
  return theme ? theme.name : id;
}

export function bubbleLabel(id: string): string {
  const bubble = BUBBLES.find((b) => b.id === id);
  return bubble ? bubble.label : id;
}

const filled = (record: any): Record<string, any> => {
  const out: Record<string, any> = {};
  for (const [key, value] of Object.entries(record || {})) if (value !== '' && value !== null && value !== undefined) out[key] = value;
  return out;
};

export const ttsComplete = (t: any): boolean => !!(t && t.artwork && t.skyColor && t.surfaceColor && t.glowColor);

export interface Effective {
  mode: Mode;
  c: Record<string, string>;
  reader: {
    backgroundColor: string; textColor: string; subTextColor: string; contentTone: string;
    /** pack：包里的角饰/整图；base-art：沿用基底主题的背景素材（编辑器里画占位）；none：只有底色。 */
    source: 'pack' | 'base-art' | 'none';
    mode: string; leading: string; trailing: string; image: string; imageFit: string;
    /** 左上、右下角饰各自的大小倍数，格式层夹在 0.5–3。 */
    leadingScale: number; trailingScale: number;
    /** 左上、右下角饰各自的边距倍数，格式层夹在 0–3，0 是贴边。 */
    leadingInset: number; trailingInset: number;
  };
  e: { mode: string; bubble: 'pack' | string; color: string; textColor: string };
  /** 这个模式实际用的包内气泡（端饰、边框按项补上另一种模式的，同应用的 bubbleFor）；没有时为 null。 */
  b: any | null;
  /** 这个模式的段评气泡设置（气泡图、角标图只给了一种模式时两种都用，同应用 commentBubbleFor），字段为空表示沿用气泡样式。 */
  comment: ThemePackageCommentBubble;
  /** 这个模式的标题强调（mode 为空表示不设置）与标题气泡（按 titleBubbleFor 补齐另一种模式的）。 */
  title: { mode: string; bubbleStyle: string; color: string; textColor: string };
  tb: any | null;
  /** 这个模式的章首装饰（饰图只给了一种模式时两种都用，同应用 chapterHeadFor）；没有时为 null。 */
  head: ThemePackageChapterHead | null;
  radius: Record<string, number>;
  tts: any | null;
  startup: any | null;
}

export function effective(mode: Mode): Effective {
  const p = project().parts;
  const base = baseTheme();
  const bv = base[mode];
  const v = p[mode] || {};
  const c = { ...bv.colors, ...filled(v.colors) };
  const r = filled(v.reader);
  let bgMode = r.backgroundMode || (r.image ? 'image' : (r.leading || r.trailing ? 'ornaments' : ''));
  let source: Effective['reader']['source'];
  if (bgMode === 'ornaments' || bgMode === 'image') source = 'pack';
  else if (bgMode === 'none') source = 'none';
  else source = bv.reader.hasArtwork ? 'base-art' : 'none';
  if (!bgMode) bgMode = source === 'base-art' ? 'ornaments' : 'none';
  const reader = {
    backgroundColor: r.backgroundColor || bv.reader.backgroundColor,
    textColor: r.textColor || bv.reader.textColor,
    subTextColor: r.subTextColor || bv.reader.subTextColor,
    contentTone: r.contentTone || bv.reader.contentTone,
    source, mode: bgMode, leading: r.leading || '', trailing: r.trailing || '', image: r.image || '', imageFit: r.imageFit || 'cover',
    leadingScale: normalizeOrnamentScale(typeof v.reader?.leadingScale === 'number' ? v.reader.leadingScale : 1),
    trailingScale: normalizeOrnamentScale(typeof v.reader?.trailingScale === 'number' ? v.reader.trailingScale : 1),
    leadingInset: normalizeOrnamentInset(v.reader?.leadingInset),
    trailingInset: normalizeOrnamentInset(v.reader?.trailingInset)
  };
  const em = filled(v.emphasis);
  const b = bubbleFor(p, mode === 'dark');
  const packBubble = !!b;
  const e = {
    mode: em.mode || bv.emphasis.mode,
    bubble: packBubble ? 'pack' : (em.bubbleStyle || bv.emphasis.bubbleStyle),
    color: em.color || bv.emphasis.color,
    textColor: em.textColor || bv.emphasis.textColor
  };
  const radius = { ...base.radius };
  for (const [key, value] of Object.entries(p.radius || {})) if (typeof value === 'number') radius[key] = value;
  const other: Mode = mode === 'light' ? 'dark' : 'light';
  const tts = ttsComplete(p.ttsPanel && p.ttsPanel[mode]) ? p.ttsPanel[mode]
    : (ttsComplete(p.ttsPanel && p.ttsPanel[other]) ? p.ttsPanel[other] : null);
  const startup = p.startup && p.startup[mode] && p.startup[mode].image ? p.startup[mode]
    : (p.startup && p.startup[other] && p.startup[other].image ? p.startup[other] : null);
  const comment = commentBubbleFor(p, mode === 'dark') || normalizeCommentBubble(v.commentBubble);
  const te = filled(v.titleEmphasis);
  const title = { mode: te.mode || '', bubbleStyle: te.bubbleStyle || '', color: te.color || '', textColor: te.textColor || '' };
  const tb = titleBubbleFor(p, mode === 'dark');
  const head = chapterHeadFor(p, mode === 'dark');
  return { mode, c, reader, e, b, comment, title, tb, head, radius, tts, startup };
}

/** 字段的基底值，用作输入框里“沿用 …”的提示。 */
export function baseValue(path: string): any {
  const keys = path.split('.');
  const base = baseTheme();
  if ((keys[0] === 'light' || keys[0] === 'dark') && keys.length === 3) {
    const variant = base[keys[0] as Mode];
    if (keys[1] === 'colors') return variant.colors[keys[2]];
    if (keys[1] === 'reader') return (variant.reader as any)[keys[2]];
    if (keys[1] === 'emphasis') {
      if (keys[2] === 'color' || keys[2] === 'textColor') return (variant.emphasis as any)[keys[2]];
    }
  }
  if (keys[0] === 'radius') return base.radius[keys[1]];
  return '';
}
