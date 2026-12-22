import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { ReaderDeviceLayout, ReaderDeviceLayouts, ReaderLayoutValues } from '../core/reader/ReaderDeviceLayout';

/** 云端存着的一台设备的排版。 */
export class DeviceLayoutRecord {
  deviceId: string = '';
  /** 同步设备列表里的名字（用户可以改名），取不到时用那台设备上传时带的名字。 */
  name: string = '';
  layout: ReaderDeviceLayout = new ReaderDeviceLayout();
}

/** 本机这份排版的上传状态。各项都是 ReaderDeviceLayouts.contentKey。 */
export class DeviceLayoutOwnState {
  contentKey: string = '';
  /** 内容上次变化的时间，作为上传内容里的 updatedAt。 */
  changedAt: number = 0;
  uploadedKey: string = '';
  uploadedAt: number = 0;
  /** 在别的设备上被删掉的那份内容；排版没再改过就不重新存上去。 */
  removedKey: string = '';
}

/** 换排版之前本机一套主题的排版，供“换回去”。 */
export class DeviceLayoutPreviousEntry {
  profileId: string = '';
  layout: ReaderLayoutValues = new ReaderLayoutValues();
  bodyFontFamily: string = '';
  titleFontFamily: string = '';
}

export class DeviceLayoutPrevious {
  sourceName: string = '';
  savedAt: number = 0;
  entries: DeviceLayoutPreviousEntry[] = [];
}

class DeviceLayoutState {
  devices: Record<string, ReaderDeviceLayout> = {};
  names: Record<string, string> = {};
  own: DeviceLayoutOwnState = new DeviceLayoutOwnState();
  pendingDeletes: string[] = [];
  /** 首次同步已开始，还没问过“用哪台设备的排版”。 */
  askPending: boolean = false;
  /** 从头拉取过一遍云端数据。旧版本的客户端会跳过不认识的类型，升级后要重新拉一次才看得到别的设备。 */
  pullStarted: boolean = false;
  pulled: boolean = false;
}

/**
 * 各设备排版的本地存档：其他设备的排版（云端的副本）、本机这份的上传状态、待删除的设备，按账号分开存；
 * “换回去”用的旧排版只跟这台设备走，不分账号。
 */
export class DeviceLayoutStore {
  private static readonly STORE_NAME: string = 'reader_device_layouts';
  private static readonly KEY_STATE_PREFIX: string = 'state_';
  private static readonly KEY_PREVIOUS: string = 'previous';
  static readonly PREVIOUS_KEEP_MS: number = 7 * 24 * 60 * 60 * 1000;
  /** 列表内容变了就加一，页面据此刷新。 */
  static readonly STORAGE_REVISION: string = 'readerDeviceLayoutRevision';
  private static states: Map<string, DeviceLayoutState> = new Map<string, DeviceLayoutState>();
  private static writeQueue: Promise<void> = Promise.resolve();

  /** 其他设备的排版，最近更新的在前；正在删除的不列出来。 */
  static async others(context: Context, userId: string, ownDeviceId: string): Promise<DeviceLayoutRecord[]> {
    const state = await DeviceLayoutStore.load(context, userId);
    const result: DeviceLayoutRecord[] = [];
    for (const deviceId of Object.keys(state.devices)) {
      if (deviceId === ownDeviceId || state.pendingDeletes.includes(deviceId)) continue;
      const record = new DeviceLayoutRecord();
      record.deviceId = deviceId;
      record.layout = state.devices[deviceId];
      record.name = state.names[deviceId] || record.layout.deviceName ||
        ReaderDeviceLayouts.kindLabel(record.layout.deviceKind);
      result.push(record);
    }
    return result.sort((left: DeviceLayoutRecord, right: DeviceLayoutRecord): number =>
      right.layout.updatedAt - left.layout.updatedAt);
  }

  /** 收到别的设备的排版。用户正要删它（那台设备又更新了一次）时照删，不放回列表，返回 false。 */
  static async receive(context: Context, userId: string, deviceId: string,
    layout: ReaderDeviceLayout): Promise<boolean> {
    const state = await DeviceLayoutStore.load(context, userId);
    if (state.pendingDeletes.includes(deviceId)) return false;
    state.devices[deviceId] = layout;
    await DeviceLayoutStore.save(context, userId, state);
    DeviceLayoutStore.notifyChanged();
    return true;
  }

  /** 云端已经没有这台设备的排版（别的设备删的，或本机的删除已被接受）。 */
  static async forget(context: Context, userId: string, deviceId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    DeviceLayoutStore.dropDevice(state, deviceId);
    state.pendingDeletes = state.pendingDeletes.filter((id: string): boolean => id !== deviceId);
    await DeviceLayoutStore.save(context, userId, state);
    DeviceLayoutStore.notifyChanged();
  }

