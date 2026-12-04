import worker, { ErrorEvent, MessageEvents } from '@ohos.worker';
import { Context } from '@kit.AbilityKit';
import { AmbientThreadEvent, AmbientThreadRequest } from './AmbientSoundProtocol';
import { AmbientSoundStyles } from './AmbientSoundStyles';

const PREVIEW_MS: number = 5200;
// 朗读、听书时调低到原来的这么多。
const DUCK_RATIO: number = 0.4;
// 停止后线程再留这么久，接着又开时不用重新起线程。
const IDLE_EXIT_MS: number = 20000;
const NARRATION_END_DELAY_MS: number = 1500;

/**
 * 背景声：书柜上的收音机开关的那路自然声，开着时整个应用都能听到。
 * 这里只决定“现在该不该响、多大声”，出声在 AmbientSoundWorker 线程里。
 *
 * - 开关状态只在内存里（AppStorage 的 ambientSoundOn），冷启动后是关的；哪一种声音、音量、朗读时怎么处理是落盘的设置，
 *   由 BookshelfDisplaySettingsStore 写进 AppStorage，这里直接读。
 * - 朗读、听书出声时按设置调低或暂停，看视频时暂停，应用退到后台时暂停（后台正在朗读、听书时跟着继续）。
 * - 设置页里没开着时点一种声音会试听几秒。
 */
export class AmbientSound {
  static readonly ON_KEY: string = 'ambientSoundOn';
  /** 正在合成（第一次用某种声音时要算一两秒），界面据此提示。 */
  static readonly PREPARING_KEY: string = 'ambientSoundPreparing';
  /** 正在试听的那一种，没在试听是空串。 */
  static readonly PREVIEW_KEY: string = 'ambientSoundPreview';
  private static thread: worker.ThreadWorker | null = null;
  private static dir: string = '';
  private static previewTimer: number = -1;
  private static exitTimer: number = -1;
  private static narrationEndTimer: number = -1;
  private static narrating: boolean = false;
  private static videoPlaying: boolean = false;
  private static foreground: boolean = true;
  private static interrupted: boolean = false;
  // 上一次发给线程的状态，没变就不重复发。
  private static sentMode: string = 'stopped';
  private static sentKind: string = '';
  private static sentVolume: number = -1;

  static isOn(): boolean {
    return AppStorage.get<boolean>(AmbientSound.ON_KEY) === true;
  }

  private static preview(): string {
    return AppStorage.get<string>(AmbientSound.PREVIEW_KEY) ?? '';
  }

  static turnOn(context: Context): void {
    AmbientSound.bind(context);
    AmbientSound.endPreview();
    AmbientSound.interrupted = false;
    AppStorage.setOrCreate(AmbientSound.ON_KEY, true);
    AmbientSound.apply();
  }

  static turnOff(): void {
    AmbientSound.endPreview();
    AppStorage.setOrCreate(AmbientSound.ON_KEY, false);
    AmbientSound.apply();
  }

  /** 返回切换后是不是开着。 */
  static toggle(context: Context): boolean {
    if (AmbientSound.isOn()) AmbientSound.turnOff();
    else AmbientSound.turnOn(context);
    return AmbientSound.isOn();
  }

  /** 没开着时试听一种声音几秒；开着时声音种类已经由设置切过去，这里不用管。 */
  static startPreview(context: Context, kind: string): void {
    if (AmbientSound.isOn()) return;
    AmbientSound.bind(context);
    AmbientSound.endPreview();
    AmbientSound.interrupted = false;
    AppStorage.setOrCreate(AmbientSound.PREVIEW_KEY, AmbientSoundStyles.normalize(kind));
    AmbientSound.previewTimer = setTimeout((): void => {
      AmbientSound.previewTimer = -1;
      AppStorage.setOrCreate(AmbientSound.PREVIEW_KEY, '');
      AmbientSound.apply();
    }, PREVIEW_MS);
    AmbientSound.apply();
  }

