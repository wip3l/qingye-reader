import { router } from '@kit.ArkUI';
import pasteboard from '@ohos.pasteboard';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { lanReaderServer } from '../core/lan/LanReaderServer';
import { LanReaderPasswordStore } from '../core/lan/LanReaderPasswordStore';
import { HdsFeedback } from '../utils/HdsFeedback';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingNavRow, SettingRow, SettingSwitchRow } from '../components/common/SettingRow';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { NetworkSettingsStore } from '../utils/NetworkSettingsStore';
import { WindowGrayscaleStore } from '../utils/WindowGrayscaleStore';
import { CarScreenState } from '../utils/CarScreenState';
import { ListFastParseStore } from '../utils/ListFastParseStore';
import { FastRegexStore } from '../utils/FastRegexStore';
import { NativeLayoutStore } from '../utils/NativeLayoutStore';

/**
 * 我的 › 实验室：显示（墨水屏灰阶、车机布局预览）、原生加速（快速正则、原生排版）、兼容与诊断（只对网页解析的内容有意义，开关关闭时不显示）和浏览器看书。
 * 网页解析的开关在“我的 › 在线阅读”。
 */
@Entry
@Component
struct LabSettingsPage {
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @StorageLink('networkForceHttp1') networkForceHttp1: boolean = false;
  @StorageLink('readerImageConcurrency') readerImageConcurrency: number = 4;
  @State savingNetwork: boolean = false;
  @State savingImageConcurrency: boolean = false;
  @StorageProp('labWindowGrayscale') windowGrayscale: boolean = false;
  @State savingGrayscale: boolean = false;
  @StorageProp('labCarLayoutPreview') carLayoutPreview: boolean = false;
  @State savingCarPreview: boolean = false;
  @StorageProp('labListFastParse') listFastParse: boolean = false;
  @State savingListFastParse: boolean = false;
  @StorageProp('labFastRegex') fastRegex: boolean = false;
  @State savingFastRegex: boolean = false;
  @StorageProp('labNativeLayout') nativeLayout: boolean = false;
  @State savingNativeLayout: boolean = false;
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('lanReaderEnabled') lanReaderEnabled: boolean = false;
  @StorageLink('lanReaderAddress') lanReaderAddress: string = '';
  @StorageLink('lanReaderStatus') lanReaderStatus: string = '已关闭';
  @StorageLink('lanReaderToken') lanReaderToken: string = '';
  @StorageLink('lanReaderPassword') lanReaderPassword: string = '';
  @StorageProp('lanReaderPasswordUnreadable') lanReaderPasswordUnreadable: boolean = false;
  @StorageLink('lanReaderBackgroundStatus') lanReaderBackgroundStatus: string = '未启动';
  @State lanReaderPasswordDraft: string = '';

  aboutToAppear(): void {
    this.lanReaderPasswordDraft = this.lanReaderPasswordUnreadable ? '' : this.lanReaderPassword;
    this.syncBars();
  }

  onPageShow(): void {
    this.syncBars();
  }

