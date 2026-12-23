// 编辑器窗口：部件树、检查器、实时预览、问题条，以及打开/保存/导出/草稿。
import './styles.css';
import {
  exportFiles, exportZip, formatSize, isAnimatedImage, loadProject, makeAsset, newProject, readZip, safeAssetPath, draftFiles,
  deserializeDraft, usedAssetPaths, MAX_COVERS, type EditorAsset, type EditorProject, type FileMap
} from '../core/packageIo.ts';
import { $, assetUrl, getPath, h, mp, PLUGIN_TABS, project, S, setPath, toast, type Mode } from './state.ts';
import { readPluginTabs, type PluginTabInfo } from '../core/pluginTabs.ts';
import {
  SECTIONS, SCREENS, SHELF_LAYOUTS, extraTabChoices, section, assetFields, navIconField, wanxiangNavIconCount, type Field
} from './sections.ts';
import { APP_LABEL, TARGET_CHOICES, setTargetApp, targetApp, targetIncludes, type TargetApp } from './target.ts';
import {
  MAX_NAVIGATION_PLUGIN_ICONS, isNavigationPluginKey, PROGRESS_LAYOUT_LAYERS, SHELF_ORNAMENT_DEFAULT_HEIGHT, SHELF_ORNAMENT_MAX,
  SHELF_ORNAMENT_MAX_HEIGHT, SHELF_ORNAMENT_MIN_HEIGHT
} from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';
import { isWholeTrackImage } from '../../../../entry/src/main/ets/theme/share/ProgressTrackImage.ts';
import { barLook, layeredLook, renderScreen, PHONE_H, PHONE_W, themedBar, type BarLook } from './preview.ts';
import { exportScreenshotBoard } from './snapshot.ts';
import { editorIssues, sizeWarning, strictIssue, type Issue } from './checks.ts';
import { alphaOf, contrast, cssColor, darkDraft, isColor, withAlpha } from './colors.ts';
import { baseThemeOptions, baseValue, effective, optionFallbackLabel, themeName } from './tokens.ts';
import { browserApi } from './browserApi.ts';
import {
  clearFrameSettings, frameAspect, frameSettingsOf, openFrameStretch, setFrameReadyListener, setTintLive, writeFrameSettings
} from './frameStretch.ts';
import { zipDraft } from './draftZip.ts';
import {
  openTrackStretch, readTrackStretch, stretchPath, suggestedStretch, trackSummary, trackVerdict, trackWarning, writeTrackStretch
} from './trackStretch.ts';
import { endsFor, endsNotes, endsPath, hasTrackImages, layersShown, LAYOUT_SPLIT, openTrackEnds, refindEnds } from './trackEnds.ts';
import { clearCommentImageSettings, commentImageSettingsOf, commentOverhangWarning, openCommentStretch, writeCommentImageSettings } from './commentStretch.ts';

interface Result<T> { ok: boolean; value?: T; error?: string }
interface OpenedTarget { path: string; name: string; kind: 'zip' | 'folder'; bytes?: Uint8Array; files?: [string, Uint8Array][] }
interface RecentItem { path: string; name: string; kind: string; time: number; exists: boolean }
interface EditorApi {
  openDialog(folder: boolean): Promise<Result<OpenedTarget | null>>;
  openPath(target: string): Promise<Result<OpenedTarget>>;
  /** how 只在浏览器里有用：'share' 走系统分享面板，其余下载。 */
  saveFile(target: string | null, defaultName: string, bytes: Uint8Array, how?: 'share' | 'download'): Promise<Result<string | null>>;
  exportFolder(name: string, files: [string, Uint8Array][]): Promise<Result<string | null>>;
  /** 存一张图片：桌面版弹另存为，网页版下载。 */
  saveImage(defaultName: string, bytes: Uint8Array): Promise<Result<string | null>>;
  recent(): Promise<Result<RecentItem[]>>;
  forgetRecent(target: string): Promise<Result<void>>;
  saveDraft(bytes: Uint8Array): Promise<Result<void>>;
  loadDraft(): Promise<Result<Uint8Array | null>>;
  clearDraft(): Promise<Result<void>>;
  launchFile(): Promise<Result<string | null>>;
  reveal(target: string): Promise<Result<void>>;
  setDirty(value: boolean): void;
  setTitle(title: string): void;
}
declare global { interface Window { editorApi?: EditorApi } }
const api: EditorApi = window.editorApi || browserApi();
/** 直接在浏览器里打开（网页版）：没有文件夹读写，也不能写回原文件。 */
const isWeb = !window.editorApi;
document.documentElement.classList.toggle('web', isWeb);

// 网页版的三档布局，与 styles.css 的断点一致：窄屏单栏三页签，中屏部件列表收成抽屉。
const narrowMq = window.matchMedia('(max-width: 720px)');
const midMq = window.matchMedia('(max-width: 1100px)');
const touchMq = window.matchMedia('(pointer: coarse)');
type Pane = 'nav' | 'stage' | 'insp';

function setPane(pane: Pane): void {
  $('#editor').dataset.pane = pane;
  document.querySelectorAll('#mtabs button').forEach((b) => b.setAttribute('aria-pressed', (b as HTMLElement).dataset.p === pane ? 'true' : 'false'));
  // 预览页签刚显示，读尺寸会同步排版，直接按新尺寸缩放手机。
  if (pane === 'stage' && S.project) { fitPhones(); revealScreenButton(); }
}

function setDrawer(open: boolean): void {
  $('#body').classList.toggle('nav-open', open);
  $('#btn-parts').setAttribute('aria-expanded', open ? 'true' : 'false');
}

/** 窄屏只放得下一台手机，固定“只看当前”。 */
function previewLayout(): 'both' | 'one' {
  return narrowMq.matches ? 'one' : S.ui.layout;
}

async function call<T>(promise: Promise<Result<T>>): Promise<T> {
  const result = await promise;
  if (!result.ok) throw new Error(result.error || '操作失败');
  return result.value as T;
}

const MODE_LABEL: Record<Mode, string> = { light: '浅色', dark: '深色' };
const KIND_LABEL: Record<string, string> = { image: '位图', vector: 'SVG', font: '字体' };

// ---- 撤销与提交 ----

interface Snapshot { project: EditorProject }
const undoStack: Snapshot[] = [];
const redoStack: Snapshot[] = [];

function snapshot(): Snapshot {
  const p = project();
  return {
    project: {
      ...p,
      manifest: structuredClone(p.manifest),
      parts: structuredClone(p.parts),
      settings: p.settings ? structuredClone(p.settings) : null,
      layout: p.layout ? structuredClone(p.layout) : null,
      emphasis: p.emphasis ? structuredClone(p.emphasis) : null,
      fonts: structuredClone(p.fonts),
      assets: new Map(p.assets)
    }
  };
}

/** 工程每改一次加一；草稿记下存到第几次，没变就不再打包。 */
let revision = 0;
let draftRevision = 0;

function markDirty(): void {
  revision++;
  if (!S.doc.dirty) {
    S.doc.dirty = true;
    api.setDirty(true);
  }
}

function commit(change: () => void): void {
  undoStack.push(snapshot());
  if (undoStack.length > 100) undoStack.shift();
  redoStack.length = 0;
  change();
  markDirty();
  render();
}

let liveBase: Snapshot | null = null;
/**
 * 拖取色器、滑块时实时刷新预览，松手才记一次撤销。输入事件比屏幕刷新密，预览按帧合并成一次重建；
 * 标题栏只在开始拖时刷一次（标出未保存），松手时 render() 再整体刷新。
 */
function liveSet(path: string, value: any): void {
  const starting = !liveBase;
  if (starting) {
    liveBase = snapshot();
    setTintLive(true);
  }
  setPath(path, value);
  markDirty();
  schedulePreview();
  if (starting) renderTitle();
}
function finishLive(): void {
  if (liveBase) {
    undoStack.push(liveBase);
    redoStack.length = 0;
    liveBase = null;
  }
  setTintLive(false);
  render();
}

let previewFrame = 0;
let previewTimer = 0;
let previewWithIssues = false;
/**
 * 下一帧重建预览（withIssues 时连问题条一起）；一帧里多次调用只建一次。窗口被挡住或在后台时不走帧回调，
 * 另挂一个 100 ms 的定时器兜底，哪个先到用哪个。
 */
function schedulePreview(withIssues = false): void {
  previewWithIssues = previewWithIssues || withIssues;
  if (previewFrame) return;
  const fire = (): void => {
    const issuesToo = previewWithIssues;
    cancelScheduledPreview();
    if (!S.project) return;
    renderPreview();
    if (issuesToo) renderIssues();
  };
  previewFrame = requestAnimationFrame(fire);
  previewTimer = window.setTimeout(fire, 100);
}
function cancelScheduledPreview(): void {
  if (previewFrame) cancelAnimationFrame(previewFrame);
  window.clearTimeout(previewTimer);
  previewFrame = 0;
  previewTimer = 0;
  previewWithIssues = false;
}

function undo(from: Snapshot[], to: Snapshot[]): void {
  const s = from.pop();
  if (!s || !S.project) return;
  to.push(snapshot());
  S.project = s.project;
  markDirty();
  render();
}

// ---- 渲染 ----

let issues: Issue[] = [];
let strict: Issue | null = null;
let strictTimer = 0;
let strictSeq = 0;

function scheduleStrict(): void {
  window.clearTimeout(strictTimer);
  strictTimer = window.setTimeout(async () => {
    if (!S.project) return;
    const seq = ++strictSeq;
    const result = issues.some((i) => i.level === 'error') ? null : await strictIssue();
    if (seq !== strictSeq) return;
    strict = result;
    renderNav();
    renderIssues();
  }, 350);
}

function allIssues(): Issue[] {
  return strict ? [...issues, strict] : issues;
}

function render(): void {
  if (!S.project) return;
  // 整体重画已含预览和问题条，排着的那一帧不用再画。
  cancelScheduledPreview();
  issues = editorIssues();
  if (issues.some((i) => i.level === 'error')) strict = null;
  renderNav();
  renderInspector();
  renderPreview();
  renderIssues();
  renderTitle();
  scheduleStrict();
}

function sectionState(id: string): string {
  const list = allIssues();
  if (list.some((i) => i.section === id && i.level === 'error')) return 'err';
  if (list.some((i) => i.section === id && i.level === 'warn')) return 'warn';
  const s = section(id);
  if (id === 'meta') return 'set';
  if (id === 'assets') return project().assets.size ? 'set' : '';
  const any = s.fields.some((f) => {
    if (!f.k || f.k.startsWith('m.')) return false;
    return (['light', 'dark'] as Mode[]).some((m) => {
      const v = getPath(mp(f.k as string, m));
      return Array.isArray(v) ? v.length > 0 : v !== '' && v !== null && v !== undefined;
    });
  });
  return any ? 'set' : '';
}

function renderNav(): void {
  const nav = $('#nav');
  nav.replaceChildren();
  let group = '';
  for (const s of SECTIONS) {
    if (s.group !== group) {
      group = s.group;
      nav.append(h('h4', {}, group));
    }
    const count = s.id === 'assets' ? String(project().assets.size) : '';
    nav.append(h('button', { 'aria-current': S.ui.section === s.id ? 'true' : 'false', onclick: () => selectSection(s.id) },
      h('i', { class: `dot ${sectionState(s.id)}` }), s.name, count ? h('span', { class: 'count' }, count) : null));
  }
  nav.append(h('div', { class: 'legend' },
    h('span', {}, h('i', { class: 'dot set' }), '已设置'), h('span', {}, h('i', { class: 'dot' }), '沿用基底主题'),
    h('span', {}, h('i', { class: 'dot warn' }), '有提示'), h('span', {}, h('i', { class: 'dot err' }), '有错误，不能导出')));
}

