// 首次启动选主题和书架布局：只在全新安装时问、最多出现两次、换过主题或登录后不再问；
// 两步选完才一起换上，只把原来没改过的设置重记成初始值，之后登录第一次同步仍用云端原有的主题。
// 运行：node --experimental-strip-types scripts/first-launch-theme-check.mjs
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const clean = (text) => text.replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
const DEFAULT = 'plain-default';

/** 一部手机：首选项留在 disk 里，start() 相当于冷启动一次（类静态变量全部重来）。 */
function phone({ neverUpdated = true, themeStored = false, ranBefore = false } = {}) {
  const disk = new Map();
  const device = { neverUpdated, themeStored, ranBefore, loggedIn: false, theme: DEFAULT };
  device.start = async () => {
    const context = vm.createContext({
      console,
      preferences: { getPreferences: async (_context, name) => {
        if (!disk.has(name)) disk.set(name, new Map());
        const saved = disk.get(name), values = new Map(saved);
        return { get: async (key, fallback) => values.get(key) ?? fallback,
          put: async (key, value) => { values.set(key, value); },
          flush: async () => { for (const [key, value] of values) saved.set(key, value); } };
      } },
      InstallState: { neverUpdated: () => device.neverUpdated },
      SyncPreferenceBaseline: { checked: async () => device.ranBefore },
      AccountSessionStore: { load: async () => {}, isLoggedIn: () => device.loggedIn },
      AppThemeSettingsStore: { KEY_THEME_ID: 'appThemeId', DEFAULT_THEME_ID: DEFAULT,
        hasStoredTheme: async () => device.themeStored },
      AppStorage: { get: () => device.theme }
    });
    vm.runInContext(stripTypeScriptTypes(clean(readEtsModule('utils/FirstLaunchThemeStore.ets'))) +
      '\nglobalThis.store = FirstLaunchThemeStore;', context);
    await context.store.load({});
    return context.store;
  };
  return device;
}

// 全新安装：第一次问；没选就退出，下次再问一次；第三次不再出现。
{
  const device = phone();
  for (const expected of [true, true, false, false]) {
    const store = await device.start();
    assert.equal(store.shouldAsk(), expected);
    if (expected) await store.noteShown({});
  }
}

// 选好以后不再问，哪怕选的就是默认的素笺。
{
  const device = phone();
  const store = await device.start();
  await store.noteShown({});
  await store.finish({});
  assert.equal(store.shouldAsk(), false);
  assert.equal((await device.start()).shouldAsk(), false);
}

// 第一次是从文件或卡片进来的，没显示过：安装时间那时才判断得准，之后更新过版本也照样问。
{
  const device = phone();
  await device.start();
  Object.assign(device, { neverUpdated: false, ranBefore: true, themeStored: true });
  assert.equal((await device.start()).shouldAsk(), true);
  // 中途自己换过主题，或者登录了账号，就不用问了。
  device.theme = 'morning-mist';
  assert.equal((await device.start()).shouldAsk(), false);
  Object.assign(device, { theme: DEFAULT, loggedIn: true });
  assert.equal((await device.start()).shouldAsk(), false);
  device.loggedIn = false;
  assert.equal((await device.start()).shouldAsk(), false, '登录过一次就算定下来了');
}

// 老用户升级、跑过旧版本、克隆来的数据都不问，之后也不会再变成要问。
for (const used of [{ neverUpdated: false }, { ranBefore: true }, { themeStored: true }]) {
  const device = phone(used);
  assert.equal((await device.start()).shouldAsk(), false);
  Object.assign(device, { neverUpdated: true, ranBefore: false, themeStored: false });
  assert.equal((await device.start()).shouldAsk(), false);
}

// 选主题前后的初始摘要。
{
  const source = readEtsModule('account/CloudSyncCoordinator.ets');
  const method = (head, next) => {
    const start = source.indexOf(head), end = source.indexOf(next, start);
    assert(start >= 0 && end > start, `找不到 ${head}`);
    return source.slice(start, end);
  };
  const code = stripTypeScriptTypes(`class CloudSyncCoordinator {
    private static baselineCapture: Promise<void> | null = null;
    static isPreferenceEntityType(type) { return true; }
    static async buildPreferenceEntities() { builds.count++; return Object.keys(local).map((entityType) =>
      ({ entityType, entityId: 'global', contentHash: local[entityType] })); }
    ${method('  static capturePreferenceBaseline(', '  /** 内容仍等于新装机初始值')}
    ${method('  private static async untouchedPreferenceKeys(', '  private static async localIsUntouched(')}
  }\nglobalThis.Coordinator = CloudSyncCoordinator;`);
  const run = async ({ local, loggedIn = false, baseline = null, change }) => {
    const saved = { hashes: baseline, builds: { count: 0 } };
    const account = { loggedIn };
    const context = vm.createContext({ local, builds: saved.builds, console, Set,
      InstallState: { neverUpdated: () => true },
      AccountSessionStore: { load: async () => {}, isLoggedIn: () => account.loggedIn },
      CloudSyncStateStore: { entityKey: (type, id) => `${type}:${id}` },
      SyncPreferenceBaseline: { checked: async () => saved.hashes !== null, load: async () => ({ ...saved.hashes }),
        save: async (_context, hashes) => { saved.hashes = { ...hashes }; } } });
    vm.runInContext(code, context);
    await Promise.all([context.Coordinator.capturePreferenceBaseline({}),
      context.Coordinator.keepPreferenceBaseline({}, async () => change(local, account))]);
    return saved;
  };
  const pick = (local) => { local.theme_settings = 'minimal'; };
  const key = 'theme_settings:global', search = 'search_preferences:global';

  const fresh = await run({ local: { theme_settings: 'plain', search_preferences: 's0' }, change: pick });
  assert.equal(fresh.hashes[key], 'minimal', '选的主题算作新装机的起点');
  assert.equal(fresh.hashes[search], 's0');
  assert.equal(fresh.builds.count, 3, '同时来的两次记录共用一次');

  const touched = await run({ local: { theme_settings: 'plain', search_preferences: 's1' },
    baseline: { [key]: 'plain', [search]: 's0' }, change: pick });
  assert.equal(touched.hashes[key], 'minimal');
  assert.equal(touched.hashes[search], 's0', '之前就改过的设置仍算改过');

  const member = await run({ local: { theme_settings: 'plain' }, loggedIn: true, change: pick });
  assert.equal(member.hashes[key], 'plain', '已登录时按普通改动处理');
  const joined = await run({ local: { theme_settings: 'plain' },
    change: (local, account) => { pick(local); account.loggedIn = true; } });
  assert.equal(joined.hashes[key], 'plain', '为了获取主题中途登录的，选的主题照常上传');
}

