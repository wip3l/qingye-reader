import { createHash } from 'node:crypto';
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { PurchaseOrderPayload, SubGroupStatusPayload, SubscriptionStatusPayload } from './iap.js';
import { MembershipError, MembershipSku, membershipProduct } from './membershipPolicy.js';
import type { MembershipSalesPilot } from './membershipSales.js';
import { MembershipDb, membershipPrice, paidOrderPrice, purchaseMembership, quoteMembership } from './membershipService.js';
import { creditPaidPoints, reversePaidCredit } from './pointCredit.js';

/**
 * 华为应用内直购会员。月度、年度是自动续期订阅，终身、终身超级是非消耗型商品。
 *
 * 每笔华为订单按实付记入充值点（1 元 = 10 点），再在同一事务里走与点数开通完全相同的报价和购买；
 * 活动价按付款那一刻算，到账晚了不受影响；升级抵扣、自动用券让实付点数变少时，差额留在充值点。
 * 华为后台给终身商品设的“促销优惠”要应用下单时带优惠标识和这里的签名才生效，否则华为按原价收款。
 * 开通不了（已有终身会员时的续费、欠款未补齐等）时整笔点数留在充值点，钱不会丢。
 * 退款按充值退款的规则冲正：扣回充值点，扣不回的记欠款，欠款期间会员权益暂停。
 */
export interface HuaweiMembershipProduct {
  productId: string;
  sku: MembershipSku;
  /** 华为 productType：1 非消耗型，2 自动续期订阅。 */
  productType: 1 | 2;
}

export const HUAWEI_MEMBERSHIP_PRODUCTS: readonly HuaweiMembershipProduct[] = Object.freeze([
  { productId: 'legado_member_monthly', sku: 'MONTHLY', productType: 2 },
  { productId: 'legado_member_annual', sku: 'ANNUAL', productType: 2 },
  { productId: 'legado_member_lifetime1', sku: 'LIFETIME', productType: 1 },
  { productId: 'legado_member_super_lifetime1', sku: 'SUPER_LIFETIME', productType: 1 }
] satisfies HuaweiMembershipProduct[]);

export function huaweiMembershipProduct(productId: unknown): HuaweiMembershipProduct | undefined {
  return HUAWEI_MEMBERSHIP_PRODUCTS.find(item => item.productId === productId);
}

/**
 * 下单时传给华为的 developerPayload：账号 ID 的单向哈希。订阅首购时绑定，整个订阅期内不变，
 * 在华为订阅管理页切换套餐也会继承，用来把同一华为账号下的订单分给对应的应用账号。
 */
export function memberDeveloperPayload(userId: string): string {
  return createHash('sha256').update(`qingye-member:${userId.toLowerCase()}`).digest('hex').slice(0, 40);
}

/** 华为 IAP 的服务端能力；生产用 iap.ts 的实现，测试里换成假的。 */
export interface HuaweiMembershipGateway {
  appId: string;
  bundleName: string;
  verifyJws<T>(jws: string): Promise<T>;
  queryOrder(purchaseOrderId: string, purchaseToken: string): Promise<PurchaseOrderPayload>;
  querySubscription(purchaseOrderId: string, purchaseToken: string): Promise<SubGroupStatusPayload>;
  confirmSubscriptionShipped(purchaseOrderId: string, purchaseToken: string): Promise<void>;
  /** 促销优惠的签名购买参数，应用下单时和优惠标识一起传给华为。 */
  signOffer(productId: string, offerId: string): Promise<string>;
}

export interface VerifiedMembershipPurchase {
  orders: PurchaseOrderPayload[];
  /** 自动续期订阅时是华为服务端返回的订阅组状态。 */
  subscription: SubGroupStatusPayload | null;
}

function verificationFailed(): MembershipError {
  return new MembershipError(400, 'IAP_VERIFICATION_FAILED', '订单校验失败');
}

function sameApp(gateway: HuaweiMembershipGateway, payload: { applicationId?: string; packageName?: string }): boolean {
  return (!payload.applicationId || payload.applicationId === gateway.appId) &&
    (!payload.packageName || payload.packageName === gateway.bundleName);
}

