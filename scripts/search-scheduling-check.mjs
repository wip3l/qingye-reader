// 搜索调度：进度补发、慢源让位、简繁补搜后置、上次超时的书源排后，以及脚本没改状态时书源表不算变过。
// 用虚拟时钟跑真实的 SearchCoordinator，只把单个书源的网络与解析换成给定的耗时和结果。
// node --experimental-strip-types scripts/search-scheduling-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = (file) => fs.readFileSync(new URL('../entry/src/main/ets/' + file, import.meta.url), 'utf8');

function createClock() {
  let now = 1_800_000_000_000;
  let serial = 0;
  const timers = new Map();
  return {
    now: () => now,
    pending: () => timers.size,
    advance: (ms) => { now += ms; },
    setTimeout: (fn, ms = 0) => {
      const id = ++serial;
      timers.set(id, { id, at: now + Math.max(0, ms), fn });
      return id;
    },
    clearTimeout: (id) => { timers.delete(id); },
    async until(done) {
      while (!done()) {
        for (let i = 0; i < 4; i++) await new Promise((resolve) => setImmediate(resolve));
        if (done()) return;
        const next = [...timers.values()].sort((a, b) => a.at - b.at || a.id - b.id)[0];
        assert.ok(next, '没有定时器了，搜索却还没结束');
        timers.delete(next.id);
        now = Math.max(now, next.at);
        next.fn();
      }
    },
  };
}

const PASSED = 1, FAILED = 2, NO_RESULTS = 3, NEEDS_VERIFICATION = 4, TEMPORARY = 5;

/** prefs 传同一个对象等于同一台设备重启应用。 */
function createApp(prefs = new Map()) {
  const clock = createClock();
  const app = new Map();
  const errors = [];
  class BookSource {}
  Object.assign(BookSource, { VALIDATION_PASSED: PASSED, VALIDATION_FAILED: FAILED, VALIDATION_NO_RESULTS: NO_RESULTS,
    VALIDATION_NEEDS_VERIFICATION: NEEDS_VERIFICATION, VALIDATION_TEMPORARY_ERROR: TEMPORARY });
  const context = vm.createContext({
    BookSource,
    console: { log() {}, info() {}, warn() {}, error: (...args) => errors.push(args.map(String).join(' ')) },
    Date: class extends Date { static now() { return clock.now(); } },
    setTimeout: clock.setTimeout,
    clearTimeout: clock.clearTimeout,
    AppStorage: { get: (key) => app.get(key), setOrCreate: (key, value) => app.set(key, value) },
    HttpClient: class {
      constructor(timeout) { this.timeout = timeout; }
      cancelAll() { this.cancelledAll = true; }
      async execute(req) { return { retries: !req.noTimeoutRetry }; }
    },
    VerificationSupport: { clearVerification() {} },
    NativeSourceService: { siteOf: () => '', isNative: (source) => (source.jsLib || '').startsWith('native:'),
      definitionOf: (source) => JSON.parse(source.jsLib.slice('native:'.length)) },
    BookTypeSupport: { MEDIA_CATEGORIES: ['novel', 'comic', 'audio', 'video'], mediaCategoryOf: () => 'novel' },
    RuleExecutionService: { get: () => ({ clearOwner() {}, cancelOwner() {} }) },
    BookFieldSanitizer: { clean: (value) => value },
    SourceHostProbe: class { async unreachableReason() { return ''; } },
    preferences: { getPreferences: async (_context, name) => {
      if (!prefs.has(name)) prefs.set(name, new Map());
      const store = prefs.get(name);
      return { get: async (key, fallback) => store.get(key) ?? fallback, put: async (key, value) => { store.set(key, value); }, flush: async () => {} };
    } },
  });
  for (const file of ['SearchChineseScript.ts', 'SearchSlotScheduler.ts', 'SearchTimeoutMemory.ts', 'SourceHostQueue.ts', 'SearchCoordinator.ts']) {
    const code = read('core/book/' + file).replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
    vm.runInContext(stripTypeScriptTypes(code, { mode: 'strip' }), context);
  }
  const [Coordinator, Script, Memory, Scheduler] = ['SearchCoordinator', 'SearchChineseScript', 'SearchTimeoutMemory', 'SearchSlotScheduler']
    .map((name) => vm.runInContext(name, context));
  Memory.bindContext({});
  return { clock, prefs, errors, Coordinator, Script, Memory, Scheduler };
}

