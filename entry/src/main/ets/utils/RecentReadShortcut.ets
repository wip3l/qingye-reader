import { Router, router, UIContext, window } from '@kit.ArkUI';
import image from '@ohos.multimedia.image';
import { Book, BookTypeSupport } from '@legado/sourceengine';
import { CardOpenCover } from '../components/CardOpenCover';
import { SHELF_OPENING_PAGE_SNAPSHOT_KEY } from '../components/reader/ReaderShelfCoverOpening';
import { LocalBookService } from '../core/book/LocalBookService';
import { ReaderOpenSnapshot, ReaderOpenSnapshotStore } from '../core/reader/ReaderOpenSnapshotStore';
import { AppDatabase } from '../model/data/AppDatabase';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ReaderEyeCare } from './ReaderEyeCare';
import { ReaderSettingsStore } from './ReaderSettingsStore';
import { ShelfCoverDecode } from './ShelfCoverDecode';

export const OPEN_BOOK_SHORTCUT_ACTION = 'open_book';
/** 书架卡片的空白处和标题：回到书架。 */
export const OPEN_SHELF_SHORTCUT_ACTION = 'open_shelf';

const HOME_PAGE = 'pages/Index';
const STARTUP_PAGE = 'pages/Startup';
/** 开着一本书的页面：换书前要先存进度、交接播放，请求由页面自己接手（各页的 openPendingShortcut / onShortcut）。 */
const BOOK_PAGES: string[] = ['pages/ReadBook', 'pages/PdfReadBook', 'pages/EpubOriginalReadBook', 'pages/AudioBook',
  'pages/VideoPlayer'];
/** 应用回到前台后这么久之内，系统的打开动画还没播完。 */
const RESUME_MOTION_MS = 600;
/** 上次那一页的图不在内存里时最多等它解码这么久，再晚就不如直接建页。 */
const PAGE_IMAGE_WAIT_MS = 60;

class RecentReadRouteParams {
  bookUrl: string = '';
  shortcutEntry: string = 'true';
  shortcutReplace: string = 'false';
  /** 'true' 表示系统正在播打开应用的动画，目标页进场不再播自己的转场（返回时照旧）。 */
  shortcutDirect: string = 'false';
  /** 'true' 表示已经查过书的格式，阅读页不用再查一遍。 */
  formatChecked: string = 'false';

  constructor(bookUrl: string, replace: boolean = false, direct: boolean = false) {
    this.bookUrl = bookUrl;
    this.shortcutReplace = replace ? 'true' : 'false';
    this.shortcutDirect = direct ? 'true' : 'false';
  }
}

class RouteTarget {
  url: string = '';
  params?: RecentReadRouteParams;
  /** 书读到第几章；进的不是阅读页或没查到书时是 -1。 */
  chapterIndex: number = -1;

  constructor(url: string, params?: RecentReadRouteParams) {
    this.url = url;
    this.params = params;
  }
}

/**
 * 桌面卡片、跨设备接续、小艺等入口打开一本书。
 *
 * 从后台被唤起时系统会播打开应用的动画，应用里再播一段页面转场就抢同一批帧。所以请求一到（窗口还没露出来）就跳转，
 * 按书的类型直接进对应页面，不再先进阅读页转一手，进场也不播转场。建页期间用 CardOpenCover 盖住原来那一页（多半是书架）。
 */
export class RecentReadShortcut {
  private static context: Context | null = null;
  private static windowOf: (() => window.Window | null) | null = null;
  /** 首页还没露出来就被目标页盖住了：首页收不到 onPageHide，转场和返回时的处理靠这个标记补上。 */
  private static homeCovered: boolean = false;
  /** 正在往首页上压目标页：这时首页露出来只是窗口先亮了，不是从目标页返回，标记先留着。 */
  private static homeCovering: boolean = false;
  /** 上次查到的是视频的书：再点时第一帧就能盖黑底，不用等查库。 */
  private static videoUrls: Set<string> = new Set<string>();

  /** windowOf 在主窗口还没建好时返回 null。 */
  static install(context: Context, windowOf: () => window.Window | null): void {
    RecentReadShortcut.context = context;
    RecentReadShortcut.windowOf = windowOf;
  }

  static isPending(): boolean {
    const action = AppStorage.get<string>('launchShortcutAction') || '';
    return action === OPEN_BOOK_SHORTCUT_ACTION;
  }

  /** reload：库里的进度刚被改过（跨设备接续），这本书正开着也要重新载入。 */
  static requestBook(bookUrl: string, reload: boolean = false): void {
    AppStorage.setOrCreate('launchShortcutAction', OPEN_BOOK_SHORTCUT_ACTION);
    AppStorage.setOrCreate('launchShortcutBookUrl', bookUrl);
    AppStorage.setOrCreate('launchShortcutReload', reload);
    // 正显示着的首页和开着书的页面监听这个值，在这一行里就接走了。
    AppStorage.setOrCreate('launchShortcutNonce', Date.now());
    RecentReadShortcut.routeUnclaimed();
  }

