import { readStatsTracker } from '../core/stats/ReadStatsTracker';
import { PlaybackSpeed } from './PlaybackSpeed';

/**
 * 听书的离线下载信息，由听书页发布。书架胶囊打开的播放面板和目录靠它显示"下载"入口、
 * "已下载"标记和摘要，与听书页自己的目录一致。朗读（TTS）不发布。
 */
export interface AudioOfflineCatalogInfo {
  author: string;
  cachedLabel: string;
  summary: string;
  /** 试听的临时书为 false，播放面板右上角显示“加入书架”。 */
  onShelf: boolean;
  addToShelf: () => void;
  openDownload: (ui: UIContext) => void;
  chapterAction: (ui: UIContext, canonicalIndex: number) => void;
  /** 打开目录前调用：重新读取已下载章节，更新标记和摘要。 */
  refresh: () => Promise<void>;
}

export class ReaderTtsFloatingSession {
  /** 目录标记或离线信息变化时更新，书架上的目录据此重绘。 */
  static readonly CATALOG_REVISION_KEY: string = 'globalTtsCatalogRevision';
  private static audioOffline: AudioOfflineCatalogInfo | null = null;
  private static ownerId: string = '';
  private static releaseListener: ((bookUrl: string) => void) | null = null;
  private static toggleAction: (() => Promise<void>) | null = null;
  private static pausedState: (() => boolean) | null = null;
  private static stopAction: (() => Promise<void> | void) | null = null;
  private static previousAction: (() => void) | null = null;
  private static nextAction: (() => void) | null = null;
  private static positionAction: ((chapterIndex: number, pageIndex: number,
    sourceOffset: number) => Promise<void> | void) | null = null;
  private static preparedPositionAction: ((chapterIndex: number, sourceOffset: number,
    resume: boolean) => Promise<boolean>) | null = null;
  private static speedAction: ((value: number) => void) | null = null;
  private static timerAction: ((minutes: number) => void) | null = null;
  /** 在当前定时上加时；没有定时的会话由 extendTimer 退回成新开一个定时。 */
  private static timerExtendAction: ((minutes: number) => void) | null = null;
  private static voiceAction: (() => void) | null = null;
  private static audioSeekAction: ((positionMs: number) => void) | null = null;
  private static audioSkipAction: ((headSeconds: number, tailSeconds: number) => void) | null = null;
  private static audioSeekByAction: ((deltaMs: number) => void) | null = null;
  private static audioSkipUndoAction: (() => void) | null = null;
  private static watchVideoAction: (() => void) | null = null;
  private static sentenceStepAction: ((direction: number, paragraph: boolean) => void) | null = null;
  private static sentenceTapAction: ((panelOffset: number, beforeLength: number) => void) | null = null;
  // Chapter catalog for the floating panel. Both reader modes publish one: the
  // audio mode from the book source, the TTS mode from the loaded chapters.
  private static catalogTitleLabels: string[] = [];
  private static catalogCachedFlags: boolean[] = [];
  private static catalogCurrentIndex: number = 0;
  private static catalogSelectAction: ((index: number) => void) | null = null;
  private static ttsVoiceLabels: string[] = [];
  private static ttsVoiceSelectedIndex: number = 0;
  private static ttsVoiceSelectAction: ((index: number) => void) | null = null;
  // 被视频等让出声音时暂停的会话主人；用户自己继续播放后清空，就不会在视频结束时替用户做主。
  private static suspendedOwnerId: string = '';
  private static resumeTimerId: number = -1;

  static attach(ownerId: string, bookUrl: string, bookName: string, chapterTitle: string,
    paused: boolean, toggleAction: () => Promise<void>, pausedState: () => boolean,
    stopAction: () => Promise<void> | void): void {
    // 换了会话主人（例如从听书换成朗读）时，上一位发布的离线信息和逐句跳转不再适用；按章定时数的是上一位的章节，也作废。
    if (ReaderTtsFloatingSession.ownerId !== ownerId) {
      ReaderTtsFloatingSession.audioOffline = null;
      ReaderTtsFloatingSession.watchVideoAction = null;
      ReaderTtsFloatingSession.clearSentenceControl();
      ReaderTtsFloatingSession.resetChapterTimer();
    }
    const previousBookUrl = ReaderTtsFloatingSession.isActive() ? AppStorage.get<string>('globalTtsBookUrl') || '' : '';
    if (!paused || ReaderTtsFloatingSession.ownerId !== ownerId) ReaderTtsFloatingSession.suspendedOwnerId = '';
    ReaderTtsFloatingSession.ownerId = ownerId;
    ReaderTtsFloatingSession.toggleAction = toggleAction;
    ReaderTtsFloatingSession.pausedState = pausedState;
    ReaderTtsFloatingSession.stopAction = stopAction;
    AppStorage.setOrCreate('globalTtsActive', true);
    AppStorage.setOrCreate('globalTtsPaused', paused);
    AppStorage.setOrCreate('globalTtsBookUrl', bookUrl);
    readStatsTracker.setTtsActive(paused ? '' : bookUrl);
    AppStorage.setOrCreate('globalTtsBookName', bookName || '正在朗读');
    AppStorage.setOrCreate('globalTtsChapterTitle', chapterTitle || '');
    AppStorage.setOrCreate('globalTtsMode', 'tts');
    AppStorage.setOrCreate('globalTtsVoiceCode', '');
    AppStorage.setOrCreate('globalTtsStatusText', '');
    AppStorage.setOrCreate('globalTtsBusy', false);
    ReaderTtsFloatingSession.notifyChanged();
    // 没经过 clear 直接换成另一本书时，上一本也算播完了。
    const listener = ReaderTtsFloatingSession.releaseListener;
    if (listener && previousBookUrl && previousBookUrl !== bookUrl) listener(previousBookUrl);
  }

