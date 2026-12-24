import {
  X509Certificate,
  createHash,
  randomUUID,
  timingSafeEqual
} from 'node:crypto';
import { readFile } from 'node:fs/promises';
import {
  SignJWT,
  compactVerify,
  decodeProtectedHeader,
  importPKCS8
} from 'jose';
import { config, readSecretFile } from './config.js';

interface PurchaseData {
  jwsPurchaseOrder?: string;
}

export interface PurchaseOrderPayload {
  environment?: string;
  developerPayload?: string;
  /** 价格，单位分。 */
  price?: number | string;
  currency?: string;
  revocationTime?: number;
  /** 以下只在自动续期订阅的订单里有。 */
  subGroupGenerationId?: string;
  subscriptionId?: string;
  subGroupId?: string;
  duration?: string;
  /** 0 正常周期段，1 开发者延期段（没有付款）。 */
  durationTypeCode?: string | number;
  offerTypeCode?: string;
  offerId?: string;
  applicationId?: string;
  packageName?: string;
  productId?: string;
  productType?: string | number;
  purchaseOrderId?: string;
  purchaseToken?: string;
  purchaseState?: string | number;
  purchaseStatus?: string | number;
  status?: string | number;
  finishStatus?: string | number;
  purchaseOrderRevocationReasonCode?: string | number;
  purchaseTime?: number;
}

/** 订阅状态（SubscriptionStatus）。status：1 生效中、2 已到期、3 尝试扣费、5 撤销。 */
export interface SubscriptionStatusPayload {
  subGroupGenerationId?: string;
  subscriptionId?: string;
  purchaseToken?: string;
  status?: string | number;
  expiresTime?: number;
  lastPurchaseOrder?: PurchaseOrderPayload;
  recentPurchaseOrderList?: PurchaseOrderPayload[];
  renewalInfo?: {
    productId?: string;
    nextRenewPeriodProductId?: string;
    autoRenewStatusCode?: string | number;
    hasInBillingRetryPeriod?: boolean;
    renewalPrice?: number;
    currency?: string;
    renewalTime?: number;
  };
}

/** 订阅组状态（SubGroupStatusPayload）。 */
export interface SubGroupStatusPayload {
  environment?: string;
  applicationId?: string;
  packageName?: string;
  subGroupId?: string;
  lastSubscriptionStatus?: SubscriptionStatusPayload;
  historySubscriptionStatusList?: SubscriptionStatusPayload[];
}

interface SubscriptionStatusResponse {
  responseCode?: string;
  responseMessage?: string;
  jwsSubGroupStatus?: string;
}

interface OrderStatusResponse {
  responseCode?: string;
  responseMessage?: string;
  jwsPurchaseOrder?: string;
}

const PRODUCT_POINTS = new Map<string, number>([
  ['legado_points_10', 10],
  ['legado_points_60', 60],
  ['legado_points_100', 100],
  ['legado_points_300', 300],
  ['legado_points_500', 500],
  ['legado_points_1000', 1000]
]);
let privateKeyPromise: ReturnType<typeof importPKCS8> | null = null;
let pinnedRootPromise: Promise<X509Certificate> | null = null;

export function pointsForProduct(productId: string): number {
  const points = PRODUCT_POINTS.get(productId);
  if (!points) {
    throw new Error('Unknown IAP product');
  }
  return points;
}

export async function verifyPurchaseData(purchaseDataRaw: string): Promise<PurchaseOrderPayload> {
  let purchaseData: PurchaseData;
  try {
    purchaseData = JSON.parse(purchaseDataRaw) as PurchaseData;
  } catch {
    throw new Error('Malformed purchaseData');
  }
  if (!purchaseData.jwsPurchaseOrder) {
    throw new Error('Missing jwsPurchaseOrder');
  }

  // Verify the device result first so untrusted values are never used as authoritative data.
  const devicePayload = await verifyHuaweiJws(purchaseData.jwsPurchaseOrder);
  requireOrderIdentity(devicePayload);

  // Query Huawei's server for the latest state and verify that independently signed response.
  const payload = await queryHuaweiPurchaseOrder(
    devicePayload.purchaseOrderId!,
    devicePayload.purchaseToken!
  );
  if (payload.purchaseOrderId !== devicePayload.purchaseOrderId ||
    payload.purchaseToken !== devicePayload.purchaseToken) {
    throw new Error('Huawei order identity mismatch');
  }
  if (payload.productId !== devicePayload.productId) {
    throw new Error('Huawei order product mismatch');
  }
  if (payload.applicationId && payload.applicationId !== config.huaweiAppId) {
    throw new Error('Huawei order application mismatch');
  }
  if (payload.packageName && payload.packageName !== config.huaweiBundleName) {
    throw new Error('Huawei order package mismatch');
  }
  ensureDeliverableState(payload);
  pointsForProduct(payload.productId!);
  return payload;
}

