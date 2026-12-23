import { Context } from '@kit.AbilityKit';
import { fileUri } from '../../platform/FileUri';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { TrackImageVerdict } from '../../theme/share/ProgressTrackImage';
import {
  PROGRESS_STRETCH_MIN_MIDDLE,
  normalizeProgressBar,
  progressBarImage,
  progressBarStretch,
  setProgressBarImage,
  setProgressBarStretch,
  ThemePackageProgressBar,
  ThemePackageTrackStretch
} from '../../theme/share/ThemePackageFormat';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { ImageFileSize } from '../../utils/ImageFileSize';
import { ProgressTrackFile } from '../../utils/ProgressTrackFile';
import { ShelfOrnamentImage } from '../../utils/ShelfOrnamentImage';
import { ProgressBarDraftPreview } from './ProgressBarDraftPreview';

/** 一次调整：整份进度条（图已换成能直接读的地址，预览要用），以及这一模式能调的格子。 */
export class TrackStretchRequest {
  bar: ThemePackageProgressBar = new ThemePackageProgressBar();
  dark: boolean = false;
  /** 有自己的图的已读、未读格子（深色带 Dark）；没有的不能调。 */
  slots: string[] = [];
  slot: string = '';
  accentColor: string = '#007DFF';
}

/** 一格的结果。 */
export class TrackStretchResult {
  slot: string = '';
  /** null 是左右重复。 */
  stretch: ThemePackageTrackStretch | null = null;
  /** 去过底色的新图（缓存目录里的路径）；没去过为空。 */
  image: string = '';
}

const GUIDE_COLOR: string = '#E0393E';
const REPEAT_SAMPLES: number[] = [0, 1, 2];

function copyBar(source: ThemePackageProgressBar): ThemePackageProgressBar {
  return normalizeProgressBar(source) ?? new ThemePackageProgressBar();
}

/** 一行二选一。用组件而不是 @Builder：选中状态按值传进 @Builder 不会刷新。 */
@Component
export struct TrackOptionRow {
  @Prop label: string = '';
  @Prop first: string = '';
  @Prop second: string = '';
  @Prop firstSelected: boolean = true;
  onPick: (first: boolean) => void = (_first: boolean): void => {};

  build() {
    Row({ space: AppSpacing.SM }) {
      Text(this.label).fontSize(AppFontSize.CAPTION).fontColor('#C9CED4').width(52)
      Row() {
        Text(this.first)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.firstSelected ? '#FFFFFF' : '#C9CED4')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(32)
          .borderRadius(16)
          .backgroundColor(this.firstSelected ? '#3A4048' : Color.Transparent)
          .accessibilitySelected(this.firstSelected)
          .onClick(() => this.onPick(true))
        Text(this.second)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.firstSelected ? '#C9CED4' : '#FFFFFF')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(32)
          .borderRadius(16)
          .backgroundColor(this.firstSelected ? Color.Transparent : '#3A4048')
          .accessibilitySelected(!this.firstSelected)
          .onClick(() => this.onPick(false))
      }
      .layoutWeight(1)
      .padding(2)
      .borderRadius(18)
      .backgroundColor('#22262B')
    }
    .width('100%')
  }
}

/**
 * 轨道图铺法页：选“重复图案”还是“整条拉长”，拉长时用两条红线定左右两端，下面的进度条按阅读页的画法实时跟着变。
 * 外观沿用气泡的拉伸区域页（深色底，左上取消、右上使用）。点“使用”才交回，取消什么都不改。
 */
@Component
export struct ThemeTrackStretcher {
  @Prop request: TrackStretchRequest = new TrackStretchRequest();
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  onDone: (results: TrackStretchResult[]) => void = (_results: TrackStretchResult[]): void => {};
  onCancel: () => void = (): void => {};
  @State private draft: ThemePackageProgressBar = new ThemePackageProgressBar();
  @State private slot: string = '';
  /** 当前这张图的判断结果；还没看完是 null。 */
  @State private verdict: TrackImageVerdict | null = null;
  @State private areaWidth: number = 0;
  @State private failed: boolean = false;
  @State private clearing: boolean = false;
  // 去过底色的格子 → 新图路径。
  private cleared: Map<string, string> = new Map<string, string>();
  // 切到“重复图案”再切回来时，刚才拖好的两端还在。
  private lastStretch: Map<string, ThemePackageTrackStretch> = new Map<string, ThemePackageTrackStretch>();
  private startValue: number = 0;
  private handedOver: boolean = false;

  aboutToAppear(): void {
    this.draft = copyBar(this.request.bar);
    this.slot = this.request.slot;
    this.inspect();
  }

  aboutToDisappear(): void {
    // 点“使用”交回去的图由页面复制完再删；取消、返回键离开的在这里清。
    if (!this.handedOver) this.cleared.forEach((path: string): void => ShelfOrnamentImage.removeTemp(path));
  }

  private imageUri(): string {
    return progressBarImage(this.draft, this.slot);
  }

