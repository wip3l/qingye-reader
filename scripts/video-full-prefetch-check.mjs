// 看剧“缓冲整集”：下一集整集存到本机后的续播、存不了时不反复重下、切换档位、换到流量网络、地址过期，
// 以及哪些 m3u8 不能整集存。运行：node --experimental-strip-types scripts/video-full-prefetch-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = (name) => fs.readFileSync(new URL('../entry/src/main/ets/' + name, import.meta.url), 'utf8');
const clean = (text) => text.replace(/^import\s+[\s\S]*?from\s+['"][^'"]+['"];?\r?\n/gm, '').replace(/^export /gm, '');
const page = read('pages/VideoPlayer.ets');
const between = (from, to) => page.slice(page.indexOf(from), page.indexOf(to));
const constants = [...page.matchAll(/^const [A-Z_]+: (?:number|string|number\[\]|string\[\]) = [^;]+;/gm)]
  .map((match) => match[0]).join('\n');
const methods = between('struct VideoPlayerPage {', '  @Builder').replace('struct VideoPlayerPage', 'class VideoPlayerPage')
  .replace(/@(State|StorageProp|StorageLink|Watch)(\([^\n]*?\))?\s+/g, '');

let now = 1e12;
class Clock extends Date { static now() { return now; } }
class MediaController { start() {} stop() {} pause() {} setCurrentTime() {} }
let online = true, network = 'wifi', finishDownload = async () => '/cache/next.mp4';
const resolved = [], removed = [], downloads = [];
const context = vm.createContext({
  console: { warn() {}, info() {} }, Date: Clock, VideoController: MediaController, webview: { WebviewController: MediaController },
  Scroller: class {}, EpisodeDataSource: class { replace() {} }, SeekMode: {}, ImageFit: {}, XComponentController: class {},
  setTimeout: () => 0, clearTimeout() {}, getContext: () => ({}),
  window: { getLastWindow: async () => ({ setWindowKeepScreenOn() {} }) },
  AppDatabase: { getInstance: () => ({ updateBook: async () => {} }) }, HdsFeedback: { showToast() {} },
  ReaderTtsFloatingSession: { suspendForOtherAudio: async () => {}, resumeAfterOtherAudio() {} }, AppCookies: { saveSync() {} },
  VideoListenSession: { get: () => ({ isListening: () => false }) }, AudioOfflineStore: { network: () => network },
  VideoPlayerSettingsStore: { savePrefetchMode: async () => {} },
  VideoEpisodeCache: { CANCELED: '已取消', isLocal: (url) => url.startsWith('/'), clearAll() {}, remove: (path) => removed.push(path),
    download: (url, _headers, cancelled) => { const job = { url, cancelled }; downloads.push(job); return finishDownload(job); } },
  VideoAvSession: class { constructor(url) { this.url = url; } open() {} start() {} pause() {} seek() {} setSpeed() {} release() {}
    playlistError() { return ''; } },
  WebBookService: class {
    setSourceInteraction() { return this; }
    cancelPendingRequests() {}
    async getVideoContent(_source, _book, chapter) {
      resolved.push(chapter.title);
      if (!online) throw new Error('网络不可用');
      return { url: `https://cdn/${chapter.title}-${resolved.length}.mp4`, pageUrl: '', error: '', headers: { Referer: 'x' },
        playlist: null };
    }
  }
});
vm.runInContext(stripTypeScriptTypes(`${clean(read('core/book/VideoPlaybackSupport.ts'))}\n${constants}
${between('class VideoNativeAttempt', 'interface VideoPlayerParams')}\n${between('function nearestSpeed', 'const CONTROLS_HIDE')}
${methods}\n}\nglobalThis.Page = VideoPlayerPage;`), context);

const flush = async () => { for (let i = 0; i < 30; i++) await new Promise((resolve) => setImmediate(resolve)); };
async function open(durationSec, wifiOnly = false) {
  downloads.length = 0; removed.length = 0; resolved.length = 0;
  const player = new context.Page();
  Object.assign(player, { book: { durChapterIndex: 0, durChapterPos: 0 }, source: {}, playerPageVisible: true, prefetchMode: 'full',
    prefetchWifiOnly: wifiOnly, chapters: ['一', '二', '三'].map((title) => ({ url: '/' + title, title })) });
  await player.playEpisode(0);
  started(player, durationSec);
  return player;
}
function started(player, durationSec) {
  player.onVideoPrepared(durationSec);
  player.handleNativeStart(player.currentAttempt());
}
async function play(player, from, to, step = 1) {
  for (let second = from; second <= to; second += step) {
    now += step * 1000;
    player.onVideoUpdated(second);
    await flush();
  }
}

