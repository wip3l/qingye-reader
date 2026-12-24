// 段末挂着段评气泡时，正则规则照样认得出段末：上色与段首缩进判定一致，气泡不被染色。
// node --experimental-strip-types scripts/reader-rule-comment-bubble-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { loadReaderModules } from './lib/load-reader-modules.mjs';
import { projectRoot, readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(source.replace(/^import\s+[\s\S]*?\s+from\s+['"][^'"]+['"];?\r?$/gm, '')
  .replace(/^export /gm, ''), { mode: 'strip' });
const modules = await loadReaderModules();
try {
  const sandbox = vm.createContext({
    console, ReaderActionMarker: modules.ReaderActionMarker, ReaderImageMarker: modules.ReaderImageMarker,
    EpubNoteLink: modules.EpubNoteLink, ReaderTitleSplit: { offset: () => -1 }
  });
  vm.runInContext(['core/reader/ReaderCommentLine.ts', 'core/reader/ReaderInvisibleText.ts', 'core/reader/ReaderV2Document.ets',
    'core/reader/ReaderChapterRuleHits.ets'].map(file => compile(readEtsModule(file))).join('\n') +
    '\nglobalThis.api = { ReaderV2DocumentParser, ReaderV2CommentDisplay, ReaderChapterRuleHits };', sandbox);
  const { ReaderV2DocumentParser: Parser, ReaderV2CommentDisplay: Display, ReaderChapterRuleHits: ChapterHits } = sandbox.api;
  const { ReaderRegexRuleHits: Hits, ReaderRuleMatchSpec: Spec, ReaderTextNormalizer: Text, ReaderActionMarker: Marker,
    ReaderParagraphIndentMatcher: Indent, ReaderImageMarker: Image, EpubNoteLink: Note } = modules;
  const spec = (pattern, extra = {}) => Object.assign(new Spec(), { pattern, scope: 'body' }, extra);
  const bubble = (label = '12') => Marker.create(label, 'https://dev.demo/comments', '段评');
  const found = (doc, specs) => {
    const titles = doc.blocks.filter(block => block.title).map(block => [block.displayStart, block.displayEnd]);
    return Hits.collect(specs, doc.displayText, titles, doc.bubbleRanges());
  };
  const words = (doc, specs) => found(doc, specs).map(hit => doc.displayText.slice(hit.start, hit.end));

  // 上联没有气泡、下联有：两句都要命中，命中到句号为止，不带气泡。
  const line = '(?<=^|\\n)[　 ]*[^\\n，。]{5}，[^\\n，。]{5}。(?=\\n|$)';
  const poem = `　　白日依山尽，黄河入海流。\n　　欲穷千里目，更上一层楼。${bubble()}\n　　后文。${bubble('3')}`;
  const doc = Parser.parse(poem, 0, '');
  assert.deepEqual(words(doc, [spec(line)]), ['　　白日依山尽，黄河入海流。', '　　欲穷千里目，更上一层楼。']);
  assert.equal(doc.bubbleRanges().length, 2);
  assert.ok(doc.bubbleRanges().every(([start, end]) => /^[\u2060\u00A0]+\d+\u00A0$/.test(doc.displayText.slice(start, end))));

  // 气泡夹在命中中间：命中跨过它；气泡上的数字自己不会被当成正文命中。
  const inside = Parser.parse(`他说：“走吧。${bubble('7')}天黑了。”然后走了。`, 0, '');
  assert.equal(words(inside, [spec('“[^”]*”')])[0].replace(/[\u2060\u00A0]+7\u00A0/, ''), '“走吧。天黑了。”');
  assert.deepEqual(words(inside, [spec('\\d+')]), []);
  // 命中从气泡后面开始时，不把气泡算进去。
  assert.deepEqual(words(inside, [spec('天黑了。')]), ['天黑了。']);

  // 标题里挂着气泡：标题范围照旧算，气泡后面的正文不算标题。
  const titled = Parser.parse(`第一章 起风${bubble()}\n　　起风了。${bubble()}`, 0, '第一章 起风');
  assert.deepEqual(words(titled, [spec('起风')]), ['起风']);
  assert.ok(found(titled, [spec('起风')])[0].start > titled.blocks[0].displayEnd);
  assert.deepEqual(words(titled, [spec('起风', { scope: 'title' })]), ['起风']);

  // 不显示气泡、只留热评卡时，占位的零宽字也不挡段末；注释编号是原文，仍参与匹配。
  const display = Object.assign(new Display(), { bubbles: false, lines: false, hotCards: true });
  const hot = Marker.create('12', 'https://dev.demo/comments', '段评', '写得真好');
  const card = Parser.parse(`　　欲穷千里目，更上一层楼。${hot}\n　　后文。`, 0, '', [], null, display);
  assert.ok(card.displayText.includes('\u200B'));
  assert.deepEqual(words(card, [spec(line)]), ['　　欲穷千里目，更上一层楼。']);
  const noteUrl = `${Note.SCHEME}a#b`;
  const noted = Parser.parse(`　　他来了。${Marker.create('[1]', noteUrl, '注释')}\n　　后文。`, 0, '');
  assert.deepEqual([noted.bubbleRanges().length, words(noted, [spec('。\\[1\\](?=\\n)')])], [0, ['。[1]']]);

  // 段首缩进用同一份判断：有没有气泡、行内图片、夹着的零宽字，结果都一样。
  const matcher = new Indent([{ pattern: '[^\\n，。]{5}，[^\\n，。]{5}。$', indent: 4 }]);
  const indented = tail => Text.indentLine(`欲穷千里目，更上一层楼。${tail}`, 2, matcher).match(/^　*/)[0].length;
  assert.deepEqual([indented(''), indented(bubble()), indented(bubble() + bubble('神评')), indented('\u200B'),
    indented(Image.create ? Image.create('a.png') : '')], [4, 4, 4, 4, 4]);
  assert.equal(indented(Marker.create('[1]', noteUrl, '注释')), 2, '注释编号是原文，段末不是句号');
  const kept = Text.indentLine(`欲穷千里目，更上一层楼。${bubble()}`, 2, matcher);
  assert.ok(kept.endsWith(bubble()), '标记原样留着');

  // 滚动阅读：整章找好的命中换成源文本位置，再落到各块里，段末的气泡同样不挡、不染。
  const chapter = ChapterHits.build(doc, found(doc, [spec(line)]), []);
  const from = poem.indexOf('　　欲穷');
  const chunkText = poem.slice(from);
  const chunk = Parser.parse(chunkText, 0, '');
  assert.deepEqual(Array.from(chapter.slicesFor(chunk, from, chunkText.length), slice => slice.text), ['　　欲穷千里目，更上一层楼。']);

  // 没有气泡的章节和以前完全一样。
  const plain = '【系统】他说：“好。”\n他走了。';
  const specs = [spec('【.*?】'), spec('“[^”]*”'), spec('走了。$')];
  assert.deepEqual(Hits.collect(specs, plain, [], []), Hits.collect(specs, plain, []));

  // 阅读页两处都把气泡交给了匹配，缓存的分页结果随之作废。
  const reader = fs.readFileSync(`${projectRoot}/entry/src/main/ets/pages/ReadBook.ets`, 'utf8');
  assert.ok(reader.includes('titleRanges, whole.bubbleRanges())') && reader.includes('titleRanges, document.bubbleRanges())'));
  assert.ok(!reader.includes('reader_action_layout_v7'));
  console.log('reader-rule-comment-bubble-check: ok');
} finally {
  modules.cleanup();
}