// 书源的 ms 是搜完的耗时；has 为真时搜得到书，dead 时等满 ms 后按超时失败。死站的 24 秒是先等 8 秒、再重试等 16 秒，不重试就只等 8 秒。
const site = (name, fields = {}) => ({ bookSourceUrl: 'https://' + name, bookSourceName: name, bookSourceGroup: '', ms: 300, has: false,
  searchUrl: '/search?q={{key}}', searchRule: { bookList: '.item', name: 'h3@text', bookUrl: 'a@href' }, ...fields });
const many = (count, name, fields) => Array.from({ length: count }, (_, index) => site(name + index, fields));

async function search(app, sources, { keyword = '斗破苍穹', concurrency = 6, options = {}, cancelAt = 0, reuse = null } = {}) {
  const { clock, Coordinator } = app;
  const start = clock.now();
  const log = { requests: [], shown: new Map(), progress: [], peak: 0, peakScript: 0, finishedAt: -1 };
  let running = 0, scripts = 0;
  const coordinator = reuse || new Coordinator(concurrency);
  log.coordinator = coordinator;
  coordinator.searchOne = async (source, word) => {
    const request = { name: source.bookSourceName, word, at: clock.now() - start };
    log.requests.push(request); // 先记下再发请求：同时开跑的几个书源要按开跑的先后记
    request.retries = (await coordinator.httpFor(source).execute({})).retries;
    return await answer(source, word, request.retries);
  };
  const answer = (source, word, retries) => new Promise((resolve, reject) => {
    running++;
    if (source.script) scripts++;
    log.peak = Math.max(log.peak, running);
    log.peakScript = Math.max(log.peakScript, scripts);
    clock.setTimeout(() => {
      running--;
      if (source.script) scripts--;
      if (source.broken) return reject(new Error('坏掉的书源'));
      if (source.dead) return resolve({ books: [], validationStatus: TEMPORARY, reason: source.reason || '请求超时' });
      if (!source.has || (source.onlyWord && source.onlyWord !== word)) {
        return resolve({ books: [], validationStatus: NO_RESULTS, reason: '未搜索到结果' });
      }
      resolve({ books: [{ name: source.onlyWord || keyword, author: '', kind: '', intro: '', origin: source.bookSourceUrl,
        bookUrl: source.bookSourceUrl + '/1' }], validationStatus: PASSED, reason: '' });
    }, source.dead && !retries ? Math.min(source.ms, 7990) : source.ms);
  });
  const result = coordinator.search(keyword, (progress) => {
    log.progress.push({ at: clock.now() - start, done: progress.done, total: progress.total, finished: progress.finished });
    for (const book of progress.sortedResults) {
      const name = book.origin.replace('https://', '');
      if (!log.shown.has(name)) log.shown.set(name, clock.now() - start);
    }
  }, { targetSources: sources, maxResultsPerCategory: 150, ...options }).then((books) => {
    log.finishedAt = clock.now() - start;
    log.books = books;
  });
  if (cancelAt) clock.setTimeout(() => coordinator.cancel(), cancelAt);
  await clock.until(() => log.finishedAt >= 0);
  await result;
  log.order = log.requests.map((request) => request.name);
  return log;
}

// 1. 刷新间隔内到的结果到点就补发，不等下一个书源搜完。
{
  const app = createApp();
  const log = await search(app, [site('a', { ms: 100, has: true }), site('b', { ms: 200, has: true }), site('slow', { ms: 20000, has: true })]);
  assert.equal(log.shown.get('a'), 100);
  assert.equal(log.shown.get('b'), 600, '第二个结果在间隔到点时显示');
  assert.equal(log.progress.filter((item) => item.finished).length > 0, true);
  assert.equal(app.clock.pending(), 0, '搜完不留定时器');
}

