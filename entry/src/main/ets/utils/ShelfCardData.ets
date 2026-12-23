import { Context } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import { Book, BookTypeSupport } from '@legado/sourceengine';
import { AppDatabase } from '../model/data/AppDatabase';
import { BookCoverResolver } from './BookCoverResolver';
import { BookshelfDisplaySettingsStore } from './BookshelfDisplaySettingsStore';
import { BookshelfSortHelper } from './BookshelfSortHelper';
import { CoverGallerySnapshot, CoverGalleryStore } from './CoverGalleryStore';
import { PrivateShelfStore } from './PrivateShelfStore';
import {
  DesktopCardPayload,
  RECENT_READ_DEFAULT_DIMENSION,
  RECENT_READ_DIMENSION_2_2,
  RECENT_READ_DIMENSION_4_4,
  RecentReadCardDataProvider
} from './RecentReadCardData';
import { SearchExplorePendingBook } from './SearchExplorePendingBook';
import { ShelfCardCover, ShelfCardCovers } from './ShelfCardCovers';
import { ShelfCardBook, ShelfCardLayout } from './ShelfCardLayout';
import { ShelfParchment } from './ShelfParchment';
import { ShelfUpdateBadge } from './ShelfUpdateBadge';

/** “书架”桌面卡片的数据；书的摆法由卡片页按实际大小算（ShelfCardLayout）。 */
export class ShelfCardData extends DesktopCardPayload {
  dimension: number = RECENT_READ_DEFAULT_DIMENSION;
  darkMode: boolean = false;
  /** 书读出来之前为 false：只画搁板，不说“还没有书”。 */
  ready: boolean = false;
  total: number = 0;
  updated: number = 0;
  accentColor: string = '#007DFF';
  /** ShelfCardBook[] 的 JSON。 */
  books: string = '[]';
  /** 未读角标只画红点，跟着封面标识的“未读样式”。 */
  dotBadge: boolean = false;
}

export class ShelfCardDataProvider {
  /** 同时解几张封面：卡片进程内存小。 */
  private static readonly COVER_WORKERS: number = 3;
  /** 网络封面还没下载时最多等这么久，等不到先画纯色书，下次刷新再补。 */
  private static readonly COVER_WAIT_MS: number = 5000;

  static empty(dimension: number, darkMode: boolean): ShelfCardData {
    const data = new ShelfCardData();
    data.version = Date.now();
    data.dimension = dimension > 0 ? dimension : RECENT_READ_DEFAULT_DIMENSION;
    data.darkMode = darkMode;
    return data;
  }

  static async load(context: Context, dimension: number, darkMode: boolean): Promise<ShelfCardData> {
    const data = ShelfCardDataProvider.empty(dimension, darkMode);
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const shelf = PrivateShelfStore.publicBooks(SearchExplorePendingBook.filterShelfBooks(await db.getAllBooks()));
    const shown = BookshelfSortHelper.getRecentReadBooks(shelf, ShelfCardDataProvider.bookCountFor(data.dimension));
    data.total = shelf.length;
    data.updated = shelf.filter((book: Book): boolean => ShelfUpdateBadge.has(book)).length;
    data.orderSignature = ShelfCardDataProvider.signature(shelf);
    data.accentColor = await RecentReadCardDataProvider.themeAccentColor(context, darkMode);
    try {
      data.dotBadge = await BookshelfDisplaySettingsStore.loadUnreadBadgeStyle(context) === 'dot';
    } catch (e) {
      console.warn('读取书架卡片未读样式失败:', e);
    }
    const covers = await ShelfCardDataProvider.loadCovers(context, shown, darkMode);
    const books: ShelfCardBook[] = [];
    const keys = new Map<string, string>();
    for (let index = 0; index < shown.length; index++) {
      const item = ShelfCardDataProvider.describe(shown[index], covers[index]);
      item.cover = ShelfCardDataProvider.attach(data, keys, covers[index].path);
      books.push(item);
    }
    data.books = JSON.stringify(books);
    data.ready = true;
    ShelfCardCovers.trim(context, covers.map((cover: ShelfCardBookCover): string => cover.path)).catch((): void => {});
    return data;
  }

  /** 卡片上看得见的内容变没变：本数、有更新的本数，以及排在前面的书。 */
  static signature(shelf: Book[]): string {
    const updated = shelf.filter((book: Book): boolean => ShelfUpdateBadge.has(book)).length;
    const order = BookshelfSortHelper.getRecentReadBooks(shelf, ShelfCardLayout.BOOKS_LARGE)
      .map((book: Book): string => `${book.bookUrl}#${BookshelfSortHelper.getBookReadTime(book)}#` +
        `${ShelfUpdateBadge.has(book) ? book.totalChapterNum : ''}`);
    return `${shelf.length}|${updated}|${ShelfParchment.hash(order.join('|')).toString(16)}`;
  }

