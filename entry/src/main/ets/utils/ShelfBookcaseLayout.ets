import { Book, BookGroup, BookTypeSupport } from '@legado/sourceengine';
import { ShelfTileSortEntry } from '../core/book/ShelfDataSources';
import { ShelfOrnamentPlace, ShelfOrnaments } from './ShelfOrnaments';

/**
 * 书柜里一层上的一件东西，x 是它在这一层可摆放区域里的左边位置（vp）。
 * kind：book 立着的书（angle > 0 时以书底右角为轴往右斜靠）、lie 平放的一摞书、rec 有声书唱片封套、box 分组书盒、
 * deco 摆件、end 层末的书挡。
 */
export class ShelfCaseItem {
  kind: string = 'book';
  key: string = '';
  x: number = 0;
  width: number = 0;
  height: number = 0;
  angle: number = 0;
  book: Book | null = null;
  /** 平放的一摞，从下往上。 */
  books: Book[] = [];
  lengths: number[] = [];
  thicks: number[] = [];
  shifts: number[] = [];
  group: BookGroup | null = null;
  deco: string = '';
  /** 在第几层搁板上（只数放书的层）。 */
  row: number = 0;
  /** 固定展开的书：封面一直转出来，width 含封面转出来占的那一截。 */
  open: boolean = false;
  /** 这件东西由哪几件组成（见 ShelfCaseArrangeStore 的件 key）：一摞平放的书是每本一件，书挡没有。 */
  pieces: string[] = [];
  /** 它左边比挨着排多空出的宽度（散开或手动摆出来的空位）。 */
  gap: number = 0;
}

/** 书柜的一层；header 不为空时是多选“展开文件夹”的分段标题行，没有柜格。 */
export class ShelfCaseRow {
  key: string = '';
  header: ShelfTileSortEntry | null = null;
  items: ShelfCaseItem[] = [];
  /** 第几层搁板（只数放书的层）；标题行是 -1。 */
  index: number = -1;
}

/** 排书柜用的选项：书的摆放、每层留白、层末书挡、每本书单独定的摆放，以及手动排序时这一页记下的各层。 */
export class ShelfCaseOptions {
  tidy: boolean = false;
  slack: string = 'some';
  ends: boolean = true;
  poses: Map<string, string> = new Map<string, string>();
  /** 手动排序下这一页每层放了什么（件 key）；null 时按先后自动装层。 */
  rows: string[][] | null = null;
  /** 每层没放满时空位放在哪：scatter 散开、left 靠左。 */
  spacing: string = 'scatter';
  /** 手动排序下这一页记下的空位（件 key → 它左边多空出的宽度）；null 时散开按层号自动分。 */
  gaps: Map<string, number> | null = null;
  /** 分组书盒占多宽；null 时都是 BOX_WIDTH（“束带”样式按露出的本数收窄）。 */
  boxWidth: ((group: BookGroup) => number) | null = null;
  /** 固定展开的书在书脊右边还要多占多宽（封面转出来的那一截）；null 时按书高的 0.6 估。 */
  openReach: ((book: Book, height: number) => number) | null = null;
}

/** 一件能摆上书柜的东西：一本书（含有声书）、一个分组书盒或一件摆件。 */
export class ShelfCasePiece {
  key: string = '';
  kind: string = 'book';
  book: Book | null = null;
  group: BookGroup | null = null;
  deco: string = '';
}

/** 一层里排好的一件：sep 的东西（平放的一摞、唱片、书盒、摆件）和两边隔得开一点。 */
class ShelfCaseUnit {
  item: ShelfCaseItem = new ShelfCaseItem();
  sep: boolean = false;
}

/** 一层排出来的样子：各件（层末有书挡时最后一件是书挡）和不算书挡占了多宽。 */
export class ShelfCaseRowPlan {
  items: ShelfCaseItem[] = [];
  width: number = 0;
}

/**
 * 排书器：认得这一页的每一件东西，按选项把一串件排成一层。拖动时页面拿它预排，所以和装层分开。
 */
export class ShelfCasePlanner {
  readonly width: number;
  readonly options: ShelfCaseOptions;
  private pieces: Map<string, ShelfCasePiece> = new Map<string, ShelfCasePiece>();
  private widthCache: Map<string, number> = new Map<string, number>();

  constructor(width: number, options: ShelfCaseOptions) {
    this.width = width;
    this.options = options;
  }

  add(piece: ShelfCasePiece): void {
    this.pieces.set(piece.key, piece);
  }

  has(key: string): boolean {
    return this.pieces.has(key);
  }

  piece(key: string): ShelfCasePiece | undefined {
    return this.pieces.get(key);
  }

  /** 一本书眼下要的摆放：单独设过的照设的，没设过（自动）按“书的摆放”和书自己的哈希取。 */
  poseOf(book: Book): string {
    const set = this.options.poses.get(book.bookUrl) ?? '';
    if (set) return set;
    return ShelfBookcaseLayout.autoPose(book, this.options.tidy);
  }

  /** 普通的书（不是有声书）才能竖放、斜靠、平放。 */
  private plain(piece: ShelfCasePiece | undefined): boolean {
    return !!piece && piece.kind === 'book' && !!piece.book && !BookTypeSupport.isAudio(piece.book);
  }

  /** 一串件不放书挡时排出来多宽。 */
  rowWidth(keys: string[]): number {
    const id = keys.join('\n');
    const cached = this.widthCache.get(id);
    if (cached !== undefined) return cached;
    const width = this.layoutRow(keys, false, 0, ShelfCasePlanner.PACKED).width;
    if (this.widthCache.size > 4000) this.widthCache.clear();
    this.widthCache.set(id, width);
    return width;
  }