/** 订阅组里能看到的所有订单：当前订阅与切换前的订阅，各自的最新订单与近期订单（续期、折算产生的）。 */
export function subscriptionOrders(status: SubGroupStatusPayload): PurchaseOrderPayload[] {
  const statuses: SubscriptionStatusPayload[] = [...(status.historySubscriptionStatusList ?? [])];
  if (status.lastSubscriptionStatus) statuses.push(status.lastSubscriptionStatus);
  const orders = new Map<string, PurchaseOrderPayload>();
  for (const item of statuses) {
    for (const order of [...(item.recentPurchaseOrderList ?? []), ...(item.lastPurchaseOrder ? [item.lastPurchaseOrder] : [])]) {
      const product = huaweiMembershipProduct(order.productId);
      if (!order.purchaseOrderId || !order.purchaseToken || !product || product.productType !== 2) continue;
      orders.set(order.purchaseOrderId, { ...order, subGroupGenerationId: order.subGroupGenerationId ?? item.subGroupGenerationId });
    }
  }
  return [...orders.values()].sort((a, b) => Number(a.purchaseTime ?? 0) - Number(b.purchaseTime ?? 0));
}

/**
 * 校验客户端上报的 purchaseData。先验设备侧的签名，再用其中的订单号向华为服务端查一次，只信服务端返回的结果。
 */
export async function verifyMembershipPurchaseData(gateway: HuaweiMembershipGateway,
  purchaseDataRaw: unknown): Promise<VerifiedMembershipPurchase> {
  if (typeof purchaseDataRaw !== 'string' || purchaseDataRaw.length > 64 * 1024) throw verificationFailed();
  let data: { jwsPurchaseOrder?: string; jwsSubscriptionStatus?: string };
  try {
    data = JSON.parse(purchaseDataRaw) as typeof data;
  } catch {
    throw verificationFailed();
  }
  if (data.jwsSubscriptionStatus) {
    const device = await gateway.verifyJws<SubGroupStatusPayload>(data.jwsSubscriptionStatus);
    const last = device.lastSubscriptionStatus?.lastPurchaseOrder;
    if (!last?.purchaseOrderId || !last.purchaseToken) throw verificationFailed();
    const status = await gateway.querySubscription(last.purchaseOrderId, last.purchaseToken);
    if (!sameApp(gateway, status)) throw verificationFailed();
    const orders = subscriptionOrders(status).filter(order => sameApp(gateway, order));
    if (!orders.length) throw verificationFailed();
    return { orders, subscription: status };
  }
  if (data.jwsPurchaseOrder) {
    const device = await gateway.verifyJws<PurchaseOrderPayload>(data.jwsPurchaseOrder);
    if (!device.purchaseOrderId || !device.purchaseToken) throw verificationFailed();
    const order = await gateway.queryOrder(device.purchaseOrderId, device.purchaseToken);
    const product = huaweiMembershipProduct(order.productId);
    if (order.purchaseOrderId !== device.purchaseOrderId || order.purchaseToken !== device.purchaseToken ||
        order.productId !== device.productId || !product || product.productType !== 1 ||
        Number(order.productType) !== 1 || !sameApp(gateway, order)) {
      throw verificationFailed();
    }
    return { orders: [order], subscription: null };
  }
  throw verificationFailed();
}

function revocationReason(order: PurchaseOrderPayload): string {
  return String(order.purchaseOrderRevocationReasonCode ?? '').trim();
}

/**
 * 这笔订单记多少充值点：人民币按实付（分）÷ 10；其他币种按商品原价，带优惠的按 offerPoints（付款时的活动价，
 * 没有活动价时不认）。0 表示不是付费订单。
 */
export function membershipOrderPoints(order: PurchaseOrderPayload, sku: MembershipSku, offerPoints = 0): number {
  if (revocationReason(order) || String(order.durationTypeCode ?? '0').trim() === '1') return 0;
  const price = Number(order.price);
  if (!Number.isSafeInteger(price) || price <= 0) return 0;
  if (String(order.currency ?? 'CNY').trim().toUpperCase() === 'CNY') return Math.floor(price / 10);
  return order.offerTypeCode ? offerPoints : membershipProduct(sku).points;
}

