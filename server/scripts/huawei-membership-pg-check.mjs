// Run via stdin as the PostgreSQL OS user with the service environment loaded, cwd = a preflight copy of the runtime
// (or the deployed application root). Uses only the /tmp PostgreSQL socket and a newly created, empty disposable
// database; the production database is never connected, and Huawei is replaced by an in-process fake.
// HUAWEI_MEMBERSHIP_PG_HOST / _PORT / _PASSWORD only for running the check elsewhere.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.cwd();
const require = createRequire(resolve(root, 'package.json'));
const pg = require('pg');
const load = name => import(pathToFileURL(resolve(root, name)).href);
const huawei = await load('huaweiMembership.js');
const membership = await load('membershipService.js');
const auth = await load('accountAuth.js');
const database = 'qingye_huawei_member_test_' + randomUUID().replaceAll('-', '');
const role = 'qingye_huawei_member_role_' + randomUUID().replaceAll('-', '').slice(0, 12);
const connection = { host: process.env.HUAWEI_MEMBERSHIP_PG_HOST || '/tmp',
  port: Number(process.env.HUAWEI_MEMBERSHIP_PG_PORT || 5432), user: 'postgres',
  password: process.env.HUAWEI_MEMBERSHIP_PG_PASSWORD || undefined, connectionTimeoutMillis: 10000,
  statement_timeout: 30000, lock_timeout: 15000, idle_in_transaction_session_timeout: 30000 };
const admin = new pg.Client({ ...connection, database: 'postgres' });
const CONTENDERS = 8;
const APP_ID = 'check-app';
const BUNDLE = 'io.legado.read';
const DAY = 24 * 60 * 60 * 1000;
let pool, created = false, roleCreated = false, step = 'connect local PostgreSQL', passed = 0;
function pass(label) { passed++; console.log('PASS', label); }
async function transaction(work) {
  const c = await pool.connect();
  try {
    await c.query('BEGIN');
    const value = await work(c);
    await c.query('COMMIT');
    return value;
  } catch (e) { await c.query('ROLLBACK').catch(() => {}); throw e; }
  finally { c.release(); }
}
async function run(file) {
  const sql = (await readFile(resolve(root, 'migrations', file), 'utf8')).replace(/^VACUUM[^;]*;/gm, '');
  const c = await pool.connect();
  try { await c.query(sql); } finally { c.release(); }
}

// Fake Huawei: JWS is plain JSON; server queries answer from registered orders and subscription states.
const orders = new Map();
const subscriptions = new Map();
const shipped = [];
const gateway = {
  appId: APP_ID, bundleName: BUNDLE,
  verifyJws: async jws => JSON.parse(jws),
  queryOrder: async id => { const o = orders.get(id); if (!o) throw new Error('order not found'); return o; },
  querySubscription: async id => {
    const s = [...subscriptions.values()].find(v => [v.lastSubscriptionStatus?.lastPurchaseOrder,
      ...(v.lastSubscriptionStatus?.recentPurchaseOrderList ?? [])].some(o => o?.purchaseOrderId === id));
    if (!s) throw new Error('subscription not found');
    return s;
  },
  confirmSubscriptionShipped: async id => { shipped.push(id); }
};
const deps = () => ({ gateway, transaction, superEnabled: true });
const context = () => ({ now: Date.now(), superEnabled: true });
async function user(paid = 0) {
  const id = randomUUID();
  await pool.query('INSERT INTO app_users(id, huawei_open_id) VALUES ($1, $2)', [id, 'hw-' + id]);
  await pool.query('INSERT INTO point_wallets(user_id,balance,paid_balance,promo_balance) VALUES ($1,$2,$2,0)', [id, paid]);
  return id;
}
const paid = async id => Number((await pool.query('SELECT paid_balance FROM point_wallets WHERE user_id=$1', [id])).rows[0].paid_balance);
const debt = async id => Number((await pool.query('SELECT iap_debt_points FROM account_debts WHERE user_id=$1', [id])).rows[0]?.iap_debt_points ?? 0);
function lifetime(userId, productId = 'legado_member_lifetime1', price = 12900) {
  const id = randomUUID();
  const order = { purchaseOrderId: id, purchaseToken: 'token-' + id, productId, productType: '1', applicationId: APP_ID,
    price, currency: 'CNY', developerPayload: huawei.memberDeveloperPayload(userId), finishStatus: '2', purchaseTime: Date.now() };
  orders.set(id, order);
  return order;
}
function monthly(userId, generation, at = Date.now()) {
  return { purchaseOrderId: randomUUID(), purchaseToken: 'sub-' + generation, productId: 'legado_member_monthly',
    productType: '2', applicationId: APP_ID, price: 600, currency: 'CNY', developerPayload: huawei.memberDeveloperPayload(userId),
    finishStatus: '2', purchaseTime: at, subGroupGenerationId: generation, durationTypeCode: '0', duration: 'P1M' };
}
function status(generation, list, expiresTime) {
  const value = { applicationId: APP_ID, packageName: BUNDLE, subGroupId: 'member', lastSubscriptionStatus: {
    subGroupGenerationId: generation, purchaseToken: list[0].purchaseToken, status: '1', expiresTime,
    lastPurchaseOrder: list[list.length - 1], recentPurchaseOrderList: list,
    renewalInfo: { productId: 'legado_member_monthly', autoRenewStatusCode: '1', renewalPrice: 600 } } };
  subscriptions.set(generation, value);
  return value;
}

