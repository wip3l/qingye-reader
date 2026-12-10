// 草稿打包：优先交给后台线程，起不来（例如页面的安全策略不让）时退回界面线程同步打包，内容一样。
import { writeZip, type FileMap } from '../core/packageIo.ts';

type Waiter = { resolve: (bytes: Uint8Array) => void; reject: (error: Error) => void };

let worker: Worker | null | undefined;
let seq = 0;
const waiting = new Map<number, Waiter>();

function failAll(message: string): void {
  for (const waiter of waiting.values()) waiter.reject(new Error(message));
  waiting.clear();
}

function draftWorker(): Worker | null {
  if (worker !== undefined) return worker;
  try {
    const created = new Worker(new URL('./draftWorker.ts', import.meta.url));
    created.onmessage = (event: MessageEvent<{ id: number; bytes?: Uint8Array; error?: string }>) => {
      const waiter = waiting.get(event.data.id);
      if (!waiter) return;
      waiting.delete(event.data.id);
      if (event.data.bytes) waiter.resolve(event.data.bytes);
      else waiter.reject(new Error(event.data.error || '草稿打包失败'));
    };
    // 脚本加载失败（安全策略、文件缺失）后不再用后台线程。
    created.onerror = (event) => {
      event.preventDefault();
      worker = null;
      created.terminate();
      failAll('后台线程不可用');
    };
    worker = created;
  } catch (_) {
    worker = null;
  }
  return worker;
}

export async function zipDraft(files: FileMap): Promise<Uint8Array> {
  const target = draftWorker();
  if (target) {
    try {
      return await new Promise<Uint8Array>((resolve, reject) => {
        const id = ++seq;
        waiting.set(id, { resolve, reject });
        // 素材字节是工程里正在用的，只能复制过去，不能转移。
        target.postMessage({ id, entries: [...files.entries()] });
      });
    } catch (_) {
      // 退回下面的同步打包。
    }
  }
  return writeZip(files, true);
}
