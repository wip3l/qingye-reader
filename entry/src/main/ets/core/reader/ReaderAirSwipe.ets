/**
 * 识别系统“隔空滑动屏幕”（设置 › 系统 › 快捷启动和手势）。系统没有给应用开放接口，只是认出手势后替用户在屏幕上
 * 模拟一次竖滑，所以上下滚动的页面本来就能用，左右翻页的页面要自己认出这次竖滑再翻页。
 *
 * 触摸事件里没有“这是模拟的”标记：TouchObject.id 取的是原始编号，模拟的竖滑和第一根手指一样是 0。能分辨的是轨迹——
 * 模拟的滑动从头到尾横坐标一点不变，约 0.3 秒走完屏高的三分之一；手指滑这么长总会偏出一两个像素。
 * 手指偶尔滑得一样直时也按上滑、下滑翻页，不会有别的后果。
 */
export class ReaderAirSwipe {
  /** 横向偏出这么多就不是模拟的滑动（vp，不到一个像素）。 */
  private static readonly STRAIGHT: number = 0.1;
  /** 竖着至少滑这么远（vp）：手机横屏时屏高只有 360vp 左右，三分之一约 120vp。 */
  private static readonly MIN_DISTANCE: number = 80;
  /** 按下到抬起最长多久（毫秒）：模拟的滑动一步约 20 像素，屏幕越高走得越久。慢慢往下拉是加书签，不归这里管。 */
  private static readonly MAX_DURATION: number = 800;
  private static readonly MIN_MOVES: number = 3;

  private tracking: boolean = false;
  private startX: number = 0;
  private startY: number = 0;
  private startAt: number = 0;
  private moves: number = 0;

  /** 交给它一段触摸里的每个事件；抬手时认出是隔空滑动就返回翻页方向（上滑 1 下一页，下滑 -1 上一页），否则返回 0。 */
  observe(event: TouchEvent, enabled: boolean): number {
    const point = event.changedTouches && event.changedTouches.length > 0 ? event.changedTouches[0] :
      (event.touches && event.touches.length > 0 ? event.touches[0] : undefined);
    const now = event.timestamp / 1000000;
    if (event.type === TouchType.Down) {
      this.tracking = enabled && !!point && (!event.touches || event.touches.length <= 1);
      if (point) {
        this.startX = point.windowX;
        this.startY = point.windowY;
      }
      this.startAt = now;
      this.moves = 0;
      return 0;
    }
    if (!this.tracking) return 0;
    if (!enabled || !point || event.type === TouchType.Cancel || (event.touches && event.touches.length > 1) ||
      Math.abs(point.windowX - this.startX) > ReaderAirSwipe.STRAIGHT ||
      now - this.startAt > ReaderAirSwipe.MAX_DURATION) {
      this.tracking = false;
      return 0;
    }
    if (event.type === TouchType.Move) {
      this.moves++;
      return 0;
    }
    if (event.type !== TouchType.Up) return 0;
    const distance = point.windowY - this.startY;
    if (this.moves < ReaderAirSwipe.MIN_MOVES || Math.abs(distance) < ReaderAirSwipe.MIN_DISTANCE) return 0;
    return distance < 0 ? 1 : -1;
  }

  /**
   * 到目前为止还可能是隔空滑动：这时先别按手指拖动处理（下拉加书签、跟手卷页）。抬手后保持到下一次按下，
   * 滑动手势的结束回调比抬手晚到时也认得出来。offsetX 是滑动手势自己算的横向位移，它可能比触摸事件先到。
   */
  pending(offsetX: number): boolean {
    return this.tracking && Math.abs(offsetX) <= ReaderAirSwipe.STRAIGHT;
  }
}
