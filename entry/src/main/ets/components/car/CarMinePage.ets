import { router } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { CloudSyncSettingsStore } from '../../account/CloudSyncSettingsStore';
import { MembershipIcons } from '../../account/MembershipIcons';
import { AppThemeModeStore } from '../../utils/AppThemeModeStore';
import { AppColorModeApplier } from '../../utils/AppColorModeApplier';
import { ThemeRuntime } from '../../theme/ThemeRuntime';

class CarThemeModeOption {
  mode: string = '';
  label: string = '';
  icon: Resource = $r('sys.symbol.circle_lefthalf_inset_filled');
}

class CarMineRow {
  icon: Resource = $r('sys.symbol.book');
  tint: string = '';
  title: string = '';
  url: string = '';
}

/** 设置行图标底块的几种渐变色。 */
const TINT_BLUE = '#4A7BAE,#2E5A88';
const TINT_TEAL = '#4E9A8E,#2F7066';
const TINT_AMBER = '#E2A54B,#C07F27';
const TINT_PLUM = '#8D78B0,#634F89';
const TINT_SLATE = '#7D8794,#59626E';
const TINT_CLAY = '#D08560,#A95E3C';

/**
 * 车机布局的“我的”：左边账号与会员卡、数据一组（数据与存储、阅读统计、我的标记、票夹），
 * 右边一张两栏设置卡（书籍与书源、帮助｜阅读与外观）；标题右边是浅色/深色/自动分段切换。
 * 入口与手机版“我的”一致，点开仍进各自的设置页。按 1280×720vp 设计、uiScale 缩放。
 */
@Component
export struct CarMinePage {
  @Prop uiScale: number = 1;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('readStatsRecording') readStatsRecording: boolean = true;
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @StorageProp('webParseNoticePending') webParseNoticePending: boolean = false;
  @StorageProp('accountLoggedIn') accountLoggedIn: boolean = false;
  @StorageProp('accountDisplayName') accountDisplayName: string = '';
  @StorageProp('accountAvatarUrl') accountAvatarUrl: string = '';
  @StorageProp('accountPoints') accountPoints: number = 0;
  @StorageProp('accountMembershipSku') membershipSku: string = '';
  @StorageProp('memberIdentityVisible') memberIdentityVisible: boolean = true;
  @StorageProp('cloudSyncEnabled') cloudSyncEnabled: boolean = false;
  @StorageProp('cloudSyncLastSuccessAt') cloudSyncLastSuccessAt: number = 0;
  @StorageProp('cloudSyncPendingCount') cloudSyncPendingCount: number = 0;
  @StorageProp('cloudSyncStatus') cloudSyncStatus: string = CloudSyncSettingsStore.STATUS_DISABLED;
  @StorageProp('appThemeMode') appThemeMode: string = 'system';
  private readonly themeModeOptions: CarThemeModeOption[] = [
    { mode: 'light', label: '浅色', icon: $r('sys.symbol.sun_max') },
    { mode: 'dark', label: '深色', icon: $r('sys.symbol.moon') },
    { mode: 'system', label: '自动', icon: $r('sys.symbol.circle_lefthalf_inset_filled') }
  ];

