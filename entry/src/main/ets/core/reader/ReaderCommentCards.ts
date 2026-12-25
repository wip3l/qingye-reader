/**
 * 段评整屏卡片的纯规则：点开的是哪段原文、书源给的评论怎样变成卡片。
 *
 * 评论有两个来源：书源的评论网页（rawfile/reader/comment_cards.js 在页面里取，这里校验它交回的 JSON），
 * 和原生书源内联评论页自带的数据。两边都不可信，长度、条数、图片地址都在这里收口。
 */

export class ReaderCommentReply {
  name: string = '';
  text: string = '';
  images: string[] = [];
  time: string = '';
  likes: string = '';
}

export class ReaderCommentCard {
  id: number = 0;
  name: string = '';
  avatar: string = '';
  badges: string[] = [];
  text: string = '';
  images: string[] = [];
  time: string = '';
  place: string = '';
  likes: string = '';
  replyCount: string = '';
  replies: ReaderCommentReply[] = [];
  /** 正文和回复里用到的表情图：代号（含方括号）到图片地址。 */
  emoji: Record<string, string> = {};
  /** 网页里还能点开更多回复。 */
  canExpand: boolean = false;
  /** 已有几条回复时，还有几条没显示；不知道时是 0。 */
  restReplies: number = 0;
}

export class ReaderCommentCardsResult {
  /** loading 还在读、ready 有评论、empty 没有评论、failed 页面报错、unknown 认不出。 */
  state: string = 'unknown';
  /** 网页还没传完，这只是先到的几条。 */
  partial: boolean = false;
  /** 页面写明的评论总数，没写为空。 */
  total: string = '';
  more: boolean = false;
  cards: ReaderCommentCard[] = [];
}

/** 点开的评论对应的原文。 */
export class ReaderCommentQuote {
  chapterIndex: number = -1;
  /** 章节源文本里的起止，没有对应文字时都是 -1。 */
  start: number = -1;
  end: number = -1;
  text: string = '';
  /** 本章说、标题上的评论：顶上写章名，没有可划线的原文。 */
  chapter: boolean = false;
}

export class ReaderCommentCards {
  static readonly SCRIPT_FILE: string = 'reader/comment_cards.js';
  static readonly MAX_CARDS: number = 300;
  /** 一条评论下最多显示几条回复，再多的去原网页看。 */
  static readonly MAX_REPLIES: number = 30;
  private static readonly MAX_TEXT: number = 1200;
  private static readonly MAX_EMOJI: number = 40;
  private static readonly MAX_IMAGES: number = 3;
  private static readonly MARKER_HEAD: string = '[[LEGADO_READER_';
  private static readonly MARKER_TAIL: string = ']]';
  private static readonly BLANK: RegExp = /[\s\u3000\u00A0\u200B-\u200F\u2060-\u2064\uFEFF\uFFFC]/;

  static readonly READ: string = 'window.__legadoCommentCards?window.__legadoCommentCards.read():""';
  static readonly MORE: string = 'window.__legadoCommentCards?window.__legadoCommentCards.more():0';

  static expand(id: number): string {
    return `window.__legadoCommentCards?window.__legadoCommentCards.expand(${Math.max(0, Math.floor(id))}):0`;
  }

  /** 回复末尾那一行的文字，没有更多时为空。显示满了就不再往下取，剩下的去原网页看。 */
  static restLabel(card: ReaderCommentCard): string {
    if (card.replies.length === 0 || (!card.canExpand && card.restReplies === 0)) return '';
    if (ReaderCommentCards.repliesFull(card)) {
      return card.restReplies > 0 ? `其余 ${card.restReplies} 条回复在原网页里看` : '更多回复在原网页里看';
    }
    if (!card.canExpand) return '';
    return card.restReplies > 0 ? `查看剩余 ${card.restReplies} 条回复` : '查看更多回复';
  }

