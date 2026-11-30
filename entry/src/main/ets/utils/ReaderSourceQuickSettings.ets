import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { BookSource, BookSourceLoginItem, BookSourceScriptRunner, NativeSourceService,
  NativeVarItem } from '@legado/sourceengine';
import { AppDatabase } from '../model/data/AppDatabase';
import { ExploreResultCache } from './ExploreResultCache';

/** 书源卡里一项设置的画法：开关、分段按钮或下拉菜单。 */
export type ReaderSourceQuickKind = 'switch' | 'segment' | 'menu';

export class ReaderSourceQuickItem {
  /** 普通书源是 loginUi 项的 name，原生书源是变量 key；也是写回和固定时用的标识。 */
  key: string = '';
  label: string = '';
  kind: ReaderSourceQuickKind = 'segment';
  /** 开关：[关的值, 开的值]；分段和下拉：全部选项。 */
  options: string[] = [];
  value: string = '';
  pinned: boolean = false;
}

export class ReaderSourceQuickModel {
  /** 能在书源卡里一点就改的项，已按“用户固定的在前、其余按书源里的顺序”排好。 */
  items: ReaderSourceQuickItem[] = [];
  /** 只能去完整设置页改的项（输入框、按钮、改了要跑脚本的选项、原生书源的登录与动作）。 */
  otherCount: number = 0;
  /** 设置界面由脚本现算出来，阅读页里读不出控件，只能去完整设置页。 */
  dynamic: boolean = false;
  native: boolean = false;

  hasAnything(): boolean {
    return this.items.length > 0 || this.otherCount > 0 || this.dynamic;
  }
}

/**
 * 阅读页书源卡里的“书源设置”：把书源自己开放的选项按类型分出能就地改的部分。
 *
 * - 普通书源读 loginUi：不带 action 的 toggle、select 能就地改；输入框、按钮、改了要执行脚本的选项
 *   要用书源管理里的登录运行环境，阅读页只给入口。写回的是同一份 loginInfo，两边看到的一致。
 * - 原生书源读变量：有固定选项、不是密钥的变量能就地改，写回书源变量；没有选项的变量当输入项。
 * - 选项不超过 3 个且字短的画成分段按钮，否则画下拉菜单；两态 toggle 画开关。
 */
export class ReaderSourceQuickSettings {
  static readonly CARD_LIMIT: number = 3;
  private static readonly SEGMENT_MAX_OPTIONS: number = 3;
  private static readonly SEGMENT_MAX_OPTION_CHARS: number = 5;
  private static readonly SEGMENT_MAX_TOTAL_CHARS: number = 12;

  static build(source: BookSource | null, pins: string[]): ReaderSourceQuickModel {
    const model = new ReaderSourceQuickModel();
    if (!source) return model;
    if (NativeSourceService.isNative(source)) {
      model.native = true;
      ReaderSourceQuickSettings.collectNative(source, model);
    } else {
      ReaderSourceQuickSettings.collectLegado(source, model);
    }
    ReaderSourceQuickSettings.applyPins(model, pins);
    return model;
  }

  /** 卡片收起时显示的几项：固定的优先，最多 CARD_LIMIT 项。 */
  static cardItems(model: ReaderSourceQuickModel): ReaderSourceQuickItem[] {
    return model.items.slice(0, ReaderSourceQuickSettings.CARD_LIMIT);
  }

  static isOn(item: ReaderSourceQuickItem): boolean {
    return item.options.length > 1 && item.value === item.options[1];
  }

  /** 书源的登录与变量状态，用来判断从完整设置页回来后有没有改过。 */
  static snapshot(source: BookSource | null): string {
    if (!source) return '';
    return `${source.variable || ''}\n${source.loginHeader || ''}\n${source.loginInfo || ''}`;
  }

  /**
   * 写回一项设置，同时改内存里的书源对象：阅读引擎拿的就是这个对象，刷新本章时直接用新值。
   */
  static async apply(context: Context, source: BookSource, item: ReaderSourceQuickItem, value: string): Promise<void> {
    if (NativeSourceService.isNative(source)) {
      const vars: NativeVarItem[] = NativeSourceService.varItems(source).map((entry: NativeVarItem): NativeVarItem =>
        entry.key === item.key ?
          { key: entry.key, label: entry.label, options: entry.options, value: value, secret: entry.secret } : entry);
      const variable = NativeSourceService.variableWithValues(source, vars);
      await AppDatabase.getInstance().updateBookSourceVariable(source.bookSourceUrl, variable);
      source.variable = variable;
      await ExploreResultCache.invalidateSources(context, [source.bookSourceUrl]);
      return;
    }
    const loginInfo = ReaderSourceQuickSettings.withLoginValue(source.loginInfo || '', item.key, value);
    await AppDatabase.getInstance().updateBookSourceLoginRuntime(source.bookSourceUrl,
      source.variable, source.loginHeader, loginInfo);
    source.loginInfo = loginInfo;
  }

  /** 从库里读回登录与变量状态，写进内存里的书源对象（完整设置页改的是库里那份）。 */
  static async reloadRuntime(source: BookSource): Promise<boolean> {
    const before = ReaderSourceQuickSettings.snapshot(source);
    const stored = await AppDatabase.getInstance().getBookSource(source.bookSourceUrl);
    if (!stored) return false;
    source.variable = stored.variable;
    source.loginHeader = stored.loginHeader;
    source.loginInfo = stored.loginInfo;
    return ReaderSourceQuickSettings.snapshot(source) !== before;
  }

