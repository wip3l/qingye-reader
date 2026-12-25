import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

// 系统“隔空滑动屏幕”只给应用一次模拟的竖滑，认不出来就不翻页，认错了会和下拉书签、拖动翻页抢。
// 前半段查识别本身，后半段取阅读页真正的触摸、滑动处理函数，按两种先后顺序各走一遍。
const strip = text => stripTypeScriptTypes(text, { mode: 'strip' });
const TouchType = { Down: 0, Up: 1, Move: 2, Cancel: 3 };
const context = vm.createContext({ console, TouchType });
vm.runInContext(strip(readEtsModule('core/reader/ReaderAirSwipe.ets').replace(/^export /gm, '')) +
  '\nglobalThis.ReaderAirSwipe = ReaderAirSwipe;', context);
const { ReaderAirSwipe } = context;

const touch = (type, x, y, ms, fingers = 1) => {
  const point = { id: 0, x, y, windowX: x, windowY: y };
  const touches = type === TouchType.Up ? [] : Array.from({ length: fingers }, () => point);
  return { type, timestamp: ms * 1e6, touches, changedTouches: [point] };
};
/** path 是 [x, y, ms] 的列表，首尾是按下和抬起。 */
const stream = path => path.map(([x, y, ms], index) => touch(index === 0 ? TouchType.Down :
  (index === path.length - 1 ? TouchType.Up : TouchType.Move), x, y, ms));
const line = (x0, y0, x1, y1, duration, steps = 20) => Array.from({ length: steps + 2 }, (_, i) => {
  const t = i / (steps + 1);
  return [x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 1000 + duration * t];
});
const recognize = (path, enabled = true) => {
  const swipe = new ReaderAirSwipe();
  return stream(path).reduce((result, event) => swipe.observe(event, enabled) || result, 0);
};

// 真机日志里的一次下滑：1140×2442 的屏上 x 一直是 969，y 从 854 到 1709，用时约 310 毫秒（密度 3）。
assert.equal(recognize(line(969 / 3, 854 / 3, 969 / 3, 1709 / 3, 310, 43)), -1, '下滑是上一页');
assert.equal(recognize(line(969 / 3, 1709 / 3, 969 / 3, 854 / 3, 310, 43)), 1, '上滑是下一页');
assert.equal(recognize(line(600, 126, 600, 252, 310)), -1, '横屏屏高小，也够得着');
assert.equal(recognize(line(800, 900, 800, 450, 700, 90)), 1, '大屏平板走得久一些');
assert.equal(recognize(line(323, 285, 323, 570, 310), false), 0, '不该接管时不认');
assert.equal(recognize(line(323, 285, 324, 570, 310)), 0, '手指滑动会偏出去');
assert.equal(recognize(line(323, 285, 323, 570, 900)), 0, '慢慢往下拉是加书签');
assert.equal(recognize(line(323, 285, 323, 330, 200)), 0, '太短');
assert.equal(recognize([[323, 285, 1000], [323, 285, 1060]]), 0, '点按');
{
  const swipe = new ReaderAirSwipe();
  swipe.observe(touch(TouchType.Down, 100, 500, 0), true);
  swipe.observe(touch(TouchType.Move, 100, 400, 60), true);
  assert.equal(swipe.pending(0), true);
  assert.equal(swipe.pending(3), false, '滑动手势先报了横向位移');
  swipe.observe(touch(TouchType.Move, 100, 300, 90, 2), true);
  assert.equal(swipe.pending(0), false, '又落下一根手指');
  assert.equal(swipe.observe(touch(TouchType.Up, 100, 200, 120), true), 0);
}
{
  const swipe = new ReaderAirSwipe();
  for (const event of stream(line(100, 500, 100, 200, 300)).slice(0, -1)) swipe.observe(event, true);
  assert.equal(swipe.observe(touch(TouchType.Cancel, 100, 200, 300), true), 0, '系统取消的触摸不翻页');
}

// ---- 阅读页：真正的处理函数，只把画面相关的换成计数 ----
const page = readEtsModule('pages/ReadBook.ets');
const method = name => {
  const start = page.search(new RegExp(`^  (?:private )?${name}\\(`, 'm'));
  assert.ok(start >= 0, `找不到 ${name}`);
  return page.slice(start, page.indexOf('\n  }\n', start) + 5);
};
const methods = ['handleReaderAirSwipe', 'canHandleReaderAirSwipe', 'handleReaderTouch', 'handleReaderPanStart',
  'handleReaderPanUpdate', 'handleReaderPanEnd', 'handleReaderPanCancel', 'canHandleReaderPageTurnPan',
  'finishReaderHorizontalTouch', 'isBookmarkPullDirection', 'canHandleBookmarkPull', 'bookmarkPullCommitDistance',
  'canCommitBookmarkPull', 'updateBookmarkPullEffect', 'finishBookmarkPull', 'isReaderTouchMoved',
  'isReaderPageTurnCommitGesture', 'isPageTurnCommitOffset', 'commitReaderMove', 'getReaderPageTurnGestureOffset'];
const constants = page.match(/^const READER_PAN_INTENT_\w+.*;$/gm).join('\n');
vm.runInContext(strip(`${constants}
class Reader {
${methods.map(method).join('\n')}
}
globalThis.Reader = Reader;`), Object.assign(context, { Curve: {}, animateTo: (_options, run) => run(),
  ReaderRippleOrigin: class { constructor(x, y) { this.x = x; this.y = y; } } }));

