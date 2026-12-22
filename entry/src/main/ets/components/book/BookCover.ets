import { Book } from '@legado/sourceengine';
import { AppDatabase } from '../../model/data/AppDatabase';
import { BookIdentity } from '../../utils/BookIdentity';
import { BookCoverCache } from '../../utils/BookCoverCache';
import { CoverGallerySettings } from '../../utils/CoverGallerySettings';
import { CoverUrlNormalizer } from '../../utils/CoverUrlNormalizer';
import { SearchBookShelfHelper } from '../../utils/SearchBookShelfHelper';
import { ThemeBookCoverSettings } from '../../utils/ThemeBookCoverSettings';
import { CoverDimSettings } from '../../utils/CoverDimSettings';
import { PreparedResultCover } from '../../utils/ResultCoverPreparation';
import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { ThemeRuntime } from '../../theme/ThemeRuntime';
import { ThemeImageSlots } from '../../theme/ThemePackRegistry';
import { ThemeImageCrop } from '../../theme/share/ThemePackageFormat';
import { ThemeCroppedImage } from '../theme/ThemeCroppedImage';

/** 所有书籍展示入口共用书架的封面选择规则和多图轮播。 */
@Component
export struct BookCover {
  @Prop @Watch('onPreparedSelectionChanged') preparedSelection: PreparedResultCover | null = null;
  @Prop @Watch('onBookChanged') bookUrl: string = '';
  @Prop @Watch('onBookChanged') origin: string = '';
  @Prop @Watch('refreshCovers') coverUrl: string = '';
  @Prop @Watch('refreshCovers') customCoverUrl: string = '';
  @Prop @Watch('refreshCovers') name: string = '';
  @Prop @Watch('refreshCovers') author: string = '';
  @Prop @Watch('onBookChanged') useBookshelfCover: boolean = true;
  @Prop placeholderColor: ResourceColor = '#007DFF';
  @Prop cornerRadius: number = 6;
  @Prop decodeWidth: number = 360;
  @Prop decodeHeight: number = 480;
  /**
   * 已准备好的封面（preparedSelection）是否同步解码。默认同步，第一帧就带图；列表滑动中新建的格子、发现页新到的结果传 false，
   * 解码放到后台线程，不占滑动的帧，图到了再淡入（预加载的格子在滑进屏幕前通常已经解码完）。
   */
  @Prop syncDecode: boolean = true;
  /**
   * 调用方另外算好的同一张封面的清晰版（如超分结果，file:// 地址）。有值且封面已显示时盖在封面上淡入，
   * 仍在调暗层和主题边框之下；主题自带封面不用。
   */
  @Prop enhancedCover: string = '';
  /**
   * 主题书封边框的不透明度。圆形小封面（首页伴生条）传 0，不画边框；从圆盘飞到面板封面的飞行封面随进度从 0 渐到 1。
   * 边框没画满时主题自带封面按裁切铺满，不按边框的拉伸铺法，免得在方形、圆形里被压扁。
   */
  @Prop themeFrameOpacity: number = 1;
  @StorageProp('appDarkMode') @Watch('refreshCovers') appDarkMode: boolean = false;
  @StorageProp('bookshelfCoverAlbums') @Watch('refreshCovers') albums: string = '';
  @StorageProp('bookshelfLightCoverAlbumId') @Watch('refreshCovers') lightAlbum: string = '';
  @StorageProp('bookshelfDarkCoverAlbumId') @Watch('refreshCovers') darkAlbum: string = '';
  @StorageProp('bookshelfCoverApplyScope') @Watch('refreshCovers') applyScope: string = 'all';
  @StorageProp('bookshelfCoverTargetBooks') @Watch('refreshCovers') targetBooks: string = '';
  @StorageProp('bookshelfCoverReplaceAlbum') @Watch('refreshCovers') replaceAlbum: boolean = false;
  @StorageProp('bookshelfCoverAlbumMix') @Watch('refreshCovers') albumMix: boolean = false;
  @StorageProp('bookshelfCoverFallback') @Watch('refreshCovers') fallback: string = 'text';
  /** 有封面地址被确认取不到（或又取到了）：重新取图。 */
  @StorageProp('coverFailureRevision') @Watch('refreshCovers') coverFailureRevision: number = 0;
  @StorageProp('bookshelfCoverMode') @Watch('refreshCovers') coverMode: string = 'sequence';
  @StorageProp('appThemeBookCoverEnabled') @Watch('refreshCovers') themeCoverEnabled: boolean = false;
  @StorageProp('appThemeBookFrameEnabled') @Watch('refreshCovers') themeFrameEnabled: boolean = false;
  @StorageProp('themeRevision') @Watch('refreshCovers') themeRevision: number = 0;
  @StorageProp('shelfCoverSlotRevision') @Watch('refreshCovers') shelfCoverSlotRevision: number = 0;
  @StorageProp('shelfUpdateTime') @Watch('onBookChanged') shelfUpdateTime: number = 0;
  @StorageProp('bookshelfDarkCoverDim') darkCoverDim: boolean = false;
  @StorageProp('bookshelfDarkCoverDimLevel') darkCoverDimLevel: number = 20;
  /** 实际交给 Image 的地址。每个异步任务完成后直接替换数组，避免依赖全局刷新穿透 Builder。 */
  @State displayCovers: ResourceStr[] = [];
  @State covers: ResourceStr[] = [];
  @State themeFrame: ResourceStr = '';
  /** 正在显示主题自带的书籍封面（不一定有书框）。 */
  @State themeCover: boolean = false;
  @State interval: number = 3500;
  @State activeIndex: number = 0;
  @State loadedRevision: number = 0;
  @State decodedRevision: number = 0;
  private shelfBook: Book | null = null;
  /** shelfBook 是哪本书查来的：同一本书再查时先沿用它。 */
  private shelfBookKey: string = '';
  private loadedUrls: Set<string> = new Set();
  private decodedUrls: Set<string> = new Set();
  private requestSerial: number = 0;
  private mounted: boolean = false;
  private coverLoadSerial: number = 0;
  private retryCounts: Map<number, number> = new Map();
  private retryTimers: Map<number, number> = new Map();
  /** 上次按哪份已准备封面刷新的，见 onPreparedSelectionChanged。 */
  private preparedApplied: string = '';
  private readyNotified: ResourceStr | null = null;
  private readyPending: ResourceStr = '';
  private readyTimer: number = -1;
  onReadyCover: (url: ResourceStr) => void = (_url: ResourceStr): void => {};

