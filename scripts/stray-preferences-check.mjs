// 音量增益、书源形态这两份设置要存在页面上下文的目录，备份才收得到；早先存进应用级目录的要搬过来。
// 运行：node --experimental-strip-types scripts/stray-preferences-check.mjs
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const clean = (text) => text.replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
const app = { preferencesDir: '/base/preferences' };
const page = { preferencesDir: '/base/haps/entry/preferences', getApplicationContext: () => app };
const GAIN = 'playback_loudness_gain', FORMS = 'search_source_forms';

/** 一部手机：首选项按目录存，start() 相当于冷启动一次。 */
function phone() {
  const disk = new Map(), device = { failFlush: false };
  const at = (context, name) => `${context.preferencesDir}/${name}`;
  device.put = (context, name, values) => disk.set(at(context, name), new Map(Object.entries(values)));
  device.read = (context, name) => disk.has(at(context, name)) ? Object.fromEntries(disk.get(at(context, name))) : null;
  const preferences = {
    getPreferences: async (context, name) => {
      const values = new Map(disk.get(at(context, name)) || []);
      return { getAll: async () => Object.fromEntries(values), has: async (key) => values.has(key),
        get: async (key, fallback) => values.get(key) ?? fallback, put: async (key, value) => { values.set(key, value); },
        flush: async () => { if (device.failFlush) throw new Error('disk full'); disk.set(at(context, name), values); } };
    },
    deletePreferences: async (context, name) => { disk.delete(at(context, name)); }
  };
  device.start = () => {
    const storage = new Map();
    const context = vm.createContext({ preferences, console: { warn() {} }, setTimeout, clearTimeout, deviceInfo: { sdkApiVersion: 26 },
      AppStorage: { get: (key) => storage.get(key), setOrCreate: (key, value) => storage.set(key, value) },
      appDb: { getBookSourceAddedTimes: async () => new Map() } });
    vm.runInContext(stripTypeScriptTypes(['utils/StrayPreferences.ts', 'utils/PlaybackLoudnessGain.ets',
      'core/book/SourceFormJudge.ts', 'core/book/SourceFormProfile.ts'].map((file) => clean(readEtsModule(file))).join('\n')) +
      '\nglobalThis.api = { PlaybackLoudnessGain, SourceFormProfile };', context);
    return { ...context.api, storage };
  };
  return device;
}
const settle = () => new Promise((resolve) => setTimeout(resolve, 20));

// 旧位置的增益搬过来照用，之后改的值也存在页面这边。
{
  const device = phone();
  device.put(app, GAIN, { ttsLoudnessGain: 9, audioLoudnessGain: 3 });
  const first = device.start();
  await first.PlaybackLoudnessGain.load(page);
  assert.equal(first.storage.get('ttsLoudnessGain'), 9);
  assert.deepEqual(device.read(page, GAIN), { ttsLoudnessGain: 9, audioLoudnessGain: 3 });
  assert.equal(device.read(app, GAIN), null);
  first.PlaybackLoudnessGain.set('tts', 12);
  await settle();
  assert.equal(device.read(page, GAIN).ttsLoudnessGain, 12);
  const again = device.start();
  await again.PlaybackLoudnessGain.load(page);
  assert.equal(again.storage.get('ttsLoudnessGain'), 12);
}

// 书源形态：旧位置的计数和“照搜”名单搬过来。
{
  const device = phone();
  device.put(app, FORMS, { tally: JSON.stringify([['https://a', 5, 0, 1, 0]]), alwaysSearch: '["https://b"]' });
  const { SourceFormProfile } = device.start();
  SourceFormProfile.bindContext(page);
  await SourceFormProfile.load();
  assert.equal(SourceFormProfile.isAlways('https://b'), true);
  SourceFormProfile.setAlways('https://c', true);
  await settle();
  assert.deepEqual(JSON.parse(device.read(page, FORMS).alwaysSearch), ['https://b', 'https://c']);
  assert.deepEqual(JSON.parse(device.read(page, FORMS).tally), [['https://a', 5, 0, 1, 0]]);
  assert.equal(device.read(app, FORMS), null);
}

// 页面这边已有的（例如刚从备份恢复）不被旧的盖掉；没写成时旧的留着，下次再搬。
{
  const device = phone();
  device.put(app, GAIN, { ttsLoudnessGain: 9, audioLoudnessGain: 3 });
  device.put(page, GAIN, { ttsLoudnessGain: 6 });
  device.failFlush = true;
  await device.start().PlaybackLoudnessGain.load(page);
  assert.deepEqual(device.read(app, GAIN), { ttsLoudnessGain: 9, audioLoudnessGain: 3 });
  device.failFlush = false;
  await device.start().PlaybackLoudnessGain.load(page);
  assert.deepEqual(device.read(page, GAIN), { ttsLoudnessGain: 6, audioLoudnessGain: 3 });
}

// 启动时交给它们的是 UIAbility 的上下文。
{
  const ability = readEtsModule('entryability/EntryAbility.ets');
  assert.match(ability, /PlaybackLoudnessGain\.load\(this\.context\)/);
  assert.match(ability, /SourceFormProfile\.bindContext\(this\.context\)/);
}

console.log('stray preferences check passed');
