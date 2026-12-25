import { ShelfCustomOrnamentStore } from './ShelfCustomOrnamentStore';
import fs from '@ohos.file.fs';
import { fileUri } from '../platform/FileUri';
import zlib from '@ohos.zlib';
import util from '@ohos.util';
import preferences from '@ohos.data.preferences';
import { Context } from '@kit.AbilityKit';
import { ReadStatsFold } from '../core/stats/ReadStatsFold';
import { ReadWorkIdentity } from '../core/stats/ReadStatsSummary';
import { statfs } from '@kit.CoreFileKit';
import { AppDatabase, ReadStatsBackupRecord } from '../model/data/AppDatabase';
import { Book, BookGroup, Bookmark, BookSource, BookListRule, SearchRule, ExploreRule, BookInfoRule, TocRule, ContentRule, HttpTTS, ReadConfig, SearchKeyword } from '@legado/sourceengine';
import { ReaderReplaceBookState } from '../core/reader/ReaderReplaceBookState';
import { LocalBookService } from '../core/book/LocalBookService';
import { BackupCrypto } from './BackupCrypto';
import { BookSourceGroupStore } from './BookSourceGroupStore';
import { ReaderReplaceRule, ReaderReplaceRuleStore } from './ReaderReplaceRuleStore';
import { TtsSettingsStore } from './TtsSettingsStore';
import { BookshelfStateStore } from './BookshelfStateStore';
import { ReaderFontHelper } from './ReaderFontHelper';
import { StrayPreferences } from './StrayPreferences';
import { TicketKeepsake } from '../core/ticket/TicketKeepsake';
import { AndroidReadRecordImport } from '../core/stats/AndroidReadRecordImport';
import { AndroidBackupJsonReader } from './AndroidBackupJsonReader';
import { MimoVoiceLibrary, MimoVoicePolicy } from '../core/mimo/MimoVoicePolicy';
import { MimoStore } from './mimo/MimoStore';
import { CastLibrary, CastVoicePolicy } from '../core/mimo/CastVoicePolicy';
import { CastVoiceStore } from './mimo/CastVoiceStore';
import { BookAnnotation } from '../model/reader/BookAnnotation';
import { BookMark, BookMarkRules } from '../model/book/BookMark';

export class AppDataBackupSelection {
  sources: boolean = true;
  bookshelf: boolean = true;
  progress: boolean = true;
  bookmarks: boolean = true;
  localBooks: boolean = true;
  settings: boolean = true;
  searchHistory: boolean = false;
}

export class BookProgressBackup {
  bookUrl: string = '';
  durChapterTitle: string = '';
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  durChapterTime: number = 0;
  variable: string = '';
}

export class AppDataBackupManifest {
  format: string = 'legado-harmony-backup';
  version: number = 2;
  createdAt: number = 0;
  sensitiveDataExcluded: boolean = true;
  sourceFilesDir: string = '';
  categories: string[] = [];
  sources: BookSource[] = [];
  /** 书源地址到加入时间；书源对象本身不带这个字段。 */
  sourceAddedTimes: Record<string, number> = {};
  books: Book[] = [];
  bookGroups: BookGroup[] = [];
  progress: BookProgressBackup[] = [];
  /** 阅读时长记录，随“阅读进度”一项备份；旧备份没有这个字段。 */
  readStats: ReadStatsBackupRecord[] = [];
  bookmarks: Bookmark[] = [];
  /** 正文划线与笔记，随“书签”一项备份；旧备份没有这个字段。 */
  annotations: BookAnnotation[] = [];
  /** 书籍标记（评分、分类、短评），随“书签”一项备份；旧备份没有这个字段。 */
  bookMarks: BookMark[] = [];
  localBooks: Book[] = [];
  localFiles: Record<string, string> = {};
  skippedLocalBooks: string[] = [];
  preferenceStores: Record<string, string> = {};
  sourceGroupPreferences: string = '';
  searchKeywords: SearchKeyword[] = [];
  bookshelfSortMode: string = 'recentRead';
}

export class AppDataBackupExportResult {
  archivePath: string = '';
  manifest: AppDataBackupManifest = new AppDataBackupManifest();

  summary(): string {
    const manifest = this.manifest;
    const parts: string[] = [];
    if (manifest.categories.includes('sources')) parts.push(`书源 ${manifest.sources.length}`);
    if (manifest.categories.includes('bookshelf')) parts.push(`网络书籍 ${manifest.books.length}`);
    if (manifest.categories.includes('progress')) parts.push(`进度 ${manifest.progress.length}`);
    if (manifest.categories.includes('progress') && (manifest.readStats || []).length > 0) {
      parts.push(`阅读记录 ${manifest.readStats.length}`);
    }
    if (manifest.categories.includes('bookmarks')) parts.push(`书签 ${manifest.bookmarks.length}`);
    if (manifest.categories.includes('bookmarks') && manifest.annotations.length > 0) {
      parts.push(`划线 ${manifest.annotations.length}`);
    }
    if (manifest.categories.includes('bookmarks') && manifest.bookMarks.length > 0) {
      parts.push(`书籍标记 ${manifest.bookMarks.length}`);
    }
    if (manifest.categories.includes('localBooks')) parts.push(`本地图书 ${manifest.localBooks.length}`);
    if (manifest.bookGroups.length > 0) parts.push(`书架分组 ${manifest.bookGroups.length}`);
    if (manifest.categories.includes('settings')) parts.push('自定义设置与资源');
    if (manifest.categories.includes('searchHistory')) parts.push(`搜索记录 ${manifest.searchKeywords.length}`);
    return parts.join('、');
  }
}

export class AppDataBackupImportSession {
  tempRootPath: string = '';
  rootPath: string = '';
  encrypted: boolean = false;
  sourceFormat: string = 'legado-harmony';
  manifest: AppDataBackupManifest = new AppDataBackupManifest();
}

export class AppDataBackupImportResult {
  sources: number = 0;
  books: number = 0;
  bookGroups: number = 0;
  localBooks: number = 0;
  progress: number = 0;
  readRecords: number = 0;
  bookmarks: number = 0;
  annotations: number = 0;
  bookMarks: number = 0;
  settings: number = 0;
  httpTts: number = 0;
  replaceRules: number = 0;
  searchKeywords: number = 0;
  skippedLocalBooks: number = 0;

  summary(): string {
    const parts: string[] = [];
    if (this.sources > 0) parts.push(`书源 ${this.sources}`);
    if (this.books > 0) parts.push(`书架 ${this.books}`);
    if (this.bookGroups > 0) parts.push(`分组 ${this.bookGroups}`);
    if (this.localBooks > 0) parts.push(`本地图书 ${this.localBooks}`);
    if (this.progress > 0) parts.push(`进度 ${this.progress}`);
    if (this.readRecords > 0) parts.push(`阅读记录 ${this.readRecords}`);
    if (this.bookmarks > 0) parts.push(`书签 ${this.bookmarks}`);
    if (this.annotations > 0) parts.push(`划线 ${this.annotations}`);
    if (this.bookMarks > 0) parts.push(`书籍标记 ${this.bookMarks}`);
    if (this.settings > 0) parts.push(`设置 ${this.settings}`);
    if (this.httpTts > 0) parts.push(`HTTP TTS ${this.httpTts}`);
    if (this.replaceRules > 0) parts.push(`替换规则 ${this.replaceRules}`);
    if (this.searchKeywords > 0) parts.push(`搜索记录 ${this.searchKeywords}`);
    if (this.skippedLocalBooks > 0) parts.push(`跳过本地书 ${this.skippedLocalBooks}`);
    return parts.length > 0 ? parts.join('、') : '没有可导入的数据';
  }
}

/**
 * 备份进度回调：message 是当前步骤，detail 是“12 / 24 本”这样的计数，stage 是“第 3 类，共 7 类”；
 * 没有逐条计数的步骤只给前两个。
 */
export type BackupProgressCallback = (message: string, percent: number, detail?: string, stage?: string) => void;

class ImportProgressCategory {
  label: string = '';
  unit: string = '';
  weight: number = 0;
}

/**
 * 导入轻页备份时的进度：先登记所选各类要写的条数，按条推进百分比（2%~98%）。
 * 本地书和资源目录要复制文件，比写一条库记录慢得多，按权重多占一些。
 * 百分比、类别或计数变了才回调；几千条书源时计数跟着百分比走，不会每条都刷界面。
 */
class ImportProgressTracker {
  static readonly LOCAL_BOOK_WEIGHT: number = 20;
  static readonly ASSET_DIR_WEIGHT: number = 10;
  private categories: ImportProgressCategory[] = [];
  private total: number = 0;
  private done: number = 0;
  private lastPercent: number = -1;
  private lastLabel: string = '';
  private onProgress?: BackupProgressCallback;

  constructor(onProgress?: BackupProgressCallback) {
    this.onProgress = onProgress;
  }

  /** 登记一类；count 为 0 的不算进“共几类”。weight 是这一类的总权重。 */
  add(label: string, unit: string, count: number, weight: number): void {
    if (count <= 0) return;
    const category = new ImportProgressCategory();
    category.label = label;
    category.unit = unit;
    category.weight = weight;
    this.categories.push(category);
    this.total += Math.max(0, weight);
  }

  /** 开始处理某类的第 current 条（从 1 起）前调用，报的是此前已完成的比例。 */
  tick(label: string, current: number, count: number, weight: number = 1): void {
    const percent = Math.min(98, 2 + Math.floor(this.done / Math.max(1, this.total) * 96));
    this.done += weight;
    if (!this.onProgress) return;
    if (percent === this.lastPercent && label === this.lastLabel && weight <= 1 && current < count) return;
    this.lastPercent = percent;
    this.lastLabel = label;
    let index = 0;
    let unit = '';
    for (let i = 0; i < this.categories.length; i++) {
      if (this.categories[i].label === label) {
        index = i + 1;
        unit = this.categories[i].unit;
      }
    }
    const detail = count > 1 ? `${current} / ${count} ${unit}` : '';
    const stage = this.categories.length > 1 && index > 0 ? `第 ${index} 类，共 ${this.categories.length} 类` : '';
    this.onProgress(`正在导入${label}`, percent, detail, stage);
  }

  finish(): void {
    if (this.onProgress) this.onProgress('导入完成', 100);
  }
}

class AndroidBookGroupMapping {
  legacyIds: number[] = [];
  localIds: Map<number, number> = new Map<number, number>();
}

export class AppDataBackupService {
  static readonly PASSWORD_REQUIRED_MESSAGE: string = '备份已加密，请输入密码';
  static readonly SOURCE_FORMAT_HARMONY: string = 'legado-harmony';
  static readonly SOURCE_FORMAT_ANDROID: string = 'legado-android';
  static readonly CATEGORY_SOURCES: string = 'sources';
  static readonly CATEGORY_BOOKSHELF: string = 'bookshelf';
  static readonly CATEGORY_PROGRESS: string = 'progress';
  static readonly CATEGORY_BOOKMARKS: string = 'bookmarks';
  static readonly CATEGORY_LOCAL_BOOKS: string = 'localBooks';
  static readonly CATEGORY_SETTINGS: string = 'settings';
  static readonly CATEGORY_SEARCH_HISTORY: string = 'searchHistory';

  /*
   * 备份范围登记表。应用里每个 Preferences 文件、filesDir 下每个目录，要么列进要备份的名单，
   * 要么列进 EXCLUDED_* 并写明原因；scripts/app-data-backup-check.mjs 会扫源码，出现没登记的名字就报错。
   * 新加存储时在这里登记一次，导出到本地文件就不会悄悄漏掉。
   */

  /**
   * 早先误存在应用级目录的几份，那时的备份里它们总是空的。恢复到空的就跳过，免得把本机现有的清掉。
   */
  private static readonly ONCE_STRAY_STORES: string[] = ['playback_loudness_gain', 'search_source_forms', 'ticket_keepsake'];

  /** “自定义设置与资源”一项整份导出的 Preferences 文件。 */
  private static readonly SETTINGS_STORES: string[] = [
    'animated_image_settings',
    'app_icon_settings',
    'app_theme_mode',
    'app_theme_settings',
    'audio_book_settings',
    'audio_offline_settings',
    'book_mark_list',
    'bookshelf_display_settings',
    'bookshelf_state',
    'cover_gallery_settings',
    'custom_theme_schemes',
    'excerpt_poster',
    'explore_category_history',
    'footprint_settings',
    'home_backdrop_settings',
    'home_tab_bar_settings',
    'immersive_light_settings',
    'network_settings',
    'new_book_group',
    'opds_settings',
    'playback_loudness_gain',
    'read_stats_merges',
    'read_stats_settings',
    'reader_annotation_settings',
    'reader_auto_scroll',
    'reader_background_display',
    'reader_comment_card_settings',
    'reader_keyboard',
    'reader_nav_indicator_settings',
    'reader_replace_rules',
    'reader_ruler',
    'reader_settings',
    'reader_source_card_pins',
    'reader_text_ruling',
    'reader_title_preview',
    'reading_stats_poster',
    'reading_stats_view',
    'search_explore_settings',
    'search_source_forms',
    'shelf_backdrop',
    'shelf_case_arrange',
    'shelf_cover_slots',
    'smart_grip_settings',
    'startup_cover_texts',
    'theme_recent_uses',
    'ticket_album',
    'ticket_keepsake',
    'tts_settings',
    'tts_voice_sections',
    'txt_toc_rules',
    'video_player_settings',
    'webdav_settings'
  ];

