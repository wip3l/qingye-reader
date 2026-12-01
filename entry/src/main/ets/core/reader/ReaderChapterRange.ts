/** 解析用户输入的章节范围（纯逻辑）。 */
export class ReaderChapterRange {
  /**
   * 把 "1-10"、"1,3,5-8"、"3 至 9" 这类输入解析成去重、升序的章节下标（从 0 开始）。
   * 任何一段无法识别或越界都视为整体无效，返回空数组，由调用方提示重新输入。
   */
  static parse(raw: string, total: number): number[] {
    const value = (raw || '').trim();
    if (!value || total <= 0) return [];
    const normalized = value.replace(/[，、；;]/g, ',').replace(/[～至]/g, '-');
    const result = new Set<number>();
    for (const part of normalized.split(/[\s,]+/)) {
      if (!part) continue;
      const range = part.match(/^(\d+)\s*-\s*(\d+)$/);
      if (range) {
        const start = Number.parseInt(range[1], 10);
        const end = Number.parseInt(range[2], 10);
        if (start < 1 || end < 1 || start > total || end > total) return [];
        const low = Math.min(start, end);
        const high = Math.max(start, end);
        for (let chapterNumber = low; chapterNumber <= high; chapterNumber++) {
          result.add(chapterNumber - 1);
        }
        continue;
      }
      if (!/^\d+$/.test(part)) return [];
      const chapterNumber = Number.parseInt(part, 10);
      if (chapterNumber < 1 || chapterNumber > total) return [];
      result.add(chapterNumber - 1);
    }
    return Array.from(result).sort((left: number, right: number) => left - right);
  }

  /** 从 start 下标（含）到目录末尾里还没缓存的章节下标，供"从阅读位置缓存"使用。 */
  static uncachedFrom(chapters: CacheMarked[], start: number): number[] {
    const result: number[] = [];
    for (let index = Math.max(0, start); index < chapters.length; index++) {
      if (!(chapters[index].cacheDate > 0)) result.push(index);
    }
    return result;
  }

  /** "从阅读位置缓存"按钮下的说明，如 "第848章起 · 116章待缓存"。章号按目录顺序从 1 数，与范围输入一致。 */
  static fromPositionHint(chapters: CacheMarked[], start: number, pendingWord: string = '待缓存',
    doneText: string = '已全部缓存'): string {
    const pending = ReaderChapterRange.uncachedFrom(chapters, start).length;
    return `第${Math.max(0, start) + 1}章起 · ${pending > 0 ? `${pending}章${pendingWord}` : doneText}`;
  }
}

/** 只关心是否已缓存的章节形状（BookChapter 满足）。 */
export interface CacheMarked {
  cacheDate: number;
}
