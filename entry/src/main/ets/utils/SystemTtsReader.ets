import { textToSpeech } from '../platform/SpeechKit';
import { connection } from '@kit.NetworkKit';
import { CloudTtsAudio, CloudTtsClient, CloudTtsTiming } from '../account/CloudTtsClient';
import { HttpTTS } from '@legado/sourceengine';
import { HttpTtsAudio, HttpTtsReader } from './HttpTtsReader';
import { TtsAudioSession } from './TtsAudioSession';
import { AudioRatioCue, PcmPlaybackCue, TtsPcmAudioPlayer } from './TtsPcmAudioPlayer';
import { MimoReadingSession } from './mimo/MimoReadingSession';
import { MimoUnit } from '../core/mimo/MimoPolicy';
import { TtsCustomVoices, TtsVoiceOption } from './TtsVoiceModels';
import { PlaybackLoudnessGain } from './PlaybackLoudnessGain';
import { LocalTtsModel } from './localtts/LocalTtsModels';
import { LocalTtsSelection } from './localtts/LocalTtsSelection';
import { LocalTtsEngine } from './localtts/LocalTtsEngine';
import { PcmTimeStretch } from './PcmTimeStretch';

export interface TtsChunk {
  text: string;
  start: number;
  end: number;
}

export interface TtsReadOptions {
  mimo?: boolean;
  mimoBook?: string;
  mimoBookName?: string;
  mimoChapter?: string;
  mimoSourceOffset?: number;
  /** 多角色朗读用离线音色与自定义音色发声（人物识别仍走 mimo 这条路径，需同时传 mimo: true）。 */
  castVoices?: boolean;
  onFinished?: () => void;
  /**
   * Fired instead of synthesis when the requested text has no audible content
   * (punctuation or whitespace only). It runs before onFinished so the caller
   * can drop its "chapter tail not confirmed" guard and treat the range as
   * already read.
   */
  onSpeechless?: () => void;
  onError?: (message: string) => void;
  onChunkStart?: (chunk: TtsChunk, index: number) => void;
  onAudioStart?: () => void;
  person?: number;
  online?: number;
  style?: string;
  language?: string;
  speed?: number;
  cloudVoiceId?: string;
  cloudVoiceName?: string;
  cloudVoiceTier?: string;
  /** 指定离线音色，不用当前选中的（音色管理里试听还没添加的说话人用）。 */
  localVoice?: LocalTtsModel;
  focusBreakOffsets?: number[];
  keepAudioOutputOnFinish?: boolean;
  /**
   * 连续朗读：本章最后一段已经送去合成（每次朗读最多一次）。调用方这时把下一章的朗读文本交给 prepareNext，
   * 让下一章开头几段赶在本章放完之前合成好。系统音色不触发。
   */
  onTailQueued?: () => void;
}

/**
 * 跨章提前合成的结果，键是“路线|音色|倍速|送去合成的文字”。下一章开读时按同样的键取用；取不到（文本、音色或
 * 倍速对不上）就照常合成，所以猜错只是白合成几段，不会读错。
 */
class TtsAheadAudio {
  cloud: Map<string, Promise<CloudTtsAudio>> = new Map<string, Promise<CloudTtsAudio>>();
  audio: Map<string, Promise<HttpTtsAudio>> = new Map<string, Promise<HttpTtsAudio>>();
}

export interface TtsVoiceDownloadCallbacks {
  onStart?: (message: string) => void;
  onProgress?: (progress: string) => void;
}

interface CustomTtsAudioResult {
  audio?: HttpTtsAudio;
  error?: Error;
}

interface CustomTtsAudioJob {
  index: number;
  chunk: TtsChunk;
  text: string;
  promise: Promise<CustomTtsAudioResult>;
}

interface CloudTtsAudioResult {
  audio?: CloudTtsAudio;
  error?: Error;
}

interface CloudTtsAudioJob {
  index: number;
  chunk: TtsChunk;
  text: string;
  sourceToSpeechOffsets: number[];
  promise: Promise<CloudTtsAudioResult>;
}

interface NormalizedSpeechText {
  text: string;
  sourceToSpeechOffsets: number[];
}

interface SystemPcmSegment {
  index: number;
  chunk: TtsChunk;
  pcm: ArrayBuffer;
  sampleRate: number;
  /** 段内的句子与翻页提示点：一段可能是整个自然段，高亮和翻页按这里逐句推进。 */
  focus: SystemFocusCue[];
}

interface SystemFocusCue {
  chunk: TtsChunk;
  frameOffset: number;
}

/** 一段朗读里落在某一页上的部分；ratio 是它大约从这段音频的多少比例处开始（0～1）。 */
interface TtsPagePart {
  chunk: TtsChunk;
  ratio: number;
}

/** 一个整句的原文范围；paragraphEnd 表示它后面就是换段（或文本结尾）。 */
interface SpeechSentence {
  start: number;
  end: number;
  paragraphEnd: boolean;
}

/** 一段 PCM 里足够长的静音（句间停顿），帧号。 */
interface PcmQuietRun {
  start: number;
  end: number;
}

/**
 * 按“先整句、再合并”切朗读段时各段的长度。ramp 是开头几段各自的合并上限与整句上限，之后用
 * pack/max。整句超过上限才在句中按标点均匀切开。crossParagraph 为 false 时换段一定断开。
 */
interface SpeechPackLimits {
  rampPack: number[];
  rampMax: number[];
  pack: number;
  max: number;
  crossParagraph: boolean;
}

export class SystemTtsReader {
  private static audioSessionOwnerSerial: number = 0;
  private static readonly LEGACY_ONLINE_MODE: number = 0;
  private static readonly OFFLINE_MODE: number = 1;
  private static readonly CUSTOM_TTS_PREFETCH_WINDOW: number = 3;
  private static readonly LOCAL_TTS_PREFETCH_WINDOW: number = 2;
  private static readonly SYNTHESIS_WAIT_GAP_FILL_DELAY_MS: number = 250;
  private static readonly CUSTOM_TTS_HIDDEN_GAP_LENGTH: number = 8;
  // Custom voices return the whole clip only after synthesizing it, so the wait before the first sound grows
  // with the first chunk (a 60-character WAV is ~430KB and 1-2s on Baidu). A shorter opening chunk starts
  // speech sooner; later chunks keep the normal length because they are prefetched behind playback.
  private static readonly CUSTOM_TTS_CHUNK_LENGTH: number = 64;
  private static readonly CUSTOM_TTS_FIRST_CHUNK_LENGTH: number = 32;
  // The opening request is sent alone for this long (or until it settles) before the prefetch requests
  // follow, so it does not share bandwidth with them or trip per-IP rate limits with a burst.
  private static readonly CUSTOM_TTS_FIRST_REQUEST_HEAD_START_MS: number = 600;
  private static readonly CLOUD_TTS_WIFI_PREFETCH_WINDOW: number = 2;
  private static readonly CLOUD_TTS_MOBILE_PREFETCH_WINDOW: number = 1;
  // Fallback highlight granularity only. Cloud highlight normally follows the server
  // prosody timings (see buildCloudPlaybackCues); this window is used when a response
  // carries no usable timing list. 10 characters produced visibly sub-sentence steps.
  private static readonly CLOUD_TTS_FOCUS_CHUNK_LENGTH: number = 32;
  private static readonly CLOUD_TTS_STANDARD_FIRST_CHUNK_LENGTH: number = 100;
  private static readonly CLOUD_TTS_PREMIUM_FIRST_CHUNK_LENGTH: number = 50;
  // The first chunk may look past its preferred length for a strong sentence end.
  // Without this the search window collapsed to the preferred length and every start
  // of playback fell back to a comma, which the synthesizer reads as a sentence end.
  private static readonly CLOUD_TTS_FIRST_CHUNK_MAX_EXTEND: number = 60;
  private static readonly CLOUD_TTS_PREMIUM_FIRST_CHUNK_MAX_EXTEND: number = 50;
  // How far a page boundary may move to land on a sentence boundary instead of
  // cutting mid-sentence (about half a Chinese sentence).
  private static readonly SYSTEM_PAGE_BREAK_SNAP_RADIUS: number = 20;
  private static readonly SYSTEM_PAGE_BREAK_MIN_PART: number = 10;
  private static readonly SPEECH_UNIT_CHARS: string = '％%‰°℃秒分时天年月日倍人个只件条米克吨元万亿';
  private static readonly SPEECH_LEADING_CHARS: string = '「『（(【[《〈<“”‘’"\'';
  private static readonly SPEECH_TRAILING_CHARS: string = '」』）)】]》〉>。！？；;!?…，,、：:';
  // 系统音色按自然段合成：引擎自己处理段内句与句之间的语调和停顿，比逐句送更自然。开头两段短一些，
  // 起播仍然只等两小段合成好；之后每段最多约 240 字（规范化后数字会变长，离引擎单次上限留出余量）。
  private static readonly SYSTEM_TTS_RAMP_PACK: number[] = [30, 60, 160];
  private static readonly SYSTEM_TTS_RAMP_MAX: number[] = [90, 90, 160];
  private static readonly SYSTEM_TTS_PACK_LENGTH: number = 240;
  // 整句超长时在句中切开，切出的每一块至少这么长，免得剩下几个字单独成句。
  private static readonly SPEECH_MIN_PIECE_LENGTH: number = 10;
  // 段内找句间停顿：10ms 一格，连续静音至少 120ms 才算一处停顿。
  private static readonly SYSTEM_QUIET_WINDOW_MS: number = 10;
  private static readonly SYSTEM_QUIET_MIN_MS: number = 120;
  private static readonly SYSTEM_TTS_START_BUFFER_SEGMENTS: number = 2;
  private static readonly SYSTEM_TTS_MAX_BUFFERED_SEGMENTS: number = 3;
  private static readonly DIRECT_PLAY_COMPLETION_GRACE_MS: number = 5000;
  private static readonly MAX_ESTIMATED_CHUNK_DURATION_MS: number = 45000;
  private engine: textToSpeech.TextToSpeechEngine | null = null;
  private pcmPlayer: TtsPcmAudioPlayer = new TtsPcmAudioPlayer();
  private httpReader: HttpTtsReader = new HttpTtsReader();
  private cloudReader: CloudTtsClient = new CloudTtsClient();
  private mimoReader: MimoReadingSession = new MimoReadingSession();
  private chunks: TtsChunk[] = [];
  // Normalized source text the current chunks were derived from. Used to tell a real
  // chunk boundary (keep the trailing comma so the engine hears "sentence continues")
  // from the very end of the requested range.
  private sourceText: string = '';
  private chunkIndex: number = 0;
  private active: boolean = false;
  private paused: boolean = false;
  private onFinished?: () => void;
  private onSpeechless?: () => void;
  private onError?: (message: string) => void;
  private onChunkStart?: (chunk: TtsChunk, index: number) => void;
  private onAudioStart?: () => void;
  private audioStarted: boolean = false;
  private currentRequestId: string = '';
  private readGeneration: number = 0;
  private currentSpeakStartedAt: number = 0;
  private currentSpeakMinDuration: number = 0;
  private completionPending: boolean = false;
  private currentAudioSampleRate: number = 16000;
  private currentAudioSampleBit: number = 16;
  private currentAudioChannel: number = 1;
  private currentAudioType: string = 'pcm';
  private currentFocusChunk: TtsChunk | null = null;
  private currentFocusChunkIndex: number = -1;
  private currentFocusDuration: number = 0;
  private currentFocusQueued: boolean = false;
  private currentFocusAudioReceived: boolean = false;
  private currentFocusAudioWritten: boolean = false;
  private currentAudioWritePromise: Promise<void> = Promise.resolve();
  private currentFocusRetryCount: number = 0;
  // Keep playback in this application's AUDIOBOOK AudioRenderer. Letting the
  // system TTS service play directly moves the audible stream to its process,
  // so HarmonyOS sees this app's audioPlayback task as idle and freezes it.
  private ttsPcmPlayType: number = 0;
  private speakWatchdogId: number = -1;
  private suppressEngineStopEvent: boolean = false;
  private enginePerson: number = -1;
  private engineOnline: number = -1;
  private engineStyle: string = '';
  private engineLanguage: string = '';
  private optionPerson: number | null = null;
  private optionOnline: number | null = null;
  private optionStyle: string | null = null;
  private optionLanguage: string | null = null;
  private optionSpeed: number | null = null;
  // 正在用自定义音色朗读时的那个音色，供中途改倍速（applyLiveSpeed）判断能否就地生效。
  private activeCustomVoice: HttpTTS | null = null;
  private optionCloudVoiceId: string = '';
  private optionCloudVoiceName: string = '';
  private optionCloudVoiceTier: string = 'STANDARD';
  private optionFocusBreakOffsets: number[] = [];
  private systemCurrentPcmBuffers: ArrayBuffer[] = [];
  private systemCurrentPcmSequences: number[] = [];
  private systemCurrentPcmBytes: number = 0;
  private systemReadySegments: SystemPcmSegment[] = [];
  private systemPlaybackStarted: boolean = false;
  private systemSynthesisFinished: boolean = false;
  private systemDrainScheduled: boolean = false;
  private systemLastWritePromise: Promise<void> = Promise.resolve();
  private systemBufferedSegmentCount: number = 0;
  private systemAudioSessionOwner: string = '';
  private keepAudioOutputOnFinish: boolean = false;
  private pcmOutputReleaseTimerId: number = -1;
  /**
   * 连续朗读时本章最后一段已全部写进渲染器、但还没放完就报了完成（见 finishWhenQueued）。
   * 下一章的语音直接排在这段尾巴后面；不再接着读时要先 drainQueuedTail 再停，免得切掉结尾。
   */
  private queuedTailPending: boolean = false;
  /** 排着的结尾在哪路输出里：pcmPlayer（系统音色）、httpReader（云端、自定义、离线音色）、mimoReader（MiMo 与多角色朗读）。 */
  private queuedTailOutput: 'pcm' | 'http' | 'mimo' = 'pcm';
  /** 为下一章提前合成的开头几段（prepareNext 写入），下一章 start 时整份接过去。 */
  private aheadAudio: TtsAheadAudio = new TtsAheadAudio();
  /** 这一章开读时接过来的提前合成结果；按键取用，剩下没用上的在本章结束时放掉。 */
  private adoptedAhead: TtsAheadAudio = new TtsAheadAudio();
  private onTailQueued?: () => void;
  private tailQueuedGeneration: number = -1;
  /** 本章最后送出的那段合成完成：下一章的提前合成排在它后面，不和本章抢接口并发与带宽。 */
  private tailGate: Promise<void> = Promise.resolve();
  /** 自定义音色提前合成下一章开头约这么多字（大约 15 秒），且不超过音色允许的并发数。 */
  private static readonly AHEAD_CUSTOM_CHARS: number = 60;
  private static readonly AHEAD_LOCAL_CHUNKS: number = 2;

  static async listAvailableVoices(): Promise<TtsVoiceOption[]> {
    try {
      let voices: TtsVoiceOption[] = [];
      voices = voices.concat(await SystemTtsReader.listModuleVoices(SystemTtsReader.OFFLINE_MODE));
      voices = voices.concat(await SystemTtsReader.listModuleVoices(SystemTtsReader.LEGACY_ONLINE_MODE));
      if (voices.length === 0) {
        voices = SystemTtsReader.knownVoiceOptions();
      } else {
        voices = SystemTtsReader.knownVoiceOptions().concat(voices);
      }
      const parsed = SystemTtsReader.dedupeVoices(voices);
      return parsed.length > 0 ? parsed : SystemTtsReader.defaultVoices();
    } catch (_) {
      return SystemTtsReader.dedupeVoices(SystemTtsReader.knownVoiceOptions());
    }
  }

  static async downloadVoice(voice: TtsVoiceOption, callbacks?: TtsVoiceDownloadCallbacks): Promise<void> {
    const variants = SystemTtsReader.createVoiceDownloadVariants(voice);
    let lastError: Error | undefined = undefined;
    for (const params of variants) {
      try {
        await SystemTtsReader.downloadVoiceWithParams(params, callbacks);
        return;
      } catch (error) {
        lastError = error as Error;
      }
    }
    throw lastError || new Error('音色下载失败');
  }

  private static downloadVoiceWithParams(downloadParams: textToSpeech.VoiceDownload,
    callbacks?: TtsVoiceDownloadCallbacks): Promise<void> {
    return new Promise<void>((resolve, reject) => {
      console.info(`[TTS] downloadVoice request: person=${downloadParams.person}, language=${downloadParams.language}, style=${downloadParams.style}`);
      let settled = false;
      let response: textToSpeech.DownloadResponse | null = null;
      const cleanup = (): void => {
        if (!response) {
          return;
        }
        try {
          response.off('start', startCallback);
          response.off('progress', progressCallback);
          response.off('complete', completeCallback);
          response.off('cancel', cancelCallback);
          response.off('error', errorCallback);
        } catch (_) {
        }
      };
      const finish = (): void => {
        if (settled) {
          return;
        }
        settled = true;
        cleanup();
        console.info(`[TTS] downloadVoice finished: person=${downloadParams.person}, language=${downloadParams.language}, style=${downloadParams.style}`);
        resolve();
      };
      const fail = (error: Object | undefined, fallback: string): void => {
        if (settled) {
          return;
        }
        settled = true;
        cleanup();
        const message = SystemTtsReader.formatStaticError(error) || fallback;
        console.error(`[TTS] downloadVoice failed: person=${downloadParams.person}, language=${downloadParams.language}, style=${downloadParams.style}, error=${message}`);
        reject(new Error(message));
      };
      const startCallback = (message: string): void => {
        console.info(`[TTS] downloadVoice started: ${message || downloadParams.requestId}`);
        if (callbacks && callbacks.onStart) {
          callbacks.onStart(message || '');
        }
      };
      const progressCallback = (progress: string): void => {
        console.info(`[TTS] downloadVoice progress: ${progress || ''}`);
        if (callbacks && callbacks.onProgress) {
          callbacks.onProgress(progress || '');
        }
      };
      const completeCallback = (_voiceInfo: textToSpeech.VoiceInfo): void => {
        finish();
      };
      const cancelCallback = (_message: string): void => {
        fail(undefined, '音色下载已取消');
      };
      const errorCallback = (error: Object): void => {
        fail(error as Object, '音色下载失败');
      };
      try {
        textToSpeech.downloadVoice(downloadParams, (error: Object | null | undefined,
          downloadResponse: textToSpeech.DownloadResponse) => {
          const code = SystemTtsReader.errorCode(error as Object | undefined);
          if (code === 1002300010) {
            finish();
            return;
          }
          if (error) {
            fail(error as Object, '音色下载失败');
            return;
          }
          if (!downloadResponse) {
            fail(undefined, '音色下载失败');
            return;
          }
          response = downloadResponse;
          response.on('start', startCallback);
          response.on('progress', progressCallback);
          response.on('complete', completeCallback);
          response.on('cancel', cancelCallback);
          response.on('error', errorCallback);
        });
      } catch (error) {
        const code = SystemTtsReader.errorCode(error as Object);
        if (code === 1002300010) {
          finish();
          return;
        }
        fail(error as Object, '音色下载失败');
      }
    });
  }

  audioDebugState(): string {
    return (LocalTtsSelection.current() || this.getCurrentCustomVoice() || this.optionCloudVoiceId) ?
      this.httpReader.debugState() : this.pcmPlayer.debugState();
  }

  private static createVoiceDownloadVariants(voice: TtsVoiceOption): textToSpeech.VoiceDownload[] {
    const languages: string[] = [];
    const addLanguage = (language: string): void => {
      const value = (language || '').trim();
      if (value && !languages.includes(value)) {
        languages.push(value);
      }
    };
    addLanguage(voice.downloadLanguage);
    for (const language of SystemTtsReader.languageVariants(voice.language || 'zh-CN')) {
      addLanguage(language);
    }
    const styles: string[] = [];
    const addStyle = (style: string): void => {
      if (!styles.includes(style)) {
        styles.push(style);
      }
    };
    addStyle(voice.style || '');
    addStyle('');
    const result: textToSpeech.VoiceDownload[] = [];
    for (const language of languages) {
      for (const style of styles) {
        result.push({
          requestId: `voice_download_${Date.now()}_${voice.id}_${result.length}`,
          language: language,
          person: voice.id,
          style: style
        });
      }
    }
    return result;
  }

  private static async listModuleVoices(online: number): Promise<TtsVoiceOption[]> {
    try {
      const voices = await textToSpeech.listVoices({
        requestId: `module_voices_${online}_${Date.now()}`,
        online: online
      });
      console.info(`[TTS] module listVoices online=${online}: ${SystemTtsReader.voiceInfosSummary(voices)}`);
      return SystemTtsReader.parseVoices(voices, online);
    } catch (error) {
      console.warn(`[TTS] module listVoices failed online=${online}: ${SystemTtsReader.formatStaticError(error as Object)}`);
      return [];
    }
  }

  private static errorCode(error: Object | null | undefined): number {
    if (!error) {
      return 0;
    }
    const anyError = error as Record<string, Object>;
    const code = anyError['code'];
    if (typeof code === 'number') {
      return Math.round(code);
    }
    if (code !== undefined) {
      const parsed = Number(String(code));
      if (!Number.isNaN(parsed)) {
        return Math.round(parsed);
      }
    }
    return 0;
  }

  private static voiceInfosSummary(voices: Array<textToSpeech.VoiceInfo>): string {
    if (!voices || voices.length === 0) {
      return 'empty';
    }
    const items: string[] = [];
    for (const voice of voices) {
      items.push(`person=${voice.person},language=${voice.language || ''},style=${voice.style || ''},gender=${voice.gender || ''},status=${voice.status || ''},description=${voice.description || ''}`);
    }
    return items.join(' | ');
  }

