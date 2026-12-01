import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';

/** 多选底栏的一个操作。key 交给 onAction 区分；更多菜单由页面自己挂在底栏外层（Placement.TopRight）。 */
export class MultiSelectBarAction {
  key: string = '';
  label: string = '';
  icon: Resource = $r('sys.symbol.more');
  enabled: boolean = true;
  danger: boolean = false;

  static of(key: string, label: string, icon: Resource, enabled: boolean, danger: boolean = false): MultiSelectBarAction {
    const action = new MultiSelectBarAction();
    action.key = key;
    action.label = label;
    action.icon = icon;
    action.enabled = enabled;
    action.danger = danger;
    return action;
  }
}

/**
 * 各页多选模式共用的底部操作栏：图标在上、文字在下，宽度均分，卡片底色加顶部分隔线。
 * 顺序约定：正向操作（启用、置顶）→ 分组、合并 → 分享、导出 → 删除 → 更多；最多 4 个操作加“更多”。
 * 删除用 danger 标红；不可用时 38% 透明且点不动。
 *
 * 操作列表走 @Prop：页面在 build 里每次重新算出 actions（含 enabled、文字），选中变化时底栏跟着刷新。
 * 不要改回按值传参的 @Builder——那样 enabled 只取首次建出时的值，进多选时没选东西，按钮会一直灰着。
 */
@Component
export struct MultiSelectActionBar {
  /** 内容区高度（不含底部小白条留白），页面据此给列表留底。 */
  static readonly HEIGHT: number = 57;

  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @Prop actions: MultiSelectBarAction[] = [];
  /** 底部小白条高度；底栏贴屏幕底边时传 navBarHeight。 */
  @Prop bottomInset: number = 0;
  /** 阅读器面板这类自带配色的地方传自己的颜色；为空时用应用主题色。 */
  @Prop textColor: string = '';
  @Prop barColor: string = '';
  @Prop lineColor: string = '';
  onAction: (key: string) => void = () => {};

  build() {
    Column() {
      Divider()
        .strokeWidth(0.5)
        .color(this.resolvedLineColor())
      Row() {
        ForEach(this.actions, (action: MultiSelectBarAction) => {
          this.actionItem(action)
        }, (action: MultiSelectBarAction) => `${action.key}_${action.label}_${action.enabled}_${action.danger}`)
      }
      .width('100%')
      .height(MultiSelectActionBar.HEIGHT - 0.5)
      .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
      .justifyContent(FlexAlign.SpaceAround)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ bottom: this.bottomInset })
    .backgroundColor(this.resolvedBarColor())
  }

  @Builder
  actionItem(action: MultiSelectBarAction) {
    Column({ space: AppSpacing.XXS }) {
      SymbolGlyph(action.icon)
        .fontSize(22)
        .fontColor([this.itemColor(action)])
      Text(action.label)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.itemColor(action))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .constraintSize({ maxWidth: 96 })
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .opacity(action.enabled ? 1 : 0.38)
    .enabled(action.enabled)
    .accessibilityGroup(true)
    .accessibilityText(action.label)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick(() => {
      if (action.enabled) this.onAction(action.key);
    })
  }

  itemColor(action: MultiSelectBarAction): string {
    if (action.danger) return ThemeRuntime.dangerColor(this.appDarkMode);
    return this.textColor || this.themed(ThemeRuntime.primaryTextColor(this.appDarkMode));
  }

  resolvedBarColor(): string {
    return this.barColor || this.themed(ThemeRuntime.cardColor(this.appDarkMode));
  }

  resolvedLineColor(): string {
    return this.lineColor || this.themed(ThemeRuntime.dividerColor(this.appDarkMode));
  }

  /** 读一下 themeRevision，换主题时底栏重新取色。 */
  private themed(color: string): string {
    return this.themeRevision >= 0 ? color : color;
  }
}
