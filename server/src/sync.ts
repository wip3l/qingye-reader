import { PoolClient } from 'pg';
import { Buffer } from 'node:buffer';
import { randomUUID } from 'node:crypto';
import { config } from './config.js';
import { inTransaction, pool } from './db.js';
import { cloudQuotaBytes, membershipSnapshot } from './membershipService.js';
import { SourceQuota, sourceQuotaError } from './sourceQuota.js';

export class SyncApiError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string
  ) {
    super(message);
  }
}

const LONE_SURROGATE_SOURCE = '[\\ud800-\\udbff](?![\\udc00-\\udfff])|(?<![\\ud800-\\udbff])[\\udc00-\\udfff]';
const HAS_JSONB_UNSAFE = new RegExp(`\\u0000|${LONE_SURROGATE_SOURCE}`);
const LONE_SURROGATE = new RegExp(LONE_SURROGATE_SOURCE, 'g');

/**
 * PostgreSQL jsonb rejects U+0000 (22P05) and unpaired UTF-16 surrogates (22P02). Such
 * characters come from mis-decoded local files or book-source scripts; left in place they
 * fail the whole sync transaction on every retry. Drop NUL and replace lone surrogates.
 */
export function jsonbSafe<T>(value: T): T {
  if (typeof value === 'string') {
    return (HAS_JSONB_UNSAFE.test(value)
      ? value.replace(/\u0000/g, '').replace(LONE_SURROGATE, '\ufffd') : value) as T;
  }
  if (Array.isArray(value)) return value.map(item => jsonbSafe(item)) as T;
  if (value && typeof value === 'object') {
    // fromEntries defines own properties, so a "__proto__" key stays data.
    return Object.fromEntries(Object.entries(value).map(([key, item]) =>
      [jsonbSafe(key), jsonbSafe(item)])) as T;
  }
  return value;
}

export interface SyncOperationBody {
  opId?: string;
  entityType?: string;
  entityId?: string;
  operation?: string;
  baseRevision?: number;
  payload?: unknown;
}

export interface SyncExchangeBody {
  protocolVersion?: number;
  deviceId?: string;
  deviceName?: string;
  platform?: string;
  appVersion?: string;
  deviceKind?: string;
  conflictPolicy?: string;
  cursor?: number;
  operations?: SyncOperationBody[];
}

interface NormalizedOperation {
  opId: string;
  entityType: string;
  entityId: string;
  operation: 'upsert' | 'delete';
  baseRevision: number;
  payload: unknown | null;
  payloadBytes: number;
}

interface EntityRow {
  revision: string;
  payload: unknown | null;
  deleted: boolean;
}

/** 写入 sync_entity_history 的原因；见 037_sync_entity_history.sql。 */
type HistoryReason = 'local_first' | 'restore';

interface ReceiptRow {
  operation_id: string;
  accepted: boolean;
  revision: string;
  sequence_id: string | null;
  conflict_payload: unknown | null;
  conflict_deleted: boolean;
}

export interface SyncQuotaUsage {
  entityCount: number;
  entityBytes: number;
  changeCount: number;
  changeBytes: number;
  dailyWrites: number;
  initialSyncActive?: boolean;
  sourceQuota?: SourceQuota;
  entityByteLimit?: number;
  cloudRemaining?: number;
}

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const ENTITY_ID_PATTERN = /^[a-zA-Z0-9:_-]{1,160}$/;
const ALLOWED_ENTITY_TYPES = new Set([
  'bookshelf_item',
  'book_group',
  'reading_progress',
  'bookmark',
  'book_annotation',
  'book_mark',
  'read_work_merge',
  'reader_layout',
  'reader_settings',
  'replace_rule',
  'theme_settings',
  'appearance_mode',
  'bookshelf_display',
  'search_preferences',
  'custom_theme_schemes',
  'book_source'
]);
const DEVICE_KINDS = new Set(['phone', 'tablet', '2in1', 'foldable', 'unknown']);
const MAX_OPERATIONS = 100;
const MAX_PAYLOAD_BYTES = 64 * 1024;
// All custom theme schemes travel as one entity (images go through cloud files), so the payload
// grows with every scheme the user keeps.
// Bounded like the largest book sources: a conflict acknowledgement echoes the payload into a
// 2 MiB response, so a single entity must stay under half of it.
const MAX_THEME_SCHEMES_PAYLOAD_BYTES = 960 * 1024;
const MAX_BOOK_SOURCE_PAYLOAD_BYTES = 512 * 1024;
// Technical ceiling for permanent super members. A conflict acknowledgement echoes the remote
// payload and must stay below half of the 2 MiB response budget, so this is not unbounded.
export const MAX_SUPER_BOOK_SOURCE_PAYLOAD_BYTES = 960 * 1024;
// Keep each exchange useful for initial downloads. The response byte budget
// still caps large book-source payloads below this count when necessary.
const PULL_LIMIT = 100;
// 设置类数据每类只有一条（替换规则每条一项）。它们被“本地为主”或恢复操作强制替换时保留旧版本，
// 新装机误选“本地为主”把默认设置推上来后，用户还能从“设置历史”找回。
export const HISTORY_ENTITY_TYPES = new Set([
  'reader_settings',
  'replace_rule',
  'theme_settings',
  'appearance_mode',
  'bookshelf_display',
  'search_preferences',
  'custom_theme_schemes'
]);
export const HISTORY_KEEP_PER_ENTITY = 10;
export const HISTORY_KEEP_DAYS = 90;
export const HISTORY_MAX_BYTES_PER_USER = 3 * 1024 * 1024;
const HISTORY_LIST_ROWS = 300;
const HISTORY_LIST_GROUPS = 30;
const HISTORY_RESTORE_MAX = 64;
// 首次同步分好几页提交，同一台设备两分钟内的替换算作同一次。
const HISTORY_GROUP_WINDOW_MS = 2 * 60 * 1000;

