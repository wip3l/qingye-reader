import { AnimatorResult, curves } from '@kit.ArkUI';
import { ShelfCustomOrnament, ShelfOrnaments } from '../../utils/ShelfOrnaments';

// 深色书架上把图压暗一成。用颜色矩阵而不是透明度：半透明的摆件拖过别的书时会透出后面的东西。
const DIM_FILTER: number[] = [0.9, 0, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 1, 0];
const PLAIN_FILTER: number[] = [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

/**
 * 书柜上的一件摆件，按 ShelfOrnaments 里的尺寸画（外面不用再给宽高）。每件拆成会动的几层：
 * - 闹钟：钟面是图，时针、分针、秒针单画，跟系统时间走；点一下整只抖几下。
 * - 干花：瓶身加三束花枝，点一下三束以不同幅度来回摇，掉几粒花籽。
 * - 烛台：烛身、火苗、光晕，火苗平时轻轻跳，点一下像被风带过；周围有一圈暖光。
 * - 收音机：背景声开着时旋钮亮灯、有音符飘出来；点它由外面去开关背景声。
 * - 地球仪：支架是一张图，球面是按真实球面预先渲好的转一圈 120 帧（拼成一张图），点一下顺序放一遍，
 *   相邻两帧按进度叠化；不转的时候盖一张清晰的静止帧。
 * - 相框：点一下由外面换一张里面的画（最近读的书的封面），这里只管把传进来的那张画上去。
 * - 用户摆件：一张裁好透明边的图，点一下按它自己选的效果轻轻晃（以底边为轴）、弹一下或不动。
 * 走时和常驻动画只在自己出现在屏幕里时运行，滚出去或页面被盖住就停。
 */
@Component
export struct ShelfOrnamentView {
  @Prop kind: string = 'clock';
  @Prop dark: boolean = false;
  @Prop @Watch('syncLive') clockLive: boolean = true;
  @Prop @Watch('syncLive') effects: boolean = true;
  /** 收音机：背景声是不是开着。 */
  @Prop @Watch('syncLive') playing: boolean = false;
  /** 音符的颜色。 */
  @Prop accent: string = '#2F5D50';
  /** 相框里换上的那张图；空串是相框自带的风景。 */
  @Prop @Watch('onFrameCoverChanged') frameCover: string = '';
  private static readonly GLOBE_FRAMES: number = 120;
  private static readonly GLOBE_COLUMNS: number = 12;
  private static readonly GLOBE_CELL: number = 48;
  /** 只画样子：不走时、没有常驻动画、点了没反应（设置页里的小图、多选时、被拿起来的那一件留在架上的本体）。 */
  @Prop @Watch('syncLive') still: boolean = false;
  /** 用户摆件的名单换了（改大小、换图、删除）就加一，跟着重画。 */
  @StorageProp('shelfCustomOrnamentRevision') customRevision: number = 0;
  onTap: (kind: string) => void = (_kind: string): void => {
  };

  // 不走时的时候停在十点十分。
  @State hourAngle: number = 305;
  @State minuteAngle: number = 60;
  @State secondAngle: number = 210;
  @State sway: number = 0;
  @State petal: number = 0;
  @State petalShown: boolean = false;
  @State flameIdle: number = 0;
  @State gustAngle: number = 0;
  @State gustScale: number = 1;
  @State gustGlow: number = 1;
  @State wobble: number = 0;
  @State press: number = 1;
  // 用户摆件：以底边为轴的摆角、往上弹起的距离。
  @State swing: number = 0;
  @State hopY: number = 0;
  // 球面现在露出的是第几帧（0–119），和下一帧叠上来的分量（0–1）；不转的时候停在第 0 帧。
  @State globeFrame: number = 0;
  @State globeBlend: number = 0;
  // 正在转：这时收起上面那张静止帧，露出下面的转动帧。
  @State globeTurning: boolean = false;
  // 淡出时还要画着上一张，所以另存一份。
  @State frameShown: string = '';
  @State noteA: number = 0;
  @State noteB: number = 0;
  @State notesShown: boolean = false;
  private visible: boolean = false;
  private clockTimer: number = -1;
  private secondTurns: number = 0;
  private idleRunning: boolean = false;
  private globeSpinning: boolean = false;
  private globeAnimator: AnimatorResult | null = null;
  private notesRunning: boolean = false;

  aboutToAppear(): void {
    this.frameShown = this.frameCover;
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.stopClock();
    try {
      this.globeAnimator?.cancel();
    } catch (_) {
      // 已经结束。
    }
    this.globeAnimator = null;
  }

  onFrameCoverChanged(): void {
    if (this.frameCover) this.frameShown = this.frameCover;
  }

  /** 该动的动起来、不该动的停下：可见性或开关变了都走这里。 */
  syncLive(): void {
    const live = this.visible && !this.still;
    if (this.kind === 'clock') {
      if (live && this.clockLive) this.startClock();
      else this.stopClock();
    } else if (this.kind === 'candle') {
      this.setFlameIdle(live && this.effects);
    } else if (this.kind === 'radio') {
      this.setNotes(live && this.playing);
    }
  }

  private startClock(): void {
    if (this.clockTimer >= 0) return;
    this.tickClock();
    this.clockTimer = setInterval((): void => this.tickClock(), 1000);
  }

  private stopClock(): void {
    if (this.clockTimer >= 0) clearInterval(this.clockTimer);
    this.clockTimer = -1;
    if (this.kind === 'clock' && (!this.clockLive || this.still)) {
      this.hourAngle = 305;
      this.minuteAngle = 60;
      this.secondAngle = 210;
    }
  }

  private tickClock(): void {
    const now = new Date();
    const seconds = now.getSeconds();
    const minutes = now.getMinutes() + seconds / 60;
    this.hourAngle = ((now.getHours() % 12) + minutes / 60) * 30;
    this.minuteAngle = minutes * 6;
    // 秒针只往前走：过了整分接着加一圈，不倒着转回零。
    let angle = this.secondTurns * 360 + seconds * 6;
    if (angle < this.secondAngle - 180) {
      this.secondTurns++;
      angle += 360;
    }
    this.secondAngle = angle;
  }

  private setFlameIdle(on: boolean): void {
    if (on === this.idleRunning) return;
    this.idleRunning = on;
    if (on) {
      this.getUIContext().animateTo({ duration: 1350, curve: Curve.EaseInOut, iterations: -1,
        playMode: PlayMode.Alternate, expectedFrameRateRange: { min: 10, max: 30, expected: 20 } }, (): void => {
        this.flameIdle = 1;
      });
    } else {
      this.getUIContext().animateTo({ duration: 0 }, (): void => {
        this.flameIdle = 0;
      });
    }
  }

  private setNotes(on: boolean): void {
    if (on === this.notesRunning) return;
    this.notesRunning = on;
    const ui = this.getUIContext();
    if (on) {
      this.notesShown = true;
      ui.animateTo({ duration: 2000, curve: Curve.EaseOut, iterations: -1,
        expectedFrameRateRange: { min: 10, max: 30, expected: 24 } }, (): void => {
        this.noteA = 1;
      });
      ui.animateTo({ duration: 2000, delay: 1000, curve: Curve.EaseOut, iterations: -1,
        expectedFrameRateRange: { min: 10, max: 30, expected: 24 } }, (): void => {
        this.noteB = 1;
      });
    } else {
      ui.animateTo({ duration: 0 }, (): void => {
        this.noteA = 0;
        this.noteB = 0;
      });
      // 循环动画只有属性的终点值变了才会被顶掉；透明度的终点前后都是 0，停不下来，所以停下后靠隐藏。
      this.notesShown = false;
    }
  }

  private bounce(): void {
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      { duration: 70, curve: Curve.EaseOut, event: (): void => { this.press = 0.94; } },
      { duration: 260, curve: curves.springMotion(0.32, 0.5), event: (): void => { this.press = 1; } }
    ]);
  }

  private shake(): void {
    const steps: number[] = [-3.2, 3.2, -3.2, 3.2, -2, 1.2, 0];
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, steps.map((angle: number): KeyframeState => {
      const state: KeyframeState = { duration: 80, curve: Curve.EaseInOut, event: (): void => { this.wobble = angle; } };
      return state;
    }));
  }

  private swayStems(): void {
    const steps: number[] = [11, -8, 5.5, -3.4, 1.8, -0.7, 0];
    const times: number[] = [240, 360, 340, 320, 300, 240, 200];
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, steps.map((angle: number, index: number): KeyframeState => {
      const state: KeyframeState = { duration: times[index], curve: Curve.EaseInOut,
        event: (): void => { this.sway = angle; } };
      return state;
    }));
    if (this.petalShown) return;
    this.petalShown = true;
    this.getUIContext().animateTo({ duration: 1250, delay: 160, curve: Curve.EaseIn, onFinish: (): void => {
      this.petalShown = false;
      this.petal = 0;
    } }, (): void => {
      this.petal = 1;
    });
  }

  private gust(): void {
    const angles: number[] = [-26, 19, -12, 8, -4, 0];
    const scales: number[] = [0.6, 0.82, 1.1, 0.95, 1.04, 1];
    const glows: number[] = [0.3, 0.9, 0.6, 0.9, 1, 1];
    const times: number[] = [140, 240, 260, 260, 260, 300];
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, angles.map((angle: number, index: number): KeyframeState => {
      const state: KeyframeState = { duration: times[index], curve: Curve.EaseInOut, event: (): void => {
        this.gustAngle = angle;
        this.gustScale = scales[index];
        this.gustGlow = glows[index];
      } };
      return state;
    }));
  }

  /**
   * 转一圈：两秒多里把 120 帧从头放到尾，先快后慢，停回第 0 帧（和第 120 帧是同一个朝向）。
   * 一帧 3°，慢下来以后一帧要停好几个刷新周期，所以每个刷新周期都按小数部分把下一帧叠上来，看着是连续在转。
   */
  private spinGlobe(): void {
    if (this.globeSpinning) return;
    this.globeSpinning = true;
    const finish = (): void => {
      this.globeSpinning = false;
      this.globeAnimator = null;
      this.globeFrame = 0;
      this.globeBlend = 0;
      this.globeTurning = false;
    };
    try {
      const animator = this.getUIContext().createAnimator({
        duration: 2400, easing: 'cubic-bezier(0.22, 0.5, 0.2, 1)', delay: 0, fill: 'forwards',
        direction: 'normal', iterations: 1, begin: 0, end: ShelfOrnamentView.GLOBE_FRAMES
      });
      this.globeAnimator = animator;
      try {
        // 只有这一小块在动时屏幕会自己降刷新率，转起来发顿；转的这两秒要满帧。
        animator.setExpectedFrameRateRange({ min: 60, max: 120, expected: 120 });
      } catch (_) {
        // 设不上就按系统给的帧率放。
      }
      animator.onFrame = (value: number): void => {
        const whole = Math.floor(value);
        const frame = whole % ShelfOrnamentView.GLOBE_FRAMES;
        if (frame !== this.globeFrame) this.globeFrame = frame;
        this.globeBlend = value - whole;
      };
      this.globeTurning = true;
      animator.onFinish = finish;
      animator.onCancel = finish;
      animator.play();
    } catch (_) {
      finish();
    }
  }

  private swingPiece(): void {
    const steps: number[] = [7, -5.5, 3.6, -2.2, 1, 0];
    const times: number[] = [220, 320, 300, 280, 240, 200];
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, steps.map((angle: number, index: number): KeyframeState => {
      const state: KeyframeState = { duration: times[index], curve: Curve.EaseInOut,
        event: (): void => { this.swing = angle; } };
      return state;
    }));
  }

  private hopPiece(): void {
    this.getUIContext().keyframeAnimateTo({ iterations: 1 }, [
      { duration: 90, curve: Curve.EaseOut, event: (): void => { this.press = 0.92; } },
      { duration: 200, curve: Curve.EaseOut, event: (): void => {
        this.press = 1.03;
        this.hopY = -Math.min(18, ShelfOrnaments.height(this.kind) * 0.22);
      } },
      { duration: 180, curve: Curve.EaseIn, event: (): void => {
        this.press = 1;
        this.hopY = 0;
      } },
      { duration: 70, curve: Curve.EaseOut, event: (): void => { this.press = 0.95; } },
      { duration: 260, curve: curves.springMotion(0.3, 0.55), event: (): void => { this.press = 1; } }
    ]);
  }

  private customItem(): ShelfCustomOrnament | undefined {
    return this.customRevision >= 0 ? ShelfOrnaments.image(this.kind) : undefined;
  }

  /** 主题摆件深色模式可以换一张图。 */
  private customUri(): string {
    const item = this.customItem();
    if (!item) return '';
    return this.dark && item.uriDark ? item.uriDark : item.uri;
  }

  private pieceWidth(): number {
    return this.customRevision >= 0 ? ShelfOrnaments.width(this.kind) : 0;
  }

  private pieceHeight(): number {
    return this.customRevision >= 0 ? ShelfOrnaments.height(this.kind) : 0;
  }

  private tapped(): void {
    if (this.still) return;
    if (ShelfOrnaments.isImageId(this.kind)) {
      const effect = this.customItem()?.effect ?? 'sway';
      if (!this.effects) this.bounce();
      else if (effect === 'sway') this.swingPiece();
      else if (effect === 'hop') this.hopPiece();
      this.onTap(this.kind);
      return;
    }
    if (this.kind === 'vase' && this.effects) this.swayStems();
    else if (this.kind === 'candle' && this.effects) this.gust();
    else if (this.kind === 'clock' && this.effects) this.shake();
    else if (this.kind === 'globe' && this.effects) this.spinGlobe();
    else if (this.kind === 'radio') {
      this.shake();
    } else {
      this.bounce();
    }
    this.onTap(this.kind);
  }

  private dim(): number[] {
    return this.dark ? DIM_FILTER : PLAIN_FILTER;
  }

  @Builder
  layer(image: Resource) {
    Image(image)
      .width(ShelfOrnaments.width(this.kind))
      .height(ShelfOrnaments.height(this.kind))
      .objectFit(ImageFit.Contain)
      .syncLoad(true)
      .draggable(false)
      // 不用 brightness 调暗：它给透明底的节点垫出一整块黑底。
      .colorFilter(this.dim())
  }

  @Builder
  clock() {
    this.layer($r('app.media.shelf_deco_clock_face'))
    Row()
      .width(2.2)
      .height(10)
      .borderRadius(1.1)
      .backgroundColor('#2C3835')
      .position({ x: 26.9, y: 26 })
      .rotate({ angle: this.hourAngle, centerX: '50%', centerY: '100%' })
    Row()
      .width(1.7)
      .height(14.5)
      .borderRadius(0.85)
      .backgroundColor('#2C3835')
      .position({ x: 27.15, y: 21.5 })
      .rotate({ angle: this.minuteAngle, centerX: '50%', centerY: '100%' })
    Row()
      .width(0.9)
      .height(20)
      .borderRadius(0.45)
      .backgroundColor('#E2674A')
      .position({ x: 27.55, y: 20 })
      .rotate({ angle: this.secondAngle, centerX: '50%', centerY: '80%' })
      .animation({ duration: 180, curve: Curve.EaseOut })
    Row()
      .width(3.4)
      .height(3.4)
      .borderRadius(1.7)
      .backgroundColor('#2C3835')
      .position({ x: 26.3, y: 34.3 })
  }

  @Builder
  stems(image: Resource, amount: number) {
    Image(image)
      .width(48)
      .height(90)
      .objectFit(ImageFit.Contain)
      .syncLoad(true)
      .draggable(false)
      .colorFilter(this.dim())
      .position({ x: 0, y: 0 })
      // 绕瓶口转：瓶口在这张图的 (24, 48)。
      .rotate({ angle: this.sway * amount, centerX: '50%', centerY: '53.3%' })
  }

  @Builder
  seed(left: number, top: number, drift: number) {
    Row()
      .width(3.4)
      .height(3.4)
      .borderRadius(1.7)
      .backgroundColor('#D7A43F')
      .position({ x: left, y: top })
      .translate({ x: drift * this.petal, y: 46 * this.petal })
      .opacity(this.petalShown ? 1 - this.petal : 0)
  }

  @Builder
  vase() {
    this.stems($r('app.media.shelf_deco_vase_stems_a'), 1)
    this.stems($r('app.media.shelf_deco_vase_stems_b'), 0.62)
    this.stems($r('app.media.shelf_deco_vase_stems_c'), 1.3)
    this.layer($r('app.media.shelf_deco_vase_body'))
    this.seed(13, 12, -7)
    this.seed(24, 18, 3)
    this.seed(33, 10, 8)
  }

  @Builder
  candle() {
    // 一圈暖光，落在旁边的书脊上；深色书架上明显，浅色上只有一点。
    Row()
      .width(200)
      .height(200)
      .position({ x: -86, y: -90 })
      .radialGradient({ center: [100, 100], radius: 100, colors: this.dark ?
        [['#57FFBE69', 0], ['#1FFFAA50', 0.45], ['#00FFAA50', 1]] :
        [['#24FFC878', 0], ['#0AFFC878', 0.4], ['#00FFC878', 1]] })
      .opacity(this.gustGlow)
      .hitTestBehavior(HitTestMode.None)
    this.layer($r('app.media.shelf_deco_candle_body'))
    // 外面一层是点按时那一下，里面一层是平时的轻跳；两段动画各管一层，互不打断。
    Stack({ alignContent: Alignment.TopStart }) {
      Row()
        .width(22)
        .height(22)
        .position({ x: 3, y: -1 })
        .radialGradient({ center: [11, 11], radius: 11, colors: [['#B3FFD27A', 0], ['#00FFD27A', 1]] })
        .scale({ x: 0.96 + 0.11 * this.flameIdle, y: 0.96 + 0.11 * this.flameIdle })
        .opacity(this.gustGlow)
      Stack({ alignContent: Alignment.TopStart }) {
        Image($r('app.media.shelf_deco_candle_flame'))
          .width(28)
          .height(82)
          .objectFit(ImageFit.Contain)
          .syncLoad(true)
          .draggable(false)
          // 火苗的根在这张图的 (14, 15)。
          .rotate({ angle: this.idleRunning ? -2.5 + 5 * this.flameIdle : 0, centerX: '50%', centerY: '18.3%' })
          .scale({ x: 1, y: this.idleRunning ? 0.97 + 0.09 * this.flameIdle : 1, centerX: '50%', centerY: '18.3%' })
      }
      .width(28)
      .height(82)
      .rotate({ angle: this.gustAngle, centerX: '50%', centerY: '18.3%' })
      .scale({ x: 1, y: this.gustScale, centerX: '50%', centerY: '18.3%' })
    }
    .width(28)
    .height(82)
    .position({ x: 0, y: 0 })
  }

  // 进度直接在里面读状态：按值传进来的参数在状态变化时不会重算。
  @Builder
  note(second: boolean, left: number, drift: number) {
    Text('♪')
      .fontSize(13)
      .fontWeight(FontWeight.Bold)
      .fontColor(this.accent)
      .position({ x: left, y: -8 })
      .translate({ x: drift * (second ? this.noteB : this.noteA), y: -46 * (second ? this.noteB : this.noteA) })
      .opacity(1 - (second ? this.noteB : this.noteA))
      .visibility(this.notesShown ? Visibility.Visible : Visibility.Hidden)
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  radio() {
    this.layer($r('app.media.shelf_deco_radio'))
    // 上面那只旋钮当中的指示灯。
    Row()
      .width(4.4)
      .height(4.4)
      .borderRadius(2.2)
      .backgroundColor(this.playing ? '#FF8A2B' : '#C6B388')
      .shadow({ radius: this.playing ? 5 : 0, color: '#FFB056' })
      .position({ x: 52.3, y: 22.8 })
    this.note(false, 42, 12)
    this.note(true, 52, -6)
  }

  @Builder
  globe() {
    this.layer($r('app.media.shelf_deco_globe_stand'))
    // 球面：120 帧拼成 12 列 10 行，每格 48 见方（球直径 46，四周留一圈透明边），这里只露出当前那一格，
    // 上面再叠半透明的下一格。转动帧是两倍图（动起来看不出），停着的时候盖一张三倍的静止帧。球心在摆件的 (30, 33)。
    Stack({ alignContent: Alignment.TopStart }) {
      this.globeSheet(false)
      this.globeSheet(true)
      Image($r('app.media.shelf_deco_globe_ball'))
        .width(ShelfOrnamentView.GLOBE_CELL)
        .height(ShelfOrnamentView.GLOBE_CELL)
        .objectFit(ImageFit.Fill)
        .syncLoad(true)
        .draggable(false)
        .colorFilter(this.dim())
        .opacity(this.globeTurning ? 0 : 1)
        .animation({ duration: 160, curve: Curve.EaseOut })
    }
    .width(ShelfOrnamentView.GLOBE_CELL)
    .height(ShelfOrnamentView.GLOBE_CELL)
    .clip(true)
    .position({ x: 6, y: 9 })
  }

  private globeSheetX(frame: number): number {
    return -(frame % ShelfOrnamentView.GLOBE_COLUMNS) * ShelfOrnamentView.GLOBE_CELL;
  }

  private globeSheetY(frame: number): number {
    return -Math.floor(frame / ShelfOrnamentView.GLOBE_COLUMNS) * ShelfOrnamentView.GLOBE_CELL;
  }

  /**
   * 转动帧那张拼图，挪到只露出当前格；ahead 的那一层露出下一格，按叠化分量半透明地盖在上面。
   * 帧号和分量在这里面读（按值传进来的参数不会跟着状态重画）。平时被静止帧盖着，不用抢在首帧解码。
   */
  @Builder
  globeSheet(ahead: boolean) {
    Image($r('app.media.shelf_deco_globe_spin'))
      .width(ShelfOrnamentView.GLOBE_CELL * ShelfOrnamentView.GLOBE_COLUMNS)
      .height(ShelfOrnamentView.GLOBE_CELL * ShelfOrnamentView.GLOBE_FRAMES / ShelfOrnamentView.GLOBE_COLUMNS)
      .objectFit(ImageFit.Fill)
      .draggable(false)
      .colorFilter(this.dim())
      .opacity(ahead ? this.globeBlend : 1)
      .position({
        x: this.globeSheetX(ahead ? (this.globeFrame + 1) % ShelfOrnamentView.GLOBE_FRAMES : this.globeFrame),
        y: this.globeSheetY(ahead ? (this.globeFrame + 1) % ShelfOrnamentView.GLOBE_FRAMES : this.globeFrame)
      })
  }

  @Builder
  frame() {
    this.layer($r('app.media.shelf_deco_frame'))
    // 换上的封面竖着放在卡纸当中，盖住原来那张风景。
    Image(this.frameShown)
      .width(30)
      .height(40)
      .objectFit(ImageFit.Cover)
      .draggable(false)
      .colorFilter(this.dim())
      .border({ width: 0.5, color: '#33000000' })
      .position({ x: 19, y: 10 })
      .opacity(this.frameCover ? 1 : 0)
      .animation({ duration: 260, curve: Curve.EaseInOut })
  }

  @Builder
  customPiece() {
    Image(this.customUri())
      .width(this.pieceWidth())
      .height(this.pieceHeight())
      .objectFit(ImageFit.Contain)
      .draggable(false)
      .colorFilter(this.dark && this.customItem()?.dimInDark !== false ? DIM_FILTER : PLAIN_FILTER)
      .rotate({ angle: this.swing, centerX: '50%', centerY: '100%' })
      .translate({ y: this.hopY })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (ShelfOrnaments.isImageId(this.kind)) {
        this.customPiece()
      } else if (this.kind === 'clock') {
        this.clock()
      } else if (this.kind === 'vase') {
        this.vase()
      } else if (this.kind === 'candle') {
        this.candle()
      } else if (this.kind === 'radio') {
        this.radio()
      } else if (this.kind === 'globe') {
        this.globe()
      } else {
        this.frame()
      }
    }
    .width(this.pieceWidth())
    .height(this.pieceHeight())
    .scale({ x: this.press, y: this.press, centerX: '50%', centerY: '100%' })
    .rotate({ angle: this.wobble, centerX: '50%', centerY: '92%' })
    .accessibilityText(this.customRevision >= 0 ? ShelfOrnaments.label(this.kind) : '')
    .hitTestBehavior(this.still ? HitTestMode.None : HitTestMode.Default)
    .onClick((): void => this.tapped())
    .onVisibleAreaChange([0.0, 0.05], (visible: boolean, ratio: number): void => {
      const shown = visible && ratio > 0;
      if (shown === this.visible) return;
      this.visible = shown;
      this.syncLive();
    })
  }
}
