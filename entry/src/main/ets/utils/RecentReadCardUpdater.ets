import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import fs from '@ohos.file.fs';
import { Book } from '@legado/sourceengine';
import { DesktopCardData } from './DesktopCardData';
import { PrivateShelfStore } from './PrivateShelfStore';
import {
  DesktopCardPayload,
  RECENT_READ_FORM_ABILITY,
  RECENT_READ_FORM_MODULE,
  RECENT_READ_FORM_NAMES,
  SHELF_CARD_FORM_NAME
} from './RecentReadCardData';
import { RecentReadFormInfo, RecentReadFormStore } from './RecentReadFormStore';
import { waitShelfBookMotion } from './ShelfBookMotion';
import { ShelfCardDataProvider } from './ShelfCardData';

export class RecentReadCardUpdater {
  /** 书架变了以后等这么久再刷书架卡片：检查更新、批量操作时书架会连着重读好几次。 */
  private static readonly SHELF_SETTLE_MS: number = 1500;
  /** 上次核对过的书架内容（ShelfCardDataProvider.signature）：和它一样就不用再刷书架卡片。 */
  private static shelfSignature: string = '';
  private static shelfTimer: number = -1;

  /**
   * 书架重读完调用：桌面上有书架卡片、而且卡片上看得见的内容变了，才刷新它。
   * 最近阅读卡片只跟阅读有关，由关书等地方调 reload。
   */
  static shelfChanged(context: common.UIAbilityContext, books: Book[]): void {
    if (RecentReadCardUpdater.shelfTimer >= 0) clearTimeout(RecentReadCardUpdater.shelfTimer);
    RecentReadCardUpdater.shelfTimer = setTimeout((): void => {
      RecentReadCardUpdater.shelfTimer = -1;
      RecentReadCardUpdater.refreshShelfCards(context, books).catch((e: Error): void => {
        console.warn('刷新书架卡片失败:', e);
      });
    }, RecentReadCardUpdater.SHELF_SETTLE_MS);
  }

  private static async refreshShelfCards(context: common.UIAbilityContext, books: Book[]): Promise<void> {
    const signature = ShelfCardDataProvider.signature(PrivateShelfStore.publicBooks(books));
    if (signature === RecentReadCardUpdater.shelfSignature) return;
    await waitShelfBookMotion();
    // 要问系统：卡片是在卡片进程里添加的，本进程缓存的那份名单里可能还没有。
    const forms = (await RecentReadCardUpdater.loadKnownForms(context))
      .filter((form: RecentReadFormInfo): boolean => form.name === SHELF_CARD_FORM_NAME);
    if (forms.length === 0) {
      // 以后再添加的卡片由卡片进程自己读最新内容。
      RecentReadCardUpdater.shelfSignature = signature;
      return;
    }
    const darkMode = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    for (const form of forms) await RecentReadCardUpdater.updateOne(context, form, darkMode);
  }

  static async reload(context: common.UIAbilityContext): Promise<void> {
    // 关书时也会来刷：读整个书架要占住主线程，等书回到架上再读。
    await waitShelfBookMotion();
    const forms = await RecentReadCardUpdater.loadKnownForms(context);
    if (forms.length === 0) {
      await RecentReadCardUpdater.requestSystemReload(context);
      return;
    }

    const darkMode = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    let updated = false;
    for (const form of forms) {
      updated = await RecentReadCardUpdater.updateOne(context, form, darkMode) || updated;
    }
    if (!updated) {
      await RecentReadCardUpdater.requestSystemReload(context);
    }
  }

  private static async loadKnownForms(context: common.UIAbilityContext): Promise<RecentReadFormInfo[]> {
    const formMap: Map<string, RecentReadFormInfo> = new Map();
    const storedForms = await RecentReadFormStore.load(context);
    for (const form of storedForms) {
      if (form.formId) {
        formMap.set(form.formId, form);
      }
    }

    try {
      const runningForms = await formProvider.getPublishedRunningFormInfos();
      for (const runningForm of runningForms) {
        if (!RecentReadCardUpdater.isRecentReadForm(runningForm)) {
          continue;
        }
        const form = new RecentReadFormInfo();
        form.formId = runningForm.formId;
        form.dimension = RecentReadCardUpdater.normalizeDimension(runningForm.dimension);
        form.name = runningForm.formName;
        formMap.set(form.formId, form);
        await RecentReadFormStore.save(context, form.formId, form.dimension, form.name);
      }
    } catch (e) {
      console.info('查询运行中的最近阅读卡片失败，使用已保存的卡片信息:', e);
    }

    return Array.from(formMap.values());
  }

  private static async updateOne(
    context: common.UIAbilityContext,
    form: RecentReadFormInfo,
    darkMode: boolean
  ): Promise<boolean> {
    let data: DesktopCardPayload | null = null;
    try {
      data = await DesktopCardData.load(context, form.name, form.dimension, darkMode);
      await formProvider.updateForm(form.formId, RecentReadCardUpdater.bindingData(data));
      if (form.name === SHELF_CARD_FORM_NAME) RecentReadCardUpdater.shelfSignature = data.orderSignature;
      hilog.info(0x0000, 'recentCard', 'Updater update %{public}s %{public}s', form.formId, data.orderSignature);
      return true;
    } catch (e) {
      console.error(`更新最近阅读卡片失败 ${form.formId}:`, e);
      return false;
    } finally {
      if (data) {
        RecentReadCardUpdater.closeFormImages(data);
      }
    }
  }

  private static async requestSystemReload(context: common.UIAbilityContext): Promise<void> {
    for (const formName of RECENT_READ_FORM_NAMES) {
      try {
        const count = await formProvider.reloadForms(
          context,
          RECENT_READ_FORM_MODULE,
          RECENT_READ_FORM_ABILITY,
          formName
        );
        hilog.info(0x0000, 'recentCard', 'System reload %{public}s %{public}d', formName, count);
      } catch (e) {
        console.info(`请求系统重载卡片 ${formName} 失败，已使用直接 updateForm 路径:`, e);
      }
    }
  }

  private static isRecentReadForm(runningForm: formInfo.RunningFormInfo): boolean {
    if (!RECENT_READ_FORM_NAMES.includes(runningForm.formName)) {
      return false;
    }
    if (runningForm.moduleName && runningForm.moduleName !== RECENT_READ_FORM_MODULE) {
      return false;
    }
    if (runningForm.abilityName && runningForm.abilityName !== RECENT_READ_FORM_ABILITY) {
      return false;
    }
    return true;
  }

  private static normalizeDimension(dimension: number): number {
    return dimension > 0 ? dimension : 3;
  }

  static bindingData(data: DesktopCardPayload): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData(data);
  }

  static closeFormImages(data: DesktopCardPayload): void {
    const formImages: Record<string, number> = data.formImages;
    const keys = Object.keys(formImages);
    for (const key of keys) {
      const fd = formImages[key];
      if (fd <= 0) {
        continue;
      }
      try {
        fs.closeSync(fd);
      } catch (e) {
        console.warn('关闭最近阅读卡片封面文件失败:', e);
      }
      formImages[key] = 0;
    }
  }
}
