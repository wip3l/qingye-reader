import { MembershipBadge } from './MembershipBadge';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { AdaptiveSwitch } from '../AdaptiveSwitch';
import { SettingsFocus } from '../../utils/SettingsFocus';

/**
 * 设置页卡片里的一行：左侧标题和说明，右侧控件用尾随闭包传入。
 *   SettingRow({ title: '搜索并发数', description: '…' }) { this.stepper() }
 * 只是开关或跳转时直接用下面的 SettingSwitchRow、SettingNavRow。
 */
@Component
export struct SettingRow {
  @Prop title: string = '';
  @Prop minimumMembership: string = '';
  @Prop description: string = '';
  /** 行底部的细分隔线；卡片最后一行可以关掉。 */
  @Prop showDivider: boolean = true;
  /** 不传时用主题的主文字色；危险操作可以传危险色。 */
  @Prop titleColor?: ResourceColor;
  /** 行首图标，用在作为入口的行上；普通设置项不传。 */
  @Prop icon?: Resource;
  /** 行首的序号圆点，用在几行有先后顺序的地方（如封面来源的取用顺序）；不传不显示。 */
  @Prop badge: string = '';
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  /** 从设置搜索跳来时，这一行的定位 id 与闪烁状态。 */
  @State focusId: string = '';
  @State focusFlash: boolean = false;
  onTap: () => void = () => {
  };
  @BuilderParam trailing: () => void = this.emptySlot;

  @Builder
  emptySlot() {
  }

  aboutToAppear(): void {
    if (!SettingsFocus.claim(this.title)) return;
    this.focusId = `settings_focus_${Date.now()}`;
    const scroller = SettingsFocus.takeScroller();
    setTimeout(() => {
      const delay = SettingsFocus.scrollIntoView(this.getUIContext(), this.focusId, scroller, this.statusBarHeight);
      setTimeout(() => SettingsFocus.flash((on: boolean) => { this.focusFlash = on; }), delay);
    }, SettingsFocus.SETTLE_MS);
  }

