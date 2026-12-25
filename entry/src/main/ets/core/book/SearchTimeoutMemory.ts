import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { BookSource } from '@legado/sourceengine';

/**
 * 记住上次搜索时等到超时的书源，下次排到最后再搜；正常答复过一次（哪怕没有结果）就回到原来的位置。
 * 只影响先后，不会跳过任何书源。超过 KEEP_MS 的记录作废，站点恢复后不必等用户耐心搜到最后才翻身。
 */
export class SearchTimeoutMemory {
  /** 请求至少等了这么久才算超时；域名解析失败、连接被拒这类当场就失败的不占名额，不必往后排。 */
  static readonly TIMEOUT_MS: number = 8000;
  private static readonly STORE_NAME: string = 'search_source_timeouts';
  private static readonly KEY_SOURCES: string = 'sources';
  private static readonly KEEP_MS: number = 7 * 24 * 60 * 60 * 1000;
  private static readonly MAX_SOURCES: number = 3000;
  private static context: Context | null = null;
  /** 书源地址 → 最近一次超时的时间。 */
  private static timeouts: Map<string, number> = new Map();
  private static loading: Promise<void> | null = null;
  private static dirty: boolean = false;

  /** 启动时绑定 UIAbility 的上下文，不读盘；第一次搜索时再读。 */
  static bindContext(context: Context): void {
    SearchTimeoutMemory.context = context;
  }

  /** 读一次盘；读不出来当作没有记录，不影响搜索。 */
  static load(): Promise<void> {
    if (!SearchTimeoutMemory.loading) SearchTimeoutMemory.loading = SearchTimeoutMemory.read();
    return SearchTimeoutMemory.loading;
  }

  /** 上次超时的书源挪到最后，两部分各自保持原来的先后。 */
  static order(sources: BookSource[]): BookSource[] {
    if (SearchTimeoutMemory.timeouts.size === 0) return sources;
    const now = Date.now();
    const ready: BookSource[] = [];
    const late: BookSource[] = [];
    for (const source of sources) {
      const at = SearchTimeoutMemory.timeouts.get(source.bookSourceUrl || '');
      if (at !== undefined && now - at < SearchTimeoutMemory.KEEP_MS) late.push(source);
      else ready.push(source);
    }
    return late.length > 0 ? ready.concat(late) : sources;
  }

  static note(sourceUrl: string, timedOut: boolean): void {
    if (!sourceUrl) return;
    // 先删再放：Map 按插入顺序，超出上限时从最旧的删起。
    const known = SearchTimeoutMemory.timeouts.delete(sourceUrl);
    if (timedOut) SearchTimeoutMemory.timeouts.set(sourceUrl, Date.now());
    if (timedOut || known) SearchTimeoutMemory.dirty = true;
  }

  /** 搜索结束后调用：这次有变化才写回。 */
  static async save(): Promise<void> {
    const context = SearchTimeoutMemory.context;
    if (!context || !SearchTimeoutMemory.dirty) return;
    SearchTimeoutMemory.dirty = false;
    const now = Date.now();
    const rows: Array<Array<string | number>> = [];
    SearchTimeoutMemory.timeouts.forEach((at: number, url: string): void => {
      if (now - at < SearchTimeoutMemory.KEEP_MS) rows.push([url, at]);
    });
    try {
      const store = await preferences.getPreferences(context, SearchTimeoutMemory.STORE_NAME);
      await store.put(SearchTimeoutMemory.KEY_SOURCES, JSON.stringify(rows.slice(-SearchTimeoutMemory.MAX_SOURCES)));
      await store.flush();
    } catch (e) {
      console.warn('[SearchTimeout] 保存超时书源失败:', e);
    }
  }

  private static async read(): Promise<void> {
    const context = SearchTimeoutMemory.context;
    if (!context) return;
    try {
      const store = await preferences.getPreferences(context, SearchTimeoutMemory.STORE_NAME);
      const raw = await store.get(SearchTimeoutMemory.KEY_SOURCES, '');
      const rows = typeof raw === 'string' && raw ? JSON.parse(raw) as Array<Array<string | number>> : [];
      if (!Array.isArray(rows)) return;
      for (const row of rows) {
        if (!Array.isArray(row) || row.length !== 2) continue;
        const url = String(row[0] || '');
        const at = Number(row[1]);
        if (url && Number.isFinite(at)) SearchTimeoutMemory.timeouts.set(url, at);
      }
    } catch (e) {
      console.warn('[SearchTimeout] 读取超时书源失败:', e);
    }
  }
}
