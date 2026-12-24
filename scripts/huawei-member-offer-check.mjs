// Run with: node --experimental-strip-types scripts/huawei-member-offer-check.mjs
// 华为后台的“促销优惠”：页面显示的价格就是下单时用的价格；签不了名、活动变了都不能悄悄按原价收款。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = path => fs.readFileSync(new URL(`../entry/src/main/ets/${path}`, import.meta.url), 'utf8');
const strip = text => stripTypeScriptTypes(text.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export /gm, ''), { mode: 'strip' });
const page = read('pages/AccountCenter.ets');
const method = name => {
  const start = new RegExp(`^  (?:async )?${name}\\(`, 'm').exec(page).index;
  return page.slice(start, page.indexOf('\n  }\n', start) + 4);
};

const yuan = value => `¥${value.toFixed(2)}`;
const offer = (offerId, value) => ({ offerId, localPrice: yuan(value), microPrice: Math.round(value * 1e6) });
/** 华为与服务端都是假的；remote 是商店里的商品，catalog 是服务端目录，quote 是报价。 */
function harness({ offersSupported = true, offers = [], currency = 'CNY', pricePoints = 645, credit = 0, coupon = 0 } = {}) {
  const calls = { purchases: [], dialogs: [], toasts: [], signed: [] };
  const state = { offers, currency, pricePoints, credit, coupon, signError: null, purchaseError: null, answer: () => 0 };
  const catalog = () => ({ products: [{ sku: 'LIFETIME', name: '终身会员', points: 1290, months: null, salesEnabled: true,
    salesStartsAt: null, pricePoints: state.pricePoints, promotion: state.pricePoints < 1290 ? { label: '首发半价' } : null }] });
  const sandbox = vm.createContext({ console: { info() {}, warn() {}, error() {} },
    iap: { ProductType: { NONCONSUMABLE: 1, AUTORENEWABLE: 2 },
      IAPErrorCode: { USER_CANCELED: 1, PRODUCT_OWNED: 2, SYSTEM_ERROR: 3, INVALID_PROMOTIONAL_OFFER: 1001860059 },
      queryProducts: async (_context, { productIds }) => productIds.map(id => ({ id, localPrice: '¥129.00', microPrice: 129e6,
        currency: state.currency, promotionalOffers: state.offers })),
      createPurchase: async (_context, parameter) => {
        if (state.purchaseError) throw state.purchaseError;
        calls.purchases.push(parameter);
        return { purchaseData: '{}' };
      }, finishPurchase: async () => {} },
    AccountSessionStore: { account: () => ({ userId: 'u' }), isLoggedIn: () => true, token: () => 't', updateSnapshot: async () => {} },
    AccountCommerceApi: {
      fetchHuaweiMemberConfig: async () => ({ developerPayload: 'payload', offersSupported,
        products: [{ productId: 'life', sku: 'LIFETIME', productType: 1, salesEnabled: true }] }),
      fetchMembershipCatalog: async () => catalog(),
      quoteMembership: async () => ({ listPoints: state.pricePoints, creditPoints: state.credit, couponPoints: state.coupon,
        payablePoints: state.pricePoints - state.credit - state.coupon }),
      signHuaweiOffer: async (...args) => { if (state.signError) throw state.signError; calls.signed.push(args); return 'jws'; },
      deliverHuaweiMembership: async () => ({ orders: [{ sku: 'LIFETIME', status: 'OPENED', leftoverPoints: 0 }], account: {} }) },
    MembershipIcons: { SKUS: ['MONTHLY', 'ANNUAL', 'LIFETIME', 'SUPER_LIFETIME'], accent: () => '#000', label: () => '终身会员' },
    HdsFeedback: { showToast: text => calls.toasts.push(text) }, CloudAutoSync: { schedule() {} },
    ThemedDialog: { showDialog: async (_ui, options) => { calls.dialogs.push(options); return { index: state.answer(options) }; } } });
  vm.runInContext(strip(read('account/HuaweiMemberPrice.ets')) + strip(read('account/HuaweiMembershipService.ets')) +
    '\nglobalThis.Service = HuaweiMembershipService;', sandbox);
  const names = ['applyHuaweiPrices', 'yuanPrice', 'yuanListPrice', 'huaweiOffer', 'priceOf', 'huaweiPriceUnchanged',
    'buyWithHuawei', 'confirmHuaweiPurchase', 'huaweiResultMessage'];
  const view = vm.runInContext(stripTypeScriptTypes(`({${names.map(method).join(',')}})`, { mode: 'strip' }), sandbox);
  Object.assign(view, { context: {}, accountLoggedIn: true, memberBusy: false, huaweiPrices: [], memberProducts: catalog().products,
    membership: { active: credit > 0 }, membershipSku: credit > 0 ? 'LIFETIME' : '', huaweiSubscription: null, paidPoints: 0,
    selectedProduct() { return this.memberProducts[0]; }, huaweiPayEnabled: () => true, huaweiPlanName: product => product.name,
    memberAction: () => '开通', subTextColor: () => '#000', getUIContext: () => ({}), applyAccountMembership() {},
    ensureSelectableSku() {}, errorMessage: error => error.message, buyMembership: async () => { calls.points = true; } });
  const open = async () => { await sandbox.Service.loadPrices({}); view.applyHuaweiPrices(); };
  const shown = () => [view.yuanPrice(view.memberProducts[0]), view.yuanListPrice(view.memberProducts[0])];
  return { view, state, calls, open, shown };
}

