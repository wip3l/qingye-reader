// BookOrbit 网页账号登录用到的地址、请求体，以及把它接口回的 JSON 换成浏览页认的目录数据。
// 都是纯函数，不依赖系统接口，scripts/opds-parser-check.mjs 直接加载校验。
//
// 浏览页只认“地址 → 目录”，所以每个列表都有一个地址（接口根地址下）：
//   <根>/libraries                         书库列表（入口）
//   <根>/libraries/<编号>/books?page=&sort=   某个书库的书
//   <根>/books/query?page=&sort=&q=          全部图书 / 搜索
//   <根>/books/<编号>                        一本书的详情
// 后两类列表在服务器上是 POST 加查询体，bookOrbitListRequest 负责把地址换成真正要发的请求。

import {
  OpdsEntry,
  OpdsFeed,
  OpdsLink,
  OPDS_ACQUISITION_REL_PREFIX,
  OPDS_CATALOG_ENTRY_TYPE,
  OPDS_CATALOG_FEED_TYPE,
  OPDS_IMAGE_REL,
  OPDS_IMAGE_THUMBNAIL_REL
} from './OpdsModels';
import { bookOrbitApiRoot } from './BookOrbitSync';

export const BOOK_ORBIT_PAGE_SIZE: number = 50;
const SORT_GROUP: string = '排序';
const AUDIO_FORMATS: string[] = ['m4b', 'mp3', 'm4a', 'opus', 'ogg', 'flac'];

class BookOrbitSort {
  key: string = '';
  title: string = '';
  field: string = '';
  dir: string = 'asc';
}

function sortOf(key: string, title: string, field: string, dir: string): BookOrbitSort {
  const sort = new BookOrbitSort();
  sort.key = key;
  sort.title = title;
  sort.field = field;
  sort.dir = dir;
  return sort;
}

const SORTS: BookOrbitSort[] = [
  sortOf('added', '最近添加', 'addedAt', 'desc'),
  sortOf('title', '书名', 'title', 'asc'),
  sortOf('author', '作者', 'author', 'asc'),
  sortOf('read', '最近阅读', 'lastReadAt', 'desc')
];

/** 网页账号方式存下来的书库地址，也是浏览页的入口。 */
export function bookOrbitLibrariesUrl(url: string): string {
  const root = bookOrbitApiRoot(url);
  return root ? `${root}/libraries` : '';
}

export function bookOrbitLoginUrl(url: string): string {
  return `${bookOrbitApiRoot(url)}/auth/login`;
}

export function bookOrbitLoginOptionsUrl(url: string): string {
  return `${bookOrbitApiRoot(url)}/auth/login-options`;
}

export function bookOrbitRefreshUrl(url: string): string {
  return `${bookOrbitApiRoot(url)}/auth/refresh`;
}

export function bookOrbitLogoutUrl(url: string): string {
  return `${bookOrbitApiRoot(url)}/auth/logout`;
}

export function bookOrbitProgressUrl(url: string, fileId: string): string {
  return `${bookOrbitApiRoot(url)}/books/files/${fileId}/progress`;
}

// ---------- 登录与令牌 ----------

export class BookOrbitTokens {
  accessToken: string = '';
  /** 访问令牌到期的时间（毫秒）；服务器没给时为 0，表示用到被拒为止。 */
  accessExpiresAt: number = 0;
  refreshToken: string = '';
  refreshExpiresAt: number = 0;

  /** 访问令牌还能用多久算“快到期”：提前一分钟换，免得请求发到一半过期。 */
  accessUsable(now: number): boolean {
    return !!this.accessToken && (this.accessExpiresAt <= 0 || this.accessExpiresAt - now > 60000);
  }

  /** 续期令牌还在有效期内。 */
  renewable(now: number): boolean {
    return !!this.refreshToken && (this.refreshExpiresAt <= 0 || this.refreshExpiresAt > now);
  }
}

interface TokenWire {
  accessToken?: string;
  accessTokenExpiresAt?: string;
  refreshToken?: string;
  refreshTokenExpiresAt?: string;
}

interface TokenSecret {
  v?: number;
  a?: string;
  ae?: number;
  r?: string;
  re?: number;
}

function timeOf(value: string | undefined): number {
  if (!value) return 0;
  const time = Date.parse(value);
  return Number.isFinite(time) ? time : 0;
}

