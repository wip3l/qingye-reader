import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { ReaderInputScopes } from './ReaderInputScopes';

/** 正在响的一声：streamId 与预计结束的时刻。 */
class PageTurnVoice {
  streamId: number = 0;
  endsAt: number = 0;
  volume: number = 1;
}

/** 等音色载入完再补放的那一声。 */
class PendingPageTurnSound {
  chapter: boolean = false;
  at: number = 0;
  maxWaitMs: number = 0;
}

/**
 * 翻页音效：手动翻页时放一声真实的翻书声，翻到新章节换成多页滑过的连翻声。
 *
 * - 触发点与翻页震感相同，由 ReaderHaptics.pageTurned 一起调用；开关按阅读类型存在
 *   ReaderInputScopes.KEY_PAGE_TURN_SOUND，音色、音量、跨章连翻声、静音模式下不响存在 reader_settings，各类共用。
 * - 每种音色 3 个不同的真实翻页轮着放（不连着放同一个），跨章声 2 个。素材是 CC0 翻书录音，
 *   由 scripts/page-turn-sound 清理、对齐响度后转 AAC 放在 rawfile/sounds/page_turn；最响的一下在开头后
 *   0.2–0.34 秒，正好落在翻页动画末尾，所以点按翻页时动画一开始就放。
 * - SoundPool 用媒体用途混音播放，不抢音频焦点；跟随系统媒体音量，再乘面板里的音量。
 * - 不响：朗读或听书正在出声、手机在静音或振动模式（可关）、应用在后台。两次翻页间隔不到 80 毫秒只响一次；
 *   最多同时两声，第三声来时最早那声先压低再停，免得快翻时糊成一片。
 * - 进阅读页时预载当前音色，十分钟没翻页就释放；释放后再翻页会重新载入，载入得快就补放这一声。
 */
export class ReaderPageTurnSound {
  static readonly STYLES: string[] = ['paper', 'slow', 'thick', 'soft'];
  static readonly STYLE_LABELS: string[] = ['纸页', '慢翻', '厚书', '轻柔'];
  static readonly KEY_STYLE: string = 'readerPageTurnSoundStyle';
  static readonly KEY_VOLUME: string = 'readerPageTurnSoundVolume';
  static readonly KEY_CHAPTER: string = 'readerPageTurnSoundChapter';
  static readonly KEY_QUIET_WHEN_SILENT: string = 'readerPageTurnSoundQuietWhenSilent';
  static readonly DEFAULT_STYLE: string = 'paper';
  static readonly DEFAULT_VOLUME: number = 70;
  private static readonly STORE_NAME: string = 'reader_settings';
  private static readonly RAW_DIR: string = 'sounds/page_turn';
  private static readonly SINGLE_COUNT: number = 3;
  private static readonly CHAPTER_COUNT: number = 2;
  private static readonly MAX_VOICES: number = 2;
  private static readonly MIN_GAP_MS: number = 80;
  private static readonly SINGLE_MS: number = 760;
  private static readonly CHAPTER_MS: number = 1100;
  private static readonly FADE_STOP_MS: number = 20;
  /** 载入完成时离那次翻页还没超过这么久，就补放；再晚就和动画对不上了。试听可以多等一会儿。 */
  private static readonly PENDING_MAX_MS: number = 260;
  private static readonly PREVIEW_PENDING_MAX_MS: number = 1500;
  private static readonly IDLE_RELEASE_MS: number = 10 * 60 * 1000;

  private static context: Context | null = null;
  private static settingsLoading: Promise<void> | null = null;
  private static pool: media.SoundPool | null = null;
  /** 正在建的 SoundPool；建好之前换了音色或被释放，就丢掉这一次。 */
  private static generation: number = 0;
  private static poolStyle: string = '';
  private static singles: number[] = [];
  private static chapters: number[] = [];
  /** 收到 loadComplete 的；和 load() 的结果谁先到不一定，两边都齐了才算能放。 */
  private static ready: Set<number> = new Set<number>();
  private static rawPaths: Map<number, string> = new Map<number, string>();
  private static pending: PendingPageTurnSound | null = null;
  private static voices: PageTurnVoice[] = [];
  private static lastSingle: number = -1;
  private static lastChapter: number = -1;
  private static lastPlayAt: number = 0;
  private static idleTimer: number = -1;
  private static foreground: boolean = true;
  private static volumeGroup: audio.AudioVolumeGroupManager | null = null;

