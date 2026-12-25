// 书柜顶上的“继续阅读”大书和常驻分类栏：阅读状态怎么分、各类本数、换类与停靠、升级默认值，以及大书与书脊谁来开合。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const source = readEtsModule('components/home/BookshelfPage.ets');
const compile = code => stripTypeScriptTypes(code.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export /gm, ''));
const pick = (text, names) => names.map(name => {
  const found = text.match(new RegExp(`^  (?:private |static |async )*${name}\\(`, 'm'));
  assert.ok(found, name);
  return text.slice(found.index, text.indexOf('\n  }', found.index) + 4);
}).join('\n');

const timers = [];
const context = vm.createContext({
  console, Map, Set, Date, ListScroller: class {}, Scroller: class {},
  SHELF_COVER_INITIAL_PREFETCH_COUNT: 16, setTimeout: fn => { timers.push(fn); return timers.length; }, clearTimeout() {},
  BookMarkStatus: { NONE: 0, READ: 4 }, ScrollAlign: { START: 'start' }, LengthMetrics: { vp: value => value },
  AppSpacing: { MD: 8 }, ShelfBookcaseLayout: { ROW_GAP: 20, ROW_PITCH: 179 }, Book: { hasStartedReading: book => book.read > 0 },
  BookTypeSupport: { isVideo: () => false, isAudio: b => b.type === 'audio', isImage: b => b.type === 'image' },
  BookshelfSortHelper: { heldRevision: 0, getPinnedRecentReadBooks: (books, count) =>
    books.filter(b => b.read > 0).sort((a, b) => b.read - a.read).slice(0, count) },
  BookshelfDisplaySettingsStore: { normalizeLastReadPinCount: n => n }, LATEST_READ_TILE_CACHE_SIZE: 4,
  LatestReadTileCacheEntry: class { constructor(books, count, held, result) { Object.assign(this, { books, count, held, result }); } }
});
vm.runInContext(compile(readEtsModule('core/book/ShelfDataSources.ets')) + stripTypeScriptTypes(`
class BookshelfPage {
  static TYPE_TAB_IDS = ['all', 'text', 'image', 'audio', 'video'];
  static CASE_STATUS_IDS = ['all', 'reading', 'unread', 'done'];
  static CASE_TABS_HEIGHT = 48; static SEARCH_BAR_HEIGHT = 40; static CASE_EMPTY_HEIGHT = 180;
  ${pick(source, ['shelfCaseTabsOn', 'shelfCaseTabsByType', 'shelfCaseStatus', 'shelfCaseStatusOf', 'matchesShelfCaseStatus',
    'shelfNarrowed', 'countShelfCaseTabs', 'shouldShowShelfCaseTabs', 'shelfCaseHeadStays', 'shelfCaseTabIds', 'isShelfCaseTabSelected',
    'selectShelfCaseTab', 'startShelfCasePageDocked', 'scrollShelfCaseToTabs', 'settleShelfCaseTabs', 'shelfCaseTabsIndex',
    'shelfCaseTabsTop', 'shelfCaseBottomInset', 'shelfCaseTabsDockShown', 'updateShelfCaseTabsDock', 'shouldShowShelfCaseHero', 'shelfCaseHeroBooks',
    'getLatestReadTileBooks', 'shouldShowShelfCaseGreeting', 'shelfReadProgressKey', 'refreshShelfTypeTabs', 'activeShelfTypeTab',
    'shelfPageKey', 'shelfBaseGroupId', 'pageGroupId', 'pageTypeKey', 'isTileGroupPageKey', 'tileGroupPageKey', 'matchesShelfGroup',
    'shelfBookType', 'shelfCategoryPage', 'shelfBooksForPage', 'applyShelfScope', 'booksForShelfScope', 'isInShelfView', 'setShelfPage',
    'switchShelfScopeBySelection', 'canSelectShelfPage', 'shelfPageOrder', 'showsShelfScopeTabs', 'isShelfCaseHeroScope',
    'shelfCoverScope', 'shelfCaseManualRows', 'shelfTileScrollerForPage'])}
}
globalThis.api = { BookshelfPage };`), context);

const all = [
  { bookUrl: 'reading', read: 50, progress: 40, type: 'text' },
  { bookUrl: 'unread', read: 0, progress: 0, type: 'text' },
  { bookUrl: 'finished', read: 30, progress: 100, type: 'text', finished: true },
  { bookUrl: 'caught-up', read: 90, progress: 100, type: 'text' },
  { bookUrl: 'marked', read: 20, progress: 10, type: 'image', mark: 4 },
  { bookUrl: 'grouped', read: 0, progress: 0, type: 'audio', group: 7 },
  { bookUrl: 'secret', read: 99, progress: 50, type: 'text', isPrivate: true }
].map(b => ({ isPrivate: false, group: 0, ...b }));

