import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingRow, SettingSwitchRow } from '../components/common/SettingRow';
import { ShelfOrnamentView } from '../components/home/ShelfOrnamentView';
import { BookshelfDisplaySettings, BookshelfDisplaySettingsStore } from '../utils/BookshelfDisplaySettingsStore';
import { ShelfCustomOrnament, ShelfOrnaments } from '../utils/ShelfOrnaments';
import { ShelfCustomOrnamentStore } from '../utils/ShelfCustomOrnamentStore';
import { ShelfThemeOrnaments } from '../utils/ShelfThemeOrnaments';
import { ShelfOrnamentImage } from '../utils/ShelfOrnamentImage';
import { ThemedDialog } from '../utils/ThemedDialog';
import { HdsFeedback } from '../utils/HdsFeedback';
import { selectDocuments, selectImages } from '../platform/Files';
import picker from '@ohos.file.picker';
import { promptAction, router } from '@kit.ArkUI';
import { AmbientSound } from '../utils/AmbientSound';
import { AmbientSoundStyles } from '../utils/AmbientSoundStyles';

/**
 * 书架设置 › 摆件设置：书柜布局里摆哪几件、摆件的互动（长按拖动、闹钟走时、点按动效），以及收音机开关的背景声
 * （哪一种自然声、音量、朗读和听书时怎么处理）。设置都存在书架显示设置里，改了立刻生效。
 * “我的摆件”是用户自己上传的（图片、SVG 或照片抠图），最多 ShelfOrnaments.CUSTOM_MAX 件：
 * 点一下摆出或收起，长按调整、换图或删除；添加和调整都在 ShelfCustomOrnamentEdit 页。
 * 终身超级会员打开数据同步的“书柜摆件”后随云同步（CloudOrnamentSync）；两台设备合并后超过上限时全部保留，
 * 删到上限以下才出现“添加”。
 * “本主题摆件”是当前主题自带的（主题包或内置专属主题，见 ShelfThemeOrnaments），只在主题带了摆件时出现：点一下摆出或收起，
 * 长按可以留一份到“我的摆件”。应用主题时不会自动摆出，也不提示。
 */
@Entry
@Component
struct ShelfOrnamentSettingsPage {
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('bookshelfBookcaseDecorPieces') pieces: string = ShelfOrnaments.ALL;
  @StorageLink('bookshelfBookcaseDecorDrag') dragEnabled: boolean = true;
  @StorageLink('bookshelfBookcaseDecorClockLive') clockLive: boolean = true;
  @StorageLink('bookshelfBookcaseDecorEffects') effects: boolean = true;
  @StorageLink('bookshelfBookcaseDecorSound') soundEnabled: boolean = true;
  @StorageLink('ambientSoundStyle') soundStyle: string = 'rain';
  @StorageLink('ambientSoundVolume') soundVolume: number = 60;
  @StorageLink('ambientSoundDuck') soundDuck: string = 'lower';
  @StorageProp('ambientSoundOn') soundOn: boolean = false;
  @StorageProp('ambientSoundPreview') soundPreview: string = '';
  @StorageProp('ambientSoundPreparing') soundPreparing: boolean = false;
  @StorageProp('shelfCustomOrnamentRevision') customRevision: number = 0;
  @StorageProp('accountMembershipSku') membershipSku: string = '';
  @StorageProp('cloudSyncEnabled') cloudSyncEnabled: boolean = false;
  @StorageProp('cloudSyncShelfOrnamentsEnabled') ornamentSyncEnabled: boolean = true;

  aboutToAppear(): void {
    this.syncBars();
  }

