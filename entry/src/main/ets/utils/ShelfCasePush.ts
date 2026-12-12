/**
 * 书柜里抽出一本书时，同一层两侧的东西怎么让位（纯计算，书架页按它平移各件）。
 *
 * 像真的在搁板上推书：书转出封面后要占 [lo, hi] 这一段，右边的东西先往右让——中间留的空先被吃掉，挨上了才推着
 * 后面的一起走；推到这一层右端还不够，书本身往左挪，左边的东西再往左让，同样先吃掉空。两边都到头了还不够，
 * 就让书盖住一点（左边的东西贴着左端不再挤）。
 */
export class ShelfCaseSpan {
  /** 这件东西的件 key（平放的一摞是每本一个，书挡是让位表里的 key）。 */
  keys: string[] = [];
  left: number = 0;
  right: number = 0;
  /** 立着、没斜靠的书：被碰到时可以晃一下。 */
  sways: boolean = false;
}

export class ShelfCasePush {
  /** 抽出到头时往右（正）或往左（负）挪多少。 */
  dx: number = 0;
  /** 从近到远第几件被推到（0 是挨着书的那件）。 */
  rank: number = 0;
  sways: boolean = false;
}

export class ShelfCasePushPlan {
  pushes: Map<string, ShelfCasePush> = new Map<string, ShelfCasePush>();
  /** 书本身往右（正）或往左（负）挪多少。 */
  shift: number = 0;
}

export class ShelfCasePushPlanner {
  /**
   * spans：这一层除抽出的书以外的东西，按 left 从小到大；index：抽出的书原来插在 spans 的第几个之前；
   * lo、hi：书抽出到头时要占的那一段；width：这一层能放东西的宽度（0 到 width）。
   */
  static plan(spans: ShelfCaseSpan[], index: number, lo: number, hi: number, width: number): ShelfCasePushPlan {
    const right = spans.slice(index);
    const left = spans.slice(0, index).reverse();
    const pushRight = (edge: number): number[] => {
      const out: number[] = [];
      let cursor = edge;
      for (const span of right) {
        const at = Math.max(span.left, cursor);
        out.push(at - span.left);
        cursor = at + (span.right - span.left);
      }
      return out;
    };
    const pushLeft = (edge: number): number[] => {
      const out: number[] = [];
      let cursor = edge;
      for (const span of left) {
        const at = Math.min(span.right, cursor);
        out.push(at - span.right);
        cursor = at - (span.right - span.left);
      }
      return out;
    };
    const overRight = (edge: number): number => {
      let cursor = edge;
      for (const span of right) cursor = Math.max(span.left, cursor) + (span.right - span.left);
      return Math.max(0, cursor - width);
    };
    const overLeft = (edge: number): number => {
      let cursor = edge;
      for (const span of left) cursor = Math.min(span.right, cursor) - (span.right - span.left);
      return Math.max(0, -cursor);
    };
    let shift = -overRight(hi);
    // 往左挪也只挪到左边刚好挤满为止，再多书就盖住左边一点。
    const tooFar = overLeft(lo + shift);
    if (tooFar > 0) shift = Math.min(0, shift + tooFar);
    const rightDx = pushRight(hi + shift);
    const leftDx = pushLeft(lo + shift);
    // 两边都挤到头还不够：各自贴着这一层的两端，不再往外推，书盖住一点。
    const rightOver = overRight(hi + shift);
    const leftOver = overLeft(lo + shift);
    const plan = new ShelfCasePushPlan();
    plan.shift = shift;
    const record = (list: ShelfCaseSpan[], moves: number[], extra: number): void => {
      let rank = 0;
      list.forEach((span: ShelfCaseSpan, at: number): void => {
        const dx = moves[at] + extra;
        if (Math.abs(dx) < 0.5) return;
        const push = new ShelfCasePush();
        push.dx = dx;
        push.rank = rank++;
        push.sways = span.sways;
        span.keys.forEach((key: string): void => {
          plan.pushes.set(key, push);
        });
      });
    };
    record(right, rightDx, -rightOver);
    record(left, leftDx, leftOver);
    return plan;
  }

  /**
   * 第 rank 件在抽出进度 progress（0–1）时挪到全程的几成：近的先动、远的晚一点，抽出时带一点回弹；
   * 放回时（outward 为 false）不回弹。
   */
  static amount(progress: number, rank: number, outward: boolean): number {
    const delay = Math.min(0.3, rank * 0.07);
    const x = Math.max(0, Math.min(1, (progress - delay) / (1 - delay)));
    if (!outward) return x;
    // back-out：冲过一点再回来，最多约 6%。
    const c1 = 1.1;
    const c3 = c1 + 1;
    return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2);
  }
}
