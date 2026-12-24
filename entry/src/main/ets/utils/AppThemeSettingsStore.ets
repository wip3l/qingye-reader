import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { BuiltinThemeRegistry } from '../theme/BuiltinThemeRegistry';
import { ShelfThemeOrnaments } from './ShelfThemeOrnaments';
import {
  DefaultBaseRevision,
  ThemeColorOverrides,
  ThemeColorTokens,
  ThemeComponentSourceIds,
  ThemeEmphasisOverrides,
  ThemeTitleEmphasisTokens,
  ThemeIds,
  ThemePack,
  ThemeRadiusOverrides,
  ThemeRegexEmphasisTokens,
  ThemeStartupTextStyle
} from '../theme/ThemeModels';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ReaderSettings, ReaderSettingsStore } from './ReaderSettingsStore';
import { ReaderThemeHelper, ReaderThemeItem } from './ReaderThemeHelper';
import { CloudSyncChangeTracker } from '../account/CloudSyncChangeTracker';
import { HexColor } from './HexColor';
import {
  CHAPTER_HEAD_NONE,
  COMMENT_IMAGE_NONE,
  commentBubbleHasImage,
  commentBubbleIsEmpty,
  copyCommentImage,
  isPackThemeId,
  normalizeChapterHead,
  normalizeCommentBubble,
  ThemePackageChapterHead,
  ThemePackageCommentBubble
} from '../theme/share/ThemePackageFormat';

export class AppThemeSettings {
  themeId: string = '';
  themeBookCoverEnabled: boolean = false;
  // 书架封面套主题边框，和是否用主题封面分开；没存过时沿用 themeBookCoverEnabled（两者原来是一个开关）。
  themeBookFrameEnabled: boolean = false;
  // Remembers the last choice made in the "apply theme" prompt. Defaults to off so
  // switching themes preserves the reader's current layout unless the user opts in.
  themeApplyLayoutEnabled: boolean = false;
  lightAccentColor: string = AppThemeSettingsStore.DEFAULT_LIGHT_ACCENT_COLOR;
  darkAccentColor: string = AppThemeSettingsStore.DEFAULT_DARK_ACCENT_COLOR;
  lightButtonColor: string = AppThemeSettingsStore.DEFAULT_LIGHT_BUTTON_COLOR;
  darkButtonColor: string = AppThemeSettingsStore.DEFAULT_DARK_BUTTON_COLOR;
  customBaseThemeId: string = AppThemeSettingsStore.DEFAULT_THEME_ID;
  customLightSources: ThemeComponentSourceIds = new ThemeComponentSourceIds();
  customDarkSources: ThemeComponentSourceIds = new ThemeComponentSourceIds();
  customLightAccentColor: string = AppThemeSettingsStore.DEFAULT_LIGHT_ACCENT_COLOR;
  customDarkAccentColor: string = AppThemeSettingsStore.DEFAULT_DARK_ACCENT_COLOR;
  customLightButtonColor: string = AppThemeSettingsStore.DEFAULT_LIGHT_BUTTON_COLOR;
  customDarkButtonColor: string = AppThemeSettingsStore.DEFAULT_DARK_BUTTON_COLOR;
  customLightReaderBackgroundColor: string = '#F7F1E3';
  customLightReaderTextColor: string = '#2F261D';
  customLightReaderSubTextColor: string = '#7A6F63';
  customLightReaderBackgroundAssetId: string = '';
  customLightReaderBackgroundImageFit: string = 'cover';
  customLightReaderContentTone: string = 'light';
  customDarkReaderBackgroundColor: string = '#1F2329';
  customDarkReaderTextColor: string = '#D8D8D8';
  customDarkReaderSubTextColor: string = '#9AA0A6';
  customDarkReaderBackgroundAssetId: string = '';
  customDarkReaderBackgroundImageFit: string = 'cover';
  customDarkReaderContentTone: string = 'dark';
  customLightStartupImagePath: string = '';
  customDarkStartupImagePath: string = '';
  customLightStartupTitle: string = '开源轻页';
  customDarkStartupTitle: string = '开源轻页';
  customLightStartupSubtitle: string = '';
  customDarkStartupSubtitle: string = '';
  // 对“完整配色”“强调气泡”来源的逐项覆盖；空值跟随所选主题。
  customLightPalette: ThemeColorOverrides = new ThemeColorOverrides();
  customDarkPalette: ThemeColorOverrides = new ThemeColorOverrides();
  customLightEmphasis: ThemeEmphasisOverrides = new ThemeEmphasisOverrides();
  customDarkEmphasis: ThemeEmphasisOverrides = new ThemeEmphasisOverrides();
  // 界面字体绑定到字体库里的某款自定义字体（family）；空跟随“应用字体”来源主题。只在阅读字体选“跟随主题”时生效。
  customAppFontFamily: string = '';
  // 圆角逐项覆盖，浅深共用。
  customRadius: ThemeRadiusOverrides = new ThemeRadiusOverrides();
  // 启动封面文案样式，按模式。
  customLightStartupText: ThemeStartupTextStyle = new ThemeStartupTextStyle();
  customDarkStartupText: ThemeStartupTextStyle = new ThemeStartupTextStyle();
  // 方案卡片的预览图（本机文件，不同步）；空用启动封面。
  customPreviewImagePath: string = '';
  // 方案里 plain-default 指哪一版默认主题；旧数据没有这项，读取时换成原默认主题（见 DefaultBaseRevision）。
  defaultBaseRevision: number = DefaultBaseRevision.CURRENT;
}

export class AppThemeSettingsStore {
  static readonly KEY_THEME_ID: string = ThemeRuntime.KEY_THEME_ID;
  static readonly KEY_THEME_BOOK_COVER_ENABLED: string = 'appThemeBookCoverEnabled';
  static readonly KEY_THEME_BOOK_FRAME_ENABLED: string = 'appThemeBookFrameEnabled';
  static readonly KEY_THEME_APPLY_LAYOUT_ENABLED: string = 'appThemeApplyLayoutEnabled';
  static readonly KEY_LIGHT_ACCENT_COLOR: string = 'appLightAccentColor';
  static readonly KEY_DARK_ACCENT_COLOR: string = 'appDarkAccentColor';
  static readonly KEY_LIGHT_BUTTON_COLOR: string = 'appLightButtonColor';
  static readonly KEY_DARK_BUTTON_COLOR: string = 'appDarkButtonColor';
  static readonly KEY_CUSTOM_BASE_THEME_ID: string = ThemeRuntime.KEY_CUSTOM_BASE_THEME_ID;
  static readonly KEY_CUSTOM_LIGHT_SOURCES: string = ThemeRuntime.KEY_CUSTOM_LIGHT_SOURCES;
  static readonly KEY_CUSTOM_DARK_SOURCES: string = ThemeRuntime.KEY_CUSTOM_DARK_SOURCES;
  static readonly KEY_CUSTOM_LIGHT_ACCENT_COLOR: string = 'appCustomLightAccentColor';
  static readonly KEY_CUSTOM_DARK_ACCENT_COLOR: string = 'appCustomDarkAccentColor';
  static readonly KEY_CUSTOM_LIGHT_BUTTON_COLOR: string = 'appCustomLightButtonColor';
  static readonly KEY_CUSTOM_DARK_BUTTON_COLOR: string = 'appCustomDarkButtonColor';
  static readonly KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR: string = 'appCustomLightReaderBackgroundColor';
  static readonly KEY_CUSTOM_LIGHT_READER_TEXT_COLOR: string = 'appCustomLightReaderTextColor';
  static readonly KEY_CUSTOM_LIGHT_READER_SUB_TEXT_COLOR: string = 'appCustomLightReaderSubTextColor';
  static readonly KEY_CUSTOM_LIGHT_READER_BACKGROUND_ASSET_ID: string = 'appCustomLightReaderBackgroundAssetId';
  static readonly KEY_CUSTOM_LIGHT_READER_BACKGROUND_IMAGE_FIT: string = 'appCustomLightReaderBackgroundImageFit';
  static readonly KEY_CUSTOM_LIGHT_READER_CONTENT_TONE: string = 'appCustomLightReaderContentTone';
  static readonly KEY_CUSTOM_DARK_READER_BACKGROUND_COLOR: string = 'appCustomDarkReaderBackgroundColor';
  static readonly KEY_CUSTOM_DARK_READER_TEXT_COLOR: string = 'appCustomDarkReaderTextColor';
  static readonly KEY_CUSTOM_DARK_READER_SUB_TEXT_COLOR: string = 'appCustomDarkReaderSubTextColor';
  static readonly KEY_CUSTOM_DARK_READER_BACKGROUND_ASSET_ID: string = 'appCustomDarkReaderBackgroundAssetId';
  static readonly KEY_CUSTOM_DARK_READER_BACKGROUND_IMAGE_FIT: string = 'appCustomDarkReaderBackgroundImageFit';
  static readonly KEY_CUSTOM_DARK_READER_CONTENT_TONE: string = 'appCustomDarkReaderContentTone';
  static readonly KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH: string = 'appCustomLightStartupImagePath';
  static readonly KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH: string = 'appCustomDarkStartupImagePath';
  static readonly KEY_CUSTOM_LIGHT_STARTUP_TITLE: string = 'appCustomLightStartupTitle';
  static readonly KEY_CUSTOM_DARK_STARTUP_TITLE: string = 'appCustomDarkStartupTitle';
  static readonly KEY_CUSTOM_LIGHT_STARTUP_SUBTITLE: string = 'appCustomLightStartupSubtitle';
  static readonly KEY_CUSTOM_DARK_STARTUP_SUBTITLE: string = 'appCustomDarkStartupSubtitle';
  static readonly KEY_CUSTOM_LIGHT_PALETTE: string = 'appCustomLightPalette';
  static readonly KEY_CUSTOM_DARK_PALETTE: string = 'appCustomDarkPalette';
  static readonly KEY_CUSTOM_LIGHT_EMPHASIS: string = 'appCustomLightEmphasis';
  static readonly KEY_CUSTOM_DARK_EMPHASIS: string = 'appCustomDarkEmphasis';
  static readonly KEY_CUSTOM_APP_FONT_FAMILY: string = 'appCustomAppFontFamily';
  static readonly KEY_CUSTOM_RADIUS: string = 'appCustomRadius';
  static readonly KEY_CUSTOM_LIGHT_STARTUP_TEXT: string = 'appCustomLightStartupText';
  static readonly KEY_CUSTOM_DARK_STARTUP_TEXT: string = 'appCustomDarkStartupText';
  static readonly KEY_CUSTOM_PREVIEW_IMAGE_PATH: string = 'appCustomPreviewImagePath';
  static readonly KEY_DEFAULT_BASE_REVISION: string = 'appCustomDefaultBaseRevision';
  static readonly DEFAULT_THEME_ID: string = BuiltinThemeRegistry.DEFAULT_THEME_ID;
  static readonly DEFAULT_LIGHT_ACCENT_COLOR: string = '#007DFF';
  static readonly DEFAULT_DARK_ACCENT_COLOR: string = '#4E9BFF';
  static readonly DEFAULT_LIGHT_BUTTON_COLOR: string = '#007DFF';
  static readonly DEFAULT_DARK_BUTTON_COLOR: string = '#3F8CFF';
  private static readonly STORE_NAME: string = 'app_theme_settings';
  private static cachedSettings: AppThemeSettings | null = null;
  /** 当前发布的自定义主题按哪种深浅色组成；不是自定义主题时为 null。 */
  private static appliedCustomDark: boolean | null = null;

