import { MIMO_VOICES, MimoPolicy, MimoRole, MimoVoicePreset } from './MimoPolicy';
export { MimoVoicePreset } from './MimoPolicy';

export const MIMO_AGES: string[] = ['unknown', 'child', 'teen', 'adult', 'elder'];
export const MIMO_AGE_LABELS: string[] = ['未知', '儿童', '少年', '成年', '老年'];
export const MIMO_GENDERS: string[] = ['unknown', 'male', 'female'];
export const MIMO_GENDER_LABELS: string[] = ['不限', '男', '女'];

/** 预设没写提示词时用的有声书讲述指令。 */
export const NARRATION_PROMPT: string =
  '有声书主播讲述小说：口吻自然流畅、有画面感，按标点和语义停顿，句尾自然收束；对白处随上下文略微区分人物语气，不用播音腔，不拖长音。';

class BuiltinPreset {
  id: string; name: string; voice: string; prompt: string; age: string; gender: string;
  /** 更早版本的出厂提示词：用户没改过时升级成 prompt。 */
  legacy: string[];
  constructor(id: string, name: string, voice: string, prompt: string, age: string, gender: string, legacy: string[]) {
    this.id = id; this.name = name; this.voice = voice; this.prompt = prompt; this.age = age; this.gender = gender;
    this.legacy = legacy;
  }
}
// 预置音色的嗓音由 voice 决定，文字改不了年龄性别，只写演绎方式（官方风格表里的稚嫩、苍老这类可以微调质感）。
const BUILTIN_PRESETS: BuiltinPreset[] = [
  new BuiltinPreset('narrator', '自然旁白', '白桦', NARRATION_PROMPT, 'unknown', 'unknown', ['']),
  new BuiltinPreset('male', '沉稳男声', '苏打', '沉稳可靠的成年男性角色：语气笃定，节奏从容，重音落在关键词上，句尾干脆收住。',
    'adult', 'male', ['成年男性的沉着表达，咬字清晰，句尾自然收束。']),
  new BuiltinPreset('female', '温柔女声', '茉莉', '温柔亲切的成年女性角色：语气柔和、带一点笑意，节奏舒缓，吐字清楚，不过度用气声。',
    'adult', 'female', ['成年女性的温和表达，亲近自然，避免过度气声。']),
  new BuiltinPreset('bright', '明亮女声', '冰糖', '开朗活泼的年轻女性角色：语调明亮上扬，节奏轻快，情绪外放但不尖叫。',
    'adult', 'female', ['明亮轻快，避免故作幼态和持续高声。']),
  new BuiltinPreset('child', '儿童·清亮', '冰糖', '天真好奇的孩子：声音稚嫩清亮，语调上扬，短句有跳跃感，不尖叫，不模仿婴儿咿呀。',
    'child', 'unknown', ['以儿童角色的语气演绎：清亮、天真、短句自然，避免成熟低沉的腔调，不尖叫，不模仿婴儿咿呀。']),
  new BuiltinPreset('teen', '少年·清爽', '苏打', '阳光爽朗的少年：语气轻快随性，带点少年意气，语速略快，句尾微微上扬。',
    'teen', 'unknown', ['少年角色的清爽表达，轻盈自然，避免成熟厚重腔调。']),
  new BuiltinPreset('elder', '长者·温和', '白桦', '慈祥从容的长者：声音略带苍老，语速偏慢，气息沉稳，语气温和有分量，不夸张颤音。',
    'elder', 'unknown', ['长者角色的温和表达，沉着从容，吐字清晰，避免夸张颤音。'])
];

/** Only these selected presets participate in automatic assignment. */
export class MimoVoiceScheme {
  id: string = '';
  name: string = '';
  presetIds: string[] = [];
}
/**
 * 自己的嗓音：音色设计挑中的一条候选或导入的录音，存成样本文件（mimo_voice_samples/样本 id.wav|.mp3），
 * 朗读时用音色复刻模型按样本说话。预设的 voice 写成 clone:样本 id，提示词照常管语气。
 */
