import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { DatabaseSync } from 'node:sqlite';

const read = file => fs.readFileSync(new URL('../entry/src/main/ets/' + file, import.meta.url), 'utf8');
function method(file, name) {
  const source = read(file);
  const at = source.search(new RegExp(`^  (?:private )?(?:static )?(?:async )?${name}\\(`, 'm'));
  assert(at >= 0, name);
  return source.slice(at, source.indexOf('\n  }', at) + 4);
}
function compile(code, globals = {}) {
  return vm.runInNewContext(stripTypeScriptTypes(code), globals);
}
const clean = file => read(file).replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
const Helper = compile(clean('utils/BookshelfSortHelper.ets') + '\nBookshelfSortHelper');
const Badge = compile(clean('utils/ShelfUpdateBadge.ets') + '\nShelfUpdateBadge');
const State = compile(clean('utils/BookshelfStateStore.ets') + '\nBookshelfStateStore');
const shelfFile = 'components/home/BookshelfPage.ets';
const Shelf = compile(`class Shelf { ${['sortBooks', 'compareTileRootEntry', 'hasShelfBookUpdate', 'shelfUpdateSortTime']
  .map(n => method(shelfFile, n)).join('\n')} }; Shelf`,
  { BookshelfSortHelper: Helper, ShelfUpdateBadge: Badge });
const shelf = new Shelf();
shelf.compareBookName = (a, b) => a.name.localeCompare(b.name);
const shelfBook = (name, fields = {}, vars = {}) => ({
  name, bookUrl: name, isPinned: false, ...fields, getVariable: key => vars[key] ?? '',
});
const badge = { shelfHasUpdate: '1' };
const books = [
  shelfBook('old', { confirmedChapterUpdateTime: 10, latestChapterTime: 999, lastCheckTime: 999 }, badge),
  shelfBook('new', { confirmedChapterUpdateTime: 100, latestChapterTime: 100 }, badge),
  shelfBook('pinned', { confirmedChapterUpdateTime: 1, isPinned: true }),
  shelfBook('readLong', { confirmedChapterUpdateTime: 999 }, { lastReadTime: '50' }),
  shelfBook('readRecently', { latestChapterTime: 9999, lastCheckTime: 9999 }, { lastReadTime: '900' }),
];
assert.equal(State.normalizeSortMode('recentUpdate'), 'recentUpdate');
assert.equal(State.normalizeSortMode('bad'), 'recentRead');
// 带未读更新角标的按查到更新的时间排在前面；读过新章节（没有角标）的回到按最近阅读排的那一段。
assert.deepEqual(Array.from(shelf.sortBooks(books, 'recentUpdate'), b => b.name),
  ['pinned', 'new', 'old', 'readRecently', 'readLong']);
assert.equal(books[0].name, 'old', 'sorting does not mutate the source snapshot');
assert(shelf.compareTileRootEntry({ updateTime: 100, pinned: false }, { updateTime: 10, pinned: false }, 'recentUpdate') < 0);
assert(shelf.compareTileRootEntry({ updateTime: 1, pinned: true }, { updateTime: 100, pinned: false }, 'recentUpdate') < 0);
assert(shelf.compareTileRootEntry({ updateTime: 0, readTime: 90, addTime: 0, pinned: false, name: 'b' },
  { updateTime: 0, readTime: 10, addTime: 0, pinned: false, name: 'a' }, 'recentUpdate') < 0,
  'groups without unread updates fall back to recent read');
assert.equal(Helper.getBookUpdateTime({ confirmedChapterUpdateTime: Infinity, latestChapterTime: 999 }), 0);
const sameBatch = [shelfBook('B', { confirmedChapterUpdateTime: 500 }, { ...badge, lastReadTime: '10' }),
  shelfBook('A', { confirmedChapterUpdateTime: 500 }, { ...badge, lastReadTime: '20' })];
assert.deepEqual(Array.from(shelf.sortBooks(sameBatch, 'recentUpdate'), b => b.name), ['A', 'B']);
assert.deepEqual(Array.from(shelf.sortBooks([...sameBatch].reverse(), 'recentUpdate'), b => b.name), ['A', 'B']);

