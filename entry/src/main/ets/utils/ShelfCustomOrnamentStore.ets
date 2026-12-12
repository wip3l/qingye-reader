import fs from '@ohos.file.fs';
import util from '@ohos.util';
import { Context } from '@kit.AbilityKit';
import { fileUri } from '../platform/FileUri';
import { ShelfCustomOrnament, ShelfOrnaments } from './ShelfOrnaments';
import { BookshelfDisplaySettingsStore } from './BookshelfDisplaySettingsStore';
import { CloudThemeChange } from '../account/CloudThemeChange';

class StoredCustomOrnament {
  id: string = '';
  name: string = '';
  file: string = '';
  aspect: number = 1;
  height: number = 66;
  effect: string = 'sway';
  dimInDark: boolean = true;
  source: string = 'image';
  createdAt: number = 0;
  updatedAt: number = 0;
}

class StoredCustomOrnamentList {
  version: number = 1;
  items: StoredCustomOrnament[] = [];
}

/**
 * 用户上传的书柜摆件名单：filesDir/shelf_ornaments/ornaments.json 加同目录下每件一张 PNG。
 * 整个目录进本地备份（AppDataBackupService.ASSET_DIRS）；终身超级会员另由 CloudOrnamentSync 一件一个文件云同步，
 * 本机加、改、删都通知它稍后对账。
 * 读进来后交给 ShelfOrnaments.setCustoms，并把 AppStorage 的 shelfCustomOrnamentRevision 加一，
 * 书柜、设置页、摆件本身都看这个修订号重画。
 */
export class ShelfCustomOrnamentStore {
  static readonly DIR_NAME: string = 'shelf_ornaments';
  static readonly REVISION_KEY: string = 'shelfCustomOrnamentRevision';
  private static readonly INDEX_FILE: string = 'ornaments.json';
  private static readonly EFFECTS: string[] = ['none', 'sway', 'hop'];
  private static readonly SOURCES: string[] = ['image', 'svg', 'cutout', 'theme'];
  /**
   * 名单最多读这么多件。自己添加最多 CUSTOM_MAX 件，但两台设备云同步合并后可能超过，那时全部保留、
   * 删到 CUSTOM_MAX 以下才能再加；这里只防名单文件被写坏后无限多。
   */
  static readonly HARD_MAX: number = ShelfOrnaments.CUSTOM_MAX * 4;
  private static loaded: boolean = false;
  /** 名单文件在但读不出来：这时云同步不能按“本机没有”去删云端的，见 ready()。 */
  private static broken: boolean = false;

  static dir(context: Context): string {
    return `${context.filesDir}/${ShelfCustomOrnamentStore.DIR_NAME}`;
  }

  /** 云同步对账前调用：名单读过了才算数；读不出来（文件坏了）返回 false，这一轮不同步摆件。 */
  static async ready(context: Context): Promise<boolean> {
    if (!ShelfCustomOrnamentStore.loaded) await ShelfCustomOrnamentStore.load(context);
    return !ShelfCustomOrnamentStore.broken;
  }

  static async load(context: Context): Promise<ShelfCustomOrnament[]> {
    const dir = ShelfCustomOrnamentStore.dir(context);
    const list: ShelfCustomOrnament[] = [];
    let broken = false;
    try {
      const path = `${dir}/${ShelfCustomOrnamentStore.INDEX_FILE}`;
      if (fs.accessSync(path)) {
        broken = true;
        const parsed = JSON.parse(fs.readTextSync(path)) as StoredCustomOrnamentList;
        const items: StoredCustomOrnament[] = Array.isArray(parsed?.items) ? parsed.items : [];
        for (const raw of items) {
          const item = ShelfCustomOrnamentStore.sanitize(raw);
          if (!item || list.some((other: ShelfCustomOrnament): boolean => other.id === item.id)) continue;
          const imagePath = `${dir}/${item.file}`;
          if (!fs.accessSync(imagePath)) continue;
          item.uri = fileUri.getUriFromPath(imagePath);
          list.push(item);
          if (list.length >= ShelfCustomOrnamentStore.HARD_MAX) break;
        }
        broken = false;
      }
    } catch (e) {
      console.warn('读取自定义摆件失败:', e);
    }
    ShelfCustomOrnamentStore.loaded = true;
    ShelfCustomOrnamentStore.broken = broken;
    ShelfCustomOrnamentStore.apply(list);
    return list;
  }

