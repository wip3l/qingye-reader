import { ThemeAccessPolicy } from '../../account/ThemeAccessPolicy';
import { ReaderFontWeight } from '../../core/reader/ReaderFontWeight';
import { ReaderParagraphIndentOverride } from '../../core/reader/ReaderParagraphIndent';
import { HexColor } from '../../utils/HexColor';
import { isPackThemeId, TITLE_BUBBLE_SAME_AS_EMPHASIS } from '../../theme/share/ThemePackageFormat';
import { ThemeTitleEmphasisTokens } from '../../theme/ThemeModels';
import { ReaderDialogueMatcher } from '../../core/reader/ReaderDialogueMatcher';
import { ReaderRegexRuleHits, ReaderRuleMatchSpec } from '../../core/reader/ReaderRegexRuleHits';

export class ReaderRegexFontRule {
  id: string = '';
  name: string = '';
  /** 正则表达式。智能对话规则也存一条（ReaderDialogueMatcher.FALLBACK_PATTERN），给读不懂 matcher 的旧版本用。 */
  pattern: string = '';
  /** 匹配方式：空为正则表达式，dialogue 为智能对话（见 ReaderDialogueMatcher）。 */
  matcher: string = '';
  /** 智能对话的三个开关：跨段对话、纠正写反的引号、短引号不算对话。 */
  dialogueCrossParagraph: boolean = true;
  /**
   * 跨段方式（ReaderDialogueCrossMode）：off 不跨段、next 下段引号开头、close 到收引号为止。
   * dialogueCrossParagraph 跟着它存（off 为 false），旧版本只认那个开关；没有这个字段的旧规则按开关换算。
   */
  dialogueCrossMode: string = 'close';
  /** 正则表达式的跨段落匹配：分段不再挡住正则，一处命中最多跨 12 段。没有这个字段的旧规则按关。 */
  regexCrossParagraph: boolean = false;
  dialogueFixQuotes: boolean = true;
  dialogueSkipShort: boolean = false;
  /** 命中范围里允许其他规则再上色（如对话里的人名），里层只换文字颜色和粗细；没有这个字段的旧规则按关。 */
  nestOthers: boolean = false;
  /** 停用的规则保留位置和设置，但阅读页与各处预览都跳过它、不占位置；没有这个字段的旧规则按启用。 */
  enabled: boolean = true;
  fontMode: string = 'global';
  fontFamily: string = '';
  fontSize: number = 20;
  fontWeight: number = 400;
  /** 作用范围，见 ReaderRegexScope；没有这个字段的旧规则按“全部”。 */
  scope: string = 'all';
  /** 以命中文字开头的段落的段首缩进字符数（0～4）；-1 跟随全局。只对范围含正文的规则有效。 */
  paragraphIndent: number = -1;
  emphasisMode: string = 'inherit';
  bubbleStyleId: string = 'inherit';
  emphasisColor: string = '';
  customTextColorEnabled: boolean = false;
  customTextColor: string = '';
  customHighlightEnabled: boolean = false;
  customHighlightColor: string = '';
  customBubbleEnabled: boolean = false;
  customBubbleColor: string = '';
  /** 上面三种颜色在深色模式下各另存一份；空着时深色模式也用上面那份。没有这些字段的旧规则同样按空处理。 */
  customTextColorDark: string = '';
  customHighlightColorDark: string = '';
  customBubbleColorDark: string = '';
  // Kept in schema v2 so older installations can still read a compatible rule.
  highlightColorEnabled: boolean = false;
  shadowColor: string = '';
  expanded: boolean = true;
}

/**
 * 正则规则的作用范围：全部、只在章节标题里、只在正文里。阅读页和设置页预览都用 accepts 判断一次命中算不算数。
 * 标题强调画出来时标题仍归标题强调，规则在标题里不显示。
 */
export class ReaderRegexScope {
  static readonly ALL: string = 'all';
  static readonly TITLE: string = 'title';
  static readonly BODY: string = 'body';
  static readonly IDS: string[] = ['all', 'title', 'body'];
  static readonly LABELS: string[] = ['全部', '仅标题', '仅正文'];

  static normalize(scope: string): string {
    return scope === ReaderRegexScope.TITLE || scope === ReaderRegexScope.BODY ? scope : ReaderRegexScope.ALL;
  }

  static index(scope: string): number {
    return Math.max(0, ReaderRegexScope.IDS.indexOf(ReaderRegexScope.normalize(scope)));
  }

  static includesTitle(scope: string): boolean {
    return ReaderRegexScope.normalize(scope) !== ReaderRegexScope.BODY;
  }

  static includesBody(scope: string): boolean {
    return ReaderRegexScope.normalize(scope) !== ReaderRegexScope.TITLE;
  }

  /** 规则列表里规则名后面的标注；全部时不标。 */
  static badge(scope: string): string {
    const value = ReaderRegexScope.normalize(scope);
    return value === ReaderRegexScope.TITLE ? '标题' : value === ReaderRegexScope.BODY ? '正文' : '';
  }

  /** titles 是各标题块在显示文本里的 [起, 止) 区间。仅标题要求命中整个落在一个标题里，仅正文要求不碰标题。 */
  static accepts(scope: string, start: number, end: number, titles: number[][]): boolean {
    return ReaderRegexRuleHits.scopeAccepts(ReaderRegexScope.normalize(scope), start, end, titles);
  }
}

/** 智能对话的跨段方式。 */
export class ReaderDialogueCrossMode {
  static readonly OFF: string = 'off';
  static readonly NEXT: string = 'next';
  static readonly CLOSE: string = 'close';
  static readonly IDS: string[] = ['off', 'next', 'close'];
  static readonly LABELS: string[] = ['不跨段', '下段引号开头', '到收引号为止'];

  /** 旧开关关着时一律不跨段（旧版本改过开关、新字段没跟上的也算）；开着时没写方式的按“下段引号开头”。 */
  static resolve(mode: string, crossParagraph: boolean): string {
    if (!crossParagraph) return ReaderDialogueCrossMode.OFF;
    return mode === ReaderDialogueCrossMode.NEXT || mode === ReaderDialogueCrossMode.CLOSE ? mode :
      ReaderDialogueCrossMode.NEXT;
  }