function reader(overrides = {}) {
  const value = new context.Reader();
  const log = [];
  Object.assign(value, {
    log, showMenu: false, showToc: false, showSettings: false, chapters: [{}], readerTextSelectionUntil: 0,
    readerAirSwipe: new ReaderAirSwipe(), readerTapLayerGlobalX: 0, readerTapLayerGlobalY: 0, readerTapSlop: 12,
    readerPanIntent: 0, readerPanActive: false, readerPageTurnGestureCommitted: false, readerTouchActionMarker: '',
    readerInlineTouchActionMarker: '', readerAnnotationMode: '', isPageTurning: false, pageViewHeight: 800,
    readerQuickBookmarkEnabled: true, readerBookmarkPullStartDistance: 48, readerBookmarkPullDirectionRatio: 1.5,
    readerPageTurnDirectionRatio: 0.8, readerPageTurnCommitRatio: 0.1, readerPageTurnFlickRatio: 0.03,
    readerPageTurnFlickVelocity: 800, readerPageTurnCommitDistance: 18, bookmarkPullActive: false,
    bookmarkPullReady: false, marker: '', vertical: false, animated: true, selection: false, blinds: false, mode: 1,
    readerV2SurfaceTopOffset: () => 0, readerV2ActionAtLocalPoint: () => value.marker,
    deferReaderPaginationForInteraction() {}, updateReaderMenuAnchorByPoint() {}, releaseReaderCurlCorner() {},
    endReaderBlindsDrag() {}, beginReaderBlindsDrag() { log.push('blinds'); }, updateReaderBlindsDrag() {},
    captureReaderCurlStartRegion() {}, updateReaderCurlFinger() {}, refreshReaderScreenTimeout() {},
    beginReaderInteractiveAction() {}, isReaderInteractiveActionActive: () => false,
    openReaderSourceAction: () => log.push('action'), hasReaderTextSelection: () => value.selection,
    readerEffectivePageTurnMode: () => value.mode, isVerticalPageTurnAnimation: () => value.vertical,
    isPageTurnAnimationEnabled: () => value.animated, canDragReaderBlinds: () => value.blinds,
    getPageTurnWidth: () => 380, getPageTurnHeight: () => 800, updateSlidePageEffect: () => {},
    resetSlidePageEffect() {}, rollbackSlidePageEffect: () => log.push('rollback'),
    toggleCurrentPageBookmark: () => log.push('bookmark'), commitReaderTapByPoint: () => false,
    commitReaderVerticalMove: y => log.push(y < 0 ? 'drag-next' : 'drag-prev'),
    commitReaderHorizontalMove: x => log.push(x < 0 ? 'drag-next' : 'drag-prev'),
    turnNext: async () => { log.push('next'); }, turnPrev: async () => { log.push('prev'); },
  }, overrides);
  return value;
}

/** 走一遍触摸和滑动手势；panFirst 为 true 时滑动手势的回调都先到。 */
function play(value, path, panFirst) {
  const events = stream(path);
  const [x0, y0] = path[0];
  let started = false;
  events.forEach((event, index) => {
    const point = event.changedTouches[0];
    const gesture = { offsetX: point.x - x0, offsetY: point.y - y0, velocityX: 0, velocityY: 0 };
    const pan = () => {
      if (event.type === TouchType.Down) return;
      if (event.type === TouchType.Up) {
        if (started) value.handleReaderPanEnd(gesture);
        return;
      }
      if (!started && Math.hypot(gesture.offsetX, gesture.offsetY) < 12) return;
      if (!started) { started = true; value.handleReaderPanStart(gesture); }
      value.handleReaderPanUpdate(gesture);
    };
    if (panFirst) pan();
    value.handleReaderTouch(event);
    if (!panFirst) pan();
    assert.ok(index < events.length);
  });
  return value.log;
}

const airDown = line(323, 285, 323, 570, 310, 43);
const airUp = line(323, 570, 323, 285, 310, 43);
for (const panFirst of [false, true]) {
  for (const animated of [true, false]) {
    const tag = `panFirst=${panFirst} animated=${animated}`;
    const run = (path, overrides) => [...play(reader({ animated, ...overrides }), path, panFirst)];
    assert.deepEqual(run(airUp), ['next'], `上滑只翻一页 ${tag}`);
    assert.deepEqual(run(airDown), ['prev'], `下滑只翻一页，不误加书签 ${tag}`);
    assert.deepEqual(run(airUp, { marker: 'comment' }), ['next'], `起点正好在段评上也翻页，不打开段评 ${tag}`);
    assert.ok(!run(airUp, { selection: true }).includes('next'), `选着文字时不翻 ${tag}`);
    assert.ok(!run(airUp, { blinds: true }).includes('next'), `百叶窗里竖滑是拖阅读线 ${tag}`);
    // 手指的操作照旧：慢拉加书签、斜着快拉也加书签、横滑翻页。
    assert.deepEqual(run(line(200, 200, 203, 420, 700)), ['bookmark'], `下拉加书签 ${tag}`);
    assert.deepEqual(run(line(200, 200, 200, 420, 900)), ['bookmark'], `笔直但慢的下拉还是加书签 ${tag}`);
    assert.deepEqual(run(line(300, 400, 120, 410, 200)), ['drag-next'], `横滑翻页 ${tag}`);
  }
  // “上下滑动”翻页本来就认竖滑，只走原来那条路。
  assert.deepEqual([...play(reader({ vertical: true, mode: 0 }), airUp, panFirst)], ['drag-next']);
  // 同一页面上连着两次各翻一页。
  const twice = reader();
  play(twice, airUp, panFirst);
  play(twice, airUp, panFirst);
  assert.deepEqual([...twice.log], ['next', 'next']);
}
console.log('隔空滑动翻页检查通过');
