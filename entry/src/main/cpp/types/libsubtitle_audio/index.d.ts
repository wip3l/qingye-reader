export interface SubtitlePcm {
  /** 单声道，采样率见 sampleRate（缺省 16 kHz）。 */
  samples: Float32Array;
  sampleRate: number;
  startMs: number;
  /** 整个文件的时长，未知时为 0。 */
  durationMs: number;
}

/**
 * 只在 Worker / TaskPool 里调用：同步解出 [startMs, startMs + spanMs) 这一段，最多 60 秒。
 * sampleRate 缺省 16000，可传 8000–48000。
 */
export const decode: (path: string, startMs: number, spanMs: number, sampleRate?: number) => SubtitlePcm;
/** 文件总时长（毫秒），未知时为 0；仅用于 Worker / TaskPool。 */
export const probe: (path: string) => number;
/** 异步在原生后台线程探测文件总时长（毫秒），不阻塞 UI 主线程。 */
export const probeAsync: (path: string) => Promise<number>;
/** 异步在原生后台线程执行 16 位单声道 PCM WSOLA 变速不变调，不阻塞 UI 主线程。 */
export const stretchPcm16Mono: (buffer: ArrayBuffer, sampleRate: number, factor: number) => Promise<ArrayBuffer>;
