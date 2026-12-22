#!/usr/bin/env node
// 夹在正文里的不可见字符：只从显示文字里去掉，源文本偏移（进度、书签、划线、朗读）照旧。
// Usage: node --experimental-strip-types scripts/reader-invisible-text-check.mjs

import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { loadReaderModules } from './lib/load-reader-modules.mjs';

const root = new URL('../entry/src/main/ets/', import.meta.url);
const compile = file => stripTypeScriptTypes(fs.readFileSync(new URL(file, root), 'utf8')
  .replace(/^import\s+[\s\S]*?\s+from\s+['"][^'"]+['"];?\r?$/gm, '').replace(/\bexport /g, ''), { mode: 'transform' });

const m = await loadReaderModules();
try {
  const T = m.ReaderInvisibleText;
  const marks = ['\u200B', '\u200C', '\u200D', '\u200E', '\u200F', '\u2060', '\uFEFF'];

  // ---- 哪些去掉，哪些留下 ----
  for (const z of marks) {
    assert.equal(T.visible(`${z}被他${z}的目光${z}，钉在“${z}哦${z}”……${z}`), '被他的目光，钉在“哦”……');
    assert.equal(T.visible(`第12${z}章`), '第12章', '越过数字看到汉字');
    assert.equal(T.visible(`𠮷${z}A`), '𠮷A', '扩展区汉字');
    assert.equal(T.visible(`一。\n${z}\n二。`), '一。\n\n二。', '整行只有不可见字符');
    assert.equal(T.visible(`Hello${z}world`), `Hello${z}world`, '西文之间不动');
    assert.equal(T.strip(`Hello${z}world`), 'Helloworld');
  }
  for (const kept of ['👨\u200D👩\u200D👧', '他看着👨\u200D👩\u200D👧笑了', '❤\uFE0F\u200D🔥', '👩\u200D💻',
    'می\u200Cخواهم', '\u200Fשלום.\u200F', 'क्\u200Dष']) {
    assert.equal(T.visible(kept), kept, '表情组合与需要它们的文字保留');
  }
  const long = '他' + '1'.repeat(40) + '\u200B' + '2'.repeat(40) + '她';
  assert.equal(T.visible(long), long.replace('\u200B', ''), '离得太远看不出是什么文字，两边都到头，按没有用处去掉');

  // ---- 文档解析 ----
  const sandbox = vm.createContext({ console, ReaderActionMarker: m.ReaderActionMarker, ReaderActionData: m.ReaderActionData,
    ReaderImageMarker: m.ReaderImageMarker, EpubNoteLink: m.EpubNoteLink });
  vm.runInContext(['core/reader/ReaderInvisibleText.ts', 'core/reader/ReaderTitleSplit.ts', 'core/reader/ReaderV2Document.ets']
    .map(compile).join('\n') + '\nglobalThis.api = { ReaderV2DocumentParser, ReaderV2SpeechText, ReaderTitleSplitSettings };', sandbox);
  const { ReaderV2DocumentParser: Parser, ReaderV2SpeechText: Speech } = sandbox.api;

  const comment = m.ReaderActionMarker.create('12', 'https://i.example/c', '段评');
  const image = m.ReaderImageMarker.create('https://i.example/a.png', 400, 300);
  const source = ['第12\u200B章 归来', '', `　　沈云舒被他\u200C的目光钉住。\u200B${comment}`, `　　\u200C\u200D她眨了下眼\u200C，👨\u200D👩\u200D👧`,
    image, '　　末段\u200B。'].join('\n');
  const document = Parser.parse(source, 0, '第12\u200B章 归来');
  assert.equal(document.sourceText, source, '源文本不变');
  assert.ok(document.displayText.includes('沈云舒被他的目光钉住。'));
  assert.ok(document.displayText.includes('　　她眨了下眼，👨\u200D👩\u200D👧\n'));
  assert.equal(document.blocks[0].title, true, '章名里夹不可见字符时仍认出标题');
  assert.equal(document.blocks[0].text, '第12章 归来');
  assert.equal(document.images.length, 1);
  assert.equal(document.actions.length, 1);

  // 每个看得见的字在两边互相对得上；映射单调；与逐段顺序查找的结果一致。
  const linear = (doc, target, display) => {
    for (const s of doc.offsets) {
      const [from, to, otherFrom, otherTo] = display ? [s.displayStart, s.displayEnd, s.sourceStart, s.sourceEnd] :
        [s.sourceStart, s.sourceEnd, s.displayStart, s.displayEnd];
      if (target < from || target > to) continue;
      if (to <= from || otherTo <= otherFrom) return otherFrom;
      return Math.round(otherFrom + (target - from) / (to - from) * (otherTo - otherFrom));
    }
    return -1;
  };
  const verify = (doc, src) => {
    let cursor = 0, displayCursor = 0, last = 0;
    for (const s of doc.offsets) {
      assert.equal(s.sourceStart, cursor); assert.equal(s.displayStart, displayCursor);
      cursor = s.sourceEnd; displayCursor = s.displayEnd;
    }
    assert.equal(cursor, src.length); assert.equal(displayCursor, doc.displayText.length);
    for (let at = 0; at <= doc.displayText.length; at++) {
      const mapped = doc.sourceOffsetForDisplay(at);
      assert.equal(mapped, linear(doc, at, true));
      assert.ok(mapped >= last); last = mapped;
    }
    for (let at = 0; at <= src.length; at++) assert.equal(doc.displayOffsetForSource(at), linear(doc, at, false));
  };
  verify(document, source);
  for (const word of ['沈云舒', '的目光', '眨了', '末段']) {
    const display = document.displayText.indexOf(word);
    assert.equal(document.displayOffsetForSource(source.indexOf(word)), display, `${word}：原文位置对到显示位置`);
    // 前面紧挨着不可见字符时落在那个字符上，之间没有看得见的字。
    const back = document.sourceOffsetForDisplay(display);
    assert.equal(T.strip(source.substring(back, source.indexOf(word))), '', `${word}：显示位置对回原文位置`);
  }
  const speech = Speech.build(document, source.indexOf('　　沈云舒'));
  assert.equal(speech.sourceOffsetAt(speech.text.indexOf('目光')), source.indexOf('目光'), '朗读位置照原文算');

  // 随机夹入，和没有夹入的版本比：显示文字、段落划分相同，偏移一一对应。
  let seed = 7;
  const random = n => (seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF) % n;
  for (let round = 0; round < 40; round++) {
    const lines = Array.from({ length: 1 + random(12) }, () => '　　' + '他走进屋里，坐下。'.repeat(1 + random(4)) +
      (random(4) === 0 ? comment : ''));
    const clean = lines.join('\n');
    const dirty = lines.map(line => line.split(/(\[\[.*?\]\])/).map(part => part.startsWith('[[') ? part :
      Array.from(part, char => random(3) === 0 ? char + marks[random(marks.length)] : char).join('')).join('')).join('\n');
    const a = Parser.parse(clean, 0, ''), b = Parser.parse(dirty, 0, '');
    assert.equal(b.displayText, a.displayText);
    assert.deepEqual(b.blocks.map(x => [x.text, x.displayStart, x.displayEnd]), a.blocks.map(x => [x.text, x.displayStart, x.displayEnd]));
    verify(b, dirty);
  }

  // 没有不可见字符的章节：一段正文仍是一条映射。
  assert.equal(Parser.parse('　　一段。\n　　二段。', 0, '').offsets.length, 1);

  // 每个字后面都夹一个的长章节：几千段映射，查位置不逐段扫。
  const heavy = '他\u200C走\u200C进\u200C屋\u200C里\u200C。'.repeat(4000);
  const heavyDocument = Parser.parse(heavy, 0, '');
  assert.ok(heavyDocument.offsets.length > 30000);
  const startedAt = performance.now();
  for (let at = 0; at < heavyDocument.displayText.length; at++) heavyDocument.sourceOffsetForDisplay(at);
  assert.ok(performance.now() - startedAt < 1000, '逐字查一遍不卡');

  // ---- 划线定位 ----
  const { BookAnnotation, BookAnnotationAnchor: Anchor } = m;
  const annotated = '　　沈云舒被他\u200C的目光钉在原地。';
  const mark = new BookAnnotation();
  Anchor.capture(mark, annotated, annotated.indexOf('他'), annotated.indexOf('钉'));
  assert.deepEqual(Anchor.resolve(mark, annotated), [mark.start, mark.end], '原文没变用原位置');
  const cleaned = annotated.replace('\u200C', '');
  const found = Anchor.resolve(mark, cleaned);
  assert.equal(cleaned.substring(found[0], found[1]), '他的目光', '换到没有夹字符的正文仍找得到');
  Anchor.capture(mark, cleaned, cleaned.indexOf('他'), cleaned.indexOf('钉'));
  const again = Anchor.resolve(mark, annotated);
  assert.equal(annotated.substring(again[0], again[1]), '他\u200C的目光', '反过来也找得到');
  assert.deepEqual(Anchor.trim('\u200C　x\u200F', 0, 4), [2, 3], '选区首尾不带不可见字符');
} finally {
  m.cleanup();
}
console.log('reader-invisible-text-check: ok');
