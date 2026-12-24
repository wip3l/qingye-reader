/**
 * 「升起」翻页的几何：整页脱离书面抬起，左右翻页时向左飘走（右边抬得高），上下翻页时向上飘走（下边抬得高）；
 * 往回翻是同一段路倒着走，上一页从外面飘回来落下。这里只算位置与各处的光影强度，不碰绘制接口，便于在 Node 里回归。
 *
 * 坐标：屏幕像素，z 为离书面的高度（像素），视点在 (eyeX, eyeY, depth)。纸的局部坐标以左上角为原点，
 * 沿翻动方向的那条轴叫 along（左右翻是 x，上下翻是 y），另一条叫 across。
 */
export class ReaderLiftTurnGeometry {
  /** 点按翻页走完全程的时长（毫秒）与曲线。 */
  static readonly DURATION: number = 620;
  static readonly TAP_EASING: string = 'cubic-bezier(0.36, 0.06, 0.2, 1)';
  /** 松手后接着走完或退回的曲线。 */
  static readonly RELEASE_EASING: string = 'cubic-bezier(0.2, 0.6, 0.3, 1)';
  /** 抬到最高处的模糊半径（vp）。 */
  static readonly BLUR_VP: number = 14;
  /** 纸角的圆角（vp）。 */
  static readonly CORNER_VP: number = 9;

  static smooth(from: number, to: number, value: number): number {
    const t = Math.max(0, Math.min(1, (value - from) / (to - from)));
    return t * t * (3 - 2 * t);
  }

  static clamp01(value: number): number {
    return Math.max(0, Math.min(1, value));
  }

  /** 在 0 处取 0 的缓动：曲线起点提前到 from（负数），再减掉起点处的值，起步就有速度而不是从静止蹭起来。 */
  private static launched(from: number, to: number, value: number): number {
    return this.smooth(from, to, value) - this.smooth(from, to, 0) * (1 - value);
  }

  /** progress：0 平放在书面上，1 完全飘出屏幕。 */
  static pose(width: number, height: number, vertical: boolean, density: number,
    progress: number): ReaderLiftTurnPose {
    const pose = new ReaderLiftTurnPose(width, height, vertical, density);
    pose.settle(this.clamp01(progress), this.lift(width, height, vertical, progress), this.lift(width, height,
      vertical, 1));
    return pose;
  }

  private static lift(width: number, height: number, vertical: boolean, progress: number): ReaderLiftTurnAttitude {
    const p = this.clamp01(progress);
    const raised = this.launched(-0.14, 0.42, p);
    const scale = 1 - 0.15 * raised;
    const angle = (vertical ? 0.44 : 1) * this.launched(-0.16, 0.8, p);
    const half = (vertical ? height : width) / 2 * scale;
    const sin = Math.sin(angle);
    return new ReaderLiftTurnAttitude(scale, Math.cos(angle), sin, half,
      half * sin + width * (0.075 * raised + 0.1 * this.smooth(0.3, 1, p)));
  }

  /**
   * 跟手：手指走过的比例（0~1）换成进度，让抬起那条边跟着手指走。往回翻时比例从屏幕外算起，返回值仍是
   * 「平放为 0」的进度。
   */
  static progressForDrag(width: number, height: number, vertical: boolean, travelled: number,
    backward: boolean): number {
    const extent = vertical ? height : width;
    const edge = extent * this.clamp01(backward ? travelled : 1 - travelled);
    if (edge >= extent - 0.5) return 0;
    if (edge <= 0.5) return 1;
    let low = 0;
    let high = 1;
    for (let index = 0; index < 20; index++) {
      const middle = (low + high) / 2;
      if (this.pose(width, height, vertical, 1, middle).leadingEdge() > edge) low = middle; else high = middle;
    }
    return (low + high) / 2;
  }

  /** 松手后剩下的路要走多久。 */
  static releaseDuration(remaining: number): number {
    return Math.round(this.DURATION * Math.max(0.35, this.clamp01(remaining) * 0.9));
  }
}

/** 某个进度下纸的大小、倾角与高度。 */
export class ReaderLiftTurnAttitude {
  readonly scale: number;
  readonly cos: number;
  readonly sin: number;
  /** 翻动方向上的半长（已缩小）。 */
  readonly half: number;
  /** 纸中心的高度。 */
  readonly height: number;

  constructor(scale: number, cos: number, sin: number, half: number, height: number) {
    this.scale = scale;
    this.cos = cos;
    this.sin = sin;
    this.half = half;
    this.height = height;
  }
}

