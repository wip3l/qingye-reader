import { router } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import http from '@ohos.net.http';
import fs from '@ohos.file.fs';
import { HttpTTS, JsRuntime, sleepMs } from '@legado/sourceengine';
import { AppCookies } from '../platform/Cookies';
import { TtsAvAudioPlayer } from './TtsAvAudioPlayer';
import { AudioRatioCue, PcmPlaybackCue, TtsPcmAudioPlayer } from './TtsPcmAudioPlayer';
import { HdsFeedback } from './HdsFeedback';
import { PcmTimeStretch } from './PcmTimeStretch';

class TtsRequestRule {
  url: string = '';
  method: string = 'GET';
  headers: Record<string, string> = {};
  body: string = '';
  charset: string = 'utf-8';
  bodyJs: string = '';
  retry: number = 0;
  type: string = '';
  timeout: number = 0;
}

class TtsRequestResult {
  url: string = '';
  method: http.RequestMethod = http.RequestMethod.GET;
  headers: Record<string, string> = {};
  body: string = '';
  charset: string = 'utf-8';
  retry: number = 0;
  timeout: number = 0;
}

class TtsRateBucket {
  active: number = 0;
  timestamps: number[] = [];
}

class TtsRateConfig {
  mode: number = 0;
  limit: number = 0;
  windowMs: number = 0;
  waitMs: number = 0;
}

class HttpTtsCancelledError extends Error {
  constructor() {
    super('自定义音色合成已停止');
    this.name = 'HttpTtsCancelledError';
  }
}

export class HttpTtsAudio {
  pcm: ArrayBuffer = new ArrayBuffer(0);
  sampleRate: number = 16000;
  filePath: string = '';
  contentType: string = '';
  speed: number = 1;
  /**
   * 音频是原速的，倍速交给播放器（AudioRenderer / AVPlayer 的变速不变调）。这时 speed 只是合成时的倍速，
   * 播放中途改了倍速就按新的放（见 HttpTtsReader.applyLiveSpeed），不必重新合成。
   */
  playerSpeed: boolean = false;
}

export class HttpTtsReader {
  private static readonly MAX_RETRY: number = 5;
  /** 等合成（含失败重试）时最多垫多久静音；再久就让系统按无声处理。单次请求就可能等满 60 秒才超时重试。 */
  static readonly SYNTHESIS_GAP_FILL_MAX_MS: number = 180000;
  private static readonly CACHE_DIR_NAME: string = 'http_tts';
  private static readonly MAX_CACHE_FILES: number = 600;
  private static readonly PRUNE_EVERY_WRITES: number = 32;
  // A hung upstream (half-open DNS, stalled TLS, a rate limiter that never answers) used to block
  // one sentence for five minutes. The read timeout is what the "timeout" URL option raises for
  // slow synthesizers; the connect timeout never exceeds its default.
  private static readonly DEFAULT_CONNECT_TIMEOUT_MS: number = 15000;
  private static readonly DEFAULT_READ_TIMEOUT_MS: number = 60000;
  private static rateBuckets: Record<string, TtsRateBucket> = {};
  private static sharedRuntimes: Record<string, JsRuntime> = {};

  private pcmPlayer: TtsPcmAudioPlayer = new TtsPcmAudioPlayer();
  private avPlayer: TtsAvAudioPlayer = new TtsAvAudioPlayer();
  private generation: number = 0;
  private currentClients: http.HttpRequest[] = [];
  private loginPromptedAt: Record<string, number> = {};
  private protectedCachePaths: Map<string, number> = new Map<string, number>();
  /** 再写几段缓存后清理一次：缓存满后每段都列目录、逐个读修改时间，朗读时主线程会顿一下。 */
  private pruneCountdown: number = 0;
  private pruning: boolean = false;
  // 播放中途改的倍速，0 表示没改过（按各段合成时的倍速放）；stop() 清零。
  private liveSpeed: number = 0;
  // 正在播的是不是由播放器变速的音频：只有这时中途改倍速才要通知播放器。
  private pcmPlayerSpeedActive: boolean = false;
  private avPlayerSpeedActive: boolean = false;

  async play(voice: HttpTTS, text: string, speed: number = 1): Promise<void> {
    const audio = await this.synthesize(voice, text, speed);
    await this.writeAudioRecovering(voice, text, speed, audio);
    await this.drain();
  }

  async synthesize(voice: HttpTTS, text: string, speed: number = 1): Promise<HttpTtsAudio> {
    const generation = this.generation;
    const normalizedSpeed = this.normalizeSpeed(speed);
    const engineSpeed = this.speedMode(voice) === 'engine';
    try {
      // 播放器变速时接口只要原速音频：倍速变量一律按 1 倍代入，换倍速也能命中同一份缓存。
      const audio = await this.synthesizeWithRetry(voice, text, engineSpeed ? normalizedSpeed : 1, generation);
      this.assertGeneration(generation);
      if (audio.filePath) {
        this.retainCacheFile(audio.filePath);
      }
      if (engineSpeed) {
        // The provider already synthesized this audio at the requested pace. Applying the speed
        // again would compound it (1.3x twice is 1.69x).
        audio.speed = 1;
        return audio;
      }
      audio.speed = normalizedSpeed;
      if (audio.filePath || TtsPcmAudioPlayer.speedSupported()) {
        audio.playerSpeed = true;
        return audio;
      }
      // 系统渲染器不支持变速时，才在本地做不变调的时间伸缩。
      return await this.applyLocalSpeed(audio, normalizedSpeed);
    } catch (error) {
      if (this.isCancelledError(error as Error) || generation !== this.generation) {
        throw new HttpTtsCancelledError();
      }
      console.warn('[TTS] custom voice synthesize failed:', error);
      // synthesizeWithRetry has already exhausted the voice/request retry policy. Replacing this paragraph with
      // silence makes continuous reading advance as though it had been spoken, which is especially visible on
      // the final page. Surface the error so the reader stops at the exact paragraph and can retry it later.
      throw error as Error;
    }
  }

  /** 合成出来但不交给 writeAudio 播放的音频：放开它占着的缓存文件。 */
  discardAudio(audio: HttpTtsAudio): void {
    if (audio.filePath) this.releaseCacheFile(audio.filePath);
  }

