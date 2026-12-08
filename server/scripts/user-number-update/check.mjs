// Preflight on a candidate copy of the runtime (argv[2]): no database, no network, no service environment.
// index.js starts the server when imported, so it is only syntax-checked by update.sh and inspected here.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(process.argv[2] || process.cwd());
const index = readFileSync(resolve(root, 'index.js'), 'utf8');
assert(index.includes('u.user_no,'), 'index.js reads user_no in the account snapshot');
assert(index.includes('AS created_at_ms'), 'index.js reads created_at in the account snapshot');
assert(/userNo: row\.user_no === null \? null : Number\(row\.user_no\)/.test(index), 'index.js returns userNo');
assert(/registeredAt: Number\(row\.created_at_ms\)/.test(index), 'index.js returns registeredAt');
// Everything the Huawei membership package wired is still there.
assert(/registerHuaweiMembershipRoutes\(app,/.test(index), 'index.js mounts the Huawei membership routes');
assert(index.includes('reconcileHuaweiMemberships(huaweiMembershipDeps)'), 'index.js schedules reconciliation');
const migration = readFileSync(resolve(root, 'migrations', '039_user_numbers.sql'), 'utf8');
assert(/LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp/.test(migration), '039 numbers accounts as the migration owner');
console.log('PASS: candidate index.js returns userNo and registeredAt and keeps the Huawei membership wiring');
