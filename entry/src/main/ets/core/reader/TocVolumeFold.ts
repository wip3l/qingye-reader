/**
 * 目录分卷的收起与展开。
 *
 * 卷名记在每卷第一章上（BookChapter.volumeTitleOf），这里只处理位置：volumeStarts 是这些章节在章节数组里的
 * 位置（升序）；第一个卷名之前的章节不属于任何卷，始终显示。
 * 卷后面跟着不属于任何卷的章节时（本地书的完结感言、番外，章节上记着 volumeEnd），列表里还有“卷结束”边界，
 * 记成那一章的位置减 0.5（见 boundaries）；volumeStarts 里非整数的就是这种边界，它到下一个卷首之间不属于任何卷。
 *
 * 卷头画在这一卷在列表里最先出现的那一章上面：正序是卷首章，倒序是卷末章。收起一卷后只留卷头所在的那一行
 * （只画卷头、不画章节行），其余章节不进列表，所以收起和展开只影响卷头下方的内容，上方的列表项和滚动位置不动。
 */
export class TocVolumeFold {
  private static readonly VOLUME_END_KEY: string = '"volumeEnd"';

  /** 按章节列出卷首和卷结束边界（升序），isStart/isEnd 判断第 i 章是不是卷首、是不是卷后第一个不属于任何卷的章节。 */
  static boundaries(total: number, isStart: (index: number) => boolean, isEnd: (index: number) => boolean): number[] {
    const result: number[] = [];
    let inVolume = false;
    for (let i = 0; i < total; i++) {
      if (isStart(i)) {
        result.push(i);
        inVolume = true;
      } else if (inVolume && isEnd(i)) {
        result.push(i - 0.5);
        inVolume = false;
      }
    }
    return result;
  }

  /** 章节 variable 里记着卷结束（本地书分卷后面的完结感言、番外等）。 */
  static endsVolume(variable: string): boolean {
    if (!variable || variable.indexOf(TocVolumeFold.VOLUME_END_KEY) < 0) return false;
    try {
      return (JSON.parse(variable) as Record<string, Object>)['volumeEnd'] === true;
    } catch (e) {
      return false;
    }
  }

  /** 只取卷首（去掉卷结束边界），用于“全部收起”和卷数。 */
  static starts(volumeStarts: number[]): number[] {
    return volumeStarts.filter((position: number): boolean => Number.isInteger(position));
  }

