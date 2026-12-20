// WLAN 传书与本地书文件名：导入途中关面板、连接断开时的收尾、该显示哪个地址，以及带 #、%、? 和很长的文件名。
// 运行：node --experimental-strip-types scripts/wlan-transfer-check.mjs
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const clean = (text) => text.replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
const flush = async () => { for (let i = 0; i < 10; i++) await new Promise((resolve) => setImmediate(resolve)); };
const gate = () => { let open; const passed = new Promise((resolve) => { open = resolve; }); return { open, passed }; };

// ---- 文件名 ----
const local = readEtsModule('core/book/LocalBookService.ets');
const method = (text, name) => {
  const at = text.search(new RegExp(`^  (?:private )?(?:static )?(?:async )?${name}\\(`, 'm'));
  assert.ok(at >= 0, `找不到 ${name}`);
  return text.slice(at, text.indexOf('\n  }', at) + 4).replace('private ', '');
};
const Names = vm.runInNewContext(stripTypeScriptTypes(`class LocalBookService {
${['plainPath', 'extensionOf', 'fileStem', 'displayName', 'withoutFragment'].map((name) => method(local, name)).join('\n')}
}`) + '\nLocalBookService');
for (const name of ['C#入门.epub', '100%爱你.txt', '谁?.mobi', '50%25.pdf', '普通.txt']) {
  const stem = name.slice(0, name.lastIndexOf('.'));
  assert.equal(Names.extensionOf(name), name.slice(stem.length + 1), name);
  assert.equal(Names.fileStem(name), stem);
  assert.equal(Names.displayName(`/data/cache/${name}`), name);
  assert.equal(Names.displayName(`file://docs/storage/${encodeURIComponent(name)}`), name, '系统给的地址照常解码');
  assert.equal(Names.extensionOf(`file://docs/storage/${encodeURIComponent(name)}`), name.slice(stem.length + 1));
}
assert.equal(Names.extensionOf('https://book.test/a/b.epub?token=1.2#top'), 'epub');
assert.equal(Names.displayName('file://docs/storage/100%.txt'), '100%.txt', '没编码好的地址不报错');

// ---- 传书服务 ----
const disk = new Set(), closed = [], imported = [], events = [];
let write = async () => {}, importing = async () => {}, networks = [];
const context = vm.createContext({
  console: { warn() {}, error() {} }, setTimeout: () => 1, clearTimeout() {}, setInterval: () => 1, clearInterval() {},
  encodeURIComponent, decodeURIComponent,
  fs: { OpenMode: {}, mkdirSync: (path) => disk.add(path), accessSync: (path) => [...disk].some((item) => item.startsWith(path)),
    rmdirSync: (path) => { for (const item of [...disk]) if (item.startsWith(path)) disk.delete(item); },
    openSync: (path) => { assert.ok(Buffer.byteLength(path.split('/').pop()) <= 255, '文件名超过系统上限'); disk.add(path); return { fd: 7 }; },
    closeSync: (fd) => closed.push(fd), write: (...args) => write(...args) },
  util: { TextEncoder }, BackgroundPermit: { release: async () => {} },
  LocalBookFile: class {}, LocalArchiveImport: { isArchiveFormat: () => false },
  LocalBookService: { extensionOf: (name) => Names.extensionOf(name), isSupportedFormat: (format) => format === 'epub',
    importSelectedFiles: async (_context, files) => { await importing(files[0]); imported.push(files[0]);
      return { imported: 1, importedUrls: ['local://1'], duplicates: [], failures: [] }; } },
  connection: { NetBearType: { BEARER_CELLULAR: 0, BEARER_WIFI: 1, BEARER_ETHERNET: 3, BEARER_VPN: 4 },
    getDefaultNet: async () => networks[0], getAllNets: async () => networks,
    getNetCapabilities: async (net) => ({ bearerTypes: net.bearers }),
    getConnectionProperties: async (net) => ({ linkAddresses: [{ address: { address: net.ip } }] }) }
});
vm.runInContext(stripTypeScriptTypes(clean(readEtsModule('core/lan/WlanTransferServer.ets'))), context);
const Server = vm.runInContext('WlanTransferServer', context);
const Connection = vm.runInContext('WlanConnection', context);
function running(listener) {
  const server = new Server();
  Object.assign(server, { context: { cacheDir: '/cache' }, status: 'running', token: 't', generation: 1 });
  server.setImportListener(listener);
  return server;
}
let seed = 0;
async function upload(server, name, bytes = 4) {
  const conn = new Connection({ clientId: ++seed, close: async () => {}, send: async () => {} });
  conn.contentLength = 4;
  server.connections.set(conn.id, conn);
  await server.beginUpload(conn, { query: new Map([['name', name]]), headers: new Map([['x-transfer-token', 't']]) }, new Uint8Array(bytes));
  return conn;
}

