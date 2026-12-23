import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import {
  normalizeProgressBar,
  PROGRESS_STRETCH_MIN_MIDDLE,
  progressBarLayersStretch,
  setProgressBarLayersStretch,
  ThemePackageProgressBar,
  ThemePackageTrackStretch
} from '../../theme/share/ThemePackageFormat';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { ImageFileSize } from '../../utils/ImageFileSize';
import { ProgressTrackFile } from '../../utils/ProgressTrackFile';
import { TRACK_FADED_OPACITY, trackLayerFilter } from '../common/ProgressTrackImages';
import { ProgressBarDraftPreview } from './ProgressBarDraftPreview';
import { TrackOptionRow } from './ThemeTrackStretcher';

/** 一次调整：整份进度条（图已换成能直接读的地址）和正在改的模式。 */
export class TrackEndsRequest {
  bar: ThemePackageProgressBar = new ThemePackageProgressBar();
  dark: boolean = false;
  accentColor: string = '#007DFF';
}

const GUIDE_COLOR: string = '#E0393E';
/** 每头放大显示图高这么多倍宽的一段；图不够长时最多各显示将近一半。 */
const WINDOW_HEIGHTS: number = 3;
const WINDOW_MAX_SHARE: number = 0.48;
const PANE_MAX_HEIGHT: number = 96;
const ROW_LABEL_WIDTH: number = 28;
const PANE_GAP: number = 12;
const LAYER_GAP: number = 14;
const PANE_TITLE_HEIGHT: number = 20;

/**
 * 单轨道的“两端位置”页：把图的左右两头放大，上层、下层叠成两行，用同一对红线定两端，两层不会错位。
 * 外观同轨道图铺法页。点“使用”才交回，取消什么都不改。
 */
@Component
export struct ThemeTrackEnds {
  @Prop request: TrackEndsRequest = new TrackEndsRequest();
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  onDone: (ends: ThemePackageTrackStretch) => void = (_ends: ThemePackageTrackStretch): void => {};
  onCancel: () => void = (): void => {};
  @State private draft: ThemePackageProgressBar = new ThemePackageProgressBar();
  @State private areaWidth: number = 0;
  /** 每头显示图宽的多大一段；进来时定好，拖动中不变。 */
  private share: number = WINDOW_MAX_SHARE;
  private startValue: number = 0;

  aboutToAppear(): void {
    this.draft = normalizeProgressBar(this.request.bar) ?? new ThemePackageProgressBar();
    const ends = this.ends();
    this.share = Math.min(WINDOW_MAX_SHARE,
      Math.max(WINDOW_HEIGHTS / this.aspect(), ends.left + 0.02, ends.right + 0.02));
  }

  private upper(): string {
    return this.request.dark && this.draft.trackFillDark ? this.draft.trackFillDark : this.draft.trackFill;
  }

  /** 没传下层时是空串，用上层变淡。 */
  private lower(): string {
    return this.request.dark && this.draft.trackRestDark ? this.draft.trackRestDark : this.draft.trackRest;
  }

  private aspect(): number {
    return Math.max(0.25, ImageFileSize.aspect(this.upper()) || 1);
  }

  private ends(): ThemePackageTrackStretch {
    return progressBarLayersStretch(this.draft, this.request.dark);
  }

  private paneHeight(): number {
    const width = (this.areaWidth - AppSpacing.LG * 2 - ROW_LABEL_WIDTH - PANE_GAP * 2) / 2;
    return Math.max(8, Math.min(PANE_MAX_HEIGHT, width / (this.share * this.aspect())));
  }

  private imageWidth(): number {
    return this.paneHeight() * this.aspect();
  }

  private paneWidth(): number {
    return this.imageWidth() * this.share;
  }

  private linesHeight(): number {
    return this.paneHeight() * 2 + LAYER_GAP;
  }

  private update(left: number, right: number, round: boolean): void {
    const next = normalizeProgressBar(this.draft) ?? new ThemePackageProgressBar();
    const value = new ThemePackageTrackStretch();
    value.left = left;
    value.right = right;
    value.round = round;
    setProgressBarLayersStretch(next, this.request.dark, value);
    this.draft = next;
  }

  private setEnd(left: boolean, value: number): void {
    const ends = this.ends();
    const other = left ? ends.right : ends.left;
    const share = Math.max(0, Math.min(this.share, 1 - PROGRESS_STRETCH_MIN_MIDDLE - other, value));
    this.update(left ? share : ends.left, left ? ends.right : share, ends.round);
  }

  private async findEnds(): Promise<void> {
    try {
      const found = await ProgressTrackFile.sharedEnds(this.upper(), this.lower());
      this.update(Math.min(this.share, found.left), Math.min(this.share, found.right), this.ends().round);
    } catch (e) {
      console.error('自动找轨道图两端失败:', e);
      HdsFeedback.showToast('图片打不开，没能找到两端');
    }
  }

  private readout(): string {
    const left = Math.round(this.ends().left * 100);
    const right = Math.round(this.ends().right * 100);
    return `左端 ${left}% · 中段 ${100 - left - right}% · 右端 ${right}%`;
  }

