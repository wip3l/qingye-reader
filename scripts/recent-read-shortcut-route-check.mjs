// Run: node scripts/recent-read-shortcut-route-check.mjs
// 点桌面卡片打开书：在后台就跳转、按类型直达、不叠加应用内转场；最上层是哪一页都要当场处理。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(
  source.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export (default )?/gm, ''), { mode: 'strip' });
const settle = () => new Promise(resolve => setTimeout(resolve, 12));
const SOURCE = ['core/reader/ReaderOpenSnapshotStore.ets', 'utils/ReaderProgressCheckpoint.ets', 'utils/RecentReadShortcut.ets']
  .map(file => compile(readEtsModule(file))).join('\n') +
  '\nglobalThis.api = RecentReadShortcut; globalThis.checkpoint = ReaderProgressCheckpoint; globalThis.shots = ReaderOpenSnapshotStore;';
const PAGE_KEY = 'shelfOpeningPageSnapshot';
const BOOKS = {
  text: { kind: 'text', durChapterIndex: 3 }, audio: { kind: 'audio' }, video: { kind: 'video' },
  pdf: { kind: 'pdf', durChapterIndex: 0 }, epub: { kind: 'epub', durChapterIndex: 5 }
};

/** 一个装着页面栈的应用。hidden：在后台；visible 的首页像正式代码一样监听 launchShortcutNonce。 */
function app(pages, { hidden = true, loaded = true, onPush = null, onReplace = null } = {}) {
  const storage = new Map([['appLifecycleForegroundRevision', hidden ? 1000 : Date.now() - 60000],
    ['appLifecycleBackgroundRevision', hidden ? 2000 : 500]]);
  const stack = pages.map(page => (typeof page === 'string' ? { url: page, params: {} } : page));
  const calls = [];
  const state = index => ({ index: index + 1, name: stack[index].url.split('/')[1], path: 'pages/', params: stack[index].params });
  const router = {
    getState: () => state(stack.length - 1),
    getStateByUrl: url => stack.map((_, i) => i).filter(i => stack[i].url === url).map(state),
    pushUrl: async target => { cover.log.push('push'); calls.push(['push', target.url]); await onPush?.(); stack.push(target); },
    replaceUrl: async target => { calls.push(['replace', target.url]); await onReplace?.(); stack[stack.length - 1] = target; },
    back: index => { calls.push(['back', index]); stack.length = index; }
  };
  const covered = [];
  /** 盖图的经过：盖上、换图、画完一帧、撤掉，与跳转记在同一条时间线上。 */
  const cover = { shown: null, log: [] };
  let home = null;
  const ctx = vm.createContext({
    console: { warn() {}, error() {} }, router,
    AppStorage: {
      get: key => storage.get(key),
      setOrCreate: (key, value) => { storage.set(key, value); if (key === 'launchShortcutNonce') home?.(); }
    },
    AppDatabase: { getInstance: () => ({ initWithContext: async () => {}, getBook: async url => BOOKS[url] || null }) },
    BookTypeSupport: { isAudio: book => book.kind === 'audio', isVideo: book => book.kind === 'video' },
    LocalBookService: {
      isPdfBook: book => book.kind === 'pdf', canUseEpubOriginalLayout: book => book.kind === 'epub',
      usesEpubOriginalLayout: book => book.kind === 'epub' && (storage.get('readerEpubFileLayout') ?? true)
    },
    ReaderSettingsStore: { KEY_EPUB_FILE_LAYOUT: 'readerEpubFileLayout', load: async () => ({ epubFileLayout: false }) },
    ShelfCoverDecode: { setCovered: value => covered.push(value) }, setTimeout, clearTimeout,
    SHELF_OPENING_PAGE_SNAPSHOT_KEY: PAGE_KEY,
    ThemeRuntime: { pageColor: dark => (dark ? 'dark-page' : 'light-page') },
    ReaderEyeCare: { SNAPSHOT_MISMATCH: -1, snapshotTint: identity => (identity.endsWith('|eye40') ? -1 : 0) },
    CardOpenCover: {
      show: (_ui, pixelMap, color) => { cover.shown = { pixelMap, color }; cover.log.push('show'); return true; },
      hasImage: () => !!cover.shown?.pixelMap,
      update: (pixelMap, color) => { cover.shown = { pixelMap, color }; cover.log.push('update'); },
      painted: async () => { await new Promise(resolve => setTimeout(resolve, 1)); cover.log.push('painted'); },
      leave: async () => { cover.log.push('leave'); }, hide: () => { cover.log.push('hide'); }
    }
  });
  vm.runInContext(SOURCE, ctx);
  ctx.api.install({}, () => ({
    getWindowProperties: () => ({ windowRect: { width: 1140, height: 2442 } }),
    getUIContext: () => { if (!loaded) throw new Error('1300002'); return { getRouter: () => router }; }
  }));
  /** 上次关书时留在内存里的那一页。 */
  const keepPage = (bookUrl, chapterIndex, changes = {}) => {
    const pixelMap = { release: async () => {} };
    ctx.shots.metas.set(bookUrl, { bookUrl, chapterIndex, identity: 'page|eye-off', widthPx: 1140, heightPx: 2442,
      dark: false, themeRevision: 0, ...changes });
    ctx.shots.decoded.set(bookUrl, pixelMap);
    return pixelMap;
  };
  if (!hidden && stack[stack.length - 1]?.url === 'pages/Index') home = () => { ctx.api.openPending(); };
  return { api: ctx.api, checkpoint: ctx.checkpoint, storage, stack, calls, covered, cover, keepPage, top: () => stack[stack.length - 1] };
}

