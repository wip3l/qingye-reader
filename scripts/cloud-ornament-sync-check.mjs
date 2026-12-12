#!/usr/bin/env node
// 书柜摆件云同步的对账规则：新增、修改、删除、两边都改、删除标记、重复副本、超过 12 件。
// Usage: node --experimental-strip-types scripts/cloud-ornament-sync-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { planOrnamentSync } from '../entry/src/main/ets/account/CloudOrnamentPlan.ts';

const root = path.resolve(import.meta.dirname, '..');
const read = rel => fs.readFileSync(path.join(root, rel), 'utf8');
const L = (id, hash, modifiedAt = 100) => ({ id, hash, modifiedAt });
const C = (id, hash, modifiedAt = 100, createdAt = 1000, fileId = `f-${id}-${createdAt}`) => ({ fileId, id, hash, modifiedAt, createdAt });
const T = (id, hash, reason, removedAt) => ({ id, hash, reason, removedAt });
const S = (id, hash) => ({ id, hash });
const plan = (...args) => planOrnamentSync(...args);
const ids = list => list.map(item => item.id ?? item).sort();

// 新加的：本机有、云端没有 → 上传；云端有、本机从没有过 → 下载。
let p = plan([L('ua01', 'a')], [C('ub01', 'b')], [], [], []);
assert.deepEqual(p.upload, ['ua01']);
assert.deepEqual(ids(p.download), ['ub01']);
assert.deepEqual(p.removeCloud, []);

// 两边一样 → 记成已同步，什么都不做。
p = plan([L('ua01', 'a')], [C('ua01', 'a')], [], [], ['ua01']);
assert.deepEqual(p.synced, [S('ua01', 'a')]);
assert.equal(p.upload.length + p.download.length + p.removeCloud.length + p.removeLocal.length, 0);

// 只有本机改了 → 上传；只有云端改了 → 下载（和修改时间无关）。
p = plan([L('ua01', 'a2', 50)], [C('ua01', 'a', 900)], [], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(p.upload, ['ua01']);
p = plan([L('ua01', 'a', 900)], [C('ua01', 'a2', 50)], [], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(ids(p.download), ['ua01']);

// 两边都改了 → 后改的为准；时间一样以云端为准。第一次在这台设备对账也一样。
p = plan([L('ua01', 'mine', 300)], [C('ua01', 'theirs', 200)], [], [S('ua01', 'old')], ['ua01']);
assert.deepEqual(p.upload, ['ua01']);
p = plan([L('ua01', 'mine', 200)], [C('ua01', 'theirs', 300)], [], [S('ua01', 'old')], ['ua01']);
assert.deepEqual(ids(p.download), ['ua01']);
p = plan([L('ua01', 'mine', 300)], [C('ua01', 'theirs', 300)], [], [], []);
assert.deepEqual(ids(p.download), ['ua01']);

// 本机删了（上次对账时还在）→ 删云端，留 REMOVED 标记给其他设备。
p = plan([], [C('ua01', 'a')], [], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(p.removeCloud, [{ fileId: 'f-ua01-1000', id: 'ua01', reason: 'REMOVED' }]);
assert.equal(p.download.length, 0);

// 别的设备删了：本机之后没改过就跟着删；删除之后本机又改过就重新上传。
p = plan([L('ua01', 'a', 100)], [], [T('ua01', 'a', 'REMOVED', 500)], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(p.removeLocal, ['ua01']);
p = plan([L('ua01', 'a2', 800)], [], [T('ua01', 'a', 'REMOVED', 500)], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(p.upload, ['ua01']);
assert.deepEqual(p.removeLocal, []);

// 用户在云空间页只删了云端副本（DETACHED）：本机照留，没改过就不再上传；改过再上传。
p = plan([L('ua01', 'a', 100)], [], [T('ua01', 'a', 'DETACHED', 500)], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(p.upload, []);
assert.deepEqual(p.removeLocal, []);
p = plan([L('ua01', 'a2', 900)], [], [T('ua01', 'a', 'DETACHED', 500)], [S('ua01', 'a')], ['ua01']);
assert.deepEqual(p.upload, ['ua01']);

// 同一件在云端有好几份：留最新的，旧的按 DETACHED 删掉，不影响其他设备。
p = plan([L('ua01', 'new')], [C('ua01', 'old', 100, 1000, 'f1'), C('ua01', 'new', 200, 2000, 'f2')], [], [S('ua01', 'new')], ['ua01']);
assert.deepEqual(p.removeCloud, [{ fileId: 'f1', id: 'ua01', reason: 'DETACHED' }]);
assert.deepEqual(p.synced, [S('ua01', 'new')]);

// 两台设备各加了几件，合起来超过 12 件：全部保留，一件都不丢。
const mine = Array.from({ length: 9 }, (_, i) => L(`ua${i}x`, `m${i}`));
const theirs = Array.from({ length: 7 }, (_, i) => C(`ub${i}x`, `t${i}`));
p = plan(mine, theirs, [], [], []);
assert.equal(p.upload.length, 9);
assert.equal(p.download.length, 7);
assert.equal(p.removeLocal.length + p.removeCloud.length, 0);

// 接线：权限、开关、服务端类型都按终身超级会员与 ORNAMENT。
const auto = read('entry/src/main/ets/account/CloudAutoSync.ets');
assert.match(auto, /kind === CloudOrnamentSync\.KIND\) return settings\.shelfOrnamentsEnabled/);
assert.match(auto, /activeMembershipSku\(\) !== 'SUPER_LIFETIME'/);
const sync = read('entry/src/main/ets/account/CloudOrnamentSync.ets');
assert.match(sync, /static readonly KIND: string = 'ORNAMENT'/);
assert.match(sync, /planOrnamentSync\(/);
assert.match(read('entry/src/main/ets/account/CloudFileClient.ets'), /kind === 'ORNAMENT'/);
assert.match(read('entry/src/main/ets/pages/DataSync.ets'), /fileSyncRow\('书柜摆件'/);
const server = read('server/src/cloudFileService.ts');
assert.match(server, /const FILE_KINDS = \[[^\]]*'ORNAMENT'/);
assert.match(server, /sku !== 'SUPER_LIFETIME'/);
assert.match(read('server/migrations/040_cloud_ornament_files.sql'), /'THEME','ORNAMENT'/);
// 摆件 id 的格式两端一致。
assert.match(read('entry/src/main/ets/utils/ShelfOrnaments.ets'), /\/\^u\[0-9a-z\]\{3,24\}\$\//);
assert.match(server, /ORNAMENT_KEY = \/\^u\[0-9a-z\]\{3,24\}\$\//);

console.log('cloud-ornament-sync-check: ok');
