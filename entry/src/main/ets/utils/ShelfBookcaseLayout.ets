import { Book, BookGroup, BookTypeSupport } from '@legado/sourceengine';
import { ShelfTileSortEntry } from '../core/book/ShelfDataSources';
import { ShelfOrnamentPlace, ShelfOrnaments } from './ShelfOrnaments';

/**
 * 书柜里一层上的一件东西，x 是它在这一层可摆放区域里的左边位置（vp）。
 * kind：book 立着的书（angle > 0 时以书底右角为轴往右斜靠）、lie 平放的一摞书、rec 有声书唱片封套、box 分组书盒、deco 摆件。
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
}

/** 书柜的一层；header 不为空时是多选“展开文件夹”的分段标题行，没有柜格。 */
export class ShelfCaseRow {
  key: string = '';
  header: ShelfTileSortEntry | null = null;
  items: ShelfCaseItem[] = [];
  /** 第几层搁板（只数放书的层）；标题行是 -1。 */
  index: number = -1;
}

export class ShelfCaseRowDataSource implements IDataSource {
  private rows: ShelfCaseRow[] = [];
  private listeners: DataChangeListener[] = [];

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
  replace(rows: ShelfCaseRow[]): void {
    this.rows = [...rows];
    for (const listener of this.listeners) listener.onDataReloaded();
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

class ShelfCaseUnit {
  item: ShelfCaseItem = new ShelfCaseItem();
  separate: boolean = false;
}

/**
 * 书柜布局：一条条搁板，按每件东西的宽度一层层装，装不下就换下一层。书脊的宽窄、高矮、斜靠与平放都按书的地址哈希取，
 * 同一本书每次排出来都一样。摆件每种一件，各自记着“第几层、离左边多远”：排到那一层时书先让出位置，
 * 摆件落在离它最近的两本书之间。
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

  static spineWidth(book: Book): number {
    return 27 + ShelfBookcaseLayout.hash(book.bookUrl) % 12;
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

  static lieThick(book: Book): number {
    return 23 + (ShelfBookcaseLayout.hash(book.bookUrl) >>> 12) % 6;
  }

  static decoWidth(deco: string): number {
    return ShelfOrnaments.width(deco);
  }

  static decoHeight(deco: string): number {
    return ShelfOrnaments.height(deco);
  }

  private static wantsLean(book: Book): boolean {
    return (ShelfBookcaseLayout.hash(book.bookUrl) >>> 20) % 7 === 3;
  }

  private static startsStack(book: Book): boolean {
    return (ShelfBookcaseLayout.hash(book.bookUrl) >>> 24) % 11 === 5;
  }

  private static plainBook(entry: ShelfTileSortEntry | undefined): boolean {
    return !!entry && entry.kind === 'book' && !!entry.book && !BookTypeSupport.isAudio(entry.book);
  }

  private static leanWidth(book: Book, angle: number): number {
    const radians = angle * Math.PI / 180;
    return Math.ceil(ShelfBookcaseLayout.spineWidth(book) * Math.cos(radians) +
      ShelfBookcaseLayout.spineHeight(book) * Math.sin(radians)) + 2;
  }

  /**
   * 把书、分组（和多选分段标题）排成一层层。bookKey 给出每本书的渲染 key，书的状态变了这一层的 key 跟着变，
   * LazyForEach 才会重建这一层。places 是摆出来的摆件和它们的位置，不摆传空数组；记的层数比书实际占的层数多时，
   * 排到书下面另开的空层上（书少的分组页里，摆件不和书抢位置）。
   *
   * 书实际占几层要连摆件一起排了才知道：摆件会把书挤到后面的层上。所以记的层数不在这里按“不摆摆件时的层数”
   * 截断（那样拖到最下面一层的摆件会被挪回上一层），由 packRows 排完书以后再收拢。
   */
  static pack(entries: ShelfTileSortEntry[], viewportWidth: number, prefix: string,
    bookKey: (book: Book) => string, places: ShelfOrnamentPlace[]): ShelfCaseRow[] {
    if (places.length === 0) return ShelfBookcaseLayout.packRows(entries, viewportWidth, prefix, bookKey, []);
    // 一本书、一个分组都没有时不摆摆件。
    if (!entries.some((entry: ShelfTileSortEntry): boolean => entry.kind !== 'header')) return [];
    return ShelfBookcaseLayout.packRows(entries, viewportWidth, prefix, bookKey, places);
  }

  private static packRows(entries: ShelfTileSortEntry[], viewportWidth: number, prefix: string,
    bookKey: (book: Book) => string, places: ShelfOrnamentPlace[]): ShelfCaseRow[] {
    const width = ShelfBookcaseLayout.contentWidth(viewportWidth);
    const rows: ShelfCaseRow[] = [];
    let current: ShelfCaseItem[] = [];
    let cursor = 0;
    let shelf = 0;

    const wantX = (place: ShelfOrnamentPlace): number =>
      Math.round(place.ratio * Math.max(0, width - ShelfBookcaseLayout.decoWidth(place.kind)));
    // 这一层还没摆上去的摆件，按想要的位置从左到右。
    // 书排完以后剩下的摆件一次收拢（见末尾），之后不再按层取。
    let collected = false;
    const pendingFor = (row: number): ShelfOrnamentPlace[] => collected ? [] :
      places.filter((place: ShelfOrnamentPlace): boolean => place.row === row)
        .sort((a: ShelfOrnamentPlace, b: ShelfOrnamentPlace): number => wantX(a) - wantX(b));
    // 一层上摆件加起来不超过留给它们的宽度（至少放一件），多出来的顺延到下一层：位置是在别的屏幕宽度下记的时候，
    // 不让一排摆件把书整层挤走。
    let deferred: ShelfOrnamentPlace[] = [];
    const admitFrom = (list: ShelfOrnamentPlace[]): ShelfOrnamentPlace[] => {
      const wanted = list
        .sort((a: ShelfOrnamentPlace, b: ShelfOrnamentPlace): number => wantX(a) - wantX(b));
      const taken: ShelfOrnamentPlace[] = [];
      deferred = [];
      let used = 0;
      for (const place of wanted) {
        const need = ShelfBookcaseLayout.decoWidth(place.kind) + ShelfOrnaments.ROW_GAP;
        if (taken.length > 0 && used + need > width - ShelfOrnaments.ROW_SPARE) {
          deferred.push(place);
        } else {
          taken.push(place);
          used += need;
        }
      }
      return taken;
    };
    const admit = (row: number): ShelfOrnamentPlace[] => admitFrom(deferred.concat(pendingFor(row)));
    let pending: ShelfOrnamentPlace[] = admit(0);
    const reserved = (): number => {
      let total = 0;
      for (const place of pending) total += ShelfBookcaseLayout.decoWidth(place.kind) + ShelfOrnaments.ROW_GAP;
      return total;
    };

    // 这一层最后那本斜靠的书后面不再是立着的书（层末，或紧跟着一件摆件）时立正。
    const straighten = (): void => {
      if (current.length === 0) return;
      const last = current[current.length - 1];
      if (last.kind === 'book' && last.angle > 0 && last.book) {
        last.angle = 0;
        last.width = ShelfBookcaseLayout.spineWidth(last.book);
        cursor = last.x + last.width + ShelfBookcaseLayout.GAP;
      }
    };

    // 接在这一层已有的东西后面还放不放得下。
    const fits = (place: ShelfOrnamentPlace): boolean =>
      (current.length > 0 ? cursor + 4 : 0) + ShelfBookcaseLayout.decoWidth(place.kind) <= width;

    const putDeco = (place: ShelfOrnamentPlace, atLeast: number): void => {
      straighten();
      const item = new ShelfCaseItem();
      item.kind = 'deco';
      item.deco = place.kind;
      item.width = ShelfBookcaseLayout.decoWidth(place.kind);
      item.height = ShelfBookcaseLayout.decoHeight(place.kind);
      item.key = `deco_${place.kind}`;
      item.row = shelf;
      item.x = Math.max(current.length > 0 ? cursor + 4 : 0, atLeast);
      current.push(item);
      cursor = item.x + item.width + ShelfBookcaseLayout.OBJECT_GAP;
    };

    const close = (): void => {
      if (current.length === 0 && pending.length === 0) return;
      straighten();
      // 书排完还没轮到的摆件留在它想要的位置，后面还有摆件时给它们留出地方；这一层实在放不下的顺延到下一层
      // （书少、层数不够时，摆件会排到书下面的空层上）。
      while (pending.length > 0) {
        const place = pending.shift() as ShelfOrnamentPlace;
        if (!fits(place)) {
          deferred.push(place);
          continue;
        }
        putDeco(place, Math.max(0, Math.min(wantX(place),
          width - ShelfBookcaseLayout.decoWidth(place.kind) - reserved())));
      }
      const row = new ShelfCaseRow();
      row.items = current;
      row.index = shelf;
      const keys = current.map((item: ShelfCaseItem): string => ShelfBookcaseLayout.itemKey(item, bookKey));
      row.key = `${prefix}_case_${Math.round(width)}_${ShelfBookcaseLayout.hash(keys.join('|'))}_${current.length}`;
      rows.push(row);
      current = [];
      cursor = 0;
      shelf++;
      pending = admit(shelf);
    };

    const place = (unit: ShelfCaseUnit): void => {
      const item = unit.item;
      for (let guard = 0; guard < 8; guard++) {
        // 想摆在这件东西中线左边的摆件先摆，于是它落在离自己最近的空隙里。
        while (pending.length > 0 && wantX(pending[0]) <= cursor + item.width / 2 && fits(pending[0])) {
          putDeco(pending.shift() as ShelfOrnamentPlace, 0);
        }
        if (current.length > 0 && cursor + (unit.separate ? 4 : 0) + item.width + reserved() > width) {
          close();
          continue;
        }
        break;
      }
      if (current.length > 0 && unit.separate) cursor += 4;
      item.x = cursor;
      item.row = shelf;
      current.push(item);
      cursor += item.width + (unit.separate ? ShelfBookcaseLayout.OBJECT_GAP : ShelfBookcaseLayout.GAP);
    };

    let index = 0;
    while (index < entries.length) {
      const entry = entries[index];
      if (entry.kind === 'header') {
        close();
        const header = new ShelfCaseRow();
        header.header = entry;
        header.key = `${prefix}_header_${entry.key}`;
        rows.push(header);
        index++;
        continue;
      }
      const unit = new ShelfCaseUnit();
      const item = unit.item;
      if (entry.kind === 'group' && entry.group) {
        item.kind = 'box';
        item.group = entry.group;
        item.width = ShelfBookcaseLayout.BOX_WIDTH;
        item.height = ShelfBookcaseLayout.BOX_HEIGHT;
        item.key = `box_${entry.group.groupId}`;
        unit.separate = true;
        place(unit);
        index++;
        continue;
      }
      const book = entry.book;
      if (!book) {
        index++;
        continue;
      }
      if (BookTypeSupport.isAudio(book)) {
        item.kind = 'rec';
        item.book = book;
        item.width = ShelfBookcaseLayout.REC_WIDTH;
        item.height = ShelfBookcaseLayout.REC_SLEEVE;
        item.key = `rec_${book.bookUrl}`;
        unit.separate = true;
        place(unit);
        index++;
        continue;
      }
      if (ShelfBookcaseLayout.startsStack(book) && ShelfBookcaseLayout.plainBook(entries[index + 1]) &&
        ShelfBookcaseLayout.plainBook(entries[index + 2])) {
        item.kind = 'lie';
        item.books = [book, entries[index + 1].book as Book, entries[index + 2].book as Book];
        let length = 0;
        let height = 0;
        item.books.forEach((lying: Book, layer: number): void => {
          const lieLength = ShelfBookcaseLayout.lieLength(lying);
          const shift = layer === 0 ? 0 : ShelfBookcaseLayout.hash(lying.bookUrl) % 7;
          item.lengths.push(lieLength);
          item.thicks.push(ShelfBookcaseLayout.lieThick(lying));
          item.shifts.push(shift);
          length = Math.max(length, lieLength + shift);
          height += ShelfBookcaseLayout.lieThick(lying);
        });
        item.width = length + 2;
        item.height = height;
        item.key = `lie_${book.bookUrl}`;
        unit.separate = true;
        place(unit);
        index += 3;
        continue;
      }
      item.kind = 'book';
      item.book = book;
      item.height = ShelfBookcaseLayout.spineHeight(book);
      item.key = `book_${book.bookUrl}`;
      // 斜靠要有一本立着的书接住：下一本自己也想斜靠时，这本立正。
      const next = entries[index + 1];
      if (ShelfBookcaseLayout.wantsLean(book) && ShelfBookcaseLayout.plainBook(next) &&
        !ShelfBookcaseLayout.wantsLean(next.book as Book)) {
        item.angle = ShelfBookcaseLayout.leanAngle(book);
        item.width = ShelfBookcaseLayout.leanWidth(book, item.angle);
      } else {
        item.width = ShelfBookcaseLayout.spineWidth(book);
      }
      place(unit);
      index++;
    }
    close();
    // 记的层数比书排到的层数还靠下的摆件（书少了、屏幕宽了）：都收到书下面第一层，不在中间留空层。
    const lower = places.filter((item: ShelfOrnamentPlace): boolean => item.row > shelf);
    if (lower.length > 0) pending = admitFrom(pending.concat(deferred, lower));
    collected = true;
    // 书排完了还有没摆的摆件（记在书下面那一层的、顺延下来的）：接着往下开空层，每层至少摆下一件。
    for (let guard = 0; guard < 12 && pending.length > 0; guard++) close();
    return rows;
  }

  private static itemKey(item: ShelfCaseItem, bookKey: (book: Book) => string): string {
    if (item.kind === 'box' && item.group) return `${item.key}_${item.group.groupName}_${item.x}`;
    if (item.kind === 'lie') return `${item.x}_` + item.books.map((book: Book): string => bookKey(book)).join('+');
    if (item.book) return `${item.kind}_${item.x}_${item.angle}_${bookKey(item.book)}`;
    return `${item.key}_${item.x}`;
  }
}