  private static bookCountFor(dimension: number): number {
    if (dimension === RECENT_READ_DIMENSION_2_2) return ShelfCardLayout.BOOKS_SMALL;
    return dimension === RECENT_READ_DIMENSION_4_4 ? ShelfCardLayout.BOOKS_LARGE : ShelfCardLayout.BOOKS_MEDIUM;
  }

  private static describe(book: Book, cover: ShelfCardBookCover): ShelfCardBook {
    const item = new ShelfCardBook();
    item.url = book.bookUrl;
    item.title = (book.name || '').trim() || '未命名书籍';
    // 与书柜书脊上的书名同一套处理：去掉括注和标点。
    const plain = item.title.replace(/[（(【\[〔《<][^）)】\]〕》>]*[）)】\]〕》>]/g, '').replace(/[\s\p{P}\p{S}]/gu, '');
    const name = plain || item.title;
    item.latin = ShelfParchment.isLatinTitle(name);
    // 西文书名要留着词间的空格。
    item.name = item.latin ? item.title : ShelfParchment.foldRomanNumerals(name);
    item.audio = BookTypeSupport.isAudio(book);
    item.percent = RecentReadCardDataProvider.progressPercent(book);
    if (ShelfUpdateBadge.has(book)) {
      const unread = book.totalChapterNum > 0 ? book.getUnreadChapterNum() : 0;
      item.unread = unread > 0 ? Math.min(99, unread) : -1;
    }
    item.seed = ShelfParchment.hash(book.bookUrl);
    item.bare = cover.themed || !cover.path;
    const look = ShelfParchment.look(cover.path ? (cover.tone || '#3A342E') : ShelfParchment.paletteColor(book.bookUrl));
    item.paper = look.paper;
    item.ink = look.ink;
    item.halo = look.halo;
    return item;
  }

  /** 同一张封面（主题统一封面时很多本书共用）只传一份。 */
  private static attach(data: ShelfCardData, keys: Map<string, string>, path: string): string {
    if (!path) return '';
    const known = keys.get(path);
    if (known !== undefined) return known;
    let address = '';
    try {
      const key = `shelf${keys.size}Cover${data.version}`;
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      data.formImages[key] = file.fd;
      address = `memory://${key}`;
    } catch (e) {
      console.warn('打开书架卡片封面失败:', e);
    }
    keys.set(path, address);
    return address;
  }

  private static async loadCovers(context: Context, books: Book[], darkMode: boolean): Promise<ShelfCardBookCover[]> {
    const covers: ShelfCardBookCover[] = books.map((): ShelfCardBookCover => new ShelfCardBookCover());
    let settings = new CoverGallerySnapshot();
    try {
      settings = await CoverGalleryStore.load(context);
    } catch (e) {
      console.warn('加载书架卡片封面设置失败:', e);
    }
    let next = 0;
    const work = async (): Promise<void> => {
      while (next < books.length) {
        const index = next++;
        const slot = covers[index];
        const task = ShelfCardDataProvider.loadCover(context, books[index], darkMode, settings, slot);
        await Promise.race([task, new Promise<void>((resolve: () => void): void => {
          setTimeout(resolve, ShelfCardDataProvider.COVER_WAIT_MS);
        })]);
      }
    };
    const workers: Array<Promise<void>> = [];
    for (let index = 0; index < ShelfCardDataProvider.COVER_WORKERS; index++) workers.push(work());
    await Promise.all(workers);
    // 等不及的封面稍后才写进来，会和已经发走的内容对不上，这里定下来。
    return covers.map((cover: ShelfCardBookCover): ShelfCardBookCover => {
      const settled = new ShelfCardBookCover();
      settled.path = cover.path;
      settled.tone = cover.tone;
      settled.themed = cover.themed;
      return settled;
    });
  }

  private static async loadCover(context: Context, book: Book, darkMode: boolean, settings: CoverGallerySnapshot,
    slot: ShelfCardBookCover): Promise<void> {
    try {
      const cover = await RecentReadCardDataProvider.coverOf(context, book, darkMode, settings);
      if (!cover.raw) return;
      const source = await BookCoverResolver.prepareFile(context, cover.raw);
      if (!source) return;
      const small = await ShelfCardCovers.prepare(context, source);
      slot.tone = small.tone;
      slot.themed = cover.themed;
      slot.path = small.path;
    } catch (e) {
      console.warn('准备书架卡片封面失败:', book.name, e);
    }
  }
}

class ShelfCardBookCover extends ShelfCardCover {
  themed: boolean = false;
}
