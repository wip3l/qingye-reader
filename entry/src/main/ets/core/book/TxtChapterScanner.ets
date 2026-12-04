import { TxtChapterMatcher } from './TxtTocRules';

/** 每分出一章调用一次：标题和正文（已去掉首尾空白，可能为空串：标题后紧跟下一个标题）。 */
export type TxtChapterSink = (title: string, body: string) => void;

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
    this.persistCurrent(true);
  }

  private persistCurrent(allowEmptyTitle: boolean): boolean {
    let content = this.bodyParts.join('').trim();
    if (allowEmptyTitle && !this.wordSplit) content = TxtChapterScanner.dropTrailingSeparator(content);
    this.bodyParts = [];
    this.bodyLength = 0;
    if (this.wordSplit) {
      if (!content) return false;
      this.emitted++;
      this.sink(`${this.emitted}. ${TxtChapterScanner.leadSentence(content)}`, content);
      return true;
    }
    if (!content && (!allowEmptyTitle || !this.currentTitle || this.currentHasPersisted)) {
      return false;
    }
    const baseTitle = this.currentTitle || '正文';
    this.emitted++;
    this.sink(this.currentPart > 1 ? `${baseTitle}（${this.currentPart}）` : baseTitle, content);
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
        const persisted = this.persistCurrent(false);
        if (persisted) this.currentPart++;
      }
    }
  }

  private consumeLine(rawLine: string, forceBody: boolean): void {
    const line = rawLine.endsWith('\r') ? rawLine.substring(0, rawLine.length - 1) : rawLine;
    if (this.wordSplit) {
      this.appendBodyText(`${line}\n`);
      // 只在行尾切，不把一句话拦腰截断。
      if (this.bodyLength >= this.matcher.wordsPerChapter) this.persistCurrent(false);
      return;
    }
    const candidate = TxtChapterScanner.normalizeCandidate(line);
    if (forceBody) this.matcher.noteBodyLine();
    if (!forceBody && this.matcher.isTitle(line, candidate)) {
      this.persistCurrent(true);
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

  /** trim() 不去零宽字符：只有格式字符的行先当空行，再套标题规则。 */
  static normalizeCandidate(value: string): string {
    return (value || '').replace(/[\u200B-\u200D\u2060\uFEFF]/g, '').trim();
  }
}
