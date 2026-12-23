// Run: node scripts/shelf-card-check.mjs
// “书架”桌面卡片。排书：各种尺寸和书数下都不出搁板、不互相压着，斜靠的书正好搭在后一本上。
// 数据：隐私书不出现、图不超数、同一张封面只传一份；书架重读后只有内容变了才刷新卡片。
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const root = new URL('../entry/src/main/', import.meta.url);
const source = readFileSync(new URL('ets/utils/ShelfCardLayout.ts', root), 'utf8');
const { ShelfCardLayout, ShelfCardBook } = await import(
  `data:text/javascript,${encodeURIComponent(stripTypeScriptTypes(source, { mode: 'strip' }))}`);

const hash = text => {
  let value = 2166136261;
  for (const ch of text) value = Math.imul(value ^ ch.charCodeAt(0), 16777619);
  return value >>> 0;
};
const shelf = (count, salt, audio = () => false) => Array.from({ length: count }, (_, index) =>
  Object.assign(new ShelfCardBook(), { url: `${salt}-${index}`, name: `书${index}`, seed: hash(`${salt}-${index}`),
    audio: audio(index) }));
// 宽、高、是不是 4×4：手机上的实测大小，以及更窄、更宽的桌面网格。
const SIZES = [[166, 166, false], [150, 150, false], [346, 166, false], [312, 148, false], [420, 190, false],
  [346, 365, true], [312, 330, true], [420, 400, true]];
const AUDIO = [() => false, index => index === 0, index => index === 3, index => index % 2 === 0, () => true];

/** 斜靠的书转过来以后，右边缘在离地 height 处的横坐标。 */
const leanEdge = (item, height) => item.x + item.width + Math.tan(item.angle * Math.PI / 180) * height;

let checked = 0;
let leaned = 0;
for (const [width, height, large] of SIZES) {
  for (const audio of AUDIO) {
    for (let count = 0; count <= ShelfCardLayout.BOOKS_LARGE; count++) {
      for (let salt = 0; salt < 24; salt++) {
        const books = shelf(count, `k${salt}`, audio);
        const plan = ShelfCardLayout.plan(books, width, height, large);
        const where = JSON.stringify({ width, height, large, audio: AUDIO.indexOf(audio), count, salt });
        checked++;
        assert.equal(plan.boards.length, large ? 2 : 1, where);
        assert.equal(plan.titled, large, where);
        // 从最近读的开始按顺序摆，不跳过、不重复；只有大号上层放不下的唱片会挪到下层。
        const shown = plan.items.map(item => item.book);
        assert.deepEqual([...shown].sort((a, b) => a - b), shown.map((_, index) => index), where);
        const kept = large ? shown.filter(index => !books[index].audio) : shown;
        assert.deepEqual(kept, [...kept].sort((a, b) => a - b), where);
        assert.ok(count === 0 || shown[0] === 0, where);
        if (count === ShelfCardLayout.BOOKS_LARGE && large) {
          const upper = plan.items.filter(item => item.y + item.height <= plan.boards[0].floor + 0.01);
          const end = Math.max(...upper.map(item => item.x + item.width));
          assert.ok(plan.boards[0].x + plan.boards[0].width - end < 60, `${where} 上层空了一大截 ${end}`);
        }
        assert.ok(count === 0 || shown.length >= Math.min(count, width < 240 ? 2 : (large ? 8 : 4)), `${where} 只摆了 ${shown.length} 本`);
        plan.boards.forEach((board, row) => {
          const ceiling = row === 0 ? (large ? 38 : 8) : plan.boards[0].floor + 12;
          const items = plan.items.filter(item => item.y + item.height <= board.floor + 0.01 &&
            (row === 0 || item.y + item.height > plan.boards[0].floor + 0.01));
          assert.ok(items.filter(item => item.kind === 'rec').length <= 1, where);
          const standing = [];
          for (const item of items) {
            assert.ok(item.x >= board.x + 4 && item.x + item.width <= board.x + board.width - 4 + 0.51,
              `${where} 出了搁板 ${JSON.stringify(item)}`);
            assert.ok(item.y >= ceiling, `${where} 顶到上面 ${JSON.stringify(item)}`);
            if (Math.abs(item.y + item.height - board.floor) < 0.01) standing.push(item);
          }
          for (let index = 1; index < standing.length; index++) {
            const before = standing[index - 1];
            const after = standing[index];
            assert.ok(after.x >= before.x + before.width - 0.01, `${where} 压着了 ${JSON.stringify([before, after])}`);
            if (!before.angle) continue;
            leaned++;
            // 碰到的那一点：自己的右上角，或后一本的左上角。
            const top = before.height * Math.cos(before.angle * Math.PI / 180);
            const gap = after.x - leanEdge(before, Math.min(top, after.height));
            assert.ok(after.kind === 'spine' && gap > 0 && gap < 1.6, `${where} 没搭上 ${gap}`);
          }
        });
      }
    }
  }
}
assert.ok(leaned > 500, `斜靠的只有 ${leaned}`);
assert.equal(ShelfCardLayout.plan(shelf(5, 'x'), 0, 0, true).items.length, 0);

