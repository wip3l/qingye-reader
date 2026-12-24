// 朗读停下后再点播放从哪里读：熄屏时页面停在章首不跟着走，只能认朗读自己念到的句子。
// Run with: node --experimental-strip-types scripts/reader-tts-resume-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = path => fs.readFileSync(new URL(path, import.meta.url), 'utf8').replace(/\r\n/g, '\n');
const strip = source => stripTypeScriptTypes(source, { mode: 'strip' });
const method = (source, name) => {
  const match = new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm').exec(source);
  assert.ok(match, `missing method ${name}`);
  return source.slice(match.index, source.indexOf('\n  }\n', match.index) + 4).replace(/^  private /, '  ');
};
const constant = (source, name) => {
  const match = new RegExp(`^const ${name}[^\\n]*;$`, 'm').exec(source);
  assert.ok(match, `missing constant ${name}`);
  return match[0];
};

const page = read('../entry/src/main/ets/pages/ReadBook.ets');
const epub = read('../entry/src/main/ets/core/book/EpubOriginalReadAloud.ets');
const offsets = read('../entry/src/main/ets/core/reader/ReaderPageOffsets.ts');
const navigator = read('../entry/src/main/ets/utils/TtsSentenceNavigator.ets');

const toasts = [];
const sleeps = [];
let onSleep = () => {};
let owner = true;
const context = vm.createContext({
  console: { info() {}, warn() {}, error() {}, log() {} },
  Date, clearTimeout, setTimeout: () => 1,
  sleepMs: async ms => { sleeps.push(ms); await onSleep(ms); },
  avSession: { PlaybackState: { PLAYBACK_STATE_PLAY: 'play', PLAYBACK_STATE_PAUSE: 'pause',
    PLAYBACK_STATE_BUFFERING: 'buffering', PLAYBACK_STATE_STOP: 'stop' } },
  HdsFeedback: { showToast: message => toasts.push(message) },
  ReaderActionMarker: { findRawRangeContaining: () => [] },
  ReaderProgressCheckpoint: { releaseBackground() {} },
  ReaderTtsFloatingSession: { isOwner: () => owner, clear() { owner = false; }, updatePosition() {}, update() {},
    finishChapterForTimer: () => false }
});
vm.runInContext(strip([
  offsets.replace(/^import .*$/gm, '').replace(/^export /gm, ''),
  navigator.replace(/^import .*$/gm, '').replace(/^export /gm, ''),
  ...['TTS_LAST_SENTENCE_OFFSET', 'TTS_NEXT_CHAPTER_RETRY_DELAYS_MS', 'TTS_NEXT_CHAPTER_OUTPUT_HOLD_MS',
    'TTS_SILENT_FINISH_RETRY_MS'].map(name => constant(page, name))
].join('\n')), context);

const NAMES = ['markTtsSpokenPosition', 'clearTtsSpokenPosition', 'noteTtsSpokenChunk', 'spokenTtsOffset',
  'isTtsOffsetInView', 'heldTtsResumeOffset', 'hiddenTtsResumeOffset', 'resumeTtsAfterVoiceChange',
  'settleHeldTtsBeforePageShow', 'settleHeldTts', 'toggleTtsReading', 'resumeTtsIntoNextChapter',
  'startTtsReadingFromHeldPosition', 'stopTtsReading', 'stopTtsReaderForChapterSwitch', 'holdTtsPaused',
  'holdTtsAtSpokenPosition', 'holdTtsAtChapterEnd', 'continueTtsReading', 'enterNextTtsChapter',
  'isTtsReadingAtExpectedEnd', 'advanceTtsReadingToNextChapter', 'restoreTtsSourceChapter',
  'resumeTtsAfterFailedSwitch', 'switchTtsToNextChapter', 'finishTtsReading', 'canPlayNextTtsChapter',
  'canPlayPreviousTtsChapter', 'playNextChapterFromMediaSession', 'playPreviousChapterFromMediaSession',
  'applyTtsFloatingPosition', 'backgroundTtsReadOffset', 'laidOutSourceEnd', 'findPageIndexByOffset',
  'getPageStartOffset', 'getCurrentPageStartOffset', 'getTtsReadingText', 'ttsSpeechStartOffset',
  'invalidateTtsFocusSession', 'continueTtsAfterCrossChapter'];
