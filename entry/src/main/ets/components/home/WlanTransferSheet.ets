import pasteboard from '@ohos.pasteboard';
import { wlanTransferServer, WlanTransferItem, WlanTransferStatus } from '../../core/lan/WlanTransferServer';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { DialogStyle } from '../../theme/DialogStyle';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { HdsFeedback } from '../../utils/HdsFeedback';

/** 一行的显示快照：服务里的条目会原地改，复制一份 @State 才看得到变化。 */
class WlanTransferRow {
  id: number = 0;
  name: string = '';
  size: number = 0;
  received: number = 0;
  startedAt: number = 0;
  state: string = '';
  message: string = '';
  bookUrl: string = '';
}

/**
 * WLAN 传书面板（书架“⋯”›导入书籍›WLAN 传书，或“我的›书籍导入”）：上半是二维码、地址和配对码，下半是这次收到的书。
 * 面板只负责显示，服务的启停由打开它的页面随面板开关做（WlanTransferServer）。
 */
@Component
export struct WlanTransferSheet {
  @Prop darkMode: boolean = false;
  @Prop bottomInset: number = 0;
  onOpenBook: (bookUrl: string) => void = (_url: string): void => {};
  onClose: () => void = (): void => {};
  @State status: WlanTransferStatus = 'stopped';
  @State address: string = '';
  @State qrAddress: string = '';
  @State pairCode: string = '';
  @State rows: WlanTransferRow[] = [];
  @State busy: boolean = false;
  private listener: () => void = (): void => this.sync();

  aboutToAppear(): void {
    wlanTransferServer.addListener(this.listener);
    this.sync();
  }

  aboutToDisappear(): void {
    wlanTransferServer.removeListener(this.listener);
  }

  sync(): void {
    this.status = wlanTransferServer.getStatus();
    this.address = wlanTransferServer.address();
    this.qrAddress = wlanTransferServer.qrAddress();
    this.pairCode = wlanTransferServer.getPairCode();
    this.busy = wlanTransferServer.hasActiveTransfer();
    this.rows = wlanTransferServer.getItems().map((item: WlanTransferItem): WlanTransferRow => {
      const row = new WlanTransferRow();
      row.id = item.id;
      row.name = item.name;
      row.size = item.size;
      row.received = item.received;
      row.startedAt = item.startedAt;
      row.state = item.state;
      row.message = item.message;
      row.bookUrl = item.bookUrl;
      return row;
    });
  }

  build() {
    Column() {
      Row({ space: AppSpacing.SM }) {
        Text('WLAN 传书')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
        this.statusChip()
        Blank()
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([this.textColor()])
        }
        .width(40)
        .height(40)
        .backgroundColor(ThemeRuntime.softFillColor(this.darkMode))
        .accessibilityText('关闭并停止传书')
        .onClick(() => this.onClose())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      this.addressCard()

      Text(this.hintText())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subColor())
        .width('100%')
        .margin({ top: 8 })
        .padding({ left: 4, right: 4 })

      Row({ space: 8 }) {
        Text('本次收到')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
        Text(this.summaryText())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subColor())
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .margin({ top: 16 })
      .padding({ left: 2, right: 2 })

      if (this.rows.length === 0) {
        Column() {
          Text('还没有收到书。电脑上打开上面的地址，把书拖进网页就行。')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.subColor())
            .textAlign(TextAlign.Center)
            .lineHeight(22)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
      } else {
        List() {
          ForEach(this.rows, (row: WlanTransferRow) => {
            ListItem() {
              this.itemRow(row)
            }
          }, (row: WlanTransferRow): string => `${row.id}-${row.state}-${row.received}-${this.busy}`)
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ top: 2 })
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
      }

