import { BookCoverResolver } from '../../utils/BookCoverResolver';
import { fileUri } from '../../platform/FileUri';
import { common, WantAgent } from '@kit.AbilityKit';
import { avSession } from '../../platform/MediaSession';
import { createLaunchAgent } from '../../platform/LaunchAgent';
import { audio } from '@kit.AudioKit';
import image from '@ohos.multimedia.image';
import fs from '@ohos.file.fs';
import { BookCoverCache } from '../../utils/BookCoverCache';
import { BackgroundPermit } from '../../utils/BackgroundPermit';

/** 系统媒体卡片上展示的当前朗读信息。 */
export interface ReaderTtsMediaInfo {
  bookUrl: string;
  bookName: string;
  author: string;
  chapterIndex: number;
  chapterTitle: string;
  /** 章节标题加阅读进度。 */
  subtitle: string;
  pageIndex: number;
  elapsedTime: number;
  duration: number;
  canPlayPrevious: boolean;
  canPlayNext: boolean;
}

/** 阅读页为朗读的系统媒体会话提供的状态与命令入口。 */
export interface ReaderTtsMediaHost {
  abilityContext: () => common.UIAbilityContext;
  isSpeaking: () => boolean;
  isPaused: () => boolean;
  audioDebugState: () => string;
  mediaInfo: () => ReaderTtsMediaInfo;
  /** 媒体卡片封面的原始地址（书架当前展示的那张）。 */
  coverRaw: () => ResourceStr;
  onPlay: () => void;
  onPause: () => void;
  onStop: () => void;
  onPlayNext: () => void;
  onPlayPrevious: () => void;
  /** 快进/快退（耳机、通知栏）。不提供时不注册，系统控件照旧只有上一章/下一章。 */
  onSkipForward?: () => void;
  onSkipBackward?: () => void;
  onSetSpeed: (speed: number) => void;
}

/**
 * 朗读的系统侧：后台长时任务（音频播放）、AVSession 媒体卡片与耳机/锁屏按键、卡片封面。
 * 朗读本身（合成、播放、焦点）不在这里；这里只保证息屏后不被挂起，并让系统控件与朗读状态一致。
 */
export class ReaderTtsMediaSession {
  backgroundRunning: boolean = false;
  backgroundRequesting: boolean = false;

  private readonly host: ReaderTtsMediaHost;
  // 后台许可由 BackgroundPermit 统一管理，这里只按名字登记和释放，不会影响缓存、听书等其他使用方。
  private readonly permitOwner: string = BackgroundPermit.uniqueOwner('tts');
  private backgroundDesired: boolean = false;
  private heartbeatId: number = -1;
  private lastLogAt: number = 0;
  private session: avSession.AVSession | null = null;
  private sessionRequesting: boolean = false;
  private stopping: Promise<void> | null = null;
  private mediaImage: string = '';
  private mediaImageRaw: string = '';
  private mediaPixelMap: image.PixelMap | null = null;
  private mediaImageRefreshSerial: number = 0;
  // 正在后台取的封面（coverRaw 的 JSON）。取封面不挡换章开读，见 ensureMediaImage。
  private mediaImageLoadingRaw: string = '';
  // 这次朗读里取不到的封面：不再每次更新媒体卡片都重新下载，会话销毁后清掉，下次朗读再试一次。
  private mediaImageFailedRaw: string = '';
  private routingManager: audio.AudioRoutingManager | null = null;
  private outputOnExternalDevice: boolean = false;
  private readonly outputRendererInfo: audio.AudioRendererInfo = {
    usage: audio.StreamUsage.STREAM_USAGE_AUDIOBOOK,
    rendererFlags: 0
  };
  private readonly onPreferredOutputChange = (devices: audio.AudioDeviceDescriptors): void => {
    this.handleOutputDeviceChange(devices);
  };

  constructor(host: ReaderTtsMediaHost) {
    this.host = host;
  }

  static formatError(error: Object | null | undefined): string {
    if (!error) return 'unknown';
    const record = error as Record<string, Object>;
    const code = record['code'];
    const message = record['message'];
    const parts: string[] = [];
    if (code !== undefined) parts.push(`code=${String(code)}`);
    if (message !== undefined) parts.push(`message=${String(message)}`);
    return parts.length > 0 ? parts.join(',') : String(error);
  }

