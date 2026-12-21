import hilog from '@ohos.hilog';
import { NativeRegex } from '@legado/sourceengine';
import { ReaderRegexNativeFinder, ReaderRegexRuleHits, ReaderRegexShadowTally } from './ReaderRegexRuleHits';

/**
 * 阅读页强调规则（正则字体）的原生找命中：实验室“快速正则”打开时由 PCRE2 找，结果与 ArkTS 逐条相同；
 * 调试版开关关着时两边都找一遍比对，写日志标签 RegexShadow（hdc hilog | grep RegexShadow）。
 * 命中判定本身（窗口、跨段、认领顺序）仍在 ReaderRegexRuleHits，这里只换掉“在一段文本上找命中”这一步。
 */
export class ReaderRegexNative implements ReaderRegexNativeFinder {
  private static readonly SHADOW_TAG: string = 'RegexShadow';
  private static readonly FLAGS: string = 'g';
  private static readonly SUPPORT_CACHE_LIMIT: number = 256;
  private supported: Map<string, boolean> = new Map<string, boolean>();

  static install(): void {
    ReaderRegexRuleHits.nativeFinder = new ReaderRegexNative();
  }

  mode(): number {
    return NativeRegex.mode();
  }

  supports(pattern: string): boolean {
    const known = this.supported.get(pattern);
    if (known !== undefined) return known;
    const reason = NativeRegex.unsupportedReason(pattern, ReaderRegexNative.FLAGS, '');
    const ok = reason === '';
    if (!ok && NativeRegex.mode() === NativeRegex.MODE_SHADOW) {
      hilog.info(0x0000, ReaderRegexNative.SHADOW_TAG, 'declined font-rule /%{public}s/ reason=%{public}s',
        pattern.substring(0, 200), reason);
    }
    if (this.supported.size >= ReaderRegexNative.SUPPORT_CACHE_LIMIT) this.supported.clear();
    this.supported.set(pattern, ok);
    return ok;
  }

  find(pattern: string, window: string, from: number, acceptEnd: number,
    budgetMs: number): Int32Array | number[] | null | undefined {
    return NativeRegex.findRanges(pattern, ReaderRegexNative.FLAGS, window, from, acceptEnd, budgetMs);
  }

  report(pattern: string, chars: number, outcome: string, detail: string, arkTsMs: number, nativeMs: number): void {
    if (outcome === 'same') return;
    hilog.warn(0x0000, ReaderRegexNative.SHADOW_TAG,
      '%{public}s font-rule /%{public}s/ chars=%{public}d %{public}s native=%{public}dms arkts=%{public}dms',
      outcome, pattern.substring(0, 200), chars, detail, nativeMs, arkTsMs);
  }

  summarize(tally: ReaderRegexShadowTally, chars: number): void {
    hilog.info(0x0000, ReaderRegexNative.SHADOW_TAG,
      'summary font-rules rules=%{public}d same=%{public}d diff=%{public}d arktsTimeout=%{public}d ' +
        'native=%{public}dms arkts=%{public}dms chars=%{public}d', tally.rules, tally.same, tally.different,
      tally.arkTsTimeouts, tally.nativeMs, tally.arkTsMs, chars);
  }
}
