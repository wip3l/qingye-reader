import { Context } from '@kit.AbilityKit';
import { Book, BookGroup } from '@legado/sourceengine';
import { AppDatabase } from '../model/data/AppDatabase';
import { BookshelfDisplaySettingsStore } from './BookshelfDisplaySettingsStore';
import { BookshelfStateStore } from './BookshelfStateStore';
import { ContinueReadingLaunchGuard } from './ContinueReadingLaunchGuard';
import { HdsFeedback } from './HdsFeedback';
import { PrivateShelfStore } from './PrivateShelfStore';
import { RecentReadShortcut } from './RecentReadShortcut';
import { ReaderReplaceRuleStore } from './ReaderReplaceRuleStore';
import { SearchExplorePendingBook } from './SearchExplorePendingBook';
import { ShelfCaseArrangeStore } from './ShelfCaseArrangeStore';
import { ShelfCoverSlots } from './ShelfCoverSlots';

/** 书架页挂载时直接拿来显示的一份书架数据。 */
export class ShelfSnapshot {
  /** 数据库里的全部书（含暂时隐藏的），书架页自己再按可见性过滤。 */
  storedBooks: Book[] = [];
  groups: BookGroup[] = [];
  /** 冷启动预读出来、还没被书架页用过：要按下面三项恢复上次停留的位置。 */
  startup: boolean = false;
  rememberGroup: boolean = false;
  /** 已核对过分组还在；不在或没开“记住打开分组”时为 0。 */
  activeGroupId: number = 0;
  typeTab: string = 'all';
  /** 刚读出来的，用完不必再读一遍；否则书架页显示后还要照常重读。 */
  fresh: boolean = false;
  loadedAt: number = 0;
  /** 开始读库的时间：比它晚的书架改动不在这份数据里。 */
  readStartedAt: number = 0;
}

/**
 * 书架数据在启动页期间读好，首页第一帧就带着书出来，不经过空白占位。
 * 之后每次读书架也留一份，首页因主题、深浅色切换重建书架页时先用它垫着。
 */
export class ShelfPreload {
  private static readonly FRESH_MS: number = 5000;
  /** 从开始预读算起，启动页最多等这么久；超过就照常进首页，由书架页自己读。 */
  private static readonly WAIT_LIMIT_MS: number = 1500;
  private static startedAt: number = 0;
  private static pending: Promise<void> | null = null;
  private static snapshot: ShelfSnapshot | null = null;
  /** 这次冷启动是从桌面图标正常打开的（没有卡片、接续、导入等别的入口），可以按“继续阅读”直接开书。 */
  private static plainLaunch: boolean = false;
  private static continueReading: boolean = false;

  static start(context: Context): void {
    if (ShelfPreload.pending) return;
    ShelfPreload.startedAt = Date.now();
    ShelfPreload.pending = ShelfPreload.run(context).catch((e: Error): void => {
      console.warn('预读书架失败:', e);
    });
  }

  /**
   * EntryAbility 判断这次是普通冷启动时调用（预读已在跑，读完后才看这个标记）。
   * 开了“继续阅读”就把上次读的书交给最近阅读快捷入口，由启动页或首页打开，返回时回到书架。
   */
  static markPlainLaunch(): void {
    ShelfPreload.plainLaunch = true;
  }

  /** 预读完成或到了等待上限就返回；没开始预读时立即返回。 */
  static wait(): Promise<void> {
    const pending = ShelfPreload.pending;
    if (!pending || ShelfPreload.snapshot) return Promise.resolve();
    const remaining = ShelfPreload.WAIT_LIMIT_MS - (Date.now() - ShelfPreload.startedAt);
    if (remaining <= 0) return Promise.resolve();
    return new Promise<void>((resolve: () => void): void => {
      const timer = setTimeout((): void => resolve(), remaining);
      pending.then((): void => {
        clearTimeout(timer);
        resolve();
      });
    });
  }

  /** 书架页挂载时取；冷启动那份只算一次“刚读出来”。 */
  static take(): ShelfSnapshot | null {
    const current = ShelfPreload.snapshot;
    if (!current) return null;
    const result = new ShelfSnapshot();
    result.storedBooks = current.storedBooks;
    result.groups = current.groups;
    result.startup = current.startup;
    result.rememberGroup = current.rememberGroup;
    result.activeGroupId = current.activeGroupId;
    result.typeTab = current.typeTab;
    result.loadedAt = current.loadedAt;
    result.fresh = current.startup && Date.now() - current.loadedAt < ShelfPreload.FRESH_MS;
    current.startup = false;
    return result;
  }

  /** 书架页每次读完书架后留一份；readStartedAt 是那次开始读库的时间。 */
  static remember(storedBooks: Book[], groups: BookGroup[], readStartedAt: number = 0): void {
    const snapshot = new ShelfSnapshot();
    snapshot.storedBooks = storedBooks;
    snapshot.groups = groups;
    snapshot.loadedAt = Date.now();
    snapshot.readStartedAt = readStartedAt;
    ShelfPreload.snapshot = snapshot;
  }

  /**
   * 书架上全部书（含暂时隐藏的）：最近一份书架数据是在 changedAt（最后一次书架改动，即 shelfUpdateTime）
   * 之后才开始读的，就直接用它，省一次整表读库；否则返回 null，由调用方自己读。只读，不要改里面的书。
   */
  static booksReadAfter(changedAt: number): Book[] | null {
    const current = ShelfPreload.snapshot;
    if (!current || current.readStartedAt <= 0 || current.readStartedAt <= changedAt) return null;
    return current.storedBooks;
  }