const methods = strip(`({${NAMES.map(name => method(page, name)).join(',')}})`);

const SENTENCE = '他抬头看了一眼天色。';
const CHAPTER = SENTENCE.repeat(400);
const LAST_SENTENCE = CHAPTER.length - SENTENCE.length;

/** 第 12 章念到第 2600 字；hidden 时页面是熄屏后换章的样子：只有一张占位页，页码 0。 */
function reader(extra = {}, hidden = true) {
  owner = true;
  toasts.length = 0;
  sleeps.length = 0;
  onSleep = () => {};
  const variables = new Map([['ttsReadChapterIndex', '11'], ['ttsReadOffsetStart', '2600']]);
  const host = vm.runInContext(methods, context);
  const starts = Array.from({ length: 10 }, (_, index) => index * 400);
  Object.assign(host, {
    book: { origin: 'https://source', getVariable: key => variables.get(key) || '',
      putVariable: (key, value) => variables.set(key, value) },
    chapters: new Array(30).fill({ url: '' }), currentChapterIndex: 11,
    currentPageIndex: hidden ? 0 : 6, contentPages: hidden ? ['x'] : starts.map(() => 'x'),
    contentPageStarts: hidden ? [0] : starts, contentPageEnds: hidden ? [4000] : starts.map(value => value + 400),
    readerPagedBoundaryPlaceholder: hidden, pagedContentText: CHAPTER, content: CHAPTER,
    pendingRestorePageIndex: -1, readerTypographyRestoreOffset: -1, readerInitialPageReady: true,
    readerPageVisible: !hidden, isTtsSpeaking: true, isTtsPaused: false, ttsAutoContinue: true, ttsReadToken: 5,
    ttsNextChapterToken: -1, ttsFocusGeneration: 0, ttsPageTurnSerial: 0, ttsFocusChapterIndex: 11,
    ttsChapterSwitching: false, ttsReadingExpectedSourceEnd: 4000, ttsLastFocusChunk: null, ttsTextStartOffset: 0,
    ttsChapterCompletionRetryCount: 0, ttsChapterAdvanceError: '', ttsLastMediaChapterCommandAt: 0,
    ttsReadStartedAt: Date.now() - 600000, ttsCrossChapterIndex: -1, readerV2TtsSourceStart: -1,
    quickJumpPausedSpeechChapter: -1, quickJumpPausedSpeechOffset: -1, quickJumpPausedSpeechSource: '',
    ttsSpokenChapterIndex: 11, ttsSpokenStart: 2600, ttsSpokenEnd: 2610, ttsSpokenToChapterEnd: false,
    ttsSpokenUnsettled: false, readerContinuousVisibleStart: 0, readerContinuousVisibleEnd: 0,
    queuedTail: true, holds: 0, states: [], loads: [], started: [], settled: 0, reachable: () => false,
    ttsReader: { isSpeaking: () => false, isPaused: () => false, stop() {}, shutdown() {}, pause: async () => false,
      finishedWithQueuedTail: () => host.queuedTail, drainQueuedTail: async () => {},
      extendChapterHandoff() { host.holds++; } },
    ttsMediaSession: () => ({ stopBackgroundRunning() {}, startBackgroundRunning: async () => true,
      updatePlaybackState: async state => { host.states.push(state); } }),
    readerEngine: () => ({ peekContent: async index => host.reachable(index) ? CHAPTER : '' }),
    // 取不到正文时和真页面一样：先切到那一章、放上“加载失败”，再返回 false。
    async loadContent(_silent, index) {
      host.loads.push(index);
      host.currentChapterIndex = index;
      const loaded = index === 11 || host.reachable(index);
      host.pagedContentText = loaded ? CHAPTER : '章节正文加载失败。';
      return loaded;
    },
    persistTtsReadPosition(start) {
      variables.set('ttsReadChapterIndex', `${host.currentChapterIndex}`);
      variables.set('ttsReadOffsetStart', `${start}`);
    },
    async startTtsReadingFromCurrentPosition(_toast, _turn, _serial, offset = -1, _focus, _detached, before) {
      host.getTtsReadingText(offset, before);
      host.started.push([host.currentChapterIndex, host.ttsTextStartOffset]);
      host.ttsReadToken++;
      host.isTtsSpeaking = true;
      host.isTtsPaused = false;
      host.ttsAutoContinue = true;
      host.markTtsSpokenPosition(host.currentChapterIndex, host.ttsTextStartOffset);
    },
    trySettleReaderOnSpokenPosition() { host.settled = host.spokenTtsOffset(); },
    normalizeReaderSpreadPageIndex: value => value, clampChapterIndex: value => value,
    isReaderComicModeActive: () => false, usesReaderContinuousV2: () => false, isCurrentReaderEngineBook: () => true,
    isCurrentReaderPaginationComplete: () => !hidden, shouldUseReaderLayoutV2: () => false,
    ttsPlainSpeechText: (source, start) => source.slice(start), ttsOffsetSanitizedText: source => source,
    getPagedSourceText: () => CHAPTER, async saveReadingProgress() {}
  }, extra);
  for (const name of ['clearTtsViewDetached', 'cancelManualPageTurnTtsResume', 'flushTtsReadPosition',
    'clearTtsSleepTimer', 'updateTtsFloatingSession', 'releaseBackgroundProgressWriterAfterTtsStop',
    'updateVolumeKeySubscription', 'clearTtsHighlight', 'pauseReaderAutoScroll', 'syncCurrentPageText',
    'cancelTtsDetachCountdown']) host[name] = () => {};
  return host;
}

