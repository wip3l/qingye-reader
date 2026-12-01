import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { Book } from '@legado/sourceengine';

/**
 * 书架设置“继续阅读”的防卡死保护。启动时自动开书前先在磁盘记下这本书，应用正常活过一段时间或正常退到后台
 * 才擦掉。下次启动还看得到记录，说明上次自动开书时卡死或闪退了：这本书在进度变化之前（用户自己打开读过）
 * 不再自动打开，避免每次启动都打开同一本书、再卡死一次。
 */
export class ContinueReadingLaunchGuard {
  private static readonly STORE_NAME: string = 'continue_reading_launch_guard';
  private static readonly KEY_PENDING_URL: string = 'pendingBookUrl';
  private static readonly KEY_PENDING_TIME: string = 'pendingReadTime';
  private static readonly KEY_BLOCKED_URL: string = 'blockedBookUrl';
  private static readonly KEY_BLOCKED_TIME: string = 'blockedReadTime';
  /** 开书后主线程能跑到这么久，就算这次打开没有卡死。 */
  private static readonly SURVIVE_MS: number = 20000;
  private static armed: boolean = false;
  private static timer: number = -1;

  /** 上次自动开书没活下来时，把那本书记成“暂不自动打开”，并返回它的地址；否则返回空串。 */
  static async takeFailedBookUrl(context: Context): Promise<string> {
    const store = await preferences.getPreferences(context, ContinueReadingLaunchGuard.STORE_NAME);
    const url = await store.get(ContinueReadingLaunchGuard.KEY_PENDING_URL, '');
    if (typeof url !== 'string' || !url) return '';
    const time = await store.get(ContinueReadingLaunchGuard.KEY_PENDING_TIME, 0);
    await store.put(ContinueReadingLaunchGuard.KEY_BLOCKED_URL, url);
    await store.put(ContinueReadingLaunchGuard.KEY_BLOCKED_TIME, typeof time === 'number' ? time : 0);
    await store.delete(ContinueReadingLaunchGuard.KEY_PENDING_URL);
    await store.delete(ContinueReadingLaunchGuard.KEY_PENDING_TIME);
    await store.flush();
    return url;
  }

  /** 这本书上次自动打开时卡死过，且之后还没有读过（进度时间没变）。 */
  static async isBlocked(context: Context, book: Book): Promise<boolean> {
    const store = await preferences.getPreferences(context, ContinueReadingLaunchGuard.STORE_NAME);
    const url = await store.get(ContinueReadingLaunchGuard.KEY_BLOCKED_URL, '');
    const time = await store.get(ContinueReadingLaunchGuard.KEY_BLOCKED_TIME, 0);
    return url === book.bookUrl && time === book.durChapterTime;
  }

  /** 自动开书前调用：记录写进磁盘后才返回，开书途中卡死也留得下来。 */
  static async arm(context: Context, book: Book): Promise<void> {
    const store = await preferences.getPreferences(context, ContinueReadingLaunchGuard.STORE_NAME);
    await store.put(ContinueReadingLaunchGuard.KEY_PENDING_URL, book.bookUrl);
    await store.put(ContinueReadingLaunchGuard.KEY_PENDING_TIME, book.durChapterTime);
    await store.flush();
    ContinueReadingLaunchGuard.armed = true;
    ContinueReadingLaunchGuard.timer = setTimeout((): void => {
      ContinueReadingLaunchGuard.timer = -1;
      ContinueReadingLaunchGuard.disarm(context);
    }, ContinueReadingLaunchGuard.SURVIVE_MS);
  }

  /** 主线程还能正常跑到这里（计时到了、或应用正常退到后台），说明这次开书没有卡死。 */
  static disarm(context: Context): void {
    if (!ContinueReadingLaunchGuard.armed) return;
    ContinueReadingLaunchGuard.armed = false;
    if (ContinueReadingLaunchGuard.timer >= 0) {
      clearTimeout(ContinueReadingLaunchGuard.timer);
      ContinueReadingLaunchGuard.timer = -1;
    }
    preferences.getPreferences(context, ContinueReadingLaunchGuard.STORE_NAME).then(async (store) => {
      await store.delete(ContinueReadingLaunchGuard.KEY_PENDING_URL);
      await store.delete(ContinueReadingLaunchGuard.KEY_PENDING_TIME);
      await store.delete(ContinueReadingLaunchGuard.KEY_BLOCKED_URL);
      await store.delete(ContinueReadingLaunchGuard.KEY_BLOCKED_TIME);
      await store.flush();
    }).catch((e: Error): void => console.warn('清除继续阅读启动记录失败:', e));
  }
}