  private static async run(context: Context): Promise<void> {
    // 章节名净化规则、隐私书架开关、显示设置都影响书架第一帧，和读库同时进行。
    const rulesTask = ReaderReplaceRuleStore.load(context).then((): void => {}).catch((e: Error): void => {
      console.warn('预读替换净化规则失败:', e);
    });
    const privateTask = PrivateShelfStore.load(context).catch((e: Error): void => {
      console.warn('预读隐私书架设置失败:', e);
    });
    const stateTask = ShelfPreload.restoreState(context);
    // 手动排序的先后与书柜各层摆放：书架页挂载时还没读到就会先按别的顺序排一帧、读到后再重排。
    const arrangeTask = ShelfCaseArrangeStore.load(context);

    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const storedBooks = await db.getAllBooks();
    const groups = await db.getCustomBookGroups();
    await ShelfCoverSlots.sync(context,
      storedBooks.filter((book: Book) => !SearchExplorePendingBook.isPendingAddToShelf(book)));
    await rulesTask;
    await privateTask;
    await arrangeTask;
    const state = await stateTask;
    await ShelfPreload.openLastReadBook(context, storedBooks).catch((e: Error): void => {
      console.warn('继续阅读打开上次的书失败:', e);
    });
    // 等待期间书架页已经自己读过了（超过等待上限），以它留下的为准。
    if (ShelfPreload.snapshot) return;

    const snapshot = new ShelfSnapshot();
    snapshot.storedBooks = storedBooks;
    snapshot.groups = groups;
    snapshot.startup = true;
    snapshot.rememberGroup = state.rememberGroup;
    snapshot.activeGroupId = state.rememberGroup &&
      groups.some((group: BookGroup) => group.groupId === state.activeGroupId) ? state.activeGroupId : 0;
    snapshot.typeTab = state.typeTab;
    snapshot.loadedAt = Date.now();
    ShelfPreload.snapshot = snapshot;
  }

  /**
   * 只在启动页等书架的这段时间里做：读得太慢（超过等待上限）时用户可能已经在首页点开了别处，
   * 这时再跳进阅读页会很突兀，干脆不开。隐私书架的书和还没开始读的书不算。
   * 上次自动打开就卡死或闪退的书不再自动打开（见 ContinueReadingLaunchGuard），免得每次启动都卡在同一本书上。
   */
  private static async openLastReadBook(context: Context, storedBooks: Book[]): Promise<void> {
    if (!ShelfPreload.plainLaunch || !ShelfPreload.continueReading) return;
    ShelfPreload.plainLaunch = false;
    const failedUrl = await ContinueReadingLaunchGuard.takeFailedBookUrl(context);
    if (failedUrl) {
      const failed = storedBooks.find((book: Book) => book.bookUrl === failedUrl);
      const name = failed && failed.name ? `《${failed.name}》` : '上次的书';
      // 首页第一帧之后再提示，启动页上弹出来会被切页盖掉。
      setTimeout((): void => {
        HdsFeedback.showToast(`上次自动打开${name}没有成功，这次先停在书架`);
      }, 1200);
      return;
    }
    if (Date.now() - ShelfPreload.startedAt > ShelfPreload.WAIT_LIMIT_MS) return;
    // 这期间别的入口（小艺意图、外部文件等）已经要求打开别的内容时让给它。
    if (RecentReadShortcut.isPending() || AppStorage.get<string>('pendingBookSourceImportUri') ||
      AppStorage.get<string>('pendingLocalBookImportUri') || AppStorage.get<string>('pendingThemeImportUri') ||
      (AppStorage.get<string>('globalSearchPendingKeyword') || '').trim()) {
      return;
    }
    let latest: Book | null = null;
    for (const book of PrivateShelfStore.publicBooks(storedBooks)) {
      if (SearchExplorePendingBook.isPendingAddToShelf(book) || !Book.hasStartedReading(book)) continue;
      if (!latest || book.durChapterTime > latest.durChapterTime) latest = book;
    }
    if (!latest || await ContinueReadingLaunchGuard.isBlocked(context, latest)) return;
    await ContinueReadingLaunchGuard.arm(context, latest);
    // 写盘期间别的入口抢先要求打开别的内容时让给它；这次没开书，记录随计时擦掉。
    if (RecentReadShortcut.isPending()) return;
    RecentReadShortcut.requestBook(latest.bookUrl);
  }

  /** 显示设置、排序、分类栏展开状态直接放进 AppStorage，书架页挂载时读到的就是最终值。 */
  private static async restoreState(context: Context): Promise<ShelfSnapshot> {
    const state = new ShelfSnapshot();
    try {
      const settings = await BookshelfDisplaySettingsStore.load(context);
      BookshelfDisplaySettingsStore.applyToStorage(settings);
      state.rememberGroup = settings.rememberGroup;
      ShelfPreload.continueReading = settings.continueReadingOnLaunch;
    } catch (e) {
      console.warn('预读书架显示设置失败:', e);
    }
    try {
      // 旧版本只存在 PersistentStorage 里，偏好里还没有时沿用 AppStorage 当前值。
      const fallbackMode = BookshelfStateStore.normalizeSortMode(AppStorage.get<string>('bookshelfSortMode'));
      AppStorage.setOrCreate('bookshelfSortMode', await BookshelfStateStore.loadSortMode(context, fallbackMode));
      const fallbackExpanded = AppStorage.get<boolean>('bookshelfCategoryExpanded') !== false;
      AppStorage.setOrCreate('bookshelfCategoryExpanded',
        await BookshelfStateStore.loadCategoryExpanded(context, fallbackExpanded));
      if (state.rememberGroup) {
        state.activeGroupId = await BookshelfStateStore.loadActiveGroupId(context);
        state.typeTab = await BookshelfStateStore.loadTypeTab(context);
      }
    } catch (e) {
      console.warn('预读书架状态失败:', e);
    }
    return state;
  }
}
