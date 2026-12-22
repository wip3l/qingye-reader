// 原生分页（实验室“原生排版”）：段落改由原生量、试排定断页、每页只正式排一遍，排出的页必须与原来的方式逐页相同。
// 生产分页代码跑在确定性的假排版引擎上；“原生”这一侧用同一个假引擎按 ReaderV2ParagraphSpec 排，
// 检查的是分页器两条路的取舍是否一致（真机上原生与 ArkTS 逐行相同由调试包的 ReaderLayoutShadow 影子比对看）。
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

// 等宽假字体：汉字一个字号宽，行高 1.2 倍字号加行距。与 reader-recolor-pagination-check 的假引擎相同，
// 另外让基线随行内最大字号走，墨迹框比行框各收进一点，好让“取墨迹”和“取行框”的差别能被看出来。
// 建了多少个段落；让出主线程用的极小段落（yieldToEventLoop 的“国”）不算。
const work = { paragraphs: 0 };
class ParagraphBuilder {
  constructor(options) { this.options = options; this.runs = []; }
  pushStyle(style) { this.current = style; }
  addText(text) { this.runs.push({ text, style: this.current || this.options.textStyle }); }
  addPlaceholder(span) { this.runs.push({ text: '￼', style: this.current || this.options.textStyle, placeholder: span }); }
  popStyle() {}
  build() {
    const options = this.options, runs = this.runs;
    if (runs.length !== 1 || runs[0].text !== '国') work.paragraphs++;
    return {
      lines: [], chars: [], width: 0, text: runs.map(run => run.text).join(''), placeholders: [],
      layout(width) { return new Promise(resolve => setTimeout(() => { this.layoutSync(width); resolve(); }, 0)); },
      layoutSync(width) {
        this.width = width;
        this.lines = []; this.chars = [];
        let offset = 0, start = 0, advance = 0, top = 0, fontSize = 0;
        const finish = () => {
          if (offset <= start) return;
          const height = fontSize * 1.2 + (options.lineSpacing || 0);
          this.lines.push({ startIndex: start, endIndex: offset, topHeight: top, height, width: advance,
            ascent: fontSize * 0.8, descent: fontSize * 0.2,
            baseline: top + (options.lineSpacing || 0) + fontSize * 0.95, left: 0 });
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
          this.chars.push({ start: offset, end: offset + char.length, x: advance, width: charWidth, size });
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
      getRectsForRange({ start, end }, widthStyle, heightStyle) {
        return this.lines.flatMap(line => {
          const chars = this.chars.filter(char => char.start >= Math.max(start, line.startIndex) &&
            char.end <= Math.min(end, line.endIndex));
          if (!chars.length) return [];
          const spacing = options.lineSpacing || 0;
          const size = Math.max(...chars.map(char => char.size));
          const tight = heightStyle === 0;
          return [{ rect: { left: chars[0].x, right: chars.at(-1).x + chars.at(-1).width,
            top: line.topHeight + spacing + (tight ? size * 0.05 : 0),
            bottom: line.topHeight + line.height - (tight ? size * 0.1 : 0) } }];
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
      TextAlign: { START: 'start', CENTER: 'center', LEFT: 'left', RIGHT: 'right', JUSTIFY: 'justify' },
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
    globalThis.nativeApi = { ReaderV2DocumentParser, ReaderV2Paginator, ReaderV2LayoutSnapshot, ReaderV2LayoutInput,
      ReaderV2ChapterHeadStyle, ReaderV2SpanStyleRange, ReaderV2MeasuredLines, ReaderTitleStyleCodec };`, sandbox);
  const { ReaderV2DocumentParser: Parser, ReaderV2Paginator: Paginator, ReaderV2LayoutSnapshot: Snapshot,
    ReaderV2LayoutInput: Input, ReaderV2ChapterHeadStyle: HeadStyle, ReaderV2SpanStyleRange: Range,
    ReaderV2MeasuredLines: MeasuredLines, ReaderTitleStyleCodec: TitleCodec } = sandbox.nativeApi;
  const Marker = modules.ReaderActionMarker;

  // “原生”量段：按 spec 用同一个假引擎排，返回行度量与每行墨迹（TIGHT/TIGHT 的并集）。
  const engineStats = { calls: 0, paragraphs: 0, fail: false };
  const engine = {
    enabled: () => true,
    async measure(specs, wantInk) {
      engineStats.calls++;
      engineStats.paragraphs += specs.length;
      await new Promise(resolve => setTimeout(resolve, 0));
      if (engineStats.fail) throw new Error('simulated native failure');
      return specs.map(spec => {
        const builder = new ParagraphBuilder(spec.paragraphStyle);
        spec.runStyles.forEach((style, index) => {
          builder.pushStyle(style);
          builder.addText(spec.text.substring(spec.runStarts[index], spec.runEnds[index]));
          builder.popStyle();
        });
        const paragraph = builder.build();
        paragraph.layoutSync(spec.layoutWidth);
        const result = new MeasuredLines();
        for (const line of paragraph.getLineMetrics()) {
          result.lines.push({ ...line, lineNumber: result.lines.length, runMetrics: new Map() });
          let top = Number.NaN, bottom = Number.NaN;
          if (wantInk) {
            let low = Number.MAX_VALUE, high = -Number.MAX_VALUE;
            for (const item of paragraph.getRectsForRange({ start: line.startIndex, end: line.endIndex }, 0, 0)) {
              if (item.rect.bottom <= item.rect.top) continue;
              low = Math.min(low, item.rect.top);
              high = Math.max(high, item.rect.bottom);
            }
            if (high > low) { top = low; bottom = high; }
          }
          result.inkTops.push(top);
          result.inkBottoms.push(bottom);
        }
        return result;
      });
    }
  };

  const fragmentSignature = fragment => {
    const values = [fragment.blockIndex, fragment.localStart, fragment.localEnd, fragment.displayStart,
      fragment.displayEnd, fragment.paragraphX, fragment.paragraphY, fragment.paragraphHeight, fragment.clipRect.left,
      fragment.clipRect.top, fragment.clipRect.right, fragment.clipRect.bottom, fragment.title, fragment.titleEnd,
      fragment.titleContinuation, fragment.fixedGapBefore, fragment.leadReservePx, fragment.dropCapTopPx,
      fragment.dropCapBoxPx, fragment.dropCapSpanPx, fragment.blockContinuation, fragment.selectionPageStart,
      fragment.selectionPageEnd, fragment.selectionBreakAfter, fragment.selectionRuns.length,
      fragment.fontStrokes.length, fragment.regexRanges.join(','), fragment.imageSource,
      fragment.card ? `${fragment.card.height}/${fragment.card.tailSize}/${fragment.card.tailX}` : '-',
      JSON.stringify(fragment.regexBubbleSegments), JSON.stringify(fragment.commentBubbleSegments)];
    const paragraph = fragment.paragraph;
    if (paragraph) {
      values.push(paragraph.getLineCount(), paragraph.getHeight());
      for (const line of paragraph.getLineMetrics()) values.push(`${line.startIndex}-${line.endIndex}@${line.topHeight}`);
    }
    return values.join(' ');
  };
  const pageSignature = page => [
    ['page', page.pageIndex, page.displayStart, page.displayEnd, page.sourceStart, page.sourceEnd, page.lineStretchPx,
      page.contentBottomPx, page.chapterEndWrapTop, page.fragments.length, page.actions.length,
      page.decorations.length, page.selectionText, page.identity].join(' '),
    ...page.fragments.map(fragmentSignature),
    ...page.actions.map(action => `action ${action.actionId} ${action.rect.left},${action.rect.top},` +
      `${action.rect.right},${action.rect.bottom}`),
    ...page.decorations.map(item => `decoration ${item.kind} ${item.rect.left},${item.rect.top},${item.rect.right},` +
      `${item.rect.bottom} ${item.glyphX},${item.glyphY}`)
  ].join('\n');

  // 滚动阅读的一块正文：不断页，每段只建一次；预算设 0，每建一个片段或一张卡片就让出。
  const compareScroll = async (label, makeDocument, snapshot, makeStyles) => {
    const oldDocument = makeDocument();
    let before = work.paragraphs;
    const reference = Paginator.layoutContinuous(oldDocument, snapshot, makeStyles(oldDocument));
    const referenceWork = work.paragraphs - before;
    const nextDocument = makeDocument();
    const stepMs = Paginator.nativeStepMs;
    let yields = 0;
    Paginator.lineEngine = engine; Paginator.nativeStepMs = 0;
    before = work.paragraphs;
    const calls = engineStats.calls;
    try {
      const layout = await Paginator.layoutContinuousAsync(nextDocument, snapshot, makeStyles(nextDocument),
        undefined, async () => { if (++yields > 20000) throw new Error('sliced scrolling makes no progress'); });
      assert.equal(pageSignature(layout), pageSignature(reference), `${label}: scrolling layout`);
    } finally { Paginator.lineEngine = null; Paginator.nativeStepMs = stepMs; }
    assert.equal(engineStats.calls, calls, `${label}: scrolling does not measure natively`);
    assert.ok(work.paragraphs - before <= referenceWork,
      `${label}: scrolling builds nothing twice (${work.paragraphs - before} for ${referenceWork})`);
    // 单独成页的标题整块排，插图只占位置，都不让出。
    const sliced = reference.fragments.filter(fragment => !fragment.title && !fragment.imageSource).length;
    assert.ok(yields >= sliced, `${label}: scrolling yields between fragments (${yields} for ${sliced})`);
  };
  // 只数页数：每页的起止与整排相同，不建显示内容（段末挂热评卡的段除外）。
  const compareCount = async (label, document, snapshot, styles, pages) => {
    const session = Paginator.start(document, snapshot, styles);
    session.countOnly = true;
    Paginator.lineEngine = engine;
    let fragments = 0;
    Paginator.onWorkMeasured = stage => { if (stage === 'fragment') fragments++; };
    try {
      for (let guard = 0; !session.pageSet.complete && guard < 5000; guard++) {
        if (await Paginator.appendPageAsync(session) <= 0) break;
      }
    } finally { Paginator.lineEngine = null; Paginator.onWorkMeasured = null; }
    const breaks = list => list.map(page => [page.displayStart, page.displayEnd, page.sourceStart, page.sourceEnd].join(' '));
    assert.deepEqual(breaks(session.pageSet.pages), breaks(pages), `${label}: counted page breaks`);
    return fragments;
  };
  // 开书跳到深处：前面的页只定断页，到了目标附近改回整页排，之后把断页的页补上（隔页用后台与当场两种补法，
  // 后台补的同时后面的页还在排）。补好的页与直接排出来的相同。
  const compareFill = async (label, document, snapshot, styles, pages) => {
    const session = Paginator.start(document, snapshot, styles);
    const stepMs = Paginator.nativeStepMs;
    Paginator.lineEngine = engine; Paginator.nativeStepMs = 0;
    let yields = 0;
    const beforeWork = async () => { if (++yields > 20000) throw new Error('page filling makes no progress'); };
    const fills = [];
    let deferred = 0;
    try {
      for (let guard = 0; !session.pageSet.complete && guard < 5000; guard++) {
        const index = session.pageSet.pages.length;
        session.countOnly = index < Math.ceil(pages.length * 2 / 3);
        if (await Paginator.appendPageAsync(session, undefined, beforeWork) <= 0) break;
        if (!session.countOnly) for (let page = 0; page < index; page += 2) {
          if (session.pageSet.pages[page].deferred) fills.push(Paginator.fillPageAsync(session, page, undefined, beforeWork));
        }
      }
      deferred = session.pageSet.pages.filter(page => page.deferred).length;
      assert.ok((await Promise.all(fills)).every(Boolean), `${label}: background filling`);
      for (let index = 0; index < pages.length; index++) {
        const built = index % 2 === 0 && session.pageSet.pages[index].deferred ?
          (await Paginator.fillPageAsync(session, index), session.pageSet.pages[index]) : session.pageSet.build(index);
        assert.equal(built.deferred, false, `${label}: page ${index} is built`);
        assert.equal(built, session.pageSet.pages[index], `${label}: page ${index} is swapped in`);
        assert.equal(pageSignature(built), pageSignature(pages[index]), `${label}: filled page ${index}`);
      }
    } finally { Paginator.lineEngine = null; Paginator.nativeStepMs = stepMs; }
    return deferred;
  };

  const runAsync = async (document, snapshot, styles, native, sliced = false) => {
    Paginator.lineEngine = native ? engine : null;
    const fragments = { count: 0 };
    const yields = { count: 0 };
    const stepMs = Paginator.nativeStepMs;
    if (sliced) Paginator.nativeStepMs = 0;
    Paginator.onWorkMeasured = stage => { if (stage === 'fragment') fragments.count++; };
    try {
      const session = Paginator.start(document, snapshot, styles);
      for (let guard = 0; !session.pageSet.complete && guard < 5000; guard++) {
        // 拆步：预算设 0，每建一个片段就让出一次（真机上按 nativeStepMs）。
        if (await Paginator.appendPageAsync(session, undefined, sliced ? async () => {
          if (++yields.count > 20000) throw new Error('sliced pagination makes no progress');
        } : null) <= 0) break;
      }
      assert.ok(session.pageSet.complete, 'pagination completes');
      return { session, fragments: fragments.count, yields: yields.count };
    } finally {
      Paginator.lineEngine = null;
      Paginator.onWorkMeasured = null;
      Paginator.nativeStepMs = stepMs;
    }
  };

  const compare = async (label, makeDocument, snapshot, makeStyles = () => []) => {
    const oldDocument = makeDocument();
    const reference = Paginator.paginate(oldDocument, snapshot, makeStyles(oldDocument));
    const asyncOld = await runAsync(makeDocument(), snapshot, makeStyles(makeDocument()), false);
    const before = { ...engineStats };
    const nativeDocument = makeDocument();
    const native = await runAsync(nativeDocument, snapshot, makeStyles(nativeDocument), true);
    const slicedDocument = makeDocument();
    const callsAfterNative = engineStats.calls;
    const sliced = await runAsync(slicedDocument, snapshot, makeStyles(slicedDocument), true, true);
    const pages = reference.pages;
    assert.equal(sliced.session.pageSet.pages.length, pages.length, `${label}: sliced page count`);
    assert.equal(asyncOld.session.pageSet.pages.length, pages.length, `${label}: async old page count`);
    assert.equal(native.session.pageSet.pages.length, pages.length, `${label}: native page count`);
    for (let index = 0; index < pages.length; index++) {
      const wanted = pageSignature(pages[index]);
      assert.equal(pageSignature(asyncOld.session.pageSet.pages[index]), wanted, `${label}: async old page ${index}`);
      assert.equal(pageSignature(native.session.pageSet.pages[index]), wanted, `${label}: native page ${index}`);
      assert.equal(pageSignature(sliced.session.pageSet.pages[index]), wanted, `${label}: sliced page ${index}`);
    }
    // 拆步不多建片段：建好的留着接着用。
    if (!engineStats.fail) assert.ok(sliced.fragments <= native.fragments,
      `${label}: slicing rebuilds nothing (${sliced.fragments} for ${native.fragments})`);
    const fragmentCount = pages.reduce((sum, page) => sum + page.fragments.filter(item => !item.card).length, 0);
    const countDocument = makeDocument();
    const countBuilt = engineStats.fail ? -1 :
      await compareCount(label, countDocument, snapshot, makeStyles(countDocument), pages);
    const fillDocument = makeDocument();
    const deferred = engineStats.fail ? 0 :
      await compareFill(label, fillDocument, snapshot, makeStyles(fillDocument), pages);
    if (!label.startsWith('split title height')) await compareScroll(label, makeDocument, snapshot, makeStyles);
    const calls = callsAfterNative - before.calls;
    return { pages: pages.length, fragmentCount, built: native.fragments, oldBuilt: asyncOld.fragments, calls, countBuilt, deferred,
      yields: sliced.yields, session: native.session };
  };

  const bubble = (n, preview = '', likes = '') => Marker.create(`段评 ${n}`, `https://c.example/p${n}`, '段评', preview, likes);
  const hotCard = text => Marker.create('热评', 'https://c.example/hot', '热评', text, '88');
  const body = (count, withActions = false, cards = false) => {
    const paragraphs = ['第一章 风起'];
    for (let index = 0; index < count; index++) {
      const action = withActions && index % 4 === 1 ? bubble(index, cards && index % 8 === 1 ? `热评${index}` : '',
        cards ? '12' : '') : '';
      paragraphs.push(`　　第${index + 1}段，${'这是用来排满好几页的正文内容'.repeat(1 + index % 6)}。${action}`);
      if (cards && index % 9 === 4) paragraphs.push(hotCard(`第${index}段后面的整段热评`));
    }
    return paragraphs.join('\n');
  };
  const snapshotOf = (overrides = {}) => {
    const input = new Input();
    input.viewportWidthPx = 300; input.viewportHeightPx = 420; input.fontSizePx = 20; input.titleFontSizePx = 24;
    input.commentFontSizePx = 14; input.commentCardFontSizePx = 16; input.paragraphSpacingPx = 8; input.lineSpacingPx = 6;
    Object.assign(input, overrides);
    return Snapshot.create(input);
  };
  const parse = source => () => Parser.parse(source, 0, '第一章 风起');

  // 1. 普通正文：跨页拆段、页底对齐加行距。
  const plain = await compare('plain', parse(body(40)), snapshotOf());
  assert.ok(plain.pages > 10, `plain spans many pages (${plain.pages})`);
  assert.ok(plain.pages > 0 && plain.calls <= Math.ceil(plain.pages * 1.2) + 2,
    `native requests are batched: ${plain.calls} calls for ${plain.pages} pages`);
  assert.ok(plain.built <= plain.fragmentCount, `each fragment is built once: ${plain.built} for ${plain.fragmentCount}`);
  assert.ok(plain.oldBuilt > plain.built, `the old path builds fragments repeatedly (${plain.oldBuilt})`);
  assert.ok(plain.deferred >= 3, `filling covers deferred pages (${plain.deferred})`);
  assert.equal(plain.countBuilt, 0, 'counting pages builds no display content');
  assert.ok(plain.yields > plain.fragmentCount, `a zero budget yields after every fragment (${plain.yields})`);
  const stretched = plain.session.pageSet.pages.filter(page => page.lineStretchPx !== 0).length;
  assert.ok(stretched >= plain.pages / 2, `page-bottom alignment re-spaces most pages (${stretched}/${plain.pages})`);
  console.log(`PASS: plain chapter, ${plain.pages} pages identical; fragments built ${plain.built} (old ${plain.oldBuilt}), ` +
    `${plain.calls} native calls`);

  // 2. 行距、段距为 0（两段按行距相接）和更大的行距；两端对齐的切片末行补字距。
  for (const overrides of [{ lineSpacingPx: 0, paragraphSpacingPx: 0 }, { lineSpacingPx: 14, paragraphSpacingPx: 30 },
    { textAlign: 'justify' }, { viewportWidthPx: 230, viewportHeightPx: 610 }]) {
    const result = await compare(JSON.stringify(overrides), parse(body(30)), snapshotOf(overrides));
    assert.ok(result.built <= result.fragmentCount);
  }
  console.log('PASS: line and paragraph spacing, justify tail spacing and narrow viewports');

  // 3. 标题单独成页与标题接正文；书封扉页不经这条路（单独的一页）。
  await compare('title single page', parse(body(20)), snapshotOf({ titleSinglePage: true }));
  // 标题拆成两截（第二截是 titleContinuation，页底对齐不往它前面加距离）。
  const splitTitle = '第七十四章：卖鸭蛋，卖粽子喽';
  const splitSettings = TitleCodec.decode('{"mode":"marker","secondaryScale":1.5,"lineGap":16}');
  const splitSource = body(24).replace('第一章 风起', splitTitle);
  const splitDocument = () => Parser.parse(splitSource, 0, splitTitle, [], splitSettings);
  assert.equal(splitDocument().blocks[1].titleSegment, 1, 'the title splits in two');
  for (const titleSinglePage of [false, true]) {
    await compare(`split title ${titleSinglePage}`, splitDocument,
      snapshotOf({ titleSecondaryScale: 1.5, titleLineGapPx: 16, titleSinglePage }));
  }
  // 页底留白落在“段间数”附近的窄区间时，标题第二截算不算段间会改变取舍：逐像素扫页高，章首页都要相同。
  const shortSplit = () => Parser.parse(body(4).replace('第一章 风起', splitTitle), 0, splitTitle, [], splitSettings);
  for (let height = 260; height <= 420; height++) {
    await compare(`split title height ${height}`, shortSplit,
      snapshotOf({ titleSecondaryScale: 1.5, titleLineGapPx: 16, viewportHeightPx: height, paragraphSpacingPx: 2 }));
  }
  console.log('PASS: standalone title page and split titles');

  // 4. 段评气泡、段末热评卡（挂件样式的尖角指向气泡，尖角算在卡片高度里）、整段热评卡。
  for (const commentCardStyle of [0, 1, 2, 3]) {
    const result = await compare(`cards ${commentCardStyle}`, parse(body(36, true, true)),
      snapshotOf({ commentCardStyle }));
    if (commentCardStyle === 3) {
      const tails = result.session.pageSet.pages.flatMap(page => page.fragments).filter(item => item.card?.tailSize > 0);
      assert.ok(tails.length > 0, 'tag cards point at their bubbles');
    }
  }
  console.log('PASS: comment bubbles, trailing hot cards (all styles) and card paragraphs');

  // 5. 强调规则：更大的字号、背景气泡（装饰）和加粗。
  const styled = document => {
    const styles = [];
    for (let start = 30; start + 6 < document.displayText.length; start += 97) {
      const range = new Range(start, start + 4 + start % 5);
      if (start % 3 === 0) range.fontSizePx = 26;
      if (start % 3 === 1) { range.backgroundEnabled = true; range.backgroundColor = 0xFFEEDDCC; }
      if (start % 3 === 2) range.fontWeight = 700;
      styles.push(range);
    }
    return styles;
  };
  await compare('regex styles', parse(body(30)), snapshotOf(), styled);
  console.log('PASS: regex font rules with size, bubbles and weight');

  // 6. 首字装饰（下沉与放大）：首段由 ArkTS 量（拆两截），其余照原生。
  for (const capRaise of [false, true]) {
    const chapterHead = Object.assign(new HeadStyle(), { capLines: 3, capRaise });
    await compare(`drop cap ${capRaise}`, parse(body(20)), snapshotOf({ chapterHead }));
  }
  console.log('PASS: drop cap paragraphs');

  // 6b. 插图：小图随文、大图和不知尺寸的图铺满余下的页面并结束这一页。
  const ImageMarker = modules.ReaderImageMarker;
  const illustrated = body(24).split('\n');
  illustrated.splice(3, 0, ImageMarker.create('https://i.example/small.png', 120, 60));
  illustrated.splice(9, 0, ImageMarker.create('https://i.example/large.png', 800, 1200));
  illustrated.splice(15, 0, ImageMarker.create('https://i.example/unknown.png'));
  const images = await compare('images', parse(illustrated.join('\n')), snapshotOf());
  assert.equal(images.session.pageSet.pages.flatMap(page => page.fragments).filter(item => item.imageSource).length, 3);
  console.log('PASS: inline and page-filling images');

  // 7. 没有换行的长段（一段就是一章）：超过 4000 字的跨页段不做页底对齐重排。
  const long = ['第一章 风起', `　　${'没有换行的长段落正文。'.repeat(700)}`, '　　尾段。'].join('\n');
  const longResult = await compare('long block', parse(long), snapshotOf());
  assert.ok(longResult.pages > 20);
  console.log(`PASS: one-paragraph chapter, ${longResult.pages} pages`);

  // 8. 汉字之间夹着不可见字符：断页与没有它们时一样，页的源文本位置按原文算。
  const plainText = body(24);
  const dirtyText = plainText.split('\n').map((line, index) => index === 0 ? line :
    line.replace(/([\u4E00-\u9FFF])(?=[\u4E00-\u9FFF])/g, (char, _, at) => at % 5 === 0 ? `${char}\u200C` : char)).join('\n');
  assert.ok(dirtyText.length > plainText.length + 50);
  const plainPages = (await compare('without invisible', parse(plainText), snapshotOf())).session.pageSet.pages;
  const dirtySession = (await compare('with invisible', parse(dirtyText), snapshotOf())).session;
  const dirtyPages = dirtySession.pageSet.pages;
  assert.equal(dirtyPages.length, plainPages.length);
  dirtyPages.forEach((page, index) => {
    assert.equal(page.displayStart, plainPages[index].displayStart);
    assert.equal(page.displayEnd, plainPages[index].displayEnd);
    assert.equal(dirtyText.substring(0, page.sourceStart).replace(/\u200C/g, ''),
      plainText.substring(0, plainPages[index].sourceStart), `page ${index} source start`);
    const previous = index > 0 ? dirtyPages[index - 1] : null;
    if (previous && previous.displayEnd === page.displayStart) {
      assert.equal(page.sourceStart, previous.sourceEnd, 'a paragraph split across pages stays contiguous');
    }
  });
  console.log(`PASS: invisible characters do not change ${dirtyPages.length} pages`);

  // 9. 原生量段失败：这一章改回原来的方式接着排，结果不变。
  engineStats.fail = true;
  await compare('native failure', parse(body(16)), snapshotOf());
  engineStats.fail = false;
  console.log('PASS: native failure falls back to the old pagination');

  // 10. 开关关着（enabled() 为 false）时不碰原生。
  const callsBefore = engineStats.calls;
  Paginator.lineEngine = { enabled: () => false, measure: engine.measure };
  const offSession = Paginator.start(Parser.parse(body(10), 0, '第一章 风起'), snapshotOf());
  while (!offSession.pageSet.complete && await Paginator.appendPageAsync(offSession) > 0) { /* drain */ }
  Paginator.lineEngine = null;
  assert.equal(engineStats.calls, callsBefore, 'switch off never measures natively');
  assert.equal(offSession.nativeLines, null);
  console.log('PASS: switch off keeps the old pagination');
} finally {
  sandbox.ReaderV2Paginator = undefined;
}