function shelfWith(extra = {}) {
  const shelf = new context.api.BookshelfPage();
  const jumps = [];
  Object.assign(shelf, {
    allBooks: all, books: [], shelfScope: 'all', shelfTypeTab: 'image', shelfTypeTabIds: ['all'], shelfCaseStatusTab: 'all',
    activeShelfGroupId: 0, bookshelfLayoutMode: 'bookcase', bookshelfBookcaseTabs: true, bookshelfBookcaseTabsBy: 'status',
    bookshelfBookcaseHero: true, bookshelfGreetingMode: 'time', bookshelfTypeCategoryEnabled: true, bookshelfShowAllTypeTab: true,
    bookshelfLastReadPinCount: 3, bookshelfLastReadPinMode: 'off', latestReadTileCache: [], shelfCategoryPages: new Map(),
    tileGroupPages: new Map(), shelfCategoryRevision: 0, shelfAppliedSearchKeyword: '', shelfFilterKeys: '', isBookMultiSelect: false,
    privateShelfEnabled: true, privateShelfHasPassword: false, privateShelfRevealed: false, shelfScopeSwapTimer: -1,
    shelfScopeFinishTimer: -1, shelfTileViewportWidth: 360, sortMode: 'manual', statusBarHeight: 36, shelfSearchActive: false,
    shelfCaseTabsDocked: false, shelfComponentActive: true,
    isBookcaseLayout() { return this.bookshelfLayoutMode === 'bookcase'; }, isTileLayout: () => true,
    isLatestTileCardLarge: () => false, isTileGroupPage: () => false, tileGroupRowMode: () => false, shelfSoloMenuMode: () => false,
    shelfHeaderCollapseValue: () => 0, sortBooks: books => books.slice(), matchesShelfSearch: () => true,
    matchesShelfFilters() { return true; }, shelfFilterKeyList() { return this.shelfFilterKeys ? this.shelfFilterKeys.split(',') : []; },
    getReadProgressValue: b => b.progress, isShelfBookFinished: b => !!b.finished, shelfBookMarkStatus: b => b.mark || 0,
    packShelfCase: books => ({ rows: books.length ? [books.map(b => b.bookUrl)] : [], planner: null }),
    shelfCaseSource: page => ({ replace: rows => { page.rows = rows; } }), checkShelfCaseSeat() {},
    putBackShelfCaseBook() {}, restoreShelfCasePrePull() {}, refreshShelfCoverCache() {}, ensureShelfBookCoverCache() {},
    animatePrivateShelfLayer() {}, reloadShelfDataSources() { this.shelfCategoryRevision++; },
    ...extra
  });
  shelf.jumps = jumps;
  shelf.applyShelfScope();
  return shelf;
}
const urls = books => Array.from(books, b => b.bookUrl);