export class MimoVoiceSample {
  id: string = '';
  name: string = '';
  /** design：文字设计；import：导入的录音。 */
  source: string = 'design';
  /** 设计时写的嗓音描述；导入的为空。 */
  description: string = '';
  mime: string = 'audio/wav';
  seconds: number = 0;
  createdAt: number = 0;
}
export class MimoVoiceLibrary {
  presets: MimoVoicePreset[] = [];
  samples: MimoVoiceSample[] = [];
  schemes: MimoVoiceScheme[] = [];
  schemeId: string = 'general';
  assignmentEnabled: boolean = true;
  defaultPreset: MimoVoicePreset = new MimoVoicePreset();
  /** Disabled presets stay in the library but leave selectors and automatic assignment; bindings keep their snapshot. */
  disabledPresetIds: string[] = [];
  /** Disabled schemes are kept for later but cannot be the default or a book's scheme. */
  disabledSchemeIds: string[] = [];
  revision: number = 0;
}
export class MimoVoiceMatch {
  preset: MimoVoicePreset = new MimoVoicePreset();
  reason: string = '';
}
export class MimoVoiceChange {
  roleId: string = '';
  roleName: string = '';
  before: string = '';
  preset: MimoVoicePreset = new MimoVoicePreset();
  skip: boolean = false;
  reason: string = '';
}
export class MimoVoiceChoice {
  key: string = '';
  label: string = '';
  presetId: string = '';
  multi: boolean = false;
  current: boolean = false;
}

