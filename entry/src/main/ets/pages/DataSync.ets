import { promptAction, router } from '@kit.ArkUI';
import { DeviceLayoutRecord } from '../account/DeviceLayoutStore';
import { DeviceLayoutFirstSyncChooser } from '../components/reader/DeviceLayoutFirstSyncChooser';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { CloudSyncSettings, CloudSyncSettingsStore } from '../account/CloudSyncSettingsStore';
import { CloudSyncCoordinator } from '../account/CloudSyncCoordinator';
import { CloudSyncIssueStore } from '../account/CloudSyncIssueStore';
import { CloudSyncStateStore } from '../account/CloudSyncStateStore';
import { CloudAutoSync } from '../account/CloudAutoSync';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { syncSystemBars } from '../utils/SystemBars';
import { HdsFeedback } from '../utils/HdsFeedback';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingNavRow, SettingSwitchRow, SettingRow } from '../components/common/SettingRow';
import { AdaptiveSwitch } from '../components/AdaptiveSwitch';
import { ThemedDialog } from '../utils/ThemedDialog';
import { ReaderCacheBudget, ReaderCacheCleanup } from '../core/book/ReaderCacheBudget';
import { ReaderCacheBudgetPolicy } from '../core/book/ReaderCacheBudgetPolicy';
import { AudioOfflineStore } from '../core/book/AudioOfflineStore';
import { AudioOfflineSettingsStore } from '../utils/AudioOfflineSettingsStore';
import { ReaderSettingsStore } from '../utils/ReaderSettingsStore';

/**
 * 我的 › 数据与存储：云同步、手动备份与迁移、缓存占用与清理。
 * 存储空间一组只在开启在线阅读后显示，缓存都来自网页解析的内容。
 */
@Entry
@Component
struct DataSyncPage {
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @StorageLink('readerPreloadEnabled') readerPreloadEnabled: boolean = true;
  @StorageLink('readerPreloadChapterCount') readerPreloadChapterCount: number = 1;
  @StorageProp('audioOfflineCapBytes') audioOfflineCapBytes: number = 0;
  /** -1 表示还在统计，-2 表示统计失败。 */
  @State textCacheBytes: number = -1;
  @State comicCacheBytes: number = -1;
  @State offlineBytes: number = -1;
  @State audioOfflineBytes: number = -1;
  @State audioOfflineAutoBytes: number = 0;
  @State audioOfflineBooks: number = 0;
  @State audioOfflineChapters: number = 0;
  @State cacheClearing: boolean = false;
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('accountLoggedIn') accountLoggedIn: boolean = false;
  @StorageLink('accountMembershipSku') membershipSku: string = '';
  @State cloudSyncEnabled: boolean = false;
  @State autoSyncEnabled: boolean = true;
  @State wifiOnly: boolean = false;
  @State foregroundSyncEnabled: boolean = false;
  @State localBooksEnabled: boolean = true;
  @State customFontsEnabled: boolean = true;
  @State customThemesEnabled: boolean = true;
  @State shelfOrnamentsEnabled: boolean = true;
  @State readingDataEnabled: boolean = true;
  @State bookSourcesEnabled: boolean = true;
  @State readingPreferencesEnabled: boolean = true;
  @State applicationPreferencesEnabled: boolean = true;
  @StorageLink('cloudSyncLastSuccessAt') lastSuccessAt: number = 0;
  @StorageLink('cloudSyncPendingCount') pendingCount: number = 0;
  @StorageLink('cloudSyncStatus') syncStatus: string = CloudSyncSettingsStore.STATUS_DISABLED;
  @StorageLink('cloudSyncErrorMessage') syncErrorMessage: string = '';
  @StorageLink('cloudSyncIssueCount') issueCount: number = 0;
  @StorageLink('cloudSyncIssueLatest') latestIssue: string = '';
  @State saving: boolean = false;
  @State loadingSettings: boolean = false;
  private loadedUserId: string = '__not_loaded__';
  /** 新设备第一次同步后问“用哪台设备的排版”。 */
  @State layoutChoices: DeviceLayoutRecord[] = [];
  private layoutChoiceDialog: SystemDialogSession = new SystemDialogSession();
  private pageShown: boolean = false;

  aboutToAppear(): void {
    this.loadSettings();
    this.syncBars();
  }

  onPageShow(): void {
    const currentUserId = AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
    if (!this.loadingSettings && currentUserId !== this.loadedUserId) {
      this.loadSettings();
    }
    this.syncBars();
    if (this.webParseEnabled) this.refreshCacheUsage();
    this.pageShown = true;
    this.promptDeviceLayoutChoice();
  }

  onPageHide(): void {
    this.pageShown = false;
  }