  build() {
    Row() {
      if (this.icon !== undefined) {
        Stack() {
          SymbolGlyph(this.icon)
            .fontSize(18)
            .fontColor([ThemeRuntime.accentColor(this.appDarkMode)])
        }
        .width(32)
        .height(32)
        .borderRadius(9)
        .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        .margin({ right: AppSpacing.LG })
      }
      if (this.badge) {
        Text(this.badge)
          .fontSize(AppFontSize.CAPTION)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
          .textAlign(TextAlign.Center)
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
          .margin({ right: AppSpacing.MD })
      }
      Column() {
        Row({ space: AppSpacing.XS }) {
          Text(this.title)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.titleColor !== undefined ? this.titleColor :
              ThemeRuntime.primaryTextColor(this.appDarkMode))
            .flexShrink(1)
          if (this.minimumMembership) {
            MembershipBadge({ sku: this.minimumMembership })
          }
        }
        if (this.description) {
          Text(this.description)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
            .margin({ top: AppSpacing.XS })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      this.trailing()
    }
    .width('calc(100% - 32vp)')
    .constraintSize({ minHeight: 64 })
    .padding({ top: AppSpacing.MD, bottom: AppSpacing.MD })
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
    .border({ width: { bottom: this.showDivider ? 0.5 : 0 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
    .alignItems(VerticalAlign.Center)
    .id(this.focusId)
    .borderRadius(this.focusId ? 10 : 0)
    .backgroundColor(this.focusFlash ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) : Color.Transparent)
    .onClick(() => this.onTap())
  }
}

/** 带开关的设置行。 */
@Component
export struct SettingSwitchRow {
  @Prop title: string = '';
  @Prop minimumMembership: string = '';
  @Prop description: string = '';
  @Prop isOn: boolean = false;
  @Prop switchEnabled: boolean = true;
  @Prop showDivider: boolean = true;
  onChange: (isOn: boolean) => void = (_isOn: boolean) => {
  };

  build() {
    SettingRow({ title: this.title, minimumMembership: this.minimumMembership, description: this.description, showDivider: this.showDivider }) {
      AdaptiveSwitch({
        isOn: this.isOn,
        switchEnabled: this.switchEnabled,
        accessibilityLabel: this.title,
        onChange: (isOn: boolean) => this.onChange(isOn)
      })
        .opacity(this.switchEnabled ? 1 : 0.45)
    }
  }
}

/** 点击后跳转或弹出操作的设置行，右侧显示可选的当前值和箭头。 */
@Component
export struct SettingNavRow {
  @Prop title: string = '';
  @Prop minimumMembership: string = '';
  @Prop description: string = '';
  /** 显示在箭头左侧的当前值，可不传。 */
  @Prop value: string = '';
  @Prop showDivider: boolean = true;
  @Prop titleColor?: ResourceColor;
  @Prop icon?: Resource;
  @Prop badge: string = '';
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  onTap: () => void = () => {
  };

  build() {
    SettingRow({ title: this.title, minimumMembership: this.minimumMembership, description: this.description, showDivider: this.showDivider,
      titleColor: this.titleColor, icon: this.icon, badge: this.badge, onTap: () => this.onTap() }) {
      Row({ space: AppSpacing.XS }) {
        if (this.value) {
          Text(this.value)
            .fontSize(AppFontSize.BODY)
            .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([ThemeRuntime.subTextColor(this.appDarkMode)])
      }
      .margin({ left: AppSpacing.MD })
    }
  }
}

/**
 * 按阅读类型多选的设置行：标题下面一排胶囊，点一下开关一类，全不选即关闭。
 * scope 是类型位掩码，labels 与 values 一一对应（见 ReaderInputKind）。
 */
@Component
export struct SettingScopeRow {
  @Prop title: string = '';
  @Prop description: string = '';
  @Prop scope: number = 0;
  @Prop labels: string[] = [];
  @Prop values: number[] = [];
  @Prop showDivider: boolean = true;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @State focusId: string = '';
  @State focusFlash: boolean = false;
  onToggle: (value: number, on: boolean) => void = (_value: number, _on: boolean) => {
  };

  aboutToAppear(): void {
    if (!SettingsFocus.claim(this.title)) return;
    this.focusId = `settings_focus_${Date.now()}`;
    const scroller = SettingsFocus.takeScroller();
    setTimeout(() => {
      const delay = SettingsFocus.scrollIntoView(this.getUIContext(), this.focusId, scroller, this.statusBarHeight);
      setTimeout(() => SettingsFocus.flash((on: boolean) => { this.focusFlash = on; }), delay);
    }, SettingsFocus.SETTLE_MS);
  }

  private isOn(value: number): boolean {
    return (this.scope & value) !== 0;
  }

  build() {
    Column() {
      Text(this.title)
        .fontSize(AppFontSize.BODY_LARGE)
        .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
      if (this.description) {
        Text(this.description)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS })
      }
      Row({ space: AppSpacing.SM }) {
        ForEach(this.values, (value: number, index: number) => {
          Row({ space: 4 }) {
            if (this.isOn(value)) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(14)
                .fontColor([ThemeRuntime.selectedChipTextColor(this.appDarkMode)])
            }
            Text(this.labels[index] ?? '')
              .fontSize(AppFontSize.BODY)
              .fontColor(this.isOn(value) ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
                ThemeRuntime.primaryTextColor(this.appDarkMode))
          }
          .height(32)
          .padding({ left: 14, right: 14 })
          .borderRadius(16)
          .backgroundColor(this.isOn(value) ? ThemeRuntime.selectedChipColor(this.appDarkMode) : Color.Transparent)
          .border({ width: this.isOn(value) ? 0 : 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
          .accessibilityText(`${this.title}：${this.labels[index] ?? ''}${this.isOn(value) ? '，已开启' : '，已关闭'}`)
          .onClick(() => this.onToggle(value, !this.isOn(value)))
        }, (value: number) => `${value}`)
      }
      .margin({ top: AppSpacing.MD })
    }
    .width('calc(100% - 32vp)')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: AppSpacing.MD, bottom: AppSpacing.MD })
    .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
    .border({ width: { bottom: this.showDivider ? 0.5 : 0 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
    .id(this.focusId)
    .borderRadius(this.focusId ? 10 : 0)
    .backgroundColor(this.focusFlash ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) : Color.Transparent)
  }
}
