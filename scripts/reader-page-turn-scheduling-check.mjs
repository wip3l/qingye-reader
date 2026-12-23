import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const source = fs.readFileSync(new URL('../entry/src/main/ets/pages/ReadBook.ets', import.meta.url), 'utf8');
function method(name) {
  const match = new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm').exec(source);
  assert(match, name);
  return source.slice(match.index, source.indexOf('\n  }', match.index) + 4);
}
const timers = [];
let now = 0;
const context = vm.createContext({ console, Date: { now: () => now },
  setTimeout: fn => { timers.push(fn); return timers.length; },
  READER_IDLE_WORK_RETRY_MS: 48,
  READER_INTERACTIVE_PAGINATION_BATCH_DELAY_MS: 56, READER_PAGINATION_BATCH_DELAY_MS: 64,
  READER_PAGINATION_BUSY_RETRY_DELAY_MS: 48, READER_IDLE_PAGINATION_BURST_MS: 10,
  READER_IDLE_PAGINATION_GAP_MS: 16, READER_PAGINATION_ASAP_GAP_MS: 1, ReaderActionMarker: { has: () => false },
  CooperativeScheduler: { SLOW_OPERATION_MS: 16 } });
const names = ['scheduleReaderPaginationCompletion', 'lookupPersistedReaderPageCount', 'isReaderPageMotionActive',
  'getLocalPageTurnTargetPageIndex',
  'canTurnPage', 'isForwardChapterTurnWaitingForPagination', 'runTapPageTurn', 'runSlidePageTurn',
  'runNoAnimationPageTurn', 'cancelManualReaderTurn', 'publishCurrentReaderPagination',
  'currentReaderV2ChapterSurfaceKeys', 'runWhenReaderIdle', 'persistReaderPagination',
  'buildReaderTargetPages', 'fillDeferredReaderPages', 'nearestReaderRecolorPage', 'isReaderPaginationPublished',
  'repaintReaderAfterRelayout'];
// Node preserves `this` in default parameters, while the device crash came from ArkTS's generated default closure.
// Keep receiver-dependent defaults in the body as well as checking the scheduler's runtime behavior below.
assert.doesNotMatch(method('runWhenReaderIdle').split('{')[0], /\bthis\./,
  'the idle predicate must capture the component receiver in the method body');
const Reader = vm.runInContext(stripTypeScriptTypes(`class Reader { ${names.map(method).join('\n')} }; Reader`,
  { mode: 'strip' }), context);
// Opening-animation hook called once a chapter is published; the shelf motion is covered by shelf-book-animation-check.
Reader.prototype.startShelfOpeningAfterContent = () => {};

const idle = new Reader();
let busy = false, runs = 0, busyChecks = 0;
idle.isReaderPaginationInteractionBusy = function () { assert.equal(this, idle); busyChecks++; return busy; };
idle.runWhenReaderIdle(() => { runs++; }, 100);
assert.equal(runs, 1, 'the omitted predicate can use the reader receiver immediately');
busy = true;
idle.runWhenReaderIdle(() => { runs++; }, 100);
assert.equal(runs, 1, 'background work waits during reader interaction');
assert.equal(timers.length, 1);
await timers.shift()();
assert.equal(runs, 1, 'the default predicate retains its receiver across retries');
busy = false;
await timers.shift()();
assert.equal(runs, 2, 'background work runs once after interaction settles');
busy = true;
idle.runWhenReaderIdle(() => { runs++; }, 100);
now = 100;
await timers.shift()();
assert.equal(runs, 3, 'the deadline prevents continuous interaction from starving work');
const checksBeforeOverride = busyChecks;
idle.runWhenReaderIdle(() => { runs++; }, 100, () => false);
assert.equal(runs, 4, 'an explicit motion predicate can bypass other interaction state');
assert.equal(busyChecks, checksBeforeOverride, 'an explicit predicate replaces the default');
let customBusy = true;
idle.runWhenReaderIdle(() => { runs++; }, 100, () => customBusy);
assert.equal(runs, 4);
customBusy = false;
await timers.shift()();
assert.equal(runs, 5, 'the explicit predicate is also rechecked on retries');
assert.equal(timers.length, 0);

