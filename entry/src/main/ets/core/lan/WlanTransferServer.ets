import socket from '@ohos.net.socket';
import connection from '@ohos.net.connection';
import fs from '@ohos.file.fs';
import { common, wantAgent, Context } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { BackgroundPermit } from '../../utils/BackgroundPermit';
import { LocalBookFile, LocalBookScanResult, LocalBookService } from '../book/LocalBookService';
import { LocalArchiveImport } from '../book/LocalArchiveImport';

export type WlanTransferStatus = 'stopped' | 'starting' | 'running' | 'noNetwork' | 'failed';
export type WlanTransferItemState = 'receiving' | 'importing' | 'imported' | 'duplicate' | 'failed';

/** 一个传进来的文件（手机面板“本次收到”列表的一行）。 */
export class WlanTransferItem {
  id: number = 0;
  name: string = '';
  size: number = 0;
  received: number = 0;
  startedAt: number = 0;
  state: WlanTransferItemState = 'receiving';
  message: string = '';
  /** 新加上书架的第一本书（压缩包可能有多本），面板上“打开”用。 */
  bookUrl: string = '';
}

class WlanSessionDto {
  ok: boolean = true;
  formats: string[] = [];
  maxBytes: number = 0;
}

class WlanPairDto {
  ok: boolean = false;
  token: string = '';
  message: string = '';
}

class WlanUploadDto {
  status: string = '';
  message: string = '';
}

class WlanResponse {
  status: number = 200;
  contentType: string = 'application/json; charset=utf-8';
  body: string | ArrayBuffer = '';
}

class WlanRequest {
  method: string = '';
  path: string = '';
  query: Map<string, string> = new Map<string, string>();
  headers: Map<string, string> = new Map<string, string>();
}

class WlanPairBody {
  code: string = '';
}

/** 一条连接：先收请求头，上传请求的正文按字节流写进临时文件，其他请求的正文很小，攒齐再处理。 */
class WlanConnection {
  client: socket.TCPSocketConnection;
  id: number;
  head: Uint8Array = new Uint8Array(0);
  mode: 'head' | 'small' | 'upload' | 'done' = 'head';
  request: WlanRequest | null = null;
  small: Uint8Array = new Uint8Array(0);
  contentLength: number = 0;
  fd: number = -1;
  dir: string = '';
  path: string = '';
  item: WlanTransferItem | null = null;
  writes: Promise<void> = Promise.resolve();
  writeFailed: boolean = false;
  timer: number = -1;
  /** 开始上传时的导入回调：面板在导入途中关掉，这本书仍放进打开面板时所在的分组或隐私书架。 */
  importListener: ((result: LocalBookScanResult) => void) | null = null;

  constructor(client: socket.TCPSocketConnection) {
    this.client = client;
    this.id = client.clientId;
  }
}

/**
 * WLAN 传书：书架“⋯”›导入书籍›WLAN 传书 打开面板时启动，面板关掉就停。电脑或平板的浏览器打开地址后把书传上来，
 * 收完交给本地书导入（查重、格式、压缩包都和本地导入一样），临时文件导完即删。
 *
 * 访问控制：每次启动换一个随机令牌和 4 位配对码。二维码地址的 # 后面带令牌，扫码直接可用；手输地址时网页先要配对码，
 * 连续输错 5 次锁 1 分钟。只认 http://本机局域网地址:端口 这个 Host/Origin，挡掉 DNS 重绑定和别的网站跨站提交。
 * 与实验室里的“浏览器看书”（LanReaderServer，18080 起）互不相干，端口从 18090 起。
 */
export class WlanTransferServer {
  private static instance: WlanTransferServer | null = null;
  static readonly MAX_UPLOAD_BYTES: number = 500 * 1024 * 1024;
  private static readonly PORTS: number[] = [18090, 18091, 18092, 18093, 18094];
  private static readonly HEAD_LIMIT: number = 16 * 1024;
  private static readonly SMALL_BODY_LIMIT: number = 4 * 1024;
  private static readonly IDLE_TIMEOUT_MS: number = 30000;
  private static readonly MAX_CONNECTIONS: number = 8;
  private static readonly PAIR_FREE_ATTEMPTS: number = 5;
  private static readonly PAIR_LOCK_MS: number = 60000;
  private static readonly PROGRESS_NOTIFY_MS: number = 250;
  private static readonly BACKGROUND_OWNER: string = 'wlan-transfer';

