import { WebParseSettingsStore } from '../utils/WebParseSettingsStore';
import { Context } from '@kit.AbilityKit';
import { bundleManager } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { connection } from '@kit.NetworkKit';
import deviceInfo from '@ohos.deviceInfo';
import display from '@ohos.display';
import { AccountCommerceApi } from './AccountCommerceApi';
import { AccountApiError } from './AccountCommerceModels';
import { AccountSessionStore } from './AccountSessionStore';
import { ReadStatsCloudSync } from './ReadStatsCloudSync';
import { readStatsTracker } from '../core/stats/ReadStatsTracker';
import { ReadStatsDevice } from '../core/stats/ReadStatsDevice';
import {
  CloudSyncAcknowledgement,
  CloudSyncChange,
  CloudSyncExchangeRequest,
  CloudSyncExchangeResponse,
  CloudSyncHistoryList,
  CloudSyncOperation
} from './CloudSyncModels';
import { SyncPreferenceBaseline } from './SyncPreferenceBaseline';
import { InstallState } from '../utils/InstallState';
import { SettingsHistoryEntry, SettingsHistoryStore } from './SettingsHistoryStore';
import { canonicalJson } from './CanonicalJson';
import { CloudSyncSettings, CloudSyncSettingsStore } from './CloudSyncSettingsStore';
import { CloudSyncIssue, CloudSyncIssueStore } from './CloudSyncIssueStore';
import { CloudSyncChangeSnapshot, CloudSyncChangeTracker } from './CloudSyncChangeTracker';
import {
  CloudSyncEntityState,
  CloudSyncLocalState,
  CloudSyncStateStore
} from './CloudSyncStateStore';
import { AppDatabase } from '../model/data/AppDatabase';
import { BookAnnotation } from '../model/reader/BookAnnotation';
import { BookMark, BookMarkRules } from '../model/book/BookMark';
import { BookMarkService } from '../core/mark/BookMarkService';
import { ReadWorkMergeStore } from '../utils/ReadWorkMergeStore';
import { ReadWorkMergeState, ReadWorkMergeSync } from '../core/stats/ReadWorkMergeSync';
import { Book, BookGroup, BookInfoRule, BookTypeSupport, BookListRule, BookSource, Bookmark, ContentRule, ExploreRule, ReadConfig, SearchRule, TocRule } from '@legado/sourceengine';
import { ReaderReplaceBookState } from '../core/reader/ReaderReplaceBookState';
import { ReaderSettingsStore } from '../utils/ReaderSettingsStore';
import { jsonbSafeJson } from '../utils/JsonbSafeText';
import { ReaderPreferencesSync, ReaderPreferencesSyncPayload } from './ReaderPreferencesSync';
import { ReaderDeviceLayout, ReaderDeviceLayouts } from '../core/reader/ReaderDeviceLayout';
import { DeviceLayoutService } from './DeviceLayoutService';
import { DeviceLayoutStore } from './DeviceLayoutStore';
import {
  ReaderReplaceBookKind,
  ReaderReplaceRule,
  ReaderReplaceRuleStore
} from '../utils/ReaderReplaceRuleStore';
import { AppThemeSettings, AppThemeSettingsStore } from '../utils/AppThemeSettingsStore';
import { AppThemeModeStore } from '../utils/AppThemeModeStore';
import {
  BookshelfDisplaySettings,
  BookshelfDisplaySettingsStore
} from '../utils/BookshelfDisplaySettingsStore';
import {
  SearchExploreSettingsStore
} from '../utils/SearchExploreSettingsStore';
import {
  CustomThemeScheme,
  CustomThemeSchemeStore
} from '../utils/CustomThemeSchemeStore';
import { BookIdentity } from '../utils/BookIdentity';
import { CloudSyncHashTask } from './CloudSyncHashTask';
import { LocalBookService } from '../core/book/LocalBookService';
import { PlatformInfo } from '../platform/PlatformInfo';

class BookshelfSyncPayload {
  bookUrl: string = '';
  tocUrl: string = '';
  origin: string = '';
  originName: string = '';
  name: string = '';
  author: string = '';
  kind: string = '';
  status: string = '';
  customTag: string = '';
  coverUrl: string = '';
  customCoverUrl: string = '';
  intro: string = '';
  customIntro: string = '';
  charset: string = '';
  type: number = 0;
  /**
   * 视频（短剧）没有 type 位，只靠书籍变量里的 tab=video 认出来，而书籍变量整体不上云。
   * 这里单独带上这一项；旧版本上传的记录没有这个字段，缺省时不动本机的书籍变量。
   */
  mediaTab?: string;
  groupName: string = '';
  isPinned: boolean = false;
  latestChapterTitle: string = '';
  updateTime: string = '';
  latestChapterTime: number = 0;
  confirmedChapterUpdateTime: number = 0;
  totalChapterNum: number = 0;
  wordCount: string = '';
  canUpdate: boolean = true;
  order: number = 0;
  originOrder: number = 0;
  readConfig: ReadConfig | null = null;
  shelfModifiedTime: number = 0;
}

class ReadingProgressSyncPayload {
  bookUrl: string = '';
  origin: string = '';
  /** Only populated for local books; device-specific local:// URLs stay local. */
  localContentHash: string = '';
  chapterTitle: string = '';
  chapterIndex: number = 0;
  chapterPos: number = 0;
  updatedAt: number = 0;
}

class BookGroupSyncPayload {
  name: string = '';
  order: number = 0;
  show: boolean = true;
  enableRefresh: boolean = true;
  /** 旧版本上传的记录没有这个字段，缺省时保留本机的置顶状态。 */
  pinned?: boolean;
}

class BookmarkSyncPayload {
  bookUrl: string = '';
  bookName: string = '';
  bookAuthor: string = '';
  chapterIndex: number = 0;
  chapterName: string = '';
  pageIndex: number = 0;
  startPos: number = 0;
  endPos: number = 0;
  content: string = '';
  createTime: number = 0;
}

/** 正文划线与笔记；同一本书同一创建时间就是同一条（见 annotationKey）。 */
class BookAnnotationSyncPayload {
  bookUrl: string = '';
  bookName: string = '';
  chapterIndex: number = 0;
  chapterName: string = '';
  start: number = 0;
  end: number = 0;
  quote: string = '';
  prefix: string = '';
  suffix: string = '';
  color: string = '';
  style: string = '';
  note: string = '';
  /** 旧版客户端没有这个字段，读到 undefined 按不是摘录处理。 */
  excerpt: boolean = false;
  createTime: number = 0;
  updateTime: number = 0;
}

/** 书籍标记；按作品键识别（见 BookIdentity.markKeyOf），本地书不带本机路径。 */
class BookMarkSyncPayload {
  workKey: string = '';
  bookName: string = '';
  author: string = '';
  bookUrl: string = '';
  origin: string = '';
  originName: string = '';
  coverUrl: string = '';
  bookType: number = 0;
  rating: number = 0;
  status: number = 0;
  categories: string[] = [];
  review: string = '';
  createTime: number = 0;
  updateTime: number = 0;
  finishTime: number = 0;
}

class BookSourceSyncPayload {
  bookSourceUrl: string = '';
  bookSourceName: string = '';
  bookSourceType: number = 0;
  bookSourceGroup: string = '';
  bookSourceComment: string = '';
  loginUrl: string = '';
  loginUi: string = '';
  loginCheckJs: string = '';
  loginHeader: string = '';
  bookUrlPattern: string = '';
  searchUrl: string = '';
  exploreUrl: string = '';
  jsLib: string = '';
  header: string = '';
  bookListRule: BookListRule = new BookListRule();
  searchRule: SearchRule = new SearchRule();
  exploreRule: ExploreRule = new ExploreRule();
  bookInfoRule: BookInfoRule = new BookInfoRule();
  tocRule: TocRule = new TocRule();
  contentRule: ContentRule = new ContentRule();
  variableComment: string = '';
  respondTime: number = 180000;
  customOrder: number = 0;
  customButton: boolean = false;
  eventListener: boolean = false;
  isPinned: boolean = false;
  enabled: boolean = true;
  enabledExplore: boolean = true;
  isLocked: boolean = false;
  weight: number = 0;
  concurrentRate: string = '';
  enabledCookieJar: boolean = true;
}

class AppearanceModeSyncPayload {
  mode: string = 'system';
}

class SearchPreferencesSyncPayload {
  showResultCover: boolean = true;
  showResultCoverBackground: boolean = true;
  useBookshelfCoverGallery: boolean = false;
  showResultTags: boolean = true;
  aggregateSearchResults: boolean = true;
  promptAddToShelfOnBack: boolean = true;
  exactSearch: boolean = false;
  exactSearchMatchAuthor: boolean = true;
  showSearchProgress: boolean = true;
  simpTradSearch: boolean = true;
}

class CustomThemeSchemesSyncPayload {
  schemes: CustomThemeScheme[] = [];
}

class LocalSyncEntity {
  entityType: string = '';
  entityId: string = '';
  payloadJson: string = '';
  contentHash: string = '';
  localKey: string = '';
  /** 给用户看的名称（书源名、书名等），只用于同步问题记录。 */
  label: string = '';
}

/** One upsert left out of an exchange because the server refused the request as too large. */
class OversizedSyncItem {
  operation: CloudSyncOperation;
  entity: LocalSyncEntity;
  bytes: number;
  message: string;
  /** True when the limit is unknown and this is only the largest item of the batch. */
  guessed: boolean;

  constructor(operation: CloudSyncOperation, entity: LocalSyncEntity, bytes: number, message: string,
    guessed: boolean) {
    this.operation = operation;
    this.entity = entity;
    this.bytes = bytes;
    this.message = message;
    this.guessed = guessed;
  }
}

export class CloudSyncRunResult {
  skipped: number = 0;
  warning: string = '';
  uploaded: number = 0;
  downloaded: number = 0;
  conflicts: number = 0;
}

export class CloudSyncCoordinator {
  /** 见 identity()。 */
  private static identityMemo: Map<string, string> = new Map<string, string>();
  private static textEncoder: util.TextEncoder = new util.TextEncoder();
  /** 见 applyChanges：应用一页远端变更期间攒着界面通知。 */
  private static notifyBatchDepth: number = 0;
  private static pendingSourceNotify: boolean = false;
  private static pendingMarkNotify: boolean = false;
  static readonly TRIGGER_CHANGE: string = 'change';
  static readonly TRIGGER_FOREGROUND: string = 'foreground';
  static readonly TRIGGER_BACKGROUND: string = 'background';

  private static running: Promise<CloudSyncRunResult> | null = null;
  private static baselineCapture: Promise<void> | null = null;
  private static lastSyncAttemptAt: number = 0;
  // A full exchange registers the device and checks all enabled scopes. Keep its
  // clock separate so frequent statistics uploads cannot postpone remote pulls.
  private static lastFullSyncAt: number = 0;
  private static lastFullSyncUserId: string = '';
  private static lastFullSyncToken: string = '';
  private static lastFullSyncDeviceId: string = '';
  private static deferredAutomaticTimer: number = -1;
  private static readonly AUTOMATIC_MIN_INTERVAL_MS: number = 15 * 1000;
  private static readonly FOREGROUND_REFRESH_INTERVAL_MS: number = 30 * 60 * 1000;
  private static readonly MAX_BATCH_OPERATIONS: number = 100;
  // A single book-source entity may be up to 512 KiB. Keep enough room for the
  // operation envelope while staying well below the server's 2 MiB request limit.
  private static readonly MAX_BATCH_BYTES: number = 768 * 1024;
  private static readonly MAX_EXCHANGE_PAGES: number = 1000;
  private static readonly MIN_BOOK_SOURCE_LIMIT_BYTES: number = 512 * 1024;
  private static readonly MAX_RATE_LIMIT_RETRIES: number = 3;
  private static protectedLocalBooksDuringSync: number = 0;
  private static protectedLocalBookEntityIdsDuringSync: Set<string> = new Set<string>();
  // 将旧版完整阅读设置回填为仅含字体规则和主题的同步数据。
  private static readerSettingsBackfillPending: boolean = false;
  /**
   * 还没更新的服务端不认识划线这种同步类型，会整批拒收（INVALID_ENTITY_TYPE）。遇到时把划线留在本机待传，
   * 其余数据照常同步，过一段时间再试；这期间也不生成划线的删除操作。
   */
  private static annotationSyncUnsupportedUntil: number = 0;
  private static readonly ANNOTATION_SYNC_RETRY_MS: number = 6 * 60 * 60 * 1000;
  private static readonly ANNOTATION_ENTITY_TYPE: string = 'book_annotation';
  /** 书籍标记比划线更晚加入服务端白名单，处理方式相同。 */
  private static markSyncUnsupportedUntil: number = 0;
  private static readonly MARK_ENTITY_TYPE: string = 'book_mark';
  /** 阅读记录的手动合并关系与“不是同一本”，比书籍标记更晚加入服务端白名单，处理方式相同。 */
  private static mergeSyncUnsupportedUntil: number = 0;
  private static readonly MERGE_ENTITY_TYPE: string = 'read_work_merge';
  /** 各设备排版，最晚加入服务端白名单，处理方式相同。一台设备一项，标识是同步设备号，只有那台设备写它。 */
  private static layoutSyncUnsupportedUntil: number = 0;
  private static readonly LAYOUT_ENTITY_TYPE: string = ReaderDeviceLayouts.ENTITY_TYPE;
  /** 本机那份在云端被删过或对不上版本要再传一次，或者要删的那份在云端又更新了要再删一次。 */
  private static layoutRetryPending: boolean = false;

  static async syncNow(context: Context, conflictPolicy: string = 'cloud'): Promise<CloudSyncRunResult> {
    // An explicit refresh must not be satisfied by an in-flight statistics-only run.
    if (CloudSyncCoordinator.running) {
      try { await CloudSyncCoordinator.running; } catch (e) { /* Explicit retry follows. */ }
    }
    return CloudSyncCoordinator.startSync(context, conflictPolicy, false);
  }

  private static async startSync(context: Context, conflictPolicy: string,
    automatic: boolean): Promise<CloudSyncRunResult> {
    if (CloudSyncCoordinator.running) {
      return await CloudSyncCoordinator.running;
    }
    AppStorage.setOrCreate(CloudSyncSettingsStore.STORAGE_RUNTIME_ACTIVE, true);
    const task = CloudSyncCoordinator.run(context, conflictPolicy === 'local' ? 'local' : 'cloud', automatic);
    CloudSyncCoordinator.running = task;
    CloudSyncCoordinator.lastSyncAttemptAt = Date.now();
    try {
      return await task;
    } finally {
      if (CloudSyncCoordinator.running === task) {
        CloudSyncCoordinator.running = null;
      }
      AppStorage.setOrCreate(CloudSyncSettingsStore.STORAGE_RUNTIME_ACTIVE, false);
    }
  }

  static isRunning(): boolean {
    return CloudSyncCoordinator.running !== null;
  }

