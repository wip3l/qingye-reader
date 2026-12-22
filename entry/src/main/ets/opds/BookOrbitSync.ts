// BookOrbit 书库的地址换算、认书用的文件指纹取样位置、全书进度与章内位置的互换。
// 都是纯函数，不依赖系统接口，scripts/opds-parser-check.mjs 直接加载校验。

import { BookContentPosition, BookContentScale } from '../core/reader/BookContentScale';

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

/**
 * 章序 + 章内位置 → 全书读到的比例（0..1）。starts 为各章起点表（见 BookContentScale），要和书库同一口径：
 * 它的网页阅读器按 EPUB 各内文文件的字节数折算，收到只有百分比的进度也按这个口径找位置。
 * 没有起点表时各章等权，只能大致对上。
 */
export function bookOrbitFraction(chapterIndex: number, chapterRatio: number, chapterCount: number,
  starts: number[] | null = null): number {
  return BookContentScale.fraction(starts, chapterCount, chapterIndex, chapterRatio);
}

/** 全书比例（0..1）→ 章序 + 章内位置，是 bookOrbitFraction 的逆运算。 */
export function bookOrbitPosition(fraction: number, chapterCount: number,
  starts: number[] | null = null): BookContentPosition {
  return BookContentScale.locate(starts, chapterCount, fraction);
}

/**
 * 推给书库的章内位置取当前页的中间：取页尾的话，一章的最后一页正好等于下一章开头，
 * 书库那边打开会落到下一章。全书最后一页算读完。
 */
export function bookOrbitPageRatio(pageIndex: number, pagesShown: number, pageCount: number,
  lastChapter: boolean): number {
  const count = Math.floor(Number(pageCount) || 0);
  if (count <= 0) return 0;
  const shown = Math.max(1, Math.floor(Number(pagesShown) || 1));
  const index = Math.max(0, Math.min(count - 1, Math.floor(Number(pageIndex) || 0)));
  if (lastChapter && index + shown >= count) return 1;
  return Math.min(1, (index + Math.min(shown, count - index) / 2) / count);
}

// 以章为单位的位置：第几章 + 章内比例。长书里一章只占万分之几，只看全书比例会把几章的差别当成没差别。
function chapterUnits(fraction: number, chapterCount: number, starts: number[] | null): number {
  const position = BookContentScale.locate(starts, chapterCount, fraction);
  return position.chapterIndex + position.chapterRatio;
}

/**
 * 服务器进度是否比本机靠后到值得提示：靠后半章以上，或全书的半个百分点以上（章很长的书）。
 * 再小的差别不算，免得同一页来回提示。
 */
export function bookOrbitIsAhead(remoteFraction: number, localFraction: number, chapterCount: number,
  starts: number[] | null = null): boolean {
  if (!(remoteFraction > localFraction)) return false;
  return remoteFraction - localFraction > 0.005 ||
    chapterUnits(remoteFraction, chapterCount, starts) - chapterUnits(localFraction, chapterCount, starts) > 0.5;
}

/** 两个位置算不算不同：差不到一章的百分之一、也不到全书的万分之五时当成同一处。 */
export function bookOrbitMoved(fraction: number, other: number, chapterCount: number,
  starts: number[] | null = null): boolean {
  return Math.abs(fraction - other) > 0.0005 ||
    Math.abs(chapterUnits(fraction, chapterCount, starts) - chapterUnits(other, chapterCount, starts)) > 0.01;
}

/**
 * 服务器上的进度是不是本机旧版推的：旧版在字数不全（多数书的封面页就没有字）时按章等权，否则按字数折算，
 * 章内取页尾，和书库的口径不同。换成现在的口径后头一次开书用它认出来，不当成别的设备读到的位置。
 * pageEndRatio 是本机现在这一页的页尾在章内的比例；weights 是各章字数，没有就给空数组。
 */
export function bookOrbitIsLegacyPush(remoteFraction: number, chapterIndex: number, pageEndRatio: number,
  chapterCount: number, weights: number[]): boolean {
  if (!(remoteFraction > 0) || chapterCount <= 0) return false;
  const complete = weights.length === chapterCount && weights.every((weight: number): boolean => weight > 0);
  const pushed = BookContentScale.fraction(complete ? BookContentScale.fromWeights(weights) : null, chapterCount,
    chapterIndex, pageEndRatio);
  // 开书时总页数可能还没排出来，章内比例会差一页左右。
  return Math.abs(remoteFraction - pushed) <= 0.0002 + 0.15 / chapterCount;
}