// 书架停在后台：不等首页露出来，直接进对应页面，不经阅读页中转，进场不播转场。
for (const [book, page] of [['audio', 'AudioBook'], ['video', 'VideoPlayer'], ['pdf', 'PdfReadBook'], ['text', 'ReadBook']]) {
  const phone = app(['pages/Index']);
  phone.api.requestBook(book);
  await settle();
  assert.deepEqual(phone.calls, [['push', `pages/${page}`]], book);
  assert.equal(phone.top().params.shortcutDirect, 'true');
  assert.equal(phone.top().params.shortcutReplace, 'false');
  assert.equal(phone.api.isPending(), false);
  assert.equal(phone.api.isHomeCovered(), true, '首页的退出转场也不播');
  assert.deepEqual(phone.covered, [true]);
  assert.equal(phone.api.takeHomeCovered(), true, '返回首页时按从子页面返回处理');
  assert.equal(phone.api.takeHomeCovered(), false);
}
// 查不到的书仍交给阅读页；阅读设置没载入时先读出来，关了“文件排版”的 EPUB 进普通阅读页。
for (const [book, checked] of [['missing', 'false'], ['epub', 'true']]) {
  const phone = app(['pages/Index']);
  phone.api.requestBook(book);
  await settle();
  assert.deepEqual(phone.calls, [['push', 'pages/ReadBook']], book);
  assert.equal(phone.top().params.formatChecked, checked);
}

// 第一帧就盖上上次那一页（在收到点击的同一段同步代码里），这一帧画完才建页，图接着交给阅读页。
{
  const phone = app(['pages/Index']);
  const page = phone.keepPage('text', 3);
  phone.api.requestBook('text');
  assert.equal(phone.cover.shown.pixelMap, page, '同步盖上');
  await settle();
  assert.deepEqual(phone.cover.log, ['show', 'painted', 'push', 'leave']);
  assert.equal(phone.storage.get(PAGE_KEY), page);
  assert.equal(phone.storage.get(`${PAGE_KEY}Meta`), 'text\npage|eye-off');
}
// 对不上的图不盖：深浅色、窗口尺寸、护眼滤层变了，或没有图时盖页面底色。
for (const changes of [{ dark: true }, { heightPx: 1200 }, { themeRevision: 9 }, { identity: 'page|eye40' }, null]) {
  const phone = app(['pages/Index']);
  if (changes) phone.keepPage('text', 3, changes);
  phone.api.requestBook('text');
  assert.equal(phone.cover.shown.pixelMap, null);
  assert.equal(phone.cover.shown.color, 'light-page');
  await settle();
  assert.equal(phone.storage.get(PAGE_KEY), null);
  assert.equal(phone.top().url, 'pages/ReadBook');
}
// 别的设备把进度改到另一章：查到后撤下旧图；跨设备接续的一开始就不用。
{
  const phone = app(['pages/Index']);
  phone.keepPage('text', 2);
  phone.api.requestBook('text');
  await settle();
  assert.equal(phone.cover.shown.pixelMap, null);
  assert.equal(phone.storage.get(PAGE_KEY), null);
  const resumed = app(['pages/Index']);
  resumed.keepPage('text', 3);
  resumed.api.requestBook('text', true);
  assert.equal(resumed.cover.shown.pixelMap, null);
}
// 视频是黑底：第一次查到后换上，之后第一帧就是。
{
  const phone = app(['pages/Index']);
  phone.api.requestBook('video');
  assert.equal(phone.cover.shown.color, 'light-page');
  await settle();
  assert.equal(phone.cover.shown.color, '#000000');
  phone.stack.length = 1;
  phone.api.requestBook('video');
  assert.equal(phone.cover.shown.color, '#000000');
  await settle();
}

