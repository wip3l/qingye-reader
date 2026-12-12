import { EpubChapterPlanner, EpubPlannedChapter, EpubTocEntry } from './EpubChapterPlanner';
import { EpubPageStyle } from './EpubCssBackground';
import { EpubConvertResult, EpubHtmlConverter } from './EpubHtmlConverter';
import { LocalChapterContentLoader, LocalHtmlFileCache } from './LocalChapterContentLoader';
import { ReaderImageMarker } from './ReaderImageMarker';

/** spine 里的一个文件。 */
export class EpubSpineFile {
  path: string = '';
  isImage: boolean = false;
  /** spine 里 linear="no" 的辅助内容。 */
  nonLinear: boolean = false;
}

export class EpubSpinePlan {
  chapters: EpubPlannedChapter[] = [];
  /** 以纯图片为主的书（漫画、图集）：整本合成一章瀑布流，正文在 waterfall 里。 */
  isComic: boolean = false;
  waterfall: string = '';
}

/**
 * 按 spine 顺序分章；EPUB 与 MOBI（拆成多个 HTML 文件后）共用。
 *
 * 分章只需要每个片段的标题、有没有文字和大致长度，导入时用 EpubHtmlConverter.planBody 轻量扫描，
 * 不转换正文：正文在阅读时按章转换，或由 LocalBookContentFill 在后台补齐。
 * 没有文字的片段（插图页、背景图页）照常完整转换，它们能不能成章要看图片能否解析，正文也很短。
 *
 * 在 TaskPool 里跑时 syncRead 为真、pause 什么也不做；退回主线程时异步读文件，pause 定时让出。
 */
export class EpubSpinePlanner {
  /** 主线程异步读文件时，同时预读的文件数。 */
  private static readonly READ_AHEAD: number = 4;

  static async plan(files: EpubSpineFile[], tocEntries: EpubTocEntry[], extractRoot: string, bookTitle: string,
    syncRead: boolean, pause: () => Promise<void>): Promise<EpubSpinePlan> {
    const tocByPath = EpubChapterPlanner.groupTocByPath(tocEntries);
    const planner = new EpubChapterPlanner(tocByPath.size > 0);
    const included = (file: EpubSpineFile): boolean =>
      // linear="no" 的辅助内容（弹注、答案页）不在正文阅读顺序里，除非目录明确列出。
      !file.nonLinear || (tocByPath.get(file.path) || []).length > 0;
    const reads = new Map<number, Promise<string>>();
    const startRead = (index: number): void => {
      if (syncRead || index >= files.length || reads.has(index) || files[index].isImage ||
        !included(files[index])) {
        return;
      }
      const read = LocalChapterContentLoader.readHtmlFile(files[index].path);
      // 预读失败在轮到这个文件时处理，这里先标记为已处理，避免未处理的拒绝。
      read.catch((): void => {});
      reads.set(index, read);
    };
    for (let index = 0; index < files.length; index++) {
      const file = files[index];
      const chapterPath = file.path;
      const entries = tocByPath.get(chapterPath) || [];
      if (!included(file)) continue;
      planner.beginFile();
      if (file.isImage) {
        const imagePiece = new EpubConvertResult();
        imagePiece.content = ReaderImageMarker.create(chapterPath);
        imagePiece.imagePaths = [chapterPath];
        const entry = entries.length > 0 ? entries[0] : null;
        planner.addPiece(chapterPath, '', '', entry ? entry.title : '', imagePiece, '', entry ? entry.volume : '',
          entry ? entry.isVolume : false);
      } else {
        for (let ahead = index; ahead <= index + EpubSpinePlanner.READ_AHEAD; ahead++) startRead(ahead);
        try {
          const chapterHtml = EpubHtmlConverter.dropInlineData(syncRead ?
            LocalChapterContentLoader.readHtmlFileSync(chapterPath) : await (reads.get(index) as Promise<string>));
          const body = EpubHtmlConverter.bodyOf(chapterHtml);
          const documentTitle = EpubHtmlConverter.titleOf(chapterHtml);
          const fallbackTitle = documentTitle && documentTitle !== bookTitle ? documentTitle : '';
          let pageStyle: EpubPageStyle | null = null;
          for (const cut of EpubChapterPlanner.planFileCuts(body, entries)) {
            let piece = EpubHtmlConverter.planBody(body, cut.startId, cut.endId);
            if (!piece.hasText) {
              if (!pageStyle) {
                pageStyle = await LocalChapterContentLoader.pageStyle(chapterHtml, chapterPath, extractRoot);
              }
              piece = await LocalChapterContentLoader.convertBody(body, chapterPath, extractRoot,
                cut.startId, cut.endId, pageStyle);
            }
            planner.addPiece(chapterPath, cut.startId, cut.endId, cut.title, piece, fallbackTitle, cut.volume,
              cut.isVolume);
            await pause();
          }
        } catch (error) {
          console.warn('预解析 EPUB spine 内容失败:', chapterPath, error);
        } finally {
          reads.delete(index);
        }
      }
      planner.endFile();
      await pause();
    }
    EpubHtmlConverter.clearAnchorIndex();

    const result = new EpubSpinePlan();
    if (!planner.isComicDominant()) {
      result.chapters = planner.chapters;
      return result;
    }
    // 漫画书整本一章，正文要齐：少数夹着文字、只做了轻量扫描的章节在这里补转换。
    const parts: string[] = [];
    const htmlFiles = new LocalHtmlFileCache();
    for (const chapter of planner.chapters) {
      const content = chapter.contentExact ? chapter.content : await LocalChapterContentLoader.loadSegments(
        extractRoot, EpubChapterPlanner.encodeVariable(chapter.segments), '', syncRead, htmlFiles);
      if (content.trim()) parts.push(content);
      await pause();
    }
    result.isComic = true;
    result.waterfall = parts.join('\n\n');
    return result;
  }
}
