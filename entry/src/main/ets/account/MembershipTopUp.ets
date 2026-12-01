/**
 * 充值差额后开通/升级：华为支付只能按充值商品的固定档位收款，差额要用若干笔充值凑出来。
 * 这里只算方案，不发起支付；多充的点数留在充值点。
 */
export class TopUpPlan {
  /** 依次要买的充值档位（点数），每一项是一笔单独确认的华为支付。 */
  tiers: number[] = [];
  points: number = 0;
  /** 开通后剩在充值点里的点数。 */
  leftover: number = 0;
  /** RECOMMENDED 一次付清的最小档，EXACT 两笔以内补齐且更省，LARGER 再大一档。 */
  kind: string = '';
}

export class MembershipTopUp {
  /**
   * 按差额给出至多三种方案：笔数最少里点数最少的（推荐）；不比推荐多一笔、但更省的组合；只需一笔时再大一档。
   * tiers 是可买的充值档位点数，顺序不限；差额不是正数或没有档位时返回空。
   */
  static plans(shortfall: number, tiers: number[]): TopUpPlan[] {
    const sorted = tiers.filter((value: number) => value > 0).sort((a: number, b: number) => a - b);
    if (shortfall <= 0 || sorted.length === 0) return [];
    const largest = sorted[sorted.length - 1];
    const payments = Math.ceil(shortfall / largest);
    const recommended: number[] = [];
    for (let i = 0; i < payments - 1; i++) recommended.push(largest);
    const remainder = shortfall - largest * (payments - 1);
    recommended.push(sorted.find((value: number) => value >= remainder) ?? largest);
    const result: TopUpPlan[] = [MembershipTopUp.plan(recommended, shortfall, 'RECOMMENDED')];

    const exact = MembershipTopUp.fewestCovering(shortfall, sorted, payments + 1);
    if (exact.length > 0 && MembershipTopUp.sum(exact) < result[0].points) {
      result.push(MembershipTopUp.plan(exact, shortfall, 'EXACT'));
    }
    if (payments === 1) {
      const larger = sorted.find((value: number) => value > recommended[0]);
      if (larger !== undefined) result.push(MembershipTopUp.plan([larger], shortfall, 'LARGER'));
    }
    return result;
  }

  /** 凑够差额、总点数最少的组合（同样点数时笔数最少），笔数不超过 maxPayments；从大到小排。 */
  static fewestCovering(shortfall: number, sorted: number[], maxPayments: number): number[] {
    const smallest = sorted[0];
    const target = Math.ceil(shortfall / smallest) * smallest;
    const limit = target + sorted[sorted.length - 1];
    // count[v]：凑出 v 点最少几笔；last[v]：最后一笔的档位。
    const count: number[] = new Array<number>(limit + 1).fill(Number.MAX_SAFE_INTEGER);
    const last: number[] = new Array<number>(limit + 1).fill(0);
    count[0] = 0;
    for (let value = 1; value <= limit; value++) {
      for (const tier of sorted) {
        if (tier > value || count[value - tier] === Number.MAX_SAFE_INTEGER) continue;
        if (count[value - tier] + 1 < count[value]) {
          count[value] = count[value - tier] + 1;
          last[value] = tier;
        }
      }
    }
    for (let value = shortfall; value <= limit; value++) {
      if (count[value] > maxPayments) continue;
      const picked: number[] = [];
      let rest = value;
      while (rest > 0) {
        picked.push(last[rest]);
        rest -= last[rest];
      }
      return picked.sort((a: number, b: number) => b - a);
    }
    return [];
  }

  static plan(tiers: number[], shortfall: number, kind: string): TopUpPlan {
    const plan = new TopUpPlan();
    plan.tiers = tiers;
    plan.points = MembershipTopUp.sum(tiers);
    plan.leftover = plan.points - shortfall;
    plan.kind = kind;
    return plan;
  }

  static sum(values: number[]): number {
    return values.reduce((total: number, value: number) => total + value, 0);
  }
}
