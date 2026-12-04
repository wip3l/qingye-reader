import { Book, BookGroup, BookTypeSupport } from '@legado/sourceengine';
import { ShelfTileSortEntry } from '../core/book/ShelfDataSources';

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
}

/** 书柜的一层；header 不为空时是多选“展开文件夹”的分段标题行，没有柜格。 */
export class ShelfCaseRow {
  key: string = '';
  header: ShelfTileSortEntry | null = null;
  items: ShelfCaseItem[] = [];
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
}

class ShelfCaseUnit {
  item: ShelfCaseItem = new ShelfCaseItem();
  separate: boolean = false;
}

/**
 * 书柜布局：一条条搁板，按每件东西的宽度一层层装，装不下就换下一层。书脊的宽窄、高矮、斜靠与平放都按书的地址哈希取，
 * 同一本书每次排出来都一样；摆件隔几本书穿插一件，层末空出来的位置够大时再放一件。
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
  static readonly DECOS: string[] = ['clock', 'vase', 'radio', 'candle', 'globe', 'frame'];
  /** 每隔这么多本立着的书穿插一件摆件。 */
  static readonly DECO_EVERY: number = 9;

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
    if (deco === 'clock') return 56;
    if (deco === 'radio') return 68;
    if (deco === 'vase') return 48;
    if (deco === 'candle') return 28;
    if (deco === 'globe') return 60;
    return 68;
  }

  static decoHeight(deco: string): number {
    if (deco === 'clock') return 64;
    if (deco === 'radio') return 56;
    if (deco === 'vase') return 90;
    if (deco === 'candle') return 82;
    if (deco === 'globe') return 88;
    return 60;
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
   * LazyForEach 才会重建这一层。
   */
  static pack(entries: ShelfTileSortEntry[], viewportWidth: number, prefix: string,
    bookKey: (book: Book) => string, decor: boolean): ShelfCaseRow[] {
    const width = ShelfBookcaseLayout.contentWidth(viewportWidth);
    const rows: ShelfCaseRow[] = [];
    let current: ShelfCaseItem[] = [];
    let cursor = 0;
    let decoTurn = 0;
    let sinceDeco = 0;

    const makeDeco = (): ShelfCaseItem => {
      const deco = ShelfBookcaseLayout.DECOS[decoTurn % ShelfBookcaseLayout.DECOS.length];
      const item = new ShelfCaseItem();
      item.kind = 'deco';
      item.deco = deco;
      item.width = ShelfBookcaseLayout.decoWidth(deco);
      item.height = ShelfBookcaseLayout.decoHeight(deco);
      item.key = `deco_${deco}_${decoTurn}`;
      return item;
    };

    const close = (): void => {
      if (current.length === 0) return;
      const last = current[current.length - 1];
      if (last.kind === 'book' && last.angle > 0 && last.book) {
        // 层末那本没有书可靠，立正。
        last.angle = 0;
        last.width = ShelfBookcaseLayout.spineWidth(last.book);
        cursor = last.x + last.width + ShelfBookcaseLayout.GAP;
      }
      const left = width - cursor;
      // 层末的空位够放下一件摆件、这一层又还没有摆件时放一件。
      if (decor && !current.some((item: ShelfCaseItem): boolean => item.kind === 'deco')) {
        const item = makeDeco();
        if (item.width + 14 <= left) {
          item.x = cursor + Math.max(8, Math.round((left - item.width) * 0.55));
          current.push(item);
          decoTurn++;
          sinceDeco = 0;
        }
      }
      const row = new ShelfCaseRow();
      row.items = current;
      const keys = current.map((item: ShelfCaseItem): string => ShelfBookcaseLayout.itemKey(item, bookKey));
      row.key = `${prefix}_case_${Math.round(width)}_${ShelfBookcaseLayout.hash(keys.join('|'))}_${current.length}`;
      rows.push(row);
      current = [];
      cursor = 0;
    };

    const place = (unit: ShelfCaseUnit): void => {
      const item = unit.item;
      if (current.length > 0 && cursor + item.width > width) close();
      if (current.length > 0 && unit.separate) cursor += 4;
      item.x = cursor;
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
      // 隔几本书穿插一件摆件：放得下才放，不放在一层的开头。
      if (decor && sinceDeco >= ShelfBookcaseLayout.DECO_EVERY && current.length > 0) {
        const decoUnit = new ShelfCaseUnit();
        decoUnit.item = makeDeco();
        decoUnit.separate = true;
        if (cursor + decoUnit.item.width + ShelfBookcaseLayout.OBJECT_GAP + ShelfBookcaseLayout.spineWidth(book) <= width) {
          place(decoUnit);
          decoTurn++;
          sinceDeco = 0;
        }
      }
      sinceDeco++;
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
    return rows;
  }

  private static itemKey(item: ShelfCaseItem, bookKey: (book: Book) => string): string {
    if (item.kind === 'box' && item.group) return `${item.key}_${item.group.groupName}_${item.x}`;
    if (item.kind === 'lie') return `${item.x}_` + item.books.map((book: Book): string => bookKey(book)).join('+');
    if (item.book) return `${item.kind}_${item.x}_${item.angle}_${bookKey(item.book)}`;
    return `${item.key}_${item.x}`;
  }
}
