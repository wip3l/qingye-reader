import { router } from '@kit.ArkUI';
import { SearchBook } from '@legado/sourceengine';
import { appDb } from '../../model/data/AppDatabase';
import { ExploreCoordinator, ExploreEntry, ExploreSourceOption } from '../../core/book/ExploreCoordinator';
import { ExploreResultCache, ExploreCacheHit } from '../../utils/ExploreResultCache';
import { ExploreCategoryHistoryStore } from '../../utils/ExploreCategoryHistoryStore';
import { SearchExploreSettingsStore } from '../../utils/SearchExploreSettingsStore';
import { SearchBookShelfHelper } from '../../utils/SearchBookShelfHelper';
import { ExploreRankStyle } from '../../utils/ExploreRankStyle';
import { ImmersiveMaterialRuntime } from '../../utils/ImmersiveMaterialRuntime';
import { HdsFeedback } from '../../utils/HdsFeedback';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { BookCover } from '../book/BookCover';

/** 左侧分类栏里的一组：组名（书源菜单里没有分组时为空）和组内分类。 */
class CarExploreGroup {
  title: string = '';
  entries: ExploreEntry[] = [];
}

/**
 * 车机布局的“发现”（方案 A 侧栏）：标题行是书源切换和大搜索框，左边按分组列出分类，右边两列书卡，
 * 前三名带奖牌色名次，书卡右侧一个圆钮加入书架。分类加载、缓存和网页验证与手机版发现页走同一套
 * （ExploreCoordinator、ExploreResultCache），选中的书源也与手机版共用一份记录。
 * 筛选、书源长按操作这类停车再做的事不放在这里。按 1280×720vp 设计、uiScale 缩放。
 */