function parseJson<T>(body: string): T | null {
  try {
    const value = JSON.parse(body || 'null') as T | null;
    return value && typeof value === 'object' ? value : null;
  } catch (_) {
    return null;
  }
}

/** 登录时发的请求体。clientKind=native：令牌放在响应正文里回来，而不是写 Cookie。 */
export function bookOrbitLoginBody(username: string, password: string, deviceLabel: string): string {
  const body: Record<string, string> = {
    'username': (username || '').trim(),
    'password': password || '',
    'clientKind': 'native'
  };
  const label = (deviceLabel || '').trim().substring(0, 60);
  if (label) body['deviceLabel'] = label;
  return JSON.stringify(body);
}

export function bookOrbitRefreshBody(refreshToken: string): string {
  return JSON.stringify({ 'refreshToken': refreshToken || '' });
}

/**
 * 登录或续期的响应 → 令牌；内容不对时返回 null。
 * 续期令牌每次续期都会换新的；响应里没带（旧版服务器）就沿用 previous 的。
 */
export function bookOrbitTokensFromResponse(body: string, previous: BookOrbitTokens | null = null): BookOrbitTokens | null {
  const wire = parseJson<TokenWire>(body);
  if (!wire || typeof wire.accessToken !== 'string' || !wire.accessToken) return null;
  const tokens = new BookOrbitTokens();
  tokens.accessToken = wire.accessToken;
  tokens.accessExpiresAt = timeOf(wire.accessTokenExpiresAt);
  if (typeof wire.refreshToken === 'string' && wire.refreshToken) {
    tokens.refreshToken = wire.refreshToken;
    tokens.refreshExpiresAt = timeOf(wire.refreshTokenExpiresAt);
  } else if (previous) {
    tokens.refreshToken = previous.refreshToken;
    tokens.refreshExpiresAt = previous.refreshExpiresAt;
  }
  return tokens.refreshToken ? tokens : null;
}

/** 令牌存进凭据库时的文本。 */
export function bookOrbitTokensToSecret(tokens: BookOrbitTokens): string {
  const secret: TokenSecret = {
    v: 1,
    a: tokens.accessToken,
    ae: tokens.accessExpiresAt,
    r: tokens.refreshToken,
    re: tokens.refreshExpiresAt
  };
  return JSON.stringify(secret);
}

export function bookOrbitTokensFromSecret(secret: string): BookOrbitTokens | null {
  if (!secret || secret.charAt(0) !== '{') return null;
  const value = parseJson<TokenSecret>(secret);
  if (!value || value.v !== 1 || typeof value.r !== 'string' || !value.r) return null;
  const tokens = new BookOrbitTokens();
  tokens.accessToken = typeof value.a === 'string' ? value.a : '';
  tokens.accessExpiresAt = Math.max(0, Number(value.ae) || 0);
  tokens.refreshToken = value.r;
  tokens.refreshExpiresAt = Math.max(0, Number(value.re) || 0);
  return tokens;
}

interface LoginOptionsWire {
  passwordLoginEnabled?: boolean;
}

/** 登录选项的响应：站点关了密码登录时返回 false；没说（或认不出）按能登录算，让登录请求自己去碰。 */
export function bookOrbitPasswordLoginEnabled(body: string): boolean {
  const wire = parseJson<LoginOptionsWire>(body);
  return !wire || wire.passwordLoginEnabled !== false;
}

interface LoginFailureWire {
  errorCode?: string;
  retryAfterSeconds?: number;
  message?: string | LoginFailureWire;
}

/** 登录没成功时给用户看的话。 */
export function bookOrbitLoginFailure(status: number, body: string): string {
  if (status === 401 || status === 403) {
    let wire = parseJson<LoginFailureWire>(body);
    // 有的版本把这几项再包一层放在 message 里。
    if (wire && wire.message && typeof wire.message === 'object') wire = wire.message;
    if (wire && wire.errorCode === 'ACCOUNT_LOCKED') {
      const minutes = Math.max(1, Math.ceil((Number(wire.retryAfterSeconds) || 60) / 60));
      return `试错次数太多，账号被暂时锁定，约 ${minutes} 分钟后再试`;
    }
    return '账号或密码不对。这里填登录 BookOrbit 网页用的账号；用单点登录、没有密码的，请改用 OPDS 账号';
  }
  if (status === 404) return '这个地址上没有找到 BookOrbit，请检查站点地址';
  if (status === 429) return '尝试次数太多，请过一会儿再试';
  if (status === 400) return '账号或密码的格式不对';
  return status > 0 ? `登录失败（HTTP ${status}）` : '';
}

