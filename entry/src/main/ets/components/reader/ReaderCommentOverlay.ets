import { util } from '@kit.ArkTS';
import { ReaderCommentCard, ReaderCommentCards, ReaderCommentReply } from '../../core/reader/ReaderCommentCards';
import { ReaderCommentCardsReader } from '../../core/reader/ReaderCommentCardsReader';
import { ReaderCommentEmoji, ReaderCommentEmojiPiece } from '../../core/reader/ReaderCommentEmoji';
import { ReaderImageViewerSpec } from '../../core/reader/ReaderImageViewerSpec';
import { AppFontSize } from '../../theme/AppFontSize';
import { AppSpacing } from '../../theme/AppSpacing';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { firstGestureFinger } from '../../utils/GestureFingers';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { HexColor } from '../../utils/HexColor';

const CARD_RADIUS: number = 18;
const CARD_GAP: number = 12;
const SIDE: number = 14;
const CLOSE_SIZE: number = 46;
const FADE_MS: number = 160;
const QUOTE_LINES: number = 2;
const QUOTE_FONT: number = 18;
const QUOTE_LINE_HEIGHT: number = 29;
const BODY_LINES: number = 4;
const BODY_LINE_HEIGHT: number = 25;
/** 配图缩略图的边长；回复里的比评论的小一圈。 */
const IMAGE_SIDE: number = 96;
const REPLY_IMAGE_SIDE: number = 72;
/** 可见的最后一条离列表末尾不到这么多条时取下一批。 */
const MORE_AHEAD: number = 8;

/** 在评论网页里取评论的脚本，整个应用只读一次文件。 */
export class ReaderCommentCardsScript {
  private static text: string = '';

  static load(context: Context): string {
    if (!ReaderCommentCardsScript.text) {
      const bytes = context.resourceManager.getRawFileContentSync(ReaderCommentCards.SCRIPT_FILE);
      ReaderCommentCardsScript.text = util.TextDecoder.create('utf-8').decodeToString(bytes);
    }
    return ReaderCommentCardsScript.text;
  }
}

/** 列表里的一条评论。界面状态跟着条目走，滑出屏幕再回来还在。 */
@Observed
export class ReaderCommentCardItem {
  key: string = '';
  card: ReaderCommentCard = new ReaderCommentCard();
  expanded: boolean = false;
  repliesShown: boolean = false;
  repliesLoading: boolean = false;
  /** 已经去网页里点开过一次：再展开只在应用里显示，要更多由回复末尾那一行去取。 */
  repliesAsked: boolean = false;

  constructor(card: ReaderCommentCard, key: string) {
    this.card = card;
    this.key = key;
  }
}

/** 评论列表的数据：网页又读到几条时接在后面，已有的条目只换内容，不重建。 */
export class ReaderCommentCardSource implements IDataSource {
  private items: ReaderCommentCardItem[] = [];
  private listeners: DataChangeListener[] = [];
  private generation: number = 0;

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): ReaderCommentCardItem {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  apply(cards: ReaderCommentCard[]): void {
    const kept = this.items.length;
    let same = kept > 0 && cards.length >= kept;
    for (let index = 0; same && index < kept; index++) same = this.items[index].card.id === cards[index].id;
    if (!same) {
      if (kept === 0 && cards.length === 0) return;
      this.generation++;
      this.items = cards.map((card: ReaderCommentCard): ReaderCommentCardItem =>
        new ReaderCommentCardItem(card, `${this.generation}_${card.id}`));
      // 下面追加用的是 onDatasetChange，它和 onDataReloaded 等旧接口混用会抛错闪退，换整份也只能走它。
      for (const listener of this.listeners) listener.onDatasetChange([{ type: DataOperationType.RELOAD }]);
      return;
    }
    for (let index = 0; index < kept; index++) {
      if (JSON.stringify(this.items[index].card) !== JSON.stringify(cards[index])) this.items[index].card = cards[index];
    }
    if (cards.length === kept) return;
    for (let index = kept; index < cards.length; index++) {
      this.items.push(new ReaderCommentCardItem(cards[index], `${this.generation}_${cards[index].id}`));
    }
    for (const listener of this.listeners) {
      listener.onDatasetChange([{ type: DataOperationType.ADD, index: kept, count: cards.length - kept }]);
    }
  }
}

