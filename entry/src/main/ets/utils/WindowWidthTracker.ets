import { window } from '@kit.ArkUI';

export type WindowWidthDeltaHandler = (deltaVp: number) => void;

/**
 * 横竖屏翻转、折叠屏开合时提前报出窗口宽度的变化量（vp）。
 *
 * 组件的 onAreaChange 要等按新尺寸排完版才报，按宽度算列数的格子第一帧仍是旧列数，下一帧才换，
 * 看起来就是列数闪一下。窗口尺寸回调先于那次排版到达，页面拿“上次量到的宽度 + 窗口变化量”
 * 先改列数，第一帧就按新列数排；之后 onAreaChange 量到的真实宽度仍以它为准。
 */
export class WindowWidthTracker {
  private uiContext: UIContext;
  private onDelta: WindowWidthDeltaHandler;
  private targetWindow: window.Window | null = null;
  private lastWidthVp: number = 0;
  private sizeListener = (size: window.Size): void => this.handleSize(size);

  constructor(uiContext: UIContext, onDelta: WindowWidthDeltaHandler) {
    this.uiContext = uiContext;
    this.onDelta = onDelta;
  }

  start(): void {
    if (this.targetWindow) return;
    try {
      const win = window.findWindow(this.uiContext.getWindowName() || '');
      this.lastWidthVp = this.uiContext.px2vp(win.getWindowProperties().windowRect.width);
      win.on('windowSizeChange', this.sizeListener);
      this.targetWindow = win;
    } catch (_error) {
      // 取不到窗口时只靠 onAreaChange，换列数会晚一帧。
    }
  }

  stop(): void {
    if (!this.targetWindow) return;
    try {
      this.targetWindow.off('windowSizeChange', this.sizeListener);
    } catch (_error) {
    }
    this.targetWindow = null;
  }

  private handleSize(size: window.Size): void {
    const width = this.uiContext.px2vp(size.width);
    if (width <= 0) return;
    const delta = width - this.lastWidthVp;
    this.lastWidthVp = width;
    if (Math.abs(delta) >= 1) this.onDelta(delta);
  }
}
