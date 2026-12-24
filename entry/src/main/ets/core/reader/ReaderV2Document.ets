import { ReaderActionData, ReaderActionHot, ReaderActionMarker, ReaderActionMatch } from '@legado/sourceengine';
import { EpubNoteLink } from '../book/EpubNoteLink';
import { ReaderImageMarker } from '../book/ReaderImageMarker';
import { ReaderCommentLine, ReaderCommentLineEntry, ReaderCommentLineRange } from './ReaderCommentLine';
import { ReaderInvisibleText } from './ReaderInvisibleText';
import { ReaderTitleSplit, ReaderTitleSplitSettings } from './ReaderTitleSplit';
import { ReaderFrontPageSpec } from './ReaderFrontPage';
import { ReaderChapterEndSpec } from './ReaderChapterEnd';

/**
 * V2 阅读文档只保存语义和稳定偏移，不保存任何 ArkUI 组件状态。
 * 书源动作标记在这里被转换为普通可见文字和独立 Action，不再进入排版字符串。
 */
export class ReaderV2OffsetSegment {
  sourceStart: number = 0;
  sourceEnd: number = 0;
  displayStart: number = 0;
  displayEnd: number = 0;

  constructor(sourceStart: number, sourceEnd: number, displayStart: number, displayEnd: number) {
    this.sourceStart = sourceStart;
    this.sourceEnd = sourceEnd;
    this.displayStart = displayStart;
    this.displayEnd = displayEnd;
  }
}

export class ReaderV2InlineAction {
  /** Word joiner plus the gap that separates the bubble from the preceding text; it is not part of the bubble. */
  static readonly LABEL_GAP: string = '\u2060\u00A0\u00A0';
  /** Inner padding on each side of the bubble text. */
  static readonly LABEL_PAD: string = '\u00A0';
  id: string = '';
  marker: string = '';
  label: string = '';
  title: string = '';
  url: string = '';
  displayStart: number = 0;
  displayEnd: number = 0;
  sourceStart: number = 0;
  sourceEnd: number = 0;
  /** Display offset where the drawn bubble starts, after the leading gap. */
  bubbleStart: number = 0;
  /** EPUB 注释编号：显示原来的编号文字（不画气泡），点开弹出注释正文。 */
  note: boolean = false;
  /** EPUB 书内链接：显示链接原来的文字（强调色加虚下划线，不画气泡），点了跳到书里的目标处。 */
  link: boolean = false;
  /** 热评原文与点赞数；有原文时可画成热评卡。本章说入口的原文是卡面文字（如“76条评论”）。 */
  preview: string = '';
  likes: string = '';
  /** 章末的本章说/章评入口：单独成段时画成本章说卡片，不会挂在段落后面。 */
  chapter: boolean = false;
  /** 本章说的评论条数文字（如“79条评论”）与热评列表。 */
  count: string = '';
  hots: ReaderActionHot[] = [];
  /** 热评文字里表情代号的图片地址（书源提供），卡片把代号画成图片。 */
  emojis: Record<string, string> = {};

  constructor(id: string, marker: string, label: string, data: ReaderActionData,
    displayStart: number, displayEnd: number, sourceStart: number, sourceEnd: number) {
    this.id = id;
    this.marker = marker;
    this.label = label;
    this.bubbleStart = label.startsWith(ReaderV2InlineAction.LABEL_GAP) ?
      displayStart + ReaderV2InlineAction.LABEL_GAP.length : displayStart;
    this.title = data.title || '';
    this.url = data.url || '';
    this.note = EpubNoteLink.isNote(this.url);
    this.link = EpubNoteLink.isLink(this.url);
    this.preview = this.note || this.link ? '' : (data.preview || '');
    this.likes = this.preview ? (data.likes || '') : '';
    if (!this.note && !this.link && data.emojis) this.emojis = data.emojis;
    const rawLabel = data.label || '';
    this.chapter = !this.note && !this.link && (/本章说|章评|章末/.test(rawLabel) ||
      (/^(?:本章说|章评)/.test(data.title || '') && !/(?:99\+|\d+)\s*$/.test(rawLabel)));
    if (this.chapter) ReaderV2InlineAction.fillChapter(this, data);
    this.displayStart = displayStart;
    this.displayEnd = displayEnd;
    this.sourceStart = sourceStart;
    this.sourceEnd = sourceEnd;
  }

  /**
   * 本章说的条数与热评。旧标记（含已缓存章节）只有 preview：卡面文字开头的“79 条评论”拆进条数，
   * 其余当作一条没有昵称的热评。
   */
  private static fillChapter(action: ReaderV2InlineAction, data: ReaderActionData): void {
    action.count = data.count || '';
    action.hots = data.hots || [];
    if (action.count || action.hots.length > 0 || !action.preview) return;
    const head = /^(?:共\s*)?(\d+(?:\.\d+)?[万wWkK千]?\+?)\s*(?:条评论|条|评论)\s*/.exec(action.preview);
    if (head) action.count = `${head[1]}条评论`;
    const rest = head ? action.preview.substring(head[0].length).trim() : action.preview;
    if (rest) {
      const hot: ReaderActionHot = { user: '', text: rest, likes: action.likes };
      action.hots = [hot];
    }
  }
}

/** 独立成块的图片。原始宽高未知时为 0。 */
export class ReaderV2ImageRef {
  source: string = '';
  width: number = 0;
  height: number = 0;
  displayStart: number = 0;
  sourceStart: number = 0;
  sourceEnd: number = 0;
}