  /** 随“阅读进度”一项导出的 Preferences 文件。 */
  private static readonly PROGRESS_STORES: string[] = [
    'mixed_video_progress',
    'recent_tts_books'
  ];

  /** 单独处理或有意不进备份的 Preferences 文件。 */
  static readonly EXCLUDED_STORES: Record<string, string> = {
    'book_source_groups': '随“书源”一项单独导出',
    'account_cloud_sync_settings': '账号与云同步状态，跟账号走',
    'account_cloud_sync_state': '账号与云同步状态，跟账号走',
    'account_commerce_session': '账号登录凭据',
    'cloud_auto_sync': '账号与云同步状态，跟账号走',
    'cloud_file_transfers': '云文件传输进度',
    'cloud_sync_issues': '账号与云同步状态，跟账号走',
    'cloud_sync_preference_baseline': '账号与云同步状态，跟账号走',
    'reader_device_layouts': '各设备排版的云端副本与上传状态，跟账号走；本机排版在阅读设置里',
    'member_display_settings': '会员显示设置，跟账号走',
    'membership_orders': '会员订单，跟账号走',
    'membership_theme_claims': '会员主题领取记录，跟账号走',
    'shelf_refresh_checked': '书架检查更新的时间记录，恢复后重新检查即可',
    'membership_theme_guard': '会员主题校验状态，跟账号走',
    'account_device_identity': '这台设备的标识',
    'webdav_secrets': 'WebDAV 密码',
    'opds_secrets': 'OPDS 密码',
    'lan_reader_secrets': '局域网阅读的密码',
    'private_shelf_secrets': '隐私书架的密码',
    'private_shelf_settings': '隐私书架的密码与生物识别只在这台设备上有效',
    'web_parse_settings': '网页解析总开关，不由备份改动',
    'display_lab_settings': '墨水屏灰阶只对这台设备的屏幕有意义',
    'source_lab_settings': '列表快速解析、快速正则、原生排版是实验室开关，换设备后由用户自己决定开不开',
    'reader_brightness': '亮度与护眼滤层跟这台设备的屏幕走',
    'recent_read_forms': '桌面卡片实例，换机后不存在',
    'settings_search': '设置搜索的最近记录，随用随记',
    'search_source_script': '书源用字缓存，用的时候会重新判断',
    'search_source_timeouts': '上次搜索超时的书源，跟这台设备当时的网络有关，搜过就会更新',
    'cover_failures': '缓存',
    'change_source_result_cache': '缓存',
    'explore_result_cache': '缓存',
    'reader_open_snapshots': '缓存',
    'form_drafts': '编辑中的草稿',
    'continue_reading_launch_guard': '启动时自动开书的防卡死标记，只对这台设备这次安装有意义',
    'first_launch_theme': '首次启动选主题问过没有，只对这台设备这次安装有意义'
  };

  /** “自定义设置与资源”一项整目录导出的 filesDir 子目录。 */
  private static readonly ASSET_DIRS: string[] = [
    'reader_fonts',
    'reader_backgrounds',
    'theme_startups',
    'theme_packs',
    'theme_previews',
    'shelf_backdrops',
    'cover_albums',
    'covers',
    'book_covers',
    'ticket_covers',
    // MiMo“我的嗓音”的样本录音；嗓音名单在音色库（mimo_voices.json）里。
    'mimo_voice_samples',
    // 用户上传的书柜摆件：名单 ornaments.json 和每件一张图。
    'shelf_ornaments'
  ];

  /** 单独处理或有意不进备份的 filesDir 子目录。 */
  static readonly EXCLUDED_DIRS: Record<string, string> = {
    'local_books': '随“本地图书”一项按书导出',
    'mimo_private': '只导出音色库和多角色音色方案两个文件，密钥与缓存不导出',
    'audio_offline': '离线音频体积大，可以重新下载',
    'local-tts': '离线朗读模型体积大，可以重新下载',
    'cloud_transfers': '云文件传输的临时文件',
    'crash_reports': '本机崩溃记录',
    'reader_open_snapshots': '缓存',
    'sync_settings_history': '云同步设置历史，跟账号走',
    'builtin_ornaments': '内置主题摆件的图，随时从安装包里重新解出来',
    'body_toc': '按正文分章的扫描记录，打开时会重新扫描'
  };

  private static readonly PROGRESS_VARIABLE_KEYS: string[] = [
    'readStarted',
    'lastReadTime',
    'readProgressChapterIndex',
    'readProgressPageCount',
    'readProgressCharOffsetV2',
    'readProgressCharOffsetChapterV2'
  ];

  private static readonly ANDROID_SOURCE_FILE: string = 'bookSource.json';
  private static readonly ANDROID_BOOKSHELF_FILE: string = 'bookshelf.json';
  private static readonly ANDROID_BOOK_GROUP_FILE: string = 'bookGroup.json';
  private static readonly ANDROID_HTTP_TTS_FILE: string = 'httpTTS.json';
  private static readonly ANDROID_REPLACE_RULE_FILE: string = 'replaceRule.json';
  private static readonly ANDROID_SEARCH_HISTORY_FILE: string = 'searchHistory.json';
  private static readonly ANDROID_READ_RECORD_FILES: string[] = [
    'readRecordDetail.json', 'readRecordSession.json', 'readRecord.json'
  ];
  private static readonly ANDROID_MAX_SOURCE_BYTES: number = 128 * 1024 * 1024;
  private static readonly ANDROID_MAX_DATA_BYTES: number = 32 * 1024 * 1024;

  static async createBackup(context: Context, selection: AppDataBackupSelection,
    password: string, onProgress?: BackupProgressCallback):
    Promise<AppDataBackupExportResult> {
    const encryptionPassword = password || '';
    if (encryptionPassword && encryptionPassword.length < 8) {
      throw new Error('备份密码至少需要 8 个字符');
    }
    AppDataBackupService.reportProgress(onProgress, '正在读取应用数据...', 3);
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const root = `${context.tempDir}/app_backup_${Date.now()}`;
    const payloadRoot = `${root}/payload`;
    const innerArchivePath = `${root}/payload.zip`;
    const envelopeRoot = `${root}/encrypted`;
    const encryptedPayloadPath = `${envelopeRoot}/payload.bin`;
    // zlib.compressFile() produces a ZIP archive and requires a ZIP output
    // path on some HarmonyOS versions. The user-facing picker can still save
    // these bytes with the custom .qingyebak extension.
    const archivePath = `${root}/legado_backup.zip`;
    const manifest = new AppDataBackupManifest();
    manifest.createdAt = Date.now();
    manifest.sourceFilesDir = context.filesDir;
    let archiveReady = false;
    try {

    if (selection.sources) {
      manifest.categories.push(AppDataBackupService.CATEGORY_SOURCES);
      manifest.sources = (await db.getAllBookSources()).map((source: BookSource): BookSource =>
        AppDataBackupService.sanitizeBookSource(source));
      const addedTimes = await db.getBookSourceAddedTimes();
      addedTimes.forEach((time: number, url: string) => {
        if (time > 0) manifest.sourceAddedTimes[url] = time;
      });
      manifest.sourceGroupPreferences = await AppDataBackupService.readPreferenceStore(context, 'book_source_groups');
    }

    const allBooks = await db.getAllBooks();
    AppDataBackupService.reportProgress(onProgress, '正在检查可用空间...', 8);
    await AppDataBackupService.ensureEnoughTempSpace(context, selection, allBooks);
    await AppDataBackupService.ensureDir(payloadRoot);
    if (encryptionPassword) await AppDataBackupService.ensureDir(envelopeRoot);
    if (selection.bookshelf || selection.localBooks) {
      manifest.bookGroups = await db.getCustomBookGroups();
    }
    if (selection.bookshelf) {
      manifest.categories.push(AppDataBackupService.CATEGORY_BOOKSHELF);
      manifest.books = allBooks.filter((book: Book): boolean => !LocalBookService.isPhysicalLocalBook(book))
        .map((book: Book): Book => AppDataBackupService.sanitizeBook(book));
      manifest.bookshelfSortMode = AppStorage.get<string>('bookshelfSortMode') || 'recentRead';
    }

    if (selection.progress) {
      manifest.categories.push(AppDataBackupService.CATEGORY_PROGRESS);
      manifest.progress = allBooks.map((book: Book): BookProgressBackup => {
        const progress = new BookProgressBackup();
        progress.bookUrl = book.bookUrl;
        progress.durChapterTitle = book.durChapterTitle;
        progress.durChapterIndex = book.durChapterIndex;
        progress.durChapterPos = book.durChapterPos;
        progress.durChapterTime = book.durChapterTime;
        progress.variable = AppDataBackupService.progressVariables(book);
        return progress;
      });
      manifest.readStats = await db.getReadStatsForBackup();
      for (const storeName of AppDataBackupService.PROGRESS_STORES) {
        manifest.preferenceStores[storeName] = await AppDataBackupService.readPreferenceStore(context, storeName);
      }
    }

    if (selection.bookmarks) {
      manifest.categories.push(AppDataBackupService.CATEGORY_BOOKMARKS);
      manifest.bookmarks = await db.getAllBookmarks();
      manifest.annotations = await db.getAllBookAnnotations();
      manifest.bookMarks = await db.getAllBookMarks();
    }

    if (selection.localBooks) {
      AppDataBackupService.reportProgress(onProgress, '正在整理本地图书...', 22);
      manifest.categories.push(AppDataBackupService.CATEGORY_LOCAL_BOOKS);
      const localSourceBooks = allBooks.filter((book: Book): boolean => LocalBookService.isPhysicalLocalBook(book));
      const localRoot = `${payloadRoot}/local_books`;
      await AppDataBackupService.ensureDir(localRoot);
      for (let index = 0; index < localSourceBooks.length; index++) {
        const book = localSourceBooks[index];
        const sourcePath = book.getVariable('localFilePath');
        if (!sourcePath || !AppDataBackupService.exists(sourcePath)) {
          manifest.skippedLocalBooks.push(book.name || '未命名本地书');
          continue;
        }
        const format = LocalBookService.formatOf(book);
        const archiveName = `${index}.${format}`;
        await AppDataBackupService.copyFile(sourcePath, `${localRoot}/${archiveName}`);
        manifest.localFiles[book.bookUrl] = archiveName;
        manifest.localBooks.push(AppDataBackupService.sanitizeBook(book));
        const progress = 22 + Math.floor((index + 1) * 13 / localSourceBooks.length);
        AppDataBackupService.reportProgress(onProgress, '正在整理本地图书...', progress,
          localSourceBooks.length > 1 ? `${index + 1} / ${localSourceBooks.length} 本` : '');
      }
    }

    if (selection.settings) {
      AppDataBackupService.reportProgress(onProgress, '正在整理设置和自定义资源...', 36);
      manifest.categories.push(AppDataBackupService.CATEGORY_SETTINGS);
      // 这两份用到时才从应用级目录搬过来，升级后还没用过就备份的，先搬好才收得全。
      await StrayPreferences.adopt(context, 'search_source_forms');
      await TicketKeepsake.all(context);
      for (const storeName of AppDataBackupService.SETTINGS_STORES) {
        manifest.preferenceStores[storeName] = AppDataBackupService.sanitizeStructuredText(
          await AppDataBackupService.readPreferenceStore(context, storeName));
      }
      const assetsRoot = `${payloadRoot}/assets`;
      const voicesPath = `${context.filesDir}/mimo_private/voices.json`;
      if (AppDataBackupService.exists(voicesPath)) {
        if ((await fs.stat(voicesPath)).size > 2 * 1024 * 1024) throw new Error('MiMo 音色库过大，无法备份');
        // Export a validated whitelist, never the private directory, credentials, caches or namespaces.
        const voices = MimoVoicePolicy.normalize(JSON.parse(await AppDataBackupService.readText(voicesPath)) as MimoVoiceLibrary, '白桦');
        await AppDataBackupService.ensureDir(assetsRoot);
        await AppDataBackupService.writeText(`${assetsRoot}/mimo_voices.json`, JSON.stringify(voices));
      }
      // 多角色朗读的音色方案与音色标签；分析接口的密钥在安全存储里，不进备份。
      const castVoicesPath = `${context.filesDir}/mimo_private/cast_voices.json`;
      if (AppDataBackupService.exists(castVoicesPath)) {
        if ((await fs.stat(castVoicesPath)).size > 2 * 1024 * 1024) throw new Error('多角色朗读的音色方案过大，无法备份');
        const castVoices = CastVoicePolicy.normalize(JSON.parse(await AppDataBackupService.readText(castVoicesPath)) as CastLibrary);
        for (const endpoint of castVoices.analysis.endpoints) endpoint.verified = false;
        await AppDataBackupService.ensureDir(assetsRoot);
        await AppDataBackupService.writeText(`${assetsRoot}/cast_voices.json`, JSON.stringify(castVoices));
      }
      for (let index = 0; index < AppDataBackupService.ASSET_DIRS.length; index++) {
        const dirName = AppDataBackupService.ASSET_DIRS[index];
        const source = `${context.filesDir}/${dirName}`;
        if (AppDataBackupService.exists(source)) {
          await AppDataBackupService.copyDirectory(source, `${assetsRoot}/${dirName}`);
        }
        AppDataBackupService.reportProgress(onProgress, '正在整理设置和自定义资源...',
          36 + Math.floor((index + 1) * 9 / AppDataBackupService.ASSET_DIRS.length));
      }
    }

    if (selection.searchHistory) {
      manifest.categories.push(AppDataBackupService.CATEGORY_SEARCH_HISTORY);
      manifest.searchKeywords = await db.getSearchKeywords();
    }

      AppDataBackupService.reportProgress(onProgress, '正在生成备份清单...', 48);
      await AppDataBackupService.writeText(`${payloadRoot}/manifest.json`, JSON.stringify(manifest));
      AppDataBackupService.reportProgress(onProgress, '正在压缩备份数据...', 52);
      try {
        await zlib.compressFile(payloadRoot, innerArchivePath,
          { level: zlib.CompressLevel.COMPRESS_LEVEL_BEST_SPEED });
      } catch (error) {
        throw new Error(`压缩备份数据失败：${error instanceof Error ? error.message : String(error)}`);
      }
      await AppDataBackupService.removeDirectory(payloadRoot);
      if (encryptionPassword) {
        AppDataBackupService.reportProgress(onProgress, '正在加密备份...', 68);
        const encryption = await BackupCrypto.encryptFile(innerArchivePath, encryptedPayloadPath,
          encryptionPassword, (processed: number, total: number): void => {
            const ratio = total > 0 ? processed / total : 1;
            AppDataBackupService.reportProgress(onProgress, '正在加密备份...',
              68 + Math.min(17, Math.floor(ratio * 17)));
          });
        AppDataBackupService.reportProgress(onProgress, '加密完成，正在清理中间文件...', 86);
        await AppDataBackupService.removeFile(innerArchivePath);
        await AppDataBackupService.writeText(`${envelopeRoot}/encryption.json`, JSON.stringify(encryption));
        AppDataBackupService.reportProgress(onProgress, '正在封装备份文件...', 88);
        try {
          await zlib.compressFile(envelopeRoot, archivePath,
            { level: zlib.CompressLevel.COMPRESS_LEVEL_NO_COMPRESSION });
          const archiveStat = await fs.stat(archivePath);
          if (archiveStat.size <= 0) throw new Error('生成的归档文件为空');
        } catch (error) {
          throw new Error(`封装备份文件失败：${error instanceof Error ? error.message : String(error)}`);
        }
        await AppDataBackupService.removeDirectory(envelopeRoot);
      } else {
        AppDataBackupService.reportProgress(onProgress, '正在生成未加密备份...', 82);
        await AppDataBackupService.copyFile(innerArchivePath, archivePath);
        await AppDataBackupService.removeFile(innerArchivePath);
        const archiveStat = await fs.stat(archivePath);
        if (archiveStat.size <= 0) throw new Error('生成的归档文件为空');
      }
      archiveReady = true;
      AppDataBackupService.reportProgress(onProgress, '备份文件已生成', 96);
    } finally {
      await AppDataBackupService.removeDirectory(payloadRoot);
      await AppDataBackupService.removeFile(innerArchivePath);
      await AppDataBackupService.removeDirectory(envelopeRoot);
      if (!archiveReady) await AppDataBackupService.removeFile(archivePath);
    }
    const result = new AppDataBackupExportResult();
    result.archivePath = archivePath;
    result.manifest = manifest;
    return result;
  }

