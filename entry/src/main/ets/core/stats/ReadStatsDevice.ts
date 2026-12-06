import { Context } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import preferences from '@ohos.data.preferences';
import deviceInfo from '@ohos.deviceInfo';

/**
 * 与账号同步共用安装身份。名称可变，不能作为统计记录的主键。
 *
 * 一个设备号在服务端只能属于一个账号，被移除以后也不能再用。所以这台设备在某个账号下被拒绝时
 * （换了账号登录、或被别的设备移除后又要重新加入），给这个账号另发一个设备号存在这里，安装身份本身不变，
 * 切回原来的账号仍用原来的号。
 */
export class ReadStatsDevice {
  static readonly LEGACY_ID: string = 'legacy-import';
  private static readonly IDENTITY_STORE: string = 'account_device_identity';
  private static readonly LEGACY_STORE: string = 'account_cloud_sync_state';
  private static readonly ID_KEY: string = 'device_id';
  private static readonly OWNER_KEY_PREFIX: string = 'device_id_for_';
  private static pending: Promise<string> | null = null;
  /** 各账号自己的设备号；空串表示查过、没有，用安装身份。 */
  private static ownerIds: Map<string, string> = new Map<string, string>();

  /** ownerId 是登录的账号；不传或没登录时是安装身份。 */
  static async id(context: Context, ownerId: string = ''): Promise<string> {
    const base = await ReadStatsDevice.baseId(context);
    if (!ownerId) return base;
    const known = ReadStatsDevice.ownerIds.get(ownerId);
    if (known !== undefined) return known || base;
    const store = await preferences.getPreferences(context, ReadStatsDevice.IDENTITY_STORE);
    const saved = await store.get(ReadStatsDevice.ownerKey(ownerId), '');
    const own = typeof saved === 'string' ? saved : '';
    ReadStatsDevice.ownerIds.set(ownerId, own);
    return own || base;
  }

  /** 给这个账号换一个新的设备号，落盘以后才返回。 */
  static async renew(context: Context, ownerId: string): Promise<string> {
    if (!ownerId) throw new Error('未登录，不能更换同步设备号');
    const id = util.generateRandomUUID();
    const store = await preferences.getPreferences(context, ReadStatsDevice.IDENTITY_STORE);
    const key = ReadStatsDevice.ownerKey(ownerId);
    const previous = await store.get(key, '');
    await store.put(key, id);
    try {
      await store.flush();
    } catch (error) {
      // 没落盘的号不能用：下次启动读不到它，服务端却已经登记了。
      await store.put(key, typeof previous === 'string' ? previous : '');
      throw error as Error;
    }
    ReadStatsDevice.ownerIds.set(ownerId, id);
    return id;
  }

  private static ownerKey(ownerId: string): string {
    return ReadStatsDevice.OWNER_KEY_PREFIX + ownerId.replace(/[^a-zA-Z0-9_-]/g, '_');
  }

  private static baseId(context: Context): Promise<string> {
    if (!ReadStatsDevice.pending) {
      ReadStatsDevice.pending = ReadStatsDevice.loadId(context).catch((error: Error): never => {
        ReadStatsDevice.pending = null;
        throw error;
      });
    }
    return ReadStatsDevice.pending;
  }

  private static async loadId(context: Context): Promise<string> {
    // Installation identity must outlive resets/rebuilds of the much larger sync-state store.
    // Keep this store out of portable backups: importing it elsewhere would clone this device.
    const store = await preferences.getPreferences(context, ReadStatsDevice.IDENTITY_STORE);
    const existing = await store.get(ReadStatsDevice.ID_KEY, '');
    if (typeof existing === 'string' && existing) {
      // A previous flush may have failed after put updated the in-process preference cache.
      await store.flush();
      return existing;
    }
    const legacyStore = await preferences.getPreferences(context, ReadStatsDevice.LEGACY_STORE);
    const legacyId = await legacyStore.get(ReadStatsDevice.ID_KEY, '');
    const id = typeof legacyId === 'string' && legacyId ? legacyId : util.generateRandomUUID();
    await store.put(ReadStatsDevice.ID_KEY, id);
    await store.flush();
    // Preserve compatibility with old builds; migration must not register a new cloud device.
    if (!legacyId) {
      await legacyStore.put(ReadStatsDevice.ID_KEY, id);
      await legacyStore.flush();
    }
    return id;
  }

  static displayName(): string {
    try {
      return deviceInfo.marketName || deviceInfo.productModel || '本机';
    } catch (_) {
      return '本机';
    }
  }
}
