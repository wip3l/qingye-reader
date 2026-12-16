import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingNavRow, SettingRow, SettingSwitchRow } from '../components/common/SettingRow';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { MimoKeyEntry, MimoStore } from '../utils/mimo/MimoStore';
import { MimoClient } from '../utils/mimo/MimoClient';
import { MimoReadingSession } from '../utils/mimo/MimoReadingSession';
import { MimoPolicy, MIMO_VOICES } from '../core/mimo/MimoPolicy';
import { TtsPcmAudioPlayer } from '../utils/TtsPcmAudioPlayer';
import { ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { syncSystemBars } from '../utils/SystemBars';
import { AccountSessionStore } from '../account/AccountSessionStore';
import { AccountCommerceApi } from '../account/AccountCommerceApi';
import { MembershipBadge } from '../components/common/MembershipBadge';
import { ThemedDialog } from '../utils/ThemedDialog';

/** Result of one capability check: idle (not run), running, ok, fail, skipped. */
type MimoCheck = 'idle' | 'running' | 'ok' | 'fail' | 'skipped';

interface MimoCheckLineParams {
  title: string;
  check: MimoCheck;
  status: string;
}

/** Passed as one object literal so @Builder takes it by reference and refreshes on state changes. */
interface PrimaryButtonParams {
  label: string;
  enabled: boolean;
  action: () => void;
}

/** 一个密钥在列表里的状态标签：tone 为 ok / warn / bad / muted。 */
class KeyChip {
  text: string = '';
  tone: string = 'ok';
}

/** 一次测试的结果：语音能不能用（不能用时 failure 是密钥本身的原因，可能为空），角色分析能不能用。 */
class KeyProbe {
  speech: boolean = false;
  failure: string = '';
  analysis: boolean = false;
}

/**
 * MiMo 朗读设置。可以存多个密钥（自己的、终身会员一键添加的共享密钥，最多 MimoPolicy.MAX_KEYS 个），朗读时
 * 轮流用（MimoKeyPool）。还没有密钥时整页是首次设置；有了以后是开关、密钥列表与其他设置，添加密钥和单个密钥的
 * 操作都在底部面板里。
 */
@Entry
@Component
struct MimoSettingsPage {
  @StorageProp('appDarkMode') dark: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  /** 朗读中有密钥被暂停时 MimoStore 会加一，列表跟着刷新。 */
  @StorageProp('mimoKeysRevision') @Watch('reloadKeys') keysRevision: number = 0;
  @State entries: MimoKeyEntry[] = [];
  /** 首次设置（还没有密钥）。 */
  @State editing: boolean = true;
  @State keyInput: string = '';
  @State nameInput: string = '';
  @State consent: boolean = false;
  @State busy: boolean = false;
  /** A fresh key passed the speech check and can be saved. */
  @State tested: boolean = false;
  @State ttsCheck: MimoCheck = 'idle';
  @State analysisCheck: MimoCheck = 'idle';
  @State ttsStatus: string = '';
  @State analysisStatus: string = '';
  @State notice: string = '';
  @State filling: boolean = false;
  /** Read so the one-click fill button follows membership changes; the store stays authoritative. */
  @StorageProp('accountMembershipSku') membershipSku: string = '';
  @State voice: string = '白桦';
  @State voiceName: string = '白桦';
  @State mimoEnabled: boolean = false;
  @State multi: boolean = false;
  @State analysisAvailable: boolean = false;
  @State showAddSheet: boolean = false;
  @State showKeySheet: boolean = false;
  @State selectedId: string = '';
  @State renaming: boolean = false;
  @State renameInput: string = '';
  /** 每秒加一，让“限流中 · N 秒”跟着走。 */
  @State tick: number = 0;
  private testedKey: string = '';
  /** The member shared key never enters the text box, whose eye icon would reveal it. */
  private sharedKey: string = '';
  @State usingShared: boolean = false;
  private serial: number = 0;
  private ticker: number = -1;
  private client: MimoClient = new MimoClient();
  private player: TtsPcmAudioPlayer = new TtsPcmAudioPlayer();
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;

  aboutToAppear(): void { this.load(); }
  onPageShow(): void {
    syncSystemBars(getContext(this), this.dark, ThemeRuntime.pageColor(this.dark));
    // The reader can switch to single voice behind this page; keep an unsaved voice choice while setting up.
    this.syncSettings(!this.editing);
    this.reloadKeys();
    if (this.ticker < 0) {
      this.ticker = setInterval((): void => {
        if (this.entries.some((item: MimoKeyEntry): boolean => this.coolingSeconds(item) > 0)) this.tick++;
      }, 1000);
    }
  }
  // Leaving for the browser must not wipe a key the user just pasted.
  onPageHide(): void {
    this.stopTest();
    if (this.ticker >= 0) { clearInterval(this.ticker); this.ticker = -1; }
  }
  aboutToDisappear(): void {
    this.stopTest(); this.clearPendingKey(); this.testedKey = ''; this.player.release();
    if (this.ticker >= 0) { clearInterval(this.ticker); this.ticker = -1; }
  }
  private pendingKey(): string { return this.usingShared ? this.sharedKey : this.keyInput.trim(); }
  private clearPendingKey(): void { this.keyInput = ''; this.nameInput = ''; this.sharedKey = ''; this.usingShared = false; }
  private stopTest(): void {
    this.serial++; this.client.stop(); this.player.stop();
    if (this.busy) {
      this.busy = false;
      if (this.ttsCheck === 'running') { this.ttsCheck = 'idle'; this.ttsStatus = ''; }
      if (this.analysisCheck === 'running' || this.analysisCheck === 'idle') { this.analysisCheck = 'idle'; this.analysisStatus = ''; }
    }
  }
  private resetResults(): void {
    this.tested = false; this.testedKey = '';
    this.ttsCheck = 'idle'; this.analysisCheck = 'idle';
    this.ttsStatus = ''; this.analysisStatus = ''; this.notice = '';
  }
  private syncSettings(includeVoice: boolean = true): void {
    const settings = MimoStore.load();
    if (includeVoice) this.voice = settings.voice;
    try { this.voiceName = MimoStore.library().defaultPreset.name; } catch (_) { this.voiceName = settings.voice; }
    // 开关表示“启用 MiMo”（留在音色列表里），不是“此刻在用”：在朗读面板换别的音色不会把它关掉。
    this.mimoEnabled = settings.listed;
    this.multi = settings.multi; this.analysisAvailable = settings.analysisAvailable;
  }
  reloadKeys(): void {
    this.entries = MimoStore.keyEntries();
    this.syncSettings(!this.editing);
  }
  private async load(): Promise<void> {
    const serial = ++this.serial;
    this.syncSettings();
    try {
      await MimoStore.refreshPool();
      if (serial !== this.serial) return;
      this.entries = MimoStore.keyEntries();
      this.editing = this.entries.length === 0;
      this.syncSettings();
    } catch (error) { if (serial === this.serial) this.notice = (error as Error).message; }
    this.recognizeSharedKey();
  }
  /**
   * 旧版只存一个密钥，迁过来的“密钥 1”可能就是一键填充的共享密钥。终身会员第一次打开这页时取一次共享密钥比对，
   * 是的话改标成共享密钥（之后“一键添加”显示已添加）。只在取到结果后记下已比对，取不到下次再试。
   */
  private async recognizeSharedKey(): Promise<void> {
    if (MimoStore.load().sharedKeyChecked || MimoStore.hasSharedKey() || !this.lifetimeMember() ||
      !AccountSessionStore.isLoggedIn() || !this.entries.some((item: MimoKeyEntry): boolean => item.id === 'legacy')) {
      return;
    }
    try {
      const key = await AccountCommerceApi.fetchMimoSharedKey(AccountSessionStore.token());
      if (!key) return;
      const existing = await MimoStore.findBySecret(key);
      if (existing && existing.kind !== 'shared') MimoStore.markShared(existing.id);
      MimoStore.load().sharedKeyChecked = true;
      MimoStore.saveSettings();
      this.reloadKeys();
    } catch (_) {}
  }
  private lifetimeMember(): boolean {
    if (this.membershipSku !== 'LIFETIME' && this.membershipSku !== 'SUPER_LIFETIME') return false;
    const sku = AccountSessionStore.activeMembershipSku();
    return sku === 'LIFETIME' || sku === 'SUPER_LIFETIME';
  }
  private selected(): MimoKeyEntry | undefined {
    return this.entries.find((item: MimoKeyEntry): boolean => item.id === this.selectedId);
  }
  private coolingSeconds(item: MimoKeyEntry): number {
    return Math.ceil(Math.max(0, MimoStore.keyState(item.id).coolUntil - Date.now()) / 1000);
  }
  private chipOf(item: MimoKeyEntry, _tick: number): KeyChip {
    const chip = new KeyChip();
    const cooling = this.coolingSeconds(item);
    if (!item.enabled) { chip.text = '已停用'; chip.tone = 'muted'; }
    else if (item.paused) { chip.text = item.paused + ' · 已暂停'; chip.tone = 'bad'; }
    else if (cooling > 0) { chip.text = `限流中 · ${cooling} 秒`; chip.tone = 'warn'; }
    else if (!item.analysis) { chip.text = '可用 · 仅语音'; chip.tone = 'ok'; }
    else { chip.text = '可用'; chip.tone = 'ok'; }
    return chip;
  }
  private keySubtitle(item: MimoKeyEntry): string {
    return item.kind === 'shared' ? '终身会员 · 内容不显示' : item.tail;
  }

  /** Fills the operator's key for lifetime members. In the add sheet it is tested and saved right away. */
  private async fillSharedKey(autoSave: boolean): Promise<void> {
    if (this.busy) return;
    if (!AccountSessionStore.isLoggedIn()) { HdsFeedback.showToast('请先在“会员与账号”中登录'); return; }
    if (!this.lifetimeMember()) { HdsFeedback.showToast('会员共享密钥仅限终身会员'); return; }
    if (MimoStore.hasSharedKey()) { HdsFeedback.showToast('会员共享密钥已经添加过了'); return; }
    const serial = ++this.serial;
    this.busy = true; this.filling = true;
    try {
      const key = await AccountCommerceApi.fetchMimoSharedKey(AccountSessionStore.token());
      if (serial !== this.serial) return;
      // Distinct from the server's "no key stored" message, so a malformed stored key is told apart.
      if (!key || key.length > 4096 || /\s/.test(key)) throw new Error('服务端返回的共享密钥格式不正确，请联系开发者');
      // 以前用一键填充保存的密钥迁过来时记成了普通密钥：认出来就改标成共享密钥，不再重复测试、添加。
      const existing = await MimoStore.findBySecret(key);
      if (serial !== this.serial) return;
      if (existing) {
        if (existing.kind !== 'shared') MimoStore.markShared(existing.id);
        this.reloadKeys();
        this.showAddSheet = false;
        HdsFeedback.showToast('会员共享密钥已经在列表里了');
        return;
      }
      this.keyInput = '';
      this.sharedKey = key;
      this.usingShared = true;
      this.resetResults();
      if (!autoSave) {
        HdsFeedback.showToast(this.consent ? '已填入会员共享密钥，请点击测试' : '已填入会员共享密钥，请勾选同意后测试');
      }
    } catch (error) {
      if (serial === this.serial) HdsFeedback.showToast((error as Error).message || '填充失败，请稍后再试');
      return;
    } finally {
      if (serial === this.serial) this.busy = false;
      this.filling = false;
    }
    if (autoSave) {
      await this.test();
      if (this.tested) await this.save();
    }
  }
  private async openPlatform(): Promise<void> {
    try { await this.context.startAbility({ action: 'ohos.want.action.viewData', uri: 'https://platform.xiaomimimo.com/' }); }
    catch (_) { HdsFeedback.showToast('无法打开浏览器，请访问 platform.xiaomimimo.com'); }
  }
  /** 测试还没保存的密钥（首次设置页、添加面板）：语音试听并测角色分析，语音能用就可以保存。 */
  private async test(): Promise<void> {
    if (this.busy) return;
    const needsConsent = this.entries.length === 0;
    if ((needsConsent && !this.consent) || !this.pendingKey()) return;
    const serial = ++this.serial;
    this.resetResults();
    this.busy = true;
    this.ttsCheck = 'running'; this.ttsStatus = '正在等待试听音频…';
    this.analysisCheck = 'running'; this.analysisStatus = '正在识别示例人物…';
    ReaderTtsFloatingSession.stop();
    try {
      const key = this.pendingKey();
      if (!key || key.length > 4096 || /\s/.test(key)) throw new Error('请输入完整的 MiMo API Key');
      // Independent probes overlap network/model latency with the audible preview.
      const speechTask = this.testSpeech(key, serial, true);
      const analysisTask = this.testAnalysis(key, serial);
      const probe = await speechTask;
      const analysis = await analysisTask;
      if (serial !== this.serial || !probe.speech) return;
      this.testedKey = key; this.tested = true;
      this.notice = analysis ? '两项能力均可用，保存后即可使用。' : '语音合成可用，这个密钥只用于朗读，不参与人物识别。';
    } catch (error) {
      if (serial !== this.serial) return;
      this.ttsCheck = 'fail'; this.ttsStatus = (error as Error).message;
      this.analysisCheck = 'skipped'; this.analysisStatus = '未完成测试';
    } finally { if (serial === this.serial) { this.busy = false; this.player.stop(); } }
  }
  /** 重新测试一个已保存的密钥（带试听），按结果启用或暂停它。 */
  private async testSaved(id: string): Promise<void> {
    if (this.busy) return;
    const serial = ++this.serial;
    this.resetResults();
    this.busy = true;
    this.ttsCheck = 'running'; this.ttsStatus = '正在等待试听音频…';
    this.analysisCheck = 'running'; this.analysisStatus = '正在识别示例人物…';
    ReaderTtsFloatingSession.stop();
    try {
      const key = await MimoStore.secretOf(id);
      if (serial !== this.serial) return;
      if (!key) throw new Error('本机找不到这个密钥，请删除后重新添加');
      const speechTask = this.testSpeech(key, serial, true);
      const analysisTask = this.testAnalysis(key, serial);
      const probe = await speechTask;
      const analysis = await analysisTask;
      if (serial !== this.serial) return;
      await MimoStore.markKeyTested(id, probe.speech, probe.failure, analysis);
      this.reloadKeys();
      this.notice = !probe.speech ? (probe.failure ? '已暂停这个密钥。' : '') :
        analysis ? '两项能力均可用。' : '语音合成可用，这个密钥不参与人物识别。';
    } catch (error) {
      if (serial !== this.serial) return;
      this.ttsCheck = 'fail'; this.ttsStatus = (error as Error).message;
      this.analysisCheck = 'skipped'; this.analysisStatus = '未完成测试';
    } finally { if (serial === this.serial) { this.busy = false; this.player.stop(); } }
  }
  /** 逐个测试全部密钥（不试听），更新各自的状态，最后汇总一句。 */
  private async testAll(): Promise<void> {
    if (this.busy || this.entries.length === 0) return;
    const serial = ++this.serial;
    this.resetResults();
    this.busy = true;
    ReaderTtsFloatingSession.stop();
    let usable = 0;
    const failed: string[] = [];
    try {
      const list = this.entries.slice();
      for (let index = 0; index < list.length; index++) {
        this.notice = `正在测试第 ${index + 1}/${list.length} 个密钥…`;
        const key = await MimoStore.secretOf(list[index].id);
        if (serial !== this.serial) return;
        let probe = new KeyProbe();
        let analysis = false;
        if (key) {
          const speechTask = this.testSpeech(key, serial, false);
          const analysisTask = this.testAnalysis(key, serial);
          probe = await speechTask;
          analysis = await analysisTask;
        }
        if (serial !== this.serial) return;
        await MimoStore.markKeyTested(list[index].id, probe.speech, probe.failure, analysis);
        if (probe.speech) usable++;
        else failed.push(MimoStore.keyDisplayName(list[index]) + (probe.failure ? '（' + probe.failure + '）' : ''));
      }
      this.reloadKeys();
      this.resetResults();
      this.notice = `${usable} 个密钥可用` + (failed.length ? '；不可用：' + failed.join('、') : '。');
    } catch (error) {
      if (serial === this.serial) this.notice = (error as Error).message;
    } finally { if (serial === this.serial) { this.busy = false; this.player.stop(); } }
  }
  private async testSpeech(key: string, serial: number, play: boolean): Promise<KeyProbe> {
    const probe = new KeyProbe();
    const startedAt = Date.now();
    let firstChunk = true;
    let pending: Promise<void> = Promise.resolve();
    let playbackError: Error | null = null;
    console.info('[MiMo test] speech request started');
    try {
      await this.client.synthesize(key, '雨声渐渐小了，远处的山色清晰起来。', this.voice,
        '自然平静的旁白', async (pcm: ArrayBuffer): Promise<void> => {
          if (serial !== this.serial) throw new Error('测试已取消');
          if (!play) return;
          if (playbackError) throw playbackError;
          const first = firstChunk;
          if (first) {
            firstChunk = false;
            console.info(`[MiMo test] first PCM: elapsedMs=${Date.now() - startedAt}`);
            this.ttsStatus = '音频已返回，正在准备播放…';
          }
          const write = first ? this.player.writeSegment(pcm, 24000, (): void => {
            if (serial !== this.serial) return;
            this.ttsStatus = '正在播放试听…';
            console.info(`[MiMo test] playback started: elapsedMs=${Date.now() - startedAt}`);
          }) : this.player.write(pcm, 24000);
          pending = Promise.all([pending, write]).then((): void => {});
          pending.catch((error: Error): void => { playbackError = error; });
        }, (delay: number): void => {
          if (serial !== this.serial) return;
          this.ttsStatus = `语音请求被限流，${Math.ceil(delay / 1000)} 秒后自动重试…`;
          console.info(`[MiMo test] speech retry: delayMs=${delay}`);
        });
      if (serial !== this.serial) return probe;
      console.info(`[MiMo test] speech stream complete: elapsedMs=${Date.now() - startedAt}`);
      if (play) {
        await pending;
        if (serial !== this.serial) return probe;
        await this.player.drain();
        if (serial !== this.serial) return probe;
      }
      this.ttsCheck = 'ok'; this.ttsStatus = play ? '可用，已播放试听' : '可用';
      console.info(`[MiMo test] playback complete: elapsedMs=${Date.now() - startedAt}`);
      probe.speech = true;
      return probe;
    } catch (error) {
      if (serial !== this.serial) return probe;
      this.player.stop();
      this.ttsCheck = 'fail'; this.ttsStatus = (error as Error).message;
      probe.failure = MimoClient.keyFailureOf(error as Error);
      console.info(`[MiMo test] speech failed: elapsedMs=${Date.now() - startedAt}`);
      return probe;
    }
  }
  private async testAnalysis(key: string, serial: number): Promise<boolean> {
    const startedAt = Date.now();
    console.info('[MiMo test] analysis request started');
    try {
      await this.client.analyze(key, MimoPolicy.split('小明说：“我们走吧。”'), [], '', (delay: number): void => {
        if (serial !== this.serial) return;
        this.analysisStatus = `角色分析被限流，${Math.ceil(delay / 1000)} 秒后自动重试…`;
        console.info(`[MiMo test] analysis retry: delayMs=${delay}`);
      });
      if (serial !== this.serial) return false;
      this.analysisCheck = 'ok'; this.analysisStatus = '可用';
      console.info(`[MiMo test] analysis complete: elapsedMs=${Date.now() - startedAt}`);
      return true;
    } catch (error) {
      if (serial !== this.serial) return false;
      this.analysisCheck = 'fail'; this.analysisStatus = (error as Error).message;
      console.info(`[MiMo test] analysis failed: elapsedMs=${Date.now() - startedAt}`);
      return false;
    }
  }
  private async save(): Promise<void> {
    if (!this.tested || !this.testedKey || this.busy) return;
    const first = this.entries.length === 0;
    this.busy = true;
    try {
      await MimoStore.addKey(this.testedKey, this.nameInput, this.usingShared, this.analysisCheck === 'ok', this.voice);
      this.clearPendingKey(); this.consent = false; this.editing = false;
      this.resetResults(); this.reloadKeys();
      if (first) HdsFeedback.showToast(this.multi ? '已开启 MiMo 多角色朗读' : '已开启 MiMo 单音色朗读');
      else { this.showAddSheet = false; HdsFeedback.showToast('已添加密钥，朗读时轮流使用'); }
    } catch (error) { this.notice = (error as Error).message; }
    finally { this.busy = false; }
  }
  private openAdd(): void {
    if (this.entries.length >= MimoPolicy.MAX_KEYS) { HdsFeedback.showToast(`最多保存 ${MimoPolicy.MAX_KEYS} 个密钥`); return; }
    this.stopTest(); this.resetResults(); this.clearPendingKey();
    this.showAddSheet = true;
  }
  private openKey(item: MimoKeyEntry): void {
    this.stopTest(); this.resetResults();
    this.selectedId = item.id; this.renaming = false; this.renameInput = item.name;
    this.showKeySheet = true;
  }
  private async setKeyEnabled(item: MimoKeyEntry, enabled: boolean): Promise<void> {
    // 开关只按 isOn 传值：先改本地列表，免得存盘期间开关被重建回旧值、又触发一次相反的回调。
    if (item.enabled === enabled) return;
    this.entries = this.entries.map((entry: MimoKeyEntry): MimoKeyEntry => {
      if (entry.id !== item.id) return entry;
      const copy = MimoStore.keyEntries().find((saved: MimoKeyEntry): boolean => saved.id === entry.id) || entry;
      copy.enabled = enabled;
      if (enabled) copy.paused = '';
      return copy;
    });
    try { await MimoStore.setKeyEnabled(item.id, enabled); this.reloadKeys(); }
    catch (error) { HdsFeedback.showToast((error as Error).message); this.reloadKeys(); }
  }
  private commitRename(): void {
    MimoStore.renameKey(this.selectedId, this.renameInput);
    this.renaming = false; this.reloadKeys();
  }
  private async removeKey(item: MimoKeyEntry): Promise<void> {
    const last = this.entries.length === 1;
    const result = await ThemedDialog.showDialog(this.getUIContext(), { title: `删除“${MimoStore.keyDisplayName(item)}”？`,
      message: last ? '这是最后一个密钥，删除后将停止 MiMo 朗读。人物档案保留。' : '朗读改用其余的密钥。',
      buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.dark) },
        { text: '删除', color: ThemeRuntime.dangerColor(this.dark) }] });
    if (result.index !== 1) return;
    try {
      this.stopTest();
      if (last) await ReaderTtsFloatingSession.stop();
      await MimoStore.removeKey(item.id);
      this.showKeySheet = false;
      this.resetResults(); this.reloadKeys();
      if (this.entries.length === 0) { this.editing = true; this.consent = false; this.clearPendingKey(); }
      HdsFeedback.showToast('密钥已删除');
    } catch (error) { this.notice = (error as Error).message; }
  }
  private setMode(multi: boolean): void {
    if (multi && !MimoStore.load().analysisAvailable) { HdsFeedback.showToast('请先重新测试，有密钥通过角色分析后再开启'); return; }
    this.multi = multi; MimoStore.load().multi = multi; MimoStore.saveSettings();
  }
  private setVoice(voice: string): void {
    this.voice = voice;
    if (!this.editing) { MimoStore.load().voice = voice; MimoStore.saveSettings(); }
  }

  build() {
    Stack() {
      Stack() {
        PageScaffold({ title: 'MiMo 朗读', content: () => { this.content() } })
      }.width('100%').height('100%')
      .bindSheet($$this.showKeySheet, this.keySheet(), this.sheetOptions(() => { this.showKeySheet = false; }))
    }.width('100%').height('100%')
    .bindSheet($$this.showAddSheet, this.addSheet(), this.sheetOptions(() => { this.showAddSheet = false; }))
  }
  sheetOptions(closed: () => void): SheetOptions {
    return ImmersiveMaterialRuntime.applySheetMaterial(this.immersiveLightLevel, {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      onDisappear: () => { closed(); this.stopTest(); this.resetResults(); this.clearPendingKey(); this.renaming = false; }
    }, this.dark, ThemeRuntime.accentColor(this.dark));
  }
  @Builder
  content() {
    Column({ space: AppSpacing.LG }) {
      if (this.editing) {
        this.voiceManagementSection()
        this.setupSection()
        if (this.ttsCheck !== 'idle') {
          this.resultCard()
        }
      } else {
        this.configuredSection()
      }
      if (this.notice && !this.showAddSheet && !this.showKeySheet) {
        Text(this.notice).fontSize(AppFontSize.BODY).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
      }
      Text('MiMo 用量计入密钥所属的小米账号，不消耗 App 在线朗读字数包。多角色朗读的人物识别与语音合成分别计费。')
        .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
    }.width('100%').constraintSize({ maxWidth: 760 })
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG })
  }

  @Builder
  setupSection() {
    Column({ space: AppSpacing.MD }) {
      Text('让书中的人物拥有自己的声音').fontSize(AppFontSize.TITLE).fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark)).width('100%')
      Text('使用你自己的小米 MiMo API Key，自动区分旁白与人物，并为每个人物分配音色。')
        .fontSize(AppFontSize.BODY).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
    }.width('100%').padding({ top: AppSpacing.SM, bottom: AppSpacing.XS })

    Column() {
      this.step(1, '登录小米 MiMo 开放平台')
      this.step(2, '在控制台创建并复制 API Key')
      this.step(3, '粘贴到下方，测试通过后保存')
      Button('前往 MiMo 开放平台').height(40).margin({ top: AppSpacing.MD })
        .backgroundColor(ThemeRuntime.softFillColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
        .fontSize(AppFontSize.BODY).onClick(() => this.openPlatform())
    }.width('100%').padding(AppSpacing.XL).alignItems(HorizontalAlign.Start)
    .backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    Column({ space: AppSpacing.LG }) {
      Text('API Key').fontSize(AppFontSize.BODY_LARGE).fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark)).width('100%')
      this.keyFields(true)
      Row({ space: AppSpacing.MD }) {
        Checkbox().select(this.consent).enabled(!this.busy).selectedColor(ThemeRuntime.accentColor(this.dark))
          .width(20).height(20).margin(0)
          .onChange((value: boolean) => { this.consent = value; })
        Text('我知晓小说片段将发送给小米进行人物识别与语音合成，用量和费用以小米平台规则为准。')
          .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).layoutWeight(1)
          .onClick(() => { if (!this.busy) this.consent = !this.consent; })
      }.width('100%').alignItems(VerticalAlign.Top)
    }.width('100%').padding(AppSpacing.XL)
    .backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    Column() {
      this.voiceRow()
    }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    // Pass an object literal: by-value @Builder arguments freeze at first build, which kept this button disabled.
    if (this.tested) {
      this.primaryButton({ label: this.analysisCheck === 'ok' ? '保存并开启多角色朗读' : '保存并使用单音色朗读',
        enabled: !this.busy, action: () => this.save() })
    } else {
      this.primaryButton({ label: this.busy ? '正在测试…' : '测试连接与试听',
        enabled: !this.busy && this.consent && this.pendingKey().length > 0, action: () => this.test() })
    }
  }

  /** 首次设置页与添加面板共用：密钥输入框（或已填入的共享密钥）、首次设置时的一键填充、提示。 */
  @Builder
  keyFields(firstSetup: boolean) {
    if (this.usingShared) {
      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.checkmark_shield')).fontSize(20).fontColor([ThemeRuntime.accentColor(this.dark)])
        Text('已填入会员共享密钥').fontSize(AppFontSize.BODY).fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .layoutWeight(1)
        Button('改用自己的密钥').height(32).fontSize(AppFontSize.CAPTION).enabled(!this.busy)
          .backgroundColor(Color.Transparent).fontColor(ThemeRuntime.subTextColor(this.dark))
          .onClick(() => { this.clearPendingKey(); this.resetResults(); })
      }.width('100%').height(46).padding({ left: AppSpacing.LG, right: AppSpacing.XS })
      .borderRadius(ThemeRuntime.mediumRadius()).backgroundColor(ThemeRuntime.inputColor(this.dark))
    } else {
      TextInput({ text: this.keyInput, placeholder: '按量付费 sk- 或 Token Plan tp-/ttp- 密钥' }).type(InputType.Password)
        .showPasswordIcon(true).maxLength(4096).enabled(!this.busy).height(46)
        .backgroundColor(ThemeRuntime.inputColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
        .onChange((value: string) => { this.keyInput = value; this.resetResults(); })
      if (firstSetup) {
        Row({ space: AppSpacing.SM }) {
          MembershipBadge({ sku: 'LIFETIME' })
          Text(this.lifetimeMember() ? '终身会员可直接使用开发者提供的密钥' : '终身会员可一键填入开发者提供的密钥')
            .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).layoutWeight(1)
          Button(this.filling ? '填充中…' : '一键填充').height(32).fontSize(AppFontSize.CAPTION)
            .enabled(!this.busy).opacity(this.lifetimeMember() && !this.busy ? 1 : 0.5)
            .backgroundColor(ThemeRuntime.softFillColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
            .onClick(() => this.fillSharedKey(false))
        }.width('100%')
      }
    }
    Text(this.usingShared ? '共享密钥不会在界面中显示，只保存在本机安全存储中。' :
      MimoPolicy.isTokenPlan(this.keyInput.trim()) ?
      'Token Plan 密钥将使用套餐专属地址；若套餐不含语音合成，请改用按量付费的 sk- 密钥。' :
      '只保存在本机安全存储中，不随备份、同步或分享导出。')
      .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
  }

  @Builder
  configuredSection() {
    Column() {
      SettingSwitchRow({ title: '使用 MiMo 朗读', isOn: this.mimoEnabled,
        onChange: (value: boolean) => {
          if (MimoStore.load().enabled !== value) ReaderTtsFloatingSession.stop();
          this.mimoEnabled = value; MimoStore.setListed(value);
        } })
      SettingSwitchRow({ title: '自动多角色', isOn: this.multi, switchEnabled: this.analysisAvailable, showDivider: false,
        description: this.analysisAvailable ? '识别旁白与人物，分别使用不同音色' : '没有通过角色分析的密钥，暂不可用',
        onChange: (value: boolean) => this.setMode(value) })
    }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    this.keysSection()

    this.voiceManagementSection()

    Column() {
      SettingNavRow({ title: '人物档案', description: '多角色朗读过的书，调整人物音色与对白归属',
        onTap: () => router.pushUrl({ url: 'pages/MimoBooks' }) })
      SettingNavRow({ title: '重新测试全部密钥', description: '逐个测试，会产生少量用量',
        value: this.busy ? '测试中…' : '', onTap: () => this.testAll() })
      SettingNavRow({ title: '清理 MiMo 缓存', description: '保留密钥和人物设置', showDivider: false,
        onTap: () => { MimoReadingSession.clearCache(); HdsFeedback.showToast('MiMo 缓存已清理'); } })
    }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    Column() {
      SettingNavRow({ title: '查看用量与余额', description: '前往小米 MiMo 控制台', showDivider: false,
        onTap: () => this.openPlatform() })
    }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())
  }

  @Builder
  keysSection() {
    Row() {
      Text('API 密钥').fontSize(AppFontSize.BODY).fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark))
      Blank()
      Text(`${this.entries.length} 个` + (this.entries.length > 1 ? ' · 轮流使用' : ''))
        .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark))
    }.width('100%').padding({ left: AppSpacing.XS, right: AppSpacing.XS, top: AppSpacing.XS })
    .margin({ bottom: -AppSpacing.SM })

    Column() {
      ForEach(this.entries, (item: MimoKeyEntry) => {
        SettingRow({ title: MimoStore.keyDisplayName(item), description: this.keySubtitle(item),
          icon: item.kind === 'shared' ? $r('sys.symbol.checkmark_shield') : $r('sys.symbol.key'),
          titleColor: item.enabled && !item.paused ? undefined : ThemeRuntime.subTextColor(this.dark),
          onTap: () => this.openKey(item) }) {
          this.chip(this.chipOf(item, this.tick))
        }
      }, (item: MimoKeyEntry): string => item.id + '|' + item.name + '|' + item.enabled + '|' + item.paused + '|' + item.analysis)
      if (this.entries.length < MimoPolicy.MAX_KEYS) {
        SettingNavRow({ title: '添加密钥', icon: $r('sys.symbol.plus'), titleColor: ThemeRuntime.accentColor(this.dark),
          showDivider: false, onTap: () => this.openAdd() })
      }
    }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    Text('朗读时轮流使用已启用的密钥，某个被限流或出错就换下一个。同一个小米账号下的多个密钥共用额度，要分摊限流请用不同账号的密钥。')
      .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
      .padding({ left: AppSpacing.XS, right: AppSpacing.XS }).margin({ top: -AppSpacing.SM })
  }

  @Builder
  chip(chip: KeyChip) {
    Text(chip.text).fontSize(AppFontSize.CAPTION).maxLines(1)
      .padding({ left: 9, right: 9, top: 3, bottom: 3 }).borderRadius(12)
      .fontColor(chip.tone === 'ok' ? ThemeRuntime.successColor(this.dark) :
        chip.tone === 'warn' ? ThemeRuntime.warningColor(this.dark) :
        chip.tone === 'bad' ? ThemeRuntime.dangerColor(this.dark) : ThemeRuntime.subTextColor(this.dark))
      .backgroundColor(chip.tone === 'ok' ? ThemeRuntime.successSurfaceColor(this.dark) : ThemeRuntime.softFillColor(this.dark))
      .margin({ left: AppSpacing.SM })
  }

  @Builder
  addSheet() {
    Column({ space: AppSpacing.LG }) {
      Text('添加密钥').fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark)).width('100%')
      Row({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.checkmark_shield')).fontSize(22).fontColor([ThemeRuntime.accentColor(this.dark)])
        Column({ space: AppSpacing.XXS }) {
          Text('会员共享密钥').fontSize(AppFontSize.BODY_LARGE).fontColor(ThemeRuntime.primaryTextColor(this.dark))
          Text(this.lifetimeMember() ? '终身会员可直接加入列表，与自己的密钥一起轮流用' : '终身会员可一键加入开发者提供的密钥')
            .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.entries.some((item: MimoKeyEntry): boolean => item.kind === 'shared')) {
          Text('已添加').fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark))
        } else {
          Button(this.filling ? '添加中…' : this.usingShared && this.busy ? '测试中…' : '一键添加').height(32)
            .fontSize(AppFontSize.CAPTION).enabled(!this.busy).opacity(this.lifetimeMember() && !this.busy ? 1 : 0.5)
            .backgroundColor(ThemeRuntime.softFillColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
            .onClick(() => this.fillSharedKey(true))
        }
      }.width('100%').padding(AppSpacing.LG).borderRadius(ThemeRuntime.mediumRadius())
      .backgroundColor(ThemeRuntime.accentSurfaceColor(this.dark))

      if (!this.usingShared) {
        Text('或添加自己的密钥').fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
        this.keyFields(false)
        TextInput({ text: this.nameInput, placeholder: '名称（可选），如：备用账号' }).maxLength(20).enabled(!this.busy).height(46)
          .backgroundColor(ThemeRuntime.inputColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .onChange((value: string) => { this.nameInput = value; })
        Text('同一个小米账号下的密钥共用额度，要分摊限流请用另一个账号的密钥。')
          .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.warningColor(this.dark)).width('100%')
      }
      if (this.ttsCheck !== 'idle') {
        this.checkCard()
      }
      if (this.notice) {
        Text(this.notice).fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
      }
      if (!this.usingShared) {
        if (this.tested) {
          this.primaryButton({ label: '保存密钥', enabled: !this.busy, action: () => this.save() })
        } else {
          this.primaryButton({ label: this.busy ? '正在测试…' : '测试连接与试听',
            enabled: !this.busy && this.pendingKey().length > 0, action: () => this.test() })
        }
      }
    }.width('100%').padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.XXL })
  }

  @Builder
  keySheet() {
    Column({ space: AppSpacing.LG }) {
      if (this.selected()) {
        Row({ space: AppSpacing.MD }) {
          Stack() {
            SymbolGlyph(this.selected()?.kind === 'shared' ? $r('sys.symbol.checkmark_shield') : $r('sys.symbol.key'))
              .fontSize(22).fontColor([ThemeRuntime.accentColor(this.dark)])
          }.width(44).height(44).borderRadius(14).backgroundColor(ThemeRuntime.accentSurfaceColor(this.dark))
          Column({ space: AppSpacing.XXS }) {
            Text(MimoStore.keyDisplayName(this.selected() as MimoKeyEntry)).fontSize(AppFontSize.SUBTITLE)
              .fontWeight(FontWeight.Medium).fontColor(ThemeRuntime.primaryTextColor(this.dark))
            Text(this.keySubtitle(this.selected() as MimoKeyEntry)).fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.subTextColor(this.dark))
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%')

        Row({ space: AppSpacing.SM }) {
          this.statTile(String(MimoStore.keyState(this.selectedId).day === this.today() ?
            MimoStore.keyState(this.selectedId).requests : 0), '今天请求', false)
          this.statTile(String(MimoStore.keyState(this.selectedId).day === this.today() ?
            MimoStore.keyState(this.selectedId).limited : 0), '今天被限流',
            MimoStore.keyState(this.selectedId).day === this.today() && MimoStore.keyState(this.selectedId).limited > 0)
          this.statTile(this.averageText(), '平均合成耗时', false)
        }.width('100%')

        if (this.keyNotice(this.tick)) {
          Text(this.keyNotice(this.tick)).fontSize(AppFontSize.CAPTION).width('100%')
            .padding(AppSpacing.MD).borderRadius(ThemeRuntime.mediumRadius())
            .fontColor(this.selected()?.paused ? ThemeRuntime.dangerColor(this.dark) : ThemeRuntime.warningColor(this.dark))
            .backgroundColor(ThemeRuntime.softFillColor(this.dark))
        }

        if (this.renaming) {
          TextInput({ text: this.renameInput, placeholder: '密钥名称' }).maxLength(20).height(46)
            .backgroundColor(ThemeRuntime.inputColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
            .defaultFocus(true)
            .onChange((value: string) => { this.renameInput = value; })
            .onSubmit(() => this.commitRename())
          this.primaryButton({ label: '保存名称', enabled: this.renameInput.trim().length > 0, action: () => this.commitRename() })
        } else {
          Column() {
            SettingNavRow({ title: '重新测试与试听', description: '会产生少量用量', icon: $r('sys.symbol.play_fill'),
              value: this.busy ? '测试中…' : '', onTap: () => this.testSaved(this.selectedId) })
            if (this.selected()?.kind !== 'shared') {
              SettingNavRow({ title: '重命名', icon: $r('sys.symbol.square_and_pencil'),
                onTap: () => { this.renameInput = this.selected()?.name || ''; this.renaming = true; } })
            }
            SettingSwitchRow({ title: '启用', description: '关掉后朗读不再用它，密钥保留',
              isOn: this.selected()?.enabled === true,
              onChange: (value: boolean) => { const item = this.selected(); if (item) this.setKeyEnabled(item, value); } })
            SettingNavRow({ title: '删除此密钥', icon: $r('sys.symbol.trash'), titleColor: ThemeRuntime.dangerColor(this.dark),
              showDivider: false, onTap: () => { const item = this.selected(); if (item) this.removeKey(item); } })
          }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())
        }
        if (this.ttsCheck !== 'idle') {
          this.checkCard()
        }
        if (this.notice) {
          Text(this.notice).fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
        }
      }
    }.width('100%').padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.XXL })
  }
  private today(): string {
    const date = new Date();
    return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()}`;
  }
  private averageText(): string {
    const state = MimoStore.keyState(this.selectedId);
    if (state.day !== this.today() || state.okCount === 0) return '—';
    return (state.okMs / state.okCount / 1000).toFixed(1) + ' 秒';
  }
  private keyNotice(_tick: number): string {
    const item = this.selected();
    if (!item) return '';
    if (!item.enabled) return '';
    if (item.paused) return `小米拒绝了这个密钥（${item.paused}），已暂停。处理后点“重新测试与试听”或重新打开“启用”。`;
    const cooling = this.coolingSeconds(item);
    if (cooling > 0) return `被限流，${cooling} 秒后再用；这期间由其他密钥接着读。`;
    return '';
  }

  @Builder
  statTile(value: string, label: string, warn: boolean) {
    Column({ space: AppSpacing.XXS }) {
      Text(value).fontSize(AppFontSize.SUBTITLE).fontWeight(FontWeight.Medium)
        .fontColor(warn ? ThemeRuntime.warningColor(this.dark) : ThemeRuntime.primaryTextColor(this.dark))
      Text(label).fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark))
    }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding(AppSpacing.MD)
    .borderRadius(ThemeRuntime.mediumRadius()).backgroundColor(ThemeRuntime.softFillColor(this.dark))
  }

  @Builder
  voiceManagementSection() {
    Column() {
      SettingNavRow({ title: '默认声音', description: '单音色朗读及未匹配人物使用，已有绑定保留', value: this.voiceName,
        onTap: () => router.pushUrl({ url: 'pages/MimoVoices', params: { screen: 'default' } }) })
      SettingNavRow({ title: '音色与提示词', description: '新增、编辑和试听自定义声音',
        onTap: () => router.pushUrl({ url: 'pages/MimoVoices', params: { screen: 'library' } }) })
      SettingNavRow({ title: '我的嗓音', description: '用文字设计或导入录音，在“基础音色”里选用',
        onTap: () => router.pushUrl({ url: 'pages/MimoVoiceSamples' }) })
      SettingNavRow({ title: '默认音色方案', description: '只在方案候选内为新人物分配声音', showDivider: false,
        onTap: () => router.pushUrl({ url: 'pages/MimoVoices', params: { screen: 'schemes' } }) })
    }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())
  }

  @Builder
  resultCard() {
    Column({ space: AppSpacing.LG }) {
      this.checkLine({ title: '语音合成', check: this.ttsCheck, status: this.ttsStatus })
      this.checkLine({ title: '角色分析', check: this.analysisCheck, status: this.analysisStatus })
      if (this.ttsCheck === 'fail') {
        Button('前往小米控制台查看').height(36).fontSize(AppFontSize.CAPTION)
          .backgroundColor(ThemeRuntime.softFillColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .onClick(() => this.openPlatform())
      }
    }.width('100%').padding(AppSpacing.XL).alignItems(HorizontalAlign.Start)
    .backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())
  }
  /** 面板里的测试结果：底色比卡片浅一档。 */
  @Builder
  checkCard() {
    Column({ space: AppSpacing.LG }) {
      this.checkLine({ title: '语音合成', check: this.ttsCheck, status: this.ttsStatus })
      this.checkLine({ title: '角色分析', check: this.analysisCheck, status: this.analysisStatus })
    }.width('100%').padding(AppSpacing.LG).alignItems(HorizontalAlign.Start)
    .backgroundColor(ThemeRuntime.softFillColor(this.dark)).borderRadius(ThemeRuntime.mediumRadius())
  }

  @Builder
  checkLine($$: MimoCheckLineParams) {
    Row({ space: AppSpacing.MD }) {
      if ($$.check === 'running') {
        LoadingProgress().width(20).height(20).color(ThemeRuntime.accentColor(this.dark))
      } else {
        SymbolGlyph($$.check === 'ok' ? $r('sys.symbol.checkmark_circle_fill') :
          $$.check === 'fail' ? $r('sys.symbol.xmark_circle_fill') : $r('sys.symbol.exclamationmark_circle'))
          .fontSize(20)
          .fontColor([$$.check === 'ok' ? ThemeRuntime.successColor(this.dark) :
            $$.check === 'fail' ? ThemeRuntime.dangerColor(this.dark) : ThemeRuntime.subTextColor(this.dark)])
      }
      Column({ space: AppSpacing.XXS }) {
        Text($$.title).fontSize(AppFontSize.BODY_LARGE).fontColor(ThemeRuntime.primaryTextColor(this.dark))
        if ($$.status) {
          Text($$.status).fontSize(AppFontSize.CAPTION).width('100%')
            .fontColor($$.check === 'fail' ? ThemeRuntime.dangerColor(this.dark) : ThemeRuntime.subTextColor(this.dark))
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').alignItems(VerticalAlign.Top)
  }

  @Builder
  step(index: number, text: string) {
    Row({ space: AppSpacing.MD }) {
      Text(String(index)).fontSize(AppFontSize.CAPTION).fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.accentColor(this.dark)).textAlign(TextAlign.Center)
        .width(22).height(22).borderRadius(11).backgroundColor(ThemeRuntime.accentSurfaceColor(this.dark))
      Text(text).fontSize(AppFontSize.BODY).fontColor(ThemeRuntime.primaryTextColor(this.dark)).layoutWeight(1)
    }.width('100%').padding({ top: AppSpacing.XS, bottom: AppSpacing.XS })
  }

  @Builder
  primaryButton(params: PrimaryButtonParams) {
    Button(params.label).width('100%').height(46).enabled(params.enabled).opacity(params.enabled ? 1 : 0.5)
      .backgroundColor(ThemeRuntime.buttonColor(this.dark))
      .fontColor(ThemeRuntime.onAccentColor(ThemeRuntime.buttonColor(this.dark)))
      .onClick(() => params.action())
  }

  @Builder
  voiceRow() {
    SettingRow({ title: this.multi && !this.editing ? '默认音色' : '旁白音色',
      description: this.multi && !this.editing ? '新书旁白使用，人物音色在“人物档案”中调整' : '',
      showDivider: false }) {
      Select(MIMO_VOICES.map((voice: string): SelectOption => ({ value: voice })))
        .enabled(!this.busy)
        .value(this.voice).selected(MIMO_VOICES.indexOf(this.voice))
        .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
        .optionFont({ family: this.applicationFontFamily })
        .selectedOptionFont({ family: this.applicationFontFamily })
        .fontColor(ThemeRuntime.subTextColor(this.dark))
        .backgroundColor(Color.Transparent)
        .arrowPosition(ArrowPosition.END)
        .padding({ left: 0, right: 0 })
        .borderRadius(16)
        .border({ width: 0 })
        .divider(null)
        .optionBgColor(Color.Transparent)
        .optionFontColor(ThemeRuntime.primaryTextColor(this.dark))
        .selectedOptionFontColor(ThemeRuntime.accentColor(this.dark))
        .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.dark))
        .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.dark))
        .menuBackgroundBlurStyle(BlurStyle.NONE)
        .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
        .accessibilityText('音色，' + this.voice)
        .onSelect((index: number) => this.setVoice(MIMO_VOICES[index]))
    }
  }
}