export async function exchangeSync(userId: string, body: SyncExchangeBody) {
  const request = normalizeExchange(body);
  return inTransaction(async (client) => {
    await client.query(
      'SELECT pg_advisory_xact_lock(hashtextextended($1, 0))',
      [`sync-user:${userId}`]
    );
    const oversizedSource = request.operations.some((operation) =>
      operation.entityType === 'book_source' && operation.payloadBytes > MAX_BOOK_SOURCE_PAYLOAD_BYTES);
    const member = config.membershipEnabled &&
      (config.membershipSourceLimitsEnabled || config.cloudFiles.enabled || oversizedSource)
      ? await membershipSnapshot(client, userId) : null;
    const superMember = member?.active === true && member.state?.sku === 'SUPER_LIFETIME';
    // Resolve the account limit before rejecting a source, including sources above 960 KiB.
    // Legacy clients use this same endpoint and display the returned message verbatim.
    const maxBookSourceBytes = superMember ? MAX_SUPER_BOOK_SOURCE_PAYLOAD_BYTES : MAX_BOOK_SOURCE_PAYLOAD_BYTES;
    if (request.operations.some(operation =>
      operation.entityType === 'book_source' && operation.payloadBytes > maxBookSourceBytes)) {
      throw new SyncApiError(413, 'SYNC_PAYLOAD_TOO_LARGE',
        `单项同步数据不能超过 ${Math.round(maxBookSourceBytes / 1024)}KB`);
    }
    await registerDevice(
      client,
      userId,
      request.deviceId,
      request.deviceName,
      request.platform,
      request.appVersion,
      request.deviceKind,
      request.cursor
    );
    const quota = await loadSyncQuotaUsage(client, userId);
    const memberEntityBytes = Math.max(config.sync.maxEntityBytesPerUser, 320 * 1024 ** 2);
    if (member && config.membershipSourceLimitsEnabled) {
      const sources = await client.query(`SELECT count(*) AS count FROM sync_entities
        WHERE user_id=$1 AND entity_type='book_source' AND deleted_at IS NULL`, [userId]);
      quota.sourceQuota = { count: Number(sources.rows[0].count),
        maxCount: member.benefits.sourceCount, maxBytes: member.benefits.sourceBytes };
      quota.entityByteLimit = member.active ? memberEntityBytes : config.sync.maxEntityBytesPerUser;
    }
    // Cloud storage is shared even while per-tier source limits are disabled for rollout.
    if (superMember) {
      const used = await client.query(`SELECT
        COALESCE((SELECT sum(bytes) FROM cloud_files WHERE user_id=$1),0) AS file_bytes,
        COALESCE((SELECT sum(octet_length(payload::text)) FROM sync_entities
          WHERE user_id=$1 AND entity_type='book_source' AND deleted_at IS NULL),0) AS source_bytes`, [userId]);
      const sourceBytes = Number(used.rows[0].source_bytes);
      quota.cloudRemaining = await cloudQuotaBytes(client, userId) - Number(used.rows[0].file_bytes) - sourceBytes;
      // Sources may grow only into the shared cloud space; other sync data keeps the member budget.
      quota.entityByteLimit = memberEntityBytes + sourceBytes + Math.max(0, quota.cloudRemaining);
    }

    const acknowledgements = [];
    const receipts = await existingReceipts(
      client,
      userId,
      request.operations.map((operation) => operation.opId)
    );
    for (const operation of request.operations) {
      const receipt = receipts.get(operation.opId);
      if (receipt) {
        acknowledgements.push(receiptAck(receipt));
        continue;
      }
      acknowledgements.push(await applyOperation(
        client, userId, request.deviceId, operation, request.conflictPolicy, quota));
    }
    await persistSyncQuotaUsage(client, userId, quota);

    const acknowledgementBytes = Buffer.byteLength(JSON.stringify(acknowledgements), 'utf8');
    if (acknowledgementBytes > Math.floor(config.sync.responseBodyLimitBytes / 2)) {
      throw new SyncApiError(
        413,
        'SYNC_RESPONSE_TOO_LARGE',
        '同步冲突数据过多，请减小批次后重试'
      );
    }

    const changesResult = await client.query<{
      sequence_id: string;
      entity_type: string;
      entity_id: string;
      revision: string;
      operation: string;
      payload: unknown | null;
      device_id: string;
      created_at_ms: string;
    }>(
      `SELECT
         marker.sequence_id,
         entity.entity_type,
         entity.entity_id,
         entity.revision,
         CASE WHEN entity.deleted_at IS NULL THEN 'upsert' ELSE 'delete' END AS operation,
         entity.payload,
         entity.updated_by_device AS device_id,
         (extract(epoch FROM entity.updated_at) * 1000)::bigint AS created_at_ms
       FROM sync_changes marker
       JOIN sync_entities entity
         ON entity.user_id = marker.user_id
        AND entity.entity_type = marker.entity_type
        AND entity.entity_id = marker.entity_id
       WHERE marker.user_id = $1 AND marker.sequence_id > $2
       ORDER BY marker.sequence_id
       LIMIT $3`,
      [userId, request.cursor, PULL_LIMIT + 1]
    );
    const sourceRows = changesResult.rows.slice(0, PULL_LIMIT);
    const changes = [];
    let changeBytes = 0;
    const changeBudget = Math.max(
      1024,
      config.sync.responseBodyLimitBytes - acknowledgementBytes - 2048
    );
    for (const row of sourceRows) {
      const change = {
        sequenceId: Number(row.sequence_id),
        entityType: row.entity_type,
        entityId: row.entity_id,
        revision: Number(row.revision),
        operation: row.operation,
        payload: row.payload,
        deviceId: row.device_id,
        createdAt: Number(row.created_at_ms)
      };
      const bytes = Buffer.byteLength(JSON.stringify(change), 'utf8');
      if (changes.length > 0 && changeBytes + bytes > changeBudget) break;
      changes.push(change);
      changeBytes += bytes;
    }
    const hasMore = changesResult.rows.length > changes.length;
    const nextCursor = changes.length > 0 ?
      changes[changes.length - 1]!.sequenceId : request.cursor;
    return {
      protocolVersion: 1,
      acknowledgements,
      changes,
      nextCursor,
      hasMore,
      serverTime: Date.now()
    };
  });
}

