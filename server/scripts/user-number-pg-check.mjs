// Run via stdin as the PostgreSQL OS user, cwd = a preflight copy of the runtime (or the deployed application root)
// with migrations/ holding the complete set. Uses only the /tmp PostgreSQL socket and a newly created, empty
// disposable database; the production database is never connected.
// USER_NUMBER_PG_HOST / _PORT / _PASSWORD only for running the check elsewhere.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';

const root = process.cwd();
const require = createRequire(resolve(root, 'package.json'));
const pg = require('pg');
const database = 'qingye_user_number_test_' + randomUUID().replaceAll('-', '');
const role = 'qingye_user_number_role_' + randomUUID().replaceAll('-', '').slice(0, 12);
const connection = { host: process.env.USER_NUMBER_PG_HOST || '/tmp',
  port: Number(process.env.USER_NUMBER_PG_PORT || 5432), user: 'postgres',
  password: process.env.USER_NUMBER_PG_PASSWORD || undefined, connectionTimeoutMillis: 10000,
  statement_timeout: 30000, lock_timeout: 15000, idle_in_transaction_session_timeout: 30000 };
const admin = new pg.Client({ ...connection, database: 'postgres' });
const CONTENDERS = 8;
let pool, created = false, roleCreated = false, step = 'connect local PostgreSQL', passed = 0;
// pool.end() resolves before its connections have actually closed, and DROP DATABASE ... WITH (FORCE) then cuts the
// stragglers; their errors during teardown are expected and must not fail a run whose checks all passed.
let closing = false;
function pass(label) { passed++; console.log('PASS', label); }
async function run(file) {
  const sql = (await readFile(resolve(root, 'migrations', file), 'utf8')).replace(/^VACUUM[^;]*;/gm, '');
  const c = await pool.connect();
  try { await c.query(sql); } finally { c.release(); }
}
// Same statement shape as the Huawei login in index.js: existing accounts take the ON CONFLICT branch.
const login = (db, openId) => db.query(`INSERT INTO app_users (huawei_open_id, display_name, avatar_url)
  VALUES ($1, '华为用户', '') ON CONFLICT (huawei_open_id) DO UPDATE SET updated_at = now() RETURNING id`, [openId]);
const consistent = async () => (await pool.query(`SELECT
    (SELECT count(*) FROM app_users WHERE user_no IS NULL)::int AS missing,
    (SELECT count(*) FROM app_users)::int AS total,
    (SELECT count(DISTINCT user_no) FROM app_users)::int AS distinct_numbers,
    (SELECT COALESCE(min(user_no), 0) FROM app_users)::int AS first,
    (SELECT COALESCE(max(user_no), -1) FROM app_users)::int AS last,
    (SELECT next_no FROM app_user_no_counter)::int AS next`)).rows[0];
const assertGapFree = async label => {
  const c = await consistent();
  assert.deepEqual(c, { missing: 0, total: c.total, distinct_numbers: c.total, first: 0, last: c.total - 1, next: c.total }, label);
  return c.total;
};

