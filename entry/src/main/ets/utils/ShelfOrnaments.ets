/** 一件摆件摆在哪：第几层搁板（从 0 起，只数放书的层），横向位置是它左边在这一层可摆范围里的比例（0–1）。 */
export class ShelfOrnamentPlace {
  kind: string = '';
  row: number = 0;
  ratio: number = 0;
}

/** 一次拖动：拿起时的位置和滚动量，手指挪了多少，眼下会落在哪一层的哪里。坐标都是书架页根节点里的 vp。 */
export class ShelfOrnamentDrag {
  kind: string = '';
  pageKey: string = '';
  startRow: number = 0;
  startX: number = 0;
  rectX: number = 0;
  rectY: number = 0;
  startScroll: number = 0;
  shelves: number = 1;
  offsetX: number = 0;
  offsetY: number = 0;
  row: number = 0;
  x: number = 0;
}

/** 书柜里贴着物件的提示气泡：x 是气泡中线、y 是贴着物件那一边的位置（书架页根节点里的 vp），below 时气泡在物件下面，arrow 是尖角相对中线的偏移。 */
export class ShelfHintBubble {
  x: number = 0;
  y: number = 0;
  below: boolean = false;
  arrow: number = 0;
}

/**
 * 一件图片摆件：用户自己上传的（图存在 filesDir/shelf_ornaments 下，名单的读写在 ShelfCustomOrnamentStore），
 * 或当前主题包自带的（ShelfThemeOrnaments 从主题包登记进来，packageId 非空）。
 * 这里只放排书、画图要用的数据，不碰文件，排书的 Node 回归也能直接用。
 */
export class ShelfCustomOrnament {
  /** 它在摆件串、位置串里的 kind：用户摆件是 u 开头的小写字母数字，主题摆件是 p.<包 ID>.<包内 id>。 */
  id: string = '';
  name: string = '';
  /** 图在 shelf_ornaments 目录里的文件名。 */
  file: string = '';
  /** 运行时按 file 拼好的 file:// 地址，不存盘。 */
  uri: string = '';
  /** 深色模式换的那张（只有主题摆件会有），空着时深色也用 uri。 */
  uriDark: string = '';
  /** 主题摆件来自哪个主题包；用户摆件为空。 */
  packageId: string = '';
  /** 裁掉透明边以后的宽高比（宽 / 高）。 */
  aspect: number = 1;
  /** 想要的高度（vp）；太宽时按 CUSTOM_MAX_WIDTH 等比缩小。 */
  height: number = 66;
  /** 点一下：none 不动、sway 轻轻晃、hop 弹一下。 */
  effect: string = 'sway';
  dimInDark: boolean = true;
  /** 从哪来的：image 图片、svg、cutout 照片抠图、theme 主题包。只用来显示。 */
  source: string = 'image';
  createdAt: number = 0;
  /** 最后一次改名字、大小、动效或换图的时间（毫秒）；云同步两台设备都改了时以后改的为准。旧数据为 0，按 createdAt 算。 */
  updatedAt: number = 0;
}

/**
 * 书柜摆件：闹钟、干花、烛台、收音机、地球仪、相框，每种一件；再加上用户上传的（最多 CUSTOM_MAX 件）和当前主题包自带的。
 * 摆出哪几件存成逗号分隔的一串（一件不摆是 none），位置存成 `kind:层:比例;…`；位置按比例记，换了屏幕宽度也落在相近的地方。
 * 用户摆件的 kind 是它的 id（u 开头），主题摆件是 p.<包 ID>.<包内 id>。名单读进来之前、或换成了别的主题时，
 * 串里的这些 kind 照样保留，只是暂时不摆出来；换回那套主题就按原来的位置摆回。
 */
