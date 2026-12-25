// Execute the comic reader's actual state machine with platform doubles.
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(source.replace(/^import .*;\r?\n/gm, '')
  .replace(/^export /gm, ''));
const draws = [];
const stationaryDraws = [];
const lifts = [];
const spines = [];
const ripples = [];
const sandbox = vm.createContext({ console, setTimeout, clearTimeout, setInterval, clearInterval,
  TouchType: { Down: 0, Up: 1, Move: 2, Cancel: 3 },
  ReaderHaptics: { pageTurned() {} }, ReaderInputKind: { NOVEL: 1, COMIC: 2, PDF: 4 }, applyReaderTurnFrameRate() {},
  CanvasRenderingContext2D: class {
    clearRect() {} fillRect() {} save() {} restore() {}
    drawImage(...args) { stationaryDraws.push({args, operation: this.globalCompositeOperation}); }
  }, RenderingContextSettings: class {},
  ReaderEmulationFlipPainter: class {
    fingers = []; releases = 0; clears = 0; remaining = -1;
    draw(...args) { draws.push(['3d', ...args]); }
    dragCorner(x, y) { this.fingers.push([x,y]); }
    releaseCorner() { this.releases++; }
    clearCorner() { this.clears++; }
    flatRemainingFraction(...args) { this.remainingArgs = args; return this.remaining; }
  },
  ReaderEmulationFlipRegion: { TOP: 0, MIDDLE: 1, BOTTOM: 2 }, ReaderComicRetryRegistry: class {},
  ReaderLiftTurnSetup: class {},
  ReaderLiftTurnStage: class {
    controller = {}; setup = null;
    ready() { return this.setup !== null; }
    open(setup) { this.setup = setup; lifts.push(setup); }
    draw(progress) { draws.push(['lift', progress]); }
    close() { this.setup = null; }
  },
  ReaderRippleTurnSetup: class {},
  ReaderRippleTurnStage: class {
    content = {}; setup = null; disposed = false;
    ready() { return this.setup !== null; }
    open(setup) { this.setup = setup; ripples.push(setup); return true; }
    draw(progress) { draws.push(['ripple', progress]); }
    close() { this.setup = null; }
    dispose() { this.close(); this.disposed = true; }
  },
  READER_SPREAD_SPINE_WIDTH: 28, readerSpreadSpineRaster: left => ({ left }),
  ReaderPageRasterizer: { paintSpine: (bitmap, spine) => spines.push([bitmap.id, spine.left]) },
});
vm.runInContext(compile(readEtsModule('core/reader/ReaderPageTurnAnimation.ts')) +
  '\nglobalThis.Animation = ReaderPageTurnAnimation;', sandbox);
vm.runInContext(compile(readEtsModule('core/reader/ReaderLiftTurnGeometry.ts')) +
  '\nglobalThis.Lift = ReaderLiftTurnGeometry;', sandbox);
vm.runInContext(compile(readEtsModule('core/reader/ReaderRippleTurnGeometry.ts')) +
  '\nglobalThis.Ripple = ReaderRippleTurnGeometry;', sandbox);
vm.runInContext(compile(readEtsModule('core/reader/ReaderComicProcessing.ts')), sandbox);
vm.runInContext(compile(readEtsModule('utils/GestureFingers.ets')), sandbox);
vm.runInContext(compile(readEtsModule('core/reader/ReaderAirSwipe.ets')), sandbox);
vm.runInContext(compile(readEtsModule('core/reader/ReaderComicSettings.ets')) +
  '\nglobalThis.Settings = ReaderComicSettings;', sandbox);
