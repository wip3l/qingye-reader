import taskpool from '@ohos.taskpool';
import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

/** 一批字符串各自的 SHA-256（小写十六进制），与 CloudSyncCoordinator.digest 结果相同。 */
@Concurrent
function digestTextsInTask(texts: string[]): string[] {
  // 并发函数里只能用导入的和局部的变量。
  const encoder = new util.TextEncoder();
  const result: string[] = [];
  for (const text of texts) {
    const md = cryptoFramework.createMd('SHA256');
    md.updateSync({ data: encoder.encodeInto(text) });
    const data = md.digestSync().data;
    let hex = '';
    for (const byte of data) {
      hex += byte.toString(16).padStart(2, '0');
    }
    result.push(hex);
  }
  return result;
}

/**
 * 云同步每次要给全部书、书源、书签等实体的内容算摘要，几千个 SHA-256 放在主线程上，
 * 离开阅读页、回到前台时书架会卡一下。放到后台线程里算，主线程只等结果。
 */
export class CloudSyncHashTask {
  static async digestAll(texts: string[]): Promise<string[]> {
    if (texts.length === 0) return [];
    const task = new taskpool.Task(digestTextsInTask, texts);
    const value = await taskpool.execute(task, taskpool.Priority.LOW) as string[];
    if (!Array.isArray(value) || value.length !== texts.length) throw new Error('同步摘要计算没有结果');
    return value;
  }
}
