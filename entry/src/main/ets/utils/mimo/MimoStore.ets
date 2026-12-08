import asset from '@ohos.security.asset';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import fs from '@ohos.file.fs';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { MimoPolicy, MimoRole, MIMO_VOICES } from '../../core/mimo/MimoPolicy';
import { MimoVoiceLibrary, MimoVoiceScheme, MimoVoicePreset, MimoVoicePolicy, MimoVoiceChange, MimoVoiceChoice,
  MimoVoiceSample } from '../../core/mimo/MimoVoicePolicy';
import { MimoVoiceSamples } from './MimoVoiceSamples';

/** 写好的样本文件：格式与秒数（mp3 不解析，记 0）。 */
export class MimoVoiceSampleFile { mime: string = 'audio/wav'; seconds: number = 0; }

export class MimoSettings {
  /** MiMo is the voice in use right now; picking another voice in a voice list turns only this off. */
  enabled: boolean = false;
  /**
   * The “使用 MiMo 朗读” switch: MiMo stays in the voice lists (so it can be picked again) until the user
   * turns it off there. Settings saved before this field existed read as on, which brings MiMo back for
   * users whose switch was flipped off by picking another voice.
   */
  listed: boolean = false;
  multi: boolean = false;
  analysisAvailable: boolean = false;
  voice: string = '白桦';
  namespace: string = '';
}
export class MimoCorrection {
  key: string = '';
  roleId: string = 'narrator';
}
export class MimoBookCast {
  roles: MimoRole[] = [new MimoRole()];
  corrections: MimoCorrection[] = [];
  emotion: string = '自然';
  revision: number = 0;
  /** Book URL and title, so the cast list can show which books were read with MiMo. */
  book: string = '';
  bookName: string = '';
  updatedAt: number = 0;
  /** Empty means inherit the global scheme; existing character snapshots remain untouched. */
  schemeId: string = '';
  assignmentEnabled?: boolean;
  /** Multi-voice scheme (offline/custom voices) for this book; empty follows the scheme in use. */
  castSchemeId?: string;
  /** When this cast was first saved. Cached role analysis belongs to one cast; clearing the cast starts over. */
  epoch?: number;
  /** 正文里人名上色（只对这本书）；人名样式是一条强调规则的 JSON，颜色按人物（role）或统一（one）。 */
  nameStyleOn?: boolean;
  nameRule?: string;
  nameColorMode?: string;
}
export class MimoCastSummary {
  /** Empty for casts saved before the book was recorded; see linkLegacyCasts. */
  book: string = '';
  bookName: string = '';
  updatedAt: number = 0;
  /** Characters besides the narrator. */
  characters: number = 0;
  file: string = '';
}

/** The secret never enters AppStorage, preferences, backup files, or logs. */
export class MimoStore {
  private static readonly ALIAS: string = 'legado.mimo.api-key.v1';
  private static settings: MimoSettings = new MimoSettings();
  private static loaded: boolean = false;
  static credentialRevision: number = 0;
  /** A key is saved on this device, even while MiMo is switched off; lets the reader offer MiMo as a voice. */
  private static configured: boolean = false;
  static onCredentialsChanged: (() => void)[] = [];
  static voiceRevision: number = 0;
  private static choicesCache: MimoVoiceChoice[] | null = null;
  private static choicesAnalysis: boolean = false;
  private static choicesVoice: string = '';
  private static choicesLibrary: MimoVoiceLibrary | null = null;
  private static bookChoices: MimoVoiceChoice[] = [];
  private static bookChoicesId: string = '';
  private static bookChoicesRevision: number = -1;

