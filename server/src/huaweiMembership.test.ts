import assert from 'node:assert/strict';
import test from 'node:test';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import Fastify from 'fastify';
import type { PurchaseOrderPayload, SubGroupStatusPayload } from './iap.js';
import {
  HuaweiMembershipGateway, deliverMembershipOrder, huaweiSubscriptionSnapshot, memberDeveloperPayload,
  membershipOrderPoints, reconcileHuaweiMemberships, registerHuaweiMembershipRoutes, syncSubscription,
  verifyMembershipPurchaseData
} from './huaweiMembership.js';
import { MembershipDb, purchaseMembership, quoteMembership, readMembership } from './membershipService.js';
import { MembershipError, membershipAnniversary } from './membershipPolicy.js';

const APP_ID = '10000001';
const BUNDLE = 'io.legado.read';
const DAY = 24 * 60 * 60 * 1000;

test('Huawei membership purchases (embedded PostgreSQL)', async t => {
  const db = new PGlite();
  t.after(() => db.close());
  const migrations = new URL('../migrations/', import.meta.url);
  for (const file of (await readdir(migrations)).filter(name => /^\d{3}_.+\.sql$/.test(name)).sort()) {
    await db.exec((await readFile(new URL(file, migrations), 'utf8')).replace(/^VACUUM[^;]*;/gm, ''));
  }
  // 038 可重复执行。
  await db.exec(await readFile(new URL('038_huawei_membership.sql', migrations), 'utf8'));
  await db.exec('UPDATE membership_products SET sales_enabled=TRUE, sales_starts_at=NULL');
  // 迁移里带了终身首发半价，清掉让华为原价与点数价一致。
  await db.exec('DELETE FROM membership_promotions');
  const adapter = (connection: Pick<PGlite, 'query'>): MembershipDb => ({
    query: (async (text: string, values?: unknown[]) => {
      const result = await connection.query(text, values);
      return { ...result, rowCount: result.rows.length || result.affectedRows || 0 };
    }) as unknown as MembershipDb['query']
  });
  const transaction = <T>(work: (client: MembershipDb) => Promise<T>) => db.transaction(client => work(adapter(client)));
  const query = adapter(db);

  // 假网关：JWS 就是 JSON 本身；服务端查询返回登记的订单与订阅状态。
  const orders = new Map<string, PurchaseOrderPayload>();
  const subscriptions = new Map<string, SubGroupStatusPayload>();
  const shipped: string[] = [];
  const gateway: HuaweiMembershipGateway = {
    appId: APP_ID,
    bundleName: BUNDLE,
    verifyJws: async <T>(jws: string) => JSON.parse(jws) as T,
    queryOrder: async (id) => {
      const order = orders.get(id);
      if (!order) throw new Error('order not found');
      return order;
    },
    querySubscription: async (id) => {
      const status = [...subscriptions.values()].find(item =>
        [item.lastSubscriptionStatus?.lastPurchaseOrder, ...(item.lastSubscriptionStatus?.recentPurchaseOrderList ?? [])]
          .some(order => order?.purchaseOrderId === id));
      if (!status) throw new Error('subscription not found');
      return status;
    },
    confirmSubscriptionShipped: async (id) => { shipped.push(id); },
    signOffer: async (productId, offerId) => `signed:${productId}:${offerId}`
  };
  const deps = { gateway, transaction, superEnabled: true };

  async function user(paid = 0) {
    const id = randomUUID();
    await db.query('INSERT INTO app_users(id,huawei_open_id) VALUES ($1,$2)', [id, id]);
    await db.query('INSERT INTO point_wallets(user_id,balance,paid_balance,promo_balance) VALUES ($1,$2,$2,0)', [id, paid]);
    return id;
  }
  async function paid(id: string) {
    const row = await db.query<{ paid_balance: string }>('SELECT paid_balance FROM point_wallets WHERE user_id=$1', [id]);
    return Number(row.rows[0]!.paid_balance);
  }
  function lifetimeOrder(userId: string, productId = 'legado_member_lifetime1', price = 12900): PurchaseOrderPayload {
    const id = randomUUID();
    const order: PurchaseOrderPayload = {
      purchaseOrderId: id, purchaseToken: `token-${id}`, productId, productType: '1', applicationId: APP_ID,
      price, currency: 'CNY', developerPayload: memberDeveloperPayload(userId), finishStatus: '2',
      purchaseTime: Date.now()
    };
    orders.set(id, order);
    return order;
  }
  function monthlyOrder(userId: string, generation: string, at = Date.now()): PurchaseOrderPayload {
    const id = randomUUID();
    return {
      purchaseOrderId: id, purchaseToken: `sub-token-${generation}`, productId: 'legado_member_monthly', productType: '2',
      applicationId: APP_ID, price: 600, currency: 'CNY', developerPayload: memberDeveloperPayload(userId),
      finishStatus: '2', purchaseTime: at, subGroupGenerationId: generation, durationTypeCode: '0', duration: 'P1M'
    };
  }
  function status(generation: string, list: PurchaseOrderPayload[], expiresTime: number, autoRenew = true): SubGroupStatusPayload {
    const value: SubGroupStatusPayload = {
      applicationId: APP_ID, packageName: BUNDLE, subGroupId: 'member',
      lastSubscriptionStatus: {
        subGroupGenerationId: generation, purchaseToken: list[0]!.purchaseToken, status: '1', expiresTime,
        lastPurchaseOrder: list[list.length - 1], recentPurchaseOrderList: list,
        renewalInfo: { productId: 'legado_member_monthly', autoRenewStatusCode: autoRenew ? '1' : '0', renewalPrice: 600 }
      }
    };
    subscriptions.set(generation, value);
    return value;
  }
  const purchaseData = (order: PurchaseOrderPayload) => JSON.stringify({ jwsPurchaseOrder: JSON.stringify(order) });
  const subscriptionData = (value: SubGroupStatusPayload) =>
    JSON.stringify({ jwsSubscriptionStatus: JSON.stringify(value) });

  await t.test('points follow the CNY price; deferral and refunded orders carry none', () => {
    assert.equal(membershipOrderPoints({ price: 4800, currency: 'CNY' }, 'ANNUAL'), 480);
    assert.equal(membershipOrderPoints({ price: 100, currency: 'CNY', offerTypeCode: '1' }, 'MONTHLY'), 10);
    assert.equal(membershipOrderPoints({ price: 600, currency: 'CNY', durationTypeCode: '1' }, 'MONTHLY'), 0);
    assert.equal(membershipOrderPoints({ price: 600, purchaseOrderRevocationReasonCode: '1' }, 'MONTHLY'), 0);
    assert.equal(membershipOrderPoints({ price: 299, currency: 'USD' }, 'MONTHLY'), 60);
    assert.equal(membershipOrderPoints({ price: 99, currency: 'USD', offerTypeCode: '1' }, 'MONTHLY'), 0);
    assert.equal(membershipOrderPoints({ price: 910, currency: 'USD', offerTypeCode: '1' }, 'LIFETIME', 645), 645);
  });

  await t.test('a lifetime order opens the membership once and only for its own account', async () => {
    const id = await user();
    const order = lifetimeOrder(id);
    const verified = await verifyMembershipPurchaseData(gateway, purchaseData(order));
    assert.equal(verified.orders.length, 1);
    const result = await transaction(client => deliverMembershipOrder(client, id, verified.orders[0]!,
      { now: Date.now(), superEnabled: true }));
    assert.equal(result.status, 'OPENED');
    assert.equal(result.leftoverPoints, 0);
    assert.equal((await readMembership(query, id))?.sku, 'LIFETIME');
    assert.equal(await paid(id), 0);
    const again = await transaction(client => deliverMembershipOrder(client, id, order, { now: Date.now(), superEnabled: true }));
    assert.equal(again.status, 'DUPLICATE');
    assert.equal(await paid(id), 0);
    // 同一华为账号下的另一个应用账号拿这笔订单来报：不处理。
    const other = await user();
    const stolen = await transaction(client => deliverMembershipOrder(client, other, order, { now: Date.now(), superEnabled: true }));
    assert.equal(stolen.status, 'OTHER_ACCOUNT');
    assert.equal(await readMembership(query, other), null);
  });

  await t.test('a forged or mismatched purchase is refused', async () => {
    const id = await user();
    const order = lifetimeOrder(id);
    await assert.rejects(verifyMembershipPurchaseData(gateway, JSON.stringify({ jwsPurchaseOrder: JSON.stringify({
      ...order, productId: 'legado_member_super_lifetime1' }) })),
    (error: unknown) => error instanceof MembershipError && error.code === 'IAP_VERIFICATION_FAILED');
    await assert.rejects(verifyMembershipPurchaseData(gateway, '{}'));
    await assert.rejects(verifyMembershipPurchaseData(gateway, 'not json'));
  });

  await t.test('upgrade credit and lifetime ownership leave the paid money as points', async () => {
    const id = await user(480);
    const quote = await transaction(client => quoteMembership(client, id, 'ANNUAL'));
    await transaction(client => purchaseMembership(client, id, quote.quoteId, randomUUID()));
    const upgrade = await transaction(client => deliverMembershipOrder(client, id, lifetimeOrder(id),
      { now: Date.now(), superEnabled: true }));
    assert.equal(upgrade.status, 'OPENED');
    // 刚开的年度几乎没用，抵扣接近 480 点，这部分存进了充值点。
    assert.ok(upgrade.leftoverPoints >= 479 && upgrade.leftoverPoints <= 480, String(upgrade.leftoverPoints));
    assert.equal(await paid(id), upgrade.leftoverPoints);
    // 已是终身会员，再来一笔终身订单：钱全数留作充值点。
    const owned = await transaction(client => deliverMembershipOrder(client, id, lifetimeOrder(id),
      { now: Date.now(), superEnabled: true }));
    assert.equal(owned.status, 'CREDITED');
    assert.equal(owned.membershipError, 'MEMBERSHIP_ALREADY_OWNED');
    assert.equal(owned.leftoverPoints, 1290);
    assert.equal(await paid(id), upgrade.leftoverPoints + 1290);
    // 超级会员云服务没开时不开通超级会员，钱留作充值点。
    const superOrder = await transaction(client => deliverMembershipOrder(client, id,
      lifetimeOrder(id, 'legado_member_super_lifetime1', 24900), { now: Date.now(), superEnabled: false }));
    assert.equal(superOrder.status, 'CREDITED');
    assert.equal(superOrder.membershipError, 'CLOUD_NOT_CONFIGURED');
  });

  await t.test('a subscription renews through reconciliation and a refund is reversed', async () => {
    const id = await user();
    const generation = randomUUID();
    const first = monthlyOrder(id, generation);
    const expires = Date.now() + 30 * DAY;
    const value = status(generation, [first], expires);
    const verified = await verifyMembershipPurchaseData(gateway, subscriptionData(value));
    const results = await syncSubscription(deps, id, verified.subscription!);
    assert.deepEqual(results.map(item => item.status), ['OPENED']);
    assert.deepEqual(shipped, [first.purchaseOrderId]);
    const state = (await readMembership(query, id))!;
    assert.equal(state.sku, 'MONTHLY');
    assert.equal(state.expiresAt, membershipAnniversary(state.anchorAt, 1));
    const snapshot = await huaweiSubscriptionSnapshot(query, id);
    assert.equal(snapshot?.autoRenew, true);
    assert.equal(snapshot?.sku, 'MONTHLY');
    assert.equal(snapshot?.expiresAt, expires);

    // 华为续了一期：快到期时的对账接住新订单，会员顺延一个月并确认发货。
    const renewal = monthlyOrder(id, generation, Date.now() + 29 * DAY);
    status(generation, [{ ...first, finishStatus: '1' }, renewal], Date.now() + 60 * DAY);
    await db.query(`UPDATE iap_membership_subscriptions SET expires_at = now() + interval '2 hours',
      last_checked_at = now() - interval '2 hours' WHERE generation_id = $1`, [generation]);
    const run = await reconcileHuaweiMemberships(deps);
    assert.equal(run.subscriptions, 1);
    const renewed = (await readMembership(query, id))!;
    assert.equal(renewed.expiresAt, membershipAnniversary(renewed.anchorAt, 2));
    assert.ok(shipped.includes(renewal.purchaseOrderId!));
    assert.equal(await paid(id), 0);

    // 续费这期被退款：扣不回的点数记成欠款，会员权益暂停。
    status(generation, [{ ...first, finishStatus: '1' }, { ...renewal, finishStatus: '1',
      purchaseOrderRevocationReasonCode: '1' }], Date.now() + 30 * DAY);
    await db.query(`UPDATE iap_membership_subscriptions SET expires_at = now() + interval '2 hours',
      last_checked_at = now() - interval '2 hours' WHERE generation_id = $1`, [generation]);
    await reconcileHuaweiMemberships(deps);
    const debt = await db.query<{ iap_debt_points: string }>('SELECT iap_debt_points FROM account_debts WHERE user_id=$1', [id]);
    assert.equal(Number(debt.rows[0]?.iap_debt_points), 60);
    const reversed = await db.query<{ reversed_at: Date | null }>(
      'SELECT reversed_at FROM iap_membership_orders WHERE purchase_order_id=$1', [renewal.purchaseOrderId]);
    assert.ok(reversed.rows[0]?.reversed_at);
    // 再对一次账不会重复冲正。
    await db.query(`UPDATE iap_membership_subscriptions SET last_checked_at = now() - interval '2 hours'
      WHERE generation_id = $1`, [generation]);
    await reconcileHuaweiMemberships(deps);
    const again = await db.query<{ iap_debt_points: string }>('SELECT iap_debt_points FROM account_debts WHERE user_id=$1', [id]);
    assert.equal(Number(again.rows[0]?.iap_debt_points), 60);
  });

  await t.test('renewals of a subscription stay with the account that started it', async () => {
    const owner = await user();
    const generation = randomUUID();
    const first = monthlyOrder(owner, generation);
    await syncSubscription(deps, owner, status(generation, [first], Date.now() + 30 * DAY));
    // 没有 developerPayload 的续费订单，另一个账号拿来报也不归它。
    const other = await user();
    const renewal = { ...monthlyOrder(owner, generation), developerPayload: undefined };
    const results = await syncSubscription(deps, other, status(generation, [first, renewal], Date.now() + 60 * DAY));
    assert.deepEqual(results.map(item => item.status), ['OTHER_ACCOUNT', 'OTHER_ACCOUNT']);
    assert.equal(await readMembership(query, other), null);
  });

  await t.test('a promotion price paid through Huawei opens the membership, however late the order arrives', async () => {
    const HOUR = 60 * 60 * 1000;
    const now = Date.now();
    const promotion = async (id: string, sku: string, points: number, from: number, to: number) => db.query(
      `INSERT INTO membership_promotions(id, sku, price_points, label, starts_at, ends_at) VALUES ($1,$2,$3,$4,$5,$6)`,
      [id, sku, points, id, new Date(from), new Date(to)]);
    const deliver = async (price: number, purchaseTime: number, extra: Partial<PurchaseOrderPayload> = {}) => {
      const id = await user();
      const result = await transaction(client => deliverMembershipOrder(client, id,
        { ...lifetimeOrder(id, 'legado_member_lifetime1', price), purchaseTime, offerTypeCode: '1', offerId: 'half', ...extra },
        { now, superEnabled: true }));
      return [result.status, result.leftoverPoints, (await readMembership(query, id))?.sku ?? null];
    };
    // 五折两小时前结束，接着是六折。
    await promotion('half', 'LIFETIME', 645, now - 48 * HOUR, now - 2 * HOUR);
    await promotion('sixty', 'LIFETIME', 774, now - 2 * HOUR, now + 48 * HOUR);
    try {
      assert.deepEqual(await deliver(7740, now), ['OPENED', 0, 'LIFETIME'], 'the running promotion');
      assert.deepEqual(await deliver(6450, now - 3 * HOUR), ['OPENED', 0, 'LIFETIME'], 'paid before the price rose, reported after');
      assert.deepEqual(await deliver(6450, now - 2 * HOUR + 60_000), ['OPENED', 0, 'LIFETIME'], 'checkout opened just before the end');
      assert.deepEqual(await deliver(6450, now - HOUR), ['CREDITED', 645, null], 'an old price long after its end keeps the points');
      assert.deepEqual(await deliver(12900, now, { offerTypeCode: undefined, offerId: undefined }), ['OPENED', 516, 'LIFETIME'],
        'apps that cannot use offers pay the list price and keep the rest');
      assert.deepEqual(await deliver(1090, now, { currency: 'USD' }), ['OPENED', 0, 'LIFETIME'], 'other currencies count as the promotion price');

      const app = Fastify();
      app.setErrorHandler((error, _request, reply) => {
        const known = error as MembershipError;
        void reply.code(known.statusCode ?? 500).send({ code: known.code });
      });
      registerHuaweiMembershipRoutes(app, { ...deps, enabled: true, userId: () => randomUUID(), limit: async () => {},
        account: async () => null, authenticate: async (request, reply) => {
          if (!request.headers.authorization) await reply.code(401).send({ code: 'UNAUTHORIZED' });
        } });
      const offer = async (payload: object, headers: Record<string, string> = { authorization: 'Bearer x' }) => {
        const response = await app.inject({ method: 'POST', url: '/v1/membership/huawei/offer', payload, headers });
        return [response.statusCode, response.json().jwsRepresentation ?? response.json().code];
      };
      const config = await app.inject({ url: '/v1/membership/huawei/config', headers: { authorization: 'Bearer x' } });
      assert.equal(config.json().offersSupported, true);
      const body = { sku: 'LIFETIME', offerId: 'newyear27', pricePoints: 774 };
      assert.deepEqual(await offer(body, {}), [401, 'UNAUTHORIZED']);
      assert.deepEqual(await offer(body), [200, 'signed:legado_member_lifetime1:newyear27']);
      assert.deepEqual(await offer({ ...body, pricePoints: 645 }), [409, 'MEMBERSHIP_OFFER_CHANGED'], 'would be paid but not opened');
      assert.deepEqual(await offer({ ...body, sku: 'SUPER_LIFETIME' }), [409, 'MEMBERSHIP_OFFER_CHANGED'], 'no promotion for this product');
      for (const bad of [{ sku: 'MONTHLY' }, { offerId: '' }, { offerId: 'a b' }, { offerId: 'x'.repeat(65) }, { pricePoints: '774' }]) {
        assert.deepEqual(await offer({ ...body, ...bad }), [400, 'INVALID_MEMBERSHIP_REQUEST'], JSON.stringify(bad));
      }
      await app.close();
    } finally {
      await db.exec(`UPDATE membership_promotions SET starts_at = now() - interval '9 days', ends_at = now() - interval '8 days'`);
    }
  });

  await t.test('a refunded lifetime order is reversed by reconciliation', async () => {
    const id = await user();
    const order = lifetimeOrder(id);
    await transaction(client => deliverMembershipOrder(client, id, order, { now: Date.now(), superEnabled: true }));
    orders.set(order.purchaseOrderId!, { ...order, purchaseOrderRevocationReasonCode: '1' });
    await db.query(`UPDATE iap_membership_orders SET created_at = now() - interval '1 day'
      WHERE purchase_order_id = $1`, [order.purchaseOrderId]);
    await db.query(`UPDATE iap_membership_orders SET last_checked_at = now() - interval '7 hours'
      WHERE purchase_order_id = $1`, [order.purchaseOrderId]);
    const run = await reconcileHuaweiMemberships(deps);
    assert.ok(run.reversed >= 1);
    const debt = await db.query<{ iap_debt_points: string }>('SELECT iap_debt_points FROM account_debts WHERE user_id=$1', [id]);
    assert.equal(Number(debt.rows[0]?.iap_debt_points), 1290);
  });
});