  /** 把一张准备好的 PNG（缓存目录里）收进名单，返回新的这件。 */
  static async add(context: Context, tempPng: string, draft: ShelfCustomOrnament): Promise<ShelfCustomOrnament> {
    const list = ShelfOrnaments.customs().slice();
    if (list.length >= ShelfOrnaments.CUSTOM_MAX) throw new Error(`最多 ${ShelfOrnaments.CUSTOM_MAX} 件`);
    const item = ShelfCustomOrnamentStore.copyItem(draft);
    item.id = ShelfCustomOrnamentStore.newId(list);
    item.createdAt = Date.now();
    item.updatedAt = item.createdAt;
    item.file = ShelfCustomOrnamentStore.storeImage(context, item.id, tempPng);
    item.uri = fileUri.getUriFromPath(`${ShelfCustomOrnamentStore.dir(context)}/${item.file}`);
    list.push(item);
    await ShelfCustomOrnamentStore.save(context, list);
    ShelfCustomOrnamentStore.apply(list);
    CloudThemeChange.notify();
    return item;
  }

  /**
   * 主题摆件留一份到“我的摆件”：复制浅色那张图，名字、大小、动效照旧。主题那件正摆在书柜上时，
   * 新的这件接着摆在原处、主题那件收起，换主题后书柜上还是它。
   */
  static async copyFromTheme(context: Context, themeKind: string): Promise<ShelfCustomOrnament> {
    const source = ShelfOrnaments.image(themeKind);
    if (!source || !ShelfOrnaments.isThemeId(themeKind)) throw new Error('这件摆件已经不在当前主题里了');
    const draft = ShelfCustomOrnamentStore.copyItem(source);
    draft.uriDark = '';
    draft.packageId = '';
    draft.source = 'theme';
    const item = await ShelfCustomOrnamentStore.add(context, new fileUri.FileUri(source.uri).path, draft);
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    if (ShelfOrnaments.shown(settings.bookcaseDecorPieces).includes(themeKind)) {
      settings.bookcaseDecorPieces = ShelfOrnaments.toggle(
        ShelfOrnaments.toggle(settings.bookcaseDecorPieces, themeKind, false), item.id, true);
      settings.bookcaseDecorPlaces = ShelfOrnaments.movePlace(settings.bookcaseDecorPlaces, themeKind, item.id);
      BookshelfDisplaySettingsStore.applyToStorage(settings);
      try {
        await BookshelfDisplaySettingsStore.save(context, settings);
      } catch (e) {
        console.warn('保存摆件设置失败:', e);
      }
    }
    return item;
  }

  /** 改名字、大小、效果；给了 tempPng 就连图一起换（换个文件名，免得图片缓存还显示旧图）。 */
  static async update(context: Context, changed: ShelfCustomOrnament, tempPng: string = ''): Promise<void> {
    const list = ShelfOrnaments.customs().slice();
    const index = list.findIndex((item: ShelfCustomOrnament): boolean => item.id === changed.id);
    if (index < 0) throw new Error('这件摆件已经删除了');
    const item = ShelfCustomOrnamentStore.copyItem(changed);
    item.id = list[index].id;
    item.createdAt = list[index].createdAt;
    item.updatedAt = Date.now();
    item.file = list[index].file;
    if (tempPng) {
      const previous = list[index].file;
      item.file = ShelfCustomOrnamentStore.storeImage(context, item.id, tempPng);
      ShelfCustomOrnamentStore.removeFile(context, previous);
    }
    item.uri = fileUri.getUriFromPath(`${ShelfCustomOrnamentStore.dir(context)}/${item.file}`);
    list[index] = item;
    await ShelfCustomOrnamentStore.save(context, list);
    ShelfCustomOrnamentStore.apply(list);
    CloudThemeChange.notify();
  }