  static async requestDelete(context: Context, userId: string, deviceId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    if (!state.pendingDeletes.includes(deviceId)) state.pendingDeletes.push(deviceId);
    await DeviceLayoutStore.save(context, userId, state);
    DeviceLayoutStore.notifyChanged();
  }

  static async pendingDeletes(context: Context, userId: string): Promise<Set<string>> {
    return new Set<string>((await DeviceLayoutStore.load(context, userId)).pendingDeletes);
  }

  static async own(context: Context, userId: string): Promise<DeviceLayoutOwnState> {
    return (await DeviceLayoutStore.load(context, userId)).own;
  }

  /** 记下本机当前内容，返回它上次变化的时间。 */
  static async noteOwnContent(context: Context, userId: string, contentKey: string): Promise<number> {
    const state = await DeviceLayoutStore.load(context, userId);
    if (state.own.contentKey !== contentKey || state.own.changedAt <= 0) {
      state.own.contentKey = contentKey;
      state.own.changedAt = Date.now();
      await DeviceLayoutStore.save(context, userId, state);
    }
    return state.own.changedAt;
  }

  /** 云端收下了本机这份。上传的就是 noteOwnContent 最后记下的内容，同步一轮一轮排着做，中间不会变。 */
  static async confirmUploaded(context: Context, userId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    state.own.uploadedKey = state.own.contentKey;
    state.own.uploadedAt = Date.now();
    state.own.removedKey = '';
    await DeviceLayoutStore.save(context, userId, state);
    DeviceLayoutStore.notifyChanged();
  }

  static async ownRemoved(context: Context, userId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    state.own.removedKey = state.own.uploadedKey || state.own.contentKey;
    state.own.uploadedKey = '';
    state.own.uploadedAt = 0;
    await DeviceLayoutStore.save(context, userId, state);
    DeviceLayoutStore.notifyChanged();
  }

  /** 本机换了同步设备号：旧号下那份就是本机自己的，删掉，按新号重新存。 */
  static async deviceRenewed(context: Context, userId: string, previousId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    if (state.own.uploadedKey && !state.pendingDeletes.includes(previousId)) state.pendingDeletes.push(previousId);
    state.own = new DeviceLayoutOwnState();
    await DeviceLayoutStore.save(context, userId, state);
  }

