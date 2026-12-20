import fs from '@ohos.file.fs';
import http from '@ohos.net.http';
import statvfs from '@ohos.file.statvfs';
import { AudioDownloadTask, AudioOfflineStore } from '../core/book/AudioOfflineStore';
import { AudioOfflinePolicy, HlsPlaylist, HlsSegment, HlsVariant } from '../core/book/AudioOfflinePolicy';
import { streamReadTimeout } from '../platform/HttpTimeouts';

/**
 * 看剧时“缓冲整集”：把下一集整个下载到 cacheDir/video_next 下的临时文件，切过去时从本机文件播放，
 * 断网也能看完。只是临时文件：不登记、不续传，播放页离开或用不上时就删掉，进播放页时清掉残留。
 * 直链整段下载；m3u8 借用有声书离线下载的分片读取与 AES-128 解密（AudioOfflineStore），按顺序拼成一个文件。
 */
export class VideoEpisodeCache {
  static readonly CANCELED: string = '已取消';
  /** 一集超过这个大小就不整集缓存了（多半是长视频），切集时照常在线播。 */
  static readonly MAX_BYTES: number = 300 * 1024 * 1024;
  /** 下载前至少留出的可用空间。 */
  private static readonly MIN_FREE_BYTES: number = 500 * 1024 * 1024;
  private static readonly SEGMENT_CONCURRENCY: number = 3;
  /** 有多种码率时取不超过这个码率里最高的一档；都超过就取最低的。 */
  private static readonly PREFERRED_MAX_BANDWIDTH: number = 3000000;
  private static seq: number = 0;

  static directory(): string {
    const root = AppStorage.get<string>('appCacheDir') || '';
    return root ? `${root}/video_next` : '';
  }

  static isLocal(url: string): boolean {
    return url.startsWith('/');
  }

  /** 删掉所有残留的临时文件。 */
  static clearAll(): void {
    const dir = VideoEpisodeCache.directory();
    if (!dir) return;
    try {
      if (!fs.accessSync(dir)) return;
      for (const name of fs.listFileSync(dir)) VideoEpisodeCache.remove(`${dir}/${name}`);
    } catch (error) {
      console.warn('[VideoEpisodeCache] clear failed:', (error as Error).message);
    }
  }

  static remove(path: string): void {
    if (!path) return;
    fs.unlink(path).catch((): void => {});
  }

