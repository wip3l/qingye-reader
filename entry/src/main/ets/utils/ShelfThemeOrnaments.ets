import { InstalledThemePack, ThemePackRegistry } from '../theme/ThemePackRegistry';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ThemePackageShelfOrnament } from '../theme/share/ThemePackageFormat';
import { ImageFileSize } from './ImageFileSize';
import { ShelfCustomOrnament, ShelfOrnaments } from './ShelfOrnaments';
import { ShelfCustomOrnamentStore } from './ShelfCustomOrnamentStore';

/**
 * 当前主题包自带的书柜摆件：换主题、装卸主题包后调 sync，把这套主题的摆件登记进 ShelfOrnaments。
 * 摆不摆出来、摆在哪仍由书架设置里的摆件串、位置串决定（kind 是 p.<包 ID>.<包内 id>），
 * 不是当前主题的那些照样留在串里，只是不画；换回来按原来的位置摆回。
 */
export class ShelfThemeOrnaments {
  private static key: string = '';

  /** 当前主题（自定义方案按“书籍”来源）是主题包时返回它。 */
  static currentPack(): InstalledThemePack | null {
    const themeId = ThemeRuntime.shelfOrnamentThemeId();
    return ThemePackRegistry.isPackId(themeId) ? ThemePackRegistry.get(themeId) : null;
  }

  static sync(): void {
    const pack = ShelfThemeOrnaments.currentPack();
    const items = pack ? pack.shelfOrnaments : [];
    const key = pack ? `${pack.packageId}|` + items.map((item: ThemePackageShelfOrnament): string =>
      `${item.id}:${item.image}:${item.imageDark}:${item.height}:${item.effect}:${item.dimInDark}:${item.name}`).join(',') : '';
    if (key === ShelfThemeOrnaments.key) return;
    ShelfThemeOrnaments.key = key;
    const list: ShelfCustomOrnament[] = [];
    if (pack) {
      for (const item of items) {
        const aspect = ImageFileSize.aspect(item.image);
        // 图读不出来（素材坏了）就不摆，免得占着一个空位。
        if (!(aspect > 0.02 && aspect < 50)) continue;
        const ornament = new ShelfCustomOrnament();
        ornament.id = ShelfOrnaments.themeKind(pack.packageId, item.id);
        ornament.name = item.name || '主题摆件';
        ornament.uri = item.image;
        ornament.uriDark = item.imageDark;
        ornament.packageId = pack.packageId;
        ornament.aspect = aspect;
        ornament.height = item.height;
        ornament.effect = item.effect;
        ornament.dimInDark = item.dimInDark;
        ornament.source = 'theme';
        list.push(ornament);
      }
    }
    ShelfOrnaments.setThemeOrnaments(list);
    AppStorage.setOrCreate(ShelfCustomOrnamentStore.REVISION_KEY,
      (AppStorage.get<number>(ShelfCustomOrnamentStore.REVISION_KEY) ?? 0) + 1);
  }
}
