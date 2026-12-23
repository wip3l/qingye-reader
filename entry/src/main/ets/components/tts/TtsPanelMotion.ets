import { curves } from '@kit.ArkUI';

/**
 * 播放面板从胶囊/伴生条展开到全屏的动效状态，作为宿主页的 @State 对象使用。
 *
 * 外框位置、尺寸、圆角，内容缩放，书架压暗，封面飞行都按 progress 线性取值，
 * 所以只要用弹簧把 progress 从 0 推到 1，系统就在渲染侧逐帧插值所有属性；拖动时直接写 progress。
 * 面板内容固定按全屏排版，只随外框整体缩放，展开过程中不重新排版。
 */
export class TtsPanelMotionState {
  /** 要展开（目标状态）；返回键、目录半模态都看它。 */
  open: boolean = false;
  /** 外框进度：0 是起点（伴生条、胶囊），1 是全屏。 */
  progress: number = 0;
  /** 面板层是否显示：展开开始时置 true，收起动画结束才置 false。 */
  shown: boolean = false;
  /** 完全展开并停住：飞行封面交还面板自己的封面，起点控件不再占触摸。 */
  resting: boolean = false;
  /** 展开已静止：面板正文从当前句附近的一小段换成完整前后文。收起结束才复位。 */
  settled: boolean = false;
  /** 进度条、播放键、操作行三组弹入。 */
  stepIn: boolean = false;
  /** 起点控件（伴生条）的不透明度：展开时先淡出，收起快结束时淡回。 */
  sourceFade: number = 1;
  /** 飞行封面的终点：面板里封面的位置、大小、圆角（面板坐标，全开时就是屏幕坐标）。 */
  heroX: number = 0;
  heroY: number = 0;
  heroWidth: number = 0;
  heroHeight: number = 0;
  heroRadius: number = 6;
}

/** 外框起点：起点控件在屏幕上的位置和圆角。 */
export class TtsPanelMotionRect {
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
  radius: number = 0;
}

/**
 * 驱动 TtsPanelMotionState 的控制器。状态必须经宿主的 @State 取（getState），
 * 直接改原始对象不会触发刷新，也不会被 animateTo 收集成动画。
 */
export class TtsPanelMotionController {
  /** 收起的弹簧：响应 0.32s、阻尼比 0.95 换算成刚度、阻尼（质量 1）。展开见 OPEN_MS。 */
  static readonly CLOSE_STIFFNESS: number = 386;
  static readonly CLOSE_DAMPING: number = 37.3;
  /** 全开时背后压暗的不透明度。 */
  static readonly DIM_MAX: number = 0.32;
  /** 起点控件在进度前这么多里淡出（拖动时按进度，点按时按 SOURCE_FADE_MS）。 */
  static readonly SOURCE_FADE_SPAN: number = 0.2;
  static readonly SOURCE_FADE_MS: number = 90;
  /** 收起时起点控件晚这么久再淡入，等外框缩回到它附近。 */
  static readonly SOURCE_SHOW_DELAY_MS: number = 140;
  static readonly SOURCE_SHOW_MS: number = 120;
  /** 进度过这里时三组控件开始弹入；点按展开时约在 115ms 后到达。 */
  static readonly STEP_IN_AT: number = 0.55;
  static readonly STEP_IN_DELAY_MS: number = 115;
  /**
   * 完整正文等展开停稳（展开动画 onFinish）再换：外框还在缩放时换上整段正文，排版和定位都赶在动画帧里。
   * 这个时间只是兜底：onFinish 没来时最晚这么久也换。
   */
  static readonly SETTLE_FALLBACK_MS: number = 1200;
  /**
   * 展开用定长曲线，到点正好停在终点。原来的弹簧（刚度 224、阻尼 26.3）360ms 时离终点只剩一两个像素，之后还要冲过头
   * 再慢慢回来三四百毫秒；那段尾巴里外框极慢地缩放，朗读卡片里的长段正文渲染跟不上，会比面板其他部分多缩放一点
   * 再弹回来，整块正文抖半秒（真机录屏逐帧量出来的）。到点用零时长动画顶掉弹簧也不可靠：书架伴生条和屏幕差不多宽，
   * 内容缩放的差值小到不算变化，弹簧照跑到底。曲线是那段弹簧前 360ms 的形状拟合出来的。
   */
  static readonly OPEN_MS: number = 360;
  private static readonly OPEN_CURVE_X1: number = 0.228;
  private static readonly OPEN_CURVE_Y1: number = 0.103;
  private static readonly OPEN_CURVE_X2: number = 0.296;
  private static readonly OPEN_CURVE_Y2: number = 1.035;
  /**
   * 收起弹簧 300ms 时进度已不到 1%，视觉上已经收完；这时就当收起完成（隐藏面板、交回起点控件），
   * 不等 onFinish 到完全静止（还要再跑两百多毫秒），宿主重建胶囊之类的活也挪到看不见的时候做。
   */
  static readonly CLOSE_DONE_MS: number = 300;
  /** 松手时手速超过这个（每秒进度）就顺着方向走完，否则看有没有过半。 */
  static readonly FLING_SPEED: number = 0.6;

