// 本地 TXT 目录规则：内置规则的标题判定、规则引用的编解码、安卓阅读规则的导入。
// 用法：node --experimental-strip-types scripts/txt-toc-rules-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { projectRoot, readEtsModule } from './lib/ets-module-staging.mjs';

const compatPath = path.join(projectRoot, 'harmony-book-source-engine', 'sourceengine', 'src', 'main', 'ets',
  'core', 'rule', 'JavaRegexCompat.ts');
const stageDir = fs.mkdtempSync(path.join(os.tmpdir(), 'txt-toc-rules-'));
const source = readEtsModule('core/book/TxtTocRules.ets')
  .replace("import { JavaRegexCompat } from '@legado/sourceengine';",
    `import { JavaRegexCompat } from '${pathToFileURL(compatPath).href}';`);
const stagedPath = path.join(stageDir, 'TxtTocRules.ts');
fs.writeFileSync(stagedPath, source);
const { TxtChapterMatcher, TxtTocResolvedRule, TxtTocRules } = await import(pathToFileURL(stagedPath).href);

function matcherFor(id, words = 10000) {
  const rule = TxtTocRules.builtins().find((item) => item.id === id);
  assert.ok(rule, `缺少内置规则 ${id}`);
  const resolved = new TxtTocResolvedRule();
  resolved.rule = rule;
  resolved.wordsPerChapter = words;
  return new TxtChapterMatcher(resolved);
}

function isTitle(matcher, rawLine) {
  const candidate = rawLine.replace(/[\u200B-\u200D\u2060\uFEFF]/g, '').trim();
  return matcher.isTitle(rawLine, candidate);
}

function expectTitles(id, titles, bodies) {
  const matcher = matcherFor(id);
  for (const line of titles) assert.equal(isTitle(matcher, line), true, `${id} 应认作标题：${line}`);
  for (const line of bodies) assert.equal(isTitle(matcher, line), false, `${id} 不应认作标题：${line}`);
}

const BODY = '\u3000\u3000雨是从傍晚开始下的。阿栖把最后一封信塞进邮袋。';

expectTitles('auto', ['第一章 旧城来信', '序章', '第12回', 'Chapter 3', '===潮汐表==='], [BODY, '……', '']);
// 只有中文序号加空白的标题，以及番外。
expectTitles('auto', ['三 地灵宝穴', '一零二 逆证先天', '四十 五谷丰登之术', '九四九 大罗混元道禁！天地晋升',
  '番外一 扑街作者卖惨反噬，土地庙前烧香得灵感。', '番外 地仙黄天', '番外', '四九五 解卦：雷雨并作，化育万物。'],
  ['一 个人走在路上，', '三十六载弹指间', '九五四大罗真谛', '十分钟后他回来了。', '番外寻歌的笑容愈发灿烂。',
    '番外寻歌追问道：“碰一下支付是什么意思？”']);

// 长分隔线后（只隔空行）的短行当标题；不是紧跟分隔线、像正文、或分隔线太短的都不算。
function linesAfter(id, lines) {
  const matcher = matcherFor(id);
  return lines.filter((line) => isTitle(matcher, line));
}
const separator = '────────────────────────────';
assert.deepEqual(linesAfter('auto', [BODY, separator, '', '九五四大罗真谛', '', BODY, '上架感言']), ['九五四大罗真谛']);
assert.deepEqual(linesAfter('auto', [separator, '“走吧。”', separator, '他转身离开。', separator, BODY]), []);
assert.deepEqual(linesAfter('auto', ['* * *', '雨夜', '***', '雨夜']), []);
assert.deepEqual(linesAfter('strict', [separator, '', '九五四大罗真谛']), []);

// 智能识别带版本指纹，旧书能看出“规则已修改”；其他内置规则没有指纹。
const autoResolved = new TxtTocResolvedRule();
autoResolved.rule = TxtTocRules.builtins()[0];
assert.equal(TxtTocRules.signature(autoResolved), TxtTocRules.AUTO_REVISION);
const strictResolved = new TxtTocResolvedRule();
strictResolved.rule = TxtTocRules.builtins()[1];
assert.equal(TxtTocRules.signature(strictResolved), '');

