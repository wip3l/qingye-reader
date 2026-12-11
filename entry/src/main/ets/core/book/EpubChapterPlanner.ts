import { EpubConvertResult, EpubHeading, EpubHtmlConverter } from './EpubHtmlConverter';

/** 目录中的一个条目：指向某个 spine 文件，可带锚点。 */
export class EpubTocEntry {
  /** 为空时是只有名字、不指向页面的卷标签（导航文档里 <li><span>卷名</span><ol>…）。 */
  path: string = '';
  fragment: string = '';
  title: string = '';
  /** 在目录树里的层级，顶层为 0。 */
  depth: number = 0;
  /** 下面还有子条目：这一条是卷（部、集），不是章。见 markVolumes。 */
  isVolume: boolean = false;
  /** 所在卷的名字，多层时用“ · ”连起来；卷条目是它自己这一卷。不在任何卷里为空。 */
  volume: string = '';
}

/** 章节正文的来源片段：某个文件中 [startId, endId) 之间的内容，空 id 表示文件开头/结尾。 */
export class EpubChapterSegment {
  path: string = '';
  startId: string = '';
  endId: string = '';
}

/** 同一个 spine 文件按目录锚点切出的一段；title 为空表示这段不对应任何目录条目。 */
export class EpubFileCut {
  startId: string = '';
  endId: string = '';
  title: string = '';
  /** 对应目录条目的 volume / isVolume（见 EpubTocEntry）。 */
  volume: string = '';
  isVolume: boolean = false;
}

export class EpubPlannedChapter {
  title: string = '';
  segments: EpubChapterSegment[] = [];
  headings: EpubHeading[] = [];
  content: string = '';
  /** 正文长度（轻量扫描的片段按估计值计），合并无目录片段时据此判断是否超长。 */
  contentLength: number = 0;
  /** content 是不是完整正文；有片段只做了轻量扫描时为假、content 为空，正文到阅读或后台补齐时再转换。 */
  contentExact: boolean = true;
  imageOnly: boolean = false;
  /** 未进入目录、因为过长而从上一章拆出的续篇序号（1 表示不是续篇）。 */
  part: number = 1;
  baseTitle: string = '';
  /** 所在卷（见 EpubTocEntry.volume）；写进章节时只在卷变化处记一次，见 volumeMarkAt。 */
  volume: string = '';
  /** 并进本章、不再单独成章的卷标题页所在文件；重新解析时旧进度在这些文件上的落到本章。 */
  aliasPaths: string[] = [];
}

/** 章节在目录分卷里的标记：start 非空时本章是这一卷的第一章；end 为真时本章起不再属于上一卷。 */
export class EpubVolumeMark {
  start: string = '';
  end: boolean = false;
}

/**
 * 以目录为准把 spine 切成章节：
 * - 一个文件里有多个目录锚点时按锚点拆成多章；
 * - 目录没有提到的文件（被拆分工具切开的长章节、插图页）并入前一章；
 * - 完全没有目录时退回"一个文件一章"。
 */
export class EpubChapterPlanner {
  /** 合并无目录条目的文件时，单章正文的长度上限；超过后另起续篇，避免目录残缺的书变成一个巨型章节。 */
  static readonly MAX_MERGED_CHAPTER_CHARS: number = 120000;
  static readonly VARIABLE_KEY: string = 'epubSegments';
  private static readonly HEADINGS_KEY: string = 'epubHeadings';
  private static readonly MAX_CHAPTER_HEADINGS: number = 64;

  chapters: EpubPlannedChapter[] = [];
  spineFileCount: number = 0;
  imageOnlyFileCount: number = 0;
  private hasToc: boolean = false;
  private fileHasContent: boolean = false;
  private fileImageOnly: boolean = true;
  /** 跳过的卷标题页：等下一章建出来时记到它身上。 */
  private pendingVolumeTitle: string = '';
  private pendingVolume: string = '';
  private pendingAliases: string[] = [];

  constructor(hasToc: boolean) {
    this.hasToc = hasToc;
  }

