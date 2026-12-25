import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = path => fs.readFileSync(new URL(`../entry/src/main/ets/${path}`, import.meta.url), 'utf8');
function method(source, name) {
  const start = source.search(new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm'));
  assert.ok(start >= 0, name);
  return source.slice(start, source.indexOf('\n  }', start) + 4).replace('private ', '');
}
const coverOpeningSource = read('components/reader/ReaderShelfCoverOpening.ets');
const constants = [
  ...coverOpeningSource.split('\n').filter(line => line.startsWith('export const ')),
  ...[...coverOpeningSource.matchAll(/^export function [\s\S]*?\n}/gm)].map(match => match[0])
].join('\n').replaceAll('export ', '');
let now = 1000, sequence = 0;
const timers = new Map(), storage = new Map();
const context = vm.createContext({
  Date: { now: () => now }, console,
  AppStorage: { get: key => storage.get(key), setOrCreate: (key, value) => storage.set(key, value) },
  Curve: { Friction: 'friction', EaseInOut: 'easeInOut' },
  ReaderTtsFloatingSession: { isActive: () => false }, ShelfUpdateBadge: { VARIABLE: 'shelfHasUpdate', has: book => book.getVariable('shelfHasUpdate') === '1' },
  WatchRemoteBridge: { notifyChanged: () => {} },
  setTimeout: (callback, delay) => { timers.set(++sequence, { callback, at: now + delay }); return sequence; },
  clearTimeout: id => timers.delete(id)
});
vm.runInContext(stripTypeScriptTypes(constants), context);
assert.equal(context.shelfCoverCropAspect({ cropImage: true, boundsWidth: 100, boundsHeight: 140 }), 100 / 140,
  'cropped shelf covers keep their aspect while the page shrinks onto them');
assert.equal(context.shelfCoverCropAspect({ cropImage: false, boundsWidth: 100, boundsHeight: 140 }), 0,
  'stretched shelf covers stay stretched');
function hostFor(source, names) {
  return vm.runInContext(stripTypeScriptTypes(`({${names.map(name => method(source, name)).join(',')}})`), context);
}
function advance(ms) {
  now += ms;
  for (const [id, timer] of [...timers]) {
    if (timer.at <= now) { timers.delete(id); timer.callback(); }
  }
}