  onPageShow(): void {
    this.syncBars();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: '摆件设置', content: () => {
        this.pageContent()
      } })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 从当前生效的设置出发改几项，立刻生效并存盘。 */
  update(change: (settings: BookshelfDisplaySettings) => void, persist: boolean = true): void {
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    change(settings);
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    AmbientSound.settingsChanged();
    if (!persist) return;
    BookshelfDisplaySettingsStore.save(getContext(this), settings).catch((e: Error): void => {
      console.warn('保存摆件设置失败:', e);
    });
  }

  shown(kind: string): boolean {
    return ShelfOrnaments.shown(this.pieces).includes(kind);
  }

  togglePiece(kind: string): void {
    const on = !this.shown(kind);
    this.update((settings: BookshelfDisplaySettings): void => {
      settings.bookcaseDecorPieces = ShelfOrnaments.toggle(settings.bookcaseDecorPieces, kind, on);
    });
  }

  /** 云同步合并后超过上限：全部保留，删到上限以下才能再加。 */
  overLimitNote(): string {
    const count = this.customIds().length;
    return count > ShelfOrnaments.CUSTOM_MAX ?
      `和其他设备同步后现在有 ${count} 件，删到 ${ShelfOrnaments.CUSTOM_MAX} 件以下才能再添加。` : '';
  }

  /** 摆件云同步只给终身超级会员，开关在数据同步页。 */
  syncNote(): string {
    if (this.membershipSku !== 'SUPER_LIFETIME') return '图片只存在这台设备上，会进本地备份；终身超级会员可以云同步。';
    if (!this.cloudSyncEnabled || !this.ornamentSyncEnabled) {
      return '图片只存在这台设备上，会进本地备份；在“数据同步”里打开“书柜摆件”可以云同步。';
    }
    return '图片会云同步到你登录的其他设备，也会进本地备份。';
  }

  customIds(): string[] {
    return this.customRevision >= 0 ?
      ShelfOrnaments.customs().map((item: ShelfCustomOrnament): string => item.id) : [];
  }

  /** “我的摆件”按三个一行排，最后一格是“添加”（满了就不放）。 */
  customRows(): string[][] {
    const cells = this.customIds();
    if (cells.length < ShelfOrnaments.CUSTOM_MAX) cells.push('+');
    return this.rowsOf(cells);
  }

  rowsOf(cells: string[]): string[][] {
    const rows: string[][] = [];
    for (let index = 0; index < cells.length; index += 3) {
      const row = cells.slice(index, index + 3);
      while (row.length < 3) row.push('');
      rows.push(row);
    }
    return rows;
  }

  themeIds(): string[] {
    return this.customRevision >= 0 && this.themeRevision >= 0 ?
      ShelfOrnaments.themeOrnaments().map((item: ShelfCustomOrnament): string => item.id) : [];
  }

  themeName(): string {
    const source = this.customRevision >= 0 ? ShelfThemeOrnaments.current() : null;
    return source ? source.name : '';
  }

  allThemeShown(): boolean {
    const shown = ShelfOrnaments.shown(this.pieces);
    return this.themeIds().every((kind: string): boolean => shown.includes(kind));
  }

  toggleAllTheme(): void {
    const on = !this.allThemeShown();
    const ids = this.themeIds();
    this.update((settings: BookshelfDisplaySettings): void => {
      let pieces = settings.bookcaseDecorPieces;
      for (const kind of ids) pieces = ShelfOrnaments.toggle(pieces, kind, on);
      settings.bookcaseDecorPieces = pieces;
    });
  }

  async themeMenu(kind: string): Promise<void> {
    const item = ShelfOrnaments.image(kind);
    if (!item) return;
    const shown = this.shown(kind);
    const full = ShelfOrnaments.customs().length >= ShelfOrnaments.CUSTOM_MAX;
    const name = this.themeName();
    let index = -1;
    try {
      const picked = await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: `${item.name}${name ? ` · 来自主题“${name}”` : ''}`,
        buttons: [
          { text: full ? `我的摆件已满 ${ShelfOrnaments.CUSTOM_MAX} 件` : '留一份到我的摆件',
            color: full ? this.subTextColor() : this.primaryTextColor() },
          { text: shown ? '从书柜收起' : '摆到书柜上', color: this.primaryTextColor() }
        ]
      }, this.appDarkMode);
      index = picked.index;
    } catch (_) {
      return;
    }
    if (index === 1) {
      this.togglePiece(kind);
      return;
    }
    if (index !== 0 || full) return;
    try {
      await ShelfCustomOrnamentStore.copyFromTheme(getContext(this), kind);
      HdsFeedback.showToast(shown ? '已留到我的摆件，书柜上换成了这一份' : '已留到我的摆件');
    } catch (e) {
      console.warn('主题摆件留到我的摆件失败:', e);
      HdsFeedback.showToast('没能留下这件摆件');
    }
  }

  /** 选图的来源：图库、文件（PNG/WebP/SVG）、照片抠图；选好后到调整页。id 非空是给这件换图。 */
  async addFrom(id: string): Promise<void> {
    const labels: string[] = ['从图库选图片', '从文件选（PNG、WebP、SVG）'];
    if (ShelfOrnamentImage.canCutout()) labels.push('照片抠图');
    let index = -1;
    try {
      const picked = await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: id ? '换一张图' : '添加摆件',
        buttons: this.menuButtons(labels)
      }, this.appDarkMode);
      index = picked.index;
    } catch (_) {
      return;
    }
    try {
      let uri = '';
      let mode = 'image';
      if (index === 1) {
        const options = new picker.DocumentSelectOptions();
        options.maxSelectNumber = 1;
        options.fileSuffixFilters = ['图片|.png,.webp,.svg'];
        const result = await selectDocuments(getContext(this), options);
        uri = result.length > 0 ? result[0] : '';
        if (ShelfOrnamentImage.isSvg(uri)) mode = 'svg';
      } else if (index === 0 || index === 2) {
        const result = await selectImages(getContext(this), 1);
        uri = result.length > 0 ? result[0] : '';
        if (index === 2) mode = 'cutout';
      }
      if (!uri) return;
      router.pushUrl({ url: 'pages/ShelfCustomOrnamentEdit', params: { id: id, uri: uri, mode: mode } });
    } catch (e) {
      console.warn('选摆件图片失败:', e);
      HdsFeedback.showToast('没能打开选图');
    }
  }

  menuButtons(labels: string[]): [promptAction.Button, promptAction.Button?, promptAction.Button?] {
    const color = this.primaryTextColor();
    const first: promptAction.Button = { text: labels[0], color: color };
    const second: promptAction.Button = { text: labels[1], color: color };
    if (labels.length < 3) return [first, second];
    const third: promptAction.Button = { text: labels[2], color: color };
    return [first, second, third];
  }

  async customMenu(id: string): Promise<void> {
    const item = ShelfOrnaments.custom(id);
    if (!item) return;
    let index = -1;
    try {
      const picked = await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: item.name || '摆件',
        buttons: [
          { text: '调整名字、大小和动效', color: this.primaryTextColor() },
          { text: '换一张图', color: this.primaryTextColor() },
          { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }
        ]
      }, this.appDarkMode);
      index = picked.index;
    } catch (_) {
      return;
    }
    if (index === 0) router.pushUrl({ url: 'pages/ShelfCustomOrnamentEdit', params: { id: id } });
    else if (index === 1) this.addFrom(id);
    else if (index === 2) this.removeCustom(item);
  }

  async removeCustom(item: ShelfCustomOrnament): Promise<void> {
    try {
      const result = await ThemedDialog.showDialog(this.getUIContext(), {
        title: `删除“${item.name || '摆件'}”？`,
        message: '书柜上会收起这件，图片也一起删掉。',
        buttons: [{ text: '取消', color: this.subTextColor() },
          { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
      }, this.appDarkMode);
      if (result.index !== 1) return;
    } catch (_) {
      return;
    }
    await ShelfCustomOrnamentStore.removeAndForget(getContext(this), item.id);
  }

  pickStyle(kind: string): void {
    this.update((settings: BookshelfDisplaySettings): void => {
      settings.ambientSoundStyle = kind;
    });
    // 没开着时点一种只是试听几秒；开着时上面改完设置就已经切过去了。
    if (!this.soundOn) AmbientSound.startPreview(getContext(this), kind);
  }

  sounding(kind: string): boolean {
    return this.soundPreview ? this.soundPreview === kind : (this.soundOn && this.soundStyle === kind);
  }

  styleSymbol(kind: string): Resource {
    if (kind === 'sea') return $r('sys.symbol.waveform');
    if (kind === 'fire') return $r('sys.symbol.flame');
    if (kind === 'wind') return $r('sys.symbol.wind');
    if (kind === 'brook') return $r('sys.symbol.drop');
    if (kind === 'night') return $r('sys.symbol.moon');
    return $r('sys.symbol.rainstorm');
  }

  @Builder
  pageContent() {
    this.sectionTitle('摆出来的摆件')
    Column({ space: AppSpacing.MD }) {
      Row({ space: AppSpacing.MD }) {
        this.pieceTile('clock')
        this.pieceTile('vase')
        this.pieceTile('candle')
      }
      Row({ space: AppSpacing.MD }) {
        this.pieceTile('radio')
        this.pieceTile('globe')
        this.pieceTile('frame')
      }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())

    if (this.themeIds().length > 0) {
      this.themeSectionTitle()
      Column({ space: AppSpacing.MD }) {
        ForEach(this.rowsOf(this.themeIds()), (row: string[]) => {
          Row({ space: AppSpacing.MD }) {
            ForEach(row, (cell: string) => {
              if (cell) {
                this.pieceTile(cell)
              } else {
                Blank().layoutWeight(1).height(98)
              }
            }, (cell: string, index: number): string => `${index}_${cell}`)
          }
        }, (row: string[]): string => `${this.customRevision}_${row.join(',')}`)
      }
      .width('calc(100% - 24vp)')
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
      .padding(AppSpacing.LG)
      .borderRadius(ThemeRuntime.cardRadius())
      .backgroundColor(this.cardColor())
      Text('来自当前主题，点一下摆出或收起。换成别的主题时它们会从书柜上收起，换回来按原来的位置摆回。' +
        '长按可以留一份到“我的摆件”。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD })
    }

    this.customSectionTitle()
    Column({ space: AppSpacing.MD }) {
      ForEach(this.customRows(), (row: string[]) => {
        Row({ space: AppSpacing.MD }) {
          ForEach(row, (cell: string) => {
            if (cell === '+') {
              this.addTile()
            } else if (cell) {
              this.pieceTile(cell)
            } else {
              Blank().layoutWeight(1).height(98)
            }
          }, (cell: string, index: number): string => `${index}_${cell}`)
        }
      }, (row: string[]): string => `${this.customRevision}_${row.join(',')}`)
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .padding(AppSpacing.LG)
    .borderRadius(ThemeRuntime.cardRadius())
    .backgroundColor(this.cardColor())
    Text(`可以用透明底的 PNG、WebP、SVG，或者从照片里抠出主体，最多 ${ShelfOrnaments.CUSTOM_MAX} 件。` +
      `长按自己的摆件可以调整、换图或删除。${this.overLimitNote()}${this.syncNote()}`)
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD })

    this.sectionTitle('互动')
    Column() {
      SettingSwitchRow({
        title: '长按拖动摆放',
        description: '按住摆件拿起来，拖到任意一层松手放下，书会让出位置',
        isOn: this.dragEnabled,
        onChange: (value: boolean) => {
          this.update((settings: BookshelfDisplaySettings): void => {
            settings.bookcaseDecorDrag = value;
          });
        }
      })
      SettingRow({ title: '恢复默认摆放', description: '摆件回到最初的位置' }) {
        Text('恢复')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
          .padding({ left: AppSpacing.LG, top: AppSpacing.SM, bottom: AppSpacing.SM })
          .onClick(() => {
            this.update((settings: BookshelfDisplaySettings): void => {
              settings.bookcaseDecorPlaces = '';
            });
          })
      }
      SettingSwitchRow({
        title: '闹钟显示当前时间',
        description: '指针跟着系统时间走；关闭后停在十点十分',
        isOn: this.clockLive,
        onChange: (value: boolean) => {
          this.update((settings: BookshelfDisplaySettings): void => {
            settings.bookcaseDecorClockLive = value;
          });
        }
      })
      SettingSwitchRow({
        title: '点按动效',
        description: '点摆件有小动作，点相框换成最近在读的封面',
        isOn: this.effects,
        showDivider: false,
        onChange: (value: boolean) => {
          this.update((settings: BookshelfDisplaySettings): void => {
            settings.bookcaseDecorEffects = value;
          });
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    this.sectionTitle('收音机背景声')
    Column() {
      SettingSwitchRow({
        title: '点收音机播放背景声',
        description: '打开后整个应用都能听到，看书时也继续',
        isOn: this.soundEnabled,
        onChange: (value: boolean) => {
          if (!value) AmbientSound.turnOff();
          this.update((settings: BookshelfDisplaySettings): void => {
            settings.bookcaseDecorSound = value;
          });
        }
      })
      SettingSwitchRow({
        title: '正在播放',
        description: this.soundPreparing ? '第一次用这种声音，正在准备…' : '在书架上点收音机也能开关',
        isOn: this.soundOn,
        switchEnabled: this.soundEnabled,
        onChange: (value: boolean) => {
          if (value) AmbientSound.turnOn(getContext(this));
          else AmbientSound.turnOff();
        }
      })
      Column({ space: AppSpacing.MD }) {
        Row({ space: AppSpacing.MD }) {
          this.styleTile('rain')
          this.styleTile('sea')
          this.styleTile('fire')
        }
        Row({ space: AppSpacing.MD }) {
          this.styleTile('wind')
          this.styleTile('brook')
          this.styleTile('night')
        }
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.SM })
      .opacity(this.soundEnabled ? 1 : 0.4)
      .enabled(this.soundEnabled)

      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.speaker'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
        Slider({ value: this.soundVolume, min: 0, max: 100, step: 1 })
          .layoutWeight(1)
          .height(36)
          .selectedColor(ThemeRuntime.accentColor(this.appDarkMode))
          .blockColor(ThemeRuntime.accentColor(this.appDarkMode))
          .trackColor(this.appDarkMode ? '#33FFFFFF' : '#1F000000')
          .accessibilityText('背景声音量')
          .onChange((next: number, mode: SliderChangeMode) => {
            const volume = Math.round(next);
            // 拖动途中只改音量，松手才存。
            this.update((settings: BookshelfDisplaySettings): void => {
              settings.ambientSoundVolume = volume;
            }, mode === SliderChangeMode.End || mode === SliderChangeMode.Click);
          })
        SymbolGlyph($r('sys.symbol.speaker_wave_2'))
          .fontSize(18)
          .fontColor([this.subTextColor()])
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.SM })
      .opacity(this.soundEnabled ? 1 : 0.4)
      .enabled(this.soundEnabled)

      SettingRow({ title: '朗读、听书时', description: '看视频时始终暂停', showDivider: false }) {
        Row({ space: AppSpacing.SM }) {
          this.duckChoice('lower', '调低')
          this.duckChoice('pause', '暂停')
        }
        .margin({ left: AppSpacing.MD })
      }
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    Text('没在播放时点一种声音会试听几秒。背景声跟随媒体音量，这里的滑条是在它之上的相对大小。应用退到后台时背景声会停，回来接着响。')
      .fontSize(AppFontSize.CAPTION)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG })
  }

  /** 摆件小图按高度缩到差不多大。 */
  pieceScale(kind: string): number {
    return Math.min(0.72, 54 / ShelfOrnaments.height(kind));
  }

  @Builder
  pieceTile(kind: string) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 6 }) {
        // 摆件按原尺寸放进定宽高的外框再整体缩小：直接缩自定义组件时，它的外壳会被这个小格子压窄，
        // 里面按原尺寸从左上角画，整件就偏右偏下，和下面的名字对不齐。
        Stack({ alignContent: Alignment.Center }) {
          Stack() {
            ShelfOrnamentView({ kind: kind, dark: this.appDarkMode, still: true })
          }
          .width(ShelfOrnaments.width(kind))
          .height(ShelfOrnaments.height(kind))
          .scale({ x: this.pieceScale(kind), y: this.pieceScale(kind) })
        }
        .width(ShelfOrnaments.width(kind) * this.pieceScale(kind))
        .height(56)
        Text(ShelfOrnaments.label(kind))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 6, right: 6 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.End)
      .padding({ bottom: 8 })
      .opacity(this.shown(kind) ? 1 : 0.45)
      Stack() {
        if (this.shown(kind)) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(10)
            .fontColor([ThemeRuntime.onFillColor(ThemeRuntime.accentColor(this.appDarkMode))])
        }
      }
      .width(18)
      .height(18)
      .borderRadius(9)
      .backgroundColor(this.shown(kind) ? ThemeRuntime.accentColor(this.appDarkMode) :
        ThemeRuntime.hairlineColor(this.appDarkMode))
      .margin({ top: 7, right: 7 })
    }
    .layoutWeight(1)
    .height(98)
    .borderRadius(16)
    .backgroundColor(ThemeRuntime.inputColor(this.appDarkMode))
    .accessibilityText(`${ShelfOrnaments.label(kind)}${this.shown(kind) ? '，已摆出' : '，未摆出'}`)
    .onClick(() => this.togglePiece(kind))
    .gesture(LongPressGesture({ repeat: false }).onAction((): void => {
      if (ShelfOrnaments.isCustomId(kind)) this.customMenu(kind);
      else if (ShelfOrnaments.isThemeId(kind)) this.themeMenu(kind);
    }))
  }

  @Builder
  addTile() {
    Column({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(22)
        .fontColor([ThemeRuntime.accentColor(this.appDarkMode)])
      Text('添加')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
    }
    .layoutWeight(1)
    .height(98)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .border({ width: 1, color: ThemeRuntime.hairlineColor(this.appDarkMode), style: BorderStyle.Dashed })
    .accessibilityText('添加摆件')
    .onClick(() => this.addFrom(''))
  }

  @Builder
  styleTile(kind: string) {
    Column({ space: 6 }) {
      SymbolGlyph(this.styleSymbol(kind))
        .fontSize(22)
        .fontColor([this.soundStyle === kind ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
          this.primaryTextColor()])
        .symbolEffect(new HierarchicalSymbolEffect(EffectFillStyle.ITERATIVE), this.sounding(kind))
      Text(AmbientSoundStyles.label(kind))
        .fontSize(AppFontSize.BODY)
        .fontWeight(this.soundStyle === kind ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.soundStyle === kind ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) :
          this.primaryTextColor())
    }
    .layoutWeight(1)
    .height(72)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor(this.soundStyle === kind ? ThemeRuntime.selectedChipColor(this.appDarkMode) :
      ThemeRuntime.inputColor(this.appDarkMode))
    .border({ width: this.soundStyle === kind ? 1.5 : 0, color: ThemeRuntime.accentColor(this.appDarkMode) })
    .accessibilityText(`${AmbientSoundStyles.label(kind)}${this.soundStyle === kind ? '，已选' : ''}`)
    .onClick(() => this.pickStyle(kind))
  }

  @Builder
  duckChoice(value: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.soundDuck === value ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) : this.primaryTextColor())
      .height(32)
      .padding({ left: 14, right: 14 })
      .borderRadius(16)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.soundDuck === value ? ThemeRuntime.selectedChipColor(this.appDarkMode) : Color.Transparent)
      .border({ width: this.soundDuck === value ? 0 : 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
      .accessibilityText(`朗读、听书时${label}${this.soundDuck === value ? '，已选' : ''}`)
      .onClick(() => {
        this.update((settings: BookshelfDisplaySettings): void => {
          settings.ambientSoundDuck = value;
        });
      })
  }

  /** “本主题摆件”的标题：后面跟主题名小标签，右边是“全部摆出 / 全部收起”。 */
  @Builder
  themeSectionTitle() {
    Row({ space: AppSpacing.SM }) {
      Text('本主题摆件')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
      if (this.themeName()) {
        Text(this.themeName())
          .fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 140 })
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(10)
          .backgroundColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
      }
      Blank()
      Text(this.allThemeShown() ? '全部收起' : '全部摆出')
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
        .padding({ left: AppSpacing.MD, top: 2, bottom: 2 })
        .onClick(() => this.toggleAllTheme())
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }

  @Builder
  // 件数在这里现读：按值传进 @Builder 的字符串不会随加减摆件刷新。
  customSectionTitle() {
    Row() {
      Text('我的摆件')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
      Blank()
      Text(`${this.customIds().length} / ${ShelfOrnaments.CUSTOM_MAX}`)
        .fontSize(AppFontSize.CAPTION)
        .fontColor(this.subTextColor())
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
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

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }
}