  private static endPreview(): void {
    if (AmbientSound.previewTimer >= 0) clearTimeout(AmbientSound.previewTimer);
    AmbientSound.previewTimer = -1;
    AppStorage.setOrCreate(AmbientSound.PREVIEW_KEY, '');
  }

  /** 声音种类、音量、朗读时的处理方式改了以后调用。 */
  static settingsChanged(): void {
    AmbientSound.apply();
  }

  /** 朗读或听书是否正在占着声音（TtsAudioSession 的 owner 从无到有、从有到无时通知）。 */
  static setNarrating(narrating: boolean): void {
    if (AmbientSound.narrationEndTimer >= 0) clearTimeout(AmbientSound.narrationEndTimer);
    AmbientSound.narrationEndTimer = -1;
    if (AmbientSound.narrating === narrating) return;
    if (narrating) {
      AmbientSound.narrating = true;
      AmbientSound.apply();
      return;
    }
    // 朗读在句与句之间会短暂放开声音再占回去，等一会儿确认真的停了再恢复，免得音量一句一跳。
    AmbientSound.narrationEndTimer = setTimeout((): void => {
      AmbientSound.narrationEndTimer = -1;
      AmbientSound.narrating = false;
      AmbientSound.apply();
    }, NARRATION_END_DELAY_MS);
  }

  static setVideoPlaying(playing: boolean): void {
    if (AmbientSound.videoPlaying === playing) return;
    AmbientSound.videoPlaying = playing;
    AmbientSound.apply();
  }

  static setAppForeground(foreground: boolean): void {
    if (AmbientSound.foreground === foreground) return;
    AmbientSound.foreground = foreground;
    // 回到前台时，之前被别的应用打断的也一并接着播。
    if (foreground) AmbientSound.interrupted = false;
    AmbientSound.apply();
  }

  private static bind(context: Context): void {
    if (AmbientSound.dir) return;
    AmbientSound.dir = `${context.getApplicationContext().cacheDir}/ambient`;
  }

  private static duckMode(): string {
    return AppStorage.get<string>('ambientSoundDuck') === 'pause' ? 'pause' : 'lower';
  }

  private static targetVolume(): number {
    const setting = AppStorage.get<number>('ambientSoundVolume') ?? 60;
    const base = Math.pow(Math.max(0, Math.min(100, setting)) / 100, 1.5);
    return AmbientSound.narrating ? base * DUCK_RATIO : base;
  }

  private static apply(): void {
    const preview = AmbientSound.preview();
    const wanted = AmbientSound.isOn() || !!preview;
    if (!wanted || !AmbientSound.dir) {
      AmbientSound.send('stopped', '', 0);
      return;
    }
    const kind = preview || AmbientSoundStyles.normalize(AppStorage.get<string>('ambientSoundStyle') ?? 'rain');
    const held = AmbientSound.videoPlaying || AmbientSound.interrupted ||
      (AmbientSound.narrating && AmbientSound.duckMode() === 'pause') ||
      (!AmbientSound.foreground && !AmbientSound.narrating);
    AmbientSound.send(held ? 'paused' : 'playing', kind, AmbientSound.targetVolume());
  }

  private static send(mode: string, kind: string, volume: number): void {
    if (mode === 'stopped') {
      if (AmbientSound.sentMode === 'stopped') return;
      AmbientSound.sentMode = 'stopped';
      AmbientSound.sentKind = '';
      AmbientSound.sentVolume = -1;
      AppStorage.setOrCreate(AmbientSound.PREPARING_KEY, false);
      AmbientSound.post({ type: 'stop' });
      AmbientSound.scheduleExit();
      return;
    }
    if (mode === 'paused') {
      if (AmbientSound.sentMode === 'playing') AmbientSound.post({ type: 'pause' });
      // 没出过声就停着：等能出声时再起。
      AmbientSound.sentMode = AmbientSound.sentMode === 'stopped' ? 'stopped' : 'paused';
      return;
    }
    if (AmbientSound.sentMode === 'playing' && AmbientSound.sentKind === kind) {
      if (Math.abs(AmbientSound.sentVolume - volume) > 0.001) {
        AmbientSound.sentVolume = volume;
        AmbientSound.post({ type: 'volume', volume: volume, rampMs: 350 });
      }
      return;
    }
    if (!AmbientSound.ensureThread()) return;
    AmbientSound.sentMode = 'playing';
    AmbientSound.sentKind = kind;
    AmbientSound.sentVolume = volume;
    AmbientSound.post({ type: 'play', kind: kind, dir: AmbientSound.dir, volume: volume });
  }

