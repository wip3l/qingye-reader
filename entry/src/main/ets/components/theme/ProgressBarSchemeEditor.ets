import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import {
  PROGRESS_THUMB_SHAPE_NAMES,
  PROGRESS_THUMB_SHAPES,
  progressBarHasTrackImage,
  progressBarImage,
  progressBarLayersStretch,
  progressBarStretch,
  ThemePackageProgressBar
} from '../../theme/share/ThemePackageFormat';
import { ProgressTrackFile } from '../../utils/ProgressTrackFile';
import { AdaptiveColorPicker } from '../AdaptiveColorPicker';
import { TRACK_FADED_OPACITY, trackLayerFilter } from '../common/ProgressTrackImages';
import { ProgressBarDraftPreview } from './ProgressBarDraftPreview';

const THICKNESS_VALUES: number[] = [0, 3, 5, 8];
const THICKNESS_NAMES: string[] = ['默认', '细', '中', '粗'];
const THUMB_SIZES: number[] = [24, 28, 34];
const TRACK_HEIGHTS: number[] = [12, 16, 22];
const SIZE_NAMES: string[] = ['小', '中', '大'];

class ProgressSlot {
  slot: string = '';
  label: string = '';

  constructor(slot: string, label: string) {
    this.slot = slot;
    this.label = label;
  }
}

const TRACK_STRIPS: ProgressSlot[] = [
  new ProgressSlot('trackFill', '已读'),
  new ProgressSlot('trackRest', '未读')
];

/** 单轨道时同样两格图换个叫法。 */
const TRACK_LAYERS: ProgressSlot[] = [
  new ProgressSlot('trackFill', '上层 · 已读'),
  new ProgressSlot('trackRest', '下层 · 未读')
];

const TRACK_ENDS: ProgressSlot[] = [
  new ProgressSlot('trackStart', '起点'),
  new ProgressSlot('trackEnd', '终点')
];

function nearestIndex(values: number[], value: number): number {
  let best = 0;
  values.forEach((item: number, index: number): void => {
    if (Math.abs(item - value) < Math.abs(values[best] - value)) best = index;
  });
  return best;
}

/** 一行可选的小标签。用组件而不是 @Builder：选中项按值传进 @Builder 不会刷新。 */
@Component
struct ProgressChipRow {
  @Prop label: string = '';
  @Prop names: string[] = [];
  @Prop selected: number = 0;
  @Prop appDarkMode: boolean = false;
  @Prop accentColor: string = '#007DFF';
  @Prop subTextColor: string = '#99000000';
  onPick: (index: number) => void = (_index: number): void => {};

  build() {
    Row({ space: AppSpacing.XS }) {
      Text(this.label)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .width(56)
      ForEach(this.names, (name: string, index: number) => {
        Text(name)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(index === this.selected ? ThemeRuntime.selectedChipTextColor(this.appDarkMode, this.accentColor) :
            this.subTextColor)
          .fontWeight(index === this.selected ? FontWeight.Medium : FontWeight.Normal)
          .textAlign(TextAlign.Center)
          .constraintSize({ minWidth: 44 })
          .padding({ left: 8, right: 8 })
          .height(30)
          .borderRadius(15)
          .backgroundColor(index === this.selected ? ThemeRuntime.selectedChipColor(this.appDarkMode) :
            Color.Transparent)
          .accessibilitySelected(index === this.selected)
          .onClick(() => {
            if (index !== this.selected) this.onPick(index);
          })
      }, (name: string, index: number) => `${index}_${name}`)
    }
    .width('100%')
  }
}

/** 轨道图的两种铺法：单轨道（两层叠放）与左右拼接。 */
@Component
struct ProgressLayoutSwitch {
  @Prop layers: boolean = true;
  @Prop appDarkMode: boolean = false;
  @Prop accentColor: string = '#007DFF';
  @Prop subTextColor: string = '#99000000';
  @Prop inputColor: string = '#0D000000';
  onPick: (layers: boolean) => void = (_layers: boolean): void => {};

