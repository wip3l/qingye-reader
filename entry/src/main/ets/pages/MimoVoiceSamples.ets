import { promptAction, router } from '@kit.ArkUI';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import { PageScaffold } from '../components/common/PageScaffold';
import { ImmersiveMaterialSurface } from '../components/ImmersiveMaterialSurface';
import { ImmersiveHeaderAction } from '../components/ImmersiveHeaderAction';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ThemedDialog } from '../utils/ThemedDialog';
import { syncSystemBars } from '../utils/SystemBars';
import { selectDocuments, copyFile } from '../platform/Files';
import { fileUri } from '../platform/FileUri';
import { MimoStore, MimoVoiceSampleFile } from '../utils/mimo/MimoStore';
import { MimoVoiceSamples } from '../utils/mimo/MimoVoiceSamples';
import { MimoClient } from '../utils/mimo/MimoClient';
import { MimoPreviewSession } from '../utils/mimo/MimoPreviewSession';
import { TtsPcmAudioPlayer } from '../utils/TtsPcmAudioPlayer';
import { ReaderTtsFloatingSession } from '../utils/ReaderTtsFloatingSession';
import { MimoPolicy, MimoRole } from '../core/mimo/MimoPolicy';
import { MimoVoicePolicy, MimoVoicePreset, MimoVoiceSample } from '../core/mimo/MimoVoicePolicy';

/**
 * screen：list 嗓音库，design 设计页，rename 改名。
 * 从提示词编辑页的“设计新嗓音…”进来带 pick：保存后把嗓音交回编辑页；
 * 从人物声音页进来带 book + roleId：按人物预填描述，保存后建一个专属预设并绑给这个人物。
 */
class MimoVoiceSamplesParams {
  screen: string = 'list';
  pick: boolean = false;
  book: string = '';
  roleId: string = '';
}
class DesignCandidate {
  key: number = 0;
  state: string = 'loading';
  pcm: Uint8Array = new Uint8Array(0);
  peaks: number[] = [];
  error: string = '';
}
const CANDIDATE_COUNT: number = 3;
const CANDIDATE_COLORS: string[] = ['#C98A2E', '#2F8C86', '#B65A6E'];
const DESIGN_CHIPS: string[] = ['中年男声', '清亮少女', '慈祥老人', '少年', '磁性低沉', '语速偏慢'];
const CHIP_PHRASES: string[] = [
  '三十多岁的男性，嗓音温厚低沉', '十七八岁的少女，声音清亮干净', '六十多岁的老人，嗓音略带沙哑、慈祥温和',
  '十五六岁的少年，声音清爽带点稚气', '声音有磁性，低沉醇厚', '说话不紧不慢'
];
const PREVIEW_LINE: string = '晚风穿过长街，她停下脚步，轻声说：“我们回家吧。”';

@Entry
@Component
struct MimoVoiceSamplesPage {
  @StorageProp('appDarkMode') dark: boolean = false;
  @StorageProp('themeRevision') themeRevision: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @State screen: string = 'list';
  @State samples: MimoVoiceSample[] = [];
  @State users: Map<string, number> = new Map<string, number>();
  @State description: string = '';
  @State line: string = '';
  @State lineEdited: boolean = false;
  @State candidates: DesignCandidate[] = [];
  @State picked: number = -1;
  @State playing: string = '';
  @State name: string = '';
  @State busy: boolean = false;
  @State roleName: string = '';
  private renameId: string = '';
  private params: MimoVoiceSamplesParams = new MimoVoiceSamplesParams();
  private candidateKey: number = 0;
  private client: MimoClient = new MimoClient();
  private player: TtsPcmAudioPlayer = new TtsPcmAudioPlayer();
  private preview: MimoPreviewSession = new MimoPreviewSession();
  private serial: number = 0;

