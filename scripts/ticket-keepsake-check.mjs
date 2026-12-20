// 删书留给票夹的存根：和票夹页面存取同一个目录；早先版本存进应用级目录的那一份要搬过来，搬到一半也能接着搬。
// 运行：node --experimental-strip-types scripts/ticket-keepsake-check.mjs
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const clean = (text) => text.replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
const APP = '/base', PAGE = '/base/haps/entry';
const app = { filesDir: `${APP}/files`, preferencesDir: `${APP}/preferences` };
const page = { filesDir: `${PAGE}/files`, preferencesDir: `${PAGE}/preferences`, getApplicationContext: () => app };

/** 一部手机：首选项和文件都按目录存，start() 相当于冷启动一次。 */
function phone() {
  const stores = new Map(), files = new Set(), device = { stores, files, failFlush: false, failRename: false };
  const fileOf = (context, name) => `${context.preferencesDir}/${name}`;
  const preferences = {
    getPreferences: async (context, name) => {
      const saved = new Map(stores.get(fileOf(context, name)) || []);
      return { getAll: async () => Object.fromEntries(saved), has: async (key) => saved.has(key),
        get: async (key, fallback) => saved.get(key) ?? fallback, put: async (key, value) => { saved.set(key, value); },
        delete: async (key) => { saved.delete(key); },
        flush: async () => { if (device.failFlush) throw new Error('disk full'); stores.set(fileOf(context, name), saved); } };
    },
    deletePreferences: async (context, name) => { stores.delete(fileOf(context, name)); }
  };
  const fs = {
    access: async (path) => files.has(path), mkdir: async () => {},
    rename: async (from, to) => {
      if (device.failRename || !files.delete(from)) throw new Error('rename failed');
      files.add(to);
    },
    copyFile: async (from, to) => { if (!files.has(from)) throw new Error('no such file'); files.add(to); },
    unlinkSync: (path) => { if (!files.delete(path)) throw new Error('no such file'); },
    statSync: (path) => { if (!files.has(path)) throw new Error('no such file'); return { size: 1 }; }
  };
  device.start = () => vm.runInNewContext(stripTypeScriptTypes(clean(readEtsModule('core/ticket/TicketKeepsake.ets'))) +
    '\nTicketKeepsake', { preferences, fs, console: { warn() {} } });
  return device;
}
const save = (Keepsake, context, name, cover) =>
  Keepsake.save(context, name, `cover-of-${name}`, cover, `${name}的一句`, 3);

// 旧版留下的存根：句子、条数和封面都搬过来，应用级目录里不再留。
{
  const device = phone();
  device.files.add('/books/a.jpg');
  await save(device.start(), { ...app, getApplicationContext: () => app }, '甲', '/books/a.jpg');
  assert.equal(device.stores.has(`${APP}/preferences/ticket_keepsake`), true);

  const Keepsake = device.start();
  const [item, all] = await Promise.all([Keepsake.get(page, '甲'), Keepsake.all(page)]);
  assert.equal(item.quote, '甲的一句');
  assert.equal(item.annotationCount, 3);
  assert.ok(item.coverPath.startsWith(`${PAGE}/files/ticket_covers/`), item.coverPath);
  assert.equal(Keepsake.coverFor(item, 'cover-of-甲'), item.coverPath, '封面读得到');
  assert.equal(all.size, 1);
  assert.equal(device.stores.has(`${APP}/preferences/ticket_keepsake`), false);
  assert.equal([...device.files].some((path) => path.startsWith(`${APP}/files/`)), false);
}

// 这边已经有的不被旧的盖掉；存新的之前先搬，同一部作品旧的封面接着用。
{
  const device = phone();
  const old = { ...app, getApplicationContext: () => app };
  device.files.add('/books/a.jpg').add('/books/b.jpg');
  const before = device.start();
  await save(before, old, '甲', '/books/a.jpg');
  await save(before, old, '乙', '/books/b.jpg');
  const kept = JSON.stringify({ workKey: '甲', quote: '新的一句', annotationCount: 9 });
  const key = [...device.stores.get(`${APP}/preferences/ticket_keepsake`)].find(([, raw]) => JSON.parse(raw).workKey === '甲')[0];
  device.stores.set(`${PAGE}/preferences/ticket_keepsake`, new Map([[key, kept]]));
  const Keepsake = device.start();
  await save(Keepsake, page, '乙', '');
  assert.equal((await Keepsake.get(page, '甲')).quote, '新的一句');
  assert.ok((await Keepsake.get(page, '乙')).coverPath.startsWith(`${PAGE}/files/`));
  assert.equal([...device.files].filter((path) => path.includes('ticket_covers')).length, 1, '不用的旧封面删掉');
}

// 封面挪完、首选项没写成就退出：下次启动接着搬，封面还在。封面挪不动时照用原来的路径。
{
  const device = phone();
  device.files.add('/books/a.jpg');
  await save(device.start(), { ...app, getApplicationContext: () => app }, '甲', '/books/a.jpg');
  device.failFlush = true;
  await device.start().all(page);
  assert.equal(device.stores.has(`${APP}/preferences/ticket_keepsake`), true, '没搬成就不删旧的');
  device.failFlush = false;
  const item = await device.start().get(page, '甲');
  assert.ok(device.files.has(item.coverPath) && item.coverPath.startsWith(`${PAGE}/files/`), item.coverPath);

  const stuck = phone();
  stuck.files.add('/books/a.jpg');
  await save(stuck.start(), { ...app, getApplicationContext: () => app }, '甲', '/books/a.jpg');
  stuck.failRename = true;
  assert.ok(stuck.files.has((await stuck.start().get(page, '甲')).coverPath));
}

// 删书的回调要用页面的上下文，不能用应用级的。
{
  const ability = readEtsModule('entryability/EntryAbility.ets');
  const hook = ability.slice(ability.indexOf('const pageContext'), ability.indexOf('SourceErrorState.install()'));
  assert.match(hook, /const pageContext = this\.context;/);
  assert.match(hook, /BodyChapterTocService\.forget\(pageContext, book\.bookUrl\)/);
  assert.match(hook, /keepForDeletedBook\(pageContext, book, reason\)/);
}

console.log('ticket keepsake check passed');
