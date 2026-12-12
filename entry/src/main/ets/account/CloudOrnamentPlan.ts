/**
 * 书柜摆件云同步的对账规则（纯计算，不碰文件和网络；CloudOrnamentSync 按结果去上传、下载、删除）。
 * 一件摆件一个云文件，按摆件 id 对上：
 * - 两边一样：记成已同步；
 * - 只有一边比上次同步时变了：变了的那边为准；两边都变了、或这台设备第一次对账：修改时间晚的为准，一样时以云端为准；
 * - 云端有、本机没有：上次对账时本机还有，是本机删了，删云端（留删除标记，其他设备跟着删）；否则是别的设备新加的，下载；
 * - 本机有、云端没有：别的设备删了（删除标记 REMOVED）且本机之后没改过就删本机的；用户只删了云端副本（DETACHED）
 *   且本机没改过就不再上传；其余上传；
 * - 同一件在云端有好几份（重新上传过）：留最新的，旧的删掉（DETACHED，不影响其他设备）。
 * 合并后超过 12 件也全部保留，“添加”在删到 12 件以下之前不可用（见 ShelfOrnamentSettings）。
 */

export interface OrnamentLocalEntry {
  id: string;
  hash: string;
  modifiedAt: number;
}

export interface OrnamentCloudEntry {
  fileId: string;
  id: string;
  hash: string;
  modifiedAt: number;
  /** 服务端创建时间：同一件有多份时留最新的。 */
  createdAt: number;
}

export interface OrnamentTombEntry {
  id: string;
  hash: string;
  reason: string;
  removedAt: number;
}

export interface OrnamentSyncedEntry {
  id: string;
  hash: string;
}

export interface OrnamentRemoval {
  fileId: string;
  id: string;
  reason: string;
}

export interface OrnamentPlan {
  /** 要上传的本机摆件 id。 */
  upload: string[];
  /** 要下载的云文件。 */
  download: OrnamentCloudEntry[];
  /** 要删掉的本机摆件 id（别的设备删了）。 */
  removeLocal: string[];
  /** 要删的云文件：本机删了的（REMOVED）和多出来的旧副本（DETACHED）。 */
  removeCloud: OrnamentRemoval[];
  /** 已经一致的：id → 指纹。下载、上传成功后由调用方再补记。 */
  synced: OrnamentSyncedEntry[];
}

function newerCloud(a: OrnamentCloudEntry, b: OrnamentCloudEntry): boolean {
  return a.createdAt !== b.createdAt ? a.createdAt > b.createdAt : a.fileId > b.fileId;
}

/**
 * local：本机摆件；cloud：云端已上传完的摆件文件；tombs：摆件的删除标记；
 * synced：上次对账时各件两边一致的指纹；refs：上次对账结束时本机有的摆件 id。
 */
export function planOrnamentSync(local: OrnamentLocalEntry[], cloud: OrnamentCloudEntry[], tombs: OrnamentTombEntry[],
  synced: OrnamentSyncedEntry[], refs: string[]): OrnamentPlan {
  const plan: OrnamentPlan = { upload: [], download: [], removeLocal: [], removeCloud: [], synced: [] };
  const known = new Map<string, string>();
  for (const entry of synced) known.set(entry.id, entry.hash);
  const latest = new Map<string, OrnamentCloudEntry>();
  for (const file of cloud) {
    if (!file.id) continue;
    const old = latest.get(file.id);
    if (!old) {
      latest.set(file.id, file);
    } else if (newerCloud(file, old)) {
      plan.removeCloud.push({ fileId: old.fileId, id: old.id, reason: 'DETACHED' });
      latest.set(file.id, file);
    } else {
      plan.removeCloud.push({ fileId: file.fileId, id: file.id, reason: 'DETACHED' });
    }
  }
  const mine = new Map<string, OrnamentLocalEntry>();
  for (const item of local) mine.set(item.id, item);
  const ids: string[] = local.map((item: OrnamentLocalEntry): string => item.id);
  latest.forEach((file: OrnamentCloudEntry, id: string): void => {
    if (!mine.has(id)) ids.push(id);
  });
  for (const id of ids) {
    const item = mine.get(id);
    const file = latest.get(id);
    const last = known.get(id);
    if (item && file) {
      if (item.hash === file.hash) {
        plan.synced.push({ id: id, hash: item.hash });
      } else if (last !== undefined && file.hash === last) {
        plan.upload.push(id);
      } else if (last !== undefined && item.hash === last) {
        plan.download.push(file);
      } else if (item.modifiedAt > file.modifiedAt) {
        plan.upload.push(id);
      } else {
        plan.download.push(file);
      }
      continue;
    }
    if (file) {
      if (refs.includes(id)) plan.removeCloud.push({ fileId: file.fileId, id: id, reason: 'REMOVED' });
      else plan.download.push(file);
      continue;
    }
    if (!item) continue;
    let tomb: OrnamentTombEntry | null = null;
    for (const entry of tombs) {
      if (entry.id === id && (!tomb || entry.removedAt > tomb.removedAt)) tomb = entry;
    }
    if (tomb && item.modifiedAt <= tomb.removedAt) {
      // 删除标记之后本机没再改过：别的设备删了就跟着删；只删了云端副本就留着本机的、不再上传。
      if (tomb.reason === 'REMOVED') plan.removeLocal.push(id);
      else if (last === item.hash || tomb.hash === item.hash) plan.synced.push({ id: id, hash: item.hash });
      else plan.upload.push(id);
      continue;
    }
    plan.upload.push(id);
  }
  return plan;
}
