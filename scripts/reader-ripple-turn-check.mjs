// 「水波」翻页：圆心、跟手换算与波纹高低，正文页与截图翻页层怎么用它们，以及折弯两页的网格（ripple_mesh.cpp）。
// 网格用本机 C++ 编译器编成命令行工具来核对；没有编译器时只查 ArkTS 那部分。
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import { projectRoot, readEtsModule } from './lib/ets-module-staging.mjs';

const context = vm.createContext({ Math });
vm.runInContext(`${stripTypeScriptTypes(readEtsModule('core/reader/ReaderRippleTurnGeometry.ts')
  .replace(/^export /gm, ''))}\nglobalThis.Ripple = ReaderRippleTurnGeometry; globalThis.ReaderRippleOrigin = ReaderRippleOrigin;`, context);
const Ripple = context.Ripple;

const PAGES = [[380, 814], [814, 380], [909, 638], [638, 909]];
for (const [width, height] of PAGES) {
  for (const [x, y] of [[0, 0], [width, height], [width / 2, height / 2], [width * 0.8, height * 0.6], [0, height / 2]]) {
    const reach = Ripple.reach(width, height, x, y);
    for (const [cornerX, cornerY] of [[0, 0], [width, 0], [0, height], [width, height]]) {
      assert.ok(Math.hypot(cornerX - x, cornerY - y) < reach, '最远的页角也要扫到');
    }
    assert.equal(Ripple.radius(0, reach), 0);
    assert.equal(Ripple.strength(0, reach), 0);
    assert.equal(Ripple.strength(1, reach), 0, '翻完时水面要平，换回真页面才不跳');
    let previous = -1;
    for (let step = 0; step <= 100; step++) {
      const radius = Ripple.radius(step / 100, reach);
      const strength = Ripple.strength(step / 100, reach);
      assert.ok(radius > previous && strength >= 0 && strength <= 1);
      previous = radius;
    }
    assert.ok(Ripple.radius(0.8, reach) > reach, '余波平静之前整页已经换完');
    // 跟手：圈边停在手指走到的地方，拖过整页也不会自己翻完。
    for (const travelled of [0, 20, 120, width * 0.6]) {
      const progress = Ripple.progressForDrag(-travelled, reach);
      if (progress < 0.97) assert.ok(Math.abs(Ripple.radius(progress, reach) - travelled) < 0.01);
    }
    assert.ok(Ripple.progressForDrag(5000, reach) <= 0.97);
  }
  const at = (vertical, direction, mirrored) => {
    const origin = Ripple.restingOrigin(width, height, vertical, direction, mirrored);
    return [origin.x, origin.y];
  };
  assert.deepEqual(at(false, 1, false), [width, height / 2]);
  assert.deepEqual(at(false, -1, false), [0, height / 2]);
  assert.deepEqual(at(false, 1, true), [0, height / 2], '右往左阅读时下一页在左边');
  assert.deepEqual(at(true, 1, false), [width / 2, height]);
  assert.deepEqual(at(true, -1, true), [width / 2, 0], '上下翻页不分左右');
}
assert.ok(Ripple.releaseDuration(0) >= 150 && Ripple.releaseDuration(1) === Ripple.DURATION);

{
  // 画布常驻全屏，压在网页和 PDF 上面：原生节点自己也要放行触摸。
  const native = fs.readFileSync(path.join(projectRoot, 'entry/src/main/cpp/reader_native/ripple_turn.cpp'), 'utf8');
  assert.match(native, /ARKUI_HIT_TEST_MODE_NONE[\s\S]{0,200}NODE_HIT_TEST_BEHAVIOR/);
}

const near = (actual, expected, message) => assert.ok(Math.abs(actual - expected) < 0.5, `${message}：${actual} ≠ ${expected}`);