  /** cues：按这段音频播放比例触发的提示点（句中翻页用），倍速不影响比例。 */
  async writeAudio(audio: HttpTtsAudio, onPlaybackStart?: (durationMs: number) => void,
    cues: AudioRatioCue[] = []): Promise<void> {
    const rate = this.playbackRateOf(audio);
    if (audio.filePath) {
      try {
        await this.pcmPlayer.keepOutputRunning();
      } catch (error) {
        console.warn('[TTS] keep pcm output running for av playback failed:', error);
      }
      // AVPlayer 接手发声前停掉等合成时垫的静音，免得播放期间还往 PCM 流里空写。
      this.pcmPlayer.stopGapFill();
      this.avPlayerSpeedActive = audio.playerSpeed;
      try {
        await this.avPlayer.play(audio.filePath, audio.playerSpeed ? rate : (audio.speed || 1), onPlaybackStart,
          cues);
      } finally {
        this.avPlayerSpeedActive = false;
        this.releaseCacheFile(audio.filePath);
      }
      return;
    }
    this.pcmPlayerSpeedActive = audio.playerSpeed;
    this.pcmPlayer.setSpeed(rate);
    if (onPlaybackStart) {
      const durationMs = audio.sampleRate > 0 ?
        audio.pcm.byteLength * 1000 / (audio.sampleRate * 2) / rate : 0;
      onPlaybackStart(durationMs);
    }
    if (cues.length === 0) {
      await this.pcmPlayer.write(audio.pcm, audio.sampleRate);
      return;
    }
    const frames = Math.floor(audio.pcm.byteLength / 2);
    await this.pcmPlayer.writeTimedSegment(audio.pcm, audio.sampleRate,
      cues.map((cue: AudioRatioCue): PcmPlaybackCue => {
        return { frameOffset: Math.round(frames * Math.max(0, Math.min(1, cue.ratio))), callback: cue.callback };
      }));
  }

  /**
   * 播放中途改倍速：音色由播放器变速时直接改正在播的这一段和后面已合成的段，不重新请求。
   * 返回 false 时（接口自己变速、或渲染器不支持变速）调用方照旧停下按新倍速重读。
   */
  applyLiveSpeed(voice: HttpTTS, speed: number): boolean {
    if (this.speedMode(voice) !== 'client' || !TtsPcmAudioPlayer.speedSupported()) {
      return false;
    }
    const normalizedSpeed = this.normalizeSpeed(speed);
    this.liveSpeed = normalizedSpeed;
    if (this.pcmPlayerSpeedActive) {
      this.pcmPlayer.setSpeed(normalizedSpeed);
    }
    if (this.avPlayerSpeedActive) {
      this.avPlayer.setLiveSpeed(normalizedSpeed);
    }
    console.info(`[TTS] custom voice live speed: ${normalizedSpeed}`);
    return true;
  }

  /** 新一轮朗读开始：各段按合成时带的倍速放。 */
  clearLiveSpeed(): void {
    this.liveSpeed = 0;
  }

  private playbackRateOf(audio: HttpTtsAudio): number {
    if (!audio.playerSpeed) return 1;
    return this.liveSpeed > 0 ? this.liveSpeed : this.normalizeSpeed(audio.speed);
  }

  async writeAudioRecovering(voice: HttpTTS, text: string, speed: number, audio: HttpTtsAudio,
    onPlaybackStart?: (durationMs: number) => void, cues: AudioRatioCue[] = []): Promise<void> {
    try {
      await this.writeAudio(audio, onPlaybackStart, cues);
    } catch (error) {
      if (!audio.filePath || !this.isMissingCacheFileError(error as Error)) {
        throw error as Error;
      }
      // The system may clear cache files between prefetch and playback. Remove the stale
      // reservation and synthesize only the affected sentence again instead of aborting TTS.
      this.deleteCacheFile(audio.filePath);
      this.startGapFill(HttpTtsReader.SYNTHESIS_GAP_FILL_MAX_MS);
      try {
        const replacement = await this.synthesize(voice, text, speed);
        await this.writeAudio(replacement, onPlaybackStart, cues);
      } catch (retryError) {
        this.stopGapFill();
        throw retryError as Error;
      }
    }
  }

  async writeTimedPcm(audio: HttpTtsAudio, cues: PcmPlaybackCue[]): Promise<void> {
    if (audio.filePath || !audio.pcm || audio.pcm.byteLength === 0) {
      throw new Error('时间轴朗读需要 PCM 音频');
    }
    // 时间轴音频（云端音色）已按倍速合成，提示点也按原样的帧位置排，播放器保持 1 倍。
    this.pcmPlayerSpeedActive = false;
    this.pcmPlayer.setSpeed(1);
    await this.pcmPlayer.writeTimedSegment(audio.pcm, audio.sampleRate, cues);
  }

  async drain(): Promise<void> {
    await this.pcmPlayer.drain();
  }

  /**
   * 换章时下一章的语音还没写来、或句间等合成稍久时往输出里垫静音（见 TtsPcmAudioPlayer.startGapFill）。
   * 不传 maxMs 用播放器默认上限；写入真正的语音时自动停。
   */
  startGapFill(maxMs?: number): void {
    if (maxMs !== undefined) {
      this.pcmPlayer.startGapFill(maxMs);
    } else {
      this.pcmPlayer.startGapFill();
    }
  }

  stopGapFill(): void {
    this.pcmPlayer.stopGapFill();
  }

  async pause(): Promise<void> {
    await this.pcmPlayer.pause();
    await this.avPlayer.pause();
  }

  async resume(): Promise<void> {
    await this.pcmPlayer.resume();
    await this.avPlayer.resume();
  }

  isPaused(): boolean {
    return this.pcmPlayer.isPaused() || this.avPlayer.isPaused();
  }

  stop(): void {
    this.generation++;
    this.liveSpeed = 0;
    this.pcmPlayerSpeedActive = false;
    this.avPlayerSpeedActive = false;
    const clients = this.currentClients.slice();
    this.currentClients = [];
    this.protectedCachePaths.clear();
    for (const client of clients) {
      try {
        client.destroy();
      } catch (_) {
      }
    }
    this.pcmPlayer.stop();
    this.avPlayer.stop();
  }

  release(): void {
    this.stop();
    this.pcmPlayer.release();
    this.avPlayer.release();
  }

  debugState(): string {
    return `httpGeneration=${this.generation},requests=${this.currentClients.length},` +
      `${this.pcmPlayer.debugState()},${this.avPlayer.debugState()}`;
  }

  private async synthesizeWithRetry(voice: HttpTTS, text: string, speed: number,
    generation: number): Promise<HttpTtsAudio> {
    this.assertGeneration(generation);
    const rule = this.buildRequest(voice, text, speed);
    const maxRetry = Math.max(HttpTtsReader.MAX_RETRY, rule.retry + 1);
    let lastError: Error = new Error('自定义音色请求失败');
    for (let attempt = 0; attempt < maxRetry; attempt++) {
      this.assertGeneration(generation);
      try {
        return await this.withRateLimit(voice, generation,
          () => this.fetchAudio(voice, rule, text, speed, generation));
      } catch (error) {
        if (this.isCancelledError(error as Error) || generation !== this.generation) {
          throw new HttpTtsCancelledError();
        }
        lastError = error as Error;
        if (attempt + 1 < maxRetry) {
          await this.delayCancelable(Math.min(1800, 300 + attempt * 300), generation);
        }
      }
    }
    throw lastError;
  }