  async start(text: string, options?: TtsReadOptions): Promise<void> {
    const reusingPcmOutput = this.cancelPendingPcmOutputRelease();
    if (reusingPcmOutput) {
      console.info(`[TTS] reusing pcm output across chapter handoff: ${this.pcmPlayer.debugState()}`);
    }
    const cleanText = this.normalizeText(text);
    if (this.active || this.currentRequestId || this.chunks.length > 0) {
      this.stop();
    } else {
      this.clearSpeakWatchdog();
      this.releaseSystemAudioSession();
    }
    const generation = ++this.readGeneration;
    // 上一章排着的结尾后面紧接着就是这次的语音，不再需要单独放完。
    this.queuedTailPending = false;
    // 上一章走 MiMo/多角色、这一章不走：它留着的输出没人接着写，关掉。
    if (!options?.mimo) this.mimoReader.releaseIdleOutput();
    this.discardAhead(this.adoptedAhead);
    this.adoptedAhead = this.aheadAudio;
    this.aheadAudio = new TtsAheadAudio();
    this.onTailQueued = options?.onTailQueued;
    this.paused = false;
    this.onFinished = options?.onFinished;
    this.onSpeechless = options?.onSpeechless;
    this.onError = options?.onError;
    this.onChunkStart = options?.onChunkStart;
    this.onAudioStart = options?.onAudioStart;
    this.audioStarted = false;
    this.ttsPcmPlayType = 0;
    this.optionPerson = options?.person ?? null;
    this.optionOnline = options?.online ?? null;
    this.optionStyle = options?.style ?? null;
    this.optionLanguage = options?.language ?? null;
    this.optionSpeed = options?.speed ?? null;
    this.activeCustomVoice = null;
    this.httpReader.clearLiveSpeed();
    this.optionCloudVoiceId = options?.cloudVoiceId || '';
    this.optionCloudVoiceName = options?.cloudVoiceName || '';
    this.optionCloudVoiceTier = (options?.cloudVoiceTier || '').toUpperCase() === 'PREMIUM' ?
      'PREMIUM' : 'STANDARD';
    this.optionFocusBreakOffsets = this.normalizeFocusBreakOffsets(options?.focusBreakOffsets, cleanText.length);
    this.keepAudioOutputOnFinish = options?.keepAudioOutputOnFinish === true;
    const customVoice = this.getCurrentCustomVoice();
    // 选了离线音色时它优先于自定义音色；云端音色由调用方显式传入，选离线音色时调用方不会传。
    const localVoice = this.optionCloudVoiceId || options?.mimo ? undefined :
      (options?.localVoice || LocalTtsSelection.current());
    const splitChunks = this.optionCloudVoiceId ? this.splitCloudText(cleanText) :
      ((localVoice || customVoice) ? this.splitCustomText(cleanText, SystemTtsReader.CUSTOM_TTS_CHUNK_LENGTH) :
        this.splitSystemText(cleanText));
    // A run of trailing punctuation (for example "......" or "……") can be split into a
    // punctuation-only chunk. Some Harmony TTS engines return no PCM/onStart for such a
    // chunk, which makes the reader believe the chapter tail was not spoken and retry/stop.
    // Coalesce those chunks with the preceding readable chunk while keeping the original
    // source offsets intact. This applies to all synthesis routes (system/custom/cloud).
    this.chunks = this.coalescePunctuationOnlyChunks(splitChunks, cleanText);
    this.sourceText = cleanText;
    if (this.chunks.length === 0) {
      // The whole requested range is decorative punctuation or whitespace (for
      // example a final standalone ellipsis, or a tail page whose only content
      // was stripped image markers). TTS engines cannot synthesize it and may
      // emit no completion callback, so treat it as an already-completed read
      // instead of reporting a synthesis failure or retrying the chapter tail.
      // Reuse the normal completion path so request/focus state, the speak
      // watchdog, the audio session and the cross-chapter PCM handoff are all
      // unwound exactly as they are for a real finish.
      //
      // onSpeechless runs first: the caller needs it to clear its "chapter tail
      // not confirmed" guard, which otherwise sees zero emitted chunks and
      // retries the same speechless range until it gives up and stops.
      if (this.onSpeechless) {
        this.onSpeechless();
      }
      this.finish(true);
      return;
    }
    this.chunkIndex = 0;
    this.active = true;
    if (options?.mimo) {
      this.mimoReader.read(cleanText, {
        book: options.mimoBook || 'preview', bookName: options.mimoBookName || '',
        chapter: options.mimoChapter || 'preview',
        sourceOffset: options.mimoSourceOffset || 0, speed: options.speed || 1,
        cast: options.castVoices === true, voiceSpeed: this.getTtsSpeed(),
        speakText: (value: string): string => this.normalizeChunkForSpeech(value),
        keepOutputOnFinish: this.keepsPcmOutputOnFinish(),
        onTailQueued: (): void => {
          const callback = this.onTailQueued;
          if (callback && generation === this.readGeneration && this.active) callback();
        },
        pageCues: (unit: MimoUnit, index: number): AudioRatioCue[] =>
          this.pageTurnCues(generation, { text: unit.text, start: unit.start, end: unit.end }, index),
        onFocus: (unit: MimoUnit, index: number): void => {
          if (generation !== this.readGeneration || !this.active) return;
          const chunk: TtsChunk = { text: unit.text, start: unit.start, end: unit.end };
          this.currentFocusChunk = chunk;
          this.currentFocusChunkIndex = index;
          if (this.onChunkStart) this.onChunkStart(chunk, index);
        },
        onAudio: (): void => {
          if (generation !== this.readGeneration || !this.active || this.audioStarted) return;
          this.audioStarted = true;
          if (this.onAudioStart) this.onAudioStart();
        }
      }).then((): void => {
        if (generation !== this.readGeneration || !this.active) return;
        if (this.mimoReader.hasQueuedTail()) {
          // 写完即交接（见 MimoReadingSession 的 keepOutputOnFinish）：结尾还在 mimoReader 的输出里放。
          this.queuedTailPending = true;
          this.queuedTailOutput = 'mimo';
        }
        this.finish(true);
      }).catch((error: Error): void => {
        if (generation !== this.readGeneration || !this.active) return;
        this.active = false;
        if (this.onError) this.onError(error.message);
      });
      return;
    }
    if (this.optionCloudVoiceId) {
      if (this.engine) {
        try {
          this.engine.shutdown();
        } catch (_) {
        }
        this.engine = null;
      }
      this.speakCloudNext(generation, this.optionCloudVoiceId);
      return;
    }
    if (localVoice) {
      if (this.engine) {
        try {
          this.engine.shutdown();
        } catch (_) {
        }
        this.engine = null;
      }
      this.speakLocalNext(generation, localVoice);
      return;
    }
    if (customVoice) {
      if (this.engine) {
        try {
          this.engine.shutdown();
        } catch (_) {
        }
        this.engine = null;
      }
      this.activeCustomVoice = customVoice;
      this.speakCustomNext(generation, customVoice);
      return;
    }
    // A cloud chapter may have left its renderer open for the handoff; the system voice never uses it.
    this.httpReader.stop();
    this.resetSystemPcmPipeline();
    let engine: textToSpeech.TextToSpeechEngine;
    try {
      engine = await this.ensureEngine();
    } catch (error) {
      this.active = false;
      const message = `TTS初始化失败：${this.currentVoiceLabel()} ${this.formatError(error)}`;
      console.error('[TTS] ensure engine failed:', message);
      if (this.onError) {
        this.onError(message);
        return;
      }
      throw new Error(message);
    }
    if (!this.active || this.readGeneration !== generation) {
      return;
    }
    const audioSessionOwner = `system-tts-${++SystemTtsReader.audioSessionOwnerSerial}`;
    this.systemAudioSessionOwner = audioSessionOwner;
    await TtsAudioSession.acquire(audioSessionOwner);
    if (!this.active || this.readGeneration !== generation || this.systemAudioSessionOwner !== audioSessionOwner) {
      TtsAudioSession.release(audioSessionOwner);
      if (this.systemAudioSessionOwner === audioSessionOwner) {
        this.systemAudioSessionOwner = '';
      }
      return;
    }
    this.bindEngineListener(generation, engine);
    this.speakNext(generation);
  }

  private bindEngineListener(generation: number, engine: textToSpeech.TextToSpeechEngine): void {
    engine.setListener({
      onStart: (utteranceId: string, response: textToSpeech.StartResponse) => {
        if (this.readGeneration !== generation || !this.active || utteranceId !== this.currentRequestId) {
          return;
        }
        this.currentAudioSampleRate = response && response.sampleRate ? response.sampleRate : 16000;
        this.currentAudioSampleBit = response && response.sampleBit ? response.sampleBit : 16;
        this.currentAudioChannel = response && response.audioChannel ? response.audioChannel : 1;
        this.currentAudioType = response && response.audioType ? response.audioType : 'pcm';
        console.info(`[TTS] speak start: audioType=${this.currentAudioType},` +
          `sampleRate=${this.currentAudioSampleRate},sampleBit=${this.currentAudioSampleBit},` +
          `channels=${this.currentAudioChannel},${this.pcmPlayer.debugState()}`);
        if (this.ttsPcmPlayType !== 0) {
          this.emitCurrentSystemChunkFocus(generation);
          this.notifyAudioStarted();
        }
      },
      onComplete: (utteranceId: string, response: textToSpeech.CompleteResponse) => {
        if (this.readGeneration !== generation || !this.active || utteranceId !== this.currentRequestId) {
          return;
        }
        console.info(`[TTS] speak complete: type=${response ? response.type : -1},request=${utteranceId}`);
        if (this.ttsPcmPlayType === 1 && (!response || response.type !== 1)) {
          // HarmonyOS sends type=0 when synthesis is complete and type=1 only
          // after direct speech playback has actually completed. Advancing on
          // type=0 truncates the audible chunk and can consume a whole chapter
          // in seconds.
          return;
        }
        if (!this.currentFocusAudioReceived) {
          console.info(`[TTS] speak complete without pcm data: ${this.pcmPlayer.debugState()}`);
          if (this.retryWithoutPcmData(generation)) {
            return;
          }
        }
        if (!this.currentFocusAudioReceived) {
          this.emitCurrentSystemChunkFocus(generation);
          this.clearSpeakWatchdog();
        }
        this.completeCurrentChunk(generation, utteranceId);
      },
      onStop: () => {
        if (this.suppressEngineStopEvent) {
          return;
        }
        if (this.readGeneration !== generation || !this.active) {
          return;
        }
        this.finish(false);
      },
      onError: (utteranceId: string, errorCode: number, errorMessage: string) => {
        if (this.readGeneration !== generation || !this.active || utteranceId !== this.currentRequestId) {
          return;
        }
        this.currentRequestId = '';
        this.active = false;
        this.clearSpeakWatchdog();
        this.pcmPlayer.stop();
        this.releaseSystemAudioSession();
        const message = `${errorMessage || `系统朗读失败(${errorCode})`}：${this.currentVoiceLabel()}`;
        console.error('[TTS] speak error:', message);
        if (this.onError) this.onError(message);
      },
      onData: (utteranceId: string, audioData: ArrayBuffer, response: textToSpeech.SynthesisResponse) => {
        if (this.readGeneration !== generation || !this.active || utteranceId !== this.currentRequestId ||
          !audioData || audioData.byteLength === 0) {
          return;
        }
        if (this.ttsPcmPlayType !== 0) {
          return;
        }
        this.currentFocusAudioReceived = true;
        this.systemCurrentPcmBuffers.push(audioData.slice(0));
        this.systemCurrentPcmSequences.push(response && response.sequence ? response.sequence :
          this.systemCurrentPcmSequences.length + 1);
        this.systemCurrentPcmBytes += audioData.byteLength;
        this.armSpeakWatchdog(generation, this.currentFocusChunkIndex);
        // 引擎每句会回调几十段数据，都在主线程上；只记第一段，逐段打日志会和翻页动画抢帧。
        if (this.systemCurrentPcmBuffers.length === 1) {
          console.info(`[TTS] pcm data buffered: sequence=${response ? response.sequence : -1},` +
            `bytes=${audioData.byteLength}`);
        }
      }
    });
  }

  async pause(): Promise<boolean> {
    if (!this.active || this.paused) {
      return this.active && this.paused;
    }
    this.paused = true;
    await this.mimoReader.pause();
    await this.pcmPlayer.pause();
    await this.httpReader.pause();
    if (this.ttsPcmPlayType === 1 && this.engine) {
      const resumeIndex = this.currentFocusChunkIndex;
      if (resumeIndex >= 0) {
        this.chunkIndex = Math.max(0, Math.min(resumeIndex, this.chunks.length));
      }
      this.currentRequestId = '';
      this.currentSpeakStartedAt = 0;
      this.currentSpeakMinDuration = 0;
      this.completionPending = false;
      this.currentFocusChunk = null;
      this.currentFocusChunkIndex = -1;
      this.currentFocusDuration = 0;
      this.currentFocusQueued = false;
      this.clearSpeakWatchdog();
      try {
        this.suppressEngineStopEvent = true;
        this.engine.stop();
      } catch (_) {
      } finally {
        setTimeout(() => {
          this.suppressEngineStopEvent = false;
        }, 500);
      }
    }
    return true;
  }

  async resume(): Promise<boolean> {
    if (!this.active || !this.paused) {
      return this.active && !this.paused;
    }
    this.paused = false;
    await this.pcmPlayer.resume();
    await this.mimoReader.resume();
    await this.httpReader.resume();
    if (this.ttsPcmPlayType === 1 && this.engine && !this.currentRequestId) {
      this.speakNext(this.readGeneration);
    }
    return true;
  }

  isPaused(): boolean {
    return this.active && this.paused;
  }

  stop(): void {
    this.cancelPendingPcmOutputRelease();
    this.readGeneration++;
    this.active = false;
    this.paused = false;
    this.chunks = [];
    this.sourceText = '';
    this.chunkIndex = 0;
    this.onChunkStart = undefined;
    this.onAudioStart = undefined;
    this.audioStarted = false;
    this.optionPerson = null;
    this.optionOnline = null;
    this.optionStyle = null;
    this.optionLanguage = null;
    this.optionSpeed = null;
    this.activeCustomVoice = null;
    this.optionCloudVoiceId = '';
    this.optionCloudVoiceName = '';
    this.optionCloudVoiceTier = 'STANDARD';
    this.optionFocusBreakOffsets = [];
    this.keepAudioOutputOnFinish = false;
    this.currentRequestId = '';
    this.currentSpeakStartedAt = 0;
    this.currentSpeakMinDuration = 0;
    this.completionPending = false;
    this.currentFocusChunk = null;
    this.currentFocusChunkIndex = -1;
    this.currentFocusDuration = 0;
    this.currentFocusQueued = false;
    this.currentFocusAudioReceived = false;
    this.currentFocusAudioWritten = false;
    this.currentAudioWritePromise = Promise.resolve();
    this.currentFocusRetryCount = 0;
    this.ttsPcmPlayType = 0;
    this.onTailQueued = undefined;
    this.queuedTailPending = false;
    this.discardAhead(this.aheadAudio);
    this.discardAhead(this.adoptedAhead);
    this.resetSystemPcmPipeline();
    this.clearSpeakWatchdog();
    this.httpReader.stop();
    LocalTtsEngine.cancelAll();
    this.cloudReader.stop();
    this.mimoReader.stop();
    this.pcmPlayer.stop();
    this.releaseSystemAudioSession();
    try {
      this.engine?.stop();
    } catch (_) {
    }
  }

  shutdown(): void {
    this.stop();
    try {
      this.engine?.shutdown();
    } catch (_) {
    }
    this.pcmPlayer.release();
    this.httpReader.release();
    this.mimoReader.release();
    this.engine = null;
  }

  isSpeaking(): boolean {
    return this.active;
  }

  /**
   * 朗读中途改倍速，能就地生效时返回 true：自定义音色由播放器变速（URL 不带倍速变量），正在放的和已合成的段
   * 直接按新倍速放，不停下、不重新请求。其他音色返回 false，调用方照旧停下从当前句按新倍速重读。
   */
  applyLiveSpeed(speed: number): boolean {
    if (!this.active) return false;
    const normalized = Math.max(0.5, Math.min(3, speed || 1));
    // MiMo 音色由输出流变速：就地换倍速，不停下重新合成（见 MimoReadingSession.applyLiveSpeed）。
    if (this.mimoReader.applyLiveSpeed(normalized)) {
      if (this.optionSpeed !== null) this.optionSpeed = normalized;
      return true;
    }
    const voice = this.activeCustomVoice;
    if (!voice) return false;
    if (!this.httpReader.applyLiveSpeed(voice, normalized)) return false;
    if (this.optionSpeed !== null) this.optionSpeed = normalized;
    return true;
  }

  private async ensureEngine(): Promise<textToSpeech.TextToSpeechEngine> {
    const person = this.getTtsPerson();
    const online = this.getTtsOnline();
    const style = this.getTtsStyle();
    const language = this.getTtsLanguage();
    if (this.engine && this.enginePerson === person && this.engineOnline === online &&
      this.engineStyle === style && this.engineLanguage === language) return this.engine;
    if (this.engine) {
      try {
        this.engine.shutdown();
      } catch (_) {
      }
      this.engine = null;
    }
    let actualOnline = online;
    let lastError: Object | undefined = undefined;
    try {
      this.engine = await SystemTtsReader.createEngineWithMode(person, online, style, language);
    } catch (error) {
      lastError = error as Object;
      actualOnline = SystemTtsReader.alternateOnlineMode(online);
      try {
        this.engine = await SystemTtsReader.createEngineWithMode(person, actualOnline, style, language);
      } catch (secondError) {
        lastError = secondError as Object;
        throw new Error(SystemTtsReader.formatStaticError(lastError) || 'createEngine failed');
      }
    }
    this.enginePerson = person;
    this.engineOnline = actualOnline;
    this.engineStyle = style;
    this.engineLanguage = language;
    if (this.optionOnline === null && actualOnline !== online) {
      AppStorage.setOrCreate('ttsOnline', actualOnline);
    }
    return this.engine;
  }

  private speakNext(generation: number): void {
    if (this.readGeneration !== generation || !this.active || !this.engine) return;
    if (this.chunkIndex >= this.chunks.length) {
      if (this.ttsPcmPlayType === 0) {
        this.systemSynthesisFinished = true;
        this.pumpSystemPcmPlayback(generation);
      } else {
        this.finish(true);
      }
      return;
    }
    const index = this.chunkIndex;
    const chunk = this.chunks[this.chunkIndex++];
    const speakText = this.normalizeChunkForSpeech(chunk.text, chunk.end < this.sourceText.length);
    if (!speakText) {
      this.speakNext(generation);
      return;
    }
    if (this.currentFocusChunkIndex !== index) {
      this.currentFocusRetryCount = 0;
    }
    const extraParams: Record<string, Object> = {};
    extraParams['queueMode'] = 0 as Object;
    // 系统引擎语速只接受 0.5–2；更快的倍数在 completeSystemPcmChunk 里本地变速补上。
    extraParams['speed'] = Math.min(2, this.getTtsSpeed()) as Object;
    extraParams['volume'] = 2 as Object;
    extraParams['pitch'] = 1 as Object;
    extraParams['languageContext'] = this.getTtsLanguage() as Object;
    extraParams['audioType'] = 'pcm' as Object;
    extraParams['isBackStage'] = true as Object;
    // Keep TTS on the media channel so the hardware volume keys adjust the
    // system media volume instead of a voice-assistant relative volume.
    extraParams['soundChannel'] = 1 as Object;
    extraParams['playType'] = this.ttsPcmPlayType as Object;
    try {
      const requestId = this.createRequestId();
      this.currentRequestId = requestId;
      this.currentSpeakStartedAt = Date.now();
      this.currentSpeakMinDuration = this.estimateSpeakDuration(speakText);
      this.completionPending = false;
      this.currentFocusChunk = chunk;
      this.currentFocusChunkIndex = index;
      this.currentFocusDuration = this.currentSpeakMinDuration;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
      this.currentAudioWritePromise = Promise.resolve();
      this.currentAudioSampleRate = 16000;
      this.currentAudioSampleBit = 16;
      this.currentAudioChannel = 1;
      this.currentAudioType = 'pcm';
      this.systemCurrentPcmBuffers = [];
      this.systemCurrentPcmSequences = [];
      this.systemCurrentPcmBytes = 0;
      this.armSpeakWatchdog(generation, index);
      this.engine.speak(speakText, {
        requestId: requestId,
        extraParams: extraParams
      });
    } catch (error) {
      this.currentRequestId = '';
      this.currentSpeakStartedAt = 0;
      this.currentSpeakMinDuration = 0;
      this.completionPending = false;
      this.currentFocusChunk = null;
      this.currentFocusChunkIndex = -1;
      this.currentFocusDuration = 0;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
      this.currentFocusRetryCount = 0;
      this.clearSpeakWatchdog();
      this.active = false;
      this.pcmPlayer.stop();
      this.releaseSystemAudioSession();
      const message = `系统朗读失败：${this.currentVoiceLabel()} ${this.formatError(error)}`;
      console.error('[TTS] speak throw:', message);
      if (this.onError) this.onError(message);
    }
  }

  private finish(notify: boolean): void {
    const keepPcmOutput = notify && this.keepsPcmOutputOnFinish();
    this.readGeneration++;
    // 本章开读时接过来、没用上的提前合成结果放掉；为下一章准备的只在不再接着读时放掉。
    this.discardAhead(this.adoptedAhead);
    if (!keepPcmOutput) this.discardAhead(this.aheadAudio);
    this.onTailQueued = undefined;
    this.active = false;
    this.paused = false;
    this.chunks = [];
    this.sourceText = '';
    this.chunkIndex = 0;
    this.onChunkStart = undefined;
    this.currentRequestId = '';
    this.currentSpeakStartedAt = 0;
    this.currentSpeakMinDuration = 0;
    this.completionPending = false;
    this.currentFocusChunk = null;
    this.currentFocusChunkIndex = -1;
    this.currentFocusDuration = 0;
    this.currentFocusQueued = false;
    this.currentFocusAudioReceived = false;
    this.currentFocusAudioWritten = false;
    this.currentAudioWritePromise = Promise.resolve();
    this.currentFocusRetryCount = 0;
    this.resetSystemPcmPipeline();
    this.clearSpeakWatchdog();
    if (keepPcmOutput) {
      // Continuous reading restarts with the next chapter. Keep the same
      // AudioRenderer and audio-session owner across that short handoff so the
      // device does not reselect an audio route or recalculate stream gain at
      // every (possibly hour-long) chapter boundary.
      this.schedulePcmOutputRelease();
    } else {
      this.pcmPlayer.stop();
      // 自定义音色播放期间 httpReader 一直开着一条空转的输出流（见 TtsPcmAudioPlayer.keepOutputRunning），
      // 不再接着读就要一起关掉。
      this.httpReader.stop();
    }
    this.releaseSystemAudioSession();
    this.audioStarted = false;
    this.optionCloudVoiceId = '';
    this.optionCloudVoiceName = '';
    this.optionCloudVoiceTier = 'STANDARD';
    this.optionFocusBreakOffsets = [];
    this.keepAudioOutputOnFinish = false;
    if (notify && this.onFinished) this.onFinished();
  }

  private keepsPcmOutputOnFinish(): boolean {
    return this.keepAudioOutputOnFinish && this.ttsPcmPlayType === 0;
  }

  /**
   * 连续朗读的本章最后一段已经全部写进渲染器：不等它放完，直接报完成，让调用方接着准备下一章。
   *
   * 熄屏后系统把这条流切到 offload 通道，会一次收下十来秒音频慢慢放。等放完才交接时，这段时间里应用一直
   * 写不出数据，系统按“连续约 8 秒没写数据”判定应用无声（standby、all session mute），几秒后冻结进程，
   * 下一章要等用户解锁才开始。现在下一章的语音紧接着写在尾巴后面，流里一直有数据。
   * 返回 true 表示已经报了完成，调用方不必再 drain。
   */
  private finishWhenQueued(generation: number, httpOutput: boolean = false): boolean {
    if (this.readGeneration !== generation || !this.active || !this.keepsPcmOutputOnFinish()) return false;
    console.info(`[TTS] chapter audio fully queued, handing off before playback drains: http=${httpOutput},` +
      `${this.audioDebugState()}`);
    this.queuedTailPending = true;
    this.queuedTailOutput = httpOutput ? 'http' : 'pcm';
    // 普通蓝牙等非 offload 通道只预收零点几秒：下一章合成出来之前垫静音，不让流断数据转入待机。
    if (httpOutput) this.httpReader.startGapFill(); else this.pcmPlayer.startGapFill();
    this.finish(true);
    return true;
  }

  /** 上一次完成时本章结尾还在渲染器里放（下一章还没接上）。 */
  finishedWithQueuedTail(): boolean {
    return this.queuedTailPending && !this.active;
  }