  @Builder
  option(layers: boolean, name: string) {
    Text(name)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.layers === layers ? ThemeRuntime.selectedChipTextColor(this.appDarkMode, this.accentColor) :
        this.subTextColor)
      .fontWeight(this.layers === layers ? FontWeight.Medium : FontWeight.Normal)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .borderRadius(17)
      .backgroundColor(this.layers === layers ? ThemeRuntime.selectedChipColor(this.appDarkMode) : Color.Transparent)
      .accessibilitySelected(this.layers === layers)
      .onClick(() => {
        if (this.layers !== layers) this.onPick(layers);
      })
  }

  build() {
    Row() {
      this.option(true, '单轨道')
      this.option(false, '左右拼接')
    }
    .width('100%')
    .padding(2)
    .borderRadius(19)
    .backgroundColor(this.inputColor)
  }
}

/**
 * 主题编辑器里的“进度条”一块：上面一条可拖的预览，下面是颜色与形状、滑块图、轨道图三层。
 * 颜色和图按当前编辑的模式写（深色没写的沿用浅色），形状、粗细、大小两种模式共用。只管显示和回调，存哪里由页面定。
 */
@Component
export struct ProgressBarSchemeEditor {
  @Prop @Watch('checkBackgrounds') bar: ThemePackageProgressBar = new ThemePackageProgressBar();
  /** 方案里有没有设过进度条（bar 为空白的默认值时为 false）。 */
  @Prop hasBar: boolean = false;
  @Prop @Watch('checkBackgrounds') editDark: boolean = false;
  @Prop appDarkMode: boolean = false;
  @Prop accentColor: string = '#007DFF';
  /** 正在编辑的方案这一模式的强调色：没设已读颜色时进度条跟它走，和应用当前的强调色不是一回事。 */
  @Prop schemeAccentColor: string = '#007DFF';
  @Prop textColor: string = '#E6000000';
  @Prop subTextColor: string = '#99000000';
  @Prop inputColor: string = '#0D000000';
  @Prop dimmed: boolean = false;
  /** 还没传轨道图时点选的铺法；null 是没点过，第一张图传进来后看图决定。 */
  @State private pickedLayers: boolean | null = null;
  /** 单轨道的两端和自动找的一致。 */
  @State private endsAuto: boolean = true;
  /** 整条拉长、但带着纯色底的格子：四角会露出底色，提示去掉。 */
  @State private backgroundSlots: string[] = [];
  mapUri: (path: string) => string = (_path: string): string => '';
  onChange: (change: (bar: ThemePackageProgressBar) => void, notice: string) => void =
    (_change: (bar: ThemePackageProgressBar) => void, _notice: string): void => {};
  /** layers：用户选定的铺法（true 单轨道），null 是还没选过。 */
  onSlotTap: (slot: string, hasOwn: boolean, layers: boolean | null) => void =
    (_slot: string, _hasOwn: boolean, _layers: boolean | null): void => {};
  /** 已经有轨道图时换铺法。 */
  onLayersChange: (layers: boolean) => void = (_layers: boolean): void => {};
  /** 单轨道：调整这一模式两层共用的两端。 */
  onAdjustEnds: () => void = (): void => {};
  /** 调整这张轨道图是重复还是整条拉长。 */
  onAdjustTrack: (slot: string) => void = (_slot: string): void => {};
  onClearBackground: (slots: string[]) => void = (_slots: string[]): void => {};
  onReset: () => void = (): void => {};

  aboutToAppear(): void {
    this.checkBackgrounds();
  }

