// node scripts/result-cover-ready-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { projectRoot } from './lib/ets-module-staging.mjs';
const read = file => fs.readFileSync(`${projectRoot}/entry/src/main/ets/${file}`, 'utf8');
const context = vm.createContext({ ExploreRankStyle: { LAYOUT_RANK: 'rank', LIST_MODE_RANK_COMPACT: 'rankCompact' }, console, clearTimeout() {},
  SearchBook: class {}, Book: class { coverUrl = ''; customCoverUrl = ''; }, CoverGallerySnapshot: class {},
  BookIdentity: { keyOfBook: b => `${b.origin}:${b.bookUrl}` },
  CoverUrlNormalizer: { normalize: url => url || '' },
  CoverGallerySettings: { replaceOnlyAlbumCovers: (_book, _dark, gallery) =>
    !gallery.replaceAlbum || gallery.albumMix || (gallery.applyScope === 'books' && gallery.targetBooksRaw !== 'book') ? [] :
      (gallery.albumsRaw ? ['album-a', 'album-b'] : []) },
  ThemeBookCoverSettings: { enabled: (_dark, enabled) => enabled, covers: () => ['theme-a', 'theme-b'],
    enabledFor: (_book, _dark, _enabled, gallery) => gallery.fallback === 'theme',
    frame: () => 'frame', frameIf: (_dark, enabled) => enabled ? 'frame' : '', frameEnabledFromStorage: () => false,
    interval: () => 3500 },
  AppDatabase: { getInstance: () => ({ initWithContext: async () => {}, getBookSource: async () => ({ bookInfoRule: { coverUrl: 'img' } }) }) },
  SearchBookShelfHelper: { findShelfBookByKey: async () => null,
    keyOf: b => `${b.origin}:${b.bookUrl}`, isInShelf: () => false },
  fileUri: { getUriFromPath: path => `file://${path}` },
  fs: { access: async () => true },
});
let details = 0, files = [], sourcesReleased = 0, pixelsReleased = 0;
context.WebBookService = class { setSourceInteraction() { return this; } async getBookInfo(_source, book) { details++; return { ...book, coverUrl: 'detail-cover' }; } };
context.BookCoverResolver = { sourceCovers: b => b.coverUrl ? [b.coverUrl] : [],
  prepareFile: async (_ctx, cover) => { files.push(cover); return cover ? `/cache/${cover}` : ''; } };
context.image = { createImageSource: path => ({
  createPixelMap: async () => { if (path.includes('broken')) throw Error('corrupt image'); return { release: async () => { pixelsReleased++; } }; },
  release: async () => { sourcesReleased++; }
}) };
const utility = read('utils/ResultCoverPreparation.ets').replace(/^import .*;\r?\n/gm, '').replace(/export class /g, 'class ');
vm.runInContext(stripTypeScriptTypes(utility), context);
const prepare = vm.runInContext('ResultCoverPreparation', context);
const Options = vm.runInContext('ResultCoverOptions', context);
const Ready = vm.runInContext('PreparedResultCover', context);
const book = { origin: 'source', bookUrl: 'book', name: '测试书', author: '作者', coverUrl: '' };
let opts = new Options();
opts.useBookshelf = true; opts.themeEnabled = true; opts.frameEnabled = true;
let ready = await prepare.prepare({}, book, opts);
assert.equal(ready.firstImage, 'file:///cache/theme-a');
assert.equal(ready.frame, 'file:///cache/frame');
opts.frameEnabled = false;
ready = await prepare.prepare({}, book, opts);
assert.equal(ready.firstImage, 'file:///cache/theme-a');
assert.equal(ready.frame, '', 'theme covers can go without the frame');
assert.equal(details, 0, 'theme cover never waits for source detail lookup');
opts.themeEnabled = false; opts.gallery.albumsRaw = 'album'; opts.gallery.replaceAlbum = true;
ready = await prepare.prepare({}, book, opts);
assert.equal(ready.firstImage, 'file:///cache/album-a');
assert.equal(details, 0, 'an album that replaces every cover skips the source fetch');
opts.gallery.applyScope = 'books'; opts.gallery.targetBooksRaw = 'other';
ready = await prepare.prepare({}, book, opts);
assert.equal(ready.firstImage, 'file:///cache/detail-cover');
assert.equal(details, 1, 'out-of-scope album respects the configured book selection');
opts = new Options();
const before = files.length;
ready = await prepare.prepare({}, { ...book, coverUrl: 'broken' }, opts);
assert.equal(ready.firstImage, '', 'a URL alone is insufficient: undecodable image becomes final fallback');
assert.equal(files.length, before + 1);
context.AppDatabase.getInstance = () => ({ initWithContext: async () => {}, getBookSource: async () => ({ bookInfoRule: { coverUrl: '' } }) });
ready = await prepare.prepare({}, book, opts);
assert.equal(ready.covers.length, 0);
assert.equal(details, 1, 'no detail cover rule confirms absence without another network request');
assert.equal(sourcesReleased, pixelsReleased + 1, 'decode failures release the source as well; bitmaps are not retained per result');
const albumOptions = new Options();
albumOptions.useBookshelf = true;
context.CoverGallerySettings.replaceOnlyAlbumCovers = () => ['broken-album'];
ready = await prepare.prepare({}, { ...book, coverUrl: 'source-fallback' }, albumOptions);
assert.equal(ready.firstImage, 'file:///cache/source-fallback', 'broken album falls back to source when allowed');
albumOptions.gallery.replaceAlbum = true;
const previousFiles = files.length;
ready = await prepare.prepare({}, { ...book, coverUrl: 'source-fallback' }, albumOptions);
assert.equal(ready.firstImage, '');
assert.ok(!files.slice(previousFiles).includes('source-fallback'), 'replace-with-album preference is respected');
// 没有封面的书用主题封面兜底：先确认书源也给不出封面，再用主题封面和书框。
const fallbackOptions = new Options();
fallbackOptions.useBookshelf = true; fallbackOptions.gallery.fallback = 'theme'; fallbackOptions.frameEnabled = true;
context.CoverGallerySettings.replaceOnlyAlbumCovers = () => [];
ready = await prepare.prepare({}, book, fallbackOptions);
assert.equal(ready.firstImage, 'file:///cache/theme-a', 'coverless result falls back to the theme cover');
assert.equal(ready.themeCover, true);
assert.equal(ready.frame, 'file:///cache/frame');
ready = await prepare.prepare({}, { ...book, coverUrl: 'own-cover' }, fallbackOptions);
assert.equal(ready.firstImage, 'file:///cache/own-cover', 'a book with its own cover keeps it');
assert.equal(ready.themeCover, false);
assert.equal(ready.frame, 'file:///cache/frame', 'the theme frame also wraps the own cover of a book');
opts.showCover = false;
const filesBeforeDisabled = files.length;
await prepare.prepare({}, book, opts);
assert.equal(files.length, filesBeforeDisabled, 'hidden covers need no preparation');