/** 评论和回复里的一张配图：裁成方块的缩略图，点开从它所在的位置放大。留白算在自己身上，加载不出来时一起收掉。 */
@Component
struct ReaderCommentThumb {
  @Prop url: string = '';
  @Prop side: number = IMAGE_SIDE;
  @Prop dark: boolean = false;
  /** 除了这张图没有别的内容：加载不出来时写一句，不能只剩一个名字。 */
  @Prop alone: boolean = false;
  onOpen: (spec: ReaderImageViewerSpec) => void = (): void => {};
  @State private failed: boolean = false;
  private naturalWidth: number = 0;
  private naturalHeight: number = 0;

  private open(event: ClickEvent): void {
    const drawn = ReaderImageViewerSpec.coverRect(event.windowX - event.x, event.windowY - event.y, this.side, this.side,
      this.naturalWidth, this.naturalHeight);
    const spec = new ReaderImageViewerSpec();
    spec.source = this.url;
    spec.uri = this.url;
    spec.x = drawn[0];
    spec.y = drawn[1];
    spec.width = drawn[2];
    spec.height = drawn[3];
    spec.naturalWidth = this.naturalWidth;
    spec.naturalHeight = this.naturalHeight;
    this.onOpen(spec);
  }

  build() {
    Row() {
      if (!this.failed) {
        Image(this.url)
          .width(this.side)
          .height(this.side)
          .objectFit(ImageFit.Cover)
          .borderRadius(ThemeRuntime.smallRadius())
          .backgroundColor(ThemeRuntime.softFillColor(this.dark))
          .margin({ top: AppSpacing.MD, right: AppSpacing.MD })
          .draggable(false)
          .accessibilityText('评论配图，点按放大')
          .onComplete((event) => {
            if (!event || event.width <= 0 || event.height <= 0) return;
            this.naturalWidth = event.width;
            this.naturalHeight = event.height;
          })
          .onError(() => {
            this.failed = true;
          })
          .onClick((event: ClickEvent) => this.open(event))
      } else if (this.alone) {
        Text('图片没有加载出来')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
          .margin({ top: AppSpacing.XS })
      }
    }
  }
}

@Component
struct ReaderCommentCardView {
  @ObjectLink item: ReaderCommentCardItem;
  @Prop dark: boolean = false;
  /** 卡片里文字的宽度，用来算正文有没有超出行数。 */
  @Prop textWidth: number = 0;
  /** 不带参数：把 this.item 当参数传出去，编译时会换成没有被观察的原对象，外面改它这里不会重画。 */
  onExpand: () => void = (): void => {};
  onRest: () => void = (): void => {};
  onImage: (spec: ReaderImageViewerSpec) => void = (): void => {};

  /** 窄屏上一排放不下三张时缩小一点。 */
  private imageSide(): number {
    return this.textWidth > 0 ? Math.min(IMAGE_SIDE, Math.floor(this.textWidth / 3) - AppSpacing.MD) : IMAGE_SIDE;
  }

  private overflows(): boolean {
    if (this.textWidth <= 0) return false;
    try {
      const size = this.getUIContext().getMeasureUtils().measureTextSize({
        textContent: this.pieces(this.item.card.text).map((piece: ReaderCommentEmojiPiece): string =>
          piece.url ? '😀' : piece.text).join(''), constraintWidth: this.textWidth,
        fontSize: AppFontSize.BODY_LARGE, lineHeight: BODY_LINE_HEIGHT
      });
      return px2vp(Number(size.height)) > this.lineHeightVp() * (BODY_LINES + 0.5);
    } catch (_) {
      return false;
    }
  }

  /** 切成文字和表情图：网页给了图的用图，没给的常见代号换成系统表情，其余照原样。 */
  private pieces(text: string): ReaderCommentEmojiPiece[] {
    return ReaderCommentEmoji.pieces(text, this.item.card.emoji);
  }

  /** 行高按 fp 写，跟随系统字体大小；换算成 vp 再比较。 */
  private lineHeightVp(): number {
    return px2vp(fp2px(BODY_LINE_HEIGHT));
  }

