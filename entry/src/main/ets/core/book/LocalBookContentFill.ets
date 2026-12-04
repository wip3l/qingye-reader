import { Book, BookChapter } from '@legado/sourceengine';
import { appDb } from '../../model/data/AppDatabase';
import { LocalChapterConvertTask, LocalChapterConvertResult } from '../concurrency/LocalChapterConvertTask';

/**
 * 本地 EPUB/MOBI 导入时只分章、不转换正文（见 EpubSpinePlanner），书马上能读；
 * 阅读时缺正文的章节由 ReadBookEngine 当场转换。这里在后台把其余章节的正文补进 book_contents，
 * 供全书搜索、朗读、目录字数、局域网阅读等直接取用。
 *
 * 转换在 TaskPool 里低优先级执行，主线程只写库；多本书排队一本一本补。从当前阅读章节往后补起。
 * 补到一半进程被杀不要紧：缺的章节照样能读，下次打开这本书（ensureLocalParserCurrent）接着补。
 */
export class LocalBookContentFill {
  private static readonly BATCH_SIZE: number = 16;
  /** 导入或打开书后稍等再开始，不和开书、首屏排版抢时间。 */
  private static readonly START_DELAY_MS: number = 2000;
  private static queue: string[] = [];
  private static draining: boolean = false;
  /** 本进程里已确认补齐的书；重新解析时用 force 清掉。 */
  private static completed: Set<string> = new Set<string>();

  static schedule(bookUrl: string, force: boolean = false): void {
    if (!bookUrl) return;
    if (force) LocalBookContentFill.completed.delete(bookUrl);
    if (LocalBookContentFill.completed.has(bookUrl) || LocalBookContentFill.queue.includes(bookUrl)) return;
    LocalBookContentFill.queue.push(bookUrl);
    if (LocalBookContentFill.draining) return;
    LocalBookContentFill.draining = true;
    setTimeout((): void => {
      LocalBookContentFill.drain();
    }, LocalBookContentFill.START_DELAY_MS);
  }

  private static async drain(): Promise<void> {
    try {
      while (LocalBookContentFill.queue.length > 0) {
        const bookUrl = LocalBookContentFill.queue[0];
        try {
          await LocalBookContentFill.fillBook(bookUrl);
        } catch (error) {
          console.warn('[LocalBookContentFill] fill failed:', bookUrl, error);
        }
        LocalBookContentFill.queue.shift();
      }
    } finally {
      LocalBookContentFill.draining = false;
    }
  }

  private static async fillBook(bookUrl: string): Promise<void> {
    const book = await LocalBookContentFill.fillableBook(bookUrl, '');
    if (!book) return;
    const extractRoot = book.getVariable('localExtractRoot');
    if (book.totalChapterNum > 0 && await appDb.countStoredChapterContents(bookUrl) >= book.totalChapterNum) {
      LocalBookContentFill.completed.add(bookUrl);
      return;
    }
    const chapters = await appDb.getBookChapters(bookUrl);
    const stored = await appDb.getStoredChapterIndexes(bookUrl);
    const start = Math.max(0, Math.min(book.durChapterIndex, chapters.length - 1));
    const missing: BookChapter[] = [];
    for (let offset = 0; offset < chapters.length; offset++) {
      const chapter = chapters[(start + offset) % chapters.length];
      if (!stored.has(chapter.index)) missing.push(chapter);
    }
    for (let offset = 0; offset < missing.length; offset += LocalBookContentFill.BATCH_SIZE) {
      // 每批之前确认书还在、没有被重新解析；写库时还会逐章核对章节变量。
      if (offset > 0 && !await LocalBookContentFill.fillableBook(bookUrl, extractRoot)) return;
      const batch = missing.slice(offset, offset + LocalBookContentFill.BATCH_SIZE);
      let converted: LocalChapterConvertResult;
      try {
        converted = await LocalChapterConvertTask.convert(extractRoot,
          batch.map((chapter: BookChapter): string => chapter.variable),
          batch.map((chapter: BookChapter): string => chapter.resourceUrl));
      } catch (error) {
        // 线程池出故障时不退回主线程硬转：缺的章节阅读时照样会转换，下次打开再补。
        console.warn('[LocalBookContentFill] convert task failed:', bookUrl, error);
        return;
      }
      await appDb.fillLocalChapterContents(bookUrl, batch, converted.contents, converted.chars);
    }
    LocalBookContentFill.completed.add(bookUrl);
  }

  /** 需要补正文的本地书；不是本地 EPUB/MOBI、正在重新解析、或解压目录变了（expectedRoot 非空时）返回 null。 */
  private static async fillableBook(bookUrl: string, expectedRoot: string): Promise<Book | null> {
    const book = await appDb.getBook(bookUrl);
    if (!book || book.origin !== 'local' || book.type !== 2 || book.getVariable('localFormat') === 'pdf') {
      LocalBookContentFill.completed.add(bookUrl);
      return null;
    }
    if (book.getVariable('localParserVersion') === 'importing') return null;
    const extractRoot = book.getVariable('localExtractRoot');
    if (!extractRoot || (expectedRoot && extractRoot !== expectedRoot)) return null;
    return book;
  }
}
