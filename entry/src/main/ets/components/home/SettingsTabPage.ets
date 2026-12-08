import { router } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { SearchExploreSettings } from '../../utils/SearchExploreSettingsStore';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { CloudSyncSettingsStore } from '../../account/CloudSyncSettingsStore';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { CollapsingHeader } from '../../utils/CollapsingHeader';
import { HeaderBackdrop } from '../common/HeaderBackdrop';
import { HomeThemeBackdrop } from './HomeThemeBackdrop';
import { MembershipIcons } from '../../account/MembershipIcons';
import { AccountIdentity } from '../../account/AccountIdentity';
import { copyUserNo } from '../../account/AccountIdentityCopy';
import { AppThemeModeStore } from '../../utils/AppThemeModeStore';
import { AppColorModeApplier } from '../../utils/AppColorModeApplier';
import { ImmersiveMaterialRuntime } from '../../utils/ImmersiveMaterialRuntime';
import { SettingsSearchLayer } from './SettingsSearchLayer';
import { ImmersiveMaterialSurface } from '../ImmersiveMaterialSurface';

class ThemeModeOption {
  mode: string = '';
  label: string = '';
  icon: Resource = $r('sys.symbol.circle_lefthalf_inset_filled');
}

/** 首页"我的"页签：设置入口列表。 */
@Component
export struct SettingsPage {
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @Prop statusBarHeight: number = 0;
  @Prop navBarHeight: number = 0;
  @State headerCollapse: number = 0;
  @State headerBackdropReveal: number = 0;
  private scroller: Scroller = new Scroller();
  onHeaderCollapseChange: (progress: number) => void = () => {};
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('readStatsRecording') readStatsRecording: boolean = true;
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @StorageProp('webParseNoticePending') webParseNoticePending: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('accountLoggedIn') accountLoggedIn: boolean = false;
  @StorageLink('accountDisplayName') accountDisplayName: string = '';
  @StorageLink('accountAvatarUrl') accountAvatarUrl: string = '';
  @StorageLink('accountPoints') accountPoints: number = 0;
  @StorageLink('accountMembershipSku') membershipSku: string = '';
  @StorageProp('memberIdentityVisible') memberIdentityVisible: boolean = true;
  @StorageLink('cloudSyncEnabled') cloudSyncEnabled: boolean = false;
  @StorageLink('cloudSyncLastSuccessAt') cloudSyncLastSuccessAt: number = 0;
  @StorageLink('cloudSyncPendingCount') cloudSyncPendingCount: number = 0;
  @StorageLink('cloudSyncStatus') cloudSyncStatus: string = CloudSyncSettingsStore.STATUS_DISABLED;
  @StorageLink('appThemeMode') appThemeMode: string = 'system';
  /** 设置搜索层是否打开；首页据此收起底栏、让返回键先关掉它。 */
  @StorageLink('mineSearchActive') mineSearchActive: boolean = false;
  /** 外观设置里的“显示设置项搜索框”；关闭后标题下不放搜索栏。 */
  @StorageProp('mineSearchEntryVisible') mineSearchEntryVisible: boolean = true;
  /** 外观设置里的“在‘我的’页显示 ID 与相遇天数”，默认关闭。 */
  @StorageProp('mineMeetInfoVisible') mineMeetInfoVisible: boolean = false;
  @StorageProp('accountUserNo') accountUserNo: number = -1;
  @StorageProp('accountRegisteredAt') accountRegisteredAt: number = 0;
  /** 回前台时更新；相遇天数读它，过了零点回到应用会加一天。 */
  @StorageProp('appLifecycleForegroundRevision') foregroundAt: number = 0;
  @State showThemeModeMenu: boolean = false;
  /** 搜索栏的实测宽度；沉浸光感底板要具体数值。 */
  @State searchEntryWidth: number = 0;
  private static readonly SEARCH_ENTRY_HEIGHT: number = 40;
  private readonly themeModeOptions: ThemeModeOption[] = [
    { mode: 'light', label: '浅色', icon: $r('sys.symbol.sun_max') },
    { mode: 'dark', label: '深色', icon: $r('sys.symbol.moon') },
    { mode: 'system', label: '自动', icon: $r('sys.symbol.circle_lefthalf_inset_filled') }
  ];

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      HomeThemeBackdrop({ visibleHeight: this.statusBarHeight + 330, strength: 0.85 })

