import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';

/**
 * 书柜的手动摆放：
 * - order：手动排序的先后（书 `b:<bookUrl>`、分组 `g:<groupId>`），平铺、列表等布局也按它排；没在里面的书接在末尾。
 * - pages：每一页书柜（全部、各类型、各分组、隐私书架，按书架页的 key 分开记）每一层放了什么，一层是一串件的 key
 *   （书、分组同上，摆件 `d:<kind>`）。没记过的页按 order 自动装层。
 * - gaps：手动摆过的页每件左边多空出的宽度（件 key → vp），拖到空处松手就停在那里；没记过的页按层号自动散开。
 * - poses：每本书单独定的摆放（stand 竖放、lean 斜靠、lie 平放、open 固定展开），没有就是“自动”。跟着书走，任何排序都有效。
 *
 * 读到内存里用；改了以后合并成一次写盘。整份随“导出到本地文件”备份（AppDataBackupService 已登记）。
 */
export class ShelfCaseArrangeStore {
  private static readonly STORE_NAME: string = 'shelf_case_arrange';
  private static readonly KEY_ORDER: string = 'order';
  private static readonly KEY_PAGES: string = 'pages';
  private static readonly KEY_POSES: string = 'poses';
  private static readonly KEY_GAPS: string = 'gaps';
  static readonly POSES: string[] = ['stand', 'lean', 'lie', 'open'];
  /** 在别的页面（书架设置）改了摆放时写进 AppStorage 的修订号。 */
  static readonly REVISION_KEY: string = 'shelfCaseArrangeRevision';

  private static order: string[] = [];
  private static pages: Map<string, string[][]> = new Map<string, string[][]>();
  private static poses: Map<string, string> = new Map<string, string>();
  private static gaps: Map<string, Map<string, number>> = new Map<string, Map<string, number>>();
  private static loaded: boolean = false;
  private static saveTimer: number = -1;
  private static rankCache: Map<string, number> | null = null;

  static isLoaded(): boolean {
    return ShelfCaseArrangeStore.loaded;
  }

  static async load(context: Context): Promise<void> {
    if (ShelfCaseArrangeStore.loaded) return;
    try {
      const store = await preferences.getPreferences(context, ShelfCaseArrangeStore.STORE_NAME);
      ShelfCaseArrangeStore.order = ShelfCaseArrangeStore.parseList(
        await store.get(ShelfCaseArrangeStore.KEY_ORDER, '[]') as string);
      ShelfCaseArrangeStore.pages = ShelfCaseArrangeStore.parsePages(
        await store.get(ShelfCaseArrangeStore.KEY_PAGES, '{}') as string);
      ShelfCaseArrangeStore.poses = ShelfCaseArrangeStore.parsePoses(
        await store.get(ShelfCaseArrangeStore.KEY_POSES, '{}') as string);
      ShelfCaseArrangeStore.gaps = ShelfCaseArrangeStore.parseGaps(
        await store.get(ShelfCaseArrangeStore.KEY_GAPS, '{}') as string);
    } catch (e) {
      console.warn('读取书柜摆放失败:', e);
    }
    ShelfCaseArrangeStore.rankCache = null;
    ShelfCaseArrangeStore.loaded = true;
  }

  static pieceKeyOfBook(bookUrl: string): string {
    return `b:${bookUrl}`;
  }

  static pieceKeyOfGroup(groupId: number): string {
    return `g:${groupId}`;
  }

  static pieceKeyOfDeco(kind: string): string {
    return `d:${kind}`;
  }

  /** 手动排序里的名次；没排过的返回 -1。 */
  static rank(key: string): number {
    let ranks = ShelfCaseArrangeStore.rankCache;
    if (!ranks) {
      ranks = new Map<string, number>();
      ShelfCaseArrangeStore.order.forEach((item: string, index: number): void => {
        if (!ranks!.has(item)) ranks!.set(item, index);
      });
      ShelfCaseArrangeStore.rankCache = ranks;
    }
    return ranks.get(key) ?? -1;
  }

  static hasOrder(): boolean {
    return ShelfCaseArrangeStore.order.length > 0;
  }

  static rowsOf(pageKey: string): string[][] | null {
    const rows = ShelfCaseArrangeStore.pages.get(pageKey);
    return rows ? rows.map((row: string[]): string[] => row.slice()) : null;
  }

