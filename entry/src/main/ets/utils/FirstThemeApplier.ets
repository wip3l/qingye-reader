import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { CloudSyncCoordinator } from '../account/CloudSyncCoordinator';
import { BuiltinThemeRegistry } from '../theme/BuiltinThemeRegistry';
import { AppThemeSettingsStore } from './AppThemeSettingsStore';
import { BookshelfDisplaySettingsStore } from './BookshelfDisplaySettingsStore';
import { FirstLaunchThemeStore } from './FirstLaunchThemeStore';
import { ReaderFontBootstrap } from './ReaderFontBootstrap';
import { ReaderSettingsStore } from './ReaderSettingsStore';
import { ReaderThemeHelper } from './ReaderThemeHelper';
import { RecentReadCardUpdater } from './RecentReadCardUpdater';
import { ThemeRecentStore } from './ThemeRecentStore';
import { ThemeTrialManager } from './ThemeTrialManager';

/**
 * 首次启动选择页应用选中的主题和书架布局，两步都选完才一起换上，中途退出什么都没改。
 * 换主题的步骤与主题页的 selectTheme 相同，只是不问选项：新用户还没调过排版，
 * 直接用这套主题的预设排版，和预览里看到的一致；书封、边框和桌面图标不动。
 * 选中的就是当前的默认主题时也要走一遍，阅读背景和排版才会换成这套主题的。
 */
export class FirstThemeApplier {
  /** themeId 传空串表示主题已经在主题库里换好了，只换书架布局。 */
  static async apply(context: common.UIAbilityContext, uiContext: UIContext, themeId: string,
    shelfLayout: string): Promise<void> {
    if (themeId && ThemeTrialManager.isActive()) ThemeTrialManager.stop(context);
    await CloudSyncCoordinator.keepPreferenceBaseline(context, async (): Promise<void> => {
      await FirstThemeApplier.applyShelfLayout(context, shelfLayout);
      if (themeId) await FirstThemeApplier.applyTheme(context, uiContext, themeId);
    });
  }

  /** 只换布局，书架设置里的其他选项不动。 */
  private static async applyShelfLayout(context: common.UIAbilityContext, shelfLayout: string): Promise<void> {
    const settings = await BookshelfDisplaySettingsStore.load(context);
    if (settings.layoutMode === shelfLayout) return;
    settings.layoutMode = shelfLayout;
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    await BookshelfDisplaySettingsStore.save(context, settings);
  }

  private static async applyTheme(context: common.UIAbilityContext, uiContext: UIContext, themeId: string): Promise<void> {
    const theme = BuiltinThemeRegistry.findById(themeId);
    const darkMode = AppStorage.get<boolean>('appDarkMode') || false;
    await ReaderSettingsStore.load(context);
    const previousProfileId = ReaderSettingsStore.activeProfileId();
    const settings = AppThemeSettingsStore.activateTheme(theme.id, await AppThemeSettingsStore.load(context));
    settings.themeBookCoverEnabled = false;
    settings.themeBookFrameEnabled = false;
    AppThemeSettingsStore.applyToStorage(settings);
    await AppThemeSettingsStore.save(context, settings);
    await FirstLaunchThemeStore.finish(context);
    await ThemeRecentStore.record(context, theme.id);
    const reader = await ReaderSettingsStore.switchThemeProfile(context, previousProfileId,
      ReaderSettingsStore.profileIdFor(theme.id, ''));
    const layout = theme.readerLayout;
    await ReaderSettingsStore.restoreThemePreset(context, layout.fontSize, layout.lineHeight, layout.paragraphSpacing,
      layout.marginLeft, layout.marginRight, layout.marginTop, layout.marginBottom, layout.letterSpacing);
    await ReaderSettingsStore.saveThemeSettings(context, ReaderThemeHelper.APP_THEME_INDEX,
      ReaderThemeHelper.APP_THEME_INDEX, reader.lightCustomThemeBackgroundColor, reader.lightCustomThemeTextColor,
      reader.darkCustomThemeBackgroundColor, reader.darkCustomThemeTextColor, darkMode, reader.customThemesRaw);
    await ReaderFontBootstrap.registerThemeFontFromSettings(context, uiContext);
    ReaderFontBootstrap.applyApplicationFont(context, 'first-launch');
    RecentReadCardUpdater.reload(context).catch((e: Error) => {
      console.warn('首次选主题后刷新最近阅读卡片失败:', e);
    });
  }
}