const cacheWrites = [];
context.AppDatabase = { getInstance: () => ({ saveReaderPaginationCache: (...args) => {
  cacheWrites.push(args); return Promise.resolve();
} }) };
idle.bookUrl = 'book';
const cachedPagination = { complete: true, starts: [0], ends: [2] };
idle.persistReaderPagination(0, 'cache-key', cachedPagination);
idle.persistReaderPagination(0, 'cache-key', cachedPagination);
assert.equal(cacheWrites.length, 0, 'the crash path defers cache persistence while busy');
assert.equal(timers.length, 1, 'repeated persistence requests share one scheduled write');
busy = false;
await timers.shift()();
assert.deepEqual(cacheWrites, [['book', 0, 'cache-key', [0], [2]]],
  'the two-argument idle call persists the completed pagination after interaction settles');
assert.equal(timers.length, 0);

function harness() {
  const result = { source: '正文', pages: ['first'], ends: [1], complete: false, v2Session: { pageSet: { pages: [] } } };
  const reader = new Reader();
  Object.assign(reader, { currentChapterIndex: 0, currentPageIndex: 0, chapters: [{}],
    bookUrl: '', contentPages: ['first'], readerPageVisible: true, readerInitialPageReady: true,
    readerPaginationWorkSerial: 0, readerPaginationScheduledResult: null, readerPaginationScheduledSerial: -1,
    readerPaginationRequiredPageCount: 4, readerPaginationCache: new Map([['key', result]]),
    pendingRestorePageIndex: -1, readerTypographyRestoreOffset: -1,
    isPageTurning: false, readerPanActive: false, readerTouchActive: false, pageSlideDirection: 0,
    pageTurnAnimating: false, readerRelayoutRepaintPending: false,
    pageTurnQueue: { hasPendingForward: () => true }, readerDeferredFillSessions: new Set(), readerEntryAlive: true,
    batches: 0, published: 0, resumed: 0, persisted: 0,
    isReaderImageOnlySource: () => false, isReaderPaginationInteractionBusy: () => true,
    getReaderPageTurnStep: () => 1, armReaderRestoreWatchdog() {},
    updateReaderComicPaginationProgress() {}, isCurrentReaderPaginationComplete: () => result.complete,
    appendReaderPaginationBatch: async () => { reader.batches++; result.pages.push('second'); result.ends.push(2); },
    publishCurrentReaderPagination: () => { reader.published++; reader.contentPages = result.pages.slice(); },
    persistReaderPagination: () => { reader.persisted++; }, runQueuedPageTurnLater: () => { reader.resumed++; } });
  return { reader, result };
}

const first = harness();
first.reader.scheduleReaderPaginationCompletion(0, 'key', first.result);
first.reader.scheduleReaderPaginationCompletion(0, 'key', first.result);
assert.equal(timers.length, 1, 'repeated readiness checks do not restart the same worker');
await timers.shift()();
assert.equal(first.reader.batches, 1, 'native async preparation is not starved by interaction-idle delay');
assert.equal(first.reader.published, 1); assert.equal(first.reader.resumed, 1);
timers.length = 0;

const stale = harness();
let release;
stale.reader.appendReaderPaginationBatch = () => new Promise(resolve => { release = resolve; });
stale.reader.scheduleReaderPaginationCompletion(0, 'key', stale.result);
const work = timers.shift()();
stale.reader.readerPaginationWorkSerial++;
release(); await work;
assert.equal(stale.reader.published, 0, 'stale async completion cannot publish a new page');
assert.equal(timers.length, 0, 'stale work cannot reschedule itself');

const moving = harness();
moving.reader.isPageTurning = true;
moving.reader.appendReaderPaginationBatch = async () => { moving.result.complete = true; moving.result.pages.push('second'); };
moving.reader.scheduleReaderPaginationCompletion(0, 'key', moving.result);
await timers.shift()();
assert.equal(moving.reader.published, 0, 'background completion cannot replace a moving surface');
moving.reader.isPageTurning = false;
await timers.shift()();
assert.equal(moving.reader.published, 1); assert.equal(moving.reader.persisted, 1);
timers.length = 0;

