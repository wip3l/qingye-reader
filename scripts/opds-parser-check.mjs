import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const fixturesDir = path.join(root, 'scripts', 'opds-fixtures');
const moduleDir = path.join(root, 'entry', 'src', 'main', 'ets', 'opds');

// node --experimental-strip-types 要求相对 import 必须带扩展名，而应用代码遵循
// ArkTS 惯例不带后缀。把两个纯 TS 文件拷到临时目录，并给解析器的相对导入补上
// '.ts' 后缀后再加载，应用源码保持规范写法不变。
const stagingDir = fs.mkdtempSync(path.join(os.tmpdir(), 'opds-parser-check-'));
let OpdsXmlParser;
let opdsFormatOfType;
let opdsCatalogCandidates;
let opdsIdentityHref;
let bookOrbitFileKey;
let bookOrbitFileId;
let opdsSiteOf;
let bookOrbitSyncServers;
let OpdsServerConfig;
let orbit;
let orbitWeb;
let contentScale;
let epubScale;
try {
  // 全书比例的换算在 core 里，拷到同一个临时目录，导入也改成同目录。
  for (const [from, name] of [['core/reader/BookContentScale.ts', 'BookContentScale.ts'],
    ['core/book/EpubContentScale.ts', 'EpubContentScale.ts']]) {
    fs.copyFileSync(path.join(moduleDir, '..', from), path.join(stagingDir, name));
  }
  for (const name of ['OpdsXmlParser.ts', 'OpdsModels.ts', 'BookOrbitSync.ts', 'BookOrbitWeb.ts']) {
    let text = fs.readFileSync(path.join(moduleDir, name), 'utf8');
    if (name === 'OpdsXmlParser.ts' || name === 'BookOrbitWeb.ts') {
      const rewritten = text.replace(/(from\s+['"])(\.\/(?:OpdsModels|BookOrbitSync))(['"])/g, '$1$2.ts$3');
      if (rewritten === text) {
        throw new Error(`无法为 node 回归改写相对导入: ${name}`);
      }
      text = rewritten;
    }
    if (name === 'BookOrbitSync.ts') text = text.replace("'../core/reader/BookContentScale'", "'./BookContentScale.ts'");
    fs.writeFileSync(path.join(stagingDir, name), text);
  }
  const parserUrl = pathToFileURL(path.join(stagingDir, 'OpdsXmlParser.ts')).href;
  const modelsUrl = pathToFileURL(path.join(stagingDir, 'OpdsModels.ts')).href;
  OpdsXmlParser = (await import(parserUrl)).OpdsXmlParser;
  const models = await import(modelsUrl);
  opdsFormatOfType = models.opdsFormatOfType;
  opdsCatalogCandidates = models.opdsCatalogCandidates;
  opdsIdentityHref = models.opdsIdentityHref;
  bookOrbitFileKey = models.bookOrbitFileKey;
  bookOrbitFileId = models.bookOrbitFileId;
  opdsSiteOf = models.opdsSiteOf;
  bookOrbitSyncServers = models.bookOrbitSyncServers;
  OpdsServerConfig = models.OpdsServerConfig;
  orbit = await import(pathToFileURL(path.join(stagingDir, 'BookOrbitSync.ts')).href);
  contentScale = (await import(pathToFileURL(path.join(stagingDir, 'BookContentScale.ts')).href)).BookContentScale;
  epubScale = (await import(pathToFileURL(path.join(stagingDir, 'EpubContentScale.ts')).href)).EpubContentScale;
  orbitWeb = await import(pathToFileURL(path.join(stagingDir, 'BookOrbitWeb.ts')).href);
} finally {
  fs.rmSync(stagingDir, { recursive: true, force: true });
}

let assertions = 0;

function fixture(name) {
  return fs.readFileSync(path.join(fixturesDir, name), 'utf8');
}

function assertEquals(actual, expected, label) {
  assertions++;
  const actualJson = JSON.stringify(actual);
  const expectedJson = JSON.stringify(expected);
  if (actualJson !== expectedJson) {
    throw new Error(`${label}\n    实际: ${actualJson}\n    期望: ${expectedJson}`);
  }
}

function assertTrue(condition, message) {
  assertions++;
  if (!condition) throw new Error(message);
}

function assertThrows(fn, fragments, label) {
  assertions++;
  let message = '';
  try {
    fn();
  } catch (error) {
    message = error.message;
  }
  if (message === '') {
    throw new Error(`${label}：本应抛出错误但未抛出`);
  }
  for (const fragment of fragments) {
    if (message.indexOf(fragment) < 0) {
      throw new Error(`${label}：错误信息缺少「${fragment}」\n    实际: ${message}`);
    }
  }
}

function main() {
  // ---- calibre-root.xml：导航 feed，xml:base + 相对 href 解析，rel=search ----
  const rootFeed = OpdsXmlParser.parseFeed(fixture('calibre-root.xml'),
    'http://opds.example.com/opds');
  assertEquals(rootFeed.title, 'Calibre 图书馆', 'root: feed title');
  assertEquals(rootFeed.id, 'urn:calibre:main', 'root: feed id');
  assertEquals(rootFeed.subtitle, '基于 Calibre 的个人书库', 'root: feed subtitle');
  assertEquals(rootFeed.updated, '2026-10-01T08:00:00Z', 'root: feed updated');
  assertEquals(rootFeed.logoUrl, 'http://opds.example.com/static/calibre-logo.png', 'root: logo');
  assertEquals(rootFeed.entries.length, 3, 'root: 导航条目数');
  assertTrue(rootFeed.isNavigationFeed(), 'root: 无 acquisition 条目应判定为导航 feed');
  assertEquals(rootFeed.entries[0].title, '按作者', 'root: 条目 0 标题');
  assertEquals(rootFeed.entries[0].displayText(), '按作者浏览全部书目', 'root: content 优先作为显示文本');
  const authorsNav = rootFeed.entries[0].navigationLink();
  assertTrue(authorsNav !== null, 'root: 按作者条目应有导航链接');
  if (authorsNav !== null) {
    assertEquals(authorsNav.href, 'http://opds.example.com/opds/authors',
      'root: 相对 href 应按 feed 级 xml:base 解析');
    assertTrue(authorsNav.isCatalogFeed(), 'root: navigation 链接应识别为目录 feed');
  }
  const newestNav = rootFeed.entries[1].navigationLink();
  assertTrue(newestNav !== null, 'root: 最新加入条目应有导航链接');
  if (newestNav !== null) {
    assertEquals(newestNav.href, 'http://opds.example.com/opds/newest',
      'root: 第二个条目的相对 href 解析');
  }
  const rootSearch = rootFeed.searchLink();
  assertTrue(rootSearch !== null, 'root: 应存在 rel=search 链接');
  if (rootSearch !== null) {
    assertTrue(rootSearch.isSearchDescription(), 'root: search 链接类型应识别为 opensearch 描述');
    assertEquals(rootSearch.href, 'http://opds.example.com/opds/opensearch.xml',
      'root: search 指向 opensearch 描述文档');
  }

  // ---- opensearch.xml：描述文档模板提取，优先 opds-catalog 类型的 Url ----
  const searchTemplate = OpdsXmlParser.parseSearchTemplate(fixture('opensearch.xml'));
  assertEquals(searchTemplate.urlTemplate, 'http://opds.example.com/opds/search?q={searchTerms}',
    'opensearch: 模板提取');
  assertEquals(searchTemplate.indexOffset, 1, 'opensearch: indexOffset 缺省为 1');
  assertEquals(searchTemplate.pageOffset, 3, 'opensearch: pageOffset 应解析属性值');
  assertTrue(searchTemplate.urlTemplate.indexOf('text/html') < 0,
    'opensearch: 不应选中 text/html 模板');

  // ---- calibre-books.xml：图书条目、实体解码、嵌套 xml:base、分页与 opensearch 统计 ----
  const books = OpdsXmlParser.parseFeed(fixture('calibre-books.xml'),
    'http://opds.example.com/opds');
  assertEquals(books.totalResults, 128, 'books: opensearch:totalResults');
  assertEquals(books.itemsPerPage, 20, 'books: opensearch:itemsPerPage');
  assertEquals(books.entries.length, 3, 'books: 图书条目数');
  assertTrue(!books.isNavigationFeed(), 'books: 含 acquisition 条目不应判定为导航 feed');
  const book1 = books.entries[0];
  assertEquals(book1.title, '三体 & 黑暗森林', 'books: 标题实体 &amp; 应解码');
  assertEquals(book1.authors, ['刘慈欣'], 'books: 作者');
  assertEquals(book1.displayAuthor(), '刘慈欣', 'books: displayAuthor');
  assertEquals(book1.language, 'zh', 'books: dcterms:language 按 localName 匹配');
  assertEquals(book1.publisher, '重庆出版社', 'books: dcterms:publisher 按 localName 匹配');
  assertEquals(book1.series, '三体全集', 'books: calibre:series 按 localName 匹配');
  assertEquals(book1.categories, ['科幻'], 'books: category term');
  assertEquals(book1.artworkThumbnail(), 'http://opds.example.com/opds/covers/1.jpg',
    'books: 缩略图相对 href 应解析为绝对地址');
  const book1Acq = book1.acquisitionLinks();
  assertEquals(book1Acq.length, 1, 'books: 第一个条目的 acquisition 链接数');
  assertEquals(book1Acq[0].type, 'application/epub+zip', 'books: acquisition type');
  assertEquals(opdsFormatOfType(book1Acq[0].type), 'epub', 'books: epub 格式映射');
  assertEquals(book1Acq[0].length, 1048576, 'books: acquisition length 属性');
  assertEquals(book1Acq[0].acquisitionKind(), 'generic', 'books: 裸 acquisition rel 的 kind');
  assertEquals(book1Acq[0].href, 'http://opds.example.com/opds/books/1.epub',
    'books: 下载链接相对 href 解析');
  assertTrue(book1.isPublication(), 'books: 有 acquisition 的条目应判定为出版物');
  const next = books.nextLink();
  assertTrue(next !== null, 'books: 应存在 rel=next 分页链接');
  if (next !== null) {
    assertEquals(next.href, 'http://opds.example.com/opds/allbooks?page=2',
      'books: next 相对 href 解析并保留查询串');
  }
  const booksSearch = books.searchLink();
  assertTrue(booksSearch !== null, 'books: 应存在 rel=search 链接');
  if (booksSearch !== null) {
    assertEquals(booksSearch.href, 'http://opds.example.com/opensearch.xml',
      'books: ../ 相对路径应折叠点段');
  }
  const book2 = books.entries[1];
  assertEquals(book2.authors, ['作者甲', '作者乙'], 'books: 多作者收集');
  assertEquals(book2.displayAuthor(), '作者甲, 作者乙', 'books: 多作者 displayAuthor');
  assertEquals(book2.artworkThumbnail(), 'http://opds.example.com/opds/sub/covers/2.jpg',
    'books: entry 级 xml:base 应覆盖 feed 级');
  assertEquals(book2.artworkImage(), 'http://opds.example.com/static/2.png',
    'books: link 级 xml:base 应再覆盖 entry 级');
  const book3 = books.entries[2];
  assertEquals(book3.content, '<p>第三册<br/>简介正文</p>', 'books: content 实体应解码');
  assertTrue(book3.contentIsHtml, 'books: content type=html 应标记');
  assertEquals(book3.displayText(), book3.content, 'books: displayText 应优先 content');
  assertEquals(book3.categories, ['奇幻'], 'books: 无 term 时 category 回退 label');
  assertTrue(book3.summaryIsHtml === false, 'books: 无 type 的 summary 不应标记为 html');

  // ---- komga.xml：facet 分组、thr:count、pse 属性、CDATA 原样保留 ----
  const komga = OpdsXmlParser.parseFeed(fixture('komga.xml'), 'http://komga.example.com/opds/v1.2/series');
  const facetGroups = komga.facetGroups();
  assertEquals(facetGroups.length, 2, 'komga: facet 分组数');
  assertEquals(facetGroups[0].group, '状态', 'komga: 第一个 facet 分组名');
  assertEquals(facetGroups[0].links.length, 3, 'komga: 状态分组链接数');
  assertEquals(facetGroups[1].group, '类型', 'komga: 第二个 facet 分组名');
  assertEquals(facetGroups[1].links.length, 2, 'komga: 类型分组链接数');
  const activeFacetLink = facetGroups[0].links[0];
  assertEquals(activeFacetLink.title, '全部', 'komga: facet 链接标题');
  assertTrue(activeFacetLink.activeFacet, 'komga: activeFacet=true 应识别为激活');
  assertEquals(activeFacetLink.facetCount, 245, 'komga: thr:count 应计入 facetCount');
  assertTrue(!facetGroups[0].links[1].activeFacet, 'komga: 未标记的 facet 不应激活');
  assertEquals(facetGroups[0].links[1].facetCount, 38, 'komga: 第二个 facet 的 thr:count');
  assertEquals(komga.entries.length, 1, 'komga: 条目数');
  const komgaEntry = komga.entries[0];
  assertEquals(komgaEntry.summary, '卷一 <b>加粗</b> 原始文本',
    'komga: CDATA 内容应原样保留（含标签、不做实体解码）');
  assertTrue(!komgaEntry.summaryIsHtml, 'komga: CDATA summary 无 type 不应标记为 html');
  const komgaAcq = komgaEntry.acquisitionLinks();
  assertEquals(komgaAcq.length, 1, 'komga: acquisition 链接数');
  assertEquals(komgaAcq[0].pseCount, 12, 'komga: pse:count 应解析到 pseCount');
  assertEquals(komgaAcq[0].pseLastRead, 4, 'komga: pse:lastRead 应解析');
  assertEquals(komgaAcq[0].facetCount, 0, 'komga: pse:count 不应误写入 facetCount');
  assertTrue(komga.searchLink() !== null, 'komga: 应存在 rel=search 链接');
  assertEquals(komgaEntry.artworkThumbnail(),
    'http://komga.example.com/opds/v1.2/series/ABC123/thumbnail',
    'komga: 绝对 href 原样保留');

  // ---- talebook.xml：基于 Calibre 的 talebook，旧式封面 rel、内联搜索模板、xhtml 简介 ----
  const talebook = OpdsXmlParser.parseFeed(fixture('talebook.xml'), 'http://tale.example.com:8883/opds/');
  assertEquals(talebook.entries.length, 1, 'talebook: 条目数');
  assertTrue(!talebook.isNavigationFeed(), 'talebook: 含 acquisition 条目应判定为图书 feed');
  const taleSearch = talebook.searchLink();
  assertTrue(taleSearch !== null && !taleSearch.isSearchDescription(),
    'talebook: rel=search 是内联模板而不是 opensearch 描述');
  if (taleSearch !== null) {
    assertEquals(taleSearch.href, 'http://tale.example.com:8883/opds/search/{searchTerms}',
      'talebook: 模板里的 {searchTerms} 占位符在 URL 解析后应原样保留');
  }
  const taleNext = talebook.nextLink();
  assertEquals(taleNext === null ? '' : taleNext.href,
    'http://tale.example.com:8883/opds/nav/4f6e6577657374?offset=50', 'talebook: 下一页保留端口和查询串');
  const taleBook = talebook.entries[0];
  assertEquals(taleBook.artworkImage(), 'http://tale.example.com:8883/get/cover/1.jpg',
    'talebook: 旧式 rel=.../cover 识别为封面');
  assertEquals(taleBook.artworkThumbnail(), 'http://tale.example.com:8883/get/cover/1.jpg?thumb=1',
    'talebook: 旧式 rel=.../thumbnail 识别为缩略图');
  assertEquals(taleBook.acquisitionLinks().map((link) => opdsFormatOfType(link.type)), ['epub', 'pdf'],
    'talebook: 两种格式的获取链接');
  assertEquals(taleBook.acquisitionLinks()[0].href, 'http://tale.example.com:8883/api/book/1.epub?from=opds',
    'talebook: 下载地址');
  assertTrue(taleBook.contentIsHtml && taleBook.displayText().indexOf('TAGS: 示例') >= 0,
    'talebook: xhtml 简介取到内层文本');

  // ---- kavita.xml：多格式 acquisition 链接 ----
  const kavita = OpdsXmlParser.parseFeed(fixture('kavita.xml'), 'http://kavita.example.com/api/opds');
  const kavitaAcq = kavita.entries[0].acquisitionLinks();
  assertEquals(kavitaAcq.length, 3, 'kavita: 三个 acquisition 链接');
  assertEquals(kavitaAcq.map((link) => opdsFormatOfType(link.type)), ['epub', 'pdf', 'cbz'],
    'kavita: epub/pdf/cbz 格式映射');
  assertEquals(kavitaAcq[0].length, 2097152, 'kavita: 第一个链接的 length');
  assertEquals(kavitaAcq[1].length, 0, 'kavita: 缺 length 缺省 0');
  assertTrue(kavitaAcq.every((link) => link.acquisitionKind() === 'generic'),
    'kavita: acquisition kind 应为 generic');

  // ---- buy-entry.xml：Complete Catalog Entry，buy 链接、价格与间接获取 ----
  const buyEntry = OpdsXmlParser.parseEntry(fixture('buy-entry.xml'), 'http://shop.example.com/');
  assertEquals(buyEntry.title, '付费示例书', 'buy: 条目标题');
  assertEquals(buyEntry.summary, '一本需要购买的书', 'buy: 条目简介');
  const buyLinks = buyEntry.acquisitionLinks();
  assertEquals(buyLinks.length, 2, 'buy: buy 链接数');
  assertTrue(buyLinks.every((link) => link.acquisitionKind() === 'buy'),
    'buy: acquisitionKind 应为 buy');
  assertEquals(buyLinks[0].price, '12.99', 'buy: 美元价格');
  assertEquals(buyLinks[0].priceCurrency, 'USD', 'buy: 美元币种');
  assertEquals(buyLinks[0].indirectTypes, ['application/epub+zip'], 'buy: 间接获取类型');
  assertEquals(buyLinks[1].price, '45.00', 'buy: 人民币价格');
  assertEquals(buyLinks[1].priceCurrency, 'CNY', 'buy: 人民币币种');
  assertEquals(buyLinks[1].indirectTypes.length, 2, 'buy: 第二个链接的间接获取数');
  assertEquals(opdsFormatOfType('application/x-mobipocket-ebook'), 'mobi',
    'buy: mobi 格式映射（indirectTypes 内容）');

  // ---- broken.xml：损坏文档必须抛出含中文的可读错误 ----
  assertThrows(() => OpdsXmlParser.parseFeed(fixture('broken.xml'), 'http://opds.example.com/'),
    ['XML 解析失败', '不匹配'], 'broken: 标签不匹配应报错');
  assertThrows(() => OpdsXmlParser.parseFeed(
    '<feed xmlns="http://www.w3.org/2005/Atom"><title>截断的文档</title>', 'http://x.example/'),
    ['XML 解析失败', '未闭合'], 'broken: EOF 未闭合标签应报错');
  assertThrows(() => OpdsXmlParser.parseFeed(
    '<feed><link href="abc></feed>', 'http://x.example/'),
    ['XML 解析失败', '引号'], 'broken: 属性引号未闭合应报错');
  assertThrows(() => OpdsXmlParser.parseFeed('', 'http://x.example/'),
    ['XML 解析失败'], 'broken: 空文档应报错');
  assertThrows(() => OpdsXmlParser.parseEntry(fixture('calibre-root.xml'), 'http://x.example/'),
    ['XML 解析失败', 'entry'], 'broken: parseEntry 收到 feed 根应报错');
  assertThrows(() => OpdsXmlParser.parseSearchTemplate('<feed/>'),
    ['XML 解析失败', 'OpenSearch'], 'broken: parseSearchTemplate 收到 feed 根应报错');

  // ---- resolveUrl：URL 拼接规则 ----
  assertEquals(OpdsXmlParser.resolveUrl('http://a.example/x?y=1', 'http://b.example/z'),
    'http://a.example/x?y=1', 'resolveUrl: 绝对地址原样返回');
  assertEquals(OpdsXmlParser.resolveUrl('//cdn.example.com/cover.png', 'https://h.example/opds/'),
    'https://cdn.example.com/cover.png', 'resolveUrl: 协议相对沿用 base 协议');
  assertEquals(OpdsXmlParser.resolveUrl('/root.png', 'http://h.example/a/b'),
    'http://h.example/root.png', 'resolveUrl: 根相对路径');
  assertEquals(OpdsXmlParser.resolveUrl('c/d.png', 'http://h.example/a/b?x=1#f'),
    'http://h.example/a/c/d.png', 'resolveUrl: 同级相对路径忽略 base 查询与锚点');
  assertEquals(OpdsXmlParser.resolveUrl('../up.png', 'http://h.example/a/b/'),
    'http://h.example/a/up.png', 'resolveUrl: 点段折叠');
  assertEquals(OpdsXmlParser.resolveUrl('?q=1', 'http://h.example/a/b'),
    'http://h.example/a/b?q=1', 'resolveUrl: 仅查询串替换');
  assertEquals(OpdsXmlParser.resolveUrl('#frag', 'http://h.example/a/b'),
    'http://h.example/a/b#frag', 'resolveUrl: 仅锚点追加');
  assertEquals(OpdsXmlParser.resolveUrl('book/1.epub', ''),
    'book/1.epub', 'resolveUrl: 无 base 时保持原样');

  // ---- 行内补充用例：baseUrl 回落、数字实体、属性实体、未知内容容忍、空 feed ----
  const fallbackFeed = OpdsXmlParser.parseFeed(
    '<feed xmlns="http://www.w3.org/2005/Atom"><entry><title>回落</title>' +
    '<link rel="http://opds-spec.org/acquisition" type="application/epub+zip" href="book/1.epub"/>' +
    '</entry></feed>', 'http://fallback.example/base/');
  assertEquals(fallbackFeed.entries[0].acquisitionLinks()[0].href,
    'http://fallback.example/base/book/1.epub',
    'inline: 无 xml:base 时 href 应回落到 parse 传入的 baseUrl');

  const entityFeed = OpdsXmlParser.parseFeed(
    '<feed><title>A&#66;C&#x44;</title><weird attr="1">忽略我</weird>' +
    '<link rel="search" type="application/opensearchdescription+xml" href="s?a=1&amp;b=2"/></feed>',
    'http://h.example/opds/');
  assertEquals(entityFeed.title, 'ABCD', 'inline: 十进制与十六进制数字引用应解码');
  assertEquals(entityFeed.links[0].href, 'http://h.example/opds/s?a=1&b=2',
    'inline: 属性值里的 &amp; 应解码后参与拼接');
  assertEquals(entityFeed.entries.length, 0, 'inline: 未知子元素应忽略');

  const emptyFeed = OpdsXmlParser.parseFeed('<feed xmlns="http://www.w3.org/2005/Atom"/>',
    'http://h.example/');
  assertEquals(emptyFeed.entries.length, 0, 'inline: 空 feed 条目数为 0');
  assertEquals(emptyFeed.totalResults, -1, 'inline: 缺 totalResults 时为 -1');
  assertEquals(emptyFeed.itemsPerPage, -1, 'inline: 缺 itemsPerPage 时为 -1');
  assertTrue(emptyFeed.isNavigationFeed(), 'inline: 空 feed 按导航 feed 处理');

  // ---- BookOrbit：目录在 /api/v1/opds，链接是站点根相对路径，EPUB 下载链接带 selection ----
  const orbitFeed = OpdsXmlParser.parseFeed(
    '<feed xmlns="http://www.w3.org/2005/Atom" xmlns:opensearch="http://a9.com/-/spec/opensearch/1.1/">' +
    '<link rel="search" href="/api/v1/opds/search.opds" type="application/opensearchdescription+xml"/>' +
    '<link rel="search" href="/api/v1/opds/catalog?q={searchTerms}" type="application/atom+xml" title="Search"/>' +
    '<link rel="next" href="/api/v1/opds/catalog?page=2" ' +
    'type="application/atom+xml;profile=opds-catalog;kind=acquisition"/>' +
    '<opensearch:totalResults>120</opensearch:totalResults>' +
    '<entry><title>一本书</title>' +
    '<link rel="http://opds-spec.org/image" href="/api/v1/opds/7/cover?t=1.abc" type="image/jpeg"/>' +
    '<link rel="http://opds-spec.org/acquisition" href="/api/v1/opds/7/download?fileId=11&amp;selection=AAA.bbb" ' +
    'type="application/epub+zip" title="EPUB"/>' +
    '<link rel="http://opds-spec.org/acquisition" href="/api/v1/opds/7/download?fileId=12" ' +
    'type="application/vnd.amazon.ebook" title="AZW3"/>' +
    '<link rel="http://opds-spec.org/acquisition" href="/api/v1/opds/7/download?fileId=13" ' +
    'type="application/kepub+zip" title="KEPUB"/>' +
    '<link rel="http://opds-spec.org/acquisition" href="/api/v1/opds/7/download?fileId=14" ' +
    'type="audio/mp4" title="M4B"/>' +
    '</entry></feed>', 'https://books.example.com/api/v1/opds/catalog');
  const orbitLinks = orbitFeed.entries[0].acquisitionLinks();
  assertEquals(orbitLinks.map((link) => opdsFormatOfType(link.type)), ['epub', 'azw3', 'epub', ''],
    'bookorbit: EPUB、AZW3、KEPUB 可识别，音频不识别');
  assertEquals(orbitLinks[0].href, 'https://books.example.com/api/v1/opds/7/download?fileId=11&selection=AAA.bbb',
    'bookorbit: 下载链接保留 selection');
  assertEquals(orbitFeed.nextLink().href, 'https://books.example.com/api/v1/opds/catalog?page=2',
    'bookorbit: 下一页链接');
  assertEquals(orbitFeed.totalResults, 120, 'bookorbit: totalResults');
  assertEquals(orbitFeed.entries[0].artworkImage(), 'https://books.example.com/api/v1/opds/7/cover?t=1.abc',
    'bookorbit: 封面地址带令牌');

  // ---- 书库入口候选地址 ----
  assertEquals(opdsCatalogCandidates('https://books.example.com'),
    ['https://books.example.com', 'https://books.example.com/opds/', 'https://books.example.com/opds',
      'https://books.example.com/api/v1/opds'], 'candidates: 站点根地址');
  assertEquals(opdsCatalogCandidates('https://books.example.com/opds'),
    ['https://books.example.com/opds', 'https://books.example.com/opds/', 'https://books.example.com/api/v1/opds'],
    'candidates: 填了 /opds 时补 /api/v1/opds');
  assertEquals(opdsCatalogCandidates('https://books.example.com/api/v1/opds'),
    ['https://books.example.com/api/v1/opds', 'https://books.example.com/api/v1/opds/'],
    'candidates: 已是 /api/v1/opds 时不再补');
  assertEquals(opdsCatalogCandidates('https://books.example.com/opds?x=1'),
    ['https://books.example.com/opds?x=1'], 'candidates: 带查询串的地址只试原样');

  // ---- 书籍身份用的获取链接 ----
  assertEquals(opdsIdentityHref('https://b.example/api/v1/opds/7/download?fileId=11&selection=AAA.bbb'),
    'https://b.example/api/v1/opds/7/download?fileId=11', 'identity: 去掉 selection');
  assertEquals(opdsIdentityHref('https://b.example/api/v1/opds/7/download?fileId=11&variant=original&selection=A'),
    'https://b.example/api/v1/opds/7/download?fileId=11&variant=original', 'identity: 保留 variant');
  assertEquals(opdsIdentityHref('https://b.example/api/v1/opds/7/download?selection=A'),
    'https://b.example/api/v1/opds/7/download', 'identity: 只有 selection 时连问号一起去掉');
  assertEquals(opdsIdentityHref('https://b.example/api/v1/opds/7/download?fileId=12'),
    'https://b.example/api/v1/opds/7/download?fileId=12', 'identity: 没有 selection 时原样');
  assertEquals(opdsIdentityHref('https://c.example/get/epub/5/lib?selection=A'),
    'https://c.example/get/epub/5/lib?selection=A', 'identity: 其他书库的链接原样');

  // ---- BookOrbit：地址换算 ----
  assertEquals(orbit.bookOrbitCatalogUrl('https://books.example.com/'),
    'https://books.example.com/api/v1/opds', 'orbit: 站点地址补出目录地址');
  assertEquals(orbit.bookOrbitCatalogUrl('https://books.example.com/opds'),
    'https://books.example.com/api/v1/opds', 'orbit: 填了 /opds 也换成接口下的目录');
  assertEquals(orbit.bookOrbitCatalogUrl('https://books.example.com/lib/api/v1/opds/'),
    'https://books.example.com/lib/api/v1/opds', 'orbit: 已是目录地址时原样（子路径部署）');
  assertEquals(orbit.bookOrbitSyncUrl('https://books.example.com/api/v1/opds'),
    'https://books.example.com/api/v1/koreader', 'orbit: 目录地址换出同步地址');
  assertEquals(orbit.bookOrbitSyncUrl('http://192.168.1.5:3000'),
    'http://192.168.1.5:3000/api/v1/koreader', 'orbit: 站点地址换出同步地址');
  assertEquals(orbit.bookOrbitSiteUrl('https://books.example.com/api/v1/opds'),
    'https://books.example.com', 'orbit: 目录地址还原成站点地址');
  assertEquals(orbit.bookOrbitSiteUrl(' https://books.example.com/ '),
    'https://books.example.com', 'orbit: 站点地址去掉首尾空白和尾斜杠');
  assertEquals(orbit.bookOrbitCatalogUrl(''), '', 'orbit: 空地址不补');

  // ---- BookOrbit：文件指纹取样位置（KOReader partial MD5）----
  assertEquals(orbit.bookOrbitHashOffsets(0), [], 'orbit: 空文件不取样');
  assertEquals(orbit.bookOrbitHashOffsets(1024), [0], 'orbit: 刚好 1K 只读开头');
  assertEquals(orbit.bookOrbitHashOffsets(5000), [0, 1024, 4096], 'orbit: 起点到文件末尾就停');
  const fullOffsets = orbit.bookOrbitHashOffsets(4 * 1024 * 1024 * 1024);
  assertEquals(fullOffsets.length, 12, 'orbit: 大文件取 12 段');
  assertEquals(fullOffsets[11], 1024 * 1024 * 1024, 'orbit: 最后一段在 1G 处');

  // ---- BookOrbit：全书比例与章内位置互换 ----
  const startsOf = (weights) => contentScale.fromWeights(weights);
  assertEquals(orbit.bookOrbitFraction(2, 0.5, 10), 0.25, 'orbit: 没有起点表时各章等权');
  assertEquals(orbit.bookOrbitFraction(1, 0.5, 3, startsOf([100, 200, 700])), 0.2, 'orbit: 按内容多少折算');
  assertEquals(orbit.bookOrbitFraction(1, 0.5, 3, startsOf([0, 200, 800])), 0.1, 'orbit: 封面没有字不影响其他章');
  assertEquals(startsOf([100, -1, 700]), [], 'orbit: 有一章不知道就没有起点表');
  assertEquals(startsOf([0, 0]), [], 'orbit: 全是空章没有起点表');
  assertEquals(orbit.bookOrbitFraction(1, 0.5, 4, startsOf([100, 200, 700])), 0.375, 'orbit: 章数对不上就按等权');
  assertEquals(orbit.bookOrbitFraction(9, 1, 10), 1, 'orbit: 读完是 1');
  assertEquals(orbit.bookOrbitFraction(0, 0, 0), 0, 'orbit: 没有目录时是 0');
  const equal = orbit.bookOrbitPosition(0.25, 10);
  assertEquals([equal.chapterIndex, equal.chapterRatio], [2, 0.5], 'orbit: 等权时由比例找回章内位置');
  const weighted = orbit.bookOrbitPosition(0.2, 3, startsOf([100, 200, 700]));
  assertEquals([weighted.chapterIndex, Math.round(weighted.chapterRatio * 1000)], [1, 500],
    'orbit: 按内容由比例找回章内位置');
  const border = orbit.bookOrbitPosition(0.3, 4, startsOf([100, 200, 0, 700]));
  assertEquals([border.chapterIndex, border.chapterRatio], [1, 1], 'orbit: 交界处算前一章末尾');
  const end = orbit.bookOrbitPosition(1, 3, startsOf([100, 200, 700]));
  assertEquals([end.chapterIndex, end.chapterRatio], [2, 1], 'orbit: 读完落在最后一章末尾');
  const endEqual = orbit.bookOrbitPosition(1, 4);
  assertEquals([endEqual.chapterIndex, endEqual.chapterRatio], [3, 1], 'orbit: 等权读完落在最后一章末尾');
  const uneven = startsOf([5, 900, 31, 0, 2000, 12, 300]);
  for (const fraction of [0, 0.013, 0.37, 0.5, 0.999]) {
    const position = orbit.bookOrbitPosition(fraction, 7, uneven);
    const back = orbit.bookOrbitFraction(position.chapterIndex, position.chapterRatio, 7, uneven);
    assertTrue(Math.abs(back - fraction) < 1e-9, `orbit: 比例 ${fraction} 来回换算后变成 ${back}`);
  }

  // ---- BookOrbit：推给书库的章内位置 ----
  assertEquals(orbit.bookOrbitPageRatio(0, 1, 1, false), 0.5, 'orbit: 只有一页的章取中间');
  assertEquals(orbit.bookOrbitPageRatio(9, 1, 10, false), 0.95, 'orbit: 章末一页不落到下一章');
  assertEquals(orbit.bookOrbitPageRatio(9, 1, 10, true), 1, 'orbit: 全书最后一页算读完');
  assertEquals(orbit.bookOrbitPageRatio(8, 2, 10, false), 0.9, 'orbit: 双页取两页中间');
  assertEquals(orbit.bookOrbitPageRatio(0, 1, 0, true), 0, 'orbit: 还没有页数');

  // ---- BookOrbit：要不要提示、算不算动过 ----
  assertTrue(orbit.bookOrbitIsAhead(0.62, 0.4, 20), 'orbit: 书库明显靠后要提示');
  assertTrue(!orbit.bookOrbitIsAhead(0.402, 0.4, 20), 'orbit: 差一点不提示');
  assertTrue(!orbit.bookOrbitIsAhead(0.3, 0.4, 20), 'orbit: 书库靠前不提示');
  assertTrue(orbit.bookOrbitIsAhead(0.402, 0.4, 700), 'orbit: 长书里不到半个百分点也有一章多，要提示');
  assertTrue(!orbit.bookOrbitIsAhead(0.4005, 0.4, 700), 'orbit: 长书里差不到半章不提示');
  assertTrue(orbit.bookOrbitMoved(0.4002, 0.4, 700), 'orbit: 长书里翻了一页多要推');
  assertTrue(!orbit.bookOrbitMoved(0.400001, 0.4, 700), 'orbit: 同一处不重推');

  // ---- BookOrbit：认出本机旧版推的进度 ----
  // 旧版：有一章没有字就按章等权，章内取页尾；字数齐全时按字数。
  assertTrue(orbit.bookOrbitIsLegacyPush(0.4350, 300, 0.6, 691, []), 'orbit: 旧版按章等权推的');
  assertTrue(orbit.bookOrbitIsLegacyPush(0.4350, 300, 0.6, 691, new Array(691).fill(9).fill(0, 0, 1)),
    'orbit: 封面没有字时旧版也按章等权');
  assertTrue(orbit.bookOrbitIsLegacyPush(0.2, 1, 0.5, 3, [100, 200, 700]), 'orbit: 旧版按字数推的');
  assertTrue(!orbit.bookOrbitIsLegacyPush(0.5038, 300, 0.6, 691, []), 'orbit: 别的位置不是旧版推的');
  assertTrue(!orbit.bookOrbitIsLegacyPush(-1, 0, 0, 691, []), 'orbit: 书库里没有进度');

  // ---- BookOrbit：EPUB 按内文文件大小折算，要和它网页阅读器的算法一致 ----
  // 下面是 foliate-js SectionProgress 的算法：不在阅读顺序里（linear="no"）的文件不占比例。
  const foliate = (files) => {
    const sizes = files.map((file) => file.linear && file.size > 0 ? file.size : 0);
    const total = sizes.reduce((a, b) => a + b, 0);
    return (index, inside) => (sizes.slice(0, index).reduce((a, b) => a + b, 0) + inside * sizes[index]) / total;
  };
  const files = [{ path: 'cover', size: 300, linear: true }, { path: 'notes', size: 5000, linear: false },
    { path: 'a', size: 9000, linear: true }, { path: 'a2', size: 1000, linear: true },
    { path: 'big', size: 40000, linear: true }, { path: 'last', size: 700, linear: true }];
  const orbitOf = foliate(files);
  const scaleFiles = files.map((file) => ({ path: file.path, size: file.linear ? file.size : 0 }));
  // a2 没有目录条目，并进 a 那一章；big 一个文件里有两章，第二章从文件的四分之一处开始。
  const starts = epubScale.starts(scaleFiles, [{ path: 'cover', ratio: 0 }, { path: 'a', ratio: 0 },
    { path: 'big', ratio: 0 }, { path: 'big', ratio: 0.25 }, { path: 'last', ratio: 0 }]);
  const near = (actual, expected, label) => assertTrue(Math.abs(actual - expected) < 1e-12,
    `${label}\n    实际: ${actual}\n    期望: ${expected}`);
  near(orbit.bookOrbitFraction(0, 0.5, 5, starts), orbitOf(0, 0.5), 'epub: 封面');
  near(orbit.bookOrbitFraction(1, 0.45, 5, starts), orbitOf(2, 0.5), 'epub: 两个文件拼成的一章');
  near(orbit.bookOrbitFraction(3, 1 / 3, 5, starts), orbitOf(4, 0.5), 'epub: 一个文件里的第二章');
  near(orbit.bookOrbitFraction(4, 1, 5, starts), 1, 'epub: 读完');
  const landed = orbit.bookOrbitPosition(orbitOf(4, 0.5), 5, starts);
  assertEquals([landed.chapterIndex, Math.round(landed.chapterRatio * 1000)], [3, 333], 'epub: 从书库的比例找回位置');
  assertEquals(epubScale.starts([{ path: 'x', size: 0 }], [{ path: 'x', ratio: 0 }]), [], 'epub: 没有大小就不用');
  assertEquals(epubScale.starts(scaleFiles, [{ path: 'gone', ratio: 0 }]), [], 'epub: 对不上文件就不用');

  // ---- BookOrbit：两种登录方式下的同一个文件 ----
  assertEquals(bookOrbitFileKey('https://b.example/api/v1/opds/7/download?fileId=11&selection=AAA.bbb'),
    'bookorbit-file:11', 'file: OPDS 链接按文件编号认');
  assertEquals(bookOrbitFileKey('https://b.example/api/v1/opds/7/download?fileId=11&variant=original&selection=A'),
    'bookorbit-file:11', 'file: original 就是文件本身');
  assertEquals(bookOrbitFileKey('https://b.example/api/v1/opds/7/download?fileId=11&variant=kepub'),
    'bookorbit-file:11:kepub', 'file: 转换过的格式另算');
  assertEquals(bookOrbitFileKey('https://b.example/api/v1/books/files/11/download'),
    'bookorbit-file:11', 'file: 接口链接和 OPDS 链接认成同一个文件');
  assertEquals(bookOrbitFileKey('https://b.example/api/v1/opds/7/download?selection=A'), '', 'file: 没有文件编号认不出');
  assertEquals(bookOrbitFileKey('https://c.example/get/epub/5/lib?fileId=3'), '', 'file: 其他书库的链接不认');
  assertEquals(bookOrbitFileId('https://b.example/api/v1/opds/7/download?fileId=11&variant=kepub'), '11',
    'file: 取文件编号');
  assertEquals(bookOrbitFileId('https://c.example/a.epub'), '', 'file: 认不出时为空');

  // ---- BookOrbit：一本书跟哪个书库同步 ----
  assertEquals(opdsSiteOf('https://Books.Example.com/api/v1/opds'), 'books.example.com:443', 'site: https 补 443');
  assertEquals(opdsSiteOf('http://192.168.1.5:3000'), '192.168.1.5:3000', 'site: 保留写明的端口');
  assertEquals(opdsSiteOf('http://user:pw@nas.local/opds'), 'nas.local:80', 'site: 去掉账号部分');
  assertEquals(opdsSiteOf('/api/v1/opds/7/download'), '', 'site: 相对地址认不出');
  const syncServer = (id, kind, baseUrl, syncEnabled = true, enabled = true) =>
    Object.assign(new OpdsServerConfig(), { id, kind, baseUrl, syncEnabled, enabled });
  const syncIds = (servers, serverId, href) =>
    bookOrbitSyncServers(servers, serverId, href).map((server) => server.id).join(',');
  const orbitHref = 'http://nas.local:3000/api/v1/opds/7/download?fileId=11';
  const plainOpds = syncServer('plain', 'opds', 'http://nas.local:3000/api/v1/opds', false);
  const orbitWebSide = syncServer('orbit-web', 'bookorbit', 'http://nas.local:3000');
  const orbitOpdsSide = syncServer('orbit-opds', 'bookorbit', 'http://NAS.local:3000/');
  const orbitElsewhere = syncServer('orbit-other', 'bookorbit', 'https://books.example.com');
  assertEquals(syncIds([plainOpds, orbitElsewhere, orbitWebSide], 'orbit-web', orbitHref), 'orbit-web',
    'sync: 认下载它的 BookOrbit 书库');
  assertEquals(syncIds([syncServer('orbit-web', 'bookorbit', 'http://nas.local:3000', false), orbitOpdsSide],
    'orbit-web', orbitHref), '', 'sync: 下载它的书库关了同步就不同步');
  assertEquals(syncIds([syncServer('orbit-web', 'bookorbit', 'http://nas.local:3000', true, false), orbitOpdsSide],
    'orbit-web', orbitHref), '', 'sync: 下载它的书库停用了就不同步');
  assertEquals(syncIds([plainOpds, orbitElsewhere, orbitWebSide, orbitOpdsSide], 'plain', orbitHref),
    'orbit-web,orbit-opds', 'sync: 通用 OPDS 入口下载的书找同一个站的 BookOrbit 书库');
  assertEquals(syncIds([orbitElsewhere, orbitOpdsSide], 'deleted', orbitHref), 'orbit-opds',
    'sync: 原来的书库记录删掉后按站点找');
  assertEquals(syncIds([plainOpds, orbitElsewhere], 'plain', orbitHref), '', 'sync: 别的站的 BookOrbit 书库不认');
  assertEquals(syncIds([plainOpds, syncServer('orbit-web', 'bookorbit', 'http://nas.local:3000', false)],
    'plain', orbitHref), '', 'sync: 同站的 BookOrbit 书库没开同步不认');
  assertEquals(syncIds([plainOpds, orbitWebSide], 'plain', 'http://nas.local/api/v1/opds/7/download?fileId=11'), '',
    'sync: 端口不同不算同一个站');

  // ---- BookOrbit：网页账号的地址 ----
  assertEquals(orbit.bookOrbitSiteUrl('https://books.example.com/api/v1/libraries'),
    'https://books.example.com', 'web: 网页账号存的地址取回站点地址');
  assertEquals(orbit.bookOrbitCatalogUrl('https://books.example.com/api/v1/libraries'),
    'https://books.example.com/api/v1/opds', 'web: 换回 OPDS 账号时的目录地址');
  assertEquals(orbit.bookOrbitSyncUrl('https://books.example.com/lib/api/v1/libraries'),
    'https://books.example.com/lib/api/v1/koreader', 'web: 子路径下的同步地址');
  assertEquals(orbitWeb.bookOrbitLibrariesUrl('https://books.example.com/'),
    'https://books.example.com/api/v1/libraries', 'web: 站点地址补出入口');
  assertEquals(orbitWeb.bookOrbitLibrariesUrl('https://books.example.com/api/v1/opds'),
    'https://books.example.com/api/v1/libraries', 'web: OPDS 目录地址换成入口');
  assertEquals(orbitWeb.bookOrbitLoginUrl('http://192.168.1.5:3000'),
    'http://192.168.1.5:3000/api/v1/auth/login', 'web: 登录地址');
  assertEquals(orbitWeb.bookOrbitProgressUrl('https://books.example.com/api/v1/libraries', '42'),
    'https://books.example.com/api/v1/books/files/42/progress', 'web: 进度地址');

  // ---- BookOrbit：登录与令牌 ----
  assertEquals(JSON.parse(orbitWeb.bookOrbitLoginBody(' kai ', 'p w', 'Mate')),
    { username: 'kai', password: 'p w', clientKind: 'native', deviceLabel: 'Mate' }, 'web: 登录请求体');
  const issued = orbitWeb.bookOrbitTokensFromResponse(JSON.stringify({
    accessToken: 'A1', accessTokenExpiresAt: '2030-01-01T00:10:00.000Z',
    refreshToken: 'R1', refreshTokenExpiresAt: '2030-02-01T00:00:00.000Z', sessionId: 3, user: { id: 1 }
  }));
  assertEquals([issued.accessToken, issued.refreshToken, issued.accessExpiresAt, issued.refreshExpiresAt],
    ['A1', 'R1', Date.parse('2030-01-01T00:10:00.000Z'), Date.parse('2030-02-01T00:00:00.000Z')], 'web: 登录响应取令牌');
  assertEquals(orbitWeb.bookOrbitTokensFromResponse('{"accessToken":"A1"}'), null, 'web: 没有续期令牌的响应不算登录');
  assertEquals(orbitWeb.bookOrbitTokensFromResponse('<html>login</html>'), null, 'web: 回的是网页不算登录');
  const renewed = orbitWeb.bookOrbitTokensFromResponse('{"accessToken":"A2","accessTokenExpiresAt":"2030-01-01T00:20:00.000Z"}', issued);
  assertEquals([renewed.accessToken, renewed.refreshToken, renewed.refreshExpiresAt],
    ['A2', 'R1', issued.refreshExpiresAt], 'web: 续期响应没带新续期令牌时沿用旧的');
  const rotated = orbitWeb.bookOrbitTokensFromResponse('{"accessToken":"A3","refreshToken":"R2"}', issued);
  assertEquals([rotated.refreshToken, rotated.refreshExpiresAt], ['R2', 0], 'web: 续期令牌换新');
  const restored = orbitWeb.bookOrbitTokensFromSecret(orbitWeb.bookOrbitTokensToSecret(issued));
  assertEquals([restored.accessToken, restored.accessExpiresAt, restored.refreshToken, restored.refreshExpiresAt],
    [issued.accessToken, issued.accessExpiresAt, issued.refreshToken, issued.refreshExpiresAt], 'web: 令牌存取来回一致');
  assertEquals(orbitWeb.bookOrbitTokensFromSecret('hunter2'), null, 'web: 存的是 OPDS 密码时不当令牌');
  assertEquals(orbitWeb.bookOrbitTokensFromSecret(''), null, 'web: 没存过');
  const beforeExpiry = Date.parse('2030-01-01T00:00:00.000Z');
  assertTrue(issued.accessUsable(beforeExpiry), 'web: 访问令牌离到期还远时可用');
  assertTrue(!issued.accessUsable(Date.parse('2030-01-01T00:09:30.000Z')), 'web: 离到期不到一分钟就先换');
  assertTrue(issued.renewable(Date.parse('2030-01-15T00:00:00.000Z')), 'web: 续期令牌在有效期内');
  assertTrue(!issued.renewable(Date.parse('2030-02-02T00:00:00.000Z')), 'web: 续期令牌过期');
  assertTrue(orbitWeb.bookOrbitPasswordLoginEnabled('{"passwordLoginEnabled":true,"oidcProviders":[]}'), 'web: 允许密码登录');
  assertTrue(!orbitWeb.bookOrbitPasswordLoginEnabled('{"passwordLoginEnabled":false}'), 'web: 站点关了密码登录');
  assertTrue(orbitWeb.bookOrbitPasswordLoginEnabled('not json'), 'web: 认不出登录选项时照常登录');
  assertTrue(orbitWeb.bookOrbitLoginFailure(401, '{"message":"Invalid credentials"}').indexOf('账号或密码不对') === 0,
    'web: 密码不对');
  assertTrue(orbitWeb.bookOrbitLoginFailure(401,
    '{"message":"locked","errorCode":"ACCOUNT_LOCKED","retryAfterSeconds":130}').indexOf('约 3 分钟') > 0, 'web: 账号被锁');
  assertTrue(orbitWeb.bookOrbitLoginFailure(404, '').indexOf('没有找到 BookOrbit') > 0, 'web: 地址不对');

  // ---- BookOrbit：列表请求 ----
  const libraryRequest = orbitWeb.bookOrbitListRequest('https://b.example/api/v1/libraries/3/books?page=2&sort=title');
  assertEquals(libraryRequest.url, 'https://b.example/api/v1/libraries/3/books', 'web: 书库列表的请求地址');
  assertEquals(JSON.parse(libraryRequest.body),
    { pagination: { page: 2, size: 50 }, sort: [{ field: 'title', dir: 'asc' }] }, 'web: 书库列表的查询体');
  const defaultRequest = orbitWeb.bookOrbitListRequest('https://b.example/api/v1/books/query?page=0');
  assertEquals(JSON.parse(defaultRequest.body),
    { pagination: { page: 0, size: 50 }, sort: [{ field: 'addedAt', dir: 'desc' }] }, 'web: 默认按最近添加');
  const searchRequest = orbitWeb.bookOrbitListRequest('https://b.example/api/v1/books/query?page=0&q=%E4%B8%89%E4%BD%93%20II');
  assertEquals(searchRequest.url, 'https://b.example/api/v1/books/query', 'web: 搜索的请求地址');
  assertEquals(JSON.parse(searchRequest.body),
    { pagination: { page: 0, size: 50 }, q: '三体 II', sort: [] }, 'web: 搜索的查询体');
  assertEquals(orbitWeb.bookOrbitListRequest('https://b.example/api/v1/libraries'), null, 'web: 入口不是列表请求');
  assertEquals(orbitWeb.bookOrbitListRequest('https://b.example/api/v1/books/9'), null, 'web: 详情不是列表请求');

  // ---- BookOrbit：接口数据换成目录 ----
  const orbitLibraries = orbitWeb.bookOrbitLibrariesFeed(JSON.stringify([
    { id: 1, name: '小说', displayOrder: 0 }, { id: 2, name: '漫画', displayOrder: 1 }
  ]), 'https://b.example/api/v1/libraries');
  assertEquals(orbitLibraries.entries.map((entry) => [entry.title, entry.navigationLink().href]), [
    ['全部图书', 'https://b.example/api/v1/books/query?page=0'],
    ['小说', 'https://b.example/api/v1/libraries/1/books?page=0'],
    ['漫画', 'https://b.example/api/v1/libraries/2/books?page=0']
  ], 'web: 入口目录');
  assertTrue(orbitLibraries.isNavigationFeed(), 'web: 入口是导航目录');
  assertEquals(orbitLibraries.searchLink().href, 'https://b.example/api/v1/books/query?page=0&q={searchTerms}', 'web: 搜索模板');
  const orbitSingle = orbitWeb.bookOrbitLibrariesFeed('[{"id":5,"name":"书"}]', 'https://b.example/api/v1/libraries');
  assertEquals(orbitSingle.entries.map((entry) => entry.title), ['书'], 'web: 只有一个书库时不加“全部图书”');
  assertThrows(() => orbitWeb.bookOrbitLibrariesFeed('{"message":"nope"}', 'https://b.example/api/v1/libraries'),
    ['无法识别'], 'web: 书库列表内容不对');

  const orbitPageUrl = 'https://b.example/api/v1/libraries/1/books?page=0&sort=title';
  const orbitBooks = orbitWeb.bookOrbitBooksFeed(JSON.stringify({
    total: 120, page: 0, size: 50,
    items: [
      { id: 7, title: '三体', authors: ['刘慈欣'], seriesName: '地球往事', seriesIndex: 1, genres: ['科幻'], tags: ['x'],
        language: 'zh', publisher: '重庆出版社', hasCover: true, coverVersion: 'v 1', addedAt: '2026-01-01T00:00:00Z',
        updatedAt: null, subtitle: '第一部',
        files: [
          { id: 11, format: 'epub', role: 'primary', sizeBytes: 2048 },
          { id: 12, format: 'm4b', role: 'content', sizeBytes: 9 },
          { id: 13, format: 'jpg', role: 'cover', sizeBytes: 9 },
          { id: 14, format: 'azw3', role: 'content', sizeBytes: null }
        ] },
      { id: 8, title: null, authors: [], seriesName: null, seriesIndex: null, genres: [], tags: [], hasCover: false,
        files: [{ id: 21, format: 'pdf', role: 'primary', sizeBytes: 5 }] },
      { id: 9, title: '只有音频', authors: [], files: [{ id: 31, format: 'mp3', role: 'primary', sizeBytes: 5 }] }
    ]
  }), orbitPageUrl);
  assertEquals(orbitBooks.entries.map((entry) => entry.title), ['三体', '未命名'], 'web: 只有音频的书不列出');
  const orbitFirst = orbitBooks.entries[0];
  assertEquals([orbitFirst.displayAuthor(), orbitFirst.series, orbitFirst.categories, orbitFirst.language, orbitFirst.publisher, orbitFirst.summary],
    ['刘慈欣', '地球往事 #1', ['科幻'], 'zh', '重庆出版社', '第一部'], 'web: 图书条目的字段');
  assertEquals(orbitFirst.acquisitionLinks().map((link) => [link.href, link.type, link.length]), [
    ['https://b.example/api/v1/books/files/11/download', 'application/epub+zip', 2048],
    ['https://b.example/api/v1/books/files/14/download', 'application/vnd.amazon.ebook', 0]
  ], 'web: 可下载的文件（不含音频和封面）');
  assertEquals(orbitFirst.acquisitionLinks().map((link) => opdsFormatOfType(link.type)), ['epub', 'azw3'], 'web: 浏览页认得出格式');
  assertEquals(orbitFirst.artworkThumbnail(), 'https://b.example/api/v1/books/7/thumbnail?t=v%201', 'web: 封面缩略图');
  assertEquals(orbitFirst.alternateEntryLink().href, 'https://b.example/api/v1/books/7', 'web: 详情地址');
  assertEquals(orbitFirst.navigationLink(), null, 'web: 图书条目不当目录点开');
  assertEquals(orbitBooks.entries[1].artworkThumbnail(), '', 'web: 没封面的书不给封面地址');
  assertEquals(orbitBooks.nextLink().href, 'https://b.example/api/v1/libraries/1/books?page=1&sort=title', 'web: 下一页');
  assertEquals(orbitBooks.totalResults, 120, 'web: 总数');
  const orbitSortGroups = orbitBooks.facetGroups();
  assertEquals(orbitSortGroups.length, 1, 'web: 一组排序项');
  assertEquals(orbitSortGroups[0].links.map((link) => [link.title, link.activeFacet]),
    [['最近添加', false], ['书名', true], ['作者', false], ['最近阅读', false]], 'web: 排序项和当前选中');
  assertEquals(orbitSortGroups[0].links[3].href, 'https://b.example/api/v1/libraries/1/books?page=0&sort=read', 'web: 排序项的地址');
  const orbitLastPage = orbitWeb.bookOrbitBooksFeed('{"items":[{"id":1,"title":"a","files":[{"id":2,"format":"txt","role":"primary"}]}],"total":51,"page":1,"size":50}',
    'https://b.example/api/v1/books/query?page=1&q=a');
  assertEquals(orbitLastPage.nextLink(), null, 'web: 最后一页没有下一页');
  assertEquals(orbitLastPage.facetGroups().length, 0, 'web: 搜索结果不给排序项');
  assertThrows(() => orbitWeb.bookOrbitBooksFeed('[]', orbitPageUrl), ['无法识别'], 'web: 图书列表内容不对');
  const orbitDetail = orbitWeb.bookOrbitDetailEntry(JSON.stringify({
    id: 7, title: '三体', description: '<p>文化大革命如火如荼进行的同时……</p>',
    authors: [{ id: 1, name: '刘慈欣', sortName: null }], files: [{ id: 11, format: 'kepub', role: 'primary', sizeBytes: 1 }]
  }), 'https://b.example/api/v1/books/7');
  assertEquals([orbitDetail.displayAuthor(), orbitDetail.contentIsHtml, orbitDetail.displayText().indexOf('文化大革命') > 0],
    ['刘慈欣', true, true], 'web: 详情带简介');
  assertEquals(opdsFormatOfType(orbitDetail.acquisitionLinks()[0].type), 'epub', 'web: KEPUB 按 EPUB 读');

  // ---- BookOrbit：网页账号的进度 ----
  assertEquals(orbitWeb.bookOrbitProgressFromResponse('{"cfi":null,"percentage":0,"textUpdatedAt":null}').found, false,
    'web: 没读过的文件不算有进度');
  const orbitRead = orbitWeb.bookOrbitProgressFromResponse('{"cfi":"epubcfi(/6/4)","percentage":62.5,"textUpdatedAt":"2026-01-01T00:00:00Z"}');
  assertEquals([orbitRead.found, orbitRead.fraction], [true, 0.625], 'web: 百分数换成比例');
  assertEquals(orbitWeb.bookOrbitProgressFromResponse('oops'), null, 'web: 进度内容不对');
  assertEquals(JSON.parse(orbitWeb.bookOrbitProgressBody(0.123456)), { percentage: 12.3456 }, 'web: 推进度按百分数');
  assertEquals(JSON.parse(orbitWeb.bookOrbitProgressBody(2)), { percentage: 100 }, 'web: 比例封顶');
}

try {
  main();
} catch (error) {
  console.error(`OPDS parser check failed:\n- ${error.message}`);
  process.exit(1);
}
console.log(`OPDS parser check passed: 8 fixtures, ${assertions} assertions.`);
