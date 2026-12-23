import { RectShape } from '@kit.ArkUI';
import { ProgressBarLook, ThemeProgressBar } from '../../theme/ThemeProgressBar';
import { trackStretchPieces, TrackStretchPiece } from '../../theme/share/ProgressTrackImage';
import { ThemePackageTrackStretch } from '../../theme/share/ThemePackageFormat';

/** 单轨道没给未读图时，把已读图去掉颜色、变淡到这么多当未读图。 */
export const TRACK_FADED_OPACITY: number = 0.38;

const TRACK_GRAY_FILTER: ColorFilter = new ColorFilter([
  0.3, 0.59, 0.11, 0, 0,
  0.3, 0.59, 0.11, 0, 0,
  0.3, 0.59, 0.11, 0, 0,
  0, 0, 0, 1, 0
]);
const TRACK_PLAIN_FILTER: ColorFilter = new ColorFilter([
  1, 0, 0, 0, 0,
  0, 1, 0, 0, 0,
  0, 0, 1, 0, 0,
  0, 0, 0, 1, 0
]);

/** 褪色那层的去色。通用属性 grayscale(1) 实测只去掉一半颜色，所以用颜色矩阵。 */
export function trackLayerFilter(faded: boolean): ColorFilter {
  return faded ? TRACK_GRAY_FILTER : TRACK_PLAIN_FILTER;
}

/** 铺满整条轨道的一张图：按高度左右重复，或两端保持原样、中间拉长。长度不随进度变，露出多少由外面裁。 */
@Component
struct ProgressTrackStrip {
  @Prop image: ResourceStr = '';
  /** 图按轨道高度缩放后的宽。 */
  @Prop @Watch('cut') natural: number = 0;
  @Prop @Watch('cut') lane: number = 0;
  @Prop laneHeight: number = 0;
  @Prop @Watch('cut') stretch: ThemePackageTrackStretch | null = null;
  /** 单轨道里拿已读图去掉颜色、变淡来当未读图。 */
  @Prop faded: boolean = false;
  @State private pieces: TrackStretchPiece[] = [];
  @State private slots: number[] = [];

  aboutToAppear(): void {
    this.cut();
  }

  cut(): void {
    const stretch = this.stretch;
    this.pieces = stretch ?
      trackStretchPieces(this.lane, this.natural, stretch.left, stretch.right, stretch.round) : [];
    if (this.slots.length !== this.pieces.length) {
      this.slots = this.pieces.map((_piece: TrackStretchPiece, index: number): number => index);
    }
  }

  /** 块数变少的那一刻，多出来的格子还会再取一次。 */
  private piece(index: number): TrackStretchPiece {
    return this.pieces[index] ?? new TrackStretchPiece();
  }

  build() {
    if (this.stretch) {
      Stack({ alignContent: Alignment.TopStart }) {
        // 按下标取，调两端时只改尺寸和位置，图片不重新加载。
        ForEach(this.slots, (index: number) => {
          Stack({ alignContent: Alignment.TopStart }) {
            Image(this.image)
              .width(this.piece(index).imageWidth)
              .height(this.laneHeight)
              .objectFit(ImageFit.Fill)
              .interpolation(ImageInterpolation.Medium)
              .colorFilter(trackLayerFilter(this.faded))
              .draggable(false)
              .position({ x: this.piece(index).imageX - this.piece(index).x, y: 0 })
          }
          .width(this.piece(index).width)
          .height(this.laneHeight)
          .clip(true)
          .position({ x: this.piece(index).x, y: 0 })
        }, (index: number) => `piece_${index}`)
      }
      .width(this.lane)
      .height(this.laneHeight)
      // 相邻两块有一像素重叠，要先合成一整条再变淡，不然接缝处会深一道。
      .renderGroup(this.faded)
      .opacity(this.faded ? TRACK_FADED_OPACITY : 1)
    } else {
      Row()
        .width(this.lane)
        .height(this.laneHeight)
        .backgroundImage(this.image, ImageRepeat.X)
        .backgroundImageSize({ width: this.natural, height: this.laneHeight })
    }
  }
}

/**
 * 主题进度条的轨道图（C 层）：铺在系统 Slider 底下，Slider 自己的轨道设成透明只管手势。
 * 已读段、未读段各按轨道高度左右重复或整条拉长，单轨道时两张整条图叠在一起、按进度露上层或下层；起点、终点的小饰物压在两端。inset 是滑块半宽，系统轨道从这里开始。
 */
@Component
export struct ProgressTrackImages {
  @Prop look: ProgressBarLook = new ProgressBarLook();
  /** 已读比例 0–1。 */
  @Prop fraction: number = 0;
  @Prop inset: number = 9;
  @State private lane: number = 0;

  private readWidth(): number {
    return this.lane * Math.max(0, Math.min(1, this.fraction));
  }

  /**
   * 未读图从哪里开始露出来。已读图是循环图案时从头铺，垫在已读图下面；已读图整条拉长时只露滑块后面那段，
   * 不然两端是圆头的已读图底下会露出未读图的方角。单轨道同样只露后面，除非主题要求一直垫着。
   */
  private restFrom(): number {
    if (this.look.trackLayers && this.look.trackUnder) return 0;
    return this.look.hasTrackFill && this.look.trackFillStretch ? this.readWidth() : 0;
  }

  build() {
    Stack() {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          if (this.look.hasTrackRest && this.lane > 0) {
            ProgressTrackStrip({
              image: this.look.trackRest,
              natural: this.look.trackRestWidth,
              lane: this.lane,
              laneHeight: this.look.trackHeight,
              stretch: this.look.trackRestStretch,
              faded: this.look.trackRestFaded
            })
              .clipShape(new RectShape({ width: this.lane - this.restFrom(), height: this.look.trackHeight })
                .offset({ x: this.restFrom(), y: 0 }))
          }
          if (this.look.hasTrackFill && this.lane > 0) {
            ProgressTrackStrip({
              image: this.look.trackFill,
              natural: this.look.trackFillWidth,
              lane: this.lane,
              laneHeight: this.look.trackHeight,
              stretch: this.look.trackFillStretch
            })
              .clipShape(new RectShape({ width: this.readWidth(), height: this.look.trackHeight }))
              .visibility(this.readWidth() > 0 ? Visibility.Visible : Visibility.Hidden)
          }
        }
        .layoutWeight(1)
        .height(this.look.trackHeight)
        .clip(true)
        .onSizeChange((_old: SizeOptions, next: SizeOptions): void => {
          this.lane = Number(next.width) || 0;
        })
      }
      .width('100%')
      .padding({ left: this.inset, right: this.inset })

      if (this.look.hasTrackStart || this.look.hasTrackEnd) {
        Row() {
          if (this.look.hasTrackStart) {
            Image(this.look.trackStart)
              .width(this.look.trackStartWidth)
              .height(ThemeProgressBar.endHeight(this.look))
              .objectFit(ImageFit.Contain)
          }
          Blank().layoutWeight(1)
          if (this.look.hasTrackEnd) {
            Image(this.look.trackEnd)
              .width(this.look.trackEndWidth)
              .height(ThemeProgressBar.endHeight(this.look))
              .objectFit(ImageFit.Contain)
          }
        }
        .width('100%')
        .padding({
          left: Math.max(0, this.inset - this.look.trackStartWidth / 2),
          right: Math.max(0, this.inset - this.look.trackEndWidth / 2)
        })
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
