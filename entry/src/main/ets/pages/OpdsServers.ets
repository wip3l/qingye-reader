import { router, promptAction, SymbolGlyphModifier } from '@kit.ArkUI';
import deviceInfo from '@ohos.deviceInfo';
import { HdsListItem, HdsSwipeActionOptions } from '../platform/Hds';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { syncSystemBars } from '../utils/SystemBars';
import { OpdsServerConfig, OPDS_KIND_BOOKORBIT, OPDS_LOGIN_WEB, opdsUsesWebLogin } from '../opds/OpdsModels';
import { bookOrbitCatalogUrl, bookOrbitSiteUrl } from '../opds/BookOrbitSync';
import { BookOrbitSyncClient } from '../opds/BookOrbitSyncClient';
import { BookOrbitSession } from '../opds/BookOrbitSession';
import { BookOrbitTokens, bookOrbitLibrariesUrl, bookOrbitTokensFromSecret } from '../opds/BookOrbitWeb';
import { OpdsSettingsStore } from '../opds/OpdsSettingsStore';
import { OpdsSecretStore } from '../opds/OpdsSecretStore';
import { OpdsClient } from '../opds/OpdsClient';
import { OpdsError } from '../opds/OpdsError';
import { OpdsKavita } from '../opds/OpdsKavita';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ListDissolve } from '../utils/ListDissolve';
import { DeleteParticleBurst, DeleteParticleLayer } from '../components/common/DeleteParticles';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { AdaptiveSwitch } from '../components/AdaptiveSwitch';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { CollapsingHeader } from '../utils/CollapsingHeader';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { ImmersiveMaterialSurface } from '../components/ImmersiveMaterialSurface';
import { PopupMenuAction } from '../components/common/PopupMenuAction';
import { DialogStyle } from '../theme/DialogStyle';
import { ThemedDialog } from '../utils/ThemedDialog';

@Entry
@Component
struct OpdsServersPage {
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @State headerCollapse: number = 0;
  private headerScroller: Scroller = new Scroller();
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;