  aboutToAppear(): void {
    const raw = router.getParams() as MimoVoiceSamplesParams;
    this.params.pick = raw?.pick === true;
    this.params.book = raw?.book || '';
    this.params.roleId = raw?.roleId || '';
    this.refresh();
    if (raw?.screen === 'design') this.openDesign();
  }
  onPageShow(): void { syncSystemBars(getContext(this), this.dark, ThemeRuntime.pageColor(this.dark)); }
  onPageHide(): void { this.stopAudio(); }
  aboutToDisappear(): void { this.stopAudio(); this.client.stop(); this.player.release(); this.preview.release(); }
  onBackPress(): boolean { this.back(); return true; }

  private refresh(): void {
    try {
      const library = MimoStore.library();
      this.samples = library.samples.slice().reverse();
      const users = new Map<string, number>();
      for (const sample of library.samples) users.set(sample.id, MimoStore.sampleUsers(sample.id));
      this.users = users;
    } catch (error) { HdsFeedback.showToast((error as Error).message); }
  }
  /** 从别的页面直接进设计页的，返回就回那个页面。 */
  private launchedForDesign(): boolean { return this.params.pick || !!this.params.roleId; }
  private async back(): Promise<void> {
    this.stopAudio();
    if (this.screen === 'design' && this.candidates.some((c: DesignCandidate): boolean => c.state === 'ready')) {
      if (!await this.confirm('放弃这几条候选？', '没保存的候选不会留下，重新生成会再产生用量。', '放弃')) return;
    }
    if (this.screen !== 'list' && !this.launchedForDesign()) {
      this.client.stop(); this.screen = 'list'; this.refresh(); return;
    }
    this.client.stop();
    router.back();
  }
  private async confirm(title: string, message: string, action: string, danger: boolean = false): Promise<boolean> {
    try {
      const answer = await ThemedDialog.showDialog(this.getUIContext(), { title, message,
        buttons: [{ text: '取消', color: ThemeRuntime.subTextColor(this.dark) },
          { text: action, color: danger ? ThemeRuntime.dangerColor(this.dark) : ThemeRuntime.accentColor(this.dark) }] });
      return answer.index === 1;
    } catch (_) { return false; }
  }
  private stopAudio(): void { this.serial++; this.player.stop(); this.preview.stop(); this.playing = ''; }

