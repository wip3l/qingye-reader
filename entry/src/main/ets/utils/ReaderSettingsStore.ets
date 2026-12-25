import { ReaderNightImage } from '../core/reader/ReaderNightImage';
import { ReaderQuickJumpModel } from '../core/reader/ReaderQuickJumpModel';
import { ReaderCommentBubbleSize } from '../core/reader/ReaderCommentBubbleSize';
import { ReaderFontWeight } from '../core/reader/ReaderFontWeight';
import { ReaderTitleStyleCodec } from '../model/reader/ReaderTitleStyle';
import { ReaderParagraphIndent } from '../core/reader/ReaderParagraphIndent';
import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { ReaderThemeHelper } from './ReaderThemeHelper';
import { CloudSyncChangeTracker } from '../account/CloudSyncChangeTracker';
import { HexColor } from './HexColor';
import { ReaderInfoBarConfig } from '../core/reader/ReaderInfoBarModel';
import { ReaderPageTurnAnimation } from '../core/reader/ReaderPageTurnAnimation';
import { ReaderMenuSlot } from '../core/reader/ReaderMenuSlot';

export class ReaderSettings {
  fontSize: number = 20;
  fontWeight: number = ReaderFontWeight.DEFAULT;
  letterSpacing: number = 0;
  textAlign: string = 'justify';
  lineHeight: number = 12;
  paragraphSpacing: number = 0;
  paragraphIndent: number = ReaderParagraphIndent.DEFAULT;
  marginLeft: number = 18;
  marginRight: number = 18;
  marginTop: number = 18;
  marginBottom: number = 18;
  commentBubbleSize: number = ReaderCommentBubbleSize.DEFAULT;
  themeIndex: number = 0;
  lightThemeIndex: number = 0;
  darkThemeIndex: number = 0;
  lightCustomThemeBackgroundColor: string = ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR;
  lightCustomThemeTextColor: string = ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR;
  darkCustomThemeBackgroundColor: string = ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR;
  darkCustomThemeTextColor: string = ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR;
  customThemesRaw: string = '';
  pageTurnMode: number = 2;
  pageTurnAnimationType: number = 1;
  // 横竖屏分开设置翻页动画：打开后阅读区宽大于高时改用 landscapePageTurnAnimationType，翻页方式仍然共用。
  pageTurnAnimationSplit: boolean = false;
  landscapePageTurnAnimationType: number = 1;
  landscapeDoublePage: boolean = false;
  screenOrientation: string = 'system';
  tapZoneActions: string = '3,3,2,3,1,2,2,2,2';
  longPressSelectText: boolean = true;
  eyeTurnEnabled: boolean = false;
  eyeTurnPortraitCalibration: string = '';
  eyeTurnLandscapeCalibration: string = '';
  // 眼动方向开关：上一页（向前）默认关闭，下一页（向后）默认开启。
  eyeTurnPreviousEnabled: boolean = false;
  eyeTurnNextEnabled: boolean = true;
  eyeTurnPreviousDwellMs: number = 850;
  eyeTurnNextDwellMs: number = 650;
  // 新版识别模型（人脸关键点）：独立开关与独立校准，关掉即回到旧版亮度识别，旧校准不受影响。
  eyeTurnModelEnabled: boolean = false;
  eyeTurnModelPortraitCalibration: string = '';
  eyeTurnModelLandscapeCalibration: string = '';
  screenTimeoutMinutes: number = -1;
  // 保留旧字段用于读取已有主题配置，以及兼容旧版本降级读取。
  keepScreenOn: boolean = true;
  extendToStatusBar: boolean = false;
  preloadEnabled: boolean = true;
  preloadChapterCount: number = 1;
  aiProcessingIndicatorEnabled: boolean = true;
  useTtsQuickAction: boolean = true;
  useAutoScrollQuickAction: boolean = true;
  useChapterQuickJump: boolean = true;
  useBrightnessQuickAction: boolean = true;
  /** 底栏第四个按钮的动作（ReaderMenuSlot 的 id），默认日夜切换。 */
  menuSlotAction: string = 'daynight';
  quickJumpMode: string = 'chapter';
  quickBookmarkEnabled: boolean = true;
  /** 滚动阅读时短按正文按“点击区域动作”翻一屏；关闭时短按只呼出菜单。 */
  scrollTapTurn: boolean = false;
  /** 书封扉页：第一章之前加一页书封、书名、作者和简介。 */
  frontPageEnabled: boolean = true;
  /** 章末卡片：一章最后一页正文下方的留白里画本章小结。 */
  chapterEndCardEnabled: boolean = true;
  /** 夜间模式下插图的处理：保持原色 / 调暗 / 反色 / 自动（见 ReaderNightImage）。 */
  nightImageMode: string = ReaderNightImage.ORIGINAL;
  /** 本地 EPUB 默认用文件排版打开；在阅读页单独切换过排版的书按它自己的选择（见 LocalBookService）。 */
  epubFileLayout: boolean = true;
  // 阅读页眉页脚配置。默认页眉关闭、页脚保持现有章节/页码信息。
  readerHeaderEnabled: boolean = false;
  readerHeaderContentMode: string = 'chapter';
  readerFooterEnabled: boolean = true;
  readerFooterLeftMode: string = 'chapter';
  readerFooterProgressMode: string = 'page';
  readerFooterShowProgressBar: boolean = false;
  // 页眉页脚的槽位与外观（ReaderInfoBarConfig 的 JSON）。为空表示尚未迁移，按上面三个旧内容选项推导。
  readerInfoBarConfig: string = '';
  fontFamily: string = '';
  fontFilePath: string = '';
  fontSourceName: string = '系统默认';
  fontMode: string = 'device';
  systemFontFamily: string = '';
  customFontsRaw: string = '';
  bodyFontMode: string = 'global';
  bodyFontFamily: string = '';
  titleFontMode: string = 'global';
  titleFontFamily: string = '';
  titleFontSize: number = 22;
  titleFontWeight: number = 600;
  titleStyleRaw: string = '';
  regexFontEnabled: boolean = false;
  regexFontPattern: string = '';
  regexFontMode: string = 'global';
  regexFontFamily: string = '';
  regexFontSize: number = 20;
  regexShadowColor: string = '';
  regexFontRulesRaw: string = '';
}

export class ReaderSettingsStore {
  static readonly PAGE_TURN_ANIMATION_NONE: number = 0;
  static readonly PAGE_TURN_ANIMATION_SLIDE: number = 1;
  static readonly PAGE_TURN_ANIMATION_FADE: number = 3;
  static readonly PAGE_TURN_ANIMATION_STACK: number = 4;
  static readonly PAGE_TURN_ANIMATION_VERTICAL: number = 5;
  static readonly PAGE_TURN_ANIMATION_3D: number = 7;
  static readonly PAGE_TURN_ANIMATION_PUSH: number = 8;
  static readonly PAGE_TURN_ANIMATION_REVEAL: number = 9;
  /** 整页升起飘走；左右、上下翻页都能用，方向跟着翻页方式。 */
  static readonly PAGE_TURN_ANIMATION_LIFT: number = 10;
  /** 从点按处荡开一圈水波，把这一页换成目标页；左右、上下翻页都能用。 */
  static readonly PAGE_TURN_ANIMATION_RIPPLE: number = 11;
  static readonly SCREEN_TIMEOUT_FOLLOW_SYSTEM: number = 0;
  static readonly SCREEN_TIMEOUT_ALWAYS_ON: number = -1;
  static readonly SCREEN_TIMEOUT_MAX_MINUTES: number = 60;
  static readonly SCREEN_ORIENTATION_SYSTEM: string = 'system';
  static readonly SCREEN_ORIENTATION_PORTRAIT: string = 'portrait';
  static readonly SCREEN_ORIENTATION_LANDSCAPE: string = 'landscape';
  static readonly KEY_FONT_WEIGHT: string = 'readerFontWeight';
  static readonly KEY_FONT_SIZE: string = 'readerFontSize';
  static readonly KEY_LETTER_SPACING: string = 'readerLetterSpacing';
  static readonly KEY_TEXT_ALIGN: string = 'readerTextAlign';
  static readonly KEY_LINE_HEIGHT: string = 'readerLineHeight';
  static readonly KEY_LINE_HEIGHT_MODE: string = 'readerLineHeightMode';
  static readonly KEY_PARAGRAPH_SPACING: string = 'readerParagraphSpacing';
  static readonly KEY_PARAGRAPH_INDENT: string = 'readerParagraphIndent';
  static readonly KEY_MARGIN_LEFT: string = 'readerMarginLeft';
  static readonly KEY_MARGIN_RIGHT: string = 'readerMarginRight';
  static readonly KEY_MARGIN_TOP: string = 'readerMarginTop';
  static readonly KEY_MARGIN_BOTTOM: string = 'readerMarginBottom';
  static readonly KEY_COMMENT_BUBBLE_SIZE: string = 'readerCommentBubbleSize';
  static readonly KEY_THEME_INDEX: string = 'readerThemeIndex';
  static readonly KEY_LIGHT_THEME_INDEX: string = 'readerLightThemeIndex';
  static readonly KEY_DARK_THEME_INDEX: string = 'readerDarkThemeIndex';
  static readonly KEY_LIGHT_CUSTOM_THEME_BACKGROUND_COLOR: string = 'readerLightCustomThemeBackgroundColor';
  static readonly KEY_LIGHT_CUSTOM_THEME_TEXT_COLOR: string = 'readerLightCustomThemeTextColor';
  static readonly KEY_DARK_CUSTOM_THEME_BACKGROUND_COLOR: string = 'readerDarkCustomThemeBackgroundColor';
  static readonly KEY_DARK_CUSTOM_THEME_TEXT_COLOR: string = 'readerDarkCustomThemeTextColor';
  static readonly KEY_CUSTOM_THEMES_RAW: string = 'readerCustomThemesRaw';
  static readonly KEY_PAGE_TURN_MODE: string = 'readerPageTurnMode';
  static readonly KEY_PAGE_TURN_ANIMATION: string = 'readerPageTurnAnimation';
  static readonly KEY_PAGE_TURN_ANIMATION_TYPE: string = 'readerPageTurnAnimationType';
  static readonly KEY_PAGE_TURN_ANIMATION_SPLIT: string = 'readerPageTurnAnimationSplit';
  static readonly KEY_LANDSCAPE_PAGE_TURN_ANIMATION_TYPE: string = 'readerLandscapePageTurnAnimationType';
  static readonly KEY_LANDSCAPE_DOUBLE_PAGE: string = 'readerLandscapeDoublePage';
  static readonly KEY_SCREEN_ORIENTATION: string = 'readerScreenOrientation';
  static readonly KEY_TAP_ZONE_ACTIONS: string = 'readerTapZoneActions';
  static readonly KEY_LONG_PRESS_SELECT_TEXT: string = 'readerLongPressSelectText';
  static readonly KEY_EYE_TURN_ENABLED: string = 'readerEyeTurnEnabled';
  static readonly KEY_EYE_TURN_PORTRAIT_CALIBRATION: string = 'readerEyeTurnPortraitCalibration';
  static readonly KEY_EYE_TURN_LANDSCAPE_CALIBRATION: string = 'readerEyeTurnLandscapeCalibration';
  static readonly KEY_EYE_TURN_PREVIOUS_ENABLED: string = 'readerEyeTurnPreviousEnabled';
  static readonly KEY_EYE_TURN_NEXT_ENABLED: string = 'readerEyeTurnNextEnabled';
  static readonly KEY_EYE_TURN_PREVIOUS_DWELL_MS: string = 'readerEyeTurnPreviousDwellMs';
  static readonly KEY_EYE_TURN_NEXT_DWELL_MS: string = 'readerEyeTurnNextDwellMs';
  static readonly KEY_EYE_TURN_MODEL_ENABLED: string = 'readerEyeTurnModelEnabled';
  static readonly KEY_EYE_TURN_MODEL_PORTRAIT_CALIBRATION: string = 'readerEyeTurnModelPortraitCalibration';
  static readonly KEY_EYE_TURN_MODEL_LANDSCAPE_CALIBRATION: string = 'readerEyeTurnModelLandscapeCalibration';
  static readonly KEY_SCREEN_TIMEOUT_MINUTES: string = 'readerScreenTimeoutMinutes';
  static readonly KEY_KEEP_SCREEN_ON: string = 'readerKeepScreenOn';
  static readonly KEY_EXTEND_TO_STATUS_BAR: string = 'readerExtendToStatusBar';
  static readonly KEY_PRELOAD_ENABLED: string = 'readerPreloadEnabled';
  static readonly KEY_AI_PROCESSING_INDICATOR_ENABLED: string = 'readerAiProcessingIndicatorEnabled';
  static readonly KEY_PRELOAD_CHAPTER_COUNT: string = 'readerPreloadChapterCount';
  static readonly KEY_USE_TTS_QUICK_ACTION: string = 'readerUseTtsQuickAction';
  static readonly KEY_USE_AUTO_SCROLL_QUICK_ACTION: string = 'readerUseAutoScrollQuickAction';
  static readonly KEY_USE_CHAPTER_QUICK_JUMP: string = 'readerUseChapterQuickJump';
  static readonly KEY_USE_BRIGHTNESS_QUICK_ACTION: string = 'readerUseBrightnessQuickAction';
  static readonly KEY_MENU_SLOT_ACTION: string = 'readerMenuSlotAction';
  static readonly KEY_QUICK_JUMP_MODE: string = 'readerQuickJumpMode';
  static readonly KEY_QUICK_BOOKMARK_ENABLED: string = 'readerQuickBookmarkEnabled';
  static readonly KEY_SCROLL_TAP_TURN: string = 'readerScrollTapTurn';
  static readonly KEY_FRONT_PAGE_ENABLED: string = 'readerFrontPageEnabled';
  static readonly KEY_CHAPTER_END_CARD_ENABLED: string = 'readerChapterEndCardEnabled';
  static readonly KEY_NIGHT_IMAGE_MODE: string = 'readerNightImageMode';
  static readonly KEY_EPUB_FILE_LAYOUT: string = 'readerEpubFileLayout';
  static readonly KEY_HEADER_ENABLED: string = 'readerHeaderEnabled';
  static readonly KEY_HEADER_CONTENT_MODE: string = 'readerHeaderContentMode';
  static readonly KEY_FOOTER_ENABLED: string = 'readerFooterEnabled';
  static readonly KEY_FOOTER_LEFT_MODE: string = 'readerFooterLeftMode';
  static readonly KEY_FOOTER_PROGRESS_MODE: string = 'readerFooterProgressMode';
  static readonly KEY_FOOTER_SHOW_PROGRESS_BAR: string = 'readerFooterShowProgressBar';
  static readonly KEY_INFO_BAR_CONFIG: string = 'readerInfoBarConfig';
  static readonly KEY_FONT_FAMILY: string = 'readerFontFamily';
  static readonly KEY_FONT_FILE_PATH: string = 'readerFontFilePath';
  static readonly KEY_FONT_SOURCE_NAME: string = 'readerFontSourceName';
  static readonly KEY_FONT_MODE: string = 'readerFontMode';
  /** 全局字体模式：device 跟随系统（默认），system 是历史名、表示跟随主题，custom 为自定义字体。 */
  static readonly FONT_MODE_DEVICE: string = 'device';
  static readonly FONT_MODE_THEME: string = 'system';
  static readonly FONT_MODE_CUSTOM: string = 'custom';
  static readonly FONT_SOURCE_NAME_THEME: string = '跟随主题';
  static readonly KEY_SYSTEM_FONT_FAMILY: string = 'readerSystemFontFamily';
  static readonly KEY_CUSTOM_FONTS_RAW: string = 'readerCustomFontsRaw';
  static readonly KEY_BODY_FONT_MODE: string = 'readerBodyFontMode';
  static readonly KEY_BODY_FONT_FAMILY: string = 'readerBodyFontFamily';
  static readonly KEY_TITLE_FONT_MODE: string = 'readerTitleFontMode';
  static readonly KEY_TITLE_FONT_FAMILY: string = 'readerTitleFontFamily';
  static readonly KEY_TITLE_FONT_SIZE: string = 'readerTitleFontSize';
  static readonly KEY_TITLE_FONT_WEIGHT: string = 'readerTitleFontWeight';
  static readonly KEY_TITLE_STYLE_RAW: string = 'readerTitleStyleRaw';
  static readonly KEY_REGEX_FONT_ENABLED: string = 'readerRegexFontEnabled';
  static readonly KEY_REGEX_FONT_PATTERN: string = 'readerRegexFontPattern';
  static readonly KEY_REGEX_FONT_MODE: string = 'readerRegexFontMode';
  static readonly KEY_REGEX_FONT_FAMILY: string = 'readerRegexFontFamily';
  static readonly KEY_REGEX_FONT_SIZE: string = 'readerRegexFontSize';
  static readonly KEY_REGEX_SHADOW_COLOR: string = 'readerRegexShadowColor';
  static readonly KEY_REGEX_FONT_RULES_RAW: string = 'readerRegexFontRulesRaw';
  /**
   * 打开时每套主题各记一份排版和翻页等阅读设置、换主题一起换；关闭时这些所有主题共用，换主题只换阅读背景。
   * 同时作为 AppStorage 键。
   */
  static readonly KEY_TYPOGRAPHY_FOLLOWS_THEME: string = 'readerTypographyFollowsTheme';
  private static readonly STORE_NAME: string = 'reader_settings';
  private static readonly THEME_PROFILE_PREFIX: string = 'readerThemeProfileV1_';
  private static readonly LEGACY_CUSTOM_PROFILE_ID: string = 'custom';
  // 上次在用的阅读档案：主题在应用外被换掉（同步后没读设置就退出）时，冷启动靠它把共用排版带过去。
  private static readonly KEY_LAST_PROFILE_ID: string = 'readerLastThemeProfileId';
  private static rememberedProfileId: string = '';
  // 旧版“已绑定排版”标记，现在只在删除档案时顺带清掉。
  private static readonly TYPOGRAPHY_BOUND_PREFIX: string = 'readerThemeTypographyBoundV1_';
  private static cachedSettings: ReaderSettings | null = null;
  private static cachedThemeId: string = '';
  private static readerFontStyleSaveQueue: Promise<void> = Promise.resolve();
  private static layoutElementSaveQueue: Promise<void> = Promise.resolve();
  private static readerChromeSaveQueue: Promise<void> = Promise.resolve();
  private static readerLayoutSaveQueue: Promise<void> = Promise.resolve();

