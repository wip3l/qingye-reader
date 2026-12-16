import { Book } from '@legado/sourceengine';
import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { BookshelfSortHelper } from './BookshelfSortHelper';
import { BookIdentity } from './BookIdentity';
import { compareText } from '../platform/TextCompare';

/**
 * 封面模式“固定”下每本书用第几张封面。
 *
 * 先按加入书架的先后给每本书记一个序号（slot），记下来就不再变：排序方式、打开书改变阅读时间、置顶
 * （会改 shelfModifiedTime）都不影响；删书后它的序号空出来，给下一本新加入的书用。按作品（书名+作者+类型）记，
 * 换源不换封面；认不出作品的（本地书等）按 bookUrl 记。
 *
 * 封面再按张数分别记一份（indexOf）：第一次遇到某个张数时，按序号先后每本书先拿 序号 % 张数 那张，那张已经
 * 比别的用得多（比如删过书后留下的序号 3 和 35 碰上 32 张）就换到用得最少的一张；记下来以后不再变，新加的书
 * 也拿用得最少的。删书后用得最多和最少的差到两次以上时，把多的那张上最后加入的书挪过去。这样书架上的书
 * 不超过封面张数时各不相同，多了也平均着重复。浅深两套张数相同时同一本书落在同一张上。
 *
 * 不在书架上的书没有序号，调用方退回按书哈希。进程内单例；桌面卡片进程只读不写。
 */
export class ShelfCoverSlots {
  private static readonly STORE_NAME: string = 'shelf_cover_slots';
  private static readonly KEY_SLOTS: string = 'slots';
  /** BookCover 监听它重算封面。 */
  static readonly REVISION_KEY: string = 'shelfCoverSlotRevision';
  private static readonly KEY_ASSIGNED: string = 'assigned';
  /** 最多记几种张数（换过很多主题、图集时只留最近用过的）。 */
  private static readonly MAX_COUNTS: number = 6;
  private static slots: Map<string, number> = new Map<string, number>();
  /** 张数 → 作品 → 第几张；Map 的先后即最近用过的先后（越后越新）。 */
  private static assigned: Map<number, Map<string, number>> = new Map<number, Map<string, number>>();
  /** 已按当前书架对过的张数；书架上的书有增减时清空，下次取用时重新对。 */
  private static reconciled: Set<number> = new Set<number>();
  private static loading: Promise<void> | null = null;
  /** 只有主应用（调过 sync）才写回存储。 */
  private static saveContext: Context | null = null;
  private static saveTimer: number = -1;

  /** 这本书在 count 张封面里固定用第几张；不在书架上（或张数不到两张）返回 -1。 */
  static indexOf(book: Book, count: number): number {
    if (!book || count <= 1) return -1;
    const key = ShelfCoverSlots.keyOf(book);
    if (!key || !ShelfCoverSlots.slots.has(key)) return -1;
    const assigned = ShelfCoverSlots.assignedFor(count);
    const index = assigned.get(key);
    return index === undefined ? -1 : index;
  }

  private static assignedFor(count: number): Map<string, number> {
    let assigned = ShelfCoverSlots.assigned.get(count);
    if (assigned && ShelfCoverSlots.reconciled.has(count)) return assigned;
    if (!assigned) assigned = new Map<string, number>();
    const changed = ShelfCoverSlots.reconcile(assigned, count);
    // 重新放到最后，记作最近用过；超出上限时丢掉最久没用的张数。
    ShelfCoverSlots.assigned.delete(count);
    ShelfCoverSlots.assigned.set(count, assigned);
    let pruned = false;
    while (ShelfCoverSlots.assigned.size > ShelfCoverSlots.MAX_COUNTS) {
      const oldest = ShelfCoverSlots.assigned.keys().next().value as number;
      ShelfCoverSlots.assigned.delete(oldest);
      ShelfCoverSlots.reconciled.delete(oldest);
      pruned = true;
    }
    ShelfCoverSlots.reconciled.add(count);
    if (changed || pruned) ShelfCoverSlots.scheduleSave();
    return assigned;
  }