  /**
   * 首页在最上层时切到书架页签。正开着书或别的页面就停在原处：点到空白多半不是想关掉它。
   * 冷启动本来就进书架（带着这个参数启动，不会触发“启动继续阅读”）。
   */
  static requestShelf(): void {
    const appRouter = RecentReadShortcut.appRouter();
    if (!appRouter || RecentReadShortcut.topPage(appRouter) !== HOME_PAGE) return;
    AppStorage.setOrCreate('homeTabRequestIndex', 0);
    AppStorage.setOrCreate('homeTabRequestNonce', (AppStorage.get<number>('homeTabRequestNonce') || 0) + 1);
  }

  static consume(): void {
    AppStorage.setOrCreate('launchShortcutAction', '');
    AppStorage.setOrCreate('launchShortcutBookUrl', '');
    AppStorage.setOrCreate('launchShortcutReload', false);
  }

  /** 要打开的就是页面上正开着的这本：不用跳转，请求就此了结。 */
  static takeIfOpen(openBookUrls: string[]): boolean {
    if (!RecentReadShortcut.isPending() || AppStorage.get<boolean>('launchShortcutReload') === true) return false;
    const bookUrl = AppStorage.get<string>('launchShortcutBookUrl') || '';
    if (!bookUrl || !openBookUrls.includes(bookUrl)) return false;
    RecentReadShortcut.consume();
    return true;
  }

  static async openPending(replaceWhenFallback: boolean = false): Promise<boolean> {
    const action = AppStorage.get<string>('launchShortcutAction') || '';
    const bookUrl = AppStorage.get<string>('launchShortcutBookUrl') || '';
    if (action === OPEN_BOOK_SHORTCUT_ACTION && bookUrl) {
      const reload = AppStorage.get<boolean>('launchShortcutReload') === true;
      RecentReadShortcut.consume();
      if (!replaceWhenFallback && !reload && RecentReadShortcut.showPlayingPanel(bookUrl)) return true;
      return await RecentReadShortcut.openBook(bookUrl, replaceWhenFallback, reload);
    }
    return false;
  }

  static async openBook(bookUrl: string, replaceWhenFallback: boolean = false,
    progressChanged: boolean = false): Promise<boolean> {
    if (!bookUrl) {
      return false;
    }
    // 替换当前页本来就没有转场动画。
    const direct = !replaceWhenFallback && RecentReadShortcut.resuming();
    // 这一句之前不能有 await：要赶在窗口显示之前盖上。
    const covered = direct && RecentReadShortcut.coverWindow(bookUrl, progressChanged);
    const painted = covered ? CardOpenCover.painted() : Promise.resolve();
    const target = await RecentReadShortcut.targetFor(bookUrl, replaceWhenFallback, direct);
    if (covered) {
      await RecentReadShortcut.handOffPageImage(bookUrl, target);
      // 建页会占住主线程几十毫秒，窗口还没显示就建会拖慢第一帧。
      await painted;
    }
    const opened = await RecentReadShortcut.navigate(target, replaceWhenFallback, direct);
    if (covered) {
      if (opened) {
        CardOpenCover.leave();
      } else {
        CardOpenCover.hide();
        RecentReadShortcut.publishPageImage(null);
      }
    }
    return opened;
  }

  /** 盖住原来那一页：内存里有这本书上次那一页的图就用图，没有就用页面底色（视频是黑底）。 */
  private static coverWindow(bookUrl: string, progressChanged: boolean): boolean {
    const uiContext = RecentReadShortcut.uiContext();
    if (!uiContext) return false;
    const size = RecentReadShortcut.windowSize();
    const shot = progressChanged ? null : ReaderOpenSnapshotStore.peek(bookUrl, size[0], size[1],
      RecentReadShortcut.darkMode(), RecentReadShortcut.themeRevision());
    return CardOpenCover.show(uiContext, RecentReadShortcut.usableImage(shot),
      RecentReadShortcut.coverColor(RecentReadShortcut.videoUrls.has(bookUrl)));
  }