  hasSession(): boolean {
    return !!this.session;
  }

  debugState(): string {
    return `desired=${this.backgroundDesired},running=${this.backgroundRunning},` +
      `requesting=${this.backgroundRequesting},speaking=${this.host.isSpeaking()},` +
      `avSession=${this.session ? 'yes' : 'no'},audio=${this.host.audioDebugState()}`;
  }

  playbackState(): avSession.PlaybackState {
    return this.host.isPaused() ? avSession.PlaybackState.PLAYBACK_STATE_PAUSE :
      avSession.PlaybackState.PLAYBACK_STATE_PLAY;
  }

  // ---------------------------------------------------------------- 后台长时任务

  async startBackgroundRunning(): Promise<boolean> {
    this.backgroundDesired = true;
    if (this.backgroundRunning) {
      if (!this.session && !this.sessionRequesting) {
        const agent = await this.createWantAgent();
        await this.startSession(agent);
      }
      await this.updatePlaybackState(this.playbackState());
      this.startHeartbeat();
      return !!this.session;
    }
    if (this.backgroundRequesting) {
      return this.backgroundRunning;
    }
    this.backgroundRequesting = true;
    try {
      const agent = await this.createWantAgent();
      await this.startSession(agent);
      const granted = await BackgroundPermit.acquire(this.host.abilityContext(), this.permitOwner, 'audioPlayback',
        agent);
      if (!this.backgroundDesired) {
        await BackgroundPermit.release(this.permitOwner);
        await this.stopSession();
      } else {
        this.backgroundRunning = granted;
        // 没申请到也开心跳：许可那边会自己重试，心跳负责把结果同步回来。
        this.startHeartbeat();
        if (granted) {
          console.info(`[TTS-BG] background audio task started: ${this.debugState()}`);
        } else {
          console.warn(`[TTS-BG] background audio task not granted yet: ${BackgroundPermit.debugState()}; ` +
            this.debugState());
        }
      }
      return this.backgroundRunning;
    } catch (error) {
      this.backgroundRunning = false;
      this.stopHeartbeat();
      console.warn(`[TTS-BG] start background audio task failed: ` +
        `${ReaderTtsMediaSession.formatError(error as Object)}; ${this.debugState()}`, error);
      return false;
    } finally {
      this.backgroundRequesting = false;
    }
  }

  /**
   * 停止时可能被同时调用多次（停止朗读本身一次，接管的一方再等一次）。合并成同一个任务，
   * 等待的一方要等到会话真正销毁、后台许可真正释放才继续：一个 Ability 只能有一个媒体会话，
   * 听书接着建会话时朗读的会话还在就会失败，晚到的释放还会停掉听书刚申请的后台许可。
   */
  stopBackgroundRunning(): Promise<void> {
    if (this.stopping) {
      // 停到一半又重新开始过（换音色、换速度会先停再开）：等这次停完再按当前状态停一次。
      return this.stopping.then((): Promise<void> | undefined =>
        this.backgroundDesired || this.session || this.backgroundRunning ? this.stopBackgroundRunning() : undefined);
    }
    const task = this.performStopBackgroundRunning();
    this.stopping = task;
    task.finally(() => {
      if (this.stopping === task) this.stopping = null;
    }).catch(() => {});
    return task;
  }

  private async performStopBackgroundRunning(): Promise<void> {
    this.backgroundDesired = false;
    this.stopHeartbeat();
    await this.stopSession();
    // 申请还在途中：它完成后看到不再需要，会自己释放。
    if (this.backgroundRequesting && !this.backgroundRunning) return;
    this.backgroundRunning = false;
    await BackgroundPermit.release(this.permitOwner);
    console.info(`[TTS-BG] background audio task released: ${this.debugState()}`);
  }

  onAudioStarted(): void {
    console.info(`[TTS-BG] audio started: ${this.debugState()}`);
    this.refreshAfterAudioStarted().catch((error: Error) => {
      console.warn(`[TTS-BG] refresh after audio started failed: ` +
        `${ReaderTtsMediaSession.formatError(error as Object)}; ${this.debugState()}`, error);
    });
  }

