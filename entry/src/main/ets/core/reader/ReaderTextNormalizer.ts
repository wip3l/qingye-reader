import { ReaderActionMarker } from '@legado/sourceengine';
import { EpubNoteLink } from '../book/EpubNoteLink';
import { ReaderImageMarker } from '../book/ReaderImageMarker';
import { ReaderInvisibleText } from './ReaderInvisibleText';
import { ReaderParagraphIndent, ReaderParagraphIndentMatcher } from './ReaderParagraphIndent';

/**
 * 章节正文归一化（纯逻辑，不依赖 ArkUI）：换行与空白清理、软换行合并、段首缩进、重复标题剥离。
 * 分页偏移以这里的输出为基准，任何规则变化都会让已保存的字符偏移失效，改动前先跑
 * scripts/reader-text-normalizer-check.mjs。
 */
export class ReaderTextNormalizer {
  /** 标题行开头的章节号：第N章/节/回/卷…或 Chapter N。 */
  private static readonly HEADING_PREFIX: RegExp =
    /^(?:第\s*[\d０-９一二三四五六七八九十百千万零〇两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*[章节節回卷集部篇话話幕]|chapter\s*\d+)/i;
  /** 宽松比较标题时忽略的标点。 */
  private static readonly TITLE_PUNCTUATION: RegExp =
    /[!-\/:-@\[-`{-~、。，．：；！？…—–―·‧・“”‘’「」『』《》〈〉【】〔〕（）［］｛｝＂＇｀〜～｜／＼]/g;
  /** 行首的空白，连同夹在其中的不可见字符。只有不可见字符、没有空白时不算，免得白白改动文字偏移。 */
  private static readonly LEADING_SPACE: RegExp =
    new RegExp(`^[${ReaderInvisibleText.CHARS}]*\\s[\\s${ReaderInvisibleText.CHARS}]*`);
  /** 首行以标题开头、后面直接接正文时，只有标题够长才剥离，免得“序”“楔子”截掉正文开头。 */
  private static readonly MIN_PREFIX_TITLE_LENGTH: number = 4;
  /** 标题被书源拆成多行时最多拼几行来比较。 */
  private static readonly MAX_SPLIT_TITLE_LINES: number = 3;

  static isTrimChar(value: string): boolean {
    return value === ' ' || value === '\t' || value === '\n' || value === '\r' ||
      value === '\u00A0' || value === '\u3000' || ReaderInvisibleText.isInvisible(value);
  }

  // 分页/分块起点只跳过换行与零宽字符，保留正文按字符数设置生成的段首缩进。
  static isPageStartTrimChar(value: string): boolean {
    return value === '\n' || value === '\r' || ReaderInvisibleText.isInvisible(value);
  }

  static trim(text: string): string {
    const source = text || '';
    let start = 0;
    let end = source.length;
    while (start < end && ReaderTextNormalizer.isTrimChar(source.charAt(start))) {
      start++;
    }
    while (end > start && ReaderTextNormalizer.isTrimChar(source.charAt(end - 1))) {
      end--;
    }
    return source.substring(start, end);
  }

  /**
   * 一行里看得见的部分：去掉首尾的空白和不可见字符。书源会在段首段末夹零宽字符，判断空行、句末标点、标题时都用它，
   * 不然“。”后面多一个零宽字符就会被当成没说完的半句。
   */
  private static bareLine(line: string): string {
    const source = line || '';
    let start = 0;
    let end = source.length;
    const blank = (char: string): boolean => ReaderInvisibleText.isInvisible(char) || char.trim() === '';
    while (start < end && blank(source.charAt(start))) start++;
    while (end > start && blank(source.charAt(end - 1))) end--;
    return source.substring(start, end);
  }

  /**
   * 正则规则看到的一段，和找命中时一致（ReaderV2Document.bubbleRanges）：评论气泡、行内图片不算正文，
   * 注释编号和书内链接是原来的文字。不然段末挂了气泡的那一段，看段末的规则只上色、不改缩进。
   */
  private static ruleLine(line: string): string {
    if (!ReaderActionMarker.has(line) && line.indexOf(ReaderImageMarker.PREFIX) < 0) {
      return ReaderTextNormalizer.bareLine(ReaderInvisibleText.visible(line));
    }
    let plain = '';
    let cursor = 0;
    while (cursor < line.length) {
      const bounds = ReaderActionMarker.findFirstRawRange(line, cursor);
      if (bounds.length < 2) break;
      const data = ReaderActionMarker.parse(line.substring(bounds[0], bounds[1]));
      plain += line.substring(cursor, bounds[0]);
      if (data && EpubNoteLink.isNote(data.url)) plain += data.label || EpubNoteLink.ICON_LABEL;
      else if (data && EpubNoteLink.isLink(data.url)) plain += data.label;
      cursor = Math.max(cursor + 1, bounds[1]);
    }
    plain += line.substring(cursor);
    let image = plain.indexOf(ReaderImageMarker.PREFIX);
    while (image >= 0) {
      const end = plain.indexOf(ReaderImageMarker.SUFFIX, image);
      if (end < 0) break;
      plain = plain.substring(0, image) + plain.substring(end + ReaderImageMarker.SUFFIX.length);
      image = plain.indexOf(ReaderImageMarker.PREFIX);
    }
    return ReaderTextNormalizer.bareLine(ReaderInvisibleText.visible(plain));
  }

  static normalizeText(text: string): string {
    return ReaderTextNormalizer.trim((text || '')
      .replace(/\r\n/g, '\n')
      .replace(/ /g, ' ')
      .replace(/\n{3,}/g, '\n\n'));
  }

  /**
   * 传入 title 时同时剥离正文开头的重复标题。剥离放在软换行合并之前：标题行没有句末标点，又和较短的
   * 首段一起不足 48 字时会被并成一段，之后就认不出来了。合并前没认出来（如书源把标题拆成了两行）再合并后试一次。
   */
  static normalizeChapterBody(text: string, title: string = '', mergeSoftWraps: boolean = true): string {
    const normalized = ReaderTextNormalizer.normalizeText(text);
    if (!title) {
      return ReaderTextNormalizer.mergeSoftWrappedLines(normalized, mergeSoftWraps);
    }
    const stripped = ReaderTextNormalizer.stripDuplicatedTitle(normalized, title);
    const merged = ReaderTextNormalizer.mergeSoftWrappedLines(stripped, mergeSoftWraps);
    return stripped !== normalized ? merged : ReaderTextNormalizer.stripDuplicatedTitle(merged, title);
  }

  /**
   * 合并断行（替换净化内置规则“合并断行”，默认开）：硬换行拆开的半句接回一段。merge 为 false 时不接，只裁掉每行
   * 首尾空白、把连续空行压成一个，行的划分保持文件原样。
   */
  static mergeSoftWrappedLines(text: string, merge: boolean = true): string {
    if (!text || text.indexOf('\n') < 0) {
      return text;
    }
    const rawLines = text.split('\n');
    const result: string[] = [];
    let current = '';
    for (const rawLine of rawLines) {
      const line = rawLine.trim();
      if (!ReaderTextNormalizer.bareLine(line)) {
        if (current) {
          result.push(current);
          current = '';
        }
        if (result.length > 0 && result[result.length - 1] !== '') {
          result.push('');
        }
        continue;
      }
      if (!current) {
        current = line;
        continue;
      }
      if (merge && ReaderTextNormalizer.shouldMergeSoftLine(current, rawLine)) {
        current += ReaderTextNormalizer.softLineJoiner(current, line) + line;
      } else {
        result.push(current);
        current = line;
      }
    }
    if (current) {
      result.push(current);
    }
    return result.join('\n').replace(/\n{3,}/g, '\n\n').trim();
  }

  static softLineJoiner(previous: string, next: string): string {
    const left = ReaderTextNormalizer.bareLine(previous);
    const right = ReaderTextNormalizer.bareLine(next);
    if (!left || !right || /[-‐‑‒–—]$/.test(left)) {
      return '';
    }
    return /[A-Za-z0-9,.:;\'"）)\]]$/.test(left) && /^[A-Za-z0-9]/.test(right) ? ' ' : '';
  }

  static shouldMergeSoftLine(previous: string, nextRaw: string): boolean {
    const prev = ReaderTextNormalizer.bareLine(previous);
    const next = ReaderTextNormalizer.bareLine(nextRaw);
    if (ReaderActionMarker.has(prev) || ReaderActionMarker.has(next)) {
      return false;
    }
    // 图片标记必须独占一行才会成为图片块；并进相邻段落后只能被当作行内标记隐藏掉。
    if (ReaderImageMarker.isMarker(prev) || ReaderImageMarker.isMarker(next)) {
      return false;
    }
    if (!prev || !next) {
      return false;
    }
    // 章节标题行自成一段，不与下一行合并。
    if (ReaderTextNormalizer.HEADING_PREFIX.test(prev)) {
      return false;
    }
    if (ReaderTextNormalizer.LEADING_SPACE.test(nextRaw)) {
      return false;
    }
    if (/^[第卷章节回番外序楔引]\s*[\d一二三四五六七八九十百千万零〇壹贰叁肆伍陆柒捌玖拾]/.test(next)) {
      return false;
    }
    if (/^[，,。！？!?；;：:、」』”）)]/.test(next)) {
      return true;
    }
    if (/[。！？!?；;」』”）)]$/.test(prev)) {
      return false;
    }
    return prev.length < 48 && next.length < 48;
  }

  /**
   * 智能分段（替换净化内置规则，默认关）：书源把一句话拆成几个段落时接回同一段。和软换行合并不同，这里会跨过
   * 空行，也不看行长，只看上一段有没有说完：
   * - 以逗号、顿号、冒号、分号、破折号这类句中标点结尾，或以“，”这样的逗号加后引号结尾，算没说完；
   * - 不带任何标点结尾的，要够长（短行多半是小标题或分隔），或本身含句中标点，才算没说完；
   * - 下一段以句中/句末标点开头时总是接上。
   * 章节标题、图片、带交互标记（段评等，挂在原段落上）的段落、纯符号的分隔行都不参与。输入应是 normalizeChapterBody
   * 的输出（行已裁掉缩进）；只删换行和空行，不改动文字，所以按非空白字符计数可以在开关前后换算位置。
   */
  static mergeBrokenParagraphs(text: string): string {
    if (!text || text.indexOf('\n') < 0) {
      return text;
    }
    const lines = text.split('\n');
    const result: string[] = [];
    let pendingBlank = false;
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!ReaderTextNormalizer.bareLine(line)) {
        pendingBlank = result.length > 0;
        continue;
      }
      const lastIndex = result.length - 1;
      if (lastIndex >= 0 && ReaderTextNormalizer.continuesParagraph(result[lastIndex], line)) {
        result[lastIndex] += ReaderTextNormalizer.softLineJoiner(result[lastIndex], line) + line;
      } else {
        if (pendingBlank) result.push('');
        result.push(line);
      }
      pendingBlank = false;
    }
    return result.join('\n');
  }

  private static continuesParagraph(previousLine: string, nextLine: string): boolean {
    const previous = ReaderTextNormalizer.bareLine(previousLine);
    const next = ReaderTextNormalizer.bareLine(nextLine);
    if (ReaderActionMarker.has(previous) || ReaderActionMarker.has(next) ||
      ReaderImageMarker.isMarker(previous) || ReaderImageMarker.isMarker(next)) {
      return false;
    }
    if (ReaderTextNormalizer.isHeadingLike(previous) || ReaderTextNormalizer.isHeadingLike(next) ||
      ReaderTextNormalizer.isSeparatorLine(previous) || ReaderTextNormalizer.isSeparatorLine(next)) {
      return false;
    }
    if (/^[，,。！？!?；;：:、…）)」』”’]/.test(next)) {
      return true;
    }
    const opensWithQuote = /^[“「『‘《【（(]/.test(next);
    if (/[，,、：:；;—–\-－（(“「『‘《]$/.test(previous)) {
      return true;
    }
    if (/[，,、][”’」』]$/.test(previous)) {
      return !opensWithQuote;
    }
    // 末尾是文字（汉字、字母、数字）：没写完的半句。短行可能是小标题，只在本身带句中标点时才接。
    if (/[㐀-鿿A-Za-z0-9０-９]$/.test(previous)) {
      if (opensWithQuote) return false;
      return previous.length >= ReaderTextNormalizer.MIN_OPEN_FRAGMENT_LENGTH || /[，,、：:；;]/.test(previous);
    }
    return false;
  }

  /**
   * 正文只增删了空白（换行、空行、段首缩进）时换算位置：数 from 里 offset 之前有多少个非空白字符，返回 to 里
   * 同一个字符的位置。开关智能分段时用它保住阅读位置。
   */
  static mapOffsetAcrossWhitespace(from: string, offset: number, to: string): number {
    const end = Math.max(0, Math.min(offset, from.length));
    let count = 0;
    for (let index = 0; index < end; index++) {
      if (!ReaderTextNormalizer.isTrimChar(from.charAt(index))) count++;
    }
    let position = 0;
    while (position < to.length) {
      if (!ReaderTextNormalizer.isTrimChar(to.charAt(position))) {
        if (count === 0) return position;
        count--;
      }
      position++;
    }
    return to.length;
  }

  /** 智能分段里不带标点结尾的段落至少多长才当作没写完的半句。 */
  private static readonly MIN_OPEN_FRAGMENT_LENGTH: number = 6;

  private static isHeadingLike(line: string): boolean {
    return ReaderTextNormalizer.HEADING_PREFIX.test(line) ||
      /^[第卷章节回番外序楔引尾]\s*[\d一二三四五六七八九十百千万零〇壹贰叁肆伍陆柒捌玖拾]/.test(line) ||
      /^(?:序章|序言|楔子|引子|尾声|后记|番外|终章)(?:$|[\s:：·\-—])/.test(line);
  }

  /** 只有符号的行（***、———、◆◇◆），当作场景分隔。 */
  private static isSeparatorLine(line: string): boolean {
    return !/[㐀-鿿A-Za-z0-9０-９]/.test(line);
  }

  /**
   * matcher 给出按段落开头另设缩进的规则（正则字体规则的“段首缩进”）；没有时所有段落用 indentChars。
   * mergeSoftWraps 与 normalizeChapterBody 的同一个开关：关着时这里也不能把断行接回去。
   */
  static indentChapterBody(text: string, indentChars: number = ReaderParagraphIndent.DEFAULT,
    matcher: ReaderParagraphIndentMatcher | null = null, mergeSoftWraps: boolean = true): string {
    const normalized = ReaderTextNormalizer.normalizeChapterBody(text, '', mergeSoftWraps);
    if (!normalized) {
      return '';
    }
    return normalized
      .split('\n')
      .map((line: string) => ReaderTextNormalizer.indentLine(line, indentChars, matcher))
      .join('\n');
  }

  static indentLine(line: string, indentChars: number = ReaderParagraphIndent.DEFAULT,
    matcher: ReaderParagraphIndentMatcher | null = null): string {
    if (!line || line.trim().length === 0) {
      return line;
    }
    const trimmed = line.trim();
    // 图片标记是结构数据，不是正文段落；添加缩进会被分页器拆成一张不可见的文本页。
    if (ReaderImageMarker.isMarker(trimmed)) {
      return trimmed;
    }
    // 缩进前面夹着不可见字符时也要去掉原来的缩进，不然会缩进两次。
    const content = line.replace(ReaderTextNormalizer.LEADING_SPACE, '');
    const chars = matcher ? matcher.indentFor(ReaderTextNormalizer.ruleLine(content), indentChars) : indentChars;
    return `${'　'.repeat(ReaderParagraphIndent.normalize(chars))}${content}`;
  }

  /**
   * 正文开头重复章节名时剥离。比较时忽略空白、零宽字符和行内交互标记：有的书源用零宽空格代替章节名里的
   * 空格，或者在标题行上挂段评。标题行前面的图片行（如卷首插图）和空行会被跳过并保留。
   * 认作标题行的情况：与标题相同；标题带章节号时只差标点（“第1章：开端”）或只差章节号（“开端”）；
   * 标题被拆成相邻几行（可隔空行）、拼起来符合前面的条件。
   * 首行以标题开头、后面直接接着一句正文时只去掉标题部分，其余作为首段保留。
   */
  static stripDuplicatedTitle(body: string, title: string): string {
    if (!body || !title) {
      return body;
    }
    const wanted = ReaderTextNormalizer.titleKey(title);
    if (!wanted) {
      return body;
    }
    const lines = body.split('\n');
    let index = 0;
    while (index < lines.length && (!lines[index].trim() || ReaderImageMarker.isMarker(lines[index].trim()))) {
      index++;
    }
    if (index >= lines.length) {
      return body;
    }
    let titleEnd = index;
    if (!ReaderTextNormalizer.isTitleLine(lines[index], title)) {
      titleEnd = ReaderTextNormalizer.findSplitTitleEnd(lines, index, title);
    }
    if (titleEnd < 0) {
      const rest = ReaderTextNormalizer.stripTitlePrefix(lines[index], wanted);
      if (!rest) {
        return body;
      }
      lines[index] = rest;
      return ReaderTextNormalizer.trim(lines.join('\n'));
    }
    const rest = lines.slice(titleEnd + 1).join('\n').replace(/^\n+/, '');
    if (index === 0) {
      return ReaderTextNormalizer.trim(rest);
    }
    return ReaderTextNormalizer.trim(`${lines.slice(0, index).join('\n')}\n${rest}`);
  }

  /**
   * 书源把标题拆成几行（如“第235章”一行、“猝不及防的人物”一行，中间可能夹空行）时，返回最后一个标题行的下标；
   * 不是拆开的标题返回 -1。章节号行不会被软换行合并，所以这种情况要在这里认。
   * 每多拼一行，已拼内容都必须是标题的开头部分，拼完还得整体认作标题行，正文首句拼不出完整标题，不会被误剥。
   */
  private static findSplitTitleEnd(lines: string[], start: number, title: string): number {
    const titleKey = ReaderTextNormalizer.titleKey(title);
    const loose = ReaderTextNormalizer.HEADING_PREFIX.test(titleKey);
    const compareKey = (text: string): string => {
      const key = ReaderTextNormalizer.titleKey(text);
      return loose ? key.replace(ReaderTextNormalizer.TITLE_PUNCTUATION, '') : key;
    };
    const wanted = compareKey(title);
    let joined = lines[start];
    let end = start;
    for (let count = 1; count < ReaderTextNormalizer.MAX_SPLIT_TITLE_LINES; count++) {
      const joinedKey = compareKey(joined);
      if (joinedKey.length < 2 || joinedKey.length >= wanted.length || !wanted.startsWith(joinedKey)) {
        return -1;
      }
      let next = end + 1;
      while (next < lines.length && !lines[next].trim()) {
        next++;
      }
      if (next >= lines.length || ReaderImageMarker.isMarker(lines[next].trim())) {
        return -1;
      }
      joined += ` ${lines[next]}`;
      end = next;
      if (ReaderTextNormalizer.isTitleLine(joined, title)) {
        return end;
      }
    }
    return -1;
  }

  private static isTitleLine(line: string, title: string): boolean {
    const lineKey = ReaderTextNormalizer.titleKey(line);
    const titleKey = ReaderTextNormalizer.titleKey(title);
    if (lineKey === titleKey) {
      return true;
    }
    // 宽松比较只用于带章节号的标题：不带章节号的标题可能本身就是一句话，只差句号的首行是正文。
    const prefix = ReaderTextNormalizer.HEADING_PREFIX.exec(titleKey);
    if (!prefix) {
      return false;
    }
    const looseLine = lineKey.replace(ReaderTextNormalizer.TITLE_PUNCTUATION, '');
    const looseTitle = titleKey.replace(ReaderTextNormalizer.TITLE_PUNCTUATION, '');
    if (looseTitle.length > 0 && looseLine === looseTitle) {
      return true;
    }
    // 只差章节号时要求逐字相同（含标点），“他笑了。”这样的首句不会被当成“第3章 他笑了”。
    const bare = titleKey.substring(prefix[0].length).replace(/^[:：、,，.．·\-—_|｜]+/, '');
    return bare.length >= 2 && lineKey === bare;
  }

  /** 行首是标题、后面紧接一句正文时返回去掉标题后的部分（保留其中的交互标记）；否则返回空串。 */
  private static stripTitlePrefix(line: string, key: string): string {
    if (key.length < ReaderTextNormalizer.MIN_PREFIX_TITLE_LENGTH) {
      return '';
    }
    let marker = ReaderActionMarker.findFirstRawRange(line, 0);
    let matched = 0;
    let pos = 0;
    while (pos < line.length && matched < key.length) {
      if (marker.length === 2 && pos >= marker[0]) {
        pos = Math.max(pos, marker[1]);
        marker = ReaderActionMarker.findFirstRawRange(line, pos);
        continue;
      }
      const char = line.charAt(pos);
      pos++;
      if (ReaderTextNormalizer.isTrimChar(char)) {
        continue;
      }
      if (char !== key.charAt(matched)) {
        return '';
      }
      matched++;
    }
    if (matched < key.length) {
      return '';
    }
    const rest = line.substring(pos).replace(/^[\s　:：、,，.．·\-—_|｜]+/, '');
    const plain = ReaderTextNormalizer.trim(ReaderActionMarker.strip(rest));
    // 剩下的得像一句正文：够长且带标点。“第一章 开端了”剩个“了”，说明首行只是碰巧以标题开头。
    return plain.length >= 6 && /[，。！？；…,.!?;]/.test(plain) ? rest : '';
  }

  /**
   * 把正文开头连续的图片行（中间可夹空行）拆出来：返回 [图片行, 其余正文]。开头不是图片时第一项为空串。
   */
  static splitLeadingImages(body: string): string[] {
    const lines = (body || '').split('\n');
    let index = 0;
    let lastImage = -1;
    while (index < lines.length && (!lines[index].trim() || ReaderImageMarker.isMarker(lines[index].trim()))) {
      if (lines[index].trim()) lastImage = index;
      index++;
    }
    if (lastImage < 0) {
      return ['', body || ''];
    }
    const images = lines.slice(0, lastImage + 1).map((line: string): string => line.trim())
      .filter((line: string): boolean => line.length > 0);
    // 只去掉开头的换行：正文已经缩进过，段首的全角空格要保留。
    return [images.join('\n\n'), lines.slice(lastImage + 1).join('\n').replace(/^\n+/, '')];
  }

  /** 两个标题去掉空白、零宽字符和交互标记后是否相同。 */
  static sameTitle(a: string, b: string): boolean {
    const key = ReaderTextNormalizer.titleKey(a);
    return key.length > 0 && key === ReaderTextNormalizer.titleKey(b);
  }

  /** 标题比较用的键：去掉交互标记和所有空白、零宽字符。 */
  private static titleKey(text: string): string {
    const plain = ReaderActionMarker.strip(text || '');
    let key = '';
    for (let index = 0; index < plain.length; index++) {
      const char = plain.charAt(index);
      if (!ReaderTextNormalizer.isTrimChar(char)) {
        key += char;
      }
    }
    return key;
  }

  /**
   * 把 [rawStart, rawEnd) 追加为一页；页首保留已有缩进，不给段落续行补缩进。
   * 裁掉首部换行与零宽字符、尾部空白；裁完为空则不追加。
   */
  static pushPage(source: string, rawStart: number, rawEnd: number, pages: string[], starts: number[],
    ends: number[]): void {
    let pageStart = Math.max(0, Math.min(rawStart, source.length));
    let pageEnd = Math.max(pageStart, Math.min(rawEnd, source.length));
    while (pageStart < pageEnd && ReaderTextNormalizer.isPageStartTrimChar(source.charAt(pageStart))) {
      pageStart++;
    }
    while (pageEnd > pageStart && ReaderTextNormalizer.isTrimChar(source.charAt(pageEnd - 1))) {
      pageEnd--;
    }
    const pageText = source.substring(pageStart, pageEnd);
    if (!pageText) {
      return;
    }
    pages.push(pageText);
    starts.push(pageStart);
    ends.push(pageEnd);
  }
}