/** 章内小标题：正文里与 text 相同的段落按标题样式排版。 */
export class ReaderV2HeadingHint {
  level: number = 0;
  text: string = '';

  constructor(level: number, text: string) {
    this.level = level;
    this.text = text;
  }
}

export class ReaderV2Block {
  id: string = '';
  text: string = '';
  displayStart: number = 0;
  displayEnd: number = 0;
  sourceStart: number = 0;
  sourceEnd: number = 0;
  title: boolean = false;
  /** 0 is the original/first title segment, 1 is the enlarged second segment. */
  titleSegment: number = 0;
  /** 分段标题的第一段（“第十二章”那一行）。 */
  titleLead: boolean = false;
  /** 1-6 表示章内小标题，0 表示普通段落。 */
  headingLevel: number = 0;
  image: ReaderV2ImageRef | null = null;
  /**
   * 整段只有一个带热评原文的入口（书源自带的热评卡），或只有一个本章说入口：开启热评卡片时整段画成卡片，
   * 关闭时照旧显示气泡。段落文字仍是气泡标签，显示偏移与关闭时完全一致。本章说卡片另有自己的开关。
   */
  card: ReaderV2InlineAction | null = null;
  /** 段末入口带热评原文：开启热评卡片时在本段下方追加一张卡片；段评气泡没关时气泡保留。 */
  trailingCard: ReaderV2InlineAction | null = null;

  constructor(id: string, text: string, displayStart: number, displayEnd: number,
    sourceStart: number, sourceEnd: number, title: boolean) {
    this.id = id;
    this.text = text;
    this.displayStart = displayStart;
    this.displayEnd = displayEnd;
    this.sourceStart = sourceStart;
    this.sourceEnd = sourceEnd;
    this.title = title;
  }
}

export class ReaderV2RegexRange {
  start: number = 0;
  end: number = 0;
  ruleIndex: number = -1;

  constructor(start: number, end: number, ruleIndex: number) {
    this.start = start;
    this.end = end;
    this.ruleIndex = ruleIndex;
  }
}

export class ReaderV2Document {
  chapterIndex: number = 0;
  chapterTitle: string = '';
  sourceText: string = '';
  displayText: string = '';
  blocks: ReaderV2Block[] = [];
  images: ReaderV2ImageRef[] = [];
  actions: ReaderV2InlineAction[] = [];
  offsets: ReaderV2OffsetSegment[] = [];
  regexRanges: ReaderV2RegexRange[] = [];
  /** 段评画线：各评论入口对应的文字与条数，按位置排好；画不画由阅读页按档位决定。没用画线样式时为空。 */
  commentLines: ReaderCommentLineRange[] = [];
  identity: string = '';
  /** 书封扉页：只给第一章挂上；翻页模式排成第一章之前的一页，滚动阅读排在第一章标题上方一屏。 */
  frontPage: ReaderFrontPageSpec | null = null;
  /** 章末卡片：排在这份文档最后一页正文下方的留白里（滚动阅读只挂在一章的最后一块上）。 */
  chapterEnd: ReaderChapterEndSpec | null = null;

  private dropCapBlock: number = -2;

  /**
   * 首字装饰所在的块：紧跟章节标题的第一个普通文字段；标题后面是图片、小标题、热评卡，或这份文档没有
   * 标题（滚动阅读里一章的后几截）时为 -1。
   */
  dropCapBlockIndex(): number {
    if (this.dropCapBlock !== -2) return this.dropCapBlock;
    let index = -1;
    for (let cursor = 0; cursor < this.blocks.length; cursor++) {
      if (this.blocks[cursor].title) index = cursor + 1;
      else if (index >= 0) break;
    }
    const block = index >= 0 && index < this.blocks.length ? this.blocks[index] : null;
    this.dropCapBlock = block && !block.image && !block.card && block.headingLevel === 0 && !block.title ? index : -1;
    return this.dropCapBlock;
  }

  /** 章节标题占几块（不分段 1 块，分段 2 块，没有标题 0）。 */
  titleBlockCount(): number {
    let count = 0;
    for (const block of this.blocks) {
      if (block.title) count++;
      else if (count > 0) break;
    }
    return count;
  }

  /**
   * 评论气泡和书源按钮在显示文本里的 [起, 止) 区间（只留热评卡时的占位字也算），按位置排好。
   * 注释编号、书内链接是正文原来的文字，不算。
   */
  bubbleRanges(): number[][] {
    const ranges: number[][] = [];
    for (const action of this.actions) {
      if (action.note || action.link) continue;
      const placeholder = action.displayEnd <= action.displayStart &&
        this.displayText.charAt(action.displayStart) === ReaderV2DocumentParser.HIDDEN_ENTRY;
      const end = placeholder ? action.displayStart + ReaderV2DocumentParser.HIDDEN_ENTRY.length : action.displayEnd;
      if (end > action.displayStart) ranges.push([action.displayStart, end]);
    }
    return ranges;
  }

  sourceOffsetForDisplay(displayOffset: number): number {
    const target = Math.max(0, Math.min(this.displayText.length, displayOffset));
    const segment = this.segmentAt(target, true);
    if (segment) {
      const displayLength = segment.displayEnd - segment.displayStart;
      const sourceLength = segment.sourceEnd - segment.sourceStart;
      if (displayLength <= 0 || sourceLength <= 0) return segment.sourceStart;
      const ratio = (target - segment.displayStart) / displayLength;
      return Math.round(segment.sourceStart + ratio * sourceLength);
    }
    return target >= this.displayText.length ? this.sourceText.length : target;
  }

