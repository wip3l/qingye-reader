import { Context } from '@kit.AbilityKit';
import preferences from '@ohos.data.preferences';
import { CloudSyncChangeTracker } from '../account/CloudSyncChangeTracker';
import { BookshelfCoverBadgeSettings } from './BookshelfCoverBadgeSettings';
import { ShelfOrnaments } from './ShelfOrnaments';
import { ShelfFolderLooks } from './ShelfFolderLook';
import { AmbientSoundStyles } from './AmbientSoundStyles';

export class BookshelfDisplaySettings {
  showTags: boolean = true;
  showSource: boolean = true;
  showIntro: boolean = true;
  showFullIntro: boolean = false;
  showProgressBar: boolean = false;
  showLastReadTime: boolean = true;
  showLastReadChapter: boolean = false;
  showTypeBadge: boolean = true;
  // 空串代表旧版数据；必须等旧开关读完后再迁移，不能用默认布局覆盖用户偏好。
  coverBadges: string = '';
  // 封面标识里未读章节的样子：number 显示章数，dot 只显示一个红点（各布局和书柜书脊都按它）。
  unreadBadgeStyle: string = 'number';
  layoutMode: string = 'companion';
  lastReadLeafMode: string = 'adaptive';
  // 平铺布局里上次阅读的书是否置顶：off 不置顶，medium 跨两列的展开书本，large 占满一整行的继续阅读卡片。
  lastReadPinMode: string = 'large';
  lastReadPinCount: number = 1;
  bookOpenAnimation: boolean = true;
  // 书架顶部按类型（小说、漫画、有声书等）分页；关闭后所有书平铺在一页。
  typeCategoryEnabled: boolean = true;
  // 分类栏里是否有“全部”一项。
  showAllTypeTab: boolean = true;
  // 陪伴布局网格里的书高矮不一、少数斜靠；关闭后一样大、全部立正。
  companionStagger: boolean = true;
  // 陪伴布局书本的投影与封面斜向打光；关闭后书本不再投下阴影，书脊与压槽保留。
  companionCoverShadow: boolean = true;
  // 书柜布局：书脊上显不显示书名（键名沿用旧的“书名签”开关）；层间与层末空位放不放摆件。
  bookcaseTitleSlip: boolean = true;
  bookcaseDecor: boolean = true;
  // 摆出哪几件摆件、各自摆在哪（格式见 ShelfOrnaments）；位置为空串时用默认摆放。
  bookcaseDecorPieces: string = ShelfOrnaments.ALL;
  bookcaseDecorPlaces: string = '';
  // 摆件的互动：长按拖动摆放、闹钟指针跟系统时间走、点干花和烛台的动效、点收音机开关背景声。
  bookcaseDecorDrag: boolean = true;
  bookcaseDecorClockLive: boolean = true;
  bookcaseDecorEffects: boolean = true;
  bookcaseDecorSound: boolean = true;
  // 书柜的操作提示：抽出一本书、点收音机时在旁边出一个小气泡。
  bookcaseHints: boolean = true;
  // 书柜预先抽出最近阅读的几本（0 不抽出、1、2）：打开书架时它们已经抽出一半露出封面，点一下就打开。
  bookcasePrePull: number = 0;
  // 书柜顶上的“继续阅读”大书，和它下面一直显示的分类栏（按阅读状态 status 或按类型 type）。后加的两项：升级时已经在用书柜的
  // 默认不显示，之后换成书柜的默认显示（见 fillBookcaseHead）。
  bookcaseHero: boolean = true;
  bookcaseTabs: boolean = true;
  bookcaseTabsBy: string = 'status';
  // 书柜里文件夹的样子：window 开窗书盒、slipcase 函套、filebox 杂志盒、band 束带（见 ShelfFolderLooks）。
  bookcaseFolderStyle: string = 'filebox';
  // 文件夹的盒面用不用主题的文件夹图片；关闭后不管主题有没有这张图，一律按主题色取色。
  bookcaseFolderThemeImage: boolean = true;
  // 书柜里摆放选“自动”的书：false 错落（有斜靠、有平放），true 整齐（全部竖放）。
  bookcaseTidy: boolean = false;
  // 书柜每层末尾留多少空：full 铺满、some 少量、loose 宽松（手动排序时每层按用户摆的，不看这一项）。
  bookcaseSlack: string = 'some';
  // 书柜每层没放满时空位放在哪：scatter 散开（自动错落，手动时拖到哪停哪）、left 靠左（都挤在左边）。
  bookcaseSpacing: string = 'scatter';
  // 书柜没放满的层末尾放一个书挡；样式 board 同材板挡（跟搁板同色）、metal 拉丝金属、acrylic 磨砂亚克力（染主题色）。
  bookcaseEnds: boolean = true;
  bookcaseEndStyle: string = 'board';
  // 背景声：哪一种自然声（见 AmbientSoundStyles）、相对音量 0–100、朗读和听书时调低（lower）还是暂停（pause）。
  ambientSoundStyle: string = 'rain';
  ambientSoundVolume: number = 60;
  ambientSoundDuck: string = 'lower';
  // 书脊书名的样式：slip 题签（纸签上写书名）、print 素印（只有字）、gilt 烫金（金字加上下金线）、label 皮标（深色皮签压金字）。
  bookcaseTitleStyle: string = 'slip';
  // 书柜里有声书（唱片封套）的书名放哪：bar 封套底条、slip 侧标题签（跟书脊书名样式）、tab 顶部标签。书脊不显示书名时都不画。
  bookcaseRecordTitle: string = 'bar';
  // 羊皮纸书封：书柜里的书脊和封面换成纯色纸面，书名印在纸上。
  bookcaseParchment: boolean = false;
  // 羊皮纸的纸色：cover 取原封面主色再调淡，palette 从固定色板里按书分配。
  bookcaseParchmentTone: string = 'cover';
  // 陪伴布局里主题分组插画的摆法：hardcover 插画当封面做成一本精装书（默认）；stack 不用插画，照普通分组叠起组里的书；
  // image 只显示插画，铺满一本书的位置。
  companionThemeFolderMode: string = 'hardcover';
  // 陪伴布局里有声书的画法：record 唱片封套（默认），book 和其他书一样画成立体书。
  companionAudioStyle: string = 'record';
  // 陪伴布局问候与书架之间的“阅读小记”卡片。
  companionReadingNote: boolean = true;
  // 平铺布局封面的描边、投影与底色；关闭后封面直接放在书架上，透明底的主题封面不再有灰色卡片。
  tileCoverFrame: boolean = true;
  // 平铺布局“全部”页的分组：mixed 文件夹和书混在一起排（默认），row 收成置顶书籍下面的一排小文件夹，
  // off 不放文件夹、摊开所有书（分组从左上角切换）。
  tileGroupMode: string = 'mixed';
  // 陪伴布局左上角问候语：time 按时段的内置文案，custom 用自己写的（可含占位符），off 不显示。
  greetingMode: string = 'time';
  // 自定义文案的第一个时段，同时是只认这两项的旧数据；分时段的完整内容在 greetingSlots。
  greetingTitle: string = '';
  greetingSubtitle: string = '';
  // 自定义文案的时段列表（JSON，见 ShelfGreetingTemplate.parseSlots）；空串表示只有上面两行、全天一条。
  greetingSlots: string = '';
  // 陪伴布局书架网格上方的标题；空串显示默认文案。
  companionSectionTitle: string = '';
  // 打开应用后在后台检查书架上连载书的新章节；关闭后只在下拉书架时检查。属于网页解析的设置项。
  autoRefresh: boolean = true;
  // 沉浸书架：进入书架时收起顶部按钮行和底栏，手指往下滑才出现。
  immersive: boolean = false;
  // 沉浸时的顶部按钮：pull 只在顶部下拉时出现、几秒后收起；menu 右上角只留一个菜单按钮。
  immersiveButtons: string = 'pull';
  // 冷启动时回到上次所在的分组和书籍分类；关闭后每次都从书架首页开始。
  rememberGroup: boolean = false;
  // 冷启动（不是从卡片、接续、导入等入口打开）时直接打开上次阅读的书，返回即回到书架。
  continueReadingOnLaunch: boolean = false;
}

