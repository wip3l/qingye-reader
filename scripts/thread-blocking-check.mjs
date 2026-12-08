import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function read(relativePath) {
  return fs.readFileSync(path.join(root, relativePath), 'utf8');
}

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

const scheduler = read('harmony-book-source-engine/sourceengine/src/main/ets/core/concurrency/CooperativeScheduler.ts');
const preprocessor = read('entry/src/main/ets/core/concurrency/ReaderContentPreprocessor.ets');
const models = read('harmony-book-source-engine/sourceengine/src/main/ets/core/rule/RuleExecutionModels.ts');
const service = read('harmony-book-source-engine/sourceengine/src/main/ets/core/rule/RuleExecutionService.ts');
const stageRuntime = read('harmony-book-source-engine/sourceengine/src/main/ets/core/book/BookSourceStageWebRuntime.ts');
const search = read('entry/src/main/ets/core/book/SearchCoordinator.ts');
const explore = read('entry/src/main/ets/core/book/ExploreCoordinator.ts');
const webBook = read('entry/src/main/ets/core/book/WebBookService.ts');
const genericFallback = read('entry/src/main/ets/core/book/GenericHtmlFallback.ts');
const genericFallbackTask = read('entry/src/main/ets/core/concurrency/GenericHtmlFallbackTask.ets');
const entryAbility = read('entry/src/main/ets/entryability/EntryAbility.ets');
// 首页各页签已拆到 components/home，检查时与入口页拼在一起看。
const index = read('entry/src/main/ets/pages/Index.ets') + '\n' +
  ['HomeTabShells', 'BookshelfPage', 'ExplorePage', 'SearchPage', 'SettingsTabPage']
    .map((name) => read(`entry/src/main/ets/components/home/${name}.ets`)).join('\n');
const reader = read('entry/src/main/ets/pages/ReadBook.ets');
const paginator = read('entry/src/main/ets/core/reader/ReaderV2Paginator.ets');
const subtitleAudioNative = read('entry/src/main/cpp/subtitle_audio.cpp');
const audioSubtitleService = read('entry/src/main/ets/utils/subtitle/AudioSubtitleService.ets');
const httpTtsReader = read('entry/src/main/ets/utils/HttpTtsReader.ets');
const systemTtsReader = read('entry/src/main/ets/utils/SystemTtsReader.ets');
const mimoReadingSession = read('entry/src/main/ets/utils/mimo/MimoReadingSession.ets');
const cloudTtsClient = read('entry/src/main/ets/account/CloudTtsClient.ets');
const localTtsImport = read('entry/src/main/ets/utils/localtts/LocalTtsImport.ets');
const subtitleModelStore = read('entry/src/main/ets/utils/subtitle/SubtitleModelStore.ets');
const localTtsModels = read('entry/src/main/ets/utils/localtts/LocalTtsModels.ets');
const themePackStore = read('entry/src/main/ets/utils/ThemePackStore.ets');
const pdfBookService = read('entry/src/main/ets/core/book/pdf/PdfBookService.ets');

// 书源规则取不到目录/正文时的网页结构兜底：整页只扫一遍标签与链接，并经 TaskPool 执行（曾在主线程卡死六秒）。
assert(entryAbility.includes('WebBookService.genericCatalogLinksBuilder = GenericHtmlFallbackTask.catalogLinks') &&
  entryAbility.includes('WebBookService.genericContentExtractor = GenericHtmlFallbackTask.readableContent') &&
  genericFallbackTask.includes('@Concurrent') && webBook.includes('await builder(body, baseUrl, bookKey)') &&
  !webBook.includes('extractAttrBlock') && genericFallback.includes('GENERIC_FALLBACK_BUDGET_MS'),
  'generic catalog/content fallback must run through TaskPool with a time budget');
assert(scheduler.includes('DEFAULT_UI_SLICE_MS: number = 6'),
  'Cooperative scheduler must keep the UI work slice below one frame');
assert(scheduler.includes('enqueueYield(1)') && scheduler.includes('queue.splice(index, 1)[0]'),
  'Cooperative scheduler must yield back to the event loop through one shared queue');
assert(scheduler.includes('CooperativeCancellationToken') && scheduler.includes('throwIfCancelled'),
  'Long-running rule work must remain cancellable');

assert(models.includes('listResult: boolean') && models.includes('readerActionMode: boolean'),
  'Rule requests must carry list-result and reader execution context');
assert(service.includes('executeFullJsFieldBatch') && service.includes('await runtime.execute(runtimeRequest)'),
  'Full JavaScript rules must execute through the isolated Stage Web runtime');
assert(!service.includes('fallback legacy'),
  'Unified rule execution must not silently fall back to synchronous legacy JavaScript');
assert(service.includes('await slice.checkpoint(token)') && service.includes('cancelOwner(ownerId: string)'),
  'Unified rule execution must be time-sliced and cancellable by owner');

for (const [name, source] of [['search', search], ['explore', explore], ['book', webBook]]) {
  assert(source.includes('RuleExecutionService'), `${name} flow must use RuleExecutionService`);
  assert(!source.includes('fallback legacy'), `${name} flow reintroduced a synchronous legacy fallback`);
}
assert(!search.includes('analyzeSearchField('),
  'Search must not parse result fields one-by-one on the UI thread');
