import { READER_FONT_SECTION_BODY, READER_FONT_SECTION_LABELS, ReaderFontSettingsEditor } from './ReaderFontSettings';
import { SettingsFocus } from '../utils/SettingsFocus';
import { MaterialSegmentTabs } from '../components/common/MaterialSegmentTabs';
import { ReaderMaterialPanel } from '../components/reader/ReaderFloatingMaterialBar';
import { ImmersiveHeaderAction } from '../components/ImmersiveHeaderAction';
import { ReaderSettingsPreview, ReaderSettingsPreviewNavigation } from '../components/reader/ReaderSettingsPreview';
import { ReaderTitleStyleCodec } from '../model/reader/ReaderTitleStyle';
import { ReaderTypographyField } from '../components/reader/ReaderLayoutSettings';
import { ReaderFontWeight } from '../core/reader/ReaderFontWeight';
import { ReaderCommentBubbleSize } from '../core/reader/ReaderCommentBubbleSize';
import { promptAction, router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { syncSystemBars } from '../utils/SystemBars';
import { ReaderNavIndicatorStore } from '../utils/ReaderNavIndicatorStore';
import { AudioBookSettingsStore } from '../utils/AudioBookSettingsStore';
import { ReaderSettings, ReaderSettingsStore } from '../utils/ReaderSettingsStore';
import { ReaderPageTurnAnimation } from '../core/reader/ReaderPageTurnAnimation';
import { ReaderThemeHelper, ReaderThemeItem } from '../utils/ReaderThemeHelper';
import { ReaderBackgroundDisplay, ReaderBackgroundDisplayStore } from '../utils/ReaderBackgroundDisplay';
import { ReaderBackgroundDisplayControl } from '../components/reader/ReaderBackgroundDisplayControl';
import { ReaderCustomThemeData, ReaderCustomThemeHelper, ReaderCustomThemeScheme } from '../utils/ReaderCustomThemeHelper';
import { ReaderBackgroundImageStore } from '../utils/ReaderBackgroundImageStore';
import { ImmersiveBackButton } from '../components/ImmersiveBackButton';
import { ReaderHeaderFooterSettings } from '../components/reader/ReaderLayoutSettings';
import { ReaderFontHelper, ReaderFontItem } from '../utils/ReaderFontHelper';
import { ReaderSystemFontHelper } from '../utils/ReaderSystemFontHelper';
import { ReaderFontBootstrap } from '../utils/ReaderFontBootstrap';
import { AdaptiveColorPicker } from '../components/AdaptiveColorPicker';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { EyeTurnController } from '../core/reader/EyeTurnController';
import { SmartControlKey } from '../utils/SmartControlKey';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import fs from '@ohos.file.fs';
import { HdsFeedback } from '../utils/HdsFeedback';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { TapZoneSettingsDialogContent } from '../components/TapZoneSettingsDialog';
import { ReaderAirSwipeGuideContent, ReaderAirSwipeSupport } from '../components/reader/ReaderAirSwipeGuide';
import { HexColor } from '../utils/HexColor';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PlaybackSpeed } from '../utils/PlaybackSpeed';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingNavRow, SettingRow, SettingScopeRow, SettingSwitchRow } from '../components/common/SettingRow';
import { PageTurnSoundSettingRows } from '../components/common/PageTurnSoundSettingRows';
import { ReaderInputKind, ReaderInputScopes } from '../utils/ReaderInputScopes';
import { WatchRemoteBridge, WatchRemoteStatus, WatchRemoteStatusKind } from '../utils/WatchRemoteBridge';
import { WATCH_TURN_AVAILABLE } from '../utils/WatchTurnFeature';
import { ReaderComicSettings, ReaderComicSettingsStore } from '../core/reader/ReaderComicSettings';
import { ReaderPdfSettingsStore } from '../core/book/pdf/ReaderPdfSettingsStore';
import { ScreenTimeoutStepper } from '../components/common/ScreenTimeoutStepper';
import { CloudAutoSync, CloudRemoteFont } from '../account/CloudAutoSync';
import { CloudFontMenu } from '../account/CloudFontMenu';
import { ReaderHaptics } from '../utils/ReaderHaptics';
import { ReaderPageTurnSound } from '../utils/ReaderPageTurnSound';
import { ReaderCommentCardSettings } from '../utils/ReaderCommentCardSettings';
import { ReaderCommentLine } from '../core/reader/ReaderCommentLine';
import { DeviceLayoutService } from '../account/DeviceLayoutService';
import { ReaderTypographyThemes, TypographyThemeOption } from '../utils/ReaderTypographyThemes';
import { PlatformInfo } from '../platform/PlatformInfo';
import { ThemedDialog } from '../utils/ThemedDialog';
import { ReaderReadingRuler } from '../utils/ReaderReadingRuler';
class ReaderCustomFontItem {
  familyName: string = '';
  filePath: string = '';
  sourceName: string = '';
}

class ReaderCustomFontData {
  fonts: ReaderCustomFontItem[] = [];
}

@Entry
@Component
struct SettingsPage {
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageProp('readerBackgroundDisplayRevision') readerBackgroundDisplayRevision: number = 0;
  @StorageLink('readerFontWeight') readerFontWeight: number = 400;
  @StorageLink('readerTypographyFollowsTheme') typographyFollowsTheme: boolean = true;
  @State typographyThemeName: string = '';
  @State typographyCopySources: TypographyThemeOption[] = [];
  /** 各设备排版页里有几台设备（含本机）；没有别的设备时为 0，不显示。 */
  @State deviceLayoutCount: number = 0;
  // 下拉选过一次后会停在所选主题上；每次选完换个键重建，让它回到“选择主题”。
  @State typographyCopyRevision: number = 0;
  @StorageLink('readerFontSize') readerFontSize: number = 20;
  @StorageLink('readerLetterSpacing') readerLetterSpacing: number = 0;
  @StorageLink('readerTextAlign') readerTextAlign: string = 'justify';
  @StorageLink('readerLineHeight') readerLineHeight: number = 12;
  @StorageLink('readerParagraphSpacing') readerParagraphSpacing: number = 0;
  @StorageLink('readerParagraphIndent') readerParagraphIndent: number = 2;
  @StorageLink('readerMarginLeft') readerMarginLeft: number = 18;
  @StorageLink('readerMarginRight') readerMarginRight: number = 18;
  @StorageLink('readerMarginTop') readerMarginTop: number = 18;
  @StorageLink('readerMarginBottom') readerMarginBottom: number = 18;
  @StorageLink('readerCommentBubbleSize') readerCommentBubbleSize: number = ReaderCommentBubbleSize.DEFAULT;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @State showNovelStyleEditor: boolean = false;
  @State fontPreviewSettings: ReaderSettings = new ReaderSettings();
  @State novelSettingsCollapsed: boolean = false;
  // 四个样式入口各开各的悬浮面板，面板里不再互相切换。
  @State novelSettingsGroup: number = 0;
  @State novelPreviewPageIndex: number = 0;
  // 面板高度跟随内容：内容不满时收矮，超出时在面板内滚动；0 表示还没量到。
  @State novelStyleContentHeight: number = 0;
  @State novelPanelHeaderHeight: number = 0;
  @State novelPanelFooterHeight: number = 0;
  // 阅读字体面板顶部固定的分段：自定义字体 / 正文字体 / 标题字体 / 正则字体。
  @State novelFontSection: number = READER_FONT_SECTION_BODY;
  @State novelViewportHeight: number = 0;
  @State novelViewportWidth: number = 0;
  private novelSettingsScroller: Scroller = new Scroller();
  private readonly novelSettingsGroupTitles: string[] = ['排版', '页眉页脚', '阅读字体', '阅读背景'];
  @State typographySettingIndex: number = 0;
  @State showTypographyValueInput: boolean = false;
  @State typographyValueDraft: string = '';
  @StorageLink('readerLightThemeIndex') readerLightThemeIndex: number = 0;
  @StorageLink('readerDarkThemeIndex') readerDarkThemeIndex: number = 0;
  @StorageLink('readerLightCustomThemeBackgroundColor') readerLightCustomThemeBackgroundColor: string = ReaderThemeHelper.LIGHT_CUSTOM_BACKGROUND_COLOR;
  @StorageLink('readerLightCustomThemeTextColor') readerLightCustomThemeTextColor: string = ReaderThemeHelper.LIGHT_CUSTOM_TEXT_COLOR;
  @StorageLink('readerDarkCustomThemeBackgroundColor') readerDarkCustomThemeBackgroundColor: string = ReaderThemeHelper.DARK_CUSTOM_BACKGROUND_COLOR;
  @StorageLink('readerDarkCustomThemeTextColor') readerDarkCustomThemeTextColor: string = ReaderThemeHelper.DARK_CUSTOM_TEXT_COLOR;
  @StorageLink('readerCustomThemesRaw') readerCustomThemesRaw: string = '';
  @StorageLink('readerFontFamily') readerFontFamily: string = '';
  @StorageLink('readerFontFilePath') readerFontFilePath: string = '';
  @StorageLink('readerFontSourceName') readerFontSourceName: string = '系统默认';
  @StorageLink('readerFontMode') readerFontMode: string = 'device';
  @StorageLink('readerSystemFontFamily') readerSystemFontFamily: string = '';
  @StorageLink('readerCustomFontsRaw') readerCustomFontsRaw: string = '';
  @StorageLink('cloudRemoteFontsRaw') cloudRemoteFontsRaw: string = '';
  private downloadingRemoteFont: boolean = false;
  @StorageLink('readerActiveFontFamily') readerActiveFontFamily: string = '';
  @StorageLink('readerFontRegistered') readerFontRegistered: boolean = false;
  @StorageLink('readerBodyFontMode') readerBodyFontMode: string = 'global';
  @StorageLink('readerBodyFontFamily') readerBodyFontFamily: string = '';
  @StorageLink('readerPageTurnMode') readerPageTurnMode: number = 1;
  @StorageLink('readerPageTurnAnimationType') readerPageTurnAnimationType: number = ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE;
  @StorageLink('readerPageTurnAnimationSplit') readerPageTurnAnimationSplit: boolean = false;
  @StorageLink('readerLandscapePageTurnAnimationType') readerLandscapePageTurnAnimationType: number = ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE;
  @StorageLink('readerLandscapeDoublePage') readerLandscapeDoublePage: boolean = false;
  // 漫画、PDF 的双翻页存在各自的设置里，这里只在第一层显示时读出来拼成“双翻页”那一行的类型位。
  @State comicDualPage: boolean = true;
  @State pdfDoublePage: boolean = false;
  private doublePageSerial: number = 0;
  @StorageLink('readerScreenOrientation') readerScreenOrientation: string =
    ReaderSettingsStore.SCREEN_ORIENTATION_SYSTEM;
  @StorageLink('readerTapZoneActions') readerTapZoneActions: string = '3,3,2,3,1,2,2,2,2';
  @StorageProp('readerVolumeTurnScope') readerVolumeTurnScope: number = 0;
  @StorageProp('readerSmartKeyTurnScope') readerSmartKeyTurnScope: number = 0;
  @StorageProp('readerSmartKeyTurnSupported') readerSmartKeyTurnSupported: boolean = false;
  @StorageProp('readerWatchTurnScope') readerWatchTurnScope: number = 0;
  @StorageProp('readerRulerOn') readerRulerOn: boolean = false;
  @State watchRemoteStatus: WatchRemoteStatus | null = null;
  private watchRemoteStatusSerial: number = 0;
  @StorageProp('audioBookAutoPlay') audioBookAutoPlay: boolean = true;
  @StorageProp('audioMixWithOthers') audioMixWithOthers: boolean = false;
  /** 有声书、段评只对网页解析的内容有意义，开关关闭时不显示。 */
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @StorageProp('ttsSpeed') ttsSpeed: number = 1;
  @StorageLink('readerLongPressSelectText') readerLongPressSelectText: boolean = true;
  @StorageLink('readerCommentCard') readerCommentCard: string = ReaderCommentCardSettings.DEFAULT;
  @StorageProp('readerCommentLine') readerCommentLine: string = ReaderCommentLine.DEFAULT;
  @StorageProp('readerCommentCardFont') readerCommentCardFont: string = '';
  @StorageProp('readerCommentOpen') readerCommentOpen: string = ReaderCommentCardSettings.OPEN_DEFAULT;
  /** 评论面板高度；拖动滑块时只改本地值，松手才保存。 */
  @StorageProp('readerCommentPanelHeight') readerCommentPanelHeight: number = ReaderCommentCardSettings.PANEL_DEFAULT;
  @StorageProp('readerCommentCardSize') readerCommentCardSize: number = ReaderCommentCardSettings.SIZE_DEFAULT;
  @StorageLink('readerScreenTimeoutMinutes') readerScreenTimeoutMinutes: number =
    ReaderSettingsStore.SCREEN_TIMEOUT_ALWAYS_ON;
  @StorageLink('readerExtendToStatusBar') readerExtendToStatusBar: boolean = false;
  @StorageProp('readerHideNavIndicator') readerHideNavIndicator: boolean = false;
  @StorageLink('readerHeaderEnabled') readerHeaderEnabled: boolean = false;
  @StorageLink('readerFooterEnabled') readerFooterEnabled: boolean = true;
  @StorageLink('readerInfoBarConfig') readerInfoBarConfig: string = '';
  @StorageLink('readerEyeTurnEnabled') readerEyeTurnEnabled: boolean = false;
  @StorageLink('readerEyeTurnPortraitCalibration') readerEyeTurnPortraitCalibration: string = '';
  @StorageLink('readerEyeTurnLandscapeCalibration') readerEyeTurnLandscapeCalibration: string = '';
  @StorageLink('readerEyeTurnPreviousEnabled') readerEyeTurnPreviousEnabled: boolean = false;
  @StorageLink('readerEyeTurnNextEnabled') readerEyeTurnNextEnabled: boolean = true;
  @StorageLink('readerEyeTurnPreviousDwellMs') readerEyeTurnPreviousDwellMs: number = 850;
  @StorageLink('readerEyeTurnNextDwellMs') readerEyeTurnNextDwellMs: number = 650;
  @StorageLink('readerEyeTurnModelEnabled') readerEyeTurnModelEnabled: boolean = false;
  @StorageLink('readerEyeTurnModelPortraitCalibration') readerEyeTurnModelPortraitCalibration: string = '';
  @StorageLink('readerEyeTurnModelLandscapeCalibration') readerEyeTurnModelLandscapeCalibration: string = '';
  @StorageLink('readerPreloadEnabled') readerPreloadEnabled: boolean = true;
  @StorageLink('readerAiProcessingIndicatorEnabled') readerAiProcessingIndicatorEnabled: boolean = true;
  @StorageLink('readerPreloadChapterCount') readerPreloadChapterCount: number = 1;
  @StorageLink('readerQuickBookmarkEnabled') readerQuickBookmarkEnabled: boolean = true;
  @StorageLink('readerFrontPageEnabled') readerFrontPageEnabled: boolean = true;
  @StorageLink('readerChapterEndCardEnabled') readerChapterEndEnabled: boolean = true;
  @StorageLink('readerEpubFileLayout') readerEpubFileLayout: boolean = true;
  @StorageLink('readerScrollTapTurn') readerScrollTapTurn: boolean = false;
  @StorageProp('readerPageTurnHapticsScope') readerPageTurnHapticsScope: number = 0;
  @StorageProp('readerPageTurnSoundScope') readerPageTurnSoundScope: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageLink('appLightButtonColor') appLightButtonColor: string = '#007DFF';
  @StorageLink('appDarkButtonColor') appDarkButtonColor: string = '#3F8CFF';
  @State customFonts: ReaderCustomFontItem[] = [];
  @State previewFontRenderVersion: number = 0;
  private tapZoneDialogSession: SystemDialogSession = new SystemDialogSession();
  private airSwipeGuideSession: SystemDialogSession = new SystemDialogSession();
  @State @Watch('onSystemDialogFlagChanged') showTapZoneSettings: boolean = false;
  @State customThemeNameDraft: string = '';
  private readerEyePermissionRequestSerial: number = 0;
  /** 本页已注册过的字体：文件路径 -> 注册得到的 fontFamily。 */
  private registeredFontFamilies: Map<string, string> = new Map();
  /** 第一层（空串）放阅读通用设置及小说、漫画、PDF 分类入口；SECTION_NOVEL 为小说子页。 */
  private section: string = '';
  private static readonly SECTION_NOVEL: string = 'novel';
  /** 设置搜索要求打开的样式面板分组，首次 onPageShow 时打开；-1 表示没有。 */
  private pendingStyleGroup: number = -1;

  // 设置和字体只在 onPageShow 里读：首次进入时它紧跟 aboutToAppear 执行，两处都读会把同样的活做两遍。
  aboutToAppear() {
    ReaderInputScopes.load(getContext(this));
    ReaderReadingRuler.load(getContext(this));
    const params = router.getParams() as Record<string, string> | undefined;
    this.section = params?.['section'] === SettingsPage.SECTION_NOVEL ? SettingsPage.SECTION_NOVEL : '';
    // 设置搜索直接打开小说样式面板的某一组（排版/页眉页脚/阅读字体/阅读背景）。
    const group = Number(params?.['group'] ?? '');
    if (this.isNovelSection() && params?.['group'] !== undefined && group >= 0 && group <= 3) {
      this.pendingStyleGroup = group;
      // 面板里的设置行在面板自己的滚动区里，先于 PageScaffold 登记。
      SettingsFocus.bindScroller(this.novelSettingsScroller);
    }
    SmartControlKey.detect();
  }

  isNovelSection(): boolean {
    return this.section === SettingsPage.SECTION_NOVEL;
  }

  onPageShow(): void {
    this.refreshSystemFontFamily();
    this.loadReaderSettings();
    if (this.isNovelSection()) this.refreshTypographyThemes();
    else {
      this.loadDoublePageScope();
      this.refreshWatchRemoteStatus();
    }
    this.reloadCustomFonts();
    this.syncBars();
    if (this.pendingStyleGroup >= 0) {
      const group = this.pendingStyleGroup;
      this.pendingStyleGroup = -1;
      this.openNovelStyleEditor(group);
    }
  }

  aboutToDisappear(): void {
    if (this.isNovelSection()) this.saveReaderLayoutSettings();
  }

  onBackPress(): boolean {
    if (this.showNovelStyleEditor) {
      if (this.novelSettingsCollapsed) {
        this.novelSettingsCollapsed = false;
      } else {
        this.closeNovelStyleEditor();
      }
      return true;
    }
    return false;
  }