  /** 不留空位：一件挨一件排。 */
  static readonly PACKED: Map<string, number> = new Map<string, number>();

  /**
   * 把一串件排成一层：先定每本书最终的摆放（斜靠要有依靠，连续平放的摞成一摞，一摞最多四本），再从左往右一件件摆，
   * 每件左边按 gaps 多空出一截（没给就按 rowGaps：靠左不空、手动摆过的照记下的、其余按层号散开）；空位加起来放不下时
   * 从右往左收。allowEnd 时每本书（或一摞）右边空得下就立一个书挡。斜靠的书右边要紧挨着一本立着的书，或者靠在书挡上，
   * 两样都没有就立正重排。
   */
  layoutRow(keys: string[], allowEnd: boolean, row: number, gaps?: Map<string, number>): ShelfCaseRowPlan {
    const extra = gaps ?? this.rowGaps(keys, row);
    const pieces: ShelfCasePiece[] = [];
    for (const key of keys) {
      const piece = this.pieces.get(key);
      if (piece) pieces.push(piece);
    }
    const fin: string[] = pieces.map((piece: ShelfCasePiece): string =>
      this.plain(piece) ? this.poseOf(piece.book as Book) : piece.kind);
    for (let index = fin.length - 1; index >= 0; index--) {
      if (fin[index] !== 'lean') continue;
      const leansOnBook = index + 1 < fin.length && fin[index + 1] === 'stand' &&
        (extra.get(pieces[index + 1].key) ?? 0) <= 0;
      if (!leansOnBook && !allowEnd) fin[index] = 'stand';
    }
    for (let pass = 0; pass < 8; pass++) {
      const plan = this.placeRow(pieces, fin, allowEnd, row, extra);
      const loose = ShelfCasePlanner.looseLean(plan.items);
      if (loose < 0) return plan;
      const at = pieces.findIndex((piece: ShelfCasePiece): boolean => piece.key === plan.items[loose].pieces[0]);
      if (at < 0) break;
      fin[at] = 'stand';
    }
    return this.placeRow(pieces, fin.map((pose: string): string => pose === 'lean' ? 'stand' : pose), allowEnd, row, extra);
  }

  /** 排好的一层里第一本没有依靠的斜靠的书（右边既不是紧挨着的立着的书，也不是书挡）；都靠住了返回 -1。 */
  private static looseLean(items: ShelfCaseItem[]): number {
    for (let index = 0; index < items.length; index++) {
      const item = items[index];
      if (item.kind !== 'book' || item.angle <= 0) continue;
      const next = index + 1 < items.length ? items[index + 1] : null;
      const ok = !!next && (next.kind === 'end' || (next.kind === 'book' && next.angle === 0 &&
        next.x - (item.x + item.width) <= ShelfBookcaseLayout.GAP + 0.5));
      if (!ok) return index;
    }
    return -1;
  }

  /** 按定好的摆放把一串件做成一层层上的东西（还没定位置）：sep 的（平放的一摞、唱片、书盒、摆件）和两边隔得开一点。 */
  private buildUnits(pieces: ShelfCasePiece[], fin: string[], row: number): ShelfCaseUnit[] {
    const units: ShelfCaseUnit[] = [];
    let index = 0;
    while (index < pieces.length) {
      const piece = pieces[index];
      const unit = new ShelfCaseUnit();
      const item = unit.item;
      item.row = row;
      if (fin[index] === 'lie') {
        item.kind = 'lie';
        let length = 0;
        let height = 0;
        while (index < pieces.length && fin[index] === 'lie' && item.books.length < 4) {
          const lying = pieces[index].book as Book;
          const layer = item.books.length;
          const lieLength = ShelfBookcaseLayout.lieLength(lying);
          const shift = layer === 0 ? 0 : ShelfBookcaseLayout.hash(lying.bookUrl) % 7;
          item.books.push(lying);
          item.pieces.push(pieces[index].key);
          item.lengths.push(lieLength);
          item.thicks.push(ShelfBookcaseLayout.lieThick(lying));
          item.shifts.push(shift);
          length = Math.max(length, lieLength + shift);
          height += ShelfBookcaseLayout.lieThick(lying);
          index++;
        }
        item.width = length + 2;
        item.height = height;
        item.key = `lie_${item.books[0].bookUrl}`;
        unit.sep = true;
        units.push(unit);
        continue;
      }
      item.pieces.push(piece.key);
      if (piece.kind === 'box' && piece.group) {
        item.kind = 'box';
        item.group = piece.group;
        const boxWidth = this.options.boxWidth;
        item.width = boxWidth ? boxWidth(piece.group as BookGroup) : ShelfBookcaseLayout.BOX_WIDTH;
        item.height = ShelfBookcaseLayout.BOX_HEIGHT;
        item.key = `box_${piece.group.groupId}`;
        unit.sep = true;
      } else if (piece.kind === 'deco') {
        item.kind = 'deco';
        item.deco = piece.deco;
        item.width = ShelfBookcaseLayout.decoWidth(piece.deco);
        item.height = ShelfBookcaseLayout.decoHeight(piece.deco);
        item.key = `deco_${piece.deco}`;
        unit.sep = true;
      } else if (piece.book && BookTypeSupport.isAudio(piece.book)) {
        item.kind = 'rec';
        item.book = piece.book;
        item.width = ShelfBookcaseLayout.REC_WIDTH;
        item.height = ShelfBookcaseLayout.REC_SLEEVE;
        item.key = `rec_${piece.book.bookUrl}`;
        unit.sep = true;
      } else if (piece.book) {
        item.kind = 'book';
        item.book = piece.book;
        item.height = ShelfBookcaseLayout.spineHeight(piece.book);
        item.key = `book_${piece.book.bookUrl}`;
        if (fin[index] === 'lean') {
          item.angle = ShelfBookcaseLayout.leanAngle(piece.book);
          item.width = ShelfBookcaseLayout.leanWidth(piece.book, item.angle);
        } else if (fin[index] === 'open') {
          // 固定展开：书脊加封面转出来的那一截都算它的，两边隔开一点，转出来的封面不压着别的东西。
          const reach = this.options.openReach ? this.options.openReach(piece.book, item.height) : item.height * 0.6;
          item.open = true;
          item.width = ShelfBookcaseLayout.spineWidth(piece.book) + Math.round(reach);
          unit.sep = true;
        } else {
          item.width = ShelfBookcaseLayout.spineWidth(piece.book);
        }
      }
      units.push(unit);
      index++;
    }
    return units;
  }