export type MembershipDeliveryStatus =
  /** 已记点并开通（或续费、升级）会员。 */
  | 'OPENED'
  /** 已记点，但开通不了，点数留在充值点。 */
  | 'CREDITED'
  /** 这笔订单之前已经处理过。 */
  | 'DUPLICATE'
  /** 订单属于另一个应用账号，没有处理。 */
  | 'OTHER_ACCOUNT'
  /** 没有付款（已退款、延期段、零元）。 */
  | 'NOT_PAID';

export interface MembershipDeliveryResult {
  purchaseOrderId: string;
  purchaseToken: string;
  productId: string;
  productType: number;
  sku: MembershipSku;
  status: MembershipDeliveryStatus;
  /** 进入可用余额的点数（抵扣退款欠款之后）。 */
  creditedPoints: number;
  /** 开通后留在充值点的点数；没开通时等于 creditedPoints。 */
  leftoverPoints: number;
  membershipError: string | null;
  /** 华为侧的发货状态：1 已发货、2 未发货。 */
  finishStatus: string;
  shipped: boolean;
}

export interface MembershipDeliveryContext {
  now: number;
  superEnabled: boolean;
  pilot?: MembershipSalesPilot;
}

interface OrderRow {
  user_id: string;
  credited_points: string;
  debt_offset_points: string;
  membership_order_id: string | null;
  membership_error: string | null;
  shipped_at: Date | null;
  reversed_at: Date | null;
}

/** 处理一笔华为会员订单。必须在事务里调用；同一订单的并发由 advisory 锁挡住，重复上报只返回原结果。 */
export async function deliverMembershipOrder(db: MembershipDb, userId: string, order: PurchaseOrderPayload,
  context: MembershipDeliveryContext): Promise<MembershipDeliveryResult> {
  const product = huaweiMembershipProduct(order.productId);
  const orderId = order.purchaseOrderId ?? '';
  if (!product || !orderId || !order.purchaseToken || Number(order.productType) !== product.productType) {
    throw verificationFailed();
  }
  const result: MembershipDeliveryResult = {
    purchaseOrderId: orderId, purchaseToken: order.purchaseToken, productId: product.productId,
    productType: product.productType, sku: product.sku, status: 'NOT_PAID', creditedPoints: 0, leftoverPoints: 0,
    membershipError: null, finishStatus: String(order.finishStatus ?? ''), shipped: false
  };
  if (order.developerPayload && order.developerPayload !== memberDeveloperPayload(userId)) {
    return { ...result, status: 'OTHER_ACCOUNT' };
  }
  await db.query('SELECT pg_advisory_xact_lock(hashtextextended($1, 0))', [`iap-member:${orderId}`]);
  const existing = await db.query<OrderRow>(`SELECT user_id, credited_points, debt_offset_points, membership_order_id,
      membership_error, shipped_at, reversed_at
    FROM iap_membership_orders WHERE purchase_order_id = $1 FOR UPDATE`, [orderId]);
  const row = existing.rows[0];
  if (row) {
    if (row.user_id !== userId) return { ...result, status: 'OTHER_ACCOUNT' };
    const credited = Number(row.credited_points) - Number(row.debt_offset_points);
    return { ...result, status: 'DUPLICATE', creditedPoints: credited, membershipError: row.membership_error,
      leftoverPoints: row.membership_order_id ? 0 : credited, shipped: row.shipped_at !== null };
  }
  const generationId = order.subGroupGenerationId ?? null;
  if (product.productType === 2) {
    if (!generationId) throw verificationFailed();
    // 同一订阅（一代）的续费只归首购的账号；订阅管理页切换套餐保留 generationId。
    const owner = await db.query<{ user_id: string }>(`SELECT user_id FROM iap_membership_subscriptions WHERE generation_id = $1
      UNION ALL SELECT user_id FROM iap_membership_orders WHERE subscription_generation_id = $1 LIMIT 1`, [generationId]);
    if (owner.rows[0] && owner.rows[0].user_id !== userId) return { ...result, status: 'OTHER_ACCOUNT' };
  }
  const price = await paidOrderPrice(db, product.sku, Number(order.purchaseTime), context.now);
  const points = membershipOrderPoints(order, product.sku, price.promotionId ? price.pricePoints : 0);
  if (points <= 0) return result;

  const credit = await creditPaidPoints(db as Parameters<typeof creditPaidPoints>[0], userId, points,
    'IAP_MEMBERSHIP', orderId, `iap-member:${orderId}`);
  await db.query(`INSERT INTO iap_membership_orders (purchase_order_id, purchase_token, user_id, product_id, product_type,
      sku, subscription_generation_id, price_fen, credited_points, debt_offset_points, verified_payload, order_status,
      last_checked_at)
    VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11::jsonb,'DELIVERED',now())`,
  [orderId, order.purchaseToken, userId, product.productId, product.productType, product.sku, generationId,
    Number(order.price), points, credit.debtOffsetPoints, JSON.stringify(order)]);
  if (generationId) {
    await db.query(`INSERT INTO iap_membership_subscriptions
        (generation_id, user_id, purchase_order_id, purchase_token, product_id, status)
      VALUES ($1,$2,$3,$4,$5,'1') ON CONFLICT (generation_id) DO NOTHING`,
    [generationId, userId, orderId, order.purchaseToken, product.productId]);
  }

  let membershipOrderId: string | null = null;
  let membershipError: string | null = null;
  let payable = 0;
  if (product.sku === 'SUPER_LIFETIME' && !context.superEnabled) {
    membershipError = 'CLOUD_NOT_CONFIGURED';
  } else {
    // 开通失败只回滚开通这一步，已付款的点数照常入账。
    await db.query('SAVEPOINT huawei_membership_purchase');
    try {
      const quote = await quoteMembership(db, userId, product.sku, context.now, context.pilot, price);
      const requestId = `huawei:${createHash('sha256').update(orderId).digest('hex').slice(0, 48)}`;
      const purchase = await purchaseMembership(db, userId, quote.quoteId, requestId, context.now, context.pilot);
      membershipOrderId = purchase.orderId;
      payable = quote.payablePoints;
      await db.query('RELEASE SAVEPOINT huawei_membership_purchase');
    } catch (error) {
      await db.query('ROLLBACK TO SAVEPOINT huawei_membership_purchase');
      if (!(error instanceof MembershipError)) throw error;
      membershipError = error.code;
    }
  }
  await db.query(`UPDATE iap_membership_orders SET membership_order_id = $2, membership_error = $3
    WHERE purchase_order_id = $1`, [orderId, membershipOrderId, membershipError]);
  return {
    ...result,
    status: membershipOrderId ? 'OPENED' : 'CREDITED',
    creditedPoints: credit.creditedPoints,
    leftoverPoints: Math.max(0, credit.creditedPoints - payable),
    membershipError
  };
}

