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
 * 书柜摆件：闹钟、干花、烛台、收音机、地球仪、相框，每种一件。
 * 摆出哪几件存成逗号分隔的一串（一件不摆是 none），位置存成 `kind:层:比例;…`；位置按比例记，换了屏幕宽度也落在相近的地方。
 */
export class ShelfOrnaments {
  static readonly KINDS: string[] = ['clock', 'vase', 'candle', 'radio', 'globe', 'frame'];
  static readonly ALL: string = 'clock,vase,candle,radio,globe,frame';
  static readonly NONE: string = 'none';
  /** 一层上摆件加起来最多占这么宽以内，剩下的留给书。 */
  static readonly ROW_SPARE: number = 70;
  static readonly ROW_GAP: number = 12;

  static label(kind: string): string {
    if (kind === 'clock') return '闹钟';
    if (kind === 'vase') return '干花';
    if (kind === 'candle') return '烛台';
    if (kind === 'radio') return '收音机';
    if (kind === 'globe') return '地球仪';
    return '相框';
  }

  static width(kind: string): number {
    if (kind === 'clock') return 56;
    if (kind === 'radio') return 68;
    if (kind === 'vase') return 48;
    if (kind === 'candle') return 28;
    if (kind === 'globe') return 60;
    return 68;
  }

  static height(kind: string): number {
    if (kind === 'clock') return 64;
    if (kind === 'radio') return 56;
    if (kind === 'vase') return 90;
    if (kind === 'candle') return 82;
    if (kind === 'globe') return 88;
    return 60;
  }

  static normalizePieces(value: string): string {
    if (value === ShelfOrnaments.NONE) return ShelfOrnaments.NONE;
    const picked = (value || '').split(',');
    const kept = ShelfOrnaments.KINDS.filter((kind: string): boolean => picked.includes(kind));
    // 空串是没存过的旧数据，按全部摆出。
    if (kept.length === 0) return ShelfOrnaments.ALL;
    return kept.join(',');
  }

  static shown(pieces: string): string[] {
    const value = ShelfOrnaments.normalizePieces(pieces);
    return value === ShelfOrnaments.NONE ? [] : value.split(',');
  }

  static toggle(pieces: string, kind: string, on: boolean): string {
    const current = ShelfOrnaments.shown(pieces);
    const next = ShelfOrnaments.KINDS.filter((item: string): boolean =>
      item === kind ? on : current.includes(item));
    return next.length === 0 ? ShelfOrnaments.NONE : next.join(',');
  }

  static defaultPlace(kind: string): ShelfOrnamentPlace {
    const place = new ShelfOrnamentPlace();
    place.kind = kind;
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
      if (fields.length !== 3 || !ShelfOrnaments.KINDS.includes(fields[0])) continue;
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

  /** 把一件摆件挪到新位置后的整串位置。 */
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