  // ---------- 设计 ----------
  private openDesign(): void {
    this.candidates = []; this.picked = -1; this.lineEdited = false; this.name = ''; this.description = '';
    if (this.params.roleId) {
      try {
        const role = MimoStore.cast(this.params.book).roles.find((r: MimoRole): boolean => r.id === this.params.roleId);
        if (role) {
          this.roleName = role.name; this.description = MimoVoicePolicy.roleDescription(role);
          this.name = role.name.slice(0, 30);
        }
      } catch (error) { HdsFeedback.showToast((error as Error).message); }
    }
    this.line = MimoVoicePolicy.designLine(this.description);
    this.screen = 'design';
  }
  private setDescription(text: string): void {
    this.description = text;
    if (!this.lineEdited) this.line = MimoVoicePolicy.designLine(text);
  }
  private addChip(index: number): void {
    const phrase = CHIP_PHRASES[index];
    if (this.description.includes(phrase)) return;
    const base = this.description.trim().replace(/[。.]$/, '');
    this.setDescription(base ? base + '，' + phrase + '。' : phrase + '。');
  }
  private async generate(): Promise<void> {
    const description = this.description.trim();
    if (description.length < 4) { HdsFeedback.showToast('先写几句这个人的嗓音：年龄、性别、质感、语气'); return; }
    if (!this.line.trim() || this.line.length > 200) { HdsFeedback.showToast('试音台词写 1～200 字'); return; }
    this.stopAudio(); this.client.stop();
    let key = '';
    try { key = await MimoStore.key(); } catch (_) {}
    if (!key) { HdsFeedback.showToast('请先配置 MiMo API Key'); return; }
    try { await ReaderTtsFloatingSession.stop(); } catch (_) {}
    const batch: DesignCandidate[] = [];
    for (let i = 0; i < CANDIDATE_COUNT; i++) {
      const candidate = new DesignCandidate(); candidate.key = ++this.candidateKey; batch.push(candidate);
    }
    this.candidates = batch; this.picked = -1;
    const line = this.line.trim();
    // 一次并发几条：同一段描述每条编出来的人可能不一样，挑一条存下。
    await Promise.all(batch.map(async (candidate: DesignCandidate): Promise<void> => {
      try {
        const pcm = await this.client.design(key, description, line);
        this.updateCandidate(candidate.key, 'ready', pcm, '');
      } catch (error) {
        this.updateCandidate(candidate.key, 'error', new Uint8Array(0), (error as Error).message);
      }
    }));
    if (this.picked < 0) {
      const first = this.candidates.findIndex((c: DesignCandidate): boolean => c.state === 'ready');
      if (first >= 0) this.picked = first;
      else if (this.candidates.length) HdsFeedback.showToast(this.candidates[0].error || '没有生成成功，请重试');
    }
  }
  private updateCandidate(key: number, state: string, pcm: Uint8Array, error: string): void {
    const index = this.candidates.findIndex((c: DesignCandidate): boolean => c.key === key);
    if (index < 0) return;
    const next = new DesignCandidate(); next.key = key; next.state = state; next.pcm = pcm; next.error = error;
    next.peaks = state === 'ready' ? MimoVoiceSamplesPage.peaks(pcm, 40) : [];
    const list = this.candidates.slice(); list[index] = next; this.candidates = list;
  }
  /** 波形：把 PCM 分成若干格，每格取峰值（0～1）。 */
  private static peaks(pcm: Uint8Array, count: number): number[] {
    const samples = Math.floor(pcm.length / 2);
    const view = new DataView(pcm.buffer, pcm.byteOffset, samples * 2);
    const result: number[] = [];
    let max = 1;
    for (let b = 0; b < count; b++) {
      const from = Math.floor(b * samples / count), to = Math.floor((b + 1) * samples / count);
      let peak = 0;
      for (let i = from; i < to; i += 8) peak = Math.max(peak, Math.abs(view.getInt16(i * 2, true)));
      result.push(peak); max = Math.max(max, peak);
    }
    return result.map((v: number): number => Math.max(0.08, v / max));
  }
  private async playCandidate(index: number): Promise<void> {
    const candidate = this.candidates[index];
    if (!candidate || candidate.state !== 'ready') return;
    const id = 'c' + candidate.key;
    if (this.playing === id) { this.stopAudio(); return; }
    this.stopAudio();
    const serial = this.serial;
    this.playing = id; this.picked = index;
    try {
      await this.player.play(candidate.pcm.buffer.slice(candidate.pcm.byteOffset, candidate.pcm.byteOffset + candidate.pcm.byteLength), 24000);
    } catch (error) { if (serial === this.serial) HdsFeedback.showToast((error as Error).message); }
    finally { if (serial === this.serial) { this.playing = ''; this.player.stop(); } }
  }
  private async savePicked(): Promise<void> {
    const candidate = this.candidates[this.picked];
    if (!candidate || candidate.state !== 'ready') { HdsFeedback.showToast('先点一条候选'); return; }
    const name = this.name.trim() || this.description.trim().replace(/[，,。.].*$/, '').slice(0, 12);
    this.stopAudio();
    try {
      const sample = MimoStore.addSample(name, 'design', this.description.trim(), (id: string): MimoVoiceSampleFile => {
        const file = new MimoVoiceSampleFile(); file.seconds = MimoVoiceSamples.saveDesign(id, candidate.pcm); return file;
      });
      const voice = MimoVoicePolicy.cloneVoice(sample.id);
      if (this.params.roleId) { this.bindRole(voice, sample.name); return; }
      if (this.params.pick) {
        AppStorage.setOrCreate('mimoDesignedVoice', voice);
        HdsFeedback.showToast('已保存“' + sample.name + '”'); router.back(); return;
      }
      this.candidates = []; this.screen = 'list'; this.refresh();
      HdsFeedback.showToast('已保存，在提示词的“基础音色”里选用');
    } catch (error) { HdsFeedback.showToast((error as Error).message); }
  }
  /** 为人物设计：建一个用这副嗓音的预设（名字不重复），绑给人物并锁定，回到人物声音页。 */
  private bindRole(voice: string, sampleName: string): void {
    const library = MimoStore.library();
    const base = (this.roleName || sampleName).slice(0, 24) + ' · 专属';
    let title = base;
    for (let i = 2; library.presets.some((p: MimoVoicePreset): boolean => p.name === title); i++) title = base + ' ' + i;
    const cast = MimoStore.cast(this.params.book);
    const role = cast.roles.find((r: MimoRole): boolean => r.id === this.params.roleId);
    if (!role) throw new Error('人物档案不存在');
    const preset = MimoVoicePolicy.preset('user-' + Date.now(), title, voice,
      '按人物身份自然地说对白，语气贴合当下情绪，不用播音腔。', role.age || 'unknown', role.gender || 'unknown');
    preset.revision = 1;
    MimoStore.savePreset(preset);
    MimoVoicePolicy.bind(role, preset); role.locked = true; role.manual = true;
    MimoStore.saveCast(this.params.book, cast);
    AppStorage.setOrCreate('mimoDesignedRole', role.id);
    HdsFeedback.showToast('已绑定给' + role.name + '，从下一段生效');
    router.back();
  }

