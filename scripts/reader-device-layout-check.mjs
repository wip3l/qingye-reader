// 各设备排版：排版参数的取值与合并、本地存档的上传/删除/首次询问状态，以及接进云同步的几处规则。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { loadReaderModules } from './lib/load-reader-modules.mjs';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const modules = await loadReaderModules();
const { ReaderDeviceLayouts: L, ReaderDeviceLayout, ReaderLayoutValues, ReaderLayoutTheme, ReaderLayoutGroups,
  ReaderInfoBarConfig } = modules;
// vm 里建的对象原型和这边不同，比较前先转成纯数据。
const plain = value => JSON.parse(JSON.stringify(value));
const compile = text => stripTypeScriptTypes(text.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export /gm, ''));
const values = (patch = {}) => L.normalize({ ...new ReaderLayoutValues(), ...patch });
function device(patch = {}, name = 'MatePad', kind = 'tablet') {
  const result = new ReaderDeviceLayout();
  result.deviceName = name;
  result.deviceKind = kind;
  result.updatedAt = 1000;
  result.layout = values(patch);
  return result;
}

const tests = {
  '取值越界、缺项和坏数据都回到可用范围'() {
    const bad = L.normalize({ fontSize: 999, marginLeft: -5, marginTop: '30', textAlign: 'x', infoBar: '{', bodyFontMode: 'custom', bodyFontName: '' });
    assert.equal(bad.fontSize, 50);
    assert.equal(bad.marginLeft, 0);
    assert.equal(bad.textAlign, 'justify');
    assert.notEqual(bad.bodyFontMode, 'custom', '没有字体名的自定义字体当作没设');
    assert.ok(ReaderInfoBarConfig.parse(bad.infoBar));
    assert.equal(L.parse(null), null);
    assert.equal(L.parse({ deviceName: 'x' }), null);
    assert.ok(L.same(L.normalize(bad), bad), '规整过的再规整不变');
  },
  '三类分开换，没勾的保持本机'() {
    const info = new ReaderInfoBarConfig();
    info.headerLeft = 'book';
    const own = values({ fontSize: 18, marginLeft: 20, marginRight: 20 });
    const other = values({ fontSize: 26, lineHeight: 20, marginLeft: 64, marginRight: 64, extendToStatusBar: true,
      headerEnabled: true, infoBar: info.serialize(), commentBubbleSize: 120 });
    const text = L.merge(own, other, ReaderLayoutGroups.of(true, false, false), []);
    assert.deepEqual([text.fontSize, text.lineHeight, text.commentBubbleSize, text.marginLeft, text.extendToStatusBar, text.headerEnabled],
      [26, 20, 120, 20, false, false]);
    const margin = L.merge(own, other, ReaderLayoutGroups.of(false, true, false), []);
    assert.deepEqual([margin.fontSize, margin.marginLeft, margin.extendToStatusBar, margin.headerEnabled], [18, 64, true, false]);
    const bar = L.merge(own, other, ReaderLayoutGroups.of(false, false, true), []);
    assert.deepEqual([bar.fontSize, bar.marginLeft, bar.headerEnabled, L.info(bar.infoBar).headerLeft], [18, 20, true, 'book']);
    assert.ok(L.same(L.merge(own, other, ReaderLayoutGroups.of(true, true, true), []), other), '全勾就和对方一样');
    assert.equal(L.changes(own, own).length, 0);
    assert.ok(L.changes(own, other).some(change => change.label === '左右边距' && change.before === '20' && change.after === '64'));
  },
  '本机没有的字体不换，有同名的按显示名认'() {
    const other = values({ bodyFontMode: 'custom', bodyFontName: '霞鹜文楷.ttf' });
    const all = ReaderLayoutGroups.of(true, true, true);
    assert.equal(L.merge(values(), other, all, []).bodyFontMode, 'global');
    assert.deepEqual(L.missingFonts(other, []), ['霞鹜文楷.ttf']);
    assert.equal(L.merge(values(), other, all, ['霞鹜文楷']).bodyFontMode, 'custom');
    assert.deepEqual(L.missingFonts(other, ['霞鹜文楷']), []);
  },
  '平板的宽边距在手机上会提醒，本来就这么宽的不提醒'() {
    const wide = values({ fontSize: 24, marginLeft: 72, marginRight: 72 });
    assert.ok(L.charsPerLine(wide, 360) < L.MIN_CHARS_PER_LINE);
    assert.equal(L.marginTooWide(values(), wide, 360), true);
    assert.equal(L.marginTooWide(values(), wide, 1200), false);
    assert.equal(L.marginTooWide(wide, wide, 360), false);
  },
  '内容指纹不含更新时间，主题顺序不影响，超过上限只丢主题'() {
    const a = device({ fontSize: 22 });
    for (const id of ['b', 'a']) a.themes.push(Object.assign(new ReaderLayoutTheme(), { id, layout: values() }));
    const b = plain(a);
    b.updatedAt = 9999;
    b.themes.reverse();
    assert.equal(L.contentKey(L.fit(L.parse(a))), L.contentKey(L.fit(L.parse(b))));
    const small = L.fit(L.parse(a), JSON.stringify(a).length - 200);
    assert.ok(small.themes.length < 2);
    assert.equal(small.layout.fontSize, 22);
  },

  async '存档：别的设备的收下、删除，待删的再更新也不放回来'() {
    const { store } = storeHarness();
    assert.equal(await store.receive({}, 'u', 'pad', device({ fontSize: 24 })), true);
    await store.receive({}, 'u', 'phone', Object.assign(device({}, '旧手机', 'phone'), { updatedAt: 2000 }));
    await store.saveNames({}, 'u', { pad: '客厅平板' });
    assert.deepEqual(plain((await store.others({}, 'u', 'me')).map(item => item.name)), ['旧手机', '客厅平板']);
    assert.equal((await store.others({}, 'other-user', 'me')).length, 0, '按账号分开');
    await store.requestDelete({}, 'u', 'pad');
    assert.equal(await store.receive({}, 'u', 'pad', device({ fontSize: 30 })), false);
    assert.equal((await store.others({}, 'u', 'me')).length, 1);
    await store.forget({}, 'u', 'pad');
    assert.equal((await store.pendingDeletes({}, 'u')).size, 0);
  },
  async '存档：重启后读回，上传、被别处删除的状态分得开'() {
    const h = storeHarness();
    await h.store.receive({}, 'u', 'pad', device());
    const first = await h.store.noteOwnContent({}, 'u', 'k1');
    assert.equal(await h.store.noteOwnContent({}, 'u', 'k1'), first, '内容没变，时间不变');
    await h.store.confirmUploaded({}, 'u');
    const again = storeHarness(h.disk).store;
    assert.equal((await again.others({}, 'u', 'me')).length, 1);
    assert.equal((await again.own({}, 'u')).uploadedKey, 'k1');
    await again.ownRemoved({}, 'u');
    assert.deepEqual([(await again.own({}, 'u')).removedKey, (await again.own({}, 'u')).uploadedKey], ['k1', '']);
  },
  async '存档：首次同步收完、云端有别的设备才问，问过不再问'() {
    const { store } = storeHarness();
    await store.syncStarted({}, 'u', true, true);
    await store.receive({}, 'u', 'pad', device());
    assert.equal(await store.askPending({}, 'u'), false, '还没收完先不问');
    await store.syncFinished({}, 'u', 'me');
    assert.equal(await store.askPending({}, 'u'), true);
    assert.equal(await store.pulled({}, 'u'), true);
    await store.clearAsk({}, 'u');
    assert.equal(await store.askPending({}, 'u'), false);
    await store.syncStarted({}, 'alone', true, true);
    await store.syncFinished({}, 'alone', 'me');
    assert.equal(await store.askPending({}, 'alone'), false, '云端没有别的设备');
    await store.syncStarted({}, 'old', false, false);
    await store.syncFinished({}, 'old', 'me');
    assert.equal(await store.pulled({}, 'old'), false, '只拉新变更的不算从头拉过');
  },
  async '存档：换了同步设备号，旧号那份跟着删'() {
    const { store } = storeHarness();
    await store.noteOwnContent({}, 'u', 'k1');
    await store.confirmUploaded({}, 'u');
    await store.deviceRenewed({}, 'u', 'old-id');
    assert.deepEqual([...await store.pendingDeletes({}, 'u')], ['old-id']);
    assert.equal((await store.own({}, 'u')).uploadedKey, '');
  },

  '同步：别的设备的排版不在本机列表里不会被删，只删用户点了删除的'() {
    const sync = coordinatorHarness();
    const state = { entities: {
      'reader_layout:me': { revision: 3, contentHash: 'h', deleted: false, localKey: 'me' },
      'reader_layout:pad': { revision: 5, contentHash: 'p', deleted: false, localKey: 'pad' },
      'reader_layout:gone': { revision: 7, contentHash: 'g', deleted: false, localKey: 'gone' } } };
    const deletes = plain(sync.buildOperations([], state, {}, new Set(['gone'])));
    assert.deepEqual(deletes.map(item => [item.operation, item.entityId, item.baseRevision]), [['delete', 'gone', 7]]);
    sync.available = false;
    assert.equal(sync.buildOperations([], state, {}, new Set(['gone'])).length, 0, '服务端不支持时先不发');
  },
  '同步：服务端不认识时先撤下最晚加入的类型'() {
    const sync = coordinatorHarness();
    const batch = ['book_annotation', 'read_work_merge', 'reader_layout'].map(entityType => ({ entityType }));
    assert.equal(sync.rejectedOptionalType(new sync.AccountApiError('INVALID_ENTITY_TYPE'), batch), 'reader_layout');
    assert.equal(sync.rejectedOptionalType(new sync.AccountApiError('INVALID_ENTITY_TYPE'), batch.slice(0, 2)), 'read_work_merge');
    assert.equal(sync.rejectedOptionalType(new sync.AccountApiError('OTHER'), batch), '');
  },
  '同步：归“阅读偏好”管，不进设置历史和首次同步的默认设置判断'() {
    const coordinator = readEtsModule('account/CloudSyncCoordinator.ets');
    assert.match(method(coordinator, 'scopeAllows'), /'reader_layout'\) \{\s+return settings\.readingPreferencesEnabled;/);
    assert.doesNotMatch(method(coordinator, 'buildPreferenceEntitiesUnhashed'), /LAYOUT_ENTITY_TYPE|reader_layout/);
    assert.match(method(coordinator, 'buildLocalEntities'), /DeviceLayoutService\.ownForUpload/);
  },
  '排版的每条保存路径都会记待同步，阅读设置同步的数据里仍不带排版'() {
    const settings = readEtsModule('utils/ReaderSettingsStore.ets');
    for (const name of ['saveLayoutSettings', 'saveReadingInteractionSettings', 'saveReaderFontStyleSettings',
      'saveReaderChromeSettings']) {
      assert.match(method(settings, name), /markTypographyChange\(previousTypography/, name);
    }
    assert.match(method(settings, 'saveTypographyToProfile'), /markReaderLayoutChanged\(\)/);
    const key = method(settings, 'typographyKey');
    for (const field of ['fontSize', 'fontWeight', 'letterSpacing', 'textAlign', 'lineHeight', 'paragraphSpacing',
      'paragraphIndent', 'marginLeft', 'marginRight', 'marginTop', 'marginBottom', 'commentBubbleSize', 'extendToStatusBar',
      'readerHeaderEnabled', 'readerFooterEnabled', 'readerInfoBarConfig', 'bodyFontMode', 'bodyFontFamily', 'titleFontMode',
      'titleFontFamily', 'titleFontSize', 'titleFontWeight', 'titleStyleRaw']) {
      assert.ok(key.includes(`settings.${field}`), `typographyKey 少了 ${field}`);
    }
    const payload = /class ReaderPreferencesSyncPayload \{([\s\S]*?)\n\}/.exec(readEtsModule('account/ReaderPreferencesSync.ets'))[1];
    assert.doesNotMatch(payload, /^  (?:fontSize|margin\w*|lineHeight|\w*InfoBar\w*)\??:/m);
  }
};

function method(source, name) {
  const start = source.search(new RegExp(`^  (?:private )?(?:static )?(?:async )?${name}\\(`, 'm'));
  assert(start >= 0, name);
  return source.slice(start, source.indexOf('\n  }', start) + 4);
}

function storeHarness(disk = new Map()) {
  const app = new Map();
  const context = vm.createContext({ console, Date, Promise,
    AppStorage: { get: key => app.get(key), setOrCreate: (key, value) => app.set(key, value) },
    preferences: { getPreferences: async () => ({
      get: async (key, fallback) => disk.has(key) ? disk.get(key) : fallback,
      put: async (key, value) => { disk.set(key, value); },
      delete: async key => { disk.delete(key); },
      flush: async () => {}
    }) },
    ReaderDeviceLayouts: L, ReaderDeviceLayout, ReaderLayoutValues });
  vm.runInContext(compile(readEtsModule('account/DeviceLayoutStore.ets')) + '\nglobalThis.Store = DeviceLayoutStore;', context);
  return { store: context.Store, disk };
}

function coordinatorHarness() {
  const source = readEtsModule('account/CloudSyncCoordinator.ets');
  const context = vm.createContext({
    CloudSyncStateStore: { entityKey: (type, id) => `${type}:${id}` },
    util: { generateRandomUUID: () => 'id' } });
  vm.runInContext(stripTypeScriptTypes(`
    class CloudSyncOperation {} class CloudSyncEntityState {}
    class AccountApiError { constructor(code) { this.errorCode = code; } }
    class CloudSyncCoordinator {
      static LAYOUT_ENTITY_TYPE = 'reader_layout'; static MERGE_ENTITY_TYPE = 'read_work_merge';
      static MARK_ENTITY_TYPE = 'book_mark'; static ANNOTATION_ENTITY_TYPE = 'book_annotation';
      static AccountApiError = AccountApiError; static available = true;
      static scopeAllows() { return true; } static layoutSyncAvailable() { return CloudSyncCoordinator.available; }
      static mergeSyncAvailable() { return true; } static markSyncAvailable() { return true; }
      static annotationSyncAvailable() { return true; }
      ${method(source, 'buildOperations').replace('private ', '')}
      ${method(source, 'rejectedOptionalType').replace('private ', '')}
    }
    globalThis.api = CloudSyncCoordinator;`), context);
  return context.api;
}

let failures = 0;
try {
  for (const [name, test] of Object.entries(tests)) {
    try { await test(); console.log(`PASS: ${name}`); }
    catch (error) { failures++; console.error(`FAIL: ${name}\n${error.stack}`); }
  }
} finally {
  modules.cleanup();
}
if (failures) process.exitCode = 1;