  displayOffsetForSource(sourceOffset: number): number {
    const target = Math.max(0, Math.min(this.sourceText.length, sourceOffset));
    const segment = this.segmentAt(target, false);
    if (segment) {
      const sourceLength = segment.sourceEnd - segment.sourceStart;
      const displayLength = segment.displayEnd - segment.displayStart;
      if (sourceLength <= 0 || displayLength <= 0) return segment.displayStart;
      const ratio = (target - segment.sourceStart) / sourceLength;
      return Math.round(segment.displayStart + ratio * displayLength);
    }
    return target >= this.sourceText.length ? this.displayText.length : target;
  }

  /**
   * 包含 target 的第一段。各段首尾相接、按位置排好；夹着大量不可见字符的章节会有上千段，用二分找。
   */
  private segmentAt(target: number, display: boolean): ReaderV2OffsetSegment | null {
    let low = 0;
    let high = this.offsets.length;
    while (low < high) {
      const middle = (low + high) >>> 1;
      const segment = this.offsets[middle];
      if ((display ? segment.displayEnd : segment.sourceEnd) < target) low = middle + 1;
      else high = middle;
    }
    if (low >= this.offsets.length) return null;
    const found = this.offsets[low];
    return (display ? found.displayStart : found.sourceStart) <= target ? found : null;
  }

  plainText(start: number = 0, end: number = this.displayText.length): string {
    return this.displayText.substring(Math.max(0, start), Math.max(start, Math.min(this.displayText.length, end)));
  }

  copyText(start: number, end: number): string {
    const safeStart = Math.max(0, Math.min(this.displayText.length, start));
    const safeEnd = Math.max(safeStart, Math.min(this.displayText.length, end));
    let cursor = safeStart;
    let result = '';
    for (const action of this.actions) {
      if (action.displayEnd <= safeStart || action.displayStart >= safeEnd) continue;
      const actionStart = Math.max(safeStart, action.displayStart);
      if (actionStart > cursor) result += this.displayText.substring(cursor, actionStart);
      cursor = Math.max(cursor, Math.min(safeEnd, action.displayEnd));
    }
    if (cursor < safeEnd) result += this.displayText.substring(cursor, safeEnd);
    return result.replace(/[\u200B\uFFFC]/g, '').trim();
  }
}

export class ReaderV2SpeechSegment {
  speechStart: number = 0;
  speechEnd: number = 0;
  sourceStart: number = 0;
  sourceEnd: number = 0;

  constructor(speechStart: number, speechEnd: number, sourceStart: number, sourceEnd: number) {
    this.speechStart = speechStart;
    this.speechEnd = speechEnd;
    this.sourceStart = sourceStart;
    this.sourceEnd = sourceEnd;
  }
}

/** Text sent to TTS plus an exact mapping back to the source document. */
export class ReaderV2SpeechText {
  text: string = '';
  sourceStart: number = 0;
  segments: ReaderV2SpeechSegment[] = [];

  sourceOffsetAt(speechOffset: number): number {
    const target = Math.max(0, Math.min(this.text.length, speechOffset));
    for (let index = 0; index < this.segments.length; index++) {
      const segment = this.segments[index];
      if (target < segment.speechStart || target > segment.speechEnd) continue;
      // Hidden action markers do not occupy speech text. The segment before and after a marker
      // therefore share one speech boundary. Prefer the following segment at that boundary so
      // the first sentence after a paragraph comment maps after the marker instead of jumping
      // back to the previous page.
      const next = index + 1 < this.segments.length ? this.segments[index + 1] : null;
      if (target === segment.speechEnd && next && next.speechStart === target) continue;
      return segment.sourceStart + Math.max(0, Math.min(segment.sourceEnd - segment.sourceStart,
        target - segment.speechStart));
    }
    return this.segments.length > 0 ? this.segments[this.segments.length - 1].sourceEnd : this.sourceStart;
  }

  speechOffsetAt(sourceOffset: number): number {
    const target = Math.max(this.sourceStart, sourceOffset);
    for (const segment of this.segments) {
      if (target < segment.sourceStart) return segment.speechStart;
      if (target <= segment.sourceEnd) {
        return segment.speechStart + Math.max(0, Math.min(segment.speechEnd - segment.speechStart,
          target - segment.sourceStart));
      }
    }
    return this.text.length;
  }

  static build(document: ReaderV2Document, sourceStart: number): ReaderV2SpeechText {
    const result = new ReaderV2SpeechText();
    result.sourceStart = Math.max(0, Math.min(document.sourceText.length, sourceStart));
    let sourceCursor = result.sourceStart;
    const containingMarker = ReaderActionMarker.findRawRangeContaining(document.sourceText, sourceCursor);
    if (containingMarker.length >= 2) {
      // A saved page boundary from an older layout can point into a compact action marker. Starting a speech
      // substring there bypasses the normal marker scanner and exposes dimensions/scripts as spoken正文.
      sourceCursor = containingMarker[1];
      result.sourceStart = sourceCursor;
    }
    let speechCursor = 0;
    let text = '';
    const containingImage = ReaderV2DocumentParser.imageRangeContaining(document, sourceCursor);
    if (containingImage.length >= 2) {
      sourceCursor = containingImage[1];
      result.sourceStart = sourceCursor;
    }
    let imageIndex = 0;
    while (sourceCursor < document.sourceText.length) {
      const actionBounds = ReaderActionMarker.findFirstRawRange(document.sourceText, sourceCursor);
      while (imageIndex < document.images.length && document.images[imageIndex].sourceEnd <= sourceCursor) {
        imageIndex++;
      }
      // Image markers carry a file path, never prose. They are skipped exactly like hidden action markers.
      let hiddenStart = actionBounds.length >= 2 ? actionBounds[0] : document.sourceText.length;
      let hiddenEnd = actionBounds.length >= 2 ? actionBounds[1] : document.sourceText.length;
      let hasHidden = actionBounds.length >= 2;
      if (imageIndex < document.images.length && document.images[imageIndex].sourceStart < hiddenStart) {
        hiddenStart = Math.max(sourceCursor, document.images[imageIndex].sourceStart);
        hiddenEnd = document.images[imageIndex].sourceEnd;
        hasHidden = true;
      }
      if (hiddenStart > sourceCursor) {
        const plain = document.sourceText.substring(sourceCursor, hiddenStart);
        text += plain;
        result.segments.push(new ReaderV2SpeechSegment(speechCursor, speechCursor + plain.length,
          sourceCursor, hiddenStart));
        speechCursor += plain.length;
      }
      if (!hasHidden) break;
      sourceCursor = hiddenEnd;
    }
    result.text = text;
    return result;
  }
}