function selectSection(id: string, focus?: string | null): void {
  S.ui.section = id;
  setDrawer(false);
  if (narrowMq.matches) setPane('insp');
  const s = section(id);
  if (s.screen) S.ui.screen = s.screen;
  if (focus) {
    const m = /^(light|dark)\./.exec(focus) || /\.(light|dark)\./.exec(focus);
    if (m) S.ui.mode = m[1] as Mode;
  }
  render();
  if (focus) {
    const el = document.querySelector(`[data-key="${CSS.escape(focus)}"]`) as HTMLElement | null;
    if (el) {
      el.scrollIntoView({ block: 'center', behavior: 'smooth' });
      el.classList.add('flash');
      const input = el.querySelector('input,select,textarea,button') as HTMLElement | null;
      if (input) input.focus({ preventScroll: true });
    }
  }
}

function renderTargetSelect(select: HTMLSelectElement, onChange: () => void): void {
  select.replaceChildren(...TARGET_CHOICES.map(([id, label]) => h('option', { value: id, selected: targetApp() === id }, label)));
  select.onchange = () => { setTargetApp(select.value as TargetApp); onChange(); };
}

function renderTitle(): void {
  renderTargetSelect($('#target-app') as HTMLSelectElement, () => render());
  const name = S.doc.fileName || project().manifest.name || '未命名主题';
  $('#file-label').replaceChildren(name + (S.doc.dirty ? ' •' : ''), h('span', {}, `pack:${project().manifest.packageId}`));
  api.setTitle(`${name}${S.doc.dirty ? ' •' : ''} — 轻页主题编辑器`);
  ($('#btn-undo') as HTMLButtonElement).disabled = !undoStack.length;
  ($('#btn-redo') as HTMLButtonElement).disabled = !redoStack.length;
}

function renderIssues(): void {
  const box = $('#issues');
  box.replaceChildren();
  const list = allIssues();
  const errors = list.filter((i) => i.level === 'error').length;
  const warns = list.length - errors;
  ($('#btn-export') as HTMLButtonElement).disabled = errors > 0;
  ($('#btn-folder') as HTMLButtonElement).disabled = errors > 0;
  ($('#btn-save') as HTMLButtonElement).disabled = errors > 0;
  const tab = document.querySelector('#mtabs button[data-p="insp"]');
  if (tab) tab.replaceChildren('设置', errors ? h('span', { class: 'badge' }, String(errors)) : '');
  if (!list.length) box.classList.remove('open');
  if (S.doc.problems.length) {
    box.append(h('div', { class: 'loadnote' }, `打开时没通过应用的校验：${S.doc.problems[0]}。改好后即可导出。`));
  }
  if (!list.length) {
    box.append(h('div', { class: 'sum okmsg' }, '✓ 可以导出：已用应用的格式校验走过一遍'));
    return;
  }
  box.append(h('div', { class: 'sum' },
    errors ? h('span', { class: 'e' }, `${errors} 个错误`) : null, warns ? h('span', { class: 'w' }, `${warns} 个提示`) : null));
  box.append(h('ul', {}, ...list.map((i) => h('li', { class: i.level },
    h('button', { onclick: (event: Event) => { event.stopPropagation(); box.classList.remove('open'); selectSection(i.section, i.focus); } }, i.text)))));
}

// ---- 预览 ----

// 图片读完后预览和问题列表都可能变（边框比例、染色、深色下的对比度）。
// 几张图先后读完时合并到同一帧重画。
setFrameReadyListener(() => { if (S.project) schedulePreview(true); });

function renderPreview(): void {
  const box = $('#phones');
  box.replaceChildren();
  const both = previewLayout() === 'both';
  const modes: Mode[] = both ? ['light', 'dark'] : [S.ui.mode];
  for (const mode of modes) {
    const phone = renderScreen(mode);
    phone.addEventListener('click', (event) => {
      if (S.ui.mode !== mode) {
        S.ui.mode = mode;
        render();
        return;
      }
      const target = (event.target as HTMLElement).closest('[data-sec]') as HTMLElement | null;
      if (target && target.dataset.sec && target.dataset.sec !== S.ui.section) selectSection(target.dataset.sec);
    });
    const label = h('div', { class: 'cap' }, MODE_LABEL[mode], mode === S.ui.mode ? ' · 正在编辑' : ' · 点击切换编辑');
    box.append(h('div', { class: `phonecol${mode === S.ui.mode ? ' active' : ''}` }, label, h('div', { class: 'phonebox' }, phone)));
  }
  fitPhones();
  $('#screens').replaceChildren(...SCREENS.map(([id, label]) => h('button', {
    'aria-pressed': S.ui.screen === id ? 'true' : 'false', onclick: () => { S.ui.screen = id; renderPreview(); }
  }, label)));
  // 书架画面才有布局切换；应用里各种布局对主题素材的用法不同（陪伴用精装书，紧凑和宽松是列表，书柜把封面贴在书脊上）。
  const layouts = $('#shelf-layouts');
  layouts.hidden = S.ui.screen !== 'shelf';
  layouts.replaceChildren(...SHELF_LAYOUTS.map(([id, label]) => h('button', {
    'aria-pressed': S.ui.shelfLayout === id ? 'true' : 'false', title: `书架布局：${label}`,
    onclick: () => { S.ui.shelfLayout = id as typeof S.ui.shelfLayout; renderPreview(); }
  }, label)));
  // 首页三个画面（书架、发现、我的）有底栏，可以切换第四个页签看“听”“足迹”的图标。
  const extraTab = $('#extra-tab');
  extraTab.hidden = !['shelf', 'explore', 'mine'].includes(S.ui.screen);
  const tabChoices = extraTabChoices();
  if (!tabChoices.some(([id]) => id === S.ui.extraTab)) S.ui.extraTab = 'none';
  extraTab.replaceChildren(...tabChoices.map(([id, label]) => h('button', {
    'aria-pressed': S.ui.extraTab === id ? 'true' : 'false', title: id === 'none' ? '底栏只有三个页签' : `底栏第四个页签：${label}`,
    onclick: () => { S.ui.extraTab = id as typeof S.ui.extraTab; renderPreview(); }
  }, label)));
  document.querySelectorAll('#layout-seg button').forEach((b) => b.setAttribute('aria-pressed', (b as HTMLElement).dataset.l === S.ui.layout ? 'true' : 'false'));
  // 只看一台时给出浅深切换，不用回到设置里去切。
  $('#mode-seg').replaceChildren(...(both ? [] : (['light', 'dark'] as Mode[]).map((m) => h('button', {
    'aria-pressed': S.ui.mode === m ? 'true' : 'false', onclick: () => { S.ui.mode = m; render(); }
  }, MODE_LABEL[m]))));
  revealScreenButton();
}

/** 窄屏画面按钮一行横向滚动，把当前画面滚进可见范围（预览页签隐藏时量不到，切过去再滚一次）。 */
function revealScreenButton(): void {
  if (!narrowMq.matches) return;
  const on = $('#screens').querySelector('[aria-pressed="true"]') as HTMLElement | null;
  const bar = on ? on.closest('.stagebar') as HTMLElement : null;
  if (!on || !bar || !bar.clientWidth) return;
  const left = on.getBoundingClientRect().left - bar.getBoundingClientRect().left + bar.scrollLeft;
  bar.scrollLeft = Math.max(0, left - bar.clientWidth / 2 + on.offsetWidth / 2);
}

function fitPhones(): void {
  const box = $('#phones');
  const cols = box.querySelectorAll('.phonebox');
  if (!cols.length) return;
  if (!box.clientWidth) return;
  const gap = narrowMq.matches ? 12 : 28;
  const pad = narrowMq.matches ? 20 : 32;
  const availW = (box.clientWidth - pad - (cols.length - 1) * gap) / cols.length;
  // 去掉上下内边距与手机上方的“浅色 · 正在编辑”一行。
  const availH = box.clientHeight - pad - 34;
  const scale = Math.max(0.35, Math.min(1, availW / (PHONE_W + 14), availH / (PHONE_H + 14)));
  cols.forEach((col) => {
    const phone = col.firstElementChild as HTMLElement;
    phone.style.transform = `scale(${scale})`;
    (col as HTMLElement).style.width = `${(PHONE_W + 14) * scale}px`;
    (col as HTMLElement).style.height = `${(PHONE_H + 14) * scale}px`;
  });
}

// ---- 检查器 ----

function fieldValue(key: string): any {
  if (key.startsWith('m.')) return (project().manifest as any)[key.substring(2)];
  return getPath(mp(key));
}

function setField(key: string, value: any): void {
  commit(() => {
    if (key.startsWith('m.')) (project().manifest as any)[key.substring(2)] = value;
    else setPath(mp(key), value);
  });
}

function renderInspector(): void {
  const s = section(S.ui.section);
  const box = $('#insp');
  const scroll = box.querySelector('.fields')?.scrollTop || 0;
  box.replaceChildren();
  const head = h('header', {}, h('h3', {}, s.name), h('p', {}, s.desc));
  if (s.modal) {
    const other: Mode = S.ui.mode === 'light' ? 'dark' : 'light';
    const bar = h('div', { class: 'modebar' },
      h('div', { class: 'seg' }, ...(['light', 'dark'] as Mode[]).map((m) => h('button', {
        'aria-pressed': S.ui.mode === m ? 'true' : 'false', onclick: () => { S.ui.mode = m; render(); }
      }, `编辑${MODE_LABEL[m]}`))),
      h('button', { class: 'tb small', onclick: () => copyMode(other) }, `从${MODE_LABEL[other]}复制`));
    if (S.ui.mode === 'dark' && ['colors', 'reader', 'emphasis'].includes(s.id)) {
      bar.append(h('button', { class: 'tb small', title: '保留色相，按角色重定明暗，只是初稿', onclick: () => generateDark() }, '按浅色生成深色初稿'));
    }
    head.append(bar);
  }
  box.append(head);
  const fields = h('div', { class: 'fields' });
  box.append(fields);
  if (s.id === 'assets') {
    fields.append(renderAssetLibrary());
  } else {
    let group: HTMLElement | null = null;
    let skipGroup = false;
    for (const f of s.fields) {
      const hidden = !!f.apps && !f.apps.some((app) => targetIncludes(app));
      if (f.g) {
        skipGroup = hidden;
        group = h('div', { class: 'group' }, h('h5', {}, f.g));
        fields.append(hidden && s.id === 'nav' ? renderWanxiangNavNote('轻应用与插件页签图标') : group);
        continue;
      }
      if (skipGroup || hidden) continue;
      if (f.when && !f.when(S.ui.mode)) continue;
      (group || fields).append(f.type === 'preserved' ? renderPreserved() :
        (f.type === 'navPlugins' ? renderNavPlugins(f) : renderField(f)));
    }
  }
  fields.scrollTop = scroll;
}

