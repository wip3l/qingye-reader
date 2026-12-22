/** 全书里的一处位置：章序 + 章内比例（0..1）。 */
export class BookContentPosition {
  chapterIndex: number = 0;
  chapterRatio: number = 0;
}

/**
 * 按内容多少折算全书进度，用一张“起点表”表示：starts[i] 是第 i 章开头在全书里的比例（0..1），
 * 比章数多一项，最后一项是 1。起点表不可用（为空或长度对不上）时各章等权。
 */
export class BookContentScale {
  /** 比例里小于它的差别当成同一处：百分比存进服务器再取回来会有舍入。 */
  private static readonly EPSILON: number = 1e-7;

  /** 由各章分量（字数）得出起点表；有负数、非数或合计为 0 时返回空数组。分量为 0 的章不占比例。 */
  static fromWeights(weights: number[]): number[] {
    let total = 0;
    for (const weight of weights) {
      if (!(weight >= 0) || !Number.isFinite(weight)) return [];
      total += weight;
    }
    if (!(total > 0)) return [];
    const starts: number[] = [];
    let passed = 0;
    for (const weight of weights) {
      starts.push(passed / total);
      passed += weight;
    }
    starts.push(1);
    return starts;
  }

  static usable(starts: number[] | null | undefined, chapterCount: number): boolean {
    return !!starts && chapterCount > 0 && starts.length === chapterCount + 1;
  }

  /** start..end 之间 ratio 处的比例；读完时正好是 end，不带浮点误差。 */
  static between(start: number, end: number, ratio: number): number {
    const value = BookContentScale.unit(ratio);
    return value >= 1 ? end : start + (end - start) * value;
  }

  /** 章序 + 章内比例 → 全书比例。 */
  static fraction(starts: number[] | null, chapterCount: number, chapterIndex: number, chapterRatio: number): number {
    const count = Math.floor(Number(chapterCount) || 0);
    if (count <= 0) return 0;
    const index = Math.max(0, Math.min(count - 1, Math.floor(Number(chapterIndex) || 0)));
    if (!BookContentScale.usable(starts, count)) {
      return BookContentScale.unit((index + BookContentScale.unit(chapterRatio)) / count);
    }
    const table = starts as number[];
    return BookContentScale.unit(BookContentScale.between(table[index], table[index + 1], chapterRatio));
  }

  /**
   * 全书比例 → 章序 + 章内比例，fraction 的逆运算。
   * 正好在两章交界处时算前一章的末尾：百分比是按“读到这一页的页尾”算的，交界处的人还在前一章最后一页。
   */
  static locate(starts: number[] | null, chapterCount: number, fraction: number): BookContentPosition {
    const position = new BookContentPosition();
    const count = Math.floor(Number(chapterCount) || 0);
    if (count <= 0) return position;
    const value = BookContentScale.unit(fraction);
    if (!BookContentScale.usable(starts, count)) {
      const scaled = value * count;
      position.chapterIndex = Math.max(0, Math.min(count - 1,
        Math.ceil(scaled - BookContentScale.EPSILON * count) - 1));
      position.chapterRatio = BookContentScale.unit(scaled - position.chapterIndex);
      return position;
    }
    const table = starts as number[];
    let index = -1;
    for (let i = 0; i < count; i++) {
      // 不占比例的章（没有文字的页、不在阅读顺序里的附录）落不到。
      if (!(table[i + 1] > table[i])) continue;
      index = i;
      if (value <= table[i + 1] + BookContentScale.EPSILON) break;
    }
    if (index < 0) return position;
    position.chapterIndex = index;
    position.chapterRatio = BookContentScale.unit((value - table[index]) / (table[index + 1] - table[index]));
    return position;
  }

  private static unit(value: number): number {
    const number = Number(value);
    if (!Number.isFinite(number) || number <= 0) return 0;
    return number >= 1 ? 1 : number;
  }
}
