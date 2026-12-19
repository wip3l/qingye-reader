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

export class ShelfCaseMultiPushPlan {
  pushes: Map<string, ShelfCasePush> = new Map<string, ShelfCasePush>();
  /** 抽出的书（按它的第一个 key）自己往右（正）或往左（负）挪多少。 */
  shifts: Map<string, number> = new Map<string, number>();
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
   * 同一层同时抽出好几本（预先抽出的最近阅读）：从左到右一本本抽，每本按 plan 挤开当时的其他东西（已抽出的书按
   * 抽出后的宽度算），挪动累加。spans 含抽出的书本身，按 left 从小到大；pulled 是抽出的书在 spans 里的下标，
   * leads、reaches 是各自抽出到头时占的那一段从 left 起的两头（leads 往右收进一点为正）。返回其他东西的挪动（rank 取最先被推到的那次），以及每本抽出的书
   * 自己挪多少（按它的第一个 key）。
   */
  static planMany(spans: ShelfCaseSpan[], pulled: number[], leads: number[], reaches: number[],
    width: number): ShelfCaseMultiPushPlan {
    const result = new ShelfCaseMultiPushPlan();
    if (pulled.length === 0) return result;
    const left = spans.map((span: ShelfCaseSpan): number => span.left);
    const right = spans.map((span: ShelfCaseSpan): number => span.right);
    const offsets = spans.map((): number => 0);
    const ranks = spans.map((): number => -1);
    const order = pulled.map((at: number, i: number): number[] => [at, reaches[i], leads[i]])
      .sort((a: number[], b: number[]): number => spans[a[0]].left - spans[b[0]].left);
    for (const entry of order) {
      const at = entry[0];
      const reach = entry[1];
      const others: ShelfCaseSpan[] = [];
      const owners: number[] = [];
      let index = 0;
      spans.forEach((span: ShelfCaseSpan, j: number): void => {
        if (j === at) {
          index = others.length;
          return;
        }
        const moved = new ShelfCaseSpan();
        moved.keys = [`#${j}`];
        moved.left = left[j];
        moved.right = right[j];
        moved.sways = span.sways;
        others.push(moved);
        owners.push(j);
      });
      const plan = ShelfCasePushPlanner.plan(others, index, left[at] + entry[2], left[at] + reach, width);
      others.forEach((moved: ShelfCaseSpan, k: number): void => {
        const push = plan.pushes.get(moved.keys[0]);
        if (!push) return;
        const j = owners[k];
        offsets[j] += push.dx;
        left[j] += push.dx;
        right[j] += push.dx;
        ranks[j] = ranks[j] < 0 ? push.rank : Math.min(ranks[j], push.rank);
      });
      offsets[at] += plan.shift;
      left[at] += plan.shift;
      right[at] = left[at] + reach;
    }
    const isPulled = (j: number): boolean => pulled.includes(j);
    spans.forEach((span: ShelfCaseSpan, j: number): void => {
      if (Math.abs(offsets[j]) < 0.5 || span.keys.length === 0) return;
      if (isPulled(j)) {
        result.shifts.set(span.keys[0], offsets[j]);
        return;
      }
      const push = new ShelfCasePush();
      push.dx = offsets[j];
      push.rank = Math.max(0, ranks[j]);
      push.sways = span.sways;
      span.keys.forEach((key: string): void => {
        result.pushes.set(key, push);
      });
    });
    return result;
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

/**
 * 被推到的书晃一下的角度：往倒向那边晃到 peak（150ms 缓出）、回摆到 -0.3·peak（170ms 缓入缓出）、站稳（230ms 缓出）。
 * 书架页用一个逐帧的动画量推着时间算角度，不用 keyframeAnimateTo：那个每加一段关键帧都要把整页先刷一遍，
 * 3D 书的相机开着时每刷一遍还要等 3D 画面同步一次（真机每次 6–10ms），三本书一起晃要卡住将近 100ms，书迟迟不动。
 */
export class ShelfCaseSway {
  static readonly DURATION: number = 550;

  /** 第 rank 件从抽出开始晚多少毫秒才晃（对着它开始挪的那一刻）。 */
  static delay(rank: number): number {
    return 110 + rank * 55;
  }

  /** elapsed：从这件开始晃算起的毫秒数，不在 0–DURATION 之间时为 0。 */
  static angle(elapsed: number, peak: number): number {
    if (elapsed <= 0 || elapsed >= ShelfCaseSway.DURATION) return 0;
    if (elapsed < 150) return peak * ShelfCaseSway.bezier(0, 0.58, elapsed / 150);
    if (elapsed < 320) return peak + (-0.3 * peak - peak) * ShelfCaseSway.bezier(0.42, 0.58, (elapsed - 150) / 170);
    return -0.3 * peak * (1 - ShelfCaseSway.bezier(0, 0.58, (elapsed - 320) / 230));
  }

  /** cubic-bezier(x1, 0, x2, 1) 在横坐标 t 处的值（缓入、缓出、缓入缓出都是这一族）。 */
  static bezier(x1: number, x2: number, t: number): number {
    const x = Math.max(0, Math.min(1, t));
    const at = (p1: number, p2: number, s: number): number =>
      3 * p1 * s * (1 - s) * (1 - s) + 3 * p2 * s * s * (1 - s) + s * s * s;
    let lo = 0;
    let hi = 1;
    let s = x;
    for (let i = 0; i < 24; i++) {
      s = (lo + hi) / 2;
      if (at(x1, x2, s) < x) lo = s;
      else hi = s;
    }
    return at(0, 1, s);
  }
}