/** 一帧里纸的姿态：把纸上的点投到屏幕上，并给出各处的高度、模糊与投影。 */
export class ReaderLiftTurnPose {
  readonly width: number;
  readonly height: number;
  readonly vertical: boolean;
  readonly density: number;
  readonly depth: number;
  readonly eyeX: number;
  readonly eyeY: number;
  progress: number = 0;
  scale: number = 1;
  cos: number = 1;
  sin: number = 0;
  half: number = 0;
  centerX: number = 0;
  centerY: number = 0;
  centerZ: number = 0;
  private sampledDistance: number = 0;
  private sampledHeight: number = 0;

  constructor(width: number, height: number, vertical: boolean, density: number) {
    this.width = width;
    this.height = height;
    this.vertical = vertical;
    this.density = density;
    this.depth = 2.5 * width;
    this.eyeX = vertical ? width * 0.5 : width * 0.66;
    this.eyeY = vertical ? height * 0.74 : height * 0.5;
  }

  settle(progress: number, now: ReaderLiftTurnAttitude, gone: ReaderLiftTurnAttitude): void {
    this.progress = progress;
    this.scale = now.scale;
    this.cos = now.cos;
    this.sin = now.sin;
    this.half = now.half;
    this.centerZ = now.height;
    const eye = this.vertical ? this.eyeY : this.eyeX;
    const extent = this.vertical ? this.height : this.width;
    // 终点按视线倒推：抬起的那条边连同模糊的虚边刚好全部离开屏幕。
    const goneFactor = this.depth / (this.depth - gone.height - gone.half * gone.sin);
    const end = eye - gone.half * gone.cos +
      (-0.04 * this.width - ReaderLiftTurnGeometry.BLUR_VP * this.density * 1.1 - eye) / goneFactor;
    const departure = Math.pow(Math.max(0, (progress - 0.3) / 0.7), 1.3);
    const middle = extent / 2 + (end - extent / 2) * departure;
    this.centerX = this.vertical ? this.width / 2 : middle;
    this.centerY = this.vertical ? middle :
      this.height / 2 - this.height * 0.035 * ReaderLiftTurnGeometry.smooth(0.05, 0.8, progress);
  }

  private alongExtent(): number {
    return this.vertical ? this.height : this.width;
  }

  /** 纸上沿翻动方向 along 处（纸的局部坐标，可以落在纸外）的高度。 */
  heightAt(along: number): number {
    return Math.max(0, this.centerZ + (along - this.alongExtent() / 2) * this.scale * this.sin);
  }

  /** 高度换成 0~1.25 的比例，模糊、纸色与明暗都按它算；纸外的点取最近的纸边。 */
  loftAt(along: number): number {
    const clamped = Math.max(0, Math.min(this.alongExtent(), along));
    return Math.max(0, Math.min(1.25, this.heightAt(clamped) / (this.width * 0.86)));
  }

  /** 该处的模糊半径（vp）。 */
  blurAt(along: number): number {
    return ReaderLiftTurnPose.blurOfLoft(this.loftAt(along));
  }

  /** 模糊半径正好是 blur（vp）的那条线在纸上的位置；整张纸都没这么糊或都更糊时落在纸外很远处。 */
  alongOfBlur(blur: number): number {
    const slope = this.scale * this.sin;
    const rise = ReaderLiftTurnPose.loftOfBlur(blur) * this.width * 0.86 - this.centerZ;
    if (slope < 1e-6) return rise > 0 ? this.alongExtent() * 100 : -this.alongExtent() * 100;
    return this.alongExtent() / 2 + rise / slope;
  }

  static blurOfLoft(loft: number): number {
    return ReaderLiftTurnGeometry.BLUR_VP * Math.pow(Math.max(0, loft), 1.2);
  }

  static loftOfBlur(blur: number): number {
    return Math.pow(Math.max(0, blur) / ReaderLiftTurnGeometry.BLUR_VP, 1 / 1.2);
  }

  /** 纸上一点的透视放大倍数；同一条 along 上处处相同。 */
  private factorAt(along: number): number {
    return this.depth / (this.depth - this.centerZ - (along - this.alongExtent() / 2) * this.scale * this.sin);
  }

  /** 纸上一点（局部坐标 x、y）在屏幕上的 x。 */
  screenX(x: number, y: number): number {
    const factor = this.factorAt(this.vertical ? y : x);
    const flat = this.centerX + (x - this.width / 2) * this.scale * (this.vertical ? 1 : this.cos);
    return this.eyeX + (flat - this.eyeX) * factor;
  }

