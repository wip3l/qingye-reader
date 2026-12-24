import fs from '@ohos.file.fs';
import { MimoAnalysis, MimoAssignment, MimoRole, MimoUnit, MimoPolicy, MIMO_VOICES } from '../../core/mimo/MimoPolicy';
import { AnalysisTruncatedError, MimoAnalysisTarget, MimoCancel, MimoClient } from './MimoClient';
import { TtsAudioDecodeTask } from '../../core/concurrency/TtsAudioDecodeTask';
import { MimoBookCast, MimoStore } from './MimoStore';
import { MimoVoiceLibrary, MimoVoicePolicy, MIMO_AGES, MIMO_GENDERS } from '../../core/mimo/MimoVoicePolicy';
import { AudioRatioCue, TtsPcmAudioPlayer } from '../TtsPcmAudioPlayer';
import { CastVoicePolicy, CastVoiceRef } from '../../core/mimo/CastVoicePolicy';
import { CastVoiceStore } from './CastVoiceStore';
import { HttpTtsAudio, HttpTtsReader } from '../HttpTtsReader';
import { LocalTtsEngine } from '../localtts/LocalTtsEngine';
import { PcmTimeStretch } from '../PcmTimeStretch';
import { HdsFeedback } from '../HdsFeedback';
import { ReaderDialogueMatcher, ReaderDialogueOptions } from '../../core/reader/ReaderDialogueMatcher';

export interface MimoReadingOptions {
  book: string;
  /** Book title recorded in the cast so the cast list can show it. */
  bookName?: string;
  chapter: string;
  sourceOffset: number;
  speed: number;
  onFocus: (unit: MimoUnit, index: number) => void;
  onAudio: () => void;
  /** 这一段跨页时下一页那部分的提示点（按这段音频的比例），收完这段音频才知道长度，届时补进时间线。 */
  pageCues?: (unit: MimoUnit, index: number) => AudioRatioCue[];
  /** 多角色朗读：人物识别照旧，但每个人物用离线音色或自定义音色发声（见 CastVoiceStore），不走 MiMo 合成。 */
  cast?: boolean;
  /** 朗读设置里的倍速，给离线音色和自定义音色用。 */
  voiceSpeed?: number;
  /** 把原文片段整理成适合送去合成的文本（去注释编号、装饰符号等）；返回空串表示这段不用读。 */
  speakText?: (text: string) => string;
  /** 本章最后一段已经送去合成（每次朗读最多一次）：调用方这时可以用 prepare 提前准备下一章。 */
  onTailQueued?: () => void;
  /**
   * 连续朗读（读完接着读下一章）：本章最后一段写进输出就结束，不等它放完；下一章的语音接着写在后面，
   * 输出流留着不关。见 SystemTtsReader.finishWhenQueued。
   */
  keepOutputOnFinish?: boolean;
}

/**
 * 为下一章提前做的准备：开头一批的人物识别（结果按句落盘）和开头几段的语音。MiMo 音色的语音写进磁盘缓存，
 * 多角色朗读的离线/自定义音色留在内存里。下一章 read 的文本和章节对得上时整份接过去，对不上就作废。
 */
class MimoLookahead {
  book: string = '';
  chapter: string = '';
  sourceOffset: number = 0;
  text: string = '';
  cast: boolean = false;
  generation: number = 0;
  /** 下一章已经开读并接过了这份准备：已经发出的请求照常完成，不再发新的（之后由 read 自己合成）。 */
  adopted: boolean = false;
  /** 开头一批的人物识别；接过去后第一批等它完成再读落盘的结果，不重复请求。 */
  analysis: Promise<void> = Promise.resolve();
  /** 多角色朗读：键同 castPending。 */
  castAudio: Map<string, Promise<ArrayBuffer>> = new Map<string, Promise<ArrayBuffer>>();
  /** MiMo 音色：缓存文件路径 → 还在写的合成。 */
  diskTasks: Map<string, Promise<void>> = new Map<string, Promise<void>>();
  /** 与 diskTasks 同键：单独取消其中一个。 */
  diskCancels: Map<string, MimoCancel> = new Map<string, MimoCancel>();
}

/** 正在读的这章还有几段提前合成没完成。每次 read 一份，上一次朗读晚结束的请求只减它自己那份。 */
class MimoBacklog {
  count: number = 0;
}

/** 一个自定义音色的请求名额：limit 个同时在途，其余排队。 */
class CastHttpSlots {
  limit: number;
  active: number = 0;
  waiters: (() => void)[] = [];
  constructor(limit: number) { this.limit = limit; }
}

/** 这个自定义音色返回的是压缩音频（MP3），没法和其他音色拼进同一路 PCM。 */
class CastUnsupportedVoiceError extends Error {}

class MimoCacheFile {
  path: string;
  size: number;
  mtime: number;
  constructor(path: string, size: number, mtime: number) { this.path = path; this.size = size; this.mtime = mtime; }
}

/** One synthesis request: a unit, or short neighbours with the same role, voice and style merged together. */
class MimoSegment {
  first: number = 0;
  last: number = 0;
  unit: MimoUnit = new MimoUnit();
  /** Correction keys of every merged unit; a correction applies to all of them. */
  keys: string[] = [];
  role: MimoRole = new MimoRole();
  voice: string = '';
  presetName: string = '';
  style: string = '';
  /** 送去 MiMo 合成的文本：原文经 speakText 整理过（去段首缩进、换行、注释编号、装饰符号），空串表示不用读。 */
  speech: string = '';
  /** 本段要求的朗读倍速（写在风格提示里），用来估合成音频的正常时长。 */
  speed: number = 1;
  cachePath: string = '';
  /** 多角色朗读时这段用的离线/自定义音色。 */
  ref: CastVoiceRef = new CastVoiceRef();
}

export class MimoReadingSession {
  private static lastFallbackNoticeAt: number = 0;
  /** 按分析接口（地址|模型）记：连续几批思考到上限，以及暂停请求到什么时候。进程内有效，换模型就是另一个键。 */
  private static thinkingStrikes: Map<string, number> = new Map<string, number>();
  private static thinkingSkipUntil: Map<string, number> = new Map<string, number>();
  /**
   * 等这一段合成时最多垫多久静音：盖得住被限流后的冷却与请求间隔（持续被拒满 RATE_LIMIT_PATIENCE 才报错）
   * 加上一整段非流式合成（220 字十几秒，超时 120 秒后再试一次）。
   */
  private static readonly SYNTH_WAIT_FILL_MS: number = 180000;
  private static readonly SYNTH_WAIT_ARM_MS: number = 300;
  /** 等提前合成时多久看一次该不该另发。 */
  private static readonly PREFETCH_CHECK_MS: number = 250;

  /** 识别没完成、先按旁白读时轻提示一下，不打断朗读；十分钟内只提示一次，force 的提示（暂停请求）总会出。 */
  private static noticeFallback(message: string = '这一段没认出说话人，先用旁白读', force: boolean = false): void {
    const now = Date.now();
    if (!force && now - MimoReadingSession.lastFallbackNoticeAt < 10 * 60 * 1000) return;
    MimoReadingSession.lastFallbackNoticeAt = now;
    HdsFeedback.showToast(message);
  }

  /**
   * 切句，再按阅读页“智能对话”的引号配对标出对白：前引号之后几段没有引号、最后一段才收引号的跨段对白，
   * 中间几段也算对白，并且整段由同一个人读（见 MimoPolicy.markDialogue / unifyUtterances）。
   */
  private static units(text: string, castOn: boolean): MimoUnit[] {
    const units = castOn ? MimoPolicy.shortenHead(MimoPolicy.split(text)) : MimoPolicy.split(text);
    const options = new ReaderDialogueOptions();
    options.crossParagraph = true;
    options.crossToClose = true;
    options.fixQuotes = true;
    options.skipShort = false;
    MimoPolicy.markDialogue(text, units, ReaderDialogueMatcher.ranges(text, options));
    return units;
  }

  /** 整批按旁白读；把握记 0，存的人物档案不受影响。 */
  private static narratorAnalysis(batch: MimoUnit[]): MimoAnalysis {
    const analysis = new MimoAnalysis();
    MimoPolicy.completeAssignments(analysis, batch);
    analysis.assignments.forEach((item: MimoAssignment): void => { item.confidence = 0; });
    return analysis;
  }

  private client: MimoClient = new MimoClient();
  private player: TtsPcmAudioPlayer = new TtsPcmAudioPlayer();
  private generation: number = 0;
  private paused: boolean = false;
  private resumeWaiters: (() => void)[] = [];
  private active: boolean = false;
  private static readonly TRIM_EVERY_WRITES: number = 16;
  private static trimCountdowns: Map<string, number> = new Map<string, number>();
  private static trimming: Set<string> = new Set<string>();
  private static readonly CAST_SAMPLE_RATE: number = 24000;
  private http: HttpTtsReader | null = null;
  private castPending: Map<string, Promise<ArrayBuffer>> = new Map<string, Promise<ArrayBuffer>>();
  private castActive: boolean = false;
  /** 离线引擎一次只加载一个模型，换模型会作废还在排队的请求，所以离线合成一条一条来。 */
  private localTail: Promise<void> = Promise.resolve();
  /**
   * 每个自定义音色同时在途的请求数，按音色的“并发率”配置来（见 CastVoicePolicy.httpConcurrency），和常规朗读一致。
   * 超出的请求按提交顺序排队：最先要播的那段总是先发，提前合成的排在后面。
   */
  private httpSlots: Map<string, CastHttpSlots> = new Map<string, CastHttpSlots>();
  /** 自定义音色提前合成到“后面大约还有这么多秒的内容已经在路上”为止。 */
  private static readonly CAST_HTTP_AHEAD_SECONDS: number = 45;
  /** 每个音色说话部分的平均响度（进程内累计），用来把不同音色拉到差不多一样响。 */
  private static levels: Map<string, number> = new Map<string, number>();
  /** 离线音色最多提前合成这么多段：够把同一个模型的片段排到一起，又不会占太多内存。 */
  private static readonly CAST_LOCAL_AHEAD: number = 8;