// ---------- 列表请求 ----------

export class BookOrbitListRequest {
  /** 真正要请求的地址。 */
  url: string = '';
  /** POST 的查询体。 */
  body: string = '';
}

class ListUrl {
  root: string = '';
  /** 书库编号；全部图书或搜索时为空。 */
  libraryId: string = '';
  page: number = 0;
  sort: string = '';
  query: string = '';
}

function decodeQueryValue(value: string): string {
  try {
    return decodeURIComponent(value.replace(/\+/g, ' '));
  } catch (_) {
    return value;
  }
}

function parseListUrl(url: string): ListUrl | null {
  const value = (url || '').replace(/#.*$/, '');
  const queryAt = value.indexOf('?');
  const path = queryAt < 0 ? value : value.substring(0, queryAt);
  const match = path.match(/^(.*\/api\/v\d+)\/(?:libraries\/(\d+)\/books|books\/query)$/i);
  if (!match) return null;
  const parsed = new ListUrl();
  parsed.root = match[1];
  parsed.libraryId = match[2] || '';
  if (queryAt >= 0) {
    for (const part of value.substring(queryAt + 1).split('&')) {
      const at = part.indexOf('=');
      if (at <= 0) continue;
      const name = part.substring(0, at);
      const text = decodeQueryValue(part.substring(at + 1));
      if (name === 'page') parsed.page = Math.max(0, Math.floor(Number(text) || 0));
      if (name === 'sort') parsed.sort = text;
      if (name === 'q') parsed.query = text.trim();
    }
  }
  return parsed;
}

function listUrlOf(parsed: ListUrl, page: number, sort: string): string {
  const base = parsed.libraryId ? `${parsed.root}/libraries/${parsed.libraryId}/books` : `${parsed.root}/books/query`;
  const parts: string[] = [`page=${page}`];
  if (sort) parts.push(`sort=${sort}`);
  if (parsed.query) parts.push(`q=${encodeURIComponent(parsed.query)}`);
  return `${base}?${parts.join('&')}`;
}

function activeSort(parsed: ListUrl): BookOrbitSort {
  for (const sort of SORTS) {
    if (sort.key === parsed.sort) return sort;
  }
  return SORTS[0];
}

/** 列表地址 → 要发给服务器的请求；不是列表地址时返回 null。 */
export function bookOrbitListRequest(url: string): BookOrbitListRequest | null {
  const parsed = parseListUrl(url);
  if (!parsed) return null;
  const request = new BookOrbitListRequest();
  request.url = parsed.libraryId ? `${parsed.root}/libraries/${parsed.libraryId}/books` : `${parsed.root}/books/query`;
  const query: Record<string, Object> = {
    'pagination': { 'page': parsed.page, 'size': BOOK_ORBIT_PAGE_SIZE }
  };
  if (parsed.query) {
    // 搜索不指定排序，由服务器按相关度排。它限制关键词最长 200 字。
    query['q'] = parsed.query.substring(0, 200);
    query['sort'] = [];
  } else {
    const sort = activeSort(parsed);
    query['sort'] = [{ 'field': sort.field, 'dir': sort.dir }];
  }
  request.body = JSON.stringify(query);
  return request;
}

// ---------- 接口数据 → 目录 ----------

interface LibraryWire {
  id?: number;
  name?: string;
}

interface AuthorWire {
  name?: string;
}

interface FileWire {
  id?: number;
  format?: string | null;
  role?: string;
  sizeBytes?: number | null;
}

interface BookWire {
  id?: number;
  title?: string | null;
  subtitle?: string | null;
  description?: string | null;
  authors?: (string | AuthorWire)[];
  seriesName?: string | null;
  seriesIndex?: number | string | null;
  files?: FileWire[];
  language?: string | null;
  publisher?: string | null;
  genres?: string[];
  tags?: string[];
  addedAt?: string;
  updatedAt?: string | null;
  coverVersion?: string;
  hasCover?: boolean;
}

interface BooksPageWire {
  items?: BookWire[];
  total?: number;
  page?: number;
  size?: number;
}

function linkOf(rel: string, type: string, href: string, title: string = ''): OpdsLink {
  const link = new OpdsLink();
  link.rel = rel;
  link.type = type;
  link.href = href;
  link.title = title;
  return link;
}

function navEntry(id: string, title: string, href: string): OpdsEntry {
  const entry = new OpdsEntry();
  entry.id = id;
  entry.title = title;
  entry.links.push(linkOf('subsection', OPDS_CATALOG_FEED_TYPE, href, title));
  return entry;
}

/** 书库列表的响应 → 入口目录：每个书库一项，有两个以上书库时最前面多一项“全部图书”。 */
export function bookOrbitLibrariesFeed(body: string, url: string): OpdsFeed {
  const root = bookOrbitApiRoot(url);
  let list: LibraryWire[] | null = null;
  try {
    const value = JSON.parse(body || 'null') as Object;
    if (Array.isArray(value)) list = value as LibraryWire[];
    else if (value && Array.isArray((value as Record<string, Object>)['items'])) {
      list = (value as Record<string, Object>)['items'] as LibraryWire[];
    }
  } catch (_) {
  }
  if (!list) throw new Error('书库列表的内容无法识别');
  const feed = new OpdsFeed();
  feed.id = 'urn:bookorbit:libraries';
  feed.title = 'BookOrbit';
  const libraries = list.filter((item: LibraryWire): boolean => !!item && Number.isFinite(Number(item.id)));
  if (libraries.length > 1) {
    feed.entries.push(navEntry('urn:bookorbit:all', '全部图书', `${root}/books/query?page=0`));
  }
  for (const library of libraries) {
    feed.entries.push(navEntry(`urn:bookorbit:library:${library.id}`, String(library.name || '').trim() || '书库',
      `${root}/libraries/${library.id}/books?page=0`));
  }
  feed.links.push(linkOf('search', OPDS_CATALOG_FEED_TYPE, `${root}/books/query?page=0&q={searchTerms}`));
  return feed;
}

/** 文件格式 → 获取链接上的媒体类型（浏览页按它认格式，见 opdsFormatOfType）。 */
export function bookOrbitMediaType(format: string): string {
  const value = (format || '').trim().toLowerCase();
  if (value === 'epub') return 'application/epub+zip';
  if (value === 'kepub') return 'application/kepub+zip';
  if (value === 'txt') return 'text/plain';
  if (value === 'pdf') return 'application/pdf';
  if (value === 'mobi') return 'application/x-mobipocket-ebook';
  if (value === 'azw3' || value === 'azw') return 'application/vnd.amazon.ebook';
  if (value === 'fb2') return 'application/x-fictionbook+xml';
  if (value === 'cbz') return 'application/x-cbz';
  if (value === 'cbr') return 'application/x-cbr';
  return value ? `application/x-${value}` : 'application/octet-stream';
}

function bookEntry(book: BookWire, root: string): OpdsEntry {
  const entry = new OpdsEntry();
  entry.id = `urn:bookorbit:book:${book.id}`;
  entry.title = String(book.title || '').trim() || '未命名';
  entry.updated = String(book.updatedAt || book.addedAt || '');
  for (const author of book.authors || []) {
    const name = String(typeof author === 'string' ? author : (author && author.name) || '').trim();
    if (name) entry.authors.push(name);
  }
  const series = String(book.seriesName || '').trim();
  if (series) {
    const index = book.seriesIndex === null || book.seriesIndex === undefined ? '' : String(book.seriesIndex);
    entry.series = index ? `${series} #${index}` : series;
  }
  entry.language = String(book.language || '');
  entry.publisher = String(book.publisher || '');
  const categories = book.genres && book.genres.length > 0 ? book.genres : (book.tags || []);
  entry.categories = categories.map((item: string): string => String(item || '').trim())
    .filter((item: string): boolean => !!item);
  const description = String(book.description || '').trim();
  if (description) {
    entry.content = description;
    entry.contentIsHtml = /<[a-z][^>]*>/i.test(description);
  } else {
    entry.summary = String(book.subtitle || '').trim();
  }
  if (book.hasCover !== false) {
    const version = book.coverVersion ? `?t=${encodeURIComponent(String(book.coverVersion))}` : '';
    entry.links.push(linkOf(OPDS_IMAGE_THUMBNAIL_REL, 'image/jpeg', `${root}/books/${book.id}/thumbnail${version}`));
    entry.links.push(linkOf(OPDS_IMAGE_REL, 'image/jpeg', `${root}/books/${book.id}/cover${version}`));
  }
  // 列表里没有简介，详情页再按这条链接取。
  entry.links.push(linkOf('alternate', OPDS_CATALOG_ENTRY_TYPE, `${root}/books/${book.id}`));
  for (const file of book.files || []) {
    if (!file || !Number.isFinite(Number(file.id))) continue;
    const role = String(file.role || '');
    if (role && role !== 'content' && role !== 'primary') continue;
    const format = String(file.format || '').trim().toLowerCase();
    // 有声书的音频文件不是这里能读的，不列出来。
    if (!format || AUDIO_FORMATS.indexOf(format) >= 0) continue;
    const link = linkOf(OPDS_ACQUISITION_REL_PREFIX, bookOrbitMediaType(format), `${root}/books/files/${file.id}/download`);
    link.length = Math.max(0, Math.floor(Number(file.sizeBytes) || 0));
    entry.links.push(link);
  }
  return entry;
}

/** 图书列表的响应 → 目录。url 是这一页的列表地址，用来算下一页和排序项。 */
export function bookOrbitBooksFeed(body: string, url: string): OpdsFeed {
  const parsed = parseListUrl(url);
  const page = parseJson<BooksPageWire>(body);
  if (!parsed || !page || !Array.isArray(page.items)) throw new Error('图书列表的内容无法识别');
  const feed = new OpdsFeed();
  feed.id = url;
  feed.title = parsed.query ? `搜索：${parsed.query}` : 'BookOrbit';
  for (const book of page.items) {
    if (!book || !Number.isFinite(Number(book.id))) continue;
    const entry = bookEntry(book, parsed.root);
    // 只有音频文件的有声书没有可下载的东西，列出来也点不了。
    if (entry.isPublication()) feed.entries.push(entry);
  }
  const total = Math.max(0, Math.floor(Number(page.total) || 0));
  const size = Math.max(1, Math.floor(Number(page.size) || BOOK_ORBIT_PAGE_SIZE));
  feed.totalResults = total;
  feed.itemsPerPage = size;
  if (page.items.length > 0 && (parsed.page + 1) * size < total) {
    feed.links.push(linkOf('next', OPDS_CATALOG_FEED_TYPE, listUrlOf(parsed, parsed.page + 1, parsed.sort)));
  }
  if (!parsed.query) {
    const active = activeSort(parsed);
    for (const sort of SORTS) {
      const link = linkOf('http://opds-spec.org/facet', OPDS_CATALOG_FEED_TYPE, listUrlOf(parsed, 0, sort.key), sort.title);
      link.facetGroup = SORT_GROUP;
      link.activeFacet = sort.key === active.key;
      feed.links.push(link);
    }
  }
  return feed;
}

/** 一本书详情的响应 → 条目（带简介）。url 是这本书的详情地址。 */
export function bookOrbitDetailEntry(body: string, url: string): OpdsEntry {
  const book = parseJson<BookWire>(body);
  if (!book || !Number.isFinite(Number(book.id))) throw new Error('图书详情的内容无法识别');
  return bookEntry(book, bookOrbitApiRoot(url));
}

// ---------- 阅读进度 ----------

export class BookOrbitWebProgress {
  /** 服务器上有这个文件的阅读位置。 */
  found: boolean = false;
  /** 全书读到的比例，0..1。 */
  fraction: number = 0;
}

interface ProgressWire {
  percentage?: number;
  textUpdatedAt?: string | null;
  cfi?: string | null;
}

/** 取进度的响应。没读过的文件服务器也回一条 0%，所以要有更新时间、定位串或大于 0 的百分比才算有。 */
export function bookOrbitProgressFromResponse(body: string): BookOrbitWebProgress | null {
  const wire = parseJson<ProgressWire>(body);
  if (!wire) return null;
  const progress = new BookOrbitWebProgress();
  const percentage = Number(wire.percentage);
  if (Number.isFinite(percentage) && (percentage > 0 || !!wire.textUpdatedAt || !!wire.cfi)) {
    progress.found = true;
    progress.fraction = Math.max(0, Math.min(1, percentage / 100));
  }
  return progress;
}

/** 推进度的请求体。服务器按百分数（0..100）记；本应用的章节位置换不成它的文内定位串，只给百分比（留四位小数，长书里不偏页）。 */
export function bookOrbitProgressBody(fraction: number): string {
  const value = Math.max(0, Math.min(1, Number(fraction) || 0));
  return JSON.stringify({ 'percentage': Math.round(value * 1000000) / 10000 });
}
