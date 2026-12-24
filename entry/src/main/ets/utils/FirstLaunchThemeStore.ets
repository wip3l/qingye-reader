import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { SyncPreferenceBaseline } from '../account/SyncPreferenceBaseline';
import { AppThemeSettingsStore } from './AppThemeSettingsStore';
import { InstallState } from './InstallState';

/**
 * 全新安装后第一次从桌面打开时，先让用户在素笺和简约之间选一套主题，再选一种书架布局（pages/ThemeWelcome）。
 *
 * 该不该问在装好后的第一次启动就写盘定下来：“是不是新装机”只有那一次判断得准。老用户升级、换机克隆过来的数据
 * 直接记成不用问。从文件、卡片、快捷方式进来的那次不打断，留到下次正常打开。
 * 出现次数在显示之前写盘，最多 MAX_SHOWN 次：没选就退出的人之后按默认主题走，选择页万一出问题也不会每次启动都挡在前面。
 */
export class FirstLaunchThemeStore {
  private static readonly STORE_NAME: string = 'first_launch_theme';
  private static readonly KEY_STATE: string = 'state';
  private static readonly KEY_SHOWN: string = 'shownCount';
  private static readonly STATE_PENDING: string = 'pending';
  private static readonly STATE_DONE: string = 'done';
  private static readonly MAX_SHOWN: number = 2;
  private static pending: boolean = false;
  private static shown: number = 0;

  /** 启动时调用一次；首屏等它读完再决定进哪一页。 */
  static async load(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, FirstLaunchThemeStore.STORE_NAME);
    const state = await store.get(FirstLaunchThemeStore.KEY_STATE, '');
    if (state === FirstLaunchThemeStore.STATE_DONE) return;
    if (state !== FirstLaunchThemeStore.STATE_PENDING) {
      const ask = await FirstLaunchThemeStore.firstRun(context);
      await store.put(FirstLaunchThemeStore.KEY_STATE,
        ask ? FirstLaunchThemeStore.STATE_PENDING : FirstLaunchThemeStore.STATE_DONE);
      await store.flush();
      FirstLaunchThemeStore.pending = ask;
      return;
    }
    const shown = await store.get(FirstLaunchThemeStore.KEY_SHOWN, 0);
    FirstLaunchThemeStore.shown = typeof shown === 'number' ? shown : 0;
    // 已经登录过的，主题以账号同步的为准。
    await AccountSessionStore.load(context);
    if (FirstLaunchThemeStore.shown >= FirstLaunchThemeStore.MAX_SHOWN || AccountSessionStore.isLoggedIn()) {
      await FirstLaunchThemeStore.finish(context, true);
      return;
    }
    FirstLaunchThemeStore.pending = true;
  }

  /** 还没选过，而且仍在用默认主题（中途自己换过主题就不用再问）。 */
  static shouldAsk(): boolean {
    return FirstLaunchThemeStore.pending &&
      (AppStorage.get<string>(AppThemeSettingsStore.KEY_THEME_ID) || AppThemeSettingsStore.DEFAULT_THEME_ID) ===
        AppThemeSettingsStore.DEFAULT_THEME_ID;
  }

  /** 显示选择页之前调用，先把次数写进磁盘。 */
  static async noteShown(context: Context): Promise<void> {
    FirstLaunchThemeStore.shown++;
    const store = await preferences.getPreferences(context, FirstLaunchThemeStore.STORE_NAME);
    await store.put(FirstLaunchThemeStore.KEY_SHOWN, FirstLaunchThemeStore.shown);
    await store.flush();
  }

  /** 选好了（在选择页或主题页应用过一套主题），以后不再问；在主题库换好主题、没选布局就退出的，布局按默认。 */
  static async finish(context: Context, force: boolean = false): Promise<void> {
    if (!FirstLaunchThemeStore.pending && !force) return;
    FirstLaunchThemeStore.pending = false;
    const store = await preferences.getPreferences(context, FirstLaunchThemeStore.STORE_NAME);
    await store.put(FirstLaunchThemeStore.KEY_STATE, FirstLaunchThemeStore.STATE_DONE);
    await store.flush();
  }

  private static async firstRun(context: Context): Promise<boolean> {
    return InstallState.neverUpdated() && !await SyncPreferenceBaseline.checked(context) &&
      !await AppThemeSettingsStore.hasStoredTheme(context);
  }
}
