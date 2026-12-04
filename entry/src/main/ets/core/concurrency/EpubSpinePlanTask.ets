import taskpool from '@ohos.taskpool';
import { CooperativeScheduler } from '@legado/sourceengine';
import { EpubTocEntry } from '../book/EpubChapterPlanner';
import { EpubSpineFile, EpubSpinePlan, EpubSpinePlanner } from '../book/EpubSpinePlanner';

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

export class EpubSpinePlanTask {
  /** 退回主线程时，连续占用主线程的时长上限，超过后让出一次。 */
  private static readonly SLICE_MS: number = 32;

  /**
   * 分章放到 TaskPool：上千个正文文件在主线程上逐个异步读、再让出，比后台线程同步读慢得多，还会拖慢界面。
   * 线程池本身出故障时退回主线程，按时间片让出。
   */
  static async plan(files: EpubSpineFile[], toc: EpubTocEntry[], extractRoot: string,
    bookTitle: string): Promise<EpubSpinePlan> {
    let text = '';
    try {
      const value = await taskpool.execute(planEpubSpineInTask, JSON.stringify(files), JSON.stringify(toc),
        extractRoot, bookTitle);
      text = typeof value === 'string' ? value : '';
    } catch (error) {
      console.warn('[EpubSpinePlanTask] TaskPool failed, plan on the main thread:', error);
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
}