  /** 不再接着读时（读完最后一章、下一章打不开）先把排着的结尾放完，最多等 20 秒。 */
  async drainQueuedTail(): Promise<void> {
    if (!this.queuedTailPending || this.active) return;
    const generation = this.readGeneration;
    let timer = -1;
    try {
      await Promise.race([
        this.queuedTailOutput === 'mimo' ? this.mimoReader.drainQueuedTail() :
          (this.queuedTailOutput === 'http' ? this.httpReader.drain() : this.pcmPlayer.drain()),
        new Promise<void>((resolve: () => void): void => {
          timer = setTimeout(resolve, 20000);
        })
      ]);
    } catch (error) {
      console.warn('[TTS] drain queued chapter tail failed:', error);
    } finally {
      if (timer >= 0) clearTimeout(timer);
    }
    if (this.readGeneration === generation) this.queuedTailPending = false;
  }

  /**
   * 下一章正文迟迟取不到（在重试）：让留着的输出再等 maxMs，期间一直垫静音，熄屏时进程不会因为断了声音被冻结。
   * 没有留着的输出时（引擎直接出声、已经停了）什么也不做。
   */
  extendChapterHandoff(maxMs: number): void {
    if (this.active || !this.queuedTailPending) return;
    if (this.queuedTailOutput === 'mimo') this.mimoReader.extendQueuedTail(maxMs);
    else if (this.queuedTailOutput === 'http') this.httpReader.startGapFill(maxMs);
    else this.pcmPlayer.startGapFill(maxMs);
    this.schedulePcmOutputRelease(maxMs);
  }

  private schedulePcmOutputRelease(delayMs: number = 15000): void {
    this.cancelPendingPcmOutputRelease();
    console.info(`[TTS] keeping pcm output for chapter handoff: ${this.audioDebugState()}`);
    this.pcmOutputReleaseTimerId = setTimeout(() => {
      this.pcmOutputReleaseTimerId = -1;
      if (this.active) return;
      const generation = this.readGeneration;
      // 结尾可能还在放：放完再关，期间又开始读了就不关。
      this.drainQueuedTail().then((): void => {
        if (this.active || this.readGeneration !== generation) return;
        console.info('[TTS] releasing idle pcm output after chapter handoff grace period');
        this.discardAhead(this.aheadAudio);
        this.pcmPlayer.stop();
        this.httpReader.stop();
        this.mimoReader.releaseIdleOutput();
      });
    }, delayMs);
  }

  private cancelPendingPcmOutputRelease(): boolean {
    if (this.pcmOutputReleaseTimerId < 0) {
      return false;
    }
    clearTimeout(this.pcmOutputReleaseTimerId);
    this.pcmOutputReleaseTimerId = -1;
    return true;
  }

  private releaseSystemAudioSession(): void {
    const owner = this.systemAudioSessionOwner;
    this.systemAudioSessionOwner = '';
    if (owner) {
      TtsAudioSession.release(owner);
    }
  }

  private speakCloudNext(generation: number, voiceId: string): void {
    this.playCloudQueue(generation, voiceId).catch((error: Error) => {
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      this.currentRequestId = '';
      this.active = false;
      const label = this.optionCloudVoiceName || '在线音色';
      const message = `${label}朗读失败：${this.formatError(error)}`;
      console.error('[TTS] cloud voice failed:', message);
      if (this.onError) this.onError(message);
    });
  }

  private async playCloudQueue(generation: number, voiceId: string): Promise<void> {
    const jobs: CloudTtsAudioJob[] = [];
    // Let the first audible segment obtain the user's synthesis slot before speculative prefetch.
    this.fillCloudAudioJobs(generation, voiceId, jobs, 1);
    while (this.readGeneration === generation && this.active) {
      if (jobs.length === 0) {
        if (this.finishWhenQueued(generation, true)) return;
        await this.httpReader.drain();
        if (this.readGeneration === generation && this.active) {
          // Cloud audio plays through httpReader's renderer, not this.pcmPlayer. Stopping it here
          // rebuilt the renderer at every chapter boundary, which stuttered the next chapter's
          // first sentence. finish() schedules its release when the output is being kept.
          if (!this.keepsPcmOutputOnFinish()) {
            this.httpReader.stop();
          }
          this.finish(true);
        }
        return;
      }
      const job = jobs.shift() as CloudTtsAudioJob;
      this.currentRequestId = this.createRequestId();
      this.currentSpeakStartedAt = Date.now();
      this.currentSpeakMinDuration = this.estimateSpeakDuration(job.text);
      this.currentFocusChunk = job.chunk;
      this.currentFocusChunkIndex = job.index;
      this.currentFocusDuration = this.currentSpeakMinDuration;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
      const result = await this.awaitSynthesisJob(generation, job.promise);
      if (this.readGeneration !== generation || !this.active) return;
      if (result.error || !result.audio) {
        this.httpReader.stopGapFill();
        throw result.error || new Error('在线音色合成失败');
      }
      this.fillCloudAudioJobs(generation, voiceId, jobs);
      this.currentFocusAudioReceived = true;
      const cues = this.buildCloudPlaybackCues(generation, job, result.audio);
      await this.httpReader.writeTimedPcm(result.audio, cues);
      if (this.readGeneration !== generation || !this.active) return;
      this.currentFocusAudioWritten = true;
      this.currentRequestId = '';
      this.currentSpeakStartedAt = 0;
      this.currentSpeakMinDuration = 0;
      this.currentFocusChunk = null;
      this.currentFocusChunkIndex = -1;
      this.currentFocusDuration = 0;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
    }
  }

  private fillCloudAudioJobs(generation: number, voiceId: string, jobs: CloudTtsAudioJob[], limit: number = 0): void {
    const prefetchWindow = limit > 0 ? limit : this.cloudTtsPrefetchWindow();
    while (this.readGeneration === generation && this.active &&
      jobs.length < prefetchWindow && this.chunkIndex < this.chunks.length) {
      const index = this.chunkIndex;
      const chunk = this.chunks[this.chunkIndex++];
      const normalized = this.normalizeChunkForSpeechWithMap(chunk.text);
      const speakText = normalized.text;
      if (!speakText) continue;
      const speed = this.getTtsSpeed();
      const aheadKey = this.aheadKey('cloud', this.cloudAheadVoiceKey(voiceId, this.optionCloudVoiceTier), speed, speakText);
      const ahead = this.adoptedAhead.cloud.get(aheadKey);
      if (ahead) {
        this.adoptedAhead.cloud.delete(aheadKey);
        console.info(`[TTS] using audio prepared ahead: route=cloud,chars=${speakText.length}`);
      }
      const promise = (ahead ? ahead.catch((): Promise<CloudTtsAudio> =>
        this.cloudReader.synthesize(voiceId, speakText, speed)) : this.cloudReader.synthesize(voiceId, speakText, speed))
        .then((audio: CloudTtsAudio): CloudTtsAudioResult => {
          if (this.readGeneration !== generation || !this.active) {
            return { error: new Error('在线音色合成已停止') };
          }
          return { audio };
        })
        .catch((error: Error): CloudTtsAudioResult => ({ error }));
      jobs.push({ index, chunk, text: speakText,
        sourceToSpeechOffsets: normalized.sourceToSpeechOffsets, promise });
    }
    this.noteTailQueued(generation, jobs.length > 0 ?
      jobs[jobs.length - 1].promise.then((): void => {}) : Promise.resolve());
  }

  private cloudTtsPrefetchWindow(): number {
    try {
      const handle = connection.getDefaultNetSync();
      const capabilities = connection.getNetCapabilitiesSync(handle);
      if ((capabilities.bearerTypes || []).includes(connection.NetBearType.BEARER_WIFI)) {
        return SystemTtsReader.CLOUD_TTS_WIFI_PREFETCH_WINDOW;
      }
    } catch (_) {
    }
    return SystemTtsReader.CLOUD_TTS_MOBILE_PREFETCH_WINDOW;
  }

  /**
   * Build playback cues (reader highlight steps) for one cloud audio response.
   *
   * The synthesizer already returns a prosody timeline (`timings`) that was produced by the
   * server's own splitter (28 characters preferred, 42 maximum, 10 minimum) and then aligned
   * to quiet points in the PCM. Use it directly: it yields roughly one highlight per sentence
   * and its timestamps cannot drift from the audio. The previous implementation ignored it and
   * re-split the text into 10-character windows, which is why a highlight covered only a
   * fraction of a sentence.
   */
  private buildCloudPlaybackCues(generation: number, job: CloudTtsAudioJob,
    audio: CloudTtsAudio): PcmPlaybackCue[] {
    const durationMs = audio.sampleRate > 0 ?
      audio.pcm.byteLength * 1000 / (audio.sampleRate * 2) : 0;
    const cues = this.buildProsodyCloudCues(generation, job, audio);
    if (cues.length > 0) {
      console.info(`[TTS] cloud timeline queued: mode=${audio.timingMode},` +
        `timings=${audio.timings.length},focus=${cues.length},bytes=${audio.pcm.byteLength}`);
      return cues;
    }
    return this.buildLegacyCloudFocusCues(generation, job, durationMs, audio);
  }

  private buildProsodyCloudCues(generation: number, job: CloudTtsAudioJob,
    audio: CloudTtsAudio): PcmPlaybackCue[] {
    const timings = audio.timings;
    if (!timings || timings.length < 2) {
      // A single range means silence alignment collapsed (very short audio, or no quiet
      // boundary found). Fall back to the punctuation-aware window splitter.
      return [];
    }
    const cues: PcmPlaybackCue[] = [];
    const durationMs = audio.sampleRate > 0 ?
      audio.pcm.byteLength * 1000 / (audio.sampleRate * 2) : 0;
    let lastFrame = -1;
    for (let index = 0; index < timings.length; index++) {
      const timing = timings[index];
      const speechStart = Math.max(0, Math.min(job.text.length, Math.round(timing.startOffset)));
      const speechEnd = Math.max(speechStart, Math.min(job.text.length, Math.round(timing.endOffset)));
      if (speechEnd <= speechStart) {
        continue;
      }
      const focusChunk = this.cloudFocusChunkForSpeechRange(job, speechStart, speechEnd);
      if (!focusChunk) {
        continue;
      }
      const startTime = cues.length === 0 ? 0 :
        Math.max(0, Math.min(durationMs, timing.startTime));
      // 时间轴只到句子：一句跨页时在句内按字数插出下一页那部分的起点，念到那里就翻页。
      const endTime = Math.max(startTime, Math.min(durationMs, timing.endTime));
      const pageParts = this.pagePartsOf(focusChunk);
      const parts: TtsPagePart[] = pageParts.length > 0 ? pageParts : [{ chunk: focusChunk, ratio: 0 }];
      for (const part of parts) {
        const time = startTime + (endTime - startTime) * part.ratio;
        const frameOffset = Math.max(0, Math.round(time * audio.sampleRate / 1000));
        if (frameOffset <= lastFrame) {
          continue;
        }
        const capturedChunk = part.chunk;
        cues.push({
          frameOffset,
          callback: () => {
            if (this.readGeneration !== generation || !this.active) {
              return;
            }
            if (this.onChunkStart) {
              this.onChunkStart(capturedChunk, job.index);
            }
            this.notifyAudioStarted();
          }
        });
        lastFrame = frameOffset;
      }
    }
    return cues;
  }

  /**
   * Map a range of the synthesized (speech) text back onto the reader's source range, so the
   * highlight covers exactly the characters the timeline segment was spoken from.
   */
  private cloudFocusChunkForSpeechRange(job: CloudTtsAudioJob, speechStart: number,
    speechEnd: number): TtsChunk | null {
    const speechLength = job.chunk.text.length;
    const map = job.sourceToSpeechOffsets;
    let sourceStart = 0;
    let sourceEnd = speechLength;
    if (map.length === speechLength + 1) {
      sourceStart = 0;
      while (sourceStart + 1 <= speechLength && map[sourceStart + 1] <= speechStart) {
        sourceStart++;
      }
      sourceEnd = sourceStart;
      while (sourceEnd + 1 <= speechLength && map[sourceEnd + 1] <= speechEnd) {
        sourceEnd++;
      }
    } else {
      // Offset map unavailable (normalization changed length without a map). Approximate
      // proportionally; the highlight is still confined to this chunk.
      const safeSpeechLength = Math.max(1, job.text.length);
      sourceStart = Math.floor(speechStart * speechLength / safeSpeechLength);
      sourceEnd = Math.ceil(speechEnd * speechLength / safeSpeechLength);
    }
    sourceStart = Math.max(0, Math.min(speechLength, sourceStart));
    sourceEnd = Math.max(sourceStart, Math.min(speechLength, sourceEnd));
    // Normalize both sides identically: a quote omitted by one timing range belongs
    // to that range, not to the next spoken sentence. Audio timestamps stay unchanged.
    sourceStart = this.extendTtsBreak(job.chunk.text, sourceStart, speechLength);
    sourceEnd = this.extendTtsBreak(job.chunk.text, sourceEnd, speechLength);
    if (sourceEnd <= sourceStart) {
      return null;
    }
    const text = job.chunk.text.substring(sourceStart, sourceEnd);
    if (!text.trim()) {
      return null;
    }
    return {
      text,
      start: job.chunk.start + sourceStart,
      end: job.chunk.start + sourceEnd
    };
  }

  private buildLegacyCloudFocusCues(generation: number, job: CloudTtsAudioJob,
    durationMs: number, audio: CloudTtsAudio): PcmPlaybackCue[] {
    const focusChunks = this.splitCloudFocusChunks(job.chunk);
    const cues: PcmPlaybackCue[] = [];
    let lastFrame = -1;
    for (let focusIndex = 0; focusIndex < focusChunks.length; focusIndex++) {
      const focusChunk = focusChunks[focusIndex];
      const sourceOffset = Math.max(0, focusChunk.start - job.chunk.start);
      const speechOffset = this.cloudSpeechOffset(job.chunk.text, job.text, sourceOffset,
        job.sourceToSpeechOffsets);
      const startTime = focusIndex === 0 ? 0 :
        this.cloudTimingAtOffset(audio.timings, speechOffset, durationMs, job.text.length);
      const frameOffset = Math.max(0, Math.round(startTime * audio.sampleRate / 1000));
      if (frameOffset === lastFrame) {
        continue;
      }
      const capturedChunk = focusChunk;
      cues.push({
        frameOffset,
        callback: () => {
          if (this.readGeneration !== generation || !this.active) {
            return;
          }
          if (this.onChunkStart) {
            this.onChunkStart(capturedChunk, job.index);
          }
          this.notifyAudioStarted();
        }
      });
      lastFrame = frameOffset;
    }
    if (cues.length === 0) {
      cues.push({
        frameOffset: 0,
        callback: () => {
          if (this.readGeneration !== generation || !this.active) {
            return;
          }
          if (this.onChunkStart) {
            this.onChunkStart(job.chunk, job.index);
          }
          this.notifyAudioStarted();
        }
      });
    }
    console.info(`[TTS] cloud timeline queued: mode=${audio.timingMode},` +
      `timings=${audio.timings.length},focus=${cues.length},bytes=${audio.pcm.byteLength}`);
    return cues;
  }

  private cloudSpeechOffset(sourceText: string, speechText: string, sourceOffset: number,
    sourceToSpeechOffsets: number[] = []): number {
    if (sourceToSpeechOffsets.length === sourceText.length + 1) {
      const safeOffset = Math.max(0, Math.min(sourceText.length, Math.round(sourceOffset)));
      return Math.max(0, Math.min(speechText.length, sourceToSpeechOffsets[safeOffset] || 0));
    }
    if (!sourceText || sourceText === speechText) {
      return Math.max(0, Math.min(speechText.length, sourceOffset));
    }
    const safeOffset = Math.max(0, Math.min(sourceText.length, sourceOffset));
    const prefix = this.normalizeChunkForSpeech(sourceText.substring(0, safeOffset));
    if (prefix && speechText.startsWith(prefix)) {
      return Math.min(speechText.length, prefix.length);
    }
    return Math.round(safeOffset * speechText.length / Math.max(1, sourceText.length));
  }

  private cloudTimingAtOffset(timings: CloudTtsTiming[], offset: number,
    durationMs: number, textLength: number): number {
    if (!timings || timings.length === 0) {
      return durationMs * Math.max(0, Math.min(textLength, offset)) / Math.max(1, textLength);
    }
    for (let index = 0; index < timings.length; index++) {
      const timing = timings[index];
      if (offset < timing.startOffset) {
        return timing.startTime;
      }
      if (offset >= timing.startOffset && offset < timing.endOffset) {
        if (timing.endOffset <= timing.startOffset || timing.endTime <= timing.startTime) {
          return timing.startTime;
        }
        const progress = (offset - timing.startOffset) / (timing.endOffset - timing.startOffset);
        return timing.startTime + (timing.endTime - timing.startTime) * progress;
      }
    }
    const lastTiming = timings[timings.length - 1];
    if (textLength > lastTiming.endOffset && durationMs > lastTiming.endTime) {
      const progress = (offset - lastTiming.endOffset) /
        Math.max(1, textLength - lastTiming.endOffset);
      return Math.max(0, Math.min(durationMs,
        lastTiming.endTime + (durationMs - lastTiming.endTime) * progress));
    }
    return Math.max(0, Math.min(durationMs, lastTiming.endTime));
  }

  private speakCustomNext(generation: number, voice: HttpTTS): void {
    this.playCustomQueue(generation, voice).catch((error: Error) => {
      this.handleCustomVoiceError(generation, voice, error);
    });
  }

  private async playCustomQueue(generation: number, voice: HttpTTS): Promise<void> {
    const jobs: CustomTtsAudioJob[] = [];
    this.fillCustomAudioJobs(generation, voice, jobs, 1);
    this.prefetchCustomAudioAfterHeadStart(generation, voice, jobs);
    while (this.readGeneration === generation && this.active) {
      if (jobs.length === 0) {
        if (this.finishWhenQueued(generation, true)) return;
        await this.httpReader.drain();
        if (this.readGeneration === generation && this.active) {
          this.finish(true);
        }
        return;
      }
      const job = jobs.shift() as CustomTtsAudioJob;
      this.currentRequestId = this.createRequestId();
      this.currentSpeakStartedAt = Date.now();
      this.currentSpeakMinDuration = this.estimateSpeakDuration(job.text);
      this.completionPending = false;
      this.currentFocusChunk = job.chunk;
      this.currentFocusChunkIndex = job.index;
      this.currentFocusDuration = this.currentSpeakMinDuration;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
      const result = await this.awaitSynthesisJob(generation, job.promise);
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      if (result.error || !result.audio) {
        this.httpReader.stopGapFill();
        throw result.error || new Error('自定义音色合成失败');
      }
      this.fillCustomAudioJobs(generation, voice, jobs);
      this.currentFocusAudioReceived = true;
      await this.httpReader.writeAudioRecovering(voice, job.text, this.getTtsSpeed(), result.audio,
        (durationMs: number): void => {
          if (durationMs > 0) this.currentFocusDuration = durationMs;
          this.emitCurrentCustomChunkFocus(generation);
        }, this.pageTurnCues(generation, job.chunk, job.index));
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      // Every built-in writer reports playback start. Keep a guarded fallback for third-party containers whose
      // platform player omits duration/start metadata, without publishing the same focus twice.
      this.emitCurrentCustomChunkFocus(generation);
      this.currentFocusAudioWritten = true;
      this.notifyAudioStarted();
      this.currentRequestId = '';
      this.currentSpeakStartedAt = 0;
      this.currentSpeakMinDuration = 0;
      this.completionPending = false;
      this.currentFocusChunk = null;
      this.currentFocusChunkIndex = -1;
      this.currentFocusDuration = 0;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
    }
  }

  // Lets the opening request run alone briefly, then fills the rest of the prefetch window. The playback loop
  // takes the opening job out of `jobs` while it is still in flight, so it is counted against the window here.
  private prefetchCustomAudioAfterHeadStart(generation: number, voice: HttpTTS, jobs: CustomTtsAudioJob[]): void {
    if (jobs.length === 0) {
      return;
    }
    const firstPromise = jobs[0].promise;
    let firstSettled = false;
    let released = false;
    let timer = -1;
    const release = (): void => {
      if (released) {
        return;
      }
      released = true;
      clearTimeout(timer);
      const prefetchWindow = this.customTtsPrefetchWindow(voice);
      this.fillCustomAudioJobs(generation, voice, jobs, firstSettled ? prefetchWindow : prefetchWindow - 1);
    };
    timer = setTimeout(release, SystemTtsReader.CUSTOM_TTS_FIRST_REQUEST_HEAD_START_MS);
    firstPromise.then((result: CustomTtsAudioResult): void => {
      if (!result.audio) {
        // The playback loop reports this failure and stops; do not start requests it will never play.
        released = true;
        clearTimeout(timer);
        return;
      }
      firstSettled = true;
      release();
    });
  }

  private fillCustomAudioJobs(generation: number, voice: HttpTTS, jobs: CustomTtsAudioJob[],
    limit?: number): void {
    const prefetchWindow = limit === undefined ? this.customTtsPrefetchWindow(voice) : limit;
    while (this.readGeneration === generation && this.active &&
      jobs.length < prefetchWindow && this.chunkIndex < this.chunks.length) {
      const index = this.chunkIndex;
      const chunk = this.chunks[this.chunkIndex++];
      const speakText = this.normalizeChunkForSpeech(chunk.text);
      if (!speakText) {
        continue;
      }
      jobs.push(this.createCustomAudioJob(generation, voice, chunk, index, speakText));
    }
    this.noteTailQueued(generation, jobs.length > 0 ?
      jobs[jobs.length - 1].promise.then((): void => {}) : Promise.resolve());
  }

  private customTtsPrefetchWindow(voice: HttpTTS): number {
    const raw = (voice.concurrentRate || '').trim();
    if (!raw || raw === '0') {
      return SystemTtsReader.CUSTOM_TTS_PREFETCH_WINDOW;
    }
    if (/^\d+$/.test(raw)) {
      // A plain Android concurrentRate value is a serialized-access wait, not
      // a parallelism count. Do not create requests which can only sit behind
      // the active request and outlive a stop/restart operation.
      return 1;
    }
    const windowMatch = raw.match(/^(\d+)\s*\/\s*(\d+)$/);
    if (!windowMatch) {
      return 1;
    }
    return Math.max(1, Math.min(SystemTtsReader.CUSTOM_TTS_PREFETCH_WINDOW,
      Number(windowMatch[1]) || 1));
  }

  private createCustomAudioJob(generation: number, voice: HttpTTS, chunk: TtsChunk, index: number,
    speakText: string): CustomTtsAudioJob {
    const speed = this.getTtsSpeed();
    const promise = this.aheadOr('custom', this.customAheadVoiceKey(voice), speed, speakText,
      (): Promise<HttpTtsAudio> => this.httpReader.synthesize(voice, speakText, speed))
      .then((audio: HttpTtsAudio): CustomTtsAudioResult => {
        if (this.readGeneration !== generation || !this.active) {
          return { error: new Error('自定义音色合成已停止') };
        }
        return { audio };
      })
      .catch((error: Error): CustomTtsAudioResult => {
        return { error };
      });
    return {
      index,
      chunk,
      text: speakText,
      promise
    };
  }

