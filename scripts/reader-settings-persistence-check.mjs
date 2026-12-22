import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { projectRoot } from './lib/ets-module-staging.mjs';

const read = file => fs.readFileSync(`${projectRoot}/entry/src/main/ets/${file}`, 'utf8');
const compile = text => stripTypeScriptTypes(text.replace(/^import .*;\r?\n/gm, '')
  .replace(/^export /gm, ''), { mode: 'strip' });

function harness() {
  const values = new Map([['appThemeId', 'classic-blue']]);
  const disk = new Map();
  let syncMarks = 0;
  let layoutMarks = 0;
  let nextGate;
  const store = {
    get: async (key, fallback) => disk.has(key) ? disk.get(key) : fallback,
    put: async (key, value) => { disk.set(key, value); },
    flush: async () => {}
  };
  const context = vm.createContext({
    console,
    AppStorage: { get: key => values.get(key), setOrCreate: (key, value) => values.set(key, value) },
    preferences: { getPreferences: async () => {
      const gate = nextGate;
      nextGate = undefined;
      if (gate) await gate;
      return store;
    } },
    CloudSyncChangeTracker: { markPreferenceChanged() { syncMarks++; }, markReaderLayoutChanged() { layoutMarks++; } },
    ReaderThemeHelper: {
      LIGHT_CUSTOM_BACKGROUND_COLOR: '#FFFFFF', LIGHT_CUSTOM_TEXT_COLOR: '#333333',
      DARK_CUSTOM_BACKGROUND_COLOR: '#121212', DARK_CUSTOM_TEXT_COLOR: '#CCCCCC',
      APP_THEME_INDEX: 0, normalizeIndex: value => value || 0
    },
  });
  vm.runInContext(compile(read('utils/HexColor.ts')) + '\n' +
    compile(read('theme/share/ThemePackageFormat.ts')) + '\n' +
    compile(read('core/reader/ReaderCommentBubbleSize.ts')) + '\n' +
    compile(read('core/reader/ReaderFontWeight.ts')) + '\n' +
    compile(read('core/reader/ReaderParagraphIndent.ts')) + '\n' +
    compile(read('core/reader/ReaderInfoBarModel.ts')) + '\n' +
    compile(read('core/reader/ReaderQuickJumpModel.ts')) + '\n' +
    compile(read('core/reader/ReaderNightImage.ts')) + '\n' +
    compile(read('core/reader/ReaderMenuSlot.ts')) + '\n' +
    compile(read('core/reader/ReaderPageTurnAnimation.ts')) + '\n' +
    compile(read('core/reader/ReaderTitleSplit.ts')) + '\n' +
    compile(read('core/reader/ReaderDialogueMatcher.ts')) + '\n' +
    compile(read('core/reader/ReaderRegexRuleHits.ts')) + '\n' +
    compile(read('model/reader/ReaderRegexFontRule.ets')) + '\n' +
    compile(read('model/reader/ReaderTitleStyle.ets')) + '\n' +
    compile(read('utils/ReaderSettingsStore.ets')) +
    '\n' + compile(read('account/ReaderPreferencesSync.ets')) +
    '\nglobalThis.api = { ReaderSettingsStore, ReaderSettings, ReaderInfoBarConfig, ReaderPreferencesSync };', context);
  const coordinator = read('account/CloudSyncCoordinator.ets');
  const remoteStart = coordinator.indexOf('      const remote = JSON.parse(raw) as ReaderPreferencesSyncPayload;');
  const remoteEnd = coordinator.indexOf("    } else if (entityType === 'replace_rule')", remoteStart);
  assert(remoteStart > 0 && remoteEnd > remoteStart);
  vm.runInContext(compile(`async function receive(raw: string): Promise<boolean> {
    const context = {};
    const entityState = { localKey: '' };
    const CloudSyncCoordinator = { readerSettingsBackfillPending: false };
    ${coordinator.slice(remoteStart, remoteEnd)}
    return CloudSyncCoordinator.readerSettingsBackfillPending;
  }
  globalThis.receiveReaderPreferences = receive;`), context);
  const { ReaderSettingsStore: settings, ReaderSettings, ReaderInfoBarConfig: Config } = context.api;
  settings.applyToStorage(new ReaderSettings());
  return { settings, Config, values, disk, context, sync: context.api.ReaderPreferencesSync,
    receive: context.receiveReaderPreferences,
    get syncMarks() { return syncMarks; },
    get layoutMarks() { return layoutMarks; },
    pauseNextAccess() {
      let release;
      nextGate = new Promise(resolve => { release = resolve; });
      return release;
    }
  };
}