// 出错停下：再点播放从念到的那句，不从章首。
let host = reader();
host.finishTtsReading(true);
assert.equal(host.isTtsPaused, true);
await host.toggleTtsReading();
assert.deepEqual(host.started, [[11, 2600]], 'play after a failure must resume at the spoken sentence');

// 熄屏时停下，回到屏幕上之前先落到那句；只落一次，之后读者翻走不再拉回来。
host = reader();
host.finishTtsReading(true);
assert.equal(host.settled, 0);
host.settleHeldTtsBeforePageShow();
assert.equal(host.settled, 2600);
host.settled = 0;
host.settleHeldTtsBeforePageShow();
assert.equal(host.settled, 0, 'a settled position must not pull the reader back again');

// 在屏幕上出错停下，读者翻到别的页：从眼前这页读；没翻走就从那句读。
host = reader({}, false);
host.finishTtsReading(true);
await host.toggleTtsReading();
assert.deepEqual(host.started, [[11, 2600]]);
host = reader({}, false);
host.finishTtsReading(true);
host.currentPageIndex = 2;
await host.toggleTtsReading();
assert.deepEqual(host.started, [[11, 800]], 'the page the reader turned to wins');

// 会话已经没了：下次开始从眼前这页读，不翻旧账。
host = reader({}, false);
host.finishTtsReading();
host.currentPageIndex = 1;
await host.toggleTtsReading();
assert.deepEqual(host.started, [[11, 400]]);

// 正常换章。
host = reader({ reachable: () => true });
await host.continueTtsReading(5);
assert.deepEqual(host.started, [[12, 0]]);
assert.deepEqual(sleeps, []);

// 下一章第二次重试才取到：接着读下一章，期间输出一直留着。
let attempts = 0;
host = reader({ reachable: index => index === 12 && attempts >= 2 });
onSleep = () => { attempts++; };
await host.continueTtsReading(5);
assert.deepEqual(host.started, [[12, 0]]);
assert.deepEqual(sleeps, [2000, 5000]);
assert.equal(host.holds, 3, 'every wait must keep the audio output alive');
assert.deepEqual(host.loads, [12, 11, 12], 'retries must not flash the failure page');
assert.equal(host.ttsNextChapterToken, -1);

// 一直取不到：停在本章末尾，会话留着；再点播放直接进下一章，不重读本章。
let reachable = false;
host = reader({ reachable: () => reachable });
await host.continueTtsReading(5);
assert.deepEqual(host.started, []);
assert.deepEqual(sleeps, [2000, 5000, 10000]);
assert.equal(owner, true, 'lock-screen controls must stay usable');
assert.equal(host.isTtsPaused, true);
assert.equal(host.states.at(-1), 'pause');
assert.equal(host.currentChapterIndex, 11);
assert.equal(host.spokenTtsOffset(), LAST_SENTENCE);
await host.toggleTtsReading();
assert.deepEqual(host.started, [], 'still offline: keep waiting at the chapter end');
assert.equal(host.isTtsPaused, true);
reachable = true;
await host.toggleTtsReading();
assert.deepEqual(host.started, [[12, 0]]);