// 阅读状态：连载追到最新章还在“在读”，用户标了“读完”的算已读完。
{
  const shelf = shelfWith();
  const status = Object.fromEntries(all.map(b => [b.bookUrl, shelf.shelfCaseStatusOf(b)]));
  assert.deepEqual(status, { reading: 'reading', unread: 'unread', finished: 'done', 'caught-up': 'reading', marked: 'done',
    grouped: 'unread', secret: 'reading' });
  const page = shelf.shelfCategoryPage('all');
  assert.deepEqual(Object.fromEntries(page.tabCounts), { all: 6, reading: 2, unread: 2, done: 2 }, 'private books are not counted');
  assert.deepEqual(Array.from(shelf.shelfTypeTabIds), ['all'], 'by status there is a single page to stay on');
  assert.equal(shelf.showsShelfScopeTabs(), false, 'the pull-down category bar gives way');
}
// 换状态只换搁板上的书，不换大书；手动摆好的层不能套在一部分书上。
{
  const shelf = shelfWith();
  assert.deepEqual(urls(shelf.shelfCaseHeroBooks('all')), ['caught-up', 'reading', 'finished']);
  context.ShelfCaseArrangeStore = { rowsOf: () => [['b:reading']] };
  assert.ok(shelf.shelfCaseManualRows('all'));
  shelf.selectShelfCaseTab('unread');
  assert.deepEqual(urls(shelf.shelfBooksForPage('all')), ['unread', 'grouped']);
  assert.deepEqual(urls(shelf.books), ['unread', 'grouped'], 'the count beside the title follows');
  assert.deepEqual(urls(shelf.shelfCaseHeroBooks('all')), ['caught-up', 'reading', 'finished']);
  assert.equal(shelf.shelfCaseManualRows('all'), null);
  assert.deepEqual(urls(shelf.shelfBooksForPage('g7:all')), ['grouped'], 'a folder opened from here shows the same slice');
  shelf.allBooks = all.filter(b => b.read > 0);
  shelf.applyShelfScope();
  assert.equal(shelf.shelfBooksForPage('all').length, 0);
  assert.equal(shelf.shelfCaseHeadStays('all'), true, 'an empty category keeps the big book and the bar');
  shelf.allBooks = [];
  shelf.applyShelfScope();
  assert.equal(shelf.shelfCaseHeadStays('all'), false, 'an empty shelf shows the usual empty page');
}
// 隐私书架不看阅读状态，也没有分类栏；进出不改写用户选过的类型。
{
  const shelf = shelfWith();
  shelf.selectShelfCaseTab('unread');
  shelf.setShelfPage('private');
  assert.deepEqual(urls(shelf.books), ['secret']);
  assert.equal(shelf.shouldShowShelfCaseTabs('private'), false);
  assert.equal(shelf.shelfNarrowed('private'), false);
  shelf.setShelfPage('all');
  assert.equal(shelf.shelfTypeTab, 'image');
}
// 按类型：分类页和原来的分类栏一样，本数按类型数；关掉“书籍分类”就只剩阅读状态。
{
  const shelf = shelfWith({ bookshelfBookcaseTabsBy: 'type', shelfTypeTab: 'all' });
  assert.deepEqual(Array.from(shelf.shelfCaseTabIds()), ['all', 'text', 'image', 'audio']);
  assert.deepEqual(Object.fromEntries(shelf.shelfCategoryPage('all').tabCounts), { all: 6, text: 4, image: 1, audio: 1 });
  shelf.selectShelfCaseTab('image');
  assert.deepEqual(urls(shelf.books), ['marked']);
  assert.equal(shelf.isShelfCaseTabSelected('image'), true);
  assert.equal(shelf.shelfNarrowed('image'), false, 'type pages keep their own arrangement');
  shelf.bookshelfTypeCategoryEnabled = false;
  assert.deepEqual(Array.from(shelf.shelfCaseTabIds()), ['all', 'reading', 'unread', 'done']);
}
// 别的布局不受影响。
{
  const shelf = shelfWith({ bookshelfLayoutMode: 'companion', shelfCaseStatusTab: 'unread' });
  assert.equal(shelf.shelfCaseTabsOn(), false);
  assert.equal(shelf.shelfCaseStatus(), 'all');
  assert.equal(shelf.showsShelfScopeTabs(), true);
  assert.equal(shelf.isShelfCaseHeroScope(shelf.shelfCoverScope('all', true)), false);
}
// 大书和问候语一样，多选、搜索、分组页里不显示；没读过书也没有。
{
  const shelf = shelfWith();
  assert.equal(shelf.shouldShowShelfCaseHero('all'), true);
  assert.equal(shelf.shelfCaseTabsIndex('all'), 3);
  assert.equal(shelf.shouldShowShelfCaseHero('g7:all'), false);
  shelf.shelfAppliedSearchKeyword = 'x';
  assert.equal(shelf.shouldShowShelfCaseHero('all'), false);
  assert.equal(shelf.shouldShowShelfCaseTabs('all'), true, 'searching keeps the bar');
  assert.equal(shelf.shelfCaseTabsIndex('all'), 1);
  assert.equal(shelfWith({ allBooks: all.filter(b => b.read === 0) }).shouldShowShelfCaseHero('all'), false);
}
// 停靠：滚到标题下沿停住；滚出列表时量出来是空的，按排在最上面的是第几项判断。
{
  const shelf = shelfWith();
  const page = shelf.shelfCategoryPage('all');
  let rect = { y: 340, height: 48 };
  const jumps = [];
  page.tileScroller = { getItemRect: index => { assert.equal(index, 3); return rect; },
    scrollToIndex: (index, smooth, align, options) => jumps.push([index, smooth, align, options.extraOffset]) };
  const dock = () => { shelf.updateShelfCaseTabsDock('all'); return shelf.shelfCaseTabsDocked; };
  assert.equal(dock(), false);
  rect = { y: 92, height: 48 };
  assert.equal(dock(), true, 'touches the title row (36 + 56)');
  rect = { y: 0, height: 0 }; page.firstItem = 5;
  assert.equal(dock(), true);
  page.firstItem = 0;
  assert.equal(dock(), false, 'below a short window, not scrolled past');
  page.firstItem = 5; dock();
  shelf.selectShelfCaseTab('reading');
  assert.deepEqual(jumps, [[3, false, 'start', -92]], 'a new category starts at its first book, with the bar where it was');
  shelf.updateShelfCaseTabsDock('text');
  assert.equal(shelf.shelfCaseTabsDocked, true, 'other pages do not move the bar');
}
// 书少的分类也滚得到停靠的位置，换过去分类栏不往下掉；书多时只留底栏那点空。
{
  const shelf = shelfWith({ contextViewportHeight: 814, statusBarHeight: 39, bookshelfListBottomInset: () => 84,
    shelfCaseRowDataSource: () => ({ totalCount: () => shelf.rows }) });
  for (const rows of [1, 2, 3]) {
    shelf.rows = rows;
    assert.equal(39 + 48 + rows * 179 + 20 + shelf.shelfCaseBottomInset('all'), 814, `${rows} rows reach the docked place exactly`);
  }
  shelf.rows = 9;
  assert.equal(shelf.shelfCaseBottomInset('all'), 84);
  shelf.selectShelfCaseTab('unread');
  shelf.allBooks = all.filter(b => b.read > 0); shelf.applyShelfScope(); shelf.reloadShelfDataSources();
  assert.equal(39 + 48 + 20 + 180 + 20 + shelf.shelfCaseBottomInset('all'), 814, 'and so does a category without books');
  shelf.bookshelfBookcaseTabs = false; shelf.rows = 1;
  assert.equal(shelf.shelfCaseBottomInset('all'), 84, 'nothing extra without the bar');
}
// 预读的书架先显示时没有标记，之后补读并重算“已读完”；分类的点按范围用内边距撑，responseRegion 不认 calc()。
{
  const at = source.indexOf('private applyShelfSnapshot(');
  assert.match(source.slice(at, source.indexOf('\n  }', at)), /if \(!this\.shelfMarkStatusesLoaded\) this\.onShelfBookMarkRevision\(\);/);
  const bar = source.slice(source.indexOf('  shelfCaseTabsBar('), source.indexOf('  shelfCaseTabsMenu()'));
  assert.doesNotMatch(bar, /responseRegion/);
}
// 大书只是另摆的一份：挪位飞的是架上的书脊，大书不藏；从大书打开的先认大书那枚封面，不走书脊那一套。
{
  const shelf = shelfWith();
  assert.equal(shelf.isShelfCaseHeroScope(shelf.shelfCoverScope('all', true)), true);
  assert.equal(shelf.isShelfCaseHeroScope(shelf.shelfCoverScope('all', false)), false);
  assert.match(source, /const order: boolean\[\] = this\.shelfHeroOpenUrl === book\.bookUrl \? \[true, false\] : \[false, true\];/);
  assert.match(source, /if \(!fromHero\) this\.applyShelfCaseOpeningBounds\(book, opening\);/);
  assert.match(source, /this\.isBookcaseLayout\(\) \? \[false\] : \(preferLatest \? \[true, false\] : \[false, true\]\)/);
  assert.equal(source.split('!this.isShelfCaseHeroScope(idScope)').length - 1, 3, 'book, record sleeve and cover all stay visible');
}
// 升级默认值：已经在用书柜的不显示，之后换成书柜的显示；存过的照存的来，旧版本同步来的不把本机的冲掉。
{
  const store = readEtsModule('utils/BookshelfDisplaySettingsStore.ets');
  const load = store.slice(store.indexOf('static async load('), store.indexOf('static async save('));
  assert.ok(load.indexOf("const headDefault = settings.layoutMode !== 'bookcase';") > load.indexOf('KEY_COMPANION_LAYOUT_MIGRATED'),
    'decided after the layout is final');
  for (const key of ['HERO', 'TABS', 'TABS_BY']) {
    assert.ok(store.split(`KEY_BOOKCASE_${key}`).length - 1 >= 5, `KEY_BOOKCASE_${key} is declared, loaded, saved, published and read back`);
  }
  const Store = vm.runInContext(`(class { ${stripTypeScriptTypes(`class X { ${pick(store, ['fillBookcaseHead'])} }`)
    .replace(/^class X \{/, '').replace(/\}\s*$/, '')} })`, context);
  const fill = (remote, local) => { Store.fillBookcaseHead(remote, local); return [remote.bookcaseHero, remote.bookcaseTabs]; };
  assert.deepEqual(fill({ layoutMode: 'bookcase' }, { layoutMode: 'bookcase', bookcaseHero: true, bookcaseTabs: false }), [true, false]);
  assert.deepEqual(fill({ layoutMode: 'bookcase' }, { layoutMode: 'tile', bookcaseHero: true, bookcaseTabs: true }), [false, false]);
  assert.deepEqual(fill({ layoutMode: 'tile' }, { layoutMode: 'tile', bookcaseHero: true, bookcaseTabs: true }), [true, true]);
  assert.deepEqual(fill({ layoutMode: 'bookcase', bookcaseHero: false, bookcaseTabs: true, bookcaseTabsBy: 'type' },
    { layoutMode: 'bookcase', bookcaseHero: true, bookcaseTabs: false }), [false, true]);
}
console.log('shelf-case-head-check passed');
