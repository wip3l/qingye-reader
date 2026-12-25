import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { NativeRegex } from '@legado/sourceengine';

/**
 * 实验室 › 快速正则：书源正文替换规则与阅读净化的正则改由原生执行（见内核的 NativeRegex），默认开；
 * 用户自己关掉过的保持关闭。只存本机，不参与备份和云同步。规则在 TaskPool 里执行，看不到这里的开关，
 * 由 ReaderContentPreprocessor 在主线程读 NativeRegex.mode() 后传进任务。
 */
export class FastRegexStore {
  static readonly KEY: string = 'labFastRegex';
  private static readonly STORE: string = 'source_lab_settings';

  static async load(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, FastRegexStore.STORE);
    FastRegexStore.apply((await store.get(FastRegexStore.KEY, true)) !== false);
  }

  static async save(context: Context, value: boolean): Promise<void> {
    const store = await preferences.getPreferences(context, FastRegexStore.STORE);
    await store.put(FastRegexStore.KEY, value);
    await store.flush();
    FastRegexStore.apply(value);
  }

  private static apply(value: boolean): void {
    NativeRegex.enabled = value;
    AppStorage.setOrCreate(FastRegexStore.KEY, value);
  }
}
