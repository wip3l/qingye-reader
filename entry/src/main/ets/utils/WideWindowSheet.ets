/**
 * 宽窗口里半模态的弹出形态。bindSheet 不写 preferType 时系统按窗口宽度自己换：600vp 起是居中小窗，840vp 起是宽 360 的
 * 跟手小弹窗，挡位和拖动条都不起作用，内容又小又不好点。这里按窗口形状指定：横着的宽窗口靠右、占满整个高度，
 * 竖着的宽窗口是限宽的底部面板，不到 600vp 仍是系统默认的底部面板。
 */
export class WideWindowSheet {
  /** 不够宽，照系统默认的底部面板。 */
  static readonly NARROW: number = 0;
  static readonly SIDE: number = 1;
  static readonly BOTTOM: number = 2;
  /** 系统在这个宽度以内只支持底部和全屏两种。 */
  private static readonly WIDE_FROM: number = 600;
  private static readonly SIDE_MIN: number = 360;
  private static readonly SIDE_MAX: number = 440;
  private static readonly BOTTOM_MAX: number = 720;
  /** 侧栏没有拖动条，内容要自己离开顶边的距离。 */
  private static readonly SIDE_TOP_GAP: number = 14;

  /** width、height 是窗口的宽高（vp），没量到时传 0。 */
  static form(width: number, height: number): number {
    if (!(width > WideWindowSheet.WIDE_FROM) || !(height > 0)) return WideWindowSheet.NARROW;
    return width > height ? WideWindowSheet.SIDE : WideWindowSheet.BOTTOM;
  }

  static isWide(width: number, height: number): boolean {
    return WideWindowSheet.form(width, height) !== WideWindowSheet.NARROW;
  }

  /** 侧栏不到窗口的一半，双页时左页整页露着；底部面板太宽时一行字过长。 */
  static panelWidth(width: number, height: number): number {
    return WideWindowSheet.form(width, height) === WideWindowSheet.SIDE ?
      Math.max(WideWindowSheet.SIDE_MIN, Math.min(WideWindowSheet.SIDE_MAX, Math.round(width * 0.49))) :
      Math.min(WideWindowSheet.BOTTOM_MAX, width);
  }

  static topGap(width: number, height: number): number {
    return WideWindowSheet.form(width, height) === WideWindowSheet.SIDE ? WideWindowSheet.SIDE_TOP_GAP : 0;
  }

  /** 给 bindSheet 的选项补上形态和宽度；侧栏固定整高，选项里的高度、挡位、拖动条由系统忽略。 */
  static apply(options: SheetOptions, width: number, height: number): SheetOptions {
    const form = WideWindowSheet.form(width, height);
    if (form === WideWindowSheet.NARROW) return options;
    options.preferType = form === WideWindowSheet.SIDE ? SheetType.SIDE : SheetType.BOTTOM;
    options.width = WideWindowSheet.panelWidth(width, height);
    return options;
  }
}
