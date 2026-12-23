import { ShelfCardBoard, ShelfCardBook, ShelfCardItem, ShelfCardLayout, ShelfCardPlan } from '../utils/ShelfCardLayout';

class ShelfBookRouteParams {
  shortcutAction: string = 'open_book';
  bookUrl: string = '';

  constructor(bookUrl: string) {
    this.bookUrl = bookUrl;
  }
}

class ShelfBookRouteAction {
  action: string = 'router';
  abilityName: string = 'EntryAbility';
  params: ShelfBookRouteParams;

  constructor(bookUrl: string) {
    this.params = new ShelfBookRouteParams(bookUrl);
  }
}

class ShelfOpenRouteParams {
  shortcutAction: string = 'open_shelf';
}

/** 点空白处或标题：回到书架。 */
class ShelfOpenRouteAction {
  action: string = 'router';
  abilityName: string = 'EntryAbility';
  params: ShelfOpenRouteParams = new ShelfOpenRouteParams();
}

/** 一次刷新要画的全部内容。key 变了整棵树重建，图片和文字一起换成新的。 */
class ShelfCardScene {
  key: string = '';
  books: ShelfCardBook[] = [];
  plan: ShelfCardPlan = new ShelfCardPlan();
}

let shelfCaseStorage = new LocalStorage();

/**
 * 书架卡片：桌面上的一格书柜。最近在读的一本封面朝外，其余立着书脊，有声书是唱片封套；点哪本开哪本，点空白回书架。
 * 每本书的位置由 ShelfCardLayout 按卡片实际大小算，样子跟应用里的书柜布局一致。
 *
 * 桌面卡片从 API 26 起才支持 hitTestBehavior，这里不用：盖在书上的明暗、文字都放在那本书的节点里面，点到它们等于
 * 点到书。
 */
@Entry(shelfCaseStorage)
@Component
struct ShelfCaseCard {
  @LocalStorageProp('version') version: number = 0;
  @LocalStorageProp('orderSignature') orderSignature: string = '';
  @LocalStorageProp('dimension') dimension: number = 3;
  @LocalStorageProp('darkMode') darkMode: boolean = false;
  @LocalStorageProp('ready') ready: boolean = false;
  @LocalStorageProp('total') total: number = 0;
  @LocalStorageProp('updated') updated: number = 0;
  @LocalStorageProp('dotBadge') dotBadge: boolean = false;
  @LocalStorageProp('accentColor') accentColor: string = '#007DFF';
  @LocalStorageProp('books') books: string = '[]';
  @State cardWidth: number = 0;
  @State cardHeight: number = 0;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Text(`${this.version}|${this.orderSignature}`)
        .height(0)
        .opacity(0)
        .fontSize(1)

