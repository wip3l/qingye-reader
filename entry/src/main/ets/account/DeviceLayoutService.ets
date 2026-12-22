import { Context } from '@kit.AbilityKit';
import { ReaderCustomFontData, ReaderCustomFontItem } from '../core/reader/ReaderSettingsModels';
import { ReaderDeviceLayout, ReaderDeviceLayouts, ReaderLayoutGroups, ReaderLayoutTheme,
  ReaderLayoutValues } from '../core/reader/ReaderDeviceLayout';
import { ReaderTitleStyleCodec } from '../model/reader/ReaderTitleStyle';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ReaderFontHelper } from '../utils/ReaderFontHelper';
import { ReaderSettings, ReaderSettingsStore } from '../utils/ReaderSettingsStore';
import { ReaderTypographyThemes, TypographyThemeOption } from '../utils/ReaderTypographyThemes';
import { AccountSessionStore } from './AccountSessionStore';
import { CloudSyncStateStore } from './CloudSyncStateStore';
import { DeviceLayoutPrevious, DeviceLayoutPreviousEntry, DeviceLayoutRecord,
  DeviceLayoutStore } from './DeviceLayoutStore';

/** 本机能用的导入字体，三个数组一一对应。 */
export class DeviceLayoutFonts {
  names: string[] = [];
  /** 由文件路径算出的族名，写回设置用这个。 */
  families: string[] = [];
  /** 字体列表里记着的族名，老记录可能和上面的不同。 */
  storedFamilies: string[] = [];
}

/**
 * 各设备排版：把本机排版整理成存到云端的一份，或把别的设备的排版换到本机。
 * 换上以后就是本机自己的排版，照常各改各的；存取与上传状态见 DeviceLayoutStore。
 */
export class DeviceLayoutService {
  static fonts(settings: ReaderSettings): DeviceLayoutFonts {
    const result = new DeviceLayoutFonts();
    if (!settings.customFontsRaw) return result;
    try {
      const data = JSON.parse(settings.customFontsRaw) as ReaderCustomFontData | ReaderCustomFontItem[];
      const items = Array.isArray(data) ? data as ReaderCustomFontItem[] : ((data as ReaderCustomFontData).fonts || []);
      for (const item of items) {
        if (!item || !item.familyName || !ReaderFontHelper.fontFileExists(item.filePath)) continue;
        result.names.push(ReaderFontHelper.resolveDisplayName(item.sourceName || item.familyName, item.filePath));
        result.families.push(ReaderFontHelper.normalizeFontFamily(item.filePath));
        result.storedFamilies.push(item.familyName);
      }
    } catch (e) {
      console.warn('读取导入字体失败:', e);
    }
    return result;
  }

  static valuesOf(settings: ReaderSettings, fonts: DeviceLayoutFonts): ReaderLayoutValues {
    const values = new ReaderLayoutValues();
    values.fontSize = settings.fontSize;
    values.fontWeight = settings.fontWeight;
    values.letterSpacing = settings.letterSpacing;
    values.textAlign = settings.textAlign;
    values.lineHeight = settings.lineHeight;
    values.paragraphSpacing = settings.paragraphSpacing;
    values.paragraphIndent = settings.paragraphIndent;
    values.marginLeft = settings.marginLeft;
    values.marginRight = settings.marginRight;
    values.marginTop = settings.marginTop;
    values.marginBottom = settings.marginBottom;
    values.commentBubbleSize = settings.commentBubbleSize;
    values.extendToStatusBar = settings.extendToStatusBar;
    values.headerEnabled = settings.readerHeaderEnabled;
    values.footerEnabled = settings.readerFooterEnabled;
    values.infoBar = settings.readerInfoBarConfig;
    values.bodyFontMode = settings.bodyFontMode;
    values.bodyFontName = DeviceLayoutService.fontName(settings.bodyFontMode, settings.bodyFontFamily, fonts);
    values.titleFontMode = settings.titleFontMode;
    values.titleFontName = DeviceLayoutService.fontName(settings.titleFontMode, settings.titleFontFamily, fonts);
    values.titleFontSize = settings.titleFontSize;
    values.titleFontWeight = settings.titleFontWeight;
    values.titleStyle = DeviceLayoutService.titleStyle(settings.titleStyleRaw);
    return ReaderDeviceLayouts.normalize(values);
  }