  static index(mode: string): number {
    return Math.max(0, ReaderDialogueCrossMode.IDS.indexOf(mode));
  }
}

export class ReaderRegexFontRulesData {
  schemaVersion: number = 3;
  rules: ReaderRegexFontRule[] = [];
}

export class ReaderRegexLegacySettings {
  pattern: string = '';
  fontMode: string = 'global';
  fontFamily: string = '';
  fontSize: number = 20;
  fontWeight: number = 400;
  shadowColor: string = '';
}

export class ReaderRegexFontCodec {
  static readonly SCHEMA_VERSION: number = 3;
  /** 以前“新建 › 对话”填的正则。 */
  static readonly LEGACY_DIALOGUE_PATTERN: string = '“[^”\\n]*”|「[^」\\n]*」|『[^』\\n]*』|"[^"\\n]*"';

  /** 改成智能对话：开关取默认，正则换成兜底正则，对话里显示其他规则。 */
  static makeDialogue(rule: ReaderRegexFontRule): void {
    rule.matcher = ReaderRegexRuleHits.DIALOGUE;
    rule.pattern = ReaderDialogueMatcher.FALLBACK_PATTERN;
    rule.dialogueCrossParagraph = true;
    rule.dialogueCrossMode = ReaderDialogueCrossMode.CLOSE;
    rule.dialogueFixQuotes = true;
    rule.dialogueSkipShort = false;
    rule.nestOthers = true;
  }

  static isDialogue(rule: ReaderRegexFontRule): boolean {
    return ReaderRegexRuleHits.isDialogue(rule.matcher);
  }

  /** 规则能不能找命中：智能对话总能，正则要填了才算。 */
  static isMatchable(rule: ReaderRegexFontRule): boolean {
    return ReaderRegexFontCodec.isDialogue(rule) || !!(rule.pattern || '').trim();
  }

  /** 拷出找命中要用的部分，交给 ReaderRegexRuleHits.collect；下标和 rules 一一对应。 */
  static matchSpecs(rules: ReaderRegexFontRule[]): ReaderRuleMatchSpec[] {
    return rules.map((rule: ReaderRegexFontRule): ReaderRuleMatchSpec => {
      const spec = new ReaderRuleMatchSpec();
      spec.pattern = rule.pattern;
      spec.matcher = rule.matcher;
      spec.scope = ReaderRegexScope.normalize(rule.scope);
      spec.nestOthers = rule.nestOthers;
      const crossMode = ReaderDialogueCrossMode.resolve(rule.dialogueCrossMode, rule.dialogueCrossParagraph);
      spec.dialogue.crossParagraph = crossMode !== ReaderDialogueCrossMode.OFF;
      spec.dialogue.crossToClose = crossMode === ReaderDialogueCrossMode.CLOSE;
      spec.crossParagraph = rule.regexCrossParagraph;
      spec.dialogue.fixQuotes = rule.dialogueFixQuotes;
      spec.dialogue.skipShort = rule.dialogueSkipShort;
      return spec;
    });
  }

  static decode(raw: string, legacy: ReaderRegexLegacySettings | null = null): ReaderRegexFontRule[] {
    const text = (raw || '').trim();
    if (text) {
      try {
        const parsed = JSON.parse(text) as ReaderRegexFontRulesData | ReaderRegexFontRule[];
        if (Array.isArray(parsed)) {
          return ReaderRegexFontCodec.cleanRules(parsed as ReaderRegexFontRule[]);
        }
        const data = parsed as ReaderRegexFontRulesData;
        if (data && Array.isArray(data.rules)) {
          return ReaderRegexFontCodec.cleanRules(data.rules);
        }
      } catch (_) {
      }
    }
    if (legacy && (legacy.pattern || '').trim()) {
      const rule = new ReaderRegexFontRule();
      rule.id = ReaderRegexFontCodec.newRuleId();
      rule.name = '正则规则';
      rule.pattern = legacy.pattern;
      rule.fontMode = ReaderRegexFontCodec.normalizeFontMode(legacy.fontMode);
      rule.fontFamily = legacy.fontFamily || '';
      rule.fontSize = ReaderRegexFontCodec.normalizeFontSize(legacy.fontSize);
      rule.emphasisMode = (legacy.shadowColor || '').trim() ? 'custom' : 'none';
      rule.emphasisColor = (legacy.shadowColor || '').trim();
      rule.customHighlightEnabled = rule.emphasisMode === 'custom';
      rule.customHighlightColor = rule.emphasisColor;
      rule.highlightColorEnabled = rule.customHighlightEnabled;
      rule.shadowColor = rule.emphasisColor;
      return [rule];
    }
    return [];
  }

  static encode(rules: ReaderRegexFontRule[]): string {
    const data = new ReaderRegexFontRulesData();
    data.schemaVersion = ReaderRegexFontCodec.SCHEMA_VERSION;
    data.rules = ReaderRegexFontCodec.cleanRules(rules);
    for (const rule of data.rules) {
      ReaderRegexFontCodec.syncLegacyFields(rule);
    }
    return JSON.stringify(data);
  }

