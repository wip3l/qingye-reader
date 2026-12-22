import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { ProgressBarLook, ProgressSliderDefaults, ProgressSliderModifier, ThemeProgressBar } from '../../theme/ThemeProgressBar';
import {
  PROGRESS_THUMB_SHAPE_NAMES,
  PROGRESS_THUMB_SHAPES,
  progressBarImage,
  ThemePackageProgressBar
} from '../../theme/share/ThemePackageFormat';
import { AdaptiveColorPicker } from '../AdaptiveColorPicker';
import { ProgressTrackImages } from '../common/ProgressTrackImages';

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

const TRACK_SLOTS: ProgressSlot[] = [
  new ProgressSlot('trackFill', '已读'),
  new ProgressSlot('trackRest', '未读'),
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

/**
 * 主题编辑器里的“进度条”一块：上面一条可拖的预览，下面是颜色与形状、滑块图、轨道图三层。
 * 颜色和图按当前编辑的模式写（深色没写的沿用浅色），形状、粗细、大小两种模式共用。只管显示和回调，存哪里由页面定。
 */
@Component
export struct ProgressBarSchemeEditor {
  @Prop bar: ThemePackageProgressBar = new ThemePackageProgressBar();
  /** 方案里有没有设过进度条（bar 为空白的默认值时为 false）。 */
  @Prop hasBar: boolean = false;
  @Prop editDark: boolean = false;
  @Prop appDarkMode: boolean = false;
  @Prop accentColor: string = '#007DFF';
  /** 正在编辑的方案这一模式的强调色：没设已读颜色时进度条跟它走，和应用当前的强调色不是一回事。 */
  @Prop schemeAccentColor: string = '#007DFF';
  @Prop textColor: string = '#E6000000';
  @Prop subTextColor: string = '#99000000';
  @Prop inputColor: string = '#0D000000';
  @Prop dimmed: boolean = false;
  @State previewValue: number = 46;
  mapUri: (path: string) => string = (_path: string): string => '';
  onChange: (change: (bar: ThemePackageProgressBar) => void, notice: string) => void =
    (_change: (bar: ThemePackageProgressBar) => void, _notice: string): void => {};
  onSlotTap: (slot: string, hasOwn: boolean) => void = (_slot: string, _hasOwn: boolean): void => {};
  onReset: () => void = (): void => {};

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

  private look(): ProgressBarLook | null {
    return this.hasBar ? ThemeProgressBar.fromSource(this.bar, this.editDark, this.mapUri) : null;
  }

  private trackLook(): ProgressBarLook | null {
    const look = this.look();
    return look && look.hasTrackImage() ? look : null;
  }

  private previewModifier(): ProgressSliderModifier {
    const defaults = new ProgressSliderDefaults();
    defaults.thickness = 4;
    defaults.trackColor = this.editDark ? '#33FFFFFF' : '#1F000000';
    defaults.selectedColor = this.schemeAccentColor;
    defaults.blockColor = '#FFFFFF';
    defaults.blockBorderColor = this.schemeAccentColor;
    defaults.blockBorderWidth = 2;
    defaults.blockSize = 18;
    return ThemeProgressBar.sliderFor(this.look(), 3, defaults);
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

      Stack() {
        if (this.trackLook() !== null) {
          ProgressTrackImages({
            look: this.trackLook() as ProgressBarLook,
            fraction: this.previewValue / 100,
            inset: ((this.trackLook() as ProgressBarLook).hasThumbImage ?
              (this.trackLook() as ProgressBarLook).thumbWidth : 18) / 2
          })
        }
        Slider({ value: this.previewValue, min: 0, max: 100, step: 1 })
          .width('100%')
          .height(44)
          .attributeModifier(this.previewModifier())
          .accessibilityText('进度条预览')
          .onChange((value: number) => {
            this.previewValue = value;
          })
      }
      .width('100%')
      .height(44)
      .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
      .borderRadius(ThemeRuntime.mediumRadius())
      .backgroundColor(this.editDark ? '#1E2124' : '#F7F5F0')

      this.chipRow('轨道粗细', THICKNESS_NAMES, nearestIndex(THICKNESS_VALUES, this.bar.thickness),
        (index: number): void => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            bar.thickness = THICKNESS_VALUES[index];
          }, '');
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

      this.chipRow('滑块形状', ['系统', ...PROGRESS_THUMB_SHAPE_NAMES],
        this.bar.thumbShape ? PROGRESS_THUMB_SHAPES.indexOf(this.bar.thumbShape) + 1 : 0,
        (index: number): void => {
          this.onChange((bar: ThemePackageProgressBar): void => {
            bar.thumbShape = index === 0 ? '' : PROGRESS_THUMB_SHAPES[index - 1];
          }, '');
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
          this.chipRow('大小', SIZE_NAMES, nearestIndex(THUMB_SIZES, this.bar.thumbSize), (index: number): void => {
            this.onChange((bar: ThemePackageProgressBar): void => {
              bar.thumbSize = THUMB_SIZES[index];
            }, '');
          })
          this.chipRow('按住', ['拿起来', '不动'], this.bar.thumbLift ? 0 : 1, (index: number): void => {
            this.onChange((bar: ThemePackageProgressBar): void => {
              bar.thumbLift = index === 0;
            }, '');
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
        .padding({ top: AppSpacing.XS })
      Row({ space: AppSpacing.LG }) {
        ForEach(TRACK_SLOTS, (item: ProgressSlot) => {
          this.imageSlot(item.slot, item.label)
        }, (item: ProgressSlot) => `progress_slot_${item.slot}`)
      }
      .width('100%')
      this.chipRow('轨道图高', SIZE_NAMES, nearestIndex(TRACK_HEIGHTS, this.bar.trackHeight), (index: number): void => {
        this.onChange((bar: ThemePackageProgressBar): void => {
          bar.trackHeight = TRACK_HEIGHTS[index];
        }, '');
      })

      Text('滑块图、轨道图用透明底的 PNG 或 WebP；轨道图要能左右无缝拼接。阅读页跳转条三层都用，听书和视频的' +
        '播放进度不铺轨道图，书架和听页的细进度条只用颜色。')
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

  @Builder
  chipRow(label: string, names: string[], selected: number, onPick: (index: number) => void) {
    Row({ space: AppSpacing.XS }) {
      Text(label)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor)
        .width(56)
      ForEach(names, (name: string, index: number) => {
        Text(name)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(index === selected ? this.accentColor : this.subTextColor)
          .fontWeight(index === selected ? FontWeight.Medium : FontWeight.Normal)
          .textAlign(TextAlign.Center)
          .constraintSize({ minWidth: 44 })
          .padding({ left: 8, right: 8 })
          .height(30)
          .borderRadius(15)
          .backgroundColor(index === selected ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) : Color.Transparent)
          .accessibilitySelected(index === selected)
          .onClick(() => {
            if (index !== selected) onPick(index);
          })
      }, (name: string, index: number) => `${label}_${index}_${name}`)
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
    .onClick(() => this.onSlotTap(this.modeSlot(slot), !!this.ownImage(slot)))
  }
}
