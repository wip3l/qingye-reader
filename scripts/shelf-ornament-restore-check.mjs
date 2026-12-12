// 书柜摆件从备份恢复：按 id 合并进本机名单，同 id 以备份为准、本机多出来的照留，名单外的旧图删掉。
// 用真实的 ShelfCustomOrnamentStore 跑在临时目录上，鸿蒙文件接口换成 Node 的同名同步实现。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import test from 'node:test';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const compile = source => stripTypeScriptTypes(source.replace(/^import .*;\r?\n/gm, '')
  .replace(/^export /gm, ''), { mode: 'strip' });

function harness(t) {
  const prefix = path.join(os.tmpdir(), 'qingye-ornament-restore-');
  const root = fs.mkdtempSync(prefix);
  t.after(() => {
    assert.ok(path.resolve(root).startsWith(path.resolve(prefix)));
    fs.rmSync(root, { recursive: true, force: true });
  });
  const filesDir = path.join(root, 'files').replaceAll('\\', '/');
  const backupDir = path.join(root, 'backup', 'shelf_ornaments').replaceAll('\\', '/');
  fs.mkdirSync(filesDir, { recursive: true });
  fs.mkdirSync(backupDir, { recursive: true });
  let notified = 0;
  const platformFs = {
    OpenMode: { WRITE_ONLY: 1, CREATE: 64, TRUNC: 512 },
    accessSync: fs.existsSync,
    mkdirSync: dir => fs.mkdirSync(dir, { recursive: true }),
    listFileSync: dir => fs.readdirSync(dir),
    readTextSync: file => fs.readFileSync(file, 'utf8'),
    copyFileSync: fs.copyFileSync,
    unlinkSync: fs.unlinkSync,
    renameSync: fs.renameSync,
    openSync: file => ({ fd: fs.openSync(file, 'w') }),
    writeSync: (fd, buffer) => fs.writeSync(fd, Buffer.from(buffer)),
    closeSync: file => fs.closeSync(file.fd)
  };
  const ornaments = `class ShelfCustomOrnament {
    id = ''; name = ''; file = ''; uri = ''; uriDark = ''; packageId = ''; aspect = 1; height = 66;
    effect = 'sway'; dimInDark = true; source = 'image'; createdAt = 0; updatedAt = 0;
  }
  class ShelfOrnaments {
    static CUSTOM_MAX = 12; static CUSTOM_MIN_HEIGHT = 40; static CUSTOM_MAX_HEIGHT = 130;
    static customList = [];
    static setCustoms(list) { ShelfOrnaments.customList = list.slice(); }
    static customs() { return ShelfOrnaments.customList; }
    static isCustomId(kind) { return /^u[0-9a-z]{3,24}$/.test(kind || ''); }
  }`;
  const sandbox = vm.createContext({
    console,
    fs: platformFs,
    util: { TextEncoder: class { encodeInto(value) { return new TextEncoder().encode(value); } } },
    fileUri: { getUriFromPath: file => `file://${file}` },
    AppStorage: { get: () => 0, setOrCreate() {} },
    CloudThemeChange: { notify: () => { notified++; } },
    BookshelfDisplaySettingsStore: {}
  });
  vm.runInContext(ornaments + '\n' + compile(readEtsModule('utils/ShelfCustomOrnamentStore.ets')) +
    '\nglobalThis.api = { ShelfCustomOrnamentStore, ShelfOrnaments };', sandbox);
  const { ShelfCustomOrnamentStore: store, ShelfOrnaments: shelf } = sandbox.api;
  const context = { filesDir };
  const localDir = `${filesDir}/shelf_ornaments`;
  const row = (id, file, name, updatedAt = 1) => ({ id, name, file, aspect: 1, height: 66, effect: 'sway',
    dimInDark: true, source: 'image', createdAt: 1, updatedAt });
  const writeDir = (dir, rows, files) => {
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(`${dir}/ornaments.json`, JSON.stringify({ version: 1, items: rows }));
    for (const [name, contents] of Object.entries(files)) fs.writeFileSync(`${dir}/${name}`, contents);
  };
  return { store, shelf, context, localDir, backupDir, row, writeDir, notified: () => notified };
}

test('restore merges by id: backup wins, local-only pieces stay, unused images are removed', async t => {
  const h = harness(t);
  h.writeDir(h.localDir, [h.row('ulocal1', 'ulocal1_a.png', '本机独有'), h.row('ushared', 'ushared_old.png', '本机旧名', 5)], {
    'ulocal1_a.png': 'local-only',
    'ushared_old.png': 'shared-old',
    // 早先整目录恢复留下、名单里没有的图。
    'ugone_x.png': 'orphan'
  });
  h.writeDir(h.backupDir, [h.row('ushared', 'ushared_new.png', '备份名', 3), h.row('ubackup', 'ubackup_b.png', '备份独有')], {
    'ushared_new.png': 'shared-new',
    'ubackup_b.png': 'backup-only'
  });
  await h.store.load(h.context);

  await h.store.restoreFromBackup(h.context, h.backupDir);

  const list = [...h.shelf.customs()];
  assert.deepEqual(list.map(item => item.id), ['ulocal1', 'ushared', 'ubackup']);
  const shared = list.find(item => item.id === 'ushared');
  assert.equal(shared.name, '备份名');
  assert.equal(shared.file, 'ushared_new.png');
  assert.equal(shared.updatedAt, 3, 'the restored piece keeps the backup modification time');
  assert.deepEqual(fs.readdirSync(h.localDir).sort(),
    ['ornaments.json', 'ubackup_b.png', 'ulocal1_a.png', 'ushared_new.png']);
  const saved = JSON.parse(fs.readFileSync(`${h.localDir}/ornaments.json`, 'utf8'));
  assert.deepEqual(saved.items.map(item => item.id), ['ulocal1', 'ushared', 'ubackup']);
  assert.equal(h.notified(), 1, 'cloud sync is told the list changed');

  // 重新读一遍名单，结果一致。
  const reloaded = await h.store.load(h.context);
  assert.deepEqual([...reloaded].map(item => item.id), ['ulocal1', 'ushared', 'ubackup']);
});

test('restore onto a device without pieces, and a backup entry whose image is missing is skipped', async t => {
  const h = harness(t);
  h.writeDir(h.backupDir, [h.row('ufirst', 'ufirst_a.png', '一'), h.row('ulost', 'ulost_a.png', '图丢了')], {
    'ufirst_a.png': 'first'
  });

  await h.store.restoreFromBackup(h.context, h.backupDir);

  assert.deepEqual([...h.shelf.customs()].map(item => item.id), ['ufirst']);
  assert.deepEqual(fs.readdirSync(h.localDir).sort(), ['ornaments.json', 'ufirst_a.png']);
});

test('an empty or unreadable backup list keeps the local pieces and only clears unused images', async t => {
  const h = harness(t);
  h.writeDir(h.localDir, [h.row('ukeep1', 'ukeep1_a.png', '留着')], { 'ukeep1_a.png': 'keep', 'uold_b.png': 'orphan' });
  fs.writeFileSync(`${h.backupDir}/ornaments.json`, '{broken');
  await h.store.load(h.context);

  await h.store.restoreFromBackup(h.context, h.backupDir);

  assert.deepEqual([...h.shelf.customs()].map(item => item.id), ['ukeep1']);
  assert.deepEqual(fs.readdirSync(h.localDir).sort(), ['ornaments.json', 'ukeep1_a.png']);
  assert.equal(h.notified(), 0);
});