  private metaText(): string {
    const card = this.item.card;
    return [card.time, card.place].filter((part: string): boolean => !!part).join(' · ');
  }

  private replyLabel(): string {
    const card = this.item.card;
    return card.replyCount || (card.replies.length > 0 ? `${card.replies.length}` : '');
  }

  @Builder
  avatar() {
    Stack() {
      // 头像取不到时露出昵称的第一个字。
      Text(this.item.card.name ? Array.from(this.item.card.name)[0] : '评')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(ThemeRuntime.accentColor(this.dark))
      if (this.item.card.avatar) {
        Image(this.item.card.avatar)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
      }
    }
    .width(24)
    .height(24)
    .borderRadius(12)
    .clip(true)
    .backgroundColor(ThemeRuntime.selectedFillColor(this.dark))
  }

  build() {
    Column() {
      Row({ space: AppSpacing.MD }) {
        this.avatar()
        Text(this.item.card.name || '匿名')
          .fontSize(AppFontSize.BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeRuntime.accentColor(this.dark))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        ForEach(this.item.card.badges, (badge: string) => {
          Text(badge)
            .fontSize(AppFontSize.MICRO)
            .fontColor(ThemeRuntime.subTextColor(this.dark))
            .maxLines(1)
            .padding({ left: AppSpacing.SM, right: AppSpacing.SM, top: 1, bottom: 1 })
            .borderRadius(999)
            .backgroundColor(ThemeRuntime.softFillColor(this.dark))
        }, (badge: string, index: number) => `${index}_${badge}`)
      }
      .width('100%')
      .margin({ bottom: AppSpacing.SM })

      if (this.item.card.text) {
        Text() {
          this.emojiSpans(this.item.card.text)
        }
          .width('100%')
          .fontSize(AppFontSize.BODY_LARGE)
          .lineHeight(BODY_LINE_HEIGHT)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .maxLines(this.item.expanded ? 1000 : BODY_LINES)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .onClick(() => {
            this.item.expanded = !this.item.expanded;
          })
        if (this.overflows()) {
          Text(this.item.expanded ? '收起' : '展开')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(ThemeRuntime.accentColor(this.dark))
            .padding({ top: AppSpacing.XS, bottom: AppSpacing.XS, right: AppSpacing.LG })
            .onClick(() => {
              this.item.expanded = !this.item.expanded;
            })
        }
      }

      if (this.item.card.images.length > 0) {
        Row() {
          ForEach(this.item.card.images, (url: string) => {
            ReaderCommentThumb({
              url: url,
              side: this.imageSide(),
              dark: this.dark,
              alone: !this.item.card.text && this.item.card.images.length === 1,
              onOpen: (spec: ReaderImageViewerSpec): void => this.onImage(spec)
            })
          }, (url: string, index: number) => `${index}_${url}`)
        }
      }

      Row({ space: AppSpacing.XL }) {
        Text(this.metaText())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.item.card.likes) {
          Row() {
            this.countMark($r('sys.symbol.heart'), this.item.card.likes)
          }
          .accessibilityGroup(true)
          .accessibilityText(`${this.item.card.likes} 个赞`)
        }
        if (this.replyLabel()) {
          Row() {
            this.countMark($r('sys.symbol.message'), this.replyLabel())
          }
          .height('100%')
          .padding({ left: AppSpacing.SM })
          .accessibilityGroup(true)
          .accessibilityText(`${this.replyLabel()} 条回复，${this.item.repliesShown ? '点按收起' : '点按展开'}`)
          .onClick(() => {
            this.onExpand();
          })
        }
      }
      .width('100%')
      .height(32)
      .margin({ top: AppSpacing.MD })

      if (this.item.repliesShown && (this.item.card.replies.length > 0 || this.item.repliesLoading)) {
        Column({ space: AppSpacing.MD }) {
          ForEach(this.item.card.replies, (reply: ReaderCommentReply) => {
            Column() {
              if (reply.name || reply.text) {
                Text() {
                  Span(reply.name ? `${reply.name}：` : '').fontColor(ThemeRuntime.accentColor(this.dark))
                  this.emojiSpans(reply.text)
                }
                .width('100%')
                .fontSize(AppFontSize.BODY)
                .fontColor(ThemeRuntime.primaryTextColor(this.dark))
                .lineHeight(22)
              }
              if (reply.images.length > 0) {
                Row() {
                  ForEach(reply.images, (url: string) => {
                    ReaderCommentThumb({
                      url: url,
                      side: REPLY_IMAGE_SIDE,
                      dark: this.dark,
                      alone: !reply.text && reply.images.length === 1,
                      onOpen: (spec: ReaderImageViewerSpec): void => this.onImage(spec)
                    })
                  }, (url: string, index: number) => `${index}_${url}`)
                }
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }, (reply: ReaderCommentReply, index: number) =>
            `${index}_${reply.name}_${reply.text.length}_${reply.images.join('|')}`)
          if (this.item.repliesLoading) {
            Text('正在读回复…')
              .width('100%')
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.subTextColor(this.dark))
          } else if (ReaderCommentCards.restLabel(this.item.card)) {
            Text(ReaderCommentCards.restLabel(this.item.card))
              .width('100%')
              .height(28)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.accentColor(this.dark))
              .responseRegion({ x: 0, y: -AppSpacing.MD, width: '100%', height: 28 + AppSpacing.MD + AppSpacing.LG })
              .accessibilityRole(AccessibilityRoleType.BUTTON)
              .onClick(() => {
                this.onRest();
              })
          }
        }
        .width('100%')
        .padding(AppSpacing.LG)
        .borderRadius(ThemeRuntime.smallRadius())
        .backgroundColor(ThemeRuntime.softFillColor(this.dark))
        .margin({ top: AppSpacing.XS, bottom: AppSpacing.SM })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: SIDE, bottom: AppSpacing.SM })
    .borderRadius(CARD_RADIUS)
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  @Builder
  emojiSpans(text: string) {
    ForEach(this.pieces(text), (piece: ReaderCommentEmojiPiece) => {
      if (piece.url) {
        ImageSpan(piece.url)
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
          .verticalAlign(ImageSpanAlignment.CENTER)
      } else {
        Span(piece.text)
      }
    }, (piece: ReaderCommentEmojiPiece, index: number) => `${index}_${piece.url}_${piece.text}`)
  }