  static cleanRules(source: ReaderRegexFontRule[]): ReaderRegexFontRule[] {
    const result: ReaderRegexFontRule[] = [];
    for (const item of source) {
      if (!item) {
        continue;
      }
      const rule = new ReaderRegexFontRule();
      rule.id = item.id || ReaderRegexFontCodec.newRuleId();
      rule.name = (item.name || '正则规则').trim();
      rule.pattern = (item.pattern || '').trim();
      rule.matcher = ReaderRegexRuleHits.isDialogue(item.matcher) ? ReaderRegexRuleHits.DIALOGUE : '';
      rule.dialogueCrossParagraph = item.dialogueCrossParagraph !== false;
      rule.dialogueCrossMode = ReaderDialogueCrossMode.resolve(item.dialogueCrossMode, rule.dialogueCrossParagraph);
      rule.dialogueCrossParagraph = rule.dialogueCrossMode !== ReaderDialogueCrossMode.OFF;
      rule.regexCrossParagraph = item.regexCrossParagraph === true;
      rule.dialogueFixQuotes = item.dialogueFixQuotes !== false;
      rule.dialogueSkipShort = item.dialogueSkipShort === true;
      rule.nestOthers = item.nestOthers === true;
      // 以前“新建 › 对话”建的正则一字没改过的，换成智能对话：只多处理几种写法，原来能上色的照样上色。
      if (!rule.matcher && item.matcher === undefined && rule.pattern === ReaderRegexFontCodec.LEGACY_DIALOGUE_PATTERN) {
        ReaderRegexFontCodec.makeDialogue(rule);
      }
      rule.enabled = item.enabled !== false;
      rule.fontMode = ReaderRegexFontCodec.normalizeFontMode(item.fontMode);
      rule.fontFamily = item.fontFamily || '';
      rule.fontSize = ReaderRegexFontCodec.normalizeFontSize(item.fontSize);
      rule.fontWeight = ReaderFontWeight.normalize(item.fontWeight);
      rule.scope = ReaderRegexScope.normalize(item.scope);
      rule.paragraphIndent = ReaderRegexFontCodec.normalizeParagraphIndent(item.paragraphIndent);
      const legacyEmphasisMode = (item.emphasisMode || '').trim();
      rule.emphasisMode = ReaderRegexFontCodec.normalizeEmphasisMode(
        item.emphasisMode,
        item.highlightColorEnabled === true
      );
      rule.bubbleStyleId = ReaderRegexFontCodec.normalizeBubbleStyleId(item.bubbleStyleId);
      rule.emphasisColor = ((item.emphasisColor || item.shadowColor) || '').trim();
      rule.customTextColorEnabled = item.customTextColorEnabled === true || legacyEmphasisMode === 'text';
      rule.customTextColor = (item.customTextColor ||
        (legacyEmphasisMode === 'text' ? rule.emphasisColor : '')).trim();
      rule.customHighlightEnabled = item.customHighlightEnabled === true || legacyEmphasisMode === 'highlight';
      rule.customHighlightColor = (item.customHighlightColor ||
        (legacyEmphasisMode === 'highlight' ? rule.emphasisColor : '')).trim();
      rule.customBubbleEnabled = item.customBubbleEnabled === true || legacyEmphasisMode === 'bubble';
      rule.customBubbleColor = (item.customBubbleColor ||
        (legacyEmphasisMode === 'bubble' ? rule.emphasisColor : '')).trim();
      rule.customTextColorDark = ReaderRegexFontCodec.colorText(item.customTextColorDark);
      rule.customHighlightColorDark = ReaderRegexFontCodec.colorText(item.customHighlightColorDark);
      rule.customBubbleColorDark = ReaderRegexFontCodec.colorText(item.customBubbleColorDark);
      if (legacyEmphasisMode === 'text' || legacyEmphasisMode === 'highlight' || legacyEmphasisMode === 'bubble') {
        rule.emphasisMode = 'custom';
      }
      rule.highlightColorEnabled = item.highlightColorEnabled === true;
      rule.shadowColor = (item.shadowColor || rule.emphasisColor).trim();
      rule.expanded = item.expanded !== false;
      ReaderRegexFontCodec.syncLegacyFields(rule);
      result.push(rule);
    }
    return result;
  }

  /** 参与匹配的规则（去掉停用的），保持原顺序。 */
  static activeRules(rules: ReaderRegexFontRule[]): ReaderRegexFontRule[] {
    return rules.filter((rule: ReaderRegexFontRule): boolean => rule.enabled !== false);
  }

  static cloneRule(source: ReaderRegexFontRule): ReaderRegexFontRule {
    const rules = ReaderRegexFontCodec.cleanRules([source]);
    return rules.length > 0 ? rules[0] : new ReaderRegexFontRule();
  }

  static normalizeEmphasisMode(mode: string, legacyEnabled: boolean = false): string {
    const value = (mode || '').trim();
    // theme 只出现在标题强调里：跟随主题设的标题强调（见 ReaderTitleEmphasis）。
    if (value === 'inherit' || value === 'none' || value === 'custom' || value === ReaderTitleEmphasis.THEME) {
      return value;
    }
    if (value === 'text' || value === 'highlight' || value === 'bubble' || value === 'accent') {
      return 'custom';
    }
    return legacyEnabled ? 'highlight' : 'none';
  }

  static normalizeResolvedEmphasisMode(mode: string): string {
    const value = (mode || '').trim();
    if (value === 'text' || value === 'highlight' || value === 'bubble' || value === 'custom') {
      return value;
    }
    return 'none';
  }

  static normalizeBubbleStyleId(styleId: string): string {
    const value = (styleId || '').trim();
    // 主题包自带的气泡：pack:<packageId>。包没装时由 ThemeAccessPolicy.accessibleBubbleStyle 换成可用样式。
    if (isPackThemeId(value)) {
      return value;
    }
    if (value === 'inherit' || value === 'qq-soft' || value === 'qq-solid' || value === 'capsule' ||
      value === 'paper' || value === 'neon' || value === 'classic-glass' || value === 'warm-scroll' ||
      value === 'forest-dew' || value === 'ink-brush' || value === 'neon-pulse' || value === 'strawberry-ribbon' ||
      value === 'crimson-stamp' || value === 'celadon-slip' || value === 'rose-frame' ||
      value === 'moon-halo' || value === 'sword-talisman' || value === 'qingluan-jade' ||
      value === 'pipi-soft-paw' || value === 'mecha-comm' || value === 'starwish-ribbon' ||
      value === 'pencil-mark' || value === 'gilded-orbit' || value === 'harbor-postcard' ||
      value === 'celestial-orbit') {
      return value;
    }
    // Compatibility with early theme drafts.
    if (value === 'soft' || value === 'mist') {
      return 'qq-soft';
    }
    if (value === 'ink') {
      return 'qq-solid';
    }
    return 'inherit';
  }

  static normalizeResolvedBubbleStyleId(styleId: string): string {
    const value = ReaderRegexFontCodec.normalizeBubbleStyleId(styleId);
    return value === 'inherit' ? 'qq-soft' : value;
  }

  private static colorText(value: string): string {
    return typeof value === 'string' ? value.trim() : '';
  }

  /** 按深浅模式取规则的自定义颜色：深色模式另存了就用另存的，否则用浅色那份。 */
  static customTextColor(rule: ReaderRegexFontRule, dark: boolean): string {
    return (dark && rule.customTextColorDark.trim() ? rule.customTextColorDark : rule.customTextColor).trim();
  }