  /** 读入设置到 AppStorage；重复调用共用同一次读取。 */
  static load(context: Context): Promise<void> {
    if (!ReaderPageTurnSound.context) ReaderPageTurnSound.context = context;
    if (!ReaderPageTurnSound.settingsLoading) {
      ReaderPageTurnSound.settingsLoading = ReaderPageTurnSound.loadFromStore(context).catch((error: Error): void => {
        ReaderPageTurnSound.settingsLoading = null;
        console.warn('[PageTurnSound] load settings failed:', error);
      });
    }
    return ReaderPageTurnSound.settingsLoading;
  }

  private static async loadFromStore(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, ReaderPageTurnSound.STORE_NAME);
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_STYLE, ReaderPageTurnSound.normalizeStyle(
      String(await store.get(ReaderPageTurnSound.KEY_STYLE, ReaderPageTurnSound.DEFAULT_STYLE))));
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_VOLUME, ReaderPageTurnSound.normalizeVolume(
      Number(await store.get(ReaderPageTurnSound.KEY_VOLUME, ReaderPageTurnSound.DEFAULT_VOLUME))));
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_CHAPTER,
      (await store.get(ReaderPageTurnSound.KEY_CHAPTER, true)) !== false);
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_QUIET_WHEN_SILENT,
      (await store.get(ReaderPageTurnSound.KEY_QUIET_WHEN_SILENT, true)) !== false);
  }

  static normalizeStyle(style: string): string {
    return ReaderPageTurnSound.STYLES.includes(style) ? style : ReaderPageTurnSound.DEFAULT_STYLE;
  }

  static normalizeVolume(volume: number): number {
    return Number.isFinite(volume) ? Math.max(0, Math.min(100, Math.round(volume))) :
      ReaderPageTurnSound.DEFAULT_VOLUME;
  }

  static style(): string {
    return ReaderPageTurnSound.normalizeStyle(AppStorage.get<string>(ReaderPageTurnSound.KEY_STYLE) ?? '');
  }

  static volume(): number {
    return ReaderPageTurnSound.normalizeVolume(
      AppStorage.get<number>(ReaderPageTurnSound.KEY_VOLUME) ?? ReaderPageTurnSound.DEFAULT_VOLUME);
  }

  private static chapterSoundOn(): boolean {
    return AppStorage.get<boolean>(ReaderPageTurnSound.KEY_CHAPTER) !== false;
  }

  private static quietWhenSilent(): boolean {
    return AppStorage.get<boolean>(ReaderPageTurnSound.KEY_QUIET_WHEN_SILENT) !== false;
  }

  /** 进阅读页时调用：有哪一类开着就先把当前音色载入，第一下翻页不用等。 */
  static prepare(context: Context): void {
    ReaderPageTurnSound.load(context).then((): Promise<void> => ReaderInputScopes.load(context)).then((): void => {
      if ((AppStorage.get<number>(ReaderInputScopes.KEY_PAGE_TURN_SOUND) ?? 0) === 0) return;
      if (ReaderPageTurnSound.ensurePool()) ReaderPageTurnSound.scheduleIdleRelease();
    }).catch((): void => {});
  }

  /** 改某一类的开关；刚打开时放一声。 */
  static async toggle(context: Context, kind: number, on: boolean): Promise<void> {
    await ReaderPageTurnSound.load(context);
    await ReaderInputScopes.toggle(context, ReaderInputScopes.KEY_PAGE_TURN_SOUND, kind, on);
    if (on) ReaderPageTurnSound.preview(false);
  }

  static async setStyle(context: Context, style: string): Promise<void> {
    const value = ReaderPageTurnSound.normalizeStyle(style);
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_STYLE, value);
    ReaderPageTurnSound.preview(false);
    await ReaderPageTurnSound.save(context, ReaderPageTurnSound.KEY_STYLE, value);
  }

  /** 拖动音量滑条途中 persist 传 false，只改内存；松手再存。 */
  static async setVolume(context: Context, volume: number, persist: boolean): Promise<void> {
    const value = ReaderPageTurnSound.normalizeVolume(volume);
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_VOLUME, value);
    if (!persist) return;
    ReaderPageTurnSound.preview(false);
    await ReaderPageTurnSound.save(context, ReaderPageTurnSound.KEY_VOLUME, value);
  }

  static async setChapterSound(context: Context, on: boolean): Promise<void> {
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_CHAPTER, on);
    if (on) ReaderPageTurnSound.preview(true);
    await ReaderPageTurnSound.save(context, ReaderPageTurnSound.KEY_CHAPTER, on);
  }

  static async setQuietWhenSilent(context: Context, on: boolean): Promise<void> {
    AppStorage.setOrCreate(ReaderPageTurnSound.KEY_QUIET_WHEN_SILENT, on);
    await ReaderPageTurnSound.save(context, ReaderPageTurnSound.KEY_QUIET_WHEN_SILENT, on);
  }

  private static async save(context: Context, key: string, value: preferences.ValueType): Promise<void> {
    const store = await preferences.getPreferences(context, ReaderPageTurnSound.STORE_NAME);
    await store.put(key, value);
    await store.flush();
  }

  static setAppForeground(foreground: boolean): void {
    ReaderPageTurnSound.foreground = foreground;
    if (!foreground) ReaderPageTurnSound.stopAll();
  }

  /** 翻页时调用（ReaderHaptics.pageTurned）。 */
  static pageTurned(kind: number, crossChapter: boolean): void {
    if (!ReaderInputScopes.enabled(ReaderInputScopes.KEY_PAGE_TURN_SOUND, kind)) return;
    if (!ReaderPageTurnSound.foreground || ReaderPageTurnSound.narrating()) return;
    if (ReaderPageTurnSound.quietWhenSilent() && ReaderPageTurnSound.ringerSilenced()) return;
    ReaderPageTurnSound.trigger(crossChapter && ReaderPageTurnSound.chapterSoundOn(),
      ReaderPageTurnSound.PENDING_MAX_MS);
  }

  /** 设置里试听：不看开关、朗读和静音模式。 */
  static preview(chapter: boolean): void {
    ReaderPageTurnSound.lastPlayAt = 0;
    ReaderPageTurnSound.trigger(chapter, ReaderPageTurnSound.PREVIEW_PENDING_MAX_MS);
  }

  private static trigger(chapter: boolean, maxWaitMs: number): void {
    const now = Date.now();
    if (now - ReaderPageTurnSound.lastPlayAt < ReaderPageTurnSound.MIN_GAP_MS) return;
    ReaderPageTurnSound.lastPlayAt = now;
    if (ReaderPageTurnSound.volume() <= 0) return;
    ReaderPageTurnSound.scheduleIdleRelease();
    if (!ReaderPageTurnSound.ensurePool() || !ReaderPageTurnSound.play(chapter)) {
      const pending = new PendingPageTurnSound();
      pending.chapter = chapter;
      pending.at = now;
      pending.maxWaitMs = maxWaitMs;
      ReaderPageTurnSound.pending = pending;
    }
  }

  /** 朗读或听书正在出声（暂停着的不算）。 */
  private static narrating(): boolean {
    return AppStorage.get<boolean>('globalTtsActive') === true && AppStorage.get<boolean>('globalTtsPaused') !== true;
  }

  private static ringerSilenced(): boolean {
    try {
      if (!ReaderPageTurnSound.volumeGroup) {
        ReaderPageTurnSound.volumeGroup = audio.getAudioManager().getVolumeManager()
          .getVolumeGroupManagerSync(audio.DEFAULT_VOLUME_GROUP_ID);
      }
      return ReaderPageTurnSound.volumeGroup.getRingerModeSync() !== audio.AudioRingMode.RINGER_MODE_NORMAL;
    } catch (error) {
      return false;
    }
  }

  /** 当前音色已经在载入或载好就返回 true；换了音色就丢掉旧的重新载入。 */
  private static ensurePool(): boolean {
    const style = ReaderPageTurnSound.style();
    if (ReaderPageTurnSound.poolStyle === style) return true;
    const context = ReaderPageTurnSound.context;
    if (!context) return false;
    ReaderPageTurnSound.releasePool();
    ReaderPageTurnSound.poolStyle = style;
    const generation = ++ReaderPageTurnSound.generation;
    const rendererInfo: audio.AudioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
      rendererFlags: 1
    };
    let creating: Promise<media.SoundPool>;
    try {
      creating = media.createSoundPool(ReaderPageTurnSound.MAX_VOICES + 1, rendererInfo);
    } catch (error) {
      console.warn('[PageTurnSound] sound pool unavailable:', error);
      ReaderPageTurnSound.poolStyle = '';
      return false;
    }
    creating.then((pool: media.SoundPool): void => {
      if (generation !== ReaderPageTurnSound.generation) {
        pool.release().catch((): void => {});
        return;
      }
      ReaderPageTurnSound.pool = pool;
      pool.on('loadComplete', (soundId: number): void => ReaderPageTurnSound.onLoaded(generation, soundId));
      pool.on('error', (error: BusinessError): void => {
        console.warn(`[PageTurnSound] sound pool error: ${error.code} ${error.message}`);
      });
      ReaderPageTurnSound.loadStyle(context, pool, style, generation);
    }).catch((error: Error): void => {
      if (generation !== ReaderPageTurnSound.generation) return;
      console.warn('[PageTurnSound] create sound pool failed:', error);
      ReaderPageTurnSound.poolStyle = '';
    });
    return true;
  }

  private static loadStyle(context: Context, pool: media.SoundPool, style: string, generation: number): void {
    const names: string[] = [];
    for (let i = 1; i <= ReaderPageTurnSound.SINGLE_COUNT; i++) names.push(`${style}_${i}`);
    for (let i = 1; i <= ReaderPageTurnSound.CHAPTER_COUNT; i++) names.push(`${style}_chapter_${i}`);
    names.forEach((name: string, index: number): void => {
      const path = `${ReaderPageTurnSound.RAW_DIR}/${name}.m4a`;
      let fd = -1;
      let offset = 0;
      let length = 0;
      try {
        const raw = context.resourceManager.getRawFdSync(path);
        fd = raw.fd;
        offset = raw.offset;
        length = raw.length;
      } catch (error) {
        console.warn(`[PageTurnSound] open ${path} failed:`, error);
        return;
      }
      pool.load(fd, offset, length).then((soundId: number): void => {
        if (generation !== ReaderPageTurnSound.generation) {
          ReaderPageTurnSound.closeRaw(context, path);
          return;
        }
        ReaderPageTurnSound.rawPaths.set(soundId, path);
        if (index < ReaderPageTurnSound.SINGLE_COUNT) ReaderPageTurnSound.singles.push(soundId);
        else ReaderPageTurnSound.chapters.push(soundId);
        ReaderPageTurnSound.soundSettled(soundId);
      }).catch((error: Error): void => {
        console.warn(`[PageTurnSound] load ${path} failed:`, error);
        ReaderPageTurnSound.closeRaw(context, path);
      });
    });
  }

  private static onLoaded(generation: number, soundId: number): void {
    if (generation !== ReaderPageTurnSound.generation) return;
    ReaderPageTurnSound.ready.add(soundId);
    ReaderPageTurnSound.soundSettled(soundId);
  }

  /** load() 的结果和 loadComplete 都到了：关掉文件，补放等着的那一声。 */
  private static soundSettled(soundId: number): void {
    const path = ReaderPageTurnSound.rawPaths.get(soundId);
    if (!path || !ReaderPageTurnSound.ready.has(soundId)) return;
    if (ReaderPageTurnSound.context) ReaderPageTurnSound.closeRaw(ReaderPageTurnSound.context, path);
    const pending = ReaderPageTurnSound.pending;
    if (!pending) return;
    if (Date.now() - pending.at > pending.maxWaitMs) {
      ReaderPageTurnSound.pending = null;
      return;
    }
    if (ReaderPageTurnSound.play(pending.chapter)) ReaderPageTurnSound.pending = null;
  }

  private static closeRaw(context: Context, path: string): void {
    try {
      context.resourceManager.closeRawFdSync(path);
    } catch (_) {
    }
  }

  /** 挑一个已载好的变体放；一个都没载好返回 false。跨章声没载好时先用单页声。 */
  private static play(chapter: boolean): boolean {
    const pool = ReaderPageTurnSound.pool;
    if (!pool) return false;
    let soundId = -1;
    let isChapter = false;
    if (chapter) {
      soundId = ReaderPageTurnSound.pick(ReaderPageTurnSound.chapters, ReaderPageTurnSound.lastChapter);
      isChapter = soundId >= 0;
      if (isChapter) ReaderPageTurnSound.lastChapter = soundId;
    }
    if (soundId < 0) {
      soundId = ReaderPageTurnSound.pick(ReaderPageTurnSound.singles, ReaderPageTurnSound.lastSingle);
      if (soundId < 0) return false;
      ReaderPageTurnSound.lastSingle = soundId;
    }
    ReaderPageTurnSound.makeRoom();
    // 滑条 0–100 按 1.6 次方换成增益，前半段调得细一些。
    const gain = Math.pow(ReaderPageTurnSound.volume() / 100, 1.6);
    const params: media.PlayParameters = { loop: 0, leftVolume: gain, rightVolume: gain, priority: 1 };
    const startedAt = Date.now();
    pool.play(soundId, params).then((streamId: number): void => {
      if (pool !== ReaderPageTurnSound.pool) return;
      const voice = new PageTurnVoice();
      voice.streamId = streamId;
      voice.volume = gain;
      voice.endsAt = startedAt + (isChapter ? ReaderPageTurnSound.CHAPTER_MS : ReaderPageTurnSound.SINGLE_MS);
      ReaderPageTurnSound.voices.push(voice);
    }).catch((error: Error): void => console.warn('[PageTurnSound] play failed:', error));
    return true;
  }

  /** 从已载好的里随机挑一个，不和上一次相同（只有一个时就是它）。 */
  private static pick(ids: number[], last: number): number {
    const candidates = ids.filter((id: number): boolean => ReaderPageTurnSound.ready.has(id));
    if (candidates.length === 0) return -1;
    if (candidates.length === 1) return candidates[0];
    const others = candidates.filter((id: number): boolean => id !== last);
    return others[Math.floor(Math.random() * others.length)];
  }

  /** 同时最多两声：再来一声时，最早那声先压低、20 毫秒后停掉，免得硬切出“咔”。 */
  private static makeRoom(): void {
    const now = Date.now();
    ReaderPageTurnSound.voices = ReaderPageTurnSound.voices.filter((voice: PageTurnVoice): boolean =>
      voice.endsAt > now);
    while (ReaderPageTurnSound.voices.length >= ReaderPageTurnSound.MAX_VOICES) {
      const oldest = ReaderPageTurnSound.voices.shift() as PageTurnVoice;
      ReaderPageTurnSound.fadeOut(oldest);
    }
  }

  private static fadeOut(voice: PageTurnVoice): void {
    const pool = ReaderPageTurnSound.pool;
    if (!pool) return;
    const low = voice.volume * 0.3;
    pool.setVolume(voice.streamId, low, low).catch((): void => {});
    setTimeout((): void => {
      if (pool === ReaderPageTurnSound.pool) pool.stop(voice.streamId).catch((): void => {});
    }, ReaderPageTurnSound.FADE_STOP_MS);
  }

  private static stopAll(): void {
    const pool = ReaderPageTurnSound.pool;
    const voices = ReaderPageTurnSound.voices;
    ReaderPageTurnSound.voices = [];
    ReaderPageTurnSound.pending = null;
    if (!pool) return;
    const now = Date.now();
    for (const voice of voices) {
      if (voice.endsAt > now) pool.stop(voice.streamId).catch((): void => {});
    }
  }

  private static scheduleIdleRelease(): void {
    if (ReaderPageTurnSound.idleTimer >= 0) clearTimeout(ReaderPageTurnSound.idleTimer);
    ReaderPageTurnSound.idleTimer = setTimeout((): void => {
      ReaderPageTurnSound.idleTimer = -1;
      ReaderPageTurnSound.releasePool();
    }, ReaderPageTurnSound.IDLE_RELEASE_MS);
  }

  private static releasePool(): void {
    ReaderPageTurnSound.generation++;
    const pool = ReaderPageTurnSound.pool;
    const context = ReaderPageTurnSound.context;
    if (context) {
      // 还没等到 loadComplete 的文件在这里关掉。
      ReaderPageTurnSound.rawPaths.forEach((path: string, soundId: number): void => {
        if (!ReaderPageTurnSound.ready.has(soundId)) ReaderPageTurnSound.closeRaw(context, path);
      });
    }
    ReaderPageTurnSound.pool = null;
    ReaderPageTurnSound.poolStyle = '';
    ReaderPageTurnSound.singles = [];
    ReaderPageTurnSound.chapters = [];
    ReaderPageTurnSound.ready.clear();
    ReaderPageTurnSound.rawPaths.clear();
    ReaderPageTurnSound.voices = [];
    ReaderPageTurnSound.pending = null;
    ReaderPageTurnSound.lastSingle = -1;
    ReaderPageTurnSound.lastChapter = -1;
    if (!pool) return;
    try {
      pool.off('loadComplete');
      pool.off('error');
    } catch (_) {
    }
    pool.release().catch((error: Error): void => console.warn('[PageTurnSound] release failed:', error));
  }
}