  private speakLocalNext(generation: number, voice: LocalTtsModel): void {
    this.playLocalQueue(generation, voice).catch((error: Error) => {
      if (this.readGeneration !== generation || !this.active || LocalTtsEngine.isCancelled(error)) {
        return;
      }
      this.currentRequestId = '';
      this.active = false;
      const message = `离线音色朗读失败：${error.message || error}`;
      console.error('[TTS] local voice failed:', message);
      if (this.onError) this.onError(message);
    });
  }

  /**
   * 离线音色与自定义音色同样是“整段合成后交给 PCM 播放器”，所以沿用自定义音色的分段与焦点节奏；
   * 区别是合成在本机后台线程里排队进行，预取两段就足够填满播放间隙（合成约为实时的 5 倍速）。
   */
  private async playLocalQueue(generation: number, voice: LocalTtsModel): Promise<void> {
    const jobs: CustomTtsAudioJob[] = [];
    this.fillLocalAudioJobs(generation, voice, jobs);
    while (this.readGeneration === generation && this.active) {
      if (jobs.length === 0) {
        if (this.finishWhenQueued(generation, true)) return;
        await this.httpReader.drain();
        if (this.readGeneration === generation && this.active) {
          this.finish(true);
        }
        return;
      }
      const job = jobs.shift() as CustomTtsAudioJob;
      this.currentRequestId = this.createRequestId();
      this.currentSpeakStartedAt = Date.now();
      this.currentSpeakMinDuration = this.estimateSpeakDuration(job.text);
      this.completionPending = false;
      this.currentFocusChunk = job.chunk;
      this.currentFocusChunkIndex = job.index;
      this.currentFocusDuration = this.currentSpeakMinDuration;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
      const result = await this.awaitSynthesisJob(generation, job.promise);
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      if (result.error || !result.audio) {
        this.httpReader.stopGapFill();
        throw result.error || new Error('离线合成失败');
      }
      this.fillLocalAudioJobs(generation, voice, jobs);
      this.currentFocusAudioReceived = true;
      await this.httpReader.writeAudio(result.audio, (durationMs: number): void => {
        if (durationMs > 0) this.currentFocusDuration = durationMs;
        this.emitCurrentCustomChunkFocus(generation);
      }, this.pageTurnCues(generation, job.chunk, job.index));
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      this.emitCurrentCustomChunkFocus(generation);
      this.currentFocusAudioWritten = true;
      this.notifyAudioStarted();
      this.currentRequestId = '';
      this.currentSpeakStartedAt = 0;
      this.currentSpeakMinDuration = 0;
      this.completionPending = false;
      this.currentFocusChunk = null;
      this.currentFocusChunkIndex = -1;
      this.currentFocusDuration = 0;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
    }
  }

  private fillLocalAudioJobs(generation: number, voice: LocalTtsModel, jobs: CustomTtsAudioJob[]): void {
    while (this.readGeneration === generation && this.active &&
      jobs.length < SystemTtsReader.LOCAL_TTS_PREFETCH_WINDOW && this.chunkIndex < this.chunks.length) {
      const index = this.chunkIndex;
      const chunk = this.chunks[this.chunkIndex++];
      const speakText = this.normalizeChunkForSpeech(chunk.text);
      if (!speakText) {
        continue;
      }
      const speed = this.getTtsSpeed();
      const promise = this.aheadOr('local', voice.id, speed, speakText,
        (): Promise<HttpTtsAudio> => LocalTtsEngine.synthesize(voice, speakText, speed))
        .then((audio: HttpTtsAudio): CustomTtsAudioResult => ({ audio }))
        .catch((error: Error): CustomTtsAudioResult => ({ error }));
      jobs.push({ index, chunk, text: speakText, promise });
    }
    this.noteTailQueued(generation, jobs.length > 0 ?
      jobs[jobs.length - 1].promise.then((): void => {}) : Promise.resolve());
  }

  /**
   * 换上阅读页最新的页起点（偏移相对开读时交来的文本）。章节是边读边分页的：开读时往往只排出了前几页，
   * 只用开读那一刻的页起点，后面的页没有句中翻页点，一段话跨页要整段读完才翻。已经切好、已经排进输出的
   * 段不动，之后切段、估翻页点（自定义、离线、MiMo、云端、系统音色的段内提示点）都按新的页起点。
   */
  updateFocusBreakOffsets(offsets: number[]): void {
    if (!this.sourceText) return;
    this.optionFocusBreakOffsets = this.normalizeFocusBreakOffsets(offsets, this.sourceText.length);
  }

  /**
   * 连续朗读本章最后一段送去合成后（onTailQueued），调用方把下一章的朗读文本交过来：按开读时同样的切段、音色和
   * 倍速，先合成下一章开头几段，排在本章最后一段合成完之后。下一章开读时按“音色+倍速+文字”取用，对不上就照常合成。
   * 系统音色不做：它本来就写完即交接，系统引擎同一时间也只能合成一样东西，提前合成会挤占本章。
   */
  prepareNext(text: string, options: TtsReadOptions): void {
    const generation = this.readGeneration;
    if (!this.active) return;
    const cleanText = this.normalizeText(text);
    if (!cleanText.trim()) return;
    const speed = options.speed === undefined ? this.getTtsSpeed() : Math.max(0.5, Math.min(3, options.speed));
    if (options.mimo) {
      this.mimoReader.prepare(cleanText, {
        book: options.mimoBook || 'preview', bookName: options.mimoBookName || '',
        chapter: options.mimoChapter || 'preview',
        sourceOffset: options.mimoSourceOffset || 0, speed: options.speed || 1,
        cast: options.castVoices === true, voiceSpeed: speed,
        speakText: (value: string): string => this.normalizeChunkForSpeech(value),
        onFocus: (): void => {}, onAudio: (): void => {}
      });
      return;
    }
    const cloudVoiceId = options.cloudVoiceId || '';
    const localVoice = cloudVoiceId ? undefined : (options.localVoice || LocalTtsSelection.current());
    const customVoice = cloudVoiceId || localVoice ? null : this.getCurrentCustomVoice();
    if (!cloudVoiceId && !localVoice && !customVoice) return;
    const ahead = this.aheadAudio;
    this.tailGate.then((): void => {
      if (this.readGeneration !== generation || !this.active || this.aheadAudio !== ahead) return;
      const keys: string[] = [];
      if (cloudVoiceId) {
        const tier = (options.cloudVoiceTier || '').toUpperCase() === 'PREMIUM' ? 'PREMIUM' : 'STANDARD';
        const chunks = this.coalescePunctuationOnlyChunks(this.splitCloudText(cleanText, tier), cleanText);
        // 云端的第一段约 100 字（20 多秒），一段就够盖住换章。
        for (const chunk of chunks) {
          const speakText = this.normalizeChunkForSpeechWithMap(chunk.text).text;
          if (!speakText) continue;
          const key = this.aheadKey('cloud', this.cloudAheadVoiceKey(cloudVoiceId, tier), speed, speakText);
          if (!ahead.cloud.has(key)) {
            const task = this.cloudReader.synthesize(cloudVoiceId, speakText, speed);
            task.catch((): void => { if (ahead.cloud.get(key) === task) ahead.cloud.delete(key); });
            ahead.cloud.set(key, task);
          }
          keys.push(key);
          break;
        }
      } else {
        const chunks = this.coalescePunctuationOnlyChunks(
          this.splitCustomText(cleanText, SystemTtsReader.CUSTOM_TTS_CHUNK_LENGTH), cleanText);
        const limit = localVoice ? SystemTtsReader.AHEAD_LOCAL_CHUNKS :
          this.customTtsPrefetchWindow(customVoice as HttpTTS);
        let chars = 0;
        for (const chunk of chunks) {
          if (keys.length >= limit || (customVoice && chars >= SystemTtsReader.AHEAD_CUSTOM_CHARS)) break;
          const speakText = this.normalizeChunkForSpeech(chunk.text);
          if (!speakText) continue;
          const key = localVoice ? this.aheadKey('local', localVoice.id, speed, speakText) :
            this.aheadKey('custom', this.customAheadVoiceKey(customVoice as HttpTTS), speed, speakText);
          if (!ahead.audio.has(key)) {
            const task = localVoice ? LocalTtsEngine.synthesize(localVoice, speakText, speed) :
              this.httpReader.synthesize(customVoice as HttpTTS, speakText, speed);
            task.catch((): void => { if (ahead.audio.get(key) === task) ahead.audio.delete(key); });
            ahead.audio.set(key, task);
          }
          keys.push(key);
          chars += speakText.length;
        }
      }
      console.info(`[TTS] next chapter audio prepared ahead: segments=${keys.length}`);
    });
  }

  private aheadKey(route: string, voice: string, speed: number, speakText: string): string {
    return route + '|' + voice + '|' + speed.toFixed(3) + '|' + speakText;
  }

  private cloudAheadVoiceKey(voiceId: string, tier: string): string {
    return voiceId + '|' + tier;
  }

  private customAheadVoiceKey(voice: HttpTTS): string {
    return String(voice.id) + '|' + (voice.url || '');
  }

  /** 有提前合成好的就用它（失败了再现合成一次），没有就现合成。 */
  private aheadOr(route: string, voice: string, speed: number, speakText: string,
    synthesize: () => Promise<HttpTtsAudio>): Promise<HttpTtsAudio> {
    const key = this.aheadKey(route, voice, speed, speakText);
    const task = this.adoptedAhead.audio.get(key);
    if (!task) return synthesize();
    this.adoptedAhead.audio.delete(key);
    console.info(`[TTS] using audio prepared ahead: route=${route},chars=${speakText.length}`);
    return task.catch((): Promise<HttpTtsAudio> => synthesize());
  }

  /** 放掉没用上的提前合成结果（自定义音色占着的缓存文件要释放）。 */
  private discardAhead(store: TtsAheadAudio): void {
    store.audio.forEach((task: Promise<HttpTtsAudio>): void => {
      task.then((audio: HttpTtsAudio): void => this.httpReader.discardAudio(audio)).catch((): void => {});
    });
    store.audio.clear();
    store.cloud.forEach((task: Promise<CloudTtsAudio>): void => { task.catch((): void => {}); });
    store.cloud.clear();
  }

  /** 本章的段全部送去合成后通知一次调用方（onTailQueued），并记下最后那段何时合成完。 */
  private noteTailQueued(generation: number, settled: Promise<void>): void {
    if (this.chunkIndex < this.chunks.length || this.tailQueuedGeneration === generation ||
      this.readGeneration !== generation || !this.active) {
      return;
    }
    this.tailQueuedGeneration = generation;
    this.tailGate = settled;
    const callback = this.onTailQueued;
    if (!callback) return;
    setTimeout((): void => {
      if (this.readGeneration === generation && this.active) callback();
    }, 0);
  }

  /**
   * 等下一句的在线/自定义/离线合成结果。预取已经就绪就直接返回；等了 250ms 还没好、输出流还开着，
   * 就往 PCM 输出里垫静音，直到写入语音、停止、暂停或超时。熄屏时句间合成或重试稍慢，输出流一断数据，
   * 系统约一秒后判定应用“全部静音”并冻结进程，朗读就停在半章。换章时的垫静音见 finishWhenQueued。
   */
  private async awaitSynthesisJob<T>(generation: number, promise: Promise<T>): Promise<T> {
    let gapTimer: number = setTimeout((): void => {
      gapTimer = -1;
      if (this.readGeneration !== generation || !this.active || this.paused) return;
      this.httpReader.startGapFill(HttpTtsReader.SYNTHESIS_GAP_FILL_MAX_MS);
    }, SystemTtsReader.SYNTHESIS_WAIT_GAP_FILL_DELAY_MS);
    try {
      const result = await promise;
      // 换了一轮（跳句、换章）时输出归新一轮管，别把它刚垫上的静音停掉；同一轮里停止了才收掉。
      if (this.readGeneration === generation && !this.active) this.httpReader.stopGapFill();
      return result;
    } catch (error) {
      if (this.readGeneration === generation) this.httpReader.stopGapFill();
      throw error as Error;
    } finally {
      if (gapTimer >= 0) clearTimeout(gapTimer);
    }
  }

  private handleCustomVoiceError(generation: number, voice: HttpTTS, error: Error): void {
    if (this.readGeneration !== generation || !this.active) {
      return;
    }
    this.httpReader.stopGapFill();
    this.currentRequestId = '';
    this.active = false;
    const message = `自定义音色朗读失败：${voice.name || '未命名音色'} ${this.formatError(error)}`;
    console.error('[TTS] custom voice failed:', message);
    if (this.onError) this.onError(message);
  }

  private retryWithoutPcmData(generation: number): boolean {
    if (this.ttsPcmPlayType !== 0 || this.currentFocusChunkIndex < 0) {
      return false;
    }
    console.warn('[TTS] no pcm data with playType=0, fallback to playType=1');
    this.resetSystemPcmPipeline();
    this.pcmPlayer.stop();
    this.ttsPcmPlayType = 1;
    // 引擎自己出声，拿不到音频流，增益不起作用；回到 PCM 输出时渲染器启动会重新标记可用。
    PlaybackLoudnessGain.markSupported(PlaybackLoudnessGain.TTS, false);
    this.currentRequestId = '';
    this.currentSpeakStartedAt = 0;
    this.currentSpeakMinDuration = 0;
    this.completionPending = false;
    this.currentFocusChunk = null;
    this.currentFocusDuration = 0;
    this.currentFocusQueued = false;
    this.currentFocusAudioReceived = false;
    this.currentFocusAudioWritten = false;
    this.currentAudioWritePromise = Promise.resolve();
    this.currentFocusRetryCount = 0;
    this.chunkIndex = Math.max(0, Math.min(this.currentFocusChunkIndex, this.chunks.length));
    this.resplitRemainingForDirectPlay(this.chunkIndex);
    this.currentFocusChunkIndex = -1;
    this.clearSpeakWatchdog();
    this.speakNext(generation);
    return true;
  }

  /**
   * 引擎直接出声时拿不到 PCM，段内没法放提示点：把还没读的部分改回逐句切分（并在翻页处切开），
   * 免得一整段只在开头高亮一次、翻页要等下一段、暂停后从段首重读。
   */
  private resplitRemainingForDirectPlay(fromIndex: number): void {
    if (fromIndex < 0 || fromIndex >= this.chunks.length || !this.sourceText) {
      return;
    }
    const from = this.chunks[fromIndex].start;
    const tail = this.sourceText.substring(from);
    const breaks: number[] = [];
    for (const offset of this.optionFocusBreakOffsets) {
      if (offset > from) breaks.push(offset - from);
    }
    const parts = this.coalescePunctuationOnlyChunks(this.splitSystemSentenceText(tail, breaks), tail)
      .map((chunk: TtsChunk): TtsChunk => {
        return { text: chunk.text, start: chunk.start + from, end: chunk.end + from };
      });
    if (parts.length > 0) {
      this.chunks = this.chunks.slice(0, fromIndex).concat(parts);
    }
  }

  private notifyAudioStarted(): void {
    if (this.audioStarted) {
      return;
    }
    this.audioStarted = true;
    if (this.onAudioStart) {
      this.onAudioStart();
    }
  }

  private completeSystemPcmChunk(generation: number, requestId: string): void {
    if (this.readGeneration !== generation || !this.active || requestId !== this.currentRequestId ||
      !this.currentFocusChunk || this.currentFocusChunkIndex < 0) {
      return;
    }
    this.completionPending = true;
    this.clearSpeakWatchdog();
    const chunk = this.currentFocusChunk;
    const chunkIndex = this.currentFocusChunkIndex;
    const sampleRate = this.currentAudioSampleRate;
    const pcm = this.mergeSystemPcmBuffers(
      this.systemCurrentPcmBuffers, this.systemCurrentPcmSequences, this.systemCurrentPcmBytes);
    const normalizedPcm = this.normalizeSystemPcm(
      pcm, this.currentAudioSampleBit, this.currentAudioChannel, this.currentAudioType);
    const trimmedPcm = this.trimSystemPcmSilence(normalizedPcm, sampleRate, chunk.text);
    const fadedPcm = this.fadeSystemPcmEdges(trimmedPcm, sampleRate);
    const speed = this.getTtsSpeed();
    if (speed > 2 && fadedPcm.byteLength >= 4) {
      // 超过 2 倍的那部分在原生后台线程里变速，整段 WSOLA 放在主线程上会卡住界面。
      PcmTimeStretch.stretch16BitMonoAsync(fadedPcm, sampleRate, speed / 2)
        .then((stretchedPcm: ArrayBuffer): void => {
          this.finalizeSystemPcmChunk(generation, requestId, chunk, chunkIndex, sampleRate, stretchedPcm);
        })
        .catch((error: Error): void => {
          console.warn('[TTS] system pcm time stretch failed:', error);
          this.finalizeSystemPcmChunk(generation, requestId, chunk, chunkIndex, sampleRate, fadedPcm);
        });
      return;
    }
    this.finalizeSystemPcmChunk(generation, requestId, chunk, chunkIndex, sampleRate, fadedPcm);
  }

  private finalizeSystemPcmChunk(
    generation: number,
    requestId: string,
    chunk: TtsChunk,
    chunkIndex: number,
    sampleRate: number,
    playbackPcm: ArrayBuffer
  ): void {
    if (this.readGeneration !== generation || !this.active || requestId !== this.currentRequestId) {
      return;
    }
    if (playbackPcm.byteLength === 0) {
      this.completionPending = false;
      this.currentFocusAudioReceived = false;
      if (this.retryWithoutPcmData(generation)) {
        return;
      }
      this.failSystemPcmPlayback('系统音色返回的PCM音频为空');
      return;
    }
    this.systemReadySegments.push({
      index: chunkIndex,
      chunk: chunk,
      pcm: playbackPcm,
      sampleRate: sampleRate,
      focus: this.buildSystemFocusCues(chunk, playbackPcm, sampleRate)
    });
    this.systemBufferedSegmentCount++;
    console.info(`[TTS] system pcm segment ready: index=${chunkIndex},` +
      `bytes=${playbackPcm.byteLength},buffered=${this.systemBufferedSegmentCount}`);
    this.resetCurrentSystemRequestState();
    this.pumpSystemPcmPlayback(generation);
    this.continueSystemPcmSynthesis(generation);
  }

  private pumpSystemPcmPlayback(generation: number): void {
    if (this.readGeneration !== generation || !this.active || this.ttsPcmPlayType !== 0) {
      return;
    }
    if (!this.systemPlaybackStarted) {
      if (!this.systemSynthesisFinished &&
        this.systemReadySegments.length < SystemTtsReader.SYSTEM_TTS_START_BUFFER_SEGMENTS) {
        return;
      }
      this.systemPlaybackStarted = true;
      console.info(`[TTS] system pcm playback starts: buffered=${this.systemReadySegments.length}`);
    }
    while (this.systemReadySegments.length > 0) {
      const segment = this.systemReadySegments.shift() as SystemPcmSegment;
      const cues: PcmPlaybackCue[] = segment.focus.map((focus: SystemFocusCue): PcmPlaybackCue => {
        return {
          frameOffset: focus.frameOffset,
          callback: () => {
            if (this.readGeneration !== generation || !this.active || this.ttsPcmPlayType !== 0) {
              return;
            }
            if (this.onChunkStart) {
              this.onChunkStart(focus.chunk, segment.index);
            }
            this.notifyAudioStarted();
          }
        };
      });
      const writePromise = this.pcmPlayer.writeTimedSegment(segment.pcm, segment.sampleRate, cues);
      writePromise.then(() => {
        if (this.readGeneration !== generation || !this.active || this.ttsPcmPlayType !== 0) {
          return;
        }
        // Audio production must never depend on a UI-focus callback. The PCM
        // writeData completion provides backpressure independently of UI focus.
        this.systemBufferedSegmentCount = Math.max(0, this.systemBufferedSegmentCount - 1);
        this.continueSystemPcmSynthesis(generation);
      }).catch((error: Error) => {
        console.warn('[TTS] system pcm segment write failed:', error);
        if (this.readGeneration === generation && this.active && this.ttsPcmPlayType === 0) {
          // Never consume a synthesized paragraph whose PCM failed to enter the renderer. Advancing here makes
          // the chapter appear complete and is most noticeable when the failed segment is on the last page.
          this.failSystemPcmPlayback(`系统音频写入失败：${this.formatError(error as Object)}`);
        }
      });
      this.systemLastWritePromise = writePromise;
    }
    if (this.systemSynthesisFinished && !this.systemDrainScheduled) {
      this.systemDrainScheduled = true;
      this.finishSystemPcmPlayback(generation);
    }
  }

  private async finishSystemPcmPlayback(generation: number): Promise<void> {
    try {
      await this.systemLastWritePromise;
      if (this.finishWhenQueued(generation)) return;
      await this.pcmPlayer.drain();
    } catch (error) {
      console.warn('[TTS] drain system pcm playback failed:', error);
      if (this.readGeneration === generation && this.active) {
        this.failSystemPcmPlayback(`系统音频播放被中断：${this.formatError(error as Object)}`);
      }
      return;
    }
    if (this.readGeneration !== generation || !this.active || this.ttsPcmPlayType !== 0) {
      return;
    }
    this.finish(true);
  }

  private continueSystemPcmSynthesis(generation: number): void {
    if (this.readGeneration !== generation || !this.active || this.ttsPcmPlayType !== 0 ||
      this.currentRequestId) {
      return;
    }
    if (this.chunkIndex >= this.chunks.length) {
      this.systemSynthesisFinished = true;
      this.pumpSystemPcmPlayback(generation);
      return;
    }
    if (this.systemBufferedSegmentCount >= SystemTtsReader.SYSTEM_TTS_MAX_BUFFERED_SEGMENTS) {
      return;
    }
    this.speakNext(generation);
  }

  private resetCurrentSystemRequestState(): void {
    this.currentRequestId = '';
    this.currentSpeakStartedAt = 0;
    this.currentSpeakMinDuration = 0;
    this.completionPending = false;
    this.currentFocusChunk = null;
    this.currentFocusChunkIndex = -1;
    this.currentFocusDuration = 0;
    this.currentFocusQueued = false;
    this.currentFocusAudioReceived = false;
    this.currentFocusAudioWritten = false;
    this.currentAudioWritePromise = Promise.resolve();
    this.systemCurrentPcmBuffers = [];
    this.systemCurrentPcmSequences = [];
    this.systemCurrentPcmBytes = 0;
  }

  private resetSystemPcmPipeline(): void {
    this.systemCurrentPcmBuffers = [];
    this.systemCurrentPcmSequences = [];
    this.systemCurrentPcmBytes = 0;
    this.systemReadySegments = [];
    this.systemPlaybackStarted = false;
    this.systemSynthesisFinished = false;
    this.systemDrainScheduled = false;
    this.systemLastWritePromise = Promise.resolve();
    this.systemBufferedSegmentCount = 0;
  }

  private mergeSystemPcmBuffers(buffers: ArrayBuffer[], sequences: number[],
    totalBytes: number): ArrayBuffer {
    if (buffers.length === 0 || totalBytes <= 0) {
      return new ArrayBuffer(0);
    }
    if (buffers.length === 1) {
      return buffers[0].slice(0);
    }
    const order: number[] = [];
    for (let index = 0; index < buffers.length; index++) {
      order.push(index);
    }
    order.sort((left: number, right: number) =>
      (sequences[left] || left + 1) - (sequences[right] || right + 1));
    const merged = new ArrayBuffer(totalBytes);
    const output = new Uint8Array(merged);
    let offset = 0;
    for (const index of order) {
      const buffer = buffers[index];
      const bytes = new Uint8Array(buffer);
      output.set(bytes, offset);
      offset += bytes.length;
    }
    return merged;
  }