  build() {
    Stack() {
      PageScaffold({ title: '实验室', content: () => {
        this.pageContent()
      } })
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  pageContent() {
    Text('这里放的是还在打磨的功能，可能不太稳定，之后也可能调整或下线。')
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG })

    this.sectionTitle('显示')
    Column() {
      SettingSwitchRow({
        title: '墨水屏灰阶',
        description: '整个应用（含图片和弹窗）转为灰阶，日间与夜间都生效',
        isOn: this.windowGrayscale,
        onChange: (value: boolean) => { this.saveGrayscale(value); }
      })
      SettingSwitchRow({
        title: '车机布局预览',
        description: '横屏够宽时首页用车机布局，车机全屏自动使用',
        isOn: this.carLayoutPreview,
        showDivider: false,
        onChange: (value: boolean) => { this.saveCarPreview(value); }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('原生加速')
    Column() {
      SettingSwitchRow({
        title: '快速正则',
        description: '书源替换规则、阅读净化和正则字体改用更快的匹配方式，长章节和复杂规则不再卡顿。结果和原来不一样时，关闭即可恢复',
        isOn: this.fastRegex,
        showDivider: true,
        onChange: (value: boolean) => { this.saveFastRegex(value); }
      })
      SettingSwitchRow({
        title: '原生排版',
        description: '翻页阅读时正文分页改用更快的排版方式，翻到下一章、跳转章节更流畅。分页和原来不一样时，关闭即可恢复',
        isOn: this.nativeLayout,
        showDivider: false,
        onChange: (value: boolean) => { this.saveNativeLayout(value); }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    if (this.webParseEnabled) {
      this.sectionTitle('书源解析')
      Column() {
        SettingSwitchRow({
          title: '列表快速解析',
          description: '书源的网页目录、搜索和发现列表改用更快的解析方式，章节多的目录提升明显。结果和原来不一样时，关闭即可恢复',
          isOn: this.listFastParse,
          showDivider: false,
          onChange: (value: boolean) => { this.saveListFastParse(value); }
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.cardColor())

      this.sectionTitle('兼容与诊断')
      Column() {
        SettingRow({ title: '图片下载并发', description: '默认 4 张；网络快可调高，加载不稳时调回' }) {
          Select([{ value: '4 张' }, { value: '8 张' }, { value: '12 张' }])
            .selected(Math.max(0, [4, 8, 12].indexOf(this.readerImageConcurrency)))
            .value(`${this.readerImageConcurrency} 张`)
            .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
            .optionFont({ family: this.applicationFontFamily })
            .selectedOptionFont({ family: this.applicationFontFamily })
            .fontColor(this.primaryTextColor())
            .backgroundColor(Color.Transparent)
            .enabled(!this.savingImageConcurrency)
            .onSelect((index: number) => { this.saveImageConcurrency([4, 8, 12][index] || 4); })
        }
        SettingSwitchRow({
          title: 'HTTP/1.1 兼容模式',
          description: '网页连接反复出现传输错误时可尝试开启',
          isOn: this.networkForceHttp1,
          onChange: (value: boolean) => { this.saveHttpCompatibility(value); }
        })
        SettingNavRow({
          title: '后台脚本线程验证',
          description: '检查 QuickJS 后台线程的响应、超时取消与并发',
          showDivider: false,
          onTap: () => {
            router.pushUrl({ url: 'pages/ScriptThreadProbe' });
          }
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.cardColor())
    }

    this.sectionTitle('浏览器看书')
    Column() {
      SettingSwitchRow({
        title: '浏览器看书',
        description: '同一局域网内的设备可用浏览器访问本机书架',
        isOn: this.lanReaderEnabled,
        onChange: (value: boolean) => {
          this.setLanReaderEnabled(value);
        }
      })
      if (this.lanReaderEnabled) {
        this.lanReaderAddressRow()
        this.lanReaderPasswordRow()
      }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG, bottom: AppSpacing.XXL })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  private async saveHttpCompatibility(value: boolean): Promise<void> {
    if (this.savingNetwork) return;
    this.savingNetwork = true;
    try {
      await NetworkSettingsStore.save(this.getUIContext().getHostContext()!, value);
    } catch (_) {
      HdsFeedback.showToast('网络设置保存失败，请重试');
    } finally {
      this.savingNetwork = false;
    }
  }

  private async saveGrayscale(value: boolean): Promise<void> {
    // 开关重建或失败回弹时也会回调；保存中或与当前值相同就不再设置。
    if (this.savingGrayscale || value === this.windowGrayscale) return;
    this.savingGrayscale = true;
    try {
      await WindowGrayscaleStore.save(this.getUIContext().getHostContext()!, value);
    } catch (error) {
      HdsFeedback.showToast(WindowGrayscaleStore.isUnsupported(error as Object) ?
        '当前设备不支持灰阶显示' : '灰阶设置失败，请重试');
    } finally {
      this.savingGrayscale = false;
    }
  }

  private async saveFastRegex(value: boolean): Promise<void> {
    if (this.savingFastRegex || value === this.fastRegex) return;
    this.savingFastRegex = true;
    try {
      await FastRegexStore.save(this.getUIContext().getHostContext()!, value);
    } catch (_) {
      HdsFeedback.showToast('快速正则设置保存失败，请重试');
    } finally {
      this.savingFastRegex = false;
    }
  }

  private async saveNativeLayout(value: boolean): Promise<void> {
    if (this.savingNativeLayout || value === this.nativeLayout) return;
    this.savingNativeLayout = true;
    try {
      await NativeLayoutStore.save(this.getUIContext().getHostContext()!, value);
    } catch (_) {
      HdsFeedback.showToast('原生排版设置保存失败，请重试');
    } finally {
      this.savingNativeLayout = false;
    }
  }

  private async saveListFastParse(value: boolean): Promise<void> {
    if (this.savingListFastParse || value === this.listFastParse) return;
    this.savingListFastParse = true;
    try {
      await ListFastParseStore.save(this.getUIContext().getHostContext()!, value);
    } catch (_) {
      HdsFeedback.showToast('列表快速解析设置保存失败，请重试');
    } finally {
      this.savingListFastParse = false;
    }
  }

  private async saveCarPreview(value: boolean): Promise<void> {
    if (this.savingCarPreview || value === this.carLayoutPreview) return;
    this.savingCarPreview = true;
    try {
      await CarScreenState.savePreview(this.getUIContext().getHostContext()!, value);
    } catch (_) {
      HdsFeedback.showToast('车机布局预览设置保存失败，请重试');
    } finally {
      this.savingCarPreview = false;
    }
  }

  private async saveImageConcurrency(value: number): Promise<void> {
    if (this.savingImageConcurrency) return;
    this.savingImageConcurrency = true;
    try {
      await NetworkSettingsStore.saveImageConcurrency(this.getUIContext().getHostContext()!, value);
    } catch (_) {
      HdsFeedback.showToast('图片并发设置保存失败，请重试');
    } finally {
      this.savingImageConcurrency = false;
    }
  }

  lanReaderUrl(): string {

    return this.lanReaderAddress;
  }

  @Builder
  lanReaderPasswordRow() {
    Column() {
      Text('访问密码（可选）')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.primaryTextColor())
        .width('100%')
      Row({ space: AppSpacing.MD }) {
        TextInput({ text: this.lanReaderPasswordDraft, placeholder: '留空则无需密码' })
          .type(InputType.Password)
          .layoutWeight(1)
          .onChange((value: string) => this.lanReaderPasswordDraft = value)
        Button(this.lanReaderPassword ? '修改' : '设置')
          .fontSize(AppFontSize.BODY)
          .onClick(() => this.saveLanReaderPassword())
        if (this.lanReaderPassword) {
          Button('清除')
            .fontSize(AppFontSize.BODY)
            .onClick(() => {
              this.lanReaderPasswordDraft = '';
              this.saveLanReaderPassword();
            })
        }
      }
      .width('100%')
      .margin({ top: AppSpacing.MD })
      Text(this.lanReaderPasswordUnreadable ? '已保存的密码无法读取，浏览器访问已锁定，请重新设置密码' :
        (this.lanReaderPassword ? '已设置密码，访问地址无需携带 token' : '未设置密码，局域网内打开地址即可进入'))
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .margin({ top: AppSpacing.XS })
        .width('100%')
    }
    .width('calc(100% - 32vp)')
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
  }

  async saveLanReaderPassword(): Promise<void> {
    const password = this.lanReaderPasswordDraft.trim();
    if (password.length > 64) {
      HdsFeedback.showToast('密码最多 64 个字符');
      return;
    }
    try {
      await LanReaderPasswordStore.save(getContext(this), password);
    } catch (error) {
      HdsFeedback.showToast(`访问密码保存失败：${(error as Error).message}`);
      return;
    }
    lanReaderServer.setPassword(password);
    this.lanReaderPasswordDraft = password;
    HdsFeedback.showToast(password ? '访问密码已设置' : '已取消访问密码');
  }

  @Builder
  lanReaderAddressRow() {
    Row() {
      Text(this.lanReaderUrl() || this.lanReaderStatus)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .layoutWeight(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .maxLines(2)
        .onClick(() => this.copyLanReaderAddress())
      Button() {
        Text('⧉')
          .fontSize(AppFontSize.TITLE)
      }
      .width(40)
      .height(36)
      .backgroundColor(Color.Transparent)
      .onClick(() => this.copyLanReaderAddress())
    }
    .width('calc(100% - 32vp)')
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.MD })
    .alignItems(VerticalAlign.Center)
  }

  async copyLanReaderAddress(): Promise<void> {
    const address = this.lanReaderUrl();
    if (!address) return;
    try {
      const board = pasteboard.getSystemPasteboard();
      await board.setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, address));
      HdsFeedback.showToast('访问地址已复制');
    } catch (error) {
      console.error('复制浏览器看书地址失败', error);
      HdsFeedback.showToast('复制失败，请长按地址复制');
    }
  }

  async setLanReaderEnabled(enabled: boolean): Promise<void> {
    this.lanReaderEnabled = enabled;
    if (!enabled) {
      await lanReaderServer.stop();
      return;
    }
    try {
      await lanReaderServer.start(getContext(this));
    } catch (error) {
      this.lanReaderEnabled = false;
      this.lanReaderStatus = '启动失败';
      console.error('浏览器看书服务启动失败', error);
    }
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }
}
