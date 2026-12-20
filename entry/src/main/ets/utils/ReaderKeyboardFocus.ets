import { UIContext } from '@kit.ArkUI';

/**
 * 外接键盘的按键只送给有焦点的组件。页面打开、菜单或面板收起后，把焦点放回阅读页里常驻的
 * ReaderKeyboardFocusAnchor；不要对着整页容器要焦点，容器里没有能获焦的子节点时会失败。
 */
export class ReaderKeyboardFocus {
  private timer: number = -1;
  private readonly tag: string;

  constructor(tag: string) {
    this.tag = tag;
  }

  /** 等收起的面板从界面上移除后再要焦点；到时再问一次 allowed，免得抢走刚打开的面板或输入框的焦点。 */
  restore(uiContext: UIContext, anchorId: string, allowed: () => boolean): void {
    this.cancel();
    if (!allowed()) return;
    this.timer = setTimeout((): void => {
      this.timer = -1;
      if (!allowed()) return;
      try {
        uiContext.getFocusController().requestFocus(anchorId);
      } catch (error) {
        console.warn(`[${this.tag}] 恢复正文键盘焦点失败:`, error);
      }
    }, 16);
  }

  cancel(): void {
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
  }
}
