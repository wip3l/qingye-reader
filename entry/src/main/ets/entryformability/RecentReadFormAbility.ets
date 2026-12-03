import { ConfigurationConstant, Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  RECENT_READ_DEFAULT_DIMENSION,
  RecentReadCardData,
  RecentReadCardDataProvider
} from '../utils/RecentReadCardData';
import { RecentReadCardUpdater } from '../utils/RecentReadCardUpdater';
import { RecentReadFormStore } from '../utils/RecentReadFormStore';
import { ShelfCoverSlots } from '../utils/ShelfCoverSlots';
import { ThemePackStore } from '../utils/ThemePackStore';
import { WebParseSettingsStore } from '../utils/WebParseSettingsStore';
import preferences from '@ohos.data.preferences';

export default class RecentReadFormAbility extends FormExtensionAbility {
  private formDimensions: Map<string, number> = new Map();

  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = this.getFormId(want);
    const dimension = this.getDimension(want.parameters);
    this.rememberForm(formId, dimension);
    this.updateFormLater(formId, dimension);
    return RecentReadCardUpdater.bindingData(
      RecentReadCardDataProvider.empty(dimension, this.isDarkMode())
    );
  }

  onUpdateForm(formId: string, wantParams?: Record<string, Object>): void {
    const dimension = this.getDimension(wantParams, this.getRememberedDimension(formId));
    this.rememberForm(formId, dimension);
    this.updateFormLater(formId, dimension);
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(0x0000, 'recentCard', 'Form event %{public}s %{public}s', formId, message);
    const action = this.getEventAction(message);
    if (action && action !== 'refresh') {
      hilog.info(0x0000, 'recentCard', 'Ignore form event %{public}s', action);
      return;
    }
    const dimension = this.getRememberedDimension(formId);
    this.rememberForm(formId, dimension);
    this.updateFormLater(formId, dimension, 'event');
  }

  onSizeChanged(formId: string, newDimension: formInfo.FormDimension): void {
    const dimension = newDimension as number;
    this.rememberForm(formId, dimension);
    this.updateFormLater(formId, dimension);
  }

  onCastToNormalForm(formId: string): void {
    const dimension = this.getRememberedDimension(formId);
    this.rememberForm(formId, dimension);
    this.updateFormLater(formId, dimension);
  }

  onChangeFormVisibility(newStatus: Record<string, number>): void {
    const formIds = Object.keys(newStatus);
    for (const formId of formIds) {
      if (newStatus[formId] !== formInfo.VisibilityType.FORM_VISIBLE) {
        continue;
      }
      const dimension = this.getRememberedDimension(formId);
      this.rememberForm(formId, dimension);
      this.updateFormLater(formId, dimension);
    }
  }

  onRemoveForm(formId: string): void {
    this.formDimensions.delete(formId);
    RecentReadFormStore.remove(this.context, formId).catch((err: Error) => {
      console.error('移除最近阅读卡片信息失败:', err);
    });
  }

  private rememberForm(formId: string, dimension: number): void {
    if (!formId) {
      return;
    }
    const normalizedDimension = this.normalizeDimension(dimension);
    this.formDimensions.set(formId, normalizedDimension);
    RecentReadFormStore.save(this.context, formId, normalizedDimension).catch((err: Error) => {
      console.error('保存最近阅读卡片信息失败:', err);
    });
  }

  private updateFormLater(formId: string, dimension: number, reason: string = 'lifecycle'): void {
    if (!formId) {
      return;
    }
    this.updateFormNow(formId, dimension, reason).catch((err: Error) => {
      console.error('更新最近阅读卡片失败:', err);
    });
  }

  private async updateFormNow(formId: string, dimension: number, reason: string): Promise<void> {
    const data = await this.buildData(dimension);
    try {
      await formProvider.updateForm(formId, RecentReadCardUpdater.bindingData(data));
      hilog.info(
        0x0000,
        'recentCard',
        'FormAbility update %{public}s %{public}s %{public}s',
        formId,
        reason,
        data.orderSignature
      );
    } finally {
      RecentReadCardUpdater.closeFormImages(data);
    }
  }

  private async buildData(dimension: number): Promise<RecentReadCardData> {
    // 卡片进程不走 EntryAbility 的启动加载：不先注册主题包，自制主题（pack:<id>）查不到就退回默认主题，
    // 主题封面整个丢掉；固定封面序号不读也会和书架上不是同一张。
    try {
      await ThemePackStore.reloadInstalled(this.context);
    } catch (e) {
      console.warn('卡片加载主题包失败:', e);
    }
    await ShelfCoverSlots.reload(this.context);
    // 书单按“网页解析”开关过滤（关着只留本地书），开关值在 AppStorage 里，卡片进程没人写就当成关，
    // 网络书全被滤掉、卡片显示“暂无最近阅读”。卡片进程可能活过一次主应用里的开关切换，先丢掉本进程的
    // 首选项缓存再读。
    try {
      await preferences.removePreferencesFromCache(this.context, WebParseSettingsStore.STORE_NAME);
      await WebParseSettingsStore.load(this.context);
    } catch (e) {
      console.warn('卡片加载网页解析开关失败:', e);
    }
    return RecentReadCardDataProvider.load(this.context, dimension, this.isDarkMode());
  }

  private getFormId(want: Want): string {
    const value = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
    return typeof value === 'string' ? value : '';
  }

  private getDimension(params?: Record<string, Object>, fallback: number = RECENT_READ_DEFAULT_DIMENSION): number {
    const value = params?.[formInfo.FormParam.DIMENSION_KEY];
    return typeof value === 'number' ? this.normalizeDimension(value) : this.normalizeDimension(fallback);
  }

  private getRememberedDimension(formId: string): number {
    return this.normalizeDimension(this.formDimensions.get(formId) || RECENT_READ_DEFAULT_DIMENSION);
  }

  private normalizeDimension(dimension: number): number {
    return dimension > 0 ? dimension : RECENT_READ_DEFAULT_DIMENSION;
  }

  private getEventAction(message: string): string {
    if (!message) {
      return '';
    }
    try {
      const parsed = JSON.parse(message) as CardEventMessage;
      if (parsed.params && parsed.params.action) {
        return parsed.params.action;
      }
      if (parsed.action === 'message') {
        return '';
      }
      return parsed.action || '';
    } catch (e) {
      return message === 'refresh' ? 'refresh' : '';
    }
  }

  private isDarkMode(): boolean {
    return this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
}

class CardEventMessage {
  action: string = '';
  params: CardEventParams = new CardEventParams();
}

class CardEventParams {
  action: string = '';
}