// 厚薄与书柜一致：同一本书在两边的宽高比相同（取整误差以内）。
{
  const caseLayout = readEtsModule('utils/ShelfBookcaseLayout.ets');
  const method = name => caseLayout.match(new RegExp(`static ${name}\\(book: Book\\): number \\{([\\s\\S]*?)\\n  \\}`))[1]
    .replaceAll('ShelfBookcaseLayout.hash(book.bookUrl)', 'seed').replaceAll('ShelfBookcaseLayout.BOOK_MAX', '138');
  const width = new Function('seed', method('spineWidth'));
  const height = new Function('seed', method('spineHeight'));
  for (const book of shelf(400, 'case')) {
    assert.ok(Math.abs(ShelfCardLayout.spineWidth(book, 117) - width(book.seed) * 117 / 138) <= 1);
    assert.ok(Math.abs(ShelfCardLayout.spineHeight(book, 117) - height(book.seed) * 117 / 138) <= 1);
  }
}

// 系统一次刷新最多收 20 张图，每本书一张。
assert.ok(Math.max(ShelfCardLayout.BOOKS_SMALL, ShelfCardLayout.BOOKS_MEDIUM, ShelfCardLayout.BOOKS_LARGE) <= 20);

// 竖排书名：放不下时末尾是省略号，至少两格。
assert.equal(ShelfCardLayout.verticalName('红楼梦', 90, 15), '红\n楼\n梦');
assert.equal(ShelfCardLayout.verticalName('一二三四五六七', 60, 15), '一\n二\n三\n⋮');
assert.equal(ShelfCardLayout.verticalName('一二三', 5, 15), '一\n⋮');

// 卡片页不能用桌面卡片在 API 26 以前不支持的接口；最低支持的系统是 API 20。
const page = readFileSync(new URL('ets/widgets/ShelfCaseCard.ets', root), 'utf8');
for (const name of ['hitTestBehavior', 'onAreaChange', 'brightness']) {
  assert.ok(!page.includes(`.${name}(`), `卡片页用了 ${name}`);
}
const forms = JSON.parse(readFileSync(new URL('resources/base/profile/form_config.json', root), 'utf8')).forms;
const names = readFileSync(new URL('ets/utils/RecentReadCardData.ets', root), 'utf8');
for (const form of forms) assert.ok(names.includes(`'${form.name}'`), `没有登记卡片 ${form.name}`);

const compile = text => stripTypeScriptTypes(
  text.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export (default )?/gm, ''), { mode: 'strip' });
/** 应用一侧：books 是书架上的书，covers 决定每本书封面在哪个文件，forms 是桌面上的卡片。 */
function phone(books, { coverPath = book => `/covers/${book.bookUrl}`, forms = [] } = {}) {
  const state = { asked: 0, opened: [], closed: [], updates: [], timers: new Map(), books };
  let fd = 100;
  let timer = 0;
  const ctx = vm.createContext({
    console: { info() {}, warn() {}, error() {} },
    setTimeout: (callback, delay) => { if (delay >= 1000) state.timers.set(++timer, { callback, delay }); return timer; },
    clearTimeout: id => state.timers.delete(id),
    fs: { OpenMode: { READ_ONLY: 0 }, openSync: path => { state.opened.push(path); return { fd: ++fd }; },
      closeSync: file => state.closed.push(file) },
    AppDatabase: { getInstance: () => ({ initWithContext: async () => {}, getAllBooks: async () => state.books }) },
    PrivateShelfStore: { publicBooks: list => list.filter(book => !book.isPrivate) },
    SearchExplorePendingBook: { filterShelfBooks: list => list.filter(book => !book.pending) },
    Book: { hasStartedReading: () => true }, BookTypeSupport: { isAudio: book => !!book.audio },
    CoverGallerySnapshot: class {}, CoverGalleryStore: { load: async () => ({}) },
    BookshelfDisplaySettingsStore: { loadUnreadBadgeStyle: async () => 'dot' },
    BookCoverResolver: { prepareFile: async (_context, raw) => raw },
    ShelfCardCover: class { path = ''; tone = ''; },
    ShelfCardCovers: { prepare: async (_context, path) => ({ path: `${path}.small`, tone: '#204060' }), trim: async () => {} },
    DesktopCardPayload: class { version = 0; orderSignature = ''; formImages = {}; },
    RecentReadCardDataProvider: {
      progressPercent: book => book.percent ?? -1, themeAccentColor: async () => '#123456',
      coverOf: async (_context, book) => ({ raw: coverPath(book), themed: !!book.themed }),
      load: async () => { throw new Error('最近阅读卡片不该跟着书架刷新'); }
    },
    RECENT_READ_DEFAULT_DIMENSION: 3, RECENT_READ_DIMENSION_2_2: 2, RECENT_READ_DIMENSION_4_4: 4,
    SHELF_CARD_FORM_NAME: 'ShelfCaseForm', RECENT_READ_FORM_NAMES: ['RecentReadForm', 'ShelfCaseForm'],
    RecentReadFormInfo: class { formId = ''; dimension = 3; name = ''; },
    RecentReadFormStore: { load: async () => [], save: async () => {} }, hilog: { info() {} },
    ConfigurationConstant: { ColorMode: { COLOR_MODE_DARK: 0 } },
    waitShelfBookMotion: async () => {},
    formBindingData: { createFormBindingData: data => data },
    formProvider: {
      updateForm: async (formId, data) => { state.updates.push([formId, data]); },
      getPublishedRunningFormInfos: async () => { state.asked++; return forms; }
    }
  });
  vm.runInContext(['utils/ShelfParchment.ts', 'utils/BookshelfSortHelper.ets', 'utils/ShelfUpdateBadge.ets',
    'utils/ShelfCardLayout.ts', 'utils/ShelfCardData.ets', 'utils/DesktopCardData.ets', 'utils/RecentReadCardUpdater.ets']
    .map(file => compile(readEtsModule(file))).join('\n') +
    '\nglobalThis.api = { Provider: ShelfCardDataProvider, Updater: RecentReadCardUpdater };', ctx);
  state.api = ctx.api;
  /** 书架读完一遍，等到定时到点并刷新完。 */
  state.reloadShelf = async () => {
    ctx.api.Updater.shelfChanged({ config: { colorMode: 1 } }, state.books);
    const waiting = [...state.timers.values()].filter(item => item.delay === 1500);
    state.timers.clear();
    waiting.forEach(item => item.callback());
    await new Promise(resolve => setTimeout(resolve, 10));
    return waiting.length;
  };
  return state;
}
const stored = (index, fields = {}, update = false) => ({ bookUrl: `b${index}`, name: `第${index}本（精校版）`,
  durChapterTime: 1000 - index, totalChapterNum: 120, getUnreadChapterNum: () => 7, getVariable: key =>
    (key === 'shelfHasUpdate' && update ? '1' : ''), ...fields });

