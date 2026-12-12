import { Context } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import zlib from '@ohos.zlib';
import hash from '@ohos.file.hash';
import preferences from '@ohos.data.preferences';
import { util } from '@kit.ArkTS';
import cryptoFramework from '@ohos.security.cryptoFramework';
import { AccountSessionStore } from './AccountSessionStore';
import { CloudSyncIssueStore } from './CloudSyncIssueStore';
import { CloudFileClient } from './CloudFileClient';
import { CloudFileItem, CloudFileMeta, CloudTombstone, CloudUploadJob } from './CloudFileModels';
import {
  OrnamentCloudEntry,
  OrnamentLocalEntry,
  OrnamentPlan,
  OrnamentSyncedEntry,
  OrnamentTombEntry,
  planOrnamentSync
} from './CloudOrnamentPlan';
import { ShelfCustomOrnament, ShelfOrnaments } from '../utils/ShelfOrnaments';
import { ShelfCustomOrnamentStore } from '../utils/ShelfCustomOrnamentStore';

/** 每个账号一份：各件上次两边一致时的指纹，以及上次对账结束时本机有哪几件。 */
class OrnamentSyncState {
  synced: OrnamentSyncedEntry[] = [];
  refs: string[] = [];
}

/** 云端摆件文件里的 ornament.json：一件摆件的设置，图是同目录的 image.png。 */
class OrnamentFileRecord {
  id: string = '';
  name: string = '';
  aspect: number = 1;
  height: number = 66;
  effect: string = 'sway';
  dimInDark: boolean = true;
  source: string = 'image';
  createdAt: number = 0;
  updatedAt: number = 0;
}

/**
 * 终身超级会员的“我的摆件”云同步，搭在 CloudAutoSync 的云文件对账上（开关是数据同步页的“书柜摆件”）：
 * 一件摆件打成一个小 ZIP（ornament.json + image.png），meta 里带 ornamentId、内容指纹 contentHash 和修改时间 modifiedAt。
 * 对账规则在 CloudOrnamentPlan（有 Node 检查）。摆不摆、摆在哪仍随书架设置的数据同步走；
 * 内置主题和主题包自带的摆件不在这里（图在安装包或主题包里）。
 */
export class CloudOrnamentSync {
  static readonly KIND: string = 'ORNAMENT';
  private static readonly STORE: string = 'cloud_auto_sync';
  /** 图的指纹按文件名缓存：换图时文件名会变。 */
  private static imageHashes: Map<string, string> = new Map<string, string>();

  /**
   * 对账一轮。files / tombstones 是本轮读到的云端列表，要上传的放进 uploads（由 CloudAutoSync 统一上传），
   * 下载和删除在这里直接做。
   */
  static async sync(context: Context, userId: string, files: CloudFileItem[], tombstones: CloudTombstone[],
    uploads: CloudUploadJob[]): Promise<void> {
    // 名单还没读或读坏了：按“本机没有”算会把云端的删掉，这一轮先不动。
    if (!await ShelfCustomOrnamentStore.ready(context)) return;
    const state = await CloudOrnamentSync.loadState(context, userId);
    const items = ShelfOrnaments.customs().slice();
    const hashes = new Map<string, string>();
    const local: OrnamentLocalEntry[] = [];
    for (const item of items) {
      const value = await CloudOrnamentSync.itemHash(context, item);
      if (!value) continue;
      hashes.set(item.id, value);
      local.push({ id: item.id, hash: value, modifiedAt: ShelfCustomOrnamentStore.modifiedAt(item) });
    }
    const cloud: OrnamentCloudEntry[] = [];
    for (const file of files) {
      if (file.kind !== CloudOrnamentSync.KIND || !file.meta?.ornamentId) continue;
      cloud.push({ fileId: file.id, id: file.meta.ornamentId, hash: file.meta.contentHash || '',
        modifiedAt: Number(file.meta.modifiedAt) || 0, createdAt: file.createdAt });
    }
    const tombs: OrnamentTombEntry[] = [];
    for (const tomb of tombstones) {
      if (tomb.kind !== CloudOrnamentSync.KIND || !tomb.meta?.ornamentId) continue;
      tombs.push({ id: tomb.meta.ornamentId, hash: tomb.meta.contentHash || '', reason: tomb.reason,
        removedAt: tomb.removedAt });
    }
    const plan: OrnamentPlan = planOrnamentSync(local, cloud, tombs, state.synced, state.refs);
    const synced = new Map<string, string>();
    for (const entry of plan.synced) synced.set(entry.id, entry.hash);
    const retry: string[] = [];
    for (const removal of plan.removeCloud) {
      if (AccountSessionStore.account().userId !== userId) return;
      try {
        await CloudFileClient.remove(removal.fileId, removal.reason);
      } catch (e) {
        console.warn('[CloudOrnamentSync] remove cloud copy failed:', (e as Error).message);
        // 本机删了的那件删不掉：下次还按“本机删了”处理。
        if (removal.reason === 'REMOVED') retry.push(removal.id);
      }
    }
    for (const id of plan.removeLocal) {
      try {
        await ShelfCustomOrnamentStore.removeAndForget(context, id, true);
      } catch (e) {
        console.warn('[CloudOrnamentSync] remove local failed:', id, (e as Error).message);
      }
    }
    let downloadBlocked = false;
    for (const entry of plan.download) {
      if (downloadBlocked || AccountSessionStore.account().userId !== userId) break;
      const file = files.find((item: CloudFileItem): boolean => item.id === entry.fileId);
      if (!file) continue;
      try {
        if (await CloudOrnamentSync.applyFile(context, entry, file)) synced.set(entry.id, entry.hash);
      } catch (e) {
        const message = (e as Error).message || '下载失败';
        console.warn('[CloudOrnamentSync] download failed:', entry.id, message);
        if (message.includes('下载额度')) downloadBlocked = true;
        CloudOrnamentSync.recordIssue(context, userId, `ornament-download:${entry.id}`, '书柜摆件未能下载', message);
      }
    }
    for (const id of plan.upload) {
      const item = items.find((entry: ShelfCustomOrnament): boolean => entry.id === id);
      const value = hashes.get(id) || '';
      if (!item || !value) continue;
      const job = await CloudOrnamentSync.uploadJob(context, item, value);
      if (job) uploads.push(job);
    }
    state.synced = [];
    synced.forEach((value: string, key: string): void => {
      state.synced.push({ id: key, hash: value });
    });
    // 只记还在的几件：下载进来的也算，之后本机删了才会删云端。
    state.refs = ShelfOrnaments.customs().map((item: ShelfCustomOrnament): string => item.id).concat(retry);
    await CloudOrnamentSync.saveState(context, userId, state);
  }

