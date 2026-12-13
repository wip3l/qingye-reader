import { Context } from '@kit.AbilityKit';
import { Book } from '@legado/sourceengine';
import { appDb } from '../../model/data/AppDatabase';
import { BookshelfSortHelper } from '../../utils/BookshelfSortHelper';
import { LocalBookService } from './LocalBookService';

/**
 * 解析版本升级后，旧版导入的本地书第一次打开要先按新规则重建目录，大书要等好几秒。这里趁应用空闲提前做掉：
 * 按最近阅读的先后一次一本，只在首页可见、没在朗读、没在导入时做，不满足就等着。没做完的下次启动接着做
 * （按解析版本挑书，做过的不会再挑）。打开的书正好在整理时，打开那边等同一轮结果（见 ensureLocalParserCurrent）。
 */
export class LocalParserUpgrader {
  /** 每整理完一本写一次（`时间\n书地址`），书架据此只换这一本的记录。 */
  static readonly REBUILT_KEY: string = 'localParserUpgradedBook';
  /** 冷启动后先等首屏、同步这些忙完再开始。 */
  private static readonly START_DELAY_MS: number = 8000;
  /** 两本之间歇一下，把主线程和数据库让给界面。 */
  private static readonly GAP_MS: number = 1500;
  private static readonly IDLE_POLL_MS: number = 3000;
  private static readonly CLOUD_PLACEHOLDER_KEY: string = 'cloudPlaceholder';

  private static running: boolean = false;
  private static pending: number = 0;
  /** 此刻正在整理的那一本。 */
  private static currentUrl: string = '';
  private static isIdle: () => boolean = (): boolean => false;

  /** 首页调用；isIdle 说首页此刻是否在前台可见。重复调用只更新判断函数。 */
  static start(context: Context, isIdle: () => boolean): void {
    LocalParserUpgrader.isIdle = isIdle;
    if (LocalParserUpgrader.running) return;
    LocalParserUpgrader.running = true;
    setTimeout((): void => {
      LocalParserUpgrader.run(context)
        .catch((e: Error): void => console.warn('[LocalParserUpgrader] 后台整理本地书失败:', e))
        .finally((): void => {
          LocalParserUpgrader.pending = 0;
          LocalParserUpgrader.running = false;
        });
    }, LocalParserUpgrader.START_DELAY_MS);
  }

  /** 除了 bookUrl 这本，还有本地书排着队等后台整理。 */
  static hasPendingBesides(bookUrl: string): boolean {
    const self = LocalParserUpgrader.currentUrl === bookUrl ? 1 : 0;
    return LocalParserUpgrader.pending - self > 0;
  }

  private static async run(context: Context): Promise<void> {
    await appDb.initWithContext(context);
    const books = (await appDb.getAllBooks()).filter((book: Book): boolean =>
      book.getVariable(LocalParserUpgrader.CLOUD_PLACEHOLDER_KEY) !== '1' && LocalBookService.needsParserUpgrade(book));
    if (books.length === 0) return;
    books.sort((a: Book, b: Book): number =>
      BookshelfSortHelper.getBookReadTime(b) - BookshelfSortHelper.getBookReadTime(a));
    LocalParserUpgrader.pending = books.length;
    for (const listed of books) {
      await LocalParserUpgrader.waitIdle();
      // 排队期间可能已经打开过（打开时就整理了）、删掉了或在书架上改过，按库里最新的来。
      const book = await appDb.getBook(listed.bookUrl);
      if (book && book.getVariable(LocalParserUpgrader.CLOUD_PLACEHOLDER_KEY) !== '1' &&
        LocalBookService.needsParserUpgrade(book)) {
        LocalParserUpgrader.currentUrl = book.bookUrl;
        try {
          if (await LocalBookService.ensureLocalParserCurrent(context, book)) {
            AppStorage.setOrCreate<string>(LocalParserUpgrader.REBUILT_KEY, `${Date.now()}\n${book.bookUrl}`);
          }
        } catch (e) {
          // 这一本留到打开时再整理，不影响后面的书。
          console.warn('[LocalParserUpgrader] 整理失败:', book.name, e);
        }
        LocalParserUpgrader.currentUrl = '';
      }
      LocalParserUpgrader.pending = Math.max(0, LocalParserUpgrader.pending - 1);
      await LocalParserUpgrader.sleep(LocalParserUpgrader.GAP_MS);
    }
  }

  private static idleNow(): boolean {
    if (!LocalParserUpgrader.isIdle()) return false;
    if (LocalBookService.isImporting()) return false;
    return !(AppStorage.get<boolean>('globalTtsActive') === true && AppStorage.get<boolean>('globalTtsPaused') !== true);
  }

  private static async waitIdle(): Promise<void> {
    while (!LocalParserUpgrader.idleNow()) {
      await LocalParserUpgrader.sleep(LocalParserUpgrader.IDLE_POLL_MS);
    }
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, ms);
    });
  }
}