  static voiceChoices(book: string = ''): MimoVoiceChoice[] {
    const analysis = MimoStore.load().analysisAvailable;
    const voice = MimoStore.load().voice;
    if (!MimoStore.choicesCache || analysis !== MimoStore.choicesAnalysis || voice !== MimoStore.choicesVoice) {
      MimoStore.choicesLibrary = MimoStore.library();
      MimoStore.choicesCache = MimoVoicePolicy.choices(MimoStore.choicesLibrary, analysis);
      MimoStore.choicesAnalysis = analysis; MimoStore.choicesVoice = voice; MimoStore.bookChoicesRevision = -1;
    }
    if (book && !MimoStore.load().multi) {
      if (MimoStore.bookChoicesId !== book || MimoStore.bookChoicesRevision !== MimoStore.voiceRevision) {
        const narrator = MimoStore.cast(book).roles.find((r: MimoRole): boolean => r.id === 'narrator');
        MimoStore.bookChoices = narrator?.manual ? MimoVoicePolicy.choices(MimoStore.choicesLibrary || MimoStore.library(),
          analysis, MimoVoicePolicy.rolePreset(narrator), 'mimo_book_current') : MimoStore.choicesCache;
        MimoStore.bookChoicesId = book; MimoStore.bookChoicesRevision = MimoStore.voiceRevision;
      }
      return MimoStore.bookChoices;
    }
    return MimoStore.choicesCache;
  }
  static selectedVoiceKey(book: string = ''): string {
    if (MimoStore.load().multi) return 'mimo_multi';
    try { return MimoStore.voiceChoices(book).find((c: MimoVoiceChoice): boolean => c.current)?.key || 'mimo_current'; }
    catch (_) { return 'mimo_current'; }
  }
  static selectedVoiceTitle(book: string = ''): string {
    try {
      return MimoStore.voiceChoices(book).find((c: MimoVoiceChoice): boolean => c.key === MimoStore.selectedVoiceKey(book))?.label ||
        'MiMo · ' + MimoStore.load().voice;
    } catch (_) { return 'MiMo · ' + MimoStore.load().voice; }
  }
  static selectVoice(choice: MimoVoiceChoice, book: string = ''): boolean {
    if (!MimoStore.isConfigured() || (choice.multi && !MimoStore.load().analysisAvailable)) return false;
    if (choice.presetId) {
      const library = MimoStore.library();
      const preset = library.presets.find((p: MimoVoicePreset): boolean => p.id === choice.presetId);
      if (!preset) throw new Error('音色预设已移除，请重新选择');
      library.defaultPreset = MimoVoicePolicy.clone(preset);
      MimoStore.saveLibrary(library);
    }
    if (!choice.multi && book) {
      const cast = MimoStore.cast(book);
      const narrator = cast.roles.find((role: MimoRole): boolean => role.id === 'narrator');
      if (narrator) {
        if (choice.key !== 'mimo_book_current') MimoVoicePolicy.bind(narrator, MimoStore.library().defaultPreset);
        narrator.manual = true;
        MimoStore.saveCast(book, cast);
      }
    }
    MimoStore.load().multi = choice.multi;
    MimoStore.load().listed = true;
    MimoStore.setEnabled(true);
    return true;
  }