// 存好的整集断网也能看，暂停多久都行：不重新取地址，也不删正在播的文件。
{
  const player = await open(120);
  await play(player, 58, 66);
  assert.equal(player.prefetch.localPath, '/cache/next.mp4');
  online = false; network = 'none';
  player.onVideoFinished();
  await flush();
  started(player, 120);
  await play(player, 1, 20);
  player.handleNativePause(player.currentAttempt());
  now += 11 * 60 * 1000;
  player.togglePlay();
  await flush();
  assert.equal(player.playbackFailed, false, 'a stored episode resumes offline after a long pause');
  assert.equal(player.currentAttempt().url, '/cache/next.mp4');
  assert.equal(removed.includes('/cache/next.mp4'), false);
  online = true; network = 'wifi';
}
// 太大存不了的一集：地址过期重新准备时不再从头下一遍；重新选“整集”才再试。
{
  finishDownload = async () => { throw new Error('视频太大，不整集缓存'); };
  const player = await open(2700);
  await play(player, 1340, 2600, 20);
  assert.ok(resolved.filter((title) => title === '二').length > 1, 'the address itself is refreshed');
  assert.equal(downloads.length, 1, 'an episode that cannot be stored is downloaded once');
  player.selectPrefetchMode('buffer');
  player.selectPrefetchMode('full');
  await play(player, 2601, 2602);
  assert.equal(downloads.length, 2, 'choosing the mode again retries');
}
// 整集 → 只取地址 → 整集：删掉的那份要重新下。
{
  finishDownload = async () => '/cache/next.mp4';
  const player = await open(400);
  await play(player, 205, 210);
  player.selectPrefetchMode('url');
  assert.deepEqual(removed, ['/cache/next.mp4']);
  player.selectPrefetchMode('full');
  await play(player, 211, 215);
  assert.equal(downloads.length, 2);
  assert.equal(player.prefetch.localPath, '/cache/next.mp4');
}
// “仅 WLAN”：暂停时换到流量网络也要停下；回到 WLAN 后重新下，不当成这一集存不了。
{
  finishDownload = (job) => new Promise((_resolve, reject) => { job.stop = () => reject(new Error('已取消')); });
  const player = await open(400, true);
  await play(player, 205, 206);
  player.handleNativePause(player.currentAttempt());
  assert.equal(downloads[0].cancelled(), false);
  network = 'cellular'; now += 60000;
  assert.equal(downloads[0].cancelled(), true, 'a paused player still notices the metered network');
  downloads[0].stop();
  await flush();
  assert.equal(player.prefetch.downloading, false);
  assert.equal(player.prefetch.downloadFailed, false);
  network = 'wifi'; now += 60000;
  await play(player, 207, 208);
  assert.equal(downloads.length, 2, 'the download starts over on WLAN');
}
// 整集还没下完就切过去，地址却过期了：现取新地址，不拿旧的去播。
{
  finishDownload = () => new Promise(() => {});
  const player = await open(400);
  await play(player, 205, 210);
  const stale = player.prefetch.result.url;
  now += 11 * 60 * 1000;
  await player.playEpisode(1);
  assert.notEqual(player.currentAttempt().url, stale);
}

// 音轨单独成流、分片按字节范围切的 m3u8 存下来没有声音或内容重复，不整集存。
{
  const cache = vm.createContext({ console, AudioDownloadTask: class {}, AudioOfflineStore: {}, fs: {} });
  const policy = clean(read('core/book/AudioOfflinePolicy.ts'));
  vm.runInContext(stripTypeScriptTypes(`${policy}\n${clean(read('utils/VideoEpisodeCache.ts'))}
globalThis.Cache = VideoEpisodeCache;`), cache);
  const variant = '#EXT-X-STREAM-INF:BANDWIDTH=1500000,AUDIO="aud"\nvideo.m3u8';
  const audio = (extra) => `#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="zh"${extra}`;
  assert.equal(cache.Cache.separateAudio(`#EXTM3U\n${audio(',URI="zh.m3u8"')}\n${variant}`), true);
  assert.equal(cache.Cache.separateAudio(`#EXTM3U\n${audio('')}\n${audio(',URI="en.m3u8"')}\n${variant}`), false, 'audio muxed with the picture');
  assert.equal(cache.Cache.separateAudio(`#EXTM3U\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="zh",URI="s.m3u8"\n${variant}`), false);
  const store = (texts) => {
    cache.AudioOfflineStore.fetchText = async (url) => texts[url];
    return cache.Cache.downloadSegmented('https://h/x/a.m3u8', '', {}, '/part', () => false, () => {});
  };
  await assert.rejects(store({ 'https://h/x/a.m3u8': `#EXTM3U\n${audio(',URI="zh.m3u8"')}\n${variant}` }), /分开存放/);
  await assert.rejects(store({ 'https://h/x/a.m3u8':
    '#EXTM3U\n#EXTINF:4,\n#EXT-X-BYTERANGE:100@0\nep.mp4\n#EXTINF:4,\n#EXT-X-BYTERANGE:100@100\nep.mp4\n#EXT-X-ENDLIST' }), /字节范围/);
}
console.log('video-full-prefetch-check: ok');