/** 把华为查到的订阅状态记到归属账号的订阅行上（不是这个账号的订阅不动）。 */
export async function recordSubscriptionStatus(db: MembershipDb, userId: string,
  status: SubGroupStatusPayload): Promise<boolean> {
  const last = status.lastSubscriptionStatus;
  const generationId = last?.subGroupGenerationId;
  if (!last || !generationId) return false;
  const order = last.lastPurchaseOrder;
  const renewal = last.renewalInfo;
  const expires = Number(last.expiresTime);
  const renewalPrice = Number(renewal?.renewalPrice);
  const updated = await db.query<{ generation_id: string }>(`UPDATE iap_membership_subscriptions SET
      purchase_order_id = COALESCE($3, purchase_order_id), purchase_token = COALESCE($4, purchase_token),
      product_id = COALESCE($5, product_id), status = $6, expires_at = $7, auto_renew = $8, renew_product_id = $9,
      renewal_price_fen = $10, last_checked_at = now(), updated_at = now()
    WHERE generation_id = $1 AND user_id = $2 RETURNING generation_id`,
  [generationId, userId, order?.purchaseOrderId ?? null, order?.purchaseToken ?? last.purchaseToken ?? null,
    renewal?.productId ?? order?.productId ?? null, String(last.status ?? ''),
    Number.isFinite(expires) && expires > 0 ? new Date(expires) : null,
    String(renewal?.autoRenewStatusCode ?? '') === '1',
    renewal?.nextRenewPeriodProductId ?? renewal?.productId ?? null,
    Number.isSafeInteger(renewalPrice) && renewalPrice > 0 ? renewalPrice : null]);
  return updated.rows.length > 0;
}

