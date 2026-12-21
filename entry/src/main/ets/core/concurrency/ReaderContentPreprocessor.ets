import taskpool from '@ohos.taskpool';
import { JSScriptSession, JSScriptSessionOptions } from '@devzeng/quickjs';
import { Book, JavaRegexCompat, NativeRegex } from '@legado/sourceengine';
import { ReaderReplaceRule, ReaderReplaceRuleStore } from '../../utils/ReaderReplaceRuleStore';
import { ReaderMarkerScan } from '../book/ReaderMarkerScan';
import { RegexRuleRunner, RegexShadowTally } from './RegexRuleRunner';

const SOURCE_CONTENT_REPLACE_BUDGET_MS = 3000;
/** 脚本替换规则一次处理的正文上限；再长的章节不跑脚本，保留原文。 */
const SCRIPT_RULE_MAX_TEXT = 2 * 1024 * 1024;

/**
 * 书源正文替换规则的后台执行（应用启动时注入为 WebBookService.contentRegexReplacer）。与下面的阅读净化同理用
 * BudgetedRegexReplace：每次原生调用都很短，共享堆 GC 不会因为等这个线程而拖住界面；超出预算返回 null，保留原文。
 * 规则无效（编译失败）同样返回 null，与原来在主线程上 try/catch 后保留原文一致。
 * regexMode 是主线程读到的 NativeRegex.mode()（实验室“快速正则”），见 RegexRuleRunner。
 */
@Concurrent
function replaceSourceContentInTask(text: string, source: string, flags: string, replacement: string,
  budgetMs: number, regexMode: number): string | null {
  const startedAt = Date.now();
  try {
    const tally = new RegexShadowTally();
    const parts = RegexRuleRunner.run(source, flags, replacement, [text || ''], (text || '').indexOf('\r') >= 0,
      startedAt + budgetMs, regexMode, 'source-content', tally);
    RegexRuleRunner.summarize('source-content', tally, (text || '').length);
    if (parts === null) console.warn('[ReaderPreprocessor] source content rule timed out after ' + budgetMs + 'ms');
    return parts === null ? null : parts[0];
  } catch (_) {
    return null;
  }
}

/**
 * Pure TaskPool entry. It deliberately owns no UI or database state. Running off the UI thread is
 * not enough on its own: a long regex call here blocks shared-heap GC and the UI thread with it,
 * so rules run through BudgetedRegexReplace (short native calls plus a time budget), or through the PCRE2 port
 * when the lab switch is on (regexMode, see RegexRuleRunner).
 */
