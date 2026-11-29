import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { ReadWorkMergeGroup, ReadWorkMerges } from '../core/stats/ReadStatsSummary';
import { ReadWorkMergeLink, ReadWorkMergeState } from '../core/stats/ReadWorkMergeSync';
import { CloudSyncChangeTracker } from '../account/CloudSyncChangeTracker';

/**
 * 阅读记录的手动合并关系，以及同名提示里点过“不是同一本”的书名。
 * 随数据备份走，也随“阅读数据”云同步（按作品逐项，见 ReadWorkMergeSync）；每次都读盘，恢复备份后不用另外通知。
 */
export class ReadWorkMergeStore {
  static readonly STORE_NAME: string = 'read_stats_merges';
  private static readonly KEY_GROUPS: string = 'groups';
  private static readonly KEY_IGNORED_TITLES: string = 'ignoredTitles';
  /** 云同步收到、所在组还没凑齐的作品，见 ReadWorkMergeState.orphans。 */
  private static readonly KEY_SYNC_ORPHANS: string = 'syncOrphans';
  /** 云端改了合并关系后递增，阅读统计页据此重读。与统计云同步共用一个键。 */
  static readonly STORAGE_REVISION: string = 'readingStatsCloudRevision';
  private static writes: Promise<void> = Promise.resolve();

  static async load(context: Context): Promise<ReadWorkMergeGroup[]> {
    try {
      await ReadWorkMergeStore.writes;
      const store = await preferences.getPreferences(context, ReadWorkMergeStore.STORE_NAME);
      const raw = await store.get(ReadWorkMergeStore.KEY_GROUPS, '[]');
      return ReadWorkMerges.parse(typeof raw === 'string' ? raw : '[]');
    } catch (error) {
      console.warn('读取阅读记录合并关系失败:', error);
      return [];
    }
  }

  static async save(context: Context, groups: ReadWorkMergeGroup[]): Promise<void> {
    await ReadWorkMergeStore.put(context, ReadWorkMergeStore.KEY_GROUPS, JSON.stringify(groups));
    CloudSyncChangeTracker.markDataChanged();
  }

  static async loadState(context: Context): Promise<ReadWorkMergeState> {
    const state = new ReadWorkMergeState();
    state.groups = await ReadWorkMergeStore.load(context);
    try {
      const store = await preferences.getPreferences(context, ReadWorkMergeStore.STORE_NAME);
      const raw = await store.get(ReadWorkMergeStore.KEY_SYNC_ORPHANS, '[]');
      const parsed = JSON.parse(typeof raw === 'string' ? raw : '[]') as Object;
      if (Array.isArray(parsed)) {
        state.orphans = (parsed as ReadWorkMergeLink[]).filter((item: ReadWorkMergeLink): boolean =>
          !!item && typeof item.work === 'string' && !!item.work && typeof item.main === 'string' && !!item.main)
          .map((item: ReadWorkMergeLink): ReadWorkMergeLink => {
            const link = new ReadWorkMergeLink();
            link.work = item.work;
            link.main = item.main;
            link.name = typeof item.name === 'string' ? item.name : '';
            link.author = typeof item.author === 'string' ? item.author : '';
            return link;
          });
      }
    } catch (error) {
      console.warn('读取阅读记录合并同步暂存失败:', error);
    }
    return state;
  }

  /** 云同步写回；不标记本机改动（远端应用期间本来也不记）。 */
  static async saveState(context: Context, state: ReadWorkMergeState): Promise<void> {
    await ReadWorkMergeStore.put(context, ReadWorkMergeStore.KEY_GROUPS, JSON.stringify(state.groups));
    await ReadWorkMergeStore.put(context, ReadWorkMergeStore.KEY_SYNC_ORPHANS, JSON.stringify(state.orphans));
    ReadWorkMergeStore.notifyChanged();
  }

  static notifyChanged(): void {
    AppStorage.setOrCreate(ReadWorkMergeStore.STORAGE_REVISION,
      (AppStorage.get<number>(ReadWorkMergeStore.STORAGE_REVISION) || 0) + 1);
  }

  static async loadIgnoredTitles(context: Context): Promise<string[]> {
    try {
      await ReadWorkMergeStore.writes;
      const store = await preferences.getPreferences(context, ReadWorkMergeStore.STORE_NAME);
      const raw = await store.get(ReadWorkMergeStore.KEY_IGNORED_TITLES, '[]');
      const parsed = JSON.parse(typeof raw === 'string' ? raw : '[]') as Object;
      if (!Array.isArray(parsed)) return [];
      return (parsed as Object[]).filter((item: Object): boolean => typeof item === 'string') as string[];
    } catch (error) {
      console.warn('读取阅读记录同名提示设置失败:', error);
      return [];
    }
  }

  static async saveIgnoredTitles(context: Context, titles: string[]): Promise<void> {
    await ReadWorkMergeStore.put(context, ReadWorkMergeStore.KEY_IGNORED_TITLES, JSON.stringify(titles));
    CloudSyncChangeTracker.markDataChanged();
  }

  private static put(context: Context, key: string, value: string): Promise<void> {
    const write = ReadWorkMergeStore.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReadWorkMergeStore.STORE_NAME);
      await store.put(key, value);
      await store.flush();
    });
    ReadWorkMergeStore.writes = write.catch(() => {});
    return write;
  }
}
