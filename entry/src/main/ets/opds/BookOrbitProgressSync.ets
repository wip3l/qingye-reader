import { Context } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import deviceInfo from '@ohos.deviceInfo';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { Book, BookChapter, digestHashHex } from '@legado/sourceengine';
import { BookContentProgress } from '../core/book/BookContentProgress';
import { ChapterWordCounts } from '../core/book/ChapterWordCounts';
import { EpubChapterPlanner } from '../core/book/EpubChapterPlanner';
import { EpubContentScaleTask } from '../core/concurrency/EpubContentScaleTask';
import { BookContentPosition, BookContentScale } from '../core/reader/BookContentScale';
import { ReaderInfoBarContext } from '../core/reader/ReaderInfoBarModel';
import { AppDatabase } from '../model/data/AppDatabase';
import { OpdsServerConfig, bookOrbitFileId, bookOrbitSyncServers, opdsUsesWebLogin } from './OpdsModels';
import { OpdsSettingsStore } from './OpdsSettingsStore';
import { OpdsSecretStore } from './OpdsSecretStore';
import { OpdsError } from './OpdsError';
import { BookOrbitRemoteProgress, BookOrbitSyncClient } from './BookOrbitSyncClient';
import {
  BOOK_ORBIT_HASH_BLOCK, bookOrbitFraction, bookOrbitHashOffsets, bookOrbitIsAhead, bookOrbitIsLegacyPush,
  bookOrbitMoved, bookOrbitPageRatio, bookOrbitPosition
} from './BookOrbitSync';
import { BookOrbitSession } from './BookOrbitSession';
import { bookOrbitProgressBody, bookOrbitProgressFromResponse, bookOrbitProgressUrl } from './BookOrbitWeb';

/** 和服务器交换一本书的进度的通道：两种登录方式各一种，对外都是取和推全书比例。 */
interface BookOrbitProgressChannel {
  pull(): Promise<BookOrbitRemoteProgress>;
  push(fraction: number): Promise<void>;
}

/** OPDS 账号的书库：走 KOReader 同步协议，按文件指纹认书。 */
class BookOrbitKosyncChannel implements BookOrbitProgressChannel {
  private readonly client: BookOrbitSyncClient;
  private readonly document: string;
  private readonly device: string;
  private readonly deviceId: string;

  constructor(client: BookOrbitSyncClient, document: string, device: string, deviceId: string) {
    this.client = client;
    this.document = document;
    this.device = device;
    this.deviceId = deviceId;
  }

  async pull(): Promise<BookOrbitRemoteProgress> {
    return await this.client.pull(this.document);
  }

  async push(fraction: number): Promise<void> {
    await this.client.push(this.document, fraction, this.device, this.deviceId);
  }
}

/**
 * 网页账号的书库：走它自己的进度接口，按文件编号认书（下载链接里带着）。
 * 这个接口不记是哪台设备推的，所以取回来的进度没有设备名；本机上次推的和本机位置相同，不会触发提示。
 * 推的时候只给百分比，服务器会把这个文件原来存的文内定位串清掉，它的网页阅读器之后按百分比定位。
 */
class BookOrbitWebChannel implements BookOrbitProgressChannel {
  private readonly session: BookOrbitSession;
  private readonly url: string;

  constructor(session: BookOrbitSession, url: string) {
    this.session = session;
    this.url = url;
  }

  async pull(): Promise<BookOrbitRemoteProgress> {
    const response = await this.session.send('GET', this.url, '', 256 * 1024);
    BookOrbitSession.check(response, '取阅读进度');
    const progress = bookOrbitProgressFromResponse(response.body || '');
    if (!progress) throw new OpdsError('network', '进度接口返回的内容无法识别');
    const result = new BookOrbitRemoteProgress();
    result.found = progress.found;
    result.fraction = progress.fraction;
    return result;
  }

