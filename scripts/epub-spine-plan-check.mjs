// EPUB / MOBI 分章：文件分给几个线程扫描再拼起来（scanRanges + scanRange + combine），与一个线程边扫边拼（plan）
// 结果必须逐字段相同；读 OPF、目录和分章都在后台线程里做。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { readEtsModule, toNodeModuleSource } from './lib/ets-module-staging.mjs';

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'epub-spine-plan-check-'));
const book = new Map();
try {
  const modules = ['core/book/ReaderMarkerScan.ts', 'core/book/ReaderImageMarker.ts', 'core/book/ReaderActionMarker.ts',
    'core/book/EpubNoteLink.ts', 'core/book/EpubLinkTarget.ts', 'core/book/EpubCssBackground.ts',
    'core/book/EpubHtmlConverter.ts', 'core/book/EpubChapterPlanner.ts', 'core/book/EpubSpinePlanner.ts'];
  for (const relative of modules) {
    const target = path.join(dir, relative);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, toNodeModuleSource(readEtsModule(relative), relative));
  }
  // 读文件和图片尺寸要系统接口，换成从内存取；转换仍走真正的 EpubHtmlConverter。
  globalThis.__book = book;
  fs.writeFileSync(path.join(dir, 'core/book/LocalChapterContentLoader.ts'), `
import { EpubChapterPlanner } from './EpubChapterPlanner.ts';
import { EpubHtmlConverter } from './EpubHtmlConverter.ts';
export class LocalHtmlFileCache {}
export class LocalChapterContentLoader {
  static readHtmlFileSync(file) {
    if (!globalThis.__book.has(file)) throw new Error('missing ' + file);
    return globalThis.__book.get(file);
  }
  static async readHtmlFile(file) { await null; return LocalChapterContentLoader.readHtmlFileSync(file); }
  static async pageStyle() { return null; }
  static async convertBody(body, file, root, startId, endId) {
    return EpubHtmlConverter.convertBody(body, (source) => ({ path: root + '/' + source, width: 0, height: 0 }), startId, endId);
  }
  static async loadSegments(root, variable) {
    return EpubChapterPlanner.decodeSegments(variable).map((segment) => {
      const body = EpubHtmlConverter.bodyOf(LocalChapterContentLoader.readHtmlFileSync(segment.path));
      return EpubHtmlConverter.convertBody(body, (source) => ({ path: root + '/' + source, width: 0, height: 0 }),
        segment.startId, segment.endId).content;
    }).join('\\n\\n');
  }
}
`);
  const load = (relative) => import(pathToFileURL(path.join(dir, relative)).href);
  const { EpubSpinePlanner, EpubSpineFile } = await load('core/book/EpubSpinePlanner.ts');
  const { EpubTocEntry } = await load('core/book/EpubChapterPlanner.ts');
  const { EpubHtmlConverter } = await load('core/book/EpubHtmlConverter.ts');
  const warn = console.warn;

  let seed = 7;
  const random = (limit) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 65536) % limit; };
  const root = '/book';
  const makeBook = (count, comic) => {
    book.clear();
    const files = [];
    const toc = [];
    for (let index = 0; index < count; index++) {
      const file = new EpubSpineFile();
      file.path = `${root}/text/${index}.xhtml`;
      const kind = comic ? (index % 9 === 4 ? 0 : 7) : random(12);
      let body = `<div id="a${index}"><h1>第${index}章</h1><p>${'正文&amp;文字。'.repeat(20 + random(400))}</p></div>`;
      if (kind === 1) body += `<div id="b${index}"><h2>第二节<rt>x</rt></h2><p>${'下半章。'.repeat(random(300))}</p></div>`;
      if (kind === 2) body = `<p>第${index}卷</p>`;
      if (kind === 3) body = '<p>&nbsp;</p><div> </div>';
      if (kind === 7) body = `<p><img src="p${index}.jpg"/></p>`;
      const html = `<html><head><title>${kind === 4 ? '书名' : `标题${index}`}</title></head><body>${body}</body></html>`;
      if (kind === 5) file.isImage = true;
      else if (kind !== 6) book.set(file.path, kind === 8 ? '' : html); // 6：文件读不出来；8：空文件
      file.nonLinear = random(15) === 0;
      file.size = Buffer.byteLength(book.get(file.path) ?? '');
      files.push(file);
      const add = (fragment, title, depth, isVolume, volume) => {
        const entry = new EpubTocEntry();
        Object.assign(entry, { path: file.path, fragment, title, depth, isVolume, volume });
        toc.push(entry);
      };
      const volume = `卷${Math.floor(index / 10)}`;
      if (kind === 2) add('', volume, 0, true, volume);
      else if (random(4) > 0) {
        add('', `第${index}章`, 1, false, volume);
        if (kind === 1) add(`b${index}`, '第二节', 1, false, volume);
        if (random(20) === 0) add('gone', '找不到的锚点', 1, false, volume);
      }
    }
    return { files, toc };
  };
  const json = (value) => JSON.parse(JSON.stringify(value));
  const inLanes = async (files, toc, ranges) => {
    const scans = [];
    // 每段在自己的线程里跑：互相没有共享状态，做完的先后不影响结果。
    for (const range of [...ranges].reverse()) {
      EpubHtmlConverter.clearAnchorIndex();
      scans.unshift(json(await EpubSpinePlanner.scanRange(json(files.slice(range.from, range.to)), json(toc), root, '书名')));
    }
    return await EpubSpinePlanner.combine(json(files), json(toc), scans.flat(), root);
  };

  console.warn = () => {};
  let parallel = 0;
  let comics = 0;
  for (let round = 0; round < 24; round++) {
    const comic = round % 6 === 5;
    const { files, toc } = makeBook(5 + random(160), comic);
    const useToc = round % 4 === 3 ? [] : toc;
    const expected = json(await EpubSpinePlanner.plan(files, useToc, root, '书名', true, async () => {}));
    assert(expected.isComic || expected.chapters.length > 0);
    if (expected.isComic) comics++;
    assert.deepEqual(json(await EpubSpinePlanner.plan(files, useToc, root, '书名', false, async () => {})), expected,
      '退回主线程的异步读取结果相同');
    for (const count of [2, 5, 12]) {
      // 样书不大，直接按段数切，不看总字节数的门槛。
      const size = Math.ceil(files.length / count);
      const ranges = [];
      for (let from = 0; from < files.length; from += size) ranges.push({ from, to: Math.min(files.length, from + size) });
      assert.deepEqual(json(await inLanes(files, useToc, ranges)), expected, `第 ${round} 本分 ${count} 段`);
      parallel++;
    }
  }
  console.warn = warn;
  assert(comics >= 3 && parallel === 72);

  // ---- 写死预期：卷名、图片页取目录名、辅助内容、没有目录条目时用文档标题 ----
  book.clear();
  const spine = [];
  const entries = [];
  const page = (name, html, options = {}, listed = null) => {
    const file = Object.assign(new EpubSpineFile(), { path: `${root}/${name}`, size: 1 }, options);
    if (html !== null) book.set(file.path, html);
    spine.push(file);
    if (listed) entries.push(Object.assign(new EpubTocEntry(), { path: file.path }, listed));
  };
  const text = (title, body) => `<html><head><title>${title}</title></head><body>${body}</body></html>`;
  page('plate.jpg', null, { isImage: true }, { title: '卷首图', volume: '卷一' });
  page('one.xhtml', text('甲', '<h1>一</h1><p>第一章的正文，有一些字。</p>'), {}, { title: '第一章', volume: '卷一' });
  page('note.xhtml', text('注', '<p>没列进目录的弹注。</p>'), { nonLinear: true });
  page('answer.xhtml', text('答', '<p>列进目录的答案页，照样成章。</p>'), { nonLinear: true }, { title: '答案', volume: '卷二' });
  const shape = (plan) => plan.chapters.map((chapter) => [chapter.title, chapter.volume, chapter.imageOnly,
    chapter.segments.map((segment) => segment.path.slice(root.length + 1)).join('+')]);
  const both = async (files, toc) => {
    const whole = await EpubSpinePlanner.plan(files, toc, root, '书名', true, async () => {});
    const lanes = await inLanes(files, toc, files.map((_, index) => ({ from: index, to: index + 1 })));
    assert.deepEqual(json(lanes), json(whole));
    return shape(whole);
  };
  assert.deepEqual(await both(spine, entries), [['卷首图', '卷一', true, 'plate.jpg'],
    ['第一章', '卷一', false, 'one.xhtml'], ['答案', '卷二', false, 'answer.xhtml']]);
  book.set(`${root}/a.xhtml`, text('后记', '<p>没有标题元素的一页。</p>'));
  book.set(`${root}/b.xhtml`, text('书名', '<h2>有标题</h2><p>文档标题就是书名。</p>'));
  const untitled = ['a.xhtml', 'b.xhtml'].map((name) =>
    Object.assign(new EpubSpineFile(), { path: `${root}/${name}`, size: 1 }));
  assert.deepEqual((await both(untitled, [])).map((chapter) => chapter[0]), ['后记', '有标题']);

  await assert.rejects(EpubSpinePlanner.combine([new EpubSpineFile()], [], [], root), /扫描结果不齐/);

  // ---- 分段：首尾相接、不重不漏；小书、特大文件、不知道大小时不分 ----
  const sized = (sizes) => sizes.map((size, index) => Object.assign(new EpubSpineFile(), { path: `${index}`, size }));
  const KB = 1024;
  for (const sizes of [Array(1579).fill(11 * KB), [...Array(40).fill(100 * KB), 3000 * KB], [3000 * KB, 1, 0, 0],
    Array(3).fill(900 * KB)]) {
    const ranges = EpubSpinePlanner.scanRanges(sized(sizes), 12);
    assert(ranges.length > 1 && ranges.length <= 12, `${ranges.length}`);
    assert.equal(ranges[0].from, 0);
    assert.equal(ranges.at(-1).to, sizes.length);
    ranges.forEach((range, index) => {
      assert(range.to > range.from);
      if (index > 0) assert.equal(range.from, ranges[index - 1].to);
    });
  }
  assert.equal(EpubSpinePlanner.scanRanges(sized(Array(37).fill(16 * KB)), 12).length, 0, '小书');
  assert.equal(EpubSpinePlanner.scanRanges(sized([...Array(500).fill(20 * KB), 5000 * KB]), 12).length, 0, '有特大文件');
  assert.equal(EpubSpinePlanner.scanRanges(sized([...Array(500).fill(20 * KB), -1]), 12).length, 0, '不知道大小');
  assert.equal(EpubSpinePlanner.scanRanges([], 12).length, 0);

  // ---- 读 OPF、目录在后台线程里做，主线程只等结果 ----
  const service = readEtsModule('core/book/LocalBookService.ets');
  assert(service.includes('await EpubPackageTask.read(extractRoot)') && !service.includes('XmlPullParser'));
  const task = readEtsModule('core/concurrency/EpubPackageTask.ets');
  assert(task.includes('@Concurrent') && task.includes('taskpool.execute(readEpubPackageInTask'));
  assert(!/\bawait\b/.test(readEtsModule('core/book/EpubPackageReader.ets')), '后台线程里同步读');
  console.log(`epub spine plan check passed (${parallel} parallel plans)`);
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