export class ShelfOrnaments {
  static readonly KINDS: string[] = ['clock', 'vase', 'candle', 'radio', 'globe', 'frame'];
  static readonly ALL: string = 'clock,vase,candle,radio,globe,frame';
  static readonly NONE: string = 'none';
  /** 一层上摆件加起来最多占这么宽以内，剩下的留给书。 */
  static readonly ROW_SPARE: number = 70;
  static readonly ROW_GAP: number = 12;
  static readonly CUSTOM_MAX: number = 12;
  /** 书柜一层高 148、书最高 138，用户摆件的高度在这个范围里调。 */
  static readonly CUSTOM_MIN_HEIGHT: number = 40;
  static readonly CUSTOM_MAX_HEIGHT: number = 130;
  /** 再宽就太占一层了，宽图按这个宽度等比缩小。 */
  static readonly CUSTOM_MAX_WIDTH: number = 120;
  private static customList: ShelfCustomOrnament[] = [];
  private static themeList: ShelfCustomOrnament[] = [];

  static setCustoms(list: ShelfCustomOrnament[]): void {
    ShelfOrnaments.customList = list.slice();
  }

  static customs(): ShelfCustomOrnament[] {
    return ShelfOrnaments.customList;
  }

  static isCustomId(kind: string): boolean {
    return /^u[0-9a-z]{3,24}$/.test(kind || '');
  }

  static custom(kind: string): ShelfCustomOrnament | undefined {
    if (!ShelfOrnaments.isCustomId(kind)) return undefined;
    return ShelfOrnaments.customList.find((item: ShelfCustomOrnament): boolean => item.id === kind);
  }

  /** 当前主题包自带的摆件（换主题时整组换掉）。 */
  static setThemeOrnaments(list: ShelfCustomOrnament[]): void {
    ShelfOrnaments.themeList = list.slice();
  }

  static themeOrnaments(): ShelfCustomOrnament[] {
    return ShelfOrnaments.themeList;
  }

  /**
   * 主题 ID 里的冒号换成点：主题包的主题 ID 是 pack:<包ID>，而位置串用冒号分隔字段，
   * 带冒号的 kind 既通不过 isThemeId，也会把位置串拆坏（摆件被当成内置相框画、点不了也摆不了）。
   */
  static themeKind(themeId: string, itemId: string): string {
    return `p.${(themeId || '').replace(/:/g, '.')}.${itemId}`;
  }

  static isThemeId(kind: string): boolean {
    return /^p\.[A-Za-z0-9._-]{1,80}\.[a-z0-9][a-z0-9_-]{0,23}$/.test(kind || '');
  }

  /** 主题摆件 kind 里的包 ID；不是主题摆件时为空。 */
  static themePackageOf(kind: string): string {
    if (!ShelfOrnaments.isThemeId(kind)) return '';
    return kind.substring(2, kind.lastIndexOf('.'));
  }

  /** 用图片画的摆件（用户上传或主题自带），宽高、名字都从名单里取。 */
  static isImageId(kind: string): boolean {
    return ShelfOrnaments.isCustomId(kind) || ShelfOrnaments.isThemeId(kind);
  }

  static image(kind: string): ShelfCustomOrnament | undefined {
    if (ShelfOrnaments.isCustomId(kind)) return ShelfOrnaments.custom(kind);
    if (!ShelfOrnaments.isThemeId(kind)) return undefined;
    return ShelfOrnaments.themeList.find((item: ShelfCustomOrnament): boolean => item.id === kind);
  }

  /** 按想要的高度和宽高比算出实际画多宽、多高（vp）。 */
  static customWidthOf(aspect: number, height: number): number {
    return Math.max(8, Math.round(Math.min(ShelfOrnaments.CUSTOM_MAX_WIDTH, height * Math.max(0.05, aspect))));
  }

  static customHeightOf(aspect: number, height: number): number {
    const safe = Math.max(0.05, aspect);
    const clamped = Math.max(ShelfOrnaments.CUSTOM_MIN_HEIGHT, Math.min(ShelfOrnaments.CUSTOM_MAX_HEIGHT, height));
    return Math.max(8, Math.round(clamped * safe > ShelfOrnaments.CUSTOM_MAX_WIDTH ?
      ShelfOrnaments.CUSTOM_MAX_WIDTH / safe : clamped));
  }