  /** 上传成功的记成已同步，免得下一轮之前本机再改时被当作两边都改了。 */
  static async recordUploaded(context: Context, userId: string, jobKeys: string[]): Promise<void> {
    const prefix = `${CloudOrnamentSync.KIND}:`;
    const done = jobKeys.filter((key: string): boolean => key.startsWith(prefix));
    if (done.length === 0) return;
    const state = await CloudOrnamentSync.loadState(context, userId);
    for (const jobKey of done) {
      const body = jobKey.substring(prefix.length);
      const split = body.lastIndexOf(':');
      if (split <= 0) continue;
      const id = body.substring(0, split);
      const value = body.substring(split + 1);
      const existing = state.synced.find((entry: OrnamentSyncedEntry): boolean => entry.id === id);
      if (existing) existing.hash = value;
      else state.synced.push({ id: id, hash: value });
    }
    await CloudOrnamentSync.saveState(context, userId, state);
  }

  /** 删掉本轮打包的临时文件（上传前已复制进传输目录）。 */
  static cleanupStaging(context: Context): void {
    CloudOrnamentSync.removeDir(`${context.tempDir}/cloud_ornament_upload`);
  }

  /** 一件的指纹：设置（不含修改时间）加图的内容；图没了返回空。 */
  private static async itemHash(context: Context, item: ShelfCustomOrnament): Promise<string> {
    const path = ShelfCustomOrnamentStore.imagePath(context, item);
    if (!path || !fs.accessSync(path)) return '';
    let image = CloudOrnamentSync.imageHashes.get(item.file) || '';
    if (!image) {
      image = (await hash.hash(path, 'sha256')).toLowerCase();
      CloudOrnamentSync.imageHashes.set(item.file, image);
    }
    const record = CloudOrnamentSync.record(item);
    return CloudOrnamentSync.sha256Text([record.id, record.name, `${record.aspect}`, `${record.height}`, record.effect,
      record.dimInDark ? '1' : '0', record.source, `${record.createdAt}`, image].join('\n'));
  }

  private static record(item: ShelfCustomOrnament): OrnamentFileRecord {
    const record = new OrnamentFileRecord();
    record.id = item.id;
    record.name = item.name;
    record.aspect = Math.round(item.aspect * 10000) / 10000;
    record.height = item.height;
    record.effect = item.effect;
    record.dimInDark = item.dimInDark;
    record.source = item.source;
    record.createdAt = item.createdAt;
    record.updatedAt = ShelfCustomOrnamentStore.modifiedAt(item);
    return record;
  }

  private static async uploadJob(context: Context, item: ShelfCustomOrnament, value: string): Promise<CloudUploadJob | null> {
    try {
      const work = await CloudOrnamentSync.freshDir(`${context.tempDir}/cloud_ornament_upload/${item.id}`);
      const root = `${work}/ornament`;
      fs.mkdirSync(root, true);
      await fs.copyFile(ShelfCustomOrnamentStore.imagePath(context, item), `${root}/image.png`);
      CloudOrnamentSync.writeText(`${root}/ornament.json`, JSON.stringify(CloudOrnamentSync.record(item)));
      const zip = `${work}/ornament.zip`;
      await zlib.compressFile(root, zip, { level: zlib.CompressLevel.COMPRESS_LEVEL_NO_COMPRESSION });
      const job = new CloudUploadJob();
      job.path = zip;
      job.kind = CloudOrnamentSync.KIND;
      job.name = `ornament-${item.id}.zip`;
      const meta = new CloudFileMeta();
      meta.ornamentId = item.id;
      meta.contentHash = value;
      meta.modifiedAt = `${ShelfCustomOrnamentStore.modifiedAt(item)}`;
      job.meta = meta;
      job.key = `${CloudOrnamentSync.KIND}:${item.id}:${value}`;
      job.label = item.name || '摆件';
      return job;
    } catch (e) {
      console.warn('[CloudOrnamentSync] pack failed:', item.id, (e as Error).message);
      return null;
    }
  }