const Updates = compile(clean('core/book/BookChapterUpdate.ts') + '\nBookChapterUpdate');
const chapter = (n, title = `chapter ${n}`) => ({ url: `chapter/${n}`, title, variable: '' });
const before = [chapter(1), chapter(2)];
assert.equal(Updates.hasNewChapters([], before), false, 'initial catalog is not a new chapter');
assert.equal(Updates.hasNewChapters(before, []), false);
assert.equal(Updates.hasNewChapters(before, [chapter(2)]), false, 'shrunk catalog');
assert.equal(Updates.hasNewChapters(before, [chapter(1), chapter(2, 'corrected title')]), false);
assert.equal(Updates.hasNewChapters(before, [chapter(1), chapter(2), chapter(3)]), true);
assert.equal(Updates.hasNewChapters(before, [chapter(2), chapter(3)]), true, 'rolling catalog');
assert.equal(Updates.hasNewChapters(before, [chapter(11), chapter(12)]), false, 'unrelated replacement catalog');

let confirmedTime = 0, nextChapters = [chapter(1), chapter(2), chapter(3)];
const engineDb = {
  recordBookChapterUpdate: async (url, time) => { confirmedTime = Math.max(confirmedTime, time); },
  updateBook: async () => {}, deleteBookChapters: async () => {}, insertBookChapters: async () => {},
  realignCachedChapterContents: async () => {}, realignChapterMarks: async () => false,
  deleteBookCachedContent: async () => {},
};
const Engine = compile(clean('core/book/ReadBookEngine.ts') + '\nReadBookEngine', {
  WebBookService: class { setSourceInteraction() { return this; } }, BookChapterUpdate: Updates, appDb: engineDb,
  BookUrlResolver: { getVariableJson: value => value }, console: { log() {}, warn() {} },
});
const engine = Engine.createBackgroundWorker();
engine.source = {};
engine.book = { bookUrl: 'book', tocUrl: 'toc', latestChapterTitle: 'chapter 2',
  lastCheckTime: Date.now(), confirmedChapterUpdateTime: 0 };
engine.chapters = before;
engine.chapterUpdateBatchTime = 500;
engine.webBook = { getChapterList: async () => nextChapters };
engine.syncChapterCacheDates = async () => {};
await engine.refreshToc();
assert.equal(confirmedTime, 500, 'batch start, not network completion time');
engine.chapterUpdateBatchTime = 600;
await engine.refreshToc();
assert.equal(confirmedTime, 500, 'unchanged refresh preserves timestamp');
nextChapters = [...nextChapters, chapter(4)];
await engine.refreshToc();
assert.equal(confirmedTime, 600);
engine.chapters = [];
nextChapters = [...nextChapters, chapter(5)];
engine.chapterUpdateBatchTime = 700;
await engine.refreshToc();
assert.equal(confirmedTime, 600, 'missing initial cache is not a confirmed update');
nextChapters = [...nextChapters, chapter(6)];
await engine.refreshToc(0, true);
assert.equal(confirmedTime, 600, 'repairing a broken catalog is not update evidence');
nextChapters = [...nextChapters, { ...chapter(7), variable: 'true' }];
await engine.refreshToc();
assert.equal(confirmedTime, 600, 'temporary fallback catalog is not update evidence');
assert(!method('model/data/AppDatabase.ts', 'updateBook').includes('confirmedChapterUpdateTime'),
  'ordinary stale progress snapshots must not overwrite confirmed update time');
const Db = compile(`class Db { ${method('model/data/AppDatabase.ts', 'recordBookChapterUpdate')} }; Db`);
const dbTime = new Db();
const sqlite = new DatabaseSync(':memory:');
sqlite.exec("CREATE TABLE books (bookUrl TEXT PRIMARY KEY, latestChapterTime INTEGER); INSERT INTO books VALUES ('book', 9999)");
const column = read('model/data/AppDatabase.ts').match(/column: 'confirmedChapterUpdateTime', definition: '([^']+)'/)[1];
assert(Number(read('model/data/AppDatabase.ts').match(/SCHEMA_VERSION = (\d+)/)[1]) > 25,
  'installed databases must run the new column migration');