assert(!explore.includes('analyzeExploreFieldBatch'),
  'Explore must not use its legacy field-batch parser');
assert((webBook.match(/RuleExecutionService\.get\(\)\.executeBatch/g) || []).length >= 5,
  'Book detail, catalogue and content parsing must use the unified execution entry');

assert(stageRuntime.includes('quarantineController') && stageRuntime.includes('this.controllers = this.controllers.filter'),
  'A timed-out Web runtime must be quarantined instead of reused');
assert(stageRuntime.includes('setResetHandler') && index.includes('resetStageRuntimeHost'),
  'The hidden Stage Web host must be rebuilt after a runtime timeout');

assert(preprocessor.includes('@Concurrent') && preprocessor.includes('taskpool.execute'),
  'Reader replacement rules must execute in TaskPool');
assert(preprocessor.includes('pattern.length > 4096') && preprocessor.includes('Nested unbounded quantifiers'),
  'Imported replacement rules must have basic regex abuse guards');
assert(reader.includes('ReaderContentPreprocessor.apply'),
  'Reader content must pass through the asynchronous preprocessor');
assert(reader.includes('await this.appendReaderPaginationBatch(result, chapterIndex, imageOnlyPagination ? 8 : 1,'),
  'Background pagination must be bounded to one text page or a small pure-image batch');
assert(reader.includes('await ReaderV2Paginator.appendPageAsync(session, isCurrent, (): Promise<void> =>') &&
  paginator.includes('await pending.paragraph.layout(pending.width)'),
  'Paged text must await native asynchronous layout and reject stale work');
assert(reader.includes('ReaderRenderFrame.waitIdle(this.getUIContext(), READER_PAGINATION_MOTION_IDLE_MS)') &&
  paginator.includes('await beforeWork();'),
  'Background page-breaking must yield into frame idle slots while a page turn is animating');
assert(paginator.includes('breakStrategy: graphicsText.BreakStrategy.GREEDY'),
  'Native paragraph measurement must use the bounded greedy line-break strategy');
assert(reader.includes('batchElapsedMs') && reader.includes('adaptiveDelay'),
  'Background pagination must monitor cost and adapt its scheduling delay');
assert(reader.includes("'下拉加载上一章'") && reader.includes("'上滑加载下一章'"),
  'Continuous reading must expose both chapter-boundary pull hints');
assert(reader.includes('runReaderComicChapterTransition') &&
  reader.includes('readerComicChapterTransitionOpacity'),
  'Continuous chapter switches must keep an explicit content transition');
assert(reader.includes('schedulePreviousChapterPaginationCompletion') &&
  reader.includes('scheduleNextChapterPaginationCompletion'),
  'Both adjacent chapters must be fully pre-paginated before a boundary switch');

assert(subtitleAudioNative.includes('ProbeAsyncApi') && subtitleAudioNative.includes('StretchPcm16MonoApi') &&
  subtitleAudioNative.includes('napi_create_async_work'),
  'Native libsubtitle_audio must run audio probe and WSOLA time-stretch on a worker thread');
assert(audioSubtitleService.includes('await subtitleAudio.probeAsync(') &&
  !audioSubtitleService.includes('subtitleAudio.probe('),
  'AudioSubtitleService must probe audio duration off the UI thread');
for (const [name, source] of [
  ['HttpTtsReader', httpTtsReader],
  ['SystemTtsReader', systemTtsReader],
  ['MimoReadingSession', mimoReadingSession],
  ['CloudTtsClient', cloudTtsClient],
]) {
  assert(source.includes('PcmTimeStretch.stretch16BitMonoAsync(') && !source.includes('PcmTimeStretch.stretch16BitMono('),
    `${name} must run PCM time-stretch off the UI thread`);
}
assert(systemTtsReader.includes('awaitSynthesisJob(generation, job.promise)') &&
  !systemTtsReader.includes('await job.promise'),
  'Waiting for the next synthesized sentence must pad the output with silence so the screen-off process is not frozen');
assert(!localTtsImport.includes('fs.copyDirSync(') && !localTtsImport.includes('fs.rmdirSync('),
  'LocalTtsImport must copy and clean up large model directories asynchronously');
assert(!subtitleModelStore.includes('fs.rmdirSync(') && !localTtsModels.includes('fs.rmdirSync('),
  'Removing large subtitle and local TTS model directories must not block the UI thread');
assert(!themePackStore.includes('fs.rmdirSync(') && themePackStore.includes('DirTrash.discard(path, context.filesDir'),
  'Theme pack directories must be moved aside (outside the pack root) and removed in the background');
assert(!pdfBookService.includes('fs.rmdirSync(') && pdfBookService.includes('DirTrash.discard('),
  'Old PDF page revisions must be moved aside and removed in the background');

console.log('Thread-blocking gate passed: rule isolation, cancellation, TaskPool preprocessing, ' +
  'Web quarantine, bounded pagination, continuous chapter handoff, async native PCM/probe and non-blocking IO are all connected.');
