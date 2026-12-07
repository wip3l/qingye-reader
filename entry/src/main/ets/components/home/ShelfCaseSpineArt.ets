import { ShelfParchment, ShelfParchmentLook } from '../../utils/ShelfParchment';

/**
 * 书柜书脊与羊皮纸封面的画法，书架、书架设置里的样式预览、截给 3D 书和阅读页的封面图共用。
 * 都是全局 Builder：参数是一个对象字面量（按引用传，书架状态变了跟着重画）。
 */

/** 书脊上的书名（四种样式之一），画在宽 width、高 height 的书脊里；lying 为平放的书（width 是书长）。 */
export interface ShelfSpineTitleArgs {
  title: string;
  style: string;
  width: number;
  height: number;
  lying: boolean;
  look: ShelfParchmentLook;
  /** 书脊是纯色纸面（羊皮纸），否则是包着原封面图：原封面上印的字外面加一圈柔边，花封面也读得出。 */
  paper: boolean;
  fontFamily: string;
  /** 只要书名本身：烫金样式不压上下两组金线（唱片封套上借书脊的书名画法时用）。 */
  plain?: boolean;
}

/** 羊皮纸书脊的纸面：纸色、纸纹、圆脊明暗，bands 时上下各压两道横线（平放的书在两头）。 */
export interface ShelfSpineSurfaceArgs {
  width: number;
  height: number;
  lying: boolean;
  look: ShelfParchmentLook;
  bands: boolean;
}

/** 羊皮纸封面：书名按样式排，作者在底部；ribbon 时底边露出一截红丝带。 */
export interface ShelfParchmentCoverArgs {
  title: string;
  author: string;
  style: string;
  width: number;
  height: number;
  look: ShelfParchmentLook;
  fontFamily: string;
  ribbon: boolean;
}

/** 题签上竖排书名每格的高度（与书架原来的“书名签”一致）。 */
const SLIP_STEP: number = 11;

function spineFont(args: ShelfSpineTitleArgs): number {
  if (args.style === ShelfParchment.STYLE_LABEL) {
    return args.lying ? Math.max(9.5, Math.min(11.5, args.height * 0.4)) : Math.max(9.5, Math.min(12, args.width * 0.38));
  }
  return args.lying ? Math.max(10, Math.min(13, args.height * 0.46)) : Math.max(10, Math.min(14, args.width * 0.44));
}

/** 竖排：每格一个字，放不下的最后一格换成竖省略号。 */
function verticalText(title: string, room: number, step: number): string {
  const chars = Array.from(title);
  const count = Math.max(2, Math.floor(room / step));
  const shown = chars.length <= count ? chars : [...chars.slice(0, Math.max(1, count - 1)), '⋮'];
  return shown.join('\n');
}

function verticalRows(title: string, room: number, step: number): number {
  return Math.min(Math.max(2, Math.floor(room / step)), Array.from(title).length);
}

function titleShadows(args: ShelfSpineTitleArgs): ShadowOptions[] {
  if (args.style === ShelfParchment.STYLE_GILT || args.style === ShelfParchment.STYLE_LABEL) {
    return [{ radius: 0, color: '#8C000000', offsetX: 0, offsetY: 0.6 }];
  }
  if (!args.paper) {
    return [{ radius: 1.5, color: args.look.halo, offsetX: 0, offsetY: 0 },
      { radius: 4, color: args.look.halo, offsetX: 0, offsetY: 0 }];
  }
  return args.look.light ?
    [{ radius: 0, color: args.look.embossLight, offsetX: 0, offsetY: 0.8 },
      { radius: 0, color: args.look.embossDark, offsetX: 0, offsetY: -0.4 }] :
    [{ radius: 0, color: args.look.embossDark, offsetX: 0, offsetY: -0.6 },
      { radius: 0, color: args.look.embossLight, offsetX: 0, offsetY: 0.6 }];
}

function goldShader(angle: number): LinearGradientStyle {
  return new LinearGradientStyle({ angle: angle, colors: ShelfParchment.GOLD_STOPS });
}

