// Preflight in a candidate copy of the runtime (cwd), with the service environment loaded.
// Loads the patched sync module and checks that per-device reader layouts are accepted while unknown types are still refused.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const sync = await import(pathToFileURL(resolve(process.cwd(), 'sync.js')).href);
const operation = entityType => ({
  opId: '123e4567-e89b-42d3-a456-426614174000',
  entityType,
  entityId: 'device_preflight',
  operation: 'upsert',
  baseRevision: 0,
  payload: { v: 1, deviceName: '预检设备', deviceKind: 'tablet', updatedAt: 1, layout: { fontSize: 20 }, themes: [] }
});
assert.equal(sync.normalizeOperation(operation('reader_layout')).entityType, 'reader_layout');
assert.equal(sync.HISTORY_ENTITY_TYPES.has('reader_layout'), false);
assert.equal(sync.normalizeOperation(operation('read_work_merge')).entityType, 'read_work_merge');
assert.equal(sync.normalizeOperation(operation('book_mark')).entityType, 'book_mark');
assert.equal(sync.normalizeOperation(operation('book_annotation')).entityType, 'book_annotation');
assert.equal(sync.normalizeOperation(operation('bookmark')).entityType, 'bookmark');
assert.throws(() => sync.normalizeOperation(operation('not_a_type')), error => error?.code === 'INVALID_ENTITY_TYPE');
console.log('PASS: candidate module loads; reader_layout accepted, unknown types still refused');
process.exit(0);