  static async cleanupStaleTempFiles(context: Context): Promise<void> {
    const staleBeforeSeconds = Math.floor(Date.now() / 1000) - 24 * 60 * 60;
    let names: string[] = [];
    try {
      names = await fs.listFile(context.tempDir);
    } catch (_) {
      return;
    }
    for (const name of names) {
      if (!name.startsWith('app_backup_')) continue;
      const path = `${context.tempDir}/${name}`;
      try {
        const stat = await fs.stat(path);
        // A system picker can temporarily background and recreate the page.
        // Keep active/recent exports; only remove leftovers older than one day.
        if (stat.mtime >= staleBeforeSeconds) continue;
        if (stat.isDirectory()) await AppDataBackupService.removeDirectory(path);
        else await AppDataBackupService.removeFile(path);
      } catch (_) {}
    }
  }

  static async prepareImport(context: Context, sourceUri: string, password: string = '',
    onProgress?: BackupProgressCallback): Promise<AppDataBackupImportSession> {
    const root = `${context.tempDir}/app_backup_import_${Date.now()}`;
    const archivePath = `${root}/source.zip`;
    const outRoot = `${root}/out`;
    AppDataBackupService.reportProgress(onProgress, '正在准备导入空间...', 3);
    await AppDataBackupService.ensureDir(root);
    await AppDataBackupService.ensureDir(outRoot);
    try {
      AppDataBackupService.reportProgress(onProgress, '正在复制备份文件...', 8);
      await AppDataBackupService.copyFile(sourceUri, archivePath);
      AppDataBackupService.reportProgress(onProgress, '正在解包备份文件...', 20);
      await zlib.decompressFile(archivePath, outRoot);
      AppDataBackupService.reportProgress(onProgress, '正在检查备份结构...', 42);
      const encryptionPath = await AppDataBackupService.findFile(outRoot, 'encryption.json');
      let manifestSearchRoot = outRoot;
      if (encryptionPath) {
        if (!password) throw new Error(AppDataBackupService.PASSWORD_REQUIRED_MESSAGE);
        AppDataBackupService.reportProgress(onProgress, '正在校验备份密码...', 46);
        const metadata = BackupCrypto.parseMetadata(await AppDataBackupService.readText(encryptionPath));
        const envelopeRoot = AppDataBackupService.parentPath(encryptionPath);
        const encryptedPayload = `${envelopeRoot}/${metadata.payloadFile}`;
        if (!AppDataBackupService.exists(encryptedPayload)) throw new Error('加密备份载荷不存在');
        const decryptedArchive = `${root}/decrypted.zip`;
        const decryptedRoot = `${root}/decrypted`;
        await AppDataBackupService.ensureDir(decryptedRoot);
        await BackupCrypto.decryptFile(encryptedPayload, decryptedArchive, password, metadata,
          (processed: number, total: number): void => {
            const ratio = total > 0 ? processed / total : 1;
            AppDataBackupService.reportProgress(onProgress, '正在解密备份数据...',
              48 + Math.min(30, Math.floor(ratio * 30)));
          });
        try {
          AppDataBackupService.reportProgress(onProgress, '正在解包应用数据...', 80);
          await zlib.decompressFile(decryptedArchive, decryptedRoot);
          AppDataBackupService.reportProgress(onProgress, '应用数据解包完成', 94);
        } finally {
          await AppDataBackupService.removeFile(decryptedArchive);
        }
        manifestSearchRoot = decryptedRoot;
      } else {
        AppDataBackupService.reportProgress(onProgress, '备份数据解包完成', 90);
      }
      AppDataBackupService.reportProgress(onProgress, '正在读取备份清单...', 96);
      const manifestPath = await AppDataBackupService.findFile(manifestSearchRoot, 'manifest.json');
      if (!manifestPath) {
        const androidManifest = await AppDataBackupService.prepareAndroidManifest(manifestSearchRoot);
        if (!androidManifest) {
          throw new Error('不是有效的 Legado Harmony 或 Android 阅读备份文件');
        }
        const androidSession = new AppDataBackupImportSession();
        androidSession.tempRootPath = root;
        androidSession.rootPath = manifestSearchRoot;
        androidSession.encrypted = false;
        androidSession.sourceFormat = AppDataBackupService.SOURCE_FORMAT_ANDROID;
        androidSession.manifest = androidManifest;
        AppDataBackupService.reportProgress(onProgress, 'Android 阅读备份识别完成', 100);
        return androidSession;
      }
      const raw = await AppDataBackupService.readText(manifestPath);
      const manifest = JSON.parse(raw) as AppDataBackupManifest;
      if (manifest.format !== 'legado-harmony-backup' ||
        (manifest.version !== 1 && manifest.version !== 2)) {
        throw new Error('备份格式不支持或版本过新');
      }
      const session = new AppDataBackupImportSession();
      session.tempRootPath = root;
      session.rootPath = AppDataBackupService.parentPath(manifestPath);
      session.encrypted = !!encryptionPath;
      session.sourceFormat = AppDataBackupService.SOURCE_FORMAT_HARMONY;
      session.manifest = manifest;
      AppDataBackupService.reportProgress(onProgress, '备份文件读取完成', 100);
      return session;
    } catch (error) {
      await AppDataBackupService.removeDirectory(root);
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  static async discardExport(archivePath: string): Promise<void> {
    if (!archivePath) return;
    await AppDataBackupService.removeDirectory(AppDataBackupService.parentPath(archivePath));
  }

  static async discardImport(session: AppDataBackupImportSession | null): Promise<void> {
    if (!session || !session.tempRootPath) return;
    await AppDataBackupService.removeDirectory(session.tempRootPath);
    session.tempRootPath = '';
  }

  static async importBackup(context: Context, session: AppDataBackupImportSession,
    selection: AppDataBackupSelection, onProgress?: BackupProgressCallback):
    Promise<AppDataBackupImportResult> {
    if (session.sourceFormat === AppDataBackupService.SOURCE_FORMAT_ANDROID) {
      return AppDataBackupService.importAndroidBackup(context, session, selection, onProgress);
    }
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const manifest = session.manifest;
    const result = new AppDataBackupImportResult();
    const has = (category: string): boolean => AppDataBackupService.hasCategory(manifest, category);
    const groups = (selection.bookshelf || selection.localBooks) ? (manifest.bookGroups || []) : [];
    const sources = selection.sources && has(AppDataBackupService.CATEGORY_SOURCES) ? (manifest.sources || []) : [];
    const books = selection.bookshelf && has(AppDataBackupService.CATEGORY_BOOKSHELF) ? (manifest.books || []) : [];
    const localBooks = selection.localBooks && has(AppDataBackupService.CATEGORY_LOCAL_BOOKS) ?
      (manifest.localBooks || []) : [];
    const withProgress = selection.progress && has(AppDataBackupService.CATEGORY_PROGRESS);
    const progresses = withProgress ? (manifest.progress || []) : [];
    const readStats = withProgress ? (manifest.readStats || []) : [];
    const withBookmarks = selection.bookmarks && has(AppDataBackupService.CATEGORY_BOOKMARKS);
    const bookmarks = withBookmarks ? (manifest.bookmarks || []) : [];
    const annotations = withBookmarks ? (manifest.annotations || []) : [];
    const bookMarks = withBookmarks ? (manifest.bookMarks || []) : [];
    const noteCount = bookmarks.length + annotations.length + bookMarks.length;
    const withSettings = selection.settings && has(AppDataBackupService.CATEGORY_SETTINGS);
    const assetsRoot = `${session.rootPath}/assets`;
    const assetDirs = withSettings ?
      AppDataBackupService.ASSET_DIRS.filter((dirName: string) => AppDataBackupService.exists(`${assetsRoot}/${dirName}`)) :
      [];
    const storeMap: Record<string, string> = manifest.preferenceStores || {};
    const settingsStores = withSettings ? Object.keys(storeMap)
      .filter((storeName: string) => AppDataBackupService.SETTINGS_STORES.includes(storeName)) : [];
    const settingsCount = withSettings ? 1 + assetDirs.length + settingsStores.length : 0;
    const keywords = selection.searchHistory && has(AppDataBackupService.CATEGORY_SEARCH_HISTORY) ?
      (manifest.searchKeywords || []) : [];
    const tracker = new ImportProgressTracker(onProgress);
    tracker.add('书架分组', '个', groups.length, groups.length);
    tracker.add('书源', '个', sources.length, sources.length);
    tracker.add('书架书籍', '本', books.length, books.length);
    tracker.add('本地图书', '本', localBooks.length, localBooks.length * ImportProgressTracker.LOCAL_BOOK_WEIGHT);
    tracker.add('阅读进度', '条', progresses.length, progresses.length);
    // 阅读记录一次写完，条数多也只占一小段进度。
    tracker.add('阅读记录', '条', readStats.length > 0 ? 1 : 0, Math.min(readStats.length, 50));
    tracker.add('书签与笔记', '条', noteCount, noteCount);
    tracker.add('设置与资源', '项', settingsCount,
      settingsCount + assetDirs.length * (ImportProgressTracker.ASSET_DIR_WEIGHT - 1));
    tracker.add('搜索历史', '条', keywords.length, keywords.length);

    for (let i = 0; i < groups.length; i++) {
      tracker.tick('书架分组', i + 1, groups.length);
      await db.restoreBookGroup(groups[i]);
      result.bookGroups++;
    }

    if (selection.sources && has(AppDataBackupService.CATEGORY_SOURCES)) {
      for (let i = 0; i < sources.length; i++) {
        tracker.tick('书源', i + 1, sources.length);
        await db.restoreBookSource(sources[i]);
        result.sources++;
      }
      await db.restoreBookSourceAddedTimes(manifest.sourceAddedTimes || {});
      if (manifest.sourceGroupPreferences) {
        await AppDataBackupService.restorePreferenceStore(context, 'book_source_groups',
          manifest.sourceGroupPreferences, manifest.sourceFilesDir);
      }
    }

    if (selection.bookshelf && has(AppDataBackupService.CATEGORY_BOOKSHELF)) {
      for (let i = 0; i < books.length; i++) {
        tracker.tick('书架书籍', i + 1, books.length);
        const book = AppDataBackupService.hydrateBook(books[i], manifest.sourceFilesDir, context.filesDir);
        await AppDataBackupService.restoreBookWithoutUnexpectedProgress(db, book, selection.progress);
        result.books++;
      }
      const restoredSortMode = BookshelfStateStore.normalizeSortMode(manifest.bookshelfSortMode);
      AppStorage.setOrCreate('bookshelfSortMode', restoredSortMode);
      await BookshelfStateStore.saveSortMode(context, restoredSortMode);
    }

    if (selection.localBooks && has(AppDataBackupService.CATEGORY_LOCAL_BOOKS)) {
      const targetRoot = `${context.filesDir}/local_books`;
      await AppDataBackupService.ensureDir(targetRoot);
      for (let i = 0; i < localBooks.length; i++) {
        const raw = localBooks[i];
        tracker.tick('本地图书', i + 1, localBooks.length, ImportProgressTracker.LOCAL_BOOK_WEIGHT);
        const archiveName = (manifest.localFiles || {})[raw.bookUrl] || '';
        const archivePath = archiveName ? `${session.rootPath}/local_books/${archiveName}` : '';
        if (!archivePath || !AppDataBackupService.exists(archivePath)) {
          result.skippedLocalBooks++;
          continue;
        }
        const book = AppDataBackupService.hydrateBook(raw, manifest.sourceFilesDir, context.filesDir);
        const id = book.bookUrl.startsWith('local://') ? book.bookUrl.substring('local://'.length) :
          `${Math.abs(AppDataBackupService.hashText(book.bookUrl))}`;
        const format = LocalBookService.formatOf(book);
        const targetPath = `${targetRoot}/${id}.${format}`;
        await AppDataBackupService.copyFile(archivePath, targetPath);
        book.putVariable('localFilePath', targetPath);
        book.putVariable('localSourceUri', fileUri.getUriFromPath(targetPath));
        book.putVariable('localExtractRoot', '');
        book.putVariable('localParserVersion', '');
        await AppDataBackupService.restoreBookWithoutUnexpectedProgress(db, book, selection.progress);
        await LocalBookService.ensureLocalParserCurrent(context, book);
        result.localBooks++;
      }
    }

    if (selection.progress && has(AppDataBackupService.CATEGORY_PROGRESS)) {
      for (let i = 0; i < progresses.length; i++) {
        const progress = progresses[i];
        tracker.tick('阅读进度', i + 1, progresses.length);
        const book = await db.getBook(progress.bookUrl);
        if (!book) continue;
        book.durChapterTitle = progress.durChapterTitle;
        book.durChapterIndex = progress.durChapterIndex;
        book.durChapterPos = progress.durChapterPos;
        book.durChapterTime = progress.durChapterTime;
        AppDataBackupService.applyProgressVariables(book, progress.variable);
        await db.updateBook(book);
        result.progress++;
      }
    }

    if (withProgress) {
      if (readStats.length > 0) {
        tracker.tick('阅读记录', 1, 1, Math.min(readStats.length, 50));
        result.readRecords = await db.restoreReadStatsFromBackup(readStats);
        AppStorage.setOrCreate('readingStatsCloudRevision',
          (AppStorage.get<number>('readingStatsCloudRevision') || 0) + 1);
      }
      for (const storeName of AppDataBackupService.PROGRESS_STORES) {
        const raw = storeMap[storeName];
        if (raw) await AppDataBackupService.restorePreferenceStore(context, storeName, raw, manifest.sourceFilesDir);
      }
    }

    if (withBookmarks) {
      let noteIndex = 0;
      for (const bookmark of bookmarks) {
        tracker.tick('书签与笔记', ++noteIndex, noteCount);
        if (!await db.getBook(bookmark.bookUrl)) continue;
        await db.restoreBookmark(bookmark);
        result.bookmarks++;
      }
      for (const annotation of annotations) {
        tracker.tick('书签与笔记', ++noteIndex, noteCount);
        if (!annotation || !annotation.bookUrl || !annotation.quote) continue;
        // 摘录不跟书走，书不在也恢复；普通划线没有书就没处显示。
        if (!annotation.excerpt && !await db.getBook(annotation.bookUrl)) continue;
        await db.restoreBookAnnotation(annotation);
        result.annotations++;
      }
      // 标记按作品存，不要求书在书架上；本机那条更新过的保留本机的。
      for (const raw of bookMarks) {
        tracker.tick('书签与笔记', ++noteIndex, noteCount);
        const mark = BookMarkRules.fromPlain(raw);
        if (!mark) continue;
        const local = await db.getBookMark(mark.workKey);
        if (local && local.updateTime > mark.updateTime) continue;
        await db.saveBookMark(mark);
        result.bookMarks++;
      }
    }

    if (withSettings) {
      let settingsIndex = 0;
      tracker.tick('设置与资源', ++settingsIndex, settingsCount);
      const voicesPath = `${assetsRoot}/mimo_voices.json`;
      if (AppDataBackupService.exists(voicesPath)) {
        if ((await fs.stat(voicesPath)).size > 2 * 1024 * 1024) throw new Error('备份中的 MiMo 音色库过大');
        const voices = MimoVoicePolicy.normalize(JSON.parse(await AppDataBackupService.readText(voicesPath)) as MimoVoiceLibrary, '白桦');
        await AppDataBackupService.ensureDir(`${context.filesDir}/mimo_private`);
        await AppDataBackupService.writeText(`${context.filesDir}/mimo_private/voices.json`, JSON.stringify(voices));
        MimoStore.reloadVoices();
        result.settings++;
      }
      const castVoicesPath = `${assetsRoot}/cast_voices.json`;
      if (AppDataBackupService.exists(castVoicesPath)) {
        if ((await fs.stat(castVoicesPath)).size > 2 * 1024 * 1024) throw new Error('备份中的多角色音色方案过大');
        const castVoices = CastVoicePolicy.normalize(JSON.parse(await AppDataBackupService.readText(castVoicesPath)) as CastLibrary);
        // 密钥不随备份走：自定义分析接口要在这台设备上重新填密钥并测试，开关先关上。
        for (const endpoint of castVoices.analysis.endpoints) endpoint.verified = false;
        if (castVoices.analysis.activeId) castVoices.enabled = false;
        await AppDataBackupService.ensureDir(`${context.filesDir}/mimo_private`);
        await AppDataBackupService.writeText(`${context.filesDir}/mimo_private/cast_voices.json`, JSON.stringify(castVoices));
        CastVoiceStore.reload();
        result.settings++;
      }
      for (const dirName of assetDirs) {
        tracker.tick('设置与资源', ++settingsIndex, settingsCount, ImportProgressTracker.ASSET_DIR_WEIGHT);
        // 书柜摆件按 id 合并进名单，不整目录覆盖（见 restoreFromBackup）。
        if (dirName === ShelfCustomOrnamentStore.DIR_NAME) {
          await ShelfCustomOrnamentStore.restoreFromBackup(context, `${assetsRoot}/${dirName}`);
          continue;
        }
        await AppDataBackupService.copyDirectory(`${assetsRoot}/${dirName}`, `${context.filesDir}/${dirName}`);
      }
      const stores = AppDataBackupService.restoreFontReferences(manifest.preferenceStores || {},
        manifest.sourceFilesDir, context.filesDir);
      for (const storeName of Object.keys(stores)) {
        if (!AppDataBackupService.SETTINGS_STORES.includes(storeName)) continue;
        tracker.tick('设置与资源', Math.min(++settingsIndex, settingsCount), settingsCount);
        // Paths have already been rebased together with the font IDs above.
        if (!AppDataBackupService.ONCE_STRAY_STORES.includes(storeName) ||
          Object.keys(JSON.parse(stores[storeName] || '{}') as Object).length > 0) {
          await AppDataBackupService.restorePreferenceStore(context, storeName, stores[storeName], '');
        }
        result.settings++;
      }
    }

    for (let i = 0; i < keywords.length; i++) {
      tracker.tick('搜索历史', i + 1, keywords.length);
      await db.restoreSearchKeyword(keywords[i]);
      result.searchKeywords++;
    }

    tracker.finish();
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    return result;
  }

  private static async prepareAndroidManifest(root: string): Promise<AppDataBackupManifest | null> {
    const sourcePath = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_SOURCE_FILE);
    const bookshelfPath = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_BOOKSHELF_FILE);
    const groupPath = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_BOOK_GROUP_FILE);
    const httpTtsPath = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_HTTP_TTS_FILE);
    const replaceRulePath = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_REPLACE_RULE_FILE);
    const searchHistoryPath = await AppDataBackupService.findFile(
      root, AppDataBackupService.ANDROID_SEARCH_HISTORY_FILE);
    let hasReadRecords = false;
    for (const file of AppDataBackupService.ANDROID_READ_RECORD_FILES) {
      if (await AppDataBackupService.findFile(root, file)) hasReadRecords = true;
    }
    if (!sourcePath && !bookshelfPath && !groupPath && !httpTtsPath && !replaceRulePath && !searchHistoryPath &&
      !hasReadRecords) {
      return null;
    }
    const manifest = new AppDataBackupManifest();
    manifest.format = 'legado-android-backup';
    manifest.version = 1;
    manifest.createdAt = Date.now();
    manifest.sensitiveDataExcluded = false;
    if (sourcePath) manifest.categories.push(AppDataBackupService.CATEGORY_SOURCES);
    if (bookshelfPath || groupPath) manifest.categories.push(AppDataBackupService.CATEGORY_BOOKSHELF);
    if (bookshelfPath || hasReadRecords) manifest.categories.push(AppDataBackupService.CATEGORY_PROGRESS);
    if (httpTtsPath || replaceRulePath) manifest.categories.push(AppDataBackupService.CATEGORY_SETTINGS);
    if (searchHistoryPath) manifest.categories.push(AppDataBackupService.CATEGORY_SEARCH_HISTORY);
    return manifest;
  }

  private static async importAndroidBackup(context: Context, session: AppDataBackupImportSession,
    selection: AppDataBackupSelection, onProgress?: BackupProgressCallback):
    Promise<AppDataBackupImportResult> {
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const result = new AppDataBackupImportResult();
    let groupMapping = new AndroidBookGroupMapping();
    AppDataBackupService.reportProgress(onProgress, '正在准备 Android 阅读备份...', 2);

    if (selection.bookshelf &&
      AppDataBackupService.hasCategory(session.manifest, AppDataBackupService.CATEGORY_BOOKSHELF)) {
      groupMapping = await AppDataBackupService.importAndroidBookGroups(db, session.rootPath, result);
    }

    if (selection.sources &&
      AppDataBackupService.hasCategory(session.manifest, AppDataBackupService.CATEGORY_SOURCES)) {
      AppDataBackupService.reportProgress(onProgress, '正在导入 Android 书源...', 10);
      await AppDataBackupService.forEachAndroidJsonArray(session.rootPath,
        AppDataBackupService.ANDROID_SOURCE_FILE, AppDataBackupService.ANDROID_MAX_SOURCE_BYTES,
        async (raw: Record<string, Object>, index: number, offset: number, total: number): Promise<void> => {
          const source = AppDataBackupService.convertAndroidBookSource(raw);
          if (!source.bookSourceUrl || !source.bookSourceName) return;
          await db.restoreBookSource(source);
          result.sources++;
          if (index % 100 === 0) {
            AppDataBackupService.reportProgress(onProgress, '正在导入 Android 书源...',
              10 + Math.floor(offset * 42 / Math.max(1, total)));
          }
        });
      const summaries = await db.getBookSourceSummaries();
      const sourceGroups: string[] = [];
      for (const source of summaries) {
        const group = (source.bookSourceGroup || '').trim();
        if (group && !sourceGroups.includes(group)) sourceGroups.push(group);
      }
      await BookSourceGroupStore.load(context, sourceGroups);
    }

    if ((selection.bookshelf || selection.progress) &&
      await AppDataBackupService.findFile(session.rootPath, AppDataBackupService.ANDROID_BOOKSHELF_FILE)) {
      AppDataBackupService.reportProgress(onProgress, '正在导入网络书架和阅读进度...', 55);
      await AppDataBackupService.forEachAndroidJsonArray(session.rootPath,
        AppDataBackupService.ANDROID_BOOKSHELF_FILE, AppDataBackupService.ANDROID_MAX_DATA_BYTES,
        async (raw: Record<string, Object>, index: number, offset: number, total: number): Promise<void> => {
          if (AppDataBackupService.isAndroidLocalBook(raw)) {
            result.skippedLocalBooks++;
            return;
          }
          const book = AppDataBackupService.convertAndroidBook(raw, groupMapping);
          if (!book.bookUrl) return;
          if (selection.bookshelf) {
            await AppDataBackupService.restoreBookWithoutUnexpectedProgress(db, book, selection.progress);
            result.books++;
            if (selection.progress) result.progress++;
          } else if (selection.progress) {
            const existing = await db.getBook(book.bookUrl);
            if (existing) {
              existing.durChapterTitle = book.durChapterTitle;
              existing.durChapterIndex = book.durChapterIndex;
              existing.durChapterPos = book.durChapterPos;
              existing.durChapterTime = book.durChapterTime;
              AppDataBackupService.applyProgressVariables(existing,
                AppDataBackupService.progressVariables(book));
              await db.updateBook(existing);
              result.progress++;
            }
          }
          if (index % 25 === 0) {
            AppDataBackupService.reportProgress(onProgress, '正在导入网络书架和阅读进度...',
              55 + Math.floor(offset * 20 / Math.max(1, total)));
          }
        });
    }

    if (selection.progress) {
      AppDataBackupService.reportProgress(onProgress, '正在导入 Android 阅读记录...', 76);
      result.readRecords = await AppDataBackupService.importAndroidReadRecords(context, db, session.rootPath);
    }

    if (selection.settings &&
      AppDataBackupService.hasCategory(session.manifest, AppDataBackupService.CATEGORY_SETTINGS)) {
      AppDataBackupService.reportProgress(onProgress, '正在导入 HTTP TTS 和替换规则...', 78);
      result.httpTts = await AppDataBackupService.importAndroidHttpTts(context, session.rootPath);
      result.replaceRules = await AppDataBackupService.importAndroidReplaceRules(context, session.rootPath);
    }

    if (selection.searchHistory &&
      AppDataBackupService.hasCategory(session.manifest, AppDataBackupService.CATEGORY_SEARCH_HISTORY)) {
      AppDataBackupService.reportProgress(onProgress, '正在导入搜索历史...', 92);
      await AppDataBackupService.forEachAndroidJsonArray(session.rootPath,
        AppDataBackupService.ANDROID_SEARCH_HISTORY_FILE, AppDataBackupService.ANDROID_MAX_DATA_BYTES,
        async (raw: Record<string, Object>, _index: number, _offset: number, _total: number): Promise<void> => {
          const keyword = new SearchKeyword();
          keyword.keyword = AppDataBackupService.stringValue(raw['word'] || raw['keyword']);
          keyword.usage = AppDataBackupService.numberValue(raw['usage'], 0);
          keyword.lastUseTime = AppDataBackupService.numberValue(raw['lastUseTime'], 0);
          if (!keyword.keyword) return;
          await db.restoreSearchKeyword(keyword);
          result.searchKeywords++;
        });
    }

    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    AppStorage.setOrCreate('readingStatsCloudRevision',
      (AppStorage.get<number>('readingStatsCloudRevision') || 0) + 1);
    AppDataBackupService.reportProgress(onProgress, 'Android 阅读备份导入完成', 100);
    return result;
  }

  /** 安卓手机上的本地封面（自己选的图、content:// 地址）在本机读不到，不带过来，书按没有这张封面处理。 */
  private static androidPortableCover(cover: string): string {
    return /^\s*(\/|file:|content:)/i.test(cover) ? '' : cover;
  }

  /** 书架上书源不在本机的网络书本数：导入后据此提示自动换源。 */
  static async countBooksWithoutSource(context: Context): Promise<number> {
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const known = await db.getBookSourceAddedTimes();
    const books = await db.getAllBooks();
    return books.filter((book: Book): boolean =>
      !!book.bookUrl && !LocalBookService.isLocalBook(book) && !known.has(book.origin)).length;
  }

  private static async importAndroidReadRecords(context: Context, db: AppDatabase, root: string): Promise<number> {
    const importer = new AndroidReadRecordImport();
    for (const file of AppDataBackupService.ANDROID_READ_RECORD_FILES) {
      await AppDataBackupService.forEachAndroidJsonArray(root, file, AppDataBackupService.ANDROID_MAX_DATA_BYTES,
        async (raw: Record<string, Object>): Promise<void> => {
          if (file === 'readRecordDetail.json') importer.addDetail(raw);
          else if (file === 'readRecordSession.json') importer.addSession(raw);
          else importer.addTotal(raw);
        });
    }
    const records = importer.records();
    if (records.length === 0) return 0;
    const books = await db.getAllBooks();
    // 备份里的书名可能和书架上的只差简繁或全半角，按统计页归并同一套写法来对。
    const fold = await ReadStatsFold.load(context);
    const byWork: Map<string, Book> = new Map<string, Book>();
    const byTitle: Map<string, Book[]> = new Map<string, Book[]>();
    for (const book of books) {
      const name = ReadWorkIdentity.text(book.name, fold);
      const key = ReadWorkIdentity.workKey(name, ReadWorkIdentity.text(book.author, fold));
      if (!byWork.has(key)) byWork.set(key, book);
      const sameTitle = byTitle.get(name);
      if (sameTitle) sameTitle.push(book);
      else byTitle.set(name, [book]);
    }
    for (const record of records) {
      const name = ReadWorkIdentity.text(record.name, fold);
      const author = ReadWorkIdentity.text(record.author, fold);
      let book = byWork.get(ReadWorkIdentity.workKey(name, author));
      if (!book) {
        // 有一边没留作者时，只在书架上同名的书恰好一本才认作同一本。
        const sameTitle = byTitle.get(name) || [];
        if (sameTitle.length === 1 && (!author || !ReadWorkIdentity.text(sameTitle[0].author, fold))) {
          book = sameTitle[0];
        }
      }
      record.bookUrl = book?.bookUrl ||
        `android-history://${encodeURIComponent(record.name)}/${encodeURIComponent(record.author)}`;
      await db.restoreAndroidReadStats(record, record.name, record.author);
      if (book) {
        const lastRead = Math.max(AppDataBackupService.numberValue(book.getVariable('lastReadTime'), 0),
          record.lastReadAt);
        book.putVariable('readStarted', 'true');
        book.putVariable('lastReadTime', String(lastRead));
        await db.updateBook(book);
      }
    }
    return records.length;
  }

  private static async importAndroidBookGroups(db: AppDatabase, root: string,
    result: AppDataBackupImportResult): Promise<AndroidBookGroupMapping> {
    const mapping = new AndroidBookGroupMapping();
    const existing = await db.getCustomBookGroups();
    await AppDataBackupService.forEachAndroidJsonArray(root,
      AppDataBackupService.ANDROID_BOOK_GROUP_FILE, AppDataBackupService.ANDROID_MAX_DATA_BYTES,
      async (raw: Record<string, Object>, _index: number, _offset: number, _total: number): Promise<void> => {
        const legacyId = AppDataBackupService.numberValue(raw['groupId'], 0);
        const name = AppDataBackupService.stringValue(raw['groupName']).trim();
        if (legacyId <= 0 || !name) return;
        if (!mapping.legacyIds.includes(legacyId)) mapping.legacyIds.push(legacyId);
        let created = false;
        let target = existing.find((item: BookGroup): boolean => item.groupName === name) || null;
        if (!target) {
          target = await db.addBookGroup(name);
          if (target) {
            existing.push(target);
            created = true;
          }
        }
        if (!target) return;
        const resolved = target as BookGroup;
        if (created) {
          resolved.order = AppDataBackupService.numberValue(raw['order'], resolved.order);
          resolved.show = raw['show'] !== false;
          resolved.enableRefresh = raw['enableRefresh'] !== false;
          await db.restoreBookGroup(resolved);
        }
        mapping.localIds.set(legacyId, resolved.groupId);
        result.bookGroups++;
      });
    mapping.legacyIds.sort((left: number, right: number): number => left - right);
    return mapping;
  }

  private static async importAndroidHttpTts(context: Context, root: string): Promise<number> {
    const path = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_HTTP_TTS_FILE);
    if (!path) return 0;
    const incoming: HttpTTS[] = [];
    await AppDataBackupService.forEachAndroidJsonArray(root, AppDataBackupService.ANDROID_HTTP_TTS_FILE,
      AppDataBackupService.ANDROID_MAX_DATA_BYTES,
      async (raw: Record<string, Object>, _index: number, _offset: number, _total: number): Promise<void> => {
        const voice = AppDataBackupService.convertAndroidHttpTts(raw);
        if (voice.name && voice.url) incoming.push(voice);
      });
    if (incoming.length === 0) return 0;
    const settings = await TtsSettingsStore.load(context);
    const merged = AppDataBackupService.parseHttpTtsArray(settings.customVoices);
    for (const voice of incoming) {
      let targetIndex = merged.findIndex((item: HttpTTS): boolean =>
        (item.id === voice.id && (item.url || '') === (voice.url || '')) ||
        ((item.name || '') === (voice.name || '') && (item.url || '') === (voice.url || '')));
      if (targetIndex < 0 && merged.some((item: HttpTTS): boolean => item.id === voice.id)) {
        let nextId = Math.max(Date.now(), voice.id + 1);
        while (merged.some((item: HttpTTS): boolean => item.id === nextId)) nextId++;
        voice.id = nextId;
      }
      targetIndex = merged.findIndex((item: HttpTTS): boolean => item.id === voice.id ||
        ((item.name || '') === (voice.name || '') && (item.url || '') === (voice.url || '')));
      if (targetIndex >= 0) merged[targetIndex] = voice;
      else merged.push(voice);
    }
    settings.customVoices = JSON.stringify(merged);
    await TtsSettingsStore.save(context, settings);
    return incoming.length;
  }

  private static async importAndroidReplaceRules(context: Context, root: string): Promise<number> {
    const path = await AppDataBackupService.findFile(root, AppDataBackupService.ANDROID_REPLACE_RULE_FILE);
    if (!path) return 0;
    const incoming: ReaderReplaceRule[] = [];
    await AppDataBackupService.forEachAndroidJsonArray(root, AppDataBackupService.ANDROID_REPLACE_RULE_FILE,
      AppDataBackupService.ANDROID_MAX_DATA_BYTES,
      async (raw: Record<string, Object>, index: number, _offset: number, _total: number): Promise<void> => {
        const rule = AppDataBackupService.convertAndroidReplaceRule(raw, index);
        if (rule.pattern) incoming.push(rule);
      });
    if (incoming.length === 0) return 0;
    const merged = await ReaderReplaceRuleStore.load(context, true);
    for (const rule of incoming) {
      let targetIndex = merged.findIndex((item: ReaderReplaceRule): boolean => item.id === rule.id ||
        (item.name === rule.name && item.pattern === rule.pattern && item.scope === rule.scope));
      if (targetIndex >= 0) merged[targetIndex] = rule;
      else merged.push(rule);
    }
    await ReaderReplaceRuleStore.save(context, merged);
    return incoming.length;
  }

  static hasCategory(manifest: AppDataBackupManifest, category: string): boolean {
    return (manifest.categories || []).includes(category);
  }

  private static convertAndroidBookSource(raw: Record<string, Object>): BookSource {
    const source = new BookSource();
    source.bookSourceUrl = AppDataBackupService.stringValue(raw['bookSourceUrl']);
    source.bookSourceName = AppDataBackupService.stringValue(raw['bookSourceName']);
    source.bookSourceType = AppDataBackupService.numberValue(raw['bookSourceType'], 0);
    source.bookSourceGroup = AppDataBackupService.stringValue(raw['bookSourceGroup']);
    source.bookSourceComment = AppDataBackupService.stringValue(raw['bookSourceComment']);
    source.loginUrl = AppDataBackupService.stringValue(raw['loginUrl']);
    source.loginUi = AppDataBackupService.stringValue(raw['loginUi']);
    source.loginCheckJs = AppDataBackupService.stringValue(raw['loginCheckJs']);
    source.loginHeader = AppDataBackupService.stringValue(raw['loginHeader']);
    source.loginInfo = AppDataBackupService.stringValue(raw['loginInfo']);
    // Android 书源的可运行字段已经逐项转换并存入专用列。保留完整原始对象会让同一份
    // 规则在数据库中至少保存两次；面对上万书源时，后续列表/同步会产生很高的内存峰值。
    // rawSourceJson 只用于书源管理页的回导出，那里会从专用列重建已支持的字段，因此不在
    // 跨端导入时重复保存未知字段。
    source.rawSourceJson = '';
    source.bookUrlPattern = AppDataBackupService.stringValue(raw['bookUrlPattern']);
    source.searchUrl = AppDataBackupService.stringValue(raw['searchUrl']);
    source.exploreUrl = AppDataBackupService.stringValue(raw['exploreUrl']);
    source.jsLib = AppDataBackupService.stringValue(raw['jsLib']);
    source.header = AppDataBackupService.stringValue(raw['header']);
    source.variableComment = AppDataBackupService.stringValue(raw['variableComment']);
    source.variable = AppDataBackupService.stringValue(raw['variable']);
    source.lastUpdateTime = AppDataBackupService.numberValue(raw['lastUpdateTime'], Date.now());
    source.respondTime = AppDataBackupService.numberValue(raw['respondTime'], 180000);
    source.customOrder = AppDataBackupService.numberValue(raw['customOrder'], 0);
    source.customButton = raw['customButton'] === true;
    source.eventListener = raw['eventListener'] === true;
    source.isPinned = raw['isPinned'] === true;
    source.enabled = raw['enabled'] !== false;
    source.enabledExplore = raw['enabledExplore'] !== false;
    source.isLocked = raw['isLocked'] === true || raw['locked'] === true;
    source.weight = AppDataBackupService.numberValue(raw['weight'], 0);
    source.concurrentRate = AppDataBackupService.stringValue(raw['concurrentRate']);
    source.enabledCookieJar = raw['enabledCookieJar'] !== false;
    source.bookListRule = AppDataBackupService.convertAndroidBookListRule(
      raw['ruleBookList'] || raw['bookListRule']);
    source.searchRule = AppDataBackupService.convertAndroidSearchRule(
      raw['ruleSearch'] || raw['searchRule']);
    source.exploreRule = AppDataBackupService.convertAndroidExploreRule(
      raw['ruleExplore'] || raw['exploreRule']);
    source.bookInfoRule = AppDataBackupService.convertAndroidBookInfoRule(
      raw['ruleBookInfo'] || raw['bookInfoRule']);
    source.tocRule = AppDataBackupService.convertAndroidTocRule(raw['ruleToc'] || raw['tocRule']);
    source.contentRule = AppDataBackupService.convertAndroidContentRule(
      raw['ruleContent'] || raw['contentRule']);
    return source;
  }

  private static convertAndroidBookListRule(value: Object | undefined): BookListRule {
    const raw = AppDataBackupService.ruleRecord(value);
    const rule = new BookListRule();
    if (!raw) return rule;
    rule.bookList = AppDataBackupService.ruleString(raw, 'bookList');
    rule.name = AppDataBackupService.ruleString(raw, 'name');
    rule.author = AppDataBackupService.ruleString(raw, 'author');
    rule.coverUrl = AppDataBackupService.ruleString(raw, 'coverUrl');
    rule.intro = AppDataBackupService.ruleString(raw, 'intro', 'desc');
    rule.kind = AppDataBackupService.ruleString(raw, 'kind');
    rule.status = AppDataBackupService.ruleString(raw, 'status');
    rule.lastChapter = AppDataBackupService.ruleString(raw, 'lastChapter', 'lastchapter');
    rule.bookUrl = AppDataBackupService.ruleString(raw, 'bookUrl', 'bookurl');
    rule.wordCount = AppDataBackupService.ruleString(raw, 'wordCount', 'wordcount');
    rule.updateTime = AppDataBackupService.ruleString(raw, 'updateTime', 'updatetime');
    return rule;
  }

  private static convertAndroidSearchRule(value: Object | undefined): SearchRule {
    const raw = AppDataBackupService.ruleRecord(value);
    const rule = new SearchRule();
    if (!raw) return rule;
    rule.bookList = AppDataBackupService.ruleString(raw, 'bookList');
    rule.name = AppDataBackupService.ruleString(raw, 'name');
    rule.author = AppDataBackupService.ruleString(raw, 'author');
    rule.coverUrl = AppDataBackupService.ruleString(raw, 'coverUrl');
    rule.intro = AppDataBackupService.ruleString(raw, 'intro', 'desc');
    rule.kind = AppDataBackupService.ruleString(raw, 'kind');
    rule.status = AppDataBackupService.ruleString(raw, 'status');
    rule.lastChapter = AppDataBackupService.ruleString(raw, 'lastChapter', 'lastchapter');
    rule.bookUrl = AppDataBackupService.ruleString(raw, 'bookUrl', 'bookurl');
    rule.wordCount = AppDataBackupService.ruleString(raw, 'wordCount', 'wordcount');
    rule.updateTime = AppDataBackupService.ruleString(raw, 'updateTime', 'updatetime');
    return rule;
  }

  private static convertAndroidExploreRule(value: Object | undefined): ExploreRule {
    const raw = AppDataBackupService.ruleRecord(value);
    const rule = new ExploreRule();
    if (!raw) return rule;
    rule.bookList = AppDataBackupService.ruleString(raw, 'bookList');
    rule.name = AppDataBackupService.ruleString(raw, 'name');
    rule.author = AppDataBackupService.ruleString(raw, 'author');
    rule.coverUrl = AppDataBackupService.ruleString(raw, 'coverUrl');
    rule.intro = AppDataBackupService.ruleString(raw, 'intro', 'desc');
    rule.kind = AppDataBackupService.ruleString(raw, 'kind');
    rule.status = AppDataBackupService.ruleString(raw, 'status');
    rule.lastChapter = AppDataBackupService.ruleString(raw, 'lastChapter', 'lastchapter');
    rule.bookUrl = AppDataBackupService.ruleString(raw, 'bookUrl', 'bookurl');
    rule.wordCount = AppDataBackupService.ruleString(raw, 'wordCount', 'wordcount');
    rule.updateTime = AppDataBackupService.ruleString(raw, 'updateTime', 'updatetime');
    return rule;
  }

  private static convertAndroidBookInfoRule(value: Object | undefined): BookInfoRule {
    const raw = AppDataBackupService.ruleRecord(value);
    const rule = new BookInfoRule();
    if (!raw) return rule;
    rule.init = AppDataBackupService.ruleString(raw, 'init');
    rule.name = AppDataBackupService.ruleString(raw, 'name');
    rule.author = AppDataBackupService.ruleString(raw, 'author');
    rule.coverUrl = AppDataBackupService.ruleString(raw, 'coverUrl');
    rule.intro = AppDataBackupService.ruleString(raw, 'intro', 'desc');
    rule.kind = AppDataBackupService.ruleString(raw, 'kind');
    rule.status = AppDataBackupService.ruleString(raw, 'status');
    rule.lastChapter = AppDataBackupService.ruleString(raw, 'lastChapter', 'lastchapter');
    rule.wordCount = AppDataBackupService.ruleString(raw, 'wordCount', 'wordcount');
    rule.updateTime = AppDataBackupService.ruleString(raw, 'updateTime', 'updatetime');
    rule.tocUrl = AppDataBackupService.ruleString(raw, 'tocUrl', 'tocurl');
    return rule;
  }

  private static convertAndroidTocRule(value: Object | undefined): TocRule {
    const raw = AppDataBackupService.ruleRecord(value);
    const rule = new TocRule();
    if (!raw) return rule;
    rule.chapterList = AppDataBackupService.ruleString(raw, 'chapterList', 'chapterlist');
    rule.chapterName = AppDataBackupService.ruleString(raw, 'chapterName', 'chaptername');
    rule.chapterUrl = AppDataBackupService.ruleString(raw, 'chapterUrl', 'chapterurl');
    rule.nextTocUrl = AppDataBackupService.ruleString(raw, 'nextTocUrl', 'nexttocurl');
    rule.isVip = AppDataBackupService.ruleString(raw, 'isVip', 'isvip');
    rule.isPay = AppDataBackupService.ruleString(raw, 'isPay', 'ispay');
    rule.updateTime = AppDataBackupService.ruleString(raw, 'updateTime', 'updatetime');
    rule.chapterListAddition = AppDataBackupService.ruleString(raw, 'chapterListAddition');
    return rule;
  }

  private static convertAndroidContentRule(value: Object | undefined): ContentRule {
    const raw = AppDataBackupService.ruleRecord(value);
    const rule = new ContentRule();
    if (!raw) return rule;
    rule.content = AppDataBackupService.ruleString(raw, 'content');
    rule.title = AppDataBackupService.ruleString(raw, 'title');
    rule.images = AppDataBackupService.ruleString(raw, 'images');
    rule.nextContentUrl = AppDataBackupService.ruleString(raw, 'nextContentUrl', 'nextcontenturl');
    rule.replaceRegex = AppDataBackupService.ruleString(raw, 'replaceRegex', 'replaceregex');
    rule.imageDecode = AppDataBackupService.ruleString(raw, 'imageDecode', 'imagedecode');
    rule.imageStyle = AppDataBackupService.ruleString(raw, 'imageStyle', 'imagestyle');
    rule.payAction = AppDataBackupService.ruleString(raw, 'payAction', 'payaction');
    rule.callBackJs = AppDataBackupService.ruleString(raw, 'callBackJs', 'callbackjs');
    return rule;
  }

  private static convertAndroidBook(raw: Record<string, Object>, mapping: AndroidBookGroupMapping): Book {
    const book = new Book();
    book.bookUrl = AppDataBackupService.limitedStringValue(raw['bookUrl'], 16384);
    book.tocUrl = AppDataBackupService.limitedStringValue(raw['tocUrl'], 16384);
    book.origin = AppDataBackupService.limitedStringValue(raw['origin'], 4096);
    book.originName = AppDataBackupService.limitedStringValue(raw['originName'], 512);
    book.name = AppDataBackupService.limitedStringValue(raw['name'], 1024);
    book.author = AppDataBackupService.limitedStringValue(raw['author'], 1024);
    book.kind = AppDataBackupService.limitedStringValue(raw['kind'], 4096);
    book.status = AppDataBackupService.limitedStringValue(raw['status'], 4096);
    book.customTag = AppDataBackupService.limitedStringValue(raw['customTag'], 4096);
    book.coverUrl = AppDataBackupService.androidPortableCover(
      AppDataBackupService.limitedStringValue(raw['coverUrl'], 16384));
    book.customCoverUrl = AppDataBackupService.androidPortableCover(
      AppDataBackupService.limitedStringValue(raw['customCoverUrl'], 16384));
    book.intro = AppDataBackupService.limitedStringValue(raw['intro'], 65536);
    book.customIntro = AppDataBackupService.limitedStringValue(raw['customIntro'], 65536);
    book.charset = AppDataBackupService.limitedStringValue(raw['charset'], 128);
    // Remote type bits match Legado; keep them, including TEXT=8 used by this backup.
    book.type = Math.max(0, AppDataBackupService.numberValue(raw['type'], 0));
    book.group = AppDataBackupService.mapAndroidBookGroup(
      AppDataBackupService.numberValue(raw['group'], 0), mapping);
    book.isPinned = raw['isPinned'] === true;
    book.latestChapterTitle = AppDataBackupService.stringValue(raw['latestChapterTitle']);
    book.updateTime = AppDataBackupService.stringValue(raw['updateTime']);
    book.latestChapterTime = AppDataBackupService.numberValue(raw['latestChapterTime'], 0);
    book.lastCheckTime = AppDataBackupService.numberValue(raw['lastCheckTime'], 0);
    book.lastCheckCount = AppDataBackupService.numberValue(raw['lastCheckCount'], 0);
    book.totalChapterNum = Math.max(0, AppDataBackupService.numberValue(raw['totalChapterNum'], 0));
    book.durChapterTitle = AppDataBackupService.stringValue(raw['durChapterTitle']);
    book.durChapterIndex = Math.max(0, AppDataBackupService.numberValue(raw['durChapterIndex'], 0));
    book.durChapterPos = Math.max(0, AppDataBackupService.numberValue(raw['durChapterPos'], 0));
    book.durChapterTime = Math.max(0, AppDataBackupService.numberValue(raw['durChapterTime'], 0));
    book.wordCount = AppDataBackupService.stringValue(raw['wordCount']);
    book.canUpdate = raw['canUpdate'] !== false;
    book.order = AppDataBackupService.numberValue(raw['order'], 0);
    book.originOrder = AppDataBackupService.numberValue(raw['originOrder'], 0);
    const androidVariable = AppDataBackupService.stringValue(raw['variable']);
    const variables: Record<string, string> = {};
    if (androidVariable.length <= 65536) {
      const rawVariables = AppDataBackupService.parseRecord(androidVariable || '{}');
      if (rawVariables) {
        for (const key of AppDataBackupService.PROGRESS_VARIABLE_KEYS) {
          const value = rawVariables[key];
          if (key === 'readStarted') {
            if (value === true || value === 1 || value === 'true' || value === '1') variables[key] = 'true';
          } else {
            const numeric = AppDataBackupService.numberValue(value, -1);
            if (numeric >= 0) variables[key] = String(numeric);
          }
        }
      }
    }
    // Android 备份中的 variable 是开放式运行时容器，可能夹带目录或正文缓存；Harmony
    // 只需要其中少量跨端阅读状态，避免把不兼容的大块缓存带进启动必读的 books 表。
    book.replaceVariable(JSON.stringify(variables));
    if (book.durChapterIndex > 0 || book.durChapterPos > 0 || book.durChapterTitle) {
      book.putVariable('readStarted', 'true');
      if (book.durChapterTime > 0) book.putVariable('lastReadTime', String(book.durChapterTime));
      // Android Book.durChapterPos is the first visible character, while Harmony stores a page
      // index there. Restore text through the reader's character anchor after repagination.
      if (book.type === 0 || ((book.type & 8) !== 0 && (book.type & (32 | 64)) === 0)) {
        book.putVariable('readProgressCharOffsetV2', String(book.durChapterPos));
        book.putVariable('readProgressCharOffsetChapterV2', String(book.durChapterIndex));
        book.durChapterPos = 0;
      }
    }
    const readConfig = raw['readConfig'];
    if (readConfig && typeof readConfig === 'object' && !Array.isArray(readConfig)) {
      book.readConfig = AppDataBackupService.convertAndroidReadConfig(readConfig as Record<string, Object>);
    }
    // 从 Android 阅读导入的是已有的书：按它原来的替换开关记下本书状态（缺省为开），不当新书默认关闭。
    book.readConfig = ReaderReplaceBookState.withLegacyState(book.readConfig);
    book.syncTime = AppDataBackupService.numberValue(raw['syncTime'], 0);
    return book;
  }

  private static isAndroidLocalBook(raw: Record<string, Object>): boolean {
    const origin = AppDataBackupService.stringValue(raw['origin']).trim().toLowerCase();
    return origin === 'loc_book' || origin === 'local';
  }

  private static convertAndroidReadConfig(raw: Record<string, Object>): ReadConfig {
    const config = new ReadConfig();
    config.reverseToc = raw['reverseToc'] === true;
    config.pageAnim = AppDataBackupService.numberValue(raw['pageAnim'], 0);
    config.reSegment = raw['reSegment'] === true;
    config.imageStyle = AppDataBackupService.limitedStringValue(raw['imageStyle'], 64) || 'DEFAULT';
    config.useReplaceRule = raw['useReplaceRule'] !== false;
    config.delTag = AppDataBackupService.numberValue(raw['delTag'], 0);
    config.ttsEngine = AppDataBackupService.limitedStringValue(raw['ttsEngine'], 256);
    config.splitLongChapter = raw['splitLongChapter'] !== false;
    config.readSimulating = raw['readSimulating'] === true;
    config.startDate = AppDataBackupService.limitedStringValue(raw['startDate'], 64);
    config.startChapter = AppDataBackupService.numberValue(raw['startChapter'], 0);
    config.dailyChapters = AppDataBackupService.numberValue(raw['dailyChapters'], 3);
    return config;
  }

  private static mapAndroidBookGroup(legacyGroup: number, mapping: AndroidBookGroupMapping): number {
    if (legacyGroup <= 0) return 0;
    const exact = mapping.localIds.get(legacyGroup);
    if (exact !== undefined) return exact;
    for (const legacyId of mapping.legacyIds) {
      if ((legacyGroup & legacyId) === legacyId) {
        const localId = mapping.localIds.get(legacyId);
        if (localId !== undefined) return localId;
      }
    }
    return 0;
  }

  private static convertAndroidHttpTts(raw: Record<string, Object>): HttpTTS {
    const voice = new HttpTTS();
    const rawId = AppDataBackupService.numberValue(raw['id'], 0);
    voice.id = rawId > 0 ? rawId : Date.now();
    voice.name = AppDataBackupService.stringValue(raw['name']);
    voice.url = AppDataBackupService.stringValue(raw['url']);
    voice.contentType = AppDataBackupService.stringValue(raw['contentType']);
    voice.concurrentRate = AppDataBackupService.stringValue(raw['concurrentRate']);
    voice.loginUrl = AppDataBackupService.stringValue(raw['loginUrl']);
    voice.loginUi = AppDataBackupService.stringValue(raw['loginUi']);
    voice.loginCheckJs = AppDataBackupService.stringValue(raw['loginCheckJs']);
    voice.header = AppDataBackupService.stringValue(raw['header']);
    voice.jsLib = AppDataBackupService.stringValue(raw['jsLib']);
    voice.jsEngine = AppDataBackupService.stringValue(raw['jsEngine']) || voice.jsLib;
    voice.enabledCookieJar = raw['enabledCookieJar'] === true ||
      AppDataBackupService.stringValue(raw['enabledCookieJar']) === 'true';
    voice.customOrder = AppDataBackupService.numberValue(raw['customOrder'], 0);
    voice.lastUpdateTime = AppDataBackupService.numberValue(raw['lastUpdateTime'], 0);
    voice.enabled = raw['enabled'] !== false && AppDataBackupService.stringValue(raw['enabled']) !== 'false';
    voice.speedMode = AppDataBackupService.stringValue(raw['speedMode']).trim().toLowerCase();
    return voice;
  }

  private static parseHttpTtsArray(raw: string): HttpTTS[] {
    const result: HttpTTS[] = [];
    if (!(raw || '').trim()) return result;
    try {
      const parsed = JSON.parse(raw) as Object;
      const values = Array.isArray(parsed) ? parsed as Object[] : [parsed];
      for (const value of values) {
        if (!value || typeof value !== 'object' || Array.isArray(value)) continue;
        const voice = AppDataBackupService.convertAndroidHttpTts(value as Record<string, Object>);
        if (voice.name && voice.url) result.push(voice);
      }
    } catch (_) {}
    return result;
  }

  private static convertAndroidReplaceRule(raw: Record<string, Object>, index: number): ReaderReplaceRule {
    const rule = new ReaderReplaceRule();
    const rawId = AppDataBackupService.numberValue(raw['id'], 0);
    rule.id = rawId > 0 ? rawId : Date.now() + index;
    rule.name = AppDataBackupService.stringValue(raw['name']);
    rule.group = AppDataBackupService.stringValue(raw['group']) || '默认';
    rule.pattern = AppDataBackupService.stringValue(raw['pattern']);
    rule.replacement = AppDataBackupService.stringValue(raw['replacement']);
    rule.applyToTitle = raw['scopeTitle'] === undefined ? true : raw['scopeTitle'] === true;
    rule.applyToContent = raw['scopeContent'] === undefined ? true : raw['scopeContent'] === true;
    rule.isRegex = raw['isRegex'] !== false;
    rule.scope = AppDataBackupService.stringValue(raw['scope']);
    rule.excludeScope = AppDataBackupService.stringValue(raw['excludeScope']);
    rule.timeoutMs = AppDataBackupService.numberValue(
      raw['timeoutMillisecond'] || raw['timeoutMs'], 3000);
    rule.enabled = raw['isEnabled'] !== false && raw['enabled'] !== false;
    return rule;
  }

  private static parseRecord(raw: string): Record<string, Object> | null {
    try {
      return AppDataBackupService.ruleRecord(JSON.parse(raw) as Object);
    } catch (_) {
      return null;
    }
  }

  private static ruleRecord(value: Object | undefined): Record<string, Object> | null {
    if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
    return value as Record<string, Object>;
  }

  private static ruleString(raw: Record<string, Object>, key: string, fallbackKey: string = ''): string {
    const value = raw[key] === undefined && fallbackKey ? raw[fallbackKey] : raw[key];
    return AppDataBackupService.stringValue(value);
  }

  private static stringValue(value: Object | undefined): string {
    if (value === undefined || value === null) return '';
    if (typeof value === 'string') return value;
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    try { return JSON.stringify(value); } catch (_) { return ''; }
  }

  private static limitedStringValue(value: Object | undefined, maxLength: number): string {
    const text = AppDataBackupService.stringValue(value);
    return text.length <= maxLength ? text : text.substring(0, maxLength);
  }

  private static numberValue(value: Object | undefined, fallback: number): number {
    if (typeof value !== 'number' && typeof value !== 'string') return fallback;
    if (typeof value === 'string' && !value.trim()) return fallback;
    const parsed = Math.round(Number(value));
    return Number.isSafeInteger(parsed) ? parsed : fallback;
  }

  private static async forEachAndroidJsonArray(root: string, fileName: string, maxBytes: number,
    handler: (item: Record<string, Object>, index: number, offset: number, total: number) => Promise<void>):
    Promise<number> {
    const path = await AppDataBackupService.findFile(root, fileName);
    if (!path) return 0;
    const stat = await fs.stat(path);
    if (stat.size <= 0) return 0;
    if (stat.size > maxBytes) throw new Error(`${fileName} 过大，无法安全导入`);
    const reader = new AndroidBackupJsonReader(fileName);
    const decoder = util.TextDecoder.create('utf-8');
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    let offset = 0;
    let count = 0;
    try {
      const buffer = new ArrayBuffer(64 * 1024);
      while (offset < stat.size) {
        const length = await fs.read(file.fd, buffer, {
          offset, length: Math.min(buffer.byteLength, stat.size - offset)
        });
        if (length <= 0) throw new Error(`${fileName} 未完整读取`);
        offset += length;
        const chunk = decoder.decodeWithStream(new Uint8Array(buffer, 0, length), { stream: offset < stat.size });
        for (const item of reader.append(chunk)) {
          await handler(item, count++, offset, stat.size);
        }
        // Native async file IO does not guarantee that ArkUI gets a rendering turn.
        await new Promise<void>((resolve): void => { setTimeout(resolve, 0); });
      }
      reader.finish();
      return count;
    } finally {
      await fs.close(file);
    }
  }

  private static async restoreBookWithoutUnexpectedProgress(db: AppDatabase, book: Book,
    importProgress: boolean): Promise<void> {
    if (!importProgress) {
      const existing = await db.getBook(book.bookUrl);
      AppDataBackupService.stripProgressVariables(book);
      if (existing) {
        book.durChapterTitle = existing.durChapterTitle;
        book.durChapterIndex = existing.durChapterIndex;
        book.durChapterPos = existing.durChapterPos;
        book.durChapterTime = existing.durChapterTime;
        AppDataBackupService.applyProgressVariables(book, AppDataBackupService.progressVariables(existing));
      } else {
        book.durChapterTitle = '';
        book.durChapterIndex = 0;
        book.durChapterPos = 0;
        book.durChapterTime = 0;
      }
    }
    await db.restoreBook(book);
  }

  private static hydrateBook(raw: Book, oldRoot: string, newRoot: string): Book {
    const book = new Book();
    book.bookUrl = raw.bookUrl || '';
    book.tocUrl = raw.tocUrl || '';
    book.origin = raw.origin || 'local';
    book.originName = raw.originName || '';
    book.name = raw.name || '';
    book.author = raw.author || '';
    book.kind = raw.kind || '';
    book.status = raw.status || '';
    book.customTag = raw.customTag || '';
    book.coverUrl = AppDataBackupService.replaceRoot(raw.coverUrl || '', oldRoot, newRoot);
    book.customCoverUrl = AppDataBackupService.replaceRoot(raw.customCoverUrl || '', oldRoot, newRoot);
    book.intro = raw.intro || '';
    book.customIntro = raw.customIntro || '';
    book.charset = raw.charset || '';
    book.type = raw.type || 0;
    book.group = raw.group || 0;
    book.isPinned = raw.isPinned === true;
    book.isPrivate = raw.isPrivate === true;
    book.latestChapterTitle = raw.latestChapterTitle || '';
    book.updateTime = raw.updateTime || '';
    book.latestChapterTime = raw.latestChapterTime || 0;
    book.confirmedChapterUpdateTime = Number.isFinite(raw.confirmedChapterUpdateTime) ?
      Math.max(0, raw.confirmedChapterUpdateTime) : 0;
    book.lastCheckTime = raw.lastCheckTime || 0;
    book.lastCheckCount = raw.lastCheckCount || 0;
    book.totalChapterNum = raw.totalChapterNum || 0;
    book.durChapterTitle = raw.durChapterTitle || '';
    book.durChapterIndex = raw.durChapterIndex || 0;
    book.durChapterPos = raw.durChapterPos || 0;
    book.durChapterTime = raw.durChapterTime || 0;
    book.wordCount = raw.wordCount || '';
    book.canUpdate = raw.canUpdate !== false;
    book.order = raw.order || 0;
    book.originOrder = raw.originOrder || 0;
    book.replaceVariable(AppDataBackupService.replaceRoot(raw.variable || '{}', oldRoot, newRoot));
    if (raw.readConfig) {
      book.readConfig = JSON.parse(JSON.stringify(raw.readConfig)) as ReadConfig;
    }
    // 旧版备份里的书没有本书替换净化状态，都是当时在执行替换净化的已有书。
    book.readConfig = ReaderReplaceBookState.withLegacyState(book.readConfig);
    book.syncTime = raw.syncTime || 0;
    return book;
  }

  private static async readPreferenceStore(context: Context, storeName: string): Promise<string> {
    const store = await preferences.getPreferences(context, storeName);
    return JSON.stringify(await store.getAll());
  }

  private static sanitizeBookSource(source: BookSource): BookSource {
    const value = JSON.parse(JSON.stringify(source)) as BookSource;
    // Source definitions contain legitimate script identifiers such as `${token}` and URL
    // parameters named token/password. Generic text redaction corrupts those programs. Only
    // remove user-specific runtime credentials; keep imported definitions and unknown fields.
    value.loginHeader = '';
    value.loginInfo = '';
    value.rawSourceJson = AppDataBackupService.sanitizeRawBookSourceJson(value.rawSourceJson || '');
    return value;
  }

  private static sanitizeRawBookSourceJson(raw: string): string {
    if (!(raw || '').trim()) return '';
    try {
      const parsed = JSON.parse(raw) as Record<string, Object>;
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return raw;
      const clean: Record<string, Object> = {};
      for (const key of Object.keys(parsed)) {
        if (key !== 'loginHeader' && key !== 'loginInfo') clean[key] = parsed[key];
      }
      return JSON.stringify(clean);
    } catch (_) {
      return raw;
    }
  }

  private static sanitizeBook(source: Book): Book {
    const book = JSON.parse(JSON.stringify(source)) as Book;
    book.variable = AppDataBackupService.sanitizeStructuredText(book.variable || '{}');
    return book;
  }

  private static sanitizeStructuredText(raw: string): string {
    const value = (raw || '').trim();
    if (!value) return raw || '';
    try {
      const parsed = JSON.parse(value) as Object;
      return JSON.stringify(AppDataBackupService.sanitizeValue(parsed));
    } catch (_) {
      return AppDataBackupService.redactSensitiveText(raw);
    }
  }

  private static sanitizeValue(value: Object): Object {
    if (typeof value === 'string') {
      const text = value.trim();
      if ((text.startsWith('{') && text.endsWith('}')) ||
        (text.startsWith('[') && text.endsWith(']'))) {
        try {
          return JSON.stringify(AppDataBackupService.sanitizeValue(JSON.parse(text) as Object));
        } catch (_) {}
      }
      return AppDataBackupService.redactSensitiveText(value);
    }
    if (Array.isArray(value)) {
      const result: Object[] = [];
      for (const item of value as Object[]) result.push(AppDataBackupService.sanitizeValue(item));
      return result;
    }
    if (value !== null && typeof value === 'object') {
      const source = value as Record<string, Object>;
      const result: Record<string, Object> = {};
      for (const key of Object.keys(source)) {
        // This is a user preference, not a stored credential (OPDS/WebDAV).
        if (key === 'rememberPassword' && typeof source[key] === 'boolean') {
          result[key] = source[key];
          continue;
        }
        result[key] = AppDataBackupService.isSensitiveKey(key) ? '' :
          AppDataBackupService.sanitizeValue(source[key]);
      }
      return result;
    }
    return value;
  }

  private static isSensitiveKey(key: string): boolean {
    const normalized = (key || '').toLowerCase().replace(/[_\-\s]/g, '');
    return normalized.includes('cookie') ||
      normalized.includes('密码') ||
      normalized.includes('password') ||
      normalized.includes('passwd') ||
      normalized.includes('credential') ||
      normalized === 'pwd' ||
      normalized.includes('token') ||
      normalized.includes('authorization') ||
      normalized.includes('loginheader') ||
      normalized.includes('secret') ||
      normalized.includes('apikey') ||
      normalized.includes('accesskey') ||
      normalized.includes('sessionid');
  }

  private static redactSensitiveText(raw: string): string {
    return (raw || '')
      .replace(/(^|\r?\n)\s*(cookie|authorization|proxy-authorization|x-api-key|x-access-token)\s*:[^\r\n]*/gi,
        '$1')
      .replace(/([?&](?:access_?token|refresh_?token|token|password|passwd|pwd|api_?key|secret|session_?id)=)[^&#\s"'\\]+/gi,
        '$1[removed]')
      .replace(/((?:cookie|authorization|access_?token|refresh_?token|token|password|passwd|pwd|api_?key|secret)\s*[:=]\s*["'])[^"'\r\n]*(["'])/gi,
        '$1[removed]$2');
  }

  private static async restorePreferenceStore(context: Context, storeName: string, raw: string,
    oldRoot: string): Promise<void> {
    const store = await preferences.getPreferences(context, storeName);
    const values = JSON.parse(AppDataBackupService.replaceRoot(raw || '{}', oldRoot, context.filesDir)) as
      Record<string, preferences.ValueType>;
    await store.clear();
    for (const key of Object.keys(values)) {
      await store.put(key, values[key]);
    }
    await store.flush();
  }

  // Font family IDs contain a hash of the full path. Rebase both files and all
  // references (global, theme profiles, title/body and regex rules) together.
  private static restoreFontReferences(stores: Record<string, string>, oldRoot: string,
    newRoot: string): Record<string, string> {
    const restored: Record<string, string> = {};
    const families = new Map<string, string>();
    for (const name of Object.keys(stores)) {
      if (!AppDataBackupService.SETTINGS_STORES.includes(name)) continue;
      restored[name] = AppDataBackupService.replaceRoot(stores[name], oldRoot, newRoot);
      if (name === 'reader_settings') {
        AppDataBackupService.collectFontFamilies(JSON.parse(restored[name]) as Object, families);
      }
    }
    for (const name of Object.keys(restored)) {
      restored[name] = JSON.stringify(AppDataBackupService.remapFontFamilies(
        JSON.parse(restored[name]) as Object, families));
    }
    return restored;
  }

  private static collectFontFamilies(value: Object, families: Map<string, string>): void {
    if (typeof value === 'string') {
      try {
        const parsed = JSON.parse(value) as Object;
        if (parsed !== null && typeof parsed === 'object') {
          AppDataBackupService.collectFontFamilies(parsed, families);
        }
      } catch (_) {}
    } else if (Array.isArray(value)) {
      for (const item of value as Object[]) AppDataBackupService.collectFontFamilies(item, families);
    } else if (value !== null && typeof value === 'object') {
      const record = value as Record<string, Object>;
      AppDataBackupService.collectFontFamily(record, 'familyName', 'filePath', families);
      AppDataBackupService.collectFontFamily(record, 'fontFamily', 'fontFilePath', families);
      AppDataBackupService.collectFontFamily(record, 'readerFontFamily', 'readerFontFilePath', families);
      for (const key of Object.keys(record)) AppDataBackupService.collectFontFamilies(record[key], families);
    }
  }

  private static collectFontFamily(record: Record<string, Object>, familyKey: string, pathKey: string,
    families: Map<string, string>): void {
    const family = record[familyKey];
    const path = record[pathKey];
    if (typeof family === 'string' && family && typeof path === 'string' && path) {
      families.set(family, ReaderFontHelper.stableFontFamily(path));
    }
  }

  private static remapFontFamilies(value: Object, families: Map<string, string>): Object {
    if (typeof value === 'string') {
      const family = families.get(value);
      if (family) return family;
      try {
        const parsed = JSON.parse(value) as Object;
        if (parsed !== null && typeof parsed === 'object') {
          return JSON.stringify(AppDataBackupService.remapFontFamilies(parsed, families));
        }
      } catch (_) {}
      return value;
    }
    if (Array.isArray(value)) {
      return (value as Object[]).map((item: Object): Object =>
        AppDataBackupService.remapFontFamilies(item, families));
    }
    if (value !== null && typeof value === 'object') {
      const record = value as Record<string, Object>;
      const result: Record<string, Object> = {};
      for (const key of Object.keys(record)) {
        result[key] = AppDataBackupService.remapFontFamilies(record[key], families);
      }
      return result;
    }
    return value;
  }

  private static replaceRoot(value: string, oldRoot: string, newRoot: string): string {
    if (!value || !oldRoot || oldRoot === newRoot) return value;
    return value.split(oldRoot).join(newRoot);
  }

  private static progressVariables(book: Book): string {
    const values: Record<string, string> = {};
    for (const key of AppDataBackupService.PROGRESS_VARIABLE_KEYS) {
      const value = book.getVariable(key);
      if (value) values[key] = value;
    }
    return JSON.stringify(values);
  }

  private static applyProgressVariables(book: Book, raw: string): void {
    let values: Record<string, string> = {};
    try {
      values = JSON.parse(raw || '{}') as Record<string, string>;
    } catch (_) {
      return;
    }
    for (const key of AppDataBackupService.PROGRESS_VARIABLE_KEYS) {
      const value = values[key];
      if (value !== undefined) book.putVariable(key, `${value}`);
    }
  }

  private static stripProgressVariables(book: Book): void {
    let source: Record<string, string> = {};
    try {
      source = JSON.parse(book.variable || '{}') as Record<string, string>;
    } catch (_) {
      source = {};
    }
    const clean: Record<string, string> = {};
    for (const key of Object.keys(source)) {
      if (!AppDataBackupService.PROGRESS_VARIABLE_KEYS.includes(key)) clean[key] = source[key];
    }
    book.replaceVariable(JSON.stringify(clean));
  }

  private static reportProgress(onProgress: (BackupProgressCallback) | undefined,
    message: string, percent: number, detail?: string): void {
    if (onProgress) onProgress(message, Math.max(0, Math.min(100, percent)), detail);
  }

  private static async ensureEnoughTempSpace(context: Context, selection: AppDataBackupSelection,
    allBooks: Book[]): Promise<void> {
    let sourceBytes = 0;
    const countedPaths: string[] = [];
    if (selection.localBooks) {
      for (const book of allBooks) {
        if (!LocalBookService.isLocalBook(book)) continue;
        const path = book.getVariable('localFilePath');
        if (!path || countedPaths.includes(path) || !AppDataBackupService.exists(path)) continue;
        countedPaths.push(path);
        sourceBytes += await AppDataBackupService.pathSize(path);
      }
    }
    if (selection.settings) {
      for (const dirName of AppDataBackupService.ASSET_DIRS) {
        const path = `${context.filesDir}/${dirName}`;
        if (AppDataBackupService.exists(path)) sourceBytes += await AppDataBackupService.pathSize(path);
      }
    }

    const reserve = 32 * 1024 * 1024;
    const minimum = 64 * 1024 * 1024;
    const required = Math.max(minimum, Math.ceil(sourceBytes * 2.25) + reserve);
    let free = 0;
    try {
      free = await statfs.getFreeSize(context.tempDir);
    } catch (error) {
      console.warn('读取备份临时空间失败，将继续备份:', error);
      return;
    }
    if (free < required) {
      throw new Error(`存储空间不足：预计需要 ${AppDataBackupService.formatBytes(required)} 临时空间，` +
        `当前可用 ${AppDataBackupService.formatBytes(free)}`);
    }
  }

  private static async pathSize(path: string): Promise<number> {
    const stat = await fs.stat(path);
    if (!stat.isDirectory()) return stat.size;
    let size = 0;
    const names = await fs.listFile(path);
    for (const name of names) size += await AppDataBackupService.pathSize(`${path}/${name}`);
    return size;
  }

  private static formatBytes(bytes: number): string {
    if (bytes >= 1024 * 1024 * 1024) return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)} GB`;
    return `${Math.max(1, Math.ceil(bytes / (1024 * 1024)))} MB`;
  }

  private static async copyDirectory(source: string, target: string): Promise<void> {
    await AppDataBackupService.ensureDir(target);
    const names = await fs.listFile(source);
    for (const name of names) {
      const sourcePath = `${source}/${name}`;
      const targetPath = `${target}/${name}`;
      const stat = await fs.stat(sourcePath);
      if (stat.isDirectory()) {
        await AppDataBackupService.copyDirectory(sourcePath, targetPath);
      } else {
        await AppDataBackupService.copyFile(sourcePath, targetPath);
      }
    }
  }

  private static async copyFile(source: string, target: string): Promise<void> {
    await AppDataBackupService.ensureDir(AppDataBackupService.parentPath(target));
    let sourceFile: fs.File | null = null;
    let targetFile: fs.File | null = null;
    try {
      sourceFile = await fs.open(source, fs.OpenMode.READ_ONLY);
      targetFile = await fs.open(target,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      await fs.copyFile(sourceFile.fd, targetFile.fd);
    } finally {
      if (sourceFile) {
        try { await fs.close(sourceFile); } catch (_) {}
      }
      if (targetFile) {
        try { await fs.close(targetFile); } catch (_) {}
      }
    }
  }

  private static async removeDirectory(path: string): Promise<void> {
    if (!AppDataBackupService.exists(path)) return;
    const names = await fs.listFile(path);
    for (const name of names) {
      const child = `${path}/${name}`;
      const stat = await fs.stat(child);
      if (stat.isDirectory()) {
        await AppDataBackupService.removeDirectory(child);
      } else {
        await AppDataBackupService.removeFile(child);
      }
    }
    try { await fs.rmdir(path); } catch (_) {}
  }

  private static async removeFile(path: string): Promise<void> {
    try {
      if (AppDataBackupService.exists(path)) await fs.unlink(path);
    } catch (_) {}
  }

  private static async writeText(path: string, value: string): Promise<void> {
    const bytes = new util.TextEncoder().encodeInto(value);
    const file = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      await fs.write(file.fd, bytes.buffer, { offset: 0, length: bytes.byteLength });
    } finally {
      await fs.close(file);
    }
  }

  private static async readText(path: string): Promise<string> {
    const stat = await fs.stat(path);
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const buffer = new ArrayBuffer(stat.size);
      await fs.read(file.fd, buffer, { offset: 0, length: stat.size });
      return util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(buffer), { stream: false });
    } finally {
      await fs.close(file);
    }
  }

  private static async findFile(root: string, fileName: string): Promise<string> {
    const names = await fs.listFile(root);
    for (const name of names) {
      const path = `${root}/${name}`;
      const stat = await fs.stat(path);
      if (stat.isDirectory()) {
        const nested = await AppDataBackupService.findFile(path, fileName);
        if (nested) return nested;
      } else if (name === fileName) {
        return path;
      }
    }
    return '';
  }

  private static async ensureDir(path: string): Promise<void> {
    try {
      await fs.mkdir(path, true);
    } catch (error) {
      // Already existing is fine; any other failure surfaces at the first write, this only records the cause.
      if (!AppDataBackupService.exists(path)) console.warn('创建备份目录失败:', (error as Error).message);
    }
  }

  private static parentPath(path: string): string {
    const normalized = path.replace(/\\/g, '/');
    const index = normalized.lastIndexOf('/');
    return index > 0 ? normalized.substring(0, index) : normalized;
  }

  private static exists(path: string): boolean {
    try { return fs.accessSync(path); } catch (_) { return false; }
  }

  private static hashText(value: string): number {
    let hash = 0;
    for (let i = 0; i < value.length; i++) hash = (hash * 31 + value.charCodeAt(i)) | 0;
    return hash;
  }
}
