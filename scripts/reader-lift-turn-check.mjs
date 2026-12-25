// 「升起」翻页：纸的姿态、跟手换算、各级模糊的铺法，以及画布每帧的开销上限。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = path => stripTypeScriptTypes(readEtsModule(path).replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, ''));
class Bitmap {
  constructor(width, height) { this.width = width; this.height = height; this.released = 0; }
  getImageInfoSync() { return { size: { width: this.width, height: this.height } }; }
  release() { this.released++; return Promise.resolve(); }
}
class Tool {
  setColor() {} setAntiAlias() {} setBlendMode(mode) { this.mode = mode; } setStrokeWidth() {} setImageFilter() {}
  setMaskFilter() {} setShaderEffect(shader) { this.shader = shader; }
}
// 与系统一样由四个角解出透视矩阵；apply 把纸面坐标换到屏幕上。
class Matrix {
  setPolyToPoly(from, to, count) {
    assert.equal(count, 4);
    const rows = [];
    from.forEach(({ x, y }, index) => {
      rows.push([x, y, 1, 0, 0, 0, -to[index].x * x, -to[index].x * y, to[index].x]);
      rows.push([0, 0, 0, x, y, 1, -to[index].y * x, -to[index].y * y, to[index].y]);
    });
    for (let column = 0; column < 8; column++) {
      let pivot = column;
      for (let row = column; row < 8; row++) if (Math.abs(rows[row][column]) > Math.abs(rows[pivot][column])) pivot = row;
      [rows[column], rows[pivot]] = [rows[pivot], rows[column]];
      if (Math.abs(rows[column][column]) < 1e-12) return false;
      for (let row = 0; row < 8; row++) {
        if (row === column) continue;
        const factor = rows[row][column] / rows[column][column];
        for (let index = column; index < 9; index++) rows[row][index] -= factor * rows[column][index];
      }
    }
    this.values = rows.map((row, index) => row[8] / row[index]);
    return true;
  }
  apply(x, y) {
    const [a, b, c, d, e, f, g, h] = this.values, w = g * x + h * y + 1;
    return { x: (a * x + b * y + c) / w, y: (d * x + e * y + f) / w };
  }
}
class Canvas {
  constructor() {
    this.meshes = []; this.images = []; this.layers = 0; this.colors = []; this.paths = 0; this.depth = 0;
    this.deepest = 0; this.matrices = []; this.masks = [];
  }
  clear() {} attachPen() {} detachPen() {} attachBrush(brush) { this.brush = brush; } detachBrush() { this.brush = null; }
  drawRect() { if (this.brush?.shader) this.masks.push(this.brush.shader); }
  save() { this.deepest = Math.max(this.deepest, ++this.depth); }
  saveLayer() { this.layers++; this.save(); }
  restore() { this.depth--; }
  clipRect(rect) { assert.ok(rect.right > rect.left && rect.bottom > rect.top, '裁切区域不能是空的'); }
  concatMatrix(matrix) { this.matrices.push(matrix); }
  drawImageRect(bitmap) { this.images.push(bitmap); this.last = bitmap; }
  drawPath() { this.paths++; }
  drawColor(alpha) { this.colors.push(alpha); }
  drawPixelMapMesh(bitmap, columns, rows, vertices, offset, colors) {
    assert.ok(this.brush, '网格贴图只认画刷');
    assert.equal(vertices.length, (columns + 1) * (rows + 1) * 2, '网格顶点数对不上格数');
    assert.equal(colors.length, (columns + 1) * (rows + 1));
    assert.ok(vertices.every(Number.isFinite), '顶点必须是有限数');
    assert.ok(colors.every(color => Number.isInteger(color) && color >= 0 && color <= 0xffffffff));
    this.meshes.push({ bitmap, columns, rows, vertices, colors });
  }
}
const sandbox = vm.createContext({ console, setTimeout: callback => { callback(); return 0; },
  image: { AllocatorType: { DMA: 1 }, PixelMapFormat: {}, AlphaType: {},
    createPixelMapUsingAllocatorSync: options => new Bitmap(options.size.width, options.size.height),
    createPixelMapSync: (buffer, options) => {
      const bitmap = new Bitmap(options.size.width, options.size.height); bitmap.heap = true; return bitmap;
    } },
  drawing: { Canvas, Matrix, Pen: Tool, Brush: Tool, SamplingOptions: class {}, ClipOp: {},
    Path: class { moveTo() {} lineTo() {} quadTo() {} cubicTo() {} close() {} },
    FilterMode: {}, TileMode: {}, BlendMode: {}, ImageFilter: { createBlurImageFilter: () => null },
    ShaderEffect: { createLinearGradient: (start, end, colors, mode, positions) => ({ start, end, colors, positions }) } } });
