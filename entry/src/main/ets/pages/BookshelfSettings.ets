import { router, promptAction } from '@kit.ArkUI';
import { syncSystemBars } from '../utils/SystemBars';
import { AppDatabase } from '../model/data/AppDatabase';
import { Book } from '@legado/sourceengine';
import { BookshelfDisplaySettingsStore } from '../utils/BookshelfDisplaySettingsStore';
import { SearchExplorePendingBook } from '../utils/SearchExplorePendingBook';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { PrivateShelfStore } from '../utils/PrivateShelfStore';
import { RecentReadCardUpdater } from '../utils/RecentReadCardUpdater';
import { common } from '@kit.AbilityKit';
import { BiometricAuth, BiometricAuthOutcome } from '../utils/BiometricAuth';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { HdsFeedback } from '../utils/HdsFeedback';
import { LocalBookService } from '../core/book/LocalBookService';
import { BookDisplayHelper } from '../utils/BookDisplayHelper';
import { BookCoverCache } from '../utils/BookCoverCache';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingNavRow, SettingRow, SettingSwitchRow } from '../components/common/SettingRow';
import { ShelfGreetingEditor } from '../components/home/ShelfGreetingEditor';
import { ShelfSectionTitleEditor } from '../components/home/ShelfSectionTitleEditor';
import { ShelfGreetingSlot, ShelfGreetingTemplate } from '../utils/ShelfGreetingTemplate';
import { BookshelfSortHelper } from '../utils/BookshelfSortHelper';
import { NewBookGroup } from '../utils/NewBookGroup';
import { NewBookGroupStore } from '../utils/NewBookGroupStore';
import { PlatformInfo } from '../platform/PlatformInfo';
import { ShelfBackdropConfig, ShelfBackdropStore } from '../utils/ShelfBackdropStore';
import { DialogStyle } from '../theme/DialogStyle';
import { ThemedDialog } from '../utils/ThemedDialog';
import { ShelfParchment } from '../utils/ShelfParchment';
import { ShelfCaseArrangeStore } from '../utils/ShelfCaseArrangeStore';
import { SHELF_FOLDER_STYLES, ShelfFolderLooks } from '../utils/ShelfFolderLook';
import { shelfSpineSurface, shelfSpineTitle } from '../components/home/ShelfCaseSpineArt';

/** 书脊书名样式的选项：存储值与设置里显示的名字。 */
interface BookcaseTitleStyleOption {
  value: string;
  name: string;
}

const BOOKCASE_TITLE_STYLES: BookcaseTitleStyleOption[] = [
  { value: 'slip', name: '题签' }, { value: 'print', name: '素印' }, { value: 'gilt', name: '烫金' }, { value: 'label', name: '皮标' }
];
/** 样式预览里的三本书：书名、羊皮纸纸色、原封面底色。 */
const BOOKCASE_PREVIEW_TITLES: string[] = ['边城', '三体', '围城'];
const BOOKCASE_PREVIEW_PAPERS: string[] = ['#E7C6C8', '#2F4A50', '#E9D99C'];
const BOOKCASE_PREVIEW_COVERS: string[] = ['#9C4A3A', '#1E3A4C', '#C49A55'];
const BOOKCASE_PREVIEW_HEIGHTS: number[] = [70, 76, 66];

@Entry
@Component
struct BookshelfSettingsPage {
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageLink('bookshelfShowTags') bookshelfShowTags: boolean = true;
  @StorageLink('bookshelfShowSource') bookshelfShowSource: boolean = true;
  @StorageLink('bookshelfShowIntro') bookshelfShowIntro: boolean = true;
  @StorageLink('bookshelfShowFullIntro') bookshelfShowFullIntro: boolean = false;
  @StorageLink('bookshelfShowProgressBar') bookshelfShowProgressBar: boolean = false;
  @StorageLink('bookshelfShowLastReadTime') bookshelfShowLastReadTime: boolean = true;
  @StorageLink('bookshelfShowLastReadChapter') bookshelfShowLastReadChapter: boolean = false;
  @StorageLink('bookshelfShowTypeBadge') bookshelfShowTypeBadge: boolean = true;
  @StorageLink('bookshelfLayoutMode') bookshelfLayoutMode: string = 'companion';
  @StorageLink('bookshelfLastReadLeafMode') bookshelfLastReadLeafMode: string = 'adaptive';
  @StorageLink('bookshelfLastReadPinMode') bookshelfLastReadPinMode: string = 'large';
  @StorageLink('bookshelfLastReadPinCount') bookshelfLastReadPinCount: number = 1;
  @StorageLink('bookshelfBookOpenAnimation') bookshelfBookOpenAnimation: boolean = true;
  @StorageLink('bookshelfTypeCategoryEnabled') bookshelfTypeCategoryEnabled: boolean = true;
  @StorageLink('bookshelfShowAllTypeTab') bookshelfShowAllTypeTab: boolean = true;
  @StorageLink('bookshelfCompanionStagger') bookshelfCompanionStagger: boolean = true;
  @StorageLink('bookshelfCompanionCoverShadow') bookshelfCompanionCoverShadow: boolean = true;
  @StorageLink('bookshelfBookcaseTitleSlip') bookshelfBookcaseTitleSlip: boolean = true;
  @StorageLink('bookshelfBookcaseDecor') bookshelfBookcaseDecor: boolean = true;
  @StorageLink('bookshelfBookcaseHints') bookshelfBookcaseHints: boolean = true;
  @StorageLink('bookshelfBookcasePrePull') bookshelfBookcasePrePull: number = 0;
  @StorageLink('bookshelfBookcaseHero') bookshelfBookcaseHero: boolean = false;
  @StorageLink('bookshelfBookcaseTabs') bookshelfBookcaseTabs: boolean = false;
  @StorageLink('bookshelfBookcaseTabsBy') bookshelfBookcaseTabsBy: string = 'status';
  @StorageLink('bookshelfBookcaseTidy') bookshelfBookcaseTidy: boolean = false;
  @StorageLink('bookshelfBookcaseSlack') bookshelfBookcaseSlack: string = 'some';
  @StorageLink('bookshelfBookcaseSpacing') bookshelfBookcaseSpacing: string = 'scatter';
  @StorageLink('bookshelfBookcaseEnds') bookshelfBookcaseEnds: boolean = true;
  @StorageLink('bookshelfBookcaseEndStyle') bookshelfBookcaseEndStyle: string = 'board';
  @StorageLink('bookshelfBookcaseFolderStyle') bookshelfBookcaseFolderStyle: string = 'filebox';
  @StorageLink('bookshelfBookcaseFolderThemeImage') bookshelfBookcaseFolderThemeImage: boolean = true;
  @StorageLink('bookshelfBookcaseTitleStyle') bookshelfBookcaseTitleStyle: string = 'slip';
  @StorageLink('bookshelfBookcaseRecordTitle') bookshelfBookcaseRecordTitle: string = 'bar';
  @StorageLink('bookshelfBookcaseParchment') bookshelfBookcaseParchment: boolean = false;
  @StorageLink('bookshelfBookcaseParchmentTone') bookshelfBookcaseParchmentTone: string = 'cover';
  @StorageProp('readerActiveFontFamily') readerActiveFontFamily: string = '';
  @StorageLink('bookshelfCompanionThemeFolderMode') bookshelfCompanionThemeFolderMode: string = 'hardcover';
  @StorageLink('bookshelfCompanionAudioStyle') bookshelfCompanionAudioStyle: string = 'record';
  @StorageLink('bookshelfTileCoverFrame') bookshelfTileCoverFrame: boolean = true;
  @StorageLink('bookshelfTileGroupMode') bookshelfTileGroupMode: string = 'mixed';
  @StorageLink('bookshelfCompanionReadingNote') bookshelfCompanionReadingNote: boolean = true;
  @StorageLink('bookshelfGreetingMode') bookshelfGreetingMode: string = 'time';
  @StorageLink('bookshelfGreetingTitle') bookshelfGreetingTitle: string = '';
  @StorageLink('bookshelfGreetingSubtitle') bookshelfGreetingSubtitle: string = '';
  @StorageLink('bookshelfGreetingSlots') bookshelfGreetingSlots: string = '';
  @StorageLink('bookshelfCompanionSectionTitle') bookshelfCompanionSectionTitle: string = '';
  @StorageLink('bookshelfAutoRefresh') bookshelfAutoRefresh: boolean = true;
  @StorageLink('bookshelfImmersive') bookshelfImmersive: boolean = false;
  @StorageLink('bookshelfImmersiveButtons') bookshelfImmersiveButtons: string = 'pull';
  @StorageLink('bookshelfRememberGroup') bookshelfRememberGroup: boolean = false;
  @StorageLink('bookshelfContinueReadingOnLaunch') bookshelfContinueReadingOnLaunch: boolean = false;
  @StorageProp('webParseEnabled') webParseEnabled: boolean = false;
  @StorageProp('accountDisplayName') accountDisplayName: string = '';
  @StorageProp('shelfTodayReadMs') shelfTodayReadMs: number = 0;
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageProp('shelfBackdropRevision') shelfBackdropRevision: number = 0;
  @StorageLink('appLightButtonColor') appLightButtonColor: string = '#007DFF';
  @StorageLink('appDarkButtonColor') appDarkButtonColor: string = '#3F8CFF';