  /** 卷与卷之间、多层卷名之间的连接符。 */
  static readonly VOLUME_JOINER: string = ' · ';
  private static readonly VOLUME_KEY: string = 'volume';
  private static readonly VOLUME_END_KEY: string = 'volumeEnd';

  static parseNavToc(html: string, baseDir: string, containerRoot: string = ''): EpubTocEntry[] {
    const source = html || '';
    const nav = /<nav\b[^>]*(?:epub:type\s*=\s*["'][^"']*\btoc\b[^"']*["']|role\s*=\s*["']doc-toc["'])[^>]*>([\s\S]*?)<\/nav>/i
      .exec(source);
    const scope = nav ? nav[1] : source;
    const entries: EpubTocEntry[] = [];
    // 按 <ol>/<ul> 的嵌套算层级；<li> 里不带链接的 <span> 是只有名字的卷标签。
    const token = /<(?:ol|ul)\b[^>]*>|<\/(?:ol|ul)\s*>|<a\b([^>]*)>([\s\S]*?)<\/a\s*>|<li\b[^>]*>\s*<span\b[^>]*>((?:(?!<a\b)[\s\S])*?)<\/span\s*>/gi;
    let lists = 0;
    let match = token.exec(scope);
    while (match) {
      const text = match[0];
      const depth = Math.max(0, lists - 1);
      if (/^<\//.test(text)) {
        lists = Math.max(0, lists - 1);
      } else if (/^<(?:ol|ul)\b/i.test(text)) {
        lists++;
      } else if (match[3] !== undefined) {
        EpubChapterPlanner.pushVolumeLabel(entries, EpubHtmlConverter.inlineText(match[3]), depth);
      } else {
        const href = EpubHtmlConverter.decodeEntities(EpubHtmlConverter.findHtmlAttribute(`<a ${match[1]}>`, ['href']));
        const title = EpubHtmlConverter.inlineText(match[2]);
        if (href) {
          EpubChapterPlanner.pushTocEntry(entries, href, title, baseDir, containerRoot, depth);
        } else {
          EpubChapterPlanner.pushVolumeLabel(entries, title, depth);
        }
      }
      match = token.exec(scope);
    }
    EpubChapterPlanner.markVolumes(entries);
    return entries;
  }

  static parseNcxToc(ncx: string, baseDir: string, containerRoot: string = ''): EpubTocEntry[] {
    const source = ncx || '';
    const mapStart = source.search(/<navMap\b/i);
    const scope = mapStart >= 0 ? source.substring(mapStart) : source;
    const entries: EpubTocEntry[] = [];
    // 逐个匹配 navLabel + content 对，而不是整个 navPoint：嵌套的 navPoint 无法用非贪婪正则配对。
    // 层级按途经的 <navPoint> 开闭标签计数。
    const token =
      /<navPoint\b[^>]*>|<\/navPoint\s*>|<navLabel\b[^>]*>\s*<text\b[^>]*>([\s\S]*?)<\/text>\s*<\/navLabel>\s*<content\b([^>]*)>/gi;
    let points = 0;
    let match = token.exec(scope);
    while (match) {
      const text = match[0];
      if (/^<\/navPoint/i.test(text)) {
        points = Math.max(0, points - 1);
      } else if (/^<navPoint\b/i.test(text)) {
        points++;
      } else {
        const src = EpubHtmlConverter.decodeEntities(
          EpubHtmlConverter.findHtmlAttribute(`<content ${match[2]}>`, ['src']));
        EpubChapterPlanner.pushTocEntry(entries, src, EpubHtmlConverter.inlineText(match[1]), baseDir, containerRoot,
          Math.max(0, points - 1));
      }
      match = token.exec(scope);
    }
    EpubChapterPlanner.markVolumes(entries);
    return entries;
  }

  private static pushTocEntry(entries: EpubTocEntry[], href: string, title: string, baseDir: string,
    containerRoot: string, depth: number = 0): void {
    if (!href || !title || /^[a-z][a-z0-9+.-]*:/i.test(href)) return;
    const path = EpubHtmlConverter.resolvePath(baseDir, href, containerRoot);
    if (!path) return;
    const entry = new EpubTocEntry();
    entry.path = path;
    entry.fragment = EpubHtmlConverter.fragmentOf(href);
    entry.title = title;
    entry.depth = depth;
    entries.push(entry);
  }