  @Builder
  countMark(icon: Resource, label: string) {
    Row({ space: AppSpacing.XS }) {
      SymbolGlyph(icon)
        .fontSize(16)
        .fontColor([ThemeRuntime.subTextColor(this.dark)])
      Text(label)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(ThemeRuntime.subTextColor(this.dark))
        .fontFeature('"tnum" on')
    }
  }
}

/**
 * 点开段评后的整屏层：整屏淡入，背后是模糊的正文；最上面是原文卡，下面一条评论一张卡，底部居中是关闭钮。
 * 评论认不出来时，原文卡下面直接放书源的网页（page 由阅读页给，网页一直挂着，没轮到它时不可见）。
 *
 * 开关只由 visible 决定：变为 false 时先淡出，播完调 onHidden 由阅读页卸载。
 */
@Component
export struct ReaderCommentOverlay {
  @Prop @Watch('onVisibleChanged') visible: boolean = true;
  /** ReaderCommentCardsReader 的 phase 与 more。 */
  @Prop phase: string = ReaderCommentCardsReader.LOADING;
  @Prop more: number = ReaderCommentCardsReader.MORE_NONE;
  @Prop quote: string = '';
  @Prop quoteFont: string = '';
  /** 本章说：quote 是章名，不放操作行。 */
  @Prop chapterMode: boolean = false;
  @Prop countText: string = '';
  @Prop canListen: boolean = true;
  @Prop dark: boolean = false;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  source: ReaderCommentCardSource = new ReaderCommentCardSource();
  @BuilderParam page: () => void;
  onClose: () => void = (): void => {};
  onHidden: () => void = (): void => {};
  /** copy、underline、note、excerpt、listen。 */
  onAction: (action: string) => void = (): void => {};
  onMore: () => void = (): void => {};
  /** 让网页展开这条评论的回复，返回读到了没有。 */
  onExpand: (id: number) => Promise<boolean> = async (): Promise<boolean> => false;
  /** 已有几条回复，再取一些；返回有没有多出来。 */
  onMoreReplies: (id: number) => Promise<boolean> = async (): Promise<boolean> => false;
  onOpenPage: () => void = (): void => {};
  /** 点开配图：地址和它在窗口里的位置，由阅读页打开查看器。 */
  onImage: (spec: ReaderImageViewerSpec) => void = (): void => {};