  aboutToAppear(): void {
    this.mounted = true;
    this.onBookChanged();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.requestSerial++;
    this.coverLoadSerial++;
    this.clearCoverRetries();
    if (this.readyTimer >= 0) clearTimeout(this.readyTimer);
    this.readyTimer = -1;
  }

  onBookChanged(): void {
    const serial = ++this.requestSerial;
    if (this.preparedSelection) {
      this.onPreparedSelectionChanged();
      return;
    }
    // 同一本书的刷新（保存进度后的 shelfUpdateTime 等）先沿用已查到的书目，查回来再换。清空的话这一帧封面列表
    // 是空的，会露出占位色，查回来后图片还要重新解码一次——关听书页时大封面闪绿就是这样来的。
    const key = `${this.origin}|${this.bookUrl}`;
    if (key !== this.shelfBookKey) {
      this.shelfBook = null;
      this.shelfBookKey = key;
    }
    this.refreshCovers();
    if (!this.mounted || !this.useBookshelfCover || !this.bookUrl) return;
    this.loadShelfBook(serial);
  }

  private async loadShelfBook(serial: number): Promise<void> {
    try {
      await AppDatabase.getInstance().initWithContext(getContext(this));
      let book = await SearchBookShelfHelper.findShelfBookByKey(BookIdentity.keyOfUrl(this.bookUrl, this.origin));
      // 全局播放面板和统计记录只有 bookUrl；普通搜索结果不逐本查询数据库。
      if (!book && !this.origin) book = await AppDatabase.getInstance().getBook(this.bookUrl);
      if (!this.mounted || serial !== this.requestSerial) return;
      this.shelfBook = book;
      this.refreshCovers();
    } catch (error) {
      console.warn('读取书架封面失败:', error);
    }
  }

  coverBook(): Book {
    const book = this.shelfBook || new Book();
    if (!this.shelfBook) {
      book.bookUrl = this.bookUrl;
      book.origin = this.origin;
      book.coverUrl = this.coverUrl;
      book.customCoverUrl = this.customCoverUrl;
      book.name = this.name;
      book.author = this.author;
    }
    return book;
  }