  private static pushVolumeLabel(entries: EpubTocEntry[], title: string, depth: number): void {
    if (!title) return;
    const entry = new EpubTocEntry();
    entry.title = title;
    entry.depth = depth;
    entries.push(entry);
  }

  /**
   * 按层级标出卷：下面还有子条目的是卷，卷名记到卷里每个条目上（多层卷用“ · ”连起来）。
   * 只有一个顶层卷、几乎把全书都包在里面时，它是书名或“正文”这类外壳，提一层、不算卷。
   * 只有名字的卷标签如果下面没有子条目，就没有用处，直接去掉。
   */
  static markVolumes(entries: EpubTocEntry[]): void {
    const total = entries.length;
    const flagVolumes = (): void => {
      for (let i = 0; i < total; i++) {
        entries[i].isVolume = i + 1 < total && entries[i + 1].depth > entries[i].depth;
      }
    };
    flagVolumes();
    for (let round = 0; round < 3 && total > 0; round++) {
      let top = entries[0].depth;
      for (const entry of entries) top = Math.min(top, entry.depth);
      let wrapper = -1;
      let topVolumes = 0;
      for (let i = 0; i < total; i++) {
        if (entries[i].depth !== top || !entries[i].isVolume) continue;
        topVolumes++;
        wrapper = i;
      }
      if (topVolumes !== 1) break;
      let end = wrapper + 1;
      while (end < total && entries[end].depth > top) end++;
      if ((end - wrapper - 1) * 10 < total * 8) break;
      for (let i = wrapper + 1; i < end; i++) entries[i].depth--;
      flagVolumes();
    }
    const stack: EpubTocEntry[] = [];
    for (const entry of entries) {
      while (stack.length > 0 && stack[stack.length - 1].depth >= entry.depth) stack.pop();
      const parents = stack.map((parent: EpubTocEntry): string => parent.title);
      if (entry.isVolume) {
        parents.push(entry.title);
        stack.push(entry);
      }
      entry.volume = parents.join(EpubChapterPlanner.VOLUME_JOINER);
    }
    for (let i = entries.length - 1; i >= 0; i--) {
      if (!entries[i].path && !entries[i].isVolume) entries.splice(i, 1);
    }
  }

  /** 把目录条目按文件分组，保持目录顺序。只有名字的卷标签不指向文件，不在其中。 */
  static groupTocByPath(entries: EpubTocEntry[]): Map<string, EpubTocEntry[]> {
    const grouped = new Map<string, EpubTocEntry[]>();
    // 按“文件 + 锚点 + 层级”去重；单文件上千个目录条目时逐个比较会变成平方级。
    // 卷和卷内第一章常指向同一位置，层级不同都留下，planFileCuts 据此用章名、把卷名记进 volume。
    const seen = new Set<string>();
    for (const entry of entries) {
      if (!entry.path) continue;
      const key = `${entry.path}#${entry.fragment}#${entry.depth}`;
      if (seen.has(key)) continue;
      seen.add(key);
      const list = grouped.get(entry.path);
      if (list) {
        list.push(entry);
      } else {
        grouped.set(entry.path, [entry]);
      }
    }
    return grouped;
  }