  static label(kind: string): string {
    if (ShelfOrnaments.isImageId(kind)) return ShelfOrnaments.image(kind)?.name || '摆件';
    if (kind === 'clock') return '闹钟';
    if (kind === 'vase') return '干花';
    if (kind === 'candle') return '烛台';
    if (kind === 'radio') return '收音机';
    if (kind === 'globe') return '地球仪';
    return '相框';
  }

  static width(kind: string): number {
    if (ShelfOrnaments.isImageId(kind)) {
      const item = ShelfOrnaments.image(kind);
      return item ? ShelfOrnaments.customWidthOf(item.aspect, item.height) : 48;
    }
    if (kind === 'clock') return 56;
    if (kind === 'radio') return 68;
    if (kind === 'vase') return 48;
    if (kind === 'candle') return 28;
    if (kind === 'globe') return 60;
    return 68;
  }

  static height(kind: string): number {
    if (ShelfOrnaments.isImageId(kind)) {
      const item = ShelfOrnaments.image(kind);
      return item ? ShelfOrnaments.customHeightOf(item.aspect, item.height) : 48;
    }
    if (kind === 'clock') return 64;
    if (kind === 'radio') return 56;
    if (kind === 'vase') return 90;
    if (kind === 'candle') return 82;
    if (kind === 'globe') return 88;
    return 60;
  }

  /** 内置的按固定顺序在前，用户摆件、主题摆件按摆出的先后跟在后面；不认识的丢掉。 */
  static normalizePieces(value: string): string {
    if (value === ShelfOrnaments.NONE) return ShelfOrnaments.NONE;
    const picked = (value || '').split(',');
    const kept = ShelfOrnaments.KINDS.filter((kind: string): boolean => picked.includes(kind));
    const customs = picked.filter((kind: string, index: number): boolean =>
      ShelfOrnaments.isImageId(kind) && picked.indexOf(kind) === index);
    // 空串是没存过的旧数据，按全部摆出。
    if (kept.length === 0 && customs.length === 0) return ShelfOrnaments.ALL;
    return kept.concat(customs).join(',');
  }

  /** 眼下摆出来的：名单里已经没有（或还没读进来）的用户摆件、不是当前主题的主题摆件不算。 */
  static shown(pieces: string): string[] {
    const value = ShelfOrnaments.normalizePieces(pieces);
    if (value === ShelfOrnaments.NONE) return [];
    return value.split(',').filter((kind: string): boolean =>
      !ShelfOrnaments.isImageId(kind) || ShelfOrnaments.image(kind) !== undefined);
  }

  static toggle(pieces: string, kind: string, on: boolean): string {
    const value = ShelfOrnaments.normalizePieces(pieces);
    // 这里不按名单过滤：名单还没读进来、或换了主题时也不能把别的用户摆件、主题摆件弄丢。
    const current = value === ShelfOrnaments.NONE ? [] : value.split(',');
    const next = ShelfOrnaments.KINDS.filter((item: string): boolean =>
      item === kind ? on : current.includes(item));
    current.forEach((item: string): void => {
      if (ShelfOrnaments.isImageId(item) && item !== kind) next.push(item);
    });
    if (on && ShelfOrnaments.isImageId(kind)) next.push(kind);
    return next.length === 0 ? ShelfOrnaments.NONE : next.join(',');
  }

  static defaultPlace(kind: string): ShelfOrnamentPlace {
    const place = new ShelfOrnamentPlace();
    place.kind = kind;
    if (ShelfOrnaments.isThemeId(kind)) {
      // 主题摆件按包里的先后错开，和用户摆件岔开层；那层放不下时排书会顺延。
      const index = Math.max(0, ShelfOrnaments.themeList.findIndex((item: ShelfCustomOrnament): boolean => item.id === kind));
      place.row = (index * 2) % 6;
      place.ratio = [0.42, 0.8, 0.16][index % 3];
      return place;
    }
    if (ShelfOrnaments.isCustomId(kind)) {
      // 用户摆件按添加的先后错开到不同的层；那层放不下时排书会顺延。
      const index = Math.max(0, ShelfOrnaments.customList.findIndex((item: ShelfCustomOrnament): boolean => item.id === kind));
      place.row = (index * 2 + 1) % 6;
      place.ratio = [0.72, 0.3, 0.55][index % 3];
      return place;
    }
    if (kind === 'clock') {
      place.row = 0;
      place.ratio = 0.96;
    } else if (kind === 'vase') {
      place.row = 1;
      place.ratio = 0.5;
    } else if (kind === 'candle') {
      place.row = 2;
      place.ratio = 0.97;
    } else if (kind === 'radio') {
      place.row = 3;
      place.ratio = 0.38;
    } else if (kind === 'globe') {
      place.row = 4;
      place.ratio = 0.9;
    } else {
      place.row = 5;
      place.ratio = 0.24;
    }
    return place;
  }