export async function listSyncDevices(userId: string) {
  const result = await pool.query<{
    id: string;
    device_name: string;
    platform: string;
    app_version: string;
    device_kind: string;
    created_at_ms: string;
    last_seen_at_ms: string;
    revoked_at_ms: string | null;
  }>(
    `SELECT
       id, device_name, platform, app_version, device_kind,
       (extract(epoch FROM created_at) * 1000)::bigint AS created_at_ms,
       (extract(epoch FROM last_seen_at) * 1000)::bigint AS last_seen_at_ms,
       CASE WHEN revoked_at IS NULL THEN NULL
         ELSE (extract(epoch FROM revoked_at) * 1000)::bigint END AS revoked_at_ms
     FROM sync_devices
     WHERE user_id = $1
     ORDER BY last_seen_at DESC`,
    [userId]
  );
  return {
    devices: result.rows.map((row) => ({
      deviceId: row.id,
      deviceName: row.device_name,
      platform: row.platform,
      appVersion: row.app_version,
      deviceKind: row.device_kind || 'unknown',
      createdAt: Number(row.created_at_ms),
      lastSeenAt: Number(row.last_seen_at_ms),
      revokedAt: row.revoked_at_ms ? Number(row.revoked_at_ms) : null
    }))
  };
}

export async function syncSummary(userId: string) {
  const result = await pool.query<{ active_count: string; source_count: string }>(
    `SELECT count(*)::bigint AS active_count,
       count(*) FILTER (WHERE entity_type='book_source')::bigint AS source_count
     FROM sync_entities
     WHERE user_id = $1 AND deleted_at IS NULL`,
    [userId]
  );
  return { activeEntityCount: Number(result.rows[0]?.active_count || 0),
    sourceCount: Number(result.rows[0]?.source_count || 0),
    membershipLimitsEnabled: config.membershipEnabled && config.membershipSourceLimitsEnabled };
}

export async function renameSyncDevice(userId: string, deviceId: string, deviceName: string): Promise<void> {
  if (!UUID_PATTERN.test(deviceId)) {
    throw new SyncApiError(400, 'INVALID_DEVICE_ID', '设备标识无效');
  }
  const normalizedName = normalizeLabel(deviceName, 80);
  if (!normalizedName) {
    throw new SyncApiError(400, 'INVALID_DEVICE_NAME', '设备名称不能为空');
  }
  const result = await pool.query(
    `UPDATE sync_devices
     SET device_name = $3, name_customized = TRUE
     WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL`,
    [deviceId, userId, normalizedName]
  );
  if (!result.rowCount) {
    throw new SyncApiError(404, 'SYNC_DEVICE_NOT_FOUND', '同步设备不存在');
  }
}

export async function revokeSyncDevice(userId: string, deviceId: string): Promise<void> {
  if (!UUID_PATTERN.test(deviceId)) {
    throw new SyncApiError(400, 'INVALID_DEVICE_ID', '设备标识无效');
  }
  const result = await pool.query(
    `UPDATE sync_devices
     SET revoked_at = COALESCE(revoked_at, now())
     WHERE id = $1 AND user_id = $2`,
    [deviceId, userId]
  );
  if (!result.rowCount) {
    throw new SyncApiError(404, 'SYNC_DEVICE_NOT_FOUND', '同步设备不存在');
  }
}