  private getState: () => TtsPanelMotionState;
  private getUi: () => UIContext;
  /** 拖满一次（进度 0↔1）手指要走的距离。 */
  private getTravel: () => number;
  /** 收起后多久收尾（隐藏面板、调 onClosed）；默认 CLOSE_DONE_MS。 */
  private closeDoneMs: number;
  private serial: number = 0;
  private animating: boolean = false;
  private dragging: boolean = false;
  private dragFrom: number = 0;
  private stepInTimer: number = -1;
  private settleTimer: number = -1;
  private closeTimer: number = -1;
  /** 面板随时回报封面位置，只在静止时（展开、收起、拖动开始那一刻）取用。 */
  private heroMeasured: number[] = [];

  constructor(getState: () => TtsPanelMotionState, getUi: () => UIContext, getTravel: () => number,
    closeDoneMs: number = TtsPanelMotionController.CLOSE_DONE_MS) {
    this.getState = getState;
    this.getUi = getUi;
    this.getTravel = getTravel;
    this.closeDoneMs = closeDoneMs;
  }

  static lerp(from: number, to: number, progress: number): number {
    return from + (to - from) * progress;
  }

  isDragging(): boolean {
    return this.dragging;
  }

  /** 展开；velocity 是松手时的手速（每秒进度），点按时为 0。 */
  open(velocity: number = 0): void {
    const state = this.getState();
    const serial = ++this.serial;
    this.clearCloseTimer();
    const from = state.progress;
    this.applyHeroMeasurement();
    state.open = true;
    state.shown = true;
    state.resting = false;
    this.scheduleStepIn(from);
    this.scheduleSettle(serial);
    const ui = this.getUi();
    if (state.sourceFade > 0) {
      ui.animateTo({
        duration: Math.max(1, Math.round(TtsPanelMotionController.SOURCE_FADE_MS * state.sourceFade)),
        curve: Curve.Linear
      }, (): void => {
        this.getState().sourceFade = 0;
      });
    }
    this.animating = true;
    ui.animateTo({
      duration: TtsPanelMotionController.OPEN_MS,
      curve: this.openCurve(this.normalizedVelocity(velocity, from, 1)),
      onFinish: (): void => {
        const current = this.getState();
        if (serial !== this.serial || !current.open) return;
        this.animating = false;
        this.clearSettleTimer();
        current.settled = true;
        current.resting = true;
      }
    }, (): void => {
      this.getState().progress = 1;
    });
  }