/** 退款冲正：扣回这笔订单记的充值点，扣不回的记欠款。已冲正过返回 false。必须在事务里调用。 */
export async function reverseMembershipOrder(db: MembershipDb, orderId: string, state: string): Promise<boolean> {
  await db.query('SELECT pg_advisory_xact_lock(hashtextextended($1, 0))', [`iap-member:${orderId}`]);
  const order = await db.query<OrderRow>(`SELECT user_id, credited_points, debt_offset_points, membership_order_id,
      membership_error, shipped_at, reversed_at
    FROM iap_membership_orders WHERE purchase_order_id = $1 FOR UPDATE`, [orderId]);
  const row = order.rows[0];
  if (!row || row.reversed_at) return false;
  const reversal = await reversePaidCredit(db as Parameters<typeof reversePaidCredit>[0], row.user_id,
    Number(row.credited_points), Number(row.debt_offset_points), 'IAP_MEMBERSHIP_REVERSAL', orderId,
    `iap-member-reversal:${orderId}`);
  await db.query(`UPDATE iap_membership_orders SET order_status = $2, last_checked_at = now(), reversed_at = now(),
      reversed_points = $3, debt_points = $4 WHERE purchase_order_id = $1`,
  [orderId, state, reversal.reversedPoints, reversal.debtPoints]);
  return true;
}

export interface HuaweiMembershipLog {
  warn(object: object, message: string): void;
  error(object: object, message: string): void;
}

export interface HuaweiMembershipSyncDeps {
  gateway: HuaweiMembershipGateway;
  transaction: <T>(work: (db: MembershipDb) => Promise<T>) => Promise<T>;
  superEnabled: boolean;
  pilot?: MembershipSalesPilot;
  log?: HuaweiMembershipLog;
}

/**
 * 按华为返回的订阅组状态处理一个账号的订阅：补发没处理过的订单（含续费），冲正退款的订单，
 * 向华为确认发货，再记下最新状态。客户端上报与服务端定时对账共用。
 */
export async function syncSubscription(deps: HuaweiMembershipSyncDeps, userId: string,
  status: SubGroupStatusPayload, now = Date.now()): Promise<MembershipDeliveryResult[]> {
  const results: MembershipDeliveryResult[] = [];
  for (const order of subscriptionOrders(status)) {
    if (!sameApp(deps.gateway, order)) continue;
    const delivered = await deps.transaction(db => deliverMembershipOrder(db, userId, order,
      { now, superEnabled: deps.superEnabled, pilot: deps.pilot }));
    results.push(delivered);
    if (delivered.status === 'OTHER_ACCOUNT') continue;
    const reason = revocationReason(order);
    if (reason) {
      // 用户申请退款（1）才冲正；“其他”原因可能是切换套餐时旧订阅被撤销，只记日志人工核对。
      if (reason === '1') {
        await deps.transaction(db => reverseMembershipOrder(db, delivered.purchaseOrderId, `REVOKED_${reason}`));
      } else if (delivered.status === 'DUPLICATE') {
        deps.log?.warn({ purchaseOrderId: delivered.purchaseOrderId, reason }, 'Huawei membership order revoked; check by hand');
      }
      continue;
    }
    if (delivered.status === 'NOT_PAID' || delivered.shipped || delivered.finishStatus === '1') continue;
    try {
      await deps.gateway.confirmSubscriptionShipped(delivered.purchaseOrderId, delivered.purchaseToken);
      await deps.transaction(db => db.query(`UPDATE iap_membership_orders SET shipped_at = now()
        WHERE purchase_order_id = $1 AND shipped_at IS NULL`, [delivered.purchaseOrderId]));
      delivered.shipped = true;
    } catch (error) {
      // 下次对账会重试；不确认发货华为下一期扣不了费。
      deps.log?.warn({ err: error, purchaseOrderId: delivered.purchaseOrderId }, 'Huawei subscription shipping confirmation failed');
    }
  }
  await deps.transaction(db => recordSubscriptionStatus(db, userId, status));
  return results;
}

/**
 * 定时对账。订阅：快到期（一天内）或还在扣费重试的每小时查一次，接住续费；其余每天查一次，接住退款。
 * 终身商品：每 6 小时查一笔订单状态，退款就冲正。
 */
