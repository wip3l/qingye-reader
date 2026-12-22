import { picker } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { promptAction, router } from '@kit.ArkUI';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import {
  AppDataBackupImportSession,
  AppDataBackupSelection,
  AppDataBackupService
} from '../utils/AppDataBackupService';
import { HdsFeedback } from '../utils/HdsFeedback';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { copyFile, saveDocuments, selectDocuments } from '../platform/Files';
import { PlatformInfo } from '../platform/PlatformInfo';
import { DialogStyle } from '../theme/DialogStyle';
import { ThemedDialog } from '../utils/ThemedDialog';

@Entry
@Component
struct DataBackupPage {
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';

  @State exportSources: boolean = true;
  @State exportBookshelf: boolean = true;
  @State exportProgress: boolean = true;
  @State exportBookmarks: boolean = true;
  @State exportLocalBooks: boolean = true;
  @State exportSettings: boolean = true;
  @State exportSearchHistory: boolean = false;
  @State exportSummary: string = '';
  @State exportSkippedBooks: string[] = [];
  @State importSources: boolean = false;
  @State importBookshelf: boolean = false;
  @State importProgress: boolean = false;
  @State importBookmarks: boolean = false;
  @State importLocalBooks: boolean = false;
  @State importSettings: boolean = false;
  @State importSearchHistory: boolean = false;
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @State importReady: boolean = false;
  @State importDescription: string = '请先选择备份文件';
  @State mode: string = 'export';
  @State androidImport: boolean = false;
  @State @Watch('syncBusyDialog') busy: boolean = false;
  @State busyText: string = '';
  @State busyProgress: number = 0;
  /** 进度条下方左侧的计数（如“12 / 24 本”）和右侧的类别序号（如“第 3 类，共 7 类”）。 */
  @State busyDetail: string = '';
  @State busyStage: string = '';
  private exportPasswordDialogSession: SystemDialogSession = new SystemDialogSession();
  private busyDialogSession: SystemDialogSession = new SystemDialogSession();
  private importPasswordDialogSession: SystemDialogSession = new SystemDialogSession();
  @State @Watch('onSystemDialogFlagChanged') showExportPasswordDialog: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showImportPasswordDialog: boolean = false;
  @State exportPassword: string = '';
  @State exportPasswordConfirm: string = '';
  @State importPassword: string = '';
  @State passwordError: string = '';
  private importSession: AppDataBackupImportSession | null = null;
  private pendingImportUri: string = '';
  private tempCleanupTask: Promise<void> | null = null;

  aboutToAppear(): void {
    this.syncBars();
    const params = this.getUIContext().getRouter().getParams() as Record<string, string>;
    this.mode = params?.['mode'] === 'import' ? 'import' : 'export';
    this.androidImport = this.mode === 'import' &&
      params?.['sourceFormat'] === AppDataBackupService.SOURCE_FORMAT_ANDROID;
    if (this.androidImport) {
      this.importDescription = '请选择安卓版阅读导出的 ZIP 备份文件，可恢复规则、书架、阅读进度和阅读时长记录。';
      if (!this.webParseEnabled) {
        // 这份备份的主要内容是书源和在线书，入口只在网页解析开启后出现；被别处带到这里时直接退回。
        HdsFeedback.showToast('请先在“我的 › 在线阅读”里开启网页解析');
        this.getUIContext().getRouter().back();
      }
    }
    this.tempCleanupTask = AppDataBackupService.cleanupStaleTempFiles(getContext(this)).catch((error: Error) => {
      console.warn('清理遗留备份临时文件失败:', error);
    });
  }

  onPageShow(): void {
    this.syncBars();
  }

  onBackPress(): boolean {
    return this.busy;
  }