  static library(): MimoVoiceLibrary {
    const path = MimoStore.root() + '/voices.json';
    if (!fs.accessSync(path)) return MimoVoicePolicy.defaults(MimoStore.load().voice);
    try {
      return MimoVoicePolicy.normalize(JSON.parse(fs.readTextSync(path)) as MimoVoiceLibrary, MimoStore.load().voice);
    } catch (_) { throw new Error('音色库读取失败，原文件已保留，请检查存储后重试'); }
  }
  static saveLibrary(library: MimoVoiceLibrary): void {
    const valid = MimoVoicePolicy.normalize(library, MimoStore.load().voice);
    valid.revision++;
    MimoStore.write(MimoStore.root() + '/voices.json', JSON.stringify(valid));
    MimoStore.choicesCache = null;
    // settings.voice 只记预置音色（首次配置时选的那个）；默认声音用自己的嗓音时保留原值。
    if (MIMO_VOICES.includes(valid.defaultPreset.voice)) MimoStore.load().voice = valid.defaultPreset.voice;
    MimoStore.saveSettings();
  }
  /** Reload only non-secret voice data after a settings backup is restored. */
  static reloadVoices(): void {
    MimoStore.choicesCache = null; MimoStore.bookChoicesRevision = -1;
    MimoVoiceSamples.reset();
    const voice = MimoStore.library().defaultPreset.voice;
    if (MIMO_VOICES.includes(voice)) MimoStore.load().voice = voice;
    MimoStore.saveSettings();
  }
  /** 保存一个自己的嗓音：先写样本文件，再登记进音色库；登记失败时删掉刚写的文件。 */
  static addSample(name: string, source: string, description: string, write: (id: string) => MimoVoiceSampleFile): MimoVoiceSample {
    const library = MimoStore.library();
    const title = name.trim();
    if (!title || title.length > 30) throw new Error('请给嗓音起一个 30 字以内的名字');
    if (library.samples.some((s: MimoVoiceSample): boolean => s.name === title)) throw new Error('已有同名嗓音，请换个名字');
    if (library.samples.length >= 200) throw new Error('最多保存 200 个嗓音');
    const sample = new MimoVoiceSample();
    sample.id = MimoVoiceSamples.newId(); sample.name = title; sample.source = source;
    sample.description = description.slice(0, 600); sample.createdAt = Date.now();
    const file = write(sample.id);
    sample.mime = file.mime; sample.seconds = file.seconds;
    try { library.samples.push(sample); MimoStore.saveLibrary(library); }
    catch (error) { MimoVoiceSamples.remove(sample.id); throw error as Error; }
    return sample;
  }
  static renameSample(id: string, name: string): void {
    const library = MimoStore.library();
    const title = name.trim();
    if (!title || title.length > 30) throw new Error('请给嗓音起一个 30 字以内的名字');
    if (library.samples.some((s: MimoVoiceSample): boolean => s.id !== id && s.name === title)) throw new Error('已有同名嗓音，请换个名字');
    const sample = library.samples.find((s: MimoVoiceSample): boolean => s.id === id);
    if (!sample) throw new Error('嗓音已删除');
    sample.name = title; MimoStore.saveLibrary(library);
  }
  /** 被预设、默认声音或人物用着的嗓音不能删，和删除预设同样的规矩。 */
  static sampleUsers(id: string): number {
    const library = MimoStore.library(), voice = MimoVoicePolicy.cloneVoice(id);
    let count = library.presets.filter((p: MimoVoicePreset): boolean => p.voice === voice).length;
    if (library.defaultPreset.voice === voice) count++;
    return count;
  }
  static deleteSample(id: string): void {
    const library = MimoStore.library(), voice = MimoVoicePolicy.cloneVoice(id);
    if (library.presets.some((p: MimoVoicePreset): boolean => p.voice === voice) || library.defaultPreset.voice === voice) {
      throw new Error('嗓音正在被提示词预设或默认声音使用，请先换掉');
    }
    for (const summary of MimoStore.castSummaries()) {
      if (!summary.book) throw new Error('存在未关联书籍的人物档案，请先打开人物档案列表后重试');
      if (MimoStore.cast(summary.book).roles.some((r: MimoRole): boolean => r.voice === voice || r.preset?.voice === voice)) {
        throw new Error('嗓音正在被人物使用，请先更换人物声音');
      }
    }
    library.samples = library.samples.filter((s: MimoVoiceSample): boolean => s.id !== id);
    MimoStore.saveLibrary(library);
    MimoVoiceSamples.remove(id);
  }
  static savePreset(preset: MimoVoicePreset): void {
    if (!MimoVoicePolicy.validPreset(preset) || !preset.id) throw new Error('请填写有效的预设名称与提示词');
    const library = MimoStore.library();
    if (library.presets.some((p: MimoVoicePreset): boolean => p.id !== preset.id && p.name === preset.name.trim())) {
      throw new Error('已有同名预设，请修改名称');
    }
    const index = library.presets.findIndex((p: MimoVoicePreset): boolean => p.id === preset.id);
    const saved = MimoVoicePolicy.clone(preset); saved.name = saved.name.trim();
    if (index >= 0) { saved.revision = library.presets[index].revision + 1; library.presets[index] = saved; }
    else { if (library.presets.length >= 500) throw new Error('音色库最多保存 500 个预设'); library.presets.push(saved); }
    // 改了提示词就要听得出来：默认声音和各书里绑着这个预设的人物（含锁定的）一起换成新版本。
    // 锁定只表示“重新分配时别换掉这个预设”，不表示冻结预设内容。
    if (index >= 0 && library.defaultPreset.id === saved.id) library.defaultPreset = MimoVoicePolicy.clone(saved);
    MimoStore.saveLibrary(library);
    if (index < 0) return;
    for (const summary of MimoStore.castSummaries()) {
      if (!summary.book) continue;
      const cast = MimoStore.cast(summary.book);
      const bound = cast.roles.filter((r: MimoRole): boolean => r.preset?.id === saved.id);
      if (!bound.length) continue;
      for (const role of bound) MimoVoicePolicy.bind(role, saved);
      MimoStore.saveCast(summary.book, cast);
    }
  }
  static deletePreset(id: string): void {
    const library = MimoStore.library();
    if (library.defaultPreset.id === id || library.schemes.some((s: MimoVoiceScheme): boolean => s.presetIds.includes(id))) {
      throw new Error('预设正在被默认声音或方案使用，请先更换引用');
    }
    for (const summary of MimoStore.castSummaries()) {
      if (!summary.book) throw new Error('存在未关联书籍的人物档案，请先打开人物档案列表后重试');
      if (MimoStore.cast(summary.book).roles.some((r: MimoRole): boolean => r.preset?.id === id)) {
        throw new Error('预设正在被人物使用，请先更换人物声音');
      }
    }
    library.presets = library.presets.filter((p: MimoVoicePreset): boolean => p.id !== id);
    MimoStore.saveLibrary(library);
  }
  static setPresetEnabled(id: string, enabled: boolean): void {
    const library = MimoStore.library();
    if (!library.presets.some((p: MimoVoicePreset): boolean => p.id === id)) throw new Error('音色预设已移除');
    library.disabledPresetIds = library.disabledPresetIds.filter((item: string): boolean => item !== id);
    if (!enabled) library.disabledPresetIds.push(id);
    MimoStore.saveLibrary(library);
  }
  static schemeId(cast: MimoBookCast, library: MimoVoiceLibrary): string {
    return cast.schemeId || library.schemeId;
  }

