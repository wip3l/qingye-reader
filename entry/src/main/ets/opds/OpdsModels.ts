// OPDS 目录数据模型。纯数据类，无平台 API 依赖，供解析器、客户端与页面共用。

export const OPDS_ACQUISITION_REL_PREFIX: string = 'http://opds-spec.org/acquisition';
export const OPDS_IMAGE_REL: string = 'http://opds-spec.org/image';
export const OPDS_IMAGE_THUMBNAIL_REL: string = 'http://opds-spec.org/image/thumbnail';
// OPDS 1.0 及 Stanza 时代的旧式封面 rel，旧版 Calibre-Web、COPS 等仍在使用。
const OPDS_IMAGE_RELS: string[] = [OPDS_IMAGE_REL, 'http://opds-spec.org/cover', 'x-stanza-cover-image'];
const OPDS_IMAGE_THUMBNAIL_RELS: string[] = [OPDS_IMAGE_THUMBNAIL_REL, 'http://opds-spec.org/thumbnail',
  'x-stanza-cover-image-thumbnail'];
export const OPDS_CATALOG_FEED_TYPE: string = 'application/atom+xml;profile=opds-catalog';
export const OPDS_CATALOG_ENTRY_TYPE: string =
  'application/atom+xml;type=entry;profile=opds-catalog';
export const OPDS_SEARCH_DESCRIPTION_TYPE: string = 'application/opensearchdescription+xml';

export function opdsFormatOfType(type: string): string {
  const value = (type || '').split(';')[0].trim().toLowerCase();
  // KEPUB 是加了 Kobo 标记的 EPUB，按 EPUB 读。
  if (value === 'application/epub+zip' || value === 'application/kepub+zip') return 'epub';
  if (value === 'text/plain') return 'txt';
  if (value === 'application/pdf') return 'pdf';
  if (value === 'application/x-mobipocket-ebook') return 'mobi';
  // application/vnd.amazon.ebook：BookOrbit 对 AZW 和 AZW3 都用这个类型，两者走同一套解析。
  if (value === 'application/vnd.amazon.mobi8-ebook' || value === 'application/azw3' ||
    value === 'application/vnd.amazon.ebook') return 'azw3';
  if (value === 'application/x-fictionbook+xml' || value === 'application/x-fictionbook' ||
    value === 'text/fb2+xml') return 'fb2';
  if (value === 'application/fb2+zip' || value === 'application/x-zip-compressed-fb2') return 'fbz';
  if (value === 'application/x-cbz' || value === 'application/vnd.comicbook+zip') return 'cbz';
  if (value === 'application/x-cbr' || value === 'application/vnd.comicbook-rar') return 'cbr';
  return '';
}

