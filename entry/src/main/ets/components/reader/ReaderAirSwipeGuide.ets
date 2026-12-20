import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { ReaderSettingActionRow } from './ReaderSettingRows';
import { SystemDialogSession } from '../../utils/SystemDialogSession';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { DialogStyle } from '../../theme/DialogStyle';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';

/** 设备有没有系统“隔空滑动屏幕”。应用读不到系统里的开关状态，只能判断设备带不带这个能力。 */
export class ReaderAirSwipeSupport {
  private static readonly SYSCAP: string = 'SystemCapability.Swing.SwingService';

  static available(): boolean {
    try {
      return canIUse(ReaderAirSwipeSupport.SYSCAP);
    } catch (_) {
      return false;
    }
  }
}

/**
 * 阅读设置里的“隔空滑动翻页”说明行。应用里没有开关：总开关在系统设置，滚动阅读时系统模拟的就是普通滑动，
 * 应用关不掉。小说、漫画、EPUB 文件排版三处面板共用；调用方先用 ReaderAirSwipeSupport.available() 判断要不要显示。
 */
@Component
export struct ReaderAirSwipeGuideRow {
  @Prop textColor: string = '#000000';
  @Prop subTextColor: string = '#666666';
  @Prop buttonColor: string = '#0A59F7';
  @Prop buttonTextColor: string = '#FFFFFF';
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  private dialog: SystemDialogSession = new SystemDialogSession();

  aboutToDisappear(): void {
    this.dialog.close(this.getUIContext());
  }

  @Builder
  guideContent() {
    ReaderAirSwipeGuideContent({
      onDone: (): void => this.dialog.close(this.getUIContext())
    })
  }

  openGuide(): void {
    this.dialog.open(this.getUIContext(), (): void => {
      this.guideContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示隔空滑动翻页说明失败:'
    });
  }

  build() {
    ReaderSettingActionRow({
      title: '隔空滑动翻页',
      description: '不碰屏幕也能翻页，要先在系统里打开“隔空滑动屏幕”',
      actionText: '怎么用',
      textColor: this.textColor,
      subTextColor: this.subTextColor,
      buttonColor: this.buttonColor,
      buttonTextColor: this.buttonTextColor,
      onAction: (): void => this.openGuide()
    })
  }
}

/** 说明弹窗内容：两个手势的做法、系统开关的位置（配合系统自定义对话框使用，表面材质由系统渲染）。 */
@Component
export struct ReaderAirSwipeGuideContent {
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  /** 中间说明区最多多高（vp）。系统弹窗只裁掉超出的部分，不会替里面的滚动区限高，横屏时按钮会被挤出去。 */
  @State bodyMaxHeight: number = ReaderAirSwipeGuideContent.BODY_FULL_HEIGHT;
  onDone: () => void = (): void => {};
  private static readonly BODY_FULL_HEIGHT: number = 420;
  private static readonly BODY_MIN_HEIGHT: number = 80;
  /** 标题、按钮和各处留白占的高度。 */
  private static readonly CHROME_HEIGHT: number = 142;
  /** 弹窗最高占窗口的比例：系统按去掉状态栏后的九成算，这里再留一点给放大的字体。 */
  private static readonly WINDOW_RATIO: number = 0.76;
  private hostWindow: window.Window | null = null;
  private sizeListener = (size: window.Size): void => this.fitHeight(size.height);

  aboutToAppear(): void {
    try {
      const win = window.findWindow(this.getUIContext().getWindowName() || '');
      this.fitHeight(win.getWindowProperties().windowRect.height);
      win.on('windowSizeChange', this.sizeListener);
      this.hostWindow = win;
    } catch (_error) {
      // 取不到窗口时按竖屏的高度显示。
    }
  }

  aboutToDisappear(): void {
    try {
      this.hostWindow?.off('windowSizeChange', this.sizeListener);
    } catch (_error) {
    }
    this.hostWindow = null;
  }

