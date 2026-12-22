import { router, SymbolGlyphModifier } from '@kit.ArkUI';
import deviceInfo from '@ohos.deviceInfo';
import { HdsListItem, HdsSwipeActionOptions } from '../platform/Hds';
import { AccountCommerceApi } from '../account/AccountCommerceApi';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { CloudSyncCoordinator } from '../account/CloudSyncCoordinator';
import { CloudSyncDevice } from '../account/CloudSyncModels';
import { CloudSyncSettingsStore } from '../account/CloudSyncSettingsStore';
import { CloudSyncStateStore } from '../account/CloudSyncStateStore';
import { DeviceLayoutService } from '../account/DeviceLayoutService';
import { DeviceLayoutPrevious, DeviceLayoutRecord, DeviceLayoutStore } from '../account/DeviceLayoutStore';
import { CloudSyncChangeTracker } from '../account/CloudSyncChangeTracker';
import { DeleteParticleBurst, DeleteParticleLayer } from '../components/common/DeleteParticles';
import { PageScaffold } from '../components/common/PageScaffold';
import { ImmersiveBackButton } from '../components/ImmersiveBackButton';
import { DeviceLayoutApplySheet } from '../components/reader/DeviceLayoutApplySheet';
import { ReaderLayoutThumbnail } from '../components/reader/ReaderLayoutThumbnail';
import { ReaderDeviceLayout, ReaderDeviceLayouts, ReaderLayoutValues } from '../core/reader/ReaderDeviceLayout';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { CollapsingHeader } from '../utils/CollapsingHeader';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ListDissolve } from '../utils/ListDissolve';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemedDialog } from '../utils/ThemedDialog';

/** 各设备排版：每台设备的排版各存一份，挑一台的拿来用在本机。 */
@Entry
@Component
struct DeviceLayoutsPage {
  @State headerCollapse: number = 0;
  private headerScroller: Scroller = new Scroller();
  @StorageLink('appDarkMode') @Watch('syncBars') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = ImmersiveMaterialRuntime.configuredLightLevel();
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageProp('readerDeviceLayoutRevision') @Watch('onLayoutsChanged') layoutRevision: number = 0;
  @State ready: boolean = false;
  @State refreshing: boolean = false;
  @State loggedIn: boolean = false;
  /** 云同步和“阅读偏好”都开着。 */
  @State syncOn: boolean = false;
  @State ownLayout: ReaderDeviceLayout = new ReaderDeviceLayout();
  @State ownName: string = '';
  @State ownStatus: string = '';
  @State others: DeviceLayoutRecord[] = [];
  /** “换回去”对应的那台设备名，空串表示没有可换回的。 */
  @State previousName: string = '';
  @State undoing: boolean = false;
  @State showApplySheet: boolean = false;
  @State dissolvingKeys: string[] = [];
  @State deleteParticleBursts: DeleteParticleBurst[] = [];
  private selected: DeviceLayoutRecord = new DeviceLayoutRecord();
  private pageWidth: number = 360;
  private pageHeight: number = 780;
  private names: Record<string, string> = {};
  private loadToken: number = 0;
  private deleting: boolean = false;
  private shown: boolean = false;

  aboutToAppear(): void {
    this.open();
  }

  onPageShow(): void {
    this.syncBars();
    // 从登录、云同步设置返回时重新看一遍；第一次显示由 aboutToAppear 负责。
    if (this.shown) this.open();
    this.shown = true;
  }

  onLayoutsChanged(): void {
    if (this.ready && !this.deleting) this.reload();
  }

  private userId(): string {
    return AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
  }

  /** 先显示本地存着的，再去取设备名和最新排版。 */
  private async open(): Promise<void> {
    await AccountSessionStore.load(getContext(this));
    await this.reload();
    if (this.syncOn) await this.refresh(false);
  }