{
  // 正文阅读页：圆心取按下处，同一次翻页不换；跟手时圈边停在手指走到的距离上。
  const source = readEtsModule('pages/ReadBook.ets');
  const method = name => {
    const start = source.search(new RegExp(`^  private ${name}\\(`, 'm'));
    assert.ok(start >= 0, name);
    return source.slice(start, source.indexOf('\n  }', start) + 4);
  };
  let now = 10000;
  const Page = vm.runInNewContext(stripTypeScriptTypes(`class Page {
    ${['readerRippleDragOffset', 'readerRippleTurnOrigin'].map(method).join('\n')} }; Page`),
  { Math, Date: { now: () => now }, ReaderRippleTurnGeometry: Ripple });
  const make = fields => Object.assign(new Page(), { readerPanActive: false, readerRippleOrigin: null, readerRipplePress: null,
    readerRipplePressAt: 0, pageSlideDirection: 1, getPageTurnWidth: () => 380, getReaderPageCurlCanvasHeight: () => 814,
    isVerticalPageTurnAnimation: () => false }, fields);
  const tapped = make({ readerRipplePress: { x: 300, y: 600 }, readerRipplePressAt: now - 200 });
  assert.equal(tapped.readerRippleTurnOrigin().x, 300);
  tapped.readerRippleOrigin = null;
  assert.equal(tapped.readerRippleTurnOrigin().x, 380, '一次点按只用一回，紧接着的按键翻页从侧边荡开');
  const stale = make({ readerRipplePress: { x: 300, y: 600 }, readerRipplePressAt: now - 5000, pageSlideDirection: -1 });
  assert.deepEqual([stale.readerRippleTurnOrigin().x, stale.readerRippleTurnOrigin().y], [0, 407]);
  const dragged = make({ readerPanActive: true, readerRipplePress: { x: 320, y: 500 }, readerRipplePressAt: now });
  now += 8000;
  for (const [offset, distance] of [[-90, 380], [140, 380], [-200, 814]]) {
    const moved = dragged.readerRippleDragOffset(offset, distance);
    assert.equal(Math.sign(moved), Math.sign(offset));
    near(Ripple.radius(Math.abs(moved) / distance, Ripple.reach(380, 814, 320, 500)), Math.abs(offset), '圈边要跟着手指');
  }
  dragged.readerRippleOrigin = null;
  assert.equal(dragged.readerRippleTurnOrigin().x, 320, '拖着不放又换方向，圆心还在按下处');
}