try {
  await admin.connect();
  step = 'create disposable database';
  assert.match(database, /^qingye_user_number_test_[a-f0-9]{32}$/);
  await admin.query(`CREATE DATABASE "${database}" TEMPLATE template0`);
  created = true;
  console.log('Temporary database:', database);
  pool = new pg.Pool({ ...connection, database, max: CONTENDERS * 2 + 4 });
  pool.on('error', error => {
    if (closing) return;
    console.error('FAIL idle test connection', error.message);
    process.exitCode = 1;
  });

  step = 'migrations before 039 and existing accounts';
  const files = (await readdir(resolve(root, 'migrations'))).filter(n => /^\d{3}_.+\.sql$/.test(n)).sort();
  assert(files.includes('039_user_numbers.sql'), 'test migrations include 039');
  for (const file of files.filter(n => n < '039')) await run(file);
  // Inserted out of order; c and d registered at the same instant and are ordered by account id.
  const seed = [['b', '2025-03-01T08:00:00Z', randomUUID()], ['a', '2025-01-15T08:00:00Z', randomUUID()],
    ['d', '2025-05-05T00:00:00Z', '00000000-0000-4000-8000-000000000002'],
    ['c', '2025-05-05T00:00:00Z', '00000000-0000-4000-8000-000000000001'], ['e', '2026-11-30T23:59:59Z', randomUUID()]];
  for (const [openId, at, id] of seed) {
    await pool.query('INSERT INTO app_users (id, huawei_open_id, created_at, updated_at) VALUES ($1, $2, $3, $3)', [id, openId, at]);
  }

  step = 'backfill';
  for (const file of files.filter(n => n >= '039')) await run(file);
  await run('039_user_numbers.sql');
  const order = (await pool.query('SELECT huawei_open_id FROM app_users ORDER BY user_no')).rows.map(r => r.huawei_open_id);
  assert.deepEqual(order, ['a', 'b', 'c', 'd', 'e']);
  await assertGapFree('after backfill');
  pass('existing accounts are numbered 0-4 by registration time (ties by id) and 039 reruns without renumbering');

  step = 'service role';
  await admin.query(`CREATE ROLE "${role}" NOLOGIN`);
  roleCreated = true;
  await pool.query(`ALTER TABLE point_wallets OWNER TO "${role}"; ALTER TABLE app_users OWNER TO "${role}"`);
  await run('039_user_numbers.sql');
  // The service role has no rights on the counter; the trigger function runs as the migration owner.
  assert.equal((await pool.query(`SELECT has_table_privilege($1, 'public.app_user_no_counter', 'UPDATE') AS ok`,
    [role])).rows[0].ok, false);
  const asService = await pool.connect();
  try {
    await asService.query(`SET ROLE "${role}"`);
    await login(asService, 'service-role-user');
    await asService.query('RESET ROLE');
  } finally { asService.release(); }
  assert.equal(Number((await pool.query("SELECT user_no FROM app_users WHERE huawei_open_id='service-role-user'")).rows[0].user_no), 5);
  await pool.query('ALTER TABLE point_wallets OWNER TO postgres; ALTER TABLE app_users OWNER TO postgres');
  pass('a registration as the service role gets the next number without any grant on the counter');

  step = 'logins and rollback';
  await login(pool, 'a');
  await login(pool, 'service-role-user');
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await login(client, 'rolled-back');
    await client.query('ROLLBACK');
  } finally { client.release(); }
  await login(pool, 'f');
  assert.equal(Number((await pool.query("SELECT user_no FROM app_users WHERE huawei_open_id='f'")).rows[0].user_no), 6);
  await assertGapFree('after logins');
  pass('logins of existing accounts and a rolled-back registration take no number');

  step = 'concurrent registrations';
  const before = await assertGapFree('before race');
  const fresh = Array.from({ length: CONTENDERS }, (_, i) => `race-new-${i}`);
  await Promise.all([...fresh.map(id => login(pool, id)), ...['a', 'b', 'c', 'd', 'e', 'f', 'a', 'b'].map(id => login(pool, id)),
    login(pool, fresh[0]), login(pool, fresh[1])]);
  assert.equal(await assertGapFree('after race'), before + CONTENDERS);
  pass(`${CONTENDERS} concurrent new accounts mixed with existing-account logins get ${CONTENDERS} consecutive numbers`);

  step = 'account snapshot query from index.js';
  const index = await readFile(resolve(root, 'index.js'), 'utf8');
  const match = index.match(/`SELECT\s+u\.id,\s+u\.display_name,[\s\S]*?WHERE u\.id = \$1`/);
  assert(match, 'snapshot query found in index.js');
  const userId = (await pool.query("SELECT id FROM app_users WHERE huawei_open_id='c'")).rows[0].id;
  await pool.query('INSERT INTO point_wallets(user_id, balance, paid_balance, promo_balance) VALUES ($1, 0, 0, 0)', [userId]);
  const row = (await pool.query(match[0].slice(1, -1), [userId])).rows[0];
  assert.equal(Number(row.user_no), 2);
  assert.equal(Number(row.created_at_ms), Date.parse('2025-05-05T00:00:00Z'));
  pass('the account snapshot query in index.js returns user_no and created_at_ms');
  console.log(`PASS: ${passed} user number checks against real PostgreSQL`);
} catch (error) {
  console.error('FAIL', step, error);
  process.exitCode = 1;
} finally {
  closing = true;
  await pool?.end().catch(() => {});
  if (created) await admin.query(`DROP DATABASE IF EXISTS "${database}" WITH (FORCE)`).catch(e => {
    console.error('Could not drop', database, e.message); process.exitCode = 1; });
  if (roleCreated) await admin.query(`DROP ROLE IF EXISTS "${role}"`).catch(e => {
    console.error('Could not drop role', role, e.message); process.exitCode = 1; });
  await admin.end().catch(() => {});
}
process.exit(process.exitCode ?? 0);
