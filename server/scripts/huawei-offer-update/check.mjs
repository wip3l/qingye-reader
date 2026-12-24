// Preflight in a candidate copy of the runtime (cwd), with the service environment loaded; no database, no network.
// Loads the new iap.js, huaweiMembership.js and membershipService.js, signs a promotional offer with the configured IAP
// key, mounts the Huawei membership routes on a throwaway Fastify, and checks that index.js wires the signer.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.cwd();
const load = name => import(pathToFileURL(resolve(root, name)).href);
const require = createRequire(resolve(root, 'package.json'));
const Fastify = require('fastify');
const { decodeJwt, decodeProtectedHeader } = await import(pathToFileURL(require.resolve('jose')).href);
const { config } = await load('config.js');
const iap = await load('iap.js');
const huawei = await load('huaweiMembership.js');
const membership = await load('membershipService.js');

for (const name of ['verifyPurchaseData', 'queryHuaweiPurchaseOrder', 'queryHuaweiSubscriptionStatus',
  'confirmHuaweiSubscriptionShipped', 'verifyHuaweiJws', 'createIapAuthorization', 'pointsForProduct',
  'signHuaweiOffer']) {
  assert.equal(typeof iap[name], 'function', `iap.js: ${name} missing`);
}
// Consumable point recharge is unchanged.
assert.equal(iap.pointsForProduct('legado_points_60'), 60);
// The configured IAP key still signs request tokens (no request is sent).
const token = await iap.createIapAuthorization('{}');
assert.equal(token.split('.').length, 3, 'IAP authorization token');
const body = decodeJwt(token);
assert(body.exp - body.iat === 3600 && /^[0-9a-f]{64}$/.test(body.digest), 'request token claims are unchanged');
// The signed purchase parameter for a promotional offer, as Huawei documents it.
const signed = await iap.signHuaweiOffer('legado_member_lifetime1', 'half261225');
assert.deepEqual(decodeProtectedHeader(signed), { alg: 'ES256', typ: 'JWT', kid: config.iapKeyId });
const claims = decodeJwt(signed);
assert.deepEqual([claims.iss, claims.aud, claims.aid, claims.exp - claims.iat],
  [config.iapIssuerId, 'iap-v1', config.huaweiAppId, 600]);
const offer = JSON.parse(claims.data);
assert.deepEqual(offer.productItem, { applicationId: config.huaweiAppId, productId: 'legado_member_lifetime1' });
assert.equal(offer.offerInfo.offerId, 'half261225');
assert(/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(offer.offerInfo.nonce), 'lowercase UUID nonce');
assert(config.huaweiAppId, 'HUAWEI_APP_ID');

assert.deepEqual(huawei.HUAWEI_MEMBERSHIP_PRODUCTS.map(p => `${p.productId}:${p.sku}:${p.productType}`), [
  'legado_member_monthly:MONTHLY:2', 'legado_member_annual:ANNUAL:2',
  'legado_member_lifetime1:LIFETIME:1', 'legado_member_super_lifetime1:SUPER_LIFETIME:1']);
assert.equal(huawei.memberDeveloperPayload('00000000-0000-4000-8000-000000000001').length, 40);
assert.equal(huawei.membershipOrderPoints({ price: 4800, currency: 'CNY' }, 'ANNUAL'), 480);
assert.equal(typeof membership.paidOrderPrice, 'function', 'membershipService.js prices orders at payment time');

const app = Fastify();
const unused = async () => { throw new Error('unexpected database use in preflight'); };
const gateway = { appId: 'x', bundleName: 'x', verifyJws: unused, queryOrder: unused, querySubscription: unused,
  confirmSubscriptionShipped: unused, signOffer: unused };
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
assert.equal(configured.json().offersSupported, true);
assert.equal((await app.inject({ method: 'POST', url: '/v1/membership/huawei/offer', payload: {} })).statusCode, 401);
await app.close();

const index = readFileSync(resolve(root, 'index.js'), 'utf8');
assert(/registerHuaweiMembershipRoutes\(app,/.test(index), 'index.js mounts the Huawei membership routes');
assert(/signOffer: signHuaweiOffer/.test(index), 'index.js wires the offer signer');
assert(index.includes('huaweiSubscription: config.membershipEnabled ? await huaweiSubscriptionSnapshot(db, userId)'),
  'index.js adds huaweiSubscription to the account snapshot');
assert(index.includes('reconcileHuaweiMemberships(huaweiMembershipDeps)'), 'index.js schedules reconciliation');
assert(/from '\.\/huaweiMembership\.js'/.test(index), 'index.js imports huaweiMembership.js');
console.log(`PASS: candidate modules load; Huawei membership routes mount; IAP key signs offers (membership ${
  config.membershipEnabled ? 'enabled' : 'DISABLED: routes answer 503 and reconciliation stays off'})`);
process.exit(0);