  private stretch(): ThemePackageTrackStretch | null {
    return progressBarStretch(this.draft, this.slot);
  }

  private aspect(): number {
    return Math.max(0.05, ImageFileSize.aspect(this.imageUri()) || 1);
  }

  private async inspect(): Promise<void> {
    const uri = this.imageUri();
    try {
      const verdict = await ProgressTrackFile.analyse(uri);
      if (uri !== this.imageUri()) return;
      this.failed = false;
      this.verdict = verdict;
    } catch (e) {
      console.error('读取轨道图失败:', e);
      if (uri === this.imageUri()) this.failed = true;
    }
  }

  private setStretch(value: ThemePackageTrackStretch | null): void {
    const next = copyBar(this.draft);
    setProgressBarStretch(next, this.slot, value);
    this.draft = next;
  }

  private pickSlot(slot: string): void {
    if (slot === this.slot) return;
    this.slot = slot;
    this.verdict = null;
    this.inspect();
  }

  private pickMode(repeat: boolean): void {
    const current = this.stretch();
    if (repeat === (current === null)) return;
    if (repeat) {
      if (current) this.lastStretch.set(this.slot, current);
      this.setStretch(null);
      return;
    }
    this.setStretch(this.lastStretch.get(this.slot) || this.autoStretch(false));
  }

  private autoStretch(round: boolean): ThemePackageTrackStretch {
    const value = new ThemePackageTrackStretch();
    value.left = this.verdict ? this.verdict.left : 0;
    value.right = this.verdict ? this.verdict.right : 0;
    value.round = round;
    return value;
  }

  private setEnd(left: boolean, value: number): void {
    const current = this.stretch();
    if (!current) return;
    const next = new ThemePackageTrackStretch();
    const other = left ? current.right : current.left;
    const share = Math.max(0, Math.min(1 - PROGRESS_STRETCH_MIN_MIDDLE - other, value));
    next.left = left ? share : current.left;
    next.right = left ? current.right : share;
    next.round = current.round;
    this.setStretch(next);
  }

  private setRound(round: boolean): void {
    const current = this.stretch();
    if (!current) return;
    const next = new ThemePackageTrackStretch();
    next.left = current.left;
    next.right = current.right;
    next.round = round;
    this.setStretch(next);
  }

  private async clearBackground(): Promise<void> {
    if (this.clearing) return;
    this.clearing = true;
    const slot = this.slot;
    try {
      const path = await ProgressTrackFile.clearBackground(getContext(this) as Context, this.imageUri());
      if (!path) {
        HdsFeedback.showToast('这张图的底色不是单一颜色，去不掉');
        return;
      }
      ShelfOrnamentImage.removeTemp(this.cleared.get(slot) || '');
      this.cleared.set(slot, path);
      const next = copyBar(this.draft);
      // 图片组件只认 file:// 地址，交回去时仍给沙箱路径。
      setProgressBarImage(next, slot, fileUri.getUriFromPath(path));
      this.draft = next;
      if (slot === this.slot) await this.inspect();
    } catch (e) {
      console.error('去掉轨道图底色失败:', e);
      HdsFeedback.showToast('没能去掉底色，换一张透明底的图试试');
    } finally {
      this.clearing = false;
    }
  }

  private results(): TrackStretchResult[] {
    return this.request.slots.map((slot: string): TrackStretchResult => {
      const result = new TrackStretchResult();
      result.slot = slot;
      result.stretch = progressBarStretch(this.draft, slot);
      result.image = this.cleared.get(slot) || '';
      return result;
    });
  }

  private slotLabel(slot: string): string {
    return slot.startsWith('trackFill') ? '已读' : '未读';
  }

  private readout(): string {
    const stretch = this.stretch();
    if (!stretch && !this.verdict) return '';
    if (!stretch) return this.verdict?.stretch ? '左右边缘接不上，会看到一段段的断口' : '左右边缘能接上，适合重复';
    const left = Math.round(stretch.left * 100);
    const right = Math.round(stretch.right * 100);
    return `左端 ${left}% · 中段 ${100 - left - right}% · 右端 ${right}%`;
  }

  private displayWidth(): number {
    return Math.min(Math.max(60, this.areaWidth - 68), 140 * this.aspect());
  }

  private displayHeight(): number {
    return this.displayWidth() / this.aspect();
  }

