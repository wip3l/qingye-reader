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

/** 段落排版接口在这台设备上齐全（API 23 起）时为空串，否则是缺少的原因。 */
export const textLayoutUnavailableReason: () => string;

/**
 * 在原生后台线程排一批段落：与 ArkTS ParagraphBuilder 同一个文字引擎和全局字体集合。styles 是样式表，
 * paragraphs 每项给文字、段落样式和逐段样式（runs：[起, 止, 样式下标] 的 Int32Array），wantInk 为真时量墨迹。
 * 结果按段依次是 [行数, 段落高, 最长行宽, 每行 10 个数（起, 止, ascender, descender, 行高, 行宽, x, y,
 * 墨迹上沿, 墨迹下沿；没要或没有墨迹时后两个为 NaN）…]。
 */
export const layoutParagraphs: (styles: Object[], paragraphs: Object[]) => Promise<Float64Array>;
