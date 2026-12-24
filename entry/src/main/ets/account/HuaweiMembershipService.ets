import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { iap } from '@kit.IAPKit';
import { AccountCommerceApi } from './AccountCommerceApi';
import { AccountSessionStore } from './AccountSessionStore';
import { HuaweiMemberOffer, HuaweiMemberPrice } from './HuaweiMemberPrice';
import { HuaweiMemberConfig, HuaweiMemberDelivery, HuaweiMemberProduct } from './MembershipModels';

class PurchaseQuery {
  productType: iap.ProductType;
  queryType: iap.PurchaseQueryType;

  constructor(productType: iap.ProductType, queryType: iap.PurchaseQueryType) {
    this.productType = productType;
    this.queryType = queryType;
  }
}

/**
 * 华为应用内直购会员：月度、年度是自动续期订阅，终身、终身超级是非消耗型商品。
 * 付款后把 purchaseData 原样交给服务端，服务端验单、按实付记充值点并在同一事务里开通会员；
 * 扣不完（升级抵扣、活动价、自动用券）或开通不了时点数留在充值点。终身商品由这里 finishPurchase，
 * 订阅由服务端向华为确认发货，续费也由服务端定时去查，这里打开会员页时再补报一次。
 */
export class HuaweiMembershipService {
  private static config: HuaweiMemberConfig | null = null;
  private static configUserId: string = '';
  private static prices: Map<string, HuaweiMemberPrice> = new Map<string, HuaweiMemberPrice>();

  static async memberConfig(): Promise<HuaweiMemberConfig> {
    const userId = AccountSessionStore.account().userId;
    if (!userId || !AccountSessionStore.isLoggedIn()) throw new Error('请先登录');
    const cached = HuaweiMembershipService.config;
    if (cached && HuaweiMembershipService.configUserId === userId) return cached;
    const config = await AccountCommerceApi.fetchHuaweiMemberConfig(AccountSessionStore.token());
    config.products = config.products || [];
    HuaweiMembershipService.config = config;
    HuaweiMembershipService.configUserId = userId;
    return config;
  }

  /** 本次运行里已为当前账号拿到过商品配置：重新打开会员页时先按它显示两个支付按钮，不必等网络。 */
  static cachedReady(): boolean {
    const config = HuaweiMembershipService.config;
    return config !== null && config.products.length > 0 &&
      HuaweiMembershipService.configUserId === AccountSessionStore.account().userId;
  }

  /** 上次查到的华为价格，按会员档位；没查到过时是空价格。 */
  static cachedPrice(sku: string): HuaweiMemberPrice {
    return HuaweiMembershipService.prices.get(sku) || new HuaweiMemberPrice();
  }

  static product(config: HuaweiMemberConfig, sku: string): HuaweiMemberProduct | undefined {
    return config.products.find((item: HuaweiMemberProduct) => item.sku === sku);
  }

  /**
   * 向华为查价格与进行中的促销优惠，结果从 cachedPrice 取；查不到的档位保留上次的结果，从没查到过的由界面用
   * 原价点数 ÷ 10 兜底。传 sku 时只查那一档。
   */
  static async loadPrices(context: common.UIAbilityContext, sku: string = ''): Promise<void> {
    const config = await HuaweiMembershipService.memberConfig();
    const types: iap.ProductType[] = [iap.ProductType.AUTORENEWABLE, iap.ProductType.NONCONSUMABLE];
    for (const type of types) {
      const ids = config.products.filter((item: HuaweiMemberProduct) => item.productType === type &&
        (!sku || item.sku === sku))
        .map((item: HuaweiMemberProduct): string => item.productId);
      if (ids.length === 0) continue;
      try {
        const remote = await iap.queryProducts(context, { productType: type, productIds: ids });
        for (const item of remote) {
          const product = config.products.find((candidate: HuaweiMemberProduct) => candidate.productId === item.id);
          if (!product || !item.localPrice) continue;
          const price = new HuaweiMemberPrice();
          price.localPrice = item.localPrice;
          // 非自动续期商品的促销优惠：接口里的 localPrice 仍是原价，促销价只在 promotionalOffers 里。
          if (config.offersSupported && type === iap.ProductType.NONCONSUMABLE) {
            for (const offer of item.promotionalOffers || []) {
              price.addOffer(offer.offerId, offer.localPrice, offer.microPrice, item.currency);
            }
          }
          console.info(`华为会员价格 ${product.sku}: ${price.localPrice}，促销优惠 ` +
            `${price.offers.map((offer: HuaweiMemberOffer): string => `${offer.offerId}=${offer.localPrice}`).join('、') || '无'}`);
          HuaweiMembershipService.prices.set(product.sku, price);
        }
      } catch (e) {
        console.warn('查询华为会员商品失败:', e);
      }
    }
  }