@Component
export struct CarExplorePage {
  @Prop uiScale: number = 1;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  /** 页签重新显示时加一；刚从网页验证回来就重新取当前分类。 */
  @Prop @Watch('onRefresh') refreshTick: number = 0;
  @StorageProp('appDarkMode') appDarkMode: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageProp('exploreSourceCacheRevision') @Watch('onSourcesChanged') exploreSourceCacheRevision: number = 0;
  @StorageProp('searchExploreShowResultCover') showResultCover: boolean = true;
  @StorageProp('searchExploreUseBookshelfCoverGallery') useBookshelfCoverGallery: boolean = false;
  @StorageProp('searchExplorePromptAddToShelfOnBack') promptAddToShelfOnBack: boolean = true;
  @StorageLink('homeSearchActive') homeSearchActive: boolean = false;
  @State sourceOptions: ExploreSourceOption[] = [];
  @State selectedSourceUrl: string = '';
  @State platforms: string[] = [];
  @State selectedPlatform: string = '';
  @State groups: CarExploreGroup[] = [];
  @State selectedKey: string = '';
  @State books: SearchBook[] = [];
  @State loadingEntries: boolean = true;
  @State loadingBooks: boolean = false;
  @State loadingMore: boolean = false;
  @State status: string = '';
  @State verificationUrl: string = '';
  @State shelfKeys: string[] = [];
  @State addingKeys: string[] = [];
  @State showSourceMenu: boolean = false;
  @State showPlatformMenu: boolean = false;
  private coordinator: ExploreCoordinator = new ExploreCoordinator();
  private entries: ExploreEntry[] = [];
  private page: number = 1;
  private hasMore: boolean = true;
  private verificationTitle: string = '';
  private verificationContextToken: string = '';
  private loadVersion: number = 0;
  private alive: boolean = false;
  private restored: boolean = false;
  private gridScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.alive = true;
    this.loadEntries();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.coordinator.cancelPending();
  }

  onRefresh(): void {
    if (this.verificationUrl) this.loadBooks(true);
  }

  onSourcesChanged(): void {
    this.coordinator.clearExploreMenuCache();
    this.loadEntries();
  }

  // ───────────────────────── 加载 ─────────────────────────

  async loadEntries(): Promise<void> {
    const version = ++this.loadVersion;
    this.coordinator.cancelPending();
    let ready = false;
    this.loadingEntries = true;
    this.status = '';
    this.verificationUrl = '';
    try {
      const context = getContext(this);
      await appDb.init(context);
      if (!this.restored) {
        this.restored = true;
        const settings = await SearchExploreSettingsStore.load(context);
        this.selectedSourceUrl = settings.exploreSourceUrl || AppStorage.get<string>('exploreSourceUrl') || '';
        this.selectedPlatform = settings.explorePlatform || AppStorage.get<string>('explorePlatform') || '';
      }
      const options = await this.coordinator.getExploreSources();
      if (version !== this.loadVersion || !this.alive) return;
      this.sourceOptions = options;
      const option = options.find((item: ExploreSourceOption): boolean => item.sourceUrl === this.selectedSourceUrl) ||
        (options.length > 0 ? options[0] : null);
      this.selectedSourceUrl = option ? option.sourceUrl : '';
      if (!option) {
        this.entries = [];
        this.selectedKey = '';
        this.groups = [];
        this.books = [];
        this.status = '还没有可用于发现的书源，停车后在“我的 › 书源管理”里导入';
        return;
      }
      this.platforms = option.platforms.slice();
      this.normalizePlatform();
      const entries = await this.coordinator.getEntries(this.platforms.length > 0 ? this.selectedPlatform : '',
        option.sourceUrl);
      if (version !== this.loadVersion || !this.alive) return;
      if (this.platforms.length === 0 && this.coordinator.getDiscoveredFilters(option.sourceUrl).length === 0) {
        // 兼容书源脚本运行后才给出“平台/来源”选择器。
        const discovered = this.coordinator.getDiscoveredPlatforms(option.sourceUrl);
        if (discovered.length > 0) {
          this.platforms = discovered;
          this.normalizePlatform();
        }
      }
      this.entries = entries.filter((entry: ExploreEntry): boolean => entry.sourceUrl === option.sourceUrl);
      this.groups = this.buildGroups(this.entries);
      if (this.entries.length === 0) {
        this.books = [];
        this.selectedKey = '';
        this.status = this.coordinator.getNoticeMessage() || `${option.sourceName} 暂无可用发现分类`;
        return;
      }
      await ExploreCategoryHistoryStore.load(getContext(this));
      if (version !== this.loadVersion || !this.alive) return;
      const remembered = this.selectedKey && this.entryOf(this.selectedKey) ? this.selectedKey :
        ExploreCategoryHistoryStore.last(option.sourceUrl);
      this.selectedKey = remembered && this.entryOf(remembered) ? remembered : this.keyOf(this.entries[0]);
      ready = true;
    } catch (error) {
      if (version !== this.loadVersion) return;
      console.warn('[CarExplore] 加载发现分类失败:', error);
      this.entries = [];
      this.groups = [];
      this.books = [];
      this.selectedKey = '';
      this.status = '发现加载失败';
    } finally {
      if (version === this.loadVersion && this.alive) this.loadingEntries = false;
    }
    if (ready && version === this.loadVersion && this.alive) await this.loadBooks(false);
  }

  async loadBooks(forceRefresh: boolean): Promise<void> {
    const entry = this.entryOf(this.selectedKey);
    if (!entry) return;
    const version = ++this.loadVersion;
    const context = getContext(this);
    this.books = [];
    this.page = 1;
    this.hasMore = true;
    this.loadingMore = false;
    this.loadingBooks = true;
    this.status = '';
    this.verificationUrl = '';
    this.scrollGridToTop();
    try {
      if (forceRefresh) {
        await ExploreResultCache.clearSource(context, entry.sourceUrl);
      } else {
        const cached: ExploreCacheHit | null = await ExploreResultCache.load(context, entry.sourceUrl,
          this.selectedPlatform, entry.title, entry.url).catch((): null => null);
        if (version !== this.loadVersion || !this.alive) return;
        if (cached && cached.books.length > 0) {
          this.page = cached.pageCount;
          this.hasMore = cached.hasMore;
          await this.applyBooks(cached.books, version, true);
          return;
        }
      }
      const books = await this.coordinator.explore(entry, 1);
      if (version !== this.loadVersion || !this.alive) return;
      this.hasMore = books.length > 0;
      await this.applyBooks(books, version, false);
      if (books.length > 0) {
        ExploreResultCache.save(context, entry.sourceUrl, this.selectedPlatform, entry.title, entry.url,
          books, this.page, this.hasMore).catch((error: Error) => console.warn('[CarExplore] 保存发现缓存失败:', error));
      }
    } catch (error) {
      if (version !== this.loadVersion) return;
      console.warn('[CarExplore] 获取发现内容失败:', error);
      this.status = '发现内容获取失败';
    } finally {
      if (version === this.loadVersion && this.alive) this.loadingBooks = false;
    }
  }

  async applyBooks(books: SearchBook[], version: number, fromCache: boolean): Promise<void> {
    this.books = books;
    const keys = await SearchBookShelfHelper.syncShelfKeys(getContext(this), books);
    if (version !== this.loadVersion || !this.alive) return;
    this.shelfKeys = keys;
    if (fromCache) {
      this.verificationUrl = '';
    } else {
      this.verificationContextToken = AppStorage.get<string>('pendingVerificationContextToken') || '';
      this.verificationUrl = AppStorage.get<string>('pendingVerificationUrl') || '';
      this.verificationTitle = AppStorage.get<string>('pendingVerificationTitle') || '网页验证';
    }
    if (books.length === 0) {
      const name = this.selectedSource()?.sourceName || '书源';
      this.status = this.verificationUrl ? `${name} 可能需要网页验证` :
        (this.coordinator.getNoticeMessage() || '当前分类暂无结果');
    }
  }

  async loadMore(): Promise<void> {
    if (this.loadingBooks || this.loadingMore || !this.hasMore || this.books.length === 0) return;
    const entry = this.entryOf(this.selectedKey);
    if (!entry) return;
    const version = this.loadVersion;
    this.loadingMore = true;
    try {
      const next = await this.coordinator.explore(entry, this.page + 1);
      if (version !== this.loadVersion || !this.alive) return;
      const merged = this.books.slice();
      next.forEach((book: SearchBook): void => {
        if (!merged.some((item: SearchBook): boolean => item.origin === book.origin && item.bookUrl === book.bookUrl)) {
          merged.push(book);
        }
      });
      if (merged.length === this.books.length) {
        this.hasMore = false;
        return;
      }
      this.page++;
      this.books = merged;
      const keys = await SearchBookShelfHelper.syncShelfKeys(getContext(this), merged);
      if (version === this.loadVersion && this.alive) this.shelfKeys = keys;
      ExploreResultCache.save(getContext(this), entry.sourceUrl, this.selectedPlatform, entry.title, entry.url,
        merged, this.page, this.hasMore).catch((error: Error) => console.warn('[CarExplore] 保存发现缓存失败:', error));
    } catch (error) {
      console.warn('[CarExplore] 加载更多失败:', error);
    } finally {
      if (version === this.loadVersion && this.alive) this.loadingMore = false;
    }
  }

  buildGroups(entries: ExploreEntry[]): CarExploreGroup[] {
    const groups: CarExploreGroup[] = [];
    const seen = new Set<string>();
    entries.forEach((entry: ExploreEntry): void => {
      const key = this.keyOf(entry);
      if (seen.has(key)) return;
      seen.add(key);
      const title = (entry.groupTitle || '').trim();
      let group = groups.find((item: CarExploreGroup): boolean => item.title === title);
      if (!group) {
        group = new CarExploreGroup();
        group.title = title;
        groups.push(group);
      }
      group.entries.push(entry);
    });
    return groups;
  }

  normalizePlatform(): void {
    if (this.platforms.length === 0) {
      this.selectedPlatform = '';
    } else if (!this.platforms.includes(this.selectedPlatform)) {
      this.selectedPlatform = this.platforms[0];
    }
  }

  // ───────────────────────── 界面 ─────────────────────────

  build() {
    Column({ space: 19 * this.uiScale }) {
      Row({ space: 16 * this.uiScale }) {
        Text('发现')
          .fontSize(35 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .flexShrink(0)
        if (this.sourceOptions.length > 0) {
          this.sourcePill()
        }
        if (this.platforms.length > 0) {
          this.platformPill()
        }
        Blank()
        Row({ space: 11 * this.uiScale }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(23 * this.uiScale)
            .fontColor([this.primaryTextColor()])
          Text('搜索书名、作者')
            .fontSize(17 * this.uiScale)
            .fontColor(this.subTextColor())
            .maxLines(1)
        }
        .width(347 * this.uiScale)
        .constraintSize({ minWidth: 160 * this.uiScale })
        .flexShrink(1)
        .height(53 * this.uiScale)
        .padding({ left: 21 * this.uiScale, right: 21 * this.uiScale })
        .borderRadius(27 * this.uiScale)
        .pillStyle(this.uiScale, this.cardColor(), this.appDarkMode)
        .accessibilityText('搜索书名、作者')
        .onClick(() => {
          this.homeSearchActive = true;
        })
      }
      .width('100%')
      .height(64 * this.uiScale)

      Row({ space: 24 * this.uiScale }) {
        this.categoryRail()
        this.bookArea()
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .height('100%')
    .padding({
      top: this.topInset + 29 * this.uiScale,
      bottom: this.bottomInset + 32 * this.uiScale,
      right: 43 * this.uiScale,
      left: 16 * this.uiScale
    })
  }

  @Builder
  sourcePill() {
    Row({ space: 8 * this.uiScale }) {
      Text('书源')
        .fontSize(17 * this.uiScale)
        .fontColor(this.subTextColor())
      Text(this.selectedSource()?.sourceName || '')
        .fontSize(17 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 200 * this.uiScale })
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(17 * this.uiScale)
        .fontColor([this.subTextColor()])
    }
    .height(48 * this.uiScale)
    .padding({ left: 20 * this.uiScale, right: 17 * this.uiScale })
    .borderRadius(24 * this.uiScale)
    .pillStyle(this.uiScale, this.cardColor(), this.appDarkMode)
    .flexShrink(1)
    .accessibilityText(`切换书源，当前 ${this.selectedSource()?.sourceName || ''}`)
    .bindPopup(this.showSourceMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
      this.sourceMenu()
    }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
      this.showSourceMenu = false;
    }))
    .onClick(() => {
      this.showSourceMenu = !this.showSourceMenu;
    })
  }

  @Builder
  sourceMenu() {
    List({ space: 2 }) {
      ForEach(this.sourceOptions, (option: ExploreSourceOption) => {
        ListItem() {
          this.menuRow(option.sourceName, () => option.sourceUrl === this.selectedSourceUrl, () => {
            this.showSourceMenu = false;
            this.selectSource(option.sourceUrl);
          })
        }
      }, (option: ExploreSourceOption) => option.sourceUrl)
    }
    .width(300 * this.uiScale)
    .constraintSize({ maxHeight: 420 * this.uiScale })
    .scrollBar(BarState.Auto)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  platformPill() {
    Row({ space: 8 * this.uiScale }) {
      Text(this.selectedPlatform)
        .fontSize(17 * this.uiScale)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 140 * this.uiScale })
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(17 * this.uiScale)
        .fontColor([this.subTextColor()])
    }
    .height(48 * this.uiScale)
    .padding({ left: 20 * this.uiScale, right: 17 * this.uiScale })
    .borderRadius(24 * this.uiScale)
    .pillStyle(this.uiScale, this.cardColor(), this.appDarkMode)
    .flexShrink(1)
    .accessibilityText(`切换站点，当前 ${this.selectedPlatform}`)
    .bindPopup(this.showPlatformMenu, ImmersiveMaterialRuntime.popupMenuOptions(this.immersiveLightLevel, (): void => {
      this.platformMenu()
    }, Placement.BottomLeft, this.appDarkMode, this.accentColor(), () => {
      this.showPlatformMenu = false;
    }))
    .onClick(() => {
      this.showPlatformMenu = !this.showPlatformMenu;
    })
  }

  @Builder
  platformMenu() {
    List({ space: 2 }) {
      ForEach(this.platforms, (platform: string) => {
        ListItem() {
          this.menuRow(platform, () => platform === this.selectedPlatform, () => {
            this.showPlatformMenu = false;
            this.selectPlatform(platform);
          })
        }
      }, (platform: string) => platform)
    }
    .width(240 * this.uiScale)
    .constraintSize({ maxHeight: 420 * this.uiScale })
    .scrollBar(BarState.Auto)
    .padding(ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
  }

  @Builder
  menuRow(title: string, selected: () => boolean, action: () => void) {
    Row({ space: 10 * this.uiScale }) {
      Text(title)
        .fontSize(17 * this.uiScale)
        .fontWeight(selected() ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(selected() ? this.accentColor() : this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (selected()) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(17 * this.uiScale)
          .fontColor([this.accentColor()])
      }
    }
    .width('100%')
    .height(54 * this.uiScale)
    .padding({ left: 14 * this.uiScale, right: 14 * this.uiScale })
    .borderRadius(ImmersiveMaterialRuntime.POPUP_MENU_RADIUS - ImmersiveMaterialRuntime.POPUP_MENU_PADDING)
    .backgroundColor(selected() ? this.accentTint('14') : Color.Transparent)
    .accessibilitySelected(selected())
    .onClick(action)
  }

  @Builder
  categoryRail() {
    List({ space: 4 * this.uiScale }) {
      ForEach(this.groups, (group: CarExploreGroup) => {
        ListItemGroup({ header: this.groupHeader(group.title) }) {
          ForEach(group.entries, (entry: ExploreEntry) => {
            ListItem() {
              this.railItem(entry)
            }
          }, (entry: ExploreEntry) => this.keyOf(entry))
        }
      }, (group: CarExploreGroup) => `${group.title}:${group.entries.length}`)
    }
    .width(160 * this.uiScale)
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .padding({ bottom: 12 * this.uiScale })
  }

  @Builder
  groupHeader(title: string) {
    if (title) {
      Text(title)
        .fontSize(13 * this.uiScale)
        .fontColor(this.subTextColor())
        .letterSpacing(1 * this.uiScale)
        .width('100%')
        .padding({ left: 15 * this.uiScale, top: 12 * this.uiScale, bottom: 5 * this.uiScale })
    } else {
      Column()
        .width('100%')
        .height(0)
    }
  }

  @Builder
  railItem(entry: ExploreEntry) {
    Row({ space: 8 * this.uiScale }) {
      if (this.keyOf(entry) === this.selectedKey) {
        Column()
          .width(4 * this.uiScale)
          .height(19 * this.uiScale)
          .borderRadius(2 * this.uiScale)
          .backgroundColor(this.accentColor())
      }
      Text(entry.title)
        .fontSize(18 * this.uiScale)
        .fontWeight(this.keyOf(entry) === this.selectedKey ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.keyOf(entry) === this.selectedKey ? this.accentColor() : this.primaryTextColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(51 * this.uiScale)
    .padding({ left: (this.keyOf(entry) === this.selectedKey ? 15 : 27) * this.uiScale, right: 10 * this.uiScale })
    .borderRadius(16 * this.uiScale)
    .backgroundColor(this.keyOf(entry) === this.selectedKey ? this.cardColor() : Color.Transparent)
    .shadow(this.keyOf(entry) === this.selectedKey ?
      { radius: 12 * this.uiScale, color: this.appDarkMode ? '#33000000' : '#1A2E5A88', offsetY: 5 * this.uiScale } :
      { radius: 0, color: Color.Transparent })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
    .accessibilityText(entry.title)
    .accessibilitySelected(this.keyOf(entry) === this.selectedKey)
    .onClick(() => this.selectEntry(entry))
  }

  @Builder
  bookArea() {
    Stack() {
      if (this.books.length > 0) {
        Grid(this.gridScroller) {
          ForEach(this.books, (book: SearchBook, index: number) => {
            GridItem() {
              this.bookCard(book, index + 1)
            }
          }, (book: SearchBook) => `${book.origin}\n${book.bookUrl}`)
          if (this.loadingMore || !this.hasMore) {
            GridItem() {
              Text(this.loadingMore ? '正在加载更多…' : '已经到底了')
                .fontSize(14 * this.uiScale)
                .fontColor(this.subTextColor())
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 8 * this.uiScale, bottom: 8 * this.uiScale })
            }
            .columnStart(0)
            .columnEnd(1)
          }
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(16 * this.uiScale)
        .rowsGap(16 * this.uiScale)
        .width('100%')
        .height('100%')
        .padding({ top: 6 * this.uiScale, left: 6 * this.uiScale, bottom: 12 * this.uiScale })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .onReachEnd(() => {
          this.loadMore();
        })
      } else {
        Column({ space: 16 * this.uiScale }) {
          if (this.loadingEntries || this.loadingBooks) {
            LoadingProgress()
              .width(44 * this.uiScale)
              .height(44 * this.uiScale)
              .color(this.accentColor())
            Text(this.loadingEntries ? '正在加载发现分类…' : '正在加载…')
              .fontSize(17 * this.uiScale)
              .fontColor(this.subTextColor())
          } else {
            Text(this.status || '当前分类暂无结果')
              .fontSize(18 * this.uiScale)
              .fontColor(this.subTextColor())
              .textAlign(TextAlign.Center)
              .maxLines(3)
            Row({ space: 12 * this.uiScale }) {
              if (this.verificationUrl) {
                this.actionButton('去验证', () => true, () => this.openVerification())
              }
              if (this.selectedKey) {
                this.actionButton('重新加载', () => !this.verificationUrl, () => this.loadBooks(true))
              }
            }
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ left: 40 * this.uiScale, right: 40 * this.uiScale })
      }
    }
    .layoutWeight(1)
    .height('100%')
  }

  @Builder
  actionButton(label: string, primary: () => boolean, action: () => void) {
    Text(label)
      .fontSize(17 * this.uiScale)
      .fontWeight(FontWeight.Medium)
      .fontColor(primary() ? ThemeRuntime.onFillColor(this.accentColor()) : this.primaryTextColor())
      .height(52 * this.uiScale)
      .padding({ left: 28 * this.uiScale, right: 28 * this.uiScale })
      .borderRadius(26 * this.uiScale)
      .backgroundColor(primary() ? this.accentColor() : this.softFillColor())
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
      .onClick(action)
  }

  @Builder
  bookCard(book: SearchBook, rank: number) {
    Row({ space: 17 * this.uiScale }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack() {
          Text((book.name || '书').substring(0, 1))
            .fontSize(30 * this.uiScale)
            .fontColor(this.showResultCover ? this.subTextColor() : ThemeRuntime.onFillColor(this.accentColor()))
          if (this.showResultCover) {
            BookCover({
              bookUrl: book.bookUrl,
              origin: book.origin,
              coverUrl: book.coverUrl,
              name: book.name,
              author: book.author,
              useBookshelfCover: this.useBookshelfCoverGallery,
              placeholderColor: this.softFillColor(),
              cornerRadius: 8 * this.uiScale,
              decodeWidth: 200,
              decodeHeight: 266
            })
          }
        }
        .width(84 * this.uiScale)
        .height(112 * this.uiScale)
        .borderRadius(8 * this.uiScale)
        .clip(true)
        .backgroundColor(this.showResultCover ? this.softFillColor() : this.accentColor())
        .shadow({ radius: 12 * this.uiScale, color: '#33281E14', offsetY: 6 * this.uiScale })
        Text(`${rank}`)
          .width(29 * this.uiScale)
          .height(29 * this.uiScale)
          .borderRadius(15 * this.uiScale)
          .textAlign(TextAlign.Center)
          .fontSize(rank > 99 ? 11 * this.uiScale : 15 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(ExploreRankStyle.medalColor(rank, this.appDarkMode) || '#8C1F2329')
          .markAnchor({ x: 5 * this.uiScale, y: 5 * this.uiScale })
      }
      .flexShrink(0)
      Column({ space: 7 * this.uiScale }) {
        Text(book.name || '未知书名')
          .fontSize(21 * this.uiScale)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.byline(book))
          .fontSize(14 * this.uiScale)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text((book.intro || book.latestChapterTitle || '').replace(/\s+/g, ' ').trim())
          .fontSize(14 * this.uiScale)
          .lineHeight(22 * this.uiScale)
          .fontColor(this.subTextColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      this.shelfButton(book)
    }
    .width('100%')
    .height(144 * this.uiScale)
    .padding({ left: 16 * this.uiScale, right: 16 * this.uiScale })
    .borderRadius(21 * this.uiScale)
    .backgroundColor(this.cardColor())
    .shadow({ radius: 26 * this.uiScale, color: this.appDarkMode ? '#33000000' : '#14283446', offsetY: 12 * this.uiScale })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText(`第 ${rank} 名，${book.name}，${book.author || ''}`)
    .onClick(() => this.openDetail(book))
  }

  @Builder
  shelfButton(book: SearchBook) {
    Stack() {
      if (SearchBookShelfHelper.isBusy(book, this.addingKeys)) {
        LoadingProgress()
          .width(25 * this.uiScale)
          .height(25 * this.uiScale)
          .color(this.accentColor())
      } else {
        SymbolGlyph(SearchBookShelfHelper.isInShelf(book, this.shelfKeys) ? $r('sys.symbol.checkmark') :
          $r('sys.symbol.plus'))
          .fontSize(23 * this.uiScale)
          .fontColor([this.accentColor()])
      }
    }
    .width(48 * this.uiScale)
    .height(48 * this.uiScale)
    .borderRadius(24 * this.uiScale)
    .backgroundColor(this.accentSurfaceColor())
    .flexShrink(0)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .accessibilityText(SearchBookShelfHelper.isInShelf(book, this.shelfKeys) ? `${book.name} 已在书架` :
      `加入书架：${book.name}`)
    .onClick(() => this.addToShelf(book))
  }

  // ───────────────────────── 动作 ─────────────────────────

  selectSource(sourceUrl: string): void {
    if (sourceUrl === this.selectedSourceUrl) return;
    this.selectedSourceUrl = sourceUrl;
    this.selectedKey = '';
    this.platforms = [];
    this.saveSelection();
    this.loadEntries();
  }

  selectPlatform(platform: string): void {
    if (platform === this.selectedPlatform) return;
    this.selectedPlatform = platform;
    this.selectedKey = '';
    this.saveSelection();
    this.loadEntries();
  }

  selectEntry(entry: ExploreEntry): void {
    const key = this.keyOf(entry);
    if (key === this.selectedKey && this.books.length > 0) {
      this.scrollGridToTop();
      return;
    }
    this.selectedKey = key;
    ExploreCategoryHistoryStore.record(getContext(this), entry.sourceUrl, key);
    this.loadBooks(false);
  }

  saveSelection(): void {
    AppStorage.setOrCreate('exploreSourceUrl', this.selectedSourceUrl);
    AppStorage.setOrCreate('explorePlatform', this.selectedPlatform);
    SearchExploreSettingsStore.saveExploreSelection(getContext(this), this.selectedSourceUrl, this.selectedPlatform)
      .catch((error: Error) => console.warn('[CarExplore] 保存发现选择失败:', error));
  }

  async addToShelf(book: SearchBook): Promise<void> {
    if (SearchBookShelfHelper.isBusy(book, this.addingKeys)) return;
    if (SearchBookShelfHelper.isInShelf(book, this.shelfKeys)) {
      HdsFeedback.showToast('已在书架');
      return;
    }
    const key = SearchBookShelfHelper.keyOf(book);
    this.addingKeys = SearchBookShelfHelper.withAddedKey(this.addingKeys, key);
    try {
      const change = await SearchBookShelfHelper.addToShelf(getContext(this), book, this.getUIContext());
      let keys = this.shelfKeys;
      if (change.replacedKey && change.replacedKey !== change.shelfKey) {
        keys = SearchBookShelfHelper.withoutKey(keys, change.replacedKey);
      }
      this.shelfKeys = SearchBookShelfHelper.withAddedKey(keys, change.shelfKey);
      HdsFeedback.showToast('已加入书架');
    } catch (error) {
      console.warn('[CarExplore] 加入书架失败:', error);
      HdsFeedback.showToast('加入书架失败');
    } finally {
      this.addingKeys = SearchBookShelfHelper.withoutKey(this.addingKeys, key);
    }
  }

  openDetail(book: SearchBook): void {
    router.pushUrl({
      url: 'pages/SearchBookDetail',
      params: {
        sharedCoverId: '',
        bookUrl: book.bookUrl,
        tocUrl: book.tocUrl,
        origin: book.origin,
        originName: book.originName,
        name: book.name,
        author: book.author,
        kind: book.kind,
        status: book.status,
        coverUrl: book.coverUrl,
        intro: book.intro,
        latestChapterTitle: book.latestChapterTitle,
        updateTime: book.updateTime,
        wordCount: book.wordCount,
        type: String(book.type || 0),
        variable: book.variable || '',
        promptAddToShelfOnBack: this.promptAddToShelfOnBack ? 'true' : 'false',
        autoStartRead: 'false'
      }
    }).catch((error: Error) => console.warn('[CarExplore] 打开书籍详情失败:', error));
  }

  openVerification(): void {
    const url = this.verificationUrl || AppStorage.get<string>('pendingVerificationUrl') || '';
    if (!url) {
      HdsFeedback.showToast('暂无需要验证的网页');
      return;
    }
    router.pushUrl({
      url: 'pages/VerifyWeb',
      params: { url: url, title: this.verificationTitle || '网页验证', verificationContextToken: this.verificationContextToken }
    }).catch((error: Error) => console.warn('[CarExplore] 打开网页验证失败:', error));
  }

  scrollGridToTop(): void {
    try {
      this.gridScroller.scrollEdge(Edge.Top);
    } catch (_) {
    }
  }

  // ───────────────────────── 计算 ─────────────────────────

  keyOf(entry: ExploreEntry): string {
    return ExploreCategoryHistoryStore.entryKey(entry.title, entry.url);
  }

  entryOf(key: string): ExploreEntry | undefined {
    return this.entries.find((entry: ExploreEntry): boolean => this.keyOf(entry) === key);
  }

  selectedSource(): ExploreSourceOption | undefined {
    return this.sourceOptions.find((option: ExploreSourceOption): boolean => option.sourceUrl === this.selectedSourceUrl);
  }

  byline(book: SearchBook): string {
    const parts: string[] = [(book.author || '').trim() || '作者未知'];
    const kinds = (book.kind || '').split(/[,，、\s]+/).map((kind: string): string => kind.trim())
      .filter((kind: string): boolean => kind.length > 0 && kind.length <= 8).slice(0, 2);
    parts.push(...kinds);
    if (book.status) parts.push(book.status);
    return parts.join(' · ');
  }

  accentTint(alpha: string): string {
    const color = this.accentColor();
    return /^#[0-9A-Fa-f]{6}$/.test(color) ? `#${alpha}${color.substring(1)}` : this.softFillColor();
  }

  primaryTextColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.primaryTextColor(this.appDarkMode) : '';
  }

  subTextColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.subTextColor(this.appDarkMode) : '';
  }

  accentColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.accentColor(this.appDarkMode) : '';
  }

  accentSurfaceColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) : '';
  }

  cardColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.cardColor(this.appDarkMode) : '';
  }

  softFillColor(): string {
    return this.themeRevision >= 0 ? ThemeRuntime.softFillColor(this.appDarkMode) : '';
  }
}

@Extend(Row)
function pillStyle(scale: number, color: string, dark: boolean) {
  .backgroundColor(color)
  .shadow({ radius: 14 * scale, color: dark ? '#33000000' : '#14283446', offsetY: 5 * scale })
  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
}
