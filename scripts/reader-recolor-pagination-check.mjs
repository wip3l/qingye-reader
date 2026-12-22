// 换配色（日夜切换）沿用原断页：每页记下起排光标，按新配色从光标逐页重排，断页与整章重排完全一致；
// 排版真的变了（字号不同）时校验失败，交给阅读页整章重排。生产分页代码跑在一个确定性的假排版引擎上。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { loadObsidianReader } from './lib/obsidian-reader-fixture.mjs';
import { loadReaderModules } from './lib/load-reader-modules.mjs';
import { projectRoot } from './lib/ets-module-staging.mjs';

const read = file => fs.readFileSync(`${projectRoot}/entry/src/main/ets/${file}`, 'utf8');
const compile = source => stripTypeScriptTypes(source.replace(/^import\s+[\s\S]*?\s+from\s+['"][^'"]+['"];?\r?$/gm, '')
  .replace(/^export /gm, ''), { mode: 'strip' });

// 等宽假字体：汉字一个字号宽，行高 1.2 倍字号加行距。与 reader-comment-card-check 的假引擎相同。
class ParagraphBuilder {
  constructor(options) { this.options = options; this.runs = []; }
  pushStyle(style) { this.current = style; }
  addText(text) { this.runs.push({ text, style: this.current || this.options.textStyle }); }
  addPlaceholder(span) { this.runs.push({ text: '￼', style: this.current || this.options.textStyle, placeholder: span }); }
  popStyle() {}
  build() {
    const options = this.options, runs = this.runs;
    return {
      lines: [], chars: [], width: 0, text: runs.map(run => run.text).join(''), placeholders: [],
      layout(width) { return new Promise(resolve => setTimeout(() => { this.layoutSync(width); resolve(); }, 0)); },
      layoutSync(width) {
        this.width = width;
        let offset = 0, start = 0, advance = 0, top = 0, fontSize = 0;
        const finish = () => {
          if (offset <= start) return;
          const height = fontSize * 1.2 + (options.lineSpacing || 0);
          this.lines.push({ startIndex: start, endIndex: offset, topHeight: top, height, width: advance,
            ascent: fontSize * 0.8, descent: fontSize * 0.2, baseline: top + fontSize * 0.8, x: 0 });
          top += height; start = offset; advance = 0; fontSize = 0;
        };
        this.placeholders = [];
        for (const run of runs) for (const char of run.text) {
          const size = run.style.fontSize || 20;
          const charWidth = run.placeholder ? run.placeholder.width :
            size * (/[^\x00-\x7f]/.test(char) ? 1 : 0.5) + (run.style.letterSpacing || 0);
          if (advance > 0 && advance + charWidth > width) finish();
          if (run.placeholder) this.placeholders.push({ line: this.lines.length, x: advance, w: charWidth,
            h: run.placeholder.height, top });
          this.chars.push({ start: offset, end: offset + char.length, x: advance, width: charWidth });
          offset += char.length; advance += charWidth; fontSize = Math.max(fontSize, size);
        }
        finish();
        if (options.maxLines && this.lines.length > options.maxLines) this.lines.length = options.maxLines;
        this.placeholders = this.placeholders.filter(p => p.line < this.lines.length);
      },
      getRectsForPlaceholders() {
        return this.placeholders.map(p => ({ rect: { left: p.x, right: p.x + p.w, top: p.top, bottom: p.top + p.h } }));
      },
      getLineCount() { return this.lines.length; },
      getLineMetrics(index) { return index === undefined ? this.lines : this.lines[index]; },
      getAlphabeticBaseline() { return this.lines.length ? this.lines[0].baseline : 0; },
      getGlyphPositionAtCoordinate() { return { position: 0 }; },
      getWordBoundary() { return { start: 0, end: 0 }; },
      getLongestLine() { return Math.max(0, ...this.lines.map(line => line.width)); },
      getMaxWidth() { return this.width; },
      getHeight() { return this.lines.reduce((sum, line) => sum + line.height, 0); },
      paint() {},
      getRectsForRange({ start, end }) {
        return this.lines.flatMap(line => {
          const chars = this.chars.filter(char => char.start >= Math.max(start, line.startIndex) &&
            char.end <= Math.min(end, line.endIndex));
          if (!chars.length) return [];
          return [{ rect: { left: chars[0].x, right: chars.at(-1).x + chars.at(-1).width,
            top: line.topHeight, bottom: line.topHeight + line.height - (options.lineSpacing || 0) } }];
        });
      }
    };
  }
}