  static async load(context: Context): Promise<AppThemeSettings> {
    if (AppThemeSettingsStore.cachedSettings) {
      return AppThemeSettingsStore.clone(AppThemeSettingsStore.cachedSettings);
    }
    const store = await preferences.getPreferences(context, AppThemeSettingsStore.STORE_NAME);
    const settings = new AppThemeSettings();
    const storageThemeId = AppStorage.get<string>(AppThemeSettingsStore.KEY_THEME_ID) ||
      AppThemeSettingsStore.DEFAULT_THEME_ID;
    settings.themeId = AppThemeSettingsStore.normalizeThemeId(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_THEME_ID, storageThemeId));
    settings.themeBookCoverEnabled = await AppThemeSettingsStore.getBoolean(
      store, AppThemeSettingsStore.KEY_THEME_BOOK_COVER_ENABLED,
      AppStorage.get<boolean>(AppThemeSettingsStore.KEY_THEME_BOOK_COVER_ENABLED) || false);
    settings.themeBookFrameEnabled = await AppThemeSettingsStore.getBoolean(
      store, AppThemeSettingsStore.KEY_THEME_BOOK_FRAME_ENABLED, settings.themeBookCoverEnabled);
    settings.themeApplyLayoutEnabled = await AppThemeSettingsStore.getBoolean(
      store, AppThemeSettingsStore.KEY_THEME_APPLY_LAYOUT_ENABLED, false);
    const customBaseFallback = BuiltinThemeRegistry.normalizeBuiltinId(settings.themeId);
    settings.customBaseThemeId = BuiltinThemeRegistry.normalizeBuiltinId(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID) || customBaseFallback));
    settings.customLightSources = AppThemeSettingsStore.parseSources(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES) || ''),
    settings.customBaseThemeId);
    settings.customDarkSources = AppThemeSettingsStore.parseSources(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES) || ''),
    settings.customBaseThemeId);
    await AppThemeSettingsStore.upgradeStoredDefaultBase(store, settings);
    const defaults = AppThemeSettingsStore.defaultsForTheme(
      settings.themeId === ThemeIds.CUSTOM ? settings.customBaseThemeId : settings.themeId);
    settings.lightAccentColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_LIGHT_ACCENT_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_LIGHT_ACCENT_COLOR) || defaults.lightAccentColor),
      defaults.lightAccentColor);
    settings.darkAccentColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_DARK_ACCENT_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_DARK_ACCENT_COLOR) || defaults.darkAccentColor),
      defaults.darkAccentColor);
    settings.lightButtonColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_LIGHT_BUTTON_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_LIGHT_BUTTON_COLOR) || defaults.lightButtonColor),
      defaults.lightButtonColor);
    settings.darkButtonColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_DARK_BUTTON_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_DARK_BUTTON_COLOR) || defaults.darkButtonColor),
      defaults.darkButtonColor);
    if (settings.themeId === ThemeIds.PLAIN_DEFAULT) {
      AppThemeSettingsStore.upgradeLegacyPlainDefaultColors(settings, defaults);
    }
    // The active color keys existed before custom themes. They are the migration fallback so an
    // existing user's four color choices become their initial custom theme without data loss.
    settings.customLightAccentColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_ACCENT_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_ACCENT_COLOR) || settings.lightAccentColor),
      settings.lightAccentColor);
    settings.customDarkAccentColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_ACCENT_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_ACCENT_COLOR) || settings.darkAccentColor),
      settings.darkAccentColor);
    settings.customLightButtonColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_BUTTON_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_BUTTON_COLOR) || settings.lightButtonColor),
      settings.lightButtonColor);
    settings.customDarkButtonColor = AppThemeSettingsStore.normalizeAlphaColor(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_BUTTON_COLOR,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_BUTTON_COLOR) || settings.darkButtonColor),
      settings.darkButtonColor);
    settings.customLightStartupImagePath = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH) || '');
    settings.customDarkStartupImagePath = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH) || '');
    settings.customLightStartupTitle = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TITLE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TITLE) || '开源轻页');
    settings.customDarkStartupTitle = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TITLE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TITLE) || '开源轻页');
    settings.customLightStartupSubtitle = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_SUBTITLE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_SUBTITLE) || '');
    settings.customDarkStartupSubtitle = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_SUBTITLE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_SUBTITLE) || '');
    settings.customLightPalette = AppThemeSettingsStore.parsePalette(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_PALETTE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_PALETTE) || ''));
    settings.customDarkPalette = AppThemeSettingsStore.parsePalette(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_PALETTE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_PALETTE) || ''));
    settings.customLightEmphasis = AppThemeSettingsStore.parseEmphasis(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_EMPHASIS,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_EMPHASIS) || ''));
    settings.customDarkEmphasis = AppThemeSettingsStore.parseEmphasis(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_EMPHASIS,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_EMPHASIS) || ''));
    settings.customAppFontFamily = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_APP_FONT_FAMILY,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_APP_FONT_FAMILY) || '');
    settings.customRadius = AppThemeSettingsStore.parseRadius(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_RADIUS,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_RADIUS) || ''));
    settings.customLightStartupText = AppThemeSettingsStore.parseStartupText(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TEXT,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TEXT) || ''));
    settings.customDarkStartupText = AppThemeSettingsStore.parseStartupText(await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TEXT,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TEXT) || ''));
    settings.customPreviewImagePath = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_PREVIEW_IMAGE_PATH,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_PREVIEW_IMAGE_PATH) || '');
    const needsAppearanceMigration = !(await store.has(
      AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR));
    await AppThemeSettingsStore.loadMigratedReaderAppearance(context, store, settings, defaults);
    if (settings.themeId === ThemeIds.CUSTOM) {
      AppThemeSettingsStore.useCustomColors(settings);
    }
    if (needsAppearanceMigration) {
      await AppThemeSettingsStore.persistCustomSnapshot(store, settings);
    }
    AppThemeSettingsStore.cachedSettings = AppThemeSettingsStore.clone(settings);
    return settings;
  }

  /** 存过主题 ID：以前用过这个应用，或数据是从别的手机克隆来的。 */
  static async hasStoredTheme(context: Context): Promise<boolean> {
    const store = await preferences.getPreferences(context, AppThemeSettingsStore.STORE_NAME);
    return await store.has(AppThemeSettingsStore.KEY_THEME_ID);
  }

  static async save(context: Context, settings: AppThemeSettings): Promise<void> {
    const normalized = AppThemeSettingsStore.clone(settings);
    AppThemeSettingsStore.cachedSettings = AppThemeSettingsStore.clone(normalized);
    const store = await preferences.getPreferences(context, AppThemeSettingsStore.STORE_NAME);
    await store.put(AppThemeSettingsStore.KEY_THEME_ID, normalized.themeId);
    await store.put(AppThemeSettingsStore.KEY_THEME_BOOK_COVER_ENABLED, normalized.themeBookCoverEnabled);
    await store.put(AppThemeSettingsStore.KEY_THEME_BOOK_FRAME_ENABLED, normalized.themeBookFrameEnabled);
    await store.put(AppThemeSettingsStore.KEY_THEME_APPLY_LAYOUT_ENABLED, normalized.themeApplyLayoutEnabled);
    await store.put(AppThemeSettingsStore.KEY_LIGHT_ACCENT_COLOR, normalized.lightAccentColor);
    await store.put(AppThemeSettingsStore.KEY_DARK_ACCENT_COLOR, normalized.darkAccentColor);
    await store.put(AppThemeSettingsStore.KEY_LIGHT_BUTTON_COLOR, normalized.lightButtonColor);
    await store.put(AppThemeSettingsStore.KEY_DARK_BUTTON_COLOR, normalized.darkButtonColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID, normalized.customBaseThemeId);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES,
      JSON.stringify(normalized.customLightSources));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES,
      JSON.stringify(normalized.customDarkSources));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_ACCENT_COLOR, normalized.customLightAccentColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_ACCENT_COLOR, normalized.customDarkAccentColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_BUTTON_COLOR, normalized.customLightButtonColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_BUTTON_COLOR, normalized.customDarkButtonColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR,
      normalized.customLightReaderBackgroundColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_TEXT_COLOR, normalized.customLightReaderTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_SUB_TEXT_COLOR,
      normalized.customLightReaderSubTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_ASSET_ID,
      normalized.customLightReaderBackgroundAssetId);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_IMAGE_FIT,
      normalized.customLightReaderBackgroundImageFit);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_CONTENT_TONE,
      normalized.customLightReaderContentTone);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_COLOR,
      normalized.customDarkReaderBackgroundColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_TEXT_COLOR, normalized.customDarkReaderTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_SUB_TEXT_COLOR,
      normalized.customDarkReaderSubTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_ASSET_ID,
      normalized.customDarkReaderBackgroundAssetId);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_IMAGE_FIT,
      normalized.customDarkReaderBackgroundImageFit);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_CONTENT_TONE,
      normalized.customDarkReaderContentTone);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH,
      normalized.customLightStartupImagePath);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH,
      normalized.customDarkStartupImagePath);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TITLE,
      normalized.customLightStartupTitle);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TITLE,
      normalized.customDarkStartupTitle);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_SUBTITLE,
      normalized.customLightStartupSubtitle);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_SUBTITLE,
      normalized.customDarkStartupSubtitle);
    await AppThemeSettingsStore.putOverrides(store, normalized);
    await store.flush();
    CloudSyncChangeTracker.markPreferenceChanged();
  }

  static applyToStorage(settings: AppThemeSettings): void {
    const normalized = AppThemeSettingsStore.clone(settings);
    AppThemeSettingsStore.cachedSettings = AppThemeSettingsStore.clone(normalized);
    const dark = AppStorage.get<boolean>('appDarkMode') || false;
    AppThemeSettingsStore.appliedCustomDark = normalized.themeId === ThemeIds.CUSTOM ? dark : null;
    const theme = normalized.themeId === ThemeIds.CUSTOM ?
      AppThemeSettingsStore.customTheme(normalized, dark) :
      BuiltinThemeRegistry.findById(normalized.themeId);
    if (normalized.themeId === ThemeIds.CUSTOM) {
      AppThemeSettingsStore.applyCustomAppearance(theme, normalized);
    }
    AppStorage.setOrCreate(ThemeRuntime.KEY_CUSTOM_BASE_THEME_ID, normalized.customBaseThemeId);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES,
      JSON.stringify(normalized.customLightSources));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES,
      JSON.stringify(normalized.customDarkSources));
    ThemeRuntime.applyPack(
      theme,
      normalized.lightAccentColor,
      normalized.darkAccentColor,
      normalized.lightButtonColor,
      normalized.darkButtonColor
    );
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_THEME_ID, normalized.themeId);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_THEME_BOOK_COVER_ENABLED,
      normalized.themeBookCoverEnabled);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_THEME_BOOK_FRAME_ENABLED,
      normalized.themeBookFrameEnabled);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_LIGHT_ACCENT_COLOR, normalized.lightAccentColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_DARK_ACCENT_COLOR, normalized.darkAccentColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_LIGHT_BUTTON_COLOR, normalized.lightButtonColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_DARK_BUTTON_COLOR, normalized.darkButtonColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID, normalized.customBaseThemeId);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES,
      JSON.stringify(normalized.customLightSources));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES,
      JSON.stringify(normalized.customDarkSources));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_ACCENT_COLOR, normalized.customLightAccentColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_ACCENT_COLOR, normalized.customDarkAccentColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_BUTTON_COLOR, normalized.customLightButtonColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_BUTTON_COLOR, normalized.customDarkButtonColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR,
      normalized.customLightReaderBackgroundColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_TEXT_COLOR,
      normalized.customLightReaderTextColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_SUB_TEXT_COLOR,
      normalized.customLightReaderSubTextColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_ASSET_ID,
      normalized.customLightReaderBackgroundAssetId);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_IMAGE_FIT,
      normalized.customLightReaderBackgroundImageFit);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_CONTENT_TONE,
      normalized.customLightReaderContentTone);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_COLOR,
      normalized.customDarkReaderBackgroundColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_TEXT_COLOR,
      normalized.customDarkReaderTextColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_SUB_TEXT_COLOR,
      normalized.customDarkReaderSubTextColor);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_ASSET_ID,
      normalized.customDarkReaderBackgroundAssetId);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_IMAGE_FIT,
      normalized.customDarkReaderBackgroundImageFit);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_CONTENT_TONE,
      normalized.customDarkReaderContentTone);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH,
      normalized.customLightStartupImagePath);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH,
      normalized.customDarkStartupImagePath);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TITLE,
      normalized.customLightStartupTitle);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TITLE,
      normalized.customDarkStartupTitle);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_SUBTITLE,
      normalized.customLightStartupSubtitle);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_SUBTITLE,
      normalized.customDarkStartupSubtitle);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_PALETTE,
      JSON.stringify(normalized.customLightPalette));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_PALETTE,
      JSON.stringify(normalized.customDarkPalette));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_EMPHASIS,
      JSON.stringify(normalized.customLightEmphasis));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_EMPHASIS,
      JSON.stringify(normalized.customDarkEmphasis));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_APP_FONT_FAMILY, normalized.customAppFontFamily);
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_RADIUS, JSON.stringify(normalized.customRadius));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TEXT,
      JSON.stringify(normalized.customLightStartupText));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TEXT,
      JSON.stringify(normalized.customDarkStartupText));
    AppStorage.setOrCreate(AppThemeSettingsStore.KEY_CUSTOM_PREVIEW_IMAGE_PATH, normalized.customPreviewImagePath);
    ShelfThemeOrnaments.sync();
  }

  static accentColor(darkMode: boolean): string {
    return AppStorage.get<string>(darkMode ?
      AppThemeSettingsStore.KEY_DARK_ACCENT_COLOR :
      AppThemeSettingsStore.KEY_LIGHT_ACCENT_COLOR) || (darkMode ?
      AppThemeSettingsStore.DEFAULT_DARK_ACCENT_COLOR :
      AppThemeSettingsStore.DEFAULT_LIGHT_ACCENT_COLOR);
  }

  static buttonColor(darkMode: boolean): string {
    return AppStorage.get<string>(darkMode ?
      AppThemeSettingsStore.KEY_DARK_BUTTON_COLOR :
      AppThemeSettingsStore.KEY_LIGHT_BUTTON_COLOR) || (darkMode ?
      AppThemeSettingsStore.DEFAULT_DARK_BUTTON_COLOR :
      AppThemeSettingsStore.DEFAULT_LIGHT_BUTTON_COLOR);
  }

  static createForTheme(themeId: string): AppThemeSettings {
    const normalizedThemeId = AppThemeSettingsStore.normalizeThemeId(themeId);
    const settings = AppThemeSettingsStore.defaultsForTheme(
      normalizedThemeId === ThemeIds.CUSTOM ? BuiltinThemeRegistry.DEFAULT_THEME_ID : normalizedThemeId);
    settings.themeId = normalizedThemeId;
    settings.customBaseThemeId = BuiltinThemeRegistry.normalizeBuiltinId(normalizedThemeId);
    settings.customLightSources = AppThemeSettingsStore.sourcesForTheme(settings.customBaseThemeId);
    settings.customDarkSources = AppThemeSettingsStore.sourcesForTheme(settings.customBaseThemeId);
    settings.customLightAccentColor = settings.lightAccentColor;
    settings.customDarkAccentColor = settings.darkAccentColor;
    settings.customLightButtonColor = settings.lightButtonColor;
    settings.customDarkButtonColor = settings.darkButtonColor;
    if (normalizedThemeId === ThemeIds.CUSTOM) {
      AppThemeSettingsStore.useCustomColors(settings);
    }
    return settings;
  }

  static cloneSettings(settings: AppThemeSettings): AppThemeSettings {
    return AppThemeSettingsStore.clone(settings);
  }

  static applyCustomSnapshot(target: AppThemeSettings, snapshot: AppThemeSettings): AppThemeSettings {
    const settings = AppThemeSettingsStore.clone(target);
    AppThemeSettingsStore.copyCustom(snapshot, settings);
    if (settings.themeId === ThemeIds.CUSTOM) {
      AppThemeSettingsStore.useCustomColors(settings);
    }
    return AppThemeSettingsStore.clone(settings);
  }

  static activateTheme(themeId: string, previous: AppThemeSettings): AppThemeSettings {
    const normalizedThemeId = AppThemeSettingsStore.normalizeThemeId(themeId);
    const settings = AppThemeSettingsStore.defaultsForTheme(normalizedThemeId === ThemeIds.CUSTOM ?
      previous.customBaseThemeId : normalizedThemeId);
    settings.themeId = normalizedThemeId;
    settings.themeBookCoverEnabled = previous.themeBookCoverEnabled;
    settings.themeBookFrameEnabled = previous.themeBookFrameEnabled;
    AppThemeSettingsStore.copyCustom(previous, settings);
    if (normalizedThemeId === ThemeIds.CUSTOM) {
      AppThemeSettingsStore.useCustomColors(settings);
    }
    return AppThemeSettingsStore.clone(settings);
  }

  static customTheme(settings: AppThemeSettings, darkMode: boolean): ThemePack {
    const normalized = AppThemeSettingsStore.clone(settings);
    const light = normalized.customLightSources;
    const dark = normalized.customDarkSources;
    const theme = BuiltinThemeRegistry.customTheme(normalized.customBaseThemeId);
    theme.light.colors = BuiltinThemeRegistry.findById(light.paletteThemeId).light.colors;
    theme.light.reader = BuiltinThemeRegistry.findById(light.readerThemeId).light.reader;
    theme.light.regexEmphasis = BuiltinThemeRegistry.findById(light.bubbleThemeId).light.regexEmphasis;
    theme.dark.colors = BuiltinThemeRegistry.findById(dark.paletteThemeId).dark.colors;
    theme.dark.reader = BuiltinThemeRegistry.findById(dark.readerThemeId).dark.reader;
    theme.dark.regexEmphasis = BuiltinThemeRegistry.findById(dark.bubbleThemeId).dark.regexEmphasis;
    const active = darkMode ? dark : light;
    const startupTheme = BuiltinThemeRegistry.findById(active.startupThemeId);
    const typographyTheme = BuiltinThemeRegistry.findById(active.typographyThemeId);
    const navigationTheme = BuiltinThemeRegistry.findById(active.navigationThemeId);
    const bookTheme = BuiltinThemeRegistry.findById(active.bookThemeId);
    // Reader typography/layout is shared by both color modes. Keep light as the
    // canonical persisted source for backward-compatible custom-theme data.
    const layoutTheme = BuiltinThemeRegistry.findById(light.layoutThemeId);
    const radiusTheme = BuiltinThemeRegistry.findById(active.radiusThemeId);
    // 磨砂参数跟随完整配色的来源主题；glassThemeId 只为兼容旧数据保留。
    const glassTheme = BuiltinThemeRegistry.findById(active.paletteThemeId);
    theme.typography = typographyTheme.typography;
    theme.startup = startupTheme.startup;
    theme.navigation = navigationTheme.navigation;
    theme.book = bookTheme.book;
    theme.readerLayout = layoutTheme.readerLayout;
    theme.radius = radiusTheme.radius;
    theme.glass = glassTheme.glass;
    AppThemeSettingsStore.applyCustomAppearance(theme, normalized);
    AppThemeSettingsStore.applyOverrides(theme, normalized);
    // 强调色、按钮色、危险色带透明度时叠到页面底色上（同 ThemeRuntime.publishVariant），预览和实际一致。
    const lightColors = theme.light.colors;
    const darkColors = theme.dark.colors;
    lightColors.accentColor = HexColor.over(normalized.customLightAccentColor, lightColors.pageColor);
    lightColors.buttonColor = HexColor.over(normalized.customLightButtonColor, lightColors.pageColor);
    lightColors.dangerColor = HexColor.over(lightColors.dangerColor, lightColors.pageColor);
    darkColors.accentColor = HexColor.over(normalized.customDarkAccentColor, darkColors.pageColor);
    darkColors.buttonColor = HexColor.over(normalized.customDarkButtonColor, darkColors.pageColor);
    darkColors.dangerColor = HexColor.over(darkColors.dangerColor, darkColors.pageColor);
    return theme;
  }

  /** 方案自己覆盖的配色与强调气泡，盖在部件来源主题的令牌之上。 */
  static applyOverrides(theme: ThemePack, settings: AppThemeSettings): void {
    AppThemeSettingsStore.applyPaletteOverride(theme.light.colors, settings.customLightPalette);
    AppThemeSettingsStore.applyPaletteOverride(theme.dark.colors, settings.customDarkPalette);
    AppThemeSettingsStore.applyEmphasisOverride(theme.light.regexEmphasis, settings.customLightEmphasis, false);
    AppThemeSettingsStore.applyEmphasisOverride(theme.dark.regexEmphasis, settings.customDarkEmphasis, true);
    if (settings.customAppFontFamily) theme.typography.appFontFamily = settings.customAppFontFamily;
    const radius = settings.customRadius;
    if (radius.small >= 0) theme.radius.small = radius.small;
    if (radius.medium >= 0) theme.radius.medium = radius.medium;
    if (radius.large >= 0) theme.radius.large = radius.large;
    if (radius.card >= 0) theme.radius.card = radius.card;
    if (radius.button >= 0) theme.radius.button = radius.button;
    if (radius.bubble >= 0) theme.radius.bubble = radius.bubble;
  }

  private static applyPaletteOverride(colors: ThemeColorTokens, override: ThemeColorOverrides): void {
    if (override.pageColor) colors.pageColor = override.pageColor;
    if (override.cardColor) colors.cardColor = override.cardColor;
    if (override.inputColor) colors.inputColor = override.inputColor;
    if (override.primaryTextColor) colors.primaryTextColor = override.primaryTextColor;
    if (override.subTextColor) colors.subTextColor = override.subTextColor;
    if (override.dividerColor) colors.dividerColor = override.dividerColor;
    if (override.dangerColor) colors.dangerColor = override.dangerColor;
  }

  private static applyEmphasisOverride(tokens: ThemeRegexEmphasisTokens, override: ThemeEmphasisOverrides,
    darkMode: boolean): void {
    if (override.mode) tokens.emphasisMode = override.mode;
    if (override.bubbleStyle) tokens.bubbleStyle = override.bubbleStyle;
    if (override.color) tokens.emphasisColor = override.color;
    if (override.textColor) tokens.emphasisTextColor = override.textColor;
    const comment = normalizeCommentBubble(override.comment);
    if (!commentBubbleIsEmpty(comment)) {
      // 逐项盖在来源主题的段评设置上；换一个新对象，不改到来源主题。
      const merged = normalizeCommentBubble(tokens.commentBubble);
      if (comment.shape) merged.shape = comment.shape;
      if (comment.radius >= 0) merged.radius = comment.radius;
      if (comment.fill) merged.fill = comment.fill;
      if (comment.stroke) merged.stroke = comment.stroke;
      if (comment.text) merged.text = comment.text;
      if (comment.ornament) merged.ornament = comment.ornament;
      if (comment.ornamentColor) merged.ornamentColor = comment.ornamentColor;
      if (comment.ornamentCorner) merged.ornamentCorner = comment.ornamentCorner;
      if (comment.ornamentSize >= 0) merged.ornamentSize = comment.ornamentSize;
      if (comment.image === COMMENT_IMAGE_NONE) {
        copyCommentImage(merged, new ThemePackageCommentBubble());
      } else if (isPackThemeId(comment.image)) {
        const packComment = AppThemeSettingsStore.packCommentBubble(comment.image, darkMode);
        if (commentBubbleHasImage(packComment)) copyCommentImage(merged, packComment);
        else copyCommentImage(merged, new ThemePackageCommentBubble());
      }
      if (isPackThemeId(comment.ornamentImage)) {
        merged.ornamentImage = AppThemeSettingsStore.packCommentBubble(comment.ornamentImage, darkMode).ornamentImage;
      }
      tokens.commentBubble = merged;
    }
    const title = AppThemeSettingsStore.normalizeTitleEmphasis(override.title);
    if (AppThemeSettingsStore.titleEmphasisOverridden(title)) {
      // 同样换一个新对象。mode 为 off 时整组清空（来源主题设了标题强调、方案要不设置）。
      const next = new ThemeTitleEmphasisTokens();
      const base = tokens.title;
      if (title.mode !== 'off') {
        next.mode = title.mode || (base ? base.mode : '');
        next.bubbleStyle = title.bubbleStyle || (base ? base.bubbleStyle : '');
        next.color = title.color || (base ? base.color : '');
        next.textColor = title.textColor || (base ? base.textColor : '');
      }
      tokens.title = next;
    }
    // 章首装饰整套换：'none' 清空，pack:<id> 取那个包这个模式的（包不在这台设备上时等于没有）。
    const head = AppThemeSettingsStore.normalizeChapterHeadOverride(override.chapterHead);
    if (head === CHAPTER_HEAD_NONE) {
      tokens.chapterHead = new ThemePackageChapterHead();
    } else if (head) {
      const pack = BuiltinThemeRegistry.findById(head);
      tokens.chapterHead = pack.id === head ?
        normalizeChapterHead((darkMode ? pack.dark : pack.light).regexEmphasis.chapterHead) : new ThemePackageChapterHead();
    }
  }

  /** 只收空串、'none' 和 pack:<id>。 */
  static normalizeChapterHeadOverride(value: string | null | undefined): string {
    const text = typeof value === 'string' ? value.trim() : '';
    return text === CHAPTER_HEAD_NONE || isPackThemeId(text) ? text.substring(0, 80) : '';
  }

  /**
   * 方案覆盖里 pack:<id> 指向的那个包这个模式的段评设置（素材已是本机 URI）。包不在这台设备上时
   * findById 回到默认主题，取出来没有图片，段评按形状画。
   */
  private static packCommentBubble(packThemeId: string, darkMode: boolean): ThemePackageCommentBubble {
    const pack = BuiltinThemeRegistry.findById(packThemeId);
    if (pack.id !== packThemeId) return new ThemePackageCommentBubble();
    return normalizeCommentBubble((darkMode ? pack.dark : pack.light).regexEmphasis.commentBubble);
  }

  static hasOverrides(settings: AppThemeSettings): boolean {
    return !!settings.customAppFontFamily || AppThemeSettingsStore.hasRadiusOverride(settings.customRadius) ||
      AppThemeSettingsStore.hasStartupTextStyle(settings.customLightStartupText) ||
      AppThemeSettingsStore.hasStartupTextStyle(settings.customDarkStartupText) ||
      AppThemeSettingsStore.hasPaletteOverride(settings.customLightPalette) ||
      AppThemeSettingsStore.hasPaletteOverride(settings.customDarkPalette) ||
      AppThemeSettingsStore.hasEmphasisOverride(settings.customLightEmphasis) ||
      AppThemeSettingsStore.hasEmphasisOverride(settings.customDarkEmphasis);
  }

  static hasPaletteOverride(override: ThemeColorOverrides): boolean {
    return !!(override.pageColor || override.cardColor || override.inputColor || override.primaryTextColor ||
      override.subTextColor || override.dividerColor || override.dangerColor);
  }

  static hasEmphasisOverride(override: ThemeEmphasisOverrides): boolean {
    return !!(override.mode || override.bubbleStyle || override.color || override.textColor) ||
      !commentBubbleIsEmpty(override.comment) || AppThemeSettingsStore.titleEmphasisOverridden(override.title) ||
      !!AppThemeSettingsStore.normalizeChapterHeadOverride(override.chapterHead);
  }

  static hasRadiusOverride(radius: ThemeRadiusOverrides): boolean {
    return radius.small >= 0 || radius.medium >= 0 || radius.large >= 0 || radius.card >= 0 ||
      radius.button >= 0 || radius.bubble >= 0;
  }

  static hasStartupTextStyle(style: ThemeStartupTextStyle): boolean {
    return !!(style.titleColor || style.subtitleColor || style.titleSize > 0 || style.subtitleSize > 0);
  }

  static parseRadius(raw: string): ThemeRadiusOverrides {
    if (!raw) return new ThemeRadiusOverrides();
    try {
      return AppThemeSettingsStore.normalizeRadius(JSON.parse(raw) as ThemeRadiusOverrides);
    } catch (_) {
      return new ThemeRadiusOverrides();
    }
  }

  /** 0 到 48 的整数保留，其余当作跟随（-1）。 */
  static normalizeRadius(source: ThemeRadiusOverrides | null | undefined): ThemeRadiusOverrides {
    const result = new ThemeRadiusOverrides();
    if (!source) return result;
    const pick = (value: number | undefined): number =>
      typeof value === 'number' && isFinite(value) && value >= 0 ? Math.min(48, Math.round(value)) : -1;
    result.small = pick(source.small);
    result.medium = pick(source.medium);
    result.large = pick(source.large);
    result.card = pick(source.card);
    result.button = pick(source.button);
    result.bubble = pick(source.bubble);
    return result;
  }

  static parseStartupText(raw: string): ThemeStartupTextStyle {
    if (!raw) return new ThemeStartupTextStyle();
    try {
      return AppThemeSettingsStore.normalizeStartupText(JSON.parse(raw) as ThemeStartupTextStyle);
    } catch (_) {
      return new ThemeStartupTextStyle();
    }
  }

  static normalizeStartupText(source: ThemeStartupTextStyle | null | undefined): ThemeStartupTextStyle {
    const result = new ThemeStartupTextStyle();
    if (!source) return result;
    result.titleColor = HexColor.parseAlpha(source.titleColor || '');
    result.subtitleColor = HexColor.parseAlpha(source.subtitleColor || '');
    const size = (value: number | undefined, min: number, max: number): number =>
      typeof value === 'number' && isFinite(value) && value > 0 ? Math.max(min, Math.min(max, Math.round(value))) : 0;
    result.titleSize = size(source.titleSize, 12, 48);
    result.subtitleSize = size(source.subtitleSize, 8, 28);
    return result;
  }

  static parsePalette(raw: string): ThemeColorOverrides {
    if (!raw) return new ThemeColorOverrides();
    try {
      return AppThemeSettingsStore.normalizePalette(JSON.parse(raw) as ThemeColorOverrides);
    } catch (_) {
      return new ThemeColorOverrides();
    }
  }

  static parseEmphasis(raw: string): ThemeEmphasisOverrides {
    if (!raw) return new ThemeEmphasisOverrides();
    try {
      return AppThemeSettingsStore.normalizeEmphasis(JSON.parse(raw) as ThemeEmphasisOverrides);
    } catch (_) {
      return new ThemeEmphasisOverrides();
    }
  }

  /** 只保留合法的颜色（页面底色 #RRGGBB，其余可带透明度）；其余项清空（跟随主题）。 */
  static normalizePalette(source: ThemeColorOverrides | null | undefined): ThemeColorOverrides {
    const result = new ThemeColorOverrides();
    if (!source) return result;
    result.pageColor = HexColor.parse(source.pageColor || '');
    result.cardColor = HexColor.parseAlpha(source.cardColor || '');
    result.inputColor = HexColor.parseAlpha(source.inputColor || '');
    result.primaryTextColor = HexColor.parseAlpha(source.primaryTextColor || '');
    result.subTextColor = HexColor.parseAlpha(source.subTextColor || '');
    result.dividerColor = HexColor.parseAlpha(source.dividerColor || '');
    result.dangerColor = HexColor.parseAlpha(source.dangerColor || '');
    return result;
  }

  static normalizeEmphasis(source: ThemeEmphasisOverrides | null | undefined): ThemeEmphasisOverrides {
    const result = new ThemeEmphasisOverrides();
    if (!source) return result;
    const mode = (source.mode || '').trim();
    result.mode = mode === 'none' || mode === 'text' || mode === 'highlight' || mode === 'bubble' ? mode : '';
    result.bubbleStyle = (source.bubbleStyle || '').trim().substring(0, 80);
    result.color = HexColor.parseAlpha(source.color || '');
    result.textColor = HexColor.parseAlpha(source.textColor || '');
    result.comment = normalizeCommentBubble(source.comment);
    result.title = AppThemeSettingsStore.normalizeTitleEmphasis(source.title);
    result.chapterHead = AppThemeSettingsStore.normalizeChapterHeadOverride(source.chapterHead);
    return result;
  }

  /** 标题强调覆盖：mode 只收 off/none/text/highlight/bubble（off 表示强制不设置），颜色可带透明度。 */
  static normalizeTitleEmphasis(source: ThemeTitleEmphasisTokens | null | undefined): ThemeTitleEmphasisTokens {
    const result = new ThemeTitleEmphasisTokens();
    if (!source || typeof source !== 'object') return result;
    const mode = (source.mode || '').trim();
    result.mode = mode === 'off' || mode === 'none' || mode === 'text' || mode === 'highlight' || mode === 'bubble' ?
      mode : '';
    result.bubbleStyle = (source.bubbleStyle || '').trim().substring(0, 80);
    result.color = HexColor.parseAlpha(source.color || '');
    result.textColor = HexColor.parseAlpha(source.textColor || '');
    return result;
  }

  static titleEmphasisOverridden(source: ThemeTitleEmphasisTokens | null | undefined): boolean {
    return !!source && !!(source.mode || source.bubbleStyle || source.color || source.textColor);
  }

  private static async putOverrides(store: preferences.Preferences, settings: AppThemeSettings): Promise<void> {
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_PALETTE, JSON.stringify(settings.customLightPalette));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_PALETTE, JSON.stringify(settings.customDarkPalette));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_EMPHASIS, JSON.stringify(settings.customLightEmphasis));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_EMPHASIS, JSON.stringify(settings.customDarkEmphasis));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_APP_FONT_FAMILY, settings.customAppFontFamily);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_RADIUS, JSON.stringify(settings.customRadius));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TEXT, JSON.stringify(settings.customLightStartupText));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TEXT, JSON.stringify(settings.customDarkStartupText));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_PREVIEW_IMAGE_PATH, settings.customPreviewImagePath);
  }

  static currentCustomTheme(darkMode: boolean): ThemePack {
    if (AppThemeSettingsStore.cachedSettings) {
      return AppThemeSettingsStore.customTheme(AppThemeSettingsStore.cachedSettings, darkMode);
    }
    const settings = AppThemeSettingsStore.createForTheme(ThemeIds.CUSTOM);
    settings.customBaseThemeId = BuiltinThemeRegistry.normalizeBuiltinId(
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID) || settings.customBaseThemeId);
    settings.customLightSources = AppThemeSettingsStore.parseSources(
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES) || '', settings.customBaseThemeId);
    settings.customDarkSources = AppThemeSettingsStore.parseSources(
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES) || '', settings.customBaseThemeId);
    return AppThemeSettingsStore.customTheme(settings, darkMode);
  }

  static reapplyCustomForMode(darkMode: boolean): void {
    if (!AppThemeSettingsStore.cachedSettings ||
      AppThemeSettingsStore.cachedSettings.themeId !== ThemeIds.CUSTOM) {
      return;
    }
    // 已经按这种深浅色组好的不再重发：重发会让主题版本号加一，阅读页当成换了主题、各页面整体重建。
    // 回到前台时只凭“主题 ID + 深浅色”判断会误判（冷启动时主题还没载入，记下的是默认主题）。
    if (AppThemeSettingsStore.appliedCustomDark === darkMode) return;
    AppThemeSettingsStore.applyToStorage(AppThemeSettingsStore.cachedSettings);
  }

  /**
   * 素笺之前存下的自定义设置只升级一次：有旧数据时把底子和部件来源里的 plain-default 换成原默认主题并写回，
   * 没存过自定义设置的（新安装）只记下版本号。
   */
  private static async upgradeStoredDefaultBase(store: preferences.Preferences, settings: AppThemeSettings):
    Promise<void> {
    const stored = await store.get(AppThemeSettingsStore.KEY_DEFAULT_BASE_REVISION, 0);
    if (!DefaultBaseRevision.isLegacy(typeof stored === 'number' ? stored : 0)) return;
    if (await store.has(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID) ||
      await store.has(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES) ||
      await store.has(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES)) {
      AppThemeSettingsStore.upgradeLegacyDefaultBase(settings);
      await store.put(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID, settings.customBaseThemeId);
      await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES, JSON.stringify(settings.customLightSources));
      await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES, JSON.stringify(settings.customDarkSources));
    }
    await store.put(AppThemeSettingsStore.KEY_DEFAULT_BASE_REVISION, DefaultBaseRevision.CURRENT);
    await store.flush();
  }

  /** 旧方案的底子和各部件来源：plain-default 当时指素笺之前的默认主题，换成 plain-base。 */
  private static upgradeLegacyDefaultBase(settings: AppThemeSettings): void {
    settings.customBaseThemeId = DefaultBaseRevision.upgradeId(settings.customBaseThemeId);
    for (const sources of [settings.customLightSources, settings.customDarkSources]) {
      sources.startupThemeId = DefaultBaseRevision.upgradeId(sources.startupThemeId);
      sources.paletteThemeId = DefaultBaseRevision.upgradeId(sources.paletteThemeId);
      sources.readerThemeId = DefaultBaseRevision.upgradeId(sources.readerThemeId);
      sources.ttsPanelThemeId = DefaultBaseRevision.upgradeId(sources.ttsPanelThemeId);
      sources.bubbleThemeId = DefaultBaseRevision.upgradeId(sources.bubbleThemeId);
      sources.navigationThemeId = DefaultBaseRevision.upgradeId(sources.navigationThemeId);
      sources.bookThemeId = DefaultBaseRevision.upgradeId(sources.bookThemeId);
      sources.homeBackdropThemeId = DefaultBaseRevision.upgradeId(sources.homeBackdropThemeId);
      sources.typographyThemeId = DefaultBaseRevision.upgradeId(sources.typographyThemeId);
      sources.layoutThemeId = DefaultBaseRevision.upgradeId(sources.layoutThemeId);
      sources.radiusThemeId = DefaultBaseRevision.upgradeId(sources.radiusThemeId);
      sources.glassThemeId = DefaultBaseRevision.upgradeId(sources.glassThemeId);
    }
    settings.defaultBaseRevision = DefaultBaseRevision.CURRENT;
  }

  /**
   * 默认主题早期的石板灰几乎不带色相，选中态与普通文字分不开；已保存的旧灰色换成新的冷调石板色，
   * 其他用户自选的颜色保持不动。
   */
  private static upgradeLegacyPlainDefaultColors(settings: AppThemeSettings, defaults: AppThemeSettings): void {
    // 第二组是开发中短暂用过的蓝色，测试机上可能已保存；第三组是默认主题改成“留白”之前的石板蓝。
    if (['#5B6573', '#3366CC', '#4A5F7E'].includes(settings.lightAccentColor.toUpperCase())) {
      settings.lightAccentColor = defaults.lightAccentColor;
    }
    if (['#AAB2BD', '#8FB5F0', '#9DB1CF'].includes(settings.darkAccentColor.toUpperCase())) {
      settings.darkAccentColor = defaults.darkAccentColor;
    }
    if (['#505967', '#2D5DB8', '#435673'].includes(settings.lightButtonColor.toUpperCase())) {
      settings.lightButtonColor = defaults.lightButtonColor;
    }
    if (['#737D8A', '#3F72C2', '#62748F'].includes(settings.darkButtonColor.toUpperCase())) {
      settings.darkButtonColor = defaults.darkButtonColor;
    }
  }

  private static defaultsForTheme(themeId: string): AppThemeSettings {
    const normalizedThemeId = BuiltinThemeRegistry.normalizeBuiltinId(themeId);
    const theme: ThemePack = BuiltinThemeRegistry.findById(normalizedThemeId);
    const settings = new AppThemeSettings();
    settings.themeId = normalizedThemeId;
    settings.customBaseThemeId = normalizedThemeId;
    settings.customLightSources = AppThemeSettingsStore.sourcesForTheme(normalizedThemeId);
    settings.customDarkSources = AppThemeSettingsStore.sourcesForTheme(normalizedThemeId);
    settings.lightAccentColor = AppThemeSettingsStore.normalizeAlphaColor(
      theme.light.colors.accentColor, AppThemeSettingsStore.DEFAULT_LIGHT_ACCENT_COLOR);
    settings.darkAccentColor = AppThemeSettingsStore.normalizeAlphaColor(
      theme.dark.colors.accentColor, AppThemeSettingsStore.DEFAULT_DARK_ACCENT_COLOR);
    settings.lightButtonColor = AppThemeSettingsStore.normalizeAlphaColor(
      theme.light.colors.buttonColor, AppThemeSettingsStore.DEFAULT_LIGHT_BUTTON_COLOR);
    settings.darkButtonColor = AppThemeSettingsStore.normalizeAlphaColor(
      theme.dark.colors.buttonColor, AppThemeSettingsStore.DEFAULT_DARK_BUTTON_COLOR);
    settings.customLightReaderBackgroundColor = theme.light.reader.backgroundColor;
    settings.customLightReaderTextColor = theme.light.reader.textColor;
    settings.customLightReaderSubTextColor = theme.light.reader.subTextColor;
    settings.customLightReaderBackgroundAssetId = theme.light.reader.backgroundAssetId;
    settings.customLightReaderBackgroundImageFit = theme.light.reader.backgroundImageFit;
    settings.customLightReaderContentTone = theme.light.reader.contentTone;
    settings.customDarkReaderBackgroundColor = theme.dark.reader.backgroundColor;
    settings.customDarkReaderTextColor = theme.dark.reader.textColor;
    settings.customDarkReaderSubTextColor = theme.dark.reader.subTextColor;
    settings.customDarkReaderBackgroundAssetId = theme.dark.reader.backgroundAssetId;
    settings.customDarkReaderBackgroundImageFit = theme.dark.reader.backgroundImageFit;
    settings.customDarkReaderContentTone = theme.dark.reader.contentTone;
    return settings;
  }

  static normalizeThemeId(themeId: string): string {
    return BuiltinThemeRegistry.normalizeId(themeId);
  }

  static normalizeColor(value: string, fallback: string): string {
    return HexColor.normalize(value, fallback);
  }

  /** 允许带透明度（#AARRGGBB）的那几项颜色用：强调色、按钮色、阅读正文与页眉页脚色。 */
  static normalizeAlphaColor(value: string, fallback: string): string {
    return HexColor.parseAlpha(value) || fallback;
  }

  static sourcesForTheme(themeId: string): ThemeComponentSourceIds {
    const normalized = BuiltinThemeRegistry.normalizeBuiltinId(themeId);
    const sources = new ThemeComponentSourceIds();
    sources.startupThemeId = normalized;
    sources.paletteThemeId = normalized;
    sources.readerThemeId = normalized;
    sources.ttsPanelThemeId = normalized;
    sources.bubbleThemeId = normalized;
    sources.navigationThemeId = normalized;
    sources.bookThemeId = normalized;
    sources.homeBackdropThemeId = normalized;
    sources.typographyThemeId = normalized;
    sources.layoutThemeId = normalized;
    sources.radiusThemeId = normalized;
    sources.glassThemeId = normalized;
    return sources;
  }

  static cloneSources(source: ThemeComponentSourceIds, fallbackThemeId: string): ThemeComponentSourceIds {
    return AppThemeSettingsStore.normalizeSources(source, fallbackThemeId);
  }

  private static parseSources(raw: string, fallbackThemeId: string): ThemeComponentSourceIds {
    if (!raw) {
      return AppThemeSettingsStore.sourcesForTheme(fallbackThemeId);
    }
    try {
      return AppThemeSettingsStore.normalizeSources(JSON.parse(raw) as ThemeComponentSourceIds, fallbackThemeId);
    } catch (_) {
      return AppThemeSettingsStore.sourcesForTheme(fallbackThemeId);
    }
  }

  private static normalizeSources(
    source: ThemeComponentSourceIds | null | undefined,
    fallbackThemeId: string
  ): ThemeComponentSourceIds {
    const fallback = BuiltinThemeRegistry.normalizeBuiltinId(fallbackThemeId);
    const normalized = new ThemeComponentSourceIds();
    normalized.startupThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.startupThemeId || fallback);
    normalized.paletteThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.paletteThemeId || fallback);
    normalized.readerThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.readerThemeId || fallback);
    normalized.ttsPanelThemeId = BuiltinThemeRegistry.normalizeBuiltinId(
      source?.ttsPanelThemeId || source?.readerThemeId || fallback);
    normalized.bubbleThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.bubbleThemeId || fallback);
    normalized.navigationThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.navigationThemeId || fallback);
    normalized.bookThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.bookThemeId || fallback);
    normalized.homeBackdropThemeId = BuiltinThemeRegistry.normalizeBuiltinId(
      source?.homeBackdropThemeId || source?.startupThemeId || fallback);
    normalized.typographyThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.typographyThemeId || fallback);
    normalized.layoutThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.layoutThemeId || fallback);
    normalized.radiusThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.radiusThemeId || fallback);
    normalized.glassThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source?.glassThemeId || fallback);
    return normalized;
  }

  // getPreferences 返回时整份数据已在内存里，用 getSync 直接取：启动时 load 连着读三十多项，
  // 每次 await store.get 都要绕一趟事件循环，冷启动时主线程排着别的启动任务，一来一回拖慢首帧。
  private static async getString(
    store: preferences.Preferences,
    key: string,
    fallback: string
  ): Promise<string> {
    const value = store.getSync(key, fallback);
    return typeof value === 'string' ? value : fallback;
  }

  private static async getBoolean(
    store: preferences.Preferences,
    key: string,
    fallback: boolean
  ): Promise<boolean> {
    const value = store.getSync(key, fallback);
    return typeof value === 'boolean' ? value : fallback;
  }

  private static clone(source: AppThemeSettings): AppThemeSettings {
    const settings = new AppThemeSettings();
    const currentThemeId = AppStorage.get<string>(AppThemeSettingsStore.KEY_THEME_ID) ||
      AppThemeSettingsStore.DEFAULT_THEME_ID;
    settings.themeId = AppThemeSettingsStore.normalizeThemeId(source.themeId || currentThemeId);
    settings.themeBookCoverEnabled = source.themeBookCoverEnabled === true;
    // 旧版本或云端旧数据没有这一项：两者原来是同一个开关，沿用主题封面的值。
    settings.themeBookFrameEnabled = typeof source.themeBookFrameEnabled === 'boolean' ?
      source.themeBookFrameEnabled : settings.themeBookCoverEnabled;
    settings.themeApplyLayoutEnabled = source.themeApplyLayoutEnabled === true;
    settings.customBaseThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source.customBaseThemeId);
    settings.customLightSources = AppThemeSettingsStore.normalizeSources(
      source.customLightSources, settings.customBaseThemeId);
    settings.customDarkSources = AppThemeSettingsStore.normalizeSources(
      source.customDarkSources, settings.customBaseThemeId);
    settings.customDarkSources.layoutThemeId = settings.customLightSources.layoutThemeId;
    // 方案列表、云同步和主题包里的旧方案没有这项：读进来时就按原默认主题打底（见 DefaultBaseRevision）。
    if (DefaultBaseRevision.isLegacy(source.defaultBaseRevision)) {
      AppThemeSettingsStore.upgradeLegacyDefaultBase(settings);
    }
    const defaults = AppThemeSettingsStore.defaultsForTheme(settings.themeId === ThemeIds.CUSTOM ?
      settings.customBaseThemeId : settings.themeId);
    settings.lightAccentColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.lightAccentColor, defaults.lightAccentColor);
    settings.darkAccentColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.darkAccentColor, defaults.darkAccentColor);
    settings.lightButtonColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.lightButtonColor, defaults.lightButtonColor);
    settings.darkButtonColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.darkButtonColor, defaults.darkButtonColor);
    settings.customLightAccentColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customLightAccentColor, settings.lightAccentColor);
    settings.customDarkAccentColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customDarkAccentColor, settings.darkAccentColor);
    settings.customLightButtonColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customLightButtonColor, settings.lightButtonColor);
    settings.customDarkButtonColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customDarkButtonColor, settings.darkButtonColor);
    settings.customLightReaderBackgroundColor = AppThemeSettingsStore.normalizeColor(
      source.customLightReaderBackgroundColor, defaults.customLightReaderBackgroundColor);
    settings.customLightReaderTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customLightReaderTextColor, defaults.customLightReaderTextColor);
    settings.customLightReaderSubTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customLightReaderSubTextColor, defaults.customLightReaderSubTextColor);
    settings.customLightReaderBackgroundAssetId = source.customLightReaderBackgroundAssetId || '';
    settings.customLightReaderBackgroundImageFit = source.customLightReaderBackgroundImageFit || 'cover';
    settings.customLightReaderContentTone = source.customLightReaderContentTone === 'dark' ? 'dark' : 'light';
    settings.customDarkReaderBackgroundColor = AppThemeSettingsStore.normalizeColor(
      source.customDarkReaderBackgroundColor, defaults.customDarkReaderBackgroundColor);
    settings.customDarkReaderTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customDarkReaderTextColor, defaults.customDarkReaderTextColor);
    settings.customDarkReaderSubTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      source.customDarkReaderSubTextColor, defaults.customDarkReaderSubTextColor);
    settings.customDarkReaderBackgroundAssetId = source.customDarkReaderBackgroundAssetId || '';
    settings.customDarkReaderBackgroundImageFit = source.customDarkReaderBackgroundImageFit || 'cover';
    settings.customDarkReaderContentTone = source.customDarkReaderContentTone === 'light' ? 'light' : 'dark';
    settings.customLightStartupImagePath = source.customLightStartupImagePath || '';
    settings.customDarkStartupImagePath = source.customDarkStartupImagePath || '';
    settings.customLightStartupTitle = source.customLightStartupTitle === undefined ?
      '开源轻页' : source.customLightStartupTitle;
    settings.customDarkStartupTitle = source.customDarkStartupTitle === undefined ?
      '开源轻页' : source.customDarkStartupTitle;
    settings.customLightStartupSubtitle = source.customLightStartupSubtitle || '';
    settings.customDarkStartupSubtitle = source.customDarkStartupSubtitle || '';
    settings.customLightPalette = AppThemeSettingsStore.normalizePalette(source.customLightPalette);
    settings.customDarkPalette = AppThemeSettingsStore.normalizePalette(source.customDarkPalette);
    settings.customLightEmphasis = AppThemeSettingsStore.normalizeEmphasis(source.customLightEmphasis);
    settings.customDarkEmphasis = AppThemeSettingsStore.normalizeEmphasis(source.customDarkEmphasis);
    settings.customAppFontFamily = (source.customAppFontFamily || '').substring(0, 120);
    settings.customRadius = AppThemeSettingsStore.normalizeRadius(source.customRadius);
    settings.customLightStartupText = AppThemeSettingsStore.normalizeStartupText(source.customLightStartupText);
    settings.customDarkStartupText = AppThemeSettingsStore.normalizeStartupText(source.customDarkStartupText);
    settings.customPreviewImagePath = source.customPreviewImagePath || '';
    if (settings.themeId === ThemeIds.CUSTOM) {
      AppThemeSettingsStore.useCustomColors(settings);
    }
    return settings;
  }

  private static copyCustom(source: AppThemeSettings, target: AppThemeSettings): void {
    target.customBaseThemeId = BuiltinThemeRegistry.normalizeBuiltinId(source.customBaseThemeId);
    target.customLightSources = AppThemeSettingsStore.normalizeSources(
      source.customLightSources, target.customBaseThemeId);
    target.customDarkSources = AppThemeSettingsStore.normalizeSources(
      source.customDarkSources, target.customBaseThemeId);
    target.customDarkSources.layoutThemeId = target.customLightSources.layoutThemeId;
    target.customLightAccentColor = source.customLightAccentColor;
    target.customDarkAccentColor = source.customDarkAccentColor;
    target.customLightButtonColor = source.customLightButtonColor;
    target.customDarkButtonColor = source.customDarkButtonColor;
    target.customLightReaderBackgroundColor = source.customLightReaderBackgroundColor;
    target.customLightReaderTextColor = source.customLightReaderTextColor;
    target.customLightReaderSubTextColor = source.customLightReaderSubTextColor;
    target.customLightReaderBackgroundAssetId = source.customLightReaderBackgroundAssetId;
    target.customLightReaderBackgroundImageFit = source.customLightReaderBackgroundImageFit;
    target.customLightReaderContentTone = source.customLightReaderContentTone;
    target.customDarkReaderBackgroundColor = source.customDarkReaderBackgroundColor;
    target.customDarkReaderTextColor = source.customDarkReaderTextColor;
    target.customDarkReaderSubTextColor = source.customDarkReaderSubTextColor;
    target.customDarkReaderBackgroundAssetId = source.customDarkReaderBackgroundAssetId;
    target.customDarkReaderBackgroundImageFit = source.customDarkReaderBackgroundImageFit;
    target.customDarkReaderContentTone = source.customDarkReaderContentTone;
    target.customLightStartupImagePath = source.customLightStartupImagePath;
    target.customDarkStartupImagePath = source.customDarkStartupImagePath;
    target.customLightStartupTitle = source.customLightStartupTitle;
    target.customDarkStartupTitle = source.customDarkStartupTitle;
    target.customLightStartupSubtitle = source.customLightStartupSubtitle;
    target.customDarkStartupSubtitle = source.customDarkStartupSubtitle;
    target.customLightPalette = AppThemeSettingsStore.normalizePalette(source.customLightPalette);
    target.customDarkPalette = AppThemeSettingsStore.normalizePalette(source.customDarkPalette);
    target.customLightEmphasis = AppThemeSettingsStore.normalizeEmphasis(source.customLightEmphasis);
    target.customDarkEmphasis = AppThemeSettingsStore.normalizeEmphasis(source.customDarkEmphasis);
    target.customAppFontFamily = source.customAppFontFamily || '';
    target.customRadius = AppThemeSettingsStore.normalizeRadius(source.customRadius);
    target.customLightStartupText = AppThemeSettingsStore.normalizeStartupText(source.customLightStartupText);
    target.customDarkStartupText = AppThemeSettingsStore.normalizeStartupText(source.customDarkStartupText);
    target.customPreviewImagePath = source.customPreviewImagePath || '';
  }

  private static async loadMigratedReaderAppearance(
    context: Context,
    store: preferences.Preferences,
    settings: AppThemeSettings,
    defaults: AppThemeSettings
  ): Promise<void> {
    const readerSettings: ReaderSettings = await ReaderSettingsStore.load(context);
    const lightReader: ReaderThemeItem = ReaderThemeHelper.themeAt(
      false,
      readerSettings.lightThemeIndex,
      readerSettings.lightCustomThemeBackgroundColor,
      readerSettings.lightCustomThemeTextColor
    );
    const darkReader: ReaderThemeItem = ReaderThemeHelper.themeAt(
      true,
      readerSettings.darkThemeIndex,
      readerSettings.darkCustomThemeBackgroundColor,
      readerSettings.darkCustomThemeTextColor
    );
    settings.customLightReaderBackgroundColor = AppThemeSettingsStore.normalizeColor(
      await AppThemeSettingsStore.getString(store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR,
        AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR) ||
          lightReader.backgroundColor),
      defaults.customLightReaderBackgroundColor);
    settings.customLightReaderTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      await AppThemeSettingsStore.getString(store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_TEXT_COLOR,
        AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_TEXT_COLOR) || lightReader.textColor),
      defaults.customLightReaderTextColor);
    settings.customLightReaderSubTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      await AppThemeSettingsStore.getString(store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_SUB_TEXT_COLOR,
        AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_SUB_TEXT_COLOR) ||
          lightReader.subTextColor),
      defaults.customLightReaderSubTextColor);
    settings.customLightReaderBackgroundAssetId = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_ASSET_ID,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_ASSET_ID) ||
        lightReader.backgroundAssetId);
    settings.customLightReaderBackgroundImageFit = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_IMAGE_FIT,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_IMAGE_FIT) ||
        lightReader.backgroundImageFit || 'cover');
    settings.customLightReaderContentTone = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_CONTENT_TONE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_CONTENT_TONE) ||
        lightReader.contentTone || 'light');
    settings.customDarkReaderBackgroundColor = AppThemeSettingsStore.normalizeColor(
      await AppThemeSettingsStore.getString(store, AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_COLOR,
        AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_COLOR) ||
          darkReader.backgroundColor),
      defaults.customDarkReaderBackgroundColor);
    settings.customDarkReaderTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      await AppThemeSettingsStore.getString(store, AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_TEXT_COLOR,
        AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_TEXT_COLOR) || darkReader.textColor),
      defaults.customDarkReaderTextColor);
    settings.customDarkReaderSubTextColor = AppThemeSettingsStore.normalizeAlphaColor(
      await AppThemeSettingsStore.getString(store, AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_SUB_TEXT_COLOR,
        AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_SUB_TEXT_COLOR) || darkReader.subTextColor),
      defaults.customDarkReaderSubTextColor);
    settings.customDarkReaderBackgroundAssetId = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_ASSET_ID,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_ASSET_ID) ||
        darkReader.backgroundAssetId);
    settings.customDarkReaderBackgroundImageFit = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_IMAGE_FIT,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_IMAGE_FIT) ||
        darkReader.backgroundImageFit || 'cover');
    settings.customDarkReaderContentTone = await AppThemeSettingsStore.getString(
      store, AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_CONTENT_TONE,
      AppStorage.get<string>(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_CONTENT_TONE) ||
        darkReader.contentTone || 'dark');
  }

  private static async persistCustomSnapshot(
    store: preferences.Preferences,
    settings: AppThemeSettings
  ): Promise<void> {
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_BASE_THEME_ID, settings.customBaseThemeId);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_SOURCES,
      JSON.stringify(settings.customLightSources));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_SOURCES,
      JSON.stringify(settings.customDarkSources));
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_ACCENT_COLOR, settings.customLightAccentColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_ACCENT_COLOR, settings.customDarkAccentColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_BUTTON_COLOR, settings.customLightButtonColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_BUTTON_COLOR, settings.customDarkButtonColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_COLOR,
      settings.customLightReaderBackgroundColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_TEXT_COLOR, settings.customLightReaderTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_SUB_TEXT_COLOR,
      settings.customLightReaderSubTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_ASSET_ID,
      settings.customLightReaderBackgroundAssetId);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_BACKGROUND_IMAGE_FIT,
      settings.customLightReaderBackgroundImageFit);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_READER_CONTENT_TONE,
      settings.customLightReaderContentTone);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_COLOR,
      settings.customDarkReaderBackgroundColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_TEXT_COLOR, settings.customDarkReaderTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_SUB_TEXT_COLOR,
      settings.customDarkReaderSubTextColor);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_ASSET_ID,
      settings.customDarkReaderBackgroundAssetId);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_BACKGROUND_IMAGE_FIT,
      settings.customDarkReaderBackgroundImageFit);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_READER_CONTENT_TONE,
      settings.customDarkReaderContentTone);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_IMAGE_PATH,
      settings.customLightStartupImagePath);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_IMAGE_PATH,
      settings.customDarkStartupImagePath);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_TITLE,
      settings.customLightStartupTitle);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_TITLE,
      settings.customDarkStartupTitle);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_LIGHT_STARTUP_SUBTITLE,
      settings.customLightStartupSubtitle);
    await store.put(AppThemeSettingsStore.KEY_CUSTOM_DARK_STARTUP_SUBTITLE,
      settings.customDarkStartupSubtitle);
    await AppThemeSettingsStore.putOverrides(store, settings);
    await store.flush();
  }

  private static applyCustomAppearance(theme: ThemePack, settings: AppThemeSettings): void {
    theme.light.reader.backgroundColor = settings.customLightReaderBackgroundColor;
    theme.light.reader.textColor = settings.customLightReaderTextColor;
    theme.light.reader.subTextColor = settings.customLightReaderSubTextColor;
    theme.light.reader.backgroundAssetId = settings.customLightReaderBackgroundAssetId;
    theme.light.reader.backgroundImageFit = settings.customLightReaderBackgroundImageFit;
    theme.light.reader.contentTone = settings.customLightReaderContentTone;
    theme.dark.reader.backgroundColor = settings.customDarkReaderBackgroundColor;
    theme.dark.reader.textColor = settings.customDarkReaderTextColor;
    theme.dark.reader.subTextColor = settings.customDarkReaderSubTextColor;
    theme.dark.reader.backgroundAssetId = settings.customDarkReaderBackgroundAssetId;
    theme.dark.reader.backgroundImageFit = settings.customDarkReaderBackgroundImageFit;
    theme.dark.reader.contentTone = settings.customDarkReaderContentTone;
  }

  private static useCustomColors(settings: AppThemeSettings): void {
    settings.lightAccentColor = settings.customLightAccentColor;
    settings.darkAccentColor = settings.customDarkAccentColor;
    settings.lightButtonColor = settings.customLightButtonColor;
    settings.darkButtonColor = settings.customDarkButtonColor;
  }
}
