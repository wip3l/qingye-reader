import { ReadWorkMergeGroup, ReadWorkMergeMember } from './ReadStatsSummary';

/** 一部作品归在哪一组：main 是那一组排行里显示的作品。 */
export class ReadWorkMergeLink {
  work: string = '';
  name: string = '';
  author: string = '';
  main: string = '';
}

/**
 * 云同步里的一项：kind 为 member 时是一部作品的归属，为 ignore 时是点过“不是同一本”的书名。
 * 按作品逐项同步，两台设备分别合并、拆开不同的作品时互不覆盖。
 */
export class ReadWorkMergeSyncPayload {
  kind: string = '';
  work: string = '';
  name: string = '';
  author: string = '';
  main: string = '';
  title: string = '';
}

export class ReadWorkMergeSyncItem {
  key: string = '';
  label: string = '';
  payload: ReadWorkMergeSyncPayload = new ReadWorkMergeSyncPayload();
}

export class ReadWorkMergeState {
  groups: ReadWorkMergeGroup[] = [];
  /** 从云端收到、但所在组还凑不成（主作品没到或只剩一部）的作品，等同一轮后面的数据到齐。 */
  orphans: ReadWorkMergeLink[] = [];
}

export class ReadWorkMergeSync {
  static readonly KIND_MEMBER: string = 'member';
  static readonly KIND_IGNORE: string = 'ignore';

  static memberKey(work: string): string {
    return `work\n${work}`;
  }

  static ignoreKey(title: string): string {
    return `ignore\n${title}`;
  }

  /** 组里的作品优先；游离项只补组里没有的。 */
  static links(state: ReadWorkMergeState): Map<string, ReadWorkMergeLink> {
    const result = new Map<string, ReadWorkMergeLink>();
    state.groups.forEach((group: ReadWorkMergeGroup): void => {
      group.members.forEach((member: ReadWorkMergeMember): void => {
        if (!member.work || result.has(member.work)) return;
        const link = new ReadWorkMergeLink();
        link.work = member.work;
        link.name = member.name;
        link.author = member.author;
        link.main = group.main;
        result.set(member.work, link);
      });
    });
    state.orphans.forEach((orphan: ReadWorkMergeLink): void => {
      if (!orphan.work || !orphan.main || result.has(orphan.work)) return;
      result.set(orphan.work, ReadWorkMergeSync.copyLink(orphan));
    });
    return result;
  }

  /**
   * 按 main 重新分组。main 指向的作品自己又归在别组时顺着找到底（两台设备一边改主作品、一边并进新作品时会这样）。
   * 主作品在场且至少两部的才成组，其余原样留作游离项。preferred 是刚收到的那一项的 main：
   * 别的设备改了主作品时各项陆续到达，新旧指向会互相成环，这时以刚收到的为准。
   */
  static regroup(links: Map<string, ReadWorkMergeLink>, preferred: string = ''): ReadWorkMergeState {
    const buckets = new Map<string, ReadWorkMergeLink[]>();
    links.forEach((link: ReadWorkMergeLink): void => {
      const root = ReadWorkMergeSync.rootOf(links, link.main, preferred);
      const bucket = buckets.get(root) || [];
      bucket.push(link);
      buckets.set(root, bucket);
    });
    const result = new ReadWorkMergeState();
    buckets.forEach((bucket: ReadWorkMergeLink[], root: string): void => {
      if (bucket.length < 2 || !links.has(root)) {
        bucket.forEach((link: ReadWorkMergeLink): void => {
          result.orphans.push(ReadWorkMergeSync.copyLink(link));
        });
        return;
      }
      const group = new ReadWorkMergeGroup();
      group.main = root;
      bucket.forEach((link: ReadWorkMergeLink): void => {
        const member = new ReadWorkMergeMember();
        member.work = link.work;
        member.name = link.name;
        member.author = link.author;
        group.members.push(member);
      });
      result.groups.push(group);
    });
    return result;
  }