  /** 只改这一项，其余键（包括运行时状态）原样保留。 */
  private static withLoginValue(json: string, key: string, value: string): string {
    let record: Record<string, Object> = {};
    try {
      const parsed = JSON.parse(json || '{}') as Object;
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) record = parsed as Record<string, Object>;
    } catch (_) {
      record = {};
    }
    record[key] = value;
    return JSON.stringify(record);
  }

  private static loginValues(json: string): Record<string, string> {
    const values: Record<string, string> = {};
    try {
      const parsed = JSON.parse(json || '{}') as Object;
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return values;
      const record = parsed as Record<string, Object>;
      for (const key of Object.keys(record)) {
        const raw = record[key];
        if (raw === null || raw === undefined || typeof raw === 'object') continue;
        values[key] = String(raw);
      }
    } catch (_) {
    }
    return values;
  }

  private static collectLegado(source: BookSource, model: ReaderSourceQuickModel): void {
    const items: BookSourceLoginItem[] = BookSourceScriptRunner.loginItems(source);
    if (items.length === 0) {
      model.dynamic = !!BookSourceScriptRunner.dynamicLoginUiScript(source);
      return;
    }
    const stored = ReaderSourceQuickSettings.loginValues(source.loginInfo || '');
    for (const item of items) {
      const type = (item.type || '').toLowerCase();
      const choice = type === 'toggle' || type === 'select';
      if (!choice || item.action) {
        model.otherCount++;
        continue;
      }
      const quick = new ReaderSourceQuickItem();
      quick.key = item.name;
      const viewName = (item.viewName || '').trim().replace(/^(['"])(.*)\1$/, '$2').trim();
      quick.label = viewName || item.name;
      const current = stored[item.name] !== undefined ? stored[item.name] :
        (item.value || item.defaultValue || (item.chars.length > 0 ? item.chars[0] : ''));
      if (type === 'toggle' && item.chars.length <= 2) {
        const off = item.chars.length > 0 ? item.chars[0] : 'false';
        const on = item.chars.length > 1 ? item.chars[1] : 'true';
        quick.kind = 'switch';
        quick.options = [off, on];
        // 和书源管理里一样：只有两个字符时按第二个算“开”，否则认常见的真值写法。
        const isOn = item.chars.length > 1 ? current.trim() === on :
          /^(?:true|1|on|yes|enabled|enable|开启|已开启|✅)$/i.test(current.trim());
        quick.value = isOn ? on : off;
      } else {
        if (item.chars.length === 0) {
          model.otherCount++;
          continue;
        }
        quick.options = item.chars.slice();
        quick.value = quick.options.indexOf(current.trim()) >= 0 ? current.trim() : quick.options[0];
        quick.kind = ReaderSourceQuickSettings.choiceKind(quick.options);
      }
      model.items.push(quick);
    }
  }

  private static collectNative(source: BookSource, model: ReaderSourceQuickModel): void {
    for (const item of NativeSourceService.varItems(source)) {
      if (item.secret === true || item.options.length < 2) {
        model.otherCount++;
        continue;
      }
      const quick = new ReaderSourceQuickItem();
      quick.key = item.key;
      quick.label = item.label || item.key;
      quick.options = item.options.slice();
      quick.value = quick.options.indexOf(item.value) >= 0 ? item.value : quick.options[0];
      quick.kind = ReaderSourceQuickSettings.choiceKind(quick.options);
      model.items.push(quick);
    }
    if (NativeSourceService.loginSpec(source)) model.otherCount++;
  }

  private static choiceKind(options: string[]): ReaderSourceQuickKind {
    if (options.length > ReaderSourceQuickSettings.SEGMENT_MAX_OPTIONS) return 'menu';
    let total = 0;
    for (const option of options) {
      if (option.length > ReaderSourceQuickSettings.SEGMENT_MAX_OPTION_CHARS) return 'menu';
      total += option.length;
    }
    return total > ReaderSourceQuickSettings.SEGMENT_MAX_TOTAL_CHARS ? 'menu' : 'segment';
  }

  private static applyPins(model: ReaderSourceQuickModel, pins: string[]): void {
    const pinned: ReaderSourceQuickItem[] = [];
    for (const key of pins) {
      const found = model.items.find((item: ReaderSourceQuickItem): boolean => item.key === key);
      if (found && !found.pinned) {
        found.pinned = true;
        pinned.push(found);
      }
    }
    if (pinned.length === 0) return;
    model.items = pinned.concat(model.items.filter((item: ReaderSourceQuickItem): boolean => !item.pinned));
  }
}

/** 用户把哪些设置项固定到阅读页书源卡：按书源地址存，值是设置项标识的列表（先固定的在前）。 */
export class ReaderSourceCardPinStore {
  static readonly STORE_NAME: string = 'reader_source_card_pins';
  private static writes: Promise<void> = Promise.resolve();

  static async load(context: Context, bookSourceUrl: string): Promise<string[]> {
    if (!bookSourceUrl) return [];
    try {
      const store = await preferences.getPreferences(context, ReaderSourceCardPinStore.STORE_NAME);
      const raw = await store.get(bookSourceUrl, '[]');
      const parsed = JSON.parse(String(raw || '[]')) as Object;
      if (!Array.isArray(parsed)) return [];
      return (parsed as Object[]).map((value: Object): string => String(value)).filter((value: string) => !!value);
    } catch (error) {
      console.warn('读取书源卡固定项失败:', error);
      return [];
    }
  }

  static save(context: Context, bookSourceUrl: string, keys: string[]): Promise<void> {
    const write = ReaderSourceCardPinStore.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderSourceCardPinStore.STORE_NAME);
      if (keys.length === 0) {
        await store.delete(bookSourceUrl);
      } else {
        await store.put(bookSourceUrl, JSON.stringify(keys));
      }
      await store.flush();
    });
    ReaderSourceCardPinStore.writes = write.catch(() => {});
    return write;
  }
}