  private async refreshAfterAudioStarted(): Promise<void> {
    if (!this.backgroundRunning && !this.backgroundRequesting) {
      await this.startBackgroundRunning();
      return;
    }
    await this.syncSystemMediaControls();
  }

  private startHeartbeat(): void {
    if (this.heartbeatId >= 0) return;
    this.heartbeatId = setInterval(() => {
      this.keepAlive().catch((error: Error) => {
        console.warn(`[TTS-BG] heartbeat failed: ${ReaderTtsMediaSession.formatError(error as Object)}; ` +
          `${this.debugState()}`, error);
      });
    }, 30000);
  }

  private stopHeartbeat(): void {
    if (this.heartbeatId < 0) return;
    clearInterval(this.heartbeatId);
    this.heartbeatId = -1;
  }

  private async keepAlive(): Promise<void> {
    if (!this.backgroundDesired || !this.host.isSpeaking()) {
      this.stopHeartbeat();
      return;
    }
    // 许可可能被系统取消，或上次没申请到、后来重试成功了：按实际情况对齐。
    if (!this.backgroundRequesting) this.backgroundRunning = BackgroundPermit.satisfies(this.permitOwner);
    if (!this.backgroundRunning && !this.backgroundRequesting) {
      await this.startBackgroundRunning();
      return;
    }
    await this.syncSystemMediaControls();
    const now = Date.now();
    if (now - this.lastLogAt >= 120000) {
      this.lastLogAt = now;
      console.info(`[TTS-BG] heartbeat: ${this.debugState()}`);
    }
  }

  private async createWantAgent(): Promise<WantAgent> {
    return await createLaunchAgent(this.host.abilityContext(), 1001);
  }

  // ---------------------------------------------------------------- AVSession

  private async startSession(agent: WantAgent): Promise<void> {
    if (this.sessionRequesting) return;
    this.sessionRequesting = true;
    try {
      if (!this.session) {
        this.session = await avSession.createAVSession(this.host.abilityContext(), 'LegadoReaderTts', 'audio');
        this.registerCommands(this.session);
        this.watchOutputDevice();
      }
      const info = this.host.mediaInfo();
      await this.session.setLaunchAbility(agent);
      await this.session.setAVQueueTitle(info.bookName || '听书');
      this.ensureMediaImage();
      await this.session.setAVMetadata(this.metadata());
      await this.session.setExtras({
        bookUrl: info.bookUrl || '',
        chapterIndex: info.chapterIndex,
        chapterTitle: info.chapterTitle
      });
      await this.updatePlaybackState(this.playbackState());
      await this.session.activate();
      await this.syncSystemMediaControls();
      console.info(`[TTS-BG] AVSession activated: ${this.debugState()}`);
    } catch (error) {
      console.warn(`[TTS-BG] start AVSession failed: ${ReaderTtsMediaSession.formatError(error as Object)}; ` +
        `${this.debugState()}`, error);
    } finally {
      this.sessionRequesting = false;
    }
  }

  private registerCommands(session: avSession.AVSession): void {
    session.on('play', () => this.host.onPlay());
    session.on('pause', () => this.host.onPause());
    session.on('stop', () => this.host.onStop());
    session.on('playNext', () => this.host.onPlayNext());
    session.on('playPrevious', () => this.host.onPlayPrevious());
    const skipForward = this.host.onSkipForward;
    const skipBackward = this.host.onSkipBackward;
    if (skipForward) session.on('fastForward', () => skipForward());
    if (skipBackward) session.on('rewind', () => skipBackward());
    session.on('setSpeed', (speed: number) => this.host.onSetSpeed(speed));
  }

  private unregisterCommands(session: avSession.AVSession): void {
    try { session.off('play'); } catch (_) {}
    try { session.off('pause'); } catch (_) {}
    try { session.off('stop'); } catch (_) {}
    try { session.off('playNext'); } catch (_) {}
    try { session.off('playPrevious'); } catch (_) {}
    try { session.off('fastForward'); } catch (_) {}
    try { session.off('rewind'); } catch (_) {}
    try { session.off('setSpeed'); } catch (_) {}
  }

