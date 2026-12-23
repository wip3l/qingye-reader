import { DeviceLayoutFonts, DeviceLayoutService } from '../../account/DeviceLayoutService';
import { DeviceLayoutRecord } from '../../account/DeviceLayoutStore';
import { ReaderDeviceLayouts, ReaderLayoutChange, ReaderLayoutGroups, ReaderLayoutTheme,
  ReaderLayoutValues } from '../../core/reader/ReaderDeviceLayout';
import { ReaderCustomFontData, ReaderCustomFontItem } from '../../core/reader/ReaderSettingsModels';
import { ReaderTitleStyleCodec } from '../../model/reader/ReaderTitleStyle';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { ReaderFontBootstrap } from '../../utils/ReaderFontBootstrap';
import { ReaderFontHelper, ReaderFontItem } from '../../utils/ReaderFontHelper';
import { ReaderSettings, ReaderSettingsStore } from '../../utils/ReaderSettingsStore';
import { ReaderSystemFontHelper } from '../../utils/ReaderSystemFontHelper';
import { ReaderThemeItem } from '../../utils/ReaderThemeHelper';
import { ReaderThemeRenderCache } from '../../utils/ReaderThemeRenderCache';
import { ReaderTypographyThemes } from '../../utils/ReaderTypographyThemes';
import { SettingSegment } from '../common/SettingSegment';
import { SettingSwitchRow } from '../common/SettingRow';
import { ReaderSettingsPreview } from './ReaderSettingsPreview';

/** 点开一台设备：按本机屏幕看换上它的排版是什么样，勾选要换的几类，再用到本机。 */
@Component
export struct DeviceLayoutApplySheet {
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('readerBackgroundDisplayRevision') readerBackgroundDisplayRevision: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  record: DeviceLayoutRecord = new DeviceLayoutRecord();
  /** 本机阅读区的宽高（vp）。 */
  screenWidth: number = 360;
  screenHeight: number = 780;
  onApplied: () => void = (): void => {};

  @State ready: boolean = false;
  @State applying: boolean = false;
  /** 0 现在，1 换上后。 */
  @State previewSide: number = 1;
  @State textOn: boolean = true;
  @State marginOn: boolean = true;
  @State infoBarOn: boolean = true;
  @State themesOn: boolean = false;
  @State otherThemes: ReaderLayoutTheme[] = [];
  @State themeName: string = '';
  @State settings: ReaderSettings = new ReaderSettings();
  private current: ReaderLayoutValues = new ReaderLayoutValues();
  private fonts: DeviceLayoutFonts = new DeviceLayoutFonts();
  private themeCache: ReaderThemeRenderCache = new ReaderThemeRenderCache();

  aboutToAppear(): void {
    this.loadLocal();
  }

  private async loadLocal(): Promise<void> {
    try {
      const context = getContext(this);
      const settings = await ReaderSettingsStore.load(context);
      this.fonts = DeviceLayoutService.fonts(settings);
      this.current = DeviceLayoutService.valuesOf(settings, this.fonts);
      this.settings = settings;
      this.marginOn = !ReaderDeviceLayouts.marginTooWide(this.current, this.record.layout.layout, this.screenWidth,
        this.fontScale());
      this.otherThemes = await DeviceLayoutService.otherThemes(context, this.record.layout);
      this.themeName = await ReaderTypographyThemes.activeThemeName(context);
      this.ready = true;
    } catch (e) {
      console.warn('读取本机排版失败:', e);
      HdsFeedback.showToast('读取本机排版失败，请稍后重试');
    }
  }

  private fontScale(): number {
    const ui = this.getUIContext();
    const vp = ui.vp2px(100);
    return vp > 0 ? ui.fp2px(100) / vp : 1;
  }

  private groups(): ReaderLayoutGroups {
    return ReaderLayoutGroups.of(this.textOn, this.marginOn, this.infoBarOn);
  }

  private merged(): ReaderLayoutValues {
    return ReaderDeviceLayouts.merge(this.current, this.record.layout.layout, this.groups(), this.fonts.names);
  }

  private changes(): ReaderLayoutChange[] {
    return ReaderDeviceLayouts.changes(this.current, this.merged());
  }

  private canApply(): boolean {
    if (!this.ready || this.applying || (!this.textOn && !this.marginOn && !this.infoBarOn)) return false;
    return this.changes().length > 0 || (this.themesOn && this.otherThemes.length > 0);
  }

