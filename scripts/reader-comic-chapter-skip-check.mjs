import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

// 条漫翻得快时不能跳过图片还没到手的一话。接章、列表数据、图片结果登记和阅读页的切章、重新对齐都用正式代码，
// 只把取正文、下载和时钟换成可控的。
let now = 1_000_000;
let sleepers = [];
let timers = [];
const sandbox = vm.createContext({
  console: { log() {}, info() {}, warn() {}, error() {} },
  Date: { now: () => now },
  setTimeout: callback => { timers.push(callback); return timers.length; }, clearTimeout() {},
  DataOperationType: { RELOAD: 'reload', ADD: 'add', DELETE: 'delete', CHANGE: 'change' },
  ScrollAlign: { START: 0 }, LengthMetrics: { vp: value => value }, px2vp: value => value,
  sleepMs: ms => new Promise(resolve => sleepers.push({ at: now + ms, resolve })),
  HdsFeedback: { showToast: text => toasts.push(text) },
  ReaderCacheCoordinator: { path: value => value }, ReaderImageDimensions: { marker: value => value },
  ReaderImageScheduler: { VISIBLE: -2, NEAR: -1 }
});
let toasts = [];
const reader = readEtsModule('pages/ReadBook.ets');
function method(name) {
  const start = reader.search(new RegExp(`^  (?:async )?${name}\\(`, 'm'));
  assert.notEqual(start, -1, name);
  return reader.slice(start, reader.indexOf('\n  }', start) + 4);
}
const methods = ['switchComicBoundaryChapter', 'isReaderComicChapterImagesPending', 'syncReaderComicPageDataSource',
  'scheduleReaderComicScrollRestore', 'readerContinuousListIndex'];
vm.runInContext(stripTypeScriptTypes(['core/book/ReaderImageMarker.ts', 'core/book/ReaderImageResults.ts',
  'core/reader/ReaderDataSources.ets', 'core/reader/ReaderComicImageWait.ts', 'core/reader/ReaderNeighborChapterLoader.ets']
  .map(file => readEtsModule(file).replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '')).join('\n') +
  `\nclass Reader { ${methods.map(method).join('\n')} }\n` +
  'globalThis.api = { Marker: ReaderImageMarker, Results: ReaderImageResults, DataSource: ReaderContinuousDataSource,' +
  ' Segment: ReaderScrollSegment, Wait: ReaderComicImageWait, Loader: ReaderNeighborChapterLoader, Reader };'), sandbox);
const { Marker, Results, DataSource, Segment, Wait, Loader, Reader } = sandbox.api;

const settle = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };
/** 时钟走 ms，途中按 200ms 一步唤醒轮询。 */
async function advance(ms) {
  const end = now + ms;
  while (now < end) {
    now = Math.min(end, now + 200);
    const due = sleepers.filter(item => item.at <= now);
    sleepers = sleepers.filter(item => item.at > now);
    for (const item of due) item.resolve();
    await settle();
  }
}

let serial = 0;
/** 一话 count 张图，全部在下载；finish(i) 让第 i 张有结果，fail 时结果是失败来源。 */
function downloadingChapter(chapterIndex, count) {
  const jobs = [];
  const raws = Array.from({ length: count }, (_, i) => `https://img.test/${++serial}/${chapterIndex}-${i}.jpg`);
  for (const raw of raws) Results.load(raw, () => new Promise((resolve, reject) => jobs.push({ resolve, reject })));
  return { segment: segmentOf(chapterIndex, raws.map(raw => Marker.create(Marker.pendingSource(raw)))),
    finish: (i, source = `/cache/${chapterIndex}-${i}`) => jobs[i].resolve(source), cancel: i => jobs[i].reject(new Error('x')),
    finishAll: () => jobs.forEach((job, i) => job.resolve(`/cache/${chapterIndex}-${i}`)) };
}
function segmentOf(chapterIndex, pages) {
  const segment = new Segment();
  segment.chapterIndex = chapterIndex;
  segment.pages = pages;
  segment.starts = pages.map((_, i) => i);
  segment.ends = pages.map((_, i) => i + 1);
  segment.source = pages.join('\n');
  return segment;
}