  private normalizeSystemPcm(pcm: ArrayBuffer, sampleBit: number,
    channelCount: number, audioType: string): ArrayBuffer {
    if (!pcm || pcm.byteLength === 0) {
      return new ArrayBuffer(0);
    }
    const type = (audioType || 'pcm').toLowerCase();
    if (type !== 'pcm') {
      console.warn(`[TTS] unexpected system audio type: ${audioType}`);
    }
    const safeBits = Math.round(sampleBit || 16);
    const safeChannels = Math.max(1, Math.round(channelCount || 1));
    if (safeBits !== 16) {
      console.warn(`[TTS] unexpected system pcm sample bits: ${safeBits}`);
      return pcm.byteLength % 2 === 0 ? pcm : pcm.slice(0, pcm.byteLength - 1);
    }
    const safeByteLength = pcm.byteLength - pcm.byteLength % (2 * safeChannels);
    if (safeByteLength <= 0) {
      return new ArrayBuffer(0);
    }
    if (safeChannels === 1) {
      return safeByteLength === pcm.byteLength ? pcm : pcm.slice(0, safeByteLength);
    }
    const input = new DataView(pcm, 0, safeByteLength);
    const frameCount = Math.floor(safeByteLength / (2 * safeChannels));
    const output = new ArrayBuffer(frameCount * 2);
    const outputView = new DataView(output);
    for (let frame = 0; frame < frameCount; frame++) {
      let total = 0;
      for (let channel = 0; channel < safeChannels; channel++) {
        total += input.getInt16((frame * safeChannels + channel) * 2, true);
      }
      outputView.setInt16(frame * 2, Math.max(-32768,
        Math.min(32767, Math.round(total / safeChannels))), true);
    }
    console.info(`[TTS] system pcm downmixed: channels=${safeChannels},frames=${frameCount}`);
    return output;
  }

  private fadeSystemPcmEdges(pcm: ArrayBuffer, sampleRate: number): ArrayBuffer {
    const frameCount = Math.floor(pcm.byteLength / 2);
    const fadeFrames = Math.min(Math.round(Math.max(8000, sampleRate || 16000) * 0.006),
      Math.floor(frameCount / 4));
    if (fadeFrames <= 1) {
      return pcm;
    }
    const result = pcm.slice(0);
    const view = new DataView(result);
    for (let index = 0; index < fadeFrames; index++) {
      const gain = index / fadeFrames;
      const first = view.getInt16(index * 2, true);
      const lastIndex = frameCount - index - 1;
      const last = view.getInt16(lastIndex * 2, true);
      view.setInt16(index * 2, Math.round(first * gain), true);
      view.setInt16(lastIndex * 2, Math.round(last * gain), true);
    }
    return result;
  }

  private trimSystemPcmSilence(pcm: ArrayBuffer, sampleRate: number, text: string): ArrayBuffer {
    const frameCount = Math.floor(pcm.byteLength / 2);
    const safeSampleRate = Math.max(8000, Math.round(sampleRate || 16000));
    if (frameCount < safeSampleRate / 4) {
      return pcm;
    }
    const view = new DataView(pcm);
    const threshold = 96;
    let firstActive = 0;
    while (firstActive < frameCount && Math.abs(view.getInt16(firstActive * 2, true)) <= threshold) {
      firstActive++;
    }
    let lastActive = frameCount - 1;
    while (lastActive > firstActive && Math.abs(view.getInt16(lastActive * 2, true)) <= threshold) {
      lastActive--;
    }
    if (firstActive >= frameCount || lastActive <= firstActive) {
      return pcm;
    }
    const leadingKeep = Math.round(safeSampleRate * 0.06);
    const trailingKeep = Math.round(safeSampleRate * this.systemTrailingPauseSeconds(text));
    const startFrame = firstActive > Math.round(safeSampleRate * 0.18) ?
      Math.max(0, firstActive - leadingKeep) : 0;
    const endFrame = frameCount - lastActive > trailingKeep + Math.round(safeSampleRate * 0.12) ?
      Math.min(frameCount, lastActive + trailingKeep + 1) : frameCount;
    if (startFrame <= 0 && endFrame >= frameCount) {
      return pcm;
    }
    return pcm.slice(startFrame * 2, endFrame * 2);
  }

  /**
   * 一段系统音色 PCM 里每句（以及跨页句子落在下一页的部分）从第几帧开始放。系统引擎不给逐字时间：
   * 先按字数（标点折算成停顿）估出每句的起点，再吸附到附近的句间停顿上；翻页点在所在句子里按字数插值。
   * 第一个提示点固定在第 0 帧，段内只有一句且不跨页时就和以前一样只有这一个。
   */
  private buildSystemFocusCues(chunk: TtsChunk, pcm: ArrayBuffer, sampleRate: number): SystemFocusCue[] {
    const whole: SystemFocusCue[] = [{ chunk: chunk, frameOffset: 0 }];
    const source = this.sourceText;
    const totalFrames = Math.floor(pcm.byteLength / 2);
    if (!source || totalFrames <= 0 || chunk.end > source.length ||
      source.substring(chunk.start, chunk.end) !== chunk.text) {
      return whole;
    }
    const sentences = this.splitSpeechSentences(source, chunk.start, chunk.end);
    const anchors: number[] = [];
    for (let index = 1; index < sentences.length; index++) {
      anchors.push(sentences[index].start);
    }
    const pageStarts = this.pageStartsWithin(source, chunk.start, chunk.end)
      .filter((offset: number): boolean => !anchors.includes(offset));
    if (anchors.length === 0 && pageStarts.length === 0) {
      return whole;
    }
    const weights: number[] = [0];
    for (let index = chunk.start; index < chunk.end; index++) {
      weights.push(weights[weights.length - 1] + this.speechWeightAt(source, index));
    }
    const totalWeight = weights[weights.length - 1];
    if (totalWeight <= 0) {
      return whole;
    }
    const estimates: number[] = anchors.map((offset: number): number =>
      totalFrames * weights[offset - chunk.start] / totalWeight);
    const anchorFrames = this.alignAnchorsToQuietRuns(this.findPcmQuietRuns(pcm, sampleRate), estimates,
      sampleRate, totalFrames);
    const boundaries = anchors.concat(pageStarts).sort((left: number, right: number) => left - right);
    const result: SystemFocusCue[] = [];
    let unitStart = chunk.start;
    let unitFrame = 0;
    for (let index = 0; index <= boundaries.length; index++) {
      const unitEnd = index < boundaries.length ? boundaries[index] : chunk.end;
      this.appendSystemFocusCue(result, source, unitStart, unitEnd, unitFrame);
      if (index === boundaries.length) {
        break;
      }
      unitStart = unitEnd;
      unitFrame = this.frameAtSpeechOffset(unitEnd, chunk, anchors, anchorFrames, weights, totalFrames);
    }
    return result.length > 0 ? result : whole;
  }

  /** (start, end) 里每一页的起点：页首若是上一句的收尾引号/标点，归上一页那句；页首若是缩进空白，以正文第一个字为准。 */
  private pageStartsWithin(source: string, start: number, end: number): number[] {
    const result: number[] = [];
    for (const rawOffset of this.optionFocusBreakOffsets) {
      if (rawOffset <= start || rawOffset >= end) {
        continue;
      }
      let offset = this.extendTtsBreak(source, rawOffset, end);
      while (offset < end && this.isTrimChar(source.charAt(offset))) {
        offset++;
      }
      if (offset > start && offset < end && !result.includes(offset)) {
        result.push(offset);
      }
    }
    return result.sort((left: number, right: number) => left - right);
  }

  /**
   * 一段朗读跨页时按页切开，并按字权重估出每部分从这段音频的多少比例处开始。拿不到逐字时间的音色
   * （自定义、离线、MiMo、云端按句时间轴）靠它在句子中间翻页：不然一段话跨到下一页，要等整段念完、
   * 下一段开始才翻过去。只估时间、不改合成分段（在翻页处切开合成，句中会多一次降调停顿）。
   * 不跨页时返回空数组。
   */
  private pagePartsOf(chunk: TtsChunk): TtsPagePart[] {
    const source = this.sourceText;
    if (!source || chunk.start < 0 || chunk.end > source.length || chunk.end <= chunk.start) {
      return [];
    }
    const pageStarts = this.pageStartsWithin(source, chunk.start, chunk.end);
    if (pageStarts.length === 0) {
      return [];
    }
    let totalWeight = 0;
    for (let index = chunk.start; index < chunk.end; index++) {
      totalWeight += this.speechWeightAt(source, index);
    }
    if (totalWeight <= 0) {
      return [];
    }
    const parts: TtsPagePart[] = [];
    let weight = 0;
    let cursor = chunk.start;
    for (let index = 0; index <= pageStarts.length; index++) {
      const partEnd = index < pageStarts.length ? pageStarts[index] : chunk.end;
      const pieces: TtsChunk[] = [];
      this.appendAbsoluteTextChunk(pieces, source, cursor, partEnd);
      if (pieces.length > 0) {
        parts.push({ chunk: pieces[0], ratio: weight / totalWeight });
      }
      for (let offset = cursor; offset < partEnd; offset++) {
        weight += this.speechWeightAt(source, offset);
      }
      cursor = partEnd;
    }
    return parts.length > 1 ? parts : [];
  }

  /**
   * 整段合成、拿不到逐字时间的音色（自定义、离线、MiMo）：这一段跨页时，念到下一页那部分就发出它的焦点，
   * 阅读页据此翻页并高亮下一页那半句。迟到的提示点由阅读页按“焦点不往回走”丢掉。
   */
  private pageTurnCues(generation: number, chunk: TtsChunk, index: number): AudioRatioCue[] {
    return this.pagePartsOf(chunk).slice(1).map((part: TtsPagePart): AudioRatioCue => {
      return {
        ratio: part.ratio,
        callback: (): void => {
          if (this.readGeneration !== generation || !this.active) {
            return;
          }
          if (this.onChunkStart) {
            this.onChunkStart(part.chunk, index);
          }
        }
      };
    });
  }

  private appendSystemFocusCue(result: SystemFocusCue[], source: string, start: number, end: number,
    frame: number): void {
    const chunks: TtsChunk[] = [];
    this.appendAbsoluteTextChunk(chunks, source, start, end);
    if (chunks.length === 0) {
      return;
    }
    const previous = result.length > 0 ? result[result.length - 1].frameOffset : -1;
    result.push({ chunk: chunks[0], frameOffset: Math.max(Math.round(frame), previous + 1) });
  }

  /** 句子起点直接用吸附好的帧；翻页点在前后两个句子起点之间按字数插值。 */
  private frameAtSpeechOffset(offset: number, chunk: TtsChunk, anchors: number[], anchorFrames: number[],
    weights: number[], totalFrames: number): number {
    let previousOffset = chunk.start;
    let previousFrame = 0;
    let nextOffset = chunk.end;
    let nextFrame = totalFrames;
    for (let index = 0; index < anchors.length; index++) {
      if (anchors[index] === offset) {
        return anchorFrames[index];
      }
      if (anchors[index] < offset) {
        previousOffset = anchors[index];
        previousFrame = anchorFrames[index];
      } else {
        nextOffset = anchors[index];
        nextFrame = anchorFrames[index];
        break;
      }
    }
    const span = weights[nextOffset - chunk.start] - weights[previousOffset - chunk.start];
    if (span <= 0 || nextFrame <= previousFrame) {
      return previousFrame;
    }
    const ratio = (weights[offset - chunk.start] - weights[previousOffset - chunk.start]) / span;
    return previousFrame + (nextFrame - previousFrame) * Math.max(0, Math.min(1, ratio));
  }

  /** 估算朗读时长用的字权重：一个汉字记 1，句末标点折成一次较长停顿，引号括号不占时间。 */
  private speechWeightAt(text: string, index: number): number {
    const value = text.charAt(index);
    const code = text.charCodeAt(index);
    if (value === '\n') return 1.6;
    if (this.isTrimChar(value)) return 0;
    if (value === '。' || value === '！' || value === '？' || value === '!' || value === '?' ||
      value === '；' || value === ';' || value === '…') {
      return 1.4;
    }
    if (value === '，' || value === ',' || value === '、' || value === '：' || value === ':' ||
      value === '—' || value === '–') {
      return 0.7;
    }
    if (this.isClosingPunctuation(value) || SystemTtsReader.SPEECH_LEADING_CHARS.includes(value)) return 0;
    if (code >= 0xDC00 && code <= 0xDFFF) return 0;
    if (code >= 0x30 && code <= 0x39) return 0.8;
    if ((code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a)) return 0.35;
    if (code < 0x80) return 0.2;
    return 1;
  }

