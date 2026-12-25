import { ReaderCacheCoordinator } from '../../core/book/ReaderCacheCoordinator';
import { ReaderImageReferences } from '../../core/book/ReaderImageReferences';
import { ChapterWordCounts } from '../../core/book/ChapterWordCounts';
import { EpubChapterPlanner } from '../../core/book/EpubChapterPlanner';
import { CachedChapterAssignment, CachedChapterRealign, CachedChapterRow, ChapterBookmarkSlot } from '../../core/book/CachedChapterRealign';
import relationalStore from '@ohos.data.relationalStore';
import fs from '@ohos.file.fs';
import { Book, BookChapter, BookSource, BookGroup, Bookmark, SearchKeyword, ExploreRule, TocRule, ContentRule,
  BookSourceRuntimePersistence } from '@legado/sourceengine';
import { Context } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { CloudSyncChangeTracker } from '../../account/CloudSyncChangeTracker';
import { BookAnnotation, BookAnnotationStyles } from '../reader/BookAnnotation';
import { BookMark, BookMarkRules } from '../book/BookMark';
import { SourceGroupName } from '../../utils/SourceGroupName';
import { BookIdentity } from '../../utils/BookIdentity';
import { ReaderReplaceBookState } from '../../core/reader/ReaderReplaceBookState';
import { BookReadStatsRecord } from '../../core/stats/BookReadStats';
import { TicketStatsRow } from '../../core/ticket/ReadingTicket';
import { ReadStatsPendingUpload, ReadStatsSyncPayload, ReadStatsSyncChange,
  ReadStatsSyncAck } from '../../core/stats/ReadStatsSyncModels';

interface ColumnMigration {
  table: string;
  column: string;
  definition: string;
}

/** 本机列表管理状态，与排序在同一事务内保存。 */
export interface BookSourcePositionUpdate {
  bookSourceUrl: string;
  isPinned: boolean;
  isBottom: boolean;
}

export class CachedContentEntry {
  rowId: number = 0;
  chapterIndex: number = 0;
  revision: number = 0;
  pinned: boolean = false;
  content: string = '';
  bookUrl: string = '';
  bytes: number = 0;
  usedAt: number = 0;
}

export class CachedContentRemoval {
  removed: number = 0;
  releasedBytes: number = 0;
}

export class ReaderImageResource {
  path: string = '';
  sourceUrl: string = '';
  raw: string = '';
  imageIndex: number = 0;
  bytes: number = 0;
  usedAt: number = 0;
  state: string = 'ready';
}

/** 有声书离线下载的一章音频。path 是 filesDir 下的绝对路径。 */
export class AudioOfflineFile {
  bookUrl: string = '';
  chapterIndex: number = 0;
  chapterUrl: string = '';
  chapterTitle: string = '';
  path: string = '';
  bytes: number = 0;
  createdAt: number = 0;
  /** 下载时书的音色（book 变量 custom），换音色后旧文件不再算数。 */
  voice: string = '';
  /** 边听边下自动下载的，听完可以自动删；手动下载的永远不自动删。 */
  auto: boolean = false;
}

export class AudioOfflineUsage {
  bytes: number = 0;
  books: number = 0;
  chapters: number = 0;
  autoBytes: number = 0;
}

export class ReaderPaginationCacheRecord {

  starts: number[] = [];
  ends: number[] = [];
}

class ReaderPaginationCacheWrite {
  bookUrl: string = '';
  chapterIndex: number = 0;
  layoutKey: string = '';
  starts: number[] = [];
  ends: number[] = [];

  constructor(bookUrl: string, chapterIndex: number, layoutKey: string, starts: number[], ends: number[]) {
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
    this.layoutKey = layoutKey;
    this.starts = [...starts];
    this.ends = [...ends];
  }
}

class ChapterContentBuckets {
  chapters: relationalStore.ValuesBucket[] = [];
  contents: relationalStore.ValuesBucket[] = [];
}

class BookLifecycleMigrationRecord {
  bookUrl: string = '';
  identityKey: string = '';
  variable: string = '{}';
  pendingAddToShelf: boolean = false;
  shelfModifiedTime: number = 0;
}

export class ReadStatsEntry {
  /** 结算时生成，重试沿用同一 ID，不能重复累计。 */
  recordId: string = '';
  ownerId: string = '';
  deviceId: string = '';
  deviceName: string = '';
  startedAt: number = 0;
  timezoneOffset: number = 0;
  dayKey: string = '';
  bookUrl: string = '';
  durationMs: number = 0;
  lastReadAt: number = 0;
}

/**
 * 本地备份文件里的一条阅读时长记录，连同当时的书名、作者、封面快照；书不在书架上也能在统计里显示。
 * recordId 沿用原记录，导入时按它去重，同一份备份导入几次都不会重复累计。
 */
export class ReadStatsBackupRecord {
  recordId: string = '';
  deviceId: string = '';
  deviceName: string = '';
  bookUrl: string = '';
  bookKey: string = '';
  dayKey: string = '';
  durationMs: number = 0;
  startedAt: number = 0;
  lastReadAt: number = 0;
  timezoneOffset: number = 0;
  name: string = '';
  author: string = '';
  coverUrl: string = '';
  isPrivate: boolean = false;
}

export class ReadStatsRow {
  bookKey: string = '';
  deviceId: string = '';
  deviceName: string = '';
  name: string = '';
  author: string = '';
  coverUrl: string = '';
  onShelf: boolean = false;
  dayKey: string = '';
  bookUrl: string = '';
  durationMs: number = 0;
  /** 这一天这本书最后一次阅读的时间；旧版迁移来的记录可能是 0。 */
  lastReadAt: number = 0;
}

export class ReadStatsDeviceOption {
  deviceId: string = '';
  deviceName: string = '';
}

// 原生书源把定义存在 jsLib 里，并以这个键开头（见 NativeSourceSpec.pack）。
const NATIVE_SOURCE_JSLIB_HEAD: string = '{"nativeSource":';
const NATIVE_SOURCE_RULE_MARKER: string = 'native';

export class AppDatabase implements BookSourceRuntimePersistence {
  private static readonly BATCH_INSERT_CHUNK_SIZE: number = 400;
  /** 本地 EPUB/MOBI 章节还没有正文行时记的缓存时间（见 markLocalEpubChaptersAvailable），只表示“可离线读”。 */
  private static readonly LOCAL_CHAPTER_AVAILABLE_DATE: number = 1;
  private static instance: AppDatabase | null = null;
  /** 结果集 → 列名到列号，见 columnIndexMap；结果集关闭后随对象回收。 */
  private static resultSetColumns: WeakMap<relationalStore.ResultSet, Map<string, number>> =
    new WeakMap<relationalStore.ResultSet, Map<string, number>>();
  /**
   * 删书前回调：书和它的划线还在库里。票夹借它把封面和票上那句留一份（见 TicketKeepsake），
   * 所以调用方要在 deleteBook 之后再删本地书文件和封面缓存。失败不影响删书。
   */
  static beforeBookDelete: ((book: Book, reason: string) => Promise<void>) | null = null;
  private store: relationalStore.RdbStore | null = null;
  private initialized: boolean = false;
  private initPromise: Promise<void> | null = null;
  private readerPaginationPendingWrites: Map<string, ReaderPaginationCacheWrite> =
    new Map<string, ReaderPaginationCacheWrite>();
  private readerPaginationWriteTasks: Map<string, Promise<void>> = new Map<string, Promise<void>>();
  private bookProgressWriteTasks: Map<string, Promise<void>> = new Map<string, Promise<void>>();
  private latestBookProgressWriteTimes: Map<string, number> = new Map<string, number>();
  private readStatsWriteTask: Promise<void> = Promise.resolve();
  private databaseDirectory: string = '';
  private openedDatabaseName: string = '';
  cacheDatabaseName(): string { return this.openedDatabaseName; }
  cacheDatabaseDirectory(): string { return this.databaseDirectory; }
  private readonly DATABASE_NAME = 'legado.db';
  private readonly SCHEMA_VERSION = 30;

  /** 书源表每改一次（增删、规则、启停、分组、排序、变量与登录信息）加一；校验状态不算。只在本次运行内有意义。 */
  private static sourceRevision: number = 0;

  private constructor() {}

  /** 手里留着书源列表的页面用之前比一下，和读的时候不同就该重读。 */
  static bookSourceRevision(): number {
    return AppDatabase.sourceRevision;
  }

  private markBookSourcesChanged(): void {
    AppDatabase.sourceRevision++;
    CloudSyncChangeTracker.markBookSourceChanged();
  }

  static getInstance(): AppDatabase {
    if (!AppDatabase.instance) {
      AppDatabase.instance = new AppDatabase();
    }
    return AppDatabase.instance;
  }

  async init(context: Context, databaseName: string = this.DATABASE_NAME): Promise<void> {
    if (!/^[A-Za-z0-9_-]+\.db$/.test(databaseName)) throw new Error('Invalid database name');
    if ((this.store || this.initPromise) && this.openedDatabaseName !== databaseName) {
      throw new Error('A different database is already active');
    }
    if (this.initialized && this.store) {
      return;
    }
    if (this.initPromise) {
      await this.initPromise;
      return;
    }

    this.openedDatabaseName = databaseName;
    this.initPromise = this.initInternal(context, databaseName);
    try {
      await this.initPromise;
    } finally {
      this.initPromise = null;
    }
  }