{
  // EPUB 文件排版与 PDF 的截图翻页层：点按、拖动、收回、朗读跟随，目标页从占位换成真页面时圆心不变。
  const source = readEtsModule('components/reader/ReaderSnapshotPageTurn.ets');
  const start = source.indexOf('export struct ReaderSnapshotPageTurn');
  const logic = source.slice(start, source.indexOf('  // 两张截图（起点、目标页）的摆放', start)).replace('export struct', 'class')
    .replace(/@(State|Prop|Watch)(\('[^']*'\))?\s*/g, '') + '\n}';
  const opened = [], animators = [], calls = [];
  let page = 0, live = null;
  const scope = vm.createContext({ console: { info() {}, warn: console.warn }, setTimeout, clearTimeout, Math, Date, Uint8Array,
    Uint32Array, Number, TouchType: { Down: 0, Up: 1, Move: 2, Cancel: 3 }, TOUCH_SLOP: 12, DIRECTION_RATIO: 0.8, COMMIT_RATIO: 0.1,
    FLICK_RATIO: 0.03, FLICK_VELOCITY: 800, COMMIT_MIN_DISTANCE: 18, ReaderRippleTurnGeometry: Ripple,
    ReaderRippleOrigin: vm.runInContext('ReaderRippleOrigin', context), ReaderHaptics: { pageTurned() {} },
    ReaderInputKind: { NOVEL: 1 }, applyReaderTurnFrameRate() {}, CanvasRenderingContext2D: class { clearRect() {} },
    RenderingContextSettings: class {}, ReaderEmulationFlipRegion: { BOTTOM: 2 },
    ReaderEmulationFlipPainter: class { clearCorner() {} releaseCorner() {} },
    ReaderLiftTurnStage: class { ready() { return false; } close() {} }, ReaderRippleTurnSetup: class {},
    ReaderRippleTurnStage: class {
      open(setup) { live = setup; opened.push(setup); return true; } ready() { return live !== null; }
      draw(progress) { this.progress = progress; } close() { live = null; } dispose() { live = null; calls.push('dispose'); }
    } });
  vm.runInContext(stripTypeScriptTypes(readEtsModule('core/reader/ReaderPageTurnAnimation.ts').replace(/^export /gm, '')) +
    '\nglobalThis.ReaderPageTurnAnimation = ReaderPageTurnAnimation;', scope);
  vm.runInContext(`${stripTypeScriptTypes(logic.replace(/: ReaderSnapshotTurn(Host|Controller) = new [^;]+;/g, ';'))}
    globalThis.View = ReaderSnapshotPageTurn;`, scope);
  const bitmap = name => ({ name, release: () => Promise.resolve() });
  const view = new scope.View();
  Object.assign(view, { animationType: scope.ReaderPageTurnAnimation.RIPPLE, viewWidth: 380, viewHeight: 814, controller: {},
    samplePaper: async () => '#FFFFFF', placeholder: () => bitmap('paper'), captureFresh: async () => bitmap(`page-${page}`),
    host: { capture: async () => bitmap(`page-${page}`), textureKey: () => `${page}`, claimsDrag: () => false,
      advance: async direction => { page += direction; return true; }, revert: async direction => { page -= direction; },
      committed: direction => calls.push(direction), activeChanged() {} },
    getUIContext: () => ({ vp2px: n => n * 3, createAnimator: options => {
      const animator = { options, play() {}, cancel() {} }; animators.push(animator); return animator;
    } }) });
  view.aboutToAppear();
  const wait = () => new Promise(resolve => setTimeout(resolve, 60));
  const touch = (type, x, y) => view.controller.touch({ type, touches: type === 1 ? [] : [{ x, y }], changedTouches: [{ x, y }] });
  const finish = async () => { animators.at(-1).onFinish(); await wait(); };

  touch(0, 310, 640); touch(1, 310, 640); view.controller.turn(1); await wait();
  assert.deepEqual([opened.at(-1).origin.x, opened.at(-1).origin.y], [310, 640], '点哪里从哪里荡开');
  assert.deepEqual([opened.at(-1).oldPage.name, opened.at(-1).newPage.name], ['page-0', 'page-1']);
  assert.equal(animators.at(-1).options.duration, Ripple.DURATION);
  assert.equal(view.sheetX?.(false) ?? 0, 0);
  await finish();
  assert.deepEqual(calls.splice(0), [1]); assert.equal(live, null); assert.equal(view.rippleOrigin, null);

  view.controller.turn(1, true); await wait();
  assert.deepEqual([opened.at(-1).origin.x, opened.at(-1).origin.y], [380, 407], '朗读跟随从翻页那一侧的中间荡开');
  await finish(); calls.length = 0;

  for (const [dx, turns] of [[90, true], [20, false]]) {
    const from = page, first = opened.length;
    touch(0, 60, 300); touch(2, 60 + dx * 0.7, 300); touch(2, 60 + dx, 300);
    await wait();
    assert.equal(opened[first].newPage.name, 'paper', '截图没好时先用纸色顶上，立刻跟手');
    assert.equal(opened.at(-1).newPage.name, `page-${from - 1}`);
    assert.ok(opened.slice(first).every(setup => setup.origin.x === 60 && setup.origin.y === 300), '换成真页面时圆心不能跳');
    near(Ripple.radius(view.progress(), Ripple.reach(380, 814, 60, 300)), dx, '圈边要跟着手指');
    await new Promise(resolve => setTimeout(resolve, 90));
    touch(1, 60 + dx, 300); await wait();
    assert.equal(animators.at(-1).options.easing, turns ? Ripple.TAP_EASING : Ripple.CANCEL_EASING);
    await finish();
    assert.equal(page, turns ? from - 1 : from, '拖得不够远要收回去');
    assert.deepEqual(calls.splice(0), turns ? [-1] : []); assert.equal(live, null);
  }
  view.aboutToDisappear();
  assert.deepEqual(calls, ['dispose'], '离开时要放掉原生节点');
}

const compiler = ['c++', 'g++', 'clang++'].find(name => spawnSync(name, ['--version']).status === 0);
if (!compiler) {
  console.log('PASS（部分）: 没有 C++ 编译器，水波的网格没有核对');
  process.exit(0);
}
const work = fs.mkdtempSync(path.join(os.tmpdir(), 'reader-ripple-'));
const nativeDir = path.join(projectRoot, 'entry/src/main/cpp/reader_native');
const tool = path.join(work, 'dump');
execFileSync(compiler, ['-std=c++17', '-O1', '-Wall', '-Wextra', `-I${nativeDir}`,
  path.join(projectRoot, 'scripts/native/ripple_mesh_dump.cpp'), path.join(nativeDir, 'ripple_mesh.cpp'), '-o', tool],
{ stdio: 'inherit' });

const waves = [];
for (const [width, height, density] of [[1140, 2442, 3], [2232, 3184, 3.5], [3184, 2232, 3.5]]) {
  for (const [fx, fy] of [[0.8, 0.66], [0, 0.5], [1, 1], [0.5, 0], [0.5, 0.5]]) {
    const reach = Ripple.reach(width / density, height / density, fx * width / density, fy * height / density);
    for (const progress of [0, 0.004, 0.02, 0.1, 0.3, 0.55, 0.74, 0.77, 0.9, 1]) {
      waves.push({ width, height, density, x: fx * width, y: fy * height, progress,
        radius: Ripple.radius(progress, reach) * density, strength: Ripple.strength(progress, reach),
        dark: waves.length % 2 });
    }
  }
}
const lines = execFileSync(tool, waves.flatMap(wave => [wave.width, wave.height, wave.density, wave.x, wave.y,
  wave.radius, wave.strength, wave.dark].map(String)), { maxBuffer: 1 << 30, encoding: 'utf8' }).trim().split('\n');
fs.rmSync(work, { recursive: true, force: true });
assert.equal(lines.length, waves.length);

let seed = 7;
const random = () => (seed = (seed * 1103515245 + 12345) >>> 0) / 0x100000000;

/** 这一点落在几个三角形里，以及按重心插值出来的取样位置与不透明度。 */
function sample(mesh, x, y) {
  const { positions, sources, colors, indices } = mesh;
  let hits = 0, found = null;
  for (let at = 0; at < indices.length; at += 3) {
    const [a, b, c] = [indices[at], indices[at + 1], indices[at + 2]];
    const ax = positions[a * 2], ay = positions[a * 2 + 1], bx = positions[b * 2], by = positions[b * 2 + 1];
    const cx = positions[c * 2], cy = positions[c * 2 + 1];
    if ((x < ax && x < bx && x < cx) || (x > ax && x > bx && x > cx) || (y < ay && y < by && y < cy) ||
      (y > ay && y > by && y > cy)) continue;
    const area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay);
    if (Math.abs(area) < 1e-9) continue;
    const u = ((bx - x) * (cy - y) - (cx - x) * (by - y)) / area;
    const v = ((cx - x) * (ay - y) - (ax - x) * (cy - y)) / area;
    const w = 1 - u - v;
    if (u < 0 || v < 0 || w < 0) continue;
    hits++;
    found = { x: u * sources[a * 2] + v * sources[b * 2] + w * sources[c * 2],
      y: u * sources[a * 2 + 1] + v * sources[b * 2 + 1] + w * sources[c * 2 + 1],
      alpha: (u * (colors[a] >>> 24) + v * (colors[b] >>> 24) + w * (colors[c] >>> 24)) / 255 };
  }
  return { hits, found };
}