  private async reload(): Promise<void> {
    const token = ++this.loadToken;
    const context = getContext(this);
    try {
      const userId = this.userId();
      const settings = await CloudSyncSettingsStore.load(context, userId);
      const syncOn = !!userId && settings.enabled && settings.readingPreferencesEnabled;
      const own = await DeviceLayoutService.buildOwn(context, CloudSyncCoordinator.deviceName(),
        CloudSyncCoordinator.deviceKind());
      const deviceId = userId ? await CloudSyncStateStore.deviceId(context, userId) : '';
      const others = userId ? await DeviceLayoutStore.others(context, userId, deviceId) : [];
      const previous: DeviceLayoutPrevious | null = await DeviceLayoutStore.previous(context);
      const status = await this.statusText(userId, syncOn, own);
      if (token !== this.loadToken) return;
      this.loggedIn = !!userId;
      this.syncOn = syncOn;
      this.ownLayout = own;
      this.ownName = this.names[deviceId] || own.deviceName;
      this.ownStatus = status;
      this.others = others;
      this.previousName = previous ? (previous.sourceName || '其他设备') : '';
      this.ready = true;
    } catch (e) {
      console.warn('读取各设备排版失败:', e);
      if (token === this.loadToken) this.ready = true;
    }
  }

  private async statusText(userId: string, syncOn: boolean, own: ReaderDeviceLayout): Promise<string> {
    if (!userId) return '登录账号并打开云同步后，会自动存到云端';
    if (!syncOn) return '打开云同步和其中的“阅读偏好”后，会自动存到云端';
    if (!CloudSyncCoordinator.layoutSyncAvailable()) return '同步服务暂时存不了排版，以后会自动再试';
    const state = await DeviceLayoutStore.own(getContext(this), userId);
    const contentKey = ReaderDeviceLayouts.contentKey(own);
    if (state.removedKey && state.removedKey === contentKey) return '本机的排版已从云端删除，下次改排版时会重新存上';
    if (!state.uploadedKey && DeviceLayoutService.isUntouched(own.layout)) return '还没改过排版，改过以后会自动存到云端';
    if (state.uploadedKey !== contentKey) return '有改动，下次同步时存到云端';
    return `${ReaderDeviceLayouts.timeLabel(state.uploadedAt, Date.now())}已存到云端`;
  }

  async refresh(manual: boolean): Promise<void> {
    if (this.refreshing) return;
    if (!this.syncOn) {
      if (manual) HdsFeedback.showToast(this.loggedIn ? '请先打开云同步和“阅读偏好”' : '请先登录账号');
      return;
    }
    this.refreshing = true;
    try {
      const context = getContext(this);
      await this.loadNames();
      await CloudSyncCoordinator.refreshDeviceLayouts(context, manual);
      await this.reload();
      if (manual) HdsFeedback.showToast('已更新');
    } catch (e) {
      console.warn('刷新各设备排版失败:', e);
      await this.reload();
      if (manual) HdsFeedback.showToast(e instanceof Error ? `刷新失败：${e.message}` : '刷新失败，请稍后重试');
    } finally {
      this.refreshing = false;
    }
  }

  /** 设备名以“同步设备”里的为准（可以改名）；取不到时用排版里带的名字。 */
  private async loadNames(): Promise<void> {
    try {
      const response = await AccountCommerceApi.fetchSyncDevices(AccountSessionStore.token());
      const names: Record<string, string> = {};
      (response.devices || []).forEach((device: CloudSyncDevice) => {
        if (device.deviceName) names[device.deviceId] = device.deviceName;
      });
      this.names = names;
      await DeviceLayoutStore.saveNames(getContext(this), this.userId(), names);
    } catch (e) {
      console.warn('读取同步设备名称失败:', e);
    }
  }

  private openLayout(record: DeviceLayoutRecord): void {
    this.selected = record;
    this.showApplySheet = true;
  }

  private onApplied(): void {
    this.showApplySheet = false;
    this.reload();
  }