  async push(fraction: number): Promise<void> {
    const response = await this.session.send('POST', this.url, bookOrbitProgressBody(fraction), 256 * 1024);
    BookOrbitSession.check(response, '同步阅读进度');
  }
}

/** 开书时确认的这本书的全书进度口径（见 BookOrbitProgressSync.prepareScale）。 */
export class BookOrbitScale {
  /** 这本书和书库同步进度，全书百分比按书库的口径算。 */
  covered: boolean = false;
  /** 阅读页显示的百分比要跟着重算。 */
  changed: boolean = false;
  /** 本机读过、换成书库的口径后头一次打开这本书：书库里可能还是旧版推上去的比例。 */
  first: boolean = false;
  chapterCount: number = 0;
  /** 各章起点表（见 BookContentScale）；算不出来时为空，按章等权。 */
  starts: number[] = [];
  /** 各章字数，只在认旧版进度时用；没有为空。 */
  weights: number[] = [];
}

/**
 * 一本书和 BookOrbit 书库之间的阅读进度同步：开书时取服务器进度，合书时把本机进度推上去。
 * 只管从开了进度同步的 BookOrbit 书库下载的文字类图书。OPDS 账号的书库认书靠下载下来的原文件的指纹，
 * 所以改过内容的文件对不上；网页账号的书库按文件编号认。
 * 同步是顺带的事，失败只记日志，不打断阅读。
 */
export class BookOrbitProgressSync {
  /** 下载时记在书上的文件指纹；之前下载的书没有，开书时现算。 */
  static readonly HASH_VARIABLE: string = 'opdsDocumentHash';
  private static readonly TEXT_FORMATS: string[] = ['epub', 'txt', 'mobi', 'azw3', 'fb2', 'fbz'];

  private readonly context: Context;
  private readonly serverId: string;
  private readonly channel: BookOrbitProgressChannel;
  private readonly deviceId: string;
  /** 全书进度的口径，开书时定下，这次阅读里取和推用同一份。 */
  private scale: BookOrbitScale = new BookOrbitScale();
  /** 服务器认不出这本书（文件对不上）：这次阅读里不再推。 */
  private unknownBook: boolean = false;
  /** 开书时本机读到的比例；还没开始为 -1。 */
  private openFraction: number = -1;
  /** 取进度的请求成功过（服务器没有进度也算）。 */
  private pulled: boolean = false;
  /** 服务器上的进度；没有为 -1。 */
  private remoteFraction: number = -1;
  /** 服务器更靠后，而用户既没跳过去也没关掉提示：这期间不拿本机靠前的位置盖掉它。 */
  private holdBehind: boolean = false;
  private pushedFraction: number = -1;
  private pushing: Promise<boolean> | null = null;

  private constructor(context: Context, serverId: string, channel: BookOrbitProgressChannel, deviceId: string) {
    this.context = context;
    this.serverId = serverId;
    this.channel = channel;
    this.deviceId = deviceId;
  }

  // 每个书库连接固定一个设备号：KOReader 协议的服务器按它区分设备，取进度时也靠它认出“这是本机自己推的”。
  private static deviceIdOf(serverId: string): string {
    return digestHashHex('MD5', `legado-harmony:${serverId}`).toUpperCase();
  }

  /** 文件指纹，算法见 bookOrbitHashOffsets；文件读不了时返回空串。 */
  static documentHash(path: string): string {
    let file: fs.File | null = null;
    try {
      if (!path || !fs.accessSync(path)) return '';
      const size = fs.statSync(path).size;
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const md = cryptoFramework.createMd('MD5');
      const buffer = new ArrayBuffer(BOOK_ORBIT_HASH_BLOCK);
      for (const offset of bookOrbitHashOffsets(size)) {
        const read = fs.readSync(file.fd, buffer, { offset: offset, length: BOOK_ORBIT_HASH_BLOCK });
        if (read > 0) md.updateSync({ data: new Uint8Array(buffer.slice(0, read)) });
      }
      const digest = md.digestSync().data;
      let hex = '';
      for (let i = 0; i < digest.length; i++) hex += (digest[i] < 16 ? '0' : '') + digest[i].toString(16);
      return hex;
    } catch (error) {
      console.warn('[BookOrbit] 计算文件指纹失败:', OpdsError.message(error as Object));
      return '';
    } finally {
      if (file) {
        try { fs.closeSync(file); } catch (_) {}
      }
    }
  }