function normalizeExchange(body: SyncExchangeBody) {
  if (body?.protocolVersion !== 1) {
    throw new SyncApiError(400, 'UNSUPPORTED_SYNC_PROTOCOL', '同步协议版本不受支持');
  }
  const deviceId = body.deviceId?.trim() || '';
  if (!UUID_PATTERN.test(deviceId)) {
    throw new SyncApiError(400, 'INVALID_DEVICE_ID', '设备标识无效');
  }
  const cursor = Number(body.cursor || 0);
  if (!Number.isSafeInteger(cursor) || cursor < 0) {
    throw new SyncApiError(400, 'INVALID_SYNC_CURSOR', '同步游标无效');
  }
  const sourceOperations = body.operations || [];
  if (!Array.isArray(sourceOperations) || sourceOperations.length > MAX_OPERATIONS) {
    throw new SyncApiError(400, 'TOO_MANY_SYNC_OPERATIONS', `单次最多同步 ${MAX_OPERATIONS} 项`);
  }
  return {
    deviceId,
    deviceName: normalizeLabel(body.deviceName, 80),
    platform: normalizeLabel(body.platform, 30),
    appVersion: normalizeLabel(body.appVersion, 40),
    deviceKind: normalizeDeviceKind(body.deviceKind),
    conflictPolicy: body.conflictPolicy === 'local' ? 'local' : 'cloud',
    cursor,
    // The route bounds the entire request body. Defer only the book-source size check
    // until exchangeSync resolves membership; other entity limits still apply here.
    operations: sourceOperations.map(operation => normalizeOperation(operation, null))
  };
}

export function normalizeOperation(source: SyncOperationBody,
  maxBookSourceBytes: number | null = MAX_BOOK_SOURCE_PAYLOAD_BYTES): NormalizedOperation {
  const opId = source?.opId?.trim() || '';
  if (!UUID_PATTERN.test(opId)) {
    throw new SyncApiError(400, 'INVALID_OPERATION_ID', '同步操作标识无效');
  }
  const entityType = source.entityType?.trim() || '';
  if (!ALLOWED_ENTITY_TYPES.has(entityType)) {
    throw new SyncApiError(400, 'INVALID_ENTITY_TYPE', '同步数据类型无效');
  }
  const entityId = source.entityId?.trim() || '';
  if (!ENTITY_ID_PATTERN.test(entityId)) {
    throw new SyncApiError(400, 'INVALID_ENTITY_ID', '同步数据标识无效');
  }
  if (source.operation !== 'upsert' && source.operation !== 'delete') {
    throw new SyncApiError(400, 'INVALID_SYNC_OPERATION', '同步操作类型无效');
  }
  const baseRevision = Number(source.baseRevision || 0);
  if (!Number.isSafeInteger(baseRevision) || baseRevision < 0) {
    throw new SyncApiError(400, 'INVALID_BASE_REVISION', '同步基础版本无效');
  }
  let payload: unknown | null = null;
  let payloadBytes = 0;
  if (source.operation === 'upsert') {
    if (!source.payload || typeof source.payload !== 'object' || Array.isArray(source.payload)) {
      throw new SyncApiError(400, 'INVALID_SYNC_PAYLOAD', '同步数据内容无效');
    }
    payload = jsonbSafe(source.payload);
    const serialized = JSON.stringify(payload);
    const maxPayloadBytes = entityType === 'book_source' ? maxBookSourceBytes :
      entityType === 'custom_theme_schemes' ? MAX_THEME_SCHEMES_PAYLOAD_BYTES : MAX_PAYLOAD_BYTES;
    payloadBytes = Buffer.byteLength(serialized, 'utf8');
    if (maxPayloadBytes !== null && payloadBytes > maxPayloadBytes) {
      throw new SyncApiError(413, 'SYNC_PAYLOAD_TOO_LARGE',
        `单项同步数据不能超过 ${Math.round(maxPayloadBytes / 1024)}KB`);
    }
  }
  return {
    opId,
    entityType,
    entityId,
    operation: source.operation,
    baseRevision,
    payload,
    payloadBytes
  };
}

export async function registerDevice(
  client: PoolClient,
  userId: string,
  deviceId: string,
  deviceName: string,
  platform: string,
  appVersion: string,
  deviceKind: string,
  cursor: number
): Promise<void> {
  const existing = await client.query<{ user_id: string; revoked: boolean }>(
    `SELECT user_id, revoked_at IS NOT NULL AS revoked
     FROM sync_devices
     WHERE id = $1
     FOR UPDATE`,
    [deviceId]
  );
  if (existing.rowCount) {
    const row = existing.rows[0]!;
    if (row.user_id !== userId) {
      throw new SyncApiError(403, 'SYNC_DEVICE_ACCOUNT_MISMATCH', '该设备已绑定其他账号');
    }
    if (row.revoked) {
      throw new SyncApiError(403, 'SYNC_DEVICE_REVOKED', '该同步设备已被移除');
    }
    await client.query(
      `UPDATE sync_devices
       SET device_name = CASE WHEN name_customized THEN device_name ELSE $2 END,
           platform = $3, app_version = $4, device_kind = $5,
           last_seen_at = now(),
           last_sync_cursor = GREATEST(last_sync_cursor, $6),
           last_cursor_at = CASE WHEN $6 > last_sync_cursor THEN now() ELSE last_cursor_at END
       WHERE id = $1`,
      [deviceId, deviceName, platform, appVersion, deviceKind, cursor]
    );
    return;
  }
  await client.query(
    `DELETE FROM sync_devices
     WHERE id IN (
       SELECT id FROM sync_devices
       WHERE user_id = $1 AND revoked_at < now() - interval '30 days'
       ORDER BY revoked_at
       LIMIT 20
     )`,
    [userId]
  );
  const deviceCount = await client.query<{ active_count: string; total_count: string }>(
    `SELECT
       count(*) FILTER (WHERE revoked_at IS NULL)::bigint AS active_count,
       count(*)::bigint AS total_count
     FROM sync_devices
     WHERE user_id = $1`,
    [userId]
  );
  if (
    Number(deviceCount.rows[0]?.active_count || 0) >= config.sync.maxDevicesPerUser
    || Number(deviceCount.rows[0]?.total_count || 0) >= config.sync.maxDevicesPerUser * 5
  ) {
    throw new SyncApiError(409, 'SYNC_DEVICE_LIMIT_EXCEEDED', '同步设备数量已达到上限');
  }
  await client.query(
    `INSERT INTO sync_devices (
       id, user_id, device_name, platform, app_version, device_kind,
       last_sync_cursor, last_cursor_at
     ) VALUES ($1, $2, $3, $4, $5, $6, $7, now())`,
    [deviceId, userId, deviceName, platform, appVersion, deviceKind, cursor]
  );
}

