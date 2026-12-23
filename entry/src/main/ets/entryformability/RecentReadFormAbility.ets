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
  /** 只在本进程内有效：卡片进程空闲约 10 秒就被系统回收，下次刷新是新进程，这里是空的。 */
  private formDimensions: Map<string, number> = new Map();

  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = this.getFormId(want);
    const dimension = this.getDimension(want.parameters);
    this.rememberForm(formId, dimension);
    this.updateFormLater(formId);
    return RecentReadCardUpdater.bindingData(
      RecentReadCardDataProvider.empty(dimension || RECENT_READ_DEFAULT_DIMENSION, this.isDarkMode())
    );
  }

  onUpdateForm(formId: string, wantParams?: Record<string, Object>): void {
    // 系统定时刷新的参数里没有尺寸，这里多半是 0，留给 resolveDimension 去查。
    this.rememberForm(formId, this.getDimension(wantParams));
    this.updateFormLater(formId);
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(0x0000, 'recentCard', 'Form event %{public}s %{public}s', formId, message);
    const action = this.getEventAction(message);
    if (action && action !== 'refresh') {
      hilog.info(0x0000, 'recentCard', 'Ignore form event %{public}s', action);
      return;
    }
    this.updateFormLater(formId, 'event');
  }

  onSizeChanged(formId: string, newDimension: formInfo.FormDimension): void {
    this.rememberForm(formId, newDimension as number);
    this.updateFormLater(formId);
  }

  onCastToNormalForm(formId: string): void {
    this.updateFormLater(formId);
  }

  onChangeFormVisibility(newStatus: Record<string, number>): void {
    const formIds = Object.keys(newStatus);
    for (const formId of formIds) {
      if (newStatus[formId] !== formInfo.VisibilityType.FORM_VISIBLE) {
        continue;
      }
      this.updateFormLater(formId);
    }
  }

  onRemoveForm(formId: string): void {
    this.formDimensions.delete(formId);
    RecentReadFormStore.remove(this.context, formId).catch((err: Error) => {
      console.error('移除最近阅读卡片信息失败:', err);
    });
  }

  /** 只记系统给出的尺寸；不知道（0）就不记，免得把兜底值当成真的存下来。 */
  private rememberForm(formId: string, dimension: number): void {
    if (!formId || dimension <= 0) {
      return;
    }
    this.formDimensions.set(formId, dimension);
    RecentReadFormStore.save(this.context, formId, dimension).catch((err: Error) => {
      console.error('保存最近阅读卡片信息失败:', err);
    });
  }

  private updateFormLater(formId: string, reason: string = 'lifecycle'): void {
    if (!formId) {
      return;
    }
    this.updateFormNow(formId, reason).catch((err: Error) => {
      console.error('更新最近阅读卡片失败:', err);
    });
  }

  private async updateFormNow(formId: string, reason: string): Promise<void> {
    const dimension = await this.resolveDimension(formId);
    const data = await this.buildData(dimension);
    try {
      await formProvider.updateForm(formId, RecentReadCardUpdater.bindingData(data));
      hilog.info(
        0x0000,
        'recentCard',
        'FormAbility update %{public}s %{public}s dimension=%{public}d %{public}s',
        formId,
        reason,
        dimension,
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

  /** 参数里带的尺寸，没带返回 0。 */
  private getDimension(params?: Record<string, Object>): number {
    const value = params?.[formInfo.FormParam.DIMENSION_KEY];
    return typeof value === 'number' && value > 0 ? value : 0;
  }

  /**
   * 这张卡片的尺寸：本进程记过的 → 问系统 → 上次存下的 → 默认。
   * 不能查不到就直接用默认的 2×4：那会把 2×4 的版式画进 2×2、4×4 的卡片里。
   * 系统排在存储前面，是因为旧版本把兜底的 2×4 存进去过，存储里的值不一定对。
   */
  private async resolveDimension(formId: string): Promise<number> {
    const remembered = this.formDimensions.get(formId) || 0;
    if (remembered > 0) {
      return remembered;
    }
    try {
      const running = await formProvider.getPublishedRunningFormInfoById(formId);
      // 等系统回话的工夫里可能刚收到 onSizeChanged，以它为准。
      const latest = this.formDimensions.get(formId) || 0;
      if (latest > 0) {
        return latest;
      }
      if (running.dimension > 0) {
        this.rememberForm(formId, running.dimension);
        return running.dimension;
      }
    } catch (e) {
      console.warn('查询最近阅读卡片尺寸失败，改用已保存的尺寸:', e);
    }
    const stored = await RecentReadFormStore.dimensionOf(this.context, formId);
    return this.formDimensions.get(formId) || stored || RECENT_READ_DEFAULT_DIMENSION;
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
