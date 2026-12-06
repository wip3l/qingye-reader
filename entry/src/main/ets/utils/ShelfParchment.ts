/**
 * 书柜“羊皮纸书封”与书脊书名的配色：纸色从原封面主色调出来（或从固定色板里按书分配），
 * 再由纸色推出书名墨色、压线、皮签等颜色。纯计算，不碰界面，Node 回归脚本直接加载。
 */

/** 一种纸面（或原封面底色）配出来的一套颜色，均为 #AARRGGBB / #RRGGBB。 */
export class ShelfParchmentLook {
  paper: string = '#EEEBE2';
  /** 纸色偏浅：书名用深墨、压印在下沿留一道浅光；否则用暖白、上沿一道暗边。 */
  light: boolean = true;
  ink: string = '#2B2622';
  /** 压印的两道边：浅底时 embossLight 在字下方，深底时 embossDark 在字上方。 */
  embossLight: string = '#73FFFFFF';
  embossDark: string = '#2E000000';
  /** 书脊上下两组横线、封面框线：一道暗线、紧贴一道亮线，看起来是压进纸里的。 */
  ruleDark: string = '#6B403830';
  ruleLight: string = '#80FFFFFF';
  /** 皮标的皮色：纸色同色相的深色。 */
  leather: string = '#3A2420';
  /** 原封面上直接印字时字外一圈柔边的颜色（纸色本身，略透明）。 */
  halo: string = '#F2EEEBE2';
}

export type ShelfRgb = number[];

/** 十二种固定纸色：米粉、象牙、酒红、薄荷、藕粉、灰绿、开心果、雾紫白、藏青、粉蓝、墨绿、奶油黄。 */
export const SHELF_PARCHMENT_PALETTE: string[] = [
  '#D8A9B4', '#EEEBE2', '#7C2230', '#A9D2B6', '#E7C6C8', '#4E6C56',
  '#BCCB98', '#EBE5EE', '#1F2B4B', '#A3CBD1', '#2F4A50', '#E9D99C'
];

export class ShelfParchment {
  /** 书脊书名四种样式。 */
  static readonly STYLE_SLIP: string = 'slip';
  static readonly STYLE_PRINT: string = 'print';
  static readonly STYLE_GILT: string = 'gilt';
  static readonly STYLE_LABEL: string = 'label';

  /** 金字、金线的渐变（横向扫过字面）与描线用的单色。 */
  static readonly GOLD_STOPS: Array<[string, number]> = [['#7A561C', 0], ['#F4DC95', 0.38], ['#C8993F', 0.58], ['#7D5A1D', 1]];
  static readonly GOLD_LINE: string = '#B48A3A';
  static readonly GOLD_LINE_LIGHT: string = '#BFFFECAA';

  static hash(text: string): number {
    let value = 2166136261;
    for (let index = 0; index < text.length; index++) {
      value ^= text.charCodeAt(index);
      value = Math.imul(value, 16777619);
    }
    return value >>> 0;
  }

  static paletteColor(key: string): string {
    return SHELF_PARCHMENT_PALETTE[ShelfParchment.hash(key) % SHELF_PARCHMENT_PALETTE.length];
  }

