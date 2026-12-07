import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';

export class RecentTtsEntry {
  bookUrl: string = '';
  /** 当时用的音色名，听页大卡上写“上次朗读 · 音色”。 */
  voice: string = '';
  /** 最近一次开始朗读或换章的时间，听页拿它和有声书的收听时间比谁更近。 */
  time: number = 0;
}

/**
 * 最近朗读过的书（听页“最近朗读”一排和顶部大卡用）。阅读页开始朗读、朗读换章时记一笔，最近的在前，只存本机，
 * 随“阅读进度”一项进本地备份。从听页移除只删这里的记录，书架和阅读进度不动。
 */
export class RecentTtsStore {
  static readonly STORE: string = 'recent_tts_books';
  private static readonly KEY: string = 'books';
  private static readonly LIMIT: number = 20;
  /** 同一本书同一音色在这段时间内重复记录直接跳过；换章频繁时不必每章都写盘。 */
  private static readonly WRITE_INTERVAL_MS: number = 60 * 1000;
  /** 听页监听这个键重新读列表。 */
  static readonly REVISION_KEY: string = 'recentTtsRevision';
  private static cache: RecentTtsEntry[] | null = null;
  private static writes: Promise<void> = Promise.resolve();

  static async list(context: Context): Promise<RecentTtsEntry[]> {
    return (await RecentTtsStore.load(context)).map((entry: RecentTtsEntry): RecentTtsEntry => RecentTtsStore.copy(entry));
  }

  static record(context: Context, bookUrl: string, voice: string): void {
    if (!bookUrl) return;
    RecentTtsStore.writes = RecentTtsStore.writes.then(async (): Promise<void> => {
      const entries = await RecentTtsStore.load(context);
      const now = Date.now();
      const first = entries.length > 0 ? entries[0] : undefined;
      const sameAsFirst = !!first && first.bookUrl === bookUrl && first.voice === (voice || first.voice);
      if (sameAsFirst && first && now - first.time < RecentTtsStore.WRITE_INTERVAL_MS) return;
      const entry = new RecentTtsEntry();
      entry.bookUrl = bookUrl;
      entry.voice = voice || (entries.find((item: RecentTtsEntry): boolean => item.bookUrl === bookUrl)?.voice ?? '');
      entry.time = now;
      const next = [entry].concat(entries.filter((item: RecentTtsEntry): boolean => item.bookUrl !== bookUrl))
        .slice(0, RecentTtsStore.LIMIT);
      await RecentTtsStore.save(context, next, !sameAsFirst);
    }).catch((error: Error): void => {
      console.warn('记录最近朗读失败:', error);
    });
  }

  static remove(context: Context, bookUrl: string): Promise<void> {
    const write = RecentTtsStore.writes.then(async (): Promise<void> => {
      const entries = await RecentTtsStore.load(context);
      const next = entries.filter((item: RecentTtsEntry): boolean => item.bookUrl !== bookUrl);
      if (next.length !== entries.length) await RecentTtsStore.save(context, next, true);
    });
    RecentTtsStore.writes = write.catch(() => {});
    return write;
  }

  private static async load(context: Context): Promise<RecentTtsEntry[]> {
    if (RecentTtsStore.cache) return RecentTtsStore.cache;
    const store = await preferences.getPreferences(context, RecentTtsStore.STORE);
    const raw = await store.get(RecentTtsStore.KEY, '[]');
    RecentTtsStore.cache = RecentTtsStore.parse(typeof raw === 'string' ? raw : '[]');
    return RecentTtsStore.cache;
  }

  /** notify 为假时（同一本书只是时间往后挪）不通知听页重读，免得朗读换章时听页跟着刷新。 */
  private static async save(context: Context, entries: RecentTtsEntry[], notify: boolean): Promise<void> {
    RecentTtsStore.cache = entries;
    const store = await preferences.getPreferences(context, RecentTtsStore.STORE);
    await store.put(RecentTtsStore.KEY, JSON.stringify(entries));
    await store.flush();
    if (notify) {
      AppStorage.setOrCreate(RecentTtsStore.REVISION_KEY, (AppStorage.get<number>(RecentTtsStore.REVISION_KEY) || 0) + 1);
    }
  }

  private static parse(raw: string): RecentTtsEntry[] {
    try {
      const parsed = JSON.parse(raw) as Object;
      if (!Array.isArray(parsed)) return [];
      const result: RecentTtsEntry[] = [];
      for (const item of parsed as Object[]) {
        const record = item as Record<string, Object>;
        if (!record || typeof record['bookUrl'] !== 'string' || !record['bookUrl']) continue;
        const entry = new RecentTtsEntry();
        entry.bookUrl = record['bookUrl'] as string;
        entry.voice = typeof record['voice'] === 'string' ? record['voice'] as string : '';
        entry.time = typeof record['time'] === 'number' ? record['time'] as number : 0;
        result.push(entry);
      }
      return result.slice(0, RecentTtsStore.LIMIT);
    } catch (_) {
      return [];
    }
  }

  private static copy(entry: RecentTtsEntry): RecentTtsEntry {
    const next = new RecentTtsEntry();
    next.bookUrl = entry.bookUrl;
    next.voice = entry.voice;
    next.time = entry.time;
    return next;
  }
}