  /** position 所在卷的卷首位置；不在任何卷里返回 -1。 */
  static volumeOf(volumeStarts: number[], position: number): number {
    let low = 0;
    let high = volumeStarts.length - 1;
    let found = -1;
    while (low <= high) {
      const mid = (low + high) >> 1;
      if (volumeStarts[mid] <= position) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found >= 0 && Number.isInteger(volumeStarts[found]) ? volumeStarts[found] : -1;
  }

  /** 卷首为 start 的这一卷结束的位置（不含）。 */
  static volumeEnd(volumeStarts: number[], start: number, total: number): number {
    let low = 0;
    let high = volumeStarts.length - 1;
    while (low <= high) {
      const mid = (low + high) >> 1;
      if (volumeStarts[mid] <= start) low = mid + 1;
      else high = mid - 1;
    }
    return low < volumeStarts.length ? Math.min(total, Math.ceil(volumeStarts[low])) : total;
  }

  /** 这一卷在列表里画卷头的那一章：正序是卷首章，倒序是卷末章。 */
  static headPosition(volumeStarts: number[], start: number, total: number, reverse: boolean): number {
    return reverse ? TocVolumeFold.volumeEnd(volumeStarts, start, total) - 1 : start;
  }

  /** position 这一行上方要画卷头时返回卷首位置，否则返回 -1。 */
  static headVolumeAt(volumeStarts: number[], position: number, total: number, reverse: boolean): number {
    const start = TocVolumeFold.volumeOf(volumeStarts, position);
    if (start < 0) return -1;
    return TocVolumeFold.headPosition(volumeStarts, start, total, reverse) === position ? start : -1;
  }

  /** 收起的卷里，position 这一章不进列表时返回 true（卷头那一行仍在列表里）。 */
  static isHidden(volumeStarts: number[], collapsed: number[], position: number, total: number,
    reverse: boolean): boolean {
    if (collapsed.length === 0) return false;
    const start = TocVolumeFold.volumeOf(volumeStarts, position);
    if (start < 0 || collapsed.indexOf(start) < 0) return false;
    return TocVolumeFold.headPosition(volumeStarts, start, total, reverse) !== position;
  }

  /** 收起后仍在列表里、能代表 position 的那一行：没被收起时就是它自己，被收起时是所在卷的卷头行。 */
  static representative(volumeStarts: number[], collapsed: number[], position: number, total: number,
    reverse: boolean): number {
    if (!TocVolumeFold.isHidden(volumeStarts, collapsed, position, total, reverse)) return position;
    const start = TocVolumeFold.volumeOf(volumeStarts, position);
    return TocVolumeFold.headPosition(volumeStarts, start, total, reverse);
  }

  /** 按列表顺序列出要显示的章节位置。 */
  static visiblePositions(volumeStarts: number[], collapsed: number[], total: number, reverse: boolean): number[] {
    const result: number[] = [];
    if (collapsed.length === 0) {
      for (let i = 0; i < total; i++) result.push(reverse ? total - 1 - i : i);
      return result;
    }
    const collapsedSet = new Set<number>(collapsed);
    for (let i = 0; i < total; i++) {
      const position = reverse ? total - 1 - i : i;
      const start = TocVolumeFold.volumeOf(volumeStarts, position);
      if (start < 0 || !collapsedSet.has(start) ||
        TocVolumeFold.headPosition(volumeStarts, start, total, reverse) === position) {
        result.push(position);
      }
    }
    return result;
  }

  /** visiblePositions 的结果里 position 所在的下标；被收起的章节落到所在卷的卷头行。 */
  static displayIndexOf(order: number[], volumeStarts: number[], collapsed: number[], position: number,
    total: number, reverse: boolean): number {
    if (order.length === 0) return 0;
    const target = TocVolumeFold.representative(volumeStarts, collapsed, position, total, reverse);
    let low = 0;
    let high = order.length - 1;
    while (low < high) {
      const mid = (low + high) >> 1;
      if (reverse ? order[mid] > target : order[mid] < target) low = mid + 1;
      else high = mid;
    }
    return low;
  }

  /** 去掉已经不是卷首的位置（目录刷新后卷可能变了）。 */
  static sanitize(volumeStarts: number[], collapsed: number[]): number[] {
    if (collapsed.length === 0) return collapsed;
    const starts = new Set<number>(volumeStarts);
    return collapsed.filter((start: number) => starts.has(start));
  }

  private static memory: Map<string, number[]> = new Map<string, number[]>();

  /**
   * 阅读页与详情页的目录每次打开都重新创建，收起状态按书记在进程内，下次打开沿用。
   * 全部展开也记下来，免得下次又按默认收起。
   */
  static remember(key: string, collapsed: number[]): void {
    if (!key) return;
    TocVolumeFold.memory.set(key, collapsed.slice());
  }

  /** 没记过返回 null，由调用方按 defaultCollapsed 收起。 */
  static recall(key: string): number[] | null {
    const saved = key ? TocVolumeFold.memory.get(key) : undefined;
    return saved ? saved.slice() : null;
  }

  /** 第一次打开目录：只展开章节所在的卷（不在卷里时展开第一卷），其余收起；不到两卷不收起。 */
  static defaultCollapsed(volumeStarts: number[], position: number): number[] {
    const starts = TocVolumeFold.starts(volumeStarts);
    if (starts.length < 2) return [];
    const open = TocVolumeFold.volumeOf(volumeStarts, Math.max(0, position));
    const keep = open >= 0 ? open : starts[0];
    return starts.filter((start: number): boolean => start !== keep);
  }

  /** 是否每一卷都收起了（供“全部收起/展开”按钮显示状态）。 */
  static allCollapsed(volumeStarts: number[], collapsed: number[]): boolean {
    const starts = TocVolumeFold.starts(volumeStarts);
    return starts.length > 0 && starts.every((start: number): boolean => collapsed.indexOf(start) >= 0);
  }
}