  /** 新设备第一次同步完、排版还没改过时问一次用哪台设备的排版；不用问时什么也不做。 */
  private async promptDeviceLayoutChoice(): Promise<void> {
    if (this.layoutChoiceDialog.isOpen()) return;
    try {
      const choices = await DeviceLayoutFirstSyncChooser.choices(getContext(this));
      if (choices.length === 0 || !this.pageShown || this.layoutChoiceDialog.isOpen()) return;
      this.layoutChoices = choices;
      this.layoutChoiceDialog.open(this.getUIContext(), (): void => {
        this.deviceLayoutChoiceContent();
      }, {
        autoCancel: true,
        maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
        warnTag: '显示设备排版选择失败:',
        onDismiss: (): void => {
          DeviceLayoutFirstSyncChooser.skip(getContext(this)).catch(() => {});
        }
      });
    } catch (e) {
      console.warn('读取可选的设备排版失败:', e);
    }
  }

  @Builder
  deviceLayoutChoiceContent() {
    DeviceLayoutFirstSyncChooser({
      records: this.layoutChoices,
      onClose: (): void => this.layoutChoiceDialog.close(this.getUIContext())
    })
  }

  async loadSettings(): Promise<void> {
    if (this.loadingSettings) {
      return;
    }
    this.loadingSettings = true;
    try {
      await AccountSessionStore.load(getContext(this));
      const userId = AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
      const settings = await CloudSyncSettingsStore.load(getContext(this), userId);
      this.applyLoadedSettings(settings);
      this.loadedUserId = userId;
      await CloudSyncIssueStore.load(getContext(this), userId);
    } catch (e) {
      console.warn('读取云同步设置失败:', e);
      HdsFeedback.showToast('读取同步设置失败');
    } finally {
      this.loadingSettings = false;
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: '数据与存储', bottomInset: 0, content: () => {
        this.pageContent()
      } })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  pageContent() {
    this.statusCard()

    this.sectionTitle('同步设置')
    if (this.loadingSettings) {
      this.settingsLoadingCard()
    } else {
      Column() {
        SettingSwitchRow({
          title: '云同步',
          description: '登录后在多台设备间同步',
          isOn: this.cloudSyncEnabled,
          onChange: (value: boolean) => {
            this.setCloudSyncEnabled(value);
          }
        })
        SettingSwitchRow({
          title: '自动同步',
          description: '数据变更后自动同步，失败后稍后重试',
          isOn: this.autoSyncEnabled,
          onChange: (value: boolean) => {
            this.autoSyncEnabled = value;
            this.saveSettings();
          }
        })
        SettingSwitchRow({
          title: '仅 Wi-Fi 自动同步',
          description: '移动网络下仍可手动同步',
          isOn: this.wifiOnly,
          onChange: (value: boolean) => {
            this.wifiOnly = value;
            this.saveSettings();
          }
        })
        SettingSwitchRow({
          title: '回到前台时同步',
          description: '打开或切回应用时检查云端变更',
          isOn: this.foregroundSyncEnabled,
          showDivider: false,
          onChange: (value: boolean) => {
            this.foregroundSyncEnabled = value;
            this.saveSettings();
          }
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.cardColor())

      this.sectionTitle('同步内容')
      Column() {
        this.fileSyncRow('本地书籍', '同步加入书架的本地书籍文件', 'BOOK')
        this.fileSyncRow('自定义字体', '同步导入的自定义字体文件', 'FONT')
        this.fileSyncRow('自定义主题', '同步自定义主题用到的图片、启动封面和预览图', 'THEME')
        this.fileSyncRow('书柜摆件', '同步自己添加的书柜摆件', 'ORNAMENT')
        SettingSwitchRow({
          title: '阅读数据',
          description: this.webParseEnabled ? '书架、分组、进度、书签与统计；本地书只同步进度和统计' :
            '书架分组、排序、进度、书签和阅读统计',
          isOn: this.readingDataEnabled,
          onChange: (value: boolean) => {
            this.setScopeEnabled(true, value);
          }
        })
        if (this.webParseEnabled) {
          SettingSwitchRow({
            title: '书源',
            description: '配置、分组和启用状态；不含登录凭证，仅自己可见',
            isOn: this.bookSourcesEnabled,
            onChange: (value: boolean) => {
              this.setBookSourcesEnabled(value);
            }
          })
        }
        SettingSwitchRow({
          title: '阅读偏好',
          description: '字体规则、替换规则、主题；排版每台设备各存一份',
          isOn: this.readingPreferencesEnabled,
          onChange: (value: boolean) => {
            this.setScopeEnabled(false, value);
          }
        })
        SettingSwitchRow({
          title: '应用偏好',
          description: '显示模式、书架布局、搜索显示',
          isOn: this.applicationPreferencesEnabled,
          showDivider: false,
          onChange: (value: boolean) => {
            this.setApplicationScopeEnabled(value);
          }
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.cardColor())
    }

    this.sectionTitle('管理')
    Column() {
      this.actionItem('同步设备', '查看和管理当前账号下的设备', true, () => {
        if (!this.accountLoggedIn) {
          HdsFeedback.showToast('请先登录账号');
          return;
        }
        router.pushUrl({ url: 'pages/SyncDevices' });
      })
      this.actionItem('各设备排版', '看其他设备的排版，拿来用在本机', true, () => {
        if (!this.accountLoggedIn) {
          HdsFeedback.showToast('请先登录账号');
          return;
        }
        router.pushUrl({ url: 'pages/DeviceLayouts', params: { from: 'sync' } });
      })
      this.actionItem('同步问题', this.issueSummary(), true, () => {
        if (!this.accountLoggedIn) {
          HdsFeedback.showToast('请先登录账号');
          return;
        }
        router.pushUrl({ url: 'pages/SyncIssues' });
      })
      this.actionItem('设置历史', '同步替换前的设置，30 天内可以恢复', true, () => {
        router.pushUrl({ url: 'pages/SyncSettingsHistory' });
      })
      this.actionItem('重新从云端同步', '保留本机待上传修改，重新获取云端数据', false, () => {
        this.confirmReloadFromCloud();
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('备份与迁移')
    Column() {
      SettingNavRow({
        title: '数据导出',
        description: this.webParseEnabled ? '将书源、书架、进度、本地图书和设置导出为备份' :
          '将书架、进度、本地图书和设置导出为备份',
        onTap: () => {
          router.pushUrl({ url: 'pages/DataBackup', params: { mode: 'export' } });
        }
      })
      SettingNavRow({
        title: '数据导入',
        description: this.webParseEnabled ? '从备份文件导入书源、书架、进度、本地图书和设置' :
          '从备份文件导入书架、进度、本地图书和设置',
        showDivider: this.webParseEnabled,
        onTap: () => {
          router.pushUrl({ url: 'pages/DataBackup', params: { mode: 'import' } });
        }
      })
      // 安卓备份主要用来带过书源，跟在线阅读开关走，关闭时不显示。
      if (this.webParseEnabled) {
        SettingNavRow({
          title: '导入安卓阅读备份',
          description: '从 ZIP 备份恢复书源、书架、进度和记录',
          showDivider: false,
          onTap: () => {
            router.pushUrl({ url: 'pages/DataBackup', params: { mode: 'import', sourceFormat: 'legado-android' } });
          }
        })
      }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    Text('手动备份存成一个文件，换手机或重装时导入；不会代替云同步。')
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.subTextColor())
      .lineHeight(18)
      .width('calc(100% - 32vp)')
      .margin({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD })

    // 缓存只来自网页解析的内容，在线阅读关闭时整组不显示。
    if (this.webParseEnabled) {
      this.storageSection()
    }

    Row()
      .width('100%')
      .height(32)
  }

  @Builder
  storageSection() {
    this.sectionTitle(this.storageTitle())
    Column() {
      SettingNavRow({
        title: '阅读时提前缓存',
        description: '提前缓存后面的章节，包含漫画图片；小说、漫画共用',
        value: this.readerPreloadEnabled ? `后 ${this.readerPreloadChapterCount} 章` : '关闭',
        onTap: (): void => {
          this.pickPreload().catch((error: Error) => console.warn('打开提前缓存菜单失败:', error));
        }
      })
      SettingRow({
        title: '小说自动缓存',
        description: this.cacheUsageText(this.textCacheBytes, ReaderCacheBudget.TEXT_LIMIT_BYTES,
          '正文数据量；超限清理最久未用的章节，离线内容另计，使用中可暂时超限'),
        onTap: () => this.confirmClearCache(true)
      }) {
        this.cacheClearLabel()
      }
      SettingRow({
        title: '漫画自动缓存',
        description: this.cacheUsageText(this.comicCacheBytes, ReaderCacheBudget.COMIC_LIMIT_BYTES,
          '原图和处理结果合计；离线原图另计，使用中可暂时超限'),
        onTap: () => this.confirmClearCache(false)
      }) {
        this.cacheClearLabel()
      }
      SettingRow({
        title: '离线内容',
        description: this.bytesText(this.offlineBytes) + '\n手动缓存的正文与漫画原图，不参与自动清理',
        onTap: () => this.confirmClearOffline()
      }) {
        this.cacheClearLabel()
      }
      SettingRow({
        title: '有声书离线音频',
        description: this.audioOfflineUsageText() +
          '\n手动下载的不参与自动清理；边听边下的听完自动删除，在“阅读与收听 › 有声书”里设置',
        onTap: () => this.confirmClearAudioOffline()
      }) {
        this.cacheClearLabel()
      }
      SettingNavRow({
        title: '离线音频上限',
        description: '超出后先删最早的边听边下章节，仍不够时停止下载',
        value: AudioOfflineSettingsStore.capLabel(this.audioOfflineCapBytes),
        showDivider: false,
        onTap: (): void => {
          this.pickAudioCap().catch((error: Error) => console.warn('打开离线音频上限菜单失败:', error));
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  @Builder
  cacheClearLabel() {
    Text('清理')
      .fontSize(AppFontSize.BODY)
      .fontColor(this.cacheClearing ? this.subTextColor() : this.accentColor())
      .margin({ left: AppSpacing.LG })
  }

  /** 四项都统计完才显示合计，统计失败的那项不计入。 */
  storageTitle(): string {
    const parts: number[] = [this.textCacheBytes, this.comicCacheBytes, this.offlineBytes, this.audioOfflineBytes];
    if (parts.some((bytes: number): boolean => bytes === -1)) return '存储空间';
    const total = parts.reduce((sum: number, bytes: number): number => sum + Math.max(0, bytes), 0);
    return `存储空间 · 共 ${ReaderCacheBudgetPolicy.formatBytes(total)}`;
  }

  bytesText(bytes: number): string {
    return bytes === -2 ? '统计失败，重新进入后重试' : bytes < 0 ? '正在统计…' : ReaderCacheBudgetPolicy.formatBytes(bytes);
  }

  cacheUsageText(bytes: number, limit: number, note: string): string {
    const usage = bytes < 0 ? this.bytesText(bytes) :
      `${ReaderCacheBudgetPolicy.formatBytes(bytes)} / ${ReaderCacheBudgetPolicy.formatBytes(limit)}`;
    return `${usage}\n${note}`;
  }

  audioOfflineUsageText(): string {
    if (this.audioOfflineBytes < 0) return this.bytesText(this.audioOfflineBytes);
    if (this.audioOfflineChapters === 0) return '暂无';
    const auto = this.audioOfflineAutoBytes > 0 ?
      `（边听边下 ${ReaderCacheBudgetPolicy.formatBytes(this.audioOfflineAutoBytes)}）` : '';
    return `${ReaderCacheBudgetPolicy.formatBytes(this.audioOfflineBytes)}${auto} · ${this.audioOfflineBooks} 本书 ${this.audioOfflineChapters} 章`;
  }

  async refreshCacheUsage(): Promise<void> {
    try {
      this.textCacheBytes = await ReaderCacheBudget.textUsageBytes();
    } catch (e) {
      console.warn('统计正文缓存失败:', e);
      this.textCacheBytes = -2;
    }
    try {
      this.comicCacheBytes = await ReaderCacheBudget.comicUsageBytes();
      this.offlineBytes = await ReaderCacheBudget.textUsageBytes(true) + await ReaderCacheBudget.comicUsageBytes(true);
    } catch (e) {
      console.warn('统计漫画缓存失败:', e);
      this.comicCacheBytes = -2;
      this.offlineBytes = -2;
    }
    try {
      const usage = await AudioOfflineStore.usage();
      this.audioOfflineBooks = usage.books;
      this.audioOfflineChapters = usage.chapters;
      this.audioOfflineAutoBytes = usage.autoBytes;
      this.audioOfflineBytes = usage.bytes;
    } catch (e) {
      console.warn('统计离线音频失败:', e);
      this.audioOfflineBytes = -2;
    }
  }

  /**
   * 开关和章数合成一个菜单（菜单最多 6 项：关闭 + 5 档）。以前在 1～10 里选过不在常用档位上的章数时，
   * 用它替换掉“2 章”那一档，让当前值仍能打勾。
   */
  async pickPreload(): Promise<void> {
    const current = this.readerPreloadEnabled ? this.readerPreloadChapterCount : 0;
    const counts: number[] = [1, 3, 5, 10];
    counts.push(current > 0 && !counts.includes(current) ? current : 2);
    counts.sort((a: number, b: number): number => a - b);
    const values: number[] = [0, ...counts];
    const buttons: promptAction.Button[] = values.map((count: number): promptAction.Button => ({
      text: `${count === current ? '✓ ' : ''}${count > 0 ? `后 ${count} 章` : '关闭'}`,
      color: count === current ? this.accentColor() : this.primaryTextColor()
    }));
    let index = -1;
    try {
      index = (await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: '阅读时提前缓存',
        buttons: [buttons[0], buttons[1], buttons[2], buttons[3], buttons[4], buttons[5]]
      }, this.appDarkMode)).index;
    } catch (_) {
      return; // 点空白处取消。
    }
    if (index < 0 || index >= values.length) return;
    const count = values[index];
    this.readerPreloadEnabled = count > 0;
    if (count > 0) this.readerPreloadChapterCount = count;
    try {
      await ReaderSettingsStore.savePreloadEnabled(getContext(this), count > 0);
      if (count > 0) await ReaderSettingsStore.savePreloadChapterCount(getContext(this), count);
    } catch (e) {
      console.error('保存提前缓存设置失败:', e);
      HdsFeedback.showToast('保存失败，请重试');
    }
  }

  async pickAudioCap(): Promise<void> {
    const options = AudioOfflineSettingsStore.CAP_OPTIONS;
    const buttons: promptAction.Button[] = options.map((bytes: number): promptAction.Button => ({
      text: `${bytes === this.audioOfflineCapBytes ? '✓ ' : ''}${AudioOfflineSettingsStore.capLabel(bytes)}`,
      color: bytes === this.audioOfflineCapBytes ? this.accentColor() : this.primaryTextColor()
    }));
    let index = -1;
    try {
      index = (await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: '离线音频上限',
        buttons: [buttons[0], buttons[1], buttons[2], buttons[3], buttons[4]]
      }, this.appDarkMode)).index;
    } catch (_) {
      return;
    }
    if (index >= 0 && index < options.length) {
      await AudioOfflineSettingsStore.saveCap(getContext(this), options[index]);
    }
  }

  async confirmClearAudioOffline(): Promise<void> {
    if (this.cacheClearing) return;
    try {
      const answer = await ThemedDialog.showDialog(this.getUIContext(), {
        title: '删除离线音频？',
        message: '删除所有手动下载的有声书音频，之后收听需要联网。正在播放的章节会继续播完。',
        buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.appDarkMode) },
          { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
      });
      if (answer.index !== 1) return;
      this.cacheClearing = true;
      const released = await AudioOfflineStore.clearAll();
      HdsFeedback.showToast(`已清理 ${ReaderCacheBudgetPolicy.formatBytes(released)} 数据`);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    } catch (e) { HdsFeedback.showToast('删除离线音频失败'); }
    finally { this.cacheClearing = false; }
    await this.refreshCacheUsage();
  }

  async confirmClearCache(text: boolean): Promise<void> {
    if (this.cacheClearing) return;
    const dark = this.appDarkMode;
    try {
      const result = await ThemedDialog.showDialog(this.getUIContext(), {
        title: text ? '清理小说自动缓存？' : '清理漫画自动缓存？',
        message: text ? '删除阅读时自动缓存的正文。手动离线内容、本地书和正在使用的书会保留。之后阅读可能需要联网。' :
          '删除自动缓存的图片和可重新生成的处理结果，保留离线原图及正在使用、最近 10 分钟访问的图片。之后阅读可能需要联网补图。',
        buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(dark) },
          { text: '清理', color: ThemeRuntime.dangerColor(dark) }]
      });
      if (result.index !== 1) return;
    } catch (e) {
      console.warn('显示清理缓存确认失败:', e);
      return;
    }
    this.cacheClearing = true;
    try {
      const cleanup = text ? await ReaderCacheBudget.clearText() : await ReaderCacheBudget.clearComic();
      HdsFeedback.showToast(this.cleanupSummary(cleanup));
    } catch (e) {
      HdsFeedback.showToast(`清理失败：${(e as Error).message}`);
    } finally {
      this.cacheClearing = false;
    }
    await this.refreshCacheUsage();
  }

  async confirmClearOffline(): Promise<void> {
    if (this.cacheClearing) return;
    try {
      const answer = await ThemedDialog.showDialog(this.getUIContext(), {
        title: '删除离线内容？',
        message: '删除手动缓存的在线小说正文与漫画原图，之后需要联网重新缓存。本地导入书和正在使用的内容会保留。',
        buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.appDarkMode) },
          { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
      });
      if (answer.index !== 1) return;
      this.cacheClearing = true;
      HdsFeedback.showToast(this.cleanupSummary(await ReaderCacheBudget.clearOffline()));
    } catch (e) { HdsFeedback.showToast('删除离线内容失败'); }
    finally { this.cacheClearing = false; }
    await this.refreshCacheUsage();
  }

  cleanupSummary(cleanup: ReaderCacheCleanup): string {
    const parts: string[] = [`已清理 ${ReaderCacheBudgetPolicy.formatBytes(cleanup.releasedBytes)} 数据`];
    if (cleanup.protectedCount > 0) parts.push(`使用中保留 ${cleanup.protectedCount} 项`);
    if (cleanup.failed > 0) parts.push(`${cleanup.failed} 项删除失败`);
    return parts.join('，');
  }

  @Builder
  statusCard() {
    Column({ space: AppSpacing.LG }) {
      Row() {
        Column({ space: AppSpacing.XS }) {
          Text('云同步')
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text(this.statusSummary())
            .fontSize(AppFontSize.BODY)
            .fontColor(this.statusColor())
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.syncStatus === CloudSyncSettingsStore.STATUS_SYNCING) {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(this.accentColor())
        } else {
          Text(this.cloudSyncEnabled && this.accountLoggedIn ? '已开启' : '未开启')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.cloudSyncEnabled && this.accountLoggedIn ? this.accentColor() : this.subTextColor())
            .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
            .borderRadius(ThemeRuntime.mediumRadius())
            .backgroundColor(this.softColor())
        }
      }
      .width('100%')

      if (!this.accountLoggedIn) {
        Text('登录账号后，可跨设备同步书架、阅读进度和阅读设置；终身超级会员还可同步本地书籍和自定义字体。')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
          .lineHeight(20)
          .width('100%')
        Button('登录并开启同步')
          .width('100%')
          .height(42)
          .backgroundColor(this.accentColor())
          .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
          .onClick(() => {
            router.pushUrl({ url: 'pages/AccountCenter' });
          })
      } else {
        Text(this.lastSyncDescription())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .width('100%')
        Button(this.syncStatus === CloudSyncSettingsStore.STATUS_SYNCING ? '正在同步' : '立即同步')
          .width('100%')
          .height(42)
          .enabled(!this.saving && this.syncStatus !== CloudSyncSettingsStore.STATUS_SYNCING)
          .fontColor(this.cloudSyncEnabled ? ThemeRuntime.onFillColor(this.accentColor()) : this.primaryTextColor())
          .backgroundColor(this.cloudSyncEnabled ? this.accentColor() : this.softColor())
          .onClick(() => {
            this.syncNow();
          })
      }
    }
    .width('calc(100% - 24vp)')
    .padding(AppSpacing.XL)
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
  }

  @Builder
  settingsLoadingCard() {
    Row({ space: AppSpacing.MD }) {
      LoadingProgress()
        .width(22)
        .height(22)
        .color(this.accentColor())
      Text('正在读取本机同步设置')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
    }
    .width('calc(100% - 24vp)')
    .height(72)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL })
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  fileSyncRow(title: string, description: string, kind: string) {
    SettingRow({ title: title, minimumMembership: 'SUPER_LIFETIME',
      description: description,
      onTap: () => {
        if (!this.isSuperMember()) this.promptSuperMembership();
      } }) {
      AdaptiveSwitch({
        isOn: this.isSuperMember() && this.fileScopeEnabled(kind),
        switchEnabled: this.isSuperMember() && !this.saving,
        accessibilityLabel: title,
        onChange: (value: boolean) => { this.setFileScopeEnabled(kind, value); }
      })
        .opacity(this.isSuperMember() ? 1 : 0.45)
    }
  }

  isSuperMember(): boolean {
    return this.accountLoggedIn && this.membershipSku === 'SUPER_LIFETIME';
  }

  async promptSuperMembership(): Promise<void> {
    const result = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '终身超级会员专享',
      message: '本地书籍、自定义字体、自定义主题和书柜摆件同步仅限终身超级会员，请开通或升级为终身超级会员。',
      buttons: [
        { text: '取消', color: this.subTextColor() },
        { text: '开通或升级', color: this.accentColor() }
      ]
    });
    if (result.index === 1) router.pushUrl({ url: 'pages/AccountCenter' });
  }

