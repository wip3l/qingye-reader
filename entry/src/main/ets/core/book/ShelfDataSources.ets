import { Book, BookGroup, SearchBook } from '@legado/sourceengine';
import { ExploreSourceOption } from './ExploreCoordinator';

export class ShelfTileSortEntry {
  kind: string = 'book'; key: string = ''; book: Book | null = null; group: BookGroup | null = null;
  readTime: number = 0; addTime: number = 0; updateTime: number = 0;
  name: string = ''; pinned: boolean = false; originalOrder: number = 0;
}
export class ShelfBookDataSource implements IDataSource {
  private books: Book[] = []; private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.books.length; }
  getData(index: number): Book { return this.books[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { if (!this.listeners.includes(listener)) this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { const i = this.listeners.indexOf(listener); if (i >= 0) this.listeners.splice(i, 1); }
  replace(books: Book[], force: boolean = false): void {
    if (!force && this.books.length === books.length && this.books.every((b, i) => b === books[i])) return;
    this.books = [...books]; for (const listener of this.listeners) listener.onDataReloaded();
  }
}
export class ShelfTileEntryDataSource implements IDataSource {
  private entries: ShelfTileSortEntry[] = []; private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.entries.length; } getData(index: number): ShelfTileSortEntry { return this.entries[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { if (!this.listeners.includes(listener)) this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { const i = this.listeners.indexOf(listener); if (i >= 0) this.listeners.splice(i, 1); }
  replace(entries: ShelfTileSortEntry[], force: boolean = false): void {
    if (!force && this.entries.length === entries.length && this.entries.every((e, i) => e.key === entries[i].key && e.book === entries[i].book && e.group === entries[i].group)) return;
    this.entries = [...entries]; for (const listener of this.listeners) listener.onDataReloaded();
  }
}

/** 各分类各自持有数据源和滚动器，横向翻页时旧页和新页可以同时存在。 */
export class ShelfCategoryPage {
  signature: string = '';
  books: Book[] = [];
  /** 按阅读状态分类以前的书（书柜常驻分类栏）：顶上的大书从这里取，换状态不换大书。没按状态分时和 books 是同一份。 */
  baseBooks: Book[] = [];
  /** 不看筛选、关键词和分类，这一页所在的书架（分组）里有没有书。 */
  hasShelfBooks: boolean = false;
  /** 书柜常驻分类栏各项的本数，键是阅读状态或类型。 */
  tabCounts: Map<string, number> = new Map<string, number>();
  /** 书柜列表现在排在最上面的是第几项。 */
  firstItem: number = 0;
  listSource: ShelfBookDataSource = new ShelfBookDataSource();
  tileSource: ShelfBookDataSource = new ShelfBookDataSource();
  entrySource: ShelfTileEntryDataSource = new ShelfTileEntryDataSource();
  /** 平铺“全部页分组：顶部一排”时横排里的分组（已按当前排序），以及排在横排后面的书数；其他情况为空。 */
  rowGroups: BookGroup[] = [];
  rootBookCount: number = 0;
  listScroller: ListScroller = new ListScroller();
  tileScroller: Scroller = new Scroller();
  listOffset: number = 0;
  tileOffset: number = 0;
}
export class ExploreSourceOptionDataSource implements IDataSource {
  private options: ExploreSourceOption[] = []; private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.options.length; } getData(index: number): ExploreSourceOption { return this.options[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { if (!this.listeners.includes(listener)) this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { const i = this.listeners.indexOf(listener); if (i >= 0) this.listeners.splice(i, 1); }
  replace(options: ExploreSourceOption[]): void { this.options = options.slice(); for (const listener of this.listeners) listener.onDataReloaded(); }
}
/** 搜索范围面板的书源列表，存的是书源在面板书源数组里的下标。 */
export class SearchSourceIndexDataSource implements IDataSource {
  private indexes: number[] = []; private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.indexes.length; } getData(index: number): number { return this.indexes[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { if (!this.listeners.includes(listener)) this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { const i = this.listeners.indexOf(listener); if (i >= 0) this.listeners.splice(i, 1); }
  replace(indexes: number[]): void { this.indexes = indexes.slice(); for (const listener of this.listeners) listener.onDataReloaded(); }
}
/** “从图集选择”弹层里当前图集的图片地址。 */
export class GalleryCoverDataSource implements IDataSource {
  private covers: string[] = []; private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.covers.length; } getData(index: number): string { return this.covers[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { if (!this.listeners.includes(listener)) this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { const i = this.listeners.indexOf(listener); if (i >= 0) this.listeners.splice(i, 1); }
  replace(covers: string[]): void { this.covers = covers.slice(); for (const listener of this.listeners) listener.onDataReloaded(); }
}
export class ExploreMetadataTask { book: SearchBook = new SearchBook(); loadVersion: number = 0; }