  private sampleWidth(): number {
    return Math.min((Math.max(60, this.areaWidth - 48)) / REPEAT_SAMPLES.length, 64 * this.aspect());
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
        Text(this.request.slots.length > 1 ? '轨道图铺法' : `轨道图铺法 · ${this.slotLabel(this.slot)}`)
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
          .enabled(!this.clearing)
          .onClick(() => {
            this.handedOver = true;
            this.onDone(this.results());
          })
      }
      .width('100%')
      .height(56 + this.statusBarHeight)
      .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: this.statusBarHeight })

      Scroll() {
        Column({ space: AppSpacing.MD }) {
          Column({ space: AppSpacing.SM }) {
            if (this.request.slots.length > 1) {
              TrackOptionRow({
                label: '图片',
                first: this.slotLabel(this.request.slots[0]),
                second: this.slotLabel(this.request.slots[1]),
                firstSelected: this.slot === this.request.slots[0],
                onPick: (first: boolean): void => this.pickSlot(this.request.slots[first ? 0 : 1])
              })
            }
            TrackOptionRow({
              label: '铺法',
              first: '重复图案',
              second: '整条拉长',
              firstSelected: this.stretch() === null,
              onPick: (first: boolean): void => this.pickMode(first)
            })
          }
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XS })

          Stack() {
            if (this.failed) {
              Text('这张图片打不开，换一张试试')
                .fontSize(AppFontSize.BODY)
                .fontColor('#C9CED4')
                .padding(AppSpacing.XXL)
            } else if (this.areaWidth > 0) {
              if (this.stretch() !== null) {
                this.guideStage()
              } else {
                this.repeatStage()
              }
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 120 })
          .padding({ top: 30, bottom: 30 })
          .backgroundColor('#1D2024')

          Row({ space: AppSpacing.MD }) {
            Text(this.readout())
              .fontSize(AppFontSize.CAPTION)
              .fontColor('#9DA5AE')
              .layoutWeight(1)
            if (this.stretch() !== null) {
              Text('自动找两端')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(ThemeRuntime.accentColor(true))
                .height(32)
                .onClick(() => this.setStretch(this.autoStretch(this.stretch()?.round === true)))
            }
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

          Column({ space: AppSpacing.SM }) {
            if (this.stretch() !== null) {
              TrackOptionRow({
                label: '中段',
                first: '拉伸',
                second: '平铺花纹',
                firstSelected: this.stretch()?.round !== true,
                onPick: (first: boolean): void => this.setRound(!first)
              })
            }
            if (this.verdict?.opaque) {
              Row({ space: AppSpacing.MD }) {
                Text(this.verdict?.plainBackground ? '图片不透明，四角会露出底色' :
                  '图片不透明，形状外面会露出底色。建议换成透明底的 PNG 或 WebP')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor('#F4C26B')
                  .layoutWeight(1)
                if (this.verdict?.plainBackground) {
                  Text(this.clearing ? '处理中…' : '去掉底色')
                    .fontSize(AppFontSize.CAPTION)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#F4C26B')
                    .height(32)
                    .onClick(() => {
                      this.clearBackground();
                    })
                }
              }
              .width('100%')
              .backgroundColor('#2E2614')
              .borderRadius(8)
              .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
            }
          }
          .padding({ left: AppSpacing.LG, right: AppSpacing.LG })

          Text(this.stretch() !== null ? '拖动红线：红线之间会被拉长，两侧保持原样。哪一侧是平的，就把那条红线拖到边上' :
            '花边、圆点这类左右能接上的图适合重复；一根面包、一支铅笔这样的图选“整条拉长”')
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

  /** 三张挨着画，接不接得上一眼能看出来。 */
  @Builder
  repeatStage() {
    Row() {
      ForEach(REPEAT_SAMPLES, (index: number) => {
        Image(this.imageUri())
          .width(this.sampleWidth())
          .height(this.sampleWidth() / this.aspect())
          .objectFit(ImageFit.Fill)
          .draggable(false)
          .border({ width: { left: index === 0 ? 0 : 1 }, color: '#99E0393E', style: BorderStyle.Dashed })
      }, (index: number) => `repeat_${index}`)
    }
  }

  @Builder
  guideStage() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.imageUri())
        .width(this.displayWidth())
        .height(this.displayHeight())
        .objectFit(ImageFit.Fill)
        .draggable(false)
      Column()
        .width(Math.max(0, 1 - (this.stretch()?.left ?? 0) - (this.stretch()?.right ?? 0)) * this.displayWidth())
        .height(this.displayHeight())
        .backgroundColor('#29E0393E')
        .position({ x: (this.stretch()?.left ?? 0) * this.displayWidth(), y: 0 })
        .hitTestBehavior(HitTestMode.None)
      this.guide(true)
      this.guide(false)
    }
    .width(this.displayWidth())
    .height(this.displayHeight())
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
    .height(this.displayHeight() + 40)
    .position({
      x: (left ? (this.stretch()?.left ?? 0) : 1 - (this.stretch()?.right ?? 0)) * this.displayWidth() - 16,
      y: -20
    })
    .accessibilityText(left ? '左端红线' : '右端红线')
    .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 1 })
      .onActionStart(() => {
        this.startValue = (left ? this.stretch()?.left : this.stretch()?.right) ?? 0;
      })
      .onActionUpdate((event: GestureEvent) => {
        const delta = event.offsetX / Math.max(1, this.displayWidth());
        this.setEnd(left, this.startValue + (left ? delta : -delta));
      }))
  }
}