async function existingReceipts(
  client: PoolClient,
  userId: string,
  operationIds: string[]
): Promise<Map<string, ReceiptRow>> {
  if (operationIds.length === 0) return new Map();
  const result = await client.query<ReceiptRow>(
    `SELECT operation_id, accepted, revision, sequence_id,
            conflict_payload, conflict_deleted
     FROM sync_operation_receipts
     WHERE user_id = $1 AND operation_id = ANY($2::uuid[])`,
    [userId, operationIds]
  );
  return new Map(result.rows.map((row) => [row.operation_id, row]));
}

export async function applyOperation(
  client: PoolClient,
  userId: string,
  deviceId: string,
  operation: NormalizedOperation,
  conflictPolicy: string,
  quota: SyncQuotaUsage,
  restoring: boolean = false
) {
  const currentResult = await client.query<EntityRow>(
    `SELECT revision, payload, deleted_at IS NOT NULL AS deleted
     FROM sync_entities
     WHERE user_id = $1 AND entity_type = $2 AND entity_id = $3
     FOR UPDATE`,
    [userId, operation.entityType, operation.entityId]
  );
  const current = currentResult.rows[0];
  const currentRevision = current ? Number(current.revision) : 0;
  if (currentRevision !== operation.baseRevision && conflictPolicy !== 'local') {
    await client.query(
      `INSERT INTO sync_operation_receipts (
         user_id, operation_id, device_id, entity_type, entity_id,
         accepted, revision, conflict_payload, conflict_deleted
       ) VALUES ($1, $2, $3, $4, $5, FALSE, $6, $7::jsonb, $8)`,
      [
        userId,
        operation.opId,
        deviceId,
        operation.entityType,
        operation.entityId,
        currentRevision,
        current?.payload === null || current?.payload === undefined ?
          null : JSON.stringify(current.payload),
        current?.deleted === true
      ]
    );
    return {
      opId: operation.opId,
      accepted: false,
      revision: currentRevision,
      sequenceId: null,
      conflict: {
        payload: current?.payload || null,
        deleted: current?.deleted === true
      }
    };
  }

  const currentPayloadBytes = current?.payload === null || current?.payload === undefined
    ? 0
    : Buffer.byteLength(JSON.stringify(current.payload), 'utf8');
  const nextPayloadBytes = operation.payload === null
    ? 0
    : Buffer.byteLength(JSON.stringify(operation.payload), 'utf8');
  const nextQuota = calculateNextSyncQuota(
    quota,
    current !== undefined,
    currentPayloadBytes,
    nextPayloadBytes
  );
  const source = quota.sourceQuota;
  if (operation.entityType === 'book_source') {
    const existed = !!current && !current.deleted;
    const message = source ? sourceQuotaError(source, existed, currentPayloadBytes, nextPayloadBytes) : null;
    if (message) return { opId: operation.opId, accepted: false, revision: currentRevision,
      sequenceId: null, error: { code: 'SYNC_SOURCE_QUOTA_EXCEEDED', message } };
    if (quota.cloudRemaining !== undefined) {
      const sizes = await client.query(`SELECT COALESCE(octet_length($1::jsonb::text),0) AS before,
        COALESCE(octet_length($2::jsonb::text),0) AS after`,
        [existed ? JSON.stringify(current!.payload) : null, operation.payload === null ? null : JSON.stringify(operation.payload)]);
      const delta = Number(sizes.rows[0].after) - Number(sizes.rows[0].before);
      if (delta > 0 && delta > quota.cloudRemaining) return { opId: operation.opId, accepted: false,
        revision: currentRevision, sequenceId: null, error: { code: 'SYNC_SOURCE_QUOTA_EXCEEDED', message: '书源与云文件共用的云空间已满' } };
      quota.cloudRemaining -= delta;
      nextQuota.cloudRemaining = quota.cloudRemaining;
    }
    if (source) source.count += (nextPayloadBytes > 0 ? 1 : 0) - (existed ? 1 : 0);
  }
  // After a downgrade, reducing existing storage remains possible.
  ensureSyncQuota(nextQuota, quota);

  const revision = currentRevision + 1;
  const payloadJson = operation.payload === null ? null : JSON.stringify(operation.payload);
  // 正常同步里被接受的写入，说明这台设备已经拿到过云端当前版本，是用户自己的修改，不留历史。
  const historyReason: HistoryReason | null = !current || !HISTORY_ENTITY_TYPES.has(operation.entityType) ? null :
    restoring ? 'restore' : conflictPolicy === 'local' && currentRevision !== operation.baseRevision ?
      'local_first' : null;
  if (historyReason) {
    await recordEntityHistory(client, userId, deviceId, operation, payloadJson, historyReason);
  }
  const write = await client.query<{ sequence_id: string }>(
    `WITH entity_write AS (
       INSERT INTO sync_entities (
         user_id, entity_type, entity_id, revision, payload, deleted_at,
         updated_at, updated_by_device
       ) VALUES (
         $1, $2, $3, $4, $5::jsonb,
         CASE WHEN $6 = 'delete' THEN now() ELSE NULL END,
         now(), $7
       )
       ON CONFLICT (user_id, entity_type, entity_id) DO UPDATE SET
         revision = EXCLUDED.revision,
         payload = EXCLUDED.payload,
         deleted_at = EXCLUDED.deleted_at,
         updated_at = now(),
         updated_by_device = EXCLUDED.updated_by_device
       RETURNING revision
     ),
     change_write AS (
       INSERT INTO sync_changes (
         user_id, entity_type, entity_id
       )
       SELECT $1, $2, $3
       FROM entity_write
       WHERE TRUE
       ON CONFLICT (user_id, entity_type, entity_id) DO UPDATE SET
         sequence_id = EXCLUDED.sequence_id
       RETURNING sequence_id
     ),
     receipt_write AS (
       INSERT INTO sync_operation_receipts (
         user_id, operation_id, device_id, entity_type, entity_id,
         accepted, revision, sequence_id
       )
       SELECT $1, $8, $7, $2, $3, TRUE, $4, sequence_id
       FROM change_write
       RETURNING sequence_id
     )
     SELECT sequence_id FROM receipt_write`,
    [
      userId,
      operation.entityType,
      operation.entityId,
      revision,
      payloadJson,
      operation.operation,
      deviceId,
      operation.opId
    ]
  );
  const sequenceId = Number(write.rows[0]!.sequence_id);
  quota.entityCount = nextQuota.entityCount;
  quota.entityBytes = nextQuota.entityBytes;
  quota.changeCount = nextQuota.changeCount;
  quota.changeBytes = nextQuota.changeBytes;
  quota.dailyWrites = nextQuota.dailyWrites;
  return {
    opId: operation.opId,
    accepted: true,
    revision,
    sequenceId
  };
}

