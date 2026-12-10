import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';

/**
 * 书架检查更新成功的时间（书籍地址 → 毫秒），只给打开应用、回到前台时的静默检查判断“不久前查过”用。
 * 不用书本的 lastCheckTime：开书重取详情、加入书架、云同步恢复的书都会把它写成“现在”，
 * 静默检查就把这些书当成刚查过跳过了。手动下拉不看这里，照常全部检查。
 */
export class ShelfRefreshCheckStore {
  private static readonly STORE_NAME: string = 'shelf_refresh_checked';
  private static readonly KEY: string = 'checked';
  /** 超过这个时间的记录读入时丢掉，免得删掉的书一直留在里面。 */
  private static readonly KEEP_MS: number = 7 * 24 * 60 * 60 * 1000;
  private static times: Map<string, number> | null = null;
  private static loading: Promise<Map<string, number>> | null = null;
  private static writes: Promise<void> = Promise.resolve();

  static async load(context: Context): Promise<Map<string, number>> {
    if (ShelfRefreshCheckStore.times) return ShelfRefreshCheckStore.times;
    if (!ShelfRefreshCheckStore.loading) {
      ShelfRefreshCheckStore.loading = ShelfRefreshCheckStore.read(context);
    }
    return ShelfRefreshCheckStore.loading;
  }

  private static async read(context: Context): Promise<Map<string, number>> {
    const times = new Map<string, number>();
    try {
      const store = await preferences.getPreferences(context, ShelfRefreshCheckStore.STORE_NAME);
      const raw = await store.get(ShelfRefreshCheckStore.KEY, '');
      if (typeof raw === 'string' && raw) {
        const keepSince = Date.now() - ShelfRefreshCheckStore.KEEP_MS;
        const parsed = JSON.parse(raw) as Record<string, number>;
        Object.keys(parsed).forEach((url: string): void => {
          const time = Number(parsed[url]);
          if (Number.isFinite(time) && time > keepSince) times.set(url, time);
        });
      }
    } catch (error) {
      console.warn('读取书架检查时间失败:', error);
    }
    // 读取期间已经记下的新时间以内存为准。
    const current = ShelfRefreshCheckStore.times;
    if (current) current.forEach((time: number, url: string): void => { times.set(url, time); });
    ShelfRefreshCheckStore.times = times;
    return times;
  }

  static checkedAt(times: Map<string, number>, url: string): number {
    return times.get(url) ?? 0;
  }

  /** 这本书刚在书架检查里查成功。只记在内存，flush 时一起写盘。 */
  static mark(url: string, time: number): void {
    if (!url) return;
    if (!ShelfRefreshCheckStore.times) ShelfRefreshCheckStore.times = new Map<string, number>();
    ShelfRefreshCheckStore.times.set(url, time);
  }

  static flush(context: Context): Promise<void> {
    const times = ShelfRefreshCheckStore.times;
    if (!times) return Promise.resolve();
    const record: Record<string, number> = {};
    times.forEach((time: number, url: string): void => { record[url] = time; });
    const text = JSON.stringify(record);
    const write = ShelfRefreshCheckStore.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ShelfRefreshCheckStore.STORE_NAME);
      await store.put(ShelfRefreshCheckStore.KEY, text);
      await store.flush();
    });
    ShelfRefreshCheckStore.writes = write.catch((error: Error): void => {
      console.warn('保存书架检查时间失败:', error);
    });
    return ShelfRefreshCheckStore.writes;
  }
}