  rawCoverList(): string[] {
    if (!this.useBookshelfCover) {
      const cover = CoverUrlNormalizer.normalize(this.coverUrl);
      return cover ? [cover] : [];
    }
    const book = this.coverBook();
    return CoverGallerySettings.getDisplayCoverList(book, this.appDarkMode, this.albums,
      this.lightAlbum, this.darkAlbum, this.applyScope, this.targetBooks, this.coverMode, this.replaceAlbum,
      this.albumMix, this.fallback);
  }

  refreshCovers(): void {
    if (this.preparedSelection) {
      this.onPreparedSelectionChanged();
      return;
    }
    this.preparedApplied = '';
    const themeCover = this.useBookshelfCover &&
      ThemeBookCoverSettings.enabledFor(this.coverBook(), this.appDarkMode, this.themeCoverEnabled);
    const covers: ResourceStr[] = themeCover ? ThemeBookCoverSettings.covers(this.coverBook(), this.appDarkMode, this.coverMode) : this.rawCoverList();
    this.themeFrame = this.useBookshelfCover ? ThemeBookCoverSettings.frameIf(this.appDarkMode, this.themeFrameEnabled) : '';
    this.themeCover = themeCover;
    this.interval = themeCover ? ThemeBookCoverSettings.interval(this.coverBook()) : 3500;
    if (JSON.stringify(covers) !== JSON.stringify(this.covers)) {
      this.covers = covers;
      this.activeIndex = 0;
    }
    this.resolveDisplayCovers();
  }

  onPreparedSelectionChanged(): void {
    const prepared = this.preparedSelection;
    if (!prepared) return;
    // 对象类型的 @Prop 每次父组件刷新都是一份新拷贝，内容没变也会走到这里。结果列表里任何一本的封面准备好，
    // 在场的每个封面都会被刷新一遍；照做的话要重置封面列表（轮播随之重建）、取消并重启进行中的下载。
    const applied = JSON.stringify([prepared.firstImage, prepared.covers, prepared.frame, prepared.interval, prepared.themeCover]);
    if (applied === this.preparedApplied) return;
    this.preparedApplied = applied;
    this.themeFrame = prepared.frame;
    this.themeCover = prepared.themeCover;
    this.interval = prepared.interval;
    if (JSON.stringify(prepared.covers) !== JSON.stringify(this.covers)) {
      this.covers = prepared.covers.slice();
      this.activeIndex = 0;
    }
    if (prepared.firstImage) {
      this.loadedUrls.add(JSON.stringify(prepared.firstImage));
      this.loadedRevision++;
    }
    this.resolveDisplayCovers();
  }

  private clearCoverRetries(): void {
    this.retryTimers.forEach((timer: number) => clearTimeout(timer));
    this.retryTimers.clear();
    this.retryCounts.clear();
  }