  /** 下一章提前准备用的请求单独一个客户端：本章停止时（client.stop）不连带取消它。 */
  private aheadClient: MimoClient = new MimoClient();
  private backlog: MimoBacklog = new MimoBacklog();
  private ahead: MimoLookahead | null = null;
  /** 提前准备用负数代次，和朗读代次分开；接过去以后它的请求仍然有效，直到下一次真正停止。 */
  private aheadSerial: number = 0;
  private adoptedGeneration: number = 0;
  /** 提前合成多角色语音：离线音色最多几段，自定义音色凑够约这么多秒。MiMo 音色合成两段。 */
  private static readonly AHEAD_CAST_LOCAL: number = 3;
  private static readonly AHEAD_CAST_HTTP_SECONDS: number = 15;
  private static readonly AHEAD_MIMO_SEGMENTS: number = 2;

  /**
   * 上一次 read 按连续朗读结束：本章结尾还在输出里放（见 keepOutputOnFinish），下一章的语音直接接在后面，
   * 换章时不关输出流。
   */
  private queuedTail: boolean = false;

  stop(): void { this.halt(false); }

  /**
   * MiMo 音色一律按 1 倍合成，倍速交给输出流（AudioRenderer.setSpeed，系统时间伸缩、不变调）：
   * 改倍速就地生效、不用停下重新合成，缓存也和倍速无关。写进风格指令的倍速只是“大约”，流式时干脆不生效。
   * 渲染器不支持变速时退回写进风格指令（非流式下模型会照做，但改倍速要重新合成）。
   */
  private static promptSpeed(speed: number): number {
    return TtsPcmAudioPlayer.speedSupported() ? 1 : speed;
  }

  /**
   * 多角色朗读的离线、自定义音色也按 1 倍合成，由输出流变速：改倍速不用作废已经提前合成好的音频。
   * 渲染器不支持变速时退回各音色按倍速合成（离线引擎调语速、接口带倍速参数或本地时间伸缩）。
   */
  private static castSynthSpeed(voiceSpeed: number | undefined): number {
    return TtsPcmAudioPlayer.speedSupported() ? 1 : Math.max(0.5, Math.min(3, voiceSpeed || 1));
  }

  /** 朗读中改倍速：输出流能变速时就地生效返回 true；渲染器不支持时返回 false，由调用方重读。 */
  applyLiveSpeed(speed: number): boolean {
    if (!this.active || !TtsPcmAudioPlayer.speedSupported()) return false;
    this.player.setSpeed(speed);
    return TtsPcmAudioPlayer.speedSupported();
  }

  /** 本章结尾还在输出里放、下一章还没开始。 */
  hasQueuedTail(): boolean {
    return this.queuedTail && !this.active;
  }

  /** 不再接着读时（书读完、下一章打不开）先把排着的结尾放完。 */
  async drainQueuedTail(): Promise<void> {
    if (!this.hasQueuedTail()) return;
    await this.player.drain();
  }

  /** 下一章正文还在重试：排着的结尾后面继续垫静音，最多再垫 maxMs。 */
  extendQueuedTail(maxMs: number): void {
    if (this.hasQueuedTail()) this.player.startGapFill(maxMs);
  }

  /** 换章交接等太久（下一章一直没开始）：关掉留着的输出流。 */
  releaseIdleOutput(): void {
    if (this.active) return;
    this.queuedTail = false;
    this.player.stop();
  }

  /**
   * keepAhead：下一章正好接着读，留下提前准备的请求、离线队列和自定义音色名额，只停本章。
   * keepOutput：上一章结尾还在输出里放，下一章接着写在后面，不关输出流。
   */
  private halt(keepAhead: boolean, keepOutput: boolean = false): void {
    if (this.active) {
      AppStorage.setOrCreate('mimoReadingActive', false);
      AppStorage.setOrCreate('mimoReadingStatus', '');
    }
    this.generation++;
    this.active = false;
    this.paused = false;
    this.queuedTail = false;
    this.client.stop();
    if (!keepOutput) this.player.stop();
    if (!keepAhead) {
      this.http?.stop();
      if (this.castActive) { this.castActive = false; LocalTtsEngine.cancelAll(); }
      this.httpSlots.forEach((slots: CastHttpSlots): void => {
        slots.waiters.splice(0).forEach((wake: () => void): void => wake());
      });
      this.httpSlots.clear();
      this.aheadClient.stop();
      this.ahead = null;
      this.adoptedGeneration = 0;
    }
    this.castPending.clear();
    this.resumeWaiters.splice(0).forEach((resolve: () => void): void => resolve());
  }

  /** 这个代次的请求还该不该继续：正在读的那次，或者下一章的提前准备（含已经接过去的那份）。 */
  private live(generation: number): boolean {
    return generation === this.generation ||
      (generation < 0 && ((this.ahead !== null && generation === this.ahead.generation) ||
        generation === this.adoptedGeneration));
  }
  private async readyFor(generation: number): Promise<void> {
    if (generation >= 0) { await this.ready(generation); return; }
    if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
  }
  release(): void { this.stop(); this.player.release(); this.http?.release(); this.http = null; }

  /**
   * 一段要分几次合成。离线音色合成很快，整段送；自定义音色要等整个请求返回才出声，不少接口又只比实时快一点，
   * 长句拆成几小段，前一小段在放的时候后一小段接着合成，不会一整句卡住。
   */
  private castPieces(ref: CastVoiceRef, text: string): string[] {
    return ref.kind === 'http' ? CastVoicePolicy.synthesisPieces(text) : [text];
  }

