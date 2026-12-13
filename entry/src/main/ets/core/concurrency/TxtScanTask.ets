import taskpool from '@ohos.taskpool';
import { CooperativeScheduler } from '@legado/sourceengine';
import { ChapterWordCounts } from '../book/ChapterWordCounts';
import { TxtChapterBatch, TxtFileScan } from '../book/TxtFileScan';
import { TxtChapterMatcher, TxtTocResolvedRule, TxtTocRules } from '../book/TxtTocRules';

/**
 * 后台线程里切 TXT：每攒够一批就用 sendData 发回主线程写库，整本正文不会同时堆在内存里。
 * 返回切出的章节数，主线程据此确认每一批都收到了。
 */
@Concurrent
function scanTxtInTask(path: string, charset: string, ruleJson: string, batchChapters: number,
  batchChars: number): number {
  const matcher = new TxtChapterMatcher(JSON.parse(ruleJson) as TxtTocResolvedRule);
  let titles: string[] = [];
  let bodies: string[] = [];
  let chars: number[] = [];
  let volumes: string[] = [];
  let pendingChars = 0;
  let total = 0;
  let readBytes = 0;
  const flush = (): void => {
    if (titles.length === 0) return;
    taskpool.Task.sendData(titles, bodies, chars, volumes, readBytes);
    titles = [];
    bodies = [];
    chars = [];
    volumes = [];
    pendingChars = 0;
  };
  TxtFileScan.scanSync(path, charset, matcher, (title: string, body: string, volume: string): void => {
    titles.push(title);
    bodies.push(body);
    chars.push(ChapterWordCounts.count(body || title));
    volumes.push(volume);
    pendingChars += body.length;
    total++;
    if (titles.length >= batchChapters || pendingChars >= batchChars) flush();
  }, (bytes: number): void => {
    readBytes = bytes;
  });
  flush();
  return total;
}

/** 目录规则预览：后台线程里切一遍，只回传统计和开头几章。 */
@Concurrent
function previewTxtInTask(path: string, charset: string, ruleJson: string, sampleCount: number,
  shortChars: number): string {
  const matcher = new TxtChapterMatcher(JSON.parse(ruleJson) as TxtTocResolvedRule);
  const wordSplit = matcher.isWordSplit();
  let chapterCount = 0;
  let totalChars = 0;
  let shortCount = 0;
  let matchedTitle = false;
  const titles: string[] = [];
  const lengths: number[] = [];
  TxtFileScan.scanSync(path, charset, matcher, (title: string, body: string): void => {
    chapterCount++;
    totalChars += body.length;
    if (body.length < shortChars) shortCount++;
    if (!wordSplit && title !== '正文' && !title.startsWith('正文（')) matchedTitle = true;
    if (titles.length < sampleCount) {
      titles.push(title);
      lengths.push(body.length);
    }
  });
  const result: Record<string, Object> = {};
  result['chapterCount'] = chapterCount;
  result['totalChars'] = totalChars;
  result['shortCount'] = shortCount;
  result['noTitleMatched'] = !wordSplit && !matchedTitle;
  result['titles'] = titles;
  result['lengths'] = lengths;
  return JSON.stringify(result);
}

/** 预览结果，字段与 previewTxtInTask 拼的对象一致。 */
export class TxtScanPreview {
  chapterCount: number = 0;
  totalChars: number = 0;
  shortCount: number = 0;
  noTitleMatched: boolean = false;
  titles: string[] = [];
  lengths: number[] = [];
}

export class TxtScanTask {
  /** 一批最多多少章、多少字：批越大写库的事务越少，但主线程一次收到的数据越多。 */
  private static readonly BATCH_CHAPTERS: number = 256;
  private static readonly BATCH_CHARS: number = 512 * 1024;
  /** 退回主线程时连续占用主线程的时长上限。 */
  private static readonly SLICE_MS: number = 32;

