import { fileIo as fs } from '@kit.CoreFileKit';
import { fileUri } from '../platform/FileUri';
import { ThemeIds } from './ThemeModels';
import { ThemePackageShelfOrnament } from './share/ThemePackageFormat';

/** 一件内置摆件：图在 rawfile/shelf/theme_ornaments/<主题 ID>/<id>.webp，按 4px/vp 存。 */
class BuiltinOrnamentSpec {
  id: string;
  name: string;
  height: number;
  effect: string;
  dimInDark: boolean;

  constructor(id: string, name: string, height: number, effect: string, dimInDark: boolean) {
    this.id = id;
    this.name = name;
    this.height = height;
    this.effect = effect;
    this.dimInDark = dimInDark;
  }
}

/** 换了图就把版本加一，解到新目录，旧目录里的不再用。 */
const BUILTIN_ORNAMENT_VERSION: number = 1;

/**
 * 内置主题自带的书柜摆件（目前是两套超级会员专属主题）。和主题包的摆件走同一条路（ShelfThemeOrnaments 登记、
 * kind 是 p.<主题 ID>.<id>）：图从 rawfile 解到 filesDir 下当本机文件用，量比例、画图、“留一份到我的摆件”都不用另写。
 */
export class BuiltinShelfOrnaments {
  private static context: Context | null = null;
  private static cache: Map<string, ThemePackageShelfOrnament[]> = new Map<string, ThemePackageShelfOrnament[]>();

  /** 启动时给一次 context；之后才解得出图。 */
  static init(context: Context): void {
    BuiltinShelfOrnaments.context = context.getApplicationContext();
  }

  static has(themeId: string): boolean {
    return BuiltinShelfOrnaments.specs(themeId).length > 0;
  }

  static themeName(themeId: string): string {
    if (themeId === ThemeIds.OBSIDIAN_ARCHIVE) return '曜金藏书';
    if (themeId === ThemeIds.CELESTIAL_VAULT) return '星穹御藏';
    return '';
  }

  /** 这套内置主题的摆件，image 是本机 file:// 地址；没有、还没 init 或解不出图时为空。 */
  static of(themeId: string): ThemePackageShelfOrnament[] {
    const cached = BuiltinShelfOrnaments.cache.get(themeId);
    if (cached) return cached;
    const specs = BuiltinShelfOrnaments.specs(themeId);
    const context = BuiltinShelfOrnaments.context;
    if (specs.length === 0 || !context) return [];
    const dir = `${context.filesDir}/builtin_ornaments/v${BUILTIN_ORNAMENT_VERSION}/${themeId}`;
    const list: ThemePackageShelfOrnament[] = [];
    try {
      // 目录已在时 mkdirSync 会抛“文件已存在”，先看一眼。
      if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
      for (const spec of specs) {
        const path = `${dir}/${spec.id}.webp`;
        if (!fs.accessSync(path)) {
          BuiltinShelfOrnaments.extract(context, `shelf/theme_ornaments/${themeId}/${spec.id}.webp`, path);
        }
        const item = new ThemePackageShelfOrnament();
        item.id = spec.id;
        item.name = spec.name;
        item.image = fileUri.getUriFromPath(path);
        item.height = spec.height;
        item.effect = spec.effect;
        item.dimInDark = spec.dimInDark;
        list.push(item);
      }
    } catch (e) {
      console.warn(`[BuiltinShelfOrnaments] extract failed: ${JSON.stringify(e)}`);
      return [];
    }
    BuiltinShelfOrnaments.cache.set(themeId, list);
    return list;
  }

  /** 先写到临时名再改名，写到一半被杀也不会留下半张图。 */
  private static extract(context: Context, rawPath: string, path: string): void {
    const bytes = context.resourceManager.getRawFileContentSync(rawPath);
    const temp = `${path}.tmp`;
    const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(temp, path);
  }

  private static specs(themeId: string): BuiltinOrnamentSpec[] {
    if (themeId === ThemeIds.OBSIDIAN_ARCHIVE) {
      return [
        new BuiltinOrnamentSpec('lamp', '扇形台灯', 92, 'sway', false),
        new BuiltinOrnamentSpec('hourglass', '黑金沙漏', 78, 'hop', true),
        new BuiltinOrnamentSpec('inkwell', '墨水台', 76, 'sway', true),
        new BuiltinOrnamentSpec('clock', '阶梯座钟', 86, 'hop', true)
      ];
    }
    if (themeId === ThemeIds.CELESTIAL_VAULT) {
      return [
        new BuiltinOrnamentSpec('armillary', '浑天仪', 84, 'sway', true),
        new BuiltinOrnamentSpec('telescope', '望远镜', 90, 'sway', true),
        new BuiltinOrnamentSpec('starjar', '星砂瓶', 68, 'hop', false),
        new BuiltinOrnamentSpec('moonlamp', '新月夜灯', 80, 'sway', false)
      ];
    }
    return [];
  }
}
