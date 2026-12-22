import { common } from '@kit.AbilityKit';
import { LocalBookService } from '../core/book/LocalBookService';
import { router, promptAction } from '@kit.ArkUI';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import { PageScaffold } from '../components/common/PageScaffold';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { CloudFileClient } from '../account/CloudFileClient';
import { CloudAutoSync } from '../account/CloudAutoSync';
import { CloudThemeSync } from '../account/CloudThemeSync';
import { CloudOrnamentSync } from '../account/CloudOrnamentSync';
import { AppThemeSettingsStore } from '../utils/AppThemeSettingsStore';
import { CustomThemeSchemeStore } from '../utils/CustomThemeSchemeStore';
import { CloudFontImport } from '../account/CloudFontImport';
import { CloudFileItem, CloudFileSummary, CloudUploadTask } from '../account/CloudFileModels';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ListDissolve } from '../utils/ListDissolve';
import { DeleteParticleBurst, DeleteParticleLayer } from '../components/common/DeleteParticles';
import { syncSystemBars } from '../utils/SystemBars';
import { AppDatabase } from '../model/data/AppDatabase';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { MembershipIcons } from '../account/MembershipIcons';
import { selectDocuments } from '../platform/Files';
import { ThemedDialog } from '../utils/ThemedDialog';

class LocalCloudFile {
  name: string = '';
  path: string = '';
  kind: string = '';
}
class LocalCloudFont { filePath: string = ''; sourceName: string = ''; }
class LocalCloudFonts { fonts: LocalCloudFont[] = []; }

@Entry
@Component
struct CloudFilesPage {
  @StorageLink('appDarkMode') dark: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @State summary: CloudFileSummary = new CloudFileSummary();
  @State summaryLoaded: boolean = false;
  @State files: CloudFileItem[] = [];
  /** 正在消散的云文件 id，见 ListDissolve。 */
  @State dissolvingIds: string[] = [];
  @State deleteParticleBursts: DeleteParticleBurst[] = [];
  @State nextCursor: string = '';
  @State busy: boolean = false;
  @State progress: string = '';
  @State error: string = '';
  @State pendingName: string = '';
  @State localFiles: LocalCloudFile[] = [];
  @State localShown: number = 30;
  /** 自定义主题的云端文件（主题包与方案图片），合成一行显示。 */
  @State themeFiles: CloudFileItem[] = [];
  @State themeCount: number = 0;
  /** 书柜摆件的云端文件（一件一个），也合成一行显示。 */
  @State ornamentFiles: CloudFileItem[] = [];
  /** 本机隐私书架里的书对应的云文件 id：列表里书名打成圆点，见 privateDisplayName。 */
  @State privateFileIds: string[] = [];
  /** 隐私书的云文件编号与文件指纹（只在本机，别的设备照常显示书名）。 */
  private privateKeys: Set<string> = new Set<string>();
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  aboutToAppear(): void {
    syncSystemBars(this.context, this.dark, ThemeRuntime.pageColor(this.dark)); this.refresh();
  }
  aboutToDisappear(): void { CloudFileClient.pause(); }
  build() {
    Stack() {
      Column() {
        PageScaffold({ title: '我的云空间', content: () => { this.content() } })
      }.width('100%').height('100%').backgroundColor(ThemeRuntime.pageColor(this.dark))

      if (this.deleteParticleBursts.length > 0) {
        DeleteParticleLayer({ bursts: this.deleteParticleBursts })
      }
    }
    .id('cloud_files_root')
    .width('100%')
    .height('100%')
  }

