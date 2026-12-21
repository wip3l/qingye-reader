// 智能对话与强调规则命中判定：引号配对、跨段、写反的引号、短引号，以及对话里叠加人名、规则顺序。
// 运行：node --experimental-strip-types scripts/reader-dialogue-match-check.mjs
import assert from 'node:assert/strict';
import { loadReaderModules } from './lib/load-reader-modules.mjs';

const modules = await loadReaderModules();
const { ReaderDialogueMatcher, ReaderDialogueOptions, ReaderRegexRuleHits, ReaderRuleMatchSpec } = modules;

function options(cross = true, fix = true, skip = false) {
  const value = new ReaderDialogueOptions();
  value.crossParagraph = cross;
  value.fixQuotes = fix;
  value.skipShort = skip;
  return value;
}

/** 命中的文字，便于读断言。 */
function hits(text, opts = options()) {
  return ReaderDialogueMatcher.ranges(text, opts).map(([start, end]) => text.slice(start, end));
}

try {
  // 基本配对：几种引号；「」里的『』、“”里的‘’只是内容。
  assert.deepEqual(hits('他说：“你好。”她点头：「走吧，『快』点。」又道"ok"，＂嗯＂。'),
    ['“你好。”', '「走吧，『快』点。」', '"ok"', '＂嗯＂']);
  assert.deepEqual(hits('“他说‘走’就走了。”'), ['“他说‘走’就走了。”']);

  // 跨段：下一段也以前引号开头时，本段从前引号算到段末（不含段末空白）。
  const cross = '老人说起旧事。\n　　“那年冬天特别冷。 \n　　“我爹说，鱼都睡着了。”';
  assert.deepEqual(hits(cross), ['“那年冬天特别冷。', '“我爹说，鱼都睡着了。”']);
  assert.deepEqual(hits(cross, options(false)), ['“我爹说，鱼都睡着了。”']);
  // 下一段不是引号开头：没收的引号不上色，不把旁白染掉。
  assert.deepEqual(hits('“你好，他说。\n他转身走了。'), []);
  assert.deepEqual(hits('「第一段\n「第二段」'), ['「第一段', '「第二段」']);

  // 到收引号为止：下一段不以引号开头时一直接到收引号，逐段给出，不含段首缩进。
  const close = options();
  close.crossToClose = true;
  const twoParas = '话锋一转，“妈，我知道您的意思。\n　　而且我们是一家人，说不定还生分了呢。”她笑了。';
  assert.deepEqual(hits(twoParas, close), ['“妈，我知道您的意思。', '而且我们是一家人，说不定还生分了呢。”']);
  assert.deepEqual(hits(twoParas), []);
  // 收引号后面同一段接着配。
  assert.deepEqual(hits('“第一段\n第二段。”他说，“好。”\n“再见。”', close), ['“第一段', '第二段。”', '“好。”', '“再见。”']);
  // 中间隔着空段、多段。
  assert.deepEqual(hits('“一\n\n二\n三”', close), ['“一', '二', '三”']);
  // 下一段以前引号开头：照旧算到段末。
  assert.deepEqual(hits('“一\n“二”', close), ['“一', '“二”']);
  // 后面的段先遇到前引号：多半漏了收引号，放弃，旁白不染色。
  assert.deepEqual(hits('“你好，他说。\n他转身走了，又回头：“等等。”', close), ['“等等。”']);
  // 段末写反的 “ 当收引号。
  assert.deepEqual(hits('“一\n二“', close), ['“一', '二“']);
  // 12 段内没有收引号：放弃。
  assert.deepEqual(hits('“开头\n' + '旁白。\n'.repeat(12) + '结尾”', close), []);
  assert.deepEqual(hits('“开头\n' + '旁白。\n'.repeat(10) + '结尾”', close).length, 12);
  // 「」同理；关掉跨段时不接。
  assert.deepEqual(hits('「一\n二」', close), ['「一', '二」']);
  const closeOff = options(false);
  closeOff.crossToClose = true;
  assert.deepEqual(hits('“一\n二”', closeOff), []);

  // 写反的引号：“你好“ 当后引号，”快走！” 当前引号。
  assert.deepEqual(hits('“你别过来“林舟喊道，“我数到三。”'), ['“你别过来“', '“我数到三。”']);
  assert.deepEqual(hits('”快走！”阿芜拉起他就跑。'), ['”快走！”']);
  // 书源转换坏了、整段引号都成了同一个方向。
  assert.deepEqual(hits('“走吧“他说。“好的“她答。'), ['“走吧“', '“好的“']);
  assert.deepEqual(hits('”走吧”他说。”好的”她答。'), ['”走吧”', '”好的”']);
  // 真嵌套：后面先来 ”、且 ” 比 “ 多时按一层嵌套。
  // （“你好“他说，”再见” 这种两种写反混在一段里的，和嵌套分不开，按嵌套整句算。）
  assert.deepEqual(hits('“他说“走”就走了。”旁白。'), ['“他说“走”就走了。”']);
  // 关掉纠正：和原来的正则一样，对话里的 “ 只是内容，对话外的 ” 不管。
  assert.deepEqual(hits('“你别过来“林舟喊道，“我数到三。”', options(true, false)), ['“你别过来“林舟喊道，“我数到三。”']);
  assert.deepEqual(hits('”快走！”阿芜拉起他就跑。', options(true, false)), []);
  // 引号外孤零零的 ” 不开对话。
  assert.deepEqual(hits('他看着她”，又看了看。'), []);

  // 短引号不算对话：字少、无句读、不在段首、前面不是冒号或说话的字。
  const skip = options(true, true, true);
  assert.deepEqual(hits('他一招“回风拂柳”使出，江湖人称“小剑仙”。', skip), []);
  assert.deepEqual(hits('他说“走”，转身就跑。', skip), ['“走”']);
  assert.deepEqual(hits('他道：“好”', skip), ['“好”']);
  assert.deepEqual(hits('“嗯”\n他一招“回风拂柳”。', skip), ['“嗯”']);
  assert.deepEqual(hits('他问“你去哪儿”', skip), ['“你去哪儿”']);
  assert.deepEqual(hits('他喊“快跑，别回头”', skip), ['“快跑，别回头”']);
  assert.deepEqual(hits('他一招“回风拂柳”使出。'), ['“回风拂柳”']);

  // 兜底正则（旧版本用）能处理跨段和写反，且是合法正则。
  const fallback = new RegExp(ReaderDialogueMatcher.FALLBACK_PATTERN, 'g');
  assert.deepEqual('“你别过来“林舟喊道，“我数到三。”'.match(fallback), ['“你别过来“', '“我数到三。”']);
  assert.deepEqual('“那年冬天。\n　　“开春了。”'.match(fallback), ['“那年冬天。', '“开春了。”']);
  assert.deepEqual('”快走！”'.match(fallback), ['”快走！”']);
  assert.ok(new RegExp(ReaderDialogueMatcher.LEADING_PATTERN, 'y').test('“你好”'));

  // ---------- 命中判定 ----------
  function spec(pattern, extra = {}) {
    const value = new ReaderRuleMatchSpec();
    value.pattern = pattern;
    Object.assign(value, extra);
    return value;
  }
  const dialogue = spec('', { matcher: 'dialogue', nestOthers: true });
  const names = spec('林舟|阿芜');
  const text = '林舟问：“阿芜，你读过《山海经》吗？”阿芜摇头。';
  const show = (list) => list.map((hit) => `${hit.overlay ? '+' : ''}${hit.ruleIndex}:${text.slice(hit.start, hit.end)}`);

  // 对话在前：对话里的人名成为叠加层，对话外的人名照常。
  assert.deepEqual(show(ReaderRegexRuleHits.collect([dialogue, names], text, [])),
    ['1:林舟', '0:“阿芜，你读过《山海经》吗？”', '+1:阿芜', '1:阿芜']);
  // 人名在前：对话照样认领，把里面的人名改成叠加层（以前整句对话会丢掉）。
  assert.deepEqual(show(ReaderRegexRuleHits.collect([names, dialogue], text, [])),
    ['0:林舟', '1:“阿芜，你读过《山海经》吗？”', '+0:阿芜', '0:阿芜']);
  // 关掉“命中里显示其他规则”：和以前一样，重叠的后来者整段放弃。
  const flat = spec('', { matcher: 'dialogue', nestOthers: false });
  assert.deepEqual(show(ReaderRegexRuleHits.collect([flat, names], text, [])),
    ['1:林舟', '0:“阿芜，你读过《山海经》吗？”', '1:阿芜']);
  assert.deepEqual(show(ReaderRegexRuleHits.collect([names, flat], text, [])), ['0:林舟', '0:阿芜', '0:阿芜']);
  // 跨出对话边界的命中不叠加、也不打断对话。
  const straddle = spec('吗？”阿芜');
  assert.deepEqual(show(ReaderRegexRuleHits.collect([dialogue, straddle], text, [])),
    ['0:“阿芜，你读过《山海经》吗？”']);
  // 叠加层之间互不重叠，先到先得。
  const book = spec('《[^》]+》');
  const bookTitle = spec('山海');
  assert.deepEqual(show(ReaderRegexRuleHits.collect([dialogue, book, bookTitle], text, [])),
    ['0:“阿芜，你读过《山海经》吗？”', '+1:《山海经》']);
  // 作用范围：仅正文的规则碰到标题不算。
  const titled = '第一章 “重逢”\n他说：“你好。”';
  const bodyOnly = spec('', { matcher: 'dialogue', scope: 'body' });
  assert.deepEqual(ReaderRegexRuleHits.collect([bodyOnly], titled, [[0, 9]]).map((hit) => titled.slice(hit.start, hit.end)),
    ['“你好。”']);
  // 正则跨段落匹配：.、[^】\n] 都能越过分段，命中逐段给出；默认关时和原来一样。
  const voice = '心声：【不是说，有歌舞么？\n　　这都开席了？\n　　不会干坐着吧？】【瓜瓜也不知道！】旁白。';
  const voiceHits = (pattern, extra) => ReaderRegexRuleHits.collect([spec(pattern, extra)], voice, [])
    .map((hit) => voice.slice(hit.start, hit.end));
  const voiceAll = ['【不是说，有歌舞么？', '这都开席了？', '不会干坐着吧？】', '【瓜瓜也不知道！】'];
  assert.deepEqual(voiceHits('【[^】\\n]*】'), ['【瓜瓜也不知道！】']);
  assert.deepEqual(voiceHits('【.*?】'), ['【瓜瓜也不知道！】']);
  assert.deepEqual(voiceHits('【[^】\\n]*】', { crossParagraph: true }), voiceAll);
  assert.deepEqual(voiceHits('【.*?】', { crossParagraph: true }), voiceAll);
  // 贪婪写法跨太多段：这一处按不跨段重新配。
  const greedy = '【甲】\n' + '旁白。\n'.repeat(13) + '【乙】';
  assert.deepEqual(ReaderRegexRuleHits.collect([spec('【.*】', { crossParagraph: true })], greedy, [])
    .map((hit) => greedy.slice(hit.start, hit.end)), ['【甲】', '【乙】']);

  // 长章节按段落窗口配：结果和整章一起配一样（命中跨段不超过窗口时）。参照实现是改成窗口之前的整章配法。
  const wholeRanges = (pattern, text, cross) => {
    const regex = new RegExp(pattern, 'g');
    const subject = cross ? text.split('\n').join('\uE000') : text;
    const found = [];
    let match = regex.exec(subject);
    while (match) {
      const end = match.index + match[0].length;
      if (end > match.index) found.push([match.index, end]);
      else {
        if (match.index >= subject.length) break;
        regex.lastIndex = Math.max(regex.lastIndex + 1, match.index + 1);
      }
      match = regex.exec(subject);
    }
    if (!cross) return found;
    const out = [];
    for (const [start, end] of found) {
      const breakAt = text.indexOf('\n', start);
      if (breakAt < 0 || breakAt >= end) out.push([start, end]);
      else if (ReaderDialogueMatcher.paragraphCount(text, start, end) <= 12) {
        ReaderDialogueMatcher.pushByParagraph(text, start, end, out);
      } else {
        for (const inner of wholeRanges(pattern, text.substring(start, end), false)) {
          out.push([inner[0] + start, inner[1] + start]);
        }
      }
    }
    return out;
  };
  let seed = 7;
  const random = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
  const chapters = [];
  const windowPatterns = ['【[^】\\n]*】', '【.*?】', '【[^】]*】', '“[^”\\n]*”', '林舟|阿芜', '^　　他', '(?<=\\n)　　林',
    '(?=他)', ReaderDialogueMatcher.FALLBACK_PATTERN, '。$', '[“「][^”」]*[”」]'];
  const pieces = ['林舟', '阿芜', '他说：', '“你好。”', '【心声', '】', '「走吧」', '旁白，', '。', '“没收的', '他'];
  for (let round = 0; round < 6; round++) {
    const paragraphs = [];
    for (let p = 0; p < 160 + round * 40; p++) {
      let line = '　　';
      const count = 1 + Math.floor(random() * 8);
      for (let i = 0; i < count; i++) line += pieces[Math.floor(random() * pieces.length)];
      if (random() < 0.6) line += '【独白】';
      paragraphs.push(line);
    }
    const chapter = paragraphs.join('\n');
    chapters.push(chapter);
    for (const pattern of windowPatterns) {
      for (const cross of [false, true]) {
        const actual = ReaderRegexRuleHits.ranges(spec(pattern, { crossParagraph: cross }), chapter);
        assert.deepEqual(actual, wholeRanges(pattern, chapter, cross), `${pattern} cross=${cross} round=${round}`);
      }
    }
  }

  // 原生找命中（快速正则）：宿主装上的 finder 只换掉“在一段文本上找”这一步，窗口、跨段拆分、下标换算不变。
  // 这里用 JS 写一个与原生语义相同的 finder（[next, 起, 止, …]，window 下标），结果必须与不装时一样；
  // 不接手（undefined）的那一段照旧用 ArkTS，超时（null）与 ArkTS 超时一样不出命中。
  const jsFind = (pattern, window, from, acceptEnd) => {
    const regex = new RegExp(pattern, 'g');
    const out = [from];
    regex.lastIndex = from;
    let match = regex.exec(window);
    while (match) {
      const start = match.index;
      if (start >= acceptEnd) break;
      const end = start + match[0].length;
      if (end > start) {
        out.push(start, end);
        out[0] = end;
      } else {
        out[0] = start + 1;
        if (start >= window.length) break;
        regex.lastIndex = start + 1;
      }
      match = regex.exec(window);
    }
    return Int32Array.from(out);
  };
  const makeFinder = (mode, find) => {
    const finder = { mode: () => mode, supports: () => true, find, calls: 0, reports: [], summaries: [] };
    finder.report = (pattern, chars, outcome, detail) => finder.reports.push({ pattern, outcome, detail });
    finder.summarize = (tally) => finder.summaries.push({ ...tally });
    return finder;
  };
  try {
    let calls = 0;
    const native = makeFinder(1, (...args) => {
      calls++;
      return jsFind(...args);
    });
    // 每隔一段不接手：一章里原生与 ArkTS 交替。
    let flip = 0;
    const mixed = makeFinder(1, (...args) => (flip++ % 2 === 0 ? undefined : jsFind(...args)));
    for (const chapter of chapters) {
      for (const pattern of windowPatterns) {
        for (const cross of [false, true]) {
          ReaderRegexRuleHits.nativeFinder = null;
          const want = ReaderRegexRuleHits.ranges(spec(pattern, { crossParagraph: cross }), chapter);
          for (const finder of [native, mixed]) {
            ReaderRegexRuleHits.nativeFinder = finder;
            assert.deepEqual(ReaderRegexRuleHits.ranges(spec(pattern, { crossParagraph: cross }), chapter), want,
              `native finder ${pattern} cross=${cross}`);
          }
        }
      }
    }
    assert.ok(calls > chapters.length * windowPatterns.length, 'native finder was not used');
    // 原生不接手这条规则时一次都不调。
    calls = 0;
    native.supports = () => false;
    ReaderRegexRuleHits.nativeFinder = native;
    assert.deepEqual(ReaderRegexRuleHits.ranges(spec('林舟'), chapters[0]),
      wholeRanges('林舟', chapters[0], false));
    assert.equal(calls, 0);
    // 超时：不出命中，这次运行里不再用这条规则。
    const warn = console.warn;
    try {
      console.warn = () => {};
      ReaderRegexRuleHits.nativeFinder = makeFinder(1, () => null);
      assert.deepEqual(ReaderRegexRuleHits.ranges(spec('阿芜'), chapters[0]), []);
      ReaderRegexRuleHits.nativeFinder = null;
      assert.deepEqual(ReaderRegexRuleHits.ranges(spec('阿芜'), chapters[0]), []);
    } finally {
      console.warn = warn;
      ReaderRegexRuleHits.resetSlowPatterns();
    }
    // 影子对比：结果用 ArkTS 的，原生另算一遍报告；一次 collect 汇总一次。
    let wrong = 0;
    const shadow = makeFinder(2, (...args) => {
      const found = jsFind(...args);
      return wrong++ === 0 && found.length > 1 ? Int32Array.from([found[0], found[1] + 1, found[2]]) : found;
    });
    ReaderRegexRuleHits.nativeFinder = shadow;
    const names = spec('林舟|阿芜');
    const shown = ReaderRegexRuleHits.collect([names, spec('【.*?】')], chapters[0], []);
    ReaderRegexRuleHits.nativeFinder = null;
    assert.deepEqual(shown, ReaderRegexRuleHits.collect([names, spec('【.*?】')], chapters[0], []));
    assert.equal(shadow.reports.length, 2);
    assert.deepEqual(shadow.reports.map((report) => report.outcome), ['diff', 'same']);
    assert.deepEqual(shadow.summaries.map((tally) => [tally.rules, tally.same, tally.different]), [[2, 1, 1]]);
    // ArkTS 超时、原生找完：结果仍是 ArkTS 的（不出命中），记为 arkts-timeout 而不是差异。
    const budgetBefore = ReaderRegexRuleHits.budgetMs;
    const warnBefore = console.warn;
    try {
      console.warn = () => {};
      ReaderRegexRuleHits.budgetMs = -1000;
      const quick = makeFinder(2, (pattern, window, from, acceptEnd) => jsFind(pattern, window, from, acceptEnd));
      ReaderRegexRuleHits.nativeFinder = quick;
      let nativeDeadlineSeen = false;
      quick.find = (pattern, window, from, acceptEnd, budget) => {
        nativeDeadlineSeen = true;
        return jsFind(pattern, window, from, acceptEnd);
      };
      assert.deepEqual(ReaderRegexRuleHits.collect([spec('阿芜')], chapters[0], []), []);
      assert.ok(nativeDeadlineSeen);
      assert.deepEqual(quick.reports.map((report) => report.outcome), ['arkts-timeout']);
      assert.deepEqual(quick.summaries.map((tally) => [tally.rules, tally.different, tally.arkTsTimeouts]), [[1, 0, 1]]);
    } finally {
      ReaderRegexRuleHits.budgetMs = budgetBefore;
      console.warn = warnBefore;
      ReaderRegexRuleHits.resetSlowPatterns();
    }
  } finally {
    ReaderRegexRuleHits.nativeFinder = null;
  }

  // 配得太慢的规则（方舟回溯慢，“.*?”遇到没闭合的引号扫到章末）：这次不出命中，之后也不再试；改了正则重新试。
  const slowText = '“没收的引号\n'.repeat(80);
  const slow = spec('“.*?”', { crossParagraph: true });
  const budget = ReaderRegexRuleHits.budgetMs;
  const warn = console.warn;
  try {
    console.warn = () => {};
    ReaderRegexRuleHits.budgetMs = -1000;
    assert.deepEqual(ReaderRegexRuleHits.ranges(slow, slowText + '“收了”'), []);
    ReaderRegexRuleHits.budgetMs = budget;
    assert.deepEqual(ReaderRegexRuleHits.ranges(slow, '“收了”'), []);
    assert.deepEqual(ReaderRegexRuleHits.ranges(spec('“.*?”'), '“收了”'), [[0, 4]]);
    ReaderRegexRuleHits.resetSlowPatterns();
    assert.deepEqual(ReaderRegexRuleHits.ranges(slow, '“收了”'), [[0, 4]]);
  } finally {
    ReaderRegexRuleHits.budgetMs = budget;
    console.warn = warn;
    ReaderRegexRuleHits.resetSlowPatterns();
  }

  // 正则写错、零长度命中：不报错。
  assert.deepEqual(ReaderRegexRuleHits.collect([spec('(['), spec('(?=他)')], titled, []), []);
  assert.equal(ReaderRegexRuleHits.scopeAccepts('title', 0, 4, [[0, 9]]), true);
  assert.equal(ReaderRegexRuleHits.scopeAccepts('body', 0, 4, [[0, 9]]), false);

  console.log('reader-dialogue-match-check: ok');
} finally {
  modules.cleanup();
}
