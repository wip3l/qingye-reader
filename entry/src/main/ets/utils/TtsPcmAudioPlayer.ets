import { audio } from '@kit.AudioKit';
import deviceInfo from '@ohos.deviceInfo';
import { TtsAudioSession, TtsAudioSessionHintListener } from './TtsAudioSession';
import { PlaybackLoudnessGain } from './PlaybackLoudnessGain';
import { PcmOutput, PcmOutputHandlers } from './PcmOutput';
import { sleepMs } from '@legado/sourceengine';

interface PcmPlaybackMark {
  frame: number;
  callback: () => void;
}

interface PendingPcmWrite {
  id: number;
  data: Uint8Array;
  offset: number;
  generation: number;
  resolve: () => void;
  /** 线程输出时已经发给了哪个输出；换输出后要重发。 */
  forwardedTo?: PcmOutput | null;
}

export interface PcmPlaybackCue {
  frameOffset: number;
  callback: () => void;
}

/** 按这一段音频的播放比例（0～1）放的提示点：音频长度要到播放时才知道的场合用（句中翻页）。 */
export interface AudioRatioCue {
  ratio: number;
  callback: () => void;
}

export class TtsPcmAudioPlayer {
  private static readonly CLOCK_FALLBACK_DRAIN_GRACE_MS: number = 80;
  private static readonly TIMESTAMP_TAIL_DRAIN_GRACE_MS: number = 100;
  private static readonly RENDERER_DRAIN_MAX_WAIT_MS: number = 120;
  private static readonly GAP_FILL_LEAD_MS: number = 200;
  private static readonly GAP_FILL_MAX_MS: number = 15000;
  /**
   * 垫的“静音”用听不见的最小采样值，不用 0。系统按每 20 ms 数据的第一个采样是不是 0 认静音：一条流从第一次
   * 写 0 起满 60 秒、中间没写过非 0 数据，就上报静音播放，之后再垫也算无声，熄屏时进程照样被冻结。MP3 音色的
   * 语音走 AVPlayer，这条流只写过垫的数据，全写 0 的话朗读一分钟后就垫不住了。
   */
  private static readonly GAP_FILL_SAMPLE: number = 1;
  // 本机渲染器调 setSpeed 失败过：之后自定义音色改回本地时间伸缩（见 HttpTtsReader.synthesize）。
  private static speedUnsupported: boolean = false;
  /**
   * 渲染器倍速（AudioRenderer.setSpeed，系统做时间伸缩，不变调）。时间线、提示点都按写入的原始帧算：
   * 倍速不是 1 时播放进度按“墙钟 × 倍速”推算，不用渲染器帧位置——系统变速后帧位置按哪一侧计数没有文档保证。
   */
  private speed: number = 1;
  private gapFillTimerId: number = -1;
  private gapFillStartedAt: number = 0;
  private gapFillFrames: number = 0;
  /** 垫静音期间系统缓冲凑整补的帧。每秒约二十次，只在停的时候记一行，不刷日志。 */
  private gapFillPaddedFrames: number = 0;
  private gapFillUntil: number = 0;
  private readonly audioSessionOwner: string = `tts_pcm_${Date.now()}_${Math.random()}`;
  private renderer: PcmOutput | null = null;
  private currentSampleRate: audio.AudioSamplingRate = audio.AudioSamplingRate.SAMPLE_RATE_16000;
  private playGeneration: number = 0;
  private writeChain: Promise<void> = Promise.resolve();
  private queuedFrames: number = 0;
  private queuedContentEndFrame: number = 0;
  private queuedSampleRate: number = 0;
  private playbackMarks: PcmPlaybackMark[] = [];
  private timelineBaseFrame: number = 0;
  private timelineStartedAt: number = 0;
  private timelineTimerId: number = -1;
  private lastReachedFrame: number = 0;
  private rendererFrameOrigin: number = -1;
  private rendererLogicalFrameOrigin: number = 0;
  private timestampFailureLogged: boolean = false;
  private progressMode: string = 'CLOCK_FALLBACK';
  private rendererStartPromise: Promise<void> | null = null;
  private nextWriteId: number = 1;
  private readonly outputHandlers: PcmOutputHandlers = {
    pull: (_output: PcmOutput, buffer: ArrayBuffer): audio.AudioDataCallbackResult =>
      this.handleRendererWriteData(buffer),
    consumed: (output: PcmOutput, writeIds: number[], paddingFrames: number): void =>
      this.handleThreadedConsumed(output, writeIds, paddingFrames),
    interrupt: (output: PcmOutput, hint: audio.InterruptHint, force: audio.InterruptForceType): void =>
      this.handleInterruptHint(output, hint, force, 'stream'),
    failed: (output: PcmOutput): void => {
      this.replaceFailedOutput(output);
    }
  };
  private pendingWrites: PendingPcmWrite[] = [];
  private pendingWriteBytes: number = 0;
  private paused: boolean = false;
  private systemInterrupted: boolean = false;
  private interruptResumeAllowed: boolean = false;
  private interruptRevision: number = 0;
  private interruptResumeRevision: number = -1;
  private interruptPausePromise: Promise<void> = Promise.resolve();
  private systemDucked: boolean = false;
  private resumeWaiters: Array<() => void> = [];
  private playbackWaiters: Array<() => void> = [];
  // 会话级焦点通知没有流对象：按当前渲染器、强制打断处理（系统已替应用暂停或停止了流）。
  private readonly sessionHintListener: TtsAudioSessionHintListener = (hint: audio.InterruptHint): void => {
    const renderer = this.renderer;
    if (renderer) this.handleInterruptHint(renderer, hint, audio.InterruptForceType.INTERRUPT_FORCE, 'session');
  };

  async play(data: ArrayBuffer, sampleRate: number): Promise<void> {
    await this.write(data, sampleRate);
    await this.drain();
  }

  static speedSupported(): boolean {
    return !TtsPcmAudioPlayer.speedUnsupported;
  }