  fileScopeEnabled(kind: string): boolean {
    if (kind === 'BOOK') return this.localBooksEnabled;
    if (kind === 'ORNAMENT') return this.shelfOrnamentsEnabled;
    return kind === 'FONT' ? this.customFontsEnabled : this.customThemesEnabled;
  }

  applyFileScope(kind: string, value: boolean): void {
    if (kind === 'BOOK') this.localBooksEnabled = value;
    else if (kind === 'FONT') this.customFontsEnabled = value;
    else if (kind === 'ORNAMENT') this.shelfOrnamentsEnabled = value;
    else this.customThemesEnabled = value;
  }

  async setFileScopeEnabled(kind: string, value: boolean): Promise<void> {
    if (AccountSessionStore.activeMembershipSku() !== 'SUPER_LIFETIME') {
      await this.promptSuperMembership();
      return;
    }
    if (this.saving) return;
    const previous = this.fileScopeEnabled(kind);
    this.applyFileScope(kind, value);
    if (!await this.saveSettings()) {
      this.applyFileScope(kind, previous);
      return;
    }
    CloudAutoSync.schedule(getContext(this), 0);
  }

  @Builder
  actionItem(title: string, desc: string, showDivider: boolean, onClick: () => void) {
    SettingNavRow({ title: title, description: desc, showDivider: showDivider, onTap: onClick })
  }

