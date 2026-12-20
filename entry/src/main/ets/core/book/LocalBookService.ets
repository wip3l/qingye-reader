import { Context } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import { fileUri } from '../../platform/FileUri';
import picker from '@ohos.file.picker';
import deviceInfo from '@ohos.deviceInfo';
import util from '@ohos.util';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import zlib from '@ohos.zlib';
import xml from '@ohos.xml';
import { appDb } from '../../model/data/AppDatabase';
import { Book, BookChapter } from '@legado/sourceengine';
import { ReaderImageMarker } from './ReaderImageMarker';
import { LocalChapterContentLoader } from './LocalChapterContentLoader';
import { EpubChapterPlanner, EpubPlannedChapter, EpubTocEntry } from './EpubChapterPlanner';
import { EpubHtmlConverter } from './EpubHtmlConverter';
import { EpubSpineFile } from './EpubSpinePlanner';
import { EpubSpinePlanTask } from '../concurrency/EpubSpinePlanTask';
import { LocalBookContentFill } from './LocalBookContentFill';
import { EpubTextOffsetMap } from './EpubTextOffsetMap';
import { MobiImportTask } from '../concurrency/MobiImportTask';
import { PdfBookService } from './pdf/PdfBookService';
import { ComicArchiveChapter, ComicArchiveContent, LocalArchiveImport } from './LocalArchiveImport';
import { TxtTocResolvedRule, TxtTocRules } from './TxtTocRules';
import { TxtChapterBatch } from './TxtFileScan';
import { TxtChapterScanner } from './TxtChapterScanner';
import { TxtScanTask } from '../concurrency/TxtScanTask';
import { FileHashTask } from '../concurrency/FileHashTask';
import { TxtTocRuleStore } from '../../utils/TxtTocRuleStore';
import { ReadBookEngine } from './ReadBookEngine';
import { LocalParserProgress, LocalParserProgressHub } from './LocalParserProgress';
import { copyFile, saveDocuments, selectDocuments } from '../../platform/Files';
import { bookOrbitFileKey, opdsIdentityHref } from '../../opds/OpdsModels';


export class LocalBookExportResult {
  savedCount: number = 0;
  failedNames: string[] = [];
}

export class LocalBookFile {
  uri: string = '';
  name: string = '';
  /** uri 是另起名字的临时文件时（WLAN 传书）：原文件名，按它取书名和作者；为空时从 uri 取。 */
  sourceName: string = '';
  /** 同上：书的身份地址，决定书架地址和阅读页显示的文件名；为空时用 uri。 */
  identity: string = '';
  addedAt: number = 0;
}

export class LocalBookScanResult {
  discovered: number = 0;
  imported: number = 0;
  failed: number = 0;
  failures: string[] = [];
  /** Files whose content is already on the shelf; nothing was imported for them. */
  duplicates: string[] = [];
  /** 这次新加上书架的书（不含已在书架的重复文件），书架用它把新书放进当前分组、标出新书。 */
  importedUrls: string[] = [];
}

class LocalImportOutcome {
  book: Book;
  duplicate: boolean;

  constructor(book: Book, duplicate: boolean) {
    this.book = book;
    this.duplicate = duplicate;
  }
}

class LocalChapterData {
  title: string = '';
  /** contentExact 为假时为空：导入只分章，正文到阅读时转换或由后台补齐（LocalBookContentFill）。 */
  content: string = '';
  contentExact: boolean = true;
  sourcePath: string = '';
  variable: string = '';
  imageOnly: boolean = false;
}

class XmlNodeData {
  name: string = '';
  text: string = '';
  attributes: Record<string, string> = {};
  children: XmlNodeData[] = [];
}

class EpubManifestItem {
  id: string = '';
  href: string = '';
  mediaType: string = '';
  properties: string = '';
}

class EpubPackageData {
  title: string = '';
  author: string = '';
  coverPath: string = '';
  extractRoot: string = '';
  chapters: LocalChapterData[] = [];
  planned: EpubPlannedChapter[] = [];
  isComic: boolean = false;
}

class LocalDuplicateCheck {
  /** 书架上内容相同的书；没有时为 null。 */
  book: Book | null = null;
  /** 算过的源文件指纹（有一样大的书才算），空串表示没算。 */
  sourceHash: string = '';
}

class LocalBookMetadata {
  title: string = '';
  author: string = '';
}

class DecodedLocalText {
  text: string = '';
  charset: string = 'utf-8';
}

class LocalTxtImportResult {
  chapterCount: number = 0;
  latestTitle: string = '';
  intro: string = '';
  /** 不到 TxtTocRules.SHORT_CHAPTER_CHARS 字的章节数。 */
  shortCount: number = 0;
  /** 每章正文在全书里的起始字符位置。 */
  chapterStarts: number[] = [];
  chapterTitles: string[] = [];
}

export class TxtTocPreviewItem {
  title: string = '';
  length: number = 0;
}

/** 用某条规则试分章的结果，不写数据库。 */
export class TxtTocPreview {
  chapterCount: number = 0;
  totalChars: number = 0;
  shortCount: number = 0;
  /** 是否一个标题都没认出来（整本书只能按长度自动分段）。 */
  noTitleMatched: boolean = false;
  items: TxtTocPreviewItem[] = [];
}

export class LocalBookService {
  static readonly ORIGIN: string = 'local';
  static readonly TYPE_TXT: number = 1;
  static readonly TYPE_EPUB: number = 2;
  static readonly TYPE_PDF: number = 4;
  static readonly LOCAL_CONTENT_HASH_KEY: string = 'localContentHash';
  static readonly EPUB_IMAGE_MARKER_PREFIX: string = ReaderImageMarker.PREFIX;
  static readonly EPUB_IMAGE_MARKER_SUFFIX: string = ReaderImageMarker.SUFFIX;

  // 11：「第X卷」等卷标题认成分卷，没有正文的卷标题不再单独成章。
  private static readonly TXT_PARSER_VERSION: string = '11';
  // 10 / 2：注释编号换成可点的注释标记。11：音频的封面图、视频的海报当插图显示。12 / 3：书内链接换成可点的跳转标记。13：卷首页、人物卡等页面的 CSS 背景图当插图显示。
  // 14 / 4 / 2：按目录层级认出分卷，只有卷名的卷标题页不再单独成章。
  private static readonly EPUB_PARSER_VERSION: string = '14';
  private static readonly MOBI_PARSER_VERSION: string = '4';
  private static readonly CBZ_PARSER_VERSION: string = '1';
  private static readonly FB2_PARSER_VERSION: string = '2';

  /**
   * 可导入的本地书格式。MOBI、AZW3（KF8）、FB2、CBZ 解析后与 EPUB 一样按解压目录阅读，书籍类型同为 TYPE_EPUB。
   * AZW 是 MOBI 或 AZW3 的旧后缀，按内容分；FBZ 是压成 ZIP 的 FB2。
   * CBZ 即纯图片 ZIP；包里没有书只有图片的 .zip 也按 CBZ 导入。
   */
  static readonly SUPPORTED_FORMATS: string[] = ['txt', 'epub', 'mobi', 'azw3', 'azw', 'fb2', 'fbz', 'pdf', 'cbz'];
  static readonly UNSUPPORTED_FORMAT_MESSAGE: string = '仅支持 TXT、EPUB、MOBI、AZW3、FB2、PDF 和 CBZ 文件';
  /** 走 MOBI 解析流程（拆成 HTML 段再按 EPUB 分章）的格式。 */
  private static readonly MOBI_LIKE_FORMATS: string[] = ['mobi', 'azw3', 'azw', 'fb2', 'fbz'];
  private static readonly TXT_CHARSET_OVERRIDE_KEY: string = 'localCharsetOverride';
  private static readonly LOCAL_INTRO_TARGET_LENGTH: number = 96;
  /** 本书用的目录规则引用（见 TxtTocRules.ref），空串表示智能识别。 */
  static readonly TXT_TOC_RULE_KEY: string = 'localTocRule';
  /** 解析时所用规则的指纹（见 TxtTocRules.signature）：自定义规则或智能识别的版本；其他内置规则为空。 */
  static readonly TXT_TOC_RULE_SIGNATURE_KEY: string = 'localTocRuleSig';
  private static readonly TXT_TOC_SHORT_KEY: string = 'localTocShortChapters';
  private static readonly TXT_TOC_COUNT_KEY: string = 'localTocChapterCount';
  private static readonly TXT_TOC_HINT_DISMISSED_KEY: string = 'localTocHintDismissed';

  static isSupportedFormat(format: string): boolean {
    return LocalBookService.SUPPORTED_FORMATS.includes((format || '').toLowerCase());
  }

  static bookTypeForFormat(format: string): number {
    const value = (format || '').toLowerCase();
    if (value === 'pdf') return LocalBookService.TYPE_PDF;
    return value === 'epub' || value === 'cbz' || LocalBookService.MOBI_LIKE_FORMATS.includes(value) ?
      LocalBookService.TYPE_EPUB : LocalBookService.TYPE_TXT;
  }

  /** 本地书的格式；早期导入没有记录 localFormat 时按书籍类型推断。 */
  static formatOf(book: Book): string {
    return (book.getVariable('localFormat') ||
      (book.type === LocalBookService.TYPE_PDF ? 'pdf' : book.type === LocalBookService.TYPE_EPUB ? 'epub' : 'txt')).toLowerCase();
  }

  static isPdfBook(book: Book | null): boolean {
    return !!book && book.origin === LocalBookService.ORIGIN && LocalBookService.formatOf(book) === 'pdf';
  }

  /**
   * 书籍变量：这本 EPUB 用哪种排版打开。'1' 文件排版（原版 CSS，网页组件渲染），'0' 应用排版；
   * 空表示用户还没选过，按阅读设置“EPUB 使用文件排版”（默认开）决定。用户在阅读页切换后记住选择。
   */
  static readonly EPUB_ORIGINAL_LAYOUT_KEY: string = 'epubOriginalLayout';
  static readonly EPUB_LAYOUT_FILE: string = '1';
  static readonly EPUB_LAYOUT_APP: string = '0';

  /** 能用文件排版的书：本地 EPUB 的文字书（漫画仍走漫画阅读）。 */
  static canUseEpubOriginalLayout(book: Book | null): boolean {
    return !!book && book.origin === LocalBookService.ORIGIN && book.type === LocalBookService.TYPE_EPUB &&
      LocalBookService.formatOf(book) === 'epub' && book.getVariable('readerComicMode') !== '1' &&
      book.getVariable('readerComicManualMode') !== 'comic';
  }

  /**
   * 这本书单独选过排版就按它的选择；没选过按全局开关（AppStorage 'readerEpubFileLayout'，
   * 即 ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT，启动时载入，默认开）。
   */
  static usesEpubOriginalLayout(book: Book | null): boolean {
    if (!LocalBookService.canUseEpubOriginalLayout(book)) return false;
    const choice = book?.getVariable(LocalBookService.EPUB_ORIGINAL_LAYOUT_KEY);
    if (choice === LocalBookService.EPUB_LAYOUT_FILE) return true;
    if (choice === LocalBookService.EPUB_LAYOUT_APP) return false;
    return AppStorage.get<boolean>('readerEpubFileLayout') ?? true;
  }

  private static parserVersionFor(format: string): string {
    if (format === 'pdf') return PdfBookService.PARSER_VERSION;
    if (format === 'epub') return LocalBookService.EPUB_PARSER_VERSION;
    if (format === 'mobi' || format === 'azw3' || format === 'azw') return LocalBookService.MOBI_PARSER_VERSION;
    if (format === 'fb2' || format === 'fbz') return LocalBookService.FB2_PARSER_VERSION;
    if (format === 'cbz') return LocalBookService.CBZ_PARSER_VERSION;
    return LocalBookService.TXT_PARSER_VERSION;
  }

  static isLocalBook(book: Book): boolean {
    return book.origin === LocalBookService.ORIGIN;
  }

  static isWebDavBook(book: Book | null): boolean {
    return !!book && book.getVariable('storageKind') === 'webdav';
  }

  static isPhysicalLocalBook(book: Book): boolean {
    return LocalBookService.isLocalBook(book) && !LocalBookService.isWebDavBook(book);
  }

  // 移出书架：删除数据库记录（章节与正文缓存随 deleteBook 级联清理），
  // 并清理本地源文件与 EPUB 解压目录；远端书库（WebDAV/OPDS）文件不受影响。
  static async deleteBookWithFiles(context: Context, bookUrl: string): Promise<void> {
    const book = await appDb.getBook(bookUrl);
    // 删库在前：删书前票夹要从本地书文件里留一份封面。
    await appDb.deleteBook(bookUrl, 'remove_from_shelf');
    if (book) {
      const extractRoot = book.getVariable('localExtractRoot');
      if (extractRoot) LocalBookService.deleteLocalPath(context, extractRoot);
      const localPath = book.getVariable('localFilePath');
      if (localPath) LocalBookService.deleteLocalPath(context, localPath);
    }
  }

  static getTxtCharsetOverride(book: Book | null): string {
    if (!book || !LocalBookService.isLocalBook(book) || book.type !== LocalBookService.TYPE_TXT) return '';
    return LocalBookService.normalizeTxtCharset(book.getVariable(LocalBookService.TXT_CHARSET_OVERRIDE_KEY));
  }