  async undo(): Promise<void> {
    if (this.undoing) return;
    this.undoing = true;
    try {
      const restored = await DeviceLayoutService.undo(getContext(this));
      HdsFeedback.showToast(restored ? '已换回原来的排版' : '原来的排版已经不在了');
      await this.reload();
    } catch (e) {
      console.warn('换回排版失败:', e);
      HdsFeedback.showToast('没有换回，请稍后重试');
    } finally {
      this.undoing = false;
    }
  }

  async confirmDelete(record: DeviceLayoutRecord): Promise<void> {
    if (!this.syncOn) {
      HdsFeedback.showToast('打开云同步后才能删除云端的排版');
      return;
    }
    const result = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '删除云端的排版',
      message: `删除“${record.name}”存在云端的排版？那台设备自己的排版不受影响，它下次改排版时会重新存上。`,
      buttons: [
        { text: '取消', color: this.subTextColor() },
        { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }
      ]
    });
    if (result.index !== 1) return;
    const context = getContext(this);
    const keys = [record.deviceId];
    this.deleting = true;
    try {
      const fade = ListDissolve.fadeOut(this.getUIContext(), keys, (key: string) => {
        this.dissolvingKeys = [...this.dissolvingKeys, key];
      }, ListDissolve.particles('device_layouts_root', [this.accentColor(), this.primaryTextColor(), this.subTextColor()],
        (key: string): string => this.cardElementId(key), (): DeleteParticleBurst[] => this.deleteParticleBursts,
        (bursts: DeleteParticleBurst[]): void => { this.deleteParticleBursts = bursts; }), ListDissolve.AFTER_DIALOG_MS);
      await DeviceLayoutStore.requestDelete(context, this.userId(), record.deviceId);
      CloudSyncChangeTracker.markPreferenceChanged();
      await fade;
      ListDissolve.commit(this.getUIContext(), () => {
        this.others = this.others.filter((item: DeviceLayoutRecord) => item.deviceId !== record.deviceId);
      }, () => {
        this.dissolvingKeys = ListDissolve.without(this.dissolvingKeys, keys);
      });
    } catch (e) {
      console.warn('删除设备排版失败:', e);
      this.dissolvingKeys = ListDissolve.without(this.dissolvingKeys, keys);
      HdsFeedback.showToast('删除失败，请稍后重试');
    } finally {
      this.deleting = false;
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: '各设备排版', scrollable: false, externalCollapse: this.headerCollapse, edgeToEdge: true,
        content: () => {
          this.pageContent()
        }, actions: () => {
          this.titleActions()
        } })

      if (this.deleteParticleBursts.length > 0) {
        DeleteParticleLayer({ bursts: this.deleteParticleBursts })
      }
    }
    .id('device_layouts_root')
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onSizeChange((_previous: SizeOptions, current: SizeOptions) => {
      if (Number(current.width) > 0) this.pageWidth = Number(current.width);
      if (Number(current.height) > 0) this.pageHeight = Number(current.height);
    })
    .bindSheet($$this.showApplySheet, this.applySheet(), ImmersiveMaterialRuntime.applySheetMaterial(
      this.immersiveLightLevel, {
        height: '86%',
        dragBar: true,
        showClose: false,
        onDisappear: (): void => { this.showApplySheet = false; }
      }, this.appDarkMode, this.accentColor()))
  }

  @Builder
  applySheet() {
    DeviceLayoutApplySheet({
      record: this.selected,
      screenWidth: this.pageWidth,
      screenHeight: this.pageHeight,
      onApplied: (): void => this.onApplied()
    })
  }

  @Builder
  titleActions() {
    ImmersiveBackButton({
      // 与“会员与账号”的刷新按钮同一套参数：中性色，刷新时变灰。
      icon: $r('sys.symbol.arrow_clockwise'), iconColor: this.primaryTextColor(),
      iconSize: 21, iconOffsetX: 0, darkMode: this.appDarkMode,
      buttonSize: 40, containerWidth: 56, startInset: 8, materialScale: 0.83, compactLayout: true,
      accessibilityLabel: '刷新各设备排版', buttonEnabled: !this.refreshing,
      onBack: () => { this.refresh(true); }
    })
  }

  @Builder
  sectionLabel(label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.LG })
  }

  @Builder
  pageContent() {
    List({ scroller: this.headerScroller, space: AppSpacing.MD }) {
      ListItem() {
        Row()
          .width('100%')
          .height(PageScaffold.BAR_HEIGHT + this.statusBarHeight)
          .hitTestBehavior(HitTestMode.None)
      }

      if (this.ready) {
        if (this.previousName) {
          ListItem() {
            this.undoBar()
          }
        }
        ListItem() {
          this.sectionLabel('本机')
        }
        ListItem() {
          this.ownItem()
        }
        ListItem() {
          this.sectionLabel('其他设备')
        }
        if (this.others.length === 0) {
          ListItem() {
            this.emptyItem()
          }
        }
        ForEach(this.others, (record: DeviceLayoutRecord) => {
          if (deviceInfo.sdkApiVersion >= 26) {
            HdsListItem({
              customItemBuilder: (): void => {
                this.deviceItem(record)
              },
              swipeActionOptions: this.swipeActions(record)
            })
          }
          if (deviceInfo.sdkApiVersion < 26) {
            ListItem() {
              this.deviceItem(record)
            }
            .borderRadius(ThemeRuntime.cardRadius())
            .clip(true)
            .swipeAction({
              end: {
                builder: (): void => {
                  this.swipeDeleteButton(record)
                },
                actionAreaDistance: 64
              },
              edgeEffect: SwipeEdgeEffect.Spring
            })
          }
        }, (record: DeviceLayoutRecord) => `${record.deviceId}_${record.name}_${record.layout.updatedAt}`)

        ListItem() {
          Text(this.others.length > 0 ? '每台设备改了排版会自动更新自己这份，不会动到别的设备。左滑可以删除不用的。' :
            '每台设备改了排版会自动更新自己这份，不会动到别的设备。')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .lineHeight(18)
            .width('100%')
            .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.XS })
        }
      } else {
        ListItem() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(this.accentColor())
        }
        .width('100%')
        .align(Alignment.Center)
        .padding({ top: 48 })
      }

      ListItem() {
        Row()
          .width('100%')
          .height(32 + this.navBarHeight)
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .scrollBar(BarState.Off)
    .width('100%')
    .height('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
    .onDidScroll((yOffset: number) => {
      this.headerCollapse = CollapsingHeader.next(this.headerCollapse, yOffset,
        this.headerScroller.currentOffset().yOffset);
    })
    .onScrollStop(() => {
      const target = CollapsingHeader.settle(this.headerCollapse, this.headerScroller.currentOffset().yOffset);
      if (target !== this.headerCollapse) {
        this.getUIContext().animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
          this.headerCollapse = target;
        });
      }
    })
  }

  @Builder
  undoBar() {
    Row({ space: AppSpacing.LG }) {
      Text(`已换成 ${this.previousName} 的排版`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.undoing ? '正在换…' : '换回去')
        .id('device_layout_undo')
        .fontSize(AppFontSize.BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.accentColor())
        .padding({ top: AppSpacing.LG, bottom: AppSpacing.LG, left: AppSpacing.MD })
        .onClick(() => { this.undo(); })
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    .margin({ top: AppSpacing.LG })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
  }

  @Builder
  thumbnail(layout: ReaderLayoutValues, kind: string) {
    Stack() {
      ReaderLayoutThumbnail({ layout: layout, deviceKind: kind, boxWidth: 92, boxHeight: 96 })
    }
    .width(92)
    .height(96)
  }

  @Builder
  ownItem() {
    Row({ space: AppSpacing.XL }) {
      this.thumbnail(this.ownLayout.layout, this.ownLayout.deviceKind)
      Column({ space: AppSpacing.SM }) {
        Row({ space: AppSpacing.MD }) {
          Text(this.ownName)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.primaryTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          Text('本机')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.accentColor())
            .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: AppSpacing.XXS, bottom: AppSpacing.XXS })
            .borderRadius(ThemeRuntime.mediumRadius())
            .backgroundColor(ThemeRuntime.inputColor(this.appDarkMode))
        }
        Text(ReaderDeviceLayouts.summary(this.ownLayout.layout))
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
        Text(this.ownStatus)
          .id('device_layout_own_status')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .lineHeight(18)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  emptyItem() {
    Column({ space: AppSpacing.LG }) {
      Text(this.syncOn ? '还没有其他设备的排版。在另一台设备上登录同一个账号、打开云同步，改过排版后会出现在这里。' :
        (this.loggedIn ? '打开云同步和其中的“阅读偏好”后，其他设备的排版会显示在这里。' :
          '登录账号并打开云同步后，其他设备的排版会显示在这里。'))
        .fontSize(AppFontSize.BODY)
        .lineHeight(20)
        .fontColor(this.subTextColor())
        .width('100%')
      if (!this.syncOn) {
        Button(this.loggedIn ? '去打开云同步' : '去登录')
          .height(40)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.onAccentColor(ThemeRuntime.buttonColor(this.appDarkMode)))
          .backgroundColor(ThemeRuntime.buttonColor(this.appDarkMode))
          .onClick(() => {
            if (!this.loggedIn) {
              router.pushUrl({ url: 'pages/AccountCenter' });
              return;
            }
            const params = router.getParams() as Record<string, Object> | undefined;
            if (params && params['from'] === 'sync') router.back();
            else router.pushUrl({ url: 'pages/DataSync' });
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  deviceItem(record: DeviceLayoutRecord) {
    Row({ space: AppSpacing.XL }) {
      this.thumbnail(record.layout.layout, record.layout.deviceKind)
      Column({ space: AppSpacing.SM }) {
        Text(record.name)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(ReaderDeviceLayouts.summary(record.layout.layout))
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
        Text(`${ReaderDeviceLayouts.kindLabel(record.layout.deviceKind)} · ` +
          `${ReaderDeviceLayouts.timeLabel(record.layout.updatedAt, Date.now())}更新`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([this.subTextColor()])
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .opacity(ListDissolve.opacity(this.isDissolving(record)))
    .scale(ListDissolve.scale(this.isDissolving(record)))
    .blur(ListDissolve.blur(this.isDissolving(record)))
    .hitTestBehavior(this.isDissolving(record) ? HitTestMode.None : HitTestMode.Default)
    .id(this.cardElementId(record.deviceId))
    .accessibilityGroup(true)
    .onClick(() => this.openLayout(record))
  }

  private swipeActions(record: DeviceLayoutRecord): HdsSwipeActionOptions {
    return { icons: [
      { icon: new SymbolGlyphModifier($r('sys.symbol.trash')),
        backgroundColor: ThemeRuntime.dangerColor(this.appDarkMode),
        iconOptions: { accessibilityText: '删除' },
        onAction: () => { this.confirmDelete(record); } }
    ] };
  }

  @Builder
  swipeDeleteButton(record: DeviceLayoutRecord) {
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
    .onClick(() => { this.confirmDelete(record); })
  }

  private isDissolving(record: DeviceLayoutRecord): boolean {
    return this.dissolvingKeys.length > 0 && this.dissolvingKeys.indexOf(record.deviceId) >= 0;
  }

  private cardElementId(key: string): string {
    return `device_layout_card_${key}`;
  }

  private pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  private cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  private primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  private subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  private accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }
}
