import taskpool from '@ohos.taskpool';
import fs from '@ohos.file.fs';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

/** 后台线程里同步读文件算 SHA-256，返回小写十六进制。 */
@Concurrent
function sha256FileInTask(path: string): string {
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  const digest = cryptoFramework.createMd('SHA256');
  const buffer = new ArrayBuffer(1024 * 1024);
  try {
    while (true) {
      const readSize = fs.readSync(file.fd, buffer);
      if (readSize <= 0) break;
      digest.updateSync({ data: new Uint8Array(buffer, 0, readSize) });
    }
    const data = digest.digestSync().data;
    let result = '';
    for (const byte of data) result += byte.toString(16).padStart(2, '0');
    return result;
  } finally {
    fs.closeSync(file);
  }
}

export class FileHashTask {
  /** 整本书的指纹放到 TaskPool：主线程上一块块异步读再算，大文件要占好几秒。出错时抛出，由调用方退回。 */
  static async sha256(path: string): Promise<string> {
    const value = await taskpool.execute(sha256FileInTask, path);
    if (typeof value !== 'string' || !value) throw new Error('文件指纹没有结果');
    return value;
  }
}
