// 原生排版的闪退保护：认出崩溃时是不是正在原生排版，是就关掉实验室开关并存下来；以及开关的默认值规则。
// 运行：node --experimental-strip-types scripts/native-crash-guard-check.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = file => fs.readFileSync(new URL('../' + file, import.meta.url), 'utf8').replace(/\r\n/g, '\n');
const script = file => stripTypeScriptTypes(read('entry/src/main/ets/' + file)
  .replace(/^import\s[\s\S]*?;\n/gm, '').replace(/^export (?=class|interface|type)/gm, ''));

const LIB = '/data/storage/el1/bundle/libs/arm64/libreader_native.so';
const SYMBOL = 'ReaderNativeLayoutParagraphs';
const text = { file: '/system/lib64/libnative_drawing_ndk.z.so', symbol: 'OH_Drawing_TypographyLayout.cfi' };
const layout = { file: LIB, symbol: SYMBOL };
const ripple = { file: LIB, symbol: '' };
const main = { file: '/system/lib64/platformsdk/libace_napi.z.so', symbol: 'uv_run' };

/** 一台设备：首选项落盘，进程可以重启。 */
function device(api = 26) {
  const disk = new Map();
  const files = new Map();
  const boot = () => {
    const app = new Map();
    let receive = null;
    const fileIo = {
      OpenMode: { CREATE: 1, WRITE_ONLY: 2, TRUNC: 4, READ_ONLY: 0 },
      accessSync: path => files.has(path) || [...files.keys()].some(key => key.startsWith(`${path}/`)),
      mkdirSync() {}, listFileSync: dir => [...files.keys()].filter(key => key.startsWith(`${dir}/`))
        .map(key => key.slice(dir.length + 1)),
      readTextSync: path => files.get(path), openSync: path => ({ fd: path }), closeSync() {},
      writeSync: (fd, value) => files.set(fd, value), unlinkSync: path => files.delete(path)
    };
    const context = vm.createContext({
      console, setTimeout, fileIo, util: {},
      deviceInfo: { sdkApiVersion: api, marketName: '', productModel: '', displayVersion: '' },
      AppStorage: { get: key => app.get(key), setOrCreate: (key, value) => app.set(key, value) },
      CrashContextTrail: { describe: () => '' },
      hiAppEvent: { domain: { OS: 'OS' }, event: { APP_CRASH: 'APP_CRASH', APP_FREEZE: 'APP_FREEZE',
        APP_KILLED: 'APP_KILLED', RESOURCE_OVERLIMIT: 'RESOURCE_OVERLIMIT' },
        addWatcher: watcher => { receive = watcher.onReceive; } },
      preferences: { getPreferences: async () => ({ get: async (key, fallback) => disk.has(key) ? disk.get(key) : fallback,
        put: async (key, value) => { disk.set(key, value); }, flush: async () => {} }) }
    });
    vm.runInContext(['utils/NativeCrashFrames.ts', 'utils/NativeLayoutStore.ets', 'utils/CrashReportStore.ets']
      .map(script).join('\n') + '\nthis.api = { NativeCrashFrames, NativeLayoutStore, CrashReportStore };', context);
    const { NativeLayoutStore, CrashReportStore } = context.api;
    CrashReportStore.start({ filesDir: '/files' });
    return {
      store: NativeLayoutStore, reports: CrashReportStore, app,
      async deliver(params, name = 'APP_CRASH') {
        receive('OS', [{ name, appEventInfos: [{ params }] }]);
        await vm.runInContext('CrashReportStore.writeChain', context);
      }
    };
  };
  return { disk, boot };
}

let clock = 1800000000000;
const crash = (exceptionFrames, threads = [], type = 'NativeCrash') => ({ time: clock++, foreground: true, pid: 1,
  crash_type: type, bundle_version: '1', exception: { signal: { signo: 11 }, thread_name: 'x', frames: exceptionFrames },
  threads });

