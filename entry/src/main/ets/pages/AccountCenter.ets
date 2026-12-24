import { WebParseSettingsStore } from '../utils/WebParseSettingsStore';
import { MembershipBadge } from '../components/common/MembershipBadge';
import { promptAction, router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { iap } from '@kit.IAPKit';
import { util } from '@kit.ArkTS';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import image from '@ohos.multimedia.image';
import { AccountCommerceConfig } from '../account/AccountCommerceConfig';
import { AccountCommerceApi } from '../account/AccountCommerceApi';
import {
  AccountApiError,
  AvatarCrop,
  IapCreditResponse,
  RechargeProduct
} from '../account/AccountCommerceModels';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { MembershipIcons } from '../account/MembershipIcons';
import { AccountIdentity } from '../account/AccountIdentity';
import { copyUserNo } from '../account/AccountIdentityCopy';
import { MembershipCommerceService } from '../account/MembershipCommerceService';
import { MembershipGiftRules } from '../account/MembershipGiftRules';
import { MembershipTopUp, TopUpPlan } from '../account/MembershipTopUp';
import { CustomThemeQuota } from '../account/CustomThemeQuota';
import {
  HuaweiMemberDelivery, HuaweiSubscriptionInfo, MembershipOrder, MembershipProduct, MembershipPromotion, MembershipQuote,
  MembershipSnapshot
} from '../account/MembershipModels';
import { HuaweiMembershipService } from '../account/HuaweiMembershipService';
import { HuaweiMemberOffer, HuaweiMemberPrice } from '../account/HuaweiMemberPrice';
import { CloudSyncSummary } from '../account/CloudSyncModels';
import { HuaweiAccountService } from '../account/HuaweiAccountService';
import { CloudAutoSync } from '../account/CloudAutoSync';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { SuperExclusiveThemes } from '../theme/ThemeModels';
import { syncSystemBars } from '../utils/SystemBars';
import { HdsFeedback } from '../utils/HdsFeedback';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { DialogStyle } from '../theme/DialogStyle';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { PageScaffold } from '../components/common/PageScaffold';
import { ImmersiveHeaderAction } from '../components/ImmersiveHeaderAction';
import { selectImages } from '../platform/Files';
import { PlatformInfo } from '../platform/PlatformInfo';
import { ThemedDialog } from '../utils/ThemedDialog';
import {
  checkExternalRecharge, EXTERNAL_RECHARGE_AVAILABLE, ExternalRechargeResult, redeemRechargeCode, startExternalRecharge
} from '../platform/Payments';

class BenefitLadderLine {
  /** 月度一档按类别分行时的类别名；其余档位为空，行首画对勾。 */
  label: string;
  text: string;
  /** 接在 text 后加粗显示的数值。 */
  emphasis: string;

  constructor(label: string, text: string, emphasis: string = '') {
    this.label = label;
    this.text = text;
    this.emphasis = emphasis;
  }
}

class BenefitLadderStep {
  sku: string;
  lead: string;
  lines: BenefitLadderLine[];

  constructor(sku: string, lead: string, lines: BenefitLadderLine[]) {
    this.sku = sku;
    this.lead = lead;
    this.lines = lines;
  }
}

/** 会员与账号：身份、点数、会员开通/续费/升级、礼包、云空间和充值合在一页。 */
@Entry
@Component
struct AccountCenterPage {
  @StorageLink('accountMembershipSku') membershipSku: string = '';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('accountLoggedIn') accountLoggedIn: boolean = false;
  @StorageLink('accountDisplayName') displayName: string = '';
  @StorageLink('accountAvatarUrl') avatarUrl: string = '';
  @StorageLink('accountPoints') points: number = 0;
  @StorageLink('accountPaidPoints') paidPoints: number = 0;
  @StorageLink('accountPromoPoints') promoPoints: number = 0;
  @StorageLink('accountEntitlementsRevision') entitlementsRevision: number = 0;
  @StorageProp('accountUserNo') userNo: number = -1;
  /** 外观设置里的 ID 显示开关（默认关）：关闭时本页也不显示用户编号。 */
  @StorageProp('mineMeetInfoVisible') userNoVisible: boolean = false;
  @StorageProp('accountRegisteredAt') registeredAt: number = 0;
  /** 相遇天数按这个时间算；每次回到本页刷新，过了零点会加一天。 */
  @State meetNow: number = Date.now();
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @State loading: boolean = false;
  @State purchasingProductId: string = '';
  @State products: RechargeProduct[] = AccountCommerceConfig.rechargeProducts();
  @State memberProducts: MembershipProduct[] = [];
  @State membership: MembershipSnapshot = new MembershipSnapshot();
  /** 华为自动续期订阅（自动续费中、下次扣费），随账号快照更新。 */
  @State huaweiSubscription: HuaweiSubscriptionInfo | null = null;
  /** 服务端支持华为直购会员（拿到了商品配置）时为 true；旧服务端只显示点数开通。 */
  @State huaweiPayReady: boolean = false;
  /** 华为商店的价格与促销优惠，按 MembershipIcons.SKUS 的顺序；没查到时用原价点数 ÷ 10。 */
  @State huaweiPrices: HuaweiMemberPrice[] = [];
  @State selectedSku: string = 'ANNUAL';
  @State memberBusy: boolean = false;
  @State agreed: boolean = false;
  @State memberError: string = '';
  @State orders: MembershipOrder[] = [];
  @State ordersExpanded: boolean = false;
  @State sourceUsage: CloudSyncSummary = new CloudSyncSummary();
  @State showRechargeSheet: boolean = false;
  /** 充值差额后开通：充值点不够时先用华为支付充值档位补上差额，到账后自动扣点。 */
  @State showTopUpSheet: boolean = false;
  @State topUpPlans: TopUpPlan[] = [];
  @State topUpIndex: number = 0;
  /** CHOOSE 选方案、PAYING 充值中、UPGRADING 扣点中、STALLED 充值到账但还没开通。 */
  @State topUpStage: string = 'CHOOSE';
  @State topUpSku: string = '';
  /** 开通、续费或升级。 */
  @State topUpAction: string = '';
  /** 打开面板时的报价扣点数；到账后报价没变才自动扣点。 */
  @State topUpNeed: number = 0;
  @State topUpPaidPayments: number = 0;
  @State topUpCreditedPoints: number = 0;
  /** STALLED 时的说明，以及新报价还差的点数（0 表示点数够或需要重试）。 */
  @State topUpNotice: string = '';
  @State topUpShort: number = 0;
  /** STALLED 时点数已经够、等用户确认的新报价。 */
  @State topUpQuote: MembershipQuote | null = null;
  /** 安卓：兑换码输入框与是否正在兑换。 */
  @State redeemCodeInput: string = '';
  @State redeeming: boolean = false;
  /** 安卓：已在浏览器打开收银台、还没确认结果的支付宝订单；回到本页时查单。 */
  private pendingRechargeOrderId: string = '';
  private checkingRecharge: boolean = false;
  @State compareExpanded: boolean = false;
  @State editingProfile: boolean = false;
  @State profileNameInput: string = '';
  @State profileAvatarPreview: string = '';
  @State profileAvatarPixelMap: image.PixelMap | null = null;
  @State profileAvatarBase64: string = '';
  @State profileAvatarCrop: AvatarCrop | null = null;
  @State profileAvatarSourceWidth: number = 0;
  @State profileAvatarSourceHeight: number = 0;
  @State cropAnimated: boolean = false;
  @State removeProfileAvatar: boolean = false;
  @State savingProfile: boolean = false;
  @State croppingAvatar: boolean = false;
  @State cropSourceUri: string = '';
  @State cropSourceWidth: number = 0;
  @State cropSourceHeight: number = 0;
  @State cropZoom: number = 1;
  @State cropOffsetX: number = 0;
  @State cropOffsetY: number = 0;
  @State processingCrop: boolean = false;
  @State viewportWidth: number = 0;
  @State viewportHeight: number = 0;
  private cropPanOriginX: number = 0;
  private cropPanOriginY: number = 0;
  private readonly cropBoxSize: number = 280;
  private pointsUsageDialogSession: SystemDialogSession = new SystemDialogSession();
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  /** 上次显示时是否已登录：从用户名登录页回来要补做登录后的刷新，申请注销后回来要清掉会员信息。 */
  private shownLoggedIn: boolean = false;

  aboutToAppear(): void {
    this.applyAccountMembership();
    if (this.huaweiServicesAvailable() && HuaweiMembershipService.cachedReady()) {
      this.huaweiPayReady = true;
      this.applyHuaweiPrices();
    }
    this.shownLoggedIn = AccountSessionStore.isLoggedIn();
    this.initialize();
    this.syncBars();
  }

  onPageShow(): void {
    this.syncBars();
    this.meetNow = Date.now();
    const loggedIn = AccountSessionStore.isLoggedIn();
    if (loggedIn && !this.shownLoggedIn) {
      this.shownLoggedIn = true;
      this.afterLogin();
      return;
    }
    if (!loggedIn && this.shownLoggedIn) {
      this.shownLoggedIn = false;
      this.resetLoggedOutState();
      return;
    }
    // 安卓：从浏览器的支付宝收银台回来，查一下刚才的订单。
    if (this.pendingRechargeOrderId) {
      this.checkPendingRecharge();
    }
    // 从我的权益页领取礼包后返回，入口提示要跟着更新。
    if (this.accountLoggedIn) {
      this.applyAccountMembership();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      PageScaffold({ title: '会员与账号', bottomInset: this.showPurchaseBar() ? 32 + this.purchaseBarHeight() : 32,
        content: () => {
          this.pageContent()
        }, actions: () => {
          this.titleActions()
        } })
      if (this.showPurchaseBar()) {
        this.purchaseBar()
      }
      // 充值差额面板的挂点；付款和扣点途中不能划走。
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showTopUpSheet, this.topUpSheet(), {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: this.cardColor(),
          onWillDismiss: (): void => {
            if (!this.topUpBusy()) this.showTopUpSheet = false;
          }
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet($$this.showRechargeSheet, this.rechargeSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      backgroundColor: this.cardColor(),
      onDisappear: () => {
        this.showRechargeSheet = false;
      }
    })
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = this.areaDimension(newValue.width);
      const height = this.areaDimension(newValue.height);
      if (width > 0 && Math.abs(width - this.viewportWidth) >= 1) {
        this.viewportWidth = width;
      }
      if (height > 0 && Math.abs(height - this.viewportHeight) >= 1) {
        this.viewportHeight = height;
      }
    })
  }

  @Builder
  pageContent() {
    Column({ space: AppSpacing.LG }) {
      if (this.editingProfile && this.accountLoggedIn) {
        if (this.croppingAvatar) {
          this.avatarCropper()
        } else {
          this.profileEditor()
        }
      } else {
        this.memberCard()
        if (this.membership.restricted) {
          this.noticeBanner('账号存在退款欠款，会员权益已暂停。充值后会自动抵扣，补齐即恢复。')
        }
        if (this.memberError) {
          Text(this.memberError)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .width('100%')
            .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
        }
        if (this.purchasableProducts().length > 0) {
          this.planSection()
        }
        // 终身超级会员已是最高档，对比表收成一行，需要时再展开。
        if (this.isSuperMember() && !this.compareExpanded) {
          this.compareEntry()
        } else {
          this.benefitsCard()
        }
        if (this.accountLoggedIn) {
          this.serviceList()
          this.accountActions()
        } else {
          this.loginGuide()
        }
        this.serviceHint()
      }
    }
    .width('100%')
    .padding({
      left: AppSpacing.LG,
      right: AppSpacing.LG,
      top: 14
    })
  }

  @Builder
  titleActions() {
    if (this.accountLoggedIn) {
      ImmersiveHeaderAction({
        icon: $r('sys.symbol.arrow_clockwise'),
        actionEnabled: !this.loading,
        accessibilityLabel: '刷新账号',
        onTap: () => { this.refreshAccount(); }
      })
        .margin({ right: AppSpacing.XL })
    }
  }

  async initialize(): Promise<void> {
    try {
      await HuaweiAccountService.initialize(this.context);
      if (AccountSessionStore.isLoggedIn() && AccountCommerceConfig.isServerConfigured()) {
        await this.refreshMembership(true);
        if (this.huaweiServicesAvailable()) {
          await this.loadIapProducts();
          await this.recoverUnfinishedPurchases();
          await this.loadHuaweiMembership();
        }
      } else if (AccountCommerceConfig.isServerConfigured()) {
        await this.refreshMembership(false);
      }
    } catch (e) {
      console.warn('初始化账号中心失败:', e);
    }
  }

  applyAccountMembership(): void {
    const account = AccountSessionStore.account();
    this.membership = account.membership || new MembershipSnapshot();
    this.huaweiSubscription = account.huaweiSubscription || null;
  }

  /**
   * 华为直购会员：拿商品配置与本地价格，再补报华为侧没处理完的会员订单（掉单、续费）。
   * 服务端还不支持时保持只用充值点开通。
   */
  async loadHuaweiMembership(): Promise<void> {
    try {
      const config = await HuaweiMembershipService.memberConfig();
      this.huaweiPayReady = config.products.length > 0;
    } catch (e) {
      this.huaweiPayReady = false;
      console.warn('加载华为会员商品失败:', e);
      return;
    }
    await HuaweiMembershipService.loadPrices(this.context);
    this.applyHuaweiPrices();
    const recovered = await HuaweiMembershipService.recover(this.context);
    this.applyAccountMembership();
    const fresh = recovered.filter((item: HuaweiMemberDelivery) => item.status === 'OPENED' || item.status === 'CREDITED');
    if (fresh.length > 0) {
      HdsFeedback.showToast(this.huaweiResultMessage(fresh));
      this.orders = [];
      this.ordersExpanded = false;
      this.ensureSelectableSku();
    }
  }

  applyHuaweiPrices(): void {
    this.huaweiPrices = MembershipIcons.SKUS.map((sku: string): HuaweiMemberPrice =>
      HuaweiMembershipService.cachedPrice(sku));
  }

  /** 华为账号登录、应用内充值依赖华为账号服务和应用内支付，安卓上没有：只走用户名登录，不开放充值。 */
  huaweiServicesAvailable(): boolean {
    return !PlatformInfo.ANDROID;
  }

  /** 打开用户名登录页；register 为真时直接停在“注册”页签。 */
  openPasswordLogin(register: boolean = false): void {
    if (!AccountCommerceConfig.isServerConfigured()) {
      HdsFeedback.showToast('请先配置账号服务端地址');
      return;
    }
    if (register) {
      router.pushUrl({ url: 'pages/AccountPasswordLogin', params: { mode: 'register' } });
    } else {
      router.pushUrl({ url: 'pages/AccountPasswordLogin' });
    }
  }

  openRecharge(): void {
    // 安卓上没有应用内支付：走平台层的应用外充值（支付宝 + 兑换码）；都没有时才提示去鸿蒙设备。
    if (!this.huaweiServicesAvailable() && !EXTERNAL_RECHARGE_AVAILABLE) {
      HdsFeedback.showToast('安卓版暂未开放充值，可在鸿蒙设备上充值，点数随账号同步');
      return;
    }
    this.showRechargeSheet = true;
  }

  async login(): Promise<void> {
    if (this.loading) {
      return;
    }
    if (!AccountCommerceConfig.isServerConfigured()) {
      HdsFeedback.showToast('请先配置账号服务端地址');
      return;
    }
    this.loading = true;
    try {
      await HuaweiAccountService.login(this.context);
      this.shownLoggedIn = true;
      HdsFeedback.showToast(HuaweiAccountService.lastLoginCancelledDeletion ?
        '登录成功，已撤销账号注销申请' : '登录成功，点数、会员和主题权益已同步');
      await this.afterLogin();
    } catch (e) {
      const error = e as BusinessError;
      // 1001502012: the user dismissed the authorization sheet.
      if (error.code !== 1001502005 && error.code !== 1001502012) {
        HdsFeedback.showToast(this.errorMessage(e, '华为账号登录失败'));
      }
    } finally {
      this.loading = false;
    }
  }

  /** 登录成功后（华为账号或用户名登录页返回）拉取会员、内购商品与未完成订单。 */
  async afterLogin(): Promise<void> {
    // 换设备登录后立即拉取云空间的书籍与字体，不必等回到前台或打开云空间页。
    CloudAutoSync.schedule(this.context, 0);
    try {
      await this.refreshMembership(false);
      if (this.huaweiServicesAvailable()) {
        await this.loadIapProducts();
        await this.recoverUnfinishedPurchases();
        await this.loadHuaweiMembership();
      }
    } catch (e) {
      console.warn('登录后刷新账号失败:', e);
    }
  }

  resetLoggedOutState(): void {
    this.editingProfile = false;
    this.membership = new MembershipSnapshot();
    this.huaweiSubscription = null;
    this.huaweiPayReady = false;
    HuaweiMembershipService.clearCache();
    this.orders = [];
    this.ordersExpanded = false;
  }

  async refreshAccount(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    try {
      await this.refreshMembership(true);
      CloudAutoSync.schedule(this.context, 0);
      if (!this.memberError) HdsFeedback.showToast('账号数据已同步');
    } finally {
      this.loading = false;
    }
  }

  /**
   * 读取会员目录与账号快照。fetchAccount 为 true 时重新拉取账号；登录流程刚拉取过时传 false。
   * 未完成的会员购买先按原请求标识重试，结果不确定时不影响账号刷新。
   */
  async refreshMembership(fetchAccount: boolean): Promise<void> {
    if (this.memberBusy) return;
    this.memberBusy = true;
    this.memberError = '';
    try {
      const token = AccountSessionStore.isLoggedIn() ? AccountSessionStore.token() : '';
      try {
        this.memberProducts = (await AccountCommerceApi.fetchMembershipCatalog(token)).products || [];
        this.ensureSelectableSku();
      } catch (e) {
        this.memberError = this.errorMessage(e, '会员方案暂时无法加载，请稍后刷新');
      }
      if (!AccountSessionStore.isLoggedIn()) return;
      try {
        await MembershipCommerceService.recover(this.context);
      } catch (e) {
        this.memberError = this.errorMessage(e, '上次会员购买仍在确认，请稍后刷新');
      }
      if (fetchAccount) {
        await HuaweiAccountService.refresh(this.context);
      }
      this.applyAccountMembership();
      AccountCommerceApi.fetchSyncSummary(AccountSessionStore.token()).then((summary: CloudSyncSummary) => {
        this.sourceUsage = summary;
      }).catch(() => undefined);
    } catch (e) {
      this.memberError = this.errorMessage(e, '账号数据同步失败，请稍后刷新');
    } finally {
      this.memberBusy = false;
    }
  }

  ensureSelectableSku(): void {
    const selected = this.selectedProduct();
    if (selected && selected.salesEnabled && this.purchaseBlockReason(selected) === '') return;
    const available = this.memberProducts.find((item: MembershipProduct) =>
      item.salesEnabled && this.purchaseBlockReason(item) === '');
    if (available) {
      this.selectedSku = available.sku;
    } else if (this.membershipSku) {
      // 没有可买的档位（终身超级会员）时，对比表停在当前档位。
      this.selectedSku = this.membershipSku;
    }
  }

  async logout(): Promise<void> {
    const result = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '退出登录',
      message: '点数、会员和主题权益仍保存在云端，下次登录后会自动恢复。',
      buttons: [
        { text: '取消', color: this.subTextColor() },
        { text: '退出', color: ThemeRuntime.dangerColor(this.appDarkMode) }
      ]
    });
    if (result.index !== 1) {
      return;
    }
    await HuaweiAccountService.logout(this.context);
    this.shownLoggedIn = false;
    // 退出后字体下拉框不再显示云端未下载的字体。
    CloudAutoSync.schedule(this.context, 0);
    this.resetLoggedOutState();
    HdsFeedback.showToast('已退出登录');
  }

  beginEditProfile(): void {
    this.releaseProfileAvatarPreview();
    this.profileNameInput = this.displayName || '华为用户';
    this.profileAvatarPreview = this.avatarUrl;
    this.profileAvatarBase64 = '';
    this.profileAvatarCrop = null;
    this.removeProfileAvatar = false;
    this.editingProfile = true;
  }

  cancelEditProfile(): void {
    if (this.savingProfile || this.processingCrop) {
      return;
    }
    this.editingProfile = false;
    this.croppingAvatar = false;
    this.profileAvatarBase64 = '';
    this.releaseProfileAvatarPreview();
  }

  async pickProfileAvatar(): Promise<void> {
    if (this.savingProfile) {
      return;
    }
    let file: fs.File | null = null;
    let source: image.ImageSource | null = null;
    try {
      const photoUris = await selectImages(this.context, 1);
      if (photoUris.length === 0) {
        return;
      }
      const uri = photoUris[0];
      file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      source = image.createImageSource(file.fd);
      const info = await source.getImageInfo();
      if (!info.size.width || !info.size.height) {
        throw new Error('无法读取图片尺寸');
      }
      const frames = await source.getFrameCount();
      if (frames > 1) {
        if (!await this.ensureAnimatedAvatarAccess()) return;
        if (fs.statSync(file.fd).size > 2 * 1024 * 1024 || frames > 120 ||
          info.size.width > 1024 || info.size.height > 1024 ||
          info.size.width * info.size.height * frames > 32 * 1024 * 1024) {
          HdsFeedback.showToast('请选择 2MB 内、最多 120 帧、单帧不超过 1024×1024 的较小动图');
          return;
        }
      }
      this.cropAnimated = frames > 1;
      this.cropSourceUri = uri;
      this.cropSourceWidth = info.size.width;
      this.cropSourceHeight = info.size.height;
      this.cropZoom = 1;
      this.cropOffsetX = 0;
      this.cropOffsetY = 0;
      this.croppingAvatar = true;
    } catch (e) {
      console.error('选择账号头像失败:', e);
      HdsFeedback.showToast('头像读取失败，请换一张图片重试');
    } finally {
      if (source) {
        try {
          await source.release();
        } catch (e) {
        }
      }
      if (file) {
        try {
          fs.closeSync(file);
        } catch (e) {
        }
      }
    }
  }

  cancelAvatarCrop(): void {
    if (this.processingCrop) {
      return;
    }
    this.croppingAvatar = false;
    this.cropSourceUri = '';
  }

  async confirmAvatarCrop(): Promise<void> {
    if (this.processingCrop || !this.cropSourceUri) {
      return;
    }
    this.processingCrop = true;
    let file: fs.File | null = null;
    let source: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      file = fs.openSync(this.cropSourceUri, fs.OpenMode.READ_ONLY);
      if (this.cropAnimated) {
        if (!this.canUseAnimatedAvatar()) {
          HdsFeedback.showToast('动态头像仅限有效的终身会员和终身超级会员使用');
          return;
        }
        const size = fs.statSync(file.fd).size;
        if (size <= 0 || size > 2 * 1024 * 1024) throw new Error('动态头像大小不能超过 2MB');
        const bytes = new Uint8Array(size);
        let read = 0;
        while (read < size) {
          const chunk = new ArrayBuffer(size - read);
          const count = await fs.read(file.fd, chunk, { offset: read, length: chunk.byteLength });
          if (count <= 0) throw new Error('动态头像读取不完整');
          bytes.set(new Uint8Array(chunk, 0, count), read);
          read += count;
        }
        const crop = new AvatarCrop();
        crop.size = Math.max(1, Math.round(Math.min(this.cropSourceWidth, this.cropSourceHeight) / this.cropZoom));
        crop.left = Math.round((this.cropSourceWidth - crop.size) * (this.cropOffsetX + 1) / 2);
        crop.top = Math.round((this.cropSourceHeight - crop.size) * (this.cropOffsetY + 1) / 2);
        this.profileAvatarBase64 = new util.Base64Helper().encodeToStringSync(bytes);
        this.releaseProfileAvatarPreview();
        this.profileAvatarCrop = crop;
        this.profileAvatarSourceWidth = this.cropSourceWidth;
        this.profileAvatarSourceHeight = this.cropSourceHeight;
        this.profileAvatarPreview = this.cropSourceUri;
        this.removeProfileAvatar = false;
        this.croppingAvatar = false;
        this.cropSourceUri = '';
        HdsFeedback.showToast('动态头像裁剪完成，保存后生效');
        return;
      }
      source = image.createImageSource(file.fd);
      // Decode to a bounded working image first. Supplying desiredRegion and
      // desiredSize together lets some decoders scale before cropping, which
      // makes a region calculated from the original image invalid.
      const maxSourceSize = Math.max(this.cropSourceWidth, this.cropSourceHeight);
      const decodeScale = Math.min(1, 2048 / Math.max(1, maxSourceSize));
      const decodeWidth = Math.max(1, Math.round(this.cropSourceWidth * decodeScale));
      const decodeHeight = Math.max(1, Math.round(this.cropSourceHeight * decodeScale));
      pixelMap = await source.createPixelMap({
        desiredSize: {
          width: decodeWidth,
          height: decodeHeight
        }
      });
      const decodedInfo = await pixelMap.getImageInfo();
      const workingWidth = decodedInfo.size.width;
      const workingHeight = decodedInfo.size.height;
      const workingMinSize = Math.min(workingWidth, workingHeight);
      const cropSize = Math.max(1, Math.min(workingMinSize, Math.round(workingMinSize / this.cropZoom)));
      const cropX = this.clamp(
        Math.round((workingWidth - cropSize) * (this.cropOffsetX + 1) / 2),
        0,
        Math.max(0, workingWidth - cropSize)
      );
      const cropY = this.clamp(
        Math.round((workingHeight - cropSize) * (this.cropOffsetY + 1) / 2),
        0,
        Math.max(0, workingHeight - cropSize)
      );
      await pixelMap.crop({
        x: cropX,
        y: cropY,
        size: {
          width: cropSize,
          height: cropSize
        }
      });
      const croppedInfo = await pixelMap.getImageInfo();
      await pixelMap.scale(
        256 / Math.max(1, croppedInfo.size.width),
        256 / Math.max(1, croppedInfo.size.height)
      );
      packer = image.createImagePacker();
      const packed = await packer.packToData(pixelMap, {
        format: 'image/jpeg',
        quality: 82,
        bufferSize: 512 * 1024
      });
      this.profileAvatarBase64 =
        new util.Base64Helper().encodeToStringSync(new Uint8Array(packed));
      this.releaseProfileAvatarPreview();
      this.profileAvatarPixelMap = pixelMap;
      this.profileAvatarCrop = null;
      pixelMap = null;
      this.profileAvatarPreview = '';
      this.removeProfileAvatar = false;
      this.croppingAvatar = false;
      this.cropSourceUri = '';
      HdsFeedback.showToast('头像裁剪完成');
    } catch (e) {
      console.error('裁剪账号头像失败:', e);
      HdsFeedback.showToast('头像裁剪失败，请换一张图片重试');
    } finally {
      if (pixelMap) {
        try {
          await pixelMap.release();
        } catch (e) {
        }
      }
      if (source) {
        try {
          await source.release();
        } catch (e) {
        }
      }
      if (packer) {
        try {
          await packer.release();
        } catch (e) {
        }
      }
      if (file) {
        try {
          fs.closeSync(file);
        } catch (e) {
        }
      }
      this.processingCrop = false;
    }
  }

  startCropPan(): void {
    this.cropPanOriginX = this.cropOffsetX;
    this.cropPanOriginY = this.cropOffsetY;
  }

  updateCropPan(event: GestureEvent): void {
    const maxX = this.cropMaxTranslateX();
    const maxY = this.cropMaxTranslateY();
    if (maxX > 0) {
      this.cropOffsetX = this.clamp(
        this.cropPanOriginX - event.offsetX / maxX, -1, 1);
    }
    if (maxY > 0) {
      this.cropOffsetY = this.clamp(
        this.cropPanOriginY - event.offsetY / maxY, -1, 1);
    }
  }

  cropPreviewWidth(): number {
    const minSize = Math.max(1, Math.min(this.cropSourceWidth, this.cropSourceHeight));
    return this.cropBoxSize * this.cropSourceWidth / minSize * this.cropZoom;
  }

  cropPreviewHeight(): number {
    const minSize = Math.max(1, Math.min(this.cropSourceWidth, this.cropSourceHeight));
    return this.cropBoxSize * this.cropSourceHeight / minSize * this.cropZoom;
  }

  cropMaxTranslateX(): number {
    return Math.max(0, (this.cropPreviewWidth() - this.cropBoxSize) / 2);
  }

  cropMaxTranslateY(): number {
    return Math.max(0, (this.cropPreviewHeight() - this.cropBoxSize) / 2);
  }

  clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  useDefaultAvatar(): void {
    this.releaseProfileAvatarPreview();
    this.profileAvatarPreview = '';
    this.profileAvatarBase64 = '';
    this.profileAvatarCrop = null;
    this.removeProfileAvatar = true;
  }

  async saveProfile(): Promise<void> {
    if (this.savingProfile) {
      return;
    }
    const displayName = this.profileNameInput.trim();
    if (!displayName || displayName.length > 30) {
      HdsFeedback.showToast('昵称应为 1 至 30 个字符');
      return;
    }
    this.savingProfile = true;
    try {
      if (this.profileAvatarCrop && !await this.ensureAnimatedAvatarAccess()) return;
      await HuaweiAccountService.updateProfile(
        this.context, displayName, this.profileAvatarBase64, this.removeProfileAvatar, this.profileAvatarCrop);
      this.editingProfile = false;
      this.profileAvatarBase64 = '';
      this.releaseProfileAvatarPreview();
      HdsFeedback.showToast('个人资料已保存，并会随账号跨设备同步');
    } catch (e) {
      HdsFeedback.showToast(this.errorMessage(e, '个人资料保存失败'));
    } finally {
      this.savingProfile = false;
    }
  }

  releaseProfileAvatarPreview(): void {
    const preview = this.profileAvatarPixelMap;
    this.profileAvatarPixelMap = null;
    if (preview) {
      preview.release().catch((e: Error) => {
        console.warn('释放头像裁剪预览失败:', e);
      });
    }
  }

  canUseAnimatedAvatar(): boolean {
    const account = AccountSessionStore.account();
    const member = account.membership;
    const state = member?.state;
    return this.accountLoggedIn && account.iapDebtPoints <= 0 && member !== null &&
      member.active && !member.restricted && state !== null && state !== undefined &&
      state.expiresAt === null && (state.sku === 'LIFETIME' || state.sku === 'SUPER_LIFETIME');
  }

  async ensureAnimatedAvatarAccess(): Promise<boolean> {
    try {
      // 旧缓存或旧服务端缺少新字段，并不代表用户没有终身会员身份。
      await HuaweiAccountService.refresh(this.context);
      this.applyAccountMembership();
      if (!this.canUseAnimatedAvatar()) {
        HdsFeedback.showToast('动态头像仅限有效的终身会员和终身超级会员使用');
        return false;
      }
      if (this.membership.benefits?.animatedAvatar !== true) {
        HdsFeedback.showToast('动态头像服务暂未就绪，请稍后重试');
        return false;
      }
      return true;
    } catch (e) {
      HdsFeedback.showToast(this.errorMessage(e, '暂时无法核验动态头像权限，请稍后重试'));
      return false;
    }
  }

  async loadIapProducts(): Promise<void> {
    try {
      await iap.queryEnvironmentStatus(this.context);
      const productIds: string[] = [];
      for (const product of this.products) {
        productIds.push(product.productId);
      }
      const result = await iap.queryProducts(this.context, {
        productType: iap.ProductType.CONSUMABLE,
        productIds: productIds
      });
      const next = AccountCommerceConfig.rechargeProducts();
      for (const product of next) {
        for (const remote of result) {
          if (remote.id === product.productId) {
            product.localPrice = remote.localPrice || '';
            break;
          }
        }
      }
      this.products = next;
    } catch (e) {
      console.warn('加载IAP商品失败:', e);
    }
  }

  async buy(product: RechargeProduct): Promise<void> {
    if (this.purchasingProductId) {
      return;
    }
    if (!this.accountLoggedIn) {
      HdsFeedback.showToast('请先登录');
      return;
    }
    if (!this.huaweiServicesAvailable()) {
      await this.buyExternal(product);
      return;
    }
    this.purchasingProductId = product.productId;
    try {
      const result = await iap.createPurchase(this.context, {
        productId: product.productId,
        productType: iap.ProductType.CONSUMABLE
      });
      await this.deliverAndFinish(result.purchaseData);
    } catch (e) {
      const error = e as BusinessError;
      if (error.code === iap.IAPErrorCode.PRODUCT_OWNED ||
        error.code === iap.IAPErrorCode.SYSTEM_ERROR) {
        await this.recoverUnfinishedPurchases();
      } else {
        HdsFeedback.showToast(this.errorMessage(e, '支付未完成'));
      }
    } finally {
      this.purchasingProductId = '';
    }
  }

  /** 安卓：服务端下单并在浏览器里打开支付宝收银台；付完回到本页时 onPageShow 查单。 */
  async buyExternal(product: RechargeProduct): Promise<void> {
    this.purchasingProductId = product.productId;
    try {
      this.pendingRechargeOrderId = await startExternalRecharge(product.productId, AccountSessionStore.token());
      HdsFeedback.showToast('已打开支付宝收银台，付款后回到轻页即可到账');
    } catch (e) {
      HdsFeedback.showToast(this.errorMessage(e, '暂时无法发起支付宝付款'));
    } finally {
      this.purchasingProductId = '';
    }
  }

  /** 查刚才的支付宝订单：通知可能比用户回来得晚，没结果时隔两秒再查，最多三次。 */
  async checkPendingRecharge(): Promise<void> {
    if (this.checkingRecharge || !this.pendingRechargeOrderId) return;
    this.checkingRecharge = true;
    const orderId = this.pendingRechargeOrderId;
    try {
      let result: ExternalRechargeResult | null = null;
      for (let attempt = 0; attempt < 3; attempt++) {
        if (attempt > 0) await new Promise<void>((resolve: () => void): number => setTimeout(resolve, 2000));
        result = await checkExternalRecharge(orderId, AccountSessionStore.token());
        if (result.status !== 'PENDING') break;
      }
      if (!result || result.status === 'PENDING') {
        HdsFeedback.showToast('还没收到付款结果，付款后回到本页会再查一次');
        return;
      }
      this.pendingRechargeOrderId = '';
      if (result.status === 'PAID') {
        await HuaweiAccountService.refresh(this.context);
        HdsFeedback.showToast(this.creditedMessage(result));
        this.showRechargeSheet = false;
      } else {
        HdsFeedback.showToast('订单已关闭，没有扣款');
      }
    } catch (e) {
      console.warn('查询充值订单失败:', e);
    } finally {
      this.checkingRecharge = false;
    }
  }

  /** 安卓：兑换码。点数码到账充值点；会员码直接开通会员（差额留作充值点）。 */
  async redeemCode(): Promise<void> {
    if (this.redeeming) return;
    if (!this.accountLoggedIn) {
      HdsFeedback.showToast('请先登录');
      return;
    }
    const code = this.redeemCodeInput.trim();
    if (!code) {
      HdsFeedback.showToast('请输入兑换码');
      return;
    }
    this.redeeming = true;
    try {
      const result = await redeemRechargeCode(code, AccountSessionStore.token());
      this.redeemCodeInput = '';
      if (result.kind === 'membership') {
        this.showRechargeSheet = false;
        HdsFeedback.showToast(this.membershipRedeemedMessage(result));
        // 与应用内开通一样：订单列表作废，升级为终身超级会员后立即开始云端同步。
        this.orders = [];
        this.ordersExpanded = false;
        CloudAutoSync.schedule(this.context, 0);
      } else {
        HdsFeedback.showToast(this.creditedMessage(result));
      }
      await HuaweiAccountService.refresh(this.context);
      this.applyAccountMembership();
      this.ensureSelectableSku();
    } catch (e) {
      HdsFeedback.showToast(this.errorMessage(e, '兑换失败'));
    } finally {
      this.redeeming = false;
    }
  }

  creditedMessage(result: ExternalRechargeResult): string {
    const debtMessage = result.debtOffsetPoints > 0 ? `，其中 ${result.debtOffsetPoints} 点用于抵扣退款欠款` : '';
    return `充值成功，已到账 ${result.creditedPoints} 点${debtMessage}`;
  }

  membershipRedeemedMessage(result: ExternalRechargeResult): string {
    const rest = result.creditedPoints > 0 ? `，另有 ${result.creditedPoints} 点（升级抵扣或优惠）存入充值点` : '';
    return `已开通${result.membershipName || '会员'}${rest}`;
  }

  async recoverUnfinishedPurchases(): Promise<void> {
    if (!this.accountLoggedIn) {
      return;
    }
    try {
      const result = await iap.queryPurchases(this.context, {
        productType: iap.ProductType.CONSUMABLE,
        queryType: iap.PurchaseQueryType.UNFINISHED
      });
      for (const purchaseData of result.purchaseDataList || []) {
        await this.deliverAndFinish(purchaseData, false);
      }
    } catch (e) {
      console.warn('恢复未完成订单失败:', e);
    }
  }

  async deliverAndFinish(purchaseData: string, showResult: boolean = true): Promise<IapCreditResponse> {
    const result: IapCreditResponse =
      await HuaweiAccountService.creditIapPurchase(this.context, purchaseData);
    await iap.finishPurchase(this.context, {
      productType: iap.ProductType.CONSUMABLE,
      purchaseToken: result.purchaseToken,
      purchaseOrderId: result.purchaseOrderId
    });
    if (showResult) {
      const debtMessage = result.debtOffsetPoints > 0 ?
        `，其中 ${result.debtOffsetPoints} 点用于抵扣退款欠款` : '';
      HdsFeedback.showToast(`充值成功，已到账 ${result.creditedPoints} 点${debtMessage}`);
    }
    return result;
  }

  errorMessage(error: Object, fallback: string): string {
    // 程序自身的异常（读到 undefined 之类）不是给用户看的提示，记日志后显示兜底文案。
    if (error instanceof TypeError || error instanceof ReferenceError || error instanceof RangeError ||
      error instanceof SyntaxError) {
      console.error(`会员与账号页异常: ${(error as Error).message}`);
      return fallback;
    }
    const apiError = error as AccountApiError;
    if (apiError?.message) {
      return apiError.message;
    }
    return fallback;
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }

  // ---- 会员 ----

  isSuperMember(): boolean {
    return this.membershipSku === 'SUPER_LIFETIME';
  }

  selectedProduct(): MembershipProduct | undefined {
    return this.memberProducts.find((item: MembershipProduct) => item.sku === this.selectedSku);
  }

  /** 客户端预判明显不能购买的档位；最终以服务端报价为准。 */
  purchaseBlockReason(product: MembershipProduct): string {
    const state = this.membership.active ? this.membership.state : null;
    if (!state || state.expiresAt !== null) return '';
    if (state.sku === 'SUPER_LIFETIME') return '已是最高档位';
    return product.sku === 'SUPER_LIFETIME' ? '' : '已拥有终身权益';
  }

  /** 当前档位还能买的方案：终身会员只剩超级会员升级，终身超级会员没有。 */
  purchasableProducts(): MembershipProduct[] {
    return this.memberProducts.filter((item: MembershipProduct) => this.purchaseBlockReason(item) === '');
  }

  showPurchaseBar(): boolean {
    return !this.editingProfile && this.purchasableProducts().length > 0;
  }

  purchaseLabel(): string {
    if (this.memberBusy) return '正在处理…';
    if (!this.accountLoggedIn) return '登录后开通会员';
    const product = this.selectedProduct();
    if (!product) return '请选择会员方案';
    if (!product.salesEnabled) {
      return this.opensLater(product) ? `${this.formatDateTime(product.salesStartsAt!)} 开放订购` : '暂未开放购买';
    }
    const blocked = this.purchaseBlockReason(product);
    if (blocked) return blocked;
    if (!this.agreed) return '请先阅读并勾选购买说明';
    const current = this.membership.active ? this.membership.state : null;
    if (current && product.months === null) return `升级为${product.name}`;
    if (current) return `续费${product.name}`;
    return `使用 ${this.priceOf(product)} 充值点开通`;
  }

  /** 鸿蒙上会员可以直接用华为支付；方案卡改为人民币价为主、点数为辅。 */
  showsYuanPrice(): boolean {
    return this.huaweiServicesAvailable();
  }

  /** 已登录且服务端支持华为直购时，购买栏显示华为支付与充值点两个按钮。 */
  dualPayment(): boolean {
    return this.accountLoggedIn && this.huaweiServicesAvailable() && this.huaweiPayReady;
  }

  purchaseBarHeight(): number {
    if (!this.dualPayment()) return 116;
    return this.huaweiRenewNotice() ? 188 : 168;
  }

  /**
   * 华为支付时月度、年度是自动续期订阅，按 AGC 商品名叫“连续包月/连续包年”（华为审核要求商品名写明自动续费）；
   * 只能用充值点开通时不续费，仍叫“月度会员/年度会员”。会员档位本身的名称不变。
   */
  huaweiPlanName(product: MembershipProduct): string {
    if (!this.showsYuanPrice()) return product.name;
    if (product.sku === 'MONTHLY') return '连续包月';
    if (product.sku === 'ANNUAL') return '连续包年';
    return product.name;
  }

  /** 华为支付按钮下的续费提示，如“每月自动续费 ¥6，可随时取消”；终身或已在续费时为空。 */
  huaweiRenewNotice(): string {
    const product = this.selectedProduct();
    if (!product || product.months === null || !product.salesEnabled || this.huaweiRenewingSelected(product)) return '';
    return `每${product.sku === 'MONTHLY' ? '月' : '年'}自动续费 ${this.yuanPrice(product)}，可随时取消`;
  }

  /** 华为支付时实际付的价格，如“¥48”；有可用的促销优惠时是促销价。 */
  yuanPrice(product: MembershipProduct): string {
    return this.huaweiOffer(product)?.displayPrice() || this.yuanListPrice(product);
  }

  /** 华为商店原价；查不到时按原价点数 ÷ 10（1 元 = 10 点）。 */
  yuanListPrice(product: MembershipProduct): string {
    return this.huaweiPrices[MembershipIcons.SKUS.indexOf(product.sku)]?.displayPrice() || `¥${product.points / 10}`;
  }

  /** 华为支付这一档时用的促销优惠；没有合适的返回 null，按原价付款。 */
  huaweiOffer(product: MembershipProduct): HuaweiMemberOffer | null {
    return this.huaweiPrices[MembershipIcons.SKUS.indexOf(product.sku)]?.bestOffer(this.priceOf(product)) || null;
  }

  yuanSuffix(product: MembershipProduct): string {
    if (product.sku === 'MONTHLY') return '/月';
    if (product.sku === 'ANNUAL') return '/年';
    return '';
  }

  /** 选中的定期会员正由华为自动续费：华为不允许重复订阅同一商品，只能用充值点再叠加。 */
  huaweiRenewingSelected(product: MembershipProduct): boolean {
    const subscription = this.huaweiSubscription;
    return product.months !== null && subscription !== null && subscription.autoRenew &&
      subscription.sku === product.sku;
  }

  huaweiPayEnabled(): boolean {
    if (this.memberBusy || !this.dualPayment()) return false;
    const product = this.selectedProduct();
    return !!product && product.salesEnabled && this.agreed && this.purchaseBlockReason(product) === '' &&
      !this.huaweiRenewingSelected(product);
  }

  huaweiPayLabel(): string {
    const product = this.selectedProduct();
    if (this.memberBusy || !product || !product.salesEnabled || this.purchaseBlockReason(product) !== '') {
      return this.purchaseLabel();
    }
    if (this.huaweiRenewingSelected(product)) return '华为自动续费中';
    if (!this.agreed) return '请先阅读并勾选购买说明';
    const current = this.membership.active ? this.membership.state : null;
    const action = current ? (product.months === null ? '升级' : '续费') : '开通';
    return `华为支付 ${this.yuanPrice(product)} ${action}${product.months === null ? '' : this.huaweiPlanName(product)}`;
  }

  pointsPayLabel(): string {
    const product = this.selectedProduct();
    if (!product) return '用充值点兑换';
    const current = this.membership.active ? this.membership.state : null;
    if (current && product.months === null) return `用充值点补差价升级`;
    if (product.months !== null) {
      const span = product.months % 12 === 0 ? `${product.months / 12} 年` : `${product.months} 个月`;
      return `用 ${this.planPriceOf(product)} 充值点${current ? '续费' : '开通'} ${span}`;
    }
    return `用 ${this.planPriceOf(product)} 充值点${current ? '续费' : '兑换'}`;
  }

  /** 充值点按钮的小字：定期会员强调只开一期、不续费，终身显示现有充值点。 */
  pointsPaySuffix(): string {
    const product = this.selectedProduct();
    return product && product.months !== null ? '（不续费）' : `（现有 ${this.paidPoints} 点）`;
  }

  /** 当前实际扣点；旧服务端没有 pricePoints 时用原价。 */
  priceOf(product: MembershipProduct): number {
    return product.pricePoints > 0 ? product.pricePoints : product.points;
  }

  discounted(product: MembershipProduct): boolean {
    return this.priceOf(product) < product.points;
  }

  /** 方案卡预告开售时可享的活动价；实际购买仍使用服务端报价。 */
  planPriceOf(product: MembershipProduct): number {
    const promotion = product.promotion;
    const opening = product.salesStartsAt;
    if (this.opensLater(product) && promotion && opening !== null &&
      promotion.startsAt <= opening && promotion.endsAt > opening &&
      promotion.pricePoints > 0 && promotion.pricePoints < product.points) {
      return promotion.pricePoints;
    }
    return this.priceOf(product);
  }

  planDiscounted(product: MembershipProduct): boolean {
    return this.planPriceOf(product) < product.points;
  }

  opensLater(product: MembershipProduct): boolean {
    return !product.salesEnabled && product.salesStartsAt !== null && product.salesStartsAt > Date.now();
  }

  /** 活动结束时间是次日零点，展示为最后一天。 */
  promotionLastDay(promotion: MembershipPromotion): string {
    const last = new Date(promotion.endsAt - 1);
    return `${last.getMonth() + 1}月${last.getDate()}日`;
  }

  formatDateTime(value: number): string {
    const date = new Date(value);
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return `${date.getMonth() + 1}月${date.getDate()}日 ${pad(date.getHours())}:${pad(date.getMinutes())}`;
  }

  /** 首发活动横幅：任一档位有进行中或即将开始的活动时显示。 */
  launchBanner(): string {
    // 旧服务端不返回 promotion 字段，解析后是 undefined 而不是 null。
    const promoted = this.purchasableProducts().filter((item: MembershipProduct) => !!item.promotion);
    if (promoted.length === 0) return '';
    const promotion = promoted[0].promotion!;
    const names = promoted.map((item: MembershipProduct) => item.name).join('与');
    const start = new Date(promotion.startsAt);
    const period = `${start.getMonth() + 1}月${start.getDate()}日至${this.promotionLastDay(promotion)}`;
    return `${promotion.label}：${period}，${names}${promotion.pricePoints * 2 === promoted[0].points ? '半价' : '限时优惠'}`;
  }

  purchaseEnabled(): boolean {
    if (this.memberBusy) return false;
    if (!this.accountLoggedIn) return true;
    const product = this.selectedProduct();
    return !!product && product.salesEnabled && this.agreed && this.purchaseBlockReason(product) === '';
  }

  purchaseTerms(): string {
    const payment = this.huaweiServicesAvailable() ?
      '1. 会员可用华为支付或充值点开通，赠送点不可抵扣。华为支付的连续包月、连续包年为自动续期订阅，每期到期前自动扣费，' +
        '可随时在华为订阅管理中取消，取消后当期仍有效；终身会员为一次性购买。华为支付按页面显示的价格付款，升级抵扣或' +
        '优惠券让应付少于这个价格时，差额存入充值点。充值点开通不自动续费，确认前会显示服务端报价和实际扣点。\n' :
      '1. 会员使用充值点开通，赠送点不可抵扣，不自动续费；确认前会显示服务端报价和实际扣点。\n';
    return payment +
      '2. 月度、年度会员可叠加续费，有效期顺延；终身会员不重复购买，可补差价升级为终身超级会员。定期会员升级终身时，按尚未使用的时长折算抵扣，抵扣不退回、不提现。\n' +
      '3. 会员主题包含现有及以后加入会员主题库的主题，单独售卖的主题除外；已单独购买的主题保留原有效期。\n' +
      '4. 系统音色、离线音色朗读不限字数；以下为云端音色的在线朗读字数赠送。月度会员不含每月赠送。年度会员每月标准 5000 字或精品 2500 字，终身会员 8000/4000 字，终身超级会员 12000/6000 字。按北京时间自然月（每月1日至月末）领取，每个账号每月标准或精品二选一，升级或重新开通不重复领取，未领不补发。领取时须有有效的年度或终身权益；年度会员用月度续费延长的时段不含赠送。已领字数可累计，在连续会员期内有效，到期后重新开通不恢复旧周期额度。\n' +
      '5. 终身超级会员的云空间为书籍、字体、自定义主题与同步配置共用 1GB。下载额度按北京时间自然月计算，每月 1GB，每月1日零点重置，未用额度不结转。\n' +
      '6. 发生内购退款形成欠款时，会员权益暂停，补齐后恢复。\n' +
      '7. 自定义主题方案上限：普通用户 5 套、月度会员 10 套、年度会员 20 套、终身会员 50 套、终身超级会员 100 套。会员到期、退出登录或权益降级后，已有方案保留并可继续编辑使用，达到当前上限时不能新增。\n' +
      '8. 主题分享（Beta）：有效会员可以导出、导入自定义主题包。主题包不包含也不转让任何主题的使用权，导入方尚未获得的主题部件显示为默认样式；会员到期后已导入的方案保留，但不能再导出或导入。';
  }

  async showPurchaseTerms(): Promise<void> {
    try {
      await ThemedDialog.showDialog(this.getUIContext(), { title: '会员权益与购买说明', message: this.purchaseTerms(),
        buttons: [{ text: '我知道了', color: this.accentColor() }] });
    } catch (e) {
      // Dismissing the explanation never changes purchase consent.
    }
  }

  async buyMembership(): Promise<void> {
    if (!this.accountLoggedIn) {
      // 安卓上没有华为账号，未登录时去用户名登录页（可切到注册）。
      if (this.huaweiServicesAvailable()) {
        this.login();
      } else {
        this.openPasswordLogin();
      }
      return;
    }
    const product = this.selectedProduct();
    if (this.memberBusy || !this.agreed || !product || !product.salesEnabled ||
      this.purchaseBlockReason(product) !== '') {
      return;
    }
    this.memberBusy = true;
    try {
      const purchaseUserId = AccountSessionStore.account().userId;
      const quote = await AccountCommerceApi.quoteMembership(product.sku, AccountSessionStore.token());
      if (quote.payablePoints > this.paidPoints && this.huaweiServicesAvailable()) {
        this.openTopUp(product, quote.payablePoints);
        return;
      }
      if (quote.payablePoints > this.paidPoints) {
        // 安卓走支付宝，付完要回到应用才知道结果，仍引导到充值面板；面板里还有兑换码：会员码可直接开通。
        const codeHint = EXTERNAL_RECHARGE_AVAILABLE ? `\n有${product.name}兑换码的话，在面板里输入即可直接开通，不用充值。` : '';
        const recharge = await ThemedDialog.showDialog(this.getUIContext(), {
          title: '充值点不足',
          message: `本次需扣除 ${quote.payablePoints} 充值点，当前 ${this.paidPoints} 点，还差 ` +
            `${quote.payablePoints - this.paidPoints} 点。赠送点不可抵扣。${codeHint}`,
          buttons: [{ text: '取消', color: this.subTextColor() },
            { text: EXTERNAL_RECHARGE_AVAILABLE ? '充值或兑换' : '去充值', color: this.accentColor() }]
        });
        if (recharge.index === 1) this.openRecharge();
        return;
      }
      const credit = quote.creditPoints > 0 ? `\n升级抵扣 ${quote.creditPoints} 点` : '';
      const decision = await ThemedDialog.showDialog(this.getUIContext(), {
        title: this.membership.active ? `确认${product.months === null ? '升级' : '续费'}` : `开通${product.name}`,
        message: `${product.name}  ${quote.listPoints} 点${credit}\n本次扣除 ${quote.payablePoints} 充值点\n` +
          `当前充值点 ${this.paidPoints}\n赠送点不可抵扣，不自动续费。`,
        buttons: [{ text: '取消', color: this.subTextColor() },
          { text: '确认扣点', color: MembershipIcons.accent(product.sku, this.appDarkMode) }]
      });
      if (decision.index !== 1) return;
      await MembershipCommerceService.purchase(this.context, quote.quoteId, purchaseUserId);
      this.afterPointsPurchase();
      HdsFeedback.showToast(`已开通${product.name}`);
    } catch (e) {
      HdsFeedback.showToast(this.errorMessage(e, '购买未完成，请刷新后重试'));
    } finally {
      this.memberBusy = false;
      this.ensureSelectableSku();
    }
  }

  /** 用充值点开通成功后：订单列表作废；升级为终身超级会员后立即开始云端书籍与字体同步。 */
  afterPointsPurchase(): void {
    this.applyAccountMembership();
    CloudAutoSync.schedule(this.context, 0);
    this.agreed = false;
    this.orders = [];
    this.ordersExpanded = false;
  }

  memberAction(product: MembershipProduct): string {
    return this.membership.active ? (product.months === null ? '升级' : '续费') : '开通';
  }

  topUpBusy(): boolean {
    return this.topUpStage === 'PAYING' || this.topUpStage === 'UPGRADING';
  }

  topUpProduct(): MembershipProduct | undefined {
    return this.memberProducts.find((item: MembershipProduct) => item.sku === this.topUpSku);
  }

  /** 打开充值差额面板；need 是服务端报价要扣的充值点。 */
  openTopUp(product: MembershipProduct, need: number): void {
    const tiers = this.products.map((item: RechargeProduct): number => item.points);
    this.topUpPlans = MembershipTopUp.plans(need - this.paidPoints, tiers);
    if (this.topUpPlans.length === 0) return;
    this.topUpIndex = 0;
    this.topUpSku = product.sku;
    this.topUpAction = this.memberAction(product);
    this.topUpNeed = need;
    this.topUpStage = 'CHOOSE';
    this.topUpPaidPayments = 0;
    this.topUpCreditedPoints = 0;
    this.topUpNotice = '';
    this.topUpShort = 0;
    this.topUpQuote = null;
    this.showTopUpSheet = true;
  }

  topUpYuan(points: number): string {
    const yuan = points / 10;
    return `¥${Number.isInteger(yuan) ? yuan : yuan.toFixed(1)}`;
  }

  /** 按选中的方案逐笔华为支付充值，全部到账后按最新报价扣点。 */
  async runTopUp(): Promise<void> {
    const plan = this.topUpPlans[this.topUpIndex];
    if (!plan || this.topUpBusy() || this.memberBusy) return;
    const userId = AccountSessionStore.account().userId;
    this.memberBusy = true;
    this.topUpStage = 'PAYING';
    this.topUpPaidPayments = 0;
    this.topUpCreditedPoints = 0;
    try {
      for (const points of plan.tiers) {
        const recharge = this.products.find((item: RechargeProduct) => item.points === points);
        if (!recharge) throw new Error('充值档位暂时不可用，请刷新后重试');
        if (AccountSessionStore.account().userId !== userId) throw new Error('登录账号已变化，请重新选择');
        const result = await iap.createPurchase(this.context, {
          productId: recharge.productId,
          productType: iap.ProductType.CONSUMABLE
        });
        await this.deliverAndFinish(result.purchaseData, false);
        this.topUpPaidPayments += 1;
        this.topUpCreditedPoints += points;
      }
    } catch (e) {
      const error = e as BusinessError;
      if (error?.code === iap.IAPErrorCode.PRODUCT_OWNED || error?.code === iap.IAPErrorCode.SYSTEM_ERROR) {
        await this.recoverUnfinishedPurchases();
      }
      if (this.topUpPaidPayments === 0) {
        this.memberBusy = false;
        this.topUpStage = 'CHOOSE';
        if (error?.code !== iap.IAPErrorCode.USER_CANCELED) {
          HdsFeedback.showToast(this.errorMessage(e, '支付未完成'));
        }
        return;
      }
      // 多笔方案中途停下：已到账的点数留在充值点，按最新报价看还差多少，不自动扣点。
    }
    await this.settleTopUp(this.topUpPaidPayments === plan.tiers.length);
  }

  /**
   * 充值到账后重新报价。点数够且报价没变（auto）时直接扣点开通；报价变了先让用户确认；
   * 点数还不够时停在 STALLED，可以接着补差额。
   */
  async settleTopUp(auto: boolean): Promise<void> {
    const product = this.topUpProduct();
    this.memberBusy = true;
    this.topUpStage = 'UPGRADING';
    this.topUpQuote = null;
    this.topUpShort = 0;
    try {
      if (!product) throw new Error('会员方案已变化，请刷新后重试');
      const userId = AccountSessionStore.account().userId;
      const quote = await AccountCommerceApi.quoteMembership(product.sku, AccountSessionStore.token());
      if (quote.payablePoints > this.paidPoints) {
        this.topUpStage = 'STALLED';
        this.topUpShort = quote.payablePoints - this.paidPoints;
        this.topUpNeed = quote.payablePoints;
        this.topUpNotice = `${this.topUpAction}现在需要 ${quote.payablePoints} 充值点，还差 ${this.topUpShort} 点`;
        return;
      }
      if (!auto || quote.payablePoints !== this.topUpNeed) {
        this.topUpStage = 'STALLED';
        this.topUpQuote = quote;
        this.topUpNotice = quote.payablePoints !== this.topUpNeed ?
          `${this.topUpAction}报价已更新，现在需要 ${quote.payablePoints} 充值点` :
          `充值点已够，确认后扣 ${quote.payablePoints} 点${this.topUpAction}`;
        return;
      }
      await this.purchaseTopUpQuote(quote, userId);
    } catch (e) {
      this.topUpStage = 'STALLED';
      this.topUpNotice = this.errorMessage(e, `${this.topUpAction}没有完成，请重试`);
    } finally {
      this.memberBusy = false;
    }
  }

  async purchaseTopUpQuote(quote: MembershipQuote, userId: string): Promise<void> {
    const product = this.topUpProduct();
    this.memberBusy = true;
    this.topUpStage = 'UPGRADING';
    try {
      await MembershipCommerceService.purchase(this.context, quote.quoteId, userId);
      this.afterPointsPurchase();
      this.showTopUpSheet = false;
      this.topUpStage = 'CHOOSE';
      HdsFeedback.showToast(`已开通${product?.name ?? '会员'}，充值点还有 ${this.paidPoints} 点`);
    } catch (e) {
      this.topUpStage = 'STALLED';
      this.topUpQuote = null;
      this.topUpNotice = this.errorMessage(e, `${this.topUpAction}没有完成，请重试`);
    } finally {
      this.memberBusy = false;
      this.ensureSelectableSku();
    }
  }

  /** STALLED 时的主按钮：确认新报价、接着补差额，或重试。 */
  topUpRetry(): void {
    const quote = this.topUpQuote;
    if (quote) {
      this.purchaseTopUpQuote(quote, AccountSessionStore.account().userId);
      return;
    }
    const product = this.topUpProduct();
    if (this.topUpShort > 0 && product) {
      this.openTopUp(product, this.topUpNeed);
      return;
    }
    this.settleTopUp(false);
  }

  topUpRetryLabel(): string {
    if (this.topUpQuote) return `用 ${this.topUpQuote.payablePoints} 充值点${this.topUpAction}`;
    if (this.topUpShort > 0) return '接着补齐差额';
    return '重试';
  }

  /**
   * 付款前重新核对终身档位的价格：活动可能在页面开着时开始或结束。页面显示的价格变了返回 false，让用户看过新价格再付。
   */
  async huaweiPriceUnchanged(product: MembershipProduct, quote: MembershipQuote): Promise<boolean> {
    if (product.months !== null) return true;
    const shown = this.yuanPrice(product);
    await HuaweiMembershipService.loadPrices(this.context, product.sku);
    this.applyHuaweiPrices();
    if (quote.listPoints !== this.priceOf(product)) {
      this.memberProducts = (await AccountCommerceApi.fetchMembershipCatalog(AccountSessionStore.token())).products || [];
    }
    const latest = this.memberProducts.find((item: MembershipProduct) => item.sku === product.sku);
    return !!latest && this.yuanPrice(latest) === shown;
  }

  /** 华为支付开通。应付比华为价少（升级抵扣、自动用券、没有促销优惠可用的活动价）时先说明差额会存入充值点，并给出改用充值点的选项。 */
  async buyWithHuawei(): Promise<void> {
    if (!this.accountLoggedIn) {
      this.login();
      return;
    }
    const product = this.selectedProduct();
    if (!product || !this.huaweiPayEnabled()) return;
    this.memberBusy = true;
    let switchToPoints = false;
    try {
      const purchaseUserId = AccountSessionStore.account().userId;
      const quote = await AccountCommerceApi.quoteMembership(product.sku, AccountSessionStore.token());
      if (!await this.huaweiPriceUnchanged(product, quote)) {
        HdsFeedback.showToast('价格已更新，请确认后再付款');
        return;
      }
      const offer = this.huaweiOffer(product);
      const decision = await this.confirmHuaweiPurchase(product, quote, offer);
      switchToPoints = decision === 'POINTS';
      if (decision === 'HUAWEI') {
        if (AccountSessionStore.account().userId !== purchaseUserId) throw new Error('登录账号已变化，请重新选择');
        const results = await HuaweiMembershipService.purchase(this.context, product.sku, offer);
        this.applyAccountMembership();
        HdsFeedback.showToast(this.huaweiResultMessage(results));
        if (results.some((item: HuaweiMemberDelivery) => item.status === 'OPENED')) {
          // 升级为终身超级会员后立即开始云端同步。
          CloudAutoSync.schedule(this.context, 0);
          this.agreed = false;
          this.orders = [];
          this.ordersExpanded = false;
        }
      }
    } catch (e) {
      const error = e as BusinessError;
      if (error?.code !== iap.IAPErrorCode.USER_CANCELED) {
        HdsFeedback.showToast(this.errorMessage(e, '支付未完成'));
      }
    } finally {
      this.memberBusy = false;
      this.ensureSelectableSku();
    }
    if (switchToPoints) await this.buyMembership();
  }

  /** 返回 HUAWEI 继续华为支付、POINTS 改用充值点、空串取消。没有差额也不涉及订阅时不弹窗。 */
  async confirmHuaweiPurchase(product: MembershipProduct, quote: MembershipQuote,
    offer: HuaweiMemberOffer | null): Promise<string> {
    const yuan = this.yuanPrice(product);
    // 华为这笔付款折成的充值点。
    const paidPoints = offer ? offer.points : product.points;
    const leftover = Math.max(0, paidPoints - quote.payablePoints);
    const subscription = this.huaweiSubscription;
    const cancelHint = product.months === null && subscription !== null && subscription.autoRenew ?
      '开通后请到华为订阅管理取消定期会员的自动续费，之后再扣的费用只会存为充值点。' : '';
    if (leftover <= 0 && !cancelHint) return 'HUAWEI';
    const label = offer ? product.promotion?.label || '活动价' : '';
    const lines: string[] = [`${this.huaweiPlanName(product)}  ${yuan}${label ? `（${label}）` : ''}`];
    if (quote.creditPoints > 0) {
      lines.push(`${this.membershipSku === 'LIFETIME' ? '已有会员抵扣' : '当前会员剩余时长折算'} ${quote.creditPoints} 点`);
    }
    if (quote.listPoints < paidPoints) lines.push(`活动价少付 ${paidPoints - quote.listPoints} 点`);
    if ((quote.couponPoints ?? 0) > 0) lines.push(`优惠券抵扣 ${quote.couponPoints} 点`);
    let message = lines.join('\n') + `\n华为支付 ${yuan}`;
    if (leftover > 0) {
      message += `\n\n多付的 ${leftover} 点会存入你的充值点。直接用充值点${product.months === null && this.membership.active ?
        '补差价' : '开通'}只需 ${quote.payablePoints} 点，更划算。`;
    }
    if (cancelHint) message += `\n\n${cancelHint}`;
    const buttons: promptAction.Button[] = [{ text: '取消', color: this.subTextColor() }];
    if (leftover > 0) {
      const short = quote.payablePoints - this.paidPoints;
      buttons.push({ text: short > 0 ? `充值差额后${this.memberAction(product)}（还差 ${short} 点）` :
        `改用 ${quote.payablePoints} 充值点`,
        color: MembershipIcons.accent(product.sku, this.appDarkMode) });
    }
    buttons.push({ text: `华为支付 ${yuan}`, color: MembershipIcons.accent(product.sku, this.appDarkMode) });
    const action = this.membership.active ? (product.months === null ? '升级' : '续费') : '开通';
    const result = await ThemedDialog.showDialog(this.getUIContext(), {
      title: `华为支付${action}${this.huaweiPlanName(product)}`, message: message, buttons: buttons
    });
    if (result.index === buttons.length - 1) return 'HUAWEI';
    if (leftover > 0 && result.index === 1) return 'POINTS';
    return '';
  }

  huaweiResultMessage(results: HuaweiMemberDelivery[]): string {
    const opened = results.filter((item: HuaweiMemberDelivery) => item.status === 'OPENED');
    if (opened.length > 0) {
      const last = opened[opened.length - 1];
      const rest = opened.reduce((sum: number, item: HuaweiMemberDelivery) => sum + item.leftoverPoints, 0);
      return `已开通${MembershipIcons.label(last.sku) || '会员'}${rest > 0 ? `，${rest} 点已存入充值点` : ''}`;
    }
    const credited = results.filter((item: HuaweiMemberDelivery) => item.status === 'CREDITED');
    if (credited.length > 0) {
      const points = credited.reduce((sum: number, item: HuaweiMemberDelivery) => sum + item.creditedPoints, 0);
      return `付款已作为 ${points} 充值点到账：${this.huaweiCreditReason(credited[0].membershipError)}`;
    }
    if (results.some((item: HuaweiMemberDelivery) => item.status === 'DUPLICATE')) return '这笔订单之前已经处理过';
    if (results.some((item: HuaweiMemberDelivery) => item.status === 'OTHER_ACCOUNT')) {
      return '这笔华为订单属于另一个轻页账号，请登录下单时的账号';
    }
    return '支付结果还在确认，稍后打开会员页会自动补发';
  }

  huaweiCreditReason(code: string | null): string {
    if (code === 'MEMBERSHIP_ALREADY_OWNED') return '已拥有终身权益，无需再开通';
    if (code === 'ACCOUNT_PAYMENT_RESTRICTED') return '账号存在退款欠款，补齐后可用充值点开通';
    if (code === 'INSUFFICIENT_PAID_POINTS') return '部分点数用于抵扣退款欠款，暂未开通';
    if (code === 'MEMBERSHIP_NOT_ON_SALE' || code === 'CLOUD_NOT_CONFIGURED') return '该会员暂未开放，可稍后用充值点开通';
    return '暂时无法开通，可稍后用充值点开通';
  }

  async manageHuaweiSubscription(): Promise<void> {
    try {
      await HuaweiMembershipService.manageSubscriptions(this.context);
    } catch (e) {
      HdsFeedback.showToast(this.errorMessage(e, '暂时无法打开华为订阅管理'));
      return;
    }
    // 从订阅管理页回来时自动续费状态可能变了；华为侧的变化要等服务端查过才会更新。
    try {
      await HuaweiMembershipService.recover(this.context);
      this.applyAccountMembership();
    } catch (e) {
      console.warn('刷新华为订阅状态失败:', e);
    }
  }

  huaweiRenewTitle(): string {
    const subscription = this.huaweiSubscription;
    if (!subscription) return '';
    if (subscription.status === '3') return '华为续费扣款中';
    return subscription.autoRenew ? '华为自动续费中' : '已取消自动续费';
  }

  huaweiRenewDetail(): string {
    const subscription = this.huaweiSubscription;
    if (!subscription) return '';
    const when = subscription.expiresAt ? this.formatDate(subscription.expiresAt) : '';
    if (subscription.status === '3') return '华为正在重试扣款，成功后会员自动顺延';
    if (!subscription.autoRenew) return when ? `华为订阅 ${when} 到期后不再扣费` : '到期后不再扣费';
    const price = subscription.renewalPriceFen ? ` ¥${this.formatYuan(subscription.renewalPriceFen)}` : '';
    return when ? `下次 ${when} 扣费${price}` : `按期自动扣费${price}`;
  }

  formatYuan(fen: number): string {
    return fen % 100 === 0 ? `${fen / 100}` : (fen / 100).toFixed(2);
  }

  async toggleOrders(): Promise<void> {
    this.ordersExpanded = !this.ordersExpanded;
    if (!this.ordersExpanded) return;
    try {
      this.orders = (await AccountCommerceApi.membershipOrders(AccountSessionStore.token())).orders || [];
    } catch (e) {
      this.ordersExpanded = false;
      HdsFeedback.showToast(this.errorMessage(e, '订单暂时无法加载'));
    }
  }

  memberValidityText(): string {
    if (!this.accountLoggedIn) return '登录后查看会员、点数与主题权益';
    if (this.membership.restricted) return '权益暂停中';
    const state = this.membership.state;
    if (!this.membershipSku || !state) return '开通会员畅享主题库与离线音色，年度及终身会员每月另送在线朗读字数';
    if (state.expiresAt === null) return '永久有效';
    return this.huaweiSubscription?.autoRenew ? `有效期至 ${this.formatDate(state.expiresAt)}` :
      `有效期至 ${this.formatDate(state.expiresAt)} · 不自动续费`;
  }

  formatDate(value: number): string {
    const date = new Date(value);
    return `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日`;
  }

  /** 会员卡上“领取会员权益”入口的提示：本期礼包、每套专属主题还有没有没领的。 */
  benefitsEntryHint(): string {
    const revision = this.entitlementsRevision;
    const gift = MembershipGiftRules.pending(this.membership, this.membershipSku);
    const themes = revision >= 0 && this.isSuperMember() ?
      SuperExclusiveThemes.IDS.filter((id: string) => !AccountSessionStore.hasOwnedEntitlement(id)).length : 0;
    const total = (gift ? 1 : 0) + themes;
    if (total > 1) return `${total} 项权益待领取`;
    if (gift) return '在线朗读字数待领取';
    if (themes) return '专属主题待领取';
    return '';
  }

  @Builder
  benefitsEntry() {
    Row({ space: AppSpacing.SM }) {
      SymbolGlyph($r('sys.symbol.gift'))
        .fontSize(18)
        .fontColor([MembershipIcons.cardTextColor(this.appDarkMode)])
      Text('领取会员权益')
        .fontSize(AppFontSize.BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        .layoutWeight(1)
      if (this.benefitsEntryHint()) {
        Text(this.benefitsEntryHint())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        Circle()
          .width(7)
          .height(7)
          .fill(ThemeRuntime.dangerColor(this.appDarkMode))
      } else {
        Text('查看全部权益')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([MembershipIcons.cardSubTextColor(this.appDarkMode)])
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.MD, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.appDarkMode ? '#1FFFFFFF' : '#59FFFFFF')
    .onClick(() => {
      router.pushUrl({ url: 'pages/MemberBenefits' });
    })
  }

  @Builder
  memberCard() {
    Column({ space: AppSpacing.LG }) {
      Row({ space: AppSpacing.LG }) {
        if (this.accountLoggedIn && this.avatarUrl) {
          Image(this.avatarUrl)
            .width(60)
            .height(60)
            .borderRadius(30)
            .objectFit(ImageFit.Cover)
            .border({ width: 2, color: '#CCFFFFFF' })
        } else {
          Image($r('app.media.ic_default_reader_avatar'))
            .width(60)
            .height(60)
            .borderRadius(30)
            .objectFit(ImageFit.Cover)
            .border({ width: 2, color: '#CCFFFFFF' })
        }
        Column({ space: AppSpacing.XS }) {
          Row({ space: AppSpacing.SM }) {
            Text(this.accountLoggedIn ? this.displayName : '未登录')
              .fontSize(AppFontSize.TITLE)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.membershipSku ? MembershipIcons.nameColor(this.membershipSku, this.appDarkMode) :
                MembershipIcons.cardTextColor(this.appDarkMode))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            if (this.membershipSku) {
              Image(MembershipIcons.forSku(this.membershipSku))
                .width(28)
                .height(28)
                .objectFit(ImageFit.Contain)
                .flexShrink(0)
            }
          }
          // 不限宽时 Row 按昵称全长排开，会越过右侧“编辑资料”；限宽后昵称先省略，徽章始终完整。
          .width('100%')
          .alignItems(VerticalAlign.Center)
          Row({ space: AppSpacing.XS }) {
            // 新用户赠点只发给华为账号，安卓上只能用户名注册，不提赠点。
            Text(this.membershipSku ? MembershipIcons.label(this.membershipSku) :
              (this.accountLoggedIn ? '普通用户' :
                (this.huaweiServicesAvailable() ? '登录后新用户免费获得 300 点' : '注册或登录后，点数和会员随账号同步')))
              .fontSize(AppFontSize.CAPTION)
              .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
            // 编号由服务端下发；旧服务器没有这个字段、或外观设置里关掉了 ID 显示时不显示。点一下复制。
            if (this.accountLoggedIn && this.userNoVisible && this.userNo >= 0) {
              Text('·')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
              Text(AccountIdentity.userNoLabel(this.userNo))
                .fontSize(AppFontSize.CAPTION)
                .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
                .fontFeature('"tnum" on')
                .letterSpacing(0.5)
                .accessibilityText(`用户编号 ${AccountIdentity.userNoDigits(this.userNo)}，点按复制`)
                .onClick(() => {
                  copyUserNo(this.userNo);
                })
            }
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.accountLoggedIn) {
          Text('编辑资料')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
            .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.SM, bottom: AppSpacing.SM })
            .borderRadius(14)
            .backgroundColor(this.appDarkMode ? '#26FFFFFF' : '#66FFFFFF')
            .flexShrink(0)
            .onClick(() => {
              this.beginEditProfile();
            })
        } else if (this.huaweiServicesAvailable()) {
          Button(this.loading ? '登录中' : '华为账号登录')
            .height(36)
            .fontSize(AppFontSize.BODY)
            .enabled(!this.loading)
            .backgroundColor(this.accentColor())
            .fontColor(ThemeRuntime.onAccentColor(this.accentColor()))
            .onClick(() => {
              this.login();
            })
        } else {
          // 安卓上没有华为账号：注册、登录都走用户名，两个入口并排放在卡片上。
          Row({ space: AppSpacing.SM }) {
            Button('注册')
              .height(36)
              .fontSize(AppFontSize.BODY)
              .backgroundColor(Color.Transparent)
              .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
              .border({ width: 1, color: MembershipIcons.cardSubTextColor(this.appDarkMode) })
              .onClick(() => {
                this.openPasswordLogin(true);
              })
            Button('登录')
              .height(36)
              .fontSize(AppFontSize.BODY)
              .backgroundColor(this.accentColor())
              .fontColor(ThemeRuntime.onAccentColor(this.accentColor()))
              .onClick(() => {
                this.openPasswordLogin();
              })
          }
          .flexShrink(0)
        }
      }
      .width('100%')

      Column({ space: AppSpacing.XS }) {
        Text(this.membershipSku ? MembershipIcons.label(this.membershipSku) : '轻页会员')
          .fontSize(AppFontSize.HEADLINE)
          .fontWeight(FontWeight.Bold)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        Text(this.memberValidityText())
          .fontSize(AppFontSize.BODY)
          .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
        Text(this.memberCardBenefits())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (this.accountLoggedIn) {
        Row() {
          this.pointCell(true)
          Divider()
            .vertical(true)
            .height(32)
            .color(this.appDarkMode ? '#33FFFFFF' : '#33000000')
          this.pointCell(false)
          Blank()
          Text('充值')
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
            .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XS, bottom: AppSpacing.XS })
            .borderRadius(14)
            .border({ width: 1, color: MembershipIcons.cardSubTextColor(this.appDarkMode) })
            .margin({ right: AppSpacing.MD })
            .onClick(() => {
              this.openRecharge();
            })
          Text('?')
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
            .textAlign(TextAlign.Center)
            .width(22)
            .height(22)
            .borderRadius(11)
            .border({ width: 1, color: MembershipIcons.cardSubTextColor(this.appDarkMode) })
            .accessibilityText('点数使用说明')
            .onClick(() => {
              this.showPointsUsageDialog();
            })
        }
        .width('100%')
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.MD })
        .borderRadius(ThemeRuntime.mediumRadius())
        .backgroundColor(this.appDarkMode ? '#1FFFFFFF' : '#59FFFFFF')
        .alignItems(VerticalAlign.Center)
      }
      if (this.accountLoggedIn && this.huaweiSubscription && this.huaweiServicesAvailable()) {
        this.huaweiRenewRow()
      }
      if (this.accountLoggedIn && this.membershipSku) {
        this.benefitsEntry()
      }
      if (this.accountLoggedIn && this.registeredAt > 0) {
        this.meetFootnote()
      }
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .linearGradient({ angle: 135, colors: MembershipIcons.cardGradient(this.membershipSku, this.appDarkMode) })
    .shadow({ radius: 12, color: this.appDarkMode ? '#33000000' : '#1A6E5F48', offsetY: 4 })
  }

  /** 会员卡最底下一行浅色小字：注册日期与相遇天数（注册当天算第 1 天）。 */
  @Builder
  meetFootnote() {
    Column() {
      Divider()
        .strokeWidth(0.5)
        .color(this.appDarkMode ? '#24FFFFFF' : '#1F000000')
      Text(`${AccountIdentity.registeredDate(this.registeredAt)} 注册 · 相遇 ${
        AccountIdentity.groupDigits(AccountIdentity.meetDays(this.registeredAt, this.meetNow))} 天`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
        .fontFeature('"tnum" on')
        .margin({ top: AppSpacing.MD })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  huaweiRenewRow() {
    Row({ space: AppSpacing.MD }) {
      Circle()
        .width(7)
        .height(7)
        .fill(this.huaweiSubscription?.autoRenew ? '#2FA463' : MembershipIcons.cardSubTextColor(this.appDarkMode))
      Column({ space: AppSpacing.XXS }) {
        Text(this.huaweiRenewTitle())
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        Text(this.huaweiRenewDetail())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text('管理订阅')
        .fontSize(AppFontSize.CAPTION)
        .fontWeight(FontWeight.Medium)
        .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XS, bottom: AppSpacing.XS })
        .borderRadius(14)
        .border({ width: 1, color: MembershipIcons.cardSubTextColor(this.appDarkMode) })
        .onClick(() => {
          this.manageHuaweiSubscription();
        })
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.MD, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.appDarkMode ? '#1FFFFFFF' : '#59FFFFFF')
    .alignItems(VerticalAlign.Center)
  }

  // 点数要在 builder 里直接读状态：按值传进 @Builder 的数字不会随充值到账刷新。
  @Builder
  pointCell(paid: boolean) {
    Column({ space: AppSpacing.XXS }) {
      Row({ space: AppSpacing.XS }) {
        Text(`${paid ? this.paidPoints : this.promoPoints}`)
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        Text(paid ? '充值点' : '赠送点')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
      }
      .alignItems(VerticalAlign.Bottom)
      Text(paid ? '可开通会员' : '可兑换主题')
        .fontSize(AppFontSize.MICRO)
        .fontColor(MembershipIcons.cardSubTextColor(this.appDarkMode))
    }
    .alignItems(HorizontalAlign.Start)
    .padding({ right: AppSpacing.LG, left: paid ? 0 : AppSpacing.LG })
  }

  @Builder
  noticeBanner(message: string) {
    Row({ space: AppSpacing.MD }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(18)
        .fontColor([ThemeRuntime.warningColor(this.appDarkMode)])
      Text(message)
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontColor(this.primaryTextColor())
        .layoutWeight(1)
    }
    .width('100%')
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.appDarkMode ? '#332A1A' : '#FFF4E3')
  }

  // 标题在这里按状态算：按值传进 @Builder 的字符串在开通或升级后不会刷新。
  @Builder
  planSectionHeader() {
    Row() {
      Text(this.membershipSku === 'LIFETIME' ? '升级超级会员' :
        (this.membership.active ? '续费与升级' : '会员方案'))
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .layoutWeight(1)
      Text('购买说明')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.accentColor())
        .onClick(() => {
          this.showPurchaseTerms();
        })
    }
    .width('100%')
    .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
  }

  @Builder
  planSection() {
    Column({ space: AppSpacing.MD }) {
      this.planSectionHeader()
      if (this.launchBanner()) {
        Row({ space: AppSpacing.SM }) {
          SymbolGlyph($r('sys.symbol.timer'))
            .fontSize(16)
            .fontColor([MembershipIcons.accent('LIFETIME', this.appDarkMode)])
          Text(this.launchBanner())
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.MD })
        .borderRadius(ThemeRuntime.mediumRadius())
        .linearGradient({ angle: 90, colors: MembershipIcons.cardGradient('LIFETIME', this.appDarkMode) })
      }
      Scroll() {
        Row({ space: AppSpacing.MD }) {
          ForEach(this.purchasableProducts(), (product: MembershipProduct) => {
            this.planCard(product)
          }, (product: MembershipProduct) =>
            `${product.sku}_${product.salesEnabled}_${this.planPriceOf(product)}_${product.promotion?.startsAt ?? 0}`)
        }
        .padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.SM, bottom: AppSpacing.SM })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      Text(this.planNote())
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontColor(this.subTextColor())
        .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
    }
    .width('100%')
  }

  planNote(): string {
    if (!this.dualPayment()) {
      if (this.membershipSku === 'LIFETIME') return '补差价升级为终身超级会员，扣点前会显示服务端报价。';
      return this.membership.active ? '定期会员续费顺延有效期；升级终身按未使用时长折算抵扣。扣点前会显示服务端报价。' :
        '仅限充值点，不自动续费。终身会员可补差价升级为终身超级会员。';
    }
    if (this.membershipSku === 'LIFETIME') {
      return '升级为终身超级会员：华为支付付全款，已有终身会员的抵扣存入充值点；用充值点补差价更划算。';
    }
    const renew = '连续包月、连续包年用华为支付按期自动续费，可随时在华为订阅管理取消；用充值点开通只开一期，不自动续费。';
    return this.membership.active ? `${renew}升级终身按未使用时长折算抵扣。` : renew;
  }

  @Builder
  planCard(product: MembershipProduct) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: AppSpacing.XS }) {
        Image(MembershipIcons.forSku(product.sku))
          .width(64)
          .height(64)
          .objectFit(ImageFit.Contain)
          .margin({ bottom: AppSpacing.XS })
        Text(this.huaweiPlanName(product))
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
        if (this.showsYuanPrice()) {
          Row({ space: AppSpacing.XXS }) {
            Text(this.yuanPrice(product))
              .fontSize(AppFontSize.DISPLAY)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.primaryTextColor())
            if (this.yuanSuffix(product)) {
              Text(this.yuanSuffix(product))
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
                .margin({ bottom: 5 })
            }
          }
          .alignItems(VerticalAlign.Bottom)
          if (this.huaweiOffer(product)) {
            // 华为价已是促销价：划掉原价，点数价同样是活动价。
            Text() {
              Span(this.yuanListPrice(product))
                .decoration({ type: TextDecorationType.LineThrough, color: this.subTextColor() })
              Span(`  或 ${this.planPriceOf(product)} 点`)
            }
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .height(18)
            .maxLines(1)
          } else {
            // 点数价：活动期间显示活动价（比华为原价划算）。
            Text(this.planDiscounted(product) ?
              `${this.opensLater(product) ? '首发预告价' : '活动价'} ${this.planPriceOf(product)} 充值点` :
              `或 ${product.points} 充值点`)
              .fontSize(this.planDiscounted(product) ? AppFontSize.MICRO : AppFontSize.CAPTION)
              .fontColor(this.planDiscounted(product) ? MembershipIcons.accent(product.sku, this.appDarkMode) :
                this.subTextColor())
              .height(18)
              .maxLines(1)
          }
        } else {
          Row({ space: AppSpacing.XXS }) {
            Text(`${this.planPriceOf(product)}`)
              .fontSize(AppFontSize.DISPLAY)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.planDiscounted(product) ? MembershipIcons.accent(product.sku, this.appDarkMode) :
                this.primaryTextColor())
            Text('点')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .margin({ bottom: 5 })
          }
          .alignItems(VerticalAlign.Bottom)
        }
        Row({ space: AppSpacing.XS }) {
          if (this.planDiscounted(product) && !this.showsYuanPrice()) {
            Text(this.opensLater(product) ? '首发预告价' : '活动价')
              .fontSize(AppFontSize.MICRO)
              .fontColor(MembershipIcons.accent(product.sku, this.appDarkMode))
            Text(`${product.points} 点`)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .decoration({ type: TextDecorationType.LineThrough, color: this.subTextColor() })
          }
        }
        .height(this.showsYuanPrice() ? 0 : 18)
        Text(this.planSubtitle(product))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ top: AppSpacing.XL, bottom: AppSpacing.XL, left: AppSpacing.MD, right: AppSpacing.MD })

      if (this.planBadge(product)) {
        Text(this.planBadge(product))
          .fontSize(AppFontSize.MICRO)
          .fontWeight(FontWeight.Medium)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
          .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XXS, bottom: AppSpacing.XXS })
          .borderRadius({ topRight: ThemeRuntime.largeRadius(), bottomLeft: ThemeRuntime.largeRadius() })
          .linearGradient({ angle: 135, colors: MembershipIcons.cardGradient(product.sku, this.appDarkMode) })
      }
    }
    .width(140)
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(product.sku === this.selectedSku ?
      (this.appDarkMode ? '#1AFFFFFF' : '#FFFFFF') : this.cardColor())
    .border({
      width: product.sku === this.selectedSku ? 2 : 1,
      color: product.sku === this.selectedSku ? MembershipIcons.accent(product.sku, this.appDarkMode) :
        this.dividerColor()
    })
    .opacity(product.salesEnabled && this.purchaseBlockReason(product) === '' ? 1 : 0.55)
    .accessibilityText(this.showsYuanPrice() ? `${this.huaweiPlanName(product)}，华为支付${this.yuanPrice(product)}` +
      `${this.yuanSuffix(product)}，${this.huaweiOffer(product) ? `原价${this.yuanListPrice(product)}，` : ''}` +
      `或${this.planPriceOf(product)}充值点，${this.planSubtitle(product)}` :
      `${product.name}，${this.planDiscounted(product) ?
      (this.opensLater(product) ? '首发预告价' : '活动价') : ''}${this.planPriceOf(product)} 点，` +
      `${this.planDiscounted(product) ? '原价' + product.points + '点，' : ''}${this.planSubtitle(product)}`)
    .onClick(() => {
      if (!this.memberBusy) this.selectedSku = product.sku;
    })
  }

  planSubtitle(product: MembershipProduct): string {
    const promotion = product.promotion;
    if (this.opensLater(product)) {
      const start = new Date(product.salesStartsAt!);
      const opening = `${start.getMonth() + 1}月${start.getDate()}日开放`;
      return promotion ? `${opening} · ${promotion.label}` : opening;
    }
    if (!product.salesEnabled) return '准备中';
    if (promotion && this.discounted(product)) return `${promotion.label} · 至${this.promotionLastDay(promotion)}`;
    if (product.months === null) return '永久有效 · 每月送字数';
    if (product.sku === 'MONTHLY') return '1 个月 · 不送字数';
    return `${product.months} 个月 · 每月送字数`;
  }

  memberCardBenefits(): string {
    if (!this.membershipSku) return '会员主题库 · 离线音色不限字数 · 在线朗读优先';
    const items: string[] = ['会员主题库', '离线音色不限字数'];
    if (this.isSuperMember()) items.push('专属主题');
    if (MembershipGiftRules.included(this.membership, this.membershipSku)) items.push('每月在线朗读字数');
    items.push('在线朗读优先');
    if (this.isSuperMember()) items.push('1GB 云空间');
    return items.join(' · ');
  }

  planBadge(product: MembershipProduct): string {
    if (this.membershipSku === product.sku) return '当前';
    if (product.promotion && (this.discounted(product) || this.opensLater(product))) {
      return product.promotion.pricePoints * 2 === product.points ? '半价' : '优惠';
    }
    if (product.sku === 'ANNUAL' && !this.membershipSku) return '推荐';
    if (product.sku === 'SUPER_LIFETIME') return '云空间';
    return '';
  }

  // 权益阶梯：每档只列比上一档多出或提升的权益，月度一档列出会员共有的全部权益。
  ladderSteps(): BenefitLadderStep[] {
    const syncShown = WebParseSettingsStore.enabled();
    const limits = this.sourceUsage.membershipLimitsEnabled;
    const renew = this.huaweiServicesAvailable() ? '，华为支付可自动续费' : '';
    const monthly: BenefitLadderLine[] = [
      new BenefitLadderLine('主题', '会员主题库、高级自定义、主题分享'),
      new BenefitLadderLine('方案', `自定义主题方案 ${CustomThemeQuota.forSku('MONTHLY')} 套`),
      new BenefitLadderLine('朗读', '离线音色不限字数，在线朗读优先排队'),
      new BenefitLadderLine('AI', '超分、着色、字幕、翻译，新功能尝鲜')
    ];
    // 配置同步的额度只是云同步的容量说明，没开启网页解析的用户用不到，不列出；不限额时与免费相同，也不列。
    if (syncShown && limits) monthly.push(new BenefitLadderLine('同步', '配置同步 500 个，单个 512KB'));
    monthly.push(new BenefitLadderLine('期限', `1 个月${renew}`));
    const superLines: BenefitLadderLine[] = [
      new BenefitLadderLine('', '专属主题曜金藏书、星穹御藏，领取后长期有效'),
      new BenefitLadderLine('', '每月在线朗读字数 ', '+12000 / +6000'),
      new BenefitLadderLine('', '1GB 云空间：字体、本地书、自定义主题换机恢复，每月下载 1GB'),
      new BenefitLadderLine('', `自定义方案 ${CustomThemeQuota.forSku('SUPER_LIFETIME')} 套`)
    ];
    if (syncShown) {
      superLines.push(new BenefitLadderLine('', limits ? '配置同步不限个数，单个 960KB' : '单个同步配置 960KB'));
    }
    return [
      new BenefitLadderStep('MONTHLY', '', monthly),
      new BenefitLadderStep('ANNUAL', '月度全部，另加', [
        new BenefitLadderLine('', '每月在线朗读字数 ', '+5000 / +2500'),
        new BenefitLadderLine('', `自定义方案 ${CustomThemeQuota.forSku('ANNUAL')} 套`),
        new BenefitLadderLine('', `有效期 12 个月${renew}`)
      ]),
      new BenefitLadderStep('LIFETIME', '年度全部，另加', [
        new BenefitLadderLine('', '每月在线朗读字数 ', '+8000 / +4000'),
        new BenefitLadderLine('', `动态头像，自定义方案 ${CustomThemeQuota.forSku('LIFETIME')} 套`),
        new BenefitLadderLine('', '永久有效')
      ]),
      new BenefitLadderStep('SUPER_LIFETIME', '终身全部，另加', superLines)
    ];
  }

  @Builder
  compareEntry() {
    Column() {
      this.compareToggleRow(false)
    }
    .width('100%')
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  /**
   * 终身超级会员的权益对比开合行：收起时是卡片里的一行，展开后留在原位当标题，只有箭头由下翻上，像这一行原地打开。
   * 就地展开用上下箭头，和其他跳转行的向右箭头区分开。
   */
  @Builder
  compareToggleRow(expanded: boolean) {
    Row({ space: AppSpacing.LG }) {
      SymbolGlyph($r('sys.symbol.list_bullet'))
        .fontSize(22)
        .fontColor([this.accentColor()])
        .width(28)
      Column({ space: AppSpacing.XXS }) {
        Text('权益对比')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
        Text(expanded ? '每档包含上一档全部' : '查看各档会员权益')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      // $r 只收字面量，两个方向分开写。
      if (expanded) {
        SymbolGlyph($r('sys.symbol.chevron_up'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      } else {
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      }
    }
    .width('100%')
    // 展开后在卡片的 16vp 内边距里，左右不再留白、上移半格，图标和箭头与收起时落在同一位置。
    .constraintSize({ minHeight: expanded ? 44 : 60 })
    .padding(expanded ? { top: 0, bottom: 0 } :
      { left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .margin({ top: expanded ? -AppSpacing.MD : 0 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(expanded ? '权益对比，收起' : '权益对比，展开查看各档会员权益')
    .onClick(() => {
      this.compareExpanded = !expanded;
    })
  }

  @Builder
  benefitsCard() {
    Column({ space: AppSpacing.MD }) {
      if (this.isSuperMember()) {
        this.compareToggleRow(true)
      } else {
        Row() {
          Text('权益对比')
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
            .layoutWeight(1)
          Text('每档包含上一档全部')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
        .width('100%')
      }

      Text(`免费：系统音色、自定义音色朗读，自定义方案 ${CustomThemeQuota.forSku('')} 套`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .padding({ left: AppSpacing.SM, right: AppSpacing.SM })

      Column({ space: AppSpacing.XS }) {
        ForEach(this.ladderSteps(), (step: BenefitLadderStep, index: number) => {
          this.ladderStep(step, index === MembershipIcons.SKUS.length - 1)
        }, (step: BenefitLadderStep) => `${step.sku}_${step.lines.map((line: BenefitLadderLine) => line.text).join('|')}`)
      }
      .width('100%')

      Text('系统音色、离线音色朗读不限字数；在线朗读字数只用于云端音色，自定义音色与 MiMo 不占用。单独售卖的主题不在会员主题库内。')
        .fontSize(AppFontSize.MICRO)
        .lineHeight(15)
        .fontColor(this.subTextColor())
        .width('100%')
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  /**
   * 阶梯的一档：档位图标与名称一行，下面是权益；左侧细线从图标下方连到这一档末尾，几档连起来像一条阶梯。
   * 选中的档位铺该档渐变，点按切换上方的购买方案。
   */
  @Builder
  ladderStep(step: BenefitLadderStep, last: boolean) {
    Column({ space: AppSpacing.XS }) {
      Row({ space: AppSpacing.MD }) {
        Image(MembershipIcons.forSku(step.sku))
          .width(36)
          .height(36)
          .objectFit(ImageFit.Contain)
        Text(MembershipIcons.label(step.sku))
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(MembershipIcons.nameColor(step.sku, this.appDarkMode))
        if (this.ladderPill(step.sku)) {
          Text(this.ladderPill(step.sku))
            .fontSize(AppFontSize.MICRO)
            .fontWeight(FontWeight.Medium)
            .fontColor(step.sku === this.selectedSku && step.sku !== this.membershipSku ?
              this.cardColor() : this.ladderSubColor(step.sku))
            .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: 1, bottom: 1 })
            .borderRadius(8)
            .backgroundColor(step.sku === this.selectedSku && step.sku !== this.membershipSku ?
              MembershipIcons.accent(step.sku, this.appDarkMode) : (this.appDarkMode ? '#1AFFFFFF' : '#0F000000'))
        }
        if (step.lead) {
          Text(step.lead)
            .fontSize(AppFontSize.MICRO)
            .fontColor(this.ladderSubColor(step.sku))
            .layoutWeight(1)
            .maxLines(1)
        }
      }
      .width('100%')

      Row() {
        Column()
          .width(17)
        Column({ space: AppSpacing.XS }) {
          ForEach(step.lines, (line: BenefitLadderLine) => {
            Row({ space: AppSpacing.SM }) {
              if (line.label) {
                Text(line.label)
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.ladderSubColor(step.sku))
                  .width(28)
              } else {
                // 对勾占与类别名相同的宽度，各档权益文字左边对齐。
                Row() {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(12)
                    .fontColor([MembershipIcons.nameColor(step.sku, this.appDarkMode)])
                }
                .width(28)
                .margin({ top: 3 })
              }
              Text() {
                Span(line.text)
                Span(line.emphasis)
                  .fontWeight(FontWeight.Bold)
              }
              .fontSize(AppFontSize.CAPTION)
              .lineHeight(18)
              .fontColor(this.ladderTextColor(step.sku))
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }, (line: BenefitLadderLine) => `${line.label}_${line.text}${line.emphasis}`)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 28, bottom: last ? 0 : AppSpacing.XS })
        .border({ width: { left: last ? 0 : 1.5 }, color: this.dividerColor() })
      }
      // 细线落在图标中线上（图标 36 宽）。用占位列让出左边，不用 margin：宽 100% 加 margin 会把右侧挤出卡片。
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.SM, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.largeRadius())
    .linearGradient({ angle: 135, colors: step.sku === this.selectedSku ?
      MembershipIcons.cardGradient(step.sku, this.appDarkMode) : [['#00000000', 0], ['#00000000', 1]] })
    .accessibilityText(`${MembershipIcons.label(step.sku)}${this.ladderPill(step.sku) ? '，' + this.ladderPill(step.sku) : ''}` +
      `${step.lead ? '，' + step.lead : ''}：${step.lines.map((line: BenefitLadderLine) =>
        line.text + line.emphasis).join('；')}`)
    .onClick(() => {
      if (!this.memberBusy) this.selectedSku = step.sku;
    })
  }

  ladderPill(sku: string): string {
    if (sku === this.membershipSku) return '当前';
    return sku === this.selectedSku ? '已选' : '';
  }

  ladderTextColor(sku: string): string {
    return sku === this.selectedSku ? MembershipIcons.cardTextColor(this.appDarkMode) : this.primaryTextColor();
  }

  ladderSubColor(sku: string): string {
    return sku === this.selectedSku ? MembershipIcons.cardSubTextColor(this.appDarkMode) : this.subTextColor();
  }

  @Builder
  serviceRow(icon: Resource, title: string, detail: string, showDivider: boolean, onClick: () => void) {
    Column() {
      Row({ space: AppSpacing.LG }) {
        SymbolGlyph(icon)
          .fontSize(22)
          .fontColor([this.accentColor()])
          .width(28)
        Column({ space: AppSpacing.XXS }) {
          Text(title)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.primaryTextColor())
          if (detail) {
            Text(detail)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      }
      .width('100%')
      .constraintSize({ minHeight: 60 })
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
      .alignItems(VerticalAlign.Center)
      if (showDivider) {
        Divider()
          .strokeWidth(0.5)
          .color(this.dividerColor())
          .margin({ left: 56, right: AppSpacing.XL })
      }
    }
    .width('100%')
    .onClick(onClick)
  }

  @Builder
  serviceList() {
    Column() {
      // 云空间是终身超级会员权益，有空间时在这里直达，不必再绕到我的权益页。
      if (this.isSuperMember()) {
        this.serviceRow($r('sys.symbol.folder'), '我的云空间', '书籍、字体与自定义主题的云端存储', true, () => {
          router.pushUrl({ url: 'pages/CloudFiles' });
        })
      }
      if (this.accountLoggedIn && this.membershipSku && AccountSessionStore.activeMembershipSku() !== '') {
        this.serviceRow($r('sys.symbol.doc_text'), '会员订单', this.ordersExpanded ? '收起' : '最近 50 笔会员订单',
          !this.ordersExpanded, () => {
            this.toggleOrders();
          })
        if (this.ordersExpanded) {
          Column({ space: AppSpacing.MD }) {
            if (this.orders.length === 0) {
              Text('暂无会员订单')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
            }
            ForEach(this.orders, (order: MembershipOrder) => {
              Row({ space: AppSpacing.LG }) {
                Image(MembershipIcons.forSku(order.sku))
                  .width(32)
                  .height(32)
                  .objectFit(ImageFit.Contain)
                Column({ space: AppSpacing.XXS }) {
                  Text(MembershipIcons.label(order.sku) || '会员订单')
                    .fontSize(AppFontSize.BODY)
                    .fontColor(this.primaryTextColor())
                  Text(this.formatDate(Number(order.createdAt)) +
                    (Number(order.creditPoints) > 0 ? ` · 抵扣 ${order.creditPoints} 点` : ''))
                    .fontSize(AppFontSize.CAPTION)
                    .fontColor(this.subTextColor())
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Text(`-${order.pointsSpent} 点`)
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.primaryTextColor())
              }
              .width('100%')
            }, (order: MembershipOrder) => order.id)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 56, right: AppSpacing.XL, bottom: AppSpacing.LG })
          Divider()
            .strokeWidth(0.5)
            .color(this.dividerColor())
            .margin({ left: 56, right: AppSpacing.XL })
        }
        this.serviceRow($r('sys.symbol.gearshape'), '会员设置', '会员身份与功能标识', true, () => {
          router.pushUrl({ url: 'pages/MemberSettings' });
        })
      }
      this.serviceRow($r('sys.symbol.info_circle'), '会员权益与购买说明', '开通、续费、在线朗读字数与云空间规则', false, () => {
        this.showPurchaseTerms();
      })
    }
    .width('100%')
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  @Builder
  purchaseBar() {
    Column({ space: AppSpacing.MD }) {
      if (this.accountLoggedIn) {
        Row({ space: AppSpacing.SM }) {
          Checkbox({ name: 'membership-agreement' })
            .select(this.agreed)
            .selectedColor(MembershipIcons.accent(this.selectedSku, this.appDarkMode))
            .width(20)
            .height(20)
            .margin(0)
            .enabled(!this.memberBusy)
            .accessibilityText('同意会员权益与购买说明')
            .onChange((checked: boolean) => {
              this.agreed = checked;
            })
          Text() {
            Span('我已阅读并同意')
              .fontColor(this.subTextColor())
            Span('《会员权益与购买说明》')
              .fontColor(this.accentColor())
              .onClick(() => {
                this.showPurchaseTerms();
              })
          }
          .fontSize(AppFontSize.CAPTION)
          .layoutWeight(1)
        }
        .width('100%')
      }
      if (this.dualPayment()) {
        Column({ space: AppSpacing.XS }) {
          Text(this.huaweiPayLabel())
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Bold)
            .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .width('100%')
            .height(48)
            .borderRadius(24)
            .linearGradient({ angle: 90, colors: MembershipIcons.cardGradient(this.selectedSku, this.appDarkMode) })
            .opacity(this.huaweiPayEnabled() ? 1 : 0.5)
            .accessibilityText(this.huaweiRenewNotice() ?
              `${this.huaweiPayLabel()}，${this.huaweiRenewNotice()}` : this.huaweiPayLabel())
            .onClick(() => {
              if (this.huaweiPayEnabled()) this.buyWithHuawei();
            })
          if (this.huaweiRenewNotice()) {
            Text(this.huaweiRenewNotice())
              .fontSize(AppFontSize.MICRO)
              .fontColor(this.subTextColor())
              .height(16)
              .accessibilityLevel('no')
          }
        }
        .width('100%')
        Text() {
          Span(this.pointsPayLabel())
          Span(this.pointsPaySuffix())
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Regular)
            .fontColor(this.subTextColor())
        }
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(MembershipIcons.accent(this.selectedSku, this.appDarkMode))
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(40)
          .borderRadius(20)
          .border({ width: 1, color: MembershipIcons.accent(this.selectedSku, this.appDarkMode) })
          .opacity(this.purchaseEnabled() ? 1 : 0.5)
          .onClick(() => {
            if (this.purchaseEnabled()) this.buyMembership();
          })
      } else {
        Text(this.purchaseLabel())
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(48)
          .borderRadius(24)
          .linearGradient({ angle: 90, colors: MembershipIcons.cardGradient(this.selectedSku, this.appDarkMode) })
          .opacity(this.purchaseEnabled() ? 1 : 0.5)
          .onClick(() => {
            if (this.purchaseEnabled()) this.buyMembership();
          })
      }
      if (EXTERNAL_RECHARGE_AVAILABLE) {
        // 安卓：会员兑换码不经过充值点，直接开通。
        Text('有会员兑换码？点此兑换')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.accentColor())
          .padding({ top: AppSpacing.XS })
          .onClick(() => {
            if (!this.accountLoggedIn) {
              this.openPasswordLogin();
              return;
            }
            this.openRecharge();
          })
      }
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG,
      bottom: AppSpacing.LG + this.navBarHeight })
    .backgroundColor(this.cardColor())
    .borderRadius({ topLeft: ThemeRuntime.cardRadius(), topRight: ThemeRuntime.cardRadius() })
    .shadow({ radius: 16, color: this.appDarkMode ? '#66000000' : '#1A000000', offsetY: -2 })
  }

  @Builder
  avatarCropper() {
    Column({ space: AppSpacing.LG }) {
      Text('裁剪头像')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Text('拖动图片调整位置，使用下方滑块缩放。圆形区域是头像最终显示范围。')
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontColor(this.subTextColor())
        .width('100%')
      Stack({ alignContent: Alignment.Center }) {
        Image(this.cropSourceUri)
          .width(this.cropPreviewWidth())
          .height(this.cropPreviewHeight())
          .objectFit(ImageFit.Fill)
          .translate({
            x: -this.cropOffsetX * this.cropMaxTranslateX(),
            y: -this.cropOffsetY * this.cropMaxTranslateY()
          })
        Row()
          .width(this.cropBoxSize)
          .height(this.cropBoxSize)
          .borderRadius(this.cropBoxSize / 2)
          .border({ width: 3, color: '#FFFFFFFF' })
          .shadow({ radius: 3, color: '#99000000' })
          .hitTestBehavior(HitTestMode.None)
      }
      .width(this.cropBoxSize)
      .height(this.cropBoxSize)
      .clip(true)
      .borderRadius(14)
      .backgroundColor('#FF111111')
      .priorityGesture(
        PanGesture({ direction: PanDirection.All, distance: 1 })
          .onActionStart((_event: GestureEvent) => {
            this.startCropPan();
          })
          .onActionUpdate((event: GestureEvent) => {
            this.updateCropPan(event);
          }),
        GestureMask.IgnoreInternal
      )
      Row({ space: AppSpacing.MD }) {
        Text('缩放')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
        Slider({ value: this.cropZoom, min: 1, max: 4, step: 0.05 })
          .sliderInteractionMode(SliderInteraction.SLIDE_ONLY)
          .layoutWeight(1)
          .showTips(true)
          .selectedColor(this.accentColor())
          .trackColor(this.dividerColor())
          .onChange((value: number) => {
            this.cropZoom = value;
          })
        Text(`${this.cropZoom.toFixed(1)}×`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width(36)
      }
      .width('100%')
      Row({ space: AppSpacing.MD }) {
        Button('重新选择')
          .layoutWeight(1)
          .height(40)
          .fontColor(this.subTextColor())
          .backgroundColor(this.inputColor())
          .enabled(!this.processingCrop)
          .onClick(() => {
            this.croppingAvatar = false;
            this.pickProfileAvatar();
          })
        Button('取消')
          .layoutWeight(1)
          .height(40)
          .fontColor(this.subTextColor())
          .backgroundColor(this.inputColor())
          .enabled(!this.processingCrop)
          .onClick(() => {
            this.cancelAvatarCrop();
          })
        Button(this.processingCrop ? '处理中' : '确认裁剪')
          .layoutWeight(1.35)
          .height(40)
          .fontColor(ThemeRuntime.onAccentColor(this.accentColor()))
          .backgroundColor(this.accentColor())
          .enabled(!this.processingCrop)
          .onClick(() => {
            this.confirmAvatarCrop();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  profileEditor() {
    Column({ space: AppSpacing.LG }) {
      Text('编辑个人资料')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Row({ space: AppSpacing.LG }) {
        if (this.profileAvatarPixelMap) {
          Image(this.profileAvatarPixelMap)
            .width(64)
            .height(64)
            .borderRadius(32)
            .objectFit(ImageFit.Cover)
        } else if (this.profileAvatarPreview && this.profileAvatarCrop) {
          Stack({ alignContent: Alignment.TopStart }) {
            Image(this.profileAvatarPreview)
              .width(this.profileAvatarSourceWidth * 64 / this.profileAvatarCrop.size)
              .height(this.profileAvatarSourceHeight * 64 / this.profileAvatarCrop.size)
              .objectFit(ImageFit.Fill)
              .translate({ x: -this.profileAvatarCrop.left * 64 / this.profileAvatarCrop.size,
                y: -this.profileAvatarCrop.top * 64 / this.profileAvatarCrop.size })
          }
          .width(64)
          .height(64)
          .borderRadius(32)
          .clip(true)
        } else if (this.profileAvatarPreview) {
          Image(this.profileAvatarPreview)
            .width(64)
            .height(64)
            .borderRadius(32)
            .objectFit(ImageFit.Cover)
        } else {
          Image($r('app.media.ic_default_reader_avatar'))
            .width(64)
            .height(64)
            .borderRadius(32)
            .objectFit(ImageFit.Cover)
        }
        Column({ space: AppSpacing.MD }) {
          Button('选择头像')
            .height(34)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.accentColor())
            .backgroundColor(this.inputColor())
            .enabled(!this.savingProfile)
            .onClick(() => {
              this.pickProfileAvatar();
            })
          Button('使用默认头像')
            .height(30)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .backgroundColor(Color.Transparent)
            .enabled(!this.savingProfile)
            .onClick(() => {
              this.useDefaultAvatar();
            })
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      Row({ space: AppSpacing.XS }) {
        MembershipBadge({ sku: 'LIFETIME' })
        Text(this.canUseAnimatedAvatar() ? '支持 GIF / WebP 动态头像：2MB 内，最多 120 帧，单帧不超过 1024×1024。'
          : '终身会员和终身超级会员支持 GIF / WebP 动态头像。')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .layoutWeight(1)
      }
      .width('100%')
      TextInput({ text: this.profileNameInput, placeholder: '请输入昵称' })
        .width('100%')
        .height(44)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(this.inputColor())
        .borderRadius(ThemeRuntime.mediumRadius())
        .maxLength(30)
        .enabled(!this.savingProfile)
        .onChange((value: string) => {
          this.profileNameInput = value;
        })
      Text('登录时默认使用华为账号的昵称和头像，在这里修改后不会再被覆盖。资料保存在账号服务端并随账号跨设备同步。')
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(17)
        .fontColor(this.subTextColor())
        .width('100%')
      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(40)
          .fontColor(this.subTextColor())
          .backgroundColor(this.inputColor())
          .enabled(!this.savingProfile)
          .onClick(() => {
            this.cancelEditProfile();
          })
        Button(this.savingProfile ? '保存中' : '保存')
          .layoutWeight(1)
          .height(40)
          .fontColor(ThemeRuntime.onAccentColor(this.accentColor()))
          .backgroundColor(this.accentColor())
          .enabled(!this.savingProfile)
          .onClick(() => {
            this.saveProfile();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  pointsUsageDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text('点数使用说明')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Text('• 点数分充值点和赠送点：充值点通过内购获得（1 元 = 10 点），赠送点为每个华为账号首次登录赠送 300 点\n' +
        '• 开通、续费或升级会员：仅支持充值点，赠送点不能抵扣\n' +
        '• 兑换精选主题：60 点/个（以主题页标示为准），有效期 365 天，充值点和赠送点均可支付，优先消耗赠送点\n' +
        '• 兑换在线朗读字数包：在“我的-在线朗读”中兑换，仅支持充值点，赠送点不能兑换\n' +
        '• 点数仅限本应用内消费，不支持转让或提现；余额与主题权益跨设备同步')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .lineHeight(22)
        .width('100%')
      Button('我知道了')
        .width('100%')
        .height(42)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(DialogStyle.text('primary', this.appDarkMode))
        .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
        .borderRadius(ThemeRuntime.buttonRadius())
        .onClick(() => {
          this.closePointsUsageDialog();
        })
    }
    .padding(AppSpacing.XXL)
  }

  showPointsUsageDialog(): void {
    this.pointsUsageDialogSession.open(this.getUIContext(), (): void => {
      this.pointsUsageDialogContent();
    }, {
      darkMode: this.appDarkMode,
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示点数使用说明失败:'
    });
  }

  closePointsUsageDialog(): void {
    this.pointsUsageDialogSession.close(this.getUIContext());
  }

  topUpAccent(): string {
    return MembershipIcons.accent(this.topUpSku, this.appDarkMode);
  }

  topUpTint(): string {
    return (this.appDarkMode ? '#33' : '#1F') + this.topUpAccent().substring(1);
  }

  topUpTitle(): string {
    if (this.topUpStage === 'PAYING') return '正在充值';
    if (this.topUpStage === 'UPGRADING') return `正在${this.topUpAction}`;
    if (this.topUpStage === 'STALLED') {
      return this.topUpCreditedPoints > 0 ? `充值已到账，${this.topUpAction}还没完成` : `${this.topUpAction}还没完成`;
    }
    return `充值差额后${this.topUpAction}`;
  }

  topUpPill(plan: TopUpPlan): string {
    if (plan.kind === 'RECOMMENDED') return '推荐';
    if (plan.kind === 'EXACT') return plan.leftover === 0 ? '刚好补齐' : '更省';
    return '';
  }

  topUpPlanDetail(plan: TopUpPlan): string {
    const payments = plan.tiers.length === 1 ? '一次支付' : `分 ${plan.tiers.length} 次支付`;
    return `${payments} · ${this.topUpAction}后剩 ${plan.leftover} 点`;
  }

  /** 步骤状态：PENDING、RUN、DONE、ERR。 */
  topUpStepState(step: number): string {
    const stage = this.topUpStage;
    if (step === 1) {
      if (stage === 'PAYING') return 'RUN';
      return stage === 'CHOOSE' ? 'PENDING' : 'DONE';
    }
    if (stage === 'UPGRADING') return 'RUN';
    return stage === 'STALLED' ? 'ERR' : 'PENDING';
  }

  topUpStepText(step: number): string {
    const plan = this.topUpPlans[this.topUpIndex];
    const count = plan ? plan.tiers.length : 0;
    const points = plan ? plan.points : 0;
    if (step === 1) {
      if (this.topUpStage === 'CHOOSE') {
        return count > 1 ? `分 ${count} 次华为支付共 ${this.topUpYuan(points)}，充值 ${points} 点` :
          `华为支付 ${this.topUpYuan(points)}，充值 ${points} 点`;
      }
      if (this.topUpStage === 'PAYING') {
        return count > 1 ? `正在充值（第 ${this.topUpPaidPayments + 1}/${count} 笔）` : `正在充值 ${points} 点`;
      }
      return `已充值 ${this.topUpCreditedPoints} 点`;
    }
    if (this.topUpStage === 'UPGRADING') return `正在用充值点${this.topUpAction}`;
    if (this.topUpStage === 'STALLED') return this.topUpNotice;
    return `到账后自动扣 ${this.topUpNeed} 充值点${this.topUpAction}`;
  }

  topUpStepNote(step: number): string {
    if (step === 1) {
      if (this.topUpStage === 'PAYING') {
        return this.topUpCreditedPoints > 0 ? `已到账 ${this.topUpCreditedPoints} 点` : '每笔在华为支付里单独确认';
      }
      return this.topUpStage === 'CHOOSE' ? '' : `充值点现有 ${this.paidPoints}`;
    }
    if (this.topUpStage === 'CHOOSE') return '按到账时的报价扣点，赠送点不参与';
    if (this.topUpStage === 'STALLED') return '已到账的点数留在充值点';
    return '';
  }

  @Builder
  topUpSheet() {
    Column({ space: AppSpacing.LG }) {
      Text(this.topUpTitle())
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      if (this.topUpStage === 'CHOOSE') {
        this.topUpSummary()
        Column({ space: AppSpacing.MD }) {
          ForEach(this.topUpPlans, (plan: TopUpPlan, index: number) => {
            this.topUpOption(plan, index)
          }, (plan: TopUpPlan, index: number) => `${index}_${plan.kind}_${plan.tiers.join('+')}`)
        }
        .width('100%')
      }
      Column({ space: AppSpacing.LG }) {
        this.topUpStep(1)
        this.topUpStep(2)
      }
      .width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
      this.topUpButtons()
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM,
      bottom: AppSpacing.XL + this.navBarHeight })
  }

  @Builder
  topUpSummary() {
    Row() {
      this.topUpSummaryCell(1)
      Divider().vertical(true).height(28).color(this.dividerColor())
      this.topUpSummaryCell(2)
      Divider().vertical(true).height(28).color(this.dividerColor())
      this.topUpSummaryCell(3)
    }
    .width('100%')
    .padding({ top: AppSpacing.LG, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(this.inputColor())
  }

  /** 1 需要、2 现有、3 还差；数值在这里直接读状态，免得按值传参不刷新。 */
  @Builder
  topUpSummaryCell(cell: number) {
    Column({ space: AppSpacing.XXS }) {
      Text(`${cell === 1 ? this.topUpNeed : cell === 2 ? this.paidPoints :
        Math.max(0, this.topUpNeed - this.paidPoints)}`)
        .fontSize(AppFontSize.TITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(cell === 3 ? ThemeRuntime.warningColor(this.appDarkMode) : this.primaryTextColor())
      Text(cell === 1 ? `${this.topUpAction}需要` : cell === 2 ? '现有充值点' : '还差')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
    }
    .layoutWeight(1)
  }

  @Builder
  topUpOption(plan: TopUpPlan, index: number) {
    Row({ space: AppSpacing.LG }) {
      Stack() {
        if (this.topUpIndex === index) {
          Circle({ width: 10, height: 10 }).fill(this.topUpAccent())
        }
      }
      .width(20)
      .height(20)
      .borderRadius(10)
      .border({ width: 1.5, color: this.topUpIndex === index ? this.topUpAccent() : this.subTextColor() })
      Column({ space: AppSpacing.XXS }) {
        Row({ space: AppSpacing.SM }) {
          Text(`充 ${plan.tiers.join(' + ')} 点`)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor())
          if (this.topUpPill(plan)) {
            Text(this.topUpPill(plan))
              .fontSize(AppFontSize.MICRO)
              .fontColor(plan.kind === 'RECOMMENDED' ? ThemeRuntime.onAccentColor(this.topUpAccent()) :
                this.subTextColor())
              .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor(plan.kind === 'RECOMMENDED' ? this.topUpAccent() : this.inputColor())
          }
        }
        Text(this.topUpPlanDetail(plan))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text(this.topUpYuan(plan.points))
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.topUpAccent())
    }
    .width('100%')
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.largeRadius())
    .border({ width: 1.5, color: this.topUpIndex === index ? this.topUpAccent() : this.dividerColor() })
    .backgroundColor(this.topUpIndex === index ? this.topUpTint() : Color.Transparent)
    .accessibilityText(`充${plan.tiers.join('加')}点，${this.topUpYuan(plan.points)}，${this.topUpPlanDetail(plan)}`)
    .onClick(() => {
      this.topUpIndex = index;
    })
  }

  @Builder
  topUpStep(step: number) {
    Row({ space: AppSpacing.MD }) {
      Stack() {
        if (this.topUpStepState(step) === 'RUN') {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(this.topUpAccent())
        } else {
          Text(this.topUpStepState(step) === 'DONE' ? '✓' : this.topUpStepState(step) === 'ERR' ? '!' : `${step}`)
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.topUpStepState(step) === 'PENDING' ? this.subTextColor() : '#FFFFFF')
        }
      }
      .width(22)
      .height(22)
      .borderRadius(11)
      .backgroundColor(this.topUpStepState(step) === 'DONE' ? ThemeRuntime.successColor(this.appDarkMode) :
        this.topUpStepState(step) === 'ERR' ? ThemeRuntime.warningColor(this.appDarkMode) :
          this.topUpStepState(step) === 'RUN' ? this.topUpTint() : this.inputColor())
      Column({ space: AppSpacing.XXS }) {
        Text(this.topUpStepText(step))
          .fontSize(AppFontSize.BODY)
          .fontColor(this.primaryTextColor())
        if (this.topUpStepNote(step)) {
          Text(this.topUpStepNote(step))
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  topUpButtons() {
    Column({ space: AppSpacing.MD }) {
      if (this.topUpStage === 'CHOOSE') {
        Text('多充的点数留在充值点，可用于以后开通会员、兑换朗读字数包与主题，不退回。')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('100%')
      }
      Text(this.topUpStage === 'CHOOSE' ?
        `华为支付 ${this.topUpYuan(this.topUpPlans[this.topUpIndex]?.points ?? 0)} 并${this.topUpAction}` :
        this.topUpStage === 'STALLED' ? this.topUpRetryLabel() : '请稍候…')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(MembershipIcons.cardTextColor(this.appDarkMode))
        .textAlign(TextAlign.Center)
        .width('100%')
        .height(48)
        .borderRadius(24)
        .linearGradient({ angle: 90, colors: MembershipIcons.cardGradient(this.topUpSku, this.appDarkMode) })
        .opacity(this.topUpBusy() ? 0.5 : 1)
        .onClick(() => {
          if (this.topUpStage === 'CHOOSE') {
            this.runTopUp();
          } else if (this.topUpStage === 'STALLED') {
            this.topUpRetry();
          }
        })
      if (this.topUpStage === 'STALLED') {
        Text('稍后再说')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(40)
          .onClick(() => {
            this.showTopUpSheet = false;
          })
      }
    }
    .width('100%')
  }

  @Builder
  rechargeSheet() {
    Column({ space: AppSpacing.SM }) {
      this.rechargeSection()
      if (EXTERNAL_RECHARGE_AVAILABLE) {
        this.redeemCodeSection()
      }
      Text(`当前充值点 ${this.paidPoints} · 可开通会员、兑换朗读字数包与主题`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    }
    .width('100%')
    .padding({ bottom: AppSpacing.XL + this.navBarHeight })
  }

  @Builder
  rechargeSection() {
    Column({ space: AppSpacing.MD }) {
      Row() {
        Text('充值点数')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .layoutWeight(1)
        Text('1 元 = 10 点')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
      .width('100%')
      Grid() {
        ForEach(this.products, (product: RechargeProduct) => {
          GridItem() {
            Column({ space: AppSpacing.XS }) {
              Row({ space: AppSpacing.XXS }) {
                Text(`${product.points}`)
                  .fontSize(AppFontSize.HEADLINE)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.primaryTextColor())
                Text('点')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(this.subTextColor())
                  .margin({ bottom: 3 })
              }
              .alignItems(VerticalAlign.Bottom)
              if (this.purchasingProductId === product.productId) {
                LoadingProgress()
                  .width(18)
                  .height(18)
                  .color(this.accentColor())
              } else {
                // 安卓走支付宝，价格由服务端定，就是这个数；鸿蒙按应用内支付返回的本地价格显示。
                Text(EXTERNAL_RECHARGE_AVAILABLE ? `¥${product.expectedPriceYuan}` :
                  (product.localPrice || `预计 ¥${product.expectedPriceYuan}`))
                  .fontSize(AppFontSize.BODY)
                  .fontColor(this.accentColor())
              }
            }
            .width('100%')
            .height(84)
            .justifyContent(FlexAlign.Center)
            .borderRadius(ThemeRuntime.largeRadius())
            .backgroundColor(this.inputColor())
            .onClick(() => {
              this.buy(product);
            })
          }
        }, (product: RechargeProduct) => product.productId)
      }
      .scrollBar(BarState.Off)
      .columnsTemplate(this.rechargeColumnsTemplate())
      .columnsGap(AppSpacing.MD)
      .rowsGap(AppSpacing.MD)
      .width('100%')
      .height(this.rechargeGridHeight())
      .enableScrollInteraction(false)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  /** 安卓：兑换码充值（支付宝之外的另一条路，码在别处购买）。 */
  @Builder
  redeemCodeSection() {
    Column({ space: AppSpacing.SM }) {
      Text('兑换码')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Row({ space: AppSpacing.SM }) {
        TextInput({ placeholder: 'XXXX-XXXX-XXXX-XXXX', text: this.redeemCodeInput })
          .layoutWeight(1)
          .height(44)
          .maxLength(24)
          .borderRadius(ThemeRuntime.mediumRadius())
          .backgroundColor(this.inputColor())
          .fontColor(this.primaryTextColor())
          .onChange((value: string) => {
            this.redeemCodeInput = value;
          })
          .onSubmit(() => {
            this.redeemCode();
          })
        Button(this.redeeming ? '兑换中' : '兑换')
          .height(44)
          .fontSize(AppFontSize.BODY)
          .backgroundColor(this.accentColor())
          .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
          .enabled(!this.redeeming)
          .onClick(() => {
            this.redeemCode();
          })
      }
      .width('100%')
      Text('会员兑换码直接开通会员，点数兑换码到账充值点；点数仅用于本应用数字内容，不支持转让或提现')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  accountActions() {
    Column() {
      this.serviceRow($r('sys.symbol.checkmark_shield'), '登录与账号安全', '华为账号、用户名密码、恢复码与注销', false, () => {
        router.pushUrl({ url: 'pages/AccountSecurity' });
      })
    }
    .width('100%')
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
    Text('退出登录')
      .width('100%')
      .height(48)
      .textAlign(TextAlign.Center)
      .fontSize(AppFontSize.BODY_LARGE)
      .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
      .borderRadius(ThemeRuntime.cardRadius())
      .backgroundColor(this.cardColor())
      .onClick(() => {
        this.logout();
      })
  }

  @Builder
  loginGuide() {
    Column({ space: AppSpacing.MD }) {
      Text('登录后可用')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Text(this.huaweiServicesAvailable() ?
        '• 每个华为账号首次登录赠送 300 点\n• 点数余额、会员和主题权益可跨终端同步' :
        '• 用户名和密码注册，注册后会给出恢复码，用来找回密码\n• 点数余额、会员和主题权益可跨终端同步，和鸿蒙设备上是同一个账号')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .lineHeight(22)
        .width('100%')
      if (this.huaweiServicesAvailable()) {
        this.loginGuideLink('不用华为账号？用用户名登录或注册', false)
      } else {
        this.loginGuideLink('没有账号？注册新账号', true)
        this.loginGuideLink('已有账号，用户名登录', false)
      }
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  loginGuideLink(label: string, register: boolean) {
    Row() {
      Text(label)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.accentColor())
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([this.accentColor()])
    }
    .width('100%')
    .padding({ top: AppSpacing.XS })
    .onClick(() => {
      this.openPasswordLogin(register);
    })
  }

  @Builder
  serviceHint() {
    if (!AccountCommerceConfig.isServerConfigured()) {
      Text('开发配置未完成：请在 AccountCommerceConfig.ets 填写 HTTPS 服务端地址，并在 module.json5 配置 AGC Client ID。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor('#C05A23')
        .lineHeight(18)
        .width('100%')
        .padding(AppSpacing.LG)
        .borderRadius(ThemeRuntime.mediumRadius())
        .backgroundColor(this.appDarkMode ? '#332216' : '#FFF3E8')
    } else {
      Text('登录和购买表示你同意应用的用户协议、隐私政策与点数服务规则。华为账号登录时会获取昵称和头像作为默认资料，用户名注册只保存用户名和加密后的密码；昵称和头像保存到账号服务端并随账号同步；点数仅用于本应用数字内容，不支持转让或提现。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .lineHeight(17)
        .width('100%')
        .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
    }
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

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  dividerColor(): string {
    return ThemeRuntime.hairlineColor(this.appDarkMode);
  }

  rechargeColumnsTemplate(): string {
    return this.viewportWidth > this.viewportHeight ? '1fr 1fr 1fr' : '1fr 1fr';
  }

  rechargeColumnCount(): number {
    return this.viewportWidth > this.viewportHeight ? 3 : 2;
  }

  rechargeRowCount(): number {
    return Math.max(1, Math.ceil(this.products.length / this.rechargeColumnCount()));
  }

  rechargeGridHeight(): number {
    const rows = this.rechargeRowCount();
    return rows * 84 + Math.max(0, rows - 1) * AppSpacing.MD;
  }

  areaDimension(value: Length): number {
    if (typeof value === 'number') {
      return Number.isFinite(value) ? value : 0;
    }
    const parsed = Number.parseFloat(`${value}`);
    return Number.isFinite(parsed) ? parsed : 0;
  }
}