  /** 按目录锚点把一个文件的 body 切成若干段。没有目录条目时整个文件是一段无标题内容。 */
  static planFileCuts(body: string, entries: EpubTocEntry[]): EpubFileCut[] {
    const ids: string[] = [];
    const titles: string[] = [];
    const offsets: number[] = [];
    const owners: EpubTocEntry[] = [];
    for (const entry of entries) {
      let offset = entry.fragment ? EpubHtmlConverter.findAnchorOffset(body, entry.fragment) : 0;
      // 第一个条目的锚点找不到时仍然从文件开头起算，后续找不到的条目无法定位，只能忽略。
      if (offset < 0) {
        if (offsets.length > 0) continue;
        offset = 0;
      }
      if (offsets.length > 0 && offset <= offsets[offsets.length - 1]) {
        const last = titles.length - 1;
        if (offset === offsets[last] && owners[last].isVolume && entry.depth > owners[last].depth) {
          // 卷和卷内第一章指向同一位置：卷名已经记在 volume 里，这一段用章名。
          titles[last] = entry.title;
          owners[last] = entry;
        } else if (offset === offsets[last] && entry.title !== titles[last] &&
          !titles[last].includes(entry.title) && titles[last].length + entry.title.length < 60) {
          // 同一位置的两个同级条目：合成一个标题，而不是丢掉其中一个。
          titles[last] = `${titles[last]} ${entry.title}`;
        }
        continue;
      }
      offsets.push(offset);
      ids.push(offset > 0 ? entry.fragment : '');
      titles.push(entry.title);
      owners.push(entry);
    }
    const cuts: EpubFileCut[] = [];
    if (offsets.length === 0) {
      cuts.push(new EpubFileCut());
      return cuts;
    }
    if (offsets[0] > 0) {
      // 第一个锚点之前的内容属于上一章的结尾（或者是空的包装标签）。
      const leading = new EpubFileCut();
      leading.endId = ids[0];
      cuts.push(leading);
    }
    for (let index = 0; index < offsets.length; index++) {
      const cut = new EpubFileCut();
      cut.startId = ids[index];
      cut.endId = index + 1 < ids.length ? ids[index + 1] : '';
      cut.title = titles[index];
      cut.volume = owners[index].volume;
      cut.isVolume = owners[index].isVolume;
      cuts.push(cut);
    }
    return cuts;
  }

  beginFile(): void {
    this.fileHasContent = false;
    this.fileImageOnly = true;
  }

  endFile(): void {
    if (!this.fileHasContent) return;
    this.spineFileCount++;
    if (this.fileImageOnly) this.imageOnlyFileCount++;
  }

  /**
   * 追加一段已转换的内容。title 为空表示没有对应的目录条目；这种情况下需要独立成章时，
   * 依次使用正文的第一个标题和 fallbackTitle（文档 <title>）取名。
   */
  addPiece(path: string, startId: string, endId: string, title: string, converted: EpubConvertResult,
    fallbackTitle: string = '', volume: string = '', isVolume: boolean = false): void {
    const content = converted.contentExact ? converted.content : '';
    const length = EpubConvertResult.lengthOf(converted);
    if (length <= 0) {
      if (isVolume && this.hasToc) this.holdVolume(path, title, volume);
      return;
    }
    const imageOnly = !converted.hasText;
    this.fileHasContent = true;
    if (!imageOnly) this.fileImageOnly = false;
    if (isVolume && this.hasToc && EpubChapterPlanner.isTitleOnly(title, converted, length)) {
      // 只印着卷名的卷标题页不单独成章：卷名在目录里是卷头，在正文里排在本卷第一章开头。
      this.holdVolume(path, title, volume);
      return;
    }
    if (!title && this.pendingVolume) {
      // 卷标题页之后、目录里没有的内容（卷首语等）：作为本卷的第一章。
      title = converted.headingText || this.pendingVolumeTitle;
      volume = this.pendingVolume;
    }

    const segment = new EpubChapterSegment();
    segment.path = path;
    segment.startId = startId;
    segment.endId = endId;

    const previous = this.chapters.length > 0 ? this.chapters[this.chapters.length - 1] : null;
    if (!title && this.hasToc && previous) {
      if (previous.contentLength + length <= EpubChapterPlanner.MAX_MERGED_CHAPTER_CHARS) {
        previous.segments.push(segment);
        EpubChapterPlanner.appendHeadings(previous, converted.headings);
        EpubChapterPlanner.appendContent(previous, content, length, converted.contentExact);
        previous.imageOnly = previous.imageOnly && imageOnly;
        return;
      }
      const continued = new EpubPlannedChapter();
      continued.baseTitle = previous.baseTitle;
      continued.part = previous.part + 1;
      continued.title = `${continued.baseTitle}（${continued.part}）`;
      continued.volume = previous.volume;
      continued.segments.push(segment);
      EpubChapterPlanner.appendHeadings(continued, converted.headings);
      EpubChapterPlanner.appendContent(continued, content, length, converted.contentExact);
      continued.imageOnly = imageOnly;
      this.chapters.push(continued);
      return;
    }

    const chapter = new EpubPlannedChapter();
    let name = title || converted.headingText || fallbackTitle;
    if (!name) {
      name = this.chapters.length === 0 && imageOnly ? '封面' : `第${this.chapters.length + 1}节`;
    }
    chapter.title = name;
    chapter.baseTitle = name;
    chapter.volume = volume;
    chapter.aliasPaths = this.pendingAliases;
    this.pendingAliases = [];
    this.pendingVolume = '';
    this.pendingVolumeTitle = '';
    chapter.segments.push(segment);
    EpubChapterPlanner.appendHeadings(chapter, converted.headings);
    EpubChapterPlanner.appendContent(chapter, content, length, converted.contentExact);
    chapter.imageOnly = imageOnly;
    this.chapters.push(chapter);
  }

