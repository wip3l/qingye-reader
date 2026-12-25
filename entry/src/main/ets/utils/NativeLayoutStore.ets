import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import deviceInfo from '@ohos.deviceInfo';

/**
 * 实验室 › 原生排版：翻页阅读的分页改由原生排版先量段落（见 ReaderV2NativeLayout）。
 * 只存本机，不参与备份和云同步。这里只读写开关并发布到 AppStorage，不引用阅读器模块，启动时加载不拖慢冷启动；
 * 分页器每排一份文档开头经 ReaderV2NativeLayout 读一次。
 *
 * 排版在原生代码里崩溃时没法退回原来的方式，整个应用会退出，再进同一章可能又崩：下次启动 CrashReportStore 收到
 * 崩溃事件，认出当时正在原生排版就调 disableAfterCrash 关掉它。
 */
export class NativeLayoutStore {
  static readonly KEY: string = 'labNativeLayout';
  private static readonly STORE: string = 'source_lab_settings';
  /** 没动过开关的用户默认开不开。 */
  private static readonly DEFAULT_ON: boolean = false;
  /** 默认打开只对比对过断页的系统版本生效，更低的版本要用户自己打开。 */
  private static readonly DEFAULT_MIN_API: number = 26;

  static async load(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, NativeLayoutStore.STORE);
    NativeLayoutStore.apply(await NativeLayoutStore.read(store));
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

  /** 上次在原生排版里闪退：开着就关掉并存下来。返回这次有没有真的关（本来就关着时为 false）。 */
  static async disableAfterCrash(context: Context): Promise<boolean> {
    const store = await preferences.getPreferences(context, NativeLayoutStore.STORE);
    if (!(await NativeLayoutStore.read(store))) return false;
    await NativeLayoutStore.save(context, false);
    return true;
  }

  private static async read(store: preferences.Preferences): Promise<boolean> {
    const fallback = NativeLayoutStore.DEFAULT_ON && deviceInfo.sdkApiVersion >= NativeLayoutStore.DEFAULT_MIN_API;
    return (await store.get(NativeLayoutStore.KEY, fallback)) === true;
  }

  private static apply(value: boolean): void {
    AppStorage.setOrCreate(NativeLayoutStore.KEY, value);
  }
}
