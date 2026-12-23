// Run: node scripts/recent-read-form-dimension-check.mjs
// 卡片进程空闲约 10 秒就被系统回收，系统定时刷新又不带尺寸和卡片名：新进程里也要画对版式、认对是哪种卡片，
// 不能退回默认的 2×4 或把书架卡片当成最近阅读。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(
  source.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export (default )?/gm, ''), { mode: 'strip' });
const DIMENSION_KEY = 'ohos.extra.param.key.form_dimension';
const IDENTITY_KEY = 'ohos.extra.param.key.form_identity';
const NAME_KEY = 'ohos.extra.param.key.form_name';
const settle = () => new Promise(resolve => setTimeout(resolve, 5));

/** 桌面上的卡片（系统侧）和落盘的首选项跨进程保留；每次 startProcess 都是一个内存全空的新卡片进程。 */
function device(running = {}, stored = [], names = {}) {
  const state = { running, disk: new Map([['forms', JSON.stringify(stored)]]), shown: new Map(), kinds: new Map(), queryFails: false,
    beforeAnswer: null };
  state.storedDimension = formId =>
    JSON.parse(state.disk.get('forms')).find(item => item.formId === formId)?.dimension;
  state.storedName = formId => JSON.parse(state.disk.get('forms')).find(item => item.formId === formId)?.name;
  state.startProcess = () => {
    const ctx = vm.createContext({
      console: { info() {}, warn() {}, error() {} },
      hilog: { info() {} },
      ConfigurationConstant: { ColorMode: { COLOR_MODE_DARK: 0 } },
      formInfo: { FormParam: { DIMENSION_KEY, IDENTITY_KEY, NAME_KEY }, VisibilityType: { FORM_VISIBLE: 1 } },
      formProvider: {
        updateForm: async (formId, data) => { state.shown.set(formId, data.dimension); state.kinds.set(formId, data.name); },
        getPublishedRunningFormInfoById: async formId => {
          state.beforeAnswer?.();
          if (state.queryFails || !(formId in state.running)) throw new Error('16501001');
          return { formId, dimension: state.running[formId], formName: names[formId] ?? 'RecentReadForm' };
        }
      },
      preferences: {
        removePreferencesFromCache: async () => {},
        getPreferences: async () => ({
          get: async (key, fallback) => state.disk.get(key) ?? fallback,
          put: async (key, value) => { state.disk.set(key, value); }, flush: async () => {}
        })
      },
      FormExtensionAbility: class { context = { config: { colorMode: 1 }, getApplicationContext() { return this; } }; },
      RECENT_READ_DEFAULT_DIMENSION: 3,
      DesktopCardData: {
        empty: (name, dimension) => ({ name, dimension }),
        load: async (_context, name, dimension) => ({ name, dimension, orderSignature: '' })
      },
      BookshelfDisplaySettingsStore: { dropPreferencesCache: async () => {} },
      RecentReadCardUpdater: { bindingData: data => data, closeFormImages() {} },
      ShelfCoverSlots: { reload: async () => {} },
      ThemePackStore: { reloadInstalled: async () => {} },
      WebParseSettingsStore: { STORE_NAME: 'web_parse', load: async () => {} }
    });
    vm.runInContext(['utils/RecentReadFormStore.ets', 'entryformability/RecentReadFormAbility.ets']
      .map(file => compile(readEtsModule(file))).join('\n') + '\nglobalThis.Ability = RecentReadFormAbility;', ctx);
    return new ctx.Ability();
  };
  return state;
}

// 添加 2×2、4×4 后进程被回收，定时刷新（参数里没有尺寸）仍按各自的尺寸画。
for (const dimension of [2, 3, 4]) {
  const phone = device({ a: dimension });
  const added = phone.startProcess().onAddForm({ parameters: { [IDENTITY_KEY]: 'a', [DIMENSION_KEY]: dimension } });
  assert.equal(added.dimension, dimension);
  await settle();
  phone.shown.clear();
  phone.startProcess().onUpdateForm('a', {});
  await settle();
  assert.equal(phone.shown.get('a'), dimension, `定时刷新 ${dimension}`);
  assert.equal(phone.storedDimension('a'), dimension);
}

// 旧版本存错成 2×4 的卡片：下一次刷新就按系统给的尺寸画，并把存储改正。点刷新按钮、恢复可见走的是同一条路。
for (const refresh of [
  ability => ability.onUpdateForm('a'),
  ability => ability.onFormEvent('a', JSON.stringify({ action: 'message', params: { action: 'refresh' } })),
  ability => ability.onChangeFormVisibility({ a: 1 })
]) {
  const phone = device({ a: 2 }, [{ formId: 'a', dimension: 3 }]);
  refresh(phone.startProcess());
  await settle();
  assert.equal(phone.shown.get('a'), 2);
  assert.equal(phone.storedDimension('a'), 2);
}

// 系统查询失败：用存下的尺寸；什么都没有时用默认的画，但不把默认值存下来。
{
  const phone = device({}, [{ formId: 'a', dimension: 4 }]);
  phone.queryFails = true;
  phone.startProcess().onUpdateForm('a');
  phone.startProcess().onUpdateForm('b');
  await settle();
  assert.equal(phone.shown.get('a'), 4);
  assert.equal(phone.shown.get('b'), 3);
  assert.equal(phone.storedDimension('b'), undefined);
}

// 查询途中用户改了尺寸：以改后的为准，旧答案不能盖回去。
{
  const phone = device({ a: 2 });
  const ability = phone.startProcess();
  phone.beforeAnswer = () => { phone.beforeAnswer = null; ability.onSizeChanged('a', 4); };
  ability.onUpdateForm('a');
  await settle();
  assert.equal(phone.shown.get('a'), 4);
  assert.equal(phone.storedDimension('a'), 4);
}

// 书架卡片：进程回收后照样按书架卡片刷新；系统查不到时用存下的名字；旧版本没存名字的按最近阅读算。
{
  const phone = device({ s: 4 }, [], { s: 'ShelfCaseForm' });
  const added = phone.startProcess().onAddForm({ parameters: { [IDENTITY_KEY]: 's', [DIMENSION_KEY]: 4,
    [NAME_KEY]: 'ShelfCaseForm' } });
  assert.equal(added.name, 'ShelfCaseForm');
  await settle();
  for (const queryFails of [false, true]) {
    phone.queryFails = queryFails;
    phone.kinds.clear();
    phone.startProcess().onUpdateForm('s', {});
    await settle();
    assert.equal(phone.kinds.get('s'), 'ShelfCaseForm');
    assert.equal(phone.shown.get('s'), 4);
  }
  // 只告诉新尺寸时不能把名字冲掉。
  phone.startProcess().onSizeChanged('s', 2);
  await settle();
  assert.equal(phone.kinds.get('s'), 'ShelfCaseForm');
  assert.deepEqual([phone.storedName('s'), phone.storedDimension('s')], ['ShelfCaseForm', 2]);

  const old = device({}, [{ formId: 'a', dimension: 4 }]);
  old.queryFails = true;
  old.startProcess().onUpdateForm('a');
  await settle();
  assert.deepEqual([old.kinds.get('a'), old.shown.get('a')], ['', 4]);
}

console.log('recent read form dimension: ok');