  async updatePlaybackState(state: avSession.PlaybackState): Promise<void> {
    if (!this.session) return;
    try {
      this.ensureMediaImage();
      const info = this.host.mediaInfo();
      await this.session.setAVMetadata(this.metadata());
      await this.session.setAVPlaybackState({
        state: state,
        speed: AppStorage.get<number>('ttsSpeed') || 1,
        position: {
          elapsedTime: info.elapsedTime,
          updateTime: Date.now()
        },
        bufferedTime: info.duration,
        loopMode: avSession.LoopMode.LOOP_MODE_SEQUENCE,
        activeItemId: info.chapterIndex
      });
      if (state === avSession.PlaybackState.PLAYBACK_STATE_PLAY ||
        state === avSession.PlaybackState.PLAYBACK_STATE_BUFFERING) {
        await this.session.activate();
      }
    } catch (error) {
      console.warn(`[TTS-BG] update AVSession playback state failed: ` +
        `${ReaderTtsMediaSession.formatError(error as Object)}; ${this.debugState()}`, error);
    }
  }

  async syncSystemMediaControls(): Promise<void> {
    if (!this.host.isSpeaking()) return;
    try {
      if (!this.session) {
        await this.startBackgroundRunning();
        return;
      }
      await this.session.activate();
      await this.updatePlaybackState(this.playbackState());
    } catch (error) {
      console.warn(`[TTS-BG] sync media controls failed: ${ReaderTtsMediaSession.formatError(error as Object)}; ` +
        `${this.debugState()}`, error);
    }
  }

  private metadata(): avSession.AVMetadata {
    const info = this.host.mediaInfo();
    const chapterAssetId = (chapterIndex: number): string => `${info.bookUrl || 'reader_tts'}_${chapterIndex}`;
    const metadata: avSession.AVMetadata = {
      assetId: `${chapterAssetId(info.chapterIndex)}_${info.pageIndex}_${this.mediaImageIdentity()}`,
      title: info.bookName || '朗读',
      // 锁屏卡片第二行把 artist 和 subtitle 连起来滚动显示，以前是“作者 + 章节进度”，翻一页变一次。
      // 改成只显示当前章节名，换章才变；没有章节名时仍显示作者。
      subtitle: info.chapterTitle ? '' : info.subtitle,
      artist: info.chapterTitle || info.author || '阅读',
      author: info.author || '阅读',
      album: info.bookName || '听书',
      duration: info.duration,
      previousAssetId: info.canPlayPrevious ? chapterAssetId(info.chapterIndex - 1) : '',
      nextAssetId: info.canPlayNext ? chapterAssetId(info.chapterIndex + 1) : '',
      avQueueName: info.bookName || '听书',
      avQueueId: info.bookUrl || 'reader_tts'
    };
    if (this.mediaPixelMap) {
      metadata.mediaImage = this.mediaPixelMap;
      metadata.avQueueImage = this.mediaPixelMap;
    } else if (this.mediaImage) {
      metadata.mediaImage = this.mediaImage;
      metadata.avQueueImage = this.mediaImage;
    }
    return metadata;
  }

  private async stopSession(): Promise<void> {
    if (!this.session) return;
    const session = this.session;
    this.session = null;
    this.unregisterCommands(session);
    this.unwatchOutputDevice();
    try {
      await session.setAVPlaybackState({
        state: avSession.PlaybackState.PLAYBACK_STATE_STOP
      });
    } catch (error) {
      console.warn(`[TTS-BG] mark AVSession stopped failed: ${ReaderTtsMediaSession.formatError(error as Object)}`,
        error);
    }
    try {
      await session.deactivate();
    } catch (error) {
      console.warn(`[TTS-BG] deactivate AVSession failed: ${ReaderTtsMediaSession.formatError(error as Object)}`,
        error);
    }
    try {
      await session.destroy();
      console.info('[TTS-BG] AVSession destroyed');
    } catch (error) {
      console.warn(`[TTS-BG] destroy AVSession failed: ${ReaderTtsMediaSession.formatError(error as Object)}`, error);
    } finally {
      this.mediaImageRefreshSerial++;
      this.mediaImage = '';
      this.mediaImageRaw = '';
      this.mediaImageLoadingRaw = '';
      this.mediaImageFailedRaw = '';
      this.releaseMediaPixelMap();
    }
  }