  aboutToDisappear(): void {
    const session = this.importSession;
    this.importSession = null;
    AppDataBackupService.discardImport(session);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: this.androidImport ? '导入安卓阅读备份' :
        (this.mode === 'import' ? '数据导入' : '数据导出'), content: () => {
        this.pageContent()
      } })


    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 备份/恢复进度：系统对话框。上面步骤和百分比，中间一根细进度条，下面计数和类别序号。 */
  @Builder
  busyDialogContent() {
    Column() {
      Row({ space: AppSpacing.MD }) {
        Text(this.busyText || '正在处理...')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(`${this.busyProgress}%`)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor())
          .fontFeature('"tnum" on')
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Progress({ value: this.busyProgress, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(6)
        .color(this.accentColor())
        .backgroundColor(this.dividerColor())
        .style({ strokeWidth: 6, strokeRadius: 3, enableScanEffect: this.busyProgress < 100 })
        .margin({ top: AppSpacing.LG })

      if (this.busyDetail || this.busyStage) {
        Row() {
          Text(this.busyDetail)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .fontFeature('"tnum" on')
            .layoutWeight(1)
          Text(this.busyStage)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
        .width('100%')
        .margin({ top: AppSpacing.MD })
      }

      Text('处理期间请勿离开此页')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .opacity(0.8)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: AppSpacing.LG })
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.LG })
  }

  syncBusyDialog(): void {
    this.busyDialogSession.sync(this.getUIContext(), this.busy, (): void => {
      this.busyDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示处理进度弹窗失败:'
    });
  }

  @Builder
  pageContent() {
    Column() {
      if (this.mode === 'export') {
        this.sectionTitle('选择导出内容')
        this.selectionCard(true)
        Text('备份将使用密码和 AES-256-GCM 加密；Cookie、密码、Token、授权信息及登录 Header 不会写入备份。' +
          '离线缓存的正文、漫画原图和有声书音频也不会写入，恢复后需要重新缓存或下载。')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('calc(100% - 32vp)')
          .margin({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD })
        Button('选择保存位置并导出')
          .width('calc(100% - 24vp)')
          .height(46)
          .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.LG })
          .enabled(!this.busy && this.hasExportSelection())
          .opacity(this.hasExportSelection() ? 1 : 0.45)
          .backgroundColor(this.accentColor())
          .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
          .onClick(() => this.requestExport())
        if (this.exportSummary) {
          this.sectionTitle('导出结果')
          Column({ space: AppSpacing.MD }) {
            Text(`已导出加密备份：${this.exportSummary}`)
              .fontSize(AppFontSize.BODY)
              .fontColor(this.primaryTextColor())
              .width('100%')
            if (this.exportSkippedBooks.length > 0) {
              Text(`以下 ${this.exportSkippedBooks.length} 本本地书因原文件缺失或无法访问，未包含原文件和书籍信息：\n` +
                this.exportSkippedBooks.join('\n'))
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
                .width('100%')
            }
          }
          .padding(AppSpacing.LG)
          .width('calc(100% - 24vp)')
          .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
          .borderRadius(ThemeRuntime.cardRadius())
          .backgroundColor(this.cardColor())
        }
      } else {
        this.sectionTitle(this.androidImport ? '选择安卓阅读 ZIP 备份' : '选择备份文件')
        Column() {
          Button(this.importReady ? '重新选择备份文件' : '选择备份文件')
            .width('100%')
            .height(44)
            .backgroundColor(this.softColor())
            .fontColor(this.primaryTextColor())
            .enabled(!this.busy)
            .onClick(() => this.chooseImportFile())

          Text(this.importDescription)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .width('100%')
            .margin({ top: AppSpacing.MD })
        }
        .width('calc(100% - 24vp)')
        .padding(AppSpacing.LG)
        .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
        .borderRadius(ThemeRuntime.cardRadius())
        .backgroundColor(this.cardColor())

        if (this.importReady) {
          this.sectionTitle('选择导入内容')
          this.selectionCard(false)
          Button('导入所选数据')
            .width('calc(100% - 24vp)')
            .height(46)
            .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.LG })
            .enabled(!this.busy && this.hasImportSelection())
            .opacity(this.hasImportSelection() ? 1 : 0.45)
            .backgroundColor(this.accentColor())
            .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
            .onClick(() => this.importData())
        }

        Text('导入采用同类数据合并与覆盖方式，不会先清空整套应用数据。设置和自定义资源导入后建议重新启动应用。')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('calc(100% - 32vp)')
          .margin({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XL })
      }
    }
    .width('100%')
  }

  @Builder
  selectionCard(exporting: boolean) {
    Column() {
      if (this.webParseEnabled) {
        this.selectionRow('书源', '规则、分组、排序和启用状态；不含登录凭据', exporting,
          AppDataBackupService.CATEGORY_SOURCES)
        this.selectionRow('在线书籍', '通过网页解析加入书架的书、标签和单书配置', exporting,
          AppDataBackupService.CATEGORY_BOOKSHELF)
      }
      this.selectionRow('阅读进度与记录',
        this.androidImport ? '当前章节、章内位置、已读状态和阅读时长记录' :
          '当前章节、页码、单书状态和阅读时长记录', exporting,
        AppDataBackupService.CATEGORY_PROGRESS)
      if (!this.androidImport) {
        this.selectionRow('书签与笔记', '书签、划线、笔记、摘录和书籍标记', exporting,
          AppDataBackupService.CATEGORY_BOOKMARKS)
        this.selectionRow('本地图书', 'TXT/EPUB/MOBI/AZW3/FB2/PDF 原文件及本地书籍信息', exporting,
          AppDataBackupService.CATEGORY_LOCAL_BOOKS)
      }
      this.selectionRow(this.androidImport ? 'TTS 与替换规则' : '自定义设置与资源', this.androidImport ?
        'HTTP TTS 配置和正文替换规则' :
        '阅读、主题方案与主题包、字体、封面、书架背景、票夹、朗读、替换规则及 OPDS/WebDAV；不含凭据', exporting,
        AppDataBackupService.CATEGORY_SETTINGS)
      this.selectionRow('搜索历史', '搜索关键词和使用次数', exporting,
        AppDataBackupService.CATEGORY_SEARCH_HISTORY, false)
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  @Builder
  selectionRow(title: string, desc: string, exporting: boolean, category: string, divider: boolean = true) {
    Row() {
      Column() {
        Text(title)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
        Text(desc)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .margin({ top: AppSpacing.XXS })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Checkbox, isOn: this.selectionValue(exporting, category) })
        .selectedColor(ThemeRuntime.buttonColor(this.appDarkMode))
        .enabled(exporting || this.importCategoryAvailable(category))
        .opacity(exporting || this.importCategoryAvailable(category) ? 1 : 0.35)
        .onChange((value: boolean) => this.setSelectionValue(exporting, category, value))
    }
    .width('calc(100% - 28vp)')
    .constraintSize({ minHeight: 68 })
    .padding({ top: AppSpacing.MD, bottom: AppSpacing.MD })
    .margin({ left: 14, right: 14 })
    .border({ width: { bottom: divider ? 0.5 : 0 }, color: this.dividerColor() })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }


  onSystemDialogFlagChanged(): void {
    if (!this.showExportPasswordDialog) this.exportPasswordDialogSession.close(this.getUIContext());
    if (!this.showImportPasswordDialog) this.importPasswordDialogSession.close(this.getUIContext());
  }

  openExportPasswordDialog(): void {
    this.showExportPasswordDialog = true;
    this.exportPasswordDialogSession.open(this.getUIContext(), (): void => {
      this.exportPasswordDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示导出密码弹窗失败:'
    });
  }

  openImportPasswordDialog(): void {
    this.showImportPasswordDialog = true;
    this.importPasswordDialogSession.open(this.getUIContext(), (): void => {
      this.importPasswordDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示导入密码弹窗失败:'
    });
  }

  @Builder
  exportPasswordDialogContent() {
    this.passwordDialogContent(true)
  }

  @Builder
  importPasswordDialogContent() {
    this.passwordDialogContent(false)
  }

  @Builder
  passwordDialogContent(exporting: boolean) {
    Column() {
      Text(exporting ? '设置备份密码' : '输入备份密码')
        .fontSize(AppFontSize.TITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')

      Text(exporting ? '密码至少 8 个字符。密码不会被保存，遗忘后无法恢复此备份。' :
        '该备份已加密，请输入创建备份时设置的密码。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .lineHeight(18)
        .width('100%')
        .margin({ top: AppSpacing.MD, bottom: AppSpacing.LG })

      TextInput({
        text: exporting ? this.exportPassword : this.importPassword,
        placeholder: exporting ? '输入备份密码' : '输入密码'
      })
        .type(InputType.Password)
        .height(44)
        .fontColor(this.primaryTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .onChange((value: string) => {
          if (exporting) this.exportPassword = value;
          else this.importPassword = value;
          this.passwordError = '';
        })

      if (exporting) {
        TextInput({ text: this.exportPasswordConfirm, placeholder: '再次输入密码' })
          .type(InputType.Password)
          .height(44)
          .fontColor(this.primaryTextColor())
          .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
          .margin({ top: AppSpacing.MD })
          .onChange((value: string) => {
            this.exportPasswordConfirm = value;
            this.passwordError = '';
          })
      }

      if (this.passwordError) {
        Text(this.passwordError)
          .fontSize(AppFontSize.CAPTION)
          .fontColor('#E84026')
          .width('100%')
          .margin({ top: AppSpacing.MD })
      }

      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closePasswordDialog(exporting))
        Button(exporting ? '继续导出' : '解密备份')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            if (exporting) this.confirmExportPassword();
            else this.confirmImportPassword();
          })
      }
      .width('100%')
      .margin({ top: AppSpacing.XL })
    }    .padding(AppSpacing.XXL)
  }


  selectionValue(exporting: boolean, category: string): boolean {
    if (category === AppDataBackupService.CATEGORY_SOURCES) return exporting ? this.exportSources : this.importSources;
    if (category === AppDataBackupService.CATEGORY_BOOKSHELF) return exporting ? this.exportBookshelf : this.importBookshelf;
    if (category === AppDataBackupService.CATEGORY_PROGRESS) return exporting ? this.exportProgress : this.importProgress;
    if (category === AppDataBackupService.CATEGORY_BOOKMARKS) return exporting ? this.exportBookmarks : this.importBookmarks;
    if (category === AppDataBackupService.CATEGORY_LOCAL_BOOKS) return exporting ? this.exportLocalBooks : this.importLocalBooks;
    if (category === AppDataBackupService.CATEGORY_SETTINGS) return exporting ? this.exportSettings : this.importSettings;
    return exporting ? this.exportSearchHistory : this.importSearchHistory;
  }

  setSelectionValue(exporting: boolean, category: string, value: boolean): void {
    if (!exporting && !this.importCategoryAvailable(category)) return;
    if (category === AppDataBackupService.CATEGORY_SOURCES) exporting ? this.exportSources = value : this.importSources = value;
    else if (category === AppDataBackupService.CATEGORY_BOOKSHELF) exporting ? this.exportBookshelf = value : this.importBookshelf = value;
    else if (category === AppDataBackupService.CATEGORY_PROGRESS) exporting ? this.exportProgress = value : this.importProgress = value;
    else if (category === AppDataBackupService.CATEGORY_BOOKMARKS) exporting ? this.exportBookmarks = value : this.importBookmarks = value;
    else if (category === AppDataBackupService.CATEGORY_LOCAL_BOOKS) exporting ? this.exportLocalBooks = value : this.importLocalBooks = value;
    else if (category === AppDataBackupService.CATEGORY_SETTINGS) exporting ? this.exportSettings = value : this.importSettings = value;
    else exporting ? this.exportSearchHistory = value : this.importSearchHistory = value;
  }

  selection(exporting: boolean): AppDataBackupSelection {
    const value = new AppDataBackupSelection();
    // 网页解析关闭时书源和在线书既不导出也不导入，备份里带着的这两类直接跳过。
    value.sources = this.webParseEnabled && (exporting ? this.exportSources : this.importSources);
    value.bookshelf = this.webParseEnabled && (exporting ? this.exportBookshelf : this.importBookshelf);
    value.progress = exporting ? this.exportProgress : this.importProgress;
    value.bookmarks = exporting ? this.exportBookmarks : this.importBookmarks;
    value.localBooks = exporting ? this.exportLocalBooks : this.importLocalBooks;
    value.settings = exporting ? this.exportSettings : this.importSettings;
    value.searchHistory = exporting ? this.exportSearchHistory : this.importSearchHistory;
    return value;
  }

  hasExportSelection(): boolean {
    const value = this.selection(true);
    return value.sources || value.bookshelf || value.progress || value.bookmarks || value.localBooks ||
      value.settings || value.searchHistory;
  }

  hasImportSelection(): boolean {
    const value = this.selection(false);
    return value.sources || value.bookshelf || value.progress || value.bookmarks || value.localBooks ||
      value.settings || value.searchHistory;
  }

  importCategoryAvailable(category: string): boolean {
    return !!this.importSession && AppDataBackupService.hasCategory(this.importSession.manifest, category);
  }

  requestExport(): void {
    if (this.busy || !this.hasExportSelection()) return;
    this.exportPassword = '';
    this.exportPasswordConfirm = '';
    this.passwordError = '';
    this.openExportPasswordDialog();
  }

  closePasswordDialog(exporting: boolean): void {
    this.passwordError = '';
    if (exporting) {
      this.exportPassword = '';
      this.exportPasswordConfirm = '';
      this.showExportPasswordDialog = false;
    } else {
      this.importPassword = '';
      this.showImportPasswordDialog = false;
    }
  }

  confirmExportPassword(): void {
    if (this.exportPassword.length < 8) {
      this.passwordError = '密码至少需要 8 个字符';
      return;
    }
    if (this.exportPassword !== this.exportPasswordConfirm) {
      this.passwordError = '两次输入的密码不一致';
      return;
    }
    const password = this.exportPassword;
    this.exportPassword = '';
    this.exportPasswordConfirm = '';
    this.passwordError = '';
    this.showExportPasswordDialog = false;
    this.exportData(password);
  }

  confirmImportPassword(): void {
    if (!this.importPassword) {
      this.passwordError = '请输入备份密码';
      return;
    }
    this.loadImportFile(this.importPassword, false);
  }

  async exportData(password: string): Promise<void> {
    if (this.busy || !this.hasExportSelection()) return;
    this.busy = true;
    this.busyText = '请选择备份保存位置...';
    this.busyProgress = 1;
    this.exportSummary = '';
    this.exportSkippedBooks = [];
    let archivePath = '';
    try {
      await this.awaitTempCleanup();
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [`qingye-backup-${this.timestamp()}.qingyebak`];
      options.fileSuffixChoices = ['应用数据备份|.qingyebak'];
      const result = await saveDocuments(getContext(this), options);
      if (!result || result.length === 0) return;
      this.busyText = '正在整理备份数据...';
      const backup = await AppDataBackupService.createBackup(getContext(this), this.selection(true), password,
        (message: string, percent: number, detail?: string, stage?: string): void => {
          this.setBusyProgress(message, percent, detail, stage);
        });
      archivePath = backup.archivePath;
      this.setBusyProgress('正在写入备份文件...', 97);
      await this.writeBackupToUri(backup.archivePath, result[0]);
      this.busyProgress = 100;
      this.exportSummary = backup.summary();
      this.exportSkippedBooks = backup.manifest.skippedLocalBooks;
      HdsFeedback.showToast(this.exportSkippedBooks.length > 0 ?
        `备份已导出，跳过 ${this.exportSkippedBooks.length} 本本地书，详见导出结果` : '加密备份已导出');
    } catch (e) {
      console.error('导出应用数据失败:', e);
      HdsFeedback.showToast(`导出失败：${e instanceof Error ? e.message : String(e)}`);
    } finally {
      await AppDataBackupService.discardExport(archivePath);
      this.busy = false;
      this.busyText = '';
      this.busyProgress = 0;
      this.busyDetail = '';
      this.busyStage = '';
    }
  }

  async chooseImportFile(): Promise<void> {
    if (this.busy) return;
    try {
      await this.awaitTempCleanup();
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = this.androidImport ? ['安卓阅读备份|.zip'] :
        ['应用数据备份|.qingyebak', 'Android 阅读备份|.zip'];
      const result = await selectDocuments(getContext(this), options);
      if (!result || result.length === 0) return;
      await AppDataBackupService.discardImport(this.importSession);
      this.pendingImportUri = result[0];
      this.importSession = null;
      this.importReady = false;
      this.importPassword = '';
      this.passwordError = '';
      await this.loadImportFile('', !this.androidImport);
    } catch (e) {
      console.error('选择应用备份失败:', e);
      HdsFeedback.showToast(`选择失败：${e instanceof Error ? e.message : String(e)}`);
    }
  }

  async loadImportFile(password: string, allowPasswordPrompt: boolean): Promise<void> {
    if (!this.pendingImportUri || this.busy) return;
    this.busy = true;
    this.busyText = password ? '正在解密备份文件...' : '正在读取备份文件...';
    this.busyProgress = 1;
    try {
      const session = await AppDataBackupService.prepareImport(
        getContext(this), this.pendingImportUri, password,
        (message: string, percent: number, detail?: string, stage?: string): void => {
          this.setBusyProgress(message, percent, detail, stage);
        });
      if (this.androidImport && session.sourceFormat !== AppDataBackupService.SOURCE_FORMAT_ANDROID) {
        await AppDataBackupService.discardImport(session);
        throw new Error('请选择安卓版阅读导出的 ZIP 备份文件');
      }
      this.importSession = session;
      this.importReady = true;
      this.showImportPasswordDialog = false;
      this.importPassword = '';
      this.passwordError = '';
      const manifest = this.importSession.manifest;
      this.importSources = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_SOURCES);
      this.importBookshelf = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_BOOKSHELF);
      this.importProgress = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_PROGRESS);
      this.importBookmarks = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_BOOKMARKS);
      this.importLocalBooks = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_LOCAL_BOOKS);
      this.importSettings = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_SETTINGS);
      this.importSearchHistory = AppDataBackupService.hasCategory(manifest, AppDataBackupService.CATEGORY_SEARCH_HISTORY);
      if (this.importSession.sourceFormat === AppDataBackupService.SOURCE_FORMAT_ANDROID) {
        this.importDescription = '已识别 Android 阅读 ZIP 备份；可转换导入书源、HTTP TTS、网络书架、' +
          '阅读进度、阅读时长记录、自定义分组、替换规则和搜索历史。阅读记录会去重合并；' +
          '仅有总时长的旧记录归入最后阅读日期。本地书及其他不兼容数据会跳过；' +
          '原备份未加密，可能包含敏感配置。';
      } else {
        const security = this.importSession.encrypted && manifest.version >= 2 && manifest.sensitiveDataExcluded ?
          '已加密，且不含登录凭据等敏感字段' :
          (this.importSession.encrypted ? '已加密，但旧版数据可能包含敏感字段' :
            '旧版未加密备份，可能包含敏感字段');
        this.importDescription = `备份时间：${new Date(manifest.createdAt).toLocaleString()}；${security}；` +
          '可按需取消不想导入的项目。';
        const skipped = manifest.skippedLocalBooks || [];
        if (skipped.length > 0) {
          this.importDescription += `此备份导出时已跳过 ${skipped.length} 本原文件缺失或无法访问的本地书。`;
        }
      }
    } catch (e) {
      console.error('读取应用备份失败:', e);
      const errorMessage = e instanceof Error ? e.message : String(e);
      const message = this.androidImport && errorMessage === AppDataBackupService.PASSWORD_REQUIRED_MESSAGE ?
        '请选择安卓版阅读导出的 ZIP 备份文件' : errorMessage;
      this.importSession = null;
      this.importReady = false;
      if (allowPasswordPrompt && message === AppDataBackupService.PASSWORD_REQUIRED_MESSAGE) {
        this.importDescription = '该备份已加密，请输入密码';
        this.importPassword = '';
        this.passwordError = '';
        this.openImportPasswordDialog();
      } else {
        this.importDescription = '备份文件读取失败';
        this.passwordError = message;
        if (this.showImportPasswordDialog) {
          this.passwordError = message;
        } else {
          HdsFeedback.showToast(`读取失败：${message}`);
        }
      }
    } finally {
      this.busy = false;
      this.busyText = '';
      this.busyProgress = 0;
      this.busyDetail = '';
      this.busyStage = '';
    }
  }

  async importData(): Promise<void> {
    if (this.busy || !this.importSession || !this.hasImportSelection()) return;
    const confirmation = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '确认导入数据',
      message: '所选数据会合并到当前应用；相同书籍、书源和设置将以备份内容更新。是否继续？',
      buttons: [
        { text: '取消', color: this.subTextColor() },
        { text: '继续导入', color: this.accentColor() }
      ]
    });
    if (confirmation.index !== 1) return;
    this.busy = true;
    this.busyText = '正在导入所选数据...';
    this.busyProgress = 0;
    try {
      const result = await AppDataBackupService.importBackup(getContext(this), this.importSession,
        this.selection(false), (message: string, percent: number, detail?: string, stage?: string): void => {
          this.setBusyProgress(message, percent, detail, stage);
        });
      HdsFeedback.showToast(`导入完成：${result.summary()}`);
      this.importDescription = `导入完成：${result.summary()}。设置项重启应用后完全生效。`;
      await AppDataBackupService.discardImport(this.importSession);
      this.importSession = null;
      this.importReady = false;
      if (result.books > 0) this.offerBatchSourceSwitch();
    } catch (e) {
      console.error('导入应用数据失败:', e);
      HdsFeedback.showToast(`导入失败：${e instanceof Error ? e.message : String(e)}`);
    } finally {
      this.busy = false;
      this.busyText = '';
      this.busyProgress = 0;
      this.busyDetail = '';
      this.busyStage = '';
    }
  }

  /** 导入的书里有书源不在本机的：问一句要不要自动换源，换源在书架页后台进行。 */
  async offerBatchSourceSwitch(): Promise<void> {
    try {
      const missing = await AppDataBackupService.countBooksWithoutSource(getContext(this));
      if (missing <= 0) return;
      const answer = await ThemedDialog.showDialog(this.getUIContext(), {
        title: `${missing} 本书的书源不在本机`,
        message: '这些书暂时无法更新和阅读。可以在已启用的书源里自动找同名同作者的书并换过去，阅读进度按章名对位保留。',
        buttons: [
          { text: '稍后', color: this.subTextColor() },
          { text: '自动换源', color: this.accentColor() }
        ]
      });
      if (answer.index !== 1) return;
      AppStorage.setOrCreate('shelfBatchSwitchRequest', Date.now());
      HdsFeedback.showToast('已开始自动换源，回到书架可以看进度');
    } catch (e) {
      // 关掉对话框也会走到这里，当作“稍后”。
      console.warn('自动换源提示未完成:', e);
    }
  }

  setBusyProgress(message: string, percent: number, detail?: string, stage?: string): void {
    this.busyText = message;
    this.busyProgress = percent;
    this.busyDetail = detail || '';
    this.busyStage = stage || '';
  }

  timestamp(): string {
    const date = new Date();
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    return `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}-` +
      `${pad(date.getHours())}${pad(date.getMinutes())}`;
  }

  async awaitTempCleanup(): Promise<void> {
    const task = this.tempCleanupTask;
    this.tempCleanupTask = null;
    if (task) await task;
  }

  async writeBackupToUri(sourcePath: string, targetUri: string): Promise<void> {
    if (PlatformInfo.ANDROID) {
      // 安卓的保存地址是 content://，fs 打不开，由平台层经原生桥整个写过去。
      await copyFile(sourcePath, targetUri);
      return;
    }
    let source: fs.File | null = null;
    let target: fs.File | null = null;
    let stage = '检查临时备份文件';
    try {
      const stat = await fs.stat(sourcePath);
      stage = '打开临时备份文件';
      source = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);
      // DocumentViewPicker.save() has already created the target file and grants
      // temporary read/write access to its URI. CREATE/TRUNC are path operations
      // and can make the user-file service reject the URI with ENOENT/EINVAL.
      stage = '打开所选目标文件';
      target = await fs.open(targetUri, fs.OpenMode.READ_WRITE);
      stage = '写入所选目标文件';
      let processed = 0;
      const chunkSize = 256 * 1024;
      // 整份备份按磁盘速度连拷：每块都新开缓冲区会在几秒内积下大量待回收的 native 内存，
      // 读写都复用这一块，只有少见的写不满才另拷剩下的部分。
      const buffer = new ArrayBuffer(chunkSize);
      while (true) {
        // Omitting offset makes fs.read advance the file pointer. Supplying
        // offset: 0 can repeatedly read the same chunk on some OS versions.
        const length = await fs.read(source.fd, buffer);
        if (length <= 0) break;
        let written = 0;
        while (written < length) {
          // The target file pointer must advance as partial writes complete.
          let count = 0;
          if (written === 0) {
            count = await fs.write(target.fd, buffer, { length: length });
          } else {
            const owned = new Uint8Array(length - written);
            owned.set(new Uint8Array(buffer, written, length - written));
            count = await fs.write(target.fd, owned.buffer, { length: owned.length });
          }
          if (count <= 0) throw new Error('目标文件写入失败');
          written += count;
        }
        processed += length;
        const ratio = stat.size > 0 ? processed / stat.size : 1;
        this.busyProgress = 97 + Math.min(2, Math.floor(ratio * 2));
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      throw new Error(`${stage}失败：${message}`);
    } finally {
      if (source) {
        try { await fs.close(source); } catch (_) {}
      }
      if (target) {
        try { await fs.close(target); } catch (_) {}
      }
    }
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }

  pageColor(): string { return ThemeRuntime.pageColor(this.appDarkMode); }
  cardColor(): string { return ThemeRuntime.cardColor(this.appDarkMode); }
  softColor(): string { return ThemeRuntime.inputColor(this.appDarkMode); }
  primaryTextColor(): string { return ThemeRuntime.primaryTextColor(this.appDarkMode); }
  subTextColor(): string { return ThemeRuntime.subTextColor(this.appDarkMode); }
  dividerColor(): string { return ThemeRuntime.hairlineColor(this.appDarkMode); }
  accentColor(): string { return this.appDarkMode ? this.appDarkAccentColor : this.appLightAccentColor; }
}