  /** 按当前书架补齐、去掉已不在书架上的书，再把用得太多的挪开；有改动返回 true。 */
  private static reconcile(assigned: Map<string, number>, count: number): boolean {
    let changed = false;
    const keys: string[] = [];
    ShelfCoverSlots.slots.forEach((_: number, key: string) => keys.push(key));
    keys.sort((a: string, b: string) => (ShelfCoverSlots.slots.get(a) ?? 0) - (ShelfCoverSlots.slots.get(b) ?? 0));
    const usage: number[] = new Array<number>(count).fill(0);
    const stale: string[] = [];
    assigned.forEach((index: number, key: string) => {
      if (!ShelfCoverSlots.slots.has(key) || index < 0 || index >= count) {
        stale.push(key);
      } else {
        usage[index]++;
      }
    });
    for (const key of stale) {
      assigned.delete(key);
      changed = true;
    }
    for (const key of keys) {
      if (assigned.has(key)) continue;
      const preferred = (ShelfCoverSlots.slots.get(key) ?? 0) % count;
      const index = ShelfCoverSlots.leastUsed(usage, preferred);
      assigned.set(key, index);
      usage[index]++;
      changed = true;
    }
    // 删书后可能一张用了两次、另一张没人用：把多的那张上最后加入的书挪到用得最少的一张。
    for (let guard = 0; guard < keys.length; guard++) {
      let most = 0;
      let least = 0;
      for (let index = 1; index < count; index++) {
        if (usage[index] > usage[most]) most = index;
        if (usage[index] < usage[least]) least = index;
      }
      if (usage[most] - usage[least] < 2) break;
      let latest = '';
      for (const key of keys) {
        if (assigned.get(key) === most) latest = key;
      }
      if (!latest) break;
      const target = ShelfCoverSlots.leastUsed(usage, (ShelfCoverSlots.slots.get(latest) ?? 0) % count);
      assigned.set(latest, target);
      usage[most]--;
      usage[target]++;
      changed = true;
    }
    return changed;
  }

  /** preferred 那张用得最少就用它，否则从它往后找第一张用得最少的。 */
  private static leastUsed(usage: number[], preferred: number): number {
    let min = usage[0];
    for (const used of usage) {
      if (used < min) min = used;
    }
    for (let step = 0; step < usage.length; step++) {
      const index = (preferred + step) % usage.length;
      if (usage[index] === min) return index;
    }
    return preferred;
  }

  /** shelfBooks 是书架上的全部书（含隐私书架、暂时隐藏的网页书源书）；不在其中的记录会被清掉。 */
  static async sync(context: Context, shelfBooks: Book[]): Promise<void> {
    await ShelfCoverSlots.ensureLoaded(context);
    ShelfCoverSlots.saveContext = context;
    const present = new Set<string>();
    const pending: Book[] = [];
    for (const book of shelfBooks) {
      const key = ShelfCoverSlots.keyOf(book);
      if (!key || present.has(key)) continue;
      present.add(key);
      if (!ShelfCoverSlots.slots.has(key)) pending.push(book);
    }
    let changed = false;
    ShelfCoverSlots.slots.forEach((_: number, key: string) => {
      if (!present.has(key)) changed = true;
    });
    if (changed) {
      const kept = new Map<string, number>();
      ShelfCoverSlots.slots.forEach((slot: number, key: string) => {
        if (present.has(key)) kept.set(key, slot);
      });
      ShelfCoverSlots.slots = kept;
    }
    if (pending.length > 0) {
      pending.sort((a: Book, b: Book) =>
        BookshelfSortHelper.getBookAddTime(a) - BookshelfSortHelper.getBookAddTime(b) ||
          compareText(a.name, b.name, 'zh-Hans-CN-u-co-pinyin') || a.bookUrl.localeCompare(b.bookUrl));
      const used = new Set<number>();
      ShelfCoverSlots.slots.forEach((slot: number) => used.add(slot));
      let next = 0;
      for (const book of pending) {
        while (used.has(next)) next++;
        ShelfCoverSlots.slots.set(ShelfCoverSlots.keyOf(book), next);
        used.add(next);
      }
      changed = true;
    }
    if (!changed) return;
    // 各张数的分配下次取用时按新书架重新对；书架页看着 REVISION_KEY 重算封面。
    ShelfCoverSlots.reconciled.clear();
    AppStorage.setOrCreate<number>(ShelfCoverSlots.REVISION_KEY,
      (AppStorage.get<number>(ShelfCoverSlots.REVISION_KEY) || 0) + 1);
    await ShelfCoverSlots.save();
  }

