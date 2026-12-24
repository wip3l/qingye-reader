import { ThemeAssetRegistry } from '../../theme/ThemeAssetRegistry';
import { ThemeColorTokens } from '../../theme/ThemeModels';
import { HexColor } from '../../utils/HexColor';

/** 小样里的一块：cover 是封面（index 选第几张），其余是色块。坐标按 62×80 的整张小样算。 */
class MiniPart {
  kind: string;
  index: number;
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;

  constructor(kind: string, x: number, y: number, width: number, height: number, radius: number = 1.5,
    index: number = 0) {
    this.kind = kind;
    this.index = index;
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
    this.radius = radius;
  }
}

/** 列表布局：一行一本，封面大的（宽松）底下还有一条进度。 */
function listParts(count: number, step: number, coverWidth: number, coverHeight: number): MiniPart[] {
  const parts: MiniPart[] = [];
  const left = 11 + coverWidth;
  const progress = [0.5, 0.2, 0.8];
  for (let row = 0; row < count; row++) {
    const y = 8 + row * step;
    parts.push(new MiniPart('cover', 7, y, coverWidth, coverHeight, 2, row));
    parts.push(new MiniPart('strong', left, y + 1, 22, 3));
    parts.push(new MiniPart('faint', left, y + 6, 15, 2, 1));
    if (coverHeight <= 14) continue;
    parts.push(new MiniPart('soft', left, y + coverHeight - 4, 44 - coverWidth, 3));
    parts.push(new MiniPart('faint', left, y + coverHeight - 4, (44 - coverWidth) * progress[row % 3], 3));
  }
  return parts;
}

function tileParts(): MiniPart[] {
  const parts: MiniPart[] = [];
  for (let index = 0; index < 9; index++) {
    const x = 7 + (index % 3) * 17;
    const y = 6 + Math.floor(index / 3) * 24;
    parts.push(new MiniPart('cover', x, y, 14, 18, 2, index));
    parts.push(new MiniPart('faint', x, y + 19.5, 10, 2, 1));
  }
  return parts;
}

function bookcaseParts(): MiniPart[] {
  const parts: MiniPart[] = [];
  const widths = [[6, 5, 7, 5, 6, 5], [7, 5, 6, 6, 5]];
  const heights = [[24, 21, 26, 23, 20, 25], [25, 22, 26, 21, 24]];
  for (let row = 0; row < 2; row++) {
    const ledge = row === 0 ? 36 : 70;
    for (let index = 0; index < widths[row].length; index++) {
      parts.push(new MiniPart('cover', 8 + index * 7.4, ledge - heights[row][index], widths[row][index],
        heights[row][index], 0.8, index + row * 3));
    }
    parts.push(new MiniPart('ledge', 5, ledge, 52, 4, 1));
  }
  return parts;
}

function companionParts(): MiniPart[] {
  return [
    new MiniPart('cover', 7, 9, 18, 25, 2, 0),
    new MiniPart('strong', 29, 11, 22, 4),
    new MiniPart('faint', 29, 18, 14, 2, 1),
    new MiniPart('soft', 29, 27, 18, 6, 3),
    new MiniPart('soft', 7, 39, 48, 14, 3),
    new MiniPart('faint', 12, 47, 4, 3, 1),
    new MiniPart('faint', 18, 45, 4, 5, 1),
    new MiniPart('faint', 24, 46, 4, 4, 1),
    new MiniPart('strong', 30, 42, 4, 8, 1),
    new MiniPart('cover', 7, 58, 14, 19, 2, 1),
    new MiniPart('cover', 24, 58, 14, 19, 2, 2),
    new MiniPart('cover', 41, 58, 14, 19, 2, 3)
  ];
}

const COMPANION_PARTS: MiniPart[] = companionParts();
const TILE_PARTS: MiniPart[] = tileParts();
const BOOKCASE_PARTS: MiniPart[] = bookcaseParts();
const LOOSE_PARTS: MiniPart[] = listParts(3, 23, 13, 19);
const COMPACT_PARTS: MiniPart[] = listParts(5, 14, 8, 11);

/** 书架布局的小样：只画出版式的样子，封面和颜色取自传入的主题。 */
@Component
export struct ShelfLayoutMini {
  static readonly WIDTH: number = 62;
  static readonly HEIGHT: number = 80;
  static readonly RADIUS: number = 12;
  @Prop layout: string = 'companion';
  @Prop dark: boolean = false;
  @Prop colors: ThemeColorTokens = new ThemeColorTokens();
  @Prop coverAssetId: string = '';
  /** 整体缩放，窄屏一行放五个时缩小一点。 */
  @Prop ratio: number = 1;

  parts(): MiniPart[] {
    if (this.layout === 'tile') return TILE_PARTS;
    if (this.layout === 'bookcase') return BOOKCASE_PARTS;
    if (this.layout === 'loose') return LOOSE_PARTS;
    return this.layout === 'compact' ? COMPACT_PARTS : COMPANION_PARTS;
  }

  cover(index: number): ResourceStr {
    const covers = ThemeAssetRegistry.themeBookCovers(this.coverAssetId, this.dark);
    return covers.length > 0 ? covers[index % covers.length] : '';
  }

  fill(part: MiniPart): ResourceColor {
    if (part.kind === 'strong') return this.colors.accentColor;
    if (part.kind === 'soft') return this.colors.inputColor;
    if (part.kind === 'ledge') return this.dark ? '#5A5C64' : '#D9D2C6';
    // 没带封面的主题用深浅不一的强调色代替封面。
    return HexColor.withOpacity(this.colors.accentColor, part.kind === 'cover' ? 0.3 + (part.index % 3) * 0.18 : 0.28);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach(this.parts(), (part: MiniPart) => {
          if (part.kind === 'cover' && this.cover(part.index)) {
            Image(this.cover(part.index))
              .sourceSize({ width: 75, height: 110 })
              .width(part.width)
              .height(part.height)
              .objectFit(ImageFit.Cover)
              .borderRadius(part.radius)
              .position({ x: part.x, y: part.y })
              .draggable(false)
          } else {
            Row()
              .width(part.width)
              .height(part.height)
              .borderRadius(part.radius)
              .backgroundColor(this.fill(part))
              .position({ x: part.x, y: part.y })
          }
        }, (part: MiniPart, index: number) => `${this.layout}_${index}_${part.kind}`)
      }
      .width(ShelfLayoutMini.WIDTH)
      .height(ShelfLayoutMini.HEIGHT)
      .scale({ x: this.ratio, y: this.ratio, centerX: 0, centerY: 0 })
    }
    .width(ShelfLayoutMini.WIDTH * this.ratio)
    .height(ShelfLayoutMini.HEIGHT * this.ratio)
    .borderRadius(ShelfLayoutMini.RADIUS * this.ratio)
    .backgroundColor(this.colors.cardColor)
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }
}