  /**
   * 找 PCM 里连续至少 SYSTEM_QUIET_MIN_MS 的静音。阈值跟着这段的响度走（响亮部分的 4%），
   * 不同音色、不同音量增益下都能用。开头和结尾的静音不算（那不是句间停顿）。
   */
  private findPcmQuietRuns(pcm: ArrayBuffer, sampleRate: number): PcmQuietRun[] {
    const frames = Math.floor(pcm.byteLength / 2);
    const rate = Math.max(8000, Math.round(sampleRate || 16000));
    const windowFrames = Math.max(1, Math.round(rate * SystemTtsReader.SYSTEM_QUIET_WINDOW_MS / 1000));
    const windowCount = Math.floor(frames / windowFrames);
    if (windowCount < 4) {
      return [];
    }
    const samples = new Int16Array(pcm, 0, frames);
    const levels: number[] = [];
    for (let window = 0; window < windowCount; window++) {
      const base = window * windowFrames;
      let total = 0;
      let count = 0;
      for (let index = 0; index < windowFrames; index += 2) {
        total += Math.abs(samples[base + index]);
        count++;
      }
      levels.push(count > 0 ? total / count : 0);
    }
    const sorted = levels.slice().sort((left: number, right: number) => left - right);
    const loud = sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.9))];
    const threshold = Math.max(60, loud * 0.04);
    const minWindows = Math.max(1, Math.round(SystemTtsReader.SYSTEM_QUIET_MIN_MS / SystemTtsReader.SYSTEM_QUIET_WINDOW_MS));
    const runs: PcmQuietRun[] = [];
    let runStart = -1;
    for (let window = 0; window <= windowCount; window++) {
      const quiet = window < windowCount && levels[window] <= threshold;
      if (quiet) {
        if (runStart < 0) runStart = window;
        continue;
      }
      if (runStart >= 0 && window - runStart >= minWindows && runStart > 0 && window < windowCount) {
        runs.push({ start: runStart * windowFrames, end: window * windowFrames });
      }
      runStart = -1;
    }
    return runs;
  }

  /**
   * 把各句估算的起点按顺序对到停顿上（整体对齐，不是逐句就近）：语速不匀时估算会整体偏前或偏后，
   * 逐句找最近的停顿容易错位，一错后面全错。动态规划在“按顺序、每处停顿最多用一次”的前提下让总代价
   * 最小：离估算点越远代价越大，停顿越长越像句末代价越小，对不上停顿的句子记固定罚分并沿用估算位置。
   * 对上的句子取停顿结束前一点（下一句刚要出声）。返回的帧严格递增。
   */
  private alignAnchorsToQuietRuns(runs: PcmQuietRun[], estimates: number[], sampleRate: number,
    totalFrames: number): number[] {
    const rate = Math.max(8000, Math.round(sampleRate || 16000));
    const anchorCount = estimates.length;
    const runCount = runs.length;
    const reach = Math.max(2.5, totalFrames / rate * 0.35);
    const unmatchedPenalty = 1;
    const infinity = Number.MAX_VALUE / 4;
    // cost[i][j]：前 i 句用前 j 处停顿的最小代价；choice 记来路：0 跳过停顿，1 对上，2 这句不对停顿。
    const cost: number[][] = [];
    const choice: number[][] = [];
    for (let i = 0; i <= anchorCount; i++) {
      cost.push(new Array<number>(runCount + 1).fill(infinity));
      choice.push(new Array<number>(runCount + 1).fill(0));
    }
    for (let j = 0; j <= runCount; j++) {
      cost[0][j] = 0;
    }
    for (let i = 1; i <= anchorCount; i++) {
      cost[i][0] = cost[i - 1][0] + unmatchedPenalty;
      choice[i][0] = 2;
      for (let j = 1; j <= runCount; j++) {
        let best = cost[i][j - 1];
        let from = 0;
        const run = runs[j - 1];
        const distance = Math.abs((run.start + run.end) / 2 - estimates[i - 1]) / rate;
        if (distance <= reach && cost[i - 1][j - 1] < infinity) {
          const matched = cost[i - 1][j - 1] + distance - (run.end - run.start) / rate * 1.5;
          if (matched < best) {
            best = matched;
            from = 1;
          }
        }
        const skipped = cost[i - 1][j] + unmatchedPenalty;
        if (skipped < best) {
          best = skipped;
          from = 2;
        }
        cost[i][j] = best;
        choice[i][j] = from;
      }
    }
    const matchedRun: number[] = new Array<number>(anchorCount).fill(-1);
    let i = anchorCount;
    let j = runCount;
    while (i > 0) {
      const from = choice[i][j];
      if (j > 0 && from === 0) {
        j--;
      } else if (j > 0 && from === 1) {
        matchedRun[i - 1] = j - 1;
        i--;
        j--;
      } else {
        i--;
      }
    }
    const lead = Math.round(rate * 0.03);
    const frames: number[] = [];
    let previous = 0;
    for (let index = 0; index < anchorCount; index++) {
      let frame = 0;
      if (matchedRun[index] >= 0) {
        const run = runs[matchedRun[index]];
        frame = Math.max(run.start, run.end - lead);
      } else {
        // 夹在前后两个对上的停顿之间，免得顺序颠倒。
        let upper = totalFrames - 1;
        for (let next = index + 1; next < anchorCount; next++) {
          if (matchedRun[next] >= 0) {
            upper = runs[matchedRun[next]].start - 1;
            break;
          }
        }
        frame = Math.min(Math.round(estimates[index]), upper);
      }
      frame = Math.max(frame, previous + 1);
      frames.push(frame);
      previous = frame;
    }
    return frames;
  }

  private systemTrailingPauseSeconds(text: string): number {
    const value = (text || '').trim();
    let lastIndex = Math.max(0, value.length - 1);
    while (lastIndex > 0 && this.isClosingPunctuation(value.charAt(lastIndex))) {
      lastIndex--;
    }
    const last = value.charAt(lastIndex);
    if (last === '。' || last === '！' || last === '？' || last === '!' || last === '?') {
      return 0.26;
    }
    if (last === '；' || last === ';' || last === '：' || last === ':') {
      return 0.18;
    }
    if (last === '，' || last === ',' || last === '、') {
      return 0.12;
    }
    return 0.08;
  }

  private failSystemPcmPlayback(message: string): void {
    this.currentRequestId = '';
    this.active = false;
    this.clearSpeakWatchdog();
    console.error('[TTS] system pcm playback failed:', message);
    if (this.onError) {
      this.onError(message);
    }
  }

  private completeCurrentChunk(generation: number, requestId: string): void {
    if (this.readGeneration !== generation || !this.active || this.completionPending) {
      return;
    }
    if (this.ttsPcmPlayType === 0 && this.currentFocusAudioReceived) {
      this.completeSystemPcmChunk(generation, requestId);
      return;
    }
    this.completionPending = true;
    const writePromise = this.currentAudioWritePromise;
    writePromise
      .then(async () => {
        if (this.readGeneration !== generation || !this.active || requestId !== this.currentRequestId) {
          return;
        }
        this.clearSpeakWatchdog();
        if (this.chunkIndex >= this.chunks.length) {
          if (this.ttsPcmPlayType === 0 && this.finishWhenQueued(generation)) return;
          try {
            await this.pcmPlayer.drain();
          } catch (error) {
            console.warn('[TTS] drain pcm audio failed:', error);
            if (this.readGeneration === generation && this.active) {
              this.failSystemPcmPlayback(`系统音频播放被中断：${this.formatError(error as Object)}`);
            }
            return;
          }
          this.finishCurrentRead(generation, 0);
          return;
        }
        this.currentRequestId = '';
        this.currentSpeakStartedAt = 0;
        this.currentSpeakMinDuration = 0;
        this.completionPending = false;
        this.currentFocusChunk = null;
        this.currentFocusChunkIndex = -1;
        this.currentFocusDuration = 0;
        this.currentFocusQueued = false;
        this.currentFocusAudioReceived = false;
        this.currentFocusAudioWritten = false;
        this.currentAudioWritePromise = Promise.resolve();
        this.speakNext(generation);
      })
      .catch((error: Error) => {
        if (this.readGeneration !== generation || !this.active || requestId !== this.currentRequestId) {
          return;
        }
        console.warn('[TTS] wait current pcm write failed:', error);
        // The old fallback called speakNext(), silently dropping this chunk. Stop at the failed chunk so resume
        // starts from the same visible paragraph instead of jumping several lines or entering the next chapter.
        this.failSystemPcmPlayback(`系统音频写入失败：${this.formatError(error as Object)}`);
      });
  }

  private emitCurrentCustomChunkFocus(generation: number): void {
    if (this.readGeneration !== generation || !this.active || this.currentFocusQueued ||
      !this.currentFocusChunk || this.currentFocusChunkIndex < 0) {
      return;
    }
    this.currentFocusQueued = true;
    if (this.onChunkStart) {
      this.onChunkStart(this.currentFocusChunk, this.currentFocusChunkIndex);
    }
    this.notifyAudioStarted();
  }

  private emitCurrentSystemChunkFocus(generation: number): void {
    if (this.readGeneration !== generation || !this.active || this.currentFocusQueued ||
      !this.currentFocusChunk || this.currentFocusChunkIndex < 0) {
      return;
    }
    this.currentFocusQueued = true;
    if (this.onChunkStart) {
      this.onChunkStart(this.currentFocusChunk, this.currentFocusChunkIndex);
    }
  }

  private armSpeakWatchdog(generation: number, chunkIndex: number): void {
    this.clearSpeakWatchdog();
    this.speakWatchdogId = setTimeout(() => {
      this.recoverStalledSpeak(generation, chunkIndex);
    }, this.speakWatchdogTimeoutMs());
  }

  private speakWatchdogTimeoutMs(): number {
    if (this.ttsPcmPlayType === 1 && this.currentSpeakMinDuration > 0) {
      // Direct playback may legitimately spend more than 12 seconds on a long
      // chunk. Firing the old fixed watchdog interrupted that audible chunk and
      // replayed/reordered it.
      return Math.max(12000,
        Math.round(this.currentSpeakMinDuration + SystemTtsReader.DIRECT_PLAY_COMPLETION_GRACE_MS));
    }
    return 12000;
  }

  private clearSpeakWatchdog(): void {
    if (this.speakWatchdogId < 0) {
      return;
    }
    clearTimeout(this.speakWatchdogId);
    this.speakWatchdogId = -1;
  }

  private async recoverStalledSpeak(generation: number, chunkIndex: number): Promise<void> {
    if (this.readGeneration !== generation || !this.active || this.currentFocusAudioWritten ||
      this.completionPending || this.currentFocusChunkIndex !== chunkIndex) {
      return;
    }
    if (this.ttsPcmPlayType === 1 && this.currentFocusQueued && this.currentRequestId) {
      // onStart proved that direct playback began. If only onComplete is lost,
      // completing after the estimated duration is safer than stopping the
      // engine and replaying the same chunk.
      const requestId = this.currentRequestId;
      console.warn(`[TTS] direct-play completion recovered after timeout: request=${requestId},` +
        `chunk=${chunkIndex}`);
      this.completeCurrentChunk(generation, requestId);
      return;
    }
    if (this.retryWithoutPcmData(generation)) {
      return;
    }
    if (this.currentFocusRetryCount >= 2) {
      this.currentRequestId = '';
      this.active = false;
      const message = `系统朗读无音频回调：${this.currentVoiceLabel()}`;
      console.warn('[TTS] speak watchdog exhausted:', message);
      if (this.onError) {
        this.onError(message);
      }
      return;
    }
    this.currentFocusRetryCount++;
    console.warn(`[TTS] speak watchdog retry ${this.currentFocusRetryCount}: ${this.currentVoiceLabel()}`);
    try {
      this.currentRequestId = '';
      this.currentSpeakStartedAt = 0;
      this.currentSpeakMinDuration = 0;
      this.completionPending = false;
      this.currentFocusQueued = false;
      this.currentFocusAudioReceived = false;
      this.currentFocusAudioWritten = false;
      this.currentAudioWritePromise = Promise.resolve();
      this.chunkIndex = Math.max(0, Math.min(chunkIndex, this.chunks.length));
      this.resetSystemPcmPipeline();
      this.pcmPlayer.stop();
      if (this.engine) {
        try {
          this.suppressEngineStopEvent = true;
          this.engine.shutdown();
        } catch (_) {
        } finally {
          setTimeout(() => {
            this.suppressEngineStopEvent = false;
          }, 500);
        }
        this.engine = null;
      }
      const engine = await this.ensureEngine();
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      this.bindEngineListener(generation, engine);
      this.speakNext(generation);
    } catch (error) {
      this.currentRequestId = '';
      this.active = false;
      const message = `系统朗读恢复失败：${this.currentVoiceLabel()} ${this.formatError(error)}`;
      console.error('[TTS] speak watchdog recover failed:', message);
      if (this.onError) {
        this.onError(message);
      }
    }
  }

  private finishCurrentRead(generation: number, waitMs: number): void {
    setTimeout(() => {
      if (this.readGeneration !== generation || !this.active) {
        return;
      }
      this.finish(true);
    }, waitMs);
  }

  private splitCloudFocusChunks(chunk: TtsChunk): TtsChunk[] {
    const sentenceChunks = this.splitText(
      chunk.text, SystemTtsReader.CLOUD_TTS_FOCUS_CHUNK_LENGTH);
    const result: TtsChunk[] = [];
    for (const sentenceChunk of sentenceChunks) {
      const absoluteStart = chunk.start + sentenceChunk.start;
      const absoluteEnd = chunk.start + sentenceChunk.end;
      let partStart = absoluteStart;
      for (const breakOffset of this.optionFocusBreakOffsets) {
        if (breakOffset <= partStart) {
          continue;
        }
        if (breakOffset >= absoluteEnd) {
          break;
        }
        const partEnd = this.extendTtsBreak(chunk.text, breakOffset - chunk.start,
          absoluteEnd - chunk.start) + chunk.start;
        this.appendFocusChunk(result, chunk, partStart, partEnd);
        partStart = partEnd;
      }
      this.appendFocusChunk(result, chunk, partStart, absoluteEnd);
    }
    return result.length > 0 ? result : [chunk];
  }

  private appendFocusChunk(result: TtsChunk[], sourceChunk: TtsChunk, start: number, end: number): void {
    let safeStart = Math.max(sourceChunk.start, Math.min(start, sourceChunk.end));
    let safeEnd = Math.max(safeStart, Math.min(end, sourceChunk.end));
    while (safeStart < safeEnd &&
      this.isTrimChar(sourceChunk.text.charAt(safeStart - sourceChunk.start))) {
      safeStart++;
    }
    while (safeEnd > safeStart &&
      this.isTrimChar(sourceChunk.text.charAt(safeEnd - sourceChunk.start - 1))) {
      safeEnd--;
    }
    if (safeEnd <= safeStart) {
      return;
    }
    result.push({
      text: sourceChunk.text.substring(safeStart - sourceChunk.start, safeEnd - sourceChunk.start),
      start: safeStart,
      end: safeEnd
    });
  }

  private normalizeFocusBreakOffsets(offsets: number[] | undefined, textLength: number): number[] {
    if (!offsets || offsets.length === 0 || textLength <= 0) {
      return [];
    }
    const candidates: number[] = [];
    for (const offset of offsets) {
      const value = Math.round(offset);
      if (!Number.isFinite(value) || value <= 0 || value >= textLength) {
        continue;
      }
      candidates.push(value);
    }
    candidates.sort((left: number, right: number) => left - right);
    const result: number[] = [];
    for (const value of candidates) {
      if (result.length === 0 || result[result.length - 1] !== value) {
        result.push(value);
      }
    }
    return result;
  }

  /**
   * End offset of the last character start() can turn into an audible chunk. It must run the same
   * sanitizing as start(): a trailing decorative line (a lone ">", "***", "---" ...) is blanked there
   * and trimmed off the final chunk, so measuring the raw text would point past anything ever spoken.
   */
  speechTextEnd(text: string): number {
    const cleanText = this.normalizeText(text);
    let end = cleanText.length;
    while (end > 0 && this.isTrimChar(cleanText.charAt(end - 1))) {
      end--;
    }
    return end;
  }

  private normalizeText(text: string): string {
    return this.sanitizeStructuralSpeechArtifacts(
      this.replaceUnsafeSpeechCharacters((text || '').replace(/\r\n/g, '\n')));
  }

  private sanitizeStructuralSpeechArtifacts(text: string): string {
    if (!text) return '';
    return text.split('\n').map((line: string): string => {
      const trimmed = line.trim();
      if (!trimmed) return line;
      // Treat x/× dimensions and two-or-more-digit multiplication layouts as structural.
      // A standalone expression such as "3*4" must remain available to the math normalizer.
      const dimensionOnly = /^\d{1,5}\s*[x×]\s*\d{1,5}$/.test(trimmed) ||
        /^\d{2,5}\s*\*\s*\d{2,5}$/.test(trimmed);
      const signatures = [
        /\bjava\.(?:ajax|base64Decode|put|get)\s*\(/i,
        /\.match\s*\(\s*\//i,
        /\bsrc\s*=/i,
        /<\/?js>|@js:/i,
        /\b(?:JSON\.parse|document\.querySelector)\s*\(/i,
        /=>|\bfunction\s*\(/i
      ];
      let signatureCount = 0;
      for (const signature of signatures) {
        if (signature.test(trimmed)) signatureCount++;
      }
      // Sources commonly use long runs of *, #, &, dashes or similar symbols as scene separators.
      // Do not cap the run length: a rendered separator often contains dozens of characters and the
      // old 16-character limit let exactly those lines through to be spoken one symbol at a time.
      const decorativePunctuationOnly = /^[\s=;:{}()[\].,+*#&＊＃＆_~～·•—–|｜\/\\\-!！?？%％^＾@＠<>《》]+$/.test(trimmed);
      let sanitized = line;
      if (!dimensionOnly && !decorativePunctuationOnly && signatureCount < 1) {
        // Remove only long repeated decorative runs embedded in otherwise readable text.
        // Single punctuation and short runs remain meaningful (e.g. "啊！！").
        const hasUrl = /\b(?:https?|ftp):\/\//i.test(trimmed);
        if (!hasUrl) {
          sanitized = sanitized.replace(/([*#&=+＋~～·•—–|｜_\/\\\-!！?？%％^＾@＠:：<>《》])\1{2,}/g,
            (match: string): string => ' '.repeat(match.length));
        }
        return sanitized;
      }
      // Replace one-for-one so chunk/focus offsets continue to map to the original reader document.
      return ' '.repeat(line.length);
    }).join('\n');
  }

  /**
   * Normalize a chunk for synthesis.
   *
   * `protectTailPause` keeps a trailing comma/ideographic comma. Splitters return break
   * offsets that already include the punctuation, and that punctuation is the only signal
   * telling the engine the sentence continues. Removing it made the engine treat a
   * mid-sentence break as the end of the input and close the sentence with falling pitch,
   * which is audible as "half a sentence read as a whole sentence". Only the final chunk of
   * the requested range has nothing following it, so only that one still drops the comma.
   */
  private normalizeChunkForSpeech(text: string, protectTailPause: boolean = true): string {
    const normalized = this.stripFootnoteMarkers(this.stripDecorativeSpeechSymbols(
      this.normalizeMathNotationForSpeech(this.stripKaomojiForSpeech(this.replaceUnsafeSpeechCharacters(text || '')))))
      .replace(/\r\n/g, '\n')
      .replace(/\s*\n+\s*/g, '。')
      .replace(/[ \t]{2,}/g, ' ')
      .replace(/，{2,}/g, '，')
      .replace(/。{2,}/g, '。')
      .replace(/([！!?！？])\1+/g, '$1')
      .replace(/(?:\.{3,}|…{2,})/g, '…')
      .replace(/^[，。！？；;：:,.!?…]+/, '')
      .trim();
    // 只剩标点、符号、表情的片段引擎出不了声，也不回完成回调，朗读会卡在这里直到超时报错；当作不用读。
    if (!this.hasSpeakableContent(normalized)) {
      return '';
    }
    if (protectTailPause) {
      return normalized;
    }
    return normalized.replace(/[，,]+$/, '');
  }

  /**
   * Merge chunks whose speech payload contains only punctuation/whitespace. A splitter is
   * intentionally punctuation-aware, so a trailing ellipsis can otherwise become a separate
   * audio request. Keeping it attached to the previous chunk avoids empty-audio callbacks while
   * preserving the source range used by reader highlighting and chapter-end confirmation.
   */
  private coalescePunctuationOnlyChunks(chunks: TtsChunk[], source: string): TtsChunk[] {
    if (!chunks || chunks.length === 0) return [];
    const result: TtsChunk[] = [];
    for (const chunk of chunks) {
      const speech = this.normalizeChunkForSpeech(chunk.text);
      if (speech && !this.isSpeechOnlyPunctuation(speech)) {
        result.push({ text: chunk.text, start: chunk.start, end: chunk.end });
        continue;
      }
      if (result.length === 0) {
        // Leading decorative punctuation has no useful audible content. Drop it rather than
        // creating an audio request that may never emit a completion callback.
        continue;
      }
      const previous = result[result.length - 1];
      const mergedEnd = Math.max(previous.end, chunk.end);
      previous.end = mergedEnd;
      previous.text = source.substring(previous.start, mergedEnd);
    }
    return result;
  }

  /** Return true when a normalized chunk has no letters/numbers/words, only punctuation or symbols. */
  private isSpeechOnlyPunctuation(text: string): boolean {
    const value = (text || '').trim();
    if (!value) return true;
    for (let index = 0; index < value.length; index++) {
      const code = value.charCodeAt(index);
      if (this.isSpeechPunctuationCode(code)) continue;
      return !this.hasSpeakableContent(value);
    }
    return true;
  }

  /**
   * 片段里有没有引擎念得出声的内容：汉字、假名、拉丁字母、数字有一个就算；其它文字（希腊、西里尔、
   * 韩文等）要连着出现几个才算——整句外文照读，颜文字里零星的“ω”“д”不算。符号、制表符、表情不算。
   */
  private hasSpeakableContent(text: string): boolean {
    const value = text || '';
    let otherLetters = 0;
    for (let index = 0; index < value.length; index++) {
      const code = value.charCodeAt(index);
      if ((code >= 0x30 && code <= 0x39) || (code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a)) {
        return true;
      }
      if (code < 0xc0) continue;
      if ((code >= 0x3400 && code <= 0x9fff) || (code >= 0xf900 && code <= 0xfaff) ||
        (code >= 0xd840 && code <= 0xd87f)) {
        return true;
      }
      if ((code >= 0x3041 && code <= 0x3096) || (code >= 0x30a1 && code <= 0x30fa) ||
        (code >= 0x3105 && code <= 0x312f)) {
        return true;
      }
      if ((code >= 0xff10 && code <= 0xff19) || (code >= 0xff21 && code <= 0xff3a) ||
        (code >= 0xff41 && code <= 0xff5a)) {
        return true;
      }
      if (code <= 0x024f) {
        if (code !== 0xd7 && code !== 0xf7) return true;
        continue;
      }
      if ((code >= 0x0370 && code <= 0x1fff) || (code >= 0xac00 && code <= 0xd7af)) {
        otherLetters++;
        if (otherLetters >= 4) return true;
      }
    }
    return false;
  }

  private isSpeechPunctuationCode(code: number): boolean {
    // ASCII punctuation and controls.
    if (code <= 0x2f || (code >= 0x3a && code <= 0x40) ||
      (code >= 0x5b && code <= 0x60) || (code >= 0x7b && code <= 0x7e)) return true;
    // Unicode punctuation blocks commonly found in book sources. Keep letters/digits outside
    // these blocks as readable content (including CJK, kana, Cyrillic and emoji).
    if ((code >= 0x2000 && code <= 0x206f) ||
      (code >= 0x2e00 && code <= 0x2e7f) ||
      (code >= 0x3000 && code <= 0x303f)) return true;
    // The halfwidth/fullwidth forms block is NOT uniformly punctuation: U+FF10-FF19 are full
    // width digits and U+FF21-FF5A are full width letters. Treating the whole block as
    // punctuation classified a chunk such as "ＡＢＣ１２３" as punctuation-only, which silently
    // merged or dropped real content. Whitelist only the punctuation sub-ranges.
    if ((code >= 0xff01 && code <= 0xff0f) ||
      (code >= 0xff1a && code <= 0xff20) ||
      (code >= 0xff3b && code <= 0xff40) ||
      (code >= 0xff5b && code <= 0xff65)) return true;
    return false;
  }

  /**
   * Normalize once and retain a source-code-unit to speech-code-unit map. The map is deliberately
   * calculated from prefixes so every replacement (math, whitespace, punctuation and trimming)
   * follows the exact same rules as the text sent to the service.
   */
  private normalizeChunkForSpeechWithMap(text: string,
    protectTailPause: boolean = true): NormalizedSpeechText {
    const source = text || '';
    const offsets: number[] = [];
    for (let index = 0; index <= source.length; index++) {
      offsets.push(this.normalizeChunkForSpeech(source.substring(0, index), protectTailPause).length);
    }
    // 只有打完才会被去掉的内容（注释编号“[12]”）在打到一半时前缀反而更长；从后往前取最小，
    // 让映射保持不减，那几个字都对到注释编号被去掉后的位置。
    for (let index = offsets.length - 2; index >= 0; index--) {
      offsets[index] = Math.min(offsets[index], offsets[index + 1]);
    }
    return {
      text: this.normalizeChunkForSpeech(source, protectTailPause),
      sourceToSpeechOffsets: offsets
    };
  }

  /**
   * Make common mathematical notation explicit for Chinese TTS. This is applied only to
   * the text sent to the synthesizer; TtsChunk offsets still refer to the original text so
   * reader highlighting and resume positions remain unchanged.
   */
  private normalizeMathNotationForSpeech(text: string): string {
    if (!text) return '';
    let result = text;
    const english = (this.getTtsLanguage() || '').toLowerCase().startsWith('en');
    if (english) {
      result = result.replace(/(\d+(?:[.．]\d+)?)\s*[%％]/g,
        (_match: string, value: string): string => `${value} percent`);
      result = result.replace(/(\d+)\s*[.．]\s*(\d+)/g,
        (_match: string, left: string, right: string): string => `${left} point ${right}`);
      result = result.replace(/(\d+)\s*[\/／]\s*(\d+)/g,
        (match: string, numerator: string, denominator: string): string => {
          return (numerator.length > 1 && numerator.charAt(0) === '0') ||
            (denominator.length > 1 && denominator.charAt(0) === '0') ? match :
            `${numerator} over ${denominator}`;
        });
      result = result.replace(/(\d+)\s*[×*＊]\s*(\d+)/g,
        (_match: string, left: string, right: string): string => `${left} times ${right}`);
      result = result.replace(/(\d+)\s*[÷]\s*(\d+)/g,
        (_match: string, left: string, right: string): string => `${left} divided by ${right}`);
      result = result.replace(/(\d+)\s*=\s*(\d+)/g,
        (_match: string, left: string, right: string): string => `${left} equals ${right}`);
      return result;
    }
    result = result.replace(/(\d+(?:[.．]\d+)?)\s*[%％]/g,
      (_match: string, value: string): string => `百分之${value}`);
    result = result.replace(/(\d+)\s*[.．]\s*(\d+)/g,
      (_match: string, left: string, right: string): string => `${left}点${right}`);
    result = result.replace(/(\d+)\s*[\/／]\s*(\d+)/g,
      (match: string, numerator: string, denominator: string): string => {
        // Keep zero-padded date-like forms such as 03/04 unchanged. For ordinary proper
        // fractions (3/4), Chinese reads the denominator first: “四分之三”.
        if ((numerator.length > 1 && numerator.charAt(0) === '0') ||
          (denominator.length > 1 && denominator.charAt(0) === '0')) return match;
        const numeratorValue = Number(numerator);
        const denominatorValue = Number(denominator);
        if (!Number.isFinite(numeratorValue) || !Number.isFinite(denominatorValue) ||
          numeratorValue <= 0 || denominatorValue <= numeratorValue || denominatorValue > 999) {
          return match;
        }
        return `${denominator}分之${numerator}`;
      });
    result = result.replace(/(\d+)\s*[×*＊]\s*(\d+)/g,
      (_match: string, left: string, right: string): string => `${left}乘以${right}`);
    result = result.replace(/(\d+)\s*[÷]\s*(\d+)/g,
      (_match: string, left: string, right: string): string => `${left}除以${right}`);
    result = result.replace(/(\d+)\s*=\s*(\d+)/g,
      (_match: string, left: string, right: string): string => `${left}等于${right}`);
    return result;
  }

  /**
   * Drop marker symbols that have no spoken meaning in prose: a "*" before a paragraph (scene
   * break), "**强调**", "※注" or "★" bullets. The system engine skips them silently, but custom
   * online/offline voices read them out as "星号". Runs after math normalization so "3*4" has
   * already become "3乘以4". Only applied to the synthesizer text; chunk offsets are untouched.
   */
  private stripDecorativeSpeechSymbols(text: string): string {
    if (!text) return '';
    return text.replace(/[*＊※★☆◆◇■□●◎▲△▼▽♦♢❖✦✧]+/g, '');
  }

  /**
   * 去掉颜文字，免得被念成“圆圈、o、圆圈”或者让引擎卡住：括号里的脸“(⊙o⊙)”“(´ο｀*)”连同两边的
   * 手臂“ε=”“╯︵ ┻━┻”和多出来的“)))”，以及不带括号的“>_<”“T_T”。括号里有汉字或数字的、
   * 字母比符号多的（“(笑)”“(50%)”“(a_b)”“(C++)”）都当正文照读。只作用于合成文本，原文偏移不变。
   */
  private stripKaomojiForSpeech(text: string): string {
    if (!text) return '';
    // 先去带括号的：“(T_T)”要整个去掉，先处理里面的眼睛会剩下一对空括号。
    const faces = text.indexOf('(') < 0 && text.indexOf('（') < 0 ? text : this.stripBracketKaomoji(text);
    if (faces.indexOf('_') < 0 && faces.indexOf('＿') < 0 && faces.indexOf('﹏') < 0) return faces;
    return faces.replace(
      /(^|[^A-Za-z0-9])[\^＾>＞<＜→←=＝\-￣TＴ;；°][_＿﹏]{1,3}[\^＾>＞<＜→←=＝\-￣TＴ;；°]\|{0,3}(?![A-Za-z0-9])/g, '$1');
  }

  private stripBracketKaomoji(source: string): string {
    let result = '';
    let index = 0;
    while (index < source.length) {
      const code = source.charCodeAt(index);
      if (code !== 0x28 && code !== 0xff08) {
        result += source.charAt(index);
        index++;
        continue;
      }
      let close = -1;
      for (let cursor = index + 1; cursor < source.length && cursor <= index + 16; cursor++) {
        const inner = source.charCodeAt(cursor);
        if (inner === 0x29 || inner === 0xff09) {
          close = cursor;
          break;
        }
        if (inner === 0x28 || inner === 0xff08 || inner === 0x0a) break;
      }
      if (close < 0 || !this.isKaomojiFace(source.substring(index + 1, close))) {
        result += source.charAt(index);
        index++;
        continue;
      }
      // 左臂：已经写进 result 的末尾几个符号。
      let keep = result.length;
      while (keep > 0 && result.length - keep < 4 &&
        this.isKaomojiArmCode(result.charCodeAt(keep - 1), keep > 1 ? result.charCodeAt(keep - 2) : 0)) {
        keep--;
      }
      result = result.substring(0, keep);
      // 右臂：多出来的右括号、符号，中间隔一个空格的“ ┻━┻”也算。
      let next = close + 1;
      while (next < source.length && next - close <= 8) {
        const arm = source.charCodeAt(next);
        const after = next + 1 < source.length ? source.charCodeAt(next + 1) : 0;
        if (arm === 0x29 || arm === 0xff09 || this.isKaomojiArmCode(arm, after)) {
          next++;
        } else if (arm === 0x20 && after !== 0 && this.isKaomojiSymbolCode(after)) {
          next += 2;
        } else {
          break;
        }
      }
      index = next;
    }
    return result;
  }

  /** 括号里的内容是不是一张脸：没有汉字和数字，有符号，而且符号不比字母少（或是“T_T”这样对称的眼睛）。 */
  private isKaomojiFace(content: string): boolean {
    if (!content) return false;
    let symbols = 0;
    let words = 0;
    for (let index = 0; index < content.length; index++) {
      const code = content.charCodeAt(index);
      if ((code >= 0x3400 && code <= 0x9fff) || (code >= 0xf900 && code <= 0xfaff) ||
        (code >= 0x30 && code <= 0x39) || (code >= 0xff10 && code <= 0xff19)) {
        return false;
      }
      if (this.isKaomojiSymbolCode(code)) {
        symbols++;
      } else if ((code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a) ||
        (code >= 0xc0 && code <= 0x024f) || (code >= 0xff21 && code <= 0xff3a) || (code >= 0xff41 && code <= 0xff5a) ||
        (code >= 0x3041 && code <= 0x3096) || (code >= 0x30a1 && code <= 0x30fa)) {
        words++;
      }
    }
    if (symbols === 0) return false;
    if (words === 0 || symbols > words) return true;
    return words === 2 && content.length <= 5 && content.charAt(0) === content.charAt(content.length - 1) &&
      !this.isKaomojiSymbolCode(content.charCodeAt(0));
  }

  /**
   * 颜文字里当五官用、正文里没有读音的符号。逗号句号引号、连接号和省略号不算；“+ # & @ $ / \ %”
   * 在“(C++)”“(A&B)”里是正文，也不算。
   */
  private isKaomojiSymbolCode(code: number): boolean {
    if (code < 0x80) {
      return code === 0x5e || code === 0x5f || code === 0x60 || code === 0x3d || code === 0x7e || code === 0x2a ||
        code === 0x3c || code === 0x3e || code === 0x7c;
    }
    if (code <= 0xbf) return code >= 0xa1;
    if (code === 0xd7 || code === 0xf7) return true;
    if (code >= 0x02b0 && code <= 0x036f) return true;
    if (code >= 0x2020 && code <= 0x205e) return code !== 0x2026;
    if ((code >= 0x2190 && code <= 0x245f) || (code >= 0x2500 && code <= 0x2bff)) return true;
    if ((code >= 0x309b && code <= 0x309e) || code === 0x30fb || code === 0x30fd || code === 0x30fe) return true;
    if (code >= 0xfe30 && code <= 0xfe6f) return true;
    if (code === 0xff0a || code === 0xff1c || code === 0xff1d || code === 0xff1e || code === 0xff3e ||
      code === 0xff3f || code === 0xff40 || code === 0xff5c || code === 0xff5e) {
      return true;
    }
    return (code >= 0xff61 && code <= 0xff9f) || (code >= 0xffe0 && code <= 0xffee);
  }

  /**
   * 紧挨着脸的手臂：符号、单独一个的外文字母（“ε”“σ”“٩”“ლ”）、当手用的假名（“ノ”“ヽ”“っ”“づ”）
   * 和单独一个的“o”“d”“b”“m”。neighbor 是它外侧那个字：同一种文字说明它属于一个词，不是手臂。
   */
  private isKaomojiArmCode(code: number, neighbor: number): boolean {
    if (this.isKaomojiSymbolCode(code)) return true;
    if (code === 0x2b || code === 0x5c || code === 0x2f || code === 0xff3c || code === 0xff0f) return true;
    if (code >= 0x0370 && code <= 0x1fff) {
      return !(neighbor >= 0x0370 && neighbor <= 0x1fff);
    }
    if (code === 0x30ce || code === 0x30b7 || code === 0x30c4 || code === 0x3063 || code === 0x3065) {
      return !(neighbor >= 0x3041 && neighbor <= 0x30fa);
    }
    if (code === 0x6f || code === 0x4f || code === 0x64 || code === 0x62 || code === 0x6d) {
      return !((neighbor >= 0x30 && neighbor <= 0x39) || (neighbor >= 0x41 && neighbor <= 0x5a) ||
        (neighbor >= 0x61 && neighbor <= 0x7a));
    }
    return false;
  }

  /**
   * 正文里的注释编号“[12]”“【3】”“〔4〕”会被读成“十二”“三”。只去掉方括号里只有 1～3 位数字的，
   * “[第一章]”“【公告】”这类有字的照读。只作用于合成文本，原文偏移不变。
   */
  private stripFootnoteMarkers(text: string): string {
    if (!text) return '';
    return text.replace(/[\[【〔［]\s*\d{1,3}\s*[\]】〕］]/g, '');
  }

  /**
   * Replace invisible controls and damaged UTF-16 units one-for-one. Keeping the code-unit
   * length stable is important because chunk offsets are also used to focus the reader page.
   */
  private replaceUnsafeSpeechCharacters(text: string): string {
    if (!text) return '';
    let result = '';
    for (let index = 0; index < text.length; index++) {
      const code = text.charCodeAt(index);
      if (code >= 0xD800 && code <= 0xDBFF) {
        const next = index + 1 < text.length ? text.charCodeAt(index + 1) : 0;
        if (next >= 0xDC00 && next <= 0xDFFF) {
          result += text.charAt(index) + text.charAt(index + 1);
          index++;
        } else {
          result += ' ';
        }
        continue;
      }
      if (code >= 0xDC00 && code <= 0xDFFF) {
        result += ' ';
        continue;
      }
      const unsafeControl = code <= 0x0008 || (code >= 0x000B && code <= 0x000C) ||
        (code >= 0x000E && code <= 0x001F) || (code >= 0x007F && code <= 0x009F);
      const invisibleFormatting = (code >= 0x200B && code <= 0x200F) ||
        (code >= 0x202A && code <= 0x202E) || (code >= 0x2060 && code <= 0x206F) ||
        code === 0xFEFF || code === 0xFFFD;
      result += unsafeControl || invisibleFormatting ? ' ' : text.charAt(index);
    }
    return result;
  }

  private estimateSpeakDuration(text: string): number {
    const value = text || '';
    const readableChars = value.replace(/\s/g, '').length;
    const punctuationMatches = value.match(/[，。！？；;,.!?、]/g);
    const punctuationCount = punctuationMatches ? punctuationMatches.length : 0;
    const speed = Math.max(0.5, Math.min(2, this.getTtsSpeed()));
    // System chunks can contain up to 60 characters. At 0.5x speed a punctuation-heavy
    // chunk can legitimately exceed the previous 18-second ceiling, which made the
    // lost-onComplete fallback advance while direct playback was still audible.
    return Math.max(450, Math.min(SystemTtsReader.MAX_ESTIMATED_CHUNK_DURATION_MS,
      (readableChars * 210 + punctuationCount * 120) / speed));
  }

  private getTtsPerson(): number {
    const value = AppStorage.get<number>('ttsPerson');
    const optionValue = this.optionPerson;
    return Math.max(0, optionValue === null ? (value === undefined ? 0 : Math.round(value)) : Math.round(optionValue));
  }

  private getTtsSpeed(): number {
    const value = AppStorage.get<number>('ttsSpeed');
    const optionValue = this.optionSpeed;
    return Math.max(0.5, Math.min(3, optionValue === null ? (value === undefined ? 1 : value) : optionValue));
  }

  private getTtsOnline(): number {
    const value = AppStorage.get<number>('ttsOnline');
    const optionValue = this.optionOnline;
    return (optionValue === null ? value : optionValue) === SystemTtsReader.LEGACY_ONLINE_MODE ?
      SystemTtsReader.LEGACY_ONLINE_MODE : SystemTtsReader.OFFLINE_MODE;
  }

  private getTtsStyle(): string {
    const value = AppStorage.get<string>('ttsStyle');
    return this.optionStyle === null ? (value || '') : this.optionStyle;
  }

  private getTtsLanguage(): string {
    const value = AppStorage.get<string>('ttsLanguage');
    const language = this.optionLanguage === null ? (value || '') : this.optionLanguage;
    return language || 'zh-CN';
  }

  private currentVoiceLabel(): string {
    const localVoice = LocalTtsSelection.current();
    if (localVoice) {
      return `离线音色 ${localVoice.name}`;
    }
    const customVoice = this.getCurrentCustomVoice();
    if (customVoice) {
      return `自定义音色 ${customVoice.name || customVoice.id}`;
    }
    const mode = this.getTtsOnline() === SystemTtsReader.LEGACY_ONLINE_MODE ? '在线' : '离线';
    const style = this.getTtsStyle();
    return `person=${this.getTtsPerson()} ${mode} language=${this.getTtsLanguage()}${style ? ` style=${style}` : ''}`;
  }

  private getCurrentCustomVoice(): HttpTTS | null {
    const selectedId = (AppStorage.get<string>('ttsCustomVoiceId') || '').trim();
    if (!selectedId) {
      return null;
    }
    const voices = SystemTtsReader.parseCustomVoices(AppStorage.get<string>('ttsCustomVoices') || '');
    return voices.find((voice: HttpTTS) => String(voice.id) === selectedId && voice.enabled !== false) || null;
  }

  static parseCustomVoices(raw: string): HttpTTS[] {
    return TtsCustomVoices.parse(raw);
  }

  static serializeCustomVoices(voices: HttpTTS[]): string {
    return JSON.stringify(voices);
  }

  private static alternateOnlineMode(online: number): number {
    return online === SystemTtsReader.LEGACY_ONLINE_MODE ?
      SystemTtsReader.OFFLINE_MODE : SystemTtsReader.LEGACY_ONLINE_MODE;
  }

  private formatError(error: Object | undefined): string {
    if (!error) return '';
    const anyError = error as Record<string, Object>;
    const code = anyError['code'] === undefined ? '' : `(${String(anyError['code'])})`;
    const message = anyError['message'] === undefined ? '' : String(anyError['message']);
    const text = `${code}${message}`.trim();
    return text || JSON.stringify(error);
  }

  private static createEngineExtraParams(style?: string, language: string = 'zh-CN'): Record<string, Object> {
    const extraParam: Record<string, Object> = {};
    if (style) {
      extraParam['style'] = style as Object;
    }
    extraParam['locate'] = SystemTtsReader.localeToLocate(language) as Object;
    extraParam['name'] = 'LegadoReaderTts' as Object;
    extraParam['isBackStage'] = true as Object;
    return extraParam;
  }

  private static createEngineExtraParamVariants(style: string, language: string): Array<Record<string, Object> | undefined> {
    const variants: Array<Record<string, Object> | undefined> = [];
    variants.push(SystemTtsReader.createEngineExtraParams(style, language));
    if (style) {
      variants.push(SystemTtsReader.createEngineExtraParams('', language));
    }
    const nameOnly: Record<string, Object> = {};
    nameOnly['name'] = 'LegadoReaderTts' as Object;
    nameOnly['isBackStage'] = true as Object;
    variants.push(nameOnly);
    variants.push(undefined);
    return variants;
  }

  private static localeToLocate(language: string): string {
    const value = (language || 'zh-CN').trim();
    if (value.length === 0) {
      return 'CN';
    }
    if (value.toLowerCase().startsWith('en')) {
      return 'US';
    }
    return 'CN';
  }

  private static languageVariants(language: string): string[] {
    const value = (language || 'zh-CN').trim() || 'zh-CN';
    const variants: string[] = [value];
    if (value.includes('-')) {
      variants.push(value.replace(/-/g, '_'));
    }
    if (value.includes('_')) {
      variants.push(value.replace(/_/g, '-'));
    }
    const lower = value.toLowerCase();
    if (lower.startsWith('en')) {
      variants.push('en-US');
      variants.push('en_US');
      variants.push('en');
    } else if (lower.startsWith('zh')) {
      variants.push('zh-CN');
      variants.push('zh_CN');
      variants.push('zh');
    }
    const result: string[] = [];
    for (const item of variants) {
      if (item && !result.includes(item)) {
        result.push(item);
      }
    }
    return result;
  }

  private static parseVoices(voices: Array<textToSpeech.VoiceInfo>, online: number): TtsVoiceOption[] {
    const options: TtsVoiceOption[] = [];
    for (const raw of voices) {
      const id = SystemTtsReader.parseVoiceId(raw);
      const style = raw.style || '';
      const language = SystemTtsReader.parseVoiceLanguage(raw);
      if (id < 0 || options.some((voice: TtsVoiceOption) => voice.id === id &&
        voice.online === online && voice.style === style && voice.language === language)) {
        continue;
      }
      const option = new TtsVoiceOption();
      option.id = id;
      option.name = SystemTtsReader.knownVoiceName(id, language) || SystemTtsReader.parseVoiceName(raw, id);
      option.online = online;
      option.status = raw.status || '';
      option.systemStatus = raw.status || '';
      option.style = style;
      option.language = language;
      option.downloadLanguage = raw.language || '';
      option.gender = raw.gender || SystemTtsReader.knownVoiceGender(id, language);
      option.downloadable = SystemTtsReader.isDownloadableStatus(raw.status || '') &&
        !SystemTtsReader.isInstalledStatus(raw.status || '');
      option.available = !option.downloadable;
      options.push(option);
    }
    options.sort((a: TtsVoiceOption, b: TtsVoiceOption) => a.online - b.online ||
      a.language.localeCompare(b.language) || a.id - b.id || a.name.localeCompare(b.name));
    return options;
  }

  private static dedupeVoices(voices: TtsVoiceOption[]): TtsVoiceOption[] {
    const options: TtsVoiceOption[] = [];
    for (const voice of voices) {
      const voiceKey = SystemTtsReader.voiceDedupeKey(voice);
      const existing = options.find((item: TtsVoiceOption) => SystemTtsReader.voiceDedupeKey(item) === voiceKey);
      if (existing) {
        SystemTtsReader.mergeVoiceMetadata(existing, voice);
      } else {
        options.push(voice);
      }
    }
    options.sort((a: TtsVoiceOption, b: TtsVoiceOption) => a.online - b.online || a.id - b.id ||
      a.language.localeCompare(b.language) || a.style.localeCompare(b.style) || a.name.localeCompare(b.name));
    return options;
  }

  private static voiceDedupeKey(voice: TtsVoiceOption): string {
    const language = SystemTtsReader.normalizeVoiceLanguage(voice.language || 'zh-CN', voice.id);
    const knownName = SystemTtsReader.knownVoiceName(voice.id, language);
    const style = knownName || voice.id === 0 ? '' : (voice.style || '');
    return `${voice.id}_${voice.online}_${language}_${style}`;
  }

  private static parseVoiceId(item: textToSpeech.VoiceInfo): number {
    if (typeof item.person === 'number') {
      return Math.round(item.person);
    }
    return -1;
  }

  private static parseVoiceName(item: textToSpeech.VoiceInfo, id: number): string {
    if (item.description && item.description.trim()) {
      return item.description.trim();
    }
    const tags: string[] = [];
    if (item.style && item.style.trim()) {
      tags.push(item.style.trim());
    }
    if (item.gender && item.gender.trim()) {
      tags.push(item.gender.trim());
    }
    return id === 0 ? '默认音色' : (tags.length > 0 ? `系统音色 ${id} · ${tags.join('/')}` : `系统音色 ${id}`);
  }

  private static parseVoiceLanguage(item: textToSpeech.VoiceInfo): string {
    if (item.language && item.language.trim()) {
      return SystemTtsReader.normalizeVoiceLanguage(item.language, item.person);
    }
    if (item.person === 8) {
      return 'en-US';
    }
    if (item.person === 13 || item.person === 21) {
      return 'zh-CN';
    }
    const text = `${item.description || ''} ${item.style || ''}`.toLowerCase();
    if (text.includes('english') || text.includes('en-us') || text.includes('us voice')) {
      return 'en-US';
    }
    return 'zh-CN';
  }

  private static normalizeVoiceLanguage(language: string, person: number): string {
    if (person === 8) {
      return 'en-US';
    }
    if (person === 13 || person === 21) {
      return 'zh-CN';
    }
    const value = (language || 'zh-CN').trim().replace(/_/g, '-');
    const lower = value.toLowerCase();
    if (lower === 'zh' || lower === 'zh-cn' || lower.startsWith('zh-hans')) {
      return 'zh-CN';
    }
    if (lower === 'en' || lower === 'en-us') {
      return 'en-US';
    }
    return value || 'zh-CN';
  }

  private static defaultVoices(): TtsVoiceOption[] {
      const option = new TtsVoiceOption();
      option.id = 0;
      option.name = '默认音色';
      option.online = SystemTtsReader.OFFLINE_MODE;
      option.status = 'default';
      option.language = 'zh-CN';
      option.available = true;
      return [option];
  }

  private static knownVoiceOptions(): TtsVoiceOption[] {
    const options: TtsVoiceOption[] = [];
    options.push(SystemTtsReader.createKnownVoiceOption(0, '默认音色', 'zh-CN'));
    options.push(SystemTtsReader.createKnownVoiceOption(13, '聆小珊', 'zh-CN'));
    options.push(SystemTtsReader.createKnownVoiceOption(21, '凌飞哲', 'zh-CN'));
    options.push(SystemTtsReader.createKnownVoiceOption(8, 'US Laura', 'en-US'));
    return options;
  }

  private static createKnownVoiceOption(id: number, name: string, language: string): TtsVoiceOption {
    const option = new TtsVoiceOption();
    option.id = id;
    option.name = name;
    option.online = SystemTtsReader.OFFLINE_MODE;
    option.status = 'known';
    option.language = language;
    option.gender = SystemTtsReader.knownVoiceGender(id, language);
    option.available = false;
    option.downloadable = id !== 0;
    return option;
  }

  private static mergeVoiceMetadata(target: TtsVoiceOption, source: TtsVoiceOption): void {
    if (!target.style && source.style) {
      target.style = source.style;
    }
    target.language = SystemTtsReader.normalizeVoiceLanguage(target.language || source.language || 'zh-CN', target.id);
    if (!target.downloadLanguage && source.downloadLanguage) {
      target.downloadLanguage = source.downloadLanguage;
    }
    if (!target.systemStatus && source.systemStatus) {
      target.systemStatus = source.systemStatus;
    }
    if ((!target.status || target.status === 'known') && source.status) {
      target.status = source.status;
    }
    if (!target.gender && source.gender) {
      target.gender = source.gender;
    }
    target.available = target.available || source.available;
    target.downloadable = target.available ? false : (target.downloadable || source.downloadable ||
      SystemTtsReader.isDownloadableStatus(source.systemStatus || source.status));
  }

  private static isDownloadableStatus(status: string): boolean {
    const value = (status || '').toLowerCase();
    return value === 'ga' || value.includes('download') || value.includes('not_installed');
  }

  private static isInstalledStatus(status: string): boolean {
    const value = (status || '').toLowerCase();
    return value.includes('installed') || value.includes('downloaded') || value === 'local';
  }

  private static knownVoiceName(id: number, language: string): string {
    const lower = (language || '').toLowerCase();
    if (id === 0) {
      return '默认音色';
    }
    if (id === 13 && lower.startsWith('zh')) {
      return '聆小珊';
    }
    if (id === 21 && lower.startsWith('zh')) {
      return '凌飞哲';
    }
    if (id === 8 && lower.startsWith('en')) {
      return 'US Laura';
    }
    return '';
  }

  private static knownVoiceGender(id: number, language: string): string {
    const lower = (language || '').toLowerCase();
    if (id === 21 && lower.startsWith('zh')) {
      return 'male';
    }
    if ((id === 13 && lower.startsWith('zh')) || (id === 8 && lower.startsWith('en'))) {
      return 'female';
    }
    return '';
  }

  private static async createEngineWithMode(person: number, online: number, style: string,
    language: string = 'zh-CN'): Promise<textToSpeech.TextToSpeechEngine> {
    let lastError: Object | undefined = undefined;
    for (const lang of SystemTtsReader.languageVariants(language)) {
      for (const extraParams of SystemTtsReader.createEngineExtraParamVariants(style, lang)) {
        try {
          const params: textToSpeech.CreateEngineParams = {
            language: lang || 'zh-CN',
            person: person,
            online: online
          };
          if (extraParams !== undefined) {
            params.extraParams = extraParams;
          }
          return await textToSpeech.createEngine(params);
        } catch (error) {
          lastError = error as Object;
        }
      }
    }
    throw new Error(SystemTtsReader.formatStaticError(lastError) || 'createEngine failed');
  }

  private static formatStaticError(error: Object | undefined): string {
    if (!error) return '';
    const anyError = error as Record<string, Object>;
    const code = anyError['code'] === undefined ? '' : `(${String(anyError['code'])})`;
    const message = anyError['message'] === undefined ? '' : String(anyError['message']);
    const text = `${code}${message}`.trim();
    return text || JSON.stringify(error);
  }

  /**
   * 系统音色的合成段：按自然段送，短段落可以并在一起，长段落在句末断开。不再为翻页切开句子，
   * 段内的逐句高亮和翻页由 buildSystemFocusCues 在 PCM 里放提示点完成。
   */
  private splitSystemText(text: string): TtsChunk[] {
    const chunks: TtsChunk[] = [];
    this.appendPackedSpeechChunks(chunks, text, 0, text.length, {
      rampPack: SystemTtsReader.SYSTEM_TTS_RAMP_PACK,
      rampMax: SystemTtsReader.SYSTEM_TTS_RAMP_MAX,
      pack: SystemTtsReader.SYSTEM_TTS_PACK_LENGTH,
      max: SystemTtsReader.SYSTEM_TTS_PACK_LENGTH,
      crossParagraph: true
    });
    return chunks;
  }

  /**
   * 先把 [from, to) 断成整句，再按 limits 合并成朗读段追加到 result。段的序号接着 result 已有的
   * 往下数，所以分几次追加（自定义音色按隐藏空白分区）时“开头几段短一些”仍只作用于真正的开头。
   */
  private appendPackedSpeechChunks(result: TtsChunk[], text: string, from: number, to: number,
    limits: SpeechPackLimits): void {
    const sentences = this.splitSpeechSentences(text, from, to);
    let pendingStart = -1;
    let pendingEnd = -1;
    let index = 0;
    while (index < sentences.length) {
      // 一个自然段：[index, paragraphLast]
      let paragraphLast = index;
      while (paragraphLast < sentences.length - 1 && !sentences[paragraphLast].paragraphEnd) {
        paragraphLast++;
      }
      const paragraphStart = sentences[index].start;
      const paragraphEnd = sentences[paragraphLast].end;
      if (pendingStart >= 0 && limits.crossParagraph &&
        paragraphEnd - pendingStart <= this.speechPackLimit(limits, result.length)) {
        pendingEnd = paragraphEnd;
        index = paragraphLast + 1;
        continue;
      }
      if (pendingStart >= 0) {
        this.appendAbsoluteTextChunk(result, text, pendingStart, pendingEnd);
        pendingStart = -1;
      }
      if (paragraphEnd - paragraphStart <= this.speechPackLimit(limits, result.length)) {
        pendingStart = paragraphStart;
        pendingEnd = paragraphEnd;
      } else {
        for (let cursor = index; cursor <= paragraphLast; cursor++) {
          const sentence = sentences[cursor];
          if (pendingStart >= 0 && sentence.end - pendingStart <= this.speechPackLimit(limits, result.length)) {
            pendingEnd = sentence.end;
            continue;
          }
          if (pendingStart >= 0) {
            this.appendAbsoluteTextChunk(result, text, pendingStart, pendingEnd);
            pendingStart = -1;
          }
          if (sentence.end - sentence.start > this.speechSentenceLimit(limits, result.length)) {
            this.appendBalancedSpeechPieces(result, text, sentence.start, sentence.end,
              this.speechSentenceLimit(limits, result.length));
          } else {
            pendingStart = sentence.start;
            pendingEnd = sentence.end;
          }
        }
      }
      if (!limits.crossParagraph && pendingStart >= 0) {
        this.appendAbsoluteTextChunk(result, text, pendingStart, pendingEnd);
        pendingStart = -1;
      }
      index = paragraphLast + 1;
    }
    if (pendingStart >= 0) {
      this.appendAbsoluteTextChunk(result, text, pendingStart, pendingEnd);
    }
  }

  private speechPackLimit(limits: SpeechPackLimits, chunkIndex: number): number {
    return chunkIndex < limits.rampPack.length ? limits.rampPack[chunkIndex] : limits.pack;
  }

  /** 整句不切开的上限；不低于合并上限，免得一句话比合并上限还短却被切。 */
  private speechSentenceLimit(limits: SpeechPackLimits, chunkIndex: number): number {
    const max = chunkIndex < limits.rampMax.length ? limits.rampMax[chunkIndex] : limits.max;
    return Math.max(max, this.speechPackLimit(limits, chunkIndex));
  }

  /**
   * 把 [from, to) 断成整句。句末是句号、问号、叹号、分号、换行；句末后面的引号括号跟着前一句；
   * 句中的省略号（“小神……明白”）、小数点和网址里的点不算句末。
   */
  private splitSpeechSentences(text: string, from: number, to: number): SpeechSentence[] {
    const result: SpeechSentence[] = [];
    let start = from;
    let index = from;
    while (index < to) {
      const value = text.charAt(index);
      if (value === '\n') {
        this.pushSpeechSentence(result, text, start, index, to);
        if (result.length > 0) {
          result[result.length - 1].paragraphEnd = true;
        }
        start = index + 1;
        index++;
        continue;
      }
      if (this.isSpeechSentenceEndAt(text, index)) {
        const end = this.extendTtsBreak(text, index + 1, to);
        this.pushSpeechSentence(result, text, start, end, to);
        start = end;
        index = Math.max(index + 1, end);
        continue;
      }
      index++;
    }
    this.pushSpeechSentence(result, text, start, to, to);
    if (result.length > 0) {
      result[result.length - 1].paragraphEnd = true;
    }
    return result;
  }

  private isSpeechSentenceEndAt(text: string, index: number): boolean {
    const value = text.charAt(index);
    if (!this.isStrongSentenceEnd(value) || this.isNumericDecimalPoint(text, index) ||
      this.isEllipsisInsideSentence(text, index)) {
      return false;
    }
    // “baidu.com”“v1.2”里的点后面紧跟字母数字，不是句号。
    return value !== '.' || !/[A-Za-z0-9]/.test(text.charAt(index + 1));
  }

  private pushSpeechSentence(result: SpeechSentence[], text: string, start: number, end: number,
    limit: number): void {
    let safeStart = start;
    let safeEnd = end;
    while (safeStart < safeEnd && this.isTrimChar(text.charAt(safeStart))) {
      safeStart++;
    }
    while (safeEnd > safeStart && this.isTrimChar(text.charAt(safeEnd - 1))) {
      safeEnd--;
    }
    if (safeEnd <= safeStart) {
      return;
    }
    let next = end;
    while (next < limit && text.charAt(next) !== '\n' && this.isTrimChar(text.charAt(next))) {
      next++;
    }
    result.push({ start: safeStart, end: safeEnd, paragraphEnd: next >= limit || text.charAt(next) === '\n' });
  }

  /**
   * 整句超过上限时在句中切开：先算要切成几块，再挑最接近等分位置的逗号、顿号、冒号或破折号
   * （冒号、破折号优先），每块至少 SPEECH_MIN_PIECE_LENGTH 字。以前取窗口里第一个或最后一个逗号，
   * 常切成一长一短。没有标点可切时才按字数硬切。
   */
  private appendBalancedSpeechPieces(result: TtsChunk[], text: string, start: number, end: number,
    maxLength: number): void {
    const minPiece = SystemTtsReader.SPEECH_MIN_PIECE_LENGTH;
    let pieceStart = start;
    while (end - pieceStart > maxLength) {
      const pieceCount = Math.ceil((end - pieceStart) / maxLength);
      const target = pieceStart + (end - pieceStart) / pieceCount;
      const upper = Math.min(end - minPiece, pieceStart + maxLength);
      let best = -1;
      let bestScore = Number.MAX_VALUE;
      for (let index = pieceStart + minPiece - 1; index < upper; index++) {
        const value = text.charAt(index);
        // 只在一串标点的最后一个后面切：“——”“……”不拆开。
        if (text.charAt(index + 1) === value || !this.isCloudBreakAt(text, index, false)) {
          continue;
        }
        const preferred = value === '：' || value === ':' || value === '—' || value === '–';
        const score = Math.abs(index + 1 - target) - (preferred ? 6 : 0);
        if (score < bestScore) {
          bestScore = score;
          best = index + 1;
        }
      }
      let cut = best > pieceStart ? this.extendTtsBreak(text, best, end) :
        this.safeHardCutIndex(text, Math.round(target), pieceStart);
      if (cut <= pieceStart || cut >= end) {
        cut = Math.min(end, pieceStart + maxLength);
      }
      this.appendAbsoluteTextChunk(result, text, pieceStart, cut);
      pieceStart = cut;
    }
    this.appendAbsoluteTextChunk(result, text, pieceStart, end);
  }

  /**
   * 逐句切分（每段 16～60 字，并在翻页处切开）。只在引擎拿不到 PCM、改由引擎直接出声时用：
   * 那时没法在段内放提示点，高亮、翻页和暂停续读都只能落在段的开头。
   */
  private splitSystemSentenceText(text: string, pageBreakOffsets: number[]): TtsChunk[] {
    const chunks: TtsChunk[] = [];
    const preferredLength = 42;
    const minimumLength = 16;
    const maximumLength = 60;
    let start = 0;
    while (start < text.length) {
      const limit = Math.min(text.length, start + maximumLength);
      const preferredEnd = Math.min(limit, start + preferredLength);
      let end = this.findLastCloudBreak(text, start + minimumLength, preferredEnd, true);
      if (end <= start && preferredEnd < limit) {
        end = this.findFirstCloudBreak(text, preferredEnd, limit, true);
      }
      if (end <= start) {
        end = this.findLastCloudBreak(text, start + minimumLength, preferredEnd, false);
      }
      if (end <= start && preferredEnd < limit) {
        end = this.findFirstCloudBreak(text, preferredEnd, limit, false);
      }
      if (end <= start) {
        end = this.safeHardCutIndex(text, limit, start);
      }
      end = this.extendTtsBreak(text, end, text.length);
      this.appendAbsoluteTextChunk(chunks, text, start, end);
      start = end;
    }
    return this.splitSystemChunksAtPageBreaks(chunks, text, pageBreakOffsets);
  }

  private splitSystemChunksAtPageBreaks(chunks: TtsChunk[], text: string,
    pageBreakOffsets: number[]): TtsChunk[] {
    if (pageBreakOffsets.length === 0) {
      return chunks;
    }
    const minPart = SystemTtsReader.SYSTEM_PAGE_BREAK_MIN_PART;
    const result: TtsChunk[] = [];
    for (const chunk of chunks) {
      let partStart = chunk.start;
      for (const rawBreakOffset of pageBreakOffsets) {
        if (rawBreakOffset <= partStart) {
          continue;
        }
        if (rawBreakOffset >= chunk.end) {
          break;
        }
        // A page boundary comes from layout, not from language, so it routinely lands in the
        // middle of a sentence and used to add an audible pause on every page turn. Snap it
        // to the nearest sentence boundary; a boundary with no punctuation nearby keeps the
        // original offset, so behaviour is unchanged when snapping is not possible.
        const breakOffset = this.extendTtsBreak(text,
          this.snapPageBreakOffset(text, rawBreakOffset, partStart, chunk.end), chunk.end);
        if (breakOffset - partStart < minPart || chunk.end - breakOffset < minPart) {
          continue;
        }
        this.appendAbsoluteTextChunk(result, text, partStart, breakOffset);
        partStart = breakOffset;
      }
      this.appendAbsoluteTextChunk(result, text, partStart, chunk.end);
    }
    return result;
  }

  private appendAbsoluteTextChunk(result: TtsChunk[], text: string, start: number, end: number): void {
    let chunkStart = Math.max(0, Math.min(start, text.length));
    let chunkEnd = Math.max(chunkStart, Math.min(end, text.length));
    while (chunkStart < chunkEnd && this.isTrimChar(text.charAt(chunkStart))) {
      chunkStart++;
    }
    while (chunkEnd > chunkStart && this.isTrimChar(text.charAt(chunkEnd - 1))) {
      chunkEnd--;
    }
    if (chunkEnd <= chunkStart) {
      return;
    }
    result.push({
      text: text.substring(chunkStart, chunkEnd),
      start: chunkStart,
      end: chunkEnd
    });
  }

  private splitText(text: string, maxLength: number): TtsChunk[] {
    const chunks: TtsChunk[] = [];
    let start = 0;
    while (start < text.length) {
      let end = Math.min(text.length, start + maxLength);
      const sentence = this.findSentenceBreak(text, start, end, maxLength);
      if (sentence > start) {
        end = sentence;
      }
      end = this.extendTtsBreak(text, end, text.length);
      let chunkStart = start;
      let chunkEnd = end;
      while (chunkStart < chunkEnd && this.isTrimChar(text.charAt(chunkStart))) {
        chunkStart++;
      }
      while (chunkEnd > chunkStart && this.isTrimChar(text.charAt(chunkEnd - 1))) {
        chunkEnd--;
      }
      const chunk = text.substring(chunkStart, chunkEnd);
      if (chunk) {
        chunks.push({
          text: chunk,
          start: chunkStart,
          end: chunkEnd
        });
      }
      start = end;
    }
    return chunks;
  }

  private splitCustomText(text: string, maxLength: number): TtsChunk[] {
    const chunks: TtsChunk[] = [];
    let rangeStart = 0;
    let cursor = 0;
    while (cursor < text.length) {
      if (text.charAt(cursor) !== ' ' && text.charAt(cursor) !== '\t') {
        cursor++;
        continue;
      }
      const gapStart = cursor;
      while (cursor < text.length && (text.charAt(cursor) === ' ' || text.charAt(cursor) === '\t')) {
        cursor++;
      }
      if (cursor - gapStart >= SystemTtsReader.CUSTOM_TTS_HIDDEN_GAP_LENGTH) {
        this.appendCustomTextRange(chunks, text, rangeStart, gapStart, maxLength);
        rangeStart = cursor;
      }
    }
    this.appendCustomTextRange(chunks, text, rangeStart, text.length, maxLength);
    return chunks;
  }

  /**
   * 自定义/离线音色：同一自然段里的短句合并到 maxLength，换段一定断开；第一段短一些好早出声。
   * 以前为了凑最小长度，会把“他愣住了。”拼进下一句，再从逗号处断开。
   */
  private appendCustomTextRange(result: TtsChunk[], text: string, rangeStart: number,
    rangeEnd: number, maxLength: number): void {
    const start = Math.max(0, Math.min(rangeStart, text.length));
    const end = Math.max(start, Math.min(rangeEnd, text.length));
    const first = Math.min(maxLength, SystemTtsReader.CUSTOM_TTS_FIRST_CHUNK_LENGTH);
    this.appendPackedSpeechChunks(result, text, start, end, {
      rampPack: [first],
      rampMax: [first],
      pack: maxLength,
      max: maxLength,
      crossParagraph: false
    });
  }

  private splitCloudText(text: string, tier?: string): TtsChunk[] {
    const chunks: TtsChunk[] = [];
    const premium = (tier === undefined ? this.optionCloudVoiceTier : tier) === 'PREMIUM';
    let start = 0;
    while (start < text.length) {
      const firstChunk = chunks.length === 0;
      const firstChunkLength = premium ?
        SystemTtsReader.CLOUD_TTS_PREMIUM_FIRST_CHUNK_LENGTH :
        SystemTtsReader.CLOUD_TTS_STANDARD_FIRST_CHUNK_LENGTH;
      const firstChunkExtend = premium ?
        SystemTtsReader.CLOUD_TTS_PREMIUM_FIRST_CHUNK_MAX_EXTEND :
        SystemTtsReader.CLOUD_TTS_FIRST_CHUNK_MAX_EXTEND;
      const preferredLength = firstChunk ? firstChunkLength : 200;
      const minimumStrongLength = firstChunk ? Math.ceil(firstChunkLength * 0.8) : 80;
      const minimumWeakLength = firstChunk ? Math.ceil(firstChunkLength * 0.8) : 140;
      // The first chunk used to cap `maximumLength` at `preferredLength`, which made the
      // "look forward for a strong break" step unreachable (its guard required
      // `preferredEnd < limit`). The first chunk therefore always fell through to a comma and
      // the cloud voice closed a half sentence with falling pitch. Allow the window to extend
      // past the preferred length before downgrading to weak punctuation.
      const maximumLength = firstChunk ? firstChunkLength + firstChunkExtend : 450;
      const limit = Math.min(text.length, start + maximumLength);
      const preferredEnd = Math.min(limit, start + preferredLength);
      let breakPath = 'strong-last';
      let end = this.findLastCloudBreak(text, start + minimumStrongLength, preferredEnd, true);
      if (end <= start) {
        breakPath = 'strong-first';
        end = this.findFirstCloudBreak(text, preferredEnd, limit, true);
      }
      if (end <= start) {
        breakPath = 'weak';
        end = this.findLastCloudBreak(text, start + minimumWeakLength, limit, false);
      }
      if (end <= start) {
        breakPath = 'hard';
        end = this.safeHardCutIndex(text, limit, start);
      }
      end = this.extendTtsBreak(text, end, text.length);
      if (breakPath === 'weak' || breakPath === 'hard') {
        // Only the two degraded paths are worth surfacing: a comma-ended chunk and a hard cut
        // are exactly the cases that sound unnatural, and logging every chunk drowns hilog.
        console.info(`[TTS] cloud chunk break: path=${breakPath}, first=${firstChunk},` +
          ` tier=${premium ? 'PREMIUM' : 'STANDARD'}, start=${start}, end=${end}`);
      }
      let chunkStart = start;
      let chunkEnd = end;
      while (chunkStart < chunkEnd && this.isTrimChar(text.charAt(chunkStart))) {
        chunkStart++;
      }
      while (chunkEnd > chunkStart && this.isTrimChar(text.charAt(chunkEnd - 1))) {
        chunkEnd--;
      }
      const chunk = text.substring(chunkStart, chunkEnd);
      if (chunk) {
        chunks.push({
          text: chunk,
          start: chunkStart,
          end: chunkEnd
        });
      }
      start = end;
    }
    return chunks;
  }

  private findLastCloudBreak(text: string, from: number, to: number, strong: boolean): number {
    for (let index = Math.min(text.length, to) - 1; index >= from; index--) {
      if (this.isCloudBreakAt(text, index, strong)) {
        return index + 1;
      }
    }
    return -1;
  }

  private findFirstCloudBreak(text: string, from: number, to: number, strong: boolean): number {
    for (let index = Math.max(0, from); index < Math.min(text.length, to); index++) {
      if (this.isCloudBreakAt(text, index, strong)) {
        return index + 1;
      }
    }
    return -1;
  }

  /**
   * An ellipsis followed directly by more words ("“小神……明白。”") is a hesitation inside one
   * sentence, not its end. Breaking there sent "“小神……" and "明白。”" as two utterances: the
   * first closed with falling pitch, the second started cold, which listeners hear as a stutter
   * or a swallowed word. Such an ellipsis only counts as a weak break.
   */
  private isCloudBreakAt(text: string, index: number, strong: boolean): boolean {
    const value = text.charAt(index);
    if (this.isNumericDecimalPoint(text, index)) return false;
    if (this.isEllipsisInsideSentence(text, index)) return !strong;
    return this.isCloudBreak(value, strong);
  }

  private isEllipsisInsideSentence(text: string, index: number): boolean {
    const value = text.charAt(index);
    if (value !== '…' && value !== '.') return false;
    let runStart = index;
    while (runStart > 0 && (text.charAt(runStart - 1) === '…' || text.charAt(runStart - 1) === '.')) runStart--;
    let runEnd = index + 1;
    while (runEnd < text.length && (text.charAt(runEnd) === '…' || text.charAt(runEnd) === '.')) runEnd++;
    // A single "." is an ordinary full stop; only "…" or ".." and longer runs are ellipses.
    if (value === '.' && runEnd - runStart < 2) return false;
    if (runEnd >= text.length) return false;
    const next = text.charAt(runEnd);
    return !this.isTrimChar(next) && !this.isClosingPunctuationAt(text, runEnd) && !this.isSentenceEnd(next) &&
      next !== '—' && next !== '–';
  }

  private isCloudBreak(value: string, strong: boolean): boolean {
    if (strong) {
      return value === '。' || value === '！' || value === '？' ||
        value === '；' || value === ';' || value === '!' || value === '?' ||
        value === '.' || value === '…' || value === '\n';
    }
    return value === '，' || value === ',' || value === '、' ||
      value === '：' || value === ':' || value === '—' || value === '–';
  }

  /** Keep a punctuation run and its closing quotes/brackets on the preceding range.
   * Length targets are soft; limit is the actual source range (never a page/chunk target).
   * Do not cross whitespace, consume an opening Chinese quote, or split a decimal.
   */
  private extendTtsBreak(text: string, end: number, limit: number): number {
    let result = end;
    if (result <= 0 || this.isTrimChar(text.charAt(result - 1))) {
      return result;
    }
    while (result < Math.min(text.length, limit)) {
      const value = text.charAt(result);
      if ((!this.isClosingPunctuationAt(text, result) && !this.isSentenceEnd(value)) ||
        this.isNumericDecimalPoint(text, result)) {
        break;
      }
      result++;
    }
    return result;
  }

  private isClosingPunctuationAt(text: string, index: number): boolean {
    const value = text.charAt(index);
    if (!this.isClosingPunctuation(value)) return false;
    if (value !== '"' && value !== '\'') return true;
    // Straight quotes can also open the next sentence. Count matching, unescaped
    // quotes, ignoring apostrophes inside English words (don't / reader's).
    let quoteCount = 0;
    let escaped = false;
    for (let cursor = 0; cursor <= index; cursor++) {
      const current = text.charAt(cursor);
      if (escaped) {
        escaped = false;
        if (cursor === index) return false;
        continue;
      }
      if (current === '\\') {
        escaped = true;
        continue;
      }
      if (current !== value) continue;
      if (value === '\'' && /[A-Za-z0-9]/.test(text.charAt(cursor - 1)) &&
        /[A-Za-z0-9]/.test(text.charAt(cursor + 1))) {
        if (cursor === index) return false;
        continue;
      }
      quoteCount++;
    }
    return quoteCount % 2 === 0;
  }

  private isClosingPunctuation(value: string): boolean {
    return value === '”' || value === '’' || value === '"' || value === '\'' ||
      value === '）' || value === ')' || value === '】' || value === ']' ||
      value === '》' || value === '〉' || value === '」' || value === '』';
  }

  /**
   * Find the end of the sentence starting at `start`, never looking past `limit`.
   *
   * Weak punctuation (，、：) used to end a chunk immediately, so in a long Chinese sentence the
   * first comma after the minimum length produced a chunk break and the clause was then
   * synthesized (and intoned) as a complete sentence. Now the whole window is scanned for a
   * strong sentence end first and weak punctuation is only used when the window has none.
   */
  private findSentenceBreak(text: string, start: number, limit: number, maxLength: number): number {
    const minBreak = start + Math.min(18, Math.floor(maxLength * 0.35));
    let weakCandidate = -1;
    for (let i = start; i < limit; i++) {
      if (i < minBreak) {
        continue;
      }
      const value = text.charAt(i);
      if (value === '\n') {
        return i + 1;
      }
      if (this.isNumericDecimalPoint(text, i)) {
        continue;
      }
      if (this.isEllipsisInsideSentence(text, i)) {
        if (weakCandidate < 0) weakCandidate = i + 1;
        continue;
      }
      if (this.isStrongSentenceEnd(value)) {
        return i + 1;
      }
      if (weakCandidate < 0 && this.isWeakSentenceEnd(value)) {
        weakCandidate = i + 1;
      }
    }
    if (weakCandidate > 0) {
      return weakCandidate;
    }
    return limit < text.length ? this.safeHardCutIndex(text, limit, start) : text.length;
  }

  private isStrongSentenceEnd(value: string): boolean {
    return value === '。' || value === '！' || value === '？' || value === '；' ||
      value === '!' || value === '?' || value === '.' || value === '…';
  }

  private isWeakSentenceEnd(value: string): boolean {
    return value === '，' || value === ',' || value === '、' || value === '：' || value === ':';
  }

  private isSentenceEnd(value: string): boolean {
    return this.isStrongSentenceEnd(value) || this.isWeakSentenceEnd(value) ||
      value === ';';
  }

  private isNumericDecimalPoint(text: string, index: number): boolean {
    if (index <= 0 || index >= text.length - 1 || text.charAt(index) !== '.') return false;
    const previous = text.charCodeAt(index - 1);
    const next = text.charCodeAt(index + 1);
    return previous >= 48 && previous <= 57 && next >= 48 && next <= 57;
  }

  private isTrimChar(value: string): boolean {
    return value === ' ' || value === '\t' || value === '\n' || value === '\r' || value === '\u3000';
  }

  private isHighSurrogate(code: number): boolean {
    return code >= 0xd800 && code <= 0xdbff;
  }

  /**
   * Last-resort cut position used when no punctuation break exists inside the window.
   * A raw `start + maximumLength` cut can split a surrogate pair (emoji), split a value from
   * its unit ("3.5 米" / "80分" / "12%"), split an ASCII word, or leave a leading quote at the
   * head of the next chunk. Move the cut backwards until none of those apply.
   *
   * `floor` is where the current chunk starts. A window with no place to cut at all (60+
   * letters/digits in a row: a hash, a serial number, a line of "hahaha") would walk the cut
   * back to or past the chunk start, and the caller's `start = end` then never advances —
   * the split loop spins forever on the main thread. In that case cut at the raw position.
   */
  private safeHardCutIndex(text: string, index: number, floor: number = 0): number {
    const raw = Math.max(1, Math.min(text.length, Math.round(index)));
    const cut = this.backOffHardCut(text, raw);
    if (cut > floor) {
      return cut;
    }
    return raw - 1 > floor && this.isHighSurrogate(text.charCodeAt(raw - 1)) ? raw - 1 : raw;
  }

  private backOffHardCut(text: string, raw: number): number {
    let cut = raw;
    if (cut >= text.length) {
      return text.length;
    }
    while (cut > 1 && this.isHighSurrogate(text.charCodeAt(cut - 1))) {
      cut--;
    }
    while (cut > 1 && SystemTtsReader.SPEECH_LEADING_CHARS.includes(text.charAt(cut))) {
      cut--;
    }
    while (cut > 1 && SystemTtsReader.SPEECH_TRAILING_CHARS.includes(text.charAt(cut - 1))) {
      cut--;
    }
    while (cut > 1 && /[0-9]/.test(text.charAt(cut - 1)) &&
      (SystemTtsReader.SPEECH_UNIT_CHARS.includes(text.charAt(cut)) || text.charAt(cut) === '.')) {
      cut--;
    }
    while (cut > 1 && /[A-Za-z0-9]/.test(text.charAt(cut - 1)) && /[A-Za-z0-9]/.test(text.charAt(cut))) {
      cut--;
    }
    return Math.max(1, cut);
  }

  /**
   * Move a page boundary onto the nearest sentence boundary so turning a page no longer
   * inserts a pause in the middle of a sentence. Strong punctuation wins over weak
   * punctuation, and for equal distance the later position is preferred (fewer cross-page
   * chunks). When no boundary is in range the original offset is returned unchanged.
   */
  private snapPageBreakOffset(text: string, breakOffset: number,
    lowerBound: number, upperBound: number): number {
    const radius = SystemTtsReader.SYSTEM_PAGE_BREAK_SNAP_RADIUS;
    const minPart = SystemTtsReader.SYSTEM_PAGE_BREAK_MIN_PART;
    const from = Math.max(lowerBound + minPart, breakOffset - radius);
    const to = Math.min(upperBound - minPart, breakOffset + radius);
    if (from > to) {
      return breakOffset;
    }
    const strongModes: boolean[] = [true, false];
    for (const strong of strongModes) {
      for (let distance = 0; distance <= radius; distance++) {
        const after = breakOffset + distance;
        if (after >= from && after <= to && this.isCloudBreak(text.charAt(after - 1), strong)) {
          return after;
        }
        const before = breakOffset - distance;
        if (before >= from && before <= to && this.isCloudBreak(text.charAt(before - 1), strong)) {
          return before;
        }
      }
    }
    return breakOffset;
  }

  private createRequestId(): string {
    const seed = `${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
    return `tts_${seed}`;
  }
}
