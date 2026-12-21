import { ReaderNightImage } from './ReaderNightImage';

/**
 * 夜间插图逐像素处理的 ArkTS 实现（BGRA_8888，就地改写）。平时由原生库算（ReaderNativeCompute），这里是原生不可用
 * 时的退回路径，也是调试包影子比对的基准；单独成模块，TaskPool 的并发函数可以直接导入。
 * 原生实现必须与这里逐字节一致：scripts/reader-native-parity-check.mjs。
 */
export class ReaderNightImagePixels {
  /** 自动模式的取样：每隔这么多个像素取一个。 */
  static readonly SAMPLE_STRIDE: number = 7;

  static apply(bytes: Uint8Array, mode: string): void {
    let invert = mode === ReaderNightImage.INVERT;
    if (mode === ReaderNightImage.AUTO) invert = ReaderNightImagePixels.autoInvert(bytes);
    if (invert) ReaderNightImagePixels.invertBgra(bytes); else ReaderNightImagePixels.dimBgra(bytes);
  }

  /** 取样后交给 ReaderNightImage.shouldInvert（它按 RGBA 读，这里把 BGRA 换成 RGBA）。 */
  static autoInvert(bgra: Uint8Array): boolean {
    const pixelCount = Math.floor(bgra.length / 4);
    const step = ReaderNightImagePixels.SAMPLE_STRIDE;
    const samples = new Uint8Array(Math.ceil(pixelCount / step) * 4);
    let out = 0;
    for (let pixel = 0; pixel < pixelCount; pixel += step) {
      const i = pixel * 4;
      samples[out] = bgra[i + 2];
      samples[out + 1] = bgra[i + 1];
      samples[out + 2] = bgra[i];
      samples[out + 3] = bgra[i + 3];
      out += 4;
    }
    return ReaderNightImage.shouldInvert(samples.subarray(0, out));
  }

  static dimBgra(bgra: Uint8Array): void {
    const k = ReaderNightImage.DIM_BRIGHTNESS;
    for (let i = 0; i + 3 < bgra.length; i += 4) {
      bgra[i] = Math.round(bgra[i] * k);
      bgra[i + 1] = Math.round(bgra[i + 1] * k);
      bgra[i + 2] = Math.round(bgra[i + 2] * k);
    }
  }

  /** 与 ReaderNightImage.invertMatrix 相同：亮度反转、色度保持，out = c − 2·a·L + a。 */
  static invertBgra(bgra: Uint8Array): void {
    const a = ReaderNightImage.INVERT_AMOUNT;
    const offset = a * 255;
    for (let i = 0; i + 3 < bgra.length; i += 4) {
      const alpha = bgra[i + 3];
      if (alpha === 0) continue;
      const b = bgra[i];
      const g = bgra[i + 1];
      const r = bgra[i + 2];
      // 偏移按不透明度缩放：预乘透明度的像素颜色不会超过透明度，半透明边缘也不会发亮。
      const shift = offset * alpha / 255 - 2 * a * (0.2126 * r + 0.7152 * g + 0.0722 * b);
      bgra[i] = Math.max(0, Math.min(255, Math.round(b + shift)));
      bgra[i + 1] = Math.max(0, Math.min(255, Math.round(g + shift)));
      bgra[i + 2] = Math.max(0, Math.min(255, Math.round(r + shift)));
    }
  }
}