  private hints(): string[] {
    const result: string[] = [];
    const source = this.record.layout.layout;
    // 边距按换上后的字号算，没勾文字时字号还是本机的。
    const layout = this.merged();
    layout.marginLeft = source.marginLeft;
    layout.marginRight = source.marginRight;
    const chars = ReaderDeviceLayouts.charsPerLine(layout, this.screenWidth, this.fontScale());
    if (ReaderDeviceLayouts.marginTooWide(this.current, layout, this.screenWidth, this.fontScale())) {
      result.push(this.marginOn ? `按本机屏幕算，用它的边距每行只有 ${chars} 个字。` :
        `用它的边距每行只剩 ${chars} 个字，先没勾“边距”。`);
    }
    if (this.textOn) {
      for (const name of ReaderDeviceLayouts.missingFonts(source, this.fonts.names)) {
        result.push(`本机没有“${name}”，字体保持不变。`);
      }
    }
    return result;
  }

  async apply(): Promise<void> {
    if (!this.canApply()) return;
    this.applying = true;
    try {
      await DeviceLayoutService.apply(getContext(this), this.record.name, this.record.layout, this.groups(),
        this.themesOn ? this.otherThemes : []);
      HdsFeedback.showToast('已用到本机');
      this.onApplied();
    } catch (e) {
      console.warn('换用设备排版失败:', e);
      HdsFeedback.showToast('没有换成，请稍后重试');
    } finally {
      this.applying = false;
    }
  }

  private previewSettings(): ReaderSettings {
    return this.previewSide === 0 ? this.settings :
      DeviceLayoutService.withValues(this.settings, this.merged(), this.fonts);
  }

  private previewPageIndex(): number {
    // 标题单独一页时看第二页，第一页只有标题。
    return ReaderTitleStyleCodec.decode(this.previewSettings().titleStyleRaw).singlePage ? 1 : 0;
  }

  private readerTheme(): ReaderThemeItem {
    return this.themeCache.theme(this.appDarkMode,
      this.appDarkMode ? this.settings.darkThemeIndex : this.settings.lightThemeIndex, this.themeRevision,
      this.settings.customThemesRaw, this.settings.lightCustomThemeBackgroundColor,
      this.settings.lightCustomThemeTextColor, this.settings.darkCustomThemeBackgroundColor,
      this.settings.darkCustomThemeTextColor, this.readerBackgroundDisplayRevision);
  }

  private systemFamily(): string {
    return ReaderSystemFontHelper.currentFromStorage(this.getUIContext());
  }

  private globalFamily(): string {
    return ReaderFontBootstrap.applicationFontFamily() || this.systemFamily();
  }

  /** 预览用到导入字体时按需登记；字体登记有记账，重复调用不会再读文件。 */
  private customFamily(family: string): string {
    const index = this.fonts.families.indexOf(family);
    if (index < 0) return family;
    try {
      const data = JSON.parse(this.settings.customFontsRaw) as ReaderCustomFontData | ReaderCustomFontItem[];
      const items = Array.isArray(data) ? data as ReaderCustomFontItem[] : ((data as ReaderCustomFontData).fonts || []);
      for (const item of items) {
        if (!item || !item.filePath || ReaderFontHelper.normalizeFontFamily(item.filePath) !== family) continue;
        const font = new ReaderFontItem();
        font.familyName = item.familyName;
        font.filePath = item.filePath;
        font.sourceName = item.sourceName;
        const result = ReaderFontHelper.registerFont(this.getUIContext(), font);
        return result.registered ? result.familyName : family;
      }
    } catch (e) {
      console.warn('登记预览字体失败:', e);
    }
    return family;
  }

  private previewScale(): number {
    const maxWidth = this.screenWidth >= 600 ? 280 : 144;
    return Math.min(maxWidth / Math.max(1, this.screenWidth), 276 / Math.max(1, this.screenHeight));
  }