  private static assertSchemeUnused(library: MimoVoiceLibrary, id: string): void {
    if (library.schemeId === id) throw new Error('方案正在作为默认方案使用，请先启用其他方案');
    for (const summary of MimoStore.castSummaries()) {
      if (!summary.book) throw new Error('存在未关联书籍的人物档案，请先打开人物档案列表后重试');
      if (MimoStore.cast(summary.book).schemeId === id) {
        throw new Error('方案正在被书籍使用，请先为该书更换方案或恢复跟随默认方案');
      }
    }
  }
  static deleteScheme(id: string): void {
    const library = MimoStore.library();
    if (!library.schemes.some((scheme: MimoVoiceScheme): boolean => scheme.id === id)) return;
    MimoStore.assertSchemeUnused(library, id);
    library.schemes = library.schemes.filter((scheme: MimoVoiceScheme): boolean => scheme.id !== id);
    MimoStore.saveLibrary(library);
  }
  static setSchemeEnabled(id: string, enabled: boolean): void {
    const library = MimoStore.library();
    if (!library.schemes.some((scheme: MimoVoiceScheme): boolean => scheme.id === id)) throw new Error('音色方案已移除');
    if (!enabled) MimoStore.assertSchemeUnused(library, id);
    library.disabledSchemeIds = library.disabledSchemeIds.filter((item: string): boolean => item !== id);
    if (!enabled) library.disabledSchemeIds.push(id);
    MimoStore.saveLibrary(library);
  }
  static assign(role: MimoRole, cast: MimoBookCast, configured?: MimoVoiceLibrary): void {
    const library = configured || MimoStore.library();
    const match = MimoVoicePolicy.match(role, library, MimoStore.schemeId(cast, library),
      cast.assignmentEnabled ?? library.assignmentEnabled);
    MimoVoicePolicy.bind(role, match.preset);
  }
  static changes(book: string): MimoVoiceChange[] {
    const cast = MimoStore.cast(book), library = MimoStore.library();
    return cast.roles.map((role: MimoRole): MimoVoiceChange => {
      const change = new MimoVoiceChange();
      change.roleId = role.id; change.roleName = role.name; change.before = MimoVoicePolicy.rolePreset(role).name;
      change.skip = role.id === 'narrator' || role.locked || role.manual === true;
      const matched = MimoVoicePolicy.match(role, library, MimoStore.schemeId(cast, library),
        cast.assignmentEnabled ?? library.assignmentEnabled);
      change.preset = change.skip ? MimoVoicePolicy.rolePreset(role) : matched.preset;
      change.reason = change.skip ? '已锁定或手动指定，保持原声' : matched.reason;
      return change;
    });
  }
  static applyChanges(book: string, changes: MimoVoiceChange[]): void {
    const cast = MimoStore.cast(book);
    for (const change of changes) {
      const role = cast.roles.find((r: MimoRole): boolean => r.id === change.roleId);
      if (role && role.id !== 'narrator' && !role.locked && !role.manual && !change.skip) MimoVoicePolicy.bind(role, change.preset);
    }
    MimoStore.saveCast(book, cast);
  }