  private holdVolume(path: string, title: string, volume: string): void {
    if (path && this.pendingAliases.indexOf(path) < 0) this.pendingAliases.push(path);
    this.pendingVolumeTitle = title;
    this.pendingVolume = volume;
  }

  /** 片段里只有卷名（加上作者、“上部”之类的寥寥几个字），没有插图。 */
  private static isTitleOnly(title: string, converted: EpubConvertResult, length: number): boolean {
    if (!converted.hasText || converted.imagePaths.length > 0 || converted.backgroundPaths.length > 0) return false;
    return length <= title.replace(/\s+/g, '').length + 24;
  }

  /**
   * 卷名只记在每卷第一章上（与书源目录一致，见 BookChapter.volumeTitleOf）；卷后面跟着不属于任何卷的章节
   * （完结感言、番外）时，在第一章上记卷结束，目录据此不把它们折进上一卷。
   */
  static volumeMarkAt(chapters: EpubPlannedChapter[], index: number): EpubVolumeMark {
    const mark = new EpubVolumeMark();
    const volume = chapters[index].volume;
    const previous = index > 0 ? chapters[index - 1].volume : '';
    if (volume && volume !== previous) mark.start = volume;
    if (!volume && previous) mark.end = true;
    return mark;
  }

  /** 拼接方式与 LocalChapterContentLoader.load 一致；有一段不是完整正文，整章就只记长度。 */
  private static appendContent(chapter: EpubPlannedChapter, content: string, length: number,
    exact: boolean): void {
    const first = chapter.contentLength <= 0;
    chapter.contentLength += first ? length : length + 2;
    chapter.contentExact = chapter.contentExact && exact;
    chapter.content = !chapter.contentExact ? '' : first ? content : `${chapter.content}\n\n${content}`;
  }

  /** 少量封面/插图页不应把整本书识别为漫画：长篇要求 ≥3 个纯图文件且占比 ≥80%，两个文件的短篇必须全部为纯图。 */
  isComicDominant(): boolean {
    return (this.spineFileCount === 2 && this.imageOnlyFileCount === 2) ||
      (this.imageOnlyFileCount >= 3 && this.imageOnlyFileCount * 100 >= this.spineFileCount * 80);
  }

  private static appendHeadings(chapter: EpubPlannedChapter, headings: EpubHeading[]): void {
    for (const heading of headings) {
      if (chapter.headings.length >= EpubChapterPlanner.MAX_CHAPTER_HEADINGS) return;
      chapter.headings.push(heading);
    }
  }

  /** 章节的 variable：正文来源片段、章内标题（阅读器据此排标题样式），以及分卷标记（见 volumeMarkAt）。 */
  static encodeVariable(segments: EpubChapterSegment[], headings: EpubHeading[] = [],
    mark: EpubVolumeMark | null = null): string {
    const holder: Record<string, Object> = {};
    holder[EpubChapterPlanner.VARIABLE_KEY] = segments.map((segment: EpubChapterSegment): string[] =>
      [segment.path, segment.startId, segment.endId]);
    if (headings.length > 0) {
      holder[EpubChapterPlanner.HEADINGS_KEY] = headings.map((heading: EpubHeading): string[] =>
        [`${heading.level}`, heading.text]);
    }
    if (mark && mark.start) holder[EpubChapterPlanner.VOLUME_KEY] = mark.start;
    if (mark && mark.end) holder[EpubChapterPlanner.VOLUME_END_KEY] = true;
    return JSON.stringify(holder);
  }

