import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { ReaderCommentLine } from '../core/reader/ReaderCommentLine';

/**
 * 段评、热评、本章说三项各自的显示设置。
 * 保存为一串 "热评样式,每页上限,行数,段评样式,本章说"：
 * 热评样式 0 关闭、1 卡片、2 引文、3 挂件，段评带热评原文时把这条评论画在段落下方；
 * 每页上限 0 表示不限，只限制段评热评，书源自带的热评卡总是显示；行数 1 或 2；
 * 段评样式 1 气泡、2 画线（热评关闭时，热评入口也按它算）；0、3 都是不显示，分别记着之前用的是气泡、画线，
 * 再打开时回到原来那种；
 * 本章说 0 不显示、1 气泡、2 卡片（只有单独成段的入口画成整宽卡片）。
 * 旧版本只存前三项：气泡按显示，本章说跟随当时的热评样式（关闭时是气泡，否则是卡片）。
 * Preferences 是唯一的保存来源，AppStorage 只负责通知阅读页重新排版。
 */
export class ReaderCommentCardSettings {
  static readonly KEY: string = 'readerCommentCard';
  static readonly STORE_NAME: string = 'reader_comment_card_settings';
  static readonly STYLE_OFF: number = 0;
  static readonly STYLE_CARD: number = 1;
  static readonly STYLE_QUOTE: number = 2;
  static readonly STYLE_TAG: number = 3;
  static readonly CHAPTER_OFF: number = 0;
  static readonly CHAPTER_BUBBLE: number = 1;
  static readonly CHAPTER_CARD: number = 2;
  static readonly ENTRY_OFF: number = 0;
  static readonly ENTRY_BUBBLE: number = 1;
  static readonly ENTRY_LINE: number = 2;
  private static readonly ENTRY_OFF_LINE: number = 3;
  static readonly DEFAULT: string = '1,2,1,1,2';
  static readonly STYLE_LABELS: string[] = ['关闭', '卡片', '引文', '挂件'];
  static readonly MAX_VALUES: number[] = [1, 2, 0];
  static readonly MAX_LABELS: string[] = ['1 张', '2 张', '不限'];
  static readonly LINE_LABELS: string[] = ['一行', '两行'];
  static readonly CHAPTER_LABELS: string[] = ['关闭', '气泡', '卡片'];
  /** 段评样式在设置里的顺序。 */
  static readonly ENTRY_MODES: number[] = [ReaderCommentCardSettings.ENTRY_BUBBLE,
    ReaderCommentCardSettings.ENTRY_LINE, ReaderCommentCardSettings.ENTRY_OFF];
  static readonly ENTRY_LABELS: string[] = ['气泡', '画线', '不显示'];
  /**
   * 段评画线的外观："画哪些段,线条,颜色"（见 ReaderCommentLine）。单独存一个键：改它只重画正文，不重新排版。
   */
  static readonly LINE_KEY: string = 'readerCommentLine';
  /**
   * 点评论气泡打开的评论面板高度，占屏幕高度的百分比，35～90 每格 5；PANEL_FULL 表示直接全屏打开。
   * 单独存一个键，改动不触发阅读页重新排版。评论网页和原生书源的内联评论页都按它打开。
   */
  static readonly PANEL_HEIGHT_KEY: string = 'readerCommentPanelHeight';
  static readonly PANEL_MIN: number = 35;
  static readonly PANEL_MAX: number = 90;
  static readonly PANEL_FULL: number = 95;
  static readonly PANEL_STEP: number = 5;
  static readonly PANEL_DEFAULT: number = 60;
  /**
   * 热评卡片（卡片、引文、挂件、本章说）里评论文字的字体，单独存一个键：空串是没选过（卡片、挂件用系统字体，
   * 引文跟正文，和加这一项以前一样）；system 系统字体、body 跟随正文，其余是已上传字体的字体名。
   * 标签、昵称、点赞数始终用系统字体。只对全局生效，不进主题包。
   */
  static readonly FONT_KEY: string = 'readerCommentCardFont';
  static readonly FONT_SYSTEM: string = 'system';
  static readonly FONT_BODY: string = 'body';
  /**
   * 热评卡片（卡片、引文、挂件、本章说）评论文字的字号，占正文字号的百分比，70～110 每格 2。
   * 默认 82 和加这一项以前一样；标签、昵称、点赞数和卡片的留白都跟着它一起缩放。
   */
  static readonly SIZE_KEY: string = 'readerCommentCardSize';
  static readonly SIZE_MIN: number = 70;
  static readonly SIZE_MAX: number = 110;
  static readonly SIZE_STEP: number = 2;
  static readonly SIZE_DEFAULT: number = 82;
  /**
   * 点开评论用整屏卡片还是半屏面板，单独存一个键："画线时,气泡时"，1 整屏、0 半屏。两种段评样式各记各的，
   * 换样式时跟着换；段评不显示时按之前那种样式算（热评卡片仍可点开）。
   */
  static readonly OPEN_KEY: string = 'readerCommentOpen';
  static readonly OPEN_DEFAULT: string = '1,0';
  static readonly OPEN_LABELS: string[] = ['整屏卡片', '半屏面板'];
  private static openRevision: number = 0;
  private static revision: number = 0;
  private static panelRevision: number = 0;
  private static fontRevision: number = 0;
  private static sizeRevision: number = 0;
  private static lineRevision: number = 0;