  static repliesFull(card: ReaderCommentCard): boolean {
    return card.replies.length >= ReaderCommentCards.MAX_REPLIES;
  }

  /** 原文卡上的“N 条评论”：先用网页写明的总数，没有时用入口上的条数，都没有为空。 */
  static countLabel(total: string, label: string): string {
    const count = ReaderCommentCards.countText(total) ||
      (/(99\+|\d+(?:\.\d+)?[万wWkK千]?\+?)\s*(?:条(?:评论)?)?\s*$/.exec((label || '').trim())?.[1] || '');
    return count && !/^0+$/.test(count) ? `${count} 条评论` : '';
  }

  // ---------------------------------------------------------------- 原文

  /** 本章说、章评的入口，与正文里认本章说卡片同一规则（见 ReaderV2InlineAction）。 */
  static isChapterEntry(label: string, title: string): boolean {
    return /本章说|章评|章末/.test(label || '') ||
      (/^(?:本章说|章评)/.test(title || '') && !/(?:99\+|\d+)\s*$/.test(label || ''));
  }

  /**
   * 入口对应的原文 [起点, 终点)，按源文本的下标；找不到返回 null。入口跟在它评论的文字后面：取这一行里它前面的
   * 那一截（到上一个入口为止），写在行首时取后面的，单独占一行时取上面最近一行有字的。
   */
  static quoteRange(source: string, marker: string): number[] | null {
    const at = marker ? source.indexOf(marker) : -1;
    if (at < 0) return null;
    let lineStart = at <= 0 ? 0 : source.lastIndexOf('\n', at - 1) + 1;
    const newline = source.indexOf('\n', at + marker.length);
    const pieces = ReaderCommentCards.pieces(source, lineStart, newline < 0 ? source.length : newline);
    let before: number[] | null = null;
    for (const piece of pieces) {
      if (piece[1] <= at) before = piece;
      else return before || piece;
    }
    if (before) return before;
    for (let line = 0; line < 6 && lineStart > 0; line++) {
      const end = lineStart - 1;
      lineStart = end <= 0 ? 0 : source.lastIndexOf('\n', end - 1) + 1;
      const above = ReaderCommentCards.pieces(source, lineStart, end);
      if (above.length > 0) return above[above.length - 1];
    }
    return null;
  }

  /** 一行里去掉入口、图片标记后剩下的各段文字，首尾空白不算。标记很长，只用 indexOf 找。 */
  private static pieces(source: string, start: number, end: number): number[][] {
    const result: number[][] = [];
    const collect = (from: number, to: number): void => {
      while (from < to && ReaderCommentCards.BLANK.test(source.charAt(from))) from++;
      while (to > from && ReaderCommentCards.BLANK.test(source.charAt(to - 1))) to--;
      if (to > from) result.push([from, to]);
    };
    let cursor = start;
    while (cursor < end) {
      const head = source.indexOf(ReaderCommentCards.MARKER_HEAD, cursor);
      if (head < 0 || head >= end) break;
      const tail = source.indexOf(ReaderCommentCards.MARKER_TAIL, head);
      if (tail < 0 || tail >= end) break;
      collect(cursor, head);
      cursor = tail + ReaderCommentCards.MARKER_TAIL.length;
    }
    collect(cursor, end);
    return result;
  }

  // ---------------------------------------------------------------- 网页交回的结果