  /** 不播动画直接停在展开状态：系统正在播打开应用的动画，再叠一段展开会抢同一批帧。收起照旧有动画。 */
  openAtOnce(): void {
    this.serial++;
    this.clearStepInTimer();
    this.clearSettleTimer();
    this.clearCloseTimer();
    this.animating = false;
    this.dragging = false;
    this.applyHeroMeasurement();
    const state = this.getState();
    state.open = true;
    state.progress = 1;
    state.shown = true;
    state.resting = true;
    state.settled = true;
    state.stepIn = true;
    state.sourceFade = 0;
  }

  /** 收起；velocity 是松手时的手速（每秒进度，向下为负），点按、返回键时为 0。onClosed 在面板藏起后调用。 */
  close(velocity: number = 0, onClosed?: () => void): void {
    const state = this.getState();
    const serial = ++this.serial;
    this.clearStepInTimer();
    this.clearSettleTimer();
    const from = state.progress;
    if (state.resting) this.applyHeroMeasurement();
    state.open = false;
    state.resting = false;
    const ui = this.getUi();
    ui.animateTo({
      duration: TtsPanelMotionController.SOURCE_SHOW_MS,
      delay: from > TtsPanelMotionController.SOURCE_FADE_SPAN * 2 ? TtsPanelMotionController.SOURCE_SHOW_DELAY_MS : 0,
      curve: Curve.Linear
    }, (): void => {
      this.getState().sourceFade = 1;
    });
    this.animating = true;
    const finish = (): void => {
      this.clearCloseTimer();
      const current = this.getState();
      if (serial !== this.serial || current.open || !current.shown) return;
      this.animating = false;
      current.shown = false;
      current.settled = false;
      current.stepIn = false;
      if (onClosed) onClosed();
    };
    this.clearCloseTimer();
    this.closeTimer = setTimeout(finish, this.closeDoneMs);
    ui.animateTo({
      curve: curves.interpolatingSpring(this.normalizedVelocity(velocity, from, 0), 1,
        TtsPanelMotionController.CLOSE_STIFFNESS, TtsPanelMotionController.CLOSE_DAMPING),
      onFinish: finish
    }, (): void => {
      this.getState().progress = 0;
    });
  }

  /** 不播动画直接收回隐藏（朗读停了、页面要走）。 */
  reset(): void {
    this.serial++;
    this.clearStepInTimer();
    this.clearSettleTimer();
    this.clearCloseTimer();
    this.animating = false;
    this.dragging = false;
    const state = this.getState();
    state.open = false;
    state.progress = 0;
    state.shown = false;
    state.resting = false;
    state.settled = false;
    state.stepIn = false;
    state.sourceFade = 1;
  }

  dispose(): void {
    this.clearStepInTimer();
    this.clearSettleTimer();
    this.clearCloseTimer();
  }

  onHeroMeasured(x: number, y: number, width: number, height: number, radius: number): void {
    this.heroMeasured = [x, y, width, height, radius];
  }

  /** 只在静止时接拖动：收着（allowFromClosed 时可从起点往上拖）或完全展开（往下拉）。 */
  canDrag(allowFromClosed: boolean): boolean {
    if (this.animating) return false;
    const state = this.getState();
    if (state.resting) return true;
    return allowFromClosed && !state.shown && state.progress <= 0;
  }

  dragStart(allowFromClosed: boolean): void {
    if (!this.canDrag(allowFromClosed)) return;
    this.dragging = true;
    this.serial++;
    this.clearStepInTimer();
    this.clearSettleTimer();
    this.clearCloseTimer();
    this.applyHeroMeasurement();
    const state = this.getState();
    this.dragFrom = state.progress;
    state.shown = true;
    state.resting = false;
  }

  dragUpdate(offsetY: number): void {
    if (!this.dragging) return;
    const state = this.getState();
    const travel = Math.max(1, this.getTravel());
    const progress = Math.max(0, Math.min(1, this.dragFrom - offsetY / travel));
    state.progress = progress;
    state.sourceFade = Math.max(0, Math.min(1, 1 - progress / TtsPanelMotionController.SOURCE_FADE_SPAN));
    if (progress >= TtsPanelMotionController.STEP_IN_AT && !state.stepIn) state.stepIn = true;
  }

