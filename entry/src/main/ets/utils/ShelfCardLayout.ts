/**
 * “书架”桌面卡片的排书：给出书和卡片宽高，算出每本书画在哪。
 * 卡片页在拿到实际尺寸后自己调用，所以这里只能是纯计算，不引用任何系统模块；Node 回归脚本也直接加载。
 *
 * 小号、中号一层搁板，大号两层加一行标题。第一本（最近在读）封面朝外，其余立书脊；有声书是唱片封套，每层最多一张，
 * 再有就当书脊摆。大号第二层末尾平放几本。书的高矮厚薄与应用里的书柜
 * （ShelfBookcaseLayout）同一套比例，同一本书在两边看着一样厚。
 */

/** 卡片上的一本书，由卡片数据按 JSON 传进来。 */
export class ShelfCardBook {
  url: string = '';
  /** 书名原文，读屏用。 */
  title: string = '';
  /** 书脊上的书名（去掉括注和标点）。 */
  name: string = '';
  /** 书名是西文，书脊上整行侧着排。 */
  latin: boolean = false;
  audio: boolean = false;
  /** 阅读百分比，-1 为未知。 */
  percent: number = -1;
  /** 有更新时的未读章数；0 没有更新，-1 有更新但不知道几章。 */
  unread: number = 0;
  /** 封面图地址（memory://），没有封面时为空，按 paper 画纯色书。 */
  cover: string = '';
  /** 封面上没有印书名（主题统一封面、纯色书），朝外摆时要补上。 */
  bare: boolean = false;
  paper: string = '#3A342E';
  ink: string = '#FFFFFF';
  halo: string = '#CC000000';
  /** 决定高矮厚薄，同一本书每次都一样。 */
  seed: number = 0;
}

export class ShelfCardItem {
  /** face 封面朝外、spine 书脊、rec 唱片封套、lie 平放。 */
  kind: string = 'spine';
  /** books 里的下标。 */
  book: number = 0;
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
  /** 往右斜靠的角度，以右下角为轴。 */
  angle: number = 0;
}

export class ShelfCardBoard {
  x: number = 0;
  /** 书站的那条线。 */
  floor: number = 0;
  width: number = 0;
}

export class ShelfCardPlan {
  boards: ShelfCardBoard[] = [];
  items: ShelfCardItem[] = [];
  /** 大号才有标题行。 */
  titled: boolean = false;
}

export class ShelfCardLayout {
  /** 各尺寸最多要几本书；系统一次刷新最多收 20 张图。 */
  static readonly BOOKS_SMALL: number = 5;
  static readonly BOOKS_MEDIUM: number = 13;
  static readonly BOOKS_LARGE: number = 20;
  /** 唱片封套连露出来的半张唱片，宽是封套边长的多少倍；唱片直径是封套的多少倍。 */
  static readonly RECORD_REACH: number = 1.33;
  static readonly RECORD_DISC: number = 0.9;
  /** 比这个窄的是小号卡片。 */
  private static readonly SMALL_WIDTH: number = 240;
  /** 书的最大高度，按它给其他尺寸定比例。 */
  private static readonly BASE_BOOK: number = 117;
  /** 书柜里书的最大高度（ShelfBookcaseLayout.BOOK_MAX），厚薄按它折算。 */
  private static readonly CASE_BOOK_MAX: number = 138;
  /** 再窄就放不下一列书名、也不好点了。 */
  private static readonly SPINE_MIN: number = 16;
  private static readonly SPINE_GAP: number = 1.5;
  private static readonly BLOCK_GAP: number = 7;
  /** 大号上书不超过这么多本时两层各摆一半，不让下层空着。 */
  private static readonly SPLIT_BOOKS: number = 14;