sqlite.exec(`ALTER TABLE books ADD COLUMN ${column}`);
const storedTime = () => sqlite.prepare("SELECT confirmedChapterUpdateTime AS time FROM books WHERE bookUrl = 'book'").get().time;
assert.equal(storedTime(), 0, 'migration must not mistake legacy import time for an update');
dbTime.store = { executeSql: async (sql, args) => { sqlite.prepare(sql).run(...args); } };
await dbTime.recordBookChapterUpdate('book', 800);
await dbTime.recordBookChapterUpdate('book', 600);
assert.equal(storedTime(), 800);
await dbTime.recordBookChapterUpdate('book', 900);
assert.equal(storedTime(), 900);
await dbTime.recordBookChapterUpdate('book', Infinity);
assert.equal(storedTime(), 900);
sqlite.close();

const Backup = compile(`class AppDataBackupService { ${method('utils/AppDataBackupService.ets', 'hydrateBook')} }; AppDataBackupService`,
  { Book: class { replaceVariable(value) { this.variable = value; } },
    ReaderReplaceBookState: { withLegacyState: config => config } });
Backup.replaceRoot = value => value;
assert.equal(Backup.hydrateBook({ confirmedChapterUpdateTime: 123 }, '', '').confirmedChapterUpdateTime, 123);
assert.equal(Backup.hydrateBook({ latestChapterTime: 999 }, '', '').confirmedChapterUpdateTime, 0);
const Sync = compile(`class CloudSyncCoordinator { ${method('account/CloudSyncCoordinator.ets', 'restoreBook')} }; CloudSyncCoordinator`,
  { Book: class {}, BookIdentity: { keyOfBook: () => 'book' },
    ReaderReplaceBookState: { withLegacyState: config => config },
    BookTypeSupport: { CATEGORY_VIDEO: 'video', isVideo: () => false } });
let restored = { confirmedChapterUpdateTime: 500, bookUrl: 'book' };
const syncDb = { getBook: async () => restored, restoreBook: async book => { restored = book; } };
await Sync.restoreBook(syncDb, { bookUrl: 'book', origin: 'source' });
assert.equal(restored.confirmedChapterUpdateTime, 500, 'old clients cannot clear new update evidence');
await Sync.restoreBook(syncDb, { bookUrl: 'book', origin: 'source', confirmedChapterUpdateTime: 700 });
assert.equal(restored.confirmedChapterUpdateTime, 700);
await Sync.restoreBook(syncDb, { bookUrl: 'book', origin: 'source', confirmedChapterUpdateTime: 600 });
assert.equal(restored.confirmedChapterUpdateTime, 700, 'late sync cannot roll back update time');

const Explore = compile(`class Explore { ${method('components/home/ExplorePage.ets', 'openExploreSourcePicker')} }; Explore`);
const explore = new Explore();
Object.assign(explore, { sourceOptions: [{ sourceUrl: 'a', sourceGroup: '漫画' }, { sourceUrl: 'b', sourceGroup: '' }],
  exploreSourceGroupLabel: group => group.trim() || '未分组', refreshExploreSourceDataSource() {},
  syncExploreSourceGroupsFromDb() {} });
for (const [url, group] of [['a', '漫画'], ['b', '未分组'], ['removed', '__all__']]) {
  explore.selectedSourceUrl = url; explore.activeExploreSourceGroup = '旧分组';
  explore.exploreSourceFilterInput = '旧搜索'; explore.openExploreSourcePicker();
  assert.equal(explore.activeExploreSourceGroup, group); assert.equal(explore.exploreSourceFilterInput, '');
  assert.equal(explore.showExploreSourcePicker, true);
}

let playingBook = 'trial', deleted = 0, released = null;
const deferred = [];
const floating = {
  isPlayingBook: url => !!url && url === playingBook,
  setReleaseListener: listener => { released = listener; },
};
const db = { initWithContext: async () => {}, getBook: async () => ({ pendingAddToShelf: true }),
  deleteBook: async () => { deleted++; } };
const cleanupGlobals = { AppDatabase: { getInstance: () => db }, ReaderTtsFloatingSession: floating, console,
  SearchExplorePendingBook: { isPendingAddToShelf: b => !!b?.pendingAddToShelf }, AppStorage: { setOrCreate() {} },
  setTimeout: fn => { deferred.push(fn); } };