  /**
   * 切章放到 TaskPool：整本书在主线程上逐行扫描，大书会卡住界面好几秒。onBatch 按顺序一批一批调用，
   * 前一批处理完才处理下一批（写库在里面做）。线程池本身出故障、一批都还没收到时退回主线程分片执行。
   */
  static async scan(path: string, charset: string, resolved: TxtTocResolvedRule,
    onBatch: (batch: TxtChapterBatch) => Promise<void>): Promise<void> {
    let chain: Promise<void> = Promise.resolve();
    let received = 0;
    let expected = -1;
    let allReceived: (() => void) | null = null;
    const task = new taskpool.Task(scanTxtInTask, path, charset, JSON.stringify(resolved),
      TxtScanTask.BATCH_CHAPTERS, TxtScanTask.BATCH_CHARS);
    task.onReceiveData((titles: string[], bodies: string[], chars: number[], volumes: string[],
      bytes: number): void => {
      const batch = new TxtChapterBatch();
      batch.titles = titles;
      batch.bodies = bodies;
      batch.chars = chars;
      batch.volumes = volumes || [];
      batch.bytes = typeof bytes === 'number' ? bytes : -1;
      chain = chain.then((): Promise<void> => onBatch(batch));
      received += titles.length;
      if (allReceived && received >= expected) allReceived();
    });
    let total = -1;
    try {
      const value = await taskpool.execute(task);
      total = typeof value === 'number' ? value : -1;
    } catch (error) {
      if (received > 0) throw error as Error;
      console.warn('[TxtScanTask] TaskPool failed, scan on the main thread:', error);
    }
    if (total >= 0) {
      // 结果和最后几批数据走不同的通道，等每一批都到了再收尾。
      if (received < total) {
        expected = total;
        await new Promise<void>((resolve: () => void): void => {
          allReceived = resolve;
        });
      }
      await chain;
      return;
    }
    await TxtScanTask.scanOnMainThread(path, charset, resolved, onBatch);
  }

  private static async scanOnMainThread(path: string, charset: string, resolved: TxtTocResolvedRule,
    onBatch: (batch: TxtChapterBatch) => Promise<void>): Promise<void> {
    let batch = new TxtChapterBatch();
    let sliceStart = Date.now();
    let readBytes = 0;
    await TxtFileScan.scan(path, charset, new TxtChapterMatcher(resolved),
      (title: string, body: string, volume: string): void => {
      batch.bytes = readBytes;
      batch.titles.push(title);
      batch.bodies.push(body);
      batch.chars.push(ChapterWordCounts.count(body || title));
      batch.volumes.push(volume);
    }, async (): Promise<void> => {
      if (batch.titles.length >= TxtScanTask.BATCH_CHAPTERS) {
        const full = batch;
        batch = new TxtChapterBatch();
        await onBatch(full);
      }
      if (Date.now() - sliceStart < TxtScanTask.SLICE_MS) return;
      await CooperativeScheduler.yieldToEventLoop();
      sliceStart = Date.now();
    }, (bytes: number): void => {
      readBytes = bytes;
    });
    if (batch.titles.length > 0) await onBatch(batch);
  }

  /** 目录规则预览，同样在 TaskPool 里切；线程池出故障时退回主线程。 */
  static async preview(path: string, charset: string, resolved: TxtTocResolvedRule,
    sampleCount: number): Promise<TxtScanPreview> {
    try {
      const value = await taskpool.execute(previewTxtInTask, path, charset, JSON.stringify(resolved), sampleCount,
        TxtTocRules.SHORT_CHAPTER_CHARS);
      if (typeof value === 'string' && value) return JSON.parse(value) as Object as TxtScanPreview;
    } catch (error) {
      console.warn('[TxtScanTask] TaskPool preview failed, scan on the main thread:', error);
    }
    const preview = new TxtScanPreview();
    const matcher = new TxtChapterMatcher(resolved);
    const wordSplit = matcher.isWordSplit();
    let matchedTitle = false;
    let sliceStart = Date.now();
    await TxtFileScan.scan(path, charset, matcher, (title: string, body: string): void => {
      preview.chapterCount++;
      preview.totalChars += body.length;
      if (body.length < TxtTocRules.SHORT_CHAPTER_CHARS) preview.shortCount++;
      if (!wordSplit && title !== '正文' && !title.startsWith('正文（')) matchedTitle = true;
      if (preview.titles.length < sampleCount) {
        preview.titles.push(title);
        preview.lengths.push(body.length);
      }
    }, async (): Promise<void> => {
      if (Date.now() - sliceStart < TxtScanTask.SLICE_MS) return;
      await CooperativeScheduler.yieldToEventLoop();
      sliceStart = Date.now();
    });
    preview.noTitleMatched = !wordSplit && !matchedTitle;
    return preview;
  }
}
