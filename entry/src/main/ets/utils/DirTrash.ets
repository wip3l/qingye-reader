import fs from '@ohos.file.fs';

/**
 * 删大目录（几百 MB 的语音/字幕模型）不卡主线程：先把目录原子改名挪到 parent 下的 `.trash_` 目录，
 * 原路径立刻空出来，可以马上重装同名模型；真正的递归删除放到后台的 fs.rmdir。
 *
 * 后台删除途中进程被杀会留下 `.trash_` 目录，下次在同一个 parent 下丢目录时顺手清掉。
 * 改名失败（极少见）时退回同步删除：调用方常常紧接着在原路径重建目录，后台删会把新内容一起删掉。
 */
export class DirTrash {
  private static readonly PREFIX: string = '.trash_';
  /** 本进程正在后台删的回收目录，清理残留时跳过，免得两个 rmdir 删同一棵树。 */
  private static readonly pending: Set<string> = new Set<string>();

  static discard(dir: string, parent: string, tag: string): void {
    if (!dir || !DirTrash.exists(dir)) return;
    const trash = parent ? `${parent}/${DirTrash.PREFIX}${Date.now()}_${Math.floor(Math.random() * 100000)}` : '';
    let moved = false;
    if (trash) {
      try {
        fs.renameSync(dir, trash);
        moved = true;
      } catch (error) {
        console.warn(`[${tag}] move dir to trash failed, removing in place:`, error);
      }
    }
    if (!moved) {
      try {
        fs.rmdirSync(dir);
      } catch (error) {
        console.warn(`[${tag}] remove dir failed:`, dir, error);
      }
      return;
    }
    DirTrash.removeLater(trash, tag);
    DirTrash.sweep(parent, trash, tag);
  }

  private static sweep(parent: string, keep: string, tag: string): void {
    let names: string[] = [];
    try {
      names = fs.listFileSync(parent);
    } catch (_) {
      return;
    }
    for (const name of names) {
      const path = `${parent}/${name}`;
      if (name.startsWith(DirTrash.PREFIX) && path !== keep && !DirTrash.pending.has(path)) {
        DirTrash.removeLater(path, tag);
      }
    }
  }

  private static removeLater(path: string, tag: string): void {
    DirTrash.pending.add(path);
    fs.rmdir(path).catch((error: Error): void => {
      console.warn(`[${tag}] remove dir failed:`, path, error.message);
    }).finally((): void => {
      DirTrash.pending.delete(path);
    });
  }

  private static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (_) {
      return false;
    }
  }
}