  /** 重复的图案铺满轨道，看不出底色，不提示。顺带看单轨道的两端是不是自动找的那份。 */
  async checkBackgrounds(): Promise<void> {
    const dark = this.editDark;
    const bar = this.bar;
    const found: string[] = [];
    for (const item of TRACK_STRIPS) {
      const slot = dark ? `${item.slot}Dark` : item.slot;
      const uri = bar.trackLayers || progressBarStretch(bar, slot) ? this.mapUri(progressBarImage(bar, slot)) : '';
      if (!uri) continue;
      try {
        if ((await ProgressTrackFile.analyse(uri)).plainBackground) found.push(slot);
      } catch (_) {
        // 图片读不出来时格子里本来就是空的，不另外提示。
      }
    }
    let auto = true;
    const upper = bar.trackLayers ? this.mapUri(progressBarImage(bar, dark ? 'trackFillDark' : 'trackFill')) : '';
    if (upper) {
      const lower = (dark ? bar.trackRestDark : '') || bar.trackRest;
      const ends = progressBarLayersStretch(bar, dark);
      try {
        const suggested = await ProgressTrackFile.sharedEnds(upper, lower ? this.mapUri(lower) : '');
        auto = suggested.left === ends.left && suggested.right === ends.right;
      } catch (_) {
        // 同上，读不出来就不标“手动”。
      }
    }
    if (dark === this.editDark && bar === this.bar) {
      this.backgroundSlots = found;
      this.endsAuto = auto;
    }
  }

  /** 当前显示哪种铺法；一张图都没有时默认单轨道。 */
  private layersShown(): boolean {
    return progressBarHasTrackImage(this.bar) ? this.bar.trackLayers : this.pickedLayers !== false;
  }

  /** 单轨道里没传下层，这一格显示的是褪色的上层。 */
  private fadedLower(slot: string): boolean {
    return slot === 'trackRest' && !this.bar.trackRest && !(this.editDark && this.bar.trackRestDark) &&
      !!this.shownImage('trackFill');
  }

  private layerNote(slot: string): string {
    if (this.fadedLower(slot)) return '没传，用上层变淡';
    return !this.ownImage(slot) && this.shownImage(slot) ? '沿用浅色' : '';
  }

  private endsLabel(): string {
    if (!this.ownImage('trackFill')) return '沿用浅色';
    const ends = progressBarLayersStretch(this.bar, this.editDark);
    return `${this.endsAuto ? '自动' : '手动'} · 左 ${Math.round(ends.left * 100)}% · 右 ${Math.round(ends.right * 100)}%`;
  }

  private modeSlot(slot: string): string {
    return this.editDark ? `${slot}Dark` : slot;
  }

  private ownImage(slot: string): string {
    return progressBarImage(this.bar, this.modeSlot(slot));
  }

  /** 格子里显示的图：这一模式自己的，深色没传时淡淡地显示浅色那张。 */
  private shownImage(slot: string): string {
    const own = this.ownImage(slot);
    if (own) return this.mapUri(own);
    return this.editDark ? this.mapUri(progressBarImage(this.bar, slot)) : '';
  }

  private restColor(): string {
    return this.editDark ? this.bar.restDark : this.bar.rest;
  }

  private fillColor(): string {
    return this.editDark ? this.bar.fillDark : this.bar.fill;
  }

  private fillEndColor(): string {
    return this.editDark ? this.bar.fillEndDark : this.bar.fillEnd;
  }

  private thumbBorderColor(): string {
    return this.editDark ? this.bar.thumbBorderDark : this.bar.thumbBorder;
  }

  private emptyLabel(lightLabel: string): string {
    return this.editDark ? '沿用浅色' : lightLabel;
  }