  build() {
    Column() {
      Row({ space: AppSpacing.MD }) {
        Button('取消', { type: ButtonType.Capsule })
          .height(36)
          .fontSize(AppFontSize.BODY)
          .fontColor('#FFFFFF')
          .backgroundColor('#2A2F35')
          .onClick(() => this.onCancel())
        Text('两端位置')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
        Button('使用', { type: ButtonType.Capsule })
          .height(36)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.onFillColor(ThemeRuntime.accentColor(true)))
          .backgroundColor(ThemeRuntime.accentColor(true))
          .onClick(() => this.onDone(this.ends()))
      }
      .width('100%')
      .height(56 + this.statusBarHeight)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: this.statusBarHeight })

      Scroll() {
        Column({ space: AppSpacing.MD }) {
          Row({ space: PANE_GAP }) {
            if (this.areaWidth > 0) {
              Column({ space: LAYER_GAP }) {
                Text('上层').fontSize(AppFontSize.CAPTION).fontColor('#9DA5AE').height(this.paneHeight())
                Text('下层').fontSize(AppFontSize.CAPTION).fontColor('#9DA5AE').height(this.paneHeight())
              }
              .width(ROW_LABEL_WIDTH)
              .margin({ top: PANE_TITLE_HEIGHT + LAYER_GAP })
              this.pane(true)
              this.pane(false)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .justifyContent(FlexAlign.Center)
          .constraintSize({ minHeight: 120 })
          .padding({ top: AppSpacing.LG, bottom: 38 })
          .backgroundColor('#1D2024')

          Row({ space: AppSpacing.MD }) {
            Text(this.readout())
              .fontSize(AppFontSize.CAPTION)
              .fontColor('#9DA5AE')
              .layoutWeight(1)
            Text('自动找两端')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.accentColor(true))
              .height(32)
              .onClick(() => {
                this.findEnds();
              })
          }
          .width('100%')
          .constraintSize({ minHeight: 32 })
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG })

          Column() {
            ProgressBarDraftPreview({
              bar: this.draft,
              dark: this.request.dark,
              accentColor: this.request.accentColor
            })
          }
          .width('100%')
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG })

          Column() {
            TrackOptionRow({
              label: '中段',
              first: '拉伸',
              second: '平铺花纹',
              firstSelected: !this.ends().round,
              onPick: (first: boolean): void => this.update(this.ends().left, this.ends().right, !first)
            })
          }
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG })

          Text('这里只放大两头。红线外侧保持原样，中间随屏幕宽度拉长或压短，上层和下层一起变')
            .fontSize(AppFontSize.CAPTION)
            .fontColor('#8E969F')
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ left: AppSpacing.LG, right: AppSpacing.LG, bottom: AppSpacing.XXL + this.navBarHeight })
        }
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#111417')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_old: Area, area: Area) => {
      const width = Number(area.width);
      if (Math.abs(width - this.areaWidth) > 0.5) this.areaWidth = width;
    })
  }

  /** 图的一头：上层、下层各一行，红线贯穿两行。left 是固定值，会变的都在里面现取。 */
  @Builder
  pane(left: boolean) {
    Column({ space: LAYER_GAP }) {
      Text(left ? '左端' : '右端')
        .fontSize(AppFontSize.CAPTION)
        .fontColor('#9DA5AE')
        .height(PANE_TITLE_HEIGHT)
      Stack({ alignContent: Alignment.TopStart }) {
        Column({ space: LAYER_GAP }) {
          this.crop(left, true)
          this.crop(left, false)
        }
        Column()
          .width(Math.max(0, this.share - (left ? this.ends().left : this.ends().right)) * this.imageWidth())
          .height(this.linesHeight())
          .backgroundColor('#29E0393E')
          .position({ x: left ? this.ends().left * this.imageWidth() : 0, y: 0 })
          .hitTestBehavior(HitTestMode.None)
        this.guide(left)
      }
      .width(this.paneWidth())
      .height(this.linesHeight())
    }
  }

  @Builder
  crop(left: boolean, upper: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(upper ? this.upper() : (this.lower() || this.upper()))
        .width(this.imageWidth())
        .height(this.paneHeight())
        .objectFit(ImageFit.Fill)
        .draggable(false)
        .colorFilter(trackLayerFilter(!upper && !this.lower()))
        .opacity(upper || this.lower() ? 1 : TRACK_FADED_OPACITY)
        .position({ x: left ? 0 : this.paneWidth() - this.imageWidth(), y: 0 })
    }
    .width(this.paneWidth())
    .height(this.paneHeight())
    .clip(true)
  }

  @Builder
  guide(left: boolean) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width(2).height('100%').backgroundColor(GUIDE_COLOR)
      Column()
        .width(16)
        .height(16)
        .borderRadius(8)
        .backgroundColor(GUIDE_COLOR)
        .border({ width: 2, color: '#FFFFFF' })
        .margin({ bottom: -6 })
    }
    .width(32)
    .height(this.linesHeight() + 28)
    .position({
      x: (left ? this.ends().left : this.share - this.ends().right) * this.imageWidth() - 16,
      y: -8
    })
    .accessibilityText(left ? '左端红线' : '右端红线')
    .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 1 })
      .onActionStart(() => {
        this.startValue = left ? this.ends().left : this.ends().right;
      })
      .onActionUpdate((event: GestureEvent) => {
        const delta = event.offsetX / Math.max(1, this.imageWidth());
        this.setEnd(left, this.startValue + (left ? delta : -delta));
      }))
  }
}