  static async needsInitialConflictChoice(context: Context): Promise<boolean> {
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) {
      return false;
    }
    const userId = AccountSessionStore.account().userId;
    const state = await CloudSyncStateStore.load(context, userId);
    if (state.cursor > 0 || Object.keys(state.entities).length > 0) {
      return false;
    }
    const summary = await AccountCommerceApi.fetchSyncSummary(AccountSessionStore.token());
    if (Math.max(0, Math.floor(Number(summary.activeEntityCount) || 0)) <= 0) {
      return false;
    }
    // 新装机书架为空、设置都没改过时，本机没有要保护的数据，不用问，直接从云端恢复。
    return !(await CloudSyncCoordinator.localIsUntouched(context));
  }

  private static readonly PREFERENCE_ENTITY_TYPES: Set<string> = new Set<string>([
    'reader_settings', 'replace_rule', 'theme_settings', 'custom_theme_schemes',
    'appearance_mode', 'bookshelf_display', 'search_preferences'
  ]);

  static isPreferenceEntityType(entityType: string): boolean {
    return CloudSyncCoordinator.PREFERENCE_ENTITY_TYPES.has(entityType);
  }

  /** 新装机第一次启动时（主题恢复之后）记下各项设置的初始摘要，见 SyncPreferenceBaseline。同时来的调用共用一次。 */
  static capturePreferenceBaseline(context: Context): Promise<void> {
    if (!CloudSyncCoordinator.baselineCapture) {
      CloudSyncCoordinator.baselineCapture = CloudSyncCoordinator.runBaselineCapture(context).finally((): void => {
        CloudSyncCoordinator.baselineCapture = null;
      });
    }
    return CloudSyncCoordinator.baselineCapture;
  }

  /**
   * 首次启动选主题用：这次选择只是新装机的起点，不算用户改过设置。change 里变了的设置重新记一次初始摘要，
   * 之后登录第一次同步仍用云端原有的主题和阅读设置，不会被这次的选择盖掉。
   * 之前就改过的设置不动；已经登录（或在 change 途中登录）的按普通改动处理，照常上传。
   */
  static async keepPreferenceBaseline(context: Context, change: () => Promise<void>): Promise<void> {
    let untouched: Set<string> = new Set<string>();
    try {
      await AccountSessionStore.load(context);
      if (!AccountSessionStore.isLoggedIn()) {
        await CloudSyncCoordinator.capturePreferenceBaseline(context);
        untouched = await CloudSyncCoordinator.untouchedPreferenceKeys(context,
          await CloudSyncCoordinator.buildPreferenceEntities(context));
      }
    } catch (e) {
      console.warn('读取新装机设置初始值失败:', e);
    }
    await change();
    if (untouched.size === 0 || AccountSessionStore.isLoggedIn()) return;
    try {
      const hashes = await SyncPreferenceBaseline.load(context);
      for (const entity of await CloudSyncCoordinator.buildPreferenceEntities(context)) {
        const key = CloudSyncStateStore.entityKey(entity.entityType, entity.entityId);
        if (untouched.has(key)) hashes[key] = entity.contentHash;
      }
      await SyncPreferenceBaseline.save(context, hashes);
    } catch (e) {
      console.warn('更新新装机设置初始值失败:', e);
    }
  }

  private static async runBaselineCapture(context: Context): Promise<void> {
    if (await SyncPreferenceBaseline.checked(context)) {
      return;
    }
    const hashes: Record<string, string> = {};
    if (InstallState.neverUpdated()) {
      for (const entity of await CloudSyncCoordinator.buildPreferenceEntities(context)) {
        hashes[CloudSyncStateStore.entityKey(entity.entityType, entity.entityId)] = entity.contentHash;
      }
    }
    await SyncPreferenceBaseline.save(context, hashes);
  }

  /** 内容仍等于新装机初始值的设置项（自安装以来没改过）。 */
  private static async untouchedPreferenceKeys(context: Context,
    entities: LocalSyncEntity[]): Promise<Set<string>> {
    const result = new Set<string>();
    const baseline = await SyncPreferenceBaseline.load(context);
    for (const entity of entities) {
      if (!CloudSyncCoordinator.isPreferenceEntityType(entity.entityType)) continue;
      const key = CloudSyncStateStore.entityKey(entity.entityType, entity.entityId);
      const initial = baseline[key];
      if (initial && initial === entity.contentHash) result.add(key);
    }
    return result;
  }

  private static async localIsUntouched(context: Context): Promise<boolean> {
    const entities = await CloudSyncCoordinator.buildPreferenceEntities(context);
    const untouched = await CloudSyncCoordinator.untouchedPreferenceKeys(context, entities);
    if (untouched.size === 0 || untouched.size < entities.length) {
      return false;
    }
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    return (await db.getAllBooks()).length === 0;
  }

  static async syncAutomatically(context: Context,
    trigger: string = CloudSyncCoordinator.TRIGGER_FOREGROUND): Promise<void> {
    const localChangeTrigger = trigger === CloudSyncCoordinator.TRIGGER_CHANGE;
    const backgroundTrigger = trigger === CloudSyncCoordinator.TRIGGER_BACKGROUND;
    let hasLocalChanges = CloudSyncChangeTracker.hasUnsyncedChanges();
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) {
      return;
    }
    const userId = AccountSessionStore.account().userId;
    const settings = await CloudSyncSettingsStore.load(context, userId);
    if (!settings.enabled || !settings.autoSyncEnabled ||
      (trigger === CloudSyncCoordinator.TRIGGER_FOREGROUND && !settings.foregroundSyncEnabled)) {
      return;
    }
    if (settings.readingDataEnabled) {
      const db = AppDatabase.getInstance();
      await db.initWithContext(context);
      await readStatsTracker.flushAndWait();
      const pending = await db.getPendingReadStats(userId,
        await CloudSyncStateStore.deviceId(context, userId), await db.getReadStatsUploadBoundary());
      hasLocalChanges = hasLocalChanges || pending.length > 0;
    }
    hasLocalChanges = hasLocalChanges || CloudSyncChangeTracker.hasUnsyncedChanges();
    if (CloudSyncCoordinator.running) {
      if (hasLocalChanges) CloudSyncCoordinator.scheduleDeferredAutomaticSync(context, 2000);
      return;
    }
    if ((localChangeTrigger || backgroundTrigger) && !hasLocalChanges) return;
    const now = Date.now();
    const lastRefreshAt = CloudSyncCoordinator.lastFullSyncUserId === userId &&
      CloudSyncCoordinator.lastFullSyncToken === AccountSessionStore.token() ?
      CloudSyncCoordinator.lastFullSyncAt : settings.lastSuccessAt;
    if (trigger === CloudSyncCoordinator.TRIGGER_FOREGROUND && !hasLocalChanges &&
      lastRefreshAt > 0 && now - lastRefreshAt < CloudSyncCoordinator.FOREGROUND_REFRESH_INTERVAL_MS) {
      return;
    }
    if (settings.wifiOnly && !CloudSyncCoordinator.isWifiConnected()) {
      return;
    }
    const throttleRemaining = CloudSyncCoordinator.AUTOMATIC_MIN_INTERVAL_MS -
      (now - CloudSyncCoordinator.lastSyncAttemptAt);
    if (!backgroundTrigger && throttleRemaining > 0) {
      if (localChangeTrigger) {
        CloudSyncCoordinator.scheduleDeferredAutomaticSync(context, throttleRemaining + 100);
      }
      return;
    }
    try {
      await CloudSyncCoordinator.startSync(context, 'cloud', true);
    } catch (error) {
      console.warn('自动同步失败:', error);
    }
  }

  private static scheduleDeferredAutomaticSync(context: Context, delayMs: number): void {
    if (CloudSyncCoordinator.deferredAutomaticTimer >= 0) {
      return;
    }
    CloudSyncCoordinator.deferredAutomaticTimer = setTimeout(() => {
      CloudSyncCoordinator.deferredAutomaticTimer = -1;
      CloudSyncCoordinator.syncAutomatically(
        context, CloudSyncCoordinator.TRIGGER_CHANGE).catch((error: Error) => {
        console.warn('延迟自动同步失败:', error);
      });
    }, Math.max(500, Math.floor(delayMs)));
  }

  /**
   * 服务端不认这台设备在这个账号下的设备号时，要不要换一个新号重新加入。
   * 设备号属于别的账号（同一台设备换了账号登录）：直接换。被移除：移除时说的是“该设备将停止同步”，所以自动同步
   * 不自己加回去，只有用户在这台设备上手动同步才重新加入。
   */
  private static deviceNeedsRenewal(error: Object, automatic: boolean): boolean {
    if (!(error instanceof AccountApiError)) return false;
    if (error.errorCode === 'SYNC_DEVICE_ACCOUNT_MISMATCH') return true;
    return error.errorCode === 'SYNC_DEVICE_REVOKED' && !automatic;
  }

  private static async renewDevice(context: Context, db: AppDatabase, userId: string): Promise<void> {
    const previous = await CloudSyncStateStore.deviceId(context, userId);
    // 先换号，再等正在写的阅读时长落库：之后写进来的都带新号，之前的下面一起挪。
    const next = await ReadStatsDevice.renew(context, userId);
    await readStatsTracker.flushAndWait();
    // 阅读时长按设备号上传。从没上传过的挪到新号下，否则这段时间读的再也传不上去。
    await db.moveUnsyncedReadStats(userId, previous, next);
    await DeviceLayoutStore.deviceRenewed(context, userId, previous);
    console.warn('同步设备号已更换，重新加入同步');
  }

  private static async run(context: Context, conflictPolicy: string,
    automatic: boolean = false, deviceRenewed: boolean = false): Promise<CloudSyncRunResult> {
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) {
      throw new Error('请先登录账号');
    }
    const userId = AccountSessionStore.account().userId;
    const sessionToken = AccountSessionStore.token();
    const settings = await CloudSyncSettingsStore.load(context, userId);
    if (!settings.enabled) {
      throw new Error('请先开启云同步');
    }
    await readStatsTracker.flushAndWait();
    ReadStatsCloudSync.assertSession(userId, sessionToken);
    const changeSnapshot: CloudSyncChangeSnapshot = CloudSyncChangeTracker.snapshot();
    const previousError = settings.status === CloudSyncSettingsStore.STATUS_ERROR || settings.pendingCount > 0;

    const result = new CloudSyncRunResult();
    const issues: CloudSyncIssue[] = [];
    CloudSyncCoordinator.protectedLocalBooksDuringSync = 0;
    CloudSyncCoordinator.protectedLocalBookEntityIdsDuringSync.clear();
    CloudSyncCoordinator.readerSettingsBackfillPending = false;
    CloudSyncCoordinator.layoutRetryPending = false;
    settings.status = CloudSyncSettingsStore.STATUS_SYNCING;
    settings.errorMessage = '';
    await CloudSyncSettingsStore.saveRuntimeState(context, userId, settings.status,
      settings.lastSuccessAt, settings.pendingCount, settings.errorMessage);

    let localEntities: LocalSyncEntity[] = [];
    let batch: CloudSyncOperation[] = [];
    let untouchedKeys: Set<string> = new Set<string>();
    let historyRecordId = '';
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(context);
      const deviceId = await CloudSyncStateStore.deviceId(context, userId);
      const statsOnly = automatic && settings.readingDataEnabled && !previousError &&
        !CloudSyncChangeTracker.hasUnsyncedChanges() &&
        CloudSyncCoordinator.lastFullSyncUserId === userId &&
        CloudSyncCoordinator.lastFullSyncToken === sessionToken &&
        CloudSyncCoordinator.lastFullSyncDeviceId === deviceId &&
        CloudSyncCoordinator.lastFullSyncAt > 0 &&
        Date.now() - CloudSyncCoordinator.lastFullSyncAt < CloudSyncCoordinator.FOREGROUND_REFRESH_INTERVAL_MS;
      if (!statsOnly) {
        const state = await CloudSyncStateStore.load(context, userId);
        localEntities = (await CloudSyncCoordinator.buildLocalEntities(context, db, settings, userId, deviceId))
          .filter((entity: LocalSyncEntity) =>
            CloudSyncCoordinator.scopeAllows(settings, entity.entityType));
        // 首次同步不上传自安装以来没改过的设置，让云端的设置下载下来，无论选的是哪一端为主。
        const initialSync = state.cursor === 0 && Object.keys(state.entities).length === 0;
        untouchedKeys = initialSync ?
          await CloudSyncCoordinator.untouchedPreferenceKeys(context, localEntities) : new Set<string>();
        if (settings.readingPreferencesEnabled) {
          await DeviceLayoutStore.syncStarted(context, userId, state.cursor === 0, initialSync);
        }
        const operations = CloudSyncCoordinator.buildOperations(localEntities, state, settings,
          await DeviceLayoutStore.pendingDeletes(context, userId))
          .filter((operation: CloudSyncOperation) => !untouchedKeys.has(
            CloudSyncStateStore.entityKey(operation.entityType, operation.entityId)));
        settings.pendingCount = operations.length;
        await CloudSyncSettingsStore.saveRuntimeState(context, userId, settings.status,
          settings.lastSuccessAt, settings.pendingCount, settings.errorMessage);

        let remaining = operations.slice();
        let hasMore = true;
        let exchangePages = 0;
        while (remaining.length > 0 || hasMore) {
          ReadStatsCloudSync.assertSession(userId, sessionToken);
          exchangePages++;
          if (exchangePages > CloudSyncCoordinator.MAX_EXCHANGE_PAGES) {
            throw new Error('同步分页次数异常，请稍后重试');
          }
          batch = CloudSyncCoordinator.takeOperationBatch(remaining);
          const cursorBeforeExchange = state.cursor;
          let response: CloudSyncExchangeResponse | null = null;
          while (response === null) {
            const request = await CloudSyncCoordinator.exchangeRequest(
              context, deviceId, state.cursor, batch, conflictPolicy);
            try {
              response = await CloudSyncCoordinator.exchangeSyncWithRetry(request, userId, sessionToken);
            } catch (error) {
              // 拒收信息不说是哪种类型。按加入白名单的先后，从最新的各设备排版、合并关系、标记到划线依次去掉重试。
              const rejectedType = CloudSyncCoordinator.rejectedOptionalType(error as Object, batch);
              if (rejectedType) {
                const retryAt = Date.now() + CloudSyncCoordinator.ANNOTATION_SYNC_RETRY_MS;
                if (rejectedType === CloudSyncCoordinator.LAYOUT_ENTITY_TYPE) {
                  CloudSyncCoordinator.layoutSyncUnsupportedUntil = retryAt;
                } else if (rejectedType === CloudSyncCoordinator.MERGE_ENTITY_TYPE) {
                  CloudSyncCoordinator.mergeSyncUnsupportedUntil = retryAt;
                } else if (rejectedType === CloudSyncCoordinator.MARK_ENTITY_TYPE) {
                  CloudSyncCoordinator.markSyncUnsupportedUntil = retryAt;
                } else {
                  CloudSyncCoordinator.annotationSyncUnsupportedUntil = retryAt;
                }
                const isRejected = (operation: CloudSyncOperation): boolean => operation.entityType === rejectedType;
                batch = batch.filter((operation: CloudSyncOperation) => !isRejected(operation));
                remaining = remaining.filter((operation: CloudSyncOperation) => !isRejected(operation));
                console.warn(`同步服务暂不支持${CloudSyncCoordinator.entityTypeLabel(rejectedType)}，留在本机稍后再传`);
                continue;
              }
              // The server rejects the whole request for one oversized item. Leave that item out
              // (it stays pending locally) and resend the rest instead of failing the whole sync.
              const oversized = CloudSyncCoordinator.oversizedItemsOf(error as Object, batch, localEntities);
              if (oversized.length === 0) throw error as Error;
              for (const item of oversized) {
                const issue = CloudSyncCoordinator.oversizedIssue(item.entity, item.bytes, item.message, item.guessed);
                issues.push(issue);
                result.skipped++;
                result.warning = issue.title;
              }
              batch = batch.filter((operation: CloudSyncOperation) =>
                !oversized.some((item: OversizedSyncItem) => item.operation === operation));
            }
          }
          ReadStatsCloudSync.assertSession(userId, sessionToken);
          CloudSyncCoordinator.validateResponse(response);
          const operationMap = CloudSyncCoordinator.operationEntityMap(batch, localEntities);
          for (const ack of response.acknowledgements || []) {
            if (ack.error) {
              result.skipped++;
              result.warning = ack.error.message;
              issues.push(CloudSyncCoordinator.rejectionIssue(ack, operationMap[ack.opId]));
            }
          }
          try {
            historyRecordId = await CloudSyncCoordinator.keepSettingsBeforeApply(context, response, operationMap,
              localEntities, state, deviceId, settings, untouchedKeys, historyRecordId);
          } catch (error) {
            console.warn('保存设置历史失败:', error);
          }
          CloudSyncChangeTracker.beginRemoteApply();
          try {
            result.conflicts += await CloudSyncCoordinator.applyAcknowledgements(
              context, db, response.acknowledgements || [], operationMap, state, deviceId);
            result.downloaded += await CloudSyncCoordinator.applyChanges(
              context, db, response.changes || [], state, deviceId, settings);
          } finally {
            CloudSyncChangeTracker.endRemoteApply();
          }
          if (CloudSyncCoordinator.readerSettingsBackfillPending) {
            CloudSyncCoordinator.readerSettingsBackfillPending = false;
            // The run snapshot was captured before this revision, so markSynced
            // below cannot consume it. A following automatic/foreground sync
            // will therefore backfill the versioned reader-settings payload.
            CloudSyncChangeTracker.markPreferenceChanged();
          }
          if (CloudSyncCoordinator.layoutRetryPending) {
            CloudSyncCoordinator.layoutRetryPending = false;
            CloudSyncChangeTracker.markPreferenceChanged();
          }
          if (CloudSyncCoordinator.protectedLocalBooksDuringSync > 0) {
            CloudSyncCoordinator.protectedLocalBooksDuringSync = 0;
            // Keep the locally re-added shelf item pending after markSynced(changeSnapshot).
            CloudSyncChangeTracker.markDataChanged();
          }
          result.uploaded += (response.acknowledgements || []).filter(
            (ack: CloudSyncAcknowledgement) => ack.accepted).length;
          const nextCursor = Math.max(state.cursor, Math.floor(Number(response.nextCursor) || 0));
          if (response.hasMore === true && batch.length === 0 && nextCursor <= cursorBeforeExchange) {
            throw new Error('服务端同步游标未推进，请稍后重试');
          }
          state.cursor = nextCursor;
          await CloudSyncStateStore.save(context, userId, state);
          hasMore = response.hasMore === true;
          if (batch.length === 0 && !hasMore) {
            break;
          }
        }
        if (settings.readingDataEnabled) {
          await CloudSyncCoordinator.dropMergeOrphans(context);
        }
        if (settings.readingPreferencesEnabled) {
          await DeviceLayoutStore.syncFinished(context, userId, deviceId);
        }
        // 云端没有、本次又没上传的设置项留到下一次同步上传。
        // 本轮开始时的变更快照不含这次标记，结束时 markSynced 不会把它清掉。
        if (Array.from(untouchedKeys).some((key: string) => !state.entities[key])) {
          CloudSyncChangeTracker.markPreferenceChanged();
          CloudSyncChangeTracker.markApplicationPreferenceChanged();
        }
      }
      const generalDownloaded = result.downloaded;
      if (settings.readingDataEnabled) {
        const stats = await ReadStatsCloudSync.run(db, userId, deviceId, sessionToken, !automatic);
        result.uploaded += stats.uploaded;
        result.downloaded += stats.downloaded;
      }
      ReadStatsCloudSync.assertSession(userId, sessionToken);
      // Skipped items (oversized or rejected) stay pending, but everything else did sync.
      settings.status = result.skipped > 0 ? CloudSyncSettingsStore.STATUS_PARTIAL : CloudSyncSettingsStore.STATUS_SYNCED;
      settings.lastSuccessAt = Date.now();
      settings.pendingCount = result.skipped;
      settings.errorMessage = result.skipped > 1 ? `${result.skipped} 项未能上传，详见同步问题` : result.warning;
      await CloudSyncSettingsStore.saveRuntimeState(context, userId, settings.status,
        settings.lastSuccessAt, settings.pendingCount, settings.errorMessage);
      await CloudSyncCoordinator.recordIssues(context, userId, issues);
      if (!statsOnly) {
        CloudSyncChangeTracker.markSynced(changeSnapshot);
        if (result.skipped === 0) {
          CloudSyncCoordinator.lastFullSyncUserId = userId;
          CloudSyncCoordinator.lastFullSyncToken = sessionToken;
          CloudSyncCoordinator.lastFullSyncDeviceId = deviceId;
          CloudSyncCoordinator.lastFullSyncAt = Date.now();
        }
      }
      if (generalDownloaded > 0) {
        AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      }
      return result;
    } catch (error) {
      if (!deviceRenewed && CloudSyncCoordinator.deviceNeedsRenewal(error as Object, automatic) &&
        AccountSessionStore.isLoggedIn() && AccountSessionStore.account().userId === userId &&
        AccountSessionStore.token() === sessionToken) {
        let renewed = false;
        try {
          const db = AppDatabase.getInstance();
          await db.initWithContext(context);
          await CloudSyncCoordinator.renewDevice(context, db, userId);
          renewed = true;
        } catch (renewError) {
          console.warn('更换同步设备号失败:', renewError);
        }
        // 设备是在每次交换一开始登记的，被拒时这一轮什么都没有应用，整轮重来即可；只重来一次。
        if (renewed) return await CloudSyncCoordinator.run(context, conflictPolicy, automatic, true);
      }
      settings.status = CloudSyncSettingsStore.STATUS_ERROR;
      settings.errorMessage = error instanceof AccountApiError && error.errorCode === 'SYNC_DEVICE_REVOKED' ?
        '这台设备已被移出同步设备，手动同步一次即可重新加入' :
        (error instanceof Error ? error.message : String(error));
      await CloudSyncSettingsStore.saveRuntimeState(context, userId, settings.status,
        settings.lastSuccessAt, settings.pendingCount, settings.errorMessage);
      // Items rejected on earlier pages are still worth reporting alongside the failure itself.
      const message = settings.errorMessage || '同步失败';
      issues.push(CloudSyncIssueStore.create(CloudSyncIssueStore.KIND_SYNC, `sync:${message}`, '同步失败', message));
      await CloudSyncCoordinator.recordIssues(context, userId, issues);
      throw new Error(message);
    } finally {
      // A protected tombstone can arrive on a later exchange page. Retain the entity identities
      // until every page in this run has been applied, then avoid leaking them into the next run.
      CloudSyncCoordinator.protectedLocalBookEntityIdsDuringSync.clear();
    }
  }

  /**
   * 这一页同步结果要替换本机设置前，把本机原来的那份存进设置历史。内容相同的不存；首次同步里自安装以来
   * 没改过的设置（skipKeys）也不存，那只是默认值。同一次同步的各页存进同一条记录，返回记录 ID。
   */
  private static async keepSettingsBeforeApply(
    context: Context,
    response: CloudSyncExchangeResponse,
    operationMap: Record<string, LocalSyncEntity>,
    localEntities: LocalSyncEntity[],
    state: CloudSyncLocalState,
    deviceId: string,
    settings: CloudSyncSettings,
    skipKeys: Set<string>,
    recordId: string
  ): Promise<string> {
    const local = new Map<string, LocalSyncEntity>();
    for (const entity of localEntities) {
      if (CloudSyncCoordinator.isPreferenceEntityType(entity.entityType)) {
        local.set(CloudSyncStateStore.entityKey(entity.entityType, entity.entityId), entity);
      }
    }
    const entries: SettingsHistoryEntry[] = [];
    const seen = new Set<string>();
    let sourceDeviceId = '';
    const consider = (entityType: string, entityId: string, incoming: Object | null, fromDevice: string) => {
      if (!CloudSyncCoordinator.isPreferenceEntityType(entityType) ||
        !CloudSyncCoordinator.scopeAllows(settings, entityType)) {
        return;
      }
      const key = CloudSyncStateStore.entityKey(entityType, entityId);
      if (seen.has(key) || skipKeys.has(key)) return;
      seen.add(key);
      const current = local.get(key);
      const currentJson = current ? current.payloadJson : '';
      if (!currentJson && !incoming) return;
      if (currentJson && incoming &&
        canonicalJson(JSON.parse(currentJson) as Object) === canonicalJson(incoming)) {
        return;
      }
      if (!sourceDeviceId && fromDevice) sourceDeviceId = fromDevice;
      const entry = new SettingsHistoryEntry();
      entry.entityType = entityType;
      entry.entityId = entityId;
      entry.payloadJson = currentJson;
      entries.push(entry);
    };
    for (const ack of response.acknowledgements || []) {
      if (ack.accepted || ack.error) continue;
      const operation = operationMap[ack.opId];
      if (!operation) continue;
      const conflict = ack.conflict;
      consider(operation.entityType, operation.entityId,
        conflict && conflict.deleted !== true ? conflict.payload : null, '');
    }
    for (const change of response.changes || []) {
      const entityState = state.entities[CloudSyncStateStore.entityKey(change.entityType, change.entityId)];
      const knownRevision = entityState ? entityState.revision : 0;
      if (change.revision < knownRevision ||
        (change.deviceId === deviceId && change.revision === knownRevision)) {
        continue;
      }
      consider(change.entityType, change.entityId,
        change.operation === 'delete' ? null : change.payload, change.deviceId);
    }
    if (entries.length === 0) {
      return recordId;
    }
    // 本机发起的云端恢复写回时，云端记的写入设备就是本机。
    const reason = sourceDeviceId && sourceDeviceId === deviceId ?
      SettingsHistoryStore.REASON_RESTORE : SettingsHistoryStore.REASON_SYNC;
    return SettingsHistoryStore.append(context, recordId, reason, sourceDeviceId, entries);
  }

  /**
   * 把本机设置历史里选中的项恢复到本机。恢复前先把当前设置存一条，恢复错了还能换回来。
   * 恢复后的设置作为本机修改等待上传；调用方随后以“本地为主”同步，让其他设备也换回来。
   */
  static async restoreLocalSettings(context: Context, recordId: string, keys: string[]): Promise<number> {
    if (CloudSyncCoordinator.running) {
      try { await CloudSyncCoordinator.running; } catch (e) { /* 恢复不依赖这次同步的结果。 */ }
    }
    const wanted = new Set<string>(keys);
    const entries = (await SettingsHistoryStore.entries(context, recordId)).filter((entry: SettingsHistoryEntry) =>
      wanted.has(CloudSyncStateStore.entityKey(entry.entityType, entry.entityId)));
    if (entries.length === 0) {
      return 0;
    }
    const deviceId = await CloudSyncStateStore.deviceId(context,
      AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '');
    const current = new Map<string, LocalSyncEntity>();
    for (const entity of await CloudSyncCoordinator.buildPreferenceEntities(context)) {
      current.set(CloudSyncStateStore.entityKey(entity.entityType, entity.entityId), entity);
    }
    const before: SettingsHistoryEntry[] = entries.map((entry: SettingsHistoryEntry) => {
      const existing = current.get(CloudSyncStateStore.entityKey(entry.entityType, entry.entityId));
      const kept = new SettingsHistoryEntry();
      kept.entityType = entry.entityType;
      kept.entityId = entry.entityId;
      kept.payloadJson = existing ? existing.payloadJson : '';
      return kept;
    });
    await SettingsHistoryStore.append(context, '', SettingsHistoryStore.REASON_RESTORE, deviceId, before);
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    // 不放进 beginRemoteApply：这些写入要作为本机修改上传。状态用临时对象，免得把它们记成已同步。
    const scratch = new CloudSyncLocalState();
    for (const entry of entries) {
      if (entry.payloadJson) {
        await CloudSyncCoordinator.applyEntity(context, db, entry.entityType, entry.entityId, 0, 'upsert',
          JSON.parse(entry.payloadJson) as Object, scratch, deviceId);
      } else {
        await CloudSyncCoordinator.applyDelete(context, db, entry.entityType, entry.entityId,
          new CloudSyncEntityState());
      }
    }
    CloudSyncChangeTracker.markPreferenceChanged();
    CloudSyncChangeTracker.markApplicationPreferenceChanged();
    return entries.length;
  }

  static async fetchCloudSettingsHistory(context: Context): Promise<CloudSyncHistoryList> {
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) {
      throw new Error('请先登录账号');
    }
    return AccountCommerceApi.fetchSyncHistory(AccountSessionStore.token());
  }

  /** 把云端设置历史里选中的版本写回云端（作为新版本下发到所有设备），再同步一次拿到本机。 */
  static async restoreCloudSettings(context: Context, historyIds: string[]): Promise<number> {
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) {
      throw new Error('请先登录账号');
    }
    if (CloudSyncCoordinator.running) {
      try { await CloudSyncCoordinator.running; } catch (e) { /* 下面会再同步一次。 */ }
    }
    const deviceId = await CloudSyncStateStore.deviceId(context, AccountSessionStore.account().userId);
    const result = await AccountCommerceApi.restoreSyncHistory(deviceId, historyIds, AccountSessionStore.token());
    await CloudSyncCoordinator.syncNow(context, 'cloud');
    return Math.max(0, Math.floor(Number(result.restored) || 0));
  }

  private static annotationSyncAvailable(): boolean {
    return Date.now() >= CloudSyncCoordinator.annotationSyncUnsupportedUntil;
  }

  private static markSyncAvailable(): boolean {
    return Date.now() >= CloudSyncCoordinator.markSyncUnsupportedUntil;
  }

  private static mergeSyncAvailable(): boolean {
    return Date.now() >= CloudSyncCoordinator.mergeSyncUnsupportedUntil;
  }

  /** 服务端还没更新、暂时存不了各设备排版时为 false。 */
  static layoutSyncAvailable(): boolean {
    return Date.now() >= CloudSyncCoordinator.layoutSyncUnsupportedUntil;
  }

  /**
   * 取一次各设备的排版。旧版本的客户端会跳过不认识的类型，升级后只拉新变更看不到别的设备已经存过的，
   * 所以没从头拉过的先把游标归零；阅读统计有自己的游标，不受影响。
   * manual 为 false 是打开页面时顺带取：遵守“仅在 WLAN 下同步”，一分钟内同步过且本机没有改动就不再取。
   */
  static async refreshDeviceLayouts(context: Context, manual: boolean): Promise<void> {
    if (CloudSyncCoordinator.running) {
      try { await CloudSyncCoordinator.running; } catch (e) { /* 下面会再同步一次。 */ }
    }
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) throw new Error('请先登录账号');
    const userId = AccountSessionStore.account().userId;
    const pulled = await DeviceLayoutStore.pulled(context, userId);
    if (!manual) {
      const settings = await CloudSyncSettingsStore.load(context, userId);
      if (settings.wifiOnly && !CloudSyncCoordinator.isWifiConnected()) return;
      if (pulled && CloudSyncCoordinator.lastFullSyncUserId === userId && !CloudSyncChangeTracker.hasUnsyncedChanges() &&
        Date.now() - CloudSyncCoordinator.lastFullSyncAt < 60 * 1000) return;
    }
    if (!pulled) {
      const state = await CloudSyncStateStore.load(context, userId);
      state.cursor = 0;
      await CloudSyncStateStore.save(context, userId, state);
    }
    await CloudSyncCoordinator.syncNow(context, 'cloud');
  }

  /** 服务端拒收未知类型时，返回这批里该先撤下的可选类型（越晚加入的越先撤）；不是这种错误返回空串。 */
  private static rejectedOptionalType(error: Object, batch: CloudSyncOperation[]): string {
    if (!(error instanceof AccountApiError) || error.errorCode !== 'INVALID_ENTITY_TYPE') return '';
    const types = [CloudSyncCoordinator.LAYOUT_ENTITY_TYPE, CloudSyncCoordinator.MERGE_ENTITY_TYPE,
      CloudSyncCoordinator.MARK_ENTITY_TYPE, CloudSyncCoordinator.ANNOTATION_ENTITY_TYPE];
    for (const type of types) {
      if (batch.some((operation: CloudSyncOperation) => operation.entityType === type)) return type;
    }
    return '';
  }

  private static takeOperationBatch(remaining: CloudSyncOperation[]): CloudSyncOperation[] {
    const result: CloudSyncOperation[] = [];
    let estimatedBytes = 2048;
    const encoder = CloudSyncCoordinator.textEncoder;
    // 先数出这一批取多少条，最后一次从头部摘掉：逐条 shift() 每次都要挪动剩下的全部操作。
    let index = 0;
    while (index < remaining.length && result.length < CloudSyncCoordinator.MAX_BATCH_OPERATIONS) {
      const operation = remaining[index];
      if (!operation) break;
      const operationBytes = encoder.encodeInto(JSON.stringify(operation)).byteLength + 1;
      if (result.length > 0 &&
        estimatedBytes + operationBytes > CloudSyncCoordinator.MAX_BATCH_BYTES) {
        break;
      }
      result.push(operation);
      estimatedBytes += operationBytes;
      index++;
    }
    remaining.splice(0, index);
    return result;
  }

  /**
   * A sync exchange is idempotent (the server stores operation receipts), so a
   * 429 can be resumed safely after the server's minute window rolls over.
   * Previously the first large initial download stopped permanently at the
   * rate-limit boundary and surfaced as a sync failure.
   */
  private static async exchangeSyncWithRetry(
    request: CloudSyncExchangeRequest, userId: string, sessionToken: string
  ): Promise<CloudSyncExchangeResponse> {
    let retries = 0;
    while (true) {
      ReadStatsCloudSync.assertSession(userId, sessionToken);
      try {
        return await AccountCommerceApi.exchangeSync(request, sessionToken);
      } catch (error) {
        if (!(error instanceof AccountApiError) || error.statusCode !== 429 ||
          error.errorCode !== 'RATE_LIMITED' ||
          retries >= CloudSyncCoordinator.MAX_RATE_LIMIT_RETRIES) {
          throw error instanceof Error ? error : new Error(String(error));
        }
        retries++;
        const serverDelay = Math.max(1, Math.floor(Number(error.retryAfterSeconds) || 60));
        // Add a small cushion so the next request is not sent just before the
        // database minute bucket changes on a busy server.
        const delayMs = Math.min(120, serverDelay) * 1000 + 250;
        console.warn(`同步请求被限流，将在 ${Math.ceil(delayMs / 1000)} 秒后继续`);
        await new Promise<void>((resolve) => {
          setTimeout(() => resolve(), delayMs);
        });
      }
    }
  }

  private static async buildLocalEntities(context: Context, db: AppDatabase,
    settings: CloudSyncSettings, userId: string, deviceId: string): Promise<LocalSyncEntity[]> {
    const result: LocalSyncEntity[] = [];
    const groups = await db.getCustomBookGroups();
    const groupNames: Record<string, string> = {};
    for (const group of groups) {
      groupNames[String(group.groupId)] = group.groupName;
      const payload = new BookGroupSyncPayload();
      payload.name = group.groupName;
      payload.order = group.order;
      payload.show = group.show;
      payload.enableRefresh = group.enableRefresh;
      payload.pinned = group.pinned === true;
      result.push(CloudSyncCoordinator.entity(
        'book_group',
        CloudSyncCoordinator.identity('group', group.groupName),
        payload,
        group.groupName,
        group.groupName
      ));
    }

    const allBooks = await db.getAllBooks();
    const onlineBooks = allBooks.filter((book: Book) =>
      !!book.origin && book.origin !== 'local' && !book.pendingAddToShelf);
    const onlineBookUrls = new Set<string>();
    for (const book of onlineBooks) {
      onlineBookUrls.add(book.bookUrl);
      const bookId = CloudSyncCoordinator.identity('book', BookIdentity.cloudIdentityValue(book));
      const shelf = new BookshelfSyncPayload();
      shelf.bookUrl = book.bookUrl;
      shelf.tocUrl = book.tocUrl;
      shelf.origin = book.origin;
      shelf.originName = book.originName;
      shelf.name = book.name;
      shelf.author = book.author;
      shelf.kind = book.kind;
      shelf.status = book.status;
      shelf.customTag = book.customTag;
      shelf.coverUrl = book.coverUrl;
      shelf.customCoverUrl = book.customCoverUrl;
      shelf.intro = book.intro;
      shelf.customIntro = book.customIntro;
      shelf.charset = book.charset;
      shelf.type = book.type;
      if (BookTypeSupport.isVideo(book)) shelf.mediaTab = BookTypeSupport.CATEGORY_VIDEO;
      shelf.groupName = groupNames[String(book.group)] || '';
      shelf.isPinned = book.isPinned;
      shelf.latestChapterTitle = book.latestChapterTitle;
      shelf.updateTime = book.updateTime;
      shelf.latestChapterTime = book.latestChapterTime;
      shelf.confirmedChapterUpdateTime = book.confirmedChapterUpdateTime;
      shelf.totalChapterNum = book.totalChapterNum;
      shelf.wordCount = book.wordCount;
      shelf.canUpdate = book.canUpdate;
      shelf.order = book.order;
      shelf.originOrder = book.originOrder;
      shelf.readConfig = book.readConfig;
      shelf.shelfModifiedTime = book.shelfModifiedTime;
      result.push(CloudSyncCoordinator.entity('bookshelf_item', bookId, shelf, book.bookUrl, book.name));

      const progress = new ReadingProgressSyncPayload();
      progress.bookUrl = book.bookUrl;
      progress.origin = book.origin;
      progress.chapterTitle = book.durChapterTitle;
      progress.chapterIndex = book.durChapterIndex;
      progress.chapterPos = book.durChapterPos;
      progress.updatedAt = book.durChapterTime;
      result.push(CloudSyncCoordinator.entity('reading_progress', bookId, progress, book.bookUrl, book.name));
    }

    // Local files are deliberately never uploaded. Publish only a compact
    // progress snapshot keyed by a content fingerprint so another device that
    // has imported the same edition can apply it.
    // Cloud placeholders (super-member book sync, not downloaded yet) carry no reading position of their own.
    const localBooks = allBooks.filter((book: Book) =>
      book.origin === 'local' && !book.pendingAddToShelf && book.getVariable('cloudPlaceholder') !== '1');
    for (const book of localBooks) {
      const hadContentHash = book.getVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY).trim().length > 0;
      const contentHash = await LocalBookService.ensureContentHash(book);
      if (!contentHash) continue;
      // Persist fingerprints for books imported by older app versions.
      if (!hadContentHash) {
        await db.updateBook(book, false, 'backfill_local_content_hash');
      }
      const localBookId = CloudSyncCoordinator.identity(
        'book', BookIdentity.cloudIdentityValue(book));
      const progress = new ReadingProgressSyncPayload();
      progress.origin = book.origin;
      progress.localContentHash = contentHash;
      progress.chapterTitle = book.durChapterTitle;
      progress.chapterIndex = book.durChapterIndex;
      progress.chapterPos = book.durChapterPos;
      progress.updatedAt = book.durChapterTime;
      result.push(CloudSyncCoordinator.entity(
        'reading_progress', localBookId, progress, `local:${contentHash}`, book.name));
    }

    const bookmarks = await db.getAllBookmarks();
    for (const bookmark of bookmarks) {
      if (!onlineBookUrls.has(bookmark.bookUrl)) {
        continue;
      }
      const payload = new BookmarkSyncPayload();
      payload.bookUrl = bookmark.bookUrl;
      payload.bookName = bookmark.bookName;
      payload.bookAuthor = bookmark.bookAuthor;
      payload.chapterIndex = bookmark.chapterIndex;
      payload.chapterName = bookmark.chapterName;
      payload.pageIndex = bookmark.pageIndex;
      payload.startPos = bookmark.startPos;
      payload.endPos = bookmark.endPos;
      payload.content = bookmark.content;
      payload.createTime = bookmark.createTime;
      const bookmarkKey = CloudSyncCoordinator.bookmarkKey(bookmark);
      result.push(CloudSyncCoordinator.entity(
        'bookmark',
        CloudSyncCoordinator.identity('bookmark', bookmarkKey),
        payload,
        bookmarkKey,
        `${bookmark.bookName} · ${bookmark.chapterName}`
      ));
    }

    // 划线和书签一样只同步网络书：本地书的 bookUrl 是本机路径，换台设备对不上。
    // 摘录删书后还留着，书已不在书架时按网址判断是不是网络书，否则会当成删除同步到别的设备。
    if (CloudSyncCoordinator.annotationSyncAvailable()) {
      const shelfBookUrls = new Set<string>(allBooks.map((book: Book): string => book.bookUrl));
      const annotations = await db.getAllBookAnnotations();
      for (const annotation of annotations) {
        const orphanOnlineExcerpt = annotation.excerpt && !shelfBookUrls.has(annotation.bookUrl) &&
          /^https?:\/\//i.test(annotation.bookUrl);
        if (!onlineBookUrls.has(annotation.bookUrl) && !orphanOnlineExcerpt) continue;
        const key = CloudSyncCoordinator.annotationKey(annotation.bookUrl, annotation.createTime);
        result.push(CloudSyncCoordinator.entity(
          CloudSyncCoordinator.ANNOTATION_ENTITY_TYPE,
          CloudSyncCoordinator.identity('annotation', key),
          CloudSyncCoordinator.annotationPayload(annotation),
          key,
          `${annotation.bookName} · ${annotation.chapterName}`
        ));
      }
    }

    // 标记按作品同步，本地书也同步（作品键不含本机路径）；本机路径不上传。
    if (CloudSyncCoordinator.markSyncAvailable()) {
      const marks = await db.getAllBookMarks();
      for (const mark of marks) {
        result.push(CloudSyncCoordinator.entity(
          CloudSyncCoordinator.MARK_ENTITY_TYPE,
          CloudSyncCoordinator.identity('mark', mark.workKey),
          CloudSyncCoordinator.markPayload(mark),
          mark.workKey,
          mark.bookName
        ));
      }
    }

    // 阅读记录合并按作品逐项同步：作品标识是书名 + 作者，不含本机路径。
    if (CloudSyncCoordinator.mergeSyncAvailable()) {
      const mergeState = await ReadWorkMergeStore.loadState(context);
      const ignoredTitles = await ReadWorkMergeStore.loadIgnoredTitles(context);
      for (const item of ReadWorkMergeSync.toItems(mergeState, ignoredTitles)) {
        result.push(CloudSyncCoordinator.entity(
          CloudSyncCoordinator.MERGE_ENTITY_TYPE,
          CloudSyncCoordinator.identity('merge', item.key),
          item.payload,
          item.key,
          item.label
        ));
      }
    }

    // 网页解析关闭时书源不上传也不合并，和用户关掉“书源”同步范围一样处理；云端已有的数据保留。
    if (settings.bookSourcesEnabled && WebParseSettingsStore.enabled()) {
      const bookSources = await db.getBookSourcesForCloudSync();
      for (const source of bookSources) {
        const payload = CloudSyncCoordinator.bookSourcePayload(source);
        result.push(CloudSyncCoordinator.entity(
          'book_source',
          CloudSyncCoordinator.identity('source', source.bookSourceUrl),
          payload,
          source.bookSourceUrl,
          source.bookSourceName
        ));
      }
    }

    // 不放进 buildPreferenceEntitiesUnhashed：它不参与“新装机没改过的设置”判断，也不进设置历史。
    if (settings.readingPreferencesEnabled && CloudSyncCoordinator.layoutSyncAvailable()) {
      const layout = await DeviceLayoutService.ownForUpload(context, userId,
        CloudSyncCoordinator.deviceName(), CloudSyncCoordinator.deviceKind());
      if (layout) {
        result.push(CloudSyncCoordinator.entity(CloudSyncCoordinator.LAYOUT_ENTITY_TYPE, deviceId, layout, deviceId));
      }
    }

    result.push(...await CloudSyncCoordinator.buildPreferenceEntitiesUnhashed(context));
    await CloudSyncCoordinator.fillContentHashes(result);
    return result;
  }

  /**
   * 给 entity() 建出来的同步项补内容摘要。几千个实体的 SHA-256 放在后台线程里算；线程池出故障时
   * 退回主线程逐个算，结果相同。
   */
  private static async fillContentHashes(entities: LocalSyncEntity[]): Promise<void> {
    const pending = entities.filter((entity: LocalSyncEntity): boolean => !entity.contentHash);
    if (pending.length === 0) return;
    let hashes: string[] = [];
    try {
      hashes = await CloudSyncHashTask.digestAll(pending.map((entity: LocalSyncEntity): string => entity.payloadJson));
    } catch (error) {
      console.warn('后台计算同步摘要失败，改在主线程计算:', error);
      hashes = pending.map((entity: LocalSyncEntity): string => CloudSyncCoordinator.digest(entity.payloadJson));
    }
    for (let i = 0; i < pending.length; i++) pending[i].contentHash = hashes[i];
  }

  /** 设置类同步项（阅读设置、主题、替换规则、外观等）。新装机基准和设置历史也用它取本机当前内容。 */
  private static async buildPreferenceEntities(context: Context): Promise<LocalSyncEntity[]> {
    const result = await CloudSyncCoordinator.buildPreferenceEntitiesUnhashed(context);
    await CloudSyncCoordinator.fillContentHashes(result);
    return result;
  }

  private static async buildPreferenceEntitiesUnhashed(context: Context): Promise<LocalSyncEntity[]> {
    const result: LocalSyncEntity[] = [];
    const readerSettings = await ReaderSettingsStore.load(context);
    const safeReaderSettings = ReaderPreferencesSync.toPayload(readerSettings);
    safeReaderSettings.typographyFollowsTheme = await ReaderSettingsStore.typographyFollowsTheme(context);
    safeReaderSettings.replaceRuleBookKinds =
      ReaderReplaceBookKind.encode(await ReaderReplaceRuleStore.loadBookKinds(context));
    result.push(CloudSyncCoordinator.entity(
      'reader_settings', 'global', safeReaderSettings, 'global'));

    const replaceRules = await ReaderReplaceRuleStore.load(context);
    for (const rule of replaceRules) {
      result.push(CloudSyncCoordinator.entity(
        'replace_rule', `rule_${Math.max(0, Math.floor(rule.id))}`, rule, String(rule.id), rule.name));
    }

    const themeSettings = await AppThemeSettingsStore.load(context);
    const safeThemeSettings = JSON.parse(JSON.stringify(themeSettings)) as AppThemeSettings;
    safeThemeSettings.themeApplyLayoutEnabled = false;
    safeThemeSettings.customLightReaderBackgroundAssetId =
      CloudSyncCoordinator.syncableBackgroundAssetId(safeThemeSettings.customLightReaderBackgroundAssetId);
    safeThemeSettings.customDarkReaderBackgroundAssetId =
      CloudSyncCoordinator.syncableBackgroundAssetId(safeThemeSettings.customDarkReaderBackgroundAssetId);
    safeThemeSettings.customLightStartupImagePath = '';
    safeThemeSettings.customDarkStartupImagePath = '';
    safeThemeSettings.customPreviewImagePath = '';
    result.push(CloudSyncCoordinator.entity(
      'theme_settings', 'global', safeThemeSettings, 'global'));

    const appearance = new AppearanceModeSyncPayload();
    appearance.mode = await AppThemeModeStore.load(context);
    result.push(CloudSyncCoordinator.entity(
      'appearance_mode', 'global', appearance, 'global'));

    const bookshelfDisplay = await BookshelfDisplaySettingsStore.load(context);
    result.push(CloudSyncCoordinator.entity(
      'bookshelf_display', 'global', bookshelfDisplay, 'global'));

    const searchSettings = await SearchExploreSettingsStore.load(context);
    const searchPreferences = new SearchPreferencesSyncPayload();
    searchPreferences.showResultCover = searchSettings.showResultCover;
    searchPreferences.showResultCoverBackground = searchSettings.showResultCoverBackground;
    searchPreferences.useBookshelfCoverGallery = searchSettings.useBookshelfCoverGallery;
    searchPreferences.showResultTags = searchSettings.showResultTags;
    searchPreferences.aggregateSearchResults = searchSettings.aggregateSearchResults;
    searchPreferences.promptAddToShelfOnBack = searchSettings.promptAddToShelfOnBack;
    searchPreferences.exactSearch = searchSettings.exactSearch;
    searchPreferences.exactSearchMatchAuthor = searchSettings.exactSearchMatchAuthor;
    searchPreferences.showSearchProgress = searchSettings.showSearchProgress;
    searchPreferences.simpTradSearch = searchSettings.simpTradSearch;
    result.push(CloudSyncCoordinator.entity(
      'search_preferences', 'global', searchPreferences, 'global'));

    const themeSchemes = await CustomThemeSchemeStore.load(context, themeSettings);
    const schemesPayload = new CustomThemeSchemesSyncPayload();
    schemesPayload.schemes = themeSchemes.map((scheme: CustomThemeScheme) => {
      const safeScheme = JSON.parse(JSON.stringify(scheme)) as CustomThemeScheme;
      safeScheme.settings.themeApplyLayoutEnabled = false;
      safeScheme.settings.customLightReaderBackgroundAssetId =
        CloudSyncCoordinator.syncableBackgroundAssetId(safeScheme.settings.customLightReaderBackgroundAssetId);
      safeScheme.settings.customDarkReaderBackgroundAssetId =
        CloudSyncCoordinator.syncableBackgroundAssetId(safeScheme.settings.customDarkReaderBackgroundAssetId);
      safeScheme.settings.customLightStartupImagePath = '';
      safeScheme.settings.customDarkStartupImagePath = '';
      safeScheme.settings.customPreviewImagePath = '';
      return safeScheme;
    });
    result.push(CloudSyncCoordinator.entity(
      'custom_theme_schemes', 'global', schemesPayload, 'global'));
    return result;
  }

  /** 阅读背景只同步主题包素材键（pack:<id>:light）；内置键和设备上的图片路径与此前一样不同步。 */
  private static syncableBackgroundAssetId(value: string): string {
    const id = (value || '').trim();
    return id.startsWith('pack:') ? id : '';
  }

  private static buildOperations(
    entities: LocalSyncEntity[],
    state: CloudSyncLocalState,
    settings: CloudSyncSettings,
    layoutDeletes: Set<string>
  ): CloudSyncOperation[] {
    const result: CloudSyncOperation[] = [];
    const currentKeys = new Set<string>();
    for (const entity of entities) {
      const key = CloudSyncStateStore.entityKey(entity.entityType, entity.entityId);
      currentKeys.add(key);
      const previous = state.entities[key] || new CloudSyncEntityState();
      if (!previous.deleted && previous.contentHash === entity.contentHash) {
        continue;
      }
      const operation = new CloudSyncOperation();
      operation.opId = util.generateRandomUUID();
      operation.entityType = entity.entityType;
      operation.entityId = entity.entityId;
      operation.operation = 'upsert';
      operation.baseRevision = previous.revision;
      operation.payload = JSON.parse(entity.payloadJson) as Object;
      result.push(operation);
    }
    for (const key of Object.keys(state.entities)) {
      const previous = state.entities[key];
      if (!previous || previous.deleted || currentKeys.has(key)) {
        continue;
      }
      const separator = key.indexOf(':');
      if (separator <= 0) {
        continue;
      }
      const entityType = key.substring(0, separator);
      if (!CloudSyncCoordinator.scopeAllows(settings, entityType)) {
        continue;
      }
      // 暂不同步划线时本机没有列出它们，不能当成已删除。
      if (entityType === CloudSyncCoordinator.ANNOTATION_ENTITY_TYPE &&
        !CloudSyncCoordinator.annotationSyncAvailable()) {
        continue;
      }
      if (entityType === CloudSyncCoordinator.MARK_ENTITY_TYPE && !CloudSyncCoordinator.markSyncAvailable()) {
        continue;
      }
      if (entityType === CloudSyncCoordinator.MERGE_ENTITY_TYPE && !CloudSyncCoordinator.mergeSyncAvailable()) {
        continue;
      }
      // 本机只列自己那份排版，别的设备的不在列表里不代表要删；只删用户在页面里删掉的。
      if (entityType === CloudSyncCoordinator.LAYOUT_ENTITY_TYPE && (!CloudSyncCoordinator.layoutSyncAvailable() ||
        !layoutDeletes.has(key.substring(separator + 1)))) {
        continue;
      }
      // A local progress entity is retained when this device has not imported
      // the corresponding file yet. Otherwise a normalisation pass would
      // delete another device's progress before the file becomes available.
      if (entityType === 'reading_progress' && previous.localKey.startsWith('local:')) {
        continue;
      }
      const operation = new CloudSyncOperation();
      operation.opId = util.generateRandomUUID();
      operation.entityType = entityType;
      operation.entityId = key.substring(separator + 1);
      operation.operation = 'delete';
      operation.baseRevision = previous.revision;
      result.push(operation);
    }
    return result;
  }

  private static async exchangeRequest(
    context: Context,
    deviceId: string,
    cursor: number,
    operations: CloudSyncOperation[],
    conflictPolicy: string
  ): Promise<CloudSyncExchangeRequest> {
    const request = new CloudSyncExchangeRequest();
    request.deviceId = deviceId;
    request.deviceName = CloudSyncCoordinator.deviceName();
    request.platform = PlatformInfo.NAME;
    request.appVersion = CloudSyncCoordinator.appVersion();
    request.deviceKind = CloudSyncCoordinator.deviceKind();
    request.conflictPolicy = conflictPolicy === 'local' ? 'local' : 'cloud';
    request.cursor = cursor;
    request.operations = operations;
    return request;
  }

  private static appVersion(): string {
    try {
      return bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName || '';
    } catch (e) {
      return '';
    }
  }

  static deviceName(): string {
    try {
      return deviceInfo.marketName || deviceInfo.productModelAlias ||
        deviceInfo.productModel || deviceInfo.productSeries || deviceInfo.brand || `${PlatformInfo.NAME} 设备`;
    } catch (e) {
      return `${PlatformInfo.NAME} 设备`;
    }
  }

  static deviceKind(): string {
    try {
      if (display.isFoldable()) {
        return 'foldable';
      }
    } catch (e) {
    }
    try {
      const type = (deviceInfo.deviceType || '').toLowerCase();
      if (type.includes('2in1') || type.includes('2-in-1') || type.includes('pc')) {
        return '2in1';
      }
      if (type.includes('tablet')) {
        return 'tablet';
      }
      if (type.includes('phone')) {
        return 'phone';
      }
    } catch (e) {
    }
    return 'unknown';
  }

  private static isWifiConnected(): boolean {
    try {
      const handle = connection.getDefaultNetSync();
      const capabilities = connection.getNetCapabilitiesSync(handle);
      return (capabilities.bearerTypes || []).includes(connection.NetBearType.BEARER_WIFI);
    } catch (e) {
      return false;
    }
  }

  private static operationEntityMap(
    operations: CloudSyncOperation[],
    entities: LocalSyncEntity[]
  ): Record<string, LocalSyncEntity> {
    const result: Record<string, LocalSyncEntity> = {};
    for (const operation of operations) {
      const entity = entities.find((item: LocalSyncEntity) =>
        item.entityType === operation.entityType && item.entityId === operation.entityId);
      if (entity) {
        result[operation.opId] = entity;
      } else {
        const deleted = new LocalSyncEntity();
        deleted.entityType = operation.entityType;
        deleted.entityId = operation.entityId;
        result[operation.opId] = deleted;
      }
    }
    return result;
  }

  private static async applyAcknowledgements(
    context: Context,
    db: AppDatabase,
    acknowledgements: CloudSyncAcknowledgement[],
    operationMap: Record<string, LocalSyncEntity>,
    state: CloudSyncLocalState,
    deviceId: string
  ): Promise<number> {
    let conflicts = 0;
    for (const ack of acknowledgements) {
      if (ack.error) continue; // A quota rejection is not a remote conflict; preserve local data.
      const local = operationMap[ack.opId];
      if (!local) {
        continue;
      }
      const key = CloudSyncStateStore.entityKey(local.entityType, local.entityId);
      const entityState = state.entities[key] || new CloudSyncEntityState();
      entityState.revision = Math.max(0, Math.floor(Number(ack.revision) || 0));
      entityState.localKey = local.localKey || entityState.localKey;
      state.entities[key] = entityState;
      if (ack.accepted) {
        entityState.deleted = !local.payloadJson;
        entityState.contentHash = local.contentHash;
        if (local.entityType === CloudSyncCoordinator.LAYOUT_ENTITY_TYPE) {
          await CloudSyncCoordinator.confirmLayout(context, local, deviceId);
        }
      } else {
        conflicts++;
        const conflict = ack.conflict;
        if (local.entityType === 'bookshelf_item' && !!local.payloadJson && conflict?.deleted === true) {
          // A local row in the same outgoing batch is an explicit re-add. Keep it and advance to the
          // tombstone revision; the next exchange will recreate it from that revision.
          entityState.deleted = true;
          entityState.contentHash = '';
          CloudSyncCoordinator.protectedLocalBooksDuringSync++;
          CloudSyncCoordinator.protectedLocalBookEntityIdsDuringSync.add(local.entityId);
          continue;
        }
        if (local.entityType === 'reading_progress' && conflict?.payload) {
          // If a device imported the local file after the remote progress was
          // created, use the conflict payload to catch it up on this sync.
          const appliedBook = await CloudSyncCoordinator.applyReadingProgressPayload(
            db, conflict.payload);
          entityState.contentHash = CloudSyncCoordinator.digest(JSON.stringify(conflict.payload));
          entityState.deleted = false;
          entityState.localKey = appliedBook?.bookUrl || local.localKey || entityState.localKey;
          continue;
        }
        await CloudSyncCoordinator.applyEntity(
          context,
          db,
          local.entityType,
          local.entityId,
          entityState.revision,
          conflict?.deleted === true ? 'delete' : 'upsert',
          conflict?.payload || null,
          state,
          deviceId,
          0
        );
      }
    }
    return conflicts;
  }

  private static async applyChanges(
    context: Context,
    db: AppDatabase,
    changes: CloudSyncChange[],
    state: CloudSyncLocalState,
    deviceId: string,
    settings: CloudSyncSettings
  ): Promise<number> {
    const ordered = changes.slice().sort((left: CloudSyncChange, right: CloudSyncChange) => {
      const priority = CloudSyncCoordinator.entityPriority(left.entityType) -
        CloudSyncCoordinator.entityPriority(right.entityType);
      return priority !== 0 ? priority : left.sequenceId - right.sequenceId;
    });
    let applied = 0;
    // 一页变更里每条书源、书籍标记都会发一次界面通知（发现页随之重读书源），整页应用完再各发一次。
    CloudSyncCoordinator.notifyBatchDepth++;
    try {
      applied = await CloudSyncCoordinator.applyOrderedChanges(context, db, ordered, state, deviceId, settings);
    } finally {
      CloudSyncCoordinator.notifyBatchDepth--;
      if (CloudSyncCoordinator.notifyBatchDepth === 0) CloudSyncCoordinator.flushBatchedNotifications();
    }
    return applied;
  }

  private static async applyOrderedChanges(
    context: Context,
    db: AppDatabase,
    ordered: CloudSyncChange[],
    state: CloudSyncLocalState,
    deviceId: string,
    settings: CloudSyncSettings
  ): Promise<number> {
    let applied = 0;
    for (const change of ordered) {
      if (!CloudSyncCoordinator.scopeAllows(settings, change.entityType)) {
        continue;
      }
      const key = CloudSyncStateStore.entityKey(change.entityType, change.entityId);
      const entityState = state.entities[key] || new CloudSyncEntityState();
      if (change.revision < entityState.revision) {
        continue;
      }
      if (change.deviceId === deviceId && change.revision === entityState.revision) {
        continue;
      }
      await CloudSyncCoordinator.applyEntity(
        context,
        db,
        change.entityType,
        change.entityId,
        change.revision,
        change.operation,
        change.payload,
        state,
        deviceId,
        change.createdAt
      );
      applied++;
    }
    return applied;
  }

  private static async applyEntity(
    context: Context,
    db: AppDatabase,
    entityType: string,
    entityId: string,
    revision: number,
    operation: string,
    payload: Object | null,
    state: CloudSyncLocalState,
    deviceId: string,
    changeCreatedAt: number = 0
  ): Promise<void> {
    const key = CloudSyncStateStore.entityKey(entityType, entityId);
    const entityState = state.entities[key] || new CloudSyncEntityState();
    if (operation === 'delete') {
      if (entityType === CloudSyncCoordinator.LAYOUT_ENTITY_TYPE) {
        await CloudSyncCoordinator.applyLayoutDelete(context, entityId, deviceId);
      }
      await CloudSyncCoordinator.applyDelete(
        context, db, entityType, entityId, entityState, changeCreatedAt);
      entityState.revision = revision;
      entityState.deleted = true;
      entityState.contentHash = '';
      state.entities[key] = entityState;
      return;
    }
    if (!payload) {
      return;
    }
    const raw = JSON.stringify(payload);
    if (entityType === 'book_group') {
      const group = JSON.parse(raw) as BookGroupSyncPayload;
      await CloudSyncCoordinator.restoreGroup(db, group);
      entityState.localKey = group.name;
    } else if (entityType === 'bookshelf_item') {
      const shelf = JSON.parse(raw) as BookshelfSyncPayload;
      await CloudSyncCoordinator.restoreBook(db, shelf);
      entityState.localKey = shelf.bookUrl;
    } else if (entityType === 'reading_progress') {
      const progress = JSON.parse(raw) as ReadingProgressSyncPayload;
      const book = await CloudSyncCoordinator.applyReadingProgressPayload(db, progress);
      entityState.localKey = book?.bookUrl ||
        (progress.localContentHash ? `local:${progress.localContentHash}` : progress.bookUrl);
    } else if (entityType === 'bookmark') {
      const bookmarkPayload = JSON.parse(raw) as BookmarkSyncPayload;
      const bookmark = CloudSyncCoordinator.bookmarkFromPayload(bookmarkPayload);
      await db.restoreBookmark(bookmark);
      entityState.localKey = CloudSyncCoordinator.bookmarkKey(bookmark);
    } else if (entityType === CloudSyncCoordinator.ANNOTATION_ENTITY_TYPE) {
      const annotationPayload = JSON.parse(raw) as BookAnnotationSyncPayload;
      if (annotationPayload.bookUrl && annotationPayload.quote) {
        await db.restoreBookAnnotation(CloudSyncCoordinator.annotationFromPayload(annotationPayload));
        entityState.localKey = CloudSyncCoordinator.annotationKey(annotationPayload.bookUrl,
          Math.floor(Number(annotationPayload.createTime) || 0));
      }
    } else if (entityType === CloudSyncCoordinator.MARK_ENTITY_TYPE) {
      const incoming = BookMarkRules.fromPlain(JSON.parse(raw) as BookMarkSyncPayload);
      if (incoming) {
        // 对方没带地址（本地书）时沿用本机记下的地址。
        const local = await db.getBookMark(incoming.workKey);
        if (local && !incoming.bookUrl) {
          incoming.bookUrl = local.bookUrl;
          incoming.origin = local.origin;
          incoming.originName = local.originName;
        }
        await db.saveBookMark(incoming);
        entityState.localKey = incoming.workKey;
        CloudSyncCoordinator.notifyMarksChanged();
      }
    } else if (entityType === CloudSyncCoordinator.MERGE_ENTITY_TYPE) {
      const incoming = ReadWorkMergeSync.parse(JSON.parse(raw) as Object);
      if (!incoming) {
        return;
      }
      if (incoming.kind === ReadWorkMergeSync.KIND_MEMBER) {
        const current = await ReadWorkMergeStore.loadState(context);
        await ReadWorkMergeStore.saveState(context, ReadWorkMergeSync.applyMember(current, incoming));
        entityState.localKey = ReadWorkMergeSync.memberKey(incoming.work);
      } else {
        const titles = await ReadWorkMergeStore.loadIgnoredTitles(context);
        if (!titles.includes(incoming.title)) {
          await ReadWorkMergeStore.saveIgnoredTitles(context, [...titles, incoming.title]);
          ReadWorkMergeStore.notifyChanged();
        }
        entityState.localKey = ReadWorkMergeSync.ignoreKey(incoming.title);
      }
    } else if (entityType === CloudSyncCoordinator.LAYOUT_ENTITY_TYPE) {
      entityState.localKey = entityId;
      if (entityId === deviceId) {
        // 本机那份以本机为准，云端发回来的不用；摘要留空，下次同步按这个版本重新传。
        entityState.revision = revision;
        entityState.deleted = false;
        entityState.contentHash = '';
        state.entities[key] = entityState;
        CloudSyncCoordinator.layoutRetryPending = true;
        return;
      }
      const layout = ReaderDeviceLayouts.parse(JSON.parse(raw) as ReaderDeviceLayout);
      if (layout && !await DeviceLayoutStore.receive(
        context, AccountSessionStore.account().userId, entityId, layout)) {
        CloudSyncCoordinator.layoutRetryPending = true;
      }
    } else if (entityType === 'book_source') {
      const sourcePayload = JSON.parse(raw) as BookSourceSyncPayload;
      const source = await CloudSyncCoordinator.bookSourceFromPayload(db, sourcePayload);
      if (!source) {
        return;
      }
      await db.restoreBookSource(source);
      entityState.localKey = source.bookSourceUrl;
      CloudSyncCoordinator.notifyBookSourcesChanged();
    } else if (entityType === 'reader_settings') {
      const remote = JSON.parse(raw) as ReaderPreferencesSyncPayload;
      // 先于 theme_settings 应用（同步顺序 5 在 7 前），随后同步来的主题才按这个开关决定排版去留。
      if (typeof remote.typographyFollowsTheme === 'boolean') {
        await ReaderSettingsStore.setTypographyFollowsTheme(context, remote.typographyFollowsTheme, false);
      }
      if (typeof remote.replaceRuleBookKinds === 'string') {
        await ReaderReplaceRuleStore.saveBookKinds(context,
          ReaderReplaceBookKind.decode(remote.replaceRuleBookKinds), false);
      }
      const local = await ReaderSettingsStore.load(context);
      const merged = ReaderPreferencesSync.merge(local, remote);
      await ReaderSettingsStore.saveReaderFontRuleSettings(context, merged);
      await ReaderSettingsStore.saveThemeSettings(context, merged.lightThemeIndex, merged.darkThemeIndex,
        merged.lightCustomThemeBackgroundColor, merged.lightCustomThemeTextColor,
        merged.darkCustomThemeBackgroundColor, merged.darkCustomThemeTextColor,
        AppStorage.get<boolean>('appDarkMode') || false, merged.customThemesRaw);
      if (remote.syncVersion !== 2) {
        // 下一轮将旧版完整设置替换为精简数据；旧排版字段不会写回本机。
        CloudSyncCoordinator.readerSettingsBackfillPending = true;
      }
      entityState.localKey = 'global';
    } else if (entityType === 'replace_rule') {
      const remoteRule = JSON.parse(raw) as ReaderReplaceRule;
      const rules = await ReaderReplaceRuleStore.load(context, true);
      const next = rules.filter((rule: ReaderReplaceRule) => rule.id !== remoteRule.id);
      next.push(remoteRule);
      await ReaderReplaceRuleStore.save(context, next);
      entityState.localKey = String(remoteRule.id);
    } else if (entityType === 'theme_settings') {
      const themeSettings = JSON.parse(raw) as AppThemeSettings;
      const localThemeSettings = await AppThemeSettingsStore.load(context);
      themeSettings.themeApplyLayoutEnabled = localThemeSettings.themeApplyLayoutEnabled;
      themeSettings.customLightStartupImagePath = localThemeSettings.customLightStartupImagePath;
      themeSettings.customDarkStartupImagePath = localThemeSettings.customDarkStartupImagePath;
      themeSettings.customPreviewImagePath = localThemeSettings.customPreviewImagePath;
      await AppThemeSettingsStore.save(context, themeSettings);
      AppThemeSettingsStore.applyToStorage(themeSettings);
      entityState.localKey = 'global';
    } else if (entityType === 'appearance_mode') {
      const appearance = JSON.parse(raw) as AppearanceModeSyncPayload;
      await AppThemeModeStore.save(context, appearance.mode);
      entityState.localKey = 'global';
    } else if (entityType === 'bookshelf_display') {
      const displaySettings = JSON.parse(raw) as BookshelfDisplaySettings;
      BookshelfDisplaySettingsStore.fillBookcaseHead(displaySettings, await BookshelfDisplaySettingsStore.load(context));
      await BookshelfDisplaySettingsStore.save(context, displaySettings);
      BookshelfDisplaySettingsStore.applyToStorage(displaySettings);
      entityState.localKey = 'global';
    } else if (entityType === 'search_preferences') {
      const remoteSearch = JSON.parse(raw) as SearchPreferencesSyncPayload;
      const searchSettings = await SearchExploreSettingsStore.load(context);
      searchSettings.showResultCover = remoteSearch.showResultCover !== false;
      searchSettings.showResultCoverBackground = remoteSearch.showResultCoverBackground !== false;
      searchSettings.useBookshelfCoverGallery = remoteSearch.useBookshelfCoverGallery === true;
      searchSettings.showResultTags = remoteSearch.showResultTags !== false;
      searchSettings.aggregateSearchResults = remoteSearch.aggregateSearchResults !== false;
      searchSettings.promptAddToShelfOnBack = remoteSearch.promptAddToShelfOnBack !== false;
      searchSettings.exactSearch = remoteSearch.exactSearch === true;
      searchSettings.exactSearchMatchAuthor = remoteSearch.exactSearchMatchAuthor !== false;
      searchSettings.showSearchProgress = remoteSearch.showSearchProgress !== false;
      searchSettings.simpTradSearch = remoteSearch.simpTradSearch !== false;
      await SearchExploreSettingsStore.save(context, searchSettings);
      SearchExploreSettingsStore.applyToStorage(searchSettings);
      entityState.localKey = 'global';
    } else if (entityType === 'custom_theme_schemes') {
      const schemesPayload = JSON.parse(raw) as CustomThemeSchemesSyncPayload;
      const legacySettings = await AppThemeSettingsStore.load(context);
      await CustomThemeSchemeStore.replaceFromSync(
        context, legacySettings, schemesPayload.schemes || []);
      entityState.localKey = 'global';
    }
    entityState.revision = revision;
    entityState.deleted = false;
    entityState.contentHash = CloudSyncCoordinator.digest(raw);
    state.entities[key] = entityState;
  }

  private static async confirmLayout(context: Context, local: LocalSyncEntity, deviceId: string): Promise<void> {
    const userId = AccountSessionStore.account().userId;
    if (!local.payloadJson) {
      await DeviceLayoutStore.forget(context, userId, local.entityId);
      return;
    }
    if (local.entityId === deviceId) await DeviceLayoutStore.confirmUploaded(context, userId);
  }

  private static async applyLayoutDelete(context: Context, entityId: string, deviceId: string): Promise<void> {
    const userId = AccountSessionStore.account().userId;
    if (entityId !== deviceId) {
      await DeviceLayoutStore.forget(context, userId, entityId);
      return;
    }
    // 别的设备删了本机这份：排版没再改过就不存回去，改过的下次同步重新存上。
    await DeviceLayoutStore.ownRemoved(context, userId);
    const own = await DeviceLayoutStore.own(context, userId);
    if (own.contentKey !== own.removedKey) CloudSyncCoordinator.layoutRetryPending = true;
  }

  private static async applyReadingProgressPayload(
    db: AppDatabase, payload: Object
  ): Promise<Book | null> {
    const progress = JSON.parse(JSON.stringify(payload)) as ReadingProgressSyncPayload;
    const contentHash = (progress.localContentHash || '').trim();
    const book = contentHash ?
      await db.getBookByLocalContentHash(contentHash) :
      await db.getBook(progress.bookUrl);
    // A freshly imported book receives a construction timestamp even though
    // it has never been read. Do not treat that timestamp as a newer reading
    // checkpoint than a remote progress snapshot.
    if (!book || (book.hasStartedReading() && progress.updatedAt < book.durChapterTime)) {
      return book;
    }
    await db.updateBookReadingProgress(
      book.bookUrl,
      progress.chapterTitle,
      progress.chapterIndex,
      progress.chapterPos,
      progress.updatedAt,
      book.variable,
      false
    );
    return book;
  }

  private static async applyDelete(
    context: Context,
    db: AppDatabase,
    entityType: string,
    entityId: string,
    entityState: CloudSyncEntityState,
    changeCreatedAt: number = 0
  ): Promise<void> {
    if (entityType === 'bookshelf_item' && entityState.localKey) {
      // The acknowledgement pass runs before downloaded changes. When a locally re-added shelf item conflicts
      // with an older cloud tombstone, it deliberately keeps the row and advances state to the tombstone revision.
      // The same exchange response may also contain that tombstone in `changes`; do not delete the row again here.
      // Keeping entityState.deleted=true makes the next sync upload the explicit local re-add from that revision.
      if (CloudSyncCoordinator.protectedLocalBookEntityIdsDuringSync.has(entityId)) {
        console.warn(`已忽略同轮同步中的过期书架删除记录: ${entityState.localKey}`);
        return;
      }
      const localBook = await db.getBook(entityState.localKey);
      if (localBook) {
        const currentEntityId = CloudSyncCoordinator.identity(
          'book', BookIdentity.cloudIdentityValue(localBook));
        const remoteTime = changeCreatedAt > 0 && changeCreatedAt < 1000000000000 ?
          changeCreatedAt * 1000 : changeCreatedAt;
        if (currentEntityId !== entityId ||
          (remoteTime > 0 && localBook.shelfModifiedTime > remoteTime)) {
          CloudSyncCoordinator.protectedLocalBooksDuringSync++;
          console.warn(`已忽略过期书架删除记录: ${localBook.bookUrl}`);
          return;
        }
      }
      await db.deleteBook(entityState.localKey, 'cloud_remote_delete');
    } else if (entityType === 'book_group' && entityState.localKey) {
      const groups = await db.getCustomBookGroups();
      const group = groups.find((item: BookGroup) => item.groupName === entityState.localKey);
      if (group) {
        await db.deleteBookGroup(group.groupId);
      }
    } else if (entityType === 'bookmark') {
      const bookmarks = await db.getAllBookmarks();
      for (const bookmark of bookmarks) {
        if (CloudSyncCoordinator.identity('bookmark',
          CloudSyncCoordinator.bookmarkKey(bookmark)) === entityId) {
          await db.deleteBookmark(bookmark.id);
          break;
        }
      }
    } else if (entityType === CloudSyncCoordinator.ANNOTATION_ENTITY_TYPE) {
      const annotations = await db.getAllBookAnnotations();
      const ids = annotations.filter((annotation: BookAnnotation) => CloudSyncCoordinator.identity('annotation',
        CloudSyncCoordinator.annotationKey(annotation.bookUrl, annotation.createTime)) === entityId)
        .map((annotation: BookAnnotation): number => annotation.id);
      await db.deleteBookAnnotationsById(ids);
    } else if (entityType === CloudSyncCoordinator.MARK_ENTITY_TYPE) {
      let workKey = entityState.localKey;
      if (!workKey) {
        const marks = await db.getAllBookMarks();
        const matched = marks.find((mark: BookMark): boolean =>
          CloudSyncCoordinator.identity('mark', mark.workKey) === entityId);
        workKey = matched ? matched.workKey : '';
      }
      if (workKey) {
        await db.deleteBookMark(workKey);
        CloudSyncCoordinator.notifyMarksChanged();
      }
    } else if (entityType === CloudSyncCoordinator.MERGE_ENTITY_TYPE) {
      await CloudSyncCoordinator.applyMergeDelete(context, entityId, entityState.localKey);
    } else if (entityType === 'replace_rule') {
      const ruleId = Number(entityState.localKey || entityId.replace(/^rule_/, ''));
      const rules = await ReaderReplaceRuleStore.load(context, true);
      await ReaderReplaceRuleStore.save(
        context,
        rules.filter((rule: ReaderReplaceRule) => rule.id !== ruleId)
      );
    } else if (entityType === 'book_source') {
      let bookSourceUrl = entityState.localKey;
      if (!bookSourceUrl) {
        const sources = await db.getAllBookSources();
        const matched = sources.find((source: BookSource) =>
          CloudSyncCoordinator.identity('source', source.bookSourceUrl) === entityId);
        bookSourceUrl = matched?.bookSourceUrl || '';
      }
      if (bookSourceUrl) {
        await db.deleteBookSourceForSync(bookSourceUrl);
        CloudSyncCoordinator.notifyBookSourcesChanged();
      }
    }
  }

  private static async applyMergeDelete(context: Context, entityId: string, localKey: string): Promise<void> {
    const current = await ReadWorkMergeStore.loadState(context);
    const titles = await ReadWorkMergeStore.loadIgnoredTitles(context);
    const key = localKey || ReadWorkMergeSync.keyMatching(current, titles,
      (candidate: string): boolean => CloudSyncCoordinator.identity('merge', candidate) === entityId);
    const memberPrefix = ReadWorkMergeSync.memberKey('');
    const ignorePrefix = ReadWorkMergeSync.ignoreKey('');
    if (key.startsWith(memberPrefix)) {
      const work = key.substring(memberPrefix.length);
      if (ReadWorkMergeSync.links(current).has(work)) {
        await ReadWorkMergeStore.saveState(context, ReadWorkMergeSync.removeMember(current, work));
      }
    } else if (key.startsWith(ignorePrefix)) {
      const title = key.substring(ignorePrefix.length);
      if (titles.includes(title)) {
        await ReadWorkMergeStore.saveIgnoredTitles(context, titles.filter((item: string): boolean => item !== title));
        ReadWorkMergeStore.notifyChanged();
      }
    }
  }

  /**
   * 一轮同步结束后还凑不成组的合并项（对方的主作品已不在云端等）不再等，从本机去掉；
   * 记一次本机改动，下一次同步把它们在云端也删掉。
   */
  private static async dropMergeOrphans(context: Context): Promise<void> {
    if (!CloudSyncCoordinator.mergeSyncAvailable()) return;
    const current = await ReadWorkMergeStore.loadState(context);
    if (current.orphans.length === 0) return;
    const next = new ReadWorkMergeState();
    next.groups = current.groups;
    await ReadWorkMergeStore.saveState(context, next);
    CloudSyncChangeTracker.markDataChanged();
  }

  private static async restoreGroup(db: AppDatabase, payload: BookGroupSyncPayload): Promise<BookGroup | null> {
    if (!payload.name?.trim()) {
      return null;
    }
    const groups = await db.getCustomBookGroups();
    let group = groups.find((item: BookGroup) => item.groupName === payload.name) || null;
    if (!group) {
      group = await db.addBookGroup(payload.name);
    }
    if (!group) {
      return null;
    }
    group.order = Math.max(0, Math.floor(Number(payload.order) || 0));
    group.show = payload.show !== false;
    group.enableRefresh = payload.enableRefresh !== false;
    if (typeof payload.pinned === 'boolean') {
      group.pinned = payload.pinned;
    }
    await db.restoreBookGroup(group);
    return group;
  }

  private static async restoreBook(db: AppDatabase, payload: BookshelfSyncPayload): Promise<void> {
    if (!payload.bookUrl || !payload.origin || payload.origin === 'local') {
      return;
    }
    const identityProbe = new Book();
    identityProbe.bookUrl = payload.bookUrl;
    identityProbe.origin = payload.origin;
    const existing = await db.getBook(payload.bookUrl) ||
      await db.getBookByIdentityKey(BookIdentity.keyOfBook(identityProbe));
    const book = existing || new Book();
    // Keep the current local URL when only a rotating aggregation host changed.
    book.bookUrl = existing?.bookUrl || payload.bookUrl;
    book.tocUrl = payload.tocUrl || '';
    book.origin = payload.origin;
    book.originName = payload.originName || '';
    book.name = payload.name || '';
    book.author = payload.author || '';
    book.kind = payload.kind || '';
    book.status = payload.status || '';
    book.customTag = payload.customTag || '';
    book.coverUrl = payload.coverUrl || '';
    book.customCoverUrl = payload.customCoverUrl || '';
    book.intro = payload.intro || '';
    book.customIntro = payload.customIntro || '';
    book.charset = payload.charset || '';
    book.type = Math.floor(Number(payload.type) || 0);
    if (payload.mediaTab === BookTypeSupport.CATEGORY_VIDEO && !BookTypeSupport.isVideo(book)) {
      book.putVariable('tab', BookTypeSupport.CATEGORY_VIDEO);
    }
    book.isPinned = payload.isPinned === true;
    book.latestChapterTitle = payload.latestChapterTitle || '';
    book.updateTime = payload.updateTime || '';
    book.latestChapterTime = Math.max(0, Math.floor(Number(payload.latestChapterTime) || 0));
    const remoteUpdateTime = Number(payload.confirmedChapterUpdateTime);
    book.confirmedChapterUpdateTime = Math.max(existing?.confirmedChapterUpdateTime || 0,
      Number.isFinite(remoteUpdateTime) ? Math.max(0, Math.floor(remoteUpdateTime)) : 0);
    book.totalChapterNum = Math.max(0, Math.floor(Number(payload.totalChapterNum) || 0));
    book.wordCount = payload.wordCount || '';
    book.canUpdate = payload.canUpdate !== false;
    book.order = Math.floor(Number(payload.order) || 0);
    book.originOrder = Math.floor(Number(payload.originOrder) || 0);
    // 旧版客户端传来的书没有本书替换净化状态，按它的 useReplaceRule 补上，不当新书默认关闭。
    book.readConfig = ReaderReplaceBookState.withLegacyState(payload.readConfig || null);
    book.pendingAddToShelf = false;
    book.shelfModifiedTime = Math.max(
      existing?.shelfModifiedTime || 0,
      Math.max(0, Math.floor(Number(payload.shelfModifiedTime) || 0)));
    if (payload.groupName) {
      const group = await CloudSyncCoordinator.restoreGroup(db, {
        name: payload.groupName,
        order: 0,
        show: true,
        enableRefresh: true
      });
      book.group = group?.groupId || 0;
    } else {
      book.group = 0;
    }
    await db.restoreBook(book);
  }

  private static bookmarkFromPayload(payload: BookmarkSyncPayload): Bookmark {
    const bookmark = new Bookmark();
    bookmark.bookUrl = payload.bookUrl || '';
    bookmark.bookName = payload.bookName || '';
    bookmark.bookAuthor = payload.bookAuthor || '';
    bookmark.chapterIndex = Math.floor(Number(payload.chapterIndex) || 0);
    bookmark.chapterName = payload.chapterName || '';
    bookmark.pageIndex = Math.floor(Number(payload.pageIndex) || 0);
    bookmark.startPos = Math.floor(Number(payload.startPos) || 0);
    bookmark.endPos = Math.floor(Number(payload.endPos) || 0);
    bookmark.content = payload.content || '';
    bookmark.createTime = Math.max(0, Math.floor(Number(payload.createTime) || 0));
    return bookmark;
  }

  private static bookmarkKey(bookmark: Bookmark): string {
    return `${bookmark.bookUrl}\n${bookmark.chapterIndex}\n${bookmark.pageIndex}\n` +
      `${bookmark.startPos}\n${bookmark.createTime}`;
  }

  private static markPayload(mark: BookMark): BookMarkSyncPayload {
    const payload = new BookMarkSyncPayload();
    payload.workKey = mark.workKey;
    payload.bookName = mark.bookName;
    payload.author = mark.author;
    // 本地书的地址是本机路径，换台设备没有意义；只带网络地址。
    const online = /^https?:\/\//i.test(mark.bookUrl) && !!mark.origin && mark.origin !== 'local';
    payload.bookUrl = online ? mark.bookUrl : '';
    payload.origin = online ? mark.origin : '';
    payload.originName = online ? mark.originName : '';
    payload.coverUrl = /^https?:\/\//i.test(mark.coverUrl) ? mark.coverUrl : '';
    payload.bookType = mark.bookType;
    payload.rating = mark.rating;
    payload.status = mark.status;
    payload.categories = mark.categories.slice();
    payload.review = mark.review;
    payload.createTime = mark.createTime;
    payload.updateTime = mark.updateTime;
    payload.finishTime = mark.finishTime;
    return payload;
  }

  private static annotationKey(bookUrl: string, createTime: number): string {
    return `${bookUrl}\n${createTime}`;
  }

  private static annotationPayload(annotation: BookAnnotation): BookAnnotationSyncPayload {
    const payload = new BookAnnotationSyncPayload();
    payload.bookUrl = annotation.bookUrl;
    payload.bookName = annotation.bookName;
    payload.chapterIndex = annotation.chapterIndex;
    payload.chapterName = annotation.chapterName;
    payload.start = annotation.start;
    payload.end = annotation.end;
    payload.quote = annotation.quote;
    payload.prefix = annotation.prefix;
    payload.suffix = annotation.suffix;
    payload.color = annotation.color;
    payload.style = annotation.style;
    payload.note = annotation.note;
    payload.excerpt = annotation.excerpt;
    payload.createTime = annotation.createTime;
    payload.updateTime = annotation.updateTime;
    return payload;
  }

  private static annotationFromPayload(payload: BookAnnotationSyncPayload): BookAnnotation {
    const annotation = new BookAnnotation();
    annotation.bookUrl = payload.bookUrl || '';
    annotation.bookName = payload.bookName || '';
    annotation.chapterIndex = Math.max(0, Math.floor(Number(payload.chapterIndex) || 0));
    annotation.chapterName = payload.chapterName || '';
    annotation.start = Math.max(0, Math.floor(Number(payload.start) || 0));
    annotation.end = Math.max(annotation.start, Math.floor(Number(payload.end) || 0));
    annotation.quote = payload.quote || '';
    annotation.prefix = payload.prefix || '';
    annotation.suffix = payload.suffix || '';
    annotation.color = payload.color || '';
    annotation.style = payload.style || '';
    annotation.note = payload.note || '';
    annotation.excerpt = payload.excerpt === true;
    annotation.createTime = Math.max(0, Math.floor(Number(payload.createTime) || 0));
    annotation.updateTime = Math.max(0, Math.floor(Number(payload.updateTime) || 0));
    return annotation;
  }

  private static bookSourcePayload(source: BookSource): BookSourceSyncPayload {
    const payload = new BookSourceSyncPayload();
    payload.bookSourceUrl = source.bookSourceUrl || '';
    payload.bookSourceName = source.bookSourceName || '';
    payload.bookSourceType = Math.floor(Number(source.bookSourceType) || 0);
    payload.bookSourceGroup = source.bookSourceGroup || '';
    payload.bookSourceComment = source.bookSourceComment || '';
    payload.loginUrl = source.loginUrl || '';
    payload.loginUi = source.loginUi || '';
    payload.loginCheckJs = source.loginCheckJs || '';
    payload.loginHeader = CloudSyncCoordinator.loginHeaderForSync(source.loginHeader);
    payload.bookUrlPattern = source.bookUrlPattern || '';
    payload.searchUrl = source.searchUrl || '';
    payload.exploreUrl = source.exploreUrl || '';
    payload.jsLib = source.jsLib || '';
    payload.header = CloudSyncCoordinator.sanitizeBookSourceHeader(source.header);
    // entity() 会立即序列化 payload；这里再做一次 JSON 深拷贝只会在大量书源同步时
    // 额外制造整批规则的临时副本。
    payload.bookListRule = source.bookListRule || new BookListRule();
    payload.searchRule = source.searchRule || new SearchRule();
    payload.exploreRule = source.exploreRule || new ExploreRule();
    payload.bookInfoRule = source.bookInfoRule || new BookInfoRule();
    payload.tocRule = source.tocRule || new TocRule();
    payload.contentRule = source.contentRule || new ContentRule();
    payload.variableComment = source.variableComment || '';
    payload.respondTime = Math.max(0, Math.floor(Number(source.respondTime) || 180000));
    payload.customOrder = Math.max(0, Math.floor(Number(source.customOrder) || 0));
    payload.customButton = source.customButton === true;
    payload.eventListener = source.eventListener === true;
    payload.isPinned = source.isPinned === true;
    payload.enabled = source.enabled !== false;
    payload.enabledExplore = source.enabledExplore !== false;
    payload.isLocked = source.isLocked === true;
    payload.weight = Math.floor(Number(source.weight) || 0);
    payload.concurrentRate = source.concurrentRate || '';
    payload.enabledCookieJar = source.enabledCookieJar !== false;
    return payload;
  }

  private static async bookSourceFromPayload(db: AppDatabase,
    payload: BookSourceSyncPayload): Promise<BookSource | null> {
    const bookSourceUrl = (payload.bookSourceUrl || '').trim();
    if (!bookSourceUrl) {
      return null;
    }
    const existing = await db.getBookSource(bookSourceUrl);
    const source = new BookSource();
    source.bookSourceUrl = bookSourceUrl;
    source.bookSourceName = payload.bookSourceName || '';
    source.bookSourceType = Math.floor(Number(payload.bookSourceType) || 0);
    source.bookSourceGroup = payload.bookSourceGroup || '';
    source.bookSourceComment = payload.bookSourceComment || '';
    source.loginUrl = payload.loginUrl || '';
    source.loginUi = payload.loginUi || '';
    source.loginCheckJs = payload.loginCheckJs || '';
    // 登录状态（登录密钥、登录表单里的账号密码与脚本运行状态）只属于本机：已有的书源一律保留本机的，
    // 云端旧密钥不能盖掉本机刚登录拿到的新密钥，也不能清空本机保存的账号。
    source.loginHeader = existing ? (existing.loginHeader || '') :
      CloudSyncCoordinator.loginHeaderForSync(payload.loginHeader || '');
    source.loginInfo = existing?.loginInfo || '';
    source.rawSourceJson = existing?.rawSourceJson || '';
    source.bookUrlPattern = payload.bookUrlPattern || '';
    source.searchUrl = payload.searchUrl || '';
    source.exploreUrl = payload.exploreUrl || '';
    source.jsLib = payload.jsLib || '';
    source.header = CloudSyncCoordinator.mergeLocalSensitiveHeaders(
      payload.header || '', existing?.header || '');
    source.bookListRule = payload.bookListRule || new BookListRule();
    source.searchRule = payload.searchRule || new SearchRule();
    source.exploreRule = payload.exploreRule || new ExploreRule();
    source.bookInfoRule = payload.bookInfoRule || new BookInfoRule();
    source.tocRule = payload.tocRule || new TocRule();
    source.contentRule = payload.contentRule || new ContentRule();
    source.variableComment = payload.variableComment || '';
    source.variable = existing?.variable || '';
    // This is local bookkeeping, not a remote content version. Refreshing it on every restore
    // makes the reader's cache identity change even when login/variable state is unchanged.
    source.lastUpdateTime = existing?.lastUpdateTime || 0;
    source.respondTime = Math.max(0, Math.floor(Number(payload.respondTime) || 180000));
    source.customOrder = Math.max(0, Math.floor(Number(payload.customOrder) || 0));
    source.customButton = payload.customButton === true;
    source.eventListener = payload.eventListener === true;
    source.isPinned = payload.isPinned === true;
    source.enabled = payload.enabled !== false;
    source.enabledExplore = payload.enabledExplore !== false;
    source.isLocked = payload.isLocked === true;
    source.validationStatus = existing?.validationStatus || BookSource.VALIDATION_UNCHECKED;
    source.weight = Math.floor(Number(payload.weight) || 0);
    source.concurrentRate = payload.concurrentRate || '';
    source.enabledCookieJar = payload.enabledCookieJar !== false;
    return source;
  }

  /**
   * 登录密钥只在是请求头 JSON 时同步其中的非敏感字段。书源常把登录接口返回的令牌原样存成字符串，
   * 它是本机这次登录的凭据：同步出去会让别的设备用上本机的会话，改密码后旧令牌还会被拉回来。
   */
  private static loginHeaderForSync(raw: string): string {
    const value = (raw || '').trim();
    if (!value.startsWith('{')) return '';
    try {
      const parsed = JSON.parse(value) as Record<string, Object>;
      if (!parsed || Array.isArray(parsed) || typeof parsed !== 'object') return '';
    } catch (e) {
      return '';
    }
    return CloudSyncCoordinator.sanitizeBookSourceHeader(value);
  }

  private static sanitizeBookSourceHeader(raw: string): string {
    const value = (raw || '').trim();
    if (!value) {
      return '';
    }
    try {
      const parsed = JSON.parse(value) as Record<string, Object>;
      if (parsed && !Array.isArray(parsed)) {
        const sanitized: Record<string, Object> = {};
        for (const key of Object.keys(parsed)) {
          if (!CloudSyncCoordinator.isSensitiveHeaderName(key)) {
            sanitized[key] = parsed[key];
          }
        }
        return JSON.stringify(sanitized);
      }
    } catch (e) {
    }
    return CloudSyncCoordinator.containsSensitiveHeader(value) ? '' : value;
  }

  private static mergeLocalSensitiveHeaders(remoteRaw: string, localRaw: string): string {
    const remote = remoteRaw || '';
    const local = localRaw || '';
    if (!local) {
      return remote;
    }
    try {
      const remoteHeaders = JSON.parse(remote || '{}') as Record<string, Object>;
      const localHeaders = JSON.parse(local) as Record<string, Object>;
      if (remoteHeaders && localHeaders &&
        !Array.isArray(remoteHeaders) && !Array.isArray(localHeaders)) {
        const merged: Record<string, Object> = {};
        for (const key of Object.keys(remoteHeaders)) {
          merged[key] = remoteHeaders[key];
        }
        for (const key of Object.keys(localHeaders)) {
          if (CloudSyncCoordinator.isSensitiveHeaderName(key)) {
            merged[key] = localHeaders[key];
          }
        }
        return JSON.stringify(merged);
      }
    } catch (e) {
    }
    return CloudSyncCoordinator.containsSensitiveHeader(local) ? local : remote;
  }

  private static containsSensitiveHeader(value: string): boolean {
    return /(^|[\s{,;"'])(cookie|authorization|proxy-authorization|x-api-key|api-key)\s*[:=]/i
      .test(value || '');
  }

  private static isSensitiveHeaderName(name: string): boolean {
    const normalized = (name || '').toLowerCase().replace(/[-_\s]/g, '');
    return normalized === 'cookie' ||
      normalized === 'authorization' ||
      normalized === 'proxyauthorization' ||
      normalized === 'xapikey' ||
      normalized === 'apikey';
  }

  private static notifyBookSourcesChanged(): void {
    if (CloudSyncCoordinator.notifyBatchDepth > 0) {
      CloudSyncCoordinator.pendingSourceNotify = true;
      return;
    }
    const revision = AppStorage.get<number>('bookSourceOrderRevision') || 0;
    AppStorage.setOrCreate('bookSourceOrderRevision', revision + 1);
  }

  private static notifyMarksChanged(): void {
    if (CloudSyncCoordinator.notifyBatchDepth > 0) {
      CloudSyncCoordinator.pendingMarkNotify = true;
      return;
    }
    BookMarkService.notifyChanged();
  }

  private static flushBatchedNotifications(): void {
    if (CloudSyncCoordinator.pendingSourceNotify) {
      CloudSyncCoordinator.pendingSourceNotify = false;
      CloudSyncCoordinator.notifyBookSourcesChanged();
    }
    if (CloudSyncCoordinator.pendingMarkNotify) {
      CloudSyncCoordinator.pendingMarkNotify = false;
      BookMarkService.notifyChanged();
    }
  }

  private static entity(entityType: string, entityId: string, payload: Object,
    localKey: string, label: string = ''): LocalSyncEntity {
    const result = new LocalSyncEntity();
    result.entityType = entityType;
    result.entityId = entityId;
    result.payloadJson = jsonbSafeJson(JSON.stringify(payload));
    // 内容摘要由 fillContentHashes 一批在后台线程里补上（buildLocalEntities / buildPreferenceEntities）。
    result.contentHash = '';
    result.localKey = localKey;
    result.label = label;
    return result;
  }

  private static rejectionIssue(ack: CloudSyncAcknowledgement,
    entity: LocalSyncEntity | undefined): CloudSyncIssue {
    const entityType = entity ? entity.entityType : '';
    const typeLabel = CloudSyncCoordinator.entityTypeLabel(entityType);
    const name = entity && entity.label ? entity.label.trim() : '';
    const deleting = !!entity && !entity.payloadJson;
    const title = `${typeLabel}${name ? `“${name}”` : ''}${deleting ? '删除未同步' : '未能上传'}`;
    const issue = CloudSyncIssueStore.create(
      entityType === 'book_source' ? CloudSyncIssueStore.KIND_BOOK_SOURCE : CloudSyncIssueStore.KIND_REJECTED,
      `reject:${entityType}:${entity ? entity.entityId : ack.opId}:${ack.error?.code || ''}`,
      title,
      ack.error?.message || '服务端拒收了这项数据');
    if (entity && entityType === 'book_source') issue.sourceUrl = entity.localKey;
    if (entity && entity.payloadJson) {
      issue.bytes = new util.TextEncoder().encodeInto(entity.payloadJson).byteLength;
    }
    return issue;
  }

  /** The items to leave out when an exchange failed only because the request was too large. */
  private static oversizedItemsOf(error: Object, batch: CloudSyncOperation[],
    entities: LocalSyncEntity[]): OversizedSyncItem[] {
    if (!(error instanceof AccountApiError)) return [];
    if (error.errorCode === 'SYNC_PAYLOAD_TOO_LARGE') {
      return CloudSyncCoordinator.oversizedItems(error.message || '单项同步数据过大', batch, entities);
    }
    if (error.errorCode === 'REQUEST_TOO_LARGE') {
      // The route's body limit fires before the per-item check, and its generic message
      // speaks of files. Batches stay well under that limit unless a single item is oversized.
      return CloudSyncCoordinator.oversizedItems('超过了同步请求的大小上限', batch, entities);
    }
    return [];
  }

  /**
   * The server rejects the whole request when one item exceeds its size limit, so no
   * acknowledgement names it. Measure the batch locally against the limit quoted in the message.
   */
  private static oversizedItems(message: string, batch: CloudSyncOperation[],
    entities: LocalSyncEntity[]): OversizedSyncItem[] {
    const match = /不能超过\s*(\d+)\s*KB/i.exec(message);
    const limitBytes = match ? Number(match[1]) * 1024 : 0;
    const encoder = new util.TextEncoder();
    const sized: OversizedSyncItem[] = [];
    for (const operation of batch) {
      if (operation.operation !== 'upsert') continue;
      const entity = entities.find((item: LocalSyncEntity) =>
        item.entityType === operation.entityType && item.entityId === operation.entityId);
      if (!entity || !entity.payloadJson) continue;
      sized.push(new OversizedSyncItem(operation, entity, encoder.encodeInto(entity.payloadJson).byteLength,
        message, false));
    }
    // 服务端书源上限从来不低于 512KB（终身超级会员 960KB），报更小的上限说的是批里的其他数据，
    // 书源再大也不是这次的原因，不能跟着跳过。
    const result = sized.filter((item: OversizedSyncItem) => limitBytes > 0 && item.bytes > limitBytes &&
      (item.entity.entityType !== 'book_source' || limitBytes >= CloudSyncCoordinator.MIN_BOOK_SOURCE_LIMIT_BYTES));
    if (result.length === 0 && sized.length > 0) {
      // Limit unknown or every item measured under it: the largest item is the cause, certainly
      // so when the batch holds only that one item.
      let largest = sized[0];
      for (const item of sized) {
        if (item.bytes > largest.bytes) largest = item;
      }
      largest.guessed = sized.length > 1;
      result.push(largest);
    }
    return result;
  }

  private static oversizedIssue(entity: LocalSyncEntity, bytes: number, message: string,
    guessed: boolean): CloudSyncIssue {
    const name = entity.label ? `“${entity.label.trim()}”` : '';
    const issue = CloudSyncIssueStore.create(
      entity.entityType === 'book_source' ? CloudSyncIssueStore.KIND_BOOK_SOURCE : CloudSyncIssueStore.KIND_REJECTED,
      `oversize:${entity.entityType}:${entity.entityId}`,
      `${CloudSyncCoordinator.entityTypeLabel(entity.entityType)}${name}过大，已跳过`,
      guessed ? `${message}。这是本次同步中最大的一项，可能是它超出了限额，已先跳过，其他数据照常同步。` :
        `${message}。它不会上传到云端，其他数据照常同步；删除或精简后会在下次同步时上传。`);
    issue.bytes = bytes;
    if (entity.entityType === 'book_source') issue.sourceUrl = entity.localKey;
    return issue;
  }

  private static entityTypeLabel(entityType: string): string {
    switch (entityType) {
      case 'book_group': return '书架分组';
      case 'bookshelf_item': return '书架书籍';
      case 'reading_progress': return '阅读进度';
      case 'bookmark': return '书签';
      case 'book_annotation': return '划线';
      case 'book_mark': return '书籍标记';
      case 'read_work_merge': return '阅读记录合并';
      case 'reader_layout': return '本机排版';
      case 'book_source': return '书源';
      case 'reader_settings': return '阅读设置';
      case 'replace_rule': return '替换规则';
      case 'theme_settings': return '主题设置';
      case 'appearance_mode': return '显示模式';
      case 'bookshelf_display': return '书架布局';
      case 'search_preferences': return '搜索设置';
      case 'custom_theme_schemes': return '自定义主题';
      default: return '同步数据';
    }
  }

  private static async recordIssues(context: Context, userId: string, issues: CloudSyncIssue[]): Promise<void> {
    try {
      await CloudSyncIssueStore.record(context, userId, issues);
    } catch (e) {
      console.warn('记录同步问题失败:', e);
    }
  }

  /**
   * 实体标识是键的摘要，每次同步对每个实体都要算一遍，应用远端删除时还要对整表逐行算来找对应的那条；
   * 键不变结果就不变，记住它。
   */
  private static identity(prefix: string, value: string): string {
    const memoKey = `${prefix}\u0001${value}`;
    const known = CloudSyncCoordinator.identityMemo.get(memoKey);
    if (known !== undefined) return known;
    const id = `${prefix}_${CloudSyncCoordinator.digest(value)}`;
    if (CloudSyncCoordinator.identityMemo.size >= 50000) CloudSyncCoordinator.identityMemo.clear();
    CloudSyncCoordinator.identityMemo.set(memoKey, id);
    return id;
  }

  private static digest(value: string): string {
    const md = cryptoFramework.createMd('SHA256');
    md.updateSync({ data: CloudSyncCoordinator.textEncoder.encodeInto(value) });
    const data = md.digestSync().data;
    let result = '';
    for (const byte of data) {
      result += byte.toString(16).padStart(2, '0');
    }
    return result;
  }

  private static entityPriority(entityType: string): number {
    if (entityType === 'book_group') return 0;
    if (entityType === 'book_source') return 1;
    if (entityType === 'bookshelf_item') return 2;
    if (entityType === 'reading_progress') return 3;
    if (entityType === 'bookmark') return 4;
    if (entityType === 'book_annotation') return 4;
    if (entityType === 'read_work_merge') return 4;
    if (entityType === 'reader_settings') return 5;
    if (entityType === 'replace_rule') return 6;
    if (entityType === 'theme_settings') return 7;
    if (entityType === 'appearance_mode') return 8;
    if (entityType === 'bookshelf_display') return 9;
    if (entityType === 'search_preferences') return 10;
    if (entityType === 'custom_theme_schemes') return 11;
    if (entityType === 'reader_layout') return 12;
    return 20;
  }

  private static scopeAllows(settings: CloudSyncSettings, entityType: string): boolean {
    if (entityType === 'book_source') {
      return settings.bookSourcesEnabled && WebParseSettingsStore.enabled();
    }
    if (entityType === 'book_group' ||
      entityType === 'bookshelf_item' ||
      entityType === 'reading_progress' ||
      entityType === 'bookmark' ||
      entityType === 'book_annotation' ||
      entityType === 'book_mark' ||
      entityType === 'read_work_merge') {
      return settings.readingDataEnabled;
    }
    if (entityType === 'reader_settings' ||
      entityType === 'replace_rule' ||
      entityType === 'theme_settings' ||
      entityType === 'custom_theme_schemes' ||
      entityType === 'reader_layout') {
      return settings.readingPreferencesEnabled;
    }
    if (entityType === 'appearance_mode' ||
      entityType === 'bookshelf_display' ||
      entityType === 'search_preferences') {
      return settings.applicationPreferencesEnabled;
    }
    return false;
  }

  private static validateResponse(response: CloudSyncExchangeResponse): void {
    if (!response || response.protocolVersion !== 1 ||
      !Number.isSafeInteger(Number(response.nextCursor)) ||
      Number(response.nextCursor) < 0) {
      throw new Error('同步服务返回的数据格式异常');
    }
  }
}