function renderField(f: Field): HTMLElement {
  const key = f.k as string;
  const path = mp(key);
  const value = fieldValue(key);
  const id = `f-${path.replace(/\W/g, '-')}`;
  const row = h('div', { class: 'f', 'data-key': key.startsWith('m.') ? key : path });
  if (f.type === 'covers') {
    row.classList.add('wide');
    row.append(renderCovers(f));
    return row;
  }
  if (f.type === 'ornaments') {
    row.classList.add('wide');
    row.append(renderOrnaments(f));
    return row;
  }
  // 素材槽位放不下左侧标签，标签放到槽位上方。
  if (f.type === 'asset') row.classList.add('wide');
  row.append(h('label', { for: id }, f.label));
  if (f.type === 'text' || f.type === 'textarea') {
    const input = h(f.type === 'text' ? 'input' : 'textarea', {
      id, type: f.type === 'text' ? 'text' : null, maxlength: f.max || null, spellcheck: 'false',
      onchange: (event: Event) => setField(key, (event.target as HTMLInputElement).value.trim())
    }) as HTMLInputElement;
    input.value = value || '';
    row.append(input);
  } else if (f.type === 'select') {
    const options = [...(typeof f.options === 'function' ? f.options() : (f.options || []))];
    // 开关写成下拉时，包里存的是 true/false，选项值是字符串；有轨道图却没写铺法的包是左右拼接。
    const current = f.trackLayout && hasTrackImages() && !layersShown() ? LAYOUT_SPLIT :
      (typeof value === 'boolean' ? String(value) : value || '');
    // 打开的包里是下拉不提供的值（例如不能作基底的主题、目标应用里没有的主题）时照样显示出来，问题条会说明。
    if (current && !options.some(([v]) => v === current)) options.unshift([current, optionFallbackLabel(current)]);
    row.append(h('select', { id, onchange: (event: Event) => {
      const next = (event.target as HTMLSelectElement).value;
      if (f.trackLayout) void setTrackLayout(path, next);
      else setField(key, next);
    } }, ...options.map(([v, label]) => h('option', { value: v, selected: current === v }, label))));
  } else if (f.type === 'color') {
    row.append(renderColor(f, path, value || '', id));
  } else if (f.type === 'range') {
    const base = baseValue(path);
    const current = typeof value === 'number' ? value : (typeof base === 'number' ? base : (f.fallback ?? 0));
    const out = h('output', {}, String(current));
    const range = h('input', {
      id, type: 'range', min: f.min, max: f.max, step: f.step ?? 1, value: current,
      oninput: (event: Event) => { const v = +(event.target as HTMLInputElement).value; out.textContent = String(v); liveSet(path, v); },
      onchange: () => finishLive()
    });
    row.append(h('div', { class: 'range' }, range, out, typeof value === 'number'
      ? h('button', { class: 'inherit', title: f.resetLabel ? `清空，恢复${f.resetLabel}` : '清空，沿用基底主题',
        onclick: () => setField(key, '') }, f.resetLabel || '沿用')
      : h('span', { class: 'inherit muted' }, f.resetLabel || '沿用')));
  } else if (f.type === 'asset') {
    row.append(renderSlot(f, path, value || '', id));
    if (f.frameStretch && value) row.append(h('div', { class: 'hint frame-summary' }, frameSummary(value, frameOwner(path))));
    if (f.trackStretch && value) row.append(trackNotes(value, path));
    if (f.commentStretch && value) {
      row.append(h('div', { class: 'hint frame-summary' }, commentSummary(value, frameOwner(path))));
      const warning = commentOverhangWarning(commentImageSettingsOf(getPath(frameOwner(path)), frameAspect(value)).text);
      if (warning) row.append(h('div', { class: 'hint warnline' }, warning));
    }
  }
  if (f.hint) row.append(h('div', { class: 'hint' }, f.hint));
  return row;
}

function renderColor(f: Field, path: string, value: string, id: string): HTMLElement {
  const base = baseValue(path);
  const shown = isColor(value, true) ? value : (isColor(base, true) ? base : '#000000');
  const picker = h('input', {
    type: 'color', value: `#${shown.slice(-6)}`, 'aria-label': `${f.label}取色`,
    oninput: (event: Event) => {
      const hex = (event.target as HTMLInputElement).value.toUpperCase();
      liveSet(path, f.alpha && value.length === 9 ? withAlpha(hex, alphaOf(value)) : hex);
    },
    onchange: () => finishLive()
  });
  const text = h('input', {
    id, type: 'text', value, spellcheck: 'false', placeholder: base ? `沿用 ${base}` : (f.alpha ? '#AARRGGBB' : '#RRGGBB'),
    title: f.alpha ? '#RRGGBB 或 #AARRGGBB（透明度在前）' : '#RRGGBB',
    onchange: (event: Event) => setField(path, (event.target as HTMLInputElement).value.trim().toUpperCase())
  });
  const wrap = h('div', { class: 'color' }, picker, text);
  if (f.alpha) {
    const alpha = Math.round(alphaOf(value || base || '#FF000000') / 2.55);
    wrap.append(h('input', {
      type: 'range', class: 'alpha', min: 0, max: 100, value: alpha, title: `不透明度 ${alpha}%`, 'aria-label': `${f.label}不透明度`,
      oninput: (event: Event) => {
        const pct = +(event.target as HTMLInputElement).value;
        liveSet(path, withAlpha(value || base || '#000000', pct * 2.55));
      },
      onchange: () => finishLive()
    }));
  }
  if (f.vs) {
    const fg = value || base;
    const vsPath = mp(typeof f.vs === 'function' ? f.vs(S.ui.mode) : f.vs);
    const bg = getPath(vsPath) || baseValue(vsPath);
    if (isColor(fg, true) && isColor(bg, true)) {
      const ratio = contrast(fg, bg);
      wrap.append(h('span', { class: `ratio ${ratio >= 4.5 ? 'good' : 'bad'}`, title: '与底色的对比度，正文建议不低于 4.5' }, ratio.toFixed(1)));
    }
  }
  if (value) wrap.append(h('button', { class: 'inherit', title: '清空，沿用基底主题', onclick: () => setField(path, '') }, '沿用'));
  return wrap;
}

function assetThumb(asset: EditorAsset | undefined, ref: string, icon = false): HTMLElement {
  const thumb = h('div', { class: 'thumb' });
  if (!asset) return thumb;
  if (asset.kind === 'font') thumb.append(h('b', { class: 'font-thumb' }, 'Aa'));
  // 只有 SVG 图标会被应用着色；位图图标按原色显示。
  else if (icon && asset.kind === 'vector') thumb.append(h('i', { class: 'ico', style: `--m:url("${assetUrl(ref)}")` }));
  else thumb.append(h('img', { src: assetUrl(ref), alt: '' }));
  return thumb;
}

/** 目标应用不含万象轻页时，轻应用与插件页签图标收起成一句说明；包里已有的原样保留，也可以一键清掉。 */
function renderWanxiangNavNote(title: string): HTMLElement {
  const count = wanxiangNavIconCount();
  const clear = (): void => commit(() => {
    for (const owner of ['navigation', 'navigationDark']) {
      const nav = getPath(owner);
      if (!nav || typeof nav !== 'object') continue;
      delete nav.hub;
      delete nav.hubSelected;
      delete nav.plugins;
    }
  });
  return h('div', { class: 'group collapsed' }, h('h5', {}, title),
    h('div', { class: 'hint' }, `只在${APP_LABEL.wanxiang}里显示；目标应用是${APP_LABEL.oss}，已收起。` +
      (count ? `包里现有 ${count} 张，导出时原样保留。` : '包里没有。')),
    count ? h('button', { class: 'tb small', onclick: clear }, '清除这些图标') : null);
}

/**
 * 插件页签图标（navigation.plugins / navigationDark.plugins）：键是插件 ID，本身带点，不能走按点分隔的字段路径，
 * 这里单独读写。每个键一张卡片：普通、选中、深色普通、深色选中四个格子。
 */
const NAV_PLUGIN_SLOTS: [string, string, string][] = [['navigation', 'icon', '普通'], ['navigation', 'iconSelected', '选中'],
  ['navigationDark', 'icon', '深色普通'], ['navigationDark', 'iconSelected', '深色选中']];

function navPluginTable(owner: string): Record<string, any> {
  const section = getPath(owner);
  return section && section.plugins && typeof section.plugins === 'object' ? section.plugins : {};
}

function navPluginKeys(): string[] {
  return [...new Set([...Object.keys(navPluginTable('navigation')), ...Object.keys(navPluginTable('navigationDark'))])].sort();
}

function setNavPluginIcon(owner: string, key: string, field: string, ref: string): void {
  commit(() => {
    if (!getPath(owner) || typeof getPath(owner) !== 'object') setPath(owner, {});
    const section = getPath(owner);
    if (!section.plugins || typeof section.plugins !== 'object') section.plugins = {};
    const entry = section.plugins[key] && typeof section.plugins[key] === 'object' ? section.plugins[key] : {};
    if (ref) entry[field] = ref;
    else delete entry[field];
    section.plugins[key] = entry;
  });
}

function removeNavPlugin(key: string): void {
  commit(() => {
    for (const owner of ['navigation', 'navigationDark']) {
      const section = getPath(owner);
      if (section && section.plugins) delete section.plugins[key];
    }
  });
}

function addNavPlugin(raw: string, quiet = false): boolean {
  const key = raw.trim();
  if (!isNavigationPluginKey(key)) {
    toast('键要是插件 ID（3–64 个小写字母、数字、.-_，以字母或数字开头），或“插件 ID:页签 ID”', 'error');
    return false;
  }
  const keys = navPluginKeys();
  if (keys.includes(key)) { if (!quiet) toast(`已经有 ${key} 了`); return false; }
  if (keys.length >= MAX_NAVIGATION_PLUGIN_ICONS) { toast(`插件页签图标最多 ${MAX_NAVIGATION_PLUGIN_ICONS} 个`, 'error'); return false; }
  commit(() => {
    if (!getPath('navigation') || typeof getPath('navigation') !== 'object') setPath('navigation', {});
    const section = getPath('navigation');
    if (!section.plugins || typeof section.plugins !== 'object') section.plugins = {};
    section.plugins[key] = section.plugins[key] || {};
  });
  return true;
}

/** 插件自带图标的小图；没有时画个空格子。 */
function pluginGlyph(icon: { url: string; svg: boolean } | null | undefined): HTMLElement {
  if (!icon || !icon.url) return h('i', { class: 'ico none' });
  return icon.svg ? h('i', { class: 'ico', style: `--m:url("${icon.url}")` }) : h('img', { class: 'ico', src: icon.url, alt: '' });
}

const pluginIconUrl = (tab: PluginTabInfo): { url: string; svg: boolean } | null => {
  if (!tab.icon) return null;
  const type = tab.icon.ext === 'svg' ? 'image/svg+xml' : `image/${tab.icon.ext === 'jpg' ? 'jpeg' : tab.icon.ext}`;
  return { url: URL.createObjectURL(new Blob([tab.icon.bytes as BlobPart], { type })), svg: tab.icon.ext === 'svg' };
};