try {
  await admin.connect();
  step = 'create disposable database';
  assert.match(database, /^qingye_huawei_member_test_[a-f0-9]{32}$/);
  await admin.query(`CREATE DATABASE "${database}" TEMPLATE template0`);
  created = true;
  console.log('Temporary database:', database);
  pool = new pg.Pool({ ...connection, database, max: CONTENDERS + 4 });
  pool.on('error', () => { console.error('FAIL idle test connection'); process.exitCode = 1; });

  step = 'run all migrations';
  for (const file of (await readdir(resolve(root, 'migrations'))).filter(n => /^\d{3}_.+\.sql$/.test(n)).sort()) await run(file);
  await run('038_huawei_membership.sql');
  pass('all migrations apply and 038 reruns');

  step = 'grants for the service role';
  await admin.query(`CREATE ROLE "${role}" NOLOGIN`);
  roleCreated = true;
  await pool.query(`ALTER TABLE point_wallets OWNER TO "${role}"`);
  await pool.query('DROP TABLE iap_membership_subscriptions; DROP TABLE iap_membership_orders');
  await run('038_huawei_membership.sql');
  const grants = (await pool.query(`SELECT
      has_table_privilege($1, 'public.iap_membership_orders', 'SELECT,INSERT,UPDATE') AS orders,
      has_table_privilege($1, 'public.iap_membership_subscriptions', 'SELECT,INSERT,UPDATE,DELETE') AS subscriptions`, [role])).rows[0];
  assert.deepEqual(grants, { orders: true, subscriptions: true });
  await pool.query('ALTER TABLE point_wallets OWNER TO postgres');
  await pool.query(`REVOKE ALL ON iap_membership_orders, iap_membership_subscriptions FROM "${role}"`);
  pass('038 grants the new tables to the owner of point_wallets');

  step = 'account deletion lists';
  const tables = (await pool.query(`SELECT DISTINCT table_name FROM information_schema.columns
    WHERE table_schema='public' AND column_name='user_id' ORDER BY 1`)).rows.map(r => r.table_name);
  const listed = new Set([...auth.DELETION_PURGES_TABLES, ...auth.DELETION_KEEPS_TABLES]);
  assert.deepEqual(tables.filter(t => !listed.has(t)), []);
  pass('every table with user_id is in the account deletion lists');

  await pool.query('UPDATE membership_products SET sales_enabled=TRUE, sales_starts_at=NULL');
  // Launch half price would leave points over; switched off here and checked separately below.
  const promotions = (await pool.query('SELECT * FROM membership_promotions')).rows;
  const promotionsOff = () => pool.query(`UPDATE membership_promotions
    SET starts_at = now() - interval '2 days', ends_at = now() - interval '1 day'`);
  await promotionsOff();

  step = 'lifetime order';
  const a = await user();
  const order = lifetime(a);
  const verified = await huawei.verifyMembershipPurchaseData(gateway, JSON.stringify({ jwsPurchaseOrder: JSON.stringify(order) }));
  const first = await transaction(c => huawei.deliverMembershipOrder(c, a, verified.orders[0], context()));
  assert.equal(first.status, 'OPENED');
  assert.equal((await membership.readMembership(pool, a)).sku, 'LIFETIME');
  assert.equal(await paid(a), 0);
  assert.equal((await transaction(c => huawei.deliverMembershipOrder(c, a, order, context()))).status, 'DUPLICATE');
  const b = await user();
  assert.equal((await transaction(c => huawei.deliverMembershipOrder(c, b, order, context()))).status, 'OTHER_ACCOUNT');
  assert.equal(await membership.readMembership(pool, b), null);
  pass('a lifetime order opens once, a repeat is a duplicate, another account cannot claim it');

  step = 'concurrent reports of one order';
  const c1 = await user();
  const race = lifetime(c1);
  const results = await Promise.all(Array.from({ length: CONTENDERS }, () =>
    transaction(c => huawei.deliverMembershipOrder(c, c1, race, context()))));
  assert.equal(results.filter(r => r.status === 'OPENED').length, 1);
  assert.equal(results.filter(r => r.status === 'DUPLICATE').length, CONTENDERS - 1);
  const ledger = (await pool.query(`SELECT count(*)::int AS n FROM point_ledger WHERE user_id=$1 AND reason='IAP_MEMBERSHIP'`, [c1])).rows[0].n;
  assert.equal(ledger, 1);
  pass(`${CONTENDERS} concurrent reports of one order credit and open once`);

  step = 'lifetime owner pays again';
  const again = await transaction(c => huawei.deliverMembershipOrder(c, a, lifetime(a), context()));
  assert.equal(again.status, 'CREDITED');
  assert.equal(again.membershipError, 'MEMBERSHIP_ALREADY_OWNED');
  assert.equal(await paid(a), 1290);
  pass('paying for a lifetime already owned keeps the money as 1290 paid points');

  step = 'launch promotion leftover';
  await pool.query(`UPDATE membership_promotions SET ends_at = now() + interval '1 day'`);
  if (promotions.some(p => p.sku === 'LIFETIME')) {
    const d = await user();
    const promo = await transaction(c => huawei.deliverMembershipOrder(c, d, lifetime(d), context()));
    const price = Number(promotions.find(p => p.sku === 'LIFETIME').price_points);
    assert.equal(promo.status, 'OPENED');
    assert.equal(promo.leftoverPoints, 1290 - price);
    assert.equal(await paid(d), 1290 - price);
    pass(`during the lifetime promotion the Huawei list price leaves ${1290 - price} paid points`);
  }
  await promotionsOff();

  step = 'promotional offer paid at the promotion price';
  await pool.query('DELETE FROM membership_promotions WHERE id LIKE $1', ['check-%']);
  await pool.query(`INSERT INTO membership_promotions(id, sku, price_points, label, starts_at, ends_at) VALUES
    ('check-half', 'LIFETIME', 645, 'half', now() - interval '3 days', now() - interval '2 hours'),
    ('check-sixty', 'LIFETIME', 774, 'sixty', now() - interval '2 hours', now() + interval '1 day')`);
  const HOUR = 60 * 60 * 1000;
  for (const [price, paidAt, expected] of [[7740, 0, 'OPENED'], [6450, 3 * HOUR, 'OPENED'], [6450, HOUR, 'CREDITED']]) {
    const buyer = await user();
    const result = await transaction(c => huawei.deliverMembershipOrder(c, buyer, { ...lifetime(buyer, undefined, price),
      offerTypeCode: '1', offerId: 'check', purchaseTime: Date.now() - paidAt }, context()));
    assert.equal(result.status, expected, `${price} paid ${paidAt / HOUR} h ago`);
    assert.equal(await paid(buyer), expected === 'OPENED' ? 0 : price / 10);
  }
  await promotionsOff();
  pass('an order opens at the promotion price of its payment time, also when it arrives after the promotion ended');

  step = 'subscription, renewal and refund';
  const s = await user();
  const generation = randomUUID();
  const firstMonth = monthly(s, generation);
  const value = status(generation, [firstMonth], Date.now() + 30 * DAY);
  const sub = await huawei.verifyMembershipPurchaseData(gateway, JSON.stringify({ jwsSubscriptionStatus: JSON.stringify(value) }));
  assert.deepEqual((await huawei.syncSubscription(deps(), s, sub.subscription)).map(r => r.status), ['OPENED']);
  assert(shipped.includes(firstMonth.purchaseOrderId));
  const state = await membership.readMembership(pool, s);
  assert.equal(state.paidMonths, 1);
  const snapshot = await huawei.huaweiSubscriptionSnapshot(pool, s);
  assert.equal(snapshot.autoRenew, true);
  const renewal = monthly(s, generation, Date.now() + 29 * DAY);
  status(generation, [{ ...firstMonth, finishStatus: '1' }, renewal], Date.now() + 60 * DAY);
  await pool.query(`UPDATE iap_membership_subscriptions SET expires_at=now()+interval '2 hours',
    last_checked_at=now()-interval '2 hours' WHERE generation_id=$1`, [generation]);
  await huawei.reconcileHuaweiMemberships(deps());
  assert.equal((await membership.readMembership(pool, s)).paidMonths, 2);
  assert(shipped.includes(renewal.purchaseOrderId));
  status(generation, [{ ...firstMonth, finishStatus: '1' }, { ...renewal, finishStatus: '1', purchaseOrderRevocationReasonCode: '1' }],
    Date.now() + 30 * DAY);
  for (let i = 0; i < 2; i++) {
    await pool.query(`UPDATE iap_membership_subscriptions SET expires_at=now()+interval '2 hours',
      last_checked_at=now()-interval '2 hours' WHERE generation_id=$1`, [generation]);
    await huawei.reconcileHuaweiMemberships(deps());
  }
  assert.equal(await debt(s), 60);
  pass('a subscription opens, renews through reconciliation, and a refunded renewal becomes 60 points of debt once');

  step = 'renewal stays with the first account';
  const other = await user();
  const orphan = { ...monthly(s, generation), developerPayload: undefined };
  const stolen = await huawei.syncSubscription(deps(), other, status(generation, [firstMonth, orphan], Date.now() + 60 * DAY));
  assert(stolen.every(r => r.status === 'OTHER_ACCOUNT'));
  assert.equal(await membership.readMembership(pool, other), null);
  pass('renewals of a subscription never go to another account');

  step = 'refunded lifetime';
  await pool.query(`UPDATE iap_membership_orders SET last_checked_at=now()-interval '7 hours' WHERE purchase_order_id=$1`,
    [order.purchaseOrderId]);
  orders.set(order.purchaseOrderId, { ...order, purchaseOrderRevocationReasonCode: '1' });
  const reconciled = await huawei.reconcileHuaweiMemberships(deps());
  assert(reconciled.reversed >= 1);
  // a had 1290 paid points from the second order, so the refund is taken back from them without debt.
  assert.equal(await paid(a), 0);
  assert.equal(await debt(a), 0);
  pass('a refunded lifetime order takes its points back');
  console.log(`PASS: ${passed} Huawei membership checks against real PostgreSQL`);
} catch (error) {
  console.error('FAIL', step, error);
  process.exitCode = 1;
} finally {
  if (pool) {
    // end() resolves before the sockets close; dropping the database then would cut them off and count as a failure.
    let open = pool.totalCount;
    const closed = new Promise(done => { if (!open) done(); pool.on('remove', () => { if (--open <= 0) done(); }); });
    await pool.end().catch(() => {});
    await Promise.race([closed, new Promise(done => setTimeout(done, 5000))]);
  }
  if (created) await admin.query(`DROP DATABASE IF EXISTS "${database}" WITH (FORCE)`).catch(e => {
    console.error('Could not drop', database, e.message); process.exitCode = 1; });
  if (roleCreated) await admin.query(`DROP ROLE IF EXISTS "${role}"`).catch(e => {
    console.error('Could not drop role', role, e.message); process.exitCode = 1; });
  await admin.end().catch(() => {});
}
process.exit(process.exitCode ?? 0);
