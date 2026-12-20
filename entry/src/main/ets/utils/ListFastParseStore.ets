import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { HtmlTable } from '@legado/sourceengine';

/**
 * 实验室 › 列表快速解析：书源（原生格式与兼容格式）的网页目录、搜索、发现列表整页交给原生解析（见内核的 HtmlTable），默认关。
 * 只存本机，不参与备份和云同步。书源在主线程上执行，所以只需要在这里把开关交给内核。
 */
export class ListFastParseStore {
  static readonly KEY: string = 'labListFastParse';
  private static readonly STORE: string = 'source_lab_settings';

  static async load(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, ListFastParseStore.STORE);
    ListFastParseStore.apply((await store.get(ListFastParseStore.KEY, false)) === true);
  }

  static async save(context: Context, value: boolean): Promise<void> {
    const store = await preferences.getPreferences(context, ListFastParseStore.STORE);
    await store.put(ListFastParseStore.KEY, value);
    await store.flush();
    ListFastParseStore.apply(value);
  }

  private static apply(value: boolean): void {
    HtmlTable.enabled = value;
    AppStorage.setOrCreate(ListFastParseStore.KEY, value);
  }
}