  static parseHex(hex: string): ShelfRgb | null {
    const value = (hex || '').trim().replace(/^#/, '');
    const body = value.length === 8 ? value.substring(2) : value;
    if (!/^[0-9a-fA-F]{6}$/.test(body)) return null;
    return [parseInt(body.substring(0, 2), 16), parseInt(body.substring(2, 4), 16), parseInt(body.substring(4, 6), 16)];
  }

  static toHex(rgb: ShelfRgb, alpha: number = 1): string {
    const part = (value: number): string => {
      const text = Math.round(Math.max(0, Math.min(255, value))).toString(16).toUpperCase();
      return text.length < 2 ? `0${text}` : text;
    };
    const head = alpha >= 1 ? '' : part(alpha * 255);
    return `#${head}${part(rgb[0])}${part(rgb[1])}${part(rgb[2])}`;
  }

  static toHsl(rgb: ShelfRgb): number[] {
    const r = rgb[0] / 255;
    const g = rgb[1] / 255;
    const b = rgb[2] / 255;
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    const l = (max + min) / 2;
    let h = 0;
    let s = 0;
    if (max !== min) {
      const d = max - min;
      s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
      if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
      else if (max === g) h = (b - r) / d + 2;
      else h = (r - g) / d + 4;
      h /= 6;
    }
    return [h, s, l];
  }

  static fromHsl(h: number, s: number, l: number): ShelfRgb {
    if (s <= 0) return [l * 255, l * 255, l * 255];
    const q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    const p = 2 * l - q;
    const channel = (t: number): number => {
      let x = t;
      if (x < 0) x += 1;
      if (x > 1) x -= 1;
      if (x < 1 / 6) return p + (q - p) * 6 * x;
      if (x < 1 / 2) return q;
      if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6;
      return p;
    };
    return [channel(h + 1 / 3) * 255, channel(h) * 255, channel(h - 1 / 3) * 255];
  }

  static luminance(rgb: ShelfRgb): number {
    return (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255;
  }

  /** WCAG 对比度（1–21）。 */
  static contrast(a: ShelfRgb, b: ShelfRgb): number {
    const relative = (rgb: ShelfRgb): number => {
      const channel = (value: number): number => {
        const c = value / 255;
        return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
      };
      return 0.2126 * channel(rgb[0]) + 0.7152 * channel(rgb[1]) + 0.0722 * channel(rgb[2]);
    };
    const x = relative(a);
    const y = relative(b);
    return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
  }

  /**
   * 封面主色调成纸色：饱和度压到一成到四成；看起来偏暗的（按人眼亮度，正红、深蓝都算）留在暗处，
   * 成酒红、藏青、墨绿一类，其余提成粉彩。封面原本很淡、很灰的也会落进粉彩区，不会变成死白。
   */
  static mute(rgb: ShelfRgb): ShelfRgb {
    const hsl = ShelfParchment.toHsl(rgb);
    const s = Math.max(0.10, Math.min(0.40, hsl[1] * 0.62));
    const l = ShelfParchment.luminance(rgb) < 0.4 ? Math.max(0.19, Math.min(0.30, hsl[2] * 0.7)) :
      Math.max(0.68, Math.min(0.87, 0.64 + (hsl[2] - 0.42) * 0.42));
    return ShelfParchment.fromHsl(hsl[0], s, l);
  }

  /**
   * 从取色器给的几种主要颜色（按占比从高到低）里挑一种当这本书的“主色”：占比越大越好，鲜艳的加分，
   * 免得大片灰白底压过封面上真正有代表性的颜色。proportions 缺省时按排位递减。
   */
  static pickTone(colors: ShelfRgb[], proportions: number[] = []): ShelfRgb | null {
    let best: ShelfRgb | null = null;
    let bestScore = -1;
    for (let index = 0; index < colors.length; index++) {
      const color = colors[index];
      if (!color || color.length < 3) continue;
      const weight = proportions.length > index && proportions[index] > 0 ? proportions[index] : 1 / (index + 1);
      const score = weight * (0.55 + ShelfParchment.toHsl(color)[1]);
      if (score > bestScore) {
        bestScore = score;
        best = color;
      }
    }
    return best;
  }

  /** 封面主色 → 纸色（#RRGGBB）；拿不到主色时用色板。 */
  static paperFromTone(tone: string, fallbackKey: string): string {
    const rgb = ShelfParchment.parseHex(tone);
    return rgb ? ShelfParchment.toHex(ShelfParchment.mute(rgb)) : ShelfParchment.paletteColor(fallbackKey);
  }

  /** 由底色推出整套颜色。底色可以是纸色，也可以是原封面主色（原封面书脊上直接印字时）。 */
  static look(base: string): ShelfParchmentLook {
    const rgb = ShelfParchment.parseHex(base) ?? [238, 235, 226];
    const hsl = ShelfParchment.toHsl(rgb);
    const look = new ShelfParchmentLook();
    look.paper = ShelfParchment.toHex(rgb);
    // 深墨、暖白两种字色里挑对比更高的那种；中间调的纸色也不会两边都发灰。
    const darkInk = ShelfParchment.fromHsl(hsl[0], Math.min(0.42, hsl[1] + 0.08), 0.15);
    const lightInk = ShelfParchment.fromHsl(hsl[0], 0.30, 0.93);
    look.light = ShelfParchment.contrast(darkInk, rgb) >= ShelfParchment.contrast(lightInk, rgb);
    look.ink = ShelfParchment.toHex(look.light ? darkInk : lightInk);
    look.embossLight = look.light ? '#73FFFFFF' : '#1FFFFFFF';
    look.embossDark = look.light ? '#2E000000' : '#73000000';
    look.ruleDark = look.light ? ShelfParchment.toHex(ShelfParchment.fromHsl(hsl[0], hsl[1], 0.25), 0.42) : '#6B000000';
    look.ruleLight = look.light ? '#80FFFFFF' : '#24FFFFFF';
    look.leather = ShelfParchment.toHex(ShelfParchment.fromHsl(hsl[0], look.light ? 0.38 : 0.22, look.light ? 0.22 : 0.11));
    look.halo = ShelfParchment.toHex(rgb, 0.95);
    return look;
  }

  /** 书名几乎全是英文字母时，书脊上整行侧着排（像西文书那样），不再一个字母一格。 */
  /**
   * 竖排书名里用字母拼的罗马数字（II、III、IV … XII）换成单个罗马数字字符，占一格：“三体III”逐字竖排会排成
   * 三个孤零零的 I。只换前后都不挨着字母数字的整段；单个字母（X、V、I）不动，它多半是书名本身的字。
   */
  static foldRomanNumerals(title: string): string {
    const values: string[] = ['II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII'];
    return (title || '').replace(/[A-Za-z0-9]+/g, (run: string): string => {
      const index = values.indexOf(run);
      return index >= 0 && run.length > 1 ? String.fromCharCode(0x2161 + index) : run;
    });
  }

  static isLatinTitle(title: string): boolean {
    const text = (title || '').trim();
    if (!text) return false;
    let latin = 0;
    for (const ch of text) {
      if (ch.charCodeAt(0) < 0x2E80) latin++;
    }
    return latin / Array.from(text).length >= 0.8;
  }
}