// 应用：书架只换布局、别的选项不动；布局没变就不写；主题已在主题库换好时不再动主题。
{
  const run = async (themeId, shelfLayout) => {
    const log = [];
    const stored = { layoutMode: 'companion', showTags: true };
    const quiet = (name, extra = {}) => new Proxy(extra, { get: (target, key) => target[key] ??
      (async () => { log.push(`${name}.${String(key)}`); return {}; }) });
    const context = vm.createContext({ console,
      AppStorage: { get: () => undefined },
      ThemeTrialManager: { isActive: () => true, stop: () => log.push('trial.stop') },
      CloudSyncCoordinator: { keepPreferenceBaseline: async (_context, change) => { log.push('baseline'); await change(); } },
      BookshelfDisplaySettingsStore: { load: async () => ({ ...stored }), applyToStorage: () => {},
        save: async (_context, settings) => { log.push('shelf.save'); Object.assign(stored, settings); } },
      BuiltinThemeRegistry: { findById: (id) => ({ id, readerLayout: {} }) },
      AppThemeSettingsStore: { load: async () => ({}), activateTheme: (id) => ({ themeId: id }), applyToStorage: () => {},
        save: async (_context, settings) => log.push(`theme.save:${settings.themeId}`) },
      FirstLaunchThemeStore: quiet('first'), ThemeRecentStore: quiet('recent'), RecentReadCardUpdater: quiet('card'),
      ReaderSettingsStore: quiet('reader', { activeProfileId: () => '', profileIdFor: () => '' }),
      ReaderFontBootstrap: quiet('font', { applyApplicationFont: () => {} }),
      ReaderThemeHelper: { APP_THEME_INDEX: 0 } });
    vm.runInContext(stripTypeScriptTypes(clean(readEtsModule('utils/FirstThemeApplier.ets'))) +
      '\nglobalThis.applier = FirstThemeApplier;', context);
    await context.applier.apply({}, {}, themeId, shelfLayout);
    return { log, stored };
  };
  const both = await run('minimal', 'bookcase');
  assert.deepEqual(both.stored, { layoutMode: 'bookcase', showTags: true });
  assert(both.log.includes('theme.save:minimal') && both.log.includes('first.finish') && both.log.includes('trial.stop'));
  assert(both.log.indexOf('baseline') < both.log.indexOf('shelf.save'), '布局也要算作新装机的起点');
  const same = await run('plain-default', 'companion');
  assert(!same.log.includes('shelf.save') && same.log.includes('theme.save:plain-default'));
  const themed = await run('', 'tile');
  assert.deepEqual(themed.log, ['baseline', 'shelf.save']);
  assert.equal(themed.stored.layoutMode, 'tile');
}

// 接线：只有从桌面图标打开才问，先记次数再显示；主题页从选择页进来时应用完回来接着选书架布局。
{
  const ability = readEtsModule('entryability/EntryAbility.ets');
  assert.match(ability, /markPlainLaunch\(\);\s*this\.plainLaunch = true;/);
  assert.match(ability, /return this\.plainLaunch && FirstLaunchThemeStore\.shouldAsk\(\)/);
  assert(ability.indexOf('FirstLaunchThemeStore.noteShown(') < ability.indexOf("'pages/ThemeWelcome'"));
  assert.match(readEtsModule('pages/ThemeSettings.ets'),
    /if \(applied\) [^\n]*\.back\(\{ url: 'pages\/ThemeWelcome', params: \{ themed: true \} \}\)/);
  const welcome = readEtsModule('pages/ThemeWelcome.ets');
  assert.match(welcome, /segment: 'store', fromWelcome: true/);
  assert.match(welcome, /this\.appliedTheme \? '' : this\.selectedId,\s*this\.shelfLayout\)/);
  // 可选的布局和书架认识的一致，一个不漏。
  const step = readEtsModule('components/theme/WelcomeShelfStep.ets');
  const offered = [...step.matchAll(/new ShelfLayoutOption\('(\w+)'/g)].map((match) => match[1]).sort();
  const store = readEtsModule('utils/BookshelfDisplaySettingsStore.ets');
  const normalize = store.slice(store.indexOf('static normalizeLayoutMode('));
  const known = [...new Set([...normalize.slice(0, normalize.indexOf('\n  }')).matchAll(/'(\w+)'/g)].map((match) => match[1]))].sort();
  assert.deepEqual(offered, known);
}

console.log('first-launch-theme-check: ok');