  static normalizeSize(value: number): number {
    if (!Number.isFinite(value)) return ReaderCommentCardSettings.SIZE_DEFAULT;
    if (Math.round(value) === ReaderCommentCardSettings.SIZE_DEFAULT) return ReaderCommentCardSettings.SIZE_DEFAULT;
    const step = ReaderCommentCardSettings.SIZE_STEP;
    const rounded = Math.round(value / step) * step;
    return Math.max(ReaderCommentCardSettings.SIZE_MIN, Math.min(ReaderCommentCardSettings.SIZE_MAX, rounded));
  }

  /** 卡片字号（fp）：默认值仍按旧算法取整，排版和以前一模一样；调过的按半号取整，每格都看得出差别。 */
  static cardFontSize(bodyFontSize: number, size: number): number {
    const percent = ReaderCommentCardSettings.normalizeSize(size);
    const raw = bodyFontSize * percent / 100;
    const rounded = percent === ReaderCommentCardSettings.SIZE_DEFAULT ? Math.round(raw) : Math.round(raw * 2) / 2;
    return Math.max(11, rounded);
  }

  static async loadSize(context: Context): Promise<void> {
    const revision = ReaderCommentCardSettings.sizeRevision;
    const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
    const value = await store.get(ReaderCommentCardSettings.SIZE_KEY, ReaderCommentCardSettings.SIZE_DEFAULT);
    if (revision !== ReaderCommentCardSettings.sizeRevision) return;
    AppStorage.setOrCreate(ReaderCommentCardSettings.SIZE_KEY,
      ReaderCommentCardSettings.normalizeSize(typeof value === 'number' ? value : Number.NaN));
  }