  private placeRow(pieces: ShelfCasePiece[], fin: string[], allowEnd: boolean, row: number,
    extra: Map<string, number>): ShelfCaseRowPlan {
    const units = this.buildUnits(pieces, fin, row);
    const count = units.length;
    const naturals: number[] = [];
    const gaps: number[] = [];
    let total = 0;
    units.forEach((unit: ShelfCaseUnit, at: number): void => {
      const natural = at === 0 ? 0 : (units[at - 1].sep || unit.sep ? ShelfBookcaseLayout.OBJECT_GAP : ShelfBookcaseLayout.GAP);
      const gap = Math.max(0, Math.round(extra.get(unit.item.pieces[0] ?? '') ?? 0));
      naturals.push(natural);
      gaps.push(gap);
      total += natural + gap + unit.item.width;
    });
    // 空位加起来放不下：从最右边的空位收起，被推到头的再往左挤。
    let over = total - this.width;
    for (let at = count - 1; at >= 0 && over > 0; at--) {
      const take = Math.min(gaps[at], over);
      gaps[at] -= take;
      over -= take;
    }
    let cursor = 0;
    units.forEach((unit: ShelfCaseUnit, at: number): void => {
      cursor += naturals[at] + gaps[at];
      unit.item.x = cursor;
      unit.item.gap = gaps[at];
      cursor += unit.item.width;
    });
    const plan = new ShelfCaseRowPlan();
    plan.width = cursor;
    let ends = 0;
    units.forEach((unit: ShelfCaseUnit, at: number): void => {
      const item = unit.item;
      plan.items.push(item);
      if (!allowEnd || (item.kind !== 'book' && item.kind !== 'lie')) return;
      // 书挡立在这本书（这一摞）右边的空里，和下一件至少隔 3；层末离搁板右端至少 5。
      const limit = at + 1 < count ? units[at + 1].item.x - 3 : this.width - 5;
      let x = item.x + item.width + 1;
      if (item.kind === 'book' && item.angle > 0 && item.book) {
        // 斜靠的书靠在书挡上沿：书挡的左上角落在书的右边线上（轴在书底右角，x + 书宽·cos），书顶越过书挡一点。
        const radians = item.angle * Math.PI / 180;
        x = Math.round(item.x + ShelfBookcaseLayout.spineWidth(item.book) * Math.cos(radians) +
          ShelfBookcaseLayout.END_HEIGHT * Math.tan(radians));
      }
      if (x + ShelfBookcaseLayout.END_WIDTH > limit) return;
      const end = new ShelfCaseItem();
      end.kind = 'end';
      end.x = x;
      end.width = ShelfBookcaseLayout.END_WIDTH;
      end.height = ShelfBookcaseLayout.END_HEIGHT;
      end.row = row;
      end.key = `end${ends}`;
      ends++;
      plan.items.push(end);
    });
    return plan;
  }

  /** 这一层眼下的空位：靠左不留；手动摆过的照记下的；其余按层号散开（wants 是摆件想放的位置）。 */
  rowGaps(keys: string[], row: number, wants?: Map<string, number>): Map<string, number> {
    if (this.options.spacing === 'left') return ShelfCasePlanner.PACKED;
    if (this.options.gaps) return this.options.gaps;
    return this.scatterGaps(keys, row, wants);
  }

