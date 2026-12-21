import readerNative from 'libreader_native.so';

/** 一次影子比对的结果：原生与 ArkTS 是否一致、各花了多久。只在调试包里产生。 */
export class ReaderNativeShadowReport {
  feature: string = '';
  same: boolean = true;
  nativeMs: number = 0;
  arkTsMs: number = 0;
  detail: string = '';
}

/**
 * 阅读器原生计算（libreader_native.so）的入口：夜间插图的调暗/反色、繁→简。在原生后台线程算，结果与 ArkTS 实现
 * 逐字节一致（scripts/reader-native-parity-check.mjs）。库没加载上或调用失败时，调用方退回原来的 ArkTS 实现。
 *
 * shadow 只在调试包里由 EntryAbility 打开：每次都再用 ArkTS 算一遍比对，结果交给 onShadowReport 写日志。
 */
export class ReaderNativeCompute {
  static shadow: boolean = false;
  static onShadowReport: ((report: ReaderNativeShadowReport) => void) | null = null;

  static available(): boolean {
    try {
      return !!readerNative && typeof readerNative.nightImageProcess === 'function' &&
        typeof readerNative.t2sCreate === 'function';
    } catch (_) {
      return false;
    }
  }

  /** 夜间插图模式字符串 → 原生的模式编号：1 调暗、2 反色、3 自动。 */
  static nightModeCode(mode: string, invert: string, auto: string): number {
    return mode === invert ? 2 : (mode === auto ? 3 : 1);
  }

  /** 就地处理 BGRA 像素，返回是否做了反色。 */
  static async nightImageProcess(pixels: ArrayBuffer, modeCode: number): Promise<boolean> {
    return await readerNative.nightImageProcess(pixels, modeCode);
  }

  static t2sCreate(characters: string, phrases: string): number {
    return readerNative.t2sCreate(characters, phrases);
  }

  static t2sConvert(handle: number, text: string): string {
    return readerNative.t2sConvert(handle, text);
  }

  static async t2sConvertParts(handle: number, parts: string[]): Promise<string[]> {
    return await readerNative.t2sConvertParts(handle, parts);
  }

  static report(feature: string, same: boolean, nativeMs: number, arkTsMs: number, detail: string = ''): void {
    const callback = ReaderNativeCompute.onShadowReport;
    if (!callback) return;
    const report = new ReaderNativeShadowReport();
    report.feature = feature;
    report.same = same;
    report.nativeMs = nativeMs;
    report.arkTsMs = arkTsMs;
    report.detail = detail;
    try {
      callback(report);
    } catch (_) {
    }
  }
}