  /**
   * 设渲染器倍速，播放中途也可以改：已写进去还没放的部分按新倍速放。1 倍时从不调用系统变速，原样直通。
   * 改之前先把已经放过的帧按旧倍速记进时间线，之后从当前位置按新倍速接着推算。
   */
  setSpeed(speed: number): void {
    const next = TtsPcmAudioPlayer.speedUnsupported ? 1 : Math.max(0.25, Math.min(4, speed || 1));
    if (Math.abs(next - this.speed) < 0.001) return;
    this.rebaseTimelineForSpeedChange();
    const previous = this.speed;
    this.speed = next;
    console.info(`[TTS] pcm speed: ${previous} -> ${next}`);
    const renderer = this.renderer;
    if (renderer) this.applyRendererSpeed(renderer);
  }

  private applyRendererSpeed(renderer: PcmOutput): void {
    const speed = this.speed;
    renderer.setSpeed(speed).catch((error: Error) => {
      if (renderer !== this.renderer || renderer.state === audio.AudioState.STATE_RELEASED ||
        Math.abs(speed - 1) < 0.001) {
        return;
      }
      TtsPcmAudioPlayer.speedUnsupported = true;
      console.warn(`[TTS] pcm renderer setSpeed(${speed}) unsupported, falling back to local time stretch:`, error);
      if (Math.abs(this.speed - speed) < 0.001) {
        this.rebaseTimelineForSpeedChange();
        this.speed = 1;
      }
    });
  }

  private rebaseTimelineForSpeedChange(): void {
    const generation = this.playGeneration;
    const clockRunning = this.timelineStartedAt > 0;
    this.updatePlaybackTimeline(generation);
    if (clockRunning && this.timelineStartedAt > 0) {
      this.timelineBaseFrame = this.lastReachedFrame;
      this.timelineStartedAt = Date.now();
    }
    // 回到 1 倍时帧位置重新对齐到这里。
    this.rendererFrameOrigin = -1;
    this.rendererLogicalFrameOrigin = this.lastReachedFrame;
  }

  write(data: ArrayBuffer, sampleRate: number): Promise<void> {
    this.stopGapFill();
    return this.enqueueWrite(data, sampleRate);
  }

  /**
   * 章与章之间下一章的语音还没写来时，按实时速度往流里垫静音（最多领先 GAP_FILL_LEAD_MS）。
   *
   * 不走 offload 的通道（普通蓝牙耳机等）只预收零点几秒数据；流里一断数据，音频服务约 1 秒后把它转入
   * 待机，系统随即判定应用“全部静音”（standby、all session mute），再过几秒就冻结进程，下一章要等解锁。
   * 静音按帧计入时间线，下一章的提示点照常对齐；写入真正的语音、停止、暂停或 drain 时自动停，最多垫 maxMs。
   */
  startGapFill(maxMs: number = TtsPcmAudioPlayer.GAP_FILL_MAX_MS): void {
    if (!this.renderer || this.paused || this.systemInterrupted) return;
    this.gapFillUntil = Date.now() + Math.max(0, maxMs);
    if (this.gapFillTimerId >= 0) return;
    this.gapFillStartedAt = Date.now();
    this.gapFillFrames = 0;
    this.gapFillPaddedFrames = 0;
    this.gapFillTimerId = setInterval((): void => this.tickGapFill(), 50);
    this.tickGapFill();
  }

  stopGapFill(): void {
    if (this.gapFillTimerId < 0) return;
    clearInterval(this.gapFillTimerId);
    this.gapFillTimerId = -1;
    console.info(`[TTS] pcm gap fill stopped: frames=${this.gapFillFrames},padded=${this.gapFillPaddedFrames}`);
  }

  private tickGapFill(): void {
    if (!this.renderer || this.paused || this.systemInterrupted || Date.now() > this.gapFillUntil) {
      this.stopGapFill();
      return;
    }
    const sampleRate = Math.max(1, this.queuedSampleRate || Number(this.currentSampleRate) || 16000);
    // 变速时渲染器按倍速取数，垫的静音也要按倍速多垫，才能保持领先。
    const dueFrames = Math.round((Date.now() - this.gapFillStartedAt + TtsPcmAudioPlayer.GAP_FILL_LEAD_MS) *
      sampleRate * this.speed / 1000);
    const frames = Math.min(dueFrames - this.gapFillFrames, Math.round(sampleRate * 0.3));
    if (frames < Math.round(sampleRate * 0.02)) return;
    this.gapFillFrames += frames;
    const filler = new Int16Array(frames).fill(TtsPcmAudioPlayer.GAP_FILL_SAMPLE);
    this.enqueueWrite(filler.buffer as ArrayBuffer, sampleRate, undefined, true).catch((): void => {});
  }

  /**
   * 只启动渲染器、不写数据，让本应用一直有一条运行中的有声书音频流，直到 stop()。
   * 没有数据时 writeData 返回 INVALID，渲染器保持 RUNNING，播放时间线也不会越过已写入的帧。
   * 自定义音色的非 PCM 音频走 AVPlayer，句与句之间播放器复位、音频流断开；后台时系统把这当成
   * 播放结束，取消音频长时任务并挂起应用（熄屏几分钟后停住，回到前台才接着读）。这条流撑住那段间隙。
   */
  async keepOutputRunning(): Promise<void> {
    if (this.paused || this.systemInterrupted) return;
    const renderer = this.renderer;
    if (renderer && renderer.state === audio.AudioState.STATE_RUNNING) return;
    const sampleRate = renderer ? Number(this.currentSampleRate) : (this.queuedSampleRate || 16000);
    await this.ensureRendererStarted(sampleRate, this.playGeneration);
  }

  writeSegment(data: ArrayBuffer, sampleRate: number, onPlaybackStart: () => void): Promise<void> {
    this.stopGapFill();
    return this.enqueueWrite(data, sampleRate, [{
      frameOffset: 0,
      callback: onPlaybackStart
    }]);
  }

  writeTimedSegment(data: ArrayBuffer, sampleRate: number, cues: PcmPlaybackCue[]): Promise<void> {
    this.stopGapFill();
    return this.enqueueWrite(data, sampleRate, cues);
  }

