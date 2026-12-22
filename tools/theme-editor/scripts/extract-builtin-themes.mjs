// 从应用源码抽出内置主题的令牌（配色、阅读色、强调、圆角）和气泡样式名，供编辑器做基底主题的回退预览。
// 只取令牌，不取素材：内置主题的图片是应用内的付费内容，编辑器不带。
// 编辑器同时服务开源轻页（io.legado.read）和万象轻页（io.qingye.modular）：每个应用抽一份快照放
// src/core/builtin/<app>.json（进 git，两个仓库内容一致），再合并成 builtinThemes.json，每套主题、每种气泡标上在哪些应用里有。
// 另一个仓库默认找同级目录（legado-harmony / qingye-plugin-reader），可用 QY_THEME_OTHER_REPO 指定；找不到就沿用它的快照。
// node scripts/extract-builtin-themes.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const editorRoot = path.resolve(here, '..');
const repo = path.resolve(editorRoot, '..', '..');
const snapshotDir = path.join(editorRoot, 'src', 'core', 'builtin');
/** 应用标识、包名、仓库目录名；顺序也是合并后主题的排列顺序。 */
const APPS = [['oss', 'io.legado.read', 'legado-harmony'], ['wanxiang', 'io.qingye.modular', 'qingye-plugin-reader']];

function appOf(root) {
  const file = path.join(root, 'AppScope', 'app.json5');
  if (!fs.existsSync(file)) return '';
  const m = /"bundleName"\s*:\s*"([^"]+)"/.exec(fs.readFileSync(file, 'utf8'));
  const app = m ? APPS.find(([, bundle]) => bundle === m[1]) : null;
  return app ? app[0] : '';
}

function extract(root) {
  const themeDir = path.join(root, 'entry', 'src', 'main', 'ets', 'theme');
  const readSource = (name) => fs.readFileSync(path.join(themeDir, name), 'utf8').replace(/\r\n/g, '\n');
  const registry = readSource('BuiltinThemeRegistry.ets');
  const models = readSource('ThemeModels.ets');
  const ttsStyles = readSource('TtsPanelThemeStyles.ets');
  const freeStart = registry.indexOf('static isFree(');
  const freeBody = registry.substring(freeStart, registry.indexOf('\n  }\n', freeStart));

  const constants = (className) => {
    const start = models.indexOf(`export class ${className} {`);
    if (start < 0) throw new Error(`ThemeModels.ets 里找不到 ${className}`);
    const end = models.indexOf('\n}', start);
    const map = {};
    for (const m of models.substring(start, end).matchAll(/static readonly (\w+): string = '([^']*)'/g)) map[m[1]] = m[2];
    return map;
  };

  const themeIds = constants('ThemeIds');
  const bubbleIds = constants('ThemeBubbleStyles');
  const labelStart = models.indexOf('export class ThemeBubbleStyleLabels');
  const labelBody = models.substring(labelStart, models.indexOf('\n}', labelStart));
  const bubbleLabels = {};
  for (const m of labelBody.matchAll(/id === '([^']+)'\) return '([^']+)'/g)) bubbleLabels[m[1]] = m[2];

  const resolve = (token, map, label) => {
    const m = /^\w+\.(\w+)$/.exec(token.trim());
    if (m && m[1] in map) return map[m[1]];
    const literal = /^'([^']*)'$/.exec(token.trim());
    if (literal) return literal[1];
    throw new Error(`无法解析${label}：${token}`);
  };
  const args = (text) => text.split(',').map((s) => s.trim()).filter(Boolean);
  const strings = (text) => args(text).map((s) => s.replace(/^'|'$/g, ''));

  const themes = [];
  const order = [...registry.matchAll(/themes\.push\(BuiltinThemeRegistry\.(\w+)\(\)\)/g)].map((m) => m[1]);
  for (const method of order) {
    const start = registry.indexOf(`private static ${method}(): ThemePack {`);
    if (start < 0) throw new Error(`找不到 ${method}()`);
    const end = registry.indexOf('\n  }\n', start);
    const body = registry.substring(start, end);
    const head = /BuiltinThemeRegistry\.theme\(\s*([\w.]+),\s*'([^']*)',\s*'([^']*)',\s*'([^']*)',\s*'([^']*)'/s.exec(body);
    if (!head) throw new Error(`${method}() 的 theme(...) 无法解析`);
    const variants = [...body.matchAll(/BuiltinThemeRegistry\.variant\(\s*BuiltinThemeRegistry\.colors\(([^)]*)\),\s*BuiltinThemeRegistry\.reader\(([^)]*)\),\s*BuiltinThemeRegistry\.regex\(([^)]*)\)/gs)];
    if (variants.length !== 2) throw new Error(`${method}() 的浅深变体数量不是 2`);
    // regex() 给的是气泡强调，主题可以在下面单独改成荧光底（浅深一起改）。
    const highlight = ['light', 'dark'].map((mode) =>
      body.includes(`theme.${mode}.regexEmphasis.emphasisMode = ThemeRegexEmphasisModes.HIGHLIGHT;`));
    if (highlight[0] !== highlight[1]) throw new Error(`${method}() 的浅深强调方式不一致`);
    const variant = (m) => {
      const c = strings(m[1]);
      const r = strings(m[2]);
      const e = args(m[3]);
      const keys = ['pageColor', 'cardColor', 'inputColor', 'primaryTextColor', 'subTextColor', 'dividerColor', 'accentColor', 'buttonColor', 'dangerColor'];
      return {
        colors: Object.fromEntries(keys.map((k, i) => [k, c[i]])),
        reader: { backgroundColor: r[0], hasArtwork: !!r[1], textColor: r[2], subTextColor: r[3], contentTone: r[4] },
        emphasis: { mode: highlight[0] ? 'highlight' : 'bubble', bubbleStyle: resolve(e[0], bubbleIds, '气泡样式'), color: e[1].replace(/'/g, ''), textColor: e[2].replace(/'/g, '') }
      };
    };
    const radius = /BuiltinThemeRegistry\.radius\(([^)]*)\)/.exec(body);
    const r = radius ? args(radius[1]).map(Number) : [6, 12, 20, 12, 24, 8];
    // 没有插画、基底主题里只画普通样式的部件；预览据此不写“沿用某主题的插画”。
    const noArt = [
      body.includes("theme.book.shelfFolderAssetId = '';") ? 'folder' : '',
      body.includes('theme.startup.styleId = ThemeIds.PLAIN_DEFAULT;') ? 'startup' : '',
      new RegExp(`case ${head[1].replace('.', '\\.')}:\\s*return darkMode \\? new TtsPanelThemeStyle\\(''`).test(ttsStyles) ? 'tts' : ''
    ].filter(Boolean);
    themes.push({
      id: resolve(head[1], themeIds, '主题 ID'),
      name: head[2],
      fontFamily: head[4],
      iconPack: head[5],
      ...(new RegExp(`${head[1].replace('.', '\\.')}\\b`).test(freeBody) ? { free: true } : {}),
      // 同 ThemeAssetRegistry.navigationHidesLabels()。
      ...(['minimal', 'celestial-vault'].includes(head[5]) ? { iconsOnly: true } : {}),
      ...(noArt.length ? { noArt } : {}),
      light: variant(variants[0]),
      dark: variant(variants[1]),
      radius: { small: r[0], medium: r[1], large: r[2], card: r[3], button: r[4], bubble: r[5] }
    });
  }
  if (!themes.length || themes[0].id !== 'plain-default') throw new Error(`${root} 的第一个内置主题应是 plain-default`);
  const bubbles = Object.values(bubbleIds).filter((id) => id !== 'inherit').map((id) => ({ id, label: bubbleLabels[id] || id }));
  return { themes, bubbles };
}

