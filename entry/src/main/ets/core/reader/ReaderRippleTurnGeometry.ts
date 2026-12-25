/**
 * 「水波」翻页走到哪一步：从点按处荡开一圈水波，波前扫过的地方换成目标页，扫完整页后余波平静下来。往前翻、往回翻、
 * 左右翻、上下翻都是同一种荡开，只有圆心不同。这里只算圆心、波前半径与波纹高低（单位 vp），网格与光影在
 * libreader_native.so 的 ripple_mesh.cpp 里。
 */
export class ReaderRippleTurnGeometry {
  /** 点按翻页走完全程的时长（毫秒）与曲线：前面匀速荡开，最后稍微放慢。 */
  static readonly DURATION: number = 620;
  static readonly TAP_EASING: string = 'cubic-bezier(0.3, 0.32, 0.7, 0.83)';
  /** 拖不够远松手，水波收回去的曲线。 */
  static readonly CANCEL_EASING: string = 'cubic-bezier(0.25, 0.5, 0.5, 1)';
  /** 走到这里波前正好离开最远的页角，剩下的时间水面平静下来。 */
  private static readonly SWEPT: number = 0.76;
  /** 波前要比最远的页角多走一点，交接处的虚边才出得去。 */
  private static readonly OVERSHOOT: number = 16;

  static smooth(from: number, to: number, value: number): number {
    const t = Math.max(0, Math.min(1, (value - from) / (to - from)));
    return t * t * (3 - 2 * t);
  }

  /** 按下之后多久以内（毫秒）开始的翻页算是这一下点出来的，从按下的地方荡开；更久的是按键、朗读等别的来源。 */
  static readonly PRESS_VALID_MS: number = 1500;

  /** 从 (x, y) 荡开要走多远才扫完整页。 */
  static reach(width: number, height: number, x: number, y: number): number {
    const farX = Math.max(x, width - x);
    const farY = Math.max(y, height - y);
    return Math.sqrt(farX * farX + farY * farY) + this.OVERSHOOT;
  }

  static radius(progress: number, reach: number): number {
    return Math.max(0, progress) / this.SWEPT * reach;
  }

  /** 波纹高低：刚荡开时从无到有，越远越浅，扫完整页后收平；0 与 1 两头正好没有波纹。 */
  static strength(progress: number, reach: number): number {
    const radius = this.radius(progress, reach);
    return this.smooth(0, 46, radius) * (1 - this.smooth(0.62, 1, progress)) / Math.sqrt(1 + radius / 620);
  }

  /** 跟手：手指走了 travelled，圈边就在离圆心这么远的地方。 */
  static progressForDrag(travelled: number, reach: number): number {
    return Math.max(0, Math.min(0.97, Math.abs(travelled) / Math.max(1, reach) * this.SWEPT));
  }

  /** 松手后接着荡完（或收回去）要多久。 */
  static releaseDuration(remaining: number): number {
    return Math.max(180, Math.round(this.DURATION * Math.max(0, Math.min(1, remaining))));
  }

  /**
   * 没有点按位置（音量键、遥控器、朗读跟随）时，从翻页那一侧的中间荡开：往后翻是右边或下边，往回翻是左边或上边；
   * 右往左阅读时左右相反。
   */
  static restingOrigin(width: number, height: number, vertical: boolean, direction: number,
    mirrored: boolean = false): ReaderRippleOrigin {
    const towardEnd = (direction > 0) !== (mirrored && !vertical);
    return vertical ? new ReaderRippleOrigin(width / 2, towardEnd ? height : 0) :
      new ReaderRippleOrigin(towardEnd ? width : 0, height / 2);
  }
}

export class ReaderRippleOrigin {
  readonly x: number;
  readonly y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}