  static customHighlightColor(rule: ReaderRegexFontRule, dark: boolean): string {
    return (dark && rule.customHighlightColorDark.trim() ? rule.customHighlightColorDark :
      rule.customHighlightColor).trim();
  }

  static customBubbleColor(rule: ReaderRegexFontRule, dark: boolean): string {
    return (dark && rule.customBubbleColorDark.trim() ? rule.customBubbleColorDark : rule.customBubbleColor).trim();
  }

  static normalizeParagraphIndent(value: number): number {
    return typeof value === 'number' && Number.isFinite(value) && value >= 0 ? Math.min(4, Math.round(value)) : -1;
  }

  /** 各规则另设的段首缩进，按规则顺序；交给 ReaderParagraphIndentMatcher。 */
  static indentOverrides(rules: ReaderRegexFontRule[]): ReaderParagraphIndentOverride[] {
    const result: ReaderParagraphIndentOverride[] = [];
    for (const rule of rules) {
      if (rule.enabled === false || rule.paragraphIndent < 0 || !ReaderRegexFontCodec.isMatchable(rule) ||
        !ReaderRegexScope.includesBody(rule.scope)) continue;
      const item = new ReaderParagraphIndentOverride();
      // 智能对话：段落以引号开头就算。
      item.pattern = ReaderRegexFontCodec.isDialogue(rule) ? ReaderDialogueMatcher.LEADING_PATTERN : rule.pattern;
      item.indent = rule.paragraphIndent;
      result.push(item);
    }
    return result;
  }

  static normalizeFontMode(mode: string): string {
    return mode === 'system' || mode === 'custom' ? mode : 'global';
  }

  static normalizeFontSize(value: number): number {
    return Math.max(14, Math.min(Math.round(value || 20), 50));
  }

  static syncLegacyFields(rule: ReaderRegexFontRule): void {
    const mode = ReaderRegexFontCodec.normalizeEmphasisMode(rule.emphasisMode, rule.highlightColorEnabled);
    rule.emphasisMode = mode;
    rule.bubbleStyleId = ReaderRegexFontCodec.normalizeBubbleStyleId(rule.bubbleStyleId);
    rule.customTextColor = (rule.customTextColor || '').trim();
    rule.customHighlightColor = (rule.customHighlightColor || '').trim();
    rule.customBubbleColor = (rule.customBubbleColor || '').trim();
    rule.customTextColorDark = (rule.customTextColorDark || '').trim();
    rule.customHighlightColorDark = (rule.customHighlightColorDark || '').trim();
    rule.customBubbleColorDark = (rule.customBubbleColorDark || '').trim();
    rule.emphasisColor = (rule.customHighlightColor || rule.customBubbleColor || rule.customTextColor ||
      rule.emphasisColor || rule.shadowColor || '').trim();
    rule.highlightColorEnabled = mode === 'custom' &&
      (rule.customHighlightEnabled || rule.customBubbleEnabled);
    rule.shadowColor = rule.emphasisColor;
  }

  static newRuleId(): string {
    return `rule_${Date.now()}_${Math.floor(Math.random() * 100000)}`;
  }
}

export class ReaderRegexEmphasisContext {
  inheritedMode: string = 'none';
  inheritedBubbleStyleId: string = 'qq-soft';
  inheritedColor: string = '';
  inheritedTextColor: string = '';
  accentColor: string = '#007DFF';
  surfaceColor: string = '#FFFFFF';
  normalTextColor: string = '#1F1F1F';
  darkMode: boolean = false;
}

/** 一次标题强调要用的规则和上下文（交给 ReaderRegexBubbleStyleResolver.resolve）。 */
export class ReaderTitleEmphasisPlan {
  rule: ReaderRegexFontRule;
  context: ReaderRegexEmphasisContext;

  constructor(rule: ReaderRegexFontRule, context: ReaderRegexEmphasisContext) {
    this.rule = rule;
    this.context = context;
  }
}

/**
 * 标题强调的四个选项：theme 跟随主题设的标题强调（主题没设时标题沿用正则效果）、inherit 同正文强调、
 * none 无强调、custom 自定义。阅读页和各处预览都走这里，保证同一套结果。
 */
export class ReaderTitleEmphasis {
  static readonly THEME: string = 'theme';

  /** 不画标题强调（标题沿用正则规则的效果）时返回 null。 */
  static plan(rule: ReaderRegexFontRule, themeTitle: ThemeTitleEmphasisTokens | null,
    base: ReaderRegexEmphasisContext): ReaderTitleEmphasisPlan | null {
    const mode = (rule.emphasisMode || '').trim();
    if (mode === 'none') return null;
    if (mode !== ReaderTitleEmphasis.THEME) return new ReaderTitleEmphasisPlan(rule, base);
    const themeMode = themeTitle ? (themeTitle.mode || '').trim() : '';
    if (!themeTitle || (themeMode !== 'text' && themeMode !== 'highlight' && themeMode !== 'bubble')) return null;
    const context = new ReaderRegexEmphasisContext();
    context.inheritedMode = themeMode;
    const style = (themeTitle.bubbleStyle || '').trim();
    context.inheritedBubbleStyleId = !style || style === TITLE_BUBBLE_SAME_AS_EMPHASIS ? base.inheritedBubbleStyleId : style;
    context.inheritedColor = themeTitle.color || base.inheritedColor;
    context.inheritedTextColor = themeTitle.textColor || base.inheritedTextColor;
    // 主题给“仅文字色”标题明确填了文字色就照填的用，不再按对比度退回底色。
    if (themeMode === 'text' && themeTitle.textColor) context.inheritedColor = themeTitle.textColor;
    context.accentColor = base.accentColor;
    context.surfaceColor = base.surfaceColor;
    context.normalTextColor = base.normalTextColor;
    context.darkMode = base.darkMode;
    const follow = ReaderRegexFontCodec.cloneRule(rule);
    follow.emphasisMode = 'inherit';
    follow.bubbleStyleId = 'inherit';
    return new ReaderTitleEmphasisPlan(follow, context);
  }