const buffered = harness();
buffered.result.pages = ['a', 'b', 'c', 'd', 'e'];
buffered.reader.isPageTurning = true;
buffered.reader.scheduleReaderPaginationCompletion(0, 'key', buffered.result);
await timers.shift()();
assert.equal(buffered.reader.batches, 0, 'sufficiently buffered native pagination yields while a page is moving');
buffered.reader.isReaderPaginationInteractionBusy = () => false;
await timers.shift()();
assert.equal(buffered.reader.batches, 1, 'speculative native work resumes when interaction ends');
buffered.reader.readerPaginationWorkSerial++;
await timers.shift()();
assert.equal(timers.length, 0);

const idleBurst = harness();
idleBurst.reader.isReaderPaginationInteractionBusy = () => false;
const appendIdlePage = idleBurst.reader.appendReaderPaginationBatch;
idleBurst.reader.appendReaderPaginationBatch = async () => {
  await appendIdlePage();
  now += 5;
};
idleBurst.reader.scheduleReaderPaginationCompletion(0, 'key', idleBurst.result);
await timers.shift()();
assert.equal(idleBurst.reader.batches, 2, 'idle pagination yields after using its burst budget');
idleBurst.reader.readerPaginationWorkSerial++;
await timers.shift()();
assert.equal(timers.length, 0);

const query = harness();
query.reader.ensureCurrentReaderPaginationAhead = () => { throw new Error('readiness query performed work'); };
assert.equal(query.reader.getLocalPageTurnTargetPageIndex(1), -1);
assert.equal(query.reader.canTurnPage(1), false);
assert.equal(query.reader.isForwardChapterTurnWaitingForPagination(), true,
  'missing pages in the final chapter are queued too');

const hidden = harness();
hidden.reader.readerPageVisible = false;
hidden.reader.scheduleReaderPaginationCompletion(0, 'key', hidden.result);
await timers.shift()();
assert.equal(hidden.reader.readerPaginationScheduledResult, null, 'an inactive owner is released');
hidden.reader.readerPageVisible = true;
hidden.reader.scheduleReaderPaginationCompletion(0, 'key', hidden.result);
assert.equal(timers.length, 1, 'foreground can restart an aborted initial worker');
timers.length = 0;

for (const operation of ['runTapPageTurn', 'runSlidePageTurn']) {
  const reader = new Reader();
  let finishMotion, valid = true, commits = 0;
  Object.assign(reader, { getPageTurnDistance: () => 100, getPageSlideAxisOffset: () => 0,
    prepareSlidePageTurn() {}, capturePageTurnCommitTarget: () => ({ pageIndex: 1 }),
    usesReaderPageCurlCanvas: () => true,
    completeSimulationPageTurnMotion: () => new Promise(resolve => { finishMotion = resolve; }),
    applyPageTurn: async () => { commits++; }, finishAnimatedPageTurn: async () => { commits++; } });
  const pending = operation === 'runTapPageTurn' ? reader.runTapPageTurn(1, () => valid) :
    reader.runSlidePageTurn(1, false, 0, () => valid);
  valid = false; finishMotion(); await pending;
  assert.equal(commits, 0, `${operation}: hide/reflow cannot commit a stale animation`);
}
const handoff = new Reader();
Object.assign(handoff, { currentChapterIndex: 1, currentPageIndex: 0, pagedContentText: '正文',
  contentPages: ['measured'], contentPageStarts: [0], contentPageEnds: [2],
  readerInitialPageReady: true, displayPageChapterIndex: 1, pendingRestorePageIndex: -1,
  readerTypographyRestoreOffset: -1, readerRelayoutRepaintPending: false,
  currentPageText: '正在加载章节内容...', displayPageText: '正在加载章节内容...',
  isLandscapeDoublePageActive: () => false, restorePendingPageIndex() {},
  setCurrentPageText(text) { this.currentPageText = text; this.displayPageText = text; },
  restoreReaderTypographyOffsetIfAvailable: () => false, finishReaderInitialOpening() {},
  isReaderContinuousScrollSurfaceActive: () => false, scheduleTtsFocusSyncAfterPagination() {},
  readerPaginationCache: new Map(), buildReaderPaginationCacheKey: () => 'key' });
