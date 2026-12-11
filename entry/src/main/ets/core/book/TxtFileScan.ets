import fs from '@ohos.file.fs';
import util from '@ohos.util';
import { TxtChapterMatcher } from './TxtTocRules';
import { TxtChapterScanner, TxtChapterSink } from './TxtChapterScanner';

/** 一批切好的章节：标题、正文（可能为空串）、正文字数（空正文按标题数，与写库时一致）、所在卷（见 TxtChapterSink）。 */
export class TxtChapterBatch {
  titles: string[] = [];
  bodies: string[] = [];
  chars: number[] = [];
  volumes: string[] = [];
}

/** 按块读 TXT 文件、解码后交给 TxtChapterScanner。解码器自己留住流里不完整的尾字节，读缓冲区每块复用。 */
export class TxtFileScan {
  static readonly READ_CHUNK_BYTES: number = 256 * 1024;

  /** 同步读整本：只能在后台线程里用。 */
  static scanSync(path: string, charset: string, matcher: TxtChapterMatcher, sink: TxtChapterSink): void {
    const scanner = new TxtChapterScanner(matcher, sink);
    const decoder = util.TextDecoder.create(charset || 'utf-8');
    const buffer = new ArrayBuffer(TxtFileScan.READ_CHUNK_BYTES);
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      while (true) {
        const readSize = fs.readSync(file.fd, buffer);
        if (readSize <= 0) break;
        scanner.feed(decoder.decodeWithStream(new Uint8Array(buffer, 0, readSize), { stream: true }));
      }
      scanner.finish(decoder.decodeWithStream(new Uint8Array(0), { stream: false }));
    } finally {
      fs.closeSync(file);
    }
  }

  /** 主线程版：异步读，每块之后调用 pause（可在里面让出或写库）。 */
  static async scan(path: string, charset: string, matcher: TxtChapterMatcher, sink: TxtChapterSink,
    pause: () => Promise<void>): Promise<void> {
    const scanner = new TxtChapterScanner(matcher, sink);
    const decoder = util.TextDecoder.create(charset || 'utf-8');
    const buffer = new ArrayBuffer(TxtFileScan.READ_CHUNK_BYTES);
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      while (true) {
        const readSize = await fs.read(file.fd, buffer);
        if (readSize <= 0) break;
        scanner.feed(decoder.decodeWithStream(new Uint8Array(buffer, 0, readSize), { stream: true }));
        await pause();
      }
      scanner.finish(decoder.decodeWithStream(new Uint8Array(0), { stream: false }));
      await pause();
    } finally {
      await fs.close(file);
    }
  }
}
