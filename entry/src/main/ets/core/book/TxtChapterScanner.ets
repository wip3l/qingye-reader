import { TxtChapterMatcher } from './TxtTocRules';

/**
 * 每分出一章调用一次：标题和正文（已去掉首尾空白，可能为空串：标题后紧跟下一个标题），以及所在卷的卷名
 * （不在任何卷里为空串，见 TxtChapterScanner.isVolumeTitle）。
 */
export type TxtChapterSink = (title: string, body: string, volume: string) => void;

/**
 * 按目录规则逐行切分 TXT。调用方把解码后的文本按块依次 feed，最后 finish；全程同步，
 * 导入时在 TaskPool 里跑（见 TxtScanTask），目录规则预览也用它，保证预览看到的就是应用后的结果。
 */
export class TxtChapterScanner {
  /** 单章正文上限，超过就拆出“（2）”续篇。 */
  static readonly MAX_CHAPTER_CHARS: number = 32 * 1024;

  private readonly matcher: TxtChapterMatcher;
  private readonly sink: TxtChapterSink;
  private readonly wordSplit: boolean;
  private currentTitle: string = '';
  private currentPart: number = 1;
  private currentHasPersisted: boolean = false;
  private emitted: number = 0;
  private bodyParts: string[] = [];
  private bodyLength: number = 0;
  private carry: string = '';
  private carryIsBody: boolean = false;
  private firstChunk: boolean = true;
  /** 当前所在的卷：认出卷标题后，之后的章节都属于这一卷，直到下一个卷标题。 */
  private volume: string = '';

  constructor(matcher: TxtChapterMatcher, sink: TxtChapterSink) {
    this.matcher = matcher;
    this.sink = sink;
    this.wordSplit = matcher.isWordSplit();
  }

  /** 送入下一块解码后的文本；块尾不完整的一行留到下一块。 */
  feed(decoded: string): void {
    let chunk = decoded;
    if (this.firstChunk) {
      chunk = chunk.replace(/^\uFEFF/, '');
      this.firstChunk = false;
    }
    const text = this.carry + chunk;
    let lineStart = 0;
    let lineEnd = text.indexOf('\n', lineStart);
    while (lineEnd >= 0) {
      this.consumeLine(text.substring(lineStart, lineEnd), this.carryIsBody && lineStart === 0);
      this.carryIsBody = false;
      lineStart = lineEnd + 1;
      lineEnd = text.indexOf('\n', lineStart);
    }
    this.carry = text.substring(lineStart);
    // 没有换行的超长“行”不能一直攒着：按单章上限截成正文，后半段不再当标题候选。
    while (this.carry.length > TxtChapterScanner.MAX_CHAPTER_CHARS) {
      this.appendBodyText(this.carry.substring(0, TxtChapterScanner.MAX_CHAPTER_CHARS));
      this.carry = this.carry.substring(TxtChapterScanner.MAX_CHAPTER_CHARS);
      this.carryIsBody = true;
    }
  }

  /** 文件读完：tail 是解码器冲出的最后几个字符。 */
  finish(tail: string): void {
    this.carry += tail;
    if (this.carry || this.carryIsBody) {
      this.consumeLine(this.carry, this.carryIsBody);
    }
    this.carry = '';
    this.persistCurrent(true, null);
  }

  /**
   * 卷标题：「第X卷/部/集/册」「卷X」「上卷」「Volume 3」之类，后面可以跟卷名。卷标题紧跟着章节标题
   * （而不是另一个卷标题，那是按卷、按集分的章）时它是一卷的开头：没有正文就不单独成章，卷名记在后面的章节上。
   */
  static isVolumeTitle(title: string): boolean {
    return /^(?:第\s*[\dO零〇一两二三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟萬]{1,12}\s*[卷部集册]|卷\s*[\d零〇一两二三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟萬]{1,12}|[上中下]\s*[卷部册]|(?:volume|book)\s+[0-9ivxlcdm]+)(?=$|[\s：:、._—-])/i
      .test(title);
  }