  /** 查过书库后核对盖着的图，并把图交给阅读页：阅读页接着盖到正文排好，中间不露出加载画面。 */
  private static async handOffPageImage(bookUrl: string, target: RouteTarget): Promise<void> {
    const context = RecentReadShortcut.context;
    const size = RecentReadShortcut.windowSize();
    const shot = context && target.chapterIndex >= 0 ? await ReaderOpenSnapshotStore.open(context, bookUrl,
      target.chapterIndex, size[0], size[1], RecentReadShortcut.darkMode(), RecentReadShortcut.themeRevision(),
      PAGE_IMAGE_WAIT_MS) : null;
    const pixelMap = RecentReadShortcut.usableImage(shot);
    RecentReadShortcut.publishPageImage(pixelMap ? shot : null);
    const video = target.url === 'pages/VideoPlayer';
    const knownVideo = RecentReadShortcut.videoUrls.has(bookUrl);
    if (video) RecentReadShortcut.videoUrls.add(bookUrl); else RecentReadShortcut.videoUrls.delete(bookUrl);
    if (CardOpenCover.hasImage() !== !!pixelMap || knownVideo !== video) {
      CardOpenCover.update(pixelMap, RecentReadShortcut.coverColor(video));
    }
  }

  private static publishPageImage(shot: ReaderOpenSnapshot | null): void {
    AppStorage.setOrCreate<image.PixelMap | null>(SHELF_OPENING_PAGE_SNAPSHOT_KEY, shot ? shot.pixelMap : null);
    AppStorage.setOrCreate<string>(`${SHELF_OPENING_PAGE_SNAPSHOT_KEY}Meta`,
      shot ? `${shot.meta.bookUrl}\n${shot.meta.identity}` : '');
  }

  /** 图里带着的护眼滤层与现在不一致时不用。 */
  private static usableImage(shot: ReaderOpenSnapshot | null): image.PixelMap | null {
    return shot && ReaderEyeCare.snapshotTint(shot.meta.identity) !== ReaderEyeCare.SNAPSHOT_MISMATCH ?
      shot.pixelMap : null;
  }

  private static coverColor(video: boolean): string {
    return video ? '#000000' : ThemeRuntime.pageColor(RecentReadShortcut.darkMode());
  }

  private static darkMode(): boolean {
    return AppStorage.get<boolean>('appDarkMode') === true;
  }

  private static themeRevision(): number {
    return AppStorage.get<number>('themeRevision') || 0;
  }

  /** 主窗口的宽高（px），取不到是 0，这时没有图对得上。 */
  private static windowSize(): number[] {
    try {
      const mainWindow = RecentReadShortcut.windowOf ? RecentReadShortcut.windowOf() : null;
      if (!mainWindow) return [0, 0];
      const rect = mainWindow.getWindowProperties().windowRect;
      return [rect.width, rect.height];
    } catch (_) {
      return [0, 0];
    }
  }

  /** 首页的退出转场读这个：为真时目标页一帧就位，首页也不用动。 */
  static isHomeCovered(): boolean {
    return RecentReadShortcut.homeCovered;
  }

  /** 首页重新露出来时取走标记；为真表示是从目标页返回，不是应用从后台切回来。 */
  static takeHomeCovered(): boolean {
    if (RecentReadShortcut.homeCovering) return false;
    const covered = RecentReadShortcut.homeCovered;
    RecentReadShortcut.homeCovered = false;
    return covered;
  }

  /**
   * 没有页面接走的请求：首页在后台等着露出来，或最上层是设置、详情这类不管打开书的页面。
   * 以前要等回到首页才处理，点了卡片没反应，之后却突然打开那本书。
   */
  private static routeUnclaimed(): void {
    if (!RecentReadShortcut.isPending()) return;
    const appRouter = RecentReadShortcut.appRouter();
    // 冷启动时窗口还没有页面，或停在启动页：由启动页打开。
    if (!appRouter) return;
    const top = RecentReadShortcut.topPage(appRouter);
    if (!top || top === STARTUP_PAGE || BOOK_PAGES.includes(top)) return;
    const below = RecentReadShortcut.nearestBookPage(appRouter);
    if (below > 0) {
      // 下面压着开着书的页面：退回去由它接手。直接再叠一个的话，同一本书会有两个页面各记各的进度。
      appRouter.back(below);
      return;
    }
    RecentReadShortcut.openPending().catch((e: Error) => {
      console.error('打开最近阅读失败:', e);
    });
  }

  /**
   * 这本有声书正在后台播，首页又在最上层：打开首页自己的听书面板，不再叠一个听书页（关面板要关两次）。
   */
  private static showPlayingPanel(bookUrl: string): boolean {
    if (AppStorage.get<boolean>('globalTtsActive') !== true || AppStorage.get<string>('globalTtsMode') !== 'audio' ||
      AppStorage.get<string>('globalTtsBookUrl') !== bookUrl) {
      return false;
    }
    const appRouter = RecentReadShortcut.appRouter();
    if (!appRouter || RecentReadShortcut.topPage(appRouter) !== HOME_PAGE) return false;
    AppStorage.setOrCreate('globalTtsPanelAtOnce', RecentReadShortcut.resuming());
    AppStorage.setOrCreate('globalTtsPanelRequest', Date.now());
    return true;
  }

