import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ReaderInputScopes } from '../../utils/ReaderInputScopes';
import { ReaderPageTurnSound } from '../../utils/ReaderPageTurnSound';
import { ReaderSettingChipRow } from './ReaderSettingGroups';
import { ReaderSettingSwitchRow } from './ReaderSettingRows';

/**
 * 阅读页设置面板里的“翻页音效”：开关只改这一类阅读（和翻页震感一样），打开后下面展开音色、音量、
 * 跨章连翻声、静音模式下不响，这几项各类共用。点音色、松开音量滑条都会放一声试听。
 */
@Component
export struct ReaderPageTurnSoundRows {
  /** ReaderInputKind 的一位。 */
  @Prop kind: number = 1;
  /** 说明里的“只改小说”。 */
  @Prop kindLabel: string = '小说';
  /** 说明里的“翻到新章节”；没有跨章翻页的阅读页（PDF、EPUB 文件排版）传空串，也不显示跨章那一行。 */
  @Prop chapterWord: string = '新章节';
  @Prop textColor: string = '#000000';
  @Prop subTextColor: string = '#666666';
  @Prop accentColor: string = '#0A59F7';
  @Prop dark: boolean = false;
  @StorageProp('readerPageTurnSoundScope') scope: number = 0;
  @StorageProp('readerPageTurnSoundStyle') styleName: string = ReaderPageTurnSound.DEFAULT_STYLE;
  @StorageProp('readerPageTurnSoundVolume') volume: number = ReaderPageTurnSound.DEFAULT_VOLUME;
  @StorageProp('readerPageTurnSoundChapter') chapterSound: boolean = true;
  @StorageProp('readerPageTurnSoundQuietWhenSilent') quietWhenSilent: boolean = true;

  private context(): Context {
    return this.getUIContext().getHostContext() as Context;
  }

  private on(): boolean {
    return ReaderInputScopes.includes(this.scope, this.kind);
  }

  private description(): string {
    const chapter = this.chapterWord ? `，翻到${this.chapterWord}换成连翻声` : '';
    return `翻页时放一声翻书声${chapter}，只改${this.kindLabel}`;
  }

  build() {
    Column() {
      ReaderSettingSwitchRow({
        title: '翻页音效',
        description: this.description(),
        checked: this.on(),
        textColor: this.textColor,
        subTextColor: this.subTextColor,
        onChange: (checked: boolean): void => {
          ReaderPageTurnSound.toggle(this.context(), this.kind, checked)
            .catch((e: Error) => console.error('保存翻页音效设置失败:', e));
        }
      })
      if (this.on()) {
        ReaderSettingChipRow({
          title: '音色',
          labels: ReaderPageTurnSound.STYLE_LABELS,
          selected: Math.max(0, ReaderPageTurnSound.STYLES.indexOf(this.styleName)),
          dark: this.dark,
          textColor: this.textColor,
          subTextColor: this.subTextColor,
          accentColor: this.accentColor,
          onSelect: (index: number): void => {
            ReaderPageTurnSound.setStyle(this.context(), ReaderPageTurnSound.STYLES[index])
              .catch((e: Error) => console.error('保存翻页音色失败:', e));
          }
        })
        Row({ space: AppSpacing.MD }) {
          Text('音量')
            .fontSize(AppFontSize.BODY_LARGE)
            .fontColor(this.textColor)
          Slider({ value: this.volume, min: 0, max: 100, step: 1 })
            .layoutWeight(1)
            .selectedColor(this.accentColor)
            .trackColor(this.dark ? '#33FFFFFF' : '#1F000000')
            .accessibilityText('翻页音效音量')
            .onChange((value: number, mode: SliderChangeMode) => {
              // 拖动途中只改显示，松手才存并试听。
              const persist = mode === SliderChangeMode.End || mode === SliderChangeMode.Click;
              ReaderPageTurnSound.setVolume(this.context(), value, persist)
                .catch((e: Error) => console.error('保存翻页音效音量失败:', e));
            })
          Text(`${this.volume}%`)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.subTextColor)
            .width(44)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .alignItems(VerticalAlign.Center)
        if (this.chapterWord) {
          ReaderSettingSwitchRow({
            title: '跨章连翻声',
            description: `翻到${this.chapterWord}时换成几页滑过的声音`,
            checked: this.chapterSound,
            textColor: this.textColor,
            subTextColor: this.subTextColor,
            onChange: (checked: boolean): void => {
              ReaderPageTurnSound.setChapterSound(this.context(), checked)
                .catch((e: Error) => console.error('保存跨章连翻声设置失败:', e));
            }
          })
        }
        ReaderSettingSwitchRow({
          title: '静音模式下不响',
          description: '手机调成静音或振动时不出声',
          checked: this.quietWhenSilent,
          textColor: this.textColor,
          subTextColor: this.subTextColor,
          onChange: (checked: boolean): void => {
            ReaderPageTurnSound.setQuietWhenSilent(this.context(), checked)
              .catch((e: Error) => console.error('保存静音模式设置失败:', e));
          }
        })
      }
    }
    .width('100%')
  }
}