/** 替换前把云端当前那份存进历史；内容没变就不存。顺带清掉过期和超出条数的旧记录。 */
async function recordEntityHistory(
  client: PoolClient,
  userId: string,
  deviceId: string,
  operation: NormalizedOperation,
  nextPayloadJson: string | null,
  reason: HistoryReason
): Promise<void> {
  const inserted = await client.query(
    `INSERT INTO sync_entity_history (
       user_id, entity_type, entity_id, revision, payload,
       written_by_device, written_at, replaced_by_device, reason
     )
     SELECT user_id, entity_type, entity_id, revision, payload,
       updated_by_device, updated_at, $4, $5
     FROM sync_entities
     WHERE user_id = $1 AND entity_type = $2 AND entity_id = $3
       AND payload IS DISTINCT FROM $6::jsonb`,
    [userId, operation.entityType, operation.entityId, deviceId, reason, nextPayloadJson]
  );
  if (!inserted.rowCount) return;
  await client.query(
    `DELETE FROM sync_entity_history
     WHERE user_id = $1 AND (
       replaced_at < now() - make_interval(days => $4::int)
       OR (entity_type = $2 AND entity_id = $3 AND id NOT IN (
         SELECT id FROM sync_entity_history
         WHERE user_id = $1 AND entity_type = $2 AND entity_id = $3
         ORDER BY id DESC
         LIMIT $5::int
       ))
     )`,
    [userId, operation.entityType, operation.entityId, HISTORY_KEEP_DAYS, HISTORY_KEEP_PER_ENTITY]
  );
  // 每个账号的历史总量有上限，超出从最旧的删。单项最大 960KB，刚写入的那一份总能留下。
  await client.query(
    `DELETE FROM sync_entity_history
     WHERE id IN (
       SELECT id FROM (
         SELECT id, sum(COALESCE(octet_length(payload::text), 0))
           OVER (ORDER BY id DESC ROWS UNBOUNDED PRECEDING) AS kept_bytes
         FROM sync_entity_history
         WHERE user_id = $1
       ) ranked
       WHERE kept_bytes > $2::bigint
     )`,
    [userId, HISTORY_MAX_BYTES_PER_USER]
  );
}

export interface SyncHistoryItem {
  historyId: string;
  entityType: string;
  entityId: string;
  deleted: boolean;
}

export interface SyncHistoryGroup {
  groupId: string;
  replacedAt: number;
  deviceId: string;
  deviceName: string;
  reason: string;
  items: SyncHistoryItem[];
}