test('闪退在原生排版里：关掉开关、存下来、记录里写明', async () => {
  const phone = device();
  phone.disk.set('labNativeLayout', true);
  let app = phone.boot();
  await app.store.load({});
  assert.equal(app.store.enabled(), true);
  await app.deliver(crash([text, layout]));
  assert.equal(app.store.enabled(), false, '这次运行里立即生效');
  const [summary] = app.reports.list();
  assert.equal(summary.nativeLayoutOff, true);
  assert.match(app.reports.reportText(summary.id), /原生排版：闪退时正在使用，已自动关闭/);
  app = phone.boot();
  await app.store.load({});
  assert.equal(app.store.enabled(), false, '重启后仍然关着');
});

test('事件比读开关先到也能关掉', async () => {
  const phone = device();
  phone.disk.set('labNativeLayout', true);
  const app = phone.boot();
  await app.deliver(crash([layout]));
  await app.store.load({});
  assert.equal(app.store.enabled(), false);
});

test('倒下的是别的线程、原生排版正在另一个线程上跑，也算', async () => {
  const phone = device();
  phone.disk.set('labNativeLayout', true);
  const app = phone.boot();
  await app.deliver(crash([main], [{ thread_name: 'OS_FFRT', frames: [text, layout] }]));
  assert.equal(app.store.enabled(), false);
  assert.equal(phone.disk.get('labNativeLayout'), false);
});

test('不相干的闪退不动开关，也不写那句话', async () => {
  const phone = device();
  phone.disk.set('labNativeLayout', true);
  const app = phone.boot();
  await app.store.load({});
  await app.deliver(crash([ripple]));
  await app.deliver(crash([main]));
  await app.deliver(crash([text], [{ frames: [] }, {}]));
  await app.deliver({ time: clock++, foreground: true, crash_type: 'JsError', exception: { name: 'TypeError',
    message: SYMBOL, stack: `at ${SYMBOL} (libreader_native.so)` } });
  await app.deliver({ time: clock++, foreground: true, crash_type: 'NativeCrash' });
  assert.equal(app.store.enabled(), true);
  assert.equal(phone.disk.get('labNativeLayout'), true);
  const list = app.reports.list();
  assert.equal(list.length, 5);
  assert.ok(list.every(item => item.nativeLayoutOff === undefined && !/原生排版/.test(app.reports.reportText(item.id))));
});

test('开关本来就关着：照常记闪退，不说自动关闭；关掉后用户能再打开', async () => {
  const phone = device();
  const app = phone.boot();
  await app.store.load({});
  await app.deliver(crash([layout]));
  assert.equal(app.reports.list()[0].nativeLayoutOff, undefined);
  await app.store.save({}, true);
  assert.equal(app.store.enabled(), true);
});

test('没动过开关时按默认值：总开关没放开前都关着，放开后只对 API 26 起生效', async () => {
  const source = script('utils/NativeLayoutStore.ets');
  const enabledOn = async (code, api, saved) => {
    const app = new Map();
    const context = vm.createContext({ deviceInfo: { sdkApiVersion: api },
      AppStorage: { get: key => app.get(key), setOrCreate: (key, value) => app.set(key, value) },
      preferences: { getPreferences: async () => ({ get: async (_key, fallback) => saved ?? fallback }) } });
    vm.runInContext(code + '\nthis.store = NativeLayoutStore;', context);
    await context.store.load({});
    return context.store.enabled();
  };
  const open = source.replace(/(DEFAULT_ON\s*=\s*)(?:true|false)/, '$1true');
  assert.notEqual(open.match(/DEFAULT_ON\s*=\s*true/), null);
  assert.deepEqual(await Promise.all([20, 23, 25, 26, 27].map(api => enabledOn(open, api))),
    [false, false, false, true, true]);
  assert.equal(await enabledOn(open, 26, false), false, '手动关过的保持关着');
  assert.equal(await enabledOn(open, 23, true), true, '低版本手动打开过的保持开着');
});

test('排版入口的短名字留在库里，调用栈才认得出来', () => {
  assert.match(read('entry/src/main/cpp/reader_native/text_layout.h'),
    /extern "C" __attribute__\(\(visibility\("default"\)\)\) bool ReaderNativeLayoutParagraphs\(/);
  assert.match(read('entry/src/main/ets/utils/CrashReportStore.ets'), /'libreader_native\.so', 'ReaderNativeLayoutParagraphs'/);
});