  /** 把一套排版写进设置对象，其余阅读设置（含强调规则）保持 base 的值。本机没有的字体沿用 base 的。 */
  static withValues(base: ReaderSettings, values: ReaderLayoutValues, fonts: DeviceLayoutFonts): ReaderSettings {
    const target = JSON.parse(JSON.stringify(base)) as ReaderSettings;
    target.fontSize = values.fontSize;
    target.fontWeight = values.fontWeight;
    target.letterSpacing = values.letterSpacing;
    target.textAlign = values.textAlign;
    target.lineHeight = values.lineHeight;
    target.paragraphSpacing = values.paragraphSpacing;
    target.paragraphIndent = values.paragraphIndent;
    target.marginLeft = values.marginLeft;
    target.marginRight = values.marginRight;
    target.marginTop = values.marginTop;
    target.marginBottom = values.marginBottom;
    target.commentBubbleSize = values.commentBubbleSize;
    target.extendToStatusBar = values.extendToStatusBar;
    target.readerHeaderEnabled = values.headerEnabled;
    target.readerFooterEnabled = values.footerEnabled;
    target.readerInfoBarConfig = values.infoBar;
    // 字体没变就不动，免得把同名的另一款、或文件暂时不在的字体改掉。
    const current = DeviceLayoutService.valuesOf(base, fonts);
    if (values.bodyFontMode !== current.bodyFontMode || values.bodyFontName !== current.bodyFontName) {
      const index = ReaderDeviceLayouts.findFont(values.bodyFontName, fonts.names);
      if (values.bodyFontMode !== 'custom' || index >= 0) {
        target.bodyFontMode = values.bodyFontMode;
        target.bodyFontFamily = values.bodyFontMode === 'custom' ? fonts.families[index] : '';
      }
    }
    if (values.titleFontMode !== current.titleFontMode || values.titleFontName !== current.titleFontName) {
      const index = ReaderDeviceLayouts.findFont(values.titleFontName, fonts.names);
      if (values.titleFontMode !== 'custom' || index >= 0) {
        target.titleFontMode = values.titleFontMode;
        target.titleFontFamily = values.titleFontMode === 'custom' ? fonts.families[index] : '';
      }
    }
    target.titleFontSize = values.titleFontSize;
    target.titleFontWeight = values.titleFontWeight;
    if (values.titleStyle !== current.titleStyle) target.titleStyleRaw = values.titleStyle;
    return target;
  }

  /** 本机当前的整份排版，updatedAt 留空。 */
  static async buildOwn(context: Context, deviceName: string, deviceKind: string): Promise<ReaderDeviceLayout> {
    const settings = await ReaderSettingsStore.load(context);
    const fonts = DeviceLayoutService.fonts(settings);
    const layout = new ReaderDeviceLayout();
    layout.deviceName = deviceName;
    layout.deviceKind = deviceKind;
    layout.followsTheme = await ReaderSettingsStore.typographyFollowsTheme(context);
    layout.profileId = ReaderSettingsStore.activeProfileId();
    layout.layout = DeviceLayoutService.valuesOf(settings, fonts);
    if (layout.followsTheme) {
      for (const option of await ReaderTypographyThemes.all(context)) {
        if (option.profileId === layout.profileId) continue;
        const profile = await ReaderSettingsStore.loadSavedProfile(context, option.profileId);
        if (!profile) continue;
        const theme = new ReaderLayoutTheme();
        theme.id = option.profileId;
        theme.layout = DeviceLayoutService.valuesOf(profile, fonts);
        layout.themes.push(theme);
      }
    }
    return ReaderDeviceLayouts.fit(ReaderDeviceLayouts.parse(layout) || layout);
  }