  static load(): MimoSettings {
    if (!MimoStore.loaded) {
      const path = MimoStore.root() + '/settings.json';
      try {
        const value = JSON.parse(fs.readTextSync(path)) as MimoSettings;
        MimoStore.settings.enabled = value.enabled === true;
        MimoStore.settings.listed = value.listed !== false;
        MimoStore.settings.multi = value.multi === true;
        MimoStore.settings.analysisAvailable = value.analysisAvailable === true;
        MimoStore.settings.voice = MIMO_VOICES.includes(value.voice) ? value.voice : '白桦';
        MimoStore.settings.namespace = typeof value.namespace === 'string' ? value.namespace : '';
      } catch (_) {}
      MimoStore.loaded = true;
      MimoStore.configured = MimoStore.settings.enabled;
      MimoStore.publish();
      MimoStore.key().then((key: string): void => { MimoStore.setConfigured(key.length > 0); })
        .catch((): void => {});
    }
    return MimoStore.settings;
  }
  static saveSettings(): void {
    MimoStore.write(MimoStore.root() + '/settings.json', JSON.stringify(MimoStore.settings));
    MimoStore.voiceRevision++;
    MimoStore.publish();
  }
  /** Whether MiMo is the current voice. Leaving MiMo for another voice must not touch `listed`. */
  static setEnabled(enabled: boolean): void {
    const wasEnabled = MimoStore.load().enabled;
    MimoStore.load().enabled = enabled;
    if (enabled) MimoStore.settings.listed = true;
    if (wasEnabled && !enabled) MimoStore.invalidateCredentials();
    MimoStore.saveSettings();
  }
  /** The “使用 MiMo 朗读” switch: on lists MiMo and reads with it; off also takes it out of the voice lists. */
  static setListed(listed: boolean): void {
    MimoStore.load().listed = listed;
    MimoStore.setEnabled(listed);
  }
  /** MiMo choices and the “MiMo 朗读设置…” entry appear in voice lists: a key is saved and the switch is on. */
  static listed(): boolean { return MimoStore.isConfigured() && MimoStore.load().listed; }
  /** Records a re-test of the saved key; multi-role reading cannot stay on without working analysis. */
  static setAnalysisAvailable(available: boolean): void {
    const settings = MimoStore.load();
    settings.analysisAvailable = available;
    if (!available) settings.multi = false;
    MimoStore.saveSettings();
  }
  static isConfigured(): boolean { MimoStore.load(); return MimoStore.configured; }
  private static setConfigured(configured: boolean): void {
    if (MimoStore.configured === configured) return;
    MimoStore.configured = configured;
    MimoStore.publish();
  }
  private static publish(): void {
    AppStorage.setOrCreate('mimoConfigured', MimoStore.configured);
    AppStorage.setOrCreate('mimoAnalysisAvailable', MimoStore.settings.analysisAvailable);
    AppStorage.setOrCreate('mimoEnabled', MimoStore.settings.enabled);
    AppStorage.setOrCreate('mimoListed', MimoStore.configured && MimoStore.settings.listed);
    AppStorage.setOrCreate('mimoMulti', MimoStore.settings.multi);
    AppStorage.setOrCreate('mimoVoice', MimoStore.settings.voice);
    AppStorage.setOrCreate('mimoVoicesRevision', MimoStore.voiceRevision);
  }
  private static query(): asset.AssetMap {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(MimoStore.ALIAS));
    return query;
  }
  static async key(): Promise<string> {
    const query = MimoStore.query();
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const rows = await asset.query(query);
      if (rows.length === 0) return '';
      const data = rows[0].get(asset.Tag.SECRET) as Uint8Array;
      return data ? util.TextDecoder.create('utf-8').decodeWithStream(data) : '';
    } catch (error) {
      if ((error as BusinessError).code === asset.ErrorCode.NOT_FOUND) return '';
      throw new Error('无法访问本机安全密钥，请解锁设备后重试');
    }
  }
  static async saveKey(key: string, analysis: boolean, voice: string): Promise<void> {
    const value = key.trim();
    if (!value || value.length > 4096 || /\s/.test(value)) throw new Error('请输入完整的 MiMo API Key');
    const attributes = MimoStore.query();
    attributes.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(value));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    attributes.set(asset.Tag.WRAP_TYPE, asset.WrapType.NEVER);
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    try { await asset.add(attributes); } catch (_) { throw new Error('密钥安全保存失败，未启用 MiMo'); }
    const settings = MimoStore.load();
    settings.enabled = true;
    settings.listed = true;
    settings.multi = analysis;
    settings.analysisAvailable = analysis;
    settings.voice = MIMO_VOICES.includes(voice) ? voice : '白桦';
    const library = MimoStore.library();
    if (!MimoPolicy.cloneId(library.defaultPreset.voice) && library.defaultPreset.voice !== settings.voice) {
      library.defaultPreset = MimoVoicePolicy.preset('', '原声 · ' + settings.voice, settings.voice);
      MimoStore.saveLibrary(library);
    }
    settings.namespace = util.generateRandomUUID();
    MimoStore.configured = true;
    MimoStore.invalidateCredentials();
    MimoStore.saveSettings();
  }
  static async deleteKey(): Promise<void> {
    try { await asset.remove(MimoStore.query()); } catch (error) {
      if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw new Error('删除安全密钥失败，请重试');
    }
    MimoStore.load().enabled = false;
    MimoStore.settings.multi = false;
    MimoStore.settings.analysisAvailable = false;
    MimoStore.configured = false;
    MimoStore.invalidateCredentials();
    MimoStore.saveSettings();
  }
  private static invalidateCredentials(): void {
    MimoStore.credentialRevision++;
    MimoStore.onCredentialsChanged.slice().forEach((stop: () => void): void => stop());
  }
  static root(): string {
    const base = AppStorage.get<string>('appFilesDir');
    if (!base) throw new Error('应用存储尚未就绪');
    const path = base + '/mimo_private';
    if (!fs.accessSync(path)) fs.mkdirSync(path, true);
    return path;
  }
  static hash(value: string): string {
    const md = cryptoFramework.createMd('SHA256');
    md.updateSync({ data: new util.TextEncoder().encodeInto(value) });
    return Array.from(md.digestSync().data).map((b: number): string => b.toString(16).padStart(2, '0')).join('');
  }
  static cast(book: string): MimoBookCast {
    try {
      const path = MimoStore.root() + '/cast_' + MimoStore.hash(book) + '.json';
      const cast = JSON.parse(fs.readTextSync(path)) as MimoBookCast;
      if (Array.isArray(cast.roles) && cast.roles.length > 0 && Array.isArray(cast.corrections)) {
        cast.schemeId = typeof cast.schemeId === 'string' ? cast.schemeId : '';
        cast.assignmentEnabled = typeof cast.assignmentEnabled === 'boolean' ? cast.assignmentEnabled : undefined;
        cast.castSchemeId = typeof cast.castSchemeId === 'string' ? cast.castSchemeId : '';
        // 早先只按 id 认人，几批识别同时在路上时同一个人会建好几份档案：读出来就并掉，并直接写回（不算一次修改）。
        const deduped = MimoPolicy.dedupeRoles(cast.roles, cast.corrections);
        if (deduped) {
          cast.roles = deduped;
          MimoStore.write(path, JSON.stringify(cast));
        }
        return cast;
      }
    } catch (_) {}
    const cast = new MimoBookCast();
    MimoVoicePolicy.bind(cast.roles[0], MimoStore.library().defaultPreset);
    return cast;
  }
  static saveCast(book: string, cast: MimoBookCast, bookName: string = ''): void {
    cast.revision++;
    cast.book = book;
    if (bookName) cast.bookName = bookName;
    cast.updatedAt = Date.now();
    if (!cast.epoch) cast.epoch = cast.updatedAt;
    MimoStore.write(MimoStore.root() + '/cast_' + MimoStore.hash(book) + '.json', JSON.stringify(cast));
    MimoStore.voiceRevision++;
    MimoStore.publish();
  }
  static deleteCast(book: string): void {
    try { fs.unlinkSync(MimoStore.root() + '/cast_' + MimoStore.hash(book) + '.json'); } catch (_) {}
    MimoStore.voiceRevision++; MimoStore.publish();
  }
  /** Every saved cast, newest first. */
  static castSummaries(): MimoCastSummary[] {
    const root = MimoStore.root();
    const summaries: MimoCastSummary[] = [];
    for (const name of fs.listFileSync(root)) {
      if (!/^cast_[a-f0-9]{64}\.json$/.test(name)) continue;
      try {
        const cast = JSON.parse(fs.readTextSync(root + '/' + name)) as MimoBookCast;
        if (!Array.isArray(cast.roles)) continue;
        const summary = new MimoCastSummary();
        summary.book = typeof cast.book === 'string' ? cast.book : '';
        summary.bookName = typeof cast.bookName === 'string' ? cast.bookName : '';
        summary.updatedAt = typeof cast.updatedAt === 'number' ? cast.updatedAt : fs.statSync(root + '/' + name).mtime * 1000;
        summary.characters = cast.roles.filter((role: MimoRole): boolean => role.id !== 'narrator').length;
        summary.file = name;
        summaries.push(summary);
      } catch (_) {}
    }
    return summaries.sort((a: MimoCastSummary, b: MimoCastSummary): number => b.updatedAt - a.updatedAt);
  }
  /**
   * Casts saved before the book was recorded are only named by a hash of the book URL; match them
   * against known books and record the URL so they can be listed and opened.
   */
  static linkLegacyCasts(summaries: MimoCastSummary[], urls: string[], names: string[]): void {
    const pending = summaries.filter((summary: MimoCastSummary): boolean => !summary.book);
    if (pending.length === 0) return;
    for (let index = 0; index < urls.length; index++) {
      const file = 'cast_' + MimoStore.hash(urls[index]) + '.json';
      const summary = pending.find((item: MimoCastSummary): boolean => item.file === file);
      if (!summary) continue;
      try {
        const path = MimoStore.root() + '/' + file;
        const cast = JSON.parse(fs.readTextSync(path)) as MimoBookCast;
        cast.book = urls[index];
        cast.bookName = names[index] || '';
        if (typeof cast.updatedAt !== 'number') cast.updatedAt = summary.updatedAt;
        MimoStore.write(path, JSON.stringify(cast));
        summary.book = cast.book;
        summary.bookName = cast.bookName;
      } catch (_) {}
    }
  }
  static write(path: string, text: string): void {
    const temporary = path + '.tmp';
    const file = fs.openSync(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try { fs.writeSync(file.fd, text); } finally { fs.closeSync(file); }
    fs.renameSync(temporary, path);
  }
}