  /** filler：垫的静音，计入时间线但不算正文结尾（drain 不等它）。 */
  private enqueueWrite(data: ArrayBuffer, sampleRate: number,
    cues?: PcmPlaybackCue[], filler: boolean = false): Promise<void> {
    if (!data || data.byteLength === 0) {
      return this.writeChain;
    }
    const normalizedSampleRate = Math.max(1, Math.round(sampleRate || 16000));
    if (this.queuedSampleRate > 0 && this.queuedSampleRate !== normalizedSampleRate) {
      console.info(`[TTS] pcm sample rate changed: ${this.queuedSampleRate} -> ${normalizedSampleRate}`);
      this.stop();
    }
    const audioData = data.slice(0);
    const generation = this.playGeneration;
    if (this.queuedSampleRate === 0) {
      this.queuedSampleRate = normalizedSampleRate;
    }
    const startFrame = this.queuedFrames;
    const segmentFrames = Math.floor(audioData.byteLength / 2);
    this.queuedFrames += segmentFrames;
    if (!filler) this.queuedContentEndFrame = this.queuedFrames;
    if (cues && cues.length > 0) {
      const sortedCues = cues.slice().sort((left: PcmPlaybackCue, right: PcmPlaybackCue) =>
        left.frameOffset - right.frameOffset);
      for (const cue of sortedCues) {
        const frameOffset = Math.max(0, Math.min(
          Math.max(0, segmentFrames - 1),
          Math.round(cue.frameOffset)
        ));
        this.queuePlaybackMark(startFrame + frameOffset, cue.callback);
      }
    }
    let resolveWrite: () => void = () => {
    };
    const consumedPromise = new Promise<void>((resolve: () => void) => {
      resolveWrite = resolve;
    });
    const pendingWrite: PendingPcmWrite = {
      id: this.nextWriteId++,
      data: new Uint8Array(audioData),
      offset: 0,
      generation: generation,
      resolve: resolveWrite,
      forwardedTo: null
    };
    this.pendingWrites.push(pendingWrite);
    this.pendingWriteBytes += audioData.byteLength;
    this.forwardPendingWrites();
    const completionPromise = this.ensureRendererStarted(normalizedSampleRate, generation)
      .then(() => consumedPromise)
      .catch((error: Error) => {
        this.discardPendingWrite(pendingWrite);
        console.warn('[TTS] write pcm audio failed:', error);
        // Do not convert an output failure into a successful consumed segment. System/custom TTS queues use this
        // promise as the proof that a paragraph entered AudioRenderer; swallowing it made the queue drain and
        // report chapter completion even though the final paragraphs had never been played.
        throw error;
      });
    const previousWrites = this.writeChain;
    this.writeChain = Promise.all([
      previousWrites.catch((_error: Error) => {
      }),
      completionPromise
    ]).then(() => {
    });
    return completionPromise;
  }

  /** 时间线上已经排进去的帧数：下一次写入从这一帧开始。 */
  queuedFrameCount(): number {
    return this.queuedFrames;
  }

  /** 已经写进去的语音还要放多少毫秒（不算垫的静音）；都放完了为 0。 */
  remainingContentMs(): number {
    const sampleRate = Math.max(1, this.queuedSampleRate || Number(this.currentSampleRate) || 16000);
    return Math.max(0, this.queuedContentEndFrame - this.lastReachedFrame) * 1000 / sampleRate / Math.max(0.1, this.speed);
  }

  /**
   * 给已经写进去的音频事后补一个提示点（流式合成的一段要收完才知道多长）。补的时候已经放过这一帧
   * 就马上触发。
   */
  addPlaybackMark(frame: number, callback: () => void): void {
    const target = Math.max(0, Math.round(frame));
    let index = this.playbackMarks.length;
    while (index > 0 && this.playbackMarks[index - 1].frame > target) index--;
    this.playbackMarks.splice(index, 0, { frame: target, callback });
    this.dispatchDuePlaybackMarks(this.playGeneration);
  }

  private queuePlaybackMark(frame: number, callback: () => void): void {
    const last = this.playbackMarks.length > 0 ?
      this.playbackMarks[this.playbackMarks.length - 1] : undefined;
    if (last && last.frame === frame) {
      const previousCallback = last.callback;
      last.callback = () => {
        previousCallback();
        callback();
      };
      return;
    }
    this.playbackMarks.push({ frame, callback });
  }

  /** Wait for the audible boundary without draining/restarting the renderer between TTS segments. */
  async waitForSegmentEnd(): Promise<void> {
    const generation = this.playGeneration;
    await this.writeChain;
    await this.waitUntilResumed();
    const renderer = this.renderer;
    if (!renderer || generation !== this.playGeneration) return;
    await this.waitUntilPlaybackFrameReached(this.queuedContentEndFrame, renderer, generation);
  }

  async drain(): Promise<void> {
    this.stopGapFill();
    await this.writeChain;
    await this.waitUntilResumed();
    const renderer = this.renderer;
    const generation = this.playGeneration;
    // writeData requires a complete platform buffer, so the final callback can
    // contain zero padding after the last real PCM frame. Some devices do not
    // advance their rendered-frame timestamp through those transport-only
    // frames. Waiting for queuedFrames therefore leaves chapter completion
    // blocked even though every audible sample has already played.
    const targetFrame = this.queuedContentEndFrame;
    console.info(`[TTS] pcm drain waiting: contentEnd=${targetFrame},transportEnd=${this.queuedFrames}`);
    if (!renderer || generation !== this.playGeneration) {
      return;
    }
    while (generation === this.playGeneration && this.renderer === renderer) {
      if (!await this.waitUntilRendererRunning(renderer, generation)) {
        return;
      }
      // Wait for the playback timeline before asking AudioRenderer to drain.
      // Some devices leave drain() pending (or move the renderer out of RUNNING)
      // while writeData keeps returning INVALID after the final PCM buffer. The
      // old drain-first order therefore never completed the chapter handoff.
      if (!await this.waitUntilPlaybackFrameReached(targetFrame, renderer, generation)) {
        return;
      }
      if (this.progressMode === 'CLOCK_FALLBACK') {
        // Older devices lack a rendered-frame timestamp. The final writeData
        // block is already zero-padded, so only a short route-latency guard is
        // needed here; a longer fixed grace becomes audible at every chapter.
        await sleepMs(TtsPcmAudioPlayer.CLOCK_FALLBACK_DRAIN_GRACE_MS);
      }
      if (generation !== this.playGeneration || this.renderer !== renderer) {
        return;
      }
      await this.settleRendererDrain(renderer, generation);
      this.lastReachedFrame = Math.max(this.lastReachedFrame, targetFrame);
      this.dispatchDuePlaybackMarks(generation);
      this.pausePlaybackTimelineAt(targetFrame);
      console.info(`[TTS] pcm content playback complete: contentEnd=${targetFrame},transportEnd=${this.queuedFrames}`);
      return;
    }
  }

