// Preflight in a candidate copy of the runtime (cwd), with the service environment loaded; no database, no network.
// Loads the new iap.js, huaweiMembership.js and accountAuth.js, signs a Huawei IAP request token with the configured
// key, mounts the two new routes on a throwaway Fastify, and checks that index.js wires routes, snapshot and timer.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.cwd();
const load = name => import(pathToFileURL(resolve(root, name)).href);
const require = createRequire(resolve(root, 'package.json'));
const Fastify = require('fastify');
const { config } = await load('config.js');
const iap = await load('iap.js');
const huawei = await load('huaweiMembership.js');
const auth = await load('accountAuth.js');

for (const name of ['verifyPurchaseData', 'queryHuaweiPurchaseOrder', 'queryHuaweiSubscriptionStatus',
  'confirmHuaweiSubscriptionShipped', 'verifyHuaweiJws', 'createIapAuthorization', 'pointsForProduct']) {
  assert.equal(typeof iap[name], 'function', `iap.js: ${name} missing`);
}
// Consumable point recharge is unchanged.
assert.equal(iap.pointsForProduct('legado_points_60'), 60);
// The configured IAP key still signs request tokens (no request is sent).
const token = await iap.createIapAuthorization('{}');
assert.equal(token.split('.').length, 3, 'IAP authorization token');
assert(config.huaweiAppId, 'HUAWEI_APP_ID');

assert.deepEqual(huawei.HUAWEI_MEMBERSHIP_PRODUCTS.map(p => `${p.productId}:${p.sku}:${p.productType}`), [
  'legado_member_monthly:MONTHLY:2', 'legado_member_annual:ANNUAL:2',
  'legado_member_lifetime1:LIFETIME:1', 'legado_member_super_lifetime1:SUPER_LIFETIME:1']);
assert.equal(huawei.memberDeveloperPayload('00000000-0000-4000-8000-000000000001').length, 40);
assert.equal(huawei.membershipOrderPoints({ price: 4800, currency: 'CNY' }, 'ANNUAL'), 480);
for (const table of ['iap_membership_orders', 'iap_membership_subscriptions']) {
  assert(auth.DELETION_KEEPS_TABLES.includes(table), `${table} classified for account deletion`);
}

const app = Fastify();
const unused = async () => { throw new Error('unexpected database use in preflight'); };
const gateway = { appId: 'x', bundleName: 'x', verifyJws: unused, queryOrder: unused, querySubscription: unused,
  confirmSubscriptionShipped: unused };
huawei.registerHuaweiMembershipRoutes(app, {
  enabled: true, superEnabled: true, gateway, transaction: unused, account: unused, limit: async () => {},
  userId: () => '00000000-0000-4000-8000-000000000001',
  authenticate: async (req, reply) => { if (!req.headers.authorization) await reply.code(401).send({ code: 'UNAUTHORIZED' }); }
});
await app.ready();
assert.equal((await app.inject({ method: 'GET', url: '/v1/membership/huawei/config' })).statusCode, 401);
assert.equal((await app.inject({ method: 'POST', url: '/v1/membership/huawei/deliver', payload: {} })).statusCode, 401);
const configured = await app.inject({ method: 'GET', url: '/v1/membership/huawei/config', headers: { authorization: 'Bearer x' } });
assert.equal(configured.statusCode, 200);
assert.equal(configured.json().products.length, 4);
await app.close();

const index = readFileSync(resolve(root, 'index.js'), 'utf8');
assert(/registerHuaweiMembershipRoutes\(app,/.test(index), 'index.js mounts the Huawei membership routes');
assert(index.includes('huaweiSubscription: config.membershipEnabled ? await huaweiSubscriptionSnapshot(db, userId)'),
  'index.js adds huaweiSubscription to the account snapshot');
assert(index.includes('reconcileHuaweiMemberships(huaweiMembershipDeps)'), 'index.js schedules reconciliation');
assert(/from '\.\/huaweiMembership\.js'/.test(index), 'index.js imports huaweiMembership.js');
console.log(`PASS: candidate modules load; Huawei membership routes mount; IAP key signs (membership ${
  config.membershipEnabled ? 'enabled' : 'DISABLED: routes answer 503 and reconciliation stays off'})`);
process.exit(0);
