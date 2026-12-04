/**
 * 在正文里找 [[LEGADO_名字:载荷]] 标记，只用 indexOf 逐段扫描，不用正则。
 *
 * 标记载荷可能很长（内嵌 base64 的图片、编码后的热评）。方舟正则做惰性匹配 [\s\S]*?\]\] 时每越过一个字都压一次
 * 回溯状态，一个几 MB 的载荷就要几秒、几百 MB 内存；在主线程上直接卡死，在 TaskPool 里也会拖住共享堆 GC。
 * 这里的结果与 /\[\[LEGADO_[A-Z0-9_]+:[\s\S]*?\]\]/g（knownOnly 时名字只认段评与图片四种）逐位一致：
 * 名字后紧跟冒号，载荷到其后第一个 ]] 为止，没有收尾的不算标记。
 */
export class ReaderMarkerScan {
  static readonly OPEN: string = '[[LEGADO_';
  // 段评按钮（三代）与图片；ReaderContentPreprocessor、ReaderTextConvert 只豁免这几种
  private static readonly KNOWN_NAMES: string[] =
    ['READER_ACTION:', 'READER_ACTION_V2:', 'READER_ACTION_V3:', 'EPUB_IMAGE:'];

  /** 标记区间，按位置排列，扁平存放：[起点0, 终点0, 起点1, 终点1, …]，终点不含。 */
  static ranges(text: string, knownOnly: boolean = false): number[] {
    const result: number[] = [];
    const source = text || '';
    let index = source.indexOf(ReaderMarkerScan.OPEN);
    while (index >= 0) {
      const colon = ReaderMarkerScan.nameColon(source, index + ReaderMarkerScan.OPEN.length, knownOnly);
      if (colon < 0) {
        index = source.indexOf(ReaderMarkerScan.OPEN, index + 1);
        continue;
      }
      const close = source.indexOf(']]', colon + 1);
      // 后面已没有 ]]，再往后的标记也不可能收尾
      if (close < 0) break;
      result.push(index, close + 2);
      index = source.indexOf(ReaderMarkerScan.OPEN, close + 2);
    }
    return result;
  }

  /** 同 text.split(/(标记)/g)：文字与标记交替，偶数位是文字（可能为空串），奇数位是标记。 */
  static split(text: string, knownOnly: boolean = false): string[] {
    const source = text || '';
    const ranges = ReaderMarkerScan.ranges(source, knownOnly);
    const parts: string[] = [];
    let from = 0;
    for (let i = 0; i < ranges.length; i += 2) {
      parts.push(source.substring(from, ranges[i]), source.substring(ranges[i], ranges[i + 1]));
      from = ranges[i + 1];
    }
    parts.push(source.substring(from));
    return parts;
  }

  /** 同 text.replace(/标记/g, replacement)，replacement 按字面放入。 */
  static replace(text: string, replacement: string, knownOnly: boolean = false): string {
    const source = text || '';
    const ranges = ReaderMarkerScan.ranges(source, knownOnly);
    if (ranges.length === 0) return source;
    const parts: string[] = [];
    let from = 0;
    for (let i = 0; i < ranges.length; i += 2) {
      parts.push(source.substring(from, ranges[i]), replacement);
      from = ranges[i + 1];
    }
    parts.push(source.substring(from));
    return parts.join('');
  }

  /** start 起是合法的“名字:”时返回冒号位置，否则返回 -1。 */
  private static nameColon(text: string, start: number, knownOnly: boolean): number {
    if (knownOnly) {
      for (const name of ReaderMarkerScan.KNOWN_NAMES) {
        if (text.startsWith(name, start)) return start + name.length - 1;
      }
      return -1;
    }
    let p = start;
    while (p < text.length) {
      const code = text.charCodeAt(p);
      if (!((code >= 0x41 && code <= 0x5A) || (code >= 0x30 && code <= 0x39) || code === 0x5F)) break;
      p++;
    }
    return p > start && p < text.length && text.charCodeAt(p) === 0x3A ? p : -1;
  }
}