export async function queryHuaweiPurchaseOrder(
  purchaseOrderId: string,
  purchaseToken: string
): Promise<PurchaseOrderPayload> {
  const requestBody = JSON.stringify({ purchaseOrderId, purchaseToken });
  const authorization = await createIapAuthorization(requestBody);
  const response = await fetch(
    `${config.iapRootUrl}/order/harmony/v1/application/order/status/query`,
    {
      method: 'POST',
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json;charset=UTF-8',
        'Authorization': `Bearer ${authorization}`
      },
      body: requestBody,
      signal: AbortSignal.timeout(config.http.upstreamTimeoutMs)
    }
  );
  let orderStatus: OrderStatusResponse;
  try {
    orderStatus = await response.json() as OrderStatusResponse;
  } catch {
    throw new Error('Huawei IAP returned an invalid response');
  }
  if (!response.ok || orderStatus.responseCode !== '0' || !orderStatus.jwsPurchaseOrder) {
    throw new Error('Huawei IAP order status query failed');
  }
  const payload = await verifyHuaweiJws(orderStatus.jwsPurchaseOrder);
  requireOrderIdentity(payload);
  if (payload.purchaseOrderId !== purchaseOrderId || payload.purchaseToken !== purchaseToken) {
    throw new Error('Huawei order identity mismatch');
  }
  return payload;
}

/** 服务端订阅状态查询：返回验过签的订阅组状态。 */
export async function queryHuaweiSubscriptionStatus(
  purchaseOrderId: string,
  purchaseToken: string
): Promise<SubGroupStatusPayload> {
  const response = await postIap('/subscription/harmony/v1/application/subscription/status/query',
    { purchaseOrderId, purchaseToken });
  const body = response as SubscriptionStatusResponse;
  if (body.responseCode !== '0' || !body.jwsSubGroupStatus) {
    throw new Error(`Huawei IAP subscription status query failed (${body.responseCode ?? 'missing'})`);
  }
  return verifyHuaweiJws<SubGroupStatusPayload>(body.jwsSubGroupStatus);
}

/** 服务端订阅确认发货。自动续期订阅不确认发货，华为下一期扣不了费。 */
export async function confirmHuaweiSubscriptionShipped(purchaseOrderId: string, purchaseToken: string): Promise<void> {
  const body = await postIap('/subscription/harmony/v1/application/purchase/shipped/confirm',
    { purchaseOrderId, purchaseToken }) as { responseCode?: string };
  if (body.responseCode !== '0') {
    throw new Error(`Huawei IAP subscription shipping confirmation failed (${body.responseCode ?? 'missing'})`);
  }
}

async function postIap(path: string, payload: Record<string, string>): Promise<unknown> {
  const requestBody = JSON.stringify(payload);
  const authorization = await createIapAuthorization(requestBody);
  const response = await fetch(`${config.iapRootUrl}${path}`, {
    method: 'POST',
    headers: {
      'Accept': 'application/json',
      'Content-Type': 'application/json;charset=UTF-8',
      'Authorization': `Bearer ${authorization}`
    },
    body: requestBody,
    signal: AbortSignal.timeout(config.http.upstreamTimeoutMs)
  });
  try {
    return await response.json();
  } catch {
    throw new Error(`Huawei IAP returned an invalid response (HTTP ${response.status})`);
  }
}

export async function createIapAuthorization(body: string): Promise<string> {
  return signIapJwt({ digest: createHash('sha256').update(body, 'utf8').digest('hex') }, 3600);
}

/**
 * 华为“促销优惠”的签名购买参数（jwsRepresentation）。应用下单时要和优惠标识一起传给华为，否则按原价扣款。
 * 有效期只给十分钟，避免活动结束后还能拿旧签名下单。
 */
export async function signHuaweiOffer(productId: string, offerId: string): Promise<string> {
  return signIapJwt({ data: JSON.stringify({
    productItem: { applicationId: config.huaweiAppId, productId },
    offerInfo: { offerId, nonce: randomUUID() }
  }) }, 600);
}

