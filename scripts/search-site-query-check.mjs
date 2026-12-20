// 搜索框里的“书名@源站”：只留这一站的结果；书名本身就带“@”时，这本书不能被当成别的站筛掉。
// 运行：node --experimental-strip-types scripts/search-site-query-check.mjs
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const context = vm.createContext({
  NativeSourceService: { isNative: () => false, siteOf: (book) => book.site || '' }, BookUrlResolver: { getVariableJson: () => '' }
});
const clean = (text) => text.replace(/^import [^;]*;\r?\n/gm, '').replace(/^export /gm, '');
vm.runInContext(stripTypeScriptTypes(clean(readEtsModule('core/book/SearchSiteQuery.ts'))), context);
const Query = vm.runInContext('SearchSiteQuery', context);
const source = readEtsModule('core/book/SearchCoordinator.ts');
const method = (name) => {
  const at = source.search(new RegExp(`^  (?:private )?${name}\\(`, 'm'));
  assert.ok(at >= 0, `SearchCoordinator 里没有 ${name}`);
  return source.slice(at, source.indexOf('\n  }', at) + 4).replace('private ', '');
};
const coordinator = vm.runInContext(stripTypeScriptTypes(`({${['keepSiteResults', 'namedAsTyped', 'resultSite', 'sourceSplitsSite',
  'normalizeSearchText', 'matchesExactSearch', 'filterSearchResults'].map(method).join(',')}})`), context);
Object.assign(coordinator, { chineseScript: null, recordSites: new Map(), searchBookKey: (book) => book.name,
  siteSplittingSources: new Map(), rankSearchBook: () => ({ titleTier: 1 }) });

const site = { bookSourceUrl: 'https://s.example', bookSourceName: '某聚合', searchUrl: '/s', jsLib: '' };
const names = (books) => Array.from(books, (book) => book.name);
function search(typed, books, exactMatch = false) {
  coordinator.siteQuery = Query.parse(typed);
  const keyword = coordinator.siteQuery ? coordinator.siteQuery.bookKeyword : typed;
  return names(coordinator.keepSiteResults(site, coordinator.filterSearchResults(books, keyword, { exactMatch })));
}

const found = [{ name: '最美的牛马', site: '番茄小说' }, { name: '最美的牛马', site: '起点' }, { name: '最美的牛马番外' }];
assert.deepEqual(search('最美的牛马@番茄', found), ['最美的牛马'], '只留番茄的');
const literal = [{ name: 'X@Y', site: '起点' }, { name: '新版 X＠Y' }, { name: 'X', site: '起点' }, { name: 'X', site: 'Y站' }];
assert.deepEqual(search('X@Y', literal), ['X@Y', '新版 X＠Y', 'X'], '书名里就有整串的留下，别的站的 X 去掉');
assert.deepEqual(search('X@Y', literal, true), ['X@Y', 'X'], '精准搜索也认书名里的整串');
assert.equal(coordinator.matchesExactSearch('x@y', '', 'x', {}), true);
assert.equal(coordinator.matchesExactSearch('x@yz', '', 'x', {}), false);
coordinator.siteQuery = null;
assert.equal(coordinator.matchesExactSearch('x@y', '', 'x', {}), false, '没写源站时照旧只比书名');
console.log('search-site-query-check: ok');