/** 段评、热评、本章说各自显示与否。隐藏的入口在解析时就不进显示文字，不占宽度也不留空行。 */
export class ReaderV2CommentDisplay {
  /** 段评气泡。关闭后带热评原文的入口只剩卡片（hotCards 开着时），其余段评入口整个去掉。 */
  bubbles: boolean = true;
  /**
   * 段评画线，开着时不看 bubbles：入口同样不进显示文字，改记进 document.commentLines。
   * 章节标题的评论入口没有正文可画，仍显示气泡。
   */
  lines: boolean = false;
  /** 是否会画热评卡片。 */
  hotCards: boolean = true;
  /** 本章说入口是否显示（气泡还是卡片由排版决定）。 */
  chapter: boolean = true;
}

export class ReaderV2DocumentParser {
  private static readonly MAX_ACTIONS_PER_CHAPTER: number = 320;
  private static readonly COMMENT_KEEP: number = 0;
  /** 去掉气泡文字，入口留着给热评卡片用。 */
  private static readonly COMMENT_CARD_ONLY: number = 1;
  private static readonly COMMENT_DROP: number = 2;
  static readonly HIDDEN_ENTRY: string = String.fromCharCode(0x200B);

  /** Occupies one display character for an image block so display/source offsets stay monotonic. */
  static readonly IMAGE_PLACEHOLDER: string = '\uFFFC';