  async setCloudSyncEnabled(value: boolean): Promise<void> {
    if (value && !this.accountLoggedIn) {
      HdsFeedback.showToast('请先登录账号');
      router.pushUrl({ url: 'pages/AccountCenter' });
      return;
    }
    this.cloudSyncEnabled = value;
    this.syncStatus = value ? CloudSyncSettingsStore.STATUS_NOT_STARTED :
      CloudSyncSettingsStore.STATUS_DISABLED;
    this.syncErrorMessage = '';
    await this.saveSettings();
    // 书籍、字体、主题的文件同步也受总开关控制：关闭时收起云端占位，开启时对账一次。
    CloudAutoSync.schedule(getContext(this), 0);
    if (value) {
      try {
        const conflictPolicy = await this.initialConflictPolicy();
        await this.syncNow(conflictPolicy);
      } catch (e) {
        HdsFeedback.showToast(e instanceof Error ? e.message : '暂时无法检查云端数据');
      }
    }
  }

  async initialConflictPolicy(): Promise<string> {
    try {
      if (!(await CloudSyncCoordinator.needsInitialConflictChoice(getContext(this)))) {
        return 'cloud';
      }
      // 最后一个按钮是主按钮。误选“本地为主”会让本机设置覆盖其他设备，所以把“云端为主”放在主按钮。
      const result = await ThemedDialog.showDialog(this.getUIContext(), {
        title: '选择首次同步方式',
        message: '云端已有同步数据。两边的同一项数据发生冲突时，以哪一端为准？不冲突的数据照常合并，本机还没改过的设置直接用云端的。',
        buttons: [
          { text: '本地为主', color: this.subTextColor() },
          { text: '云端为主', color: this.accentColor() }
        ]
      }, undefined, '选“本地为主”会用本机改过的设置替换其他设备上的设置。替换前的设置可在“设置历史”里找回。');
      return result.index === 0 ? 'local' : 'cloud';
    } catch (e) {
      console.warn('检查首次同步状态失败:', e);
      throw new Error('暂时无法检查云端数据，请稍后重试');
    }
  }

