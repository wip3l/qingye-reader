import { ShelfParchment, ShelfRgb } from './ShelfParchment';

/**
 * 书柜里文件夹（分组）的一套用色。盒面优先铺主题的文件夹图片（textured 为 true，这时盒面上的字压在一层暗底上、用白字）；
 * 主题没有这张图时按主题色算：盒身由强调色和书架底色调和，盒内与暗面再压深，字色按底色的明暗选深或浅。
 */
export class ShelfFolderLook {
  /** 盒面铺的是主题图片，不是纯色。 */
  textured: boolean = false;
  body: string = '#D0C3B1';
  /** 盒身的暗面、描边。 */
  shade: string = '#96887A';
  /** 盒内、标签槽的底色，和压在上面的字色。 */
  inside: string = '#AB9C86';
  insideInk: string = '#3C2E1E';
  /** 直接写在盒面上的字。 */
  ink: string = '#5B4E40';
  /** 本数、束带用的强调色，和压在上面的字色。 */
  accent: string = '#342A20';
  accentInk: string = '#FFFFFF';
}

/** 文件夹样式的取值：window 开窗书盒、slipcase 函套、filebox 杂志盒、band 束带。 */
export const SHELF_FOLDER_STYLES: string[] = ['window', 'slipcase', 'filebox', 'band'];

export class ShelfFolderLooks {
  private static cacheKey: string = '';
  private static cached: ShelfFolderLook = new ShelfFolderLook();

  static normalizeStyle(value: string): string {
    return SHELF_FOLDER_STYLES.indexOf(value) >= 0 ? value : 'filebox';
  }

  static styleLabel(value: string): string {
    if (value === 'window') return '书盒';
    if (value === 'slipcase') return '函套';
    if (value === 'band') return '束带';
    return '杂志盒';
  }

  private static mix(a: ShelfRgb, b: ShelfRgb, amount: number): ShelfRgb {
    return [a[0] + (b[0] - a[0]) * amount, a[1] + (b[1] - a[1]) * amount, a[2] + (b[2] - a[2]) * amount];
  }

  /** 感知亮度 0–1。 */
  private static brightness(rgb: ShelfRgb): number {
    return (rgb[0] * 299 + rgb[1] * 587 + rgb[2] * 114) / 255000;
  }

  private static inkOn(rgb: ShelfRgb): string {
    return ShelfParchment.toHex(ShelfFolderLooks.brightness(rgb) > 0.56 ?
      ShelfFolderLooks.mix(rgb, [0, 0, 0], 0.72) : ShelfFolderLooks.mix(rgb, [255, 255, 255], 0.9));
  }

  /**
   * accent 是主题强调色，surface 是书架底色（带透明度的按不透明算）；任一个认不出来就退回牛皮纸色。
   * textured 表示盒面要铺主题图片：这时只有强调色还用得上。
   */
  static of(accent: string, surface: string, dark: boolean, textured: boolean): ShelfFolderLook {
    const key = `${accent}|${surface}|${dark ? 1 : 0}|${textured ? 1 : 0}`;
    if (key === ShelfFolderLooks.cacheKey) return ShelfFolderLooks.cached;
    const look = new ShelfFolderLook();
    const accentRgb = ShelfParchment.parseHex(accent);
    const surfaceRgb = ShelfParchment.parseHex(surface);
    if (dark) {
      look.body = '#8B8072';
      look.shade = '#5E564C';
      look.inside = '#6A5F52';
      look.insideInk = '#F3ECE1';
      look.ink = '#F3ECE1';
    }
    if (accentRgb) {
      look.accent = ShelfParchment.toHex(accentRgb);
      look.accentInk = ShelfFolderLooks.inkOn(accentRgb);
    }
    if (textured) {
      look.textured = true;
      look.inside = '#73000000';
      look.insideInk = '#FFFFFF';
      look.ink = '#FFFFFF';
      look.shade = '#59000000';
    } else if (accentRgb && surfaceRgb) {
      const body = ShelfFolderLooks.mix(accentRgb, surfaceRgb, dark ? 0.42 : 0.5);
      const inside = ShelfFolderLooks.mix(body, [0, 0, 0], dark ? 0.42 : 0.3);
      look.body = ShelfParchment.toHex(body);
      look.shade = ShelfParchment.toHex(ShelfFolderLooks.mix(body, [0, 0, 0], 0.28));
      look.inside = ShelfParchment.toHex(inside);
      look.insideInk = ShelfFolderLooks.inkOn(inside);
      look.ink = ShelfFolderLooks.inkOn(body);
    }
    ShelfFolderLooks.cacheKey = key;
    ShelfFolderLooks.cached = look;
    return look;
  }
}
