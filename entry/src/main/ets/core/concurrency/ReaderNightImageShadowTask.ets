import taskpool from '@ohos.taskpool';
import { ReaderNightImagePixels } from '../reader/ReaderNightImagePixels';

/** 原图用 ArkTS 再算一遍，与原生结果逐字节比；返回 [第一个不同的字节下标（相同为 -1）, ArkTS 用时毫秒]。 */
@Concurrent
function compareNightImageInTask(original: ArrayBuffer, processed: ArrayBuffer, mode: string): number[] {
  const startedAt = Date.now();
  const expected = new Uint8Array(original);
  ReaderNightImagePixels.apply(expected, mode);
  const elapsed = Date.now() - startedAt;
  const actual = new Uint8Array(processed);
  let at = actual.length === expected.length ? -1 : Math.min(actual.length, expected.length);
  if (at < 0) {
    for (let i = 0; i < expected.length; i++) {
      if (actual[i] !== expected[i]) {
        at = i;
        break;
      }
    }
  }
  return [at, elapsed];
}

/**
 * 调试包夜间插图的影子比对放到 TaskPool：一张大插图用 ArkTS 整张算要一两百毫秒，放在主线程会让翻到插图的那一下卡住，
 * 量出来的流畅度也不是正式包的样子。两块缓冲区都转移给后台线程，调用方之后不能再用。
 */
export class ReaderNightImageShadowTask {
  static async compare(original: ArrayBuffer, processed: ArrayBuffer, mode: string): Promise<number[]> {
    const task = new taskpool.Task(compareNightImageInTask, original, processed, mode);
    task.setTransferList([original, processed]);
    return await taskpool.execute(task, taskpool.Priority.IDLE) as number[];
  }
}