/** 读插件包（.qyplugin / .zip）或 manifest.json，列出底栏页签，点一下加对应的键；插件自带图标记下来给预览用。 */
async function importPluginTabs(file: File): Promise<void> {
  let result;
  try {
    result = readPluginTabs(new Uint8Array(await file.arrayBuffer()));
  } catch (error) {
    toast(`读不了插件：${(error as Error).message}`, 'error');
    return;
  }
  for (const tab of result.tabs) {
    const icon = pluginIconUrl(tab);
    const entry = { title: tab.title, url: icon ? icon.url : '', svg: icon ? icon.svg : true };
    if (!entry.url) continue;
    PLUGIN_TABS.set(`${tab.pluginId}:${tab.tabId}`, entry);
    if (!PLUGIN_TABS.has(tab.pluginId)) PLUGIN_TABS.set(tab.pluginId, entry);
  }
  if (!result.tabs.length) {
    toast(`「${result.pluginName}」没有进底栏的页签${result.toolsOnly ? `（${result.toolsOnly} 个只进轻应用）` : ''}`, 'error');
    return;
  }
  const list = h('div', { class: 'nav-plugin-pick' });
  const addKey = (key: string, button: HTMLButtonElement): void => {
    if (addNavPlugin(key, true) || navPluginKeys().includes(key)) { button.disabled = true; button.textContent = '已添加'; }
  };
  const row = (label: string, sub: string, key: string, icon: { url: string; svg: boolean } | null): HTMLElement => {
    const button = h('button', { class: 'tb small' }, navPluginKeys().includes(key) ? '已添加' : '添加') as HTMLButtonElement;
    button.disabled = navPluginKeys().includes(key);
    button.onclick = () => addKey(key, button);
    return h('div', { class: 'nav-plugin-row' }, pluginGlyph(icon), h('div', {}, h('b', {}, label), h('span', {}, sub)), button);
  };
  list.append(row(`${result.pluginName} 的所有底栏页签`, result.pluginId, result.pluginId,
    PLUGIN_TABS.get(result.pluginId) || null));
  for (const tab of result.tabs) {
    const key = `${tab.pluginId}:${tab.tabId}`;
    list.append(row(`「${tab.title}」页签`, key, key, PLUGIN_TABS.get(key) || null));
  }
  const close = modal(`从插件读取：${result.pluginName}`, h('div', { class: 'form' }, list,
    h('div', { class: 'note' }, '一个插件只换一套图标时加第一行；某个页签要单独的图标时加它那一行。插件自带的图标只用于预览，不会放进主题包。' +
      (result.toolsOnly ? `另有 ${result.toolsOnly} 个页签只进轻应用，不在底栏，不用配图标。` : ''))),
  [['完成', () => { close(); render(); }, true]]);
}

function renderNavPlugins(f: Field): HTMLElement {
  const box = h('div', { class: 'f wide nav-plugins', 'data-key': 'navigation.plugins' });
  const keys = navPluginKeys();
  for (const key of keys) {
    const sep = key.indexOf(':');
    const known = PLUGIN_TABS.get(key);
    const tabName = sep < 0 ? '' : (known ? known.title : key.substring(sep + 1));
    const title = sep < 0 ? `${key}（这个插件的所有底栏页签）` : `${key.substring(0, sep)} 的「${tabName}」页签`;
    const card = h('div', { class: 'nav-plugin' },
      h('div', { class: 'nav-plugin-head' }, known ? pluginGlyph(known) : null, h('b', {}, title),
        h('button', { class: 'tb small', onclick: () => removeNavPlugin(key) }, '移除')));
    for (const [owner, field, label] of NAV_PLUGIN_SLOTS) {
      const slotField = { ...navIconField('', label),
        spec: owner === 'navigationDark' ? '空着时深色沿用上面那张' : 'SVG：viewBox 0 0 24 24，单色纯黑；位图：96 × 96 透明底' };
      const ref = (navPluginTable(owner)[key] || {})[field] || '';
      const id = `f-navplugin-${key.replace(/\W/g, '-')}-${owner}-${field}`;
      card.append(h('div', { class: 'f wide' }, h('label', { for: id }, label),
        renderSlot(slotField, '', ref, id, (value: string) => setNavPluginIcon(owner, key, field, value))));
    }
    box.append(card);
  }
  const input = h('input', { type: 'text', spellcheck: 'false', placeholder: '插件 ID，或 插件 ID:页签 ID',
    'aria-label': '插件页签图标的键',
    onkeydown: (event: KeyboardEvent) => { if (event.key === 'Enter') addNavPlugin((event.target as HTMLInputElement).value); }
  }) as HTMLInputElement;
  if (keys.length < MAX_NAVIGATION_PLUGIN_ICONS) {
    const pick = (): void => {
      const chooser = h('input', { type: 'file', accept: '.qyplugin,.zip,.json' }) as HTMLInputElement;
      chooser.onchange = () => { if (chooser.files && chooser.files[0]) void importPluginTabs(chooser.files[0]); };
      chooser.click();
    };
    box.append(h('div', { class: 'nav-plugin-add' }, input,
      h('button', { class: 'tb small', onclick: () => addNavPlugin(input.value) }, '添加'),
      h('button', { class: 'tb small', title: '读 .qyplugin 插件包或它的 manifest.json，列出底栏页签，点一下就加上', onclick: pick }, '从插件包读取…')));
    acceptDrop(box, (files) => { void importPluginTabs(files[0]); });
  }
  box.append(h('div', { class: 'hint' }, `${keys.length}/${MAX_NAVIGATION_PLUGIN_ICONS} 个`));
  if (f.hint) box.append(h('div', { class: 'hint' }, f.hint));
  return box;
}

/** setter 不为空时素材格不按 path 写，改用它（插件页签图标的键带点，走不了 setPath）。 */
function renderSlot(f: Field, path: string, ref: string, id: string, setter?: (ref: string) => void): HTMLElement {
  const p = project();
  const asset = ref ? p.assets.get(ref) : undefined;
  const warning = asset ? sizeWarning(f, asset) : '';
  const meta = h('div', { class: 'meta' },
    h('b', {}, asset ? ref.substring(7) : (ref ? `${ref.substring(7)}（缺失）` : '拖入文件，或点“上传”')),
    asset ? `${asset.width ? `${asset.width}×${asset.height} · ` : ''}${KIND_LABEL[asset.kind]} · ${formatSize(asset.bytes.length)}` : (f.spec || ''));
  if (warning) meta.append(h('span', { class: 'warnline' }, warning));
  if (asset && asset.kind === 'image' && isAnimatedImage(asset.bytes, asset.ext)) {
    meta.append(h('span', { class: 'animline' }, '动图：显示时居中铺满，不提供裁剪（裁了只剩第一帧）；应用里跟随“播放动图”开关'));
  }
  // 气泡边框换图时拉伸线按新图重新给默认位置，随后弹出拉伸区域对话框。
  const assign = (newRef: string): void => {
    if (setter) { setter(newRef); return; }
    if (f.commentStretch) {
      // 换图时文字区和拉伸线按新图重新给默认位置，随后弹出对话框。
      commit(() => {
        setPath(path, newRef);
        const comment = getPath(frameOwner(path));
        if (comment) { delete comment.imageSlice; delete comment.imageText; }
      });
      openCommentDialog(newRef, frameOwner(path));
      return;
    }
    if (f.trackStretch) { void assignTrack(path, newRef); return; }
    if (!f.frameStretch) { setField(path, newRef); return; }
    commit(() => {
      setPath(path, newRef);
      const bubble = getPath(frameOwner(path));
      if (bubble) delete bubble.frameSlice;
    });
    openFrameDialog(newRef, frameOwner(path));
  };
  const actions = h('div', { class: 'acts' });
  if (f.frameStretch && asset) actions.append(h('button', { onclick: () => openFrameDialog(ref, frameOwner(path)) }, '拉伸区域…'));
  if (f.trackStretch && asset && !layersShown()) actions.append(h('button', { onclick: () => openTrackDialog(ref, path, f.label || '轨道图') }, '铺法…'));
  if (f.trackStretch && asset && layersShown() && path.includes('.fill')) actions.append(h('button', { onclick: () => openEndsDialog(path.endsWith('Dark')) }, '两端位置…'));
  if (f.commentStretch && asset) actions.append(h('button', { onclick: () => openCommentDialog(ref, frameOwner(path)) }, '文字区与拉伸线…'));
  actions.append(h('button', { id, onclick: () => pickFiles(f.kinds || [], false, (files) => ingest(files[0], f, assign)) }, asset ? '替换' : '上传'));
  const library = [...p.assets.values()].filter((a) => (f.kinds || []).includes(a.kind) && a.path !== ref);
  if (library.length) actions.append(h('button', { onclick: () => pickFromLibrary(library, assign) }, '素材库'));
  if (asset && asset.kind === 'image' && f.target && warning) {
    actions.append(h('button', { title: `居中裁成 ${f.target[0]}×${f.target[1]}`, onclick: () => cropAsset(ref, f.target as [number, number]) }, '裁剪'));
  }
  if (ref) {
    actions.append(h('button', { onclick: () => setter ? setter('') : f.frameStretch ? commit(() => {
      setPath(path, '');
      const bubble = getPath(frameOwner(path));
      if (bubble) clearFrameSettings(bubble);
    }) : f.trackStretch ? void removeTrack(path) : (f.commentStretch ? commit(() => {
      setPath(path, '');
      const comment = getPath(frameOwner(path));
      if (comment) clearCommentImageSettings(comment);
    }) : setField(path, '')) }, '移除'));
  }
  const slot = h('div', { class: `slot${warning ? ' warned' : ''}` }, assetThumb(asset, ref, f.icon), meta, actions);
  acceptDrop(slot, (files) => ingest(files[0], f, assign));
  return slot;
}

const TRACK_LAYOUT = 'progressBar.trackImage.layout';

/** 换轨道图：先看这张图该重复还是整条拉长，连同铺法一起写（撤销一次就都回去）；读不出来时按重复。 */
async function assignTrack(path: string, ref: string): Promise<void> {
  const p = project();
  const verdict = await trackVerdict(assetUrl(ref)).catch(() => null);
  const layout = getPath(TRACK_LAYOUT);
  // 第一张轨道图、铺法又没选过时看图定：两头都收口的整条图用单轨道，花边和半截图左右拼接。
  const single = hasTrackImages() || layout ? layersShown() : !!verdict && isWholeTrackImage(verdict);
  const dark = path.endsWith('Dark');
  const next = { name: path.substring(path.lastIndexOf('.') + 1), ref };
  const ends = single ? await endsFor(dark, next) : null;
  // 深色有自己的上层、下层沿用浅色时，换浅色下层也影响深色的两端。
  const night = single && !dark ? await refindEnds(true, next) : null;
  // 等图读完的工夫里换了别的主题包，就不写了。
  if (S.project !== p) return;
  commit(() => {
    setPath(path, ref);
    setPath(stretchPath(path), writeTrackStretch(verdict ? suggestedStretch(verdict) : null));
    setPath(TRACK_LAYOUT, single ? PROGRESS_LAYOUT_LAYERS : LAYOUT_SPLIT);
    // 换了图，原来的两端就不对了；左右拼接时先清掉，切到单轨道再重新找。
    setPath(endsPath(dark), writeTrackStretch(ends));
    if (night) setPath(endsPath(true), writeTrackStretch(night));
  });
}

/** 移除轨道图：铺法一起清掉；单轨道的两端没手动调过的话按剩下的图重新找。 */
async function removeTrack(path: string): Promise<void> {
  const p = project();
  const next = { name: path.substring(path.lastIndexOf('.') + 1), ref: '' };
  const found = await Promise.all([refindEnds(false, next), refindEnds(true, next)]);
  if (S.project !== p) return;
  commit(() => {
    setPath(path, '');
    setPath(stretchPath(path), '');
    found.forEach((ends, index) => { if (ends) setPath(endsPath(index === 1), writeTrackStretch(ends)); });
  });
}

/** 换铺法；第一次换到单轨道时顺便把两端找好。 */
async function setTrackLayout(path: string, layout: string): Promise<void> {
  const p = project();
  const found = await Promise.all([false, true].map((dark) =>
    layout === PROGRESS_LAYOUT_LAYERS && !getPath(endsPath(dark)) ? endsFor(dark) : null));
  if (S.project !== p) return;
  commit(() => {
    setPath(path, layout);
    found.forEach((ends, index) => { if (ends) setPath(endsPath(index === 1), writeTrackStretch(ends)); });
  });
}