  /** 这一页记下的空位；没记过返回 null（按层号自动散开）。 */
  static gapsOf(pageKey: string): Map<string, number> | null {
    return ShelfCaseArrangeStore.gaps.get(pageKey) ?? null;
  }

  static poseOf(bookUrl: string): string {
    return ShelfCaseArrangeStore.poses.get(bookUrl) ?? '';
  }

  static posesMap(): Map<string, string> {
    return ShelfCaseArrangeStore.poses;
  }

  static setPose(context: Context, bookUrl: string, pose: string): void {
    if (ShelfCaseArrangeStore.POSES.includes(pose)) ShelfCaseArrangeStore.poses.set(bookUrl, pose);
    else ShelfCaseArrangeStore.poses.delete(bookUrl);
    ShelfCaseArrangeStore.scheduleSave(context);
  }

  /** 第一次切到手动排序：先后就是切换前眼前的顺序。 */
  static startOrder(context: Context, keys: string[]): void {
    ShelfCaseArrangeStore.order = ShelfCaseArrangeStore.unique(keys);
    ShelfCaseArrangeStore.rankCache = null;
    ShelfCaseArrangeStore.scheduleSave(context);
  }

  /**
   * 一页书柜摆好了：记下这一页每层放什么，再把这一页的先后并进 order——这一页的书原来在 order 里占的那些位置，
   * 按新的先后重新填一遍（别的书不动）；order 里还没有的插在这一页里它前面那一件的后面（前面没有就放在这一页
   * 第一件之前，这一页全是新的就接在 order 末尾），保持眼前看到的先后。
   */
  static saveRows(context: Context, pageKey: string, rows: string[][], gaps?: Map<string, number>): void {
    const clean = rows.map((row: string[]): string[] => row.filter((key: string): boolean => key.length > 0))
      .filter((row: string[]): boolean => row.length > 0);
    ShelfCaseArrangeStore.pages.set(pageKey, clean);
    if (gaps) {
      const kept = new Map<string, number>();
      gaps.forEach((gap: number, key: string): void => {
        if (key && gap > 0) kept.set(key, Math.round(gap));
      });
      ShelfCaseArrangeStore.gaps.set(pageKey, kept);
    }
    const seq: string[] = [];
    clean.forEach((row: string[]): void => row.forEach((key: string): void => {
      if (!key.startsWith('d:')) seq.push(key);
    }));
    ShelfCaseArrangeStore.order = ShelfCaseArrangeStore.mergeOrder(ShelfCaseArrangeStore.order, seq);
    ShelfCaseArrangeStore.rankCache = null;
    ShelfCaseArrangeStore.scheduleSave(context);
  }

  static mergeOrder(order: string[], seq: string[]): string[] {
    const inSeq = new Set<string>(seq);
    const inOrder = new Set<string>(order);
    const slots: number[] = [];
    order.forEach((key: string, index: number): void => {
      if (inSeq.has(key)) slots.push(index);
    });
    const known = seq.filter((key: string): boolean => inOrder.has(key));
    const out = order.slice();
    slots.forEach((slot: number, index: number): void => {
      out[slot] = known[index];
    });
    seq.forEach((key: string, index: number): void => {
      if (inOrder.has(key)) return;
      let at = slots.length > 0 ? out.indexOf(known[0]) : out.length;
      for (let before = index - 1; before >= 0; before--) {
        const found = out.indexOf(seq[before]);
        if (found >= 0) {
          at = found + 1;
          break;
        }
      }
      out.splice(at, 0, key);
    });
    return ShelfCaseArrangeStore.unique(out);
  }

  /** “恢复默认摆放”：手动的先后、每页的层、每本书的摆放全部清掉；书架页看着 REVISION_KEY 重排。 */
  static reset(context: Context): void {
    ShelfCaseArrangeStore.order = [];
    ShelfCaseArrangeStore.pages.clear();
    ShelfCaseArrangeStore.poses.clear();
    ShelfCaseArrangeStore.gaps.clear();
    ShelfCaseArrangeStore.rankCache = null;
    ShelfCaseArrangeStore.scheduleSave(context);
    AppStorage.setOrCreate<number>(ShelfCaseArrangeStore.REVISION_KEY, Date.now());
  }

  static isCustomized(): boolean {
    return ShelfCaseArrangeStore.order.length > 0 || ShelfCaseArrangeStore.pages.size > 0 ||
      ShelfCaseArrangeStore.poses.size > 0 || ShelfCaseArrangeStore.gaps.size > 0;
  }