  static async saveNames(context: Context, userId: string, names: Record<string, string>): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    let changed = false;
    // 移除了的设备不在新列表里，继续用以前记下的名字。
    for (const deviceId of Object.keys(names)) {
      if (!names[deviceId] || state.names[deviceId] === names[deviceId]) continue;
      state.names[deviceId] = names[deviceId];
      changed = true;
    }
    if (!changed) return;
    await DeviceLayoutStore.save(context, userId, state);
    DeviceLayoutStore.notifyChanged();
  }

  /** 一轮同步开始。fromStart 表示从头拉取，initial 表示这台设备第一次同步。 */
  static async syncStarted(context: Context, userId: string, fromStart: boolean, initial: boolean): Promise<void> {
    if (!fromStart && !initial) return;
    const state = await DeviceLayoutStore.load(context, userId);
    if (fromStart) state.pullStarted = true;
    if (initial) state.askPending = true;
    await DeviceLayoutStore.save(context, userId, state);
  }

  /** 一轮同步把云端变更都收完了。云端没有别的设备的排版时不用再问。 */
  static async syncFinished(context: Context, userId: string, ownDeviceId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    const askPending = state.askPending &&
      Object.keys(state.devices).some((deviceId: string): boolean => deviceId !== ownDeviceId);
    const pulled = state.pulled || state.pullStarted;
    if (askPending === state.askPending && pulled === state.pulled && !state.pullStarted) return;
    state.askPending = askPending;
    state.pulled = pulled;
    state.pullStarted = false;
    await DeviceLayoutStore.save(context, userId, state);
  }

  static async pulled(context: Context, userId: string): Promise<boolean> {
    return (await DeviceLayoutStore.load(context, userId)).pulled;
  }

  static async askPending(context: Context, userId: string): Promise<boolean> {
    const state = await DeviceLayoutStore.load(context, userId);
    // 首次同步还没收完时先不问，这时列表可能不全。
    return state.askPending && !state.pullStarted;
  }

  static async clearAsk(context: Context, userId: string): Promise<void> {
    const state = await DeviceLayoutStore.load(context, userId);
    if (!state.askPending) return;
    state.askPending = false;
    await DeviceLayoutStore.save(context, userId, state);
  }

  static async previous(context: Context): Promise<DeviceLayoutPrevious | null> {
    const store = await preferences.getPreferences(context, DeviceLayoutStore.STORE_NAME);
    const raw = await store.get(DeviceLayoutStore.KEY_PREVIOUS, '');
    if (typeof raw !== 'string' || !raw) return null;
    try {
      const parsed = JSON.parse(raw) as DeviceLayoutPrevious;
      if (!parsed || !Array.isArray(parsed.entries) || parsed.entries.length === 0) return null;
      return Date.now() - parsed.savedAt < DeviceLayoutStore.PREVIOUS_KEEP_MS ? parsed : null;
    } catch (e) {
      return null;
    }
  }

  static async savePrevious(context: Context, previous: DeviceLayoutPrevious | null): Promise<void> {
    const store = await preferences.getPreferences(context, DeviceLayoutStore.STORE_NAME);
    if (previous) await store.put(DeviceLayoutStore.KEY_PREVIOUS, JSON.stringify(previous));
    else await store.delete(DeviceLayoutStore.KEY_PREVIOUS);
    await store.flush();
  }

  private static dropDevice(state: DeviceLayoutState, deviceId: string): void {
    const devices: Record<string, ReaderDeviceLayout> = {};
    const names: Record<string, string> = {};
    for (const id of Object.keys(state.devices)) if (id !== deviceId) devices[id] = state.devices[id];
    for (const id of Object.keys(state.names)) if (id !== deviceId) names[id] = state.names[id];
    state.devices = devices;
    state.names = names;
  }

  private static notifyChanged(): void {
    AppStorage.setOrCreate(DeviceLayoutStore.STORAGE_REVISION,
      (AppStorage.get<number>(DeviceLayoutStore.STORAGE_REVISION) || 0) + 1);
  }

  private static stateKey(userId: string): string {
    return DeviceLayoutStore.KEY_STATE_PREFIX + ((userId || '').trim().replace(/[^a-zA-Z0-9_-]/g, '_') || 'guest');
  }

  private static async load(context: Context, userId: string): Promise<DeviceLayoutState> {
    const key = DeviceLayoutStore.stateKey(userId);
    const cached = DeviceLayoutStore.states.get(key);
    if (cached) return cached;
    const store = await preferences.getPreferences(context, DeviceLayoutStore.STORE_NAME);
    const raw = await store.get(key, '');
    // 等存储时别处可能已经读好并改过，以那一份为准。
    const loaded = DeviceLayoutStore.states.get(key);
    if (loaded) return loaded;
    const state = DeviceLayoutStore.parse(typeof raw === 'string' ? raw : '');
    DeviceLayoutStore.states.set(key, state);
    return state;
  }

  private static save(context: Context, userId: string, state: DeviceLayoutState): Promise<void> {
    const key = DeviceLayoutStore.stateKey(userId);
    const raw = JSON.stringify(state);
    const next = DeviceLayoutStore.writeQueue.catch((): void => {
    }).then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, DeviceLayoutStore.STORE_NAME);
      await store.put(key, raw);
      await store.flush();
    });
    DeviceLayoutStore.writeQueue = next;
    return next;
  }

  private static parse(raw: string): DeviceLayoutState {
    const state = new DeviceLayoutState();
    if (!raw) return state;
    try {
      const source = JSON.parse(raw) as DeviceLayoutState;
      if (!source || typeof source !== 'object') return state;
      const devices = source.devices || {};
      for (const deviceId of Object.keys(devices)) {
        const layout = ReaderDeviceLayouts.parse(devices[deviceId]);
        if (layout) state.devices[deviceId] = layout;
      }
      const names = source.names || {};
      for (const deviceId of Object.keys(names)) {
        if (typeof names[deviceId] === 'string') state.names[deviceId] = names[deviceId];
      }
      if (source.own) {
        state.own.contentKey = source.own.contentKey || '';
        state.own.changedAt = Number(source.own.changedAt) || 0;
        state.own.uploadedKey = source.own.uploadedKey || '';
        state.own.uploadedAt = Number(source.own.uploadedAt) || 0;
        state.own.removedKey = source.own.removedKey || '';
      }
      state.pendingDeletes = Array.isArray(source.pendingDeletes) ?
        source.pendingDeletes.filter((id: string): boolean => typeof id === 'string' && !!id) : [];
      state.askPending = source.askPending === true;
      state.pullStarted = source.pullStarted === true;
      state.pulled = source.pulled === true;
    } catch (e) {
      console.warn('读取各设备排版失败:', e);
    }
    return state;
  }
}