  /** 和这本书同步进度的书库；不是这类书库下载的文字类图书、没开同步时为空。 */
  private static async serversOf(context: Context, book: Book): Promise<OpdsServerConfig[]> {
    if (!book || book.getVariable('storageKind') !== 'opds') return [];
    const serverId = book.getVariable('opdsServerId') || '';
    const format = (book.getVariable('localFormat') || '').toLowerCase();
    if (!serverId || BookOrbitProgressSync.TEXT_FORMATS.indexOf(format) < 0) return [];
    return bookOrbitSyncServers(await OpdsSettingsStore.loadServers(context), serverId,
      book.getVariable('opdsAcquisitionUrl') || '');
  }

  /**
   * 开书时确认这本书的全书进度按什么口径算，并记进 BookContentProgress：和书库同步的书按内容多少折算
   * （与书库一致），应用里各处显示的百分比也跟着用它；关了同步的书改回各章等权。
   * 登录过期、连不上书库不影响口径，免得同一本书的百分比来回变。
   */
  static async prepareScale(context: Context, book: Book, chapters: BookChapter[]): Promise<BookOrbitScale> {
    const scale = new BookOrbitScale();
    scale.chapterCount = chapters.length;
    if (chapters.length === 0) return scale;
    // 要在第一个 await 之前取：读者一翻页，刚下载的书也算读过了。
    const readBefore = Book.hasStartedReading(book);
    try {
      const saved = book ? book.getVariable(BookContentProgress.VARIABLE_KEY) : '';
      scale.covered = (await BookOrbitProgressSync.serversOf(context, book)).length > 0;
      if (!scale.covered) {
        scale.changed = !!saved;
        if (scale.changed) BookContentProgress.remember(book.bookUrl, []);
        return scale;
      }
      // 刚下载、本机还没读过的书，本机旧版没推过，书库里的进度都是别处读到的，不能当成旧版的忽略掉。
      scale.first = !saved && readBefore;
      if (scale.first) scale.weights = await BookOrbitProgressSync.wordCounts(book, chapters.length);
      scale.starts = await BookOrbitProgressSync.chapterStarts(book, chapters);
      BookContentProgress.remember(book.bookUrl, scale.starts);
      scale.changed = true;
    } catch (error) {
      console.warn('[BookOrbit] 确认进度口径失败:', OpdsError.message(error as Object));
    }
    return scale;
  }

  // 由文件拆出来的书按各章所在文件的大小折算，和书库的网页阅读器相同；没有来源文件的（TXT）按字数。
  private static async chapterStarts(book: Book, chapters: BookChapter[]): Promise<number[]> {
    const segments: string[][][] = [];
    let located = true;
    for (const chapter of chapters) {
      const parts: string[][] = [];
      for (const segment of EpubChapterPlanner.decodeSegments(chapter.variable)) {
        parts.push([segment.path, segment.startId]);
      }
      if (parts.length === 0) located = false;
      segments.push(parts);
    }
    const extractRoot = book.getVariable('localExtractRoot') || '';
    if (located && extractRoot) {
      const starts = await EpubContentScaleTask.read(extractRoot, segments);
      if (BookContentScale.usable(starts, chapters.length)) return starts;
    }
    return BookContentScale.fromWeights(await BookOrbitProgressSync.wordCounts(book, chapters.length));
  }