  private static post(request: AmbientThreadRequest): void {
    const thread = AmbientSound.thread;
    if (!thread) return;
    try {
      thread.postMessage(request);
    } catch (error) {
      console.warn('[Ambient] post to thread failed:', error);
    }
  }

  private static ensureThread(): boolean {
    if (AmbientSound.exitTimer >= 0) clearTimeout(AmbientSound.exitTimer);
    AmbientSound.exitTimer = -1;
    if (AmbientSound.thread) return true;
    try {
      const thread = new worker.ThreadWorker('../workers/AmbientSoundWorker.ets', { name: 'AmbientSound' });
      thread.onmessage = (message: MessageEvents): void => {
        AmbientSound.onThreadEvent(message.data as AmbientThreadEvent);
      };
      thread.onerror = (error: ErrorEvent): void => {
        console.warn('[Ambient] thread error:', error.message);
        AmbientSound.dropThread(thread);
      };
      thread.onexit = (_code: number): void => {
        AmbientSound.dropThread(thread);
      };
      AmbientSound.thread = thread;
      return true;
    } catch (error) {
      console.warn('[Ambient] start thread failed:', error);
      AmbientSound.fail();
      return false;
    }
  }

  private static dropThread(thread: worker.ThreadWorker): void {
    if (AmbientSound.thread !== thread) return;
    AmbientSound.thread = null;
    // 线程意外没了：按已停止算，开关也关掉，免得界面显示开着却没声音。
    if (AmbientSound.sentMode !== 'stopped') AmbientSound.fail();
  }

  private static fail(): void {
    AmbientSound.sentMode = 'stopped';
    AmbientSound.sentKind = '';
    AmbientSound.sentVolume = -1;
    AmbientSound.endPreview();
    AppStorage.setOrCreate(AmbientSound.PREPARING_KEY, false);
    AppStorage.setOrCreate(AmbientSound.ON_KEY, false);
  }

  private static scheduleExit(): void {
    if (AmbientSound.exitTimer >= 0) clearTimeout(AmbientSound.exitTimer);
    AmbientSound.exitTimer = setTimeout((): void => {
      AmbientSound.exitTimer = -1;
      const thread = AmbientSound.thread;
      if (!thread || AmbientSound.sentMode !== 'stopped') return;
      AmbientSound.thread = null;
      try {
        thread.terminate();
      } catch (_) {
      }
    }, IDLE_EXIT_MS);
  }

  private static onThreadEvent(event: AmbientThreadEvent): void {
    if (event.state === 'preparing') {
      AppStorage.setOrCreate(AmbientSound.PREPARING_KEY, true);
    } else if (event.state === 'playing' || event.state === 'stopped') {
      AppStorage.setOrCreate(AmbientSound.PREPARING_KEY, false);
    } else if (event.state === 'error') {
      console.warn('[Ambient] thread reported error:', event.detail ?? '');
      AmbientSound.post({ type: 'stop' });
      AmbientSound.fail();
      AmbientSound.scheduleExit();
    } else if (event.state === 'interrupted') {
      // 系统已经把这路流停下了，线程那边不用再发暂停。
      AmbientSound.interrupted = true;
      if (AmbientSound.sentMode === 'playing') AmbientSound.sentMode = 'paused';
    } else if (event.state === 'resumable') {
      AmbientSound.interrupted = false;
      AmbientSound.apply();
    }
  }
}
