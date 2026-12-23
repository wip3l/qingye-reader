// 进度条轨道图的铺法：左右重复，还是整条拉长（两端保持原样、中间拉到轨道那么长）。
// 判断、找两端、去底色和应用共用 theme/share/ProgressTrackImage；这里是读像素、预览的画法和“铺法”对话框。
import {
  analyseTrackImage, clearPlainBackground, TrackImageVerdict
} from '../../../../entry/src/main/ets/theme/share/ProgressTrackImage.ts';
import {
  BubbleFrameRepeat, normalizeTrackStretch, PROGRESS_STRETCH_MIN_MIDDLE, ThemePackageTrackStretch
} from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';
import { loadImage } from './frameStretch.ts';
import { h, toast } from './state.ts';

/** 判断铺法时读像素的最长边，再大结论也一样。 */
const ANALYSIS_SIDE = 960;
/** 去底色后的图最高这么多像素（同应用 ProgressTrackFile）：轨道最高 24vp，再大只占包体积。 */
const CLEARED_HEIGHT = 200;

/** 正在调的一张轨道图。 */
export interface TrackDraft { url: string; aspect: number; stretch: ThemePackageTrackStretch | null }

/** 轨道图字段对应的铺法字段：trackImage.fill → trackImage.fillStretch，trackImage.restDark → trackImage.restDarkStretch。 */
export function stretchPath(path: string): string {
  return `${path}Stretch`;
}

/** theme.json 里的写法 → 设置；没写或写坏了是 null（左右重复）。 */
export function readTrackStretch(raw: any): ThemePackageTrackStretch | null {
  if (!raw || typeof raw !== 'object') return null;
  return normalizeTrackStretch({ left: raw.left, right: raw.right, round: raw.repeat === BubbleFrameRepeat.ROUND });
}

/** 设置 → theme.json 里的写法；左右重复返回空串（导出时不写）。 */
export function writeTrackStretch(value: ThemePackageTrackStretch | null): any {
  const stretch = normalizeTrackStretch(value);
  if (!stretch) return '';
  return stretch.round ? { left: stretch.left, right: stretch.right, repeat: BubbleFrameRepeat.ROUND } :
    { left: stretch.left, right: stretch.right };
}

function drawPixels(img: HTMLImageElement, scale: number): { canvas: HTMLCanvasElement; ctx: CanvasRenderingContext2D; data: ImageData } {
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(img.naturalWidth * scale));
  canvas.height = Math.max(1, Math.round(img.naturalHeight * scale));
  const ctx = canvas.getContext('2d', { willReadFrequently: true }) as CanvasRenderingContext2D;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
  return { canvas, ctx, data: ctx.getImageData(0, 0, canvas.width, canvas.height) };
}

const verdicts = new Map<string, Promise<TrackImageVerdict>>();

/** 这张图该重复还是整条拉长、两端在哪、有没有底色；同一张只看一次，读不出来时抛错。 */
export function trackVerdict(url: string): Promise<TrackImageVerdict> {
  let task = verdicts.get(url);
  if (!task) {
    task = loadImage(url).then((img) => {
      const { data } = drawPixels(img, Math.min(1, ANALYSIS_SIDE / Math.max(img.naturalWidth, img.naturalHeight, 1)));
      return analyseTrackImage(new Uint8Array(data.data.buffer), data.width, data.height);
    });
    verdicts.set(url, task);
  }
  return task;
}

/** 按判断结果给的默认设置：循环图案是 null，整条的带上找到的两端。 */
export function suggestedStretch(verdict: TrackImageVerdict): ThemePackageTrackStretch | null {
  return verdict.stretch ? normalizeTrackStretch({ left: verdict.left, right: verdict.right, round: false }) : null;
}

/** 去掉纯色底，返回 PNG 字节；四角不是同一种颜色时返回 null。 */
export async function clearedTrackPng(url: string): Promise<Uint8Array | null> {
  const img = await loadImage(url);
  const { canvas, ctx, data } = drawPixels(img, Math.min(1, CLEARED_HEIGHT / Math.max(1, img.naturalHeight)));
  if (!clearPlainBackground(new Uint8Array(data.data.buffer), data.width, data.height)) return null;
  ctx.putImageData(data, 0, 0);
  const blob: Blob = await new Promise((resolve, reject) =>
    canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('编码失败'))), 'image/png'));
  return new Uint8Array(await blob.arrayBuffer());
}

/**
 * 预览里铺满整条轨道的一张图的样式（长度不随进度变，露出多少由外面裁）。
 * 拉长用 border-image 的三段画：两端按高度等比、中段拉伸或平铺，两端比轨道还长时浏览器一起缩短，和应用里的切法一致。
 */
