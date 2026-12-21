// Run via stdin as the PostgreSQL OS user, cwd = a preflight copy of the runtime (or the deployed application root)
// with migrations/ holding the complete set. Uses only the /tmp PostgreSQL socket and a newly created, empty
// disposable database; the production database is never connected.
// SUPER_THEME_PG_HOST / _PORT / _PASSWORD only for running the check elsewhere.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.cwd();
const require = createRequire(resolve(root, 'package.json'));
const pg = require('pg');
const { claimSuperTheme, SUPER_THEME_PERMANENT_EXPIRES_AT: permanent } =
  await import(pathToFileURL(resolve(root, 'superThemeService.js')).href);
const database = 'qingye_super_theme_test_' + randomUUID().replaceAll('-', '');
const connection = { host: process.env.SUPER_THEME_PG_HOST || '/tmp',
  port: Number(process.env.SUPER_THEME_PG_PORT || 5432), user: 'postgres',
  password: process.env.SUPER_THEME_PG_PASSWORD || undefined, connectionTimeoutMillis: 10000,
  statement_timeout: 30000, lock_timeout: 15000, idle_in_transaction_session_timeout: 30000 };
const admin = new pg.Client({ ...connection, database: 'postgres' });
const now = Date.now();
const year = 365 * 24 * 60 * 60 * 1000;
let pool, created = false, step = 'connect local PostgreSQL', passed = 0;
let closing = false;
function pass(label) { passed++; console.log('PASS', label); }
const migration = name => readFile(resolve(root, 'migrations', name), 'utf8')
  .then(sql => sql.replace(/^VACUUM[^;]*;/gm, ''));
async function user(sku) {
  const id = randomUUID(), period = randomUUID();
  await pool.query('INSERT INTO app_users(id,huawei_open_id) VALUES($1,$2)', [id, id]);
  await pool.query('INSERT INTO point_wallets(user_id,balance,paid_balance) VALUES($1,0,0)', [id]);
  if (sku) {
    await pool.query(`INSERT INTO membership_periods(id,user_id,sku,anchor_at,paid_months,expires_at)
      VALUES($1,$2,$3,$4,0,NULL)`, [period, id, sku, new Date(now - 86400000)]);
    await pool.query('INSERT INTO membership_accounts(user_id,period_id,revision) VALUES($1,$2,1)', [id, period]);
  }
  return id;
}
async function claim(userId, themeId, requestId = randomUUID(), at = now) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await claimSuperTheme(client, userId, themeId, requestId, at);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally { client.release(); }
}
const grant = async (userId, themeId) => (await pool.query(
  'SELECT expires_at FROM theme_entitlements WHERE user_id=$1 AND theme_id=$2', [userId, themeId])).rows[0]?.expires_at.getTime();
const dated = async (userId, themeId, at) => pool.query(
  'INSERT INTO theme_entitlements(user_id,theme_id,expires_at) VALUES($1,$2,$3)', [userId, themeId, new Date(at)]);

try {
  await admin.connect();
  step = 'create disposable database';
  assert.match(database, /^qingye_super_theme_test_[a-f0-9]{32}$/);
  await admin.query(`CREATE DATABASE "${database}" TEMPLATE template0`);
  created = true;
  console.log('Temporary database:', database);
  pool = new pg.Pool({ ...connection, database, max: 6 });
  pool.on('error', error => {
    if (closing) return;
    console.error('FAIL idle test connection', error.message);
    process.exitCode = 1;
  });
  step = 'apply the complete migration set';
  for (const file of (await readdir(resolve(root, 'migrations'))).filter(name => /^\d{3}_.+\.sql$/.test(name)).sort()) {
    await pool.query(await migration(file));
  }
  pass('all migrations through 041 apply to an empty database');

  step = 'existing grants';
  const owner = await user('SUPER_LIFETIME'), lapsed = await user('SUPER_LIFETIME'), buyer = await user(null);
  await dated(owner, 'obsidian-archive', now + year);
  await dated(lapsed, 'celestial-vault', now - 1000);
  await dated(buyer, 'classic-blue', now + year);
  const sql041 = await migration('041_super_theme_permanent.sql');
  await pool.query(sql041);
  assert.equal(await grant(owner, 'obsidian-archive'), permanent);
  assert.equal(await grant(lapsed, 'celestial-vault'), permanent);
  assert.equal(await grant(buyer, 'classic-blue'), now + year);
  const before = (await pool.query('SELECT * FROM theme_entitlements ORDER BY user_id, theme_id')).rows;
  await pool.query(sql041);
  assert.deepEqual((await pool.query('SELECT * FROM theme_entitlements ORDER BY user_id, theme_id')).rows, before);
  pass('041 makes one-year and lapsed exclusive grants long-term, leaves point purchases alone, and reruns as a no-op');

  step = 'claims with the new module';
  const fresh = await user('SUPER_LIFETIME');
  assert.deepEqual(await claim(fresh, 'celestial-vault'), { themeId: 'celestial-vault', expiresAt: permanent, duplicate: false });
  assert.equal(await grant(fresh, 'celestial-vault'), permanent);
  assert.equal((await claim(fresh, 'celestial-vault', randomUUID(), now + 20 * year)).duplicate, true);
  assert.equal((await claim(owner, 'obsidian-archive')).duplicate, true);
  const upgraded = await user('SUPER_LIFETIME');
  await dated(upgraded, 'obsidian-archive', now + year);
  assert.equal((await claim(upgraded, 'obsidian-archive')).expiresAt, permanent);
  assert.equal(await grant(upgraded, 'obsidian-archive'), permanent);
  for (const sku of [null, 'LIFETIME']) {
    await assert.rejects(claim(await user(sku), 'obsidian-archive'), { code: 'SUPER_THEME_REQUIRED' });
  }
  pass('claims are long-term, later claims are no-ops, a dated grant is upgraded, non-super accounts are refused');

  step = 'account snapshot query';
  // Same expression as the account snapshot in index.js.
  const row = (await pool.query(`SELECT theme_id, (extract(epoch FROM expires_at) * 1000)::bigint AS expires_at_ms
    FROM theme_entitlements WHERE user_id = $1 ORDER BY theme_id`, [fresh])).rows[0];
  assert.equal(Number(row.expires_at_ms), permanent);
  pass('the account snapshot returns the long-term date as milliseconds');
  console.log(`PASS: ${passed} exclusive theme checks against real PostgreSQL`);
} catch (error) {
  console.error('FAIL', step, error);
  process.exitCode = 1;
} finally {
  closing = true;
  await pool?.end().catch(() => {});
  if (created) await admin.query(`DROP DATABASE IF EXISTS "${database}" WITH (FORCE)`).catch(e => {
    console.error('Could not drop', database, e.message); process.exitCode = 1; });
  await admin.end().catch(() => {});
}
process.exit(process.exitCode ?? 0);