  screenY(x: number, y: number): number {
    const factor = this.factorAt(this.vertical ? y : x);
    const flat = this.centerY + (y - this.height / 2) * this.scale * (this.vertical ? this.cos : 1);
    return this.eyeY + (flat - this.eyeY) * factor;
  }

  /** 抬起那条边在翻动方向上的屏幕位置，跟手时对着手指走；混一半线性进度，两头不会突然加速。 */
  leadingEdge(): number {
    const extent = this.alongExtent();
    const edge = this.vertical ? this.screenY(this.width / 2, this.height) : this.screenX(this.width, this.height / 2);
    return Math.max(0, Math.min(extent, edge)) / 2 + extent * (1 - this.progress) / 2;
  }

  /** 投影的浓度随进度淡入淡出：刚离开书面时出现，快飘走时散掉。 */
  shadowPresence(): number {
    return ReaderLiftTurnGeometry.smooth(0, 0.1, this.progress) *
      (1 - ReaderLiftTurnGeometry.smooth(0.62, 1, this.progress));
  }

  /** 下面那页整体压暗多少（0~1）。 */
  underDim(dark: boolean): number {
    return (dark ? 0.22 : 0.055) * ReaderLiftTurnGeometry.smooth(0, 0.22, this.progress) *
      (1 - ReaderLiftTurnGeometry.smooth(0.45, 0.95, this.progress));
  }

  /**
   * 定位屏幕上一点：到纸的投影边缘有多远（像素，里负外正）、那里的纸有多高。结果留在本对象里供 shadow、underBlur
   * 使用——一帧要取几百个点，不为每个点建对象。
   */
  sampleShadow(x: number, y: number): void {
    const footX = this.scale * (this.vertical ? 1 : this.cos);
    const footY = this.scale * (this.vertical ? this.cos : 1);
    const first = this.clampedHeight((x - this.centerX) / footX + this.width / 2,
      (y - this.centerY) / footY + this.height / 2);
    // 光从左上方来：抬得越高，影子往右下偏得越多。
    const paperX = (x - 0.02 * first - this.centerX) / footX + this.width / 2;
    const paperY = (y - 0.1 * first - this.centerY) / footY + this.height / 2;
    this.sampledHeight = this.clampedHeight(paperX, paperY);
    const corner = ReaderLiftTurnGeometry.CORNER_VP * this.density;
    const outX = Math.abs(paperX - this.width / 2) - this.width / 2 + corner;
    const outY = Math.abs(paperY - this.height / 2) - this.height / 2 + corner;
    const outside = Math.sqrt(Math.pow(Math.max(outX, 0), 2) + Math.pow(Math.max(outY, 0), 2));
    this.sampledDistance = (outside + Math.min(Math.max(outX, outY), 0) - corner) * Math.min(footX, footY);
  }

  private clampedHeight(x: number, y: number): number {
    const along = this.vertical ? y : x;
    return this.heightAt(Math.max(0, Math.min(this.alongExtent(), along)));
  }

  /** 刚取样的那一点上投影的浓度（0~0.85）。抬得越高越软、越淡。 */
  shadow(dark: boolean): number {
    const soft = this.shadowSoftness(this.sampledHeight);
    const strength = 0.5 - 0.26 * ReaderLiftTurnGeometry.clamp01(this.sampledHeight / this.width);
    return Math.min(0.85, (1 - ReaderLiftTurnGeometry.smooth(-soft, soft, this.sampledDistance - soft * 0.5)) *
      strength * (dark ? 1.8 : 1) * this.shadowPresence());
  }

  /** 离书面 height 高处投影的柔边半宽。 */
  shadowSoftness(height: number): number {
    return this.width * 0.022 + height * 0.44;
  }

  /** 刚取样的那一点上，下面那页的模糊半径（vp）：挨着纸的地方最糊，翻过去的路上慢慢清楚。 */
  underBlur(): number {
    return ReaderLiftTurnGeometry.BLUR_VP * 0.8 *
      (1 - ReaderLiftTurnGeometry.smooth(-0.1 * this.width, 0.5 * this.width, this.sampledDistance)) *
      (1 - ReaderLiftTurnGeometry.smooth(0.35, 0.95, this.progress));
  }

  /** 纸面倾斜带来的压暗（0~1）；抬高的地方更亮一点。 */
  tiltShade(along: number, dark: boolean): number {
    return (dark ? 0.16 : 0.085) * this.sin * (1 - 0.6 * Math.min(1, this.loftAt(along)));
  }
}