function fixture(segments, current = 0) {
  toasts = []; timers = []; sleepers = [];
  const data = new DataSource();
  data.setCurrent(segments[current], current + 1);
  const p = new Reader();
  const switched = [], scrolled = [];
  Object.assign(p, {
    chapters: segments.map(() => ({})), currentChapterIndex: current, readerComicPageDataSource: data,
    readerComicImageWait: new Wait(), readerFailedChapterIndex: -1, readerComicChapterSwitching: false,
    readerContinuousCommitChapter: -1, readerContinuousCommitRebuilt: false, readerPageVisible: true,
    readerContinuousLayoutGeneration: 1, readerContinuousPublishedLayoutGeneration: 1,
    readerComicScrollRestoreSerial: 0, readerComicScrollRestoring: false, readerContinuousRestoreAnchor: null,
    comic: true, paged: false,
    isReaderComicModeActive: () => p.comic, isReaderComicPagedMode: () => p.paged,
    isReaderContinuousScrollSurfaceActive: () => true, usesReaderContinuousV2: () => false,
    refreshReaderContinuousPageMetrics() {}, reanchorContinuousReaderScrollAfterReload() {},
    resetReaderComicBoundaryFeedback() {},
    runReaderComicChapterTransition: async direction => { switched.push(direction); },
    readerComicScroller: { scrollToIndex: index => scrolled.push(index) }
  });
  const loader = new Loader({
    visible: () => p.readerPageVisible, bookUrl: () => 'book', isCurrentBook: () => true,
    currentChapter: () => p.currentChapterIndex, chapterCount: () => segments.length,
    isComic: () => p.comic, isScrollList: () => true, isPagedComic: () => p.paged,
    scrollWindow: () => data, mayPrefetch: () => true,
    imagesPending: chapterIndex => p.isReaderComicChapterImagesPending(chapterIndex),
    currentFailed: () => p.comic && p.readerFailedChapterIndex === p.currentChapterIndex,
    prepare: async chapterIndex => segments[chapterIndex], publishPagedNeighbor() {}
  });
  const ensure = (atEnd = true) => loader.ensureScrollNeighbors(0, atEnd ? data.totalCount() - 1 : 0,
    segments[p.currentChapterIndex].pages.length, true);
  return { p, data, switched, scrolled, ensure, trailing: () => data.itemAt(data.totalCount() - 1) };
}
const loaded = (chapterIndex, count) => segmentOf(chapterIndex,
  Array.from({ length: count }, (_, i) => Marker.create(`/cache/${chapterIndex}-${i}`)));

// 第二话图片还在下载：滑到它末尾也接不上第三话，上拉、点按也不切走；图片到齐后照常接上。
{
  const second = downloadingChapter(1, 3);
  const h = fixture([loaded(0, 3), second.segment, loaded(2, 3)], 1);
  h.ensure();
  await settle();
  await advance(3000);
  assert.equal(h.data.lastChapter(), 1, 'third chapter was attached while the second had no images');
  assert.equal(h.trailing().pending, true);
  h.p.switchComicBoundaryChapter(1);
  assert.deepEqual(h.switched, [], 'pull at the end skipped the unloaded chapter');
  assert.equal(toasts.length, 1);
  h.p.switchComicBoundaryChapter(-1);
  assert.deepEqual(h.switched, [-1], 'going back is never held');
  second.finish(0); second.finish(1);
  await advance(400);
  assert.equal(h.data.lastChapter(), 1);
  second.finish(2);
  await advance(400);
  assert.equal(h.data.lastChapter(), 2);
}

// 失败和被取消的图不会再有别的结果，不拦着往后读。
{
  const second = downloadingChapter(1, 2);
  const h = fixture([loaded(0, 1), second.segment, loaded(2, 1)], 1);
  h.ensure();
  second.finish(0, Marker.failureSource('404'));
  second.cancel(1);
  await advance(400);
  assert.equal(h.data.lastChapter(), 2);
}

