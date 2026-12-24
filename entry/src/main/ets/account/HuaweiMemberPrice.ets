/** 华为商店给出的价格文字去掉多余的零，如“¥64.50”写成“¥64.5”、“¥6.00”写成“¥6”。 */
function trimPrice(text: string): string {
  return text.replace(/\.00$/, '').replace(/(\.\d)0$/, '$1');
}

/** 华为后台给终身会员设的一档“促销优惠”。 */
export class HuaweiMemberOffer {
  offerId: string = '';
  localPrice: string = '';
  /** 促销价折成的充值点（1 元 = 10 点）。 */
  points: number = 0;

  displayPrice(): string {
    return trimPrice(this.localPrice);
  }
}

/** 华为商店里一档会员的价格：localPrice 是原价，offers 是进行中的促销优惠。 */
export class HuaweiMemberPrice {
  /** 华为给的微单位价格是实际价格 × 1,000,000，1 元 = 10 点。 */
  private static readonly MICRO_PER_POINT: number = 100000;
  localPrice: string = '';
  offers: HuaweiMemberOffer[] = [];

  displayPrice(): string {
    return trimPrice(this.localPrice);
  }

  /** 只收人民币的：别的币种折不成点数，没法判断付完能不能开通，仍按原价付款。 */
  addOffer(offerId: string, localPrice: string, microPrice: number, currency: string): void {
    const points = Math.floor(microPrice / HuaweiMemberPrice.MICRO_PER_POINT);
    if (!offerId || !localPrice || currency !== 'CNY' || !(points > 0)) return;
    const offer = new HuaweiMemberOffer();
    offer.offerId = offerId;
    offer.localPrice = localPrice;
    offer.points = points;
    this.offers.push(offer);
  }

  /**
   * 最便宜的可用优惠。pricePoints 是服务端当前的活动价：付得比它少会开不出会员，这样的优惠跳过；
   * 服务端没有活动时它等于原价，也就没有优惠可用。
   */
  bestOffer(pricePoints: number): HuaweiMemberOffer | null {
    let best: HuaweiMemberOffer | null = null;
    for (const offer of this.offers) {
      if (offer.points >= pricePoints && (best === null || offer.points < best.points)) best = offer;
    }
    return best;
  }
}