  @StorageLink('privateShelfEnabled') @Watch('onPrivateShelfEnabledChanged') privateShelfEnabled: boolean = false;
  @StorageLink('privateShelfHasPassword') privateShelfHasPassword: boolean = false;
  @StorageLink('privateShelfBiometric') @Watch('onPrivateShelfBiometricChanged') privateShelfBiometric: boolean = false;
  // 打开需要先通过一次系统验证，验证期间显示值与真实状态可以暂时不一致。
  @State privateShelfBiometricSwitchOn: boolean = false;
  // 开关的显示值。关闭需要先验证密码，验证期间它与真实状态可以暂时不一致。
  @State privateShelfSwitchOn: boolean = false;
  // 'disable'：关闭隐私书架前验证密码；'password'：设置、修改或清除密码。
  @State privatePasswordDialogMode: string = 'password';
  @State privatePasswordCurrent: string = '';
  @State privatePasswordNew: string = '';
  @State privatePasswordConfirm: string = '';
  @State privatePasswordError: string = '';
  @State privateShelfBusy: boolean = false;
  /** 新书默认分组：NewBookGroup.MODES 里的取值。 */
  @State newBookGroupMode: string = 'none';
  private privatePasswordDialogSession: SystemDialogSession = new SystemDialogSession();
  private greetingEditorDialogSession: SystemDialogSession = new SystemDialogSession();
  private sectionTitleEditorDialogSession: SystemDialogSession = new SystemDialogSession();

  aboutToAppear(): void {
    this.reloadDisplaySettings();
    this.reloadPrivateShelfSettings();
    NewBookGroupStore.loadMode(getContext(this)).then((mode: string): void => {
      this.newBookGroupMode = mode;
    }).catch((e: Error): void => {
      console.warn('读取新书默认分组失败:', e);
    });
    this.syncBars();
  }

  aboutToDisappear(): void {
    this.privatePasswordDialogSession.close(this.getUIContext());
  }