export function trackLayerStyle(url: string, aspect: number, stretch: ThemePackageTrackStretch | null, height: number): string {
  if (!stretch) return `background-image:url("${url}");background-size:auto ${height}px`;
  const natural = Math.max(0.25, Math.min(60, aspect || 1)) * height;
  const pct = (v: number): string => `${+(v * 100).toFixed(3)}%`;
  const px = (v: number): string => `${+(v * natural).toFixed(2)}px`;
  return ['border-style:solid', 'border-width:0', `border-image-source:url("${url}")`,
    `border-image-slice:0 ${pct(stretch.right)} 0 ${pct(stretch.left)} fill`,
    `border-image-width:0 ${px(stretch.right)} 0 ${px(stretch.left)}`,
    `border-image-repeat:${stretch.round ? 'round' : 'stretch'} stretch`].join(';');
}

/** 素材格下面的一行概要。 */
export function trackSummary(stretch: ThemePackageTrackStretch | null, width: number): string {
  if (!stretch) return '铺法：重复图案';
  const end = (share: number): string => width ? `${Math.round(share * width)} px` : `${Math.round(share * 100)}%`;
  return `铺法：整条拉长 · 左端 ${end(stretch.left)} · 右端 ${end(stretch.right)} · 中段${stretch.round ? '平铺' : '拉伸'}`;
}

/** 当前铺法和图对不上时的提醒；没有问题返回空串。 */
export function trackWarning(stretch: ThemePackageTrackStretch | null, verdict: TrackImageVerdict): string {
  if (!stretch && verdict.stretch) return '左右边缘接不上，重复时会看到一段段的断口；点“铺法…”改成整条拉长';
  if (stretch && verdict.plainBackground) return '图片不透明，四角会露出底色；点“铺法…”可以去掉';
  return '';
}

/**
 * “铺法”对话框：左边大图和两条红线（也能填像素），右边铺法、中段、去底色和三条不同进度的小样。
 * 确定时交回设置和去过底色的新图（没去过为 null）；取消什么都不改。
 */