      Scroll(this.scroller) {
        Column({ space: AppSpacing.LG }) {
          Row()
            .width('100%')
            .height(56 + this.statusBarHeight)

          if (this.mineSearchEntryVisible) {
            this.searchEntry()
          }

          this.accountSummaryCard()

          Column() {
            this.syncMenuItem()
            this.menuItem($r('sys.symbol.timer'), '阅读统计', true, () => {
              router.pushUrl({ url: 'pages/ReadingStats' });
            }, this.readStatsRecording ? '' : '已暂停')
            this.menuItem($r('sys.symbol.star'), '我的标记', true, () => {
              router.pushUrl({ url: 'pages/BookMarkList' });
            })
            this.menuItem($r('sys.symbol.coupon'), '票夹', false, () => {
              router.pushUrl({ url: 'pages/TicketAlbum' });
            })
          }
          .width('100%')
          .borderRadius(ThemeRuntime.cardRadius())
          .clip(true)
          .backgroundColor(this.glassCardColor())

          // 书从哪来：书籍导入、在线阅读（网页解析开关）；开启在线阅读后书源管理、搜索与发现直接摆在这里。
          Column() {
            this.menuItem($r('sys.symbol.download'), '书籍导入', true, () => {
              router.pushUrl({ url: 'pages/BookImport' });
            })
            this.menuItem($r('sys.symbol.worldclock'), '在线阅读', this.webParseEnabled, () => {
              router.pushUrl({ url: 'pages/WebParseSettings' });
            }, this.webParseEnabled ? (this.webParseNoticePending ? '待确认须知' : '已开启') : '未开启')
            if (this.webParseEnabled) {
              this.menuItem($r('sys.symbol.list_bullet'), '书源管理', true, () => {
                router.pushUrl({ url: 'pages/BookSource' });
              })
              this.menuItem($r('sys.symbol.magnifyingglass'), '搜索与发现', false, () => {
                router.pushUrl({ url: 'pages/SearchExploreSettings' });
              })
            }
          }
          .width('100%')
          .borderRadius(ThemeRuntime.cardRadius())
          .clip(true)
          .backgroundColor(this.glassCardColor())

          Column() {
            this.menuItem($r('sys.symbol.book'), '阅读与收听', true, () => {
              router.pushUrl({ url: 'pages/Settings' });
            })
            this.menuItem($r('sys.symbol.bookshelf'), '书架设置', true, () => {
              router.pushUrl({ url: 'pages/BookshelfSettings' });
            })
            this.menuItem($r('sys.symbol.circle_lefthalf_inset_filled'), '主题', true, () => {
              router.pushUrl({ url: 'pages/ThemeSettings' });
            })
            this.menuItem($r('sys.symbol.paintbrush'), '外观', true, () => {
              router.pushUrl({ url: 'pages/AppearanceSettings' });
            })
            this.menuItem($r('sys.symbol.lightbulb'), '实验室', false, () => {
              router.pushUrl({ url: 'pages/LabSettings' });
            })
          }
          .width('100%')
          .borderRadius(ThemeRuntime.cardRadius())
          .clip(true)
          .backgroundColor(this.glassCardColor())

          Column() {
            // 交流群在帮助页底部“没找到答案？加入交流群”和关于页里。
            this.menuItem($r('sys.symbol.questionmark_circle'), '帮助与反馈', true, () => {
              router.pushUrl({ url: 'pages/Help' });
            })
            this.menuItem($r('sys.symbol.info_circle'), '关于', false, () => {
              router.pushUrl({ url: 'pages/About' });
            })
          }
          .width('100%')
          .borderRadius(ThemeRuntime.cardRadius())
          .clip(true)
          .backgroundColor(this.glassCardColor())

          Row()
            .width('100%')
            .height(56 + Math.max(this.navBarHeight, 8) + 20)
        }
        .width('calc(100% - 32vp)')
        .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
        .justifyContent(FlexAlign.Start)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .backgroundColor(this.surfaceColor())
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
      .onDidScroll((_xOffset: number, yOffset: number) => {
        const reveal = CollapsingHeader.backdropReveal(this.scroller.currentOffset().yOffset);
        if (reveal !== this.headerBackdropReveal) this.headerBackdropReveal = reveal;
        this.headerCollapse = CollapsingHeader.next(this.headerCollapse, yOffset,
          this.scroller.currentOffset().yOffset);
      })
      .onScrollStop(() => {
        const target = CollapsingHeader.settle(this.headerCollapse, this.scroller.currentOffset().yOffset);
        if (target !== this.headerCollapse) {
          animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
            this.headerCollapse = target;
          });
        }
      })

      HeaderBackdrop({ backdropHeight: this.statusBarHeight + 56 - this.headerCollapse,
        statusBarHeight: this.statusBarHeight,
        backdropColor: ThemeRuntime.topBarColor(this.appDarkMode),
        reveal: ThemeRuntime.hasHomeBackdrop(this.appDarkMode) ? this.headerBackdropReveal : 1 })
        .width('100%')

      Column() {
        Row() {
          Text('我的')
            .fontSize(AppFontSize.DISPLAY)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
            .layoutWeight(1)
          this.themeModeButton()
        }
        .width('100%')
        .height(56 + this.statusBarHeight)
        .alignItems(VerticalAlign.Center)
        .padding({ left: AppSpacing.XL, right: AppSpacing.LG, top: this.statusBarHeight })
        .opacity(CollapsingHeader.contentOpacity(this.headerCollapse))
        .hitTestBehavior(CollapsingHeader.acceptsTouch(this.headerCollapse) ? HitTestMode.Default : HitTestMode.None)
      }
      .width('100%')
      .height(56 + this.statusBarHeight - this.headerCollapse)
      .clip(true)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.onHeaderCollapseChange((56 + this.statusBarHeight - Number(newArea.height)) /
          CollapsingHeader.DISTANCE);
      })

      if (this.mineSearchActive) {
        SettingsSearchLayer({ statusBarHeight: this.statusBarHeight, navBarHeight: this.navBarHeight })
          .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 16 }))
            .animation({ duration: 220, curve: Curve.FastOutSlowIn }))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 标题下的搜索栏：沉浸光感胶囊（与搜索层里的输入框同款），点开设置搜索层。悬浮栏材质只接受具体宽度，先量出行宽。 */
  @Builder
  searchEntry() {
    Row() {
      if (this.searchEntryWidth > 0) {
        ImmersiveMaterialSurface({
          surfaceWidth: this.searchEntryWidth,
          surfaceHeight: SettingsPage.SEARCH_ENTRY_HEIGHT,
          darkMode: this.appDarkMode,
          fallbackColor: this.glassCardColor(),
          glowColor: `#40${this.accentColor().substring(1)}`
        }) {
          Row({ space: AppSpacing.MD }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(18)
              .fontColor([this.subTextColor()])
            Text('搜索设置，如 字号、息屏、音量键')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.subTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .height('100%')
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
          .alignItems(VerticalAlign.Center)
        }
      }
    }
    .width('100%')
    .height(SettingsPage.SEARCH_ENTRY_HEIGHT)
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = Math.floor(Number(newValue.width));
      if (Number.isFinite(width) && width > 0 && width !== this.searchEntryWidth) this.searchEntryWidth = width;
    })
    .accessibilityGroup(true)
    .accessibilityText('搜索设置')
    .onClick(() => {
      this.mineSearchActive = true;
    })
  }

  @Builder
  themeModeButton() {
    Row() {
      SymbolGlyph(this.themeModeIcon())
        .fontSize(22)
        .fontColor([this.primaryTextColor()])
    }
    .width(40)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .accessibilityText(`显示模式：${this.themeModeLabel()}，切换显示模式`)
    .bindPopup(this.showThemeModeMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
      this.themeModeMenuContent()
    }, Placement.BottomRight, this.appDarkMode, this.accentColor(), () => {
      this.showThemeModeMenu = false;
    }))
    .onClick(() => {
      this.showThemeModeMenu = !this.showThemeModeMenu;
    })
  }

  @Builder
  themeModeMenuContent() {
    Column({ space: AppSpacing.XXS }) {
      ForEach(this.themeModeOptions, (option: ThemeModeOption) => {
        Row({ space: AppSpacing.MD }) {
          SymbolGlyph(option.icon)
            .fontSize(18)
            .fontColor([this.isThemeModeSelected(option.mode) ? this.accentColor() : this.primaryTextColor()])
          Text(option.label)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(this.isThemeModeSelected(option.mode) ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.isThemeModeSelected(option.mode) ? this.accentColor() : this.primaryTextColor())
            .layoutWeight(1)
          if (this.isThemeModeSelected(option.mode)) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(14)
              .fontColor([this.accentColor()])
          }
        }
        .width('100%')
        .height(44)
        .padding({ left: 12, right: 12 })
        .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
        .backgroundColor(this.isThemeModeSelected(option.mode) ? this.selectedMenuItemColor() : '#00000000')
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.showThemeModeMenu = false;
          this.applyThemeMode(option.mode);
        })
      }, (option: ThemeModeOption) => option.mode)
    }
    .width(160)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  isThemeModeSelected(mode: string): boolean {
    return AppThemeModeStore.normalizeMode(this.appThemeMode) === mode;
  }

  themeModeIcon(): Resource {
    const mode = AppThemeModeStore.normalizeMode(this.appThemeMode);
    if (mode === 'system') {
      return $r('sys.symbol.circle_lefthalf_inset_filled');
    }
    return mode === 'dark' ? $r('sys.symbol.moon') : $r('sys.symbol.sun_max');
  }

  themeModeLabel(): string {
    const mode = AppThemeModeStore.normalizeMode(this.appThemeMode);
    return mode === 'light' ? '浅色' : (mode === 'dark' ? '深色' : '自动');
  }

  applyThemeMode(nextMode: string): void {
    const mode = AppThemeModeStore.normalizeMode(nextMode);
    if (mode === AppThemeModeStore.normalizeMode(this.appThemeMode)) {
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const systemDarkMode = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const nextDarkMode = mode === 'dark' || (mode === 'system' && systemDarkMode);
    // 先同步模式来源，setColorMode 触发的配置更新才不会读到旧模式又改回去。
    AppThemeModeStore.applyToStorage(mode);
    if (this.appDarkMode !== nextDarkMode) {
      this.appDarkMode = nextDarkMode;
    }
    AppColorModeApplier.apply(context, AppColorModeApplier.colorModeFor(mode));
    AppThemeModeStore.save(context, mode).catch((e: Error) => {
      console.warn('保存显示模式失败:', e);
    });
  }

  selectedMenuItemColor(): string {
    const color = this.accentColor();
    return /^#[0-9A-Fa-f]{6}$/.test(color) ? `#11${color.substring(1)}` : '#11000000';
  }

  @Builder
  accountSummaryCard() {
    Column() {
      Row({ space: AppSpacing.LG }) {
        if (this.accountLoggedIn && this.accountAvatarUrl) {
          Image(this.accountAvatarUrl)
            .width(56)
            .height(56)
            .borderRadius(28)
            .objectFit(ImageFit.Cover)
        } else {
          Image($r('app.media.ic_default_reader_avatar'))
            .width(56)
            .height(56)
            .borderRadius(28)
            .objectFit(ImageFit.Cover)
        }

        Column({ space: AppSpacing.XS }) {
          Row({ space: AppSpacing.SM }) {
            Text(this.accountLoggedIn ? this.accountDisplayName : '登录账号')
              .fontSize(AppFontSize.SUBTITLE)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.nameColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            if (this.membershipSku && this.memberIdentityVisible) {
              Image(MembershipIcons.forSku(this.membershipSku))
                .width(26)
                .height(26)
                .objectFit(ImageFit.Contain)
                .flexShrink(0)
                .accessibilityText(MembershipIcons.label(this.membershipSku))
            }
          }
          .alignItems(VerticalAlign.Center)

          if (this.showMeetInfo() && this.accountUserNo >= 0) {
            // 打开相遇信息后副标题换成“ID 00549 · 820 点”：会员档位已由徽章和昵称颜色表示。点 ID 复制。
            Row({ space: AppSpacing.XS }) {
              Text(AccountIdentity.userNoLabel(this.accountUserNo))
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
                .fontFeature('"tnum" on')
                .letterSpacing(0.5)
                .accessibilityText(`用户编号 ${AccountIdentity.userNoDigits(this.accountUserNo)}，点按复制`)
                .onClick(() => {
                  copyUserNo(this.accountUserNo);
                })
              Text(`· ${this.accountPoints} 点`)
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
                .maxLines(1)
            }
          } else {
            Text(this.accountSubtitle())
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .maxLines(1)
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      }
      .width('100%')

      Divider()
        .strokeWidth(0.5)
        .color(this.dividerColor())
        .margin({ top: AppSpacing.LG, bottom: AppSpacing.LG })

      if (this.showMeetInfo() && this.accountRegisteredAt > 0) {
        this.meetInfoRow()
        Divider()
          .strokeWidth(0.5)
          .color(this.dividerColor())
          .margin({ top: AppSpacing.LG, bottom: AppSpacing.LG })
      }

      Row({ space: AppSpacing.MD }) {
        Text(this.membershipSlogan())
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.membershipSku ? '会员中心' : '开通会员')
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
          .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
          .borderRadius(18)
          .linearGradient({ angle: 135, colors: MembershipIcons.cardGradient(this.membershipSku, this.appDarkMode) })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.glassCardColor())
    .onClick(() => {
      router.pushUrl({ url: 'pages/AccountCenter' });
    })
  }

  showMeetInfo(): boolean {
    return this.mineMeetInfoVisible && this.accountLoggedIn;
  }

  /** 注册时间 | 相遇天数两栏；天数用会员档位色，普通用户用香槟金。注册当天算第 1 天。 */
  @Builder
  meetInfoRow() {
    Row() {
      Column({ space: AppSpacing.XS }) {
        Text('注册时间')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
        Text(AccountIdentity.registeredDate(this.accountRegisteredAt))
          .fontSize(AppFontSize.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .fontFeature('"tnum" on')
          .maxLines(1)
      }
      .layoutWeight(1)

      Divider()
        .vertical(true)
        .strokeWidth(0.5)
        .height(36)
        .color(this.dividerColor())

      Column({ space: AppSpacing.XS }) {
        Text('相遇')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
        Text() {
          Span(AccountIdentity.groupDigits(
            AccountIdentity.meetDays(this.accountRegisteredAt, Math.max(this.foregroundAt, Date.now()))))
            .fontSize(AppFontSize.TITLE)
            .fontWeight(FontWeight.Bold)
          Span(' 天')
            .fontSize(AppFontSize.BODY)
            .fontWeight(FontWeight.Medium)
        }
        .fontColor(MembershipIcons.accent(this.membershipSku, this.appDarkMode))
        .fontFeature('"tnum" on')
        .maxLines(1)
      }
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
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

  /** 数据与存储：云同步、备份与迁移、缓存占用。副标题只显示同步状态，缓存统计要扫图片目录，不在首页算。 */
  @Builder
  syncMenuItem() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.icloud_badge_arrow_2_circlepath'))
          .fontSize(22)
          .fontColor([this.accentColor()])
          .width(32)

        Column({ space: AppSpacing.XXS }) {
          Text('数据与存储')
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.primaryTextColor())
          Text(CloudSyncSettingsStore.statusSummary(this.accountLoggedIn, this.cloudSyncEnabled,
            this.cloudSyncStatus, this.cloudSyncPendingCount, this.cloudSyncLastSuccessAt))
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.cloudSyncEnabled && this.accountLoggedIn ? this.accentColor() : this.subTextColor())
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .margin({ left: AppSpacing.LG })

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      }
      .width('100%')
      .height(64)
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color(this.dividerColor())
        .margin({ left: 60, right: AppSpacing.XL })
    }
    .width('100%')
    .onClick(() => {
      router.pushUrl({ url: 'pages/DataSync' });
    })
  }

  @Builder
  menuItem(icon: Resource, title: string, showDivider: boolean, onClick: () => void, value: string = '') {
    Column() {
      Row() {
        SymbolGlyph(icon)
          .fontSize(22)
          .fontColor([this.accentColor()])
          .width(32)

        Text(title)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
          .margin({ left: AppSpacing.LG })

        if (value) {
          Text(value)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(ThemeRuntime.warningColor(this.appDarkMode))
            .margin({ right: AppSpacing.XS })
        }

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      }
      .width('100%')
      .height(56)
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
      .alignItems(VerticalAlign.Center)

      if (showDivider) {
        Divider()
          .strokeWidth(0.5)
          .color(this.dividerColor())
          .margin({ left: 60, right: AppSpacing.XL })
      }
    }
    .width('100%')
    .onClick(onClick)
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  // 有主题背景图时铺满整页的层透明，背景由根部的 HomeThemeBackdrop 铺。
  surfaceColor(): string {
    return ThemeRuntime.homeSurfaceColor(this.appDarkMode);
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  glassCardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  dividerColor(): string {
    return ThemeRuntime.hairlineColor(this.appDarkMode);
  }

}