// 2. 死站等满 3 秒就让出名额；在跑的有上限；慢站的结果照收。
{
  const app = createApp();
  const sources = [...many(6, 'dead', { ms: 24000, dead: true }), site('late', { ms: 9000, has: true }), ...many(40, 'ok', { has: true })];
  const log = await search(app, sources);
  assert.equal(app.Scheduler.YIELD_AFTER_MS, 3000);
  assert.ok(log.shown.get('ok0') <= 3800, `前面全是死站时，后面的书源 3 秒后就能搜到，实际 ${log.shown.get('ok0')}`);
  assert.ok(log.shown.has('late'), '让出名额的慢站搜到的书照样显示');
  assert.equal(log.books.length, 41);
  assert.equal(log.finishedAt, 24000);
  const crowded = await search(createApp(), many(60, 'dead', { ms: 24000, dead: true }));
  assert.equal(crowded.peak, 18, '并发 6 时最多 18 个在跑');
  assert.equal((await search(createApp(), many(60, 'dead', { ms: 24000, dead: true }), { concurrency: 12 })).peak, 24);
  assert.equal((await search(createApp(), many(20, 'dead', { ms: 24000, dead: true }), { concurrency: 1 })).peak, 3);
}

// 3. 用到共用网页运行时的书源不让位：脚本队列满了会报错、丢结果。
{
  const rules = [
    { searchUrl: '@js:java.ajax(baseUrl)' }, { searchUrl: '<js>baseUrl</js>' }, { searchUrl: '/s?t={{(()=>1)()}}' },
    { searchUrl: '/s?q={{key}},{"webView":true}' }, { header: '@js:JSON.stringify({})' }, { header: '<js>"{}"</js>' },
    { searchRule: { bookList: '@js:JSON.parse(result)' } }, { searchRule: { bookList: '.item', name: 'h3@text<js>result</js>' } },
    { jsLib: 'native:{"search":{"webView":{"waitFor":".item"}}}' },
    { jsLib: 'native:{"js":"function s(){return native.fetch({webView:true})}","search":{"script":"s"}}' },
  ];
  const app = createApp();
  const uses = (fields) => new app.Coordinator(6).usesSharedWebRuntime(site('x', fields));
  for (const fields of rules) assert.equal(uses(fields), true, JSON.stringify(fields));
  for (const fields of [{}, { searchUrl: '/s?q={{java.urlEncode(key)}}' }, { header: '{"Referer":"https://x/a.js"}' }, { jsLib: 'function a(){}' },
    { jsLib: 'native:{"search":{}}' }, { jsLib: 'native:{"search":{"url":"/s"},"content":{"webView":true}}' },
    { jsLib: 'native:{"js":"function c(){return native.fetch({webView:true})}","search":{"url":"/s"},"content":{"script":"c"}}' },
    { jsLib: 'native:{坏掉的定义' }]) assert.equal(uses(fields), false, JSON.stringify(fields));
  const log = await search(app, many(20, 'js', { ms: 15000, script: true, searchUrl: '@js:1' }));
  assert.equal(log.peakScript, 6);
}