  async setScopeEnabled(readingData: boolean, value: boolean): Promise<void> {
    const otherEnabled = readingData ?
      (this.bookSourcesEnabled || this.readingPreferencesEnabled || this.applicationPreferencesEnabled) :
      (this.readingDataEnabled || this.bookSourcesEnabled || this.applicationPreferencesEnabled);
    if (!value && !otherEnabled) {
      HdsFeedback.showToast('请至少保留一项同步内容');
      return;
    }
    if (readingData) {
      this.readingDataEnabled = value;
    } else {
      this.readingPreferencesEnabled = value;
    }
    await this.saveSettings();
    if (value && this.cloudSyncEnabled && this.accountLoggedIn) {
      const userId = AccountSessionStore.account().userId;
      await CloudSyncStateStore.resetCursor(getContext(this), userId);
      await this.syncNow();
    }
  }

  async setApplicationScopeEnabled(value: boolean): Promise<void> {
    if (!value && !this.readingDataEnabled && !this.bookSourcesEnabled &&
      !this.readingPreferencesEnabled) {
      HdsFeedback.showToast('请至少保留一项同步内容');
      return;
    }
    this.applicationPreferencesEnabled = value;
    await this.saveSettings();
    if (value && this.cloudSyncEnabled && this.accountLoggedIn) {
      const userId = AccountSessionStore.account().userId;
      await CloudSyncStateStore.resetCursor(getContext(this), userId);
      await this.syncNow();
    }
  }

