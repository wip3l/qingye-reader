import { ThemePack, ThemeRegexEmphasisModes, ThemeVariant } from '../../theme/ThemeModels';
import { ResolvedBubbleFrame, ThemePackRegistry } from '../../theme/ThemePackRegistry';
import {
  BubbleFrameBreak,
  BubbleFrameRepeat,
  normalizeChapterHead,
  ThemePackageBubble,
  ThemePackageChapterHead
} from '../../theme/share/ThemePackageFormat';
import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ReaderThemeBackground } from '../ReaderThemeBackground';
import { ThemeChapterHeadSampleMetrics, ThemeChapterHeadTitle, ThemeDropCapParagraph } from './ThemeChapterHeadSample';
import { ThemeBubbleFramePreview } from './ThemeBubbleFramePreview';
import { BubbleFramePreviewPart } from './BubbleFramePreviewPainter';
import {
  ReaderRegexBubbleStyleResolver,
  ReaderRegexEmphasisContext,
  ReaderResolvedRegexEmphasis
} from '../../model/reader/ReaderRegexFontRule';
import {
  ReaderCommentBubbleImage,
  ReaderCommentBubblePainter,
  ReaderCommentBubbleStyles
} from '../../core/reader/ReaderCommentBubble';

const BAR_HEIGHT = 28;
const TITLE_SIZE = 24;
const TITLE_HEIGHT = 72;

/**
 * One run of the reader preview's sample page; dialogue runs wear the theme's emphasis style and
 * comment runs are drawn as the theme's paragraph-comment pill.
 */
class ReaderPreviewSegment {
  text: string;
  emphasis: boolean;
  comment: boolean;

  constructor(text: string, emphasis: boolean = false, comment: boolean = false) {
    this.text = text;
    this.emphasis = emphasis;
    this.comment = comment;
  }
}

// Long enough to fill the tallest preview pane; the pane clips it at a whole line.
const READER_PREVIEW_SEGMENTS: ReaderPreviewSegment[] = [
  new ReaderPreviewSegment('\u3000\u3000雨停的时候，檐下还挂着水珠。她把灯芯拨亮了些，翻开那本旧书。'),
  new ReaderPreviewSegment('12', false, true),
  new ReaderPreviewSegment('\n\u3000\u3000纸页泛黄，墨迹却还清楚。窗外起了风，吹得帘子轻轻晃动，她没有抬头。\n\u3000\u3000'),
  new ReaderPreviewSegment('“长夜未尽，且慢慢读。”', true),
  new ReaderPreviewSegment('她轻声念道。\n\u3000\u3000远处传来更鼓，一声，又一声。灯花落了下来，书页翻过去，故事才刚刚开始。'),
  new ReaderPreviewSegment('8', false, true),
  new ReaderPreviewSegment('\n\u3000\u3000门外有人收了伞，在阶前跺了跺脚上的泥。\n\u3000\u3000'),
  new ReaderPreviewSegment('“这么晚了，还不歇息？”', true),
  new ReaderPreviewSegment('\n\u3000\u3000她合上书，指尖还压着方才读到的那一行，笑了笑：'),
  new ReaderPreviewSegment('“就差最后几页。”', true),
  new ReaderPreviewSegment('\n\u3000\u3000来人不再劝，只把一盏新茶搁在案角。茶烟细细地升起来，和灯影叠在一处，在墙上晃成一片淡淡的水纹。' +
    '\n\u3000\u3000夜更深了。巷口卖馄饨的担子早已收走，只剩一两声犬吠，隔着几重院墙传过来，又很快沉下去。\n\u3000\u3000'),
  new ReaderPreviewSegment('“你看这一句。”', true),
  new ReaderPreviewSegment('她忽然把书推过去，指给他看。那是一行极小的批注，墨色比正文浅些，像是很多年前，另一个同样不肯睡的人留下的。' +
    '\n\u3000\u3000他凑近看了许久，低声念出来：'),
  new ReaderPreviewSegment('“愿此夜长，愿此书不尽。”', true),
  new ReaderPreviewSegment('\n\u3000\u3000两人都没有再说话。灯芯爆了一声轻响，窗纸上映出第一线微白，天快要亮了。' +
    '\n\u3000\u3000她把书签夹回原处，将那盏已经凉透的茶端起来，慢慢喝完。新的一天，就从这一页之后开始。' +
    '\n\u3000\u3000很多年以后，她仍记得那个雨夜：一盏灯，一本书，一个不催她的人。' +
    '\n\u3000\u3000而那行小小的批注，她后来也照着写了一遍，留给下一个翻开这本书的人。')
];