export class BookshelfDisplaySettingsStore {
  private static readonly STORE_NAME: string = 'bookshelf_display_settings';
  private static readonly KEY_SHOW_TAGS: string = 'bookshelfShowTags';
  private static readonly KEY_SHOW_SOURCE: string = 'bookshelfShowSource';
  private static readonly KEY_SHOW_INTRO: string = 'bookshelfShowIntro';
  private static readonly KEY_SHOW_FULL_INTRO: string = 'bookshelfShowFullIntro';
  private static readonly KEY_SHOW_PROGRESS_BAR: string = 'bookshelfShowProgressBar';
  private static readonly KEY_SHOW_LAST_READ_TIME: string = 'bookshelfShowLastReadTime';
  private static readonly KEY_SHOW_LAST_READ_CHAPTER: string = 'bookshelfShowLastReadChapter';
  private static readonly KEY_SHOW_TYPE_BADGE: string = 'bookshelfShowTypeBadge';
  private static readonly KEY_COVER_BADGES: string = 'bookshelfCoverBadges';
  private static readonly KEY_UNREAD_BADGE_STYLE: string = 'bookshelfUnreadBadgeStyle';
  private static readonly KEY_LAYOUT_MODE: string = 'bookshelfLayoutMode';
  private static readonly KEY_LAST_READ_LEAF_MODE: string = 'bookshelfLastReadLeafMode';
  private static readonly KEY_LAST_READ_PIN_MODE: string = 'bookshelfLastReadPinMode';
  private static readonly KEY_LAST_READ_PIN_COUNT: string = 'bookshelfLastReadPinCount';
  private static readonly KEY_BOOK_OPEN_ANIMATION: string = 'bookshelfBookOpenAnimation';
  private static readonly KEY_TYPE_CATEGORY_ENABLED: string = 'bookshelfTypeCategoryEnabled';
  private static readonly KEY_SHOW_ALL_TYPE_TAB: string = 'bookshelfShowAllTypeTab';
  private static readonly KEY_COMPANION_STAGGER: string = 'bookshelfCompanionStagger';
  private static readonly KEY_COMPANION_COVER_SHADOW: string = 'bookshelfCompanionCoverShadow';
  private static readonly KEY_BOOKCASE_TITLE_SLIP: string = 'bookshelfBookcaseTitleSlip';
  private static readonly KEY_BOOKCASE_DECOR: string = 'bookshelfBookcaseDecor';
  private static readonly KEY_BOOKCASE_TITLE_STYLE: string = 'bookshelfBookcaseTitleStyle';
  private static readonly KEY_BOOKCASE_RECORD_TITLE: string = 'bookshelfBookcaseRecordTitle';
  private static readonly KEY_BOOKCASE_DECOR_PIECES: string = 'bookshelfBookcaseDecorPieces';
  private static readonly KEY_BOOKCASE_DECOR_PLACES: string = 'bookshelfBookcaseDecorPlaces';
  private static readonly KEY_BOOKCASE_DECOR_DRAG: string = 'bookshelfBookcaseDecorDrag';
  private static readonly KEY_BOOKCASE_DECOR_CLOCK_LIVE: string = 'bookshelfBookcaseDecorClockLive';
  private static readonly KEY_BOOKCASE_DECOR_EFFECTS: string = 'bookshelfBookcaseDecorEffects';
  private static readonly KEY_BOOKCASE_DECOR_SOUND: string = 'bookshelfBookcaseDecorSound';
  private static readonly KEY_BOOKCASE_HINTS: string = 'bookshelfBookcaseHints';
  private static readonly KEY_BOOKCASE_PRE_PULL: string = 'bookshelfBookcasePrePull';
  private static readonly KEY_BOOKCASE_HERO: string = 'bookshelfBookcaseHero';
  private static readonly KEY_BOOKCASE_TABS: string = 'bookshelfBookcaseTabs';
  private static readonly KEY_BOOKCASE_TABS_BY: string = 'bookshelfBookcaseTabsBy';
  private static readonly KEY_BOOKCASE_FOLDER_STYLE: string = 'bookshelfBookcaseFolderStyle';
  private static readonly KEY_BOOKCASE_FOLDER_THEME_IMAGE: string = 'bookshelfBookcaseFolderThemeImage';
  private static readonly KEY_BOOKCASE_TIDY: string = 'bookshelfBookcaseTidy';
  private static readonly KEY_BOOKCASE_SLACK: string = 'bookshelfBookcaseSlack';
  private static readonly KEY_BOOKCASE_SPACING: string = 'bookshelfBookcaseSpacing';
  private static readonly KEY_BOOKCASE_ENDS: string = 'bookshelfBookcaseEnds';
  private static readonly KEY_BOOKCASE_END_STYLE: string = 'bookshelfBookcaseEndStyle';
  private static readonly KEY_AMBIENT_SOUND_STYLE: string = 'ambientSoundStyle';
  private static readonly KEY_AMBIENT_SOUND_VOLUME: string = 'ambientSoundVolume';
  private static readonly KEY_AMBIENT_SOUND_DUCK: string = 'ambientSoundDuck';
  private static readonly KEY_BOOKCASE_PARCHMENT: string = 'bookshelfBookcaseParchment';
  private static readonly KEY_BOOKCASE_PARCHMENT_TONE: string = 'bookshelfBookcaseParchmentTone';
  private static readonly KEY_COMPANION_THEME_FOLDER_MODE: string = 'bookshelfCompanionThemeFolderMode';
  private static readonly KEY_COMPANION_AUDIO_STYLE: string = 'bookshelfCompanionAudioStyle';
  private static readonly KEY_COMPANION_READING_NOTE: string = 'bookshelfCompanionReadingNote';
  private static readonly KEY_TILE_COVER_FRAME: string = 'bookshelfTileCoverFrame';
  private static readonly KEY_TILE_GROUP_MODE: string = 'bookshelfTileGroupMode';
  private static readonly KEY_GREETING_MODE: string = 'bookshelfGreetingMode';
  private static readonly KEY_GREETING_TITLE: string = 'bookshelfGreetingTitle';
  private static readonly KEY_GREETING_SUBTITLE: string = 'bookshelfGreetingSubtitle';
  private static readonly KEY_GREETING_SLOTS: string = 'bookshelfGreetingSlots';
  private static readonly KEY_COMPANION_SECTION_TITLE: string = 'bookshelfCompanionSectionTitle';
  private static readonly KEY_AUTO_REFRESH: string = 'bookshelfAutoRefresh';
  private static readonly KEY_IMMERSIVE: string = 'bookshelfImmersive';
  private static readonly KEY_IMMERSIVE_BUTTONS: string = 'bookshelfImmersiveButtons';
  private static readonly KEY_REMEMBER_GROUP: string = 'bookshelfRememberGroup';
  private static readonly KEY_CONTINUE_READING: string = 'bookshelfContinueReadingOnLaunch';
  static readonly DEFAULT_COMPANION_SECTION_TITLE: string = '书架里，还有故事';
  static readonly COMPANION_SECTION_TITLE_MAX_LENGTH: number = 20;
  // 4.4.956 起书架默认使用“陪伴”布局：升级后把已有设置统一改一次，之后用户自己改的布局不再动。
  private static readonly KEY_COMPANION_LAYOUT_MIGRATED: string = 'bookshelfCompanionLayoutMigrated';
  private static cachedSettings: BookshelfDisplaySettings | null = null;