/** 单轨道的“两端位置”：两层一起调，去过底色的图存成新素材。 */
function openEndsDialog(dark: boolean): void {
  const mode: Mode = dark ? 'dark' : 'light';
  const image = 'progressBar.trackImage';
  openTrackEnds(`两端位置${dark ? ' · 深色' : ''}`, dark, barPaper(mode),
    (draft, fraction) => themedBar(layeredLook({ ...(barLook(mode) as BarLook), trackFill: draft.upper, fillAspect: draft.aspect,
      trackRest: draft.lower }, draft.ends), 3, fraction),
    modal, (ends, cleared) => {
      const p = project();
      const changes: [string, string][] = [];
      for (const [bytes, name] of [[cleared.upper, dark ? 'fillDark' : 'fill'],
        [cleared.lower, dark && getPath(`${image}.restDark`) ? 'restDark' : 'rest']] as [Uint8Array | null, string][]) {
        if (!bytes) continue;
        const next = safeAssetPath(getPath(`${image}.${name}`).substring(7), 'png', (candidate) => p.assets.has(candidate));
        const made = makeAsset(next, bytes);
        if (typeof made === 'string') { toast(made, 'error'); return; }
        p.assets.set(next, made);
        changes.push([`${image}.${name}`, next]);
      }
      commit(() => {
        for (const [path, ref] of changes) setPath(path, ref);
        setPath(endsPath(dark), writeTrackStretch(ends));
      });
      toast(changes.length ? '两端已更新，底色已去掉' : '两端已更新');
    });
}

/** 对话框里跳转条小样的纸色、字色和强调色。 */
function barPaper(mode: Mode): string {
  const e = effective(mode);
  return `background:${cssColor(e.reader.backgroundColor)};--p-rtext:${cssColor(e.reader.textColor)};--p-accent:${cssColor(e.c.accentColor)}`;
}

/** 轨道图格子下面的一行概要，和铺法对不上时的提醒（要等图读完，读完再补上）。 */
function trackNotes(ref: string, path: string): HTMLElement {
  const asset = project().assets.get(ref);
  if (layersShown()) {
    const notes = path.includes('.fill') ? endsNotes(path.endsWith('Dark'), asset ? asset.width : 0) : h('div', { class: 'hint frame-summary' });
    trackVerdict(assetUrl(ref)).then((verdict) => {
      if (verdict.plainBackground) notes.append(h('div', { class: 'warnline' }, '图片不透明，四角会露出底色；点上层的“两端位置…”可以去掉'));
    }).catch(() => undefined);
    return notes;
  }
  const stretch = readTrackStretch(getPath(stretchPath(path)));
  const box = h('div', { class: 'hint frame-summary' }, trackSummary(stretch, asset ? asset.width : 0));
  const url = assetUrl(ref);
  if (url) {
    trackVerdict(url).then((verdict) => {
      const warning = trackWarning(stretch, verdict);
      if (warning) box.append(h('div', { class: 'warnline' }, warning));
    }).catch(() => undefined);
  }
  return box;
}

function openTrackDialog(ref: string, path: string, label: string): void {
  const mode: Mode = path.endsWith('Dark') ? 'dark' : 'light';
  const fill = path.includes('.fill');
  const paper = barPaper(mode);
  openTrackStretch(`${label} · ${ref.substring(7)}`,
    { url: assetUrl(ref), aspect: frameAspect(ref), stretch: readTrackStretch(getPath(stretchPath(path))) }, paper,
    (draft, fraction) => {
      const look = barLook(mode) as BarLook;
      return themedBar(fill ? { ...look, trackFill: draft.url, fillAspect: draft.aspect, fillStretch: draft.stretch } :
        { ...look, trackRest: draft.url, restAspect: draft.aspect, restStretch: draft.stretch }, 3, fraction);
    }, modal, (stretch, cleared) => {
      const p = project();
      let next = ref;
      if (cleared) {
        next = safeAssetPath(ref.substring(7), 'png', (candidate) => p.assets.has(candidate));
        const made = makeAsset(next, cleared);
        if (typeof made === 'string') { toast(made, 'error'); return; }
        p.assets.set(next, made);
      }
      commit(() => {
        setPath(path, next);
        setPath(stretchPath(path), writeTrackStretch(stretch));
      });
      toast(cleared ? '铺法已更新，底色已去掉' : '铺法已更新');
    });
}

/** 边框字段所在的那一节：bubble.frame → bubble，bubbleDark.frame → bubbleDark。 */
function frameOwner(path: string): string {
  return path.substring(0, path.lastIndexOf('.')) || 'bubble';
}

/** 边框格子下面的一行概要：两端、文字行、拉伸方式。 */
function frameSummary(ref: string, owner: string = 'bubble'): string {
  const bubble = getPath(owner) || {};
  const asset = project().assets.get(ref);
  const settings = frameSettingsOf(bubble, frameAspect(ref));
  const w = asset && asset.width ? asset.width : 0;
  const hh = asset && asset.height ? asset.height : 0;
  const { left, right, top, bottom } = settings.slice;
  const ends = w ? `左端 ${Math.round(left * w)} px · 右端 ${Math.round(right * w)} px` :
    `左端 ${Math.round(left * 100)}% · 右端 ${Math.round(right * 100)}%`;
  const band = hh ? `文字行 ${Math.round(top * hh)}–${Math.round((1 - bottom) * hh)} px` :
    `文字行占图高 ${Math.round((1 - top - bottom) * 100)}%`;
  return `拉伸：${ends} · ${band} · 中段${settings.round ? '平铺' : '拉伸'} · ${settings.cut ? '断开平切' : '每行两端'} · ` +
    `${settings.tint ? '染成底色' : '原色'}${settings.touched ? '' : '（默认位置）'}`;
}

/** 段评气泡图格子下面的一行概要：两端、文字区、中段、换行与颜色。owner 是 light/dark.commentBubble。 */
function commentSummary(ref: string, owner: string): string {
  const settings = commentImageSettingsOf(getPath(owner), frameAspect(ref));
  const asset = project().assets.get(ref);
  const w = asset && asset.width ? asset.width : 0;
  const pct = (v: number): string => `${Math.round(v * 100)}%`;
  const ends = w ? `左端 ${Math.round(settings.slice.left * w)} px · 右端 ${Math.round(settings.slice.right * w)} px` :
    `左端 ${pct(settings.slice.left)} · 右端 ${pct(settings.slice.right)}`;
  return `${ends} · 文字区占图高 ${pct(1 - settings.text.top - settings.text.bottom)} · 中段${settings.round ? '平铺' : '拉伸'} · ` +
    `${settings.full ? '折行画整图' : '折行裁掉尾巴'} · ${settings.tint ? '染成底色' : '原色'}${settings.touched ? '' : '（默认位置）'}`;
}

function openCommentDialog(ref: string, owner: string): void {
  const mode: Mode = owner.startsWith('dark') ? 'dark' : 'light';
  const e = effective(mode);
  const fill = e.comment.fill || e.e.color;
  const text = e.comment.text || e.e.textColor;
  openCommentStretch(ref, getPath(owner) || {}, {
    paper: e.reader.backgroundColor, ink: e.reader.textColor, text, fill, label: mode === 'dark' ? '深色 · ' : '浅色 · '
  }, modal, (settings) => {
    commit(() => {
      const comment = getPath(owner);
      if (comment && comment.image === ref) writeCommentImageSettings(comment, settings);
      else if (!comment) { setPath(`${owner}.image`, ref); writeCommentImageSettings(getPath(owner), settings); }
    });
    toast('文字区与拉伸线已更新');
  });
}

/** owner 是边框所在的那一节（bubble 或 bubbleDark）；深色那张按深色的强调配色预览。 */
function openFrameDialog(ref: string, owner: string = 'bubble'): void {
  const e = effective(owner === 'bubbleDark' || owner === 'titleBubbleDark' ? 'dark' : S.ui.mode).e;
  openFrameStretch(ref, getPath(owner) || {}, { text: e.textColor, bubble: e.color }, modal, (settings) => {
    commit(() => {
      const bubble = getPath(owner);
      if (bubble && bubble.frame === ref) writeFrameSettings(bubble, settings);
      else if (!bubble) { setPath(`${owner}.frame`, ref); writeFrameSettings(getPath(owner), settings); }
    });
    toast('边框拉伸区域已更新');
  });
}

function renderCovers(f: Field): HTMLElement {
  // 浅色（默认）那套 book.covers 和深色那套 book.coversDark 共用这一个格子列表。
  const listPath = f.k as string;
  const covers: string[] = (getPath(listPath) || []) as string[];
  const grid = h('div', { class: 'covers' });
  covers.forEach((ref, i) => {
    const asset = project().assets.get(ref);
    const warning = asset ? sizeWarning(f, asset) : '缺失';
    const move = (delta: number): void => commit(() => {
      const list = getPath(listPath) as string[];
      const [item] = list.splice(i, 1);
      list.splice(i + delta, 0, item);
    });
    grid.append(h('div', { class: `c${warning ? ' warned' : ''}`, title: `${ref.substring(7)}${warning ? `：${warning}` : ''}` },
      asset ? h('img', { src: assetUrl(ref), alt: `封面 ${i + 1}` }) : null,
      h('div', { class: 'c-acts' },
        i > 0 ? h('button', { onclick: () => move(-1), 'aria-label': '前移' }, '‹') : null,
        i < covers.length - 1 ? h('button', { onclick: () => move(1), 'aria-label': '后移' }, '›') : null,
        asset && warning ? h('button', { onclick: () => cropAsset(ref, f.target as [number, number]), title: '裁成 450×660' }, '裁') : null,
        h('button', { onclick: () => commit(() => (getPath(listPath) as string[]).splice(i, 1)), 'aria-label': '移除' }, '×'))));
  });
  const addCovers = (files: File[]): void => {
    const room = MAX_COVERS - ((getPath(listPath) || []) as string[]).length;
    ingestMany(files.slice(0, room), { kinds: ['image'], target: f.target }, (refs) => commit(() => {
      if (!Array.isArray(getPath(listPath))) setPath(listPath, []);
      (getPath(listPath) as string[]).push(...refs);
    }));
  };
  if (covers.length < MAX_COVERS) {
    const add = h('button', { class: 'c add', title: '添加封面（可多选）', onclick: () => pickFiles(['image'], true, addCovers) }, '+');
    grid.append(add);
  }
  acceptDrop(grid, addCovers);
  return h('div', { class: 'covers-wrap' }, grid,
    h('div', { class: 'hint' }, `${covers.length}/${MAX_COVERS} 张 · 可以一次拖入多张 · ‹ › 调整顺序`),
    f.hint ? h('div', { class: 'hint' }, f.hint) : null);
}

const ORNAMENT_IMAGE_FIELD: Field = { label: '图片', kinds: ['image'], spec: '透明底 PNG / WebP，四周别留太多透明边' };
const ORNAMENT_DARK_FIELD: Field = { label: '深色图（可选）', kinds: ['image'], spec: '深色模式换这张；空着时沿用上面那张' };
const ORNAMENT_EFFECTS: [string, string][] = [['sway', '轻轻晃'], ['hop', '弹一下'], ['none', '不动']];