  private async fetchAudio(voice: HttpTTS, rule: TtsRequestResult, text: string, speed: number,
    generation: number): Promise<HttpTtsAudio> {
    this.assertGeneration(generation);
    const cachePath = this.cachePath(voice, rule, text, speed);
    if (cachePath && this.fileExists(cachePath)) {
      this.assertGeneration(generation);
      return this.audioFromFile(cachePath, this.contentTypeFromPath(cachePath), speed);
    }
    const client = http.createHttp();
    this.currentClients.push(client);
    try {
      const headers: Record<string, string> = this.copyHeaders(rule.headers);
      if (this.cookieEnabled(voice) && !this.hasHeader(headers, 'Cookie')) {
        const cookie = AppCookies.getCookie(rule.url);
        if (cookie) {
          headers['Cookie'] = cookie;
        }
      }
      const response = await client.request(rule.url, {
        method: rule.method,
        header: headers,
        extraData: rule.body || undefined,
        connectTimeout: Math.min(HttpTtsReader.DEFAULT_CONNECT_TIMEOUT_MS, this.readTimeoutFor(rule)),
        readTimeout: this.readTimeoutFor(rule),
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      this.assertGeneration(generation);
      const responseHeaders = (response.header || {}) as Record<string, string>;
      if (this.cookieEnabled(voice)) {
        this.saveResponseCookies(rule.url, responseHeaders);
      }
      const buffer = this.responseBuffer(response.result);
      const contentType = this.findHeader(responseHeaders, 'content-type');
      if (response.responseCode < 200 || response.responseCode >= 300) {
        const bodyText = this.decodeText(buffer, rule.charset);
        this.handleLoginCheck(voice, bodyText, rule.url);
        throw new Error(this.describeHttpFailure(response.responseCode, bodyText));
      }
      if (!buffer || buffer.byteLength <= 0) {
        throw new Error('音频响应为空');
      }
      this.assertContentType(voice, contentType, buffer, rule.url);
      this.handleLoginCheck(voice, this.safePreviewText(buffer, contentType, rule.charset), rule.url);
      const wavAudio = this.tryParseWavPcm(buffer);
      if (wavAudio) {
        wavAudio.pcm = this.trimTrailingPcmSilence(wavAudio.pcm, wavAudio.sampleRate, text);
        wavAudio.contentType = contentType || 'audio/wav';
        wavAudio.speed = speed;
        return wavAudio;
      }
      if (!cachePath) {
        throw new Error('非 PCM 音频需要应用缓存目录');
      }
      this.assertGeneration(generation);
      await this.writeCacheFile(cachePath, buffer);
      // Listing order is not an age order. Exclude the freshly written file so
      // pruning cannot delete the same file that is about to be returned.
      this.schedulePruneCache(cachePath);
      return this.audioFromFile(cachePath, contentType, speed);
    } finally {
      this.currentClients = this.currentClients.filter((item: http.HttpRequest) => item !== client);
      try {
        client.destroy();
      } catch (_) {
      }
    }
  }

  private buildRequest(voice: HttpTTS, text: string, speed: number): TtsRequestResult {
    const rawRule = this.parseRule((voice.url || '').trim());
    if (!rawRule.url) {
      throw new Error('自定义音色 URL 为空');
    }
    const runtime = this.runtimeForVoice(voice, text, speed);
    const charset = rawRule.charset || 'utf-8';
    rawRule.url = this.renderUrl(runtime, rawRule.url, charset);
    // A form body is rendered field by field (see renderParams) and is final here. A JSON body,
    // or one post-processed by bodyJs, keeps the whole-string path: bodyJs expects the substituted
    // but still unencoded body as its input, and buildBody encodes its output afterwards.
    let bodyEncoded = false;
    if (rawRule.bodyJs || this.looksLikeStructuredBody(rawRule.body)) {
      rawRule.body = this.renderBody(runtime, rawRule.body, text);
      if (rawRule.bodyJs) {
        const bodyFromJs = runtime.evaluate(rawRule.bodyJs, rawRule.body);
        if (bodyFromJs) {
          rawRule.body = bodyFromJs;
        }
      }
    } else {
      rawRule.body = this.renderParams(runtime, rawRule.body, charset, false);
      bodyEncoded = true;
    }
    const result = new TtsRequestResult();
    result.url = rawRule.url;
    result.method = this.toRequestMethod(rawRule.method);
    result.charset = charset;
    result.retry = rawRule.retry;
    result.timeout = rawRule.timeout;
    const headers: Record<string, string> = {};
    headers['User-Agent'] = 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) LegadoHarmony';
    headers['Accept'] = '*/*';
    headers['Connection'] = 'keep-alive';
    this.mergeHeaders(headers, this.parseHeaders(voice.header));
    this.mergeHeaders(headers, rawRule.headers);
    result.headers = headers;
    if (result.method === http.RequestMethod.POST || result.method === http.RequestMethod.PUT) {
      result.body = this.buildBody(rawRule.body, result.headers, result.charset, bodyEncoded);
    }
    return result;
  }

  private readTimeoutFor(rule: TtsRequestResult): number {
    return rule.timeout > 0 ? rule.timeout : HttpTtsReader.DEFAULT_READ_TIMEOUT_MS;
  }

  // Renders the request body. When the body is a JSON object/array, every text variable is
  // JSON-string-escaped before substitution: JsRuntime.evalTemplate is a plain textual replace, so
  // a half-width quote, backslash or line break in the paragraph would otherwise produce an
  // invalid payload that the server answers with 400 instead of audio. The variables are restored
  // afterwards so the URL template (rendered later by renderUrl) and bodyJs still see the raw text.
  private renderBody(runtime: JsRuntime, body: string, text: string): string {
    const template = body || '';
    if (!this.looksLikeStructuredBody(template)) {
      return runtime.evalTemplate(template);
    }
    const escaped = this.escapeJsonString(text);
    runtime.setVar('speakText', escaped);
    runtime.setVar('text', escaped);
    try {
      return runtime.evalTemplate(template);
    } finally {
      runtime.setVar('speakText', text || '');
      runtime.setVar('text', text || '');
    }
  }

  private escapeJsonString(value: string): string {
    const encoded = JSON.stringify(value || '');
    if (encoded.length < 2) return '';
    return encoded.substring(1, encoded.length - 1);
  }

  private parseRule(value: string): TtsRequestRule {
    const rule = new TtsRequestRule();
    const optionIndex = this.findOptionIndex(value);
    if (optionIndex > 0) {
      rule.url = value.substring(0, optionIndex).trim();
      this.applyOptions(rule, value.substring(optionIndex + 1).trim());
    } else {
      rule.url = value.trim();
    }
    if (rule.url.startsWith('@')) {
      rule.method = 'POST';
      rule.url = rule.url.substring(1);
      const queryIndex = rule.url.indexOf('?');
      if (queryIndex > 0 && !rule.body) {
        rule.body = rule.url.substring(queryIndex + 1);
        rule.url = rule.url.substring(0, queryIndex);
      }
    }
    if (rule.url.includes('@Header:')) {
      const headerStart = rule.url.indexOf('@Header:');
      const headerEnd = rule.url.indexOf('@End', headerStart);
      if (headerEnd > headerStart) {
        const headerText = rule.url.substring(headerStart + 8, headerEnd);
        this.mergeHeaders(rule.headers, this.parseHeaders(headerText));
        rule.url = rule.url.substring(0, headerStart) + rule.url.substring(headerEnd + 4);
      }
    }
    return rule;
  }

  private applyOptions(rule: TtsRequestRule, optionText: string): void {
    try {
      const option = JSON.parse(optionText) as Record<string, Object>;
      if (option['method']) rule.method = String(option['method']).toUpperCase();
      if (option['body'] !== undefined && option['body'] !== null) {
        rule.body = typeof option['body'] === 'string' ? String(option['body']) : JSON.stringify(option['body']);
      }
      if (option['charset']) rule.charset = String(option['charset']).trim() || 'utf-8';
      if (option['headers']) {
        rule.headers = typeof option['headers'] === 'string' ?
          this.parseHeaders(String(option['headers'])) : this.recordToHeaders(option['headers'] as Record<string, Object>);
      }
      if (option['header']) {
        this.mergeHeaders(rule.headers, this.parseHeaders(String(option['header'])));
      }
      if (option['bodyJs']) rule.bodyJs = String(option['bodyJs']);
      if (option['retry'] !== undefined) rule.retry = Math.max(0, Number(option['retry']) || 0);
      if (option['timeout'] !== undefined) rule.timeout = this.parseTimeout(String(option['timeout']));
      if (option['type']) rule.type = String(option['type']);
    } catch (_) {
      const method = optionText.match(/['"]?method['"]?\s*:\s*['"]?(\w+)['"]?/i);
      if (method) rule.method = method[1].toUpperCase();
      const body = optionText.match(/['"]?body['"]?\s*:\s*(['"])([\s\S]*?)\1/i);
      if (body) rule.body = body[2];
      const charset = optionText.match(/['"]?charset['"]?\s*:\s*(['"])([\s\S]*?)\1/i);
      if (charset) rule.charset = charset[2];
      const bodyJs = optionText.match(/['"]?bodyJs['"]?\s*:\s*(['"])([\s\S]*?)\1/i);
      if (bodyJs) rule.bodyJs = bodyJs[2];
      const retry = optionText.match(/['"]?retry['"]?\s*:\s*['"]?(\d+)/i);
      if (retry) rule.retry = Number(retry[1]);
      const timeout = optionText.match(/['"]?timeout['"]?\s*:\s*['"]?(\d+)/i);
      if (timeout) rule.timeout = this.parseTimeout(timeout[1]);
    }
  }