  static normalizePlaces(text: string): string {
    const parts: string[] = [];
    ShelfOrnaments.parsePlaces(text).forEach((place: ShelfOrnamentPlace): void => {
      parts.push(`${place.kind}:${place.row}:${place.ratio}`);
    });
    return parts.join(';');
  }

  private static parsePlaces(text: string): ShelfOrnamentPlace[] {
    const places: ShelfOrnamentPlace[] = [];
    for (const part of (text || '').split(';')) {
      const fields = part.split(':');
      if (fields.length !== 3 || (!ShelfOrnaments.KINDS.includes(fields[0]) && !ShelfOrnaments.isImageId(fields[0]))) {
        continue;
      }
      const row = Number(fields[1]);
      const ratio = Number(fields[2]);
      if (!Number.isInteger(row) || row < 0 || row > 9999 || !(ratio >= 0 && ratio <= 1)) continue;
      if (places.some((item: ShelfOrnamentPlace): boolean => item.kind === fields[0])) continue;
      const place = new ShelfOrnamentPlace();
      place.kind = fields[0];
      place.row = row;
      place.ratio = Math.round(ratio * 1000) / 1000;
      places.push(place);
    }
    return places;
  }

  /** 摆出来的每一件及其位置：存过的用存的，没存过的用默认位置。 */
  static places(pieces: string, placesText: string): ShelfOrnamentPlace[] {
    const stored = ShelfOrnaments.parsePlaces(placesText);
    return ShelfOrnaments.shown(pieces).map((kind: string): ShelfOrnamentPlace => {
      const found = stored.find((item: ShelfOrnamentPlace): boolean => item.kind === kind);
      return found ? found : ShelfOrnaments.defaultPlace(kind);
    });
  }

  /** 去掉一件摆件记下的位置（删除用户摆件时用）。 */
  static withoutPlace(placesText: string, kind: string): string {
    return ShelfOrnaments.parsePlaces(placesText).filter((item: ShelfOrnamentPlace): boolean => item.kind !== kind)
      .map((place: ShelfOrnamentPlace): string => `${place.kind}:${place.row}:${place.ratio}`).join(';');
  }

  /** 把一件摆件挪到新位置后的整串位置。 */
  /** 把一件摆件记下的位置交给另一件（主题摆件留一份到“我的摆件”时，新的那件接着摆在原处）。 */
  static movePlace(placesText: string, from: string, to: string): string {
    return ShelfOrnaments.parsePlaces(placesText).filter((item: ShelfOrnamentPlace): boolean => item.kind !== to)
      .map((place: ShelfOrnamentPlace): string => `${place.kind === from ? to : place.kind}:${place.row}:${place.ratio}`)
      .join(';');
  }

  static withPlace(placesText: string, kind: string, row: number, ratio: number): string {
    const places = ShelfOrnaments.parsePlaces(placesText).filter((item: ShelfOrnamentPlace): boolean => item.kind !== kind);
    const moved = new ShelfOrnamentPlace();
    moved.kind = kind;
    moved.row = Math.max(0, Math.round(row));
    moved.ratio = Math.round(Math.max(0, Math.min(1, ratio)) * 1000) / 1000;
    places.push(moved);
    return places.map((place: ShelfOrnamentPlace): string => `${place.kind}:${place.row}:${place.ratio}`).join(';');
  }
}