  static async setTxtCharsetOverride(context: Context, book: Book, charset: string): Promise<void> {
    if (!LocalBookService.isLocalBook(book) || book.type !== LocalBookService.TYPE_TXT) {
      throw new Error('仅本地 TXT 书籍支持切换字符编码');
    }
    const requested = (charset || '').trim();
    const normalized = LocalBookService.normalizeTxtCharset(requested);
    if (requested && !normalized) {
      throw new Error(`不支持的字符编码：${requested}`);
    }
    if (normalized) {
      // Validate device support before deleting the existing parsed chapter cache.
      util.TextDecoder.create(normalized);
    }
    const localPath = book.getVariable('localFilePath');
    if (!localPath || !LocalBookService.exists(localPath)) {
      throw new Error('本地 TXT 文件不存在，请重新导入');
    }
    await appDb.initWithContext(context);
    const previousOverride = book.getVariable(LocalBookService.TXT_CHARSET_OVERRIDE_KEY);
    const previousCharset = book.charset;
    book.putVariable(LocalBookService.TXT_CHARSET_OVERRIDE_KEY, normalized);
    book.putVariable('localParserVersion', 'importing');
    await appDb.updateBook(book);
    try {
      await LocalBookService.rebuildTxtBook(context, book, localPath);
    } catch (e) {
      book.putVariable(LocalBookService.TXT_CHARSET_OVERRIDE_KEY, previousOverride);
      book.charset = previousCharset;
      // Keep the parser marked stale so the next open repairs any partially rebuilt cache.
      book.putVariable('localParserVersion', 'importing');
      await appDb.updateBook(book);
      console.error('[LocalBookService] Failed to rebuild TXT with selected charset', e);
      throw new Error('TXT 字符编码重新解析失败');
    }
  }

  static isLocalTxtBook(book: Book | null): boolean {
    return !!book && LocalBookService.isLocalBook(book) && book.type === LocalBookService.TYPE_TXT;
  }

  static getTxtTocRuleRef(book: Book | null): string {
    if (!book || !LocalBookService.isLocalTxtBook(book)) return '';
    return book.getVariable(LocalBookService.TXT_TOC_RULE_KEY) || '';
  }

  /**
   * 这本书分章用的规则之后变了（自定义规则被改过或删掉、智能识别升级了认法）：
   * 目录还是旧规则切的，可以按现在的规则重新分章。
   */
  static async txtTocRuleOutdated(context: Context, book: Book | null): Promise<boolean> {
    if (!book || !LocalBookService.isLocalTxtBook(book)) return false;
    const parsedWith = book.getVariable(LocalBookService.TXT_TOC_RULE_SIGNATURE_KEY) || '';
    const resolved = await TxtTocRuleStore.resolve(context, LocalBookService.getTxtTocRuleRef(book));
    // 自定义规则的指纹从有规则起就记；智能识别以前不记，空串就是旧认法切的。
    if (!parsedWith && resolved.rule.id !== TxtTocRules.AUTO_ID) return false;
    return TxtTocRules.signature(resolved) !== parsedWith;
  }

  /**
   * 目录里短章太多、而用户还没为这本书选过规则时，提示可能把正文认成了标题。
   * 统计在解析时记下；从没按新版解析过的书不提示。
   */
  static shouldHintTxtToc(book: Book | null): boolean {
    if (!book || !LocalBookService.isLocalTxtBook(book)) return false;
    if (book.getVariable(LocalBookService.TXT_TOC_RULE_KEY) ||
      book.getVariable(LocalBookService.TXT_TOC_HINT_DISMISSED_KEY) === '1') return false;
    const shortCount = Number(book.getVariable(LocalBookService.TXT_TOC_SHORT_KEY));
    const count = Number(book.getVariable(LocalBookService.TXT_TOC_COUNT_KEY));
    return LocalBookService.looksOverSplit(shortCount, count);
  }

  static txtTocShortChapterCount(book: Book | null): number {
    const value = Number(book?.getVariable(LocalBookService.TXT_TOC_SHORT_KEY));
    return Number.isFinite(value) ? value : 0;
  }

  static looksOverSplit(shortCount: number, chapterCount: number): boolean {
    return Number.isFinite(shortCount) && Number.isFinite(chapterCount) && shortCount >= 10 &&
      shortCount >= chapterCount * 0.15;
  }

  static async dismissTxtTocHint(context: Context, book: Book): Promise<void> {
    await appDb.initWithContext(context);
    book.putVariable(LocalBookService.TXT_TOC_HINT_DISMISSED_KEY, '1');
    await appDb.updateBook(book);
  }

  /** 换用另一条目录规则并重新解析；阅读位置按全书字符位置换算到新章节上。失败时恢复原规则。 */
  static async setTxtTocRule(context: Context, book: Book, ref: string): Promise<void> {
    if (!LocalBookService.isLocalTxtBook(book)) throw new Error('仅本地 TXT 书籍支持目录规则');
    const localPath = book.getVariable('localFilePath');
    if (!localPath || !LocalBookService.exists(localPath)) {
      throw new Error('本地 TXT 文件不存在，请重新导入');
    }
    await appDb.initWithContext(context);
    const previousRef = book.getVariable(LocalBookService.TXT_TOC_RULE_KEY);
    // 明确选过规则（哪怕选回智能识别）就不再提示“可能切错了”。
    book.putVariable(LocalBookService.TXT_TOC_HINT_DISMISSED_KEY, '1');
    book.putVariable(LocalBookService.TXT_TOC_RULE_KEY, ref);
    book.putVariable('localParserVersion', 'importing');
    await appDb.updateBook(book);
    try {
      await LocalBookService.rebuildTxtBook(context, book, localPath, true);
    } catch (e) {
      book.putVariable(LocalBookService.TXT_TOC_RULE_KEY, previousRef);
      book.putVariable('localParserVersion', 'importing');
      await appDb.updateBook(book);
      console.error('[LocalBookService] Failed to rebuild TXT with selected toc rule', e);
      throw new Error('按新目录规则重新解析失败');
    }
  }

  /** 用某条规则试着分章，只统计不落库；sampleCount 是返回的开头章节数。 */
  static async previewTxtToc(context: Context, book: Book, ref: string,
    sampleCount: number = 5): Promise<TxtTocPreview> {
    return LocalBookService.previewTxtTocWithRule(book, await TxtTocRuleStore.resolve(context, ref), sampleCount);
  }

  /** 同 previewTxtToc，但直接给规则（编辑中还没保存的规则）。 */
  static async previewTxtTocWithRule(book: Book, resolved: TxtTocResolvedRule,
    sampleCount: number = 5): Promise<TxtTocPreview> {
    if (!LocalBookService.isLocalTxtBook(book)) throw new Error('仅本地 TXT 书籍支持目录规则');
    const localPath = book.getVariable('localFilePath');
    if (!localPath || !LocalBookService.exists(localPath)) {
      throw new Error('本地 TXT 文件不存在，请重新导入');
    }
    const charset = book.charset || LocalBookService.getTxtCharsetOverride(book) ||
      await LocalBookService.detectTextFileCharset(localPath);
    const scanned = await TxtScanTask.preview(localPath, charset, resolved, sampleCount);
    const preview = new TxtTocPreview();
    preview.chapterCount = scanned.chapterCount;
    preview.totalChars = scanned.totalChars;
    preview.shortCount = scanned.shortCount;
    preview.noTitleMatched = scanned.noTitleMatched;
    for (let i = 0; i < scanned.titles.length; i++) {
      const item = new TxtTocPreviewItem();
      item.title = scanned.titles[i];
      item.length = scanned.lengths[i] || 0;
      preview.items.push(item);
    }
    return preview;
  }

  static isEpubImageMarker(value: string): boolean {
    const text = (value || '').trim();
    return text.startsWith(LocalBookService.EPUB_IMAGE_MARKER_PREFIX) &&
      text.endsWith(LocalBookService.EPUB_IMAGE_MARKER_SUFFIX);
  }

  static hasEpubImageMarkers(value: string): boolean {
    return (value || '').indexOf(LocalBookService.EPUB_IMAGE_MARKER_PREFIX) >= 0;
  }

  static epubImagePathFromMarker(value: string): string {
    return ReaderImageMarker.parse(value).source;
  }

  static createReaderImageMarker(source: string): string {
    return ReaderImageMarker.create(source);
  }

  static stripEpubImageMarkers(value: string, preserveOffsets: boolean = false): string {
    const source = value || '';
    let result = '';
    let cursor = 0;
    while (cursor < source.length) {
      const start = source.indexOf(LocalBookService.EPUB_IMAGE_MARKER_PREFIX, cursor);
      if (start < 0) {
        result += source.substring(cursor);
        break;
      }
      result += source.substring(cursor, start);
      const suffix = source.indexOf(LocalBookService.EPUB_IMAGE_MARKER_SUFFIX,
        start + LocalBookService.EPUB_IMAGE_MARKER_PREFIX.length);
      if (suffix < 0) {
        // A damaged image marker is metadata, never prose. Remove only its current line when the suffix is
        // missing so TTS cannot read a URL/dimension such as "10x2", while preserving following paragraphs.
        const lineEnd = source.indexOf('\n', start + LocalBookService.EPUB_IMAGE_MARKER_PREFIX.length);
        const end = lineEnd >= 0 ? lineEnd : source.length;
        if (preserveOffsets) result += ' '.repeat(Math.max(0, end - start));
        cursor = Math.max(start + 1, end);
        continue;
      }
      const end = suffix + LocalBookService.EPUB_IMAGE_MARKER_SUFFIX.length;
      if (preserveOffsets) {
        result += ' '.repeat(end - start);
      }
      cursor = end;
    }
    return result;
  }

  static async chooseBookFiles(context: Context): Promise<LocalBookFile[]> {
    const options = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FILE;
    // API 20 及以前系统一次最多选 500 个；API 21 起不再限制（系统建议一次别超过 1 万个），放到 2000。
    options.maxSelectNumber = deviceInfo.sdkApiVersion >= 21 ? 2000 : 500;
    options.fileSuffixFilters = ['电子书|.txt,.epub,.mobi,.azw3,.azw,.fb2,.fbz,.pdf,.cbz,.zip'];
    const result = await selectDocuments(context, options);
    const paths: LocalBookFile[] = [];
    for (const uri of result) {
      if (!uri || paths.some((item: LocalBookFile) => item.uri === uri)) continue;
      const path = new LocalBookFile();
      path.uri = uri;
      path.name = LocalBookService.displayName(path.uri);
      path.addedAt = Date.now();
      paths.push(path);
    }
    return paths;
  }

  /** onProgress 在每个选中的文件开始导入前回报：已处理个数、总数、文件名（压缩包按一个文件算）。 */
  static async importSelectedFiles(context: Context, selected: LocalBookFile[],
    onProgress?: (done: number, total: number, name: string) => void): Promise<LocalBookScanResult> {
    const result = new LocalBookScanResult();
    await appDb.initWithContext(context);
    result.discovered = selected.length;
    for (let i = 0; i < selected.length; i++) {
      const path = selected[i];
      if (onProgress) onProgress(i, selected.length, path.name || LocalBookService.displayName(path.uri));
      if (LocalArchiveImport.isArchiveFormat(LocalBookService.extensionOf(path.uri))) {
        await LocalBookService.importArchive(context, path, result);
        continue;
      }
      try {
        const outcome = await LocalBookService.importLocalFile(context, path.uri, '', path.sourceName, path.identity);
        if (outcome.duplicate) {
          result.duplicates.push(`${path.name || LocalBookService.displayName(path.uri)}（书架中为《${outcome.book.name}》）`);
        } else {
          result.imported++;
          result.importedUrls.push(outcome.book.bookUrl);
        }
      } catch (e) {
        result.failed++;
        result.failures.push(`${path.name || LocalBookService.displayName(path.uri)}：${e instanceof Error ? e.message : '文件读取失败'}`);
        console.error('[LocalBook] import failed:', path.uri, e);
      }
    }
    return result;
  }