  private static scheduleSave(context: Context): void {
    if (ShelfCaseArrangeStore.saveTimer >= 0) clearTimeout(ShelfCaseArrangeStore.saveTimer);
    ShelfCaseArrangeStore.saveTimer = setTimeout((): void => {
      ShelfCaseArrangeStore.saveTimer = -1;
      ShelfCaseArrangeStore.save(context).catch((e: Error): void => console.warn('保存书柜摆放失败:', e.message));
    }, 400);
  }

  private static async save(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, ShelfCaseArrangeStore.STORE_NAME);
    await store.put(ShelfCaseArrangeStore.KEY_ORDER, JSON.stringify(ShelfCaseArrangeStore.order));
    const pages: Record<string, string[][]> = {};
    ShelfCaseArrangeStore.pages.forEach((rows: string[][], key: string): void => {
      pages[key] = rows;
    });
    await store.put(ShelfCaseArrangeStore.KEY_PAGES, JSON.stringify(pages));
    const poses: Record<string, string> = {};
    ShelfCaseArrangeStore.poses.forEach((pose: string, key: string): void => {
      poses[key] = pose;
    });
    await store.put(ShelfCaseArrangeStore.KEY_POSES, JSON.stringify(poses));
    const gaps: Record<string, Record<string, number>> = {};
    ShelfCaseArrangeStore.gaps.forEach((map: Map<string, number>, key: string): void => {
      const page: Record<string, number> = {};
      map.forEach((gap: number, piece: string): void => {
        page[piece] = gap;
      });
      gaps[key] = page;
    });
    await store.put(ShelfCaseArrangeStore.KEY_GAPS, JSON.stringify(gaps));
    await store.flush();
  }

  private static unique(keys: string[]): string[] {
    const seen = new Set<string>();
    const out: string[] = [];
    for (const key of keys) {
      if (!key || seen.has(key)) continue;
      seen.add(key);
      out.push(key);
    }
    return out;
  }

  private static parseList(raw: string): string[] {
    try {
      const value = JSON.parse(raw || '[]') as Object;
      if (!Array.isArray(value)) return [];
      return (value as Object[]).filter((item: Object): boolean => typeof item === 'string') as string[];
    } catch (_) {
      return [];
    }
  }

  private static parsePages(raw: string): Map<string, string[][]> {
    const out = new Map<string, string[][]>();
    try {
      const value = JSON.parse(raw || '{}') as Record<string, Object>;
      if (!value || typeof value !== 'object') return out;
      Object.keys(value).forEach((key: string): void => {
        const rows = value[key];
        if (!Array.isArray(rows)) return;
        const clean: string[][] = [];
        (rows as Object[]).forEach((row: Object): void => {
          if (!Array.isArray(row)) return;
          const items = (row as Object[]).filter((item: Object): boolean => typeof item === 'string') as string[];
          if (items.length > 0) clean.push(items);
        });
        if (clean.length > 0) out.set(key, clean);
      });
    } catch (_) {
      // 坏数据当没记过。
    }
    return out;
  }

  private static parseGaps(raw: string): Map<string, Map<string, number>> {
    const out = new Map<string, Map<string, number>>();
    try {
      const value = JSON.parse(raw || '{}') as Record<string, Object>;
      if (!value || typeof value !== 'object') return out;
      Object.keys(value).forEach((key: string): void => {
        const page = value[key] as Record<string, Object>;
        if (!page || typeof page !== 'object' || Array.isArray(page)) return;
        const map = new Map<string, number>();
        Object.keys(page).forEach((piece: string): void => {
          const gap = page[piece];
          if (typeof gap === 'number' && isFinite(gap) && gap > 0) map.set(piece, Math.round(gap));
        });
        out.set(key, map);
      });
    } catch (_) {
      // 坏数据当没摆过。
    }
    return out;
  }

  private static parsePoses(raw: string): Map<string, string> {
    const out = new Map<string, string>();
    try {
      const value = JSON.parse(raw || '{}') as Record<string, Object>;
      if (!value || typeof value !== 'object') return out;
      Object.keys(value).forEach((key: string): void => {
        const pose = value[key];
        if (typeof pose === 'string' && ShelfCaseArrangeStore.POSES.includes(pose)) out.set(key, pose);
      });
    } catch (_) {
      // 坏数据当没设过。
    }
    return out;
  }
}