  /** 设置页“跟随主题”下面那行：当前主题给标题设了什么。 */
  static describe(themeTitle: ThemeTitleEmphasisTokens | null): string {
    const mode = themeTitle ? (themeTitle.mode || '').trim() : '';
    if (mode === 'text') return '当前主题：仅文字色';
    if (mode === 'highlight') return '当前主题：高亮底色';
    if (mode === 'bubble') return '当前主题：气泡';
    if (mode === 'none') return '当前主题：标题不强调';
    return '当前主题没有设置，标题保持原样';
  }
}

export class ReaderResolvedRegexEmphasis {
  mode: string = 'none';
  bubbleStyleId: string = 'qq-soft';
  emphasisColor: string = '#007DFF';
  backgroundEnabled: boolean = false;
  bubbleDecorationEnabled: boolean = false;
  backgroundColor: string = '#00000000';
  textColor: string = '#1F1F1F';
  radiusTopLeft: number = 0;
  radiusTopRight: number = 0;
  radiusBottomLeft: number = 0;
  radiusBottomRight: number = 0;
  textShadowRadius: number = 0;
  textShadowColor: string = '#00000000';
  textShadowOffsetX: number = 0;
  textShadowOffsetY: number = 0;
  textShadows: ShadowOptions[] = [];
  decorationEnabled: boolean = false;
  decorationStyleId: string = 'solid';
  decorationColor: string = '#00000000';
}

export class ReaderRegexBubbleStyleResolver {
  static resolve(rule: ReaderRegexFontRule | null, context: ReaderRegexEmphasisContext,
    enforceThemeAccess: boolean = true): ReaderResolvedRegexEmphasis {
    const result = new ReaderResolvedRegexEmphasis();
    const configuredMode = rule ? ReaderRegexFontCodec.normalizeEmphasisMode(
      rule.emphasisMode,
      rule.highlightColorEnabled
    ) : 'inherit';
    result.mode = configuredMode === 'inherit' ?
      ReaderRegexFontCodec.normalizeResolvedEmphasisMode(context.inheritedMode) : configuredMode;
    const configuredStyle = rule ? ReaderRegexFontCodec.normalizeBubbleStyleId(rule.bubbleStyleId) : 'inherit';
    // "Follow theme" is atomic: mode, bubble shape, ornaments and theme color
    // all come from the active theme, regardless of stale rule-level fields.
    // A rule-level bubble style is considered only after the user explicitly
    // switches the emphasis mode to "custom".
    result.bubbleStyleId = configuredMode === 'inherit' || configuredStyle === 'inherit' ?
      ReaderRegexFontCodec.normalizeResolvedBubbleStyleId(context.inheritedBubbleStyleId) : configuredStyle;
    if (enforceThemeAccess) {
      result.bubbleStyleId = ThemeAccessPolicy.accessibleBubbleStyle(
        result.bubbleStyleId,
        ReaderRegexFontCodec.normalizeResolvedBubbleStyleId(context.inheritedBubbleStyleId)
      );
    }
    // A rule that follows the theme must inherit the theme color as well as its
    // bubble shape. Legacy shadowColor values otherwise make the reader differ
    // from the exact preview shown on the theme card.
    const configuredColor = rule && configuredMode !== 'inherit' ?
      (rule.emphasisColor || rule.shadowColor || '').trim() : '';
    result.emphasisColor = ReaderRegexBubbleStyleResolver.normalizeColor(
      configuredColor || context.inheritedColor || context.accentColor,
      context.accentColor
    );
    result.textColor = ReaderRegexBubbleStyleResolver.normalizeColor(
      context.normalTextColor,
      context.darkMode ? '#F2F3F5' : '#1F1F1F'
    );

    if (result.mode === 'custom' && rule) {
      const dark = context.darkMode;
      const bubbleColor = ReaderRegexBubbleStyleResolver.normalizeColor(
        ReaderRegexFontCodec.customBubbleColor(rule, dark) || context.inheritedColor || context.accentColor,
        context.accentColor
      );
      const highlightColor = ReaderRegexBubbleStyleResolver.normalizeColor(
        ReaderRegexFontCodec.customHighlightColor(rule, dark) || context.inheritedColor || context.accentColor,
        context.accentColor
      );
      const textColor = ReaderRegexBubbleStyleResolver.normalizeColor(
        ReaderRegexFontCodec.customTextColor(rule, dark) || context.inheritedTextColor || context.accentColor,
        context.accentColor
      );
      // Custom mode is opt-in: when every custom effect is disabled, keep the
      // matched text visually unchanged instead of falling back to the theme bubble.
      if (rule.customBubbleEnabled) {
        result.emphasisColor = bubbleColor;
        result.backgroundEnabled = true;
        result.bubbleDecorationEnabled = true;
        ReaderRegexBubbleStyleResolver.applyBubblePreset(result, context);
      }
      if (rule.customHighlightEnabled) {
        result.emphasisColor = highlightColor;
        result.backgroundEnabled = true;
        result.backgroundColor = highlightColor;
        result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(highlightColor);
        ReaderRegexBubbleStyleResolver.setUniformRadius(result, 4);
        if (rule.customBubbleEnabled) {
          result.textShadowRadius = Math.max(5, result.textShadowRadius);
          result.textShadowColor = ReaderRegexBubbleStyleResolver.withAlpha(bubbleColor, 180);
        }
      }
      if (rule.customTextColorEnabled) {
        result.textColor = textColor;
      }
      return result;
    }

    if (result.mode === 'text') {
      result.textColor = ReaderRegexBubbleStyleResolver.textOnlyColor(
        configuredColor ? '' : context.inheritedTextColor, result.emphasisColor, context);
      return result;
    }
    if (result.mode === 'highlight') {
      result.backgroundEnabled = true;
      result.backgroundColor = result.emphasisColor;
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(result.backgroundColor);
      if (!configuredColor && context.inheritedTextColor) {
        result.textColor = ReaderRegexBubbleStyleResolver.normalizeColor(
          context.inheritedTextColor,
          result.textColor
        );
      }
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 4);
      return result;
    }
    if (result.mode !== 'bubble') {
      return result;
    }