const { sandbox } = loadObsidianReader();
const modules = await loadReaderModules();
try {
  Object.assign(sandbox, {
    ReaderActionMarker: modules.ReaderActionMarker, ReaderImageMarker: modules.ReaderImageMarker,
    ReaderMixedPageLayout: modules.ReaderMixedPageLayout, EpubNoteLink: modules.EpubNoteLink,
    graphicsText: {
      FontWeight: Object.fromEntries(Array.from({ length: 9 }, (_, i) => [`W${(i + 1) * 100}`, i])),
      TextAlign: { CENTER: 'center', LEFT: 'left', RIGHT: 'right', JUSTIFY: 'justify' },
      TextDirection: { LTR: 0 }, WordBreak: { BREAK_WORD: 0 }, BreakStrategy: { GREEDY: 0 },
      RectWidthStyle: { TIGHT: 0 }, RectHeightStyle: { TIGHT: 0, MAX: 1 }, EllipsisMode: { END: 2 },
      FontCollection: { getGlobalInstance: () => ({}) }, ParagraphBuilder,
      PlaceholderAlignment: { CENTER_OF_ROW_BOX: 5 }, TextBaseline: { ALPHABETIC: 0 }
    },
    ReaderEmojiImages: { prepare() {}, get() { return null; } },
    ReaderPunctuationMetrics: { spaceOf() { return null; } }
  });
  vm.runInContext(['core/reader/ReaderInvisibleText.ts', 'core/reader/ReaderPunctuationSqueeze.ts', 'core/reader/ReaderV2Document.ets',
    'core/reader/ReaderV2LayoutSnapshot.ets', 'core/reader/ReaderCommentEmoji.ets', 'core/reader/ReaderV2CommentCard.ets',
    'core/reader/ReaderV2PageLayout.ets', 'core/reader/ReaderV2ChapterHead.ets', 'core/reader/ReaderV2Paginator.ets']
    .map(file => compile(read(file))).join('\n') + `
    globalThis.recolorApi = { ReaderV2DocumentParser, ReaderV2Paginator, ReaderV2LayoutSnapshot, ReaderV2LayoutInput };`,
  sandbox);
  const { ReaderV2DocumentParser: Parser, ReaderV2Paginator: Paginator, ReaderV2LayoutSnapshot: Snapshot,
    ReaderV2LayoutInput: Input } = sandbox.recolorApi;
  const Marker = modules.ReaderActionMarker;

  const paragraphs = ['标题'];
  for (let index = 0; index < 18; index++) {
    const bubble = index % 4 === 1 ? Marker.create(`段评 ${index}`, `https://c.example/p${index}`, '段评') : '';
    paragraphs.push(`　　第${index + 1}段，${'这是用来排满好几页的正文内容'.repeat(2 + index % 5)}。${bubble}`);
  }
  const source = paragraphs.join('\n');
  const snapshotOf = (color, overrides = {}) => {
    const input = new Input();
    input.viewportWidthPx = 300; input.viewportHeightPx = 420; input.fontSizePx = 20; input.titleFontSizePx = 24;
    input.commentFontSizePx = 14; input.paragraphSpacingPx = 8; input.lineSpacingPx = 6;
    input.textColor = color;
    Object.assign(input, overrides);
    input.styleIdentity = `color_${color}`;
    return Snapshot.create(input);
  };
  const paginateAll = snapshot => {
    const session = Paginator.start(Parser.parse(source, 0, '标题'), snapshot);
    while (!session.pageSet.complete) {
      if (Paginator.appendPages(session, 8) <= 0) break;
    }
    return session;
  };
  const bounds = pages => pages.map(page => `${page.displayStart}-${page.displayEnd}`);
  const geometry = page => page.fragments.map(fragment =>
    `${fragment.blockIndex}:${fragment.localStart}-${fragment.localEnd}@${Math.round(fragment.paragraphY * 100)}`).join('|');

  for (const titleSinglePage of [false, true]) {
    const label = titleSinglePage ? '标题单独成页' : '标题接正文';
    const light = paginateAll(snapshotOf(0xFF202124, { titleSinglePage }));
    assert.ok(light.pageSet.complete && light.pageSet.pages.length >= 4, `${label}：要排出好几页`);
    assert.ok(light.pageSet.pages.every(page => page.startCursor), `${label}：每页都有起排光标`);
    assert.equal(light.pageSet.pages[0].startCursor.blockIndex, 0);

    const darkSnapshot = snapshotOf(0xFFE6E6E6, { titleSinglePage });
    const dark = Paginator.start(Parser.parse(source, 0, '标题'), darkSnapshot);
    assert.equal(Paginator.adoptPages(dark, light), true, `${label}：同样的正文与排版可以接过来`);
    const total = dark.pageSet.pages.length;
    const oldPages = dark.pageSet.pages.slice();
    // 先排中间的页（模拟眼前这一屏），再排其余页。
    const middle = Math.floor(total / 2);
    const order = [middle, middle - 1, middle + 1, ...Array.from({ length: total }, (_, i) => i)
      .filter(i => i < middle - 1 || i > middle + 1)];
    for (const index of order) {
      assert.equal(await Paginator.recolorPageAsync(dark, index), true, `${label}：第 ${index} 页按新配色重排`);
      assert.notEqual(dark.pageSet.pages[index], oldPages[index], '换成了新页对象');
      assert.ok(dark.pageSet.pages[index].identity.includes(darkSnapshot.identity), '新页带新配色的排版标识');
    }
    assert.equal(dark.blockIndex, light.blockIndex, '重排后会话光标原样');
    assert.equal(dark.pageIndex, light.pageIndex);
    const fresh = paginateAll(darkSnapshot);
    assert.deepEqual(bounds(dark.pageSet.pages), bounds(fresh.pageSet.pages), `${label}：断页与整章重排一致`);
    assert.deepEqual(dark.pageSet.pages.map(geometry), fresh.pageSet.pages.map(geometry),
      `${label}：每个片段的位置与整章重排一致`);
    assert.deepEqual(dark.pageSet.pages.map(page => page.sourceEnd), light.pageSet.pages.map(page => page.sourceEnd));

    const bigger = Paginator.start(Parser.parse(source, 0, '标题'),
      snapshotOf(0xFFE6E6E6, { titleSinglePage, fontSizePx: 23 }));
    assert.equal(Paginator.adoptPages(bigger, light), true);
    let mismatched = false;
    for (let index = 0; index < total && !mismatched; index++) {
      mismatched = !(await Paginator.recolorPageAsync(bigger, index));
    }
    assert.ok(mismatched, `${label}：字号变了，断页对不上要报失败`);
    assert.equal(bigger.blockIndex, light.blockIndex, '失败后会话光标原样');
  }

  const partial = Paginator.start(Parser.parse(source, 0, '标题'), snapshotOf(0xFF202124));
  Paginator.appendPages(partial, 1);
  assert.equal(partial.pageSet.complete, false);
  assert.equal(Paginator.adoptPages(Paginator.start(Parser.parse(source, 0, '标题'), snapshotOf(0xFFE6E6E6)), partial),
    false, '没排完的章节不沿用');
  const otherText = Paginator.start(Parser.parse(`${source}\n　　多一段。`, 0, '标题'), snapshotOf(0xFFE6E6E6));
  assert.equal(Paginator.adoptPages(otherText, paginateAll(snapshotOf(0xFF202124))), false, '正文不同不沿用');

  // 开书恢复、快速跳转用同步排版：一页只排一遍（页底对齐最多再试两遍），不能每排好一段就从页首重来。
  // 重来的写法在段评多又要描边的页上一页占主线程三秒，连着几批就被系统判为卡死。
  const synced = Paginator.start(Parser.parse(source, 0, '标题'), snapshotOf(0xFF202124));
  const layoutPage = Paginator.layoutPage;
  let passes = 0, mostPasses = 0;
  Paginator.layoutPage = function (...args) { passes++; return layoutPage.apply(this, args); };
  try {
    while (!synced.pageSet.complete) {
      passes = 0;
      assert.equal(await Paginator.appendPageAsync(synced, () => true, null, true), 1);
      mostPasses = Math.max(mostPasses, passes);
    }
    const recolored = Paginator.start(Parser.parse(source, 0, '标题'), snapshotOf(0xFFE6E6E6));
    assert.equal(Paginator.adoptPages(recolored, synced), true);
    for (let index = 0; index < recolored.pageSet.pages.length; index++) {
      passes = 0;
      assert.equal(await Paginator.recolorPageAsync(recolored, index, () => true, true), true);
      mostPasses = Math.max(mostPasses, passes);
    }
  } finally {
    Paginator.layoutPage = layoutPage;
  }
  assert.ok(mostPasses <= 3, `同步排版一页最多排三遍，实际 ${mostPasses} 遍`);
  const expected = paginateAll(snapshotOf(0xFF202124));
  assert.deepEqual(bounds(synced.pageSet.pages), bounds(expected.pageSet.pages), '同步排版断页一致');
  assert.deepEqual(synced.pageSet.pages.map(geometry), expected.pageSet.pages.map(geometry), '同步排版位置一致');

  console.log('PASS: synchronous pages are laid out without replays, page cursors, recolor in any order matches a full re-pagination, title pages, ' +
    'geometry change detected, incomplete or different text rejected');
} finally {
  modules.cleanup();
}