  /**
   * 压缩包按包里的每本书计数；包本身打不开时算一次失败。包里没有书只有图片时整包当一本漫画（CBZ）导入；
   * 书和图片都有时只导入书，图片多半是插图或封面。
   */
  private static async importArchive(context: Context, archive: LocalBookFile,
    result: LocalBookScanResult): Promise<void> {
    const archiveName = archive.name || LocalBookService.displayName(archive.uri);
    const workDir = `${context.cacheDir}/archive_import/${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
    try {
      const extracted = await LocalArchiveImport.extractBooks(archive.uri, workDir, LocalBookService.SUPPORTED_FORMATS);
      result.discovered += extracted.files.length + extracted.failures.length - 1;
      for (const failure of extracted.failures) {
        result.failed++;
        result.failures.push(`${archiveName}/${failure}`);
      }
      if (extracted.files.length === 0 && extracted.failures.length === 0) {
        if (extracted.imageCount > 0) {
          await LocalBookService.importComicArchive(context, archive, archiveName, result);
          return;
        }
        result.failed++;
        result.failures.push(`${archiveName}：压缩包内没有可导入的书籍`);
      }
      for (const file of extracted.files) {
        try {
          const outcome = await LocalBookService.importLocalFile(context, file.path, file.format, file.name,
            file.identity);
          if (outcome.duplicate) {
            result.duplicates.push(`${file.name}（书架中为《${outcome.book.name}》）`);
          } else {
            result.imported++;
            result.importedUrls.push(outcome.book.bookUrl);
          }
        } catch (e) {
          result.failed++;
          result.failures.push(`${archiveName}/${file.name}：${e instanceof Error ? e.message : '文件读取失败'}`);
          console.error('[LocalBook] archive entry import failed:', file.identity, e);
        }
      }
    } catch (e) {
      result.failed++;
      result.failures.push(`${archiveName}：${e instanceof Error ? e.message : '压缩包读取失败'}`);
      console.error('[LocalBook] archive import failed:', archive.uri, e);
    } finally {
      await LocalArchiveImport.removeWorkDirAsync(workDir);
    }
  }

  private static async importComicArchive(context: Context, archive: LocalBookFile, archiveName: string,
    result: LocalBookScanResult): Promise<void> {
    try {
      const outcome = await LocalBookService.importLocalFile(context, archive.uri, 'cbz', archiveName,
        archive.identity);
      if (outcome.duplicate) {
        result.duplicates.push(`${archiveName}（书架中为《${outcome.book.name}》）`);
      } else {
        result.imported++;
        result.importedUrls.push(outcome.book.bookUrl);
      }
    } catch (e) {
      result.failed++;
      result.failures.push(`${archiveName}：${e instanceof Error ? e.message : '压缩包读取失败'}`);
      console.error('[LocalBook] comic archive import failed:', archive.uri, e);
    }
  }

  static async importExternalBook(context: Context, sourceUri: string,
    formatHint: string = '', sourceName: string = ''): Promise<Book> {
    await appDb.initWithContext(context);
    const format = LocalBookService.isSupportedFormat(formatHint) ? formatHint.toLowerCase() :
      LocalBookService.extensionOf(sourceUri);
    if (!LocalBookService.isSupportedFormat(format)) {
      throw new Error(LocalBookService.UNSUPPORTED_FORMAT_MESSAGE);
    }
    return (await LocalBookService.importLocalFile(context, sourceUri, format, sourceName)).book;
  }

  /**
   * Importing the same file again through another path or as a copy reuses the shelf book with
   * identical content instead of adding a second one. Re-importing the same URI still refreshes it.
   */
  private static async importLocalFile(context: Context, sourceUri: string,
    formatHint: string = '', sourceName: string = '', identityUri: string = ''): Promise<LocalImportOutcome> {
    const extension = (formatHint || LocalBookService.extensionOf(sourceUri)).toLowerCase();
    if (!LocalBookService.isSupportedFormat(extension)) throw new Error(LocalBookService.UNSUPPORTED_FORMAT_MESSAGE);
    let contentHash = '';
    if (!await appDb.getBook(`local://${LocalBookService.hashText(identityUri || sourceUri)}`)) {
      const duplicate = await LocalBookService.findImportedDuplicate(sourceUri);
      if (duplicate.book) return new LocalImportOutcome(duplicate.book, true);
      contentHash = duplicate.sourceHash;
    }
    const book = await LocalBookService.importBook(context, sourceUri, extension, sourceName,
      '', '', '', '', 0, 0, null, '', contentHash, identityUri);
    return new LocalImportOutcome(book, false);
  }

  /**
   * 书架上内容相同的本地书。先比文件大小：没有一样大的就不必读整个源文件算指纹（多数导入都是这样），
   * 指纹改在复制进来之后和解析同时算（见 importBook）。有一样大的才算源文件指纹，候选书缺指纹的顺带补上。
   * 只看设备上导入的书；WebDAV/OPDS 的副本由各自的书库管理。
   */
  private static async findImportedDuplicate(sourceUri: string): Promise<LocalDuplicateCheck> {
    const result = new LocalDuplicateCheck();
    let size = -1;
    try {
      size = (await fs.stat(sourceUri)).size;
    } catch (e) {
      console.warn('[LocalBookService] Unable to stat import source:', e);
    }
    const books = await appDb.getAllBooks();
    const candidates = books.filter((book: Book): boolean => {
      if (!LocalBookService.isLocalBook(book) || book.getVariable('storageKind')) return false;
      const localSize = LocalBookService.fileSize(book.getVariable('localFilePath'));
      // 读不到源文件大小时退回原来的做法：和所有已有指纹的书比。
      return size >= 0 ? localSize === size :
        localSize >= 0 && !!book.getVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY);
    });
    if (candidates.length === 0) return result;
    try {
      result.sourceHash = await LocalBookService.hashFile(sourceUri);
    } catch (e) {
      console.warn('[LocalBookService] Unable to fingerprint import source:', e);
      return result;
    }
    for (const book of candidates) {
      let known = book.getVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY);
      if (!known) {
        known = await LocalBookService.ensureContentHash(book);
        if (known) await appDb.updateBook(book, false, 'backfill_local_content_hash');
      }
      if (known === result.sourceHash) {
        result.book = book;
        return result;
      }
    }
    return result;
  }

  /** 文件字节数；文件不存在或读不到时返回 -1。 */
  private static fileSize(path: string): number {
    if (!path) return -1;
    try {
      return fs.statSync(path).size;
    } catch (_) {
      return -1;
    }
  }

  /**
   * 把云端下载的本地书导入到既有书架行（云端占位书）：沿用其书架地址、分组和阅读进度，
   * 并清掉占位标记。
   */
  static async importCloudBook(context: Context, sourcePath: string, format: string, sourceName: string,
    bookUrl: string, clearVariables: string[] = []): Promise<Book> {
    if (!LocalBookService.isSupportedFormat(format)) throw new Error(LocalBookService.UNSUPPORTED_FORMAT_MESSAGE);
    await appDb.initWithContext(context);
    const previous = await appDb.getBook(bookUrl);
    const book = await LocalBookService.importBook(context, sourcePath, format, sourceName, bookUrl);
    if (previous) {
      book.group = previous.group;
      if (!book.author && previous.author) book.author = previous.author;
    }
    for (const key of clearVariables) book.putVariable(key, '');
    await appDb.updateBook(book, true, 'cloud_book_downloaded');
    return book;
  }

  static async importWebDavBook(context: Context, sourcePath: string, connectionId: string,
    remotePath: string, remoteName: string, format: string, etag: string,
    lastModified: number, remoteSize: number): Promise<Book> {
    if (!LocalBookService.isSupportedFormat(format)) throw new Error(LocalBookService.UNSUPPORTED_FORMAT_MESSAGE);
    const identity = LocalBookService.webDavBookUrl(connectionId, remotePath);
    return await LocalBookService.importBook(context, sourcePath, format, remoteName, identity,
      connectionId, remotePath, etag, lastModified, remoteSize);
  }

  static webDavBookUrl(connectionId: string, remotePath: string): string {
    return `${LocalBookService.webDavBookUrlPrefix(connectionId)}${LocalBookService.hashText(remotePath)}`;
  }

  /** 某个 WebDAV 连接下所有书的 bookUrl 共同前缀。 */
  static webDavBookUrlPrefix(connectionId: string): string {
    return `webdav://${connectionId}/`;
  }

  // BookOrbit 的书按“书库 + 文件编号”认，两种登录方式下到的同一个文件是同一本书；其他书库按获取链接认。
  static opdsBookUrl(serverId: string, acquisitionUrl: string): string {
    const identity = bookOrbitFileKey(acquisitionUrl) || opdsIdentityHref(acquisitionUrl);
    return `${LocalBookService.opdsBookUrlPrefix(serverId)}${LocalBookService.hashText(identity)}`;
  }

  /**
   * 判断一本 OPDS 书是否已在书架时要查的全部书架地址：现行的在前；
   * 后面是以前的算法存下的旧地址（按归一化后的链接、按原链接），那时下载的书存的是它们。
   */
  static opdsBookUrlCandidates(serverId: string, acquisitionUrl: string): string[] {
    const prefix = LocalBookService.opdsBookUrlPrefix(serverId);
    const urls: string[] = [LocalBookService.opdsBookUrl(serverId, acquisitionUrl)];
    for (const legacy of [opdsIdentityHref(acquisitionUrl), acquisitionUrl]) {
      const url = `${prefix}${LocalBookService.hashText(legacy)}`;
      if (urls.indexOf(url) < 0) urls.push(url);
    }
    return urls;
  }

  /** 某个 OPDS 书库下所有书的 bookUrl 共同前缀。 */
  static opdsBookUrlPrefix(serverId: string): string {
    return `opds://${serverId}/`;
  }

  static async importOpdsBook(context: Context, sourcePath: string, serverId: string,
    name: string, format: string, acquisitionUrl: string, remoteSize: number,
    documentHash: string = ''): Promise<Book> {
    if (!LocalBookService.isSupportedFormat(format)) throw new Error(LocalBookService.UNSUPPORTED_FORMAT_MESSAGE);
    // 重新下载一本按旧算法存过的书时沿用它原来的地址，免得书架上多出一本。
    let identity = LocalBookService.opdsBookUrl(serverId, acquisitionUrl);
    for (const candidate of LocalBookService.opdsBookUrlCandidates(serverId, acquisitionUrl)) {
      if (await appDb.getBook(candidate)) {
        identity = candidate;
        break;
      }
    }
    const storageVariables: Record<string, string> = {
      'storageKind': 'opds',
      'opdsServerId': serverId,
      'opdsAcquisitionUrl': acquisitionUrl,
      'opdsDownloadedAt': `${Date.now()}`
    };
    // 原文件的指纹，BookOrbit 进度同步靠它认书（见 BookOrbitProgressSync）。
    if (documentHash) storageVariables['opdsDocumentHash'] = documentHash;
    return await LocalBookService.importBook(context, sourcePath, format, name, identity,
      '', '', '', 0, 0, storageVariables, 'OPDS');
  }

  static sanitizeFileName(value: string): string {
    const cleaned = value.replace(/[\\/:*?"<>|\r\n\t]/g, ' ').replace(/\s+/g, ' ').trim();
    return cleaned || '未命名';
  }

  static async exportSourceFile(context: Context, book: Book): Promise<string> {
    const localPath = book.getVariable('localFilePath') || '';
    const format = (book.getVariable('localFormat') || 'txt').toLowerCase();
    if (!localPath || !LocalBookService.exists(localPath)) {
      throw new Error('源文件不存在或已被清理');
    }
    const author = book.author ? ` - ${book.author}` : '';
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [`${LocalBookService.sanitizeFileName(book.name + author)}.${format}`];
    const result = await saveDocuments(context, options);
    if (!result || result.length === 0) {
      return '';
    }
    await copyFile(fileUri.getUriFromPath(localPath), result[0]);
    return result[0];
  }

  /**
   * 批量导出源文件：和单本保存一样拉起保存选择器，由用户选择保存位置，一次存入全部文件。
   * 用户取消时返回 null。
   */
  static async exportSourceFiles(context: Context, books: Book[]): Promise<LocalBookExportResult | null> {
    const result = new LocalBookExportResult();
    const localPaths: string[] = [];
    const fileNames: string[] = [];
    const bookNames: string[] = [];
    for (const book of books) {
      const localPath = book.getVariable('localFilePath') || '';
      if (!localPath || !LocalBookService.exists(localPath)) {
        result.failedNames.push(book.name);
        continue;
      }
      const format = (book.getVariable('localFormat') || 'txt').toLowerCase();
      const author = book.author ? ` - ${book.author}` : '';
      const baseName = LocalBookService.sanitizeFileName(book.name + author);
      // 同名的书（同一本书的不同版本）要给出不同的文件名，否则会互相覆盖。
      let fileName = `${baseName}.${format}`;
      for (let index = 1; fileNames.includes(fileName); index++) {
        fileName = `${baseName} (${index}).${format}`;
      }
      localPaths.push(localPath);
      fileNames.push(fileName);
      bookNames.push(book.name);
    }
    if (fileNames.length === 0) {
      return result;
    }
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = fileNames;
    const savedUris = await saveDocuments(context, options);
    if (!savedUris || savedUris.length === 0) {
      return null;
    }
    for (let index = 0; index < localPaths.length; index++) {
      if (index >= savedUris.length) {
        result.failedNames.push(bookNames[index]);
        continue;
      }
      try {
        await copyFile(fileUri.getUriFromPath(localPaths[index]), savedUris[index]);
        result.savedCount++;
      } catch (e) {
        console.warn('导出本地书籍源文件失败:', bookNames[index], e);
        result.failedNames.push(bookNames[index]);
      }
    }
    return result;
  }

  /** 正在导入的书数；后台提前整理（LocalParserUpgrader）在导入时让开。 */
  private static activeImports: number = 0;

  static isImporting(): boolean {
    return LocalBookService.activeImports > 0;
  }

  private static async importBook(context: Context, sourceUri: string,
    formatHint: string = '', sourceName: string = '', bookUrlOverride: string = '',
    webDavConnectionId: string = '', webDavRemotePath: string = '', webDavETag: string = '',
    webDavLastModified: number = 0, webDavRemoteSize: number = 0,
    storageVariables: Record<string, string> | null = null,
    storageOriginName: string = '', knownContentHash: string = '', identityUri: string = ''): Promise<Book> {
    LocalBookService.activeImports++;
    try {
      return await LocalBookService.importBookNow(context, sourceUri, formatHint, sourceName, bookUrlOverride,
        webDavConnectionId, webDavRemotePath, webDavETag, webDavLastModified, webDavRemoteSize, storageVariables,
        storageOriginName, knownContentHash, identityUri);
    } finally {
      LocalBookService.activeImports--;
    }
  }

  private static async importBookNow(context: Context, sourceUri: string,
    formatHint: string, sourceName: string, bookUrlOverride: string,
    webDavConnectionId: string, webDavRemotePath: string, webDavETag: string,
    webDavLastModified: number, webDavRemoteSize: number,
    storageVariables: Record<string, string> | null,
    storageOriginName: string, knownContentHash: string, identityUri: string): Promise<Book> {
    const extension = (formatHint || LocalBookService.extensionOf(sourceUri)).toLowerCase();
    if (!LocalBookService.isSupportedFormat(extension)) throw new Error(LocalBookService.UNSUPPORTED_FORMAT_MESSAGE);
    // 压缩包里的书 sourceUri 是临时解压文件，身份另用“压缩包 URI#包内路径”。
    const identity = identityUri || sourceUri;
    const sourceId = LocalBookService.hashText(identity);
    const bookUrl = bookUrlOverride || `local://${sourceId}`;
    const id = bookUrlOverride ? LocalBookService.hashText(bookUrl) : sourceId;
    const sourceStat = await fs.stat(sourceUri);
    const oldBook = await appDb.getBook(bookUrl);
    if (extension === 'pdf') {
      if (oldBook && oldBook.getVariable('localParserVersion') === PdfBookService.PARSER_VERSION &&
        oldBook.getVariable('localSourceMtime') === `${sourceStat.mtime}` &&
        oldBook.getVariable('localSourceSize') === `${sourceStat.size}` &&
        LocalBookService.exists(oldBook.getVariable('localFilePath')) && PdfBookService.hasIndex(oldBook) &&
        await appDb.getBookChapterCount(bookUrl) === oldBook.totalChapterNum && oldBook.totalChapterNum > 0) return oldBook;
      const book = oldBook || new Book();
      book.bookUrl = bookUrl; book.tocUrl = bookUrl; book.origin = LocalBookService.ORIGIN;
      book.originName = storageOriginName || (webDavConnectionId ? 'WebDAV' : 'PDF');
      book.type = LocalBookService.TYPE_PDF; book.canUpdate = false;
      book.putVariable('localFormat', 'pdf'); book.putVariable('localSourceUri', identity);
      book.putVariable('localSourceMtime', `${sourceStat.mtime}`); book.putVariable('localSourceSize', `${sourceStat.size}`);
      book.putVariable('bookAddTime', book.getVariable('bookAddTime') || `${Date.now()}`);
      if (webDavConnectionId) {
        book.putVariable('storageKind', 'webdav'); book.putVariable('webdavConnectionId', webDavConnectionId);
        book.putVariable('webdavRemotePath', webDavRemotePath); book.putVariable('webdavETag', webDavETag);
        book.putVariable('webdavLastModified', `${Math.max(0, webDavLastModified)}`);
        book.putVariable('webdavRemoteSize', `${Math.max(0, webDavRemoteSize)}`);
        book.putVariable('webdavCachedAt', `${Date.now()}`);
      }
      if (storageVariables) for (const key of Object.keys(storageVariables)) book.putVariable(key, storageVariables[key]);
      const fallback = LocalBookService.parseFileNameMetadata(sourceName || sourceUri);
      return await PdfBookService.import(context, book, sourceUri, id,
        fallback.title || LocalBookService.fileStem(sourceName || sourceUri), fallback.author,
        (path: string): Promise<string> => knownContentHash ? Promise.resolve(knownContentHash) :
          LocalBookService.hashFile(path));
    }
    const oldChapterCount = oldBook ? await appDb.getBookChapterCount(bookUrl) : 0;
    const root = `${context.filesDir}/local_books`;
    LocalBookService.ensureDir(root);
    const localPath = `${root}/${id}.${extension}`;
    const oldParserVersion = oldBook?.getVariable('localParserVersion') || '';
    const parserIsCurrent = oldParserVersion === LocalBookService.parserVersionFor(extension);
    if (oldBook && parserIsCurrent &&
      oldBook.getVariable('localSourceMtime') === `${sourceStat.mtime}` &&
      oldBook.getVariable('localSourceSize') === `${sourceStat.size}` &&
      LocalBookService.exists(localPath) && oldChapterCount > 0) {
      if (!oldBook.getVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY)) {
        let contentHash = '';
        try {
          contentHash = await LocalBookService.hashFile(localPath);
        } catch (e) {
          console.warn('[LocalBookService] Unable to backfill local content hash:', e);
        }
        if (contentHash) {
          oldBook.putVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY, contentHash);
          await appDb.updateBook(oldBook, false, 'backfill_local_content_hash');
        }
      }
      return oldBook;
    }
    if (LocalBookService.exists(localPath)) {
      fs.unlinkSync(localPath);
    }
    const copySource = sourceUri.startsWith('/') ? fileUri.getUriFromPath(sourceUri) : sourceUri;
    await copyFile(copySource, fileUri.getUriFromPath(localPath));

    const book = oldBook || new Book();
    book.bookUrl = bookUrl;
    book.tocUrl = bookUrl;
    book.origin = LocalBookService.ORIGIN;
    book.originName = extension.toUpperCase();
    book.canUpdate = false;
    book.group = 0;
    book.type = LocalBookService.bookTypeForFormat(extension);
    book.putVariable('localSourceUri', identity);
    book.putVariable('localFilePath', localPath);
    book.putVariable('localFormat', extension);
    book.putVariable('localParserVersion', 'importing');
    book.putVariable('localSourceMtime', `${sourceStat.mtime}`);
    book.putVariable('localSourceSize', `${sourceStat.size}`);
    // 指纹用于去重和跨设备同步进度，在后台线程算，和下面的解析同时进行，解析完再记下。
    // 算不出来不影响导入（加密能力出问题等）。
    const contentHashTask: Promise<string> = knownContentHash ? Promise.resolve(knownContentHash) :
      LocalBookService.hashFile(localPath).catch((e: Error): string => {
        console.warn('[LocalBookService] Unable to fingerprint local book:', e);
        return '';
      });
    book.putVariable('bookAddTime', oldBook?.getVariable('bookAddTime') || `${Date.now()}`);
    if (webDavConnectionId) {
      book.originName = 'WebDAV';
      book.putVariable('storageKind', 'webdav');
      book.putVariable('webdavConnectionId', webDavConnectionId);
      book.putVariable('webdavRemotePath', webDavRemotePath);
      book.putVariable('webdavETag', webDavETag);
      book.putVariable('webdavLastModified', `${Math.max(0, webDavLastModified)}`);
      book.putVariable('webdavRemoteSize', `${Math.max(0, webDavRemoteSize)}`);
      book.putVariable('webdavCachedAt', `${Date.now()}`);
    }
    if (storageVariables) {
      const storageKeys: string[] = Object.keys(storageVariables);
      for (let i = 0; i < storageKeys.length; i++) {
        const key = storageKeys[i];
        book.putVariable(key, storageVariables[key]);
      }
      if (storageOriginName) book.originName = storageOriginName;
    }
    const metadataSource = sourceName || sourceUri;
    const fileMetadata = LocalBookService.parseFileNameMetadata(metadataSource);
    const hasCustomMetadata = book.getVariable('localMetadataCustomized') === '1';

    if (extension === 'txt') {
      book.name = hasCustomMetadata ? book.getVariable('localCustomName') :
        (fileMetadata.title || LocalBookService.fileStem(metadataSource));
      book.author = hasCustomMetadata ? book.getVariable('localCustomAuthor') : fileMetadata.author;
      book.coverUrl = '';
      book.putVariable('localExtractRoot', '');
      book.putVariable('localParserVersion', 'importing');
      if (!oldBook && !book.getVariable(LocalBookService.TXT_TOC_RULE_KEY)) {
        const tocSettings = await TxtTocRuleStore.load(context);
        if (tocSettings.defaultRuleRef) book.putVariable(LocalBookService.TXT_TOC_RULE_KEY, tocSettings.defaultRuleRef);
      }
      if (oldBook) {
        await appDb.updateBook(book);
      } else {
        await appDb.insertBook(book);
      }
      await LocalBookService.rebuildTxtBook(context, book, localPath);
      const txtHash = await contentHashTask;
      if (txtHash) {
        book.putVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY, txtHash);
        await appDb.updateBook(book);
      }
      return book;
    }

    let chapters: LocalChapterData[] = [];
    const epub = await LocalBookService.parsePackage(context, extension, localPath, id);
    const oldChapterPath = oldBook ? await LocalBookService.currentEpubChapterPath(book) : '';
    const oldChapterContent = oldBook ? await LocalBookService.currentEpubChapterContent(book) : '';
    const oldChapters = oldBook ? await LocalBookService.oldChapterList(book) : [];
    book.name = hasCustomMetadata ? book.getVariable('localCustomName') :
      (epub.title || fileMetadata.title || LocalBookService.fileStem(metadataSource));
    book.author = hasCustomMetadata ? book.getVariable('localCustomAuthor') : (epub.author || fileMetadata.author);
    book.coverUrl = epub.coverPath ? fileUri.getUriFromPath(epub.coverPath) : '';
    const oldExtractRoot = book.getVariable('localExtractRoot');
    book.putVariable('localExtractRoot', epub.extractRoot);
    // 解析版本等目录写好后再记，见下方。
    book.putVariable('localParserVersion', 'importing');
    book.putVariable('readerComicAutoDetected', epub.isComic ? '1' : '0');
    book.putVariable('readerComicMode', epub.isComic ? '1' : '0');
    chapters = epub.chapters;

    if (chapters.length === 0) {
      const chapter = new LocalChapterData();
      chapter.title = book.name || '正文';
      chapter.content = '暂无可阅读内容';
      chapters.push(chapter);
    }
    book.totalChapterNum = chapters.length;
    book.latestChapterTitle = chapters[chapters.length - 1].title;
    book.latestChapterTime = Date.now();
    book.intro = '';
    book.putVariable('localContentIntroVersion', '6');
    await LocalBookService.migrateEpubProgress(book, oldChapterPath, oldChapterContent, epub);

    if (oldBook) {
      await appDb.updateBook(book);
    } else {
      await appDb.insertBook(book);
    }
    await LocalBookService.persistEpubChapters(bookUrl, chapters);
    await LocalBookService.relocateEpubMarks(book, oldChapters, epub);
    book.putVariable('localParserVersion', LocalBookService.parserVersionFor(extension));
    const epubHash = await contentHashTask;
    if (epubHash) book.putVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY, epubHash);
    await appDb.updateBook(book);
    if (oldExtractRoot && oldExtractRoot !== epub.extractRoot) {
      LocalBookService.deleteLocalPath(context, oldExtractRoot);
    }
    LocalBookContentFill.schedule(bookUrl, true);
    return book;
  }

  static async ensureTxtParserCurrent(context: Context, book: Book): Promise<boolean> {
    if (!LocalBookService.isLocalBook(book) || book.type !== LocalBookService.TYPE_TXT ||
      book.getVariable('localParserVersion') === LocalBookService.TXT_PARSER_VERSION) {
      return false;
    }
    const localPath = book.getVariable('localFilePath');
    if (!localPath || !LocalBookService.exists(localPath)) {
      return false;
    }
    LocalParserProgressHub.begin(book.bookUrl);
    await appDb.initWithContext(context);
    book.putVariable('localParserVersion', 'importing');
    await appDb.updateBook(book);
    await LocalBookService.rebuildTxtBook(context, book, localPath);
    return true;
  }

  /**
   * 解析版本过期，或目录在库里是空的（旧版重建中途失败留下的），就按原文件重新解析；返回是否重建过。
   * 同一本书同时只重建一次：重建没完时退出再打开，后来的调用等同一个结果，不会两路交错写目录。
   */
  static ensureLocalParserCurrent(context: Context, book: Book): Promise<boolean> {
    if (!LocalBookService.isLocalBook(book)) return Promise.resolve(false);
    const running = LocalBookService.parserRebuilds.get(book.bookUrl);
    if (running) return running;
    const task = LocalBookService.ensureLocalParserCurrentOnce(context, book).finally((): void => {
      LocalBookService.parserRebuilds.delete(book.bookUrl);
      LocalParserProgressHub.end(book.bookUrl);
    });
    LocalBookService.parserRebuilds.set(book.bookUrl, task);
    return task;
  }

  private static parserRebuilds: Map<string, Promise<boolean>> = new Map();

  /**
   * 解析版本过期、需要按原文件重建目录的本地书（不查库里目录是否丢失）。PDF、WebDAV 与云端占位的书不算：
   * 它们的重建要联网或很重，留到打开时再做。后台提前整理（LocalParserUpgrader）按这个挑书。
   */
  static needsParserUpgrade(book: Book): boolean {
    if (!LocalBookService.isLocalBook(book) || LocalBookService.isPdfBook(book) ||
      LocalBookService.isWebDavBook(book)) {
      return false;
    }
    if (book.type !== LocalBookService.TYPE_TXT && book.type !== LocalBookService.TYPE_EPUB) return false;
    const version = book.getVariable('localParserVersion');
    const current = book.type === LocalBookService.TYPE_TXT ? LocalBookService.TXT_PARSER_VERSION :
      LocalBookService.parserVersionFor(LocalBookService.formatOf(book));
    if (version === current) return false;
    const localPath = book.getVariable('localFilePath');
    return !!localPath && LocalBookService.exists(localPath);
  }

  /**
   * 重建要好几秒，后台整理时用户可能正在书架上改这本书：分组、置顶、隐私、自定义封面这些以库里最新的为准，
   * 不让重建开始时读到的旧值整行写回去盖掉。
   */
  private static async adoptShelfEdits(book: Book): Promise<void> {
    try {
      const current = await appDb.getBook(book.bookUrl);
      if (!current) return;
      book.group = current.group;
      book.isPinned = current.isPinned;
      book.isPrivate = current.isPrivate;
      book.order = current.order;
      book.customCoverUrl = current.customCoverUrl;
      book.customIntro = current.customIntro;
      book.customTag = current.customTag;
      book.canUpdate = current.canUpdate;
      book.shelfModifiedTime = current.shelfModifiedTime;
    } catch (e) {
      console.warn('[LocalBookService] 读取书架上的最新改动失败:', e);
    }
  }

  /** 书记录说有章节、库里却一条目录都没有。 */
  private static async lostChapters(context: Context, book: Book): Promise<boolean> {
    if (book.totalChapterNum <= 0) return false;
    await appDb.initWithContext(context);
    return await appDb.getBookChapterCount(book.bookUrl) === 0;
  }

  private static async ensureLocalParserCurrentOnce(context: Context, book: Book): Promise<boolean> {
    if (LocalBookService.isPdfBook(book)) {
      const path = book.getVariable('localFilePath');
      if (!path || !LocalBookService.exists(path)) return false;
      if (book.getVariable('localParserVersion') === PdfBookService.PARSER_VERSION && PdfBookService.hasIndex(book) &&
        await appDb.getBookChapterCount(book.bookUrl) === book.totalChapterNum) return false;
      LocalParserProgressHub.begin(book.bookUrl);
      LocalParserProgressHub.report(book.bookUrl, LocalParserProgress.STEP_SPLIT);
      await PdfBookService.import(context, book, path, LocalBookService.hashText(book.bookUrl), book.name, book.author,
        (filePath: string): Promise<string> => LocalBookService.hashFile(filePath));
      return true;
    }
    if (book.type === LocalBookService.TYPE_TXT) {
      return await LocalBookService.ensureTxtParserCurrent(context, book);
    }
    if (book.type !== LocalBookService.TYPE_EPUB) return false;
    const localPath = book.getVariable('localFilePath');
    if (!localPath || !LocalBookService.exists(localPath)) return false;
    if (book.getVariable('localParserVersion') === LocalBookService.parserVersionFor(LocalBookService.formatOf(book)) &&
      !await LocalBookService.lostChapters(context, book)) {
      // 导入时只分了章：上次后台补正文没做完（进程被杀等）的，打开时接着补。
      LocalBookContentFill.schedule(book.bookUrl);
      return false;
    }
    LocalParserProgressHub.begin(book.bookUrl);
    await appDb.initWithContext(context);
    book.putVariable('localParserVersion', 'importing');
    await appDb.updateBook(book);
    await LocalBookService.rebuildEpubIndex(context, book, localPath);
    return true;
  }

  /** Ensures a local book has a device-independent content fingerprint. */
  static async ensureContentHash(book: Book): Promise<string> {
    if (!book || !LocalBookService.isLocalBook(book)) return '';
    const existing = book.getVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY).trim();
    if (existing) return existing;
    const localPath = book.getVariable('localFilePath');
    if (!localPath || !LocalBookService.exists(localPath)) return '';
    let contentHash = '';
    try {
      contentHash = await LocalBookService.hashFile(localPath);
    } catch (e) {
      console.warn('[LocalBookService] Unable to fingerprint local book:', e);
    }
    if (contentHash) book.putVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY, contentHash);
    return contentHash;
  }

  private static async rebuildEpubIndex(context: Context, book: Book, localPath: string): Promise<void> {
    const id = book.bookUrl.startsWith('local://') ? book.bookUrl.substring('local://'.length) :
      LocalBookService.hashText(localPath);
    const format = LocalBookService.formatOf(book);
    LocalParserProgressHub.report(book.bookUrl, LocalParserProgress.STEP_SPLIT);
    const epub = await LocalBookService.parsePackage(context, format, localPath, id);
    const oldChapterPath = await LocalBookService.currentEpubChapterPath(book);
    const oldChapterContent = await LocalBookService.currentEpubChapterContent(book);
    const oldChapters = await LocalBookService.oldChapterList(book);
    if (book.getVariable('localMetadataCustomized') === '1') {
      book.name = book.getVariable('localCustomName');
      book.author = book.getVariable('localCustomAuthor');
    } else {
      if (epub.title) book.name = epub.title;
      if (epub.author) book.author = epub.author;
    }
    book.coverUrl = epub.coverPath ? fileUri.getUriFromPath(epub.coverPath) : book.coverUrl;
    const oldExtractRoot = book.getVariable('localExtractRoot');
    book.putVariable('localExtractRoot', epub.extractRoot);
    book.putVariable('readerComicAutoDetected', epub.isComic ? '1' : '0');
    book.putVariable('readerComicMode', epub.isComic ? '1' : '0');

    const chapters = epub.chapters;

    if (chapters.length === 0) {
      const emptyChapter = new LocalChapterData();
      emptyChapter.title = book.name || '正文';
      emptyChapter.content = '暂无可阅读内容';
      chapters.push(emptyChapter);
    }
    book.totalChapterNum = chapters.length;
    book.latestChapterTitle = chapters[chapters.length - 1].title;
    book.latestChapterTime = Date.now();
    await LocalBookService.migrateEpubProgress(book, oldChapterPath, oldChapterContent, epub);
    // 先换目录、后记解析版本：中途失败时库里仍是“importing”，下次打开会重来，不会停在空目录上。
    LocalParserProgressHub.report(book.bookUrl, LocalParserProgress.STEP_WRITE, 0, 0, chapters.length);
    await LocalBookService.persistEpubChapters(book.bookUrl, chapters);
    LocalParserProgressHub.report(book.bookUrl, LocalParserProgress.STEP_ALIGN, 0, chapters.length, chapters.length);
    await LocalBookService.relocateEpubMarks(book, oldChapters, epub);
    book.putVariable('localParserVersion', LocalBookService.parserVersionFor(format));
    await LocalBookService.adoptShelfEdits(book);
    await appDb.updateBook(book);
    ReadBookEngine.discardSession(book.bookUrl);
    if (oldExtractRoot && oldExtractRoot !== epub.extractRoot) {
      LocalBookService.deleteLocalPath(context, oldExtractRoot);
    }
    LocalBookContentFill.schedule(book.bookUrl, true);
  }

  // 删旧章节和写新章节在同一个事务里，写入失败或进程中途被杀时旧目录原样保留。
  // 导入时只分章、没转换正文的章节不写正文行，阅读时按章转换，其余由 LocalBookContentFill 在后台补齐。
  private static async persistEpubChapters(bookUrl: string, chapters: LocalChapterData[]): Promise<void> {
    const dbChapters: BookChapter[] = [];
    const contents: string[] = [];
    for (let i = 0; i < chapters.length; i++) {
      const data = chapters[i];
      const chapter = new BookChapter();
      chapter.bookUrl = bookUrl;
      chapter.index = i;
      chapter.title = data.title || `第${i + 1}章`;
      chapter.url = `${bookUrl}#chapter=${i}`;
      chapter.resourceUrl = data.sourcePath;
      chapter.variable = data.variable;
      dbChapters.push(chapter);
      contents.push(data.contentExact ? (data.content || chapter.title) : '');
    }
    await appDb.replaceBookChaptersWithContents(bookUrl, dbChapters, contents, true);
  }

  /** 重新解析前，当前阅读章节对应的 spine 文件路径。 */
  private static async currentEpubChapterPath(book: Book): Promise<string> {
    try {
      const oldChapters = await appDb.getBookChapters(book.bookUrl);
      const index = book.durChapterIndex;
      if (index < 0 || index >= oldChapters.length) return '';
      return EpubHtmlConverter.withoutFragment(oldChapters[index].resourceUrl || '');
    } catch (e) {
      console.warn('[LocalBook] 读取旧章节失败:', e);
      return '';
    }
  }

  /** 重新解析前，当前阅读章节缓存的旧正文；用来把章内字符偏移换算到新正文上。 */
  private static async currentEpubChapterContent(book: Book): Promise<string> {
    if (book.getVariable('readProgressCharOffsetChapterV2') !== `${book.durChapterIndex}`) return '';
    try {
      return await appDb.getCachedChapterContent(book.bookUrl, book.durChapterIndex);
    } catch (e) {
      console.warn('[LocalBook] 读取旧章节正文失败:', e);
      return '';
    }
  }

  /** 重新分章前的旧目录：重新分章后据此把书签、划线挪到新序号上（见 relocateEpubMarks）。 */
  private static async oldChapterList(book: Book): Promise<BookChapter[]> {
    try {
      return await appDb.getBookChapters(book.bookUrl);
    } catch (e) {
      console.warn('[LocalBook] 读取旧目录失败:', e);
      return [];
    }
  }

  // 卷标题页不再单独成章等分章变化会让后面的章节序号整体前移，书签和划线跟着挪。
  private static async relocateEpubMarks(book: Book, oldChapters: BookChapter[], epub: EpubPackageData): Promise<void> {
    if (oldChapters.length === 0 || epub.isComic || epub.planned.length === 0) return;
    try {
      const mapping = EpubChapterPlanner.remapChapterIndexes(
        oldChapters.map((chapter: BookChapter): string => chapter.variable || ''),
        oldChapters.map((chapter: BookChapter): string => EpubHtmlConverter.withoutFragment(chapter.resourceUrl || '')),
        epub.planned);
      if (mapping.every((target: number, index: number): boolean => target < 0 || target === index)) return;
      await appDb.relocateBookChapterMarks(book.bookUrl,
        (oldIndex: number): number => oldIndex >= 0 && oldIndex < mapping.length ? mapping[oldIndex] : -1,
        (newIndex: number): string => newIndex >= 0 && newIndex < epub.chapters.length ? epub.chapters[newIndex].title : '');
    } catch (e) {
      console.warn('[LocalBook] 书签、划线换到新目录失败:', e);
    }
  }

  // 章节划分方式变化后旧的章节序号不再对应原来的内容，按所在文件重新定位阅读进度。
  private static async migrateEpubProgress(book: Book, oldChapterPath: string, oldChapterContent: string,
    epub: EpubPackageData): Promise<void> {
    const count = epub.chapters.length;
    const index = !epub.isComic && oldChapterPath ?
      EpubChapterPlanner.chapterIndexForPath(epub.planned, oldChapterPath) : -1;
    if (index >= 0 && index < count) {
      // 旧章节的文件仍然是新章节的开头时，章内字符偏移继续有效；否则只能回到新章节的开头。
      const first = epub.planned[index].segments[0];
      const offsetStillValid = first.path === oldChapterPath && !first.startId;
      if (!offsetStillValid) {
        book.durChapterPos = 0;
        book.putVariable('readProgressCharOffsetV2', '');
      } else if (oldChapterContent) {
        // 正文里多了注释标记、少了脚注块，同一位置的偏移跟着变。
        const offset = Number(book.getVariable('readProgressCharOffsetV2'));
        if (Number.isFinite(offset) && offset > 0) {
          const chapter = epub.chapters[index];
          const content = chapter.contentExact ? chapter.content : await LocalChapterContentLoader.loadSegments(
            epub.extractRoot, chapter.variable, chapter.sourcePath);
          book.putVariable('readProgressCharOffsetV2',
            `${EpubTextOffsetMap.map(oldChapterContent, content || '', offset)}`);
        }
      }
      if (index !== book.durChapterIndex) {
        book.durChapterTitle = epub.chapters[index].title;
        if (book.getVariable('readProgressChapterIndex')) book.putVariable('readProgressChapterIndex', `${index}`);
        if (book.getVariable('readProgressCharOffsetChapterV2')) {
          book.putVariable('readProgressCharOffsetChapterV2', `${index}`);
        }
      }
      book.durChapterIndex = index;
      return;
    }
    if (book.durChapterIndex >= count) {
      book.durChapterIndex = 0;
      book.durChapterPos = 0;
      book.durChapterTitle = '';
    }
  }

  static async ensureContentIntro(book: Book): Promise<boolean> {
    if (LocalBookService.isPdfBook(book)) return false;
    if (!LocalBookService.isLocalBook(book) ||
      (book.getVariable('localContentIntroVersion') === '6' && !!book.intro.trim())) {
      return false;
    }
    const chapters = await appDb.getBookChapters(book.bookUrl);
    let intro = '';
    const inspectCount = Math.min(chapters.length, book.type === LocalBookService.TYPE_EPUB ? 8 : 100);
    for (let i = 0; i < inspectCount && intro.length < LocalBookService.LOCAL_INTRO_TARGET_LENGTH; i++) {
      let content = await appDb.getCachedChapterContent(book.bookUrl, chapters[i].index);
      if (!content && book.type === LocalBookService.TYPE_EPUB) {
        content = await LocalChapterContentLoader.load(book, chapters[i]);
        if (content) {
          await appDb.saveCachedChapterContent(book.bookUrl, chapters[i], content);
        }
      }
      intro = LocalBookService.appendContentIntro(
        intro, content, chapters[i].title, book.name, book.author);
    }
    if (!intro) {
      return false;
    }
    book.intro = intro;
    book.putVariable('localContentIntroVersion', '6');
    await appDb.updateBook(book);
    return true;
  }

  /**
   * 重新解析本地 TXT。remapProgress 为 true 时（换了分章规则），把阅读位置换算成全书字符位置，
   * 再落到新的章节上；否则沿用原来的章节序号。
   */
  private static async rebuildTxtBook(context: Context, book: Book, localPath: string,
    remapProgress: boolean = false): Promise<void> {
    const charsetOverride = LocalBookService.getTxtCharsetOverride(book);
    book.charset = charsetOverride || await LocalBookService.detectTextFileCharset(localPath);
    const resolvedRule = await TxtTocRuleStore.resolve(context, LocalBookService.getTxtTocRuleRef(book));
    book.putVariable(LocalBookService.TXT_TOC_RULE_SIGNATURE_KEY, TxtTocRules.signature(resolvedRule));
    const previousChapterCount = Math.max(book.totalChapterNum,
      await appDb.getBookChapterCount(book.bookUrl));
    const previousChapterIndex = Math.max(0, book.durChapterIndex);
    const targetCharPosition = remapProgress ? await LocalBookService.currentTxtCharPosition(book) : -1;
    const oldTitles = (await LocalBookService.oldChapterList(book)).map((chapter: BookChapter): string => chapter.title);
    await appDb.deleteBookChapters(book.bookUrl);
    await appDb.deleteBookCachedContent(book.bookUrl);
    LocalParserProgressHub.report(book.bookUrl, LocalParserProgress.STEP_SPLIT);
    const imported = await LocalBookService.importTxtChapters(
      book.bookUrl, localPath, book.charset, book.name, book.author, resolvedRule);
    LocalParserProgressHub.report(book.bookUrl, LocalParserProgress.STEP_ALIGN, 0, imported.chapterCount,
      imported.chapterCount);
    book.totalChapterNum = imported.chapterCount;
    book.latestChapterTitle = imported.latestTitle;
    book.latestChapterTime = Date.now();
    book.intro = imported.intro;
    book.putVariable('localContentIntroVersion', '6');
    book.putVariable(LocalBookService.TXT_TOC_SHORT_KEY, `${imported.shortCount}`);
    book.putVariable(LocalBookService.TXT_TOC_COUNT_KEY, `${imported.chapterCount}`);
    const mapping = TxtChapterScanner.remapByTitle(oldTitles, imported.chapterTitles);
    if (targetCharPosition >= 0 && imported.chapterCount > 0) {
      LocalBookService.moveTxtProgressTo(book, imported, targetCharPosition);
    } else if (previousChapterCount > imported.chapterCount * 4 && imported.chapterCount > 0) {
      // Parser v7 could classify nearly every short body line as a title. When repairing
      // such an over-split book, retain an approximate whole-book position instead of
      // dropping the reader at an unrelated chapter or resetting all progress.
      const progress = previousChapterCount > 1 ? previousChapterIndex / (previousChapterCount - 1) : 0;
      book.durChapterIndex = Math.min(imported.chapterCount - 1,
        Math.max(0, Math.round(progress * (imported.chapterCount - 1))));
      book.durChapterPos = 0;
      book.durChapterTitle = '';
    } else if (mapping.length > 0 && previousChapterIndex < mapping.length && mapping[previousChapterIndex] >= 0) {
      // 分章只差在卷标题不再单独成章之类时，按章名对上新序号，章内位置不变。
      const index = mapping[previousChapterIndex];
      if (index !== book.durChapterIndex) {
        book.durChapterIndex = index;
        book.durChapterTitle = imported.chapterTitles[index] || '';
        if (book.getVariable('readProgressChapterIndex')) book.putVariable('readProgressChapterIndex', `${index}`);
        if (book.getVariable('readProgressCharOffsetChapterV2')) {
          book.putVariable('readProgressCharOffsetChapterV2', `${index}`);
        }
      }
    } else if (book.durChapterIndex >= imported.chapterCount) {
      book.durChapterIndex = 0;
      book.durChapterPos = 0;
      book.durChapterTitle = '';
    }
    if (mapping.some((target: number, index: number): boolean => target >= 0 && target !== index)) {
      try {
        await appDb.relocateBookChapterMarks(book.bookUrl,
          (oldIndex: number): number => oldIndex >= 0 && oldIndex < mapping.length ? mapping[oldIndex] : -1,
          (newIndex: number): string => imported.chapterTitles[newIndex] || '');
      } catch (e) {
        console.warn('[LocalBook] 书签、划线换到新目录失败:', e);
      }
    }
    book.putVariable('localParserVersion', LocalBookService.TXT_PARSER_VERSION);
    await LocalBookService.adoptShelfEdits(book);
    await appDb.updateBook(book);
    ReadBookEngine.discardSession(book.bookUrl);
  }

  /** 重新解析前的阅读位置在全书正文里的字符位置（按缓存正文的字数累加）；读不到时返回 -1。 */
  private static async currentTxtCharPosition(book: Book): Promise<number> {
    try {
      const lengths = await appDb.getCachedChapterContentLengths(book.bookUrl);
      const index = Math.max(0, book.durChapterIndex);
      if (lengths.length === 0 || index >= lengths.length) return -1;
      let position = 0;
      for (let i = 0; i < index; i++) position += lengths[i] || 0;
      const offset = Number(book.getVariable('readProgressCharOffsetV2'));
      if (book.getVariable('readProgressCharOffsetChapterV2') === `${index}` && Number.isFinite(offset) && offset > 0) {
        position += Math.min(offset, lengths[index] || 0);
      }
      return position;
    } catch (e) {
      console.warn('[LocalBookService] 读取 TXT 阅读位置失败:', e);
      return -1;
    }
  }

  private static moveTxtProgressTo(book: Book, imported: LocalTxtImportResult, position: number): void {
    const starts = imported.chapterStarts;
    let index = 0;
    for (let i = 0; i < starts.length; i++) {
      if (starts[i] <= position) index = i;
      else break;
    }
    index = Math.min(imported.chapterCount - 1, index);
    const offset = Math.max(0, Math.round(position - (starts[index] || 0)));
    book.durChapterIndex = index;
    book.durChapterPos = 0;
    book.durChapterTitle = imported.chapterTitles[index] || '';
    book.putVariable('readProgressCharOffsetV2', `${offset}`);
    book.putVariable('readProgressCharOffsetChapterV2', `${index}`);
    if (book.getVariable('readProgressChapterIndex')) book.putVariable('readProgressChapterIndex', `${index}`);
  }

  /**
   * 切章在 TaskPool 里做（见 TxtScanTask），切好的章节一批一批送回来，这里按批写库：
   * 每批一个事务，字数在后台线程已经数好。
   */
  private static async importTxtChapters(bookUrl: string, path: string, charset: string, bookName: string,
    bookAuthor: string, resolvedRule: TxtTocResolvedRule): Promise<LocalTxtImportResult> {
    const result = new LocalTxtImportResult();
    let position = 0;
    let lastVolume = '';
    let fileSize = 0;
    try {
      fileSize = fs.statSync(path).size;
    } catch (_) {
    }
    const writeBatch = async (batch: TxtChapterBatch): Promise<void> => {
      const chapters: BookChapter[] = [];
      const contents: string[] = [];
      for (let i = 0; i < batch.titles.length; i++) {
        const title = batch.titles[i];
        const body = batch.bodies[i] || '';
        const content = body || title;
        const dbChapter = new BookChapter();
        dbChapter.bookUrl = bookUrl;
        dbChapter.index = result.chapterCount;
        dbChapter.title = title;
        dbChapter.url = `${bookUrl}#chapter=${dbChapter.index}`;
        dbChapter.resourceUrl = path;
        // 卷名只记在每卷第一章上（见 BookChapter.volumeTitleOf）。
        const volume = (batch.volumes && batch.volumes[i]) || '';
        if (volume && volume !== lastVolume) {
          const holder: Record<string, string> = {};
          holder['volume'] = volume;
          dbChapter.variable = JSON.stringify(holder);
        }
        lastVolume = volume;
        chapters.push(dbChapter);
        contents.push(content);
        if (result.intro.length < LocalBookService.LOCAL_INTRO_TARGET_LENGTH) {
          result.intro = LocalBookService.appendContentIntro(result.intro, content, title, bookName, bookAuthor);
        }
        result.chapterStarts.push(position);
        result.chapterTitles.push(title);
        position += content.length;
        if (body.length < TxtTocRules.SHORT_CHAPTER_CHARS) result.shortCount++;
        result.chapterCount++;
        result.latestTitle = title;
      }
      await appDb.insertBookChaptersWithContents(bookUrl, chapters, contents, batch.chars);
      // 边切边写：按文件读到哪算进度，章数照实报（总章数要切完才知道）。
      LocalParserProgressHub.report(bookUrl, LocalParserProgress.STEP_WRITE,
        fileSize > 0 && batch.bytes >= 0 ? batch.bytes / fileSize : 0, result.chapterCount);
    };

    await TxtScanTask.scan(path, charset, resolvedRule, writeBatch);
    if (result.chapterCount === 0) {
      const empty = new TxtChapterBatch();
      empty.titles = ['正文'];
      empty.bodies = ['暂无可阅读内容'];
      await writeBatch(empty);
      result.shortCount = 0;
    }
    return result;
  }

  private static appendContentIntro(currentIntro: string, content: string, chapterTitle: string = '',
    bookName: string = '', bookAuthor: string = ''): string {
    let intro = currentIntro.trim();
    const normalizedTitle = chapterTitle.replace(/\s+/g, ' ').trim();
    const normalizedBookName = bookName.replace(/\s+/g, ' ').trim();
    const normalizedAuthor = bookAuthor.replace(/\s+/g, ' ').trim();
    const paragraphs = content.replace(/\r\n?/g, '\n').split(/\n+/);
    for (const paragraph of paragraphs) {
      const text = paragraph.replace(/[\uFEFF\u200B-\u200D\u2060]/g, '').replace(/\s+/g, ' ').trim();
      if (!text || text === normalizedTitle || text === normalizedBookName || text === normalizedAuthor) continue;
      if (LocalBookService.isEpubImageMarker(text)) continue;
      if (/^[【\[（(\s]*(?:书\s*名|作\s*者|作者名|内容简介|简介|文案|标签|分类|状态|来源|网址|更新|版权)\s*[】\]）)]?\s*[：:：\-—]/.test(text)) {
        continue;
      }
      if (/^(?:前言|序言|序|引言|楔子|目录|正文|内容简介|作品简介|作者简介|版权信息|书籍信息|出版说明|编辑推荐|文案)[！!。.]?$/.test(text)) {
        continue;
      }
      if (/^(?:第\s*)?[零一二三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟\d]+[章节卷部篇回册集幕]\s*.{0,24}$/.test(text) ||
        /^[零一二三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟\d]+\s+.{1,24}$/.test(text)) {
        continue;
      }
      if (text.length < 20 && !/[。！？!?，,；;：:]/.test(text)) {
        continue;
      }
      intro = intro ? `${intro} ${text}` : text;
      if (intro.length >= LocalBookService.LOCAL_INTRO_TARGET_LENGTH) {
        break;
      }
    }
    return intro.length > 240 ? `${intro.substring(0, 240).trim()}…` : intro;
  }

  private static async detectTextFileCharset(path: string): Promise<string> {
    const stat = await fs.stat(path);
    const sampleSize = Math.min(stat.size, 64 * 1024);
    if (sampleSize <= 0) return 'utf-8';
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const buffer = new ArrayBuffer(sampleSize);
      const readSize = await fs.read(file.fd, buffer);
      const bytes = new Uint8Array(buffer, 0, Math.max(0, readSize));
      return LocalBookService.detectCharset(bytes, readSize < stat.size);
    } finally {
      await fs.close(file);
    }
  }

  private static async parsePackage(context: Context, format: string, path: string,
    id: string): Promise<EpubPackageData> {
    if (format === 'fbz') return await LocalBookService.parseFbz(context, path, id);
    if (LocalBookService.MOBI_LIKE_FORMATS.includes(format)) {
      return await LocalBookService.parseMobi(context, path, id, format === 'fb2' ? 'fb2' : 'mobi');
    }
    if (format === 'cbz') return await LocalBookService.parseComicArchive(context, path, id);
    return await LocalBookService.parseEpub(context, path, id);
  }

  /**
   * CBZ（纯图片 ZIP）：图片按章解到解压目录，一个文件夹一章，章节 resourceUrl 是该章目录，
   * 正文缓存被清理后由 LocalChapterContentLoader 列目录重建。书名取文件名，第一张或名为 cover 的图当封面。
   */
  private static async parseComicArchive(context: Context, cbzPath: string, id: string): Promise<EpubPackageData> {
    const stat = await fs.stat(cbzPath);
    const extractRoot = `${context.filesDir}/local_books/${id}_${stat.mtime}`;
    if (LocalBookService.exists(extractRoot)) await fs.rmdir(extractRoot);
    LocalBookService.ensureDir(extractRoot);
    let comic: ComicArchiveContent;
    try {
      comic = await LocalArchiveImport.extractComic(cbzPath, extractRoot);
    } catch (e) {
      LocalBookService.deleteLocalPath(context, extractRoot);
      throw e as Error;
    }
    const result = new EpubPackageData();
    result.extractRoot = extractRoot;
    result.coverPath = comic.coverPath;
    result.isComic = true;
    comic.chapters.forEach((source: ComicArchiveChapter): void => {
      const chapter = new LocalChapterData();
      chapter.title = source.title || '漫画正文';
      chapter.content = source.images.map((path: string): string => LocalBookService.createReaderImageMarker(path))
        .join('\n\n');
      chapter.sourcePath = source.dir;
      chapter.imageOnly = true;
      result.chapters.push(chapter);
    });
    return result;
  }

  private static async parseEpub(context: Context, epubPath: string, id: string): Promise<EpubPackageData> {
    const stat = await fs.stat(epubPath);
    const extractRoot = `${context.filesDir}/local_books/${id}_${stat.mtime}`;
    if (!LocalBookService.exists(extractRoot)) {
      LocalBookService.ensureDir(extractRoot);
      await zlib.decompressFile(epubPath, extractRoot);
    }
    const containerPath = `${extractRoot}/META-INF/container.xml`;
    const containerText = (await LocalBookService.readTextFile(containerPath, 'utf-8')).text;
    const container = LocalBookService.parseXml(containerText);
    const rootfile = LocalBookService.findFirstNode(container, 'rootfile');
    const opfRelative = rootfile?.attributes['full-path'] || '';
    if (!opfRelative) {
      throw new Error('EPUB container.xml 缺少 OPF 路径');
    }
    const opfPath = LocalBookService.normalizePath(`${extractRoot}/${opfRelative}`);
    const opfDir = LocalBookService.parentPath(opfPath);
    const opfText = (await LocalBookService.readTextFile(opfPath, 'utf-8')).text;
    const opf = LocalBookService.parseXml(opfText);
    const result = new EpubPackageData();
    result.extractRoot = extractRoot;
    const metadata = LocalBookService.extractEpubMetadata(opf);
    result.title = metadata.title;
    result.author = metadata.author;

    const manifestNodes = LocalBookService.findNodes(opf, 'item');
    const manifest: Record<string, EpubManifestItem> = {};
    const manifestItems: EpubManifestItem[] = [];
    let navItem: EpubManifestItem | null = null;
    let ncxItem: EpubManifestItem | null = null;
    for (const node of manifestNodes) {
      const item = new EpubManifestItem();
      item.id = node.attributes['id'] || '';
      item.href = node.attributes['href'] || '';
      item.mediaType = node.attributes['media-type'] || '';
      item.properties = node.attributes['properties'] || '';
      if (item.id) {
        manifest[item.id] = item;
        manifestItems.push(item);
      }
      if (item.properties.split(/\s+/).includes('nav')) navItem = item;
      if (item.mediaType === 'application/x-dtbncx+xml') ncxItem = item;
    }

    const metadataNodes = LocalBookService.findNodes(opf, 'meta');
    let coverId = '';
    for (const node of metadataNodes) {
      if ((node.attributes['name'] || '').toLowerCase() === 'cover') {
        coverId = node.attributes['content'] || '';
      }
    }
    let coverItem = coverId ? manifest[coverId] : null;
    if (!coverItem) {
      for (const item of manifestItems) {
        if (item.properties.split(/\s+/).includes('cover-image')) {
          coverItem = item;
          break;
        }
      }
    }
    if (coverItem?.href) {
      result.coverPath = LocalBookService.resolveBookPath(opfDir, coverItem.href);
    }

    let tocEntries: EpubTocEntry[] = [];
    if (navItem?.href) {
      const navPath = LocalBookService.resolveBookPath(opfDir, navItem.href);
      const navText = (await LocalBookService.readTextFile(navPath, 'utf-8')).text;
      tocEntries = EpubChapterPlanner.parseNavToc(navText, LocalBookService.parentPath(navPath), extractRoot);
    }
    if (tocEntries.length === 0 && ncxItem?.href) {
      const ncxPath = LocalBookService.resolveBookPath(opfDir, ncxItem.href);
      const ncxText = (await LocalBookService.readTextFile(ncxPath, 'utf-8')).text;
      tocEntries = EpubChapterPlanner.parseNcxToc(ncxText, LocalBookService.parentPath(ncxPath), extractRoot);
    }
    const spineNodes = LocalBookService.findNodes(opf, 'itemref');
    const files: EpubSpineFile[] = [];
    for (const spine of spineNodes) {
      const idref = spine.attributes['idref'] || '';
      const item = manifest[idref];
      if (!item || !item.href) continue;
      const chapterPath = EpubHtmlConverter.resolvePath(opfDir, item.href, extractRoot);
      if (!chapterPath || !LocalBookService.exists(chapterPath)) continue;
      const file = new EpubSpineFile();
      file.path = chapterPath;
      file.isImage = item.mediaType.toLowerCase().startsWith('image/');
      file.nonLinear = (spine.attributes['linear'] || '').toLowerCase() === 'no';
      files.push(file);
    }
    await LocalBookService.planSpineChapters(files, tocEntries, extractRoot, result);
    return result;
  }

  /**
   * MOBI 先拆成若干 HTML 文件和图片写进解压目录，之后与 EPUB 走同一套分章、转换和阅读时重建正文的流程。
   * 目录锚点是 filepos 位置插入的 id="fileposN"。解析和写文件在 TaskPool 里做，主线程只等结果。
   */
  private static async parseMobi(context: Context, mobiPath: string, id: string, kind: string = 'mobi',
    contentPath: string = ''): Promise<EpubPackageData> {
    const stat = await fs.stat(mobiPath);
    const extractRoot = `${context.filesDir}/local_books/${id}_${stat.mtime}`;
    const mobi = await MobiImportTask.extract(contentPath || mobiPath, extractRoot, kind);
    const result = new EpubPackageData();
    result.extractRoot = extractRoot;
    result.title = mobi.title;
    result.author = mobi.author;
    result.coverPath = mobi.coverPath;
    const files: EpubSpineFile[] = [];
    for (const path of mobi.partPaths) {
      const file = new EpubSpineFile();
      file.path = path;
      files.push(file);
    }
    const tocEntries: EpubTocEntry[] = [];
    for (const item of mobi.toc) {
      if (item.part < 0 || item.part >= files.length) continue;
      const entry = new EpubTocEntry();
      entry.path = files[item.part].path;
      entry.fragment = item.fragment;
      entry.title = item.title;
      entry.depth = item.depth || 0;
      tocEntries.push(entry);
    }
    EpubChapterPlanner.markVolumes(tocEntries);
    await LocalBookService.planSpineChapters(files, tocEntries, extractRoot, result);
    return result;
  }

  /**
   * FBZ（压成 ZIP 的 FB2）：先解到缓存目录，取包里的第一个 .fb2 按 FB2 解析，用完删掉临时目录。
   */
  private static async parseFbz(context: Context, fbzPath: string, id: string): Promise<EpubPackageData> {
    const workDir = `${context.cacheDir}/fbz_import_${id}_${Date.now()}`;
    LocalBookService.ensureDir(workDir);
    try {
      await zlib.decompressFile(fbzPath, workDir);
      const entries = fs.listFileSync(workDir, { recursion: true });
      const entry = entries.find((name: string): boolean => name.toLowerCase().endsWith('.fb2'));
      if (!entry) throw new Error('压缩包里没有 FB2 文件');
      const path = `${workDir}/${entry.replace(/^\/+/, '')}`;
      return await LocalBookService.parseMobi(context, fbzPath, id, 'fb2', path);
    } finally {
      try {
        if (fs.accessSync(workDir)) await fs.rmdir(workDir);
      } catch (error) {
        console.warn('[LocalBook] fbz cleanup failed:', error);
      }
    }
  }

  /** 按 spine 顺序分章（见 EpubSpinePlanner）；EPUB 与 MOBI（拆成多个 HTML 文件后）共用，在 TaskPool 里做。 */
  private static async planSpineChapters(files: EpubSpineFile[], tocEntries: EpubTocEntry[],
    extractRoot: string, result: EpubPackageData): Promise<void> {
    const plan = await EpubSpinePlanTask.plan(files, tocEntries, extractRoot, result.title);
    if (plan.isComic) {
      const waterfall = new LocalChapterData();
      waterfall.title = result.title || (plan.chapters.length > 0 ? plan.chapters[0].title : '') || '漫画正文';
      waterfall.content = plan.waterfall;
      waterfall.imageOnly = LocalBookService.hasEpubImageMarkers(waterfall.content);
      result.chapters.push(waterfall);
      result.isComic = true;
      return;
    }
    result.planned = plan.chapters;
    for (let index = 0; index < plan.chapters.length; index++) {
      const planned = plan.chapters[index];
      const chapter = new LocalChapterData();
      chapter.title = planned.title;
      chapter.content = planned.contentExact ? planned.content : '';
      chapter.contentExact = planned.contentExact;
      chapter.sourcePath = planned.segments.length > 0 ? planned.segments[0].path : '';
      chapter.variable = EpubChapterPlanner.encodeVariable(planned.segments, planned.headings,
        EpubChapterPlanner.volumeMarkAt(plan.chapters, index));
      chapter.imageOnly = planned.imageOnly;
      result.chapters.push(chapter);
    }
  }

  private static extractEpubMetadata(opf: XmlNodeData): LocalBookMetadata {
    const result = new LocalBookMetadata();
    const metadataRoot = LocalBookService.findFirstNode(opf, 'metadata') || opf;
    const metaNodes = LocalBookService.findNodes(metadataRoot, 'meta');
    const mainTitleIds: string[] = [];
    const authorCreatorIds: string[] = [];

    for (const meta of metaNodes) {
      const property = (meta.attributes['property'] || meta.attributes['name'] || '').toLowerCase();
      const refines = (meta.attributes['refines'] || '').replace(/^#/, '');
      const value = LocalBookService.nodeText(meta) || meta.attributes['content'] || '';
      if (refines && LocalBookService.epubPropertyIs(property, 'title-type') &&
        value.trim().toLowerCase() === 'main') {
        mainTitleIds.push(refines);
      }
      if (refines && LocalBookService.epubPropertyIs(property, 'role') &&
        LocalBookService.isEpubAuthorRole(value)) {
        authorCreatorIds.push(refines);
      }
    }

    const titleNodes = LocalBookService.findNodes(metadataRoot, 'title');
    let titleNode: XmlNodeData | null = null;
    for (const node of titleNodes) {
      if (mainTitleIds.includes(node.attributes['id'] || '')) {
        titleNode = node;
        break;
      }
    }
    if (!titleNode && titleNodes.length > 0) {
      titleNode = titleNodes[0];
    }
    result.title = LocalBookService.cleanBookTitle(LocalBookService.nodeText(titleNode));
    if (!result.title) {
      result.title = LocalBookService.cleanBookTitle(
        LocalBookService.findEpubMetaValue(metaNodes, ['title']));
    }

    const creatorNodes = LocalBookService.findNodes(metadataRoot, 'creator');
    const authors: string[] = [];
    let hasExplicitAuthorRole = false;
    for (const node of creatorNodes) {
      const id = node.attributes['id'] || '';
      const role = node.attributes['role'] || '';
      if (authorCreatorIds.includes(id) || LocalBookService.isEpubAuthorRole(role)) {
        LocalBookService.appendUniqueMetadataValue(authors,
          LocalBookService.cleanBookAuthor(LocalBookService.nodeText(node)));
        hasExplicitAuthorRole = true;
      }
    }
    if (!hasExplicitAuthorRole) {
      for (const node of creatorNodes) {
        LocalBookService.appendUniqueMetadataValue(authors,
          LocalBookService.cleanBookAuthor(LocalBookService.nodeText(node)));
      }
    }
    if (authors.length === 0) {
      LocalBookService.appendUniqueMetadataValue(authors, LocalBookService.cleanBookAuthor(
        LocalBookService.findEpubMetaValue(metaNodes, ['creator', 'author'])));
    }
    result.author = authors.join('、');
    return result;
  }

  private static findEpubMetaValue(nodes: XmlNodeData[], propertyNames: string[]): string {
    for (const node of nodes) {
      const property = (node.attributes['property'] || node.attributes['name'] || '').toLowerCase();
      for (const name of propertyNames) {
        if (LocalBookService.epubPropertyIs(property, name)) {
          return LocalBookService.nodeText(node) || node.attributes['content'] || '';
        }
      }
    }
    return '';
  }

  private static epubPropertyIs(property: string, expected: string): boolean {
    const value = property.trim().toLowerCase();
    const suffix = expected.toLowerCase();
    return value === suffix || value.endsWith(`:${suffix}`) || value.endsWith(`/${suffix}`);
  }

  private static isEpubAuthorRole(role: string): boolean {
    const value = role.trim().toLowerCase();
    return value === 'aut' || value.endsWith(':aut') || value.endsWith('/aut');
  }

  private static appendUniqueMetadataValue(target: string[], value: string): void {
    if (value && !target.includes(value)) {
      target.push(value);
    }
  }

  private static parseXml(text: string): XmlNodeData {
    const root = new XmlNodeData();
    root.name = '#document';
    const stack: XmlNodeData[] = [root];
    // TextDecoder may preserve a UTF-8 BOM as U+FEFF; XmlPullParser then treats
    // the XML declaration as a processing instruction outside the document start.
    const encoded = new util.TextEncoder().encodeInto(text.replace(/^\uFEFF/, ''));
    const bytes = new ArrayBuffer(encoded.length);
    new Uint8Array(bytes).set(encoded);
    const parser = new xml.XmlPullParser(bytes, 'utf-8');
    parser.parse({
      supportDoctype: false,
      ignoreNameSpace: true,
      tokenValueCallbackFunction: (eventType: xml.EventType, info: xml.ParseInfo): boolean => {
        if (eventType === xml.EventType.START_TAG) {
          const node = new XmlNodeData();
          node.name = LocalBookService.localName(info.getName());
          stack[stack.length - 1].children.push(node);
          stack.push(node);
        } else if (eventType === xml.EventType.TEXT || eventType === xml.EventType.CDSECT) {
          stack[stack.length - 1].text += info.getText();
        } else if (eventType === xml.EventType.END_TAG && stack.length > 1) {
          stack.pop();
        }
        return true;
      },
      attributeValueCallbackFunction: (name: string, value: string): boolean => {
        if (stack.length > 1) {
          stack[stack.length - 1].attributes[LocalBookService.localName(name)] = value;
        }
        return true;
      }
    });
    return root;
  }

  private static findFirstNode(root: XmlNodeData, name: string): XmlNodeData | null {
    if (root.name === name) return root;
    for (const child of root.children) {
      const found = LocalBookService.findFirstNode(child, name);
      if (found) return found;
    }
    return null;
  }

  private static findNodes(root: XmlNodeData, name: string): XmlNodeData[] {
    const result: XmlNodeData[] = [];
    LocalBookService.appendNodes(root, name, result);
    return result;
  }

  private static appendNodes(root: XmlNodeData, name: string, target: XmlNodeData[]): void {
    if (root.name === name) target.push(root);
    for (const child of root.children) {
      LocalBookService.appendNodes(child, name, target);
    }
  }

  private static nodeText(node: XmlNodeData | null): string {
    if (!node) return '';
    let text = node.text;
    for (const child of node.children) text += ` ${LocalBookService.nodeText(child)}`;
    return LocalBookService.decodeEntities(text).replace(/\s+/g, ' ').trim();
  }

  private static decodeEntities(value: string): string {
    return EpubHtmlConverter.decodeEntities(value);
  }

  private static async readTextFile(path: string, preferredCharset: string): Promise<DecodedLocalText> {
    const stat = await fs.stat(path);
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const buffer = new ArrayBuffer(stat.size);
      await fs.read(file.fd, buffer, { offset: 0, length: stat.size });
      const bytes = new Uint8Array(buffer);
      const charset = preferredCharset || LocalBookService.detectCharset(bytes);
      let text = '';
      try {
        text = util.TextDecoder.create(charset).decodeWithStream(bytes, { stream: false });
      } catch (e) {
        text = util.TextDecoder.create('utf-8').decodeWithStream(bytes, { stream: false });
      }
      const result = new DecodedLocalText();
      result.text = text;
      result.charset = charset;
      return result;
    } finally {
      await fs.close(file);
    }
  }

  private static detectCharset(bytes: Uint8Array, sampleEndsBeforeFile: boolean = false): string {
    if (bytes.length >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) return 'utf-8';
    if (bytes.length >= 2 && bytes[0] === 0xFF && bytes[1] === 0xFE) return 'utf-16le';
    if (bytes.length >= 2 && bytes[0] === 0xFE && bytes[1] === 0xFF) return 'utf-16be';
    const utf16 = LocalBookService.detectBomlessUtf16(bytes);
    if (utf16) return utf16;
    try {
      // Keep the decoder stream open when this is only a file prefix. An incomplete UTF-8
      // character at the sampling boundary is then buffered instead of emitted as U+FFFD.
      const utf8 = util.TextDecoder.create('utf-8')
        .decodeWithStream(bytes, { stream: sampleEndsBeforeFile });
      const replacements = (utf8.match(/\uFFFD/g) || []).length;
      // GBK/GB18030 文件可能绝大多数是英文，仅夹少量中文；任何非法 UTF-8 都应触发中文编码回退。
      if (replacements === 0) return 'utf-8';
    } catch (e) {
    }
    return 'gb18030';
  }

  private static normalizeTxtCharset(charset: string): string {
    const value = (charset || '').trim().toLowerCase().replace(/_/g, '-');
    if (!value || value === 'auto') return '';
    if (value === 'gbk' || value === 'gb2312' || value === 'gb18030') return 'gb18030';
    if (value === 'utf8' || value === 'utf-8' || value === 'utf8-bom' || value === 'utf-8-bom') {
      return 'utf-8';
    }
    if (value === 'utf16-le' || value === 'utf16le' || value === 'utf-16le') return 'utf-16le';
    if (value === 'utf16-be' || value === 'utf16be' || value === 'utf-16be') return 'utf-16be';
    if (value === 'big5') return 'big5';
    if (value === 'koi8-r') return 'koi8-r';
    if (value === 'euc-kr') return 'euc-kr';
    if (value === 'euc-jp') return 'euc-jp';
    if (value === 'shift-jis' || value === 'sjis') return 'shift_jis';
    if (value === 'windows1250' || value === 'windows-1250') return 'windows-1250';
    if (value === 'ibm866') return 'ibm866';
    return '';
  }

  private static detectBomlessUtf16(bytes: Uint8Array): string {
    const length = Math.min(bytes.length - (bytes.length % 2), 4096);
    if (length < 8) return '';
    let evenNulls = 0;
    let oddNulls = 0;
    const pairs = length / 2;
    for (let i = 0; i < length; i += 2) {
      if (bytes[i] === 0) evenNulls++;
      if (bytes[i + 1] === 0) oddNulls++;
    }
    const threshold = Math.max(2, Math.floor(pairs * 0.2));
    if (oddNulls >= threshold && oddNulls > evenNulls * 3) return 'utf-16le';
    if (evenNulls >= threshold && evenNulls > oddNulls * 3) return 'utf-16be';
    return '';
  }

  private static parseFileNameMetadata(path: string): LocalBookMetadata {
    const result = new LocalBookMetadata();
    const stem = LocalBookService.fileStem(path).replace(/\s+/g, ' ').trim();
    const titleMatch = stem.match(/《\s*([^《》]+?)\s*》/);
    if (titleMatch) {
      result.title = LocalBookService.cleanBookTitle(titleMatch[1]);
    }

    const authorLabel = /(?:作\s*者|作者名)\s*[：:]\s*/.exec(stem);
    if (authorLabel && authorLabel.index >= 0) {
      if (!result.title && authorLabel.index > 0) {
        const titleText = stem.substring(0, authorLabel.index)
          .replace(/^[\s【\[（(]+/, '')
          .replace(/[\s】\]）)_—·|｜-]+$/, '');
        result.title = LocalBookService.cleanBookTitle(titleText);
      }
      let authorText = stem.substring(authorLabel.index + authorLabel[0].length);
      const titleBoundary = authorText.indexOf('《');
      if (titleBoundary >= 0) {
        authorText = authorText.substring(0, titleBoundary);
      }
      const wrapperBoundary = authorText.search(/[】\]）)]/);
      if (wrapperBoundary >= 0) {
        authorText = authorText.substring(0, wrapperBoundary);
      }
      const metadataBoundary = authorText.search(/\s+(?:书\s*名|内容简介|简介|分类|标签|状态|来源)\s*[：:]/);
      if (metadataBoundary >= 0) {
        authorText = authorText.substring(0, metadataBoundary);
      }
      authorText = authorText.replace(
        /\s*(?:[-—_·|｜]\s*)?(?:精校(?:版)?|校对版?|全本|全集|完结(?:版)?|出版(?:版)?|网络版)\s*$/,
        '');
      result.author = LocalBookService.cleanBookAuthor(authorText);
    }
    return result;
  }

  private static cleanBookTitle(value: string): string {
    let text = LocalBookService.normalizeMetadataText(value)
      .replace(/^书\s*名\s*[：:]\s*/, '')
      .trim();
    const wrapped = text.match(/^《\s*([^《》]+?)\s*》$/);
    if (wrapped) {
      text = wrapped[1].trim();
    }
    return text;
  }

  private static cleanBookAuthor(value: string): string {
    return LocalBookService.normalizeMetadataText(value)
      .replace(/^(?:作\s*者|作者名)\s*[：:]\s*/, '')
      .replace(/^[\s【\[（(]+/, '')
      .replace(/[\s】\]）)]+$/, '')
      .replace(/^[\s_—·|｜]+|[\s_—·|｜]+$/g, '')
      .trim();
  }

  private static normalizeMetadataText(value: string): string {
    return LocalBookService.decodeEntities(value || '')
      .replace(/[\u0000\u200B-\u200D\u2060\uFEFF]/g, '')
      .replace(/\s+/g, ' ')
      .trim();
  }

  /**
   * 去掉地址里的 #、? 部分并解开 %XX。只有带协议头的地址（file://、https:// 等）才这样写；本机路径和单独的文件名
   * 里的 #、?、% 就是名字本身，原样返回。
   */
  private static plainPath(path: string): string {
    if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(path)) return path;
    const clean = LocalBookService.withoutFragment(path).split('?')[0];
    try {
      return decodeURIComponent(clean);
    } catch (_) {
      return clean;
    }
  }

  static extensionOf(path: string): string {
    const clean = LocalBookService.plainPath(path).toLowerCase();
    const index = clean.lastIndexOf('.');
    return index >= 0 ? clean.substring(index + 1) : '';
  }

  static fileStem(path: string): string {
    const name = LocalBookService.displayName(path);
    const index = name.lastIndexOf('.');
    return index > 0 ? name.substring(0, index) : name;
  }

  private static displayName(path: string): string {
    const clean = LocalBookService.plainPath(path).replace(/\/+$/, '');
    const index = clean.lastIndexOf('/');
    return index >= 0 ? clean.substring(index + 1) : clean;
  }

  private static resolveBookPath(baseDir: string, relative: string): string {
    const decoded = decodeURIComponent(LocalBookService.withoutFragment(relative));
    return LocalBookService.normalizePath(`${baseDir}/${decoded}`);
  }

  private static normalizePath(path: string): string {
    const prefix = path.startsWith('/') ? '/' : '';
    const parts = path.replace(/\\/g, '/').split('/');
    const normalized: string[] = [];
    for (const part of parts) {
      if (!part || part === '.') continue;
      if (part === '..') {
        normalized.pop();
      } else {
        normalized.push(part);
      }
    }
    return `${prefix}${normalized.join('/')}`;
  }

  private static parentPath(path: string): string {
    const normalized = LocalBookService.normalizePath(path);
    const index = normalized.lastIndexOf('/');
    return index > 0 ? normalized.substring(0, index) : normalized;
  }

  private static withoutFragment(value: string): string {
    const index = value.indexOf('#');
    return index >= 0 ? value.substring(0, index) : value;
  }

  private static localName(value: string): string {
    const index = value.indexOf(':');
    return (index >= 0 ? value.substring(index + 1) : value).toLowerCase();
  }

  private static ensureDir(path: string): void {
    if (!LocalBookService.exists(path)) fs.mkdirSync(path, true);
  }

  /**
   * 删掉本地书的源文件和解压目录。走异步文件接口：解压出的 EPUB 目录有成百上千个文件，
   * 同步逐个删会卡住界面（书架批量删本地书时整页停住）。调用方不必等它，残留由下次删除或清理兜底。
   */
  static deleteLocalBookFiles(context: Context, book: Book): Promise<void> {
    if (!LocalBookService.isLocalBook(book)) return Promise.resolve();
    return Promise.all([
      LocalBookService.deleteLocalPath(context, book.getVariable('localFilePath')),
      LocalBookService.deleteLocalPath(context, book.getVariable('localExtractRoot'))
    ]).then((): void => undefined);
  }

  private static async deleteLocalPath(context: Context, path: string): Promise<void> {
    const root = `${context.filesDir}/local_books`;
    if (!path || !path.startsWith(`${root}/`)) return;
    try {
      if (!(await fs.access(path))) return;
      const stat = await fs.stat(path);
      // fs.rmdir 连同目录里的内容一起删。
      if (stat.isDirectory()) {
        await fs.rmdir(path);
      } else {
        await fs.unlink(path);
      }
    } catch (e) {
      console.warn('[LocalBook] cleanup failed:', path, e);
    }
  }

  static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  private static hashText(value: string): string {
    let hash = 2166136261;
    for (let i = 0; i < value.length; i++) {
      hash ^= value.charCodeAt(i);
      hash = Math.imul(hash, 16777619);
    }
    return (hash >>> 0).toString(16);
  }

  /** 文件的 SHA-256：在 TaskPool 里算，线程池出故障时退回主线程分块读。 */
  private static async hashFile(path: string): Promise<string> {
    try {
      return await FileHashTask.sha256(path);
    } catch (e) {
      console.warn('[LocalBookService] TaskPool hash failed, hash on the main thread:', e);
    }
    return await LocalBookService.hashFileOnMainThread(path);
  }

  private static async hashFileOnMainThread(path: string): Promise<string> {
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    const digest = cryptoFramework.createMd('SHA256');
    const chunkSize = 256 * 1024;
    // 同一块缓冲区反复读：云同步会连着给很多本书算指纹，每块新开缓冲区会在回收前积下大量 native 内存。
    const buffer = new ArrayBuffer(chunkSize);
    try {
      while (true) {
        const readSize = await fs.read(file.fd, buffer);
        if (readSize <= 0) break;
        digest.updateSync({ data: new Uint8Array(buffer, 0, readSize) });
      }
      const data = digest.digestSync().data;
      let result = '';
      for (const byte of data) result += byte.toString(16).padStart(2, '0');
      return result;
    } finally {
      await fs.close(file);
    }
  }
}
