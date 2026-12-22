import taskpool from '@ohos.taskpool';
import { EpubContentScaleReader } from '../book/EpubContentScaleReader';

@Concurrent
function readEpubContentScaleInTask(extractRoot: string, chapters: string): string {
  return JSON.stringify(EpubContentScaleReader.read(extractRoot, JSON.parse(chapters) as string[][][]));
}

export class EpubContentScaleTask {
  /** 各章的起点表；读不出来（文件不在了、线程池故障）时返回空数组，不退回主线程算：上千章的书会卡住翻页。 */
  static async read(extractRoot: string, chapters: string[][][]): Promise<number[]> {
    try {
      const value = await taskpool.execute(readEpubContentScaleInTask, extractRoot, JSON.stringify(chapters));
      return typeof value === 'string' && value ? JSON.parse(value) as number[] : [];
    } catch (error) {
      console.warn('[EpubContentScaleTask] failed:', error);
      return [];
    }
  }
}