export async function reconcileHuaweiMemberships(deps: HuaweiMembershipSyncDeps & { batchSize?: number },
  now = Date.now()): Promise<{ subscriptions: number; orders: number; reversed: number }> {
  const batch = Math.min(200, deps.batchSize ?? 50);
  const due = await deps.transaction(db => db.query<{ generation_id: string; user_id: string;
    purchase_order_id: string; purchase_token: string; }>(`SELECT generation_id, user_id, purchase_order_id, purchase_token
    FROM iap_membership_subscriptions
    WHERE (status IN ('1','3') AND (expires_at IS NULL OR expires_at < $1::timestamptz + interval '1 day')
        AND (last_checked_at IS NULL OR last_checked_at < $1::timestamptz - interval '1 hour'))
      OR ((last_checked_at IS NULL OR last_checked_at < $1::timestamptz - interval '1 day')
        AND updated_at > $1::timestamptz - interval '120 days')
    ORDER BY COALESCE(last_checked_at, created_at) LIMIT $2`, [new Date(now), batch]));
  let subscriptions = 0;
  for (const row of due.rows) {
    try {
      const status = await deps.gateway.querySubscription(row.purchase_order_id, row.purchase_token);
      if (!sameApp(deps.gateway, status)) throw new Error('Huawei subscription application mismatch');
      await syncSubscription(deps, row.user_id, status, now);
      subscriptions++;
    } catch (error) {
      deps.log?.warn({ err: error, generationId: row.generation_id }, 'Huawei membership subscription check failed');
      await deps.transaction(db => db.query(`UPDATE iap_membership_subscriptions SET last_checked_at = now()
        WHERE generation_id = $1`, [row.generation_id]));
    }
  }

  const pending = await deps.transaction(db => db.query<{ purchase_order_id: string; purchase_token: string }>(
    `SELECT purchase_order_id, purchase_token FROM iap_membership_orders
     WHERE product_type = 1 AND reversed_at IS NULL AND created_at > $1::timestamptz - interval '400 days'
       AND COALESCE(last_checked_at, created_at) < $1::timestamptz - interval '6 hours'
     ORDER BY COALESCE(last_checked_at, created_at) LIMIT $2`, [new Date(now), batch]));
  let orders = 0;
  let reversed = 0;
  for (const row of pending.rows) {
    try {
      const order = await deps.gateway.queryOrder(row.purchase_order_id, row.purchase_token);
      if (order.purchaseOrderId !== row.purchase_order_id) throw new Error('Huawei order identity mismatch');
      orders++;
      const reason = revocationReason(order);
      if (reason) {
        if (await deps.transaction(db => reverseMembershipOrder(db, row.purchase_order_id, `REVOKED_${reason}`))) reversed++;
      } else {
        await deps.transaction(db => db.query(`UPDATE iap_membership_orders SET last_checked_at = now(),
          order_status = 'DELIVERED' WHERE purchase_order_id = $1 AND reversed_at IS NULL`, [row.purchase_order_id]));
      }
    } catch (error) {
      deps.log?.warn({ err: error, purchaseOrderId: row.purchase_order_id }, 'Huawei membership order check failed');
      await deps.transaction(db => db.query(`UPDATE iap_membership_orders SET last_checked_at = now()
        WHERE purchase_order_id = $1`, [row.purchase_order_id]));
    }
  }
  return { subscriptions, orders, reversed };
}

/** 账号页显示用：最近一条还没过期太久的华为订阅。 */
export async function huaweiSubscriptionSnapshot(db: MembershipDb, userId: string) {
  const result = await db.query<{ product_id: string; status: string; expires_at: Date | null; auto_renew: boolean;
    renew_product_id: string | null; renewal_price_fen: number | null; }>(`SELECT product_id, status, expires_at,
      auto_renew, renew_product_id, renewal_price_fen
    FROM iap_membership_subscriptions WHERE user_id = $1 AND status IN ('1','3')
    ORDER BY expires_at DESC NULLS LAST LIMIT 1`, [userId]);
  const row = result.rows[0];
  if (!row) return null;
  return {
    productId: row.product_id,
    sku: huaweiMembershipProduct(row.product_id)?.sku ?? null,
    status: row.status,
    expiresAt: row.expires_at?.getTime() ?? null,
    autoRenew: row.auto_renew,
    renewProductId: row.renew_product_id,
    renewalPriceFen: row.renewal_price_fen === null ? null : Number(row.renewal_price_fen)
  };
}