  /** next 是紧接着的下一个章节标题；拆续篇或文件读完时为 null。 */
  private persistCurrent(allowEmptyTitle: boolean, next: string | null): boolean {
    let content = this.bodyParts.join('').trim();
    if (allowEmptyTitle && !this.wordSplit) content = TxtChapterScanner.dropTrailingSeparator(content);
    this.bodyParts = [];
    this.bodyLength = 0;
    if (this.wordSplit) {
      if (!content) return false;
      this.emitted++;
      this.sink(`${this.emitted}. ${TxtChapterScanner.leadSentence(content)}`, content, '');
      return true;
    }
    if (!content && (!allowEmptyTitle || !this.currentTitle || this.currentHasPersisted)) {
      return false;
    }
    if (next !== null && this.currentPart === 1 && !this.currentHasPersisted &&
      TxtChapterScanner.isVolumeTitle(this.currentTitle) && !TxtChapterScanner.isVolumeTitle(next)) {
      this.volume = this.currentTitle;
      if (!content) {
        this.currentHasPersisted = true;
        return false;
      }
    }
    const baseTitle = this.currentTitle || '正文';
    this.emitted++;
    this.sink(this.currentPart > 1 ? `${baseTitle}（${this.currentPart}）` : baseTitle, content, this.volume);
    this.currentHasPersisted = true;
    return true;
  }

  private appendBodyText(text: string): void {
    let remaining = text;
    while (remaining.length > 0) {
      const capacity = Math.max(1, TxtChapterScanner.MAX_CHAPTER_CHARS - this.bodyLength);
      const take = Math.min(capacity, remaining.length);
      this.bodyParts.push(remaining.substring(0, take));
      this.bodyLength += take;
      remaining = remaining.substring(take);
      if (this.bodyLength >= TxtChapterScanner.MAX_CHAPTER_CHARS) {
        const persisted = this.persistCurrent(false, null);
        if (persisted) this.currentPart++;
      }
    }
  }

  private consumeLine(rawLine: string, forceBody: boolean): void {
    const line = rawLine.endsWith('\r') ? rawLine.substring(0, rawLine.length - 1) : rawLine;
    if (this.wordSplit) {
      this.appendBodyText(`${line}\n`);
      // 只在行尾切，不把一句话拦腰截断。
      if (this.bodyLength >= this.matcher.wordsPerChapter) this.persistCurrent(false, null);
      return;
    }
    const candidate = TxtChapterScanner.normalizeCandidate(line);
    if (forceBody) this.matcher.noteBodyLine();
    if (!forceBody && this.matcher.isTitle(line, candidate)) {
      this.persistCurrent(true, candidate);
      this.currentTitle = candidate;
      this.currentPart = 1;
      this.currentHasPersisted = false;
    } else {
      this.appendBodyText(`${line}\n`);
    }
  }

  /** 章末那条把下一章隔开的长分隔线（──── 之类）不算正文。 */
  static dropTrailingSeparator(content: string): string {
    const lastBreak = content.lastIndexOf('\n');
    const lastLine = TxtChapterScanner.normalizeCandidate(content.substring(lastBreak + 1));
    if (!TxtChapterMatcher.isSeparatorLine(lastLine)) return content;
    return lastBreak < 0 ? '' : content.substring(0, lastBreak).trim();
  }

  /** 按字数分章时的章节标题：取章首第一句，过长截断。 */
  static leadSentence(content: string): string {
    const text = content.replace(/^[\s\u3000]+/, '');
    const end = text.search(/[。！？!?…\n]/);
    let sentence = (end > 0 ? text.substring(0, end) : text).replace(/\s+/g, ' ').trim();
    if (sentence.length > 18) sentence = `${sentence.substring(0, 18)}…`;
    return sentence || '正文';
  }

  /**
   * 重新切章后，旧章节各自对应的新序号（书签、划线、阅读进度据此挪动）：按顺序找章名相同的新章节，
   * 每次最多往后看 LOOKAHEAD 章；对不上为 -1。
   */
  static remapByTitle(oldTitles: string[], newTitles: string[]): number[] {
    const LOOKAHEAD = 8;
    const result: number[] = [];
    let cursor = 0;
    for (const title of oldTitles) {
      let found = -1;
      for (let j = cursor; j < newTitles.length && j < cursor + LOOKAHEAD; j++) {
        if (newTitles[j] === title) {
          found = j;
          break;
        }
      }
      result.push(found);
      if (found >= 0) cursor = found + 1;
    }
    // 不再单独成章的卷标题落到下一章（本卷第一章）上。
    for (let i = result.length - 2; i >= 0; i--) {
      if (result[i] < 0 && result[i + 1] >= 0 && TxtChapterScanner.isVolumeTitle(oldTitles[i])) result[i] = result[i + 1];
    }
    return result;
  }

  /** trim() 不去零宽字符：只有格式字符的行先当空行，再套标题规则。 */
  static normalizeCandidate(value: string): string {
    return (value || '').replace(/[\u200B-\u200D\u2060\uFEFF]/g, '').trim();
  }
}