/** 书柜摆件（shelfOrnaments.items）：每件一张位图、可选深色图、名字、高度、点按动效、深色调暗。 */
function renderOrnaments(f: Field): HTMLElement {
  const listPath = f.k as string;
  const items: any[] = (getPath(listPath) || []) as any[];
  const box = h('div', { class: 'ornaments' });
  const list = (): any[] => {
    if (!Array.isArray(getPath(listPath))) setPath(listPath, []);
    return getPath(listPath) as any[];
  };
  items.forEach((item, i) => {
    const set = (key: string, value: any): void => commit(() => { list()[i][key] = value; });
    const height = typeof item.height === 'number' ? item.height : SHELF_ORNAMENT_DEFAULT_HEIGHT;
    const out = h('output', {}, String(height));
    box.append(h('div', { class: 'ornament' },
      h('div', { class: 'orn-head' },
        h('input', { type: 'text', maxlength: 8, value: item.name || '', placeholder: `摆件 ${i + 1}（名字，最多 8 个字）`,
          spellcheck: 'false', 'aria-label': `第 ${i + 1} 件摆件的名字`,
          onchange: (event: Event) => set('name', (event.target as HTMLInputElement).value.trim()) }),
        i > 0 ? h('button', { 'aria-label': '前移', onclick: () => commit(() => { const l = list(); l.splice(i - 1, 0, l.splice(i, 1)[0]); }) }, '‹') : null,
        i < items.length - 1 ? h('button', { 'aria-label': '后移', onclick: () => commit(() => { const l = list(); l.splice(i + 1, 0, l.splice(i, 1)[0]); }) }, '›') : null,
        h('button', { 'aria-label': '删除这件', onclick: () => commit(() => { list().splice(i, 1); }) }, '×')),
      renderSlot(ORNAMENT_IMAGE_FIELD, `${listPath}.${i}.image`, item.image || '', `f-ornament-${i}`, (ref: string) => set('image', ref)),
      renderSlot(ORNAMENT_DARK_FIELD, `${listPath}.${i}.imageDark`, item.imageDark || '', `f-ornament-${i}-dark`,
        (ref: string) => set('imageDark', ref)),
      h('div', { class: 'orn-row' },
        h('span', {}, '高度'),
        h('input', { type: 'range', min: SHELF_ORNAMENT_MIN_HEIGHT, max: SHELF_ORNAMENT_MAX_HEIGHT, step: 1, value: height,
          'aria-label': `第 ${i + 1} 件摆件的高度`,
          oninput: (event: Event) => { out.textContent = (event.target as HTMLInputElement).value; },
          onchange: (event: Event) => set('height', +(event.target as HTMLInputElement).value) }),
        out),
      h('div', { class: 'orn-row' },
        h('span', {}, '点一下'),
        h('select', { onchange: (event: Event) => set('effect', (event.target as HTMLSelectElement).value) },
          ...ORNAMENT_EFFECTS.map(([v, label]) => h('option', { value: v, selected: (item.effect || 'sway') === v }, label))),
        h('label', { class: 'orn-check' },
          h('input', { type: 'checkbox', checked: item.dimInDark !== false,
            onchange: (event: Event) => set('dimInDark', (event.target as HTMLInputElement).checked) }),
          '深色模式调暗'))));
  });
  const addOrnaments = (files: File[]): void => {
    const room = SHELF_ORNAMENT_MAX - list().length;
    ingestMany(files.slice(0, room), { kinds: ['image'] }, (refs) => commit(() => {
      const l = list();
      for (const ref of refs) {
        let n = l.length + 1;
        while (l.some((other) => other && other.id === `o${n}`)) n++;
        l.push({ id: `o${n}`, name: '', image: ref, height: SHELF_ORNAMENT_DEFAULT_HEIGHT, effect: 'sway', dimInDark: true });
      }
    }));
  };
  if (items.length < SHELF_ORNAMENT_MAX) {
    box.append(h('button', { class: 'tb', onclick: () => pickFiles(['image'], true, addOrnaments) }, '添加摆件…'));
  }
  acceptDrop(box, addOrnaments);
  return h('div', { class: 'covers-wrap' }, box,
    h('div', { class: 'hint' }, `${items.length}/${SHELF_ORNAMENT_MAX} 件 · 可以一次拖入多张`),
    f.hint ? h('div', { class: 'hint' }, f.hint) : null);
}

/** 应用导出的方案包里保留的 settings / layout / emphasis / fonts：只读展示，可以整节移除。 */
function renderPreserved(): HTMLElement {
  const p = project();
  const box = h('div', { class: 'preserved' });
  const rows: [string, string, () => void][] = [];
  if (p.settings) {
    const sources = ['customLightSources', 'customDarkSources'].map((k) => p.settings[k]).filter(Boolean);
    const from = new Set<string>();
    for (const src of sources) for (const v of Object.values(src)) if (typeof v === 'string' && v) from.add(v === 'pack:self' ? '本包' : themeName(v));
    rows.push(['方案设置', `部件来源：${from.size ? [...from].join('、') : '默认'}`, () => { p.settings = null; }]);
  }
  if (p.layout) rows.push(['阅读排版', `${Object.keys(p.layout).length} 项（字号 ${p.layout.fontSize ?? '默认'}）`, () => { p.layout = null; }]);
  if (p.emphasis) rows.push(['强调规则', `${p.emphasis.rules.length} 条，${p.emphasis.enabled ? '开启' : '关闭'}`, () => { p.emphasis = null; }]);
  if (p.fonts.length) rows.push(['字体绑定', p.fonts.map((f) => f.name || f.family).join('、'), () => { p.fonts = []; }]);
  if (!rows.length) {
    box.append(h('div', { class: 'note' }, '没有。打开应用导出的方案包时，这里会列出它的方案设置、阅读排版、强调规则和字体，导出时原样写回。'));
    return box;
  }
  for (const [title, detail, remove] of rows) {
    box.append(h('div', { class: 'prow' }, h('div', {}, h('b', {}, title), h('span', {}, detail)),
      h('button', { class: 'tb small', onclick: () => commit(remove) }, '移除')));
  }
  if (p.manifest.credits) {
    box.append(h('div', { class: 'note' }, `混搭自「${p.manifest.credits.name}」${p.manifest.credits.author ? `（${p.manifest.credits.author}）` : ''}，导出时保留署名。`));
  }
  return box;
}

function renderAssetLibrary(): HTMLElement {
  const p = project();
  const used = new Set(usedAssetPaths(p));
  const users = new Map<string, string[]>();
  for (const { field, section: s } of assetFields()) {
    if (!field.k) continue;
    for (const m of (field.k.includes('{m}') ? ['light', 'dark'] : ['']) as (Mode | '')[]) {
      const v = getPath(m ? mp(field.k, m) : field.k);
      for (const ref of (Array.isArray(v) ? v : [v]) as string[]) {
        if (!ref) continue;
        const label = `${s.name}${field.label ? `·${field.label}` : ''}${m ? `（${MODE_LABEL[m]}）` : ''}`;
        users.set(ref, [...(users.get(ref) || []), label]);
      }
    }
  }
  ((getPath('shelfOrnaments.items') || []) as any[]).forEach((item, i) => {
    for (const [key, suffix] of [['image', ''], ['imageDark', '（深色）']]) {
      const ref = item && item[key];
      if (ref) users.set(ref, [...(users.get(ref) || []), `书籍素材·书柜摆件 ${i + 1}${suffix}`]);
    }
  });
  let total = 0;
  for (const ref of used) total += p.assets.get(ref)?.bytes.length || 0;
  const list = h('div', { class: 'group' });
  list.append(h('div', { class: 'note' }, `${p.assets.size} 个素材，导出 ${used.size} 个，约 ${formatSize(total)}（上限 48 个、80 MB）。`));
  for (const asset of [...p.assets.values()].sort((a, b) => a.path.localeCompare(b.path))) {
    const who = users.get(asset.path);
    list.append(h('div', { class: 'slot' }, assetThumb(asset, asset.path),
      h('div', { class: 'meta' }, h('b', {}, asset.path.substring(7)),
        `${KIND_LABEL[asset.kind]} · ${asset.width ? `${asset.width}×${asset.height} · ` : ''}${formatSize(asset.bytes.length)}`,
        h('span', { class: who ? 'uses' : 'warnline' }, who ? who.join('、') : (used.has(asset.path) ? '方案设置引用' : '没被引用，导出时不会打进包'))),
      h('div', { class: 'acts' }, h('button', { onclick: () => commit(() => { p.assets.delete(asset.path); }) }, '删除'))));
  }
  const add = h('button', { class: 'tb', onclick: () => pickFiles(['image', 'vector', 'font'], true, (files) => ingestMany(files, { kinds: ['image', 'vector', 'font'] }, () => render())) }, '添加素材…');
  list.append(add);
  acceptDrop(list, (files) => ingestMany(files, { kinds: ['image', 'vector', 'font'] }, () => render()));
  return list;
}

function copyMode(from: Mode): void {
  const s = section(S.ui.section);
  commit(() => {
    for (const f of s.fields) {
      if (!f.k || !f.k.includes('{m}')) continue;
      const v = getPath(mp(f.k, from));
      if (v !== undefined && v !== '') setPath(mp(f.k), structuredClone(v));
    }
  });
  toast(`已把${MODE_LABEL[from]}的${s.name}复制过来`);
}

function generateDark(): void {
  const light = effective('light');
  const draft = darkDraft({
    colors: light.c,
    reader: { backgroundColor: light.reader.backgroundColor, textColor: light.reader.textColor, subTextColor: light.reader.subTextColor, contentTone: 'light' },
    emphasis: { color: light.e.color, textColor: light.e.textColor }
  });
  commit(() => {
    for (const group of ['colors', 'reader', 'emphasis']) {
      for (const [key, value] of Object.entries(draft[group])) setPath(`dark.${group}.${key}`, value);
    }
  });
  toast('已生成深色初稿：界面配色、阅读颜色与强调色');
}

// ---- 上传素材 ----

function pickFiles(kinds: string[], multiple: boolean, done: (files: File[]) => void): void {
  const input = h('input', { type: 'file', multiple: multiple || null }) as HTMLInputElement;
  const accept: Record<string, string> = { image: '.png,.jpg,.jpeg,.webp,.gif,.bmp', vector: '.svg', font: '.ttf,.otf,.ttc' };
  // 手机的文件选择框常认不出 .svg、.ttf，按后缀过滤会把文件变灰；触屏上只给纯图片槽位限定 image/*，读进来后再认格式。
  if (!touchMq.matches) input.accept = kinds.map((k) => accept[k]).join(',');
  else if (kinds.length === 1 && kinds[0] === 'image') input.accept = 'image/*';
  input.onchange = () => { if (input.files && input.files.length) done([...input.files]); };
  input.click();
}

function acceptDrop(el: HTMLElement, done: (files: File[]) => void): void {
  el.addEventListener('dragover', (event) => { event.preventDefault(); event.stopPropagation(); el.classList.add('drag'); });
  el.addEventListener('dragleave', () => el.classList.remove('drag'));
  el.addEventListener('drop', (event) => {
    event.preventDefault();
    event.stopPropagation();
    el.classList.remove('drag');
    const files = event.dataTransfer ? [...event.dataTransfer.files] : [];
    if (files.length) done(files);
  });
}

