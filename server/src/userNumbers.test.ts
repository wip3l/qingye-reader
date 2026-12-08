import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readdir, readFile } from 'node:fs/promises';
import test from 'node:test';
import { PGlite } from '@electric-sql/pglite';

const migrations = new URL('../migrations/', import.meta.url);
const sql = async (file: string) => (await readFile(new URL(file, migrations), 'utf8')).replace(/^VACUUM[^;]*;/gm, '');

// 与 index.ts 华为登录同一种写法：老用户走 ON CONFLICT 分支，不应取号。
const huaweiLogin = (db: Pick<PGlite, 'query'>, openId: string) => db.query<{ id: string }>(
  `INSERT INTO app_users (huawei_open_id, display_name, avatar_url) VALUES ($1, '华为用户', '')
   ON CONFLICT (huawei_open_id) DO UPDATE SET updated_at = now() RETURNING id`, [openId]);

const numbers = async (db: PGlite) => (await db.query<{ huawei_open_id: string; user_no: string | null }>(
  'SELECT huawei_open_id, user_no FROM app_users ORDER BY user_no NULLS LAST, huawei_open_id')).rows
  .map(row => `${row.huawei_open_id}:${row.user_no === null ? 'null' : Number(row.user_no)}`);

test('user numbers: backfill by registration time, gap-free for new accounts, never reused (embedded PostgreSQL)', async t => {
  const db = new PGlite();
  t.after(() => db.close());
  const files = (await readdir(migrations)).filter(file => file.endsWith('.sql')).sort();
  for (const file of files.filter(file => file < '039')) await db.exec(await sql(file));

  // 插入顺序与注册时间不同；c、d 注册时间相同，按账号 id 排。
  const tieFirst = '00000000-0000-4000-8000-000000000001';
  const tieSecond = '00000000-0000-4000-8000-000000000002';
  const seed: Array<[string, string, string]> = [
    [randomUUID(), 'b', '2025-03-01T08:00:00Z'],
    [randomUUID(), 'a', '2025-01-15T08:00:00Z'],
    [tieSecond, 'd', '2025-05-05T00:00:00Z'],
    [tieFirst, 'c', '2025-05-05T00:00:00Z'],
    [randomUUID(), 'e', '2026-11-30T23:59:59Z']
  ];
  for (const [id, openId, createdAt] of seed) {
    await db.query('INSERT INTO app_users (id, huawei_open_id, created_at, updated_at) VALUES ($1, $2, $3, $3)',
      [id, openId, createdAt]);
  }
  const updatedBefore = (await db.query<{ updated_at: Date }>('SELECT updated_at FROM app_users ORDER BY huawei_open_id')).rows;

  await db.exec(await sql('039_user_numbers.sql'));
  assert.deepEqual(await numbers(db), ['a:0', 'b:1', 'c:2', 'd:3', 'e:4']);
  // 回填不动 updated_at（头像地址的版本号用它）。
  assert.deepEqual((await db.query<{ updated_at: Date }>('SELECT updated_at FROM app_users ORDER BY huawei_open_id')).rows,
    updatedBefore);

  // 重复执行不改已有编号，计数也不倒退。
  await db.exec(await sql('039_user_numbers.sql'));
  assert.deepEqual(await numbers(db), ['a:0', 'b:1', 'c:2', 'd:3', 'e:4']);

  // 老用户再登录走冲突分支，不取号；新用户接着 5。
  await huaweiLogin(db, 'a');
  await huaweiLogin(db, 'e');
  await huaweiLogin(db, 'f');
  assert.deepEqual((await numbers(db)).slice(-2), ['e:4', 'f:5']);

  // 注册事务回滚，号码一起退回，下一位仍是 6。
  await assert.rejects(db.transaction(async tx => {
    await huaweiLogin(tx, 'rolled-back');
    throw new Error('registration failed later in the transaction');
  }));
  await huaweiLogin(db, 'g');
  assert.deepEqual((await numbers(db)).slice(-1), ['g:6']);

  // 用户名注册（没有华为账号）同样取号。
  await db.query(`INSERT INTO app_users (display_name, username, username_key, password_hash)
    VALUES ('书友', 'reader01', 'reader01', 'x')`);
  assert.equal(Number((await db.query<{ user_no: string }>(
    "SELECT user_no FROM app_users WHERE username_key = 'reader01'")).rows[0]!.user_no), 7);

  // 注销匿名化只改资料，不动编号；号码不会再发给别人。
  await db.query("UPDATE app_users SET display_name = '已注销用户', huawei_open_id = NULL WHERE huawei_open_id = 'g'");
  await huaweiLogin(db, 'g');
  const reissued = await db.query<{ user_no: string }>("SELECT user_no FROM app_users WHERE huawei_open_id = 'g'");
  assert.equal(Number(reissued.rows[0]!.user_no), 8);
  assert.equal(Number((await db.query<{ count: string }>('SELECT count(DISTINCT user_no) AS count FROM app_users')).rows[0]!.count),
    Number((await db.query<{ count: string }>('SELECT count(*) AS count FROM app_users')).rows[0]!.count));
  assert.equal(Number((await db.query<{ count: string }>('SELECT count(*) AS count FROM app_users WHERE user_no IS NULL')).rows[0]!.count), 0);
});

test('user numbers: a fresh database numbers its first account 0', async t => {
  const db = new PGlite();
  t.after(() => db.close());
  const files = (await readdir(migrations)).filter(file => file.endsWith('.sql')).sort();
  for (const file of files) await db.exec(await sql(file));
  await huaweiLogin(db, 'first');
  await huaweiLogin(db, 'second');
  assert.deepEqual(await numbers(db), ['first:0', 'second:1']);
});
