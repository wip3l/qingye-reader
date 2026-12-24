export class MembershipState {
  periodId: string = '';
  sku: string = '';
  anchorAt: number = 0;
  paidMonths: number = 0;
  expiresAt: number | null = null;
  revision: number = 0;
}

export class MembershipCycle {
  index: number = 0;
  startsAt: number = 0;
  endsAt: number = 0;
}

export class MembershipClaim {
  tier: string = '';
  chars: number = 0;
}

export class MembershipBenefits {
  animatedAvatar: boolean = false;
  standardGiftChars: number = 0;
  premiumGiftChars: number = 0;
  sourceCount: number | null = 50;
  sourceBytes: number | null = 50 * 1024;
  cloudStorageBytes: number = 0;
  monthlyDownloadBytes: number = 0;
}

export class MembershipSnapshot {
  state: MembershipState | null = null;
  active: boolean = false;
  restricted: boolean = false;
  cycle: MembershipCycle | null = null;
  /** 礼包按北京时间自然月领取，endsAt 为下月一日零点（不含）；cycle 保留旧开通日周期供兼容。 */
  giftCycle: MembershipCycle | null = null;
  /** 当前时刻由哪个商品覆盖；定期会员续费后 state.sku 只是最后一次购买的商品。 */
  tierSku: string | null = null;
  claim: MembershipClaim | null = null;
  benefits: MembershipBenefits = new MembershipBenefits();
  serverNow: number = 0;
}

export class MembershipPromotion {
  pricePoints: number = 0;
  label: string = '';
  startsAt: number = 0;
  endsAt: number = 0;
}

export class MembershipProduct {
  sku: string = '';
  name: string = '';
  /** 原价；当前实际扣点见 pricePoints（活动期间更低）。 */
  points: number = 0;
  pricePoints: number = 0;
  months: number | null = null;
  tier: string = '';
  salesEnabled: boolean = false;
  /** 计划开售时间；null 表示由服务端手动开关。 */
  salesStartsAt: number | null = null;
  /** 进行中或即将开始的活动价。 */
  promotion: MembershipPromotion | null = null;
}

export class MembershipCatalog {
  products: MembershipProduct[] = [];
}

export class MembershipQuote {
  quoteId: string = '';
  sku: string = '';
  expiresAt: number = 0;
  listPoints: number = 0;
  creditPoints: number = 0;
  /** 自动用券抵扣的点数；旧服务端不返回。 */
  couponPoints: number = 0;
  payablePoints: number = 0;
}

export class MembershipOrder {
  id: string = '';
  sku: string = '';
  pointsSpent: number = 0;
  creditPoints: number = 0;
  createdAt: number = 0;
}
export class MembershipOrderList { orders: MembershipOrder[] = []; }

/** 华为自动续期订阅的状态，由服务端定时向华为查询；没有生效中的订阅时账号快照里为 null。 */
export class HuaweiSubscriptionInfo {
  productId: string = '';
  sku: string | null = null;
  /** 华为订阅状态：1 生效中、3 尝试扣费。 */
  status: string = '';
  expiresAt: number | null = null;
  autoRenew: boolean = false;
  renewProductId: string | null = null;
  /** 下期续费价格，单位分。 */
  renewalPriceFen: number | null = null;
}

/** 华为商店里的会员商品：productType 1 非消耗型（终身），2 自动续期订阅（月度、年度）。 */
export class HuaweiMemberProduct {
  productId: string = '';
  sku: string = '';
  productType: number = 0;
  listPoints: number = 0;
  salesEnabled: boolean = false;
}

export class HuaweiMemberConfig {
  products: HuaweiMemberProduct[] = [];
  /** 下单时传给华为的账号标识（账号 ID 的哈希），订阅续费靠它归到这个账号。 */
  developerPayload: string = '';
  /** 服务端能给促销优惠签名；旧服务端不返回，此时不显示也不使用促销价，照旧按原价付款。 */
  offersSupported?: boolean = false;
}

/**
 * 一笔华为会员订单的处理结果。status：OPENED 已开通；CREDITED 已记成充值点但没开通（见 membershipError）；
 * DUPLICATE 之前处理过；OTHER_ACCOUNT 属于另一个轻页账号；NOT_PAID 没有付款（已退款等）。
 */
export class HuaweiMemberDelivery {
  purchaseOrderId: string = '';
  purchaseToken: string = '';
  productId: string = '';
  productType: number = 0;
  sku: string = '';
  status: string = '';
  creditedPoints: number = 0;
  leftoverPoints: number = 0;
  membershipError: string | null = null;
  needsFinish: boolean = false;
}
