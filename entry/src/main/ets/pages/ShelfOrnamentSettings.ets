import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingRow, SettingSwitchRow } from '../components/common/SettingRow';
import { ShelfOrnamentView } from '../components/home/ShelfOrnamentView';
import { BookshelfDisplaySettings, BookshelfDisplaySettingsStore } from '../utils/BookshelfDisplaySettingsStore';
import { ShelfOrnaments } from '../utils/ShelfOrnaments';
import { AmbientSound } from '../utils/AmbientSound';
import { AmbientSoundStyles } from '../utils/AmbientSoundStyles';

/**
 * 书架设置 › 书架摆件：书柜布局里摆哪几件、摆件的互动（长按拖动、闹钟走时、点按动效），以及收音机开关的背景声
 * （哪一种自然声、音量、朗读和听书时怎么处理）。设置都存在书架显示设置里，改了立刻生效。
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

  aboutToAppear(): void {
    this.syncBars();
  }

  onPageShow(): void {
    this.syncBars();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: '书架摆件', content: () => {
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
      console.warn('保存书架摆件设置失败:', e);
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
        description: '点干花会摇、烛台火苗会晃、地球仪会转，点相框换成最近读的书的封面；烛火平时也有轻微跳动',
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
        Stack({ alignContent: Alignment.Center }) {
          ShelfOrnamentView({ kind: kind, dark: this.appDarkMode, still: true })
            .scale({ x: this.pieceScale(kind), y: this.pieceScale(kind) })
        }
        .width(ShelfOrnaments.width(kind) * this.pieceScale(kind))
        .height(56)
        Text(ShelfOrnaments.label(kind))
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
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
            .fontColor(['#FFFFFF'])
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
  }

  @Builder
  styleTile(kind: string) {
    Column({ space: 6 }) {
      SymbolGlyph(this.styleSymbol(kind))
        .fontSize(22)
        .fontColor([this.soundStyle === kind ? ThemeRuntime.accentColor(this.appDarkMode) : this.primaryTextColor()])
        .symbolEffect(new HierarchicalSymbolEffect(EffectFillStyle.ITERATIVE), this.sounding(kind))
      Text(AmbientSoundStyles.label(kind))
        .fontSize(AppFontSize.BODY)
        .fontWeight(this.soundStyle === kind ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.soundStyle === kind ? ThemeRuntime.accentColor(this.appDarkMode) : this.primaryTextColor())
    }
    .layoutWeight(1)
    .height(72)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor(this.soundStyle === kind ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) :
      ThemeRuntime.inputColor(this.appDarkMode))
    .border({ width: this.soundStyle === kind ? 1.5 : 0, color: ThemeRuntime.accentColor(this.appDarkMode) })
    .accessibilityText(`${AmbientSoundStyles.label(kind)}${this.soundStyle === kind ? '，已选' : ''}`)
    .onClick(() => this.pickStyle(kind))
  }

  @Builder
  duckChoice(value: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.soundDuck === value ? ThemeRuntime.accentColor(this.appDarkMode) : this.primaryTextColor())
      .height(32)
      .padding({ left: 14, right: 14 })
      .borderRadius(16)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.soundDuck === value ? ThemeRuntime.accentSurfaceColor(this.appDarkMode) : Color.Transparent)
      .border({ width: this.soundDuck === value ? 0 : 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
      .accessibilityText(`朗读、听书时${label}${this.soundDuck === value ? '，已选' : ''}`)
      .onClick(() => {
        this.update((settings: BookshelfDisplaySettings): void => {
          settings.ambientSoundDuck = value;
        });
      })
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