  onPageShow(): void {
    this.reloadDisplaySettings();
    this.syncBars();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: '书架设置', content: () => {
        this.pageContent()
      } })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  pageContent() {
    this.sectionTitle('布局与分类')
    Column() {
    this.selectItem('书架布局', '列表疏密、封面平铺、带问候与阅读小记的陪伴首页，或书脊立在柜格里的书柜',
      this.bookshelfLayoutOptions(), this.bookshelfLayoutSelectedIndex(), (index: number) => {
        this.bookshelfLayoutMode = index === 4 ? 'bookcase' : (index === 3 ? 'companion' :
          (index === 2 ? 'tile' : (index === 1 ? 'loose' : 'compact')));
        this.onDisplaySettingChanged();
      })
    this.itemDivider()
    SettingNavRow({
      title: '书架背景',
      description: '默认跟随主题，也可自选图片或纯色纹理',
      value: this.shelfBackdropSummary(),
      showDivider: false,
      onTap: () => {
        router.pushUrl({ url: 'pages/ShelfBackdropSettings' });
      }
    })
    if (this.bookshelfLayoutMode === 'tile') {
      this.itemDivider()
      this.selectItem('上次阅读置顶', '最近阅读的书排在最前的样式',
        this.lastReadPinOptions(), this.lastReadPinSelectedIndex(), (index: number) => {
          this.bookshelfLastReadPinMode = index === 0 ? 'off' : (index === 2 ? 'large' : 'medium');
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      this.selectItem('全部页分组', this.tileGroupModeDescription(),
        this.tileGroupModeOptions(), this.tileGroupModeSelectedIndex(), (index: number) => {
          this.bookshelfTileGroupMode = index === 1 ? 'row' : (index === 2 ? 'off' : 'mixed');
          this.onDisplaySettingChanged();
        })
    }
    if (this.bookshelfLayoutMode !== 'companion' && this.bookshelfLayoutMode !== 'bookcase') {
      this.itemDivider()
      SettingSwitchRow({
        title: '显示书籍边框',
        description: this.bookshelfLayoutMode === 'tile' ? '封面的描边、投影与底色；关闭后封面直接放在书架上' :
          '封面后面的底色；关闭后透明底的封面直接落在卡片上',
        isOn: this.bookshelfTileCoverFrame,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfTileCoverFrame = value;
          this.onDisplaySettingChanged();
        }
      })
    }
    if (this.bookshelfLayoutMode === 'bookcase') {
      this.itemDivider()
      SettingSwitchRow({
        title: '顶部继续阅读',
        description: '书柜上面摆一本立体的大书，写着书名和进度，点一下接着读；书在搁板上的位置不变',
        isOn: this.bookshelfBookcaseHero,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseHero = value;
          this.onDisplaySettingChanged();
        }
      })
    }
    if ((this.bookshelfLayoutMode === 'tile' && this.bookshelfLastReadPinMode === 'large') ||
      this.bookshelfLayoutMode === 'companion' ||
      (this.bookshelfLayoutMode === 'bookcase' && this.bookshelfBookcaseHero)) {
      this.itemDivider()
      this.selectItem(this.bookshelfLayoutMode === 'bookcase' ? '展示数量' : '置顶数量', '按最近阅读排序，最多展示所选数量',
        this.lastReadPinCountOptions(),
        BookshelfDisplaySettingsStore.normalizeLastReadPinCount(this.bookshelfLastReadPinCount) - 1,
        (index: number) => {
          this.bookshelfLastReadPinCount = index + 1;
          this.onDisplaySettingChanged();
        })
    }
    if (this.bookshelfLayoutMode === 'bookcase') {
      this.itemDivider()
      SettingSwitchRow({
        title: '常驻分类栏',
        description: '分类一直显示在书的上面并标出本数，往上滑停在标题下面',
        isOn: this.bookshelfBookcaseTabs,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseTabs = value;
          this.onDisplaySettingChanged();
        }
      })
      if (this.bookshelfBookcaseTabs && this.bookshelfTypeCategoryEnabled) {
        this.itemDivider()
        this.selectItem('分类方式', '按阅读状态分成在读、未读、已读完，或按小说、漫画、有声书等类型',
          [{ value: '阅读状态' }, { value: '书籍类型' }], this.bookshelfBookcaseTabsBy === 'type' ? 1 : 0,
          (index: number) => {
            this.bookshelfBookcaseTabsBy = index === 1 ? 'type' : 'status';
            this.onDisplaySettingChanged();
          })
      }
      this.itemDivider()
      SettingSwitchRow({
        title: '书脊显示书名',
        description: '在书脊上印出书名，有四种样式可选；关闭后只看书脊本身',
        isOn: this.bookshelfBookcaseTitleSlip,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseTitleSlip = value;
          this.onDisplaySettingChanged();
        }
      })
      if (this.bookshelfBookcaseTitleSlip) {
        this.bookcaseTitleStylePicker()
        this.itemDivider()
        this.selectItem('有声书书名', '唱片封套上的书名放在哪：压在底边、竖贴在左侧（跟随上面的书名样式），或做成上沿露出的标签',
          [{ value: '封套底条' }, { value: '侧标题签' }, { value: '顶部标签' }],
          this.bookshelfBookcaseRecordTitle === 'slip' ? 1 : (this.bookshelfBookcaseRecordTitle === 'tab' ? 2 : 0),
          (index: number) => {
            this.bookshelfBookcaseRecordTitle = index === 1 ? 'slip' : (index === 2 ? 'tab' : 'bar');
            this.onDisplaySettingChanged();
          })
      }
      this.itemDivider()
      this.selectItem('预先抽出最近阅读', '打开书架时把最近读的书抽出一半露出封面，点一下就能打开；点别的书时先推回去',
        [{ value: '不抽出' }, { value: '1 本' }, { value: '2 本' }],
        BookshelfDisplaySettingsStore.normalizeBookcasePrePull(this.bookshelfBookcasePrePull),
        (index: number) => {
          this.bookshelfBookcasePrePull = BookshelfDisplaySettingsStore.normalizeBookcasePrePull(index);
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      SettingSwitchRow({
        title: '羊皮纸书封',
        description: '书脊和封面换成纯色纸面，书名印在纸上；只在书柜里生效',
        isOn: this.bookshelfBookcaseParchment,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseParchment = value;
          this.onDisplaySettingChanged();
        }
      })
      if (this.bookshelfBookcaseParchment) {
        this.itemDivider()
        this.selectItem('纸色', '跟随封面取原封面的主色再调淡；素雅色板从十二种纸色里按书分配',
          [{ value: '跟随封面' }, { value: '素雅色板' }],
          this.bookshelfBookcaseParchmentTone === 'palette' ? 1 : 0,
          (index: number) => {
            this.bookshelfBookcaseParchmentTone = index === 1 ? 'palette' : 'cover';
            this.onDisplaySettingChanged();
          })
      }
      this.itemDivider()
      this.selectItem('文件夹样式', '文件夹在书柜里的样子：书盒、函套、杂志盒或束带',
        SHELF_FOLDER_STYLES.map((style: string): SelectOption => ({ value: ShelfFolderLooks.styleLabel(style) })),
        Math.max(0, SHELF_FOLDER_STYLES.indexOf(ShelfFolderLooks.normalizeStyle(this.bookshelfBookcaseFolderStyle))),
        (index: number) => {
          this.bookshelfBookcaseFolderStyle = SHELF_FOLDER_STYLES[index] ?? 'filebox';
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      SettingSwitchRow({
        title: '文件夹使用主题图片',
        description: '主题带文件夹图片时铺在盒面上，否则按主题色',
        isOn: this.bookshelfBookcaseFolderThemeImage,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseFolderThemeImage = value;
          this.onDisplaySettingChanged();
        }
      })
      this.itemDivider()
      this.selectItem('书的摆放', '错落时有竖有斜、偶尔平放一摞；整齐时都竖放。长按一本书可以单独设',
        [{ value: '错落' }, { value: '整齐' }], this.bookshelfBookcaseTidy ? 1 : 0,
        (index: number) => {
          this.bookshelfBookcaseTidy = index === 1;
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      this.selectItem('每层留白', '每层不放满，末尾留出一截空；手动排序时照你摆的放，不受这一项影响',
        [{ value: '铺满' }, { value: '少量' }, { value: '宽松' }],
        BookshelfDisplaySettingsStore.normalizeBookcaseSlack(this.bookshelfBookcaseSlack) === 'full' ? 0 :
          (BookshelfDisplaySettingsStore.normalizeBookcaseSlack(this.bookshelfBookcaseSlack) === 'loose' ? 2 : 1),
        (index: number) => {
          this.bookshelfBookcaseSlack = index === 0 ? 'full' : (index === 2 ? 'loose' : 'some');
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      this.selectItem('每层空位', '散开时空位分到书与书、书与摆件之间，每层不一样，拖到空处松手就停在那里；靠左时都挤在左边',
        [{ value: '散开' }, { value: '靠左' }],
        BookshelfDisplaySettingsStore.normalizeBookcaseSpacing(this.bookshelfBookcaseSpacing) === 'left' ? 1 : 0,
        (index: number) => {
          this.bookshelfBookcaseSpacing = index === 1 ? 'left' : 'scatter';
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      SettingSwitchRow({
        title: '没放满的层放书挡',
        description: '书右边空出来的地方立一个书挡，斜靠的书可以靠在上面',
        isOn: this.bookshelfBookcaseEnds,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseEnds = value;
          this.onDisplaySettingChanged();
        }
      })
      if (this.bookshelfBookcaseEnds) {
        this.itemDivider()
        this.selectItem('书挡样式', '同材板挡和搁板同一个颜色；拉丝金属最细；磨砂亚克力染一点主题色',
          [{ value: '同材板挡' }, { value: '拉丝金属' }, { value: '磨砂亚克力' }],
          BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(this.bookshelfBookcaseEndStyle) === 'metal' ? 1 :
            (BookshelfDisplaySettingsStore.normalizeBookcaseEndStyle(this.bookshelfBookcaseEndStyle) === 'acrylic' ? 2 : 0),
          (index: number) => {
            this.bookshelfBookcaseEndStyle = index === 1 ? 'metal' : (index === 2 ? 'acrylic' : 'board');
            this.onDisplaySettingChanged();
          })
      }
      this.itemDivider()
      SettingRow({ title: '恢复默认摆放', description: '清掉手动排的顺序和每本书的单独摆放' }) {
        Text('恢复')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
          .padding({ left: AppSpacing.LG, top: AppSpacing.SM, bottom: AppSpacing.SM })
          .onClick(() => this.resetBookcaseArrange())
      }
      this.itemDivider()
      SettingSwitchRow({
        title: '摆件',
        description: '书架上摆闹钟、干花等小摆件，长按可拖动',
        isOn: this.bookshelfBookcaseDecor,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseDecor = value;
          this.onDisplaySettingChanged();
        }
      })
      if (this.bookshelfBookcaseDecor) {
        this.itemDivider()
        SettingNavRow({
          title: '摆件设置',
          description: '摆哪几件、闹钟走时、点按动效、收音机背景声',
          showDivider: false,
          onTap: () => {
            router.pushUrl({ url: 'pages/ShelfOrnamentSettings' });
          }
        })
      }
      this.itemDivider()
      SettingSwitchRow({
        title: '操作提示',
        description: '抽书、点收音机时用小气泡提示下一步',
        isOn: this.bookshelfBookcaseHints,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookcaseHints = value;
          this.onDisplaySettingChanged();
        }
      })
      this.greetingItems()
    }
    if (this.bookshelfLayoutMode === 'companion') {
      this.itemDivider()
      SettingSwitchRow({
        title: '错落摆放',
        description: '书本高矮不一、偶有斜靠；关闭后大小一致、整齐立正',
        isOn: this.bookshelfCompanionStagger,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfCompanionStagger = value;
          this.onDisplaySettingChanged();
        }
      })
      this.itemDivider()
      SettingSwitchRow({
        title: '封面阴影',
        description: '书本落在书架上的投影；关闭后书本不再有阴影',
        isOn: this.bookshelfCompanionCoverShadow,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfCompanionCoverShadow = value;
          this.onDisplaySettingChanged();
        }
      })
      this.itemDivider()
      this.selectItem('分组插画', '带分组插画的主题，分组在书架上的样子',
        this.themeFolderModeOptions(), this.themeFolderModeSelectedIndex(), (index: number) => {
          this.bookshelfCompanionThemeFolderMode = index === 1 ? 'stack' : (index === 2 ? 'image' : 'hardcover');
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      this.selectItem('有声书展示', '有声书在书架上画成唱片封套，或和其他书一样画成书',
        [{ value: '唱片' }, { value: '书籍' }], this.bookshelfCompanionAudioStyle === 'book' ? 1 : 0, (index: number) => {
          this.bookshelfCompanionAudioStyle = index === 1 ? 'book' : 'record';
          this.onDisplaySettingChanged();
        })
      this.itemDivider()
      SettingSwitchRow({
        title: '阅读小记',
        description: '在继续阅读下方显示今日、近 7 天和连续天数',
        isOn: this.bookshelfCompanionReadingNote,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfCompanionReadingNote = value;
          this.onDisplaySettingChanged();
        }
      })
      this.greetingItems()
      this.itemDivider()
      this.actionItem('书架标题',
        `${BookshelfDisplaySettingsStore.companionSectionTitleText(this.bookshelfCompanionSectionTitle)}，也可在书架上长按修改`,
        this.primaryTextColor(), () => {
          this.openSectionTitleEditor();
        })
    }
    if (this.bookshelfLayoutMode === 'tile' && this.bookshelfLastReadPinMode === 'medium') {
      this.itemDivider()
      this.selectItem('上次阅读扉页设置', '最近阅读书籍封面右侧的展示内容',
        this.lastReadLeafOptions(), this.lastReadLeafSelectedIndex(), (index: number) => {
          this.bookshelfLastReadLeafMode = index === 0 ? 'bookInfo' :
            (index === 1 ? 'contentPreview' : 'adaptive');
          this.onDisplaySettingChanged();
        })
    }
    this.itemDivider()
    SettingSwitchRow({
      title: '书籍分类',
      description: '书架顶部按小说、漫画、有声书等类型分页',
      isOn: this.bookshelfTypeCategoryEnabled,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfTypeCategoryEnabled = value;
        this.onDisplaySettingChanged();
      }
    })
    if (this.bookshelfTypeCategoryEnabled) {
      this.itemDivider()
      SettingSwitchRow({
        title: '显示全部分类',
        description: '分类栏第一项为“全部”',
        isOn: this.bookshelfShowAllTypeTab,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfShowAllTypeTab = value;
          this.onDisplaySettingChanged();
        }
      })
    }
    // 安卓上做不出封面展开动画（见 BookshelfPage.bookOpenAnimationEnabled），不显示开关。
    if (!PlatformInfo.ANDROID) {
      this.itemDivider()
      SettingSwitchRow({
        title: '书籍打开动画',
        description: '点击书籍时播放封面展开动画',
        isOn: this.bookshelfBookOpenAnimation,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfBookOpenAnimation = value;
          this.onDisplaySettingChanged();
        }
      })
    }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('进入书架')
    Column() {
    SettingSwitchRow({
      title: '沉浸书架',
      description: '进入书架时隐藏顶部按钮和底栏，向下滑动时出现',
      isOn: this.bookshelfImmersive,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfImmersive = value;
        this.onDisplaySettingChanged();
      }
    })
    if (this.bookshelfImmersive) {
      this.itemDivider()
      this.selectItem('顶部按钮', '下拉时出现并自动收起，或只留右上角一个菜单按钮',
        this.immersiveButtonsOptions(), this.immersiveButtonsSelectedIndex(),
        (index: number) => {
          this.bookshelfImmersiveButtons = index === 1 ? 'menu' : 'pull';
          this.onDisplaySettingChanged();
        })
    }
    this.itemDivider()
    SettingSwitchRow({
      title: '记住打开分组',
      description: '重新打开应用时回到上次所在的文件夹和分类',
      isOn: this.bookshelfRememberGroup,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfRememberGroup = value;
        this.onDisplaySettingChanged();
      }
    })
    this.itemDivider()
    SettingSwitchRow({
      title: '继续阅读',
      description: '打开应用直接进入上次读的书，隐私书架除外',
      isOn: this.bookshelfContinueReadingOnLaunch,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfContinueReadingOnLaunch = value;
        this.onDisplaySettingChanged();
      }
    })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('加入书架')
    Column() {
    this.selectItem('新书默认分组', '在搜索、发现和书籍详情页加入书架时放进哪个分组；详情页加入后还可以再选',
      this.newBookGroupOptions(), NewBookGroup.modeIndex(this.newBookGroupMode), (index: number) => {
        const mode = NewBookGroup.MODES[index] ?? 'none';
        this.newBookGroupMode = mode;
        NewBookGroupStore.saveMode(getContext(this), mode).catch((e: Error): void => {
          console.warn('保存新书默认分组失败:', e);
        });
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('卡片信息')
    Column() {
    SettingSwitchRow({
      title: '书籍标签',
      description: '在书架卡片上显示标签',
      isOn: this.bookshelfShowTags,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfShowTags = value;
        this.onDisplaySettingChanged();
      }
    })
    this.itemDivider()
    SettingSwitchRow({
      title: '书籍简介',
      description: '在书架卡片上显示简介',
      isOn: this.bookshelfShowIntro,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfShowIntro = value;
        this.onDisplaySettingChanged();
      }
    })
    if (this.bookshelfShowIntro) {
      this.itemDivider()
      SettingSwitchRow({
        title: '显示全部简介',
        description: '简介不截断，完整显示',
        isOn: this.bookshelfShowFullIntro,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfShowFullIntro = value;
          this.onDisplaySettingChanged();
        }
      })
    }
    this.itemDivider()
    SettingSwitchRow({
      title: '使用阅读进度条',
      description: '在卡片底部显示阅读百分比和阅读信息',
      isOn: this.bookshelfShowProgressBar,
      showDivider: false,
      onChange: (value: boolean) => {
        this.bookshelfShowProgressBar = value;
        this.onDisplaySettingChanged();
      }
    })
    if (this.bookshelfShowProgressBar) {
      this.itemDivider()
      SettingSwitchRow({
        title: '显示最后阅读时间',
        description: '在进度条旁显示上次阅读时间',
        isOn: this.bookshelfShowLastReadTime,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfShowLastReadTime = value;
          this.onDisplaySettingChanged();
        }
      })
      this.itemDivider()
      SettingSwitchRow({
        title: '显示最后阅读章节',
        description: '在进度条旁显示上次阅读章节',
        isOn: this.bookshelfShowLastReadChapter,
        showDivider: false,
        onChange: (value: boolean) => {
          this.bookshelfShowLastReadChapter = value;
          this.onDisplaySettingChanged();
        }
      })
    }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('封面')
    Column() {
    this.navItem('封面设置', '封面来源与顺序、图集、显示方式、封面标识', 'pages/CoverSettings')
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    if (this.webParseEnabled) {
      this.sectionTitle('书籍更新')
      Column() {
        SettingSwitchRow({
          title: '自动获取更新',
          description: '打开应用时检查新章节；关闭后只在下拉时检查',
          isOn: this.bookshelfAutoRefresh,
          showDivider: false,
          onChange: (value: boolean) => {
            this.bookshelfAutoRefresh = value;
            this.onDisplaySettingChanged();
          }
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .borderRadius(ThemeRuntime.cardRadius())
      .clip(true)
      .backgroundColor(this.cardColor())
    }

    this.sectionTitle('隐私书架')
    Column() {
      this.privateShelfSwitchItem()
      if (this.privateShelfEnabled) {
        this.itemDivider()
        this.actionItem('隐私书架密码',
          this.privateShelfHasPassword ? '已设置，进入时需输入' : '未设置',
          this.primaryTextColor(), () => {
            this.openPrivatePasswordDialog('password');
          })
        if (this.privateShelfHasPassword) {
          this.itemDivider()
          this.privateShelfBiometricItem()
        }
        this.itemDivider()
        this.actionItem('重置隐私书架', '删除全部隐私书籍并关闭，忘记密码时使用', ThemeRuntime.dangerColor(this.appDarkMode), () => {
          this.confirmResetPrivateShelf();
        })
      }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())
  }

  async reloadDisplaySettings(): Promise<void> {
    try {
      const settings = await BookshelfDisplaySettingsStore.load(getContext(this));
      this.bookshelfShowTags = settings.showTags;
      this.bookshelfShowSource = settings.showSource;
      this.bookshelfShowIntro = settings.showIntro;
      this.bookshelfShowFullIntro = settings.showFullIntro;
      this.bookshelfShowProgressBar = settings.showProgressBar;
      this.bookshelfShowLastReadTime = settings.showLastReadTime;
      this.bookshelfShowLastReadChapter = settings.showLastReadChapter;
      this.bookshelfShowTypeBadge = settings.showTypeBadge;
      this.bookshelfLayoutMode = settings.layoutMode;
      this.bookshelfLastReadLeafMode = settings.lastReadLeafMode;
      this.bookshelfLastReadPinMode = settings.lastReadPinMode;
      this.bookshelfLastReadPinCount = settings.lastReadPinCount;
      this.bookshelfBookOpenAnimation = settings.bookOpenAnimation;
      this.bookshelfTypeCategoryEnabled = settings.typeCategoryEnabled;
      this.bookshelfShowAllTypeTab = settings.showAllTypeTab;
      this.bookshelfCompanionStagger = settings.companionStagger;
      this.bookshelfCompanionCoverShadow = settings.companionCoverShadow;
      this.bookshelfBookcaseTitleSlip = settings.bookcaseTitleSlip;
      this.bookshelfBookcaseDecor = settings.bookcaseDecor;
      this.bookshelfBookcaseHints = settings.bookcaseHints;
      this.bookshelfBookcasePrePull = settings.bookcasePrePull;
      this.bookshelfBookcaseHero = settings.bookcaseHero;
      this.bookshelfBookcaseTabs = settings.bookcaseTabs;
      this.bookshelfBookcaseTabsBy = settings.bookcaseTabsBy;
      this.bookshelfBookcaseTidy = settings.bookcaseTidy;
      this.bookshelfBookcaseSlack = settings.bookcaseSlack;
      this.bookshelfBookcaseSpacing = settings.bookcaseSpacing;
      this.bookshelfBookcaseEnds = settings.bookcaseEnds;
      this.bookshelfBookcaseEndStyle = settings.bookcaseEndStyle;
      this.bookshelfBookcaseFolderStyle = settings.bookcaseFolderStyle;
      this.bookshelfBookcaseFolderThemeImage = settings.bookcaseFolderThemeImage;
      this.bookshelfBookcaseTitleStyle = settings.bookcaseTitleStyle;
      this.bookshelfBookcaseRecordTitle = settings.bookcaseRecordTitle;
      this.bookshelfBookcaseParchment = settings.bookcaseParchment;
      this.bookshelfBookcaseParchmentTone = settings.bookcaseParchmentTone;
      this.bookshelfCompanionThemeFolderMode = settings.companionThemeFolderMode;
      this.bookshelfCompanionAudioStyle = settings.companionAudioStyle;
      this.bookshelfCompanionReadingNote = settings.companionReadingNote;
      this.bookshelfTileCoverFrame = settings.tileCoverFrame;
      this.bookshelfTileGroupMode = settings.tileGroupMode;
      this.bookshelfGreetingMode = settings.greetingMode;
      this.bookshelfGreetingTitle = settings.greetingTitle;
      this.bookshelfGreetingSubtitle = settings.greetingSubtitle;
      this.bookshelfGreetingSlots = settings.greetingSlots;
      this.bookshelfCompanionSectionTitle = settings.companionSectionTitle;
      this.bookshelfAutoRefresh = settings.autoRefresh;
      this.bookshelfImmersive = settings.immersive;
      this.bookshelfImmersiveButtons = settings.immersiveButtons;
      this.bookshelfRememberGroup = settings.rememberGroup;
      this.bookshelfContinueReadingOnLaunch = settings.continueReadingOnLaunch;
    } catch (e) {
      console.warn('重新加载书架显示设置失败:', e);
    }
  }

  async reloadPrivateShelfSettings(): Promise<void> {
    try {
      await PrivateShelfStore.load(getContext(this));
    } catch (e) {
      console.warn('加载隐私书架设置失败:', e);
    }
    this.privateShelfSwitchOn = this.privateShelfEnabled;
    this.privateShelfBiometricSwitchOn = this.privateShelfBiometric;
  }

  onPrivateShelfEnabledChanged(): void {
    this.privateShelfSwitchOn = this.privateShelfEnabled;
  }

  onPrivateShelfBiometricChanged(): void {
    this.privateShelfBiometricSwitchOn = this.privateShelfBiometric;
  }

  async onPrivateShelfBiometricSwitchChanged(value: boolean): Promise<void> {
    if (value === this.privateShelfBiometric || this.privateShelfBusy) return;
    this.privateShelfBiometricSwitchOn = value;
    this.privateShelfBusy = true;
    try {
      if (value) {
        if (!BiometricAuth.isAvailable()) {
          HdsFeedback.showToast('请先在系统设置里录入指纹或人脸');
          return;
        }
        // 先确认本机认证能走通，免得打开后每次进入都要绕回密码。
        const outcome = await BiometricAuth.authenticate('开启指纹或人脸解锁');
        if (outcome === BiometricAuthOutcome.FAILED) HdsFeedback.showToast('未通过验证，没有开启');
        if (outcome !== BiometricAuthOutcome.SUCCESS) return;
      }
      await PrivateShelfStore.setBiometric(getContext(this), value);
    } catch (e) {
      console.warn('保存隐私书架指纹/人脸设置失败:', e);
      HdsFeedback.showToast('保存失败');
    } finally {
      this.privateShelfBusy = false;
      this.privateShelfBiometricSwitchOn = this.privateShelfBiometric;
    }
  }

  onPrivateShelfSwitchChanged(value: boolean): void {
    if (value === this.privateShelfEnabled) return;
    this.privateShelfSwitchOn = value;
    if (!value && this.privateShelfHasPassword) {
      this.openPrivatePasswordDialog('disable');
      return;
    }
    this.applyPrivateShelfEnabled(value);
  }

  async applyPrivateShelfEnabled(enabled: boolean): Promise<void> {
    try {
      if (enabled) {
        await PrivateShelfStore.setEnabled(getContext(this), true);
      } else {
        await this.disablePrivateShelf();
      }
    } catch (e) {
      console.warn('保存隐私书架开关失败:', e);
      HdsFeedback.showToast('保存失败');
    }
    this.privateShelfSwitchOn = this.privateShelfEnabled;
  }

  /**
   * 关闭隐私书架。有隐私书籍时先问用户：移回普通书架，或保留（继续隐藏，重新开启后还在隐私书架里）。
   * 移出时先移书再关开关，移到一半失败时剩下的书仍能从隐私书架里找到。取消则什么都不改。
   */
  async disablePrivateShelf(): Promise<void> {
    const context = getContext(this);
    const db = AppDatabase.getInstance();
    await db.initWithContext(context);
    const privateBooks = (await db.getAllBooks()).filter((book: Book) => book.isPrivate);
    if (privateBooks.length === 0) {
      await PrivateShelfStore.setEnabled(context, false);
      return;
    }
    let choice = 0;
    try {
      const picked = await ThemedDialog.showDialog(this.getUIContext(), {
        title: '关闭隐私书架',
        message: `隐私书架里有 ${privateBooks.length} 本书。移回普通书架后它们会正常显示；选择保留则继续隐藏，重新开启隐私书架后仍在里面。`,
        buttons: [
          { text: '取消', color: this.subTextColor() },
          { text: '保留在隐私书架', color: this.primaryTextColor() },
          { text: '移回普通书架', color: this.primaryTextColor() }
        ]
      });
      choice = picked.index;
    } catch (_e) {
      choice = 0;
    }
    if (choice === 1) {
      await PrivateShelfStore.setEnabled(context, false);
      return;
    }
    if (choice !== 2) return;
    let moved = 0;
    for (const book of privateBooks) {
      try {
        await db.setBookPrivate(book.bookUrl, false);
        moved++;
      } catch (e) {
        console.error('关闭隐私书架时移出书籍失败:', book.name, e);
      }
    }
    if (moved < privateBooks.length) {
      throw new Error(`隐私书籍有 ${privateBooks.length - moved} 本没能移出`);
    }
    await PrivateShelfStore.setEnabled(context, false);
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    RecentReadCardUpdater.reload(context as common.UIAbilityContext).catch((e: Error) => {
      console.warn('刷新最近阅读卡片失败:', e);
    });
    HdsFeedback.showToast(`已将 ${moved} 本隐私书籍移回书架`);
  }

  openPrivatePasswordDialog(mode: string): void {
    this.privatePasswordDialogMode = mode;
    this.privatePasswordCurrent = '';
    this.privatePasswordNew = '';
    this.privatePasswordConfirm = '';
    this.privatePasswordError = '';
    // 只能用按钮关闭：点蒙层关掉的话，“关闭隐私书架”的开关会停在错误的位置。
    this.privatePasswordDialogSession.open(this.getUIContext(), (): void => {
      this.privatePasswordDialogContent();
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示隐私书架密码弹窗失败:'
    });
  }

  closePrivatePasswordDialog(syncSwitch: boolean = true): void {
    this.privatePasswordDialogSession.close(this.getUIContext());
    this.privatePasswordCurrent = '';
    this.privatePasswordNew = '';
    this.privatePasswordConfirm = '';
    this.privatePasswordError = '';
    if (syncSwitch) this.privateShelfSwitchOn = this.privateShelfEnabled;
  }

  async submitPrivatePasswordDialog(): Promise<void> {
    if (this.privateShelfBusy) return;
    this.privateShelfBusy = true;
    try {
      const context = getContext(this);
      if (this.privateShelfHasPassword &&
        !(await PrivateShelfStore.verifyPassword(context, this.privatePasswordCurrent))) {
        this.privatePasswordError = '当前密码不正确';
        return;
      }
      if (this.privatePasswordDialogMode === 'disable') {
        // 先收起密码框再问移出还是保留；开关在选完之前停在“关”的位置。
        this.closePrivatePasswordDialog(false);
        try {
          await this.disablePrivateShelf();
        } catch (e) {
          console.warn('关闭隐私书架失败:', e);
          HdsFeedback.showToast('部分书籍没能移出，隐私书架保持开启');
        }
        this.privateShelfSwitchOn = this.privateShelfEnabled;
        return;
      }
      if (this.privatePasswordNew !== this.privatePasswordConfirm) {
        this.privatePasswordError = '两次输入的新密码不一致';
        return;
      }
      if (!this.privatePasswordNew && !this.privateShelfHasPassword) {
        this.privatePasswordError = '请输入密码';
        return;
      }
      const cleared = !this.privatePasswordNew;
      await PrivateShelfStore.setPassword(context, this.privatePasswordNew);
      this.closePrivatePasswordDialog();
      HdsFeedback.showToast(cleared ? '已清除隐私书架密码' : '隐私书架密码已设置');
    } catch (e) {
      console.warn('保存隐私书架密码失败:', e);
      this.privatePasswordError = '保存失败，请重试';
    } finally {
      this.privateShelfBusy = false;
    }
  }

  async confirmResetPrivateShelf(): Promise<void> {
    const confirmation = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '重置隐私书架',
      message: '该操作会删除所有隐私书籍，包括进度、书签等，并关闭隐私书架选项',
      buttons: [{ text: '取消', color: this.subTextColor() }, { text: '确认', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
    });
    if (confirmation.index !== 1 || this.privateShelfBusy) return;
    this.privateShelfBusy = true;
    try {
      const context = getContext(this);
      const db = AppDatabase.getInstance();
      await db.initWithContext(context);
      const privateBooks = (await db.getAllBooks()).filter((book: Book) => book.isPrivate);
      for (const book of privateBooks) {
        const covers = [
          ...BookDisplayHelper.decodeCoverList(book.customCoverUrl),
          ...BookDisplayHelper.decodeCoverList(book.coverUrl)
        ];
        for (const cover of covers) {
          BookCoverCache.deleteCachedCover(context, cover);
        }
        LocalBookService.deleteLocalBookFiles(context, book);
        await db.deleteBook(book.bookUrl, 'private_shelf_reset');
        // 阅读时长的 dayKey 形如 2026-10-10，这个区间覆盖全部日期。
        await db.deleteReadStatsForBook(book.bookUrl, '0000-00-00', '9999-99-99');
      }
      await PrivateShelfStore.reset(context);
      AppStorage.setOrCreate('shelfUpdateTime', Date.now());
      HdsFeedback.showToast('隐私书架已重置');
    } catch (e) {
      console.error('重置隐私书架失败:', e);
      HdsFeedback.showToast('重置失败');
    } finally {
      this.privateShelfBusy = false;
      this.privateShelfSwitchOn = this.privateShelfEnabled;
    }
  }

  /** 书柜“恢复默认摆放”：确认后清掉手动排的顺序、每页的各层和每本书的摆放。 */
  async resetBookcaseArrange(): Promise<void> {
    await ShelfCaseArrangeStore.load(getContext(this));
    if (!ShelfCaseArrangeStore.isCustomized()) {
      HdsFeedback.showToast('书柜还是默认摆放');
      return;
    }
    const result = await ThemedDialog.showDialog(this.getUIContext(), {
      title: '恢复默认摆放？',
      message: '手动排的顺序、每层放了什么，以及每本书单独设的竖放、斜靠、平放都会清掉，书柜回到按排序自动摆。',
      buttons: [
        { text: '取消', color: ThemeRuntime.subTextColor(this.appDarkMode) },
        { text: '恢复', color: ThemeRuntime.accentColor(this.appDarkMode) }
      ]
    });
    if (result.index !== 1) return;
    ShelfCaseArrangeStore.reset(getContext(this));
    HdsFeedback.showToast('已恢复默认摆放');
  }

  onDisplaySettingChanged(): void {
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.showTags = this.bookshelfShowTags;
    settings.showSource = this.bookshelfShowSource;
    settings.showIntro = this.bookshelfShowIntro;
    settings.showFullIntro = this.bookshelfShowFullIntro;
    settings.showProgressBar = this.bookshelfShowProgressBar;
    settings.showLastReadTime = this.bookshelfShowLastReadTime;
    settings.showLastReadChapter = this.bookshelfShowLastReadChapter;
    settings.showTypeBadge = this.bookshelfShowTypeBadge;
    settings.layoutMode = this.bookshelfLayoutMode;
    settings.lastReadLeafMode = this.bookshelfLastReadLeafMode;
    settings.lastReadPinMode = this.bookshelfLastReadPinMode;
    settings.lastReadPinCount = this.bookshelfLastReadPinCount;
    settings.bookOpenAnimation = this.bookshelfBookOpenAnimation;
    settings.typeCategoryEnabled = this.bookshelfTypeCategoryEnabled;
    settings.showAllTypeTab = this.bookshelfShowAllTypeTab;
    settings.companionStagger = this.bookshelfCompanionStagger;
    settings.companionCoverShadow = this.bookshelfCompanionCoverShadow;
    settings.bookcaseTitleSlip = this.bookshelfBookcaseTitleSlip;
    settings.bookcaseDecor = this.bookshelfBookcaseDecor;
    settings.bookcaseHints = this.bookshelfBookcaseHints;
    settings.bookcasePrePull = BookshelfDisplaySettingsStore.normalizeBookcasePrePull(this.bookshelfBookcasePrePull);
    settings.bookcaseHero = this.bookshelfBookcaseHero;
    settings.bookcaseTabs = this.bookshelfBookcaseTabs;
    settings.bookcaseTabsBy = this.bookshelfBookcaseTabsBy;
    settings.bookcaseTidy = this.bookshelfBookcaseTidy;
    settings.bookcaseSlack = this.bookshelfBookcaseSlack;
    settings.bookcaseSpacing = this.bookshelfBookcaseSpacing;
    settings.bookcaseEnds = this.bookshelfBookcaseEnds;
    settings.bookcaseEndStyle = this.bookshelfBookcaseEndStyle;
    settings.bookcaseFolderStyle = this.bookshelfBookcaseFolderStyle;
    settings.bookcaseFolderThemeImage = this.bookshelfBookcaseFolderThemeImage;
    settings.bookcaseTitleStyle = this.bookshelfBookcaseTitleStyle;
    settings.bookcaseRecordTitle = this.bookshelfBookcaseRecordTitle;
    settings.bookcaseParchment = this.bookshelfBookcaseParchment;
    settings.bookcaseParchmentTone = this.bookshelfBookcaseParchmentTone;
    settings.companionThemeFolderMode = this.bookshelfCompanionThemeFolderMode;
    settings.companionAudioStyle = this.bookshelfCompanionAudioStyle;
    settings.companionReadingNote = this.bookshelfCompanionReadingNote;
    settings.tileCoverFrame = this.bookshelfTileCoverFrame;
    settings.tileGroupMode = this.bookshelfTileGroupMode;
    settings.greetingMode = this.bookshelfGreetingMode;
    settings.greetingTitle = this.bookshelfGreetingTitle;
    settings.greetingSubtitle = this.bookshelfGreetingSubtitle;
    settings.greetingSlots = this.bookshelfGreetingSlots;
    settings.companionSectionTitle = this.bookshelfCompanionSectionTitle;
    settings.autoRefresh = this.bookshelfAutoRefresh;
    settings.immersive = this.bookshelfImmersive;
    settings.immersiveButtons = this.bookshelfImmersiveButtons;
    settings.rememberGroup = this.bookshelfRememberGroup;
    settings.continueReadingOnLaunch = this.bookshelfContinueReadingOnLaunch;
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    BookshelfDisplaySettingsStore.save(getContext(this), settings).catch((e: Error) => {
      console.warn('保存书架显示设置失败:', e);
    });
  }

  newBookGroupOptions(): SelectOption[] {
    return NewBookGroup.LABELS.map((label: string): SelectOption => ({ value: label }));
  }

  immersiveButtonsOptions(): SelectOption[] {
    return [{ value: '下拉显示' }, { value: '只留菜单按钮' }];
  }

  immersiveButtonsSelectedIndex(): number {
    return this.bookshelfImmersiveButtons === 'menu' ? 1 : 0;
  }

  tileGroupModeOptions(): SelectOption[] {
    return [{ value: '混在书里' }, { value: '顶部一排' }, { value: '不显示' }];
  }

  tileGroupModeSelectedIndex(): number {
    if (this.bookshelfTileGroupMode === 'row') return 1;
    return this.bookshelfTileGroupMode === 'off' ? 2 : 0;
  }

  tileGroupModeDescription(): string {
    if (this.bookshelfTileGroupMode === 'row') return '分组缩成置顶书籍下面的一排，左右滑动';
    if (this.bookshelfTileGroupMode === 'off') return '只摊开所有的书，分组从左上角切换';
    return '分组和书一起按当前排序排';
  }

  themeFolderModeOptions(): SelectOption[] {
    return [{ value: '精装书' }, { value: '叠书' }, { value: '仅插画' }];
  }

  themeFolderModeSelectedIndex(): number {
    if (this.bookshelfCompanionThemeFolderMode === 'stack') return 1;
    return this.bookshelfCompanionThemeFolderMode === 'image' ? 2 : 0;
  }

  /** 陪伴布局和书柜共用的问候语两行设置；按时段时也能进编辑页，在里面一键换成十二时辰等预设。 */
  @Builder
  greetingItems() {
    this.itemDivider()
    this.selectItem('问候语', '书架左上角的两行文案，陪伴布局和书柜共用，也可在书架上长按修改',
      this.greetingModeOptions(), this.greetingModeSelectedIndex(), (index: number) => {
        this.selectGreetingMode(index === 1 ? 'custom' : (index === 2 ? 'off' : 'time'));
      })
    if (this.bookshelfGreetingMode !== 'off') {
      this.itemDivider()
      this.actionItem('编辑问候语', this.greetingSummary(), this.primaryTextColor(), () => {
        this.openGreetingEditor();
      })
    }
  }

  greetingModeOptions(): SelectOption[] {
    return [{ value: '按时段' }, { value: '自定义' }, { value: '不显示' }];
  }

  greetingModeSelectedIndex(): number {
    if (this.bookshelfGreetingMode === 'custom') return 1;
    return this.bookshelfGreetingMode === 'off' ? 2 : 0;
  }

  greetingSlots(): ShelfGreetingSlot[] {
    return ShelfGreetingTemplate.parseSlots(
      this.bookshelfGreetingSlots, this.bookshelfGreetingTitle, this.bookshelfGreetingSubtitle);
  }

  greetingSummary(): string {
    if (this.bookshelfGreetingMode !== 'custom') return '内置文案，可换成十二时辰等预设或自己写';
    const slots = this.greetingSlots();
    if (slots.length > 1) return `按时段写了 ${slots.length} 条`;
    const lines = [slots[0].title, slots[0].subtitle].filter((line: string) => !!line);
    return lines.length > 0 ? lines.join(' / ') : '未填写，显示默认问候';
  }

  /** 切到自定义时若还没写过，先填入和内置一样的文案，书架上看起来不变，再打开编辑框。 */
  selectGreetingMode(mode: string): void {
    if (mode === 'custom' && !this.bookshelfGreetingSlots && !this.bookshelfGreetingTitle &&
      !this.bookshelfGreetingSubtitle) {
      const draft = ShelfGreetingTemplate.defaultDraft(new Date().getHours());
      this.bookshelfGreetingTitle = draft[0];
      this.bookshelfGreetingSubtitle = draft[1];
    }
    this.bookshelfGreetingMode = mode;
    this.onDisplaySettingChanged();
    if (mode === 'custom') this.openGreetingEditor();
  }

  async openGreetingEditor(): Promise<void> {
    // 预览里的 {在读} 用书架上最近读的那本。
    let readingBookName = '';
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const books = PrivateShelfStore.publicBooks(SearchExplorePendingBook.filterShelfBooks(await db.getAllBooks()));
      const latest = BookshelfSortHelper.getPinnedRecentReadBooks(books, 1);
      readingBookName = latest.length > 0 ? latest[0].name : '';
    } catch (e) {
      console.warn('读取最近阅读书籍失败:', e);
    }
    // 按时段时编辑框里先放和书架上一样的内置文案。
    const draft = ShelfGreetingTemplate.defaultDraft(new Date().getHours());
    const slots = ShelfGreetingTemplate.serializeSlots(this.bookshelfGreetingMode === 'custom' ?
      this.greetingSlots() : [new ShelfGreetingSlot(0, draft[0], draft[1])]);
    this.greetingEditorDialogSession.open(this.getUIContext(), (): void => {
      this.greetingEditorDialogContent(slots, readingBookName);
    }, {
      // 写到一半误触蒙层或返回键不能丢稿，只能点取消或保存关闭。
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示问候语编辑弹窗失败:'
    });
  }

  @Builder
  greetingEditorDialogContent(slots: string, readingBookName: string) {
    ShelfGreetingEditor({
      appDarkMode: this.appDarkMode,
      initialSlots: slots,
      nickname: this.accountDisplayName,
      todayReadMs: this.shelfTodayReadMs,
      readingBookName: readingBookName,
      onSave: (nextSlots: string, nextTitle: string, nextSubtitle: string): void => {
        this.bookshelfGreetingMode = 'custom';
        this.bookshelfGreetingTitle = nextTitle;
        this.bookshelfGreetingSubtitle = nextSubtitle;
        this.bookshelfGreetingSlots = nextSlots;
        this.onDisplaySettingChanged();
        this.greetingEditorDialogSession.close(this.getUIContext());
      },
      onSaveDefault: (): void => {
        this.bookshelfGreetingMode = 'time';
        this.bookshelfGreetingTitle = '';
        this.bookshelfGreetingSubtitle = '';
        this.bookshelfGreetingSlots = '';
        this.onDisplaySettingChanged();
        this.greetingEditorDialogSession.close(this.getUIContext());
      },
      onCancel: (): void => this.greetingEditorDialogSession.close(this.getUIContext())
    })
  }

  openSectionTitleEditor(): void {
    const title = this.bookshelfCompanionSectionTitle;
    this.sectionTitleEditorDialogSession.open(this.getUIContext(), (): void => {
      this.sectionTitleEditorDialogContent(title);
    }, {
      autoCancel: false,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示书架标题编辑弹窗失败:'
    });
  }

  @Builder
  sectionTitleEditorDialogContent(title: string) {
    ShelfSectionTitleEditor({
      appDarkMode: this.appDarkMode,
      initialTitle: title,
      onSave: (nextTitle: string): void => {
        this.bookshelfCompanionSectionTitle = nextTitle;
        this.onDisplaySettingChanged();
        this.sectionTitleEditorDialogSession.close(this.getUIContext());
      },
      onCancel: (): void => this.sectionTitleEditorDialogSession.close(this.getUIContext())
    })
  }

  /** 书脊书名的四种样式，每种一格小书架预览，跟着“羊皮纸书封”开关换成纸面或原封面。 */
  @Builder
  bookcaseTitleStylePicker() {
    Row({ space: 8 }) {
      ForEach(BOOKCASE_TITLE_STYLES, (option: BookcaseTitleStyleOption) => {
        Column({ space: 6 }) {
          Stack({ alignContent: Alignment.BottomStart }) {
            ForEach(BOOKCASE_PREVIEW_TITLES, (title: string, index: number) => {
              Stack({ alignContent: Alignment.TopStart }) {
                if (this.bookshelfBookcaseParchment) {
                  shelfSpineSurface({ width: 20, height: BOOKCASE_PREVIEW_HEIGHTS[index], lying: false,
                    look: ShelfParchment.look(BOOKCASE_PREVIEW_PAPERS[index]), bands: option.value !== 'gilt' })
                } else {
                  Column()
                    .width(20)
                    .height(BOOKCASE_PREVIEW_HEIGHTS[index])
                    .backgroundColor(BOOKCASE_PREVIEW_COVERS[index])
                    .linearGradient({ angle: 90, colors: [['#8F000000', 0], ['#29000000', 0.08], ['#57FFFFFF', 0.21],
                      ['#14FFFFFF', 0.36], ['#00000000', 0.56], ['#33000000', 0.84], ['#94000000', 1]] })
                }
                shelfSpineTitle({ title: title, style: option.value, width: 20, height: BOOKCASE_PREVIEW_HEIGHTS[index],
                  lying: false, look: ShelfParchment.look(this.bookshelfBookcaseParchment ? BOOKCASE_PREVIEW_PAPERS[index] :
                    BOOKCASE_PREVIEW_COVERS[index]), paper: this.bookshelfBookcaseParchment,
                  fontFamily: this.readerActiveFontFamily })
              }
              .width(20)
              .height(BOOKCASE_PREVIEW_HEIGHTS[index])
              .borderRadius(2)
              .clip(true)
              .shadow({ radius: 3, color: '#40000000', offsetX: 2, offsetY: 1 })
              .position({ x: 6 + index * 21, y: 92 - 10 - BOOKCASE_PREVIEW_HEIGHTS[index] })
            }, (title: string) => title)
            Row()
              .width('100%')
              .height(4)
              .position({ x: 0, y: 92 - 10 })
              .borderRadius({ bottomLeft: 2, bottomRight: 2 })
              .linearGradient({ angle: 180, colors: this.appDarkMode ? [['#5A5C64', 0], ['#202226', 1]] :
                [['#FFFFFF', 0], ['#D9D2C6', 1]] })
              .shadow({ radius: 4, color: '#33000000', offsetY: 2 })
          }
          .width('100%')
          .height(92)
          .padding({ left: 3, right: 3 })
          .borderRadius(14)
          .backgroundColor(this.inputColor())
          .border({ width: this.bookshelfBookcaseTitleStyle === option.value ? 2 : 0,
            color: ThemeRuntime.accentColor(this.appDarkMode) })
          .clip(true)
          Text(option.name)
            .fontSize(AppFontSize.CAPTION)
            .fontWeight(this.bookshelfBookcaseTitleStyle === option.value ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.bookshelfBookcaseTitleStyle === option.value ? this.primaryTextColor() : this.subTextColor())
        }
        .layoutWeight(1)
        .accessibilityText(`书名样式：${option.name}`)
        .accessibilitySelected(this.bookshelfBookcaseTitleStyle === option.value)
        .onClick(() => {
          if (this.bookshelfBookcaseTitleStyle === option.value) return;
          this.bookshelfBookcaseTitleStyle = option.value;
          this.onDisplaySettingChanged();
        })
      }, (option: BookcaseTitleStyleOption) => option.value)
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: 2, bottom: AppSpacing.LG })
  }

  bookshelfLayoutOptions(): SelectOption[] {
    return [{ value: '紧凑' }, { value: '宽松' }, { value: '平铺' }, { value: '陪伴' }, { value: '书柜' }];
  }

  bookshelfLayoutSelectedIndex(): number {
    if (this.bookshelfLayoutMode === 'bookcase') return 4;
    if (this.bookshelfLayoutMode === 'companion') return 3;
    return this.bookshelfLayoutMode === 'tile' ? 2 : (this.bookshelfLayoutMode === 'loose' ? 1 : 0);
  }

  lastReadPinOptions(): SelectOption[] {
    return [{ value: '关闭' }, { value: '中' }, { value: '大' }];
  }

  lastReadPinCountOptions(): SelectOption[] {
    return [{ value: '1本' }, { value: '2本' }, { value: '3本' }, { value: '4本' }, { value: '5本' }];
  }

  lastReadPinSelectedIndex(): number {
    return this.bookshelfLastReadPinMode === 'off' ? 0 : (this.bookshelfLastReadPinMode === 'large' ? 2 : 1);
  }

  lastReadLeafOptions(): SelectOption[] {
    return [{ value: '书籍信息' }, { value: '内容预览' }, { value: '自适应' }];
  }

  lastReadLeafSelectedIndex(): number {
    return this.bookshelfLastReadLeafMode === 'bookInfo' ? 0 :
      (this.bookshelfLastReadLeafMode === 'contentPreview' ? 1 : 2);
  }

  optionValue(options: SelectOption[], index: number): ResourceStr {
    if (index >= 0 && index < options.length) {
      return options[index].value;
    }
    return '';
  }

  /** 书架背景那一行右侧的状态；读 shelfBackdropRevision 让从背景页回来后跟着变。 */
  shelfBackdropSummary(): string {
    if (this.shelfBackdropRevision < 0) return '';
    const config = ShelfBackdropStore.current();
    const light = this.shelfBackdropKind(config, false);
    const dark = this.shelfBackdropKind(config, true);
    if (light !== dark) return `浅色${light} · 深色${dark}`;
    if (light !== '图片') return light === '纯色' ? '纯色纹理' : light;
    return config.display === ShelfBackdropStore.DISPLAY_FULL ? '自定义 · 全屏' : '自定义 · 顶部';
  }

  /** 这个模式实际用的背景；选了自定义但没有图时书架仍是主题背景。 */
  shelfBackdropKind(config: ShelfBackdropConfig, dark: boolean): string {
    const look = ShelfBackdropStore.lookOf(config, dark);
    if (!look) return '跟随主题';
    return look.image ? '图片' : '纯色';
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  inputColor(): string {
    return ThemeRuntime.inputColor(this.appDarkMode);
  }

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }

  @Builder
  itemDivider() {
    Divider()
      .strokeWidth(0.5)
      .color(ThemeRuntime.hairlineColor(this.appDarkMode))
      .width('calc(100% - 32vp)')
      .margin({ left: AppSpacing.XL, right: AppSpacing.XL })
  }

  @Builder
  selectItem(title: string, desc: string, options: SelectOption[], selected: number, onSelect: (index: number) => void) {
    SettingRow({ title: title, description: desc, showDivider: false }) {
      Select(options)
        .selected(selected)
        .value(this.optionValue(options, selected))
        .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
        .optionFont({ family: this.applicationFontFamily })
        .selectedOptionFont({ family: this.applicationFontFamily })
        .fontColor(this.subTextColor())
        .backgroundColor(Color.Transparent)
        .arrowPosition(ArrowPosition.END)
        .padding({ left: 0, right: 0 })
        .borderRadius(16)
        .border({ width: 0 })
        .optionBgColor(Color.Transparent)
        .divider(null)
        .optionFontColor(this.primaryTextColor())
        .selectedOptionFontColor(ThemeRuntime.accentColor(this.appDarkMode))
        .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
        .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
        .menuBackgroundBlurStyle(BlurStyle.NONE)
        .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
        .onSelect((index: number) => {
          onSelect(index);
        })
    }
  }

  // 取消关闭时开关要能弹回去，所以 isOn 绑定单独的 privateShelfSwitchOn 状态。
  @Builder
  privateShelfSwitchItem() {
    SettingSwitchRow({
      title: '隐私书架',
      description: '双击书架顶部空白处进出；关闭时可选移回书架或继续隐藏',
      isOn: this.privateShelfSwitchOn,
      showDivider: false,
      onChange: (checked: boolean) => {
        this.onPrivateShelfSwitchChanged(checked);
      }
    })
  }

  @Builder
  privateShelfBiometricItem() {
    SettingSwitchRow({
      title: '指纹或人脸解锁',
      description: '进入时先验证指纹或人脸，未通过可改输密码',
      isOn: this.privateShelfBiometricSwitchOn,
      showDivider: false,
      onChange: (checked: boolean) => {
        this.onPrivateShelfBiometricSwitchChanged(checked);
      }
    })
  }

  @Builder
  actionItem(title: string, desc: string, titleColor: string, onClick: () => void) {
    SettingNavRow({ title: title, description: desc, titleColor: titleColor, showDivider: false, onTap: onClick })
  }

  @Builder
  privatePasswordField(placeholder: string, value: string, onChange: (value: string) => void) {
    TextInput({ placeholder: placeholder, text: value })
      .type(InputType.Password)
      .width('100%')
      .height(44)
      .fontColor(this.primaryTextColor())
      .placeholderColor(this.subTextColor())
      .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
      .borderRadius(ThemeRuntime.mediumRadius())
      .margin({ bottom: AppSpacing.MD })
      .onChange((text: string) => {
        onChange(text);
      })
  }

  @Builder
  privatePasswordDialogContent() {
    Column() {
      Text(this.privatePasswordDialogMode === 'disable' ? '关闭隐私书架' : '隐私书架密码')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: AppSpacing.XL })

      if (this.privateShelfHasPassword) {
        this.privatePasswordField('当前密码', this.privatePasswordCurrent, (value: string) => {
          this.privatePasswordCurrent = value;
          this.privatePasswordError = '';
        })
      }
      if (this.privatePasswordDialogMode !== 'disable') {
        this.privatePasswordField(this.privateShelfHasPassword ? '新密码（留空则清除密码）' : '密码',
          this.privatePasswordNew, (value: string) => {
            this.privatePasswordNew = value;
            this.privatePasswordError = '';
          })
        this.privatePasswordField(this.privateShelfHasPassword ? '再次输入新密码' : '再次输入密码',
          this.privatePasswordConfirm, (value: string) => {
            this.privatePasswordConfirm = value;
            this.privatePasswordError = '';
          })
      }

      if (this.privatePasswordError) {
        Text(this.privatePasswordError)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
          .width('100%')
      }

      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => this.closePrivatePasswordDialog())

        Button(this.privatePasswordDialogMode === 'disable' ? '关闭' : '保存')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.submitPrivatePasswordDialog();
          })
      }
      .width('100%')
      .margin({ top: AppSpacing.LG })
    }
    .padding(AppSpacing.XXL)
  }

  @Builder
  navItem(title: string, desc: string, url: string) {
    SettingNavRow({
      title: title,
      description: desc,
      showDivider: false,
      onTap: () => {
        router.pushUrl({ url });
      }
    })
  }
}