  static plan(books: ShelfCardBook[], width: number, height: number, large: boolean): ShelfCardPlan {
    const plan = new ShelfCardPlan();
    if (width < 80 || height < 80) return plan;
    const small = width < ShelfCardLayout.SMALL_WIDTH;
    const side = small ? 10 : 12;
    const lastFloor = height - (large ? 26 : 27);
    const pitch = large ? (height - 55) / 2 : 0;
    const bookMax = Math.max(60, Math.min(138, large ? pitch - 38 : lastFloor - 27));
    plan.titled = large;
    const floors = large ? [lastFloor - pitch, lastFloor] : [lastFloor];
    const pad = side + (small ? 6 : 8);
    const room = width - pad * 2;
    // 还没摆的书（books 的下标），按最近阅读的顺序。
    const queue = books.map((_book: ShelfCardBook, index: number): number => index);
    floors.forEach((floor: number, row: number): void => {
      const board = new ShelfCardBoard();
      board.x = side;
      board.floor = floor;
      board.width = width - side * 2;
      plan.boards.push(board);
      const most = large && row === 0 && books.length <= ShelfCardLayout.SPLIT_BOOKS ? Math.ceil(books.length / 2) :
        books.length;
      ShelfCardLayout.fillRow(plan, books, queue, most, row, row === floors.length - 1, pad, floor, room, bookMax, small);
    });
    return plan;
  }

  /** 从 queue 里依次拿书摆一层，最多 most 本；摆上的从 queue 里去掉。 */
  private static fillRow(plan: ShelfCardPlan, books: ShelfCardBook[], queue: number[], most: number, row: number,
    last: boolean, left: number, floor: number, room: number, bookMax: number, small: boolean): void {
    const k = bookMax / ShelfCardLayout.BASE_BOOK;
    const items: ShelfCardItem[] = [];
    let x = 0;
    let recorded = false;
    const stackBooks = row > 0 ? ShelfCardLayout.stackCount(queue.length) : 0;
    const stackWidth = stackBooks > 0 ? Math.round(98 * k) + ShelfCardLayout.BLOCK_GAP : 0;
    const leanSpare = small || stackBooks > 0 ? 0 : Math.round(16 * k);
    const limit = room - stackWidth;

    let at = 0;
    while (items.length < most && at < queue.length - stackBooks) {
      const book = books[queue[at]];
      const item = new ShelfCardItem();
      item.book = queue[at];
      const sleeve = Math.round((small ? 70 : 75) * k);
      const reach = Math.round(sleeve * ShelfCardLayout.RECORD_REACH);
      const fits = items.length === 0 || x + ShelfCardLayout.BLOCK_GAP + reach <= limit;
      if (book.audio && !recorded && !fits && !last) {
        // 唱片放不下：留给下一层，后面的书先补上来，不空出一大截。
        at++;
        continue;
      }
      if (book.audio && !recorded && fits) {
        item.kind = 'rec';
        item.width = reach;
        item.height = sleeve;
        recorded = true;
      } else if (item.book === 0) {
        item.kind = 'face';
        item.height = Math.round(bookMax * (small ? 0.87 : 0.95));
        item.width = Math.round(item.height * 0.72);
      } else {
        item.kind = 'spine';
        item.width = ShelfCardLayout.spineWidth(book, bookMax);
        item.height = ShelfCardLayout.spineHeight(book, bookMax);
      }
      const gap = items.length === 0 ? 0 : ShelfCardLayout.gapBetween(items[items.length - 1], item);
      // 斜靠要多占的地方只跟书脊抢：封面和唱片照放。
      const reserve = item.kind === 'spine' ? leanSpare : 0;
      if (items.length > 0 && x + gap + item.width > limit - reserve + 0.5) break;
      item.x = x + gap;
      x = item.x + item.width;
      items.push(item);
      queue.splice(at, 1);
    }

    if (leanSpare > 0) x += ShelfCardLayout.lean(items, books, limit - x);

    if (stackBooks > 0) {
      ShelfCardLayout.addStack(items, books, queue.splice(0, stackBooks), x > 0 ? x + ShelfCardLayout.BLOCK_GAP : 0, k);
    }

    for (const item of items) {
      item.x += left;
      item.y += floor - item.height;
      plan.items.push(item);
    }
  }

