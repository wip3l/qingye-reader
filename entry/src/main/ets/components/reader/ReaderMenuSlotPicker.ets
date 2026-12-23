import { ReaderMenuSlot, ReaderMenuSlotItem } from '../../core/reader/ReaderMenuSlot';
import { ImmersiveBackButton } from '../ImmersiveBackButton';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { HexColor } from '../../utils/HexColor';

/** 底栏第四格各动作在选择面板里的图标（静态那张；阅读页底栏会按状态换成实心、暂停等）。 */
export function readerMenuSlotBaseIcon(id: string): Resource {
  switch (ReaderMenuSlot.normalize(id)) {
    case ReaderMenuSlot.EYE_CARE: return $r('sys.symbol.brighten_eyes');
    case ReaderMenuSlot.ORIENTATION: return $r('sys.symbol.rectangle_portrait_rotate');
    case ReaderMenuSlot.TTS: return $r('sys.symbol.headphones');
    case ReaderMenuSlot.AUTO_SCROLL: return $r('sys.symbol.text_and_arrow_down');
    case ReaderMenuSlot.RULER: return $r('sys.symbol.ruler');
    case ReaderMenuSlot.COMMENTS: return $r('sys.symbol.ellipsis_bubble');
    case ReaderMenuSlot.BOOKMARK: return $r('sys.symbol.bookmark');
    case ReaderMenuSlot.SEARCH: return $r('sys.symbol.magnifyingglass');
    case ReaderMenuSlot.NOTES: return $r('sys.symbol.highlighter_line');
    case ReaderMenuSlot.TEXT_CONVERT: return $r('sys.symbol.character');
    case ReaderMenuSlot.CACHE: return $r('sys.symbol.download');
    case ReaderMenuSlot.CHANGE_SOURCE: return $r('sys.symbol.arrow_left_arrow_right');
    case ReaderMenuSlot.REPLACE_RULES: return $r('sys.symbol.clean');
    default: return $r('sys.symbol.sun_max');
  }
}

/**
 * “底栏第四个按钮”选择面板：按类分组的图标格，下面是选中项点按、长按做什么。
 * 选中即保存（由页面经 onSelect 落盘）；由阅读页用系统对话框打开，配色跟随应用主题，由页面传入。
 */
@Component
export struct ReaderMenuSlotPicker {
  /** 系统对话框里的内容不跟页面状态刷新，选中项直接订阅设置（保存时先写 AppStorage）。 */
  @StorageProp('readerMenuSlotAction') selected: string = ReaderMenuSlot.DEFAULT;
  dark: boolean = false;
  textColor: string = '#202124';
  subTextColor: string = '#80868B';
  accentColor: string = '#0A59F7';
  onSelect: (id: string) => void = (_id: string): void => {
  };
  onClose: () => void = (): void => {
  };

  build() {
    Column({ space: AppSpacing.XS }) {
      Row() {
        Text('底栏第四个按钮')
          .fontSize(AppFontSize.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor)
          .layoutWeight(1)
        ImmersiveBackButton({
          icon: $r('sys.symbol.xmark'),
          iconOffsetX: 0,
          iconColor: this.dark ? '#FFFFFFFF' : '#FF202124',
          darkMode: this.dark,
          buttonSize: 38,
          containerWidth: 38,
          containerHeight: 38,
          startInset: 0,
          compactLayout: true,
          accessibilityLabel: '关闭',
          onBack: () => this.onClose()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('点按执行，长按做它的第二件事。这本书里用不了的按钮会临时显示为日夜切换，换掉日夜切换后它在右上角“更多”里。')
        .fontSize(AppFontSize.CAPTION)
        .lineHeight(18)
        .fontColor(this.subTextColor)
        .width('100%')

      Scroll() {
        Column() {
          ForEach(ReaderMenuSlot.GROUPS, (group: string) => {
            Text(group)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(this.subTextColor)
              .width('100%')
              .margin({ top: AppSpacing.MD, bottom: AppSpacing.SM })
            Grid() {
              ForEach(ReaderMenuSlot.itemsOf(group), (item: ReaderMenuSlotItem) => {
                GridItem() {
                  this.tile(item)
                }
              }, (item: ReaderMenuSlotItem) => item.id)
            }
            .columnsTemplate('1fr 1fr 1fr 1fr')
            .columnsGap(AppSpacing.SM)
            .rowsGap(AppSpacing.SM)
            .width('100%')
          }, (group: string) => group)

          this.detail()
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height(600)
    // 系统对话框不给内容留边，和“布局元素设置”一样自己留。
    .padding({ left: AppSpacing.XXL, right: AppSpacing.XXL, top: AppSpacing.XL, bottom: AppSpacing.XL })
  }

  @Builder
  tile(item: ReaderMenuSlotItem) {
    Column({ space: 6 }) {
      SymbolGlyph(readerMenuSlotBaseIcon(item.id))
        .fontSize(22)
        .fontColor([item.id === this.selected ? ThemeRuntime.selectedChipTextColor(this.dark, this.accentColor) :
          this.textColor])
      Text(item.name)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(item.id === this.selected ? ThemeRuntime.selectedChipTextColor(this.dark, this.accentColor) :
          this.textColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(68)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor(item.id === this.selected ?
      ThemeRuntime.selectedChipColor(this.dark, HexColor.withOpacity(this.accentColor, 0.14)) :
      ThemeRuntime.softFillColor(this.dark))
    .border({ width: 1.5, color: item.id === this.selected ? this.accentColor : Color.Transparent })
    .accessibilityText(item.name)
    .accessibilitySelected(item.id === this.selected)
    .onClick(() => this.onSelect(item.id))
  }

  // 选中项在 builder 里直接读 this.selected：按值传进来的参数在换选中项后不会刷新。
  @Builder
  detail() {
    Column({ space: 4 }) {
      Text(ReaderMenuSlot.item(this.selected).name)
        .fontSize(AppFontSize.BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textColor)
        .margin({ bottom: 2 })
      Text(`点按　${ReaderMenuSlot.item(this.selected).tap}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.textColor)
      Text(`长按　${ReaderMenuSlot.item(this.selected).hold || '同点按'}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.textColor)
      if (ReaderMenuSlot.item(this.selected).limit) {
        Text(`注意　${ReaderMenuSlot.item(this.selected).limit}`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.MD })
    .margin({ top: AppSpacing.LG, bottom: AppSpacing.SM })
    .borderRadius(16)
    .backgroundColor(ThemeRuntime.softFillColor(this.dark))
  }
}