// 一张图卡住：还有图陆续到手时继续等，连续 10 秒没有新图就放行。
{
  const second = downloadingChapter(1, 3);
  const h = fixture([loaded(0, 1), second.segment, loaded(2, 1)], 1);
  h.ensure();
  await settle();
  await advance(8000);
  second.finish(0);
  await advance(8000);
  assert.equal(h.data.lastChapter(), 1);
  await advance(2600);
  assert.equal(h.data.lastChapter(), 2, 'a stuck image trapped the reader');
}

// 图片已在本地、或不是条漫时不等。
{
  const h = fixture([loaded(0, 2), loaded(1, 2), loaded(2, 2)], 1);
  h.ensure();
  await settle();
  assert.deepEqual([h.data.firstChapter(), h.data.lastChapter()], [0, 2]);
  h.p.switchComicBoundaryChapter(1);
  assert.deepEqual(h.switched, [1]);
  const pending = downloadingChapter(1, 2);
  const novel = fixture([loaded(0, 1), pending.segment, loaded(2, 1)], 1);
  novel.p.comic = false;
  novel.ensure();
  await settle();
  assert.equal(novel.data.lastChapter(), 2);
}

// 第二话正文没取到：失败提示后面不自动接第三话，也不一直转圈；读者再上拉一次才往后走。
{
  const h = fixture([loaded(0, 2), segmentOf(1, ['章节正文加载失败']), loaded(2, 2)], 1);
  h.p.readerFailedChapterIndex = 1;
  h.ensure();
  await settle();
  assert.equal(h.data.lastChapter(), 1);
  assert.deepEqual([h.trailing().pending, h.trailing().failed], [false, false]);
  h.p.switchComicBoundaryChapter(1);
  assert.deepEqual(h.switched, [1]);
  h.p.readerFailedChapterIndex = -1;
  h.ensure();
  await settle();
  assert.equal(h.data.lastChapter(), 2, 'refreshing the chapter must resume seamless reading');
}

// 等图片时列表被换掉（刷新本章、跳转后又回来）：旧的那次作废，也不能挡住新的。
{
  const second = downloadingChapter(1, 2);
  const h = fixture([loaded(0, 1), second.segment, loaded(2, 1)], 1);
  h.ensure();
  await settle();
  h.data.reset();
  h.data.setCurrent(second.segment, 2);
  h.ensure();
  second.finishAll();
  await advance(600);
  assert.equal(h.data.lastChapter(), 2);
  assert.equal(h.data.totalCount(), 1 + 1 + 2 + 1 + 1);
}

// 滑进第二话时正文重取、标记换成了本地路径：列表只剩这一话，必须回到读者正看的那一页，不能停在旧序号上。
{
  const second = downloadingChapter(1, 4);
  const h = fixture([loaded(0, 5), second.segment, loaded(2, 2)], 0);
  h.ensure();
  await settle();
  assert.equal(h.data.lastChapter(), 1);
  const publish = segment => {
    h.p.readerContinuousCommitChapter = 1;
    h.p.readerContinuousCommitRebuilt = false;
    h.p.currentChapterIndex = 1;
    h.p.currentPageIndex = 1;
    h.p.contentPages = segment.pages;
    h.p.contentPageStarts = segment.starts;
    h.p.contentPageEnds = segment.ends;
    h.p.pagedContentText = segment.source;
    h.p.syncReaderComicPageDataSource();
    h.p.scheduleReaderComicScrollRestore();
    for (const callback of timers.splice(0)) callback();
  };
  publish(second.segment);
  assert.deepEqual(h.scrolled, [], 'an unchanged list must not be realigned');
  assert.equal(h.p.readerComicScrollRestoring, false);
  publish(loaded(1, 4));
  assert.equal(h.data.firstChapter(), 1);
  assert.deepEqual(h.scrolled, [1]);
}

console.log('comic chapter skip checks passed');
