// 书柜羊皮纸配色检查：封面主色调成的纸色落在粉彩或深色区、书名墨色与纸色对比够、色板分配稳定、英文书名判定。
// 运行：node --experimental-strip-types scripts/shelf-parchment-check.mjs
import assert from 'node:assert/strict';
import { ShelfParchment, SHELF_PARCHMENT_PALETTE } from '../entry/src/main/ets/utils/ShelfParchment.ts';

const lum = (hex) => ShelfParchment.luminance(ShelfParchment.parseHex(hex));
const contrast = (a, b) => {
  const rel = (hex) => {
    const [r, g, b2] = ShelfParchment.parseHex(hex).map((v) => {
      const c = v / 255;
      return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b2;
  };
  const [x, y] = [rel(a), rel(b)].sort((m, n) => n - m);
  return (x + 0.05) / (y + 0.05);
};

// 1. 纸色：鲜艳的亮色变粉彩，暗色留在暗处，饱和度不超过四成。
for (const [tone, light] of [['#E9A23B', true], ['#3F8FB5', true], ['#B5352C', false], ['#13233F', false], ['#FFFFFF', true],
  ['#000000', false], ['#2F6B5E', false], ['#E8ECEF', true]]) {
  const paper = ShelfParchment.paperFromTone(tone, 'x');
  const hsl = ShelfParchment.toHsl(ShelfParchment.parseHex(paper));
  assert.ok(hsl[1] <= 0.41, `${tone} → ${paper} 饱和度 ${hsl[1].toFixed(2)} 太高`);
  if (light) assert.ok(hsl[2] >= 0.67 && hsl[2] <= 0.88, `${tone} → ${paper} 应是粉彩，亮度 ${hsl[2].toFixed(2)}`);
  else assert.ok(hsl[2] >= 0.18 && hsl[2] <= 0.31, `${tone} → ${paper} 应是深色，亮度 ${hsl[2].toFixed(2)}`);
}

// 2. 墨色与纸色对比：所有色板纸色、若干调出来的纸色都不低于 4.5。
const papers = [...SHELF_PARCHMENT_PALETTE, ...['#E9A23B', '#B5352C', '#5A4A7C', '#9FBF8A', '#C97F90'].map((t) =>
  ShelfParchment.paperFromTone(t, 'x'))];
for (const paper of papers) {
  const look = ShelfParchment.look(paper);
  assert.ok(contrast(look.ink, paper) >= 4.5, `${paper} 上的墨色 ${look.ink} 对比只有 ${contrast(look.ink, paper).toFixed(2)}`);
  assert.match(look.leather, /^#[0-9A-F]{6}$/);
  assert.ok(lum(look.leather) < 0.3, `${paper} 的皮签 ${look.leather} 不够深`);
}

// 3. 拿不到主色时用色板，同一本书总是同一种纸色。
assert.equal(ShelfParchment.paperFromTone('', 'book-a'), ShelfParchment.paletteColor('book-a'));
assert.equal(ShelfParchment.paletteColor('book-a'), ShelfParchment.paletteColor('book-a'));
assert.ok(SHELF_PARCHMENT_PALETTE.includes(ShelfParchment.paletteColor('任意一本书')));

// 4. 主色挑选：大片灰白底不压过有代表性的颜色，没有颜色时返回空。
assert.deepEqual(ShelfParchment.pickTone([[240, 240, 238], [200, 60, 40]], [0.5, 0.4]), [200, 60, 40]);
assert.deepEqual(ShelfParchment.pickTone([[240, 240, 238], [200, 60, 40]], [0.9, 0.05]), [240, 240, 238]);
assert.equal(ShelfParchment.pickTone([]), null);

// 5. 十六进制往返与透明度。
assert.equal(ShelfParchment.toHex([255, 0, 128]), '#FF0080');
assert.equal(ShelfParchment.toHex([255, 0, 128], 0.5), '#80FF0080');
assert.deepEqual(ShelfParchment.parseHex('#80FF0080'), [255, 0, 128]);
assert.equal(ShelfParchment.parseHex('bad'), null);

// 6. 英文书名整行侧排，中文、中英混排按字竖排。
assert.equal(ShelfParchment.isLatinTitle('Walden'), true);
assert.equal(ShelfParchment.isLatinTitle('The Old Man and the Sea'), true);
assert.equal(ShelfParchment.isLatinTitle('三体'), false);
assert.equal(ShelfParchment.isLatinTitle('三体III'), false);
assert.equal(ShelfParchment.isLatinTitle(''), false);

console.log('shelf-parchment-check: ok');