  /** 应用还在后台，或刚回到前台、系统的打开动画还在播。 */
  private static resuming(): boolean {
    const foregroundAt = AppStorage.get<number>('appLifecycleForegroundRevision') || 0;
    const backgroundAt = AppStorage.get<number>('appLifecycleBackgroundRevision') || 0;
    return backgroundAt > foregroundAt || (backgroundAt > 0 && Date.now() - foregroundAt < RESUME_MOTION_MS);
  }

  /** 按书的类型选页面；查不到或还判断不出类型的进阅读页，由它读过书源后再转。 */
  private static async targetFor(bookUrl: string, replace: boolean, direct: boolean): Promise<RouteTarget> {
    const params = new RecentReadRouteParams(bookUrl, replace, direct);
    const context = RecentReadShortcut.context;
    if (!context) return new RouteTarget('pages/ReadBook', params);
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(context);
      const book = await db.getBook(bookUrl);
      if (!book) return new RouteTarget('pages/ReadBook', params);
      if (BookTypeSupport.isVideo(book)) return new RouteTarget('pages/VideoPlayer', params);
      if (BookTypeSupport.isAudio(book)) return new RouteTarget('pages/AudioBook', params);
      params.formatChecked = 'true';
      if (LocalBookService.isPdfBook(book)) return RecentReadShortcut.readerTarget('pages/PdfReadBook', params, book);
      if (LocalBookService.canUseEpubOriginalLayout(book) &&
        AppStorage.get<boolean>(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT) === undefined) {
        // 冷启动时阅读设置可能还没载入，“EPUB 使用文件排版”会被当成默认的开。
        const settings = await ReaderSettingsStore.load(context);
        AppStorage.setOrCreate(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT, settings.epubFileLayout);
      }
      return RecentReadShortcut.readerTarget(LocalBookService.usesEpubOriginalLayout(book) ?
        'pages/EpubOriginalReadBook' : 'pages/ReadBook', params, book);
    } catch (e) {
      console.warn('查询要打开的书失败，交给阅读页处理:', e);
    }
    return new RouteTarget('pages/ReadBook', params);
  }

  private static readerTarget(url: string, params: RecentReadRouteParams, book: Book): RouteTarget {
    const target = new RouteTarget(url, params);
    target.chapterIndex = book.durChapterIndex;
    return target;
  }

  private static async navigate(target: RouteTarget, replace: boolean, direct: boolean): Promise<boolean> {
    const appRouter = RecentReadShortcut.appRouter();
    const coversHome = direct && !!appRouter && RecentReadShortcut.topPage(appRouter) === HOME_PAGE;
    if (coversHome) {
      RecentReadShortcut.homeCovered = true;
      RecentReadShortcut.homeCovering = true;
      ShelfCoverDecode.setCovered(true);
    }
    try {
      if (replace) {
        await (appRouter ? appRouter.replaceUrl(target) : router.replaceUrl(target));
      } else {
        await (appRouter ? appRouter.pushUrl(target) : router.pushUrl(target));
      }
      return true;
    } catch (e) {
      if (coversHome) {
        RecentReadShortcut.homeCovered = false;
        ShelfCoverDecode.setCovered(false);
      }
      console.error('打开最近阅读路由失败:', e);
      return false;
    } finally {
      if (coversHome) RecentReadShortcut.homeCovering = false;
    }
  }

  /** 窗口还没加载页面时是 null。 */
  private static uiContext(): UIContext | null {
    try {
      const mainWindow = RecentReadShortcut.windowOf ? RecentReadShortcut.windowOf() : null;
      return mainWindow ? mainWindow.getUIContext() : null;
    } catch (_) {
      return null;
    }
  }

  private static appRouter(): Router | null {
    const uiContext = RecentReadShortcut.uiContext();
    return uiContext ? uiContext.getRouter() : null;
  }

  private static topPage(appRouter: Router): string {
    try {
      const state = appRouter.getState();
      const name = state && state.name ? state.name : '';
      return name ? `pages/${name.substring(name.lastIndexOf('/') + 1)}` : '';
    } catch (_) {
      return '';
    }
  }

  /** 页面栈里离栈顶最近的、开着书的那一页的序号（从 1 起），没有返回 0。 */
  private static nearestBookPage(appRouter: Router): number {
    let index = 0;
    for (const url of BOOK_PAGES) {
      try {
        for (const state of appRouter.getStateByUrl(url)) index = Math.max(index, state.index);
      } catch (_) {
      }
    }
    return index;
  }
}