  /** 卡片进程读设置前调用：丢掉本进程的首选项缓存，主应用刚改过的才读得到。主应用里不要调。 */
  static async dropPreferencesCache(context: Context): Promise<void> {
    await preferences.removePreferencesFromCache(context, BookshelfDisplaySettingsStore.STORE_NAME);
  }

  /** 未读样式（number / dot），直接读首选项，桌面卡片用。 */
  static async loadUnreadBadgeStyle(context: Context): Promise<string> {
    const store = await preferences.getPreferences(context, BookshelfDisplaySettingsStore.STORE_NAME);
    return BookshelfDisplaySettingsStore.normalizeUnreadBadgeStyle(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_UNREAD_BADGE_STYLE, 'number'));
  }

  static async load(context: Context): Promise<BookshelfDisplaySettings> {
    if (BookshelfDisplaySettingsStore.cachedSettings) {
      return BookshelfDisplaySettingsStore.clone(BookshelfDisplaySettingsStore.cachedSettings);
    }
    const store = await preferences.getPreferences(context, BookshelfDisplaySettingsStore.STORE_NAME);
    const settings = new BookshelfDisplaySettings();
    settings.showTags = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_TAGS, true);
    settings.showSource = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_SOURCE, true);
    settings.showIntro = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_INTRO, true);
    settings.showFullIntro = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_FULL_INTRO, false);
    settings.showProgressBar = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_PROGRESS_BAR, false);
    settings.showLastReadTime = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_TIME, true);
    settings.showLastReadChapter = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_CHAPTER, false);
    settings.showTypeBadge = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_TYPE_BADGE, true);
    settings.coverBadges = BookshelfCoverBadgeSettings.normalize(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_COVER_BADGES, ''), settings.showTypeBadge, settings.showSource);
    settings.unreadBadgeStyle = BookshelfDisplaySettingsStore.normalizeUnreadBadgeStyle(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_UNREAD_BADGE_STYLE, 'number'));
    settings.layoutMode = BookshelfDisplaySettingsStore.normalizeLayoutMode(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_LAYOUT_MODE, 'companion'));
    settings.lastReadLeafMode = BookshelfDisplaySettingsStore.normalizeLastReadLeafMode(
      await BookshelfDisplaySettingsStore.getString(
        store, BookshelfDisplaySettingsStore.KEY_LAST_READ_LEAF_MODE, 'adaptive'));
    settings.lastReadPinMode = BookshelfDisplaySettingsStore.normalizeLastReadPinMode(
      await BookshelfDisplaySettingsStore.getString(
        store, BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_MODE, 'large'));
    const pinCount = await store.get(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_COUNT, 1);
    settings.lastReadPinCount = BookshelfDisplaySettingsStore.normalizeLastReadPinCount(
      typeof pinCount === 'number' ? pinCount : 1);
    settings.bookOpenAnimation = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOK_OPEN_ANIMATION, true);
    settings.typeCategoryEnabled = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_TYPE_CATEGORY_ENABLED, true);
    settings.showAllTypeTab = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_SHOW_ALL_TYPE_TAB, true);
    settings.companionStagger = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_COMPANION_STAGGER, true);
    settings.companionCoverShadow = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_COMPANION_COVER_SHADOW, true);
    settings.bookcaseTitleSlip = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_SLIP, true);
    settings.bookcaseDecor = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR, true);
    settings.bookcaseTitleStyle = BookshelfDisplaySettingsStore.normalizeBookcaseTitleStyle(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_STYLE, 'slip'));
    settings.bookcaseRecordTitle = BookshelfDisplaySettingsStore.normalizeRecordTitle(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_RECORD_TITLE, 'bar'));
    settings.bookcaseDecorPieces = ShelfOrnaments.normalizePieces(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PIECES, ShelfOrnaments.ALL));
    settings.bookcaseDecorPlaces = ShelfOrnaments.normalizePlaces(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PLACES, ''));
    settings.bookcaseDecorDrag = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_DRAG, true);
    settings.bookcaseDecorClockLive = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_CLOCK_LIVE, true);
    settings.bookcaseDecorEffects = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_EFFECTS, true);
    settings.bookcaseDecorSound = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_SOUND, true);
    settings.bookcaseHints = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_HINTS, true);
    settings.bookcaseFolderStyle = ShelfFolderLooks.normalizeStyle(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_STYLE, 'filebox'));
    settings.bookcaseFolderThemeImage = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_THEME_IMAGE, true);
    settings.bookcaseTidy = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_TIDY, false);
    settings.bookcaseSlack = BookshelfDisplaySettingsStore.normalizeBookcaseSlack(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_SLACK, 'some'));
    settings.bookcaseSpacing = BookshelfDisplaySettingsStore.normalizeBookcaseSpacing(await BookshelfDisplaySettingsStore
      .getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_SPACING, 'scatter'));
    settings.bookcaseEnds = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_ENDS, true);
    settings.bookcaseEndStyle = BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_END_STYLE, 'board'));
    const prePull = await store.get(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PRE_PULL, 0);
    settings.bookcasePrePull = BookshelfDisplaySettingsStore.normalizeBookcasePrePull(
      typeof prePull === 'number' ? prePull : 0);
    settings.ambientSoundStyle = AmbientSoundStyles.normalize(await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_STYLE, 'rain'));
    const ambientVolume = await store.get(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_VOLUME, 60);
    settings.ambientSoundVolume = BookshelfDisplaySettingsStore.normalizeAmbientVolume(
      typeof ambientVolume === 'number' ? ambientVolume : 60);
    settings.ambientSoundDuck = BookshelfDisplaySettingsStore.normalizeAmbientDuck(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_DUCK, 'lower'));
    settings.bookcaseParchment = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT, false);
    settings.bookcaseParchmentTone = BookshelfDisplaySettingsStore.normalizeParchmentTone(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT_TONE,
        'cover'));
    settings.companionThemeFolderMode = BookshelfDisplaySettingsStore.normalizeThemeFolderMode(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_COMPANION_THEME_FOLDER_MODE,
        'hardcover'));
    settings.companionAudioStyle = BookshelfDisplaySettingsStore.normalizeCompanionAudioStyle(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_COMPANION_AUDIO_STYLE,
        'record'));
    settings.companionReadingNote = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_COMPANION_READING_NOTE, true);
    settings.tileCoverFrame = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_TILE_COVER_FRAME, true);
    settings.tileGroupMode = BookshelfDisplaySettingsStore.normalizeTileGroupMode(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_TILE_GROUP_MODE, 'mixed'));
    settings.greetingMode = BookshelfDisplaySettingsStore.normalizeGreetingMode(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_GREETING_MODE, 'time'));
    settings.greetingTitle = await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_GREETING_TITLE, '');
    settings.greetingSubtitle = await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_GREETING_SUBTITLE, '');
    settings.greetingSlots = await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_GREETING_SLOTS, '');
    settings.companionSectionTitle = await BookshelfDisplaySettingsStore.getString(
      store, BookshelfDisplaySettingsStore.KEY_COMPANION_SECTION_TITLE, '');
    settings.autoRefresh = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_AUTO_REFRESH, true);
    settings.immersive = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_IMMERSIVE, false);
    settings.immersiveButtons = BookshelfDisplaySettingsStore.normalizeImmersiveButtons(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_IMMERSIVE_BUTTONS, 'pull'));
    settings.rememberGroup = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_REMEMBER_GROUP, false);
    settings.continueReadingOnLaunch = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_CONTINUE_READING, false);
    if (!(await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_COMPANION_LAYOUT_MIGRATED, false))) {
      settings.layoutMode = 'companion';
      await store.put(BookshelfDisplaySettingsStore.KEY_LAYOUT_MODE, 'companion');
      await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_LAYOUT_MIGRATED, true);
      await store.flush();
      // 记为本机偏好变更，下次云同步把新布局带给其他设备，而不是被云端旧值改回。
      CloudSyncChangeTracker.markApplicationPreferenceChanged();
    }
    // 还没存过时看现在是不是书柜布局，所以放在布局定下来之后。
    const headDefault = settings.layoutMode !== 'bookcase';
    settings.bookcaseHero = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_HERO, headDefault);
    settings.bookcaseTabs = await BookshelfDisplaySettingsStore.getBoolean(
      store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS, headDefault);
    settings.bookcaseTabsBy = BookshelfDisplaySettingsStore.normalizeBookcaseTabsBy(
      await BookshelfDisplaySettingsStore.getString(store, BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS_BY, 'status'));
    BookshelfDisplaySettingsStore.cachedSettings = BookshelfDisplaySettingsStore.clone(settings);
    return settings;
  }

  static async save(context: Context, settings: BookshelfDisplaySettings): Promise<void> {
    settings = BookshelfDisplaySettingsStore.clone(settings);
    const store = await preferences.getPreferences(context, BookshelfDisplaySettingsStore.STORE_NAME);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_TAGS, settings.showTags);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_SOURCE, settings.showSource);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_INTRO, settings.showIntro);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_FULL_INTRO, settings.showFullIntro);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_PROGRESS_BAR, settings.showProgressBar);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_TIME, settings.showLastReadTime);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_CHAPTER, settings.showLastReadChapter);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_TYPE_BADGE, settings.showTypeBadge !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_COVER_BADGES, settings.coverBadges);
    await store.put(BookshelfDisplaySettingsStore.KEY_UNREAD_BADGE_STYLE, settings.unreadBadgeStyle);
    await store.put(BookshelfDisplaySettingsStore.KEY_LAYOUT_MODE,
      BookshelfDisplaySettingsStore.normalizeLayoutMode(settings.layoutMode));
    await store.put(BookshelfDisplaySettingsStore.KEY_LAST_READ_LEAF_MODE,
      BookshelfDisplaySettingsStore.normalizeLastReadLeafMode(settings.lastReadLeafMode));
    await store.put(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_MODE,
      BookshelfDisplaySettingsStore.normalizeLastReadPinMode(settings.lastReadPinMode));
    await store.put(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_COUNT, settings.lastReadPinCount);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOK_OPEN_ANIMATION, settings.bookOpenAnimation !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_TYPE_CATEGORY_ENABLED, settings.typeCategoryEnabled !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_SHOW_ALL_TYPE_TAB, settings.showAllTypeTab !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_STAGGER, settings.companionStagger !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_COVER_SHADOW, settings.companionCoverShadow !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_SLIP, settings.bookcaseTitleSlip !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR, settings.bookcaseDecor !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_STYLE,
      BookshelfDisplaySettingsStore.normalizeBookcaseTitleStyle(settings.bookcaseTitleStyle));
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_RECORD_TITLE,
      BookshelfDisplaySettingsStore.normalizeRecordTitle(settings.bookcaseRecordTitle));
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PIECES, settings.bookcaseDecorPieces);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PLACES, settings.bookcaseDecorPlaces);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_DRAG, settings.bookcaseDecorDrag);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_CLOCK_LIVE, settings.bookcaseDecorClockLive);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_EFFECTS, settings.bookcaseDecorEffects);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_SOUND, settings.bookcaseDecorSound);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_HINTS, settings.bookcaseHints);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_STYLE, settings.bookcaseFolderStyle);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_THEME_IMAGE, settings.bookcaseFolderThemeImage);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TIDY, settings.bookcaseTidy);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_SLACK, settings.bookcaseSlack);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_SPACING, settings.bookcaseSpacing);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_ENDS, settings.bookcaseEnds);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_END_STYLE, settings.bookcaseEndStyle);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PRE_PULL, settings.bookcasePrePull);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_HERO, settings.bookcaseHero);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS, settings.bookcaseTabs);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS_BY, settings.bookcaseTabsBy);
    await store.put(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_STYLE, settings.ambientSoundStyle);
    await store.put(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_VOLUME, settings.ambientSoundVolume);
    await store.put(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_DUCK, settings.ambientSoundDuck);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT, settings.bookcaseParchment === true);
    await store.put(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT_TONE,
      BookshelfDisplaySettingsStore.normalizeParchmentTone(settings.bookcaseParchmentTone));
    await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_THEME_FOLDER_MODE,
      BookshelfDisplaySettingsStore.normalizeThemeFolderMode(settings.companionThemeFolderMode));
    await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_AUDIO_STYLE,
      BookshelfDisplaySettingsStore.normalizeCompanionAudioStyle(settings.companionAudioStyle));
    await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_READING_NOTE, settings.companionReadingNote !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_TILE_COVER_FRAME, settings.tileCoverFrame !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_TILE_GROUP_MODE,
      BookshelfDisplaySettingsStore.normalizeTileGroupMode(settings.tileGroupMode));
    await store.put(BookshelfDisplaySettingsStore.KEY_GREETING_MODE, settings.greetingMode);
    await store.put(BookshelfDisplaySettingsStore.KEY_GREETING_TITLE, settings.greetingTitle);
    await store.put(BookshelfDisplaySettingsStore.KEY_GREETING_SUBTITLE, settings.greetingSubtitle);
    await store.put(BookshelfDisplaySettingsStore.KEY_GREETING_SLOTS, settings.greetingSlots);
    await store.put(BookshelfDisplaySettingsStore.KEY_COMPANION_SECTION_TITLE, settings.companionSectionTitle);
    await store.put(BookshelfDisplaySettingsStore.KEY_AUTO_REFRESH, settings.autoRefresh !== false);
    await store.put(BookshelfDisplaySettingsStore.KEY_IMMERSIVE, settings.immersive === true);
    await store.put(BookshelfDisplaySettingsStore.KEY_IMMERSIVE_BUTTONS,
      BookshelfDisplaySettingsStore.normalizeImmersiveButtons(settings.immersiveButtons));
    await store.put(BookshelfDisplaySettingsStore.KEY_REMEMBER_GROUP, settings.rememberGroup === true);
    await store.put(BookshelfDisplaySettingsStore.KEY_CONTINUE_READING, settings.continueReadingOnLaunch === true);
    await store.flush();
    BookshelfDisplaySettingsStore.cachedSettings = BookshelfDisplaySettingsStore.clone(settings);
    CloudSyncChangeTracker.markApplicationPreferenceChanged();
  }

  /** 书架长按问候语与书架设置共用：只改问候语几项，其余设置取当前内存里的值。 */
  static async saveGreeting(
    context: Context, mode: string, title: string, subtitle: string, slots: string
  ): Promise<void> {
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.greetingMode = BookshelfDisplaySettingsStore.normalizeGreetingMode(mode);
    settings.greetingTitle = title;
    settings.greetingSubtitle = subtitle;
    settings.greetingSlots = slots;
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    await BookshelfDisplaySettingsStore.save(context, settings);
  }

  /** 书架长按标题与书架设置共用：只改书架标题，其余设置取当前内存里的值。空串即恢复默认。 */
  static async saveCompanionSectionTitle(context: Context, title: string): Promise<void> {
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.companionSectionTitle = title.trim();
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    await BookshelfDisplaySettingsStore.save(context, settings);
  }

  static companionSectionTitleText(title: string): string {
    const text = (title || '').trim();
    return text ? text : BookshelfDisplaySettingsStore.DEFAULT_COMPANION_SECTION_TITLE;
  }

  static applyToStorage(settings: BookshelfDisplaySettings): void {
    settings = BookshelfDisplaySettingsStore.clone(settings);
    BookshelfDisplaySettingsStore.cachedSettings = BookshelfDisplaySettingsStore.clone(settings);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_TAGS, settings.showTags);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_SOURCE, settings.showSource);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_INTRO, settings.showIntro);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_FULL_INTRO, settings.showFullIntro);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_PROGRESS_BAR, settings.showProgressBar);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_TIME, settings.showLastReadTime);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_CHAPTER, settings.showLastReadChapter);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_TYPE_BADGE, settings.showTypeBadge !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COVER_BADGES, settings.coverBadges);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_UNREAD_BADGE_STYLE, settings.unreadBadgeStyle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_LAYOUT_MODE,
      BookshelfDisplaySettingsStore.normalizeLayoutMode(settings.layoutMode));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_LAST_READ_LEAF_MODE,
      BookshelfDisplaySettingsStore.normalizeLastReadLeafMode(settings.lastReadLeafMode));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_MODE,
      BookshelfDisplaySettingsStore.normalizeLastReadPinMode(settings.lastReadPinMode));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_COUNT, settings.lastReadPinCount);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOK_OPEN_ANIMATION,
      settings.bookOpenAnimation !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_TYPE_CATEGORY_ENABLED,
      settings.typeCategoryEnabled !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_SHOW_ALL_TYPE_TAB, settings.showAllTypeTab !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COMPANION_STAGGER, settings.companionStagger !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COMPANION_COVER_SHADOW,
      settings.companionCoverShadow !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_SLIP, settings.bookcaseTitleSlip !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR, settings.bookcaseDecor !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_STYLE,
      BookshelfDisplaySettingsStore.normalizeBookcaseTitleStyle(settings.bookcaseTitleStyle));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_RECORD_TITLE,
      BookshelfDisplaySettingsStore.normalizeRecordTitle(settings.bookcaseRecordTitle));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PIECES, settings.bookcaseDecorPieces);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PLACES, settings.bookcaseDecorPlaces);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_DRAG, settings.bookcaseDecorDrag);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_CLOCK_LIVE, settings.bookcaseDecorClockLive);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_EFFECTS, settings.bookcaseDecorEffects);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_SOUND, settings.bookcaseDecorSound);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_HINTS, settings.bookcaseHints);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_STYLE, settings.bookcaseFolderStyle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_THEME_IMAGE,
      settings.bookcaseFolderThemeImage);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TIDY, settings.bookcaseTidy);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_SLACK, settings.bookcaseSlack);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_SPACING, settings.bookcaseSpacing);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_ENDS, settings.bookcaseEnds);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_END_STYLE, settings.bookcaseEndStyle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PRE_PULL, settings.bookcasePrePull);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_HERO, settings.bookcaseHero);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS, settings.bookcaseTabs);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS_BY,
      BookshelfDisplaySettingsStore.normalizeBookcaseTabsBy(settings.bookcaseTabsBy));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_STYLE, settings.ambientSoundStyle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_VOLUME, settings.ambientSoundVolume);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_DUCK, settings.ambientSoundDuck);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT, settings.bookcaseParchment === true);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT_TONE,
      BookshelfDisplaySettingsStore.normalizeParchmentTone(settings.bookcaseParchmentTone));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COMPANION_THEME_FOLDER_MODE,
      BookshelfDisplaySettingsStore.normalizeThemeFolderMode(settings.companionThemeFolderMode));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COMPANION_AUDIO_STYLE,
      BookshelfDisplaySettingsStore.normalizeCompanionAudioStyle(settings.companionAudioStyle));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COMPANION_READING_NOTE,
      settings.companionReadingNote !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_TILE_COVER_FRAME, settings.tileCoverFrame !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_TILE_GROUP_MODE,
      BookshelfDisplaySettingsStore.normalizeTileGroupMode(settings.tileGroupMode));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_GREETING_MODE, settings.greetingMode);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_GREETING_TITLE, settings.greetingTitle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_GREETING_SUBTITLE, settings.greetingSubtitle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_GREETING_SLOTS, settings.greetingSlots);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_COMPANION_SECTION_TITLE, settings.companionSectionTitle);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_AUTO_REFRESH, settings.autoRefresh !== false);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_IMMERSIVE, settings.immersive === true);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_IMMERSIVE_BUTTONS,
      BookshelfDisplaySettingsStore.normalizeImmersiveButtons(settings.immersiveButtons));
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_REMEMBER_GROUP, settings.rememberGroup === true);
    AppStorage.setOrCreate(BookshelfDisplaySettingsStore.KEY_CONTINUE_READING,
      settings.continueReadingOnLaunch === true);
  }

  static fromStorage(): BookshelfDisplaySettings {
    const settings = new BookshelfDisplaySettings();
    settings.showTags = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_TAGS) ?? true;
    settings.showSource = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_SOURCE) ?? true;
    settings.showIntro = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_INTRO) ?? true;
    settings.showFullIntro = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_FULL_INTRO) ?? false;
    settings.showProgressBar = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_PROGRESS_BAR) ?? false;
    settings.showLastReadTime = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_TIME) ?? true;
    settings.showLastReadChapter = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_LAST_READ_CHAPTER) ?? false;
    settings.showTypeBadge = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_TYPE_BADGE) ?? true;
    settings.coverBadges = BookshelfCoverBadgeSettings.normalize(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_COVER_BADGES) ?? '', settings.showTypeBadge, settings.showSource);
    settings.unreadBadgeStyle = BookshelfDisplaySettingsStore.normalizeUnreadBadgeStyle(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_UNREAD_BADGE_STYLE) ?? 'number');
    settings.layoutMode = BookshelfDisplaySettingsStore.normalizeLayoutMode(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_LAYOUT_MODE) ?? 'companion');
    settings.lastReadLeafMode = BookshelfDisplaySettingsStore.normalizeLastReadLeafMode(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_LAST_READ_LEAF_MODE) ?? 'adaptive');
    settings.lastReadPinMode = BookshelfDisplaySettingsStore.normalizeLastReadPinMode(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_MODE) ?? 'large');
    settings.lastReadPinCount = BookshelfDisplaySettingsStore.normalizeLastReadPinCount(
      AppStorage.get<number>(BookshelfDisplaySettingsStore.KEY_LAST_READ_PIN_COUNT) ?? 1);
    settings.bookOpenAnimation = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOK_OPEN_ANIMATION) ?? true;
    settings.typeCategoryEnabled =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_TYPE_CATEGORY_ENABLED) ?? true;
    settings.showAllTypeTab = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_SHOW_ALL_TYPE_TAB) ?? true;
    settings.companionStagger =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_COMPANION_STAGGER) ?? true;
    settings.companionCoverShadow =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_COMPANION_COVER_SHADOW) ?? true;
    settings.bookcaseTitleSlip =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_SLIP) ?? true;
    settings.bookcaseDecor =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR) ?? true;
    settings.bookcaseTitleStyle = BookshelfDisplaySettingsStore.normalizeBookcaseTitleStyle(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TITLE_STYLE) ?? 'slip');
    settings.bookcaseRecordTitle = BookshelfDisplaySettingsStore.normalizeRecordTitle(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_RECORD_TITLE) ?? 'bar');
    settings.bookcaseDecorPieces = ShelfOrnaments.normalizePieces(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PIECES) ?? ShelfOrnaments.ALL);
    settings.bookcaseDecorPlaces = ShelfOrnaments.normalizePlaces(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_PLACES) ?? '');
    settings.bookcaseDecorDrag =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_DRAG) ?? true;
    settings.bookcaseDecorClockLive =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_CLOCK_LIVE) ?? true;
    settings.bookcaseDecorEffects =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_EFFECTS) ?? true;
    settings.bookcaseDecorSound =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_DECOR_SOUND) ?? true;
    settings.bookcaseHints = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_HINTS) ?? true;
    settings.bookcaseFolderStyle = ShelfFolderLooks.normalizeStyle(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_STYLE) ?? 'filebox');
    settings.bookcaseFolderThemeImage =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_FOLDER_THEME_IMAGE) ?? true;
    settings.bookcaseTidy = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TIDY) ?? false;
    settings.bookcaseSlack = BookshelfDisplaySettingsStore.normalizeBookcaseSlack(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_SLACK) ?? 'some');
    settings.bookcaseSpacing = BookshelfDisplaySettingsStore.normalizeBookcaseSpacing(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_SPACING) ?? 'scatter');
    settings.bookcaseEnds = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_ENDS) ?? true;
    settings.bookcaseEndStyle = BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_END_STYLE) ?? 'board');
    settings.bookcasePrePull = BookshelfDisplaySettingsStore.normalizeBookcasePrePull(
      AppStorage.get<number>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PRE_PULL) ?? 0);
    settings.bookcaseHero =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_HERO) ?? settings.layoutMode !== 'bookcase';
    settings.bookcaseTabs =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS) ?? settings.layoutMode !== 'bookcase';
    settings.bookcaseTabsBy = BookshelfDisplaySettingsStore.normalizeBookcaseTabsBy(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_TABS_BY) ?? 'status');
    settings.ambientSoundStyle = AmbientSoundStyles.normalize(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_STYLE) ?? 'rain');
    settings.ambientSoundVolume = BookshelfDisplaySettingsStore.normalizeAmbientVolume(
      AppStorage.get<number>(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_VOLUME) ?? 60);
    settings.ambientSoundDuck = BookshelfDisplaySettingsStore.normalizeAmbientDuck(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_AMBIENT_SOUND_DUCK) ?? 'lower');
    settings.bookcaseParchment =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT) ?? false;
    settings.bookcaseParchmentTone = BookshelfDisplaySettingsStore.normalizeParchmentTone(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_BOOKCASE_PARCHMENT_TONE) ?? 'cover');
    settings.companionThemeFolderMode = BookshelfDisplaySettingsStore.normalizeThemeFolderMode(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_COMPANION_THEME_FOLDER_MODE) ?? 'hardcover');
    settings.companionAudioStyle = BookshelfDisplaySettingsStore.normalizeCompanionAudioStyle(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_COMPANION_AUDIO_STYLE) ?? 'record');
    settings.companionReadingNote =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_COMPANION_READING_NOTE) ?? true;
    settings.tileCoverFrame = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_TILE_COVER_FRAME) ?? true;
    settings.tileGroupMode = BookshelfDisplaySettingsStore.normalizeTileGroupMode(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_TILE_GROUP_MODE) ?? 'mixed');
    settings.greetingMode = BookshelfDisplaySettingsStore.normalizeGreetingMode(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_GREETING_MODE) ?? 'time');
    settings.greetingTitle = AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_GREETING_TITLE) ?? '';
    settings.greetingSubtitle = AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_GREETING_SUBTITLE) ?? '';
    settings.greetingSlots = AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_GREETING_SLOTS) ?? '';
    settings.companionSectionTitle =
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_COMPANION_SECTION_TITLE) ?? '';
    settings.autoRefresh = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_AUTO_REFRESH) ?? true;
    settings.immersive = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_IMMERSIVE) ?? false;
    settings.immersiveButtons = BookshelfDisplaySettingsStore.normalizeImmersiveButtons(
      AppStorage.get<string>(BookshelfDisplaySettingsStore.KEY_IMMERSIVE_BUTTONS) ?? 'pull');
    settings.rememberGroup = AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_REMEMBER_GROUP) ?? false;
    settings.continueReadingOnLaunch =
      AppStorage.get<boolean>(BookshelfDisplaySettingsStore.KEY_CONTINUE_READING) ?? false;
    return settings;
  }

  private static async getBoolean(
    store: preferences.Preferences,
    key: string,
    fallback: boolean
  ): Promise<boolean> {
    const value = await store.get(key, fallback);
    return typeof value === 'boolean' ? value : fallback;
  }

  private static async getString(
    store: preferences.Preferences,
    key: string,
    fallback: string
  ): Promise<string> {
    const value = await store.get(key, fallback);
    return typeof value === 'string' ? value : fallback;
  }

  static normalizeLayoutMode(value: string): string {
    if (value === 'loose' || value === 'compact' || value === 'companion' || value === 'bookcase') {
      return value;
    }
    return 'tile';
  }

  static normalizeImmersiveButtons(value: string): string {
    return value === 'menu' ? 'menu' : 'pull';
  }

  static normalizeGreetingMode(value: string): string {
    return value === 'custom' || value === 'off' ? value : 'time';
  }

  static normalizeBookcaseTitleStyle(value: string): string {
    return value === 'print' || value === 'gilt' || value === 'label' ? value : 'slip';
  }

  /** 有声书书名的放法：bar 封套底条、slip 侧标题签、tab 顶部标签。 */
  static normalizeRecordTitle(value: string): string {
    return value === 'slip' || value === 'tab' ? value : 'bar';
  }

  static normalizeAmbientVolume(value: number): number {
    return value >= 0 && value <= 100 ? Math.round(value) : 60;
  }

  static normalizeAmbientDuck(value: string): string {
    return value === 'pause' ? 'pause' : 'lower';
  }

  static normalizeBookcaseSlack(value: string): string {
    return value === 'full' || value === 'loose' ? value : 'some';
  }

  static normalizeBookcaseSpacing(value: string): string {
    return value === 'left' ? 'left' : 'scatter';
  }

  static normalizeBookcaseEndStyle(value: string): string {
    return value === 'metal' || value === 'acrylic' ? value : 'board';
  }

  static normalizeUnreadBadgeStyle(value: string): string {
    return value === 'dot' ? 'dot' : 'number';
  }

  static normalizeBookcasePrePull(value: number): number {
    return value === 1 || value === 2 ? value : 0;
  }

  /** 书柜分类栏按什么分：type 按书籍类型，其余都按阅读状态 status。 */
  static normalizeBookcaseTabsBy(value: string): string {
    return value === 'type' ? 'type' : 'status';
  }

  /**
   * 旧版本同步来的设置里没有顶上的大书和分类栏两项：本机已经是书柜的沿用本机的；本机原来不是书柜、这次跟着换成书柜的
   * 按升级处理，不显示。
   */
  static fillBookcaseHead(remote: BookshelfDisplaySettings, local: BookshelfDisplaySettings): void {
    const known = local.layoutMode === 'bookcase';
    const fallback = remote.layoutMode !== 'bookcase';
    if (typeof remote.bookcaseHero !== 'boolean') remote.bookcaseHero = known ? local.bookcaseHero : fallback;
    if (typeof remote.bookcaseTabs !== 'boolean') remote.bookcaseTabs = known ? local.bookcaseTabs : fallback;
    if (typeof remote.bookcaseTabsBy !== 'string') remote.bookcaseTabsBy = local.bookcaseTabsBy;
  }

  static normalizeParchmentTone(value: string): string {
    return value === 'palette' ? 'palette' : 'cover';
  }

  static normalizeTileGroupMode(value: string): string {
    return value === 'row' || value === 'off' ? value : 'mixed';
  }

  static normalizeThemeFolderMode(value: string): string {
    return value === 'stack' || value === 'image' ? value : 'hardcover';
  }

  /** 陪伴布局有声书的画法：book 立体书，其余都按 record 唱片封套。 */
  static normalizeCompanionAudioStyle(value: string): string {
    return value === 'book' ? 'book' : 'record';
  }

  private static normalizeLastReadLeafMode(value: string): string {
    if (value === 'bookInfo' || value === 'contentPreview') {
      return value;
    }
    return 'adaptive';
  }

  private static normalizeLastReadPinMode(value: string): string {
    if (value === 'off' || value === 'medium') {
      return value;
    }
    return 'large';
  }

  static normalizeLastReadPinCount(value: number): number {
    return Number.isInteger(value) && value >= 1 && value <= 5 ? value : 1;
  }

  private static clone(source: BookshelfDisplaySettings): BookshelfDisplaySettings {
    const settings = new BookshelfDisplaySettings();
    settings.showTags = source.showTags;
    settings.coverBadges = BookshelfCoverBadgeSettings.normalize(source.coverBadges,
      source.showTypeBadge !== false, source.showSource !== false);
    settings.showSource = BookshelfCoverBadgeSettings.location(settings.coverBadges, 'source') >= 0;
    settings.unreadBadgeStyle = BookshelfDisplaySettingsStore.normalizeUnreadBadgeStyle(source.unreadBadgeStyle);
    settings.showIntro = source.showIntro;
    settings.showFullIntro = source.showFullIntro;
    settings.showProgressBar = source.showProgressBar;
    settings.showLastReadTime = source.showLastReadTime;
    settings.showLastReadChapter = source.showLastReadChapter;
    settings.showTypeBadge = BookshelfCoverBadgeSettings.location(settings.coverBadges, 'type') >= 0;
    settings.layoutMode = BookshelfDisplaySettingsStore.normalizeLayoutMode(source.layoutMode);
    settings.lastReadLeafMode = BookshelfDisplaySettingsStore.normalizeLastReadLeafMode(source.lastReadLeafMode);
    settings.lastReadPinMode = BookshelfDisplaySettingsStore.normalizeLastReadPinMode(source.lastReadPinMode);
    settings.lastReadPinCount = BookshelfDisplaySettingsStore.normalizeLastReadPinCount(source.lastReadPinCount);
    settings.bookOpenAnimation = source.bookOpenAnimation !== false;
    settings.typeCategoryEnabled = source.typeCategoryEnabled !== false;
    settings.showAllTypeTab = source.showAllTypeTab !== false;
    settings.companionStagger = source.companionStagger !== false;
    settings.companionCoverShadow = source.companionCoverShadow !== false;
    settings.bookcaseTitleSlip = source.bookcaseTitleSlip !== false;
    settings.bookcaseDecor = source.bookcaseDecor !== false;
    settings.bookcaseTitleStyle = BookshelfDisplaySettingsStore.normalizeBookcaseTitleStyle(source.bookcaseTitleStyle);
    settings.bookcaseRecordTitle = BookshelfDisplaySettingsStore.normalizeRecordTitle(source.bookcaseRecordTitle);
    settings.bookcaseDecorPieces = ShelfOrnaments.normalizePieces(source.bookcaseDecorPieces);
    settings.bookcaseDecorPlaces = ShelfOrnaments.normalizePlaces(source.bookcaseDecorPlaces);
    settings.bookcaseDecorDrag = source.bookcaseDecorDrag !== false;
    settings.bookcaseDecorClockLive = source.bookcaseDecorClockLive !== false;
    settings.bookcaseDecorEffects = source.bookcaseDecorEffects !== false;
    settings.bookcaseDecorSound = source.bookcaseDecorSound !== false;
    settings.bookcaseHints = source.bookcaseHints !== false;
    settings.bookcaseFolderStyle = ShelfFolderLooks.normalizeStyle(source.bookcaseFolderStyle);
    settings.bookcaseFolderThemeImage = source.bookcaseFolderThemeImage !== false;
    settings.bookcaseTidy = source.bookcaseTidy === true;
    settings.bookcaseSlack = BookshelfDisplaySettingsStore.normalizeBookcaseSlack(source.bookcaseSlack);
    settings.bookcaseSpacing = BookshelfDisplaySettingsStore.normalizeBookcaseSpacing(source.bookcaseSpacing);
    settings.bookcaseEnds = source.bookcaseEnds !== false;
    settings.bookcaseEndStyle = BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(source.bookcaseEndStyle);
    settings.bookcasePrePull = BookshelfDisplaySettingsStore.normalizeBookcasePrePull(source.bookcasePrePull);
    settings.bookcaseHero = source.bookcaseHero !== false;
    settings.bookcaseTabs = source.bookcaseTabs !== false;
    settings.bookcaseTabsBy = BookshelfDisplaySettingsStore.normalizeBookcaseTabsBy(source.bookcaseTabsBy);
    settings.ambientSoundStyle = AmbientSoundStyles.normalize(source.ambientSoundStyle);
    settings.ambientSoundVolume = BookshelfDisplaySettingsStore.normalizeAmbientVolume(source.ambientSoundVolume);
    settings.ambientSoundDuck = BookshelfDisplaySettingsStore.normalizeAmbientDuck(source.ambientSoundDuck);
    settings.bookcaseParchment = source.bookcaseParchment === true;
    settings.bookcaseParchmentTone = BookshelfDisplaySettingsStore.normalizeParchmentTone(source.bookcaseParchmentTone);
    settings.companionThemeFolderMode =
      BookshelfDisplaySettingsStore.normalizeThemeFolderMode(source.companionThemeFolderMode);
    settings.companionAudioStyle = BookshelfDisplaySettingsStore.normalizeCompanionAudioStyle(source.companionAudioStyle);
    settings.companionReadingNote = source.companionReadingNote !== false;
    settings.tileCoverFrame = source.tileCoverFrame !== false;
    settings.tileGroupMode = BookshelfDisplaySettingsStore.normalizeTileGroupMode(source.tileGroupMode);
    settings.greetingMode = BookshelfDisplaySettingsStore.normalizeGreetingMode(source.greetingMode);
    settings.greetingTitle = source.greetingTitle || '';
    settings.greetingSubtitle = source.greetingSubtitle || '';
    settings.greetingSlots = source.greetingSlots || '';
    settings.companionSectionTitle = source.companionSectionTitle || '';
    settings.autoRefresh = source.autoRefresh !== false;
    settings.immersive = source.immersive === true;
    settings.immersiveButtons = BookshelfDisplaySettingsStore.normalizeImmersiveButtons(source.immersiveButtons);
    settings.rememberGroup = source.rememberGroup === true;
    settings.continueReadingOnLaunch = source.continueReadingOnLaunch === true;
    return settings;
  }
}