waves.forEach((wave, index) => {
  const dump = JSON.parse(lines[index]);
  const label = `${wave.width}×${wave.height} 圆心 ${wave.x},${wave.y} 进度 ${wave.progress}`;
  let vertices = 0;
  for (const name of ['old', 'new', 'light']) {
    const mesh = dump[name], count = mesh.positions.length / 2;
    vertices += count;
    assert.ok(count < 65536, `${label} ${name} 顶点编号放不进 16 位`);
    assert.equal(mesh.colors.length, count);
    assert.equal(mesh.sources.length, name === 'light' ? 0 : count * 2);
    assert.ok(mesh.indices.length % 3 === 0 && mesh.indices.every(at => at < count));
    assert.ok([...mesh.positions, ...mesh.sources].every(Number.isFinite), `${label} ${name} 有非法坐标`);
    if (name !== 'light') for (let at = 0; at < count; at++) {
      const bend = Math.hypot(mesh.sources[at * 2] - mesh.positions[at * 2],
        mesh.sources[at * 2 + 1] - mesh.positions[at * 2 + 1]) / wave.density;
      assert.ok(bend < 8, `${label} 字被拽开 ${bend}vp`);
      if (wave.strength === 0) assert.ok(bend < 0.01, `${label} 水面平静时页面不能有偏移`);
    }
    if (name === 'light' && wave.strength === 0) assert.ok(mesh.colors.every(color => color >>> 24 === 0));
  }
  assert.ok(vertices < 16000, `${label} 一帧 ${vertices} 个顶点`);

  const distance = (x, y) => Math.hypot(x - wave.x, y - wave.y) / wave.density;
  const front = wave.radius / wave.density;
  const corner = Math.max(...[[0, 0], [wave.width, 0], [0, wave.height], [wave.width, wave.height]]
    .map(([x, y]) => distance(x, y)));
  assert.equal(dump.covered, front + 2 >= corner, `${label} 波前没离开整页就不能撤掉原来那页`);
  if (wave.progress === 1) assert.ok(dump.covered);
  for (let round = 0; round < 60; round++) {
    const x = random() * wave.width, y = random() * wave.height, d = distance(x, y);
    const fresh = sample(dump.new, x, y), old = sample(dump.old, x, y);
    assert.ok(fresh.hits <= 1 && old.hits <= 1, `${label} 网格叠了两遍`);
    // 圆内（交接带以里）新页必须铺满且不透明，圆外一点也不能露。弦比圆弧略靠里，留 1vp。
    if (!dump.covered && d < front + 1) assert.ok(fresh.hits === 1 && fresh.found.alpha > 0.97, `${label} 新页有缺口`);
    if (d > front + 13) assert.ok(fresh.hits === 0 || fresh.found.alpha < 0.03, `${label} 新页提前露出来`);
  }
  // 折弯的网格和平铺的整页相接的地方不能错位：最外一圈、扫完后最里一圈的偏移都是 0。
  for (const name of dump.covered ? ['new'] : ['old']) {
    const mesh = dump[name];
    for (let at = 0; at < mesh.positions.length / 2; at++) {
      const x = mesh.positions[at * 2], y = mesh.positions[at * 2 + 1], d = distance(x, y);
      const joint = name === 'old' ? d > front + 45.9 : d < front - 329.9;
      if (joint) assert.ok(Math.hypot(mesh.sources[at * 2] - x, mesh.sources[at * 2 + 1] - y) < 0.05, `${label} 接缝错位`);
    }
  }
});
console.log(`PASS: 水波翻页的圆心、跟手、平静收尾，以及 ${waves.length} 帧网格的铺满、接缝与规模`);