  /** runJavaScript 把脚本返回的字符串再包一层引号，两种都认；不是结果时返回 null。 */
  static parse(raw: string): ReaderCommentCardsResult | null {
    let value: Object | null = ReaderCommentCards.json(raw);
    if (typeof value === 'string') value = ReaderCommentCards.json(value as string);
    if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
    const record = value as Record<string, Object>;
    const state = String(record['state'] || '');
    if (['loading', 'ready', 'empty', 'failed', 'unknown'].indexOf(state) < 0) return null;
    const result = new ReaderCommentCardsResult();
    result.total = ReaderCommentCards.countText(record['total']);
    result.more = record['more'] === true;
    result.partial = record['partial'] === true;
    const items = Array.isArray(record['items']) ? record['items'] as Object[] : [];
    for (const item of items) {
      if (result.cards.length >= ReaderCommentCards.MAX_CARDS) break;
      if (!item || typeof item !== 'object') continue;
      const card = ReaderCommentCards.card(item as Record<string, Object>);
      if (card.text || card.images.length > 0) result.cards.push(card);
    }
    result.state = state === 'ready' && result.cards.length === 0 ? 'unknown' : state;
    return result;
  }

  private static json(raw: string): Object | null {
    if (!raw || raw === 'null' || raw === 'undefined') return null;
    try {
      return JSON.parse(raw) as Object;
    } catch (_) {
      return null;
    }
  }

  private static card(item: Record<string, Object>): ReaderCommentCard {
    const card = new ReaderCommentCard();
    card.id = Number(item['id']) || 0;
    card.name = ReaderCommentCards.line(item['name'], 40);
    card.avatar = ReaderCommentCards.address(item['avatar']);
    card.badges = ReaderCommentCards.list(item['badges']).map((badge: Object): string =>
      ReaderCommentCards.line(badge, 8)).filter((badge: string): boolean => !!badge).slice(0, 2);
    card.text = ReaderCommentCards.body(item['text']);
    card.images = ReaderCommentCards.images(item['images']);
    card.time = ReaderCommentCards.line(item['time'], 32);
    card.place = ReaderCommentCards.line(item['place'], 16);
    card.likes = ReaderCommentCards.countText(item['likes']);
    card.replyCount = ReaderCommentCards.countText(item['replyCount']);
    card.replies = ReaderCommentCards.replies(ReaderCommentCards.list(item['replies']), true);
    card.emoji = ReaderCommentCards.emoji(item['emoji']);
    card.canExpand = item['canExpand'] === true;
    const rest = Math.floor(Number(item['restReplies']));
    card.restReplies = card.replies.length > 0 && rest > 0 && rest < 10000000 ? rest : 0;
    return card;
  }

  private static emoji(value: Object | undefined): Record<string, string> {
    const result: Record<string, string> = {};
    if (!value || typeof value !== 'object' || Array.isArray(value)) return result;
    const record = value as Record<string, Object>;
    for (const token of Object.keys(record).slice(0, ReaderCommentCards.MAX_EMOJI)) {
      const url = ReaderCommentCards.address(record[token]);
      if (url && /^\[[^\[\]]{1,12}\]$/.test(token)) result[token] = url;
    }
    return result;
  }

  private static images(value: Object | undefined): string[] {
    return ReaderCommentCards.list(value).map((url: Object): string => ReaderCommentCards.address(url))
      .filter((url: string): boolean => !!url).slice(0, ReaderCommentCards.MAX_IMAGES);
  }

  private static replies(items: Object[], withImages: boolean): ReaderCommentReply[] {
    const result: ReaderCommentReply[] = [];
    for (const item of items) {
      if (result.length >= ReaderCommentCards.MAX_REPLIES) break;
      if (!item || typeof item !== 'object') continue;
      const record = item as Record<string, Object>;
      const reply = new ReaderCommentReply();
      reply.name = ReaderCommentCards.line(ReaderCommentCards.pick(record, ReaderCommentCards.NAME_KEYS), 40);
      reply.text = ReaderCommentCards.body(ReaderCommentCards.pick(record, ReaderCommentCards.TEXT_KEYS));
      reply.time = ReaderCommentCards.timeText(ReaderCommentCards.pick(record, ReaderCommentCards.TIME_KEYS));
      reply.likes = ReaderCommentCards.countText(ReaderCommentCards.pick(record, ReaderCommentCards.LIKE_KEYS));
      if (withImages) reply.images = ReaderCommentCards.images(record['images']);
      if (reply.text || reply.images.length > 0) result.push(reply);
    }
    return result;
  }