    result.backgroundEnabled = true;
    result.bubbleDecorationEnabled = true;
    ReaderRegexBubbleStyleResolver.applyBubblePreset(result, context);
    if (!configuredColor && context.inheritedTextColor) {
      result.textColor = ReaderRegexBubbleStyleResolver.normalizeColor(
        context.inheritedTextColor,
        result.textColor
      );
    }
    return result;
  }

  private static applyBubblePreset(result: ReaderResolvedRegexEmphasis, context: ReaderRegexEmphasisContext): void {
    const base = result.emphasisColor;
    const surface = ReaderRegexBubbleStyleResolver.normalizeColor(
      context.surfaceColor,
      context.darkMode ? '#111318' : '#FFFFFF'
    );
    if (isPackThemeId(result.bubbleStyleId)) {
      // 主题包的气泡只带端饰和边框，底色与文字色跟主题强调色走，形状固定为圆角。
      result.backgroundColor = result.mode === 'custom' ? base :
        ReaderRegexBubbleStyleResolver.mix(surface, base, context.darkMode ? 0.30 : 0.18);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(
        ReaderRegexBubbleStyleResolver.mix(surface, base, context.darkMode ? 0.30 : 0.18));
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 8);
      return;
    }
    if (result.bubbleStyleId === 'classic-glass') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(surface, base, context.darkMode ? 0.28 : 0.16);
      result.textColor = context.darkMode ? '#DCEBFF' : '#234D72';
      ReaderRegexBubbleStyleResolver.setRadii(result, 12, 12, 12, 3);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, context.darkMode ? '#663B5D7D' : '#DDFFFFFF',
        0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 2.6,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 124), 0, 1.2);
      return;
    }
    if (result.bubbleStyleId === 'warm-scroll') {
      const parchment = context.darkMode ? '#3F3023' : '#F4E5C9';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(parchment, base, context.darkMode ? 0.20 : 0.13);
      result.textColor = context.darkMode ? '#FFE9CE' : '#4A3423';
      ReaderRegexBubbleStyleResolver.setRadii(result, 2, 15, 2, 15);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, context.darkMode ? '#5520130A' : '#CCFFF9ED',
        0, -0.7);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.8,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 96), 1, 1.4);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.4, '#668B6338', -0.8, 0.5);
      return;
    }
    if (result.bubbleStyleId === 'forest-dew') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(surface, base, context.darkMode ? 0.25 : 0.18);
      result.textColor = context.darkMode ? '#DDF5E5' : '#234B35';
      ReaderRegexBubbleStyleResolver.setRadii(result, 99, 99, 99, 11);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, context.darkMode ? '#5524382D' : '#D8FFFFFF',
        -0.5, -0.7);
      ReaderRegexBubbleStyleResolver.addShadow(result, 3.2,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 110), 0.8, 1.2);
      return;
    }
    if (result.bubbleStyleId === 'ink-brush') {
      const inkPaper = context.darkMode ? '#25292D' : '#E4E3DE';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(inkPaper, base, context.darkMode ? 0.16 : 0.10);
      result.textColor = context.darkMode ? '#F1F3F4' : '#252B30';
      ReaderRegexBubbleStyleResolver.setRadii(result, 1, 7, 1, 7);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.4, context.darkMode ? '#553E4750' : '#AAFFFFFF',
        -0.8, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.1, context.darkMode ? '#CC000000' : '#7724292D',
        1.2, 1.2);
      return;
    }
    if (result.bubbleStyleId === 'neon-pulse') {
      const neonSurface = context.darkMode ? '#101426' : '#ECEEFF';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(neonSurface, base,
        context.darkMode ? 0.24 : 0.14);
      result.textColor = context.darkMode ? '#DDFCFF' : '#263C72';
      ReaderRegexBubbleStyleResolver.setRadii(result, 6, 15, 6, 15);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, '#CCECFFFF', 0, 0);
      ReaderRegexBubbleStyleResolver.addShadow(result, 4,
        ReaderRegexBubbleStyleResolver.withAlpha(base, context.darkMode ? 196 : 126), 0, 0);
      ReaderRegexBubbleStyleResolver.addShadow(result, 8, '#77954DFF', 1, 0);
      return;
    }
    if (result.bubbleStyleId === 'strawberry-ribbon') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(surface, base, context.darkMode ? 0.30 : 0.20);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(result.backgroundColor);
      ReaderRegexBubbleStyleResolver.setRadii(result, 18, 18, 18, 6);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.6, context.darkMode ? '#55263544' : '#CCFFFFFF',
        0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 3, ReaderRegexBubbleStyleResolver.withAlpha(base, 116),
        0, 1.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.8, '#77E76E77', 1, 0.8);
      return;
    }
    if (result.bubbleStyleId === 'crimson-stamp') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.withAlpha(base, context.darkMode ? 64 : 34);
      result.textColor = context.darkMode ? '#FFE9E2' : ReaderRegexBubbleStyleResolver.mix('#3A2420', base, 0.48);
      ReaderRegexBubbleStyleResolver.setRadii(result, 2, 9, 2, 9);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.4,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 174), -1, 0);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.7,
        context.darkMode ? '#99000000' : '#6630201D', 1, 1);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.3,
        context.darkMode ? '#55FFF1EA' : '#88FFF9F5', 0, -1);
      return;
    }
    if (result.bubbleStyleId === 'celadon-slip') {
      const paper = context.darkMode ? '#28342D' : '#F1EBDD';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(paper, base, context.darkMode ? 0.25 : 0.18);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(result.backgroundColor);
      ReaderRegexBubbleStyleResolver.setRadii(result, 3, 13, 3, 13);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, context.darkMode ? '#44202924' : '#AAFFFFFF',
        0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.2,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 92), 0.8, 1);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, '#668E765D', -0.6, 0.7);
      return;
    }
    if (result.bubbleStyleId === 'rose-frame') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.withAlpha(base, context.darkMode ? 62 : 42);
      const composite = ReaderRegexBubbleStyleResolver.mix(surface, base, context.darkMode ? 0.34 : 0.24);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(composite);
      ReaderRegexBubbleStyleResolver.setRadii(result, 19, 7, 19, 7);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, context.darkMode ? '#55251318' : '#AAFFFFFF',
        0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 2.4,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 112), 0, 1);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.8, '#66B99A6B', 1, 1);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.4,
        context.darkMode ? '#66FFE8E6' : '#887E3540', -0.8, 0.3);
      return;
    }
    if (result.bubbleStyleId === 'moon-halo') {
      const night = context.darkMode ? '#0B1728' : '#E8F0F9';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(night, base, context.darkMode ? 0.24 : 0.16);
      result.textColor = context.darkMode ? '#D9EEFF' : '#2D5274';
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 13);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, context.darkMode ? '#CCEDF7FF' : '#99FFFFFF',
        0, 0);
      ReaderRegexBubbleStyleResolver.addShadow(result, 3,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 172), 0, 0);
      ReaderRegexBubbleStyleResolver.addShadow(result, 8,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 88), 0, 0);
      ReaderRegexBubbleStyleResolver.addShadow(result, 4, '#557A6CFF', 1, 0);
      return;
    }
    if (result.bubbleStyleId === 'sword-talisman') {
      const coldPaper = context.darkMode ? '#22302B' : '#E5E8DF';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(coldPaper, base,
        context.darkMode ? 0.32 : 0.24);
      result.textColor = context.darkMode ? '#F3F7F1' : '#27342F';
      ReaderRegexBubbleStyleResolver.setRadii(result, 3, 10, 3, 10);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5,
        context.darkMode ? '#5534413C' : '#B8FFFFFF', 0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.8,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 118), 0.8, 1.2);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.6, '#889B3B31', -0.8, 0.6);
      return;
    }
    if (result.bubbleStyleId === 'qingluan-jade') {
      const pearlJade = context.darkMode ? '#263735' : '#E3EBE7';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(pearlJade, base,
        context.darkMode ? 0.30 : 0.22);
      result.textColor = context.darkMode ? '#F7F1ED' : '#3A3036';
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 12);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.6,
        context.darkMode ? '#55728C85' : '#A8FFFFFF', 0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.4,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 104), 0.5, 1);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, '#88B4935C', -0.5, 0.5);
      return;
    }
    if (result.bubbleStyleId === 'harbor-postcard') {
      // Preserve the theme palette while honoring the rule's custom bubble color.
      result.backgroundColor = result.mode === 'custom' ? base : (context.darkMode ? '#3B3048' : '#EEDBD7');
      result.textColor = result.mode === 'custom' ? ReaderRegexBubbleStyleResolver.contrastTextColor(base) :
        (context.darkMode ? '#FFE5D5' : '#643244');
      ReaderRegexBubbleStyleResolver.setRadii(result, 3, 8, 3, 8);
      return;
    }
    if (result.bubbleStyleId === 'gilded-orbit') {
      // A dark foil bookplate with folded ribbon caps; the stored style ID stays compatible.
      result.backgroundColor = result.mode === 'custom' ? base : (context.darkMode ? '#463B2A' : '#292620');
      result.textColor = result.mode === 'custom' ? ReaderRegexBubbleStyleResolver.contrastTextColor(base) :
        (context.darkMode ? '#F4E3BF' : '#F2DEAE');
      ReaderRegexBubbleStyleResolver.setRadii(result, 2, 9, 9, 2);
      return;
    }
    if (result.bubbleStyleId === 'celestial-orbit') {
      // A midnight enamel plate between two star caps; deeper navy on dark pages.
      result.backgroundColor = result.mode === 'custom' ? base : (context.darkMode ? '#2C3866' : '#1E2A4F');
      result.textColor = result.mode === 'custom' ? ReaderRegexBubbleStyleResolver.contrastTextColor(base) :
        (context.darkMode ? '#F4E3BF' : '#F1E3BF');
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 9);
      return;
    }
    if (result.bubbleStyleId === 'pencil-mark') {
      // A highlighter stroke over print: flat colour, square ends, no glow.
      const paper = context.darkMode ? '#1B2320' : '#FBF8F1';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(paper, base,
        context.darkMode ? 0.46 : 0.62);
      result.textColor = context.darkMode ? '#FFF3CF' : '#2B2620';
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 2);
      return;
    }
    if (result.bubbleStyleId === 'mecha-comm') {
      const plate = context.darkMode ? '#132231' : '#EAF2FA';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(plate, base,
        context.darkMode ? 0.30 : 0.22);
      result.textColor = context.darkMode ? '#E4F8FC' : '#17324F';
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 3);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5,
        context.darkMode ? '#663FD3E6' : '#A8FFFFFF', 0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.2,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 110), 0.5, 1);
      return;
    }
    if (result.bubbleStyleId === 'starwish-ribbon') {
      const veil = context.darkMode ? '#2A2140' : '#FBF5FF';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(veil, base,
        context.darkMode ? 0.30 : 0.24);
      result.textColor = context.darkMode ? '#F6EEFF' : '#4A3570';
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 16);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.6,
        context.darkMode ? '#665A4290' : '#B8FFFFFF', 0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.6,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 96), 0.5, 1.2);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, '#88D9B24C', -0.5, 0.5);
      return;
    }
    if (result.bubbleStyleId === 'pipi-soft-paw') {
      const cream = context.darkMode ? '#332721' : '#FFF4E8';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(cream, base,
        context.darkMode ? 0.22 : 0.16);
      result.textColor = context.darkMode ? '#FFF2E8' : '#4B342E';
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 16);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.6,
        context.darkMode ? '#66563D34' : '#B8FFFFFF', 0, -0.5);
      ReaderRegexBubbleStyleResolver.addShadow(result, 1.6,
        ReaderRegexBubbleStyleResolver.withAlpha(base, 96), 0.5, 1.2);
      ReaderRegexBubbleStyleResolver.addShadow(result, 0.5, '#88773A2C', -0.5, 0.5);
      return;
    }
    if (result.bubbleStyleId === 'qq-solid') {
      result.backgroundColor = base;
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(base);
      ReaderRegexBubbleStyleResolver.setRadii(result, 12, 12, 12, 4);
      result.textShadowRadius = 1;
      result.textShadowColor = '#55000000';
      result.textShadowOffsetY = 1;
      return;
    }
    if (result.bubbleStyleId === 'capsule') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.withAlpha(base, 66);
      const composite = ReaderRegexBubbleStyleResolver.mix(surface, base, 0.26);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(composite);
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 99);
      return;
    }
    if (result.bubbleStyleId === 'paper') {
      const paper = context.darkMode ? '#59472D' : '#F5E6BF';
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix(paper, base, context.darkMode ? 0.20 : 0.14);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(result.backgroundColor);
      ReaderRegexBubbleStyleResolver.setRadii(result, 3, 7, 3, 7);
      result.textShadowRadius = 0.5;
      result.textShadowColor = context.darkMode ? '#77000000' : '#44FFFFFF';
      result.textShadowOffsetY = 0.5;
      return;
    }
    if (result.bubbleStyleId === 'neon') {
      result.backgroundColor = ReaderRegexBubbleStyleResolver.mix('#171225', base, 0.30);
      result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(result.backgroundColor);
      ReaderRegexBubbleStyleResolver.setUniformRadius(result, 7);
      result.textShadowRadius = 8;
      result.textShadowColor = ReaderRegexBubbleStyleResolver.withAlpha(base, 204);
      return;
    }
    result.backgroundColor = ReaderRegexBubbleStyleResolver.withAlpha(base, 56);
    const composite = ReaderRegexBubbleStyleResolver.mix(surface, base, 0.22);
    result.textColor = ReaderRegexBubbleStyleResolver.contrastTextColor(composite);
    ReaderRegexBubbleStyleResolver.setRadii(result, 10, 10, 10, 3);
    result.textShadowRadius = 0.5;
    result.textShadowColor = context.darkMode ? '#66000000' : '#33FFFFFF';
    result.textShadowOffsetY = 0.5;
  }

  private static setUniformRadius(result: ReaderResolvedRegexEmphasis, radius: number): void {
    ReaderRegexBubbleStyleResolver.setRadii(result, radius, radius, radius, radius);
  }

  private static addShadow(result: ReaderResolvedRegexEmphasis, radius: number, color: string,
    offsetX: number, offsetY: number): void {
    result.textShadows.push({ radius: radius, color: color, offsetX: offsetX, offsetY: offsetY });
  }

  private static setRadii(result: ReaderResolvedRegexEmphasis, topLeft: number, topRight: number,
    bottomLeft: number, bottomRight: number): void {
    result.radiusTopLeft = topLeft;
    result.radiusTopRight = topRight;
    result.radiusBottomLeft = bottomLeft;
    result.radiusBottomRight = bottomRight;
  }

  static normalizeColor(value: string, fallback: string): string {
    return HexColor.normalizeAlpha(value, fallback);
  }

  static withAlpha(color: string, alpha: number): string {
    const normalized = ReaderRegexBubbleStyleResolver.normalizeColor(color, '#007DFF');
    return HexColor.withOpacity(normalized, alpha / 255 * HexColor.alpha(normalized) / 255);
  }

  static mix(first: string, second: string, secondRatio: number): string {
    const a = HexColor.rgb(ReaderRegexBubbleStyleResolver.normalizeColor(first, '#FFFFFF'));
    const b = HexColor.rgb(ReaderRegexBubbleStyleResolver.normalizeColor(second, '#007DFF'));
    const ratio = Math.max(0, Math.min(secondRatio, 1));
    const red = ReaderRegexBubbleStyleResolver.channel(a, 1) * (1 - ratio) +
      ReaderRegexBubbleStyleResolver.channel(b, 1) * ratio;
    const green = ReaderRegexBubbleStyleResolver.channel(a, 3) * (1 - ratio) +
      ReaderRegexBubbleStyleResolver.channel(b, 3) * ratio;
    const blue = ReaderRegexBubbleStyleResolver.channel(a, 5) * (1 - ratio) +
      ReaderRegexBubbleStyleResolver.channel(b, 5) * ratio;
    const rgb = `#${ReaderRegexBubbleStyleResolver.componentToHex(red)}` +
      `${ReaderRegexBubbleStyleResolver.componentToHex(green)}` +
      `${ReaderRegexBubbleStyleResolver.componentToHex(blue)}`;
    return HexColor.alpha(second) < 255 ? HexColor.withOpacity(rgb, HexColor.alpha(second) / 255) : rgb;
  }

  /**
   * “仅文字色”的字色：优先用强调文字色（编辑器里显示的就是它）。很多主题的强调文字色是给高亮/气泡
   * 底色配的浅色字，直接放到页面底上会看不清，这时退回强调底色（旧行为）。
   */
  static textOnlyColor(textColor: string, emphasisColor: string, context: ReaderRegexEmphasisContext): string {
    const preferred = (textColor || '').trim();
    if (!preferred) return emphasisColor;
    const text = ReaderRegexBubbleStyleResolver.normalizeColor(preferred, emphasisColor);
    const surface = ReaderRegexBubbleStyleResolver.normalizeColor(
      context.surfaceColor,
      context.darkMode ? '#111318' : '#FFFFFF'
    );
    const textContrast = ReaderRegexBubbleStyleResolver.contrastRatio(text, surface);
    if (textContrast >= 3) return text;
    return textContrast >= ReaderRegexBubbleStyleResolver.contrastRatio(emphasisColor, surface) ? text : emphasisColor;
  }

  /** WCAG 对比度（只看 RGB，不算透明度）。 */
  static contrastRatio(first: string, second: string): number {
    const a = ReaderRegexBubbleStyleResolver.relativeLuminance(first);
    const b = ReaderRegexBubbleStyleResolver.relativeLuminance(second);
    return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
  }

  private static relativeLuminance(value: string): number {
    const color = HexColor.rgb(ReaderRegexBubbleStyleResolver.normalizeColor(value, '#000000'));
    const linear = (start: number): number => {
      const channel = ReaderRegexBubbleStyleResolver.channel(color, start) / 255;
      return channel <= 0.03928 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * linear(1) + 0.7152 * linear(3) + 0.0722 * linear(5);
  }

  static contrastTextColor(backgroundColor: string): string {
    const color = HexColor.rgb(ReaderRegexBubbleStyleResolver.normalizeColor(backgroundColor, '#007DFF'));
    const red = ReaderRegexBubbleStyleResolver.channel(color, 1) / 255;
    const green = ReaderRegexBubbleStyleResolver.channel(color, 3) / 255;
    const blue = ReaderRegexBubbleStyleResolver.channel(color, 5) / 255;
    const luminance = red * 0.299 + green * 0.587 + blue * 0.114;
    return luminance > 0.60 ? '#2F261D' : '#FFF9F2';
  }

  private static channel(color: string, start: number): number {
    return parseInt(color.substring(start, start + 2), 16);
  }

  private static componentToHex(value: number): string {
    return Math.max(0, Math.min(Math.round(value), 255)).toString(16).padStart(2, '0').toUpperCase();
  }
}