@Concurrent
function applyReaderRulesInTask(text: string, rulesJson: string, scopeText: string, regexMode: number): string {
  let rules: Record<string, Object>[] = [];
  try {
    const parsed = JSON.parse(rulesJson || '[]') as Object;
    if (Array.isArray(parsed)) rules = parsed as Record<string, Object>[];
  } catch (_) {
    return text;
  }
  // Reader action markers are app-internal interaction metadata (paragraph-comment bubbles,
  // source buttons) baked into the content text. They are not book prose, and cleaning rules
  // such as `\[.*?\]` or "strip non-CJK" must never destroy them, so every rule is applied per
  // plain-text segment and the markers are reattached verbatim afterwards.
  // EPUB image markers carry percent-encoded absolute paths (local books) or image URLs (online
  // comics) — the same exemption applies: a rule matching inside an encoded payload corrupts the
  // path (e.g. "base" -> "ba色") and every comic page then fails to load.
  // Markers are found with ReaderMarkerScan, not a lazy regex: on a multi-MB payload Ark's regex engine
  // pushes a backtrack state per character, which also stalls shared-heap GC and the UI thread with it.
  const hasMarkers = (text || '').indexOf('[[LEGADO_') >= 0;
  let segments: string[] = hasMarkers ? ReaderMarkerScan.split(text || '', true) : [text || ''];
  // For every action marker: whether its line holds nothing but markers. Compared before and after the rules,
  // so a bubble whose paragraph a rule deleted goes with it (Android keeps the bubble inside the line as an
  // <img>, where a whole-line rule removes both) instead of staying behind on a line of its own.
  const aloneBefore: boolean[] = hasMarkers ? ReaderMarkerScan.markersAlone(segments) : [];
  const target = (scopeText || '').toLowerCase();
  const textHasCarriageReturn = (text || '').indexOf('\r') >= 0;
  // A regex running here still stalls the UI thread through shared-heap GC, so every rule gets a
  // time budget (its own timeoutMs, 3 s at most) and the whole task a hard ceiling.
  const taskDeadline = Date.now() + 8000;
  const tally = new RegexShadowTally();
  for (let index = 0; index < rules.length; index++) {
    const rule = rules[index];
    const ruleStartedAt = Date.now();
    if (ruleStartedAt >= taskDeadline) {
      console.warn('[ReaderPreprocessor] task budget exhausted, remaining rules skipped from #' + index);
      break;
    }
    if (rule['enabled'] === false || rule['applyToContent'] === false) continue;
    const pattern = String(rule['pattern'] || '');
    if (!pattern || pattern.length > 4096) continue;

    let scopeAllowed = true;
    const includeTokens = String(rule['scope'] || '').split(/[\n,，;；]+/)
      .map((value: string): string => value.trim().toLowerCase())
      .filter((value: string): boolean => !!value);
    if (includeTokens.length > 0) {
      scopeAllowed = false;
      for (let tokenIndex = 0; tokenIndex < includeTokens.length; tokenIndex++) {
        const token = includeTokens[tokenIndex];
        let matches = false;
        if (token.startsWith('/') && token.lastIndexOf('/') > 0) {
          const end = token.lastIndexOf('/');
          try { matches = new RegExp(token.substring(1, end), token.substring(end + 1)).test(target); } catch (_) {}
        } else if (token.includes('*')) {
          const escaped = token.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*');
          try { matches = new RegExp(escaped, 'i').test(target); } catch (_) {}
        } else {
          matches = target.includes(token);
        }
        if (matches) {
          scopeAllowed = true;
          break;
        }
      }
    }
    if (!scopeAllowed) continue;
    const excludeTokens = String(rule['excludeScope'] || '').split(/[\n,，;；]+/)
      .map((value: string): string => value.trim().toLowerCase())
      .filter((value: string): boolean => !!value);
    let excluded = false;
    for (let tokenIndex = 0; tokenIndex < excludeTokens.length; tokenIndex++) {
      const token = excludeTokens[tokenIndex];
      let matches = false;
      if (token.startsWith('/') && token.lastIndexOf('/') > 0) {
        const end = token.lastIndexOf('/');
        try { matches = new RegExp(token.substring(1, end), token.substring(end + 1)).test(target); } catch (_) {}
      } else if (token.includes('*')) {
        const escaped = token.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*');
        try { matches = new RegExp(escaped, 'i').test(target); } catch (_) {}
      } else {
        matches = target.includes(token);
      }
      if (matches) {
        excluded = true;
        break;
      }
    }
    if (excluded) continue;

    try {
      let replacement = String(rule['replacement'] || '');
      let regexSource = '';
      let regexFlags = '';
      let isRegex = false;
      let plain = '';
      let budget = Number(rule['timeoutMs']);
      if (!(budget > 0)) budget = 3000;
      const deadline = Math.min(taskDeadline, ruleStartedAt + Math.min(3000, Math.max(100, budget)));
      if (rule['isRegex'] !== false) {
        // 脚本替换（@js:）由 ReaderContentPreprocessor.applyScriptRule 在脚本线程里做，这里不能把脚本当文字放进正文。
        if (replacement.trim().startsWith('@js:')) continue;
        // 规则多数来自 Android 阅读，按 Java 正则方言转换后再编译，与标题净化和规则检查页保持一致。
        const conversion = JavaRegexCompat.convert(pattern, 'g');
        // Nested unbounded quantifiers are a common source of catastrophic backtracking. Imported
        // rules with this shape are skipped instead of occupying a TaskPool worker indefinitely.
        // The guard reads the converted source: a Java possessive quantifier such as `[abc]*+` is
        // already downgraded to a plain greedy one there and must not be mistaken for nesting.
        if (/(?:\([^)]*[+*][^)]*\)|\[[^\]]+\][+*])[+*{]/.test(conversion.source)) continue;
        regexSource = conversion.source;
        regexFlags = conversion.flags;
        isRegex = true;
        replacement = JavaRegexCompat.convertReplacement(replacement);
      } else {
        plain = pattern;
      }
      // Even indices are plain text; odd indices are captured markers kept out of rule scope.
      // A rule is applied to a copy and committed only when it finishes inside its budget, so a
      // timed-out rule leaves the text exactly as the previous rule produced it.
      const next: string[] = segments.slice();
      let timedOut = false;
      if (isRegex) {
        const parts: string[] = [];
        for (let si = 0; si < next.length; si += 2) parts.push(next[si]);
        const label = String(rule['name'] || rule['id'] || index);
        const replaced = RegexRuleRunner.run(regexSource, regexFlags, replacement, parts, textHasCarriageReturn,
          deadline, regexMode, label, tally);
        if (replaced === null) {
          timedOut = true;
        } else {
          for (let pi = 0; pi < replaced.length; pi++) next[pi * 2] = replaced[pi];
        }
      } else {
        for (let si = 0; si < next.length; si += 2) {
          const segment = next[si];
          if (segment) next[si] = segment.split(plain).join(replacement);
        }
      }
      if (timedOut) {
        console.warn('[ReaderPreprocessor] rule timed out and was skipped: ' + String(rule['name'] || rule['id'] || index));
      } else {
        segments = next;
      }
    } catch (_) {
    }
  }
  RegexRuleRunner.summarize('reader-rules', tally, (text || '').length);
  if (hasMarkers) ReaderMarkerScan.dropOrphanedActions(segments, aloneBefore);
  return segments.join('');
}