  // ---------------------------------------------------------------- 内联评论页的数据

  private static readonly TEXT_KEYS: string[] = ['content', 'text', 'commentContent', 'reviewContent', 'comment', 'body'];
  private static readonly NAME_KEYS: string[] = ['nickName', 'nickname', 'userName', 'user_name', 'username', 'name', 'nick'];
  private static readonly TIME_KEYS: string[] = ['createTime', 'create_time', 'createdAt', 'create_timestamp', 'time', 'date'];
  private static readonly LIKE_KEYS: string[] = ['likeCount', 'like_count', 'likes', 'like', 'digg_count', 'agreeCount', 'agreeAmount'];
  private static readonly REPLY_COUNT_KEYS: string[] = ['rootReviewReplyCount', 'replyCount', 'reply_count', 'replyNum'];
  private static readonly REPLY_KEYS: string[] = ['replyList', 'reply_list', 'replies'];
  private static readonly PLACE_KEYS: string[] = ['ipAddress', 'ip_address', 'ipLocation', 'location'];
  private static readonly TOTAL_KEYS: string[] = ['count', 'total', 'totalCount', 'total_count'];

  /**
   * 从内联评论页的数据里取评论。页面自己写明出错、认不出评论列表时返回 null，由阅读页显示那个页面。
   * 这类页面按约定不加载外部资源，头像和配图地址不取。
   */
  static fromData(dataJson: string): ReaderCommentCardsResult | null {
    const root = ReaderCommentCards.json(dataJson);
    if (!root || typeof root !== 'object') return null;
    const record = Array.isArray(root) ? {} as Record<string, Object> : root as Record<string, Object>;
    if (typeof record['error'] === 'string' && record['error']) return null;
    const found = ReaderCommentCards.findItems(root, 0);
    if (!found) return null;
    const result = new ReaderCommentCardsResult();
    result.total = ReaderCommentCards.countText(ReaderCommentCards.pick(record, ReaderCommentCards.TOTAL_KEYS));
    for (const item of found) {
      if (result.cards.length >= ReaderCommentCards.MAX_CARDS) break;
      if (!item || typeof item !== 'object' || Array.isArray(item)) continue;
      const source = item as Record<string, Object>;
      const card = new ReaderCommentCard();
      card.text = ReaderCommentCards.body(ReaderCommentCards.pick(source, ReaderCommentCards.TEXT_KEYS));
      if (!card.text) continue;
      card.id = result.cards.length + 1;
      const user = source['user'];
      const owner = user && typeof user === 'object' && !Array.isArray(user) ? user as Record<string, Object> : source;
      card.name = ReaderCommentCards.line(ReaderCommentCards.pick(owner, ReaderCommentCards.NAME_KEYS), 40);
      if (ReaderCommentCards.truthy(source['authorReview']) || ReaderCommentCards.truthy(owner['is_author'])) {
        card.badges.push('作者');
      }
      if (ReaderCommentCards.truthy(source['essenceStatus'])) card.badges.push('精华');
      card.time = ReaderCommentCards.timeText(ReaderCommentCards.pick(source, ReaderCommentCards.TIME_KEYS));
      card.place = ReaderCommentCards.line(ReaderCommentCards.pick(source, ReaderCommentCards.PLACE_KEYS), 16);
      card.likes = ReaderCommentCards.countText(ReaderCommentCards.pick(source, ReaderCommentCards.LIKE_KEYS));
      card.replyCount = ReaderCommentCards.countText(ReaderCommentCards.pick(source, ReaderCommentCards.REPLY_COUNT_KEYS));
      card.replies = ReaderCommentCards.replies(
        ReaderCommentCards.list(ReaderCommentCards.pick(source, ReaderCommentCards.REPLY_KEYS)), false);
      result.cards.push(card);
    }
    if (result.cards.length === 0 && found.length > 0) return null;
    result.state = result.cards.length > 0 ? 'ready' : 'empty';
    return result;
  }

