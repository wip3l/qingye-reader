import { ReaderCommentCard, ReaderCommentCards, ReaderCommentCardsResult } from './ReaderCommentCards';

/**
 * 段评整屏卡片的读取过程：评论网页照常加载，这里隔一会儿取一次，取到几条就出几张卡片，后到的接着补；页面写明没有评论时显示空状态；
 * 页面报错、认不出或等得太久时改为直接显示原网页（phase 为 page）。
 *
 * 只管时序，执行脚本由外面传进来，状态变了调 changed。
 */
export class ReaderCommentCardsReader {
  static readonly LOADING: string = 'loading';
  static readonly CARDS: string = 'cards';
  static readonly EMPTY: string = 'empty';
  static readonly PAGE: string = 'page';

  static readonly MORE_NONE: number = 0;
  static readonly MORE_READY: number = 1;
  static readonly MORE_LOADING: number = 2;
  /** 网页自己还在往外出评论，不用去点“加载更多”。 */
  static readonly MORE_FOLLOWING: number = 3;

  private static readonly INTERVAL: number = 200;
  /** 从打开算起最多等这么久。 */
  private static readonly TOTAL_WAIT: number = 12000;
  /** 页面已经画好、又没有在加载的样子，还认不出评论时再等这么久。 */
  private static readonly READY_WAIT: number = 2500;
  /** 页面画好后还是一副正在加载的样子，再等这么久；有的页面一直留着加载图标。 */
  private static readonly BUSY_WAIT: number = 6000;
  /** 出了卡片后再看几次，页面可能分几批画完；又多出几条就从头再看，直到没有新的。 */
  private static readonly SETTLE: number[] = [300, 600, 1200];
  /** 一直有新的也只跟这么久，之后由列表滑到底再取。 */
  private static readonly FOLLOW_WAIT: number = 30000;
  /** 网页点一次只多给几条回复，连着点到多出这么多条，或者超过这么久。 */
  private static readonly REPLY_BATCH: number = 10;
  private static readonly REPLY_WAIT: number = 8000;

  phase: string = ReaderCommentCardsReader.LOADING;
  total: string = '';
  more: number = ReaderCommentCardsReader.MORE_NONE;
  cards: ReaderCommentCard[] = [];

  private serial: number = 0;
  private readyAt: number = -1;
  /** 网页里还能不能再取一批。 */
  private pageMore: boolean = false;
  /** 跟着网页补的时候列表已经滑到底，补完接着取。 */
  private wanted: boolean = false;
  private readonly script: () => string;
  private readonly run: (code: string) => Promise<string>;
  private readonly changed: () => void;

  constructor(script: () => string, run: (code: string) => Promise<string>, changed: () => void) {
    this.script = script;
    this.run = run;
    this.changed = changed;
  }

  /** 清空并回到加载中，不开始读网页（内联评论页先用它占位）。 */
  reset(): void {
    this.serial++;
    this.readyAt = -1;
    this.phase = ReaderCommentCardsReader.LOADING;
    this.total = '';
    this.more = ReaderCommentCardsReader.MORE_NONE;
    this.pageMore = false;
    this.wanted = false;
    this.cards = [];
    this.changed();
  }

  /** 停止读取，已经显示的卡片留着（关闭时淡出要用）。 */
  stop(): void {
    this.serial++;
  }

  /** 网页已经画好。只记第一次：换深浅色也会再报一次。 */
  pageReady(): void {
    if (this.readyAt < 0) this.readyAt = Date.now();
  }

  /** 改为显示原网页。 */
  showPage(): void {
    this.serial++;
    if (this.more === ReaderCommentCardsReader.MORE_LOADING) this.more = ReaderCommentCardsReader.MORE_READY;
    this.phase = ReaderCommentCardsReader.PAGE;
    this.changed();
  }

  /** 从原网页回到卡片。 */
  showCards(): void {
    if (this.cards.length === 0) return;
    this.phase = ReaderCommentCardsReader.CARDS;
    this.changed();
  }

  /** 直接给结果（内联评论页的数据）；null 表示认不出。 */
  show(result: ReaderCommentCardsResult | null): void {
    this.serial++;
    if (!result) {
      this.showPage();
      return;
    }
    this.apply(result, false);
    this.phase = result.cards.length > 0 ? ReaderCommentCardsReader.CARDS : ReaderCommentCardsReader.EMPTY;
    this.changed();
  }

