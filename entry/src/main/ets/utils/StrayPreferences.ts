import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';

/**
 * 首选项按上下文分目录：应用级上下文（getApplicationContext）和页面、UIAbility 的不是同一处。备份与恢复按页面上下文
 * 读写，要进备份的设置都得存在页面这边。早先误存进应用级目录的，用到之前调一次 adopt 搬过来。
 */
export class StrayPreferences {
  /** 已经搬过、或本来就没有时只是看一眼。页面这边已有的键以页面的为准；没搬成的留在原处，下次再试。 */
  static async adopt(context: Context, storeName: string): Promise<void> {
    try {
      const app = context.getApplicationContext();
      if (!app || !app.preferencesDir || app.preferencesDir === context.preferencesDir) return;
      const stray = await preferences.getPreferences(app, storeName);
      const values = await stray.getAll() as Record<string, preferences.ValueType>;
      const keys = Object.keys(values);
      if (keys.length === 0) return;
      const store = await preferences.getPreferences(context, storeName);
      for (const key of keys) {
        if (!(await store.has(key))) await store.put(key, values[key]);
      }
      await store.flush();
      await preferences.deletePreferences(app, storeName);
    } catch (error) {
      console.warn(`搬回首选项 ${storeName} 失败:`, error);
    }
  }
}