  /**
   * 下载一集，返回本机文件路径。shouldCancel 返回 true 时尽快停下并抛出 CANCELED；
   * onProgress 的 fraction 为 0～1，算不出来时为 -1。
   */
  static async download(url: string, headers: Record<string, string>, shouldCancel: () => boolean,
    onProgress: (received: number, total: number, fraction: number) => void): Promise<string> {
    const dir = VideoEpisodeCache.directory();
    if (!dir) throw new Error('没有缓存目录');
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    await VideoEpisodeCache.ensureFreeSpace(dir, 0);
    const base = `${dir}/${Date.now()}_${++VideoEpisodeCache.seq}`;
    const partPath = `${base}.part`;
    try {
      let extension = '';
      if (/\.m3u8(?:[?#]|$)/i.test(url)) {
        extension = await VideoEpisodeCache.downloadSegmented(url, '', headers, partPath, shouldCancel, onProgress);
      } else {
        const direct = await VideoEpisodeCache.downloadDirect(url, headers, partPath, shouldCancel, onProgress);
        extension = direct.playlist ?
          await VideoEpisodeCache.downloadSegmented(url, direct.playlist, headers, partPath, shouldCancel, onProgress) :
          direct.extension;
      }
      const finalPath = `${base}.${extension}`;
      fs.renameSync(partPath, finalPath);
      return finalPath;
    } catch (error) {
      VideoEpisodeCache.remove(partPath);
      throw error as Error;
    }
  }

  private static async downloadDirect(url: string, headers: Record<string, string>, partPath: string,
    shouldCancel: () => boolean, onProgress: (received: number, total: number, fraction: number) => void
  ): Promise<DirectVideoResult> {
    const output = await fs.open(partPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    const client = http.createHttp();
    const result = new DirectVideoResult();
    let received = 0;
    let total = 0;
    let contentType = '';
    let failure = '';
    let timer = -1;
    let writeChain: Promise<void> = Promise.resolve();
    try {
      await new Promise<void>((resolve, reject): void => {
        let ended = false;
        let accepted = false;
        let sniffed = false;
        let playlistText = '';
        const fail = (message: string): void => {
          if (failure) return;
          failure = message;
          reject(new Error(message));
          try { client.destroy(); } catch (_) {}
        };
        const complete = (): void => {
          if (!ended || !accepted || failure) return;
          writeChain.then((): void => {
            if (failure) return;
            if (playlistText) result.playlist = playlistText.trim();
            else if (received < 64 * 1024) fail('返回的内容过小，不是视频');
            else if (total > 0 && received !== total) fail('视频下载不完整');
            resolve();
          });
        };
        client.on('headersReceive', (value: Object): void => {
          const map = (value || {}) as Record<string, Object>;
          contentType = AudioOfflineStore.header(map, 'content-type').toLowerCase();
          total = AudioOfflineStore.header(map, 'content-encoding') ? 0 :
            Math.max(0, Number(AudioOfflineStore.header(map, 'content-length')) || 0);
          if (/^(?:text\/html|application\/(?:json|xml))/.test(contentType)) fail('返回的不是视频');
          else if (total > VideoEpisodeCache.MAX_BYTES) fail('视频太大，不整集缓存');
          else if (total > 0) {
            VideoEpisodeCache.ensureFreeSpace(VideoEpisodeCache.directory(), total)
              .catch((error: Error): void => fail(error.message));
          }
        });
        client.on('dataReceive', (chunk: ArrayBuffer): void => {
          if (failure) return;
          if (shouldCancel()) { fail(VideoEpisodeCache.CANCELED); return; }
          if (!sniffed) {
            sniffed = true;
            const head = AudioOfflineStore.leadingText(chunk);
            if (contentType.includes('mpegurl') || AudioOfflinePolicy.isPlaylistText(head)) playlistText = ' ';
            else if (head.startsWith('<') || head.startsWith('{')) { fail('返回的不是视频'); return; }
          }
          if (playlistText) {
            playlistText += AudioOfflineStore.decodeText(chunk);
            return;
          }
          const at = received;
          const data = chunk.slice(0);
          received += data.byteLength;
          if (received > VideoEpisodeCache.MAX_BYTES) { fail('视频太大，不整集缓存'); return; }
          // 按顺序异步写盘，逐块 writeSync 会都落在主线程上。
          writeChain = writeChain.then(async (): Promise<void> => {
            if (failure) return;
            let written = 0;
            while (written < data.byteLength) {
              const count = await fs.write(output.fd, data.slice(written), { offset: at + written });
              if (count <= 0) throw new Error('write failed');
              written += count;
            }
          }).catch((): void => fail('视频缓存写入失败'));
          onProgress(received, total, total > 0 ? Math.min(1, received / total) : -1);
        });
        client.on('dataEnd', (): void => { ended = true; complete(); });
        timer = setInterval((): void => {
          if (shouldCancel()) fail(VideoEpisodeCache.CANCELED);
        }, 300);
        client.requestInStream(url, {
          method: http.RequestMethod.GET,
          header: headers,
          connectTimeout: 20000,
          readTimeout: streamReadTimeout(60000, 30 * 60 * 1000),
          usingCache: false
        }).then((status: number): void => {
          if (status < 200 || status >= 300) { fail(`视频下载失败（HTTP ${status}）`); return; }
          accepted = true;
          complete();
        }).catch((error: Error): void => {
          fail(shouldCancel() ? VideoEpisodeCache.CANCELED : `视频下载失败：${error?.message || '网络错误'}`);
        });
      });
    } finally {
      if (timer >= 0) clearInterval(timer);
      try { client.off('headersReceive'); client.off('dataReceive'); client.off('dataEnd'); client.destroy(); } catch (_) {}
      await writeChain.catch((): void => {});
      try { await fs.close(output); } catch (_) {}
    }
    result.extension = VideoEpisodeCache.extension(url, contentType);
    return result;
  }

  /** m3u8：同时取 3 片、按需解密，按顺序写进同一个文件。返回扩展名。 */
  private static async downloadSegmented(url: string, initialText: string, headers: Record<string, string>,
    partPath: string, shouldCancel: () => boolean,
    onProgress: (received: number, total: number, fraction: number) => void): Promise<string> {
    // 有声书下载的分片读取只看这几项：网络是否允许由这里的 shouldCancel 管，所以总是允许移动网络。
    const task = new AudioDownloadTask();
    task.url = url;
    task.headers = headers;
    task.allowCellular = true;
    task.shouldCancel = shouldCancel;
    let playlistUrl = url;
    let text = initialText || await AudioOfflineStore.fetchText(playlistUrl, task);
    let playlist: HlsPlaylist = AudioOfflinePolicy.parsePlaylist(text, playlistUrl);
    if (playlist.variants.length > 0) {
      if (VideoEpisodeCache.separateAudio(text)) throw new Error('声音和画面分开存放，不整集缓存');
      const variant = VideoEpisodeCache.pickVariant(playlist.variants);
      if (!variant) throw new Error('播放列表里没有可用的视频');
      playlistUrl = variant.url;
      text = await AudioOfflineStore.fetchText(playlistUrl, task);
      playlist = AudioOfflinePolicy.parsePlaylist(text, playlistUrl);
    }
    if (playlist.unsupported) throw new Error(playlist.unsupported);
    // 有声书那边的分片读取总是整个文件地取：按字节范围切的分片这样取，每片都会拿到整份文件。
    if (/^#EXT-X-BYTERANGE:|^#EXT-X-MAP:.*\bBYTERANGE=/mi.test(text)) throw new Error('分片按字节范围切分，不整集缓存');
    if (playlist.segments.length === 0) throw new Error('播放列表里没有可用的视频');
    const output = await fs.open(partPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    const keys = new Map<string, Uint8Array>();
    let offset = 0;
    try {
      if (playlist.mapUrl) {
        offset += await VideoEpisodeCache.writeAt(output.fd,
          await VideoEpisodeCache.fetchMap(playlist.mapUrl, task), offset);
      }
      const count = playlist.segments.length;
      for (let start = 0; start < count; start += VideoEpisodeCache.SEGMENT_CONCURRENCY) {
        if (shouldCancel()) throw new Error(VideoEpisodeCache.CANCELED);
        const window = playlist.segments.slice(start, start + VideoEpisodeCache.SEGMENT_CONCURRENCY);
        const parts = await Promise.all(window.map((segment: HlsSegment): Promise<Uint8Array> =>
          AudioOfflineStore.fetchSegment(segment, task, keys)));
        let windowBytes = 0;
        for (const part of parts) windowBytes += part.byteLength;
        if (offset + windowBytes > VideoEpisodeCache.MAX_BYTES) throw new Error('视频太大，不整集缓存');
        await VideoEpisodeCache.ensureFreeSpace(VideoEpisodeCache.directory(), windowBytes);
        for (const part of parts) offset += await VideoEpisodeCache.writeAt(output.fd, part, offset);
        const done = start + window.length;
        onProgress(offset, 0, done / count);
      }
    } catch (error) {
      const message = (error as Error).message || '';
      throw new Error(shouldCancel() || message === AudioOfflineStore.CANCELED ? VideoEpisodeCache.CANCELED : message);
    } finally {
      try { await fs.close(output); } catch (_) {}
    }
    if (playlist.mapUrl) return 'mp4';
    return 'ts';
  }

  /** 主播放列表里有单独成流的音轨：只下画面那一路，存下来就没有声音。 */
  static separateAudio(masterText: string): boolean {
    const own = new Set<string>();
    const muxed = new Set<string>();
    for (const line of masterText.split(/\r?\n/)) {
      if (!/^#EXT-X-MEDIA:/i.test(line) || !/[:,]\s*TYPE=AUDIO\b/i.test(line)) continue;
      const group = line.match(/[:,]\s*GROUP-ID="([^"]*)"/i);
      // 同一组里有不带 URI 的一条，说明声音就在画面那一路里，其余的只是可选的别的音轨。
      (/[:,]\s*URI="/i.test(line) ? own : muxed).add(group ? group[1] : '');
    }
    return Array.from(own).some((group: string): boolean => !muxed.has(group));
  }

  private static async fetchMap(mapUrl: string, task: AudioDownloadTask): Promise<Uint8Array> {
    const segment = new HlsSegment();
    segment.url = mapUrl;
    return AudioOfflineStore.fetchSegment(segment, task, new Map<string, Uint8Array>());
  }

  private static pickVariant(variants: HlsVariant[]): HlsVariant | null {
    if (variants.length === 0) return null;
    const known = variants.filter((item: HlsVariant): boolean => item.bandwidth > 0);
    if (known.length === 0) return variants[0];
    const fitting = known.filter((item: HlsVariant): boolean =>
      item.bandwidth <= VideoEpisodeCache.PREFERRED_MAX_BANDWIDTH);
    if (fitting.length > 0) {
      return fitting.reduce((best: HlsVariant, item: HlsVariant): HlsVariant => item.bandwidth > best.bandwidth ? item : best);
    }
    return known.reduce((best: HlsVariant, item: HlsVariant): HlsVariant => item.bandwidth < best.bandwidth ? item : best);
  }

  private static async writeAt(fd: number, data: Uint8Array, offset: number): Promise<number> {
    let written = 0;
    while (written < data.byteLength) {
      const count = await fs.write(fd,
        data.buffer.slice(data.byteOffset + written, data.byteOffset + data.byteLength) as ArrayBuffer,
        { offset: offset + written });
      if (count <= 0) throw new Error('视频缓存写入失败');
      written += count;
    }
    return written;
  }

  private static async ensureFreeSpace(dir: string, incomingBytes: number): Promise<void> {
    let free = Number.MAX_SAFE_INTEGER;
    try {
      free = await statvfs.getFreeSize(dir);
    } catch (_) {
      // 查不到可用空间时照常下载，真写满了由写盘失败兜底。
    }
    if (free < VideoEpisodeCache.MIN_FREE_BYTES + incomingBytes) throw new Error('可用空间不足');
  }

  private static extension(url: string, contentType: string): string {
    const path = (url || '').split(/[?#]/)[0];
    const match = path.match(/\.(mp4|m4v|mov|mkv|webm|flv|ts)$/i);
    if (match) return match[1].toLowerCase();
    if (contentType.includes('mp2t')) return 'ts';
    if (contentType.includes('webm')) return 'webm';
    if (contentType.includes('matroska')) return 'mkv';
    return 'mp4';
  }
}

class DirectVideoResult {
  extension: string = 'mp4';
  /** 非空表示地址返回的其实是 m3u8 文本，没有写盘。 */
  playlist: string = '';
}