  static toItems(state: ReadWorkMergeState, ignoredTitles: string[]): ReadWorkMergeSyncItem[] {
    const result: ReadWorkMergeSyncItem[] = [];
    ReadWorkMergeSync.links(state).forEach((link: ReadWorkMergeLink): void => {
      const item = new ReadWorkMergeSyncItem();
      item.key = ReadWorkMergeSync.memberKey(link.work);
      item.label = link.name;
      item.payload.kind = ReadWorkMergeSync.KIND_MEMBER;
      item.payload.work = link.work;
      item.payload.name = link.name;
      item.payload.author = link.author;
      item.payload.main = link.main;
      result.push(item);
    });
    const seen = new Set<string>();
    ignoredTitles.forEach((title: string): void => {
      if (!title || seen.has(title)) return;
      seen.add(title);
      const item = new ReadWorkMergeSyncItem();
      item.key = ReadWorkMergeSync.ignoreKey(title);
      item.label = title;
      item.payload.kind = ReadWorkMergeSync.KIND_IGNORE;
      item.payload.title = title;
      result.push(item);
    });
    return result;
  }

  /** 收到的一项；格式不对返回 null。 */
  static parse(raw: Object | null): ReadWorkMergeSyncPayload | null {
    if (!raw || typeof raw !== 'object') return null;
    const source = raw as ReadWorkMergeSyncPayload;
    const result = new ReadWorkMergeSyncPayload();
    if (source.kind === ReadWorkMergeSync.KIND_MEMBER) {
      if (typeof source.work !== 'string' || !source.work || typeof source.main !== 'string' || !source.main) return null;
      result.kind = source.kind;
      result.work = source.work;
      result.main = source.main;
      result.name = typeof source.name === 'string' ? source.name : '';
      result.author = typeof source.author === 'string' ? source.author : '';
      return result;
    }
    if (source.kind === ReadWorkMergeSync.KIND_IGNORE) {
      if (typeof source.title !== 'string' || !source.title) return null;
      result.kind = source.kind;
      result.title = source.title;
      return result;
    }
    return null;
  }

  static applyMember(state: ReadWorkMergeState, payload: ReadWorkMergeSyncPayload): ReadWorkMergeState {
    const links = ReadWorkMergeSync.links(state);
    const link = new ReadWorkMergeLink();
    link.work = payload.work;
    link.name = payload.name;
    link.author = payload.author;
    link.main = payload.main;
    links.set(payload.work, link);
    return ReadWorkMergeSync.regroup(links, payload.main);
  }

  static removeMember(state: ReadWorkMergeState, work: string): ReadWorkMergeState {
    const links = ReadWorkMergeSync.links(state);
    links.delete(work);
    return ReadWorkMergeSync.regroup(links);
  }

  /** 删除记录只有标识；按本机现有的作品和书名找回是哪一项。 */
  static keyMatching(state: ReadWorkMergeState, ignoredTitles: string[],
    matches: (key: string) => boolean): string {
    for (const work of ReadWorkMergeSync.links(state).keys()) {
      const key = ReadWorkMergeSync.memberKey(work);
      if (matches(key)) return key;
    }
    for (const title of ignoredTitles) {
      const key = ReadWorkMergeSync.ignoreKey(title);
      if (matches(key)) return key;
    }
    return '';
  }

  private static rootOf(links: Map<string, ReadWorkMergeLink>, main: string, preferred: string): string {
    let root = main;
    const path: string[] = [];
    while (!path.includes(root)) {
      path.push(root);
      const next = links.get(root);
      if (!next || next.main === root) return root;
      root = next.main;
    }
    // 成环时优先取刚收到的那一项指向的作品，否则取环里最小的标识，从哪一部找起都落在同一组。
    const cycle = path.slice(path.indexOf(root));
    if (preferred && cycle.includes(preferred)) return preferred;
    return cycle.reduce((min: string, work: string): string => work < min ? work : min);
  }

  private static copyLink(source: ReadWorkMergeLink): ReadWorkMergeLink {
    const link = new ReadWorkMergeLink();
    link.work = source.work;
    link.name = source.name;
    link.author = source.author;
    link.main = source.main;
    return link;
  }
}