  refreshSystemFontFamily(): string {
    const family = ReaderSystemFontHelper.applyToStorage(this.getUIContext());
    this.readerSystemFontFamily = family;
    return family;
  }

  async loadReaderSettings(): Promise<void> {
    try {
      const settings = await ReaderSettingsStore.load(getContext(this));
      ReaderSettingsStore.applyToStorage(settings);
      this.applyLoadedReaderSettings(settings);
      this.fontPreviewSettings = settings;
      this.registerSelectedReaderFont(settings);
      this.syncBars();
    } catch (e) {
      console.warn('读取阅读设置失败:', e);
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.isNovelSection() && this.showNovelStyleEditor) {
        this.novelPreviewScreen()
      } else {
        PageScaffold({ title: this.isNovelSection() ? '小说设置' : '阅读与收听', bottomInset: 0, content: () => {
          if (this.isNovelSection()) {
            this.novelContent()
          } else {
            this.pageContent()
          }
        } })
      }

    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_previous: Area, current: Area) => {
      const nextWidth = Number(current.width);
      if (nextWidth > 0 && Math.abs(nextWidth - this.novelViewportWidth) >= 1) {
        this.novelViewportWidth = nextWidth;
      }
      const nextHeight = Number(current.height);
      if (nextHeight > 0 && Math.abs(nextHeight - this.novelViewportHeight) >= 1) {
        this.novelViewportHeight = nextHeight;
      }
    })
  }

  previewLayoutSettings(): ReaderSettings {
    const settings = JSON.parse(JSON.stringify(this.fontPreviewSettings)) as ReaderSettings;
    settings.fontSize = this.readerFontSize;
    settings.fontWeight = this.readerFontWeight;
    settings.letterSpacing = this.readerLetterSpacing;
    settings.textAlign = this.readerTextAlign;
    settings.lineHeight = this.readerLineHeight;
    settings.paragraphSpacing = this.readerParagraphSpacing;
    settings.paragraphIndent = this.readerParagraphIndent;
    settings.marginLeft = this.readerMarginLeft;
    settings.marginRight = this.readerMarginRight;
    settings.marginTop = this.readerMarginTop;
    settings.marginBottom = this.readerMarginBottom;
    settings.commentBubbleSize = this.readerCommentBubbleSize;
    settings.readerHeaderEnabled = this.readerHeaderEnabled;
    settings.readerFooterEnabled = this.readerFooterEnabled;
    settings.readerInfoBarConfig = this.readerInfoBarConfig;
    settings.extendToStatusBar = this.readerExtendToStatusBar;
    return settings;
  }

  novelPanelTop(): number {
    const height = this.novelViewportHeight || 760;
    return Math.max(0, (height - this.novelPanelHeight()) / 2);
  }

  novelPanelHeight(): number {
    const height = this.novelViewportHeight || 760;
    // 上下使用相同的安全留白，让面板在整张阅读页内居中，同时避开系统栏。
    const edgeInset = Math.max(this.statusBarHeight, this.navBarHeight) + AppSpacing.LG;
    const available = Math.max(0, height - edgeInset * 2);
    const maxHeight = Math.min(640, Math.max(260, height * 0.68), available);
    // 阅读字体在面板里切分段，固定用最大高度，免得每切一次面板忽高忽低。
    if (this.novelStyleContentHeight <= 0 || this.novelSettingsGroup === 2) return maxHeight;
    const fitted = this.novelPanelHeaderHeight + this.novelStyleContentHeight + this.novelPanelFooterHeight;
    return Math.min(maxHeight, Math.max(Math.min(200, maxHeight), Math.ceil(fitted)));
  }

  novelPanelWidth(): number {
    return Math.max(1, (this.novelViewportWidth || 360) - AppSpacing.LG * 2);
  }

  @Builder
  novelPreviewScreen() {
    ReaderSettingsPreview({ settings: this.previewLayoutSettings(), readerTheme: this.currentReaderTheme(),
      bodyFamily: this.getPreviewBodyFontFamily(), globalFamily: this.getPreviewFontFamily(),
      systemFamily: this.readerSystemFontFamily, darkMode: this.isDarkHexColor(this.previewBackgroundColor()),
      resolveCustomFamily: (family: string): string => this.resolvePreviewCustomFontFamily(family),
      previewPageIndex: this.novelPreviewPageIndex,
      allowPageSwipe: this.novelSettingsCollapsed,
      onPageSelected: (index: number) => { this.novelPreviewPageIndex = index; },
      revision: this.themeRevision + this.previewFontRenderVersion })

    if (this.novelSettingsCollapsed) {
      Row() {
        if (ReaderTitleStyleCodec.decode(this.fontPreviewSettings.titleStyleRaw).singlePage) {
          this.novelPreviewNavigation()
        }
        ImmersiveHeaderAction({ label: '调整样式 ↓', tint: this.accentColor(),
          onTap: () => { this.novelSettingsCollapsed = false; } })
          .id('novel_settings_restore')
      }
      .width('100%')
      .justifyContent(ReaderTitleStyleCodec.decode(this.fontPreviewSettings.titleStyleRaw).singlePage ?
        FlexAlign.SpaceBetween : FlexAlign.End)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
      .margin({ top: this.novelPanelTop() })
    }
    Stack({ alignContent: Alignment.TopStart }) {
      ReaderMaterialPanel({ panelWidth: this.novelPanelWidth(), panelHeight: this.novelPanelHeight(),
      cornerRadius: ThemeRuntime.cardRadius(), darkMode: this.appDarkMode, fallbackColor: this.cardColor() }) {
      Column() {
        Column() {
          Row({ space: AppSpacing.SM }) {
            ImmersiveBackButton({ darkMode: this.appDarkMode, iconColor: this.primaryTextColor(),
              accessibilityLabel: '返回小说设置', buttonSize: 32, containerWidth: 36, containerHeight: 40,
              startInset: 0, compactLayout: true, onBack: () => { this.closeNovelStyleEditor(); } })
            Text(this.novelSettingsGroupTitles[this.novelSettingsGroup] ?? '阅读样式')
              .fontSize(AppFontSize.SUBTITLE)
              .fontColor(this.primaryTextColor())
              .layoutWeight(1)
            ImmersiveHeaderAction({ label: '查看整页 ↑', tint: this.accentColor(), onTap: () => {
              this.applyTypographyValueInput();
              this.novelSettingsCollapsed = true;
            } })
              .id('novel_settings_collapse')
          }
          .width('100%')
          .padding({ left: AppSpacing.SM, right: AppSpacing.MD, top: AppSpacing.SM, bottom: AppSpacing.XS })
          if (this.novelSettingsGroup === 2) {
            Row() {
              MaterialSegmentTabs({ labels: READER_FONT_SECTION_LABELS, selectedIndex: this.novelFontSection,
                tabsWidth: this.novelPanelWidth() - 24, idPrefix: 'novel_font_section',
                onSelect: (index: number) => {
                  this.novelFontSection = index;
                  this.novelSettingsScroller.scrollTo({ xOffset: 0, yOffset: 0 });
                } })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: AppSpacing.XS, bottom: AppSpacing.SM })
          }
        }
        .width('100%')
        .onAreaChange((_previous: Area, current: Area) => {
          this.novelPanelHeaderHeight = Number(current.height);
        })
        Scroll(this.novelSettingsScroller) {
          Column() {
            this.novelStyleContent()
          }
          .width('100%')
          .padding({ bottom: AppSpacing.LG })
          .onAreaChange((_previous: Area, current: Area) => {
            const next = Number(current.height);
            if (Math.abs(next - this.novelStyleContentHeight) >= 1) this.novelStyleContentHeight = next;
          })
        }
        .id('novel_settings_scroll')
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        Text('框内滑动调整 · 实时预览')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('100%')
          .padding({ left: AppSpacing.XL, top: AppSpacing.SM, bottom: AppSpacing.SM })
          .onAreaChange((_previous: Area, current: Area) => {
            this.novelPanelFooterHeight = Number(current.height);
          })
      }
      .width('100%')
      .height('100%')
    }
    }
    .id('novel_settings_panel')
    .width(this.novelPanelWidth())
    .height(this.novelPanelHeight())
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: this.novelPanelTop() })
    .visibility(this.novelSettingsCollapsed ? Visibility.None : Visibility.Visible)
  }

  @Builder
  novelPreviewNavigation() {
    ReaderSettingsPreviewNavigation({ selectedIndex: this.novelPreviewPageIndex, darkMode: this.appDarkMode,
      navigationWidth: Math.min(180, this.novelPanelWidth() - 140),
      onSelect: (index: number) => { this.novelPreviewPageIndex = index; } })
  }

  setNovelTypography(field: number, currentValue: number, persist: boolean = true): void {
    const next = ReaderTypographyField.clamp(field, currentValue);
    switch (field) {
      case ReaderTypographyField.FONT_WEIGHT: this.readerFontWeight = next; break;
      case ReaderTypographyField.LETTER_SPACING: this.readerLetterSpacing = next; break;
      case ReaderTypographyField.LINE_HEIGHT: this.readerLineHeight = next; break;
      case ReaderTypographyField.PARAGRAPH_SPACING: this.readerParagraphSpacing = next; break;
      case ReaderTypographyField.MARGIN_LEFT: this.readerMarginLeft = next; break;
      case ReaderTypographyField.MARGIN_RIGHT: this.readerMarginRight = next; break;
      case ReaderTypographyField.MARGIN_TOP: this.readerMarginTop = next; break;
      case ReaderTypographyField.MARGIN_BOTTOM: this.readerMarginBottom = next; break;
      case ReaderTypographyField.COMMENT_BUBBLE_SIZE: this.readerCommentBubbleSize = next; break;
      default: this.readerFontSize = next;
    }
    if (persist) this.saveReaderLayoutSettings();
  }

  @Builder
  novelTypographySlider(label: string, field: number) {
    Column({ space: AppSpacing.XS }) {
      Row() {
        Text(label).fontSize(AppFontSize.BODY).fontColor(this.primaryTextColor()).layoutWeight(1)
        if (this.showTypographyValueInput && this.typographySettingIndex === field) {
          TextInput({ text: this.typographyValueDraft, placeholder: `${this.currentTypographySettingValue(field)}` })
            .id(`novel_typography_input_${field}`)
            .defaultFocus(true)
            .type(InputType.Number)
            .enterKeyType(EnterKeyType.Done)
            .width(64)
            .height(32)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.primaryTextColor())
            .backgroundColor(this.inputColor())
            .onChange((text: string) => { this.typographyValueDraft = text.replace(/[^0-9]/g, '').substring(0, 3); })
            .onSubmit(() => { this.applyTypographyValueInput(); })
            .onBlur(() => { this.applyTypographyValueInput(); })
        } else {
          Button(`${this.currentTypographySettingValue(field)}`)
            .height(32)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.accentColor())
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.applyTypographyValueInput();
              this.typographySettingIndex = field;
              this.openTypographyValueInput();
            })
            .accessibilityText(`输入${label}`)
        }
      }
      .width('100%')
      Row({ space: AppSpacing.SM }) {
        this.settingsSliderStepButton($r('sys.symbol.minus'), `减小${label}`,
          this.currentTypographySettingValue(field) > ReaderTypographyField.min(field), () => {
            this.applyTypographyValueInput();
            this.setNovelTypography(field, this.currentTypographySettingValue(field) - ReaderTypographyField.step(field));
          })
        Slider({ value: this.currentTypographySettingValue(field), min: ReaderTypographyField.min(field),
          max: ReaderTypographyField.max(field), step: ReaderTypographyField.step(field) })
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .id(`novel_typography_slider_${field}`)
          .layoutWeight(1)
          .selectedColor(this.accentColor())
          .blockColor(this.accentColor())
          .showTips(true)
          // 只能拖动滑块调整，点到条上不跳值，防止在面板里上下滑动时误触。
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .accessibilityText(label)
          .onChange((currentValue: number, mode: SliderChangeMode) => {
            this.setNovelTypography(field, currentValue, mode === SliderChangeMode.End || mode === SliderChangeMode.Click);
          })
        this.settingsSliderStepButton($r('sys.symbol.plus'), `增加${label}`,
          this.currentTypographySettingValue(field) < ReaderTypographyField.max(field), () => {
            this.applyTypographyValueInput();
            this.setNovelTypography(field, this.currentTypographySettingValue(field) + ReaderTypographyField.step(field));
          })
      }
      .width('100%')
      if (field === ReaderTypographyField.FONT_WEIGHT) {
        Text(ReaderFontWeight.HELP).fontSize(AppFontSize.CAPTION).fontColor(this.subTextColor()).width('100%')
      }
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: AppSpacing.SM })
    .border({ width: { bottom: 0.5 }, color: this.settingsDividerColor() })
  }

  /** 第一层「阅读与收听」：小说、漫画、PDF、有声书、朗读各自的入口，以及阅读器通用的操作和其他设置。 */
  @Builder
  pageContent() {
    this.sectionTitle('内容')
    Column() {
      SettingNavRow({
        title: '小说',
        description: '排版、背景、翻页',
        icon: $r('sys.symbol.book_pages'),
        onTap: () => {
          router.pushUrl({ url: 'pages/Settings', params: { section: SettingsPage.SECTION_NOVEL } });
        }
      })
      SettingNavRow({
        title: '漫画',
        description: '阅读方式、画面、AI 超分/着色/翻译',
        icon: $r('sys.symbol.picture'),
        onTap: () => {
          router.pushUrl({ url: 'pages/ComicSettings' });
        }
      })
      SettingNavRow({
        title: 'PDF',
        description: '连续滚动、单双页、页面适配、AI 超分',
        icon: $r('sys.symbol.doc_text'),
        onTap: () => {
          router.pushUrl({ url: 'pages/PdfSettings' });
        }
      })
      if (this.webParseEnabled) {
        SettingNavRow({
          title: '有声书',
          description: '自动播放、边听边下、离线下载',
          value: this.audioBookAutoPlay ? '自动播放' : '手动播放',
          icon: $r('sys.symbol.earphone'),
          onTap: () => {
            router.pushUrl({ url: 'pages/AudioBookSettings' });
          }
        })
      }
      SettingNavRow({
        title: '朗读',
        description: '音色、倍速、MiMo 朗读、在线朗读字数',
        value: `${PlaybackSpeed.label(this.ttsSpeed)}×`,
        icon: $r('sys.symbol.speaker_wave_3'),
        showDivider: false,
        onTap: () => {
          router.pushUrl({ url: 'pages/TtsSettings' });
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('收听')
    Column() {
      SettingSwitchRow({
        title: '与其他应用同时播放',
        description: '和其他声音互不打断，来电时仍暂停',
        isOn: this.audioMixWithOthers,
        showDivider: false,
        onChange: (value: boolean) => {
          AudioBookSettingsStore.saveMixWithOthers(getContext(this), value)
            .catch((error: Error) => console.warn('保存同时播放失败:', error));
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('阅读通用')
    Column() {
      this.tapZoneSettingItem()
      SettingSwitchRow({
        title: '滚动阅读时点击翻屏',
        description: '按点击区域动作上下翻一屏；关闭时点击正文只呼出菜单',
        isOn: this.readerScrollTapTurn,
        onChange: (value: boolean) => {
          this.setReaderScrollTapTurn(value);
        }
      })
      this.selectItem('屏幕方向', '阅读时的屏幕方向',
        this.screenOrientationOptions(), this.screenOrientationSelectedIndex(), (index: number) => {
          this.setReaderScreenOrientationByIndex(index);
        }, 'settings_screen_orientation_select')
      SettingRow({ title: '亮屏时间设置', description: '无操作达到所选分钟数后恢复系统息屏，0 为常亮' }) {
        ScreenTimeoutStepper({
          minutes: this.readerScreenTimeoutMinutes,
          textColor: this.primaryTextColor(),
          subTextColor: this.subTextColor(),
          inputColor: this.inputColor(),
          darkMode: this.appDarkMode,
          controlId: 'settings_screen_timeout_stepper',
          onChange: (minutes: number): void => this.setReaderScreenTimeoutMinutes(minutes)
        })
      }
      SettingScopeRow({
        title: '双翻页',
        description: '宽屏下并排显示两页；条漫与滚动阅读不生效',
        scope: this.doublePageScope(),
        labels: ReaderInputKind.LABELS,
        values: ReaderInputKind.VALUES,
        onToggle: (kind: number, on: boolean): void => this.toggleDoublePage(kind, on)
      })
      SettingScopeRow({
        title: '音量键翻页',
        description: '音量上/下键翻到上一页/下一页，条漫为翻一屏',
        scope: this.readerVolumeTurnScope,
        labels: ReaderInputKind.LABELS,
        values: ReaderInputKind.VALUES,
        onToggle: (kind: number, on: boolean): void => {
          this.toggleReaderInputScope(ReaderInputScopes.KEY_VOLUME_TURN, kind, on);
        }
      })
      if (this.readerSmartKeyTurnSupported) {
        SettingScopeRow({
          title: '智控键翻页',
          description: '智控键上滑/下滑翻到上一页/下一页，条漫为翻一屏',
          scope: this.readerSmartKeyTurnScope,
          labels: ReaderInputKind.LABELS,
          values: ReaderInputKind.VALUES,
          onToggle: (kind: number, on: boolean): void => {
            this.toggleReaderInputScope(ReaderInputScopes.KEY_SMART_KEY_TURN, kind, on);
          }
        })
      }
      if (ReaderAirSwipeSupport.available()) {
        this.airSwipeGuideItem()
      }
      if (WATCH_TURN_AVAILABLE) {
        SettingScopeRow({
          title: '手表翻页',
          description: '在手表上点屏幕或转表冠翻页',
          scope: this.readerWatchTurnScope,
          labels: ReaderInputKind.LABELS,
          values: ReaderInputKind.VALUES,
          showDivider: this.readerWatchTurnScope === 0,
          onToggle: (kind: number, on: boolean): void => this.toggleWatchTurn(kind, on)
        })
        if (this.readerWatchTurnScope !== 0) {
          this.watchRemoteStatusRow()
        }
      }
      SettingScopeRow({
        title: '翻页震感',
        description: '点击、滑动或按键翻页时轻震一下，翻到新章节时稍重',
        scope: this.readerPageTurnHapticsScope,
        labels: ReaderInputKind.LABELS,
        values: ReaderInputKind.VALUES,
        onToggle: (kind: number, on: boolean): void => {
          ReaderHaptics.toggle(getContext(this), kind, on).catch((e: Error) => {
            console.error('保存翻页震感设置失败:', e);
          });
        }
      })
      SettingScopeRow({
        title: '翻页音效',
        description: '翻页时放一声翻书声，翻到新章节换成连翻声',
        scope: this.readerPageTurnSoundScope,
        labels: ReaderInputKind.LABELS,
        values: ReaderInputKind.VALUES,
        onToggle: (kind: number, on: boolean): void => {
          ReaderPageTurnSound.toggle(getContext(this), kind, on).catch((e: Error) => {
            console.error('保存翻页音效设置失败:', e);
          });
        }
      })
      if (this.readerPageTurnSoundScope !== 0) {
        PageTurnSoundSettingRows()
      }
      SettingSwitchRow({
        title: '隐藏底部小白条',
        description: '阅读时收起底部导航条，呼出菜单时恢复',
        isOn: this.readerHideNavIndicator,
        showDivider: false,
        onChange: (value: boolean) => {
          ReaderNavIndicatorStore.save(getContext(this), value)
            .catch((error: Error) => console.error('保存隐藏底部小白条设置失败:', error));
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    // 提前缓存章节在“我的 › 数据与存储 › 存储空间”，和缓存占用放在一起。
    this.sectionTitle('提示')
    Column() {
      SettingSwitchRow({
        title: 'AI处理标识',
        description: '显示插图、漫画和 PDF 的 AI 处理与超分提示',
        isOn: this.readerAiProcessingIndicatorEnabled,
        showDivider: false,
        onChange: (enabled: boolean): void => this.setReaderAiProcessingIndicatorEnabled(enabled)
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG, bottom: AppSpacing.XXL })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  /** 与阅读外观无关的设置仍使用原页面及原保存逻辑。 */
  @Builder
  novelContent() {
    this.sectionTitle('阅读样式')
    Column() {
      SettingNavRow({ title: '排版', description: '字号、间距、边距、气泡大小',
        onTap: () => { this.openNovelStyleEditor(0); } })
      SettingNavRow({ title: '页眉页脚', description: '内容、颜色、位置与进度条',
        onTap: () => { this.openNovelStyleEditor(1); } })
      SettingNavRow({ title: '阅读字体', description: '正文、标题、正则样式',
        onTap: () => { this.openNovelStyleEditor(2); } })
      SettingNavRow({ title: '阅读背景', description: '主题、背景图片、文字颜色', showDivider: false,
        onTap: () => { this.openNovelStyleEditor(3); } })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
    this.typographyThemeSection()
    this.sectionTitle('替换净化')
    Column() {
      this.readerReplaceRulesEntryItem()
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
    this.sectionTitle('操作')
    Column() {
      SettingSwitchRow({
        title: '长按选中文字',
        description: '关闭后长按正文不选中文字，也不弹出操作选项',
        isOn: this.readerLongPressSelectText,
        showDivider: false,
        onChange: (checked: boolean): void => {
          this.readerLongPressSelectText = checked;
          this.saveReaderInteractionSettings();
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    if (this.webParseEnabled) {
      this.sectionTitle('段评')
      Column() {
        this.selectItem('段评样式', '段落评论的入口：段末的条数气泡，或在文字下画线；不显示时热评卡片仍可点开',
          this.commentCardOptions(ReaderCommentCardSettings.ENTRY_LABELS),
          Math.max(0, ReaderCommentCardSettings.ENTRY_MODES.indexOf(
            ReaderCommentCardSettings.entry(this.readerCommentCard))), (index: number) => {
            this.setReaderCommentEntry(ReaderCommentCardSettings.ENTRY_MODES[index] ?? ReaderCommentCardSettings.ENTRY_BUBBLE);
          }, 'settings_comment_entry_select')
        if (ReaderCommentCardSettings.entry(this.readerCommentCard) === ReaderCommentCardSettings.ENTRY_LINE) {
          this.selectItem('画哪些段', '热门是每章评论最多的约四分之一；较多是 5 条以上',
            this.commentCardOptions(ReaderCommentLine.TIER_LABELS),
            Math.max(0, ReaderCommentLine.TIERS.indexOf(ReaderCommentLine.decode(this.readerCommentLine).tier)),
            (index: number) => {
              this.setReaderCommentLineTier(ReaderCommentLine.TIERS[index] ?? 'hot');
            }, 'settings_comment_line_tier_select')
        }
        this.selectItem('热评卡片', '段评热评显示在段落下方；关闭后热评只算作段评入口',
          this.commentCardOptions(ReaderCommentCardSettings.STYLE_LABELS),
          ReaderCommentCardSettings.style(this.readerCommentCard), (index: number) => {
            this.setReaderCommentCard(index, -1, -1, -1);
          }, 'settings_comment_card_style_select')
        if (ReaderCommentCardSettings.style(this.readerCommentCard) !== ReaderCommentCardSettings.STYLE_OFF) {
          this.selectItem('每页最多', '只限段评热评，书源自带的热评卡总会显示',
            this.commentCardOptions(ReaderCommentCardSettings.MAX_LABELS),
            Math.max(0, ReaderCommentCardSettings.MAX_VALUES.indexOf(
              ReaderCommentCardSettings.maxPerPage(this.readerCommentCard))), (index: number) => {
              this.setReaderCommentCard(-1, ReaderCommentCardSettings.MAX_VALUES[index] ?? -1, -1, -1);
            }, 'settings_comment_card_max_select')
          this.selectItem('卡片行数', '热评超出时末尾显示省略号',
            this.commentCardOptions(ReaderCommentCardSettings.LINE_LABELS),
            ReaderCommentCardSettings.lines(this.readerCommentCard) - 1, (index: number) => {
              this.setReaderCommentCard(-1, -1, index + 1, -1);
            }, 'settings_comment_card_lines_select')
        }
        if (ReaderCommentCardSettings.style(this.readerCommentCard) !== ReaderCommentCardSettings.STYLE_OFF ||
          ReaderCommentCardSettings.chapter(this.readerCommentCard) === ReaderCommentCardSettings.CHAPTER_CARD) {
          this.commentCardFontItem()
          this.commentCardSizeItem()
        }
        this.selectItem('本章说', '章末的本章评论入口；选卡片时显示为整宽卡片',
          this.commentCardOptions(ReaderCommentCardSettings.CHAPTER_LABELS),
          ReaderCommentCardSettings.chapter(this.readerCommentCard), (index: number) => {
            this.setReaderCommentCard(-1, -1, -1, index);
          }, 'settings_comment_chapter_select')
        this.selectItem('评论打开方式', '整屏卡片：上面是原文，下面一条评论一张卡；半屏面板：从底部升起书源的网页',
          this.commentCardOptions(ReaderCommentCardSettings.OPEN_LABELS), this.readerCommentOpensFull() ? 0 : 1,
          (index: number) => {
            this.setReaderCommentOpen(index === 0);
          }, 'settings_comment_open_select', !this.readerCommentOpensFull())
        if (!this.readerCommentOpensFull()) {
          this.commentPanelHeightItem()
        }
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.cardColor())
    }

    this.sectionTitle('翻页')
    Column() {
      this.selectItem('翻页方式', '上下滑动、横向滑动或滚动阅读',
        this.pageTurnModeOptions(), this.pageTurnModeSelectedIndex(), (index: number) => {
          this.setReaderPageTurnMode(this.pageTurnModeByIndex(index));
        }, 'settings_page_turn_mode_select')
      if (this.readerPageTurnMode === 2) {
        this.selectItem('翻页动画', '翻页时的切换效果',
          this.pageTurnAnimationOptions(), this.pageTurnAnimationSelectedIndex(), (index: number) => {
            this.setReaderPageTurnAnimationType(index);
          }, 'settings_page_turn_animation_select_horizontal')
      } else if (this.readerPageTurnMode === 0) {
        this.selectItem('翻页动画', '翻页时的切换效果',
          this.pageTurnAnimationOptions(), this.pageTurnAnimationSelectedIndex(), (index: number) => {
            this.setReaderPageTurnAnimationType(index);
          }, 'settings_page_turn_animation_select_vertical')
      }
      if (this.readerPageTurnMode === 2 || this.readerPageTurnMode === 0) {
        if (this.readerPageTurnAnimationSplit) {
          this.selectItem('横屏/展开翻页动画', '横屏或折叠屏展开时的切换效果；上一项用于竖屏',
            this.pageTurnAnimationOptions(), this.pageTurnAnimationSelectedIndex(this.readerLandscapePageTurnAnimationType),
            (index: number) => {
              this.setReaderLandscapePageTurnAnimationType(index);
            }, 'settings_page_turn_animation_select_landscape')
        }
        SettingSwitchRow({
          title: '横竖屏分开设置',
          description: '打开后横屏单独选翻页动画，翻页方式仍然共用',
          isOn: this.readerPageTurnAnimationSplit,
          onChange: (value: boolean) => {
            this.setReaderPageTurnAnimationSplit(value);
          }
        })
      }
      SettingSwitchRow({
        title: '书封扉页',
        description: '第一章前加一页封面、书名和简介',
        isOn: this.readerFrontPageEnabled,
        onChange: (value: boolean) => {
          this.setReaderFrontPageEnabled(value);
        }
      })
      SettingSwitchRow({
        title: '章末卡片',
        description: '章末留白处显示本章字数、今日已读和下一章',
        isOn: this.readerChapterEndEnabled,
        onChange: (value: boolean) => {
          this.setReaderChapterEndEnabled(value);
        }
      })
      SettingSwitchRow({
        title: '阅读尺',
        description: '突出正在读的几行，点翻页先挪尺、到底再翻页',
        isOn: this.readerRulerOn,
        onChange: (value: boolean) => {
          ReaderReadingRuler.setOn(value);
        }
      })
      SettingSwitchRow({
        title: '快速添加书签',
        description: '下拉正文添加或删除当前页书签',
        isOn: this.readerQuickBookmarkEnabled,
        onChange: (value: boolean) => {
          this.setReaderQuickBookmarkEnabled(value);
        }
      })
      // 安卓首版不带眼动翻页。
      if (!PlatformInfo.ANDROID) {
        SettingSwitchRow({
          title: '眼动翻页（beta）',
          description: '向上看即翻页；摄像头图像仅在本机处理',
          isOn: this.readerEyeTurnEnabled,
          showDivider: this.readerEyeTurnEnabled,
          onChange: (value: boolean) => {
            this.setReaderEyeTurnEnabled(value);
          }
        })
        if (this.readerEyeTurnEnabled) {
          SettingSwitchRow({
            title: '新版识别模型（beta）',
            description: '暗光、戴眼镜也稳；看向屏幕上沿以外翻页，略耗电',
            isOn: this.readerEyeTurnModelEnabled,
            showDivider: true,
            onChange: (value: boolean) => {
              this.setReaderEyeTurnModelEnabled(value);
            }
          })
          this.eyeTurnCalibrationStatusItem()
        }
      }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  /** 样式控件共享同一个固定尺寸的阅读预览，滚动只发生在悬浮框内。 */
  @Builder
  novelStyleContent() {
    if (this.novelSettingsGroup === 0) {
      this.sectionTitle('排版')
      Column() {
        ForEach(ReaderTypographyField.LABELS, (label: string, field: number) => {
          this.novelTypographySlider(label, field)
        }, (label: string) => label)
        this.selectItem('段首缩进', '正文每段首行的缩进字符数',
          this.readerParagraphIndentOptions(), this.readerParagraphIndent, (index: number) => {
            this.readerParagraphIndent = index;
            this.saveReaderLayoutSettings();
          }, 'settings_reader_paragraph_indent_select')
        this.selectItem('正文对齐方式', '正文段落的水平对齐',
          this.readerTextAlignOptions(), this.readerTextAlignSelectedIndex(), (index: number) => {
            this.setReaderTextAlignByIndex(index);
          }, 'settings_reader_text_align_select')
        SettingSwitchRow({
          title: '正文扩展至状态栏',
          description: '隐藏状态栏，正文延伸到屏幕顶部',
          isOn: this.readerExtendToStatusBar,
          showDivider: false,
          onChange: (value: boolean) => {
            this.setReaderExtendToStatusBar(value);
          }
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.showNovelStyleEditor ? Color.Transparent : this.cardColor())
    } else if (this.novelSettingsGroup === 1) {
      this.readerHeaderFooterSettingsPanel()
    } else if (this.novelSettingsGroup === 2) {
      ReaderFontSettingsEditor({ embedded: true, fontSection: this.novelFontSection,
        onStylePreviewChanged: (settings: ReaderSettings) => {
          this.fontPreviewSettings = settings;
          this.readerFontSize = settings.fontSize;
          this.readerFontWeight = settings.fontWeight;
        } })
    } else {
      this.sectionTitle('阅读背景')
      Column() {
        this.readerThemePanel()
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.showNovelStyleEditor ? Color.Transparent : this.cardColor())
    }
  }

  openNovelStyleEditor(group: number): void {
    this.novelSettingsGroup = group;
    this.novelStyleContentHeight = 0;
    this.novelSettingsCollapsed = false;
    this.showNovelStyleEditor = true;
    this.syncBars();
  }

  closeNovelStyleEditor(): void {
    this.applyTypographyValueInput();
    this.saveReaderLayoutSettings();
    this.showNovelStyleEditor = false;
    this.syncBars();
  }

  async reloadCustomFonts(): Promise<void> {
    this.loadCustomFonts();
    this.migrateCurrentCustomFont();
    this.syncFontModeFromCurrent();
    try {
      await this.scanCustomFontDir();
    } catch (e) {
      console.warn('扫描自定义字体失败:', e);
    }
    this.syncSelectedCustomFont();
    this.registerCustomFonts();
  }

  loadCustomFonts(): void {
    const raw = (this.readerCustomFontsRaw || '').trim();
    if (!raw) {
      this.customFonts = [];
      return;
    }
    try {
      const parsed = JSON.parse(raw) as ReaderCustomFontData | ReaderCustomFontItem[];
      const source = Array.isArray(parsed) ? parsed as ReaderCustomFontItem[] : ((parsed as ReaderCustomFontData).fonts || []);
      this.customFonts = this.cleanCustomFonts(source);
    } catch (e) {
      this.customFonts = [];
    }
  }

  saveCustomFonts(fonts?: ReaderCustomFontItem[]): void {
    const data = new ReaderCustomFontData();
    data.fonts = this.cleanCustomFonts(fonts ?? this.customFonts);
    this.customFonts = data.fonts;
    this.readerCustomFontsRaw = JSON.stringify(data);
    this.saveFontSettings();
  }

  cleanCustomFonts(source: ReaderCustomFontItem[]): ReaderCustomFontItem[] {
    const result: ReaderCustomFontItem[] = [];
    for (const item of source) {
      if (!item || !item.filePath || !this.fontFileExists(item.filePath)) {
        continue;
      }
      const fontItem = new ReaderCustomFontItem();
      fontItem.filePath = (item.filePath || '').trim();
      fontItem.sourceName = (item.sourceName || '').trim() || this.fileNameFromUri(fontItem.filePath);
      fontItem.familyName = this.normalizedFontFamily(fontItem.filePath);
      if (fontItem.familyName && fontItem.filePath && !this.hasCustomFont(result, fontItem.familyName, fontItem.filePath)) {
        result.push(fontItem);
      }
    }
    return result;
  }

  migrateCurrentCustomFont(): void {
    if (!this.readerFontFamily || !this.readerFontFilePath || !this.fontFileExists(this.readerFontFilePath)) {
      return;
    }
    const item = new ReaderCustomFontItem();
    item.familyName = this.readerFontFamily;
    item.filePath = this.readerFontFilePath;
    item.sourceName = this.readerFontSourceName || this.fileNameFromUri(this.readerFontFilePath);
    if (!this.hasCustomFont(this.customFonts, item.familyName, item.filePath)) {
      const next = this.customFonts.slice();
      next.push(item);
      this.saveCustomFonts(next);
    }
  }

  syncFontModeFromCurrent(): void {
    if (this.readerFontFilePath) {
      if (this.fontFileExists(this.readerFontFilePath)) {
        this.readerFontMode = 'custom';
        return;
      }
      this.readerFontFamily = '';
      this.readerFontFilePath = '';
      this.readerFontSourceName = '系统默认';
    }
    // 没有自定义字体时，只有明确选过跟随主题的才保留，其余回到默认的跟随系统。
    if (this.readerFontMode !== ReaderFontBootstrap.FONT_MODE_THEME ||
      this.readerFontSourceName !== ReaderSettingsStore.FONT_SOURCE_NAME_THEME) {
      this.readerFontMode = ReaderFontBootstrap.FONT_MODE_DEVICE;
    }
    this.refreshSystemFontFamily();
    if (this.readerFontFamily) {
      this.readerFontFamily = '';
      this.readerFontSourceName = '系统默认';
    }
  }

  async scanCustomFontDir(): Promise<void> {
    const dir = `${getContext(this).filesDir}/reader_fonts`;
    let names: string[] = [];
    try {
      names = await fs.listFile(dir);
    } catch (e) {
      return;
    }
    names.sort();
    const next = this.customFonts.slice();
    let changed = false;
    for (const name of names) {
      if (!this.isFontFile(name)) {
        continue;
      }
      const migratedName = this.ensureAsciiStoredFontName(dir, name);
      const filePath = `${dir}/${migratedName}`;
      const familyName = this.familyNameForPath(filePath);
      const existingIndex = this.findCustomFontIndexByFilePath(next, filePath);
      if (familyName && existingIndex >= 0 && next[existingIndex].familyName !== familyName) {
        next[existingIndex].familyName = familyName;
        if (this.readerFontFilePath === filePath) {
          this.readerFontFamily = familyName;
        }
        changed = true;
      } else if (familyName && !this.hasCustomFont(next, familyName, filePath)) {
        const oldPath = `${dir}/${name}`;
        const oldIndex = this.findCustomFontIndexByFilePath(next, oldPath);
        if (oldIndex >= 0) {
          next[oldIndex].familyName = familyName;
          next[oldIndex].filePath = filePath;
          if (!next[oldIndex].sourceName || next[oldIndex].sourceName === name) {
            next[oldIndex].sourceName = name;
          }
          if (this.readerFontFilePath === oldPath) {
            this.readerFontFilePath = filePath;
            this.readerFontFamily = familyName;
          }
          changed = true;
          continue;
        }
        const item = new ReaderCustomFontItem();
        item.familyName = familyName;
        item.filePath = filePath;
        item.sourceName = name;
        next.push(item);
        changed = true;
      }
    }
    if (changed) {
      this.saveCustomFonts(next);
    }
  }

  // 只为预览注册，不改应用字体：全局字体由 registerSelectedReaderFont / selectCustomFont 决定。
  // 只登记正在用的那款：每款字体登记都要在主线程同步加载进排版引擎（几十毫秒，且常驻内存），
  // 下拉列表只显示名字；正文、标题预览用到别的字体时由 resolvePreviewCustomFontFamily 按需登记。
  registerCustomFonts(): void {
    for (const item of this.customFonts) {
      if (!this.readerFontFilePath || (item.filePath !== this.readerFontFilePath &&
        item.familyName !== this.readerFontFamily)) {
        continue;
      }
      this.registerCustomFont(item, false);
    }
    if (this.readerFontFamily && this.readerFontFilePath &&
      !this.hasCustomFont(this.customFonts, this.readerFontFamily, this.readerFontFilePath)) {
      const item = new ReaderCustomFontItem();
      item.familyName = this.readerFontFamily;
      item.filePath = this.readerFontFilePath;
      item.sourceName = this.readerFontSourceName || this.fileNameFromUri(this.readerFontFilePath);
      this.registerCustomFont(item, false);
    }
  }

  /**
   * 注册字体并返回可用的 fontFamily。同一路径在本页只真正注册一次（预览在 build 里会反复调用）。
   * activate 为 true 时同时把它记为当前应用字体，只有用户选定的全局字体才应该这样做。
   */
  registerCustomFont(item: ReaderCustomFontItem, activate: boolean = true): string {
    if (!item.filePath) {
      return '';
    }
    let family = this.registeredFontFamilies.get(item.filePath) || '';
    if (!family) {
      const fontItem = new ReaderFontItem();
      fontItem.familyName = item.familyName;
      fontItem.filePath = item.filePath;
      fontItem.sourceName = item.sourceName;
      const result = ReaderFontHelper.registerFont(this.getUIContext(), fontItem);
      if (!result.registered) {
        return '';
      }
      this.registeredFontFamilies.set(item.filePath, result.familyName);
      this.registeredFontFamilies.set(result.filePath, result.familyName);
      item.filePath = result.filePath;
      item.familyName = this.familyNameForPath(result.filePath);
      family = result.familyName;
    }
    if (activate) {
      this.readerActiveFontFamily = family;
      this.readerFontRegistered = true;
    }
    return family;
  }

  getPreviewFontFamily(): string {
    if (this.readerActiveFontFamily) {
      return this.readerActiveFontFamily;
    }
    if (this.readerFontFilePath) {
      return this.readerSystemFontFamily || ReaderSystemFontHelper.currentFromStorage(this.getUIContext());
    }
    return this.readerFontFamily || ReaderFontBootstrap.defaultFontFamily(this.readerFontMode,
      this.readerSystemFontFamily || ReaderSystemFontHelper.currentFromStorage(this.getUIContext()));
  }

  getPreviewBodyFontFamily(): string {
    return this.resolvePreviewStyledFontFamily(this.readerBodyFontMode, this.readerBodyFontFamily);
  }

  resolvePreviewStyledFontFamily(mode: string, family: string): string {
    if (mode === 'system') {
      return this.readerSystemFontFamily || ReaderSystemFontHelper.currentFromStorage(this.getUIContext());
    }
    if (mode === 'custom' && family) {
      return this.resolvePreviewCustomFontFamily(family);
    }
    return this.getPreviewFontFamily();
  }

  resolvePreviewCustomFontFamily(family: string): string {
    if (!family) {
      return '';
    }
    for (const item of this.customFonts) {
      const stableFamily = item.filePath ? ReaderFontHelper.normalizeFontFamily(item.filePath) : item.familyName;
      if (item.familyName === family || stableFamily === family) {
        return this.registerCustomFont(item, false) || stableFamily || family;
      }
    }
    return family;
  }

  previewBodyFontName(): string {
    if (this.readerBodyFontMode === 'system') {
      return '系统默认';
    }
    if (this.readerBodyFontMode === 'custom' && this.readerBodyFontFamily) {
      for (const item of this.customFonts) {
        const stableFamily = item.filePath ? ReaderFontHelper.normalizeFontFamily(item.filePath) : item.familyName;
        if (item.familyName === this.readerBodyFontFamily || stableFamily === this.readerBodyFontFamily) {
          return item.sourceName || item.familyName || '自定义字体';
        }
      }
      return this.readerBodyFontFamily;
    }
    return this.readerFontSourceName || '系统默认';
  }

  applyLoadedReaderSettings(settings: ReaderSettings): void {
    this.readerFontSize = settings.fontSize;
    this.readerFontWeight = settings.fontWeight;
    this.readerLetterSpacing = settings.letterSpacing;
    this.readerTextAlign = settings.textAlign;
    this.readerLineHeight = settings.lineHeight;
    this.readerParagraphSpacing = settings.paragraphSpacing;
    this.readerParagraphIndent = settings.paragraphIndent;
    this.readerMarginLeft = settings.marginLeft;
    this.readerMarginRight = settings.marginRight;
    this.readerMarginTop = settings.marginTop;
    this.readerMarginBottom = settings.marginBottom;
    this.readerCommentBubbleSize = settings.commentBubbleSize;
    this.readerLightThemeIndex = settings.lightThemeIndex;
    this.readerDarkThemeIndex = settings.darkThemeIndex;
    this.readerLightCustomThemeBackgroundColor = settings.lightCustomThemeBackgroundColor;
    this.readerLightCustomThemeTextColor = settings.lightCustomThemeTextColor;
    this.readerDarkCustomThemeBackgroundColor = settings.darkCustomThemeBackgroundColor;
    this.readerDarkCustomThemeTextColor = settings.darkCustomThemeTextColor;
    this.readerCustomThemesRaw = settings.customThemesRaw || '';
    this.customThemeNameDraft = this.currentCustomThemeScheme().name;
    this.readerPageTurnMode = settings.pageTurnMode;
    this.readerPageTurnAnimationType = settings.pageTurnAnimationType;
    this.readerPageTurnAnimationSplit = settings.pageTurnAnimationSplit;
    this.readerLandscapePageTurnAnimationType = settings.landscapePageTurnAnimationType;
    this.readerLandscapeDoublePage = settings.landscapeDoublePage;
    this.readerScreenOrientation = settings.screenOrientation;
    this.readerTapZoneActions = settings.tapZoneActions;
    this.readerLongPressSelectText = settings.longPressSelectText;
    this.readerScreenTimeoutMinutes = settings.screenTimeoutMinutes;
    this.readerExtendToStatusBar = settings.extendToStatusBar;
    this.readerHeaderEnabled = settings.readerHeaderEnabled;
    this.readerFooterEnabled = settings.readerFooterEnabled;
    this.readerInfoBarConfig = settings.readerInfoBarConfig;
    this.readerEyeTurnEnabled = settings.eyeTurnEnabled;
    this.readerEyeTurnPortraitCalibration = settings.eyeTurnPortraitCalibration;
    this.readerEyeTurnLandscapeCalibration = settings.eyeTurnLandscapeCalibration;
    this.readerEyeTurnPreviousEnabled = settings.eyeTurnPreviousEnabled;
    this.readerEyeTurnNextEnabled = settings.eyeTurnNextEnabled;
    this.readerEyeTurnPreviousDwellMs = settings.eyeTurnPreviousDwellMs;
    this.readerEyeTurnNextDwellMs = settings.eyeTurnNextDwellMs;
    this.readerEyeTurnModelEnabled = settings.eyeTurnModelEnabled;
    this.readerEyeTurnModelPortraitCalibration = settings.eyeTurnModelPortraitCalibration;
    this.readerEyeTurnModelLandscapeCalibration = settings.eyeTurnModelLandscapeCalibration;
    this.readerPreloadEnabled = settings.preloadEnabled;
    this.readerAiProcessingIndicatorEnabled = settings.aiProcessingIndicatorEnabled;
    this.readerPreloadChapterCount = settings.preloadChapterCount;
    this.readerQuickBookmarkEnabled = settings.quickBookmarkEnabled;
    this.readerFrontPageEnabled = settings.frontPageEnabled;
    this.readerChapterEndEnabled = settings.chapterEndCardEnabled;
    this.readerEpubFileLayout = settings.epubFileLayout;
    this.readerScrollTapTurn = settings.scrollTapTurn;
    this.readerFontFamily = settings.fontFamily || '';
    this.readerFontFilePath = settings.fontFilePath || '';
    this.readerFontSourceName = settings.fontSourceName || '系统默认';
    this.readerFontMode = settings.fontMode || (settings.fontFilePath ? 'custom' : 'device');
    this.readerSystemFontFamily = settings.systemFontFamily || '';
    this.readerCustomFontsRaw = settings.customFontsRaw || '';
    this.readerBodyFontMode = settings.bodyFontMode || 'global';
    this.readerBodyFontFamily = settings.bodyFontFamily || '';
  }

  registerSelectedReaderFont(settings?: ReaderSettings): boolean {
    const fontFilePath = settings ? settings.fontFilePath : this.readerFontFilePath;
    const fontFamily = settings ? settings.fontFamily : this.readerFontFamily;
    const fontSourceName = settings ? settings.fontSourceName : this.readerFontSourceName;
    if (!fontFilePath || !this.fontFileExists(fontFilePath)) {
      return false;
    }
    // 启动或选字体时已注册并设成应用字体的，打开页面不再重注册、setFont 和回写设置：
    // setFont 会让整个应用（含所有 Web 组件）刷新一遍配置，正赶上页面转场。
    if (this.readerFontRegistered && this.readerActiveFontFamily === ReaderFontHelper.runtimeFontFamily(fontFilePath)) {
      return true;
    }
    const item = new ReaderCustomFontItem();
    item.familyName = fontFamily || ReaderFontHelper.normalizeFontFamily(fontFilePath);
    item.filePath = fontFilePath;
    item.sourceName = fontSourceName || this.fileNameFromUri(fontFilePath);
    const registeredFamily = this.registerCustomFont(item);
    if (registeredFamily) {
      this.readerFontFamily = item.familyName;
      this.readerFontFilePath = item.filePath;
      this.applyApplicationFont();
      this.saveFontSettings();
    }
    return !!registeredFamily;
  }

  applyApplicationFont(): void {
    ReaderFontBootstrap.applyApplicationFont(getContext(this), 'settings');
  }

  selectSystemFont(name: string): void {
    this.refreshSystemFontFamily();
    this.readerFontMode = 'system';
    this.readerFontFamily = '';
    this.readerFontFilePath = '';
    this.readerFontSourceName = '跟随主题';
    this.readerActiveFontFamily = '';
    this.readerFontRegistered = false;
    this.previewFontRenderVersion++;
    this.applyApplicationFont();
    this.saveFontSettings();
    HdsFeedback.showToast('已恢复主题默认字体');
  }

  selectDeviceFont(): void {
    this.refreshSystemFontFamily();
    this.readerFontMode = ReaderFontBootstrap.FONT_MODE_DEVICE;
    this.readerFontFamily = '';
    this.readerFontFilePath = '';
    this.readerFontSourceName = '跟随系统';
    this.readerActiveFontFamily = '';
    this.readerFontRegistered = false;
    this.previewFontRenderVersion++;
    this.applyApplicationFont();
    this.saveFontSettings();
    HdsFeedback.showToast('已改为跟随系统字体');
  }

  rememberCurrentSystemFont(): void {
    if (!this.readerFontFilePath) {
      this.refreshSystemFontFamily();
    }
  }

  selectCustomFont(item: ReaderCustomFontItem, showToast: boolean = true): void {
    if (!item || !item.familyName || !item.filePath) {
      return;
    }
    if (!this.fontFileExists(item.filePath)) {
      this.reloadCustomFonts();
      HdsFeedback.showToast('字体文件不存在');
      return;
    }
    this.rememberCurrentSystemFont();
    const registeredFamily = this.registerCustomFont(item);
    if (!registeredFamily) {
      HdsFeedback.showToast('字体注册失败，请更换字体文件');
      return;
    }
    this.readerFontMode = 'custom';
    this.readerFontFamily = item.familyName;
    this.readerFontFilePath = item.filePath;
    this.readerFontSourceName = item.sourceName || this.fileNameFromUri(item.filePath);
    this.previewFontRenderVersion++;
    this.applyApplicationFont();
    this.saveFontSettings();
    if (showToast) {
      HdsFeedback.showToast(`已选择字体：${this.readerFontSourceName}`);
    }
  }

  @Builder
  previewReaderText() {
    Text(`${'　'.repeat(this.readerParagraphIndent)}窗外的风掠过树梢，纸页在指尖轻轻翻动。夜色渐深，故事也在这一刻慢慢展开。`)
      .fontSize(this.readerFontSize)
      .fontWeight(this.readerFontWeight)
      .fontFamily(this.getPreviewBodyFontFamily())
      .fontColor(this.previewTextColor())
      .lineHeight(this.getPreviewReaderLineHeight())
      .padding({ bottom: this.readerParagraphSpacing })

    Text(`${'　'.repeat(this.readerParagraphIndent)}他停在灯下，听见远处传来的脚步声，像是某个被遗忘的约定终于抵达。`)
      .fontSize(this.readerFontSize)
      .fontWeight(this.readerFontWeight)
      .fontFamily(this.getPreviewBodyFontFamily())
      .fontColor(this.previewTextColor())
      .lineHeight(this.getPreviewReaderLineHeight())
  }

  getPreviewReaderLineHeight(): number {
    return this.readerFontSize + Math.max(0, this.readerLineHeight);
  }

  saveFontSettings(): void {
    ReaderSettingsStore.saveFontSettings(
      getContext(this),
      this.readerFontFamily,
      this.readerFontFilePath,
      this.readerFontSourceName,
      this.readerFontMode,
      this.readerSystemFontFamily,
      this.readerCustomFontsRaw
    ).catch((e: Error) => {
      console.warn('保存阅读字体设置失败:', e);
    });
  }

  isFontFile(name: string): boolean {
    const lower = (name || '').toLowerCase();
    return lower.endsWith('.ttf') || lower.endsWith('.otf') || lower.endsWith('.ttc');
  }

  fontExt(uri: string): string {
    const lower = (uri || '').toLowerCase();
    if (lower.includes('.otf')) return '.otf';
    if (lower.includes('.ttc')) return '.ttc';
    return '.ttf';
  }

  fontFileExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  familyNameFromFontFileName(name: string): string {
    const index = name.lastIndexOf('.');
    return index > 0 ? name.substring(0, index) : name;
  }

  familyNameForPath(filePath: string): string {
    return ReaderFontHelper.normalizeFontFamily(filePath);
  }

  normalizedFontFamily(filePath: string): string {
    return ReaderFontHelper.normalizeFontFamily(filePath);
  }

  ensureAsciiStoredFontName(dir: string, name: string): string {
    if (this.isAsciiSafeFileName(name)) {
      return name;
    }
    const targetName = this.uniqueAsciiStoredFontName(dir, name);
    try {
      fs.renameSync(`${dir}/${name}`, `${dir}/${targetName}`);
      return targetName;
    } catch (e) {
      console.warn('迁移字体文件名失败:', e);
      return name;
    }
  }

  uniqueAsciiStoredFontName(dir: string, sourceName: string): string {
    const ext = this.fontExt(sourceName);
    const base = this.asciiStoredFontName(sourceName, 0).replace(ext, '');
    let candidate = `${base}${ext}`;
    let index = 1;
    while (this.fontFileExists(`${dir}/${candidate}`)) {
      candidate = `${base}_${index}${ext}`;
      index++;
    }
    return candidate;
  }

  asciiStoredFontName(sourceName: string, salt: number): string {
    const ext = this.fontExt(sourceName);
    let hash = salt & 0x7fffffff;
    for (let i = 0; i < sourceName.length; i++) {
      hash = ((hash * 31) + sourceName.charCodeAt(i)) & 0x7fffffff;
    }
    return `reader_font_${hash}${ext}`;
  }

  isAsciiSafeFileName(name: string): boolean {
    if (!name || name.includes('/') || name.includes('\\')) {
      return false;
    }
    for (let i = 0; i < name.length; i++) {
      const code = name.charCodeAt(i);
      if (code < 33 || code > 126) {
        return false;
      }
    }
    return true;
  }

  syncSelectedCustomFont(): void {
    if (!this.readerFontFilePath) {
      return;
    }
    const index = this.findCustomFontIndexByFilePath(this.customFonts, this.readerFontFilePath);
    if (index < 0) {
      return;
    }
    const item = this.customFonts[index];
    this.readerFontFamily = item.familyName;
    this.readerFontSourceName = item.sourceName || this.fileNameFromUri(item.filePath);
    this.readerFontMode = 'custom';
  }

  fileNameFromUri(uri: string): string {
    const decoded = ReaderFontHelper.safeDecodeURIComponent(uri || '');
    const index = Math.max(decoded.lastIndexOf('/'), decoded.lastIndexOf('\\'));
    return index >= 0 ? decoded.substring(index + 1) : decoded || '自定义字体';
  }

  hasCustomFont(fonts: ReaderCustomFontItem[], familyName: string, filePath: string): boolean {
    for (const item of fonts) {
      if (item.familyName === familyName || item.filePath === filePath) {
        return true;
      }
    }
    return false;
  }

  findCustomFontIndexByFilePath(fonts: ReaderCustomFontItem[], filePath: string): number {
    for (let i = 0; i < fonts.length; i++) {
      if (fonts[i].filePath === filePath) {
        return i;
      }
    }
    return -1;
  }

  readerFontOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: '跟随系统' }, { value: '跟随主题' }];
    for (const item of this.customFonts) {
      options.push({ value: item.sourceName || item.familyName });
    }
    for (const font of this.remoteFonts()) {
      options.push(CloudFontMenu.option(font));
    }
    return options;
  }

  /** 云端有、本机未下载的字体（终身超级会员字体云同步），排在本机字体之后。 */
  remoteFonts(): CloudRemoteFont[] {
    return CloudAutoSync.parseRemoteFonts(this.cloudRemoteFontsRaw);
  }

  remoteFontStart(): number {
    return this.customFontOptionStart() + this.customFonts.length;
  }

  /** 下拉框前两项是“跟随系统”“跟随主题”，本机字体从第 3 项开始。 */
  customFontOptionStart(): number {
    return 2;
  }

  /** 选中云端字体：静默下载导入，完成后按本机字体应用。 */
  async selectRemoteFont(remoteIndex: number, apply: (customIndex: number) => void): Promise<void> {
    const font = this.remoteFonts()[remoteIndex];
    if (!font || this.downloadingRemoteFont) return;
    this.downloadingRemoteFont = true;
    try {
      const filePath = await CloudAutoSync.ensureFontDownloaded(getContext(this), font);
      this.loadCustomFonts();
      const index = this.customFonts.findIndex((item: ReaderCustomFontItem) => item.filePath === filePath);
      if (index >= 0) apply(index);
    } catch (e) {
      HdsFeedback.showToast(e instanceof Error && e.message ? e.message : '云端字体下载失败，请稍后重试');
    } finally {
      this.downloadingRemoteFont = false;
    }
  }


  readerFontSelectedIndex(): number {
    if (this.readerFontFilePath) {
      for (let i = 0; i < this.customFonts.length; i++) {
        const item = this.customFonts[i];
        if (item.filePath === this.readerFontFilePath || item.familyName === this.readerFontFamily) {
          return i + this.customFontOptionStart();
        }
      }
    }
    return this.readerFontMode === ReaderFontBootstrap.FONT_MODE_DEVICE ? 0 : 1;
  }

  readerFontValue(): string {
    const index = this.readerFontSelectedIndex();
    if (index === 0) {
      return '跟随系统';
    }
    if (index === 1) {
      return '跟随主题';
    }
    const customIndex = index - this.customFontOptionStart();
    if (customIndex >= 0 && customIndex < this.customFonts.length) {
      const item = this.customFonts[customIndex];
      return item.sourceName || item.familyName || '自定义字体';
    }
    return '跟随主题';
  }

  selectReaderFontByIndex(index: number): void {
    if (index <= 0) {
      this.selectDeviceFont();
      return;
    }
    if (index === 1) {
      this.selectSystemFont('');
      return;
    }
    const customIndex = index - this.customFontOptionStart();
    if (customIndex >= 0 && customIndex < this.customFonts.length) {
      this.selectCustomFont(this.customFonts[customIndex]);
    }
  }

  pageTurnModeText(): string {
    if (this.readerPageTurnMode === 2) return '横向滑动';
    if (this.readerPageTurnMode === 3) return '滚动阅读';
    return '上下滑动';
  }

  pageTurnModeOptions(): SelectOption[] {
    return [
      { value: '上下滑动' },
      { value: '横向滑动' },
      { value: '滚动阅读' }
    ];
  }

  pageTurnModeTypes(): number[] {
    return [0, 2, 3];
  }

  pageTurnModeByIndex(index: number): number {
    const types = this.pageTurnModeTypes();
    return index >= 0 && index < types.length ? types[index] : 2;
  }

  pageTurnModeSelectedIndex(): number {
    const index = this.pageTurnModeTypes().indexOf(this.readerPageTurnMode);
    return index >= 0 ? index : 1;
  }

  readerTapZoneActionsList(): number[] {
    const fallback = [3, 3, 2, 3, 1, 2, 2, 2, 2];
    const parts = (this.readerTapZoneActions || '').split(',');
    const result: number[] = [];
    for (let i = 0; i < 9; i++) {
      const parsed = Number(parts[i]);
      result.push(Number.isFinite(parsed) && parsed >= 0 && parsed <= 3 ? Math.round(parsed) : fallback[i]);
    }
    return result;
  }

  readerTapZoneActionAt(index: number): number {
    const actions = this.readerTapZoneActionsList();
    return actions[Math.max(0, Math.min(8, Math.round(index)))];
  }

  cycleTapZoneAction(index: number): void {
    const actions = this.readerTapZoneActionsList();
    const safeIndex = Math.max(0, Math.min(8, Math.round(index)));
    actions[safeIndex] = (actions[safeIndex] + 1) % 4;
    this.setTapZoneActions(actions.join(','));
  }

  setTapZoneActions(actions: string): void {
    const normalized = this.normalizeTapZoneActions(actions);
    this.readerTapZoneActions = normalized;
    ReaderSettingsStore.saveTapZoneActions(getContext(this), normalized).catch((e: Error) => {
      console.error('保存点击区域动作失败:', e);
    });
  }

  normalizeTapZoneActions(actions: string): string {
    const fallback = [3, 3, 2, 3, 1, 2, 2, 2, 2];
    const parts = (actions || '').split(',');
    const result: number[] = [];
    for (let i = 0; i < 9; i++) {
      const parsed = Number(parts[i]);
      result.push(Number.isFinite(parsed) && parsed >= 0 && parsed <= 3 ? Math.round(parsed) : fallback[i]);
    }
    return result.join(',');
  }

  tapActionLabel(action: number): string {
    if (action === 1) return '菜单';
    if (action === 2) return '下一页';
    if (action === 3) return '上一页';
    return '无动作';
  }

  tapZoneCellColor(action: number): string {
    if (action === 1) return '#332A6FCC';
    if (action === 2) return '#2239A86B';
    if (action === 3) return '#22A85C39';
    return '#14000000';
  }

  tapZoneSummaryText(): string {
    const counts = [0, 0, 0, 0];
    for (const action of this.readerTapZoneActionsList()) {
      counts[action]++;
    }
    return `菜单${counts[1]} · 下一页${counts[2]} · 上一页${counts[3]} · 无动作${counts[0]}`;
  }

  pageTurnAnimationOptions(): SelectOption[] {
    const options: SelectOption[] = [
      { value: '无动画' },
      { value: '平移' },
      { value: '推页' },
      { value: '揭页' },
      { value: '淡入' },
      { value: '叠页' },
      { value: '升起' },
      { value: '水波' }
    ];
    if (this.readerPageTurnMode === 2) {
      options.push({ value: '3D仿真' });
    }
    return options;
  }

  pageTurnAnimationTypes(): number[] {
    const types: number[] = [
      ReaderSettingsStore.PAGE_TURN_ANIMATION_NONE,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_PUSH,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_REVEAL,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_FADE,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_STACK,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_LIFT,
      ReaderSettingsStore.PAGE_TURN_ANIMATION_RIPPLE
    ];
    if (this.readerPageTurnMode === 2) {
      types.push(ReaderSettingsStore.PAGE_TURN_ANIMATION_3D);
    }
    return types;
  }

  pageTurnAnimationSelectedIndex(type: number = this.readerPageTurnAnimationType): number {
    const types = this.pageTurnAnimationTypes();
    const value = this.normalizePageTurnAnimationType(type);
    for (let i = 0; i < types.length; i++) {
      if (types[i] === value) {
        return i;
      }
    }
    return 0;
  }

  saveReaderChromeSettings(headerEnabled: boolean, footerEnabled: boolean, infoBarConfig: string): void {
    ReaderSettingsStore.saveReaderChromeSettings(
      getContext(this),
      headerEnabled,
      footerEnabled,
      infoBarConfig
    ).catch((e: Error) => {
      console.warn('保存页眉页脚设置失败:', e);
    });
  }

  saveReaderLayoutSettings(): void {
    ReaderSettingsStore.saveLayoutSettings(
      getContext(this),
      this.readerFontSize,
      this.readerLineHeight,
      this.readerParagraphSpacing,
      this.readerMarginLeft,
      this.readerMarginRight,
      this.readerMarginTop,
      this.readerMarginBottom,
      this.readerLetterSpacing,
      this.readerTextAlign,
      this.readerFontWeight,
      this.readerParagraphIndent,
      this.readerCommentBubbleSize
    ).catch((e: Error) => {
      console.warn('保存阅读排版设置失败:', e);
    });
  }

  setReaderFontSize(fontSize: number): void {
    this.readerFontSize = Math.max(14, Math.min(Math.round(fontSize), 50));
    this.saveReaderLayoutSettings();
  }

  setReaderFontWeight(weight: number): void {
    this.readerFontWeight = ReaderFontWeight.normalize(weight);
    this.saveReaderLayoutSettings();
  }

  setReaderLetterSpacing(letterSpacing: number): void {
    this.readerLetterSpacing = Math.max(0, Math.min(Math.round(letterSpacing), 8));
    this.saveReaderLayoutSettings();
  }

  readerParagraphIndentOptions(): SelectOption[] {
    return [{ value: '0字符' }, { value: '1字符' }, { value: '2字符' }, { value: '3字符' }, { value: '4字符' }];
  }

  readerTextAlignOptions(): SelectOption[] {
    return [{ value: '两端对齐' }, { value: '左对齐' }, { value: '右对齐' }];
  }

  readerTextAlignValues(): string[] {
    return ['justify', 'start', 'end'];
  }

  readerTextAlignSelectedIndex(): number {
    const index = this.readerTextAlignValues().indexOf(this.readerTextAlign);
    return index >= 0 ? index : 0;
  }

  setReaderTextAlignByIndex(index: number): void {
    const values = this.readerTextAlignValues();
    this.readerTextAlign = index >= 0 && index < values.length ? values[index] : 'justify';
    this.saveReaderLayoutSettings();
  }

  setReaderLineHeight(lineHeight: number): void {
    this.readerLineHeight = Math.max(0, Math.min(Math.round(lineHeight), 52));
    this.saveReaderLayoutSettings();
  }

  setReaderParagraphSpacing(paragraphSpacing: number): void {
    this.readerParagraphSpacing = Math.max(0, Math.min(Math.round(paragraphSpacing), 32));
    this.saveReaderLayoutSettings();
  }

  setReaderThemeIndex(index: number): void {
    const nextIndex = ReaderThemeHelper.normalizeIndex(index);
    if (this.appDarkMode) {
      this.readerDarkThemeIndex = nextIndex;
    } else {
      this.readerLightThemeIndex = nextIndex;
    }
    this.saveReaderThemeSettings();
  }

  setReaderMarginLeft(value: number): void {
    this.readerMarginLeft = this.normalizeReaderHorizontalMargin(value);
    this.saveReaderLayoutSettings();
  }

  setReaderMarginRight(value: number): void {
    this.readerMarginRight = this.normalizeReaderHorizontalMargin(value);
    this.saveReaderLayoutSettings();
  }

  setReaderMarginTop(value: number): void {
    this.readerMarginTop = this.normalizeReaderVerticalMargin(value);
    this.saveReaderLayoutSettings();
  }

  setReaderMarginBottom(value: number): void {
    this.readerMarginBottom = this.normalizeReaderVerticalMargin(value);
    this.saveReaderLayoutSettings();
  }

  normalizeReaderHorizontalMargin(value: number): number {
    return Math.max(0, Math.min(Math.round(value), 80));
  }

  normalizeReaderVerticalMargin(value: number): number {
    return Math.max(0, Math.min(Math.round(value), 360));
  }

  setReaderCommentBubbleSize(value: number): void {
    this.readerCommentBubbleSize = ReaderTypographyField.clamp(ReaderTypographyField.COMMENT_BUBBLE_SIZE, value);
    this.saveReaderLayoutSettings();
  }

  typographySettingOptions(): SelectOption[] {
    return ReaderTypographyField.LABELS.map((label: string): SelectOption => ({ value: label }));
  }

  typographySettingTitle(): string {
    return ReaderTypographyField.LABELS[this.typographySettingIndex];
  }

  typographySettingMin(): number {
    return ReaderTypographyField.min(this.typographySettingIndex);
  }

  typographySettingMax(): number {
    return ReaderTypographyField.max(this.typographySettingIndex);
  }

  currentTypographySettingValue(field: number = this.typographySettingIndex): number {
    switch (field) {
      case ReaderTypographyField.COMMENT_BUBBLE_SIZE:
        return this.readerCommentBubbleSize;
      case ReaderTypographyField.FONT_WEIGHT:
        return this.readerFontWeight;
      case 2:
        return this.readerLetterSpacing;
      case 3:
        return this.readerLineHeight;
      case 4:
        return this.readerParagraphSpacing;
      case 5:
        return this.readerMarginLeft;
      case 6:
        return this.readerMarginRight;
      case 7:
        return this.readerMarginTop;
      case 8:
        return this.readerMarginBottom;
      default:
        return this.readerFontSize;
    }
  }

  adjustCurrentTypographySetting(delta: number): void {
    const next = this.currentTypographySettingValue() + delta * ReaderTypographyField.step(this.typographySettingIndex);
    switch (this.typographySettingIndex) {
      case ReaderTypographyField.COMMENT_BUBBLE_SIZE:
        this.setReaderCommentBubbleSize(next);
        return;
      case ReaderTypographyField.FONT_WEIGHT:
        this.setReaderFontWeight(next);
        return;
      case 2:
        this.setReaderLetterSpacing(next);
        return;
      case 3:
        this.setReaderLineHeight(next);
        return;
      case 4:
        this.setReaderParagraphSpacing(next);
        return;
      case 5:
        this.setReaderMarginLeft(next);
        return;
      case 6:
        this.setReaderMarginRight(next);
        return;
      case 7:
        this.setReaderMarginTop(next);
        return;
      case 8:
        this.setReaderMarginBottom(next);
        return;
      default:
        this.setReaderFontSize(next);
    }
  }

  openTypographyValueInput(): void {
    this.typographyValueDraft = '';
    this.showTypographyValueInput = true;
  }

  applyTypographyValueInput(): void {
    if (!this.showTypographyValueInput) {
      return;
    }
    const value = Number(this.typographyValueDraft);
    if (!this.typographyValueDraft.trim() || !Number.isFinite(value)) {
      this.showTypographyValueInput = false;
      return;
    }
    switch (this.typographySettingIndex) {
      case ReaderTypographyField.COMMENT_BUBBLE_SIZE:
        this.setReaderCommentBubbleSize(value);
        break;
      case ReaderTypographyField.FONT_WEIGHT:
        this.setReaderFontWeight(value);
        break;
      case 2:
        this.setReaderLetterSpacing(value);
        break;
      case 3:
        this.setReaderLineHeight(value);
        break;
      case 4:
        this.setReaderParagraphSpacing(value);
        break;
      case 5:
        this.setReaderMarginLeft(value);
        break;
      case 6:
        this.setReaderMarginRight(value);
        break;
      case 7:
        this.setReaderMarginTop(value);
        break;
      case 8:
        this.setReaderMarginBottom(value);
        break;
      default:
        this.setReaderFontSize(value);
    }
    this.showTypographyValueInput = false;
  }

  setCurrentThemeBackgroundColor(color: string): void {
    const value = this.normalizeColor(color, this.currentCustomThemeBackgroundColor());
    const data = this.customThemeData();
    ReaderCustomThemeHelper.selected(data, this.appDarkMode).backgroundColor = value;
    this.persistCustomThemeData(data);
  }

  setCurrentThemeTextColor(color: string): void {
    const value = HexColor.parseAlpha(color) || this.currentCustomThemeTextColor();
    const data = this.customThemeData();
    ReaderCustomThemeHelper.selected(data, this.appDarkMode).textColor = value;
    this.persistCustomThemeData(data);
  }

  addCustomTheme(): void {
    const data = this.customThemeData();
    const item = ReaderCustomThemeHelper.add(data, this.appDarkMode);
    this.customThemeNameDraft = item.name;
    this.persistCustomThemeData(data);
  }

  deleteCurrentCustomTheme(): void {
    const data = this.customThemeData();
    if (ReaderCustomThemeHelper.schemesForMode(data, this.appDarkMode).length <= 1) {
      HdsFeedback.showToast('至少保留一套自定义背景');
      return;
    }
    ReaderCustomThemeHelper.removeSelected(data, this.appDarkMode);
    this.customThemeNameDraft = ReaderCustomThemeHelper.selected(data, this.appDarkMode).name;
    this.persistCustomThemeData(data);
  }

  selectCustomTheme(index: number): void {
    const data = this.customThemeData();
    const schemes = ReaderCustomThemeHelper.schemesForMode(data, this.appDarkMode);
    if (index < 0 || index >= schemes.length) {
      return;
    }
    ReaderCustomThemeHelper.select(data, this.appDarkMode, schemes[index].id);
    this.customThemeNameDraft = schemes[index].name;
    this.persistCustomThemeData(data);
  }

  renameCurrentCustomTheme(name: string): void {
    const data = this.customThemeData();
    const current = ReaderCustomThemeHelper.selected(data, this.appDarkMode);
    const value = (name || '').trim().substring(0, 20);
    if (!value) {
      this.customThemeNameDraft = current.name;
      return;
    }
    current.name = value;
    this.customThemeNameDraft = value;
    this.persistCustomThemeData(data);
  }

  async chooseCurrentCustomThemeImage(): Promise<void> {
    const data = this.customThemeData();
    const current = ReaderCustomThemeHelper.selected(data, this.appDarkMode);
    try {
      const imageUri = await ReaderBackgroundImageStore.pickAndSave(getContext(this), current.id);
      if (!imageUri) {
        return;
      }
      current.backgroundImageUri = imageUri;
      current.backgroundType = 'image';
      this.persistCustomThemeData(data);
    } catch (e) {
      console.error('选择阅读背景图片失败:', e);
      HdsFeedback.showToast('选择背景图片失败');
    }
  }

  clearCurrentCustomThemeImage(): void {
    const data = this.customThemeData();
    const current = ReaderCustomThemeHelper.selected(data, this.appDarkMode);
    current.backgroundImageUri = '';
    current.backgroundType = 'color';
    this.persistCustomThemeData(data);
  }

  setCurrentCustomThemeBackgroundType(index: number): void {
    const data = this.customThemeData();
    const current = ReaderCustomThemeHelper.selected(data, this.appDarkMode);
    current.backgroundType = index === 1 ? 'image' : 'color';
    this.persistCustomThemeData(data);
  }

  currentCustomThemeBackgroundTypeIndex(): number {
    return this.currentCustomThemeScheme().backgroundType === 'image' ? 1 : 0;
  }

  currentCustomThemeBackgroundImageUri(): string {
    const current = this.currentCustomThemeScheme();
    return current.backgroundType === 'image' ? current.backgroundImageUri : '';
  }

  /** 拖动取景途中不保存，松手时再存。 */
  setCurrentCustomThemeDisplay(display: ReaderBackgroundDisplay, commit: boolean): void {
    if (!commit) return;
    const data = this.customThemeData();
    const current = ReaderCustomThemeHelper.selected(data, this.appDarkMode);
    current.backgroundImageFit = display.fit;
    current.backgroundImagePosition = display.position;
    current.backgroundImageGap = display.gap;
    this.persistCustomThemeData(data);
  }

  /** 主题包整图背景的显示方式：display 为 null 时恢复主题默认；拖动取景途中只预览。 */
  setAppThemeBackgroundDisplay(display: ReaderBackgroundDisplay | null, commit: boolean): void {
    const key = this.currentReaderTheme().backgroundDisplayKey;
    if (!key) return;
    if (display && !commit) {
      ReaderBackgroundDisplayStore.preview(key, display);
      return;
    }
    ReaderBackgroundDisplayStore.save(getContext(this), key, display).catch((error: Error) => {
      console.warn('保存阅读背景显示方式失败:', error);
    });
  }

  appThemeBackgroundDisplayOverridden(): boolean {
    return this.readerBackgroundDisplayRevision >= 0 &&
      !!ReaderBackgroundDisplayStore.override(this.currentReaderTheme().backgroundDisplayKey);
  }

  saveReaderThemeSettings(): void {
    this.syncBars();
    ReaderSettingsStore.saveThemeSettings(
      getContext(this),
      this.readerLightThemeIndex,
      this.readerDarkThemeIndex,
      this.readerLightCustomThemeBackgroundColor,
      this.readerLightCustomThemeTextColor,
      this.readerDarkCustomThemeBackgroundColor,
      this.readerDarkCustomThemeTextColor,
      this.appDarkMode,
      this.readerCustomThemesRaw
    ).catch((e: Error) => {
      console.warn('保存阅读配色设置失败:', e);
    });
  }

  setReaderPageTurnMode(mode: number): void {
    this.readerPageTurnMode = mode;
    if (mode === 0 && Math.round(this.readerPageTurnAnimationType) === ReaderSettingsStore.PAGE_TURN_ANIMATION_3D) {
      this.readerPageTurnAnimationType = ReaderSettingsStore.PAGE_TURN_ANIMATION_STACK;
      ReaderSettingsStore.savePageTurnAnimationType(getContext(this), this.readerPageTurnAnimationType)
        .catch((e: Error) => {
          console.error('降级上下滑动翻页动画失败:', e);
        });
    }
    if (mode === 0 &&
      Math.round(this.readerLandscapePageTurnAnimationType) === ReaderSettingsStore.PAGE_TURN_ANIMATION_3D) {
      this.readerLandscapePageTurnAnimationType = ReaderSettingsStore.PAGE_TURN_ANIMATION_STACK;
      ReaderSettingsStore.savePageTurnAnimationSplit(getContext(this), this.readerPageTurnAnimationSplit,
        this.readerLandscapePageTurnAnimationType).catch((e: Error) => {
          console.error('降级横屏上下滑动翻页动画失败:', e);
        });
    }
    ReaderSettingsStore.savePageTurnMode(getContext(this), mode).catch((e: Error) => {
      console.error('保存翻页方式失败:', e);
    });
  }

  setReaderPageTurnAnimationType(index: number): void {
    const types = this.pageTurnAnimationTypes();
    const type = index >= 0 && index < types.length ? types[index] : ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE;
    this.readerPageTurnAnimationType = this.normalizePageTurnAnimationType(type);
    ReaderSettingsStore.savePageTurnAnimationType(getContext(this), this.readerPageTurnAnimationType).catch((e: Error) => {
      console.error('保存翻页动画失败:', e);
    });
  }

  setReaderLandscapePageTurnAnimationType(index: number): void {
    const types = this.pageTurnAnimationTypes();
    const type = index >= 0 && index < types.length ? types[index] : ReaderSettingsStore.PAGE_TURN_ANIMATION_SLIDE;
    this.readerLandscapePageTurnAnimationType = this.normalizePageTurnAnimationType(type);
    ReaderSettingsStore.savePageTurnAnimationSplit(getContext(this), this.readerPageTurnAnimationSplit,
      this.readerLandscapePageTurnAnimationType).catch((e: Error) => {
        console.error('保存横屏翻页动画失败:', e);
      });
  }

  // 打开时横屏先沿用竖屏那份动画，之后各改各的。
  setReaderPageTurnAnimationSplit(enabled: boolean): void {
    if (this.readerPageTurnAnimationSplit === enabled) {
      return;
    }
    if (enabled) {
      this.readerLandscapePageTurnAnimationType = this.normalizePageTurnAnimationType(this.readerPageTurnAnimationType);
    }
    this.readerPageTurnAnimationSplit = enabled;
    ReaderSettingsStore.savePageTurnAnimationSplit(getContext(this), enabled,
      this.readerLandscapePageTurnAnimationType).catch((e: Error) => {
        console.error('保存横竖屏分开设置翻页动画失败:', e);
      });
  }

  doublePageScope(): number {
    return (this.readerLandscapeDoublePage ? ReaderInputKind.NOVEL : 0) |
      (this.comicDualPage ? ReaderInputKind.COMIC : 0) | (this.pdfDoublePage ? ReaderInputKind.PDF : 0);
  }

  loadDoublePageScope(): void {
    const context = getContext(this);
    const serial = ++this.doublePageSerial;
    Promise.all([ReaderComicSettingsStore.load(context), ReaderPdfSettingsStore.load(context)])
      .then((results): void => {
        if (serial !== this.doublePageSerial) return;
        this.comicDualPage = (results[0] as ReaderComicSettings).dualPage;
        this.pdfDoublePage = results[1].doublePage;
      })
      .catch((e: Error) => console.warn('读取双翻页设置失败:', e));
  }

  /** 小说（含 EPUB 文件排版）存全局阅读设置；漫画、PDF 改各自设置里的默认值，PDF 在阅读页给单本改过的以那本为准。 */
  toggleDoublePage(kind: number, on: boolean): void {
    const context = getContext(this);
    if (kind === ReaderInputKind.NOVEL) {
      this.setReaderLandscapeDoublePage(on);
      return;
    }
    // 先改界面，读出最新的整份设置改一项再存，不覆盖别处刚改的其它项。
    ++this.doublePageSerial;
    if (kind === ReaderInputKind.COMIC) {
      this.comicDualPage = on;
      ReaderComicSettingsStore.load(context).then((settings: ReaderComicSettings): Promise<void> => {
        settings.dualPage = on;
        return ReaderComicSettingsStore.save(context, settings);
      }).catch((e: Error) => console.error('保存漫画双翻页失败:', e));
    } else if (kind === ReaderInputKind.PDF) {
      this.pdfDoublePage = on;
      ReaderPdfSettingsStore.load(context).then((settings): Promise<void> => {
        settings.doublePage = on;
        return ReaderPdfSettingsStore.save(context, settings);
      }).catch((e: Error) => console.error('保存 PDF 双页失败:', e));
    }
  }

  setReaderLandscapeDoublePage(enabled: boolean): void {
    this.readerLandscapeDoublePage = enabled;
    ReaderSettingsStore.saveLandscapeDoublePage(getContext(this), enabled).catch((e: Error) => {
      console.error('保存双翻页设置失败:', e);
    });
  }

  screenOrientationOptions(): SelectOption[] {
    return [
      { value: '跟随系统' },
      { value: '强制竖屏' },
      { value: '强制横屏' }
    ];
  }

  screenOrientationValues(): string[] {
    return [
      ReaderSettingsStore.SCREEN_ORIENTATION_SYSTEM,
      ReaderSettingsStore.SCREEN_ORIENTATION_PORTRAIT,
      ReaderSettingsStore.SCREEN_ORIENTATION_LANDSCAPE
    ];
  }

  screenOrientationSelectedIndex(): number {
    const value = ReaderSettingsStore.normalizeScreenOrientation(this.readerScreenOrientation);
    const index = this.screenOrientationValues().indexOf(value);
    return index >= 0 ? index : 0;
  }

  setReaderScreenOrientationByIndex(index: number): void {
    const values = this.screenOrientationValues();
    this.readerScreenOrientation = index >= 0 && index < values.length ? values[index] :
      ReaderSettingsStore.SCREEN_ORIENTATION_SYSTEM;
    ReaderSettingsStore.saveScreenOrientation(getContext(this), this.readerScreenOrientation).catch((e: Error) => {
      console.error('保存阅读屏幕方向失败:', e);
    });
  }

  normalizePageTurnAnimationType(type: number): number {
    const value = ReaderPageTurnAnimation.resolveRetired(type);
    if (this.readerPageTurnMode === 0 && value === ReaderSettingsStore.PAGE_TURN_ANIMATION_3D) {
      return ReaderSettingsStore.PAGE_TURN_ANIMATION_STACK;
    }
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

  commentCardOptions(labels: string[]): SelectOption[] {
    return labels.map((label: string): SelectOption => ({ value: label }));
  }

  /** 热评卡片字体的选项：系统字体、跟随正文，再是已上传的字体。 */
  commentCardFontOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: '系统字体' }, { value: '跟随正文' }];
    this.customFonts.forEach((item: ReaderCustomFontItem): void => {
      options.push({ value: (item.sourceName || '').trim() || this.fileNameFromUri(item.filePath) });
    });
    return options;
  }

  commentCardFontFamilyOf(item: ReaderCustomFontItem): string {
    return item.familyName || ReaderFontHelper.normalizeFontFamily(item.filePath);
  }

  commentCardFontIndex(): number {
    const mode = this.readerCommentCardFont;
    if (!mode || mode === ReaderCommentCardSettings.FONT_SYSTEM) return 0;
    if (mode === ReaderCommentCardSettings.FONT_BODY) return 1;
    const index = this.customFonts.findIndex((item: ReaderCustomFontItem): boolean =>
      this.commentCardFontFamilyOf(item) === mode || ReaderFontHelper.normalizeFontFamily(item.filePath) === mode);
    // 选过的字体被删掉了：排版时按系统字体画，这里也显示系统字体。
    return index >= 0 ? index + 2 : 0;
  }

  selectCommentCardFont(index: number): void {
    const font = index >= 2 ? this.customFonts[index - 2] : undefined;
    const next = index === 1 ? ReaderCommentCardSettings.FONT_BODY :
      (font ? this.commentCardFontFamilyOf(font) : ReaderCommentCardSettings.FONT_SYSTEM);
    if (next === this.readerCommentCardFont) return;
    ReaderCommentCardSettings.saveFont(getContext(this), next).catch((error: Error) => {
      console.warn('保存热评卡片字体失败:', error);
    });
  }

  /**
   * “卡片字体”行。已上传的字体在页面显示后才读出来，选项要在这里现取：按值传给 selectItem 会一直停在读出之前的空列表。
   */
  @Builder
  commentCardFontItem() {
    SettingRow({ title: '卡片字体', description: '热评文字的字体；标签、昵称和点赞数仍用系统字体', showDivider: true }) {
      Select(this.commentCardFontOptions())
        .id('settings_comment_card_font_select')
        .selected(this.commentCardFontIndex())
        .value(this.optionValue(this.commentCardFontOptions(), this.commentCardFontIndex()))
        .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
        .optionFont({ family: this.applicationFontFamily })
        .selectedOptionFont({ family: this.applicationFontFamily })
        .fontColor(this.subTextColor())
        .backgroundColor(Color.Transparent)
        .arrowPosition(ArrowPosition.END)
        .padding({ left: 0, right: 0 })
        .borderRadius(16)
        .border({ width: 0 })
        .optionBgColor(Color.Transparent)
        .divider(null)
        .optionFontColor(this.primaryTextColor())
        .selectedOptionFontColor(this.accentColor())
        .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
        .menuBackgroundBlurStyle(BlurStyle.NONE)
        .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
        .onSelect((index: number) => {
          this.selectCommentCardFont(index);
        })
    }
  }

  /** “卡片字号”：标题行右侧是占正文字号的百分比，下面是滑块；拖动时只改显示，松手才保存（保存才重新排版）。 */
  @Builder
  commentCardSizeItem() {
    Column() {
      SettingRow({ title: '卡片字号', description: '热评文字相对正文的大小，默认 82%', showDivider: false }) {
        Text(`${ReaderCommentCardSettings.normalizeSize(this.readerCommentCardSize)}%`)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.accentColor())
          .fontFeature('"tnum" on')
      }
      Column({ space: 2 }) {
        Slider({ value: ReaderCommentCardSettings.normalizeSize(this.readerCommentCardSize),
          min: ReaderCommentCardSettings.SIZE_MIN, max: ReaderCommentCardSettings.SIZE_MAX,
          step: ReaderCommentCardSettings.SIZE_STEP })
          .id('settings_comment_card_size_slider')
          .width('100%')
          .selectedColor(this.accentColor())
          .blockColor(this.accentColor())
          // 只能拖动滑块调整，点到条上不跳值，防止上下滑动设置页时误触。
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .accessibilityText('卡片字号')
          .onChange((value: number, mode: SliderChangeMode) => {
            this.readerCommentCardSize = ReaderCommentCardSettings.normalizeSize(value);
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              ReaderCommentCardSettings.saveSize(getContext(this), value).catch((error: Error) => {
                console.warn('保存热评卡片字号失败:', error);
              });
            }
          })
        Row() {
          ForEach(['70%', '90%', '110%'], (label: string) => {
            Text(label).fontSize(AppFontSize.CAPTION).fontColor(this.subTextColor())
          }, (label: string) => label)
        }
        .width('100%')
        .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
    }
    .width('100%')
    .border({ width: { bottom: 0.5 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
  }

  /** 段评分组末尾的“面板高度”：标题行右侧是当前值，下面是小预览和滑块，拖到最右为铺满。 */
  @Builder
  commentPanelHeightItem() {
    Column() {
      SettingRow({ title: '面板高度', description: '点评论气泡打开的面板高度，打开后仍可上拉到全屏；平板和手机横屏时面板靠右、占满高度', showDivider: false }) {
        Text(ReaderCommentCardSettings.panelHeightLabel(this.readerCommentPanelHeight))
          .fontSize(AppFontSize.BODY)
          .fontColor(this.accentColor())
          .fontFeature('"tnum" on')
      }
      Row({ space: AppSpacing.MD }) {
        // 小预览：竖着的屏幕，底部色块是面板盖住的部分。
        Stack({ alignContent: Alignment.Bottom }) {
          Column()
            .width('100%')
            .height(ReaderCommentCardSettings.isPanelFull(this.readerCommentPanelHeight) ? '92%' :
              `${ReaderCommentCardSettings.normalizePanelHeight(this.readerCommentPanelHeight)}%`)
            .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
            .border({ width: { top: 1.5 }, color: this.accentColor() })
            .animation({ duration: 160, curve: Curve.EaseOut })
        }
        .width(24)
        .height(42)
        .borderRadius(6)
        .border({ width: 1.5, color: this.subTextColor() })
        .backgroundColor(this.inputColor())
        .clip(true)
        .accessibilityLevel('no')
        Column({ space: 2 }) {
          Slider({ value: this.readerCommentPanelHeight, min: ReaderCommentCardSettings.PANEL_MIN,
            max: ReaderCommentCardSettings.PANEL_FULL, step: ReaderCommentCardSettings.PANEL_STEP })
            .id('settings_comment_panel_height_slider')
            .width('100%')
            .selectedColor(this.accentColor())
            .blockColor(this.accentColor())
            // 只能拖动滑块调整，点到条上不跳值，防止上下滑动设置页时误触。
            .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
            .accessibilityText('面板高度')
            .onChange((value: number, mode: SliderChangeMode) => {
              this.readerCommentPanelHeight = ReaderCommentCardSettings.normalizePanelHeight(value);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                ReaderCommentCardSettings.savePanelHeight(getContext(this), value).catch((error: Error) => {
                  console.warn('保存评论面板高度失败:', error);
                });
              }
            })
          Row() {
            ForEach(['35%', '50%', '65%', '80%', '铺满'], (label: string) => {
              Text(label).fontSize(AppFontSize.CAPTION).fontColor(this.subTextColor())
            }, (label: string) => label)
          }
          .width('100%')
          .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
          .justifyContent(FlexAlign.SpaceBetween)
        }
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  /** 传 -1 的项保持不变。 */
  setReaderCommentCard(style: number, maxPerPage: number, lines: number, chapter: number): void {
    this.saveReaderCommentCard(ReaderCommentCardSettings.withCard(this.readerCommentCard, style, maxPerPage, lines,
      chapter));
  }

  /** 段评用气泡、画线还是不显示。 */
  setReaderCommentEntry(entry: number): void {
    if (ReaderCommentCardSettings.entry(this.readerCommentCard) === entry) return;
    this.saveReaderCommentCard(ReaderCommentCardSettings.withEntry(this.readerCommentCard, entry));
  }

  readerCommentOpensFull(): boolean {
    return ReaderCommentCardSettings.opensFull(this.readerCommentOpen, this.readerCommentCard);
  }

  setReaderCommentOpen(full: boolean): void {
    if (this.readerCommentOpensFull() === full) return;
    ReaderCommentCardSettings.saveOpen(getContext(this),
      ReaderCommentCardSettings.withOpen(this.readerCommentOpen, this.readerCommentCard, full)).catch((error: Error) => {
      console.warn('保存评论打开方式失败:', error);
    });
  }

  setReaderCommentLineTier(tier: string): void {
    const settings = ReaderCommentLine.decode(this.readerCommentLine);
    ReaderCommentCardSettings.saveLine(getContext(this), ReaderCommentLine.encode(tier, settings.style, settings.color))
      .catch((error: Error) => {
        console.warn('保存段评画线设置失败:', error);
      });
  }

  saveReaderCommentCard(next: string): void {
    if (next === ReaderCommentCardSettings.normalize(this.readerCommentCard)) return;
    ReaderCommentCardSettings.save(getContext(this), next).catch((error: Error) => {
      console.warn('保存段评显示设置失败:', error);
    });
  }

  saveReaderInteractionSettings(): void {
    ReaderSettingsStore.saveReadingInteractionSettings(
      getContext(this),
      this.readerScreenTimeoutMinutes,
      this.readerExtendToStatusBar,
      this.readerLongPressSelectText
    ).catch((e: Error) => {
      console.error('保存阅读交互设置失败:', e);
    });
  }

  toggleReaderInputScope(key: string, kind: number, on: boolean): void {
    ReaderInputScopes.toggle(getContext(this), key, kind, on).catch((e: Error) => {
      console.error('保存按键翻页设置失败:', e);
    });
  }

  toggleWatchTurn(kind: number, on: boolean): void {
    ReaderInputScopes.toggle(getContext(this), ReaderInputScopes.KEY_WATCH_TURN, kind, on).then((): void => {
      WatchRemoteBridge.sync(getContext(this));
      this.refreshWatchRemoteStatus();
    }).catch((e: Error) => {
      console.error('保存手表翻页设置失败:', e);
    });
  }

  /** 手表翻页打开时查一次连接与安装状态；关着时不查，免得没有手表的人看到无关提示。 */
  refreshWatchRemoteStatus(): void {
    const serial = ++this.watchRemoteStatusSerial;
    if (!WATCH_TURN_AVAILABLE || this.readerWatchTurnScope === 0) {
      this.watchRemoteStatus = null;
      return;
    }
    WatchRemoteBridge.queryStatus(getContext(this)).then((status: WatchRemoteStatus): void => {
      if (serial === this.watchRemoteStatusSerial) this.watchRemoteStatus = status;
    });
  }

  @Builder
  watchRemoteStatusRow() {
    Column({ space: 2 }) {
      if (this.watchRemoteStatus && this.watchRemoteStatus.deviceName) {
        Text(this.watchRemoteStatus.deviceName)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.primaryTextColor())
      }
      Text(this.watchRemoteStatus ? this.watchRemoteStatus.text : '正在查找手表…')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.watchRemoteStatus?.kind === WatchRemoteStatusKind.OK ? this.accentColor() :
          this.subTextColor())
    }
    .width('calc(100% - 32vp)')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.SM, bottom: AppSpacing.SM })
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
    .borderRadius(12)
    .border({ width: 0.5, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
  }

  setReaderEyeTurnEnabled(enabled: boolean): void {
    const serial = ++this.readerEyePermissionRequestSerial;
    if (!enabled) {
      this.readerEyeTurnEnabled = false;
      this.saveReaderEyeTurnSettings();
      return;
    }
    EyeTurnController.requestPermission(getContext(this) as common.UIAbilityContext)
      .then((granted: boolean): void => {
        if (serial !== this.readerEyePermissionRequestSerial) return;
        this.readerEyeTurnEnabled = granted;
        this.saveReaderEyeTurnSettings();
        if (!granted) {
          HdsFeedback.showToast('需要相机权限才能使用眼动翻页');
          return;
        }
        if (!this.readerEyeTurnPortraitCalibration && !this.readerEyeTurnLandscapeCalibration) {
          HdsFeedback.showToast('已开启，请进入正文阅读设置完成眼动校准');
        }
      })
      .catch((error: Error): void => {
        if (serial !== this.readerEyePermissionRequestSerial) return;
        this.readerEyeTurnEnabled = false;
        this.saveReaderEyeTurnSettings();
        HdsFeedback.showToast(`眼动翻页启用失败：${error.message}`);
      });
  }

  saveReaderEyeTurnSettings(): void {
    ReaderSettingsStore.saveEyeTurnSettings(
      getContext(this),
      this.readerEyeTurnEnabled,
      this.readerEyeTurnPortraitCalibration,
      this.readerEyeTurnLandscapeCalibration,
      this.readerEyeTurnPreviousEnabled,
      this.readerEyeTurnNextEnabled,
      this.readerEyeTurnPreviousDwellMs,
      this.readerEyeTurnNextDwellMs
    ).catch((error: Error): void => {
      console.warn('保存眼动翻页设置失败:', error.message);
    });
  }

  setReaderEyeTurnDirectionEnabled(previous: boolean, enabled: boolean): void {
    if (previous) this.readerEyeTurnPreviousEnabled = enabled;
    else this.readerEyeTurnNextEnabled = enabled;
    this.saveReaderEyeTurnSettings();
  }

  readerEyeDwellOptions(): SelectOption[] {
    return [
      { value: '0.5秒' },
      { value: '0.65秒' },
      { value: '0.85秒' },
      { value: '1.1秒' },
      { value: '1.4秒' }
    ];
  }

  readerEyeDwellValues(): number[] {
    return [500, 650, 850, 1100, 1400];
  }

  readerEyeDwellSelectedIndex(value: number): number {
    const values = this.readerEyeDwellValues();
    let selected = 0;
    let distance = Number.MAX_SAFE_INTEGER;
    for (let index = 0; index < values.length; index++) {
      const nextDistance = Math.abs(values[index] - value);
      if (nextDistance < distance) {
        selected = index;
        distance = nextDistance;
      }
    }
    return selected;
  }

  setReaderEyeDwell(previous: boolean, index: number): void {
    const values = this.readerEyeDwellValues();
    const value = index >= 0 && index < values.length ? values[index] : 850;
    if (previous) {
      this.readerEyeTurnPreviousDwellMs = value;
    } else {
      this.readerEyeTurnNextDwellMs = value;
    }
    this.saveReaderEyeTurnSettings();
  }

  readerEyeCalibrationSummary(): string {
    // The old heuristic and the new model keep separate calibrations; show the one in use.
    const model = this.readerEyeTurnModelEnabled;
    const portrait = (model ? this.readerEyeTurnModelPortraitCalibration : this.readerEyeTurnPortraitCalibration) ?
      '已校准' : '未校准';
    const landscape = (model ? this.readerEyeTurnModelLandscapeCalibration : this.readerEyeTurnLandscapeCalibration) ?
      '已校准' : '未校准';
    return `${model ? '新版模型 · ' : ''}竖屏 ${portrait} · 横屏 ${landscape}`;
  }

  setReaderEyeTurnModelEnabled(enabled: boolean): void {
    this.readerEyeTurnModelEnabled = enabled;
    ReaderSettingsStore.saveEyeTurnModelSettings(getContext(this), enabled,
      this.readerEyeTurnModelPortraitCalibration, this.readerEyeTurnModelLandscapeCalibration)
      .catch((error: Error): void => {
        console.warn('保存眼动翻页新版模型设置失败:', error.message);
      });
  }

  setReaderScreenTimeoutMinutes(minutes: number): void {
    this.readerScreenTimeoutMinutes = ReaderSettingsStore.normalizeScreenTimeoutMinutes(minutes);
    this.saveReaderInteractionSettings();
  }

  setReaderExtendToStatusBar(enabled: boolean): void {
    this.readerExtendToStatusBar = enabled;
    this.saveReaderInteractionSettings();
    this.syncBars();
  }

  setReaderAiProcessingIndicatorEnabled(enabled: boolean): void {
    this.readerAiProcessingIndicatorEnabled = enabled;
    ReaderSettingsStore.saveAiProcessingIndicatorEnabled(getContext(this), enabled).catch((error: Error): void => {
      console.error('保存 AI 处理标识设置失败:', error);
      HdsFeedback.showToast('AI处理标识设置保存失败');
    });
  }

  setReaderScrollTapTurn(enabled: boolean): void {
    this.readerScrollTapTurn = enabled;
    ReaderSettingsStore.saveScrollTapTurn(getContext(this), enabled).catch((e: Error) => {
      console.error('保存滚动阅读点击翻屏设置失败:', e);
    });
  }

  setReaderQuickBookmarkEnabled(enabled: boolean): void {
    this.readerQuickBookmarkEnabled = enabled;
    ReaderSettingsStore.saveQuickBookmarkEnabled(getContext(this), enabled).catch((e: Error) => {
      console.error('保存快速添加书签设置失败:', e);
    });
  }

  setReaderFrontPageEnabled(enabled: boolean): void {
    this.readerFrontPageEnabled = enabled;
    ReaderSettingsStore.saveFrontPageEnabled(getContext(this), enabled).catch((e: Error) => {
      console.error('保存书封扉页设置失败:', e);
    });
  }

  setReaderChapterEndEnabled(enabled: boolean): void {
    this.readerChapterEndEnabled = enabled;
    ReaderSettingsStore.saveChapterEndCardEnabled(getContext(this), enabled).catch((e: Error) => {
      console.error('保存章末卡片设置失败:', e);
    });
  }

  setReaderEpubFileLayout(enabled: boolean): void {
    this.readerEpubFileLayout = enabled;
    ReaderSettingsStore.saveEpubFileLayout(getContext(this), enabled).catch((e: Error) => {
      console.error('保存 EPUB 文件排版设置失败:', e);
    });
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  inputColor(): string {
    return ThemeRuntime.inputColor(this.appDarkMode);
  }

  settingsDividerColor(): string {
    return ThemeRuntime.hairlineColor(this.appDarkMode);
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  /** Use one deterministic menu material for settings Select controls on API 26+. */
  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
  }

  previewBackgroundColor(): string {
    return this.currentReaderTheme().backgroundColor;
  }

  previewBackgroundImage(): ResourceStr {
    return this.currentReaderTheme().backgroundImageUri || '';
  }

  previewBackgroundImageSize(): ImageSize {
    const fit = this.currentReaderTheme().backgroundImageFit;
    return fit === 'contain' ? ImageSize.Contain : (fit === 'fill' ? ImageSize.FILL : ImageSize.Cover);
  }

  previewTitleColor(): string {
    return this.currentReaderTheme().textColor;
  }

  previewTextColor(): string {
    return this.currentReaderTheme().textColor;
  }

  previewSubTextColor(): string {
    return this.currentReaderTheme().subTextColor;
  }

  effectivePreviewThemeIndex(): number {
    return this.currentReaderThemeIndex();
  }

  currentReaderThemeIndex(): number {
    return this.appDarkMode ? this.readerDarkThemeIndex : this.readerLightThemeIndex;
  }

  currentCustomThemeBackgroundColor(): string {
    return this.currentCustomThemeScheme().backgroundColor;
  }

  currentCustomThemeTextColor(): string {
    return this.currentCustomThemeScheme().textColor;
  }

  customThemeData(): ReaderCustomThemeData {
    return ReaderCustomThemeHelper.parse(
      this.readerCustomThemesRaw,
      this.readerLightCustomThemeBackgroundColor,
      this.readerLightCustomThemeTextColor,
      this.readerDarkCustomThemeBackgroundColor,
      this.readerDarkCustomThemeTextColor
    );
  }

  currentCustomThemeScheme(): ReaderCustomThemeScheme {
    return ReaderCustomThemeHelper.selected(this.customThemeData(), this.appDarkMode);
  }

  currentCustomThemeSchemes(): ReaderCustomThemeScheme[] {
    return ReaderCustomThemeHelper.schemesForMode(this.customThemeData(), this.appDarkMode);
  }

  currentCustomThemeSelectedIndex(): number {
    const schemes = this.currentCustomThemeSchemes();
    const selectedId = this.currentCustomThemeScheme().id;
    const index = schemes.findIndex((item: ReaderCustomThemeScheme) => item.id === selectedId);
    return Math.max(0, index);
  }

  customThemeOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (const item of this.currentCustomThemeSchemes()) {
      const option: SelectOption = { value: item.name };
      options.push(option);
    }
    return options;
  }

  persistCustomThemeData(data: ReaderCustomThemeData): void {
    const selected = ReaderCustomThemeHelper.selected(data, this.appDarkMode);
    if (this.appDarkMode) {
      this.readerDarkCustomThemeBackgroundColor = selected.backgroundColor;
      this.readerDarkCustomThemeTextColor = selected.textColor;
    } else {
      this.readerLightCustomThemeBackgroundColor = selected.backgroundColor;
      this.readerLightCustomThemeTextColor = selected.textColor;
    }
    this.readerCustomThemesRaw = ReaderCustomThemeHelper.stringify(data);
    this.saveReaderThemeSettings();
  }

  currentReaderThemes(): ReaderThemeItem[] {
    const custom = this.currentCustomThemeScheme();
    return ReaderThemeHelper.themes(this.appDarkMode, custom.backgroundColor, custom.textColor,
      this.currentCustomThemeBackgroundImageUri(), custom.backgroundImageFit, custom.backgroundImagePosition,
      custom.backgroundImageGap);
  }

  currentReaderTheme(): ReaderThemeItem {
    const custom = this.currentCustomThemeScheme();
    // 读一下 revision：主题包整图背景的显示方式改了以后预览跟着刷新。
    return this.readerBackgroundDisplayRevision < 0 ? new ReaderThemeItem() : ReaderThemeHelper.themeAt(
      this.appDarkMode,
      this.currentReaderThemeIndex(),
      custom.backgroundColor,
      custom.textColor,
      this.currentCustomThemeBackgroundImageUri(),
      custom.backgroundImageFit,
      custom.backgroundImagePosition,
      custom.backgroundImageGap
    );
  }

  isDarkHexColor(color: string): boolean {
    const normalized = (color || '').trim();
    if (!/^#[0-9a-fA-F]{6}$/.test(normalized)) {
      return this.appDarkMode;
    }
    const red = parseInt(normalized.substring(1, 3), 16);
    const green = parseInt(normalized.substring(3, 5), 16);
    const blue = parseInt(normalized.substring(5, 7), 16);
    return red * 0.299 + green * 0.587 + blue * 0.114 < 128;
  }

  normalizeColor(color: string, fallback: string): string {
    return HexColor.normalize(color, fallback, '#333333');
  }

  syncBars(): void {
    if (this.isNovelSection() && this.showNovelStyleEditor) {
      syncSystemBars(getContext(this), this.isDarkHexColor(this.previewBackgroundColor()),
        this.previewBackgroundColor(), this.readerExtendToStatusBar);
    } else {
      syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
    }
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }


  onSystemDialogFlagChanged(): void {
    if (!this.showTapZoneSettings) this.tapZoneDialogSession.close(this.getUIContext());
  }

  presentTapZoneSettings(): void {
    this.showTapZoneSettings = true;
    this.tapZoneDialogSession.open(this.getUIContext(), (): void => {
      this.tapZoneSettingsContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示点击区域设置弹窗失败:'
    });
  }

  @Builder
  tapZoneSettingsContent() {
    TapZoneSettingsDialogContent({
      onDone: (): void => {
        this.showTapZoneSettings = false;
        this.tapZoneDialogSession.close(this.getUIContext());
      }
    })
  }

  @Builder
  fontSettingPanel() {
    Row() {
      Text('字体设置')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
        .layoutWeight(1)

      Select(this.readerFontOptions())
        .selected(this.readerFontSelectedIndex())
        .value(this.readerFontValue())
        .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
        .optionFont({ family: this.applicationFontFamily })
        .selectedOptionFont({ family: this.applicationFontFamily })
        .fontColor(this.subTextColor())
        .backgroundColor(Color.Transparent)
        .arrowPosition(ArrowPosition.END)
        .padding({ left: 0, right: 0 })
        .borderRadius(16)
        .border({ width: 0 })
        .optionBgColor(Color.Transparent)
        .divider(null)
        .optionFontColor(this.primaryTextColor())
        .selectedOptionFontColor(this.accentColor())
        .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
        .menuBackgroundBlurStyle(BlurStyle.NONE)
        .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
        .onSelect((index: number) => {
          if (index >= this.remoteFontStart()) {
            this.selectRemoteFont(index - this.remoteFontStart(), (customIndex: number) => {
              this.selectReaderFontByIndex(customIndex + this.customFontOptionStart());
            });
            return;
          }
          this.selectReaderFontByIndex(index);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })
    .backgroundColor(this.cardColor())
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  customFontEntryItem() {
    Row() {
      Text('自定义字体')
        .fontColor(this.primaryTextColor())
        .fontSize(AppFontSize.BODY_LARGE)
        .layoutWeight(1)
      Text('上传 / 删除')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .margin({ right: AppSpacing.MD })
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(18)
        .fontColor([this.subTextColor()])
    }
    .width('100%')
    .height(56)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    .backgroundColor(this.cardColor())
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      router.pushUrl({ url: 'pages/CustomFontManager' });
    })
  }

  @Builder
  readerFontEntryItem() {
    SettingNavRow({
      title: '阅读字体',
      description: '正文、标题、正则样式',
      onTap: () => {
        router.pushUrl({ url: 'pages/ReaderFontSettings' });
      }
    })
  }

  @Builder
  readerReplaceRulesEntryItem() {
    SettingNavRow({
      title: '替换净化',
      description: '正文与章节标题的替换规则',
      onTap: () => {
        router.pushUrl({ url: 'pages/ReaderReplaceRules' });
      }
    })
    SettingNavRow({
      title: 'TXT 目录规则',
      description: '本地 TXT 怎样识别章节标题',
      showDivider: false,
      onTap: () => {
        router.pushUrl({ url: 'pages/TxtTocRules' });
      }
    })
  }

  /** 隔空滑动翻页没有开关（原因见 ReaderAirSwipeGuideRow），这里和阅读页的设置面板一样只说明怎么用。 */
  @Builder
  airSwipeGuideItem() {
    SettingRow({ title: '隔空滑动翻页', description: '看小说、漫画时不碰屏幕也能翻页，要先在系统里打开“隔空滑动屏幕”' }) {
      Button('怎么用')
        .height(36)
        .fontSize(AppFontSize.BODY)
        .backgroundColor(this.buttonColor())
        .fontColor(ThemeRuntime.onAccentColor())
        .margin({ left: AppSpacing.LG })
        .onClick(() => {
          this.presentAirSwipeGuide();
        })
    }
  }

  presentAirSwipeGuide(): void {
    this.airSwipeGuideSession.open(this.getUIContext(), (): void => {
      this.airSwipeGuideContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示隔空滑动翻页说明失败:'
    });
  }

  @Builder
  airSwipeGuideContent() {
    ReaderAirSwipeGuideContent({
      onDone: (): void => this.airSwipeGuideSession.close(this.getUIContext())
    })
  }

  @Builder
  tapZoneSettingItem() {
    SettingRow({ title: '点击区域动作', description: this.tapZoneSummaryText() }) {
      Button('配置')
        .height(36)
        .fontSize(AppFontSize.BODY)
        .backgroundColor(this.buttonColor())
        .fontColor(ThemeRuntime.onAccentColor())
        .margin({ left: AppSpacing.LG })
        .onClick(() => {
          this.presentTapZoneSettings();
        })
    }
  }



  @Builder
  readerThemePanel() {
    Column({ space: AppSpacing.LG }) {
      Row({ space: AppSpacing.XS }) {
        ForEach(this.currentReaderThemes(), (theme: ReaderThemeItem, index: number) => {
          Column({ space: AppSpacing.SM }) {
            Text(index === ReaderThemeHelper.CUSTOM_THEME_INDEX ? '自' :
              (index === ReaderThemeHelper.APP_THEME_INDEX ? '主' : ''))
              .fontSize(AppFontSize.BODY)
              .fontColor(theme.textColor)
              .textAlign(TextAlign.Center)
              .width(44)
              .height(44)
              .borderRadius(22)
              .backgroundColor(theme.backgroundColor)
              .backgroundImage(theme.backgroundImageUri || '', ImageRepeat.NoRepeat)
              .backgroundImageSize(ImageSize.Cover)
              .border({
                width: this.currentReaderThemeIndex() === index ? 3 : 1,
                color: this.currentReaderThemeIndex() === index ? this.accentColor() : '#22000000'
              })
            Text(theme.name)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
          }
          .layoutWeight(1)
          .onClick(() => {
            this.setReaderThemeIndex(index);
          })
        }, (theme: ReaderThemeItem) =>
          `${theme.name}_${theme.backgroundColor}_${theme.textColor}_${theme.backgroundAssetId}_${theme.backgroundImageUri}_${theme.backgroundImageFit}`)
      }
      .width('100%')

      if (this.currentReaderThemeIndex() === ReaderThemeHelper.APP_THEME_INDEX &&
        this.currentReaderTheme().backgroundDisplayKey) {
        ReaderBackgroundDisplayControl({
          fit: this.currentReaderTheme().backgroundImageFit,
          cropPosition: this.currentReaderTheme().backgroundImagePosition,
          gap: this.currentReaderTheme().backgroundImageGap,
          imageUri: this.currentReaderTheme().backgroundImageUri,
          defaultFit: ReaderThemeHelper.packDefaultDisplay(this.currentReaderTheme().backgroundAssetId).fit,
          overridden: this.appThemeBackgroundDisplayOverridden(),
          hint: '按主题记住，只在这台设备上生效',
          dark: this.appDarkMode,
          textColor: this.primaryTextColor(),
          subTextColor: this.subTextColor(),
          accentColor: this.accentColor(),
          onChange: (display: ReaderBackgroundDisplay, commit: boolean): void => {
            this.setAppThemeBackgroundDisplay(display, commit);
          },
          onReset: (): void => {
            this.setAppThemeBackgroundDisplay(null, true);
          }
        })
      }

      if (this.currentReaderThemeIndex() === ReaderThemeHelper.CUSTOM_THEME_INDEX) {
        Column({ space: AppSpacing.MD }) {
          Row({ space: AppSpacing.MD }) {
            Select(this.customThemeOptions())
              .selected(this.currentCustomThemeSelectedIndex())
              .value(this.currentCustomThemeScheme().name)
              .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
              .optionFont({ family: this.applicationFontFamily })
              .selectedOptionFont({ family: this.applicationFontFamily })
              .fontColor(this.subTextColor())
              .backgroundColor(Color.Transparent)
              .arrowPosition(ArrowPosition.START)
              .padding({ left: 0, right: 0 })
              .borderRadius(16)
              .border({ width: 0 })
              .layoutWeight(1)
              .divider(null)
              .optionBgColor(Color.Transparent)
              .optionFontColor(this.primaryTextColor())
              .selectedOptionFontColor(this.accentColor())
              .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
              .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
              .menuBackgroundBlurStyle(BlurStyle.NONE)
              .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
              .onSelect((index: number) => {
                this.selectCustomTheme(index);
              })
            Button('新增')
              .height(36)
              .fontSize(AppFontSize.BODY)
              .backgroundColor(this.buttonColor())
              .fontColor(ThemeRuntime.onAccentColor())
              .onClick(() => {
                this.addCustomTheme();
              })
            Button('删除')
              .height(36)
              .fontSize(AppFontSize.BODY)
              .backgroundColor(this.inputColor())
              .fontColor(this.primaryTextColor())
              .onClick(() => {
                this.deleteCurrentCustomTheme();
              })
          }
          .width('100%')
          TextInput({ text: this.customThemeNameDraft, placeholder: '输入方案名称' })
            .fontSize(AppFontSize.BODY)
            .fontColor(this.primaryTextColor())
            .height(36)
            .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
            .backgroundColor(this.inputColor())
            .borderRadius(ThemeRuntime.mediumRadius())
            .onChange((value: string) => {
              this.customThemeNameDraft = value.substring(0, 20);
            })
            .onSubmit(() => {
              this.renameCurrentCustomTheme(this.customThemeNameDraft);
            })
            .onBlur(() => {
              this.renameCurrentCustomTheme(this.customThemeNameDraft);
            })
          Row() {
            Text('背景设置')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.primaryTextColor())
            Blank()
            Select([{ value: '背景色' }, { value: '背景图片' }])
              .selected(this.currentCustomThemeBackgroundTypeIndex())
              .value(this.currentCustomThemeBackgroundTypeIndex() === 1 ? '背景图片' : '背景色')
              .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
              .optionFont({ family: this.applicationFontFamily })
              .selectedOptionFont({ family: this.applicationFontFamily })
              .fontColor(this.subTextColor())
              .backgroundColor(Color.Transparent)
              .arrowPosition(ArrowPosition.END)
              .padding({ left: 0, right: 0 })
              .borderRadius(16)
              .border({ width: 0 })
              .optionBgColor(Color.Transparent)
              .divider(null)
              .optionFontColor(this.primaryTextColor())
              .selectedOptionFontColor(this.accentColor())
              .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
              .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
              .menuBackgroundBlurStyle(BlurStyle.NONE)
              .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
              .onSelect((index: number) => {
                this.setCurrentCustomThemeBackgroundType(index);
              })
          }
          .width('100%')
          if (this.currentCustomThemeBackgroundTypeIndex() === 0) {
            AdaptiveColorPicker({
              value: this.currentCustomThemeBackgroundColor(),
              placeholder: this.currentCustomThemeBackgroundColor(),
              appDarkMode: this.appDarkMode,
              accentColor: this.accentColor(),
              optionTitle: '背景颜色',
              onColorChange: (value: string) => {
                this.setCurrentThemeBackgroundColor(value);
              }
            })
          } else {
            Row({ space: AppSpacing.MD }) {
              Button(this.currentCustomThemeScheme().backgroundImageUri ? '更换背景图片' : '选择背景图片')
                .height(36)
                .fontSize(AppFontSize.BODY)
                .backgroundColor(this.buttonColor())
                .fontColor(ThemeRuntime.onAccentColor())
                .onClick(() => {
                  this.chooseCurrentCustomThemeImage();
                })
              if (this.currentCustomThemeScheme().backgroundImageUri) {
                Button('移除图片')
                  .height(36)
                  .fontSize(AppFontSize.BODY)
                  .backgroundColor(this.inputColor())
                  .fontColor(this.primaryTextColor())
                  .onClick(() => {
                    this.clearCurrentCustomThemeImage();
                  })
              }
            }
            .width('100%')
            if (this.currentCustomThemeScheme().backgroundImageUri) {
              ReaderBackgroundDisplayControl({
                fit: this.currentCustomThemeScheme().backgroundImageFit,
                cropPosition: this.currentCustomThemeScheme().backgroundImagePosition,
                gap: this.currentCustomThemeScheme().backgroundImageGap,
                imageUri: this.currentCustomThemeScheme().backgroundImageUri,
                dark: this.appDarkMode,
                textColor: this.primaryTextColor(),
                subTextColor: this.subTextColor(),
                accentColor: this.accentColor(),
                onChange: (display: ReaderBackgroundDisplay, commit: boolean): void => {
                  this.setCurrentCustomThemeDisplay(display, commit);
                }
              })
            }
          }
          AdaptiveColorPicker({
            value: this.currentCustomThemeTextColor(),
            placeholder: this.currentCustomThemeTextColor(),
            appDarkMode: this.appDarkMode,
            accentColor: this.accentColor(),
            optionTitle: '文字颜色',
            allowAlpha: true,
            onColorChange: (value: string) => {
              this.setCurrentThemeTextColor(value);
            }
          })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.XL })
    .backgroundColor(this.showNovelStyleEditor ? Color.Transparent : this.cardColor())
  }

  @Builder
  typographyStepper() {
    Row({ space: AppSpacing.MD }) {
      Select(this.typographySettingOptions())
        .selected(this.typographySettingIndex)
        .value(this.typographySettingTitle())
        .font({ size: AppFontSize.BODY_LARGE, family: this.applicationFontFamily })
        .optionFont({ family: this.applicationFontFamily })
        .selectedOptionFont({ family: this.applicationFontFamily })
        .fontColor(this.subTextColor())
        .backgroundColor(Color.Transparent)
        .arrowPosition(ArrowPosition.START)
        .padding({ left: 0, right: 0 })
        .borderRadius(16)
        .border({ width: 0 })
        .optionBgColor(Color.Transparent)
        .divider(null)
        .optionFontColor(this.primaryTextColor())
        .selectedOptionFontColor(this.accentColor())
        .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
        .menuBackgroundBlurStyle(BlurStyle.NONE)
        .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
        .onSelect((index: number) => {
          this.showTypographyValueInput = false;
          this.typographySettingIndex = Math.max(0, Math.min(index, this.typographySettingOptions().length - 1));
        })
      Blank()
        .layoutWeight(1)
      this.settingsSliderStepButton($r('sys.symbol.minus'), `减小${this.typographySettingTitle()}`,
        this.currentTypographySettingValue() > this.typographySettingMin(), () => {
          this.adjustCurrentTypographySetting(-1);
        })
      if (this.showTypographyValueInput) {
        TextInput({ text: this.typographyValueDraft, placeholder: `${this.currentTypographySettingValue()}` })
          .type(InputType.Number)
          .enterKeyType(EnterKeyType.Done)
          .defaultFocus(true)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .width(52)
          .height(36)
          .padding(0)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.inputColor())
          .borderRadius(ThemeRuntime.mediumRadius())
          .onChange((value: string) => {
            this.typographyValueDraft = value.replace(/[^0-9]/g, '').substring(0, 3);
          })
          .onSubmit(() => {
            this.applyTypographyValueInput();
          })
          .onBlur(() => {
            this.applyTypographyValueInput();
          })
      } else {
        Text(`${this.currentTypographySettingValue()}`)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .width(52)
          .height(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.openTypographyValueInput();
          })
      }
      this.settingsSliderStepButton($r('sys.symbol.plus'), `增加${this.typographySettingTitle()}`,
        this.currentTypographySettingValue() < this.typographySettingMax(), () => {
          this.adjustCurrentTypographySetting(1);
        })
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })
    .backgroundColor(this.cardColor())
    .border({ width: { bottom: 0.5 }, color: this.settingsDividerColor() })
    .alignItems(VerticalAlign.Center)
    if (this.typographySettingIndex === ReaderTypographyField.FONT_WEIGHT) {
      Text(ReaderFontWeight.HELP)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.SM })
    }
  }

  @Builder
  readerHeaderFooterSettingsPanel() {
    ReaderHeaderFooterSettings({
      dark: this.appDarkMode,
      modeDark: this.appDarkMode,
      textColor: this.primaryTextColor(),
      subTextColor: this.subTextColor(),
      accentColor: this.accentColor(),
      switchColor: this.buttonColor(),
      menuColor: ThemeRuntime.dropdownPanelColor(this.appDarkMode),
      cardStyle: true,
      dividerColor: this.settingsDividerColor(),
      onChanged: (headerEnabled: boolean, footerEnabled: boolean, infoBarConfig: string): void => {
        this.saveReaderChromeSettings(headerEnabled, footerEnabled, infoBarConfig);
      }
    })
  }

  @Builder
  settingsSliderStepButton(icon: Resource, accessibilityText: string, enabled: boolean, action: () => void) {
    ImmersiveBackButton({
      icon: icon,
      accessibilityLabel: accessibilityText,
      iconColor: this.primaryTextColor(),
      disabledIconColor: this.subTextColor(),
      darkMode: this.appDarkMode,
      buttonEnabled: enabled,
      buttonSize: 34,
      containerWidth: 34,
      containerHeight: 34,
      startInset: 0,
      compactLayout: true,
      onBack: action
    })
  }


  @Builder
  eyeTurnCalibrationStatusItem() {
    SettingRow({
      title: '眼动校准',
      description: this.readerEyeCalibrationSummary(),
      showDivider: false,
      onTap: (): void => {
        HdsFeedback.showToast('请打开任意书籍，在正文阅读设置中点击“眼动校准”');
      }
    }) {
      Text('在正文内校准')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.accentColor())
        .margin({ left: AppSpacing.LG })
    }
  }

  /** 排版与主题的关系：跟随时每套主题各记一份排版，不跟随时所有主题共用；另有恢复预设与跨主题复制。 */
  @Builder
  typographyThemeSection() {
    this.sectionTitle('排版与主题')
    Column() {
      SettingSwitchRow({
        title: '排版跟随主题',
        description: this.typographyFollowsTheme ?
          `每套主题各记一套排版，换主题一起换；翻页、点按区域等阅读设置所有主题共用。当前排版记在「${this.typographyThemeName}」` :
          '所有主题共用排版，换主题只换阅读背景；翻页、点按区域等阅读设置始终共用',
        isOn: this.typographyFollowsTheme,
        onChange: (enabled: boolean): void => {
          this.setTypographyFollowsTheme(enabled);
        }
      })
      SettingNavRow({ title: '恢复主题预设', description: '字号、间距、边距用主题预设，页眉页脚和字体等回到默认',
        onTap: () => { this.confirmRestoreThemePreset(); } })
      SettingRow({ title: '从其他主题复制排版', description: this.typographyCopySources.length > 0 ?
        '把那套主题的排版连同页眉页脚和字体用过来' : '还没有其他主题保存过排版' }) {
        ForEach(this.typographyCopySources.length > 0 ? [this.typographyCopyRevision] : [], () => {
          Select(this.typographyCopySources.map((source: TypographyThemeOption): SelectOption => {
            const option: SelectOption = { value: source.name };
            return option;
          }))
            .id('settings_reader_typography_copy_select')
            .selected(-1)
            .value('选择主题')
            .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
            .optionFont({ family: this.applicationFontFamily })
            .selectedOptionFont({ family: this.applicationFontFamily })
            .fontColor(this.subTextColor())
            .backgroundColor(Color.Transparent)
            .arrowPosition(ArrowPosition.END)
            .padding({ left: 0, right: 0 })
            .borderRadius(16)
            .border({ width: 0 })
            .optionBgColor(Color.Transparent)
            .divider(null)
            .optionFontColor(this.primaryTextColor())
            .selectedOptionFontColor(this.accentColor())
            .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
            .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
            .menuBackgroundBlurStyle(BlurStyle.NONE)
            .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
            .onSelect((index: number) => {
              const source = this.typographyCopySources[index];
              this.typographyCopyRevision++;
              if (source) this.confirmCopyTypography(source);
            })
        }, (revision: number) => `typography_copy_${revision}`)
      }
      SettingNavRow({ title: '各设备排版', description: '看其他设备的排版，拿来用在本机',
        value: this.deviceLayoutCount > 0 ? `${this.deviceLayoutCount} 台` : '',
        onTap: () => {
          this.applyTypographyValueInput();
          router.pushUrl({ url: 'pages/DeviceLayouts' });
        } })
      SettingSwitchRow({
        title: 'EPUB 使用文件排版',
        description: '按书里自带的样式排版；单独切换过的书不变',
        isOn: this.readerEpubFileLayout,
        showDivider: false,
        onChange: (value: boolean) => {
          this.setReaderEpubFileLayout(value);
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  async refreshTypographyThemes(): Promise<void> {
    try {
      await ReaderSettingsStore.typographyFollowsTheme(getContext(this));
      this.typographyThemeName = await ReaderTypographyThemes.activeThemeName(getContext(this));
      this.typographyCopySources = await ReaderTypographyThemes.copySources(getContext(this));
      this.deviceLayoutCount = await DeviceLayoutService.storedDeviceCount(getContext(this));
    } catch (e) {
      console.warn('读取主题排版信息失败:', e);
    }
  }

  async setTypographyFollowsTheme(enabled: boolean): Promise<void> {
    try {
      await ReaderSettingsStore.setTypographyFollowsTheme(getContext(this), enabled);
      HdsFeedback.showToast(enabled ? '已开启，之后换主题会换成那套主题的排版和翻页设置' :
        '已关闭，所有主题共用当前排版和翻页设置');
    } catch (e) {
      console.warn('保存排版跟随主题失败:', e);
      HdsFeedback.showToast('保存失败，请稍后重试');
    }
  }

  async confirmTypographyChange(title: string, message: string): Promise<boolean> {
    try {
      const result = await ThemedDialog.showDialog(this.getUIContext(), {
        title: title,
        message: message,
        buttons: [{ text: '取消', color: this.subTextColor() }, { text: '确定', color: this.accentColor() }]
      });
      return result.index === 1;
    } catch (e) {
      console.warn('显示排版确认失败:', e);
      return false;
    }
  }

  async confirmRestoreThemePreset(): Promise<void> {
    if (!await this.confirmTypographyChange('恢复主题预设？',
      '当前排版会换成主题预设，页眉页脚、阅读字体、缩进与对齐也回到默认，强调规则保留。')) return;
    try {
      this.applyTypographyValueInput();
      await ReaderTypographyThemes.restoreActivePreset(getContext(this));
      await this.loadReaderSettings();
      HdsFeedback.showToast('已恢复主题预设排版');
    } catch (e) {
      console.warn('恢复主题预设排版失败:', e);
      HdsFeedback.showToast('恢复失败，请稍后重试');
    }
  }

  async confirmCopyTypography(source: TypographyThemeOption): Promise<void> {
    if (!await this.confirmTypographyChange(`复制「${source.name}」的排版？`,
      '当前排版会换成那套主题的排版，包括页眉页脚、阅读字体与强调规则。')) return;
    try {
      this.applyTypographyValueInput();
      await ReaderSettingsStore.copyTypographyFromProfile(getContext(this), source.profileId);
      await this.loadReaderSettings();
      HdsFeedback.showToast(`已复制「${source.name}」的排版`);
    } catch (e) {
      console.warn('复制主题排版失败:', e);
      HdsFeedback.showToast('复制失败，请稍后重试');
    }
  }

  @Builder
  selectItem(title: string, desc: string, options: SelectOption[], selected: number,
    onSelect: (index: number) => void, controlId: string, showDivider: boolean = true) {
    SettingRow({ title: title, description: desc, showDivider: showDivider }) {
      Select(options)
        .id(controlId)
        .selected(selected)
        .value(this.optionValue(options, selected))
        .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
        .optionFont({ family: this.applicationFontFamily })
        .selectedOptionFont({ family: this.applicationFontFamily })
        .fontColor(this.subTextColor())
        .backgroundColor(Color.Transparent)
        .arrowPosition(ArrowPosition.END)
        .padding({ left: 0, right: 0 })
        .borderRadius(16)
        .border({ width: 0 })
        .optionBgColor(Color.Transparent)
        .divider(null)
        .optionFontColor(this.primaryTextColor())
        .selectedOptionFontColor(this.accentColor())
        .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
        .menuBackgroundBlurStyle(BlurStyle.NONE)
        .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
        .onSelect((index: number) => {
          onSelect(index);
        })
    }
  }

  optionValue(options: SelectOption[], index: number): ResourceStr {
    if (index >= 0 && index < options.length) {
      return options[index].value;
    }
    return options.length > 0 ? options[0].value : '';
  }

}
