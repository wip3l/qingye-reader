// Hot-comment cards: which paragraphs get one, how they paginate, and that turning them off leaves the
// layout exactly as before. Production document/pagination code runs on a small deterministic text adapter.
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

class ParagraphBuilder {
  constructor(options) { this.options = options; this.runs = []; }
  pushStyle(style) { this.current = style; }
  addText(text) { this.runs.push({ text, style: this.current || this.options.textStyle }); }
  addPlaceholder(span) { this.runs.push({ text: '\uFFFC', style: this.current || this.options.textStyle, placeholder: span }); }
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
    ReaderEmojiImages: { prepared: [], prepare(url, size) { this.prepared.push([url, size]); }, get() { return null; } },
    // 标点挤压要量字形空白；这里的等宽假字体没有空白，挤压量为 0，不影响本脚本的断行。
    ReaderPunctuationMetrics: { spaceOf() { return null; } }
  });
  vm.runInContext(['core/reader/ReaderInvisibleText.ts', 'core/reader/ReaderPunctuationSqueeze.ts', 'core/reader/ReaderV2Document.ets', 'core/reader/ReaderV2LayoutSnapshot.ets',
    'core/reader/ReaderCommentEmoji.ets', 'core/reader/ReaderV2CommentCard.ets', 'core/reader/ReaderV2PageLayout.ets', 'core/reader/ReaderV2ChapterHead.ets',
    'core/reader/ReaderV2Paginator.ets']
    .map(file => compile(read(file))).join('\n') + `
    globalThis.cardApi = { ReaderV2DocumentParser, ReaderV2SpeechText, ReaderV2Paginator, ReaderV2LayoutSnapshot,
      ReaderV2LayoutInput, ReaderV2CommentCardLayout, ReaderCommentEmoji };`, sandbox);
  const { ReaderV2DocumentParser: Parser, ReaderV2SpeechText: Speech, ReaderV2Paginator: Paginator,
    ReaderV2LayoutSnapshot: Snapshot, ReaderV2LayoutInput: Input, ReaderV2CommentCardLayout: CardLayout } =
    sandbox.cardApi;
  const Marker = modules.ReaderActionMarker;

  const bubble = (n, preview = '', likes = '') =>
    Marker.create(`段评 ${n}`, `https://c.example/p${n}`, '段评', preview, likes);
  const hotCard = text => Marker.create('热评', 'https://c.example/hot', '热评', text, '88');
  const source = [
    '标题',
    `　　第一段正文写在这里。${bubble(56, '老周活不过这一章', '312')}`,
    `　　第二段正文没有热评。${bubble(9)}`,
    hotCard('这句台词好帅'),
    '　　第三段正文。'
  ].join('\n');
  const document = Parser.parse(source, 0, '标题');
  const blocks = document.blocks;
  assert.equal(blocks.length, 5);
  assert.equal(blocks[1].trailingCard?.preview, '老周活不过这一章', 'a bubble with a hot comment gets a trailing card');
  assert.equal(blocks[1].trailingCard?.likes, '312');
  assert.equal(blocks[1].card, null);
  assert.equal(blocks[2].trailingCard, null, 'a bubble without a hot comment stays a bubble');
  assert.equal(blocks[3].card?.preview, '这句台词好帅', 'a paragraph that is only a hot card becomes the card');
  assert.equal(blocks[3].trailingCard, null);
  assert.equal(blocks[4].card, null);
  assert.ok(!Speech.build(document, 0).text.includes('老周'), 'hot comments are never spoken');
  assert.ok(!document.copyText(0, document.displayText.length).includes('台词'), 'hot comments are never copied');

  const input = new Input();
  input.viewportWidthPx = 320; input.viewportHeightPx = 2000; input.fontSizePx = 20; input.titleFontSizePx = 22;
  input.commentFontSizePx = 14; input.commentCardFontSizePx = 16; input.paragraphSpacingPx = 10;
  const off = Snapshot.create(input);
  input.commentCardStyle = 1;
  const on = Snapshot.create(input);
  assert.notEqual(on.identity, off.identity, 'card settings are part of the layout identity');
  for (const key of ['commentCardMaxPerPage', 'commentCardLines', 'commentCardStyle']) {
    const previous = input[key];
    input[key] = key === 'commentCardStyle' ? 2 : 2;
    assert.notEqual(Snapshot.create(input).identity, on.identity, key);
    input[key] = previous;
  }

  const cardsOf = page => page.fragments.filter(fragment => fragment.card);
  const offPage = Paginator.paginate(document, off).pages[0];
  assert.equal(cardsOf(offPage).length, 0, 'style off draws no card');
  const onPages = Paginator.paginate(Parser.parse(source, 0, '标题'), on);
  assert.equal(onPages.pages.length, 1);
  const onPage = onPages.pages[0];
  assert.equal(onPage.displayStart, offPage.displayStart);
  assert.equal(onPage.displayEnd, offPage.displayEnd, 'cards never change the page text range');
  const cards = cardsOf(onPage);
  assert.equal(cards.length, 2);
  assert.equal(cards[0].displayStart, blocks[1].displayEnd);
  assert.equal(cards[0].displayEnd, blocks[1].displayEnd, 'a trailing card owns no text');
  assert.equal(cards[0].fixedGapBefore, true, 'page-bottom alignment keeps a trailing card on its paragraph');
  assert.equal(cards[1].displayStart, blocks[3].displayStart);
  assert.equal(cards[1].displayEnd, blocks[3].displayEnd);
  assert.equal(cards[0].paragraph, null);
  const index = onPage.fragments.indexOf(cards[0]);
  const above = onPage.fragments[index - 1];
  assert.ok(cards[0].paragraphY >= above.paragraphY + above.paragraphHeight, 'the card sits below its paragraph');
  for (const card of cards) {
    const hit = onPage.actions.filter(area => area.rect.top >= card.paragraphY - 0.01 &&
      area.rect.bottom <= card.paragraphY + card.paragraphHeight + 0.01);
    assert.equal(hit.length, 1, 'tapping a card opens its comment');
  }
  assert.equal(onPage.actions.find(area => area.rect.top >= cards[0].paragraphY - 0.01).actionId,
    onPage.actions.find(area => area.actionId === document.actions[0].id).actionId);

  // Cards keep the same visible gap to the glyph ink above and below, whatever the line and paragraph spacing;
  // stacked cards get their own gap.
  for (const [lineSpacing, paragraphSpacing] of [[0, 0], [4, 30], [40, 2]]) {
    input.lineSpacingPx = lineSpacing; input.paragraphSpacingPx = paragraphSpacing;
    const stacked = ['标题', `　　上一段。${bubble(5, '第一条热评')}`, hotCard('第二条热评'), '　　下一段。'].join('\n');
    const page = Paginator.paginate(Parser.parse(stacked, 0, '标题'), Snapshot.create(input)).pages[0];
    const pair = cardsOf(page);
    assert.equal(pair.length, 2);
    const before = page.fragments[page.fragments.indexOf(pair[0]) - 1];
    const after = page.fragments[page.fragments.indexOf(pair[1]) + 1];
    const inkBottom = before.paragraphY + 20 * 1.1;
    const inkTop = after.paragraphY + 20 * 0.1;
    const gapAbove = pair[0].paragraphY - inkBottom;
    const gapBelow = inkTop - (pair[1].paragraphY + pair[1].paragraphHeight);
    const label = `line ${lineSpacing} paragraph ${paragraphSpacing}`;
    assert.ok(Math.abs(gapAbove - gapBelow) < 0.01, `symmetric card gaps, ${label}: ${gapAbove} / ${gapBelow}`);
    assert.ok(gapAbove >= 16 * 0.9 - 0.01, `card gap floor, ${label}`);
    assert.ok(pair[0].paragraphY >= before.paragraphY + before.paragraphHeight - 0.01, `no overlap, ${label}`);
    assert.ok(Math.abs(pair[1].paragraphY - pair[0].paragraphY - pair[0].paragraphHeight - 16 * 0.5) < 0.01,
      `stacked card gap, ${label}`);
    assert.ok(pair.every(fragment => fragment.fixedGapBefore) && after.fixedGapBefore,
      'page-bottom alignment leaves card gaps alone');
  }
  input.lineSpacingPx = 0; input.paragraphSpacingPx = 10;

  // Every style lays out; the tag style points its tail at the count bubble.
  for (const style of [2, 3]) {
    input.commentCardStyle = style;
    const page = Paginator.paginate(Parser.parse(source, 0, '标题'), Snapshot.create(input)).pages[0];
    const styled = cardsOf(page);
    assert.equal(styled.length, 2, `style ${style}`);
    assert.ok(styled.every(fragment => fragment.card.height > 0 && fragment.card.style === style));
    if (style === 3) {
      assert.ok(styled[0].card.tailX >= 0, 'attached card points at its bubble');
      assert.equal(styled[1].card.tailX, -1, 'a source card has no bubble to point at');
    }
  }
  input.commentCardStyle = 1;

  // Per-page cap only limits paragraph hot comments.
  const many = ['标题', ...[1, 2, 3].map(n => `　　第${n}段。${bubble(n, `热评${n}`)}`), hotCard('书源卡')].join('\n');
  input.commentCardMaxPerPage = 2;
  const capped = cardsOf(Paginator.paginate(Parser.parse(many, 0, '标题'), Snapshot.create(input)).pages[0]);
  assert.deepEqual(capped.map(fragment => fragment.card.text ? 1 : 0).length, 3, 'two paragraph cards plus the source card');
  input.commentCardMaxPerPage = 0;
  assert.equal(cardsOf(Paginator.paginate(Parser.parse(many, 0, '标题'), Snapshot.create(input)).pages[0]).length, 4);

  // A trailing card that does not fit moves to the top of the next page, without a gap.
  const pageDoc = Parser.parse(source, 0, '标题');
  const firstCardBlock = pageDoc.blocks[1];
  input.viewportHeightPx = 2000;
  const full = Paginator.paginate(pageDoc, Snapshot.create(input)).pages[0];
  const textBottom = full.fragments[1].paragraphY + full.fragments[1].paragraphHeight;
  input.viewportHeightPx = Math.ceil(textBottom + 2);
  const split = Paginator.paginate(Parser.parse(source, 0, '标题'), Snapshot.create(input));
  assert.ok(split.pages.length >= 2);
  assert.equal(cardsOf(split.pages[0]).length, 0);
  const moved = split.pages[1].fragments[0];
  assert.ok(moved.card, 'the card opens the next page');
  assert.equal(moved.paragraphY, split.pages[1].contentRect.top);
  assert.equal(split.pages[1].displayStart, firstCardBlock.displayEnd);
  assert.equal(split.pageForDisplayOffset(firstCardBlock.displayEnd - 1), 0);
  assert.equal(split.complete, true);

  // Asynchronous pagination produces the same pages.
  const session = Paginator.start(Parser.parse(source, 0, '标题'), Snapshot.create(input));
  while (!session.pageSet.complete) {
    if (await Paginator.appendPageAsync(session) <= 0) break;
  }
  assert.deepEqual(session.pageSet.pages.map(page => [page.displayStart, page.displayEnd, cardsOf(page).length]),
    split.pages.map(page => [page.displayStart, page.displayEnd, cardsOf(page).length]));

  // 本章说: a chapter-end entry on its own line becomes the chapter-end block in every style; inside a paragraph it
  // stays a bubble and never trails the paragraph.
  const chapterHots = [{ user: '凌啸绝顶21', text: '石膏里藏的东西才是关键', likes: '29' },
    { user: '撒盐的咖啡', text: '报销油费和吃饭二选一', likes: '18' }, { user: '', text: '第三条', likes: '' }];
  const chapterSource = ['标题', '　　最后一段。', '',
    Marker.create('本章说', 'https://c.example/chapter', '本章说'),
    `　　段内的入口。${Marker.create('章评', 'https://c.example/chapter2', '章评', '12条评论')}`,
    Marker.create('章评', 'https://c.example/chapter3', '章评', '76条评论', '698'),
    Marker.create('本章说', 'https://c.example/chapter4', '本章说', chapterHots[0].text, '29', '79条评论', chapterHots),
    Marker.create('本章说', 'https://c.example/chapter5', '本章说', '老周这章太帅', '12')].join('\n');
  const chapterDoc = Parser.parse(chapterSource, 0, '标题');
  const chapterBlocks = chapterDoc.blocks;
  assert.equal(chapterBlocks[2].card?.chapter, true, 'a native 本章说 entry becomes a card even without wording');
  assert.equal(chapterBlocks[3].card, null);
  assert.equal(chapterBlocks[3].trailingCard, null, 'a 本章说 bubble inside a paragraph stays a bubble');
  assert.equal(chapterBlocks[4].card?.count, '76条评论', 'an old card wording starting with a count fills the title row');
  assert.equal(chapterBlocks[4].card?.hots.length, 0);
  assert.equal(chapterBlocks[5].card?.count, '79条评论');
  assert.deepEqual(Array.from(chapterBlocks[5].card?.hots ?? [], hot => [hot.user, hot.text, hot.likes]),
    chapterHots.map(hot => [hot.user, hot.text, hot.likes]), 'the marker keeps up to three hot comments');
  assert.equal(chapterBlocks[6].card?.count, '');
  assert.deepEqual(Array.from(chapterBlocks[6].card?.hots ?? [], hot => [hot.user, hot.text, hot.likes]),
    [['', '老周这章太帅', '12']], 'an old native marker becomes one hot comment without a nickname');
  assert.equal(document.actions.every(action => !action.chapter), true, 'paragraph and hot comments are not chapter entries');
  input.viewportHeightPx = 2000;
  input.commentChapterCard = true;
  // The 本章说 block has its own switch and does not depend on the hot-comment style.
  for (const style of [0, 1, 2, 3]) {
    input.commentCardStyle = style;
    const page = Paginator.paginate(Parser.parse(chapterSource, 0, '标题'), Snapshot.create(input)).pages[0];
    const chapterCards = cardsOf(page);
    assert.equal(chapterCards.length, 4, `style ${style}`);
    for (const fragment of chapterCards) {
      assert.equal(fragment.card.chapter, true);
      assert.equal(fragment.card.style, 4, '本章说 is always the chapter-end block');
      assert.equal(fragment.card.box.width(), fragment.card.width);
      assert.equal(fragment.card.box.height(), fragment.card.height);
      assert.equal(fragment.card.tag.text, '本章说');
    }
    const [empty, countOnly, listed, single] = chapterCards.map(fragment => fragment.card);
    assert.equal(empty.meta.text, '查看本章评论 ›');
    assert.equal(empty.hots.length, 0);
    assert.equal(countOnly.meta.text, '76条评论 ›');
    assert.equal(countOnly.hots.length, 0);
    assert.equal(listed.meta.text, '79条评论 ›');
    assert.equal(listed.hots.length, 2, 'at most two hot comments are listed');
    assert.deepEqual(Array.from(listed.hots, row => [row.user?.text, row.likes?.text, row.text.text]),
      [['凌啸绝顶21', '29', chapterHots[0].text], ['撒盐的咖啡', '18', chapterHots[1].text]]);
    assert.ok(listed.hots[0].textY > listed.hots[0].userY, 'the comment sits under its nickname row');
    assert.ok(listed.hots[1].bar.top > listed.hots[0].bar.bottom, 'each hot comment has its own bar');
    assert.ok(listed.rule && listed.rule.left > 0 && listed.rule.right < listed.metaX, 'the rule sits between title and count');
    assert.equal(single.meta.text, '全部评论 ›');
    assert.equal(single.hots[0].user, null);
    assert.equal(single.hots[0].likes.text, '12');
    assert.ok(single.hots[0].textY > single.hots[0].pill.top, 'without a nickname the likes pill keeps its row');
  }

  // 表情：书源给了图片的代号排成占位并开始取图，没给的常见代号换成系统表情，其余保留原文。
  const { ReaderCommentEmoji: Emoji } = sandbox.cardApi;
  const pieceList = Emoji.pieces('好[吃瓜][吃瓜]妙[赞][不认识]', { '[吃瓜]': 'https://e.example/gua.png' });
  assert.deepEqual(Array.from(pieceList, piece => [piece.text, piece.url]),
    [['好', ''], ['[吃瓜]', 'https://e.example/gua.png'], ['[吃瓜]', 'https://e.example/gua.png'], ['妙👍[不认识]', '']]);
  assert.deepEqual(Array.from(Emoji.pieces('[笑哭]', {}), piece => piece.text), ['😂'], 'no image → system emoji');
  input.commentCardStyle = 1;
  const emojiSource = ['标题', '　　正文。', Marker.create('本章说', 'https://c.example/chapter', '本章说', '', '', '79条评论',
    [{ user: '甲', text: '匹夫素耕[吃瓜][吃瓜][吃瓜]', likes: '3' }], { '[吃瓜]': 'https://e.example/gua.png' })].join('\n');
  const emojiAction = Parser.parse(emojiSource, 0, '标题').blocks.find(block => block.card)?.card;
  assert.deepEqual(emojiAction.emojis, { '[吃瓜]': 'https://e.example/gua.png' });
  sandbox.ReaderEmojiImages.prepared.length = 0;
  const emojiCard = CardLayout.build(emojiAction, Snapshot.create(input), 600, -1);
  const emojiRow = emojiCard.hots[0];
  assert.equal(emojiRow.text.text, '匹夫素耕￼￼￼', 'emoji codes become placeholders');
  assert.equal(emojiRow.textEmojis.length, 3);
  assert.ok(emojiRow.textEmojis.every(slot => slot.url === 'https://e.example/gua.png' &&
    Math.abs(slot.rect.width() - slot.rect.height()) < 0.01), 'square slots');
  assert.ok(emojiRow.textEmojis[1].rect.left > emojiRow.textEmojis[0].rect.left);
  assert.equal(sandbox.ReaderEmojiImages.prepared.length, 3, 'images are requested at layout time');
  const plainCard = CardLayout.build(Parser.parse(['标题', '　　正文。', Marker.create('本章说', 'https://c.example/chapter',
    '本章说', '', '', '', [{ user: '', text: '没给图[吃瓜]', likes: '' }])].join('\n'), 0, '标题')
    .blocks.find(block => block.card).card, Snapshot.create(input), 600, -1);
  assert.equal(plainCard.hots[0].text.text, '没给图🍉');
  assert.equal(plainCard.hots[0].textEmojis.length, 0);

  // The last page shrinks the 本章说 block before moving it: two hot comments, then one, then the title row alone.
  input.commentCardStyle = 1;
  const fullPage = Paginator.paginate(Parser.parse(chapterSource, 0, '标题'), Snapshot.create(input)).pages[0];
  const listedFragment = cardsOf(fullPage)[2];
  const listedAction = Parser.parse(chapterSource, 0, '标题').blocks[5].card;
  const snapshot = Snapshot.create(input);
  const oneHeight = CardLayout.build(listedAction, snapshot, listedFragment.card.width, -1, 1).height;
  const headHeight = CardLayout.build(listedAction, snapshot, listedFragment.card.width, -1, 0).height;
  assert.ok(headHeight < oneHeight && oneHeight < listedFragment.card.height);
  const viewportBelowContent = input.viewportHeightPx - snapshot.contentRect.bottom;
  const fitTo = room => {
    input.viewportHeightPx = Math.floor(listedFragment.paragraphY + room + viewportBelowContent);
    return Paginator.paginate(Parser.parse(chapterSource, 0, '标题'), Snapshot.create(input)).pages;
  };
  let pages = fitTo((oneHeight + listedFragment.card.height) / 2);
  assert.equal(cardsOf(pages[0]).at(-1).card.hots.length, 1, 'one hot comment is dropped to stay on the page');
  assert.equal(cardsOf(pages[1])[0].card.hots.length, 1, 'the next 本章说 block starts the next page');
  pages = fitTo((headHeight + oneHeight) / 2);
  assert.equal(cardsOf(pages[0]).at(-1).card.hots.length, 0, 'only the title row is left');
  pages = fitTo(headHeight / 2);
  assert.equal(cardsOf(pages[0]).length, 2, 'a block whose title row does not fit moves to the next page');
  assert.equal(cardsOf(pages[1])[0].card.hots.length, 2, 'on a fresh page it lists both hot comments again');
  input.viewportHeightPx = 2000;
  input.commentCardStyle = 1;
  input.commentChapterCard = false;
  assert.equal(cardsOf(Paginator.paginate(Parser.parse(chapterSource, 0, '标题'), Snapshot.create(input)).pages[0])
    .length, 0, 'the bubble mode keeps the 本章说 bubble even with hot cards on');

  // 段评气泡、热评卡片、本章说分别关闭：隐藏的入口不进显示文字，也不留下空段。
  const show = (bubbles, hotCards, chapter) => ({ bubbles, hotCards, chapter });
  const mixed = [...source.split('\n'), Marker.create('本章说', 'https://c.example/chapter', '本章说'),
    `　　只有气泡的一段。${bubble(3)}`, `　　${bubble(7)}`,
    `　　书源按钮。${Marker.create('打开', 'https://c.example/button', '打开')}`].join('\n');
  const everything = Parser.parse(mixed, 0, '标题', [], null, show(true, true, true));
  assert.equal(everything.displayText, Parser.parse(mixed, 0, '标题').displayText, 'all on parses as before');
  const labels = doc => Array.from(doc.actions, action => action.label.replace(/[^0-9+一-鿿]/g, ''));
  const sourceOf = (doc, text) => doc.sourceOffsetForDisplay(doc.displayText.indexOf(text));

  const noBubbles = Parser.parse(mixed, 0, '标题', [], null, show(false, true, true));
  assert.ok(!/\d/.test(noBubbles.displayText), 'no count bubble text is left');
  assert.deepEqual(labels(noBubbles), ['', '', '本章说', '打开'], 'hot entries stay for their cards, other actions stay');
  assert.ok(noBubbles.actions.slice(0, 2).every(action => action.displayStart === action.displayEnd));
  assert.equal(noBubbles.blocks.find(block => block.text.includes('第一段')).trailingCard?.preview, '老周活不过这一章');
  assert.ok(noBubbles.blocks.some(block => block.card?.preview === '这句台词好帅'), 'a source hot card is still a card');
  assert.ok(noBubbles.blocks.every(block => block.title || block.card || /\S/.test(block.text.replace(/　/g, ''))),
    'a paragraph that only held a bubble is dropped');
  assert.equal(sourceOf(noBubbles, '只有气泡'), sourceOf(everything, '只有气泡'), 'source offsets are unchanged');
  input.commentChapterCard = true;
  const noBubblePage = Paginator.paginate(noBubbles, Snapshot.create(input)).pages[0];
  assert.equal(cardsOf(noBubblePage).length, 3, 'hot card, source card and 本章说 card');
  assert.equal(noBubblePage.fragments.reduce((sum, fragment) => sum + fragment.commentBubbleSegments.length, 0), 1,
    'only the source button keeps a bubble');
  assert.equal(new Set(noBubblePage.actions.map(area => area.actionId)).size, 4, 'three cards and the button are tappable');

  const nothing = Parser.parse(mixed, 0, '标题', [], null, show(false, false, false));
  assert.deepEqual(labels(nothing), ['打开'], 'only non-comment actions remain');
  assert.ok(nothing.blocks.every(block => !block.card && !block.trailingCard));
  assert.ok(!nothing.displayText.includes('本章说') && !/\d/.test(nothing.displayText));
  assert.equal(nothing.blocks.length, 6, 'title, four paragraphs with text and the button; emptied paragraphs are gone');

  const noChapter = Parser.parse(mixed, 0, '标题', [], null, show(true, true, false));
  assert.ok(!labels(noChapter).includes('本章说') && labels(noChapter).includes('56'));
  const noHot = Parser.parse(mixed, 0, '标题', [], null, show(false, false, true));
  assert.deepEqual(labels(noHot), ['本章说', '打开'], 'with hot cards off a hot entry counts as a bubble');

  // 只有热评、没有条数的段落（原生书源只写 hot）：气泡开着也不画气泡，只挂卡片；关掉热评卡片时整个去掉。
  const cardOnly = (text, url = Marker.HOT_CARD_URL) =>
    `　　${text}${Marker.create('热评', url, '热评', `${text}的热评`, '9', '', [], {}, true)}`;
  const hotOnly = ['　　开头。', cardOnly('只看'), cardOnly('能点', 'https://c.example/chapter')].join('\n');
  const hotOnlyDoc = Parser.parse(hotOnly, 0, '标题', [], null, show(true, true, true));
  assert.deepEqual(labels(hotOnlyDoc), ['', ''], 'card-only entries never show a bubble');
  assert.equal(hotOnlyDoc.blocks.find(block => block.text.includes('只看')).trailingCard?.preview, '只看的热评');
  assert.equal(Parser.parse(hotOnly, 0, '标题').actions.length, 2, 'no display settings: still card only');
  assert.deepEqual(labels(Parser.parse(hotOnly, 0, '标题', [], null, show(true, false, true))), [],
    'hot cards off drops them');
  const hotOnlyPage = Paginator.paginate(hotOnlyDoc, Snapshot.create(input)).pages[0];
  assert.equal(cardsOf(hotOnlyPage).length, 2, 'both cards are drawn');
  const hitAt = area => hotOnlyPage.actionAt(area.rect.left + 1, area.rect.top + 1, 0, 0);
  const areas = hotOnlyPage.actions;
  assert.deepEqual(areas.map(area => !!hitAt(area) && hitAt(area).marker === area.marker),
    areas.map(area => !Marker.isDisplayOnly(area.marker)), 'a display-only card takes no taps, the other opens');

  console.log('PASS: 本章说 blocks (count, hot list, shrink before moving), card paragraphs, off = unchanged layout, ' +
    'three styles, per-page cap, card moved to the next page, card-only hot entries, ' +
    'async parity, never spoken or copied');
} finally {
  modules.cleanup();
}