  @State private backdropOpacity: number = 0;
  @State private contentOpacity: number = 0;
  @State private dragY: number = 0;
  @State private quoteExpanded: boolean = false;
  @State private quoteHeight: number = 0;
  @State private contentWidth: number = 0;
  /** 列表离开了最上面：状态栏后面垫一层底色，卡片滑上去时不和时间、图标叠在一起。 */
  @State private scrolled: boolean = false;
  private scroller: ListScroller = new ListScroller();
  private dragging: boolean = false;
  private hidden: boolean = false;

  aboutToAppear(): void {
    setTimeout((): void => {
      if (!this.visible) return;
      this.getUIContext().animateTo({ duration: FADE_MS, curve: Curve.EaseOut }, () => {
        this.backdropOpacity = 1;
        this.contentOpacity = 1;
      });
    }, 0);
  }

  onVisibleChanged(): void {
    if (this.visible) {
      // 淡出途中又点开了一处。
      this.hidden = false;
      this.quoteExpanded = false;
      this.dragY = 0;
      this.getUIContext().animateTo({ duration: FADE_MS, curve: Curve.EaseOut }, () => {
        this.backdropOpacity = 1;
        this.contentOpacity = 1;
      });
      return;
    }
    this.getUIContext().animateTo({
      duration: FADE_MS, curve: Curve.EaseOut, onFinish: (): void => this.finishHiding()
    }, () => {
      this.backdropOpacity = 0;
      this.contentOpacity = 0;
    });
    // 动画回调偶尔不来（页面切走等）时也要卸载。
    setTimeout((): void => this.finishHiding(), FADE_MS + 120);
  }

  private finishHiding(): void {
    if (this.hidden || this.visible) return;
    this.hidden = true;
    this.onHidden();
  }

  private showsPage(): boolean {
    return this.phase === ReaderCommentCardsReader.PAGE;
  }

  private topInset(): number {
    return this.safeTop + 14;
  }

  /** 关闭钮连同上下留白占的高度。 */
  private bottomInset(): number {
    return this.safeBottom + CLOSE_SIZE + 28;
  }

  /** 比页面底色再暗一些：不少主题的卡片和页面是同一种白，直接用页面底色时卡片看不出边。 */
  private veilBase(): string {
    const color = HexColor.over(this.dark ? '#66000000' : '#14000000', ThemeRuntime.pageColor(this.dark));
    return /^#[0-9a-fA-F]{6}$/.test(color) ? color : (this.dark ? '#0B0C0E' : '#EBEBEB');
  }

  private veilColor(): string {
    return `#C2${this.veilBase().substring(1)}`;
  }

  private closeColor(): string {
    return this.dark ? '#000000' : ThemeRuntime.primaryTextColor(false);
  }

  private quoteOverflows(): boolean {
    if (this.contentWidth <= 0 || !this.quote) return false;
    try {
      const size = this.getUIContext().getMeasureUtils().measureTextSize({
        textContent: this.quote, constraintWidth: this.contentWidth - SIDE * 2 - AppSpacing.XL * 2,
        fontSize: QUOTE_FONT, lineHeight: QUOTE_LINE_HEIGHT, fontFamily: this.quoteFont || undefined
      });
      return px2vp(Number(size.height)) > px2vp(fp2px(QUOTE_LINE_HEIGHT)) * (QUOTE_LINES + 0.5);
    } catch (_) {
      return false;
    }
  }