  static update(ownerId: string, bookName: string, chapterTitle: string, paused: boolean): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    if (!paused) ReaderTtsFloatingSession.suspendedOwnerId = '';
    const nextName = bookName || '正在朗读';
    const nextTitle = chapterTitle || '';
    const changed = AppStorage.get<boolean>('globalTtsPaused') !== paused ||
      AppStorage.get<string>('globalTtsBookName') !== nextName ||
      AppStorage.get<string>('globalTtsChapterTitle') !== nextTitle;
    if (!changed) return;
    AppStorage.setOrCreate('globalTtsActive', true);
    AppStorage.setOrCreate('globalTtsPaused', paused);
    AppStorage.setOrCreate('globalTtsBookName', nextName);
    AppStorage.setOrCreate('globalTtsChapterTitle', nextTitle);
    readStatsTracker.setTtsActive(paused ? '' : AppStorage.get<string>('globalTtsBookUrl') || '');
    ReaderTtsFloatingSession.notifyChanged();
  }

  static configureControls(ownerId: string, previousAction: () => void, nextAction: () => void,
    speedAction: (value: number) => void, timerAction: (minutes: number) => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    ReaderTtsFloatingSession.previousAction = previousAction;
    ReaderTtsFloatingSession.nextAction = nextAction;
    ReaderTtsFloatingSession.speedAction = speedAction;
    ReaderTtsFloatingSession.timerAction = timerAction;
  }

  static configureTimerExtend(ownerId: string, extendAction: (minutes: number) => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    ReaderTtsFloatingSession.timerExtendAction = extendAction;
  }

  static configurePositionControl(ownerId: string,
    positionAction: (chapterIndex: number, pageIndex: number, sourceOffset: number) => Promise<void> | void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    ReaderTtsFloatingSession.positionAction = positionAction;
  }

  static configurePreparedPositionControl(ownerId: string,
    action: (chapterIndex: number, sourceOffset: number, resume: boolean) => Promise<boolean>): void {
    if (ReaderTtsFloatingSession.isOwner(ownerId)) ReaderTtsFloatingSession.preparedPositionAction = action;
  }

  static async jumpToPreparedPosition(ownerId: string, chapterIndex: number, sourceOffset: number,
    resume: boolean): Promise<boolean> {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return false;
    const action = ReaderTtsFloatingSession.preparedPositionAction;
    return action ? await action(chapterIndex, sourceOffset, resume) : false;
  }

  static configureTtsVoices(ownerId: string, labels: string[], selectedIndex: number,
    selectAction: (index: number) => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    const nextLabels = labels.slice();
    const nextIndex = Math.max(0, Math.min(Math.round(selectedIndex || 0), Math.max(0, nextLabels.length - 1)));
    const labelsChanged = nextLabels.length !== ReaderTtsFloatingSession.ttsVoiceLabels.length ||
      nextLabels.some((label: string, index: number) =>
        label !== ReaderTtsFloatingSession.ttsVoiceLabels[index]);
    const indexChanged = nextIndex !== ReaderTtsFloatingSession.ttsVoiceSelectedIndex;
    ReaderTtsFloatingSession.ttsVoiceLabels = nextLabels;
    ReaderTtsFloatingSession.ttsVoiceSelectedIndex = nextIndex;
    ReaderTtsFloatingSession.ttsVoiceSelectAction = selectAction;
    const voiceLabel = nextLabels[nextIndex] || '';
    const labelChanged = AppStorage.get<string>('globalTtsVoiceCode') !== voiceLabel;
    if (labelChanged) AppStorage.setOrCreate('globalTtsVoiceCode', voiceLabel);
    if (labelsChanged || indexChanged || labelChanged) ReaderTtsFloatingSession.notifyVoiceChanged();
  }

  static ttsVoiceTitles(): string[] {
    return ReaderTtsFloatingSession.ttsVoiceLabels.slice();
  }

  static ttsVoiceIndex(): number {
    return ReaderTtsFloatingSession.ttsVoiceSelectedIndex;
  }

  static selectTtsVoice(index: number): void {
    const target = Math.max(0, Math.min(Math.round(index || 0),
      Math.max(0, ReaderTtsFloatingSession.ttsVoiceLabels.length - 1)));
    ReaderTtsFloatingSession.ttsVoiceSelectedIndex = target;
    AppStorage.setOrCreate('globalTtsVoiceCode', ReaderTtsFloatingSession.ttsVoiceLabels[target] || '');
    const action = ReaderTtsFloatingSession.ttsVoiceSelectAction;
    if (action) action(target);
    ReaderTtsFloatingSession.notifyVoiceChanged();
  }

  static configureAudioControls(ownerId: string, voiceCode: string,
    voiceAction: () => void, seekAction: (positionMs: number) => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.voiceAction = voiceAction;
    ReaderTtsFloatingSession.audioSeekAction = seekAction;
    AppStorage.setOrCreate('globalTtsMode', 'audio');
    AppStorage.setOrCreate('globalTtsVoiceCode', voiceCode || '默认');
  }

  /**
   * 听视频：面板和伴生条按听书的样子显示进度与前进后退，另有“看画面”回到播放页；
   * 没有音色、下载和跳过片头片尾。
   */
  static configureVideoControls(ownerId: string, seekAction: (positionMs: number) => void,
    seekByAction: (deltaMs: number) => void, watchAction: () => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.audioSeekAction = seekAction;
    ReaderTtsFloatingSession.audioSeekByAction = seekByAction;
    ReaderTtsFloatingSession.watchVideoAction = watchAction;
    AppStorage.setOrCreate('globalTtsMode', 'video');
    AppStorage.setOrCreate('globalTtsVoiceCode', '');
  }

  static watchVideo(): void {
    const action = ReaderTtsFloatingSession.watchVideoAction;
    if (action) action();
  }

  static updateAudioProgress(ownerId: string, positionMs: number, durationMs: number): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    const nextDuration = Math.max(0, durationMs || 0);
    const nextPosition = Math.max(0, Math.min(positionMs || 0, nextDuration || positionMs || 0));
    if (AppStorage.get<number>('globalTtsAudioPositionMs') !== nextPosition) {
      AppStorage.setOrCreate('globalTtsAudioPositionMs', nextPosition);
    }
    if (AppStorage.get<number>('globalTtsAudioDurationMs') !== nextDuration) {
      AppStorage.setOrCreate('globalTtsAudioDurationMs', nextDuration);
    }
  }

  /** 听书取地址、缓冲或失败时的提示；busy 表示正在加载，面板和胶囊据此显示加载状态。 */
  static updateStatus(ownerId: string, text: string, busy: boolean): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    if (AppStorage.get<string>('globalTtsStatusText') !== text) {
      AppStorage.setOrCreate('globalTtsStatusText', text);
    }
    if (AppStorage.get<boolean>('globalTtsBusy') !== busy) {
      AppStorage.setOrCreate('globalTtsBusy', busy);
    }
  }

  static seekAudio(positionMs: number): void {
    const action = ReaderTtsFloatingSession.audioSeekAction;
    if (action) action(Math.max(0, positionMs || 0));
  }

  /**
   * 听书的跳过片头片尾与前进/后退。秒数放进 AppStorage 给面板显示；
   * 前进/后退按播放器的实时位置算，连点几下不会因为面板上的位置一秒才刷新一次而少走。
   */
  static configureAudioSkip(ownerId: string, headSeconds: number, tailSeconds: number,
    skipAction: (headSeconds: number, tailSeconds: number) => void, seekByAction: (deltaMs: number) => void,
    undoAction: () => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.audioSkipAction = skipAction;
    ReaderTtsFloatingSession.audioSeekByAction = seekByAction;
    ReaderTtsFloatingSession.audioSkipUndoAction = undoAction;
    ReaderTtsFloatingSession.updateAudioSkip(ownerId, headSeconds, tailSeconds);
  }

  static updateAudioSkip(ownerId: string, headSeconds: number, tailSeconds: number): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    if (AppStorage.get<number>('globalTtsAudioSkipHead') !== headSeconds) {
      AppStorage.setOrCreate('globalTtsAudioSkipHead', headSeconds);
    }
    if (AppStorage.get<number>('globalTtsAudioSkipTail') !== tailSeconds) {
      AppStorage.setOrCreate('globalTtsAudioSkipTail', tailSeconds);
    }
  }

  static setAudioSkip(headSeconds: number, tailSeconds: number): void {
    const action = ReaderTtsFloatingSession.audioSkipAction;
    if (action) action(headSeconds, tailSeconds);
  }

  static seekAudioBy(deltaMs: number): void {
    const action = ReaderTtsFloatingSession.audioSeekByAction;
    if (action) action(deltaMs);
  }

  /** 跳过后面板弹出的提示；undoLabel 为空时只有文字。序号变化时面板重新计时显示。 */
  static showAudioSkipNotice(ownerId: string, text: string, undoLabel: string): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    AppStorage.setOrCreate('globalTtsAudioSkipNotice', text);
    AppStorage.setOrCreate('globalTtsAudioSkipUndo', undoLabel);
    const serial = AppStorage.get<number>('globalTtsAudioSkipNoticeSerial') || 0;
    AppStorage.setOrCreate('globalTtsAudioSkipNoticeSerial', serial + 1);
  }

  static undoAudioSkip(): void {
    const action = ReaderTtsFloatingSession.audioSkipUndoAction;
    if (action) action();
  }

  /**
   * 朗读的上一句/下一句（paragraph 为 true 时按段）和点正文跳读。只有能按原文位置重新开读的主人才配置；
   * 面板按 globalTtsSentenceControl 决定显不显示这些入口。tapAction 收到点在面板文字（前文+当前句+后文）里的位置，
   * 以及面板当时显示的前文长度，主人据此判断面板是否已刷新到最新一句。
   */
  static configureSentenceControl(ownerId: string, stepAction: (direction: number, paragraph: boolean) => void,
    tapAction: (panelOffset: number, beforeLength: number) => void): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.sentenceStepAction = stepAction;
    ReaderTtsFloatingSession.sentenceTapAction = tapAction;
    if (AppStorage.get<boolean>('globalTtsSentenceControl') !== true) {
      AppStorage.setOrCreate('globalTtsSentenceControl', true);
    }
  }

  private static clearSentenceControl(): void {
    ReaderTtsFloatingSession.sentenceStepAction = null;
    ReaderTtsFloatingSession.sentenceTapAction = null;
    if (AppStorage.get<boolean>('globalTtsSentenceControl') !== false) {
      AppStorage.setOrCreate('globalTtsSentenceControl', false);
    }
  }

  static stepSentence(direction: number, paragraph: boolean): void {
    const action = ReaderTtsFloatingSession.sentenceStepAction;
    if (action) action(direction, paragraph);
  }

  static jumpToPanelText(panelOffset: number, beforeLength: number): void {
    const action = ReaderTtsFloatingSession.sentenceTapAction;
    if (action) action(panelOffset, beforeLength);
  }

  static openVoice(): void {
    const action = ReaderTtsFloatingSession.voiceAction;
    if (action) action();
  }

  static configureCatalog(ownerId: string, titles: string[], currentIndex: number,
    selectAction: (index: number) => void, cachedFlags: boolean[] = []): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.catalogTitleLabels = titles.slice();
    // Published alongside the titles so a catalog opened from another page (the
    // shelf) can render the cache chip without resolving the book itself.
    ReaderTtsFloatingSession.catalogCachedFlags = cachedFlags.slice();
    ReaderTtsFloatingSession.catalogCurrentIndex = currentIndex;
    ReaderTtsFloatingSession.catalogSelectAction = selectAction;
    ReaderTtsFloatingSession.updateCatalogChapterAvailability(currentIndex);
  }

  static updateCatalogIndex(ownerId: string, currentIndex: number): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    if (ReaderTtsFloatingSession.catalogCurrentIndex === currentIndex) return;
    ReaderTtsFloatingSession.catalogCurrentIndex = currentIndex;
    ReaderTtsFloatingSession.updateCatalogChapterAvailability(currentIndex);
  }

  static catalogTitles(): string[] {
    return ReaderTtsFloatingSession.catalogTitleLabels.slice();
  }

  /** 目录里第 index 章的标题，越界为空串。只取几章时用它，不复制整个目录。 */
  static catalogTitleAt(index: number): string {
    return ReaderTtsFloatingSession.catalogTitleLabels[index] ?? '';
  }

  /** 目录里正在读的那一章（下标）与章数；没有目录时章数为 0。按章定时用它写“读完第几章后停止”。 */
  static catalogPosition(): number[] {
    return [ReaderTtsFloatingSession.catalogCurrentIndex, ReaderTtsFloatingSession.catalogTitleLabels.length];
  }

  /**
   * Cache flag for one chapter, in the canonical chapter order published by
   * `configureCatalog` (i.e. pass a canonical index, not a display one).
   */
  static catalogCachedFlag(canonicalIndex: number): boolean {
    return ReaderTtsFloatingSession.catalogCachedFlags[canonicalIndex] === true;
  }

  /** Owner of the session currently holding the catalog, for re-publishers. */
  static currentOwnerId(): string {
    return ReaderTtsFloatingSession.ownerId;
  }

  /**
   * Refreshes the cache snapshot of an already-published catalog. Every entry point
   * calls this right before it opens the catalog, so a chapter cached mid-session
   * shows up immediately instead of waiting for the next `configureCatalog`.
   * `ownerId` guards against a page that no longer owns the session clobbering it.
   */
  static updateCatalogCachedFlags(ownerId: string, cachedFlags: boolean[]): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.catalogCachedFlags = cachedFlags.slice();
    ReaderTtsFloatingSession.bumpCatalogRevision();
  }

  static configureAudioOffline(ownerId: string, info: AudioOfflineCatalogInfo | null): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    ReaderTtsFloatingSession.audioOffline = info;
    ReaderTtsFloatingSession.bumpCatalogRevision();
  }

  static audioOfflineInfo(): AudioOfflineCatalogInfo | null {
    return ReaderTtsFloatingSession.audioOffline;
  }

  private static bumpCatalogRevision(): void {
    AppStorage.setOrCreate(ReaderTtsFloatingSession.CATALOG_REVISION_KEY,
      (AppStorage.get<number>(ReaderTtsFloatingSession.CATALOG_REVISION_KEY) || 0) + 1);
  }

  /**
   * Count-only accessor. Index math and row decoration run per visible row, and
   * `catalogTitles()` would copy the whole label array every call.
   */
  static catalogCount(): number {
    return ReaderTtsFloatingSession.catalogTitleLabels.length;
  }

  static catalogIndex(): number {
    return ReaderTtsFloatingSession.catalogCurrentIndex;
  }

  static selectCatalogIndex(index: number): void {
    const action = ReaderTtsFloatingSession.catalogSelectAction;
    if (action) action(index);
  }

  static updateDetails(ownerId: string, content: string, textBefore: string, currentText: string,
    textAfter: string, cover: ResourceStr, coverFrame: ResourceStr,
    chapterProgress: string, speed: number, timerMinutes: number, timerRemainingSeconds: number,
    canPrevious: boolean, canNext: boolean, progress: number = 0, chapterPercent: number = -1): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    // 主题封面、书框是 $r() 资源，每次取都是新对象：按引用比会每秒重写一次，订阅它的页面跟着刷新。
    if (!ReaderTtsFloatingSession.sameResource(AppStorage.get<ResourceStr>('globalTtsCover'), cover)) {
      AppStorage.setOrCreate<ResourceStr>('globalTtsCover', cover);
    }
    if (!ReaderTtsFloatingSession.sameResource(AppStorage.get<ResourceStr>('globalTtsCoverFrame'), coverFrame)) {
      AppStorage.setOrCreate<ResourceStr>('globalTtsCoverFrame', coverFrame);
    }
    if (AppStorage.get<string>('globalTtsContent') !== content) {
      AppStorage.setOrCreate('globalTtsContent', content);
    }
    if (AppStorage.get<string>('globalTtsTextBefore') !== textBefore) {
      AppStorage.setOrCreate('globalTtsTextBefore', textBefore);
    }
    if (AppStorage.get<string>('globalTtsCurrentText') !== currentText) {
      AppStorage.setOrCreate('globalTtsCurrentText', currentText);
    }
    if (AppStorage.get<string>('globalTtsTextAfter') !== textAfter) {
      AppStorage.setOrCreate('globalTtsTextAfter', textAfter);
    }
    if (AppStorage.get<string>('globalTtsChapterProgress') !== chapterProgress) {
      AppStorage.setOrCreate('globalTtsChapterProgress', chapterProgress);
    }
    const normalizedProgress = Math.max(0, Math.min(100, progress || 0));
    if (AppStorage.get<number>('globalTtsProgress') !== normalizedProgress) {
      AppStorage.setOrCreate('globalTtsProgress', normalizedProgress);
    }
    // 本章进度（0–100，-1 表示没有）：首页伴生条的进度线用它，整本进度在长书里几乎不动。
    const normalizedChapter = chapterPercent < 0 ? -1 : Math.max(0, Math.min(100, chapterPercent));
    if (AppStorage.get<number>('globalTtsChapterPercent') !== normalizedChapter) {
      AppStorage.setOrCreate('globalTtsChapterPercent', normalizedChapter);
    }
    if (AppStorage.get<number>('globalTtsSpeed') !== speed) {
      AppStorage.setOrCreate('globalTtsSpeed', speed);
    }
    if (AppStorage.get<number>('globalTtsTimerMinutes') !== timerMinutes) {
      AppStorage.setOrCreate('globalTtsTimerMinutes', timerMinutes);
    }
    if (AppStorage.get<number>('globalTtsTimerRemainingSeconds') !== timerRemainingSeconds) {
      AppStorage.setOrCreate('globalTtsTimerRemainingSeconds', timerRemainingSeconds);
    }
    if (AppStorage.get<boolean>('globalTtsCanPrevious') !== canPrevious) {
      AppStorage.setOrCreate('globalTtsCanPrevious', canPrevious);
    }
    if (AppStorage.get<boolean>('globalTtsCanNext') !== canNext) {
      AppStorage.setOrCreate('globalTtsCanNext', canNext);
    }
    // These fields are StorageLink-backed and update their consumers directly. Bumping the
    // global revision for every audio position tick rebuilt the capsule once per second.
  }

  private static sameResource(current: ResourceStr | undefined, next: ResourceStr): boolean {
    if (current === next) return true;
    if (current === undefined || typeof current === 'string' || typeof next === 'string') return false;
    return JSON.stringify(current) === JSON.stringify(next);
  }

  static updateTimer(ownerId: string, timerMinutes: number, timerRemainingSeconds: number): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    if (AppStorage.get<number>('globalTtsTimerMinutes') !== timerMinutes) {
      AppStorage.setOrCreate('globalTtsTimerMinutes', timerMinutes);
    }
    if (AppStorage.get<number>('globalTtsTimerRemainingSeconds') !== timerRemainingSeconds) {
      AppStorage.setOrCreate('globalTtsTimerRemainingSeconds', timerRemainingSeconds);
    }
  }

  static updatePosition(ownerId: string, chapterIndex: number, offsetStart: number, offsetEnd: number): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    const changed = AppStorage.get<number>('globalTtsChapterIndex') !== chapterIndex ||
      AppStorage.get<number>('globalTtsOffsetStart') !== offsetStart ||
      AppStorage.get<number>('globalTtsOffsetEnd') !== offsetEnd;
    if (!changed) return;
    AppStorage.setOrCreate('globalTtsChapterIndex', chapterIndex);
    AppStorage.setOrCreate('globalTtsOffsetStart', offsetStart);
    AppStorage.setOrCreate('globalTtsOffsetEnd', offsetEnd);
    // A reopened reader is a separate mirror while the retained original page still owns TTS.
    // Publish every changed range; page lifecycle overlap cannot be used to decide whether a mirror exists.
    ReaderTtsFloatingSession.notifyChanged();
  }

  static isOwner(ownerId: string): boolean {
    return !!ownerId && ReaderTtsFloatingSession.ownerId === ownerId &&
      (AppStorage.get<boolean>('globalTtsActive') || false);
  }

  static isActive(): boolean {
    return !!ReaderTtsFloatingSession.ownerId &&
      (AppStorage.get<boolean>('globalTtsActive') || false);
  }

  static async toggle(): Promise<void> {
    const action = ReaderTtsFloatingSession.toggleAction;
    if (action) {
      await action();
      const pausedState = ReaderTtsFloatingSession.pausedState;
      if (pausedState && ReaderTtsFloatingSession.isActive()) {
        const paused = pausedState();
        AppStorage.setOrCreate('globalTtsPaused', paused);
        readStatsTracker.setTtsActive(
          paused ? '' : AppStorage.get<string>('globalTtsBookUrl') || '');
        ReaderTtsFloatingSession.notifyChanged();
      }
    }
  }

  /** 正在朗读/听书时暂停，已暂停或没在播放则不动。 */
  static async pause(): Promise<void> {
    if (!ReaderTtsFloatingSession.isActive()) return;
    if (ReaderTtsFloatingSession.currentlyPaused()) return;
    await ReaderTtsFloatingSession.toggle();
  }

  /**
   * App 内其他声音（视频）要出声前调用：正在朗读/听书就暂停，并记下是它让出来的，
   * 对方结束后由 resumeAfterOtherAudio() 接着播。
   * 必须赶在对方出声之前：同一应用内的音频流也会被系统按焦点打断，打断后底层播放器自认已暂停，
   * 上层和系统媒体控件却仍显示在播（进度在走、没有声音），这时再来暂停会被跳过，之后也不会自动恢复。
   */
  static async suspendForOtherAudio(): Promise<void> {
    ReaderTtsFloatingSession.clearResumeTimer();
    if (!ReaderTtsFloatingSession.isActive() || ReaderTtsFloatingSession.currentlyPaused()) return;
    const owner = ReaderTtsFloatingSession.ownerId;
    await ReaderTtsFloatingSession.toggle();
    if (ReaderTtsFloatingSession.isOwner(owner) && ReaderTtsFloatingSession.currentlyPaused()) {
      ReaderTtsFloatingSession.suspendedOwnerId = owner;
    }
  }

  /**
   * 让出声音的一方结束后调用。只恢复被 suspendForOtherAudio() 暂停的那一次会话；
   * 期间用户自己继续过、停掉或换了书都不再动。稍等一会儿，等对方的播放器释放完再出声。
   */
  static resumeAfterOtherAudio(delayMs: number = 400): void {
    const owner = ReaderTtsFloatingSession.suspendedOwnerId;
    ReaderTtsFloatingSession.suspendedOwnerId = '';
    ReaderTtsFloatingSession.clearResumeTimer();
    if (!owner) return;
    ReaderTtsFloatingSession.resumeTimerId = setTimeout((): void => {
      ReaderTtsFloatingSession.resumeTimerId = -1;
      if (!ReaderTtsFloatingSession.isOwner(owner) || !ReaderTtsFloatingSession.currentlyPaused()) return;
      ReaderTtsFloatingSession.toggle().catch((error: Error) => {
        console.warn('恢复朗读/听书失败:', error);
      });
    }, Math.max(0, delayMs));
  }

  private static currentlyPaused(): boolean {
    const pausedState = ReaderTtsFloatingSession.pausedState;
    return pausedState ? pausedState() : (AppStorage.get<boolean>('globalTtsPaused') || false);
  }

  private static clearResumeTimer(): void {
    if (ReaderTtsFloatingSession.resumeTimerId >= 0) clearTimeout(ReaderTtsFloatingSession.resumeTimerId);
    ReaderTtsFloatingSession.resumeTimerId = -1;
  }

  static stop(): void {
    const action = ReaderTtsFloatingSession.stopAction;
    if (action) {
      Promise.resolve(action()).catch((error: Error) => {
        console.warn('停止后台播放失败:', error);
      });
      return;
    }
    ReaderTtsFloatingSession.clear();
  }

  /** 这本书正在朗读或听书（暂停也算），书架胶囊和系统媒体控件还挂着它。 */
  static isPlayingBook(bookUrl: string): boolean {
    return !!bookUrl && ReaderTtsFloatingSession.isActive() &&
      AppStorage.get<string>('globalTtsBookUrl') === bookUrl;
  }

  /** 会话结束时收到结束的是哪本书，试听后不加入书架的临时书靠它在停播后再删。 */
  static setReleaseListener(listener: ((bookUrl: string) => void) | null): void {
    ReaderTtsFloatingSession.releaseListener = listener;
  }

  static previous(): void {
    const action = ReaderTtsFloatingSession.previousAction;
    if (action) action();
  }

  static next(): void {
    const action = ReaderTtsFloatingSession.nextAction;
    if (action) action();
  }

  static async jumpToPosition(chapterIndex: number, pageIndex: number, sourceOffset: number = -1): Promise<void> {
    const action = ReaderTtsFloatingSession.positionAction;
    if (action) await Promise.resolve(action(chapterIndex, pageIndex, sourceOffset));
  }

  static setSpeed(value: number): void {
    const nextSpeed = PlaybackSpeed.normalize(value);
    // The bookshelf retains its own host page. Publish the shared panel state before dispatching
    // to the hidden reader owner so every mounted instance updates in the same UI turn.
    AppStorage.setOrCreate('globalTtsSpeed', nextSpeed);
    const action = ReaderTtsFloatingSession.speedAction;
    if (action) action(nextSpeed);
  }

  /**
   * 按章定时：读完几章（有声书是几集）后停。还剩几章（含正在读的这一章）由会话统一记在 AppStorage，
   * 持有方不另存，只在一章自然读完、正要接着下一章时调 finishChapterForTimer 问一声；手动跳章不算数。
   * 和按分钟定时互斥：开一个就关掉另一个。持有方用 configureChapterTimer 声明支持，面板据此显示“按章节”。
   */
  static readonly CHAPTER_TIMER_MAX: number = 20;

  static configureChapterTimer(ownerId: string, supported: boolean): void {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return;
    if (AppStorage.get<boolean>('globalTtsChapterTimerSupported') !== supported) {
      AppStorage.setOrCreate('globalTtsChapterTimerSupported', supported);
    }
    if (!supported) ReaderTtsFloatingSession.resetChapterTimer();
  }

  static setChapterTimer(chapters: number): void {
    const next = Math.max(0, Math.min(ReaderTtsFloatingSession.CHAPTER_TIMER_MAX, Math.round(chapters || 0)));
    if (next > 0 && (AppStorage.get<number>('globalTtsTimerMinutes') || 0) > 0) {
      ReaderTtsFloatingSession.setTimer(0, true);
    }
    AppStorage.setOrCreate('globalTtsTimerChapters', next);
    AppStorage.setOrCreate('globalTtsTimerChaptersTotal', next);
  }

  static chapterTimerRemaining(): number {
    return Math.max(0, AppStorage.get<number>('globalTtsTimerChapters') || 0);
  }

  /** 读完正在读的这一章就要停：持有方不必提前合成下一章。 */
  static chapterTimerEndsWithCurrent(): boolean {
    return ReaderTtsFloatingSession.chapterTimerRemaining() === 1;
  }

  /**
   * 持有方：一章（一集）自然读完、正要接着读下一章时调用。到数了返回 true，定时随之关闭，
   * 持有方停在下一章开头、保持暂停；没开或还没到数返回 false，照常往下读。
   */
  static finishChapterForTimer(ownerId: string): boolean {
    if (!ReaderTtsFloatingSession.isOwner(ownerId)) return false;
    const remaining = ReaderTtsFloatingSession.chapterTimerRemaining();
    if (remaining <= 0) return false;
    if (remaining <= 1) {
      ReaderTtsFloatingSession.resetChapterTimer();
      return true;
    }
    AppStorage.setOrCreate('globalTtsTimerChapters', remaining - 1);
    return false;
  }

  private static resetChapterTimer(): void {
    if ((AppStorage.get<number>('globalTtsTimerChapters') || 0) !== 0) {
      AppStorage.setOrCreate('globalTtsTimerChapters', 0);
    }
    if ((AppStorage.get<number>('globalTtsTimerChaptersTotal') || 0) !== 0) {
      AppStorage.setOrCreate('globalTtsTimerChaptersTotal', 0);
    }
  }

  /** quiet：按章定时接手时关掉分钟定时，不用再提示一次“已关闭”。 */
  static setTimer(minutes: number, quiet: boolean = false): void {
    const nextMinutes = Math.max(0, Math.round(minutes || 0));
    if (nextMinutes > 0) ReaderTtsFloatingSession.resetChapterTimer();
    AppStorage.setOrCreate('globalTtsTimerMinutes', nextMinutes);
    if (nextMinutes <= 0) AppStorage.setOrCreate('globalTtsTimerRemainingSeconds', 0);
    const action = ReaderTtsFloatingSession.timerAction;
    ReaderTtsFloatingSession.quietTimerChange = quiet;
    try {
      if (action) action(nextMinutes);
    } finally {
      ReaderTtsFloatingSession.quietTimerChange = false;
    }
  }

  private static quietTimerChange: boolean = false;

  /** 持有方的定时回调里看这个：为 true 时是按章定时顺手关掉分钟定时，不用提示“已关闭朗读定时”。 */
  static isQuietTimerChange(): boolean {
    return ReaderTtsFloatingSession.quietTimerChange;
  }

  /**
   * 在剩余时间上再加几分钟。总时长一起加，播放面板的倒计时细环按“剩余 / 总时长”画，
   * 加时后比例不会突然跳满。没有进行中的定时就当作新开一个。
   * 负数是缩短：剩余不够扣就直接关掉定时；没有定时时缩短不做任何事。
   */
  static extendTimer(minutes: number): void {
    const add = Math.round(minutes || 0);
    if (add === 0) return;
    const current = AppStorage.get<number>('globalTtsTimerMinutes') || 0;
    const remaining = AppStorage.get<number>('globalTtsTimerRemainingSeconds') || 0;
    const extend = ReaderTtsFloatingSession.timerExtendAction;
    if (add < 0) {
      if (current <= 0 || remaining <= 0) return;
      if (remaining + add * 60 <= 0 || !extend) {
        ReaderTtsFloatingSession.setTimer(remaining + add * 60 <= 0 ? 0 : Math.ceil(remaining / 60) + add);
        return;
      }
    } else if (current <= 0 || !extend) {
      ReaderTtsFloatingSession.setTimer(add);
      return;
    }
    AppStorage.setOrCreate('globalTtsTimerMinutes', current + add);
    AppStorage.setOrCreate('globalTtsTimerRemainingSeconds', remaining + add * 60);
    extend(add);
  }

  static async stopOther(ownerId: string): Promise<void> {
    if (!ReaderTtsFloatingSession.isActive() || ReaderTtsFloatingSession.isOwner(ownerId)) {
      return;
    }
    const action = ReaderTtsFloatingSession.stopAction;
    if (action) {
      await Promise.resolve(action());
    } else {
      ReaderTtsFloatingSession.clear();
    }
  }

  private static updateCatalogChapterAvailability(currentIndex: number): void {
    const count = ReaderTtsFloatingSession.catalogTitleLabels.length;
    const canPrevious = count > 0 && currentIndex > 0;
    const canNext = count > 0 && currentIndex < count - 1;
    if (AppStorage.get<boolean>('globalTtsCanPrevious') !== canPrevious) {
      AppStorage.setOrCreate('globalTtsCanPrevious', canPrevious);
    }
    if (AppStorage.get<boolean>('globalTtsCanNext') !== canNext) {
      AppStorage.setOrCreate('globalTtsCanNext', canNext);
    }
  }

  static clear(ownerId: string = ''): void {
    if (ownerId && ReaderTtsFloatingSession.ownerId !== ownerId) {
      return;
    }
    const releasedBookUrl = AppStorage.get<string>('globalTtsBookUrl') || '';
    ReaderTtsFloatingSession.suspendedOwnerId = '';
    ReaderTtsFloatingSession.clearResumeTimer();
    ReaderTtsFloatingSession.ownerId = '';
    ReaderTtsFloatingSession.toggleAction = null;
    ReaderTtsFloatingSession.pausedState = null;
    ReaderTtsFloatingSession.stopAction = null;
    ReaderTtsFloatingSession.previousAction = null;
    ReaderTtsFloatingSession.nextAction = null;
    ReaderTtsFloatingSession.positionAction = null;
    ReaderTtsFloatingSession.preparedPositionAction = null;
    ReaderTtsFloatingSession.speedAction = null;
    ReaderTtsFloatingSession.timerAction = null;
    ReaderTtsFloatingSession.timerExtendAction = null;
    ReaderTtsFloatingSession.voiceAction = null;
    ReaderTtsFloatingSession.audioSeekAction = null;
    ReaderTtsFloatingSession.audioSkipAction = null;
    ReaderTtsFloatingSession.audioSeekByAction = null;
    ReaderTtsFloatingSession.audioSkipUndoAction = null;
    ReaderTtsFloatingSession.watchVideoAction = null;
    ReaderTtsFloatingSession.clearSentenceControl();
    ReaderTtsFloatingSession.catalogTitleLabels = [];
    ReaderTtsFloatingSession.catalogCachedFlags = [];
    ReaderTtsFloatingSession.catalogCurrentIndex = 0;
    ReaderTtsFloatingSession.catalogSelectAction = null;
    ReaderTtsFloatingSession.audioOffline = null;
    ReaderTtsFloatingSession.ttsVoiceLabels = [];
    ReaderTtsFloatingSession.ttsVoiceSelectedIndex = 0;
    ReaderTtsFloatingSession.ttsVoiceSelectAction = null;
    AppStorage.setOrCreate('globalTtsActive', false);
    AppStorage.setOrCreate('globalTtsPaused', false);
    AppStorage.setOrCreate('globalTtsBookUrl', '');
    readStatsTracker.setTtsActive('');
    AppStorage.setOrCreate('globalTtsBookName', '');
    AppStorage.setOrCreate('globalTtsChapterTitle', '');
    AppStorage.setOrCreate('globalTtsMode', '');
    AppStorage.setOrCreate('globalTtsVoiceCode', '');
    AppStorage.setOrCreate('globalTtsAudioPositionMs', 0);
    AppStorage.setOrCreate('globalTtsAudioDurationMs', 0);
    AppStorage.setOrCreate('globalTtsAudioSkipHead', 0);
    AppStorage.setOrCreate('globalTtsAudioSkipTail', 0);
    AppStorage.setOrCreate('globalTtsAudioSkipNotice', '');
    AppStorage.setOrCreate('globalTtsAudioSkipUndo', '');
    AppStorage.setOrCreate('globalTtsStatusText', '');
    AppStorage.setOrCreate('globalTtsBusy', false);
    AppStorage.setOrCreate<ResourceStr>('globalTtsCover', '');
    AppStorage.setOrCreate<ResourceStr>('globalTtsCoverFrame', '');
    AppStorage.setOrCreate('globalTtsContent', '');
    AppStorage.setOrCreate('globalTtsTextBefore', '');
    AppStorage.setOrCreate('globalTtsCurrentText', '');
    AppStorage.setOrCreate('globalTtsTextAfter', '');
    AppStorage.setOrCreate('globalTtsChapterProgress', '');
    AppStorage.setOrCreate('globalTtsProgress', 0);
    AppStorage.setOrCreate('globalTtsChapterPercent', -1);
    AppStorage.setOrCreate('globalTtsSpeed', 1);
    AppStorage.setOrCreate('globalTtsTimerMinutes', 0);
    AppStorage.setOrCreate('globalTtsTimerRemainingSeconds', 0);
    AppStorage.setOrCreate('globalTtsTimerChapters', 0);
    AppStorage.setOrCreate('globalTtsTimerChaptersTotal', 0);
    AppStorage.setOrCreate('globalTtsChapterTimerSupported', false);
    AppStorage.setOrCreate('globalTtsCanPrevious', false);
    AppStorage.setOrCreate('globalTtsCanNext', false);
    AppStorage.setOrCreate('globalTtsChapterIndex', -1);
    AppStorage.setOrCreate('globalTtsOffsetStart', -1);
    AppStorage.setOrCreate('globalTtsOffsetEnd', -1);
    AppStorage.setOrCreate('globalTtsVoiceRevision', 0);
    AppStorage.setOrCreate('globalTtsAudioCatalogReverseOrder', false);
    ReaderTtsFloatingSession.notifyChanged();
    const listener = ReaderTtsFloatingSession.releaseListener;
    if (listener && releasedBookUrl) listener(releasedBookUrl);
  }

  private static notifyChanged(): void {
    const revision = AppStorage.get<number>('globalTtsRevision') || 0;
    AppStorage.setOrCreate('globalTtsRevision', revision + 1);
  }

  private static notifyVoiceChanged(): void {
    const revision = AppStorage.get<number>('globalTtsVoiceRevision') || 0;
    AppStorage.setOrCreate('globalTtsVoiceRevision', revision + 1);
  }
}
