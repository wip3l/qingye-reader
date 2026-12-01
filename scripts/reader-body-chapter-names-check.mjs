#!/usr/bin/env node
// “按正文章名显示”的识别与换算检查。
// Usage: node --experimental-strip-types scripts/reader-body-chapter-names-check.mjs

import { loadReaderModules } from './lib/load-reader-modules.mjs';

const { ReaderBodyChapterNames: B, ReaderActionMarker, cleanup } = await loadReaderModules();

let failures = 0;
function equal(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a === e) return;
  failures++;
  console.error(`FAIL ${label}\n  expected ${e}\n  actual   ${a}`);
}

try {
  // ---- 识别章节名行 ----
  equal(B.headingText('　　第22章'), '第22章', '缩进的章节号行');
  equal(B.headingText('第二十二章 新衣服'), '第二十二章 新衣服', '中文数字带章名');
  equal(B.headingText('第１２回　归来'), '第１２回　归来', '全角数字');
  equal(B.headingText('第22章 她来了！'), '第22章 她来了！', '章名带感叹号');
  equal(B.headingText('第二章开始的时候，他已经走了。'), '', '以“第二章”开头的正文句子');
  equal(B.headingText('第一次见面'), '', '没有章/回/节');
  equal(B.headingText('　　在四个孩子的狂热期待中'), '', '普通正文');
  const action = ReaderActionMarker.create('3', 'https://example.invalid/c', '段评');
  equal(B.headingText(`第22章${action}`), '第22章', '章名行挂着段评标记');

  // ---- 找出位置、取当前章名 ----
  const text = '　　上一章的后半段。\n\n　　第22章\n\n　　在四个孩子的期待中。\n\n　　第23章 新衣服\n\n　　正文。';
  const headings = B.find(text);
  equal(headings.map((h) => h.text), ['第22章', '第23章 新衣服'], '找出两个章名');
  equal(headings[0].offset, text.indexOf('第22章'), '偏移在缩进之后');
  equal(B.nameAt(headings, 0), '', '第一个章名之前');
  equal(B.nameAt(headings, text.indexOf('第22章')), '第22章', '章名所在位置');
  equal(B.nameAt(headings, text.indexOf('在四个')), '第22章', '章名之后');
  equal(B.nameAt(headings, text.length), '第23章 新衣服', '最后一章');
  equal(B.unindentHeadings(text).split('\n')[2], '第22章', '章名行去缩进');
  equal(B.unindentHeadings(text).split('\n')[0], '　　上一章的后半段。', '正文行保留缩进');

  // ---- 推上一章 ----
  equal(B.previousName('第22章'), '第21章', '阿拉伯数字减一');
  equal(B.previousName('第２２回 归来'), '第21回', '全角数字');
  equal(B.previousName('第1章'), '', '第 1 章没有上一章');
  equal(B.previousName('第二十二章'), '', '中文数字不推');

  // ---- 开关前后换算位置 ----
  const before = '第43章\n\n　　上一章的后半段内容。\n\n　　第22章\n\n　　在四个孩子的期待中。';
  const after = '　　上一章的后半段内容。\n\n第22章\n\n　　在四个孩子的期待中。';
  equal(B.mapOffsetBySnippet(before, before.indexOf('在四个'), after), after.indexOf('在四个'), '去掉章首标题后同一句');
  equal(B.mapOffsetBySnippet(after, after.indexOf('上一章'), before), before.indexOf('上一章'), '反向换算');
  equal(B.mapOffsetBySnippet(before, 0, after), 0, '章首');
} finally {
  cleanup();
}

if (failures > 0) {
  console.error(`reader-body-chapter-names-check: ${failures} 项失败`);
  process.exit(1);
}
console.log('reader-body-chapter-names-check: ok');
