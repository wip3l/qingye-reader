import fs from '@ohos.file.fs';
import { util } from '@kit.ArkTS';
import { MimoPolicy } from '../../core/mimo/MimoPolicy';

/**
 * 自己的嗓音的样本文件：filesDir/mimo_voice_samples/样本 id.wav 或 .mp3，随“设置与资源”备份。
 * 复刻请求每次都要带上样本（data URI），最近用过的几条留在内存里，免得每段正文都重新读盘编码。
 */
export class MimoVoiceSamples {
  /** 官方要求 base64 后不超过 10 MB；导入时就挡在 6 MB，留出余量也让每次请求小一些。 */
  static readonly MAX_BYTES: number = 6 * 1024 * 1024;
  /** 设计候选存成样本时只留前 12 秒：复刻够用，每次请求约 0.75 MB。 */
  static readonly DESIGN_PCM_BYTES: number = 12 * 48000;
  private static cache: Map<string, string> = new Map<string, string>();

  static dir(): string {
    const base = AppStorage.get<string>('appFilesDir');
    if (!base) throw new Error('应用存储尚未就绪');
    const path = base + '/mimo_voice_samples';
    if (!fs.accessSync(path)) fs.mkdirSync(path, true);
    return path;
  }
  private static path(id: string, mime: string): string {
    return MimoVoiceSamples.dir() + '/' + id + (mime === 'audio/mpeg' ? '.mp3' : '.wav');
  }
  private static existing(id: string): string {
    for (const mime of ['audio/wav', 'audio/mpeg']) {
      const path = MimoVoiceSamples.path(id, mime);
      if (fs.accessSync(path)) return path;
    }
    return '';
  }
  static exists(id: string): boolean { return !!MimoVoiceSamples.existing(id); }
  static newId(): string { return 'v' + Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36); }
  /** 设计候选（24 kHz PCM）存成 wav 样本，返回秒数。 */
  static saveDesign(id: string, pcm: Uint8Array): number {
    const kept = pcm.subarray(0, Math.min(pcm.length, MimoVoiceSamples.DESIGN_PCM_BYTES) & ~1);
    MimoVoiceSamples.write(MimoVoiceSamples.path(id, 'audio/wav'), MimoPolicy.wavFile(kept));
    return Math.round(kept.length / 4800) / 10;
  }
  static saveImport(id: string, bytes: Uint8Array, mime: string): void {
    if (bytes.length > MimoVoiceSamples.MAX_BYTES) throw new Error('录音文件过大，请截取 30 秒以内的片段');
    MimoVoiceSamples.write(MimoVoiceSamples.path(id, mime), bytes);
  }
  private static write(path: string, bytes: Uint8Array): void {
    const temporary = path + '.tmp';
    const file = fs.openSync(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try { fs.writeSync(file.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength)); }
    finally { fs.closeSync(file); }
    fs.renameSync(temporary, path);
  }
  static read(id: string): Uint8Array {
    const path = MimoVoiceSamples.existing(id);
    if (!path) throw new Error('这个嗓音的样本已删除，请在“我的嗓音”里重新设计或导入');
    const size = fs.statSync(path).size;
    if (size <= 0 || size > MimoVoiceSamples.MAX_BYTES) throw new Error('嗓音样本已损坏，请重新设计或导入');
    const buffer = new ArrayBuffer(size);
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try { if (fs.readSync(file.fd, buffer) !== size) throw new Error('嗓音样本读取失败'); } finally { fs.closeSync(file); }
    return new Uint8Array(buffer);
  }
  /** 复刻请求里的 audio.voice：data:{MIME};base64,…… */
  static dataUri(id: string): string {
    const hit = MimoVoiceSamples.cache.get(id);
    if (hit) { MimoVoiceSamples.cache.delete(id); MimoVoiceSamples.cache.set(id, hit); return hit; }
    const bytes = MimoVoiceSamples.read(id);
    const mime = MimoPolicy.sniffAudio(bytes).mime;
    if (!mime) throw new Error('嗓音样本已损坏，请重新设计或导入');
    const uri = 'data:' + mime + ';base64,' + new util.Base64Helper().encodeToStringSync(bytes);
    MimoVoiceSamples.cache.set(id, uri);
    while (MimoVoiceSamples.cache.size > 4) {
      const oldest = MimoVoiceSamples.cache.keys().next().value as string;
      MimoVoiceSamples.cache.delete(oldest);
    }
    return uri;
  }
  static remove(id: string): void {
    MimoVoiceSamples.cache.delete(id);
    for (const mime of ['audio/wav', 'audio/mpeg']) {
      try { fs.unlinkSync(MimoVoiceSamples.path(id, mime)); } catch (_) {}
    }
  }
  /** 备份恢复后样本文件可能整批换掉：丢掉内存里的旧编码。 */
  static reset(): void { MimoVoiceSamples.cache.clear(); }
}