  /**
   * 拉起华为支付并处理结果。offer 是页面上显示的促销优惠：必须带上它的标识和服务端签名，华为才按促销价收款；
   * 签不了名时直接报错，不会悄悄改按原价收。用户取消或支付失败时抛出华为的 BusinessError。
   */
  static async purchase(context: common.UIAbilityContext, sku: string,
    offer: HuaweiMemberOffer | null = null): Promise<HuaweiMemberDelivery[]> {
    const config = await HuaweiMembershipService.memberConfig();
    const product = HuaweiMembershipService.product(config, sku);
    if (!product || !product.salesEnabled) throw new Error('该会员暂不支持华为支付，可用充值点开通');
    const parameter: iap.PurchaseParameter = {
      productId: product.productId,
      productType: product.productType as iap.ProductType,
      developerPayload: config.developerPayload
    };
    if (offer) {
      parameter.promotionalOfferId = offer.offerId;
      parameter.jwsRepresentation = await AccountCommerceApi.signHuaweiOffer(sku, offer.offerId, offer.points,
        AccountSessionStore.token());
    }
    let purchaseData = '';
    try {
      const result = await iap.createPurchase(context, parameter);
      purchaseData = result.purchaseData;
    } catch (e) {
      const error = e as BusinessError;
      if (error.code === iap.IAPErrorCode.INVALID_PROMOTIONAL_OFFER) {
        console.warn('华为拒绝了促销优惠:', error.message);
        throw new Error('活动价已变化，请刷新后再试');
      }
      if (error.code !== iap.IAPErrorCode.PRODUCT_OWNED && error.code !== iap.IAPErrorCode.SYSTEM_ERROR) throw e as Error;
      // 已付款但上次没处理完（掉单）时华为会报“已拥有”：先补报，补上了就算这次成功。
      const recovered = await HuaweiMembershipService.recover(context);
      const mine = recovered.filter((item: HuaweiMemberDelivery) => item.sku === sku &&
        (item.status === 'OPENED' || item.status === 'CREDITED'));
      if (mine.length > 0) return mine;
      if (error.code === iap.IAPErrorCode.PRODUCT_OWNED) {
        throw new Error(product.productType === iap.ProductType.NONCONSUMABLE ?
          '这个华为账号已经买过该会员，可改用充值点开通' : '这个华为账号已在订阅该会员，可在华为订阅管理中查看');
      }
      throw e as Error;
    }
    return HuaweiMembershipService.deliver(context, purchaseData);
  }

  static async deliver(context: common.UIAbilityContext, purchaseData: string): Promise<HuaweiMemberDelivery[]> {
    const userId = AccountSessionStore.account().userId;
    if (!userId || !AccountSessionStore.isLoggedIn()) throw new Error('请先登录');
    const response = await AccountCommerceApi.deliverHuaweiMembership(purchaseData, AccountSessionStore.token());
    if (AccountSessionStore.account().userId === userId) {
      await AccountSessionStore.updateSnapshot(context, response.account);
    }
    for (const order of response.orders) {
      if (!order.needsFinish) continue;
      try {
        await iap.finishPurchase(context, {
          productType: order.productType as iap.ProductType,
          purchaseToken: order.purchaseToken,
          purchaseOrderId: order.purchaseOrderId
        });
      } catch (e) {
        // 没确认的订单下次打开会员页会再报一次，服务端不会重复处理。
        console.warn('确认华为会员订单失败:', e);
      }
    }
    return response.orders;
  }

  /** 补报华为侧还没处理完的会员订单：未确认的终身订单、未确认的订阅与生效中的订阅（含续费）。 */
  static async recover(context: common.UIAbilityContext): Promise<HuaweiMemberDelivery[]> {
    const delivered: HuaweiMemberDelivery[] = [];
    if (!AccountSessionStore.isLoggedIn()) return delivered;
    const queries: PurchaseQuery[] = [
      new PurchaseQuery(iap.ProductType.NONCONSUMABLE, iap.PurchaseQueryType.UNFINISHED),
      new PurchaseQuery(iap.ProductType.AUTORENEWABLE, iap.PurchaseQueryType.UNFINISHED),
      new PurchaseQuery(iap.ProductType.AUTORENEWABLE, iap.PurchaseQueryType.CURRENT_ENTITLEMENT)
    ];
    const seen = new Set<string>();
    for (const query of queries) {
      let list: string[] = [];
      try {
        const result = await iap.queryPurchases(context, { productType: query.productType, queryType: query.queryType });
        list = result.purchaseDataList || [];
      } catch (e) {
        console.warn('查询华为会员订单失败:', e);
        continue;
      }
      for (const purchaseData of list) {
        if (seen.has(purchaseData)) continue;
        seen.add(purchaseData);
        try {
          const orders = await HuaweiMembershipService.deliver(context, purchaseData);
          for (const order of orders) delivered.push(order);
        } catch (e) {
          console.warn('补报华为会员订单失败:', e);
        }
      }
    }
    return delivered;
  }

  /** 打开华为的订阅管理页（取消或恢复自动续费）。 */
  static async manageSubscriptions(context: common.UIAbilityContext): Promise<void> {
    await iap.showManagedSubscriptions(context, { windowScreenMode: iap.WindowScreenMode.FULLSCREEN });
  }

  static clearCache(): void {
    HuaweiMembershipService.config = null;
    HuaweiMembershipService.configUserId = '';
    HuaweiMembershipService.prices.clear();
  }
}