      ForEach(this.scenes(), (scene: ShelfCardScene) => {
        this.shelf(scene)
      }, (scene: ShelfCardScene) => scene.key)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .radialGradient({
      center: ['22%', '0%'],
      radius: Math.max(120, this.cardWidth * 1.05),
      colors: this.darkMode ? [['#2C2F36', 0], ['#202329', 0.5], ['#17191D', 1]] :
        [['#FFFFFF', 0], ['#FDFCFA', 0.5], ['#F6F3EE', 1]]
    })
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      this.cardWidth = Number(size.width) || 0;
      this.cardHeight = Number(size.height) || 0;
    })
    .onClick((): void => {
      postCardAction(this, new ShelfOpenRouteAction());
    })
  }

  private scenes(): ShelfCardScene[] {
    if (this.cardWidth <= 0 || this.cardHeight <= 0) return [];
    const scene = new ShelfCardScene();
    try {
      scene.books = JSON.parse(this.books || '[]') as ShelfCardBook[];
    } catch (_) {
      scene.books = [];
    }
    scene.plan = ShelfCardLayout.plan(scene.books, this.cardWidth, this.cardHeight, this.dimension === 4);
    scene.key = `${this.version}_${scene.books.length}_${this.cardWidth}x${this.cardHeight}`;
    return [scene];
  }

  private castColor(): string {
    return this.darkMode ? '#9E000000' : '#5C302418';
  }

  /** 厚书按精装画，比例同书柜（ShelfBook3dStage.HARDCOVER_RATIO）。 */
  private isHardcover(width: number, height: number): boolean {
    return width / Math.max(1, height) >= 0.24;
  }

  private badgeWidth(book: ShelfCardBook): number {
    if (this.dotBadge || book.unread < 0) return 11;
    return book.unread > 9 ? 19 : 15;
  }

  private open(book: ShelfCardBook): void {
    postCardAction(this, new ShelfBookRouteAction(book.url));
  }

  /** 读屏念的一整句。 */
  private spoken(book: ShelfCardBook): string {
    const parts: string[] = [book.title];
    if (book.audio) parts.push('有声书');
    if (book.percent >= 0) parts.push(`已读 ${book.percent}%`);
    if (book.unread > 0) parts.push(`有更新，${book.unread} 章未读`);
    else if (book.unread < 0) parts.push('有更新');
    return parts.join('，');
  }

  @Builder
  shelf(scene: ShelfCardScene) {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(scene.plan.boards, (board: ShelfCardBoard) => {
        this.board(board)
      })
      if (scene.plan.titled) {
        this.header()
      }
      if (this.ready && scene.books.length === 0) {
        this.emptyHint(scene.plan.titled)
      }
      ForEach(scene.plan.items, (item: ShelfCardItem) => {
        if (item.kind === 'face') {
          this.faceBook(item, scene.books[item.book])
        } else if (item.kind === 'rec') {
          this.record(item, scene.books[item.book])
        } else if (item.kind === 'lie') {
          this.lyingBook(item, scene.books[item.book])
        } else {
          this.spine(item, scene.books[item.book])
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  header() {
    Row() {
      Text('书架')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.darkMode ? '#F2F3F5' : '#1F1F1F')
      Blank()
      if (this.ready && this.total > 0) {
        Text(this.updated > 0 ? `${this.total} 本  ·  ` : `${this.total} 本`)
          .fontSize(12)
          .fontColor(this.darkMode ? '#A2A7B0' : '#5F6770')
      }
      if (this.ready && this.updated > 0) {
        Text(`${this.updated} 本有更新`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor)
      }
    }
    .width('100%')
    .height(20)
    .padding({ left: 18, right: 18 })
    .position({ x: 0, y: 13 })
  }

  @Builder
  emptyHint(titled: boolean) {
    Column({ space: 4 }) {
      Text('书架上还没有书')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.darkMode ? '#F2F3F5' : '#1F1F1F')
      Text('点这里去添加')
        .fontSize(11)
        .fontColor(this.darkMode ? '#A2A7B0' : '#5F6770')
    }
    .width('100%')
    .position({ x: 0, y: titled ? 56 : 22 })
  }

  /** 一层搁板：上表面一条、前沿一条，书底压进上表面几个点，看着是立在板上。 */
  @Builder
  board(board: ShelfCardBoard) {
    Row()
      .width(board.width)
      .height(8)
      .position({ x: board.x, y: board.floor + 2 })
      .borderRadius({ bottomLeft: 3, bottomRight: 3 })
      .linearGradient({ angle: 180, colors: this.darkMode ?
        [['#5A5C64', 0], ['#5A5C64', 0.11], ['#3A3C43', 0.12], ['#202226', 1]] :
        [['#FFFFFF', 0], ['#FFFFFF', 0.11], ['#F3EFE7', 0.12], ['#CFC6B7', 1]] })
      .shadow({ radius: 14, color: this.darkMode ? '#99000000' : '#57463624', offsetY: 7 })
    Row()
      .width(board.width - 8)
      .height(8)
      .position({ x: board.x + 4, y: board.floor - 6 })
      .linearGradient({ angle: 180, colors: this.darkMode ? [['#303238', 0], ['#45474E', 1]] :
        [['#E6DFD3', 0], ['#FBF9F5', 1]] })
  }

  /** 书的图：有封面铺满，没有就是纯色。 */
  @Builder
  coverArt(book: ShelfCardBook, width: number, height: number) {
    if (book.cover) {
      Image(book.cover)
        .width(width)
        .height(height)
        .objectFit(ImageFit.Cover)
    }
  }

  @Builder
  badge(book: ShelfCardBook) {
    if (this.dotBadge || book.unread < 0) {
      Column()
        .width(11)
        .height(11)
        .borderRadius(6)
        .backgroundColor('#D8452F')
        .border({ width: 1.5, color: '#FFFFFF' })
        .shadow({ radius: 3, color: '#4D000000', offsetY: 1 })
    } else {
      Text(`${book.unread}`)
        .width(this.badgeWidth(book))
        .height(15)
        .borderRadius(8)
        .backgroundColor('#D8452F')
        .fontColor('#FFFFFF')
        .fontSize('9vp')
        .fontWeight(FontWeight.Bold)
        .textAlign(TextAlign.Center)
        .shadow({ radius: 3, color: '#4D000000', offsetY: 1 })
    }
  }

  /** 封面朝外的一本（最近在读）：书脊一侧的压槽、底部的进度。 */
  @Builder
  faceBook(item: ShelfCardItem, book: ShelfCardBook) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        this.coverArt(book, item.width, item.height)
        Column()
          .width(item.width)
          .height(item.height)
          .linearGradient({ angle: 90, colors: [['#42000000', 0], ['#42FFFFFF', 0.035], ['#24000000', 0.065],
            ['#14FFFFFF', 0.1], ['#00FFFFFF', 0.4], ['#0F000000', 1]] })
        if (book.bare) {
          Text(book.latin ? book.name : ShelfCardLayout.verticalName(book.name, item.height * 0.56, 15.5))
            .width(book.latin ? item.width - 22 : 16)
            .fontSize('13vp')
            .lineHeight('15.5vp')
            .fontWeight(FontWeight.Bold)
            .fontColor(book.ink)
            .textAlign(book.latin ? TextAlign.Start : TextAlign.Center)
            .maxLines(book.latin ? 4 : 12)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textShadow({ radius: 4, color: book.halo })
            .position({ x: book.latin ? 13 : item.width - 24, y: item.height * 0.09 })
        }
        if (book.percent >= 0) {
          this.progress(book, item.width, item.height, 8)
        }
      }
      .width(item.width)
      .height(item.height)
      .borderRadius(3)
      .backgroundColor(book.paper)
      .clip(true)
      if (book.unread !== 0) {
        Stack() {
          this.badge(book)
        }
        .position({ right: -5, top: -6 })
      }
    }
    .width(item.width)
    .height(item.height)
    .position({ x: item.x, y: item.y })
    .borderRadius(3)
    .shadow({ radius: 10, color: this.castColor(), offsetX: 3, offsetY: 4 })
    .accessibilityText(this.spoken(book))
    .onClick((): void => this.open(book))
  }

  @Builder
  progress(book: ShelfCardBook, width: number, height: number, inset: number) {
    Column()
      .width(width)
      .height(height * 0.3)
      .position({ x: 0, y: height * 0.7 })
      .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#9E000000', 1]] })
    Text(`${book.percent}%`)
      .fontSize(10.5)
      .fontWeight(FontWeight.Medium)
      .fontColor('#FFFFFF')
      .textShadow({ radius: 2, color: '#99000000', offsetY: 1 })
      .position({ x: inset, y: height - 25 })
    this.progressLine(book.percent, width - inset * 2, inset, height - 9)
  }

  @Builder
  progressLine(percent: number, width: number, x: number, y: number) {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width(Math.max(0, Math.min(1, percent / 100)) * width)
        .height(2.5)
        .borderRadius(1.25)
        .backgroundColor('#FFFFFF')
    }
    .width(width)
    .height(2.5)
    .borderRadius(1.25)
    .backgroundColor('#5CFFFFFF')
    .position({ x: x, y: y })
  }

  /** 立着的书脊。斜靠的那本以右下角为轴往右歪。 */
  @Builder
  spine(item: ShelfCardItem, book: ShelfCardBook) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        this.coverArt(book, item.width, item.height)
        if (this.isHardcover(item.width, item.height)) {
          this.hardShade(item.width, item.height)
        } else {
          this.softShade(item.width, item.height)
        }
        Column()
          .width(item.width)
          .height(item.height * 0.14)
          .position({ x: 0, y: item.height * 0.86 })
          .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#57000000', 1]] })
        if (book.latin) {
          // 西文书名整行侧着排。
          Text(book.name)
            .width(item.height * 0.78)
            .height(item.width)
            .fontSize(`${ShelfCardLayout.spineFont(item.width)}vp`)
            .fontWeight(FontWeight.Medium)
            .fontColor(book.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textShadow({ radius: 4, color: book.halo })
            .position({ x: (item.width - item.height * 0.78) / 2, y: (item.height - item.width) / 2 })
            .rotate({ angle: 90 })
        } else {
          Text(ShelfCardLayout.verticalName(book.name, item.height * (book.audio ? 0.68 : 0.8),
            ShelfCardLayout.spineFont(item.width) * 1.18))
            .width(item.width)
            .fontSize(`${ShelfCardLayout.spineFont(item.width)}vp`)
            .lineHeight(`${ShelfCardLayout.spineFont(item.width) * 1.18}vp`)
            .fontWeight(FontWeight.Medium)
            .fontColor(book.ink)
            .textAlign(TextAlign.Center)
            .textShadow({ radius: 4, color: book.halo })
            .position({ x: 0, y: item.height * 0.11 })
        }
        if (book.audio) {
          SymbolGlyph($r('sys.symbol.headphones'))
            .fontSize(11)
            .fontColor(['#FFFFFF'])
            .position({ x: (item.width - 11) / 2, y: item.height - 17 })
        }
      }
      .width(item.width)
      .height(item.height)
      .borderRadius(2)
      .backgroundColor(book.paper)
      .clip(true)
      if (book.unread !== 0) {
        // 薄书比两位数的角标还窄，角标自己定宽，不受书脊宽度限制。
        Stack() {
          this.badge(book)
        }
        .width(this.badgeWidth(book))
        .position({ x: (item.width - this.badgeWidth(book)) / 2, y: -7 })
      }
    }
    .width(item.width)
    .height(item.height)
    .position({ x: item.x, y: item.y })
    .rotate({ angle: item.angle, centerX: '100%', centerY: '100%' })
    .borderRadius(2)
    .shadow({ radius: 7, color: this.castColor(), offsetX: 4, offsetY: 2 })
    .accessibilityText(this.spoken(book))
    .onClick((): void => this.open(book))
  }

  /** 精装书脊：圆脊的明暗、两道书沟、书头书尾的包边。 */
  @Builder
  hardShade(width: number, height: number) {
    Column()
      .width(width)
      .height(height)
      .linearGradient({ angle: 90, colors: [['#99000000', 0], ['#2E000000', 0.07], ['#5CFFFFFF', 0.22],
        ['#14FFFFFF', 0.38], ['#00000000', 0.56], ['#38000000', 0.84], ['#9E000000', 1]] })
    this.groove(width, height, 0.055)
    this.groove(width, height, 0.925)
    this.headcap(width, 0, 180)
    this.headcap(width, height - 5, 0)
  }

  @Builder
  groove(width: number, height: number, at: number) {
    Row()
      .width(Math.max(1.2, width * 0.04))
      .height(height)
      .position({ x: width * at, y: 0 })
      .linearGradient({ angle: 90, colors: [['#4D000000', 0], ['#1F000000', 0.55], ['#29FFFFFF', 1]] })
  }

  @Builder
  headcap(width: number, y: number, angle: number) {
    Column()
      .width(width)
      .height(5)
      .position({ x: 0, y: y })
      .linearGradient({ angle: angle, colors: [['#47FFFFFF', 0], ['#14FFFFFF', 0.55], ['#38000000', 0.8],
        ['#00000000', 1]] })
  }

  /** 平装书脊：平的，两侧折过去的地方暗下去，书顶一道细亮线。 */
  @Builder
  softShade(width: number, height: number) {
    Column()
      .width(width)
      .height(height)
      .linearGradient({ angle: 90, colors: [['#85000000', 0], ['#2B000000', 0.06], ['#1FFFFFFF', 0.12],
        ['#0DFFFFFF', 0.5], ['#14000000', 0.88], ['#30000000', 0.94], ['#8A000000', 1]] })
    Column()
      .width(width)
      .height(1)
      .backgroundColor('#2EFFFFFF')
  }

  /** 平放的一本，书名横排。 */
  @Builder
  lyingBook(item: ShelfCardItem, book: ShelfCardBook) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        this.coverArt(book, item.width, item.height)
        Column()
          .width(item.width)
          .height(item.height)
          .linearGradient({ angle: 180, colors: [['#73000000', 0], ['#1F000000', 0.08], ['#52FFFFFF', 0.22],
            ['#0DFFFFFF', 0.45], ['#1A000000', 0.8], ['#8C000000', 1]] })
        Row({ space: 3 }) {
          if (book.audio) {
            SymbolGlyph($r('sys.symbol.headphones'))
              .fontSize(10)
              .fontColor([book.ink])
          }
          Text(book.name)
            .layoutWeight(1)
            .fontSize(11)
            .letterSpacing(book.latin ? 0 : 1)
            .fontWeight(FontWeight.Medium)
            .fontColor(book.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textShadow({ radius: 4, color: book.halo })
        }
        .width(item.width)
        .height(item.height)
        .padding({ left: item.width * 0.13, right: book.unread !== 0 ? 26 : 8 })
      }
      .width(item.width)
      .height(item.height)
      .borderRadius(2)
      .backgroundColor(book.paper)
      .clip(true)
      if (book.unread !== 0) {
        Row() {
          this.badge(book)
        }
        .height(item.height)
        .position({ right: 6, top: 0 })
      }
    }
    .width(item.width)
    .height(item.height)
    .position({ x: item.x, y: item.y })
    .borderRadius(2)
    .shadow({ radius: 7, color: this.castColor(), offsetX: 3, offsetY: 3 })
    .accessibilityText(this.spoken(book))
    .onClick((): void => this.open(book))
  }

  /** 有声书：封套和滑出来的半张唱片。 */
  @Builder
  record(item: ShelfCardItem, book: ShelfCardBook) {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() {
        this.disc(book, item.height * ShelfCardLayout.RECORD_DISC)
      }
      .position({ x: item.width - item.height * ShelfCardLayout.RECORD_DISC,
        y: item.height * (1 - ShelfCardLayout.RECORD_DISC) - 3.5 })
      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.coverArt(book, item.height, item.height)
          Column()
            .width(item.height)
            .height(item.height)
            .linearGradient({ angle: 115, colors: [['#38FFFFFF', 0], ['#00FFFFFF', 0.42]] })
          Column()
            .width(item.height)
            .height(item.height)
            .linearGradient({ angle: 180, colors: [['#00000000', 0.5], ['#A8000000', 1]] })
          Row({ space: 3 }) {
            SymbolGlyph($r('sys.symbol.headphones'))
              .fontSize(11)
              .fontColor(['#FFFFFF'])
            Text(book.name)
              .layoutWeight(1)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width(item.height - 10)
          .height(14)
          .position({ x: 6, y: item.height - (item.book === 0 && book.percent >= 0 ? 25 : 19) })
          if (item.book === 0 && book.percent >= 0) {
            this.progressLine(book.percent, item.height - 12, 6, item.height - 8)
          }
        }
        .width(item.height)
        .height(item.height)
        .borderRadius(2)
        .backgroundColor(book.paper)
        .clip(true)
      }
      .width(item.height)
      .height(item.height)
      .borderRadius(2)
      .shadow({ radius: 7, color: this.castColor(), offsetX: 3, offsetY: 2 })
      if (book.unread !== 0) {
        Stack() {
          this.badge(book)
        }
        .position({ right: item.width - item.height - 5, top: -6 })
      }
    }
    .width(item.width)
    .height(item.height)
    .position({ x: item.x, y: item.y })
    .accessibilityText(this.spoken(book))
    .onClick((): void => this.open(book))
  }

  /** 唱片，画法同书柜（ShelfRecordDisc），不转。 */
  @Builder
  disc(book: ShelfCardBook, size: number) {
    Stack() {
      Column()
        .width(size)
        .height(size)
        .borderRadius(size / 2)
        .clip(true)
        .radialGradient({ center: [size / 2, size / 2], radius: 2, repeating: true,
          colors: [['#131313', 0], ['#131313', 0.5], ['#242424', 0.5], ['#242424', 1]] })
      Column()
        .width(size)
        .height(size)
        .borderRadius(size / 2)
        .clip(true)
        .sweepGradient({ center: [size / 2, size / 2], colors: [['#00FFFFFF', 0], ['#00FFFFFF', 0.05],
          ['#45FFFFFF', 0.095], ['#00FFFFFF', 0.15], ['#00FFFFFF', 0.55], ['#30FFFFFF', 0.595], ['#00FFFFFF', 0.65],
          ['#00FFFFFF', 1]] })
        .border({ width: 0.8, color: '#2EFFFFFF' })
      Stack() {
        this.coverArt(book, size / 2, size / 2)
      }
      .width(size / 2)
      .height(size / 2)
      .borderRadius(size / 4)
      .backgroundColor(book.paper)
      .clip(true)
      Column()
        .width(5)
        .height(5)
        .borderRadius(2.5)
        .backgroundColor('#E8E1D3')
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .backgroundColor('#141414')
    .shadow({ radius: 7, color: this.castColor(), offsetX: 4, offsetY: 2 })
  }
}