  static async remove(context: Context, id: string, fromCloud: boolean = false): Promise<void> {
    const list = ShelfOrnaments.customs().slice();
    const found = list.find((item: ShelfCustomOrnament): boolean => item.id === id);
    if (!found) return;
    const next = list.filter((item: ShelfCustomOrnament): boolean => item.id !== id);
    await ShelfCustomOrnamentStore.save(context, next);
    ShelfCustomOrnamentStore.apply(next);
    ShelfCustomOrnamentStore.removeFile(context, found.file);
    if (!fromCloud) CloudThemeChange.notify();
  }

  /** 删掉这件，并把它从摆出的摆件和记下的位置里去掉。 */
  static async removeAndForget(context: Context, id: string, fromCloud: boolean = false): Promise<void> {
    await ShelfCustomOrnamentStore.remove(context, id, fromCloud);
    await ShelfCustomOrnamentStore.setShown(context, id, false);
  }

  /**
   * 云端下载来的一件：同 id 的换掉，没有就加上（不受 CUSTOM_MAX 限制，合并后多出来的照留）。
   * 修改时间沿用云端的，这样两边算出来的指纹一样，不会再传回去。摆不摆、摆在哪随书架设置的数据同步走，这里不动。
   */
  static async putFromCloud(context: Context, incoming: ShelfCustomOrnament, png: string): Promise<boolean> {
    const list = ShelfOrnaments.customs().slice();
    const index = list.findIndex((item: ShelfCustomOrnament): boolean => item.id === incoming.id);
    if (index < 0 && list.length >= ShelfCustomOrnamentStore.HARD_MAX) return false;
    const item = ShelfCustomOrnamentStore.copyItem(incoming);
    item.file = ShelfCustomOrnamentStore.storeImage(context, item.id, png);
    item.uri = fileUri.getUriFromPath(`${ShelfCustomOrnamentStore.dir(context)}/${item.file}`);
    const previous = index >= 0 ? list[index].file : '';
    if (index >= 0) list[index] = item;
    else list.push(item);
    await ShelfCustomOrnamentStore.save(context, list);
    ShelfCustomOrnamentStore.apply(list);
    if (previous && previous !== item.file) ShelfCustomOrnamentStore.removeFile(context, previous);
    return true;
  }