async function signIapJwt(claims: Record<string, string>, seconds: number): Promise<string> {
  privateKeyPromise ||= readSecretFile(config.iapPrivateKeyPath)
    .then((privateKeyPem) => importPKCS8(privateKeyPem, 'ES256'));
  const privateKey = await privateKeyPromise;
  const now = Math.floor(Date.now() / 1000);
  return new SignJWT({
    iss: config.iapIssuerId,
    aud: 'iap-v1',
    iat: now,
    exp: now + seconds,
    aid: config.huaweiAppId,
    ...claims
  })
    .setProtectedHeader({ alg: 'ES256', typ: 'JWT', kid: config.iapKeyId })
    .sign(privateKey);
}

/** 验华为 IAP 签名的 JWS（证书链钉到配置的根证书），返回解出的 JSON。 */
export async function verifyHuaweiJws<T = PurchaseOrderPayload>(jws: string): Promise<T> {
  const header = decodeProtectedHeader(jws);
  if (header.alg !== 'ES256' || !Array.isArray(header.x5c) || header.x5c.length !== 3) {
    throw new Error('Invalid Huawei IAP JWS header');
  }
  const certificates = header.x5c.map((encoded) =>
    new X509Certificate(Buffer.from(encoded, 'base64')));
  const leaf = certificates[0]!;
  const intermediate = certificates[1]!;
  const suppliedRoot = certificates[2]!;
  pinnedRootPromise ||= readFile(config.iapRootCaPath)
    .then((value) => new X509Certificate(value));
  const pinnedRoot = await pinnedRootPromise;
  const now = Date.now();
  for (const certificate of certificates) {
    if (now < Date.parse(certificate.validFrom) || now > Date.parse(certificate.validTo)) {
      throw new Error('Expired Huawei IAP signing certificate');
    }
  }
  if (!leaf.verify(intermediate.publicKey) ||
    !intermediate.verify(suppliedRoot.publicKey) ||
    !suppliedRoot.verify(suppliedRoot.publicKey)) {
    throw new Error('Invalid Huawei IAP certificate chain');
  }
  if (!sameBuffer(suppliedRoot.raw, pinnedRoot.raw)) {
    throw new Error('Untrusted Huawei IAP root certificate');
  }
  const verified = await compactVerify(jws, leaf.publicKey);
  return JSON.parse(new TextDecoder().decode(verified.payload)) as T;
}

function sameBuffer(left: Buffer, right: Buffer): boolean {
  return left.length === right.length && timingSafeEqual(left, right);
}

function requireOrderIdentity(payload: PurchaseOrderPayload): void {
  if (!payload.productId || !payload.purchaseOrderId || !payload.purchaseToken) {
    throw new Error('Incomplete Huawei purchase order');
  }
}

export function purchaseState(payload: PurchaseOrderPayload): string {
  return String(payload.purchaseState ?? payload.purchaseStatus ?? payload.status ?? '')
    .trim()
    .toUpperCase();
}

export function isRevokedPurchaseState(payload: PurchaseOrderPayload): boolean {
  const revocationReason = String(payload.purchaseOrderRevocationReasonCode ?? '').trim();
  return Boolean(revocationReason) || config.iap.revocationStatuses.has(purchaseState(payload));
}

export function isDeliverablePurchaseState(payload: PurchaseOrderPayload): boolean {
  // Huawei documents an empty purchaseOrderRevocationReasonCode as the
  // authoritative signal that the purchase succeeded. Any revocation reason
  // must fail closed before interpreting purchase or delivery state aliases.
  if (String(payload.purchaseOrderRevocationReasonCode ?? '').trim()) {
    return false;
  }

  const explicitState = payload.purchaseState ?? payload.purchaseStatus ?? payload.status;
  if (explicitState !== undefined && explicitState !== null && String(explicitState).trim()) {
    const value = String(explicitState).trim().toUpperCase();
    return config.iap.deliverableStatuses.has(value);
  }

  // HarmonyOS NEXT order-status responses can omit purchaseState. In those
  // responses finishStatus 2 is an unfinished purchase awaiting entitlement
  // delivery; legacy responses use 0 for the same condition. Status 1 is
  // already finished and must never be delivered again.
  const finish = String(payload.finishStatus ?? '').trim();
  return finish === '0' || finish === '2';
}

function ensureDeliverableState(payload: PurchaseOrderPayload): void {
  if (!isDeliverablePurchaseState(payload)) {
    const state = purchaseState(payload) || 'missing';
    const finish = String(payload.finishStatus ?? 'missing');
    const revoked = String(payload.purchaseOrderRevocationReasonCode ?? '').trim() ? 'present' : 'missing';
    throw new Error(
      `Huawei order is not in a deliverable state ` +
      `(purchaseState=${state}, finishStatus=${finish}, revocationReason=${revoked})`
    );
  }
}
