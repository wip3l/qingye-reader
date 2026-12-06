/**
 * 阅读页是否正在自动滚动。自动滚动每一帧都要准时出，而缓存全文的每一章都有一段只能在界面线程上做的解析
 * （整页 HTML 过一遍正文规则），两边同时跑时滚动会一顿一顿。
 *
 * 缓存任务在两章之间调用 breathe()：平时只让出一次事件循环；阅读页正在自动滚动时多歇一会儿，把连续的掉帧
 * 稀释成偶尔一下。缓存不会停，只是变慢，自动滚动一停就恢复原速。
 */
export class ReaderSmoothMotion {
  /** 自动滚动期间两章之间的间隔。 */
  private static readonly BUSY_PAUSE_MS: number = 700;
  private static autoScrolling: boolean = false;

  static setAutoScrolling(active: boolean): void {
    ReaderSmoothMotion.autoScrolling = active;
  }

  static breathe(): Promise<void> {
    const delay = ReaderSmoothMotion.autoScrolling ? ReaderSmoothMotion.BUSY_PAUSE_MS : 0;
    return new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, delay);
    });
  }
}