  private static scheduleSave(): void {
    if (!ShelfCoverSlots.saveContext || ShelfCoverSlots.saveTimer >= 0) return;
    ShelfCoverSlots.saveTimer = setTimeout(() => {
      ShelfCoverSlots.saveTimer = -1;
      ShelfCoverSlots.save();
    }, 500);
  }

  private static async save(): Promise<void> {
    const context = ShelfCoverSlots.saveContext;
    if (!context) return;
    if (ShelfCoverSlots.saveTimer >= 0) {
      clearTimeout(ShelfCoverSlots.saveTimer);
      ShelfCoverSlots.saveTimer = -1;
    }
    try {
      const store = await preferences.getPreferences(context, ShelfCoverSlots.STORE_NAME);
      const record: Record<string, number> = {};
      ShelfCoverSlots.slots.forEach((slot: number, key: string) => record[key] = slot);
      const assignedRecord: Record<string, Record<string, number>> = {};
      ShelfCoverSlots.assigned.forEach((assigned: Map<string, number>, count: number) => {
        const entry: Record<string, number> = {};
        assigned.forEach((index: number, key: string) => entry[key] = index);
        assignedRecord[String(count)] = entry;
      });
      await store.put(ShelfCoverSlots.KEY_SLOTS, JSON.stringify(record));
      await store.put(ShelfCoverSlots.KEY_ASSIGNED, JSON.stringify(assignedRecord));
      await store.flush();
    } catch (e) {
      console.warn('保存固定封面序号失败:', e);
    }
  }

  /** 桌面卡片进程里没人调 sync，出数据前从存储重读，卡片上的固定封面才和书架一致。 */
  static async reload(context: Context): Promise<void> {
    ShelfCoverSlots.loading = ShelfCoverSlots.load(context);
    await ShelfCoverSlots.loading;
  }

  private static ensureLoaded(context: Context): Promise<void> {
    if (!ShelfCoverSlots.loading) ShelfCoverSlots.loading = ShelfCoverSlots.load(context);
    return ShelfCoverSlots.loading;
  }

  private static async load(context: Context): Promise<void> {
    try {
      const store = await preferences.getPreferences(context, ShelfCoverSlots.STORE_NAME);
      const raw = await store.get(ShelfCoverSlots.KEY_SLOTS, '') as string;
      if (!raw) return;
      const record = JSON.parse(raw) as Record<string, number>;
      const slots = new Map<string, number>();
      Object.keys(record).forEach((key: string) => {
        const slot = record[key];
        if (typeof slot === 'number' && Number.isInteger(slot) && slot >= 0) slots.set(key, slot);
      });
      ShelfCoverSlots.slots = slots;
      const assignedMap = new Map<number, Map<string, number>>();
      const assignedRaw = await store.get(ShelfCoverSlots.KEY_ASSIGNED, '') as string;
      if (assignedRaw) {
        const assignedRecord = JSON.parse(assignedRaw) as Record<string, Record<string, number>>;
        Object.keys(assignedRecord).forEach((countText: string) => {
          const count = Number(countText);
          const entry = assignedRecord[countText];
          if (!Number.isInteger(count) || count <= 1 || !entry || typeof entry !== 'object') return;
          const assigned = new Map<string, number>();
          Object.keys(entry).forEach((key: string) => {
            const index = entry[key];
            if (typeof index === 'number' && Number.isInteger(index) && index >= 0 && index < count) {
              assigned.set(key, index);
            }
          });
          assignedMap.set(count, assigned);
        });
      }
      ShelfCoverSlots.assigned = assignedMap;
      ShelfCoverSlots.reconciled.clear();
    } catch (e) {
      console.warn('读取固定封面序号失败:', e);
    }
  }

  private static keyOf(book: Book): string {
    return BookIdentity.workKeyOf(book) || book.bookUrl || '';
  }
}
