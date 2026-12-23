// 单轨道：两张整条图上下叠着，滑块左边露上层、右边露下层，两层共用一份两端。
// 自动找两端和应用共用 theme/share/ProgressTrackImage；这里是预览要的数据、“两端位置”对话框和格子下的概要。
import { sharedTrackEnds, TrackImageVerdict } from '../../../../entry/src/main/ets/theme/share/ProgressTrackImage.ts';
import {
  normalizeTrackStretch, PROGRESS_LAYOUT_LAYERS, PROGRESS_STRETCH_MIN_MIDDLE, ThemePackageTrackStretch
} from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';
import { loadImage } from './frameStretch.ts';
import { assetUrl, getPath, h, toast } from './state.ts';
import { clearedTrackPng, readTrackStretch, trackVerdict } from './trackStretch.ts';

/** 每头放大显示图高这么多倍宽的一段（同应用 ThemeTrackEnds）；图不够长时最多各显示将近一半。 */
const WINDOW_HEIGHTS = 3;
const WINDOW_MAX_SHARE = 0.48;
/** 下拉框里“左右拼接”的值；包里不写 layout 就是左右拼接，所以导出时去掉。 */
export const LAYOUT_SPLIT = 'split';

/** 正在调的两层；下层空着时用上层褪色变淡。 */
export interface EndsDraft { upper: string; lower: string; aspect: number; ends: ThemePackageTrackStretch }

const IMAGE = 'progressBar.trackImage';

export function hasTrackImages(): boolean {
  const image = getPath(IMAGE) || {};
  return ['fill', 'fillDark', 'rest', 'restDark'].some((name) => !!image[name]);
}

/** 当前按哪种铺法编辑；一张图都没有、也没选过时按单轨道。 */
export function layersShown(): boolean {
  const layout = getPath(`${IMAGE}.layout`);
  return hasTrackImages() ? layout === PROGRESS_LAYOUT_LAYERS : layout !== LAYOUT_SPLIT;
}

export function layoutOptions(): [string, string][] {
  const both: [string, string][] = [[PROGRESS_LAYOUT_LAYERS, '单轨道（两层叠放）'], [LAYOUT_SPLIT, '左右拼接']];
  return hasTrackImages() ? both : [['', '传图时自动判断'], ...both];
}

export function endsPath(dark: boolean): string {
  return `${IMAGE}.${dark ? 'layersDarkStretch' : 'layersStretch'}`;
}

/** 两层共用的两端；没写就整张一起拉（同应用 progressBarLayersStretch）。 */
export function readEnds(raw: any): ThemePackageTrackStretch {
  return readTrackStretch(raw) || normalizeTrackStretch({ left: 0, right: 0, round: false }) as ThemePackageTrackStretch;
}

/** 这一模式的上层、下层素材引用；深色没给下层时沿用浅色的。 */
function layerRefs(dark: boolean): { upper: string; lower: string } {
  const image = getPath(IMAGE) || {};
  return dark ? { upper: image.fillDark || '', lower: image.restDark || image.rest || '' } :
    { upper: image.fill || '', lower: image.rest || '' };
}

function shared(found: TrackImageVerdict[], aspect: number): ThemePackageTrackStretch {
  const [left, right] = sharedTrackEnds(found, aspect);
  return normalizeTrackStretch({ left, right, round: false }) as ThemePackageTrackStretch;
}

/** 自动找两层共用的两端，upper、lower 是图片地址；读不出来时抛错。 */
export async function suggestedEnds(upper: string, lower: string): Promise<ThemePackageTrackStretch> {
  const [img, ...found] = await Promise.all([loadImage(upper || lower), ...[upper, lower].filter(Boolean).map(trackVerdict)]);
  return shared(found, img.naturalWidth / Math.max(1, img.naturalHeight));
}

/**
 * 换图、换铺法时要写的两端。next 是正要放进去的图（字段名和引用）；
 * 深色没有自己的上层时跟浅色走，和读不出来一样返回 null。
 */
export async function endsFor(dark: boolean, next?: { name: string; ref: string }): Promise<ThemePackageTrackStretch | null> {
  const image = { ...(getPath(IMAGE) || {}), ...(next ? { [next.name]: next.ref } : {}) };
  const upper = dark ? image.fillDark : image.fill;
  if (!upper && dark) return null;
  const lower = (dark && image.restDark) || image.rest || '';
  if (!upper && !lower) return null;
  return suggestedEnds(assetUrl(upper || ''), assetUrl(lower)).catch(() => null);
}

/** 换掉或移除一张图后重新找两端；不是单轨道，或现在的两端手动调过，返回 null（不动）。 */
export async function refindEnds(dark: boolean, next: { name: string; ref: string }): Promise<ThemePackageTrackStretch | null> {
  const current = readTrackStretch(getPath(endsPath(dark)));
  if (!layersShown() || !current) return null;
  const [auto, found] = await Promise.all([endsFor(dark), endsFor(dark, next)]);
  if (!auto || !found || auto.left !== current.left || auto.right !== current.right) return null;
  return { ...found, round: current.round };
}