// 停在章末时按下一章又没取到：还停在章末，不重读。
host = reader();
await host.continueTtsReading(5);
await host.playNextChapterFromMediaSession();
assert.deepEqual(host.started, []);
assert.equal(host.ttsSpokenToChapterEnd, true);
assert.equal(host.isTtsPaused, true);

// 本地书读不出来、书已读完，都不重试。
host = reader();
host.book.origin = 'local';
await host.continueTtsReading(5);
assert.deepEqual(sleeps, []);
host = reader({ chapters: new Array(12).fill({ url: '' }) });
await host.continueTtsReading(5);
assert.equal(owner, false, 'the end of the book still ends the session');

// 等下一章时按暂停：停在最后念到的那句，之后取到了也不自己出声。
host = reader({ reachable: () => false });
onSleep = async () => {
  if (sleeps.length !== 1) return;
  await host.toggleTtsReading();
  host.reachable = () => true;
};
await host.continueTtsReading(5);
assert.deepEqual(sleeps, [2000]);
assert.deepEqual(host.started, []);
assert.equal(host.isTtsPaused, true);
await host.toggleTtsReading();
assert.deepEqual(host.started, [[11, 2600]]);

// 正在换章时按暂停、这次又没取到：页面退回原章，不留在“加载失败”的那一章。
host = reader();
const loadContent = host.loadContent;
host.loadContent = async (silent, index) => {
  if (index === 12) await host.toggleTtsReading();
  return loadContent.call(host, silent, index);
};
await host.continueTtsReading(5);
assert.equal(host.currentChapterIndex, 11);
assert.deepEqual(sleeps, []);
assert.equal(host.isTtsPaused, true);
await host.toggleTtsReading();
assert.deepEqual(host.started, [[11, 2600]]);

// 等的时候按停止：不再继续。
host = reader();
onSleep = () => { host.stopTtsReading(); host.reachable = () => true; };
await host.continueTtsReading(5);
assert.deepEqual(host.started, []);
assert.equal(owner, false);

// 锁屏、耳机的上一章 / 下一章没取到：从原来那句接着读。
for (const command of ['playNextChapterFromMediaSession', 'playPreviousChapterFromMediaSession']) {
  host = reader();
  await host[command]();
  assert.deepEqual(host.started, [[11, 2600]], command);
  assert.equal(host.pendingRestorePageIndex, -1, 'a hidden page must not block progress saves');
  assert.equal(host.ttsChapterSwitching, false);
}

// 目录、镜像页跳转没成：不能拿目标章的偏移读原来这章；朗读原先读的不是这章就停住。
host = reader();
await host.applyTtsFloatingPosition(20, 0, 300);
assert.deepEqual(host.started, [[11, 2600]]);
host = reader({ ttsSpokenChapterIndex: 14 });
host.book.putVariable('ttsReadChapterIndex', '14');
await host.applyTtsFloatingPosition(15, 0, 0);
assert.deepEqual(host.started, []);
assert.equal(host.isTtsPaused, true);

// 换音色：不在屏幕上时从念到的那句，在屏幕上时照旧从这一页。
host = reader();
host.stopTtsReading();
owner = true;
await host.resumeTtsAfterVoiceChange();
assert.deepEqual(host.started, [[11, 2600]]);
host = reader({}, false);
host.stopTtsReading();
await host.resumeTtsAfterVoiceChange();
assert.deepEqual(host.started, [[11, 2400]]);

// 引擎没确认念到结尾：有句子回报就从那句补，最多两次；一句都没有又念了一阵，停住不整章重读。
host = reader({ queuedTail: false });
await host.continueTtsReading(5);
assert.deepEqual(host.started, [[11, 2600]]);
host = reader({ queuedTail: false, ttsSpokenStart: 0, ttsSpokenEnd: -1 });
await host.continueTtsReading(5);
assert.deepEqual(host.started, [], 'an unconfirmed chapter must not be read again from its start');
assert.equal(host.isTtsPaused, true);
host = reader({ queuedTail: false, ttsSpokenStart: 0, ttsSpokenEnd: -1, ttsReadStartedAt: Date.now() });
await host.continueTtsReading(5);
assert.deepEqual(host.started, [[11, 0]], 'nothing was audible yet, so starting over is safe');
host = reader({ queuedTail: false, ttsSpokenStart: LAST_SENTENCE, ttsSpokenEnd: 4000, reachable: () => true });
await host.continueTtsReading(5);
assert.deepEqual(host.started, [[12, 0]]);