/** 读文件、认格式、查 SVG、规整文件名后放进素材库；同内容的文件只存一份。 */
async function addAsset(file: File, kinds: string[]): Promise<string | null> {
  const p = project();
  const bytes = new Uint8Array(await file.arrayBuffer());
  for (const existing of p.assets.values()) {
    if (existing.bytes.length === bytes.length && existing.bytes.every((b, i) => b === bytes[i])) return existing.path;
  }
  const probe = makeAsset('assets/probe', bytes);
  if (typeof probe === 'string') {
    toast(`${file.name}：${probe}`, 'error');
    return null;
  }
  if (!kinds.includes(probe.kind)) {
    toast(`${file.name} 是${KIND_LABEL[probe.kind]}，这里需要${kinds.map((k) => KIND_LABEL[k]).join('或')}`, 'error');
    return null;
  }
  const path = safeAssetPath(file.name, probe.ext, (candidate) => p.assets.has(candidate));
  probe.path = path;
  p.assets.set(path, probe);
  // 只进素材库、还没用到的素材也要进草稿。
  markDirty();
  return path;
}

async function ingest(file: File, f: { kinds?: string[]; target?: [number, number] }, done: (ref: string) => void): Promise<void> {
  const ref = await addAsset(file, f.kinds || []);
  if (!ref) return;
  done(ref);
  toast(`已添加 ${ref.substring(7)}`);
}

async function ingestMany(files: File[], f: { kinds?: string[]; target?: [number, number] }, done: (refs: string[]) => void): Promise<void> {
  const refs: string[] = [];
  for (const file of files) {
    const ref = await addAsset(file, f.kinds || []);
    if (ref) refs.push(ref);
  }
  if (refs.length) {
    done(refs);
    toast(`已添加 ${refs.length} 个素材`);
  }
}

/** 居中裁到目标比例并缩放到规格尺寸，原样式编码（GIF、BMP 转 PNG）。引用路径不变或随扩展名改名。 */
async function cropAsset(ref: string, target: [number, number]): Promise<void> {
  const p = project();
  const asset = p.assets.get(ref);
  if (!asset) return;
  try {
    const bitmap = await createImageBitmap(new Blob([asset.bytes as BlobPart]));
    const ratio = target[0] / target[1];
    let sw = bitmap.width;
    let sh = bitmap.height;
    if (sw / sh > ratio) sw = Math.round(sh * ratio); else sh = Math.round(sw / ratio);
    const canvas = document.createElement('canvas');
    canvas.width = target[0];
    canvas.height = target[1];
    const ctx = canvas.getContext('2d') as CanvasRenderingContext2D;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(bitmap, (bitmap.width - sw) / 2, (bitmap.height - sh) / 2, sw, sh, 0, 0, target[0], target[1]);
    const ext = asset.ext === 'jpg' || asset.ext === 'webp' ? asset.ext : 'png';
    const mime = ext === 'jpg' ? 'image/jpeg' : `image/${ext}`;
    const blob: Blob = await new Promise((resolve, reject) => canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('编码失败'))), mime, 0.92));
    const bytes = new Uint8Array(await blob.arrayBuffer());
    const newPath = ext === asset.ext ? ref : safeAssetPath(ref.substring(7), ext, (c) => p.assets.has(c));
    const made = makeAsset(newPath, bytes);
    if (typeof made === 'string') throw new Error(made);
    commit(() => {
      p.assets.delete(ref);
      p.assets.set(newPath, made);
      if (newPath !== ref) {
        const swap = (v: any): any => (v === ref ? newPath : Array.isArray(v) ? v.map(swap) : v && typeof v === 'object' ? (Object.keys(v).forEach((k) => { v[k] = swap(v[k]); }), v) : v);
        swap(p.parts);
      }
    });
    toast(`已裁成 ${target[0]}×${target[1]}`);
  } catch (error) {
    toast(`裁剪失败：${(error as Error).message}`, 'error');
  }
}

function pickFromLibrary(list: EditorAsset[], done: (ref: string) => void): void {
  const close = modal('从素材库选择', h('div', { class: 'choice lib' }, ...list.map((asset) => h('button', {
    onclick: () => { close(); done(asset.path); }
  }, asset.kind === 'font' ? h('b', { class: 'font-thumb' }, 'Aa') : h('img', { src: assetUrl(asset.path), alt: '' }), h('span', {}, asset.path.substring(7))))),
  [['取消', () => close()]]);
}

// ---- 对话框 ----

function modal(title: string, body: HTMLElement, buttons: [string, () => void, boolean?][]): () => void {
  const dialog = h('dialog', { class: 'dlg' }) as HTMLDialogElement;
  const close = (): void => { dialog.close(); dialog.remove(); };
  dialog.append(h('header', {}, h('h3', {}, title)), h('div', { class: 'content' }, body),
    h('footer', {}, ...buttons.map(([label, action, primary]) => h('button', { class: `tb${primary ? ' primary' : ''}`, onclick: action }, label))));
  dialog.addEventListener('cancel', (event) => { event.preventDefault(); close(); });
  document.body.append(dialog);
  dialog.showModal();
  return close;
}

function confirmDiscard(): Promise<boolean> {
  if (!S.project || !S.doc.dirty) return Promise.resolve(true);
  return new Promise((resolve) => {
    const close = modal('有未保存的更改', h('p', {}, '当前主题还没保存，继续会丢掉这些更改。'), [
      ['取消', () => { close(); resolve(false); }],
      ['不保存，继续', () => { close(); resolve(true); }, true]
    ]);
  });
}

// ---- 打开、保存、导出 ----

function setProject(p: EditorProject, doc: Partial<typeof S.doc>): void {
  S.project = p;
  S.doc = { filePath: null, fileName: '', dirty: false, problems: [], ...doc };
  undoStack.length = 0;
  redoStack.length = 0;
  strict = null;
  // 刚打开或刚从草稿恢复：草稿里已经是这份内容。
  draftRevision = revision;
  S.ui.section = 'meta';
  S.ui.screen = 'card';
  api.setDirty(S.doc.dirty);
  setDrawer(false);
  setPane('stage');
  showEditor();
  render();
}

async function openTarget(target: OpenedTarget): Promise<void> {
  let files: FileMap;
  if (target.kind === 'folder') files = new Map(target.files || []);
  else files = readZip(target.bytes as Uint8Array);
  const { project: p, problems } = await loadProject(files);
  // 只有严格通过的格式 2 包才允许 Ctrl+S 直接覆盖；应用导出的格式 1 包和文件夹走另存为，原文件不动。
  const overwrite = target.kind === 'zip' && !problems.length && p.sourceFormatVersion >= 2;
  setProject(p, { filePath: overwrite ? target.path : null, fileName: target.name, problems });
  if (problems.length) toast(`已打开，但有问题要修：${problems[0]}`, 'error');
  else if (p.sourceFormatVersion < 2) toast('这是应用导出的旧格式方案包，保存时会另存为格式 2');
  else toast(`已打开 ${target.name}`);
}

async function openFromDialog(folder: boolean): Promise<void> {
  if (!(await confirmDiscard())) return;
  try {
    const target = await call(api.openDialog(folder));
    if (target) await openTarget(target);
  } catch (error) {
    toast(`打不开：${(error as Error).message}`, 'error');
  }
}

async function openPath(path: string): Promise<void> {
  if (!(await confirmDiscard())) return;
  try {
    await openTarget(await call(api.openPath(path)));
  } catch (error) {
    toast(`打不开：${(error as Error).message}`, 'error');
  }
}

async function openDroppedFile(file: File): Promise<void> {
  if (!(await confirmDiscard())) return;
  try {
    await openTarget({ path: '', name: file.name, kind: 'zip', bytes: new Uint8Array(await file.arrayBuffer()) });
  } catch (error) {
    toast(`打不开：${(error as Error).message}`, 'error');
  }
}