  static saveSize(context: Context, value: number): Promise<void> {
    const next = ReaderCommentCardSettings.normalizeSize(value);
    ++ReaderCommentCardSettings.sizeRevision;
    AppStorage.setOrCreate(ReaderCommentCardSettings.SIZE_KEY, next);
    const write = ReaderCommentCardSettings.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
      await store.put(ReaderCommentCardSettings.SIZE_KEY, next);
      await store.flush();
    });
    ReaderCommentCardSettings.writes = write.catch((error: Error): void => {
      console.warn('保存热评卡片字号失败:', error);
    });
    return write;
  }
  private static writes: Promise<void> = Promise.resolve();

  static normalizePanelHeight(value: number): number {
    if (!Number.isFinite(value)) return ReaderCommentCardSettings.PANEL_DEFAULT;
    const step = ReaderCommentCardSettings.PANEL_STEP;
    const rounded = Math.round(value / step) * step;
    return Math.max(ReaderCommentCardSettings.PANEL_MIN, Math.min(ReaderCommentCardSettings.PANEL_FULL, rounded));
  }

  static isPanelFull(value: number): boolean {
    return ReaderCommentCardSettings.normalizePanelHeight(value) >= ReaderCommentCardSettings.PANEL_FULL;
  }

  static panelHeightLabel(value: number): string {
    const height = ReaderCommentCardSettings.normalizePanelHeight(value);
    return height >= ReaderCommentCardSettings.PANEL_FULL ? '铺满' : `${height}%`;
  }

  static style(raw: string): number {
    const value = Number.parseInt(ReaderCommentCardSettings.normalize(raw).split(',')[0], 10);
    return value;
  }

  static maxPerPage(raw: string): number {
    return Number.parseInt(ReaderCommentCardSettings.normalize(raw).split(',')[1], 10);
  }

  static lines(raw: string): number {
    return Number.parseInt(ReaderCommentCardSettings.normalize(raw).split(',')[2], 10);
  }

  /** 段评现在的样子：ENTRY_BUBBLE、ENTRY_LINE 或 ENTRY_OFF。 */
  static entry(raw: string): number {
    const value = Number.parseInt(ReaderCommentCardSettings.normalize(raw).split(',')[3], 10);
    return value === ReaderCommentCardSettings.ENTRY_OFF_LINE ? ReaderCommentCardSettings.ENTRY_OFF : value;
  }

  /** 改段评样式，其余各项不变；改成不显示时记住之前那种。 */
  static withEntry(raw: string, entry: number): string {
    const parts = ReaderCommentCardSettings.normalize(raw).split(',');
    if (entry === ReaderCommentCardSettings.ENTRY_OFF) {
      const line = parts[3] === `${ReaderCommentCardSettings.ENTRY_LINE}` ||
        parts[3] === `${ReaderCommentCardSettings.ENTRY_OFF_LINE}`;
      parts[3] = `${line ? ReaderCommentCardSettings.ENTRY_OFF_LINE : ReaderCommentCardSettings.ENTRY_OFF}`;
    } else {
      parts[3] = `${entry}`;
    }
    return ReaderCommentCardSettings.normalize(parts.join(','));
  }

  /** 显示与不显示互换，再显示时回到之前用的样式。 */
  static toggleEntry(raw: string): string {
    if (ReaderCommentCardSettings.entry(raw) !== ReaderCommentCardSettings.ENTRY_OFF) {
      return ReaderCommentCardSettings.withEntry(raw, ReaderCommentCardSettings.ENTRY_OFF);
    }
    const line = ReaderCommentCardSettings.normalize(raw).split(',')[3] === `${ReaderCommentCardSettings.ENTRY_OFF_LINE}`;
    return ReaderCommentCardSettings.withEntry(raw,
      line ? ReaderCommentCardSettings.ENTRY_LINE : ReaderCommentCardSettings.ENTRY_BUBBLE);
  }

  /** 段评样式是不是画线，不显示时看之前用的那种。 */
  private static lineEntry(card: string): boolean {
    const value = Number.parseInt(ReaderCommentCardSettings.normalize(card).split(',')[3], 10);
    return value === ReaderCommentCardSettings.ENTRY_LINE || value === ReaderCommentCardSettings.ENTRY_OFF_LINE;
  }

  static normalizeOpen(raw: string): string {
    const parts = (raw || '').split(',').map((part: string): string => part.trim());
    const defaults = ReaderCommentCardSettings.OPEN_DEFAULT.split(',');
    return defaults.map((value: string, index: number): string =>
      parts[index] === '0' || parts[index] === '1' ? parts[index] : value).join(',');
  }

  /** 现在的段评样式下，点开评论是不是整屏卡片。card 是 KEY 的值。 */
  static opensFull(open: string, card: string): boolean {
    const parts = ReaderCommentCardSettings.normalizeOpen(open).split(',');
    return parts[ReaderCommentCardSettings.lineEntry(card) ? 0 : 1] === '1';
  }

  /** 改现在这种段评样式的打开方式，另一种不动。 */
  static withOpen(open: string, card: string, full: boolean): string {
    const parts = ReaderCommentCardSettings.normalizeOpen(open).split(',');
    parts[ReaderCommentCardSettings.lineEntry(card) ? 0 : 1] = full ? '1' : '0';
    return parts.join(',');
  }

  static chapter(raw: string): number {
    return Number.parseInt(ReaderCommentCardSettings.normalize(raw).split(',')[4], 10);
  }

  /** 传 -1 的项保持 raw 里的值；段评样式用 withEntry 改。 */
  static withCard(raw: string, style: number, maxPerPage: number, lines: number, chapter: number): string {
    const parts = ReaderCommentCardSettings.normalize(raw).split(',');
    if (style >= 0) parts[0] = `${style}`;
    if (maxPerPage >= 0) parts[1] = `${maxPerPage}`;
    if (lines >= 0) parts[2] = `${lines}`;
    if (chapter >= 0) parts[4] = `${chapter}`;
    return ReaderCommentCardSettings.normalize(parts.join(','));
  }

  static normalize(raw: string): string {
    const parts = (raw || '').split(',').map((part: string): number => Number.parseInt(part.trim(), 10));
    const defaults = ReaderCommentCardSettings.DEFAULT.split(',')
      .map((part: string): number => Number.parseInt(part, 10));
    const style = parts.length > 0 && Number.isInteger(parts[0]) && parts[0] >= 0 && parts[0] <= 3 ? parts[0] :
      defaults[0];
    const max = parts.length > 1 && ReaderCommentCardSettings.MAX_VALUES.includes(parts[1]) ? parts[1] : defaults[1];
    const lines = parts.length > 2 && (parts[2] === 1 || parts[2] === 2) ? parts[2] : defaults[2];
    const entry = parts.length > 3 && Number.isInteger(parts[3]) && parts[3] >= 0 && parts[3] <= 3 ? parts[3] :
      ReaderCommentCardSettings.ENTRY_BUBBLE;
    const chapter = parts.length > 4 && Number.isInteger(parts[4]) && parts[4] >= 0 && parts[4] <= 2 ? parts[4] :
      (style === ReaderCommentCardSettings.STYLE_OFF ? ReaderCommentCardSettings.CHAPTER_BUBBLE :
        ReaderCommentCardSettings.CHAPTER_CARD);
    return `${style},${max},${lines},${entry},${chapter}`;
  }

  static async load(context: Context): Promise<void> {
    const revision = ReaderCommentCardSettings.revision;
    const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
    const value = await store.get(ReaderCommentCardSettings.KEY, ReaderCommentCardSettings.DEFAULT);
    // 读取期间用户已经改过设置时，以新值为准。
    if (revision !== ReaderCommentCardSettings.revision) return;
    AppStorage.setOrCreate(ReaderCommentCardSettings.KEY,
      ReaderCommentCardSettings.normalize(typeof value === 'string' ? value : ''));
  }

  static async loadLine(context: Context): Promise<void> {
    const revision = ReaderCommentCardSettings.lineRevision;
    const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
    const value = await store.get(ReaderCommentCardSettings.LINE_KEY, ReaderCommentLine.DEFAULT);
    if (revision !== ReaderCommentCardSettings.lineRevision) return;
    AppStorage.setOrCreate(ReaderCommentCardSettings.LINE_KEY,
      ReaderCommentLine.normalize(typeof value === 'string' ? value : ''));
  }

  static saveLine(context: Context, value: string): Promise<void> {
    const next = ReaderCommentLine.normalize(value);
    ++ReaderCommentCardSettings.lineRevision;
    AppStorage.setOrCreate(ReaderCommentCardSettings.LINE_KEY, next);
    const write = ReaderCommentCardSettings.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
      await store.put(ReaderCommentCardSettings.LINE_KEY, next);
      await store.flush();
    });
    ReaderCommentCardSettings.writes = write.catch((error: Error): void => {
      console.warn('保存段评画线设置失败:', error);
    });
    return write;
  }

  static async loadOpen(context: Context): Promise<void> {
    const revision = ReaderCommentCardSettings.openRevision;
    const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
    const value = await store.get(ReaderCommentCardSettings.OPEN_KEY, ReaderCommentCardSettings.OPEN_DEFAULT);
    if (revision !== ReaderCommentCardSettings.openRevision) return;
    AppStorage.setOrCreate(ReaderCommentCardSettings.OPEN_KEY,
      ReaderCommentCardSettings.normalizeOpen(typeof value === 'string' ? value : ''));
  }

  static saveOpen(context: Context, value: string): Promise<void> {
    const next = ReaderCommentCardSettings.normalizeOpen(value);
    ++ReaderCommentCardSettings.openRevision;
    AppStorage.setOrCreate(ReaderCommentCardSettings.OPEN_KEY, next);
    const write = ReaderCommentCardSettings.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
      await store.put(ReaderCommentCardSettings.OPEN_KEY, next);
      await store.flush();
    });
    ReaderCommentCardSettings.writes = write.catch((error: Error): void => {
      console.warn('保存评论打开方式失败:', error);
    });
    return write;
  }

  static async loadPanelHeight(context: Context): Promise<void> {
    const revision = ReaderCommentCardSettings.panelRevision;
    const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
    const value = await store.get(ReaderCommentCardSettings.PANEL_HEIGHT_KEY, ReaderCommentCardSettings.PANEL_DEFAULT);
    if (revision !== ReaderCommentCardSettings.panelRevision) return;
    AppStorage.setOrCreate(ReaderCommentCardSettings.PANEL_HEIGHT_KEY,
      ReaderCommentCardSettings.normalizePanelHeight(typeof value === 'number' ? value : Number.NaN));
  }

  static async loadFont(context: Context): Promise<void> {
    const revision = ReaderCommentCardSettings.fontRevision;
    const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
    const value = await store.get(ReaderCommentCardSettings.FONT_KEY, '');
    if (revision !== ReaderCommentCardSettings.fontRevision) return;
    AppStorage.setOrCreate(ReaderCommentCardSettings.FONT_KEY, typeof value === 'string' ? value : '');
  }

  static saveFont(context: Context, value: string): Promise<void> {
    const next = (value || '').trim();
    ++ReaderCommentCardSettings.fontRevision;
    AppStorage.setOrCreate(ReaderCommentCardSettings.FONT_KEY, next);
    const write = ReaderCommentCardSettings.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
      await store.put(ReaderCommentCardSettings.FONT_KEY, next);
      await store.flush();
    });
    ReaderCommentCardSettings.writes = write.catch((error: Error): void => {
      console.warn('保存热评卡片字体失败:', error);
    });
    return write;
  }

  static savePanelHeight(context: Context, value: number): Promise<void> {
    const next = ReaderCommentCardSettings.normalizePanelHeight(value);
    ++ReaderCommentCardSettings.panelRevision;
    AppStorage.setOrCreate(ReaderCommentCardSettings.PANEL_HEIGHT_KEY, next);
    const write = ReaderCommentCardSettings.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
      await store.put(ReaderCommentCardSettings.PANEL_HEIGHT_KEY, next);
      await store.flush();
    });
    ReaderCommentCardSettings.writes = write.catch((error: Error): void => {
      console.warn('保存评论面板高度失败:', error);
    });
    return write;
  }

  static save(context: Context, value: string): Promise<void> {
    const next = ReaderCommentCardSettings.normalize(value);
    ++ReaderCommentCardSettings.revision;
    AppStorage.setOrCreate(ReaderCommentCardSettings.KEY, next);
    const write = ReaderCommentCardSettings.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, ReaderCommentCardSettings.STORE_NAME);
      await store.put(ReaderCommentCardSettings.KEY, next);
      await store.flush();
    });
    ReaderCommentCardSettings.writes = write.catch((error: Error): void => {
      console.warn('保存段评显示设置失败:', error);
    });
    return write;
  }
}
