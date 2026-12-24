// Run with: node --experimental-strip-types scripts/wide-window-sheet-check.mjs
// 宽窗口里半模态的形态：不写 preferType 时系统会换成 360 宽的小弹窗，阅读页的面板都要经过 WideWindowSheet。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = path => fs.readFileSync(new URL(`../entry/src/main/ets/${path}`, import.meta.url), 'utf8');
const context = vm.createContext({ SheetType: { BOTTOM: 'bottom', SIDE: 'side' } });
vm.runInContext(stripTypeScriptTypes(read('utils/WideWindowSheet.ets').replace(/^export /gm, ''), { mode: 'strip' }) +
  '\nglobalThis.Sheet = WideWindowSheet;', context);
const { Sheet } = context;
const applied = (width, height) => {
  const options = Sheet.apply({ height: '60%' }, width, height);
  return [options.preferType, options.width, options.height];
};

assert.deepEqual(applied(392, 840), [undefined, undefined, '60%'], 'phone portrait');
assert.deepEqual(applied(600, 900), [undefined, undefined, '60%'], 'the system has no side sheet at 600');
assert.deepEqual(applied(0, 0), [undefined, undefined, '60%'], 'not measured yet');
assert.deepEqual(applied(1280, 0), [undefined, undefined, '60%'], 'half measured');
assert.deepEqual(applied(NaN, 800), [undefined, undefined, '60%']);
assert.deepEqual(applied(1280, 800), ['side', 440, '60%'], 'tablet landscape');
assert.deepEqual(applied(820, 374), ['side', 402, '60%'], 'phone landscape');
assert.deepEqual(applied(640, 360), ['side', 360, '60%'], 'small landscape window');
assert.deepEqual(applied(800, 1280), ['bottom', 720, '60%'], 'tablet portrait');
assert.deepEqual(applied(680, 760), ['bottom', 680, '60%'], 'never wider than the window');
for (let width = 881; width < 2400; width += 7) {
  assert(Sheet.panelWidth(width, 700) < width / 2, 'the left page of a spread stays uncovered');
}
assert.equal(Sheet.topGap(1280, 800) > 0, true);
assert.equal(Sheet.topGap(800, 1280), 0, 'bottom sheets have a drag bar above the content');

// 两个阅读页的每个半模态都要指定宽窗口形态。
for (const [path, wrapper] of [['pages/ReadBook.ets', 'readerWideSheet'], ['pages/EpubOriginalReadBook.ets', 'wideSheet']]) {
  const source = read(path);
  const options = [...source.matchAll(/\.bindSheet\([\s\S]*?this\.(\w*[sS]heetOptions)\(/g)].map(match => match[1]);
  assert.equal(options.length, source.split('.bindSheet(').length - 1, `${path}: every sheet takes its options from a method`);
  assert(options.length > 0);
  for (const name of options) {
    const start = new RegExp(`^  (?:private )?${name}\\(`, 'm').exec(source).index;
    assert.match(source.slice(start, source.indexOf('\n  }', start)), new RegExp(`return this\\.${wrapper}\\(`), `${path}: ${name}`);
  }
}
console.log('PASS: wide windows get a side or width-limited bottom sheet; every reader sheet goes through it');