  build() {
    Column({ space: 19 * this.uiScale }) {
      Row({ space: 16 * this.uiScale }) {
        Text('我的')
          .fontSize(35 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
        Blank()
        this.themeModeSwitch()
      }
      .width('100%')
      .height(64 * this.uiScale)

      Row({ space: 19 * this.uiScale }) {
        Column({ space: 19 * this.uiScale }) {
          this.accountCard()
          Column() {
            this.groupTitle('数据')
            this.settingRow({ icon: $r('sys.symbol.icloud_badge_arrow_2_circlepath'), tint: TINT_BLUE,
              title: '数据与存储', url: 'pages/DataSync' })
            this.settingRow({ icon: $r('sys.symbol.timer'), tint: TINT_TEAL, title: '阅读统计',
              url: 'pages/ReadingStats' })
            this.settingRow({ icon: $r('sys.symbol.star'), tint: TINT_AMBER, title: '我的标记',
              url: 'pages/BookMarkList' })
            this.settingRow({ icon: $r('sys.symbol.coupon'), tint: TINT_PLUM, title: '票夹',
              url: 'pages/TicketAlbum' })
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 9 * this.uiScale, right: 9 * this.uiScale, top: 13 * this.uiScale, bottom: 9 * this.uiScale })
          .carCard(this.uiScale, this.cardColor(), this.appDarkMode)
        }
        .width(400 * this.uiScale)
        .height('100%')

        Row({ space: 13 * this.uiScale }) {
          Column() {
            this.groupTitle('书籍与书源')
            this.settingRow({ icon: $r('sys.symbol.download'), tint: TINT_CLAY, title: '书籍导入',
              url: 'pages/BookImport' })
            this.settingRow({ icon: $r('sys.symbol.worldclock'), tint: TINT_BLUE, title: '在线阅读',
              url: 'pages/WebParseSettings' })
            if (this.webParseEnabled) {
              this.settingRow({ icon: $r('sys.symbol.list_bullet'), tint: TINT_TEAL, title: '书源管理',
                url: 'pages/BookSource' })
              this.settingRow({ icon: $r('sys.symbol.magnifyingglass'), tint: TINT_SLATE, title: '搜索与发现',
                url: 'pages/SearchExploreSettings' })
            }
            this.groupTitle('帮助', 12)
            this.settingRow({ icon: $r('sys.symbol.questionmark_circle'), tint: TINT_TEAL, title: '帮助与反馈',
              url: 'pages/Help' })
            this.settingRow({ icon: $r('sys.symbol.info_circle'), tint: TINT_SLATE, title: '关于',
              url: 'pages/About' })
          }
          .layoutWeight(1)
          .height('100%')
          Column() {
            this.groupTitle('阅读与外观')
            this.settingRow({ icon: $r('sys.symbol.book'), tint: TINT_BLUE, title: '阅读与收听', url: 'pages/Settings' })
            this.settingRow({ icon: $r('sys.symbol.bookshelf'), tint: TINT_AMBER, title: '书架设置',
              url: 'pages/BookshelfSettings' })
            this.settingRow({ icon: $r('sys.symbol.circle_lefthalf_inset_filled'), tint: TINT_PLUM, title: '主题',
              url: 'pages/ThemeSettings' })
            this.settingRow({ icon: $r('sys.symbol.paintbrush'), tint: TINT_CLAY, title: '外观',
              url: 'pages/AppearanceSettings' })
            this.settingRow({ icon: $r('sys.symbol.lightbulb'), tint: TINT_SLATE, title: '实验室', url: 'pages/LabSettings' })
          }
          .layoutWeight(1)
          .height('100%')
        }
        .layoutWeight(1)
        .height('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 9 * this.uiScale, right: 9 * this.uiScale, top: 16 * this.uiScale, bottom: 9 * this.uiScale })
        .carCardRow(this.uiScale, this.cardColor(), this.appDarkMode)
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .height('100%')
    .padding({
      top: this.topInset + 29 * this.uiScale,
      bottom: this.bottomInset + 32 * this.uiScale,
      right: 43 * this.uiScale,
      left: 16 * this.uiScale
    })
  }

  @Builder
  themeModeSwitch() {
    Row({ space: 3 * this.uiScale }) {
      ForEach(this.themeModeOptions, (option: CarThemeModeOption) => {
        Row({ space: 6 * this.uiScale }) {
          SymbolGlyph(option.icon)
            .fontSize(17 * this.uiScale)
            .fontColor([this.isThemeModeSelected(option.mode) ? this.primaryTextColor() : this.subTextColor()])
          Text(option.label)
            .fontSize(15 * this.uiScale)
            .fontWeight(this.isThemeModeSelected(option.mode) ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.isThemeModeSelected(option.mode) ? this.primaryTextColor() : this.subTextColor())
        }
        .height(40 * this.uiScale)
        .padding({ left: 16 * this.uiScale, right: 16 * this.uiScale })
        .borderRadius(20 * this.uiScale)
        .backgroundColor(this.isThemeModeSelected(option.mode) ? this.cardColor() : Color.Transparent)
        .shadow(this.isThemeModeSelected(option.mode) ?
          { radius: 8 * this.uiScale, color: '#26283446', offsetY: 3 * this.uiScale } :
          { radius: 0, color: Color.Transparent })
        .accessibilityText(`显示模式：${option.label}`)
        .accessibilitySelected(this.isThemeModeSelected(option.mode))
        .onClick(() => this.applyThemeMode(option.mode))
      }, (option: CarThemeModeOption) => option.mode)
    }
    .height(48 * this.uiScale)
    .padding(4 * this.uiScale)
    .borderRadius(24 * this.uiScale)
    .backgroundColor(this.softFillColor())
  }

  @Builder
  accountCard() {
    Column() {
      Row({ space: 17 * this.uiScale }) {
        Image(this.accountLoggedIn && this.accountAvatarUrl ? this.accountAvatarUrl :
          $r('app.media.ic_default_reader_avatar'))
          .width(75 * this.uiScale)
          .height(75 * this.uiScale)
          .borderRadius(38 * this.uiScale)
          .objectFit(ImageFit.Cover)
          .border({ width: 3 * this.uiScale, color: this.cardColor() })
          .shadow({ radius: 12 * this.uiScale, color: '#33281E14', offsetY: 5 * this.uiScale })
        Column({ space: 7 * this.uiScale }) {
          Row({ space: 7 * this.uiScale }) {
            Text(this.accountLoggedIn ? this.accountDisplayName : '登录账号')
              .fontSize(24 * this.uiScale)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.nameColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            if (this.membershipSku && this.memberIdentityVisible) {
              Image(MembershipIcons.forSku(this.membershipSku))
                .width(24 * this.uiScale)
                .height(24 * this.uiScale)
                .objectFit(ImageFit.Contain)
                .flexShrink(0)
                .accessibilityText(MembershipIcons.label(this.membershipSku))
            }
          }
          Text(this.accountSubtitle())
            .fontSize(15 * this.uiScale)
            .fontColor(this.subTextColor())
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      Divider()
        .strokeWidth(1)
        .color(this.trackColor())
        .margin({ top: 20 * this.uiScale, bottom: 16 * this.uiScale })
      Row({ space: 12 * this.uiScale }) {
        Text(this.membershipSlogan())
          .fontSize(17 * this.uiScale)
          .fontColor(this.primaryTextColor())
          .opacity(0.86)
          .letterSpacing(1 * this.uiScale)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.membershipSku ? '会员中心' : '开通会员')
          .fontSize(15 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
          .height(43 * this.uiScale)
          .padding({ left: 20 * this.uiScale, right: 20 * this.uiScale })
          .borderRadius(22 * this.uiScale)
          .linearGradient({ angle: 135, colors: MembershipIcons.cardGradient(this.membershipSku, this.appDarkMode) })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 27 * this.uiScale, right: 27 * this.uiScale, top: 27 * this.uiScale, bottom: 24 * this.uiScale })
    .carCard(this.uiScale, this.cardColor(), this.appDarkMode)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText('账号与会员')
    .onClick(() => this.open('pages/AccountCenter'))
  }

  @Builder
  groupTitle(title: string, top: number = 4) {
    Text(title)
      .fontSize(13 * this.uiScale)
      .fontColor(this.subTextColor())
      .letterSpacing(1 * this.uiScale)
      .width('100%')
      .padding({ left: 19 * this.uiScale, top: top * this.uiScale, bottom: 7 * this.uiScale })
  }

  /** 右侧状态字与副标题按 row.url 在这里现算：按值传进 @Builder 的字符串不会随状态刷新。 */
  @Builder
  settingRow(row: CarMineRow) {
    Row({ space: 15 * this.uiScale }) {
      Stack() {
        SymbolGlyph(row.icon)
          .fontSize(20 * this.uiScale)
          .fontColor(['#FFFFFF'])
      }
      .width(40 * this.uiScale)
      .height(40 * this.uiScale)
      .borderRadius(13 * this.uiScale)
      .linearGradient({ angle: 160, colors: this.tintStops(row.tint) })
      .flexShrink(0)
      Column({ space: 3 * this.uiScale }) {
        Text(row.title)
          .fontSize(18 * this.uiScale)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
        if (this.rowSub(row.url)) {
          Text(this.rowSub(row.url))
            .fontSize(13 * this.uiScale)
            .fontColor(this.cloudSyncEnabled && this.accountLoggedIn ? this.accentColor() : this.subTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.rowValue(row.url)) {
        Text(this.rowValue(row.url))
          .fontSize(15 * this.uiScale)
          .fontColor(ThemeRuntime.warningColor(this.appDarkMode))
          .maxLines(1)
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16 * this.uiScale)
        .fontColor([this.subTextColor()])
    }
    .width('100%')
    .height((this.rowSub(row.url) ? 72 : 64) * this.uiScale)
    .padding({ left: 19 * this.uiScale, right: 19 * this.uiScale })
    .borderRadius(17 * this.uiScale)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(this.rowValue(row.url) ? `${row.title}，${this.rowValue(row.url)}` : row.title)
    .onClick(() => this.open(row.url))
  }

  open(url: string): void {
    router.pushUrl({ url: url }).catch((error: Error) => {
      console.warn(`[CarMine] 打开 ${url} 失败:`, error);
    });
  }

  tintStops(tint: string): Array<[ResourceColor, number]> {
    const parts = tint.split(',');
    return [[parts[0], 0], [parts[1] || parts[0], 1]];
  }

  rowValue(url: string): string {
    if (url === 'pages/ReadingStats') return this.readStatsRecording ? '' : '已暂停';
    return url === 'pages/WebParseSettings' ? this.webParseValue() : '';
  }

  rowSub(url: string): string {
    return url === 'pages/DataSync' ? this.syncSummary() : '';
  }

  syncSummary(): string {
    return CloudSyncSettingsStore.statusSummary(this.accountLoggedIn, this.cloudSyncEnabled,
      this.cloudSyncStatus, this.cloudSyncPendingCount, this.cloudSyncLastSuccessAt);
  }

  webParseValue(): string {
    return this.webParseEnabled ? (this.webParseNoticePending ? '待确认须知' : '已开启') : '未开启';
  }

  isThemeModeSelected(mode: string): boolean {
    return AppThemeModeStore.normalizeMode(this.appThemeMode) === mode;
  }

  /** 与手机版“我的”的显示模式菜单同一套切换流程。 */
  applyThemeMode(nextMode: string): void {
    const mode = AppThemeModeStore.normalizeMode(nextMode);
    if (mode === AppThemeModeStore.normalizeMode(this.appThemeMode)) return;
    const context = getContext(this) as common.UIAbilityContext;
    const systemDarkMode = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const nextDarkMode = mode === 'dark' || (mode === 'system' && systemDarkMode);
    AppThemeModeStore.applyToStorage(mode);
    if (this.appDarkMode !== nextDarkMode) this.appDarkMode = nextDarkMode;
    AppColorModeApplier.apply(context, AppColorModeApplier.colorModeFor(mode));
    AppThemeModeStore.save(context, mode).catch((e: Error) => {
      console.warn('保存显示模式失败:', e);
    });
  }

  nameColor(): string {
    return this.accountLoggedIn && this.membershipSku ?
      MembershipIcons.nameColor(this.membershipSku, this.appDarkMode) : this.primaryTextColor();
  }

  accountSubtitle(): string {
    if (!this.accountLoggedIn) return '首次登录免费送 300 点';
    return this.membershipSku ? `${MembershipIcons.label(this.membershipSku)} · ${this.accountPoints} 点` :
      `${this.accountPoints} 点`;
  }

  membershipSlogan(): string {
    if (!this.accountLoggedIn) return '初逢书页，且读一章';
    if (this.membershipSku === 'MONTHLY') return '一月书香，日日相伴';
    if (this.membershipSku === 'ANNUAL') return '四季有书，岁月生香';
    if (this.membershipSku === 'LIFETIME') return '一生有书，心有所栖';
    if (this.membershipSku === 'SUPER_LIFETIME') return '字里山河，耳畔书声';
    return '初逢书页，且读一章';
  }

  primaryTextColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.primaryTextColor(this.appDarkMode) : '';
  }

  subTextColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.subTextColor(this.appDarkMode) : '';
  }

  accentColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.accentColor(this.appDarkMode) : '';
  }

  cardColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.cardColor(this.appDarkMode) : '';
  }

  softFillColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.softFillColor(this.appDarkMode) : '';
  }

  trackColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.dividerColor(this.appDarkMode) : '';
  }
}

@Extend(Column)
function carCard(scale: number, color: string, dark: boolean) {
  .borderRadius(27 * scale)
  .backgroundColor(color)
  .shadow({ radius: 32 * scale, color: dark ? '#40000000' : '#1A283446', offsetY: 14 * scale })
}

@Extend(Row)
function carCardRow(scale: number, color: string, dark: boolean) {
  .borderRadius(27 * scale)
  .backgroundColor(color)
  .shadow({ radius: 32 * scale, color: dark ? '#40000000' : '#1A283446', offsetY: 14 * scale })
}