const Cleanup = compile(clean('utils/PendingTrialBookCleanup.ets') + '\nPendingTrialBookCleanup', cleanupGlobals);
const Detail = compile(`class Detail { ${method('pages/SearchBookDetail.ets', 'removePendingReadBook')} }; Detail`, {
  AppDatabase: { getInstance: () => db }, getContext: () => ({}), console,
  AppStorage: { setOrCreate() {} }, ReaderTtsFloatingSession: floating, PendingTrialBookCleanup: Cleanup,
  SearchExplorePendingBook: { isPendingAddToShelf: b => b?.pendingAddToShelf },
});
const flush = async () => { while (deferred.length) deferred.shift()(); for (let i = 0; i < 8; i++) await Promise.resolve(); };
const detail = new Detail(); detail.pendingAddToShelfBookUrl = 'trial';
await detail.removePendingReadBook();
assert.equal(deleted, 0, 'declining a trial that is still playing keeps playback and its hidden record');
assert.equal(detail.pendingAddToShelfBookUrl, '');
released('trial'); await flush();
assert.equal(deleted, 0, 'a session cleared and republished for the same book is not treated as stopped');
playingBook = 'another'; released('trial'); await flush();
assert.equal(deleted, 1, 'the declined trial is deleted once its playback ends');
released('trial'); await flush(); assert.equal(deleted, 1, 'deferred deletion runs once');
detail.pendingAddToShelfBookUrl = 'trial'; await detail.removePendingReadBook();
assert.equal(deleted, 2, 'a trial that is not playing is deleted right away');
db.getBook = async () => ({ pendingAddToShelf: false });
detail.pendingAddToShelfBookUrl = 'trial'; await detail.removePendingReadBook();
assert.equal(deleted, 2, 'a concurrently added shelf book is retained');
playingBook = 'trial'; db.getBook = async () => ({ pendingAddToShelf: true });
detail.pendingAddToShelfBookUrl = 'trial'; await detail.removePendingReadBook();
Cleanup.cancel('trial'); playingBook = ''; released('trial'); await flush();
assert.equal(deleted, 2, 'reopening the trial from its detail page hands deletion back to the detail page');

// 书架检查更新：没取到目录、书源不存在都算失败（标出原因），不能当成“检查过、没有新章节”写回检查时间。
const ShelfToc = compile(`class ShelfToc { ${method(shelfFile, 'refreshShelfBookToc')} }; ShelfToc`,
  { BookshelfSortHelper: Helper, ShelfUpdateBadge: Badge, SHELF_REFRESH_ERROR_VARIABLE: 'err' });
const shelfToc = new ShelfToc(); shelfToc.hasShelfBookUpdate = () => false;
let shelfTocWrites = 0;
const shelfTocDb = { getBook: async () => shelfBook('serial'), updateBook: async () => { shelfTocWrites++; } };
const tocEngine = (source, chapters, error) => ({ source, chapters, lastTocRefreshError: '',
  openBook: async () => {}, refreshToc: async function () { this.lastTocRefreshError = error; } });
await assert.rejects(shelfToc.refreshShelfBookToc(tocEngine(null, [chapter(1)], ''), shelfTocDb, shelfBook('serial'), 0),
  /书源不存在/);
await assert.rejects(shelfToc.refreshShelfBookToc(tocEngine({}, [chapter(1)], '目录请求失败：HTTP 503'), shelfTocDb,
  shelfBook('serial'), 0), /HTTP 503/);
await assert.rejects(shelfToc.refreshShelfBookToc(tocEngine({}, [], ''), shelfTocDb, shelfBook('serial'), 0), /没有取到目录/);
assert.equal(shelfTocWrites, 0, 'a failed catalog check does not record a successful check');

// 书架检查用的后台引擎要求目录分页取全：某页失败就抛错，不返回半截目录去覆盖库里的完整目录。
const webBookSource = read('core/book/WebBookService.ts');
assert.match(read('core/book/ReadBookEngine.ts'),
  /static createShelfRefreshWorker\(\)[^}]*new WebBookService\(null, false, true\)/);
