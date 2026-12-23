import { LengthMetrics } from '@kit.ArkUI';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ReaderPageTurnSound } from '../../utils/ReaderPageTurnSound';
import { SettingSwitchRow } from './SettingRow';

/**
 * 设置页“阅读通用”里翻页音效开着（任一类）时，紧跟在“翻页音效”那行下面展开的音色、音量、跨章连翻声、
 * 静音模式下不响。阅读页面板里的同一组见 ReaderPageTurnSoundRows。
 */
@Component
export struct PageTurnSoundSettingRows {
  @StorageProp('readerPageTurnSoundStyle') styleName: string = ReaderPageTurnSound.DEFAULT_STYLE;
  @StorageProp('readerPageTurnSoundVolume') volume: number = ReaderPageTurnSound.DEFAULT_VOLUME;
  @StorageProp('readerPageTurnSoundChapter') chapterSound: boolean = true;
  @StorageProp('readerPageTurnSoundQuietWhenSilent') quietWhenSilent: boolean = true;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;

  aboutToAppear(): void {
    ReaderPageTurnSound.load(this.context());
  }

  private context(): Context {
    return this.getUIContext().getHostContext() as Context;
  }

  @Builder
  styleChip(style: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.styleName === style ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
        ThemeRuntime.primaryTextColor(this.appDarkMode))
      .fontWeight(this.styleName === style ? FontWeight.Medium : FontWeight.Regular)
      .height(32)
      .padding({ left: 14, right: 14 })
      .borderRadius(16)
      .backgroundColor(this.styleName === style ? ThemeRuntime.selectedChipColor(this.appDarkMode) :
        Color.Transparent)
      .border({ width: this.styleName === style ? 0 : 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
      .accessibilityText(`翻页音色：${label}`)
      .accessibilitySelected(this.styleName === style)
      .onClick(() => {
        ReaderPageTurnSound.setStyle(this.context(), style)
          .catch((e: Error) => console.error('保存翻页音色失败:', e));
      })
  }

  build() {
    Column() {
      Column() {
        Text('音色')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
        Text('点一下试听；各类阅读共用')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
          .margin({ top: AppSpacing.XS })
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(ReaderPageTurnSound.STYLES, (style: string, index: number) => {
            this.styleChip(style, ReaderPageTurnSound.STYLE_LABELS[index])
          }, (style: string) => style)
        }
        .margin({ top: AppSpacing.MD })
      }
      .width('calc(100% - 32vp)')
      .alignItems(HorizontalAlign.Start)
      .padding({ top: AppSpacing.MD, bottom: AppSpacing.MD })
      .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
      .border({ width: { bottom: 0.5 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })

      Row({ space: AppSpacing.MD }) {
        Text('音量')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
        Slider({ value: this.volume, min: 0, max: 100, step: 1 })
          .layoutWeight(1)
          .height(36)
          .selectedColor(ThemeRuntime.accentColor(this.appDarkMode))
          .blockColor(ThemeRuntime.accentColor(this.appDarkMode))
          .trackColor(this.appDarkMode ? '#33FFFFFF' : '#1F000000')
          .accessibilityText('翻页音效音量')
          .onChange((value: number, mode: SliderChangeMode) => {
            // 拖动途中只改显示，松手才存并试听。
            const persist = mode === SliderChangeMode.End || mode === SliderChangeMode.Click;
            ReaderPageTurnSound.setVolume(this.context(), value, persist)
              .catch((e: Error) => console.error('保存翻页音效音量失败:', e));
          })
        Text(`${this.volume}%`)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
          .width(44)
          .textAlign(TextAlign.End)
      }
      .width('calc(100% - 32vp)')
      .constraintSize({ minHeight: 56 })
      .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
      .border({ width: { bottom: 0.5 }, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
      .alignItems(VerticalAlign.Center)

      SettingSwitchRow({
        title: '跨章连翻声',
        description: '翻到新章节时换成几页滑过的声音',
        isOn: this.chapterSound,
        onChange: (value: boolean): void => {
          ReaderPageTurnSound.setChapterSound(this.context(), value)
            .catch((e: Error) => console.error('保存跨章连翻声设置失败:', e));
        }
      })
      SettingSwitchRow({
        title: '静音模式下不响',
        description: '手机调成静音或振动时不出声',
        isOn: this.quietWhenSilent,
        onChange: (value: boolean): void => {
          ReaderPageTurnSound.setQuietWhenSilent(this.context(), value)
            .catch((e: Error) => console.error('保存静音模式设置失败:', e));
        }
      })
    }
    .width('100%')
  }
}
