import { LengthMetrics } from '@kit.ArkUI';
import { Book, BookChapter } from '@legado/sourceengine';
import { ImmersiveBackButton } from '../ImmersiveBackButton';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { DialogStyle } from '../../theme/DialogStyle';
import { TxtTocRule, TxtTocRules } from '../../core/book/TxtTocRules';
import { TxtTocRuleStore } from '../../utils/TxtTocRuleStore';
import { BodyTocEntry } from '../../core/book/BodyChapterToc';
import { BodyChapterTocService, BodyTocState } from '../../core/book/BodyChapterTocService';

/** 预览里列出的一处变化：合并或拆开后的正文章名，以及它来自书源的哪几章。 */
class BodyTocChangeRow {
  key: string = '';
  title: string = '';
  from: string = '';
  kind: string = '';
}

/**
 * “按正文分章”对话框：选识别规则，扫已缓存的正文，看书源目录和正文目录差在哪，再决定应用。
 * 只改本机显示，不动书源目录、缓存和进度。
 */
@Component
export struct ReaderBodyTocDialogContent {
  book: Book | null = null;
  chapters: BookChapter[] = [];
  listHeight: number = 220;
  onApply: (ref: string, state: BodyTocState) => Promise<void> =
    (_ref: string, _state: BodyTocState): Promise<void> => Promise.resolve();
  onDisable: () => Promise<void> = (): Promise<void> => Promise.resolve();
  onClose: () => void = (): void => {
  };

  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @State private rules: TxtTocRule[] = [];
  @State private draftId: string = TxtTocRules.AUTO_ID;
  @State private scanned: number = 0;
  @State private total: number = 0;
  @State private scanning: boolean = false;
  @State private applying: boolean = false;
  @State private state: BodyTocState | null = null;
  @State private changes: BodyTocChangeRow[] = [];
  @State private error: string = '';
  private wasEnabled: boolean = false;
  private currentRef: string = '';
  private token: number = 0;

  aboutToAppear(): void {
    this.wasEnabled = BodyChapterTocService.enabled(this.book);
    this.currentRef = BodyChapterTocService.ruleRef(this.book);
    this.draftId = TxtTocRules.ruleIdOf(this.currentRef);
    this.loadRules();
  }

  aboutToDisappear(): void {
    this.token++;
  }

  private async loadRules(): Promise<void> {
    const settings = await TxtTocRuleStore.load(getContext(this));
    const rules = BodyChapterTocService.selectableRules(settings);
    if (!rules.some((rule: TxtTocRule): boolean => rule.id === this.draftId)) this.draftId = TxtTocRules.AUTO_ID;
    this.rules = rules;
    this.scan();
  }

  private draftRef(): string {
    return TxtTocRules.ref(this.draftId);
  }

  private async scan(): Promise<void> {
    const book = this.book;
    if (!book) return;
    const token = ++this.token;
    this.scanning = true;
    this.error = '';
    this.scanned = 0;
    this.total = 0;
    try {
      const state = await BodyChapterTocService.build(getContext(this), book, this.chapters, this.draftRef(),
        (scanned: number, total: number): void => {
          if (token !== this.token) return;
          this.scanned = scanned;
          this.total = total;
        }, (): boolean => token !== this.token);
      if (token !== this.token || !state) return;
      this.state = state;
      this.changes = this.changeRows(state);
    } catch (e) {
      if (token !== this.token) return;
      this.state = null;
      this.error = (e as Error)?.message || '扫描失败';
    } finally {
      if (token === this.token) this.scanning = false;
    }
  }

  private changeRows(state: BodyTocState): BodyTocChangeRow[] {
    const rows: BodyTocChangeRow[] = [];
    const entries = state.result.entries;
    for (let i = 0; i < entries.length && rows.length < 30; i++) {
      const entry: BodyTocEntry = entries[i];
      if (entry.volume || entry.uncached) continue;
      const sourceTitle = this.chapters[entry.sourceIndex]?.title || '';
      if (entry.sourceCount <= 1 && !entry.split && entry.title === sourceTitle) continue;
      const row = new BodyTocChangeRow();
      row.key = `${i}|${entry.sourceIndex}|${entry.head}|${entry.title}`;
      row.title = entry.title;
      if (entry.sourceCount > 1) {
        row.kind = '合并';
        row.from = `书源第 ${entry.sourceIndex + 1}–${entry.sourceIndex + entry.sourceCount} 章`;
      } else if (entry.split) {
        row.kind = '拆开';
        row.from = `书源第 ${entry.sourceIndex + 1} 章 ${sourceTitle}`;
      } else {
        row.kind = '改名';
        row.from = sourceTitle;
      }
      rows.push(row);
    }
    return rows;
  }

  private select(rule: TxtTocRule): void {
    if (this.applying || this.draftId === rule.id) return;
    this.draftId = rule.id;
    this.scan();
  }

  private async apply(): Promise<void> {
    const state = this.state;
    if (this.applying || this.scanning || !state) return;
    this.applying = true;
    try {
      await this.onApply(this.draftRef(), state);
    } finally {
      this.applying = false;
    }
  }

  private async disable(): Promise<void> {
    if (this.applying) return;
    this.applying = true;
    try {
      await this.onDisable();
    } finally {
      this.applying = false;
    }
  }

  private textColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  private subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  private nothingChanged(): boolean {
    const state = this.state;
    return !!state && state.result.mergedCount === 0 && state.result.splitCount === 0 && this.changes.length === 0;
  }

