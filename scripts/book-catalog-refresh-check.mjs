import assert from 'node:assert/strict';
import vm from 'node:vm';
import { DatabaseSync } from 'node:sqlite';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

// 详情页取到“更新至第4集”而本地目录还是 3 集时，后台要把目录补成 4 集；目录没落后时不多发请求。
// 目录面板、播放页的刷新按钮不管“检查更新”，失败要说明原因、保留旧目录，正在播的那一集不能串。
// 跑真实的 BookCatalogRefresh、ReadBookEngine、BookChapterUpdate 和 AppDatabase 里的两条查询，只替换网络和其余数据库方法。
const BOOK_URL = 'https://video.test/1';
const SOURCE_URL = 'https://source.test';
const appDatabase = readEtsModule('model/data/AppDatabase.ts');
const method = name => {
  const start = appDatabase.indexOf(`  async ${name}(`);
  assert(start >= 0, name);
  return appDatabase.slice(start, appDatabase.indexOf('\n  }\n', start) + 5);
};
const compile = code => stripTypeScriptTypes(code.replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, ''), { mode: 'strip' });

class FakeBook {
  constructor(fields) {
    Object.assign(this, { bookUrl: BOOK_URL, origin: SOURCE_URL, name: '测试剧', tocUrl: `${BOOK_URL}/toc`, canUpdate: true,
      durChapterIndex: 0, durChapterPos: 0, totalChapterNum: 0, lastCheckTime: 0, confirmedChapterUpdateTime: 0,
      latestChapterTitle: '', variable: '' }, fields);
  }
  getVariable() { return ''; }
  putVariable() {}
  replaceVariable(value) { this.variable = value; }
}
const episodes = (count, title = n => `第${n}集`) => Array.from({ length: count }, (_, index) =>
  ({ bookUrl: BOOK_URL, index, url: `${BOOK_URL}/e${index + 1}`, title: title(index + 1), variable: '' }));

function harness({ local, remote, stored }) {
  const sqlite = new DatabaseSync(':memory:');
  sqlite.exec('CREATE TABLE book_chapters (url TEXT, title TEXT, bookUrl TEXT, chapterIndex INTEGER)');
  const insert = chapters => chapters.forEach(c =>
    sqlite.prepare('INSERT INTO book_chapters VALUES (?, ?, ?, ?)').run(c.url, c.title, c.bookUrl, c.index));
  insert(local);
  const state = { remote, stored, now: 1_000_000_000, tocRequests: 0, updates: 0 };
  const rows = () => sqlite.prepare('SELECT * FROM book_chapters ORDER BY chapterIndex').all()
    .map(row => ({ url: row.url, title: row.title, bookUrl: row.bookUrl, index: row.chapterIndex, variable: '' }));
  const context = vm.createContext({
    console: { log() {}, info() {}, warn() {}, error() {} }, setTimeout, clearTimeout, setInterval, clearInterval,
    Date: class extends Date { static now() { return state.now; } },
    HttpClient: class { static CANCELLED_ERROR = 'cancelled'; },
    ComicImageTiming: class {}, ComicImagePipeline: {}, SourceEngineHost: { getError: () => '' }, fs: {},
    AppStorage: { get: () => '/cache' }, ReaderOpenTrace: { mark() {} }, ReaderCacheBudget: { noteTextWrite() {} },
    ReaderActionMarker: { hasLegacy: () => false }, BookTypeSupport: { isAudio: () => false },
    CoverUrlNormalizer: { prefer: (a, b) => a || b }, BookUrlResolver: { getVariableJson: () => '' },
    SearchCoordinator: class { async search() { return []; } getLastFailureReason() { return ''; } },
    BookSourceInteractionPostProcessor: { interactionCacheIdentity: () => '' }
  });
  const queries = vm.runInContext(compile(`class Db { ${method('getLastChapterTitle')} ${method('hasChapterTitled')} }`) + '\nnew Db()', context);
  queries.store = { async querySql(sql, args) {
    const row = sqlite.prepare(sql).get(...args);
    return { goToFirstRow: () => !!row, getString: i => Object.values(row)[i], close() {} };
  } };
  context.appDb = {
    getLastChapterTitle: url => queries.getLastChapterTitle(url),
    hasChapterTitled: (url, title) => queries.hasChapterTitled(url, title),
    async getBook() { return state.stored ? new FakeBook(state.stored) : null; },
    async getBookSource() { return { bookSourceUrl: SOURCE_URL, bookSourceName: 'test' }; },
    async getBookChapters() { return rows(); },
    async getBookChapterCount() { return rows().length; },
    async deleteBookChapters() { sqlite.exec('DELETE FROM book_chapters'); },
    async insertBookChapters(chapters) { insert(chapters); },
    async updateBook(book) { state.updates++; if (state.stored) state.stored = { ...book }; },
    async getBookChapterCacheDateMap() { return new Map(); },
    async recordBookChapterUpdate() {}, async realignCachedChapterContents() {},
    async realignChapterMarks() { return false; }, async deleteBookCachedContent() {}
  };
  for (const file of ['BookChapterUpdate', 'ReaderCacheCoordinator', 'ReaderImageMarker', 'ReaderImageDimensions',
    'ReaderImageReferences', 'ReaderImageCache', 'ReaderImageScheduler', 'ReaderImageResults', 'WebBookService',
    'ReadBookEngine', 'BookCatalogRefresh']) {
    vm.runInContext(compile(readEtsModule(`core/book/${file}.ts`)), context);
  }
  const web = vm.runInContext('WebBookService.prototype', context);
  web.getBookInfo = async (_source, book) => book;
  web.getChapterList = async () => {
    state.tocRequests++;
    if (state.remote instanceof Error) throw state.remote;
    return state.remote;
  };
  const Refresh = vm.runInContext('BookCatalogRefresh', context);
  return { state, rows, Refresh, refresh: () => Refresh.refresh(new FakeBook({})),
    run: async latest => !!await Refresh.refreshIfOutdated(new FakeBook({ latestChapterTitle: latest })) };
}