/** 上层格子下面的概要；是不是自动找的那份要等图读完，读完再补上。 */
export function endsNotes(dark: boolean, width: number): HTMLElement {
  const { upper, lower } = layerRefs(dark);
  const ends = readEnds(getPath(endsPath(dark)));
  const px = (share: number): string => width ? `${Math.round(share * width)} px` : `${Math.round(share * 100)}%`;
  const text = `两端：左 ${px(ends.left)} · 右 ${px(ends.right)} · 中段${ends.round ? '平铺' : '拉伸'}`;
  const box = h('div', { class: 'hint frame-summary' }, text);
  suggestedEnds(assetUrl(upper), assetUrl(lower)).then((auto) => {
    box.prepend(auto.left === ends.left && auto.right === ends.right ? '自动找好 · ' : '手动调过 · ');
  }).catch(() => undefined);
  return box;
}

/**
 * “两端位置”对话框：把图的左右两头放大，上层、下层叠成两行，用同一对红线定两端。
 * 确定时交回两端和去过底色的图（没去过为 null）；取消什么都不改。
 */
export function openTrackEnds(title: string, dark: boolean, paper: string,
  bar: (draft: EndsDraft, fraction: number) => HTMLElement,
  modal: (title: string, body: HTMLElement, buttons: [string, () => void, boolean?][]) => () => void,
  onDone: (ends: ThemePackageTrackStretch, cleared: { upper: Uint8Array | null; lower: Uint8Array | null }) => void): void {
  const refs = layerRefs(dark);
  const upperUrl = assetUrl(refs.upper);
  const lowerUrl = assetUrl(refs.lower);
  Promise.all([loadImage(upperUrl), trackVerdict(upperUrl), lowerUrl ? trackVerdict(lowerUrl) : null]).then(([img, first, second]) => {
    const found: { upper: TrackImageVerdict; lower: TrackImageVerdict | null } = { upper: first, lower: second };
    const cleared: { upper: Uint8Array | null; lower: Uint8Array | null } = { upper: null, lower: null };
    const iw = img.naturalWidth;
    const draft: EndsDraft = {
      upper: upperUrl, lower: lowerUrl, aspect: Math.max(0.25, iw / Math.max(1, img.naturalHeight)), ends: readEnds(getPath(endsPath(dark)))
    };
    const share = Math.min(WINDOW_MAX_SHARE, Math.max(WINDOW_HEIGHTS / draft.aspect, draft.ends.left + 0.02, draft.ends.right + 0.02));
    const setEnd = (key: 'left' | 'right', value: number): void => {
      const other = key === 'left' ? draft.ends.right : draft.ends.left;
      const next = Math.max(0, Math.min(share, 1 - PROGRESS_STRETCH_MIN_MIDDLE - other, value));
      draft.ends = normalizeTrackStretch({ ...draft.ends, [key]: next }) as ThemePackageTrackStretch;
      refresh();
    };

    const images: { upper: HTMLImageElement[]; lower: HTMLImageElement[] } = { upper: [], lower: [] };
    const guides: Record<string, HTMLElement> = {};
    const middles: Record<string, HTMLElement> = {};
    const numbers: Record<string, HTMLInputElement> = {};
    const numberRow = h('div', { class: 'fs-nums' });
    const panes = h('div', { class: 'te-panes' }, h('div', { class: 'te-names' }, h('span', {}, '上层'), h('span', {}, '下层')));
    for (const key of ['left', 'right'] as const) {
      const label = key === 'left' ? '左端' : '右端';
      const lines = h('div', { class: 'te-lines' });
      for (const layer of ['upper', 'lower'] as const) {
        // 下层按上层的大小对齐，和画出来的一样。
        const el = h('img', { src: draft[layer] || draft.upper, alt: '', draggable: 'false',
          style: `width:${100 / share}%;${key}:0` }) as HTMLImageElement;
        images[layer].push(el);
        lines.append(h('div', { class: 'te-crop', style: `aspect-ratio:${share * draft.aspect}` }, el));
      }
      middles[key] = h('div', { class: 'ts-mid' });
      const input = h('input', { type: 'number', min: 0, id: `te-${key}` }) as HTMLInputElement;
      input.addEventListener('change', () => setEnd(key, (+input.value || 0) / iw));
      numbers[key] = input;
      numberRow.append(h('label', { for: `te-${key}` }, `${label}宽 px`, input));
      const g = h('div', { class: 'fs-g v', tabindex: '0', role: 'slider', 'aria-label': `${label}红线` });
      guides[key] = g;
      g.addEventListener('pointerdown', (event: PointerEvent) => {
        event.preventDefault();
        g.setPointerCapture(event.pointerId);
        const move = (ev: PointerEvent): void => {
          const r = lines.getBoundingClientRect();
          const x = (ev.clientX - r.left) / r.width;
          setEnd(key, (key === 'left' ? x : 1 - x) * share);
        };
        const up = (): void => { g.removeEventListener('pointermove', move); g.removeEventListener('pointerup', up); };
        g.addEventListener('pointermove', move);
        g.addEventListener('pointerup', up);
      });
      g.addEventListener('keydown', (event: KeyboardEvent) => {
        const dir = ({ ArrowLeft: -1, ArrowRight: 1 } as Record<string, number>)[event.key];
        if (!dir) return;
        event.preventDefault();
        setEnd(key, draft.ends[key] + (event.shiftKey ? 0.05 : 0.005) * (key === 'left' ? dir : -dir));
      });
      lines.append(middles[key], g);
      panes.append(lines);
    }
    const autoEnds = (): ThemePackageTrackStretch => {
      const auto = shared(found.lower ? [found.upper, found.lower] : [found.upper], draft.aspect);
      return { ...auto, left: Math.min(share, auto.left), right: Math.min(share, auto.right), round: draft.ends.round };
    };
    const isAuto = (): boolean => {
      const auto = autoEnds();
      return auto.left === draft.ends.left && auto.right === draft.ends.right;
    };
    const autoButton = h('button', { class: 'tb small', type: 'button', onclick: () => {
      draft.ends = autoEnds();
      refresh();
    } }, '自动找两端');
    const readout = h('span', { class: 'fs-hint' });
    const repeat = h('select', { id: 'te-repeat', onchange: (event: Event) => {
      draft.ends = { ...draft.ends, round: (event.target as HTMLSelectElement).value === 'round' };
      refresh();
    } }, h('option', { value: 'stretch' }, '拉伸'), h('option', { value: 'round' }, '平铺花纹')) as HTMLSelectElement;

    const warns: Record<string, HTMLElement> = {};
    for (const layer of ['upper', 'lower'] as const) {
      const button = h('button', { class: 'tb small', type: 'button', onclick: async () => {
        button.setAttribute('disabled', '');
        try {
          const bytes = await clearedTrackPng(draft[layer]);
          if (!bytes) { toast('这张图的底色不是单一颜色，去不掉', 'error'); return; }
          const url = URL.createObjectURL(new Blob([bytes as BlobPart], { type: 'image/png' }));
          const verdict = await trackVerdict(url);
          // 没手动调过的两端按去过底色的图重新找。
          const keepAuto = isAuto();
          found[layer] = verdict;
          if (keepAuto) draft.ends = autoEnds();
          cleared[layer] = bytes;
          draft[layer] = url;
          for (const el of images[layer]) el.src = url;
          if (layer === 'upper' && !draft.lower) for (const el of images.lower) el.src = url;
          refresh();
        } catch (error) {
          toast(`没能去掉底色：${(error as Error).message}`, 'error');
        } finally {
          button.removeAttribute('disabled');
        }
      } }, '去掉底色');
      warns[layer] = h('div', { class: 'fs-warn ts-warn' },
        h('span', {}, `${layer === 'upper' ? '上层' : '下层'}图片不透明，四角会露出底色`), button);
    }
    const bars = h('div', { class: 'ts-bars', style: paper });
    const body = h('div', { class: 'fs-cols' },
      h('div', { class: 'fs-main' }, h('div', { class: 'fs-stage te-stage' }, panes), numberRow, h('div', { class: 'te-auto' }, autoButton, readout),
        h('p', { class: 'fs-hint' }, '这里只放大两头。红线外侧保持原样，中间随屏幕宽度拉长或压短，上层和下层一起变。拖红线或填数字（按上层图片的像素），方向键微调，按住 Shift 一次 5%。')),
      h('div', { class: 'fs-side' }, h('div', { class: 'f' }, h('label', { for: 'te-repeat' }, '中段'), repeat), warns.upper, warns.lower,
        h('h5', {}, '阅读页跳转条'), bars));

    const refresh = (): void => {
      const { left, right, round } = draft.ends;
      const pct = (v: number): string => `${Math.min(100, v / share * 100)}%`;
      guides.left.style.left = pct(left);
      guides.right.style.left = `calc(100% - ${pct(right)})`;
      Object.assign(middles.left.style, { left: pct(left), right: '0' });
      Object.assign(middles.right.style, { left: '0', right: pct(right) });
      numbers.left.value = String(Math.round(left * iw));
      numbers.right.value = String(Math.round(right * iw));
      const l = Math.round(left * 100);
      const r = Math.round(right * 100);
      readout.textContent = `左端 ${l}% · 中段 ${100 - l - r}% · 右端 ${r}%`;
      repeat.value = round ? 'round' : 'stretch';
      for (const el of images.lower) el.classList.toggle('faded', !draft.lower);
      warns.upper.hidden = !found.upper.plainBackground;
      warns.lower.hidden = !found.lower || !found.lower.plainBackground;
      bars.replaceChildren(...[0.12, 0.5, 0.92].map((fraction) => bar(draft, fraction)));
    };

    const close = modal(title, body, [
      ['取消', () => close()],
      ['确定', () => { close(); onDone(draft.ends, cleared); }, true]
    ]);
    refresh();
  }).catch((error) => toast(`这张图片打不开：${(error as Error).message}`, 'error'));
}