  private fitHeight(windowHeightPx: number): void {
    const room = this.getUIContext().px2vp(windowHeightPx) * ReaderAirSwipeGuideContent.WINDOW_RATIO -
      ReaderAirSwipeGuideContent.CHROME_HEIGHT;
    this.bodyMaxHeight = Math.max(ReaderAirSwipeGuideContent.BODY_MIN_HEIGHT,
      Math.min(ReaderAirSwipeGuideContent.BODY_FULL_HEIGHT, room));
  }

  /** 系统没有公开直达“快捷启动和手势”的入口，只能打开设置首页；弹窗留着，切回来还能对照路径和手势。 */
  async openSystemSettings(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.startAbility({
        bundleName: 'com.huawei.hmos.settings',
        abilityName: 'com.huawei.hmos.settings.MainAbility'
      });
    } catch (error) {
      console.error('打开系统设置失败:', error);
      HdsFeedback.showToast('没能打开系统设置，请按上面的路径手动进入');
    }
  }

  /** 一个手势：上面是手和挥动方向，下面写做法。up 为向上挥（手背朝屏幕，手倒过来画）。 */
  @Builder
  gestureCard(up: boolean) {
    Column() {
      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.hand_raised_fingers_spread'))
          .fontSize(64)
          .fontWeight(300)
          .fontColor([ThemeRuntime.accentColor(this.appDarkMode)])
          .scale({ x: 1, y: up ? -1 : 1 })
        Column() {
          ForEach(up ? [1, 0.55, 0.25] : [0.25, 0.55, 1], (opacity: number) => {
            SymbolGlyph(up ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor([ThemeRuntime.accentColor(this.appDarkMode)])
              .opacity(opacity)
              .height(13)
          }, (opacity: number): string => `${up}_${opacity}`)
        }
      }
      .width('100%')
      .height(120)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .borderRadius(20)
      .linearGradient({
        angle: 165,
        colors: [[ThemeRuntime.accentSurfaceColor(this.appDarkMode), 0], [ThemeRuntime.softFillColor(this.appDarkMode), 1]]
      })
      .accessibilityLevel('no')

      Text(up ? '下一页' : '上一页')
        .fontSize(AppFontSize.BODY_LARGE)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
        .margin({ top: AppSpacing.MD })
      Text(up ? '手背朝屏幕，指尖朝下\n向上挥' : '手心朝屏幕，指尖朝上\n向下挥')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
        .textAlign(TextAlign.Center)
        .lineHeight(18)
        .margin({ top: AppSpacing.XXS })
    }
    .layoutWeight(1)
  }

  build() {
    Column({ space: AppSpacing.XL }) {
      Text('隔空滑动翻页')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
        .width('100%')
        .textAlign(TextAlign.Center)

      // 横屏、分屏时高度不够，中间这段可以滚动，标题和按钮始终看得到。
      Scroll() {
        Column({ space: AppSpacing.LG }) {
          Row({ space: AppSpacing.LG }) {
            this.gestureCard(true)
            this.gestureCard(false)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Text('离屏幕 20–40 厘米稍停，等屏幕上方出现提示图标后再挥。光线暗时可能认不出来。')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
            .lineHeight(19)
            .width('100%')

          Column({ space: AppSpacing.XS }) {
            Text('先在系统里打开')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
            Text('设置 › 系统 › 快捷启动和手势 › 隔空滑动屏幕')
              .fontSize(AppFontSize.BODY)
              .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
              .lineHeight(21)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: 10, bottom: 10 })
          .borderRadius(16)
          .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: this.bodyMaxHeight })
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.None)

      Row({ space: AppSpacing.LG }) {
        Button('知道了')
          .layoutWeight(1)
          .height(DialogStyle.BUTTON_HEIGHT)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(DialogStyle.text('cancel', this.appDarkMode))
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .onClick((): void => this.onDone())
        Button('打开系统设置')
          .layoutWeight(1)
          .height(DialogStyle.BUTTON_HEIGHT)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
          .onClick((): void => {
            this.openSystemSettings();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: AppSpacing.XXL, right: AppSpacing.XXL, top: AppSpacing.XXXL, bottom: AppSpacing.XXL })
  }
}
