import hilog from '@ohos.hilog';
import { BudgetedRegexReplace, NativeRegex } from '@legado/sourceengine';

/** 影子对比的累计：一个任务里所有规则的比对结果，任务结束时写一行汇总。 */
export class RegexShadowTally {
  rules: number = 0;
  same: number = 0;
  different: number = 0;
  declined: number = 0;
  nativeMs: number = 0;
  arkTsMs: number = 0;
}

/**
 * 正则替换规则对若干段文字的执行，供 TaskPool 任务调用（任务看不到主线程的静态字段，mode 由调用方传入）：
 * - MODE_OFF：照原样用 BudgetedRegexReplace；
 * - MODE_NATIVE：原生执行（NativeRegex），原生不接手的规则或正文退回 BudgetedRegexReplace；
 * - MODE_SHADOW：结果仍用 BudgetedRegexReplace 的，另让原生算一遍比较，差异与不接手的原因写进日志 RegexShadow。
 */
export class RegexRuleRunner {
  private static readonly SHADOW_TAG: string = 'RegexShadow';
  private static readonly SHADOW_BUDGET_MS: number = 3000;

  /**
   * 返回各段替换后的结果；超过 deadline（Date.now() 时间戳）返回 null，调用方保留原文。
   * 规则在 ArkTS 里编译失败时抛出，与直接构造 BudgetedRegexReplace 相同。
   */
  static run(source: string, flags: string, replacement: string, parts: string[], textHasCarriageReturn: boolean,
    deadline: number, mode: number, label: string, tally: RegexShadowTally | null): string[] | null {
    const base = (flags || '').replace(/[gy]/g, '');
    if (mode === NativeRegex.MODE_NATIVE) {
      // ArkTS 编译不过的规则原来整条跳过（这里抛出）；先照样编译一遍，保证原生不会执行一条原来被跳过的规则。
      new RegExp(source, base + 'g');
      const acrossLines = BudgetedRegexReplace.canMatchAcrossLines(source, base, textHasCarriageReturn);
      const nativeParts = NativeRegex.replaceParts(source, flags, replacement, parts, acrossLines,
        deadline - Date.now());
      if (nativeParts !== undefined) return nativeParts;
    }
    const arkTsStartedAt = Date.now();
    const matcher = new BudgetedRegexReplace(source, flags, textHasCarriageReturn);
    let result: string[] | null = [];
    for (let index = 0; index < parts.length; index++) {
      const part = parts[index];
      if (!part) {
        result.push(part);
        continue;
      }
      const replaced = matcher.replace(part, replacement, deadline);
      if (replaced === null) {
        result = null;
        break;
      }
      result.push(replaced);
    }
    if (mode === NativeRegex.MODE_SHADOW) {
      RegexRuleRunner.compare(source, flags, base, replacement, parts, textHasCarriageReturn, result,
        Date.now() - arkTsStartedAt, label, tally);
    }
    return result;
  }

  static summarize(task: string, tally: RegexShadowTally, chars: number): void {
    if (tally.rules === 0) return;
    hilog.info(0x0000, RegexRuleRunner.SHADOW_TAG,
      'summary %{public}s rules=%{public}d same=%{public}d diff=%{public}d declined=%{public}d ' +
        'native=%{public}dms arkts=%{public}dms chars=%{public}d',
      task, tally.rules, tally.same, tally.different, tally.declined, tally.nativeMs, tally.arkTsMs, chars);
  }

  private static compare(source: string, flags: string, base: string, replacement: string, parts: string[],
    textHasCarriageReturn: boolean, expected: string[] | null, arkTsMs: number, label: string,
    tally: RegexShadowTally | null): void {
    const nativeStartedAt = Date.now();
    const acrossLines = BudgetedRegexReplace.canMatchAcrossLines(source, base, textHasCarriageReturn);
    const actual = NativeRegex.replaceParts(source, flags, replacement, parts, acrossLines,
      RegexRuleRunner.SHADOW_BUDGET_MS);
    const nativeMs = Date.now() - nativeStartedAt;
    if (tally !== null) {
      tally.rules++;
      tally.arkTsMs += arkTsMs;
    }
    const rule = `${label} /${source.substring(0, 200)}/${flags}`;
    if (actual === undefined) {
      if (tally !== null) tally.declined++;
      const reason = NativeRegex.unsupportedReason(source, flags, replacement) || 'text';
      hilog.info(0x0000, RegexRuleRunner.SHADOW_TAG, 'declined %{public}s reason=%{public}s', rule, reason);
      return;
    }
    if (tally !== null) tally.nativeMs += nativeMs;
    if (actual === null || expected === null) {
      const same = actual === null && expected === null;
      if (tally !== null) {
        if (same) {
          tally.same++;
        } else {
          tally.different++;
        }
      }
      hilog.warn(0x0000, RegexRuleRunner.SHADOW_TAG,
        'timeout %{public}s native=%{public}s arkts=%{public}s native=%{public}dms arkts=%{public}dms', rule,
        actual === null ? 'timeout' : 'done', expected === null ? 'timeout' : 'done', nativeMs, arkTsMs);
      return;
    }
    const want = expected.join('\u0000');
    const got = actual.join('\u0000');
    if (want === got) {
      if (tally !== null) tally.same++;
      return;
    }
    if (tally !== null) tally.different++;
    let at = 0;
    while (at < want.length && at < got.length && want.charCodeAt(at) === got.charCodeAt(at)) at++;
    const from = Math.max(0, at - 40);
    hilog.warn(0x0000, RegexRuleRunner.SHADOW_TAG,
      'diff %{public}s at=%{public}d arkts=%{public}s native=%{public}s native=%{public}dms arkts=%{public}dms',
      rule, at, JSON.stringify(want.substring(from, at + 80)), JSON.stringify(got.substring(from, at + 80)), nativeMs,
      arkTsMs);
  }
}