function packageFileName(): string {
  const name = (project().manifest.name || '主题').replace(/[\\/:*?"<>|]/g, '_').trim() || '主题';
  return `${name}.qytheme`;
}

async function save(saveAs: boolean, how?: 'share' | 'download'): Promise<void> {
  if (!S.project) return;
  if (allIssues().some((i) => i.level === 'error')) {
    toast('还有错误没改完，先看底部的问题条', 'error');
    return;
  }
  try {
    const zip = await exportZip(project());
    const path = await call(api.saveFile(saveAs ? null : S.doc.filePath, packageFileName(), zip, how));
    if (!path) return;
    S.doc.filePath = path;
    S.doc.fileName = path.split(/[\\/]/).pop() || path;
    S.doc.dirty = false;
    S.doc.problems = [];
    project().sourceFormatVersion = 2;
    api.setDirty(false);
    if (draftTask) await draftTask;
    await call(api.clearDraft());
    draftRevision = revision;
    render();
    toast(`${isWeb ? (how === 'share' ? '已分享' : '已下载') : '已保存'} ${S.doc.fileName}（${formatSize(zip.length)}）`);
  } catch (error) {
    toast(`保存失败：${(error as Error).message}`, 'error');
  }
}

async function showExport(): Promise<void> {
  let files: FileMap;
  try {
    files = await exportFiles(project());
  } catch (error) {
    toast(`不能导出：${(error as Error).message}`, 'error');
    return;
  }
  const names = [...files.keys()].filter((n) => n.startsWith('assets/')).sort();
  const total = [...files.values()].reduce((sum, b) => sum + b.length, 0);
  const tree = [`${packageFileName()}`, '├── manifest.json', '├── theme.json', `└── assets/${names.length ? '' : '（空）'}`,
    ...names.map((n, i) => `    ${i === names.length - 1 ? '└──' : '├──'} ${n.substring(7).padEnd(26)} ${formatSize(files.get(n)!.length).padStart(8)}`)].join('\n');
  const manifest = new TextDecoder().decode(files.get('manifest.json'));
  const theme = new TextDecoder().decode(files.get('theme.json'));
  const pre = h('pre', { class: 'json' });
  const tabs = h('div', { class: 'seg' });
  const show = (which: 'm' | 't'): void => {
    pre.textContent = which === 'm' ? manifest : theme;
    tabs.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', (b as HTMLElement).dataset.w === which ? 'true' : 'false'));
  };
  tabs.append(h('button', { 'data-w': 'm', onclick: () => show('m') }, 'manifest.json'), h('button', { 'data-w': 't', onclick: () => show('t') }, 'theme.json'));
  show('t');
  const requires = JSON.parse(manifest).requires.join('、');
  const body = h('div', { class: 'cols' },
    h('div', { class: 'side' }, h('div', { class: 'tree' }, tree),
      h('div', { class: 'note' }, `${names.length} 个素材 · 解压后约 ${formatSize(total)}`, h('br'), `requires：${requires}`, h('br'), '已用应用的格式层解码一遍：通过')),
    h('div', { class: 'main' }, tabs, pre));
  const buttons: [string, () => void, boolean?][] = isWeb ? [
    ['取消', () => close()],
    ...(canShareFiles() ? [['分享…', async () => { close(); await save(true, 'share'); }] as [string, () => void]] : []),
    ['下载 .qytheme', async () => { close(); await save(true, 'download'); }, true]
  ] : [
    ['取消', () => close()],
    ['导出为文件夹…', async () => { close(); await exportFolder(files); }],
    ['另存为 .qytheme…', async () => { close(); await save(true); }, true]
  ];
  const close = modal('导出主题包', body, buttons);
}

/** 浏览器能否把文件交给系统分享面板（手机上可直接存到文件管理或发给别人）。 */
function canShareFiles(): boolean {
  try {
    return touchMq.matches && typeof navigator.canShare === 'function' &&
      navigator.canShare({ files: [new File([new Uint8Array(1)], 'a.qytheme', { type: 'application/zip' })] });
  } catch (_) {
    return false;
  }
}

/** 窄屏标题栏放不下的操作。 */
function showMoreMenu(): void {
  const item = (title: string, desc: string, action: () => void): HTMLElement =>
    h('button', { onclick: () => { close(); action(); } }, h('b', {}, title), h('span', {}, desc));
  const close = modal('更多', h('div', { class: 'menu-list' },
    item('新建主题', '选一个内置主题作基底', () => newDocument()),
    item('打开主题包…', '.qytheme 或 .zip', () => openFromDialog(false)),
    isWeb ? null : item('保存', '写回当前主题包', () => save(false)),
    item('导出主题包…', '查看包内容后下载或分享', () => showExport()),
    item('导出截图', '所有画面的浅色、深色预览拼成一张图', () => exportScreenshots())),
  [['关闭', () => close()]]);
}

async function exportFolder(prepared?: FileMap): Promise<void> {
  try {
    const files = prepared || await exportFiles(project());
    const name = packageFileName().replace(/\.qytheme$/, '');
    const dir = await call(api.exportFolder(name, [...files.entries()]));
    if (dir) toast(`已导出到 ${dir}`);
  } catch (error) {
    toast(`导出失败：${(error as Error).message}`, 'error');
  }
}

let shooting = false;

/** 一键导出所有画面的预览截图，拼成一张 PNG。 */
async function exportScreenshots(): Promise<void> {
  if (!S.project || shooting) return;
  shooting = true;
  const button = $('#btn-shots') as HTMLButtonElement;
  button.disabled = true;
  try {
    const board = await exportScreenshotBoard((done, total) => {
      button.textContent = `截图 ${done}/${total}`;
      // 窄屏从“更多”菜单进来，标题栏按钮是隐藏的，进度改用提示条。
      if (narrowMq.matches) toast(`正在截图 ${done}/${total}`);
    });
    const name = `${packageFileName().replace(/\.qytheme$/, '')}-预览.png`;
    const path = await call(api.saveImage(name, board.bytes));
    if (path) toast(`${isWeb ? '已下载' : '已保存'} ${path.split(/[\\/]/).pop()}（${board.width} × ${board.height}，${formatSize(board.bytes.length)}）`);
  } catch (error) {
    toast(`截图失败：${(error as Error).message}`, 'error');
  } finally {
    shooting = false;
    button.disabled = false;
    button.textContent = '导出截图';
  }
}

async function newDocument(): Promise<void> {
  if (!(await confirmDiscard())) return;
  const select = h('select', { id: 'new-base' }) as HTMLSelectElement;
  const fillBases = (): void => {
    const keep = select.value;
    select.replaceChildren(...baseThemeOptions().map(([id, label]) => h('option', { value: id, selected: id === keep }, label)));
  };
  fillBases();
  const target = h('select', { id: 'new-target' }) as HTMLSelectElement;
  renderTargetSelect(target, fillBases);
  const name = h('input', { id: 'new-name', type: 'text', maxlength: 24, placeholder: '例如：夜花园' }) as HTMLInputElement;
  const create = (): void => {
    close();
    const p = newProject(select.value);
    p.manifest.name = name.value.trim();
    setProject(p, { fileName: '' });
  };
  const close = modal('新建主题', h('div', { class: 'form' },
    h('div', { class: 'f' }, h('label', { for: 'new-name' }, '名称'), name),
    h('div', { class: 'f' }, h('label', { for: 'new-target' }, '目标应用'), target),
    h('div', { class: 'f' }, h('label', { for: 'new-base' }, '基底主题'), select),
    h('div', { class: 'note' }, '所有部件先沿用基底主题，你改哪个部件就只有哪个部件进包。预览只显示基底主题的配色，它的图片在应用里才看得到。')),
  [['取消', () => close()], ['创建', create, true]]);
  name.focus();
}

// ---- 草稿 ----

/** 正在存的草稿；正式保存要等它写完再删草稿，否则晚到的写入会留下一份过期草稿。 */
let draftTask: Promise<void> | null = null;

function saveDraft(): Promise<void> {
  if (!draftTask) draftTask = writeDraft().finally(() => { draftTask = null; });
  return draftTask;
}

/**
 * 有改动且和上次草稿不同时才存。文件清单当场取（之后的编辑不会混进这一份），打包在后台线程，
 * 打完时如果已经正式保存或换了工程就作废。
 */
async function writeDraft(): Promise<void> {
  if (!S.project || !S.doc.dirty || draftRevision === revision) return;
  const p = S.project;
  const at = revision;
  try {
    const bytes = await zipDraft(draftFiles(p, { fileName: S.doc.fileName, filePath: S.doc.filePath, time: Date.now() }));
    if (S.project !== p || !S.doc.dirty) return;
    await call(api.saveDraft(bytes));
    draftRevision = at;
  } catch (_) {
    // 草稿只是兜底，写不进去不打扰编辑。
  }
}

// ---- 欢迎页 ----

function showEditor(): void {
  $('#welcome').hidden = true;
  $('#editor').hidden = false;
}

async function showWelcome(): Promise<void> {
  $('#editor').hidden = true;
  const box = $('#welcome');
  box.hidden = false;
  const actions = h('div', { class: 'choice' },
    h('button', { onclick: () => newDocument() }, h('b', {}, '新建主题'), h('span', {}, '选一个内置主题作基底，从配色开始改')),
    h('button', { onclick: () => openFromDialog(false) }, h('b', {}, '打开主题包…'), h('span', {}, '.qytheme 或 .zip，应用导出的和手写的都行')),
    isWeb ? null : h('button', { onclick: () => openFromDialog(true) }, h('b', {}, '打开主题文件夹…'), h('span', {}, '含 manifest.json、theme.json 和 assets/ 的文件夹')));
  const body = h('div', { class: 'welcome-inner' },
    h('h1', {}, '轻页主题编辑器'),
    h('p', { class: 'lead' }, '为开源轻页和万象轻页制作 .qytheme 主题包：上传素材、调配色，浅色和深色同时预览，导出后在手机上导入即可使用。两个应用的包格式一样，新建时选好给哪个应用用（也可以两者通用）。'),
    actions,
    isWeb ? h('p', { class: 'lead small' }, '网页版：文件只在这台设备上处理，不会上传；没导出的编辑会自动存成草稿。') : null);
  try {
    const draft = await call(api.loadDraft());
    if (draft) {
      const { project: p, meta } = deserializeDraft(draft);
      const when = meta && meta.time ? new Date(meta.time).toLocaleString() : '';
      body.append(h('div', { class: 'draft' }, h('div', {}, h('b', {}, '有一份没保存的编辑'), h('span', {}, `${p.manifest.name || meta.fileName || '未命名主题'}${when ? ` · ${when}` : ''}`)),
        h('button', { class: 'tb primary', onclick: () => setProject(p, { fileName: meta.fileName || '', filePath: meta.filePath || null, dirty: true }) }, '恢复'),
        h('button', { class: 'tb', onclick: async () => { await call(api.clearDraft()); showWelcome(); } }, '丢弃')));
    }
  } catch (_) {
    // 草稿损坏时当作没有。
  }
  try {
    const recent = (await call(api.recent())).filter((r) => r.exists);
    if (recent.length) {
      body.append(h('h4', {}, '最近打开'), h('ul', { class: 'recent-list' }, ...recent.map((r) => h('li', {},
        h('button', { onclick: () => openPath(r.path) }, h('b', {}, r.name), h('span', {}, r.path))))));
    }
  } catch (_) {
    // 没有最近记录。
  }
  box.replaceChildren(body);
}

// ---- 启动 ----

function bindChrome(): void {
  $('#btn-new').onclick = () => newDocument();
  $('#btn-open').onclick = () => openFromDialog(false);
  $('#btn-open-folder').onclick = () => openFromDialog(true);
  $('#btn-undo').onclick = () => undo(undoStack, redoStack);
  $('#btn-redo').onclick = () => undo(redoStack, undoStack);
  $('#btn-save').onclick = () => save(false);
  $('#btn-folder').onclick = () => exportFolder();
  $('#btn-export').onclick = () => showExport();
  $('#btn-shots').onclick = () => exportScreenshots();
  $('#btn-more').onclick = () => showMoreMenu();
  $('#btn-parts').onclick = () => setDrawer(!$('#body').classList.contains('nav-open'));
  $('#scrim').onclick = () => setDrawer(false);
  $('#mtabs').addEventListener('click', (event) => {
    const b = (event.target as HTMLElement).closest('button') as HTMLElement | null;
    if (b && b.dataset.p) setPane(b.dataset.p as Pane);
  });
  // 窄屏问题条默认一行，点概要展开或收起。
  $('#issues').addEventListener('click', (event) => {
    if (!narrowMq.matches || (event.target as HTMLElement).closest('li')) return;
    $('#issues').classList.toggle('open');
  });
  const relayout = (): void => { setDrawer(false); if (S.project) renderPreview(); };
  narrowMq.addEventListener('change', relayout);
  midMq.addEventListener('change', relayout);
  $('#layout-seg').addEventListener('click', (event) => {
    const b = (event.target as HTMLElement).closest('button') as HTMLElement | null;
    if (b && b.dataset.l) {
      S.ui.layout = b.dataset.l as 'both' | 'one';
      renderPreview();
    }
  });
  document.addEventListener('keydown', (event) => {
    if (!(event.ctrlKey || event.metaKey) || document.querySelector('dialog[open]')) return;
    const key = event.key.toLowerCase();
    const target = event.target;
    const inText = target instanceof Element && target.matches('input[type=text],textarea');
    if (key === 'n') { event.preventDefault(); newDocument(); }
    else if (key === 'o') { event.preventDefault(); openFromDialog(event.shiftKey); }
    if (!S.project || $('#editor').hidden) return;
    if (key === 's') { event.preventDefault(); save(event.shiftKey); }
    else if (key === 'e') { event.preventDefault(); showExport(); }
    else if (key === 'z' && !event.shiftKey && !inText) { event.preventDefault(); undo(undoStack, redoStack); }
    else if ((key === 'y' || (key === 'z' && event.shiftKey)) && !inText) { event.preventDefault(); undo(redoStack, undoStack); }
  });
  // 把主题包拖进窗口任意位置即打开；拖到素材槽位的由槽位自己处理。
  document.addEventListener('dragover', (event) => event.preventDefault());
  document.addEventListener('drop', (event) => {
    event.preventDefault();
    const file = event.dataTransfer && event.dataTransfer.files[0];
    if (!file) return;
    if (/\.(qytheme|zip)$/i.test(file.name)) openDroppedFile(file);
    else if (S.project && !$('#editor').hidden) toast('把素材拖到右侧对应的槽位上，或拖进素材库');
  });
  window.addEventListener('resize', () => { if (S.project) fitPhones(); });
  window.setInterval(saveDraft, 15000);
  window.addEventListener('beforeunload', () => { void saveDraft(); });
  // 手机浏览器切到后台后可能直接回收页面，等不到 beforeunload。
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') void saveDraft(); });
}

/** 网页版离线可用：只在 https 或本机地址下注册（Electron 的 file:// 不注册）。 */
function registerServiceWorker(): void {
  if (!isWeb || !('serviceWorker' in navigator)) return;
  if (location.protocol !== 'https:' && location.hostname !== 'localhost' && location.hostname !== '127.0.0.1') return;
  navigator.serviceWorker.register('./sw.js').catch(() => undefined);
}

async function start(): Promise<void> {
  bindChrome();
  registerServiceWorker();
  try {
    const launch = await call(api.launchFile());
    if (launch) {
      await openTarget(await call(api.openPath(launch)));
      return;
    }
  } catch (error) {
    toast(`打不开：${(error as Error).message}`, 'error');
  }
  await showWelcome();
}

start();