  private toggleReplies(item: ReaderCommentCardItem): void {
    if (item.repliesShown) {
      item.repliesShown = false;
      return;
    }
    const loaded = item.card.replies.length > 0;
    if (!item.card.canExpand || (loaded && item.repliesAsked)) {
      if (loaded) item.repliesShown = true;
      else HdsFeedback.showToast('回复要在原网页里看');
      return;
    }
    item.repliesShown = true;
    if (item.repliesLoading) return;
    item.repliesAsked = true;
    item.repliesLoading = true;
    this.onExpand(item.card.id).then((loaded: boolean): void => {
      item.repliesLoading = false;
      if (loaded || item.card.replies.length > 0) return;
      item.repliesShown = false;
      HdsFeedback.showToast('没有读到回复，可以打开原网页看');
    });
  }

  /** 点了回复末尾那一行：再取一些，显示满了的去原网页看。 */
  private loadRest(item: ReaderCommentCardItem): void {
    if (item.repliesLoading) return;
    if (ReaderCommentCards.repliesFull(item.card)) {
      this.onOpenPage();
      return;
    }
    item.repliesLoading = true;
    this.onMoreReplies(item.card.id).then((loaded: boolean): void => {
      item.repliesLoading = false;
      if (!loaded) HdsFeedback.showToast('没有读到更多回复，可以打开原网页看');
    });
  }

  /** 列表停在最上面：原文卡的上边正好在留白下面。滚动量不好用，带起始留白时最上面不是 0。 */
  private atTop(): boolean {
    const rect = this.scroller.getItemRect(0);
    return rect.height > 0 && rect.y >= this.topInset() - 1;
  }

  /** 只有列表停在最上面时才算往下拉关闭；下面是网页时只认从原文卡上开始的，网页里的滑动归网页。 */
  private beginDrag(event: GestureEvent): void {
    const finger = firstGestureFinger(event);
    this.dragging = this.showsPage() ? !!finger && finger.localY <= this.topInset() + this.quoteHeight : this.atTop();
  }

  private updateDrag(offset: number): void {
    if (!this.dragging) return;
    this.dragY = offset > 0 ? offset * 0.6 : 0;
    this.backdropOpacity = 1 - Math.min(0.5, this.dragY / 500);
  }

