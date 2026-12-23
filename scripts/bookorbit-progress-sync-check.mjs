// 和 BookOrbit 书库同步进度的会话：换口径后认旧版推的比例时，不能把别的设备的进度当成旧版的盖掉；
// 在书里重新分章后，要按新目录重建会话。
// node --experimental-strip-types scripts/bookorbit-progress-sync-check.mjs
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(source.replace(/^import\s+[\s\S]*?\s+from\s+['"][^'"]+['"];?\r?$/gm, '')
  .replace(/\bexport /g, ''), { mode: 'transform' });

class Book {
  constructor(vars = {}, chapter = 0) { this.vars = vars; this.durChapterIndex = chapter; this.durChapterPos = 0; this.bookUrl = 'local://b'; }
  getVariable(key) { return this.vars[key] || ''; }
  static hasStartedReading(book) { return book.getVariable('readStarted') === '1' || book.durChapterIndex > 0; }
}

// ---- 会话本身 ----
// 封面没有字，旧版因此按章等权推：停在封面时推的是 1/20。
const weights = [0, ...Array(19).fill(100)];
const sandbox = vm.createContext({
  console,
  Book,
  ReaderInfoBarContext: class {},
  OpdsError: class extends Error { static message(error) { return String(error); } },
  OpdsSettingsStore: { markSynced: async () => {}, loadServers: async () => [] },
  bookOrbitSyncServers: () => [{ id: 'srv' }],
  EpubChapterPlanner: { decodeSegments: () => [] },
  ChapterWordCounts: { weights: () => weights },
  BookContentProgress: { VARIABLE_KEY: 'readProgressContentSpan', remember() {} }
});
vm.runInContext(['core/reader/BookContentScale.ts', 'opds/BookOrbitSync.ts', 'opds/BookOrbitProgressSync.ets']
  .map(file => compile(readEtsModule(file))).join('\n') +
  '\nglobalThis.api = { BookOrbitProgressSync, BookOrbitScale };', sandbox);
const { BookOrbitProgressSync: Sync } = sandbox.api;

const opdsVars = { storageKind: 'opds', opdsServerId: 'srv', localFormat: 'epub' };
const chapters = weights.map(() => ({ variable: '' }));

/** 开书、不翻页、合书；返回有没有提示和推了什么。 */
async function openAndClose(book, remote, chapterIndex = 0) {
  const scale = await Sync.prepareScale(null, book, chapters);
  assert.equal(scale.covered, true);
  const pushes = [];
  const session = new Sync(null, 'srv', { pull: async () => remote, push: async value => { pushes.push(value); } }, 'me');
  session.scale = scale;
  const prompt = await session.begin(chapterIndex, 0.5, 1);
  await session.finish(session.fractionAt(chapterIndex, 0.5));
  return { first: scale.first, prompted: prompt !== null, pushes };
}

// 刚下载、本机没读过的书：书库里的 5% 是别处读到的，要提示，合书不能推 0% 盖掉。
for (const deviceId of ['tablet', '']) {
  const fresh = await openAndClose(new Book({ ...opdsVars }), { found: true, fraction: 0.05, device: '', deviceId });
  assert.deepEqual({ ...fresh, pushes: [...fresh.pushes] }, { first: false, prompted: true, pushes: [] });
}

// 本机读过、升级后头一次打开：旧版按章等权推的 5% 认得出来，不提示，按新口径重推。
for (const deviceId of ['me', '']) {
  const legacy = await openAndClose(new Book({ ...opdsVars, readStarted: '1' }),
    { found: true, fraction: 0.05, device: '', deviceId });
  assert.equal(legacy.first, true);
  assert.equal(legacy.prompted, false);
  assert.equal(legacy.pushes.length, 1);
  assert(legacy.pushes[0] < 0.001, `${legacy.pushes[0]}`);
}

// 本机读过，但书库里记着是别的设备推的：照常提示，不盖掉。
{
  const other = await openAndClose(new Book({ ...opdsVars, readStarted: '1' }),
    { found: true, fraction: 0.05, device: '平板', deviceId: 'tablet' });
  assert.equal(other.prompted, true);
  assert.equal(other.pushes.length, 0);
}

// ---- 阅读页什么时候重建会话 ----
{
  const source = readEtsModule('pages/ReadBook.ets');
  const body = name => {
    const start = source.search(new RegExp(`\\n  (?:async )?${name}\\(`));
    assert(start >= 0, `${name} exists`);
    return source.slice(start, source.indexOf('\n  }\n', start) + 4);
  };
  const opened = [];
  let gate = null;
  const pageBox = vm.createContext({
    console, setTimeout: () => 1, clearTimeout() {}, getContext: () => null,
    ReaderInfoBarText: { chapterPercent: () => 0 },
    BookOrbitProgressSync: {
      pageRatio: () => 0,
      prepareScale: async (_context, _book, list) => {
        const chapterCount = list.length;
        if (gate) await gate;
        return { covered: true, changed: false, chapterCount };
      },
      open: async (_context, _book, scale) => {
        opened.push(scale.chapterCount);
        return { chapterCount: scale.chapterCount, begin: async () => null, release() {} };
      }
    }
  });
  vm.runInContext(stripTypeScriptTypes(`class Page {${body('startBookOrbitSync')}${body('closeBookOrbitCapsule')}}
    globalThis.page = new Page();`, { mode: 'strip' }), pageBox);
  const page = Object.assign(pageBox.page, {
    book: { bookUrl: 'local://b' }, bookUrl: 'local://b', chapters: Array(100).fill({}), bookOrbitSync: null,
    bookOrbitSyncKey: '', bookOrbitCapsuleTimer: -1, bookOrbitCapsuleVisible: false,
    getReaderInfoBarContext: () => ({ chapterIndex: 0 }), onBookContentScaleChanged() {}
  });
  await page.startBookOrbitSync();
  await page.startBookOrbitSync();
  assert.deepEqual(opened, [100], 'the same table of contents opens one session');
  // 换 TXT 目录规则或编码：书没换，章数变了，旧会话的起点表不能再用。
  page.chapters = Array(1000).fill({});
  await page.startBookOrbitSync();
  assert.deepEqual(opened, [100, 1000]);
  assert.equal(page.bookOrbitSync.chapterCount, 1000);

  // 头一次还没准备好就重新分了章：晚回来的旧会话不能顶掉新的。
  let release;
  gate = new Promise(resolve => { release = resolve; });
  page.chapters = Array(200).fill({});
  const slow = page.startBookOrbitSync();
  gate = null;
  page.chapters = Array(300).fill({});
  await page.startBookOrbitSync();
  release();
  await slow;
  assert.equal(page.bookOrbitSync.chapterCount, 300);
}

console.log('PASS: BookOrbit progress session keeps other devices\' progress and follows a new table of contents');
