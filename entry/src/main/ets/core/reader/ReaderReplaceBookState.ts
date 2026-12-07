import { Book, ReadConfig } from '@legado/sourceengine';

/**
 * 每本书单独的替换净化开关，存在书的 readConfig 里（`replaceRuleState`：'on' / 'off'），跟着书走备份、云同步和换源。
 *
 * - 没有这个字段的是新书（新加入书架、第一次打开、临时阅读），默认不启用。内核的 ReadConfig.useReplaceRule 默认是 true，
 *   而且 setPageAnim 等方法会随手新建 ReadConfig，所以不能拿它来区分新书。
 * - 升级前已有的书由数据库迁移补成 'on'（原来 useReplaceRule 为 false 的补成 'off'）；之后写库时没有字段的书补成 'off'。
 * - 从备份、云同步收到没有这个字段的记录，来自旧版客户端的已有书，按 useReplaceRule 推导（{@link withLegacyState}）。
 * - 开关时同时改 useReplaceRule，导出给 Android 阅读时含义一致。
 *
 * 关掉时这本书完全显示原文：用户规则和内置的移除标题、移除重复标题、智能分段都不执行（ReaderReplaceRuleStore 判定）。
 * 规则页的“只对勾选类型的书执行”仍是总闸：类型没勾选时，本书开着也不执行用户规则。
 */
export class ReaderReplaceBookState {
  static readonly KEY: string = 'replaceRuleState';
  static readonly ON: string = 'on';
  static readonly OFF: string = 'off';

  /** 这本书开着替换净化。book 为空（不针对某本书的预览）按开着算，保持原来的判定。 */
  static isOn(book: Book | null | undefined): boolean {
    if (!book) return true;
    return ReaderReplaceBookState.stateOf(book.readConfig) === ReaderReplaceBookState.ON;
  }

  /** readConfig 里记的状态；没有记过返回空串。 */
  static stateOf(config: ReadConfig | null | undefined): string {
    if (!config) return '';
    const value = (config as unknown as Record<string, unknown>)[ReaderReplaceBookState.KEY];
    return value === ReaderReplaceBookState.ON || value === ReaderReplaceBookState.OFF ? value : '';
  }

  static set(book: Book, on: boolean): void {
    const config = ReaderReplaceBookState.ensureConfig(book);
    (config as unknown as Record<string, unknown>)[ReaderReplaceBookState.KEY] =
      on ? ReaderReplaceBookState.ON : ReaderReplaceBookState.OFF;
    config.useReplaceRule = on;
  }

  /** 写库前调用：还没记过状态的（新书）记成关。 */
  static ensureStored(book: Book): void {
    if (ReaderReplaceBookState.stateOf(book.readConfig)) return;
    ReaderReplaceBookState.set(book, false);
  }

  /**
   * 旧版客户端或升级前的记录：没有状态字段时按 useReplaceRule 补上（缺省视为开）。
   * 返回同一个对象；config 为空时新建一份记成开。
   */
  static withLegacyState(config: ReadConfig | null | undefined): ReadConfig {
    const target: ReadConfig = config ?? ReaderReplaceBookState.blankConfig();
    if (ReaderReplaceBookState.stateOf(target)) return target;
    const on = target.useReplaceRule !== false;
    (target as unknown as Record<string, unknown>)[ReaderReplaceBookState.KEY] =
      on ? ReaderReplaceBookState.ON : ReaderReplaceBookState.OFF;
    target.useReplaceRule = on;
    return target;
  }

  /** 数据库迁移用：readConfig 原文补上旧状态后的新原文；已有状态或无法解析时返回空串（不用改）。 */
  static migrateRaw(raw: string): string {
    let config: ReadConfig | null = null;
    if (raw && raw !== 'null') {
      try {
        config = JSON.parse(raw) as ReadConfig;
      } catch (_) {
        return '';
      }
    }
    if (config && typeof config !== 'object') return '';
    if (ReaderReplaceBookState.stateOf(config)) return '';
    return JSON.stringify(ReaderReplaceBookState.withLegacyState(config));
  }

  private static ensureConfig(book: Book): ReadConfig {
    if (!book.readConfig) {
      book.readConfig = ReaderReplaceBookState.blankConfig();
    }
    return book.readConfig;
  }

  private static blankConfig(): ReadConfig {
    return new ReadConfig();
  }
}