// 主题设了首字装饰时，第一段（不带缩进、去掉段末的段评数）单独画成首字段落，样张从第二段接着画。
const READER_PREVIEW_LEAD = '雨停的时候，檐下还挂着水珠。她把灯芯拨亮了些，翻开那本旧书。';
const READER_PREVIEW_REST: ReaderPreviewSegment[] = READER_PREVIEW_SEGMENTS.slice(2).map(
  (segment: ReaderPreviewSegment, index: number): ReaderPreviewSegment => index === 0 ?
    new ReaderPreviewSegment(segment.text.substring(1), segment.emphasis, segment.comment) : segment);

/**
 * 一套主题的阅读页实景：阅读背景与角饰、页眉、章节标题、正文（强调与段评气泡）、页脚，内容是固定样张。
 * 主题详情和首次启动的选择页共用；书架与听书画面见 ThemeDetailScene。
 */
@Component
export struct ThemeReaderScene {
  @Prop themePack: ThemePack = new ThemePack();
  @Prop previewDark: boolean = false;
  /** 画面高度（vp）：正文按它取整行数，不露半行。 */
  @Prop sceneHeight: number = 720;
  @Prop fontSize: number = 17;
  @Prop lineHeight: number = 31;
  @Prop marginLeft: number = AppSpacing.XXXL;
  @Prop marginRight: number = AppSpacing.XXXL;
  /** 正文里带不带段评数。 */
  @Prop showComments: boolean = true;
  /** 全屏预览时让出状态栏和底部小白条。 */
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  private commentBubbleImages: Map<string, ReaderCommentBubbleImage | null> =
    new Map<string, ReaderCommentBubbleImage | null>();

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ReaderThemeBackground({
        surfaceColor: this.variant().reader.backgroundColor,
        backgroundAssetId: this.variant().reader.backgroundAssetId,
        compact: false
      })
      Column() {
        this.infoBar('山野来信', '第十二章 灯下')
        // 章首装饰按主题自己的画（相当于读者开着“标题装饰”和“首字装饰”）。
        Column() {
          ThemeChapterHeadTitle({
            head: this.chapterHead(),
            numberText: '第十二章',
            titleSize: TITLE_SIZE,
            fontFamily: this.themePack.typography.appFontFamily,
            titleWeight: FontWeight.Bold
          }) {
            Text(ThemeChapterHeadSampleMetrics.showsNumber(this.chapterHead(), '第十二章') ? '灯下' : '第十二章 灯下')
              .fontSize(TITLE_SIZE)
              .fontWeight(FontWeight.Bold)
              .fontFamily(this.themePack.typography.appFontFamily)
              .fontColor(this.variant().reader.textColor)
              .width('100%')
          }
        }
        .width('100%')
        .height(this.titleHeight())
        .justifyContent(FlexAlign.Center)
        Column() {
          if (this.hasDropCap()) {
            ThemeDropCapParagraph({
              text: READER_PREVIEW_LEAD,
              head: this.chapterHead(),
              fontSize: this.fontSize,
              lineHeight: this.lineHeight,
              fontFamily: this.themePack.typography.appFontFamily,
              textColor: this.variant().reader.textColor,
              capFontFamily: this.themePack.typography.appFontFamily,
              capFontWeight: FontWeight.Bold
            })
          }
          this.sampleText()
        }
        .width('100%')
        .height(this.lineCount() * this.lineHeight)
        .alignItems(HorizontalAlign.Start)
        .clip(true)
        Blank()
        this.infoBar('21:07 · 电量 82%', '12 / 38 · 31.5%')
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.marginLeft, right: this.marginRight, top: this.topInset + AppSpacing.MD,
        bottom: this.bottomInset + AppSpacing.MD })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
  }

  /** 页眉或页脚：左右各一段小字。 */
  @Builder
  infoBar(left: string, right: string) {
    Row() {
      Text(left)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.variant().reader.subTextColor)
      Blank()
      Text(right)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.variant().reader.subTextColor)
    }
    .width('100%')
    .height(BAR_HEIGHT)
  }

  variant(): ThemeVariant {
    return this.previewDark ? this.themePack.dark : this.themePack.light;
  }

  /** 正文能放下的整行数：画面高度减去页眉、标题、页脚和上下留白。 */
  lineCount(): number {
    const fixed = this.topInset + this.bottomInset + AppSpacing.MD * 2 + BAR_HEIGHT * 2 + this.titleHeight() +
      AppSpacing.MD;
    return Math.max(4, Math.floor((this.sceneHeight - fixed) / this.lineHeight));
  }

  /** 这套主题当前深浅模式的章首装饰；没设时各字段为空。 */
  chapterHead(): ThemePackageChapterHead {
    return normalizeChapterHead(this.variant().regexEmphasis.chapterHead);
  }

  hasDropCap(): boolean {
    return ThemeChapterHeadSampleMetrics.dropCapApplies(this.chapterHead(), READER_PREVIEW_LEAD);
  }

  /** 标题区高度：平时 72，饰图放大或画成分段标题放不下时按估出的高度加上下留白。 */
  titleHeight(): number {
    const estimate = ThemeChapterHeadSampleMetrics.estimateHeight(this.chapterHead(), TITLE_SIZE, '第十二章');
    return Math.max(TITLE_HEIGHT, Math.ceil(estimate + AppSpacing.LG));
  }

  /** 正文样张：对白套这套主题的强调样式，段评数画成主题的段评气泡。 */
  @Builder
  sampleText() {
    if (this.themeBubbleFrame()) {
      // 包内气泡有边框：文字行内的 Span 画不出逐行拉伸的边框，整张样张改用编辑器小样的画法。
      // partsProvider 不是状态变量，换主题或深浅色时靠键重建组件。
      ForEach([this.frameSampleKey()], (_key: string) => {
        ThemeBubbleFramePreview({
          uri: this.themeBubbleFrame()?.asset ?? '',
          capUri: this.themeBubbleCapUri(),
          settings: this.themeBubbleFrameSettings(),
          textColor: this.themeRegexPreview().textColor,
          bubbleColor: this.themeRegexPreview().backgroundColor,
          paperColor: '#00000000',
          normalTextColor: this.variant().reader.textColor,
          fontSize: this.fontSize,
          lineHeight: this.lineHeight,
          fontFamily: this.themePack.typography.appFontFamily,
          indentChars: 0,
          paddingX: 0,
          paddingY: 0,
          maxLines: this.lineCount(),
          cornerRadius: 0,
          partsProvider: (): BubbleFramePreviewPart[] => this.frameSampleParts()
        })
      }, (key: string) => key)
    } else {
      this.sampleRichText()
    }
  }

  /** 这套主题的强调用的是包内气泡且包里有边框时给出边框；只在气泡模式下画。 */
  themeBubbleFrame(): ResolvedBubbleFrame | null {
    const style = this.themeRegexPreview();
    if (style.mode === 'none' || !style.bubbleDecorationEnabled) return null;
    return ThemePackRegistry.bubbleFrame(this.variant().regexEmphasis.bubbleStyle, this.previewDark);
  }

  themeBubbleCapUri(): string {
    if (!this.themeHasRegexBubbleCap()) return '';
    const cap = ThemeAssetRegistry.regexBubbleCap(this.variant().regexEmphasis.bubbleStyle,
      this.previewDark);
    return typeof cap === 'string' ? cap : '';
  }

  themeBubbleFrameSettings(): ThemePackageBubble {
    const settings = new ThemePackageBubble();
    const frame = this.themeBubbleFrame();
    if (!frame) return settings;
    settings.frameSlice = frame.slice;
    settings.frameRepeat = frame.round ? BubbleFrameRepeat.ROUND : '';
    settings.frameBreak = frame.cut ? BubbleFrameBreak.CUT : '';
    settings.frameTint = frame.tint;
    settings.frameBand = frame.band;
    settings.frameShift = frame.shift;
    settings.frameGapBefore = frame.gapBefore;
    settings.frameGapAfter = frame.gapAfter;
    return settings;
  }

  frameSampleKey(): string {
    return `reader_frame_sample_${this.themePack.id}_${this.variant().reader.contentTone}_` +
      `${this.variant().regexEmphasis.bubbleStyle}_${this.hasDropCap() ? 'rest' : 'all'}`;
  }

  /** 样张的分段：有首字装饰时从第二段开始（第一段画成了首字段落）。 */
  previewSegments(): ReaderPreviewSegment[] {
    const segments = this.hasDropCap() ? READER_PREVIEW_REST : READER_PREVIEW_SEGMENTS;
    return this.showComments ? segments : segments.filter((segment: ReaderPreviewSegment): boolean => !segment.comment);
  }

  /** 样张分段：对白套边框，段评数换成主题的段评气泡图（与文字版样张一样前面空一格）。 */
  frameSampleParts(): BubbleFramePreviewPart[] {
    const dark = this.variant().reader.contentTone === 'dark';
    const parts: BubbleFramePreviewPart[] = [];
    for (const segment of this.previewSegments()) {
      if (!segment.comment) {
        parts.push(new BubbleFramePreviewPart(segment.text, segment.emphasis));
        continue;
      }
      const image = this.commentBubbleImage(segment.text, this.fontSize * 0.85, dark);
      if (!image) continue;
      parts.push(new BubbleFramePreviewPart(' ', false));
      parts.push(BubbleFramePreviewPart.inlineImage(image.pixelMap, this.commentBubbleImageWidth(image),
        this.commentBubbleImageHeight(image)));
    }
    return parts;
  }

  @Builder
  sampleRichText() {
    Text() {
      ForEach(this.previewSegments(), (segment: ReaderPreviewSegment) => {
        if (segment.comment) {
          Span(' ')
          this.commentBubbleSpan(segment.text, this.fontSize * 0.85,
            this.variant().reader.contentTone === 'dark')
        } else if (!segment.emphasis) {
          Span(segment.text)
        } else if (this.themeHasRegexBubbleCap()) {
          ContainerSpan() {
            ImageSpan(ThemeAssetRegistry.regexBubbleCap(this.variant().regexEmphasis.bubbleStyle,
              this.previewDark))
              .width(this.fontSize)
              .height(this.fontSize)
              .objectFit(ImageFit.Contain)
              .verticalAlign(ImageSpanAlignment.CENTER)
            Span(segment.text)
              .fontColor(this.themeRegexPreview().textColor)
              .textShadow(this.themeRegexPreviewShadow())
            ImageSpan(ThemeAssetRegistry.regexBubbleCap(this.variant().regexEmphasis.bubbleStyle,
              this.previewDark))
              .width(this.fontSize)
              .height(this.fontSize)
              .objectFit(ImageFit.Contain)
              .verticalAlign(ImageSpanAlignment.CENTER)
              .rotate({ angle: 180 })
          }
          .textBackgroundStyle(this.themeRegexPreviewBackground())
        } else {
          ContainerSpan() {
            Span(segment.text)
              .fontColor(this.themeRegexPreview().textColor)
              .textShadow(this.themeRegexPreviewShadow())
          }
          .textBackgroundStyle(this.themeRegexPreviewBackground())
        }
      }, (_segment: ReaderPreviewSegment, index: number) =>
        `reader_preview_${this.themePack.id}_${this.hasDropCap() ? 'rest' : 'all'}_${index}`)
    }
    .fontSize(this.fontSize)
    .lineHeight(this.lineHeight)
    .fontFamily(this.themePack.typography.appFontFamily)
    .fontColor(this.variant().reader.textColor)
    .maxLines(this.lineCount())
    .textOverflow({ overflow: TextOverflow.Clip })
    .width('100%')
  }

  themeHasRegexBubbleCap(): boolean {
    return ThemeAssetRegistry.hasRegexBubbleCap(this.variant().regexEmphasis.bubbleStyle,
      this.previewDark);
  }

  /** The theme's emphasis bubble in bubble form, as the reader paints paragraph-comment / 本章说 pills. */
  themeCommentPreview(): ReaderResolvedRegexEmphasis {
    return ReaderRegexBubbleStyleResolver.resolve(null,
      this.themeEmphasisContext(ThemeRegexEmphasisModes.BUBBLE), false);
  }

  /** The reader's comment bubble with its label baked in, cached per look, label and size. */
  commentBubbleImage(label: string, fontSizeVp: number, dark: boolean): ReaderCommentBubbleImage | null {
    const preview = this.themeCommentPreview();
    const variant = dark ? this.themePack.dark : this.themePack.light;
    const style = ReaderCommentBubbleStyles.resolveThemed(preview.bubbleStyleId, dark, variant.reader.textColor,
      variant.regexEmphasis.commentBubble, preview.backgroundColor, preview.textColor, preview.emphasisColor);
    const pxPerVp = this.getUIContext().vp2px(1);
    const key = `${style.identity()}_${label}_${fontSizeVp}_${pxPerVp}`;
    const cached = this.commentBubbleImages.get(key);
    if (cached !== undefined) return cached;
    const rendered = ReaderCommentBubblePainter.renderLabel(style, label, fontSizeVp * pxPerVp);
    this.commentBubbleImages.set(key, rendered);
    return rendered;
  }

  commentBubbleImageWidth(image: ReaderCommentBubbleImage | null): number {
    return image ? this.getUIContext().px2vp(image.width) : 0;
  }

  commentBubbleImageHeight(image: ReaderCommentBubbleImage | null): number {
    return image ? this.getUIContext().px2vp(image.height) : 0;
  }

  @Builder
  commentBubbleSpan(label: string, fontSizeVp: number, dark: boolean) {
    if (this.commentBubbleImage(label, fontSizeVp, dark)) {
      ImageSpan((this.commentBubbleImage(label, fontSizeVp, dark) as ReaderCommentBubbleImage).pixelMap)
        .width(this.commentBubbleImageWidth(this.commentBubbleImage(label, fontSizeVp, dark)))
        .height(this.commentBubbleImageHeight(this.commentBubbleImage(label, fontSizeVp, dark)))
        .objectFit(ImageFit.Contain)
        .verticalAlign(ImageSpanAlignment.CENTER)
    }
  }

  themeEmphasisContext(mode: string): ReaderRegexEmphasisContext {
    const variant = this.variant();
    const context = new ReaderRegexEmphasisContext();
    context.inheritedMode = mode;
    context.inheritedBubbleStyleId = variant.regexEmphasis.bubbleStyle;
    context.inheritedColor = variant.regexEmphasis.emphasisColor;
    context.inheritedTextColor = variant.regexEmphasis.emphasisTextColor;
    context.accentColor = variant.colors.accentColor;
    context.surfaceColor = variant.reader.backgroundColor;
    context.normalTextColor = variant.reader.textColor;
    context.darkMode = variant.reader.contentTone === 'dark';
    return context;
  }

  themeRegexPreview(): ReaderResolvedRegexEmphasis {
    // Theme cards must preview the theme itself even before it is purchased.
    // Runtime entitlement checks are still enforced in the reader and the
    // regex-font settings page.
    return ReaderRegexBubbleStyleResolver.resolve(null,
      this.themeEmphasisContext(this.variant().regexEmphasis.emphasisMode), false);
  }

  themeRegexPreviewBackground(): TextBackgroundStyle {
    const style = this.themeRegexPreview();
    if (!style.backgroundEnabled) return {};
    return {
      color: style.backgroundColor,
      radius: {
        topLeft: style.radiusTopLeft,
        topRight: style.radiusTopRight,
        bottomLeft: style.radiusBottomLeft,
        bottomRight: style.radiusBottomRight
      }
    };
  }

  themeRegexPreviewShadow(): ShadowOptions | ShadowOptions[] {
    const style = this.themeRegexPreview();
    if (style.textShadows.length > 0) return style.textShadows;
    return {
      radius: style.textShadowRadius,
      color: style.textShadowColor,
      offsetX: style.textShadowOffsetX,
      offsetY: style.textShadowOffsetY
    };
  }
}