{
  const books = Array.from({ length: 30 }, (_, index) => stored(index, { isPrivate: index === 1, pending: index === 2 },
    index === 3 || index === 25));
  const device = phone(books);
  for (const [dimension, count] of [[2, 5], [3, 13], [4, 20]]) {
    const data = await device.api.Provider.load({}, dimension, false);
    const shown = JSON.parse(data.books);
    assert.equal(shown.length, count);
    assert.deepEqual(shown.slice(0, 3).map(book => book.url), ['b0', 'b3', 'b4'], '最近读的在前，隐私书和试读的书不出现');
    assert.deepEqual([shown[0].name, shown[0].title], ['第0本', '第0本（精校版）']);
    assert.deepEqual(shown.slice(0, 3).map(book => book.unread), [0, 7, 0]);
    assert.deepEqual([data.total, data.updated, data.dotBadge], [28, 2, true]);
    assert.equal(Object.keys(data.formImages).length, count);
    for (const book of shown) assert.ok(book.cover.slice('memory://'.length) in data.formImages);
  }
  // 主题统一封面时很多本书是同一张图。
  const themed = await phone(books.map(book => ({ ...book, themed: true })), { coverPath: () => '/theme/one' })
    .api.Provider.load({}, 4, true);
  assert.equal(Object.keys(themed.formImages).length, 1);
  assert.ok(JSON.parse(themed.books).every(book => book.bare && book.cover === JSON.parse(themed.books)[0].cover));
  // 没有封面的画纯色书并补上书名。
  const plain = await phone(books, { coverPath: () => '' }).api.Provider.load({}, 3, false);
  assert.deepEqual([Object.keys(plain.formImages).length, JSON.parse(plain.books)[0].bare], [0, true]);
  assert.notEqual(JSON.parse(plain.books)[0].paper, JSON.parse(plain.books)[1].paper);
}
{
  const device = phone([stored(0), stored(1)], { forms: [{ formId: 'r', dimension: 3, formName: 'RecentReadForm' },
    { formId: 's', dimension: 3, formName: 'ShelfCaseForm' }] });
  assert.equal(await device.reloadShelf(), 1);
  assert.deepEqual(device.updates.map(([id]) => id), ['s'], '只刷新书架卡片');
  await device.reloadShelf();
  assert.equal(device.updates.length, 1, '内容没变不刷新');
  device.books = [stored(0), stored(1, {}, true)];
  await device.reloadShelf();
  assert.equal(device.updates.length, 2, '查到更新后刷新');
  assert.equal(device.updates[1][1].updated, 1);
  device.books = [stored(0), stored(1, {}, true), stored(2, { isPrivate: true })];
  await device.reloadShelf();
  assert.equal(device.updates.length, 2, '隐私书的变化不影响');
  assert.equal(device.closed.length, device.opened.length, '封面文件都关掉');
  const none = phone([stored(0)], { forms: [{ formId: 'r', dimension: 3, formName: 'RecentReadForm' }] });
  await none.reloadShelf();
  await none.reloadShelf();
  assert.deepEqual([none.updates.length, none.opened.length, none.asked], [0, 0, 1], '没有书架卡片时只问一次系统');
}

console.log(`PASS shelf card: ${checked} shelves, ${leaned} leaning books`);