  async setBookSourcesEnabled(value: boolean): Promise<void> {
    if (!value && !this.readingDataEnabled && !this.readingPreferencesEnabled &&
      !this.applicationPreferencesEnabled) {
      HdsFeedback.showToast('请至少保留一项同步内容');
      return;
    }
    this.bookSourcesEnabled = value;
    await this.saveSettings();
    if (value && this.cloudSyncEnabled && this.accountLoggedIn) {
      const userId = AccountSessionStore.account().userId;
      await CloudSyncStateStore.resetCursor(getContext(this), userId);
      await this.syncNow();
    }
  }

  async saveSettings(): Promise<boolean> {
    this.saving = true;
    try {
      const settings = this.currentSettings();
      const userId = AccountSessionStore.isLoggedIn() ? AccountSessionStore.account().userId : '';
      await CloudSyncSettingsStore.saveUserPreferences(getContext(this), userId, settings);
      this.loadedUserId = userId;
      return true;
    } catch (e) {
      console.warn('保存云同步设置失败:', e);
      HdsFeedback.showToast('保存同步设置失败');
      return false;
    } finally {
      this.saving = false;
    }
  }

  async syncNow(conflictPolicy: string = 'cloud'): Promise<void> {
    if (!this.accountLoggedIn) {
      router.pushUrl({ url: 'pages/AccountCenter' });
      return;
    }
    if (!this.cloudSyncEnabled) {
      HdsFeedback.showToast('请先开启云同步');
      return;
    }
    this.saving = true;
    try {
      const result = await CloudSyncCoordinator.syncNow(getContext(this), conflictPolicy);
      const details: string[] = [];
      if (result.uploaded > 0) details.push(`上传 ${result.uploaded} 项`);
      if (result.downloaded > 0) details.push(`下载 ${result.downloaded} 项`);
      if (result.conflicts > 0) details.push(`处理 ${result.conflicts} 个冲突`);
      if (result.skipped > 0) details.push(`跳过 ${result.skipped} 项，详见同步问题`);
      HdsFeedback.showToast(details.length > 0 ? `同步完成：${details.join('，')}` : '所有数据已同步');
      this.promptDeviceLayoutChoice();
    } catch (e) {
      const message = e instanceof Error ? e.message : String(e);
      HdsFeedback.showToast(`同步失败：${message}`);
    } finally {
      this.saving = false;
    }
  }