// Execute the real panel event callbacks without ArkUI watchers or a panel-close event.
function openChromePanel(h) {
  const source = read('components/reader/ReaderLayoutSettings.ets');
  const page = read('pages/ReadBook.ets');
  function balanced(text, start, open, close) {
    let depth = 0;
    for (let i = start; i < text.length; i++) {
      if (text[i] === open) depth++;
      if (text[i] === close && --depth === 0) return text.slice(start, i + 1);
    }
    throw new Error('Unbalanced source snippet');
  }
  function method(text, name) {
    const start = text.indexOf(`  ${name}(`);
    assert(start >= 0, name);
    const body = text.indexOf('{', start);
    return text.slice(start, body) + balanced(text, body, '{', '}');
  }
  const calls = [...source.matchAll(/this\.switchItem\(/g)].map(match => {
    const start = match.index + 'this.switchItem'.length;
    return `this.switchItem${balanced(source, start, '(', ')')};`;
  });
  assert.equal(calls.length, 5);
  h.context.getContext = () => ({});
  vm.runInContext(compile(`{
    const page = { ${method(page, 'saveReaderChromeSettings')} };
    class ReaderHeaderFooterEditor {
      ${source.match(/  private static readonly STEPPER_.*;/g).join('\n')}
      readerHeaderEnabled = AppStorage.get('readerHeaderEnabled');
      readerFooterEnabled = AppStorage.get('readerFooterEnabled');
      readerInfoBarConfig = AppStorage.get('readerInfoBarConfig');
      modeDark = AppStorage.get('appDarkMode') === true;
      options = new Map();
      onChanged = (header, footer, raw) => page.saveReaderChromeSettings(header, footer, raw);
      switchItem(options) { this.options.set(options.title, options); }
      ${method(source, 'private config').replace('private ', '')}
      ${method(source, 'private commit').replace('private ', '')}
      ${method(source, 'private notifyChanged').replace('private ', '')}
      ${method(source, 'private setInfoColor').replace('private ', '')}
      ${['stepperValue', 'isOffsetStepper', 'isShrinkStepper', 'isHeaderInset', 'isLeftInset', 'isOpacityStepper', 'stepperMin',
        'stepperMax', 'stepperText', 'stepBy', 'canStep'].map(name =>
        method(source, `private ${name}`).replace('private ', '')).join('\n')}
      buildOptions() { ${calls.join('\n')} }
    }
    globalThis.panel = new ReaderHeaderFooterEditor();
    globalThis.panel.buildOptions();
  }`), h.context);
  return h.context.panel;
}

const tests = {
  async 'AI processing indicator defaults on, persists globally and survives old theme profiles'() {
    const h = harness();
    const key = 'readerAiProcessingIndicatorEnabled';
    assert.equal((await h.settings.load({})).aiProcessingIndicatorEnabled, true);
    assert.equal(h.values.get(key), true);
    await h.settings.saveAiProcessingIndicatorEnabled({}, false);
    assert.equal(h.values.get(key), false, 'the reader sees changes immediately');
    assert.equal(h.disk.get(key), false);
    assert.equal((await h.settings.reload({})).aiProcessingIndicatorEnabled, false);

    h.disk.set('readerThemeProfileV1_other-theme', JSON.stringify({ fontSize: 24 }));
    h.values.set('appThemeId', 'other-theme');
    const switched = await h.settings.switchThemeProfile({}, 'classic-blue', 'other-theme');
    assert.equal(switched.aiProcessingIndicatorEnabled, false);
    assert.equal((await h.settings.reload({})).aiProcessingIndicatorEnabled, false);
    assert.equal((await h.settings.loadProfile({}, 'classic-blue')).aiProcessingIndicatorEnabled, false);
    await h.settings.saveAll({}, switched);
    assert.equal((await h.settings.reload({})).aiProcessingIndicatorEnabled, false);

    const legacy = { ...switched };
    delete legacy.aiProcessingIndicatorEnabled;
    h.settings.applyToStorage(legacy);
    assert.equal(h.values.get(key), false, 'old settings snapshots preserve the current preference');
    await h.settings.saveAll({}, legacy);
    assert.equal((await h.settings.reload({})).aiProcessingIndicatorEnabled, false,
      'restoring an older settings backup does not reset the indicator preference');
    await h.settings.saveAiProcessingIndicatorEnabled({}, true);
    assert.equal((await h.settings.reload({})).aiProcessingIndicatorEnabled, true);
    h.values.set('appThemeId', 'classic-blue');
    assert.equal((await h.settings.switchThemeProfile({}, 'other-theme', 'classic-blue'))
      .aiProcessingIndicatorEnabled, true, 'a theme with the old disabled snapshot cannot turn it off again');
  },
  async 'title split and emphasis persist, remain theme-scoped and ignore remote device-layout fields'() {
    const h = harness();
    const style = await h.settings.load({});
    assert.equal(style.titleStyleRaw, '');
    style.titleStyleRaw = JSON.stringify({ mode: 'marker', marker: '：', secondaryScale: 1.5, lineGap: 16,
      alignment: 'right', marginTop: 24, marginBottom: 36, singlePage: true,
      emphasis: { emphasisMode: 'custom', customBubbleEnabled: true, bubbleStyleId: 'capsule',
        customBubbleColor: '#80123456' } });
    await h.settings.saveReaderFontStyleSettings({}, style);
    assert.equal(h.values.get('readerTitleStyleRaw'), h.disk.get('readerTitleStyleRaw'));
    const loaded = await h.settings.reload({});
    assert.equal(JSON.parse(loaded.titleStyleRaw).lineGap, 16);
    assert.equal(JSON.parse(loaded.titleStyleRaw).alignment, 'right');
    assert.equal(JSON.parse(loaded.titleStyleRaw).marginTop, 24);
    assert.equal(JSON.parse(loaded.titleStyleRaw).marginBottom, 36);
    assert.equal(JSON.parse(loaded.titleStyleRaw).singlePage, true);
    assert.equal(JSON.parse(loaded.titleStyleRaw).emphasis.customBubbleColor, '#80123456');
    const original = loaded.titleStyleRaw;
    const late = { ...loaded, titleStyleRaw: '' };
    await h.settings.saveLayoutSettings({}, 25, 14, 8);
    await h.settings.saveReaderFontRuleSettings({}, late);
    assert.equal((await h.settings.reload({})).titleStyleRaw, original);
    const cloud = h.sync.merge(loaded, { titleStyleRaw: '' });
    assert.equal(cloud.titleStyleRaw, original);
    assert.equal('titleStyleRaw' in h.sync.toPayload(loaded), false);
    h.disk.set('readerThemeProfileV1_legacy', JSON.stringify({fontSize:23}));
    h.values.set('appThemeId', 'legacy');
    assert.equal((await h.settings.switchThemeProfile({}, 'classic-blue', 'legacy')).titleStyleRaw, '');
    h.values.set('appThemeId', 'classic-blue');
    assert.equal((await h.settings.switchThemeProfile({}, 'legacy', 'classic-blue')).titleStyleRaw, original);
  },
  async 'quick jump mode persists, survives theme changes, restores and validates legacy values'() {
    const h = harness();
    assert.equal((await h.settings.load({})).quickJumpMode, 'chapter');
    await h.settings.saveLayoutElementSettings({}, true, false, true, 'percent');
    assert.equal(h.values.get('readerQuickJumpMode'), 'percent');
    assert.equal((await h.settings.reload({})).quickJumpMode, 'percent');
    assert.equal((await h.settings.reload({})).useChapterQuickJump, false);
    const changed = await h.settings.switchThemeProfile({}, 'classic-blue', 'test-dark');
    assert.equal(changed.quickJumpMode, 'percent');
    await h.settings.saveLayoutElementSettings({}, false, true);
    assert.equal((await h.settings.reload({})).quickJumpMode, 'percent', 'old callers preserve mode');
    const saved = await h.settings.load({});
    await h.settings.saveAll({}, saved);
    assert.equal(h.disk.get('readerQuickJumpMode'), 'percent');
    saved.quickJumpMode = 'invalid';
    await h.settings.saveAll({}, saved);
    assert.equal((await h.settings.reload({})).quickJumpMode, 'chapter');
    delete saved.quickJumpMode;
    h.settings.applyToStorage(saved);
    assert.equal(h.values.get('readerQuickJumpMode'), 'chapter');
  },
  async 'brightness shortcut persists independently and older layout callers preserve it'() {
    const h = harness();
    assert.equal((await h.settings.load({})).useBrightnessQuickAction, true);
    await h.settings.saveLayoutElementSettings({}, true, true, true, 'chapter', false);
    assert.equal(h.values.get('readerUseBrightnessQuickAction'), false);
    assert.equal((await h.settings.reload({})).useBrightnessQuickAction, false);
    await h.settings.saveLayoutElementSettings({}, false, false, false, 'percent');
    assert.equal((await h.settings.reload({})).useBrightnessQuickAction, false);
    const saved = await h.settings.load({});
    await h.settings.saveAll({}, saved);
    assert.equal((await h.settings.reload({})).useBrightnessQuickAction, false);
    saved.useBrightnessQuickAction = true;
    await h.settings.saveAll({}, saved);
    assert.equal((await h.settings.reload({})).useBrightnessQuickAction, true);
    delete saved.useBrightnessQuickAction;
    h.settings.applyToStorage(saved);
    assert.equal(h.values.get('readerUseBrightnessQuickAction'), true);
  },
  async 'menu fourth slot defaults to day/night, persists and rejects unknown actions'() {
    const h = harness();
    assert.equal((await h.settings.load({})).menuSlotAction, 'daynight');
    await h.settings.saveMenuSlotAction({}, 'tts');
    assert.equal(h.values.get('readerMenuSlotAction'), 'tts');
    assert.equal((await h.settings.reload({})).menuSlotAction, 'tts');
    await h.settings.saveLayoutElementSettings({}, false, true);
    assert.equal((await h.settings.reload({})).menuSlotAction, 'tts', 'other saves keep the slot');
    const saved = await h.settings.load({});
    saved.menuSlotAction = 'no-such-action';
    await h.settings.saveAll({}, saved);
    assert.equal((await h.settings.reload({})).menuSlotAction, 'daynight');
    delete saved.menuSlotAction;
    h.values.set('readerMenuSlotAction', 'bookmark');
    h.settings.applyToStorage(saved);
    assert.equal(h.values.get('readerMenuSlotAction'), 'bookmark');
  },
  async 'long press selection defaults on and persists through reload, saveAll and legacy profiles'() {
    const h = harness();
    assert.equal((await h.settings.load({})).longPressSelectText, true);
    await h.settings.saveReadingInteractionSettings({}, -1, false, false);
    assert.equal(h.values.get('readerLongPressSelectText'), false);
    assert.equal((await h.settings.reload({})).longPressSelectText, false);
    // Other interaction and typography callers omit the new argument.
    await h.settings.saveReadingInteractionSettings({}, 5, true);
    assert.equal((await h.settings.reload({})).longPressSelectText, false);
    const saved = await h.settings.load({});
    await h.settings.saveAll({}, saved);
    assert.equal((await h.settings.reload({})).longPressSelectText, false);
    h.values.set('appDarkMode', true);
    assert.equal((await h.settings.reload({})).longPressSelectText, false);
    // Reading settings are shared by every theme: a legacy profile without the field does not reset it.
    h.disk.set('readerThemeProfileV1_legacy', JSON.stringify({ fontSize: 23 }));
    h.values.set('appThemeId', 'legacy');
    assert.equal((await h.settings.switchThemeProfile({}, 'classic-blue', 'legacy')).longPressSelectText, false);
    h.values.set('appThemeId', 'classic-blue');
    assert.equal((await h.settings.switchThemeProfile({}, 'legacy', 'classic-blue')).longPressSelectText, false);
    await h.settings.saveReadingInteractionSettings({}, -1, false, true);
    assert.equal((await h.settings.reload({})).longPressSelectText, true);
  },
  async 'paragraph bubble size defaults, clamps, persists and remains local across theme switches'() {
    const h = harness();
    assert.equal((await h.settings.reload({})).commentBubbleSize, 80);
    for (const [value, expected] of [[10, 10], [80, 80], [100, 100], [200, 200], [0, 10], [999, 200], [NaN, 80]]) {
      await h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 450, 2, value);
      assert.equal(h.values.get('readerCommentBubbleSize'), expected);
      assert.equal(h.disk.get('readerCommentBubbleSize'), expected);
      assert.equal((await h.settings.reload({})).commentBubbleSize, expected);
      assert.equal((await h.settings.load({})).fontWeight, 450);
    }
    const style = await h.settings.load({});
    style.commentBubbleSize = 175;
    await h.settings.saveAll({}, style);
    await h.settings.saveLayoutSettings({}, 22, 14, 2);
    assert.equal((await h.settings.reload({})).commentBubbleSize, 175);
    assert.equal('commentBubbleSize' in h.sync.toPayload(style), false);
    assert.equal(h.sync.merge(style, { commentBubbleSize: 10 }).commentBubbleSize, 175);
    h.disk.set('readerThemeProfileV1_legacy', JSON.stringify({ fontSize: 20 }));
    h.values.set('appThemeId', 'legacy');
    assert.equal((await h.settings.switchThemeProfile({}, 'classic-blue', 'legacy')).commentBubbleSize, 80);
    h.values.set('appThemeId', 'classic-blue');
    assert.equal((await h.settings.switchThemeProfile({}, 'legacy', 'classic-blue')).commentBubbleSize, 175);
  },
  async 'header and footer colors persist per light/dark mode and can return to theme defaults'() {
    const h = harness();
    let panel = openChromePanel(h);
    panel.setInfoColor(true, '#ff0011');
    let loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.textColor(true, false, '#CCCCCC'), '#FF0011');
    assert.equal(loaded.textColor(false, false, '#CCCCCC'), '#CCCCCC');
    assert.equal(loaded.textColor(true, true, '#444444'), '#444444', 'a light-mode color leaves dark mode on the theme');
    panel.setInfoColor(false, '#1122aa');
    loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.textColor(true, false, '#CCCCCC'), '#FF0011');
    assert.equal(loaded.textColor(false, false, '#CCCCCC'), '#1122AA');
    h.values.set('appDarkMode', true);
    panel = openChromePanel(h);
    assert.equal(panel.config().customColor(true, true), '');
    panel.setInfoColor(true, '#00ff00');
    loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.textColor(true, true, '#444444'), '#00FF00');
    assert.equal(loaded.textColor(true, false, '#CCCCCC'), '#FF0011', 'dark-mode edits keep the light color');
    panel.setInfoColor(true, '');
    loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.textColor(true, true, '#444444'), '#444444');
    assert.equal(loaded.textColor(true, false, '#CCCCCC'), '#FF0011');
    h.values.set('appDarkMode', false);
    panel = openChromePanel(h);
    panel.setInfoColor(true, '');
    panel.setInfoColor(false, '');
    loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.textColor(true, false, '#CCCCCC'), '#CCCCCC');
    assert.equal(loaded.textColor(false, false, '#808080'), '#808080');
  },
  async 'header and footer side insets step independently through zero and persist after reload'() {
    const h = harness();
    let panel = openChromePanel(h);
    const header = panel.constructor.STEPPER_HEADER_INSET_LEFT;
    const footer = panel.constructor.STEPPER_FOOTER_INSET_RIGHT;
    for (const field of [header, footer]) {
      assert.equal(panel.stepperValue(field), 0);
      assert.equal(panel.canStep(field, -1), true);
      assert.equal(panel.canStep(field, 1), true);
    }
    panel.stepBy(header, -1);
    panel.stepBy(footer, 1);
    let loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.headerInsetLeft, -1);
    assert.equal(loaded.footerInsetRight, 1);
    assert.equal(loaded.headerInsetRight, 0);
    assert.equal(loaded.footerInsetLeft, 0);
    panel = openChromePanel(h);
    assert.equal(panel.stepperText(header), '-1');
    assert.equal(panel.stepperText(footer), '1');
    panel.stepBy(header, 1);
    panel.stepBy(header, 1);
    loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.headerInsetLeft, 1);
    assert.equal(loaded.footerInsetRight, 1);
    assert.equal(loaded.headerInsetRight, 0);
    assert.equal(loaded.footerInsetLeft, 0);
    const extreme = new h.Config();
    extreme.headerInsetLeft = -350;
    extreme.footerInsetRight = 350;
    panel.commit(extreme);
    assert.equal(panel.canStep(header, -1), false);
    assert.equal(panel.canStep(footer, 1), false);
    panel.stepBy(header, -1);
    panel.stepBy(footer, 1);
    loaded = h.Config.parse((await h.settings.reload({})).readerInfoBarConfig);
    assert.equal(loaded.headerInsetLeft, -350);
    assert.equal(loaded.footerInsetRight, 350);
  },
  async 'legacy keep-indent switch is ignored when restoring preferences'() {
    for (const keep of [false, true]) {
      const h = harness();
      h.disk.set('readerKeepParagraphIndent', keep);
      h.disk.set('readerThemeProfileV1_classic-blue', JSON.stringify({
        paragraphIndent: 3, keepParagraphIndent: keep
      }));
      const restored = await h.settings.reload({});
      assert.equal(restored.paragraphIndent, 3);
      assert.equal(Object.hasOwn(restored, 'keepParagraphIndent'), false);
      assert.equal(h.values.has('readerKeepParagraphIndent'), false);
    }
  },
  async 'paragraph indent defaults to two and preserves all five choices across reloads'() {
    const h = harness();
    assert.equal((await h.settings.load({})).paragraphIndent, 2);
    for (let chars = 0; chars <= 4; chars++) {
      await h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 400, chars);
      assert.equal(h.values.get('readerParagraphIndent'), chars);
      assert.equal(h.disk.get('readerParagraphIndent'), chars);
      assert.equal((await h.settings.reload({})).paragraphIndent, chars);
      // Existing callers that save other typography fields must preserve the indent.
      await h.settings.saveLayoutSettings({}, 24, 14, 3);
      assert.equal((await h.settings.reload({})).paragraphIndent, chars);
    }
  },
  async 'paragraph indent survives saveAll and legacy theme profiles default to two'() {
    const h = harness();
    const initial = await h.settings.load({});
    initial.paragraphIndent = 0;
    await h.settings.saveAll({}, initial);
    assert.equal((await h.settings.reload({})).paragraphIndent, 0);
    h.disk.set('readerThemeProfileV1_legacy', JSON.stringify({ fontSize: 23 }));
    h.values.set('appThemeId', 'legacy');
    assert.equal((await h.settings.switchThemeProfile({}, 'classic-blue', 'legacy')).paragraphIndent, 2);
    h.values.set('appThemeId', 'classic-blue');
    assert.equal((await h.settings.switchThemeProfile({}, 'legacy', 'classic-blue')).paragraphIndent, 0);
  },
  async 'font weight defaults survive legacy settings and profiles'() {
    const h = harness();
    assert.equal((await h.settings.reload({})).fontWeight, 400);
    const legacy = { ...await h.settings.load({}) };
    delete legacy.fontWeight;
    h.disk.set('readerThemeProfileV1_classic-blue', JSON.stringify(legacy));
    assert.equal((await h.settings.reload({})).fontWeight, 400);
    h.disk.delete('readerThemeProfileV1_classic-blue');
    h.disk.set('readerFontWeight', '650');
    assert.equal((await h.settings.reload({})).fontWeight, 650);
    h.disk.delete('readerThemeProfileV1_classic-blue');
    h.disk.set('readerFontWeight', 'invalid');
    assert.equal((await h.settings.reload({})).fontWeight, 400);
  },
  async 'font weight normalizes, persists and survives omitted arguments and font changes'() {
    const h = harness();
    await h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 650);
    assert.equal(h.values.get('readerFontWeight'), 650);
    assert.equal(h.disk.get('readerFontWeight'), 650);
    assert.equal((await h.settings.reload({})).fontWeight, 650);
    // Older callers, including applying a theme's layout, must preserve the selected weight.
    await h.settings.saveLayoutSettings({}, 24, 14, 2);
    const style = await h.settings.load({});
    style.bodyFontFamily = 'custom-face';
    await h.settings.saveReaderFontStyleSettings({}, style);
    assert.equal((await h.settings.reload({})).fontWeight, 650);
    assert.equal(h.syncMarks, 0);
    assert.equal('fontWeight' in h.sync.toPayload(style), false);
    assert.equal(h.sync.merge(style, { fontWeight: 100 }).fontWeight, 650);
    style.fontWeight = 300;
    await h.settings.saveAll({}, style);
    assert.equal((await h.settings.reload({})).fontWeight, 300);
  },
  async 'font page and typography share body weight while title persists independently'() {
    const h = harness();
    const style = await h.settings.load({});
    assert.equal(style.titleFontWeight, 600);
    style.fontWeight = 750;
    style.titleFontWeight = 350;
    await h.settings.saveReaderFontStyleSettings({}, style);
    assert.equal(h.values.get('readerFontWeight'), 750);
    assert.equal(h.values.get('readerTitleFontWeight'), 350);
    assert.equal(h.disk.get('readerTitleFontWeight'), 350);
    await h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 500);
    let loaded = await h.settings.reload({});
    assert.equal(loaded.fontWeight, 500);
    assert.equal(loaded.titleFontWeight, 350);
    const remote = h.sync.merge(loaded, { titleFontWeight: 900, fontWeight: 900 });
    assert.equal(remote.titleFontWeight, 350);
    assert.equal(remote.fontWeight, 500);
    h.disk.set('readerThemeProfileV1_legacy', JSON.stringify({fontSize: 23}));
    h.values.set('appThemeId', 'legacy');
    assert.equal((await h.settings.switchThemeProfile({}, 'classic-blue', 'legacy')).titleFontWeight, 600);
    h.values.set('appThemeId', 'classic-blue');
    loaded = await h.settings.switchThemeProfile({}, 'legacy', 'classic-blue');
    assert.equal(loaded.titleFontWeight, 350);
    assert.equal(loaded.fontWeight, 500);
  },
  async 'rapid font weight edits retain the latest value across theme switches'() {
    const h = harness();
    const release = h.pauseNextAccess();
    const first = h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 500);
    const last = h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 800);
    await new Promise(resolve => setImmediate(resolve));
    const reload = h.settings.reload({});
    release();
    await Promise.all([first, last]);
    assert.equal((await reload).fontWeight, 800);
    h.values.set('appThemeId', 'other-theme');
    await h.settings.switchThemeProfile({}, 'classic-blue', 'other-theme');
    await h.settings.saveLayoutSettings({}, 20, 12, 0, 18, 18, 18, 18, 0, 'justify', 200);
    h.values.set('appThemeId', 'classic-blue');
    assert.equal((await h.settings.switchThemeProfile({}, 'other-theme', 'classic-blue')).fontWeight, 800);
    h.values.set('appThemeId', 'other-theme');
    assert.equal((await h.settings.switchThemeProfile({}, 'classic-blue', 'other-theme')).fontWeight, 200);
    h.values.set('appDarkMode', true);
    assert.equal((await h.settings.reload({})).fontWeight, 200);
  },
  async 'open panel switches persist immediately across day/night rebuilds'() {
    const h = harness();
    const switches = [['显示页眉', true], ['页眉分隔线', true],
      ['页脚分隔线', true], ['边距跟随正文', false], ['显示页脚', false]];
    for (const [name, value] of switches) {
      const panel = openChromePanel(h);
      panel.options.get(name).onChange(value);
      h.values.set('appDarkMode', !h.values.get('appDarkMode'));
      // A color-mode refresh rebuilds the controls while the panel remains open.
      const rebuilt = openChromePanel(h);
      assert.equal(rebuilt.options.get(name).checked, value, name);
      const loaded = await h.settings.reload({});
      assert.equal(loaded.readerHeaderEnabled, h.values.get('readerHeaderEnabled'));
      assert.equal(loaded.readerFooterEnabled, h.values.get('readerFooterEnabled'));
      assert.equal(loaded.readerInfoBarConfig, h.values.get('readerInfoBarConfig'));
    }
    const loaded = await h.settings.reload({});
    assert.equal(loaded.readerHeaderEnabled, true);
    assert.equal(loaded.readerFooterEnabled, false);
    const config = h.Config.parse(loaded.readerInfoBarConfig);
    assert.equal(config.headerDivider, true);
    assert.equal(config.footerDivider, true);
    assert.equal(config.followMargin, false);
    assert.equal(h.syncMarks, 0);
  },
  async 'all themes use the reading-preference sync scope'() {
    const coordinator = read('account/CloudSyncCoordinator.ets');
    stripTypeScriptTypes(coordinator, { mode: 'strip' });
    const start = coordinator.indexOf('  private static scopeAllows(');
    const end = coordinator.indexOf('  private static validateResponse(', start);
    const method = coordinator.slice(start, end).replace('private static scopeAllows', 'function scopeAllows');
    const allows = vm.runInNewContext(compile(method) + '\nscopeAllows;');
    const settings = { readingPreferencesEnabled: true, applicationPreferencesEnabled: false };
    for (const type of ['reader_settings', 'replace_rule', 'theme_settings', 'custom_theme_schemes']) {
      assert.equal(allows(settings, type), true, type);
      assert.equal(allows({ ...settings, readingPreferencesEnabled: false,
        applicationPreferencesEnabled: true }, type), false, type);
    }
  },
  async 'legacy cloud receive ignores device settings and keeps rules/themes'() {
    const h = harness();
    await h.settings.saveLayoutSettings({}, 29, 18, 6, 22, 24, 26, 28);
    const config = new h.Config();
    config.footerOffset = 9;
    await h.settings.saveReaderChromeSettings({}, true, true, config.serialize());
    const before = await h.settings.load({});
    const remote = { ...before, fontSize: 14, titleFontSize: 14, marginLeft: 0,
      readerHeaderEnabled: false, readerInfoBarConfig: '', volumeTurnPage: true,
      fontFamily: 'remote-font', fontFilePath: '/remote/font.ttf',
      regexFontEnabled: true, regexFontPattern: 'dialogue', regexFontSize: 24,
      lightCustomThemeBackgroundColor: '#112233' };
    assert.equal(await h.receive(JSON.stringify(remote)), true);
    const after = await h.settings.reload({});
    const allowed = Object.keys(h.sync.toPayload(before));
    for (const key of Object.keys(before).filter(key => !allowed.includes(key) && key !== 'themeIndex')) {
      assert.equal(after[key], before[key], `legacy receive must not change: ${key}`);
    }
    assert.equal(after.regexFontPattern, 'dialogue');
    assert.equal(after.lightCustomThemeBackgroundColor, '#112233');
    assert.equal(await h.receive(JSON.stringify(h.sync.toPayload(after))), false);
  },
  async 'sync payload contains only font rules, themes and the typography-follows-theme switch'() {
    const h = harness();
    const local = await h.settings.load({});
    const payload = h.sync.toPayload(local);
    // typographyFollowsTheme 不在 ReaderSettings 里，由同步协调器另外填入。
    const allowed = ['syncVersion', 'typographyFollowsTheme', 'regexFontEnabled', 'regexFontPattern', 'regexFontMode',
      'regexFontFamily', 'regexFontSize', 'regexShadowColor', 'regexFontRulesRaw',
      'lightThemeIndex', 'darkThemeIndex', 'lightCustomThemeBackgroundColor', 'lightCustomThemeTextColor',
      'darkCustomThemeBackgroundColor', 'darkCustomThemeTextColor', 'customThemesRaw',
      // 替换净化的生效范围借阅读设置同步。
      'replaceRuleBookKinds'];
    assert.deepEqual(Object.keys(payload).sort(), allowed.sort());
    const altered = JSON.parse(JSON.stringify(local));
    for (const key of Object.keys(altered).filter(key => !allowed.includes(key))) {
      altered[key] = typeof altered[key] === 'number' ? altered[key] + 3 :
        typeof altered[key] === 'boolean' ? !altered[key] : 'device-specific-value';
    }
    assert.equal(JSON.stringify(h.sync.toPayload(altered)), JSON.stringify(payload));
    const merged = h.sync.merge(local, { ...altered, regexFontPattern: 'dialogue', regexFontEnabled: true });
    for (const key of Object.keys(local).filter(key => !allowed.includes(key))) {
      assert.equal(merged[key], local[key], `legacy cloud field must stay local: ${key}`);
    }
    assert.equal(merged.regexFontPattern, 'dialogue');
    assert.equal(merged.regexFontEnabled, true);
  },
  async 'remote payload without any rule keeps local rules'() {
    const h = harness();
    const rulesRaw = '{"schemaVersion":3,"rules":[{"id":"r1","name":"对话","pattern":"“[^”]+”"}]}';
    const base = await h.settings.load({});
    await h.settings.saveReaderFontRuleSettings({}, { ...base, regexFontEnabled: true, regexFontRulesRaw: rulesRaw });
    const local = await h.settings.reload({});
    for (const raw of ['', '{"schemaVersion":3,"rules":[]}', 'not json']) {
      const remote = { ...h.sync.toPayload(local), regexFontEnabled: false, regexFontPattern: '',
        regexFontRulesRaw: raw, lightCustomThemeBackgroundColor: '#112233' };
      const merged = h.sync.merge(local, remote);
      assert.equal(merged.regexFontRulesRaw, rulesRaw, `empty remote rules must not clear local: ${raw}`);
      assert.equal(merged.regexFontEnabled, true);
      assert.equal(merged.lightCustomThemeBackgroundColor, '#112233');
    }
    await h.receive(JSON.stringify({ ...h.sync.toPayload(local), regexFontRulesRaw: '' }));
    assert.equal((await h.settings.reload({})).regexFontRulesRaw, rulesRaw);
    // 远端有规则时照常覆盖；本机本来就没规则时远端的空规则照常写入。
    const remoteRules = '{"schemaVersion":3,"rules":[{"id":"r2","name":"人名","pattern":"张三"}]}';
    assert.equal(h.sync.merge(local, { ...h.sync.toPayload(local), regexFontRulesRaw: remoteRules })
      .regexFontRulesRaw, remoteRules);
    assert.equal(h.sync.merge(local, { ...h.sync.toPayload(local), regexFontRulesRaw: '', regexFontPattern: 'legacy' })
      .regexFontPattern, 'legacy');
    const empty = h.sync.merge(base, { ...h.sync.toPayload(base), regexFontEnabled: true, regexFontRulesRaw: '' });
    assert.equal(empty.regexFontEnabled, true);
  },
  async 'remote font rules preserve every unrelated local setting'() {
    const h = harness();
    await h.settings.saveLayoutSettings({}, 29, 18, 6, 22, 24, 26, 28);
    const config = new h.Config();
    config.footerOffset = 9;
    await h.settings.saveReaderChromeSettings({}, true, true, config.serialize());
    const before = await h.settings.load({});
    const remote = { ...before, fontSize: 14, titleFontSize: 14, marginLeft: 0,
      readerHeaderEnabled: false, readerInfoBarConfig: '', bodyFontFamily: 'other-device',
      regexFontEnabled: true, regexFontPattern: 'dialogue', regexFontSize: 24,
      regexFontRulesRaw: '{"version":3,"rules":[]}' };
    await h.settings.saveReaderFontRuleSettings({}, remote);
    const after = await h.settings.reload({});
    for (const key of Object.keys(before).filter(key => !key.startsWith('regex'))) {
      assert.equal(after[key], before[key], `font-rule receive must not modify: ${key}`);
    }
    assert.equal(after.regexFontPattern, 'dialogue');
    assert.equal(after.regexFontSize, 24);
    assert.equal(after.regexFontRulesRaw, remote.regexFontRulesRaw);
  },
  async 'local layout edits do not schedule cloud preference sync'() {
    const h = harness();
    await h.settings.saveLayoutSettings({}, 25, 12, 3);
    await h.settings.saveReaderChromeSettings({}, true, true, new h.Config().serialize());
    await h.settings.savePageTurnMode({}, 1);
    await h.settings.saveReadingInteractionSettings({}, 5, true);
    const style = await h.settings.load({});
    style.fontSize = 28;
    style.titleFontSize = 30;
    style.bodyFontFamily = 'local-font';
    await h.settings.saveReaderFontStyleSettings({}, style);
    assert.equal(h.syncMarks, 0);
    style.regexFontEnabled = true;
    style.regexFontPattern = 'dialogue';
    await h.settings.saveReaderFontStyleSettings({}, style);
    assert.equal(h.syncMarks, 1);
    const settings = await h.settings.load({});
    await h.settings.saveThemeSettings({}, settings.lightThemeIndex, settings.darkThemeIndex,
      settings.lightCustomThemeBackgroundColor, settings.lightCustomThemeTextColor,
      settings.darkCustomThemeBackgroundColor, settings.darkCustomThemeTextColor, false, settings.customThemesRaw);
    assert.equal(h.syncMarks, 2);
  },
  async 'reload retains the latest rapid typography edit'() {
    const h = harness();
    const release = h.pauseNextAccess();
    const first = h.settings.saveLayoutSettings({}, 24, 12, 0);
    const last = h.settings.saveLayoutSettings({}, 29, 18, 6);
    await new Promise(resolve => setImmediate(resolve));
    const reload = h.settings.reload({});
    await new Promise(resolve => setImmediate(resolve));
    release();
    await Promise.all([first, last]);
    const loaded = await reload;
    assert.equal(loaded.fontSize, 29);
    assert.equal(loaded.lineHeight, 18);
    assert.equal(loaded.paragraphSpacing, 6);
  },
  async 'reload waits for pending header/footer writes'() {
    const h = harness();
    await h.settings.saveReaderChromeSettings({}, false, true, new h.Config().serialize());
    const config = new h.Config();
    config.headerLeft = 'book';
    config.footerOffset = 9;
    config.progressBar = 'footer';
    const release = h.pauseNextAccess();
    const save = h.settings.saveReaderChromeSettings({}, true, true, config.serialize());
    // Let the queued write reach the paused preferences access.
    await new Promise(resolve => setImmediate(resolve));
    const reload = h.settings.reload({});
    await new Promise(resolve => setImmediate(resolve));
    release();
    await save;
    const loaded = await reload;
    assert.equal(loaded.readerHeaderEnabled, true);
    assert.equal(h.Config.parse(loaded.readerInfoBarConfig).footerOffset, 9);
    assert.equal(h.Config.parse(loaded.readerInfoBarConfig).progressBar, 'footer');
  },
  async 'late unrelated save preserves newer layout and header/footer settings'() {
    const h = harness();
    const release = h.pauseNextAccess();
    const oldSave = h.settings.savePreloadEnabled({}, false);
    const config = new h.Config();
    config.headerLeft = 'book';
    config.footerOffset = 7;
    await h.settings.saveReaderChromeSettings({}, true, true, config.serialize());
    await h.settings.saveLayoutSettings({}, 27, 16, 4, 21, 23, 25, 26, 2, 'start');
    release();
    await oldSave;
    // Simulate returning to the reader after switching day/night mode.
    h.values.set('appDarkMode', true);
    let loaded = await h.settings.reload({});
    assert.equal(loaded.fontSize, 27);
    assert.equal(h.Config.parse(loaded.readerInfoBarConfig).footerOffset, 7);
    h.values.set('appDarkMode', false);
    loaded = await h.settings.reload({});
    assert.equal(loaded.fontSize, 27);
    assert.equal(loaded.preloadEnabled, false);
    assert.equal(loaded.readerHeaderEnabled, true);
  },
  async 'a theme no longer changes page turning: obsidian keeps the current mode and animation'() {
    // Page turning is a reading setting shared by every theme, so the former one-time 3D preset is gone.
    const h = harness();
    await h.settings.load({});
    await h.settings.savePageTurnAnimationType({}, 1);
    h.values.set('appThemeId', 'obsidian-archive');
    const switched = await h.settings.switchThemeProfile({}, 'classic-blue', 'obsidian-archive');
    assert.equal(switched.pageTurnAnimationType, 1);

    const h2 = harness();
    h2.disk.set('readerThemeProfileV1_obsidian-archive', JSON.stringify({
      pageTurnMode: 2, pageTurnAnimationType: 4, fontSize: 27
    }));
    h2.values.set('appThemeId', 'obsidian-archive');
    const reloaded = await h2.settings.reload({});
    // The theme was reached without switchThemeProfile, so the reading settings come from the settings in use
    // before (default animation 1) and the typography from the theme profile; nothing turns it into 3D.
    assert.equal(reloaded.pageTurnAnimationType, 1);
    assert.equal(reloaded.fontSize, 27);
  },
  async 'only a real typography change marks the device layout for sync'() {
    const h = harness();
    await h.settings.saveLayoutSettings({}, 27, 16, 4);
    assert.equal(h.layoutMarks, 1);
    await h.settings.saveLayoutSettings({}, 27, 16, 4);
    assert.equal(h.layoutMarks, 1);
    await h.settings.savePageTurnAnimationType({}, 1);
    assert.equal(h.layoutMarks, 1);
    const config = new h.Config();
    config.headerLeft = 'book';
    await h.settings.saveReaderChromeSettings({}, true, true, config.serialize());
    assert.equal(h.layoutMarks, 2);
    assert.equal(h.syncMarks, 0);
  },
  async 'theme profiles remain independent after queued saves'() {
    const h = harness();
    await h.settings.saveLayoutSettings({}, 27, 16, 4);
    h.values.set('appThemeId', 'other-theme');
    await h.settings.switchThemeProfile({}, 'classic-blue', 'other-theme');
    await h.settings.saveLayoutSettings({}, 19, 10, 2);
    const config = new h.Config();
    config.headerLeft = 'book';
    const release = h.pauseNextAccess();
    const save = h.settings.saveReaderChromeSettings({}, true, true, config.serialize());
    await new Promise(resolve => setImmediate(resolve));
    h.values.set('appThemeId', 'classic-blue');
    const switched = h.settings.switchThemeProfile({}, 'other-theme', 'classic-blue');
    release();
    await save;
    assert.equal((await switched).fontSize, 27);
    h.values.set('appThemeId', 'other-theme');
    const loaded = await h.settings.switchThemeProfile({}, 'classic-blue', 'other-theme');
    assert.equal(loaded.fontSize, 19);
    assert.equal(loaded.readerHeaderEnabled, true);
    assert.equal(h.Config.parse(loaded.readerInfoBarConfig).headerLeft, 'book');
  }
};

let failures = 0;
for (const [name, test] of Object.entries(tests)) {
  try { await test(); console.log(`PASS: ${name}`); }
  catch (error) { failures++; console.error(`FAIL: ${name}\n${error.stack}`); }
}
if (failures) process.exitCode = 1;
