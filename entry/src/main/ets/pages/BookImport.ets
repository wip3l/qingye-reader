import { router } from '@kit.ArkUI';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { LocalBookScanResult, LocalBookService } from '../core/book/LocalBookService';
import { HdsFeedback } from '../utils/HdsFeedback';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { CloudAutoSync } from '../account/CloudAutoSync';
import { WlanTransferSheet } from '../components/home/WlanTransferSheet';
import { wlanTransferServer } from '../core/lan/WlanTransferServer';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';

@Entry
@Component
struct BookImportPage {
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @State isScanning: boolean = false;
  @State statusText: string = '';
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  /** WLAN 传书面板：与书架上的同一个面板和服务，开着面板服务才运行。 */
  @State showWlanTransferSheet: boolean = false;
  private wlanTransferReloadTimer: number = -1;
  private wlanTransferPendingOpen: string = '';

  aboutToAppear(): void {
    this.syncBars();
  }

  aboutToDisappear(): void {
    this.stopWlanTransfer();
  }

  onPageShow(): void {
    this.syncBars();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: '书籍导入', content: () => {
        this.pageContent()
      } })

      if (this.isScanning) {
        Column({ space: AppSpacing.LG }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(this.accentColor())
          Text(this.statusText || '处理中...')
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet(this.showWlanTransferSheet, this.wlanTransferSheet(), this.wlanTransferSheetOptions())
  }

  @Builder
  pageContent() {
    this.sectionTitle('导入方式')
    Column() {
      this.menuRow($r('sys.symbol.bookshelf'), 'OPDS 书库',
        '连接 Calibre / Komga / Kavita 等书库，浏览并下载图书', true, () => {
          router.pushUrl({ url: 'pages/OpdsServers' });
        })
      this.menuRow($r('sys.symbol.star_planet'), 'BookOrbit',
        '连接自建的 BookOrbit 书库，下载图书并同步阅读进度', true, () => {
          router.pushUrl({ url: 'pages/OpdsServers', params: { kind: 'bookorbit' } });
        })
      this.menuRow($r('sys.symbol.externaldrive'), 'WebDAV 服务',
        '浏览远程 TXT / EPUB / MOBI / AZW3 / FB2 / PDF 书库', true, () => {
          router.pushUrl({ url: 'pages/WebDav' });
        })
      this.menuRow($r('sys.symbol.wifi'), 'WLAN 传书',
        '电脑或平板连同一个 WLAN，用浏览器把书传进书架', true, () => {
          this.openWlanTransfer();
        })
      this.menuRow($r('sys.symbol.book'), '本地导入',
        '选择并导入 TXT / EPUB / MOBI / AZW3 / FB2 / PDF 文件或 ZIP 压缩包', false, () => {
          this.addBooks();
        })
      Text('支持 TXT / EPUB / MOBI / PDF 格式，也可以选装着这些文件的 ZIP 压缩包（不支持加密包）。MOBI 需未加密且不是 KF8（AZW3），PDF 暂不支持打开密码')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.LG })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  async addBooks(): Promise<void> {
    if (this.isScanning) return;
    try {
      const selected = await LocalBookService.chooseBookFiles(getContext(this));
      if (selected.length === 0) return;
      this.isScanning = true;
      this.statusText = `正在导入${selected.length}个文件...`;
      const result = await LocalBookService.importSelectedFiles(getContext(this), selected);
      this.finishImport(result);
      CloudAutoSync.schedule(getContext(this));
    } catch (e) {
      console.error('添加本地书籍失败:', e);
      this.statusText = '导入失败，请重新选择文件';
      HdsFeedback.showToast('导入失败');
    } finally {
      this.isScanning = false;
    }
  }

  openWlanTransfer(): void {
    if (this.showWlanTransferSheet || this.isScanning) return;
    this.wlanTransferPendingOpen = '';
    // 先取好：最后一本可能在面板关掉、页面退出之后才导完。
    const context = getContext(this);
    wlanTransferServer.setImportListener((_result: LocalBookScanResult): void => {
      // 连着传多本时攒半秒再通知书架刷新一次；从这里传入的书放在“全部”里。
      if (this.wlanTransferReloadTimer >= 0) clearTimeout(this.wlanTransferReloadTimer);
      this.wlanTransferReloadTimer = setTimeout(() => {
        this.wlanTransferReloadTimer = -1;
        this.notifyShelfAfterWlanTransfer(context);
      }, 500);
    });
    wlanTransferServer.start(context).catch((e: Error) => {
      console.error('WLAN 传书启动失败:', e);
      HdsFeedback.showToast('WLAN 传书开启失败');
    });
    this.showWlanTransferSheet = true;
  }

  /** 面板收起或页面退出时停服务；攒着没发的书架刷新马上发。 */
  stopWlanTransfer(): void {
    if (this.wlanTransferReloadTimer >= 0) {
      clearTimeout(this.wlanTransferReloadTimer);
      this.wlanTransferReloadTimer = -1;
      this.notifyShelfAfterWlanTransfer(getContext(this));
    }
    wlanTransferServer.setImportListener(null);
    wlanTransferServer.stop().catch((e: Error) => console.error('WLAN 传书停止失败:', e));
  }

  notifyShelfAfterWlanTransfer(context: Context): void {
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    CloudAutoSync.schedule(context);
  }

  @Builder
  wlanTransferSheet() {
    WlanTransferSheet({
      darkMode: this.appDarkMode,
      bottomInset: this.navBarHeight,
      onOpenBook: (bookUrl: string): void => {
        this.wlanTransferPendingOpen = bookUrl;
        this.showWlanTransferSheet = false;
      },
      onClose: (): void => {
        this.showWlanTransferSheet = false;
      }
    })
  }

  wlanTransferSheetOptions(): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      detents: ['80%', SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      onDisappear: (): void => {
        this.showWlanTransferSheet = false;
        this.stopWlanTransfer();
        const url = this.wlanTransferPendingOpen;
        this.wlanTransferPendingOpen = '';
        if (url) {
          this.getUIContext().getRouter().pushUrl({ url: 'pages/ReadBook', params: { bookUrl: url } })
            .catch((e: Error) => console.error('打开传入的书失败:', e));
        }
      }
    }, this.appDarkMode, this.accentColor());
  }

  finishImport(result: LocalBookScanResult): void {
    const failed = result.failed > 0 ? `，${result.failed}本失败` : '';
    const duplicated = result.duplicates.length > 0 ? `，${result.duplicates.length}本已在书架` : '';
    const summary = `导入完成：成功${result.imported}本${duplicated}${failed}`;
    const details = result.duplicates.map((name: string): string => `已在书架：${name}`).concat(result.failures);
    this.statusText = summary + (details.length ? `\n${details.join('\n')}` : '');
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    HdsFeedback.showToast(summary);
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

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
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

  @Builder
  menuRow(icon: Resource, title: string, desc: string, showDivider: boolean, onClick: () => void) {
    Row() {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.subTextColor()])
        .width(32)

      Column() {
        Text(title)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
        Text(desc)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .margin({ top: AppSpacing.XS })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: AppSpacing.LG })

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(18)
        .fontColor([this.subTextColor()])
    }
    .width('calc(100% - 32vp)')
    .constraintSize({ minHeight: 64 })
    .padding({ left: 0, right: 0, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
    .backgroundColor(Color.Transparent)
    .border({ width: { bottom: showDivider ? 0.5 : 0 },
      color: ThemeRuntime.hairlineColor(this.appDarkMode) })
    .alignItems(VerticalAlign.Center)
    .onClick(onClick)
  }
}