  /**
   * 散开：挨着的书（立着、斜靠、平放）算一团，书盒、唱片、摆件各自成一团，五件以上的一团书按层号可能从中间分成两团。
   * 这一层剩下的空按层号取的权重分到层首和团与团之间（层首压低一点，偶尔让一个缝特别宽），层尾是分剩的；放书挡时每团书
   * 右边先留出书挡的位置。同一层同样的东西每次排出来都一样；salt 不为 0 时换一种分法。
   * wants 里的件（摆件）直接放在它想放的位置上，被它挡住的往右推。
   */
  scatterGaps(keys: string[], row: number, wants?: Map<string, number>, salt: number = 0): Map<string, number> {
    const packed = this.layoutRow(keys, false, row, ShelfCasePlanner.PACKED).items;
    const out = new Map<string, number>();
    if (packed.length === 0) return out;
    const bookish = (item: ShelfCaseItem): boolean => item.kind === 'book' || item.kind === 'lie';
    const seed = (slot: number): number =>
      (ShelfBookcaseLayout.hash(`scatter${row}:${slot}:${salt}`) % 1000) / 1000;
    // 每团的第一件在 packed 里的下标。
    const starts: number[] = [];
    let splitAt = -1;
    packed.forEach((item: ShelfCaseItem, index: number): void => {
      const joins = index > 0 && bookish(item) && bookish(packed[index - 1]);
      if (!joins) {
        starts.push(index);
        const total = bookish(item) ? this.runLength(packed, index) : 0;
        // 两团各至少两件；斜靠的书后面不分开（它要靠着右边那本）。
        splitAt = total >= 5 && seed(80 + index) < 0.6 ? index + 2 + Math.floor(seed(90 + index) * (total - 3)) : -1;
        return;
      }
      if (index === splitAt && packed[index - 1].angle === 0) starts.push(index);
    });
    const clusters = starts.length;
    const endRoom = ShelfBookcaseLayout.END_WIDTH + 12;
    let reserved = 0;
    if (this.options.ends) {
      starts.forEach((start: number): void => {
        if (bookish(packed[start])) reserved += endRoom;
      });
    }
    const last = packed[packed.length - 1];
    const spare = this.width - (last.x + last.width) - reserved;
    const lefts = new Map<string, number>();
    if (spare >= 24) {
      const weights: number[] = [];
      for (let slot = 0; slot <= clusters; slot++) {
        const value = 0.25 + seed(slot) * 0.95;
        weights.push(slot === 0 || slot === clusters ? value * 0.55 : value);
      }
      weights[Math.floor(seed(99) * (clusters + 1)) % (clusters + 1)] *= 1.8;
      const sum = weights.reduce((a: number, b: number): number => a + b, 0);
      let shift = 0;
      let cluster = -1;
      packed.forEach((item: ShelfCaseItem, index: number): void => {
        if (starts.includes(index)) {
          cluster++;
          shift += spare * weights[cluster] / sum;
          if (cluster > 0 && this.options.ends && bookish(packed[starts[cluster - 1]])) shift += endRoom;
        }
        lefts.set(item.pieces[0] ?? '', Math.round(item.x + shift));
      });
    } else {
      packed.forEach((item: ShelfCaseItem): void => {
        lefts.set(item.pieces[0] ?? '', item.x);
      });
    }
    if (wants) wants.forEach((x: number, key: string): void => {
      if (lefts.has(key)) lefts.set(key, x);
    });
    return this.gapsFromLefts(keys, row, lefts, packed);
  }

  /** 从 start 起连着有几件书。 */
  private runLength(items: ShelfCaseItem[], start: number): number {
    let end = start;
    while (end < items.length && (items[end].kind === 'book' || items[end].kind === 'lie')) end++;
    return end - start;
  }

  /**
   * 想让各件（按它的第一件 key）左边落在 lefts 给的位置：从左往右，落不到（会压到左边那件）的就紧挨着放，
   * 没给位置的紧挨着左边那件。返回每件左边要多空出的宽度。先按挨着排的宽度估一遍，再按实际排出来的样子
   * （斜靠的书比立着宽、空位够了才斜）校正两遍。
   */
  gapsFromLefts(keys: string[], row: number, lefts: Map<string, number>, packedItems?: ShelfCaseItem[]):
    Map<string, number> {
    const packed = packedItems ?? this.layoutRow(keys, false, row, ShelfCasePlanner.PACKED).items;
    let out = new Map<string, number>();
    let right = 0;
    packed.forEach((item: ShelfCaseItem, index: number): void => {
      const natural = index === 0 ? 0 : item.x - (packed[index - 1].x + packed[index - 1].width);
      const base = right + natural;
      const key = item.pieces[0] ?? '';
      const want = lefts.get(key);
      const gap = want === undefined ? 0 : Math.max(0, Math.round(want - base));
      if (gap > 0) out.set(key, gap);
      right = base + gap + item.width;
    });
    for (let pass = 0; pass < 2; pass++) {
      const laid = this.layoutRow(keys, this.options.ends, row, out).items;
      const next = new Map<string, number>();
      let delta = 0;
      let same = true;
      for (const item of laid) {
        if (item.kind === 'end' || item.pieces.length === 0) continue;
        const key = item.pieces[0];
        const base = item.x - item.gap + delta;
        const want = lefts.get(key);
        const gap = want === undefined ? 0 : Math.max(0, Math.round(want - base));
        if (gap > 0) next.set(key, gap);
        if (gap !== item.gap) same = false;
        delta += gap - item.gap;
      }
      out = next;
      if (same) break;
    }
    return out;
  }

  /** 手动排的层：一层放不下时，末尾的件挤到下一层开头（没有下一层就新开一层）。空层留着，由调用的一方决定去不去。 */
  cascade(rows: string[][], from: number = 0): string[][] {
    for (let row = Math.max(0, from); row < rows.length; row++) {
      while (rows[row].length > 1 && this.rowWidth(rows[row]) > this.width) {
        const key = rows[row].pop() as string;
        if (row + 1 >= rows.length) rows.push([]);
        rows[row + 1].unshift(key);
      }
    }
    return rows;
  }

  /** 一层大约装到多满：铺满是整层，少量留出一到两成，宽松留出三到四成；每层按层号取，参差一些。 */
  fillOf(row: number): number {
    const slack = this.options.slack;
    if (slack === 'full') return 1;
    const hash = ShelfBookcaseLayout.hash(`row${row * 7 + 3}`);
    return slack === 'loose' ? 0.6 + (hash % 15) / 100 : 0.8 + (hash % 11) / 100;
  }