  private context: Context | null = null;
  private tcpServer: socket.TCPSocketServer | null = null;
  private status: WlanTransferStatus = 'stopped';
  private ipAddress: string = '';
  private port: number = 0;
  private token: string = '';
  private pairCode: string = '';
  private pairFailures: number = 0;
  private pairLockedUntil: number = 0;
  private refreshTimer: number = -1;
  private generation: number = 0;
  private itemSeed: number = 0;
  private items: WlanTransferItem[] = [];
  private readonly connections: Map<number, WlanConnection> = new Map<number, WlanConnection>();
  private readonly listeners: Set<() => void> = new Set<() => void>();
  private importChain: Promise<void> = Promise.resolve();
  private lastProgressNotify: number = 0;
  private progressNotifyTimer: number = -1;
  private pageBytes: ArrayBuffer | null = null;
  private importListener: ((result: LocalBookScanResult) => void) | null = null;
  /** 还在接收、写盘或导入的临时目录，用完各自删；停服务时有它们就不动总目录。 */
  private readonly busyDirs: Set<string> = new Set<string>();

  static getInstance(): WlanTransferServer {
    if (!WlanTransferServer.instance) WlanTransferServer.instance = new WlanTransferServer();
    return WlanTransferServer.instance;
  }

  getStatus(): WlanTransferStatus {
    return this.status;
  }

  /** 浏览器地址栏要输的地址（不带令牌）。 */
  address(): string {
    return this.ipAddress && this.port ? `http://${this.ipAddress}:${this.port}` : '';
  }

  /** 二维码地址：令牌放在 # 后面，不会出现在请求里，网页读出后自己带上。 */
  qrAddress(): string {
    const base = this.address();
    return base ? `${base}/#k=${this.token}` : '';
  }

  getPairCode(): string {
    return this.pairCode;
  }

  getItems(): WlanTransferItem[] {
    return this.items.slice();
  }

  hasActiveTransfer(): boolean {
    return this.items.some((item: WlanTransferItem): boolean => item.state === 'receiving' || item.state === 'importing');
  }

  addListener(listener: () => void): void {
    this.listeners.add(listener);
  }

  removeListener(listener: () => void): void {
    this.listeners.delete(listener);
  }

  /** 每导入完一个文件回调一次（书架拿它放进当前分组、标新书、刷新）。 */
  setImportListener(listener: ((result: LocalBookScanResult) => void) | null): void {
    this.importListener = listener;
  }

  async start(context: Context): Promise<void> {
    if (this.status !== 'stopped') return;
    this.context = context;
    const generation = ++this.generation;
    try {
      this.token = this.randomHex(16);
      this.pairCode = this.randomPairCode();
    } catch (e) {
      console.error('[WlanTransfer] random token failed', e);
      this.status = 'failed';
      this.notify();
      return;
    }
    this.pairFailures = 0;
    this.pairLockedUntil = 0;
    this.items = [];
    this.status = 'starting';
    this.notify();
    await this.bind(generation);
    if (generation !== this.generation) return;
    await this.startBackgroundTask(context);
    if (generation !== this.generation) {
      // 申请期间面板已关：stop() 的释放可能早于这次登记，补放一次，别让长时任务空挂着。
      if (this.getStatus() === 'stopped') {
        BackgroundPermit.release(WlanTransferServer.BACKGROUND_OWNER).catch(() => undefined);
      }
      return;
    }
    this.refreshTimer = setInterval(() => {
      this.refreshNetwork().catch(() => undefined);
    }, 5000);
  }

  async stop(): Promise<void> {
    if (this.status === 'stopped') return;
    const generation = ++this.generation;
    this.status = 'stopped';
    if (this.refreshTimer >= 0) {
      clearInterval(this.refreshTimer);
      this.refreshTimer = -1;
    }
    if (this.progressNotifyTimer >= 0) {
      clearTimeout(this.progressNotifyTimer);
      this.progressNotifyTimer = -1;
    }
    await this.closeServer();
    // 关掉面板马上又打开时，新的一轮已经在这次 await 期间开始：别把它的后台任务、令牌和地址一起清掉。
    if (generation !== this.generation) return;
    try {
      await BackgroundPermit.release(WlanTransferServer.BACKGROUND_OWNER);
    } catch (e) {
      console.warn('[WlanTransfer] release background task failed', e);
    }
    if (generation !== this.generation) return;
    this.token = '';
    this.pairCode = '';
    this.ipAddress = '';
    this.port = 0;
    // 收完的书可能还在导入，这时删总目录会让它导到一半找不到文件。
    if (this.busyDirs.size === 0) this.removeUploadRoot();
    this.notify();
  }