  // ---------------------------------------------------------------- 输出设备

  /**
   * 蓝牙/有线耳机断开时系统把声音切回外放，朗读不会自己停。监听朗读这类流的首选输出设备，
   * 从耳机等外接设备落回扬声器/听筒时按耳机暂停键处理。系统朗读引擎自己播放，拿不到它的
   * AudioRenderer，所以在这里统一监听而不是挂在各播放器上。
   */
  private watchOutputDevice(): void {
    if (this.routingManager) return;
    try {
      const manager = audio.getAudioManager().getRoutingManager();
      this.outputOnExternalDevice = ReaderTtsMediaSession.isExternalOutput(
        manager.getPreferredOutputDeviceForRendererInfoSync(this.outputRendererInfo));
      manager.on('preferOutputDeviceChangeForRendererInfo', this.outputRendererInfo, this.onPreferredOutputChange);
      this.routingManager = manager;
    } catch (error) {
      console.warn(`[TTS-BG] watch output device failed: ${ReaderTtsMediaSession.formatError(error as Object)}`, error);
    }
  }

  private unwatchOutputDevice(): void {
    if (!this.routingManager) return;
    try {
      this.routingManager.off('preferOutputDeviceChangeForRendererInfo', this.onPreferredOutputChange);
    } catch (error) {
      console.warn(`[TTS-BG] unwatch output device failed: ${ReaderTtsMediaSession.formatError(error as Object)}`,
        error);
    }
    this.routingManager = null;
    this.outputOnExternalDevice = false;
  }

  private handleOutputDeviceChange(devices: audio.AudioDeviceDescriptors): void {
    const wasExternal = this.outputOnExternalDevice;
    const external = ReaderTtsMediaSession.isExternalOutput(devices);
    this.outputOnExternalDevice = external;
    const builtIn = devices.some((device: audio.AudioDeviceDescriptor): boolean =>
      device.deviceType === audio.DeviceType.SPEAKER || device.deviceType === audio.DeviceType.EARPIECE);
    if (!wasExternal || external || !builtIn) return;
    console.info(`[TTS-BG] output fell back to built-in device, pausing: ${this.debugState()}`);
    if (this.host.isSpeaking() && !this.host.isPaused()) {
      this.host.onPause();
    }
  }

  private static isExternalOutput(devices: audio.AudioDeviceDescriptors): boolean {
    return devices.some((device: audio.AudioDeviceDescriptor): boolean =>
      device.deviceType !== audio.DeviceType.SPEAKER &&
        device.deviceType !== audio.DeviceType.EARPIECE &&
        device.deviceType !== audio.DeviceType.INVALID);
  }

  // ---------------------------------------------------------------- 媒体卡片封面

  /**
   * 更新媒体卡片时调用：封面已就绪或这次朗读里已确认取不到就什么也不做，否则在后台取，取到后补设一次元数据。
   * 不能等它：网络封面下载失败要等连接/读取超时（每个候选地址各 10 秒），换章时等它朗读就停在那里。
   */
  private ensureMediaImage(): void {
    const raw = this.host.coverRaw();
    const rawKey = JSON.stringify(raw);
    if (!raw) {
      if (this.mediaImageRaw || this.mediaPixelMap || this.mediaImage) {
        this.mediaImageRefreshSerial++;
        this.mediaImageLoadingRaw = '';
        this.mediaImage = '';
        this.mediaImageRaw = '';
        this.releaseMediaPixelMap();
      }
      return;
    }
    if (rawKey === this.mediaImageRaw || rawKey === this.mediaImageFailedRaw ||
      rawKey === this.mediaImageLoadingRaw) {
      return;
    }
    this.loadMediaImageInBackground(rawKey).catch((error: Error) => {
      console.warn(`[TTS-BG] update media image failed: ${ReaderTtsMediaSession.formatError(error as Object)}`,
        error);
    });
  }