export class MimoVoicePolicy {
  /** Manual selectors show the whole library. Schemes only constrain automatic role assignment. */
  static choices(library: MimoVoiceLibrary, analysisAvailable: boolean,
    currentPreset?: MimoVoicePreset, currentKey: string = 'mimo_current'): MimoVoiceChoice[] {
    const choices: MimoVoiceChoice[] = [];
    if (analysisAvailable) {
      const multi = new MimoVoiceChoice(); multi.key = 'mimo_multi'; multi.label = 'MiMo · 自动多角色';
      multi.multi = true; choices.push(multi);
    }
    const selected = MimoVoicePolicy.latest(library, currentPreset || library.defaultPreset);
    // 绑定按预设 id 认：编辑过的预设仍是同一个选项。只有预设已从库里删掉时才单列“已保存版本”。
    const matches = (p: MimoVoicePreset): boolean => selected.id ? p.id === selected.id :
      p.id === selected.id && p.voice === selected.voice && p.prompt === selected.prompt;
    if (!library.presets.some(matches)) {
      const current = new MimoVoiceChoice(); current.key = currentKey;
      current.label = 'MiMo · ' + (currentKey === 'mimo_book_current' ? '本书 · ' : '') + selected.name +
        (selected.id ? '（已保存版本）' : '');
      current.current = true; choices.push(current);
    }
    for (const preset of library.presets) {
      if (!MimoVoicePolicy.presetEnabled(library, preset.id) && !matches(preset)) continue;
      const choice = new MimoVoiceChoice(); choice.key = 'mimo_preset:' + preset.id;
      choice.label = 'MiMo · ' + preset.name; choice.presetId = preset.id; choice.current = matches(preset);
      choices.push(choice);
    }
    return choices;
  }
  static preset(id: string, name: string, voice: string, prompt: string = '',
    age: string = 'unknown', gender: string = 'unknown'): MimoVoicePreset {
    const p = new MimoVoicePreset();
    p.id = id; p.name = name; p.voice = voice; p.prompt = prompt; p.age = age; p.gender = gender;
    return p;
  }
  static clone(p: MimoVoicePreset): MimoVoicePreset {
    return MimoVoicePolicy.presetVersion(p.id, p.name, p.voice, p.prompt, p.age, p.gender, p.revision);
  }
  private static presetVersion(id: string, name: string, voice: string, prompt: string, age: string,
    gender: string, revision: number): MimoVoicePreset {
    const p = MimoVoicePolicy.preset(id, name, voice, prompt, age, gender); p.revision = revision; return p;
  }
  /** 绑定里存的是选定那一刻的副本；库里还有同 id 的预设时以库里的为准，编辑提示词后立即生效。 */
  static latest(library: MimoVoiceLibrary, p: MimoVoicePreset): MimoVoicePreset {
    const found = p.id ? library.presets.find((item: MimoVoicePreset): boolean => item.id === p.id) : undefined;
    return MimoVoicePolicy.clone(found || p);
  }
  static defaults(voice: string): MimoVoiceLibrary {
    const library = new MimoVoiceLibrary();
    library.presets = BUILTIN_PRESETS.map((b: BuiltinPreset): MimoVoicePreset =>
      MimoVoicePolicy.preset(b.id, b.name, b.voice, b.prompt, b.age, b.gender));
    const general = new MimoVoiceScheme(); general.id = 'general'; general.name = '通用配音';
    general.presetIds = ['narrator', 'male', 'female', 'child', 'teen', 'elder'];
    const classic = new MimoVoiceScheme(); classic.id = 'classic'; classic.name = '原声经典';
    classic.presetIds = ['narrator', 'male', 'female', 'bright'];
    library.schemes = [general, classic];
    library.defaultPreset = MimoVoicePolicy.preset('', '原声 · ' + voice, voice);
    return library;
  }
  static validPreset(p: MimoVoicePreset): boolean {
    return !!p && typeof p.id === 'string' && p.id.length <= 80 && typeof p.name === 'string' &&
      p.name.trim().length > 0 && p.name.length <= 30 && MimoVoicePolicy.validVoice(p.voice) &&
      typeof p.prompt === 'string' && p.prompt.length <= 1200 && MIMO_AGES.includes(p.age) &&
      MIMO_GENDERS.includes(p.gender) && Number.isInteger(p.revision) && p.revision > 0;
  }
  /** 预置音色，或格式正确的自己的嗓音（样本是否还在由合成时检查）。 */
  static validVoice(voice: string): boolean {
    return typeof voice === 'string' && (MIMO_VOICES.includes(voice) || !!MimoPolicy.cloneId(voice));
  }
  static cloneVoice(sampleId: string): string { return 'clone:' + sampleId; }
  static validSample(s: MimoVoiceSample): boolean {
    return !!s && typeof s.id === 'string' && /^[A-Za-z0-9_-]{1,40}$/.test(s.id) && typeof s.name === 'string' &&
      s.name.trim().length > 0 && s.name.length <= 30 && (s.source === 'design' || s.source === 'import') &&
      typeof s.description === 'string' && s.description.length <= 600 &&
      (s.mime === 'audio/wav' || s.mime === 'audio/mpeg') && typeof s.seconds === 'number' && s.seconds >= 0 &&
      typeof s.createdAt === 'number';
  }
  static sample(library: MimoVoiceLibrary, voice: string): MimoVoiceSample | undefined {
    const id = MimoPolicy.cloneId(voice);
    return id ? library.samples.find((s: MimoVoiceSample): boolean => s.id === id) : undefined;
  }
  /** 界面上显示的音色名：预置音色原样，自己的嗓音显示样本名。 */
  static voiceLabel(library: MimoVoiceLibrary, voice: string): string {
    if (!MimoPolicy.cloneId(voice)) return voice;
    return MimoVoicePolicy.sample(library, voice)?.name || '已删除的嗓音';
  }
  /** 基础音色下拉：四个预置音色在前，自己的嗓音按保存顺序在后。 */
  static voiceOptions(library: MimoVoiceLibrary): string[] {
    return MIMO_VOICES.concat(library.samples.map((s: MimoVoiceSample): string => MimoVoicePolicy.cloneVoice(s.id)));
  }
  /**
   * 按人物识别的年龄、性别和依据写一段嗓音描述（官方建议 1～4 句：性别年龄、质感、语气、语速），
   * 给“为人物设计嗓音”预填，用户可以改。
   */
  static roleDescription(role: MimoRole): string {
    const male = role.gender === 'male', female = role.gender === 'female';
    const who = role.age === 'child' ? (male ? '七八岁的男孩' : female ? '七八岁的女孩' : '七八岁的孩子') :
      role.age === 'teen' ? (male ? '十六七岁的少年' : female ? '十六七岁的少女' : '十六七岁的少年人') :
      role.age === 'elder' ? (male ? '六十多岁的老爷爷' : female ? '六十多岁的老奶奶' : '六十多岁的老人') :
      role.age === 'adult' ? (male ? '三十岁上下的男性' : female ? '三十岁上下的女性' : '三十岁上下的成年人') :
      (male ? '一位男性' : female ? '一位女性' : '一个人');
    const evidence = (role.ageEvidence || '').replace(/\s+/g, '').replace(/[。.]+$/, '');
    const note = evidence && evidence !== '用户手动确认' ? '，' + evidence.slice(0, 60) : '';
    return `${who}，小说人物“${role.name}”${note}。嗓音自然有辨识度，说话节奏贴合人物身份。`;
  }
  /** 设计候选用的试音台词：贴合年龄性别，官方建议台词与嗓音描述相配。 */
  static designLine(description: string): string {
    if (/孩|童|岁的(男孩|女孩)|稚/.test(description)) return '妈妈，你看！那颗星星是不是在跟我眨眼睛呀？我想再看一会儿再睡觉。';
    if (/老|苍|爷爷|奶奶|长者/.test(description)) return '年轻人，别急。这条路我走了几十年，哪里有坑，哪里能歇脚，我心里都有数。';
    if (/少女|女孩|姑娘|女性|女声|女人/.test(description)) return '我才不怕呢。你们不去，我一个人去，等我把东西找回来，看你们还有什么话说。';
    return '这个故事，要从很多年前的一个冬天说起。那天雪下得很大，镇子口站着一个谁也不认识的年轻人。';
  }
  static normalize(value: MimoVoiceLibrary, voice: string): MimoVoiceLibrary {
    if (!value || !Array.isArray(value.presets) || !Array.isArray(value.schemes) ||
      value.presets.length > 500 || value.schemes.length > 100) {
      throw new Error('音色库格式无效');
    }
    const result = new MimoVoiceLibrary();
    const ids: Set<string> = new Set<string>();
    for (const p of value.presets.slice(0, 500)) {
      if (!MimoVoicePolicy.validPreset(p) || !p.id || ids.has(p.id)) throw new Error('音色预设格式无效');
      ids.add(p.id); result.presets.push(MimoVoicePolicy.upgradeBuiltin(MimoVoicePolicy.clone(p)));
    }
    const schemeIds: Set<string> = new Set<string>();
    for (const s of value.schemes.slice(0, 100)) {
      if (!s || typeof s.id !== 'string' || !s.id || s.id.length > 80 || schemeIds.has(s.id) ||
        typeof s.name !== 'string' || !s.name.trim() || s.name.length > 30 || !Array.isArray(s.presetIds)) {
        throw new Error('音色方案格式无效');
      }
      const scheme = new MimoVoiceScheme(); scheme.id = s.id; scheme.name = s.name;
      scheme.presetIds = Array.from(new Set<string>(s.presetIds.filter((id: string): boolean => ids.has(id))));
      result.schemes.push(scheme); schemeIds.add(s.id);
    }
    result.schemeId = schemeIds.has(value.schemeId) ? value.schemeId : (result.schemes[0]?.id || '');
    result.assignmentEnabled = value.assignmentEnabled !== false;
    result.defaultPreset = MimoVoicePolicy.validPreset(value.defaultPreset) ?
      MimoVoicePolicy.upgradeBuiltin(MimoVoicePolicy.clone(value.defaultPreset)) :
      MimoVoicePolicy.preset('', '原声 · ' + voice, voice);
    // 旧文件没有 samples：按空库读。坏掉的样本记录丢掉，引用它的预设合成时会提示嗓音已删除。
    const sampleIds: Set<string> = new Set<string>();
    for (const s of Array.isArray(value.samples) ? value.samples.slice(0, 200) : []) {
      if (!MimoVoicePolicy.validSample(s) || sampleIds.has(s.id)) continue;
      sampleIds.add(s.id); result.samples.push(MimoVoicePolicy.cloneSample(s));
    }
    result.disabledPresetIds = Array.isArray(value.disabledPresetIds) ?
      Array.from(new Set<string>(value.disabledPresetIds.filter((id: string): boolean => ids.has(id)))) : [];
    result.disabledSchemeIds = Array.isArray(value.disabledSchemeIds) ?
      Array.from(new Set<string>(value.disabledSchemeIds.filter((id: string): boolean =>
        schemeIds.has(id) && id !== result.schemeId))) : [];
    result.revision = Number.isInteger(value.revision) ? Math.max(0, value.revision) : 0;
    return result;
  }
  static cloneSample(s: MimoVoiceSample): MimoVoiceSample {
    const copy = new MimoVoiceSample();
    copy.id = s.id; copy.name = s.name.trim(); copy.source = s.source; copy.description = s.description;
    copy.mime = s.mime; copy.seconds = s.seconds; copy.createdAt = s.createdAt;
    return copy;
  }
  static presetEnabled(library: MimoVoiceLibrary, id: string): boolean {
    return !library.disabledPresetIds.includes(id);
  }
  static schemeEnabled(library: MimoVoiceLibrary, id: string): boolean {
    return !library.disabledSchemeIds.includes(id);
  }
  /** 人物实际使用的预设；给了音色库时按 id 取库里的最新版本（见 latest）。 */
  static rolePreset(role: MimoRole, library?: MimoVoiceLibrary): MimoVoicePreset {
    if (role.preset && MimoVoicePolicy.validPreset(role.preset)) {
      return library ? MimoVoicePolicy.latest(library, role.preset) : MimoVoicePolicy.clone(role.preset);
    }
    return MimoVoicePolicy.preset('', '原声 · ' + role.voice, MimoVoicePolicy.validVoice(role.voice) ? role.voice : '白桦');
  }
  /** 出厂提示词还没被用户改过（第 1 版且与旧出厂文本一致）时换成现在的出厂文本。 */
  private static upgradeBuiltin(p: MimoVoicePreset): MimoVoicePreset {
    const builtin = BUILTIN_PRESETS.find((b: BuiltinPreset): boolean => b.id === p.id);
    if (builtin && p.revision === 1 && p.prompt !== builtin.prompt && builtin.legacy.includes(p.prompt)) p.prompt = builtin.prompt;
    return p;
  }
  static bind(role: MimoRole, preset: MimoVoicePreset): void {
    role.voice = preset.voice; role.preset = MimoVoicePolicy.clone(preset);
  }
  static match(role: MimoRole, library: MimoVoiceLibrary, schemeId: string, enabled: boolean): MimoVoiceMatch {
    const result = new MimoVoiceMatch(); result.preset = MimoVoicePolicy.clone(library.defaultPreset);
    if (!enabled || role.id === 'narrator') { result.reason = '使用默认旁白'; return result; }
    if (!role.age || role.age === 'unknown') { result.reason = '年龄证据不足，使用旁白'; return result; }
    const scheme = library.schemes.find((s: MimoVoiceScheme): boolean => s.id === schemeId);
    const candidates = library.presets.filter((p: MimoVoicePreset): boolean =>
      !!scheme?.presetIds.includes(p.id) && MimoVoicePolicy.presetEnabled(library, p.id) && p.age === role.age &&
      (p.gender === 'unknown' || !role.gender || role.gender === 'unknown' || p.gender === role.gender));
    if (!candidates.length) { result.reason = '方案内没有匹配年龄的声音，使用旁白'; return result; }
    // A stable role id chooses from a small allowed pool. Never spread roles across the whole library.
    let hash = 0;
    for (let i = 0; i < role.id.length; i++) hash = (Math.imul(hash, 31) + role.id.charCodeAt(i)) | 0;
    result.preset = MimoVoicePolicy.clone(candidates[(hash >>> 0) % candidates.length]);
    result.reason = '按年龄与性别匹配，后续固定复用'; return result;
  }
  /**
   * user 消息里的风格指令（官方：自然语言控制放 user，不会被念出来）。预置音色的嗓音由 voice 决定，
   * 这里写的是演绎方式；用户写的提示词是主体，不再叠加“保持音色稳定”“平静克制”这类会压住它的固定句。
   * 拼成一行：混进“照原文读”之类的指令、换行或重复标点时，模型偶尔会把它们当正文念出来。
   */
  static prompt(p: MimoVoicePreset, mode: string, speed: number): string {
    const own = (p.prompt || '').replace(/\s*\n+\s*/g, '').trim().replace(/[。.！!；;，,、]*$/, '');
    const parts: string[] = [(own || NARRATION_PROMPT.replace(/。$/, '')) + '。'];
    if (mode === '克制' || mode === '平稳') parts.push('情绪表达克制，以平稳讲述为主。');
    else if (mode === '生动') parts.push('情绪起伏鲜明，投入地演绎。');
    const rate = Math.max(0.5, Math.min(3, speed));
    if (Math.abs(rate - 1) >= 0.001) {
      // 倍速按 0.05 一格可调，非整十分位时写两位小数（1.25），其余仍写一位（1.5）。
      parts.push(`语速为通常的 ${rate.toFixed(Math.round(rate * 100) % 10 === 0 ? 1 : 2)} 倍，优先于前面的语速描述。`);
    }
    return parts.join('');
  }
  /**
   * 一句的情绪写成官方的音频标签，放在 assistant 正文开头，例如“(悲伤)”。平静不加；
   * 情绪表达选“克制”时一律不加。只用人物识别给出的固定几种情绪（MimoPolicy.emotion）。
   */
  static emotionTag(emotion: string, mode: string): string {
    if (mode === '克制' || mode === '平稳' || !emotion || emotion === '平静') return '';
    return '(' + emotion + ')';
  }
  static ageLabel(age: string): string { return MIMO_AGE_LABELS[MIMO_AGES.indexOf(age)] || '未知'; }
  static genderLabel(gender: string): string { return MIMO_GENDER_LABELS[MIMO_GENDERS.indexOf(gender)] || '不限'; }
}