  /** generation 变了说明期间已经停掉（面板关了），别再把状态改回运行中。 */
  private async bind(generation: number): Promise<void> {
    await this.closeServer();
    const ip = await this.findLanIp();
    if (generation !== this.generation) return;
    this.ipAddress = ip;
    if (!ip) {
      this.status = 'noNetwork';
      this.notify();
      return;
    }
    for (const candidate of WlanTransferServer.PORTS) {
      const server = socket.constructTCPSocketServerInstance();
      try {
        await server.listen({ address: ip, family: 1, port: candidate });
        if (generation !== this.generation) {
          await server.close();
          return;
        }
        // 与 LanReaderServer 相同：connect 监听要在 listen 成功后注册，否则端口在听但连接到不了回调。
        server.on('connect', (client: socket.TCPSocketConnection) => this.accept(client));
        server.on('error', (error: Error) => console.warn('[WlanTransfer] socket error', error));
        this.tcpServer = server;
        this.port = candidate;
        this.status = 'running';
        this.notify();
        return;
      } catch (e) {
        try {
          await server.close();
        } catch (_) {
        }
      }
    }
    if (generation !== this.generation) return;
    this.port = 0;
    this.status = 'failed';
    this.notify();
  }

  /** 换了网络（切 WLAN、重新连上）就换到新地址上重新监听，面板上的地址和二维码跟着变。 */
  private async refreshNetwork(): Promise<void> {
    if (this.status === 'stopped' || this.status === 'starting') return;
    const ip = await this.findLanIp();
    if (ip === this.ipAddress && (this.tcpServer || !ip)) return;
    if (this.hasActiveTransfer() && ip) return;
    await this.bind(this.generation);
  }

  private async closeServer(): Promise<void> {
    const server = this.tcpServer;
    this.tcpServer = null;
    this.connections.forEach((conn: WlanConnection) => this.dropConnection(conn, true));
    this.connections.clear();
    if (server) {
      try {
        await server.close();
      } catch (_) {
      }
    }
  }