  static parse(source: string, chapterIndex: number, chapterTitle: string,
    headings: ReaderV2HeadingHint[] = [], titleSplit: ReaderTitleSplitSettings | null = null,
    comments: ReaderV2CommentDisplay | null = null): ReaderV2Document {
    const document = new ReaderV2Document();
    // Display offsets where a hidden comment entry used to be, to drop the paragraphs it leaves empty.
    const hiddenAt: number[] = [];
    const lined: ReaderCommentLineEntry[] = [];
    document.chapterIndex = chapterIndex;
    // 与标题行的显示文字同一规则，下面按开头比对认标题块。
    document.chapterTitle = ReaderInvisibleText.visible((chapterTitle || '').trim());
    document.sourceText = ReaderV2DocumentParser.normalizeSource(source || '');

    let sourceCursor = 0;
    let displayCursor = 0;
    let actionIndex = 0;
    let display = '';
    const hasInvisible = ReaderInvisibleText.has(document.sourceText);
    const titleLine = comments && comments.lines ? ReaderV2DocumentParser.titleLineStart(document) : -1;
    // -2: not searched yet, -1: no further image marker. The marker search is repeated only after the cursor
    // has passed the previous hit, so comment-heavy chapters do not rescan the chapter for every action.
    let nextImageStart = -2;
    while (sourceCursor < document.sourceText.length) {
      // Search the original chapter with an absolute cursor. Repeatedly slicing the entire remaining chapter
      // made a comment-heavy source allocate O(actions * chapterLength) temporary strings while opening.
      const rawBounds = ReaderActionMarker.findFirstRawRange(document.sourceText, sourceCursor);
      if (nextImageStart === -2 || (nextImageStart >= 0 && nextImageStart < sourceCursor)) {
        nextImageStart = document.sourceText.indexOf(ReaderImageMarker.PREFIX, sourceCursor);
      }
      const imageSuffix = nextImageStart >= 0 ?
        document.sourceText.indexOf(ReaderImageMarker.SUFFIX, nextImageStart + ReaderImageMarker.PREFIX.length) : -1;
      if (nextImageStart >= 0 && imageSuffix >= 0 && (rawBounds.length < 2 || nextImageStart < rawBounds[0])) {
        const imageEnd = imageSuffix + ReaderImageMarker.SUFFIX.length;
        if (nextImageStart > sourceCursor) {
          const before = ReaderV2DocumentParser.appendProse(document, sourceCursor, nextImageStart, displayCursor,
            hasInvisible);
          display += before;
          displayCursor += before.length;
        }
        const info = ReaderImageMarker.parse(document.sourceText.substring(nextImageStart, imageEnd));
        const standalone = (nextImageStart === 0 || document.sourceText.charAt(nextImageStart - 1) === '\n') &&
          (imageEnd >= document.sourceText.length || document.sourceText.charAt(imageEnd) === '\n');
        if (standalone && info.source) {
          const image = new ReaderV2ImageRef();
          image.source = info.source;
          image.width = info.width;
          image.height = info.height;
          image.displayStart = displayCursor;
          image.sourceStart = nextImageStart;
          image.sourceEnd = imageEnd;
          document.images.push(image);
          display += ReaderV2DocumentParser.IMAGE_PLACEHOLDER;
          document.offsets.push(new ReaderV2OffsetSegment(nextImageStart, imageEnd, displayCursor, displayCursor + 1));
          displayCursor++;
        } else {
          // A marker inside a line of prose cannot become a block. Hide its payload with a zero-width mapping.
          document.offsets.push(new ReaderV2OffsetSegment(nextImageStart, imageEnd, displayCursor, displayCursor));
        }
        sourceCursor = imageEnd;
        continue;
      }
      if (rawBounds.length < 2) {
        const tail = ReaderV2DocumentParser.appendProse(document, sourceCursor, document.sourceText.length,
          displayCursor, hasInvisible);
        display += tail;
        displayCursor += tail.length;
        sourceCursor = document.sourceText.length;
        break;
      }

      const absoluteStart = rawBounds[0];
      const absoluteEnd = rawBounds[1];
      if (absoluteStart > sourceCursor) {
        const before = ReaderV2DocumentParser.appendProse(document, sourceCursor, absoluteStart, displayCursor,
          hasInvisible);
        display += before;
        displayCursor += before.length;
      }

      const actionMatch = ReaderActionMarker.findFirst(document.sourceText, sourceCursor);
      const validAction = actionMatch && actionMatch.start === absoluteStart && actionMatch.end === absoluteEnd &&
        actionIndex < ReaderV2DocumentParser.MAX_ACTIONS_PER_CHAPTER;
      if (!validAction || !actionMatch) {
        // 超出数量的书内链接：文字是正文，按普通文字显示，只是不能点。
        const linkText = ReaderActionMarker.textLinkLabel(document.sourceText.substring(absoluteStart, absoluteEnd));
        if (linkText) {
          display += linkText;
          document.offsets.push(new ReaderV2OffsetSegment(absoluteStart, absoluteEnd,
            displayCursor, displayCursor + linkText.length));
          displayCursor += linkText.length;
          sourceCursor = absoluteEnd;
          continue;
        }
        // Damaged and excessive markers are provider metadata, not正文. Drop only the marker and retain an
        // explicit zero-width mapping so progress/TTS offsets continue past it without exposing its payload.
        document.offsets.push(new ReaderV2OffsetSegment(absoluteStart, absoluteEnd,
          displayCursor, displayCursor));
        sourceCursor = absoluteEnd;
        continue;
      }
      const label = ReaderV2DocumentParser.actionLabel(actionMatch);
      const labelStart = displayCursor;
      const action = new ReaderV2InlineAction(`action_${chapterIndex}_${actionIndex++}`,
        actionMatch.marker, label, actionMatch.data, labelStart, labelStart + label.length, absoluteStart, absoluteEnd);
      const underline = !!comments && comments.lines && !actionMatch.data.cardOnly &&
        ReaderV2DocumentParser.isParagraphComment(action, actionMatch.data) &&
        !ReaderV2DocumentParser.belongsToTitle(document.sourceText, absoluteStart, titleLine);
      const hidden = actionMatch.data.cardOnly ?
        // 只有热评、没有条数的段落：从不画气泡；不显示热评卡时整个去掉。
        (comments && !comments.hotCards ? ReaderV2DocumentParser.COMMENT_DROP : ReaderV2DocumentParser.COMMENT_CARD_ONLY) :
        (comments ? ReaderV2DocumentParser.commentHidden(action, actionMatch.data, comments, underline) :
          ReaderV2DocumentParser.COMMENT_KEEP);
      if (hidden !== ReaderV2DocumentParser.COMMENT_KEEP) {
        hiddenAt.push(labelStart);
        if (underline) {
          lined.push(new ReaderCommentLineEntry(labelStart, labelStart, actionMatch.marker,
            ReaderCommentLine.countOf(actionMatch.data.label || '')));
        }
        if (hidden === ReaderV2DocumentParser.COMMENT_CARD_ONLY) {
          // The entry itself takes no room. A zero-width space stands in for it so a paragraph that is only a
          // source hot card still exists as a block; it is plain text, never styled or painted as a bubble.
          action.label = '';
          action.displayEnd = labelStart;
          action.bubbleStart = labelStart;
          document.actions.push(action);
          // 画线的段落本来就有文字，不需要占位：两端对齐时零宽字符也会分到字距。
          if (!underline || !ReaderV2DocumentParser.hasTextBefore(document.sourceText, absoluteStart)) {
            display += ReaderV2DocumentParser.HIDDEN_ENTRY;
            displayCursor += ReaderV2DocumentParser.HIDDEN_ENTRY.length;
          }
        }
        // Like a dropped marker: progress and TTS offsets continue past it.
        document.offsets.push(new ReaderV2OffsetSegment(absoluteStart, absoluteEnd, labelStart, displayCursor));
        sourceCursor = absoluteEnd;
        continue;
      }
      display += label;
      displayCursor += label.length;
      document.offsets.push(new ReaderV2OffsetSegment(absoluteStart, absoluteEnd, labelStart, displayCursor));
      document.actions.push(action);
      sourceCursor = absoluteEnd;
    }

    document.displayText = display;
    ReaderV2DocumentParser.buildBlocks(document, headings);
    if (titleSplit) ReaderV2DocumentParser.splitTitleBlocks(document, titleSplit);
    ReaderV2DocumentParser.assignCommentCards(document);
    if (hiddenAt.length > 0) {
      // A paragraph that held nothing but hidden entries would otherwise remain as an empty line.
      document.blocks = document.blocks.filter((block: ReaderV2Block): boolean =>
        !!block.image || block.title || !!block.card || !ReaderV2DocumentParser.CARD_FILLER.test(block.text) ||
          !hiddenAt.some((offset: number): boolean => offset >= block.displayStart && offset <= block.displayEnd));
    }
    if (lined.length > 0) ReaderV2DocumentParser.assignCommentLines(document, lined);
    document.identity = ReaderV2DocumentParser.hashIdentity(document.sourceText, chapterIndex);
    return document;
  }