      Divider()
        .strokeWidth(0.5)
        .color(ThemeRuntime.hairlineColor(this.darkMode))
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.moon'))
          .fontSize(16)
          .fontColor([this.subColor()])
        Text('熄屏也会继续接收')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subColor())
          .layoutWeight(1)
        Button('完成')
          .height(44)
          .padding({ left: 28, right: 28 })
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeRuntime.onAccentColor(this.accentColor()))
          .backgroundColor(this.accentColor())
          .onClick(() => this.onClose())
      }
      .width('100%')
      .padding({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.SM, bottom: Math.max(this.bottomInset, 12) + 6 })
  }

  @Builder
  statusChip() {
    Row({ space: 5 }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.statusColor())
      Text(this.statusText())
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.statusColor())
    }
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .borderRadius(10)
    .backgroundColor(DialogStyle.tint(this.statusColor(), this.darkMode))
  }

  @Builder
  addressCard() {
    Row({ space: 16 }) {
      Stack() {
        if (this.status === 'running' && this.qrAddress) {
          QRCode(this.qrAddress)
            .width(112)
            .height(112)
            .color('#1E2227')
            .backgroundColor('#FFFFFF')
            .accessibilityText('传书地址二维码')
        } else {
          Text(this.status === 'starting' ? '正在开启…' : '没有地址')
            .fontSize(AppFontSize.CAPTION)
            .fontColor('#6A6E75')
        }
      }
      .width(128)
      .height(128)
      .padding(8)
      .borderRadius(14)
      .backgroundColor('#FFFFFF')
      .shadow({ radius: 12, color: '#14000000', offsetY: 4 })

      Column() {
        Text('电脑浏览器地址栏输入')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subColor())
        Text(this.address ? this.address.replace('http://', '') : '—')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .fontFeature('"tnum" on')
          .margin({ top: 4 })
          .maxLines(2)
          .wordBreak(WordBreak.BREAK_ALL)
        Row({ space: 8 }) {
          Text('配对码')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subColor())
          Text(this.pairCode || '----')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(5)
            .fontColor(this.accentColor())
            .fontFeature('"tnum" on')
        }
        .margin({ top: 10 })
        .alignItems(VerticalAlign.Bottom)
        .accessibilityGroup(true)
        .accessibilityText(`配对码 ${this.pairCode.split('').join(' ')}`)
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.square_filled_on_square'))
              .fontSize(14)
              .fontColor([this.accentColor()])
            Text('复制地址')
              .fontSize(13)
              .fontColor(this.accentColor())
          }
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .margin({ top: 10 })
        .backgroundColor(DialogStyle.tint(this.accentColor(), this.darkMode))
        .enabled(this.address.length > 0)
        .opacity(this.address.length > 0 ? 1 : 0.5)
        .onClick(() => this.copyAddress())
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .margin({ top: 14 })
    .padding(12)
    .borderRadius(22)
    .backgroundColor(DialogStyle.tint(this.accentColor(), this.darkMode))
  }

  @Builder
  itemRow(row: WlanTransferRow) {
    Row({ space: 12 }) {
      Column() {
        Text(this.extensionOf(row.name).toUpperCase().substring(0, 4))
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.badgeText(row.name))
      }
      .width(36)
      .height(44)
      .borderRadius(6)
      .justifyContent(FlexAlign.End)
      .padding({ bottom: 5 })
      .linearGradient({ angle: 170, colors: this.badgeColors(row.name) })

      Column() {
        Text(row.name)
          .fontSize(15)
          .fontColor(this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (row.state === 'receiving') {
          Progress({ value: row.received, total: Math.max(1, row.size), type: ProgressType.Linear })
            .width('100%')
            .height(4)
            .margin({ top: 7 })
            .color(this.accentColor())
            .backgroundColor(DialogStyle.tint(this.accentColor(), this.darkMode))
            .style({ strokeWidth: 4, enableSmoothEffect: true })
        }
        Text(this.rowStateText(row))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.rowStateColor(row))
          .fontFeature('"tnum" on')
          .margin({ top: row.state === 'receiving' ? 5 : 4 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (row.state === 'imported' && row.bookUrl && !this.busy) {
        Button('打开')
          .height(32)
          .padding({ left: 14, right: 14 })
          .fontSize(13)
          .fontColor(this.accentColor())
          .backgroundColor(DialogStyle.tint(this.accentColor(), this.darkMode))
          .onClick(() => this.onOpenBook(row.bookUrl))
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  copyAddress(): void {
    if (!this.address) return;
    pasteboard.getSystemPasteboard()
      .setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.address))
      .then(() => HdsFeedback.showToast('已复制地址'))
      .catch(() => HdsFeedback.showToast('复制失败'));
  }

  hintText(): string {
    if (this.status === 'noNetwork') return '手机没有连上 WLAN。连上后这里会自动出现地址。';
    if (this.status === 'failed') return '端口被占用，开启失败。关掉面板过一会儿再试。';
    return '平板、手机扫码即可打开上传页；电脑手输地址需要配对码。';
  }

  statusText(): string {
    if (this.status === 'running') return '已开启';
    if (this.status === 'starting') return '正在开启';
    if (this.status === 'noNetwork') return '未连接 WLAN';
    if (this.status === 'failed') return '开启失败';
    return '已关闭';
  }

  statusColor(): string {
    if (this.status === 'running') return ThemeRuntime.successColor(this.darkMode);
    if (this.status === 'starting') return this.subColor();
    return ThemeRuntime.warningColor(this.darkMode);
  }

  summaryText(): string {
    const imported = this.rows.filter((row: WlanTransferRow): boolean => row.state === 'imported').length;
    const duplicate = this.rows.filter((row: WlanTransferRow): boolean => row.state === 'duplicate').length;
    const failed = this.rows.filter((row: WlanTransferRow): boolean => row.state === 'failed').length;
    const parts: string[] = [];
    if (imported > 0) parts.push(`${imported} 本已入架`);
    if (duplicate > 0) parts.push(`${duplicate} 本重复`);
    if (failed > 0) parts.push(`${failed} 个失败`);
    return parts.join(' · ');
  }

  rowStateText(row: WlanTransferRow): string {
    if (row.state === 'receiving') {
      const seconds = (Date.now() - row.startedAt) / 1000;
      const speed = seconds > 0.3 ? row.received / seconds : 0;
      const speedText = speed > 0 ? ` · ${this.sizeText(speed)}/s` : '';
      return `正在接收 · ${this.sizeText(row.received)} / ${this.sizeText(row.size)}${speedText}`;
    }
    if (row.state === 'importing') return '正在导入…';
    return row.message;
  }

  rowStateColor(row: WlanTransferRow): string {
    if (row.state === 'imported') return ThemeRuntime.successColor(this.darkMode);
    if (row.state === 'importing') return this.accentColor();
    if (row.state === 'failed') return ThemeRuntime.warningColor(this.darkMode);
    return this.subColor();
  }

  sizeText(bytes: number): string {
    if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
    const mb = bytes / (1024 * 1024);
    return `${mb < 10 ? mb.toFixed(1) : Math.round(mb)} MB`;
  }

  extensionOf(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
  }

  badgeColors(name: string): Array<[ResourceColor, number]> {
    const ext = this.extensionOf(name);
    if (ext === 'epub' || ext === 'fb2' || ext === 'fbz') return [['#ECE6F2', 0], ['#DBD0E8', 1]];
    if (ext === 'mobi' || ext === 'azw3' || ext === 'azw') return [['#EEF0E6', 0], ['#DDE2CC', 1]];
    if (ext === 'pdf' || ext === 'cbz' || ext === 'zip') return [['#F4E6E4', 0], ['#EAD0CB', 1]];
    return [['#E9EEF4', 0], ['#D7E0EA', 1]];
  }

  badgeText(name: string): string {
    const ext = this.extensionOf(name);
    if (ext === 'epub' || ext === 'fb2' || ext === 'fbz') return '#5D4A7C';
    if (ext === 'mobi' || ext === 'azw3' || ext === 'azw') return '#5A6A2E';
    if (ext === 'pdf' || ext === 'cbz' || ext === 'zip') return '#8A3A2E';
    return '#2E5A88';
  }

  textColor(): string {
    return ThemeRuntime.primaryTextColor(this.darkMode);
  }

  subColor(): string {
    return ThemeRuntime.subTextColor(this.darkMode);
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.darkMode);
  }
}