  /**
   * 从备份的 shelf_ornaments 目录恢复：按 id 合并，同 id 的以备份为准，本机多出来的照留（不受 CUSTOM_MAX 限制）。
   * 不能整目录覆盖：那样名单里只剩备份里的几件，本机多出来的从名单消失、图片留在目录里没人用；开着摆件云同步时，
   * 下一轮对账还会把它们当成“本机删了”删掉云端副本，别的设备跟着删。
   * 最后删掉恢复前就在目录里、或这次拷进来的、名单里没用到的图；恢复期间别处新存的图不碰。
   */
  static async restoreFromBackup(context: Context, backupDir: string): Promise<void> {
    if (!ShelfCustomOrnamentStore.loaded) await ShelfCustomOrnamentStore.load(context);
    const dir = ShelfCustomOrnamentStore.dir(context);
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    const candidates: string[] = fs.listFileSync(dir).filter((name: string): boolean => name.endsWith('.png'));
    const incoming: ShelfCustomOrnament[] = [];
    try {
      const path = `${backupDir}/${ShelfCustomOrnamentStore.INDEX_FILE}`;
      if (fs.accessSync(path)) {
        const parsed = JSON.parse(fs.readTextSync(path)) as StoredCustomOrnamentList;
        const items: StoredCustomOrnament[] = Array.isArray(parsed?.items) ? parsed.items : [];
        for (const raw of items) {
          const item = ShelfCustomOrnamentStore.sanitize(raw);
          if (!item || incoming.some((other: ShelfCustomOrnament): boolean => other.id === item.id)) continue;
          if (!fs.accessSync(`${backupDir}/${item.file}`)) continue;
          incoming.push(item);
        }
      }
    } catch (e) {
      console.warn('读取备份里的摆件名单失败:', e);
    }
    const list = ShelfOrnaments.customs().slice();
    let changed = false;
    for (const item of incoming) {
      const index = list.findIndex((other: ShelfCustomOrnament): boolean => other.id === item.id);
      if (index < 0 && list.length >= ShelfCustomOrnamentStore.HARD_MAX) continue;
      fs.copyFileSync(`${backupDir}/${item.file}`, `${dir}/${item.file}`);
      if (!candidates.includes(item.file)) candidates.push(item.file);
      item.uri = fileUri.getUriFromPath(`${dir}/${item.file}`);
      if (index >= 0) list[index] = item;
      else list.push(item);
      changed = true;
    }
    if (changed) {
      await ShelfCustomOrnamentStore.save(context, list);
      ShelfCustomOrnamentStore.apply(list);
      CloudThemeChange.notify();
    }
    for (const name of candidates) {
      if (!list.some((item: ShelfCustomOrnament): boolean => item.file === name)) {
        ShelfCustomOrnamentStore.removeFile(context, name);
      }
    }
  }

  /** 这件的图在本机的路径；没有时为空。 */
  static imagePath(context: Context, item: ShelfCustomOrnament): string {
    return item.file ? `${ShelfCustomOrnamentStore.dir(context)}/${item.file}` : '';
  }

  /** 修改时间：旧数据没记就用添加时间。 */
  static modifiedAt(item: ShelfCustomOrnament): number {
    return item.updatedAt > 0 ? item.updatedAt : item.createdAt;
  }

  /** 校验并规整云端摆件文件里的一件；不合规返回 null。 */
  static fromStored(raw: Object): ShelfCustomOrnament | null {
    const parsed = raw as StoredCustomOrnament;
    const draft = new StoredCustomOrnament();
    draft.id = parsed.id;
    draft.name = parsed.name;
    draft.file = 'cloud.png';
    draft.aspect = parsed.aspect;
    draft.height = parsed.height;
    draft.effect = parsed.effect;
    draft.dimInDark = parsed.dimInDark;
    draft.source = parsed.source;
    draft.createdAt = parsed.createdAt;
    draft.updatedAt = parsed.updatedAt;
    return ShelfCustomOrnamentStore.sanitize(draft);
  }

  /** 摆出或收起一件（新加的一件默认摆出）。 */
  static async setShown(context: Context, id: string, on: boolean): Promise<void> {
    const settings = BookshelfDisplaySettingsStore.fromStorage();
    settings.bookcaseDecorPieces = ShelfOrnaments.toggle(settings.bookcaseDecorPieces, id, on);
    if (!on) settings.bookcaseDecorPlaces = ShelfOrnaments.withoutPlace(settings.bookcaseDecorPlaces, id);
    BookshelfDisplaySettingsStore.applyToStorage(settings);
    try {
      await BookshelfDisplaySettingsStore.save(context, settings);
    } catch (e) {
      console.warn('保存摆件设置失败:', e);
    }
  }