  // ---------- 导入 ----------
  private async importRecording(): Promise<void> {
    if (this.busy) return;
    let uris: string[] = [];
    try {
      const options = new picker.DocumentSelectOptions();
      options.fileSuffixFilters = ['录音|.mp3,.wav'];
      options.maxSelectNumber = 1;
      uris = await selectDocuments(getContext(this), options);
    } catch (_) { HdsFeedback.showToast('没有打开文件选择'); return; }
    if (!uris || !uris.length) return;
    if (!await this.confirm('只导入有权使用的声音', '请确认这是你本人的声音，或已获得声音主人的授权。样本只存在本机，朗读时随请求发给小米 MiMo。', '确认导入')) return;
    this.busy = true;
    const temp = (AppStorage.get<string>('appCacheDir') || getContext(this).cacheDir) + '/mimo_import_' + Date.now();
    try {
      const source = uris[0].startsWith('/') ? fileUri.getUriFromPath(uris[0]) : uris[0];
      await copyFile(source, fileUri.getUriFromPath(temp));
      const size = fs.statSync(temp).size;
      if (size > MimoVoiceSamples.MAX_BYTES) throw new Error('录音文件超过 6 MB，请截取 30 秒以内的片段');
      const buffer = new ArrayBuffer(size);
      const file = fs.openSync(temp, fs.OpenMode.READ_ONLY);
      try { fs.readSync(file.fd, buffer); } finally { fs.closeSync(file); }
      const bytes = new Uint8Array(buffer);
      const sniff = MimoPolicy.sniffAudio(bytes);
      if (!sniff.mime) throw new Error('只支持 mp3 或 wav 录音');
      if (sniff.seconds > 0 && sniff.seconds < 3) throw new Error('录音太短，至少需要 3 秒，建议 5～30 秒');
      if (sniff.seconds > 60) throw new Error('录音超过 60 秒，请截取 5～30 秒的清晰片段');
      const raw = decodeURIComponent(uris[0].split('/').pop() || '').replace(/\.[^.]+$/, '').trim();
      let name = (raw || '导入的录音').slice(0, 24);
      const names = MimoStore.library().samples.map((s: MimoVoiceSample): string => s.name);
      for (let i = 2; names.includes(name); i++) name = (raw || '导入的录音').slice(0, 24) + ' ' + i;
      MimoStore.addSample(name, 'import', '', (id: string): MimoVoiceSampleFile => {
        MimoVoiceSamples.saveImport(id, bytes, sniff.mime);
        const result = new MimoVoiceSampleFile(); result.mime = sniff.mime; result.seconds = sniff.seconds; return result;
      });
      this.refresh();
      HdsFeedback.showToast('已导入“' + name + '”，可以先试听复刻效果');
    } catch (error) { HdsFeedback.showToast((error as Error).message); }
    finally { try { fs.unlinkSync(temp); } catch (_) {} this.busy = false; }
  }