// 盖上的同一段同步代码里就交给渲染服务：窗口一显示，框架会把应用当时的画面当第一帧交出去，晚了露出来的就是书架。
{
  const source = readEtsModule('components/CardOpenCover.ets');
  const run = (failCommit) => {
    const log = [];
    const ctx = vm.createContext({
      console: { warn() {} }, setTimeout, clearTimeout, hilog: { info() {} }, wrapBuilder: () => null, cardOpenCoverBuilder: null,
      CardOpenCoverView: class {}, ComponentContent: class { update() {} dispose() { log.push('dispose'); } },
      ReaderRenderFrame: { wait: () => new Promise(resolve => setTimeout(() => { log.push('frame'); resolve(); }, 15)) }
    });
    vm.runInContext(compile(source.slice(source.indexOf('export class CardOpenCover '))) + '\nglobalThis.api = CardOpenCover;', ctx);
    const overlay = { addComponentContent: () => log.push('add'), removeComponentContent: () => log.push('remove') };
    const ui = { getOverlayManager: () => overlay, animateToImmediately: () => {
      log.push('commit');
      if (failCommit) throw new Error('100001');
    } };
    return { log, api: ctx.api, ui };
  };
  const card = run(false);
  assert.equal(card.api.show(card.ui, null, ''), true);
  assert.deepEqual(card.log, ['add', 'commit']);
  await card.api.painted();
  await card.api.leave();
  assert.deepEqual(card.log, ['add', 'commit', 'frame', 'frame', 'frame', 'remove', 'dispose']);
  // 提前交出失败时照样盖着，随下一帧画出来。
  const late = run(true);
  assert.equal(late.api.show(late.ui, null, ''), true);
  late.api.hide();
  assert.deepEqual(late.log, ['add', 'commit', 'remove', 'dispose']);
}

// 应用在前台时由首页自己接，只开一次，照常播应用内转场。
{
  const phone = app(['pages/Index'], { hidden: false });
  phone.api.requestBook('audio');
  await settle();
  assert.deepEqual(phone.calls, [['push', 'pages/AudioBook']]);
  assert.equal(phone.top().params.shortcutDirect, 'false');
  assert.equal(phone.api.isHomeCovered(), false);
  assert.equal(phone.cover.shown, null, '不盖');
}

// 窗口在压入目标页的途中露出来：首页这次露面不算返回，标记要留到真正返回。
{
  let phone;
  phone = app(['pages/Index'], { onPush: () => assert.equal(phone.api.takeHomeCovered(), false) });
  phone.api.requestBook('audio');
  await settle();
  assert.equal(phone.api.takeHomeCovered(), true);
}
// 跳转失败不留标记。
{
  const phone = app(['pages/Index'], { onPush: () => { throw new Error('200002'); } });
  phone.api.requestBook('audio');
  await settle();
  assert.equal(phone.api.isHomeCovered(), false);
  assert.deepEqual(phone.covered, [true, false]);
  assert.equal(phone.cover.log.at(-1), 'hide');
}