// 4. 补搜排在所有书源的第一遍之后，补到的照样显示；全部补完才算搜完。
{
  const app = createApp();
  const converter = { toSimplified: (text) => text.replaceAll('蒼', '苍'), toTraditional: (text) => text.replaceAll('苍', '蒼') };
  const hints = new Map();
  const chineseScript = new app.Script(converter, hints);
  const sources = [...many(8, 'none'), site('trad', { has: true, onlyWord: '斗破蒼穹' }), ...many(12, 'ok', { has: true }),
    site('dead', { ms: 24000, dead: true })];
  const log = await search(app, sources, { options: { chineseScript } });
  const firstPass = log.requests.slice(0, sources.length);
  assert.equal(new Set(firstPass.map((request) => request.name)).size, sources.length, '先把每个书源搜一遍');
  assert.ok(firstPass.every((request) => request.word === '斗破苍穹'));
  const retries = log.requests.slice(sources.length);
  assert.deepEqual(retries.map((request) => request.name).sort(), [...many(8, 'none').map((source) => source.bookSourceName), 'trad'].sort(),
    '只补搜正常答复但没有相关结果的，超时的不补');
  assert.ok(retries.every((request) => request.word === '斗破蒼穹'));
  assert.ok(log.shown.has('trad'));
  assert.equal(hints.get('https://trad'), 't', '记住补搜才搜到的写法');
  assert.equal(hints.get('https://ok0'), 's');
  assert.ok(log.progress.every((item) => item.finished || item.done < item.total));
  assert.deepEqual([log.progress.at(-1).done, log.progress.at(-1).finished], [sources.length, true]);
  const again = await search(app, [sources[8], sources[9]], { options: { chineseScript } });
  assert.deepEqual(again.requests.map((request) => request.word), ['斗破蒼穹', '斗破苍穹'], '记住之后各只搜一次');
}

// 5. 上次等到超时的书源下次排最后，重启应用也记得；答复过一次就恢复，过期作废。
{
  const prefs = new Map();
  const app = createApp(prefs);
  const sources = [site('dead', { ms: 24000, dead: true }), site('refused', { ms: 50, dead: true }), site('limited', { ms: 60000, dead: true, concurrentRate: '1/60000',
    reason: '书源限流：等待超过 60 秒仍未轮到（并发率 1/60000）' }), site('script', { ms: 24000, dead: true, searchUrl: '@js:1' }),
    site('slow', { ms: 9000, has: true }), site('ok', { has: true })];
  const names = sources.map((source) => source.bookSourceName);
  assert.deepEqual((await search(app, sources)).order, names, '没有记录时按原来的先后');
  const moved = [...names.slice(1), 'dead'];
  assert.deepEqual((await search(app, sources)).order, moved, '只有真正等到超时的往后排');
  const restarted = createApp(prefs);
  assert.deepEqual((await search(restarted, sources)).order, moved);
  const recovered = sources.map((source) => source.bookSourceName === 'dead' ? { ...source, dead: false, ms: 200 } : source);
  assert.deepEqual((await search(restarted, recovered)).order, moved);
  assert.deepEqual((await search(restarted, recovered)).order, names, '正常答复过就回到原位');
  await search(app, sources);
  app.clock.advance(8 * 24 * 3600 * 1000);
  assert.deepEqual((await search(app, sources)).order, names, '一周以上的记录不算数');
}

// 5b. 超时过的书源只等一次、不再重试；没再超时就恢复。从第一次超时算起满一周，再完整等一次。
{
  const app = createApp();
  const sources = [site('dead', { ms: 24000, dead: true }), site('late', { ms: 20000, has: true }), ...many(4, 'ok', { has: true })];
  const single = (log) => log.requests.filter((request) => !request.retries).map((request) => request.name);
  const first = await search(app, sources);
  assert.deepEqual([single(first), first.finishedAt], [[], 24000]);
  const second = await search(app, sources);
  assert.deepEqual(single(second), ['dead'], '只有等到超时的不再重试，慢但能答复的照常');
  assert.equal(second.books.length, 5);
  assert.deepEqual(single(await search(app, [sources[0]])), [], '只搜这一个书源时照常重试');
  assert.deepEqual(single(await search(app, [sources[0]], { reuse: second.coordinator })), [], '同一个协调器接着搜，不沿用上一轮的');
  assert.deepEqual(single(await search(app, sources, { options: { validationOnly: true } })), [], '批量校验照常重试');
  for (let day = 0; day < 6; day++) {
    app.clock.advance(24 * 3600 * 1000);
    assert.deepEqual(single(await search(app, sources)), ['dead'], '只等一次的 8 秒也算超时，不会一次等一次不等');
  }
  app.clock.advance(24 * 3600 * 1000);
  assert.deepEqual(single(await search(app, sources)), [], '天天搜也不会让记录一直续下去');
  const back = sources.map((source) => source.bookSourceName === 'dead' ? { ...source, dead: false, has: true, ms: 200 } : source);
  assert.deepEqual(single(await search(app, back)), ['dead']);
  assert.deepEqual(single(await search(app, back)), []);

  const weak = createApp();
  const offline = [...many(4, 'dead', { ms: 24000, dead: true }), ...many(3, 'ok', { has: true })];
  await search(weak, offline);
  assert.deepEqual(single(await search(weak, offline)), [], '一多半都超时过，按网络不好算，照常重试');

  const coordinator = new app.Coordinator(6);
  coordinator.cancel();
  assert.ok(coordinator.http.cancelledAll && coordinator.singleAttemptHttp.cancelledAll, '取消时两边的请求都要停');
  const code = read('core/book/SearchCoordinator.ts');
  assert.ok(code.includes('new AnalyzeUrl(source, this.httpFor(source)).trustSourceAuthoredUrl()'));
  assert.ok(code.includes('await NativeSourceService.search(source, this.httpFor(source), keyword'));
}