// 智能识别会把正文列表认成标题，这正是要提供其他规则的原因。
assert.equal(isTitle(matcherFor('auto'), '1、不要相信邮差。'), true);

expectTitles('strict',
  ['第一章 旧城来信', '序章 雨夜', '楔子', '尾声', '第十二回：归航', '第3卷 风起', '第二节 早晨'],
  ['1、不要相信邮差。', BODY, '第一次见面时他就说过', '第三节课上老师点了他的名', '第一集合点在码头', '第二部分是附录']);

expectTitles('number', ['12. 潮汐表', '001 标题', '3、不要回答'], ['3.5亿人看过', '2024年冬天', BODY, '12']);

expectTitles('english', ['Chapter 12 The Tide', 'Part II', 'CHAPTER ONE'.replace('ONE', '1'), 'Prologue'],
  ['Part of the reason was the rain.', 'Book lovers know this.', BODY]);

expectTitles('symbol', ['【潮汐表】', '===潮汐表===', '☆潮汐表☆', '〖第一卷〗'], ['【注】这里补充说明', BODY, '======']);

expectTitles('unindented', ['潮汐表', '第一章 旧城来信'],
  [BODY, '\u3000潮汐表', '    潮汐表', '他说：', '你好。', '这是一句不缩进但是特别特别长超过二十个字的普通正文内容']);

const words = matcherFor('words', 5000);
assert.equal(words.isWordSplit(), true);
assert.equal(words.wordsPerChapter, 5000);
assert.equal(isTitle(words, '第一章 旧城来信'), false);

// 自定义规则按 Java 正则转换（安卓阅读的写法）。
const custom = TxtTocRules.newCustomRule();
custom.pattern = '^[ \u3000\\t]{0,4}第.{1,4}卷\\s*.{0,10}\\s*第.{1,8}章.{0,30}$';
const customResolved = new TxtTocResolvedRule();
customResolved.rule = custom;
const customMatcher = new TxtChapterMatcher(customResolved);
assert.equal(isTitle(customMatcher, '第一卷 风起 第三章 灯塔'), true);
assert.equal(isTitle(customMatcher, '第三章 潮汐表'), false);
assert.equal(TxtTocRules.patternError(custom.pattern), '');
assert.notEqual(TxtTocRules.patternError('^第(.{1,4}章'), '');
assert.notEqual(TxtTocRules.patternError(''), '');

// 标题最长字数。
custom.pattern = '^第.+章.*$';
custom.maxTitleLength = 8;
const shortMatcher = new TxtChapterMatcher(customResolved);
assert.equal(isTitle(shortMatcher, '第一章 灯塔'), true);
assert.equal(isTitle(shortMatcher, '第一章 灯塔守夜人的第二封信'), false);

// 规则引用：智能识别存空串，按字数分章带字数。
assert.equal(TxtTocRules.ref('auto'), '');
assert.equal(TxtTocRules.ref('strict'), 'strict');
assert.equal(TxtTocRules.ref('words', 5000), 'words:5000');
assert.equal(TxtTocRules.ruleIdOf(''), 'auto');
assert.equal(TxtTocRules.ruleIdOf('words:20000'), 'words');
assert.equal(TxtTocRules.wordsOf('words:20000'), 20000);
assert.equal(TxtTocRules.wordsOf('words:abc'), TxtTocRules.DEFAULT_WORDS_PER_CHAPTER);
assert.equal(TxtTocRules.wordsOf('words:99999999'), 30000);
assert.equal(TxtTocRules.wordsLabel(5000), '5 千字');
assert.equal(TxtTocRules.wordsLabel(10000), '1 万字');

// 安卓阅读 txtTocRule.json 的条目。
const imported = TxtTocRules.fromImport({ id: -3, enable: false, name: '目录(古典)', rule: '^第.{1,8}回.*$',
  example: '第一回 灵根育孕源流出', serialNumber: 3 });