/** 上下（平放时左右）各两道细线：一道暗线贴一道亮线。gold 时是金线。 */
@Builder
export function shelfSpineBands(width: number, height: number, lying: boolean, dark: string, light: string) {
  ForEach([0.045, 0.955], (at: number) => {
    ForEach([0, 3], (gap: number) => {
      Column()
        .width(lying ? 1 : width)
        .height(lying ? height : 1)
        .backgroundColor(dark)
        .position(lying ? { x: at < 0.5 ? width * at + gap : width * at - gap - 2, y: 0 } :
          { x: 0, y: at < 0.5 ? height * at + gap : height * at - gap - 2 })
        .hitTestBehavior(HitTestMode.None)
      Column()
        .width(lying ? 1 : width)
        .height(lying ? height : 1)
        .backgroundColor(light)
        .position(lying ? { x: at < 0.5 ? width * at + gap + 1 : width * at - gap - 1, y: 0 } :
          { x: 0, y: at < 0.5 ? height * at + gap + 1 : height * at - gap - 1 })
        .hitTestBehavior(HitTestMode.None)
    }, (gap: number) => `${gap}`)
  }, (at: number) => `${at}`)
}

@Builder
export function shelfSpineSurface(args: ShelfSpineSurfaceArgs) {
  Stack({ alignContent: Alignment.TopStart }) {
    Column()
      .width(args.width)
      .height(args.height)
      .backgroundColor(args.look.paper)
      .backgroundImage($r('app.media.shelf_paper_grain'), ImageRepeat.XY)
      .backgroundImageSize({ width: 96, height: 96 })
    // 圆脊：左右两侧暗、偏左一道高光；比包封面的书脊柔和，纸面不反光。
    Column()
      .width(args.width)
      .height(args.height)
      .linearGradient({ angle: args.lying ? 180 : 90, colors: [['#57000000', 0], ['#14000000', 0.07], ['#4DFFFFFF', 0.2],
        ['#12FFFFFF', 0.36], ['#00000000', 0.58], ['#1A000000', 0.84], ['#5C000000', 1]] })
    if (!args.lying) {
      Column()
        .width(args.width)
        .height(args.height * 0.12)
        .position({ x: 0, y: args.height * 0.88 })
        .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#2E000000', 1]] })
    }
    if (args.bands) {
      shelfSpineBands(args.width, args.height, args.lying, args.look.ruleDark, args.look.ruleLight)
    }
  }
  .width(args.width)
  .height(args.height)
  .hitTestBehavior(HitTestMode.None)
}

/** 书名：题签、素印、烫金、皮标。英文书名在立着的书脊上整行侧排。 */
@Builder
export function shelfSpineTitle(args: ShelfSpineTitleArgs) {
  if (args.style === ShelfParchment.STYLE_SLIP) {
    shelfSpineSlip(args)
  } else if (args.style === ShelfParchment.STYLE_LABEL) {
    shelfSpineLabel(args)
  } else if (args.style === ShelfParchment.STYLE_PRINT || args.style === ShelfParchment.STYLE_GILT) {
    shelfSpineInk(args)
  }
}