  private static async wordCounts(book: Book, chapterCount: number): Promise<number[]> {
    const weights = ChapterWordCounts.weights(book.bookUrl, chapterCount);
    if (weights.length > 0) return weights;
    await AppDatabase.getInstance().getBookChapterCacheDateMap(book.bookUrl);
    return ChapterWordCounts.weights(book.bookUrl, chapterCount);
  }

  /** 这本书要不要同步；不用同步（不是这类书库的书、没开同步、缺账号或文件）时返回 null。 */
  static async open(context: Context, book: Book, scale: BookOrbitScale): Promise<BookOrbitProgressSync | null> {
    try {
      for (const server of await BookOrbitProgressSync.serversOf(context, book)) {
        const session = await BookOrbitProgressSync.openWith(context, book, server);
        if (!session) continue;
        session.scale = scale;
        return session;
      }
      return null;
    } catch (error) {
      console.warn('[BookOrbit] 准备进度同步失败:', OpdsError.message(error as Object));
      return null;
    }
  }

  /** 用这个书库的账号给这本书建同步会话；缺账号、登录过期或认不出文件时返回 null。 */
  private static async openWith(context: Context, book: Book,
    server: OpdsServerConfig): Promise<BookOrbitProgressSync | null> {
    const deviceId = BookOrbitProgressSync.deviceIdOf(server.id);
    if (opdsUsesWebLogin(server)) {
      // 登录过期了就不同步，也不在读书时打扰；书库列表上会标出来。
      const fileId = bookOrbitFileId(book.getVariable('opdsAcquisitionUrl') || '');
      const session = BookOrbitSession.of(server, await OpdsSecretStore.password(context, server.id));
      if (!fileId || !session.loggedIn()) return null;
      return new BookOrbitProgressSync(context, server.id,
        new BookOrbitWebChannel(session, bookOrbitProgressUrl(server.baseUrl, fileId)), deviceId);
    }
    const username = server.syncUsername || server.username;
    const password = await OpdsSecretStore.password(context,
      server.syncUsername ? OpdsSettingsStore.syncSecretId(server.id) : server.id);
    if (!username || !password) return null;
    const document = book.getVariable(BookOrbitProgressSync.HASH_VARIABLE) ||
      BookOrbitProgressSync.documentHash(book.getVariable('localFilePath') || '');
    if (!document) return null;
    return new BookOrbitProgressSync(context, server.id,
      new BookOrbitKosyncChannel(new BookOrbitSyncClient(server.baseUrl, username, password), document,
        BookOrbitProgressSync.deviceName(), deviceId), deviceId);
  }

  /** 推给书库的章内位置：页码取当前页的中间（见 bookOrbitPageRatio），滚动阅读取正文位置。 */
  static pageRatio(context: ReaderInfoBarContext): number {
    if (context.frontPage) return 0;
    if (context.chapterProgressRatio >= 0) return Math.min(1, context.chapterProgressRatio);
    if (context.pageCountPending) return 0;
    return bookOrbitPageRatio(context.pageIndex, context.doublePage ? 2 : 1, Math.max(1, context.pageCount),
      context.chapterIndex >= context.chapterCount - 1);
  }

  /** 章序 + 章内比例换成推给书库、和书库进度比较的全书比例。 */
  fractionAt(chapterIndex: number, chapterRatio: number): number {
    return bookOrbitFraction(chapterIndex, chapterRatio, this.scale.chapterCount, this.scale.starts);
  }

  /** 书库的全书比例在本机目录里的位置。 */
  positionOf(fraction: number): BookContentPosition {
    return bookOrbitPosition(fraction, this.scale.chapterCount, this.scale.starts);
  }