  private async settleRendererDrain(renderer: PcmOutput, generation: number): Promise<void> {
    let settled = false;
    let drainError: Error | null = null;
    renderer.drain()
      .then(() => {
        settled = true;
      })
      .catch((error: Error) => {
        drainError = error;
        settled = true;
      });
    const waitStepMs = 40;
    const maxAttempts = Math.ceil(TtsPcmAudioPlayer.RENDERER_DRAIN_MAX_WAIT_MS / waitStepMs);
    for (let attempt = 0; attempt < maxAttempts && !settled; attempt++) {
      if (generation !== this.playGeneration || this.renderer !== renderer) {
        return;
      }
      await sleepMs(waitStepMs);
    }
    if (drainError) {
      console.warn('[TTS] renderer drain failed after playback reached its final frame:', drainError);
    } else if (!settled) {
      // The application-level frame timeline has already reached targetFrame,
      // so a platform drain callback must not block onFinished/next chapter.
      console.warn('[TTS] renderer drain callback timed out after final frame; continue chapter handoff');
    }
  }

  private async waitUntilPlaybackFrameReached(targetFrame: number, renderer: PcmOutput,
    generation: number): Promise<boolean> {
    const sampleRate = Math.max(1, this.queuedSampleRate || Number(this.currentSampleRate) || 16000);
    let fallbackBaseFrame = this.lastReachedFrame;
    let fallbackStartedAt = Date.now();
    while (generation === this.playGeneration && this.renderer === renderer) {
      if (this.paused || this.systemInterrupted || renderer.state !== audio.AudioState.STATE_RUNNING) {
        if (!await this.waitUntilRendererRunning(renderer, generation)) {
          return false;
        }
        // Paused/interrupted time must never count as played audio.
        fallbackBaseFrame = this.lastReachedFrame;
        fallbackStartedAt = Date.now();
        continue;
      }
      this.updatePlaybackTimeline(generation);
      if (this.lastReachedFrame >= targetFrame) {
        return true;
      }
      const now = Date.now();
      if (this.lastReachedFrame > fallbackBaseFrame) {
        fallbackBaseFrame = this.lastReachedFrame;
        fallbackStartedAt = now;
      }
      // On some devices framePos stops at an underrun just before the real PCM
      // end while AudioRenderer remains RUNNING forever. Once all bytes have
      // been accepted, finish the small unreported tail with an active-playback
      // clock. Its duration still comes from the exact remaining PCM frames, so
      // this does not cut speech; the grace only absorbs output-route latency.
      const fallbackElapsedMs = Math.max(0,
        now - fallbackStartedAt - TtsPcmAudioPlayer.TIMESTAMP_TAIL_DRAIN_GRACE_MS);
      const fallbackFrame = fallbackBaseFrame + Math.floor(fallbackElapsedMs * sampleRate * this.speed / 1000);
      if (this.pendingWriteBytes === 0 && fallbackFrame >= targetFrame) {
        console.warn(`[TTS] pcm drain timestamp tail fallback: reached=${this.lastReachedFrame},` +
          `target=${targetFrame},elapsedMs=${now - fallbackStartedAt}`);
        this.lastReachedFrame = targetFrame;
        this.dispatchDuePlaybackMarks(generation);
        return true;
      }
      await sleepMs(40);
    }
    return false;
  }

  async pause(): Promise<void> {
    this.stopGapFill();
    this.interruptRevision++;
    this.interruptResumeAllowed = false;
    if (this.paused) {
      return;
    }
    this.paused = true;
    this.syncOutputHold();
    const renderer = this.renderer;
    const generation = this.playGeneration;
    if (!renderer || renderer.state !== audio.AudioState.STATE_RUNNING) {
      return;
    }
    this.updatePlaybackTimeline(generation);
    try {
      await renderer.pause();
    } catch (error) {
      console.warn('[TTS] pause pcm renderer failed:', error);
    }
    if (generation === this.playGeneration) {
      this.pausePlaybackTimelineAt(this.lastReachedFrame);
      this.rendererFrameOrigin = -1;
      this.rendererLogicalFrameOrigin = this.lastReachedFrame;
    }
  }

  async resume(): Promise<void> {
    if (!this.paused && !this.systemInterrupted) {
      return;
    }
    this.paused = false;
    this.systemInterrupted = false;
    this.interruptResumeAllowed = false;
    this.systemDucked = false;
    this.syncOutputHold();
    const revision = ++this.interruptRevision;
    await this.interruptPausePromise;
    if (revision !== this.interruptRevision || this.paused || this.systemInterrupted) return;
    const renderer = this.renderer;
    const generation = this.playGeneration;
    if (renderer && renderer.state !== audio.AudioState.STATE_RUNNING &&
      renderer.state !== audio.AudioState.STATE_RELEASED) {
      let rendererResumed = false;
      try {
        await TtsAudioSession.acquire(this.audioSessionOwner);
        if (renderer !== this.renderer || revision !== this.interruptRevision || this.paused ||
          this.systemInterrupted) return;
        await renderer.setVolume(1);
        if (renderer !== this.renderer || revision !== this.interruptRevision || this.paused ||
          this.systemInterrupted) return;
        await renderer.start();
        if (await this.pauseRendererIfInterrupted(renderer)) return;
        rendererResumed = true;
      } catch (error) {
        console.warn('[TTS] resume pcm renderer failed:', error);
      }
      if (generation === this.playGeneration && rendererResumed) {
        this.rendererFrameOrigin = -1;
        this.rendererLogicalFrameOrigin = this.lastReachedFrame;
        this.timelineBaseFrame = this.lastReachedFrame;
        this.timelineStartedAt = Date.now();
        this.updatePlaybackTimeline(generation);
        this.resolvePlaybackWaiters();
      }
    }
    this.resolveResumeWaiters();
    this.resolvePlaybackWaiters();
  }

  isPaused(): boolean {
    return this.paused;
  }

