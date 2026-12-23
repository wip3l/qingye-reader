// 进度条轨道图的纯计算回归：循环图案与整条图的判断、自动找两端、去纯色底、拉长时的切片。
// node --experimental-strip-types scripts/progress-track-image-check.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { projectRoot } from './lib/ets-module-staging.mjs';

const { analyseTrackImage, clearPlainBackground, isWholeTrackImage, sharedTrackEnds, trackStretchPieces } = await import(pathToFileURL(
  path.join(projectRoot, 'entry', 'src', 'main', 'ets', 'theme', 'share', 'ProgressTrackImage.ts')).href);

/** 按坐标给颜色画一张图；paint 返回 [r, g, b, a]。 */
function draw(width, height, paint) {
  const pixels = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) pixels.set(paint(x, y), (y * width + x) * 4);
  }
  return pixels;
}
const CLEAR = [0, 0, 0, 0];
const near = (actual, expected, gap, label) => assert.ok(Math.abs(actual - expected) <= gap, `${label}: ${actual} vs ${expected}`);

/** 圆头长条：一端或两端是半圆，外面填 outside。 */
function bar(width, height, roundLeft, roundRight, outside) {
  const r = height / 2;
  return draw(width, height, (x, y) => {
    const cx = roundLeft && x < r ? r : (roundRight && x > width - r ? width - r : x);
    const inside = Math.hypot(x - cx, y + 0.5 - r) <= r;
    return inside ? [210 - y / 2, 140, 80, 255] : outside;
  });
}

test('loops repeat: seamless waves, separated dots and near-square ornaments', () => {
  const wave = draw(160, 64, (x, y) => Math.abs(y - 32 - 12 * Math.sin(x / 160 * 2 * Math.PI)) < 9 ? [200, 160, 60, 255] : CLEAR);
  assert.equal(analyseTrackImage(wave, 160, 64).stretch, false);
  const dots = draw(120, 64, (x, y) => Math.hypot((x % 40) - 20, y - 32) < 7 ? [180, 60, 90, 255] : CLEAR);
  assert.equal(analyseTrackImage(dots, 120, 64).stretch, false);
  const shell = bar(64, 64, true, true, CLEAR);
  assert.equal(analyseTrackImage(shell, 64, 64).stretch, false);
});

test('one-piece pictures stretch, and flat sides keep no end', () => {
  const whole = analyseTrackImage(bar(600, 60, true, true, CLEAR), 600, 60);
  assert.equal(whole.stretch, true);
  assert.equal(whole.opaque, false);
  near(whole.left, 0.05, 0.03, 'left end of a whole bar');
  near(whole.right, 0.05, 0.03, 'right end of a whole bar');

  // 一根长条拆成左右两半：各自只有外侧那端；黑底当透明看。
  const half = analyseTrackImage(bar(240, 100, true, false, [0, 0, 0, 255]), 240, 100);
  assert.deepEqual([half.stretch, half.opaque, half.plainBackground, half.right], [true, true, true, 0]);
  near(half.left, 0.2, 0.06, 'left end of the left half');
  const other = analyseTrackImage(bar(240, 100, false, true, [0, 0, 0, 255]), 240, 100);
  assert.deepEqual([other.stretch, other.left], [true, 0]);
  near(other.right, 0.2, 0.06, 'right end of the right half');

  // 预乘与不预乘的像素结论一致。
  const soft = draw(600, 60, (x, y) => (x < 40 || x >= 560) && y < 25 ? CLEAR : [200, 100, 40, 128]);
  const multiplied = Uint8Array.from(soft, (value, i) => i % 4 === 3 ? value : Math.round(value * soft[i - i % 4 + 3] / 255));
  assert.deepEqual(analyseTrackImage(soft, 600, 60).left, analyseTrackImage(multiplied, 600, 60, true).left);
});