  async start(): Promise<void> {
    this.reset();
    const serial = this.serial;
    const startedAt = Date.now();
    let same = '';
    let repeats = 0;
    while (serial === this.serial) {
      await this.wait(ReaderCommentCardsReader.INTERVAL);
      if (serial !== this.serial) return;
      const result = await this.read();
      if (serial !== this.serial) return;
      const state = result ? result.state : 'loading';
      repeats = state === same ? repeats + 1 : 0;
      same = state;
      if (result && state === 'ready') {
        this.apply(result, result.partial);
        this.phase = ReaderCommentCardsReader.CARDS;
        this.changed();
        if (result.partial && Date.now() - startedAt < ReaderCommentCardsReader.TOTAL_WAIT) continue;
        if (this.wanted && this.more === ReaderCommentCardsReader.MORE_READY) await this.loadMore();
        else await this.follow(serial);
        return;
      }
      if (this.phase === ReaderCommentCardsReader.CARDS) {
        // 网页还没传完时已经出了几张卡片，之后读不到也不换成网页。
        if (Date.now() - startedAt < ReaderCommentCardsReader.TOTAL_WAIT) continue;
        this.finishFollowing();
        return;
      }
      // 页面刚画出来时会闪一下空列表或旧状态，连着两次一样才算数。
      if (result && state === 'empty' && repeats >= 1) {
        this.apply(result, false);
        this.phase = ReaderCommentCardsReader.EMPTY;
        this.changed();
        return;
      }
      const now = Date.now();
      const settled = this.readyAt >= 0 && now - this.readyAt >=
        (state === 'unknown' ? ReaderCommentCardsReader.READY_WAIT : ReaderCommentCardsReader.BUSY_WAIT);
      if ((state === 'failed' && repeats >= 1) || settled || now - startedAt >= ReaderCommentCardsReader.TOTAL_WAIT) {
        this.showPage();
        return;
      }
    }
  }

  private async follow(serial: number): Promise<void> {
    const startedAt = Date.now();
    let quiet = 0;
    while (quiet < ReaderCommentCardsReader.SETTLE.length &&
      Date.now() - startedAt < ReaderCommentCardsReader.FOLLOW_WAIT) {
      await this.wait(ReaderCommentCardsReader.SETTLE[quiet]);
      if (serial !== this.serial || this.more === ReaderCommentCardsReader.MORE_LOADING) return;
      const result = await this.read();
      if (serial !== this.serial || this.more === ReaderCommentCardsReader.MORE_LOADING) return;
      const grown = !!result && result.cards.length > this.cards.length;
      quiet = grown ? 0 : quiet + 1;
      if (result && result.cards.length >= this.cards.length) {
        this.apply(result, grown || this.more === ReaderCommentCardsReader.MORE_FOLLOWING);
        this.changed();
      }
    }
    this.finishFollowing();
  }

  private finishFollowing(): void {
    if (this.more !== ReaderCommentCardsReader.MORE_FOLLOWING) return;
    this.more = this.pageMore ? ReaderCommentCardsReader.MORE_READY : ReaderCommentCardsReader.MORE_NONE;
    this.changed();
    if (this.wanted) this.loadMore();
  }

  /** 列表滑到底：让网页再取一批。等不到新的就当作没有了。 */
  async loadMore(): Promise<void> {
    if (this.more === ReaderCommentCardsReader.MORE_FOLLOWING) this.wanted = true;
    if (this.phase !== ReaderCommentCardsReader.CARDS || this.more !== ReaderCommentCardsReader.MORE_READY) return;
    const serial = this.serial;
    const before = this.cards.length;
    this.wanted = false;
    this.more = ReaderCommentCardsReader.MORE_LOADING;
    this.changed();
    const grown = await this.act(serial, ReaderCommentCards.MORE, 8000,
      (result: ReaderCommentCardsResult): boolean => result.cards.length > before);
    if (serial !== this.serial) return;
    this.more = ReaderCommentCardsReader.MORE_NONE;
    if (grown) this.apply(grown, false);
    this.changed();
    if (grown) await this.follow(serial);
  }

  /** 让网页展开一条评论的回复，返回读到了没有。 */
  async expand(id: number): Promise<boolean> {
    const serial = this.serial;
    if (await this.growReplies(serial, id)) return true;
    if (serial !== this.serial) return false;
    // 已有几条回复、又点不出更多的，下次只在应用里收起展开，不再去点网页。
    const card = this.cardOf(this.cards, id);
    if (card && card.replies.length > 0) card.canExpand = false;
    return false;
  }