// 停在设置页：当场打开，不留到回首页时才突然打开。
{
  const phone = app(['pages/Index', 'pages/Settings']);
  phone.api.requestBook('text');
  await settle();
  assert.deepEqual(phone.calls, [['push', 'pages/ReadBook']]);
  assert.equal(phone.api.isPending(), false);
  assert.equal(phone.api.isHomeCovered(), false, '盖住的不是首页');
}
// 设置页下面压着阅读页：退回阅读页由它接手，不叠第二个。
{
  const phone = app(['pages/Index', 'pages/ReadBook', 'pages/Settings']);
  phone.api.requestBook('text');
  await settle();
  assert.deepEqual(phone.calls, [['back', 2]]);
  assert.equal(phone.api.isPending(), true);
}
// 最上层就是开着书的页面、启动页，或冷启动还没有页面：这里不插手。
for (const [pages, options] of [[['pages/Index', 'pages/AudioBook'], {}], [['pages/Startup'], {}], [[], { loaded: false }]]) {
  const phone = app(pages, options);
  phone.api.requestBook('audio');
  await settle();
  assert.deepEqual(phone.calls, []);
  assert.equal(phone.api.isPending(), true);
}
// 书架卡片点空白：首页在最上层就切到书架页签；开着书、停在别的页面或还没有页面时什么都不动。
{
  const phone = app(['pages/Index']);
  for (const nonce of [1, 2]) {
    phone.storage.delete('homeTabRequestIndex');
    phone.api.requestShelf();
    assert.deepEqual([phone.storage.get('homeTabRequestIndex'), phone.storage.get('homeTabRequestNonce')], [0, nonce]);
  }
  assert.equal(phone.api.isPending(), false);
  for (const [pages, options] of [[['pages/Index', 'pages/ReadBook'], {}], [['pages/Index', 'pages/Settings'], {}],
    [['pages/Startup'], {}], [[], { loaded: false }]]) {
    const other = app(pages, options);
    other.api.requestShelf();
    assert.equal(other.storage.has('homeTabRequestNonce'), false);
    assert.deepEqual([other.calls, other.stack.length], [[], pages.length]);
  }
}
// 启动页打开：替换掉启动页，关书时回首页。
{
  const phone = app(['pages/Startup']);
  phone.api.requestBook('audio');
  assert.equal(await phone.api.openPending(true), true);
  assert.deepEqual(phone.calls, [['replace', 'pages/AudioBook']]);
  assert.equal(phone.top().params.shortcutReplace, 'true');
  assert.equal(phone.cover.shown, null);
}

// 正开着这本书：留在原处；跨设备接续改过进度的要重新载入。
{
  const phone = app(['pages/Index', 'pages/ReadBook']);
  phone.api.requestBook('text');
  assert.equal(phone.api.takeIfOpen(['other', '']), false);
  assert.equal(phone.api.takeIfOpen(['text']), true);
  assert.equal(phone.api.isPending(), false);
  phone.api.requestBook('text', true);
  assert.equal(phone.api.takeIfOpen(['text']), false);
  phone.api.requestBook('text');
  assert.equal(phone.api.takeIfOpen(['text']), true, '上次的重新载入不带到下一次');
}

// 这本有声书正在后台播：首页在最上层就打开它的听书面板；最上层是别的页面时照常打开听书页。
for (const [pages, expected] of [[['pages/Index'], []], [['pages/Index', 'pages/Settings'], [['push', 'pages/AudioBook']]]]) {
  const phone = app(pages);
  phone.storage.set('globalTtsActive', true).set('globalTtsMode', 'audio').set('globalTtsBookUrl', 'audio');
  phone.api.requestBook('audio');
  await settle();
  assert.deepEqual(phone.calls, expected);
  assert.equal(phone.storage.get('globalTtsPanelAtOnce') === true, expected.length === 0);
  assert.equal((phone.storage.get('globalTtsPanelRequest') || 0) > 0, expected.length === 0);
}