  @Builder
  content() {
    Column({ space: AppSpacing.LG }) {
      this.usageCard()
      if (this.error) {
        Text(this.error)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.dangerColor(this.dark))
          .width('100%')
          .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
      }
      if (this.busy) {
        this.transferCard()
      } else {
        this.uploadCard()
        if (this.pendingName) {
          this.pendingCard()
        }
      }
      Row() {
        Text('云端文件')
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .layoutWeight(1)
        Text('刷新')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.dark))
          .enabled(!this.busy)
          .onClick(() => { this.refresh() })
      }
      .width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
      if (this.themeFiles.length > 0) {
        this.themeRow()
      }
      if (this.ornamentFiles.length > 0) {
        this.ornamentRow()
      }
      if (this.summary.configured && this.files.length === 0 && this.themeFiles.length === 0 &&
        this.ornamentFiles.length === 0) {
        Text('云端还没有文件')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding(AppSpacing.XXL)
      }
      ForEach(this.files, (file: CloudFileItem) => {
        this.fileRow(file)
      }, (file: CloudFileItem) => file.id + file.state)
      if (this.nextCursor) {
        Text('加载更多')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.dark))
          .enabled(!this.busy)
          .padding(AppSpacing.LG)
          .onClick(() => { this.more() })
      }
      Text('此处管理书籍、字体、自定义主题和书柜摆件文件。同步配置通过数据同步自动保存，无需在这里上传；其占用计入共用的 1GB 空间。每个北京时间自然月有 1GB 文件下载额度，每月1日零点重置，未用不结转。短时重试复用下载授权，过期后重新下载会再次计量。上传中和待清理的文件仍占用空间。')
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontColor(ThemeRuntime.subTextColor(this.dark))
        .padding({ left: AppSpacing.XS, right: AppSpacing.XS })
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: 14 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  usageCard() {
    Column({ space: AppSpacing.LG }) {
      Row({ space: AppSpacing.LG }) {
        Image(MembershipIcons.forSku('SUPER_LIFETIME'))
          .width(44)
          .height(44)
          .objectFit(ImageFit.Contain)
        Column({ space: AppSpacing.XXS }) {
          Text(!this.summaryLoaded ? '正在读取云空间' : this.summary.configured ? '终身超级会员云空间' : '云空间服务尚未启用')
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Bold)
            .fontColor(MembershipIcons.cardTextColor(this.dark))
          Text(this.summary.eligible ? '书籍 · 字体 · 自定义主题 · 书柜摆件' : '需要有效的终身超级会员')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(MembershipIcons.cardSubTextColor(this.dark))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      this.meter(false)
      this.meter(true)
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .linearGradient({ angle: 135, colors: MembershipIcons.cardGradient('SUPER_LIFETIME', this.dark) })
  }

  @Builder
  meter(download: boolean) {
    Column({ space: AppSpacing.XS }) {
      Row() {
        Text(download ? '本月下载额度' : '存储空间')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardSubTextColor(this.dark))
          .layoutWeight(1)
        // Read @State inside the builder's update callbacks, not from captured initial numbers.
        Text(this.summaryLoaded ? `${this.formatBytes(download ? this.summary.downloadBytes : this.summary.usedBytes)} / ` +
          `${this.formatBytes(download ? this.summary.downloadQuotaBytes : this.summary.quotaBytes)}` : '暂未获取')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardTextColor(this.dark))
      }
      .width('100%')
      if (download && this.summaryLoaded && this.summary.cycleEndsAt) {
        Text(`${this.formatDate(this.summary.cycleEndsAt)} 00:00 重置（北京时间）`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(MembershipIcons.cardSubTextColor(this.dark))
      }
      Progress({ value: this.summaryLoaded ? Math.min(download ? this.summary.downloadBytes : this.summary.usedBytes,
        download ? this.summary.downloadQuotaBytes : this.summary.quotaBytes) : 0,
        total: Math.max(1, download ? this.summary.downloadQuotaBytes : this.summary.quotaBytes), type: ProgressType.Linear })
        .width('100%')
        .height(6)
        .color(MembershipIcons.accent('SUPER_LIFETIME', this.dark))
        .backgroundColor(this.dark ? '#33FFFFFF' : '#66FFFFFF')
    }
    .width('100%')
  }

  @Builder
  uploadCard() {
    Column({ space: AppSpacing.LG }) {
      Text('上传到云空间')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark))
        .width('100%')
      Row({ space: AppSpacing.MD }) {
        this.uploadTile($r('sys.symbol.book'), '书籍', 'BOOK')
        this.uploadTile($r('sys.symbol.textformat'), '字体', 'FONT')
      }
      .width('100%')
      Row() {
        Text('从本机书架与字体中选择')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .layoutWeight(1)
        SymbolGlyph(this.localFiles.length > 0 ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(16)
          .fontColor([ThemeRuntime.subTextColor(this.dark)])
      }
      .width('100%')
      .opacity(this.summary.eligible ? 1 : 0.5)
      .onClick(() => {
        if (!this.summary.eligible) return;
        if (this.localFiles.length > 0) {
          this.localFiles = [];
        } else {
          this.loadLocal();
        }
      })
      ForEach(this.localFiles.slice(0, this.localShown), (file: LocalCloudFile) => {
        Row({ space: AppSpacing.MD }) {
          Text(this.kind(file.kind))
            .fontSize(AppFontSize.MICRO)
            .fontColor(ThemeRuntime.accentColor(this.dark))
            .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: 2, bottom: 2 })
            .borderRadius(ThemeRuntime.smallRadius())
            .backgroundColor(ThemeRuntime.inputColor(this.dark))
          Text(file.name)
            .fontSize(AppFontSize.BODY)
            .fontColor(ThemeRuntime.primaryTextColor(this.dark))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text('上传')
            .fontSize(AppFontSize.BODY)
            .fontColor(ThemeRuntime.accentColor(this.dark))
            .onClick(() => { this.uploadLocal(file) })
        }
        .width('100%')
      }, (file: LocalCloudFile) => file.kind + file.path)
      if (this.localShown < this.localFiles.length) {
        Text('显示更多')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.dark))
          .onClick(() => { this.localShown += 30; })
      }
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  @Builder
  uploadTile(icon: Resource, title: string, kind: string) {
    Column({ space: AppSpacing.SM }) {
      SymbolGlyph(icon)
        .fontSize(24)
        .fontColor([ThemeRuntime.accentColor(this.dark)])
      Text(title)
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark))
    }
    .layoutWeight(1)
    .padding({ top: AppSpacing.LG, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(ThemeRuntime.inputColor(this.dark))
    .opacity(this.summary.eligible ? 1 : 0.5)
    .onClick(() => {
      if (this.summary.eligible) this.pick(kind);
    })
  }

  @Builder
  transferCard() {
    Row({ space: AppSpacing.LG }) {
      LoadingProgress()
        .width(24)
        .height(24)
        .color(ThemeRuntime.accentColor(this.dark))
      Text(this.progress || '正在准备传输…')
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark))
        .layoutWeight(1)
      Text('暂停')
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.accentColor(this.dark))
        .onClick(() => { CloudFileClient.pause(); })
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  @Builder
  pendingCard() {
    Column({ space: AppSpacing.MD }) {
      Text(`未完成的上传：${this.pendingName}`)
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark))
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: AppSpacing.MD }) {
        Button('继续上传')
          .layoutWeight(1)
          .height(38)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.onFillColor(ThemeRuntime.accentColor(this.dark)))
          .backgroundColor(ThemeRuntime.accentColor(this.dark))
          .enabled(this.summary.eligible)
          .onClick(() => { this.resume() })
        Button('取消任务')
          .layoutWeight(1)
          .height(38)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
          .backgroundColor(ThemeRuntime.inputColor(this.dark))
          .onClick(() => { this.cancelUpload() })
      }
      .width('100%')
    }
    .width('100%')
    .padding(AppSpacing.XL)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  @Builder
  fileRow(file: CloudFileItem) {
    Row({ space: AppSpacing.LG }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(file.kind === 'BOOK' ? $r('sys.symbol.book') :
          (file.kind === 'FONT' ? $r('sys.symbol.textformat') : $r('sys.symbol.externaldrive')))
          .fontSize(22)
          .fontColor([ThemeRuntime.accentColor(this.dark)])
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(ThemeRuntime.inputColor(this.dark))
      Column({ space: AppSpacing.XXS }) {
        Text(this.fileDisplayName(file))
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.privateFileIds.includes(file.id) ? ThemeRuntime.subTextColor(this.dark) :
            ThemeRuntime.primaryTextColor(this.dark))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${this.kind(file.kind)} · ${this.formatBytes(file.bytes)} · ${this.status(file.state)}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.download'))
        .fontSize(20)
        .fontColor([ThemeRuntime.accentColor(this.dark)])
        .opacity(!this.busy && this.summary.eligible && file.state === 'READY' ? 1 : 0.35)
        .accessibilityText('下载并导入')
        .onClick(() => {
          if (!this.busy && this.summary.eligible && file.state === 'READY') this.download(file);
        })
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(20)
        .fontColor([ThemeRuntime.subTextColor(this.dark)])
        .opacity(!this.busy && file.state !== 'DELETING' ? 1 : 0.35)
        .accessibilityText('删除云端副本')
        .onClick(() => {
          if (!this.busy && file.state !== 'DELETING') this.remove(file);
        })
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
    .opacity(ListDissolve.opacity(this.isFileDissolving(file)))
    .scale(ListDissolve.scale(this.isFileDissolving(file)))
    .blur(ListDissolve.blur(this.isFileDissolving(file)))
    .hitTestBehavior(this.isFileDissolving(file) ? HitTestMode.None : HitTestMode.Default)
    .id(this.fileCardElementId(file.id))
  }

  @Builder
  themeRow() {
    Row({ space: AppSpacing.LG }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.paintpalette'))
          .fontSize(22)
          .fontColor([ThemeRuntime.accentColor(this.dark)])
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(ThemeRuntime.inputColor(this.dark))
      Column({ space: AppSpacing.XXS }) {
        Text('自定义主题')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
        Text(`${this.themeCount} 套 · ${this.formatBytes(this.themeBytes())}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(20)
        .fontColor([ThemeRuntime.subTextColor(this.dark)])
        .opacity(!this.busy ? 1 : 0.35)
        .accessibilityText('删除自定义主题的云端副本')
        .onClick(() => {
          if (!this.busy) this.removeThemes();
        })
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  @Builder
  ornamentRow() {
    Row({ space: AppSpacing.LG }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.alarm'))
          .fontSize(22)
          .fontColor([ThemeRuntime.accentColor(this.dark)])
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(ThemeRuntime.inputColor(this.dark))
      Column({ space: AppSpacing.XXS }) {
        Text('书柜摆件')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
        Text(`${this.ornamentCount()} 件 · ${this.formatBytes(this.ornamentBytes())}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(20)
        .fontColor([ThemeRuntime.subTextColor(this.dark)])
        .opacity(!this.busy ? 1 : 0.35)
        .accessibilityText('删除书柜摆件的云端副本')
        .onClick(() => {
          if (!this.busy) this.removeOrnaments();
        })
    }
    .width('100%')
    .padding({ left: AppSpacing.LG, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  /** 同一件重新上传过时云端可能暂时有两份，按摆件算件数。 */
  ornamentCount(): number {
    return new Set<string>(this.ornamentFiles.map((file: CloudFileItem): string => file.meta?.ornamentId || file.id)).size;
  }

  ornamentBytes(): number {
    let total = 0;
    for (const file of this.ornamentFiles) total += file.bytes;
    return total;
  }

  async removeOrnaments(): Promise<void> {
    const answer = await ThemedDialog.showDialog(this.getUIContext(), { title: '删除云端的书柜摆件',
      message: '只删除书柜摆件的云端副本，各设备上的摆件保留；之后改动摆件时会重新上传。',
      buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.dark) }, { text: '删除', color: ThemeRuntime.accentColor(this.dark) }] });
    if (answer.index !== 1) return;
    this.busy = true; this.error = ''; this.progress = '正在删除书柜摆件的云端副本…';
    try {
      for (const file of this.ornamentFiles) await CloudFileClient.remove(file.id);
      HdsFeedback.showToast('已删除书柜摆件的云端副本');
    } catch (error) { this.error = (error as Error).message; }
    finally { this.busy = false; await this.refresh(true); }
  }

  themeBytes(): number {
    let total = 0;
    for (const file of this.themeFiles) total += file.bytes;
    return total;
  }

  /** 读全部云端文件里的自定义主题；按本机方案折算套数，本机没有的主题包各算一套。 */
  async loadThemeFiles(all: CloudFileItem[]): Promise<void> {
    const files = all.filter((file: CloudFileItem) =>
      file.kind === CloudThemeSync.KIND && file.state !== 'DELETING');
    const keys = new Set<string>(files.map((file: CloudFileItem) => CloudThemeSync.themeKey(file.meta)));
    let count = 0;
    const counted = new Set<string>();
    try {
      const settings = await AppThemeSettingsStore.load(this.context);
      for (const scheme of await CustomThemeSchemeStore.load(this.context, settings)) {
        const own = [`scheme:${scheme.id}`].concat(CloudThemeSync.schemePackageIds(scheme).map((id: string) => `pack:${id}`));
        if (!own.some((key: string) => keys.has(key))) continue;
        count++;
        for (const key of own) counted.add(key);
      }
    } catch (e) {
      console.warn('[CloudFiles] read schemes failed:', (e as Error).message);
    }
    keys.forEach((key: string) => {
      if (key.startsWith('pack:') && !counted.has(key)) count++;
    });
    this.themeFiles = files;
    this.themeCount = count;
  }

  async removeThemes(): Promise<void> {
    const answer = await ThemedDialog.showDialog(this.getUIContext(), { title: '删除云端的自定义主题',
      message: '只删除自定义主题的云端副本，各设备上的主题保留；之后改动主题时会重新上传。',
      buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.dark) }, { text: '删除', color: ThemeRuntime.accentColor(this.dark) }] });
    if (answer.index !== 1) return;
    this.busy = true; this.error = ''; this.progress = '正在删除自定义主题的云端副本…';
    try {
      for (const file of this.themeFiles) await CloudFileClient.remove(file.id);
      HdsFeedback.showToast('已删除自定义主题的云端副本');
    } catch (error) { this.error = (error as Error).message; }
    finally { this.busy = false; await this.refresh(true); }
  }

  fileCardElementId(id: string): string {
    return `cloud_file_card_${encodeURIComponent(id)}`;
  }

  isFileDissolving(file: CloudFileItem): boolean {
    return this.dissolvingIds.length > 0 && this.dissolvingIds.indexOf(file.id) >= 0;
  }

  formatDate(value: number): string {
    const date = new Date(value + 8 * 60 * 60 * 1000);
    return `${date.getUTCMonth() + 1}月${date.getUTCDate()}日`;
  }

  formatBytes(bytes: number): string {
    if (bytes >= 1073741824) return `${(bytes / 1073741824).toFixed(bytes % 1073741824 === 0 ? 0 : 2)} GB`;
    return bytes < 1048576 ? `${(bytes / 1024).toFixed(1)} KB` : `${(bytes / 1048576).toFixed(1)} MB`;
  }
  /** 收集本机隐私书的云文件编号与指纹；隐私标记不跨设备，所以只遮这台设备上的显示。 */
  async loadPrivateKeys(): Promise<void> {
    const db = AppDatabase.getInstance();
    await db.initWithContext(this.context);
    const keys = new Set<string>();
    for (const book of await db.getAllBooks()) {
      if (!book.isPrivate) continue;
      const values = [book.getVariable(CloudAutoSync.CLOUD_FILE_ID_KEY),
        book.getVariable(LocalBookService.LOCAL_CONTENT_HASH_KEY), book.getVariable('cloudManifestHash')];
      for (const value of values) {
        if (value) keys.add(value);
      }
    }
    this.privateKeys = keys;
  }
  isPrivateKey(value: string | undefined): boolean { return !!value && this.privateKeys.has(value); }
  /** 与 CloudAutoSync.findLocalBook 的前三种对应方式一致：云文件编号、内容指纹、分块指纹。 */
  privateIdsOf(files: CloudFileItem[]): string[] {
    if (this.privateKeys.size === 0) return [];
    return files.filter((file: CloudFileItem) => file.kind === 'BOOK' && (this.isPrivateKey(file.id) ||
      this.isPrivateKey(file.meta?.contentHash) || this.isPrivateKey(file.manifestHash)))
      .map((file: CloudFileItem) => file.id);
  }
  maskedName(name: string, format: string | undefined): string {
    const ext = (format || LocalBookService.extensionOf(name) || '').toLowerCase();
    return ext ? `••••••••.${ext}` : '••••••••';
  }
  fileDisplayName(file: CloudFileItem): string {
    return this.privateFileIds.includes(file.id) ? this.maskedName(file.name, file.meta?.format) : file.name;
  }
  kind(value: string): string { return value === 'BOOK' ? '书籍' : value === 'FONT' ? '字体' : '配置'; }
  status(value: string): string { return value === 'READY' ? '已同步' : value === 'DELETING' ? '清理中' : '上传中'; }
  async refresh(preserveError: boolean = false): Promise<void> {
    if (this.busy) return;
    if (!preserveError) this.error = '';
    // A rate-limited summary must not hide the locally persisted resumable task.
    try {
      await this.loadPrivateKeys();
    } catch (error) { console.warn('[CloudFiles] load private books failed:', (error as Error).message); }
    try {
      const pending = await CloudFileClient.pending(this.context);
      this.pendingName = !pending ? '' : this.isPrivateKey(pending.meta?.contentHash) ?
        this.maskedName(pending.name, pending.meta?.format) : pending.name;
    } catch (error) { if (!this.error) this.error = (error as Error).message; }
    try {
      this.summary = await CloudFileClient.summary();
      this.summaryLoaded = true;
      if (this.summary.configured) {
        const list = await CloudFileClient.list();
        this.files = list.files.filter((file: CloudFileItem) => file.kind === 'BOOK' || file.kind === 'FONT');
        this.privateFileIds = this.privateIdsOf(this.files);
        this.nextCursor = list.nextCursor;
        await CloudFontImport.saveNames(this.context, this.context.filesDir, list.files);
        const all = await CloudFileClient.listAll();
        await this.loadThemeFiles(all);
        this.ornamentFiles = all.filter((file: CloudFileItem): boolean =>
          file.kind === CloudOrnamentSync.KIND && file.state !== 'DELETING');
        CloudAutoSync.schedule(this.context);
      }
    } catch (error) { if (!this.error) this.error = (error as Error).message; }
  }
  async more(): Promise<void> {
    try {
      const list = await CloudFileClient.list(this.nextCursor);
      const added = list.files.filter((file: CloudFileItem) => file.kind === 'BOOK' || file.kind === 'FONT');
      this.files = this.files.concat(added);
      this.privateFileIds = this.privateFileIds.concat(this.privateIdsOf(added));
      this.nextCursor = list.nextCursor;
      await CloudFontImport.saveNames(this.context, this.context.filesDir, list.files);
    }
    catch (error) { this.error = (error as Error).message; }
  }
  async pick(kind: string): Promise<void> {
    if (kind !== 'BOOK' && kind !== 'FONT') return;
    try {
      const options = new picker.DocumentSelectOptions(); options.maxSelectNumber = 1;
      options.fileSuffixFilters = kind === 'BOOK' ? ['书籍|.txt,.epub,.mobi,.azw3,.azw,.fb2,.fbz,.pdf,.cbz'] : ['字体|.ttf,.otf,.ttc'];
      const picked = await selectDocuments(this.context, options);
      if (!picked.length) return;
      const name = decodeURIComponent(picked[0].split('/').pop() || '云文件').replace(/[\\/\x00-\x1f]/g, '_');
      await CloudFileClient.stage(this.context, picked[0], name, kind);
      await this.resume();
    } catch (error) { this.error = (error as Error).message; }
  }
  async loadLocal(): Promise<void> {
    try {
      const db = AppDatabase.getInstance(); await db.initWithContext(this.context);
      const result: LocalCloudFile[] = [];
      for (const book of await db.getAllBooks()) {
        // 隐私书架的书不列出（自动同步也不传它们），免得在这页露出书名。
        if (book.isPrivate) continue;
        const path = book.getVariable('localFilePath');
        if (!path || !fs.accessSync(path)) continue;
        const item = new LocalCloudFile(); item.path = path; item.kind = 'BOOK';
        const format = LocalBookService.formatOf(book)
          .toLowerCase();
        item.name = `${book.name}.${format}`; result.push(item);
      }
      const fontsRaw = AppStorage.get<string>('readerCustomFontsRaw') || '';
      if (fontsRaw) {
        const parsed = JSON.parse(fontsRaw) as LocalCloudFonts | LocalCloudFont[];
        const fonts = Array.isArray(parsed) ? parsed as LocalCloudFont[] : (parsed as LocalCloudFonts).fonts;
        for (const font of fonts || []) {
          if (!font.filePath || !fs.accessSync(font.filePath)) continue;
          const item = new LocalCloudFile(); item.path = font.filePath; item.kind = 'FONT';
          item.name = CloudFontImport.uploadName(font.sourceName, font.filePath); result.push(item);
        }
      }
      this.localFiles = result; this.localShown = 30;
      if (!result.length) HdsFeedback.showToast('本机暂无可上传的内容');
    } catch (error) { this.error = (error as Error).message; }
  }
  async uploadLocal(item: LocalCloudFile): Promise<void> {
    if (item.kind !== 'BOOK' && item.kind !== 'FONT') return;
    try {
      await CloudFileClient.stage(this.context, item.path, item.name.replace(/[\\/\x00-\x1f]/g, '_').slice(0, 200), item.kind);
      await this.resume();
    } catch (error) { this.error = (error as Error).message; }
  }
  async resume(): Promise<void> {
    this.busy = true; this.error = '';
    try {
      await CloudFileClient.upload(this.context,
        (done: number, total: number) => { this.progress = `上传 ${Math.floor(done * 100 / total)}%`; },
        (seconds: number) => { this.progress = `请求繁忙，${seconds} 秒后自动继续上传`; },
        async (task: CloudUploadTask) => {
          if (task.auto) return;
          this.progress = task.kind === 'BOOK' ? '上传完成，正在加入本地书架…' : '上传完成，正在加入本机字体库…';
          const file = new CloudFileItem();
          file.id = task.fileId; file.name = task.name; file.kind = task.kind; file.bytes = task.bytes;
          file.state = 'READY'; file.manifestHash = task.manifestHash; file.meta = task.meta;
          try {
            if (task.kind === 'BOOK') {
              await CloudAutoSync.importBookFile(this.context, file, task.path);
              HdsFeedback.showToast('已上传并加入本地书架');
            } else {
              await CloudAutoSync.importFontFile(this.context, file, task.path);
              HdsFeedback.showToast('已上传并加入本机字体库');
            }
          } catch (error) {
            throw new Error(`云端上传已完成，本机导入失败，可点击继续重试：${(error as Error).message}`);
          }
        });
      this.progress = '上传完成';
      CloudAutoSync.schedule(this.context);
    } catch (error) { this.error = (error as Error).message; }
    finally { this.busy = false; await this.refresh(true); }
  }
  async cancelUpload(): Promise<void> {
    try { await CloudFileClient.cancelUpload(this.context); await this.refresh(); }
    catch (error) { this.error = (error as Error).message; }
  }
  async download(file: CloudFileItem): Promise<void> {
    if (file.kind !== 'BOOK' && file.kind !== 'FONT') return;
    this.busy = true; this.error = '';
    try {
      const path = await CloudFileClient.download(this.context, file,
        (done: number, total: number) => { this.progress = `下载 ${Math.floor(done * 100 / total)}%`; },
        (seconds: number) => { this.progress = `请求繁忙，${seconds} 秒后自动继续下载`; });
      if (file.kind === 'BOOK') {
        await CloudAutoSync.importBookFile(this.context, file, path);
        AppStorage.setOrCreate('shelfUpdateTime', Date.now());
        await fs.unlink(path); HdsFeedback.showToast('已导入书架');
      } else if (file.kind === 'FONT') {
        await CloudAutoSync.importFontFile(this.context, file, path);
        await fs.unlink(path);
        router.pushUrl({ url: 'pages/CustomFontManager' });
      }
      this.progress = '下载完成';
    } catch (error) { this.error = (error as Error).message; }
    finally { this.busy = false; await this.refresh(true); }
  }
  async remove(file: CloudFileItem): Promise<void> {
    const name = this.fileDisplayName(file);
    const answer = await ThemedDialog.showDialog(this.getUIContext(), { title: '删除云文件', message: file.kind === 'SOURCE' ? `删除“${name}”的云端副本？已下载到本机的文件会保留。` :
        `只删除“${name}”的云端副本，各设备已下载的文件保留，之后不再自动同步它。想在所有设备移除，请在书架或字体管理里删除。`,
      buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.dark) }, { text: '删除', color: ThemeRuntime.accentColor(this.dark) }] });
    if (answer.index !== 1) return;
    try {
      await CloudFileClient.remove(file.id);
      // 从确认框里删除：等它退场后消散，播完先在本地拿掉并补位，再刷新云端列表。
      const ids = [file.id];
      await ListDissolve.fadeOut(this.getUIContext(), ids, (id: string) => {
        this.dissolvingIds = [...this.dissolvingIds, id];
      }, ListDissolve.particles('cloud_files_root',
        [ThemeRuntime.accentColor(this.dark), ThemeRuntime.primaryTextColor(this.dark), ThemeRuntime.subTextColor(this.dark)],
        (id: string): string => this.fileCardElementId(id), (): DeleteParticleBurst[] => this.deleteParticleBursts,
        (bursts: DeleteParticleBurst[]): void => { this.deleteParticleBursts = bursts; }), ListDissolve.AFTER_DIALOG_MS);
      ListDissolve.commit(this.getUIContext(), () => {
        this.files = this.files.filter((item: CloudFileItem) => item.id !== file.id);
      }, () => {
        this.dissolvingIds = ListDissolve.without(this.dissolvingIds, ids);
      });
      await new Promise<void>((resolve: () => void) => { setTimeout(resolve, ListDissolve.CLEAR_DELAY_MS); });
      await this.refresh();
    }
    catch (error) { this.error = (error as Error).message; }
  }
}
