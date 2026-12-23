/** `#RRGGBB` 颜色文本的规范化，供设置读写与取色控件共用。 */
export class HexColor {
  /** ArkUI uses #AARRGGBB. Keep the existing RGB-only API for unrelated settings. */
  static parseAlpha(value: string): string {
    const color = (value || '').trim().replace(/^#/, '');
    return /^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(color) ? `#${color.toUpperCase()}` : '';
  }

  static normalizeAlpha(value: string, fallback: string): string {
    return HexColor.parseAlpha(value) || HexColor.parseAlpha(fallback) || '#007DFF';
  }

  static rgb(value: string): string {
    const color = HexColor.normalizeAlpha(value, '#007DFF');
    return color.length === 9 ? `#${color.substring(3)}` : color;
  }

  static alpha(value: string): number {
    const color = HexColor.parseAlpha(value);
    return color.length === 9 ? parseInt(color.substring(1, 3), 16) : 255;
  }

  static withOpacity(value: string, opacity: number): string {
    const alpha = Math.round(Math.max(0, Math.min(1, opacity)) * 255).toString(16).padStart(2, '0').toUpperCase();
    return `#${alpha}${HexColor.rgb(value).substring(1)}`;
  }

  /** 换成给定的两位十六进制透明度（不管原来有没有透明度）。value 不合法时按 rgb() 的默认色。 */
  static withAlphaHex(value: string, alphaHex: string): string {
    return `#${alphaHex}${HexColor.rgb(value).substring(1)}`;
  }

  /** 透明度乘上 opacity（0~1），原来不透明时等于 withOpacity。 */
  static multiplyOpacity(value: string, opacity: number): string {
    return HexColor.withOpacity(value, HexColor.alpha(value) / 255 * opacity);
  }

  /** 带透明度的颜色叠在 base 上看到的不透明 #RRGGBB；本来就不透明的原样返回（大写）。 */
  static over(value: string, base: string): string {
    const color = HexColor.parseAlpha(value);
    if (color.length !== 9) return color || HexColor.rgb(base);
    const alpha = parseInt(color.substring(1, 3), 16) / 255;
    const top = color.substring(3);
    const bottom = HexColor.rgb(base).substring(1);
    let result = '#';
    for (let i = 0; i < 6; i += 2) {
      const channel = Math.round(parseInt(top.substring(i, i + 2), 16) * alpha +
        parseInt(bottom.substring(i, i + 2), 16) * (1 - alpha));
      result += channel.toString(16).padStart(2, '0');
    }
    return result.toUpperCase();
  }

  /**
   * 实心底色上的文字、图标用黑还是白：白字对比度够 3:1 就用白字，底色再亮（相对亮度超过 0.3）才换黑字。
   * 浅色模式的强调色都没到这条线，只有深色模式里偏亮的强调色会换。
   */
  static onFill(color: string): string {
    const rgb = HexColor.rgb(color);
    const channels = [1, 3, 5].map((start: number): number => {
      const value = parseInt(rgb.substring(start, start + 2), 16) / 255;
      return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
    });
    return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722 > 0.3 ? '#000000' : '#FFFFFF';
  }

  /** 红绿蓝最多差多少还算黑、白、灰。带一点冷暖的近黑近白也算，低饱和的青灰、墨绿（差 27 以上）不算。 */
  private static readonly NEUTRAL_CHROMA: number = 16;

  /** 颜色是不是黑、白、灰（看不出色相）。透明度不参与判断。 */
  static isNeutral(color: string): boolean {
    const rgb = HexColor.rgb(color);
    const channels = [1, 3, 5].map((start: number): number => parseInt(rgb.substring(start, start + 2), 16));
    return Math.max(...channels) - Math.min(...channels) <= HexColor.NEUTRAL_CHROMA;
  }

  private static readonly WITH_HASH: RegExp = /^#[0-9a-fA-F]{6}$/;
  private static readonly WITHOUT_HASH: RegExp = /^[0-9a-fA-F]{6}$/;

  /** 合法的六位十六进制颜色（可不带 #）返回大写的 `#RRGGBB`，否则返回空串。 */
  static parse(value: string): string {
    const text = (value || '').trim();
    if (HexColor.WITH_HASH.test(text)) return text.toUpperCase();
    if (HexColor.WITHOUT_HASH.test(text)) return `#${text.toUpperCase()}`;
    return '';
  }

  /**
   * value 不合法时退回 fallback。给了 lastResort 时 fallback 也会被校验，两者都不合法就用 lastResort；
   * 不给 lastResort 时 fallback 原样返回（调用方自己保证它可用）。
   */
  static normalize(value: string, fallback: string, lastResort: string = ''): string {
    const parsed = HexColor.parse(value);
    if (parsed) return parsed;
    if (!lastResort) return fallback;
    return HexColor.parse(fallback) || lastResort;
  }
}