  /**
   * 源文本 [start, end) 这段正文的显示文字，同时登记偏移。夹在中文里的不可见字符不进显示文字，和去掉的标记一样
   * 留一段零宽映射，源文本偏移（进度、书签、划线、朗读）不变。
   */
  private static appendProse(document: ReaderV2Document, start: number, end: number, displayStart: number,
    hasInvisible: boolean): string {
    const source = document.sourceText;
    const hidden = hasInvisible ? ReaderInvisibleText.hiddenRanges(source, start, end) : [];
    if (hidden.length === 0) {
      document.offsets.push(new ReaderV2OffsetSegment(start, end, displayStart, displayStart + end - start));
      return source.substring(start, end);
    }
    let text = '';
    let cursor = start;
    for (let index = 0; index <= hidden.length; index += 2) {
      const last = index >= hidden.length;
      const plainEnd = last ? end : hidden[index];
      if (plainEnd > cursor) {
        const from = displayStart + text.length;
        text += source.substring(cursor, plainEnd);
        document.offsets.push(new ReaderV2OffsetSegment(cursor, plainEnd, from, displayStart + text.length));
      }
      if (last) break;
      const at = displayStart + text.length;
      document.offsets.push(new ReaderV2OffsetSegment(plainEnd, hidden[index + 1], at, at));
      cursor = hidden[index + 1];
    }
    return text;
  }

  private static splitTitleBlocks(document: ReaderV2Document, settings: ReaderTitleSplitSettings): void {
    if (settings.mode === 'off') return;
    const blocks: ReaderV2Block[] = [];
    for (const block of document.blocks) {
      const cut = block.title ? ReaderTitleSplit.offset(document.chapterTitle, settings) : -1;
      if (cut <= 0 || cut >= block.text.length) {
        blocks.push(block);
        continue;
      }
      const boundary = block.displayStart + cut;
      const sourceBoundary = document.sourceOffsetForDisplay(boundary);
      const first = new ReaderV2Block(`${block.id}_title_first`, block.text.substring(0, cut),
        block.displayStart, boundary, block.sourceStart, sourceBoundary, true);
      const second = new ReaderV2Block(`${block.id}_title_second`, block.text.substring(cut),
        boundary, block.displayEnd, sourceBoundary, block.sourceEnd, true);
      second.titleSegment = 1;
      first.titleLead = true;
      blocks.push(first, second);
    }
    document.blocks = blocks;
  }

  /** underline 为真时这个入口改画成线（见 assignCommentLines），气泡一律不显示。 */
  private static commentHidden(action: ReaderV2InlineAction, data: ReaderActionData,
    comments: ReaderV2CommentDisplay, underline: boolean): number {
    if (action.note || action.link) return ReaderV2DocumentParser.COMMENT_KEEP;
    if (action.chapter) {
      return comments.chapter ? ReaderV2DocumentParser.COMMENT_KEEP : ReaderV2DocumentParser.COMMENT_DROP;
    }
    if (!ReaderV2DocumentParser.isParagraphComment(action, data)) return ReaderV2DocumentParser.COMMENT_KEEP;
    if (!underline && (comments.bubbles || comments.lines)) return ReaderV2DocumentParser.COMMENT_KEEP;
    return !!action.preview && comments.hotCards ? ReaderV2DocumentParser.COMMENT_CARD_ONLY :
      ReaderV2DocumentParser.COMMENT_DROP;
  }

  /** 段落评论的入口。注释、书内链接、本章说和其他书源按钮都不是。 */
  private static isParagraphComment(action: ReaderV2InlineAction, data: ReaderActionData): boolean {
    if (action.note || action.link || action.chapter) return false;
    return !!action.preview || /(?:99\+|\d+)\s*$/.test((data.label || '').trim()) ||
      /段评|评论|神评|热评/.test(`${data.label || ''}${data.title || ''}`);
  }

  /** 整章各段评论的条数（没写条数为 -1），画线按它排出哪些段落算热门。 */
  static commentCounts(source: string): number[] {
    const text = ReaderV2DocumentParser.normalizeSource(source || '');
    const counts: number[] = [];
    let match = ReaderActionMarker.findFirst(text, 0);
    for (let index = 0; match && index < ReaderV2DocumentParser.MAX_ACTIONS_PER_CHAPTER; index++) {
      const action = new ReaderV2InlineAction('', match.marker, '', match.data, 0, 0, match.start, match.end);
      if (!match.data.cardOnly && ReaderV2DocumentParser.isParagraphComment(action, match.data)) {
        counts.push(ReaderCommentLine.countOf(match.data.label || ''));
      }
      match = ReaderActionMarker.findFirst(text, match.end);
    }
    return counts;
  }

