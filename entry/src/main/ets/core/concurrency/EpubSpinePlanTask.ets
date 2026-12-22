import taskpool from '@ohos.taskpool';
import { CooperativeScheduler } from '@legado/sourceengine';
import { EpubTocEntry } from '../book/EpubChapterPlanner';
import { EpubFileScan, EpubSpineFile, EpubSpinePlan, EpubSpinePlanner, EpubSpineRange } from '../book/EpubSpinePlanner';

/** 后台线程里分章：同步读文件，不用让出。参数和结果都走 JSON。 */
@Concurrent
async function planEpubSpineInTask(filesJson: string, tocJson: string, extractRoot: string,
  bookTitle: string): Promise<string> {
  const files = JSON.parse(filesJson) as EpubSpineFile[];
  const toc = JSON.parse(tocJson) as EpubTocEntry[];
  const plan = await EpubSpinePlanner.plan(files, toc, extractRoot, bookTitle, true,
    (): Promise<void> => Promise.resolve());
  return JSON.stringify(plan);
}

/** 后台线程里扫描 spine 里 [from, to) 这一段文件。 */
@Concurrent
async function scanEpubSpineInTask(filesJson: string, tocJson: string, extractRoot: string, bookTitle: string,
  from: number, to: number): Promise<string> {
  const files = (JSON.parse(filesJson) as EpubSpineFile[]).slice(from, to);
  const toc = JSON.parse(tocJson) as EpubTocEntry[];
  return JSON.stringify(await EpubSpinePlanner.scanRange(files, toc, extractRoot, bookTitle));
}

/** 后台线程里把各段扫描结果按顺序拼成章节。 */
@Concurrent
async function combineEpubSpineInTask(filesJson: string, tocJson: string, extractRoot: string,
  scanJsons: string[]): Promise<string> {
  const files = JSON.parse(filesJson) as EpubSpineFile[];
  const toc = JSON.parse(tocJson) as EpubTocEntry[];
  const scans: EpubFileScan[] = [];
  for (const text of scanJsons) {
    for (const scan of JSON.parse(text) as EpubFileScan[]) scans.push(scan);
  }
  return JSON.stringify(await EpubSpinePlanner.combine(files, toc, scans, extractRoot));
}

export class EpubSpinePlanTask {
  /** 退回主线程时，连续占用主线程的时长上限，超过后让出一次。 */
  private static readonly SLICE_MS: number = 32;
  /** 同时扫描的线程数。 */
  private static readonly SCAN_LANES: number = 4;
  /** 分成比线程数更多的段：大小核快慢不同，先做完的线程接着取下一段。 */
  private static readonly SCAN_RANGES: number = 12;

  /**
   * 分章放到 TaskPool：上千个正文文件在主线程上逐个异步读、再让出，比后台线程同步读慢得多，还会拖慢界面。
   * 文件多的书分给几个线程扫描；这条路出错时改用一个线程，线程池本身出故障时退回主线程，按时间片让出。
   */
  static async plan(files: EpubSpineFile[], toc: EpubTocEntry[], extractRoot: string,
    bookTitle: string): Promise<EpubSpinePlan> {
    const filesJson = JSON.stringify(files);
    const tocJson = JSON.stringify(toc);
    let text = '';
    const ranges = EpubSpinePlanner.scanRanges(files, EpubSpinePlanTask.SCAN_RANGES);
    if (ranges.length > 1) {
      try {
        text = await EpubSpinePlanTask.planInLanes(filesJson, tocJson, extractRoot, bookTitle, ranges);
      } catch (error) {
        console.warn('[EpubSpinePlanTask] parallel scan failed, plan in one task:', error);
      }
    }
    if (!text) {
      try {
        const value = await taskpool.execute(planEpubSpineInTask, filesJson, tocJson, extractRoot, bookTitle);
        text = typeof value === 'string' ? value : '';
      } catch (error) {
        console.warn('[EpubSpinePlanTask] TaskPool failed, plan on the main thread:', error);
      }
    }
    if (text) return JSON.parse(text) as Object as EpubSpinePlan;
    let sliceStart = Date.now();
    return await EpubSpinePlanner.plan(files, toc, extractRoot, bookTitle, false, async (): Promise<void> => {
      if (Date.now() - sliceStart < EpubSpinePlanTask.SLICE_MS) return;
      // 不能用 0ms 定时器：预读好的文件不再经过原生回调，0ms 定时器在同一轮定时器处理里又到期，整本导入连成一个任务。
      await CooperativeScheduler.yieldToEventLoop();
      sliceStart = Date.now();
    });
  }

  private static async planInLanes(filesJson: string, tocJson: string, extractRoot: string, bookTitle: string,
    ranges: EpubSpineRange[]): Promise<string> {
    const scans: string[] = new Array<string>(ranges.length).fill('');
    let next = 0;
    const lane = async (): Promise<void> => {
      while (next < ranges.length) {
        const index = next++;
        try {
          const value = await taskpool.execute(scanEpubSpineInTask, filesJson, tocJson, extractRoot, bookTitle,
            ranges[index].from, ranges[index].to);
          if (typeof value !== 'string' || !value) throw new Error('扫描没有结果');
          scans[index] = value;
        } catch (error) {
          // 有一段失败就要整本改走一个线程，其余的段不用再取。
          next = ranges.length;
          throw error as Error;
        }
      }
    };
    const lanes: Promise<void>[] = [];
    for (let i = 0; i < EpubSpinePlanTask.SCAN_LANES; i++) lanes.push(lane());
    await Promise.all(lanes);
    const plan = await taskpool.execute(combineEpubSpineInTask, filesJson, tocJson, extractRoot, scans);
    return typeof plan === 'string' ? plan : '';
  }
}