  // The "timeout" URL option is in milliseconds; anything that is not a positive number keeps the
  // default read timeout.
  private parseTimeout(value: string): number {
    const parsed = Math.round(Number(value));
    return Number.isFinite(parsed) && parsed > 0 ? parsed : 0;
  }

  // Splits "url,{options}" by scanning forward and returning the comma that sits outside every
  // brace, immediately before the options object. The previous backward scan counted nesting in
  // reverse (`depth > 0` on a comma), so a plain "url,{...}" reported -1 and a nested
  // "url,{...,"body":{...}}" reported an inner comma, truncating the URL and dropping the whole
  // options object. Mirrors AnalyzeUrl.findOptionIndex, which the book-source path already uses.
  private findOptionIndex(value: string): number {
    let quote = '';
    let brace = 0;
    for (let i = 0; i < value.length - 1; i++) {
      const ch = value.charAt(i);
      if (quote) {
        if (ch === quote && value.charAt(i - 1) !== '\\') quote = '';
        continue;
      }
      if (ch === '"' || ch === "'") {
        quote = ch;
        continue;
      }
      if (ch === '{') brace++;
      if (ch === '}') brace--;
      if (ch === ',' && brace === 0 && /^\s*\{/.test(value.substring(i + 1))) return i;
    }
    return -1;
  }

  private runtimeForVoice(voice: HttpTTS, text: string, speed: number): JsRuntime {
    const key = this.voiceKey(voice);
    let runtime = HttpTtsReader.sharedRuntimes[key];
    if (!runtime) {
      runtime = new JsRuntime();
      const jsLib = (voice.jsLib || voice.jsEngine || '').trim();
      if (jsLib) {
        runtime.evaluate(jsLib);
      }
      HttpTtsReader.sharedRuntimes[key] = runtime;
    }
    const normalizedSpeed = this.normalizeSpeed(speed);
    const speakSpeed = Math.max(0, Math.min(30, Math.round(normalizedSpeed * 10)));
    runtime.setVar('speakText', text || '');
    runtime.setVar('text', text || '');
    runtime.setVar('speakSpeed', String(speakSpeed));
    runtime.setVar('speechRate', this.formatSpeed(normalizedSpeed));
    runtime.setVar('speed', this.formatSpeed(normalizedSpeed));
    runtime.setVar('rate', this.formatSpeed(normalizedSpeed));
    runtime.setVar('speakSpeedPercent', String(Math.round(normalizedSpeed * 100)));
    return runtime;
  }

  private buildBody(body: string, headers: Record<string, string>, charset: string, encoded: boolean): string {
    const value = body || '';
    const structured = this.looksLikeStructuredBody(value);
    if (!this.hasHeader(headers, 'Content-Type')) {
      headers['Content-Type'] = structured ?
        `application/json; charset=${charset || 'utf-8'}` :
        `application/x-www-form-urlencoded; charset=${charset || 'utf-8'}`;
    }
    if (structured || encoded) {
      return value;
    }
    return this.encodeParams(value, charset, false);
  }

  // Renders the URL template. The path is a plain substitution; the query string is rendered
  // field by field (see renderParams) so a paragraph substituted into a parameter can neither
  // split the query on '&' nor skip encoding.
  private renderUrl(runtime: JsRuntime, template: string, charset: string): string {
    const trimmed = (template || '').trim();
    const queryIndex = this.indexOutsideTemplate(trimmed, '?', 0);
    if (queryIndex < 0) return runtime.evalTemplate(trimmed).trim();
    return runtime.evalTemplate(trimmed.substring(0, queryIndex)).trim() + '?' +
      this.renderParams(runtime, trimmed.substring(queryIndex + 1), charset, true);
  }

  // Renders a form body or query-string template. Fields are split on the template text, before
  // {{...}} substitution, so a paragraph containing '&' or '=' can no longer tear the form apart:
  // "text={{speakText}}" with the paragraph "甲&乙=丙" used to reach the server as text=甲 plus a
  // stray "乙=丙" field, silently dropping half the sentence. Literal template text keeps the
  // "already percent-encoded stays as-is" protection for hand-written encoded values. A bare
  // variable such as {{speakText}} is encoded unconditionally: a paragraph that happens to contain
  // "%2F" or "50%25" is text, not an encoded string. Any other expression, e.g.
  // {{java.encodeURI(speakText)}}, may already encode its result, so it keeps the as-is protection;
  // forcing it too sent "%25E4%25BD..." and the server read the percent signs aloud.
  private renderParams(runtime: JsRuntime, template: string, charset: string, isQuery: boolean): string {
    if (!template) return '';
    return this.splitOutsideTemplate(template, '&').map((field: string) => {
      const index = this.indexOutsideTemplate(field, '=', 0);
      if (index < 0) return this.renderComponent(runtime, field, charset, isQuery);
      return this.renderComponent(runtime, field.substring(0, index), charset, isQuery) + '=' +
        this.renderComponent(runtime, field.substring(index + 1), charset, isQuery);
    }).join('&');
  }

  private renderComponent(runtime: JsRuntime, template: string, charset: string, isQuery: boolean): string {
    if (!template.includes('{{')) return this.encodeComponent(template, charset, isQuery, false);
    let output = '';
    let cursor = 0;
    while (cursor < template.length) {
      const open = template.indexOf('{{', cursor);
      if (open < 0) break;
      const close = template.indexOf('}}', open + 2);
      if (close < 0) break;
      output += this.encodeComponent(template.substring(cursor, open), charset, isQuery, false);
      const bareVariable = /^\s*[A-Za-z_$][\w$]*\s*$/.test(template.substring(open + 2, close));
      output += this.encodeComponent(runtime.evalTemplate(template.substring(open, close + 2)), charset, isQuery,
        bareVariable);
      cursor = close + 2;
    }
    return output + this.encodeComponent(template.substring(cursor), charset, isQuery, false);
  }

  // Splits on a separator that sits outside every {{...}} expression, so "&&" or "=" inside a
  // template expression never counts as a field boundary. Expressions close at the first "}}",
  // matching JsRuntime.evalTemplate.
  private splitOutsideTemplate(text: string, separator: string): string[] {
    const parts: string[] = [];
    let cursor = 0;
    while (true) {
      const index = this.indexOutsideTemplate(text, separator, cursor);
      if (index < 0) break;
      parts.push(text.substring(cursor, index));
      cursor = index + separator.length;
    }
    parts.push(text.substring(cursor));
    return parts;
  }

  private indexOutsideTemplate(text: string, target: string, from: number): number {
    let inside = false;
    for (let i = from; i < text.length; i++) {
      if (!inside && text.startsWith('{{', i)) {
        inside = true;
        i++;
        continue;
      }
      if (inside && text.startsWith('}}', i)) {
        inside = false;
        i++;
        continue;
      }
      if (!inside && text.startsWith(target, i)) return i;
    }
    return -1;
  }

  private encodeParams(params: string, charset: string, isQuery: boolean): string {
    if (!params) return '';
    return params.split('&').map((field: string) => {
      const index = field.indexOf('=');
      if (index < 0) return this.encodeComponent(field, charset, isQuery, false);
      return this.encodeComponent(field.substring(0, index), charset, isQuery, false) + '=' +
        this.encodeComponent(field.substring(index + 1), charset, isQuery, false);
    }).join('&');
  }

  // `force` encodes a value that came out of a {{...}} substitution even when it looks percent-
  // encoded; only literal template text may skip encoding.
  private encodeComponent(value: string, charset: string, isQuery: boolean, force: boolean): string {
    if (!value) return value;
    if (!force && this.looksEncoded(value)) return value;
    const normalized = this.normalizeCharset(charset);
    if (normalized === 'escape') return this.escapeComponent(value);
    try {
      if (normalized !== 'utf-8') {
        const bytes = new util.TextEncoder(normalized).encodeInto(value);
        let output = '';
        for (let i = 0; i < bytes.length; i++) {
          const byte = bytes[i];
          const ch = String.fromCharCode(byte);
          if (/[A-Za-z0-9_.~-]/.test(ch)) output += ch;
          else if (!isQuery && ch === ' ') output += '+';
          else output += '%' + byte.toString(16).toUpperCase().padStart(2, '0');
        }
        return output;
      }
      const encoded = encodeURIComponent(value);
      return isQuery ? encoded : encoded.replace(/%20/g, '+');
    } catch (_) {
      return value;
    }
  }

  private escapeComponent(value: string): string {
    let result = '';
    for (let i = 0; i < value.length; i++) {
      const code = value.charCodeAt(i);
      const ch = value.charAt(i);
      if (/[A-Za-z0-9@*_+\-./]/.test(ch)) result += ch;
      else if (code < 256) result += '%' + code.toString(16).toUpperCase().padStart(2, '0');
      else result += '%u' + code.toString(16).toUpperCase().padStart(4, '0');
    }
    return result;
  }

  private assertContentType(voice: HttpTTS, contentType: string, buffer: ArrayBuffer, url: string): void {
    const expected = (voice.contentType || '').trim();
    if (expected) {
      try {
        if (!new RegExp(expected, 'i').test(contentType || '')) {
          throw new Error(`contentType 不匹配：${contentType || 'unknown'}`);
        }
      } catch (_) {
        if (!(contentType || '').toLowerCase().includes(expected.toLowerCase())) {
          throw new Error(`contentType 不匹配：${contentType || 'unknown'}`);
        }
      }
    }
    const lower = (contentType || '').toLowerCase();
    const looksAudio = lower.includes('audio/') || lower.includes('octet-stream') ||
      this.isLikelyAudioBuffer(buffer, url);
    if (!looksAudio) {
      const bodyText = this.decodeText(buffer, 'utf-8');
      this.handleLoginCheck(voice, bodyText, url);
      throw new Error(`响应不是音频：${contentType || bodyText.substring(0, 80)}`);
    }
  }

  private handleLoginCheck(voice: HttpTTS, bodyText: string, requestUrl: string): void {
    const script = (voice.loginCheckJs || '').trim();
    if (!script || !bodyText) return;
    const result = this.runtimeForVoice(voice, bodyText, 1).evaluate(script, bodyText).trim().toLowerCase();
    if (result === 'false' || result === '0' || result.includes('login') || result.includes('登录')) {
      this.requestLogin(voice, requestUrl);
    }
  }

  private requestLogin(voice: HttpTTS, requestUrl: string): void {
    const loginUrl = (voice.loginUrl || voice.loginUi || '').trim();
    if (!loginUrl) return;
    const key = this.voiceKey(voice);
    const now = Date.now();
    if (now - (this.loginPromptedAt[key] || 0) < 60000) return;
    this.loginPromptedAt[key] = now;
    HdsFeedback.showToast(`${voice.name || '自定义音色'} 需要登录`);
    AppStorage.setOrCreate('pendingVerificationUrl', loginUrl);
    AppStorage.setOrCreate('pendingVerificationTitle', `${voice.name || '自定义音色'} 登录`);
    AppStorage.setOrCreate('pendingVerificationSourceUrl', requestUrl);
    AppStorage.setOrCreate('pendingVerificationLoginUrl', loginUrl);
    router.pushUrl({ url: 'pages/VerifyWeb' }).catch(() => {});
  }

  private tryParseWavPcm(buffer: ArrayBuffer): HttpTtsAudio | null {
    try {
      return this.parseWavPcm(buffer);
    } catch (_) {
      return null;
    }
  }

  private parseWavPcm(buffer: ArrayBuffer): HttpTtsAudio {
    const view = new DataView(buffer);
    if (buffer.byteLength < 44 || this.readAscii(view, 0, 4) !== 'RIFF' || this.readAscii(view, 8, 4) !== 'WAVE') {
      throw new Error('不是 WAV 音频');
    }
    let offset = 12;
    let audioFormat = 0;
    let channels = 1;
    let sampleRate = 16000;
    let bitsPerSample = 16;
    let dataOffset = -1;
    let dataSize = 0;
    while (offset + 8 <= buffer.byteLength) {
      const chunkId = this.readAscii(view, offset, 4);
      const chunkSize = view.getUint32(offset + 4, true);
      const chunkDataOffset = offset + 8;
      if (chunkId === 'fmt ' && chunkSize >= 16) {
        audioFormat = view.getUint16(chunkDataOffset, true);
        channels = view.getUint16(chunkDataOffset + 2, true);
        sampleRate = view.getUint32(chunkDataOffset + 4, true);
        bitsPerSample = view.getUint16(chunkDataOffset + 14, true);
      } else if (chunkId === 'data') {
        dataOffset = chunkDataOffset;
        dataSize = Math.min(chunkSize, buffer.byteLength - chunkDataOffset);
        break;
      }
      offset = chunkDataOffset + chunkSize + (chunkSize % 2);
    }
    if (audioFormat !== 1 || bitsPerSample !== 16 || dataOffset < 0 || dataSize <= 0) {
      throw new Error('仅支持 16bit PCM WAV 音频');
    }
    const audio = new HttpTtsAudio();
    audio.sampleRate = sampleRate;
    const pcm = buffer.slice(dataOffset, dataOffset + dataSize);
    audio.pcm = channels <= 1 ? pcm : this.downmix16BitPcmToMono(pcm, channels);
    return audio;
  }

  private async applyLocalSpeed(audio: HttpTtsAudio, speed: number): Promise<HttpTtsAudio> {
    const normalizedSpeed = this.normalizeSpeed(speed);
    audio.speed = normalizedSpeed;
    if (Math.abs(normalizedSpeed - 1) < 0.01 || !audio.pcm || audio.pcm.byteLength < 4) {
      return audio;
    }
    const adjusted = new HttpTtsAudio();
    adjusted.sampleRate = audio.sampleRate;
    adjusted.contentType = audio.contentType;
    adjusted.speed = normalizedSpeed;
    adjusted.pcm = await PcmTimeStretch.stretch16BitMonoAsync(audio.pcm, audio.sampleRate, normalizedSpeed);
    return adjusted;
  }

  private downmix16BitPcmToMono(buffer: ArrayBuffer, channels: number): ArrayBuffer {
    const input = new DataView(buffer);
    const frameCount = Math.floor(buffer.byteLength / (channels * 2));
    const output = new ArrayBuffer(frameCount * 2);
    const outputView = new DataView(output);
    for (let frame = 0; frame < frameCount; frame++) {
      let sum = 0;
      for (let channel = 0; channel < channels; channel++) {
        sum += input.getInt16((frame * channels + channel) * 2, true);
      }
      outputView.setInt16(frame * 2, Math.max(-32768, Math.min(32767, Math.round(sum / channels))), true);
    }
    return output;
  }

  private trimTrailingPcmSilence(pcm: ArrayBuffer, sampleRate: number, text: string): ArrayBuffer {
    const safeSampleRate = Math.max(8000, Math.round(sampleRate || 16000));
    const totalFrames = Math.floor(pcm.byteLength / 2);
    if (totalFrames < Math.round(safeSampleRate * 0.35)) return pcm;
    const view = new DataView(pcm);
    const windowFrames = Math.max(32, Math.round(safeSampleRate * 0.01));
    let lastActiveFrame = -1;
    for (let windowEnd = totalFrames; windowEnd > 0; windowEnd -= windowFrames) {
      const windowStart = Math.max(0, windowEnd - windowFrames);
      let absoluteSum = 0;
      let peak = 0;
      let samples = 0;
      for (let frame = windowStart; frame < windowEnd; frame += 2) {
        const amplitude = Math.abs(view.getInt16(frame * 2, true));
        absoluteSum += amplitude;
        peak = Math.max(peak, amplitude);
        samples++;
      }
      const average = samples > 0 ? absoluteSum / samples : 0;
      if (average >= 64 || peak >= 320) {
        lastActiveFrame = windowEnd;
        break;
      }
    }
    if (lastActiveFrame < 0) return pcm;
    const keepFrames = Math.round(safeSampleRate * this.trailingPauseSeconds(text));
    const targetFrames = Math.min(totalFrames, lastActiveFrame + keepFrames);
    if (totalFrames - targetFrames < Math.round(safeSampleRate * 0.12)) return pcm;
    return pcm.slice(0, targetFrames * 2);
  }

  private trailingPauseSeconds(text: string): number {
    const value = (text || '').trim();
    let index = value.length - 1;
    while (index >= 0 && '”’"\'）)】]》〉」』'.includes(value.charAt(index))) index--;
    const last = index >= 0 ? value.charAt(index) : '';
    if ('。！？!?'.includes(last)) return 0.22;
    if ('；;：:'.includes(last)) return 0.16;
    if ('，,、'.includes(last)) return 0.12;
    return 0.1;
  }

  private async withRateLimit<T>(voice: HttpTTS, generation: number,
    action: () => Promise<T>): Promise<T> {
    this.assertGeneration(generation);
    const config = this.parseConcurrentRate(voice.concurrentRate);
    if (config.mode === 0) return action();
    const key = this.voiceKey(voice);
    const bucket = HttpTtsReader.rateBuckets[key] || new TtsRateBucket();
    HttpTtsReader.rateBuckets[key] = bucket;

    if (config.mode === 2) {
      while (true) {
        this.assertGeneration(generation);
        const now = Date.now();
        bucket.timestamps = bucket.timestamps.filter((timestamp: number): boolean =>
          now - timestamp < config.windowMs);
        if (bucket.timestamps.length < config.limit) {
          bucket.timestamps.push(now);
          return action();
        }
        const waitMs = Math.max(1, bucket.timestamps[0] + config.windowMs - now);
        await this.delayCancelable(Math.min(250, waitMs), generation);
      }
    }

    const pollMs = Math.max(20, Math.min(200, config.waitMs));
    while (bucket.active > 0) {
      await this.delayCancelable(pollMs, generation);
    }
    this.assertGeneration(generation);
    bucket.active++;
    try {
      return await action();
    } finally {
      bucket.active = Math.max(0, bucket.active - 1);
    }
  }

  private parseConcurrentRate(value: string): TtsRateConfig {
    const config = new TtsRateConfig();
    const raw = (value || '').trim();
    if (!raw || raw === '0') return config;
    const windowMatch = raw.match(/^(\d+)\s*\/\s*(\d+)$/);
    if (windowMatch) {
      config.mode = 2;
      config.limit = Math.min(1000, Math.max(1, Number(windowMatch[1]) || 1));
      config.windowMs = Math.min(60 * 60 * 1000, Math.max(100, Number(windowMatch[2]) || 100));
      return config;
    }
    if (/^\d+$/.test(raw)) {
      config.mode = 1;
      config.waitMs = Math.min(60 * 60 * 1000, Math.max(1, Number(raw) || 1));
    }
    return config;
  }

  private cachePath(voice: HttpTTS, rule: TtsRequestResult, text: string, speed: number): string {
    const dir = this.cacheDir();
    if (!dir) return '';
    this.ensureDir(dir);
    const ext = this.extFromUrl(rule.url);
    const key = `${this.voiceKey(voice)}\n${rule.url}\n${rule.method}\n${rule.body}\n${text}\n${this.formatSpeed(speed)}`;
    return `${dir}/${this.hashText(key)}.${ext}`;
  }

  private audioFromFile(filePath: string, contentType: string, speed: number): HttpTtsAudio {
    const audio = new HttpTtsAudio();
    audio.filePath = filePath;
    audio.contentType = contentType;
    audio.speed = speed;
    return audio;
  }

  private async writeCacheFile(path: string, buffer: ArrayBuffer): Promise<void> {
    const file = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      let offset = 0;
      while (offset < buffer.byteLength) {
        const count = await fs.write(file.fd, offset === 0 ? buffer : buffer.slice(offset));
        if (count <= 0) throw new Error('写入失败');
        offset += count;
      }
    } finally {
      await fs.close(file);
    }
  }