test('single-track layers share one pair of ends', () => {
  const whole = analyseTrackImage(bar(900, 60, true, true, CLEAR), 900, 60);
  const half = analyseTrackImage(bar(240, 100, true, false, CLEAR), 240, 100);
  assert.deepEqual([isWholeTrackImage(whole), isWholeTrackImage(half), isWholeTrackImage(analyseTrackImage(new Uint8Array(0), 0, 0))],
    [true, false, false]);

  // 两层取宽的那个；从头到尾渐变的一层看着“两端很长”，不当端头。
  assert.deepEqual(sharedTrackEnds([{ left: 0.06, right: 0.02 }, { left: 0.04, right: 0.1 }], 15), [0.06, 0.1]);
  assert.deepEqual(sharedTrackEnds([{ left: 0.3, right: 0.2 }, { left: 0.05, right: 0.06 }], 15), [0.05, 0.06]);
  assert.deepEqual(sharedTrackEnds([{ left: 0.3, right: 0.2 }], 5), [0.3, 0.2]);
  assert.deepEqual(sharedTrackEnds([], 0), [0, 0]);
  const gradient = analyseTrackImage(draw(900, 60, (x) => [x * 255 / 900, 80, 255 - x * 255 / 900, 255]), 900, 60);
  assert.deepEqual(sharedTrackEnds([gradient, whole], 15), [whole.left, whole.right]);
});

test('broken input never throws', () => {
  assert.equal(analyseTrackImage(new Uint8Array(0), 0, 0).stretch, false);
  assert.equal(analyseTrackImage(new Uint8Array(4), 10, 10).stretch, false);
  assert.equal(analyseTrackImage(new Uint8Array(4000 * 4), 4000, 1).stretch, false);
});

test('a plain background is cleared from the edges only', () => {
  // 黑底上一块棕色，中间有个黑洞：外面的黑去掉，洞留着；交界的半混色按比例变透明。
  const pixels = draw(60, 30, (x, y) => {
    if (x >= 25 && x < 30 && y >= 12 && y < 18) return [0, 0, 0, 255];
    if (x >= 10 && x < 50 && y >= 5 && y < 25) return [200, 120, 60, 255];
    if (x === 9 && y >= 5 && y < 25) return [30, 18, 9, 255];
    return [0, 0, 0, 255];
  });
  assert.equal(clearPlainBackground(pixels, 60, 30), true);
  const at = (x, y) => [...pixels.subarray((y * 60 + x) * 4, (y * 60 + x) * 4 + 4)];
  assert.deepEqual(at(0, 0), CLEAR);
  assert.deepEqual(at(27, 15), [0, 0, 0, 255]);
  assert.deepEqual(at(20, 10), [200, 120, 60, 255]);
  const edge = at(9, 12);
  assert.ok(edge[3] > 0 && edge[3] < 128 && edge[0] > 100, `edge keeps its color: ${edge}`);

  const photo = draw(60, 30, (x, y) => [x * 4, y * 8, (x * y) % 255, 255]);
  const before = photo.slice();
  assert.equal(clearPlainBackground(photo, 60, 30), false);
  assert.deepEqual(photo, before);
});

test('stretch pieces cover the lane without gaps and keep both ends undistorted', () => {
  const covers = (pieces, lane) => {
    const middle = pieces.filter(piece => piece.x + piece.width <= lane + 0.51);
    let reach = 0;
    for (const piece of [...middle].sort((a, b) => a.x - b.x)) {
      assert.ok(piece.x <= reach + 1e-6, `gap before ${piece.x}, reached ${reach}`);
      reach = Math.max(reach, piece.x + piece.width);
    }
    near(reach, lane, 0.51, 'covered length');
  };
  const both = trackStretchPieces(240, 100, 0.2, 0.1, false);
  assert.equal(both.length, 3);
  covers(both, 240);
  assert.deepEqual({ ...both[1] }, { x: 0, width: 20, imageX: 0, imageWidth: 100 });
  assert.deepEqual({ ...both[2] }, { x: 230, width: 10, imageX: 140, imageWidth: 100 });

  // 只有一端、中段平铺、两端比轨道还长、长度还没量到。
  const half = trackStretchPieces(240, 38, 0.32, 0, false);
  assert.equal(half.length, 2);
  covers(half, 240);
  const round = trackStretchPieces(240, 100, 0.2, 0.2, true);
  assert.equal(round.length, 5);
  covers(round, 240);
  const tight = trackStretchPieces(30, 100, 0.4, 0.2, false);
  assert.equal(tight.length, 2);
  covers(tight, 30);
  near(tight[0].width, 20, 1e-6, 'ends shrink together');
  assert.deepEqual(trackStretchPieces(0, 100, 0.2, 0.2, false), []);
});