vm.runInContext(['core/reader/ReaderLiftTurnGeometry.ts', 'core/reader/ReaderLiftTurnPainter.ets'].map(compile).join('\n') +
  '\nObject.assign(globalThis, { Lift: ReaderLiftTurnGeometry, Painter: ReaderLiftTurnPainter, Frame: ReaderLiftTurnFrame });',
  sandbox);
const { Lift, Painter, Frame } = sandbox;

const pages = [[1140, 2442, 3], [2232, 3184, 3], [3184, 2232, 3], [720, 1280, 2]];
for (const [width, height, density] of pages) for (const vertical of [false, true]) {
  const flat = Lift.pose(width, height, vertical, density, 0);
  for (const [x, y] of [[0, 0], [width, 0], [0, height], [width, height]]) {
    assert.ok(Math.abs(flat.screenX(x, y) - x) < 1 && Math.abs(flat.screenY(x, y) - y) < 1, '起点必须严丝合缝地平放');
  }
  assert.ok(flat.blurAt(vertical ? height : width) < 0.01);
  const gone = Lift.pose(width, height, vertical, density, 1);
  const far = vertical ? gone.screenY(width / 2, height) : gone.screenX(width, height / 2);
  assert.ok(far + Lift.BLUR_VP * density < width * 0.02, `终点时整张纸连同虚边都要离开屏幕，还剩 ${far}`);
  let edge = Infinity;
  for (let step = 0; step <= 60; step++) {
    const pose = Lift.pose(width, height, vertical, density, step / 60);
    assert.ok(pose.leadingEdge() <= edge + 0.01, '抬起的边只能一路往前走');
    edge = pose.leadingEdge();
    const extent = vertical ? height : width;
    assert.ok(pose.blurAt(extent) >= pose.blurAt(0) - 1e-6, '抬得高的一边更糊');
    assert.ok(pose.heightAt(0) >= 0);
    if (step > 3 && step < 57) assert.ok(pose.heightAt(0) > 0, '另一边也要离开书面，不能连着书脊');
  }
  for (const backward of [false, true]) {
    let previous = backward ? Infinity : -Infinity;
    for (let step = 0; step <= 20; step++) {
      const travelled = step / 20;
      // 手势按 vp 换算，绘制按像素；两边算出来要是同一个姿态。
      const progress = Lift.progressForDrag(width / density, height / density, vertical, travelled, backward);
      if (step === 0) assert.equal(progress, backward ? 1 : 0);
      if (step === 20) assert.equal(progress, backward ? 0 : 1);
      assert.ok(backward ? progress <= previous : progress >= previous, '跟手进度不能倒退');
      previous = progress;
      const extent = vertical ? height : width;
      const finger = extent * (backward ? travelled : 1 - travelled);
      assert.ok(Math.abs(Lift.pose(width, height, vertical, density, progress).leadingEdge() - finger) < extent * 0.01,
        '抬起的那条边要停在手指走到的位置');
    }
  }
}
assert.equal(Lift.releaseDuration(0), Math.round(Lift.DURATION * 0.35));
assert.ok(Lift.releaseDuration(1) <= Lift.DURATION);