  /**
   * 开书：记下本机位置并取服务器进度。别的设备读得更靠后时返回它，由阅读页提示；否则返回 null。
   * chapterRatio 是推给书库的章内位置，pageEndRatio 是同一页的页尾（只用来认旧版推的进度）。
   */
  async begin(chapterIndex: number, chapterRatio: number,
    pageEndRatio: number): Promise<BookOrbitRemoteProgress | null> {
    this.openFraction = this.fractionAt(chapterIndex, chapterRatio);
    const remote = await this.pull();
    // 书库记了设备号、又不是本机的（本机的 pull 返回 null），是别的设备读到的，也不用认。
    if (this.scale.first && !remote?.deviceId && bookOrbitIsLegacyPush(this.remoteFraction, chapterIndex, pageEndRatio,
      this.scale.chapterCount, this.scale.weights)) {
      // 当作书库里还没有进度：合书时不管翻没翻页都会按现在的口径重推一次。
      this.remoteFraction = -1;
      return null;
    }
    if (!remote || !bookOrbitIsAhead(remote.fraction, this.openFraction, this.scale.chapterCount,
      this.scale.starts)) return null;
    this.holdBehind = true;
    return remote;
  }

  /** 提示里那个更靠后的进度；已经处理过（跳过去或关掉）时为 -1。 */
  pendingFraction(): number {
    return this.holdBehind ? this.remoteFraction : -1;
  }

  /** 用户跳到了服务器的位置，或者明确关掉了提示：之后照常推本机进度。 */
  release(): void {
    this.holdBehind = false;
  }

  /**
   * 合书或退到后台：位置动过就推；没动但服务器上还没有进度、或落在本机后面，也推一次。
   * 提示出过而用户没理会时，本机还在服务器进度之前就不推，下次开书照样提示。
   */
  async finish(localFraction: number): Promise<void> {
    if (this.openFraction < 0 || !(localFraction >= 0)) return;
    const moved = this.moved(localFraction, this.openFraction);
    const ahead = this.pulled && localFraction > this.remoteFraction &&
      (this.remoteFraction < 0 || this.moved(localFraction, this.remoteFraction));
    if (!moved && !ahead) return;
    if (this.holdBehind && localFraction <= this.remoteFraction) return;
    await this.push(localFraction);
  }

  private moved(fraction: number, other: number): boolean {
    return bookOrbitMoved(fraction, other, this.scale.chapterCount, this.scale.starts);
  }

  // 服务器上别的设备留下的进度；没有、认不出这本书、是本机自己推的或请求失败时返回 null。
  private async pull(): Promise<BookOrbitRemoteProgress | null> {
    try {
      const remote = await this.channel.pull();
      this.pulled = true;
      if (!remote.found) return null;
      this.remoteFraction = remote.fraction;
      this.touch();
      return remote.deviceId === this.deviceId ? null : remote;
    } catch (error) {
      console.warn('[BookOrbit] 取阅读进度失败:', OpdsError.message(error as Object));
      return null;
    }
  }

  // 把本机进度推上去；和上次推的一样时不重复发。
  private async push(fraction: number): Promise<boolean> {
    if (this.unknownBook || !(fraction >= 0)) return false;
    if (this.pushing) await this.pushing;
    if (Math.abs(fraction - this.pushedFraction) < 0.000001) return true;
    this.pushing = this.pushNow(fraction);
    try {
      return await this.pushing;
    } finally {
      this.pushing = null;
    }
  }

  private async pushNow(fraction: number): Promise<boolean> {
    try {
      await this.channel.push(fraction);
      this.pushedFraction = fraction;
      if (fraction > this.remoteFraction) this.holdBehind = false;
      this.remoteFraction = fraction;
      this.touch();
      return true;
    } catch (error) {
      if (error instanceof OpdsError && error.code === 'not-found') this.unknownBook = true;
      console.warn('[BookOrbit] 推阅读进度失败:', OpdsError.message(error as Object));
      return false;
    }
  }

  private touch(): void {
    OpdsSettingsStore.markSynced(this.context, this.serverId, Date.now()).catch((): void => {});
  }

  private static deviceName(): string {
    try {
      return deviceInfo.marketName || deviceInfo.productModel || 'HarmonyOS';
    } catch (_) {
      return 'HarmonyOS';
    }
  }
}