  /**
   * 按先后自动装层。reserve(row) 是这一层要给摆件留的宽度。没到这一层的目标宽度、又放得下就接着放；
   * 过了目标宽度、而且这一层已经装到目标的七八成就换层——大件（书盒、唱片）不至于把一层挤得只剩两三本。
   */
  flow(keys: string[], reserve: (row: number) => number): string[][] {
    const rows: string[][] = [];
    let current: string[] = [];
    for (const key of keys) {
      const next = current.concat(key);
      const room = this.width - reserve(rows.length);
      const cap = room * this.fillOf(rows.length);
      const width = this.rowWidth(next);
      if (current.length > 0 && (width > room || (width > cap && this.rowWidth(current) > cap * 0.78))) {
        rows.push(current);
        current = [key];
      } else {
        current = next;
      }
    }
    if (current.length > 0) rows.push(current);
    return rows;
  }

  /** 摆件插进一层：落在离它想要的位置最近的两件之间。 */
  insertNear(keys: string[], deco: string, wantX: number, row: number): string[] {
    const plan = this.layoutRow(keys, false, row, ShelfCasePlanner.PACKED);
    let at = 0;
    for (const item of plan.items) {
      if (item.x + item.width / 2 < wantX) at += item.pieces.length;
      else break;
    }
    const out = keys.slice();
    out.splice(at, 0, deco);
    return out;
  }

  /** 拖动时的落点：放在第 row 层（等于层数是在最下面新开一层）时，排在第几件前面。centerX 是拿着的那件的中线。 */
  dropIndex(keys: string[], centerX: number, row: number, gaps?: Map<string, number>): number {
    const plan = this.layoutRow(keys, false, row, gaps ?? ShelfCasePlanner.PACKED);
    let at = 0;
    for (const item of plan.items) {
      if (centerX > item.x + item.width / 2) at += item.pieces.length;
      else break;
    }
    return at;
  }
}

export class ShelfCasePlanResult {
  rows: ShelfCaseRow[] = [];
  planner: ShelfCasePlanner | null = null;
}

