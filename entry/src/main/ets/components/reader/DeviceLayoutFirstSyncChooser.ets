import { Context } from '@kit.AbilityKit';
import display from '@ohos.display';
import { AccountSessionStore } from '../../account/AccountSessionStore';
import { CloudSyncCoordinator } from '../../account/CloudSyncCoordinator';
import { CloudSyncStateStore } from '../../account/CloudSyncStateStore';
import { DeviceLayoutService } from '../../account/DeviceLayoutService';
import { DeviceLayoutRecord, DeviceLayoutStore } from '../../account/DeviceLayoutStore';
import { ReaderDeviceLayouts, ReaderLayoutGroups } from '../../core/reader/ReaderDeviceLayout';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { DialogStyle } from '../../theme/DialogStyle';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { ReaderSettingsStore } from '../../utils/ReaderSettingsStore';
import { ReaderLayoutThumbnail } from './ReaderLayoutThumbnail';

/** 新设备第一次同步后问一次用哪台设备的排版；选过或跳过后不再出现。放在 SystemDialogSession 打开的对话框里。 */
@Component
export struct DeviceLayoutFirstSyncChooser {
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  records: DeviceLayoutRecord[] = [];
  onClose: () => void = (): void => {};
  @State selectedId: string = '';
  @State applying: boolean = false;

  /** 该问时返回可选的设备，不用问时返回空数组。页面显示、同步完成时都可以调。 */
  static async choices(context: Context): Promise<DeviceLayoutRecord[]> {
    if (!AccountSessionStore.isLoggedIn() || CloudSyncCoordinator.isRunning()) return [];
    const userId = AccountSessionStore.account().userId;
    return await DeviceLayoutService.firstSyncChoices(context, userId,
      await CloudSyncStateStore.deviceId(context, userId));
  }

  /** 点蒙层或返回关掉对话框，等同“先用默认的”。 */
  static async skip(context: Context): Promise<void> {
    if (AccountSessionStore.isLoggedIn()) {
      await DeviceLayoutStore.clearAsk(context, AccountSessionStore.account().userId);
    }
  }

  private screenWidth(): number {
    try {
      return this.getUIContext().px2vp(display.getDefaultDisplaySync().width);
    } catch (e) {
      return 360;
    }
  }

  aboutToAppear(): void {
    this.selectedId = this.records.length > 0 ? this.records[0].deviceId : '';
  }

  private async finish(apply: boolean): Promise<void> {
    if (this.applying) return;
    this.applying = true;
    const context = getContext(this);
    try {
      const record = this.records.find((item: DeviceLayoutRecord): boolean => item.deviceId === this.selectedId);
      if (apply && record) {
        const settings = await ReaderSettingsStore.load(context);
        const ui = this.getUIContext();
        const tooWide = ReaderDeviceLayouts.marginTooWide(
          DeviceLayoutService.valuesOf(settings, DeviceLayoutService.fonts(settings)), record.layout.layout,
          this.screenWidth(), ui.fp2px(100) / Math.max(1, ui.vp2px(100)));
        await DeviceLayoutService.apply(context, record.name, record.layout,
          ReaderLayoutGroups.of(true, !tooWide, true), await DeviceLayoutService.otherThemes(context, record.layout));
        HdsFeedback.showToast(tooWide ? '已用到本机；它的边距在这块屏幕上太宽，没有换' : '已用到本机');
      }
      await DeviceLayoutFirstSyncChooser.skip(context);
      this.onClose();
    } catch (e) {
      console.warn('换用设备排版失败:', e);
      HdsFeedback.showToast('没有换成，请稍后重试');
    } finally {
      this.applying = false;
    }
  }

  @Builder
  choice(record: DeviceLayoutRecord) {
    Row({ space: AppSpacing.LG }) {
      Stack() {
        ReaderLayoutThumbnail({ layout: record.layout.layout, deviceKind: record.layout.deviceKind,
          boxWidth: 62, boxHeight: 56 })
      }
      .width(62)
      .height(56)

      Column({ space: AppSpacing.XS }) {
        Text(record.name)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${ReaderDeviceLayouts.kindLabel(record.layout.deviceKind)} · 字号 ${record.layout.layout.fontSize} · ` +
          ReaderDeviceLayouts.timeLabel(record.layout.updatedAt, Date.now()))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.selectedId === record.deviceId) {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
          .fontSize(22)
          .fontColor([ThemeRuntime.accentColor(this.appDarkMode)])
      } else {
        SymbolGlyph($r('sys.symbol.circle'))
          .fontSize(22)
          .fontColor([ThemeRuntime.subTextColor(this.appDarkMode)])
      }
    }
    .width('100%')
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.selectedId === record.deviceId ? DialogStyle.fill('primary', this.appDarkMode) :
      DialogStyle.rowFill(this.appDarkMode))
    .accessibilityGroup(true)
    .accessibilitySelected(this.selectedId === record.deviceId)
    .onClick(() => { this.selectedId = record.deviceId; })
  }

  build() {
    Column({ space: AppSpacing.XL }) {
      Text('用哪台设备的排版？')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
      Text(`云端存着 ${this.records.length} 台设备的排版，选一台给这台设备用。以后也能在“各设备排版”里换。`)
        .fontSize(AppFontSize.BODY)
        .lineHeight(20)
        .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
        .width('100%')
      Scroll() {
        Column({ space: AppSpacing.MD }) {
          ForEach(this.records, (record: DeviceLayoutRecord) => {
            this.choice(record)
          }, (record: DeviceLayoutRecord) => record.deviceId)
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: 280 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      Row({ space: AppSpacing.LG }) {
        Button('先用默认的', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(DialogStyle.BUTTON_HEIGHT)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(DialogStyle.text('cancel', this.appDarkMode))
          .enabled(!this.applying)
          .onClick(() => { this.finish(false); })
        Button('用这台', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(DialogStyle.BUTTON_HEIGHT)
          .borderRadius(ThemeRuntime.buttonRadius())
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .enabled(!this.applying && !!this.selectedId)
          .onClick(() => { this.finish(true); })
      }
      .width('100%')
    }
    .constraintSize({ maxWidth: 360 })
    .padding(AppSpacing.XXL)
  }
}
