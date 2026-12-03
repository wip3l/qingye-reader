import { Book, BookGroup, BookTypeSupport } from '@legado/sourceengine';
import { ShelfTileSortEntry } from '../core/book/ShelfDataSources';

/**
 * 书柜里一层上的一件东西，x 是它在这一层可摆放区域里的左边位置（vp）。
 * kind：book 立着的书（angle > 0 时以书底右角为轴往右斜靠）、lie 平放的一摞书、cd 有声书光盘、box 分组书盒、deco 摆件。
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
 * 书柜布局：按每件东西的宽度一层层装，装不下就换下一层。书脊的宽窄、高矮、斜靠与平放都按书的地址哈希取，
 * 同一本书每次排出来都一样；层末空出来的位置够大时放一件摆件。
 */
export class ShelfBookcaseLayout {
  /** 柜子离屏幕两边、柜框、框内留白。 */
  static readonly SIDE: number = 14;
  static readonly FRAME: number = 8;
  static readonly PAD: number = 8;
  /** 一格的内高与书的最大高度。 */
  static readonly WALL_HEIGHT: number = 150;
  static readonly BOOK_MAX: number = 134;
  static readonly BOARD_HEIGHT: number = 18;
  static readonly ROW_GAP: number = 16;
  static readonly GAP: number = 2;
  static readonly OBJECT_GAP: number = 6;
  static readonly BOX_WIDTH: number = 74;
  static readonly BOX_HEIGHT: number = 112;
  static readonly CD_WIDTH: number = 98;
  static readonly CD_SIZE: number = 88;
  static readonly DECOS: string[] = ['bookend', 'plant', 'hourglass'];

  static hash(text: string): number {
    let value = 2166136261;
    for (let index = 0; index < text.length; index++) {
      value ^= text.charCodeAt(index);
      value = Math.imul(value, 16777619);
    }
    return value >>> 0;
  }

  static contentWidth(viewportWidth: number): number {
    const inset = (ShelfBookcaseLayout.SIDE + ShelfBookcaseLayout.FRAME + ShelfBookcaseLayout.PAD) * 2;
    return Math.max(200, Math.floor(viewportWidth - inset));
  }

  static spineWidth(book: Book): number {
    return 26 + ShelfBookcaseLayout.hash(book.bookUrl) % 11;
  }

  static spineHeight(book: Book): number {
    const ratio = 0.8 + ((ShelfBookcaseLayout.hash(book.bookUrl) >>> 8) % 19) / 100;
    return Math.round(ShelfBookcaseLayout.BOOK_MAX * ratio);
  }

  static leanAngle(book: Book): number {
    return 8 + (ShelfBookcaseLayout.hash(book.bookUrl) >>> 16) % 6;
  }

  static lieLength(book: Book): number {
    return 104 + (ShelfBookcaseLayout.hash(book.bookUrl) >>> 4) % 18;
  }

  static lieThick(book: Book): number {
    return 21 + (ShelfBookcaseLayout.hash(book.bookUrl) >>> 12) % 6;
  }

  static decoWidth(deco: string): number {
    if (deco === 'plant') return 54;
    if (deco === 'hourglass') return 32;
    return 22;
  }

  static decoHeight(deco: string): number {
    if (deco === 'plant') return 70;
    if (deco === 'hourglass') return 60;
    return 92;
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
    bookKey: (book: Book) => string): ShelfCaseRow[] {
    const width = ShelfBookcaseLayout.contentWidth(viewportWidth);
    const rows: ShelfCaseRow[] = [];
    let current: ShelfCaseItem[] = [];
    let cursor = 0;
    let decoTurn = 0;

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
      for (let attempt = 0; attempt < ShelfBookcaseLayout.DECOS.length; attempt++) {
        const deco = ShelfBookcaseLayout.DECOS[(decoTurn + attempt) % ShelfBookcaseLayout.DECOS.length];
        const decoWidth = ShelfBookcaseLayout.decoWidth(deco);
        if (decoWidth + 12 > left) continue;
        const item = new ShelfCaseItem();
        item.kind = 'deco';
        item.deco = deco;
        item.width = decoWidth;
        item.height = ShelfBookcaseLayout.decoHeight(deco);
        item.x = cursor + Math.max(6, Math.round((left - decoWidth) / 2));
        item.key = `deco_${deco}`;
        current.push(item);
        decoTurn++;
        break;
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
        item.kind = 'cd';
        item.book = book;
        item.width = ShelfBookcaseLayout.CD_WIDTH;
        item.height = ShelfBookcaseLayout.CD_SIZE;
        item.key = `cd_${book.bookUrl}`;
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
        item.width = length + 4;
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
    return rows;
  }

  private static itemKey(item: ShelfCaseItem, bookKey: (book: Book) => string): string {
    if (item.kind === 'box' && item.group) return `${item.key}_${item.group.groupName}_${item.x}`;
    if (item.kind === 'lie') return `${item.x}_` + item.books.map((book: Book): string => bookKey(book)).join('+');
    if (item.book) return `${item.kind}_${item.x}_${item.angle}_${bookKey(item.book)}`;
    return `${item.key}_${item.x}`;
  }
}
