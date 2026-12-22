/** 阅读顺序里的一个内文文件；size 为解压后的字节数，不在正文阅读顺序里（linear="no"）的记 0。 */
export class EpubScaleFile {
  path: string = '';
  size: number = 0;
}

/** 一章从哪个文件的哪里开始；ratio 是章首锚点在文件里的比例，从文件开头开始为 0。 */
export class EpubScaleChapter {
  path: string = '';
  ratio: number = 0;
}

/**
 * EPUB 各章在全书里的起点表（见 BookContentScale）：按内文文件的字节数折算，与 BookOrbit 网页阅读器
 * （foliate-js 的 SectionProgress）同一口径，两边的百分比才对得上。
 */
export class EpubContentScale {
  /** 文件大小都是 0，或没有一章能对上文件时返回空数组。 */
  static starts(files: EpubScaleFile[], chapters: EpubScaleChapter[]): number[] {
    const before = new Map<string, number>();
    const sizes = new Map<string, number>();
    let total = 0;
    for (const file of files) {
      const size = file.size > 0 && Number.isFinite(file.size) ? file.size : 0;
      // 同一个文件在阅读顺序里出现两次时，章节对应第一次。
      if (!before.has(file.path)) {
        before.set(file.path, total);
        sizes.set(file.path, size);
      }
      total += size;
    }
    if (!(total > 0) || chapters.length === 0) return [];
    const starts: number[] = [];
    let last = 0;
    let matched = 0;
    for (const chapter of chapters) {
      const offset = before.get(chapter.path);
      if (offset !== undefined) {
        matched++;
        const ratio = Math.max(0, Math.min(1, Number(chapter.ratio) || 0));
        last = Math.max(last, Math.min(1, (offset + (sizes.get(chapter.path) || 0) * ratio) / total));
      }
      starts.push(last);
    }
    if (matched === 0) return [];
    starts.push(1);
    return starts;
  }
}
