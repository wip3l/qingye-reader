import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';

/**
 * 视频播放器的画面显示、提前准备下一集、仅 WLAN 时缓冲三项设置显式落盘。
 * PersistentStorage 在 onCreate 时还没有界面实例，改过的值重启后会回到默认，
 * 所以 AppStorage 只负责通知界面，值以这里的 Preferences 为准。
 */
export class VideoPlayerSettingsStore {
  static readonly DISPLAY_MODE_KEY: string = 'videoDisplayMode';
  static readonly PREFETCH_MODE_KEY: string = 'videoPrefetchMode';
  static readonly PREFETCH_WIFI_ONLY_KEY: string = 'videoPrefetchWifiOnly';
  static readonly STORE_NAME: string = 'video_player_settings';
  private static revision: number = 0;
  private static writes: Promise<void> = Promise.resolve();

  static async load(context: Context): Promise<void> {
    const revision = VideoPlayerSettingsStore.revision;
    const store = await preferences.getPreferences(context, VideoPlayerSettingsStore.STORE_NAME);
    const displayMode = await store.get(VideoPlayerSettingsStore.DISPLAY_MODE_KEY, '');
    const prefetchMode = await store.get(VideoPlayerSettingsStore.PREFETCH_MODE_KEY, '');
    const wifiOnly = await store.get(VideoPlayerSettingsStore.PREFETCH_WIFI_ONLY_KEY, '');
    // 启动途中用户已经改过，就不拿旧值盖回去。
    if (revision !== VideoPlayerSettingsStore.revision) return;
    // 首次升级时偏好里没有，沿用旧 PersistentStorage 中仍可读取的值。
    if (typeof displayMode === 'string' && displayMode) {
      AppStorage.setOrCreate<string>(VideoPlayerSettingsStore.DISPLAY_MODE_KEY, displayMode);
    } else {
      await VideoPlayerSettingsStore.saveDisplayMode(context,
        AppStorage.get<string>(VideoPlayerSettingsStore.DISPLAY_MODE_KEY) || 'contain');
    }
    if (typeof prefetchMode === 'string' && prefetchMode) {
      AppStorage.setOrCreate<string>(VideoPlayerSettingsStore.PREFETCH_MODE_KEY, prefetchMode);
    } else {
      await VideoPlayerSettingsStore.savePrefetchMode(context,
        AppStorage.get<string>(VideoPlayerSettingsStore.PREFETCH_MODE_KEY) || 'buffer');
    }
    if (typeof wifiOnly === 'boolean') {
      AppStorage.setOrCreate<boolean>(VideoPlayerSettingsStore.PREFETCH_WIFI_ONLY_KEY, wifiOnly);
    } else {
      await VideoPlayerSettingsStore.savePrefetchWifiOnly(context,
        AppStorage.get<boolean>(VideoPlayerSettingsStore.PREFETCH_WIFI_ONLY_KEY) ?? true);
    }
  }

  static saveDisplayMode(context: Context, mode: string): Promise<void> {
    AppStorage.setOrCreate<string>(VideoPlayerSettingsStore.DISPLAY_MODE_KEY, mode);
    return VideoPlayerSettingsStore.write(context, VideoPlayerSettingsStore.DISPLAY_MODE_KEY, mode);
  }

  static savePrefetchMode(context: Context, mode: string): Promise<void> {
    AppStorage.setOrCreate<string>(VideoPlayerSettingsStore.PREFETCH_MODE_KEY, mode);
    return VideoPlayerSettingsStore.write(context, VideoPlayerSettingsStore.PREFETCH_MODE_KEY, mode);
  }

  static savePrefetchWifiOnly(context: Context, enabled: boolean): Promise<void> {
    AppStorage.setOrCreate<boolean>(VideoPlayerSettingsStore.PREFETCH_WIFI_ONLY_KEY, enabled);
    return VideoPlayerSettingsStore.write(context, VideoPlayerSettingsStore.PREFETCH_WIFI_ONLY_KEY, enabled);
  }

  private static write(context: Context, key: string, value: string | boolean): Promise<void> {
    ++VideoPlayerSettingsStore.revision;
    const write = VideoPlayerSettingsStore.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, VideoPlayerSettingsStore.STORE_NAME);
      await store.put(key, value);
      await store.flush();
    });
    VideoPlayerSettingsStore.writes = write.catch(() => {});
    return write;
  }
}