  private resolveDisplayCovers(): void {
    const serial = ++this.coverLoadSerial;
    this.clearCoverRetries();
    this.displayCovers = this.covers.map((raw: ResourceStr): ResourceStr => {
      if (typeof raw !== 'string' || !/^https?:\/\//i.test(raw)) return raw;
      return BookCoverCache.resolveCachedCover(getContext(this), raw);
    });
    this.notifyReadyCover();
    if (!this.mounted) return;
    this.covers.forEach((raw: ResourceStr, index: number) => {
      if (typeof raw === 'string' && /^https?:\/\//i.test(raw) && !this.displayCovers[index]) {
        this.loadDisplayCover(raw, index, serial);
      }
    });
  }

  private async loadDisplayCover(raw: string, index: number, serial: number): Promise<void> {
    try {
      const resolved = await BookCoverCache.resolveCover(getContext(this), raw);
      if (!this.mounted || serial !== this.coverLoadSerial) return;
      // 下载失败时 resolveCover 为旧调用方保留网络地址；这里不再重复交给 Image 发起无头请求。
      if (!resolved || /^https?:\/\//i.test(resolved)) {
        this.scheduleCoverRetry(index, serial, false);
        return;
      }
      this.displayCovers = this.displayCovers.map((value: ResourceStr, position: number): ResourceStr =>
        position === index ? resolved : value);
      this.notifyReadyCover();
    } catch (_) {
      if (this.mounted && serial === this.coverLoadSerial) this.scheduleCoverRetry(index, serial, false);
    }
  }

  private scheduleCoverRetry(index: number, serial: number, invalidate: boolean): void {
    const raw = this.covers[index];
    if (typeof raw !== 'string' || !/^https?:\/\//i.test(raw) || this.retryTimers.has(index)) return;
    const count = this.retryCounts.get(index) || 0;
    if (count >= 2) return;
    this.retryCounts.set(index, count + 1);
    const timer = setTimeout(() => {
      this.retryTimers.delete(index);
      if (!this.mounted || serial !== this.coverLoadSerial) return;
      if (invalidate) BookCoverCache.deleteCachedCover(getContext(this), raw);
      this.loadDisplayCover(raw, index, serial);
    }, 750 * (count + 1));
    this.retryTimers.set(index, timer);
  }

  private markFailed(url: ResourceStr): void {
    const index = this.displayCovers.indexOf(url);
    if (!this.mounted || index < 0 || !url) return;
    this.loadedUrls.delete(JSON.stringify(url));
    this.displayCovers = this.displayCovers.map((value: ResourceStr, position: number): ResourceStr =>
      position === index ? '' : value);
    this.notifyReadyCover();
    const raw = this.covers[index];
    if (typeof raw === 'string' && raw && !/^https?:\/\//i.test(raw)) {
      BookCoverCache.checkLocalCover(getContext(this), raw).catch((): void => {});
    }
    this.scheduleCoverRetry(index, this.coverLoadSerial, true);
  }

  activeCover(): ResourceStr {
    return this.displayCovers[this.activeIndex] || '';
  }

  isActiveCoverReady(): boolean {
    return this.loadedRevision >= 0 && this.loadedUrls.has(JSON.stringify(this.activeCover()));
  }

  /**
   * 回调一律延后到当前任务之后再发，且只在变化时发。这里常在父组件刷新本组件参数的过程中被调到（@Prop 变化 →
   * @Watch），同步回调时父组件在自己的渲染里读写状态：读，会把这个封面节点记成那个状态的依赖；写，又把它标脏。
   * 框架在一次重绘里循环处理到没有脏节点为止，两个封面对同一个键报出不同结果时就永远停不下来，主线程卡死被系统结束。
   */
  notifyReadyCover(): void {
    if (!this.mounted) return;
    this.readyPending = this.isActiveCoverReady() ? this.activeCover() : '';
    if (this.readyTimer >= 0) return;
    this.readyTimer = setTimeout((): void => {
      this.readyTimer = -1;
      if (!this.mounted || this.readyPending === this.readyNotified) return;
      this.readyNotified = this.readyPending;
      this.onReadyCover(this.readyPending);
    }, 0);
  }

  markLoaded(url: ResourceStr): void {
    if (!url) return;
    const key = JSON.stringify(url);
    if (!this.loadedUrls.has(key)) {
      if (this.loadedUrls.size > 200) this.loadedUrls.clear();
      this.loadedUrls.add(key);
      this.loadedRevision++;
    }
    this.notifyReadyCover();
  }

  dimOpacity(): number {
    return CoverDimSettings.opacity(this.appDarkMode, this.darkCoverDim, this.darkCoverDimLevel);
  }

  /** 深色模式调暗封面：压在图片自己的颜色上，透明底的封面不会多出一块深色底；主题封面不调暗。 */
  dimFilter(): number[] {
    return CoverDimSettings.filter(this.themeCover ? 0 : this.dimOpacity());
  }

  preparedSync(): boolean {
    return this.preparedSelection !== null && this.syncDecode;
  }

  /** 后台解码完成的地址：淡入只看这里。loadedUrls 对已准备的首图是提前记上的，不代表已经解码。 */
  isDecoded(url: ResourceStr): boolean {
    return this.decodedRevision >= 0 && this.decodedUrls.has(JSON.stringify(url));
  }

  markDecoded(url: ResourceStr): void {
    const key = JSON.stringify(url);
    if (this.decodedUrls.has(key)) return;
    if (this.decodedUrls.size > 200) this.decodedUrls.clear();
    this.decodedUrls.add(key);
    this.decodedRevision++;
  }

  /** 主题包动图封面取景时记下的显示区域。 */
  themeCrop(url: ResourceStr): ThemeImageCrop | null {
    return this.themeCover ? ThemeAssetRegistry.imageCrop(ThemeImageSlots.COVER, url, this.appDarkMode) : null;
  }

  @Builder
  coverImage(url: ResourceStr) {
    if (this.themeCrop(url)) {
      ThemeCroppedImage({ src: url, crop: this.themeCrop(url) ?? new ThemeImageCrop(),
        syncLoad: this.preparedSync(),
        onLoaded: () => this.markLoaded(url),
        onFailed: () => this.markFailed(url) })
        .width('100%')
        .height('100%')
        .borderRadius(this.cornerRadius)
        .clip(true)
    } else {
      Image(url)
        // Prepared result images are small, validated local files; first paint must contain the image.
        .syncLoad(this.preparedSync())
        .width('100%')
        .height('100%')
        .objectFit(this.themeCover && this.themeFrame && this.themeFrameOpacity >= 1 ? ImageFit.Fill : ImageFit.Cover)
        .sourceSize({ width: this.decodeWidth, height: this.decodeHeight })
        .borderRadius(this.cornerRadius)
        .colorFilter(this.dimFilter())
        .onComplete(() => {
          this.markDecoded(url);
          this.markLoaded(url);
        })
        .onError(() => this.markFailed(url))
        // 后台解码的图到了再淡入；同步解码的第一帧就带图，不淡入。
        .opacity(this.preparedSelection === null || this.syncDecode || this.isDecoded(url) ? 1 : 0)
        .animation({ duration: 150, curve: Curve.EaseOut })
    }
  }

  build() {
    Stack() {
      if (!this.isActiveCoverReady() && this.preparedSelection?.firstImage) {
        Image(this.preparedSelection.firstImage)
          .syncLoad(this.syncDecode)
          .width('100%')
          .height('100%')
          .sourceSize({ width: this.decodeWidth, height: this.decodeHeight })
          .objectFit(this.themeCover && this.themeFrame && this.themeFrameOpacity >= 1 ? ImageFit.Fill : ImageFit.Cover)
          .colorFilter(this.dimFilter())
      } else if (!this.isActiveCoverReady()) {
        Column() {
          Text((this.name || '书').substring(0, 1))
            .fontSize(24)
            .fontColor(ThemeRuntime.onFillColor(this.placeholderColor))
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.placeholderColor)
        // 首字色块是不透明的，调暗照旧盖一层；封面图自己用滤镜压暗（见 dimFilter）。
        if (!this.themeCover && this.dimOpacity() > 0) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#000000')
            .opacity(this.dimOpacity())
            .hitTestBehavior(HitTestMode.None)
        }
      }
      if (this.covers.length === 1) {
        // Builder 的按值参数不能承担异步地址绑定；以实际地址为 key，地址改变时重建对应 Image。
        ForEach(this.displayCovers, (cover: ResourceStr) => {
          if (cover) {
            this.coverImage(cover)
          }
        }, (cover: ResourceStr, index: number) => JSON.stringify([index, cover]))
      } else if (this.covers.length > 1) {
        Swiper() {
          ForEach(this.displayCovers, (cover: ResourceStr) => {
            Stack() {
              if (cover) {
                this.coverImage(cover)
              }
            }
            .width('100%')
            .height('100%')
          }, (cover: ResourceStr, index: number) => JSON.stringify([index, cover]))
        }
        .width('100%')
        .height('100%')
        .index(this.activeIndex)
        .autoPlay(true)
        .interval(this.interval)
        .indicator(false)
        .loop(true)
        .disableSwipe(true)
        .onChange((index: number) => {
          this.activeIndex = index;
          this.notifyReadyCover();
        })
      }
      if (this.enhancedCover && !this.themeCover && this.isActiveCoverReady()) {
        Image(this.enhancedCover)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .borderRadius(this.cornerRadius)
          .colorFilter(this.dimFilter())
          .transition(TransitionEffect.OPACITY.animation({ duration: 280, curve: Curve.EaseOut }))
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.themeFrame && this.themeFrameOpacity > 0) {
        Image(this.themeFrame)
          .syncLoad(this.preparedSync())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .opacity(this.themeFrameOpacity)
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(this.cornerRadius)
    .clip(true)
  }
}