  static async load(context: Context): Promise<ReaderSettings> {
    const activeThemeId = ReaderSettingsStore.activeThemeId();
    if (ReaderSettingsStore.cachedSettings && ReaderSettingsStore.cachedThemeId === activeThemeId) {
      return ReaderSettingsStore.clone(ReaderSettingsStore.cachedSettings);
    }
    // 冷启动时 AppThemeSettingsStore.load 迁移阅读外观会先读一次，那时主题 ID 还没恢复，只能按默认主题取档案。
    // 这份只给调用方临时用：不带排版、不进缓存、不记成上次在用的档案、不写盘。否则主题恢复后的那次读取
    // 会把默认主题的设置当成“上一套”，在排版不跟随主题时整套抄到正在用的主题上，每次冷启动都重置一遍。
    const provisional = !ReaderSettingsStore.themeRestored();
    // 走到这里时缓存若还在，就是上一套主题的设置。
    let previousSettings = provisional ? null : ReaderSettingsStore.cachedSettings;
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    const profile = await ReaderSettingsStore.loadThemeProfile(store, activeThemeId);
    if (profile && provisional) {
      profile.aiProcessingIndicatorEnabled = await ReaderSettingsStore.getBoolean(
        store, ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED, true);
      profile.quickJumpMode = ReaderQuickJumpModel.normalizeMode(await ReaderSettingsStore.getString(
        store, ReaderSettingsStore.KEY_QUICK_JUMP_MODE, 'chapter'));
      await ReaderSettingsStore.readGlobalFontSettings(store, profile);
      ReaderSettingsStore.normalizeGlobalFontMode(profile);
      return profile;
    }
    if (profile) {
      // 排版不跟随主题时，不经 switchThemeProfile 换来的主题（试用、会员到期回退、同步来的主题，
      // 或主题 ID 已换、档案还没切时被别处读到）也沿用刚才那套排版，不读档案里各主题的旧排版。
      // 冷启动没有缓存时，从上次在用的档案取。
      // 翻页、点按区域、眼动翻页等阅读设置所有主题共用，只有排版可以跟随主题。不经 switchThemeProfile 换来的
      // 主题也要沿用上一套的阅读设置；排版不跟随时连排版一起沿用。冷启动没有缓存时，从上次在用的档案取。
      const follows = await ReaderSettingsStore.readTypographyFollowsTheme(store);
      if (!previousSettings) {
        previousSettings = await ReaderSettingsStore.loadRememberedProfile(store, activeThemeId);
      }
      const carried = previousSettings !== null;
      if (carried && previousSettings) {
        if (!follows) ReaderSettingsStore.copyTypography(previousSettings, profile);
        ReaderSettingsStore.copyReadingBehavior(previousSettings, profile);
      }
      // AI 处理标识是阅读通用设置，不随主题档案切换。
      profile.aiProcessingIndicatorEnabled = await ReaderSettingsStore.getBoolean(
        store, ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED, true);
      profile.quickJumpMode = ReaderQuickJumpModel.normalizeMode(await ReaderSettingsStore.getString(
        store, ReaderSettingsStore.KEY_QUICK_JUMP_MODE, 'chapter'));
      await ReaderSettingsStore.readGlobalFontSettings(store, profile);
      ReaderSettingsStore.normalizeGlobalFontMode(profile);
      ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(profile);
      ReaderSettingsStore.cachedThemeId = activeThemeId;
      if (carried) {
        await ReaderSettingsStore.persistThemeProfile(store, activeThemeId, profile);
        await store.flush();
      }
      await ReaderSettingsStore.rememberActiveProfile(store, activeThemeId);
      return ReaderSettingsStore.clone(profile);
    }
    const settings = new ReaderSettings();
    settings.fontSize = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_FONT_SIZE,
      20,
      'fontSize'
    );
    settings.fontWeight = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_FONT_WEIGHT, ReaderFontWeight.DEFAULT, 'fontWeight');
    settings.letterSpacing = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_LETTER_SPACING, 0, 'letterSpacing');
    settings.textAlign = ReaderSettingsStore.normalizeTextAlign(
      await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_TEXT_ALIGN, 'justify'));
    settings.lineHeight = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_LINE_HEIGHT,
      32,
      'legacyLineHeight',
      settings.fontSize,
      await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_LINE_HEIGHT_MODE, '')
    );
    settings.paragraphSpacing = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_PARAGRAPH_SPACING,
      0,
      'paragraphSpacing'
    );
    settings.paragraphIndent = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_PARAGRAPH_INDENT, ReaderParagraphIndent.DEFAULT, 'paragraphIndent');
    settings.marginLeft = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_MARGIN_LEFT, 18, 'horizontalMargin');
    settings.marginRight = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_MARGIN_RIGHT, 18, 'horizontalMargin');
    settings.marginTop = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_MARGIN_TOP, 18, 'verticalMargin');
    settings.marginBottom = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_MARGIN_BOTTOM, 18, 'verticalMargin');
    settings.commentBubbleSize = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_COMMENT_BUBBLE_SIZE, ReaderCommentBubbleSize.DEFAULT, 'commentBubbleSize');
    const legacyThemeIndex = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_THEME_INDEX,
      0,
      'themeIndex'
    );
    settings.themeIndex = legacyThemeIndex;
    settings.lightThemeIndex = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_LIGHT_THEME_INDEX,
      legacyThemeIndex,
      'themeIndex'
    );
    settings.darkThemeIndex = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_DARK_THEME_INDEX,
      legacyThemeIndex,
      'themeIndex'
    );
    settings.lightCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      await ReaderSettingsStore.getString(
        store,
        ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_BACKGROUND_COLOR,
        ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR
      ),
      ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR
    );
    settings.lightCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      await ReaderSettingsStore.getString(
        store,
        ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_TEXT_COLOR,
        ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR
      ),
      ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR
    );
    settings.darkCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      await ReaderSettingsStore.getString(
        store,
        ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_BACKGROUND_COLOR,
        ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR
      ),
      ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR
    );
    settings.darkCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      await ReaderSettingsStore.getString(
        store,
        ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_TEXT_COLOR,
        ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR
      ),
      ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR
    );
    settings.customThemesRaw = await ReaderSettingsStore.getString(
      store,
      ReaderSettingsStore.KEY_CUSTOM_THEMES_RAW,
      ''
    );
    settings.pageTurnMode = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_PAGE_TURN_MODE,
      2,
      'pageTurnMode'
    );
    const legacyPageTurnAnimation = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION) ?? true
    );
    const storedPageTurnAnimationType = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_TYPE,
      legacyPageTurnAnimation ?
        ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE :
        ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE,
      'pageTurnAnimationType'
    );
    settings.pageTurnAnimationType = legacyPageTurnAnimation ?
      storedPageTurnAnimationType :
      ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE;
    settings.pageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationForMode(
      settings.pageTurnMode, settings.pageTurnAnimationType);
    settings.pageTurnAnimationSplit = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_SPLIT,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_SPLIT) ?? false
    );
    settings.landscapePageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationForMode(
      settings.pageTurnMode,
      await ReaderSettingsStore.getNumber(
        store,
        ReaderSettingsStore.KEY_LANDSCAPE_PAGE_TURN_ANIMATION_TYPE,
        settings.pageTurnAnimationType,
        'pageTurnAnimationType'
      )
    );
    settings.landscapeDoublePage = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_LANDSCAPE_DOUBLE_PAGE,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_LANDSCAPE_DOUBLE_PAGE) ?? false
    );
    settings.screenOrientation = ReaderSettingsStore.normalizeScreenOrientation(
      await ReaderSettingsStore.getString(
        store,
        ReaderSettingsStore.KEY_SCREEN_ORIENTATION,
        AppStorage.get<string>(ReaderSettingsStore.KEY_SCREEN_ORIENTATION) ||
          ReaderSettingsStore.SCREEN_ORIENTATION_SYSTEM
      )
    );
    settings.tapZoneActions = ReaderSettingsStore.normalizeTapZoneActions(
      await ReaderSettingsStore.getString(
        store,
        ReaderSettingsStore.KEY_TAP_ZONE_ACTIONS,
        AppStorage.get<string>(ReaderSettingsStore.KEY_TAP_ZONE_ACTIONS) || '3,3,2,3,1,2,2,2,2'
      )
    );
    settings.longPressSelectText = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_LONG_PRESS_SELECT_TEXT, true);
    settings.eyeTurnEnabled = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_EYE_TURN_ENABLED,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_EYE_TURN_ENABLED) ?? false
    );
    settings.eyeTurnPortraitCalibration = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_EYE_TURN_PORTRAIT_CALIBRATION,
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_PORTRAIT_CALIBRATION) || '');
    settings.eyeTurnLandscapeCalibration = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_EYE_TURN_LANDSCAPE_CALIBRATION,
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_LANDSCAPE_CALIBRATION) || '');
    settings.eyeTurnPreviousEnabled = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_ENABLED,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_ENABLED) ?? false
    );
    settings.eyeTurnNextEnabled = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_EYE_TURN_NEXT_ENABLED,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_EYE_TURN_NEXT_ENABLED) ?? true
    );
    settings.eyeTurnPreviousDwellMs = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_DWELL_MS, 850, 'eyeTurnDwell');
    settings.eyeTurnNextDwellMs = await ReaderSettingsStore.getNumber(
      store, ReaderSettingsStore.KEY_EYE_TURN_NEXT_DWELL_MS, 650, 'eyeTurnDwell');
    settings.eyeTurnModelEnabled = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_EYE_TURN_MODEL_ENABLED,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_EYE_TURN_MODEL_ENABLED) ?? false);
    settings.eyeTurnModelPortraitCalibration = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_EYE_TURN_MODEL_PORTRAIT_CALIBRATION,
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_MODEL_PORTRAIT_CALIBRATION) || '');
    settings.eyeTurnModelLandscapeCalibration = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_EYE_TURN_MODEL_LANDSCAPE_CALIBRATION,
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_MODEL_LANDSCAPE_CALIBRATION) || '');
    const legacyKeepScreenOn = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_KEEP_SCREEN_ON,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_KEEP_SCREEN_ON) ?? true
    );
    settings.screenTimeoutMinutes = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_SCREEN_TIMEOUT_MINUTES,
      legacyKeepScreenOn ?
        ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON :
        ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM,
      'screenTimeoutMinutes'
    );
    settings.keepScreenOn =
      settings.screenTimeoutMinutes !== ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM;
    settings.extendToStatusBar = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_EXTEND_TO_STATUS_BAR,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_EXTEND_TO_STATUS_BAR) ?? false
    );
    settings.preloadEnabled = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_PRELOAD_ENABLED,
      true
    );
    settings.aiProcessingIndicatorEnabled = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED, true);
    settings.preloadChapterCount = await ReaderSettingsStore.getNumber(
      store,
      ReaderSettingsStore.KEY_PRELOAD_CHAPTER_COUNT,
      1,
      'preloadChapterCount'
    );
    settings.useTtsQuickAction = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION) ?? true
    );
    settings.useAutoScrollQuickAction = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION) ?? true
    );
    settings.useChapterQuickJump = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP) ?? true
    );
    settings.quickJumpMode = ReaderQuickJumpModel.normalizeMode(await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_QUICK_JUMP_MODE, 'chapter'));
    settings.useBrightnessQuickAction = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION, true);
    settings.menuSlotAction = ReaderMenuSlot.normalize(await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_MENU_SLOT_ACTION, ReaderMenuSlot.DEFAULT));
    settings.quickBookmarkEnabled = await ReaderSettingsStore.getBoolean(
      store,
      ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED,
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED) ?? true
    );
    settings.scrollTapTurn = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_SCROLL_TAP_TURN, false);
    settings.frontPageEnabled = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_FRONT_PAGE_ENABLED, true);
    settings.chapterEndCardEnabled = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_CHAPTER_END_CARD_ENABLED, true);
    settings.nightImageMode = ReaderNightImage.normalize(await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_NIGHT_IMAGE_MODE, ReaderNightImage.ORIGINAL));
    settings.epubFileLayout = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT, true);
    settings.readerHeaderEnabled = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_HEADER_ENABLED, false);
    settings.readerHeaderContentMode = ReaderSettingsStore.normalizeHeaderContentMode(
      await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_HEADER_CONTENT_MODE, 'chapter'));
    settings.readerFooterEnabled = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_FOOTER_ENABLED, true);
    settings.readerFooterLeftMode = ReaderSettingsStore.normalizeFooterLeftMode(
      await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_FOOTER_LEFT_MODE, 'chapter'));
    settings.readerFooterProgressMode = ReaderSettingsStore.normalizeFooterProgressMode(
      await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_FOOTER_PROGRESS_MODE, 'page'));
    settings.readerFooterShowProgressBar = await ReaderSettingsStore.getBoolean(
      store, ReaderSettingsStore.KEY_FOOTER_SHOW_PROGRESS_BAR, false);
    settings.readerInfoBarConfig = ReaderSettingsStore.resolveInfoBarConfig(
      await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_INFO_BAR_CONFIG, ''), settings);
    settings.fontFamily = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_FONT_FAMILY, '');
    settings.fontFilePath = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_FONT_FILE_PATH, '');
    settings.fontSourceName = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_FONT_SOURCE_NAME, '系统默认');
    settings.fontMode = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_FONT_MODE, ReaderSettingsStore.FONT_MODE_DEVICE);
    settings.systemFontFamily = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_SYSTEM_FONT_FAMILY, '');
    settings.customFontsRaw = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW, '');
    settings.bodyFontMode = ReaderSettingsStore.normalizeFontMode(await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_BODY_FONT_MODE, 'global'));
    settings.bodyFontFamily = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_BODY_FONT_FAMILY, '');
    settings.titleFontMode = ReaderSettingsStore.normalizeFontMode(await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_TITLE_FONT_MODE, 'global'));
    settings.titleFontFamily = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_TITLE_FONT_FAMILY, '');
    settings.titleFontSize = await ReaderSettingsStore.getNumber(store, ReaderSettingsStore.KEY_TITLE_FONT_SIZE, 22, 'fontSize');
    settings.titleFontWeight = await ReaderSettingsStore.getNumber(store, ReaderSettingsStore.KEY_TITLE_FONT_WEIGHT, 600, 'fontWeight');
    settings.titleStyleRaw = ReaderTitleStyleCodec.normalize(await ReaderSettingsStore.getString(store,
      ReaderSettingsStore.KEY_TITLE_STYLE_RAW, ''));
    settings.regexFontEnabled = await ReaderSettingsStore.getBoolean(store, ReaderSettingsStore.KEY_REGEX_FONT_ENABLED, false);
    settings.regexFontPattern = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_REGEX_FONT_PATTERN, '');
    settings.regexFontMode = ReaderSettingsStore.normalizeFontMode(await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_REGEX_FONT_MODE, 'global'));
    settings.regexFontFamily = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_REGEX_FONT_FAMILY, '');
    settings.regexFontSize = await ReaderSettingsStore.getNumber(store, ReaderSettingsStore.KEY_REGEX_FONT_SIZE, 20, 'fontSize');
    settings.regexShadowColor = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_REGEX_SHADOW_COLOR, '');
    settings.regexFontRulesRaw = await ReaderSettingsStore.getString(store, ReaderSettingsStore.KEY_REGEX_FONT_RULES_RAW, '');
    ReaderSettingsStore.mergeStorageFontSettings(settings);
    ReaderSettingsStore.normalizeGlobalFontMode(settings);
    // 旧版顶层键要迁进正在用的主题档案，主题还没恢复时不知道是哪一套，等恢复后的那次读取再迁。
    if (provisional) return settings;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.cachedThemeId = activeThemeId;
    await ReaderSettingsStore.persistThemeProfile(store, activeThemeId, settings);
    await store.flush();
    await ReaderSettingsStore.rememberActiveProfile(store, activeThemeId);
    return settings;
  }

  static async reload(context: Context): Promise<ReaderSettings> {
    await ReaderSettingsStore.waitForReaderFontStyleSaves();
    await ReaderSettingsStore.waitForLayoutElementSaves();
    await ReaderSettingsStore.waitForReaderLayoutSaves();
    await ReaderSettingsStore.waitForReaderChromeSaves();
    // 主题已经换了就留着上一套的缓存，load 要靠它在排版不跟随主题时把排版带过去。
    if (ReaderSettingsStore.cachedThemeId === ReaderSettingsStore.activeThemeId()) {
      ReaderSettingsStore.cachedSettings = null;
      ReaderSettingsStore.cachedThemeId = '';
    }
    return await ReaderSettingsStore.load(context);
  }

  static async switchThemeProfile(context: Context, previousThemeId: string,
    nextThemeId: string): Promise<ReaderSettings> {
    await ReaderSettingsStore.waitForReaderFontStyleSaves();
    await ReaderSettingsStore.waitForLayoutElementSaves();
    await ReaderSettingsStore.waitForReaderLayoutSaves();
    await ReaderSettingsStore.waitForReaderChromeSaves();
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    const previousId = ReaderSettingsStore.normalizeThemeProfileId(previousThemeId);
    const nextId = ReaderSettingsStore.normalizeThemeProfileId(nextThemeId);
    const current = ReaderSettingsStore.cachedSettings && ReaderSettingsStore.cachedThemeId === previousId ?
      ReaderSettingsStore.clone(ReaderSettingsStore.cachedSettings) : ReaderSettingsStore.fromStorage();
    await ReaderSettingsStore.persistThemeProfile(store, previousId, current);

    let next = await ReaderSettingsStore.loadThemeProfile(store, nextId);
    if (!next) {
      // 第一次使用的主题从当前设置起步；要用主题预设时由调用方随后 restoreThemePreset。
      next = ReaderSettingsStore.clone(current);
      next.lightThemeIndex = ReaderThemeHelper.APP_THEME_INDEX;
      next.darkThemeIndex = ReaderThemeHelper.APP_THEME_INDEX;
      next.themeIndex = ReaderThemeHelper.APP_THEME_INDEX;
    } else {
      // 阅读设置所有主题共用，始终沿用当前这套；排版不跟随主题时排版也沿用，目标主题只换阅读背景。
      if (!await ReaderSettingsStore.readTypographyFollowsTheme(store)) {
        ReaderSettingsStore.copyTypography(current, next);
      }
      ReaderSettingsStore.copyReadingBehavior(current, next);
    }
    next.quickJumpMode = current.quickJumpMode;
    next.aiProcessingIndicatorEnabled = current.aiProcessingIndicatorEnabled;
    ReaderSettingsStore.copyGlobalFontSettings(current, next);
    await ReaderSettingsStore.persistThemeProfile(store, nextId, next);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(next);
    ReaderSettingsStore.cachedThemeId = nextId;
    ReaderSettingsStore.applyToStorage(next);
    await store.flush();
    await ReaderSettingsStore.rememberActiveProfile(store, nextId);
    return ReaderSettingsStore.clone(next);
  }

  static saveLayoutSettings(
    context: Context,
    fontSize: number,
    lineHeight: number,
    paragraphSpacing: number,
    marginLeft: number = 18,
    marginRight: number = 18,
    marginTop: number = 18,
    marginBottom: number = 18,
    letterSpacing: number = 0,
    textAlign: string = 'justify',
    fontWeight?: number,
    paragraphIndent?: number,
    commentBubbleSize?: number
  ): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    const previousTypography = ReaderSettingsStore.typographyKey(settings);
    settings.fontSize = ReaderSettingsStore.normalizeFontSize(fontSize);
    settings.fontWeight = ReaderFontWeight.normalize(fontWeight ?? settings.fontWeight);
    settings.letterSpacing = ReaderSettingsStore.normalizeLetterSpacing(letterSpacing);
    settings.textAlign = ReaderSettingsStore.normalizeTextAlign(textAlign);
    settings.lineHeight = ReaderSettingsStore.normalizeLineHeight(lineHeight);
    settings.paragraphSpacing = ReaderSettingsStore.normalizeParagraphSpacing(paragraphSpacing);
    settings.paragraphIndent = ReaderParagraphIndent.normalize(paragraphIndent ?? settings.paragraphIndent);
    settings.marginLeft = ReaderSettingsStore.normalizeHorizontalMargin(marginLeft);
    settings.marginRight = ReaderSettingsStore.normalizeHorizontalMargin(marginRight);
    settings.marginTop = ReaderSettingsStore.normalizeVerticalMargin(marginTop);
    settings.marginBottom = ReaderSettingsStore.normalizeVerticalMargin(marginBottom);
    settings.commentBubbleSize = ReaderCommentBubbleSize.normalize(commentBubbleSize ?? settings.commentBubbleSize);
    ReaderSettingsStore.markTypographyChange(previousTypography, settings);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.applyLayoutToStorage(settings);
    const snapshot = ReaderSettingsStore.clone(settings);
    const themeId = ReaderSettingsStore.activeThemeId();
    const previous = ReaderSettingsStore.readerLayoutSaveQueue.catch(() => {
    });
    const next = previous.then(async () => {
      await ReaderSettingsStore.persistLayoutSettings(context, snapshot, themeId);
    });
    ReaderSettingsStore.readerLayoutSaveQueue = next;
    return next;
  }

  /** 只改四侧边距，其余排版参数保持当前值（文件排版页用，与普通阅读页共用同一组边距）。 */
  static saveMargins(context: Context, left: number, right: number, top: number, bottom: number): Promise<void> {
    const current = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    return ReaderSettingsStore.saveLayoutSettings(context, current.fontSize, current.lineHeight,
      current.paragraphSpacing, left, right, top, bottom, current.letterSpacing, current.textAlign,
      current.fontWeight, current.paragraphIndent, current.commentBubbleSize);
  }

  private static async waitForReaderLayoutSaves(): Promise<void> {
    try {
      await ReaderSettingsStore.readerLayoutSaveQueue;
    } catch (e) {
      console.warn('等待阅读排版设置保存失败:', e);
    }
  }

  private static async persistLayoutSettings(context: Context, settings: ReaderSettings,
    themeId: string): Promise<void> {
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_FONT_SIZE, settings.fontSize);
    await store.put(ReaderSettingsStore.KEY_FONT_WEIGHT, settings.fontWeight);
    await store.put(ReaderSettingsStore.KEY_LETTER_SPACING, settings.letterSpacing);
    await store.put(ReaderSettingsStore.KEY_TEXT_ALIGN, settings.textAlign);
    await store.put(ReaderSettingsStore.KEY_LINE_HEIGHT, settings.lineHeight);
    await store.put(ReaderSettingsStore.KEY_LINE_HEIGHT_MODE, 'spacing');
    await store.put(ReaderSettingsStore.KEY_PARAGRAPH_SPACING, settings.paragraphSpacing);
    await store.put(ReaderSettingsStore.KEY_PARAGRAPH_INDENT, settings.paragraphIndent);
    await store.put(ReaderSettingsStore.KEY_MARGIN_LEFT, settings.marginLeft);
    await store.put(ReaderSettingsStore.KEY_MARGIN_RIGHT, settings.marginRight);
    await store.put(ReaderSettingsStore.KEY_MARGIN_TOP, settings.marginTop);
    await store.put(ReaderSettingsStore.KEY_MARGIN_BOTTOM, settings.marginBottom);
    await store.put(ReaderSettingsStore.KEY_COMMENT_BUBBLE_SIZE, settings.commentBubbleSize);
    await ReaderSettingsStore.persistThemeProfile(store, themeId, settings);
    await store.flush();
  }

  static async saveThemeSettings(
    context: Context,
    lightThemeIndex: number,
    darkThemeIndex: number,
    lightCustomThemeBackgroundColor: string,
    lightCustomThemeTextColor: string,
    darkCustomThemeBackgroundColor: string,
    darkCustomThemeTextColor: string,
    currentDarkMode: boolean,
    customThemesRaw: string = ''
  ): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.lightThemeIndex = ReaderSettingsStore.normalizeThemeIndex(lightThemeIndex);
    settings.darkThemeIndex = ReaderSettingsStore.normalizeThemeIndex(darkThemeIndex);
    settings.lightCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      lightCustomThemeBackgroundColor,
      ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR
    );
    settings.lightCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      lightCustomThemeTextColor,
      ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR
    );
    settings.darkCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      darkCustomThemeBackgroundColor,
      ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR
    );
    settings.darkCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      darkCustomThemeTextColor,
      ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR
    );
    settings.customThemesRaw = customThemesRaw || settings.customThemesRaw || '';
    settings.themeIndex = currentDarkMode ? settings.darkThemeIndex : settings.lightThemeIndex;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.applyThemeToStorage(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_THEME_INDEX, settings.themeIndex);
    await store.put(ReaderSettingsStore.KEY_LIGHT_THEME_INDEX, settings.lightThemeIndex);
    await store.put(ReaderSettingsStore.KEY_DARK_THEME_INDEX, settings.darkThemeIndex);
    await store.put(
      ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_BACKGROUND_COLOR,
      settings.lightCustomThemeBackgroundColor
    );
    await store.put(ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_TEXT_COLOR, settings.lightCustomThemeTextColor);
    await store.put(
      ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_BACKGROUND_COLOR,
      settings.darkCustomThemeBackgroundColor
    );
    await store.put(ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_TEXT_COLOR, settings.darkCustomThemeTextColor);
    await store.put(ReaderSettingsStore.KEY_CUSTOM_THEMES_RAW, settings.customThemesRaw);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    CloudSyncChangeTracker.markPreferenceChanged();
    await store.flush();
  }

  static async savePageTurnMode(context: Context, mode: number): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.pageTurnMode = ReaderSettingsStore.normalizePageTurnMode(mode);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_PAGE_TURN_MODE, settings.pageTurnMode);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  /** 音量键、智控键翻页已改为按阅读类型的全局设置，见 ReaderInputScopes。 */
  static async saveReadingInteractionSettings(
    context: Context,
    screenTimeoutMinutes: number,
    extendToStatusBar: boolean,
    longPressSelectText: boolean = AppStorage.get<boolean>(ReaderSettingsStore.KEY_LONG_PRESS_SELECT_TEXT) ?? true
  ): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.longPressSelectText = longPressSelectText;
    settings.screenTimeoutMinutes = ReaderSettingsStore.normalizeScreenTimeoutMinutes(screenTimeoutMinutes);
    settings.keepScreenOn =
      settings.screenTimeoutMinutes !== ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM;
    const previousTypography = ReaderSettingsStore.typographyKey(settings);
    settings.extendToStatusBar = extendToStatusBar;
    ReaderSettingsStore.markTypographyChange(previousTypography, settings);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.applyInteractionToStorage(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_LONG_PRESS_SELECT_TEXT, settings.longPressSelectText);
    await store.put(ReaderSettingsStore.KEY_SCREEN_TIMEOUT_MINUTES, settings.screenTimeoutMinutes);
    await store.put(ReaderSettingsStore.KEY_KEEP_SCREEN_ON, settings.keepScreenOn);
    await store.put(ReaderSettingsStore.KEY_EXTEND_TO_STATUS_BAR, settings.extendToStatusBar);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveEyeTurnSettings(
    context: Context,
    enabled: boolean,
    portraitCalibration: string,
    landscapeCalibration: string,
    previousEnabled: boolean,
    nextEnabled: boolean,
    previousDwellMs: number,
    nextDwellMs: number
  ): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.eyeTurnEnabled = enabled;
    settings.eyeTurnPortraitCalibration = portraitCalibration || '';
    settings.eyeTurnLandscapeCalibration = landscapeCalibration || '';
    settings.eyeTurnPreviousEnabled = previousEnabled === true;
    settings.eyeTurnNextEnabled = nextEnabled !== false;
    settings.eyeTurnPreviousDwellMs = ReaderSettingsStore.normalizeEyeTurnDwell(previousDwellMs);
    settings.eyeTurnNextDwellMs = ReaderSettingsStore.normalizeEyeTurnDwell(nextDwellMs);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.applyEyeTurnToStorage(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_ENABLED, settings.eyeTurnEnabled);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_PORTRAIT_CALIBRATION,
      settings.eyeTurnPortraitCalibration);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_LANDSCAPE_CALIBRATION,
      settings.eyeTurnLandscapeCalibration);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_ENABLED,
      settings.eyeTurnPreviousEnabled);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_NEXT_ENABLED,
      settings.eyeTurnNextEnabled);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_DWELL_MS,
      settings.eyeTurnPreviousDwellMs);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_NEXT_DWELL_MS,
      settings.eyeTurnNextDwellMs);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveEyeTurnModelSettings(context: Context, enabled: boolean, portraitCalibration: string,
    landscapeCalibration: string): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.eyeTurnModelEnabled = enabled === true;
    settings.eyeTurnModelPortraitCalibration = portraitCalibration || '';
    settings.eyeTurnModelLandscapeCalibration = landscapeCalibration || '';
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.applyEyeTurnToStorage(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_MODEL_ENABLED, settings.eyeTurnModelEnabled);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_MODEL_PORTRAIT_CALIBRATION,
      settings.eyeTurnModelPortraitCalibration);
    await store.put(ReaderSettingsStore.KEY_EYE_TURN_MODEL_LANDSCAPE_CALIBRATION,
      settings.eyeTurnModelLandscapeCalibration);
    // Reader settings load from the active theme profile when one exists, so it must carry the change too; without
    // this the switch and calibration came back off after reopening the reader.
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveTapZoneActions(context: Context, actions: string): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.tapZoneActions = ReaderSettingsStore.normalizeTapZoneActions(actions);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TAP_ZONE_ACTIONS, settings.tapZoneActions);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_TAP_ZONE_ACTIONS, settings.tapZoneActions);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async savePreloadEnabled(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.preloadEnabled = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_PRELOAD_ENABLED, settings.preloadEnabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async savePreloadChapterCount(context: Context, count: number): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.preloadChapterCount = ReaderSettingsStore.normalizePreloadChapterCount(count);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_PRELOAD_CHAPTER_COUNT, settings.preloadChapterCount);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveScrollTapTurn(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.scrollTapTurn = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_SCROLL_TAP_TURN, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_SCROLL_TAP_TURN, enabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveChapterEndCardEnabled(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.chapterEndCardEnabled = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_CHAPTER_END_CARD_ENABLED, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_CHAPTER_END_CARD_ENABLED, enabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveFrontPageEnabled(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.frontPageEnabled = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FRONT_PAGE_ENABLED, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_FRONT_PAGE_ENABLED, enabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveQuickBookmarkEnabled(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.quickBookmarkEnabled = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED, enabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveMenuSlotAction(context: Context, action: string): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.menuSlotAction = ReaderMenuSlot.normalize(action);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_MENU_SLOT_ACTION, settings.menuSlotAction);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_MENU_SLOT_ACTION, settings.menuSlotAction);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveNightImageMode(context: Context, mode: string): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.nightImageMode = ReaderNightImage.normalize(mode);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_NIGHT_IMAGE_MODE, settings.nightImageMode);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_NIGHT_IMAGE_MODE, settings.nightImageMode);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveEpubFileLayout(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.epubFileLayout = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT, enabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveAiProcessingIndicatorEnabled(context: Context,
    enabled: boolean = AppStorage.get<boolean>(ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED) ?? true): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.aiProcessingIndicatorEnabled = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED, enabled);
    await store.flush();
  }

  static async saveFontSettings(
    context: Context,
    fontFamily: string,
    fontFilePath: string,
    fontSourceName: string,
    fontMode: string,
    systemFontFamily: string,
    customFontsRaw: string
  ): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.fontFamily = fontFamily || '';
    settings.fontFilePath = fontFilePath || '';
    settings.fontSourceName = fontSourceName || '系统默认';
    settings.fontMode = fontMode || ReaderSettingsStore.FONT_MODE_DEVICE;
    settings.systemFontFamily = systemFontFamily || '';
    settings.customFontsRaw = customFontsRaw || '';
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_FONT_FAMILY, settings.fontFamily);
    await store.put(ReaderSettingsStore.KEY_FONT_FILE_PATH, settings.fontFilePath);
    await store.put(ReaderSettingsStore.KEY_FONT_SOURCE_NAME, settings.fontSourceName);
    await store.put(ReaderSettingsStore.KEY_FONT_MODE, settings.fontMode);
    await store.put(ReaderSettingsStore.KEY_SYSTEM_FONT_FAMILY, settings.systemFontFamily);
    await store.put(ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW, settings.customFontsRaw);
    // Global font selection is device-local and must not schedule a cloud-sync
    // pass. Other reader-setting save paths continue to mark preference changes.
    await ReaderSettingsStore.persistThemeProfile(store, ReaderSettingsStore.activeThemeId(), settings);
    ReaderSettingsStore.cachedThemeId = ReaderSettingsStore.activeThemeId();
    await store.flush();
  }

  static async saveReaderFontStyleSettings(context: Context, settings: ReaderSettings): Promise<void> {
    const current = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    const previousRules = ReaderSettingsStore.fontRulesKey(current);
    const previousTypography = ReaderSettingsStore.typographyKey(current);
    current.fontSize = ReaderSettingsStore.normalizeFontSize(settings.fontSize || current.fontSize);
    current.fontWeight = ReaderFontWeight.normalize(settings.fontWeight);
    current.bodyFontMode = ReaderSettingsStore.normalizeFontMode(settings.bodyFontMode);
    current.bodyFontFamily = settings.bodyFontFamily || '';
    current.titleFontMode = ReaderSettingsStore.normalizeFontMode(settings.titleFontMode);
    current.titleFontFamily = settings.titleFontFamily || '';
    current.titleFontSize = ReaderSettingsStore.normalizeFontSize(settings.titleFontSize);
    current.titleFontWeight = ReaderFontWeight.normalize(settings.titleFontWeight ?? 600);
    current.titleStyleRaw = ReaderTitleStyleCodec.normalize(settings.titleStyleRaw);
    ReaderSettingsStore.markTypographyChange(previousTypography, current);
    ReaderSettingsStore.updateFontRules(current, settings);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(current);
    ReaderSettingsStore.applyLayoutToStorage(current);
    ReaderSettingsStore.applyReaderFontStyleToStorage(current);
    const snapshot = ReaderSettingsStore.clone(current);
    await ReaderSettingsStore.enqueueReaderFontStyleSave(context, snapshot);
    if (previousRules !== ReaderSettingsStore.fontRulesKey(snapshot)) {
      CloudSyncChangeTracker.markPreferenceChanged();
    }
  }

  /** 云端只允许更新字体规则，不触碰正文、标题字号或设备字体选择。 */
  static async saveReaderFontRuleSettings(context: Context, settings: ReaderSettings): Promise<void> {
    const current = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    const previousRules = ReaderSettingsStore.fontRulesKey(current);
    ReaderSettingsStore.updateFontRules(current, settings);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(current);
    ReaderSettingsStore.applyRegexFontToStorage(current);
    const snapshot = ReaderSettingsStore.clone(current);
    await ReaderSettingsStore.enqueueReaderFontStyleSave(context, snapshot, true);
    if (previousRules !== ReaderSettingsStore.fontRulesKey(snapshot)) {
      CloudSyncChangeTracker.markPreferenceChanged();
    }
  }

  private static updateFontRules(current: ReaderSettings, settings: ReaderSettings): void {
    current.regexFontEnabled = settings.regexFontEnabled;
    current.regexFontPattern = settings.regexFontPattern || '';
    current.regexFontMode = ReaderSettingsStore.normalizeFontMode(settings.regexFontMode);
    current.regexFontFamily = settings.regexFontFamily || '';
    current.regexFontSize = ReaderSettingsStore.normalizeFontSize(settings.regexFontSize);
    current.regexShadowColor = settings.regexShadowColor || '';
    current.regexFontRulesRaw = settings.regexFontRulesRaw || '';
  }

  /** 存到云端的那些排版参数（见 DeviceLayoutService.valuesOf），不含强调规则。 */
  private static typographyKey(settings: ReaderSettings): string {
    return JSON.stringify([settings.fontSize, settings.fontWeight, settings.letterSpacing, settings.textAlign,
      settings.lineHeight, settings.paragraphSpacing, settings.paragraphIndent, settings.marginLeft,
      settings.marginRight, settings.marginTop, settings.marginBottom, settings.commentBubbleSize,
      settings.extendToStatusBar, settings.readerHeaderEnabled, settings.readerFooterEnabled,
      settings.readerInfoBarConfig, settings.bodyFontMode, settings.bodyFontFamily, settings.titleFontMode,
      settings.titleFontFamily, settings.titleFontSize, settings.titleFontWeight, settings.titleStyleRaw]);
  }

  /** 排版真的变了才记待同步：打开阅读页、保存别的设置时也会走这些保存路径。 */
  private static markTypographyChange(previousKey: string, settings: ReaderSettings): void {
    if (previousKey !== ReaderSettingsStore.typographyKey(settings)) CloudSyncChangeTracker.markReaderLayoutChanged();
  }

  private static fontRulesKey(settings: ReaderSettings): string {
    return JSON.stringify([settings.regexFontEnabled, settings.regexFontPattern, settings.regexFontMode,
      settings.regexFontFamily, settings.regexFontSize, settings.regexShadowColor, settings.regexFontRulesRaw]);
  }

  private static enqueueReaderFontStyleSave(context: Context, settings: ReaderSettings,
    rulesOnly: boolean = false): Promise<void> {
    const themeId = ReaderSettingsStore.activeThemeId();
    const previous = ReaderSettingsStore.readerFontStyleSaveQueue.catch(() => {
    });
    const next = previous.then(async () => {
      await ReaderSettingsStore.persistReaderFontStyleSettings(context, settings, themeId, rulesOnly);
    });
    ReaderSettingsStore.readerFontStyleSaveQueue = next;
    return next;
  }

  static async waitForReaderFontStyleSaves(): Promise<void> {
    try {
      await ReaderSettingsStore.readerFontStyleSaveQueue;
    } catch (e) {
      console.warn('等待阅读字体设置保存失败:', e);
    }
  }

  private static async persistReaderFontStyleSettings(context: Context, current: ReaderSettings,
    themeId: string, rulesOnly: boolean): Promise<void> {
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    if (!rulesOnly) {
      await store.put(ReaderSettingsStore.KEY_FONT_SIZE, current.fontSize);
      await store.put(ReaderSettingsStore.KEY_FONT_WEIGHT, current.fontWeight);
      await store.put(ReaderSettingsStore.KEY_BODY_FONT_MODE, current.bodyFontMode);
      await store.put(ReaderSettingsStore.KEY_BODY_FONT_FAMILY, current.bodyFontFamily);
      await store.put(ReaderSettingsStore.KEY_TITLE_FONT_MODE, current.titleFontMode);
      await store.put(ReaderSettingsStore.KEY_TITLE_FONT_FAMILY, current.titleFontFamily);
      await store.put(ReaderSettingsStore.KEY_TITLE_FONT_SIZE, current.titleFontSize);
      await store.put(ReaderSettingsStore.KEY_TITLE_FONT_WEIGHT, current.titleFontWeight);
      await store.put(ReaderSettingsStore.KEY_TITLE_STYLE_RAW, current.titleStyleRaw);
    }
    await store.put(ReaderSettingsStore.KEY_REGEX_FONT_ENABLED, current.regexFontEnabled);
    await store.put(ReaderSettingsStore.KEY_REGEX_FONT_PATTERN, current.regexFontPattern);
    await store.put(ReaderSettingsStore.KEY_REGEX_FONT_MODE, current.regexFontMode);
    await store.put(ReaderSettingsStore.KEY_REGEX_FONT_FAMILY, current.regexFontFamily);
    await store.put(ReaderSettingsStore.KEY_REGEX_FONT_SIZE, current.regexFontSize);
    await store.put(ReaderSettingsStore.KEY_REGEX_SHADOW_COLOR, current.regexShadowColor);
    await store.put(ReaderSettingsStore.KEY_REGEX_FONT_RULES_RAW, current.regexFontRulesRaw);
    await ReaderSettingsStore.persistThemeProfile(store, themeId, current);
    await store.flush();
  }

  static saveLayoutElementSettings(context: Context, useTtsQuickAction: boolean,
    useChapterQuickJump: boolean,
    useAutoScrollQuickAction: boolean = AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION) ?? true,
    quickJumpMode: string = AppStorage.get<string>(ReaderSettingsStore.KEY_QUICK_JUMP_MODE) || 'chapter',
    useBrightnessQuickAction: boolean = AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION) ?? true): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.useTtsQuickAction = useTtsQuickAction;
    settings.useAutoScrollQuickAction = useAutoScrollQuickAction;
    settings.useChapterQuickJump = useChapterQuickJump;
    settings.useBrightnessQuickAction = useBrightnessQuickAction;
    settings.quickJumpMode = ReaderQuickJumpModel.normalizeMode(quickJumpMode);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION, useTtsQuickAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION, useAutoScrollQuickAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP, useChapterQuickJump);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION, useBrightnessQuickAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_QUICK_JUMP_MODE, settings.quickJumpMode);
    const snapshot = ReaderSettingsStore.clone(settings);
    const themeId = ReaderSettingsStore.activeThemeId();
    const previous = ReaderSettingsStore.layoutElementSaveQueue.catch(() => {
    });
    const next = previous.then(async () => {
      const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
      await store.put(ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION, snapshot.useTtsQuickAction);
      await store.put(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION, snapshot.useAutoScrollQuickAction);
      await store.put(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP, snapshot.useChapterQuickJump);
      await store.put(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION, snapshot.useBrightnessQuickAction);
      await store.put(ReaderSettingsStore.KEY_QUICK_JUMP_MODE, snapshot.quickJumpMode);
      await ReaderSettingsStore.persistThemeProfile(store, themeId, snapshot);
      await store.flush();
    });
    ReaderSettingsStore.layoutElementSaveQueue = next;
    return next;
  }

  private static async waitForLayoutElementSaves(): Promise<void> {
    try {
      await ReaderSettingsStore.layoutElementSaveQueue;
    } catch (e) {
      console.warn('等待阅读布局元素设置保存失败:', e);
    }
  }

  /**
   * 保存页眉页脚设置。旧版的三个内容选项和进度条开关不再修改，原样保留在设置里，
   * 供尚未升级的设备通过云同步继续读取。
   */
  static saveReaderChromeSettings(context: Context, headerEnabled: boolean, footerEnabled: boolean,
    infoBarConfig: string): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    const previousTypography = ReaderSettingsStore.typographyKey(settings);
    settings.readerHeaderEnabled = headerEnabled === true;
    settings.readerFooterEnabled = footerEnabled !== false;
    settings.readerInfoBarConfig = ReaderSettingsStore.resolveInfoBarConfig(infoBarConfig, settings);
    ReaderSettingsStore.markTypographyChange(previousTypography, settings);
    const snapshot = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.cachedSettings = snapshot;
    ReaderSettingsStore.applyReaderChromeToStorage(snapshot);
    const themeId = ReaderSettingsStore.activeThemeId();
    const previous = ReaderSettingsStore.readerChromeSaveQueue.catch(() => {
    });
    const next = previous.then(async () => {
      const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
      await store.put(ReaderSettingsStore.KEY_HEADER_ENABLED, snapshot.readerHeaderEnabled);
      await store.put(ReaderSettingsStore.KEY_FOOTER_ENABLED, snapshot.readerFooterEnabled);
      await store.put(ReaderSettingsStore.KEY_INFO_BAR_CONFIG, snapshot.readerInfoBarConfig);
      await ReaderSettingsStore.persistThemeProfile(store, themeId, snapshot);
      await store.flush();
    });
    ReaderSettingsStore.readerChromeSaveQueue = next;
    return next;
  }

  private static async waitForReaderChromeSaves(): Promise<void> {
    try {
      await ReaderSettingsStore.readerChromeSaveQueue;
    } catch (e) {
      console.warn('等待阅读页眉页脚设置保存失败:', e);
    }
  }

  static async savePageTurnAnimationType(context: Context, type: number): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.pageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationType(type);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_TYPE, settings.pageTurnAnimationType);
    AppStorage.setOrCreate(
      ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION,
      settings.pageTurnAnimationType !== ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE
    );
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_TYPE, settings.pageTurnAnimationType);
    await store.put(
      ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION,
      settings.pageTurnAnimationType !== ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE
    );
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  /** 横竖屏分开设置翻页动画：开关与横屏那份动画一起存。 */
  static async savePageTurnAnimationSplit(context: Context, split: boolean, landscapeType: number): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.pageTurnAnimationSplit = split;
    settings.landscapePageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationType(landscapeType);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_SPLIT, settings.pageTurnAnimationSplit);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LANDSCAPE_PAGE_TURN_ANIMATION_TYPE,
      settings.landscapePageTurnAnimationType);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_SPLIT, settings.pageTurnAnimationSplit);
    await store.put(ReaderSettingsStore.KEY_LANDSCAPE_PAGE_TURN_ANIMATION_TYPE, settings.landscapePageTurnAnimationType);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveLandscapeDoublePage(context: Context, enabled: boolean): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.landscapeDoublePage = enabled;
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LANDSCAPE_DOUBLE_PAGE, enabled);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_LANDSCAPE_DOUBLE_PAGE, enabled);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveScreenOrientation(context: Context, orientation: string): Promise<void> {
    const settings = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
    settings.screenOrientation = ReaderSettingsStore.normalizeScreenOrientation(orientation);
    ReaderSettingsStore.cachedSettings = ReaderSettingsStore.clone(settings);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_SCREEN_ORIENTATION, settings.screenOrientation);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.KEY_SCREEN_ORIENTATION, settings.screenOrientation);
    await ReaderSettingsStore.persistActiveThemeProfile(store, settings);
    await store.flush();
  }

  static async saveAll(context: Context, settings: ReaderSettings,
    currentDarkMode: boolean = false): Promise<void> {
    await ReaderSettingsStore.saveLayoutSettings(
      context,
      settings.fontSize,
      settings.lineHeight,
      settings.paragraphSpacing,
      settings.marginLeft,
      settings.marginRight,
      settings.marginTop,
      settings.marginBottom,
      settings.letterSpacing,
      settings.textAlign,
      settings.fontWeight,
      settings.paragraphIndent,
      settings.commentBubbleSize
    );
    await ReaderSettingsStore.saveThemeSettings(
      context,
      settings.lightThemeIndex,
      settings.darkThemeIndex,
      settings.lightCustomThemeBackgroundColor,
      settings.lightCustomThemeTextColor,
      settings.darkCustomThemeBackgroundColor,
      settings.darkCustomThemeTextColor,
      currentDarkMode,
      settings.customThemesRaw
    );
    await ReaderSettingsStore.savePageTurnMode(context, settings.pageTurnMode);
    await ReaderSettingsStore.savePageTurnAnimationType(context, settings.pageTurnAnimationType);
    await ReaderSettingsStore.savePageTurnAnimationSplit(context, settings.pageTurnAnimationSplit,
      settings.landscapePageTurnAnimationType);
    await ReaderSettingsStore.saveLandscapeDoublePage(context, settings.landscapeDoublePage);
    await ReaderSettingsStore.saveScreenOrientation(context, settings.screenOrientation);
    await ReaderSettingsStore.saveReadingInteractionSettings(
      context,
      settings.screenTimeoutMinutes,
      settings.extendToStatusBar,
      settings.longPressSelectText
    );
    await ReaderSettingsStore.saveEyeTurnSettings(
      context,
      settings.eyeTurnEnabled,
      settings.eyeTurnPortraitCalibration,
      settings.eyeTurnLandscapeCalibration,
      settings.eyeTurnPreviousEnabled,
      settings.eyeTurnNextEnabled,
      settings.eyeTurnPreviousDwellMs,
      settings.eyeTurnNextDwellMs
    );
    await ReaderSettingsStore.saveEyeTurnModelSettings(context, settings.eyeTurnModelEnabled,
      settings.eyeTurnModelPortraitCalibration, settings.eyeTurnModelLandscapeCalibration);
    await ReaderSettingsStore.saveTapZoneActions(context, settings.tapZoneActions);
    await ReaderSettingsStore.savePreloadEnabled(context, settings.preloadEnabled);
    await ReaderSettingsStore.savePreloadChapterCount(context, settings.preloadChapterCount);
    await ReaderSettingsStore.saveAiProcessingIndicatorEnabled(context, settings.aiProcessingIndicatorEnabled);
    await ReaderSettingsStore.saveQuickBookmarkEnabled(context, settings.quickBookmarkEnabled);
    await ReaderSettingsStore.saveMenuSlotAction(context, settings.menuSlotAction);
    await ReaderSettingsStore.saveScrollTapTurn(context, settings.scrollTapTurn);
    await ReaderSettingsStore.saveFrontPageEnabled(context, settings.frontPageEnabled);
    await ReaderSettingsStore.saveChapterEndCardEnabled(context, settings.chapterEndCardEnabled);
    await ReaderSettingsStore.saveNightImageMode(context, settings.nightImageMode);
    await ReaderSettingsStore.saveEpubFileLayout(context, settings.epubFileLayout);
    await ReaderSettingsStore.saveFontSettings(
      context,
      settings.fontFamily,
      settings.fontFilePath,
      settings.fontSourceName,
      settings.fontMode,
      settings.systemFontFamily,
      settings.customFontsRaw
    );
    await ReaderSettingsStore.saveReaderFontStyleSettings(context, settings);
    await ReaderSettingsStore.saveLayoutElementSettings(
      context,
      settings.useTtsQuickAction,
      settings.useChapterQuickJump,
      settings.useAutoScrollQuickAction,
      settings.quickJumpMode,
      settings.useBrightnessQuickAction
    );
    await ReaderSettingsStore.saveReaderChromeSettings(
      context,
      settings.readerHeaderEnabled,
      settings.readerFooterEnabled,
      settings.readerInfoBarConfig
    );
    ReaderSettingsStore.applyToStorage(settings);
  }

  static applyToStorage(settings: ReaderSettings): void {
    const normalized = ReaderSettingsStore.clone(settings);
    ReaderSettingsStore.cachedSettings = normalized;
    ReaderSettingsStore.cachedThemeId = ReaderSettingsStore.activeThemeId();
    ReaderSettingsStore.applyLayoutToStorage(normalized);
    ReaderSettingsStore.applyThemeToStorage(normalized);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PAGE_TURN_MODE, normalized.pageTurnMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_TYPE, normalized.pageTurnAnimationType);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_SPLIT, normalized.pageTurnAnimationSplit);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LANDSCAPE_PAGE_TURN_ANIMATION_TYPE,
      normalized.landscapePageTurnAnimationType);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LANDSCAPE_DOUBLE_PAGE, normalized.landscapeDoublePage);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_SCREEN_ORIENTATION, normalized.screenOrientation);
    AppStorage.setOrCreate(
      ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION,
      normalized.pageTurnAnimationType !== ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE
    );
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TAP_ZONE_ACTIONS, normalized.tapZoneActions);
    ReaderSettingsStore.applyInteractionToStorage(normalized);
    ReaderSettingsStore.applyEyeTurnToStorage(normalized);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PRELOAD_ENABLED, normalized.preloadEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED,
      normalized.aiProcessingIndicatorEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PRELOAD_CHAPTER_COUNT, normalized.preloadChapterCount);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION, normalized.useTtsQuickAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION, normalized.useAutoScrollQuickAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP, normalized.useChapterQuickJump);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION, normalized.useBrightnessQuickAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_MENU_SLOT_ACTION, normalized.menuSlotAction);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_QUICK_JUMP_MODE, normalized.quickJumpMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED, normalized.quickBookmarkEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_SCROLL_TAP_TURN, normalized.scrollTapTurn);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FRONT_PAGE_ENABLED, normalized.frontPageEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_CHAPTER_END_CARD_ENABLED, normalized.chapterEndCardEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_NIGHT_IMAGE_MODE, normalized.nightImageMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT, normalized.epubFileLayout);
    ReaderSettingsStore.applyReaderChromeToStorage(normalized);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FONT_FAMILY, normalized.fontFamily);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FONT_FILE_PATH, normalized.fontFilePath);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FONT_SOURCE_NAME, normalized.fontSourceName);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FONT_MODE, normalized.fontMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_SYSTEM_FONT_FAMILY, normalized.systemFontFamily);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW, normalized.customFontsRaw);
    ReaderSettingsStore.applyReaderFontStyleToStorage(normalized);
  }

  private static applyReaderFontStyleToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_BODY_FONT_MODE, settings.bodyFontMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_BODY_FONT_FAMILY, settings.bodyFontFamily);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TITLE_FONT_MODE, settings.titleFontMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TITLE_FONT_FAMILY, settings.titleFontFamily);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TITLE_FONT_SIZE, settings.titleFontSize);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TITLE_FONT_WEIGHT, settings.titleFontWeight);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TITLE_STYLE_RAW, settings.titleStyleRaw);
    ReaderSettingsStore.applyRegexFontToStorage(settings);
  }

  private static applyRegexFontToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_FONT_ENABLED, settings.regexFontEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_FONT_PATTERN, settings.regexFontPattern);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_FONT_MODE, settings.regexFontMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_FONT_FAMILY, settings.regexFontFamily);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_FONT_SIZE, settings.regexFontSize);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_SHADOW_COLOR, settings.regexShadowColor);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_REGEX_FONT_RULES_RAW, settings.regexFontRulesRaw);
  }

  private static applyInteractionToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LONG_PRESS_SELECT_TEXT, settings.longPressSelectText);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_SCREEN_TIMEOUT_MINUTES, settings.screenTimeoutMinutes);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_KEEP_SCREEN_ON, settings.keepScreenOn);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EXTEND_TO_STATUS_BAR, settings.extendToStatusBar);
  }

  private static applyReaderChromeToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_HEADER_ENABLED, settings.readerHeaderEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_HEADER_CONTENT_MODE, settings.readerHeaderContentMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FOOTER_ENABLED, settings.readerFooterEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FOOTER_LEFT_MODE, settings.readerFooterLeftMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FOOTER_PROGRESS_MODE, settings.readerFooterProgressMode);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FOOTER_SHOW_PROGRESS_BAR, settings.readerFooterShowProgressBar);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_INFO_BAR_CONFIG, settings.readerInfoBarConfig);
  }

  private static applyEyeTurnToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_ENABLED, settings.eyeTurnEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_PORTRAIT_CALIBRATION,
      settings.eyeTurnPortraitCalibration);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_LANDSCAPE_CALIBRATION,
      settings.eyeTurnLandscapeCalibration);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_ENABLED,
      settings.eyeTurnPreviousEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_NEXT_ENABLED,
      settings.eyeTurnNextEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_DWELL_MS,
      settings.eyeTurnPreviousDwellMs);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_NEXT_DWELL_MS,
      settings.eyeTurnNextDwellMs);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_MODEL_ENABLED, settings.eyeTurnModelEnabled);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_MODEL_PORTRAIT_CALIBRATION,
      settings.eyeTurnModelPortraitCalibration);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_EYE_TURN_MODEL_LANDSCAPE_CALIBRATION,
      settings.eyeTurnModelLandscapeCalibration);
  }

  private static applyLayoutToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FONT_SIZE, settings.fontSize);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_FONT_WEIGHT, settings.fontWeight);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LETTER_SPACING, settings.letterSpacing);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TEXT_ALIGN, settings.textAlign);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LINE_HEIGHT, settings.lineHeight);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LINE_HEIGHT_MODE, 'spacing');
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PARAGRAPH_SPACING, settings.paragraphSpacing);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_PARAGRAPH_INDENT, settings.paragraphIndent);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_MARGIN_LEFT, settings.marginLeft);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_MARGIN_RIGHT, settings.marginRight);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_MARGIN_TOP, settings.marginTop);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_MARGIN_BOTTOM, settings.marginBottom);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_COMMENT_BUBBLE_SIZE, settings.commentBubbleSize);
  }

  private static applyThemeToStorage(settings: ReaderSettings): void {
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_THEME_INDEX, settings.themeIndex);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_LIGHT_THEME_INDEX, settings.lightThemeIndex);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_DARK_THEME_INDEX, settings.darkThemeIndex);
    AppStorage.setOrCreate(
      ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_BACKGROUND_COLOR,
      settings.lightCustomThemeBackgroundColor
    );
    AppStorage.setOrCreate(
      ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_TEXT_COLOR,
      settings.lightCustomThemeTextColor
    );
    AppStorage.setOrCreate(
      ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_BACKGROUND_COLOR,
      settings.darkCustomThemeBackgroundColor
    );
    AppStorage.setOrCreate(
      ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_TEXT_COLOR,
      settings.darkCustomThemeTextColor
    );
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_CUSTOM_THEMES_RAW, settings.customThemesRaw);
  }

  /** 主题 ID 只在 AppThemeSettingsStore.applyToStorage 后才进 AppStorage，之前 activeThemeId 只是默认主题的猜测。 */
  private static themeRestored(): boolean {
    return !!AppStorage.get<string>('appThemeId');
  }

  private static activeThemeId(): string {
    return ReaderSettingsStore.profileIdFor(AppStorage.get<string>('appThemeId') || 'classic-blue',
      AppStorage.get<string>('activeCustomThemeSchemeId') || '');
  }

  /** 当前生效的阅读设置档案 ID：内置主题按主题 ID，自定义主题按方案各一份。 */
  static activeProfileId(): string {
    return ReaderSettingsStore.activeThemeId();
  }

  /** 自定义主题的每套方案各自保存完整排版（含页眉页脚、缩进、强调规则），互不影响。 */
  static profileIdFor(themeId: string, customSchemeId: string): string {
    const normalized = ReaderSettingsStore.normalizeThemeProfileId(themeId);
    const schemeId = (customSchemeId || '').trim();
    if (normalized !== ReaderSettingsStore.LEGACY_CUSTOM_PROFILE_ID || !schemeId) return normalized;
    return ReaderSettingsStore.normalizeThemeProfileId(
      `${ReaderSettingsStore.LEGACY_CUSTOM_PROFILE_ID}__${schemeId}`);
  }

  /** 读取某个档案；不在使用中的档案读存储，都没有时以当前设置为准。用于导出不在使用中的方案。 */
  static async loadProfile(context: Context, profileId: string): Promise<ReaderSettings> {
    const id = ReaderSettingsStore.normalizeThemeProfileId(profileId);
    if (id === ReaderSettingsStore.activeThemeId()) {
      return await ReaderSettingsStore.load(context);
    }
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    const profile = await ReaderSettingsStore.loadThemeProfile(store, id);
    if (profile) {
      profile.aiProcessingIndicatorEnabled = await ReaderSettingsStore.getBoolean(
        store, ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED, true);
      await ReaderSettingsStore.readGlobalFontSettings(store, profile);
      ReaderSettingsStore.normalizeGlobalFontMode(profile);
      return profile;
    }
    return await ReaderSettingsStore.load(context);
  }

  /** 已经有自己排版的档案；没用过的返回 null，正在使用的就是当前设置。 */
  static async loadSavedProfile(context: Context, profileId: string): Promise<ReaderSettings | null> {
    const id = ReaderSettingsStore.normalizeThemeProfileId(profileId);
    if (id === ReaderSettingsStore.activeThemeId()) return await ReaderSettingsStore.load(context);
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    return await ReaderSettingsStore.loadThemeProfile(store, id);
  }

  /** 为尚未使用过的档案写入完整设置，例如导入的主题方案。 */
  static async writeProfile(context: Context, profileId: string, settings: ReaderSettings): Promise<void> {
    const id = ReaderSettingsStore.normalizeThemeProfileId(profileId);
    if (id === ReaderSettingsStore.activeThemeId()) {
      throw new Error('不能覆盖正在使用的阅读设置档案');
    }
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.put(ReaderSettingsStore.themeProfileKey(id), JSON.stringify(ReaderSettingsStore.clone(settings)));
    await store.flush();
    CloudSyncChangeTracker.markPreferenceChanged();
  }

  static async deleteProfile(context: Context, profileId: string): Promise<void> {
    const id = ReaderSettingsStore.normalizeThemeProfileId(profileId);
    if (id === ReaderSettingsStore.activeThemeId() || id === ReaderSettingsStore.LEGACY_CUSTOM_PROFILE_ID) return;
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    await store.delete(ReaderSettingsStore.themeProfileKey(id));
    await store.delete(ReaderSettingsStore.typographyBoundKey(id));
    await store.flush();
  }

  /**
   * 主题排版页能编辑的全部字段：正文排版、段首缩进与对齐、页眉页脚、正文扩展至状态栏，
   * 以及阅读字体页的正文、标题字体和正则强调规则。全局字体是全应用共用的选择，不在其中。
   */
  /**
   * 排版以外、仍记在主题档案里的阅读设置：翻页方式与动画、横屏双页、屏幕方向、点按区域、长按选字、眼动翻页、
   * 息屏与常亮、预加载、菜单快捷按钮、快速书签、夜间插图，以及旧版页眉页脚内容字段。
   * 排版不跟随主题时这些也所有主题共用；阅读背景（主题序号与自定义配色）始终跟着主题走。
   */
  /**
   * 阅读设置：所有主题共用，换主题（以及不经 switchThemeProfile 换来的主题）时始终从当前这套带过去。
   * 档案仍整份保存 ReaderSettings，这些字段在各档案里的旧值不再生效。页眉页脚显示什么由 readerInfoBarConfig
   * 决定，它属于排版；下面的旧页眉页脚模式只在没有该配置时兜底。
   */
  private static copyReadingBehavior(source: ReaderSettings, target: ReaderSettings): void {
    target.pageTurnMode = source.pageTurnMode;
    target.pageTurnAnimationType = source.pageTurnAnimationType;
    target.pageTurnAnimationSplit = source.pageTurnAnimationSplit;
    target.landscapePageTurnAnimationType = source.landscapePageTurnAnimationType;
    target.landscapeDoublePage = source.landscapeDoublePage;
    target.screenOrientation = source.screenOrientation;
    target.tapZoneActions = source.tapZoneActions;
    target.longPressSelectText = source.longPressSelectText;
    target.eyeTurnEnabled = source.eyeTurnEnabled;
    target.eyeTurnPortraitCalibration = source.eyeTurnPortraitCalibration;
    target.eyeTurnLandscapeCalibration = source.eyeTurnLandscapeCalibration;
    target.eyeTurnPreviousEnabled = source.eyeTurnPreviousEnabled;
    target.eyeTurnNextEnabled = source.eyeTurnNextEnabled;
    target.eyeTurnPreviousDwellMs = source.eyeTurnPreviousDwellMs;
    target.eyeTurnNextDwellMs = source.eyeTurnNextDwellMs;
    target.eyeTurnModelEnabled = source.eyeTurnModelEnabled;
    target.eyeTurnModelPortraitCalibration = source.eyeTurnModelPortraitCalibration;
    target.eyeTurnModelLandscapeCalibration = source.eyeTurnModelLandscapeCalibration;
    target.screenTimeoutMinutes = source.screenTimeoutMinutes;
    target.keepScreenOn = source.keepScreenOn;
    target.preloadEnabled = source.preloadEnabled;
    target.preloadChapterCount = source.preloadChapterCount;
    target.useTtsQuickAction = source.useTtsQuickAction;
    target.useAutoScrollQuickAction = source.useAutoScrollQuickAction;
    target.useChapterQuickJump = source.useChapterQuickJump;
    target.useBrightnessQuickAction = source.useBrightnessQuickAction;
    target.menuSlotAction = source.menuSlotAction;
    target.quickBookmarkEnabled = source.quickBookmarkEnabled;
    target.scrollTapTurn = source.scrollTapTurn;
    target.frontPageEnabled = source.frontPageEnabled;
    target.chapterEndCardEnabled = source.chapterEndCardEnabled;
    target.nightImageMode = source.nightImageMode;
    target.epubFileLayout = source.epubFileLayout;
    target.readerHeaderContentMode = source.readerHeaderContentMode;
    target.readerFooterLeftMode = source.readerFooterLeftMode;
    target.readerFooterProgressMode = source.readerFooterProgressMode;
    target.readerFooterShowProgressBar = source.readerFooterShowProgressBar;
  }

  static copyTypography(source: ReaderSettings, target: ReaderSettings): void {
    target.fontSize = source.fontSize;
    target.fontWeight = source.fontWeight;
    target.letterSpacing = source.letterSpacing;
    target.textAlign = source.textAlign;
    target.lineHeight = source.lineHeight;
    target.paragraphSpacing = source.paragraphSpacing;
    target.paragraphIndent = source.paragraphIndent;
    target.marginLeft = source.marginLeft;
    target.marginRight = source.marginRight;
    target.marginTop = source.marginTop;
    target.marginBottom = source.marginBottom;
    target.commentBubbleSize = source.commentBubbleSize;
    target.extendToStatusBar = source.extendToStatusBar;
    target.readerHeaderEnabled = source.readerHeaderEnabled;
    target.readerFooterEnabled = source.readerFooterEnabled;
    target.readerInfoBarConfig = ReaderSettingsStore.resolveInfoBarConfig(source.readerInfoBarConfig, source);
    target.bodyFontMode = source.bodyFontMode;
    target.bodyFontFamily = source.bodyFontFamily;
    target.titleFontMode = source.titleFontMode;
    target.titleFontFamily = source.titleFontFamily;
    target.titleFontSize = source.titleFontSize;
    target.titleFontWeight = source.titleFontWeight;
    target.titleStyleRaw = source.titleStyleRaw || '';
    ReaderSettingsStore.updateFontRules(target, source);
  }

  /**
   * 这套主题是否已经有自己的排版：用过（阅读页会随时保存档案）、在主题排版页保存过或随主题包导入过。
   * 没有的主题第一次应用时才需要选“主题预设”还是“沿用当前排版”。
   */
  static async hasThemeTypography(context: Context, profileId: string): Promise<boolean> {
    const id = ReaderSettingsStore.normalizeThemeProfileId(profileId);
    if (id === ReaderSettingsStore.activeThemeId()) return true;
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    return await ReaderSettingsStore.loadThemeProfile(store, id) !== null;
  }

  static async typographyFollowsTheme(context: Context): Promise<boolean> {
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    const follows = await ReaderSettingsStore.readTypographyFollowsTheme(store);
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TYPOGRAPHY_FOLLOWS_THEME, follows);
    return follows;
  }

  /**
   * 关闭后换主题时不再取用各主题档案里的排版，而是把当前排版带过去（用过的主题档案随之记下共用排版）；
   * 没用过的主题保留原有排版，重新打开后照常取用。
   * 开关本身随阅读设置云同步，重装或换设备登录后仍按用户的选择；各主题的排版随本机那份排版存到云端。
   * 同步下来的值写入时 markChanged 传 false，不再触发一轮上传。
   */
  static async setTypographyFollowsTheme(context: Context, follows: boolean,
    markChanged: boolean = true): Promise<void> {
    const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
    const changed = await ReaderSettingsStore.readTypographyFollowsTheme(store) !== follows;
    await store.put(ReaderSettingsStore.KEY_TYPOGRAPHY_FOLLOWS_THEME, follows);
    await store.flush();
    AppStorage.setOrCreate(ReaderSettingsStore.KEY_TYPOGRAPHY_FOLLOWS_THEME, follows);
    if (changed && markChanged) CloudSyncChangeTracker.markPreferenceChanged();
  }

  private static async readTypographyFollowsTheme(store: preferences.Preferences): Promise<boolean> {
    return await store.get(ReaderSettingsStore.KEY_TYPOGRAPHY_FOLLOWS_THEME, true) !== false;
  }

  /**
   * 把当前主题的排版整套恢复成主题预设：字号、间距、边距取主题给的值，其余排版项（缩进、对齐、字重、
   * 页眉页脚、正文与标题字体、扩展至状态栏、气泡大小）回到默认。强调规则是用户自己的内容，保留不动。
   */
  static async restoreThemePreset(context: Context, fontSize: number, lineHeight: number, paragraphSpacing: number,
    marginLeft: number, marginRight: number, marginTop: number, marginBottom: number,
    letterSpacing: number): Promise<void> {
    const current = await ReaderSettingsStore.load(context);
    const preset = new ReaderSettings();
    preset.fontSize = fontSize;
    preset.lineHeight = lineHeight;
    preset.paragraphSpacing = paragraphSpacing;
    preset.marginLeft = marginLeft;
    preset.marginRight = marginRight;
    preset.marginTop = marginTop;
    preset.marginBottom = marginBottom;
    preset.letterSpacing = letterSpacing;
    ReaderSettingsStore.updateFontRules(preset, current);
    await ReaderSettingsStore.saveTypographyToProfile(context, ReaderSettingsStore.activeThemeId(), preset);
  }

  /** 把另一套主题的排版（含页眉页脚、阅读字体与强调规则）复制给当前主题，立即生效。 */
  static async copyTypographyFromProfile(context: Context, sourceProfileId: string): Promise<void> {
    const source = await ReaderSettingsStore.loadProfile(context, sourceProfileId);
    await ReaderSettingsStore.saveTypographyToProfile(context, ReaderSettingsStore.activeThemeId(), source);
  }

  /**
   * 把排版写进对应主题的档案。正在使用的档案走各项原有的保存路径，阅读页与设置页立即同步；
   * 其他档案直接改存储，切换到这套主题时随档案一起生效。
   */
  static async saveTypographyToProfile(context: Context, profileId: string, source: ReaderSettings): Promise<void> {
    const id = ReaderSettingsStore.normalizeThemeProfileId(profileId);
    if (id === ReaderSettingsStore.activeThemeId()) {
      await ReaderSettingsStore.saveLayoutSettings(context, source.fontSize, source.lineHeight, source.paragraphSpacing,
        source.marginLeft, source.marginRight, source.marginTop, source.marginBottom, source.letterSpacing,
        source.textAlign, source.fontWeight, source.paragraphIndent, source.commentBubbleSize);
      await ReaderSettingsStore.saveReaderFontStyleSettings(context, source);
      await ReaderSettingsStore.saveReaderChromeSettings(context, source.readerHeaderEnabled,
        source.readerFooterEnabled, source.readerInfoBarConfig);
      const current = ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage();
      await ReaderSettingsStore.saveReadingInteractionSettings(context, current.screenTimeoutMinutes,
        source.extendToStatusBar);
    } else {
      await ReaderSettingsStore.waitForReaderFontStyleSaves();
      await ReaderSettingsStore.waitForReaderLayoutSaves();
      await ReaderSettingsStore.waitForReaderChromeSaves();
      const store = await preferences.getPreferences(context, ReaderSettingsStore.STORE_NAME);
      let profile = await ReaderSettingsStore.loadThemeProfile(store, id);
      if (!profile) {
        // 与第一次切换到该主题时一样：从当前设置复制一份，阅读背景跟随主题。
        profile = ReaderSettingsStore.clone(ReaderSettingsStore.cachedSettings || ReaderSettingsStore.fromStorage());
        profile.themeIndex = ReaderThemeHelper.APP_THEME_INDEX;
        profile.lightThemeIndex = ReaderThemeHelper.APP_THEME_INDEX;
        profile.darkThemeIndex = ReaderThemeHelper.APP_THEME_INDEX;
      }
      ReaderSettingsStore.copyTypography(source, profile);
      await store.put(ReaderSettingsStore.themeProfileKey(id), JSON.stringify(ReaderSettingsStore.clone(profile)));
      await store.flush();
      CloudSyncChangeTracker.markReaderLayoutChanged();
    }
    // 正在用的档案由各自的保存路径标记：排版变化只记待同步，不立刻触发同步。
  }

  private static typographyBoundKey(profileId: string): string {
    return `${ReaderSettingsStore.TYPOGRAPHY_BOUND_PREFIX}${ReaderSettingsStore.normalizeThemeProfileId(profileId)}`;
  }

  private static normalizeThemeProfileId(themeId: string): string {
    const value = (themeId || '').trim().toLowerCase().replace(/[^a-z0-9_-]/g, '');
    return value || 'classic-blue';
  }

  private static themeProfileKey(themeId: string): string {
    return `${ReaderSettingsStore.THEME_PROFILE_PREFIX}${ReaderSettingsStore.normalizeThemeProfileId(themeId)}`;
  }

  private static async rememberActiveProfile(store: preferences.Preferences, profileId: string): Promise<void> {
    if (ReaderSettingsStore.rememberedProfileId === profileId) return;
    await store.put(ReaderSettingsStore.KEY_LAST_PROFILE_ID, profileId);
    await store.flush();
    ReaderSettingsStore.rememberedProfileId = profileId;
  }

  /** 上次在用、且不是当前主题的档案；没有记录或就是当前主题时返回 null。 */
  private static async loadRememberedProfile(store: preferences.Preferences,
    activeProfileId: string): Promise<ReaderSettings | null> {
    const lastId = await store.get(ReaderSettingsStore.KEY_LAST_PROFILE_ID, '');
    if (typeof lastId !== 'string' || !lastId || lastId === activeProfileId) return null;
    return await ReaderSettingsStore.loadThemeProfile(store, lastId);
  }

  private static async loadThemeProfile(store: preferences.Preferences,
    themeId: string): Promise<ReaderSettings | null> {
    const raw = await store.get(ReaderSettingsStore.themeProfileKey(themeId), '');
    if (typeof raw !== 'string' || !raw.trim()) {
      // 方案独立排版之前，所有自定义方案共用 custom 档案；方案第一次使用时从它复制一份。
      const normalized = ReaderSettingsStore.normalizeThemeProfileId(themeId);
      if (normalized.startsWith(`${ReaderSettingsStore.LEGACY_CUSTOM_PROFILE_ID}__`)) {
        return await ReaderSettingsStore.loadThemeProfile(store, ReaderSettingsStore.LEGACY_CUSTOM_PROFILE_ID);
      }
      return null;
    }
    try {
      const parsed = JSON.parse(raw) as ReaderSettings;
      return ReaderSettingsStore.clone(parsed);
    } catch (e) {
      console.warn('读取主题阅读设置失败:', e);
      return null;
    }
  }

  // The global font is one app-wide choice. Theme profiles still carry a copy because they serialize the whole
  // ReaderSettings, but the top-level keys written by saveFontSettings are the source of truth.
  /**
   * 默认是跟随系统。旧版本把“没选过”和“跟随主题”都存成 system，只有用户在下拉框里点过跟随主题时
   * 字体名才是“跟随主题”，据此区分；其余没有自定义字体文件的情况一律视为跟随系统。
   */
  static normalizeGlobalFontMode(settings: ReaderSettings): void {
    if (settings.fontFilePath) {
      settings.fontMode = settings.fontMode || ReaderSettingsStore.FONT_MODE_CUSTOM;
      return;
    }
    if (settings.fontMode === ReaderSettingsStore.FONT_MODE_THEME &&
      settings.fontSourceName === ReaderSettingsStore.FONT_SOURCE_NAME_THEME) {
      return;
    }
    settings.fontMode = ReaderSettingsStore.FONT_MODE_DEVICE;
  }

  private static async readGlobalFontSettings(store: preferences.Preferences,
    settings: ReaderSettings): Promise<void> {
    settings.fontFamily = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_FONT_FAMILY, settings.fontFamily);
    settings.fontFilePath = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_FONT_FILE_PATH, settings.fontFilePath);
    settings.fontSourceName = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_FONT_SOURCE_NAME, settings.fontSourceName);
    settings.fontMode = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_FONT_MODE, settings.fontMode);
    settings.systemFontFamily = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_SYSTEM_FONT_FAMILY, settings.systemFontFamily);
    settings.customFontsRaw = await ReaderSettingsStore.getString(
      store, ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW, settings.customFontsRaw);
  }

  private static copyGlobalFontSettings(source: ReaderSettings, target: ReaderSettings): void {
    target.fontFamily = source.fontFamily;
    target.fontFilePath = source.fontFilePath;
    target.fontSourceName = source.fontSourceName;
    target.fontMode = source.fontMode;
    target.systemFontFamily = source.systemFontFamily;
    target.customFontsRaw = source.customFontsRaw;
  }

  private static async persistActiveThemeProfile(store: preferences.Preferences,
    settings: ReaderSettings): Promise<void> {
    await ReaderSettingsStore.persistThemeProfile(store, ReaderSettingsStore.activeThemeId(), settings);
    ReaderSettingsStore.cachedThemeId = ReaderSettingsStore.activeThemeId();
  }

  private static async persistThemeProfile(store: preferences.Preferences, themeId: string,
    settings: ReaderSettings): Promise<void> {
    // 各类设置可能异步交错保存；较早的整份快照不能覆盖同主题已经更新的排版和页眉页脚。
    const latest = ReaderSettingsStore.cachedSettings &&
      ReaderSettingsStore.cachedThemeId === ReaderSettingsStore.normalizeThemeProfileId(themeId) ?
      ReaderSettingsStore.cachedSettings : settings;
    await store.put(ReaderSettingsStore.themeProfileKey(themeId), JSON.stringify(ReaderSettingsStore.clone(latest)));
    // 存的是正在用的档案就顺带记下它；applyToStorage 预先填好缓存时 load 会直接返回，靠这里记录。
    const id = ReaderSettingsStore.normalizeThemeProfileId(themeId);
    if (id === ReaderSettingsStore.activeThemeId()) await ReaderSettingsStore.rememberActiveProfile(store, id);
  }

  private static async getNumber(
    store: preferences.Preferences,
    key: string,
    fallback: number,
    type: string,
    fontSize: number = 20,
    lineHeightMode: string = ''
  ): Promise<number> {
    const value = await store.get(key, fallback);
    if (typeof value === 'number') {
      return ReaderSettingsStore.normalizeNumber(value, type, fallback, fontSize, lineHeightMode);
    }
    if (typeof value === 'string') {
      const parsed = Number(value);
      if (!Number.isNaN(parsed)) {
        return ReaderSettingsStore.normalizeNumber(parsed, type, fallback, fontSize, lineHeightMode);
      }
    }
    return fallback;
  }

  private static async getBoolean(
    store: preferences.Preferences,
    key: string,
    fallback: boolean
  ): Promise<boolean> {
    const value = await store.get(key, fallback);
    if (typeof value === 'boolean') {
      return value;
    }
    if (typeof value === 'number') {
      return value !== 0;
    }
    if (typeof value === 'string') {
      return value === 'true' || value === '1';
    }
    return fallback;
  }

  private static async getString(
    store: preferences.Preferences,
    key: string,
    fallback: string
  ): Promise<string> {
    const value = await store.get(key, fallback);
    if (typeof value === 'string') {
      return value;
    }
    if (typeof value === 'number' || typeof value === 'boolean') {
      return String(value);
    }
    return fallback;
  }

  private static normalizeNumber(
    value: number,
    type: string,
    fallback: number,
    fontSize: number = 20,
    lineHeightMode: string = ''
  ): number {
    if (type === 'commentBubbleSize') return ReaderCommentBubbleSize.normalize(value);
    if (type === 'fontWeight') return ReaderFontWeight.normalize(value);
    if (type === 'paragraphIndent') return ReaderParagraphIndent.normalize(value);
    if (type === 'fontSize') {
      return ReaderSettingsStore.normalizeFontSize(value);
    }
    if (type === 'letterSpacing') {
      return ReaderSettingsStore.normalizeLetterSpacing(value);
    }
    if (type === 'lineHeight') {
      return ReaderSettingsStore.normalizeLineHeight(value);
    }
    if (type === 'legacyLineHeight') {
      return lineHeightMode === 'spacing' ?
        ReaderSettingsStore.normalizeLineHeight(value) :
        ReaderSettingsStore.normalizeLegacyLineHeight(value, fontSize);
    }
    if (type === 'paragraphSpacing') {
      return ReaderSettingsStore.normalizeParagraphSpacing(value);
    }
    if (type === 'horizontalMargin') {
      return ReaderSettingsStore.normalizeHorizontalMargin(value);
    }
    if (type === 'verticalMargin') {
      return ReaderSettingsStore.normalizeVerticalMargin(value);
    }
    if (type === 'themeIndex') {
      return ReaderSettingsStore.normalizeThemeIndex(value);
    }
    if (type === 'pageTurnMode') {
      return ReaderSettingsStore.normalizePageTurnMode(value);
    }
    if (type === 'pageTurnAnimationType') {
      return ReaderSettingsStore.normalizePageTurnAnimationType(value);
    }
    if (type === 'preloadChapterCount') {
      return ReaderSettingsStore.normalizePreloadChapterCount(value);
    }
    if (type === 'screenTimeoutMinutes') {
      return ReaderSettingsStore.normalizeScreenTimeoutMinutes(value);
    }
    if (type === 'eyeTurnDwell') {
      return ReaderSettingsStore.normalizeEyeTurnDwell(value);
    }
    return fallback;
  }

  private static normalizeEyeTurnDwell(value: number): number {
    return Math.max(400, Math.min(Math.round(value), 2000));
  }

  private static normalizeFontSize(fontSize: number): number {
    const value = Math.round(fontSize);
    return Math.max(14, Math.min(value, 50));
  }

  private static normalizeLineHeight(lineHeight: number): number {
    const value = Math.round(lineHeight);
    return Math.max(0, Math.min(value, 52));
  }

  private static normalizeLegacyLineHeight(lineHeight: number, fontSize: number): number {
    const value = Math.round(lineHeight);
    if (value >= 24) {
      return ReaderSettingsStore.normalizeLineHeight(value - ReaderSettingsStore.normalizeFontSize(fontSize));
    }
    return ReaderSettingsStore.normalizeLineHeight(value);
  }

  private static normalizeParagraphSpacing(paragraphSpacing: number): number {
    const value = Math.round(paragraphSpacing);
    return Math.max(0, Math.min(value, 32));
  }

  private static normalizeThemeIndex(themeIndex: number): number {
    return ReaderThemeHelper.normalizeIndex(themeIndex);
  }

  private static normalizeHorizontalMargin(margin: number): number {
    const value = Math.round(margin);
    return Math.max(0, Math.min(value, 80));
  }

  private static normalizeVerticalMargin(margin: number): number {
    const value = Math.round(margin);
    return Math.max(0, Math.min(value, 360));
  }

  private static normalizeColor(color: string, fallback: string): string {
    return HexColor.normalize(color, fallback, '#333333');
  }

  /** 阅读文字颜色可带透明度（#AARRGGBB）。 */
  private static normalizeTextColor(color: string, fallback: string): string {
    return HexColor.parseAlpha(color) || HexColor.normalize(fallback, fallback, '#333333');
  }

  private static normalizePageTurnMode(mode: number): number {
    const value = Math.round(mode);
    return value === 0 || value === 2 || value === 3 ? value : 2;
  }

  private static normalizePageTurnAnimationType(type: number): number {
    const value = ReaderPageTurnAnimation.resolveRetired(type);
    if (value === ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_PUSH ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_REVEAL ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_LIFT ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_RIPPLE ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_FADE ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_STACK ||
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_3D) {
      return value;
    }
    return ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE;
  }

  private static normalizePageTurnAnimationForMode(mode: number, type: number): number {
    const value = ReaderSettingsStore.normalizePageTurnAnimationType(type);
    // 3D 仿真依赖横向页面的左右翻转，上下滑动模式下没有对应运动轨迹，统一降级为叠页。
    if (ReaderSettingsStore.normalizePageTurnMode(mode) === 0 &&
      value === ReaderSettingsStore.PAGE_TURN_ANIMATION_3D) {
      return ReaderSettingsStore.PAGE_TURN_ANIMATION_STACK;
    }
    return value;
  }

  private static normalizePreloadChapterCount(count: number): number {
    const value = Math.round(count);
    return Math.max(1, Math.min(value, 10));
  }

  /**
   * 亮屏时间存储值：-1 常亮，1～60 为无操作后多少分钟恢复系统息屏。
   * 旧版的“跟随系统”（0）已不再提供，按最短的 1 分钟处理，最接近原来不额外保持亮屏的效果。
   */
  static normalizeScreenTimeoutMinutes(minutes: number): number {
    if (typeof minutes !== 'number' || !Number.isFinite(minutes)) {
      return ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON;
    }
    const value = Math.round(minutes);
    if (value < 0) return ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON;
    return Math.max(1, Math.min(ReaderSettingsStore.SCREEN_TIMEOUT_MAX_MINUTES, value));
  }

  /** 存储值换成步进器上的数值：常亮显示为 0。 */
  static screenTimeoutStepperValue(minutes: number): number {
    const value = ReaderSettingsStore.normalizeScreenTimeoutMinutes(minutes);
    return value === ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON ? 0 : value;
  }

  /** 步进器数值换成存储值：0 为常亮。 */
  static screenTimeoutFromStepperValue(stepValue: number): number {
    const value = Math.round(stepValue);
    if (!Number.isFinite(value) || value <= 0) return ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON;
    return Math.min(ReaderSettingsStore.SCREEN_TIMEOUT_MAX_MINUTES, value);
  }

  static normalizeScreenOrientation(orientation: string): string {
    const value = (orientation || '').trim().toLowerCase();
    if (value === ReaderSettingsStore.SCREEN_ORIENTATION_PORTRAIT ||
      value === ReaderSettingsStore.SCREEN_ORIENTATION_LANDSCAPE) {
      return value;
    }
    return ReaderSettingsStore.SCREEN_ORIENTATION_SYSTEM;
  }

  private static normalizeTapZoneActions(actions: string): string {
    const fallback = [3, 3, 2, 3, 1, 2, 2, 2, 2];
    const parts = (actions || '').split(',');
    const result: number[] = [];
    for (let i = 0; i < 9; i++) {
      const parsed = Number(parts[i]);
      result.push(Number.isFinite(parsed) && parsed >= 0 && parsed <= 3 ? Math.round(parsed) : fallback[i]);
    }
    return result.join(',');
  }

  private static normalizeLetterSpacing(letterSpacing: number): number {
    const value = typeof letterSpacing === 'number' && Number.isFinite(letterSpacing) ?
      Math.round(letterSpacing) : 0;
    return Math.max(0, Math.min(value, 8));
  }

  private static normalizeTextAlign(textAlign: string): string {
    const value = (textAlign || '').trim().toLowerCase();
    return value === 'start' || value === 'end' || value === 'justify' ? value : 'justify';
  }

  private static normalizeHeaderContentMode(mode: string): string {
    const value = (mode || '').trim().toLowerCase();
    return value === 'book' || value === 'book_chapter' || value === 'none' ? value : 'chapter';
  }

  private static normalizeFooterLeftMode(mode: string): string {
    const value = (mode || '').trim().toLowerCase();
    return value === 'none' || value === 'title' ? value : 'chapter';
  }

  private static normalizeFooterProgressMode(mode: string): string {
    const value = (mode || '').trim().toLowerCase();
    return value === 'percentage' || value === 'chapter' || value === 'book' || value === 'none' ? value : 'page';
  }

  /** 取已保存的页眉页脚配置；没有或损坏时由旧版内容选项推导。返回规范化后的 JSON。 */
  private static resolveInfoBarConfig(raw: string, legacy: ReaderSettings): string {
    const config = ReaderInfoBarConfig.parse(raw) || ReaderInfoBarConfig.fromLegacy(
      legacy.readerHeaderContentMode, legacy.readerFooterLeftMode, legacy.readerFooterProgressMode,
      legacy.readerFooterShowProgressBar);
    return config.serialize();
  }

  private static normalizeFontMode(mode: string): string {
    if (mode === 'system' || mode === 'custom') {
      return mode;
    }
    return 'global';
  }

  private static clone(source: ReaderSettings): ReaderSettings {
    const settings = new ReaderSettings();
    settings.fontSize = ReaderSettingsStore.normalizeFontSize(source.fontSize);
    settings.fontWeight = ReaderFontWeight.normalize(source.fontWeight);
    settings.letterSpacing = ReaderSettingsStore.normalizeLetterSpacing(source.letterSpacing);
    settings.textAlign = ReaderSettingsStore.normalizeTextAlign(source.textAlign);
    settings.lineHeight = ReaderSettingsStore.normalizeLineHeight(source.lineHeight);
    settings.paragraphSpacing = ReaderSettingsStore.normalizeParagraphSpacing(source.paragraphSpacing);
    settings.paragraphIndent = ReaderParagraphIndent.normalize(source.paragraphIndent);
    settings.marginLeft = ReaderSettingsStore.normalizeHorizontalMargin(source.marginLeft);
    settings.marginRight = ReaderSettingsStore.normalizeHorizontalMargin(source.marginRight);
    settings.marginTop = ReaderSettingsStore.normalizeVerticalMargin(source.marginTop);
    settings.marginBottom = ReaderSettingsStore.normalizeVerticalMargin(source.marginBottom);
    settings.commentBubbleSize = ReaderCommentBubbleSize.normalize(source.commentBubbleSize);
    settings.themeIndex = ReaderSettingsStore.normalizeThemeIndex(source.themeIndex);
    settings.lightThemeIndex = ReaderSettingsStore.normalizeThemeIndex(source.lightThemeIndex);
    settings.darkThemeIndex = ReaderSettingsStore.normalizeThemeIndex(source.darkThemeIndex);
    settings.lightCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      source.lightCustomThemeBackgroundColor,
      ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR
    );
    settings.lightCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      source.lightCustomThemeTextColor,
      ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR
    );
    settings.darkCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      source.darkCustomThemeBackgroundColor,
      ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR
    );
    settings.darkCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      source.darkCustomThemeTextColor,
      ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR
    );
    settings.customThemesRaw = source.customThemesRaw || '';
    settings.pageTurnMode = ReaderSettingsStore.normalizePageTurnMode(source.pageTurnMode);
    settings.pageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationForMode(
      settings.pageTurnMode, source.pageTurnAnimationType);
    // 旧档案没有这两个字段：开关按关闭，横屏动画沿用竖屏那份。
    settings.pageTurnAnimationSplit = source.pageTurnAnimationSplit === true;
    settings.landscapePageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationForMode(
      settings.pageTurnMode,
      typeof source.landscapePageTurnAnimationType === 'number' ?
        source.landscapePageTurnAnimationType : settings.pageTurnAnimationType);
    settings.landscapeDoublePage = source.landscapeDoublePage;
    settings.screenOrientation = ReaderSettingsStore.normalizeScreenOrientation(source.screenOrientation);
    settings.tapZoneActions = ReaderSettingsStore.normalizeTapZoneActions(source.tapZoneActions);
    settings.longPressSelectText = source.longPressSelectText !== false;
    settings.eyeTurnEnabled = source.eyeTurnEnabled === true;
    settings.eyeTurnPortraitCalibration = source.eyeTurnPortraitCalibration || '';
    settings.eyeTurnLandscapeCalibration = source.eyeTurnLandscapeCalibration || '';
    settings.eyeTurnPreviousEnabled = source.eyeTurnPreviousEnabled === true;
    settings.eyeTurnNextEnabled = source.eyeTurnNextEnabled !== false;
    settings.eyeTurnPreviousDwellMs = ReaderSettingsStore.normalizeEyeTurnDwell(
      typeof source.eyeTurnPreviousDwellMs === 'number' ? source.eyeTurnPreviousDwellMs : 850);
    settings.eyeTurnNextDwellMs = ReaderSettingsStore.normalizeEyeTurnDwell(
      typeof source.eyeTurnNextDwellMs === 'number' ? source.eyeTurnNextDwellMs : 650);
    settings.eyeTurnModelEnabled = source.eyeTurnModelEnabled === true;
    settings.eyeTurnModelPortraitCalibration = source.eyeTurnModelPortraitCalibration || '';
    settings.eyeTurnModelLandscapeCalibration = source.eyeTurnModelLandscapeCalibration || '';
    settings.screenTimeoutMinutes = ReaderSettingsStore.normalizeScreenTimeoutMinutes(
      typeof source.screenTimeoutMinutes === 'number' ?
        source.screenTimeoutMinutes :
        (source.keepScreenOn === false ?
          ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM :
          ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON)
    );
    settings.keepScreenOn =
      settings.screenTimeoutMinutes !== ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM;
    settings.extendToStatusBar = source.extendToStatusBar;
    settings.preloadEnabled = source.preloadEnabled;
    settings.aiProcessingIndicatorEnabled = typeof source.aiProcessingIndicatorEnabled === 'boolean' ?
      source.aiProcessingIndicatorEnabled :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED) ?? true);
    settings.preloadChapterCount = ReaderSettingsStore.normalizePreloadChapterCount(source.preloadChapterCount);
    settings.useTtsQuickAction = typeof source.useTtsQuickAction === 'boolean' ? source.useTtsQuickAction :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION) ?? true);
    settings.useAutoScrollQuickAction = typeof source.useAutoScrollQuickAction === 'boolean' ? source.useAutoScrollQuickAction :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION) ?? true);
    settings.useChapterQuickJump = typeof source.useChapterQuickJump === 'boolean' ? source.useChapterQuickJump :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP) ?? true);
    settings.quickJumpMode = ReaderQuickJumpModel.normalizeMode(source.quickJumpMode);
    settings.useBrightnessQuickAction = typeof source.useBrightnessQuickAction === 'boolean' ? source.useBrightnessQuickAction :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION) ?? true);
    settings.menuSlotAction = ReaderMenuSlot.normalize(typeof source.menuSlotAction === 'string' ? source.menuSlotAction :
      AppStorage.get<string>(ReaderSettingsStore.KEY_MENU_SLOT_ACTION));
    settings.quickBookmarkEnabled = typeof source.quickBookmarkEnabled === 'boolean' ? source.quickBookmarkEnabled :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED) ?? true);
    settings.scrollTapTurn = typeof source.scrollTapTurn === 'boolean' ? source.scrollTapTurn :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_SCROLL_TAP_TURN) ?? false);
    settings.frontPageEnabled = typeof source.frontPageEnabled === 'boolean' ? source.frontPageEnabled :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_FRONT_PAGE_ENABLED) ?? true);
    settings.chapterEndCardEnabled = typeof source.chapterEndCardEnabled === 'boolean' ? source.chapterEndCardEnabled :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_CHAPTER_END_CARD_ENABLED) ?? true);
    settings.nightImageMode = ReaderNightImage.normalize(source.nightImageMode ??
      (AppStorage.get<string>(ReaderSettingsStore.KEY_NIGHT_IMAGE_MODE) || ReaderNightImage.ORIGINAL));
    settings.epubFileLayout = typeof source.epubFileLayout === 'boolean' ? source.epubFileLayout :
      (AppStorage.get<boolean>(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT) ?? true);
    settings.readerHeaderEnabled = source.readerHeaderEnabled === true;
    settings.readerHeaderContentMode = ReaderSettingsStore.normalizeHeaderContentMode(source.readerHeaderContentMode);
    settings.readerFooterEnabled = source.readerFooterEnabled !== false;
    settings.readerFooterLeftMode = ReaderSettingsStore.normalizeFooterLeftMode(source.readerFooterLeftMode);
    settings.readerFooterProgressMode = ReaderSettingsStore.normalizeFooterProgressMode(source.readerFooterProgressMode);
    settings.readerFooterShowProgressBar = source.readerFooterShowProgressBar === true;
    settings.readerInfoBarConfig = ReaderSettingsStore.resolveInfoBarConfig(source.readerInfoBarConfig, settings);
    settings.fontFamily = source.fontFamily || '';
    settings.fontFilePath = source.fontFilePath || '';
    settings.fontSourceName = source.fontSourceName || '系统默认';
    settings.fontMode = source.fontMode || ReaderSettingsStore.FONT_MODE_DEVICE;
    settings.systemFontFamily = source.systemFontFamily || '';
    settings.customFontsRaw = source.customFontsRaw || '';
    settings.bodyFontMode = ReaderSettingsStore.normalizeFontMode(source.bodyFontMode);
    settings.bodyFontFamily = source.bodyFontFamily || '';
    settings.titleFontMode = ReaderSettingsStore.normalizeFontMode(source.titleFontMode);
    settings.titleFontFamily = source.titleFontFamily || '';
    settings.titleFontSize = ReaderSettingsStore.normalizeFontSize(source.titleFontSize || 22);
    settings.titleFontWeight = ReaderFontWeight.normalize(source.titleFontWeight ?? 600);
    settings.titleStyleRaw = ReaderTitleStyleCodec.normalize(source.titleStyleRaw);
    settings.regexFontEnabled = source.regexFontEnabled;
    settings.regexFontPattern = source.regexFontPattern || '';
    settings.regexFontMode = ReaderSettingsStore.normalizeFontMode(source.regexFontMode);
    settings.regexFontFamily = source.regexFontFamily || '';
    settings.regexFontSize = ReaderSettingsStore.normalizeFontSize(source.regexFontSize || 20);
    settings.regexShadowColor = source.regexShadowColor || '';
    settings.regexFontRulesRaw = source.regexFontRulesRaw || '';
    return settings;
  }

  private static fromStorage(): ReaderSettings {
    const settings = new ReaderSettings();
    settings.fontSize = ReaderSettingsStore.normalizeFontSize(
      AppStorage.get<number>(ReaderSettingsStore.KEY_FONT_SIZE) ?? 20
    );
    settings.fontWeight = ReaderFontWeight.normalize(
      AppStorage.get<number>(ReaderSettingsStore.KEY_FONT_WEIGHT) ?? ReaderFontWeight.DEFAULT);
    settings.letterSpacing = ReaderSettingsStore.normalizeLetterSpacing(
      AppStorage.get<number>(ReaderSettingsStore.KEY_LETTER_SPACING) ?? 0);
    settings.textAlign = ReaderSettingsStore.normalizeTextAlign(
      AppStorage.get<string>(ReaderSettingsStore.KEY_TEXT_ALIGN) || 'justify');
    const storageLineHeight = AppStorage.get<number>(ReaderSettingsStore.KEY_LINE_HEIGHT) ?? 32;
    settings.lineHeight = AppStorage.get<string>(ReaderSettingsStore.KEY_LINE_HEIGHT_MODE) === 'spacing' ?
      ReaderSettingsStore.normalizeLineHeight(storageLineHeight) :
      ReaderSettingsStore.normalizeLegacyLineHeight(storageLineHeight, settings.fontSize);
    settings.paragraphSpacing = ReaderSettingsStore.normalizeParagraphSpacing(
      AppStorage.get<number>(ReaderSettingsStore.KEY_PARAGRAPH_SPACING) ?? 0
    );
    settings.marginLeft = ReaderSettingsStore.normalizeHorizontalMargin(
      AppStorage.get<number>(ReaderSettingsStore.KEY_MARGIN_LEFT) ?? 18);
    settings.marginRight = ReaderSettingsStore.normalizeHorizontalMargin(
      AppStorage.get<number>(ReaderSettingsStore.KEY_MARGIN_RIGHT) ?? 18);
    settings.marginTop = ReaderSettingsStore.normalizeVerticalMargin(
      AppStorage.get<number>(ReaderSettingsStore.KEY_MARGIN_TOP) ?? 18);
    settings.marginBottom = ReaderSettingsStore.normalizeVerticalMargin(
      AppStorage.get<number>(ReaderSettingsStore.KEY_MARGIN_BOTTOM) ?? 18);
    settings.commentBubbleSize = ReaderCommentBubbleSize.normalize(
      AppStorage.get<number>(ReaderSettingsStore.KEY_COMMENT_BUBBLE_SIZE) ?? ReaderCommentBubbleSize.DEFAULT);
    const legacyThemeIndex = ReaderSettingsStore.normalizeThemeIndex(
      AppStorage.get<number>(ReaderSettingsStore.KEY_THEME_INDEX) ?? 0
    );
    settings.themeIndex = legacyThemeIndex;
    settings.lightThemeIndex = ReaderSettingsStore.normalizeThemeIndex(
      AppStorage.get<number>(ReaderSettingsStore.KEY_LIGHT_THEME_INDEX) ?? legacyThemeIndex
    );
    settings.darkThemeIndex = ReaderSettingsStore.normalizeThemeIndex(
      AppStorage.get<number>(ReaderSettingsStore.KEY_DARK_THEME_INDEX) ?? legacyThemeIndex
    );
    settings.lightCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      AppStorage.get<string>(ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_BACKGROUND_COLOR) || '',
      ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR
    );
    settings.lightCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      AppStorage.get<string>(ReaderSettingsStore.KEY_LIGHT_CUSTOM_THEME_TEXT_COLOR) || '',
      ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR
    );
    settings.darkCustomThemeBackgroundColor = ReaderSettingsStore.normalizeColor(
      AppStorage.get<string>(ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_BACKGROUND_COLOR) || '',
      ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR
    );
    settings.darkCustomThemeTextColor = ReaderSettingsStore.normalizeTextColor(
      AppStorage.get<string>(ReaderSettingsStore.KEY_DARK_CUSTOM_THEME_TEXT_COLOR) || '',
      ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR
    );
    settings.customThemesRaw = AppStorage.get<string>(ReaderSettingsStore.KEY_CUSTOM_THEMES_RAW) || '';
    settings.pageTurnMode = ReaderSettingsStore.normalizePageTurnMode(
      AppStorage.get<number>(ReaderSettingsStore.KEY_PAGE_TURN_MODE) ?? 2
    );
    const legacyPageTurnAnimation = AppStorage.get<boolean>(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION) ?? true;
    const storagePageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationType(
      AppStorage.get<number>(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_TYPE) ??
        (legacyPageTurnAnimation ?
          ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE :
          ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE)
    );
    settings.pageTurnAnimationType = legacyPageTurnAnimation ?
      storagePageTurnAnimationType :
      ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE;
    settings.pageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationForMode(
      settings.pageTurnMode, settings.pageTurnAnimationType);
    settings.pageTurnAnimationSplit = AppStorage.get<boolean>(ReaderSettingsStore.KEY_PAGE_TURN_ANIMATION_SPLIT) ?? false;
    settings.landscapePageTurnAnimationType = ReaderSettingsStore.normalizePageTurnAnimationForMode(
      settings.pageTurnMode,
      AppStorage.get<number>(ReaderSettingsStore.KEY_LANDSCAPE_PAGE_TURN_ANIMATION_TYPE) ?? settings.pageTurnAnimationType);
    settings.landscapeDoublePage = AppStorage.get<boolean>(ReaderSettingsStore.KEY_LANDSCAPE_DOUBLE_PAGE) ?? false;
    settings.screenOrientation = ReaderSettingsStore.normalizeScreenOrientation(
      AppStorage.get<string>(ReaderSettingsStore.KEY_SCREEN_ORIENTATION) ||
        ReaderSettingsStore.SCREEN_ORIENTATION_SYSTEM);
    settings.tapZoneActions = ReaderSettingsStore.normalizeTapZoneActions(
      AppStorage.get<string>(ReaderSettingsStore.KEY_TAP_ZONE_ACTIONS) || ''
    );
    settings.longPressSelectText = AppStorage.get<boolean>(ReaderSettingsStore.KEY_LONG_PRESS_SELECT_TEXT) ?? true;
    settings.eyeTurnEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_EYE_TURN_ENABLED) ?? false;
    settings.eyeTurnPortraitCalibration =
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_PORTRAIT_CALIBRATION) || '';
    settings.eyeTurnLandscapeCalibration =
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_LANDSCAPE_CALIBRATION) || '';
    settings.eyeTurnPreviousEnabled = AppStorage.get<boolean>(
      ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_ENABLED) ?? false;
    settings.eyeTurnNextEnabled = AppStorage.get<boolean>(
      ReaderSettingsStore.KEY_EYE_TURN_NEXT_ENABLED) ?? true;
    settings.eyeTurnPreviousDwellMs = ReaderSettingsStore.normalizeEyeTurnDwell(
      AppStorage.get<number>(ReaderSettingsStore.KEY_EYE_TURN_PREVIOUS_DWELL_MS) ?? 850);
    settings.eyeTurnNextDwellMs = ReaderSettingsStore.normalizeEyeTurnDwell(
      AppStorage.get<number>(ReaderSettingsStore.KEY_EYE_TURN_NEXT_DWELL_MS) ?? 650);
    settings.eyeTurnModelEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_EYE_TURN_MODEL_ENABLED) ?? false;
    settings.eyeTurnModelPortraitCalibration =
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_MODEL_PORTRAIT_CALIBRATION) || '';
    settings.eyeTurnModelLandscapeCalibration =
      AppStorage.get<string>(ReaderSettingsStore.KEY_EYE_TURN_MODEL_LANDSCAPE_CALIBRATION) || '';
    const legacyKeepScreenOn = AppStorage.get<boolean>(ReaderSettingsStore.KEY_KEEP_SCREEN_ON) ?? true;
    settings.screenTimeoutMinutes = ReaderSettingsStore.normalizeScreenTimeoutMinutes(
      AppStorage.get<number>(ReaderSettingsStore.KEY_SCREEN_TIMEOUT_MINUTES) ??
        (legacyKeepScreenOn ?
          ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON :
          ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM)
    );
    settings.keepScreenOn =
      settings.screenTimeoutMinutes !== ReaderSettingsStore.SCREEN_TIMEOUT_FOLLOW_SYSTEM;
    settings.extendToStatusBar = AppStorage.get<boolean>(ReaderSettingsStore.KEY_EXTEND_TO_STATUS_BAR) ?? false;
    settings.preloadEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_PRELOAD_ENABLED) ?? true;
    settings.aiProcessingIndicatorEnabled =
      AppStorage.get<boolean>(ReaderSettingsStore.KEY_AI_PROCESSING_INDICATOR_ENABLED) ?? true;
    settings.paragraphIndent = ReaderParagraphIndent.normalize(
      AppStorage.get<number>(ReaderSettingsStore.KEY_PARAGRAPH_INDENT) ?? ReaderParagraphIndent.DEFAULT);
    settings.preloadChapterCount = ReaderSettingsStore.normalizePreloadChapterCount(
      AppStorage.get<number>(ReaderSettingsStore.KEY_PRELOAD_CHAPTER_COUNT) ?? 1
    );
    settings.useTtsQuickAction = AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_TTS_QUICK_ACTION) ?? true;
    settings.useAutoScrollQuickAction = AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_AUTO_SCROLL_QUICK_ACTION) ?? true;
    settings.useChapterQuickJump = AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_CHAPTER_QUICK_JUMP) ?? true;
    settings.useBrightnessQuickAction = AppStorage.get<boolean>(ReaderSettingsStore.KEY_USE_BRIGHTNESS_QUICK_ACTION) ?? true;
    settings.menuSlotAction = ReaderMenuSlot.normalize(AppStorage.get<string>(ReaderSettingsStore.KEY_MENU_SLOT_ACTION));
    settings.quickJumpMode = ReaderQuickJumpModel.normalizeMode(
      AppStorage.get<string>(ReaderSettingsStore.KEY_QUICK_JUMP_MODE) || 'chapter');
    settings.quickBookmarkEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_QUICK_BOOKMARK_ENABLED) ?? true;
    settings.scrollTapTurn = AppStorage.get<boolean>(ReaderSettingsStore.KEY_SCROLL_TAP_TURN) ?? false;
    settings.frontPageEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_FRONT_PAGE_ENABLED) ?? true;
    settings.chapterEndCardEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_CHAPTER_END_CARD_ENABLED) ?? true;
    settings.nightImageMode = ReaderNightImage.normalize(
      AppStorage.get<string>(ReaderSettingsStore.KEY_NIGHT_IMAGE_MODE) || ReaderNightImage.ORIGINAL);
    settings.epubFileLayout = AppStorage.get<boolean>(ReaderSettingsStore.KEY_EPUB_FILE_LAYOUT) ?? true;
    settings.readerHeaderEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_HEADER_ENABLED) ?? false;
    settings.readerHeaderContentMode = ReaderSettingsStore.normalizeHeaderContentMode(
      AppStorage.get<string>(ReaderSettingsStore.KEY_HEADER_CONTENT_MODE) || 'chapter');
    settings.readerFooterEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_FOOTER_ENABLED) ?? true;
    settings.readerFooterLeftMode = ReaderSettingsStore.normalizeFooterLeftMode(
      AppStorage.get<string>(ReaderSettingsStore.KEY_FOOTER_LEFT_MODE) || 'chapter');
    settings.readerFooterProgressMode = ReaderSettingsStore.normalizeFooterProgressMode(
      AppStorage.get<string>(ReaderSettingsStore.KEY_FOOTER_PROGRESS_MODE) || 'page');
    settings.readerFooterShowProgressBar = AppStorage.get<boolean>(ReaderSettingsStore.KEY_FOOTER_SHOW_PROGRESS_BAR) ?? false;
    settings.readerInfoBarConfig = ReaderSettingsStore.resolveInfoBarConfig(
      AppStorage.get<string>(ReaderSettingsStore.KEY_INFO_BAR_CONFIG) || '', settings);
    settings.fontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_FAMILY) || '';
    settings.fontFilePath = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_FILE_PATH) || '';
    settings.fontSourceName = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_SOURCE_NAME) || '系统默认';
    settings.fontMode = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_MODE) || ReaderSettingsStore.FONT_MODE_DEVICE;
    settings.systemFontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_SYSTEM_FONT_FAMILY) || '';
    settings.customFontsRaw = AppStorage.get<string>(ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW) || '';
    settings.bodyFontMode = ReaderSettingsStore.normalizeFontMode(AppStorage.get<string>(ReaderSettingsStore.KEY_BODY_FONT_MODE) || 'global');
    settings.bodyFontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_BODY_FONT_FAMILY) || '';
    settings.titleFontMode = ReaderSettingsStore.normalizeFontMode(AppStorage.get<string>(ReaderSettingsStore.KEY_TITLE_FONT_MODE) || 'global');
    settings.titleFontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_TITLE_FONT_FAMILY) || '';
    settings.titleFontSize = ReaderSettingsStore.normalizeFontSize(AppStorage.get<number>(ReaderSettingsStore.KEY_TITLE_FONT_SIZE) ?? 22);
    settings.titleFontWeight = ReaderFontWeight.normalize(AppStorage.get<number>(ReaderSettingsStore.KEY_TITLE_FONT_WEIGHT) ?? 600);
    settings.titleStyleRaw = ReaderTitleStyleCodec.normalize(
      AppStorage.get<string>(ReaderSettingsStore.KEY_TITLE_STYLE_RAW) || '');
    settings.regexFontEnabled = AppStorage.get<boolean>(ReaderSettingsStore.KEY_REGEX_FONT_ENABLED) ?? false;
    settings.regexFontPattern = AppStorage.get<string>(ReaderSettingsStore.KEY_REGEX_FONT_PATTERN) || '';
    settings.regexFontMode = ReaderSettingsStore.normalizeFontMode(AppStorage.get<string>(ReaderSettingsStore.KEY_REGEX_FONT_MODE) || 'global');
    settings.regexFontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_REGEX_FONT_FAMILY) || '';
    settings.regexFontSize = ReaderSettingsStore.normalizeFontSize(AppStorage.get<number>(ReaderSettingsStore.KEY_REGEX_FONT_SIZE) ?? 20);
    settings.regexShadowColor = AppStorage.get<string>(ReaderSettingsStore.KEY_REGEX_SHADOW_COLOR) || '';
    settings.regexFontRulesRaw = AppStorage.get<string>(ReaderSettingsStore.KEY_REGEX_FONT_RULES_RAW) || '';
    return settings;
  }

  private static mergeStorageFontSettings(settings: ReaderSettings): void {
    const storageFontFilePath = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_FILE_PATH) || '';
    const storageCustomFontsRaw = AppStorage.get<string>(ReaderSettingsStore.KEY_CUSTOM_FONTS_RAW) || '';
    if (!settings.fontFilePath && storageFontFilePath) {
      settings.fontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_FAMILY) || '';
      settings.fontFilePath = storageFontFilePath;
      settings.fontSourceName = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_SOURCE_NAME) || '系统默认';
      settings.fontMode = AppStorage.get<string>(ReaderSettingsStore.KEY_FONT_MODE) || 'custom';
      settings.systemFontFamily = AppStorage.get<string>(ReaderSettingsStore.KEY_SYSTEM_FONT_FAMILY) || '';
    }
    if (!settings.customFontsRaw && storageCustomFontsRaw) {
      settings.customFontsRaw = storageCustomFontsRaw;
    }
  }
}