// Exercise the actual component queue with slow, out-of-order and stale completions.
const listSource = read('components/book/SearchBookResultList.ets');
function methods(names) {
  return vm.runInContext(stripTypeScriptTypes(`({${names.map(name => {
    const start = listSource.indexOf(`  ${name}(`); assert.ok(start >= 0, name);
    return listSource.slice(start, listSource.indexOf('\n  }', start) + 4);
  }).join(',')}})`), context);
}
prepare.options = () => ({ showCover: true });
prepare.signature = b => `${b.bookUrl}:${b.coverUrl}`;
const list = methods(['onBooksChanged', 'resultBook', 'itemKey', 'listItemKey', 'safeText', 'requestResultCovers',
  'publishReadyResults', 'scheduleEndFillTrim', 'usesPodium', 'drainCoverQueue', 'aboutToAppear', 'aboutToDisappear']);
let visible = [], tasks = new Map(), admitted = [];
Object.assign(list, { books: [], resultBooks: new Map(), readyCoverUrls: new Map(), tagCache: new Map(),
  preparedCovers: new Map(), preparedSignatures: new Map(), pendingCovers: new Map(), runningCovers: new Set(),
  activeCoverTasks: 0, coverGeneration: 0, coverMounted: true, gridPageActive: true, layoutMode: 'grid', podiumKeys: [], endFill: 0,
  shelfBookKeys: [], gridAlignTimer: -1, coverCache: { covers: new Map(), signatures: new Map() },
  orderedReveal: false, resultSeenAt: new Map(), revealedKeys: new Set(), shownBeforeMount: new Set(), revealTimer: -1,
  dataSource: { replace: keys => { visible = Array.from(keys); } },
  onResultReady: b => admitted.push(b.bookUrl),
  prepareResultCover: b => new Promise((resolve, reject) => tasks.set(b.bookUrl, { resolve, reject })) });
const results = Array.from({ length: 8 }, (_, i) => ({ ...book, bookUrl: String(i), coverUrl: `url-${i}` }));
list.books = results; list.onBooksChanged();
assert.equal(tasks.size, 6, 'cover work is concurrency bounded');
assert.deepEqual(visible, [], 'no per-book placeholders while image preparation is pending');
const flush = async () => { for (let i = 0; i < 12; i++) await Promise.resolve(); };
const complete = (id, uri) => { const c = new Ready(); c.firstImage = uri; c.covers = [uri]; tasks.get(id).resolve(c); };
complete('2', 'decoded-2'); await flush();
assert.deepEqual(visible, ['source:2'], 'one slow cover cannot block another completed book');
assert.equal(tasks.has('6'), true, 'completion drains the next queued book');
list.books = results.filter(b => b.bookUrl !== '0'); list.onBooksChanged();
complete('0', 'old'); await flush();
assert.ok(!visible.includes('source:0'), 'removed result never returns after its download completes');
tasks.get('1').reject(Error('failed')); await flush();
assert.equal(list.preparedCovers.get('source:1').firstImage, '', 'terminal failure admits a final fallback');
list.books = list.books.map(b => b.bookUrl === '2' ? { ...b, coverUrl: 'updated' } : b);
list.onBooksChanged();
assert.equal(list.preparedCovers.get('source:2').firstImage, 'decoded-2', 'visible cover stays while replacement prepares');
complete('2', 'decoded-updated'); await flush();
assert.equal(list.preparedCovers.get('source:2').firstImage, 'decoded-updated');
assert.equal(admitted.filter(id => id === '2').length, 1, 'metadata/cover updates do not replay admission');
list.aboutToDisappear();
const snapshot = visible.slice();
complete('3', 'late'); await flush();
assert.deepEqual(visible, snapshot, 'unmounted page ignores late cover completion');
assert.equal(list.pendingCovers.size, 0, 'unmount discards queued work');
const remount = { ...list, books: list.books.filter(b => b.bookUrl === '2'),
  resultBooks: new Map(), preparedCovers: new Map(), preparedSignatures: new Map(),
  pendingCovers: new Map(), runningCovers: new Set(), activeCoverTasks: 0,
  prepareResultCover() { assert.fail('warm remount must not prepare the same cover again'); }
};
remount.aboutToAppear();
assert.equal(remount.preparedCovers.get('source:2').firstImage, 'decoded-updated');
assert.equal(remount.pendingCovers.size, 0);
assert.deepEqual(visible, ['source:2'], 'warm category immediately publishes its prepared result');

// Fixed-order lists (explore) reveal in source order: a ready cover behind a pending one waits instead of cutting in.
const timers = [];
context.setTimeout = fn => { timers.push(fn); return timers.length; };
context.ORDERED_REVEAL_WAIT_MS = 800;
const ordered = methods(['onBooksChanged', 'resultBook', 'itemKey', 'listItemKey', 'safeText', 'requestResultCovers',
  'publishReadyResults', 'scheduleEndFillTrim', 'usesPodium', 'orderedReadyKeys', 'drainCoverQueue']);
visible = []; tasks = new Map(); admitted = [];
Object.assign(ordered, { books: [], resultBooks: new Map(), readyCoverUrls: new Map(), tagCache: new Map(),
  preparedCovers: new Map(), preparedSignatures: new Map(), pendingCovers: new Map(), runningCovers: new Set(),
  activeCoverTasks: 0, coverGeneration: 0, coverMounted: true, gridPageActive: true, layoutMode: 'grid', podiumKeys: [], endFill: 0,
  shelfBookKeys: [], coverCache: null,
  orderedReveal: true, resultSeenAt: new Map(), revealedKeys: new Set(), shownBeforeMount: new Set(), revealTimer: -1,
  dataSource: { replace: keys => { visible = Array.from(keys); } },
  onResultReady: b => admitted.push(b.bookUrl),
  prepareResultCover: b => new Promise((resolve, reject) => tasks.set(b.bookUrl, { resolve, reject })) });
ordered.books = Array.from({ length: 4 }, (_, i) => ({ ...book, bookUrl: `o${i}`, coverUrl: `ou-${i}` }));
ordered.onBooksChanged();
complete('o1', 'd1'); complete('o2', 'd2'); await flush();
assert.deepEqual(visible, [], 'later covers wait behind the first pending one');
assert.ok(timers.length > 0, 'a wait deadline is scheduled for the blocking cover');
complete('o0', 'd0'); await flush();
assert.deepEqual(visible, ['source:o0', 'source:o1', 'source:o2'], 'results appear in source order');
assert.deepEqual(admitted, ['o0', 'o1', 'o2'], 'arrival animation follows display order');
ordered.resultSeenAt.set('source:o3', Date.now() - 1000);
ordered.publishReadyResults();
assert.deepEqual(visible, ['source:o0', 'source:o1', 'source:o2', 'source:o3'],
  'a stalled cover is shown after the wait instead of blocking the rest');
complete('o3', 'd3'); await flush();
assert.equal(admitted.filter(id => id === 'o3').length, 1, 'a late cover does not replay admission');
console.log('PASS ready covers: theme/album priority, scope, detail fallback, decode validation/release, bounded concurrency, independent admission, failures, replacements and stale completions');