  @Builder
  preview() {
    Column({ space: AppSpacing.MD }) {
      Stack({ alignContent: Alignment.TopStart }) {
        ReaderSettingsPreview({
          settings: this.previewSettings(),
          readerTheme: this.readerTheme(),
          bodyFamily: this.globalFamily(),
          globalFamily: this.globalFamily(),
          systemFamily: this.systemFamily(),
          resolveCustomFamily: (family: string): string => this.customFamily(family),
          darkMode: this.appDarkMode,
          revision: this.themeRevision,
          previewPageIndex: this.previewPageIndex(),
          allowPageSwipe: false
        })
          .width(this.screenWidth)
          .height(this.screenHeight)
          .scale({ x: this.previewScale(), y: this.previewScale(), centerX: 0, centerY: 0 })
          .position({ x: 0, y: 0 })
      }
      .width(this.screenWidth * this.previewScale())
      .height(this.screenHeight * this.previewScale())
      .borderRadius(12)
      .border({ width: 0.5, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
      .clip(true)
      .hitTestBehavior(HitTestMode.Block)
      .accessibilityText(this.previewSide === 0 ? '本机现在的排版预览' : '换上后的排版预览')

      SettingSegment({ labels: ['现在', '换上后'], selected: this.previewSide, inset: false,
        onSelect: (index: number): void => { this.previewSide = index; } })
    }
    .width(this.screenWidth * this.previewScale())
  }

  @Builder
  changeList() {
    Scroll() {
      Column({ space: AppSpacing.LG }) {
        if (this.changes().length === 0) {
          Text('没有要换的，和本机一样')
            .fontSize(AppFontSize.BODY)
            .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
            .width('100%')
        }
        ForEach(this.changes(), (change: ReaderLayoutChange) => {
          Column({ space: AppSpacing.XXS }) {
            Text(change.label)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
              .width('100%')
            Text() {
              Span(change.before)
                .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
              Span(' → ')
                .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
              Span(change.after)
                .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                .fontWeight(FontWeight.Medium)
            }
            .fontSize(AppFontSize.BODY)
            .width('100%')
          }
          .width('100%')
          .accessibilityGroup(true)
          .accessibilityText(`${change.label}：${change.before}，换成 ${change.after}`)
        }, (change: ReaderLayoutChange) => `${change.label}_${change.before}_${change.after}`)
      }
      .width('100%')
    }
    .layoutWeight(1)
    .height(this.screenHeight * this.previewScale() + 46)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
  }

  @Builder
  groupChip(label: string, on: boolean, toggle: () => void) {
    Row({ space: AppSpacing.XS }) {
      if (on) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([ThemeRuntime.selectedChipTextColor(this.appDarkMode)])
      }
      Text(label)
        .fontSize(AppFontSize.BODY)
        .fontColor(on ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
          ThemeRuntime.primaryTextColor(this.appDarkMode))
    }
    .height(36)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    .borderRadius(18)
    .backgroundColor(on ? ThemeRuntime.selectedChipColor(this.appDarkMode) : Color.Transparent)
    .border({ width: on ? 0 : 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
    .accessibilityText(`${label}${on ? '，要换' : '，不换'}`)
    .onClick(() => {
      this.previewSide = 1;
      toggle();
    })
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: AppSpacing.XL }) {
          Column({ space: AppSpacing.XS }) {
            Text(`${this.record.name} 的排版`)
              .fontSize(AppFontSize.TITLE)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`${ReaderDeviceLayouts.timeLabel(this.record.layout.updatedAt, Date.now())}更新 · 下面按本机屏幕显示`)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          if (this.ready) {
            Row({ space: AppSpacing.XL }) {
              this.preview()
              this.changeList()
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)

            Row({ space: AppSpacing.MD }) {
              this.groupChip('文字', this.textOn, (): void => { this.textOn = !this.textOn; })
              this.groupChip('边距', this.marginOn, (): void => { this.marginOn = !this.marginOn; })
              this.groupChip('页眉页脚', this.infoBarOn, (): void => { this.infoBarOn = !this.infoBarOn; })
            }
            .width('100%')

            if (this.hints().length > 0) {
              Text(this.hints().join('\n'))
                .fontSize(AppFontSize.CAPTION)
                .lineHeight(18)
                .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                .width('100%')
                .padding(AppSpacing.LG)
                .borderRadius(ThemeRuntime.mediumRadius())
                .backgroundColor(ThemeRuntime.softFillColor(this.appDarkMode))
            }

            if (this.otherThemes.length > 0) {
              Column() {
                SettingSwitchRow({
                  title: '其他主题的排版也换',
                  description: this.themesOn ? `连同另外 ${this.otherThemes.length} 套主题的排版一起换` :
                    `它还有 ${this.otherThemes.length} 套主题各记了排版；关着只换当前的「${this.themeName}」`,
                  isOn: this.themesOn,
                  showDivider: false,
                  onChange: (on: boolean): void => { this.themesOn = on; }
                })
              }
              .width('100%')
              .borderRadius(ThemeRuntime.cardRadius())
              .backgroundColor(ThemeRuntime.softFillColor(this.appDarkMode))
              .clip(true)
            }
          } else {
            LoadingProgress()
              .width(32)
              .height(32)
              .margin({ top: 48, bottom: 48 })
              .color(ThemeRuntime.accentColor(this.appDarkMode))
          }
        }
        .width('100%')
        .padding({ left: AppSpacing.XXL, right: AppSpacing.XXL, top: AppSpacing.MD, bottom: AppSpacing.XL })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      Button(this.applying ? '正在换…' : '用到本机')
        .id('device_layout_apply')
        .width('calc(100% - 40vp)')
        .height(46)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(ThemeRuntime.onAccentColor(ThemeRuntime.buttonColor(this.appDarkMode)))
        .backgroundColor(ThemeRuntime.buttonColor(this.appDarkMode))
        .enabled(this.canApply())
        .margin({ top: AppSpacing.MD, bottom: AppSpacing.LG + this.navBarHeight })
        .onClick(() => { this.apply(); })
    }
    .width('100%')
    .height('100%')
  }
}