{
  const h = harness({ offers: [offer('half', 64.5), offer('sixty', 77.4)] });
  await h.open();
  assert.deepEqual(h.shown(), ['¥64.5', '¥129']);
  await h.view.buyWithHuawei();
  assert.equal(h.calls.dialogs.length, 0, 'nothing is overpaid, so there is nothing to explain');
  assert.deepEqual([...h.calls.signed[0]], ['LIFETIME', 'half', 645, 't']);
  assert.deepEqual({ ...h.calls.purchases[0] }, { productId: 'life', productType: 1, developerPayload: 'payload',
    promotionalOfferId: 'half', jwsRepresentation: 'jws' });
}
{
  // 升级抵扣：付促销价，多付的只有抵扣那部分。
  const h = harness({ offers: [offer('half', 64.5)], credit: 200 });
  h.state.answer = options => options.buttons.length - 1;
  await h.open();
  await h.view.buyWithHuawei();
  assert.match(h.calls.dialogs[0].message, /¥64\.5（首发半价）[\s\S]*多付的 200 点[\s\S]*只需 445 点/);
  assert.doesNotMatch(h.calls.dialogs[0].message, /活动价少付|129/);
  assert.equal(h.calls.purchases[0].promotionalOfferId, 'half');
}
{
  // 促销价低于服务端当前活动价：付了也开不出会员，不用它，改用下一档。
  const h = harness({ offers: [offer('half', 64.5), offer('sixty', 77.4)], pricePoints: 774 });
  await h.open();
  assert.deepEqual(h.shown(), ['¥77.4', '¥129']);
  h.state.pricePoints = 1290;
  h.view.memberProducts[0].pricePoints = 1290;
  assert.deepEqual(h.shown(), ['¥129', '¥129'], 'no promotion on the server, no offer');
}
for (const [name, options] of [['old server', { offersSupported: false }], ['other currency', { currency: 'USD' }]]) {
  const h = harness({ offers: [offer('half', 64.5)], ...options });
  h.state.answer = dialog => dialog.buttons.length - 1;
  await h.open();
  assert.deepEqual(h.shown(), ['¥129', '¥129'], name);
  await h.view.buyWithHuawei();
  assert.match(h.calls.dialogs[0].message, /活动价少付 645 点[\s\S]*多付的 645 点/, name);
  assert.equal(h.calls.purchases[0].promotionalOfferId, undefined, name);
}
{
  // 页面开着时活动变了：先更新价格让用户再确认，不付款。
  const h = harness({ offers: [offer('half', 64.5)] });
  await h.open();
  h.state.offers = [offer('sixty', 77.4)];
  h.state.pricePoints = 774;
  await h.view.buyWithHuawei();
  assert.deepEqual([h.calls.purchases.length, h.calls.toasts.at(-1), h.view.memberBusy], [0, '价格已更新，请确认后再付款', false]);
  assert.deepEqual(h.shown(), ['¥77.4', '¥129']);
  await h.view.buyWithHuawei();
  assert.equal(h.calls.purchases[0].promotionalOfferId, 'sixty');
}
{
  const h = harness({ offers: [offer('half', 64.5)] });
  await h.open();
  h.state.signError = new Error('签名失败');
  await h.view.buyWithHuawei();
  assert.deepEqual([h.calls.purchases.length, h.calls.toasts.at(-1)], [0, '签名失败'], 'never falls back to the list price');
  h.state.signError = null;
  h.state.purchaseError = Object.assign(new Error('invalid offer'), { code: 1001860059 });
  await h.view.buyWithHuawei();
  assert.equal(h.calls.toasts.at(-1), '活动价已变化，请刷新后再试');
}
console.log('PASS: the promotional price shown is the price charged; changed or unusable offers never charge silently');
