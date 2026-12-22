import taskpool from '@ohos.taskpool';
import { EpubPackageInfo, EpubPackageReader } from '../book/EpubPackageReader';

/** 后台线程里读 OPF 和目录；书本身的问题（缺 OPF、XML 损坏）放进 error 字段带回，不当成线程池故障。 */
@Concurrent
function readEpubPackageInTask(extractRoot: string): string {
  try {
    return JSON.stringify(EpubPackageReader.read(extractRoot));
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    const failure: Record<string, string> = {};
    failure['error'] = message || 'EPUB 解析失败';
    return JSON.stringify(failure);
  }
}

export class EpubPackageTask {
  /** 线程池本身出故障时退回当前线程执行。 */
  static async read(extractRoot: string): Promise<EpubPackageInfo> {
    let text = '';
    try {
      const value = await taskpool.execute(readEpubPackageInTask, extractRoot);
      text = typeof value === 'string' ? value : '';
    } catch (error) {
      console.warn('[EpubPackageTask] TaskPool failed, read on the current thread:', error);
    }
    if (!text) return EpubPackageReader.read(extractRoot);
    const parsed = JSON.parse(text) as Record<string, Object>;
    if (typeof parsed['error'] === 'string') throw new Error(parsed['error'] as string);
    return parsed as Object as EpubPackageInfo;
  }
}