assert.equal(imported.name, '目录(古典)');
assert.equal(imported.pattern, '^第.{1,8}回.*$');
assert.equal(imported.enabled, false);
assert.equal(imported.builtin, false);
assert.ok(imported.id.startsWith(TxtTocRules.CUSTOM_PREFIX));
assert.equal(TxtTocRules.fromImport({ name: '空的' }), null);
const exported = TxtTocRules.toExport(imported, 1);
assert.equal(exported.rule, imported.pattern);
assert.equal(exported.enable, false);
const roundTrip = TxtTocRules.fromImport(exported);
assert.equal(roundTrip.pattern, imported.pattern);
assert.equal(roundTrip.maxTitleLength, imported.maxTitleLength);

// 切章（导入在后台线程里跑的就是这一段）：BOM、零宽空行、章末分隔线、分隔线后的无格式标题、超长章拆续篇、
// 没有换行的超长尾巴，分块边界落在一行中间也不影响结果。
fs.writeFileSync(path.join(stageDir, 'TxtChapterScanner.ts'), readEtsModule('core/book/TxtChapterScanner.ets')
  .replace("from './TxtTocRules';", "from './TxtTocRules.ts';"));
const { TxtChapterScanner } = await import(pathToFileURL(path.join(stageDir, 'TxtChapterScanner.ts')).href);
function scanText(text, id, chunk, words = 6000) {
  const out = [];
  const scanner = new TxtChapterScanner(matcherFor(id, words), (title, body) => out.push([title, body.length]));
  for (let at = 0; at < text.length; at += chunk) scanner.feed(text.substring(at, at + chunk));
  scanner.finish('');
  return out;
}
const SAMPLE = '\uFEFF书名\r\n\u3000\u3000简介一段。\r\n第一章 开始\r\n\u3000\u3000正文' + 'x'.repeat(70000) + '\n' +
  '────────────────\n\n九五四大罗真谛\n正文二\n\u200B\n第二章 空\n第三章 再来\n内容' + '长'.repeat(40000) + '没有换行的结尾';
// 正文去掉首尾空白（全角缩进也算），章末分隔线不算正文，零宽字符的行当空行。
const expected = [['正文', 10], ['第一章 开始', 32766], ['第一章 开始（2）', 32768], ['第一章 开始（3）', 4468],
  ['九五四大罗真谛', 5], ['第二章 空', 0], ['第三章 再来', 32768], ['第三章 再来（2）', 7241]];
for (const chunk of [7, 4096, 1 << 20]) {
  assert.deepEqual(scanText(SAMPLE, 'auto', chunk), expected, `切章结果与分块大小无关（${chunk}）`);
}
assert.deepEqual(scanText(SAMPLE, 'words', 4096, 30000).map((item) => item[0].replace(/^(\d+)\. .*/, '$1')),
  ['1', '2', '3', '4'], '按字数分章：标题带序号');

// 分卷：紧跟章节标题的卷标题是一卷的开头，没有正文就不单独成章，卷名记在之后的章节上；
// 卷标题后面跟着另一个卷标题（按集分的章）时照常当章节。
{
  const out = [];
  const scanner = new TxtChapterScanner(matcherFor('auto', 6000), (title, body, volume) => out.push(`${title}@${volume}`));
  const body = '　　这是一段用来测试的正文内容，有标点。\n';
  scanner.feed(`${body}第一卷 潜龙\n第一章 甲\n${body}第二章 乙\n${body}第二卷 飞龙\n${body}第三章 丙\n${body}` +
    `第一集\n${body}第二集\n${body}`);
  scanner.finish('');
  assert.deepEqual(out, ['正文@', '第一章 甲@第一卷 潜龙', '第二章 乙@第一卷 潜龙', '第二卷 飞龙@第二卷 飞龙',
    '第三章 丙@第二卷 飞龙', '第一集@第二卷 飞龙', '第二集@第二卷 飞龙'], 'TXT 分卷');
  assert.deepEqual(TxtChapterScanner.remapByTitle(['正文', '第一卷 潜龙', '第一章 甲', '第二章 乙'], ['正文', '第一章 甲', '第二章 乙']),
    [0, 1, 1, 2], '重新切章后旧序号按章名换到新序号，卷标题落到本卷第一章');
}

fs.rmSync(stageDir, { recursive: true, force: true });
console.log('txt-toc-rules-check: ok');