@Builder
function shelfSpineSlip(args: ShelfSpineTitleArgs) {
  if (args.lying) {
    Row() {
      Text(args.title)
        .fontSize(9.5)
        .fontWeight(FontWeight.Medium)
        .fontColor('#2A241C')
        .fontFamily(args.fontFamily)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .height(14)
    .constraintSize({ maxWidth: args.width * 0.66 })
    .padding({ left: 5, right: 5 })
    .position({ x: Math.round(args.width * 0.13), y: (args.height - 14) / 2 })
    .borderRadius(1)
    .linearGradient({ angle: 180, colors: [['#F9F4E7', 0], ['#EBE2CF', 1]] })
    .border({ width: 0.5, color: '#99503C23' })
    .shadow({ radius: 2.5, color: '#66000000', offsetY: 1 })
    .hitTestBehavior(HitTestMode.None)
  } else if (ShelfParchment.isLatinTitle(args.title)) {
    Row() {
      Text(args.title.toUpperCase())
        .fontSize(8.5)
        .fontWeight(FontWeight.Medium)
        .fontColor('#2A241C')
        .fontFamily(args.fontFamily)
        .letterSpacing(0.6)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(args.height * 0.7)
    .height(14)
    .padding({ left: 5, right: 5 })
    .justifyContent(FlexAlign.Center)
    .position({ x: (args.width - args.height * 0.7) / 2, y: args.height * 0.1 + args.height * 0.35 - 7 })
    .rotate({ angle: 90, centerX: '50%', centerY: '50%' })
    .borderRadius(1)
    .linearGradient({ angle: 180, colors: [['#F9F4E7', 0], ['#EBE2CF', 1]] })
    .border({ width: 0.5, color: '#99503C23' })
    .shadow({ radius: 2.5, color: '#66000000', offsetX: -1 })
    .hitTestBehavior(HitTestMode.None)
  } else {
    Column() {
      Column() {
        Text(verticalText(args.title, args.height * 0.72 - 9, SLIP_STEP))
          .fontSize(9.5)
          .lineHeight(SLIP_STEP)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2A241C')
          .fontFamily(args.fontFamily)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ top: 3, bottom: 3 })
      .border({ width: 0.5, color: '#6B82643C' })
      .alignItems(HorizontalAlign.Center)
    }
    .width(15)
    .padding(1.5)
    .position({ x: (args.width - 15) / 2, y: Math.round(args.height * 0.1) })
    .borderRadius(1)
    .linearGradient({ angle: 180, colors: [['#F9F4E7', 0], ['#EBE2CF', 1]] })
    .border({ width: 0.5, color: '#99503C23' })
    .shadow({ radius: 2.5, color: '#66000000', offsetY: 1 })
    .hitTestBehavior(HitTestMode.None)
  }
}

/** 素印与烫金：字直接印在书脊上。 */
@Builder
function shelfSpineInk(args: ShelfSpineTitleArgs) {
  if (args.style === ShelfParchment.STYLE_GILT && !args.plain) {
    shelfSpineBands(args.width, args.height, args.lying, ShelfParchment.GOLD_LINE, ShelfParchment.GOLD_LINE_LIGHT)
  }
  if (args.lying) {
    Text(args.title)
      .fontSize(spineFont(args))
      .fontWeight(FontWeight.Medium)
      .fontColor(args.look.ink)
      .fontFamily(args.fontFamily)
      .letterSpacing(1)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .constraintSize({ maxWidth: args.width * 0.7 })
      .shaderStyle(args.style === ShelfParchment.STYLE_GILT ? goldShader(180) : new ColorShaderStyle(args.look.ink))
      .textShadow(titleShadows(args))
      .position({ x: Math.round(args.width * 0.14), y: (args.height - spineFont(args) * 1.3) / 2 })
      .height(spineFont(args) * 1.3)
      .hitTestBehavior(HitTestMode.None)
  } else if (ShelfParchment.isLatinTitle(args.title)) {
    Text(args.title.toUpperCase())
      .fontSize(spineFont(args) * 0.86)
      .fontWeight(FontWeight.Medium)
      .fontColor(args.look.ink)
      .fontFamily(args.fontFamily)
      .letterSpacing(1)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .textAlign(TextAlign.Center)
      .shaderStyle(args.style === ShelfParchment.STYLE_GILT ? goldShader(180) : new ColorShaderStyle(args.look.ink))
      .textShadow(titleShadows(args))
      .width(args.height * 0.74)
      .height(spineFont(args) * 1.3)
      .position({ x: (args.width - args.height * 0.74) / 2, y: args.height * 0.12 + args.height * 0.37 - spineFont(args) * 0.65 })
      .rotate({ angle: 90, centerX: '50%', centerY: '50%' })
      .hitTestBehavior(HitTestMode.None)
  } else {
    Text(verticalText(args.title, args.height * 0.74, spineFont(args) + 2))
      .fontSize(spineFont(args))
      .lineHeight(spineFont(args) + 2)
      .fontWeight(FontWeight.Medium)
      .fontColor(args.look.ink)
      .fontFamily(args.fontFamily)
      .textAlign(TextAlign.Center)
      .shaderStyle(args.style === ShelfParchment.STYLE_GILT ? goldShader(90) : new ColorShaderStyle(args.look.ink))
      .textShadow(titleShadows(args))
      .width(args.width)
      .position({ x: 0, y: Math.round(args.height * 0.12) })
      .hitTestBehavior(HitTestMode.None)
  }
}

/** 皮标：书脊上部一块深色皮签，上下（平放时左右）各一道金线，金字。 */
@Builder
function shelfSpineLabel(args: ShelfSpineTitleArgs) {
  if (args.lying) {
    Row() {
      Text(args.title)
        .fontSize(spineFont(args))
        .fontWeight(FontWeight.Medium)
        .fontFamily(args.fontFamily)
        .letterSpacing(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .shaderStyle(goldShader(180))
        .textShadow(titleShadows(args))
    }
    .height(args.height - 3)
    .constraintSize({ maxWidth: args.width * 0.62 })
    .padding({ left: 7, right: 7 })
    .position({ x: Math.round(args.width * 0.12), y: 1.5 })
    .backgroundColor(args.look.leather)
    .linearGradient({ angle: 180, colors: [['#4D000000', 0], ['#1AFFFFFF', 0.22], ['#00000000', 0.5], ['#40000000', 1]] })
    .border({ width: { left: 1, right: 1 }, color: ShelfParchment.GOLD_LINE })
    .shadow({ radius: 2, color: '#73000000', offsetY: 1 })
    .hitTestBehavior(HitTestMode.None)
  } else if (ShelfParchment.isLatinTitle(args.title)) {
    Row() {
      Text(args.title.toUpperCase())
        .fontSize(spineFont(args) * 0.86)
        .fontWeight(FontWeight.Medium)
        .fontFamily(args.fontFamily)
        .letterSpacing(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .shaderStyle(goldShader(180))
        .textShadow(titleShadows(args))
    }
    .width(args.height * 0.64)
    .height(args.width - 3)
    .justifyContent(FlexAlign.Center)
    .position({ x: (args.width - args.height * 0.64) / 2, y: args.height * 0.11 + args.height * 0.32 - (args.width - 3) / 2 })
    .rotate({ angle: 90, centerX: '50%', centerY: '50%' })
    .backgroundColor(args.look.leather)
    .linearGradient({ angle: 0, colors: [['#73000000', 0], ['#1AFFFFFF', 0.22], ['#00000000', 0.5], ['#59000000', 1]] })
    .border({ width: { left: 1, right: 1 }, color: ShelfParchment.GOLD_LINE })
    .shadow({ radius: 2, color: '#73000000', offsetX: -1 })
    .hitTestBehavior(HitTestMode.None)
  } else {
    Column() {
      Text(verticalText(args.title, args.height * 0.62, spineFont(args) + 1.5))
        .fontSize(spineFont(args))
        .lineHeight(spineFont(args) + 1.5)
        .fontWeight(FontWeight.Medium)
        .fontFamily(args.fontFamily)
        .textAlign(TextAlign.Center)
        .shaderStyle(goldShader(90))
        .textShadow(titleShadows(args))
    }
    .width(args.width - 3)
    .height(verticalRows(args.title, args.height * 0.62, spineFont(args) + 1.5) * (spineFont(args) + 1.5) + 14)
    .justifyContent(FlexAlign.Center)
    .position({ x: 1.5, y: Math.round(args.height * 0.11) })
    .backgroundColor(args.look.leather)
    .linearGradient({ angle: 90, colors: [['#73000000', 0], ['#1AFFFFFF', 0.22], ['#00000000', 0.5], ['#59000000', 1]] })
    .border({ width: { top: 1, bottom: 1 }, color: ShelfParchment.GOLD_LINE })
    .shadow({ radius: 2, color: '#73000000', offsetY: 1 })
    .hitTestBehavior(HitTestMode.None)
  }
}

/** 封面书名字号（vp）：竖排时按字数缩，英文按字母数开方缩。 */
function coverTitleSize(args: ShelfParchmentCoverArgs, count: number): number {
  const unit = args.height / 100;
  if (ShelfParchment.isLatinTitle(args.title)) return Math.min(11, 70 / Math.sqrt(Math.max(1, count))) * unit;
  const label = args.style === ShelfParchment.STYLE_LABEL;
  return Math.min(label ? 10 : 12.5, (label ? 54 : 62) / (Math.max(1, count) * 1.28)) * unit;
}

function coverChars(title: string): string[] {
  const chars = Array.from(title);
  return chars.length <= 14 ? chars : [...chars.slice(0, 13), '⋮'];
}

@Builder
export function shelfParchmentCover(args: ShelfParchmentCoverArgs) {
  Stack({ alignContent: Alignment.TopStart }) {
    Column()
      .width(args.width)
      .height(args.height)
      .backgroundColor(args.look.paper)
      .backgroundImage($r('app.media.shelf_paper_grain'), ImageRepeat.XY)
      .backgroundImageSize({ width: 128, height: 128 })
    // 书脊与封面相接处的折痕，右沿一点暗。
    Column()
      .width(args.width)
      .height(args.height)
      .linearGradient({ angle: 90, colors: [['#38000000', 0], ['#0D000000', 0.04], ['#38FFFFFF', 0.065], ['#29000000', 0.075],
        ['#2EFFFFFF', 0.085], ['#00FFFFFF', 0.14], ['#00000000', 0.8], ['#1F000000', 1]] })
    if (args.style !== ShelfParchment.STYLE_SLIP) {
      Column() {
        Column()
          .width('100%')
          .height('100%')
          .border({ width: 0.5, color: args.style === ShelfParchment.STYLE_PRINT ? args.look.ruleDark : ShelfParchment.GOLD_LINE })
      }
      .width(args.width * 0.79)
      .height(args.height * 0.88)
      .padding(args.height * 0.012)
      .position({ x: args.width * 0.13, y: args.height * 0.06 })
      .border({ width: 0.9, color: args.style === ShelfParchment.STYLE_PRINT ? args.look.ruleDark : ShelfParchment.GOLD_LINE })
      .shadow({ radius: 0, color: args.style === ShelfParchment.STYLE_PRINT ? args.look.ruleLight : '#40000000', offsetY: 0.8 })
    }
    if (ShelfParchment.isLatinTitle(args.title)) {
      Text(args.title)
        .width(args.width * 0.66)
        .fontSize(coverTitleSize(args, args.title.length))
        .fontWeight(FontWeight.Medium)
        .fontFamily(args.fontFamily)
        .lineHeight(coverTitleSize(args, args.title.length) * 1.15)
        .letterSpacing(0.5)
        .textAlign(TextAlign.Center)
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .shaderStyle(args.style === ShelfParchment.STYLE_PRINT ? new ColorShaderStyle(args.look.ink) : goldShader(180))
        .textShadow(args.style === ShelfParchment.STYLE_PRINT ?
          [{ radius: 0, color: args.look.light ? args.look.embossLight : args.look.embossDark, offsetX: 0,
            offsetY: args.look.light ? 0.8 : -0.6 }] : [{ radius: 0, color: '#80000000', offsetX: 0, offsetY: 0.8 }])
        .position({ x: args.width * 0.22, y: args.height * 0.26 })
    } else if (args.style === ShelfParchment.STYLE_SLIP) {
      // 题签：贴在封面左上角的一张纸签，像线装书。
      Column() {
        Text(coverChars(args.title).join('\n'))
          .fontSize(coverTitleSize(args, coverChars(args.title).length) * 0.62)
          .lineHeight(coverTitleSize(args, coverChars(args.title).length) * 0.62 * 1.22)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2A241C')
          .fontFamily(args.fontFamily)
          .textAlign(TextAlign.Center)
      }
      .padding({ left: args.height * 0.024, right: args.height * 0.024, top: args.height * 0.04, bottom: args.height * 0.04 })
      .position({ x: args.width * 0.2, y: args.height * 0.09 })
      .linearGradient({ angle: 180, colors: [['#FAF5E8', 0], ['#ECE3CF', 1]] })
      .border({ width: 0.6, color: '#99503C23' })
      .shadow({ radius: 3, color: '#4D000000', offsetY: 1 })
    } else if (args.style === ShelfParchment.STYLE_LABEL) {
      Column() {
        Text(coverChars(args.title).join('\n'))
          .fontSize(coverTitleSize(args, coverChars(args.title).length))
          .lineHeight(coverTitleSize(args, coverChars(args.title).length) * 1.28)
          .fontWeight(FontWeight.Medium)
          .fontFamily(args.fontFamily)
          .textAlign(TextAlign.Center)
          .shaderStyle(goldShader(90))
          .textShadow([{ radius: 0, color: '#8C000000', offsetX: 0, offsetY: 0.8 }])
      }
      .padding({ left: args.height * 0.04, right: args.height * 0.04, top: args.height * 0.05, bottom: args.height * 0.05 })
      .position({ x: args.width * 0.55, y: args.height * 0.13 })
      .translate({ x: '-50%' })
      .backgroundColor(args.look.leather)
      .linearGradient({ angle: 90, colors: [['#59000000', 0], ['#1AFFFFFF', 0.3], ['#40000000', 1]] })
      .border({ width: 0.8, color: ShelfParchment.GOLD_LINE })
      .shadow({ radius: 3, color: '#73000000', offsetY: 1 })
    } else {
      if (args.style === ShelfParchment.STYLE_GILT) {
        Text('◆')
          .fontSize(args.height * 0.05)
          .fontColor('#C29A45')
          .position({ x: args.width * 0.55, y: args.height * 0.09 })
          .translate({ x: '-50%' })
      }
      Text(coverChars(args.title).join('\n'))
        .fontSize(coverTitleSize(args, coverChars(args.title).length))
        .lineHeight(coverTitleSize(args, coverChars(args.title).length) * 1.28)
        .fontWeight(FontWeight.Medium)
        .fontFamily(args.fontFamily)
        .textAlign(TextAlign.Center)
        .shaderStyle(args.style === ShelfParchment.STYLE_GILT ? goldShader(90) : new ColorShaderStyle(args.look.ink))
        .textShadow(args.style === ShelfParchment.STYLE_GILT ? [{ radius: 0, color: '#80000000', offsetX: 0, offsetY: 0.8 }] :
          (args.look.light ? [{ radius: 0, color: args.look.embossLight, offsetX: 0, offsetY: 0.8 },
            { radius: 0, color: args.look.embossDark, offsetX: 0, offsetY: -0.4 }] :
            [{ radius: 0, color: args.look.embossDark, offsetX: 0, offsetY: -0.6 }]))
        .position({ x: args.width * 0.55, y: args.height * 0.17 })
        .translate({ x: '-50%' })
      if (args.style === ShelfParchment.STYLE_GILT) {
        Text('◆')
          .fontSize(args.height * 0.05)
          .fontColor('#C29A45')
          .position({ x: args.width * 0.55, y: args.height * 0.2 +
            coverChars(args.title).length * coverTitleSize(args, coverChars(args.title).length) * 1.28 })
          .translate({ x: '-50%' })
      }
    }
    Text(args.author)
      .width(args.width * 0.7)
      .fontSize(args.height * 0.052)
      .fontWeight(FontWeight.Medium)
      .fontFamily(args.fontFamily)
      .fontColor(args.style === ShelfParchment.STYLE_PRINT || args.style === ShelfParchment.STYLE_SLIP ? args.look.ink :
        '#B88D3C')
      .opacity(args.style === ShelfParchment.STYLE_PRINT || args.style === ShelfParchment.STYLE_SLIP ? 0.78 : 1)
      .letterSpacing(1)
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .position({ x: args.width * 0.2, y: args.height * 0.84 })
    if (args.ribbon) {
      Column()
        .width(Math.max(3, args.width * 0.04))
        .height(args.height * 0.09)
        .position({ x: args.width * 0.7, y: args.height * 0.92 })
        .linearGradient({ angle: 90, colors: [['#7D1414', 0], ['#C8302A', 0.45], ['#8F1A17', 1]] })
        .shadow({ radius: 1.5, color: '#59000000', offsetX: 1 })
    }
  }
  .width(args.width)
  .height(args.height)
  .borderRadius({ topLeft: 1, bottomLeft: 1, topRight: 3, bottomRight: 3 })
  .clip(true)
}