export class ReaderContentPreprocessor {
  /** 在 TaskPool 里执行书源正文替换规则；超时或规则无效返回 null（保留原文），TaskPool 出错时抛出。 */
  static async replaceSourceContent(text: string, source: string, flags: string,
    replacement: string): Promise<string | null> {
    const value = await taskpool.execute(replaceSourceContentInTask, text, source, flags, replacement,
      SOURCE_CONTENT_REPLACE_BUDGET_MS, NativeRegex.mode());
    return typeof value === 'string' ? value : null;
  }

  static hasActiveContentRules(rules: ReaderReplaceRule[]): boolean {
    return rules.some((rule: ReaderReplaceRule): boolean =>
      rule.enabled !== false && rule.applyToContent !== false && !!rule.pattern);
  }

  static async apply(text: string, rules: ReaderReplaceRule[], book: Book | null): Promise<string> {
    if (!text || !ReaderContentPreprocessor.hasActiveContentRules(rules)) return text;
    const scopeText = book ? `${book.name || ''}\n${book.author || ''}\n${book.originName || ''}\n` +
      `${book.origin || ''}\n${book.bookUrl || ''}` : '';
    const isScript = (rule: ReaderReplaceRule): boolean =>
      rule.enabled !== false && rule.applyToContent !== false && ReaderReplaceRuleStore.isScriptReplacement(rule);
    if (!rules.some(isScript)) return ReaderContentPreprocessor.applyInTask(text, rules, scopeText);
    // 规则按列表顺序生效：脚本规则前后的普通规则各成一批进 TaskPool，脚本规则单独交给脚本线程。
    let current = text;
    let batch: ReaderReplaceRule[] = [];
    for (let index = 0; index < rules.length; index++) {
      const rule = rules[index];
      if (!isScript(rule)) {
        batch.push(rule);
        continue;
      }
      if (ReaderContentPreprocessor.hasActiveContentRules(batch)) {
        current = await ReaderContentPreprocessor.applyInTask(current, batch, scopeText);
      }
      batch = [];
      current = await ReaderContentPreprocessor.applyScriptRule(current, rule, book);
    }
    if (ReaderContentPreprocessor.hasActiveContentRules(batch)) {
      current = await ReaderContentPreprocessor.applyInTask(current, batch, scopeText);
    }
    return current;
  }

  private static async applyInTask(text: string, rules: ReaderReplaceRule[], scopeText: string): Promise<string> {
    if (!text) return text;
    try {
      const value = await taskpool.execute(applyReaderRulesInTask, text, JSON.stringify(rules), scopeText,
        NativeRegex.mode());
      return typeof value === 'string' ? value : text;
    } catch (error) {
      console.warn('[ReaderPreprocessor] TaskPool failed, keep original content:', error);
      return text;
    }
  }

