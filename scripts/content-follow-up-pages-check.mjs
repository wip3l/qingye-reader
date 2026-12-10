// 正文“下一页”：后面的页取不到、出错、为空、重复，或翻到下一章、目录页时，停下并保留前面取到的正文。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const file = new URL('../entry/src/main/ets/core/book/WebBookService.ts', import.meta.url);
const source = fs.readFileSync(file, 'utf8');
function method(name) {
  const at = source.search(new RegExp(`^  (?:private )?(?:static )?(?:async )?${name}\\(`, 'm'));
  assert(at >= 0, name);
  return source.slice(at, source.indexOf('\n  }', at) + 4);
}

class Ctx { loadFromJson() {} toPersistentJson() { return '{}'; } put() {} }
const fetchLog = [];
let pages = {};
let throwOnFetch = new Set();
class AnalyzeUrl {
  setCancelCheck() { return this; }
  async fetch(url) { fetchLog.push(['fetch', url]); return respond(url); }
  parse(url) { this.url = url; }
  buildRequest() { return { url: this.url }; }
  async fetchPrepared(req) { fetchLog.push(['prepared', req.url]); return respond(req.url); }
}
function respond(url) {
  if (throwOnFetch.has(url)) throw new Error('unparseable request options');
  const page = pages[url];
  return page ? { url, success: true, body: url, statusCode: 200 } : { url, success: false, body: '', statusCode: 404 };
}

const Service = vm.runInNewContext(stripTypeScriptTypes(`class Service {
  ${['getContentWithRules', 'fetchContentFollowUpPage', 'samePagePath', 'contentPageKey', 'urlWithoutFragment']
    .map(method).join('\n')}
}; Service`), {
  AnalyzeUrl, RuleContext: Ctx, Set, Promise, console: { log() {}, warn() {} },
  SourceEngineHost: { setError() {} }, ReaderImageRequest: { DEFAULT: {} },
  BookSourceDataUrlSupport: { isEncodedSource: () => false },
  EncodedSourceUrl: { canHandle: () => false },
  BookUrlResolver: { effectiveBase: (resp) => resp.url },
});

function service() {
  const s = new Service();
  Object.assign(s, {
    contentRequestCanceled: () => false, tryGetStageContent: async () => '', stageRuleCode: () => false,
    isPreparationCancelled: () => false, checkPreparation() {}, requestVerificationIfNeeded: () => false,
    getChapterBaseUrl: (c) => c.url, seedBookVariables() {}, seedSourceVariables() {}, seedChapterVariables() {},
    http: null,
    async parseContentPage(_s, _b, _c, body, _base, _ctx, _cancel, _debug, _img, readableFallback = true) {
      const page = pages[body];
      if (page.throws) throw new Error('image failed');
      return { content: page.content ?? (readableFallback ? page.fallback || '' : ''), nextUrl: page.next || '' };
    },
  });
  return s;
}
const src = { bookSourceName: 't', bookSourceType: 0, contentRule: { content: 'x', nextContentUrl: 'y' } };
const book = { bookUrl: 'https://www.a.com/book/1', tocUrl: 'https://www.a.com/book/1/', type: 0, variable: '' };
const chapter = { url: 'https://www.a.com/book/1/1.html' };
async function run(map, opts = {}) {
  pages = map; fetchLog.length = 0; throwOnFetch = new Set(opts.throwOn || []);
  return await service().getContentWithRules(src, book, chapter, null, null, {}, opts.nextChapter || '');
}

// 正常分页：两页拼起来，第二页起不走 WebView/备用地址那套 fetch。
assert.equal(await run({
  'https://www.a.com/book/1/1.html': { content: 'p1', next: 'https://www.a.com/book/1/1_2.html' },
  'https://www.a.com/book/1/1_2.html': { content: 'p2' },
}), 'p1\n\np2');
assert.deepEqual(fetchLog, [['fetch', chapter.url], ['prepared', 'https://www.a.com/book/1/1_2.html']]);

// 下一页 404：保留第一页，只请求一次。
assert.equal(await run({ [chapter.url]: { content: 'p1', next: 'https://www.a.com/book/1/1_2.html' } }), 'p1');
assert.equal(fetchLog.length, 2);

// 下一页地址解析抛错、第二页解析抛错：都保留第一页。
assert.equal(await run({ [chapter.url]: { content: 'p1', next: 'bad' } }, { throwOn: ['bad'] }), 'p1');
assert.equal(await run({
  [chapter.url]: { content: 'p1', next: 'https://www.a.com/book/1/1_2.html' },
  'https://www.a.com/book/1/1_2.html': { throws: true },
}), 'p1');

// 末页“下一页”给回空页或重复页（?page=N+1）：停，不空转到 50 页。
assert.equal(await run({
  [chapter.url]: { content: 'p1', next: 'https://www.a.com/book/1/1.html?p=2' },
  'https://www.a.com/book/1/1.html?p=2': { content: 'p1', next: 'https://www.a.com/book/1/1.html?p=3' },
  'https://www.a.com/book/1/1.html?p=3': { content: 'p1' },
}), 'p1');
assert.equal(fetchLog.length, 2);
assert.equal(await run({
  [chapter.url]: { content: 'p1', next: 'https://www.a.com/x?p=2' },
  'https://www.a.com/x?p=2': { fallback: '站点导航 版权所有', next: 'https://www.a.com/x?p=3' },
  'https://www.a.com/x?p=3': { content: 'p3' },
}), 'p1');

// 指向目录页、书页：不去取。
assert.equal(await run({ [chapter.url]: { content: 'p1', next: 'https://www.a.com/book/1/' } }), 'p1');
assert.equal(fetchLog.length, 1);
assert.equal(await run({ [chapter.url]: { content: 'p1', next: 'https://www.a.com/book/1' } }), 'p1');
assert.equal(fetchLog.length, 1);

// 下一章：地址相同，或只差域名写法，都停。
assert.equal(await run({ [chapter.url]: { content: 'p1', next: 'https://m.a.com/book/1/2.html' } },
  { nextChapter: 'https://www.a.com/book/1/2.html' }), 'p1');
assert.equal(fetchLog.length, 1);
// 只有根路径相同不算同一页。
assert.equal(await run({
  [chapter.url]: { content: 'p1', next: 'https://m.a.com/' },
  'https://m.a.com/': { content: 'p2' },
}, { nextChapter: 'https://www.a.com/' }), 'p1\n\np2');

console.log('content-follow-up-pages-check: ok');