  build() {
    Column({ space: AppSpacing.SM }) {
      Row() {
        Text('进度条')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.textColor)
          .layoutWeight(1)
        Text(this.editDark ? '正在改深色' : '正在改浅色')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
      }
      .width('100%')

      ProgressBarDraftPreview({
        bar: this.bar,
        hasBar: this.hasBar,
        dark: this.editDark,
        accentColor: this.schemeAccentColor,
        mapUri: (path: string): string => this.mapUri(path)
      })

      ProgressChipRow({
        label: '轨道粗细',
        names: THICKNESS_NAMES,
        selected: nearestIndex(THICKNESS_VALUES, this.bar.thickness),
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        subTextColor: this.subTextColor,
        onPick: (index: number): void => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            bar.thickness = THICKNESS_VALUES[index];
          }, '');
        }
      })

      AdaptiveColorPicker({
        value: this.fillColor(),
        placeholder: this.editDark && this.bar.fill ? this.bar.fill : this.schemeAccentColor,
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        allowEmpty: true,
        allowAlpha: true,
        emptyOptionLabel: this.emptyLabel('跟随强调色'),
        optionTitle: '已读颜色',
        onColorChange: (color: string) => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            if (this.editDark) {
              bar.fillDark = color;
              if (!color) bar.fillEndDark = '';
            } else {
              bar.fill = color;
              if (!color) bar.fillEnd = '';
            }
          }, '');
        }
      })
      if (this.fillColor()) {
        AdaptiveColorPicker({
          value: this.fillEndColor(),
          placeholder: this.fillColor(),
          appDarkMode: this.appDarkMode,
          accentColor: this.accentColor,
          allowEmpty: true,
          allowAlpha: true,
          emptyOptionLabel: '不渐变',
          optionTitle: '已读渐变到',
          onColorChange: (color: string) => {
            this.onChange((bar: ThemePackageProgressBar): void => {
              if (this.editDark) bar.fillEndDark = color;
              else bar.fillEnd = color;
            }, '');
          }
        })
      }
      AdaptiveColorPicker({
        value: this.restColor(),
        placeholder: this.editDark && this.bar.rest ? this.bar.rest : (this.editDark ? '#33FFFFFF' : '#1F000000'),
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        allowEmpty: true,
        allowAlpha: true,
        emptyOptionLabel: this.emptyLabel('跟原来一样'),
        optionTitle: '未读颜色',
        onColorChange: (color: string) => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            if (this.editDark) bar.restDark = color;
            else bar.rest = color;
          }, '');
        }
      })

      ProgressChipRow({
        label: '滑块形状',
        names: ['系统', ...PROGRESS_THUMB_SHAPE_NAMES],
        selected: this.bar.thumbShape ? PROGRESS_THUMB_SHAPES.indexOf(this.bar.thumbShape) + 1 : 0,
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        subTextColor: this.subTextColor,
        onPick: (index: number): void => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            bar.thumbShape = index === 0 ? '' : PROGRESS_THUMB_SHAPES[index - 1];
          }, '');
        }
      })
      AdaptiveColorPicker({
        value: this.thumbBorderColor(),
        placeholder: this.editDark && this.bar.thumbBorder ? this.bar.thumbBorder : this.schemeAccentColor,
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        allowEmpty: true,
        allowAlpha: true,
        emptyOptionLabel: this.emptyLabel('跟原来一样'),
        optionTitle: '滑块描边',
        onColorChange: (color: string) => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            if (this.editDark) bar.thumbBorderDark = color;
            else bar.thumbBorder = color;
          }, '');
        }
      })

      Row({ space: AppSpacing.LG }) {
        this.imageSlot('thumbImage', '滑块图')
        Column({ space: AppSpacing.XS }) {
          ProgressChipRow({
            label: '大小',
            names: SIZE_NAMES,
            selected: nearestIndex(THUMB_SIZES, this.bar.thumbSize),
            appDarkMode: this.appDarkMode,
            accentColor: this.accentColor,
            subTextColor: this.subTextColor,
            onPick: (index: number): void => {
              this.onChange((bar: ThemePackageProgressBar): void => {
                bar.thumbSize = THUMB_SIZES[index];
              }, '');
            }
          })
          ProgressChipRow({
            label: '按住',
            names: ['拿起来', '不动'],
            selected: this.bar.thumbLift ? 0 : 1,
            appDarkMode: this.appDarkMode,
            accentColor: this.accentColor,
            subTextColor: this.subTextColor,
            onPick: (index: number): void => {
              this.onChange((bar: ThemePackageProgressBar): void => {
                bar.thumbLift = index === 0;
              }, '');
            }
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ top: AppSpacing.XS })

      Text('轨道图')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .width('100%')
        .padding({ top: AppSpacing.XS })
      ProgressLayoutSwitch({
        layers: this.layersShown(),
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        subTextColor: this.subTextColor,
        inputColor: this.inputColor,
        onPick: (layers: boolean): void => {
          if (progressBarHasTrackImage(this.bar)) this.onLayersChange(layers);
          else this.pickedLayers = layers;
        }
      })
      if (this.layersShown()) {
        ForEach(TRACK_LAYERS, (item: ProgressSlot) => {
          this.trackLayer(item.slot, item.label)
        }, (item: ProgressSlot) => `progress_layer_${item.slot}`)
        ProgressChipRow({
          label: '滑块左边',
          names: ['只看上层', '叠在下层上'],
          selected: this.bar.trackUnder ? 1 : 0,
          appDarkMode: this.appDarkMode,
          accentColor: this.accentColor,
          subTextColor: this.subTextColor,
          onPick: (index: number): void => {
            this.onChange((bar: ThemePackageProgressBar): void => {
              bar.trackUnder = index === 1;
            }, '');
          }
        })
        if (this.shownImage('trackFill')) {
          this.endsRow()
        }
      } else {
        ForEach(TRACK_STRIPS, (item: ProgressSlot) => {
          this.trackStrip(item.slot, item.label)
        }, (item: ProgressSlot) => `progress_strip_${item.slot}`)
      }
      if (this.backgroundSlots.length > 0) {
        Row({ space: AppSpacing.SM }) {
          Text('图片不透明，四角会露出底色')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.appDarkMode ? '#F4C26B' : '#76500B')
            .layoutWeight(1)
          Text('去掉底色')
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.appDarkMode ? '#F4C26B' : '#76500B')
            .height(32)
            .onClick(() => this.onClearBackground(this.backgroundSlots.slice()))
        }
        .width('100%')
        .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
        .borderRadius(10)
        .backgroundColor(this.appDarkMode ? '#2E2614' : '#FDF1D8')
      }
      Row({ space: AppSpacing.LG }) {
        ForEach(TRACK_ENDS, (item: ProgressSlot) => {
          this.imageSlot(item.slot, item.label)
        }, (item: ProgressSlot) => `progress_slot_${item.slot}`)
      }
      .width('100%')
      ProgressChipRow({
        label: '轨道图高',
        names: SIZE_NAMES,
        selected: nearestIndex(TRACK_HEIGHTS, this.bar.trackHeight),
        appDarkMode: this.appDarkMode,
        accentColor: this.accentColor,
        subTextColor: this.subTextColor,
        onPick: (index: number): void => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            bar.trackHeight = TRACK_HEIGHTS[index];
          }, '');
        }
      })

      Text((this.layersShown() ?
        '单轨道：两张图画成一样大的细长条，约 15:1（比如 1500×100），透明底的 PNG 或 WebP。只传上层也可以。' :
        '左右拼接：两张图各铺各的，适合花边，以及一左一右的两半图。花边、圆点这类左右能接上的用“重复图案”，' +
        '半截的图用“整条拉长”。图片用透明底的 PNG 或 WebP。') +
        '阅读页跳转条三层都用，听书和视频的播放进度不铺轨道图，书架和听页的细进度条只用颜色。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .width('100%')
      if (this.hasBar) {
        Text('移除进度条设置')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
          .padding({ top: AppSpacing.XS, bottom: AppSpacing.XS })
          .onClick(() => this.onReset())
      }
    }
    .width('100%')
    .padding({ top: AppSpacing.LG })
    .opacity(this.dimmed ? 0.45 : 1)
  }

  private stretchLabel(slot: string): string {
    if (!this.ownImage(slot)) return this.shownImage(slot) ? '沿用浅色' : '';
    return progressBarStretch(this.bar, this.modeSlot(slot)) ? '整条拉长' : '重复图案';
  }

  /** 已读、未读轨道图：一整行宽的格子，右上是当前铺法，点它去调整。slot 是固定值，会变的都在里面现取。 */
  @Builder
  trackStrip(slot: string, label: string) {
    Column() {
      Row() {
        Text(label)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
          .layoutWeight(1)
        if (this.stretchLabel(slot)) {
          Row({ space: 2 }) {
            Text(this.stretchLabel(slot))
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.ownImage(slot) ? this.accentColor : this.subTextColor)
            if (this.ownImage(slot)) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(12)
                .fontColor([this.accentColor])
            }
          }
          .height(32)
          .padding({ left: AppSpacing.MD })
          .enabled(!!this.ownImage(slot))
          .accessibilityGroup(true)
          .accessibilityText(`${label}轨道图铺法，${this.stretchLabel(slot)}`)
          .onClick(() => this.onAdjustTrack(this.modeSlot(slot)))
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 32 })

      Stack() {
        if (this.shownImage(slot)) {
          Image(this.shownImage(slot))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .opacity(this.ownImage(slot) ? 1 : 0.45)
            .draggable(false)
        } else {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(18)
            .fontColor([this.subTextColor])
        }
      }
      .width('100%')
      .height(52)
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(12)
      .backgroundColor(this.ownImage(slot) ? this.inputColor : Color.Transparent)
      .border({ width: this.ownImage(slot) ? 0 : 1.5, color: this.subTextColor, style: BorderStyle.Dashed })
      .accessibilityText(`${label}轨道图${this.ownImage(slot) ? '，已上传' : '，点按上传'}`)
      .onClick(() => this.tapSlot(slot))
    }
    .width('100%')
  }

  private tapSlot(slot: string): void {
    this.onSlotTap(this.modeSlot(slot), !!this.ownImage(slot),
      progressBarHasTrackImage(this.bar) ? this.bar.trackLayers : this.pickedLayers);
  }

  /** 单轨道的一层：整行宽的格子，点它换图。没传下层时格子里是褪色的上层。 */
  @Builder
  trackLayer(slot: string, label: string) {
    Column() {
      Row() {
        Text(label)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
          .layoutWeight(1)
        Text(this.layerNote(slot))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
      }
      .width('100%')
      .constraintSize({ minHeight: 28 })

      Stack() {
        if (this.shownImage(slot) || this.fadedLower(slot)) {
          Image(this.fadedLower(slot) ? this.shownImage('trackFill') : this.shownImage(slot))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .colorFilter(trackLayerFilter(this.fadedLower(slot)))
            .opacity(this.fadedLower(slot) ? TRACK_FADED_OPACITY : (this.ownImage(slot) ? 1 : 0.45))
            .draggable(false)
        } else {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(18)
            .fontColor([this.subTextColor])
        }
      }
      .width('100%')
      .height(48)
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(12)
      .backgroundColor(this.ownImage(slot) ? this.inputColor : Color.Transparent)
      .border({ width: this.ownImage(slot) ? 0 : 1.5, color: this.subTextColor, style: BorderStyle.Dashed })
      .accessibilityText(`${label}轨道图${this.ownImage(slot) ? '，已上传' : '，点按上传'}`)
      .onClick(() => this.tapSlot(slot))
    }
    .width('100%')
  }

  /** 单轨道的两端：平时是自动找好的，点进去能手调；深色没有自己的上层时跟浅色走。 */
  @Builder
  endsRow() {
    Row({ space: AppSpacing.XS }) {
      Text('两端')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .width(56)
      Row({ space: 2 }) {
        Text(this.endsLabel())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.ownImage('trackFill') ? this.accentColor : this.subTextColor)
        if (this.ownImage('trackFill')) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(12)
            .fontColor([this.accentColor])
        }
      }
      .height(30)
      .padding({ left: 8, right: 8 })
      .enabled(!!this.ownImage('trackFill'))
      .accessibilityGroup(true)
      .accessibilityText(`轨道图两端，${this.endsLabel()}`)
      .onClick(() => this.onAdjustEnds())
    }
    .width('100%')
  }

  @Builder
  imageSlot(slot: string, label: string) {
    Column({ space: AppSpacing.XS }) {
      Stack() {
        if (this.shownImage(slot)) {
          Image(this.shownImage(slot))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .opacity(this.ownImage(slot) ? 1 : 0.45)
            .draggable(false)
        } else {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(18)
            .fontColor([this.subTextColor])
        }
      }
      .width(52)
      .height(52)
      .padding(6)
      .borderRadius(10)
      .backgroundColor(this.ownImage(slot) ? this.inputColor : Color.Transparent)
      .border({ width: this.ownImage(slot) ? 0 : 1.5, color: this.subTextColor, style: BorderStyle.Dashed })
      Text(label)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
    }
    .accessibilityGroup(true)
    .accessibilityText(`${label}${this.ownImage(slot) ? '，已上传' : '，点按上传'}`)
    .onClick(() => this.tapSlot(slot))
  }
}