  /** 章节标题那一行在源文本里的起点，没有标题为 -1。标题前面至多是卷名和它的插图。 */
  private static titleLineStart(document: ReaderV2Document): number {
    if (!document.chapterTitle) return -1;
    const source = document.sourceText;
    let start = 0;
    for (let line = 0; line < 8 && start < source.length; line++) {
      const lineEnd = source.indexOf('\n', start);
      const end = lineEnd < 0 ? source.length : lineEnd;
      if (ReaderInvisibleText.visible(source.substring(start, end)).startsWith(document.chapterTitle)) return start;
      start = end + 1;
    }
    return -1;
  }

  private static lineStartOf(source: string, offset: number): number {
    return offset <= 0 ? 0 : source.lastIndexOf('\n', offset - 1) + 1;
  }

  /** 入口前面、同一行里有没有正文。 */
  private static hasTextBefore(source: string, offset: number): boolean {
    return !ReaderV2DocumentParser.CARD_FILLER.test(
      ReaderActionMarker.strip(source.substring(ReaderV2DocumentParser.lineStartOf(source, offset), offset)));
  }

  /** 入口写在章节标题同一行，或紧跟在标题下面单独一行。 */
  private static belongsToTitle(source: string, offset: number, titleLine: number): boolean {
    if (titleLine < 0) return false;
    let start = ReaderV2DocumentParser.lineStartOf(source, offset);
    if (start === titleLine) return true;
    if (ReaderV2DocumentParser.hasTextBefore(source, offset)) return false;
    while (start > titleLine) {
      const previous = ReaderV2DocumentParser.lineStartOf(source, start - 1);
      if (previous === titleLine) return true;
      if (!ReaderV2DocumentParser.CARD_FILLER.test(source.substring(previous, start - 1))) return false;
      start = previous;
    }
    return false;
  }

  /**
   * 把画线的入口换成它评论的那段文字。单独占一行的入口（那一行没有正文，也没有画成热评卡）算上一个正文段的，
   * 上一段自己已有入口就不再算。
   */
  private static assignCommentLines(document: ReaderV2Document, lined: ReaderCommentLineEntry[]): void {
    const obstacles: ReaderCommentLineEntry[] = [];
    for (const action of document.actions) {
      if (action.displayEnd > action.displayStart && !action.note && !action.link) {
        obstacles.push(new ReaderCommentLineEntry(action.displayStart, action.displayEnd, '', -1, true));
      }
    }
    let linedIndex = 0;
    let obstacleIndex = 0;
    for (let index = 0; index < document.blocks.length; index++) {
      const block = document.blocks[index];
      const nextStart = index + 1 < document.blocks.length ? document.blocks[index + 1].displayStart :
        Number.MAX_SAFE_INTEGER;
      const entries: ReaderCommentLineEntry[] = [];
      let own = false;
      while (linedIndex < lined.length && lined[linedIndex].start < nextStart) {
        const entry = lined[linedIndex++];
        // 第一段前面单独一行的入口没有可归的正文。
        if (entry.start < block.displayStart) continue;
        const inside = entry.start <= block.displayEnd;
        if (!inside && own) continue;
        own = own || inside;
        entries.push(inside ? entry : new ReaderCommentLineEntry(block.displayEnd, block.displayEnd, entry.marker, entry.count));
      }
      while (obstacleIndex < obstacles.length && obstacles[obstacleIndex].start < nextStart) {
        entries.push(obstacles[obstacleIndex++]);
      }
      if (entries.length === 0 || block.image || block.title || block.card) continue;
      entries.sort((left: ReaderCommentLineEntry, right: ReaderCommentLineEntry): number =>
        left.start - right.start || left.end - right.end);
      for (const range of ReaderCommentLine.ranges(document.displayText, block.displayStart, block.displayEnd, entries)) {
        document.commentLines.push(range);
      }
    }
  }

  /** Characters a card-only paragraph may contain besides its bubble: indentation and the bubble's own padding. */
  private static readonly CARD_FILLER: RegExp = /^[\s　 ⁠​]*$/;

  /**
   * Marks the paragraphs that can show a hot-comment card. Only the semantics are recorded here; whether a card is
   * drawn is a layout setting, so turning cards off needs no re-parse and leaves every offset unchanged.
   */
  private static assignCommentCards(document: ReaderV2Document): void {
    if (document.actions.length === 0) return;
    let actionIndex = 0;
    for (const block of document.blocks) {
      if (block.image || block.title) continue;
      // An entry never spans a paragraph break, and one whose bubble is hidden has zero width and may sit exactly
      // on a paragraph edge, so both bounds are inclusive.
      while (actionIndex < document.actions.length && document.actions[actionIndex].displayEnd < block.displayStart) {
        actionIndex++;
      }
      let inBlock = 0;
      let withPreview: ReaderV2InlineAction | null = null;
      let chapterEntry: ReaderV2InlineAction | null = null;
      let rest = '';
      let cursor = block.displayStart;
      for (let index = actionIndex; index < document.actions.length; index++) {
        const action = document.actions[index];
        if (action.displayStart > block.displayEnd) break;
        inBlock++;
        if (action.chapter) chapterEntry = action;
        else if (action.preview) withPreview = action;
        rest += document.displayText.substring(cursor, Math.max(cursor, action.displayStart));
        cursor = Math.max(cursor, action.displayEnd);
      }
      if (!withPreview && !chapterEntry) continue;
      rest += document.displayText.substring(cursor, Math.max(cursor, block.displayEnd));
      if (inBlock === 1 && ReaderV2DocumentParser.CARD_FILLER.test(rest)) {
        block.card = chapterEntry || withPreview;
      } else if (withPreview) {
        // A 本章说 entry inside a paragraph stays a bubble; only paragraph hot comments trail a paragraph.
        block.trailingCard = withPreview;
      }
    }
  }