// 听书页：同一本留在原处；别的书先存进度、交接播放再换；没换成要能再关页。
{
  const source = readEtsModule('pages/AudioBook.ets');
  const start = source.indexOf('  async openPendingShortcut()');
  const body = source.slice(start, source.indexOf('\n  }\n', start) + 4);
  const run = async (sameBook, opens) => {
    const log = [];
    const ctx = vm.createContext({ console: { error() {} }, RecentReadShortcut: {
      isPending: () => true, takeIfOpen: () => sameBook, openPending: async replace => { log.push(`open:${replace}`); return opens; }
    } });
    const page = vm.runInContext(stripTypeScriptTypes(`(new class { pageVisible = true; closing = false; bookUrl = 'a'; book = null;\n${body}\n})`), ctx);
    page.leavePlayback = async () => { log.push('leave'); };
    await page.openPendingShortcut();
    return [log, page.closing];
  };
  assert.deepEqual(await run(true, true), [[], false]);
  assert.deepEqual(await run(false, true), [['leave', 'open:true'], true]);
  assert.deepEqual(await run(false, false), [['leave', 'open:true'], false]);
}

// 从卡片打开的书关掉时也要存下当前页，否则常用卡片的人永远没有图可盖。
for (const [page, name] of [['ReadBook', 'exitReaderPage'], ['PdfReadBook', 'close'], ['EpubOriginalReadBook', 'close']]) {
  const source = readEtsModule(`pages/${page}.ets`);
  const start = source.search(new RegExp(`\\n  (private )?async ${name}\\(\\)`));
  const branch = source.slice(source.indexOf(page === 'ReadBook' ? 'if (this.openedFromShortcut)' : 'if (this.shortcutReplace)', start));
  const leave = branch.indexOf('HomeRoute.replaceWithHome');
  for (const step of ['this.captureReaderOpenSnapshot()', 'this.storeReaderOpenSnapshot(', 'await ReaderOpenSnapshotStore.waitCapture(']) {
    const at = branch.indexOf(step);
    assert.ok(at >= 0 && at < leave, `${page} 离开前要 ${step}`);
  }
}

