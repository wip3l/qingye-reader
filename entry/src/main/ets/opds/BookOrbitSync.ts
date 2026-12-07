// BookOrbit 书库的地址换算、认书用的文件指纹取样位置、全书进度与章内位置的互换。
// 都是纯函数，不依赖系统接口，scripts/opds-parser-check.mjs 直接加载校验。

// 接口根地址（https://host/api/v1）。存下来的地址形如 https://host/api/v1/opds（OPDS 账号）或
// https://host/api/v1/libraries（网页账号），用户新填的是站点地址 https://host。
export function bookOrbitApiRoot(url: string): string {
  const value = (url || '').trim().replace(/[?#].*$/, '').replace(/\/+$/, '');
  if (!value) return '';
  const api = value.match(/^(.*\/api\/v\d+)(?:\/.*)?$/i);
  if (api) return api[1];
  return `${value.replace(/\/opds$/i, '')}/api/v1`;
}

/** 站点地址（表单和列表里显示的那一段）：去掉存下来的地址里 /api/v1 往后的部分，或末尾的 /opds。 */
export function bookOrbitSiteUrl(url: string): string {
  const value = (url || '').trim().replace(/[?#].*$/, '').replace(/\/+$/, '');
  return value.replace(/\/api\/v\d+(?:\/.*)?$/i, '').replace(/\/opds$/i, '');
}

/** 书库目录地址。它的 /opds 回的是网页，目录在 /api/v1/opds。 */
export function bookOrbitCatalogUrl(url: string): string {
  const root = bookOrbitApiRoot(url);
  return root ? `${root}/opds` : '';
}

/** 进度同步（KOReader 同步协议）的地址。 */
export function bookOrbitSyncUrl(url: string): string {
  const root = bookOrbitApiRoot(url);
  return root ? `${root}/koreader` : '';
}

/**
 * 认书指纹（KOReader 的 partial MD5）要读的各段起点：0、1K、4K、16K……到 1G，每段读 1024 字节，
 * 起点到了文件末尾就停。服务器对它发出去的文件用同一算法登记指纹，所以下载下来的原文件能对上。
 */
export function bookOrbitHashOffsets(fileSize: number): number[] {
  const offsets: number[] = [];
  const size = Math.floor(Number(fileSize) || 0);
  for (let step = -1; step <= 10; step++) {
    const offset = step < 0 ? 0 : 1024 * Math.pow(4, step);
    if (offset >= size) break;
    offsets.push(offset);
  }
  return offsets;
}

export const BOOK_ORBIT_HASH_BLOCK: number = 1024;

export class BookOrbitPosition {
  chapterIndex: number = 0;
  /** 章内位置，0..1。 */
  chapterRatio: number = 0;
}

// 每章字数都有时按字数折算，和按页数算进度的阅读器更接近；缺任何一章就各章等权。
function usableWeights(weights: number[] | null | undefined, chapterCount: number): boolean {
  if (!weights || weights.length !== chapterCount) return false;
  for (const weight of weights) {
    if (!(weight > 0) || !Number.isFinite(weight)) return false;
  }
  return true;
}

function clampUnit(value: number): number {
  const number = Number(value);
  if (!Number.isFinite(number) || number <= 0) return 0;
  return number >= 1 ? 1 : number;
}

/** 章序 + 章内位置 → 全书读到的比例（0..1）。weights 为各章字数，可以不给。 */
export function bookOrbitFraction(chapterIndex: number, chapterRatio: number, chapterCount: number,
  weights: number[] | null = null): number {
  const count = Math.floor(Number(chapterCount) || 0);
  if (count <= 0) return 0;
  const index = Math.max(0, Math.min(count - 1, Math.floor(Number(chapterIndex) || 0)));
  const ratio = clampUnit(chapterRatio);
  if (!usableWeights(weights, count)) return clampUnit((index + ratio) / count);
  const values = weights as number[];
  let before = 0;
  let total = 0;
  for (let i = 0; i < count; i++) {
    if (i < index) before += values[i];
    total += values[i];
  }
  return clampUnit((before + values[index] * ratio) / total);
}

/** 全书比例（0..1）→ 章序 + 章内位置，是 bookOrbitFraction 的逆运算。 */
export function bookOrbitPosition(fraction: number, chapterCount: number,
  weights: number[] | null = null): BookOrbitPosition {
  const position = new BookOrbitPosition();
  const count = Math.floor(Number(chapterCount) || 0);
  if (count <= 0) return position;
  const value = clampUnit(fraction);
  if (!usableWeights(weights, count)) {
    const scaled = value * count;
    position.chapterIndex = Math.min(count - 1, Math.floor(scaled));
    position.chapterRatio = clampUnit(scaled - position.chapterIndex);
    return position;
  }
  const values = weights as number[];
  let total = 0;
  for (const weight of values) total += weight;
  const target = value * total;
  let passed = 0;
  for (let i = 0; i < count; i++) {
    if (target < passed + values[i] || i === count - 1) {
      position.chapterIndex = i;
      position.chapterRatio = clampUnit((target - passed) / values[i]);
      return position;
    }
    passed += values[i];
  }
  return position;
}

/** 服务器进度是否比本机靠后到值得提示：差不到半个百分点的不算，免得同一页来回提示。 */
export function bookOrbitIsAhead(remoteFraction: number, localFraction: number): boolean {
  return clampUnit(remoteFraction) - clampUnit(localFraction) > 0.005;
}