  private static normalizeSource(source: string): string {
    return source.replace(/\r\n/g, '\n').replace(/\r/g, '\n').replace(/\n{3,}/g, '\n\n');
  }

  private static actionLabel(match: ReaderActionMatch): string {
    // 注释编号就是正文原来的文字，原样显示，正文与加入注释链接以前逐字一致。
    if (EpubNoteLink.isNote(match.data.url)) return match.data.label || EpubNoteLink.ICON_LABEL;
    if (EpubNoteLink.isLink(match.data.url)) return match.data.label;
    const configured = (match.data.label || '').trim();
    const count = configured.match(/(99\+|\d+)\s*$/);
    if (count && count[1]) {
      const raw = count[1];
      const value = raw === '99+' ? 100 : Number.parseInt(raw, 10);
      const displayCount = !Number.isFinite(value) || value <= 0 ? '0' : (value > 99 ? '99+' : `${value}`);
      return ReaderV2DocumentParser.bubbleLabel(displayCount);
    }
    if (/本章说/.test(configured)) return ReaderV2DocumentParser.bubbleLabel('本章说');
    if (/段评|评论|神评论/.test(configured)) return ReaderV2DocumentParser.bubbleLabel('段评');
    return ReaderV2DocumentParser.bubbleLabel(configured || '打开');
  }

  // Non-breaking padding keeps the gap and the bubble with the sentence instead of wrapping on their own.
  private static bubbleLabel(text: string): string {
    return `${ReaderV2InlineAction.LABEL_GAP}${ReaderV2InlineAction.LABEL_PAD}${text}${ReaderV2InlineAction.LABEL_PAD}`;
  }

  /** Source range of the image marker containing `sourceOffset`, or an empty array. */
  static imageRangeContaining(document: ReaderV2Document, sourceOffset: number): number[] {
    for (const image of document.images) {
      if (image.sourceStart >= sourceOffset) break;
      if (sourceOffset < image.sourceEnd) return [image.sourceStart, image.sourceEnd];
    }
    return [];
  }

  private static decorateBlock(block: ReaderV2Block, images: Map<number, ReaderV2ImageRef>,
    headingLevels: Map<string, number>): void {
    if (block.text === ReaderV2DocumentParser.IMAGE_PLACEHOLDER) {
      block.image = images.get(block.displayStart) || null;
      return;
    }
    if (block.title || headingLevels.size === 0) return;
    block.headingLevel = headingLevels.get(block.text.replace(/^[\s\u3000]+|[\s\u3000]+$/g, '')) || 0;
  }

  private static buildBlocks(document: ReaderV2Document, headings: ReaderV2HeadingHint[]): void {
    const text = document.displayText;
    const images = new Map<number, ReaderV2ImageRef>();
    for (const image of document.images) images.set(image.displayStart, image);
    const headingLevels = new Map<string, number>();
    for (const heading of headings) {
      const key = ReaderInvisibleText.visible(heading.text || '').replace(/^[\s\u3000]+|[\s\u3000]+$/g, '');
      if (key && heading.level > 0 && !headingLevels.has(key)) headingLevels.set(key, heading.level);
    }
    let cursor = 0;
    let blockIndex = 0;
    // The chapter title is normally block 0. A volume heading and its cover images (both recognised from the
    // heading hints / image placeholders) may precede it; any other block ends the search.
    let titleOpen = !!document.chapterTitle;
    const separator = /\n+/g;
    let match = separator.exec(text);
    while (match) {
      const end = match.index;
      const blockText = text.substring(cursor, end);
      // A run of source newlines is one semantic paragraph boundary. Empty Text paragraphs used to create
      // their own line box and paragraph gap, so "\n\n" became three independent vertical reservations.
      // Keeping the delimiter in displayText preserves source/TTS offsets while excluding it from geometry.
      if (blockText.length > 0) {
        const sourceStart = document.sourceOffsetForDisplay(cursor);
        const sourceEnd = document.sourceOffsetForDisplay(end);
        const title = titleOpen && blockText.startsWith(document.chapterTitle);
        const block = new ReaderV2Block(`block_${document.chapterIndex}_${blockIndex++}`, blockText,
          cursor, end, sourceStart, sourceEnd, title);
        ReaderV2DocumentParser.decorateBlock(block, images, headingLevels);
        titleOpen = titleOpen && !title && (!!block.image || block.headingLevel > 0);
        document.blocks.push(block);
      }
      cursor = match.index + match[0].length;
      match = separator.exec(text);
    }
    if (cursor < text.length) {
      const blockText = text.substring(cursor);
      const sourceStart = document.sourceOffsetForDisplay(cursor);
      const sourceEnd = document.sourceOffsetForDisplay(text.length);
      const title = titleOpen && blockText.startsWith(document.chapterTitle);
      const block = new ReaderV2Block(`block_${document.chapterIndex}_${blockIndex}`, blockText,
        cursor, text.length, sourceStart, sourceEnd, title);
      ReaderV2DocumentParser.decorateBlock(block, images, headingLevels);
      document.blocks.push(block);
    }
  }

  private static hashIdentity(text: string, chapterIndex: number): string {
    let hash = 2166136261;
    for (let index = 0; index < text.length; index++) {
      hash ^= text.charCodeAt(index);
      hash = Math.imul(hash, 16777619);
    }
    return `reader_document_v2_${chapterIndex}_${text.length}_${hash >>> 0}`;
  }
}