  private applyLabel(): string {
    if (this.applying) return '正在应用…';
    if (this.wasEnabled && this.draftRef() === this.currentRef) return '重新整理';
    return '应用';
  }

  build() {
    Column({ space: AppSpacing.MD }) {
      Row() {
        Column({ space: AppSpacing.XXS }) {
          Text('按正文分章')
            .fontSize(AppFontSize.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
          Text('按正文里写的章节名整理目录，只改本机显示，进度和书签照旧')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .maxLines(2)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        ImmersiveBackButton({
          icon: $r('sys.symbol.xmark'),
          iconOffsetX: 0,
          iconColor: this.textColor(),
          darkMode: this.appDarkMode,
          buttonSize: 38,
          containerWidth: 38,
          containerHeight: 38,
          startInset: 0,
          compactLayout: true,
          accessibilityLabel: '关闭按正文分章',
          onBack: () => {
            if (!this.applying) this.onClose();
          }
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('识别章节名')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(AppSpacing.SM), cross: LengthMetrics.vp(AppSpacing.SM) } }) {
        ForEach(this.rules, (rule: TxtTocRule) => {
          Text(rule.name)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.draftId === rule.id ? ThemeRuntime.onAccentColor() : this.textColor())
            .height(32)
            .padding({ left: AppSpacing.MD, right: AppSpacing.MD })
            .borderRadius(16)
            .backgroundColor(this.draftId === rule.id ? ThemeRuntime.buttonColor(this.appDarkMode) :
              ThemeRuntime.softFillColor(this.appDarkMode))
            .enabled(!this.applying)
            .accessibilityText(`按「${rule.name}」识别章节名`)
            .onClick(() => this.select(rule))
        }, (rule: TxtTocRule) => rule.id)
      }
      .width('100%')

      this.previewCard()

      Row({ space: AppSpacing.LG }) {
        Button(this.wasEnabled ? '关闭正文目录' : '取消')
          .layoutWeight(1)
          .height(42)
          .fontColor(this.textColor())
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .enabled(!this.applying)
          .onClick(() => {
            if (this.wasEnabled) {
              this.disable();
            } else {
              this.onClose();
            }
          })
        Button(this.applyLabel())
          .layoutWeight(1)
          .height(42)
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .enabled(!this.applying && !this.scanning && !!this.state)
          .opacity(!this.applying && (this.scanning || !this.state) ? 0.5 : 1)
          .onClick(() => this.apply())
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 440 })
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XL, bottom: AppSpacing.XL })
  }

  @Builder
  previewCard() {
    Column({ space: AppSpacing.SM }) {
      if (this.scanning) {
        Row({ space: AppSpacing.SM }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.subTextColor())
          Text(this.total > 0 ? `正在读正文 ${this.scanned}/${this.total}` : '正在读正文…')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        }
        Progress({ value: this.scanned, total: Math.max(1, this.total), type: ProgressType.Linear })
          .width('100%')
          .color(ThemeRuntime.accentColor(this.appDarkMode))
      } else if (this.error) {
        Text(this.error)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
      } else if (this.state) {
        Row({ space: AppSpacing.SM }) {
          Text(`书源 ${this.chapters.length.toLocaleString()} 章`)
            .fontSize(AppFontSize.BODY)
            .fontColor(this.subTextColor())
          SymbolGlyph($r('sys.symbol.arrow_right'))
            .fontSize(14)
            .fontColor([this.subTextColor()])
          Text(`正文 ${this.state.result.entries.length.toLocaleString()} 章`)
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
        }
        .alignItems(VerticalAlign.Center)
        Text(this.summaryText())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
        if (this.nothingChanged()) {
          Text('已缓存的章节里，正文章名和书源目录一致，不用整理。')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
        } else {
          List({ space: AppSpacing.XS }) {
            ForEach(this.changes, (row: BodyTocChangeRow) => {
              ListItem() {
                Row({ space: AppSpacing.MD }) {
                  Text(row.kind)
                    .fontSize(AppFontSize.CAPTION)
                    .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
                    .padding({ left: AppSpacing.SM, right: AppSpacing.SM })
                    .height(22)
                    .borderRadius(11)
                    .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
                  Column({ space: 2 }) {
                    Text(row.title)
                      .fontSize(AppFontSize.BODY)
                      .fontColor(this.textColor())
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(row.from)
                      .fontSize(AppFontSize.CAPTION)
                      .fontColor(this.subTextColor())
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }
            }, (row: BodyTocChangeRow) => row.key)
          }
          .width('100%')
          .height(this.listHeight)
          .edgeEffect(EdgeEffect.Spring)
          .scrollBar(BarState.Auto)
        }
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 120 })
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.largeRadius())
    .backgroundColor(ThemeRuntime.softFillColor(this.appDarkMode))
    .alignItems(HorizontalAlign.Start)
  }

  private summaryText(): string {
    const state = this.state;
    if (!state) return '';
    const parts: string[] = [];
    if (state.result.mergedCount > 0) parts.push(`合并 ${state.result.mergedCount} 处`);
    if (state.result.splitCount > 0) parts.push(`拆开 ${state.result.splitCount} 处`);
    if (state.result.uncachedCount > 0) parts.push(`${state.result.uncachedCount} 章没缓存，先用书源章名，读到时再整理`);
    return parts.length > 0 ? parts.join(' · ') : '没有要合并或拆开的章节';
  }
}