for (const page of ['ReadBook', 'PdfReadBook']) {
  const source = read(`pages/${page}.ets`);
  const host = hostFor(source, ['closeShelfCover']);
  let animation;
  Object.assign(host, {
    shelfOpeningCover: {},
    getUIContext: () => ({ animateTo: (options, change) => { animation = options; change(); } })
  });
  let closed = false;
  const pending = host.closeShelfCover().then(() => { closed = true; });
  advance(1000); await Promise.resolve();
  assert.equal(closed, false, `${page}: elapsed time cannot substitute for the actual last frame`);
  assert.equal(animation.expectedFrameRateRange.expected, 120);
  animation.onFinish(); await pending;
  assert.equal(closed, true);
  host.shelfOpeningCover = null;
  await host.closeShelfCover();

  const exit = method(source, page === 'ReadBook' ? 'exitReaderPage' : 'close');
  const wait = exit.indexOf(page === 'ReadBook' ? 'await shelfCoverClosed' : 'await coverClosed');
  assert.ok(wait >= 0 && wait < exit.indexOf("'shelfBookCloseAnimationNonce'"),
    `${page}: shelf return countdown starts after the cover finishes`);

  // Closing onto the cover's current shelf position: the page shrinks itself while the cover closes, over a snapshot
  // of the home page (a covered router page is not rendered); no shared transition and the frame stays visible.
  // Without a position or a snapshot the old close-then-fly path remains.
  assert.match(exit, /ShelfCoverLocator\.locate\(this\.bookUrl\)/, `${page}: asks the shelf where the cover is now`);
  assert.match(exit, /const backdrop = closeTarget \? await ShelfCoverLocator\.backdrop\(\) : null;/, `${page}: snapshots the shelf only with a target`);
  assert.match(exit, /this\.shelfSharedCoverId = detachedShelfSharedCoverId\(this\.shelfSharedCoverId\);\s*this\.shelfMotionBackdrop = backdrop;/, `${page}: backdrop replaces the shared transition`);
  assert.match(exit, /this\.shelfMotionBackdrop = backdrop;[\s\S]*?await ReaderRenderFrame\.wait\(this\.getUIContext\(\)\);/,
    `${page}: the backdrop gets a frame before the page starts shrinking`);
  assert.match(exit, /if \(selfClose\) \{[\s\S]*?this\.shelfMotionBackdropHandedOff = true;\s*AppStorage\.setOrCreate<image\.PixelMap \| null>\('shelfReturnBackdrop', this\.shelfMotionBackdrop\);[\s\S]*?\} else \{[\s\S]*?this\.shelfCoverFrameVisible = false;/,
    `${page}: the backdrop is handed to the home page on landing, the frame hidden only for the shared transition`);
  const closer = hostFor(source, ['closeIntoShelfCover']);
  let closeAnimation;
  Object.assign(closer, { getUIContext: () => ({ animateTo: (options, change) => { closeAnimation = options; change(); } }) });
  const target = { boundsX: 40, boundsY: 300, boundsWidth: 90, boundsHeight: 120, windowWidth: 360, windowHeight: 800 };
  let landed = false;
  const landing = closer.closeIntoShelfCover(target).then(() => { landed = true; });
  assert.equal(closeAnimation.duration, 500, `${page}: closing takes as long as opening`);
  assert.equal(closer.shelfOpenScaleX, 0.25); assert.equal(closer.shelfOpenScaleY, 0.15);
  assert.equal(closer.shelfOpenTranslateX, 40); assert.equal(closer.shelfOpenTranslateY, 300);
  assert.equal(closer.shelfCoverAngle, 0); assert.equal(closer.shelfCoverScaleX, 1); assert.equal(closer.shelfCoverFillImage, true);
  assert.equal(closer.shelfCoverVisible, true);
  assert.ok(storage.get('shelfBookMotionUntil') >= now + 500, `${page}: shelf refresh waits for the landing`);
  advance(1000); await Promise.resolve();
  assert.equal(landed, false); closeAnimation.onFinish(); await landing; assert.equal(landed, true);
  // A leaning shelf book hands over the block its cover really occupies plus its lean: the page shrinks onto that
  // block and turns by the same angle about its top-left corner, so nothing jumps when the shelf takes over.
  const leanCloser = hostFor(source, ['closeIntoShelfCover']);
  Object.assign(leanCloser, { shelfOpenLean: 0, getUIContext: () => ({ animateTo: (_options, change) => change() }) });
  leanCloser.closeIntoShelfCover({ ...target, lean: 4, coverAspect: 0.735, cropImage: true });
  assert.equal(leanCloser.shelfOpenLean, 4, `${page}: lands at the book's lean`);
  assert.equal(leanCloser.shelfOpenScaleX, 0.25); assert.equal(leanCloser.shelfOpenTranslateX, 40);
  assert.equal(leanCloser.shelfCoverCropAspect, 0.735, `${page}: the cover picture is cropped as on the unturned cover`);
  assert.equal(closer.shelfOpenLean, 0, `${page}: upright covers do not turn`);
  assert.match(source, /\.translate\(\{ x: this\.shelfOpenTranslateX, y: this\.shelfOpenTranslateY \}\)\s*\.rotate\(\{ angle: this\.shelfOpenLean, centerX: 0, centerY: 0 \}\)/,
    `${page}: the lean turns the scaled page about its top-left corner`);
  const build = source.slice(source.indexOf('  build() {'), source.indexOf('  build() {') + 400);
  assert.match(build, /if \(this\.shelfMotionBackdrop\) \{\s*Image\(this\.shelfMotionBackdrop\)/, `${page}: the backdrop sits outside the scaled page root`);
}

// The home page keeps the handed-over backdrop on top until the return refresh has drawn, at most 1.5 s.
const home = hostFor(read('pages/Index.ets'),
  ['onShelfReturnBackdropChanged', 'onShelfReturnRefreshed', 'armShelfReturnBackdropDrop', 'dropShelfReturnBackdropNow']);
let backdropReleases = 0;
const handedBackdrop = { release() { backdropReleases++; return Promise.resolve(); } };
Object.assign(home, { shelfReturnBackdrop: handedBackdrop, shelfReturnBackdropShown: false, shelfReturnBackdropTimer: -1 });
home.onShelfReturnBackdropChanged();
assert.equal(home.shelfReturnBackdropShown, true, 'the backdrop covers the home page as soon as it arrives');
advance(1000); assert.equal(home.shelfReturnBackdropShown, true, 'still covering while the refresh is pending');
home.onShelfReturnRefreshed();
advance(100); assert.equal(home.shelfReturnBackdropShown, true, 'two frames for the refreshed shelf to draw');
advance(50); assert.equal(home.shelfReturnBackdropShown, false, 'uncovered after the refresh has drawn');
assert.equal(home.shelfReturnBackdrop, null); assert.equal(backdropReleases, 0, 'the frame that may still draw it gets to finish first');
advance(200); assert.equal(backdropReleases, 1, 'the backdrop is released once');
Object.assign(home, { shelfReturnBackdrop: handedBackdrop, shelfReturnBackdropShown: false });
home.onShelfReturnBackdropChanged(); advance(1500);
assert.equal(home.shelfReturnBackdropShown, false, 'a refresh that never reports still uncovers after 1.5 s');
// 书柜里转正的书自己接住了封面：截图里书还插在架上，一帧都不能盖上去。
storage.set('shelfReturnSelfDrawn', true);
Object.assign(home, { shelfReturnBackdrop: handedBackdrop, shelfReturnBackdropShown: false });
home.onShelfReturnBackdropChanged(); home.onShelfReturnRefreshed();
assert.equal(home.shelfReturnBackdropShown, false, 'a shelf that draws the landing itself is never covered');
assert.equal(home.shelfReturnBackdropTimer, -1);
storage.delete('shelfReturnSelfDrawn');
// A finger on the home page uncovers it at once, so a category swipe is not performed under a still picture.
Object.assign(home, { shelfReturnBackdrop: handedBackdrop, shelfReturnBackdropShown: false });
home.onShelfReturnBackdropChanged(); home.dropShelfReturnBackdropNow();
assert.equal(home.shelfReturnBackdropShown, false, 'touch-down uncovers the home page immediately');
assert.equal(home.shelfReturnBackdropTimer, -1, 'touch-down cancels the fallback timer');
home.dropShelfReturnBackdropNow();
advance(200); assert.equal(backdropReleases, 3, 'each hand-over releases its backdrop exactly once');
assert.match(read('pages/Index.ets'), /TouchType\.Down && this\.shelfReturnBackdropShown\) this\.dropShelfReturnBackdropNow\(\)/,
  'the home root uncovers on touch-down');
assert.match(read('components/home/BookshelfPage.ets'), /\.finally\(\(\): void => \{\s*\/\/[^\n]*\n\s*AppStorage\.setOrCreate<number>\('shelfReturnRefreshNonce', Date\.now\(\)\);/,
  'the shelf reports the return refresh whether it succeeded or failed');

// The shelf registers a locator while mounted; readers get null when nothing is mounted or the bounds are unusable.
const locatorSource = read('utils/ShelfCoverLocator.ets').replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
const Locator = vm.runInContext(stripTypeScriptTypes(locatorSource) + '\nShelfCoverLocator', context);
assert.equal(Locator.locate('u'), null, 'no shelf mounted');
const good = { boundsX: 1, boundsY: 2, boundsWidth: 90, boundsHeight: 120, windowWidth: 360, windowHeight: 800 };
const measure = (url) => url === 'u' ? good : { boundsX: 0, boundsY: 0, boundsWidth: 0, boundsHeight: 0, windowWidth: 360, windowHeight: 800 };
Locator.register(measure);
assert.equal(Locator.locate('u'), good);
assert.equal(Locator.locate('other'), null, 'unmeasured covers are not usable');
Locator.unregister(() => null); assert.equal(Locator.locate('u'), good, 'another function cannot unregister the shelf');
Locator.unregister(measure); assert.equal(Locator.locate('u'), null);
const shelfPicture = {};
Locator.register(measure, async () => shelfPicture);
assert.equal(await Locator.backdrop(), shelfPicture, 'the home-page snapshot comes through the locator');
Locator.register(measure, async () => { throw new Error('offscreen capture refused'); });
assert.equal(await Locator.backdrop(), null, 'a refused snapshot yields null instead of throwing');
Locator.unregister(measure); assert.equal(await Locator.backdrop(), null, 'no snapshot once the shelf is gone');
const shelfPageSource = read('components/home/BookshelfPage.ets');
assert.match(shelfPageSource,
  /ShelfCoverLocator\.register\(this\.shelfCoverLocate, this\.shelfBackdropSnapshot, this\.shelfCoverLookup\)/,
  'the shelf registers its locator, home-page snapshot and cover lookup on appear');
// 阅读页扉页问书架这本书现在显示哪张封面：书架没挂载或抛错时为 null，挂载时原样转交。
assert.equal(Locator.look('book-a'), null, 'no cover lookup once the shelf is gone');
const shownCover = { cover: '/covers/a.jpg', frame: '' };
Locator.register(measure, null, (bookUrl) => bookUrl === 'book-a' ? shownCover : null);
assert.equal(Locator.look('book-a'), shownCover, 'the shelf cover comes through the lookup');
assert.equal(Locator.look('book-b'), null, 'a book not on the shelf has no shelf cover');
Locator.register(measure, null, () => { throw new Error('gone'); });
assert.equal(Locator.look('book-a'), null, 'a throwing lookup yields null');
Locator.unregister(measure);
assert.equal(Locator.look('book-a'), null, 'unregistering clears the lookup');
assert.match(shelfPageSource, /ShelfCoverLocator\.unregister\(this\.shelfCoverLocate\)/, 'the shelf unregisters on disappear');

const shelf = hostFor(read('components/home/BookshelfPage.ets'),
  ['shelfBookMotionDelay', 'scheduleLoadBooks', 'closeShelfBook', 'cancelShelfBookOpening']);
let refreshes = 0;
let heldReleases = 0;
context.BookshelfSortHelper = { releaseReadTimes: () => { heldReleases++; } };
context.BookshelfPage = { SHELF_RETURN_QUICK_REFRESH: 120 };
Object.assign(shelf, { loadTimer: -1, shelfBookReturnRefreshTimer: -1,
  loadBooks: () => { refreshes++; return Promise.resolve(); },
  playShelfReorder: () => { refreshes++; return Promise.resolve(); }, clearShelfReorderLayers() {},
  shelfCaseReturnUrl: '', shelfCasePulledUrl: '', shelfCasePreFaceUrl: '', clearShelfCaseReturn() { this.shelfCaseReturnUrl = ''; },
  // 书柜预先抽出的最近阅读：回到书架后重新抽出，与这里检查的刷新时机无关。
  restoreShelfCasePrePull() {},
  // 关书期间锁住书架滚动：同样与刷新时机无关。
  lockShelfReturnScroll() {}, unlockShelfReturnScroll() {} });
storage.set('shelfBookMotionUntil', now + 500);
shelf.scheduleLoadBooks();
advance(80); assert.equal(refreshes, 0, 'saving progress cannot rebuild the shelf during opening');
storage.set('shelfBookMotionUntil', now + 500);
advance(420); assert.equal(refreshes, 0, 'an actual animation start extends the initial estimate');
advance(80); assert.equal(refreshes, 1);

shelf.scheduleLoadBooks(); // Progress notification may arrive just before the return notification.
shelf.closeShelfBook('book');
advance(420); assert.equal(refreshes, 1, 'old refresh deadline was inside the 500 ms return flight');
shelf.scheduleLoadBooks(); // And another save can finish during the return flight.
advance(80); assert.equal(refreshes, 1, 'shared target stays stable through the last animation frame');
advance(60); assert.equal(refreshes, 2, 'coalesce progress notifications into one return refresh');
assert.equal(timers.size, 0);
shelf.closeShelfBook('book'); shelf.cancelShelfBookOpening();
advance(1000); assert.equal(refreshes, 2, 'leaving the shelf cancels the return refresh');
// A reader that shrank onto the cover itself hands over the shelf picture in the same turn; the return transition
// is instant then, so the refresh (and the move of a book whose place changed) follows soon after landing.
storage.set('shelfReturnBackdrop', {});
shelf.closeShelfBook('book');
advance(100); assert.equal(refreshes, 2, 'the handed-over picture still covers the first frames');
advance(30); assert.equal(refreshes, 3, 'refresh 120 ms after a self-drawn landing');
await Promise.resolve(); await Promise.resolve();
assert.equal(heldReleases > 0, true, 'the held reading time is released after the return refresh');
assert.equal(storage.get('shelfReturnRefreshNonce') > 0, true, 'the return refresh is always reported');
storage.delete('shelfReturnBackdrop');
// Bookcase layout: the reader landed on the pulled-out 3D book turned to face the reader. The refresh (and any
// move to a new place) waits until that book has turned back onto the shelf, however long the usual deadline is.
let caseReturnDone = null;
Object.assign(shelf, { shelfCaseReturnUrl: 'book', shelfCasePulledUrl: 'book',
  playShelfCaseReturn: (_bookUrl, done) => { caseReturnDone = done; } });
shelf.closeShelfBook('book');
advance(1000); assert.equal(refreshes, 3, 'the shelf is not rebuilt while the 3D book is still turning back');
caseReturnDone(); assert.equal(refreshes, 4, 'refresh once the book is back on the shelf');
// A book that was already pulled out in advance turns from facing the reader too, and the refresh waits for it the same way.
let preReturnDone = null;
Object.assign(shelf, { shelfCaseReturnUrl: 'book', shelfCasePulledUrl: '', shelfCasePreFaceUrl: 'book',
  playShelfCasePreReturn: (_bookUrl, done) => { preReturnDone = done; } });
shelf.closeShelfBook('book');
advance(1000); assert.equal(refreshes, 4, 'the shelf is not rebuilt while the pulled book is still turning');
preReturnDone(); assert.equal(refreshes, 5);
Object.assign(shelf, { shelfCaseReturnUrl: 'book', shelfCasePulledUrl: '', shelfCasePreFaceUrl: '' });
shelf.closeShelfBook('book');
assert.equal(shelf.shelfCaseReturnUrl, '', 'a hand-off that no longer holds is dropped');
shelf.cancelShelfBookOpening(); advance(1000);
await Promise.resolve(); await Promise.resolve();

const reader = hostFor(read('pages/ReadBook.ets'),
  ['isReaderPaginationInteractionBusy', 'isReaderPageMotionActive']);
Object.assign(reader, {
  pageTurnQueue: { hasPendingBackward: () => false, hasPendingForward: () => false, hasPending: () => false },
  pageSlideDirection: 0, readerComicBoundaryDirection: 0, pendingRestorePageIndex: -1,
  readerPaginationInteractionIdleUntil: 0, shelfOpenAnimating: true, readerInitialPageReady: false
});
assert.equal(reader.isReaderPaginationInteractionBusy(), false, 'opening must still produce the first readable page');
assert.equal(reader.isReaderPageMotionActive(), true, 'neighbor warmup yields while the book opens');
reader.readerInitialPageReady = true;
assert.equal(reader.isReaderPaginationInteractionBusy(), true, 'remaining pagination yields after the first page is ready');
reader.shelfOpenAnimating = false;
assert.equal(reader.isReaderPaginationInteractionBusy(), false, 'pagination resumes after opening');
reader.readerExiting = true;
assert.equal(reader.isReaderPageMotionActive(), true, 'background warmup also yields while closing');

// The body column is rasterized as one layer while the page scales from and back to the shelf cover; the rotating
// cover layer lives outside it so the cached layer survives every frame of the motion.
const readerSource = read('pages/ReadBook.ets');
const bodyStart = readerSource.search(/^      Column\(\) \{\r?\n        if \(!this\.shouldRenderPrimaryReaderContent\(\)\) \{/m);
assert.ok(bodyStart >= 0, 'body column');
const bodyColumn = readerSource.slice(bodyStart, readerSource.indexOf('// 页眉放在全屏层', bodyStart));
assert.match(bodyColumn, /\.renderGroup\(this\.shelfMotionRasterized\)/, 'the body column rasterizes during shelf motion');
assert.doesNotMatch(bodyColumn, /ReaderShelfCoverOpening\(/, 'the cover layer stays outside the rasterized body');
const motion = hostFor(readerSource, ['prepareShelfOpening', 'finishShelfOpening', 'dropShelfOpeningBackdrop']);
let openingBackdropReleases = 0;
const openingBackdrop = { release() { openingBackdropReleases++; return Promise.resolve(); } };
Object.assign(motion, {
  shelfOpeningCover: { boundsX: 10, boundsY: 20, boundsWidth: 90, boundsHeight: 120, windowWidth: 400, windowHeight: 800 },
  shelfSharedCoverId: 'cover', shelfMotionRasterized: false, shelfOpenStartTimer: -1, readerInitialOpening: true,
  readerExiting: false, shelfCoverAngle: 0, shelfPendingSharedCoverId: '',
  shelfMotionBackdrop: openingBackdrop, shelfMotionBackdropHandedOff: false
});
motion.prepareShelfOpening();
assert.equal(motion.shelfMotionRasterized, true, 'rasterized from the first scaled frame');
motion.finishShelfOpening();
assert.equal(motion.shelfMotionRasterized, false, 'ordinary reading draws the body directly again');
assert.equal(motion.shelfMotionBackdrop, null, 'the home snapshot behind the opening page goes once the motion ends');
assert.equal(openingBackdropReleases, 0, 'the frame that may still draw it gets to finish first');
advance(120); assert.equal(openingBackdropReleases, 1, 'the opening backdrop is released once');
motion.prepareShelfOpening(); motion.readerExiting = true; motion.finishShelfOpening();
assert.equal(motion.shelfMotionRasterized, true, 'leaving during the opening keeps the layer for the return flight');
assert.equal(motion.shelfOpenScaleX, 1, 'the rectangle path is back at full size once the opening ends');
motion.shelfOpeningCover.lean = -3;
motion.shelfOpenAnimating = false; motion.prepareShelfOpening();
assert.equal(motion.shelfOpenLean, -3, 'a leaning shelf book opens from its lean');
assert.equal(motion.shelfOpenScaleX, 90 / 400);
motion.finishShelfOpening(); assert.equal(motion.shelfOpenLean, 0, 'the page is upright after opening');

// The corners the landing block is derived from are where the shelf really draws the cover: the same points the cover matrix maps
// to, moved to the book's place in the window and leaned about the middle of the stage's bottom edge.
const mapped = [];
context.matrix4 = { identity: () => ({ setPolyToPoly(options) { mapped.push(options.dst); return this; } }) };
const perspectiveSource = read('utils/ShelfBookPerspective.ets').replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
const Perspective = vm.runInContext(stripTypeScriptTypes(perspectiveSource) + '\nShelfBookPerspective', context);
const turned = Perspective.shape(100, 136, 24, 0.2, 2);
assert.equal(turned.coverQuad.length, 8);
mapped[0].forEach((point, index) => {
  assert.ok(Math.abs(point.x / 2 + turned.coverX - turned.coverQuad[index * 2]) < 1e-9, 'corner x matches the cover matrix');
  assert.ok(Math.abs(point.y / 2 - turned.coverQuad[index * 2 + 1]) < 1e-9, 'corner y matches the cover matrix');
});
assert.ok(turned.coverQuad[1] > 0 && turned.coverQuad[3] === 0, 'the far (left) edge is shorter than the near one');
const upright = Perspective.coverQuadInWindow(turned, 140, 30, 200, 0);
assert.deepEqual(upright, turned.coverQuad.map((value, index) => value + (index % 2 === 0 ? 30 : 200)));
const leaning = Perspective.coverQuadInWindow(turned, 140, 30, 200, 5);
assert.ok(leaning[0] > upright[0] && leaning[2] > upright[2], 'a clockwise lean moves the top of the book to the right');
assert.ok(Math.abs(leaning[4] - upright[4]) < 1 && Math.abs(leaning[6] - upright[6]) < 1, 'the bottom stays near the pivot line');
assert.equal(Perspective.flat(100, 136, 0.06).coverQuad.length, 0, 'flat books keep the measured rectangle');
// The landing block: as wide as the turned cover, as tall as the mean of its two vertical edges, top-left corner
// where the leaning block's corner really is.
const block = Perspective.coverLanding(upright, 0);
assert.ok(Math.abs(block[0] - upright[0]) < 1e-9 && Math.abs(block[2] - (upright[2] - upright[0])) < 1e-9);
assert.ok(block[1] > upright[3] && block[1] < upright[1], 'between the tops of the far and near edges');
assert.ok(Math.abs(block[3] - ((upright[7] - upright[1]) + (upright[5] - upright[3])) / 2) < 1e-9);
const leanBlock = Perspective.coverLanding(leaning, 5);
assert.ok(Math.abs(leanBlock[2] - block[2]) < 1e-6 && Math.abs(leanBlock[3] - block[3]) < 1e-6, 'leaning keeps the size');
const rad = 5 * Math.PI / 180;
assert.ok(Math.abs(leanBlock[0] - ((leaning[0] + leaning[6]) / 2 + Math.sin(rad) * block[3] / 2)) < 1e-6 &&
  Math.abs(leanBlock[1] - ((leaning[1] + leaning[7]) / 2 - Math.cos(rad) * block[3] / 2)) < 1e-6,
  'the corner sits half a height up the leaning left edge');

// Bookcase: books pulled out in advance (or kept open) are drawn flat, the tapped one is the 3D book. Both must stop at the
// same place, so the flat projection is compared with the corners of the 3D book as its own pose() puts them.
const stageSource = read('utils/ShelfBook3dStage.ets').replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
const Stage = vm.runInContext(stripTypeScriptTypes(stageSource) + '\nShelfBook3dStage', context);
const rotate = (q, [x, y, z]) => {
  const tx = 2 * (q.y * z - q.z * y), ty = 2 * (q.z * x - q.x * z), tz = 2 * (q.x * y - q.y * x);
  return [x + q.w * tx + q.y * tz - q.z * ty, y + q.w * ty + q.z * tx - q.x * tz, z + q.w * tz + q.x * ty - q.y * tx];
};
// Corners of the 3D book on screen (vp, from the top left corner of its spine on the shelf).
const stageCorner = (lying, unit, thick, progress, point, face = 0) => {
  const view = Math.round(unit * (lying ? Stage.LIE_VIEW : Stage.STAND_VIEW)) / unit;
  const stage = new Stage();
  Object.assign(stage, { lying, thick: thick / unit, pivot: {} });
  stage.pose(progress, 0, lying ? Stage.LIE_LIFT / unit : Stage.standingLift(unit, view), face);
  const turned3d = rotate(stage.pivot.rotation, point);
  const { x, y, z } = stage.pivot.position;
  const distance = view / (2 * Math.tan(Stage.FOV * Math.PI / 360));
  const scale = distance / (distance - turned3d[2] - z);
  return [(lying ? unit : thick) / 2 + (turned3d[0] + x) * scale * unit,
    (lying ? thick : unit) / 2 - (turned3d[1] + y) * scale * unit];
};
const close = (actual, expected, slack, message) => assert.ok(Math.abs(actual - expected) <= slack,
  `${message}: ${actual.toFixed(2)} vs ${expected.toFixed(2)}`);
for (const [spine, height, aspect] of [[20, 108, 0.69], [27, 122, 0.75], [38, 138, 0.6]]) {
  for (const progress of [0, 0.4, 1]) {
    mapped.length = 0;
    const cover = Math.round(height * aspect), half = spine / height / 2;
    const flatBook = Perspective.pulled(spine, cover, height, progress, 1);
    const corner = point => stageCorner(false, height, spine, progress, point);
    const spineCorners = mapped[0];
    // The left outline of a round spine is its ridge once the book has turned.
    const ridge = corner([-Stage.spineBulge(spine / height), 0, 0])[0];
    [[[0, 0.5, -half], 0], [[0, 0.5, half], 1], [[0, -0.5, half], 2]].forEach(([point, index]) => {
      close(spineCorners[index].x, index === 0 ? Math.min(corner(point)[0], ridge) : corner(point)[0], 1, 'standing spine x');
      close(spineCorners[index].y, corner(point)[1], 0.01, 'standing spine y');
    });
    // The fourth corner of the sheared spine is clipped to where the 3D book has it.
    close(spineCorners[0].y + (height - flatBook.spineCut) * (spineCorners[2].y - spineCorners[1].y) / height,
      corner([0, -0.5, -half])[1], 0.01, 'standing spine clip');
    assert.equal(flatBook.coverShown, progress > 0);
    if (!flatBook.coverShown) continue;
    [[0, 0.5], [cover / height, 0.5], [cover / height, -0.5], [0, -0.5]].forEach(([x, y], index) => {
      const expected = corner([x, y, half]);
      close(flatBook.coverQuad[index * 2], expected[0], 2.5, 'standing cover x');
      close(flatBook.coverQuad[index * 2 + 1], expected[1], 0.01, 'standing cover y');
    });
    if (progress === 1) close(Math.max(flatBook.coverQuad[5], flatBook.coverQuad[7]), height, 2, 'the book rests on the board');
  }
  // Closing a book turns the flat drawing from facing the reader to pulled out: it follows the 3D book all the way, starts
  // exactly on the cover the reader page lands on, and the spine folds away behind the cover instead of flipping over.
  const cover = Math.round(height * aspect), half = spine / height / 2;
  for (const face of [0.25, 0.6, 0.9, 1]) {
    mapped.length = 0;
    const turned = Perspective.pulled(spine, cover, height, 1, 1, face);
    [[0, 0.5], [cover / height, 0.5], [cover / height, -0.5], [0, -0.5]].forEach(([x, y], index) => {
      const expected = stageCorner(false, height, spine, 1, [x, y, half], face);
      close(turned.coverQuad[index * 2], expected[0], 2.5, `cover x at face ${face}`);
      close(turned.coverQuad[index * 2 + 1], expected[1], 0.01, `cover y at face ${face}`);
    });
    assert.ok(mapped[0][1].x - mapped[0][0].x >= 0.19, 'the spine never turns inside out');
  }
  const stage = new Stage();
  const view = Math.round(height * Stage.STAND_VIEW) / height;
  Object.assign(stage, { lying: false, thick: spine / height, coverAspect: cover / height, viewUnits: view });
  const facing = stage.facing(0, Stage.standingLift(height, view)).map(n => n * height);
  const front = Perspective.pulled(spine, cover, height, 1, 1, 1).coverQuad;
  close(front[0], spine / 2 + facing[0], 0.01, 'facing left'); close(front[1], height / 2 + facing[1], 0.01, 'facing top');
  close(front[4] - front[0], facing[2], 0.01, 'facing width'); close(front[5] - front[1], facing[3], 0.01, 'facing height');
}
// How the system draws a perspective matrix: it splits it into perspective × translate × rest and applies the perspective with
// w = 1, whatever w came out. Returns where the corners of a width×height box really end up.
const drawnBySystem = (width, height, dst) => {
  const src = [[0, 0], [width, 0], [width, height], [0, height]];
  const rows = [];
  src.forEach(([x, y], index) => {
    const { x: u, y: v } = dst[index];
    rows.push([x, y, 1, 0, 0, 0, -u * x, -u * y, u], [0, 0, 0, x, y, 1, -v * x, -v * y, v]);
  });
  for (let i = 0; i < 8; i++) {
    const pivot = rows.slice(i).reduce((best, row, k) => Math.abs(row[i]) > Math.abs(rows[best][i]) ? i + k : best, i);
    [rows[i], rows[pivot]] = [rows[pivot], rows[i]];
    for (let r = 0; r < 8; r++) {
      if (r === i) continue;
      const k = rows[r][i] / rows[i][i];
      rows[r] = rows[r].map((value, c) => value - k * rows[i][c]);
    }
  }
  const [a, b, c, d, e, f, g, h] = rows.map((row, i) => row[8] / row[i]);
  const det = a * e - b * d, px = (g * e - h * d) / det, py = (h * a - g * b) / det;
  return src.map(([x, y]) => {
    const u = a * x + b * y + c, v = d * x + e * y + f, w = px * u + py * v + 1;
    return [u / w, v / w];
  });
};
for (const [length, thick, aspect] of [[106, 18, 0.69], [116, 19, 0.69], [123, 28, 0.75]]) {
  for (const progress of [0, 0.1, 0.15, 0.2, 0.4, 1]) {
    mapped.length = 0;
    const cover = Math.round(length * aspect), boxY = (thick - cover) / 2, half = thick / length / 2;
    const lain = Perspective.pulledFlat(length, thick, cover, boxY, progress, 1);
    const corner = point => stageCorner(true, length, thick, progress, point);
    const spineTop = thick / 2 + lain.offsetY - thick * lain.spineScaleY / 2;
    close(spineTop, corner([0, 0.5, half])[1], 0.01, 'lying spine top');
    close(spineTop + thick * lain.spineScaleY, corner([0, 0.5, -half])[1], 0.01, 'lying spine bottom');
    close(length / 2 - length * lain.spineScaleX / 2, corner([0, 0.5, half])[0], 0.01, 'lying spine left end');
    assert.equal(lain.shown, progress > 0);
    if (!lain.shown) continue;
    // The cover must sit on the spine from the very first frame, not only once the book is fully open.
    const drawn = drawnBySystem(length, cover, mapped[0]);
    [[cover / length, 0.5], [cover / length, -0.5], [0, -0.5], [0, 0.5]].forEach(([x, y], index) => {
      const expected = corner([x, y, half]);
      close(drawn[index][0] + lain.coverX, expected[0], 0.01, `lying cover x at ${progress}`);
      close(drawn[index][1] + lain.coverY + boxY + lain.offsetY, expected[1], 0.01, `lying cover y at ${progress}`);
    });
  }
}

// Opening a book with an update badge must not rebuild the shelf inside the tap: the in-memory acknowledgement waits
// for the open motion, and a reload that already cleared the badge makes it a no-op.
const shelfSource = read('components/home/BookshelfPage.ets');
const badge = hostFor(shelfSource, ['acknowledgeShelfBookUpdate', 'applyShelfBookUpdateAcknowledgement',
  'shelfBookMotionDelay', 'hasShelfBookUpdate']);
let shelfRebuilds = 0, persisted = 0;
const makeBook = (flag) => ({ bookUrl: 'u', name: 'n', flag, getVariable: function () { return this.flag; },
  putVariable: function (_k, v) { this.flag = v; } });
const taggedBook = makeBook('1');
Object.assign(badge, {
  shelfUpdateAcknowledgedAt: new Map(), shelfComponentActive: true, allBooks: [taggedBook],
  applyShelfScope() {}, reloadShelfDataSources() { shelfRebuilds++; },
  hasShelfRefreshError: () => false, clearShelfRefreshError() {},
  persistShelfBookUpdateAcknowledgement() { persisted++; return Promise.resolve(); }
});
storage.set('shelfBookMotionUntil', now + 800);
badge.acknowledgeShelfBookUpdate(taggedBook, true);
assert.equal(shelfRebuilds, 0, 'no synchronous shelf rebuild inside the tap');
assert.equal(persisted, 1, 'the badge is cleared in the database at once');
assert.equal(taggedBook.flag, '1', 'the visible badge is untouched until the motion ends');
advance(700); assert.equal(shelfRebuilds, 0);
advance(300); assert.equal(shelfRebuilds, 1, 'one shelf rebuild after the open motion');
assert.equal(taggedBook.flag, '');
const reloadedBook = makeBook('1');
badge.allBooks = [reloadedBook];
badge.acknowledgeShelfBookUpdate(reloadedBook, true);
badge.allBooks = [makeBook('')];
advance(2000); assert.equal(shelfRebuilds, 1, 'a reload that already cleared the badge needs no second rebuild');
badge.acknowledgeShelfBookUpdate(makeBook('1'), false);
assert.equal(shelfRebuilds, 1, 'immediate acknowledgement outside the open path still works through the list lookup');
badge.allBooks = [makeBook('1')]; badge.acknowledgeShelfBookUpdate(badge.allBooks[0]);
assert.equal(shelfRebuilds, 2);

// Hardware-key subscription waits for the open motion instead of running inside the tap.
const keys = hostFor(readerSource, ['updateVolumeKeySubscription', 'delayPastShelfOpening']);
let registered = 0;
Object.assign(keys, {
  readerVolumeKeySubscribeTimerId: -1, readerEntryAlive: true, shelfOpenAnimating: true, shelfOpenEndsAt: now + 500,
  readerPageVisible: true, isTtsSpeaking: false, ttsReader: { isSpeaking: () => false }, readerVolumeTurnActive: () => true,
  readerSmartKeyTurnActive: () => false, readerSmartKeyTurnSupported: false,
  unregisterVolumeKeyTurn() {}, unregisterSmartKeyTurn() {}, registerVolumeKeyTurn() { registered++; },
  registerSmartKeyTurn() {}
});
keys.updateVolumeKeySubscription();
assert.equal(registered, 0, 'no key subscription inside the opening tap');
keys.updateVolumeKeySubscription();
advance(400); assert.equal(registered, 0);
keys.shelfOpenAnimating = false; advance(200);
assert.equal(registered, 1, 'one coalesced subscription right after the motion');
assert.equal(keys.readerVolumeKeySubscribeTimerId, -1);
assert.match(readerSource.slice(readerSource.indexOf('  build() {'), readerSource.indexOf('  build() {') + 400),
  /if \(this\.readerStageRuntimeHostMounted\) \{\s*BookSourceStageRuntimeHost\(\)/,
  'the hidden source runtime host is mounted only once the reader has settled');

// A status-bar avoid-area change during the opening animation repaginates only after the motion has finished.
const safeArea = hostFor(readerSource,
  ['applyReaderStatusBarSafeHeight', 'repaginateForSafeAreaChange', 'delayPastShelfOpening']);
let paginations = 0;
Object.assign(safeArea, {
  statusBarSafeHeight: 0, content: 'body', readerEntryAlive: true, hasPagedReaderArea: () => true,
  readerPaginationCache: { clear() {} }, pageTurnPreviewKey: 'preview', readerSafeAreaRepaginateTimerId: -1,
  shelfOpenAnimating: true, shelfOpenEndsAt: now + 500, paginateContent: () => { paginations++; },
  // 重排按阅读位置的字符偏移落回新分页（转屏不跳回章首）；这里只数重排次数。
  readerProgressRestoreConfirmed: true, pendingRestorePageIndex: -1, readerInitialPageReady: false,
  contentPages: [], adjacentPaginationPreloadSerial: 0, previousPaginationPreloadSerial: 0,
  getReaderStableReflowOffset: () => 0, getReaderViewportReflowOffset: () => 0,
  findPageIndexByOffset: () => 0, normalizeReaderSpreadPageIndex: n => n,
  syncCurrentPageText() {}, preloadNextChapterPaginationLater() {}, preloadPreviousChapterPaginationLater() {}
});
safeArea.applyReaderStatusBarSafeHeight(36);
assert.equal(paginations, 0, 'no whole-chapter repagination inside the opening animation');
safeArea.applyReaderStatusBarSafeHeight(40);
advance(400); assert.equal(paginations, 0);
advance(200); assert.equal(paginations, 1, 'one coalesced repagination right after the motion');
assert.equal(safeArea.readerSafeAreaRepaginateTimerId, -1);
safeArea.shelfOpenAnimating = false;
safeArea.applyReaderStatusBarSafeHeight(0);
// 状态栏与底部避让区常在同一次回调里先后到达，重排推到下一轮合并成一次。
assert.equal(paginations, 1, 'outside the animation the repagination waits one tick to coalesce');
advance(0);
assert.equal(paginations, 2, 'outside the animation the repagination runs on the next tick');
safeArea.shelfOpenAnimating = true; safeArea.shelfOpenEndsAt = now + 500;
safeArea.applyReaderStatusBarSafeHeight(36); safeArea.readerEntryAlive = false; advance(600);
assert.equal(paginations, 2, 'a page that is already gone does not repaginate');
// 书柜里预先抽出的书靠近层端时整本往里挪，量到的是挪之前的位置，伸出屏幕也不能当成看不见：真正的位置另算，算完再判断。
const bookcaseSource = read('components/home/BookshelfPage.ets');
vm.runInContext(`var window = { findWindow: () => ({ getWindowProperties: () => ({ windowRect: { width: 1140, height: 2442 } }) }) };`, context);
const openingBoundsOf = (prePulled, landingX) => {
  const shelf = hostFor(bookcaseSource, ['measureShelfOpeningBounds', 'applyShelfCaseOpeningBounds']);
  Object.assign(shelf, {
    bookshelfLayoutMode: 'bookcase', bookshelfTileCoverFrame: true, shelfCase3dUrl: '', shelfCasePulledUrl: '', shelfCaseFace: 0,
    getUIContext: () => ({ getWindowName: () => '', px2vp: n => n, vp2px: n => n }),
    shelfPageKey: () => 'all', shelfCoverScope: (_key, latest) => (latest ? 'latest' : 'page'),
    shelfCoverRect: (_ui, _book, scope) => (scope === 'page' ?
      { windowOffset: { x: 978, y: 1159 }, size: { width: 212, height: 353 } } : undefined),
    shelfCasePrePulled: () => prePulled, isBookcaseLayout: () => true, shelfCoverCropsImage: () => true,
    applyShelfOpeningCoverLanding() {},
    shelfCasePrePulledLanding(_book, opening) { opening.turned = true; opening.boundsX = landingX; }
  });
  const opening = { boundsX: 0, boundsY: 0, boundsWidth: 0, boundsHeight: 0, windowWidth: 0, windowHeight: 0 };
  shelf.measureShelfOpeningBounds({ bookUrl: 'a' }, opening, 880, 1330);
  shelf.applyShelfCaseOpeningBounds({ bookUrl: 'a' }, opening);
  return opening;
};
const landed = openingBoundsOf(true, 798);
assert.equal(landed.boundsX, 798, 'a pulled book that moved away from the shelf edge opens from where it is drawn');
assert.equal(landed.boundsWidth, 212);
assert.equal(openingBoundsOf(true, 978).boundsWidth, 0, 'a landing that is still off screen falls back');
assert.equal(openingBoundsOf(false, 798).boundsWidth, 0, 'an ordinary cover off screen still falls back');

// 没有放大动画时“直接转场”的标记要留到转场取过之后：一进来就撤，整页会按默认转场滑进来。
for (const page of ['EpubOriginalReadBook', 'PdfReadBook']) {
  const source = read(`pages/${page}.ets`);
  assert.match(source, /if \(!this\.shelfOpenAnimating\) this\.clearDirectTransitionLater\(\);/, `${page}: flag outlives the entrance`);
  const host = hostFor(source, ['clearDirectTransitionLater']);
  host.closing = false;
  storage.set('shelfReaderDirectTransition', true);
  host.clearDirectTransitionLater();
  advance(500);
  assert.equal(storage.get('shelfReaderDirectTransition'), true, `${page}: kept while the transition runs`);
  advance(100);
  assert.equal(storage.get('shelfReaderDirectTransition'), false, `${page}: cleared afterwards`);
  storage.set('shelfReaderDirectTransition', true);
  host.clearDirectTransitionLater(); host.closing = true; advance(600);
  assert.equal(storage.get('shelfReaderDirectTransition'), true, `${page}: a page already closing keeps its own flag`);
}

// 书柜开着“预先抽出最近阅读”：点开抽出来读的书读完就是最近阅读，关书后直接停在抽出的样子，不先插回去再抽出来；
// 第一次读的书也一样，要挪到别处的由抽出的整本书飞过去。没翻页所以不算最近阅读的，照旧放回架上。
const sortHelperSource = read('utils/BookshelfSortHelper.ets').replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
const SortHelper = vm.runInContext(stripTypeScriptTypes(sortHelperSource) + '\nBookshelfSortHelper', context);
const timedBook = (bookUrl, time) => ({ bookUrl, durChapterTime: time, getVariable: key => (key === 'lastReadTime' ? `${time}` : '') });
{
  const book = timedBook('a', 10);
  SortHelper.holdReadTime(book);
  const revision = SortHelper.heldRevision;
  assert.equal(SortHelper.withReadTime('a', 99, () => SortHelper.getBookReadTime(book)), 99);
  assert.equal(SortHelper.getBookReadTime(book), 10, 'the held reading time is restored');
  assert.equal(SortHelper.heldRevision, revision + 2, 'results cached by revision never mix the assumed time in');
  assert.throws(() => SortHelper.withReadTime('b', 5, () => { throw new Error('x'); }));
  assert.equal(SortHelper.heldReadTime('b'), undefined, 'restored even when the calculation throws');
  SortHelper.releaseReadTimes();
}
const TURN = 72;
vm.runInContext(`var getContext = () => ({});
  var Book = { hasStartedReading: () => false };
  var BookshelfDisplaySettingsStore = { normalizeBookcasePrePull: n => n };`, context);
const bookcaseReturn = async ({ count = 1, readBefore = 100, savedTime = 300, hangDb = false, lying = false, early = false } = {}) => {
  timers.clear(); storage.clear();
  const books = [timedBook('old', 200), timedBook('read', readBefore), timedBook('other', 50)];
  const rows = [{ index: 0, header: null, items: books.map((book, index) => ({
    kind: 'book', book, books: [], pieces: [`b:${book.bookUrl}`], height: 100, x: index * 40 })) }];
  const source = { allRows: () => rows,
    findPiece: piece => rows[0].items.find(item => item.pieces.includes(piece)) || null };
  const page = { books };
  context.BookshelfSortHelper = SortHelper;
  context.BookshelfPage = { SHELF_CASE_PULL_TURN: TURN, SHELF_CASE_RETURN_HOLD: 140, SHELF_CASE_LAND_FADE: 0.04,
    SHELF_CASE_LAND_TURN: 340 };
  context.AppDatabase = { getInstance: () => ({ initWithContext: async () => {},
    getBook: () => (hangDb ? new Promise(() => {}) : Promise.resolve(timedBook('read', savedTime))) }) };
  const host = hostFor(bookcaseSource, ['playShelfCaseReturn', 'shelfCaseEndsPulled', 'beginShelfCaseLanding',
    'settleShelfCaseLanding', 'shelfCaseTurning', 'shelfCase3dOpacity', 'shelfCaseDrawProgress', 'shelfCaseDrawFace',
    'shelfCaseFaceAlpha', 'putBackShelfCaseBook', 'shelfCaseStage', 'applyShelfCaseStage',
    'animateShelfCaseStage', 'animateShelfCasePull', 'shelfCasePullProgress', 'shelfCasePrePullUrls', 'shelfCasePrePulled',
    'beginShelfCaseReturnMotion', 'clearShelfCasePreFace', 'noteShelfCaseSpinesBack']);
  const animators = [], stages = [];
  context.applyReaderTurnFrameRate = animator => { animator.fast = true; };
  let restored = 0;
  Object.assign(host, {
    getUIContext: () => ({ createAnimator: options => {
      const animator = { options, cancelled: false, play() {}, cancel() { this.cancelled = true; } };
      animators.push(animator); return animator;
    } }),
    isBookcaseLayout: () => true, isTileGroupPageKey: () => false, shelfPageKey: () => 'all',
    shelfCategoryPages: new Map([['all', page]]), shelfCaseSources: new Map([[page, source]]),
    shelfCaseRowDataSource: () => source, shelfCasePoseOf: () => '',
    shelfCasePrePulledShift: () => -20, clearShelfCasePush() {}, restoreShelfCasePrePull() { restored++; },
    waitShelfFrames: () => Promise.resolve(),
    bookshelfBookcasePrePull: count, shelfCasePrePullShown: false, shelfCasePrePullTurn: 0, shelfCasePrePullSerial: 0,
    shelfCasePrePullAnimator: null, shelfCasePrePullRows: null, shelfCasePrePullKey: '', shelfCasePrePullUrlList: [],
    shelfCasePullSerial: 0, shelfCasePullAnimator: null, shelfCaseStowTimer: -1, shelfBookReturnRefreshTimer: -1,
    shelfCaseLanding: false, shelfCaseLandUrl: '', shelfCaseLandSpan: 0, shelfCasePulledPage: 'all',
    shelfCasePreFaceUrl: '', shelfCasePreFace: 0, shelfCasePreFaceTimer: -1,
    shelfCasePreFaceSerial: 0, shelfCasePreFaceAnimator: null,
    // The cover faces the reader at x 112, its spine stands at 100 on the shelf; the flat drawing starts 2 right of the spine.
    shelfCaseFaceX: 112, shelfCase3dBoxX: 60, shelfCase3dBoxW: 104, shelfCase3dWidth: 24,
    shelfCasePulledShape: () => ({ coverQuad: [2, 0, 0, 0, 0, 0, 0, 0] }),
    shelfCaseReturnTimer: -1, shelfCaseReturnUrl: 'read', shelfCasePulledUrl: 'read', shelfCase3dUrl: 'read',
    shelfCasePulledBook: books[1], shelfCase3dLying: lying, shelfCase3dHeight: 100, shelfCase3dBoxH: 150, shelfCase3dShift: 0,
    shelfCase3dShiftVp: 0, shelfCaseFace: 1, shelfCasePullTurn: TURN, shelfCaseOpening: false, shelfCaseFaceUrl: 'read',
    shelfCaseHintHidden: true, isBookMultiSelect: false, shelfCaseDragPiece: '',
    shelfCase3d: { pose(progress, _shift, _lift, face) { stages.push(progress + face); } }
  });
  SortHelper.holdReadTime(books[1]);
  let refreshed = 0;
  if (early) host.beginShelfCaseLanding(books[1]);
  host.playShelfCaseReturn('read', () => { refreshed++; });
  // 阅读页在这之后、同一轮里才把截图交给首页。
  assert.equal(storage.get('shelfReturnSelfDrawn'), true, 'the home page is told not to cover the landing');
  let staleReleases = 0;
  storage.set('shelfReturnBackdrop', { release() { staleReleases++; return Promise.resolve(); } });
  advance(0);
  assert.equal(storage.get('shelfReturnSelfDrawn'), false, 'only this hand-over is refused');
  assert.equal(storage.get('shelfReturnBackdrop'), null);
  const flush = async () => { for (let turn = 0; turn < 12; turn++) await new Promise(resolve => setImmediate(resolve)); };
  await flush();
  const waited = animators.length === 0;
  advance(140); await flush();
  if (hangDb) { advance(160); await flush(); }
  const turnTo = target => {
    const animator = animators[animators.length - 1];
    const { begin, end } = animator.options;
    for (let step = 1; step <= 4; step++) animator.onFrame(begin + (end - begin) * step / 4);
    assert.equal(end, target);
    animator.onFinish();
  };
  return { host, waited, stages, animators, turnTo, flush, refreshed: () => refreshed, restored: () => restored,
    staleReleases: () => staleReleases };
};
for (const readBefore of [100, 0]) {
  // 0：第一次读的书，书架上还没有它的阅读时间。
  const run = await bookcaseReturn({ readBefore });
  const { host } = run, book = { bookUrl: 'read' };
  assert.equal(host.shelfCaseLanding, true, `last read at ${readBefore}`);
  assert.equal(run.waited, false, 'a standing book does not linger after the cover has landed');
  assert.equal(run.animators.length, 1); assert.equal(run.animators[0].fast, true, 'no finger on the screen: ask for 120Hz');
  assert.equal(host.shelfCase3dUrl, '', 'the flat drawing turns by itself, there is no 3D picture to swap at the end');
  assert.equal(host.shelfCasePrePulled(book, 'all'), true, 'listed before the shelf is refreshed');
  assert.equal(host.shelfCasePrePulled({ bookUrl: 'old' }, 'all'), false, 'the previous recent book stays on the shelf');
  const left = () => 100 + 2 + -20 * host.shelfCaseDrawProgress(book, true) + host.shelfCaseLandSpan * host.shelfCaseDrawFace(book, true);
  assert.equal(left(), 112, 'starts exactly under the cover the reader page landed on');
  assert.equal(host.shelfCaseFaceAlpha(), 1);
  run.animators[0].onFrame(1.999);
  assert.equal(host.shelfCaseFaceAlpha(), 0, 'that cover is gone with the first turned frame, never half transparent');
  run.animators[0].onFrame(1.9);
  assert.equal(host.shelfCaseDrawProgress(book, true), 1, 'pulled out all the way, only the cover turns');
  assert.ok(Math.abs(host.shelfCaseDrawFace(book, true) - 0.9) < 1e-9);
  run.turnTo(1);
  assert.equal(run.stages.length, 0, 'the 3D book is never posed');
  assert.equal(left(), 82, 'stops where a book pulled out in advance stands');
  assert.equal(host.shelfCaseLanding, false); assert.equal(host.shelfCasePulledUrl, '');
  assert.equal(host.shelfCaseDrawFace(book, true), 0); assert.equal(host.shelfCasePrePullTurn, TURN);
  const booked = storage.get('shelfBookMotionUntil');
  await run.flush();
  assert.equal(run.refreshed(), 1);
  assert.ok(storage.get('shelfBookMotionUntil') < booked, 'the landing is over: the shelf may reorder at once');
  advance(2000); assert.equal(run.refreshed(), 1, 'the fallback does not refresh twice');
  assert.equal(run.staleReleases(), 1, 'the refused picture is released');
}
{
  // A lying book cannot be drawn flat while it lies down: the 3D one turns and dissolves into the flat one while still moving.
  const run = await bookcaseReturn({ lying: true }), { host } = run;
  assert.equal(run.waited, true, 'the 3D picture needs its first frame');
  assert.equal(host.shelfCaseLanding, true); assert.equal(host.shelfCase3dUrl, 'read');
  run.animators[0].onFrame(1.5); assert.equal(host.shelfCase3dOpacity(), 1);
  run.animators[0].onFrame(1.02); assert.ok(Math.abs(host.shelfCase3dOpacity() - 0.5) < 1e-9);
  run.turnTo(1);
  assert.ok(Math.min(...run.stages) >= 1, 'the book never turns back into a spine');
  assert.equal(host.shelfCase3dUrl, ''); assert.equal(host.shelfCase3dOpacity(), 0);
  await run.flush(); assert.equal(run.refreshed(), 1);
}
{
  const run = await bookcaseReturn({ count: 2 });
  run.animators.at(-1).onFrame(1.5);
  assert.equal(run.host.shelfCasePrePullTurn, TURN / 2, 'the other recent book comes out together with the landing');
  assert.equal(run.host.shelfCasePrePulled({ bookUrl: 'old' }, 'all'), true);
  run.host.putBackShelfCaseBook();
  assert.equal(run.host.shelfCaseLanding, true, 'a tap on the shelf does not push a landing book back');
  run.host.putBackShelfCaseBook(false);
  assert.equal(run.host.shelfCasePrePullTurn, TURN, 'leaving the page midway settles at the pulled position');
  assert.equal(run.host.shelfCaseLanding, false);
  assert.equal(run.host.shelfCaseDrawFace({ bookUrl: 'read' }, true), 0);
  run.animators.at(-1).onFrame(1.8);
  assert.equal(run.host.shelfCaseFace, 0, 'a late frame does not turn it again');
  assert.equal(run.refreshed(), 0); advance(2000); assert.equal(run.refreshed(), 1, 'an interrupted landing still refreshes');
}
for (const [options, why] of [[{ savedTime: 100 }, 'a book closed without turning a page'],
  [{ readBefore: 0, savedTime: 0 }, 'a new book closed on its first page'], [{ count: 0 }, 'the setting is off'],
  [{ hangDb: true }, 'a database that does not answer']]) {
  const run = await bookcaseReturn(options);
  assert.equal(run.host.shelfCaseLanding, false, why);
  run.turnTo(0); await run.flush();
  assert.equal(run.host.shelfCasePulledUrl, '', why);
  assert.equal(run.host.shelfCase3dUrl, '', why);
  assert.equal(run.refreshed(), 1, `${why}: refreshed once it is back on the shelf`);
}
{
  // Looked up and redrawn while the reader page was still shrinking: the turn starts at once, the database is not asked again.
  const run = await bookcaseReturn({ early: true, hangDb: true });
  assert.equal(run.host.shelfCaseLanding, true); assert.equal(run.waited, false); assert.equal(run.animators.length, 1);
  run.turnTo(1); await run.flush();
  assert.equal(run.host.shelfCaseLanding, false); assert.equal(run.refreshed(), 1);
}
{
  // When that happens: near the end of the shrink, only for a standing book that will stay pulled out and is still awaited.
  const begun = async ({ stay = true, lying = false, gone = false } = {}) => {
    timers.clear();
    context.BookshelfPage = { SHELF_CASE_STAY_CHECK: 320 };
    const host = hostFor(bookcaseSource, ['prepareShelfCaseReturn', 'expectShelfCaseReturn']);
    let landings = 0;
    Object.assign(host, {
      shelfCasePreFaceUrl: '', shelfCaseReturnTimer: -1, shelfCaseReturnUrl: '', shelfCasePulledUrl: 'read', shelfCase3dUrl: 'read',
      shelfCase3dBook: 'read', shelfCase3dReady: true, shelfCase3d: { scene: {} }, shelfCase3dLying: lying, shelfCasePushReach: [],
      shelfCaseStowTimer: -1, shelfCasePullSerial: 0, contextViewportWidth: 400, contextViewportHeight: 800, isBookMultiSelect: false,
      isBookcaseLayout: () => true, bookOpenAnimationEnabled: () => true, shelfPageKey: () => 'all',
      shelfCaseFacingRect: () => ({ x: 10, y: 10, width: 60, height: 90 }), clearShelfCaseReturn() {}, settleShelfCaseLanding() {},
      clearShelfCasePush() {}, wakeShelfCase3d() {}, applyShelfCaseStage() {}, putBackShelfCaseBook() {},
      shelfCaseEndsPulled: async () => stay, beginShelfCaseLanding() { landings++; }
    });
    host.prepareShelfCaseReturn({ bookUrl: 'read' });
    advance(319); await new Promise(resolve => setImmediate(resolve)); assert.equal(landings, 0);
    if (gone) host.shelfCaseReturnUrl = '';
    advance(1); await new Promise(resolve => setImmediate(resolve));
    return landings;
  };
  assert.equal(await begun(), 1);
  assert.equal(await begun({ stay: false }), 0, 'a book that goes back onto the shelf keeps its 3D picture');
  assert.equal(await begun({ lying: true }), 0, 'a lying book turns in 3D');
  assert.equal(await begun({ gone: true }), 0);
}
// 预先抽出（含固定展开）的立着的书，关书和点开抽出的一样：阅读页盖住书架后架上那本先转正，关书落在正对着的封面上再转开；
// 别的抽出的书、两侧的让位都不动。平放的书、刚打开就关的书没有转正，照旧淡过去。
const preReturn = async ({ kind = 'book', parchment = false, wait = 600, opened = true, off = false, pulled = true } = {}) => {
  timers.clear(); storage.clear();
  const book = { bookUrl: 'read' }, route = { index: 1 };
  const constants = { SHELF_CASE_PULL_TURN: TURN, SHELF_CASE_RETURN_HOLD: 140, SHELF_CASE_LAND_TURN: 340,
    SHELF_CASE_COVERED_DELAY: 600 };
  context.BookshelfPage = constants;
  context.router = { getState: () => route };
  const host = hostFor(bookcaseSource, ['faceShelfCaseWhenCovered', 'clearShelfCasePreFace', 'prepareShelfCaseReturn',
    'expectShelfCaseReturn', 'clearShelfCaseReturn', 'settleShelfCaseLanding', 'locateShelfCover', 'playShelfCasePreReturn',
    'beginShelfCaseReturnMotion', 'shelfCaseDrawFace', 'shelfCaseDrawProgress', 'shelfCasePullProgress', 'shelfCaseTurning',
    'shelfCasePrePulledLanding', 'onShelfEnterTick']);
  const animators = [];
  const item = { kind, book, height: 100, x: 40 };
  Object.assign(host, {
    shelfComponentActive: true, allBooks: [book], shelfCaseReturnTimer: -1, shelfCaseReturnUrl: '', shelfCaseFaceUrl: '',
    shelfCaseAwayUrl: '', shelfCaseLanding: false, shelfCaseLandUrl: '', shelfCaseLandSpan: 31,
    shelfCasePulledUrl: '', shelfCase3dBook: '', shelfCaseFace: 0, shelfCasePrePullTurn: TURN, shelfBookRoutePending: true,
    shelfCasePreFaceUrl: '', shelfCasePreFace: 0, shelfCasePreFaceBlend: false, shelfCasePreFaceTimer: -1,
    shelfCasePreFaceSerial: 0, shelfCasePreFaceAnimator: null, shelfCaseParchmentBook: '', shelfCaseParchmentFile: '',
    isBookcaseLayout: () => true, bookOpenAnimationEnabled: () => true, shelfPageKey: () => 'all', isBookMultiSelect: false,
    shelfCasePrePulled: () => pulled, shelfCaseRowDataSource: () => ({ findPiece: () => item }), shelfCaseParchment: () => parchment,
    shelfCoverElementId: () => 'cover', shelfCoverScope: () => '', shelfCasePrePulledShift: () => -20,
    shelfCasePullCoverWidth: () => 69, shelfImmersiveActive: () => false, putBackShelfCaseBook() {},
    shelfCasePulledShape: (target, height) => Perspective.pulled(24, 69, height, host.shelfCaseDrawProgress(target, true), 1,
      host.shelfCaseDrawFace(target, true)),
    shelfOpeningCover: target => {
      const opening = { boundsX: 0, boundsY: 0, boundsWidth: 0, boundsHeight: 0 };
      if (!off) host.shelfCasePrePulledLanding(target, opening);
      return opening;
    },
    waitShelfFrames: () => Promise.resolve(),
    getUIContext: () => ({ px2vp: n => n,
      getComponentUtils: () => ({ getRectangleById: () => ({ windowOffset: { x: 100, y: 200 }, size: { width: 100, height: 100 } }) }),
      createAnimator: options => {
        const animator = { options, cancelled: false, play() {}, cancel() { this.cancelled = true; } };
        animators.push(animator); return animator;
      } })
  });
  host.faceShelfCaseWhenCovered(book);
  if (opened) { route.index = 2; host.shelfBookRoutePending = false; }
  advance(wait);
  const flush = async () => { for (let turn = 0; turn < 12; turn++) await new Promise(resolve => setImmediate(resolve)); };
  return { host, book, animators, flush, route };
};
{
  const { host, book, animators, flush } = await preReturn();
  assert.equal(host.shelfCaseDrawFace(book, true), 1, 'faces the reader while the reader page covers the shelf');
  assert.equal(host.shelfCaseDrawFace({ bookUrl: 'other' }, true), 0, 'another pulled book stays as it is');
  const target = host.locateShelfCover('read');
  assert.equal(target.turned, false, 'the page lands exactly on the facing cover, nothing dissolves');
  const facing = Perspective.pulled(24, 69, 100, 1, 1, 1).coverQuad;
  assert.ok(Math.abs(facing[1] - facing[3]) < 1e-6 && Math.abs(facing[5] - facing[7]) < 1e-6 && Math.abs(facing[0] - facing[6]) < 1e-6,
    'the facing cover is a plain rectangle');
  assert.ok(Math.abs(target.boundsX - (100 - 20 + facing[0])) < 1e-6, 'moved aside like the pulled book, no leftover offset');
  assert.ok(Math.abs(target.boundsWidth - (facing[2] - facing[0])) < 1e-6);
  assert.equal(host.shelfCaseLandSpan, 0);
  assert.ok(target.boundsX + target.boundsWidth <= 100 - 20 + Perspective.pulled(24, 69, 100, 1, 1, 0).coverQuad[2] + 1,
    'the facing cover fits where the pulled book stands, its neighbours need not move');
  let refreshed = 0;
  host.playShelfCasePreReturn('read', () => { refreshed++; });
  assert.equal(storage.get('shelfReturnSelfDrawn'), true, 'the home page does not cover the turn');
  host.onShelfEnterTick();
  assert.equal(host.shelfCasePreFace, 1, 'the shelf showing up again does not drop a return that is under way');
  await flush();
  assert.equal(animators.length, 1);
  assert.deepEqual([animators[0].options.begin, animators[0].options.end, animators[0].options.duration], [1, 0, 340]);
  animators[0].onFrame(0.4);
  assert.equal(host.shelfCaseDrawFace(book, true), 0.4); assert.equal(host.shelfCaseDrawProgress(book, true), 1);
  assert.equal(host.shelfCasePrePullTurn, TURN, 'only this book turns');
  assert.equal(refreshed, 0);
  const booked = storage.get('shelfBookMotionUntil');
  animators[0].onFinish(); await flush();
  assert.equal(host.shelfCasePreFaceUrl, ''); assert.equal(host.shelfCaseDrawFace(book, true), 0);
  assert.equal(refreshed, 1); assert.ok(storage.get('shelfBookMotionUntil') < booked);
  advance(5000); assert.equal(refreshed, 1, 'neither fallback refreshes again');
}
{
  // Tapped again halfway: it settles at the pulled position at once and the refresh still comes.
  const { host, book, animators, flush } = await preReturn();
  host.locateShelfCover('read');
  let refreshed = 0;
  host.playShelfCasePreReturn('read', () => { refreshed++; });
  await flush(); animators[0].onFrame(0.6);
  host.settleShelfCaseLanding();
  assert.equal(host.shelfCaseDrawFace(book, true), 0); assert.equal(animators[0].cancelled, true);
  animators[0].onFrame(0.5); animators[0].onFinish();
  assert.equal(host.shelfCaseDrawFace(book, true), 0, 'a late frame does not turn it again');
  assert.equal(refreshed, 0); advance(2000); assert.equal(refreshed, 1);
}
for (const [options, why] of [[{ kind: 'lie' }, 'a lying book'], [{ wait: 300 }, 'closed right after opening'],
  [{ pulled: false }, 'a book standing on the shelf']]) {
  const { host, book } = await preReturn(options);
  assert.equal(host.shelfCaseDrawFace(book, true), 0, why);
  host.prepareShelfCaseReturn(book); advance(5000);
  assert.equal(host.shelfCaseDrawFace(book, true), 0, `${why}: not turned later either`);
}
{
  const { host, book } = await preReturn({ opened: false });
  assert.equal(host.shelfCaseDrawFace(book, true), 0, 'the route is still pending, the shelf is visible');
  host.shelfBookRoutePending = false; advance(600);
  assert.equal(host.shelfCaseDrawFace(book, true), 0, 'the reader page never opened');
}
assert.equal((await preReturn({ parchment: true })).host.locateShelfCover('read').turned, true,
  'a page opened with the original cover still dissolves into the parchment one');
{
  const { host, book } = await preReturn({ off: true });
  assert.equal(host.locateShelfCover('read'), null);
  assert.equal(host.shelfCaseReturnUrl, ''); assert.equal(host.shelfCaseDrawFace(book, true), 0, 'nothing waits for a page that lands elsewhere');
}
{
  const { host, book } = await preReturn();
  host.onShelfEnterTick();
  assert.equal(host.shelfCaseDrawFace(book, true), 0, 'back on the shelf without a close animation: pulled out as before');
}
// 关书时顺带刷新的桌面卡片要整表读书架，会卡住主线程：等书架动画、刷新和挪位都过了才开始，中途延期就接着等。
{
  timers.clear(); storage.clear();
  const motionSource = read('utils/ShelfBookMotion.ets').replace(/^export /gm, '');
  const updaterSource = read('utils/RecentReadCardUpdater.ets').replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export /gm, '');
  const Updater = vm.runInContext(stripTypeScriptTypes(`${motionSource}\n${updaterSource}`) + '\nRecentReadCardUpdater', context);
  const settleAll = async () => { for (let turn = 0; turn < 6; turn++) await new Promise(resolve => setImmediate(resolve)); };
  let loads = 0;
  Updater.loadKnownForms = async () => { loads++; return []; };
  Updater.requestSystemReload = async () => {};
  storage.set('shelfBookMotionUntil', now + 600);
  Updater.reload({});
  await settleAll(); advance(500); await settleAll();
  assert.equal(loads, 0, 'no shelf-wide read while the book is still moving');
  // 封面落地时书架把期限往后推：书要转回架上，随后还要刷新、挪位。
  storage.set('shelfBookMotionUntil', now + 600);
  advance(1100); await settleAll(); assert.equal(loads, 0, 'the deadline was pushed back by the bookcase motion');
  advance(400); await settleAll(); assert.equal(loads, 0, 'refreshing and moving the book still run after the landing');
  advance(100); await settleAll(); assert.equal(loads, 1);
  storage.clear(); Updater.reload({}); await settleAll();
  assert.equal(loads, 2, 'anything else refreshes the card at once');
  // 云同步也要读整个书架，三个阅读页关书时都等同一个期限。
  for (const page of ['ReadBook', 'EpubOriginalReadBook', 'PdfReadBook']) {
    assert.match(read(`pages/${page}.ets`), /waitShelfBookMotion\(\)(?:;|\s*\.then\(\(\): Promise<void> =>)[^;]*?CloudSyncCoordinator\.syncAutomatically\(/,
      `${page}: the sync starts after the book is back on the shelf`);
  }
}
// 停在抽出的样子以后按最近阅读重排、要挪到最前：飞过去的是抽出的整本书，不先变回书脊；目的地那本先藏着。
// 平放的飞到立着的位置时两种样子交替。书没抽着（没开预先抽出）时照旧飞一条书脊。
vm.runInContext(`var SharedElementBounds = class { constructor(x, y, width, height) { Object.assign(this, { x, y, width, height }); } };
  var TileGroupFlyer = class { pulled = false; };
  var ShelfBookcaseLayout = { PAD: 4, WALL_HEIGHT: 150, spineWidth: () => 24 };
  var curves = { cubicBezierCurve: () => 'curve' };
  var SHELF_GROUP_FRAME_RATE = {};`, context);
const reorder = async ({ pulled = true, lyingBefore = false } = {}) => {
  timers.clear();
  const books = [timedBook('old', 200), timedBook('read', 0)];
  const stand = x => ({ kind: 'book', book: books[1], books: [], pieces: ['b:read'], height: 110, x, row: x > 40 ? 1 : 0 });
  let item = lyingBefore ? { kind: 'lie', books: [books[0], books[1]], pieces: ['b:old', 'b:read'], x: 60, row: 1,
    shifts: [0, 3], lengths: [112, 110], thicks: [20, 18] } : stand(60);
  const before = item;
  context.BookshelfPage = { SHELF_CASE_PULL_TURN: TURN, SHELF_REORDER_START_DELAY: 150, SHELF_REORDER_DURATION: 450,
    SHELF_REORDER_CURTAIN_FADE: 220 };
  context.AppDatabase = { getInstance: () => ({ initWithContext: async () => {}, getBook: async () => timedBook('read', 300) }) };
  const host = hostFor(bookcaseSource, ['playShelfReorder', 'shelfCasePulledSpot', 'shelfCasePulledFlying', 'shelfCasePullProgress',
    'shelfCaseLieTop']);
  const seen = [];
  Object.assign(host, {
    shelfReorderSerial: 0, allBooks: books, shelfComponentActive: true, contextViewportWidth: 400, contextViewportHeight: 800,
    shelfCasePrePullTurn: TURN, tileGroupHiddenBooks: [], tileGroupHiddenCovers: [], tileGroupFlyers: [],
    isBookcaseLayout: () => true, isTileLayout: () => true, shelfPageKey: () => 'all', shelfCasePrePulled: () => pulled,
    shelfCaseRowDataSource: () => ({ findPiece: () => item }), shelfCaseRowId: row => `row${row}`,
    measureTileGroupRect: id => ({ x: 10, y: id === 'row1' ? 400 : 200, width: 380, height: 160 }),
    shelfCasePrePulledShift: (_book, _height, x) => (x > 40 ? -6 : 0), shelfCaseLieLift: () => 0,
    measureShelfReorderCover: () => ({ x: item === before ? 74 : 14, y: item === before ? 440 : 240, width: 24, height: 110 }),
    measureShelfReorderBook: () => undefined, makeShelfReorderFlyer: () => new (vm.runInContext('TileGroupFlyer', context))(),
    snapshotTileGroupElement: async () => ({}), armShelfReorderCurtainWatchdog() {}, releaseTileGroupShot() {},
    clearShelfReorderLayers() { this.tileGroupFlyers = []; this.tileGroupHiddenBooks = []; },
    waitShelfFrames: () => Promise.resolve(), loadBooks: async () => { item = stand(0); },
    getUIContext: () => ({ animateTo: (options, change) => { change(); seen.push({ ...host.tileGroupFlyers[0],
      hidden: host.shelfCasePulledFlying(books[1]) }); options.onFinish?.(); } })
  });
  SortHelper.holdReadTime(books[1]);
  const done = host.playShelfReorder('read');
  for (let turn = 0; turn < 20; turn++) await new Promise(resolve => setImmediate(resolve));
  advance(150);
  await done;
  return { flight: seen[0], host };
};
const plain = bounds => JSON.parse(JSON.stringify(bounds));
{
  const { flight, host } = await reorder();
  assert.equal(flight.pulled, true, 'the pulled-out book itself travels');
  assert.deepEqual(plain(flight.spineFrom), { x: 10 + 4 + 60 - 6, y: 440, width: 24, height: 110 }, 'from where it stood, pushed aside');
  assert.deepEqual(plain(flight.spineTo), { x: 14, y: 240, width: 24, height: 110 });
  assert.equal(flight.hidden, true, 'the copy at the destination stays hidden during the flight');
  assert.equal(host.shelfCasePulledFlying({ bookUrl: 'read' }), false, 'and is shown on landing');
}
{
  const { flight } = await reorder({ lyingBefore: true });
  assert.equal(flight.pulled, true);
  assert.deepEqual(plain(flight.spineFrom), { x: 77, y: 400 + 150 - 38, width: 110, height: 18 }, 'a lying book leaves from its own layer');
}
assert.equal((await reorder({ pulled: false })).flight.pulled, false, 'a book that is not pulled out still travels as a spine');
assert.match(bookcaseSource, /\+ '_pre'\)\s*\.opacity\(this\.shelfCasePulledFlying\(item\.book\) \? 0 : 1\)/, 'standing destination hides');
assert.match(bookcaseSource, /\.opacity\(this\.shelfCasePulledFlying\(book\) \|\|\s*\(this\.shelfCaseTurning\(book\) && this\.shelfCaseFace > BookshelfPage\.SHELF_CASE_LAND_FADE\) \? 0 : 1\)/,
  'lying destination hides, and so does the flat copy under a 3D book that is still turning');
{
  // The 3D picture, its cover and the bubble are drawn above the list: they ride along while the shelf scrolls, and the
  // book is put back once instead of starting over with every scrolled frame.
  const host = hostFor(bookcaseSource, ['scrollShelfCasePulled', 'moveShelfCasePulled', 'pullShelfCaseWithRefresh',
    'swipeShelfCasePulled', 'shelfCaseSeatOf', 'checkShelfCaseSeat', 'dropShelfCaseBook', 'putBackShelfCaseBook', 'animateShelfCasePull',
    'animateShelfCaseStage', 'applyShelfCaseStage', 'shelfCaseStage', 'shelfCasePullProgress', 'noteShelfCaseSpinesBack',
    'shelfCaseSpineJustBack', 'shelfCoverSync']);
  const animators = [];
  let collapse = 0, restored = 0;
  Object.assign(host, {
    getUIContext: () => ({ createAnimator: options => {
      const animator = { options, play() {}, cancel() {} }; animators.push(animator); return animator;
    } }),
    shelfPageKey: () => 'all', shelfSoloMenuMode: () => false, isTileGroupPageKey: () => false, shelfCaseTabsDockShown: () => false,
    bookshelfTopOverlayHeight: () => 90, shelfHeaderCollapseValue: () => collapse, statusBarHeight: 34,
    clearShelfCasePush() {}, restoreShelfCasePrePull() { restored++; }, shelfCase3d: { pose() {} },
    shelfScrolledAt: now, shelfCoverAsyncDecode: false, shelfCaseRestoreOnStop: false,
    shelfCasePulledUrl: 'read', shelfCase3dUrl: 'read', shelfCase3dLive: true, shelfCaseFaceUrl: '', shelfCaseFaceY: 300,
    shelfCase3dBoxY: 200, shelfCase3dBoxH: 150, shelfCase3dClipTop: 0, shelfCaseScrollAhead: 0,
    shelfBookBubbleUrl: 'read', shelfBookBubble: { x: 100, y: 210, below: false }, shelfBookBubbleClear: 1,
    shelfCase3dBoxX: 60, shelfCaseFaceX: 70, shelfCaseRefreshY: 0, shelfCaseSwipeX: 0, shelfCasePulledPage: 'all',
    shelfCaseSeat: [], shelfCaseSeatTimer: -1, shelfCaseOpening: false, shelfCaseReturnUrl: '',
    shelfCasePullTurn: TURN, shelfCaseFace: 0, shelfCasePullSerial: 5, shelfCasePutBackSerial: -1,
    shelfCasePullAnimator: null, shelfCaseStowTimer: -1, shelfCaseLanding: false
  });
  const scroll = (will, did = will) => {
    host.scrollShelfCasePulled(will, false, 'all');
    const drawn = host.shelfCase3dBoxY;
    host.scrollShelfCasePulled(did, true, 'all');
    return drawn;
  };
  assert.equal(scroll(12), 188, 'moved before the list is laid out, in the same frame as the shelf');
  assert.equal(host.shelfCase3dBoxY, 188, 'and not a second time afterwards');
  assert.equal(host.shelfBookBubble.y, 198); assert.equal(host.shelfCaseFaceY, 300);
  scroll(-10, -4);
  assert.equal(host.shelfCase3dBoxY, 192, 'the list stopped short at its edge: follow what it really scrolled');
  host.scrollShelfCasePulled(2, true, 'all');
  assert.equal(host.shelfCase3dBoxY, 190, 'scrolled by code, without an announcement');
  host.scrollShelfCasePulled(50, false, 'other');
  assert.equal(host.shelfCase3dBoxY, 190, 'another page scrolling does not carry the book along');
  assert.equal(host.shelfCase3dClipTop, 0); assert.equal(host.shelfBookBubbleClear, 1);
  scroll(80);
  assert.equal(host.shelfBookBubbleClear, 0.5, 'the bubble fades out while it slides under the title bar');
  scroll(30);
  assert.equal(host.shelfBookBubbleClear, 0, 'and does not lie on its buttons');
  assert.equal(host.shelfCase3dClipTop, 10, 'passes under the title bar like the books on the shelf');
  collapse = 56; scroll(1);
  assert.equal(host.shelfCase3dClipTop, 0, 'a collapsed title bar leaves room again');

  host.putBackShelfCaseBook(); host.putBackShelfCaseBook(); host.putBackShelfCaseBook();
  assert.equal(animators.length, 1, 'every scrolled frame asks again, the book turns back once');
  animators[0].onFrame(0.5); assert.equal(host.shelfCasePullTurn, TURN / 2);
  host.animateShelfCaseStage(2, 170, 'linear', () => {});
  host.putBackShelfCaseBook();
  assert.equal(animators.length, 3, 'opened meanwhile: putting it back is a new movement');
  animators[2].onFinish();
  assert.equal(host.shelfCasePulledUrl, '');
  const back = url => host.shelfCoverSync(false, host.shelfCaseSpineJustBack({ bookUrl: url }));
  assert.equal(back('read'), true, 'its spine is there with its cover in the very frame it replaces the 3D book');
  assert.equal(back('other'), false, 'rows appearing while scrolling still decode in the background');
  assert.equal(restored, 0); assert.equal(host.shelfCaseRestoreOnStop, true, 'books pulled out in advance wait for the shelf to stop');
  advance(500); assert.equal(back('read'), false);
  host.shelfCase3dLive = false; scroll(9);
  assert.equal(host.shelfCase3dBoxY, 79, 'nothing pulled out and the camera off: scrolling costs nothing');

  // Pulled down to refresh the list is pushed as a whole and swiped sideways the page is: neither is a scroll of the list.
  const pullOut = () => Object.assign(host, { shelfCasePulledUrl: 'read', shelfCase3dUrl: 'read', shelfCase3dLive: true,
    shelfCasePulledBook: { bookUrl: 'read' }, shelfCase3dBoxX: 60, shelfCase3dBoxY: 200, shelfCasePullTurn: TURN,
    shelfCasePullSerial: host.shelfCasePullSerial + 1, shelfScrolledAt: 0 });
  pullOut();
  const before = animators.length;
  for (const offset of [0.8, 14, 40]) host.pullShelfCaseWithRefresh(offset, 'all');
  assert.equal(host.shelfCase3dBoxY, 240); assert.equal(animators.length, before + 1, 'put back like on any scroll, once');
  for (const offset of [12, 0, 0]) host.pullShelfCaseWithRefresh(offset, 'all');
  assert.equal(host.shelfCase3dBoxY, 200, 'springs back with the list');
  pullOut();
  host.swipeShelfCasePulled('other', 300); host.swipeShelfCasePulled('all', -30); host.swipeShelfCasePulled('all', -90);
  assert.equal(host.shelfCase3dBoxX, -30); assert.equal(host.shelfCase3dBoxY, 200);
  host.swipeShelfCasePulled('all', 0); assert.equal(host.shelfCase3dBoxX, 60);
  // Rearranged underneath it: the 3D book does not stay where its slot used to be.
  const slot = { x: 30, row: 1 };
  Object.assign(host, { shelfCaseRowDataSource: () => ({ findPiece: piece => piece === 'b:read' ? slot : null }),
    shelfCaseRowId: row => `row${row}`, measureTileGroupRect: id => id === 'row1' ? { x: 10, y: 180 } : { x: 10, y: 380 } });
  pullOut(); host.shelfCaseSeat = host.shelfCaseSeatOf({ bookUrl: 'read' });
  host.checkShelfCaseSeat(); advance(40);
  assert.equal(host.shelfCasePulledUrl, 'read', 'reloaded in place: stays out');
  slot.row = 2; host.checkShelfCaseSeat(); host.checkShelfCaseSeat(); advance(40);
  assert.equal(host.shelfCasePulledUrl, '', 'moved to another shelf: put back at once');
  assert.match(bookcaseSource, /this\.pullShelfCaseWithRefresh\(offset, pageKey\);/);
  assert.match(bookcaseSource, /onPageMoved: \(key: string, x: number\): void => this\.swipeShelfCasePulled\(key, x\)/);
  const list = method(bookcaseSource, 'shelfBookcaseList');
  assert.match(list, /\.onWillScroll\(\(offset: number\) => this\.scrollShelfCasePulled\(offset, false, pageKey\)\)/);
  assert.match(list, /\.onScrollStop\(\(\) => \{\s*this\.shelfScrolledAt = 0;\s*if \(this\.shelfCaseRestoreOnStop\) this\.restoreShelfCasePrePull\(\);/);
  assert.match(list, /\.onDidScroll\(\(delta: number\) => \{[^}]*this\.scrollShelfCasePulled\(delta, true, pageKey\);/);
}
// 没有封面的书：现画的首字封面当封面文件贴到 3D 书上；画不出来退回平面画法。有封面文件的书、羊皮纸照旧。
const staged = async ({ covers = [], theme = false, parchment = false, frame = '', drawn = '/cache/initial.png' } = {}) => {
  const host = hostFor(bookcaseSource, ['stageShelfCase3d', 'shelfCaseInitialCover', 'shelfCaseInitialUri', 'shelfCaseInitialKeyOf']);
  const book = { bookUrl: 'read', name: '大哥' }, prep = {}, calls = [];
  const known = context.CloudAutoSync;
  context.CloudAutoSync = { isPlaceholder: () => false };
  Object.assign(host, {
    shelfCasePrep: prep, shelfCase3dUrl: '', shelfCaseParchment: () => parchment, shouldUseThemeBookCoverFor: () => theme,
    getShelfCoverList: () => covers, shelfCase3dResourceCover: () => null, shelfCase3dCoverPath: () => theme ? '/theme.png' : covers[0] || '',
    measureTileGroupRect: () => ({ x: 10, y: 20, width: 116, height: 19 }), shelfCoverElementId: () => '', shelfCoverScope: () => '',
    shelfPageKey: () => 'all', shelfCase3dBoxWidth: () => 150, shelfCase3dBoxHeight: () => 267, wakeShelfCase3d() {},
    sleepShelfCase3dLater() {}, activeThemeShelfFrame: () => frame, shelfCoverDimOpacity: () => 0, getBookColor: () => '#D81B60',
    shelfCaseInitialTexture: async (_book, unit) => { calls.push(`initial@${unit}`); return drawn; },
    shelfCaseParchmentTexture: async () => '/cache/parchment.png',
    shelfCaseCoverTexture: async source => `${source}#copy`, shelfCaseFramedTexture: async source => `${source}#framed`,
    shelfCaseSpineTexture: async () => '/spine.png', shelfCasePlainSpineTexture: async () => '',
    shelfCase3d: { prepare: async cover => { calls.push(cover); return true; } }
  });
  const ready = await host.stageShelfCase3d(book, true, 116, 19, prep);
  context.CloudAutoSync = known;
  return { ready, calls, host, book };
};
{
  const plain = await staged();
  assert.equal(plain.ready, true, 'a book without a cover is pulled out in 3D as well');
  assert.deepEqual(plain.calls, ['initial@116', '/cache/initial.png#copy'], 'the 3D engine gets a copy under a fresh name');
  assert.deepEqual((await staged({ frame: 'frame.svg' })).calls, ['initial@116', '/cache/initial.png#framed']);
  const failed = await staged({ drawn: '' });
  assert.equal(failed.ready, false, 'falls back to the flat drawing'); assert.deepEqual(failed.calls, ['initial@116']);
  assert.deepEqual((await staged({ covers: ['/a.jpg'] })).calls, ['/a.jpg#copy']);
  assert.deepEqual((await staged({ covers: ['/a.jpg'], frame: 'frame.svg' })).calls, ['/a.jpg#framed']);
  assert.deepEqual((await staged({ theme: true })).calls, ['/theme.png#copy']);
  assert.deepEqual((await staged({ parchment: true })).calls, ['/cache/parchment.png']);
  // The reader page and the flat cover under it use that very picture, as long as it still shows what the shelf shows.
  const { host, book } = plain;
  Object.assign(host, { shelfCaseInitialBook: 'read', shelfCaseInitialUnit: 116, shelfCaseInitialFile: '/cache/initial.png' });
  host.shelfCaseInitialKey = host.shelfCaseInitialKeyOf(book, 116);
  assert.equal(host.shelfCaseInitialUri(book), 'file:///cache/initial.png');
  assert.equal(host.shelfCaseInitialUri({ bookUrl: 'other', name: '大哥' }), '');
  host.shelfCoverDimOpacity = () => 0.2; assert.equal(host.shelfCaseInitialUri(book), '', 'dimming changed');
  host.shelfCoverDimOpacity = () => 0; host.getShelfCoverList = () => ['/new.jpg'];
  assert.equal(host.shelfCaseInitialUri(book), '', 'the book has a cover now');
}
SortHelper.releaseReadTimes();
timers.clear();

console.log('PASS shelf animation: real finish callback, high-refresh request, stable return target and deferred/coalesced refresh');
