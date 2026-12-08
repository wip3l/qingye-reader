import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { ReaderAutoScrollClock } from '../core/reader/ReaderAutoScrollClock';

/** 平滑滚动：整屏文字匀速上移。百叶窗：画面不动，读过的行逐行翻成下一页。 */
export const READER_AUTO_SCROLL_MODE_SCROLL: string = 'scroll';
export const READER_AUTO_SCROLL_MODE_BLINDS: string = 'blinds';

/**
 * 自动滚动中点按正文：pause 单击立即暂停/继续、双击呼出菜单（默认）；
 * menu 单击等过双击窗口再呼出菜单、双击暂停/继续。
 */
export const READER_AUTO_SCROLL_TAP_PAUSE: string = 'pause';
export const READER_AUTO_SCROLL_TAP_MENU: string = 'menu';

/** Only settings are durable. A reading session must always be started explicitly. */
export class ReaderAutoScrollSettingsStore {
  private static writes: Promise<void> = Promise.resolve();

  static normalizeMode(value: string): string {
    return value === READER_AUTO_SCROLL_MODE_BLINDS ? READER_AUTO_SCROLL_MODE_BLINDS : READER_AUTO_SCROLL_MODE_SCROLL;
  }

  static normalizeTapMode(value: string): string {
    return value === READER_AUTO_SCROLL_TAP_MENU ? READER_AUTO_SCROLL_TAP_MENU : READER_AUTO_SCROLL_TAP_PAUSE;
  }

  /**
   * 还没存过点按方式时定一次默认值并立即写下：以前用过自动滚动（存过速度、方式或叶片效果）的老用户保持原来的
   * 单击呼出菜单，其余按新用户默认单击暂停。必须落盘，否则新用户调过速度后下次会被误判成老用户。
   */
  static async loadTapMode(context: Context): Promise<string> {
    await ReaderAutoScrollSettingsStore.writes;
    const store = await preferences.getPreferences(context, 'reader_auto_scroll');
    if (await store.has('tapMode')) {
      return ReaderAutoScrollSettingsStore.normalizeTapMode(String(await store.get('tapMode', READER_AUTO_SCROLL_TAP_PAUSE)));
    }
    const usedBefore = await store.has('linesPerMinute') || await store.has('mode') || await store.has('blindsEffect');
    const tapMode = usedBefore ? READER_AUTO_SCROLL_TAP_MENU : READER_AUTO_SCROLL_TAP_PAUSE;
    await ReaderAutoScrollSettingsStore.enqueue(context, 'tapMode', tapMode);
    return tapMode;
  }

  static saveTapMode(context: Context, tapMode: string): Promise<void> {
    return ReaderAutoScrollSettingsStore.enqueue(context, 'tapMode', ReaderAutoScrollSettingsStore.normalizeTapMode(tapMode));
  }

  /** 单击暂停的手势提示只在第一次开始自动滚动时弹一次。 */
  static async loadTapHintShown(context: Context): Promise<boolean> {
    await ReaderAutoScrollSettingsStore.writes;
    const store = await preferences.getPreferences(context, 'reader_auto_scroll');
    return Number(await store.get('tapHintShown', 0)) === 1;
  }

  static markTapHintShown(context: Context): Promise<void> {
    return ReaderAutoScrollSettingsStore.enqueue(context, 'tapHintShown', 1);
  }

  static async load(context: Context): Promise<number> {
    await ReaderAutoScrollSettingsStore.writes;
    const store = await preferences.getPreferences(context, 'reader_auto_scroll');
    return ReaderAutoScrollClock.normalizeSpeed(Number(await store.get('linesPerMinute', 20)));
  }

  /** 百叶窗叶片效果，取值与 READER_BLINDS_EFFECT_* 一致：flip 逐行翻转（默认）、fade 逐行淡入、wipe 平滑擦除。 */
  static normalizeBlindsEffect(value: string): string {
    return value === 'fade' || value === 'wipe' ? value : 'flip';
  }

  static async loadBlindsEffect(context: Context): Promise<string> {
    await ReaderAutoScrollSettingsStore.writes;
    const store = await preferences.getPreferences(context, 'reader_auto_scroll');
    return ReaderAutoScrollSettingsStore.normalizeBlindsEffect(String(await store.get('blindsEffect', 'flip')));
  }

  static saveBlindsEffect(context: Context, effect: string): Promise<void> {
    return ReaderAutoScrollSettingsStore.enqueue(context, 'blindsEffect',
      ReaderAutoScrollSettingsStore.normalizeBlindsEffect(effect));
  }

  static async loadMode(context: Context): Promise<string> {
    await ReaderAutoScrollSettingsStore.writes;
    const store = await preferences.getPreferences(context, 'reader_auto_scroll');
    return ReaderAutoScrollSettingsStore.normalizeMode(String(await store.get('mode', READER_AUTO_SCROLL_MODE_SCROLL)));
  }

  static save(context: Context, speed: number): Promise<void> {
    const value = ReaderAutoScrollClock.normalizeSpeed(speed);
    return ReaderAutoScrollSettingsStore.enqueue(context, 'linesPerMinute', value);
  }

  static saveMode(context: Context, mode: string): Promise<void> {
    return ReaderAutoScrollSettingsStore.enqueue(context, 'mode', ReaderAutoScrollSettingsStore.normalizeMode(mode));
  }

  private static enqueue(context: Context, key: string, value: number | string): Promise<void> {
    const write = ReaderAutoScrollSettingsStore.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, 'reader_auto_scroll');
      await store.put(key, value);
      await store.flush();
    });
    ReaderAutoScrollSettingsStore.writes = write.catch((): void => {});
    return write;
  }
}