  @State servers: OpdsServerConfig[] = [];
  /** 正在消散的条目 id，见 ListDissolve。 */
  @State dissolvingIds: string[] = [];
  @State deleteParticleBursts: DeleteParticleBurst[] = [];
  @State busy: boolean = false;
  @State busyText: string = '';
  @State busyProgress: number = 0;
  @State showServerActionMenu: boolean = false;
  @State actionServerId: string = '';
  @State contextMenuX: number = 16;
  @State contextMenuY: number = 96;
  @State contextViewportWidth: number = 360;
  @State contextViewportHeight: number = 720;
  @State @Watch('onSystemDialogFlagChanged') showServerEditorDialog: boolean = false;
  @State editingServerId: string = '';
  @State draftName: string = '';
  @State draftBaseUrl: string = '';
  @State draftNeedLogin: boolean = false;
  @State draftUsername: string = '';
  @State draftPassword: string = '';
  @State draftRememberPassword: boolean = true;
  /** 这一页管哪类书库：路由参数 kind=bookorbit 时是 BookOrbit 的列表和表单，否则是通用 OPDS。 */
  @State kind: string = 'opds';
  @State draftSyncEnabled: boolean = true;
  /** 同步账号是否单独填写；否则沿用书库账号。 */
  @State draftSyncSeparate: boolean = false;
  @State draftSyncUsername: string = '';
  @State draftSyncPassword: string = '';
  /** BookOrbit 表单里选的登录方式：网页账号（默认）还是 OPDS 账号。 */
  @State draftWebLogin: boolean = true;
  /** 用网页账号登录、但登录已经过期（或本机没有登录状态）的书库。 */
  @State expiredIds: string[] = [];
  /** 正在编辑的书库原来存的 OPDS 密码；切到网页账号再切回来时填回去。 */
  private savedOpdsPassword: string = '';
  private editorDialogSession: SystemDialogSession = new SystemDialogSession();

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object> | undefined;
    if (params && params['kind'] === OPDS_KIND_BOOKORBIT) this.kind = OPDS_KIND_BOOKORBIT;
    this.syncBars();
    this.loadServers();
  }

  onPageShow(): void {
    this.syncBars();
    // 读完书回来，卡片上的“上次同步”要跟着变。
    if (this.isOrbit() && !this.busy) this.loadServers();
  }

  isOrbit(): boolean {
    return this.kind === OPDS_KIND_BOOKORBIT;
  }

  onBackPress(): boolean {
    if (this.showServerActionMenu) {
      this.closeServerActions();
      return true;
    }
    return false;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: this.isOrbit() ? 'BookOrbit' : 'OPDS 书库', scrollable: false, externalCollapse: this.headerCollapse, content: () => {
        this.pageContent()
      } })

      Column()
        .width(1)
        .height(1)
        .position({ x: this.contextMenuX, y: this.contextMenuY })
        .hitTestBehavior(HitTestMode.None)
        .bindPopup(this.showServerActionMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
          this.serverActionMenu()
        }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
          this.showServerActionMenu = false;
        }))

      if (!this.showServerActionMenu && !this.showServerEditorDialog && !this.busy) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          this.addServerFloatingButton()
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
      }

      if (this.busy) {
        Column({ space: AppSpacing.LG }) {
          Progress({ value: this.busyProgress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .color(this.accentColor())
          Text(this.busyText || '处理中...')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.primaryTextColor())
        }
        .width('78%')
        .padding(AppSpacing.XXL)
        .borderRadius(ThemeRuntime.cardRadius())
        .backgroundColor(this.cardColor())
        .shadow({ radius: 18, color: this.appDarkMode ? '#66000000' : '#28000000' })
        .position({ x: '11%', y: '42%' })
      }

      if (this.deleteParticleBursts.length > 0) {
        DeleteParticleLayer({ bursts: this.deleteParticleBursts })
      }
    }
    .id('opds_servers_root')
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .onAreaChange((_oldValue: Area, newValue: Area) => this.updateContextViewport(newValue))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  pageContent() {
    this.serverList()
  }

  @Builder
  addServerFloatingButton() {
    Stack() {
      ImmersiveMaterialSurface({
        surfaceWidth: 52,
        surfaceHeight: 52,
        darkMode: this.appDarkMode,
        fallbackColor: this.cardColor(),
        glowColor: `#40${this.accentColor().substring(1)}`
      }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(25)
          .fontColor([this.accentColor()])
      }
    }
    .width(52)
    .height(52)
    .margin({ right: AppSpacing.XXL, bottom: this.navBarHeight + 22 })
    .accessibilityText(this.isOrbit() ? '添加 BookOrbit 书库' : '添加 OPDS 书库')
    .onClick(() => {
      this.openAddDialog();
    })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
  }

  @Builder
  serverList() {
    Column() {
      if (this.servers.length === 0) {
        this.emptyGuide()
      } else {
        List({ scroller: this.headerScroller, space: AppSpacing.MD }) {
          ListItem() {
            Row()
              .height(this.listTopInset())
              .hitTestBehavior(HitTestMode.None)
          }

          ForEach(this.servers, (server: OpdsServerConfig) => {
            if (deviceInfo.sdkApiVersion >= 26) {
              HdsListItem({
                customItemBuilder: (): void => {
                  this.serverRow(server)
                },
                swipeActionOptions: this.serverSwipeActions(server)
              })
            }
            if (deviceInfo.sdkApiVersion < 26) {
              ListItem() {
                this.serverRow(server)
              }
              .borderRadius(ThemeRuntime.mediumRadius())
              .clip(true)
              .swipeAction(this.busy ? {} : {
                end: {
                  builder: (): void => {
                    this.serverSwipeButtons(server)
                  },
                  actionAreaDistance: 128,
                  onAction: (): void => {
                    if (!this.busy) this.confirmDeleteServer(server);
                  }
                },
                edgeEffect: SwipeEdgeEffect.Spring
              })
            }
          }, (server: OpdsServerConfig) => server.id)

          ListItem() {
            Text(this.isOrbit() ?
              '点开浏览并下载图书，长按可以编辑或删除\n可下载 EPUB / TXT / MOBI / AZW3 / FB2 / PDF / CBZ' :
              '仅支持下载 EPUB / TXT / MOBI / AZW3 / FB2 格式')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: AppSpacing.XL, bottom: AppSpacing.XL })
          }
        }
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .width('100%')
        .layoutWeight(1)
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
        // 顶栏收起时外层留白同步减少，列表顶边保持贴住页面顶部。
        .margin({ top: -(this.listTopInset() - this.headerCollapse) })
        .zIndex(0)
        .onDidScroll((yOffset: number) => {
          this.headerCollapse = CollapsingHeader.next(this.headerCollapse, yOffset,
            this.headerScroller.currentOffset().yOffset);
        })
        .onScrollStop(() => {
          const target = CollapsingHeader.settle(this.headerCollapse, this.headerScroller.currentOffset().yOffset);
          if (target !== this.headerCollapse) {
            animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
              this.headerCollapse = target;
            });
          }
        })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  serverRow(server: OpdsServerConfig) {
    Row({ space: AppSpacing.LG }) {
      SymbolGlyph(this.isOrbit() ? $r('sys.symbol.star_planet') : $r('sys.symbol.bookshelf'))
        .fontSize(26)
        .fontColor([this.isLoginExpired(server) ? ThemeRuntime.warningColor(this.appDarkMode) : this.accentColor()])
      Column({ space: AppSpacing.XS }) {
        Row({ space: AppSpacing.SM }) {
          Text(server.name)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (this.isOrbit()) {
            // 两种登录方式的书库排在一起，靠这个小标签分清。
            Text(opdsUsesWebLogin(server) ? '网页账号' : 'OPDS 账号')
              .fontSize(11)
              .fontColor(opdsUsesWebLogin(server) ? this.accentColor() : this.subTextColor())
              .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: 2, bottom: 2 })
              .borderRadius(9)
              .backgroundColor(opdsUsesWebLogin(server) ? `#1F${this.accentColor().substring(1)}` : this.softColor())
              .flexShrink(0)
          }
        }
        .width('100%')
        Text(this.isOrbit() ? bookOrbitSiteUrl(server.baseUrl) : OpdsKavita.maskedUrl(server.baseUrl))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.isOrbit() && this.isLoginExpired(server)) {
          Text('登录已过期，点开重新登录')
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeRuntime.warningColor(this.appDarkMode))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (this.isOrbit() && !this.isLoginExpired(server)) {
          Row({ space: AppSpacing.XS }) {
            if (server.syncEnabled) {
              SymbolGlyph($r('sys.symbol.icloud'))
                .fontSize(13)
                .fontColor([this.accentColor()])
            }
            Text(this.orbitSyncText(server))
              .fontSize(AppFontSize.CAPTION)
              .fontColor(server.syncEnabled ? this.accentColor() : this.subTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        if (!this.isOrbit()) {
          Row({ space: AppSpacing.MD }) {
            if (server.authType === 'basic' && server.username) {
              Text(`账号：${server.username}`)
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            Text(server.enabled ? '已启用' : '已停用')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(server.enabled ? this.subTextColor() : ThemeRuntime.dangerColor(this.appDarkMode))
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(17)
        .fontColor([this.subTextColor()])
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .backgroundColor(this.cardColor())
    .borderRadius(ThemeRuntime.cardRadius())
    .opacity(ListDissolve.opacity(this.isDissolving(server.id)))
    .scale(ListDissolve.scale(this.isDissolving(server.id)))
    .blur(ListDissolve.blur(this.isDissolving(server.id)))
    .hitTestBehavior(this.isDissolving(server.id) ? HitTestMode.None : HitTestMode.Default)
    .id(`opds_server_card_${server.id}`)
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction((event: GestureEvent) => {
          if (!this.busy) this.openServerActions(server, event);
        })
    )
    .onClick(() => {
      if (!this.showServerActionMenu && !this.showServerEditorDialog) this.openServer(server);
    })
  }

  private serverSwipeActions(server: OpdsServerConfig): HdsSwipeActionOptions {
    if (this.busy) return { icons: [] };
    return { icons: [
      { icon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil')),
        backgroundColor: ThemeRuntime.buttonColor(this.appDarkMode),
        iconOptions: { accessibilityText: '编辑书库' },
        onAction: () => this.openEditDialog(server) },
      { icon: new SymbolGlyphModifier($r('sys.symbol.trash')),
        backgroundColor: ThemeRuntime.dangerColor(this.appDarkMode),
        iconOptions: { accessibilityText: '删除书库' },
        onAction: () => this.confirmDeleteServer(server) }
    ] };
  }

  @Builder
  serverSwipeButtons(server: OpdsServerConfig) {
    Row() {
      this.serverEditSwipeButton(server)
      this.serverDeleteSwipeButton(server)
    }
    .height('100%')
  }

  @Builder
  serverEditSwipeButton(server: OpdsServerConfig) {
    Column({ space: AppSpacing.XS }) {
      SymbolGlyph($r('sys.symbol.square_and_pencil'))
        .fontSize(22)
        .fontColor(['#FFFFFF'])
      Text('编辑')
        .fontSize(AppFontSize.CAPTION)
        .fontColor('#FFFFFF')
    }
    .width(64)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeRuntime.buttonColor(this.appDarkMode))
    .onClick(() => {
      if (!this.busy) this.openEditDialog(server);
    })
  }

  @Builder
  serverDeleteSwipeButton(server: OpdsServerConfig) {
    Column({ space: AppSpacing.XS }) {
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(22)
        .fontColor(['#FFFFFF'])
      Text('删除')
        .fontSize(AppFontSize.CAPTION)
        .fontColor('#FFFFFF')
    }
    .width(64)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeRuntime.dangerColor(this.appDarkMode))
    .onClick(() => {
      if (!this.busy) this.confirmDeleteServer(server);
    })
  }

  @Builder
  emptyGuide() {
    Column({ space: AppSpacing.LG }) {
      SymbolGlyph(this.isOrbit() ? $r('sys.symbol.star_planet') : $r('sys.symbol.bookshelf'))
        .fontSize(42)
        .fontColor([this.accentColor()])
      Text(this.isOrbit() ? '点击右下角添加 BookOrbit 书库' : '点击右下角添加 Calibre、Komga、Kavita 等 OPDS 书库')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 90, left: 36, right: 36 })
  }

  @Builder
  serverActionMenu() {
    Scroll() {
      Column() {
        this.serverContextActionItem($r('sys.symbol.arrow_clockwise'), '测试连接', this.primaryTextColor(),
          () => this.testActionServer())
        this.serverContextActionItem($r('sys.symbol.square_and_pencil'), '编辑', this.primaryTextColor(),
          () => this.editActionServer())
        this.serverContextActionItem($r('sys.symbol.trash'), '删除', ThemeRuntime.dangerColor(this.appDarkMode),
          () => this.confirmDeleteActionServer())

      }
      .width('100%')
    }
    .width(176)
    .constraintSize({ maxHeight: ImmersiveMaterialRuntime.popupMenuMaxHeight() })
    .scrollBar(BarState.Off)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  serverContextActionItem(icon: Resource, label: string, color: string, action: () => void) {
    PopupMenuAction(icon, label, color, action)
  }

  @Builder
  serverEditorDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text(this.editingServerId ? '编辑书库' : '添加书库')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      // 字段区包一层滚动：弹窗高度受限（如输入法弹出）时底部字段仍可达
      Scroll() {
        Column({ space: AppSpacing.LG }) {
          Column({ space: AppSpacing.SM }) {
            Text('名称').fontSize(AppFontSize.BODY).fontColor(this.subTextColor()).width('100%')
            TextInput({ text: this.draftName, placeholder: '例如：我的 Calibre 书库' })
              .width('100%')
              .height(44)
              .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
              .fontColor(this.primaryTextColor())
              .placeholderColor(this.subTextColor())
              .onChange((value: string) => {
                this.draftName = value;
              })
          }
          .width('100%')
          Column({ space: AppSpacing.SM }) {
            Text('服务器地址').fontSize(AppFontSize.BODY).fontColor(this.subTextColor()).width('100%')
            TextInput({ text: this.draftBaseUrl, placeholder: 'http://192.168.1.10:8080/opds' })
              .width('100%')
              .height(44)
              .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
              .fontColor(this.primaryTextColor())
              .placeholderColor(this.subTextColor())
              .onChange((value: string) => {
                this.draftBaseUrl = value;
              })
          }
          .width('100%')
          Row() {
            Column({ space: AppSpacing.XXS }) {
              Text('需要登录')
                .fontSize(AppFontSize.BODY)
                .fontColor(this.primaryTextColor())
              Text('Calibre、Komga 等的账号；Kavita 填账号可自动获取 OPDS 地址')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            AdaptiveSwitch({
              isOn: this.draftNeedLogin,
              onChange: (value: boolean) => {
                this.draftNeedLogin = value;
              }
            })
          }
          .width('100%')
          if (this.draftNeedLogin) {
            Column({ space: AppSpacing.SM }) {
              Text('账号').fontSize(AppFontSize.BODY).fontColor(this.subTextColor()).width('100%')
              TextInput({ text: this.draftUsername, placeholder: '登录用户名' })
                .width('100%')
                .height(44)
                .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
                .fontColor(this.primaryTextColor())
                .placeholderColor(this.subTextColor())
                .onChange((value: string) => {
                  this.draftUsername = value;
                })
            }
            .width('100%')
            Column({ space: AppSpacing.SM }) {
              Text('密码').fontSize(AppFontSize.BODY).fontColor(this.subTextColor()).width('100%')
              TextInput({ text: this.draftPassword, placeholder: '登录密码' })
                .type(InputType.Password)
                .width('100%')
                .height(44)
                .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
                .fontColor(this.primaryTextColor())
                .placeholderColor(this.subTextColor())
                .onChange((value: string) => {
                  this.draftPassword = value;
                })
            }
            .width('100%')
            Row() {
              Text('记住密码')
                .fontSize(AppFontSize.BODY)
                .fontColor(this.primaryTextColor())
                .layoutWeight(1)
              AdaptiveSwitch({
                isOn: this.draftRememberPassword,
                onChange: (value: boolean) => {
                  this.draftRememberPassword = value;
                }
              })
            }
            .width('100%')
          }
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeEditorDialog())
        Button(this.editingServerId ? '保存' : '添加')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => this.submitEditorDialog())
      }
      .width('100%')
      .margin({ top: AppSpacing.SM })
    }
    .padding(AppSpacing.XXL)
  }

  @Builder
  orbitField(label: string, text: string, placeholder: string, password: boolean, change: (value: string) => void) {
    TextInput({ text: text, placeholder: placeholder })
      .type(password ? InputType.Password : InputType.Normal)
      .height(44)
      .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
      .fontColor(this.primaryTextColor())
      .placeholderColor(this.subTextColor())
      .accessibilityText(label)
      .onChange(change)
  }

  @Builder
  orbitEditorDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text(this.editingServerId ? '编辑 BookOrbit 书库' : '添加 BookOrbit 书库')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      // 字段区包一层滚动：弹窗高度受限（如输入法弹出）时底部字段仍可达
      Scroll() {
        Column({ space: AppSpacing.LG }) {
          Column({ space: AppSpacing.SM }) {
            Text('名称').fontSize(AppFontSize.BODY).fontColor(this.subTextColor()).width('100%')
            this.orbitField('名称', this.draftName, '例如：家里的书库', false, (value: string) => {
              this.draftName = value;
            })
          }
          .width('100%')
          Column({ space: AppSpacing.SM }) {
            Text('站点地址').fontSize(AppFontSize.BODY).fontColor(this.subTextColor()).width('100%')
            this.orbitField('站点地址', this.draftBaseUrl, 'https://books.example.com', false, (value: string) => {
              this.draftBaseUrl = value;
            })
          }
          .width('100%')
          Divider().color(ThemeRuntime.dividerColor(this.appDarkMode))
          // 两种登录方式各是一整块（输入框跟着重建），切换时填的内容才会换过来。
          if (this.draftWebLogin) {
            Column({ space: AppSpacing.MD }) {
              Column({ space: AppSpacing.XXS }) {
                Text('账号')
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.primaryTextColor())
                Text('就是登录 BookOrbit 网页用的账号。密码只在登录时用一次，本机不保存')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.subTextColor())
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              Row({ space: AppSpacing.MD }) {
                Column() {
                  this.orbitField('账号', this.draftUsername, '账号', false, (value: string) => {
                    this.draftUsername = value;
                  })
                }
                .layoutWeight(1)
                Column() {
                  this.orbitField('密码', this.draftPassword, this.editingStillLoggedIn() ? '不改就留空' : '密码', true,
                    (value: string) => {
                      this.draftPassword = value;
                    })
                }
                .layoutWeight(1)
              }
              .width('100%')
              Row({ space: AppSpacing.XS }) {
                Text('没有密码（单点登录）？改用 OPDS 账号')
                  .fontSize(AppFontSize.BODY)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.accentColor())
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(12)
                  .fontColor([this.accentColor()])
              }
              .height(44)
              .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
              .accessibilityGroup(true)
              .accessibilityText('没有密码，改用 OPDS 账号')
              .accessibilityRole(AccessibilityRoleType.BUTTON)
              .onClick(() => this.switchOrbitLogin(false))
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          if (!this.draftWebLogin) {
            Column({ space: AppSpacing.MD }) {
              Column({ space: AppSpacing.XXS }) {
                Text('OPDS 账号')
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.primaryTextColor())
                Text('在 BookOrbit 的设置 › OPDS 里创建，不是网页登录的账号')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.subTextColor())
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              Row({ space: AppSpacing.MD }) {
                Column() {
                  this.orbitField('OPDS 账号', this.draftUsername, '账号', false, (value: string) => {
                    this.draftUsername = value;
                  })
                }
                .layoutWeight(1)
                Column() {
                  this.orbitField('OPDS 密码', this.draftPassword, '密码', true, (value: string) => {
                    this.draftPassword = value;
                  })
                }
                .layoutWeight(1)
              }
              .width('100%')
              Text('改回用网页账号登录')
                .fontSize(AppFontSize.BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentColor())
                .height(44)
                .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .onClick(() => this.switchOrbitLogin(true))
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          Divider().color(ThemeRuntime.dividerColor(this.appDarkMode))
          Row({ space: AppSpacing.MD }) {
            Column({ space: AppSpacing.XXS }) {
              Text('同步阅读进度')
                .fontSize(AppFontSize.BODY)
                .fontColor(this.primaryTextColor())
              Text(this.draftWebLogin ? '开书时取书库里的进度，合书时把本机的推上去' :
                '要先在 BookOrbit 的设置 › KOReader 里建好同步账号')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            AdaptiveSwitch({
              isOn: this.draftSyncEnabled,
              onChange: (value: boolean) => {
                this.draftSyncEnabled = value;
              }
            })
          }
          .width('100%')
          if (!this.draftWebLogin && this.draftSyncEnabled && !this.draftSyncSeparate) {
            Row({ space: AppSpacing.MD }) {
              SymbolGlyph($r('sys.symbol.icloud'))
                .fontSize(18)
                .fontColor([this.accentColor()])
              Text('用上面的账号登录同步')
                .fontSize(AppFontSize.BODY)
                .fontColor(this.primaryTextColor())
                .layoutWeight(1)
              Text('单独填写')
                .fontSize(AppFontSize.BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentColor())
                .height(44)
                .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .onClick(() => {
                  this.draftSyncSeparate = true;
                })
            }
            .width('100%')
            .padding({ left: AppSpacing.LG, right: AppSpacing.XS })
            .borderRadius(ThemeRuntime.mediumRadius())
            .backgroundColor(`#1A${this.accentColor().substring(1)}`)
          }
          if (!this.draftWebLogin && this.draftSyncEnabled && this.draftSyncSeparate) {
            Column({ space: AppSpacing.XS }) {
              Row({ space: AppSpacing.MD }) {
                Column() {
                  this.orbitField('同步账号', this.draftSyncUsername, '同步账号', false, (value: string) => {
                    this.draftSyncUsername = value;
                  })
                }
                .layoutWeight(1)
                Column() {
                  this.orbitField('同步密码', this.draftSyncPassword, '同步密码', true, (value: string) => {
                    this.draftSyncPassword = value;
                  })
                }
                .layoutWeight(1)
              }
              .width('100%')
              Text('改回用上面的账号')
                .fontSize(AppFontSize.BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentColor())
                .height(44)
                .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .onClick(() => {
                  this.draftSyncSeparate = false;
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          if (this.draftSyncEnabled) {
            Text('只同步从这个书库下载的电子书，PDF 和漫画暂不同步。进度按百分比对位，和其他阅读器之间可能差一两页。')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .width('100%')
          }
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closeEditorDialog())
        Button(this.orbitSubmitText())
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => this.submitOrbitDialog())
      }
      .width('100%')
      .margin({ top: AppSpacing.SM })
    }
    .padding(AppSpacing.XXL)
  }

  onSystemDialogFlagChanged(): void {
    if (!this.showServerEditorDialog) this.editorDialogSession.close(this.getUIContext());
  }

  async loadServers(): Promise<void> {
    const all = await OpdsSettingsStore.loadServers(getContext(this));
    const servers = all.filter((item: OpdsServerConfig): boolean => item.kind === this.kind);
    // 网页账号的书库：除了续期被拒时记下的标记，本机没有登录状态（换了设备、从备份恢复）也算过期。
    const expired: string[] = [];
    for (const server of servers) {
      if (!opdsUsesWebLogin(server)) continue;
      let lost = server.loginExpired;
      if (!lost) {
        try {
          const tokens = bookOrbitTokensFromSecret(await OpdsSecretStore.password(getContext(this), server.id));
          lost = !tokens || !tokens.renewable(Date.now());
        } catch (_) {
          lost = true;
        }
      }
      if (lost) expired.push(server.id);
    }
    this.expiredIds = expired;
    this.servers = servers;
  }

  isLoginExpired(server: OpdsServerConfig): boolean {
    return opdsUsesWebLogin(server) && this.expiredIds.indexOf(server.id) >= 0;
  }

  /** 正在编辑一个用网页账号登录、登录还有效的书库：这时不填密码也能保存别的改动。 */
  editingStillLoggedIn(): boolean {
    const existing = this.servers.find((item: OpdsServerConfig): boolean => item.id === this.editingServerId);
    return !!existing && opdsUsesWebLogin(existing) && !this.isLoginExpired(existing);
  }

  orbitSubmitText(): string {
    if (!this.draftWebLogin) return '连接';
    return this.editingStillLoggedIn() && !this.draftPassword ? '保存' : '登录';
  }

  /** 表单里换登录方式。两种方式的账号不是同一个：换回书库原来的方式时填回原来的，否则清空。 */
  switchOrbitLogin(web: boolean): void {
    const existing = this.servers.find((item: OpdsServerConfig): boolean => item.id === this.editingServerId);
    if (existing && opdsUsesWebLogin(existing) === web) {
      this.draftUsername = existing.username;
      this.draftPassword = web ? '' : this.savedOpdsPassword;
    } else {
      this.draftUsername = '';
      this.draftPassword = '';
    }
    this.draftWebLogin = web;
  }

  orbitSyncText(server: OpdsServerConfig): string {
    if (!server.syncEnabled) return '未开启进度同步';
    return server.lastSyncAt > 0 ? `进度同步已开启 · 上次同步 ${this.syncTimeText(server.lastSyncAt)}` : '进度同步已开启';
  }

  private syncTimeText(time: number): string {
    const date = new Date(time);
    const now = new Date();
    const pad = (value: number): string => (value < 10 ? `0${value}` : `${value}`);
    const clock = `${pad(date.getHours())}:${pad(date.getMinutes())}`;
    const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    if (time >= dayStart) return `今天 ${clock}`;
    if (time >= dayStart - 86400000) return `昨天 ${clock}`;
    const day = `${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
    return date.getFullYear() === now.getFullYear() ? `${day} ${clock}` : `${date.getFullYear()}-${day}`;
  }

  openServer(server: OpdsServerConfig): void {
    if (this.busy) return;
    if (this.isLoginExpired(server)) {
      this.openEditDialog(server);
      return;
    }
    router.pushUrl({ url: 'pages/OpdsBrowse', params: { serverId: server.id, title: server.name } })
      .catch((error: Error) => {
        HdsFeedback.showToast(`无法打开书库：${this.message(error)}`);
      });
  }

  openServerActions(server: OpdsServerConfig, event?: GestureEvent): void {
    const finger = event && event.fingerList.length > 0 ? event.fingerList[0] : undefined;
    if (finger) {
      this.contextMenuX = finger.globalX;
      this.contextMenuY = finger.globalY;
    }
    this.actionServerId = server.id;
    this.showServerActionMenu = true;
  }

  closeServerActions(): void {
    this.showServerActionMenu = false;
    this.actionServerId = '';
  }

  actionServer(): OpdsServerConfig | null {
    return this.servers.find((item: OpdsServerConfig): boolean => item.id === this.actionServerId) || null;
  }

  testActionServer(): void {
    const server = this.actionServer();
    this.closeServerActions();
    if (server) this.testServer(server);
  }

  editActionServer(): void {
    const server = this.actionServer();
    this.closeServerActions();
    if (server) this.openEditDialog(server);
  }

  confirmDeleteActionServer(): void {
    const server = this.actionServer();
    this.closeServerActions();
    if (server) this.confirmDeleteServer(server);
  }

  async testServer(server: OpdsServerConfig): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.busyText = `正在连接“${server.name}”...`;
    this.busyProgress = 40;
    try {
      const password = await OpdsSecretStore.password(getContext(this), server.id);
      const catalog = await new OpdsClient(server, password).fetchCatalog(server.baseUrl);
      if (catalog.url !== server.baseUrl) {
        // 地址被自动纠正（尾斜杠、/opds、Kavita 登录换取的地址）：存回配置，下次直接用
        server.baseUrl = catalog.url;
        await OpdsSettingsStore.saveServer(getContext(this), server);
        await this.loadServers();
      }
      this.busyProgress = 100;
      HdsFeedback.showToast(`连接成功，共 ${catalog.feed.entries.length} 个条目`);
    } catch (error) {
      const failure = error instanceof OpdsError ? error : null;
      const detail = failure ? failure.userMessage : this.message(error);
      if (failure && failure.code === 'auth' && !opdsUsesWebLogin(server)) {
        HdsFeedback.showToast(`连接失败：${detail}，请检查账号和密码`);
      } else {
        HdsFeedback.showToast(`连接失败：${detail}`);
      }
      // 网页账号登录过期时卡片上要标出来。
      if (opdsUsesWebLogin(server)) await this.loadServers();
    } finally {
      this.busy = false;
      this.busyText = '';
      this.busyProgress = 0;
    }
  }

  async confirmDeleteServer(server: OpdsServerConfig): Promise<void> {
    const confirmation = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '删除书库',
      message: `确定删除“${server.name}”吗？只会删除本机配置和保存的密码，不会删除远端图书。`,
      buttons: [{ text: '取消', color: this.subTextColor() }, { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
    });
    if (confirmation.index !== 1) return;
    if (opdsUsesWebLogin(server)) {
      // 顺带让服务器作废这次登录；连不上就算了，不等它。
      const secret = await OpdsSecretStore.password(getContext(this), server.id);
      BookOrbitSession.drop(server, secret).catch((): void => {});
    }
    await OpdsSecretStore.deletePassword(getContext(this), server.id);
    await OpdsSecretStore.deletePassword(getContext(this), OpdsSettingsStore.syncSecretId(server.id));
    await OpdsSettingsStore.deleteServer(getContext(this), server.id);
    await this.dissolveAndRemove([server.id], () => {
      this.servers = this.servers.filter((item: OpdsServerConfig): boolean => item.id !== server.id);
    });
    HdsFeedback.showToast('书库已删除');
  }

  isDissolving(id: string): boolean {
    return this.dissolvingIds.length > 0 && this.dissolvingIds.indexOf(id) >= 0;
  }

  /** 从确认框里删除：等它退场后消散，播完在补位动画里执行 remove。 */
  async dissolveAndRemove(ids: string[], remove: () => void): Promise<void> {
    await ListDissolve.fadeOut(this.getUIContext(), ids, (id: string) => {
      this.dissolvingIds = [...this.dissolvingIds, id];
    }, ListDissolve.particles('opds_servers_root', [this.accentColor(), this.primaryTextColor(), this.subTextColor()],
      (id: string): string => `opds_server_card_${id}`, (): DeleteParticleBurst[] => this.deleteParticleBursts,
      (bursts: DeleteParticleBurst[]): void => { this.deleteParticleBursts = bursts; }), ListDissolve.AFTER_DIALOG_MS);
    ListDissolve.commit(this.getUIContext(), remove, () => {
      this.dissolvingIds = ListDissolve.without(this.dissolvingIds, ids);
    });
  }

  openAddDialog(): void {
    if (this.busy) return;
    this.editingServerId = '';
    this.draftName = '';
    this.draftBaseUrl = '';
    this.draftNeedLogin = false;
    this.draftUsername = '';
    this.draftPassword = '';
    this.draftRememberPassword = true;
    this.draftSyncEnabled = true;
    this.draftSyncSeparate = false;
    this.draftSyncUsername = '';
    this.draftSyncPassword = '';
    this.draftWebLogin = true;
    this.savedOpdsPassword = '';
    this.openEditorDialog();
  }

  async openEditDialog(server: OpdsServerConfig): Promise<void> {
    if (this.busy) return;
    this.editingServerId = server.id;
    this.draftName = server.name;
    this.draftBaseUrl = this.isOrbit() ? bookOrbitSiteUrl(server.baseUrl) : server.baseUrl;
    this.draftNeedLogin = server.authType === 'basic';
    this.draftUsername = server.username;
    this.draftRememberPassword = server.rememberPassword;
    // 网页账号的书库存的是令牌不是密码：密码框留空，要重新登录才填。
    this.draftWebLogin = this.isOrbit() && opdsUsesWebLogin(server);
    this.savedOpdsPassword = this.draftWebLogin ? '' : await OpdsSecretStore.password(getContext(this), server.id);
    this.draftPassword = this.savedOpdsPassword;
    this.draftSyncEnabled = server.syncEnabled;
    this.draftSyncSeparate = !!server.syncUsername;
    this.draftSyncUsername = server.syncUsername;
    this.draftSyncPassword = server.syncUsername ?
      await OpdsSecretStore.password(getContext(this), OpdsSettingsStore.syncSecretId(server.id)) : '';
    this.openEditorDialog();
  }

  openEditorDialog(): void {
    this.showServerEditorDialog = true;
    this.editorDialogSession.open(this.getUIContext(), (): void => {
      if (this.isOrbit()) this.orbitEditorDialogContent();
      else this.serverEditorDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示书库编辑弹窗失败:',
      onDismiss: (): void => {
        this.showServerEditorDialog = false;
      }
    });
  }

  closeEditorDialog(): void {
    this.showServerEditorDialog = false;
    this.editingServerId = '';
    this.draftName = '';
    this.draftBaseUrl = '';
    this.draftNeedLogin = false;
    this.draftUsername = '';
    this.draftPassword = '';
    this.draftRememberPassword = true;
    this.draftSyncSeparate = false;
    this.draftSyncUsername = '';
    this.draftSyncPassword = '';
    this.savedOpdsPassword = '';
  }

  /**
   * BookOrbit 表单的“登录 / 连接”，都过了才保存。
   * 网页账号：用账号密码登录一次换回令牌，只存令牌；登录还有效、站点和账号都没改时可以不填密码。
   * OPDS 账号：先连上书库（顺带校验账号），开了同步再校验同步账号。
   */
  async submitOrbitDialog(): Promise<void> {
    if (this.busy) return;
    const site = bookOrbitSiteUrl(this.draftBaseUrl);
    if (!/^https?:\/\//i.test(site)) {
      HdsFeedback.showToast('站点地址必须以 http:// 或 https:// 开头');
      return;
    }
    const web = this.draftWebLogin;
    const username = this.draftUsername.trim();
    const password = this.draftPassword;
    const existing = this.servers.find((item: OpdsServerConfig): boolean =>
      item.id === this.editingServerId);
    const keepLogin = web && !password && !!existing && this.editingStillLoggedIn() &&
      existing.username === username && bookOrbitSiteUrl(existing.baseUrl) === site;
    if (!username || (!password && !keepLogin)) {
      HdsFeedback.showToast(web && this.editingStillLoggedIn() ? '改了站点地址或账号要重新登录，请填写密码' : '请填写账号和密码');
      return;
    }
    const separate = !web && this.draftSyncEnabled && this.draftSyncSeparate;
    const syncUsername = separate ? this.draftSyncUsername.trim() : '';
    const syncPassword = separate ? this.draftSyncPassword : '';
    if (separate && (!syncUsername || !syncPassword)) {
      HdsFeedback.showToast('请填写同步账号和密码');
      return;
    }
    const server = new OpdsServerConfig();
    if (existing) {
      server.id = existing.id;
      server.createdAt = existing.createdAt;
      server.enabled = existing.enabled;
      server.lastSyncAt = existing.lastSyncAt;
    }
    server.kind = OPDS_KIND_BOOKORBIT;
    server.loginMode = web ? OPDS_LOGIN_WEB : 'opds';
    server.name = this.draftName.trim() || 'BookOrbit';
    server.baseUrl = web ? bookOrbitLibrariesUrl(site) : bookOrbitCatalogUrl(site);
    server.authType = 'basic';
    server.username = username;
    server.rememberPassword = true;
    server.syncEnabled = this.draftSyncEnabled;
    server.syncUsername = syncUsername;
    this.showServerEditorDialog = false;
    this.busy = true;
    this.busyText = web ? (keepLogin ? '正在保存...' : '正在登录...') : '正在连接书库...';
    this.busyProgress = 30;
    let failure = '';
    let warning = '';
    let tokens: BookOrbitTokens | null = null;
    try {
      if (web && !keepLogin) {
        try {
          tokens = await BookOrbitSession.login(site, username, password, this.orbitDeviceLabel());
        } catch (error) {
          failure = `登录失败：${this.failureText(error as Object)}`;
        }
      }
      if (!web) {
        try {
          const catalog = await new OpdsClient(server, password).fetchCatalog(server.baseUrl);
          server.baseUrl = catalog.url;
        } catch (error) {
          // 改已有的书库时连不上网（不在家、服务器没开）照样存，账号不对或地址不对才拦下。
          if (existing && this.isOffline(error as Object)) warning = '；暂时连不上书库，账号还没校验';
          else failure = `连接失败：${this.failureText(error as Object)}`;
        }
      }
      if (!web && !failure && !warning && server.syncEnabled) {
        this.busyText = '正在校验同步账号...';
        this.busyProgress = 65;
        try {
          await new BookOrbitSyncClient(server.baseUrl, separate ? syncUsername : username,
            separate ? syncPassword : password).authorize();
        } catch (error) {
          if (existing && this.isOffline(error as Object)) {
            warning = '；暂时连不上同步服务，同步账号还没校验';
          } else {
            const hint = !separate && error instanceof OpdsError && error.code === 'auth' ?
              '。同步账号和书库账号不一样时点“单独填写”，不需要同步就关掉这一项' : '';
            failure = `书库连上了，同步没连上：${this.failureText(error as Object)}${hint}`;
          }
        }
      }
      if (!failure) {
        const context = getContext(this);
        // 原来是网页账号、这次换了登录方式或重新登录：原来那次登录用不上了，让服务器作废它。
        if (existing && opdsUsesWebLogin(existing) && !keepLogin) {
          const stale = await OpdsSecretStore.password(context, existing.id);
          BookOrbitSession.drop(existing, stale).catch((): void => {});
        }
        const saved = await OpdsSettingsStore.saveServer(context, server);
        if (web) {
          if (tokens) {
            const secret = BookOrbitSession.adopt(saved, tokens);
            try {
              await OpdsSecretStore.savePassword(context, saved.id, secret, true);
            } catch (credentialError) {
              await OpdsSecretStore.savePassword(context, saved.id, secret, false);
              warning += '；系统密钥库不可用，这次登录只在本次运行期间有效';
              console.warn('[OPDS] 凭据持久化已降级:', this.message(credentialError as Object));
            }
          }
          await OpdsSecretStore.deletePassword(context, OpdsSettingsStore.syncSecretId(saved.id));
        } else {
          try {
            await OpdsSecretStore.savePassword(context, saved.id, password, true);
            await OpdsSecretStore.savePassword(context, OpdsSettingsStore.syncSecretId(saved.id),
              syncPassword, !!syncPassword);
          } catch (credentialError) {
            await OpdsSecretStore.savePassword(context, saved.id, password, false);
            await OpdsSecretStore.savePassword(context, OpdsSettingsStore.syncSecretId(saved.id),
              syncPassword, false);
            warning += '；系统密钥库不可用，密码仅本次会话有效';
            console.warn('[OPDS] 凭据持久化已降级:', this.message(credentialError as Object));
          }
        }
        await this.loadServers();
        this.busyProgress = 100;
        HdsFeedback.showToast(`${web ? (tokens ? '已登录' : '已保存') : '书库已连接'}${warning}`);
      }
    } catch (error) {
      failure = `保存失败：${this.message(error)}`;
    } finally {
      this.busy = false;
      this.busyText = '';
      this.busyProgress = 0;
    }
    if (failure) {
      // 没保存：把表单原样再打开，改完可以接着试。
      HdsFeedback.showToast(failure);
      this.openEditorDialog();
      return;
    }
    this.closeEditorDialog();
  }

  // 登录时报给 BookOrbit 的设备名，它的“已登录设备”里按这个显示。
  private orbitDeviceLabel(): string {
    let device = '';
    try {
      device = deviceInfo.marketName || deviceInfo.productModel || '';
    } catch (_) {
    }
    return device ? `开源轻页（${device}）` : '开源轻页';
  }

  private failureText(error: Object): string {
    return error instanceof OpdsError ? error.userMessage : this.message(error);
  }

  private isOffline(error: Object): boolean {
    return error instanceof OpdsError && error.code === 'network' && error.httpStatus === 0;
  }

  async submitEditorDialog(): Promise<void> {
    if (this.busy) return;
    const name = this.draftName.trim();
    if (!name) {
      HdsFeedback.showToast('请输入名称');
      return;
    }
    const baseUrl = OpdsSettingsStore.normalizeBaseUrl(this.draftBaseUrl);
    if (!/^https?:\/\//i.test(baseUrl)) {
      HdsFeedback.showToast('服务器地址必须以 http:// 或 https:// 开头');
      return;
    }
    if (this.draftNeedLogin && !this.draftUsername.trim()) {
      HdsFeedback.showToast('请输入账号');
      return;
    }
    const server = new OpdsServerConfig();
    const existing = this.servers.find((item: OpdsServerConfig): boolean =>
      item.id === this.editingServerId);
    if (existing) {
      server.id = existing.id;
      server.createdAt = existing.createdAt;
      server.enabled = existing.enabled;
    }
    server.name = name;
    server.baseUrl = baseUrl;
    server.authType = this.draftNeedLogin ? 'basic' : 'none';
    server.username = this.draftNeedLogin ? this.draftUsername.trim() : '';
    server.rememberPassword = this.draftRememberPassword;
    const password = this.draftNeedLogin ? this.draftPassword : '';
    this.showServerEditorDialog = false;
    this.busy = true;
    this.busyText = '正在保存书库...';
    this.busyProgress = 40;
    try {
      const saved = await OpdsSettingsStore.saveServer(getContext(this), server);
      let credentialWarning = '';
      try {
        await OpdsSecretStore.savePassword(getContext(this), saved.id, password,
          server.rememberPassword && !!password);
      } catch (credentialError) {
        await OpdsSecretStore.savePassword(getContext(this), saved.id, password, false);
        credentialWarning = '；系统密钥库不可用，密码仅本次会话有效';
        console.warn('[OPDS] 凭据持久化已降级:', this.message(credentialError as Object));
      }
      await this.loadServers();
      this.busyProgress = 100;
      HdsFeedback.showToast(`书库已保存${credentialWarning}`);
    } catch (error) {
      HdsFeedback.showToast(`保存失败：${this.message(error)}`);
    } finally {
      this.busy = false;
      this.busyText = '';
      this.busyProgress = 0;
      this.closeEditorDialog();
    }
  }

  message(error: Object): string {
    return OpdsError.message(error);
  }

  updateContextViewport(area: Area): void {
    const width = Number(area.width);
    const height = Number(area.height);
    if (Number.isFinite(width) && width > 0) this.contextViewportWidth = width;
    if (Number.isFinite(height) && height > 0) this.contextViewportHeight = height;
  }

  listTopInset(): number {
    return 56 + this.statusBarHeight;
  }

  syncBars(): void { syncSystemBars(getContext(this), this.appDarkMode, this.pageColor()); }
  pageColor(): string { return ThemeRuntime.pageColor(this.appDarkMode); }
  cardColor(): string { return ThemeRuntime.cardColor(this.appDarkMode); }
  primaryTextColor(): string { return ThemeRuntime.primaryTextColor(this.appDarkMode); }
  subTextColor(): string { return ThemeRuntime.subTextColor(this.appDarkMode); }
  accentColor(): string { return ThemeRuntime.accentColor(this.appDarkMode); }
  softColor(): string { return ThemeRuntime.inputColor(this.appDarkMode); }
}