// 反馈的情形：没加书架（库里没有这本书的记录），本地目录 3 集，详情说更新至第 4 集。
{
  const h = harness({ local: episodes(3), remote: episodes(4), stored: null });
  assert.equal(await h.run('更新至第4集'), true);
  assert.deepEqual(h.rows().map(row => row.title), ['第1集', '第2集', '第3集', '第4集']);
  assert.equal(await h.run('更新至第4集'), false, '补上之后不再请求');
  assert.equal(h.state.tocRequests, 1);
}
// 已加书架：总集数写回书架记录，检查期间存下的观看进度保留。
{
  const h = harness({ local: episodes(3), remote: episodes(4), stored: { totalChapterNum: 3, durChapterIndex: 2, durChapterPos: 88 } });
  assert.equal(await h.run('更新至第4集'), true);
  assert.equal(h.state.stored.totalChapterNum, 4);
  assert.deepEqual([h.state.stored.durChapterIndex, h.state.stored.durChapterPos], [2, 88]);
}
// 目录已经跟上、没有本地目录、详情没给“最新”、关了检查更新：都不请求目录。
for (const [latest, options] of [
  ['更新至第3集', { local: episodes(3), stored: null }],
  ['第2集', { local: episodes(3), stored: null }],
  ['更新至第4集', { local: [], stored: null }],
  ['', { local: episodes(3), stored: null }],
  ['更新至第4集', { local: episodes(3), stored: { canUpdate: false } }],
  ['更新至第4集', { local: episodes(3), stored: { origin: 'https://other.test' } }]
]) {
  const h = harness({ remote: episodes(4), ...options });
  assert.equal(await h.run(latest), false);
  assert.equal(h.state.tocRequests, 0, `${latest || '空'} 不该请求目录`);
}
// 写法本来就对不上（“已完结”）：刷新一次，十分钟内不重复，之后可以再试。
{
  const h = harness({ local: episodes(3), remote: episodes(3), stored: null });
  assert.equal(await h.run('已完结'), false, '目录没变不通知页面');
  await h.run('已完结');
  assert.equal(h.state.tocRequests, 1);
  h.state.now += 10 * 60 * 1000;
  await h.run('已完结');
  assert.equal(h.state.tocRequests, 2);
}
// 目录取失败或取空：旧目录原样留着，下次打开详情继续尝试。
for (const remote of [new Error('timeout'), []]) {
  const h = harness({ local: episodes(3), remote, stored: { totalChapterNum: 3 } });
  assert.equal(await h.run('更新至第4集'), false);
  assert.equal(h.rows().length, 3);
  h.state.remote = episodes(4);
  assert.equal(await h.run('更新至第4集'), true, '失败后可以马上重试');
  assert.equal(h.rows().length, 4);
}
// 标题对照：两边写法不同也认得出，数字不能只对上一半。
{
  const Update = vm.runInNewContext(compile(readEtsModule('core/book/BookChapterUpdate.ts')) + '\nBookChapterUpdate');
  for (const [latest, last] of [['更新至第4集', '第4集'], ['更新至第 4 集', '第4集'], ['第4集', '第4集 大结局'],
    ['更新至4集', '4'], ['第100章 山雨欲来', '第100章 山雨欲来'], ['', '第3集'], ['更新至第4集', '']]) {
    assert.equal(Update.latestDiffers(latest, last), false, `${latest} / ${last}`);
  }
  for (const [latest, last] of [['更新至第4集', '第3集'], ['更新至14集', '4集'], ['第41集', '第4'], ['更新至二十集', '十集'],
    ['番外二', '番外'], ['第101章 风起', '第100章 山雨欲来']]) {
    assert.equal(Update.latestDiffers(latest, last), true, `${latest} / ${last}`);
  }
}
// 点刷新按钮：关了“检查更新”也刷新；同时点两次只请求一次；没变化、取失败各有说法，旧目录都留着。
{
  const h = harness({ local: episodes(3), remote: episodes(4), stored: { canUpdate: false, totalChapterNum: 3 } });
  const [first, second] = await Promise.all([h.refresh(), h.refresh()]);
  assert.equal(first, second);
  assert.equal(h.state.tocRequests, 1);
  assert.deepEqual([first.ok, first.added, first.changed, first.chapters.length], [true, 1, true, 4]);
  assert.equal(h.rows().length, 4);
  const again = await h.refresh();
  assert.deepEqual([again.ok, again.added, again.changed], [true, 0, false]);
  h.state.remote = new Error('连接超时\n堆栈');
  const failed = await h.refresh();
  assert.deepEqual([failed.ok, failed.message, failed.changed, failed.chapters.length], [false, '连接超时', false, 0]);
  h.state.remote = [];
  assert.equal((await h.refresh()).message, '没有取到目录');
  assert.equal(h.rows().length, 4);
}
// 播放页手里的书籍对象换上新的总集数，进度留着；正在播的那一集对到新目录里的位置。
{
  const h = harness({ local: episodes(3), remote: episodes(4), stored: { totalChapterNum: 3 } });
  const live = new FakeBook({ totalChapterNum: 3, durChapterIndex: 2, durChapterPos: 66 });
  h.Refresh.mergeInto(live, await h.refresh());
  assert.deepEqual([live.totalChapterNum, live.latestChapterTitle, live.durChapterIndex, live.durChapterPos], [4, '第4集', 2, 66]);
  const old = episodes(3), at = (list, index) => h.Refresh.positionOf(list, old[index], index);
  assert.equal(at(episodes(4), 2), 2);
  assert.equal(at([{ url: 'x', title: '预告' }, ...old], 2), 3, '前面插了一集');
  assert.equal(at(old.map(c => ({ ...c, url: `${c.url}?t=2` })), 1), 1, '地址换了按标题对');
  assert.equal(at([...old].reverse(), 0), 2, '顺序反过来');
  assert.equal(at([{ url: 'x', title: '甲' }], 2), 0, '找不到也不越界');
  assert.equal(h.Refresh.positionOf(old, undefined, 1), 1);
}
console.log('刷新目录检查通过');