  /** 合成一段并统一成 24 kHz 的 PCM；同一段只合成一次，提前合成和正式播放共用结果。 */
  private castAudio(ref: CastVoiceRef, text: string, speed: number, generation: number): Promise<ArrayBuffer> {
    const key = CastVoicePolicy.key(ref) + '|' + speed + '|' + text;
    let task = this.castPending.get(key);
    if (!task) {
      const created = this.castSynthesize(ref, text, speed, generation);
      created.catch((): void => { if (this.castPending.get(key) === created) this.castPending.delete(key); });
      this.castPending.set(key, created);
      task = created;
    }
    return task;
  }
  private async castSynthesize(ref: CastVoiceRef, text: string, speed: number, generation: number): Promise<ArrayBuffer> {
    let audio: HttpTtsAudio;
    const startedAt = Date.now();
    let decoded = false;
    if (ref.kind === 'local') {
      const model = CastVoiceStore.localModel(ref);
      if (!model) throw new Error(`离线音色“${ref.name}”已不可用，请到音色方案里重新选择`);
      const run = this.localTail.then((): Promise<HttpTtsAudio> => {
        if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
        return LocalTtsEngine.synthesize(model, text, speed);
      });
      this.localTail = run.then((): void => {}, (): void => {});
      audio = await run;
    } else {
      const voice = CastVoiceStore.customVoice(ref);
      if (!voice) throw new Error(`自定义音色“${ref.name}”已不可用，请到音色方案里重新选择`);
      if (!this.http) this.http = new HttpTtsReader();
      const reader = this.http;
      const slotKey = CastVoicePolicy.key(ref);
      let slots = this.httpSlots.get(slotKey);
      if (!slots) {
        slots = new CastHttpSlots(CastVoicePolicy.httpConcurrency(voice.concurrentRate));
        this.httpSlots.set(slotKey, slots);
      }
      const held = slots;
      if (held.active >= held.limit) await new Promise<void>((resolve) => { held.waiters.push(resolve); });
      if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
      held.active++;
      try {
        audio = await reader.synthesize(voice, text, speed);
      } finally {
        held.active--;
        const next = held.waiters.shift();
        if (next) next();
      }
      if (audio.filePath) {
        // 接口返回的是 MP3 之类的压缩音频：解成 PCM 才能和别的音色接在同一路输出里。
        try {
          audio.pcm = await TtsAudioDecodeTask.decode(audio.filePath, MimoReadingSession.CAST_SAMPLE_RATE);
          audio.sampleRate = MimoReadingSession.CAST_SAMPLE_RATE;
          decoded = true;
        } catch (error) {
          console.warn('[TTS] cast voice decode failed:', (error as Error).message);
          audio.pcm = new ArrayBuffer(0);
        } finally { this.http.discardAudio(audio); }
        if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
        if (audio.pcm.byteLength < 2) {
          CastVoiceStore.markUnsupported(CastVoicePolicy.key(ref));
          throw new CastUnsupportedVoiceError(`自定义音色“${ref.name}”返回的音频无法解码，暂时不能用于多角色朗读`);
        }
      }
    }
    if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
    let pcm = audio.pcm;
    // 接口不带倍速变量的自定义音色本来由播放器变速；这里几个音色共用一路输出，改成先在本地变速。
    if (audio.playerSpeed && Math.abs((audio.speed || 1) - 1) >= 0.001) {
      pcm = await PcmTimeStretch.stretch16BitMonoAsync(pcm, audio.sampleRate, audio.speed);
      if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
    }
    if (pcm.byteLength < 2) throw new Error(`音色“${ref.name}”没有返回音频`);
    pcm = CastVoicePolicy.resample(pcm, audio.sampleRate, MimoReadingSession.CAST_SAMPLE_RATE);
    // 响度校准：按这个音色累计的平均响度定增益，而不是每段各算各的，免得同一个人的轻声和大声被抹平。
    const voiceKey = CastVoicePolicy.key(ref);
    const level = CastVoicePolicy.level(pcm, MimoReadingSession.CAST_SAMPLE_RATE);
    if (level > 0) {
      const known = MimoReadingSession.levels.get(voiceKey);
      MimoReadingSession.levels.set(voiceKey, known ? known * 0.8 + level * 0.2 : level);
    }
    const gain = CastVoicePolicy.gain(MimoReadingSession.levels.get(voiceKey) || 0, CastVoicePolicy.peak(pcm));
    // 每段一行，真机上对照听感用：哪个音色、合成花了多久、原始采样率、是否经过解码、响度与增益。
    console.info(`[TTS] cast segment: voice=${voiceKey},chars=${text.length},ms=${Date.now() - startedAt},` +
      `rate=${audio.sampleRate},decoded=${decoded},level=${Math.round(level)},gain=${gain.toFixed(2)},` +
      `audioMs=${Math.round(pcm.byteLength / 2 / MimoReadingSession.CAST_SAMPLE_RATE * 1000)}`);
    return CastVoicePolicy.amplify(pcm, gain);
  }
  async pause(): Promise<void> { this.paused = true; await this.player.pause(); }
  async resume(): Promise<void> {
    this.paused = false;
    await this.player.resume();
    this.resumeWaiters.splice(0).forEach((resolve: () => void): void => resolve());
  }
  /**
   * 朗读中途要等合成或人物识别、输出里还有之前的语音时调用：那些语音真正放完、而 waiting() 仍为真，就垫静音，
   * 直到下一次写入语音（播放器写入时自动停）。合成跟不上（提前合成失败、限流冷却、整段现合成十几秒、
   * 自定义音色接口慢）时流里不断数据，后台和熄屏下系统不会判应用无声而冻结、等解锁才接着读。
   * 放完之前就垫，静音会排在剩下的语音后面，变成多出来的停顿。先等 SYNTH_WAIT_ARM_MS 再开始盯播放进度：
   * 离线音色这类马上就合成好的不必轮询。
   */
  private fillSilenceWhenDrained(generation: number, waiting: () => boolean, reason: string): void {
    setTimeout((): void => {
      if (!waiting() || generation !== this.generation) return;
      this.player.waitForSegmentEnd().then((): void => {
        if (!waiting() || generation !== this.generation) return;
        console.info(`[TTS] mimo waiting for ${reason}, filling silence`);
        this.player.startGapFill(MimoReadingSession.SYNTH_WAIT_FILL_MS);
      }).catch((): void => {});
    }, MimoReadingSession.SYNTH_WAIT_ARM_MS);
  }
  private async ready(generation: number): Promise<void> {
    if (this.paused) await new Promise<void>((resolve) => { this.resumeWaiters.push(resolve); });
    if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
  }
  private directory(name: string): string {
    const path = (AppStorage.get<string>('appCacheDir') || '') + '/' + name;
    if (!fs.accessSync(path)) fs.mkdirSync(path, true);
    return path;
  }
  /**
   * 每个目录写 16 次才清理一次（首次也清），在后台异步跑：缓存满后每写一段都列目录、逐个读文件大小，
   * 几百个文件的同步调用会让朗读中的翻页、菜单顿一下。上限因此最多被超出 16 个文件。
   */
  private trimCache(path: string, limit: number): void {
    const countdown = MimoReadingSession.trimCountdowns.get(path) || 0;
    if (countdown > 0) {
      MimoReadingSession.trimCountdowns.set(path, countdown - 1);
      return;
    }
    if (MimoReadingSession.trimming.has(path)) return;
    MimoReadingSession.trimCountdowns.set(path, MimoReadingSession.TRIM_EVERY_WRITES);
    MimoReadingSession.trimming.add(path);
    MimoReadingSession.trimCacheNow(path, limit).catch((): void => {}).finally((): void => {
      MimoReadingSession.trimming.delete(path);
    });
  }
  private static async trimCacheNow(path: string, limit: number): Promise<void> {
    let total = 0;
    // Stat each file once; sorting with stat in the comparator costs O(n log n) disk calls.
    const files: MimoCacheFile[] = [];
    for (const name of await fs.listFile(path)) {
      if (!/^[a-f0-9]{64}\.(pcm|json)$/.test(name)) continue;
      try {
        const stat = await fs.stat(path + '/' + name);
        files.push(new MimoCacheFile(path + '/' + name, stat.size, stat.mtime));
        total += stat.size;
      } catch (_) {}
    }
    if (total <= limit) return;
    files.sort((a: MimoCacheFile, b: MimoCacheFile): number => a.mtime - b.mtime);
    for (const file of files) {
      if (total <= limit) break;
      try { await fs.unlink(file.path); total -= file.size; } catch (_) {}
    }
  }
  /**
   * MiMo 偶尔会多念东西（把风格提示念出来、正文前加杂音）。时长明显超出字数应有的长度时 MimoClient 已经重新请求过
   * 一次；第二次还是长就照放，但不留在缓存里，下次读到重新合成。
   */
  private audioPlausible(segment: MimoSegment, pcm: ArrayBuffer): boolean {
    if (!MimoPolicy.audioTooLong(pcm.byteLength, segment.speech, segment.speed)) return true;
    console.warn(`[TTS] mimo audio too long, not kept: seconds=${(pcm.byteLength / 48000).toFixed(1)},` +
      `chars=${segment.speech.length},speed=${segment.speed}`);
    return false;
  }
  private hasAudio(path: string): boolean {
    try { return fs.statSync(path).size > 0; } catch (_) { return false; }
  }
  private readAudio(path: string): ArrayBuffer | null {
    try {
      const size = fs.statSync(path).size;
      if (size <= 0 || size > 8 * 1024 * 1024 || size % 2 !== 0) return null;
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try { const data = new ArrayBuffer(size); return fs.readSync(file.fd, data) === size ? data : null; }
      finally { fs.closeSync(file); }
    } catch (_) { return null; }
  }
  /** 先写 .tmp 再改名，hasAudio/readAudio 不会读到写了一半的文件。 */
  private async writeAudio(path: string, pcm: ArrayBuffer, directory: string): Promise<void> {
    const file = await fs.open(path + '.tmp', fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      let offset = 0;
      while (offset < pcm.byteLength) {
        const count = await fs.write(file.fd, offset === 0 ? pcm : pcm.slice(offset));
        if (count <= 0) throw new Error('写入失败');
        offset += count;
      }
    } finally { await fs.close(file); }
    await fs.rename(path + '.tmp', path);
    this.trimCache(directory, 64 * 1024 * 1024);
  }
  private async analyze(key: string, batch: MimoUnit[], book: string, bookName: string, context: string,
    generation: number, target: MimoAnalysisTarget | undefined, chapter: string, sourceOffset: number,
    after: string = '', all: MimoUnit[] = []): Promise<void> {
    const cast = MimoStore.cast(book);
    const directory = this.directory('mimo_analysis');
    // 识别结果按句存（这本书的这份人物档案、这一章、这句话在章里的位置和原文）。从哪儿开始读，分批的边界就在哪儿，
    // 按批存的话换个起点就全都对不上；按句存，读过的句子不管从哪儿开始都不再请求模型、不再消耗用量。
    // 清除人物档案后 epoch 变了，旧结果自然作废。
    // v2：请求开始附带下文、批次加大，旧的识别结果作废重来。
    const storePath = directory + '/' + MimoStore.hash('units-v2:' +
      (target ? target.url + '|' + target.model : 'mimo-v2.6-flash:' + MimoStore.load().namespace) + '|' +
      book + '|' + (cast.epoch || 0) + '|' + chapter) + '.json';
    let stored: Record<string, MimoAssignment> = {};
    try { stored = JSON.parse(fs.readTextSync(storePath)) as Record<string, MimoAssignment>; } catch (_) {}
    const unitKeys = batch.map((unit: MimoUnit): string =>
      MimoReadingSession.correctionKey(chapter, sourceOffset + unit.start, unit.text));
    let analysis: MimoAnalysis | null = null;
    if (unitKeys.every((unitKey: string): boolean => !!stored[unitKey] && typeof stored[unitKey].roleId === 'string')) {
      analysis = new MimoAnalysis();
      for (let position = 0; position < batch.length; position++) {
        const saved = stored[unitKeys[position]];
        const assignment = new MimoAssignment();
        assignment.unitId = batch[position].id; assignment.roleId = saved.roleId;
        assignment.emotion = saved.emotion; assignment.confidence = saved.confidence;
        analysis.assignments.push(assignment);
      }
      try { MimoPolicy.validate(analysis, batch); } catch (_) { analysis = null; }
    }
    const analysisStartedAt = Date.now();
    const analysisCached = !!analysis;
    let fallback = false;
    const endpoint = target ? target.url + '|' + target.model : 'mimo';
    if (!analysis && (MimoReadingSession.thinkingSkipUntil.get(endpoint) || 0) > Date.now()) {
      // 这个模型刚连续几批都思考到上限：一段时间内不再请求，免得每批白等半分钟、白花用量。
      analysis = MimoReadingSession.narratorAnalysis(batch);
      fallback = true;
    }
    if (!analysis) {
      const client = generation < 0 ? this.aheadClient : this.client;
      try {
        analysis = await client.analyze(key, batch, cast.roles.slice(-100), context, undefined, target, after);
        MimoReadingSession.thinkingStrikes.delete(endpoint);
      }
      catch (error) {
        if ((error as Error).name !== 'AnalysisTruncatedError') throw new Error('MIMO_ANALYSIS:' + (error as Error).message);
        // 拆小重试后回复仍被截断：这一批先全按旁白读，不中断朗读；结果不存，下次读到这里再请求。
        console.warn(`[TTS] role analysis fallback to narrator: units=${batch[0].id}-${batch[batch.length - 1].id},` +
          `reason=${(error as Error).message}`);
        analysis = MimoReadingSession.narratorAnalysis(batch);
        fallback = true;
        if ((error as AnalysisTruncatedError).thinking === true) {
          const strikes = (MimoReadingSession.thinkingStrikes.get(endpoint) || 0) + 1;
          MimoReadingSession.thinkingStrikes.set(endpoint, strikes);
          if (strikes >= 2) {
            MimoReadingSession.thinkingSkipUntil.set(endpoint, Date.now() + 30 * 60 * 1000);
            MimoReadingSession.thinkingStrikes.delete(endpoint);
            console.warn(`[TTS] role analysis paused for 30 min: endpoint keeps thinking to the output limit`);
            MimoReadingSession.noticeFallback('分析模型一直在“思考”，接下来先用旁白读。请在分析模型设置里换一个不带思考的模型', true);
          } else {
            MimoReadingSession.noticeFallback();
          }
        } else {
          MimoReadingSession.noticeFallback();
        }
      }
    }
    if (!analysisCached && !fallback) {
      await this.readyFor(generation);
      // 请求期间别的批次可能已经写过这个文件：重新读一遍再并进去。
      try { stored = JSON.parse(fs.readTextSync(storePath)) as Record<string, MimoAssignment>; } catch (_) {}
      for (let position = 0; position < batch.length; position++) {
        const item = analysis.assignments.find((assignment: MimoAssignment): boolean => assignment.unitId === batch[position].id);
        if (!item) continue;
        const saved = new MimoAssignment();
        saved.roleId = item.roleId; saved.emotion = item.emotion; saved.confidence = item.confidence;
        stored[unitKeys[position]] = saved;
      }
      MimoStore.write(storePath, JSON.stringify(stored));
      this.trimCache(directory, 16 * 1024 * 1024);
    }
    console.info(`[TTS] role analysis: units=${batch[0].id}-${batch[batch.length - 1].id},cached=${analysisCached},` +
      `ms=${Date.now() - analysisStartedAt},newRoles=${analysis.roles.length}`);
    await this.readyFor(generation);
    // Reload after the network await so user voice changes are not overwritten.
    const latest = MimoStore.cast(book);
    const library = MimoStore.library();
    let changed = false;
    const learned: string[] = [];
    // 只补还不明的性别；改了性别的人物按新性别重新配 MiMo 声音（锁定、手动选过的不动）。
    const learnGender = (role: MimoRole, gender: string, how: string): void => {
      if (role.genderManual || MimoPolicy.knownGender(role.gender) || !MimoPolicy.knownGender(gender)) return;
      role.gender = gender;
      if (!role.locked && !role.manual) MimoStore.assign(role, latest, library);
      learned.push(`${role.id}=${gender}/${how}`);
      changed = true;
    };
    const source = context + batch.map((unit: MimoUnit): string => unit.text).join('');
    // 模型当成新人物报上来、其实档案里已有同名的：新 id → 已有人物 id。
    const renamed: Map<string, string> = new Map<string, string>();
    for (const proposal of analysis.roles) {
      if (proposal.id === 'narrator') continue;
      const gender = MIMO_GENDERS.includes(proposal.gender) ? proposal.gender : 'unknown';
      const existing = latest.roles.find((role: MimoRole): boolean => role.id === proposal.id);
      if (existing) {
        // 已有人物补报性别，要附上核对得上的原文依据。
        if (MimoPolicy.genderEvidence(gender, proposal.genderEvidence, source + after)) learnGender(existing, gender, 'model');
        continue;
      }
      if (!proposal.name.trim()) continue;
      const named = MimoPolicy.sameNamed(latest.roles, proposal.name, proposal.aliases);
      if (named) {
        renamed.set(proposal.id, named.id);
        const duplicate = new MimoRole();
        duplicate.id = proposal.id; duplicate.name = proposal.name; duplicate.aliases = proposal.aliases;
        MimoPolicy.mergeRole(named, duplicate);
        learnGender(named, gender, 'model');
        changed = true;
        continue;
      }
      if (latest.roles.length >= 200) continue;
      const role = new MimoRole();
      role.id = proposal.id;
      role.name = proposal.name;
      role.aliases = proposal.aliases;
      role.gender = gender;
      const evidence = typeof proposal.ageEvidence === 'string' ? proposal.ageEvidence.trim() : '';
      if (MIMO_AGES.includes(proposal.age) && proposal.age !== 'unknown' &&
        Number.isFinite(proposal.ageConfidence) && proposal.ageConfidence >= 0.8 && proposal.ageConfidence <= 1 &&
        evidence.length > 0 && evidence.length <= 120 && source.includes(evidence)) {
        role.age = proposal.age; role.ageEvidence = evidence;
      }
      MimoStore.assign(role, latest, library);
      latest.roles.push(role);
      changed = true;
    }
    let tagged = 0;
    let overruled = 0;
    for (let position = 0; position < batch.length; position++) {
      const unit = batch[position];
      const item = analysis.assignments.find((assignment): boolean => assignment.unitId === unit.id);
      if (!item) throw new Error('角色标注不完整');
      const roleId = renamed.get(item.roleId) || MimoPolicy.resolveRoleId(latest.roles, item.roleId);
      const known = latest.roles.some((role: MimoRole): boolean => role.id === roleId);
      unit.uncertain = !known || item.confidence < 0.7;
      unit.roleId = unit.uncertain ? 'narrator' : roleId;
      unit.emotion = MimoPolicy.emotion(item.emotion);
      // 原文写明了是谁说的，以原文为准（用户的逐句纠正在朗读时仍优先）。
      const prev = position > 0 ? batch[position - 1].text : context;
      const next = position < batch.length - 1 ? batch[position + 1].text : after;
      const speaker = MimoPolicy.taggedSpeaker(prev, unit.text, next, latest.roles);
      if (speaker) {
        tagged++;
        if (speaker !== unit.roleId) overruled++;
        unit.roleId = speaker; unit.uncertain = false;
      }
    }
    if (tagged > 0) console.info(`[TTS] role tags: units=${batch[0].id}-${batch[batch.length - 1].id},tagged=${tagged},overruled=${overruled}`);
    for (const unit of batch) unit.resolved = true;
    if (all.length > 0) {
      const unified = MimoPolicy.unifyUtterances(all, batch.map((unit: MimoUnit): number => unit.id), latest.roles);
      if (unified > 0) console.info(`[TTS] role utterances: units=${batch[0].id}-${batch[batch.length - 1].id},unified=${unified}`);
    }
    // 本机数代词和称谓给人物投性别票。每句只数一次（存下的识别结果上记 voted），重读不重复计票；
    // 以前识别过、没数过的句子再读到时补数。
    try { stored = JSON.parse(fs.readTextSync(storePath)) as Record<string, MimoAssignment>; } catch (_) {}
    const unvoted: number[] = [];
    for (let position = 0; position < batch.length; position++) {
      const saved = stored[unitKeys[position]];
      if (saved && saved.voted !== true) unvoted.push(position);
    }
    if (unvoted.length > 0) {
      const hints = MimoPolicy.genderHints(unvoted.map((position: number): string => batch[position].text), latest.roles,
        unvoted.map((position: number): boolean =>
          batch[position].dialogue === true || /^\s*[“「『"]/.test(batch[position].text)));
      hints.forEach((votes: number[], id: string): void => {
        const role = latest.roles.find((item: MimoRole): boolean => item.id === id);
        if (!role) return;
        MimoPolicy.addVotes(role, votes);
        changed = true;
        learnGender(role, MimoPolicy.votedGender(role.genderVotes), 'votes');
      });
      for (const position of unvoted) stored[unitKeys[position]].voted = true;
      MimoStore.write(storePath, JSON.stringify(stored));
    }
    if (learned.length > 0) console.info(`[TTS] role gender: units=${batch[0].id}-${batch[batch.length - 1].id},${learned.join(',')}`);
    if (changed) MimoStore.saveCast(book, latest, bookName);
  }

  static correctionKey(chapter: string, start: number, text: string): string {
    return MimoStore.hash(chapter + ':' + start + ':' + text);
  }
  static clearCache(): void {
    const base = AppStorage.get<string>('appCacheDir') || '';
    for (const name of ['mimo_audio', 'mimo_analysis', 'mimo_preview']) {
      const directory = base + '/' + name;
      if (!fs.accessSync(directory)) continue;
      for (const entry of fs.listFileSync(directory)) {
        if (/^[a-f0-9]{64}\.(pcm|json)(\.tmp)?$/.test(entry)) {
          try { fs.unlinkSync(directory + '/' + entry); } catch (_) {}
        }
      }
    }
  }

  /** Builds the request starting at `index`, merging following units up to `limit` (exclusive). */
  private segment(units: MimoUnit[], index: number, limit: number, options: MimoReadingOptions,
    cast: MimoBookCast, multi: boolean, library: MimoVoiceLibrary, namespace: string, audioDir: string,
    castOn: boolean = false): MimoSegment {
    const defaultPreset = multi || cast.roles[0].manual === true ?
      MimoVoicePolicy.rolePreset(cast.roles[0], library) : MimoVoicePolicy.latest(library, library.defaultPreset);
    const roleOf = (unit: MimoUnit, key: string): MimoRole => {
      let corrected = multi ? cast.corrections.find((item): boolean => item.key === key) : undefined;
      const utterance = unit.utterance;
      if (multi && !corrected && cast.corrections.length > 0 && utterance !== undefined && utterance >= 0) {
        // 跨段对白整段一个人说：纠正了其中一句，其余几句跟着改。
        for (let k = utterance; !corrected && k < units.length && units[k].utterance === utterance; k++) {
          if (k === unit.id) continue;
          const other = MimoReadingSession.correctionKey(options.chapter, options.sourceOffset + units[k].start, units[k].text);
          corrected = cast.corrections.find((item): boolean => item.key === other);
        }
      }
      const roleId = multi ? (corrected?.roleId || unit.roleId) : 'narrator';
      return cast.roles.find((item: MimoRole): boolean => item.id === roleId) || cast.roles[0];
    };
    // 风格指令只描述这个人怎么说话（同一人物各句相同，才合得进同一次请求）；每句的情绪改用正文开头的音频标签。
    const styleOf = (unit: MimoUnit): string => {
      if (castOn) return '';
      const role = roleOf(unit, MimoReadingSession.correctionKey(options.chapter, options.sourceOffset + unit.start, unit.text));
      const preset = multi ? MimoVoicePolicy.rolePreset(role, library) : defaultPreset;
      return MimoVoicePolicy.prompt(preset, cast.emotion, MimoReadingSession.promptSpeed(options.speed));
    };
    const tagOf = (unit: MimoUnit): string => multi ? MimoVoicePolicy.emotionTag(unit.emotion, cast.emotion) : '';
    const keyOf = (unit: MimoUnit): string =>
      MimoReadingSession.correctionKey(options.chapter, options.sourceOffset + unit.start, unit.text);
    const head = units[index];
    const segment = new MimoSegment();
    segment.first = index;
    segment.last = index;
    segment.keys = [keyOf(head)];
    segment.role = roleOf(head, segment.keys[0]);
    const spokenPreset = multi ? MimoVoicePolicy.rolePreset(segment.role, library) : defaultPreset;
    // 音色跟着预设走：编辑预设换了基础音色时，绑定它的人物也换（role.voice 是绑定那一刻的副本）。
    segment.voice = spokenPreset.voice;
    segment.presetName = spokenPreset.id ? spokenPreset.name : '';
    segment.style = styleOf(head);
    const tag = tagOf(head);
    // MiMo 是非流式合成：开头几段由短到长，首段不超过 40 字（见 MimoPolicy.segmentCap）。
    const cap = castOn ? Number.MAX_SAFE_INTEGER : MimoPolicy.segmentCap(head.start);
    let text = head.text;
    for (let next = index + 1; next < limit; next++) {
      const unit = units[next];
      const key = keyOf(unit);
      if (text.length + unit.text.length > cap || roleOf(unit, key).id !== segment.role.id || styleOf(unit) !== segment.style || tagOf(unit) !== tag ||
        !MimoPolicy.canMerge(text, unit.text, !castOn && segment.role.id === 'narrator')) break;
      text += unit.text;
      segment.keys.push(key);
      segment.last = next;
    }
    segment.unit.id = head.id;
    segment.unit.start = head.start;
    segment.unit.end = units[segment.last].end;
    segment.unit.text = text;
    segment.unit.roleId = segment.role.id;
    segment.unit.emotion = head.emotion;
    if (castOn) {
      // 人物的音色在进入这里之前已经分配并保存过（见 read 里的循环），这里只取结果。
      segment.ref = CastVoiceStore.voiceFor(segment.role, cast).ref;
      segment.voice = CastVoicePolicy.key(segment.ref);
      segment.presetName = segment.ref.name;
      return segment;
    }
    // 和其他朗读方式一样先整理再送：原文段首的缩进空格、换行等直接送给 MiMo 时，它偶尔会在正文前念出
    // “点号井号斜杠”之类的杂音。情绪标签是官方的音频标签写法，加在整理后的正文前面。
    // v4：新的风格指令、情绪标签与按段合并；v3 时期合成的缓存不再取用。
    const speech = options.speakText ? options.speakText(text) : text.trim();
    segment.speech = speech && tag ? tag + speech : speech;
    segment.speed = MimoReadingSession.promptSpeed(options.speed);
    segment.cachePath = audioDir + '/' + MimoStore.hash('pcm24-voice-v4:mimo-v2.5-tts:' + namespace + segment.voice + segment.style + segment.speech) + '.pcm';
    return segment;
  }

  private aheadMatches(ahead: MimoLookahead, text: string, options: MimoReadingOptions): boolean {
    return ahead.book === options.book && ahead.chapter === options.chapter &&
      ahead.sourceOffset === options.sourceOffset && ahead.text === text && ahead.cast === (options.cast === true);
  }

  /**
   * 连续朗读本章最后一段送去合成后（onTailQueued），提前准备下一章：多角色朗读先识别开头一批人物，再合成开头
   * 几段。只在正在朗读时接受；下一章 read 的文本、章节和起点都对得上才接过去（见 read 开头），否则作废。
   */
  prepare(text: string, options: MimoReadingOptions): void {
    if (!this.active || options.book === 'preview') return;
    const old = this.ahead;
    if (old !== null && this.aheadMatches(old, text, options)) return;
    if (old !== null) this.aheadClient.stop();
    const ahead = new MimoLookahead();
    ahead.book = options.book;
    ahead.chapter = options.chapter;
    ahead.sourceOffset = options.sourceOffset;
    ahead.text = text;
    ahead.cast = options.cast === true;
    ahead.generation = -(++this.aheadSerial);
    let analysisDone: () => void = (): void => {};
    ahead.analysis = new Promise<void>((resolve: () => void): void => { analysisDone = resolve; });
    this.ahead = ahead;
    const startedAt = Date.now();
    this.runAhead(ahead, options, analysisDone).then((segments: number): void => {
      console.info(`[TTS] mimo next chapter prepared ahead: cast=${ahead.cast},segments=${segments},` +
        `ms=${Date.now() - startedAt}`);
    }).catch((error: Error): void => {
      analysisDone();
      console.warn('[TTS] mimo prepare next chapter failed:', error.message);
    });
  }

  private async runAhead(ahead: MimoLookahead, options: MimoReadingOptions, analysisDone: () => void): Promise<number> {
    const generation = ahead.generation;
    const castOn = ahead.cast;
    let target: MimoAnalysisTarget | undefined = undefined;
    if (castOn && CastVoiceStore.usesCustomAnalysis()) {
      target = new MimoAnalysisTarget();
      target.url = CastVoiceStore.analysis().url; target.model = CastVoiceStore.analysis().model;
    }
    const key = target ? await CastVoiceStore.analysisKey() : await MimoStore.key();
    await this.readyFor(generation);
    const units = MimoReadingSession.units(ahead.text, castOn);
    if (!key || units.length === 0) { analysisDone(); return 0; }
    const settings = MimoStore.load();
    const multi = castOn || settings.multi;
    let limit = units.length;
    if (multi) {
      if (castOn) {
        const opening = MimoStore.cast(ahead.book);
        if (!opening.epoch) MimoStore.saveCast(ahead.book, opening, options.bookName || '');
      }
      // 和 read 的第一批完全一样地切：识别结果按句落盘，下一章读到时直接取用，不再请求。
      const end = MimoPolicy.batchEnd(0, units.length);
      const context = ahead.text.slice(Math.max(0, units[0].start - 800), units[0].start);
      const following = ahead.text.slice(units[end - 1].end, units[end - 1].end + 300);
      try {
        await this.analyze(key, units.slice(0, end), ahead.book, options.bookName || '', context, generation, target,
          ahead.chapter, ahead.sourceOffset, following, units);
      } finally {
        analysisDone();
      }
      limit = end;
    } else {
      analysisDone();
    }
    await this.readyFor(generation);
    const cast = MimoStore.cast(ahead.book);
    if (castOn) {
      if (CastVoiceStore.blocker(cast)) return 0;
      // 和 read 一样先给新出场的配角分配音色并保存，下一章读到时取到的是同一个音色。
      let assigned = false;
      for (const role of cast.roles) {
        if (CastVoiceStore.voiceFor(role, cast).changed) assigned = true;
      }
      if (assigned) MimoStore.saveCast(ahead.book, cast, options.bookName || '');
    }
    const audioDir = this.directory('mimo_audio');
    const library = MimoStore.library();
    const castSpeed = MimoReadingSession.castSynthSpeed(options.voiceSpeed);
    const speak = (value: string): string => options.speakText ? options.speakText(value) : value;
    let index = 0;
    let segments = 0;
    let seconds = 0;
    while (index < limit && this.live(generation) && !ahead.adopted) {
      if (!/[\p{L}\p{N}]/u.test(units[index].text)) { index++; continue; }
      const segment = this.segment(units, index, limit, options, cast, multi, library, settings.namespace,
        audioDir, castOn);
      index = segment.last + 1;
      if (castOn) {
        const spoken = speak(segment.unit.text);
        if (!/[\p{L}\p{N}]/u.test(spoken) || !CastVoicePolicy.key(segment.ref)) continue;
        for (const piece of this.castPieces(segment.ref, spoken)) {
          const audioKey = CastVoicePolicy.key(segment.ref) + '|' + castSpeed + '|' + piece;
          if (ahead.castAudio.has(audioKey)) continue;
          const task = this.castSynthesize(segment.ref, piece, castSpeed, generation);
          task.catch((): void => { if (ahead.castAudio.get(audioKey) === task) ahead.castAudio.delete(audioKey); });
          ahead.castAudio.set(audioKey, task);
        }
        segments++;
        // 粗略按每个字 0.22 秒估时长；离线音色合成快，几段就够，自定义音色凑够十几秒。
        seconds += spoken.length * 0.22;
        if (segments >= MimoReadingSession.AHEAD_CAST_LOCAL || seconds >= MimoReadingSession.AHEAD_CAST_HTTP_SECONDS) break;
        continue;
      }
      // MiMo 音色：一段一段合成进磁盘缓存，和本章的提前合成一样不并发。
      if (!/[\p{L}\p{N}]/u.test(segment.speech)) continue;
      if (!this.hasAudio(segment.cachePath) && !ahead.diskTasks.has(segment.cachePath)) {
        await this.yieldToChapter(ahead, generation);
        if (!this.live(generation) || ahead.adopted) break;
        const cancel = new MimoCancel();
        const task = this.aheadMimoSegment(key, segment, audioDir, generation, cancel);
        ahead.diskTasks.set(segment.cachePath, task);
        ahead.diskCancels.set(segment.cachePath, cancel);
        await task;
      }
      segments++;
      if (segments >= MimoReadingSession.AHEAD_MIMO_SEGMENTS) break;
    }
    return segments;
  }

  /**
   * 本章还有段没合成完、通道都被它们占着：下一章的先不发。只有一个密钥时两边会轮流占用唯一的通道，
   * 服务器一慢，正要念的那句反而排在下一章后面，中间就断一段声音。
   */
  private async yieldToChapter(ahead: MimoLookahead, generation: number): Promise<void> {
    while (this.live(generation) && !ahead.adopted && this.backlog.count >= MimoClient.prefetchLanes()) {
      await new Promise<void>((resolve: () => void): void => {
        setTimeout(resolve, MimoReadingSession.PREFETCH_CHECK_MS);
      });
    }
  }

  private async aheadMimoSegment(key: string, segment: MimoSegment, audioDir: string, generation: number,
    cancel: MimoCancel): Promise<void> {
    const revision = MimoStore.voiceRevision;
    try {
      const pcm = await this.aheadClient.synthesize(key, segment.speech, segment.voice, segment.style,
        async (_pcm: ArrayBuffer): Promise<void> => {}, undefined, true, cancel, segment.speed);
      if (this.live(generation) && revision === MimoStore.voiceRevision && !cancel.cancelled) {
        await this.writeAudio(segment.cachePath, pcm, audioDir);
      }
    } catch (_) {
      // 轮到这一段时照常边合成边播。
    }
  }

  /** task 在 ms 毫秒内结束（成功或失败）返回真，否则返回假（task 照常继续）。 */
  private static async settlesWithin(task: Promise<void>, ms: number): Promise<boolean> {
    let timer: number = -1;
    const done = await Promise.race([
      task.then((): boolean => true, (): boolean => true),
      new Promise<boolean>((resolve: (value: boolean) => void): void => {
        timer = setTimeout((): void => resolve(false), ms);
      })]);
    clearTimeout(timer);
    return done;
  }

  /**
   * 正在播的那段等它的提前合成。等到了（或它失败了）返回真；该另发一次了返回假：
   * - 前面的声音快放完（剩下的不够正常合成一次），而这个请求已经比正常慢得多（MimoPolicy.synthOverdue），
   *   或者还排着队没发出去。多等只会多静音。
   * - 不管声音还剩多少，等满 MimoPolicy.prefetchPatience。
   * 最近被限流过就只按后一条，不多发请求。
   */
  private async prefetchArrives(pending: Promise<void>, cancel: MimoCancel | undefined, chars: number): Promise<boolean> {
    const startedAt = Date.now();
    for (;;) {
      if (await MimoReadingSession.settlesWithin(pending,
        Math.min(MimoReadingSession.PREFETCH_CHECK_MS, MimoPolicy.prefetchPatience(chars)))) return true;
      const now = Date.now();
      if (now - startedAt >= MimoPolicy.prefetchPatience(chars)) return false;
      if (!cancel || this.paused || MimoClient.recentlyLimited()) continue;
      if (cancel.startedAt > 0 && now - cancel.startedAt < MimoPolicy.synthOverdue(chars)) continue;
      if (this.player.remainingContentMs() <= MimoPolicy.synthExpected(chars)) return false;
    }
  }

  /**
   * 正在播的那段等它的提前合成太久：用正在播的那条道另发一次，和提前合成比谁先拿到音频，另一路取消，
   * 免得空占着名额让后面的段也排不上。还排着队没发出去的提前合成直接取消，不和这次重复。
   * 两路都没拿到返回 null，由调用方照常现合成并报错。
   */
  private async outrunPrefetch(key: string, segment: MimoSegment, pending: Promise<void>, prefetchCancel: MimoCancel | undefined,
    audioDir: string, generation: number, revision: number): Promise<ArrayBuffer | null> {
    const startedAt = Date.now();
    const queued = prefetchCancel !== undefined && prefetchCancel.startedAt === 0;
    console.warn(`[TTS] mimo prefetch slow, requesting directly: chars=${segment.speech.length},queued=${queued}`);
    if (queued && prefetchCancel) prefetchCancel.cancel();
    const cancel = new MimoCancel();
    const direct = this.client.synthesize(key, segment.speech, segment.voice, segment.style,
      async (_pcm: ArrayBuffer): Promise<void> => {}, undefined, false, cancel, segment.speed)
      .then((pcm: ArrayBuffer): ArrayBuffer | null => pcm, (): ArrayBuffer | null => null);
    // 取消了的那个要等轮到它才结束，不等它。
    const prefetched: Promise<ArrayBuffer | null> = queued ? Promise.resolve(null) :
      pending.then((): ArrayBuffer | null => this.readAudio(segment.cachePath));
    let pcm = await Promise.race([prefetched, direct]);
    if (!pcm) {
      const both = await Promise.all([prefetched, direct]);
      pcm = both[0] || both[1];
    }
    cancel.cancel();
    if (pcm && prefetchCancel) prefetchCancel.cancel();
    console.info(`[TTS] mimo prefetch race: ms=${Date.now() - startedAt},ok=${!!pcm}`);
    if (pcm && generation === this.generation && revision === MimoStore.voiceRevision &&
      !this.hasAudio(segment.cachePath) && this.audioPlausible(segment, pcm)) {
      await this.writeAudio(segment.cachePath, pcm, audioDir).catch((): void => {});
    }
    return pcm;
  }

  /**
   * 正在播的那段还在等合成时，每秒更新朗读面板的状态行（MimoPolicy.waitingStatus）：在限流冷却就写还要等几秒，
   * 等得久了（服务器忙，一个请求可能要一分钟）就写已经等了几秒。waiting 返回假（已经出声）后不再写。
   * 返回停止函数：停的时候把自己写上去的提示清掉。
   */
  private watchWaiting(generation: number, waiting: () => boolean): () => void {
    let shown = false;
    const startedAt = Date.now();
    const tick = (): void => {
      if (generation !== this.generation || !waiting()) return;
      const status = MimoPolicy.waitingStatus(MimoClient.coolingRemaining(), Date.now() - startedAt);
      if (status) {
        shown = true;
        AppStorage.setOrCreate('mimoReadingStatus', status);
      } else if (shown) {
        shown = false;
        AppStorage.setOrCreate('mimoReadingStatus', '正在生成语音…');
      }
    };
    const timer = setInterval(tick, 1000);
    return (): void => {
      clearInterval(timer);
      if (shown && generation === this.generation) AppStorage.setOrCreate('mimoReadingStatus', '');
    };
  }

  async read(text: string, options: MimoReadingOptions): Promise<void> {
    const lookahead = this.ahead;
    let adoptedAnalysis: Promise<void> | null = null;
    const adoptedDisk: Map<string, Promise<void>> = new Map<string, Promise<void>>();
    const prefetchCancels: Map<string, MimoCancel> = new Map<string, MimoCancel>();
    // 上一章是写完即交接的：结尾还在放，这一章接在后面写，不拆输出流（拆了要等第一段合成好才重建，
    // 熄屏时这段没有声音流，系统会判应用无声并冻结）。
    const continuing = this.hasQueuedTail();
    if (continuing) console.info('[TTS] mimo continuing after queued chapter tail, keeping output');
    if (lookahead !== null && this.aheadMatches(lookahead, text, options)) {
      // 下一章正好是提前准备过的那章：只停上一章，接过还在进行的识别和合成。
      this.halt(true, continuing);
      this.ahead = null;
      lookahead.adopted = true;
      this.adoptedGeneration = lookahead.generation;
      lookahead.castAudio.forEach((task: Promise<ArrayBuffer>, audioKey: string): void => {
        this.castPending.set(audioKey, task);
      });
      lookahead.diskTasks.forEach((task: Promise<void>, path: string): void => { adoptedDisk.set(path, task); });
      lookahead.diskCancels.forEach((item: MimoCancel, path: string): void => { prefetchCancels.set(path, item); });
      adoptedAnalysis = lookahead.analysis;
      console.info(`[TTS] mimo adopting next chapter prepared ahead: cast=${lookahead.cast},` +
        `audio=${lookahead.castAudio.size + lookahead.diskTasks.size}`);
    } else {
      this.halt(false, continuing);
    }
    const generation = this.generation;
    this.active = true;
    const cancel = (): void => this.stop();
    MimoStore.onCredentialsChanged.push(cancel);
    try {
      const preview = options.book === 'preview';
      const castOn = options.cast === true && !preview;
      // 多角色朗读可以改用别家兼容接口识别人物；MiMo 朗读本身仍只用 MiMo 的密钥。
      let target: MimoAnalysisTarget | undefined = undefined;
      if (castOn && CastVoiceStore.usesCustomAnalysis()) {
        target = new MimoAnalysisTarget();
        target.url = CastVoiceStore.analysis().url; target.model = CastVoiceStore.analysis().model;
      }
      const key = target ? await CastVoiceStore.analysisKey() : await MimoStore.key();
      await this.ready(generation);
      if (!key) {
        throw new Error(target ? '还没有保存分析模型的 API Key，请到“多角色朗读 › 分析模型”里重新填写并测试' :
          (castOn ? '多角色朗读靠分析模型识别人物，请先在“多角色朗读 › 分析模型”里配置' : '请先在朗读设置中配置 MiMo API Key'));
      }
      this.castActive = castOn;
      // 各音色都按 1 倍合成，由输出流变速；渲染器不支持变速时输出流保持 1 倍，倍速落到合成上。
      this.player.setSpeed(TtsPcmAudioPlayer.speedSupported() ? (castOn ? (options.voiceSpeed || 1) : options.speed) : 1);
      if (castOn) {
        // 先把人物档案落盘（记下 epoch），识别结果才有稳定的缓存键。
        const opening = MimoStore.cast(options.book);
        if (!opening.epoch) MimoStore.saveCast(options.book, opening, options.bookName || '');
      }
      const castSpeed = MimoReadingSession.castSynthSpeed(options.voiceSpeed);
      const speak = (value: string): string => options.speakText ? options.speakText(value) : value;
      // 多角色朗读的音色都要整段合成完才出声：把开头那句切短一些，起播不用等一整句长句。
      const units = MimoReadingSession.units(text, castOn);
      let firstAudio = true;
      const pendingPlayback: Promise<void>[] = [];
      const audioDir = this.directory('mimo_audio');
      // Read the library once per settings revision, rather than synchronously per sentence.
      let voiceLibrary = MimoStore.library();
      let voiceRevision = MimoStore.voiceRevision;
      if (!preview) AppStorage.setOrCreate('mimoReadingBook', options.book);
      AppStorage.setOrCreate('mimoReadingActive', true);

      // Role analysis runs one batch ahead of playback, so only the opening batch is waited for.
      const analyses: Map<number, Promise<void>> = new Map();
      const analyzed: Set<number> = new Set();
      const startAnalysis = (start: number): Promise<void> => {
        let task = analyses.get(start);
        if (!task) {
          const batch = units.slice(start, MimoPolicy.batchEnd(start, units.length));
          const context = text.slice(Math.max(0, units[start].start - 800), units[start].start);
          const following = text.slice(batch[batch.length - 1].end, batch[batch.length - 1].end + 300);
          // 第一批如果提前准备时已经在识别，等它落盘再读结果，不重复请求。
          const opening: Promise<void> = start === 0 && adoptedAnalysis !== null ?
            adoptedAnalysis.catch((): void => {}) : Promise.resolve();
          const created = opening.then((): Promise<void> => this.analyze(key, batch, options.book,
            options.bookName || '', context, generation, target, options.chapter, options.sourceOffset, following, units))
            .then((): void => {
              analyzed.add(start);
              // 多角色朗读：一批识别完接着识别下一批，直到本章结束。后面的片段早早知道是谁说的，
              // 才能把同一个离线模型的片段排在一起合成；每批都要用到上一批新认出的人物，所以一批一批来。
              const following = MimoPolicy.batchEnd(start, units.length);
              if (castOn && following < units.length && generation === this.generation) startAnalysis(following);
            });
          // 后台识别失败不留在表里：真读到这一批时重新请求一次，而不是报一个早就过时的错误。
          created.catch((): void => { if (analyses.get(start) === created) analyses.delete(start); });
          analyses.set(start, created);
          task = created;
        }
        return task;
      };
      /** End of the contiguous analysed range that contains `index`. */
      const analyzedEnd = (index: number): number => {
        let end = MimoPolicy.batchEnd(MimoPolicy.batchStart(index), units.length);
        while (end < units.length && analyzed.has(end)) end = MimoPolicy.batchEnd(end, units.length);
        return end;
      };

      // 后面几段在当前这段播放时提前合成进音频缓存，藏住请求的等待。按顺序开始，同时跑几路由能用的密钥数决定
      // （MimoClient.prefetchLanes，每个密钥一路）：只有一个密钥时和以前一样一段接一段；存了不同账号的密钥，
      // 服务器慢时备货也能快几倍。
      const prefetches: Map<string, Promise<void>> = new Map();
      const backlog = new MimoBacklog();
      this.backlog = backlog;
      adoptedDisk.forEach((task: Promise<void>, path: string): void => { prefetches.set(path, task); });
      let prefetchRunning = 0;
      const prefetchWaiters: (() => void)[] = [];
      const takePrefetchSlot = async (): Promise<void> => {
        if (prefetchRunning < MimoClient.prefetchLanes()) { prefetchRunning++; return; }
        // 名额由 givePrefetchSlot 直接交过来，running 不变。
        await new Promise<void>((resolve: () => void): void => { prefetchWaiters.push(resolve); });
      };
      const givePrefetchSlot = (): void => {
        const next = prefetchWaiters.shift();
        if (next && prefetchRunning <= MimoClient.prefetchLanes()) next();
        else { prefetchRunning--; if (next) prefetchWaiters.unshift(next); }
      };
      let tailQueued = false;
      const prefetch = (segment: MimoSegment): void => {
        if (!/[\p{L}\p{N}]/u.test(segment.speech)) return;
        if (prefetches.has(segment.cachePath) || this.hasAudio(segment.cachePath)) return;
        const revision = MimoStore.voiceRevision;
        const cancel = new MimoCancel();
        prefetchCancels.set(segment.cachePath, cancel);
        const run = async (): Promise<void> => {
          backlog.count++;
          await takePrefetchSlot();
          try {
            if (generation !== this.generation || revision !== MimoStore.voiceRevision || cancel.cancelled) return;
            const pcm = await this.client.synthesize(key, segment.speech, segment.voice, segment.style,
              async (_pcm: ArrayBuffer): Promise<void> => {}, undefined, true, cancel, segment.speed);
            if (generation === this.generation && revision === MimoStore.voiceRevision && !cancel.cancelled) {
              await this.writeAudio(segment.cachePath, pcm, audioDir);
            }
          } catch (error) {
            // 轮到这一段时再请求一次（被限流时客户端已经等过一轮冷却）。另发的那次先回来而取消的不算失败。
            if (!cancel.cancelled) console.warn(`[TTS] mimo prefetch failed: chars=${segment.speech.length},${(error as Error).message}`);
          } finally {
            backlog.count--;
            givePrefetchSlot();
          }
        };
        const task = run();
        prefetches.set(segment.cachePath, task);
      };

      let index = 0;
      while (index < units.length) {
        await this.ready(generation);
        // 上一段的数据一被输出取走就接着写下一段，不等它放完（高亮、翻页仍按实际播放到的位置触发）：
        // - 熄屏后输出走 offload 通道，一次收下十来秒；等放完的这段时间应用一个字节也写不出，系统按无声判定
        //   让流待机，下一段再要现合成就会冻结进程，要到解锁回到应用才接着读。
        // - 等放完再写，每段之间还会多出约 0.4 秒空白（等放完 + 输出重新起步）。
        // 代价是声音设置的修改要晚一段（熄屏时约十秒）才生效。
        if (pendingPlayback.length > 0) await Promise.all(pendingPlayback.splice(0));
        await this.ready(generation);
        const settings = MimoStore.load();
        const multi = castOn || (settings.multi && !preview);
        let limit = units.length;
        if (multi) {
          const start = MimoPolicy.batchStart(index);
          if (!analyzed.has(start)) {
            AppStorage.setOrCreate('mimoReadingStatus', '正在识别人物…');
            // 识别没跟上播放（分析接口慢、被限流）：前面的语音放完后垫静音，等识别完、这段出声。
            let waitingAnalysis = true;
            if (!firstAudio || continuing) {
              this.fillSilenceWhenDrained(generation, (): boolean => waitingAnalysis, 'role analysis');
            }
            try { await startAnalysis(start); } finally { waitingAnalysis = false; }
            await this.ready(generation);
          }
          const next = MimoPolicy.batchEnd(start, units.length);
          if (next < units.length) startAnalysis(next);
          limit = analyzedEnd(index);
        }
        if (!/[\p{L}\p{N}]/u.test(units[index].text)) { index++; continue; }
        if (voiceRevision !== MimoStore.voiceRevision) {
          voiceLibrary = MimoStore.library(); voiceRevision = MimoStore.voiceRevision;
        }
        const cast = MimoStore.cast(options.book);
        if (castOn) {
          const blocker = CastVoiceStore.blocker(cast);
          if (blocker) throw new Error(blocker);
          // 配角第一次出场时从方案的配角组里取一个音色并记进档案，之后各章都用它。
          let assigned = false;
          for (const role of cast.roles) {
            if (CastVoiceStore.voiceFor(role, cast).changed) assigned = true;
          }
          if (assigned) MimoStore.saveCast(options.book, cast, options.bookName || '');
        }
        const revision = MimoStore.voiceRevision;
        const segment = this.segment(units, index, limit, options, cast, multi, voiceLibrary, settings.namespace, audioDir, castOn);
        const spoken = castOn ? speak(segment.unit.text) : segment.speech;
        if (!/[\p{L}\p{N}]/u.test(spoken)) { index = segment.last + 1; continue; }
        let ahead = segment.last + 1;
        if (castOn) {
          // 提前合成。离线音色最多提前 CAST_LOCAL_AHEAD 段，并按模型排在一起——离线引擎一次只加载一个模型，
          // 旁白和人物用了不同模型时不必每句都重新加载。自定义音色至少提前两段，再往后提前到“后面约
          // CAST_HTTP_AHEAD_SECONDS 秒的内容已经在路上”为止：有的接口合成只比实时快一点，只提前两段会追不上。
          const queueRefs: CastVoiceRef[] = [segment.ref];
          const queueTexts: string[] = [spoken];
          for (let count = 0; count < MimoReadingSession.CAST_LOCAL_AHEAD && ahead < limit; count++) {
            while (ahead < limit && !/[\p{L}\p{N}]/u.test(units[ahead].text)) ahead++;
            if (ahead >= limit) break;
            const upcoming = this.segment(units, ahead, limit, options, cast, multi, voiceLibrary, settings.namespace, audioDir, castOn);
            queueRefs.push(upcoming.ref);
            queueTexts.push(speak(upcoming.unit.text));
            ahead = upcoming.last + 1;
          }
          // 失败的这次不留在缓存里，轮到它时会再合成一次并把错误报出来。
          const submit = (position: number): void => {
            if (!/[\p{L}\p{N}]/u.test(queueTexts[position]) || !CastVoicePolicy.key(queueRefs[position])) return;
            for (const piece of this.castPieces(queueRefs[position], queueTexts[position])) {
              this.castAudio(queueRefs[position], piece, castSpeed, generation).catch((): void => {});
            }
          };
          const groups = queueRefs.map((ref: CastVoiceRef): string => CastVoiceStore.modelGroup(ref));
          for (const position of CastVoicePolicy.synthesisOrder(groups)) submit(position);
          let aheadSeconds = 0;
          for (let position = 0; position < queueRefs.length; position++) {
            if (!groups[position] && (position < 3 || aheadSeconds < MimoReadingSession.CAST_HTTP_AHEAD_SECONDS)) submit(position);
            // 粗略按每个字 0.22 秒估这一段的时长。
            if (position > 0) aheadSeconds += queueTexts[position].length * 0.22;
          }
        } else {
          // 按时长提前合成（MimoPolicy.aheadEnough）：至少两段，凑够约 40 秒的内容为止。
          let aheadSeconds = 0;
          const limited = MimoClient.recentlyLimited();
          for (let count = 0; !MimoPolicy.aheadEnough(count, aheadSeconds, limited) && ahead < limit; count++) {
            while (ahead < limit && !/[\p{L}\p{N}]/u.test(units[ahead].text)) ahead++;
            if (ahead >= limit) break;
            const upcoming = this.segment(units, ahead, limit, options, cast, multi, voiceLibrary, settings.namespace, audioDir, castOn);
            prefetch(upcoming);
            aheadSeconds += upcoming.speech.length * 0.22 / Math.max(0.5, options.speed || 1);
            ahead = upcoming.last + 1;
          }
        }
        // 本章剩下的段都已送去合成：通知调用方准备下一章。
        if (!tailQueued && !preview && ahead >= units.length) {
          tailQueued = true;
          if (options.onTailQueued) options.onTailQueued();
        }

        let focused = false;
        let playback: Promise<void> = Promise.resolve();
        let playbackError: Error | null = null;
        let carry = new Uint8Array(0);
        // 这一段在输出时间线上从哪一帧开始、一共多少帧：收完后给跨页的部分补提示点。
        let segmentStartFrame = -1;
        let segmentFrames = 0;
        const addPageCues = (): void => {
          if (preview || !options.pageCues || segmentStartFrame < 0 || segmentFrames <= 0 ||
            generation !== this.generation) return;
          for (const cue of options.pageCues(segment.unit, segment.first)) {
            this.player.addPlaybackMark(segmentStartFrame + Math.round(segmentFrames * Math.max(0, Math.min(1, cue.ratio))),
              cue.callback);
          }
        };
        const focus = (): void => {
          if (generation !== this.generation) return;
          if (firstAudio) { firstAudio = false; options.onAudio(); }
          AppStorage.setOrCreate('mimoCurrentRole', segment.role.name + ' · ' + (segment.presetName || segment.voice));
          if (!preview) {
            AppStorage.setOrCreate('mimoCurrentText', segment.unit.text);
            AppStorage.setOrCreate('mimoCorrectionKey', segment.keys.join(','));
            AppStorage.setOrCreate('mimoCurrentRoleId', segment.role.id);
          }
          AppStorage.setOrCreate('mimoReadingStatus', '');
          options.onFocus(segment.unit, segment.first);
        };
        const receive = async (buffer: ArrayBuffer): Promise<void> => {
          if (!this.live(generation)) throw new Error('MiMo 朗读已停止');
          if (!focused && revision !== MimoStore.voiceRevision) throw new Error('MiMo 声音配置已更新');
          if (playbackError) throw playbackError;
          const merged = new Uint8Array(carry.length + buffer.byteLength);
          merged.set(carry); merged.set(new Uint8Array(buffer), carry.length);
          const aligned = merged.length - merged.length % 2;
          carry = merged.slice(aligned);
          if (!aligned) return;
          const write = focused ? this.player.write(merged.buffer.slice(0, aligned), 24000) :
            this.player.writeSegment(merged.buffer.slice(0, aligned), 24000, focus);
          if (!focused) segmentStartFrame = this.player.queuedFrameCount() - aligned / 2;
          segmentFrames += aligned / 2;
          focused = true;
          playback = Promise.all([playback, write]).then((): void => {});
          playback.catch((error: Error): void => {
            playbackError = error;
            if (generation === this.generation) this.client.stop();
          });
        };
        AppStorage.setOrCreate('mimoReadingStatus', firstAudio ? '正在生成语音…' : '');
        if (castOn) {
          const pieces = this.castPieces(segment.ref, spoken);
          let restart = false;
          for (let part = 0; part < pieces.length; part++) {
            let pcm: ArrayBuffer;
            // 自定义音色接口慢、离线模型切换时，这一段（或这一小段）可能还没合成好：放完前面的再垫静音。
            let waitingPiece = true;
            if (part > 0 || !firstAudio || continuing) {
              this.fillSilenceWhenDrained(generation, (): boolean => waitingPiece, 'cast synthesis');
            }
            try { pcm = await this.castAudio(segment.ref, pieces[part], castSpeed, generation); } catch (error) {
              waitingPiece = false;
              await this.ready(generation);
              // 这个音色已被记为不可用：重新走一遍分配，改由方案里别的音色（或旁白）来读这一段。
              // 只在这一段还没出声时这样做；已经放了前半句就照实报错，不换个声音把后半句接上。
              if (part === 0 && error instanceof CastUnsupportedVoiceError) { restart = true; break; }
              throw error as Error;
            }
            waitingPiece = false;
            await this.ready(generation);
            // 合成期间人物档案变过（后台又认出了新人物、换了音色、纠正了说话人）：这段按新的档案重新走一遍。
            // 合成好的音频还留在 castPending 里，音色没变的话下一轮直接拿来用，不会再合成一次。
            if (part === 0 && revision !== MimoStore.voiceRevision) { restart = true; break; }
            this.castPending.delete(CastVoicePolicy.key(segment.ref) + '|' + castSpeed + '|' + pieces[part]);
            await receive(pcm);
            if (playbackError) throw playbackError as Error;
          }
          if (restart) continue;
          addPageCues();
          pendingPlayback.push(playback);
          index = segment.last + 1;
          continue;
        }
        // A request already under way for this segment beats starting a second one.
        const pending = prefetches.get(segment.cachePath);
        // 这段还没合成好、输出里已经有上一段（或上一章结尾）：放完后垫静音到这段出声。
        let waitingAudio = true;
        // 等这段合成期间（被限流冷却、服务器慢），面板上说明在等什么，不让人以为卡住了；出声时 focus 会清掉。
        const stopWatch = this.watchWaiting(generation, (): boolean => waitingAudio && !focused);
        if ((!firstAudio || continuing) && (pending !== undefined || !this.hasAudio(segment.cachePath))) {
          this.fillSilenceWhenDrained(generation, (): boolean => waitingAudio && !focused, 'synthesis');
        }
        try {
          let raced: ArrayBuffer | null = null;
          if (pending) {
            // 提前合成迟迟没回来（服务器忙，或还排在下一章的准备后面）：另发一次，谁先回来用谁。
            const prefetchCancel = prefetchCancels.get(segment.cachePath);
            const settled = await this.prefetchArrives(pending, prefetchCancel, segment.speech.length);
            if (!settled) {
              raced = await this.outrunPrefetch(key, segment, pending, prefetchCancel, audioDir, generation, revision);
            }
            await this.ready(generation);
          }
          if (revision !== MimoStore.voiceRevision) continue;
          const cached = raced || this.readAudio(segment.cachePath);
          if (cached) {
            await receive(cached);
            if (!this.audioPlausible(segment, cached)) {
              try { fs.unlinkSync(segment.cachePath); } catch (_) {}
            }
          } else {
            try {
              const pcm = await this.client.synthesize(key, segment.speech, segment.voice, segment.style, receive,
                undefined, false, undefined, segment.speed);
              await this.ready(generation);
              if (this.audioPlausible(segment, pcm)) {
                // 写缓存失败不影响这一段已经播出去的声音。
                await this.writeAudio(segment.cachePath, pcm, audioDir).catch((): void => {});
              }
            } catch (error) {
              // A settings edit before the first audible buffer must not play a stale request or skip text.
              if (!focused && generation === this.generation && revision !== MimoStore.voiceRevision) continue;
              throw error as Error;
            }
          }
        } finally {
          waitingAudio = false;
          stopWatch();
        }
        if (carry.length) throw new Error('MiMo 音频采样不完整');
        if (playbackError) throw playbackError as Error;
        addPageCues();
        pendingPlayback.push(playback);
        index = segment.last + 1;
      }
      await Promise.all(pendingPlayback);
      if (options.keepOutputOnFinish === true && !preview && generation === this.generation) {
        // 本章语音已全部写进输出：不等放完就结束，下一章接着写。熄屏后输出走 offload 通道，一次收下十来秒，
        // 等放完这段时间应用写不出数据，系统按无声判定并冻结进程。下一章的语音到之前垫静音，流里一直有数据。
        this.queuedTail = true;
        this.player.startGapFill();
        console.info(`[TTS] mimo chapter audio fully queued, handing off before playback drains: ${this.player.debugState()}`);
      } else {
        await this.player.drain();
      }
      await this.ready(generation);
    } catch (error) {
      if (generation === this.generation) { this.client.stop(); this.player.stop(); }
      throw error as Error;
    } finally {
      MimoStore.onCredentialsChanged = MimoStore.onCredentialsChanged.filter((item: () => void): boolean => item !== cancel);
      if (generation === this.generation) {
        this.active = false;
        AppStorage.setOrCreate('mimoReadingStatus', '');
        AppStorage.setOrCreate('mimoReadingActive', false);
      }
    }
  }
}