  async confirmReloadFromCloud(): Promise<void> {
    if (!this.accountLoggedIn || !this.cloudSyncEnabled) {
      HdsFeedback.showToast(this.accountLoggedIn ? '请先开启云同步' : '请先登录账号');
      return;
    }
    const result = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '重新从云端同步',
      message: '将重新获取云端阅读数据，本机尚未上传的修改会继续保留。',
      buttons: [
        { text: '取消', color: this.subTextColor() },
        { text: '继续', color: this.accentColor() }
      ]
    });
    if (result.index === 1) {
      const userId = AccountSessionStore.account().userId;
      await CloudSyncStateStore.resetCursor(getContext(this), userId);
      await this.syncNow();
    }
  }

  currentSettings(): CloudSyncSettings {
    const settings = new CloudSyncSettings();
    settings.enabled = this.cloudSyncEnabled;
    settings.autoSyncEnabled = this.autoSyncEnabled;
    settings.wifiOnly = this.wifiOnly;
    settings.foregroundSyncEnabled = this.foregroundSyncEnabled;
    settings.localBooksEnabled = this.localBooksEnabled;
    settings.customFontsEnabled = this.customFontsEnabled;
    settings.customThemesEnabled = this.customThemesEnabled;
    settings.shelfOrnamentsEnabled = this.shelfOrnamentsEnabled;
    settings.readingDataEnabled = this.readingDataEnabled;
    settings.bookSourcesEnabled = this.bookSourcesEnabled;
    settings.readingPreferencesEnabled = this.readingPreferencesEnabled;
    settings.applicationPreferencesEnabled = this.applicationPreferencesEnabled;
    settings.lastSuccessAt = this.lastSuccessAt;
    settings.pendingCount = this.pendingCount;
    settings.status = this.syncStatus;
    settings.errorMessage = this.syncErrorMessage;
    return settings;
  }

  applyLoadedSettings(settings: CloudSyncSettings): void {
    this.cloudSyncEnabled = settings.enabled;
    this.autoSyncEnabled = settings.autoSyncEnabled;
    this.wifiOnly = settings.wifiOnly;
    this.foregroundSyncEnabled = settings.foregroundSyncEnabled;
    this.localBooksEnabled = settings.localBooksEnabled;
    this.customFontsEnabled = settings.customFontsEnabled;
    this.customThemesEnabled = settings.customThemesEnabled;
    this.shelfOrnamentsEnabled = settings.shelfOrnamentsEnabled;
    this.readingDataEnabled = settings.readingDataEnabled;
    this.bookSourcesEnabled = settings.bookSourcesEnabled;
    this.readingPreferencesEnabled = settings.readingPreferencesEnabled;
    this.applicationPreferencesEnabled = settings.applicationPreferencesEnabled;
    this.lastSuccessAt = settings.lastSuccessAt;
    this.pendingCount = settings.pendingCount;
    this.syncStatus = settings.status;
    this.syncErrorMessage = settings.errorMessage;
  }

  statusSummary(): string {
    return CloudSyncSettingsStore.statusSummary(this.accountLoggedIn, this.cloudSyncEnabled,
      this.syncStatus, this.pendingCount, this.lastSuccessAt);
  }

  issueSummary(): string {
    if (this.issueCount > 0) {
      return `${this.issueCount} 条记录 · ${this.latestIssue}`;
    }
    return this.syncErrorMessage || '暂无同步问题';
  }

  lastSyncDescription(): string {
    if (this.lastSuccessAt <= 0) {
      return this.cloudSyncEnabled ? '开启后将在同步服务可用时进行首次同步' : '开启云同步后才会上传数据';
    }
    return `上次同步：${new Date(this.lastSuccessAt).toLocaleString()}`;
  }

  statusColor(): string {
    if (this.syncStatus === CloudSyncSettingsStore.STATUS_ERROR) {
      return ThemeRuntime.dangerColor(this.appDarkMode);
    }
    if (this.cloudSyncEnabled && this.accountLoggedIn) {
      return this.accentColor();
    }
    return this.subTextColor();
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  softColor(): string {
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

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
  }

  dividerColor(): string {
    return ThemeRuntime.hairlineColor(this.appDarkMode);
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