  private async startBackgroundTask(context: Context): Promise<void> {
    try {
      const abilityContext = context as common.UIAbilityContext;
      const agent = await wantAgent.getWantAgent({
        wants: [{ bundleName: abilityContext.abilityInfo.bundleName, abilityName: 'EntryAbility' }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 18090,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      });
      await BackgroundPermit.acquire(abilityContext, WlanTransferServer.BACKGROUND_OWNER, 'dataTransfer', agent);
    } catch (e) {
      // 拿不到长时任务时前台照样能传，只是熄屏后可能被挂起。
      console.warn('[WlanTransfer] background task unavailable', e);
    }
  }

  private accept(client: socket.TCPSocketConnection): void {
    if (this.status !== 'running' || this.connections.size >= WlanTransferServer.MAX_CONNECTIONS) {
      client.close().catch(() => undefined);
      return;
    }
    const conn = new WlanConnection(client);
    this.connections.set(conn.id, conn);
    this.touch(conn);
    client.on('message', (info: socket.SocketMessageInfo) => {
      this.receive(conn, new Uint8Array(info.message)).catch((e: Error) => {
        console.warn('[WlanTransfer] request failed', e);
        this.respond(conn, this.json(500, this.uploadDto('failed', '手机处理请求出错'))).catch(() => undefined);
      });
    });
    client.on('close', () => this.dropConnection(conn, false));
    client.on('error', () => this.dropConnection(conn, false));
  }

  /** 一段时间没有新数据就断开，免得几个空连接占满名额；上传中每收到一块都重新计时。 */
  private touch(conn: WlanConnection): void {
    if (conn.timer >= 0) clearTimeout(conn.timer);
    conn.timer = setTimeout(() => {
      conn.timer = -1;
      if (conn.mode !== 'done') {
        conn.client.close().catch(() => undefined);
        this.dropConnection(conn, false);
      }
    }, WlanTransferServer.IDLE_TIMEOUT_MS);
  }

  /** 连接断了：没收完的上传记为中断并删掉临时文件。 */
  private dropConnection(conn: WlanConnection, closeSocket: boolean): void {
    if (conn.timer >= 0) {
      clearTimeout(conn.timer);
      conn.timer = -1;
    }
    this.connections.delete(conn.id);
    if (closeSocket) conn.client.close().catch(() => undefined);
    if (conn.mode === 'upload') {
      conn.mode = 'done';
      const item = conn.item;
      if (item && item.state === 'receiving') {
        item.state = 'failed';
        item.message = '传输中断';
        this.notify();
      }
      // 已经交给系统的那次写完再关文件：先关掉的话，同一个编号可能已经分给别的文件。
      conn.writeFailed = true;
      conn.writes.then((): void => {
        this.closeUploadFile(conn);
        this.releaseUploadDir(conn);
      });
    }
  }

  private async receive(conn: WlanConnection, chunk: Uint8Array): Promise<void> {
    if (conn.mode === 'done') return;
    this.touch(conn);
    if (conn.mode === 'upload') {
      this.writeUploadChunk(conn, chunk);
      return;
    }
    if (conn.mode === 'small') {
      conn.small = this.concat(conn.small, chunk);
      if (conn.small.byteLength >= conn.contentLength) await this.handleSmall(conn);
      return;
    }
    conn.head = this.concat(conn.head, chunk);
    const end = this.findHeaderEnd(conn.head);
    if (end < 0) {
      if (conn.head.byteLength > WlanTransferServer.HEAD_LIMIT) {
        await this.respond(conn, this.text(431, 'Request Header Fields Too Large'));
      }
      return;
    }
    const headText = util.TextDecoder.create('utf-8').decodeToString(conn.head.subarray(0, end), { stream: false });
    const rest = conn.head.subarray(end + 4);
    conn.head = new Uint8Array(0);
    const request = this.parseHead(headText);
    if (!request) {
      await this.respond(conn, this.text(400, 'Bad Request'));
      return;
    }
    conn.request = request;
    if (!this.isOwnHost(request.headers.get('host') || '') || !this.isOwnOrigin(request.headers.get('origin') || '')) {
      await this.respond(conn, this.text(403, 'Forbidden'));
      return;
    }
    const length = Number(request.headers.get('content-length') || '0');
    conn.contentLength = Number.isFinite(length) && length > 0 ? Math.floor(length) : 0;
    if (request.method === 'PUT' && request.path === '/api/upload') {
      await this.beginUpload(conn, request, rest);
      return;
    }
    if (conn.contentLength > WlanTransferServer.SMALL_BODY_LIMIT) {
      await this.respond(conn, this.text(413, 'Payload Too Large'));
      return;
    }
    if (conn.contentLength > 0) {
      conn.mode = 'small';
      conn.small = rest.slice();
      if (conn.small.byteLength >= conn.contentLength) await this.handleSmall(conn);
      return;
    }
    await this.respond(conn, await this.route(request, ''));
  }

  private async handleSmall(conn: WlanConnection): Promise<void> {
    const request = conn.request;
    if (!request) return;
    const body = util.TextDecoder.create('utf-8')
      .decodeToString(conn.small.subarray(0, conn.contentLength), { stream: false });
    conn.small = new Uint8Array(0);
    await this.respond(conn, await this.route(request, body));
  }

  private async route(request: WlanRequest, body: string): Promise<WlanResponse> {
    if (request.method === 'GET' && (request.path === '/' || request.path === '/index.html')) {
      return await this.pageResponse();
    }
    if (request.method === 'POST' && request.path === '/api/pair') return this.pair(body);
    if (!this.authorized(request)) return this.json(401, this.pairDto(false, '', '需要配对'));
    if (request.method === 'GET' && request.path === '/api/session') {
      const dto = new WlanSessionDto();
      dto.formats = LocalBookService.SUPPORTED_FORMATS.concat(LocalArchiveImport.FORMATS);
      dto.maxBytes = WlanTransferServer.MAX_UPLOAD_BYTES;
      return this.json(200, dto);
    }
    return this.text(404, 'Not Found');
  }

  private pair(body: string): WlanResponse {
    const now = Date.now();
    if (now < this.pairLockedUntil) {
      const seconds = Math.ceil((this.pairLockedUntil - now) / 1000);
      return this.json(429, this.pairDto(false, '', `输错次数太多，请 ${seconds} 秒后再试`));
    }
    let code = '';
    try {
      code = String((JSON.parse(body) as WlanPairBody).code || '').trim();
    } catch (_) {
    }
    if (this.pairCode && this.sameSecret(code, this.pairCode)) {
      this.pairFailures = 0;
      return this.json(200, this.pairDto(true, this.token, ''));
    }
    this.pairFailures++;
    if (this.pairFailures >= WlanTransferServer.PAIR_FREE_ATTEMPTS) {
      this.pairFailures = 0;
      this.pairLockedUntil = now + WlanTransferServer.PAIR_LOCK_MS;
      return this.json(429, this.pairDto(false, '', '输错次数太多，请 1 分钟后再试'));
    }
    return this.json(401, this.pairDto(false, '', '配对码不对，请看手机上的 4 位数字'));
  }

  private async beginUpload(conn: WlanConnection, request: WlanRequest, rest: Uint8Array): Promise<void> {
    if (!this.authorized(request)) {
      await this.respond(conn, this.json(401, this.uploadDto('failed', '需要配对')));
      return;
    }
    const name = this.safeFileName(request.query.get('name') || '');
    const extension = LocalBookService.extensionOf(name).toLowerCase();
    if (!name || !(LocalBookService.isSupportedFormat(extension) || LocalArchiveImport.isArchiveFormat(extension))) {
      await this.respond(conn, this.json(415, this.uploadDto('unsupported', '格式不支持')));
      return;
    }
    if (conn.contentLength <= 0) {
      await this.respond(conn, this.json(411, this.uploadDto('failed', '文件是空的')));
      return;
    }
    if (conn.contentLength > WlanTransferServer.MAX_UPLOAD_BYTES) {
      await this.respond(conn, this.json(413, this.uploadDto('failed', '文件超过 500 MB')));
      return;
    }
    const context = this.context;
    if (!context) {
      await this.respond(conn, this.json(503, this.uploadDto('failed', '手机上的传书已关闭')));
      return;
    }
    const item = new WlanTransferItem();
    item.id = ++this.itemSeed;
    item.name = name;
    item.size = conn.contentLength;
    item.startedAt = Date.now();
    // 每个文件一个目录。存盘不用原名：系统的文件名最长 255 字节，八十几个汉字就超了；原名在导入时另外交过去。
    conn.dir = `${this.uploadRoot(context)}/${item.id}-${Date.now().toString(36)}`;
    conn.path = `${conn.dir}/upload.${extension}`;
    this.busyDirs.add(conn.dir);
    try {
      fs.mkdirSync(conn.dir, true);
      conn.fd = fs.openSync(conn.path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC).fd;
    } catch (e) {
      console.warn('[WlanTransfer] create temp file failed', e);
      this.releaseUploadDir(conn);
      await this.respond(conn, this.json(500, this.uploadDto('failed', '手机存储空间不可用')));
      return;
    }
    conn.item = item;
    conn.importListener = this.importListener;
    conn.mode = 'upload';
    this.items = [item].concat(this.items);
    this.notify();
    if (rest.byteLength > 0) this.writeUploadChunk(conn, rest);
  }

  /** 按到达顺序串起来异步写盘，收满 Content-Length 再导入；多出来的字节不要。 */
  private writeUploadChunk(conn: WlanConnection, chunk: Uint8Array): void {
    const item = conn.item;
    if (!item || conn.mode !== 'upload') return;
    const remaining = conn.contentLength - item.received;
    if (remaining <= 0) return;
    const part = chunk.byteLength > remaining ? chunk.slice(0, remaining) : chunk.slice();
    item.received += part.byteLength;
    const fd = conn.fd;
    conn.writes = conn.writes.then(async (): Promise<void> => {
      if (conn.writeFailed || fd < 0) return;
      try {
        await fs.write(fd, part.buffer as ArrayBuffer);
      } catch (e) {
        conn.writeFailed = true;
        console.warn('[WlanTransfer] write failed', e);
      }
    });
    if (item.received >= conn.contentLength) {
      this.finishUpload(conn).catch((e: Error) => console.warn('[WlanTransfer] finish upload failed', e));
    } else {
      this.notifyProgress();
    }
  }

  private async finishUpload(conn: WlanConnection): Promise<void> {
    const item = conn.item;
    if (!item) return;
    conn.mode = 'done';
    if (conn.timer >= 0) {
      clearTimeout(conn.timer);
      conn.timer = -1;
    }
    await conn.writes;
    this.closeUploadFile(conn);
    if (conn.writeFailed) {
      item.state = 'failed';
      item.message = '手机存储写入失败';
      this.notify();
      this.releaseUploadDir(conn);
      await this.respond(conn, this.json(500, this.uploadDto('failed', item.message)));
      return;
    }
    item.state = 'importing';
    this.notify();
    // 导入一本接一本：本地导入会改书架数据库，同时开几本没有好处。
    const task = this.importChain.then(async (): Promise<void> => {
      await this.importUpload(conn, item);
    });
    this.importChain = task.catch(() => undefined);
    await task;
  }

  private async importUpload(conn: WlanConnection, item: WlanTransferItem): Promise<void> {
    const context = this.context;
    let dto = this.uploadDto('failed', '导入失败');
    try {
      if (!context) throw new Error('手机上的传书已关闭');
      const file = new LocalBookFile();
      file.uri = conn.path;
      file.name = item.name;
      file.sourceName = item.name;
      // 阅读页“文件名”取来源地址的最后一段，按地址的写法编码，名字里的 #、% 才不会被当成别的意思。
      file.identity = `${conn.dir}/${encodeURIComponent(item.name)}`;
      file.addedAt = Date.now();
      const result = await LocalBookService.importSelectedFiles(context, [file]);
      if (result.imported > 0) {
        item.state = 'imported';
        item.bookUrl = result.importedUrls.length > 0 ? result.importedUrls[0] : '';
        item.message = result.imported > 1 ? `已加入书架（${result.imported} 本）` : '已加入书架';
        dto = this.uploadDto('imported', item.message);
      } else if (result.duplicates.length > 0) {
        item.state = 'duplicate';
        const match = /（书架中为《(.*)》）$/.exec(result.duplicates[0]);
        item.message = match ? `已在书架，是《${match[1]}》` : '已在书架';
        dto = this.uploadDto('duplicate', item.message);
      } else {
        item.state = 'failed';
        const failure = result.failures.length > 0 ? result.failures[0] : '';
        const colon = failure.indexOf('：');
        item.message = (colon >= 0 ? failure.substring(colon + 1) : failure) || '导入失败';
        dto = this.uploadDto('failed', item.message);
      }
      const listener = conn.importListener;
      if (listener && result.importedUrls.length > 0) listener(result);
    } catch (e) {
      item.state = 'failed';
      item.message = (e instanceof Error && e.message) ? e.message : '导入失败';
      dto = this.uploadDto('failed', item.message);
    } finally {
      this.releaseUploadDir(conn);
    }
    this.notify();
    await this.respond(conn, this.json(200, dto));
  }

  private closeUploadFile(conn: WlanConnection): void {
    if (conn.fd < 0) return;
    try {
      fs.closeSync(conn.fd);
    } catch (_) {
    }
    conn.fd = -1;
  }

  private async pageResponse(): Promise<WlanResponse> {
    if (!this.pageBytes && this.context) {
      try {
        const bytes = await this.context.resourceManager.getRawFileContent('wlan/transfer.html');
        this.pageBytes = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      } catch (e) {
        console.error('[WlanTransfer] read page failed', e);
        return this.text(500, '页面读取失败');
      }
    }
    const response = new WlanResponse();
    response.contentType = 'text/html; charset=utf-8';
    response.body = this.pageBytes || new ArrayBuffer(0);
    return response;
  }

  private async respond(conn: WlanConnection, response: WlanResponse): Promise<void> {
    conn.mode = 'done';
    if (conn.timer >= 0) {
      clearTimeout(conn.timer);
      conn.timer = -1;
    }
    this.connections.delete(conn.id);
    const isText = typeof response.body === 'string';
    const body: ArrayBuffer = isText ?
      this.utf8(response.body as string) : response.body as ArrayBuffer;
    const csp = response.contentType.startsWith('text/html') ?
      `Content-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; ` +
        `img-src data:; connect-src 'self'; form-action 'none'; frame-ancestors 'none'\r\n` : '';
    const head = `HTTP/1.1 ${response.status} ${this.statusText(response.status)}\r\n` +
      `Content-Type: ${response.contentType}\r\nContent-Length: ${body.byteLength}\r\n` +
      `X-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n${csp}` +
      `Cache-Control: no-store\r\nConnection: close\r\n\r\n`;
    try {
      await conn.client.send({ data: head, encoding: 'UTF-8' });
      if (body.byteLength > 0) await conn.client.send({ data: body });
    } catch (e) {
      console.warn('[WlanTransfer] send failed', e);
    }
    try {
      await conn.client.close();
    } catch (_) {
    }
  }

  private parseHead(text: string): WlanRequest | null {
    const lines = text.split('\r\n');
    const first = (lines[0] || '').split(' ');
    if (first.length < 2) return null;
    const request = new WlanRequest();
    request.method = first[0].toUpperCase();
    const target = first[1];
    const question = target.indexOf('?');
    request.path = question >= 0 ? target.substring(0, question) : target;
    const queryText = question >= 0 ? target.substring(question + 1) : '';
    for (const pair of queryText.split('&')) {
      if (!pair) continue;
      const equals = pair.indexOf('=');
      try {
        request.query.set(decodeURIComponent(equals >= 0 ? pair.substring(0, equals) : pair),
          decodeURIComponent(equals >= 0 ? pair.substring(equals + 1) : ''));
      } catch (_) {
      }
    }
    for (let i = 1; i < lines.length; i++) {
      const colon = lines[i].indexOf(':');
      if (colon > 0) {
        request.headers.set(lines[i].substring(0, colon).trim().toLowerCase(), lines[i].substring(colon + 1).trim());
      }
    }
    return request;
  }

  private authorized(request: WlanRequest): boolean {
    const supplied = request.headers.get('x-transfer-token') || '';
    return this.token.length > 0 && this.sameSecret(supplied, this.token);
  }

  private isOwnHost(hostHeader: string): boolean {
    if (!hostHeader) return true;
    const host = hostHeader.trim().toLowerCase();
    return host === this.ipAddress || host === `${this.ipAddress}:${this.port}`;
  }

  private isOwnOrigin(originHeader: string): boolean {
    if (!originHeader) return true;
    return originHeader.trim().toLowerCase() === `http://${this.ipAddress}:${this.port}`;
  }

  private sameSecret(candidate: string, expected: string): boolean {
    let difference = candidate.length ^ expected.length;
    for (let i = 0; i < expected.length; i++) {
      difference |= (i < candidate.length ? candidate.charCodeAt(i) : 0) ^ expected.charCodeAt(i);
    }
    return difference === 0;
  }

  /** 只留文件名本身：去掉路径、控制字符和文件系统不认的字符，过长的从书名部分截。 */
  private safeFileName(raw: string): string {
    const base = raw.replace(/\\/g, '/').split('/').pop() || '';
    let name = base.replace(/[\u0000-\u001f\u007f<>:"|?*]/g, '_').trim();
    if (name === '.' || name === '..') return '';
    name = name.replace(/^\.+/, '');
    if (name.length > 120) {
      const dot = name.lastIndexOf('.');
      const extension = dot > 0 ? name.substring(dot) : '';
      // 别把表情、生僻字从中间切开，剩下半个编码时会出错。
      name = name.substring(0, 120 - extension.length).replace(/[\uD800-\uDBFF]$/, '') + extension;
    }
    return name;
  }

  private uploadRoot(context: Context): string {
    return `${context.cacheDir}/wlan_upload`;
  }

  private removeUploadRoot(): void {
    if (this.context) this.removeDir(this.uploadRoot(this.context));
  }

  private releaseUploadDir(conn: WlanConnection): void {
    this.removeDir(conn.dir);
    this.busyDirs.delete(conn.dir);
  }

  private removeDir(path: string): void {
    if (!path) return;
    try {
      if (fs.accessSync(path)) fs.rmdirSync(path);
    } catch (e) {
      console.warn('[WlanTransfer] remove temp dir failed', e);
    }
  }

  private notify(): void {
    this.lastProgressNotify = Date.now();
    this.listeners.forEach((listener: () => void) => {
      try {
        listener();
      } catch (e) {
        console.warn('[WlanTransfer] listener failed', e);
      }
    });
  }

  /** 收数据时进度最多每 250ms 通知一次，最后一块之后补一次。 */
  private notifyProgress(): void {
    const wait = WlanTransferServer.PROGRESS_NOTIFY_MS - (Date.now() - this.lastProgressNotify);
    if (wait <= 0) {
      this.notify();
      return;
    }
    if (this.progressNotifyTimer >= 0) return;
    this.progressNotifyTimer = setTimeout(() => {
      this.progressNotifyTimer = -1;
      this.notify();
    }, wait);
  }

  /**
   * 本机在 WLAN（或有线网）里的地址，没连时为空串。默认网络不一定是 WLAN：只开着移动数据、或 WLAN 连着但上不了网时
   * 是蜂窝，开着 VPN 时是隧道，那些地址电脑都连不过来，要从全部网络里找。
   */
  private async findLanIp(): Promise<string> {
    try {
      const nets: connection.NetHandle[] = [];
      const main = await connection.getDefaultNet();
      if (main) nets.push(main);
      for (const net of await connection.getAllNets()) {
        if (!nets.some((item: connection.NetHandle): boolean => item.netId === net.netId)) nets.push(net);
      }
      for (const net of nets) {
        const address = await this.lanAddressOf(net);
        if (address) return address;
      }
    } catch (e) {
      console.warn('[WlanTransfer] get network address failed', e);
    }
    return '';
  }

  private async lanAddressOf(net: connection.NetHandle): Promise<string> {
    try {
      const bearers = (await connection.getNetCapabilities(net)).bearerTypes || [];
      if (bearers.includes(connection.NetBearType.BEARER_VPN) ||
        !(bearers.includes(connection.NetBearType.BEARER_WIFI) ||
        bearers.includes(connection.NetBearType.BEARER_ETHERNET))) return '';
      const properties = await connection.getConnectionProperties(net);
      let fallback = '';
      for (const item of properties.linkAddresses || []) {
        const address = item.address?.address || '';
        if (!address || address.includes(':') || address === '127.0.0.1') continue;
        if (!fallback) fallback = address;
        if (this.isPrivateIpv4(address)) return address;
      }
      return fallback;
    } catch (_) {
      // 查询期间这个网络断开了，当作没有。
      return '';
    }
  }

  private isPrivateIpv4(ip: string): boolean {
    const parts = ip.split('.').map((item: string) => Number(item));
    if (parts.length !== 4 || parts.some((item: number) => !Number.isFinite(item))) return false;
    return parts[0] === 10 || (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) ||
      (parts[0] === 192 && parts[1] === 168) || (parts[0] === 169 && parts[1] === 254);
  }

  private randomHex(byteCount: number): string {
    const bytes = cryptoFramework.createRandom().generateRandomSync(byteCount).data;
    let value = '';
    for (let i = 0; i < bytes.length; i++) value += bytes[i].toString(16).padStart(2, '0');
    return value;
  }

  private randomPairCode(): string {
    const bytes = cryptoFramework.createRandom().generateRandomSync(4).data;
    const value = ((bytes[0] << 24) >>> 0) + (bytes[1] << 16) + (bytes[2] << 8) + bytes[3];
    return `${value % 10000}`.padStart(4, '0');
  }

  private findHeaderEnd(bytes: Uint8Array): number {
    for (let i = 0; i + 3 < bytes.byteLength; i++) {
      if (bytes[i] === 13 && bytes[i + 1] === 10 && bytes[i + 2] === 13 && bytes[i + 3] === 10) return i;
    }
    return -1;
  }

  private concat(a: Uint8Array, b: Uint8Array): Uint8Array {
    if (a.byteLength === 0) return b.slice();
    const out = new Uint8Array(a.byteLength + b.byteLength);
    out.set(a, 0);
    out.set(b, a.byteLength);
    return out;
  }

  private utf8(text: string): ArrayBuffer {
    if (!text) return new ArrayBuffer(0);
    const bytes = new util.TextEncoder().encodeInto(text);
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
  }

  private json(status: number, value: Object): WlanResponse {
    const response = new WlanResponse();
    response.status = status;
    response.body = JSON.stringify(value);
    return response;
  }

  private text(status: number, body: string): WlanResponse {
    const response = new WlanResponse();
    response.status = status;
    response.contentType = 'text/plain; charset=utf-8';
    response.body = body;
    return response;
  }

  private pairDto(ok: boolean, token: string, message: string): WlanPairDto {
    const dto = new WlanPairDto();
    dto.ok = ok;
    dto.token = token;
    dto.message = message;
    return dto;
  }

  private uploadDto(status: string, message: string): WlanUploadDto {
    const dto = new WlanUploadDto();
    dto.status = status;
    dto.message = message;
    return dto;
  }

  private statusText(status: number): string {
    if (status === 200) return 'OK';
    if (status === 400) return 'Bad Request';
    if (status === 401) return 'Unauthorized';
    if (status === 403) return 'Forbidden';
    if (status === 404) return 'Not Found';
    if (status === 411) return 'Length Required';
    if (status === 413) return 'Payload Too Large';
    if (status === 415) return 'Unsupported Media Type';
    if (status === 429) return 'Too Many Requests';
    if (status === 431) return 'Request Header Fields Too Large';
    if (status === 503) return 'Service Unavailable';
    return 'Error';
  }
}

export const wlanTransferServer = WlanTransferServer.getInstance();