handoff.publishCurrentReaderPagination({ source: '正文', pages: ['measured'], starts: [0], ends: [2], complete: true });
assert.equal(handoff.currentPageText, 'measured', 'a ready cross-chapter counter must not retain the loading leaf');
assert.equal(handoff.displayPageText, 'measured');
let nativePage = null;
Object.assign(handoff, { readerV2SurfaceGeneration: 0, readerV2Page: () => nativePage });
const pendingHost = handoff.currentReaderV2ChapterSurfaceKeys(1)[0];
nativePage = {};
const nativeHost = handoff.currentReaderV2ChapterSurfaceKeys(2)[0];
assert.notEqual(nativeHost, pendingHost, 'the native page must replace the retained loading branch');
assert.equal(handoff.currentReaderV2ChapterSurfaceKeys(3)[0], nativeHost,
  'later render publications preserve the measured native host');

// 开书跳到第 40 页：离得远的页只定断页，到了先补好眼前几页再发布，其余从近到远在后台补。
{
  timers.length = 0;
  const { reader, result } = harness();
  const order = [], breaksOnly = [], pages = [];
  result.pages = []; result.ends = []; result.v2Session.pageSet.pages = pages;
  context.ReaderPaginationIndex = { farFrom: (state, page, _offset, margin) =>
    state.ends.length > 0 && Math.abs(page - state.ends.length) > margin };
  context.ReaderV2Paginator = { yieldToEventLoop: async () => {}, fillPageAsync: async (session, index) => {
    assert.equal(session, result.v2Session); assert.equal(pages[index].deferred, true, 'a page is filled once');
    pages[index] = { deferred: false }; order.push(index); return true;
  } };
  context.ReaderOpenTrace = { mark() {} };
  context.READER_RESTORE_SYNC_BURST_MS = 96; context.READER_RESTORE_BATCH_GAP_MS = 4;
  context.READER_RESTORE_PUBLISH_INTERVAL_MS = 400;
  Object.assign(reader, { readerInitialPageReady: false, pendingRestorePageIndex: 40, shelfOpenAnimating: false,
    isReaderPaginationInteractionBusy: () => reader.touching === true, isReaderPageMotionActive: () => false,
    normalizeReaderSpreadPageIndex: index => index, isReaderPageTurnMotionActive: () => false,
    waitReaderScrollIdleSlot: async () => {} });
  reader.appendReaderPaginationBatch = async (_result, _chapter, _max, _budget, _valid, _sync, defer) => {
    breaksOnly.push(defer); pages.push({ deferred: defer }); result.pages.push('p'); result.ends.push(pages.length);
    result.complete = pages.length === 45;
  };
  let visibleAtPublish = null;
  reader.publishCurrentReaderPagination = () => {
    if (visibleAtPublish === null) visibleAtPublish = [39, 40].map(index => pages[index].deferred);
    reader.currentPageIndex = 40; reader.readerInitialPageReady = true;
  };
  const drain = async (until) => {
    for (let step = 0; step < 400 && !until(); step++) {
      const next = timers.shift();
      if (next) await next();
      for (let tick = 0; tick < 8; tick++) await Promise.resolve();
    }
    assert(until(), 'the worker makes progress');
  };
  reader.scheduleReaderPaginationCompletion(0, 'key', result);
  await drain(() => reader.readerInitialPageReady);
  assert.equal(breaksOnly[0], false, 'the first page is built');
  assert.equal(breaksOnly.filter(Boolean).length, 37);
  assert.deepEqual(visibleAtPublish, [false, false], 'the restored page and the one before it are ready to paint');
  reader.touching = true;
  const before = order.length;
  for (let step = 0; step < 6; step++) { await timers.shift()?.(); await Promise.resolve(); await Promise.resolve(); }
  assert.equal(order.length, before, 'filling waits while the reader is being touched');
  reader.touching = false;
  await drain(() => pages.every(page => !page.deferred));
  assert.deepEqual(order, [...order].sort((a, b) => b - a), 'pages are filled from the current page outwards');
  assert.equal(order.length, 37);
  await drain(() => reader.readerDeferredFillSessions.size === 0);
}