export function openTrackStretch(title: string, source: TrackDraft, paper: string,
  bar: (draft: TrackDraft, fraction: number) => HTMLElement,
  modal: (title: string, body: HTMLElement, buttons: [string, () => void, boolean?][]) => () => void,
  onDone: (stretch: ThemePackageTrackStretch | null, cleared: Uint8Array | null) => void): void {
  Promise.all([loadImage(source.url), trackVerdict(source.url)]).then(([img, first]) => {
    let verdict = first;
    let cleared: Uint8Array | null = null;
    const draft: TrackDraft = { url: source.url, aspect: img.naturalWidth / Math.max(1, img.naturalHeight), stretch: source.stretch };
    let iw = img.naturalWidth;
    // 切到“重复图案”再切回来时，刚才拖好的两端还在。
    let last = source.stretch;
    const auto = (round: boolean): ThemePackageTrackStretch =>
      normalizeTrackStretch({ left: verdict.left, right: verdict.right, round }) as ThemePackageTrackStretch;
    const setEnd = (key: 'left' | 'right', value: number): void => {
      if (!draft.stretch) return;
      const other = key === 'left' ? draft.stretch.right : draft.stretch.left;
      draft.stretch = normalizeTrackStretch({ ...draft.stretch,
        [key]: Math.max(0, Math.min(1 - PROGRESS_STRETCH_MIN_MIDDLE - other, value)) });
      refresh();
    };

    const imgEl = h('img', { src: draft.url, alt: '轨道图', draggable: 'false' }) as HTMLImageElement;
    const middle = h('div', { class: 'ts-mid' });
    const box = h('div', { class: 'fs-box' }, imgEl, middle);
    const guides: Record<string, HTMLElement> = {};
    for (const key of ['left', 'right'] as const) {
      const label = key === 'left' ? '左' : '右';
      const g = h('div', { class: 'fs-g v', tabindex: '0', role: 'slider', 'aria-label': `${label}端红线` }, h('span', {}, label));
      guides[key] = g;
      box.append(g);
      g.addEventListener('pointerdown', (event: PointerEvent) => {
        event.preventDefault();
        g.setPointerCapture(event.pointerId);
        const move = (ev: PointerEvent): void => {
          const r = box.getBoundingClientRect();
          const x = (ev.clientX - r.left) / r.width;
          setEnd(key, key === 'left' ? x : 1 - x);
        };
        const up = (): void => { g.removeEventListener('pointermove', move); g.removeEventListener('pointerup', up); };
        g.addEventListener('pointermove', move);
        g.addEventListener('pointerup', up);
      });
      g.addEventListener('keydown', (event: KeyboardEvent) => {
        const dir = ({ ArrowLeft: -1, ArrowRight: 1 } as Record<string, number>)[event.key];
        if (!dir || !draft.stretch) return;
        event.preventDefault();
        setEnd(key, draft.stretch[key] + (event.shiftKey ? 0.05 : 0.01) * (key === 'left' ? dir : -dir));
      });
    }
    const samples = h('div', { class: 'ts-tiles' }, ...[0, 1, 2].map(() => h('img', { src: draft.url, alt: '' })));
    const numbers: Record<string, HTMLInputElement> = {};
    const numberRow = h('div', { class: 'fs-nums' });
    for (const [key, label] of [['left', '左端宽'], ['right', '右端宽']] as const) {
      const input = h('input', { type: 'number', min: 0, id: `ts-${key}` }) as HTMLInputElement;
      input.addEventListener('change', () => setEnd(key, (+input.value || 0) / iw));
      numbers[key] = input;
      numberRow.append(h('label', { for: `ts-${key}` }, `${label} px`, input));
    }
    const autoButton = h('button', { class: 'tb small', type: 'button', onclick: () => {
      draft.stretch = auto(!!draft.stretch && draft.stretch.round);
      refresh();
    } }, '自动找两端');
    const hint = h('p', { class: 'fs-hint' });

    const mode = h('select', { id: 'ts-mode', onchange: (event: Event) => {
      if ((event.target as HTMLSelectElement).value === 'tile') {
        last = draft.stretch;
        draft.stretch = null;
      } else {
        draft.stretch = last || auto(false);
      }
      refresh();
    } }, h('option', { value: 'tile' }, '重复图案'), h('option', { value: 'long' }, '整条拉长')) as HTMLSelectElement;
    const repeat = h('select', { id: 'ts-repeat', onchange: (event: Event) => {
      if (draft.stretch) draft.stretch = normalizeTrackStretch({ ...draft.stretch, round: (event.target as HTMLSelectElement).value === 'round' });
      refresh();
    } }, h('option', { value: 'stretch' }, '拉伸'), h('option', { value: 'round' }, '平铺花纹')) as HTMLSelectElement;
    const repeatField = h('div', { class: 'f' }, h('label', { for: 'ts-repeat' }, '中段'), repeat);
    const warnText = h('span', {});
    const clearButton = h('button', { class: 'tb small', type: 'button', onclick: async () => {
      clearButton.setAttribute('disabled', '');
      try {
        const bytes = await clearedTrackPng(draft.url);
        if (!bytes) { toast('这张图的底色不是单一颜色，去不掉', 'error'); return; }
        const url = URL.createObjectURL(new Blob([bytes as BlobPart], { type: 'image/png' }));
        const [next, nextVerdict] = await Promise.all([loadImage(url), trackVerdict(url)]);
        cleared = bytes;
        draft.url = url;
        iw = next.naturalWidth;
        verdict = nextVerdict;
        for (const el of [imgEl, ...samples.querySelectorAll('img')]) el.src = url;
        refresh();
      } catch (error) {
        toast(`没能去掉底色：${(error as Error).message}`, 'error');
      } finally {
        clearButton.removeAttribute('disabled');
      }
    } }, '去掉底色');
    const warn = h('div', { class: 'fs-warn ts-warn' }, warnText, clearButton);
    const bars = h('div', { class: 'ts-bars', style: paper });
    const body = h('div', { class: 'fs-cols' },
      h('div', { class: 'fs-main' }, h('div', { class: 'fs-stage' }, box, samples), numberRow, h('div', {}, autoButton), hint),
      h('div', { class: 'fs-side' },
        h('div', { class: 'f' }, h('label', { for: 'ts-mode' }, '铺法'), mode), repeatField, warn,
        h('h5', {}, '阅读页跳转条'), bars));

    const refresh = (): void => {
      const stretch = draft.stretch;
      mode.value = stretch ? 'long' : 'tile';
      box.hidden = !stretch;
      samples.hidden = !!stretch;
      numberRow.hidden = !stretch;
      autoButton.hidden = !stretch;
      repeatField.hidden = !stretch;
      if (stretch) {
        repeat.value = stretch.round ? 'round' : 'stretch';
        guides.left.style.left = `${stretch.left * 100}%`;
        guides.right.style.left = `${(1 - stretch.right) * 100}%`;
        middle.style.left = guides.left.style.left;
        middle.style.right = `${stretch.right * 100}%`;
        numbers.left.value = String(Math.round(stretch.left * iw));
        numbers.right.value = String(Math.round(stretch.right * iw));
        hint.textContent = '拖红线或填数字（按图片像素）。红线之间会被拉长，两侧保持原样；哪一侧是平的，就把那条红线拖到边上。方向键微调，按住 Shift 一次 5%。';
      } else {
        hint.textContent = verdict.stretch ? '左右边缘接不上，会看到一段段的断口。一根面包、一支铅笔这样的图选“整条拉长”。' :
          '左右边缘能接上，适合重复。';
      }
      warn.hidden = !verdict.opaque;
      clearButton.hidden = !verdict.plainBackground;
      warnText.textContent = verdict.plainBackground ? '图片不透明，四角会露出底色' :
        '图片不透明，形状外面会露出底色。建议换透明底的 PNG 或 WebP。';
      bars.replaceChildren(...[0.12, 0.5, 0.92].map((fraction) => bar(draft, fraction)));
    };

    const close = modal(title, body, [
      ['取消', () => close()],
      ['确定', () => { close(); onDone(draft.stretch, cleared); }, true]
    ]);
    refresh();
  }).catch((error) => toast(`这张图片打不开：${(error as Error).message}`, 'error'));
}
