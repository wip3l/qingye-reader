// 换翻页方式（上下滑动 / 横向滑动 / 滚动阅读）后停在原来读到的地方：滚动阅读按正文块排，翻页按屏排，页码不通用。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(source.replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, ''));
const reader = readEtsModule('pages/ReadBook.ets');
function method(name) {
  const start = reader.search(new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm'));
  assert.notEqual(start, -1, name);
  return reader.slice(start, reader.indexOf('\n  }', start) + 4);
}
const names = ['switchPageTurnMode', 'readerPageTurnSwitchOffset', 'readerAutoScrollSessionOffset',
  'getReaderStableReflowOffset', 'getCurrentPageStartOffset', 'findPageIndexByOffset', 'restorePendingPageIndex',
  'restoreReaderTypographyOffsetIfAvailable', 'isReaderFrontPageShown', 'readerFrontPageCount',
  'isReaderNovelContinuousScrollModeActive', 'usesReaderContinuousV2', 'stopReaderAutoScroll', 'shouldRenderTtsFocus'];
const sandbox = vm.createContext({
  console, getContext: () => ({}),
  ReaderSettingsStore: { PAGE_TURN_ANIMATION_3D: 4, PAGE_TURN_ANIMATION_STACK: 5,
    savePageTurnMode: async () => {}, savePageTurnAnimationType: async () => {}, savePageTurnAnimationSplit: async () => {} },
  ReaderScrollAnchor: class { chapterIndex = -1; chapterUrl = ''; pageIndex = 0; offset = 0; sourceIdentity = '';
    viewportOffsetVp = 0; layoutIdentity = ''; },
});
vm.runInContext(compile(readEtsModule('core/reader/ReaderPageOffsets.ts')) +
  '\nglobalThis.ReaderPageOffsets = ReaderPageOffsets;', sandbox);
vm.runInContext(`class Session {\n${compile(`class X {\n${names.map(method).join('\n')}\n}`)
  .replace(/^\s*class X \{/, '').replace(/\}\s*$/, '')}\n}\nglobalThis.Session = Session;`, sandbox);

const LENGTH = 5000;
const PAGE = 450;   // 翻页排版每屏的字数
const CHUNK = 1600; // 滚动阅读每块的字数
const ranges = size => {
  const starts = [];
  const ends = [];
  for (let at = 0; at < LENGTH; at += size) { starts.push(at); ends.push(Math.min(LENGTH, at + size)); }
  return { starts, ends };
};

/** front：第一章带书封扉页；deferred：排版要过一会儿才出来（publish() 时落地）。 */
function make({ mode, front = false, deferred = false, chapter = 3 }) {
  const p = new sandbox.Session();
  Object.assign(p, {
    readerPageTurnMode: mode, readerPageTurnAnimationType: 5, readerLandscapePageTurnAnimationType: 5,
    readerPageTurnAnimationSplit: false, currentChapterIndex: chapter, chapters: [0, 1, 2, 3].map(i => ({ url: `c${i}` })),
    content: 'x'.repeat(LENGTH), pagedContentText: 'x'.repeat(LENGTH), currentPageIndex: 0,
    pendingRestorePageIndex: -1, readerTypographyRestoreOffset: -1, readerProgressRestoreConfirmed: true,
    readerContinuousRestoreAnchor: null, readerContinuousAnchor: null, readerAutoScrollAnchor: -1,
    readerAutoScrollActive: false, readerAutoScrollBlindsSession: false, readerV2TtsSourceStart: -1,
    isTtsSpeaking: false, mirroredTtsFocusActive: false, readerPageVisible: true,
    visibleOffset: -1, scrolledTo: -1, saves: [], reflows: 0,
    readerFrontPageSpecFor: index => front && index === 0 ? {} : null,
    isReaderComicModeActive: () => false, isReaderComicPagedMode: () => false,
    normalizeReaderSpreadPageIndex: index => index, readerContinuousSourceIdentity: () => 'same',
    getPageStartOffset: index => sandbox.ReaderPageOffsets.startOf(p.contentPageStarts, index),
    readerContinuousV2FirstVisibleSourceOffset: () => p.visibleOffset, captureReaderContinuousAnchor() {},
    pauseReaderAutoScroll() {}, resetReaderBlinds() {}, flushReaderAutoScrollSpeed() {}, resetSlidePageEffect() {},
    reflowReaderAutoScrollMode: () => { p.reflows++; },
    setReaderTextSelectionActive() {}, setCurrentPageText() {}, startShelfOpeningAfterContent() {},
    finishReaderInitialOpening() {}, saveReadConfig() {},
    stopTtsReading: () => { p.isTtsSpeaking = false; p.readerV2TtsSourceStart = -1; },
    saveReadingProgress: () => { p.saves.push(p.getCurrentPageStartOffset()); },
    layout() {
      const continuous = p.isReaderNovelContinuousScrollModeActive();
      const { starts, ends } = ranges(continuous ? CHUNK : PAGE);
      if (p.readerFrontPageCount(p.currentChapterIndex) > 0) { starts.unshift(0); ends.unshift(0); }
      p.contentPageStarts = starts; p.contentPageEnds = ends; p.contentPages = starts.map(() => 'page');
    },
    publish() {
      if (!p.usesReaderContinuousV2()) { p.readerContinuousAnchor = null; p.readerContinuousRestoreAnchor = null; }
      p.layout();
      p.restorePendingPageIndex(true);
      p.restoreReaderTypographyOffsetIfAvailable(true);
      if (p.usesReaderContinuousV2()) {
        // 列表按锚点滚到那一行；没有锚点时停在本块开头。
        p.visibleOffset = p.readerContinuousRestoreAnchor?.offset ?? p.getCurrentPageStartOffset();
        p.readerContinuousRestoreAnchor = null;
      }
    },
    paginateContent: () => { if (!deferred) p.publish(); },
  });
  p.layout();
  return p;
}
const pageOf = p => p.contentPageStarts[p.currentPageIndex];

// 横向滑动第 9 页 → 滚动阅读：停在那一页的第一行；再换回来还是第 9 页。
let p = make({ mode: 2 });
p.currentPageIndex = 8;
p.switchPageTurnMode(3);
assert.equal(p.visibleOffset, 8 * PAGE);
assert.equal(p.currentPageIndex, Math.floor(8 * PAGE / CHUNK), '滚动阅读的当前块跟着位置走');
p.switchPageTurnMode(2);
assert.equal(p.currentPageIndex, 8, '来回换一次页码不变');
assert.equal(p.saves.length, 2);

// 滚动阅读停在一块中间：换过去是含这一行的那一页，不是这一块的开头。
p = make({ mode: 3 });
p.currentPageIndex = 2;
p.visibleOffset = 4100;
p.switchPageTurnMode(2);
assert.ok(pageOf(p) <= 4100 && 4100 < p.contentPageEnds[p.currentPageIndex]);

// 上下滑动与横向滑动分页相同，停在同一页。
p = make({ mode: 0 });
p.currentPageIndex = 5;
p.switchPageTurnMode(2);
assert.equal(p.currentPageIndex, 5);

// 选中的还是原来的方式：什么都不动。
p.switchPageTurnMode(2);
assert.equal(p.currentPageIndex, 5);
assert.equal(p.saves.length, 1);

// 排版还没出来时不保存（页码对应的是旧排版），连着再换一次也不丢位置。
p = make({ mode: 3, deferred: true });
p.currentPageIndex = 2;
p.visibleOffset = 4100;
p.switchPageTurnMode(2);
assert.deepEqual(p.saves, []);
p.visibleOffset = 0;
p.switchPageTurnMode(0);
p.switchPageTurnMode(3);
p.publish();
assert.equal(p.visibleOffset, 4100);

// 书封扉页：翻页时停在扉页上换过去仍从扉页开始；停在第一章正文第一页时不会退回扉页。
for (const [from, page, to, expected] of [[2, 0, 0, 0], [2, 1, 0, 1], [2, 4, 0, 4]]) {
  p = make({ mode: from, front: true, chapter: 0 });
  p.currentPageIndex = page;
  p.switchPageTurnMode(to);
  assert.equal(p.currentPageIndex, expected, `扉页 ${from}→${to} 第 ${page} 页`);
}
p = make({ mode: 2, front: true, chapter: 0 });
p.switchPageTurnMode(3);
assert.equal(p.readerTypographyRestoreOffset, -1, '从扉页换到滚动阅读停在最顶上，不按正文第一行对齐');
p.visibleOffset = 0;
p.switchPageTurnMode(2);
assert.equal(p.currentPageIndex, 0, '滚动阅读停在开头时换过去是扉页');
p.switchPageTurnMode(3);
p.visibleOffset = 1000;
p.switchPageTurnMode(2);
assert.equal(p.currentPageIndex, 1 + Math.floor(1000 / PAGE));

// 正在朗读但已经翻到别处看：朗读停下，留在正看的这一页。
p = make({ mode: 2 });
p.currentPageIndex = 6;
p.isTtsSpeaking = true;
p.readerV2TtsSourceStart = 100;
p.switchPageTurnMode(3);
assert.equal(p.visibleOffset, 6 * PAGE);

// 横向滑动里开着自动滚动（临时用滚动排版）时换方式：按滚到的位置恢复，只重排一次。
p = make({ mode: 2 });
p.readerAutoScrollActive = true;
p.layout();
p.currentPageIndex = 1;
p.visibleOffset = 2900;
p.switchPageTurnMode(0);
assert.equal(p.readerAutoScrollActive, false);
assert.equal(p.currentPageIndex, Math.floor(2900 / PAGE));
assert.equal(p.reflows, 0);

console.log('reader page turn mode switch checks passed');