  /** 已有几条回复时再往下取，每到一批先显示。返回有没有多出来；没有时按钮留着，可以再点。 */
  async moreReplies(id: number): Promise<boolean> {
    const serial = this.serial;
    const startedAt = Date.now();
    const first = this.cardOf(this.cards, id)?.replies.length ?? 0;
    const target = Math.min(first + ReaderCommentCardsReader.REPLY_BATCH, ReaderCommentCards.MAX_REPLIES);
    let grown = false;
    while (serial === this.serial && Date.now() - startedAt < ReaderCommentCardsReader.REPLY_WAIT) {
      const card = this.cardOf(this.cards, id);
      if (!card || !card.canExpand || card.replies.length >= target) break;
      if (!await this.growReplies(serial, id)) break;
      grown = true;
    }
    return grown;
  }

  private cardOf(cards: ReaderCommentCard[], id: number): ReaderCommentCard | undefined {
    return cards.find((item: ReaderCommentCard): boolean => item.id === id);
  }

  /** 在网页里点一次，等这条评论的回复变多。回复先画出来、按钮后换字的页面，再看几次等它换好。 */
  private async growReplies(serial: number, id: number): Promise<boolean> {
    const before = this.cardOf(this.cards, id)?.replies.length ?? 0;
    const grown = await this.act(serial, ReaderCommentCards.expand(id), 5000,
      (result: ReaderCommentCardsResult): boolean => (this.cardOf(result.cards, id)?.replies.length ?? 0) > before);
    if (serial !== this.serial || !grown) return false;
    this.applyReplies(grown);
    let last = JSON.stringify(this.cardOf(grown.cards, id));
    for (let index = 0; index < 5; index++) {
      await this.wait(ReaderCommentCardsReader.INTERVAL);
      if (serial !== this.serial) return true;
      const result = await this.read();
      if (serial !== this.serial) return true;
      const card = result ? this.cardOf(result.cards, id) : undefined;
      if (!result || !card) continue;
      const now = JSON.stringify(card);
      if (now !== last) this.applyReplies(result);
      const total = Number(card.replyCount);
      if (now === last && (card.canExpand || !(total > card.replies.length))) break;
      last = now;
    }
    return true;
  }

  private applyReplies(result: ReaderCommentCardsResult): void {
    if (result.cards.length < this.cards.length) return;
    this.apply(result, this.more === ReaderCommentCardsReader.MORE_FOLLOWING);
    this.changed();
  }

  private async act(serial: number, code: string, timeout: number,
    done: (result: ReaderCommentCardsResult) => boolean): Promise<ReaderCommentCardsResult | null> {
    const startedAt = Date.now();
    try {
      if (Number(await this.run(code)) !== 1) return null;
    } catch (_) {
      return null;
    }
    while (serial === this.serial && Date.now() - startedAt < timeout) {
      await this.wait(ReaderCommentCardsReader.INTERVAL);
      if (serial !== this.serial) return null;
      const result = await this.read();
      if (result && done(result)) return result;
    }
    return null;
  }

  private apply(result: ReaderCommentCardsResult, following: boolean): void {
    // 又补上几条，滑到底的不再是列表末尾。
    if (result.cards.length > this.cards.length) this.wanted = false;
    this.cards = result.cards;
    if (result.total) this.total = result.total;
    this.pageMore = result.more && result.cards.length < ReaderCommentCards.MAX_CARDS;
    if (this.more === ReaderCommentCardsReader.MORE_LOADING) return;
    this.more = following ? ReaderCommentCardsReader.MORE_FOLLOWING :
      (this.pageMore ? ReaderCommentCardsReader.MORE_READY : ReaderCommentCardsReader.MORE_NONE);
  }

  /** 页面换了文档后脚本就不在了，读不到时补上再读。 */
  private async read(): Promise<ReaderCommentCardsResult | null> {
    try {
      let raw = await this.run(ReaderCommentCards.READ);
      if (!raw || raw === '""' || raw === 'null') {
        await this.run(this.script());
        raw = await this.run(ReaderCommentCards.READ);
      }
      return ReaderCommentCards.parse(raw);
    } catch (_) {
      return null;
    }
  }

  private wait(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, ms);
    });
  }
}