  stop(): void {
    this.stopGapFill();
    this.playGeneration++;
    this.interruptRevision++;
    this.interruptResumeAllowed = false;
    this.paused = false;
    this.systemInterrupted = false;
    this.systemDucked = false;
    this.resolveResumeWaiters();
    this.resolvePlaybackWaiters();
    TtsAudioSession.removeHintListener(this.sessionHintListener);
    TtsAudioSession.release(this.audioSessionOwner);
    this.writeChain = Promise.resolve();
    this.rendererStartPromise = null;
    this.resolvePendingWrites();
    const renderer = this.renderer;
    this.clearPlaybackTimeline(renderer);
    this.renderer = null;
    if (!renderer) {
      return;
    }
    this.releaseRenderer(renderer);
  }

  release(): void {
    this.stop();
  }

  debugState(): string {
    if (!this.renderer) {
      return `renderer=none,paused=${this.paused},interrupted=${this.systemInterrupted},ducked=${this.systemDucked},` +
        `queuedFrames=${this.queuedFrames},contentEnd=${this.queuedContentEndFrame},marks=${this.playbackMarks.length},` +
        `pendingBytes=${this.pendingWriteBytes},progress=${this.progressMode}`;
    }
    return `renderer=${this.audioStateName(this.renderer.state)},threaded=${this.renderer.threaded},` +
      `paused=${this.paused},` +
      `interrupted=${this.systemInterrupted},ducked=${this.systemDucked},sampleRate=${this.currentSampleRate},` +
      `generation=${this.playGeneration},queuedFrames=${this.queuedFrames},contentEnd=${this.queuedContentEndFrame},` +
      `marks=${this.playbackMarks.length},speed=${this.speed},` +
      `pendingBytes=${this.pendingWriteBytes},progress=${this.progressMode}`;
  }

  private async ensureRendererStarted(sampleRate: number, generation: number): Promise<void> {
    if (generation !== this.playGeneration) {
      return;
    }
    if (!this.rendererStartPromise) {
      const startPromise = this.startRenderer(sampleRate, generation);
      this.rendererStartPromise = startPromise;
      startPromise.then(() => {
        if (this.rendererStartPromise === startPromise) {
          this.rendererStartPromise = null;
        }
      }).catch((_error: Error) => {
        if (this.rendererStartPromise === startPromise) {
          this.rendererStartPromise = null;
        }
      });
    }
    await this.rendererStartPromise;
  }

  private async startRenderer(sampleRate: number, generation: number): Promise<void> {
    const renderer = await this.ensureRenderer(sampleRate);
    if (generation !== this.playGeneration) {
      await this.releaseStaleRenderer(renderer);
      return;
    }
    if (!this.paused && !this.systemInterrupted && renderer.state !== audio.AudioState.STATE_RUNNING) {
      await TtsAudioSession.acquire(this.audioSessionOwner);
      if (generation !== this.playGeneration) {
        TtsAudioSession.release(this.audioSessionOwner);
        await this.releaseStaleRenderer(renderer);
        return;
      }
      await renderer.setVolume(1);
      PlaybackLoudnessGain.markSupported(PlaybackLoudnessGain.TTS, true);
      if (!this.paused && !this.systemInterrupted && generation === this.playGeneration &&
        renderer === this.renderer) {
        await renderer.start();
        // 建渲染器时已设过；启动后再设一次，防止个别机型 start 时把倍速复位。
        if (Math.abs(this.speed - 1) >= 0.001) this.applyRendererSpeed(renderer);
        await this.pauseRendererIfInterrupted(renderer);
      }
    }
    if (generation !== this.playGeneration) {
      await this.releaseStaleRenderer(renderer);
      return;
    }
    if (!this.paused) {
      this.ensurePlaybackTimeline(sampleRate, generation);
      this.resolvePlaybackWaiters();
    }
  }

  private waitUntilRendererRunning(renderer: PcmOutput, generation: number): Promise<boolean> {
    if (generation !== this.playGeneration || this.renderer !== renderer) {
      return Promise.resolve(false);
    }
    if (!this.paused && !this.systemInterrupted && renderer.state === audio.AudioState.STATE_RUNNING) {
      return Promise.resolve(true);
    }
    return new Promise<boolean>((resolve: (value: boolean) => void) => {
      const check = (): void => {
        if (generation !== this.playGeneration || this.renderer !== renderer) {
          resolve(false);
          return;
        }
        if (!this.paused && !this.systemInterrupted && renderer.state === audio.AudioState.STATE_RUNNING) {
          resolve(true);
          return;
        }
        this.playbackWaiters.push(check);
      };
      this.playbackWaiters.push(check);
    });
  }

  private async pauseRendererIfInterrupted(renderer: PcmOutput): Promise<boolean> {
    if (renderer !== this.renderer) return true;
    if (!this.paused && !this.systemInterrupted) return false;
    if (renderer.state === audio.AudioState.STATE_RUNNING) await renderer.pause();
    return true;
  }

  private resolvePlaybackWaiters(): void {
    const waiters = this.playbackWaiters.splice(0, this.playbackWaiters.length);
    for (const resolve of waiters) {
      resolve();
    }
  }

