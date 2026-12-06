const COVER_PLAIN_FILTER: number[] = [
  1, 0, 0, 0, 0,
  0, 1, 0, 0, 0,
  0, 0, 1, 0, 0,
  0, 0, 0, 1, 0
];
const coverDimFilters: Map<number, number[]> = new Map<number, number[]>();

/**
 * 书架设置 › 封面 › 深色模式调暗封面。开启后深色模式下把封面图压暗；
 * 只压图片，角标、标记和文字不受影响。主题自带的书籍封面（带书框）是为深色模式单独设计的，不调暗。
 * 开关和程度随封面图集设置一起存在 CoverGalleryStore 里。
 *
 * 封面图用颜色滤镜压暗（filter），不在上面盖黑色半透明层：透明底的 PNG 封面盖一层会在镂空处露出一块
 * 深色矩形。没有图、只画首字色块的占位封面是不透明的，仍然盖一层（opacity）。
 */
export class CoverDimSettings {
  static readonly KEY_ENABLED: string = 'bookshelfDarkCoverDim';
  static readonly KEY_LEVEL: string = 'bookshelfDarkCoverDimLevel';
  /** 可选程度（遮罩不透明度百分比），依次为轻、中、强。 */
  static readonly LEVELS: number[] = [15, 20, 30];
  static readonly LEVEL_NAMES: string[] = ['轻', '中', '强'];
  static readonly DEFAULT_LEVEL: number = 20;

  static normalizeLevel(level: number): number {
    return CoverDimSettings.LEVELS.includes(level) ? level : CoverDimSettings.DEFAULT_LEVEL;
  }

  /** 遮罩不透明度；不需要调暗时为 0，调用方据此不建遮罩节点。 */
  static opacity(darkMode: boolean, enabled: boolean, level: number): number {
    if (!darkMode || !enabled) return 0;
    return CoverDimSettings.normalizeLevel(level) / 100;
  }

  /** 给封面 Image 的 colorFilter：颜色乘以 (1 - opacity)，透明度不变；opacity 为 0 时是原样。 */
  static filter(opacity: number): number[] {
    if (!(opacity > 0)) return COVER_PLAIN_FILTER;
    const key = Math.round(Math.min(1, opacity) * 100);
    let matrix = coverDimFilters.get(key);
    if (!matrix) {
      const keep = 1 - key / 100;
      matrix = [
        keep, 0, 0, 0, 0,
        0, keep, 0, 0, 0,
        0, 0, keep, 0, 0,
        0, 0, 0, 1, 0
      ];
      coverDimFilters.set(key, matrix);
    }
    return matrix;
  }
}
