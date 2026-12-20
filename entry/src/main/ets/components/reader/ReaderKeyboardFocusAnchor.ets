/**
 * 阅读页的键盘焦点落脚点：一个看不见、不接触摸、一直挂着的节点。
 *
 * 按键只送给有焦点的节点，再逐层往上交给阅读页的 onKeyPreIme。阅读页本身是容器，内部没有能获焦的子节点时，
 * 写了 focusable(true) 也拿不到焦点；正文里能获焦的只有点击层、按钮这些随时会移除的节点（加载、换章、开菜单），
 * 它们一移除焦点就退回页面根，之后键盘翻页一直没反应，直到再点一下屏幕。
 */
@Component
export struct ReaderKeyboardFocusAnchor {
  anchorId: string = '';
  /** 页面第一次显示时就把焦点放在这里。 */
  initialFocus: boolean = false;

  build() {
    // 用 Text：空的容器即使 focusable(true) 也不能获焦。
    Text('')
      .id(this.anchorId)
      .width(1)
      .height(1)
      .position({ x: 0, y: 0 })
      .focusable(true)
      .defaultFocus(this.initialFocus)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}
