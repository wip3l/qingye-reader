// Runs the candidate cloudFileService.js in memory: ornament metadata rules, prepare and list, and that
// books, themes and the lifetime-super-member gate still behave as before (no network/database).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import vm from 'node:vm';

const runtime = resolve(process.argv[2] || '.');
const inserted = [];
const created = new Date('2026-12-12T08:00:00Z');
const db = { query: async (sql, params) => {
  if (sql.includes('pg_advisory_xact_lock')) return { rows: [] };
  if (sql.startsWith('SELECT * FROM cloud_files WHERE user_id=$1 AND request_id=$2')) return { rows: [] };
  if (sql.includes("state='UPLOADING'") && sql.startsWith('SELECT count(*)')) return { rows: [{ count: '0' }] };
  if (sql.includes('AS bytes')) return { rows: [{ bytes: '0' }] };
  if (sql.startsWith('INSERT INTO cloud_files')) { inserted.push(params); return { rows: [], rowCount: 1 }; }
  if (sql.startsWith('SELECT * FROM cloud_files WHERE user_id=$1') && sql.includes('ORDER BY id')) {
    return { rows: inserted.map(row => ({ id: row[0], user_id: row[1], kind: row[3], name: row[4], bytes: String(row[5]),
      state: 'UPLOADING', manifest_hash: null, meta: row[7] ? JSON.parse(row[7]) : null, created_at: created })) };
  }
  throw new Error(`Unexpected database operation: ${sql}`);
} };
class MembershipError extends Error {
  constructor(status, code, message) { super(message); this.status = status; this.code = code; }
}
let ids = 0;
let sku = 'SUPER_LIFETIME';
const context = vm.createContext({
  MembershipError, Buffer, console,
  membershipSnapshot: async () => ({ active: true, state: { sku } }),
  cloudQuotaBytes: async () => 1024 ** 3,
  membershipCalendarCycle: () => ({ index: 0, endsAt: 0 }),
  createHash: () => { throw new Error('No hashing expected'); },
  randomUUID: () => `00000000-0000-4000-8000-00000000000${ids++}`
});
const source = readFileSync(resolve(runtime, 'cloudFileService.js'), 'utf8')
  .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
vm.runInContext(source, context, { filename: 'cloudFileService.js' });
const normalize = vm.runInContext('normalizeMeta', context);
const meta = { ornamentId: 'um2x9k0a7', contentHash: 'c'.repeat(64), modifiedAt: '1797064200000' };
assert.deepEqual({ ...normalize(meta) }, meta);
for (const bad of [{ ornamentId: 'x1abc' }, { ornamentId: 'u../a' }, { ornamentId: 'uABC' }, { ornamentId: 'u1' },
  { modifiedAt: 'soon' }, { modifiedAt: '1'.repeat(16) }]) {
  assert.throws(() => normalize(bad), { code: 'CLOUD_INVALID_FILE' });
}
assert.equal(normalize({ packageId: 'custom-0a1b2c' }).packageId, 'custom-0a1b2c'); // Earlier rules unchanged.
assert.throws(() => normalize({ packageId: '../x' }), { code: 'CLOUD_INVALID_FILE' });
assert.throws(() => normalize({ secret: 'no' }), { code: 'CLOUD_INVALID_FILE' });
const Service = vm.runInContext('CloudFileService', context);
const service = new Service(async work => work(db), {});
const base = { name: 'ornament-um2x9k0a7.zip', kind: 'ORNAMENT', bytes: 3 };
await assert.rejects(service.prepare('owner', { ...base, requestId: 'request-1' }), { code: 'CLOUD_INVALID_FILE' });
await assert.rejects(service.prepare('owner', { ...base, requestId: 'request-2', meta: { contentHash: 'c'.repeat(64) } }),
  { code: 'CLOUD_INVALID_FILE' });
sku = 'ANNUAL';
await assert.rejects(service.prepare('owner', { ...base, requestId: 'request-3', meta }), { code: 'CLOUD_SUPER_REQUIRED' });
sku = 'SUPER_LIFETIME';
assert.equal(inserted.length, 0);
const ornament = await service.prepare('owner', { ...base, requestId: 'request-4', meta });
assert.equal(ornament.state, 'UPLOADING');
assert.equal(inserted[0][3], 'ORNAMENT');
const theme = await service.prepare('owner', { requestId: 'request-5', name: 'theme.zip', kind: 'THEME', bytes: 3,
  meta: { packageId: 'custom-0a1b2c' } });
assert.equal(theme.state, 'UPLOADING');
const book = await service.prepare('owner', { requestId: 'request-6', name: 'a.txt', kind: 'BOOK', bytes: 3 });
assert.equal(book.state, 'UPLOADING');
const listed = await service.list('owner');
assert.equal(listed.files[0].kind, 'ORNAMENT');
assert.equal(listed.files[0].meta.ornamentId, 'um2x9k0a7');
assert.equal(listed.files[0].meta.modifiedAt, '1797064200000');
console.log('PASS: ornament metadata, prepare rules, super-member gate, theme and book uploads (no network/database access)');