  /** 本机要存到云端的一份；从没改过排版、或在别处删掉后没再改过的返回 null。 */
  static async ownForUpload(context: Context, userId: string, deviceName: string,
    deviceKind: string): Promise<ReaderDeviceLayout | null> {
    const layout = await DeviceLayoutService.buildOwn(context, deviceName, deviceKind);
    const contentKey = ReaderDeviceLayouts.contentKey(layout);
    layout.updatedAt = await DeviceLayoutStore.noteOwnContent(context, userId, contentKey);
    const own = await DeviceLayoutStore.own(context, userId);
    if (own.removedKey === contentKey) return null;
    // 存过一次以后，改回默认也照样更新，否则云端会一直留着旧的。
    return !own.uploadedKey && DeviceLayoutService.isUntouched(layout.layout) ? null : layout;
  }

  /** 云端有几台设备的排版（含本机）；没登录或没有别的设备时返回 0。 */
  static async storedDeviceCount(context: Context): Promise<number> {
    await AccountSessionStore.load(context);
    if (!AccountSessionStore.isLoggedIn()) return 0;
    const userId = AccountSessionStore.account().userId;
    const others = await DeviceLayoutStore.others(context, userId, await CloudSyncStateStore.deviceId(context, userId));
    return others.length > 0 ? others.length + 1 : 0;
  }

  /** 还是安装时的默认排版，或当前主题的预设。 */
  static isUntouched(layout: ReaderLayoutValues): boolean {
    const none = new DeviceLayoutFonts();
    const defaults = new ReaderSettings();
    if (ReaderDeviceLayouts.same(layout, DeviceLayoutService.valuesOf(defaults, none))) return true;
    const preset = ThemeRuntime.readerLayout();
    defaults.fontSize = preset.fontSize;
    defaults.lineHeight = preset.lineHeight;
    defaults.paragraphSpacing = preset.paragraphSpacing;
    defaults.marginLeft = preset.marginLeft;
    defaults.marginRight = preset.marginRight;
    defaults.marginTop = preset.marginTop;
    defaults.marginBottom = preset.marginBottom;
    defaults.letterSpacing = preset.letterSpacing;
    return ReaderDeviceLayouts.same(layout, DeviceLayoutService.valuesOf(defaults, none));
  }

  /** 这台设备第一次同步、排版还没改过、云端又有别的设备的排版时，列出可选的设备；不用问时返回空数组。 */
  static async firstSyncChoices(context: Context, userId: string, ownDeviceId: string): Promise<DeviceLayoutRecord[]> {
    if (!userId || !await DeviceLayoutStore.askPending(context, userId)) return [];
    const settings = await ReaderSettingsStore.load(context);
    if (!DeviceLayoutService.isUntouched(DeviceLayoutService.valuesOf(settings, DeviceLayoutService.fonts(settings)))) {
      await DeviceLayoutStore.clearAsk(context, userId);
      return [];
    }
    return await DeviceLayoutStore.others(context, userId, ownDeviceId);
  }

  /** 对方除了当前那套以外、本机也有的主题。两边有一边不按主题分开记排版时没有。 */
  static async otherThemes(context: Context, source: ReaderDeviceLayout): Promise<ReaderLayoutTheme[]> {
    if (!source.followsTheme || !await ReaderSettingsStore.typographyFollowsTheme(context)) return [];
    const known = new Set<string>((await ReaderTypographyThemes.all(context))
      .map((option: TypographyThemeOption): string => option.profileId));
    const activeId = ReaderSettingsStore.activeProfileId();
    const result = source.themes.filter((theme: ReaderLayoutTheme): boolean =>
      theme.id !== activeId && theme.id !== source.profileId && known.has(theme.id));
    if (source.profileId && source.profileId !== activeId && known.has(source.profileId)) {
      const current = new ReaderLayoutTheme();
      current.id = source.profileId;
      current.layout = source.layout;
      result.push(current);
    }
    return result;
  }

