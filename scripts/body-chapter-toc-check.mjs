#!/usr/bin/env node
// 按正文分章：章名扫描、正文目录合并拆开、位置换算的检查。
// Usage: node --experimental-strip-types scripts/body-chapter-toc-check.mjs

import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';
import { loadReaderModules } from './lib/load-reader-modules.mjs';

const { BodyChapterToc: T, BodyChapterStart: S, ReaderActionMarker: A, ReaderTextNormalizer: N, cleanup } =
  await loadReaderModules();

let failures = 0;
function equal(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a === e) return;
  failures++;
  console.error(`FAIL ${label}\n  expected ${e}\n  actual   ${a}`);
}

const rule = /^第\s*[0-9一二三四五六七八九十百零-]+\s*[章回](?:\s+.{0,30})?$/;
const isTitle = (_raw, candidate) => rule.test(candidate);

try {
  // ---- 扫描 ----
  let scan = T.scan('第11章 灯塔（上）\n\n　　灯塔的门没有锁。\n　　他摸着墙往上走。', isTitle, '第11章 灯塔（上）');
  equal(scan.heads, ['第11章 灯塔（上）'], '开头的章名');
  equal(scan.leading, false, '章名前没有正文');
  equal(scan.chars[0] > 10, true, '章名下面有正文');
  scan = T.scan('　　信封很薄。\n　　背面写着一行小字。', isTitle, '第11章 灯塔（下）');
  equal([scan.heads.length, scan.leading], [0, true], '没有章名的后半章（整章都接在上一章后面）');
  scan = T.scan('第11章 灯塔（下）\n　　信封很薄。', isTitle, '第11章 灯塔（下）');
  equal([scan.heads, scan.leading], [['第11章 灯塔（下）'], false], '后半章重复写了章名');
  scan = T.scan('　　求月票！\n第12章 雨夜\n　　雨下了一夜。', isTitle, '第12章 雨夜');
  equal([scan.heads, scan.leading], [['第12章 雨夜'], true], '章名前有正文');

  // ---- 合并与拆开 ----
  const titles = ['第10章 归航', '第11章 灯塔（上）', '第11章 灯塔（下）', '第12章 雨夜来客', '第13-14章 合并更新',
    '第15章 潮信（1）', '第15章 潮信（2）', '第16章 无名信', '第三卷', '第17章 风起'];
  const texts = [
    '第10章 归航\n　　船靠岸了。',
    '第11章 灯塔（上）\n　　灯塔的门没有锁。',
    '　　信封很薄。',
    '第12章 雨夜来客\n　　有人敲门。',
    '第13-14章 合并更新\n第十三章 旧账簿\n　　账簿最后一页。\n第十四章 渡口\n　　渡口比记得的窄。',
    '第15章 潮信（1）\n　　潮水来了。',
    '第15章 潮信（2）\n　　又退了。',
    null,
    null,
    '第17章 风起\n　　风起了。'
  ];
  const scans = texts.map((text, i) => text === null ? null : T.scan(text, isTitle, titles[i]));
  const volumes = titles.map((_, i) => i === 8);
  const result = T.build(titles, scans, volumes);
  equal(result.entries.map(e => e.title), ['第10章 归航', '第11章 灯塔', '第12章 雨夜来客', '第十三章 旧账簿',
    '第十四章 渡口', '第15章 潮信', '第16章 无名信', '第三卷', '第17章 风起'], '正文目录章名');
  equal(result.entries.map(e => [e.sourceIndex, e.head, e.sourceCount]),
    [[0, 0, 1], [1, 0, 2], [3, 0, 1], [4, 1, 1], [4, 2, 1], [5, 0, 2], [7, -1, 1], [8, -1, 1], [9, 0, 1]], '对照');
  equal([result.mergedCount, result.splitCount, result.uncachedCount], [2, 1, 1], '合并、拆开、未缓存计数');
  equal(result.starts, [S.PROMOTE, S.PROMOTE, S.CONTINUE, S.PROMOTE, S.PROMOTE, S.PROMOTE, S.CONTINUE, S.SOURCE,
    S.SOURCE, S.PROMOTE], '章首方式');
  equal(result.entries.filter(e => e.split).map(e => e.title), ['第十三章 旧账簿', '第十四章 渡口'], '拆开的章');

  // ---- 位置换算 ----
  const paged = '第十三章 旧账簿\n\n　　账簿最后一页。\n第十四章 渡口\n　　渡口比记得的窄。';
  const offsets = T.locateHeads(paged, scans[4], isTitle);
  equal(offsets, [-1, 0, paged.indexOf('第十四章')], '排版正文里的章名位置');
  equal(T.entryAt(result, 4, offsets, 0), 3, '第十三章开头');
  equal(T.entryAt(result, 4, offsets, paged.indexOf('渡口比')), 4, '第十四章里');
  equal(T.entryAt(result, 2, [], 3), 1, '接着上一章的后半章');
  equal(T.entryOfSource(result, 3), 2, '排成章首的章');
  equal(T.entryOfSource(result, 7), 6, '没缓存的章');
  equal(T.bodyAfterHead(texts[4], 1, isTitle), '　　账簿最后一页。\n第十四章 渡口\n　　渡口比记得的窄。', '去掉排成章首的章名行');

  // ---- 章名键 ----
  equal(T.titleKey('第 11 章 灯塔(2/3)'), T.titleKey('第11章灯塔'), '分段标记和空白不算');
  equal(T.mergedTitle('第15章 潮信（1）'), '第15章 潮信', '合并后的章名');
  equal(T.looksLikePart('第11章 灯塔（上）'), true, '像被拆开的一半');
  equal(T.looksLikePart('第11章 灯塔'), false, '普通章名');
  equal(T.mapOffsetBySnippet('标题\n\n　　灯塔的门没有锁。', 4, '　　灯塔的门没有锁。'), 2, '按片段找回位置');

  // ---- 长度按码点数，和数据库的 length(content) 一致 ----
  equal(['', '普通正文', '𠮷野家😀', '半个\ud83d'].map(T.storedLength), [0, 4, 4, 3], '表情、生僻字算一个字');

  // ---- 章评入口不跟着章名行一起丢 ----
  const comment = A.create('章评', 'https://site.example/comment', '章评', '12');
  equal(A.findFirst(comment)?.data.title, '章评', '章评标记');
  equal(T.bodyAfterHead(`${comment}第11章 灯塔\n　　门没有锁。`, 0, isTitle), `${comment}　　门没有锁。`, '排成章首后章评入口还在');

  // ---- 阅读页与扫描服务 ----
  const clean = (text) => text.replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
  const context = vm.createContext({ console: { warn() {} }, BodyChapterToc: T, BodyChapterStart: S, ReaderActionMarker: A,
    ReaderTextNormalizer: N, LocalBookService: { hasEpubImageMarkers: () => false }, getContext: () => ({}),
    setTimeout: (run) => { timers.push(run); return timers.length; }, clearTimeout: (id) => { timers[id - 1] = null; } });
  const timers = [];
  vm.runInContext(stripTypeScriptTypes(clean(readEtsModule('core/book/BodyChapterTocService.ets'))), context);
  const Service = vm.runInContext('BodyChapterTocService', context);
  const page = readEtsModule('pages/ReadBook.ets');
  const method = (name) => {
    const at = page.search(new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm'));
    if (at < 0) throw new Error(`ReadBook 里没有 ${name}`);
    return page.slice(at, page.indexOf('\n  }', at) + 4).replace('private ', '');
  };
  const host = vm.runInContext(stripTypeScriptTypes(`({${['composePagedSourceText', 'loadReaderBodyTocOnOpen',
    'setReaderBodyTocState', 'buildReaderBodyToc', 'dropPendingReaderBodyToc', 'applyPendingReaderBodyToc',
    'retryFetchChapters'].map(method).join(',')}})`), context);
  Object.assign(host, { readerRemovesDuplicateTitle: () => false, readerMergesSoftWrappedLines: () => true,
    readerMergesBrokenParagraphs: () => false, buildIndentedChapterBody: (text) => text,
    readerRemovesChapterTitle: () => false, readerVolumeTitle: () => '' });
  equal(host.composePagedSourceText(2, `${comment}　　信封很薄。`, '', true).startsWith(comment), true, '接着上一章排时章评入口还在');

  const chapter = (title) => ({ title, url: `/${title}` });
  const list = [chapter('第1章'), chapter('第2章')];
  equal(Service.sameCatalog(list, list.map((c) => ({ ...c }))), true, '同一份目录的副本');
  equal([Service.sameCatalog(list, [...list, chapter('第3章')]), Service.sameCatalog(list, [list[0], chapter('第2章 改名')])],
    [false, false], '多了一章、改了名');

  const builds = [];
  Service.enabled = () => true;
  Service.ruleRef = () => 'rule';
  Service.passThroughOf = (chapters) => chapters.map(() => false);
  Service.build = (_context, _book, chapters, _ref, _progress, cancelled, limit) => new Promise((resolve) => {
    builds.push({ chapters, cancelled, quick: limit !== undefined, resolve });
  });
  const stateOf = (chapters, cached) => {
    const scanned = chapters.map((c, i) => cached.includes(i) ? T.scan(`${c.title}\n　　正文。`, isTitle, c.title) : null);
    return { ruleSignature: 'r', scans: scanned, skipped: chapters.length - cached.length,
      result: T.build(chapters.map((c) => c.title), scanned, chapters.map(() => false)) };
  };
  const flush = async () => { for (let i = 0; i < 10; i++) await new Promise((resolve) => setImmediate(resolve)); };
  let idle = false;
  const applied = [];
  Object.assign(host, { book: {}, chapters: list, bookLoadSerial: 1, readerBodyTocLoadSerial: 0, readerBodyTocPending: null,
    readerBodyTocPendingTimerId: -1, readerBodyTocState: null, readerBodyTocVersion: 0, readerBodyTocHeadOffsetCache: new Map(),
    readerEntryAlive: true, readerPageVisible: true, canSwapReaderBodyToc: () => idle,
    applyReaderBodyTocState(state) { applied.push(state); this.setReaderBodyTocState(state); } });
  const opened = host.loadReaderBodyTocOnOpen();
  builds[0].resolve(stateOf(list, []));
  await opened;
  equal(host.readerBodyTocEntries.length, 2, '打开时先用记住的结果');
  host.chapters = [...list];
  host.readerBodyTocState = stateOf(list, [1]);
  builds[1].resolve(stateOf(list, [0]));
  await flush();
  equal([applied.length, timers.length], [0, 1], '读者正忙时补扫结果先等着');
  idle = true;
  timers[0]();
  equal([applied.length, applied[0]?.scans.map((s) => s !== null)], [1, [true, true]],
    '目录数组换了副本也照样换上，期间读过的章不丢');
  // 刷新出新章节：按新目录重排，旧目录的补扫作废。
  const longer = [...list, chapter('第3章')];
  const before = builds.length;
  Object.assign(host, { isLoading: false, readerEngine: () => ({ book: {}, chapters: longer, chapterMarksRevision: 0,
    refreshToc: async () => {} }), loadContent: async () => { host.loadedWith = host.readerBodyTocEntries.length; } });
  const stub = new Proxy(host, { get: (target, key) => key in target ? target[key] : () => undefined });
  const refreshed = host.retryFetchChapters.call(stub);
  await flush();
  equal(builds.length, before + 1, '刷新目录后重排正文目录');
  builds[before].resolve(stateOf(longer, [0, 1, 2]));
  await refreshed;
  await flush();
  equal([host.readerBodyTocEntries.length, host.loadedWith], [3, 3], '新章节进了正文目录，而且在重新排版之前');
} finally {
  cleanup();
}

if (failures > 0) {
  console.error(`${failures} check(s) failed`);
  process.exit(1);
}
console.log('body-chapter-toc-check: ok');
