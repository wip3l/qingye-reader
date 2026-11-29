import { router } from '@kit.ArkUI';
import { SettingNavRow, SettingSwitchRow } from './common/SettingRow';
import { MimoRole } from '../core/mimo/MimoPolicy';
import { ReaderNamePatterns } from '../core/reader/ReaderNamePatterns';
import { ReaderNameStyle } from '../model/reader/ReaderNameStyle';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { HdsFeedback } from '../utils/HdsFeedback';
import { MimoBookCast, MimoStore } from '../utils/mimo/MimoStore';

/** 一个人在人物列表里的人名颜色。 */
export class BookNameColor {
  /** 色板下标，-1 不上色。 */
  index: number = -1;
  /** 名字和色点显示的颜色；不上色为空。 */
  color: string = '';
  /** 单独设过样式。 */
  own: boolean = false;
}

/**
 * 正文人名上色在“本书人物”页里的几块：开关与人名样式（BookNameStyleSection）、人物行上的色点（NameColorDot）、
 * 点色点弹出的色板（NameColorSheet）。人名颜色就画在人物列表的每一行上，不另列一份名单。
 * 多角色朗读的两种人物页（离线/自定义音色、MiMo）共用；数据都在本书人物档案里（见 ReaderNameStyle）。
 */
export class BookNameColors {
  /** 人物 id → 人名颜色；旁白不在里面。 */
  static of(cast: MimoBookCast, dark: boolean): Map<string, BookNameColor> {
    const result = new Map<string, BookNameColor>();
    const roles = ReaderNameStyle.characters(cast);
    const colors = ReaderNameStyle.colors(cast);
    roles.forEach((role: MimoRole, index: number) => {
      const item = new BookNameColor();
      item.index = colors[index];
      item.color = ReaderNameStyle.roleColor(cast, role, colors[index], dark);
      item.own = !!(role.nameRule && role.nameRule.trim());
      result.set(role.id, item);
    });
    return result;
  }

  static openStyle(book: string, roleId: string): void {
    const params: Record<string, string> = { 'nameStyleBook': book };
    if (roleId) params['nameStyleRole'] = roleId;
    router.pushUrl({ url: 'pages/ReaderFontSettings', params: params });
  }
}

/** “本书人物”页里的正文人名上色开关和人名样式（进阅读字体页的规则编辑改）。 */
@Component
export struct BookNameStyleSection {
  @Prop book: string = '';
  @StorageProp('appDarkMode') dark: boolean = false;
  @StorageProp('mimoVoicesRevision') @Watch('reload') revision: number = 0;
  @State on: boolean = false;
  @State summary: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    if (!this.book) return;
    try {
      const cast = MimoStore.cast(this.book);
      this.on = cast.nameStyleOn === true;
      this.summary = ReaderNameStyle.summary(cast);
    } catch (error) {
      console.warn('读取本书人名样式失败:', error);
    }
  }

  private setOn(isOn: boolean): void {
    try {
      const cast = MimoStore.cast(this.book);
      cast.nameStyleOn = isOn;
      MimoStore.saveCast(this.book, cast);
    } catch (error) {
      console.warn('保存本书人名样式失败:', error);
      HdsFeedback.showToast('保存失败');
    }
    this.reload();
  }

  build() {
    Column() {
      SettingSwitchRow({
        title: '正文里人名上色',
        description: '人物和别名在正文里按人名样式显示，只对这本书',
        isOn: this.on,
        showDivider: this.on,
        onChange: (isOn: boolean) => this.setOn(isOn)
      })
      if (this.on) {
        SettingNavRow({ title: '人名样式', value: this.summary, showDivider: false,
          onTap: (): void => BookNameColors.openStyle(this.book, '') })
      }
    }
    .width('100%')
    .backgroundColor(ThemeRuntime.cardColor(this.dark))
    .borderRadius(ThemeRuntime.cardRadius())
  }
}

/** 人物行上的人名色点：不上色画成虚线空心圈；单独设过样式外面多一圈强调色描边。 */
@Component
export struct NameColorDot {
  @Prop color: string = '';
  @Prop own: boolean = false;
  @Prop name: string = '';
  @StorageProp('appDarkMode') dark: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  onTap: () => void = (): void => {};

