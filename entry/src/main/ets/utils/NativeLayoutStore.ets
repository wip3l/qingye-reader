import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';

/**
 * 实验室 › 原生排版：翻页阅读的分页改由原生排版先量段落（见 ReaderV2NativeLayout），默认关。
 * 只存本机，不参与备份和云同步。这里只读写开关并发布到 AppStorage，不引用阅读器模块，启动时加载不拖慢冷启动；
 * 分页器每排一份文档开头经 ReaderV2NativeLayout 读一次。
 */
export class NativeLayoutStore {
  static readonly KEY: string = 'labNativeLayout';
  private static readonly STORE: string = 'source_lab_settings';

  static async load(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, NativeLayoutStore.STORE);
    NativeLayoutStore.apply((await store.get(NativeLayoutStore.KEY, false)) === true);
  }

  static async save(context: Context, value: boolean): Promise<void> {
    const store = await preferences.getPreferences(context, NativeLayoutStore.STORE);
    await store.put(NativeLayoutStore.KEY, value);
    await store.flush();
    NativeLayoutStore.apply(value);
  }

  static enabled(): boolean {
    return AppStorage.get<boolean>(NativeLayoutStore.KEY) === true;
  }

  private static apply(value: boolean): void {
    AppStorage.setOrCreate(NativeLayoutStore.KEY, value);
  }
}