  static decodeHeadings(variable: string): EpubHeading[] {
    const result: EpubHeading[] = [];
    if (!variable || variable.indexOf(EpubChapterPlanner.HEADINGS_KEY) < 0) return result;
    try {
      const holder = JSON.parse(variable) as Record<string, string[][]>;
      const list = holder[EpubChapterPlanner.HEADINGS_KEY];
      if (!Array.isArray(list)) return result;
      for (const item of list) {
        if (!Array.isArray(item) || typeof item[1] !== 'string' || !item[1]) continue;
        const level = parseInt(`${item[0]}`, 10);
        if (!(level >= 1 && level <= 6)) continue;
        const heading = new EpubHeading();
        heading.level = level;
        heading.text = item[1];
        result.push(heading);
      }
    } catch (_) {
    }
    return result;
  }

  static decodeSegments(variable: string): EpubChapterSegment[] {
    const result: EpubChapterSegment[] = [];
    if (!variable || variable.indexOf(EpubChapterPlanner.VARIABLE_KEY) < 0) return result;
    try {
      const holder = JSON.parse(variable) as Record<string, string[][]>;
      const list = holder[EpubChapterPlanner.VARIABLE_KEY];
      if (!Array.isArray(list)) return result;
      for (const item of list) {
        if (!Array.isArray(item) || typeof item[0] !== 'string' || !item[0]) continue;
        const segment = new EpubChapterSegment();
        segment.path = item[0];
        segment.startId = typeof item[1] === 'string' ? item[1] : '';
        segment.endId = typeof item[2] === 'string' ? item[2] : '';
        result.push(segment);
      }
    } catch (_) {
    }
    return result;
  }

  /**
   * 重新解析后，旧章节各自对应的新序号（书签、划线据此挪动）：先找正文从同一位置（文件 + 起始锚点）开始的新章节，
   * 再按所在文件找（见 chapterIndexForPath）；都找不到为 -1。
   */
  static remapChapterIndexes(oldVariables: string[], oldPaths: string[], chapters: EpubPlannedChapter[]): number[] {
    const starts = new Map<string, number>();
    for (let index = chapters.length - 1; index >= 0; index--) {
      const first = chapters[index].segments.length > 0 ? chapters[index].segments[0] : null;
      if (first) starts.set(`${first.path}#${first.startId}`, index);
    }
    const result: number[] = [];
    for (let index = 0; index < oldPaths.length; index++) {
      const segments = EpubChapterPlanner.decodeSegments(oldVariables[index] || '');
      const exact = segments.length > 0 ? starts.get(`${segments[0].path}#${segments[0].startId}`) : undefined;
      result.push(exact !== undefined ? exact : EpubChapterPlanner.chapterIndexForPath(chapters,
        segments.length > 0 ? segments[0].path : oldPaths[index]));
    }
    return result;
  }

  /**
   * 重新解析后旧的章节序号不再有效：按旧章节所在的文件找到新的章节序号，找不到返回 -1。
   */
  static chapterIndexForPath(chapters: EpubPlannedChapter[], path: string): number {
    const target = EpubHtmlConverter.withoutFragment(path || '');
    if (!target) return -1;
    for (let index = 0; index < chapters.length; index++) {
      if (chapters[index].segments.length > 0 && chapters[index].segments[0].path === target) return index;
    }
    for (let index = 0; index < chapters.length; index++) {
      if (chapters[index].segments.some((segment: EpubChapterSegment): boolean => segment.path === target)) {
        return index;
      }
    }
    // 不再单独成章的卷标题页落到本卷第一章。
    for (let index = 0; index < chapters.length; index++) {
      if (chapters[index].aliasPaths.indexOf(target) >= 0) return index;
    }
    return -1;
  }
}