  private endDrag(velocity: number): void {
    if (!this.dragging) return;
    this.dragging = false;
    if (this.dragY > 72 || (this.dragY > 20 && velocity > 900)) {
      this.onClose();
      return;
    }
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.dragY = 0;
      this.backdropOpacity = 1;
    });
  }

  @Builder
  quoteCard() {
    Column() {
      if (!this.chapterMode) {
        Shape() {
          Path().commands('M10.5 0.4 C4.7 2 0 6.3 0 11.3 C0 14.7 2.3 17 5.3 17 C8.3 17 10.6 14.8 10.6 11.8 C10.6 8.8 8.4 6.7 5.7 6.7 C5.3 6.7 5 6.7 4.7 6.8 C5.6 4.8 7.8 3 10.9 2 Z ' +
            'M24.6 0.4 C18.8 2 14.1 6.3 14.1 11.3 C14.1 14.7 16.4 17 19.4 17 C22.4 17 24.7 14.8 24.7 11.8 C24.7 8.8 22.5 6.7 19.8 6.7 C19.4 6.7 19.1 6.7 18.8 6.8 C19.7 4.8 21.9 3 25 2 Z')
        }
        // 路径里的数是像素，视口也要按像素写，两边对上才会放大到下面的尺寸。
        .viewPort({ x: 0, y: 0, width: '25px', height: '17px' })
        .width(25)
        .height(17)
        .fill(ThemeRuntime.primaryTextColor(this.dark))
        .opacity(0.32)
        .margin({ bottom: AppSpacing.MD })
        .accessibilityLevel('no')
      }
      Row({ space: AppSpacing.SM }) {
        Text(this.quote)
          .fontSize(QUOTE_FONT)
          .lineHeight(QUOTE_LINE_HEIGHT)
          .fontFamily(this.quoteFont || undefined)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          // 下面是网页时原文卡不能滚动，展开也要给网页留出地方。
          .maxLines(this.quoteExpanded ? (this.showsPage() ? 8 : 1000) : QUOTE_LINES)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.quoteOverflows()) {
          Stack() {
            SymbolGlyph(this.quoteExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
              .fontSize(12)
              .fontColor([ThemeRuntime.primaryTextColor(this.dark)])
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(ThemeRuntime.softFillColor(this.dark))
          }
          .width(40)
          .height(40)
          .margin({ right: -10, bottom: -8 })
          .accessibilityText(this.quoteExpanded ? '收起原文' : '展开原文')
          .onClick(() => {
            this.quoteExpanded = !this.quoteExpanded;
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      if (this.countText) {
        Text(this.countText)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
          .margin({ top: AppSpacing.MD })
      }
      if (!this.chapterMode) {
        Row() {
          this.quoteAction($r('sys.symbol.rectangle_on_rectangle'), '复制', 'copy')
          this.quoteAction($r('sys.symbol.underline'), '划线', 'underline')
          this.quoteAction($r('sys.symbol.square_and_pencil'), '笔记', 'note')
          this.quoteAction($r('sys.symbol.bookmark'), '摘录', 'excerpt')
          if (this.canListen) {
            this.quoteAction($r('sys.symbol.headphones'), '从这里听', 'listen')
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .margin({ top: AppSpacing.LG })
        .padding({ top: AppSpacing.XS })
        .border({ width: { top: 0.5 }, color: ThemeRuntime.hairlineColor(this.dark) })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XL,
      bottom: this.chapterMode ? AppSpacing.XL : AppSpacing.SM })
    .borderRadius(CARD_RADIUS)
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
  }

  @Builder
  quoteAction(icon: Resource, label: string, action: string) {
    Column({ space: AppSpacing.SM }) {
      SymbolGlyph(icon)
        .fontSize(21)
        .fontColor([ThemeRuntime.primaryTextColor(this.dark)])
      Text(label)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark))
        .maxLines(1)
    }
    .justifyContent(FlexAlign.Center)
    .constraintSize({ minWidth: 52, minHeight: 58 })
    .accessibilityGroup(true)
    .accessibilityText(label)
    .onClick(() => this.onAction(action))
  }

  /** 评论还没到时的占位卡。 */
  @Builder
  skeletonCard(width: string) {
    Column({ space: AppSpacing.LG }) {
      this.skeletonBar('34%')
      this.skeletonBar('100%')
      this.skeletonBar(width)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(AppSpacing.XL)
    .borderRadius(CARD_RADIUS)
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
    .accessibilityText('评论加载中')
  }

  @Builder
  skeletonBar(width: string) {
    Row()
      .width(width)
      .height(13)
      .borderRadius(7)
      .backgroundColor(ThemeRuntime.softFillColor(this.dark))
  }

  @Builder
  footer() {
    Row({ space: AppSpacing.XS }) {
      if (this.more === ReaderCommentCardsReader.MORE_LOADING || this.more === ReaderCommentCardsReader.MORE_FOLLOWING) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color(ThemeRuntime.subTextColor(this.dark))
        Text('正在读取更多评论…')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
      } else {
        Text(this.phase === ReaderCommentCardsReader.EMPTY ? '网页里还没有评论' : '评论来自书源网页')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark))
        Text('打开原网页')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.accentColor(this.dark))
          .padding(AppSpacing.LG)
          .onClick(() => this.onOpenPage())
      }
    }
    .width('100%')
    .height(48)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backdropBlur(28)
        .backgroundColor(this.veilColor())
        .opacity(this.backdropOpacity)

      Stack({ alignContent: Alignment.Top }) {
        // 网页一直按显示时的位置排版，没轮到它时几乎全透明：完全不画的话有的系统会停掉网页的渲染。
        Column() {
          Column()
            .width('100%')
            .height(this.topInset() + (this.showsPage() ? this.quoteHeight + CARD_GAP : 0))
          Column() {
            this.page()
          }
          .width('100%')
          .layoutWeight(1)
          .borderRadius(CARD_RADIUS)
          .clip(true)
          Column()
            .width('100%')
            .height(this.bottomInset())
        }
        .width('100%')
        .height('100%')
        .padding({ left: SIDE, right: SIDE })
        .opacity(this.showsPage() ? 1 : 0.01)
        .hitTestBehavior(this.showsPage() ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.showsPage() ? 'auto' : 'no-hide-descendants')

        if (this.showsPage()) {
          Column() {
            this.quoteCard()
          }
          .width('100%')
          .padding({ left: SIDE, right: SIDE })
          .margin({ top: this.topInset() })
          .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
            this.quoteHeight = Number(newValue.height) || 0;
          })
        } else {
          List({ space: CARD_GAP, scroller: this.scroller }) {
            ListItem() {
              this.quoteCard()
            }
            if (this.phase === ReaderCommentCardsReader.LOADING) {
              ForEach(['80%', '56%', '70%'], (width: string) => {
                ListItem() {
                  this.skeletonCard(width)
                }
              }, (width: string) => width)
            } else {
              LazyForEach(this.source, (item: ReaderCommentCardItem) => {
                ListItem() {
                  ReaderCommentCardView({
                    item: item,
                    dark: this.dark,
                    textWidth: this.contentWidth - SIDE * 2 - AppSpacing.XL * 2,
                    onExpand: (): void => this.toggleReplies(item),
                    onRest: (): void => this.loadRest(item),
                    onImage: (spec: ReaderImageViewerSpec): void => this.onImage(spec)
                  })
                }
              }, (item: ReaderCommentCardItem) => item.key)
              ListItem() {
                this.footer()
              }
            }
          }
          .width('100%')
          .height('100%')
          .contentStartOffset(this.topInset())
          .contentEndOffset(this.bottomInset())
          .padding({ left: SIDE, right: SIDE })
          .cachedCount(4)
          .scrollBar(BarState.Off)
          // 从原网页回来时列表是新建的，停在最上面，但不一定会报滚动。
          .onAppear(() => {
            this.scrolled = false;
          })
          // 顶部不回弹，往下拉留给关闭。
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false, effectEdge: EffectEdge.END })
          .onDidScroll(() => {
            const scrolled = !this.atTop();
            if (scrolled !== this.scrolled) this.scrolled = scrolled;
          })
          // 离底还剩几条就去取下一批，多半不用停下来等。占位卡换成评论时本来就在底部，onReachEnd 不一定再来，也靠这里。
          .onScrollIndex((_start: number, end: number) => {
            if (this.phase === ReaderCommentCardsReader.CARDS && end >= this.source.totalCount() - MORE_AHEAD) this.onMore();
          })
          .onReachEnd(() => {
            if (this.phase === ReaderCommentCardsReader.CARDS) this.onMore();
          })
        }
      }
      .width('100%')
      .height('100%')
      .constraintSize({ maxWidth: 640 })
      .opacity(this.contentOpacity)
      .translate({ y: this.dragY })
      .onSizeChange((_oldValue: SizeOptions, newValue: SizeOptions) => {
        this.contentWidth = Number(newValue.width) || 0;
      })
      .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 8 })
        .onActionStart((event: GestureEvent) => this.beginDrag(event))
        .onActionUpdate((event: GestureEvent) => this.updateDrag(event.offsetY))
        .onActionEnd((event: GestureEvent) => this.endDrag(event.velocityY))
        .onActionCancel(() => this.endDrag(0)))

      Column()
        .width('100%')
        .height(this.safeTop + 10)
        .linearGradient({ direction: GradientDirection.Bottom,
          colors: [[this.veilBase(), 0], [this.veilBase(), 0.72], [`#00${this.veilBase().substring(1)}`, 1]] })
        .opacity(this.scrolled && !this.showsPage() ? this.contentOpacity : 0)
        .animation({ duration: 120, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None)

      Column() {
        Stack() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(19)
            .fontColor([ThemeRuntime.onFillColor(this.closeColor())])
        }
        .width(CLOSE_SIZE)
        .height(CLOSE_SIZE)
        .borderRadius(CLOSE_SIZE / 2)
        .backgroundColor(this.closeColor())
        .shadow({ radius: 20, color: '#40000000', offsetX: 0, offsetY: 6 })
        .id('reader_comment_overlay_close')
        .accessibilityText('关闭评论')
        .onClick(() => this.onClose())
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.End)
      .padding({ bottom: this.safeBottom + 14 })
      .opacity(this.contentOpacity)
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    // 整层接住触摸，不漏到正文；淡出途中放开，马上就能翻页。
    .hitTestBehavior(this.visible ? HitTestMode.Default : HitTestMode.None)
  }
}