const src = readEtsModule('components/reader/ReaderComicPagedView.ets');
const controllerStart = src.indexOf('export class ReaderComicPagedController');
const controller = src.slice(controllerStart, src.indexOf('\n}', controllerStart) + 2);
const start = src.indexOf('export struct ReaderComicPagedView');
const logic = src.slice(start, src.indexOf('  @Builder', start))
  .replace('export struct', 'class').replace(/@(State|Prop|Watch)(\('[^']*'\))?\s*/g, '') + '\n}';
vm.runInContext(compile(controller) + '\n' + stripTypeScriptTypes(logic) +
  '\nglobalThis.View = ReaderComicPagedView;', sandbox);
const A = sandbox.Animation;
assert.deepEqual(Array.from(A.types()), [0, 1, 8, 9, 3, 4, 10, 11, 7]);
assert.deepEqual(Array.from(A.labels()), ['无动画', '平移', '推页', '揭页', '淡入', '叠页', '升起', '水波', '3D仿真']);
// 已下线的「仿真」（旧存储值 6）读出来按「3D仿真」处理。
assert.equal(A.normalize(A.RETIRED_SIMULATION), A.THREE_D);
assert.equal(sandbox.Settings.parse('{}').pageTurnAnimation, A.SLIDE);
for (const type of A.types()) {
  const settings = new sandbox.Settings();
  settings.pageTurnAnimation = type;
  assert.equal(settings.copy().pageTurnAnimation, type);
  assert.equal(sandbox.Settings.parse(settings.toJson()).pageTurnAnimation, type);
}
for (const value of [NaN, Infinity, -1, 2, 5, 100]) assert.equal(A.normalize(value), A.SLIDE);

function make(type, rtl = false, dual = false) {
  const view = new sandbox.View();
  const animators = [], snapshots = [], changes = [], crosses = [], boundaries = [];
  view.pages = ['a', 'b', 'c', 'd', 'e', 'f'];
  view.viewWidth = 400; view.viewHeight = 800; view.animationType = type;
  view.rightToLeft = rtl; view.dualPage = dual; view.spreadIndex = 1;
  view.canvasReady = true;
  view.getUIContext = () => ({ vp2px: n => n * 2,
    createAnimator: options => {
      const animator = { options, play() {}, cancel() {}, onFrame() {}, onFinish() {} };
      animators.push(animator); return animator;
    },
    getComponentSnapshot: () => ({ get: async id => {
      function bitmapFor(key) {
        const bitmap = { id: key, released: false, size: {width: 800, height: 1600}, crops: [],
          async getImageInfo() { return {size: {...this.size}}; },
          async crop(rect) { this.crops.push(rect); this.size = {...rect.size}; },
          async clone() { return bitmapFor(key + ':stationary'); },
          release() { this.released = true; return Promise.resolve(); } };
        snapshots.push(bitmap); return bitmap;
      }
      return bitmapFor(id);
    } }),
  });
  view.onPageChanged = index => changes.push(index);
  view.onCrossChapter = dir => crosses.push(dir);
  view.onBoundary = dir => boundaries.push(dir);
  return { view, animators, snapshots, changes, crosses, boundaries };
}
async function launched(view) {
  // Let snapshot capture/layout and async animation setup finish.
  await new Promise(resolve => setTimeout(resolve, view.usesCurl() ? 25 : 0));
}
function complete(harness) {
  const animator = harness.animators.at(-1);
  if (animator) { animator.onFrame(animator.options.end); animator.onFinish(); }
}

// Inspect the first drag frame BEFORE snapshot readiness, not just the settled animator.
for (const type of A.types()) for (const rtl of [false, true]) for (const direction of [-1, 1]) {
  const h = make(type, rtl), v = h.view;
  v.handlePanStart();
  v.handlePanUpdate({ offsetX: v.turnOffset(direction) * 0.1, offsetY: 0 });
  if (type === A.NONE || type === A.FADE || v.usesCurl()) {
    assert.equal(v.slotX(v.spreadIndex), 0, `type ${type}: first drag must not translate current page`);
    if (v.usesCurl()) {
      assert.equal(v.curlReady, false);
      assert.equal(v.slotOpacity(v.spreadIndex), 1);
      assert.equal(v.slotOpacity(v.spreadIndex + direction), 0);
    }
  } else if (type === A.STACK) {
    const stationary = direction > 0 ? v.spreadIndex : v.spreadIndex - 1;
    assert.equal(v.slotX(stationary), 0, 'stack must start as an overlay, not a two-page slide');
  } else if (type === A.REVEAL) {
    // 揭页：往后翻时当前跨页跟手、下一跨页不动；往前翻时上一跨页盖回来、当前跨页不动。
    const moving = v.spreadIndex + v.revealMovingSlot();
    const resting = direction > 0 ? v.spreadIndex + 1 : v.spreadIndex;
    assert.equal(v.slotX(resting), 0, 'reveal keeps the uncovered page still');
    const k = moving - v.spreadIndex;
    assert.equal(v.slotX(moving), (rtl ? -k : k) * v.viewW() + v.dragOffset, 'reveal moving page follows the finger');
  } else {
    assert.equal(v.slotX(v.spreadIndex), v.dragOffset, 'slide should still follow the finger');
  }
  v.aboutToDisappear();
}

for (const type of A.types()) for (const rtl of [false, true]) for (const dual of [false, true]) {
  for (const direction of [-1, 1]) {
    const h = make(type, rtl, dual), v = h.view;
    assert.equal(v.dragDirection(v.turnOffset(direction)), direction);
    v.turn(direction); await launched(v);
    if (type === A.NONE) assert.equal(h.animators.length, 0);
    else {
      const a = h.animators.at(-1);
      a.onFrame(a.options.end / 2);
      v.drawCurl();
      if (type === A.LIFT) {
        assert.deepEqual(draws.at(-1), ['lift', 0.5], '升起按翻过的比例画');
        const setup = lifts.at(-1);
        assert.equal(setup.direction, direction); assert.equal(setup.mirrored, rtl);
        assert.equal(setup.front.crops.length + setup.back.crops.length, 0, '双页也是整张升起，不裁成半页');
        assert.equal(spines.splice(0).length, dual ? 2 : 0, '双页的中缝跟着纸走');
        assert.equal(a.options.duration, sandbox.Lift.DURATION);
        assert.equal(v.slotX(v.spreadIndex + direction), 0);
      } else if (type === A.RIPPLE) {
        assert.deepEqual(draws.at(-1), ['ripple', 0.5], '水波按翻过的比例画');
        const setup = ripples.at(-1);
        assert.deepEqual([setup.origin.x, setup.origin.y], [(direction > 0) !== rtl ? 400 : 0, 400],
          '没有点按位置时从翻页那一侧的中间荡开');
        assert.equal(setup.oldPage.crops.length + setup.newPage.crops.length, 0, '双页也是整张翻，不裁成半页');
        assert.equal(spines.splice(0).length, dual ? 2 : 0, '双页的中缝也要在贴图里');
        assert.equal(a.options.duration, sandbox.Ripple.DURATION);
        assert.equal(v.slotX(v.spreadIndex + direction), 0);
      } else if (v.usesCurl()) {
        const draw = draws.at(-1);
        assert.equal(draw[0], '3d');
        const physical = rtl ? -direction : direction;
        assert.equal(draw[7], physical, 'physical curl direction');
        if (type === A.THREE_D) {
          assert.equal(draw[9], dual, 'Actual paired pages use the half-leaf painter');
          if (dual) {
            assert.equal(draw[10], 200); assert.equal(draw[11], 200);
            assert.equal(v.curlFront.crops[0].x, physical > 0 ? 400 : 0, 'Turning front crop');
            assert.equal(v.curlBack.crops[0].x, physical > 0 ? 0 : 400, 'Opposite target crop');
            assert.equal(v.curlStationary.crops[0].x, physical > 0 ? 0 : 400, 'Stationary crop');
            const stationary = stationaryDraws.at(-1);
            assert.equal(stationary.operation, 'destination-over', 'Stationary half stays below folded paper');
            assert.deepEqual(stationary.args.slice(1), [physical > 0 ? 0 : 200, 0, 200, 800]);
          }
        }
        assert.equal(v.slotX(v.spreadIndex + direction), 0);
      }
      complete(h);
    }
    assert.deepEqual(h.changes, [(1 + direction) * (dual ? 2 : 1)]);
    assert.equal(v.animating, false);
    assert.equal(v.dragOffset, 0);
    assert.equal(v.curlReady, false);
    v.aboutToDisappear();
  }
}

// 升起跟手：抬起的那条边跟着手指走，翻不翻仍看手指走了多远。
for (const rtl of [false, true]) for (const direction of [-1, 1]) for (const share of [0.08, 0.6]) {
  const h = make(A.LIFT, rtl), v = h.view;
  v.handlePanStart();
  v.handlePanUpdate({ offsetX: v.turnOffset(direction) * share, offsetY: 0 });
  await launched(v);
  const progress = direction > 0 ? v.turnProgress() : 1 - v.turnProgress();
  const edge = sandbox.Lift.pose(400, 800, false, 1, progress).leadingEdge() / 400;
  assert.ok(Math.abs(edge - (direction > 0 ? 1 - share : share)) < 0.01, `抬起的边在 ${edge}`);
  v.handlePanEnd({ velocityX: 0 }); await launched(v); complete(h);
  assert.deepEqual(h.changes, share > 0.5 ? [1 + direction] : []);
  assert.equal(v.liftStage.ready(), false); assert.equal(v.dragOffset, 0);
  v.aboutToDisappear();
}

// 水波：点哪里从哪里荡开，用过一次就不再算数；拖动时圆心在按下处、圈边停在手指走到的地方。
{
  const h = make(A.RIPPLE), v = h.view;
  v.onTap = () => v.turn(1);
  v.handleSingleTap({ fingerList: [{ localX: 330, localY: 620 }] }); await launched(v); complete(h);
  assert.deepEqual([ripples.at(-1).origin.x, ripples.at(-1).origin.y], [330, 620]);
  v.ripplePressAt -= sandbox.Ripple.PRESS_VALID_MS;
  v.turn(-1); await launched(v); complete(h);
  assert.deepEqual([ripples.at(-1).origin.x, ripples.at(-1).origin.y], [0, 400], '隔久了的按键翻页不沿用旧位置');
  const stage = v.rippleStage; v.aboutToDisappear(); assert.ok(stage.disposed, '离开时要放掉原生节点');
}
for (const rtl of [false, true]) for (const direction of [-1, 1]) for (const share of [0.08, 0.6]) {
  const h = make(A.RIPPLE, rtl), v = h.view;
  const dx = v.turnOffset(direction) * share, x = dx < 0 ? 340 : 60;
  v.handlePanStart({ offsetX: dx * 0.1, offsetY: 4, fingerList: [{ localX: x + dx * 0.1, localY: 504 }] });
  v.handlePanUpdate({ offsetX: dx, offsetY: 0 }); await launched(v);
  const origin = ripples.at(-1).origin;
  assert.ok(Math.abs(origin.x - x) < 0.01 && Math.abs(origin.y - 500) < 0.01, '圆心在按下处，不在手势认出来的地方');
  const ring = sandbox.Ripple.radius(v.turnProgress(), sandbox.Ripple.reach(400, 800, origin.x, origin.y));
  assert.ok(Math.abs(ring - Math.abs(dx)) < 0.5, `圈边在 ${ring}`);
  v.handlePanEnd({ velocityX: 0 }); await launched(v); complete(h);
  assert.deepEqual(h.changes, share > 0.5 ? [1 + direction] : []);
  assert.equal(v.rippleStage.ready(), false); assert.equal(v.dragOffset, 0); assert.equal(v.rippleOrigin, null);
  v.aboutToDisappear();
}

// The 3D gesture uses the same corner/release lifecycle as the novel reader, in both reading directions.
for (const rtl of [false, true]) for (const direction of [-1,1]) for (const y of [60,400,740]) {
  const h = make(A.THREE_D, rtl, true), v = h.view;
  const physical = rtl ? -direction : direction;
  const finger = {localX: physical > 0 ? 320 : 80, localY: y};
  v.handlePanStart({fingerList: [finger]});
  const region = y < 800/3 ? 0 : y > 1600/3 ? 2 : 1;
  assert.equal(v.curlRegion, region);
  v.handlePanUpdate({offsetX: v.turnOffset(direction)*.3, offsetY: 0, fingerList: [finger]});
  await launched(v); v.drawCurl();
  assert.equal(draws.at(-1)[8], region, 'Drag region reaches painter');
  assert.deepEqual(v.emulationPainter.fingers.at(-1), [finger.localX, finger.localY]);
  assert.equal(v.emulationPainter.clears, 1, 'Starting snapshot capture must preserve the finger grab');
  v.emulationPainter.remaining = .4;
  v.handlePanEnd({velocityX: 0}); await launched(v);
  assert.equal(v.emulationPainter.releases, 1);
  assert.deepEqual(v.emulationPainter.remainingArgs, [200,200]);
  assert.equal(h.animators.at(-1).options.easing, 'cubic-bezier(0.3, 0.4, 0.7, 1)');
  complete(h); v.aboutToDisappear();
}
// Full-width odd tail pages and chapter hint cards must never be cut into half images.
for (const rtl of [false,true]) {
  const h = make(A.THREE_D, rtl, true), v = h.view;
  v.pages = ['a','b','c','d','e'];
  assert.equal(v.usesDoublePageCurl(1), false);
  v.spreadIndex = 2; assert.equal(v.usesDoublePageCurl(-1), false);
  v.spreadIndex = 0; v.prevChapterTitle = 'previous'; v.prevChapterPages = ['a','b','c'];
  assert.equal(v.usesDoublePageCurl(-1), false);
  v.prevChapterPages = ['a','b']; assert.equal(v.usesDoublePageCurl(-1), true);
  v.prevChapterPages = []; assert.equal(v.usesDoublePageCurl(-1), false);
  v.aboutToDisappear();
}
// All three textures are retired after a double-leaf turn.
const retirement = make(A.THREE_D, false, true);
retirement.view.turn(1); await launched(retirement.view); complete(retirement);
await new Promise(resolve => setTimeout(resolve, 60));
assert.equal(retirement.snapshots.length, 3);
assert.ok(retirement.snapshots.every(p => p.released)); retirement.view.aboutToDisappear();

// Cancellation during half-page preparation releases unpublished clones as well as both snapshots.
const cropping = make(A.THREE_D, false, true);
let resumeCrop;
cropping.view.cropCurlHalf = () => new Promise(resolve => { resumeCrop = resolve; });
cropping.view.turn(1); await launched(cropping.view);
const capture = cropping.view.captureTask;
assert.equal(typeof resumeCrop, 'function');
cropping.view.aboutToDisappear(); resumeCrop(); await capture;
assert.ok(cropping.snapshots.every(p => p.released));
assert.equal(cropping.view.curlStationary, null); assert.equal(cropping.animators.length, 0);

for (const rtl of [false,true]) for (const direction of [-1,1]) {
  const h = make(A.THREE_D, rtl, true), v = h.view;
  v.spreadIndex = direction > 0 ? 2 : 0;
  v.prevChapterTitle = 'previous'; v.nextChapterTitle = 'next';
  v.prevChapterPages = ['p1','p2']; v.nextChapterPages = ['n1','n2'];
  v.turn(direction); await launched(v);
  assert.equal(v.curlDualPage, true); complete(h);
  assert.deepEqual(h.crosses, [direction]);
  v.animating = false; v.settleBack(); await launched(v); complete(h);
  assert.equal(v.dragOffset, 0); assert.equal(v.curlStationary, null);
  assert.deepEqual(h.changes, []); v.aboutToDisappear();
}

const zoom = make(A.THREE_D, false, true), zv = zoom.view;
zv.applyZoom(2,0,0); zv.handlePanStart({fingerList: [undefined, {localX:320,localY:700}]});
zv.handlePanUpdate({offsetX:-80,offsetY:10,fingerList:[{localX:240,localY:710}]});
zv.handlePanEnd({velocityX:0});
assert.equal(zv.emulationPainter.fingers.length, 0, 'Zoomed-image panning must not pull a paper corner');
assert.equal(zv.dragOffset, 0); assert.equal(zoom.snapshots.length, 0); zv.aboutToDisappear();

// 系统“隔空滑动屏幕”模拟的竖滑：上滑下一页、下滑上一页，滑动手势的结束先到还是后到都只翻一页；放大后不翻。
for (const type of A.types()) for (const rtl of [false, true]) for (const panFirst of [false, true]) {
  for (const direction of [-1, 1]) for (const zoomed of [false, true]) {
    const h = make(type, rtl), v = h.view;
    if (zoomed) v.applyZoom(2, 0, 0);
    const event = (kind, y, ms) => {
      const point = { id: 0, windowX: 340, windowY: y };
      return { type: kind, timestamp: ms * 1e6, touches: kind === 1 ? [] : [point], changedTouches: [point] };
    };
    const from = 400, to = from - direction * 280;
    const finger = y => ({ offsetX: 0, offsetY: y - from, velocityX: 0, fingerList: [{ localX: 340, localY: y }] });
    v.handleTouch(event(0, from, 0));
    for (let i = 1; i <= 20; i++) {
      const y = from + (to - from) * i / 20;
      v.handleTouch(event(2, y, i * 15));
      if (i === 1) v.handlePanStart(finger(y));
      v.handlePanUpdate(finger(y));
      if (!zoomed) assert.equal(v.dragOffset, 0, '竖滑过程中页面不动');
    }
    if (panFirst) v.handlePanEnd(finger(to));
    v.handleTouch(event(1, to, 310));
    if (!panFirst) v.handlePanEnd(finger(to));
    await launched(v); complete(h);
    assert.deepEqual(h.changes, zoomed ? [] : [1 + direction], `type ${type} rtl ${rtl} panFirst ${panFirst}`);
    v.aboutToDisappear();
  }
}

// Fade and stack must keep the target above/below the current page as appropriate.
for (const rtl of [false, true]) {
  const fade = make(A.FADE, rtl).view;
  fade.dragOffset = fade.turnOffset(-1) / 2;
  assert.equal(fade.slotOpacity(0), 0.5);
  assert.equal(fade.slotOpacity(1), 1);
  assert.ok(fade.slotZIndex(0) > fade.slotZIndex(1));
  const stack = make(A.STACK, rtl).view;
  stack.dragOffset = stack.turnOffset(1) / 2;
  assert.equal(stack.slotX(1), 0);
  assert.ok(stack.slotZIndex(2) > stack.slotZIndex(1));
  stack.dragOffset = stack.turnOffset(-1) / 2;
  assert.equal(stack.slotX(0), 0);
  assert.ok(stack.slotZIndex(1) > stack.slotZIndex(0));
}

// Cross-chapter handoff, including no-animation's held target and rollback.
for (const type of A.types()) for (const rtl of [false, true]) {
  const h = make(type, rtl), v = h.view;
  v.spreadIndex = 5; v.nextChapterTitle = 'next'; v.nextChapterPages = ['next1', 'next2'];
  v.turn(1); await launched(v); complete(h);
  assert.deepEqual(h.crosses, [1]);
  assert.equal(v.slotOpacity(6), 1);
  assert.equal(v.animating, true);
  v.animating = false;
  v.settleBack(); await launched(v); complete(h);
  assert.equal(v.animating, false); assert.equal(v.dragOffset, 0);
  assert.deepEqual(h.changes, []);
  v.aboutToDisappear();
}

// A canceled short drag does not commit; stale completion cannot undo a new layout.
for (const type of A.types()) {
  const h = make(type), v = h.view;
  v.dragOffset = -20;
  v.handlePanEnd({ velocityX: 0 }); await launched(v); complete(h);
  assert.deepEqual(h.changes, []); assert.equal(v.dragOffset, 0);
  v.turn(1); await launched(v);
  v.pageIndex = 4; v.onLayoutChanged();
  complete(h);
  assert.equal(v.spreadIndex, 4); assert.equal(v.animating, false);
  v.aboutToDisappear();
}

// Dispose while capture is pending; no late animation or retained bitmap may survive.
for (const type of [A.THREE_D, A.LIFT]) {
  const slow = make(type), v = slow.view;
  const context = v.getUIContext();
  let resolveSnapshot;
  const bitmap = { released: false, release() { this.released = true; return Promise.resolve(); } };
  context.getComponentSnapshot = () => ({ get: () => new Promise(resolve => { resolveSnapshot = resolve; }) });
  v.getUIContext = () => context;
  v.handlePanStart();
  v.handlePanUpdate({ offsetX: -120, offsetY: 0 });
  await launched(v);
  assert.equal(typeof resolveSnapshot, 'function');
  assert.equal(v.slotX(v.spreadIndex), 0, 'a slow capture must not expose a slide');
  assert.equal(v.slotOpacity(v.spreadIndex), 1);
  v.handlePanCancel();
  assert.equal(v.dragOffset, 0);
  resolveSnapshot(bitmap);
  await launched(v);
  assert.equal(bitmap.released, true);
  assert.equal(slow.animators.length, 0, 'canceling a pending capture must not start a late return animation');
  assert.equal(v.curlReady, false);
  assert.deepEqual(slow.changes, []);
  v.aboutToDisappear();
}
const pending = make(A.THREE_D);
pending.view.turn(1); pending.view.aboutToDisappear(); await launched(pending.view);
assert.equal(pending.animators.length, 0); assert.equal(pending.view.curlFront, null);
const captureFailure = make(A.THREE_D);
captureFailure.view.getUIContext = () => ({
  getComponentSnapshot: () => ({ get: async () => { throw new Error('expected snapshot failure'); } }),
  createAnimator: options => {
    const a = { options, play() {}, cancel() {} }; captureFailure.animators.push(a); return a;
  },
});
captureFailure.view.turn(1); await launched(captureFailure.view); complete(captureFailure);
assert.equal(captureFailure.animators.length, 0, 'snapshot failure must not replace curl with a slide');
assert.deepEqual(captureFailure.changes, [2]); captureFailure.view.aboutToDisappear();

// Both menu material branches obey the switch; shared catalog feeds novel and comic settings.
const reader = readEtsModule('pages/ReadBook.ets');
assert.equal((reader.match(/if \(this.readerUseChapterQuickJump\) \{\s*this.readerQuickJumpMenuPanel\((true|false)\)/g)||[]).length,2);
assert.match(reader, /chapterLabel: this.isReaderComicModeActive\(\) \? '话数' : '章节'/);
assert.match(reader, /return this.readerUseChapterQuickJump \? this.readerQuickJumpHeight\(\) \+ 58 : 56;/);
assert.match(reader, /animationOptions: this.pageTurnAnimationOptions\(true\)/);
assert.match(reader, /ReaderPageTurnAnimation.labels\(horizontal\)/);
// 横竖屏分开设置翻页动画（adb9b1dd）：竖屏仍取 pageTurnAnimation，宽屏取 widePageTurnAnimation。
assert.match(reader, /animationType: this.readerComicPageTurnAnimation\(\)/);
assert.match(reader, /readerComicPageTurnAnimation\(\): number \{\s*return this.readerComicWideActive\(\) \? this.readerComicSettings.widePageTurnAnimation :\s*this.readerComicSettings.pageTurnAnimation;/);
assert.match(readEtsModule('components/reader/ReaderLayoutElementSettingsPanel.ets'),
  /if \(!this.comicMode[^)]*\) \{\s*this.toggleRow\('使用快速朗读组件'/);
assert.match(readEtsModule('components/reader/ReaderComicSettingsPanels.ets'),
  /if \(this.paged\(\)\) \{\s*this.animationRow\('翻页动画'/);
assert.match(readEtsModule('components/reader/ReaderComicSettingsPanels.ets'),
  /animationRow\(title: string, wide: boolean\) \{\s*ReaderSettingSelectRow\(\{\s*title: title,[\s\S]*?selected: wide \? this\.wideAnimationSelected : this\.animationSelected,/);
console.log('Comic animation checks passed: settings, every effect, LTR/RTL, single/dual, cancel, cross-chapter, disposal and layout gates.');