// 6. 批量校验不改先后、不记超时，仍按站点限流。
{
  const app = createApp();
  app.Memory.note('https://a', true);
  const done = [];
  const log = await search(app, [site('a', { ms: 9000, dead: true }), site('b'), site('c', { ms: 9000, dead: true })], { options: { validationOnly: true,
    onSourceComplete: async (source) => { done.push(source.bookSourceName); } } });
  assert.deepEqual(log.order, ['a', 'b', 'c']);
  assert.deepEqual(done.sort(), ['a', 'b', 'c']);
  assert.deepEqual([...app.Memory.timeouts.keys()], ['https://a']);
}

// 7. 取消后不再开新的书源，也不再推送攒着的结果；单个书源意外出错不影响其他书源。
{
  const app = createApp();
  const log = await search(app, [site('a', { ms: 100, has: true }), site('b', { ms: 200, has: true }), ...many(30, 'slow', { ms: 5000 })], { cancelAt: 300 });
  assert.ok(log.requests.every((request) => request.at <= 300));
  assert.equal(log.shown.get('b') === undefined || log.shown.get('b') >= 5000, true, '补发的定时器在取消后不推送');
  assert.equal(app.clock.pending(), 0);
  const broken = await search(createApp(), [site('bad', { broken: true }), site('ok', { has: true })]);
  assert.deepEqual([...broken.shown.keys()], ['ok']);
}

// 8. 书源脚本每跑完一次都会来存运行状态，没改就不写库，也不让搜索页重读全部书源。
{
  const source = read('model/data/AppDatabase.ts');
  const at = source.indexOf('  async updateBookSourceLoginRuntime(');
  const row = { variable: 'v', loginHeader: '', loginInfo: '{"a":1}' };
  let writes = 0, closed = 0;
  const context = vm.createContext({ relationalStore: { RdbPredicates: class { equalTo() {} } }, AppDatabase: { sourceRevision: 0 } });
  const db = vm.runInContext(stripTypeScriptTypes(`({${source.slice(at, source.indexOf('\n  }\n', at) + 4)}})`), context);
  Object.assign(db, { getStringColumn: (_set, column) => row[column], store: {
    query: async () => ({ goToFirstRow: () => true, close: () => { closed++; } }),
    update: async (values) => { writes++; Object.assign(row, values); } } });
  await db.updateBookSourceLoginRuntime('https://a', 'v', '', '{"a":1}');
  assert.deepEqual([writes, context.AppDatabase.sourceRevision], [0, 0]);
  await db.updateBookSourceLoginRuntime('https://a', 'v', 'token', '{"a":1}');
  assert.deepEqual([writes, context.AppDatabase.sourceRevision, row.loginHeader], [1, 1, 'token']);
  await db.updateBookSourceLoginRuntime('https://a', 'v', '', '{"a":1}');
  assert.deepEqual([writes, context.AppDatabase.sourceRevision, row.loginHeader], [2, 2, ''], '退出登录清空令牌也算变过');
  assert.equal(closed, 3);
}

console.log('search-scheduling-check passed');