/** 设置历史列表：同一台设备、同一原因、两分钟内的替换合成一组；只回元数据，不回内容。 */
export async function listSyncHistory(
  userId: string,
  queryable: { query: PoolClient['query'] } = pool as unknown as { query: PoolClient['query'] }
): Promise<{ groups: SyncHistoryGroup[] }> {
  const result = await queryable.query<{
    id: string;
    entity_type: string;
    entity_id: string;
    deleted: boolean;
    reason: string;
    replaced_by_device: string;
    device_name: string | null;
    replaced_at_ms: string;
  }>(
    `SELECT history.id, history.entity_type, history.entity_id,
       history.payload IS NULL AS deleted, history.reason, history.replaced_by_device,
       device.device_name,
       (extract(epoch FROM history.replaced_at) * 1000)::bigint AS replaced_at_ms
     FROM sync_entity_history history
     LEFT JOIN sync_devices device ON device.id = history.replaced_by_device
     WHERE history.user_id = $1
       AND history.replaced_at >= now() - make_interval(days => $2::int)
     ORDER BY history.replaced_at DESC, history.id DESC
     LIMIT $3::int`,
    [userId, HISTORY_KEEP_DAYS, HISTORY_LIST_ROWS]
  );
  const groups: SyncHistoryGroup[] = [];
  let oldestInGroup = 0;
  for (const row of result.rows) {
    const at = Number(row.replaced_at_ms);
    let group = groups[groups.length - 1];
    if (!group || group.deviceId !== row.replaced_by_device || group.reason !== row.reason ||
      oldestInGroup - at > HISTORY_GROUP_WINDOW_MS) {
      if (groups.length >= HISTORY_LIST_GROUPS) break;
      group = {
        groupId: `h${row.id}`,
        replacedAt: at,
        deviceId: row.replaced_by_device,
        deviceName: row.device_name || '',
        reason: row.reason,
        items: []
      };
      groups.push(group);
    }
    oldestInGroup = at;
    // 一组里同一项被替换了两次时，留更早的那份：那才是被替换之前的设置。
    const item = { historyId: String(row.id), entityType: row.entity_type, entityId: row.entity_id,
      deleted: row.deleted === true };
    const index = group.items.findIndex(existing =>
      existing.entityType === item.entityType && existing.entityId === item.entityId);
    if (index >= 0) group.items[index] = item;
    else group.items.push(item);
  }
  return { groups };
}

export interface SyncHistoryRestoreBody {
  deviceId?: string;
  historyIds?: unknown[];
}

/**
 * 把选中的历史版本写回云端，作为新版本下发到所有设备。替换前的当前版本也会留进历史，恢复错了还能换回来。
 * 客户端随后照常同步拿到结果。
 */
export async function restoreSyncHistory(userId: string, body: SyncHistoryRestoreBody) {
  const deviceId = body?.deviceId?.trim() || '';
  if (!UUID_PATTERN.test(deviceId)) {
    throw new SyncApiError(400, 'INVALID_DEVICE_ID', '设备标识无效');
  }
  const ids = Array.isArray(body?.historyIds) ?
    [...new Set(body.historyIds.map(value => String(value)))] : [];
  if (ids.length === 0 || ids.length > HISTORY_RESTORE_MAX || ids.some(id => !/^[1-9]\d{0,17}$/.test(id))) {
    throw new SyncApiError(400, 'INVALID_SYNC_HISTORY', '请选择要恢复的设置');
  }
  return inTransaction(client => restoreSyncHistoryIn(client, userId, deviceId, ids));
}

export async function restoreSyncHistoryIn(
  client: PoolClient,
  userId: string,
  deviceId: string,
  ids: string[]
): Promise<{ restored: number }> {
  await client.query(
    'SELECT pg_advisory_xact_lock(hashtextextended($1, 0))',
    [`sync-user:${userId}`]
  );
  const device = await client.query(
    `SELECT 1 FROM sync_devices WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL`,
    [deviceId, userId]
  );
  if (device.rows.length === 0) {
    throw new SyncApiError(403, 'SYNC_DEVICE_NOT_READY', '请先在本机完成一次同步，再恢复设置');
  }
  const rows = await client.query<{ id: string; entity_type: string; entity_id: string; payload: unknown | null }>(
    `SELECT id, entity_type, entity_id, payload
     FROM sync_entity_history
     WHERE user_id = $1 AND id = ANY($2::bigint[])
     ORDER BY id`,
    [userId, ids]
  );
  if (rows.rows.length !== ids.length) {
    throw new SyncApiError(404, 'SYNC_HISTORY_NOT_FOUND', '这条设置历史已过期，请刷新后重试');
  }
  const quota = await loadSyncQuotaUsage(client, userId);
  let restored = 0;
  for (const row of rows.rows) {
    const payloadJson = row.payload === null ? null : JSON.stringify(row.payload);
    const current = await client.query<{ revision: string; deleted: boolean; same: boolean }>(
      `SELECT revision, deleted_at IS NOT NULL AS deleted, payload IS NOT DISTINCT FROM $4::jsonb AS same
       FROM sync_entities
       WHERE user_id = $1 AND entity_type = $2 AND entity_id = $3`,
      [userId, row.entity_type, row.entity_id, payloadJson]
    );
    const entity = current.rows[0];
    if (entity?.same === true || (row.payload === null && !entity)) continue;
    const ack = await applyOperation(client, userId, deviceId, {
      opId: randomUUID(),
      entityType: row.entity_type,
      entityId: row.entity_id,
      operation: row.payload === null ? 'delete' : 'upsert',
      baseRevision: entity ? Number(entity.revision) : 0,
      payload: row.payload,
      payloadBytes: payloadJson === null ? 0 : Buffer.byteLength(payloadJson, 'utf8')
    }, 'local', quota, true);
    if (ack.accepted) restored++;
  }
  await persistSyncQuotaUsage(client, userId, quota);
  return { restored };
}