  build() {
    Stack() {
      if (this.color) {
        Circle().width(18).height(18).fill(this.color)
      } else {
        Circle().width(18).height(18).fill(Color.Transparent)
          .stroke(ThemeRuntime.subTextColor(this.dark)).strokeWidth(1).strokeDashArray([3, 3])
      }
    }
    .width(28)
    .height(28)
    .borderRadius(14)
    .border({ width: this.own ? 1.5 : 0, color: ThemeRuntime.accentColor(this.dark) })
    .responseRegion({ x: -6, y: -8, width: 40, height: 44 })
    .accessibilityText(`${this.name}的人名颜色${this.color ? '' : '，不上色'}，点按修改`)
    .onClick(() => this.onTap())
  }
}

/** 点色点弹出的面板：换颜色、不上色、单独设置样式。改动直接存进本书人物档案。 */
@Component
export struct NameColorSheet {
  @Prop book: string = '';
  @Prop roleId: string = '';
  @StorageProp('appDarkMode') dark: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('mimoVoicesRevision') @Watch('reload') revision: number = 0;
  @State name: string = '';
  @State selected: number = -1;
  @State color: string = '';
  onDone: () => void = (): void => {};

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    if (!this.book || !this.roleId) return;
    try {
      const cast = MimoStore.cast(this.book);
      const role = cast.roles.find((item: MimoRole): boolean => item.id === this.roleId);
      this.name = role?.name ?? '';
      const color = BookNameColors.of(cast, this.dark).get(this.roleId);
      this.selected = color?.index ?? -1;
      this.color = color?.color ?? '';
    } catch (error) {
      console.warn('读取人名颜色失败:', error);
    }
  }

  private setColor(index: number): void {
    const roleId = this.roleId;
    try {
      const cast = MimoStore.cast(this.book);
      const role = cast.roles.find((item: MimoRole): boolean => item.id === roleId);
      if (role) role.nameColor = index;
      MimoStore.saveCast(this.book, cast);
    } catch (error) {
      console.warn('保存人名颜色失败:', error);
      HdsFeedback.showToast('保存失败');
    }
    this.onDone();
  }

  build() {
    Column({ space: AppSpacing.LG }) {
      Column({ space: AppSpacing.XS }) {
        Text(`${this.name}的人名颜色`)
          .fontSize(AppFontSize.SUBTITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .width('100%')
        Text() {
          Span('正文里显示为：“')
          Span(this.name)
            .fontColor(this.color || ThemeRuntime.primaryTextColor(this.dark))
            .fontWeight(this.color ? FontWeight.Medium : FontWeight.Regular)
          Span('抬头看了一眼天色。”')
        }
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.subTextColor(this.dark))
        .width('100%')
      }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(ReaderNamePatterns.PALETTE, (pair: string[], index: number) => {
          Stack() {
            Circle().width(30).height(30).fill(pair[this.dark ? 1 : 0])
          }
          .width(38)
          .height(38)
          .borderRadius(19)
          .border({ width: this.selected === index ? 2 : 0, color: ThemeRuntime.accentColor(this.dark) })
          .margin({ bottom: AppSpacing.SM })
          .accessibilityText(`颜色 ${index + 1}`)
          .onClick(() => this.setColor(index))
        }, (pair: string[], index: number): string => `${index}|${pair[0]}|${this.selected === index}|${this.dark}`)
      }
      .width('100%')
      Row({ space: AppSpacing.SM }) {
        Button('不上色')
          .layoutWeight(1)
          .height(40)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .backgroundColor(ThemeRuntime.softFillColor(this.dark))
          .onClick(() => this.setColor(ReaderNamePatterns.NONE))
        Button('单独设置样式…')
          .layoutWeight(1)
          .height(40)
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.dark))
          .backgroundColor(ThemeRuntime.accentSurfaceColor(this.dark))
          .onClick(() => {
            const roleId = this.roleId;
            this.onDone();
            BookNameColors.openStyle(this.book, roleId);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.XXXL })
  }
}
