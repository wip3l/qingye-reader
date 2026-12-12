import { BuiltinShelfOrnaments } from '../theme/BuiltinShelfOrnaments';
import { ThemePackRegistry } from '../theme/ThemePackRegistry';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ThemePackageShelfOrnament } from '../theme/share/ThemePackageFormat';
import { ImageFileSize } from './ImageFileSize';
import { ShelfCustomOrnament, ShelfOrnaments } from './ShelfOrnaments';
import { ShelfCustomOrnamentStore } from './ShelfCustomOrnamentStore';

/** 当前主题带的那组摆件：主题包的，或内置主题（目前是两套超级会员专属主题）的。 */
export class ThemeOrnamentSource {
  themeId: string = '';
  name: string = '';
  items: ThemePackageShelfOrnament[] = [];
}

/**
 * 当前主题自带的书柜摆件：换主题、装卸主题包后调 sync，把这套主题的摆件登记进 ShelfOrnaments。
 * 摆不摆出来、摆在哪仍由书架设置里的摆件串、位置串决定（kind 是 p.<主题 ID>.<包内 id>），
 * 不是当前主题的那些照样留在串里，只是不画；换回来按原来的位置摆回。
 */
export class ShelfThemeOrnaments {
  private static key: string = '';

  /** 当前主题（自定义方案按“书籍”来源）带的摆件；没带时为 null。 */
  static current(): ThemeOrnamentSource | null {
    const themeId = ThemeRuntime.shelfOrnamentThemeId();
    const source = new ThemeOrnamentSource();
    source.themeId = themeId;
    if (ThemePackRegistry.isPackId(themeId)) {
      const pack = ThemePackRegistry.get(themeId);
      if (!pack) return null;
      source.name = pack.name;
      source.items = pack.shelfOrnaments;
    } else {
      source.name = BuiltinShelfOrnaments.themeName(themeId);
      source.items = BuiltinShelfOrnaments.of(themeId);
    }
    return source.items.length > 0 ? source : null;
  }

  static sync(): void {
    const source = ShelfThemeOrnaments.current();
    const items = source ? source.items : [];
    const key = source ? `${source.themeId}|` + items.map((item: ThemePackageShelfOrnament): string =>
      `${item.id}:${item.image}:${item.imageDark}:${item.height}:${item.effect}:${item.dimInDark}:${item.name}`).join(',') : '';
    if (key === ShelfThemeOrnaments.key) return;
    ShelfThemeOrnaments.key = key;
    const list: ShelfCustomOrnament[] = [];
    if (source) {
      for (const item of items) {
        const aspect = ImageFileSize.aspect(item.image);
        // 图读不出来（素材坏了）就不摆，免得占着一个空位。
        if (!(aspect > 0.02 && aspect < 50)) continue;
        const ornament = new ShelfCustomOrnament();
        ornament.id = ShelfOrnaments.themeKind(source.themeId, item.id);
        ornament.name = item.name || '主题摆件';
        ornament.uri = item.image;
        ornament.uriDark = item.imageDark;
        ornament.packageId = source.themeId;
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