  /**
   * “替换为”以 @js: 开头的正则规则（Android 阅读的写法）：每处匹配交给脚本，脚本里的 result 是匹配到的文字，
   * 脚本最后一个表达式的值就是替换结果。
   *
   * 脚本在 QuickJS 的后台线程里执行，不占界面线程；不开放网络、文件等宿主接口，只做文字计算。脚本出错、超时，
   * 或没有给出替换结果时，这条规则不生效，正文保持上一条规则的结果。段评按钮、图片标记不交给脚本。
   */
  private static async applyScriptRule(text: string, rule: ReaderReplaceRule, book: Book | null): Promise<string> {
    const pattern = rule.pattern || '';
    const script = ReaderReplaceRuleStore.scriptOf(rule);
    if (!text || !pattern || pattern.length > 4096 || !script.trim() || text.length > SCRIPT_RULE_MAX_TEXT ||
      !ReaderReplaceRuleStore.scopeAllows(rule, book)) {
      return text;
    }
    const label = rule.name || pattern;
    let source = '';
    let flags = 'g';
    try {
      const conversion = JavaRegexCompat.convert(pattern, 'g');
      // 与普通规则同一道防线：嵌套的无界量词容易灾难性回溯，直接不执行。
      if (/(?:\([^)]*[+*][^)]*\)|\[[^\]]+\][+*])[+*{]/.test(conversion.source)) return text;
      source = conversion.source;
      flags = conversion.flags.includes('g') ? conversion.flags : conversion.flags + 'g';
    } catch (_) {
      return text;
    }
    const hasMarkers = text.indexOf('[[LEGADO_') >= 0;
    const segments: string[] = hasMarkers ? ReaderMarkerScan.split(text, true) : [text];
    const aloneBefore: boolean[] = hasMarkers ? ReaderMarkerScan.markersAlone(segments) : [];
    const parts: string[] = [];
    for (let si = 0; si < segments.length; si += 2) parts.push(segments[si]);
    // U+2028/U+2029 在旧式脚本解析里算换行，嵌进字符串字面量前转义掉。
    const literal = (value: Object): string => JSON.stringify(value)
      .split(String.fromCharCode(0x2028)).join('\\u2028').split(String.fromCharCode(0x2029)).join('\\u2029');
    // 脚本用直接 eval 执行，才能像 Android 阅读那样取“最后一个表达式的值”；它声明的变量留在 __lgRun 里，不外泄。
    const code = '(function(){var __lgIn=' + literal(parts) + ';var __lgRe=new RegExp(' + literal(source) + ',' +
      literal(flags) + ');var __lgSrc=' + literal(script) + ';' +
      'var __lgRun=function(result){return eval(__lgSrc);};var __lgOut=[];' +
      'for(var __lgI=0;__lgI<__lgIn.length;__lgI++){__lgOut.push(__lgIn[__lgI].replace(__lgRe,function(m){' +
      'var v=__lgRun(m);if(v===undefined||v===null)throw new Error("script returned no value");return String(v);}));}' +
      'return JSON.stringify(__lgOut);})()';
    const budget = Math.min(5000, Math.max(100, Number(rule.timeoutMs) > 0 ? Number(rule.timeoutMs) : 3000));
    let session: JSScriptSession | null = null;
    try {
      session = new JSScriptSession((): string => {
        throw new Error('替换净化脚本不开放宿主接口');
      }, new JSScriptSessionOptions());
      const run = await session.evaluate(code, 'replace-rule.js', budget);
      if (!run.success) {
        console.warn('[ReaderPreprocessor] script rule skipped: ' + label + ' ' +
          (run.timedOut ? 'timed out after ' + budget + 'ms' : run.error));
        return text;
      }
      const replaced = JSON.parse(run.value) as string[];
      if (!Array.isArray(replaced) || replaced.length !== parts.length) return text;
      for (let index = 0; index < replaced.length; index++) segments[index * 2] = String(replaced[index]);
    } catch (error) {
      console.warn('[ReaderPreprocessor] script rule failed, keep content: ' + label, error);
      return text;
    } finally {
      session?.release();
    }
    if (hasMarkers) ReaderMarkerScan.dropOrphanedActions(segments, aloneBefore);
    return segments.join('');
  }
}