assert.match(read(shelfFile), /let engine = ReadBookEngine\.createShelfRefreshWorker\(\);/);
assert.equal((webBookSource.match(/this\.rejectIncompleteCatalog\(/g) || []).length, 4,
  'every page failure / verification stop in getChapterList rejects an incomplete catalog');

// 搜索页留着的可搜书源：书源在别处启停、导入、改规则或登录之后要重读；没变过就不读库，同时来的几处只读一次。
{
  const searchFile = 'components/home/SearchPage.ets';
  let stored = ['a', 'b'];
  let revision = 1;
  let reads = 0;
  let pause = null;
  const database = { bookSourceRevision: () => revision, getInstance: () => ({
    getEnabledBookSourcesForSearch: async () => {
      reads++;
      const rows = stored.map(url => ({ bookSourceUrl: url, bookSourceName: url, searchUrl: '/s', searchRule: { bookList: '.i' } }));
      if (pause) await pause;
      return rows;
    } }) };
  const Page = compile(`class Page { ${['refreshSearchableSources', 'syncSearchableSources', 'loadSearchableSources']
    .map(n => method(searchFile, n)).join('\n')} }; Page`,
  { AppDatabase: database, BookSourceGroupStore: { loadOrder: async () => {} }, getContext: () => null, console });
  const page = Object.assign(new Page(), { isActive: true, searchableSources: [], searchableSourcesRevision: -1,
    searchableSourcesTask: null, searchSourceGroupOrder: [], synced: 0, rebuildSearchSourceIndex() {},
    migrateLegacySearchSourceSelection() {}, pruneSearchSourceSelection() {}, syncCurrentScopeWithExplore() { this.synced++; } });
  const urls = () => Array.from(page.searchableSources, source => source.bookSourceUrl).join();
  await page.refreshSearchableSources();
  await page.refreshSearchableSources();
  await page.syncSearchableSources();
  assert.deepEqual([urls(), reads, page.synced], ['a,b', 1, 0], '没变过就不读库');
  stored = ['b', 'c'];
  revision++;
  await Promise.all([page.syncSearchableSources(), page.refreshSearchableSources()]);
  assert.deepEqual([urls(), reads, page.synced], ['b,c', 2, 1], '停用的去掉、新导入的加上，当前书源跟着对一次');
  // 读到一半又变了：这次读到的算旧的，下次用之前再读。
  let release;
  pause = new Promise(resolve => { release = resolve; });
  revision++;
  const reading = page.refreshSearchableSources();
  await new Promise(resolve => setImmediate(resolve));
  stored = ['c'];
  revision++;
  release();
  pause = null;
  await reading;
  assert.equal(urls(), 'b,c');
  await page.refreshSearchableSources();
  assert.deepEqual([urls(), reads], ['c', 4]);

  // 搜索前、搜索页露出来、点开范围菜单都要过一遍；能影响搜索的写入都算变过，校验状态不算。
  const search = read(searchFile);
  assert.equal((search.match(/await this\.refreshSearchableSources\(\);/g) || []).length, 3);
  assert.equal((search.match(/ this\.syncSearchableSources\(\);/g) || []).length, 2);
  const db = 'model/data/AppDatabase.ts';
  for (const name of ['insertBookSource', 'updateBookSource', 'deleteBookSource', 'deleteBookSourceForSync', 'updateBookSourceListFields',
    'updateBookSourceOrders', 'updateBookSourceGroupMembership', 'updateBookSourceVariable', 'updateBookSourceLoginRuntime']) {
    assert.match(method(db, name), /this\.markBookSourcesChanged\(\)|AppDatabase\.sourceRevision\+\+/, name);
  }
  assert.doesNotMatch(method(db, 'updateBookSourceValidationStatuses'), /markBookSourcesChanged|sourceRevision/);
  // 书源管理里启停之后，发现页也要重新加载。
  for (const name of ['toggleSourceEnabled', 'batchSetEnabled', 'batchSetExploreEnabled']) {
    assert.match(method('pages/BookSource.ets', name), /ExploreResultCache\.invalidateSources\(/, name);
  }
}
console.log('PASS: recent-update ordering and persistence, current discovery group, declined trials keep playing and are removed after playback, shelf catalog checks fail instead of keeping a partial or missing catalog');