  /** 第二层末尾平放几本：前面要留得出一排立着的，书不够就不平放。 */
  private static stackCount(left: number): number {
    return left >= 7 ? 3 : (left >= 5 ? 2 : 0);
  }

  /** 多数偏薄，偶尔一本厚的。 */
  static spineWidth(book: ShelfCardBook, bookMax: number): number {
    const u = (book.seed % 1000) / 999;
    return Math.max(ShelfCardLayout.SPINE_MIN,
      Math.round((20 + 18 * u * u) * bookMax / ShelfCardLayout.CASE_BOOK_MAX));
  }

  static spineHeight(book: ShelfCardBook, bookMax: number): number {
    return Math.round(bookMax * (0.78 + ((book.seed >>> 8) % 23) / 100));
  }

  private static gapBetween(before: ShelfCardItem, after: ShelfCardItem): number {
    if (before.kind === 'spine' && after.kind === 'spine') return ShelfCardLayout.SPINE_GAP;
    return before.kind === 'face' ? 6 : ShelfCardLayout.BLOCK_GAP;
  }

  /**
   * 挑一本书脊往右斜靠到后面那本上，返回这一层因此多占的宽度。被靠的要立着，它前面也要有东西，
   * 不然孤零零一本歪在最左边。放不下就都立着。
   */
  private static lean(items: ShelfCardItem[], books: ShelfCardBook[], slack: number): number {
    const spots: number[] = [];
    for (let index = 1; index < items.length - 1; index++) {
      if (items[index].kind === 'spine' && items[index + 1].kind === 'spine') spots.push(index);
    }
    if (spots.length === 0) return 0;
    const at = spots[books[items[0].book].seed % spots.length];
    const item = items[at];
    const angle = 7 + (books[item.book].seed >>> 16) % 4;
    const radians = angle * Math.PI / 180;
    // 右上角碰到后一本的左边；后一本矮时是它的左上角顶着。
    const reach = Math.min(item.height * Math.sin(radians), items[at + 1].height * Math.tan(radians));
    const pivot = item.width * Math.cos(radians);
    const extra = pivot + reach + 1 - item.width - ShelfCardLayout.SPINE_GAP;
    if (extra > slack + 0.5) return 0;
    item.angle = angle;
    // 转轴在右下角：把它放到斜过来以后书底右角该在的位置。
    item.x += pivot - item.width;
    for (let index = at + 1; index < items.length; index++) items[index].x += extra;
    return extra;
  }

  /** 平放的一摞，下面那本长一点。 */
  private static addStack(items: ShelfCardItem[], books: ShelfCardBook[], stack: number[], start: number,
    k: number): void {
    let top = 0;
    let length = Math.round(98 * k);
    let shift = 0;
    for (const index of stack) {
      const book = books[index];
      const item = new ShelfCardItem();
      item.kind = 'lie';
      item.book = index;
      item.width = length;
      item.height = Math.max(16, Math.round((17 + (book.seed >>> 12) % 6) * k));
      item.x = start + shift;
      item.y = -top;
      top += item.height;
      items.push(item);
      shift = 3 + (book.seed >>> 4) % 4;
      length -= Math.round(7 * k);
    }
  }

  /** 竖排书名：每格一个字，放不下时最后一格是省略号。 */
  static verticalName(name: string, room: number, step: number): string {
    const chars = Array.from(name);
    const count = Math.max(2, Math.floor(room / step));
    const shown = chars.length <= count ? chars : [...chars.slice(0, count - 1), '⋮'];
    return shown.join('\n');
  }

  static spineFont(width: number): number {
    return Math.max(11, Math.min(13, width * 0.4));
  }
}