  static copyItem(source: ShelfCustomOrnament): ShelfCustomOrnament {
    const item = new ShelfCustomOrnament();
    item.id = source.id;
    item.name = (source.name || '').trim().substring(0, 12);
    item.file = source.file;
    item.uri = source.uri;
    item.aspect = source.aspect;
    item.height = Math.round(Math.max(ShelfOrnaments.CUSTOM_MIN_HEIGHT,
      Math.min(ShelfOrnaments.CUSTOM_MAX_HEIGHT, source.height)));
    item.effect = ShelfCustomOrnamentStore.EFFECTS.includes(source.effect) ? source.effect : 'sway';
    item.dimInDark = source.dimInDark !== false;
    item.source = ShelfCustomOrnamentStore.SOURCES.includes(source.source) ? source.source : 'image';
    item.createdAt = source.createdAt;
    item.updatedAt = source.updatedAt;
    return item;
  }

  private static sanitize(raw: StoredCustomOrnament): ShelfCustomOrnament | null {
    if (!raw || !ShelfOrnaments.isCustomId(raw.id)) return null;
    if (typeof raw.file !== 'string' || !/^[0-9a-z_]+\.png$/.test(raw.file)) return null;
    const aspect = Number(raw.aspect);
    if (!(aspect > 0.02 && aspect < 50)) return null;
    const draft = new ShelfCustomOrnament();
    draft.id = raw.id;
    draft.name = typeof raw.name === 'string' ? raw.name : '';
    draft.file = raw.file;
    draft.aspect = aspect;
    draft.height = Number(raw.height) || 66;
    draft.effect = typeof raw.effect === 'string' ? raw.effect : 'sway';
    draft.dimInDark = raw.dimInDark !== false;
    draft.source = typeof raw.source === 'string' ? raw.source : 'image';
    draft.createdAt = Number(raw.createdAt) || 0;
    draft.updatedAt = Number(raw.updatedAt) || 0;
    return ShelfCustomOrnamentStore.copyItem(draft);
  }

  private static apply(list: ShelfCustomOrnament[]): void {
    ShelfOrnaments.setCustoms(list);
    AppStorage.setOrCreate(ShelfCustomOrnamentStore.REVISION_KEY,
      (AppStorage.get<number>(ShelfCustomOrnamentStore.REVISION_KEY) ?? 0) + 1);
  }

  private static async save(context: Context, list: ShelfCustomOrnament[]): Promise<void> {
    const dir = ShelfCustomOrnamentStore.dir(context);
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    const stored = new StoredCustomOrnamentList();
    stored.items = list.map((item: ShelfCustomOrnament): StoredCustomOrnament => {
      const row = new StoredCustomOrnament();
      row.id = item.id;
      row.name = item.name;
      row.file = item.file;
      row.aspect = Math.round(item.aspect * 10000) / 10000;
      row.height = item.height;
      row.effect = item.effect;
      row.dimInDark = item.dimInDark;
      row.source = item.source;
      row.createdAt = item.createdAt;
      row.updatedAt = item.updatedAt;
      return row;
    });
    // 先写临时文件再改名，写到一半退出也不会把名单弄坏。
    const target = `${dir}/${ShelfCustomOrnamentStore.INDEX_FILE}`;
    const temp = `${target}.tmp`;
    const bytes = new util.TextEncoder().encodeInto(JSON.stringify(stored));
    const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, bytes.buffer);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(temp, target);
  }

  private static storeImage(context: Context, id: string, tempPng: string): string {
    const dir = ShelfCustomOrnamentStore.dir(context);
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    const name = `${id}_${Date.now().toString(36)}.png`;
    fs.copyFileSync(tempPng, `${dir}/${name}`);
    return name;
  }

  private static removeFile(context: Context, name: string): void {
    if (!name) return;
    try {
      const path = `${ShelfCustomOrnamentStore.dir(context)}/${name}`;
      if (fs.accessSync(path)) fs.unlinkSync(path);
    } catch (e) {
      console.warn('删除摆件图片失败:', e);
    }
  }

  private static newId(list: ShelfCustomOrnament[]): string {
    for (;;) {
      const id = `u${Date.now().toString(36)}${Math.floor(Math.random() * 1296).toString(36)}`;
      if (!list.some((item: ShelfCustomOrnament): boolean => item.id === id)) return id;
    }
  }
}