  /** 每 32 段清理一次（首段也清一次），缓存最多超出上限 32 个文件；清理在后台跑，不挡这一段播放。 */
  private schedulePruneCache(excludedPath: string): void {
    if (this.pruneCountdown > 0) {
      this.pruneCountdown--;
      return;
    }
    if (this.pruning) return;
    this.pruneCountdown = HttpTtsReader.PRUNE_EVERY_WRITES;
    this.pruning = true;
    this.pruneCache(excludedPath).catch((): void => {}).finally((): void => {
      this.pruning = false;
    });
  }

  private async pruneCache(excludedPath: string = ''): Promise<void> {
    const dir = this.cacheDir();
    if (!dir) return;
    try {
      const listed = (await fs.listFile(dir)).filter((name: string) => !!name);
      if (listed.length <= HttpTtsReader.MAX_CACHE_FILES) return;
      const files = await this.oldestFirst(dir, listed);
      const removeCount = files.length - HttpTtsReader.MAX_CACHE_FILES;
      let removed = 0;
      for (let i = 0; i < files.length && removed < removeCount; i++) {
        const filePath = `${dir}/${files[i]}`;
        if (filePath === excludedPath || (this.protectedCachePaths.get(filePath) || 0) > 0) continue;
        try {
          await fs.unlink(filePath);
          removed++;
        } catch (_) {
        }
      }
    } catch (_) {
    }
  }