// 导入途中关掉面板：文件不能被删，这本书仍按打开面板时的分组入架，导完再清理。
{
  const hold = gate();
  importing = async (file) => { await hold.passed; assert.ok(disk.has(file.uri), '导入时文件还在'); };
  const server = running((result) => events.push(result.importedUrls[0]));
  await upload(server, 'C#入门 100%.epub');
  await flush();
  server.setImportListener(null);
  await server.stop();
  hold.open();
  await flush();
  assert.deepEqual(events, ['local://1'], '关面板后导完的书仍通知书架');
  assert.equal(disk.size, 0, '临时文件清掉了');
  const file = imported.pop();
  assert.equal(file.sourceName, 'C#入门 100%.epub');
  assert.equal(file.uri.split('/').pop(), 'upload.epub');
  // 阅读页“文件名”就是这样从身份地址里取的。
  const page = vm.runInNewContext(stripTypeScriptTypes(`({${method(readEtsModule('pages/ReadBook.ets'), 'readerLocalFileName')}})`), { decodeURIComponent });
  page.book = { getVariable: (key) => key === 'localSourceUri' ? file.identity : '' };
  assert.equal(page.readerLocalFileName(), 'C#入门 100%.epub');
}
// 很长的中文名、末尾被截断在表情中间的名字都能存盘、能导入。
{
  importing = async () => {};
  const server = running(null);
  await upload(server, `${'很长的书名'.repeat(18)}.epub`);
  await upload(server, `${'书'.repeat(114)}😀😀.epub`);
  await flush();
  assert.equal(imported.length, 2);
  assert.ok(imported.every((file) => file.sourceName.endsWith('.epub') && file.sourceName.length <= 120));
  assert.equal(disk.size, 0);
}
// 传到一半断开：系统正在写的那次写完才关文件，排着的不再写。
{
  const hold = gate();
  let writes = 0;
  write = async () => { writes++; await hold.passed; };
  closed.length = 0;
  const server = running(null);
  const conn = await upload(server, 'a.epub', 1);
  server.writeUploadChunk(conn, new Uint8Array(1));
  await flush();
  server.dropConnection(conn, false);
  await flush();
  assert.deepEqual(closed, [], '还在写就不能关');
  hold.open();
  await flush();
  assert.deepEqual([closed, writes, disk.size], [[7], 1, 0]);
  assert.equal(conn.item.state, 'failed');
}
// 地址：只给 WLAN 或有线网里的。
{
  const net = (netId, ip, ...bearers) => ({ netId, ip, bearers });
  const server = running(null);
  const address = async (...list) => { networks = list; return await server.findLanIp(); };
  assert.equal(await address(net(1, '10.20.3.4', 0)), '', '只有移动数据');
  assert.equal(await address(net(1, '10.20.3.4', 0), net(2, '192.168.1.5', 1)), '192.168.1.5', 'WLAN 连着但默认走移动数据');
  assert.equal(await address(net(1, '10.8.0.2', 4, 1), net(2, '192.168.1.5', 1)), '192.168.1.5', '开着 VPN');
  assert.equal(await address(net(1, '192.168.1.5', 1)), '192.168.1.5');
}
console.log('wlan-transfer-check: ok');
