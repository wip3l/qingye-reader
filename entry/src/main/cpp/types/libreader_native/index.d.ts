/**
 * 就地处理 readPixels 读出的紧凑 BGRA_8888 像素（在原生后台线程），结果与 ReaderNightImageCache 的 ArkTS
 * 实现逐字节相同。mode：1 调暗、2 反色、3 自动。返回是否做了反色。处理完成前不要读写这块内存。
 */
export const nightImageProcess: (pixels: ArrayBuffer, mode: number) => Promise<boolean>;

/** 用 OpenCC 的 TSCharacters、TSPhrases 文本建繁→简字典，返回句柄；条目少于 1000 条时抛错。 */
export const t2sCreate: (characters: string, phrases: string) => number;

/** 同步繁→简（只用前后等长的条目），给标题、查找摘录这类短文本用。 */
export const t2sConvert: (handle: number, text: string) => string;

/** 在原生后台线程逐段繁→简（段与段之间不连词），返回同样顺序的结果。 */
export const t2sConvertParts: (handle: number, parts: string[]) => Promise<string[]>;