  private async loadMediaImageInBackground(rawKey: string): Promise<void> {
    await this.refreshMediaImage();
    // 期间会话可能已销毁或封面又换了（refreshMediaImage 内按代次丢弃过期结果）。
    const session = this.session;
    if (!session || this.mediaImageRaw !== rawKey) return;
    await session.setAVMetadata(this.metadata());
  }

  async refreshMediaImage(): Promise<void> {
    const raw = this.host.coverRaw();
    const rawKey = JSON.stringify(raw);
    // 已就绪时直接返回，不增加代次：否则会把正在取的那次作废，它的“取中”标记就再也清不掉。
    if (raw && rawKey === this.mediaImageRaw && (this.mediaPixelMap || this.mediaImage)) return;
    const serial = ++this.mediaImageRefreshSerial;
    if (!raw) {
      if (serial === this.mediaImageRefreshSerial) {
        this.mediaImageLoadingRaw = '';
        this.mediaImage = '';
        this.mediaImageRaw = '';
        this.releaseMediaPixelMap();
      }
      return;
    }
    this.mediaImageLoadingRaw = rawKey;
    let resolved = '';
    let pixelMap: image.PixelMap | null = null;
    try {
      const context = this.host.abilityContext();
      const coverPath = await BookCoverResolver.prepareFile(context, raw);
      if (coverPath) {
        pixelMap = await this.createMediaPixelMap(coverPath);
        resolved = fileUri.getUriFromPath(coverPath);
      } else if (typeof raw === 'string' && !ReaderTtsMediaSession.isNetworkUri(raw)) {
        // 网络封面 prepareFile 已经下载过一次，resolveCover 会再下一遍，不再调用。
        resolved = await BookCoverCache.resolveCover(context, raw);
      }
    } catch (error) {
      console.warn('解析朗读媒体封面失败:', error);
    }
    // 自己没取到的网络地址不交给媒体会话：setAVMetadata 会在里面同步下载它，又白等一次超时。
    if (ReaderTtsMediaSession.isNetworkUri(resolved)) resolved = '';
    if (serial === this.mediaImageRefreshSerial) {
      this.mediaImageLoadingRaw = '';
      this.releaseMediaPixelMap();
      if (!pixelMap && !resolved) {
        this.mediaImageFailedRaw = rawKey;
        this.mediaImage = '';
        this.mediaImageRaw = '';
        console.warn('[TTS-BG] media image unavailable, skipped until next session');
        return;
      }
      this.mediaImageFailedRaw = '';
      this.mediaImage = resolved;
      this.mediaImageRaw = rawKey;
      this.mediaPixelMap = pixelMap;
    } else if (pixelMap) {
      pixelMap.release().catch((e: Error) => {
        console.warn('释放过期朗读媒体封面失败:', e);
      });
    }
  }

  private static isNetworkUri(value: string): boolean {
    return value.startsWith('http://') || value.startsWith('https://');
  }

  private async createMediaPixelMap(path: string): Promise<image.PixelMap | null> {
    let file: fs.File | null = null;
    let source: image.ImageSource | null = null;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      source = image.createImageSource(file.fd);
      return await source.createPixelMap({
        desiredSize: {
          width: 512,
          height: 512
        }
      });
    } catch (error) {
      console.warn('创建朗读媒体封面 PixelMap 失败:', error);
      return null;
    } finally {
      if (source) {
        try {
          await source.release();
        } catch (e) {
        }
      }
      if (file) {
        try {
          fs.closeSync(file);
        } catch (e) {
        }
      }
    }
  }

  private releaseMediaPixelMap(): void {
    if (!this.mediaPixelMap) return;
    try {
      this.mediaPixelMap.release().catch((e: Error) => {
        console.warn('释放朗读媒体封面失败:', e);
      });
    } catch (e) {
      console.warn('释放朗读媒体封面失败:', e);
    }
    this.mediaPixelMap = null;
  }

  private mediaImageIdentity(): string {
    const value = this.mediaImageRaw || this.mediaImage || 'cover';
    let hash = 0;
    for (let i = 0; i < value.length; i++) {
      hash = value.charCodeAt(i) + ((hash << 5) - hash);
    }
    return Math.abs(hash).toString(16);
  }
}