  /** 松手：返回 true 表示继续展开，false 表示收起；onClosed 同 close()。 */
  dragEnd(velocityY: number, onClosed?: () => void): boolean {
    if (!this.dragging) return this.getState().open;
    this.dragging = false;
    const travel = Math.max(1, this.getTravel());
    const velocity = Number.isFinite(velocityY) ? -velocityY / travel : 0;
    const progress = this.getState().progress;
    const open = velocity > TtsPanelMotionController.FLING_SPEED ||
      (velocity > -TtsPanelMotionController.FLING_SPEED && progress > 0.5);
    if (open) {
      this.open(velocity);
    } else {
      this.close(velocity, onClosed);
    }
    return open;
  }

  /** 静止时量到的封面位置才可信：动画中面板整体在移动，两次回调之间的差值会错位。 */
  private applyHeroMeasurement(): void {
    const m = this.heroMeasured;
    if (m.length < 5) return;
    const state = this.getState();
    state.heroX = m[0];
    state.heroY = m[1];
    state.heroWidth = m[2];
    state.heroHeight = m[3];
    state.heroRadius = m[4];
  }

  /** 弹簧曲线的初速度是归一化的：实际速度除以这段动画要走的距离。 */
  private normalizedVelocity(velocity: number, from: number, to: number): number {
    const span = to - from;
    if (!Number.isFinite(velocity) || Math.abs(span) < 0.001) return 0;
    return velocity / span;
  }

  /** 进度到 STEP_IN_AT 时三组控件弹入；点按展开按弹簧大约到那儿的时间估。 */
  private scheduleStepIn(from: number): void {
    this.clearStepInTimer();
    if (this.getState().stepIn) return;
    if (from >= TtsPanelMotionController.STEP_IN_AT) {
      this.getState().stepIn = true;
      return;
    }
    const delay = Math.round(TtsPanelMotionController.STEP_IN_DELAY_MS *
      (TtsPanelMotionController.STEP_IN_AT - from) / TtsPanelMotionController.STEP_IN_AT);
    this.stepInTimer = setTimeout((): void => {
      this.stepInTimer = -1;
      if (this.getState().open) this.getState().stepIn = true;
    }, Math.max(1, delay));
  }

  private scheduleSettle(serial: number): void {
    this.clearSettleTimer();
    if (this.getState().settled) return;
    const delay = TtsPanelMotionController.SETTLE_FALLBACK_MS;
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1;
      const state = this.getState();
      if (serial === this.serial && state.open) state.settled = true;
    }, delay);
  }

  /**
   * 展开曲线；松手时带着手速（归一化：每秒走完全程的几倍）就把起步斜率抬到和手速接上，点按时从静止起步。
   */
  private openCurve(velocity: number): ICurve {
    const x1 = TtsPanelMotionController.OPEN_CURVE_X1;
    let y1 = TtsPanelMotionController.OPEN_CURVE_Y1;
    if (velocity > 0) {
      y1 = Math.max(y1, Math.min(1, x1 * velocity * TtsPanelMotionController.OPEN_MS / 1000));
    }
    return curves.cubicBezierCurve(x1, y1,
      TtsPanelMotionController.OPEN_CURVE_X2, TtsPanelMotionController.OPEN_CURVE_Y2);
  }

  private clearStepInTimer(): void {
    if (this.stepInTimer >= 0) clearTimeout(this.stepInTimer);
    this.stepInTimer = -1;
  }

  private clearCloseTimer(): void {
    if (this.closeTimer >= 0) clearTimeout(this.closeTimer);
    this.closeTimer = -1;
  }

  private clearSettleTimer(): void {
    if (this.settleTimer >= 0) clearTimeout(this.settleTimer);
    this.settleTimer = -1;
  }
}