  /** Cache files of a directory, least recently written first, so pruning removes the stalest audio. */
  private async oldestFirst(dir: string, names: string[]): Promise<string[]> {
    const times = new Map<string, number>();
    for (const name of names) {
      try {
        times.set(name, (await fs.stat(`${dir}/${name}`)).mtime);
      } catch (_) {
        times.set(name, 0);
      }
    }
    return [...names].sort((left: string, right: string): number => (times.get(left) || 0) - (times.get(right) || 0));
  }

  private cacheDir(): string {
    const root = AppStorage.get<string>('appCacheDir') || '';
    return root ? `${root}/${HttpTtsReader.CACHE_DIR_NAME}` : '';
  }

  private ensureDir(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        fs.mkdirSync(path, true);
      }
    } catch (_) {
      try {
        fs.mkdirSync(path, true);
      } catch (_) {
      }
    }
  }

  private fileExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (_) {
      return false;
    }
  }

  private deleteCacheFile(path: string): void {
    if (!path) return;
    try {
      if (fs.accessSync(path)) fs.unlinkSync(path);
    } catch (_) {
    }
  }

  private retainCacheFile(path: string): void {
    if (!path) return;
    this.protectedCachePaths.set(path, (this.protectedCachePaths.get(path) || 0) + 1);
  }

  private releaseCacheFile(path: string): void {
    if (!path) return;
    const count = this.protectedCachePaths.get(path) || 0;
    if (count <= 1) {
      this.protectedCachePaths.delete(path);
    } else {
      this.protectedCachePaths.set(path, count - 1);
    }
  }

  private isMissingCacheFileError(error: Error): boolean {
    const message = `${error?.message || error || ''}`.toLowerCase();
    return message.includes('13900002') || message.includes('no such file') ||
      message.includes('open failed') || message.includes('enoent');
  }

  private responseBuffer(result: string | Object): ArrayBuffer {
    if (result instanceof ArrayBuffer) return result as ArrayBuffer;
    if (typeof result === 'string') {
      return new util.TextEncoder().encodeInto(result as string).buffer as ArrayBuffer;
    }
    return new ArrayBuffer(0);
  }

  private decodeText(buffer: ArrayBuffer, charset: string): string {
    try {
      return util.TextDecoder.create(this.normalizeCharset(charset || 'utf-8'))
        .decodeWithStream(new Uint8Array(buffer), { stream: false });
    } catch (_) {
      try {
        return util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(buffer), { stream: false });
      } catch (_) {
        return '';
      }
    }
  }

  private safePreviewText(buffer: ArrayBuffer, contentType: string, charset: string): string {
    const lower = (contentType || '').toLowerCase();
    if (lower.includes('json') || lower.startsWith('text/')) {
      return this.decodeText(buffer, charset);
    }
    return '';
  }

  private parseHeaders(raw: string): Record<string, string> {
    const value = (raw || '').trim();
    if (!value) return this.emptyHeaders();
    if (value.startsWith('{')) {
      try {
        return this.recordToHeaders(JSON.parse(value) as Record<string, Object>);
      } catch (_) {
      }
    }
    const headers: Record<string, string> = {};
    for (const line of value.split(/\r?\n/)) {
      const index = line.indexOf(':');
      if (index > 0) {
        headers[line.substring(0, index).trim()] = line.substring(index + 1).trim();
      }
    }
    return headers;
  }

  private recordToHeaders(source: Record<string, Object>): Record<string, string> {
    const headers: Record<string, string> = {};
    for (const key of Object.keys(source)) {
      const value = source[key];
      if (key && value !== undefined && value !== null) {
        headers[key] = String(value);
      }
    }
    return headers;
  }

  private emptyHeaders(): Record<string, string> {
    const headers: Record<string, string> = {};
    return headers;
  }

  private copyHeaders(source: Record<string, string>): Record<string, string> {
    const headers: Record<string, string> = {};
    this.mergeHeaders(headers, source);
    return headers;
  }

  private mergeHeaders(target: Record<string, string>, source: Record<string, string>): void {
    for (const key of Object.keys(source)) {
      if (key && source[key] !== undefined && source[key] !== null) {
        target[key] = String(source[key]);
      }
    }
  }

  private findHeader(headers: Record<string, string>, name: string): string {
    const lower = name.toLowerCase();
    for (const key of Object.keys(headers)) {
      if (key.toLowerCase() === lower) return String(headers[key] || '');
    }
    return '';
  }

  private hasHeader(headers: Record<string, string>, name: string): boolean {
    return !!this.findHeader(headers, name);
  }

  private saveResponseCookies(url: string, headers: Record<string, string>): void {
    const setCookie = this.findHeader(headers, 'set-cookie');
    if (setCookie) {
      AppCookies.setCookies(url, setCookie);
      AppCookies.saveAsync();
    }
  }

  private cookieEnabled(voice: HttpTTS): boolean {
    return voice.enabledCookieJar === true;
  }

  private looksLikeStructuredBody(value: string): boolean {
    const trimmed = (value || '').trim();
    return trimmed.startsWith('{') || trimmed.startsWith('[');
  }

  private looksEncoded(value: string): boolean {
    return /%[0-9A-Fa-f]{2}/.test(value) || value.includes('%u');
  }

  private isLikelyAudioBuffer(buffer: ArrayBuffer, url: string): boolean {
    if (!buffer || buffer.byteLength < 4) return false;
    const view = new DataView(buffer);
    const a = view.getUint8(0);
    const b = view.getUint8(1);
    const c = view.getUint8(2);
    const d = view.getUint8(3);
    if (a === 0x52 && b === 0x49 && c === 0x46 && d === 0x46) return true;
    if (a === 0x49 && b === 0x44 && c === 0x33) return true;
    if (a === 0xFF && (b & 0xE0) === 0xE0) return true;
    if (a === 0x00 && b === 0x00 && (c === 0x00 || c === 0x01) && d >= 0x18) return true;
    return /\.(mp3|aac|m4a|wav|flac|amr|ogg)(?:[?#]|$)/i.test(url || '');
  }

  private extFromUrl(url: string): string {
    const match = (url || '').match(/\.([a-z0-9]{2,5})(?:[?#]|$)/i);
    const ext = match ? match[1].toLowerCase() : '';
    return /^(mp3|aac|m4a|wav|flac|amr|ogg)$/.test(ext) ? ext : 'mp3';
  }

  private contentTypeFromPath(path: string): string {
    const ext = this.extFromUrl(path);
    switch (ext) {
      case 'wav': return 'audio/wav';
      case 'aac': return 'audio/aac';
      case 'm4a': return 'audio/mp4';
      case 'flac': return 'audio/flac';
      case 'ogg': return 'audio/ogg';
      default: return 'audio/mpeg';
    }
  }

  private toRequestMethod(method: string): http.RequestMethod {
    switch ((method || '').toUpperCase()) {
      case 'POST': return http.RequestMethod.POST;
      case 'PUT': return http.RequestMethod.PUT;
      case 'DELETE': return http.RequestMethod.DELETE;
      case 'HEAD': return http.RequestMethod.HEAD;
      default: return http.RequestMethod.GET;
    }
  }

  private normalizeCharset(charset: string): string {
    const value = (charset || '').toLowerCase().replace(/["']/g, '').trim();
    if (value === 'gbk' || value === 'gb2312') return 'gb18030';
    return value || 'utf-8';
  }

  private normalizeSpeed(speed: number): number {
    return Math.max(0.5, Math.min(3, speed || 1));
  }

  // Matches the speed variables injected in runtimeForVoice inside a {{...}}
  // expression. When the request template consumes one of them, the provider
  // performs the speed change during synthesis and the player must stay at 1x.
  private static readonly SPEED_VAR_PATTERN: RegExp =
    new RegExp('\\{\\{[^}]*\\b(speakSpeed|speakSpeedPercent|speechRate|speed|rate)\\b[^}]*\\}\\}');

  /**
   * 音色的 speedMode 说了算；没写时按 URL 判断：用了倍速变量就是接口变速（engine），否则由播放器变速（client）。
   * client 时倍速变量按 1 倍代入，这样即使模板里带着倍速变量也不会接口、播放器各变一次。
   */
  private speedMode(voice: HttpTTS): string {
    const declared = (voice.speedMode || '').trim().toLowerCase();
    if (declared === 'engine' || declared === 'client') return declared;
    return HttpTtsReader.SPEED_VAR_PATTERN.test(voice.url || '') ? 'engine' : 'client';
  }

  private formatSpeed(speed: number): string {
    return String(Math.round(speed * 100) / 100);
  }

  private readAscii(view: DataView, offset: number, length: number): string {
    let value = '';
    for (let index = 0; index < length; index++) {
      value += String.fromCharCode(view.getUint8(offset + index));
    }
    return value;
  }

  private voiceKey(voice: HttpTTS): string {
    return String(voice.id || voice.name || voice.url || 'default');
  }

  private hashText(input: string): string {
    let hash = 2166136261;
    for (let i = 0; i < input.length; i++) {
      hash ^= input.charCodeAt(i);
      hash = Math.imul(hash, 16777619);
    }
    return (hash >>> 0).toString(16);
  }

  private errorBodyPreview(value: string): string {
    return (value || '')
      .replace(/\s+/g, ' ')
      .trim()
      .substring(0, 160);
  }

  // 失败提示要让用户分得清该换音色、该等一会儿还是服务端坏了：按状态码给出原因，JSON 只取其中的错误说明，
  // 云平台返回的 HTML 错误页不再原样显示。
  private describeHttpFailure(code: number, bodyText: string): string {
    let reason = '';
    if (code === 401 || code === 403) reason = '鉴权失败或无权使用该音色';
    else if (code === 404) reason = '接口地址或音色不存在';
    else if (code === 429) reason = '请求太频繁，被服务端限流';
    else if (code >= 500) reason = '服务端出错';
    const text = (bodyText || '').trim();
    let detail = '';
    if (/^<(?:!doctype|html)\b/i.test(text) || /<\/(?:html|body|head)>/i.test(text)) {
      const title = text.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
      detail = `服务端平台返回了错误网页${title ? `（${this.errorBodyPreview(title[1]).substring(0, 60)}）` : ''}`;
    } else if (/^[\[{]/.test(text)) {
      detail = this.errorBodyPreview(this.jsonErrorMessage(text) || text);
    } else {
      detail = this.errorBodyPreview(text);
    }
    const head = reason ? `HTTP ${code} ${reason}` : `HTTP ${code}`;
    return detail ? `${head}：${detail}` : head;
  }

  private jsonErrorMessage(text: string): string {
    try {
      const value = JSON.parse(text) as Record<string, Object>;
      if (!value || typeof value !== 'object') return '';
      const error = value['error'];
      if (typeof error === 'string') return error;
      if (error && typeof error === 'object') {
        const nested = (error as Record<string, Object>)['message'];
        if (typeof nested === 'string' && nested) return nested;
      }
      for (const key of ['message', 'msg', 'detail', 'errmsg']) {
        const item = value[key];
        if (typeof item === 'string' && item) return item;
      }
    } catch (_) {
    }
    return '';
  }

  private assertGeneration(generation: number): void {
    if (generation !== this.generation) {
      throw new HttpTtsCancelledError();
    }
  }

  private isCancelledError(error: Error): boolean {
    return error instanceof HttpTtsCancelledError || error.name === 'HttpTtsCancelledError' ||
      error.message === '自定义音色合成已停止';
  }

  private async delayCancelable(ms: number, generation: number): Promise<void> {
    await sleepMs(ms);
    this.assertGeneration(generation);
  }
}