// 书库入口的候选地址：用户填的地址本身，再依次是尾斜杠的另一种写法、补 /opds、
// 补 /api/v1/opds（BookOrbit 的目录在这里，它的 /opds 回的是网页）。
export function opdsCatalogCandidates(url: string): string[] {
  const value = (url || '').trim();
  const candidates: string[] = [value];
  if (!/^https?:\/\//i.test(value) || value.indexOf('?') >= 0 || value.indexOf('#') >= 0) return candidates;
  const trimmed = value.replace(/\/+$/, '');
  const add = (candidate: string): void => {
    if (candidates.indexOf(candidate) < 0) candidates.push(candidate);
  };
  // 站点根地址带不带斜杠是同一个资源，不必重复请求。
  if (!/^https?:\/\/[^/]+$/i.test(trimmed)) add(value.endsWith('/') ? trimmed : `${trimmed}/`);
  if (!/\/opds$/i.test(trimmed)) {
    add(`${trimmed}/opds/`);
    add(`${trimmed}/opds`);
    add(`${trimmed}/api/v1/opds`);
  } else if (!/\/api\/v\d+\/opds$/i.test(trimmed)) {
    add(`${trimmed.substring(0, trimmed.length - '/opds'.length)}/api/v1/opds`);
  }
  return candidates;
}

/**
 * BookOrbit 下载链接指向的文件，形如 "bookorbit-file:12"（带转换格式时是 "bookorbit-file:12:kepub"）；
 * 不是它的下载链接时返回空串。OPDS 目录里的链接（/opds/<书号>/download?fileId=12）和网页账号用的
 * 接口链接（/api/v1/books/files/12/download）指向同一个文件时结果相同，所以换登录方式后还认得出已下载的书。
 */
export function bookOrbitFileKey(href: string): string {
  const value = (href || '').replace(/#.*$/, '');
  const queryAt = value.indexOf('?');
  const path = queryAt < 0 ? value : value.substring(0, queryAt);
  const direct = path.match(/\/api\/v\d+\/books\/files\/(\d+)\/download$/i);
  if (direct) return `bookorbit-file:${direct[1]}`;
  if (queryAt < 0 || !/\/opds\/\d+\/download$/i.test(path)) return '';
  let fileId = '';
  let variant = '';
  for (const part of value.substring(queryAt + 1).split('&')) {
    const at = part.indexOf('=');
    const name = (at < 0 ? part : part.substring(0, at)).toLowerCase();
    const text = at < 0 ? '' : part.substring(at + 1);
    if (name === 'fileid' && /^\d+$/.test(text)) fileId = text;
    if (name === 'variant') variant = text.toLowerCase();
  }
  if (!fileId) return '';
  // original 就是文件本身，和接口链接下到的是同一份。
  if (variant === 'original') variant = '';
  return variant ? `bookorbit-file:${fileId}:${variant}` : `bookorbit-file:${fileId}`;
}

/** BookOrbit 下载链接里的文件编号；认不出时返回空串。 */
export function bookOrbitFileId(href: string): string {
  const key = bookOrbitFileKey(href);
  return key ? key.split(':')[1] : '';
}

// 算书籍身份用的获取链接。BookOrbit 的 EPUB 下载链接带 selection 参数，里面含文件内容版本，
// 服务器改写文件后就变，照原样算身份会把同一本书当成新书，所以去掉；下载仍用原链接。
// 只认它的下载路径（/opds/<书号>/download），其他书库的链接原样返回。
export function opdsIdentityHref(href: string): string {
  const value = href || '';
  const queryAt = value.indexOf('?');
  if (queryAt < 0 || !/\/opds\/\d+\/download$/i.test(value.substring(0, queryAt))) return value;
  const fragmentAt = value.indexOf('#', queryAt);
  const queryEnd = fragmentAt < 0 ? value.length : fragmentAt;
  const parts = value.substring(queryAt + 1, queryEnd).split('&');
  const kept = parts.filter((part: string): boolean => !!part && !/^selection=/i.test(part));
  if (kept.length === parts.length) return value;
  return value.substring(0, queryAt) + (kept.length > 0 ? `?${kept.join('&')}` : '') + value.substring(queryEnd);
}

export class OpdsLink {
  href: string = '';
  rel: string = '';
  type: string = '';
  title: string = '';
  length: number = 0;
  price: string = '';
  priceCurrency: string = '';
  facetGroup: string = '';
  activeFacet: boolean = false;
  facetCount: number = 0;
  pseCount: number = 0;
  pseLastRead: number = 0;
  indirectTypes: string[] = [];

  isAcquisition(): boolean {
    const rel = (this.rel || '').trim().toLowerCase();
    return rel.startsWith(OPDS_ACQUISITION_REL_PREFIX);
  }

  acquisitionKind(): string {
    if (!this.isAcquisition()) return '';
    const suffix = (this.rel || '').trim().substring(OPDS_ACQUISITION_REL_PREFIX.length);
    if (suffix.startsWith('/')) return suffix.substring(1).trim().toLowerCase();
    return 'generic';
  }

  isCatalogFeed(): boolean {
    return (this.type || '').toLowerCase().indexOf('profile=opds-catalog') >= 0 &&
      (this.type || '').toLowerCase().indexOf('type=entry') < 0;
  }

  isCatalogEntry(): boolean {
    return (this.type || '').toLowerCase().indexOf('type=entry') >= 0 &&
      (this.type || '').toLowerCase().indexOf('profile=opds-catalog') >= 0;
  }

  isSearchDescription(): boolean {
    return (this.type || '').trim().toLowerCase() === OPDS_SEARCH_DESCRIPTION_TYPE;
  }
}

export class OpdsEntry {
  id: string = '';
  title: string = '';
  updated: string = '';
  authors: string[] = [];
  summary: string = '';
  summaryIsHtml: boolean = false;
  content: string = '';
  contentIsHtml: boolean = false;
  categories: string[] = [];
  language: string = '';
  publisher: string = '';
  series: string = '';
  links: OpdsLink[] = [];

  acquisitionLinks(): OpdsLink[] {
    return this.links.filter((link: OpdsLink): boolean => link.isAcquisition());
  }

  navigationLink(): OpdsLink | null {
    for (const link of this.links) {
      if (link.isAcquisition() || link.isSearchDescription()) continue;
      if (link.isCatalogFeed()) return link;
    }
    for (const link of this.links) {
      const rel = (link.rel || '').trim().toLowerCase();
      if (rel === 'subsection' || rel === 'related' || rel === 'alternate') continue;
      if ((link.type || '').indexOf('atom+xml') >= 0) return link;
    }
    return null;
  }

  alternateEntryLink(): OpdsLink | null {
    for (const link of this.links) {
      if (link.rel !== 'alternate') continue;
      if (link.isCatalogEntry()) return link;
    }
    return null;
  }

  artworkThumbnail(): string {
    return this.firstLinkOfRels(OPDS_IMAGE_THUMBNAIL_RELS) || this.artworkImage();
  }

  artworkImage(): string {
    return this.firstLinkOfRels(OPDS_IMAGE_RELS);
  }

  private firstLinkOfRels(rels: string[]): string {
    for (const rel of rels) {
      for (const link of this.links) {
        if (link.href && (link.rel || '').trim().toLowerCase() === rel) return link.href;
      }
    }
    return '';
  }

  isPublication(): boolean {
    return this.acquisitionLinks().length > 0;
  }

  displayAuthor(): string {
    return this.authors.join(', ');
  }

  displayText(): string {
    if (this.content) return this.content;
    return this.summary;
  }
}

export class OpdsFacetGroup {
  group: string = '';
  links: OpdsLink[] = [];
}

export class OpdsFeed {
  id: string = '';
  title: string = '';
  subtitle: string = '';
  updated: string = '';
  logoUrl: string = '';
  links: OpdsLink[] = [];
  entries: OpdsEntry[] = [];
  totalResults: number = -1;
  itemsPerPage: number = -1;

  searchLink(): OpdsLink | null {
    for (const link of this.links) {
      if ((link.rel || '').trim().toLowerCase() === 'search') return link;
    }
    return null;
  }

  nextLink(): OpdsLink | null {
    for (const link of this.links) {
      if ((link.rel || '').trim().toLowerCase() === 'next') return link;
    }
    return null;
  }

  facetGroups(): OpdsFacetGroup[] {
    const groups: OpdsFacetGroup[] = [];
    for (const link of this.links) {
      if (!link.facetGroup) continue;
      let group = groups.find((item: OpdsFacetGroup): boolean => item.group === link.facetGroup);
      if (!group) {
        group = new OpdsFacetGroup();
        group.group = link.facetGroup;
        groups.push(group);
      }
      group.links.push(link);
    }
    return groups;
  }

  isNavigationFeed(): boolean {
    for (const entry of this.entries) {
      if (entry.isPublication()) return false;
    }
    for (const entry of this.entries) {
      if (entry.navigationLink()) return true;
    }
    return this.entries.length === 0;
  }
}

export class OpdsSearchTemplate {
  urlTemplate: string = '';
  indexOffset: number = 1;
  pageOffset: number = 1;
}

export class OpdsServerConfig {
  id: string = '';
  name: string = '';
  baseUrl: string = '';
  authType: string = 'none';
  username: string = '';
  rememberPassword: boolean = true;
  enabled: boolean = true;
  createdAt: number = 0;
  updatedAt: number = 0;
  /** 'opds'：通用 OPDS 书库；'bookorbit'：BookOrbit，有自己的入口、列表和表单，浏览下载仍走 OPDS。 */
  kind: string = 'opds';
  /** BookOrbit：是否同步阅读进度。 */
  syncEnabled: boolean = false;
  /** BookOrbit：同步账号；留空表示沿用书库的账号和密码。 */
  syncUsername: string = '';
  /** BookOrbit：上次同步成功的时间。 */
  lastSyncAt: number = 0;
  /**
   * BookOrbit 的登录方式。'opds'：它设置里单独建的 OPDS 账号（进度同步另走 KOReader 账号）；
   * 'web'：网页账号，登录一次换回令牌，浏览、下载、进度都用它，本机不存密码。
   */
  loginMode: string = 'opds';
  /** 网页账号：令牌续不上了，要重新登录。 */
  loginExpired: boolean = false;
}

export const OPDS_KIND_BOOKORBIT: string = 'bookorbit';
export const OPDS_LOGIN_WEB: string = 'web';

/** 这个书库是不是用网页账号登录的 BookOrbit。 */
export function opdsUsesWebLogin(server: OpdsServerConfig | null | undefined): boolean {
  return !!server && server.kind === OPDS_KIND_BOOKORBIT && server.loginMode === OPDS_LOGIN_WEB;
}

/** 网址所在的站点：小写的主机加端口，没写端口按协议补上；认不出时返回空串。 */
export function opdsSiteOf(url: string): string {
  const match = (url || '').trim().match(/^(https?):\/\/([^\/?#]+)/i);
  if (!match) return '';
  const host = match[2].substring(match[2].lastIndexOf('@') + 1).toLowerCase();
  if (!host) return '';
  return /:\d+$/.test(host) ? host : `${host}:${match[1].toLowerCase() === 'https' ? 443 : 80}`;
}

/**
 * 一本从书库下载的书可以跟哪些 BookOrbit 书库同步进度，按先后试。
 * 下载它的就是 BookOrbit 书库时只认这一个，它关了同步或停用了就不同步。
 * 否则（早先用通用 OPDS 入口连同一个站下载的，或那条书库记录已经删掉）找地址在同一个站、
 * 开着同步的 BookOrbit 书库：书还是服务器上的那个文件，文件编号和指纹都对得上。
 */
export function bookOrbitSyncServers(servers: OpdsServerConfig[], serverId: string,
  acquisitionUrl: string): OpdsServerConfig[] {
  const syncing = (server: OpdsServerConfig): boolean =>
    server.kind === OPDS_KIND_BOOKORBIT && server.syncEnabled && server.enabled;
  const own = servers.find((server: OpdsServerConfig): boolean => server.id === serverId);
  if (own && own.kind === OPDS_KIND_BOOKORBIT) return syncing(own) ? [own] : [];
  const site = opdsSiteOf(acquisitionUrl);
  if (!site) return [];
  return servers.filter((server: OpdsServerConfig): boolean => syncing(server) && opdsSiteOf(server.baseUrl) === site);
}

export class OpdsFeedCacheEntry {
  feed: OpdsFeed = new OpdsFeed();
  fetchedAt: number = 0;
}