// 视口短暂变成 B（小窗、分屏、折叠屏展开的过渡尺寸）又变回 A：正文按当前视口取排版，已发布的页数必须是同一份，
// 否则 A 的末页之后会多出 B 的几页旧断页，看起来像本章又重复了一遍。
{
  const reflowNames = ['getOrCreateReaderPagination', 'getCachedReaderPagination', 'applyReaderPaginationResult',
    'scheduleReaderPaginationCompletion', 'publishCurrentReaderPagination', 'suspendReaderPaginationWork',
    'resumeReaderPaginationWorkAfterPageShow', 'resumeCurrentReaderPaginationCompletion', 'buildReaderTargetPages',
    'fillDeferredReaderPages', 'nearestReaderRecolorPage', 'stopSupersededReaderPagination',
    'isReaderPaginationPublished', 'repaintReaderAfterRelayout'];
  context.READER_CURRENT_PAGINATION_AHEAD_PAGE_COUNT = 4;
  const Reflow = vm.runInContext(stripTypeScriptTypes(`class Reflow { ${reflowNames.map(method).join('\n')} }; Reflow`,
    { mode: 'strip' }), context);
  const body = '正'.repeat(40);
  const pageLength = { A: 10, B: 5 };
  const create = () => {
    timers.length = 0;
    const reader = new Reflow();
    Object.assign(reader, { viewport: 'A', currentChapterIndex: 0, currentPageIndex: 0, bookUrl: '',
      pagedContentText: '', contentPages: [], contentPageStarts: [], contentPageEnds: [], currentPageText: '',
      readerPagedBoundaryPlaceholder: false,
      displayPageText: '', displayPageChapterIndex: 0, readerPageVisible: true, readerInitialPageReady: true,
      readerPaginationWorkSerial: 0, readerPaginationScheduledResult: null, readerPaginationScheduledSerial: -1,
      readerPaginationRequiredPageCount: 0, readerPaginationCache: new Map(), readerDeferredFillSessions: new Set(),
      adjacentPaginationPreloadSerial: 0, previousPaginationPreloadSerial: 0, readerEntryAlive: true,
      pendingRestorePageIndex: -1, readerTypographyRestoreOffset: -1, isPageTurning: false, readerPanActive: false,
      readerTouchActive: false, pageSlideDirection: 0, pageTurnAnimating: false, readerRelayoutRepaintPending: false,
      readerV2SurfaceGeneration: 0, pageTurnQueue: { hasPendingForward: () => false, pendingCount: () => 0 },
      buildReaderPaginationCacheKey: (chapter) => `${chapter}_${reader.viewport}`,
      createIncrementalReaderPagination: (text) => ({ source: text, pages: [], starts: [], ends: [], complete: false,
        size: pageLength[reader.viewport], v2Session: { pageSet: { pages: [] } } }),
      appendReaderPaginationBatch: async (result) => {
        if (result.complete) return;
        now += 5;
        const start = result.pages.length * result.size;
        result.pages.push(result.source.slice(start, start + result.size));
        result.starts.push(start); result.ends.push(start + result.size);
        result.complete = start + result.size >= result.source.length;
      },
      hasPagedReaderArea: () => true, usesReaderContinuousV2: () => false, isReaderImageOnlySource: () => false,
      isReaderPaginationInteractionBusy: () => false, isReaderPageMotionActive: () => false, isTtsSpeaking: false,
      isReaderContinuousScrollSurfaceActive: () => false, isLandscapeDoublePageActive: () => false,
      getReaderPageTurnStep: () => 1, normalizeReaderSpreadPageIndex: index => index,
      getPageTurnLoadingText: () => '正在加载', restorePendingPageIndex() {},
      getCurrentPageStartOffset: () => reader.contentPageStarts[reader.currentPageIndex] ?? 0,
      restoreReaderTypographyOffsetIfAvailable() {
        const offset = this.readerTypographyRestoreOffset;
        if (offset < 0) return false;
        this.currentPageIndex = this.contentPageEnds.findIndex(end => end > offset);
        this.readerTypographyRestoreOffset = -1;
        return true;
      },
      setCurrentPageText(text) { this.currentPageText = text; this.displayPageText = text; } });
    for (const name of ['armReaderRestoreWatchdog', 'updateReaderComicPaginationProgress', 'persistReaderPagination',
      'lookupPersistedReaderPageCount', 'startShelfOpeningAfterContent', 'finishReaderInitialOpening',
      'refreshReaderTextRender', 'scheduleTtsFocusSyncAfterPagination', 'syncReaderComicPageDataSource',
      'scheduleReaderComicScrollRestore', 'runQueuedPageTurnLater', 'forceCurrentReaderPageRender',
      'refreshCurrentReaderV2RetainedPages', 'preloadReaderContentLater']) reader[name] = () => {};
    reader.resize = (viewport) => {
      if (reader.contentPages.length > 0) reader.readerTypographyRestoreOffset = reader.getCurrentPageStartOffset();
      reader.viewport = viewport;
      reader.applyReaderPaginationResult(reader.getOrCreateReaderPagination(0, body), body);
    };
    reader.settle = async (limit = 60) => {
      for (let step = 0; step < limit && timers.length > 0; step++) await timers.shift()();
    };
    // 页面上画的是当前视口的那份排版；页数与断页都得是它。
    reader.assertInStep = (message) => {
      const drawn = reader.readerPaginationCache.get(`0_${reader.viewport}`);
      assert.equal(drawn.complete, true, message);
      assert.deepEqual([...reader.contentPages], [...drawn.pages], message);
      assert.deepEqual([...reader.contentPageEnds], [...drawn.ends], message);
    };
    return reader;
  };

  const bounce = create();
  bounce.resize('A'); await bounce.settle();
  assert.equal(bounce.contentPages.length, 4);
  bounce.currentPageIndex = 2;
  bounce.resize('B'); await bounce.settle(1);
  bounce.resize('A'); await bounce.settle();
  bounce.assertInStep('a viewport that came back must not end with the pages of the one in between');
  assert.equal(bounce.currentPageIndex, 2, 'the reading position survives the round trip');
  assert.equal(bounce.readerRelayoutRepaintPending, false, 'no repaint is left over for a later chapter');
  bounce.resize('B'); await bounce.settle();
  bounce.assertInStep('a stopped layout continues when its viewport returns');
  assert.equal(bounce.currentPageIndex, 4);

  // 排完那一刻手指还按着，发布在等松手；这时切到后台，回来要补上这次发布。
  const covered = create();
  covered.resize('B'); await covered.settle();
  covered.currentPageIndex = 6;
  covered.resize('A');
  covered.readerTouchActive = true;
  await covered.settle(20);
  assert.equal(covered.contentPages.length, 8, 'a finished layout waits for the finger to lift');
  covered.readerPageVisible = false; covered.suspendReaderPaginationWork(); covered.readerTouchActive = false;
  await covered.settle();
  covered.readerPageVisible = true; covered.resumeReaderPaginationWorkAfterPageShow();
  await covered.settle();
  covered.assertInStep('a layout finished before the page was hidden is published when it shows again');
  assert.equal(covered.currentPageIndex, 3);

  // 重排期间还在旧分页里往后翻，翻到了新分页没有的页码：发布时按那页页首换算，不能越界。
  const turning = create();
  turning.resize('B'); await turning.settle();
  turning.resize('A');
  turning.currentPageIndex = 7; turning.readerTypographyRestoreOffset = -1;
  await turning.settle();
  turning.assertInStep('turning during a relayout still ends on one page set');
  assert.equal(turning.currentPageIndex, 3);

  // 变成 B 的途中在章末点了下一页，这次翻页在等 B 排完；视口变回 A、B 的链停下后要接着翻，不能留到下一次点按连翻两页。
  const queued = create();
  queued.resize('A'); await queued.settle();
  queued.currentPageIndex = 3;
  queued.resize('B'); await queued.settle(1);
  let waiting = true;
  let resumed = 0;
  queued.pageTurnQueue = { hasPendingForward: () => waiting, pendingCount: () => waiting ? 1 : 0 };
  queued.runQueuedPageTurnLater = () => {
    queued.assertInStep('the queued turn runs on the page set being drawn');
    waiting = false;
    resumed++;
  };
  queued.resize('A'); await queued.settle();
  assert.equal(resumed, 1, 'a turn waiting for a superseded layout still runs');

  // 换成别的视口的结果即使走到发布这一步，也不能盖掉正在画的那份。
  const guarded = create();
  guarded.resize('A'); await guarded.settle();
  guarded.publishCurrentReaderPagination({ source: body, pages: ['x'], starts: [0], ends: [40], complete: true });
  guarded.assertInStep('only the page set being drawn can be published');
}
console.log('PASS: single async pagination owner, starvation avoidance, stale-work rejection, atomic publication, chapter text handoff and pure page queries');