  /** 对象里第一个像评论列表的数组；一个都没有但有空的 items 类数组时返回空数组。 */
  private static findItems(value: Object, depth: number): Object[] | null {
    if (Array.isArray(value)) {
      const items = value as Object[];
      return items.some((item: Object): boolean => !!item && typeof item === 'object' && !Array.isArray(item) &&
        !!ReaderCommentCards.body(ReaderCommentCards.pick(item as Record<string, Object>, ReaderCommentCards.TEXT_KEYS))) ?
        items : null;
    }
    if (!value || typeof value !== 'object' || depth > 3) return null;
    const record = value as Record<string, Object>;
    for (const key of Object.keys(record)) {
      const child = record[key];
      if (!child || typeof child !== 'object') continue;
      const found = ReaderCommentCards.findItems(child, depth + 1);
      if (found && found.length > 0) return found;
    }
    for (const key of ['items', 'comments', 'list', 'reviews']) {
      if (Array.isArray(record[key]) && (record[key] as Object[]).length === 0) return [];
    }
    return null;
  }

  // ---------------------------------------------------------------- 取值

  private static pick(record: Record<string, Object>, keys: string[]): Object {
    for (const key of keys) {
      const value = record[key];
      if (value !== undefined && value !== null && value !== '') return value;
    }
    return '';
  }

  private static list(value: Object | undefined): Object[] {
    return Array.isArray(value) ? value as Object[] : [];
  }

  private static truthy(value: Object | undefined): boolean {
    return value === true || (typeof value === 'number' && value > 0) || value === '1' || value === 'true';
  }

  private static line(value: Object | undefined, max: number): string {
    if (typeof value !== 'string' && typeof value !== 'number') return '';
    return String(value).replace(/[\s\u200B\uFEFF]+/g, ' ').trim().substring(0, max);
  }

  /** 正文：去标签和看不懂的数字代号（如 [fn=12]），换行保留。 */
  private static body(value: Object | undefined): string {
    if (typeof value !== 'string') return '';
    return (value as string).replace(/<br\s*\/?>/gi, '\n').replace(/<\/?[a-zA-Z][^<>]*>/g, '')
      .replace(/\[(?:fn|em|emoji)[=:_]?\d+\]/gi, '')
      .replace(/[^\S\n]+/g, ' ').replace(/ ?\n\s*/g, '\n').trim().substring(0, ReaderCommentCards.MAX_TEXT);
  }

  private static address(value: Object | undefined): string {
    const url = typeof value === 'string' ? (value as string).trim() : '';
    return /^https?:\/\/\S+$/i.test(url) && url.length <= 2048 ? url : '';
  }

  /** 条数、点赞数：只留数字和“万”“k”一类单位；0 和没有都当空。 */
  static countText(value: Object | undefined): string {
    if (typeof value !== 'string' && typeof value !== 'number') return '';
    const match = /\d+(?:[.,]\d+)?\s*[万wWkK千]?\+?/.exec(String(value));
    const text = match ? match[0].replace(/\s+/g, '') : '';
    return /^0+$/.test(text) ? '' : text.substring(0, 12);
  }

  /** 时间：秒、毫秒时间戳写成年月日时分，其余照原样。 */
  private static timeText(value: Object | undefined): string {
    const text = ReaderCommentCards.line(value, 32);
    if (!/^\d{10}$|^\d{13}$/.test(text)) return text;
    const date = new Date(text.length === 10 ? Number(text) * 1000 : Number(text));
    const two = (part: number): string => part < 10 ? `0${part}` : `${part}`;
    return `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())} ` +
      `${two(date.getHours())}:${two(date.getMinutes())}`;
  }
}
