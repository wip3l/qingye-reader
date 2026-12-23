// 段评画线：样式存取、哪些段落要画、线画在哪些字下、点在哪里算数、绘制时同一行只有一条线。
// node --experimental-strip-types scripts/reader-comment-line-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { loadReaderModules } from './lib/load-reader-modules.mjs';
import { projectRoot } from './lib/ets-module-staging.mjs';

const read = file => fs.readFileSync(`${projectRoot}/entry/src/main/ets/${file}`, 'utf8');
const compile = source => stripTypeScriptTypes(source.replace(/^import\s+[\s\S]*?\s+from\s+['"][^'"]+['"];?\r?$/gm, '')
  .replace(/^export /gm, ''), { mode: 'strip' });

class Path {
  constructor() { this.segments = []; }
  moveTo(x, y) { this.at = [x, y]; }
  lineTo(x, y) { this.segments.push([...this.at, x, y]); this.at = [x, y]; }
  quadTo(_cx, _cy, x, y) { this.lineTo(x, y); }
}
class Pen { constructor() { for (const name of ['setAntiAlias', 'setColor', 'setStrokeWidth', 'setCapStyle', 'setJoinStyle']) this[name] = () => {}; } }

const stored = new Map();
const appStorage = new Map();
const modules = await loadReaderModules();
try {
  const sandbox = vm.createContext({
    console, setTimeout, ReaderActionMarker: modules.ReaderActionMarker, ReaderImageMarker: modules.ReaderImageMarker,
    EpubNoteLink: modules.EpubNoteLink,
    ReaderTitleSplit: { offset: () => -1 },
    preferences: { getPreferences: async () => ({
      get: async (key, fallback) => stored.has(key) ? stored.get(key) : fallback,
      put: async (key, value) => { stored.set(key, value); }, flush: async () => {} }) },
    AppStorage: { setOrCreate: (key, value) => { appStorage.set(key, value); } },
    drawing: { Path, Pen, CapStyle: { ROUND_CAP: 1 }, JoinStyle: { ROUND_JOIN: 1 } },
    graphicsText: { RectWidthStyle: { TIGHT: 0 }, RectHeightStyle: { TIGHT: 0, MAX: 1 } }
  });
  vm.runInContext(['core/reader/ReaderCommentLine.ts', 'utils/ReaderCommentCardSettings.ets', 'core/reader/ReaderInvisibleText.ts',
    'core/reader/ReaderV2Document.ets', 'core/reader/ReaderV2RulingPainter.ets', 'core/reader/ReaderV2CommentLinePainter.ets'].map(file => compile(read(file))).join('\n') + `
    class ReaderV2Rect {
      constructor(left, top, right, bottom) { Object.assign(this, { left, top, right, bottom }); }
      width() { return this.right - this.left; }
      height() { return this.bottom - this.top; }
      contains(x, y) { return x >= this.left && x <= this.right && y >= this.top && y <= this.bottom; }
    }
    globalThis.api = { ReaderCommentLine, ReaderCommentCardSettings, ReaderV2DocumentParser, ReaderV2CommentLinePainter };`, sandbox);
  const { ReaderCommentLine: Line, ReaderCommentCardSettings: Settings, ReaderV2DocumentParser: Parser,
    ReaderV2CommentLinePainter: Painter } = sandbox.api;
  const Marker = modules.ReaderActionMarker;
  const plain = value => JSON.parse(JSON.stringify(value));

  // 1. 段评样式存在原来“段评气泡”那一项里：旧值照旧，不显示时记住之前那种。
  assert.equal(Settings.entry(''), Settings.ENTRY_BUBBLE, 'bubbles stay the default');
  assert.equal(Settings.entry('1,2,1'), Settings.ENTRY_BUBBLE);
  assert.equal(Settings.entry('1,2,1,0,2'), Settings.ENTRY_OFF);
  const lined = Settings.withEntry('2,1,2,1,0', Settings.ENTRY_LINE);
  assert.equal(lined, '2,1,2,2,0', 'the other settings are untouched');
  const hidden = Settings.toggleEntry(lined);
  assert.equal(Settings.entry(hidden), Settings.ENTRY_OFF);
  assert.equal(Settings.entry(Settings.toggleEntry(hidden)), Settings.ENTRY_LINE, 'shown again as lines');
  assert.equal(Settings.entry(Settings.toggleEntry(Settings.toggleEntry('1,2,1,1,2'))), Settings.ENTRY_BUBBLE);
  assert.equal(Settings.withEntry(hidden, Settings.ENTRY_OFF), hidden, 'hiding twice keeps the remembered style');
  assert.equal(Settings.withCard(hidden, 0, -1, -1, 1), '0,1,2,3,1', 'card settings keep the entry style');
  assert.equal(Settings.entry('1,2,1,9,2'), Settings.ENTRY_BUBBLE);

  assert.equal(Line.normalize(''), 'hot,dotted,text');
  assert.equal(Line.normalize('all,wavy,accent'), 'all,wavy,accent');
  assert.equal(Line.normalize('x,solid'), 'hot,solid,text');
  await Settings.saveLine({}, 'more,dashed,oops');
  assert.equal(stored.get('readerCommentLine'), 'more,dashed,text');
  appStorage.clear();
  await Settings.loadLine({});
  assert.equal(appStorage.get('readerCommentLine'), 'more,dashed,text');

  // 2. 档位。
  assert.equal(Line.countOf('段评 12'), 12);
  assert.equal(Line.countOf('99+'), 100);
  assert.equal(Line.countOf('段评'), -1);
  const counts = [3, 40, 8, 6, 12, 30, 9, 5, -1, 0];
  assert.equal(Line.threshold('hot', counts), 30, 'the top quarter of the eight counted paragraphs');
  assert.equal(Line.threshold('hot', [1, 2, 4, 3]), 5, 'a quiet chapter still needs five comments');
  assert.equal(Line.threshold('hot', []), 5);
  assert.equal(Line.threshold('more', counts), 5);
  assert.equal(Line.threshold('all', counts), 1);
  assert.equal(Line.visible(-1, 30), true, 'a source without counts draws every commented paragraph');
  assert.equal(Line.visible(0, 1), false);
  assert.equal(Line.visible(29, 30), false);
  assert.equal(Line.visible(30, 30), true);

  // 3. 两侧点到线照常翻页；点按动作不是翻页时整行都能点。
  assert.equal(Line.tapOpens(19, 100, true), false);
  assert.equal(Line.tapOpens(50, 100, true), true);
  assert.equal(Line.tapOpens(81, 100, true), false);
  assert.equal(Line.tapOpens(3, 100, false), true);

  // 4. 自己划的线盖住的部分不画段评线。
  assert.deepEqual(plain(Line.subtract(10, 30, [])), [10, 30]);
  assert.deepEqual(plain(Line.subtract(10, 30, [15, 20])), [10, 15, 20, 30]);
  assert.deepEqual(plain(Line.subtract(10, 30, [0, 12, 28, 40])), [12, 28]);
  assert.deepEqual(plain(Line.subtract(10, 30, [5, 35])), []);

  // 5. 解析：入口不进显示文字，换成它评论的那段文字。
  const entry = (label, preview = '') => Marker.create(`${label}`, `https://c.example/${label}`, '段评', preview, preview ? '9' : '');
  const lines = (hotCards = true, chapter = true) => ({ bubbles: false, lines: true, hotCards, chapter });
  const parse = (source, title = '标题', comments = lines()) => Parser.parse(source, 0, title, [], null, comments);
  const texts = doc => plain(doc.commentLines.map(range => [doc.displayText.substring(range.displayStart, range.displayEnd), range.count]));
  const source = [
    `标题${entry(4)}`,
    `　　第一段正文。${entry(12)}`,
    '　　没有评论的一段。',
    `　　前半段。${entry(3)}后半段。${entry(7)}`,
    `　　带热评的一段。${entry(20, '这句真好')}`,
    '　　入口单独占一行。', entry(6),
    `${entry(8)}　　入口在前面。`,
    `　　两个入口挨着。${entry(2)}${entry(9)}`,
    `　　末段。${entry(5)}${Marker.create('本章说', 'https://c.example/chapter', '本章说')}`
  ].join('\n');
  const doc = parse(source);
  assert.deepEqual(texts(doc), [
    ['第一段正文。', 12], ['前半段。', 3], ['后半段。', 7], ['带热评的一段。', 20], ['入口单独占一行。', 6],
    ['入口在前面。', 8], ['两个入口挨着。', 9], ['末段。', 5]
  ]);
  assert.equal(doc.displayText.replace(/[\s\u2060]/g, ''),
    '标题4第一段正文。没有评论的一段。前半段。后半段。带热评的一段。入口单独占一行。入口在前面。两个入口挨着。末段。本章说',
    'only the title and 本章说 keep a bubble');
  assert.ok(!doc.displayText.includes('\u200B'), 'no zero-width filler is left in justified text');
  assert.equal(doc.blocks.find(block => block.text.includes('带热评')).trailingCard?.preview, '这句真好', 'hot cards still hang below');
  const plainText = Parser.parse(source, 0, '标题');
  for (const text of ['第一段', '没有评论', '后半段', '末段']) {
    const at = plainText.sourceOffsetForDisplay(plainText.displayText.indexOf(text));
    assert.equal(source.substring(at).startsWith(text), true);
    assert.equal(doc.displayOffsetForSource(at), doc.displayText.indexOf(text), 'saved positions land on the same text');
  }
  assert.deepEqual(plain(Parser.commentCounts(source)), [4, 12, 3, 7, 20, 6, 8, 2, 9, 5], '本章说 is not ranked');
  assert.equal(plainText.commentLines.length, 0, 'bubbles record no lines');

  // 滚动阅读按块解析：不带标题的一块里画的和整章一样。
  const chunk = source.split('\n').slice(3).join('\n');
  assert.deepEqual(texts(parse(chunk, '')), texts(doc).slice(1));
  // 正文以短标题的字开头，不算标题。
  assert.deepEqual(texts(parse(`雨\n雨下得很大。${entry(5)}`, '雨')), [['雨下得很大。', 5]]);
  // 标题下单独一行的入口也是标题的，不能算到别的段上。
  const under = parse(`标题\n${entry(4)}\n正文。${entry(5)}`);
  assert.deepEqual(texts(under), [['正文。', 5]]);
  assert.ok(/4/.test(under.displayText));
  // 块首单独一行、没有可归段落的入口不画到下一段上。
  assert.deepEqual(texts(parse(`${entry(4)}\n正文。`, '')), []);
  // 书源自带的整段热评卡保持卡片，不算到上一段；关掉热评卡片时入口算上一段的。
  const card = `上一段。\n${entry(6, '整段热评')}`;
  assert.deepEqual(texts(parse(card, '')), []);
  assert.ok(parse(card, '').blocks.some(block => block.card));
  assert.deepEqual(texts(parse(card, '', lines(false))), [['上一段。', 6]]);
  // 书源按钮、注释不是段评；按钮下面不画线。
  const button = parse(`左边${Marker.create('打开', 'https://c.example/button', '打开')}右边${entry(5)}`, '');
  assert.deepEqual(texts(button), [['左边', 5], ['右边', 5]]);
  assert.equal(button.actions.length, 1);

  // 6. 绘制：同一行被字体、标点挤压分成几个框时合成一条线，换行另起，裁剪区外的行不画。
  const box = (left, right, top, bottom) => ({ rect: { left, right, top, bottom } });
  const fragment = { displayStart: 100, displayEnd: 200, localStart: 0, localEnd: 100, paragraphX: 10, paragraphY: 1000,
    clipRect: { left: 0, top: 1000, right: 400, bottom: 1060 },
    paragraph: { asked: [], getRectsForRange(range) {
      this.asked.push(range);
      return [box(40, 100, 0, 20), box(100, 108, 4, 18), box(108, 300, 0, 22), box(0, 90, 30, 50), box(0, 90, 60, 80)];
    } } };
  const page = { fragments: [fragment], commentLines: [{ displayStart: 90, displayEnd: 160, marker: 'm', pieces: [90, 160] }],
    commentLineSpec: { style: 'solid', color: 0xFF112233, unitPx: 1 } };
  const boxes = Painter.lineBoxes(page, 90, 160, 0);
  assert.deepEqual(plain(fragment.paragraph.asked[0]), { start: 0, end: 60 }, 'clamped to the fragment');
  assert.deepEqual(plain(boxes), [{ left: 50, top: 1000, right: 310, bottom: 1022 }, { left: 10, top: 1030, right: 100, bottom: 1050 }]);
  const drawn = [];
  const canvas = { attachPen() {}, detachPen() {}, drawPath: path => drawn.push(path.segments) };
  Painter.paint(canvas, page);
  assert.equal(drawn.length, 1, 'one path per page');
  assert.equal(drawn[0].length, 2, 'one stroke per visual line');
  for (const style of ['dotted', 'dashed', 'wavy']) {
    page.commentLineSpec.style = style;
    Painter.paint(canvas, page);
    const segments = drawn.at(-1);
    assert.ok(segments.length > 10, `${style} repeats along the line`);
    assert.ok(segments.every(([x1, , x2]) => x1 >= 10 && x2 <= 310 && x2 >= x1), `${style} stays under the text`);
  }
  // 同一行已有“文字划线”时段评线往下让开，没有划线的行不动。
  page.commentLineSpec.style = 'solid';
  const lineYs = () => { Painter.paint(canvas, page); return drawn.pop().map(([, y]) => y); };
  const [firstY, secondY] = lineYs();
  Object.assign(fragment, { regexRanges: [100, 130], selectionRuns: [{ text: '字'.repeat(100) }] });
  Object.assign(fragment.paragraph, { getLineMetrics: () => [{ startIndex: 0, endIndex: 30, topHeight: 0, height: 28 }],
    getRectsForRange: range => range.start < 30 && range.end <= 30 ? [box(40, 300, 0, 22)] :
      [box(40, 100, 0, 20), box(100, 108, 4, 18), box(108, 300, 0, 22), box(0, 90, 30, 50), box(0, 90, 60, 80)] });
  page.ruling = { target: 'regex', scope: 'text', style: 'dashed', position: 'near', color: 0, widthPx: 1 };
  const [ruledY, plainY] = lineYs();
  assert.ok(ruledY - firstY >= 2, 'moved below the ruling');
  assert.equal(plainY, secondY, 'lines without ruling stay');
  page.ruling = null;
  assert.equal(Painter.hitTest(page, 60, 1010), 'm');
  assert.equal(Painter.hitTest(page, 60, 1026), '', 'between two lines is not a hit');
  // 点开时的底色：上下行首尾相接不重叠，盖住行下的线，只有露在外面的角是圆的。
  const [first, second] = plain(Painter.focusRects(page, page.commentLines[0], 6));
  assert.equal(first.topPx + first.heightPx, second.topPx, 'rows meet without overlapping');
  assert.ok(first.topPx + first.heightPx > 1022 + 2.2 && second.topPx + second.heightPx > 1050 + 2, 'each row covers its own line');
  assert.deepEqual([first.topLeft, first.topRight, first.bottomLeft, first.bottomRight], [true, true, false, true]);
  assert.deepEqual([second.topLeft, second.topRight, second.bottomLeft, second.bottomRight], [true, false, true, true]);
  assert.deepEqual([second.leftPx, second.widthPx], [4, 102]);
  page.commentLineSpec = null;
  Painter.paint(canvas, page);
  assert.equal(drawn.length, 4, 'nothing is painted without the style');

  // 7. 阅读页接线：换线条只重画，两种翻页方式都能点，自动滚动和有选区时不抢单击。
  const readBook = read('pages/ReadBook.ets');
  const body = name => {
    const start = readBook.search(new RegExp(`\\n  (?:async )?${name}\\(`));
    assert.ok(start >= 0, `${name} exists`);
    return readBook.slice(start, readBook.indexOf('\n  }\n', start));
  };
  assert.match(readBook, /@StorageLink\('readerCommentLine'\) @Watch\('onReaderCommentLineChanged'\)/);
  assert.match(body('onReaderCommentLineChanged'), /refreshReaderPageDecorations\(\)/);
  assert.doesNotMatch(body('readerTypographyCacheIdentity'), /readerCommentLine/, 'line looks never repaginate');
  assert.match(body('readerAnnotationStamp'), /readerCommentLineSpecKey/);
  for (const name of ['readerV2ActionAtLocalPoint', 'readerContinuousV2ActionAtPoint']) {
    const text = body(name);
    assert.ok(text.indexOf('readerCommentLineMarkerAt') > text.indexOf('ReaderV2AnnotationPainter.hitTest'),
      `${name}: own highlights win over comment lines`);
  }
  assert.match(body('readerCommentLineMarkerAt'), /readerAutoScrollActive \|\| this\.hasReaderTextSelection\(\)/);
  // 返回键收起评论面板时系统不一定回调 onDisappear，底色要跟着面板状态本身清除。
  assert.match(readBook, /@Watch\('onReaderCommentPanelVisibleChanged'\) showReaderCommentPanel/);
  assert.match(body('onReaderCommentPanelVisibleChanged'), /if \(!this\.showReaderCommentPanel\) this\.clearReaderCommentFocus\(\)/);
  assert.match(body('readerCommentLineOnRuledPage'), /target === 'all'/, 'regex-only ruling keeps the chosen colour');

  // 8. 滚动阅读：点开评论再关掉后，下一次点按就要起作用，不能被上一次触摸留下的“吞点按”标志吃掉。
  const methods = ['rememberContinuousReaderPointer', 'handleContinuousReaderShortTap', 'consumeSuppressedReaderTapClick',
    'beginReaderInteractiveAction', 'isReaderInteractiveActionActive', 'cancelContinuousReaderSelectionTimer'];
  let now = 1000;
  const opened = [];
  const tapBox = vm.createContext({ console, Date: { now: () => now }, setTimeout: () => 1, clearTimeout() {},
    TouchType: { Down: 0, Up: 1, Move: 2, Cancel: 3 } });
  vm.runInContext(stripTypeScriptTypes(`class Page {${methods.map(name => `${body(name)}\n  }`).join('\n')}}
    globalThis.page = new Page();`, { mode: 'strip' }), tapBox);
  const reader = Object.assign(tapBox.page, {
    readerTapLayerGlobalX: 0, readerTapLayerGlobalY: 0, readerTapSlop: 8, readerContinuousSelectionTimerId: -1,
    readerAutoScrollTapTimer: -1, readerComicSuppressClickUntil: 0, readerInteractiveActionUntil: 0,
    suppressReaderTapClick: false, showMenu: false, showToc: false, showSettings: false, readerPageVisible: true,
    readerComicScroller: { currentOffset: () => ({ xOffset: 0, yOffset: 0 }), scrollTo() {} },
    isReaderNovelContinuousScrollModeActive: () => true, hasReaderTextSelection: () => false,
    stopReaderComicScreenScroll() {}, releaseReaderAutoScrollDragHold() {}, deferReaderPaginationForInteraction() {},
    readerSourceActionAtPoint: (_x, y) => y < 100 ? 'comment' : '', openReaderSourceAction: marker => opened.push(marker),
    continuousReaderTapAction: () => 1
  });
  const tapAt = y => {
    const point = { windowX: 50, windowY: y, x: 50, y };
    reader.rememberContinuousReaderPointer({ type: 0, changedTouches: [point], touches: [point] });
    now += 60;
    reader.rememberContinuousReaderPointer({ type: 1, changedTouches: [point], touches: [] });
  };
  tapAt(50);
  assert.deepEqual(opened, ['comment']);
  now += 300;
  tapAt(500);
  assert.equal(reader.showMenu, false, 'a tap right after opening is still guarded');
  now += 3000;
  tapAt(50);
  now += 3000;
  tapAt(500);
  assert.equal(reader.showMenu, true, 'the first tap after closing the comments opens the menu');

  console.log('PASS: comment line style storage, tiers, paragraph ranges, title/card/button exceptions, painting, taps, first tap after closing comments');
} finally {
  modules.cleanup();
}