  // ---------- 嗓音库操作 ----------
  private async openAdd(): Promise<void> {
    try {
      const design: promptAction.Button = { text: '用文字设计', color: ThemeRuntime.primaryTextColor(this.dark) };
      const record: promptAction.Button = { text: '导入一段录音（5～30 秒）', color: ThemeRuntime.primaryTextColor(this.dark) };
      const result: promptAction.ActionMenuSuccessResponse = await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: '添加嗓音', buttons: [design, record] });
      if (result.index === 0) this.openDesign(); else if (result.index === 1) this.importRecording();
    } catch (_) {}
  }
  private async openSampleMenu(sample: MimoVoiceSample): Promise<void> {
    const local = sample.source === 'design';
    const labels: string[] = local ? ['播放样本', '试听复刻效果', '重命名', '删除'] : ['试听复刻效果', '重命名', '删除'];
    const normal = ThemeRuntime.primaryTextColor(this.dark);
    const play: promptAction.Button = { text: '播放样本', color: normal };
    const clone: promptAction.Button = { text: '试听复刻效果', color: normal };
    const rename: promptAction.Button = { text: '重命名', color: normal };
    const remove: promptAction.Button = { text: '删除', color: ThemeRuntime.dangerColor(this.dark) };
    try {
      const result: promptAction.ActionMenuSuccessResponse = await ThemedDialog.showActionMenu(this.getUIContext(), {
        title: sample.name, buttons: local ? [play, clone, rename, remove] : [clone, rename, remove] });
      const action = labels[result.index];
      if (action === '播放样本') this.playSample(sample);
      else if (action === '试听复刻效果') this.tryClone(sample);
      else if (action === '重命名') { this.renameId = sample.id; this.name = sample.name; this.screen = 'rename'; }
      else if (action === '删除') this.remove(sample);
    } catch (_) {}
  }
  private async playSample(sample: MimoVoiceSample): Promise<void> {
    this.stopAudio();
    const serial = this.serial;
    this.playing = sample.id;
    try {
      const pcm = MimoPolicy.wavPcm(MimoVoiceSamples.read(sample.id));
      await this.player.play(pcm.buffer.slice(pcm.byteOffset, pcm.byteOffset + pcm.byteLength), 24000);
    } catch (error) { if (serial === this.serial) HdsFeedback.showToast((error as Error).message); }
    finally { if (serial === this.serial) { this.playing = ''; this.player.stop(); } }
  }
  /** 用这副嗓音按默认讲述读一句，听复刻出来像不像（走音色复刻模型，会产生少量用量）。 */
  private async tryClone(sample: MimoVoiceSample): Promise<void> {
    this.stopAudio();
    const serial = this.serial;
    this.playing = sample.id;
    try {
      await this.preview.play(MimoVoicePolicy.preset('', sample.name, MimoVoicePolicy.cloneVoice(sample.id)), PREVIEW_LINE);
    } catch (error) { if (serial === this.serial) HdsFeedback.showToast((error as Error).message); }
    finally { if (serial === this.serial) this.playing = ''; }
  }
  private async remove(sample: MimoVoiceSample): Promise<void> {
    if (!await this.confirm('删除“' + sample.name + '”？', '样本录音会一起删除，无法恢复。', '删除', true)) return;
    try { MimoStore.deleteSample(sample.id); this.refresh(); }
    catch (error) { HdsFeedback.showToast((error as Error).message); }
  }
  private saveRename(): void {
    try { MimoStore.renameSample(this.renameId, this.name); this.screen = 'list'; this.refresh(); }
    catch (error) { HdsFeedback.showToast((error as Error).message); }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      PageScaffold({ title: this.screen === 'design' ? (this.roleName ? '为“' + this.roleName + '”设计嗓音' : '设计嗓音') :
        this.screen === 'rename' ? '重命名嗓音' : '我的嗓音',
        onBack: () => { this.back(); }, actions: () => { this.actions(); }, content: () => { this.content(); } })
      if (this.screen === 'list') {
        Stack() {
          ImmersiveMaterialSurface({ surfaceWidth: 52, surfaceHeight: 52, darkMode: this.dark,
            fallbackColor: ThemeRuntime.cardColor(this.dark), glowColor: `#40${ThemeRuntime.accentColor(this.dark).substring(1)}` }) {
            SymbolGlyph($r('sys.symbol.plus')).fontSize(25).fontColor([ThemeRuntime.accentColor(this.dark)])
          }
        }
        .width(52).height(52)
        .margin({ right: AppSpacing.XXL, bottom: this.navBarHeight + 22 })
        .accessibilityText('添加嗓音').accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick(() => { this.openAdd(); })
      }
    }.width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
  @Builder
  actions() {
    if (this.screen === 'rename') {
      ImmersiveHeaderAction({ label: '保存', tint: ThemeRuntime.accentColor(this.dark), onTap: () => this.saveRename() })
        .margin({ right: AppSpacing.XL })
    }
  }
  @Builder
  hint(text: string) {
    Text(text).fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
  }
  @Builder
  content() {
    Column({ space: AppSpacing.MD }) {
      if (this.screen === 'list') { this.listView() }
      else if (this.screen === 'design') { this.designView() }
      else { this.renameView() }
    }.width('100%').constraintSize({ maxWidth: 760 })
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG })
  }
  @Builder
  listView() {
    this.hint('设计或导入的嗓音会出现在提示词的“基础音色”里，和白桦、冰糖一样选用；提示词照常管语气。点按可试听、改名或删除。')
    if (this.samples.length === 0) {
      Column({ space: AppSpacing.MD }) {
        SymbolGlyph($r('sys.symbol.waveform')).fontSize(40).fontColor([ThemeRuntime.subTextColor(this.dark)])
        Text('还没有自己的嗓音').fontSize(AppFontSize.BODY_LARGE).fontColor(ThemeRuntime.primaryTextColor(this.dark))
        Text('写一段描述，比如“三十多岁的男性讲书人，嗓音温厚低沉”，挑一条喜欢的存下来。')
          .fontSize(AppFontSize.BODY).fontColor(ThemeRuntime.subTextColor(this.dark)).textAlign(TextAlign.Center)
        Button('用文字设计').height(40).fontSize(AppFontSize.BODY).backgroundColor(ThemeRuntime.buttonColor(this.dark))
          .fontColor(ThemeRuntime.onAccentColor(ThemeRuntime.buttonColor(this.dark))).onClick(() => this.openDesign())
      }.width('100%').padding({ top: 56, bottom: 24 })
    } else {
      Column() {
        ForEach(this.samples, (sample: MimoVoiceSample, index: number) => {
          this.sampleRow(sample, index > 0)
        }, (sample: MimoVoiceSample): string => sample.id + sample.name + (this.users.get(sample.id) || 0) + this.playing)
      }.width('100%').backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())
    }
    Row().height(this.navBarHeight + 88)
  }
  @Builder
  sampleRow(sample: MimoVoiceSample, divider: boolean) {
    Column() {
      if (divider) { Divider().strokeWidth(0.5).color(ThemeRuntime.dividerColor(this.dark)).margin({ left: 72 }) }
      Row({ space: AppSpacing.MD }) {
        Stack() {
          SymbolGlyph(this.playing === sample.id ? $r('sys.symbol.stop_circle') : $r('sys.symbol.waveform'))
            .fontSize(22).fontColor([ThemeRuntime.accentColor(this.dark)])
        }.width(44).height(44).borderRadius(22).backgroundColor(ThemeRuntime.accentSurfaceColor(this.dark))
        Column({ space: 3 }) {
          Text(sample.name).fontSize(AppFontSize.BODY_LARGE).fontWeight(FontWeight.Bold)
            .fontColor(ThemeRuntime.primaryTextColor(this.dark)).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text((sample.source === 'design' ? '文字设计' : '导入录音') + (sample.seconds > 0 ? ' · ' + sample.seconds + ' 秒' : '') +
            ' · ' + ((this.users.get(sample.id) || 0) > 0 ? (this.users.get(sample.id) || 0) + ' 个预设使用' : '未使用'))
            .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).maxLines(1)
          if (sample.description) {
            Text(sample.description).fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%').padding({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD, bottom: AppSpacing.MD })
    }
    .onClick(() => { if (this.playing === sample.id) this.stopAudio(); else this.openSampleMenu(sample); })
  }
  @Builder
  designView() {
    Column({ space: AppSpacing.SM }) {
      Text('这个人的嗓音').fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
      TextArea({ text: this.description, placeholder: '年龄性别、音色质感、语气、语速，1～4 句。例：三十多岁的男性讲书人，嗓音温厚低沉、略带沙哑，说话不紧不慢。' })
        .height(116).maxLength(300).fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark)).backgroundColor(ThemeRuntime.inputColor(this.dark))
        .onChange((text: string) => { if (text !== this.description) this.setDescription(text); })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(DESIGN_CHIPS, (chip: string, index: number) => {
          Text(chip).fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(13)
            .backgroundColor(ThemeRuntime.softFillColor(this.dark)).margin({ right: 6, bottom: 6 })
            .onClick(() => this.addChip(index))
        }, (chip: string): string => chip)
      }.width('100%')
      Text('试音台词（按描述自动选，可改）').fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
      TextArea({ text: this.line }).height(72).maxLength(200).fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.primaryTextColor(this.dark)).backgroundColor(ThemeRuntime.inputColor(this.dark))
        .onChange((text: string) => { if (text !== this.line) { this.line = text; this.lineEdited = true; } })
    }.width('100%').padding(AppSpacing.LG).backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    Column({ space: AppSpacing.SM }) {
      Text(this.candidates.length ? '候选 · 点按试听，选一条保存' : '一次出 3 条候选，同一段描述每条的人可能不一样')
        .fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
      ForEach(this.candidates, (candidate: DesignCandidate, index: number) => {
        this.candidateRow(candidate, index)
      }, (candidate: DesignCandidate, index: number): string =>
        candidate.key + candidate.state + (this.picked === index ? 'p' : '') + (this.playing === 'c' + candidate.key ? 'n' : ''))
      Row({ space: AppSpacing.MD }) {
        Button(this.candidates.length ? '再出 3 条' : '生成 3 条候选').layoutWeight(1).height(42).fontSize(AppFontSize.BODY)
          .enabled(!this.candidates.some((c: DesignCandidate): boolean => c.state === 'loading'))
          .backgroundColor(this.candidates.length ? ThemeRuntime.softFillColor(this.dark) : ThemeRuntime.buttonColor(this.dark))
          .fontColor(this.candidates.length ? ThemeRuntime.primaryTextColor(this.dark) :
            ThemeRuntime.onAccentColor(ThemeRuntime.buttonColor(this.dark)))
          .onClick(() => { this.generate(); })
        if (this.candidates.length) {
          Button(this.params.roleId ? '绑定给' + this.roleName : '保存所选').layoutWeight(1.3).height(42).fontSize(AppFontSize.BODY)
            .enabled(this.picked >= 0 && this.candidates[this.picked]?.state === 'ready')
            .backgroundColor(ThemeRuntime.buttonColor(this.dark))
            .fontColor(ThemeRuntime.onAccentColor(ThemeRuntime.buttonColor(this.dark)))
            .onClick(() => { this.savePicked(); })
        }
      }.width('100%').margin({ top: AppSpacing.XS })
    }.width('100%').padding(AppSpacing.LG).backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())

    if (this.candidates.length) {
      Column({ space: AppSpacing.SM }) {
        Text('嗓音名称').fontSize(AppFontSize.CAPTION).fontColor(ThemeRuntime.subTextColor(this.dark)).width('100%')
        TextInput({ text: this.name, placeholder: '不填按描述取名' }).maxLength(30)
          .backgroundColor(ThemeRuntime.inputColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
          .onChange((text: string) => { this.name = text; })
      }.width('100%').padding(AppSpacing.LG).backgroundColor(ThemeRuntime.cardColor(this.dark)).borderRadius(ThemeRuntime.cardRadius())
    }
    this.hint('每条候选约几秒，会产生少量 MiMo 用量。保存时取所选候选的前 12 秒当样本，朗读时用音色复刻模型按样本说话。')
  }
  @Builder
  candidateRow(candidate: DesignCandidate, index: number) {
    Row({ space: AppSpacing.MD }) {
      Stack() {
        if (candidate.state === 'loading') {
          LoadingProgress().width(22).height(22).color('#FFFFFF')
        } else {
          SymbolGlyph(candidate.state === 'error' ? $r('sys.symbol.exclamationmark') :
            this.playing === 'c' + candidate.key ? $r('sys.symbol.pause') : $r('sys.symbol.play_fill'))
            .fontSize(14).fontColor(['#FFFFFF'])
        }
      }.width(34).height(34).borderRadius(17)
      .backgroundColor(candidate.state === 'error' ? ThemeRuntime.subTextColor(this.dark) : CANDIDATE_COLORS[index % CANDIDATE_COLORS.length])
      if (candidate.state === 'ready') {
        Row({ space: 2 }) {
          ForEach(candidate.peaks, (peak: number, i: number) => {
            Column().width(2.4).height(Math.max(3, Math.round(26 * peak))).borderRadius(1.2)
              .backgroundColor(CANDIDATE_COLORS[index % CANDIDATE_COLORS.length])
              .opacity(this.picked === index ? 1 : 0.45)
          }, (_peak: number, i: number): string => candidate.key + '-' + i)
        }.layoutWeight(1).height(28).alignItems(VerticalAlign.Center).clip(true)
      } else {
        Text(candidate.state === 'loading' ? '正在生成…' : candidate.error).fontSize(AppFontSize.CAPTION)
          .fontColor(ThemeRuntime.subTextColor(this.dark)).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      Text(this.picked === index && candidate.state === 'ready' ? '已选' : '候选 ' + (index + 1))
        .fontSize(AppFontSize.CAPTION).fontWeight(this.picked === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.picked === index && candidate.state === 'ready' ? ThemeRuntime.accentColor(this.dark) : ThemeRuntime.subTextColor(this.dark))
    }
    .width('100%').padding({ left: 12, right: 12, top: 10, bottom: 10 }).borderRadius(14)
    .backgroundColor(this.picked === index && candidate.state === 'ready' ? ThemeRuntime.accentSurfaceColor(this.dark) :
      ThemeRuntime.softFillColor(this.dark))
    .border({ width: 1, color: this.picked === index && candidate.state === 'ready' ? ThemeRuntime.accentColor(this.dark) : Color.Transparent })
    .onClick(() => { this.playCandidate(index); })
  }
  @Builder
  renameView() {
    TextInput({ text: this.name, placeholder: '嗓音名称' }).maxLength(30)
      .backgroundColor(ThemeRuntime.inputColor(this.dark)).fontColor(ThemeRuntime.primaryTextColor(this.dark))
      .onChange((text: string) => { this.name = text; })
    this.hint('改名后，用这副嗓音的预设会显示新名字。')
  }
}
