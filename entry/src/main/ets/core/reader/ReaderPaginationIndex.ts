/** Source offsets stay in UTF-16 units, matching substring, selection and persisted reading progress. */
export interface ReaderPaginationBoundary {
  sourceStart: number;
  sourceEnd: number;
}

export interface ReaderPaginationIndexState {
  source: string;
  pages: string[];
  starts: number[];
  ends: number[];
  cursor?: number;
  complete?: boolean;
}

export class ReaderPaginationIndex {
  /**
   * 接下来要排的那一页离目标超过 margin 页：可以先只定断页，显示内容以后再补。目标有字符位置（targetOffset >= 0）
   * 就按它算，用已排各页的平均字数折成页数；否则按页码。还没有页时不算远，章首照常排。
   */
  static farFrom(state: ReaderPaginationIndexState, targetPage: number, targetOffset: number, margin: number): boolean {
    const count = state.ends.length;
    if (count === 0) return false;
    if (targetOffset < 0) return Math.abs(targetPage - count) > margin;
    const end = state.ends[count - 1];
    return Math.abs(targetOffset - end) > margin * Math.max(1, end / count);
  }

  /** Only the previous tail can change when a new measured page is appended. */
  static append(state: ReaderPaginationIndexState, boundaries: ReaderPaginationBoundary[], complete: boolean): void {
    if (state.pages.length > boundaries.length) {
      state.pages = [];
      state.starts = [];
      state.ends = [];
    }
    const first = Math.max(0, state.pages.length - 1);
    for (let index = first; index < boundaries.length; index++) {
      const page = boundaries[index];
      const start = index === 0 ? 0 : Math.max(state.starts[index - 1], page.sourceStart);
      const nextStart = index + 1 < boundaries.length ? boundaries[index + 1].sourceStart :
        (complete ? state.source.length : page.sourceEnd);
      const end = Math.max(start, Math.min(state.source.length, nextStart > start ? nextStart : page.sourceEnd));
      page.sourceStart = start;
      page.sourceEnd = end;
      state.starts[index] = start;
      state.ends[index] = end;
      state.pages[index] = state.source.substring(start, end);
    }
    if (state.pages.length === 0 && state.source && complete) {
      state.pages.push(state.source);
      state.starts.push(0);
      state.ends.push(state.source.length);
    }
    state.cursor = state.ends.length > 0 ? state.ends[state.ends.length - 1] : 0;
    state.complete = complete;
  }
}