// 从阅读页进书籍详情再开书：页面栈里始终只有一个阅读页。
{
  const READERS = ['pages/ReadBook', 'pages/PdfReadBook', 'pages/EpubOriginalReadBook'];
  const readers = phone => phone.stack.filter(page => READERS.includes(page.url)).length;
  const urls = phone => phone.stack.map(page => page.url.split('/')[1]);
  /** 阅读页开着 bookUrl；露出来时与正式代码一样先看是不是同一本，不是就接手。 */
  const reading = (pages, bookUrl, options = {}) => {
    const phone = app(pages, { hidden: false, ...options });
    phone.saves = [];
    phone.checkpoint.attach('page', async () => { phone.saves.push(phone.checkpoint.canWrite('page')); }, () => bookUrl);
    phone.show = async () => {
      if (phone.api.takeIfOpen([bookUrl, ''])) return 'stay';
      await phone.checkpoint.request('show');
      return await phone.api.openPending(true) ? 'replaced' : 'failed';
    };
    return phone;
  };

  // 下面没有阅读页：照常往上开，不多查书库、不盖。
  const plain = app(['pages/Index', 'pages/SearchBookDetail'], { hidden: false });
  await plain.api.openFromPage('text', false, { bookUrl: 'text' });
  assert.deepEqual(plain.calls, [['push', 'pages/ReadBook']]);
  assert.deepEqual({ ...plain.top().params }, { bookUrl: 'text' });
  assert.equal(plain.api.isPending(), false);
  assert.ok(!plain.cover.log.includes('show'));

  // 阅读页 → 书籍详情 → 别的书：退回去，旧页存好自己的进度后换掉，按类型直达；关书回到旧页原来的下一层。
  for (const [book, page] of [['text', 'ReadBook'], ['pdf', 'PdfReadBook'], ['epub', 'EpubOriginalReadBook']]) {
    const phone = reading(['pages/Index', 'pages/SearchBookDetail', 'pages/ReadBook', 'pages/SearchBookDetail'], 'old');
    phone.storage.set('readerEpubFileLayout', true);
    await phone.api.openFromPage(book);
    assert.deepEqual(phone.calls, [['back', 3]]);
    assert.equal(phone.cover.shown.pixelMap, null, '不露出原来那本');
    assert.equal(await phone.show(), 'replaced');
    assert.deepEqual(urls(phone), ['Index', 'SearchBookDetail', page]);
    assert.deepEqual(phone.saves, [true], '换成别的书时旧页照常存进度');
    assert.deepEqual([phone.top().params.shortcutEntry, phone.top().params.shortcutReplace], ['false', 'false']);
    assert.equal(phone.cover.log.at(-1), 'leave');
    assert.equal(phone.api.isPending(), false);
  }
  // 旧页是冷启动直接进的（下面没有首页）：换上去的关书时仍回首页。
  {
    const phone = reading([{ url: 'pages/ReadBook', params: { shortcutEntry: 'true', shortcutReplace: 'true' } },
      'pages/SearchBookDetail'], 'old');
    await phone.api.openFromPage('text');
    await phone.show();
    assert.deepEqual([urls(phone).join(), phone.top().params.shortcutEntry, phone.top().params.shortcutReplace],
      ['ReadBook', 'true', 'true']);
  }
  // 就是正开着的这本、进度没动：回去接着看，什么都不换也不盖。
  {
    const phone = reading(['pages/Index', 'pages/ReadBook', 'pages/SearchBookDetail'], 'text');
    await phone.api.openFromPage('text');
    assert.deepEqual(phone.calls, [['back', 2]]);
    assert.equal(await phone.show(), 'stay');
    assert.deepEqual([urls(phone).join(), phone.api.isPending(), phone.cover.shown], ['Index,ReadBook', false, null]);
  }
  // 从详情页目录点了这本书的另一章：重新载入，旧页不能把旧位置写回去；没换成再还给它。
  for (const fails of [false, true]) {
    const phone = reading(['pages/Index', 'pages/ReadBook', 'pages/SearchBookDetail'], 'text',
      { onReplace: () => { if (fails) throw new Error('100001'); } });
    assert.equal(phone.checkpoint.handOverBook('other'), null);
    assert.equal(phone.checkpoint.canWrite('page'), true);
    const restore = phone.checkpoint.handOverBook('text');
    assert.equal(phone.checkpoint.canWrite('page'), false);
    await phone.api.openFromPage('text', true, null, restore);
    assert.equal(await phone.show(), fails ? 'failed' : 'replaced');
    assert.deepEqual([phone.saves, urls(phone).join(), readers(phone)], [[], 'Index,ReadBook', 1]);
    assert.equal(phone.checkpoint.canWrite('page'), fails);
    assert.equal(phone.cover.log.at(-1), fails ? 'hide' : 'leave');
  }
  // 试读的书：旧页先换成详情页，再由它开书，读完回来还能问加不加入书架。
  {
    const phone = reading(['pages/Index', 'pages/ReadBook', 'pages/SearchBookDetail'], 'old');
    await phone.api.openFromPage('text', false, { bookUrl: 'text', autoStartRead: 'true' });
    assert.equal(await phone.show(), 'replaced');
    assert.deepEqual([urls(phone).join(), phone.top().params.autoStartRead], ['Index,SearchBookDetail', 'true']);
    assert.ok(!phone.cover.log.includes('leave'), '书打开之前一直盖着');
    await phone.api.openFromPage('text', false, { bookUrl: 'text', autoStartRead: 'true' });
    assert.deepEqual([urls(phone).join(), phone.cover.log.at(-1)], ['Index,SearchBookDetail,ReadBook', 'leave']);
  }
  // 听书、视频不占用阅读引擎：直接叠上去，不经阅读页中转，下面的阅读页不受影响。
  for (const [book, page] of [['audio', 'AudioBook'], ['video', 'VideoPlayer']]) {
    const phone = reading(['pages/Index', 'pages/ReadBook', 'pages/SearchBookDetail'], 'old');
    await phone.api.openFromPage(book);
    assert.deepEqual(phone.calls, [['push', `pages/${page}`]]);
    assert.equal(phone.checkpoint.canWrite('page'), true);
  }
  // 中间隔着听书页时也要退到阅读页，不能只换掉听书页。
  {
    const phone = reading(['pages/Index', 'pages/ReadBook', 'pages/AudioBook', 'pages/SearchBookDetail'], 'old');
    await phone.api.openFromPage('text');
    await phone.show();
    assert.deepEqual([urls(phone).join(), readers(phone)], ['Index,ReadBook', 1]);
  }
  // 还没轮到阅读页接手又点了桌面卡片：以卡片为准，资格还回去。
  {
    const phone = reading(['pages/Index', 'pages/ReadBook', 'pages/SearchBookDetail'], 'text');
    await phone.api.openFromPage('text', true, null, phone.checkpoint.handOverBook('text'));
    phone.api.requestBook('pdf');
    assert.equal(phone.checkpoint.canWrite('page'), true);
    assert.equal(await phone.show(), 'replaced');
    assert.equal(urls(phone).join(), 'Index,PdfReadBook');
    assert.equal(phone.top().params.shortcutReplace, 'true');
  }

  // 详情页：点目录里的章先写进度再开；试读的书带上详情页参数，下面开着的就是这本时不带；下面没有页面时离开改为回首页。
  const source = readEtsModule('pages/SearchBookDetail.ets');
  assert.ok(!source.includes("'pages/ReadBook'"), '详情页不直接压阅读页');
  const method = head => {
    const start = source.indexOf(`  ${head}`);
    assert.ok(start >= 0, head);
    return source.slice(start, source.indexOf('\n  }\n', start) + 4);
  };
  const methods = ['async openChapterFromCatalog(', 'private async openReader(', 'private trialDetailParams(', 'private leavePage(',
    'onBackPress('].map(method).join('\n');
  const detail = (active, { trial = false, depth = 2, failWrite = false } = {}) => {
    const log = [];
    const stored = { bookUrl: 'text', durChapterIndex: 3, durChapterPos: 7 };
    const ctx = vm.createContext({
      console: { error() {} }, HdsFeedback: { showToast: text => log.push(text) }, BookTypeSupport: { isVideo: () => false },
      VideoBookPlayer: {},
      AppDatabase: { getInstance: () => ({ getBook: async () => stored, updateBook: async book => {
        if (failWrite) throw new Error('disk');
        log.push(['write', book.durChapterIndex, book.durChapterPos]);
      } }) },
      ReaderProgressCheckpoint: { activeBookUrl: () => active,
        handOverBook: url => (url === active ? (log.push('handOver'), () => log.push('restore')) : null) },
      RecentReadShortcut: { openFromPage: async (url, moved, params, undo) =>
        log.push(['open', url, moved, params ? params.autoStartRead + params.promptAddToShelfOnBack : null, !!undo]) },
      HomeRoute: { replaceWithHome: async () => { log.push('home'); } }
    });
    const page = vm.runInContext(stripTypeScriptTypes(`(new class {\n${methods}\n})`), ctx);
    Object.assign(page, { bookUrl: 'text', promptAddToShelfAfterRead: trial, pendingAddToShelfBookUrl: trial ? 'text' : '',
      prepareBookForReading: async () => true, shouldPromptAddToShelfOnBack: () => false,
      getUIContext: () => ({ getRouter: () => ({ getLength: () => `${depth}`, back: () => log.push('back') }) }) });
    return { log, page };
  };
  const chapter = { index: 9, title: '第十章' };
  for (const [active, options, expected] of [
    ['', {}, [['write', 9, 0], ['open', 'text', false, null, false]]],
    ['text', {}, ['handOver', ['write', 9, 0], ['open', 'text', true, null, true]]],
    ['text', { trial: true }, ['handOver', ['write', 9, 0], ['open', 'text', true, null, true]]],
    ['old', { trial: true }, [['write', 9, 0], ['open', 'text', false, 'truetrue', false]]],
    ['text', { failWrite: true }, ['handOver', 'restore', '打开章节失败']]
  ]) {
    const { log, page } = detail(active, options);
    await page.openChapterFromCatalog(chapter);
    assert.deepEqual(log, expected, JSON.stringify([active, options]));
    assert.equal(page.openingCatalogChapter, false);
  }
  for (const [depth, back, expected] of [[2, false, ['back']], [1, true, ['home', 'home']]]) {
    const { log, page } = detail('', { depth });
    assert.equal(page.onBackPress(), back);
    page.leavePage();
    assert.deepEqual(log, expected);
  }
}

console.log('recent read shortcut route: ok');