export class ShelfCaseRowDataSource implements IDataSource {
  private rows: ShelfCaseRow[] = [];
  private listeners: DataChangeListener[] = [];
  /** 排这一页用的排书器，拖动时拿它预排。 */
  planner: ShelfCasePlanner | null = null;

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): ShelfCaseRow {
    return this.rows[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  /** 与平铺的数据源一样每次都通知：key 没变的层 LazyForEach 不重建，变了的才重建。 */
  replace(rows: ShelfCaseRow[], planner: ShelfCasePlanner | null = null): void {
    this.rows = [...rows];
    this.planner = planner;
    for (const listener of this.listeners) listener.onDataReloaded();
  }

  allRows(): ShelfCaseRow[] {
    return this.rows;
  }

  /** 眼下每件（按它的第一件 key）左边多空出的宽度。 */
  gapMap(): Map<string, number> {
    const out = new Map<string, number>();
    for (const row of this.rows) {
      for (const item of row.items) if (item.gap > 0 && item.pieces.length > 0) out.set(item.pieces[0], item.gap);
    }
    return out;
  }

  /** 每一层放了哪几件（件 key，不含书挡和标题行）。 */
  keyRows(): string[][] {
    const out: string[][] = [];
    for (const row of this.rows) {
      if (row.header) continue;
      const keys: string[] = [];
      for (const item of row.items) keys.push(...item.pieces);
      out.push(keys);
    }
    return out;
  }

  /** 放书的层数（不算标题行）。 */
  shelfCount(): number {
    let count = 0;
    for (const row of this.rows) if (!row.header) count++;
    return count;
  }

  /** 某件摆件现在排在哪；没摆出来返回 null。 */
  findDeco(kind: string): ShelfCaseItem | null {
    for (const row of this.rows) {
      for (const item of row.items) if (item.kind === 'deco' && item.deco === kind) return item;
    }
    return null;
  }

  /** 某一件现在排在哪一层；没排出来返回 null。 */
  rowWith(piece: string): ShelfCaseRow | null {
    for (const row of this.rows) {
      if (row.header) continue;
      for (const item of row.items) if (item.pieces.includes(piece)) return row;
    }
    return null;
  }

  /** 某一件现在在哪一件东西里（平放的书在它那一摞里）；没排出来返回 null。 */
  findPiece(piece: string): ShelfCaseItem | null {
    for (const row of this.rows) {
      for (const item of row.items) if (item.pieces.includes(piece)) return item;
    }
    return null;
  }

  /** 第 row 层上除 except 之外的摆件一共占多宽（含间隔）。 */
  decoWidthOnShelf(row: number, except: string): number {
    let total = 0;
    for (const item of this.rows) {
      if (item.index !== row) continue;
      for (const entry of item.items) {
        if (entry.kind === 'deco' && entry.deco !== except) total += entry.width + ShelfOrnaments.ROW_GAP;
      }
    }
    return total;
  }
}

/**
 * 书柜布局：一条条搁板，一层放哪几件按排序自动装（每层按“每层留白”留出空），手动排序时照用户摆的各层放。
 * 书脊的宽窄、高矮、斜靠角度都按书的地址哈希取，同一本书每次排出来都一样；摆放（竖放、斜靠、平放）可以每本单独定，
 * 没定的按“书的摆放”和书自己的哈希取。摆件每种一件：自动装层时各自记着“第几层、离左边多远”，排到那一层时书先让出位置，
 * 摆件落在离它最近的两件之间；手动排序时和书一样是层里的一件。
 */
export class ShelfBookcaseLayout {
  /** 搁板离屏幕两边的距离、书离搁板两端的距离。 */
  static readonly SIDE: number = 12;
  static readonly PAD: number = 10;
  /** 一层放书的高度与书的最大高度。 */
  static readonly WALL_HEIGHT: number = 148;
  static readonly BOOK_MAX: number = 138;
  /** 搁板：上表面一条、前沿一条；书底压进上表面 LEDGE_OVERLAP。 */
  static readonly LEDGE_TOP: number = 8;
  static readonly LEDGE_FRONT: number = 9;
  static readonly LEDGE_OVERLAP: number = 6;
  static readonly ROW_GAP: number = 20;
  static readonly GAP: number = 2;
  static readonly OBJECT_GAP: number = 7;
  static readonly BOX_WIDTH: number = 64;
  static readonly BOX_HEIGHT: number = 128;
  /** 有声书：封套 REC_SLEEVE 见方，右边露出半张 REC_DISC 直径的唱片。 */
  static readonly REC_WIDTH: number = 112;
  static readonly REC_SLEEVE: number = 84;
  static readonly REC_DISC: number = 76;
  /** 唱片心直径占唱片的比例；在听时转一圈的毫秒数（33⅓ 转）。 */
  static readonly REC_LABEL_RATIO: number = 0.5;
  static readonly REC_SPIN_MS: number = 1800;
  /** 层末的书挡：占位宽度（三种样式画出来 16–24 宽，往外伸的脚压在空处）和高度。 */
  static readonly END_WIDTH: number = 20;
  static readonly END_HEIGHT: number = 96;
  /** 平放的书一摞最多几本。 */
  static readonly STACK_MAX: number = 4;
  /** 相邻两层搁板上沿之间的距离。 */
  static readonly ROW_PITCH: number = ShelfBookcaseLayout.WALL_HEIGHT - ShelfBookcaseLayout.LEDGE_OVERLAP +
    ShelfBookcaseLayout.LEDGE_TOP + ShelfBookcaseLayout.LEDGE_FRONT + ShelfBookcaseLayout.ROW_GAP;

  static hash(text: string): number {
    let value = 2166136261;
    for (let index = 0; index < text.length; index++) {
      value ^= text.charCodeAt(index);
      value = Math.imul(value, 16777619);
    }
    return value >>> 0;
  }

  static contentWidth(viewportWidth: number): number {
    const inset = (ShelfBookcaseLayout.SIDE + ShelfBookcaseLayout.PAD) * 2;
    return Math.max(200, Math.floor(viewportWidth - inset));
  }

  /**
   * 书脊宽 20–38，按哈希的平方取，偏向薄的一头：过半的书不到 25，偶尔一本厚书（真书架的样子）。厚宽比多在
   * 0.15–0.25，约四分之一够得上精装（见 ShelfBook3dStage.isHardcover）；书名字号随宽度变，最窄时 9.5 仍放得下题签。
   */
  static spineWidth(book: Book): number {
    const u = (ShelfBookcaseLayout.hash(book.bookUrl) % 1000) / 999;
    return 20 + Math.round(18 * u * u);
  }

  static spineHeight(book: Book): number {
    const ratio = 0.78 + ((ShelfBookcaseLayout.hash(book.bookUrl) >>> 8) % 23) / 100;
    return Math.round(ShelfBookcaseLayout.BOOK_MAX * ratio);
  }

  static leanAngle(book: Book): number {
    return 8 + (ShelfBookcaseLayout.hash(book.bookUrl) >>> 16) % 7;
  }

  static lieLength(book: Book): number {
    return 106 + (ShelfBookcaseLayout.hash(book.bookUrl) >>> 4) % 18;
  }

  /** 平放的书厚 18–28，和书脊一样偏向薄的一头。 */
  static lieThick(book: Book): number {
    const u = ((ShelfBookcaseLayout.hash(book.bookUrl) >>> 12) % 1000) / 999;
    return 18 + Math.round(10 * u * u);
  }

  static decoWidth(deco: string): number {
    return ShelfOrnaments.width(deco);
  }

  static decoHeight(deco: string): number {
    return ShelfOrnaments.height(deco);
  }

  /** “自动”摆放：整齐时都竖放；错落时只看这本书自己的哈希，约六分之一平放、六分之一斜靠。 */
  static autoPose(book: Book, tidy: boolean): string {
    if (tidy) return 'stand';
    const hash = ShelfBookcaseLayout.hash(book.bookUrl);
    if ((hash >>> 24) % 6 === 2) return 'lie';
    if ((hash >>> 20) % 6 === 3) return 'lean';
    return 'stand';
  }

  static leanWidth(book: Book, angle: number): number {
    const radians = angle * Math.PI / 180;
    return Math.ceil(ShelfBookcaseLayout.spineWidth(book) * Math.cos(radians) +
      ShelfBookcaseLayout.spineHeight(book) * Math.sin(radians)) + 2;
  }

  static pieceKey(entry: ShelfTileSortEntry): string {
    if (entry.kind === 'group' && entry.group) return `g:${entry.group.groupId}`;
    if (entry.book) return `b:${entry.book.bookUrl}`;
    return '';
  }

  /**
   * 把书、分组（和多选分段标题）排成一层层。bookKey 给出每本书的渲染 key，书的状态变了这一层的 key 跟着变，
   * LazyForEach 才会重建这一层。places 是摆出来的摆件和它们的位置，不摆传空数组。
   */
  static pack(entries: ShelfTileSortEntry[], viewportWidth: number, prefix: string,
    bookKey: (book: Book) => string, places: ShelfOrnamentPlace[], options: ShelfCaseOptions): ShelfCaseRow[] {
    return ShelfBookcaseLayout.plan(entries, viewportWidth, prefix, bookKey, places, options).rows;
  }

  static plan(entries: ShelfTileSortEntry[], viewportWidth: number, prefix: string,
    bookKey: (book: Book) => string, places: ShelfOrnamentPlace[], options: ShelfCaseOptions): ShelfCasePlanResult {
    const width = ShelfBookcaseLayout.contentWidth(viewportWidth);
    const planner = new ShelfCasePlanner(width, options);
    const result = new ShelfCasePlanResult();
    result.planner = planner;
    const hasThings = entries.some((entry: ShelfTileSortEntry): boolean => entry.kind !== 'header');
    const sections = entries.some((entry: ShelfTileSortEntry): boolean => entry.kind === 'header');
    // 一本书、一个分组都没有时不摆摆件；多选分段时也不摆。
    const shownPlaces = hasThings && !sections ? places : [];
    shownPlaces.forEach((place: ShelfOrnamentPlace): void => {
      const piece = new ShelfCasePiece();
      piece.key = `d:${place.kind}`;
      piece.kind = 'deco';
      piece.deco = place.kind;
      planner.add(piece);
    });

    let shelf = 0;
    // 自动装层时摆件记着“离左边多远”，散开时它就放在那里（书照样散开，被它挡住的往右推）。
    const wants = new Map<string, number>();
    shownPlaces.forEach((place: ShelfOrnamentPlace): void => {
      wants.set(`d:${place.kind}`,
        Math.round(place.ratio * Math.max(0, width - ShelfBookcaseLayout.decoWidth(place.kind))));
    });
    const emit = (keyRows: string[][], placed: boolean): void => {
      keyRows.forEach((keys: string[]): void => {
        const plan = planner.layoutRow(keys, options.ends, shelf, planner.rowGaps(keys, shelf, placed ? wants : undefined));
        const row = new ShelfCaseRow();
        row.items = plan.items;
        row.index = shelf;
        const itemKeys = plan.items.map((item: ShelfCaseItem): string => ShelfBookcaseLayout.itemKey(item, bookKey));
        row.key = `${prefix}_case_${Math.round(width)}_${ShelfBookcaseLayout.hash(itemKeys.join('|'))}_${plan.items.length}`;
        result.rows.push(row);
        shelf++;
      });
    };

    let segment: string[] = [];
    const flush = (): void => {
      if (segment.length === 0) return;
      emit(planner.flow(segment, (): number => 0), false);
      segment = [];
    };
    const order: string[] = [];
    for (const entry of entries) {
      if (entry.kind === 'header') {
        flush();
        const header = new ShelfCaseRow();
        header.header = entry;
        header.key = `${prefix}_header_${entry.key}`;
        result.rows.push(header);
        continue;
      }
      const key = ShelfBookcaseLayout.pieceKey(entry);
      if (!key || planner.has(key)) continue;
      const piece = new ShelfCasePiece();
      piece.key = key;
      piece.kind = entry.kind === 'group' ? 'box' : 'book';
      piece.book = entry.book;
      piece.group = entry.group;
      planner.add(piece);
      if (sections) segment.push(key);
      else order.push(key);
    }
    if (sections) {
      flush();
      return result;
    }
    if (options.rows) {
      emit(ShelfBookcaseLayout.manualRows(planner, options.rows, order, shownPlaces), false);
    } else {
      emit(ShelfBookcaseLayout.autoRows(planner, order, shownPlaces), true);
    }
    return result;
  }

  /**
   * 手动排序：照记下的各层放，已经不在这一页的件跳过（空位不回填），记下以后才出现的书接在最后一层末尾，
   * 新摆出来的摆件放到它记的那一层；放不下的往下一层挤。
   */
  private static manualRows(planner: ShelfCasePlanner, stored: string[][], order: string[],
    places: ShelfOrnamentPlace[]): string[][] {
    const seen = new Set<string>();
    const rows: string[][] = stored.map((keys: string[]): string[] => keys.filter((key: string): boolean => {
      if (!planner.has(key) || seen.has(key)) return false;
      seen.add(key);
      return true;
    }));
    const fresh = order.filter((key: string): boolean => !seen.has(key));
    let last = rows.length - 1;
    while (last > 0 && rows[last].length === 0) last--;
    if (last < 0) {
      rows.push([]);
      last = 0;
    }
    rows[last] = rows[last].concat(fresh);
    places.forEach((place: ShelfOrnamentPlace): void => {
      const key = `d:${place.kind}`;
      if (seen.has(key)) return;
      const row = Math.max(0, Math.min(rows.length - 1, place.row));
      const want = Math.round(place.ratio * Math.max(0, planner.width - ShelfBookcaseLayout.decoWidth(place.kind)));
      rows[row] = planner.insertNear(rows[row], key, want, row);
    });
    return planner.cascade(rows.filter((keys: string[]): boolean => keys.length > 0))
      .filter((keys: string[]): boolean => keys.length > 0);
  }

  /**
   * 自动装层：书和书盒按先后装，每层先给记在这一层的摆件留出宽度（一层上摆件加起来不超过留给它们的宽度，至少放一件，
   * 多出来的顺延到下一层），装好以后摆件插到离它想要的位置最近的地方。记的层数比书排到的层还靠下的摆件收到书下面，
   * 一层放不下接着往下开。
   */
  private static autoRows(planner: ShelfCasePlanner, order: string[], places: ShelfOrnamentPlace[]): string[][] {
    const width = planner.width;
    const wantX = (place: ShelfOrnamentPlace): number =>
      Math.round(place.ratio * Math.max(0, width - ShelfBookcaseLayout.decoWidth(place.kind)));
    const need = (place: ShelfOrnamentPlace): number =>
      ShelfBookcaseLayout.decoWidth(place.kind) + ShelfBookcaseLayout.OBJECT_GAP;
    const admitted: ShelfOrnamentPlace[][] = [];
    let deferred: ShelfOrnamentPlace[] = [];
    const admit = (row: number): ShelfOrnamentPlace[] => {
      while (admitted.length <= row) {
        const at = admitted.length;
        const wanted = deferred.concat(places.filter((place: ShelfOrnamentPlace): boolean => place.row === at))
          .sort((a: ShelfOrnamentPlace, b: ShelfOrnamentPlace): number => wantX(a) - wantX(b));
        const taken: ShelfOrnamentPlace[] = [];
        deferred = [];
        let used = 0;
        for (const place of wanted) {
          if (taken.length > 0 && used + need(place) > width - ShelfOrnaments.ROW_SPARE) {
            deferred.push(place);
          } else {
            taken.push(place);
            used += need(place);
          }
        }
        admitted.push(taken);
      }
      return admitted[row];
    };
    const reserve = (row: number): number => {
      let total = 0;
      for (const place of admit(row)) total += need(place);
      return total;
    };
    const rows = order.length > 0 ? planner.flow(order, reserve) : [];
    rows.forEach((keys: string[], row: number): void => {
      let out = keys;
      for (const place of admit(row)) out = planner.insertNear(out, `d:${place.kind}`, wantX(place), row);
      rows[row] = out;
    });
    // 书下面还没摆的摆件：记在更靠下那几层的、顺延下来的，从书下面第一层起一层层摆。
    const placed = new Set<string>();
    rows.forEach((keys: string[]): void => keys.forEach((key: string): void => {
      placed.add(key);
    }));
    let rest = places.filter((place: ShelfOrnamentPlace): boolean => !placed.has(`d:${place.kind}`))
      .sort((a: ShelfOrnamentPlace, b: ShelfOrnamentPlace): number => wantX(a) - wantX(b));
    for (let guard = 0; guard < 12 && rest.length > 0; guard++) {
      const row = rows.length;
      let keys: string[] = [];
      const left: ShelfOrnamentPlace[] = [];
      for (const place of rest) {
        const next = planner.insertNear(keys, `d:${place.kind}`, wantX(place), row);
        if (keys.length > 0 && planner.rowWidth(next) > width) left.push(place);
        else keys = next;
      }
      rows.push(keys);
      rest = left;
    }
    return rows;
  }

  private static itemKey(item: ShelfCaseItem, bookKey: (book: Book) => string): string {
    if (item.kind === 'box' && item.group) return `${item.key}_${item.group.groupName}_${item.x}_${item.width}`;
    if (item.kind === 'lie') return `${item.x}_` + item.books.map((book: Book): string => bookKey(book)).join('+');
    if (item.book) return `${item.kind}_${item.x}_${item.angle}_${item.open ? 'open_' : ''}${bookKey(item.book)}`;
    return `${item.key}_${item.x}`;
  }
}

/** 拖动时一件东西在书柜里的位置：第几层、层里的 x、层里的 y（平放的书是它那一层书的上沿，其余为 0）。 */
export class ShelfCaseSpot {
  row: number = 0;
  x: number = 0;
  y: number = 0;
}

/** 手动摆放时被拖着的一件，以及它眼下会落在哪。坐标都是书架页根节点里的 vp。 */
export class ShelfCaseDrag {
  piece: string = '';
  pageKey: string = '';
  book: Book | null = null;
  group: BookGroup | null = null;
  deco: string = '';
  /** 拿起时眼前的各层，去掉了被拖的那件（空出来的层也留着，拖动中别的层不跟着上移）。 */
  base: string[][] = [];
  /** 拿起时的各层（含被拖的那件），放回原处时用来比对。 */
  start: string[][] = [];
  startRow: number = 0;
  /** 拿起的那件在层里的位置与大小。 */
  startX: number = 0;
  width: number = 0;
  height: number = 0;
  /** 页面根节点里，拿起那一层“层里坐标 (0,0)”的位置（拿起时）。 */
  originX: number = 0;
  originY: number = 0;
  rectX: number = 0;
  rectY: number = 0;
  startScroll: number = 0;
  offsetX: number = 0;
  offsetY: number = 0;
  moved: boolean = false;
  targetRow: number = -1;
  targetIndex: number = -1;
  preview: string[][] = [];
  /** 空位散开时：拿起时各件（按第一件 key）在层里的左边位置，别的东西尽量留在原处；预排出来每件左边多空出的宽度。 */
  lefts: Map<string, number> = new Map<string, number>();
  previewGaps: Map<string, number> = new Map<string, number>();
  /** 上一次预排时拿着的那件的左边位置。 */
  lastLeft: number = Number.NaN;
  overGroup: number = -1;
  overTimer: number = -1;
  event: GestureEvent | undefined = undefined;
}