// 每帧开销：页面大小的位图只走 drawImageRect（渲染服务会沿用上一帧的），网格只引用堆里的小白图；
// 离屏图层有上限；平放和翻完时画面必须和真页面一致。
for (const [width, height, density] of [[1140, 2442, 3], [3184, 2232, 3.5]])
for (const vertical of [false, true]) for (const mirrored of [false, true]) for (const dark of [false, true]) {
  const painter = new Painter(), frame = new Frame();
  frame.sheet = new Bitmap(width, height); frame.under = new Bitmap(width, height);
  frame.sheetSoft = Painter.soften(frame.sheet, width, height, density);
  frame.underSoft = Painter.soften(frame.under, width, height, density, true);
  assert.equal(frame.sheetSoft.levels.length, 4);
  assert.equal(frame.underSoft.levels.length, 2, '下面那页只留用得到的两级');
  assert.equal(Painter.soften(new Bitmap(width / 4, height / 4), width, height, density, true).levels.length, 2);
  for (const level of frame.sheetSoft.levels) {
    assert.ok(level.spanX >= width + level.margin * 2 && level.margin >= level.blur * density, '模糊的虚边要留够');
  }
  Object.assign(frame, { vertical, mirrored, dark });
  frame.paper = { alpha: 255, red: 246, green: 243, blue: 236 };
  const pageBitmaps = new Set([frame.sheet, frame.under,
    ...frame.sheetSoft.levels.map(level => level.bitmap), ...frame.underSoft.levels.map(level => level.bitmap)]);
  for (let step = 0; step <= 40; step++) {
    const canvas = new Canvas();
    frame.progress = step / 40;
    painter.paint(canvas, frame, width, height, density);
    assert.equal(canvas.depth, 0, 'save 与 restore 要成对');
    assert.ok(canvas.layers <= 6, `一帧开了 ${canvas.layers} 个离屏图层`);
    assert.ok(canvas.images.length + canvas.meshes.length <= 12, `一帧贴图 ${canvas.images.length + canvas.meshes.length} 次`);
    assert.ok(canvas.images.every(bitmap => pageBitmaps.has(bitmap)));
    assert.ok(canvas.meshes.every(mesh => mesh.bitmap.heap && mesh.bitmap.width <= 8), '网格贴图每帧都要重新导入位图，不能用整页的');
    if (step === 0) { assert.equal(canvas.last, frame.sheet); assert.equal(canvas.meshes.length + canvas.colors.length, 0); }
    if (step === 40) { assert.equal(canvas.last, frame.under); assert.equal(canvas.meshes.length + canvas.colors.length, 0); }
    if (step === 0 || step === 40) continue;
    // 透视矩阵和姿态算出来的是同一张纸：四角之外，纸中间的点也要对得上。
    assert.equal(canvas.matrices.length, 1);
    const pose = Lift.pose(width, height, vertical, density, frame.progress);
    for (const [u, v] of [[0.5, 0.5], [0.25, 0.8], [0.9, 0.1]]) {
      const paperX = mirrored ? width * (1 - u) : width * u, paperY = height * v;
      const placed = canvas.matrices[0].apply(width * u, paperY), x = pose.screenX(paperX, paperY);
      assert.ok(Math.abs(placed.x - (mirrored ? width - x : x)) < 1 && Math.abs(placed.y - pose.screenY(paperX, paperY)) < 1,
        '贴图和明暗、投影用的姿态对不上');
    }
    for (const mask of canvas.masks) {
      const alphas = mask.colors.map(color => color >>> 24);
      assert.ok(alphas.every((alpha, index) => index === 0 || alpha >= alphas[index - 1]), '越高越糊，蒙版不能倒着淡');
      assert.ok(mask.positions[0] === 0 && mask.positions.at(-1) === 1);
    }
    // 纸面明暗和投影的最外一圈必须已经淡到没有，否则会切出直边。
    const tint = canvas.meshes.at(-1), shadow = canvas.meshes.length > 1 ? canvas.meshes.at(-2) : null;
    for (const mesh of [tint, shadow]) if (mesh) {
      const alphaAt = (row, column) => mesh.colors[row * (mesh.columns + 1) + column] >>> 24;
      for (let row = 0; row <= mesh.rows; row++) assert.ok(alphaAt(row, 0) <= 3 && alphaAt(row, mesh.columns) <= 3,
        `进度 ${frame.progress} 两侧被切断`);
      for (let column = 0; column <= mesh.columns; column++) assert.ok(alphaAt(0, column) <= 3 &&
        alphaAt(mesh.rows, column) <= 3, `进度 ${frame.progress} 前后被切断`);
    }
    if (!shadow) continue;
    for (let row = 0; row <= shadow.rows; row++) for (let column = 0; column <= shadow.columns; column++) {
      const at = row * (shadow.columns + 1) + column;
      const x = index => (mirrored ? width - shadow.vertices[index * 2] : shadow.vertices[index * 2]);
      const y = index => shadow.vertices[index * 2 + 1];
      const along = vertical ? y : x, across = vertical ? x : y;
      assert.ok(column === 0 || across(at) >= across(at - 1) - 0.01, '投影两侧的网格越过中线会叠着画两遍');
      assert.ok(row === 0 || along(at) >= along(at - shadow.columns - 1) - 0.01, '投影前后的网格不能倒序');
    }
  }
  // 缓存和正在播的翻页各拿一份引用，最后一个放手才释放。
  const soft = frame.sheetSoft.retain();
  frame.sheetSoft.release();
  assert.ok(soft.levels.every(level => level.bitmap.released === 0));
  soft.release();
  assert.ok(soft.levels.every(level => level.bitmap.released === 1));
}
{
  // 画布常驻全屏，压在网页和 PDF 上面：建出来的根节点自己也要放行触摸，外面 NodeContainer 的设置管不到它。
  const node = readEtsModule('core/reader/ReaderLiftTurnNode.ets');
  assert.match(node, /root\.commonAttribute[^;]*\.hitTestBehavior\(HitTestMode\.None\)/);
}
console.log('PASS: 升起翻页的姿态、跟手、分级模糊、投影铺满与每帧开销');