// 句子回报只往前走，别章的不算。
host = reader();
host.noteTtsSpokenChunk(11, 2700, 2710);
host.noteTtsSpokenChunk(11, 100, 110);
host.noteTtsSpokenChunk(12, 3000, 3010);
assert.equal(host.spokenTtsOffset(), 2700);

// 开读时登记位置，句子回报在页面高亮之前记下（页面重载过正文后高亮会停更）。
const start = method(page, 'startTtsReadingFromCurrentPosition');
assert.match(start, /this\.markTtsSpokenPosition\(this\.currentChapterIndex, this\.ttsTextStartOffset\)/);
assert.ok(start.indexOf('this.noteTtsSpokenChunk(') > 0 &&
  start.indexOf('this.noteTtsSpokenChunk(') < start.indexOf('this.followTtsChunk('));
const show = method(page, 'onPageShow');
assert.ok(show.indexOf('this.settleHeldTtsBeforePageShow()') < show.indexOf('this.readerPageVisible = true'));

// ---- 文件排版 EPUB ----
vm.runInContext(strip(['TAIL_RETRIES', 'SILENT_FINISH_RETRY_MS', 'CHAPTER_RETRY_DELAY_MS', 'CHAPTER_RETRY_HOLD_MS']
  .map(name => constant(epub, name)).join('\n')), context);
const epubMethods = strip(`({${['toggle', 'resumeIntoNextChapter', 'resumeOffset', 'finish', 'onFinished', 'advance',
  'openChapterOnHost', 'playChapter'].map(name => method(epub, name)).join(',')}})`);
function epubReader(opens) {
  owner = true;
  toasts.length = 0;
  sleeps.length = 0;
  onSleep = () => {};
  const session = vm.runInContext(epubMethods, context);
  let current = 3;
  Object.assign(session, {
    token: 1, chapter: 3, begin: 0, focusStart: 500, focusEnd: 510, spokenEnd: 1000, expectedEnd: 1000, tailRetries: 0,
    startedAt: Date.now() - 600000, chapterDone: false, speaking: true, paused: false, autoContinue: true,
    switching: false, moveTimer: -1, started: [], opened: [],
    engine: { stop() {}, isPaused: () => false, finishedWithQueuedTail: () => false, drainQueuedTail: async () => {},
      extendChapterHandoff() {} },
    host: { chapterIndex: () => current, chapterTitles: () => new Array(9).fill(''), clearFocus() {}, changed() {},
      stopped() {}, openChapter: async index => {
        session.opened.push(index);
        const ok = opens.shift() === true;
        if (ok) current = index;
        return ok;
      } },
    mediaSession: () => ({ startBackgroundRunning: async () => true, updatePlaybackState: async () => {} }),
    async start(offset) {
      session.started.push([current, offset]);
      session.chapter = current;
      session.chapterDone = false;
      session.speaking = true;
      session.paused = false;
    },
    cancelMoveRestart() {}, publishState() {}, clearSleepTimer() {}, endDetached() {}
  });
  return session;
}
let session = epubReader([false, true]);
await session.onFinished(1);
assert.deepEqual(session.started, [[4, 0]]);
session = epubReader([false, false, true]);
await session.onFinished(1);
assert.deepEqual(session.started, []);
assert.equal(session.paused, true);
assert.equal(owner, true);
await session.toggle();
assert.deepEqual(session.started, [[4, 0]], 'play at the chapter end opens the next chapter');
session = epubReader([false]);
await session.playChapter(4);
assert.deepEqual(session.started, [[3, 500]], 'a failed chapter switch resumes at the spoken sentence');
session = epubReader([false]);
session.paused = true;
await session.playChapter(4);
assert.deepEqual(session.started, [], 'a paused session stays paused');
assert.equal(session.resumeOffset(), 500);
session = epubReader([]);
Object.assign(session, { focusStart: -1, spokenEnd: -1 });
await session.onFinished(1);
assert.deepEqual(session.started, []);
assert.equal(session.paused, true);

console.log('TTS resume checks passed: spoken position, next-chapter retries, failed switches, unconfirmed tails, EPUB.');