const toJson = (value) => JSON.stringify(value, null, 2) + '\n';
function writeIfChanged(file, json) {
  if (fs.existsSync(file) && fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n') === json) return;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, json);
}

const ownApp = appOf(repo);
if (!ownApp) throw new Error(`${repo} 不是开源轻页或万象轻页的仓库（AppScope/app.json5 的 bundleName 不认识）`);
const sources = [[ownApp, repo]];
const otherCandidates = [process.env.QY_THEME_OTHER_REPO,
  ...APPS.filter(([id]) => id !== ownApp).map(([, , dir]) => path.resolve(repo, '..', dir))].filter(Boolean);
for (const candidate of otherCandidates) {
  const app = appOf(candidate);
  if (app && app !== ownApp) { sources.push([app, candidate]); break; }
}
const fresh = new Set();
for (const [app, root] of sources) {
  writeIfChanged(path.join(snapshotDir, `${app}.json`), toJson(extract(root)));
  fresh.add(app);
}

const snapshots = APPS.map(([app]) => [app, path.join(snapshotDir, `${app}.json`)])
  .filter(([, file]) => fs.existsSync(file))
  .map(([app, file]) => [app, JSON.parse(fs.readFileSync(file, 'utf8'))]);
const themes = [];
const bubbles = [];
for (const [app, data] of snapshots) {
  for (const theme of data.themes) {
    const known = themes.find((t) => t.id === theme.id);
    if (known) {
      known.apps.push(app);
      // 两个应用里都免费才算免费。
      if (!theme.free) delete known.free;
    } else {
      themes.push({ ...theme, apps: [app] });
    }
  }
  for (const bubble of data.bubbles) {
    const known = bubbles.find((b) => b.id === bubble.id);
    if (known) known.apps.push(app);
    else bubbles.push({ ...bubble, apps: [app] });
  }
}
if (!themes.length || themes[0].id !== 'plain-default') throw new Error('第一个内置主题应是 plain-default');
writeIfChanged(path.join(editorRoot, 'src', 'core', 'builtinThemes.json'),
  toJson({ apps: snapshots.map(([app]) => app), themes, bubbles }));
const summary = snapshots.map(([app, data]) => `${app} ${data.themes.length} 套${fresh.has(app) ? '' : '（沿用快照）'}`).join('，');
console.log(`内置主题：${summary}；合并后 ${themes.length} 套，气泡样式 ${bubbles.length} 种`);