interface HuaweiMembershipRouteDependencies extends HuaweiMembershipSyncDeps {
  enabled: boolean;
  authenticate: (request: FastifyRequest, reply: FastifyReply) => Promise<void>;
  userId: (request: FastifyRequest) => string;
  limit: (userId: string) => Promise<void>;
  account: (db: MembershipDb, userId: string) => Promise<unknown>;
}

export function registerHuaweiMembershipRoutes(app: FastifyInstance, deps: HuaweiMembershipRouteDependencies): void {
  function requireEnabled() {
    if (!deps.enabled) throw new MembershipError(503, 'MEMBERSHIP_UNAVAILABLE', '会员服务正在准备中');
  }
  app.get('/v1/membership/huawei/config', { preHandler: deps.authenticate }, async (request, reply) => {
    reply.header('Cache-Control', 'private, no-store');
    requireEnabled();
    return {
      products: HUAWEI_MEMBERSHIP_PRODUCTS.map(product => ({
        ...product, listPoints: membershipProduct(product.sku).points,
        salesEnabled: product.sku !== 'SUPER_LIFETIME' || deps.superEnabled
      })),
      developerPayload: memberDeveloperPayload(deps.userId(request)),
      // 应用看到它才显示并使用华为后台的促销价；没有签名接口的旧服务端不返回。
      offersSupported: true
    };
  });
  // 给促销优惠签名。pricePoints 是应用从华为查到的促销价折成的点数：低于当前活动价时付了款也开不出会员，不签。
  app.post<{ Body: { sku?: string; offerId?: string; pricePoints?: number } }>('/v1/membership/huawei/offer',
    { preHandler: deps.authenticate }, async request => {
      requireEnabled();
      await deps.limit(deps.userId(request));
      const { sku, offerId, pricePoints } = request.body ?? {};
      const product = HUAWEI_MEMBERSHIP_PRODUCTS.find(item => item.sku === sku && item.productType === 1);
      if (!product || typeof offerId !== 'string' || !/^[\x21-\x7e]{1,64}$/.test(offerId) ||
          !Number.isSafeInteger(pricePoints)) {
        throw new MembershipError(400, 'INVALID_MEMBERSHIP_REQUEST', '优惠信息无效');
      }
      const price = await deps.transaction(db => membershipPrice(db, product.sku, Date.now()));
      if (Number(pricePoints) < price.pricePoints) {
        throw new MembershipError(409, 'MEMBERSHIP_OFFER_CHANGED', '活动价已变化，请刷新后再试');
      }
      return { jwsRepresentation: await deps.gateway.signOffer(product.productId, offerId) };
    });
  app.post<{ Body: { purchaseData?: string } }>('/v1/membership/huawei/deliver',
    { preHandler: deps.authenticate, bodyLimit: 128 * 1024 }, async request => {
      requireEnabled();
      const userId = deps.userId(request);
      await deps.limit(userId);
      let verified: VerifiedMembershipPurchase;
      try {
        verified = await verifyMembershipPurchaseData(deps.gateway, request.body?.purchaseData);
      } catch (error) {
        deps.log?.warn({ err: error, userId }, 'Huawei membership purchase verification failed');
        throw error instanceof MembershipError ? error : verificationFailed();
      }
      const now = Date.now();
      const orders = verified.subscription
        ? await syncSubscription(deps, userId, verified.subscription, now)
        : [await deps.transaction(db => deliverMembershipOrder(db, userId, verified.orders[0]!,
          { now, superEnabled: deps.superEnabled, pilot: deps.pilot }))];
      return {
        orders: orders.map(order => ({
          ...order,
          // 非消耗型由客户端 finishPurchase；订阅由服务端确认发货。
          needsFinish: order.productType === 1 && order.finishStatus !== '1' &&
            order.status !== 'OTHER_ACCOUNT' && order.status !== 'NOT_PAID'
        })),
        account: await deps.transaction(db => deps.account(db, userId))
      };
    });
}