async function loadSyncQuotaUsage(client: PoolClient, userId: string): Promise<SyncQuotaUsage> {
  await client.query(
    `INSERT INTO sync_user_usage (user_id)
     VALUES ($1)
     ON CONFLICT (user_id) DO NOTHING`,
    [userId]
  );
  await client.query(
    `UPDATE sync_user_usage
     SET daily_write_date = CURRENT_DATE,
         daily_writes = CASE WHEN daily_write_date <> CURRENT_DATE THEN 0 ELSE daily_writes END,
         initial_sync_started_at = COALESCE(initial_sync_started_at, now()),
         updated_at = now()
     WHERE user_id = $1 AND (
       daily_write_date <> CURRENT_DATE OR initial_sync_started_at IS NULL
     )`,
    [userId]
  );
  const result = await client.query<{
    entity_count: string;
    entity_bytes: string;
    change_count: string;
    change_bytes: string;
    daily_writes: string;
    initial_sync_started_at_ms: string | null;
  }>(
    `SELECT entity_count, entity_bytes, change_count, change_bytes, daily_writes,
            CASE WHEN initial_sync_started_at IS NULL THEN NULL
              ELSE (extract(epoch FROM initial_sync_started_at) * 1000)::bigint
            END AS initial_sync_started_at_ms
     FROM sync_user_usage
     WHERE user_id = $1
     FOR UPDATE`,
    [userId]
  );
  const row = result.rows[0]!;
  const initialSyncStartedAt = Number(row.initial_sync_started_at_ms || 0);
  return {
    entityCount: Number(row.entity_count),
    entityBytes: Number(row.entity_bytes),
    changeCount: Number(row.change_count),
    changeBytes: Number(row.change_bytes),
    dailyWrites: Number(row.daily_writes),
    initialSyncActive: initialSyncStartedAt > 0 &&
      Date.now() - initialSyncStartedAt <= config.sync.initialSyncWindowMs
  };
}

async function persistSyncQuotaUsage(
  client: PoolClient,
  userId: string,
  usage: SyncQuotaUsage
): Promise<void> {
  await client.query(
    `UPDATE sync_user_usage
     SET entity_count = $2, entity_bytes = $3,
         change_count = $4, change_bytes = $5,
         daily_write_date = CURRENT_DATE, daily_writes = $6,
         updated_at = now()
     WHERE user_id = $1`,
    [
      userId,
      usage.entityCount,
      usage.entityBytes,
      usage.changeCount,
      usage.changeBytes,
      usage.dailyWrites
    ]
  );
}

export function ensureSyncQuota(usage: SyncQuotaUsage, previous?: SyncQuotaUsage): void {
  const dailyWriteLimit = usage.initialSyncActive === true ?
    config.sync.initialMaxDailyWritesPerUser : config.sync.maxDailyWritesPerUser;
  if (usage.dailyWrites > dailyWriteLimit) {
    const message = usage.initialSyncActive === true ?
      '首次同步写入次数已达到上限' : '今日同步写入次数已达到上限';
    throw new SyncApiError(429, 'SYNC_DAILY_WRITE_LIMITED', message);
  }
  if (
    usage.entityCount > config.sync.maxEntitiesPerUser
    || (usage.entityBytes > (usage.entityByteLimit ?? config.sync.maxEntityBytesPerUser)
      && (!previous || usage.entityBytes > previous.entityBytes))
    || usage.changeCount > config.sync.maxChangesPerUser
    || usage.changeBytes > config.sync.maxChangeBytesPerUser
  ) {
    throw new SyncApiError(409, 'SYNC_STORAGE_QUOTA_EXCEEDED', '云同步存储空间已达到上限');
  }
}

export function calculateNextSyncQuota(
  current: SyncQuotaUsage,
  entityExists: boolean,
  currentPayloadBytes: number,
  nextPayloadBytes: number
): SyncQuotaUsage {
  return {
    entityCount: current.entityCount + (entityExists ? 0 : 1),
    entityBytes: current.entityBytes - currentPayloadBytes + nextPayloadBytes,
    changeCount: current.changeCount + (entityExists ? 0 : 1),
    changeBytes: 0,
    dailyWrites: current.dailyWrites + 1,
    initialSyncActive: current.initialSyncActive,
    ...(current.sourceQuota ? { sourceQuota: current.sourceQuota } : {}),
    ...(current.entityByteLimit ? { entityByteLimit: current.entityByteLimit } : {}),
    ...(current.cloudRemaining !== undefined ? { cloudRemaining: current.cloudRemaining } : {})
  };
}

function receiptAck(receipt: ReceiptRow) {
  return {
    opId: receipt.operation_id,
    accepted: receipt.accepted,
    revision: Number(receipt.revision),
    sequenceId: receipt.sequence_id ? Number(receipt.sequence_id) : null,
    conflict: receipt.accepted ? undefined : {
      payload: receipt.conflict_payload,
      deleted: receipt.conflict_deleted
    }
  };
}

function normalizeLabel(value: string | undefined, maxLength: number): string {
  return (value || '').trim().replace(/[\u0000-\u001f\u007f]/g, '').slice(0, maxLength);
}

function normalizeDeviceKind(value: string | undefined): string {
  const normalized = (value || '').trim().toLowerCase();
  return DEVICE_KINDS.has(normalized) ? normalized : 'unknown';
}