  /** 下载一件并放进名单；内容和标识对不上时抛错。名单已到上限放不下时返回 false。 */
  private static async applyFile(context: Context, entry: OrnamentCloudEntry, file: CloudFileItem): Promise<boolean> {
    const work = await CloudOrnamentSync.freshDir(`${context.tempDir}/cloud_ornament_download/${entry.id}`);
    try {
      const downloaded = await CloudFileClient.download(context, file, () => {});
      const zip = `${work}/download.zip`;
      try {
        await fs.copyFile(downloaded, zip);
      } finally {
        try { fs.unlinkSync(downloaded); } catch (e) { /* the transfer copy is only a cache */ }
      }
      const out = `${work}/out`;
      fs.mkdirSync(out, true);
      await zlib.decompressFile(zip, out);
      const root = CloudOrnamentSync.findRoot(out);
      const raw = JSON.parse(fs.readTextSync(`${root}/ornament.json`)) as Object;
      const item = ShelfCustomOrnamentStore.fromStored(raw);
      if (!item || item.id !== entry.id) throw new Error('云端摆件文件与摆件不符');
      // 修改时间以云端记的为准，两边的指纹和时间才对得上。
      item.updatedAt = entry.modifiedAt || item.updatedAt;
      return await ShelfCustomOrnamentStore.putFromCloud(context, item, `${root}/image.png`);
    } finally {
      await CloudOrnamentSync.removeDirAsync(work);
    }
  }

  /** 系统压缩接口可能多包一层目录。 */
  private static findRoot(out: string): string {
    if (CloudOrnamentSync.exists(`${out}/ornament.json`) && CloudOrnamentSync.exists(`${out}/image.png`)) return out;
    for (const name of fs.listFileSync(out)) {
      const dir = `${out}/${name}`;
      if (CloudOrnamentSync.exists(`${dir}/ornament.json`) && CloudOrnamentSync.exists(`${dir}/image.png`)) return dir;
    }
    throw new Error('云端摆件文件不完整');
  }

  private static recordIssue(context: Context, userId: string, key: string, title: string, message: string): void {
    CloudSyncIssueStore.record(context, userId,
      [CloudSyncIssueStore.create(CloudSyncIssueStore.KIND_FILE, key, title, message)]).catch((error: Error) => {
      console.warn('[CloudOrnamentSync] record issue failed:', error.message);
    });
  }

  private static async loadState(context: Context, userId: string): Promise<OrnamentSyncState> {
    const store = await preferences.getPreferences(context, CloudOrnamentSync.STORE);
    const raw = await store.get(`ornament_state:${userId}`, '') as string;
    const state = new OrnamentSyncState();
    if (!raw) return state;
    try {
      const parsed = JSON.parse(raw) as OrnamentSyncState;
      state.synced = Array.isArray(parsed.synced) ? parsed.synced : [];
      state.refs = Array.isArray(parsed.refs) ? parsed.refs : [];
    } catch (e) {
      // A damaged record only costs one round where the later edit wins.
    }
    return state;
  }

  private static async saveState(context: Context, userId: string, state: OrnamentSyncState): Promise<void> {
    const store = await preferences.getPreferences(context, CloudOrnamentSync.STORE);
    await store.put(`ornament_state:${userId}`, JSON.stringify(state));
    await store.flush();
  }

  private static sha256Text(text: string): string {
    const md = cryptoFramework.createMd('SHA256');
    md.updateSync({ data: new util.TextEncoder().encodeInto(text) });
    let result = '';
    for (const byte of md.digestSync().data) result += byte.toString(16).padStart(2, '0');
    return result;
  }

  private static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  private static async freshDir(path: string): Promise<string> {
    await CloudOrnamentSync.removeDirAsync(path);
    fs.mkdirSync(path, true);
    return path;
  }

  private static async removeDirAsync(path: string): Promise<void> {
    try {
      if (path && fs.accessSync(path)) await fs.rmdir(path);
    } catch (e) {
      console.warn('[CloudOrnamentSync] remove dir failed:', (e as Error).message);
    }
  }

  private static removeDir(path: string): void {
    try {
      if (!path || !fs.accessSync(path)) return;
      const trash = `${path}.trash_${Date.now()}_${Math.floor(Math.random() * 100000)}`;
      fs.renameSync(path, trash);
      fs.rmdir(trash).catch((e: Error): void => {
        console.warn('[CloudOrnamentSync] remove dir failed:', e.message);
      });
    } catch (e) {
      console.warn('[CloudOrnamentSync] remove dir failed:', (e as Error).message);
    }
  }

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
  }
}