  /** 把选中的几类换到本机。对方当前那套换到本机当前主题上；themes 是要一起换的其他主题。 */
  static async apply(context: Context, sourceName: string, source: ReaderDeviceLayout, groups: ReaderLayoutGroups,
    themes: ReaderLayoutTheme[]): Promise<void> {
    const activeId = ReaderSettingsStore.activeProfileId();
    const targets: ReaderLayoutTheme[] = [];
    // 当前主题放最后：它的写入会立刻通知正开着的阅读页重排。
    for (const theme of themes) if (theme.id !== activeId) targets.push(theme);
    const active = new ReaderLayoutTheme();
    active.id = activeId;
    active.layout = source.layout;
    targets.push(active);

    const previous = new DeviceLayoutPrevious();
    previous.sourceName = sourceName;
    previous.savedAt = Date.now();
    const changes: ReaderSettings[] = [];
    for (const target of targets) {
      const base = await ReaderSettingsStore.loadProfile(context, target.id);
      const fonts = DeviceLayoutService.fonts(base);
      const current = DeviceLayoutService.valuesOf(base, fonts);
      const entry = new DeviceLayoutPreviousEntry();
      entry.profileId = target.id;
      entry.layout = current;
      entry.bodyFontFamily = base.bodyFontFamily;
      entry.titleFontFamily = base.titleFontFamily;
      previous.entries.push(entry);
      const merged = DeviceLayoutService.withValues(base,
        ReaderDeviceLayouts.merge(current, target.layout, groups, fonts.names), fonts);
      changes.push(merged);
    }
    // 连着换了几次时，“换回去”回到最初自己的排版。
    const earlier = await DeviceLayoutStore.previous(context);
    if (earlier) {
      for (const entry of earlier.entries) {
        const index = previous.entries.findIndex((item: DeviceLayoutPreviousEntry): boolean =>
          item.profileId === entry.profileId);
        if (index >= 0) previous.entries[index] = entry;
        else previous.entries.push(entry);
      }
    }
    await DeviceLayoutStore.savePrevious(context, previous);
    for (let index = 0; index < targets.length; index++) {
      await ReaderSettingsStore.saveTypographyToProfile(context, targets[index].id, changes[index]);
    }
  }

  /** 换回换之前的排版；已经过期或没有时返回 false。 */
  static async undo(context: Context): Promise<boolean> {
    const previous = await DeviceLayoutStore.previous(context);
    if (!previous) return false;
    const activeId = ReaderSettingsStore.activeProfileId();
    const entries = previous.entries.slice().sort((left: DeviceLayoutPreviousEntry,
      right: DeviceLayoutPreviousEntry): number =>
      (left.profileId === activeId ? 1 : 0) - (right.profileId === activeId ? 1 : 0));
    for (const entry of entries) {
      const base = await ReaderSettingsStore.loadProfile(context, entry.profileId);
      const layout = ReaderDeviceLayouts.normalize(entry.layout);
      const restored = DeviceLayoutService.withValues(base, layout, DeviceLayoutService.fonts(base));
      // 两款导入字体可能同名，按原来的族名写回。
      if (layout.bodyFontMode === 'custom' && entry.bodyFontFamily) restored.bodyFontFamily = entry.bodyFontFamily;
      if (layout.titleFontMode === 'custom' && entry.titleFontFamily) restored.titleFontFamily = entry.titleFontFamily;
      await ReaderSettingsStore.saveTypographyToProfile(context, entry.profileId, restored);
    }
    await DeviceLayoutStore.savePrevious(context, null);
    return true;
  }

  private static fontName(mode: string, family: string, fonts: DeviceLayoutFonts): string {
    if (mode !== 'custom' || !family) return '';
    const index = Math.max(fonts.families.indexOf(family), fonts.storedFamilies.indexOf(family));
    return index >= 0 ? fonts.names[index] : '';
  }

  private static defaultTitleStyle: string = '';

  /** 和默认样式相同的写成空串，免得“没设过”和“设回默认”被当成两种。 */
  private static titleStyle(raw: string): string {
    if (!raw) return '';
    if (!DeviceLayoutService.defaultTitleStyle) {
      DeviceLayoutService.defaultTitleStyle = ReaderTitleStyleCodec.encode(ReaderTitleStyleCodec.decode(''));
    }
    const encoded = ReaderTitleStyleCodec.normalize(raw);
    return encoded === DeviceLayoutService.defaultTitleStyle ? '' : encoded;
  }
}