  private waitUntilResumed(): Promise<void> {
    if (!this.paused) {
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void) => {
      this.resumeWaiters.push(resolve);
    });
  }

  private resolveResumeWaiters(): void {
    const waiters = this.resumeWaiters.splice(0, this.resumeWaiters.length);
    for (const resolve of waiters) {
      resolve();
    }
  }

  private async releaseStaleRenderer(renderer: PcmOutput): Promise<void> {
    if (this.renderer === renderer) {
      this.renderer = null;
    }
    await this.releaseRenderer(renderer);
  }

  private ensurePlaybackTimeline(sampleRate: number, generation: number): void {
    if (generation !== this.playGeneration) {
      return;
    }
    if (this.timelineStartedAt <= 0) {
      this.timelineBaseFrame = this.lastReachedFrame;
      this.timelineStartedAt = Date.now();
      console.info(`[TTS] pcm playback clock started: frame=${this.timelineBaseFrame},` +
        `sampleRate=${sampleRate}`);
    }
    this.updatePlaybackTimeline(generation);
  }

  private dispatchDuePlaybackMarks(generation: number): void {
    if (generation !== this.playGeneration) {
      return;
    }
    while (this.playbackMarks.length > 0 &&
      this.playbackMarks[0].frame <= this.lastReachedFrame) {
      const mark = this.playbackMarks.shift() as PcmPlaybackMark;
      console.info(`[TTS] pcm playback cue reached: frame=${mark.frame},rendered=${this.lastReachedFrame}`);
      this.invokePlaybackMark(mark, generation);
    }
  }

  private updatePlaybackTimeline(generation: number): void {
    if (generation !== this.playGeneration || this.timelineStartedAt <= 0) {
      return;
    }
    this.clearPlaybackTimelineTimer();
    const sampleRate = Math.max(1, this.queuedSampleRate || Number(this.currentSampleRate) || 16000);
    const elapsedMs = Math.max(0, Date.now() - this.timelineStartedAt);
    const clockFrame = this.timelineBaseFrame + Math.round(elapsedMs * sampleRate * this.speed / 1000);
    let reachedFrame = clockFrame;
    const renderer = this.renderer;
    if (!renderer || renderer.state !== audio.AudioState.STATE_RUNNING || this.paused || this.systemInterrupted) {
      this.pausePlaybackTimelineAt(this.lastReachedFrame);
      return;
    }
    if (Math.abs(this.speed - 1) >= 0.001) {
      // 变速时只用“墙钟 × 倍速”（见 speed 字段注释）；按旧设备的时钟模式处理，drain 也带上同样的余量。
      this.progressMode = 'CLOCK_FALLBACK';
    } else if (renderer && renderer.state === audio.AudioState.STATE_RUNNING) {
      try {
        const rendererFrame = renderer.framePosition();
        if (this.rendererFrameOrigin < 0) {
          this.rendererFrameOrigin = rendererFrame;
          this.rendererLogicalFrameOrigin = Math.max(this.lastReachedFrame, clockFrame);
          console.info(`[TTS] pcm frame timestamp started: rendererFrame=${rendererFrame},` +
            `logicalFrame=${this.rendererLogicalFrameOrigin},api=${deviceInfo.sdkApiVersion}`);
        }
        reachedFrame = this.rendererLogicalFrameOrigin +
          Math.max(0, rendererFrame - this.rendererFrameOrigin);
        this.progressMode = 'FRAME_TIMESTAMP';
        this.timestampFailureLogged = false;
        this.timelineBaseFrame = Math.max(this.lastReachedFrame, reachedFrame);
        this.timelineStartedAt = Date.now();
      } catch (error) {
        this.progressMode = 'CLOCK_FALLBACK';
        if (!this.timestampFailureLogged) {
          this.timestampFailureLogged = true;
          console.warn(`[TTS] frame timestamp unavailable, using clock fallback: ` +
            `api=${deviceInfo.sdkApiVersion}`, error);
        }
      }
    } else {
      this.progressMode = 'CLOCK_FALLBACK';
    }
    this.lastReachedFrame = Math.max(this.lastReachedFrame,
      Math.min(this.queuedFrames, reachedFrame));
    this.dispatchDuePlaybackMarks(generation);
    if (this.lastReachedFrame >= this.queuedFrames) {
      this.pausePlaybackTimelineAt(this.queuedFrames);
      return;
    }
    this.timelineTimerId = setTimeout(() => {
      this.timelineTimerId = -1;
      if (generation !== this.playGeneration) {
        return;
      }
      this.updatePlaybackTimeline(generation);
    }, 50);
  }

  private pausePlaybackTimelineAt(frame: number): void {
    this.clearPlaybackTimelineTimer();
    this.lastReachedFrame = Math.max(this.lastReachedFrame, frame);
    this.timelineBaseFrame = this.lastReachedFrame;
    this.timelineStartedAt = 0;
  }

  private invokePlaybackMark(mark: PcmPlaybackMark, generation: number): void {
    if (generation !== this.playGeneration) {
      return;
    }
    try {
      mark.callback();
    } catch (error) {
      console.warn('[TTS] pcm playback mark callback failed:', error);
    }
  }

  private clearPlaybackTimeline(renderer: PcmOutput | null): void {
    this.clearPlaybackTimelineTimer();
    this.queuedFrames = 0;
    this.queuedContentEndFrame = 0;
    this.queuedSampleRate = 0;
    this.playbackMarks = [];
    this.timelineBaseFrame = 0;
    this.timelineStartedAt = 0;
    this.lastReachedFrame = 0;
    this.rendererFrameOrigin = -1;
    this.rendererLogicalFrameOrigin = 0;
    this.timestampFailureLogged = false;
    this.progressMode = 'CLOCK_FALLBACK';
  }

  private clearPlaybackTimelineTimer(): void {
    if (this.timelineTimerId < 0) {
      return;
    }
    clearTimeout(this.timelineTimerId);
    this.timelineTimerId = -1;
  }

  private audioStateName(state: audio.AudioState): string {
    switch (state) {
      case audio.AudioState.STATE_RUNNING:
        return 'STATE_RUNNING';
      case audio.AudioState.STATE_STOPPED:
        return 'STATE_STOPPED';
      case audio.AudioState.STATE_RELEASED:
        return 'STATE_RELEASED';
      case audio.AudioState.STATE_PAUSED:
        return 'STATE_PAUSED';
      default:
        return `STATE_${state}`;
    }
  }

  private async ensureRenderer(sampleRate: number): Promise<PcmOutput> {
    const nextSampleRate = this.toAudioSampleRate(sampleRate);
    if (this.renderer && this.currentSampleRate === nextSampleRate &&
      this.renderer.state !== audio.AudioState.STATE_RELEASED &&
      this.renderer.state !== audio.AudioState.STATE_STOPPED) {
      return this.renderer;
    }
    const previousRenderer = this.renderer;
    this.renderer = null;
    if (previousRenderer) {
      await this.releaseRenderer(previousRenderer);
    }
    this.currentSampleRate = nextSampleRate;
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: nextSampleRate,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
        channelLayout: audio.AudioChannelLayout.CH_LAYOUT_MONO
      },
      rendererInfo: {
        content: audio.ContentType.CONTENT_TYPE_SPEECH,
        usage: audio.StreamUsage.STREAM_USAGE_AUDIOBOOK,
        rendererFlags: 0
      }
    };
    // 优先在输出线程里建渲染器：取数回调不经过主线程，界面卡顿时不断音（见 PcmOutput）。
    const renderer = await PcmOutput.create(options, this.outputHandlers);
    this.renderer = renderer;
    if (Math.abs(this.speed - 1) >= 0.001) this.applyRendererSpeed(renderer);
    this.syncOutputHold();
    this.forwardPendingWrites();
    TtsAudioSession.addHintListener(this.sessionHintListener);
    PlaybackLoudnessGain.trackRenderer(renderer);
    console.info(`[TTS] audio renderer created: ${this.debugState()}`);
    return renderer;
  }

  private async releaseRenderer(renderer: PcmOutput): Promise<void> {
    PlaybackLoudnessGain.untrackRenderer(renderer);
    await renderer.shutdown();
  }

  /** 线程输出：待写数据整段提前发给输出线程（发副本，换输出时还能重发）；过期的一代直接作废。 */
  private forwardPendingWrites(): void {
    const renderer = this.renderer;
    if (!renderer || !renderer.threaded) return;
    for (const pending of this.pendingWrites.slice()) {
      if (pending.forwardedTo === renderer) continue;
      if (pending.generation !== this.playGeneration) {
        this.discardPendingWrite(pending);
        continue;
      }
      const remaining = pending.data.subarray(pending.offset);
      if (remaining.length === 0) continue;
      pending.forwardedTo = renderer;
      const copy = new ArrayBuffer(remaining.length);
      new Uint8Array(copy).set(remaining);
      renderer.send(pending.id, copy);
    }
  }

  /** 线程输出整段写完：与直连时 handleRendererWriteData 里写完一段的处理相同。 */
  private handleThreadedConsumed(output: PcmOutput, writeIds: number[], paddingFrames: number): void {
    if (output !== this.renderer) return;
    for (const id of writeIds) {
      const index = this.pendingWrites.findIndex((pending: PendingPcmWrite) => pending.id === id);
      if (index < 0) continue;
      const pending = this.pendingWrites[index];
      this.pendingWrites.splice(index, 1);
      this.pendingWriteBytes = Math.max(0, this.pendingWriteBytes - (pending.data.length - pending.offset));
      pending.offset = pending.data.length;
      pending.resolve();
    }
    if (paddingFrames > 0) {
      this.notePadding(paddingFrames);
    }
  }

  private notePadding(frames: number): void {
    this.queuedFrames += frames;
    if (this.gapFillTimerId >= 0) this.gapFillPaddedFrames += frames;
    else console.info(`[TTS] pcm write tail padded: frames=${frames}`);
  }

  /** 输出线程不可用：换成主线程直连的渲染器，还没写完的数据从头接上。 */
  private async replaceFailedOutput(output: PcmOutput): Promise<void> {
    if (output !== this.renderer) return;
    console.warn(`[TTS] threaded pcm output failed, switching to main thread: ${this.debugState()}`);
    const generation = this.playGeneration;
    const sampleRate = Number(this.currentSampleRate);
    this.renderer = null;
    this.rendererStartPromise = null;
    await this.releaseRenderer(output);
    for (const pending of this.pendingWrites) pending.forwardedTo = null;
    this.rendererFrameOrigin = -1;
    this.rendererLogicalFrameOrigin = this.lastReachedFrame;
    if (generation !== this.playGeneration || this.pendingWrites.length === 0) return;
    try {
      await this.ensureRendererStarted(sampleRate, generation);
    } catch (error) {
      console.warn('[TTS] restart pcm output on main thread failed:', error);
    }
  }

  /** 线程输出在暂停或被打断期间不取数据；直连时 handleRendererWriteData 自己看这两个标记。 */
  private syncOutputHold(): void {
    this.renderer?.setHold(this.paused || this.systemInterrupted);
  }

  private handleAudioInterrupt(renderer: PcmOutput, event: audio.InterruptEvent): void {
    this.handleInterruptHint(renderer, event.hintType, event.forceType, 'stream');
  }

  private handleInterruptHint(renderer: PcmOutput, hint: audio.InterruptHint,
    forceType: audio.InterruptForceType, from: string): void {
    if (renderer !== this.renderer) {
      return;
    }
    console.info(`[TTS] pcm audio interrupt: from=${from},hint=${hint},force=${forceType},` +
      `state=${this.audioStateName(renderer.state)},${this.debugState()}`);
    if (hint === audio.InterruptHint.INTERRUPT_HINT_DUCK) {
      // Keep the application's stream gain invariant. FORCE ducking is
      // performed/restored by the system mixer; applying another 0.35 gain for
      // SHARE caused the rare but clearly audible down/up volume step.
      this.systemDucked = forceType === audio.InterruptForceType.INTERRUPT_FORCE;
      console.info(`[TTS] pcm duck handled by system mixer: forced=${this.systemDucked}`);
      return;
    }
    if (hint === audio.InterruptHint.INTERRUPT_HINT_UNDUCK) {
      this.systemDucked = false;
      console.info('[TTS] pcm unduck received; application stream gain remains unchanged');
      return;
    }
    if (hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
      hint === audio.InterruptHint.INTERRUPT_HINT_STOP) {
      this.interruptRevision++;
      // 永久停止也按可恢复处理，不记成用户暂停：API 26 起会话已让系统把停止改成暂停、之后会发恢复；
      // 没改成的（低版本、系统不认）由 resumeWhenOtherAudioEnds 等别的声音结束后自己接着读。
      // 以前这里记成用户暂停，上层和系统媒体控件却仍显示在播，只有手动暂停再播放才能出声。
      this.interruptResumeAllowed = !this.paused;
      this.updatePlaybackTimeline(this.playGeneration);
      this.systemInterrupted = true;
      this.syncOutputHold();
      this.updatePlaybackTimeline(this.playGeneration);
      // SHARE requires the application to pause. FORCE has already paused/stopped the renderer.
      if (forceType === audio.InterruptForceType.INTERRUPT_SHARE &&
        renderer.state === audio.AudioState.STATE_RUNNING) {
        this.interruptPausePromise = renderer.pause().catch((error: Error) => {
          console.warn('[TTS] pcm interrupt pause failed:', error);
        });
      }
      if (hint === audio.InterruptHint.INTERRUPT_HINT_STOP && this.interruptResumeAllowed) {
        this.resumeWhenOtherAudioEnds(renderer, this.interruptRevision);
      }
      return;
    }
    if (hint === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
      if (!this.systemInterrupted || !this.interruptResumeAllowed || this.paused) return;
      // 耳机刚断开：界面那边（ReaderTtsMediaSession）会按暂停处理，这里不能先用外放接着读。
      if (TtsAudioSession.outputLostRecently()) return;
      const revision = this.interruptRevision;
      if (this.interruptResumeRevision === revision) return;
      this.interruptResumeRevision = revision;
      this.resumeRendererAfterInterrupt(renderer, revision);
    }
  }

  /** 系统对永久停止不发恢复通知：等通话结束、其他应用的媒体声音停下后，按收到恢复处理。 */
  private resumeWhenOtherAudioEnds(renderer: PcmOutput, revision: number): void {
    const cancelled = (): boolean => renderer !== this.renderer || revision !== this.interruptRevision ||
      this.paused || !this.systemInterrupted || !this.interruptResumeAllowed;
    TtsAudioSession.waitForOtherAudioToEnd(cancelled).then((ended: boolean) => {
      if (!ended || cancelled() || this.interruptResumeRevision === revision) return;
      console.info(`[TTS] pcm resume after other audio ended: ${this.debugState()}`);
      this.interruptResumeRevision = revision;
      this.resumeRendererAfterInterrupt(renderer, revision);
    }).catch((error: Error) => {
      console.warn('[TTS] wait for other audio failed:', error);
    });
  }

  private async resumeRendererAfterInterrupt(renderer: PcmOutput, revision: number): Promise<void> {
    await this.interruptPausePromise;
    if (renderer !== this.renderer || revision !== this.interruptRevision || this.paused ||
      !this.systemInterrupted || !this.interruptResumeAllowed) {
      return;
    }
    try {
      await renderer.setVolume(1);
      if (renderer !== this.renderer || revision !== this.interruptRevision || this.paused ||
        !this.interruptResumeAllowed) return;
      if (renderer.state !== audio.AudioState.STATE_RUNNING) {
        await renderer.start();
      }
      if (renderer !== this.renderer) return;
      if (revision !== this.interruptRevision || this.paused || !this.interruptResumeAllowed) {
        if ((this.paused || this.systemInterrupted) && renderer.state === audio.AudioState.STATE_RUNNING) {
          await renderer.pause();
        }
        return;
      }
      this.systemInterrupted = false;
      this.interruptResumeAllowed = false;
      this.systemDucked = false;
      this.syncOutputHold();
      if (renderer === this.renderer && renderer.state === audio.AudioState.STATE_RUNNING) {
        this.rendererFrameOrigin = -1;
        this.rendererLogicalFrameOrigin = this.lastReachedFrame;
        this.timelineBaseFrame = this.lastReachedFrame;
        this.timelineStartedAt = Date.now();
        this.updatePlaybackTimeline(this.playGeneration);
        this.resolvePlaybackWaiters();
      }
    } catch (error) {
      console.warn('[TTS] resume interrupted pcm renderer failed:', error);
    } finally {
      if (this.interruptResumeRevision === revision) this.interruptResumeRevision = -1;
    }
  }

  private handleRendererWriteData(data: ArrayBuffer): audio.AudioDataCallbackResult {
    if (this.paused || this.systemInterrupted || !data || data.byteLength === 0 || this.pendingWrites.length === 0) {
      return audio.AudioDataCallbackResult.INVALID;
    }
    const output = new Uint8Array(data);
    let outputOffset = 0;
    while (outputOffset < output.length && this.pendingWrites.length > 0) {
      const pending = this.pendingWrites[0];
      if (pending.generation !== this.playGeneration) {
        this.pendingWrites.shift();
        const abandonedBytes = Math.max(0, pending.data.length - pending.offset);
        this.pendingWriteBytes = Math.max(0, this.pendingWriteBytes - abandonedBytes);
        pending.resolve();
        continue;
      }
      const remaining = pending.data.length - pending.offset;
      const copyLength = Math.min(remaining, output.length - outputOffset);
      output.set(pending.data.subarray(pending.offset, pending.offset + copyLength), outputOffset);
      pending.offset += copyLength;
      outputOffset += copyLength;
      this.pendingWriteBytes = Math.max(0, this.pendingWriteBytes - copyLength);
      if (pending.offset >= pending.data.length) {
        this.pendingWrites.shift();
        pending.resolve();
      }
    }
    if (outputOffset < output.length) {
      output.fill(0, outputOffset);
      const paddingFrames = Math.floor((output.length - outputOffset) / 2);
      this.notePadding(paddingFrames);
    }
    return audio.AudioDataCallbackResult.VALID;
  }

  private discardPendingWrite(pendingWrite: PendingPcmWrite): void {
    const index = this.pendingWrites.indexOf(pendingWrite);
    if (index >= 0) {
      this.pendingWrites.splice(index, 1);
      const remaining = Math.max(0, pendingWrite.data.length - pendingWrite.offset);
      this.pendingWriteBytes = Math.max(0, this.pendingWriteBytes - remaining);
    }
    pendingWrite.resolve();
  }

  private resolvePendingWrites(): void {
    const writes = this.pendingWrites.splice(0, this.pendingWrites.length);
    this.pendingWriteBytes = 0;
    for (const pending of writes) {
      pending.resolve();
    }
  }

  private toAudioSampleRate(sampleRate: number): audio.AudioSamplingRate {
    switch (sampleRate) {
      case 8000:
        return audio.AudioSamplingRate.SAMPLE_RATE_8000;
      case 11025:
        return audio.AudioSamplingRate.SAMPLE_RATE_11025;
      case 12000:
        return audio.AudioSamplingRate.SAMPLE_RATE_12000;
      case 22050:
        return audio.AudioSamplingRate.SAMPLE_RATE_22050;
      case 24000:
        return audio.AudioSamplingRate.SAMPLE_RATE_24000;
      case 32000:
        return audio.AudioSamplingRate.SAMPLE_RATE_32000;
      case 44100:
        return audio.AudioSamplingRate.SAMPLE_RATE_44100;
      case 48000:
        return audio.AudioSamplingRate.SAMPLE_RATE_48000;
      case 96000:
        return audio.AudioSamplingRate.SAMPLE_RATE_96000;
      case 16000:
      default:
        return audio.AudioSamplingRate.SAMPLE_RATE_16000;
    }
  }
}