  private async initInternal(context: Context, databaseName: string): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: databaseName,
      securityLevel: relationalStore.SecurityLevel.S1
    };

    this.store = await relationalStore.getRdbStore(context, config);
    this.databaseDirectory = context.databaseDir;
    await this.createTables();
    await this.store.executeSql(
      'CREATE TABLE IF NOT EXISTS reader_image_resources (path TEXT PRIMARY KEY, sourceUrl TEXT DEFAULT \'\', ' +
      'raw TEXT DEFAULT \'\', imageIndex INTEGER DEFAULT 0, bytes INTEGER DEFAULT 0, usedAt INTEGER DEFAULT 0, state TEXT DEFAULT \'ready\')');
    await this.store.executeSql('CREATE TABLE IF NOT EXISTS reader_image_refs (bookUrl TEXT, chapterIndex INTEGER, ' +
      'path TEXT, PRIMARY KEY(bookUrl, chapterIndex, path))');
    await this.store.executeSql('CREATE INDEX IF NOT EXISTS reader_image_refs_path ON reader_image_refs(path)');
    await this.store.executeSql('CREATE TABLE IF NOT EXISTS audio_offline_files (bookUrl TEXT, chapterIndex INTEGER, ' +
      'chapterUrl TEXT DEFAULT \'\', path TEXT, bytes INTEGER DEFAULT 0, createdAt INTEGER DEFAULT 0, ' +
      'voice TEXT DEFAULT \'\', auto INTEGER DEFAULT 0, chapterTitle TEXT DEFAULT \'\', ' +
      'PRIMARY KEY(bookUrl, chapterIndex))');
    // 一期建的表没有这几列；列迁移表在建表之前执行，所以单独补。
    await this.addColumnIfMissing({ table: 'audio_offline_files', column: 'voice', definition: "voice TEXT DEFAULT ''" });
    await this.addColumnIfMissing({ table: 'audio_offline_files', column: 'chapterTitle', definition: "chapterTitle TEXT DEFAULT ''" });
    await this.addColumnIfMissing({ table: 'audio_offline_files', column: 'auto', definition: 'auto INTEGER DEFAULT 0' });
    await this.initDefaultData();
    this.initialized = true;
  }

  async initWithContext(context: Context): Promise<void> {
    await this.init(context);
  }

  private async createTables(): Promise<void> {
    if (!this.store) return;

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS books (
        bookUrl TEXT PRIMARY KEY,
        tocUrl TEXT DEFAULT '',
        origin TEXT DEFAULT 'local',
        originName TEXT DEFAULT '',
        name TEXT DEFAULT '',
        author TEXT DEFAULT '',
        kind TEXT,
        status TEXT DEFAULT '',
        customTag TEXT,
        coverUrl TEXT,
        customCoverUrl TEXT,
        intro TEXT,
        customIntro TEXT,
        charset TEXT,
        type INTEGER DEFAULT 0,
        groupId INTEGER DEFAULT 0,
        isPinned INTEGER DEFAULT 0,
        latestChapterTitle TEXT,
        updateTime TEXT DEFAULT '',
        latestChapterTime INTEGER DEFAULT 0,
        confirmedChapterUpdateTime INTEGER DEFAULT 0,
        lastCheckTime INTEGER DEFAULT 0,
        lastCheckCount INTEGER DEFAULT 0,
        totalChapterNum INTEGER DEFAULT 0,
        durChapterTitle TEXT,
        durChapterIndex INTEGER DEFAULT 0,
        durChapterPos INTEGER DEFAULT 0,
        durChapterTime INTEGER DEFAULT 0,
        wordCount TEXT,
        canUpdate INTEGER DEFAULT 1,
        bookOrder INTEGER DEFAULT 0,
        originOrder INTEGER DEFAULT 0,
        variable TEXT,
        readConfig TEXT,
        syncTime INTEGER DEFAULT 0,
        identityKey TEXT DEFAULT '',
        pendingAddToShelf INTEGER DEFAULT 0,
        isPrivate INTEGER DEFAULT 0,
        shelfModifiedTime INTEGER DEFAULT 0
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_sources (
        bookSourceUrl TEXT PRIMARY KEY,
        bookSourceName TEXT DEFAULT '',
        bookSourceType INTEGER DEFAULT 0,
        bookSourceGroup TEXT DEFAULT '',
        bookSourceComment TEXT DEFAULT '',
        loginUrl TEXT DEFAULT '',
        loginUi TEXT,
        loginCheckJs TEXT DEFAULT '',
        loginHeader TEXT DEFAULT '',
        loginInfo TEXT DEFAULT '',
        rawSourceJson TEXT DEFAULT '',
        bookUrlPattern TEXT DEFAULT '',
        searchUrl TEXT DEFAULT '',
        exploreUrl TEXT DEFAULT '',
        jsLib TEXT DEFAULT '',
        header TEXT DEFAULT '',
        bookListRule TEXT DEFAULT '{}',
        searchRule TEXT DEFAULT '{}',
        exploreRule TEXT DEFAULT '{}',
        bookInfoRule TEXT DEFAULT '{}',
        tocRule TEXT DEFAULT '{}',
        contentRule TEXT DEFAULT '{}',
        variableComment TEXT DEFAULT '',
        variable TEXT DEFAULT '',
        lastUpdateTime INTEGER DEFAULT 0,
        respondTime INTEGER DEFAULT 180000,
        customOrder INTEGER DEFAULT 0,
        customButton INTEGER DEFAULT 0,
        eventListener INTEGER DEFAULT 0,
        isPinned INTEGER DEFAULT 0,
        isBottom INTEGER DEFAULT 0,
        addedTime INTEGER DEFAULT 0,
        enabled INTEGER DEFAULT 1,
        enabledExplore INTEGER DEFAULT 1,
        isLocked INTEGER DEFAULT 0,
        validationStatus INTEGER DEFAULT 0,
        weight INTEGER DEFAULT 0,
        concurrentRate TEXT DEFAULT '',
        enabledCookieJar INTEGER DEFAULT 1
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_chapters (
        url TEXT PRIMARY KEY,
        title TEXT DEFAULT '',
        bookUrl TEXT DEFAULT '',
        chapterIndex INTEGER DEFAULT 0,
        isVip INTEGER DEFAULT 0,
        isPay INTEGER DEFAULT 0,
        resourceUrl TEXT DEFAULT '',
        tag TEXT DEFAULT '',
        startOffset INTEGER DEFAULT 0,
        endOffset INTEGER DEFAULT 0,
        variable TEXT DEFAULT ''
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_contents (
        bookUrl TEXT DEFAULT '',
        chapterIndex INTEGER DEFAULT 0,
        chapterUrl TEXT DEFAULT '',
        chapterName TEXT DEFAULT '',
        content TEXT DEFAULT '',
        cacheDate INTEGER DEFAULT 0,
        pinned INTEGER DEFAULT 1,
        contentBytes INTEGER DEFAULT -1,
        accessDate INTEGER DEFAULT 0,
        contentChars INTEGER DEFAULT -1,
        PRIMARY KEY (bookUrl, chapterIndex)
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_groups (
        groupId INTEGER PRIMARY KEY,
        groupName TEXT DEFAULT '',
        groupOrder INTEGER DEFAULT 0,
        show INTEGER DEFAULT 1,
        enableRefresh INTEGER DEFAULT 1,
        pinned INTEGER DEFAULT 0
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS search_keywords (
        keyword TEXT PRIMARY KEY,
        usage INTEGER DEFAULT 0,
        lastUseTime INTEGER DEFAULT 0
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS reader_pagination_cache (
        bookUrl TEXT DEFAULT '',
        chapterIndex INTEGER DEFAULT 0,
        layoutKey TEXT DEFAULT '',
        starts TEXT DEFAULT '[]',
        ends TEXT DEFAULT '[]',
        updateTime INTEGER DEFAULT 0,
        PRIMARY KEY (bookUrl, chapterIndex, layoutKey)
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS bookmarks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bookUrl TEXT DEFAULT '',
        bookName TEXT DEFAULT '',
        bookAuthor TEXT DEFAULT '',
        chapterIndex INTEGER DEFAULT 0,
        chapterName TEXT DEFAULT '',
        pageIndex INTEGER DEFAULT 0,
        startPos INTEGER DEFAULT 0,
        endPos INTEGER DEFAULT 0,
        content TEXT DEFAULT '',
        createTime INTEGER DEFAULT 0,
        UNIQUE(bookUrl, chapterIndex, pageIndex)
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_annotations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bookUrl TEXT DEFAULT '',
        bookName TEXT DEFAULT '',
        chapterIndex INTEGER DEFAULT 0,
        chapterName TEXT DEFAULT '',
        startPos INTEGER DEFAULT 0,
        endPos INTEGER DEFAULT 0,
        quote TEXT DEFAULT '',
        prefix TEXT DEFAULT '',
        suffix TEXT DEFAULT '',
        color TEXT DEFAULT '',
        style TEXT DEFAULT '',
        note TEXT DEFAULT '',
        createTime INTEGER DEFAULT 0,
        updateTime INTEGER DEFAULT 0
      )
    `);

    // 书籍标记按作品存（见 BookMark）；建表语句每次启动都会跑，所以新表不需要升库版本。
    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_marks (
        workKey TEXT PRIMARY KEY,
        bookName TEXT DEFAULT '',
        author TEXT DEFAULT '',
        bookUrl TEXT DEFAULT '',
        origin TEXT DEFAULT '',
        originName TEXT DEFAULT '',
        coverUrl TEXT DEFAULT '',
        bookType INTEGER DEFAULT 0,
        rating INTEGER DEFAULT 0,
        status INTEGER DEFAULT 0,
        categories TEXT DEFAULT '[]',
        review TEXT DEFAULT '',
        createTime INTEGER DEFAULT 0,
        updateTime INTEGER DEFAULT 0,
        finishTime INTEGER DEFAULT 0
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS schema_meta (
        key TEXT PRIMARY KEY,
        value INTEGER DEFAULT 0
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS book_mutation_journal (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operation TEXT DEFAULT '',
        reason TEXT DEFAULT '',
        bookUrl TEXT DEFAULT '',
        identityKey TEXT DEFAULT '',
        pendingAddToShelf INTEGER DEFAULT 0,
        eventTime INTEGER DEFAULT 0,
        details TEXT DEFAULT ''
      )
    `);

    await this.store.executeSql(`
      CREATE TABLE IF NOT EXISTS read_stats (
        dayKey TEXT NOT NULL,
        bookUrl TEXT NOT NULL,
        durationMs INTEGER DEFAULT 0,
        lastReadAt INTEGER DEFAULT 0,
        PRIMARY KEY (dayKey, bookUrl)
      )
    `);

    const schemaVersion = await this.getSchemaVersion();
    if (schemaVersion < this.SCHEMA_VERSION) {
      await this.migrateTables();
      if (schemaVersion < 9) {
        await this.resetLegacyBookSourceValidationFailures();
      }
      if (schemaVersion < 14) {
        await this.repairOversizedImportedBookData();
      }
      if (schemaVersion < 15) {
        await this.migrateBookLifecycleMetadata();
      }
      if (schemaVersion < 22) {
        await this.migrateReadStats();
      }
      if (schemaVersion < 23) {
        await this.migrateReadStatsSync();
      }
      if (schemaVersion < 25) {
        await this.backfillBookSourceAddedTime();
      }
      if (schemaVersion < 30) {
        await this.migrateBookReplaceState();
      }
      await this.setSchemaVersion(this.SCHEMA_VERSION);
    }
    await this.createIndexes();
    // 不等：首次建要扫全表，用到这些索引的查询自己会等。
    this.ensureContentIndexes();
  }

  private async createIndexes(): Promise<void> {
    if (!this.store) return;
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_book_chapters_book_order ON book_chapters(bookUrl, chapterIndex)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_bookmarks_book_time ON bookmarks(bookUrl, createTime DESC)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_book_annotations_book ON book_annotations(bookUrl, chapterIndex)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_books_read_time ON books(durChapterTime DESC)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_books_identity_key ON books(identityKey)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_book_mutation_time ON book_mutation_journal(eventTime DESC)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_book_sources_enabled_order ON book_sources(enabled, isPinned DESC, customOrder)');
    await this.store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_book_sources_explore_order ON book_sources(enabled, enabledExplore, isPinned DESC, customOrder)');
  }

  /** 旧日汇总只导入一次。保留原表用于升级恢复，不再向原表写入。 */
  private async migrateReadStats(): Promise<void> {
    if (!this.store) return;
    await this.store.executeSql(`CREATE TABLE IF NOT EXISTS read_stats_books (
      bookUrl TEXT PRIMARY KEY, bookKey TEXT NOT NULL, name TEXT DEFAULT '',
      author TEXT DEFAULT '', coverUrl TEXT DEFAULT '', isPrivate INTEGER DEFAULT 0)`);
    await this.store.executeSql(`CREATE TABLE IF NOT EXISTS read_stats_records (
      recordId TEXT PRIMARY KEY, legacyKey TEXT UNIQUE, ownerId TEXT NOT NULL DEFAULT '',
      deviceId TEXT NOT NULL, deviceName TEXT DEFAULT '', bookUrl TEXT NOT NULL,
      bookKey TEXT NOT NULL, dayKey TEXT NOT NULL, durationMs INTEGER NOT NULL,
      startedAt INTEGER DEFAULT 0, lastReadAt INTEGER DEFAULT 0,
      timezoneOffset INTEGER DEFAULT 0, deletedAt INTEGER DEFAULT 0)`);
    await this.store.executeSql('CREATE INDEX IF NOT EXISTS idx_read_stats_scope ON ' +
      'read_stats_records(ownerId, deletedAt, dayKey, deviceId)');
    await this.store.executeSql('CREATE INDEX IF NOT EXISTS idx_read_stats_book ON read_stats_records(bookUrl)');
    const result = await this.store.querySql('SELECT DISTINCT bookUrl FROM read_stats');
    const urls: string[] = [];
    try {
      while (result.goToNextRow()) urls.push(result.getString(0));
    } finally { result.close(); }
    for (const url of urls) {
      const book = await this.getBook(url);
      if (book) await this.saveReadStatsBookSnapshot(book);
    }
    await this.store.executeSql(`INSERT OR IGNORE INTO read_stats_records
      (recordId, legacyKey, deviceId, deviceName, bookUrl, bookKey, dayKey, durationMs, lastReadAt)
      SELECT lower(hex(randomblob(16))), r.dayKey || ':' || r.bookUrl,
        'legacy-import', '历史导入', r.bookUrl, COALESCE(m.bookKey, r.bookUrl),
        r.dayKey, r.durationMs, r.lastReadAt
      FROM read_stats r LEFT JOIN read_stats_books m ON m.bookUrl = r.bookUrl
      WHERE r.durationMs > 0`);
  }

  private async migrateReadStatsSync(): Promise<void> {
    if (!this.store) return;
    for (const column of ['syncVersion INTEGER NOT NULL DEFAULT 1',
      'syncedVersion INTEGER NOT NULL DEFAULT 0', 'cloudSequence INTEGER NOT NULL DEFAULT 0',
      'cloudSuppressed INTEGER NOT NULL DEFAULT 0']) {
      await this.addColumnIfMissing({ table: 'read_stats_records', column: column.split(' ')[0], definition: column });
    }
    await this.store.executeSql(`CREATE TABLE IF NOT EXISTS read_stats_sync_cursor
      (ownerId TEXT PRIMARY KEY, cursor INTEGER NOT NULL DEFAULT 0)`);
    await this.store.executeSql(`CREATE INDEX IF NOT EXISTS idx_read_stats_pending
      ON read_stats_records(ownerId) WHERE syncVersion>syncedVersion`);
  }

  private async saveReadStatsBookSnapshot(book: Book): Promise<void> {
    if (!this.store) return;
    await this.store.executeSql(`INSERT OR REPLACE INTO read_stats_books
      (bookUrl, bookKey, name, author, coverUrl, isPrivate) VALUES (?, ?, ?, ?, ?, ?)`,
      [book.bookUrl, BookIdentity.cloudIdentityValue(book), book.name || '', book.author || '',
        book.customCoverUrl || book.coverUrl || '', book.isPrivate ? 1 : 0]);
  }

  private async getSchemaVersion(): Promise<number> {
    if (!this.store) return 0;

    try {
      const resultSet = await this.store.querySql(`SELECT value FROM schema_meta WHERE key = 'schema_version'`);
      try {
        if (resultSet.goToFirstRow()) {
          return resultSet.getLong(this.columnIndex(resultSet, 'value'));
        }
      } finally {
        resultSet.close();
      }
    } catch (e) {
      // Expected on first launch (no schema_meta yet). Anything else makes the migrations start from zero again.
      console.info('读取数据库版本失败，按全新数据库处理:', e);
    }
    return 0;
  }

  private async setSchemaVersion(version: number): Promise<void> {
    if (!this.store) return;

    try {
      await this.store.executeSql(`DELETE FROM schema_meta WHERE key = 'schema_version'`);
      await this.store.executeSql(`INSERT INTO schema_meta (key, value) VALUES ('schema_version', ${version})`);
    } catch (e) {
      console.error(`保存数据库版本 ${version} 失败`, e);
      throw e;
    }
  }

  private async migrateTables(): Promise<void> {
    if (!this.store) return;

    const migrations: ColumnMigration[] = [
      { table: 'books', column: 'tocUrl', definition: "tocUrl TEXT DEFAULT ''" },
      { table: 'books', column: 'origin', definition: "origin TEXT DEFAULT 'local'" },
      { table: 'books', column: 'originName', definition: "originName TEXT DEFAULT ''" },
      { table: 'books', column: 'kind', definition: "kind TEXT DEFAULT ''" },
      { table: 'books', column: 'status', definition: "status TEXT DEFAULT ''" },
      { table: 'books', column: 'customTag', definition: "customTag TEXT DEFAULT ''" },
      { table: 'books', column: 'coverUrl', definition: "coverUrl TEXT DEFAULT ''" },
      { table: 'books', column: 'customCoverUrl', definition: "customCoverUrl TEXT DEFAULT ''" },
      { table: 'books', column: 'intro', definition: "intro TEXT DEFAULT ''" },
      { table: 'books', column: 'customIntro', definition: "customIntro TEXT DEFAULT ''" },
      { table: 'books', column: 'charset', definition: "charset TEXT DEFAULT ''" },
      { table: 'books', column: 'type', definition: 'type INTEGER DEFAULT 0' },
      { table: 'books', column: 'groupId', definition: 'groupId INTEGER DEFAULT 0' },
      { table: 'books', column: 'isPinned', definition: 'isPinned INTEGER DEFAULT 0' },
      { table: 'books', column: 'latestChapterTitle', definition: "latestChapterTitle TEXT DEFAULT ''" },
      { table: 'books', column: 'updateTime', definition: "updateTime TEXT DEFAULT ''" },
      { table: 'books', column: 'latestChapterTime', definition: 'latestChapterTime INTEGER DEFAULT 0' },
      { table: 'books', column: 'confirmedChapterUpdateTime', definition: 'confirmedChapterUpdateTime INTEGER DEFAULT 0' },
      { table: 'books', column: 'lastCheckTime', definition: 'lastCheckTime INTEGER DEFAULT 0' },
      { table: 'books', column: 'lastCheckCount', definition: 'lastCheckCount INTEGER DEFAULT 0' },
      { table: 'books', column: 'totalChapterNum', definition: 'totalChapterNum INTEGER DEFAULT 0' },
      { table: 'books', column: 'durChapterTitle', definition: "durChapterTitle TEXT DEFAULT ''" },
      { table: 'books', column: 'durChapterIndex', definition: 'durChapterIndex INTEGER DEFAULT 0' },
      { table: 'books', column: 'durChapterPos', definition: 'durChapterPos INTEGER DEFAULT 0' },
      { table: 'books', column: 'durChapterTime', definition: 'durChapterTime INTEGER DEFAULT 0' },
      { table: 'books', column: 'wordCount', definition: "wordCount TEXT DEFAULT ''" },
      { table: 'books', column: 'canUpdate', definition: 'canUpdate INTEGER DEFAULT 1' },
      { table: 'books', column: 'bookOrder', definition: 'bookOrder INTEGER DEFAULT 0' },
      { table: 'books', column: 'originOrder', definition: 'originOrder INTEGER DEFAULT 0' },
      { table: 'books', column: 'variable', definition: 'variable TEXT' },
      { table: 'books', column: 'readConfig', definition: 'readConfig TEXT' },
      { table: 'books', column: 'syncTime', definition: 'syncTime INTEGER DEFAULT 0' },
      { table: 'books', column: 'identityKey', definition: "identityKey TEXT DEFAULT ''" },
      { table: 'books', column: 'pendingAddToShelf', definition: 'pendingAddToShelf INTEGER DEFAULT 0' },
      { table: 'books', column: 'isPrivate', definition: 'isPrivate INTEGER DEFAULT 0' },
      { table: 'books', column: 'shelfModifiedTime', definition: 'shelfModifiedTime INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'searchUrl', definition: "searchUrl TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'exploreUrl', definition: "exploreUrl TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'jsLib', definition: "jsLib TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'bookSourceType', definition: 'bookSourceType INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'variable', definition: "variable TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'enabledCookieJar', definition: 'enabledCookieJar INTEGER DEFAULT 1' },
      { table: 'book_sources', column: 'loginHeader', definition: "loginHeader TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'loginInfo', definition: "loginInfo TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'rawSourceJson', definition: "rawSourceJson TEXT DEFAULT ''" },
      { table: 'book_sources', column: 'respondTime', definition: 'respondTime INTEGER DEFAULT 180000' },
      { table: 'book_sources', column: 'customButton', definition: 'customButton INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'eventListener', definition: 'eventListener INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'isLocked', definition: 'isLocked INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'isPinned', definition: 'isPinned INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'isBottom', definition: 'isBottom INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'addedTime', definition: 'addedTime INTEGER DEFAULT 0' },
      { table: 'book_sources', column: 'validationStatus', definition: 'validationStatus INTEGER DEFAULT 0' },
      { table: 'book_chapters', column: 'variable', definition: "variable TEXT DEFAULT ''" },
      // 升级前的正文分不出是阅读时顺带缓存的还是手动缓存的，一律按手动缓存保留，不参与自动清理。
      { table: 'book_contents', column: 'pinned', definition: 'pinned INTEGER DEFAULT 1' },
      { table: 'book_contents', column: 'contentBytes', definition: 'contentBytes INTEGER DEFAULT -1' },
      { table: 'book_contents', column: 'accessDate', definition: 'accessDate INTEGER DEFAULT 0' },
      { table: 'book_contents', column: 'cacheRevision', definition: 'cacheRevision INTEGER DEFAULT 0' },
      { table: 'book_contents', column: 'imagesIndexed', definition: 'imagesIndexed INTEGER DEFAULT 0' },
      // 目录显示的章节字数；-1 表示还没算，后台补算。
      { table: 'book_contents', column: 'contentChars', definition: 'contentChars INTEGER DEFAULT -1' },
      { table: 'book_annotations', column: 'excerpt', definition: 'excerpt INTEGER DEFAULT 0' },
      { table: 'book_groups', column: 'pinned', definition: 'pinned INTEGER DEFAULT 0' }
    ];

    for (const migration of migrations) {
      await this.addColumnIfMissing(migration);
    }
  }

  private async addColumnIfMissing(migration: ColumnMigration): Promise<void> {
    if (!this.store) return;

    try {
      const resultSet = await this.store.querySql(`PRAGMA table_info(${migration.table})`);
      try {
        const nameIndex = this.columnIndex(resultSet, 'name');
        while (resultSet.goToNextRow()) {
          if (resultSet.getString(nameIndex) === migration.column) {
            return;
          }
        }
      } finally {
        resultSet.close();
      }
      await this.store.executeSql(`ALTER TABLE ${migration.table} ADD COLUMN ${migration.definition}`);
    } catch (e) {
      console.error(`数据库迁移失败: ${migration.table}.${migration.column}`, e);
      throw e;
    }
  }

  /** 旧版新书源总是追加到末尾，用原排序号推出大致的加入先后；这些值都远小于真实时间戳，排在之后新加的书源后面。 */
  private async backfillBookSourceAddedTime(): Promise<void> {
    if (!this.store) return;
    try {
      await this.store.executeSql('UPDATE book_sources SET addedTime = customOrder + 1 WHERE addedTime <= 0');
    } catch (e) {
      console.warn('补齐书源加入时间失败:', e);
    }
  }

  private async resetLegacyBookSourceValidationFailures(): Promise<void> {
    if (!this.store) return;
    try {
      await this.store.executeSql(
        `UPDATE book_sources SET validationStatus = ${BookSource.VALIDATION_UNCHECKED} ` +
        `WHERE validationStatus = ${BookSource.VALIDATION_FAILED}`
      );
    } catch (e) {
      console.warn('重置旧版书源校验失败状态失败:', e);
    }
  }

  private async repairOversizedImportedBookData(): Promise<void> {
    if (!this.store) return;
    try {
      // Android 阅读的 variable 可能包含正文/目录等运行时缓存。旧版导入器曾将其整段写入，
      // 书架启动时读取所有图书会因此长时间占用主线程。章节和页码进度已有独立列，清掉
      // 超大扩展字段不会丢失主要阅读位置；只处理网络书，避免影响本地图书路径元数据。
      await this.store.executeSql(
        `UPDATE books SET variable = '{}' ` +
        `WHERE origin NOT IN ('local', 'loc_book') AND LENGTH(COALESCE(variable, '')) > 65536`
      );
      await this.store.executeSql(
        `UPDATE books SET readConfig = NULL WHERE LENGTH(COALESCE(readConfig, '')) > 65536`
      );
      await this.store.executeSql(
        `UPDATE books SET intro = SUBSTR(intro, 1, 65536) WHERE LENGTH(COALESCE(intro, '')) > 65536`
      );
      await this.store.executeSql(
        `UPDATE books SET customIntro = SUBSTR(customIntro, 1, 65536) ` +
        `WHERE LENGTH(COALESCE(customIntro, '')) > 65536`
      );
    } catch (e) {
      console.warn('修复历史导入的超大书籍数据失败:', e);
    }
  }

  /**
   * 每本书的替换净化开关（ReaderReplaceBookState）：升级前已有的书都在执行替换净化，补记成开；原来关了的（Android 导入
   * useReplaceRule=false）记成关。只改 readConfig 列，不动同步时间，不触发上传。
   */
  private async migrateBookReplaceState(): Promise<void> {
    if (!this.store) return;
    const updates: string[][] = [];
    const resultSet = await this.store.querySql('SELECT bookUrl, readConfig FROM books');
    try {
      while (resultSet.goToNextRow()) {
        const bookUrl = this.getStringColumn(resultSet, 'bookUrl');
        if (!bookUrl) continue;
        const next = ReaderReplaceBookState.migrateRaw(this.getStringColumn(resultSet, 'readConfig', ''));
        if (next) updates.push([bookUrl, next]);
      }
    } finally {
      resultSet.close();
    }
    for (const update of updates) {
      try {
        const predicates = new relationalStore.RdbPredicates('books');
        predicates.equalTo('bookUrl', update[0]);
        await this.store.update({ readConfig: update[1] }, predicates);
      } catch (e) {
        console.warn('补记书籍替换净化开关失败:', e);
      }
    }
  }

  private async migrateBookLifecycleMetadata(): Promise<void> {
    if (!this.store) return;
    const legacyKey = 'searchExplorePendingAddToShelf';
    const records: BookLifecycleMigrationRecord[] = [];
    const resultSet = await this.store.querySql(
      'SELECT bookUrl, origin, variable, durChapterTime, lastCheckTime, latestChapterTime FROM books');
    try {
      while (resultSet.goToNextRow()) {
        const bookUrl = this.getStringColumn(resultSet, 'bookUrl');
        if (!bookUrl) continue;
        const book = new Book();
        book.bookUrl = bookUrl;
        book.origin = this.getStringColumn(resultSet, 'origin', 'local');
        const rawVariable = this.getStringColumn(resultSet, 'variable', '{}');
        let cleanedVariable = rawVariable;
        let pending = false;
        if (rawVariable.indexOf(legacyKey) >= 0) {
          try {
            const legacy = JSON.parse(rawVariable) as Record<string, string>;
            pending = String(legacy[legacyKey] || '') === 'true';
            const cleaned: Record<string, string> = {};
            for (const key of Object.keys(legacy)) {
              if (key !== legacyKey) cleaned[key] = legacy[key];
            }
            cleanedVariable = JSON.stringify(cleaned);
          } catch (_) {
          }
        }
        const modified = pending ? 0 : Math.max(
          this.getLongColumn(resultSet, 'durChapterTime'),
          this.getLongColumn(resultSet, 'lastCheckTime'),
          this.getLongColumn(resultSet, 'latestChapterTime'));
        const record = new BookLifecycleMigrationRecord();
        record.bookUrl = bookUrl;
        record.identityKey = BookIdentity.keyOfBook(book);
        record.variable = cleanedVariable;
        record.pendingAddToShelf = pending;
        record.shelfModifiedTime = modified;
        records.push(record);
      }
    } finally {
      resultSet.close();
    }
    for (const record of records) {
      const predicates = new relationalStore.RdbPredicates('books');
      predicates.equalTo('bookUrl', record.bookUrl);
      await this.store.update({
        identityKey: record.identityKey,
        pendingAddToShelf: record.pendingAddToShelf ? 1 : 0,
        shelfModifiedTime: record.shelfModifiedTime,
        variable: record.variable
      }, predicates);
    }
  }

  private async initDefaultData(): Promise<void> {
    if (!this.store) return;

    const resultSet = await this.store.querySql(`SELECT COUNT(*) as count FROM book_groups`);
    let shouldInsertDefaults = true;
    try {
      if (resultSet.goToFirstRow()) {
        shouldInsertDefaults = resultSet.getLong(this.columnIndex(resultSet, 'count')) === 0;
      }
    } finally {
      resultSet.close();
    }
    if (shouldInsertDefaults) {
      await this.store.executeSql(`
        INSERT INTO book_groups (groupId, groupName, groupOrder, show) 
        VALUES (${BookGroup.ID_ALL}, '全部', -10, 1)
      `);
      await this.store.executeSql(`
        INSERT INTO book_groups (groupId, groupName, groupOrder, enableRefresh, show) 
        VALUES (${BookGroup.ID_LOCAL}, '本地', -9, 0, 1)
      `);
      await this.store.executeSql(`
        INSERT INTO book_groups (groupId, groupName, groupOrder, show) 
        VALUES (${BookGroup.ID_AUDIO}, '音频', -8, 1)
      `);
      await this.store.executeSql(`
        INSERT INTO book_groups (groupId, groupName, groupOrder, show) 
        VALUES (${BookGroup.ID_NET_NONE}, '网络未分组', -7, 1)
      `);
      await this.store.executeSql(`
        INSERT INTO book_groups (groupId, groupName, groupOrder, show) 
        VALUES (${BookGroup.ID_LOCAL_NONE}, '本地未分组', -6, 0)
      `);
      await this.store.executeSql(`
        INSERT INTO book_groups (groupId, groupName, groupOrder, show) 
        VALUES (${BookGroup.ID_ERROR}, '更新失败', -1, 1)
      `);
    }
  }

  async insertBook(book: Book, reason: string = 'insert_book'): Promise<void> {
    if (!this.store) return;
    ReaderReplaceBookState.ensureStored(book);
    // The catalog can be cached before a search result becomes a durable Book.
    await this.restoreMissingChapterCounts([book], false);
    book.identityKey = BookIdentity.keyOfBook(book);
    if (!book.pendingAddToShelf && book.shelfModifiedTime <= 0) {
      book.shelfModifiedTime = Date.now();
    }
    const bucket: relationalStore.ValuesBucket = {
      bookUrl: book.bookUrl,
      tocUrl: book.tocUrl,
      origin: book.origin,
      originName: book.originName,
      name: book.name,
      author: book.author,
      kind: book.kind,
      status: book.status,
      customTag: book.customTag,
      coverUrl: book.coverUrl,
      customCoverUrl: book.customCoverUrl,
      intro: book.intro,
      customIntro: book.customIntro,
      charset: book.charset,
      type: book.type,
      groupId: book.group,
      isPinned: book.isPinned ? 1 : 0,
      latestChapterTitle: book.latestChapterTitle,
      updateTime: book.updateTime,
      latestChapterTime: book.latestChapterTime,
      confirmedChapterUpdateTime: book.confirmedChapterUpdateTime,
      lastCheckTime: book.lastCheckTime,
      lastCheckCount: book.lastCheckCount,
      totalChapterNum: book.totalChapterNum,
      durChapterTitle: book.durChapterTitle,
      durChapterIndex: book.durChapterIndex,
      durChapterPos: book.durChapterPos,
      durChapterTime: book.durChapterTime,
      wordCount: book.wordCount,
      canUpdate: book.canUpdate ? 1 : 0,
      bookOrder: book.order,
      originOrder: book.originOrder,
      variable: book.variable,
      readConfig: JSON.stringify(book.readConfig),
      syncTime: book.syncTime,
      identityKey: book.identityKey,
      pendingAddToShelf: book.pendingAddToShelf ? 1 : 0,
      isPrivate: book.isPrivate ? 1 : 0,
      shelfModifiedTime: book.shelfModifiedTime
    };

    await this.store.insert('books', bucket);
    await this.recordBookMutation('insert', reason, book);
    if (book.origin && book.origin !== 'local') {
      CloudSyncChangeTracker.markDataChanged();
    }
  }

  /** Keep update evidence monotonic; stale reader/progress snapshots must not overwrite it. */
  async recordBookChapterUpdate(bookUrl: string, detectedAt: number): Promise<void> {
    if (!this.store || !Number.isFinite(detectedAt) || detectedAt <= 0) return;
    await this.store.executeSql(
      'UPDATE books SET confirmedChapterUpdateTime = ? WHERE bookUrl = ? AND confirmedChapterUpdateTime < ?',
      [Math.floor(detectedAt), bookUrl, Math.floor(detectedAt)]);
  }

  async updateBook(book: Book, syncRelevant: boolean = true, reason: string = 'update_book'): Promise<void> {
    if (!this.store) return;
    ReaderReplaceBookState.ensureStored(book);
    book.identityKey = BookIdentity.keyOfBook(book);
    const bucket: relationalStore.ValuesBucket = {
      tocUrl: book.tocUrl,
      origin: book.origin,
      originName: book.originName,
      name: book.name,
      author: book.author,
      kind: book.kind,
      status: book.status,
      customTag: book.customTag,
      coverUrl: book.coverUrl,
      customCoverUrl: book.customCoverUrl,
      intro: book.intro,
      customIntro: book.customIntro,
      charset: book.charset,
      type: book.type,
      groupId: book.group,
      isPinned: book.isPinned ? 1 : 0,
      latestChapterTitle: book.latestChapterTitle,
      updateTime: book.updateTime,
      latestChapterTime: book.latestChapterTime,
      lastCheckTime: book.lastCheckTime,
      lastCheckCount: book.lastCheckCount,
      totalChapterNum: book.totalChapterNum,
      durChapterTitle: book.durChapterTitle,
      durChapterIndex: book.durChapterIndex,
      durChapterPos: book.durChapterPos,
      durChapterTime: book.durChapterTime,
      wordCount: book.wordCount,
      canUpdate: book.canUpdate ? 1 : 0,
      bookOrder: book.order,
      originOrder: book.originOrder,
      variable: book.variable,
      readConfig: JSON.stringify(book.readConfig),
      syncTime: book.syncTime,
      identityKey: book.identityKey,
      isPrivate: book.isPrivate ? 1 : 0
    };
    // Only insertion creates a pending trial read; removal deletes the record. A retained reader/player
    // or background task may still save an older pending Book after the user has explicitly kept it.
    // Such writes may update content/progress, but must never turn a shelf member back into a trial read.
    if (!book.pendingAddToShelf) {
      bucket.pendingAddToShelf = 0;
      bucket.shelfModifiedTime = book.shelfModifiedTime;
    }

    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('bookUrl', book.bookUrl);
    const affected = await this.store.update(bucket, predicates);
    if (affected <= 0) {
      await this.recordBookMutation('update_missed', reason, book, 'bookUrl 精确匹配未命中');
      console.warn(`更新书籍未命中数据库记录: ${book.bookUrl}`);
      return;
    }
    await this.recordBookMutation('update', reason, book);
    if (syncRelevant && book.origin && book.origin !== 'local') {
      CloudSyncChangeTracker.markDataChanged();
    }
  }

  /**
   * markIndexOf 给出时（换源），旧书的书签、划线先按它挪到新目录的章节序号上，再随书迁移：
   * 不同书源的目录常多出或少了公告、卷名，照搬序号会落到别的章，划线在那一章找不到原文就画不出来。
   * 返回 -1 或原序号表示留在原处。
   */
  async commitBookSourceSwitch(oldBookUrl: string, book: Book, chapters: BookChapter[],
    insertIfMissing: boolean = false,
    markIndexOf?: (index: number, title: string) => number): Promise<void> {
    if (!this.store || !oldBookUrl || !book.bookUrl) return;
    ReaderReplaceBookState.ensureStored(book);
    const missing = insertIfMissing && !await this.getBook(book.bookUrl);
    book.identityKey = BookIdentity.keyOfBook(book);
    const bookBucket: relationalStore.ValuesBucket = {
      bookUrl: book.bookUrl,
      tocUrl: book.tocUrl,
      origin: book.origin,
      originName: book.originName,
      name: book.name,
      author: book.author,
      kind: book.kind,
      status: book.status,
      customTag: book.customTag,
      coverUrl: book.coverUrl,
      customCoverUrl: book.customCoverUrl,
      intro: book.intro,
      customIntro: book.customIntro,
      charset: book.charset,
      type: book.type,
      groupId: book.group,
      isPinned: book.isPinned ? 1 : 0,
      latestChapterTitle: book.latestChapterTitle,
      updateTime: book.updateTime,
      latestChapterTime: book.latestChapterTime,
      confirmedChapterUpdateTime: book.confirmedChapterUpdateTime,
      lastCheckTime: book.lastCheckTime,
      lastCheckCount: book.lastCheckCount,
      totalChapterNum: book.totalChapterNum,
      durChapterTitle: book.durChapterTitle,
      durChapterIndex: book.durChapterIndex,
      durChapterPos: book.durChapterPos,
      durChapterTime: book.durChapterTime,
      wordCount: book.wordCount,
      canUpdate: book.canUpdate ? 1 : 0,
      bookOrder: book.order,
      originOrder: book.originOrder,
      variable: book.variable,
      readConfig: JSON.stringify(book.readConfig),
      syncTime: book.syncTime,
      identityKey: book.identityKey,
      pendingAddToShelf: book.pendingAddToShelf ? 1 : 0,
      isPrivate: book.isPrivate ? 1 : 0,
      shelfModifiedTime: book.shelfModifiedTime
    };
    const chapterBuckets: relationalStore.ValuesBucket[] = [];
    for (const chapter of chapters) {
      chapterBuckets.push({
        url: chapter.url,
        title: chapter.title,
        bookUrl: book.bookUrl,
        chapterIndex: chapter.index,
        isVip: chapter.isVip ? 1 : 0,
        isPay: chapter.isPay ? 1 : 0,
        resourceUrl: chapter.resourceUrl,
        tag: chapter.tag,
        startOffset: chapter.start,
        endOffset: chapter.end,
        variable: chapter.variable
      });
    }

    const transaction = await this.store.createTransaction();
    try {
      if (markIndexOf) await this.moveSourceSwitchMarks(transaction, oldBookUrl, chapters, markIndexOf);
      if (oldBookUrl !== book.bookUrl) {
        const destinationBookmarks = new relationalStore.RdbPredicates('bookmarks');
        destinationBookmarks.equalTo('bookUrl', book.bookUrl);
        await transaction.delete(destinationBookmarks);

        const sourceBookmarks = new relationalStore.RdbPredicates('bookmarks');
        sourceBookmarks.equalTo('bookUrl', oldBookUrl);
        await transaction.update({
          bookUrl: book.bookUrl,
          bookName: book.name,
          bookAuthor: book.author
        }, sourceBookmarks);

        // 划线随书迁移；目标书原有的划线保留（同一本书换回来时不丢）。
        const sourceAnnotations = new relationalStore.RdbPredicates('book_annotations');
        sourceAnnotations.equalTo('bookUrl', oldBookUrl);
        await transaction.update({ bookUrl: book.bookUrl, bookName: book.name }, sourceAnnotations);

        for (const table of ['book_chapters', 'book_contents', 'books']) {
          const oldPredicates = new relationalStore.RdbPredicates(table);
          oldPredicates.equalTo('bookUrl', oldBookUrl);
          await transaction.delete(oldPredicates);
          const destinationPredicates = new relationalStore.RdbPredicates(table);
          destinationPredicates.equalTo('bookUrl', book.bookUrl);
          await transaction.delete(destinationPredicates);
        }
        await transaction.insert('books', bookBucket);
      } else {
        const bookPredicates = new relationalStore.RdbPredicates('books');
        bookPredicates.equalTo('bookUrl', book.bookUrl);
        const updateBucket: relationalStore.ValuesBucket = { ...bookBucket };
        delete updateBucket.bookUrl;
        if (missing) await transaction.insert('books', bookBucket);
        else await transaction.update(updateBucket, bookPredicates);
        for (const table of ['book_chapters', 'book_contents']) {
          const predicates = new relationalStore.RdbPredicates(table);
          predicates.equalTo('bookUrl', book.bookUrl);
          await transaction.delete(predicates);
        }
      }
      for (let offset = 0; offset < chapterBuckets.length; offset += AppDatabase.BATCH_INSERT_CHUNK_SIZE) {
        const batch = chapterBuckets.slice(offset, offset + AppDatabase.BATCH_INSERT_CHUNK_SIZE);
        const inserted = await transaction.batchInsert('book_chapters', batch);
        if (inserted !== batch.length) throw new Error('书籍索引写入不完整');
      }
      await transaction.commit();
      CloudSyncChangeTracker.markDataChanged();
    } catch (error) {
      await transaction.rollback();
      throw error;
    }
  }

  /**
   * 换源事务里，在书签、划线改挂新书之前按新目录挪章节序号（只动 oldBookUrl 名下的行）。
   * 挪动先换成负数临时序号再翻回来，免得 A→B、B→C 连着挪时被挪两次；书签撞上同页书签时留在原处。
   */
  private async moveSourceSwitchMarks(transaction: relationalStore.Transaction, bookUrl: string,
    chapters: BookChapter[], markIndexOf: (index: number, title: string) => number): Promise<void> {
    const titleOf = (index: number): string => chapters[index]?.title || '';
    const targetOf = (index: number, title: string): number => {
      const to = markIndexOf(index, title);
      return to >= 0 && to < chapters.length ? to : index;
    };

    const bookmarks: ChapterBookmarkSlot[] = [];
    const indexMap: Map<number, number> = new Map();
    const bookmarkRows = await transaction.querySql(
      'SELECT id,chapterIndex,chapterName,pageIndex FROM bookmarks WHERE bookUrl=?', [bookUrl]);
    try {
      while (bookmarkRows.goToNextRow()) {
        const index = bookmarkRows.getLong(1);
        bookmarks.push({ id: bookmarkRows.getLong(0), index: index, page: bookmarkRows.getLong(3) });
        if (!indexMap.has(index)) {
          const to = targetOf(index, bookmarkRows.getString(2) || '');
          if (to !== index) indexMap.set(index, to);
        }
      }
    } finally {
      bookmarkRows.close();
    }
    const bookmarkMoves = CachedChapterRealign.bookmarkMoves(bookmarks, indexMap);
    for (const entry of bookmarkMoves.entries()) {
      await transaction.execute('UPDATE bookmarks SET chapterIndex=?,chapterName=? WHERE id=?',
        [-1 - entry[1], titleOf(entry[1]), entry[0]]);
    }
    if (bookmarkMoves.size > 0) {
      await transaction.execute('UPDATE bookmarks SET chapterIndex=-1-chapterIndex WHERE bookUrl=? AND chapterIndex<0',
        [bookUrl]);
    }

    const annotationMoves: Map<number, number> = new Map();
    const annotationRows = await transaction.querySql(
      'SELECT DISTINCT chapterIndex,chapterName FROM book_annotations WHERE bookUrl=?', [bookUrl]);
    try {
      while (annotationRows.goToNextRow()) {
        const index = annotationRows.getLong(0);
        if (annotationMoves.has(index)) continue;
        const to = targetOf(index, annotationRows.getString(1) || '');
        if (to !== index) annotationMoves.set(index, to);
      }
    } finally {
      annotationRows.close();
    }
    for (const entry of annotationMoves.entries()) {
      await transaction.execute('UPDATE book_annotations SET chapterIndex=?,chapterName=? WHERE bookUrl=? AND chapterIndex=?',
        [-1 - entry[1], titleOf(entry[1]), bookUrl, entry[0]]);
    }
    if (annotationMoves.size > 0) {
      await transaction.execute('UPDATE book_annotations SET chapterIndex=-1-chapterIndex WHERE bookUrl=? AND chapterIndex<0',
        [bookUrl]);
    }
    if (bookmarkMoves.size > 0 || annotationMoves.size > 0) {
      console.info('[AppDatabase] source switch moved marks:', bookUrl, 'bookmarks', bookmarkMoves.size,
        'annotation chapters', annotationMoves.size);
    }
  }

  async updateBookReadingProgress(bookUrl: string, chapterTitle: string, chapterIndex: number,
    chapterPos: number, chapterTime: number, variable: string,
    syncRelevant: boolean = true): Promise<void> {
    if (!this.store || !bookUrl) return;
    const previousLatestTime = this.latestBookProgressWriteTimes.get(bookUrl) || 0;
    if (chapterTime < previousLatestTime) {
      console.info(`[ReaderProgress] skip stale snapshot before queue: ${bookUrl},` +
        `time=${chapterTime}<${previousLatestTime}`);
      return;
    }
    this.latestBookProgressWriteTimes.set(bookUrl, chapterTime);
    const previous = this.bookProgressWriteTasks.get(bookUrl) || Promise.resolve();
    const task = previous.catch((error: Error) => {
      console.warn(`[ReaderProgress] previous queued write failed: ${bookUrl}`, error);
    }).then(async (): Promise<void> => {
      const latestTime = this.latestBookProgressWriteTimes.get(bookUrl) || chapterTime;
      if (chapterTime < latestTime) {
        console.info(`[ReaderProgress] skip stale queued snapshot: ${bookUrl},` +
          `time=${chapterTime}<${latestTime}`);
        return;
      }
      await this.performBookReadingProgressUpdate(bookUrl, chapterTitle, chapterIndex,
        chapterPos, chapterTime, variable, syncRelevant);
    });
    this.bookProgressWriteTasks.set(bookUrl, task);
    try {
      await task;
    } finally {
      if (this.bookProgressWriteTasks.get(bookUrl) === task) {
        this.bookProgressWriteTasks.delete(bookUrl);
      }
    }
  }

  private async performBookReadingProgressUpdate(bookUrl: string, chapterTitle: string, chapterIndex: number,
    chapterPos: number, chapterTime: number, variable: string, syncRelevant: boolean): Promise<void> {
    if (!this.store || !bookUrl) return;
    const bucket: relationalStore.ValuesBucket = {
      durChapterTitle: chapterTitle,
      durChapterIndex: chapterIndex,
      durChapterPos: chapterPos,
      durChapterTime: chapterTime,
      variable: variable
    };
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('bookUrl', bookUrl);
    const affected = await this.store.update(bucket, predicates);
    if (affected <= 0) {
      const missing = new Book();
      missing.bookUrl = bookUrl;
      await this.recordBookMutation(
        'progress_update_missed', 'save_reading_progress', missing, 'bookUrl 精确匹配未命中');
      console.warn(`保存阅读进度未命中数据库记录: ${bookUrl}`);
      return;
    }
    if (syncRelevant) {
      CloudSyncChangeTracker.markReadingProgressChanged();
    }
  }

  async deleteBook(bookUrl: string, reason: string = 'delete_book'): Promise<void> {
    if (!this.store) return;
    const existing = await this.getBook(bookUrl);
    const beforeDelete = AppDatabase.beforeBookDelete;
    if (existing && beforeDelete) {
      try {
        await beforeDelete(existing, reason);
      } catch (e) {
        console.warn('删书前回调失败:', e);
      }
    }
    await this.readStatsWriteTask.catch(() => {});
    if (existing) await this.saveReadStatsBookSnapshot(existing);
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('bookUrl', bookUrl);
    const affected = await this.store.delete(predicates);
    if (affected > 0) {
      await this.recordBookMutation('delete', reason, existing, '', bookUrl);
    } else {
      await this.recordBookMutation('delete_missed', reason, existing, 'bookUrl 精确匹配未命中', bookUrl);
    }
    await this.deleteBookChapters(bookUrl);
    await this.deleteBookCachedContent(bookUrl);
    // 换源、书源交互设置变化也会清正文缓存，那时离线音频要留着；只有删书才连音频一起删。
    // 删音频失败不能让删书失败，残留文件由启动清理兜底。
    try {
      AppDatabase.unlinkFiles(await this.deleteAudioOfflineFiles(bookUrl));
    } catch (e) {
      console.warn('删除书籍的离线音频失败:', e);
    }
    await this.deleteBookBookmarks(bookUrl);
    await this.deleteBookAnnotations(bookUrl);
    if (existing?.origin && existing.origin !== 'local') {
      CloudSyncChangeTracker.markDataChanged();
    }
  }

  private async recordBookMutation(operation: string, reason: string, book: Book | null,
    details: string = '', fallbackBookUrl: string = ''): Promise<void> {
    if (!this.store) return;
    try {
      const bookUrl = book?.bookUrl || fallbackBookUrl;
      const identityKey = book ? (book.identityKey || BookIdentity.keyOfBook(book)) : '';
      await this.store.insert('book_mutation_journal', {
        operation: operation,
        reason: reason,
        bookUrl: bookUrl,
        identityKey: identityKey,
        pendingAddToShelf: book?.pendingAddToShelf ? 1 : 0,
        eventTime: Date.now(),
        details: details
      });
      await this.store.executeSql(
        'DELETE FROM book_mutation_journal WHERE id NOT IN ' +
        '(SELECT id FROM book_mutation_journal ORDER BY id DESC LIMIT 500)');
    } catch (error) {
      console.warn('记录书架变更审计失败:', error);
    }
  }

  async insertBookmark(bookmark: Bookmark): Promise<number> {
    if (!this.store) return 0;
    const bucket: relationalStore.ValuesBucket = {
      bookUrl: bookmark.bookUrl,
      bookName: bookmark.bookName,
      bookAuthor: bookmark.bookAuthor,
      chapterIndex: bookmark.chapterIndex,
      chapterName: bookmark.chapterName,
      pageIndex: bookmark.pageIndex,
      startPos: bookmark.startPos,
      endPos: bookmark.endPos,
      content: bookmark.content,
      createTime: bookmark.createTime
    };
    const id = await this.store.insert('bookmarks', bucket);
    CloudSyncChangeTracker.markDataChanged();
    return id;
  }

  async getBookmarks(bookUrl: string): Promise<Bookmark[]> {
    const bookmarks: Bookmark[] = [];
    if (!this.store || !bookUrl) return bookmarks;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.orderByDesc('createTime');
    const resultSet = await this.store.query(predicates, []);
    try {
      while (resultSet.goToNextRow()) {
        bookmarks.push(this.resultSetToBookmark(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return bookmarks;
  }

  /** limit 大于 0 时只取最新的这么多条（逐行读取在主线程上，足迹页只显示几条）。 */
  async getAllBookmarks(limit: number = 0): Promise<Bookmark[]> {
    const bookmarks: Bookmark[] = [];
    if (!this.store) return bookmarks;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.orderByDesc('createTime');
    if (limit > 0) predicates.limitAs(limit);
    const resultSet = await this.store.query(predicates, []);
    try {
      while (resultSet.goToNextRow()) {
        bookmarks.push(this.resultSetToBookmark(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return bookmarks;
  }

  async restoreBookmark(bookmark: Bookmark): Promise<void> {
    if (!this.store || !bookmark.bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('bookUrl', bookmark.bookUrl);
    predicates.equalTo('chapterIndex', bookmark.chapterIndex);
    predicates.equalTo('pageIndex', bookmark.pageIndex);
    await this.store.delete(predicates);
    await this.store.insert('bookmarks', {
      bookUrl: bookmark.bookUrl,
      bookName: bookmark.bookName,
      bookAuthor: bookmark.bookAuthor,
      chapterIndex: bookmark.chapterIndex,
      chapterName: bookmark.chapterName,
      pageIndex: bookmark.pageIndex,
      startPos: bookmark.startPos,
      endPos: bookmark.endPos,
      content: bookmark.content,
      createTime: bookmark.createTime
    });
    CloudSyncChangeTracker.markDataChanged();
  }

  async getBookmarkAt(bookUrl: string, chapterIndex: number, pageIndex: number): Promise<Bookmark | null> {
    if (!this.store || !bookUrl) return null;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.equalTo('chapterIndex', chapterIndex);
    predicates.equalTo('pageIndex', pageIndex);
    const resultSet = await this.store.query(predicates, []);
    try {
      if (!resultSet.goToFirstRow()) return null;
      return this.resultSetToBookmark(resultSet);
    } finally {
      resultSet.close();
    }
  }

  async deleteBookmark(id: number): Promise<void> {
    if (!this.store || id <= 0) return;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('id', id);
    await this.store.delete(predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  async deleteBookmarks(ids: number[]): Promise<void> {
    if (!this.store || ids.length === 0) return;
    const validIds = ids.filter((id: number) => id > 0);
    if (validIds.length === 0) return;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.in('id', validIds);
    await this.store.delete(predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  async deleteBookBookmarks(bookUrl: string): Promise<void> {
    if (!this.store || !bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('bookUrl', bookUrl);
    await this.store.delete(predicates);
  }

  /**
   * 本地书重新分章后，书签和划线换到新的章节序号上。newIndexOf 返回旧序号对应的新序号，-1 表示对不上、留在原处。
   * 书签的（章节，页）唯一：先挪往前移的（按旧序号升序），再挪往后移的（降序），撞上未挪的行时那一条保持不动。
   */
  async relocateBookChapterMarks(bookUrl: string, newIndexOf: (oldIndex: number) => number,
    titleOf: (newIndex: number) => string): Promise<number> {
    if (!this.store || !bookUrl) return 0;
    let moved = 0;
    const bookmarks = await this.getBookmarks(bookUrl);
    const forward = bookmarks.filter((item: Bookmark): boolean => {
      const target = newIndexOf(item.chapterIndex);
      return target >= 0 && target < item.chapterIndex;
    }).sort((a: Bookmark, b: Bookmark): number => a.chapterIndex - b.chapterIndex);
    const backward = bookmarks.filter((item: Bookmark): boolean => newIndexOf(item.chapterIndex) > item.chapterIndex)
      .sort((a: Bookmark, b: Bookmark): number => b.chapterIndex - a.chapterIndex);
    for (const item of forward.concat(backward)) {
      const target = newIndexOf(item.chapterIndex);
      await this.store.executeSql('UPDATE OR IGNORE bookmarks SET chapterIndex=?, chapterName=? WHERE id=?',
        [target, titleOf(target) || item.chapterName, item.id]);
      moved++;
    }
    for (const item of await this.getBookAnnotations(bookUrl)) {
      const target = newIndexOf(item.chapterIndex);
      if (target < 0 || target === item.chapterIndex) continue;
      await this.store.executeSql('UPDATE book_annotations SET chapterIndex=?, chapterName=? WHERE id=?',
        [target, titleOf(target) || item.chapterName, item.id]);
      moved++;
    }
    if (moved > 0) CloudSyncChangeTracker.markDataChanged();
    return moved;
  }

  async getBookAnnotations(bookUrl: string): Promise<BookAnnotation[]> {
    const annotations: BookAnnotation[] = [];
    if (!this.store || !bookUrl) return annotations;
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.orderByAsc('chapterIndex');
    predicates.orderByAsc('startPos');
    const resultSet = await this.store.query(predicates, []);
    try {
      while (resultSet.goToNextRow()) {
        annotations.push(this.resultSetToBookAnnotation(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return annotations;
  }

  async getAllBookAnnotations(): Promise<BookAnnotation[]> {
    const annotations: BookAnnotation[] = [];
    if (!this.store) return annotations;
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.orderByAsc('bookUrl');
    predicates.orderByAsc('chapterIndex');
    predicates.orderByAsc('startPos');
    const resultSet = await this.store.query(predicates, []);
    try {
      while (resultSet.goToNextRow()) {
        annotations.push(this.resultSetToBookAnnotation(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return annotations;
  }

  /**
   * 备份恢复、云同步写入：同一本书同一创建时间视为同一条划线，先删再插，重复恢复不会多出副本。
   * 传入的可能是 JSON 解析出的普通对象，字段逐个规整。返回新行 id。
   */
  async restoreBookAnnotation(source: BookAnnotation): Promise<number> {
    if (!this.store || !source || !source.bookUrl) return 0;
    const annotation = new BookAnnotation();
    annotation.bookUrl = String(source.bookUrl);
    annotation.bookName = String(source.bookName || '');
    annotation.chapterIndex = Math.max(0, Math.floor(Number(source.chapterIndex) || 0));
    annotation.chapterName = String(source.chapterName || '');
    annotation.start = Math.max(0, Math.floor(Number(source.start) || 0));
    annotation.end = Math.max(annotation.start, Math.floor(Number(source.end) || 0));
    annotation.quote = String(source.quote || '');
    annotation.prefix = String(source.prefix || '');
    annotation.suffix = String(source.suffix || '');
    annotation.color = BookAnnotationStyles.normalizeColor(String(source.color || ''));
    annotation.style = BookAnnotationStyles.normalizeStyle(String(source.style || ''));
    annotation.note = String(source.note || '');
    annotation.excerpt = source.excerpt === true || Number(source.excerpt) === 1;
    annotation.createTime = Math.max(0, Math.floor(Number(source.createTime) || 0));
    annotation.updateTime = Math.max(annotation.createTime, Math.floor(Number(source.updateTime) || 0));
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.equalTo('bookUrl', annotation.bookUrl);
    predicates.equalTo('createTime', annotation.createTime);
    await this.store.delete(predicates);
    const id = await this.store.insert('book_annotations', this.bookAnnotationBucket(annotation));
    CloudSyncChangeTracker.markDataChanged();
    return id;
  }

  async insertBookAnnotation(annotation: BookAnnotation): Promise<number> {
    if (!this.store || !annotation.bookUrl) return 0;
    const id = await this.store.insert('book_annotations', this.bookAnnotationBucket(annotation));
    CloudSyncChangeTracker.markDataChanged();
    return id;
  }

  async updateBookAnnotation(annotation: BookAnnotation): Promise<void> {
    if (!this.store || annotation.id <= 0) return;
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.equalTo('id', annotation.id);
    await this.store.update(this.bookAnnotationBucket(annotation), predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  async deleteBookAnnotationsById(ids: number[]): Promise<void> {
    const validIds = ids.filter((id: number) => id > 0);
    if (!this.store || validIds.length === 0) return;
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.in('id', validIds);
    await this.store.delete(predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  /** 删书时调用：摘录留着（我的摘录里还能看、复制），其余划线随书删掉。 */
  async deleteBookAnnotations(bookUrl: string): Promise<void> {
    if (!this.store || !bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.notEqualTo('excerpt', 1);
    await this.store.delete(predicates);
  }

  /** 我的摘录：最近收的在前。 */
  async getExcerptAnnotations(limit: number = 0): Promise<BookAnnotation[]> {
    const annotations: BookAnnotation[] = [];
    if (!this.store) return annotations;
    const predicates = new relationalStore.RdbPredicates('book_annotations');
    predicates.equalTo('excerpt', 1);
    predicates.orderByDesc('updateTime');
    if (limit > 0) predicates.limitAs(limit);
    const resultSet = await this.store.query(predicates, []);
    try {
      while (resultSet.goToNextRow()) {
        annotations.push(this.resultSetToBookAnnotation(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return annotations;
  }

  private bookAnnotationBucket(annotation: BookAnnotation): relationalStore.ValuesBucket {
    return {
      bookUrl: annotation.bookUrl,
      bookName: annotation.bookName,
      chapterIndex: annotation.chapterIndex,
      chapterName: annotation.chapterName,
      startPos: annotation.start,
      endPos: annotation.end,
      quote: annotation.quote,
      prefix: annotation.prefix,
      suffix: annotation.suffix,
      color: annotation.color,
      style: annotation.style,
      note: annotation.note,
      excerpt: annotation.excerpt ? 1 : 0,
      createTime: annotation.createTime,
      updateTime: annotation.updateTime
    };
  }

  private resultSetToBookAnnotation(resultSet: relationalStore.ResultSet): BookAnnotation {
    const annotation = new BookAnnotation();
    annotation.id = resultSet.getLong(this.columnIndex(resultSet, 'id'));
    annotation.bookUrl = resultSet.getString(this.columnIndex(resultSet, 'bookUrl'));
    annotation.bookName = resultSet.getString(this.columnIndex(resultSet, 'bookName'));
    annotation.chapterIndex = resultSet.getLong(this.columnIndex(resultSet, 'chapterIndex'));
    annotation.chapterName = resultSet.getString(this.columnIndex(resultSet, 'chapterName'));
    annotation.start = resultSet.getLong(this.columnIndex(resultSet, 'startPos'));
    annotation.end = resultSet.getLong(this.columnIndex(resultSet, 'endPos'));
    annotation.quote = resultSet.getString(this.columnIndex(resultSet, 'quote'));
    annotation.prefix = resultSet.getString(this.columnIndex(resultSet, 'prefix'));
    annotation.suffix = resultSet.getString(this.columnIndex(resultSet, 'suffix'));
    annotation.color = BookAnnotationStyles.normalizeColor(resultSet.getString(this.columnIndex(resultSet, 'color')));
    annotation.style = BookAnnotationStyles.normalizeStyle(resultSet.getString(this.columnIndex(resultSet, 'style')));
    annotation.note = resultSet.getString(this.columnIndex(resultSet, 'note'));
    // 列由 migrateTables 补上；万一没补上（版本号没升）也别让整个划线列表读不出来。
    const excerptIndex = this.columnIndex(resultSet, 'excerpt');
    annotation.excerpt = excerptIndex >= 0 && resultSet.getLong(excerptIndex) === 1;
    annotation.createTime = resultSet.getLong(this.columnIndex(resultSet, 'createTime'));
    annotation.updateTime = resultSet.getLong(this.columnIndex(resultSet, 'updateTime'));
    return annotation;
  }

  async getBookMark(workKey: string): Promise<BookMark | null> {
    if (!this.store || !workKey) return null;
    const predicates = new relationalStore.RdbPredicates('book_marks');
    predicates.equalTo('workKey', workKey);
    const resultSet = await this.store.query(predicates, []);
    try {
      return resultSet.goToNextRow() ? this.resultSetToBookMark(resultSet) : null;
    } finally {
      resultSet.close();
    }
  }

  /** 最近改动的在前；limit 为 0 时全部。 */
  async getAllBookMarks(limit: number = 0): Promise<BookMark[]> {
    const marks: BookMark[] = [];
    if (!this.store) return marks;
    const predicates = new relationalStore.RdbPredicates('book_marks');
    predicates.orderByDesc('updateTime');
    if (limit > 0) predicates.limitAs(limit);
    const resultSet = await this.store.query(predicates, []);
    try {
      while (resultSet.goToNextRow()) {
        marks.push(this.resultSetToBookMark(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return marks;
  }

  /** 新增或整条替换；备份恢复、云同步也走这里，传入的可能是普通对象，先规整。 */
  async saveBookMark(source: BookMark): Promise<void> {
    const mark = BookMarkRules.fromPlain(source);
    if (!this.store || !mark) return;
    await this.store.insert('book_marks', this.bookMarkBucket(mark),
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    CloudSyncChangeTracker.markDataChanged();
  }

  async deleteBookMark(workKey: string): Promise<void> {
    if (!this.store || !workKey) return;
    const predicates = new relationalStore.RdbPredicates('book_marks');
    predicates.equalTo('workKey', workKey);
    await this.store.delete(predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  private bookMarkBucket(mark: BookMark): relationalStore.ValuesBucket {
    return {
      workKey: mark.workKey,
      bookName: mark.bookName,
      author: mark.author,
      bookUrl: mark.bookUrl,
      origin: mark.origin,
      originName: mark.originName,
      coverUrl: mark.coverUrl,
      bookType: mark.bookType,
      rating: mark.rating,
      status: mark.status,
      categories: JSON.stringify(mark.categories),
      review: mark.review,
      createTime: mark.createTime,
      updateTime: mark.updateTime,
      finishTime: mark.finishTime
    };
  }

  private resultSetToBookMark(resultSet: relationalStore.ResultSet): BookMark {
    const mark = new BookMark();
    mark.workKey = resultSet.getString(this.columnIndex(resultSet, 'workKey'));
    mark.bookName = resultSet.getString(this.columnIndex(resultSet, 'bookName'));
    mark.author = resultSet.getString(this.columnIndex(resultSet, 'author'));
    mark.bookUrl = resultSet.getString(this.columnIndex(resultSet, 'bookUrl'));
    mark.origin = resultSet.getString(this.columnIndex(resultSet, 'origin'));
    mark.originName = resultSet.getString(this.columnIndex(resultSet, 'originName'));
    mark.coverUrl = resultSet.getString(this.columnIndex(resultSet, 'coverUrl'));
    mark.bookType = resultSet.getLong(this.columnIndex(resultSet, 'bookType'));
    mark.rating = BookMarkRules.normalizeRating(resultSet.getLong(this.columnIndex(resultSet, 'rating')));
    mark.status = resultSet.getLong(this.columnIndex(resultSet, 'status'));
    mark.categories = BookMarkRules.parseCategories(resultSet.getString(this.columnIndex(resultSet, 'categories')));
    mark.review = resultSet.getString(this.columnIndex(resultSet, 'review'));
    mark.createTime = resultSet.getLong(this.columnIndex(resultSet, 'createTime'));
    mark.updateTime = resultSet.getLong(this.columnIndex(resultSet, 'updateTime'));
    mark.finishTime = resultSet.getLong(this.columnIndex(resultSet, 'finishTime'));
    return mark;
  }

  async moveBookBookmarks(fromBookUrl: string, toBookUrl: string, bookName: string, bookAuthor: string): Promise<void> {
    if (!this.store || !fromBookUrl || !toBookUrl || fromBookUrl === toBookUrl) return;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('bookUrl', fromBookUrl);
    await this.store.update({
      bookUrl: toBookUrl,
      bookName: bookName,
      bookAuthor: bookAuthor
    }, predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  async updateBookBookmarkMetadata(bookUrl: string, bookName: string, bookAuthor: string): Promise<void> {
    if (!this.store || !bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('bookmarks');
    predicates.equalTo('bookUrl', bookUrl);
    await this.store.update({
      bookName: bookName,
      bookAuthor: bookAuthor
    }, predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  private resultSetToBookmark(resultSet: relationalStore.ResultSet): Bookmark {
    const bookmark = new Bookmark();
    bookmark.id = resultSet.getLong(this.columnIndex(resultSet, 'id'));
    bookmark.bookUrl = resultSet.getString(this.columnIndex(resultSet, 'bookUrl'));
    bookmark.bookName = resultSet.getString(this.columnIndex(resultSet, 'bookName'));
    bookmark.bookAuthor = resultSet.getString(this.columnIndex(resultSet, 'bookAuthor'));
    bookmark.chapterIndex = resultSet.getLong(this.columnIndex(resultSet, 'chapterIndex'));
    bookmark.chapterName = resultSet.getString(this.columnIndex(resultSet, 'chapterName'));
    bookmark.pageIndex = resultSet.getLong(this.columnIndex(resultSet, 'pageIndex'));
    bookmark.startPos = resultSet.getLong(this.columnIndex(resultSet, 'startPos'));
    bookmark.endPos = resultSet.getLong(this.columnIndex(resultSet, 'endPos'));
    bookmark.content = resultSet.getString(this.columnIndex(resultSet, 'content'));
    bookmark.createTime = resultSet.getLong(this.columnIndex(resultSet, 'createTime'));
    return bookmark;
  }

  async getBook(bookUrl: string): Promise<Book | null> {
    if (!this.store) return null;
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('bookUrl', bookUrl);
    const resultSet = await this.store.query(predicates, []);
    let book: Book | null = null;
    try {
      if (resultSet.goToFirstRow()) book = this.resultSetToBook(resultSet);
    } finally {
      resultSet.close();
    }
    if (book) await this.restoreMissingChapterCounts([book]);
    return book;
  }

  /** 只取 bookUrl 列，用于判断一批远程文件是否已在书架（如 WebDAV 列表里的“已在书架”）。 */
  async getBookUrlsWithPrefix(prefix: string): Promise<string[]> {
    if (!this.store || !prefix) return [];
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.beginsWith('bookUrl', prefix);
    const resultSet = await this.store.query(predicates, ['bookUrl']);
    const urls: string[] = [];
    try {
      const column = this.columnIndex(resultSet, 'bookUrl');
      while (resultSet.goToNextRow()) {
        urls.push(resultSet.getString(column));
      }
    } finally {
      resultSet.close();
    }
    return urls;
  }

  async getAllBooks(): Promise<Book[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.orderByDesc('durChapterTime');
    const resultSet = await this.store.query(predicates, []);
    const books: Book[] = [];
    try {
      while (resultSet.goToNextRow()) {
        books.push(this.resultSetToBook(resultSet));
      }
    } finally {
      resultSet.close();
    }
    await this.restoreMissingChapterCounts(books);
    return books;
  }

  /** Repair legacy zero counts without rewriting a stale Book/progress snapshot. */
  private async restoreMissingChapterCounts(books: Book[], persist: boolean = true): Promise<void> {
    if (!this.store) return;
    const missing = books.filter((book: Book): boolean => !!book.bookUrl && book.totalChapterNum <= 0);
    // Batch the lookup: an imported shelf may contain hundreds of uncatalogued books.
    for (let offset = 0; offset < missing.length; offset += 200) {
      const batch = missing.slice(offset, offset + 200);
      const urls = batch.map((book: Book): string => book.bookUrl);
      const placeholders = urls.map((_url: string): string => '?').join(',');
      const counts = new Map<string, number>();
      const result = await this.store.querySql(
        `SELECT bookUrl, COUNT(*) AS chapterCount FROM book_chapters WHERE bookUrl IN (${placeholders}) GROUP BY bookUrl`,
        urls);
      try {
        while (result.goToNextRow()) {
          counts.set(this.getStringColumn(result, 'bookUrl'), this.getLongColumn(result, 'chapterCount'));
        }
      } finally {
        result.close();
      }
      for (const book of batch) {
        const count = counts.get(book.bookUrl) || 0;
        if (count <= 0) continue;
        book.totalChapterNum = count;
        if (!persist) continue;
        const predicates = new relationalStore.RdbPredicates('books');
        predicates.equalTo('bookUrl', book.bookUrl);
        predicates.lessThanOrEqualTo('totalChapterNum', 0);
        // A concurrent catalog refresh may already have supplied a newer positive count.
        await this.store.update({ totalChapterNum: count }, predicates);
      }
    }
  }

  /** 隐私标记保留本机；统计撤回已分享片段，避免其他设备继续持有其书名。 */
  async setBookPrivate(bookUrl: string, isPrivate: boolean): Promise<void> {
    if (!this.store || !bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('bookUrl', bookUrl);
    const affected = await this.store.update({ isPrivate: isPrivate ? 1 : 0 }, predicates);
    if (affected <= 0) {
      throw new Error(`标记隐私书籍未命中数据库记录: ${bookUrl}`);
    }
    const snapshot = new relationalStore.RdbPredicates('read_stats_books');
    snapshot.equalTo('bookUrl', bookUrl);
    await this.store.update({ isPrivate: isPrivate ? 1 : 0 }, snapshot);
    const book = await this.getBook(bookUrl);
    const bookKey = book ? BookIdentity.cloudIdentityValue(book) : '';
    if (bookKey) {
      await this.store.executeSql('UPDATE read_stats_books SET isPrivate=? WHERE bookKey=?', [isPrivate ? 1 : 0, bookKey]);
    }
    if (isPrivate) {
      await this.store.executeSql(`UPDATE read_stats_records SET cloudSuppressed=1, syncVersion=syncVersion+1
        WHERE (bookUrl=? OR (?<>'' AND bookKey=?)) AND cloudSuppressed=0`, [bookUrl, bookKey, bookKey]);
      CloudSyncChangeTracker.markDataChanged();
    }
  }

  async setBookPinned(bookUrl: string, pinned: boolean, modifiedTime: number = Date.now()): Promise<void> {
    if (!this.store || !bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('bookUrl', bookUrl);
    const affected = await this.store.update({
      isPinned: pinned ? 1 : 0,
      shelfModifiedTime: modifiedTime
    }, predicates);
    if (affected <= 0) {
      throw new Error(`置顶书籍未命中数据库记录: ${bookUrl}`);
    }
    CloudSyncChangeTracker.markDataChanged();
  }

  async getBookByIdentityKey(identityKey: string): Promise<Book | null> {
    if (!this.store || !identityKey) return null;
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.equalTo('identityKey', identityKey);
    const resultSet = await this.store.query(predicates, []);
    try {
      if (!resultSet.goToFirstRow()) return null;
      return this.resultSetToBook(resultSet);
    } finally {
      resultSet.close();
    }
  }

  /**
   * Local books use a content fingerprint for cross-device progress sync. The
   * fingerprint lives in the variable JSON rather than in the source-facing
   * schema, so older databases remain compatible.
   */
  async getBookByLocalContentHash(contentHash: string): Promise<Book | null> {
    const normalized = (contentHash || '').trim();
    if (!this.store || !normalized) return null;
    const books = await this.getAllBooks();
    for (const book of books) {
      if (book.origin === 'local' && book.getVariable('localContentHash') === normalized) {
        return book;
      }
    }
    return null;
  }

  async restoreBook(book: Book): Promise<void> {
    if (!this.store || !book.bookUrl) return;
    book.identityKey = BookIdentity.keyOfBook(book);
    const existing = await this.getBook(book.bookUrl) || await this.getBookByIdentityKey(book.identityKey);
    if (existing) {
      if (existing.bookUrl !== book.bookUrl) {
        book.bookUrl = existing.bookUrl;
      }
      await this.updateBook(book, true, 'cloud_restore_update');
      await this.recordBookChapterUpdate(book.bookUrl, book.confirmedChapterUpdateTime);
    } else {
      await this.insertBook(book, 'cloud_restore_insert');
    }
  }

  async getCustomBookGroups(): Promise<BookGroup[]> {
    const groups: BookGroup[] = [];
    if (!this.store) return groups;
    const resultSet = await this.store.querySql(
      'SELECT groupId, groupName, groupOrder, show, enableRefresh, pinned FROM book_groups WHERE groupId > 0 ' +
        'ORDER BY groupOrder, groupId'
    );
    try {
      while (resultSet.goToNextRow()) {
        const group = new BookGroup();
        group.groupId = resultSet.getLong(this.columnIndex(resultSet, 'groupId'));
        group.groupName = resultSet.getString(this.columnIndex(resultSet, 'groupName'));
        group.order = resultSet.getLong(this.columnIndex(resultSet, 'groupOrder'));
        group.show = resultSet.getLong(this.columnIndex(resultSet, 'show')) === 1;
        group.enableRefresh = resultSet.getLong(this.columnIndex(resultSet, 'enableRefresh')) === 1;
        group.pinned = resultSet.getLong(this.columnIndex(resultSet, 'pinned')) === 1;
        groups.push(group);
      }
    } finally {
      resultSet.close();
    }
    return groups;
  }

  async restoreBookGroup(group: BookGroup): Promise<void> {
    if (!this.store || group.groupId <= 0 || !group.groupName.trim()) return;
    const predicates = new relationalStore.RdbPredicates('book_groups');
    predicates.equalTo('groupId', group.groupId);
    const resultSet = await this.store.query(predicates, []);
    const bucket: relationalStore.ValuesBucket = {
      groupId: group.groupId,
      groupName: group.groupName,
      groupOrder: group.order,
      show: group.show ? 1 : 0,
      enableRefresh: group.enableRefresh ? 1 : 0
    };
    // 旧备份里的分组没有 pinned，缺省时不覆盖本机的置顶状态（新插入的行按列默认值不置顶）。
    if (typeof group.pinned === 'boolean') {
      bucket['pinned'] = group.pinned ? 1 : 0;
    }
    const exists = resultSet.rowCount > 0;
    resultSet.close();
    if (exists) {
      await this.store.update(bucket, predicates);
    } else {
      await this.store.insert('book_groups', bucket);
    }
    CloudSyncChangeTracker.markDataChanged();
  }

  async addBookGroup(groupName: string): Promise<BookGroup | null> {
    if (!this.store || !groupName.trim()) return null;
    const name = groupName.trim();
    const duplicate = await this.store.querySql('SELECT groupId FROM book_groups WHERE groupName = ?', [name]);
    const duplicateExists = duplicate.rowCount > 0;
    duplicate.close();
    if (duplicateExists) return null;
    const maxResult = await this.store.querySql('SELECT MAX(groupId) AS maxId FROM book_groups WHERE groupId > 0');
    let maxId = 0;
    try {
      if (maxResult.goToFirstRow()) {
        maxId = maxResult.getLong(maxResult.getColumnIndex('maxId'));
      }
    } finally {
      maxResult.close();
    }
    const group = new BookGroup();
    group.groupId = Math.max(0, maxId) + 1;
    group.groupName = name;
    group.order = group.groupId;
    await this.store.insert('book_groups', {
      groupId: group.groupId, groupName: group.groupName, groupOrder: group.order, show: 1, enableRefresh: 1
    });
    CloudSyncChangeTracker.markDataChanged();
    return group;
  }

  async renameBookGroup(groupId: number, groupName: string): Promise<boolean> {
    if (!this.store || groupId <= 0 || !groupName.trim()) return false;
    const name = groupName.trim();
    const duplicate = await this.store.querySql(
      'SELECT groupId FROM book_groups WHERE groupName = ? AND groupId != ?', [name, groupId]
    );
    const duplicateExists = duplicate.rowCount > 0;
    duplicate.close();
    if (duplicateExists) return false;
    const predicates = new relationalStore.RdbPredicates('book_groups');
    predicates.equalTo('groupId', groupId);
    await this.store.update({ groupName: name }, predicates);
    CloudSyncChangeTracker.markDataChanged();
    return true;
  }

  async setBookGroupPinned(groupId: number, pinned: boolean): Promise<void> {
    if (!this.store || groupId <= 0) return;
    const predicates = new relationalStore.RdbPredicates('book_groups');
    predicates.equalTo('groupId', groupId);
    const changed = await this.store.update({ pinned: pinned ? 1 : 0 }, predicates);
    if (changed <= 0) {
      throw new Error(`置顶分组未命中数据库记录: ${groupId}`);
    }
    CloudSyncChangeTracker.markDataChanged();
  }

  async updateBooksGroup(bookUrls: string[], groupId: number): Promise<void> {
    if (!this.store || bookUrls.length === 0) return;
    const predicates = new relationalStore.RdbPredicates('books');
    predicates.in('bookUrl', bookUrls);
    await this.store.update({ groupId: groupId }, predicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  async deleteBookGroup(groupId: number): Promise<void> {
    if (!this.store || groupId <= 0) return;
    const bookPredicates = new relationalStore.RdbPredicates('books');
    bookPredicates.equalTo('groupId', groupId);
    await this.store.update({ groupId: 0 }, bookPredicates);
    const groupPredicates = new relationalStore.RdbPredicates('book_groups');
    groupPredicates.equalTo('groupId', groupId);
    await this.store.delete(groupPredicates);
    CloudSyncChangeTracker.markDataChanged();
  }

  private resultSetToBook(resultSet: relationalStore.ResultSet,
    columns: Map<string, number> = this.columnIndexMap(resultSet)): Book {
    const book = new Book();
    book.bookUrl = this.readStringColumn(resultSet, columns, 'bookUrl');
    book.tocUrl = this.readStringColumn(resultSet, columns, 'tocUrl');
    book.origin = this.readStringColumn(resultSet, columns, 'origin', 'local');
    book.originName = this.readStringColumn(resultSet, columns, 'originName');
    book.name = this.readStringColumn(resultSet, columns, 'name');
    book.author = this.readStringColumn(resultSet, columns, 'author');
    book.kind = this.readStringColumn(resultSet, columns, 'kind');
    book.status = this.readStringColumn(resultSet, columns, 'status');
    book.customTag = this.readStringColumn(resultSet, columns, 'customTag');
    book.coverUrl = this.readStringColumn(resultSet, columns, 'coverUrl');
    book.customCoverUrl = this.readStringColumn(resultSet, columns, 'customCoverUrl');
    book.intro = this.readStringColumn(resultSet, columns, 'intro');
    book.customIntro = this.readStringColumn(resultSet, columns, 'customIntro');
    book.charset = this.readStringColumn(resultSet, columns, 'charset');
    book.type = this.readLongColumn(resultSet, columns, 'type');
    book.group = this.readLongColumn(resultSet, columns, 'groupId');
    book.isPinned = this.readLongColumn(resultSet, columns, 'isPinned') === 1;
    book.latestChapterTitle = this.readStringColumn(resultSet, columns, 'latestChapterTitle');
    book.updateTime = this.readStringColumn(resultSet, columns, 'updateTime');
    book.latestChapterTime = this.readLongColumn(resultSet, columns, 'latestChapterTime');
    book.confirmedChapterUpdateTime = this.readLongColumn(resultSet, columns, 'confirmedChapterUpdateTime');
    book.lastCheckTime = this.readLongColumn(resultSet, columns, 'lastCheckTime');
    book.lastCheckCount = this.readLongColumn(resultSet, columns, 'lastCheckCount');
    book.totalChapterNum = this.readLongColumn(resultSet, columns, 'totalChapterNum');
    book.durChapterTitle = this.readStringColumn(resultSet, columns, 'durChapterTitle');
    book.durChapterIndex = this.readLongColumn(resultSet, columns, 'durChapterIndex');
    book.durChapterPos = this.readLongColumn(resultSet, columns, 'durChapterPos');
    book.durChapterTime = this.readLongColumn(resultSet, columns, 'durChapterTime');
    book.wordCount = this.readStringColumn(resultSet, columns, 'wordCount');
    book.canUpdate = this.readLongColumn(resultSet, columns, 'canUpdate', 1) === 1;
    book.order = this.readLongColumn(resultSet, columns, 'bookOrder');
    book.originOrder = this.readLongColumn(resultSet, columns, 'originOrder');
    book.variable = this.readStringColumn(resultSet, columns, 'variable');
    const readConfigStr = this.readStringColumn(resultSet, columns, 'readConfig');
    if (readConfigStr) {
      try {
        book.readConfig = JSON.parse(readConfigStr);
      } catch (e) {
        book.readConfig = null;
      }
    }
    book.syncTime = this.readLongColumn(resultSet, columns, 'syncTime');
    book.identityKey = this.readStringColumn(resultSet, columns, 'identityKey') || BookIdentity.keyOfBook(book);
    book.pendingAddToShelf = this.readLongColumn(resultSet, columns, 'pendingAddToShelf') === 1;
    book.isPrivate = this.readLongColumn(resultSet, columns, 'isPrivate') === 1;
    book.shelfModifiedTime = this.readLongColumn(resultSet, columns, 'shelfModifiedTime');
    return book;
  }

  /**
   * 列名到列号；每个结果集只查一次（按结果集对象记住），免得每行每列都跨一次原生接口按名字找。
   * 逐行读取的循环跑在主线程上，书架、书源、目录动辄几千行，这里省下的是成千上万次原生调用。
   */
  private columnIndexMap(resultSet: relationalStore.ResultSet): Map<string, number> {
    const cached = AppDatabase.resultSetColumns.get(resultSet);
    if (cached) return cached;
    const columns = new Map<string, number>();
    const names = resultSet.columnNames || [];
    for (let i = 0; i < names.length; i++) {
      if (!columns.has(names[i])) columns.set(names[i], i);
    }
    // SQLite 列名不分大小写：写法不同的名字也认，与原生 getColumnIndex 一致。
    for (let i = 0; i < names.length; i++) {
      const lower = names[i].toLowerCase();
      if (!columns.has(lower)) columns.set(lower, i);
    }
    AppDatabase.resultSetColumns.set(resultSet, columns);
    return columns;
  }

  /**
   * 与 resultSet.getColumnIndex 相同（没有这一列时为 -1），但同一结果集里每个列名只查一次：
   * 先看列名表，表里没有的再问一次原生接口并记下结果（列名表取不到时也不会把有的列当成没有）。
   */
  private columnIndex(resultSet: relationalStore.ResultSet, column: string): number {
    const columns = this.columnIndexMap(resultSet);
    const index = columns.get(column);
    if (index !== undefined) return index;
    const lower = columns.get(column.toLowerCase());
    if (lower !== undefined) return lower;
    const native = resultSet.getColumnIndex(column);
    columns.set(column, native);
    return native;
  }

  /**
   * 在 RDB 后台线程上把结果集分批取完（调用方负责 close），行按列名取值。
   * querySql 虽然是 await 的，结果集却是懒执行的：goToFirstRow/goToNextRow 时才真正跑 sqlite3_step，就在调用它的
   * 主线程上。整表、整索引扫描平时几百毫秒，应用在后台放久了页缓存全冷，回前台时一行行读盘能卡满 6 秒被判
   * THREAD_BLOCK。getRows 把取行挪到后台线程，主线程只接结果；后台整理这类大查询用它，不要逐行 goTo。
   */
  private async fetchRows(resultSet: relationalStore.ResultSet, batch: number = 2000): Promise<relationalStore.ValuesBucket[]> {
    const rows: relationalStore.ValuesBucket[] = [];
    while (true) {
      const part = await resultSet.getRows(batch);
      for (const row of part) rows.push(row);
      if (part.length < batch) break;
    }
    return rows;
  }

  private static bucketNumber(row: relationalStore.ValuesBucket, column: string): number {
    const value = row[column];
    return value === null || value === undefined ? 0 : Number(value);
  }

  private static bucketString(row: relationalStore.ValuesBucket, column: string): string {
    const value = row[column];
    return value === null || value === undefined ? '' : String(value);
  }

  private readStringColumn(resultSet: relationalStore.ResultSet, columns: Map<string, number>, column: string,
    fallback: string = ''): string {
    const known = columns.get(column);
    const index = known !== undefined ? known : this.columnIndex(resultSet, column);
    if (index < 0) return fallback;
    return resultSet.getString(index) || fallback;
  }

  private readLongColumn(resultSet: relationalStore.ResultSet, columns: Map<string, number>, column: string,
    fallback: number = 0): number {
    const known = columns.get(column);
    const index = known !== undefined ? known : this.columnIndex(resultSet, column);
    if (index < 0) return fallback;
    return resultSet.getLong(index);
  }

  private getStringColumn(resultSet: relationalStore.ResultSet, column: string, fallback: string = ''): string {
    const index = this.columnIndex(resultSet, column);
    if (index < 0) {
      return fallback;
    }
    return resultSet.getString(index) || fallback;
  }

  private getLongColumn(resultSet: relationalStore.ResultSet, column: string, fallback: number = 0): number {
    const index = this.columnIndex(resultSet, column);
    if (index < 0) {
      return fallback;
    }
    return resultSet.getLong(index);
  }

  /**
   * 新书源排在非置顶书源最前面。reservedOrder 由 reserveTopBookSourceOrders 预留，
   * 批量导入时用它保持文件内顺序；不传时单独为这一个书源腾出最前的位置。
   */
  async insertBookSource(source: BookSource, reservedOrder: number = -1): Promise<boolean> {
    if (!this.store) return false;
    const bucket: relationalStore.ValuesBucket = {
      bookSourceUrl: source.bookSourceUrl,
      bookSourceName: source.bookSourceName,
      bookSourceType: source.bookSourceType,
      bookSourceGroup: SourceGroupName.clean(source.bookSourceGroup),
      bookSourceComment: source.bookSourceComment,
      loginUrl: source.loginUrl,
      loginUi: source.loginUi,
      loginCheckJs: source.loginCheckJs,
      loginHeader: source.loginHeader,
      loginInfo: source.loginInfo,
      rawSourceJson: source.rawSourceJson,
      bookUrlPattern: source.bookUrlPattern,
      searchUrl: source.searchUrl,
      exploreUrl: source.exploreUrl,
      jsLib: source.jsLib,
      header: source.header,
      bookListRule: JSON.stringify(source.bookListRule),
      searchRule: JSON.stringify(source.searchRule),
      exploreRule: JSON.stringify(source.exploreRule),
      bookInfoRule: JSON.stringify(source.bookInfoRule),
      tocRule: JSON.stringify(source.tocRule),
      contentRule: JSON.stringify(source.contentRule),
      variableComment: source.variableComment,
      variable: source.variable,
      lastUpdateTime: source.lastUpdateTime,
      respondTime: source.respondTime,
      customOrder: source.customOrder,
      customButton: source.customButton ? 1 : 0,
      eventListener: source.eventListener ? 1 : 0,
      isPinned: source.isPinned ? 1 : 0,
      enabled: source.enabled ? 1 : 0,
      enabledExplore: source.enabledExplore ? 1 : 0,
      isLocked: source.isLocked ? 1 : 0,
      validationStatus: this.normalizeBookSourceValidationStatus(source.validationStatus),
      weight: source.weight,
      concurrentRate: source.concurrentRate,
      enabledCookieJar: source.enabledCookieJar ? 1 : 0
    };

    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', source.bookSourceUrl);
    const resultSet = await this.store.query(predicates, []);
    const exists = resultSet.goToFirstRow();
    if (exists) {
      let locked = false;
      try {
        locked = this.getLongColumn(resultSet, 'isLocked') === 1;
        if (!locked) {
          // 导入更新已有书源时保留用户在管理页设置的顺序。
          bucket['customOrder'] = this.getLongColumn(resultSet, 'customOrder');
          source.customOrder = bucket['customOrder'] as number;
          bucket['isPinned'] = this.getLongColumn(resultSet, 'isPinned');
          source.isPinned = bucket['isPinned'] === 1;
          // 登录信息、脚本设置和运行时缓存属于用户状态，更新书源定义时不能被覆盖。
          // 同一地址的书源在原生与兼容格式之间替换时除外：两种格式的状态互不通用，沿用会带入对方的残留值。
          const sameFormat = this.getStringColumn(resultSet, 'jsLib').startsWith(NATIVE_SOURCE_JSLIB_HEAD) ===
            (source.jsLib || '').startsWith(NATIVE_SOURCE_JSLIB_HEAD);
          bucket['variable'] = sameFormat ? this.getStringColumn(resultSet, 'variable') : '';
          source.variable = bucket['variable'] as string;
          bucket['loginHeader'] = sameFormat ? this.getStringColumn(resultSet, 'loginHeader') : '';
          source.loginHeader = bucket['loginHeader'] as string;
          bucket['loginInfo'] = sameFormat ? this.getStringColumn(resultSet, 'loginInfo') : '';
          source.loginInfo = bucket['loginInfo'] as string;
        }
      } finally {
        resultSet.close();
      }
      if (locked) return false;
      await this.store.update(bucket, predicates);
    } else {
      resultSet.close();
      if (reservedOrder < 0) {
        await this.store.executeSql('UPDATE book_sources SET customOrder = customOrder + 1');
      }
      source.customOrder = Math.max(0, reservedOrder);
      bucket['customOrder'] = source.customOrder;
      bucket['addedTime'] = Date.now();
      await this.store.insert('book_sources', bucket);
    }
    this.markBookSourcesChanged();
    return true;
  }

  async updateBookSource(source: BookSource, originalBookSourceUrl: string = ''): Promise<void> {
    if (!this.store) return;
    const lookupUrl = originalBookSourceUrl || source.bookSourceUrl;
    if (await this.isBookSourceLocked(lookupUrl)) return;
    const bucket: relationalStore.ValuesBucket = {
      bookSourceUrl: source.bookSourceUrl,
      bookSourceName: source.bookSourceName,
      bookSourceType: source.bookSourceType,
      bookSourceGroup: SourceGroupName.clean(source.bookSourceGroup),
      bookSourceComment: source.bookSourceComment,
      loginUrl: source.loginUrl,
      loginUi: source.loginUi,
      loginCheckJs: source.loginCheckJs,
      loginHeader: source.loginHeader,
      loginInfo: source.loginInfo,
      rawSourceJson: source.rawSourceJson,
      bookUrlPattern: source.bookUrlPattern,
      searchUrl: source.searchUrl,
      exploreUrl: source.exploreUrl,
      jsLib: source.jsLib,
      header: source.header,
      bookListRule: JSON.stringify(source.bookListRule),
      searchRule: JSON.stringify(source.searchRule),
      exploreRule: JSON.stringify(source.exploreRule),
      bookInfoRule: JSON.stringify(source.bookInfoRule),
      tocRule: JSON.stringify(source.tocRule),
      contentRule: JSON.stringify(source.contentRule),
      variableComment: source.variableComment,
      variable: source.variable,
      lastUpdateTime: source.lastUpdateTime,
      respondTime: source.respondTime,
      customOrder: source.customOrder,
      customButton: source.customButton ? 1 : 0,
      eventListener: source.eventListener ? 1 : 0,
      isPinned: source.isPinned ? 1 : 0,
      enabled: source.enabled ? 1 : 0,
      enabledExplore: source.enabledExplore ? 1 : 0,
      isLocked: source.isLocked ? 1 : 0,
      validationStatus: this.normalizeBookSourceValidationStatus(source.validationStatus),
      weight: source.weight,
      concurrentRate: source.concurrentRate,
      enabledCookieJar: source.enabledCookieJar ? 1 : 0
    };

    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', lookupUrl);
    await this.store.update(bucket, predicates);
    this.markBookSourcesChanged();
  }

  async deleteBookSource(bookSourceUrl: string): Promise<void> {
    if (!this.store) return;
    if (await this.isBookSourceLocked(bookSourceUrl)) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.delete(predicates);
    this.markBookSourcesChanged();
  }

  async deleteBookSourceForSync(bookSourceUrl: string): Promise<void> {
    if (!this.store || !bookSourceUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.delete(predicates);
    this.markBookSourcesChanged();
  }

  async getBookSource(bookSourceUrl: string): Promise<BookSource | null> {
    if (!this.store) return null;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    const resultSet = await this.store.query(predicates, []);
    try {
      if (!resultSet.goToFirstRow()) return null;
      return this.resultSetToBookSource(resultSet);
    } finally {
      resultSet.close();
    }
  }

  /** 只数条数，不读规则内容。 */
  async countBookSources(): Promise<number> {
    if (!this.store) return 0;
    const resultSet = await this.store.querySql('SELECT COUNT(*) as count FROM book_sources');
    try {
      return resultSet.goToFirstRow() ? resultSet.getLong(this.columnIndex(resultSet, 'count')) : 0;
    } finally {
      resultSet.close();
    }
  }

  async getAllBookSources(): Promise<BookSource[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.orderByDesc('isPinned');
    predicates.orderByAsc('isBottom');
    predicates.orderByAsc('customOrder');
    const resultSet = await this.store.query(predicates, []);
    const sources: BookSource[] = [];
    try {
      while (resultSet.goToNextRow()) {
        sources.push(this.resultSetToBookSource(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return sources;
  }

  /**
   * 云同步只需要可执行的书源字段。排除 Android 备份带来的 rawSourceJson，避免在同步
   * 大量书源时把仅供回导出的原始副本全部加载到内存。
   */
  async getBookSourcesForCloudSync(): Promise<BookSource[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.orderByDesc('isPinned');
    predicates.orderByAsc('isBottom');
    predicates.orderByAsc('customOrder');
    const columns = [
      'bookSourceUrl', 'bookSourceName', 'bookSourceType', 'bookSourceGroup', 'bookSourceComment',
      'loginUrl', 'loginUi', 'loginCheckJs', 'loginHeader',
      'bookUrlPattern', 'searchUrl', 'exploreUrl', 'jsLib', 'header',
      'bookListRule', 'searchRule', 'exploreRule', 'bookInfoRule', 'tocRule', 'contentRule',
      'variableComment', 'lastUpdateTime', 'respondTime', 'customOrder', 'customButton',
      'eventListener', 'isPinned', 'enabled', 'enabledExplore', 'isLocked', 'validationStatus',
      'weight', 'concurrentRate', 'enabledCookieJar'
    ];
    const resultSet = await this.store.query(predicates, columns);
    const sources: BookSource[] = [];
    try {
      while (resultSet.goToNextRow()) {
        sources.push(this.resultSetToBookSource(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return sources;
  }

  async restoreBookSource(source: BookSource): Promise<void> {
    if (!this.store || !source.bookSourceUrl) return;
    const bucket: relationalStore.ValuesBucket = {
      bookSourceUrl: source.bookSourceUrl,
      bookSourceName: source.bookSourceName,
      bookSourceType: source.bookSourceType,
      bookSourceGroup: SourceGroupName.clean(source.bookSourceGroup),
      bookSourceComment: source.bookSourceComment,
      loginUrl: source.loginUrl,
      loginUi: source.loginUi,
      loginCheckJs: source.loginCheckJs,
      loginHeader: source.loginHeader,
      loginInfo: source.loginInfo,
      rawSourceJson: source.rawSourceJson,
      bookUrlPattern: source.bookUrlPattern,
      searchUrl: source.searchUrl,
      exploreUrl: source.exploreUrl,
      jsLib: source.jsLib,
      header: source.header,
      bookListRule: JSON.stringify(source.bookListRule),
      searchRule: JSON.stringify(source.searchRule),
      exploreRule: JSON.stringify(source.exploreRule),
      bookInfoRule: JSON.stringify(source.bookInfoRule),
      tocRule: JSON.stringify(source.tocRule),
      contentRule: JSON.stringify(source.contentRule),
      variableComment: source.variableComment,
      variable: source.variable,
      lastUpdateTime: source.lastUpdateTime,
      respondTime: source.respondTime,
      customOrder: source.customOrder,
      customButton: source.customButton ? 1 : 0,
      eventListener: source.eventListener ? 1 : 0,
      isPinned: source.isPinned ? 1 : 0,
      enabled: source.enabled ? 1 : 0,
      enabledExplore: source.enabledExplore ? 1 : 0,
      isLocked: source.isLocked ? 1 : 0,
      validationStatus: this.normalizeBookSourceValidationStatus(source.validationStatus),
      weight: source.weight,
      concurrentRate: source.concurrentRate,
      enabledCookieJar: source.enabledCookieJar ? 1 : 0
    };
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', source.bookSourceUrl);
    const resultSet = await this.store.query(predicates, []);
    const exists = resultSet.rowCount > 0;
    resultSet.close();
    if (exists) {
      await this.store.update(bucket, predicates);
    } else {
      bucket['addedTime'] = Date.now();
      await this.store.insert('book_sources', bucket);
    }
    this.markBookSourcesChanged();
  }

  /**
   * 为一批即将导入的书源预留最前面的排序号：只给库里还没有的地址分配，
   * 已有书源整体后移一次，返回地址到排序号的映射（按传入顺序从 0 开始）。
   */
  async reserveTopBookSourceOrders(bookSourceUrls: string[]): Promise<Map<string, number>> {
    const orders = new Map<string, number>();
    if (!this.store || bookSourceUrls.length === 0) return orders;
    const existing = new Set<string>();
    const resultSet = await this.store.querySql('SELECT bookSourceUrl FROM book_sources');
    try {
      while (resultSet.goToNextRow()) {
        existing.add(resultSet.getString(this.columnIndex(resultSet, 'bookSourceUrl')));
      }
    } finally {
      resultSet.close();
    }
    for (const url of bookSourceUrls) {
      if (url && !existing.has(url) && !orders.has(url)) orders.set(url, orders.size);
    }
    if (orders.size > 0) {
      await this.store.executeSql(`UPDATE book_sources SET customOrder = customOrder + ${orders.size}`);
    }
    return orders;
  }

  /** 加入时间只在主应用库里记录，不进入书源定义和云同步。 */
  async getBookSourceAddedTimes(): Promise<Map<string, number>> {
    const times = new Map<string, number>();
    if (!this.store) return times;
    const resultSet = await this.store.querySql('SELECT bookSourceUrl, addedTime FROM book_sources');
    try {
      while (resultSet.goToNextRow()) {
        times.set(resultSet.getString(this.columnIndex(resultSet, 'bookSourceUrl')),
          this.getLongColumn(resultSet, 'addedTime'));
      }
    } finally {
      resultSet.close();
    }
    return times;
  }

  /** 恢复备份时写回原来的加入时间。 */
  async restoreBookSourceAddedTimes(times: Record<string, number>): Promise<void> {
    if (!this.store) return;
    const urls = Object.keys(times);
    if (urls.length === 0) return;
    const transaction = await this.store.createTransaction();
    try {
      for (const url of urls) {
        const time = Math.floor(Number(times[url]) || 0);
        if (!url || time <= 0) continue;
        const predicates = new relationalStore.RdbPredicates('book_sources');
        predicates.equalTo('bookSourceUrl', url);
        await transaction.update({ addedTime: time }, predicates);
      }
      await transaction.commit();
    } catch (e) {
      await transaction.rollback();
      throw e;
    }
  }

  /** 列表只读取轻量字段；规则详情在实际使用时再按主键加载。 */
  async getBookSourceSummaries(): Promise<BookSource[]> {
    if (!this.store) return [];
    const columns = [
      'bookSourceUrl', 'bookSourceName', 'bookSourceGroup', 'loginUrl', 'loginUi',
      'loginCheckJs', 'loginHeader', 'exploreUrl', 'lastUpdateTime', 'customOrder', 'isPinned', 'enabled', 'enabledExplore', 'isLocked',
      'validationStatus'
    ];
    // 列表不加载完整 jsLib，只取开头一小段判断是否为原生书源。
    const resultSet = await this.store.querySql(
      `SELECT ${columns.join(', ')}, substr(jsLib, 1, ${NATIVE_SOURCE_JSLIB_HEAD.length}) AS jsLibHead ` +
        'FROM book_sources ORDER BY isPinned DESC, isBottom ASC, customOrder ASC');
    const sources: BookSource[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const source = new BookSource();
        source.sourceFormat = this.getStringColumn(resultSet, 'jsLibHead') === NATIVE_SOURCE_JSLIB_HEAD ? 'native' : '';
        source.bookSourceUrl = resultSet.getString(this.columnIndex(resultSet, 'bookSourceUrl'));
        source.bookSourceName = resultSet.getString(this.columnIndex(resultSet, 'bookSourceName'));
        source.bookSourceGroup = SourceGroupName.clean(resultSet.getString(this.columnIndex(resultSet, 'bookSourceGroup')));
        source.loginUrl = resultSet.getString(this.columnIndex(resultSet, 'loginUrl'));
        source.loginUi = resultSet.getString(this.columnIndex(resultSet, 'loginUi'));
        source.loginCheckJs = resultSet.getString(this.columnIndex(resultSet, 'loginCheckJs'));
        source.loginHeader = resultSet.getString(this.columnIndex(resultSet, 'loginHeader'));
        source.exploreUrl = resultSet.getString(this.columnIndex(resultSet, 'exploreUrl'));
        source.lastUpdateTime = resultSet.getLong(this.columnIndex(resultSet, 'lastUpdateTime'));
        source.customOrder = resultSet.getLong(this.columnIndex(resultSet, 'customOrder'));
        source.isPinned = this.getLongColumn(resultSet, 'isPinned') === 1;
        source.enabled = resultSet.getLong(this.columnIndex(resultSet, 'enabled')) === 1;
        source.enabledExplore = resultSet.getLong(this.columnIndex(resultSet, 'enabledExplore')) === 1;
        source.isLocked = this.getLongColumn(resultSet, 'isLocked') === 1;
        source.validationStatus = this.normalizeBookSourceValidationStatus(
          this.getLongColumn(resultSet, 'validationStatus'));
        sources.push(source);
      }
    } finally {
      resultSet.close();
    }
    return sources;
  }

  async updateBookSourceListFields(bookSourceUrl: string, fields: Record<string, string | number>): Promise<void> {
    if (!this.store) return;
    if (await this.isBookSourceLocked(bookSourceUrl)) return;
    const bucket: relationalStore.ValuesBucket = {};
    if (fields['bookSourceGroup'] !== undefined) bucket['bookSourceGroup'] = SourceGroupName.clean(String(fields['bookSourceGroup']));
    if (fields['enabled'] !== undefined) bucket['enabled'] = fields['enabled'];
    if (fields['enabledExplore'] !== undefined) bucket['enabledExplore'] = fields['enabledExplore'];
    if (fields['customOrder'] !== undefined) bucket['customOrder'] = fields['customOrder'];
    if (fields['validationStatus'] !== undefined) {
      bucket['validationStatus'] = this.normalizeBookSourceValidationStatus(Number(fields['validationStatus']));
    }
    bucket['lastUpdateTime'] = Date.now();
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.update(bucket, predicates);
    if (fields['bookSourceGroup'] !== undefined ||
      fields['enabled'] !== undefined ||
      fields['enabledExplore'] !== undefined ||
      fields['customOrder'] !== undefined) {
      this.markBookSourcesChanged();
    }
  }

  /** 只返回显式置底的书源；最后一项的位置不能用来推断用户意图。 */
  async getBottomBookSourceUrls(): Promise<string[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('isBottom', 1).equalTo('isPinned', 0);
    const resultSet = await this.store.query(predicates, ['bookSourceUrl']);
    const urls: string[] = [];
    try {
      while (resultSet.goToNextRow()) {
        urls.push(resultSet.getString(this.columnIndex(resultSet, 'bookSourceUrl')));
      }
    } finally {
      resultSet.close();
    }
    return urls;
  }

  /** 书源排序属于列表管理信息，不受书源内容锁定状态影响。 */
  async updateBookSourceOrders(bookSourceUrls: string[], position?: BookSourcePositionUpdate): Promise<void> {
    if (!this.store) throw new Error('书源数据库未初始化');
    if (bookSourceUrls.length === 0) return;
    const transaction = await this.store.createTransaction();
    try {
      for (let index = 0; index < bookSourceUrls.length; index++) {
        const bookSourceUrl = bookSourceUrls[index];
        if (!bookSourceUrl) continue;
        const predicates = new relationalStore.RdbPredicates('book_sources');
        predicates.equalTo('bookSourceUrl', bookSourceUrl);
        const bucket: relationalStore.ValuesBucket = { customOrder: index };
        if (position && position.bookSourceUrl === bookSourceUrl) {
          bucket['isPinned'] = position.isPinned ? 1 : 0;
          bucket['isBottom'] = position.isBottom && !position.isPinned ? 1 : 0;
        }
        await transaction.update(bucket, predicates);
      }
      await transaction.commit();
    } catch (e) {
      await transaction.rollback();
      throw e;
    }
    this.markBookSourcesChanged();
  }

  /** 置顶属于列表管理信息，不受书源规则锁定状态影响。 */
  async setBookSourcePinned(bookSourceUrl: string, pinned: boolean): Promise<void> {
    if (!this.store || !bookSourceUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    const bucket: relationalStore.ValuesBucket = { isPinned: pinned ? 1 : 0 };
    if (pinned) bucket['isBottom'] = 0;
    await this.store.update(bucket, predicates);
    this.markBookSourcesChanged();
  }

  /** 分组重命名或删除时更新归属；这类列表管理操作不改动书源规则内容。 */
  async updateBookSourceGroupMembership(bookSourceUrl: string, groupName: string): Promise<void> {
    if (!this.store || !bookSourceUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.update({ bookSourceGroup: SourceGroupName.clean(groupName), lastUpdateTime: Date.now() }, predicates);
    this.markBookSourcesChanged();
  }

  async setBookSourceLocked(bookSourceUrl: string, locked: boolean): Promise<void> {
    if (!this.store) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.update({ isLocked: locked ? 1 : 0 }, predicates);
    this.markBookSourcesChanged();
  }

  /** 校验结果是运行状态，锁定书源也需要正常记录。 */
  async updateBookSourceValidationStatus(bookSourceUrl: string, validationStatus: number): Promise<void> {
    if (!this.store || !bookSourceUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.update({
      validationStatus: this.normalizeBookSourceValidationStatus(validationStatus)
    }, predicates);
  }

  /** 批量写校验状态：同一状态的书源合成一条 UPDATE，批量校验不必每个书源各写一次库。 */
  async updateBookSourceValidationStatuses(statusByUrl: Map<string, number>): Promise<void> {
    if (!this.store || statusByUrl.size === 0) return;
    const urlsByStatus = new Map<number, string[]>();
    statusByUrl.forEach((status: number, url: string): void => {
      if (!url) return;
      const normalized = this.normalizeBookSourceValidationStatus(status);
      const urls = urlsByStatus.get(normalized);
      if (urls) urls.push(url);
      else urlsByStatus.set(normalized, [url]);
    });
    const chunkSize = 200;
    for (const entry of urlsByStatus.entries()) {
      const urls = entry[1];
      for (let start = 0; start < urls.length; start += chunkSize) {
        const predicates = new relationalStore.RdbPredicates('book_sources');
        predicates.in('bookSourceUrl', urls.slice(start, start + chunkSize));
        await this.store.update({ validationStatus: entry[0] }, predicates);
      }
    }
  }

  /** Runtime source variables (for mirror selection/login actions) remain writable for locked rule definitions. */
  async updateBookSourceVariable(bookSourceUrl: string, variable: string): Promise<void> {
    if (!this.store || !bookSourceUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    await this.store.update({ variable: variable || '' }, predicates);
    AppDatabase.sourceRevision++;
  }

  async updateBookSourceLoginRuntime(bookSourceUrl: string, variable: string, loginHeader: string,
    loginInfo: string): Promise<void> {
    if (!this.store || !bookSourceUrl) return;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    // 书源脚本每跑完一次都会来存一遍，多数时候没改任何东西。没变就不写，也不算书源变过：否则下次搜索前要把全部书源重读一遍。
    const current = await this.store.query(predicates, ['variable', 'loginHeader', 'loginInfo']);
    try {
      if (current.goToFirstRow() && this.getStringColumn(current, 'variable') === (variable || '') &&
        this.getStringColumn(current, 'loginHeader') === (loginHeader || '') &&
        this.getStringColumn(current, 'loginInfo') === (loginInfo || '')) return;
    } finally {
      current.close();
    }
    await this.store.update({
      variable: variable || '',
      loginHeader: loginHeader || '',
      loginInfo: loginInfo || ''
    }, predicates);
    AppDatabase.sourceRevision++;
  }

  private normalizeBookSourceValidationStatus(value: number): number {
    if (value === BookSource.VALIDATION_PASSED || value === BookSource.VALIDATION_FAILED ||
      value === BookSource.VALIDATION_NO_RESULTS || value === BookSource.VALIDATION_NEEDS_VERIFICATION ||
      value === BookSource.VALIDATION_TEMPORARY_ERROR) {
      return value;
    }
    return BookSource.VALIDATION_UNCHECKED;
  }

  private async isBookSourceLocked(bookSourceUrl: string): Promise<boolean> {
    if (!this.store || !bookSourceUrl) return false;
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('bookSourceUrl', bookSourceUrl);
    const resultSet = await this.store.query(predicates, ['isLocked']);
    try {
      if (!resultSet.goToFirstRow()) return false;
      return this.getLongColumn(resultSet, 'isLocked') === 1;
    } finally {
      resultSet.close();
    }
  }

  async getEnabledBookSources(): Promise<BookSource[]> {
    return this.getEnabledBookSourcesForRuleScope('all');
  }

  async getEnabledBookSourcesForSearch(): Promise<BookSource[]> {
    return this.getEnabledBookSourcesForRuleScope('search');
  }

  async getEnabledBookSourcesForExplore(): Promise<BookSource[]> {
    return this.getEnabledBookSourcesForRuleScope('explore');
  }

  private async getEnabledBookSourcesForRuleScope(ruleScope: string): Promise<BookSource[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.equalTo('enabled', 1);
    if (ruleScope === 'explore') predicates.equalTo('enabledExplore', 1);
    predicates.orderByDesc('isPinned');
    predicates.orderByAsc('isBottom');
    predicates.orderByAsc('customOrder');
    const columns = ruleScope === 'search' ? this.searchBookSourceColumns() :
      (ruleScope === 'explore' ? this.exploreBookSourceColumns() : []);
    const resultSet = await this.store.query(predicates, columns);
    const sources: BookSource[] = [];
    try {
      while (resultSet.goToNextRow()) {
        sources.push(this.resultSetToBookSource(resultSet, ruleScope));
      }
    } finally {
      resultSet.close();
    }
    return sources;
  }

  async searchBookSources(keyword: string): Promise<BookSource[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('book_sources');
    predicates.like('bookSourceName', `%${keyword}%`);
    predicates.orderByDesc('isPinned');
    predicates.orderByAsc('isBottom');
    predicates.orderByAsc('customOrder');
    const resultSet = await this.store.query(predicates, []);
    const sources: BookSource[] = [];
    try {
      while (resultSet.goToNextRow()) {
        sources.push(this.resultSetToBookSource(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return sources;
  }

  private resultSetToBookSource(resultSet: relationalStore.ResultSet, ruleScope: string = 'all'): BookSource {
    const source = new BookSource();
    source.bookSourceUrl = this.getStringColumn(resultSet, 'bookSourceUrl');
    source.bookSourceName = this.getStringColumn(resultSet, 'bookSourceName');
    source.bookSourceType = this.getLongColumn(resultSet, 'bookSourceType');
    source.bookSourceGroup = SourceGroupName.clean(this.getStringColumn(resultSet, 'bookSourceGroup'));
    source.bookSourceComment = this.getStringColumn(resultSet, 'bookSourceComment');
    source.loginUrl = this.getStringColumn(resultSet, 'loginUrl');
    source.loginUi = this.getStringColumn(resultSet, 'loginUi');
    source.loginCheckJs = this.getStringColumn(resultSet, 'loginCheckJs');
    source.loginHeader = this.getStringColumn(resultSet, 'loginHeader');
    source.loginInfo = this.getStringColumn(resultSet, 'loginInfo');
    source.rawSourceJson = this.getStringColumn(resultSet, 'rawSourceJson');
    source.bookUrlPattern = this.getStringColumn(resultSet, 'bookUrlPattern');
    source.searchUrl = this.getStringColumn(resultSet, 'searchUrl');
    source.exploreUrl = this.getStringColumn(resultSet, 'exploreUrl');
    source.jsLib = this.getStringColumn(resultSet, 'jsLib');
    source.sourceFormat = source.jsLib.startsWith(NATIVE_SOURCE_JSLIB_HEAD) ? 'native' : '';
    source.header = this.getStringColumn(resultSet, 'header');
    if (ruleScope === 'all') {
      try {
        source.bookListRule = JSON.parse(this.getStringColumn(resultSet, 'bookListRule'));
      } catch (e) {}
    }
    if (ruleScope === 'all' || ruleScope === 'search' || ruleScope === 'explore') {
      try {
        source.searchRule = JSON.parse(this.getStringColumn(resultSet, 'searchRule'));
      } catch (e) {}
    }
    if (ruleScope === 'all' || ruleScope === 'explore') {
      try {
        const parsed = JSON.parse(this.getStringColumn(resultSet, 'exploreRule')) as Object;
        if (parsed && !Array.isArray(parsed)) source.exploreRule = parsed as ExploreRule;
      } catch (e) {}
    }
    if (ruleScope === 'all') {
      try {
        source.bookInfoRule = JSON.parse(this.getStringColumn(resultSet, 'bookInfoRule'));
      } catch (e) {}
      try {
        const parsed = JSON.parse(this.getStringColumn(resultSet, 'tocRule')) as Object;
        if (parsed && !Array.isArray(parsed)) source.tocRule = parsed as TocRule;
        source.tocRule.nextTocUrl = source.tocRule.nextTocUrl || '';
      } catch (e) {}
      try {
        const parsed = JSON.parse(this.getStringColumn(resultSet, 'contentRule')) as Object;
        if (parsed && !Array.isArray(parsed)) source.contentRule = parsed as ContentRule;
        source.contentRule.sourceRegex = source.contentRule.sourceRegex || '';
        source.contentRule.nextContentUrl = source.contentRule.nextContentUrl || '';
        source.contentRule.imageDecode = source.contentRule.imageDecode || '';
      } catch (e) {}
    }
    if (source.sourceFormat === 'native') {
      if (source.searchUrl) {
        source.searchRule.bookList = source.searchRule.bookList || NATIVE_SOURCE_RULE_MARKER;
        source.searchRule.name = source.searchRule.name || NATIVE_SOURCE_RULE_MARKER;
        source.searchRule.bookUrl = source.searchRule.bookUrl || NATIVE_SOURCE_RULE_MARKER;
      }
      if (source.exploreUrl) {
        source.exploreRule.bookList = source.exploreRule.bookList || NATIVE_SOURCE_RULE_MARKER;
        source.exploreRule.name = source.exploreRule.name || NATIVE_SOURCE_RULE_MARKER;
        source.exploreRule.bookUrl = source.exploreRule.bookUrl || NATIVE_SOURCE_RULE_MARKER;
      }
    }
    source.variableComment = this.getStringColumn(resultSet, 'variableComment');
    source.variable = this.getStringColumn(resultSet, 'variable');
    source.lastUpdateTime = this.getLongColumn(resultSet, 'lastUpdateTime');
    source.respondTime = this.getLongColumn(resultSet, 'respondTime', 180000);
    source.customOrder = this.getLongColumn(resultSet, 'customOrder');
    source.customButton = this.getLongColumn(resultSet, 'customButton') === 1;
    source.eventListener = this.getLongColumn(resultSet, 'eventListener') === 1;
    source.isPinned = this.getLongColumn(resultSet, 'isPinned') === 1;
    source.enabled = this.getLongColumn(resultSet, 'enabled') === 1;
    source.isLocked = this.getLongColumn(resultSet, 'isLocked') === 1;
    source.enabledExplore = this.getLongColumn(resultSet, 'enabledExplore') === 1;
    source.validationStatus = this.normalizeBookSourceValidationStatus(
      this.getLongColumn(resultSet, 'validationStatus'));
    source.weight = this.getLongColumn(resultSet, 'weight');
    source.concurrentRate = this.getStringColumn(resultSet, 'concurrentRate');
    source.enabledCookieJar = this.getLongColumn(resultSet, 'enabledCookieJar', 1) === 1;
    return source;
  }

  private searchBookSourceColumns(): string[] {
    return [
      'bookSourceUrl', 'bookSourceName', 'bookSourceType', 'bookSourceGroup', 'bookSourceComment',
      'loginUrl', 'loginHeader', 'loginInfo', 'searchUrl', 'jsLib', 'header', 'searchRule',
      'variable', 'lastUpdateTime', 'respondTime', 'customOrder', 'customButton', 'eventListener',
      'isPinned', 'enabled', 'isLocked', 'validationStatus', 'weight', 'concurrentRate', 'enabledCookieJar'
    ];
  }

  private exploreBookSourceColumns(): string[] {
    return [
      'bookSourceUrl', 'bookSourceName', 'bookSourceType', 'bookSourceGroup', 'bookSourceComment',
      'loginUrl', 'loginHeader', 'loginInfo', 'searchUrl', 'exploreUrl', 'jsLib', 'header',
      'searchRule', 'exploreRule', 'variable', 'lastUpdateTime', 'respondTime', 'customOrder',
      'customButton', 'eventListener', 'isPinned', 'enabled', 'isLocked', 'enabledExplore',
      'validationStatus', 'weight', 'concurrentRate', 'enabledCookieJar'
    ];
  }

  async insertBookChapter(chapter: BookChapter): Promise<void> {
    if (!this.store) return;
    const bucket: relationalStore.ValuesBucket = {
      url: chapter.url,
      title: chapter.title,
      bookUrl: chapter.bookUrl,
      chapterIndex: chapter.index,
      isVip: chapter.isVip ? 1 : 0,
      isPay: chapter.isPay ? 1 : 0,
      resourceUrl: chapter.resourceUrl,
      tag: chapter.tag,
      startOffset: chapter.start,
      endOffset: chapter.end,
      variable: chapter.variable
    };

    await this.store.insert('book_chapters', bucket);
  }

  async insertBookChapters(chapters: BookChapter[]): Promise<void> {
    if (!this.store || chapters.length === 0) return;
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const chapter of chapters) {
      buckets.push({
        url: chapter.url,
        title: chapter.title,
        bookUrl: chapter.bookUrl,
        chapterIndex: chapter.index,
        isVip: chapter.isVip ? 1 : 0,
        isPay: chapter.isPay ? 1 : 0,
        resourceUrl: chapter.resourceUrl,
        tag: chapter.tag,
        startOffset: chapter.start,
        endOffset: chapter.end,
        variable: chapter.variable
      });
    }
    for (let offset = 0; offset < buckets.length; offset += AppDatabase.BATCH_INSERT_CHUNK_SIZE) {
      await this.store.batchInsert('book_chapters',
        buckets.slice(offset, offset + AppDatabase.BATCH_INSERT_CHUNK_SIZE));
    }
  }

  /** chars 是已经数好的各章字数（后台线程切章时顺带数的），不给时这里现数。 */
  async insertBookChaptersWithContents(bookUrl: string, chapters: BookChapter[], contents: string[],
    chars: number[] = []): Promise<void> {
    if (!this.store || !bookUrl || chapters.length === 0 || chapters.length !== contents.length) return;
    const buckets = this.chapterContentBuckets(bookUrl, chapters, contents, false, chars);
    const transaction = await this.store.createTransaction();
    try {
      await this.batchInsertChapterBuckets(transaction, buckets);
      await transaction.commit();
    } catch (e) {
      await transaction.rollback();
      throw e;
    }
  }

  /**
   * 整本换掉章节与正文缓存：删旧和写新在同一个事务里，写入失败或进程中途被杀时旧目录原样保留，
   * 不会留下“书还在、目录是空的”状态。本地书重新解析时用。
   * skipEmptyContents 为真时，正文为空串的章节只写目录、不写正文行（本地书导入时只分章，正文之后再补）。
   */
  async replaceBookChaptersWithContents(bookUrl: string, chapters: BookChapter[], contents: string[],
    skipEmptyContents: boolean = false): Promise<void> {
    if (!this.store || !bookUrl || chapters.length === 0 || chapters.length !== contents.length) {
      throw new Error('章节数据不完整，未替换目录');
    }
    const buckets = this.chapterContentBuckets(bookUrl, chapters, contents, skipEmptyContents);
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      if (!this.store) throw new Error('数据库未就绪');
      const transaction = await this.store.createTransaction();
      try {
        for (const table of ['book_chapters', 'book_contents', 'reader_image_refs', 'reader_pagination_cache']) {
          await transaction.execute('DELETE FROM ' + table + ' WHERE bookUrl=?', [bookUrl]);
        }
        await this.batchInsertChapterBuckets(transaction, buckets);
        await transaction.commit();
      } catch (e) {
        await transaction.rollback();
        throw e;
      }
    });
  }

  private async batchInsertChapterBuckets(transaction: relationalStore.Transaction,
    buckets: ChapterContentBuckets): Promise<void> {
    for (let offset = 0; offset < buckets.chapters.length; offset += AppDatabase.BATCH_INSERT_CHUNK_SIZE) {
      await transaction.batchInsert('book_chapters',
        buckets.chapters.slice(offset, offset + AppDatabase.BATCH_INSERT_CHUNK_SIZE));
    }
    // 正文行可能比章节少（见 replaceBookChaptersWithContents 的 skipEmptyContents），单独分块。
    for (let offset = 0; offset < buckets.contents.length; offset += AppDatabase.BATCH_INSERT_CHUNK_SIZE) {
      await transaction.batchInsert('book_contents',
        buckets.contents.slice(offset, offset + AppDatabase.BATCH_INSERT_CHUNK_SIZE));
    }
  }

  /** 已有正文行的章节序号。 */
  async getStoredChapterIndexes(bookUrl: string): Promise<Set<number>> {
    const indexes = new Set<number>();
    if (!this.store || !bookUrl) return indexes;
    const resultSet = await this.store.querySql('SELECT chapterIndex FROM book_contents WHERE bookUrl=?', [bookUrl]);
    try {
      while (resultSet.goToNextRow()) indexes.add(resultSet.getLong(0));
    } finally {
      resultSet.close();
    }
    return indexes;
  }

  /** 正文行数，用来判断本地书的正文是否已经补齐。 */
  async countStoredChapterContents(bookUrl: string): Promise<number> {
    if (!this.store || !bookUrl) return 0;
    const resultSet = await this.store.querySql('SELECT COUNT(*) FROM book_contents WHERE bookUrl=?', [bookUrl]);
    try {
      return resultSet.goToFirstRow() ? resultSet.getLong(0) : 0;
    } finally {
      resultSet.close();
    }
  }

  /**
   * 后台补齐本地书正文（见 LocalBookContentFill）：一批章节一个事务。
   * 只在目录里仍有这一章、且章节变量（来源片段）没变时写入：补的过程中书被删除或重新解析，旧结果不会写进新目录。
   * 已有正文行的（阅读时已经转换写入）保持不动。字数由调用方在后台线程算好传入。
   */
  async fillLocalChapterContents(bookUrl: string, chapters: BookChapter[], contents: string[],
    chars: number[]): Promise<void> {
    if (!this.store || !bookUrl || chapters.length === 0 || chapters.length !== contents.length ||
      chapters.length !== chars.length) {
      return;
    }
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      if (!this.store) return;
      const transaction = await this.store.createTransaction();
      try {
        const now = Date.now();
        for (let i = 0; i < chapters.length; i++) {
          const chapter = chapters[i];
          const content = contents[i];
          if (!content) continue;
          const exists = 'EXISTS (SELECT 1 FROM book_chapters WHERE bookUrl=? AND chapterIndex=? AND variable=?)';
          await transaction.execute('INSERT OR IGNORE INTO book_contents ' +
            '(bookUrl,chapterIndex,chapterUrl,chapterName,content,cacheDate,pinned,contentBytes,accessDate,cacheRevision,' +
            'imagesIndexed,contentChars) SELECT ?,?,?,?,?,?,0,?,?,1,1,? WHERE ' + exists,
            [bookUrl, chapter.index, chapter.url, chapter.title, content, now, AppDatabase.utf8ByteLength(content), now,
              chars[i], bookUrl, chapter.index, chapter.variable]);
          for (const path of ReaderImageReferences.paths(content)) {
            await transaction.execute('INSERT OR IGNORE INTO reader_image_refs SELECT ?,?,? WHERE ' + exists,
              [bookUrl, chapter.index, path, bookUrl, chapter.index, chapter.variable]);
          }
        }
        await transaction.commit();
      } catch (e) {
        await transaction.rollback();
        throw e as Error;
      }
    });
    for (let i = 0; i < chapters.length; i++) {
      if (contents[i]) ChapterWordCounts.remember(bookUrl, chapters[i].index, chars[i]);
    }
  }

  private chapterContentBuckets(bookUrl: string, chapters: BookChapter[], contents: string[],
    skipEmptyContents: boolean = false, chars: number[] = []): ChapterContentBuckets {
    const cacheDate = Date.now();
    const chapterBuckets: relationalStore.ValuesBucket[] = [];
    const contentBuckets: relationalStore.ValuesBucket[] = [];
    for (let i = 0; i < chapters.length; i++) {
      const chapter = chapters[i];
      chapterBuckets.push({
        url: chapter.url,
        title: chapter.title,
        bookUrl: chapter.bookUrl,
        chapterIndex: chapter.index,
        isVip: chapter.isVip ? 1 : 0,
        isPay: chapter.isPay ? 1 : 0,
        resourceUrl: chapter.resourceUrl,
        tag: chapter.tag,
        startOffset: chapter.start,
        endOffset: chapter.end,
        variable: chapter.variable
      });
      if (skipEmptyContents && !contents[i]) continue;
      contentBuckets.push({
        bookUrl: bookUrl,
        chapterIndex: chapter.index,
        chapterUrl: chapter.url,
        chapterName: chapter.title,
        content: contents[i] || ' ',
        cacheDate: cacheDate,
        contentChars: i < chars.length ? chars[i] : ChapterWordCounts.count(contents[i] || '')
      });
      chapter.cacheDate = cacheDate;
    }
    const buckets = new ChapterContentBuckets();
    buckets.chapters = chapterBuckets;
    buckets.contents = contentBuckets;
    return buckets;
  }

  async deleteBookChapters(bookUrl: string): Promise<void> {
    if (!this.store) return;
    const predicates = new relationalStore.RdbPredicates('book_chapters');
    predicates.equalTo('bookUrl', bookUrl);
    await this.store.delete(predicates);
    await this.deleteReaderPaginationCache(bookUrl);
  }

  async getBookChapters(bookUrl: string): Promise<BookChapter[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('book_chapters');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.orderByAsc('chapterIndex');
    const resultSet = await this.store.query(predicates, []);
    const chapters: BookChapter[] = [];
    try {
      while (resultSet.goToNextRow()) {
        chapters.push(this.resultSetToBookChapter(resultSet));
      }
    } finally {
      resultSet.close();
    }
    const cacheDates = await this.getBookChapterCacheDateMap(bookUrl);
    for (const chapter of chapters) {
      chapter.cacheDate = cacheDates.get(chapter.index) || 0;
    }
    return chapters;
  }

  async searchBookChapters(bookUrl: string, keyword: string): Promise<BookChapter[]> {
    if (!this.store || !bookUrl || !keyword.trim()) return [];
    const predicates = new relationalStore.RdbPredicates('book_chapters');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.like('title', `%${keyword.trim()}%`);
    predicates.orderByAsc('chapterIndex');
    const resultSet = await this.store.query(predicates, []);
    const chapters: BookChapter[] = [];
    try {
      while (resultSet.goToNextRow()) {
        chapters.push(this.resultSetToBookChapter(resultSet));
      }
    } finally {
      resultSet.close();
    }
    const cacheDates = await this.getBookChapterCacheDateMap(bookUrl);
    for (const chapter of chapters) {
      chapter.cacheDate = cacheDates.get(chapter.index) || 0;
    }
    return chapters;
  }

  async getBookChapterCount(bookUrl: string): Promise<number> {
    if (!this.store) return 0;
    // rowCount 要把整本目录逐行走一遍（在主线程），COUNT(*) 走 bookUrl 索引只回一行。
    const resultSet = await this.store.querySql(
      'SELECT COUNT(*) AS n FROM book_chapters WHERE bookUrl = ?', [bookUrl]);
    try {
      return resultSet.goToFirstRow() ? resultSet.getLong(0) : 0;
    } finally {
      resultSet.close();
    }
  }

  /** 本地目录最后一章的标题；还没有目录时为空串。 */
  async getLastChapterTitle(bookUrl: string): Promise<string> {
    if (!this.store) return '';
    const resultSet = await this.store.querySql(
      'SELECT title FROM book_chapters WHERE bookUrl = ? ORDER BY chapterIndex DESC LIMIT 1', [bookUrl]);
    try {
      return resultSet.goToFirstRow() ? resultSet.getString(0) : '';
    } finally {
      resultSet.close();
    }
  }

  async hasChapterTitled(bookUrl: string, title: string): Promise<boolean> {
    if (!this.store) return false;
    const resultSet = await this.store.querySql(
      'SELECT 1 FROM book_chapters WHERE bookUrl = ? AND title = ? LIMIT 1', [bookUrl, title]);
    try {
      return resultSet.goToFirstRow();
    } finally {
      resultSet.close();
    }
  }

  /** 每章缓存正文的字数（下标是章节序号，没缓存的章节为 0）；用来把阅读位置换算成全书字符位置。 */
  async getCachedChapterContentLengths(bookUrl: string): Promise<number[]> {
    if (!this.store) return [];
    const resultSet = await this.store.querySql(
      'SELECT chapterIndex, length(content) AS len FROM book_contents WHERE bookUrl = ?', [bookUrl]);
    const lengths: number[] = [];
    try {
      const indexColumn = this.columnIndex(resultSet, 'chapterIndex');
      const lengthColumn = this.columnIndex(resultSet, 'len');
      while (resultSet.goToNextRow()) {
        const index = resultSet.getLong(indexColumn);
        if (index < 0 || index > 1000000) continue;
        while (lengths.length <= index) lengths.push(0);
        lengths[index] = resultSet.getLong(lengthColumn);
      }
    } finally {
      resultSet.close();
    }
    return lengths;
  }

  /**
   * 传入 expected 时核对这一行记下的章节地址/章名：对不上（目录挪过、用的是临时通用目录）就当没缓存，
   * 免得把别的章节正文配到这一章的标题下。
   */
  async getCachedChapterContent(bookUrl: string, chapterIndex: number,
    expected: BookChapter | null = null): Promise<string> {
    if (!this.store) return '';
    const predicates = new relationalStore.RdbPredicates('book_contents');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.equalTo('chapterIndex', chapterIndex);
    const resultSet = await this.store.query(predicates, expected ? ['content', 'chapterUrl', 'chapterName'] : ['content']);
    try {
      if (!resultSet.goToFirstRow()) return '';
      if (expected && !CachedChapterRealign.matches(resultSet.getString(this.columnIndex(resultSet, 'chapterUrl')) || '',
        resultSet.getString(this.columnIndex(resultSet, 'chapterName')) || '', expected)) {
        console.warn('[AppDatabase] cached content belongs to another chapter, ignore:', chapterIndex);
        return '';
      }
      return resultSet.getString(this.columnIndex(resultSet, 'content')) || '';
    } finally {
      resultSet.close();
    }
  }

  /**
   * 目录换新后把已缓存正文挪到新序号，规则见 CachedChapterRealign；对不上的行连同图片引用一起删掉。
   * 挪动先换成负数临时序号再翻回来，避开 (bookUrl, chapterIndex) 主键冲突。
   */
  async realignCachedChapterContents(bookUrl: string, chapters: BookChapter[]): Promise<void> {
    if (!this.store || !bookUrl) return;
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      if (!this.store) return;
      const transaction = await this.store.createTransaction();
      try {
        const rows: CachedChapterRow[] = [];
        const rs = await transaction.querySql(
          'SELECT chapterIndex,chapterUrl,chapterName FROM book_contents WHERE bookUrl=?', [bookUrl]);
        try {
          while (rs.goToNextRow()) {
            rows.push({ index: rs.getLong(0), url: rs.getString(1) || '', title: rs.getString(2) || '' });
          }
        } finally {
          rs.close();
        }
        const plan = CachedChapterRealign.plan(rows, chapters);
        if (plan.isUnchanged()) {
          await transaction.commit();
          return;
        }
        for (const index of plan.drops) {
          for (const table of ['book_contents', 'reader_image_refs']) {
            await transaction.execute('DELETE FROM ' + table + ' WHERE bookUrl=? AND chapterIndex=?', [bookUrl, index]);
          }
        }
        let moved = false;
        for (const item of plan.assignments) {
          if (item.from === item.to) continue;
          moved = true;
          // cacheRevision 跟着加一：容量清理按 (序号, 版本) 删行，不能删到挪进来的另一章。
          await transaction.execute('UPDATE book_contents SET chapterIndex=?,cacheRevision=cacheRevision+1 ' +
            'WHERE bookUrl=? AND chapterIndex=?', [-1 - item.to, bookUrl, item.from]);
          await transaction.execute('UPDATE reader_image_refs SET chapterIndex=? WHERE bookUrl=? AND chapterIndex=?',
            [-1 - item.to, bookUrl, item.from]);
        }
        if (moved) {
          for (const table of ['book_contents', 'reader_image_refs']) {
            await transaction.execute('UPDATE ' + table + ' SET chapterIndex=-1-chapterIndex WHERE bookUrl=? AND chapterIndex<0',
              [bookUrl]);
          }
        }
        for (const item of plan.assignments) {
          if (!item.relabel) continue;
          await transaction.execute('UPDATE book_contents SET chapterUrl=?,chapterName=? WHERE bookUrl=? AND chapterIndex=?',
            [item.url, item.title, bookUrl, item.to]);
        }
        await transaction.commit();
        console.info('[AppDatabase] realigned cached chapters:', bookUrl, 'moved',
          plan.assignments.filter(item => item.from !== item.to).length, 'dropped', plan.drops.length);
      } catch (e) {
        await transaction.rollback();
        throw e as Error;
      }
    });
  }

  /**
   * 目录换新后书签、划线跟着章节挪，章名换成新目录里的。两张表只记了章名，对位规则见 CachedChapterRealign.markRows。
   * 对不上的留在原处、不删：这是用户自己记下的东西。书签挪过去会撞上同页书签时也留在原处。返回是否改了库。
   */
  async realignChapterMarks(bookUrl: string, previous: BookChapter[], chapters: BookChapter[]): Promise<boolean> {
    if (!this.store || !bookUrl || chapters.length === 0) return false;
    const transaction = await this.store.createTransaction();
    let changed = false;
    try {
      const titles: Map<number, string> = new Map();
      const bookmarks: ChapterBookmarkSlot[] = [];
      const bookmarkNames: Map<number, string> = new Map();
      const bookmarkRows = await transaction.querySql(
        'SELECT id,chapterIndex,chapterName,pageIndex FROM bookmarks WHERE bookUrl=?', [bookUrl]);
      try {
        while (bookmarkRows.goToNextRow()) {
          const index = bookmarkRows.getLong(1);
          const name = bookmarkRows.getString(2) || '';
          bookmarks.push({ id: bookmarkRows.getLong(0), index: index, page: bookmarkRows.getLong(3) });
          bookmarkNames.set(bookmarkRows.getLong(0), name);
          if (!titles.has(index)) titles.set(index, name);
        }
      } finally {
        bookmarkRows.close();
      }
      const annotationNames: Map<number, string> = new Map();
      const annotationRows = await transaction.querySql(
        'SELECT DISTINCT chapterIndex,chapterName FROM book_annotations WHERE bookUrl=?', [bookUrl]);
      try {
        while (annotationRows.goToNextRow()) {
          const index = annotationRows.getLong(0);
          const name = annotationRows.getString(1) || '';
          if (!annotationNames.has(index)) annotationNames.set(index, name);
          if (!titles.has(index)) titles.set(index, name);
        }
      } finally {
        annotationRows.close();
      }
      const assignments: Map<number, CachedChapterAssignment> = new Map();
      if (titles.size > 0) {
        for (const item of CachedChapterRealign.plan(CachedChapterRealign.markRows(titles, previous), chapters).assignments) {
          assignments.set(item.from, item);
        }
      }

      // 划线没有唯一约束，按章挪；先换成负数临时序号，免得 A→B、B→C 连着挪时被挪两次。
      let annotationMoved = false;
      for (const item of assignments.values()) {
        if (!annotationNames.has(item.from)) continue;
        if (item.from !== item.to) {
          await transaction.execute('UPDATE book_annotations SET chapterIndex=?,chapterName=? WHERE bookUrl=? AND chapterIndex=?',
            [-1 - item.to, item.title, bookUrl, item.from]);
          annotationMoved = true;
          changed = true;
        } else if (item.title !== annotationNames.get(item.from)) {
          await transaction.execute('UPDATE book_annotations SET chapterName=? WHERE bookUrl=? AND chapterIndex=?',
            [item.title, bookUrl, item.from]);
          changed = true;
        }
      }
      if (annotationMoved) {
        await transaction.execute('UPDATE book_annotations SET chapterIndex=-1-chapterIndex WHERE bookUrl=? AND chapterIndex<0',
          [bookUrl]);
      }

      const indexMap: Map<number, number> = new Map();
      assignments.forEach((item: CachedChapterAssignment): void => {
        if (item.from !== item.to) indexMap.set(item.from, item.to);
      });
      const moves = CachedChapterRealign.bookmarkMoves(bookmarks, indexMap);
      for (const slot of bookmarks) {
        const item = assignments.get(slot.index);
        if (!item) continue;
        const next = moves.get(slot.id);
        if (next !== undefined) {
          await transaction.execute('UPDATE bookmarks SET chapterIndex=?,chapterName=? WHERE id=?', [-1 - next, item.title, slot.id]);
          changed = true;
        } else if (item.from === item.to && item.title !== bookmarkNames.get(slot.id)) {
          await transaction.execute('UPDATE bookmarks SET chapterName=? WHERE id=?', [item.title, slot.id]);
          changed = true;
        }
      }
      if (moves.size > 0) {
        await transaction.execute('UPDATE bookmarks SET chapterIndex=-1-chapterIndex WHERE bookUrl=? AND chapterIndex<0',
          [bookUrl]);
      }
      await transaction.commit();
    } catch (e) {
      await transaction.rollback();
      throw e as Error;
    }
    if (changed) {
      console.info('[AppDatabase] realigned bookmarks/annotations:', bookUrl);
      CloudSyncChangeTracker.markDataChanged();
    }
    return changed;
  }

  /**
   * pinned 为 true 表示用户手动缓存（缓存全文、指定章节），超过容量上限时不会被自动清理；
   * 阅读和预缓存顺带写入的为 false。已经是手动缓存的章节重新写入时保持手动缓存。
   */
  async saveCachedChapterContent(bookUrl: string, chapter: BookChapter, content: string,
    pinned: boolean = false): Promise<void> {
    if (!this.store || !bookUrl || !content) throw new Error('正文缓存不可写入');
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      if (!this.store) throw new Error('数据库未就绪');
      const transaction = await this.store.createTransaction();
      try {
        const now = Date.now();
        const chars = ChapterWordCounts.count(content);
        // Preserve pinning atomically; a concurrent reader must never downgrade an offline chapter.
        await transaction.execute('INSERT INTO book_contents ' +
          '(bookUrl,chapterIndex,chapterUrl,chapterName,content,cacheDate,pinned,contentBytes,accessDate,cacheRevision,' +
          'imagesIndexed,contentChars) ' +
          'VALUES (?,?,?,?,?,?,?,?,?,1,1,?) ON CONFLICT(bookUrl,chapterIndex) DO UPDATE SET ' +
          'chapterUrl=excluded.chapterUrl,chapterName=excluded.chapterName,content=excluded.content,' +
          'cacheDate=excluded.cacheDate,pinned=MAX(book_contents.pinned,excluded.pinned),contentBytes=excluded.contentBytes,' +
          'accessDate=excluded.accessDate,cacheRevision=book_contents.cacheRevision+1,imagesIndexed=1,' +
          'contentChars=excluded.contentChars',
          [bookUrl, chapter.index, chapter.url, chapter.title, content, now, pinned ? 1 : 0,
            AppDatabase.utf8ByteLength(content), now, chars]);
        await transaction.execute('DELETE FROM reader_image_refs WHERE bookUrl=? AND chapterIndex=?', [bookUrl, chapter.index]);
        for (const path of ReaderImageReferences.paths(content)) {
          await transaction.execute('INSERT OR IGNORE INTO reader_image_refs VALUES (?,?,?)', [bookUrl, chapter.index, path]);
        }
        await transaction.commit();
        chapter.cacheDate = now;
        ChapterWordCounts.remember(bookUrl, chapter.index, chars);
      } catch (e) { await transaction.rollback(); throw e; }
    });
  }

  /** 把已缓存的章节标为手动缓存；返回是否存在这一行。 */
  async pinCachedChapterContent(bookUrl: string, chapterIndex: number): Promise<boolean> {
    if (!this.store || !bookUrl) return false;
    const predicates = new relationalStore.RdbPredicates('book_contents');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.equalTo('chapterIndex', chapterIndex);
    const changed = await ReaderCacheCoordinator.run(async (): Promise<number> => {
      if (!this.store) return 0;
      return await this.store.update({ pinned: 1, accessDate: Date.now() } as relationalStore.ValuesBucket, predicates);
    });
    return changed > 0;
  }

  /** 已手动缓存且图片引用已建索引的章节，返回它引用的本地图片；否则返回 null。 */
  async pinnedChapterImagePaths(bookUrl: string, chapterIndex: number): Promise<string[] | null> {
    if (!this.store || !bookUrl) return null;
    const row = await this.store.querySql('SELECT pinned, imagesIndexed FROM book_contents WHERE bookUrl=? AND chapterIndex=?',
      [bookUrl, chapterIndex]);
    let indexed = false;
    try { indexed = row.goToFirstRow() && row.getLong(0) === 1 && row.getLong(1) === 1; } finally { row.close(); }
    if (!indexed) return null;
    const refs = await this.store.querySql('SELECT path FROM reader_image_refs WHERE bookUrl=? AND chapterIndex=?',
      [bookUrl, chapterIndex]);
    const paths: string[] = [];
    try { while (refs.goToNextRow()) paths.push(refs.getString(0)); } finally { refs.close(); }
    return paths;
  }

  /** 读到磁盘缓存时记下使用时间，自动清理按最久未用的先删。 */
  async touchCachedChapterContent(bookUrl: string, chapterIndex: number): Promise<void> {
    if (!this.store || !bookUrl) return;
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      await this.store?.executeSql('UPDATE book_contents SET accessDate = ? WHERE bookUrl = ? AND chapterIndex = ?',
        [Date.now(), bookUrl, chapterIndex]);
    });
  }

  /** 在线正文缓存的条件：本地导入书的正文只存在这张表里，任何清理都不能碰。 */
  private static readonly ONLINE_CONTENT_WHERE: string =
    "bookUrl NOT LIKE 'local://%' AND bookUrl NOT IN (SELECT bookUrl FROM books WHERE origin = 'local')";

  private contentIndexStore: relationalStore.RdbStore | null = null;
  private contentIndexTask: Promise<void> = Promise.resolve();

  /**
   * book_contents 的辅助索引。querySql 的结果集是懒执行的，查询在主线程 goToFirstRow/goToNextRow 时才真正跑。
   * 这张表每行带整章正文，pinned、cacheDate、contentBytes 等列排在 content 后面，从表里取它们要把正文的溢出页
   * 一并读出来；整表扫或按书扫时，页缓存一冷就是整段读盘，主线程卡满 6 秒被判 THREAD_BLOCK。
   * - 两个部分索引：补算检查只看待补的行，补完即为空；
   * - budget 覆盖索引：缓存统计、列出缓存、离线书只读索引；
   * - book 覆盖索引：按书取各章缓存时间与字数（每次读目录都要）、按章判断是否手动缓存，不碰正文。
   * 首次在大表上建索引要扫全表，不放进 init 的等待链：打开数据库后在 RDB 线程上后台建，用到的查询先等它建完。
   */
  ensureContentIndexes(): Promise<void> {
    const store = this.store;
    if (!store) return Promise.resolve();
    if (this.contentIndexStore !== store) {
      this.contentIndexStore = store;
      this.contentIndexTask = (async (): Promise<void> => {
        // contentBytes 打头，规划器才会按 contentBytes<? 只查这个部分索引，而不是整扫 budget 覆盖索引。
        await store.executeSql('CREATE INDEX IF NOT EXISTS idx_book_contents_unsized ' +
          'ON book_contents(contentBytes, bookUrl) WHERE contentBytes < 0');
        await store.executeSql('CREATE INDEX IF NOT EXISTS idx_book_contents_unindexed ' +
          'ON book_contents(bookUrl) WHERE imagesIndexed = 0');
        await store.executeSql('CREATE INDEX IF NOT EXISTS idx_book_contents_budget ' +
          'ON book_contents(pinned, bookUrl, contentBytes, accessDate, cacheDate, chapterIndex, cacheRevision)');
        // 读目录时连字数一起取，字数列也要在覆盖索引里；旧的 idx_book_contents_book 少这一列，换掉。
        await store.executeSql('CREATE INDEX IF NOT EXISTS idx_book_contents_book_chars ' +
          'ON book_contents(bookUrl, chapterIndex, pinned, cacheDate, contentChars)');
        await store.executeSql('DROP INDEX IF EXISTS idx_book_contents_book');
        await store.executeSql('CREATE INDEX IF NOT EXISTS idx_book_contents_uncounted ' +
          'ON book_contents(contentChars) WHERE contentChars < 0');
      })().catch((e: Error): void => {
        // 建不成就下次再试；查询照常进行，只是慢。
        if (this.contentIndexStore === store) this.contentIndexStore = null;
        console.warn('[AppDatabase] create book_contents index failed', e);
      });
    }
    return this.contentIndexTask;
  }

  /** 升级前写入的行没有字节数，分批补算；返回本批补了多少行，0 表示已补完。 */
  async backfillCachedContentBytes(batchSize: number = 400): Promise<number> {
    if (!this.store) return 0;
    const resultSet = await this.store.querySql(
      'SELECT COUNT(*) AS n FROM (SELECT rowid FROM book_contents WHERE contentBytes < 0 AND ' +
        `${AppDatabase.ONLINE_CONTENT_WHERE} LIMIT ?)`, [batchSize]);
    let pending = 0;
    try {
      if (resultSet.goToFirstRow()) pending = resultSet.getLong(this.columnIndex(resultSet, 'n'));
    } finally {
      resultSet.close();
    }
    if (pending === 0) return 0;
    await this.store.executeSql('UPDATE book_contents SET contentBytes = LENGTH(CAST(content AS BLOB)) ' +
      `WHERE rowid IN (SELECT rowid FROM book_contents WHERE contentBytes < 0 AND ${AppDatabase.ONLINE_CONTENT_WHERE} ` +
      'LIMIT ?)', [batchSize]);
    return pending;
  }

  /**
   * 字数算法的版本，记在 schema_meta。版本 1 没去掉带数字的段评标记（[[LEGADO_READER_ACTION_V3:…]]），
   * 带段评的章节字数被撑大好几倍；升到 2 时把这些行的字数清成 -1，交给 backfillChapterWordCounts 重算。
   * 只动正文里有这种标记的行，其余行字数本就对，不重写。
   */
  private static readonly WORD_COUNT_REVISION: number = 2;

  async resetOutdatedChapterWordCounts(): Promise<void> {
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      if (!this.store) return;
      let revision = 0;
      const rs = await this.store.querySql(`SELECT value FROM schema_meta WHERE key = 'word_count_revision'`);
      try {
        if (rs.goToFirstRow()) revision = rs.getLong(0);
      } finally { rs.close(); }
      if (revision >= AppDatabase.WORD_COUNT_REVISION) return;
      await this.store.executeSql('UPDATE book_contents SET contentChars = -1 ' +
        "WHERE contentChars >= 0 AND instr(content, '[[LEGADO_READER_ACTION_V') > 0");
      await this.store.executeSql(`DELETE FROM schema_meta WHERE key = 'word_count_revision'`);
      await this.store.executeSql(`INSERT INTO schema_meta (key, value) VALUES ('word_count_revision', ` +
        `${AppDatabase.WORD_COUNT_REVISION})`);
    });
  }

  /**
   * 升级前写入的正文没有字数，分批补算（本地导入书也算，目录同样显示）；返回本批补了多少行，0 表示已补完。
   * 正文要读出来数，每批少取几行；cacheRevision 对不上说明这期间重写过，新写入自己带了字数，不覆盖。
   */
  async backfillChapterWordCounts(batchSize: number = 40): Promise<number> {
    return await ReaderCacheCoordinator.run(async (): Promise<number> => {
      if (!this.store) return 0;
      const rs = await this.store.querySql('SELECT rowid AS rid, cacheRevision, content, bookUrl, chapterIndex ' +
        'FROM book_contents WHERE contentChars < 0 LIMIT ?', [batchSize]);
      const rows: number[][] = [];
      try {
        while (rs.goToNextRow()) {
          const chars = ChapterWordCounts.count(rs.getString(2));
          rows.push([rs.getLong(0), rs.getLong(1), chars]);
          // 目录已经读过这本书的，进程内记录一并改掉，不用等下次打开目录。
          ChapterWordCounts.remember(rs.getString(3), rs.getLong(4), chars);
        }
      } finally { rs.close(); }
      if (rows.length === 0) return 0;
      const transaction = await this.store.createTransaction();
      try {
        for (const row of rows) {
          await transaction.execute('UPDATE book_contents SET contentChars=? WHERE rowid=? AND cacheRevision=? AND contentChars<0',
            [row[2], row[0], row[1]]);
        }
        await transaction.commit();
      } catch (e) { await transaction.rollback(); throw e as Error; }
      return rows.length;
    });
  }

  /** 在线正文缓存的总字节数（不含本地导入书）。 */
  async getOnlineCachedContentBytes(pinned: boolean = false): Promise<number> {
    if (!this.store) return 0;
    const resultSet = await this.store.querySql(
      `SELECT SUM(MAX(contentBytes, 0)) AS total FROM book_contents WHERE ${AppDatabase.ONLINE_CONTENT_WHERE} AND pinned = ${pinned ? 1 : 0}`);
    try {
      // 求和要扫完整个覆盖索引，回前台的缓存整理会调它：在后台线程上取。
      const rows = await this.fetchRows(resultSet, 1);
      return rows.length ? AppDatabase.bucketNumber(rows[0], 'total') : 0;
    } finally {
      resultSet.close();
    }
  }

  /** 在线正文缓存逐行的大小与最近使用时间，最久未用的在前；onlyAuto 时只列阅读时顺带缓存的行。 */
  async listOnlineCachedContentEntries(onlyAuto: boolean): Promise<CachedContentEntry[]> {
    const entries: CachedContentEntry[] = [];
    if (!this.store) return entries;
    const resultSet = await this.store.querySql(
      'SELECT rowid AS rid, bookUrl, chapterIndex, cacheRevision, pinned, MAX(contentBytes, 0) AS bytes, MAX(accessDate, cacheDate) AS usedAt ' +
        `FROM book_contents WHERE ${AppDatabase.ONLINE_CONTENT_WHERE}${onlyAuto ? ' AND pinned = 0' : ''} ` +
        'ORDER BY usedAt ASC');
    try {
      for (const row of await this.fetchRows(resultSet)) {
        const entry = new CachedContentEntry();
        entry.rowId = AppDatabase.bucketNumber(row, 'rid');
        entry.chapterIndex = AppDatabase.bucketNumber(row, 'chapterIndex');
        entry.revision = AppDatabase.bucketNumber(row, 'cacheRevision');
        entry.pinned = AppDatabase.bucketNumber(row, 'pinned') === 1;
        entry.bookUrl = AppDatabase.bucketString(row, 'bookUrl');
        entry.bytes = AppDatabase.bucketNumber(row, 'bytes');
        entry.usedAt = AppDatabase.bucketNumber(row, 'usedAt');
        entries.push(entry);
      }
    } finally {
      resultSet.close();
    }
    return entries;
  }

  /** 按行号删除正文缓存，并清掉失去正文的分页缓存。 */
  async deleteCachedContentEntries(entries: CachedContentEntry[], includePinned: boolean = false,
    recentCutoff: number = Date.now() - 600000): Promise<CachedContentRemoval> {
    return await ReaderCacheCoordinator.run(async (): Promise<CachedContentRemoval> => {
      const result = new CachedContentRemoval();
      if (!this.store) return result;
      const transaction = await this.store.createTransaction();
      try {
        for (const entry of entries) {
          if (ReaderCacheCoordinator.protectedBooks().includes(entry.bookUrl)) continue;
          await transaction.execute('DELETE FROM book_contents WHERE bookUrl=? AND chapterIndex=? AND cacheRevision=? ' +
            'AND MAX(accessDate,cacheDate)=? AND MAX(accessDate,cacheDate)<=? AND ' + AppDatabase.ONLINE_CONTENT_WHERE +
            (includePinned ? ' AND pinned=1' : ' AND pinned=0'),
            [entry.bookUrl, entry.chapterIndex, entry.revision, entry.usedAt, recentCutoff]);
          const changed = await transaction.querySql('SELECT changes() AS n');
          let removed = false;
          try { removed = changed.goToFirstRow() && changed.getLong(0) > 0; } finally { changed.close(); }
          if (!removed) continue;
          result.removed++;
          result.releasedBytes += entry.bytes;
          await transaction.execute('DELETE FROM reader_image_refs WHERE bookUrl=? AND chapterIndex=?',
            [entry.bookUrl, entry.chapterIndex]);
          await transaction.execute('DELETE FROM reader_pagination_cache WHERE bookUrl=? AND chapterIndex=?',
            [entry.bookUrl, entry.chapterIndex]);
        }
        await transaction.commit();
      } catch (e) { await transaction.rollback(); throw e; }
      return result;
    });
  }

  /** Upgrade indexing is resumable. Do not sweep legacy images until this returns zero. */
  async backfillImageReferences(): Promise<number> {
    return await ReaderCacheCoordinator.run(async (): Promise<number> => {
      if (!this.store) throw new Error('数据库未就绪');
      const transaction = await this.store.createTransaction();
      let count = 0;
      try {
        const rs = await transaction.querySql('SELECT bookUrl,chapterIndex,content FROM book_contents WHERE imagesIndexed=0 LIMIT 100');
        const rows: CachedContentEntry[] = [];
        try {
          while (rs.goToNextRow()) {
            const row = new CachedContentEntry();
            row.bookUrl = rs.getString(0); row.chapterIndex = rs.getLong(1); row.content = rs.getString(2);
            rows.push(row);
          }
        } finally { rs.close(); }
        for (const row of rows) {
          await transaction.execute('DELETE FROM reader_image_refs WHERE bookUrl=? AND chapterIndex=?', [row.bookUrl, row.chapterIndex]);
          for (const path of ReaderImageReferences.paths(row.content)) {
            await transaction.execute('INSERT OR IGNORE INTO reader_image_refs VALUES (?,?,?)', [row.bookUrl, row.chapterIndex, path]);
          }
          await transaction.execute('UPDATE book_contents SET imagesIndexed=1 WHERE bookUrl=? AND chapterIndex=?', [row.bookUrl, row.chapterIndex]);
          count++;
        }
        await transaction.commit();
      } catch (e) { await transaction.rollback(); throw e; }
      return count;
    });
  }

  async imagePaths(offlineOnly: boolean = false, protectedBooks: string[] = []): Promise<string[]> {
    if (!this.store) throw new Error('数据库未就绪');
    const marks = protectedBooks.map((): string => '?').join(',');
    let sql = 'SELECT DISTINCT r.path AS path FROM reader_image_refs r JOIN book_contents c ' +
      'ON c.bookUrl=r.bookUrl AND c.chapterIndex=r.chapterIndex';
    if (offlineOnly) {
      // 写成行值 IN 子查询：按 JOIN 写时规划器走主键索引回表取 pinned，要读正文溢出页；
      // 子查询只扫 idx_book_contents_book_chars 覆盖索引，不碰正文。
      await this.ensureContentIndexes();
      sql = 'SELECT DISTINCT r.path AS path FROM reader_image_refs r WHERE (r.bookUrl, r.chapterIndex) IN ' +
        '(SELECT c.bookUrl, c.chapterIndex FROM book_contents c WHERE c.pinned=1 OR c.bookUrl LIKE \'local://%\' OR ' +
        'c.bookUrl IN (SELECT bookUrl FROM books WHERE origin=\'local\')' + (marks ? ` OR c.bookUrl IN (${marks})` : '') + ')';
    }
    const rs = await this.store.querySql(sql, offlineOnly ? protectedBooks : []);
    // 引用表连正文表要逐行回查，漫画看得多时几万行；回前台的缓存整理会调它，在后台线程上取。
    const paths: string[] = [];
    try {
      for (const row of await this.fetchRows(rs)) paths.push(AppDatabase.bucketString(row, 'path'));
    } finally { rs.close(); }
    return paths;
  }

  /** 是否还有图片引用指向 directory 下（按 path 索引取一行，不扫表）。 */
  async hasImageReferencesUnder(directory: string): Promise<boolean> {
    if (!this.store) throw new Error('数据库未就绪');
    // '/' 的下一个字符是 '0'：[dir/, dir0) 正好是 dir/ 开头的全部字符串。
    const rs = await this.store.querySql('SELECT 1 FROM reader_image_refs WHERE path >= ? AND path < ? LIMIT 1',
      [`${directory}/`, `${directory}0`]);
    try { return (await this.fetchRows(rs, 1)).length > 0; } finally { rs.close(); }
  }

  async listImageResources(): Promise<ReaderImageResource[]> {
    if (!this.store) throw new Error('数据库未就绪');
    const rs = await this.store.querySql('SELECT path,bytes,usedAt,state FROM reader_image_resources');
    const rows: ReaderImageResource[] = [];
    try {
      for (const bucket of await this.fetchRows(rs)) {
        const row = new ReaderImageResource(); row.path = AppDatabase.bucketString(bucket, 'path');
        row.bytes = AppDatabase.bucketNumber(bucket, 'bytes'); row.usedAt = AppDatabase.bucketNumber(bucket, 'usedAt');
        row.state = AppDatabase.bucketString(bucket, 'state'); rows.push(row);
      }
    } finally { rs.close(); }
    return rows;
  }

  async imageResource(path: string): Promise<ReaderImageResource | null> {
    if (!this.store) throw new Error('数据库未就绪');
    const rs = await this.store.querySql('SELECT path,sourceUrl,raw,imageIndex,bytes,usedAt,state FROM reader_image_resources WHERE path=?', [path]);
    try {
      if (!rs.goToFirstRow()) return null;
      const row = new ReaderImageResource();
      row.path = rs.getString(0); row.sourceUrl = rs.getString(1); row.raw = rs.getString(2);
      row.imageIndex = rs.getLong(3); row.bytes = rs.getLong(4); row.usedAt = rs.getLong(5); row.state = rs.getString(6);
      return row;
    } finally { rs.close(); }
  }

  /** Caller holds ReaderCacheCoordinator while committing/reconciling a file. */
  async saveImageResource(row: ReaderImageResource): Promise<void> {
    if (!this.store) throw new Error('数据库未就绪');
    await this.store.executeSql('INSERT INTO reader_image_resources VALUES (?,?,?,?,?,?,?) ON CONFLICT(path) DO UPDATE SET ' +
      'sourceUrl=CASE WHEN excluded.sourceUrl<>\'\' THEN excluded.sourceUrl ELSE sourceUrl END,' +
      'raw=CASE WHEN excluded.raw<>\'\' THEN excluded.raw ELSE raw END,imageIndex=excluded.imageIndex,' +
      'bytes=excluded.bytes,usedAt=MAX(usedAt,excluded.usedAt),state=excluded.state',
      [row.path, row.sourceUrl, row.raw, row.imageIndex, row.bytes, row.usedAt, row.state]);
  }

  async touchImageResource(path: string, usedAt: number): Promise<void> {
    await this.store?.executeSql('UPDATE reader_image_resources SET usedAt=MAX(usedAt,?) WHERE path=?', [usedAt, path]);
  }

  /** Called in the cache coordinator; retain recovery metadata after eviction. */
  async pruneImageRecords(before: number): Promise<void> {
    await this.store?.executeSql('DELETE FROM reader_image_refs WHERE NOT EXISTS (SELECT 1 FROM book_contents c ' +
      'WHERE c.bookUrl=reader_image_refs.bookUrl AND c.chapterIndex=reader_image_refs.chapterIndex)');
    await this.store?.executeSql('DELETE FROM reader_image_resources WHERE state=\'missing\' AND usedAt<? ' +
      'AND NOT EXISTS (SELECT 1 FROM reader_image_refs r WHERE r.path=reader_image_resources.path)', [before]);
  }

  async markImageMissing(path: string): Promise<void> {
    await this.store?.executeSql('UPDATE reader_image_resources SET state=\'missing\',bytes=0 WHERE path=?', [path]);
  }

  async markImageDeleting(path: string): Promise<void> {
    await this.store?.executeSql('UPDATE reader_image_resources SET state=\'deleting\' WHERE path=?', [path]);
  }

  /** File copy is already verified. Atomically switch all persisted references; keep the old file for live readers. */
  async replaceImageReference(previous: string, next: string): Promise<void> {
    if (!this.store) throw new Error('数据库未就绪');
    const transaction = await this.store.createTransaction();
    try {
      const rs = await transaction.querySql('SELECT c.bookUrl,c.chapterIndex,c.content FROM book_contents c JOIN reader_image_refs r ' +
        'ON c.bookUrl=r.bookUrl AND c.chapterIndex=r.chapterIndex WHERE r.path=?', [previous]);
      const rows: CachedContentEntry[] = [];
      try {
        while (rs.goToNextRow()) {
          const row = new CachedContentEntry();
          row.bookUrl=rs.getString(0); row.chapterIndex=rs.getLong(1); row.content=rs.getString(2); rows.push(row);
        }
      } finally { rs.close(); }
      for (const row of rows) {
        await transaction.execute('UPDATE book_contents SET content=?,cacheRevision=cacheRevision+1,contentBytes=? WHERE bookUrl=? AND chapterIndex=?',
          [ReaderImageReferences.replace(row.content, previous, next),
            AppDatabase.utf8ByteLength(ReaderImageReferences.replace(row.content, previous, next)), row.bookUrl, row.chapterIndex]);
        await transaction.execute('INSERT OR IGNORE INTO reader_image_refs VALUES (?,?,?)', [row.bookUrl, row.chapterIndex, next]);
      }
      await transaction.execute('DELETE FROM reader_image_refs WHERE path=?', [previous]);
      await transaction.commit();
    } catch (e) { await transaction.rollback(); throw e; }
  }

  private static utf8ByteLength(value: string): number {
    let bytes = 0;
    for (let i = 0; i < value.length; i++) {
      const code = value.charCodeAt(i);
      if (code < 0x80) {
        bytes += 1;
      } else if (code < 0x800) {
        bytes += 2;
      } else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < value.length) {
        // 代理对合起来是一个 4 字节字符。
        bytes += 4;
        i++;
      } else {
        bytes += 3;
      }
    }
    return bytes;
  }

  async deleteBookCachedContent(bookUrl: string): Promise<void> {
    await this.deleteContentScope(bookUrl);
  }

  async deleteCachedChapterContent(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.deleteContentScope(bookUrl, chapterIndex);
  }

  private async deleteContentScope(bookUrl: string, chapterIndex?: number): Promise<void> {
    await ReaderCacheCoordinator.run(async (): Promise<void> => {
      if (!this.store) return;
      const transaction = await this.store.createTransaction();
      const where = chapterIndex === undefined ? 'bookUrl=?' : 'bookUrl=? AND chapterIndex=?';
      const args: relationalStore.ValueType[] = chapterIndex === undefined ? [bookUrl] : [bookUrl, chapterIndex];
      try {
        for (const table of ['book_contents', 'reader_image_refs', 'reader_pagination_cache']) {
          await transaction.execute('DELETE FROM ' + table + ' WHERE ' + where, args);
        }
        await transaction.commit();
      } catch (e) { await transaction.rollback(); throw e; }
    });
  }

  async getReaderPaginationCache(bookUrl: string, chapterIndex: number,
    layoutKey: string): Promise<ReaderPaginationCacheRecord | null> {
    if (!this.store || !bookUrl || !layoutKey) return null;
    const predicates = new relationalStore.RdbPredicates('reader_pagination_cache');
    predicates.equalTo('bookUrl', bookUrl);
    predicates.equalTo('chapterIndex', chapterIndex);
    predicates.equalTo('layoutKey', layoutKey);
    const resultSet = await this.store.query(predicates, ['starts', 'ends']);
    try {
      if (!resultSet.goToFirstRow()) return null;
      const starts = JSON.parse(resultSet.getString(this.columnIndex(resultSet, 'starts'))) as number[];
      const ends = JSON.parse(resultSet.getString(this.columnIndex(resultSet, 'ends'))) as number[];
      if (!Array.isArray(starts) || !Array.isArray(ends) || starts.length === 0 || starts.length !== ends.length) {
        return null;
      }
      const record = new ReaderPaginationCacheRecord();
      record.starts = starts;
      record.ends = ends;
      return record;
    } catch (_) {
      return null;
    } finally {
      resultSet.close();
    }
  }

  async saveReaderPaginationCache(bookUrl: string, chapterIndex: number, layoutKey: string,
    starts: number[], ends: number[]): Promise<void> {
    if (!this.store || !bookUrl || !layoutKey || starts.length === 0 || starts.length !== ends.length) return;
    const queueKey = `${bookUrl}\n${chapterIndex}`;
    this.readerPaginationPendingWrites.set(queueKey,
      new ReaderPaginationCacheWrite(bookUrl, chapterIndex, layoutKey, starts, ends));
    let task = this.readerPaginationWriteTasks.get(queueKey);
    if (!task) {
      task = this.flushReaderPaginationCacheWrites(queueKey);
      this.readerPaginationWriteTasks.set(queueKey, task);
    }
    await task;
  }

  private async flushReaderPaginationCacheWrites(queueKey: string): Promise<void> {
    try {
      while (this.readerPaginationPendingWrites.has(queueKey)) {
        const write = this.readerPaginationPendingWrites.get(queueKey);
        this.readerPaginationPendingWrites.delete(queueKey);
        if (!write || !this.store) continue;
        await this.deleteReaderPaginationCache(write.bookUrl, write.chapterIndex);
        const bucket: relationalStore.ValuesBucket = {
          bookUrl: write.bookUrl,
          chapterIndex: write.chapterIndex,
          layoutKey: write.layoutKey,
          starts: JSON.stringify(write.starts),
          ends: JSON.stringify(write.ends),
          updateTime: Date.now()
        };
        await this.store.insert('reader_pagination_cache', bucket,
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    } finally {
      this.readerPaginationWriteTasks.delete(queueKey);
    }
  }

  async deleteReaderPaginationCache(bookUrl: string, chapterIndex: number = -1): Promise<void> {
    if (!this.store || !bookUrl) return;
    const predicates = new relationalStore.RdbPredicates('reader_pagination_cache');
    predicates.equalTo('bookUrl', bookUrl);
    if (chapterIndex >= 0) predicates.equalTo('chapterIndex', chapterIndex);
    await this.store.delete(predicates);
  }

  /** 写入一章的离线音频记录，返回被替换掉的旧文件路径（路径相同或没有旧记录时为空）。 */
  async saveAudioOfflineFile(file: AudioOfflineFile): Promise<string> {
    if (!this.store) throw new Error('数据库未就绪');
    const previous = await this.getAudioOfflineFile(file.bookUrl, file.chapterIndex);
    await this.store.executeSql('INSERT OR REPLACE INTO audio_offline_files ' +
      '(bookUrl,chapterIndex,chapterUrl,chapterTitle,path,bytes,createdAt,voice,auto) VALUES (?,?,?,?,?,?,?,?,?)',
      [file.bookUrl, file.chapterIndex, file.chapterUrl, file.chapterTitle, file.path, file.bytes, file.createdAt,
        file.voice, file.auto ? 1 : 0]);
    return previous && previous.path !== file.path ? previous.path : '';
  }

  async getAudioOfflineFile(bookUrl: string, chapterIndex: number): Promise<AudioOfflineFile | null> {
    const rows = await this.queryAudioOfflineFiles(' WHERE bookUrl=? AND chapterIndex=?', [bookUrl, chapterIndex]);
    return rows.length > 0 ? rows[0] : null;
  }

  /** bookUrl 为空时列出全部。 */
  /** 下载过离线音频（合计大小大于 0）的书，一条汇总查询；听书页“已下载”角标用，免得逐本列出文件。 */
  async getAudioOfflineBookUrlsWithBytes(): Promise<Set<string>> {
    const urls = new Set<string>();
    if (!this.store) return urls;
    const rs = await this.store.querySql(
      'SELECT bookUrl FROM audio_offline_files GROUP BY bookUrl HAVING SUM(MAX(bytes, 0)) > 0', []);
    try { while (rs.goToNextRow()) urls.add(rs.getString(0)); } finally { rs.close(); }
    return urls;
  }

  async listAudioOfflineFiles(bookUrl: string = ''): Promise<AudioOfflineFile[]> {
    return bookUrl ? await this.queryAudioOfflineFiles(' WHERE bookUrl=?', [bookUrl]) :
      await this.queryAudioOfflineFiles('', []);
  }

  private async queryAudioOfflineFiles(where: string, args: relationalStore.ValueType[]): Promise<AudioOfflineFile[]> {
    if (!this.store) return [];
    const rs = await this.store.querySql('SELECT bookUrl,chapterIndex,chapterUrl,chapterTitle,path,bytes,createdAt,voice,auto ' +
      'FROM audio_offline_files' + where, args);
    const rows: AudioOfflineFile[] = [];
    try {
      while (rs.goToNextRow()) {
        const file = new AudioOfflineFile();
        file.bookUrl = rs.getString(0); file.chapterIndex = rs.getLong(1); file.chapterUrl = rs.getString(2);
        file.chapterTitle = rs.getString(3); file.path = rs.getString(4); file.bytes = rs.getLong(5);
        file.createdAt = rs.getLong(6); file.voice = rs.getString(7); file.auto = rs.getLong(8) === 1;
        rows.push(file);
      }
    } finally { rs.close(); }
    return rows;
  }

  /** 手动下载覆盖了边听边下的同一章：改成手动，之后不再自动删。 */
  async markAudioOfflineManual(bookUrl: string, chapterIndex: number): Promise<void> {
    if (!this.store) return;
    await this.store.executeSql('UPDATE audio_offline_files SET auto=0 WHERE bookUrl=? AND chapterIndex=?',
      [bookUrl, chapterIndex]);
  }

  /**
   * 目录刷新后把离线记录改到新序号。moves 是 旧序号 → 新序号；新序号被别的记录占着时，
   * 占位的那条（已经对不上任何章节）删掉，返回它的文件路径由调用方删。
   */
  async moveAudioOfflineFiles(bookUrl: string, moves: Map<number, number>): Promise<string[]> {
    if (!this.store || moves.size === 0) return [];
    const rows = await this.listAudioOfflineFiles(bookUrl);
    const moving = new Set<number>(Array.from(moves.keys()));
    const targets = new Set<number>(Array.from(moves.values()));
    const dropped = rows.filter((row: AudioOfflineFile): boolean =>
      !moving.has(row.chapterIndex) && targets.has(row.chapterIndex));
    const transaction = await this.store.createTransaction();
    try {
      for (const row of dropped) {
        await transaction.execute('DELETE FROM audio_offline_files WHERE bookUrl=? AND chapterIndex=?',
          [bookUrl, row.chapterIndex]);
      }
      // 先挪到负数序号再挪回，互换位置的两条不会撞主键。
      for (const from of Array.from(moving)) {
        await transaction.execute('UPDATE audio_offline_files SET chapterIndex=? WHERE bookUrl=? AND chapterIndex=?',
          [-1 - from, bookUrl, from]);
      }
      for (const entry of Array.from(moves.entries())) {
        await transaction.execute('UPDATE audio_offline_files SET chapterIndex=? WHERE bookUrl=? AND chapterIndex=?',
          [entry[1], bookUrl, -1 - entry[0]]);
      }
      await transaction.commit();
    } catch (e) {
      await transaction.rollback();
      throw e as Error;
    }
    return dropped.map((row: AudioOfflineFile): string => row.path);
  }

  async getAudioOfflineUsage(): Promise<AudioOfflineUsage> {
    const usage = new AudioOfflineUsage();
    if (!this.store) return usage;
    const rs = await this.store.querySql('SELECT SUM(MAX(bytes,0)),COUNT(DISTINCT bookUrl),COUNT(*),' +
      'SUM(CASE WHEN auto=1 THEN MAX(bytes,0) ELSE 0 END) FROM audio_offline_files');
    try {
      if (rs.goToFirstRow()) {
        usage.bytes = rs.getLong(0); usage.books = rs.getLong(1); usage.chapters = rs.getLong(2);
        usage.autoBytes = rs.getLong(3);
      }
    } finally { rs.close(); }
    return usage;
  }

  /** 删除离线音频记录并返回对应文件路径，文件由调用方删。bookUrl 为空时删全部。 */
  async deleteAudioOfflineFiles(bookUrl: string = '', chapterIndex: number = -1): Promise<string[]> {
    if (!this.store) return [];
    const where = !bookUrl ? '' : (chapterIndex >= 0 ? ' WHERE bookUrl=? AND chapterIndex=?' : ' WHERE bookUrl=?');
    const args: relationalStore.ValueType[] = !bookUrl ? [] : (chapterIndex >= 0 ? [bookUrl, chapterIndex] : [bookUrl]);
    const rs = await this.store.querySql('SELECT path FROM audio_offline_files' + where, args);
    const paths: string[] = [];
    try { while (rs.goToNextRow()) paths.push(rs.getString(0)); } finally { rs.close(); }
    await this.store.executeSql('DELETE FROM audio_offline_files' + where, args);
    return paths;
  }

  /** 有离线内容的在线书：下载过音频，或有手动缓存的正文/漫画。书架封面的"离线"标识用它。 */
  async getOfflineBookUrls(): Promise<string[]> {
    if (!this.store) return [];
    await this.ensureContentIndexes();
    const rs = await this.store.querySql('SELECT DISTINCT bookUrl FROM audio_offline_files UNION ' +
      `SELECT DISTINCT bookUrl FROM book_contents WHERE pinned=1 AND ${AppDatabase.ONLINE_CONTENT_WHERE}`);
    const urls: string[] = [];
    try { while (rs.goToNextRow()) urls.push(rs.getString(0)); } finally { rs.close(); }
    return urls;
  }

  static unlinkFiles(paths: string[]): void {
    for (const path of paths) {
      try { if (path && fs.accessSync(path)) fs.unlinkSync(path); } catch (e) {
        console.warn('删除离线音频文件失败:', e);
      }
    }
  }

  async getBookChapterCacheDateMap(bookUrl: string): Promise<Map<number, number>> {
    const cacheDates: Map<number, number> = new Map();
    if (!this.store) return cacheDates;
    await this.ensureContentIndexes();
    const predicates = new relationalStore.RdbPredicates('book_contents');
    predicates.equalTo('bookUrl', bookUrl);
    // 字数顺带取回，记进 ChapterWordCounts 给目录显示；两列都在 idx_book_contents_book_chars 覆盖索引里，不读正文。
    const resultSet = await this.store.querySql('SELECT c.chapterIndex,c.cacheDate,c.contentChars FROM book_contents c ' +
      'WHERE c.bookUrl=? ' +
      'AND NOT EXISTS (SELECT 1 FROM reader_image_refs r JOIN reader_image_resources i ON i.path=r.path ' +
      'WHERE r.bookUrl=c.bookUrl AND r.chapterIndex=c.chapterIndex AND i.state=\'missing\')', [bookUrl]);
    const counts: Map<number, number> = new Map();
    try {
      const indexColumn = this.columnIndex(resultSet, 'chapterIndex');
      const dateColumn = this.columnIndex(resultSet, 'cacheDate');
      const charsColumn = this.columnIndex(resultSet, 'contentChars');
      while (resultSet.goToNextRow()) {
        const index = resultSet.getLong(indexColumn);
        cacheDates.set(index, resultSet.getLong(dateColumn));
        if (charsColumn >= 0) counts.set(index, resultSet.getLong(charsColumn));
      }
    } finally {
      resultSet.close();
    }
    ChapterWordCounts.replaceBook(bookUrl, counts);
    if (bookUrl.startsWith('local://')) await this.markLocalEpubChaptersAvailable(bookUrl, cacheDates);
    return cacheDates;
  }

  /**
   * 本地 EPUB/MOBI 的章节随时能从解压目录转换出正文，没有正文行（导入只分章，正文还在后台补，
   * 见 LocalBookContentFill）也算已缓存，目录的显示与正文补齐前后一致。
   */
  private async markLocalEpubChaptersAvailable(bookUrl: string, cacheDates: Map<number, number>): Promise<void> {
    if (!this.store) return;
    const resultSet = await this.store.querySql('SELECT chapterIndex FROM book_chapters WHERE bookUrl=? AND variable LIKE ?',
      [bookUrl, `%"${EpubChapterPlanner.VARIABLE_KEY}"%`]);
    try {
      while (resultSet.goToNextRow()) {
        const index = resultSet.getLong(0);
        if (!cacheDates.has(index)) cacheDates.set(index, AppDatabase.LOCAL_CHAPTER_AVAILABLE_DATE);
      }
    } finally {
      resultSet.close();
    }
  }

  async getBookCachedChapterIndices(bookUrl: string): Promise<number[]> {
    const indices: number[] = [];
    const cacheDates = await this.getBookChapterCacheDateMap(bookUrl);
    cacheDates.forEach((_cacheDate: number, index: number) => {
      indices.push(index);
    });
    return indices;
  }

  private resultSetToBookChapter(resultSet: relationalStore.ResultSet): BookChapter {
    const chapter = new BookChapter();
    const columns = this.columnIndexMap(resultSet);
    chapter.url = this.readStringColumn(resultSet, columns, 'url');
    chapter.title = this.readStringColumn(resultSet, columns, 'title');
    chapter.bookUrl = this.readStringColumn(resultSet, columns, 'bookUrl');
    chapter.index = this.readLongColumn(resultSet, columns, 'chapterIndex');
    chapter.isVip = this.readLongColumn(resultSet, columns, 'isVip') === 1;
    chapter.isPay = this.readLongColumn(resultSet, columns, 'isPay') === 1;
    chapter.resourceUrl = this.readStringColumn(resultSet, columns, 'resourceUrl');
    chapter.tag = this.readStringColumn(resultSet, columns, 'tag');
    chapter.start = this.readLongColumn(resultSet, columns, 'startOffset');
    chapter.end = this.readLongColumn(resultSet, columns, 'endOffset');
    chapter.variable = this.readStringColumn(resultSet, columns, 'variable');
    return chapter;
  }

  async getSearchKeywords(): Promise<SearchKeyword[]> {
    if (!this.store) return [];
    const predicates = new relationalStore.RdbPredicates('search_keywords');
    predicates.orderByDesc('lastUseTime');
    const resultSet = await this.store.query(predicates, []);
    const keywords: SearchKeyword[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const keyword = new SearchKeyword();
        keyword.keyword = resultSet.getString(this.columnIndex(resultSet, 'keyword'));
        keyword.usage = resultSet.getLong(this.columnIndex(resultSet, 'usage'));
        keyword.lastUseTime = resultSet.getLong(this.columnIndex(resultSet, 'lastUseTime'));
        keywords.push(keyword);
      }
    } finally {
      resultSet.close();
    }
    return keywords;
  }

  async saveSearchKeyword(keyword: string): Promise<void> {
    if (!this.store) return;

    const predicates = new relationalStore.RdbPredicates('search_keywords');
    predicates.equalTo('keyword', keyword);
    const resultSet = await this.store.query(predicates, []);
    let usage = 0;
    try {
      if (resultSet.goToFirstRow()) {
        usage = resultSet.getLong(this.columnIndex(resultSet, 'usage')) + 1;
      }
    } finally {
      resultSet.close();
    }
    if (usage > 0) {
      const bucket: relationalStore.ValuesBucket = {
        usage: usage,
        lastUseTime: Date.now()
      };
      await this.store.update(bucket, predicates);
    } else {
      const bucket: relationalStore.ValuesBucket = {
        keyword: keyword,
        usage: 1,
        lastUseTime: Date.now()
      };
      await this.store.insert('search_keywords', bucket);
    }
  }

  async clearSearchKeywords(): Promise<void> {
    if (!this.store) return;
    await this.store.executeSql('DELETE FROM search_keywords');
  }

  async restoreSearchKeyword(keyword: SearchKeyword): Promise<void> {
    if (!this.store || !keyword.keyword) return;
    const predicates = new relationalStore.RdbPredicates('search_keywords');
    predicates.equalTo('keyword', keyword.keyword);
    const resultSet = await this.store.query(predicates, []);
    const bucket: relationalStore.ValuesBucket = {
      keyword: keyword.keyword,
      usage: keyword.usage,
      lastUseTime: keyword.lastUseTime
    };
    const exists = resultSet.rowCount > 0;
    resultSet.close();
    if (exists) {
      await this.store.update(bucket, predicates);
    } else {
      await this.store.insert('search_keywords', bucket);
    }
  }

  async deleteSearchKeyword(keyword: string): Promise<void> {
    if (!this.store) return;
    const predicates = new relationalStore.RdbPredicates('search_keywords');
    predicates.equalTo('keyword', keyword);
    await this.store.delete(predicates);
  }

  /** Portable Android history stays local (ownerId=''); replay never resurrects deleted records. */
  async restoreAndroidReadStats(entry: ReadStatsEntry, name: string, author: string): Promise<void> {
    if (!this.store) throw new Error('阅读记录数据库未就绪');
    const task = this.readStatsWriteTask.catch(() => {}).then(async (): Promise<void> => {
      const book = await this.getBook(entry.bookUrl);
      if (!book) {
        const snapshot = new Book();
        snapshot.bookUrl = entry.bookUrl;
        snapshot.name = name;
        snapshot.author = author;
        await this.saveReadStatsBookSnapshot(snapshot);
      }
      await this.performReadStatsUpsert(entry);
      if (!this.store) return;
      // Newer backups may contain more time for an already imported calendar day.
      await this.store.executeSql(`UPDATE read_stats_records SET
        durationMs=MAX(durationMs,?), lastReadAt=MAX(lastReadAt,?), syncVersion=syncVersion+1
        WHERE recordId=? AND ownerId='' AND deletedAt=0 AND durationMs<?`,
        [entry.durationMs, entry.lastReadAt, entry.recordId, entry.durationMs]);
    });
    this.readStatsWriteTask = task;
    await task;
  }

  /** 本地备份用：全部未删除的阅读时长记录，带书名、作者、封面快照。 */
  async getReadStatsForBackup(): Promise<ReadStatsBackupRecord[]> {
    const records: ReadStatsBackupRecord[] = [];
    if (!this.store) return records;
    await this.readStatsWriteTask;
    const result = await this.store.querySql(`SELECT r.recordId, r.deviceId, r.deviceName, r.bookUrl, r.bookKey,
      r.dayKey, r.durationMs, r.startedAt, r.lastReadAt, r.timezoneOffset,
      COALESCE(NULLIF(b.name,''),m.name,'') AS name, COALESCE(NULLIF(b.author,''),m.author,'') AS author,
      COALESCE(NULLIF(b.customCoverUrl,''),NULLIF(b.coverUrl,''),m.coverUrl,'') AS coverUrl,
      COALESCE(b.isPrivate,m.isPrivate,0) AS isPrivate
      FROM read_stats_records r LEFT JOIN books b ON b.bookUrl=r.bookUrl
      LEFT JOIN read_stats_books m ON m.bookUrl=r.bookUrl
      WHERE r.deletedAt=0 AND r.durationMs>0 AND r.dayKey<>'' AND r.bookUrl<>''
      ORDER BY r.rowid`);
    try {
      while (result.goToNextRow()) {
        const record = new ReadStatsBackupRecord();
        record.recordId = this.getStringColumn(result, 'recordId');
        record.deviceId = this.getStringColumn(result, 'deviceId');
        record.deviceName = this.getStringColumn(result, 'deviceName');
        record.bookUrl = this.getStringColumn(result, 'bookUrl');
        record.bookKey = this.getStringColumn(result, 'bookKey');
        record.dayKey = this.getStringColumn(result, 'dayKey');
        record.durationMs = this.getLongColumn(result, 'durationMs');
        record.startedAt = this.getLongColumn(result, 'startedAt');
        record.lastReadAt = this.getLongColumn(result, 'lastReadAt');
        record.timezoneOffset = this.getLongColumn(result, 'timezoneOffset');
        record.name = this.getStringColumn(result, 'name');
        record.author = this.getStringColumn(result, 'author');
        record.coverUrl = this.getStringColumn(result, 'coverUrl');
        record.isPrivate = this.getLongColumn(result, 'isPrivate') === 1;
        records.push(record);
      }
    } finally { result.close(); }
    return records;
  }

  /**
   * 从本地备份恢复阅读时长记录，返回新写入的条数。
   * 导入的记录一律归本机（ownerId 为空）：不上传、不并进当前账号；以后登录原账号时云端同一 recordId
   * 的记录会被主键挡掉，不会重复计时。本机已删除的记录（墓碑同样占着 recordId）也不会被复活。
   * 书按作品标识对到本机书架上的那本；对不上就沿用备份里的地址，并补一份书名快照（不覆盖本机已有的）。
   */
  async restoreReadStatsFromBackup(records: ReadStatsBackupRecord[]): Promise<number> {
    if (!this.store) throw new Error('阅读记录数据库未就绪');
    const books = await this.getAllBooks();
    const localUrls = new Map<string, string>();
    books.forEach((book: Book): void => { localUrls.set(BookIdentity.cloudIdentityValue(book), book.bookUrl); });
    let inserted = 0;
    const task = this.readStatsWriteTask.catch(() => {}).then(async (): Promise<void> => {
      for (const record of records) {
        if (!this.store) return;
        if (!record || !record.recordId || !record.dayKey || !record.bookUrl || !(record.durationMs > 0)) continue;
        const bookKey = record.bookKey || record.bookUrl;
        const bookUrl = localUrls.get(bookKey) || record.bookUrl;
        if (bookUrl === record.bookUrl && !localUrls.has(bookKey)) {
          await this.store.executeSql(`INSERT OR IGNORE INTO read_stats_books
            (bookUrl, bookKey, name, author, coverUrl, isPrivate) VALUES (?, ?, ?, ?, ?, ?)`,
            [bookUrl, bookKey, (record.name || '').slice(0, 512), (record.author || '').slice(0, 512),
              (record.coverUrl || '').slice(0, 4096), record.isPrivate ? 1 : 0]);
        }
        const before = await this.store.querySql('SELECT 1 FROM read_stats_records WHERE recordId=?', [record.recordId]);
        let exists = false;
        try { exists = before.goToFirstRow(); } finally { before.close(); }
        if (exists) continue;
        await this.store.executeSql(`INSERT OR IGNORE INTO read_stats_records
          (recordId, ownerId, deviceId, deviceName, bookUrl, bookKey, dayKey, durationMs,
           startedAt, lastReadAt, timezoneOffset, syncedVersion) VALUES (?, '', ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)`,
          [record.recordId, record.deviceId || 'backup-import', (record.deviceName || '备份导入').slice(0, 128),
            bookUrl, bookKey, record.dayKey, Math.floor(record.durationMs), Math.floor(record.startedAt || 0),
            Math.floor(record.lastReadAt || 0), Math.floor(record.timezoneOffset || 0)]);
        inserted++;
      }
    });
    this.readStatsWriteTask = task;
    await task;
    return inserted;
  }

  async addReadStats(entries: ReadStatsEntry[]): Promise<void> {
    if (!this.store || entries.length === 0) return;
    entries.forEach((entry: ReadStatsEntry): void => {
      if (!entry.recordId) entry.recordId = util.generateRandomUUID();
    });
    const task = this.readStatsWriteTask.catch(() => {
    }).then(async (): Promise<void> => {
      for (const entry of entries) {
        if (!entry.dayKey || !entry.bookUrl || entry.durationMs <= 0) continue;
        await this.performReadStatsUpsert(entry);
      }
      // Statistics have their own durable outbox. Do not dirty the general sync
      // revision: otherwise every saved minute forces a full data exchange.
    });
    this.readStatsWriteTask = task;
    await task;
  }

  private async performReadStatsUpsert(entry: ReadStatsEntry): Promise<void> {
    if (!this.store) return;
    const book = await this.getBook(entry.bookUrl);
    if (book) await this.saveReadStatsBookSnapshot(book);
    await this.store.executeSql(`INSERT OR IGNORE INTO read_stats_records
      (recordId, ownerId, deviceId, deviceName, bookUrl, bookKey, dayKey, durationMs,
       startedAt, lastReadAt, timezoneOffset, cloudSuppressed, syncedVersion) VALUES (?, ?, ?, ?, ?,
       COALESCE((SELECT bookKey FROM read_stats_books WHERE bookUrl = ?), ?), ?, ?, ?, ?, ?,
       COALESCE((SELECT isPrivate FROM read_stats_books WHERE bookUrl=?),0),
       COALESCE((SELECT isPrivate FROM read_stats_books WHERE bookUrl=?),0))`,
      [entry.recordId, entry.ownerId, entry.deviceId || 'legacy-import', entry.deviceName || '历史导入',
        entry.bookUrl, entry.bookUrl, entry.bookUrl, entry.dayKey, entry.durationMs,
        entry.startedAt, entry.lastReadAt, entry.timezoneOffset, entry.bookUrl, entry.bookUrl]);
  }

  async getReadStatsByDayRange(startDayKey: string, endDayKey: string,
    deviceId: string = '', ownerId: string = ''): Promise<ReadStatsRow[]> {
    const rows: ReadStatsRow[] = [];
    if (!this.store || !startDayKey || !endDayKey || startDayKey > endDayKey) return rows;
    await this.readStatsWriteTask;
    // 游客历史继续在本机展示，但不改成当前账号所有，也不自动上传。
    const resultSet = await this.store.querySql(`SELECT r.dayKey, r.bookUrl, r.bookKey,
      r.deviceId, MAX(r.deviceName) AS deviceName, SUM(r.durationMs) AS durationMs, MAX(r.lastReadAt) AS lastReadAt,
      COALESCE(NULLIF(b.name, ''), m.name, '') AS name,
      COALESCE(b.author, m.author, '') AS author,
      COALESCE(NULLIF(b.customCoverUrl, ''), b.coverUrl, m.coverUrl, '') AS coverUrl,
      CASE WHEN b.bookUrl IS NOT NULL AND b.pendingAddToShelf = 0 THEN 1 ELSE 0 END AS onShelf
      FROM read_stats_records r
      LEFT JOIN books b ON b.bookUrl = r.bookUrl
      LEFT JOIN read_stats_books m ON m.bookUrl = r.bookUrl
      WHERE r.deletedAt = 0 AND r.dayKey BETWEEN ? AND ?
      AND (r.ownerId = '' OR r.ownerId = ?) AND (? = '' OR r.deviceId = ?)
      AND COALESCE(b.isPrivate, m.isPrivate, 0) = 0
      GROUP BY r.dayKey, r.bookUrl, r.bookKey, r.deviceId`,
      [startDayKey, endDayKey, ownerId, deviceId, deviceId]);
    try {
      while (resultSet.goToNextRow()) {
        const row = new ReadStatsRow();
        row.dayKey = resultSet.getString(this.columnIndex(resultSet, 'dayKey'));
        row.bookUrl = resultSet.getString(this.columnIndex(resultSet, 'bookUrl'));
        row.durationMs = resultSet.getLong(this.columnIndex(resultSet, 'durationMs'));
        row.bookKey = this.getStringColumn(resultSet, 'bookKey');
        row.deviceId = this.getStringColumn(resultSet, 'deviceId');
        row.deviceName = this.getStringColumn(resultSet, 'deviceName');
        row.name = this.getStringColumn(resultSet, 'name');
        row.author = this.getStringColumn(resultSet, 'author');
        row.coverUrl = this.getStringColumn(resultSet, 'coverUrl');
        row.onShelf = this.getLongColumn(resultSet, 'onShelf') === 1;
        row.lastReadAt = this.getLongColumn(resultSet, 'lastReadAt');
        rows.push(row);
      }
    } finally {
      resultSet.close();
    }
    return rows;
  }

  /**
   * 阅读记录里出现过的每个（书的地址, 记录键），带书架或统计里登记的书名作者，交给 ReadWorkLinks 认作品。
   * 不排除隐私书：调用方是这本书自己的详情页和票。
   */
  async getReadStatsEditions(ownerId: string): Promise<ReadStatsRow[]> {
    const rows: ReadStatsRow[] = [];
    if (!this.store) return rows;
    await this.readStatsWriteTask;
    const resultSet = await this.store.querySql(`SELECT r.bookUrl, r.bookKey,
      COALESCE(NULLIF(b.name, ''), m.name, '') AS name, COALESCE(b.author, m.author, '') AS author,
      CASE WHEN b.bookUrl IS NOT NULL AND b.pendingAddToShelf = 0 THEN 1 ELSE 0 END AS onShelf
      FROM (SELECT DISTINCT bookUrl, bookKey FROM read_stats_records
        WHERE deletedAt = 0 AND (ownerId = '' OR ownerId = ?)) r
      LEFT JOIN books b ON b.bookUrl = r.bookUrl
      LEFT JOIN read_stats_books m ON m.bookUrl = r.bookUrl`, [ownerId]);
    try {
      while (resultSet.goToNextRow()) {
        const row = new ReadStatsRow();
        row.bookUrl = resultSet.getString(0) || '';
        row.bookKey = resultSet.getString(1) || '';
        row.name = resultSet.getString(2) || '';
        row.author = resultSet.getString(3) || '';
        row.onShelf = resultSet.getLong(4) === 1;
        rows.push(row);
      }
    } finally {
      resultSet.close();
    }
    return rows;
  }

  /** 这些地址的阅读记录，所有设备合计；地址由 ReadWorkLinks.urlsOf 给出（同一部作品的各个书源）。 */
  /** 一本书某一天读了多少毫秒（所有设备合计，当前账号加本机游客记录）；章末卡片用。 */
  async getBookReadMsOnDay(bookUrl: string, dayKey: string, ownerId: string): Promise<number> {
    if (!this.store || !bookUrl || !dayKey) return 0;
    await this.readStatsWriteTask;
    const resultSet = await this.store.querySql(`SELECT SUM(durationMs) FROM read_stats_records
      WHERE deletedAt = 0 AND bookUrl = ? AND dayKey = ? AND (ownerId = '' OR ownerId = ?)`, [bookUrl, dayKey, ownerId]);
    try {
      return resultSet.goToFirstRow() ? resultSet.getLong(0) : 0;
    } finally {
      resultSet.close();
    }
  }

  async getBookReadStatsRecords(bookUrls: string[], ownerId: string): Promise<BookReadStatsRecord[]> {
    const records: BookReadStatsRecord[] = [];
    const urls = bookUrls.filter((url: string): boolean => !!url);
    if (!this.store || urls.length === 0) return records;
    await this.readStatsWriteTask;
    const marks = urls.map((): string => '?').join(', ');
    const args: relationalStore.ValueType[] = [ownerId];
    urls.forEach((url: string): void => {
      args.push(url);
    });
    const resultSet = await this.store.querySql(`SELECT r.dayKey, r.durationMs, r.startedAt
      FROM read_stats_records r
      WHERE r.deletedAt = 0 AND (r.ownerId = '' OR r.ownerId = ?) AND r.bookUrl IN (${marks})`, args);
    try {
      while (resultSet.goToNextRow()) {
        const record = new BookReadStatsRecord();
        record.dayKey = resultSet.getString(0);
        record.durationMs = resultSet.getLong(1);
        record.startedAt = resultSet.getLong(2);
        records.push(record);
      }
    } finally {
      resultSet.close();
    }
    return records;
  }

  /**
   * 票夹用：所有阅读记录按（书的地址, 日子）合计，带上书架或统计里登记的书名作者，
   * 由 ReadingTicketRules.build 按作品归并到各条标记。所有设备合计，不排除隐私书（与详情页统计一致）。
   */
  async getTicketStatsRows(ownerId: string): Promise<TicketStatsRow[]> {
    const rows: TicketStatsRow[] = [];
    if (!this.store) return rows;
    await this.readStatsWriteTask;
    const resultSet = await this.store.querySql(`SELECT r.bookUrl, r.dayKey, SUM(r.durationMs) AS durationMs,
      COALESCE(NULLIF(b.name, ''), m.name, '') AS name, COALESCE(NULLIF(b.author, ''), m.author, '') AS author
      FROM read_stats_records r
      LEFT JOIN books b ON b.bookUrl = r.bookUrl
      LEFT JOIN read_stats_books m ON m.bookUrl = r.bookUrl
      WHERE r.deletedAt = 0 AND (r.ownerId = '' OR r.ownerId = ?)
      GROUP BY r.bookUrl, r.dayKey`, [ownerId]);
    try {
      while (resultSet.goToNextRow()) {
        const row = new TicketStatsRow();
        row.bookUrl = resultSet.getString(0);
        row.dayKey = resultSet.getString(1);
        row.durationMs = resultSet.getLong(2);
        row.name = resultSet.getString(3) || '';
        row.author = resultSet.getString(4) || '';
        rows.push(row);
      }
    } finally {
      resultSet.close();
    }
    return rows;
  }

  /** 这本书的划线数量：[全部, 写了想法的, 收进摘录的]。 */
  async getBookAnnotationCounts(bookUrl: string): Promise<number[]> {
    if (!this.store || !bookUrl) return [0, 0, 0];
    const resultSet = await this.store.querySql(`SELECT COUNT(*),
      COALESCE(SUM(CASE WHEN note <> '' THEN 1 ELSE 0 END), 0),
      COALESCE(SUM(CASE WHEN excerpt = 1 THEN 1 ELSE 0 END), 0)
      FROM book_annotations WHERE bookUrl = ?`, [bookUrl]);
    try {
      return resultSet.goToFirstRow() ? [resultSet.getLong(0), resultSet.getLong(1), resultSet.getLong(2)] : [0, 0, 0];
    } finally {
      resultSet.close();
    }
  }

  async getReadStatsDevices(ownerId: string): Promise<ReadStatsDeviceOption[]> {
    if (!this.store) return [];
    await this.readStatsWriteTask;
    const result = await this.store.querySql(`SELECT r.deviceId, MAX(r.deviceName) AS deviceName
      FROM read_stats_records r LEFT JOIN books b ON b.bookUrl = r.bookUrl
      LEFT JOIN read_stats_books m ON m.bookUrl = r.bookUrl
      WHERE r.deletedAt = 0 AND (r.ownerId = '' OR r.ownerId = ?)
      AND COALESCE(b.isPrivate, m.isPrivate, 0) = 0 GROUP BY r.deviceId ORDER BY r.deviceId`, [ownerId]);
    const devices: ReadStatsDeviceOption[] = [];
    try {
      while (result.goToNextRow()) {
        const device = new ReadStatsDeviceOption();
        device.deviceId = this.getStringColumn(result, 'deviceId');
        device.deviceName = this.getStringColumn(result, 'deviceName');
        devices.push(device);
      }
    } finally { result.close(); }
    return devices;
  }

  /** 统计页删除按逻辑书籍与当前设备范围操作，保留墓碑同步删除。 */
  async deleteReadStatsSelection(bookKey: string, startKey: string, endKey: string,
    deviceId: string, ownerId: string): Promise<void> {
    if (!this.store || !bookKey || startKey > endKey) return;
    await this.readStatsWriteTask;
    await this.store.executeSql(`UPDATE read_stats_records SET deletedAt = ?, syncVersion = syncVersion + 1
      WHERE bookKey = ? AND dayKey BETWEEN ? AND ? AND deletedAt = 0
      AND (ownerId = '' OR ownerId = ?) AND (? = '' OR deviceId = ?)
      AND COALESCE((SELECT isPrivate FROM books b WHERE b.bookUrl = read_stats_records.bookUrl),
        (SELECT isPrivate FROM read_stats_books m WHERE m.bookUrl = read_stats_records.bookUrl), 0) = 0`,
      [Date.now(), bookKey, startKey, endKey, ownerId, deviceId, deviceId]);
    CloudSyncChangeTracker.markDataChanged();
  }

  /** 删除某本书在 [startDayKey, endDayKey] 内的阅读时长记录。 */
  async deleteReadStatsForBook(bookUrl: string, startDayKey: string, endDayKey: string): Promise<void> {
    if (!this.store || !bookUrl || !startDayKey || !endDayKey || startDayKey > endDayKey) return;
    // 等排队中的时长写入落库后再删，避免刚删掉又被旧的写入任务补回来。
    await this.readStatsWriteTask.catch(() => {
    });
    await this.store.executeSql(`UPDATE read_stats_records SET deletedAt=?, syncVersion=syncVersion+1
      WHERE bookUrl=? AND dayKey BETWEEN ? AND ? AND deletedAt=0`,
      [Date.now(), bookUrl, startDayKey, endDayKey]);
    CloudSyncChangeTracker.markDataChanged();
  }

  async getReadStatsSyncCursor(ownerId: string): Promise<number> {
    if (!this.store) throw new Error('统计数据库尚未就绪');
    const result = await this.store.querySql('SELECT cursor FROM read_stats_sync_cursor WHERE ownerId=?', [ownerId]);
    try { return result.goToFirstRow() ? result.getLong(0) : 0; } finally { result.close(); }
  }

  async setReadStatsSyncCursor(ownerId: string, cursor: number): Promise<void> {
    if (!this.store) throw new Error('统计数据库尚未就绪');
    await this.store.executeSql('INSERT OR REPLACE INTO read_stats_sync_cursor(ownerId,cursor) VALUES(?,?)', [ownerId, cursor]);
  }

  async getReadStatsUploadBoundary(): Promise<number> {
    if (!this.store) throw new Error('统计数据库尚未就绪');
    await this.readStatsWriteTask;
    const result = await this.store.querySql('SELECT COALESCE(MAX(rowid),0) FROM read_stats_records');
    try { return result.goToFirstRow() ? result.getLong(0) : 0; } finally { result.close(); }
  }

  /** 这台设备在账号下换了同步设备号：从没上传过的阅读时长改记到新号下，传过的留在原来的号下。 */
  async moveUnsyncedReadStats(ownerId: string, fromDeviceId: string, toDeviceId: string): Promise<void> {
    if (!this.store) throw new Error('统计数据库尚未就绪');
    if (!ownerId || !fromDeviceId || !toDeviceId || fromDeviceId === toDeviceId) return;
    await this.readStatsWriteTask;
    await this.store.executeSql(
      'UPDATE read_stats_records SET deviceId=? WHERE ownerId=? AND deviceId=? AND syncedVersion=0 AND cloudSequence=0',
      [toDeviceId, ownerId, fromDeviceId]);
  }

  async updateReadStatsDeviceNames(ownerId: string, devices: ReadStatsDeviceOption[]): Promise<void> {
    if (!this.store) throw new Error('统计数据库尚未就绪');
    for (const device of devices) {
      if (device.deviceName) await this.store.executeSql(
        'UPDATE read_stats_records SET deviceName=? WHERE ownerId=? AND deviceId=? AND deviceName<>?',
        [device.deviceName, ownerId, device.deviceId, device.deviceName]);
    }
  }

  /** Bounded durable outbox. Never infer deletions from an absent local book or downloaded row. */
  async getPendingReadStats(ownerId: string, deviceId: string, boundary: number): Promise<ReadStatsPendingUpload[]> {
    if (!this.store || !ownerId) return [];
    await this.readStatsWriteTask;
    const result = await this.store.querySql(`SELECT r.*,
      COALESCE(NULLIF(b.name,''),m.name,'') AS name, COALESCE(b.author,m.author,'') AS author,
      COALESCE(NULLIF(b.customCoverUrl,''),b.coverUrl,m.coverUrl,'') AS coverUrl,
      COALESCE(b.isPrivate,m.isPrivate,0) AS isPrivate
      FROM read_stats_records r LEFT JOIN books b ON b.bookUrl=r.bookUrl
      LEFT JOIN read_stats_books m ON m.bookUrl=r.bookUrl
      WHERE r.ownerId=? AND r.rowid<=? AND r.syncVersion>r.syncedVersion
      AND (r.deletedAt>0 OR r.cloudSuppressed=1 OR
        (r.deviceId=? AND COALESCE(b.isPrivate,m.isPrivate,0)=0
        AND r.startedAt>0 AND r.bookKey NOT LIKE 'local' || char(10) || '%'
        AND r.bookKey NOT LIKE 'local:%' AND r.bookKey NOT LIKE 'file:%' AND r.bookKey NOT LIKE '/%'))
      ORDER BY r.rowid LIMIT 100`, [ownerId, boundary, deviceId]);
    const uploads: ReadStatsPendingUpload[] = [];
    try {
      while (result.goToNextRow()) {
        const upload = new ReadStatsPendingUpload();
        upload.version = this.getLongColumn(result, 'syncVersion');
        upload.operation.recordId = this.getStringColumn(result, 'recordId');
        upload.operation.deleted = this.getLongColumn(result, 'deletedAt') > 0 ||
          this.getLongColumn(result, 'cloudSuppressed') === 1;
        if (!upload.operation.deleted) {
          const payload = new ReadStatsSyncPayload();
          payload.deviceId = this.getStringColumn(result, 'deviceId');
          payload.deviceName = this.getStringColumn(result, 'deviceName').slice(0, 128);
          payload.bookKey = this.getStringColumn(result, 'bookKey');
          payload.name = this.getStringColumn(result, 'name').slice(0, 512);
          payload.author = this.getStringColumn(result, 'author').slice(0, 512);
          const cover = this.getStringColumn(result, 'coverUrl');
          payload.coverUrl = /^https?:\/\//i.test(cover) && cover.length <= 2048 ? cover : '';
          payload.dayKey = this.getStringColumn(result, 'dayKey');
          payload.durationMs = this.getLongColumn(result, 'durationMs');
          payload.startedAt = this.getLongColumn(result, 'startedAt');
          payload.lastReadAt = this.getLongColumn(result, 'lastReadAt');
          payload.timezoneOffset = this.getLongColumn(result, 'timezoneOffset');
          upload.operation.payload = payload;
        }
        uploads.push(upload);
      }
    } finally { result.close(); }
    return uploads;
  }

  async acknowledgeReadStats(ownerId: string, uploads: ReadStatsPendingUpload[], acks: ReadStatsSyncAck[]): Promise<void> {
    if (!this.store) throw new Error('统计数据库尚未就绪');
    for (const upload of uploads) {
      const ack = acks.find((item: ReadStatsSyncAck): boolean => item.recordId === upload.operation.recordId);
      if (!ack) throw new Error('统计同步回执不完整');
      // A deletion/privacy change made while the request was in flight stays dirty.
      await this.store.executeSql(`UPDATE read_stats_records SET syncedVersion=MAX(syncedVersion,?),
        deletedAt=CASE WHEN ?=1 AND cloudSuppressed=0 THEN MAX(deletedAt,1) ELSE deletedAt END
        WHERE ownerId=? AND recordId=?`, [upload.version, ack.deleted ? 1 : 0, ownerId, ack.recordId]);
    }
  }

  async applyReadStatsChanges(ownerId: string, changes: ReadStatsSyncChange[]): Promise<void> {
    if (!this.store || !ownerId) throw new Error('统计账号不可用');
    const books = await this.getAllBooks();
    const localUrls = new Map<string, string>();
    books.forEach((book: Book): void => { localUrls.set(BookIdentity.cloudIdentityValue(book), book.bookUrl); });
    for (const change of changes) {
      if (change.deleted) {
        // Persist unknown tombstones too: restored old backups cannot resurrect these identities.
        await this.store.executeSql(`INSERT OR IGNORE INTO read_stats_records
          (recordId,ownerId,deviceId,bookUrl,bookKey,dayKey,durationMs,deletedAt,syncedVersion,cloudSequence)
          VALUES(?,?,'','','','',0,1,1,?)`, [change.recordId, ownerId, change.sequenceId]);
        await this.store.executeSql(`UPDATE read_stats_records SET
          deletedAt=CASE WHEN cloudSuppressed=0 THEN MAX(deletedAt,1) ELSE deletedAt END,
          cloudSequence=MAX(cloudSequence,?) WHERE ownerId=? AND recordId=?`,
          [change.sequenceId, ownerId, change.recordId]);
        continue;
      }
      const payload = change.payload;
      if (!payload) throw new Error('统计同步内容缺失');
      // Remote snapshots live in an account-specific namespace, never overwrite local/private metadata.
      const snapshotUrl = `stats-cloud:${ownerId}:${payload.bookKey}`;
      const localBook = books.find((book: Book): boolean => BookIdentity.cloudIdentityValue(book) === payload.bookKey);
      await this.store.executeSql(`INSERT OR REPLACE INTO read_stats_books
        (bookUrl,bookKey,name,author,coverUrl,isPrivate) VALUES(?,?,?,?,?,
          CASE WHEN ?<0 THEN COALESCE((SELECT isPrivate FROM read_stats_books WHERE bookUrl=?),0) ELSE ? END)`,
        [snapshotUrl, payload.bookKey, payload.name, payload.author, payload.coverUrl,
          localBook ? (localBook.isPrivate ? 1 : 0) : -1, snapshotUrl, localBook?.isPrivate ? 1 : 0]);
      const localUrl = localUrls.get(payload.bookKey) || snapshotUrl;
      await this.store.executeSql(`INSERT OR IGNORE INTO read_stats_records
        (recordId,ownerId,deviceId,deviceName,bookUrl,bookKey,dayKey,durationMs,startedAt,lastReadAt,
          timezoneOffset,syncedVersion,cloudSequence)
        VALUES(?,?,?,?,?,?,?,?,?,?,?,1,?)`, [change.recordId, ownerId, payload.deviceId, payload.deviceName,
        localUrl, payload.bookKey, payload.dayKey, payload.durationMs, payload.startedAt, payload.lastReadAt,
        payload.timezoneOffset, change.sequenceId]);
      // Content and pending tombstones are immutable; only the source display name may refresh.
      await this.store.executeSql(`UPDATE read_stats_records SET deviceName=?, cloudSequence=?
        WHERE ownerId=? AND recordId=? AND cloudSequence<=?`,
        [payload.deviceName, change.sequenceId, ownerId, change.recordId, change.sequenceId]);
    }
  }

}

export const appDb = AppDatabase.getInstance();
