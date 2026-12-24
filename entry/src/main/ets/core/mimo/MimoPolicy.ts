export const MIMO_VOICES: string[] = ['白桦', '苏打', '茉莉', '冰糖'];

/** A non-MiMo voice a character speaks with: an installed offline voice ('local') or a custom voice ('http'). */
export class CastVoiceRef {
  kind: string = '';
  id: string = '';
  name: string = '';
}

export class MimoRole {
  id: string = 'narrator';
  name: string = '旁白';
  aliases: string[] = [];
  voice: string = '白桦';
  locked: boolean = false;
  manual: boolean = false;
  age: string = 'unknown';
  gender: string = 'unknown';
  ageEvidence: string = '';
  preset?: MimoVoicePreset;
  /** Marked by the user as a lead; leads speak with the scheme's lead voice. */
  lead?: boolean;
  /** Offline/custom voice for multi-voice reading: a pool pick kept stable across chapters, or a manual choice. */
  castVoice?: CastVoiceRef;
  castManual?: boolean;
  /** 正文人名上色：色板下标；没有为自动分配，-1 为不上色（见 ReaderNameStyle）。 */
  nameColor?: number;
  /** 这个人单独设的人名样式（一条强调规则的 JSON）；空为跟随本书的人名样式。 */
  nameRule?: string;
  /** 并进这个人物的重复档案的 id：存下的识别结果、纠正里还写着旧 id，按它找回这个人。 */
  mergedIds?: string[];
  /** 本机从原文里数到的性别线索（代词、称谓）：[男, 女]。 */
  genderVotes?: number[];
  /** 性别是用户在“本书人物”里定的：自动识别不再改它。改回“不明”时清掉。 */
  genderManual?: boolean;
}

/** A stored correction or anything else that points at a character by id. */
export interface MimoRoleRef {
  roleId: string;
}

export class MimoUnit {
  id: number = 0;
  start: number = 0;
  end: number = 0;
  text: string = '';
  roleId: string = 'narrator';
  emotion: string = '平静';
  uncertain: boolean = false;
  /** 对白（见 MimoPolicy.markDialogue）；没标过时按句子里有没有引号算。 */
  dialogue?: boolean;
  /** 同一段话（跨段对白各段是同一个人说的）第一句的 id；不是对白为 -1。 */
  utterance?: number;
  /** 这句已经识别过说话人（本次朗读内）。 */
  resolved?: boolean;
}

export class MimoRoleProposal {
  id: string = '';
  name: string = '';
  aliases: string[] = [];
  gender: string = '';
  genderEvidence?: string;
  age: string = 'unknown';
  ageEvidence: string = '';
  ageConfidence: number = 0;
}

export class MimoAssignment {
  unitId: number = -1;
  roleId: string = 'narrator';
  emotion: string = '平静';
  confidence: number = 0;
  /** 存下的识别结果用：这句已经数过性别线索。 */
  voted?: boolean;
}

export class MimoAnalysis {
  roles: MimoRoleProposal[] = [];
  assignments: MimoAssignment[] = [];
}

/** Pure policy: every byte of spoken text comes from the original, never the model. */
export class MimoAudioSniff { mime: string = ''; seconds: number = 0; }
export class MimoPolicy {
  static split(text: string, limit: number = 100): MimoUnit[] {
    const units: MimoUnit[] = [];
    let start = 0;
    let quoted = false;
    const append = (end: number): void => {
      if (end <= start) return;
      const unit = new MimoUnit();
      unit.id = units.length;
      unit.start = start;
      unit.end = end;
      unit.text = text.slice(start, end);
      units.push(unit);
      start = end;
    };
    // 超长时往回找断点：先找句末标点，再找逗号一类，都不在后三分之二里才按字数硬切，免得切在词中间。
    // 断点后紧跟的标点（“……”“！？”）一并留在前一句。
    const softCut = (end: number): number => {
      const floor = start + Math.floor(limit / 3);
      for (const mark of [/[。！？!?…]/, /[，,、；;：:—]/]) {
        for (let k = end - 1; k >= floor; k--) {
          if (!mark.test(text[k])) continue;
          let cut = k + 1;
          while (cut < end && /[。！？!?…—，,、；;：:]/.test(text[cut])) cut++;
          return cut;
        }
      }
      return end;
    };
    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      const opening = ch === '“' || ch === '「' || ch === '『' || (ch === '"' && !quoted);
      const closing = ch === '”' || ch === '」' || ch === '』' || (ch === '"' && quoted);
      if (opening) { append(i); quoted = true; }
      if (closing) { quoted = false; append(i + 1); }
      else if (ch === '\n') {
        // 一段引语跨好几段时，中文习惯每段只有开引号、最后一段才收引号；引号状态带过换行会让后面几段
        // 都不按句号断，只能按字数硬切到句子中间。引语以段为界。
        quoted = false;
        append(i + 1);
      } else if (!quoted && /[。！？!?]/.test(ch)) {
        append(i + 1);
      } else if (i - start + 1 >= limit) {
        const cut = softCut(i + 1);
        const code = text.charCodeAt(i);
        if (cut <= i || code < 0xD800 || code > 0xDBFF) append(cut);
      }
    }
    append(text.length);
    const merged: MimoUnit[] = [];
    for (const unit of units) {
      const previous = merged.length > 0 ? merged[merged.length - 1] : undefined;
      if (previous && (!/[\p{L}\p{N}]/u.test(unit.text) || !/[\p{L}\p{N}]/u.test(previous.text))) {
        previous.end = unit.end;
        previous.text += unit.text;
      } else {
        unit.id = merged.length;
        merged.push(unit);
      }
    }
    return merged;
  }

  /**
   * A voice that is not streamed is heard only after its whole first segment has been synthesised, so a
   * long opening sentence means a long wait before anything plays. Cut the first spoken unit at a comma
   * near the front. Quoted speech is left whole so its speaker is judged on the full line.
   */
  static shortenHead(units: MimoUnit[], max: number = 40): MimoUnit[] {
    const index = units.findIndex((unit: MimoUnit): boolean => /[\p{L}\p{N}]/u.test(unit.text));
    if (index < 0 || units[index].text.length <= max) return units;
    const text = units[index].text;
    if ('“「『"'.includes(text.trimStart().charAt(0))) return units;
    let cut = -1;
    for (let position = 10; position < Math.min(text.length - 6, max); position++) {
      if ('，,、；;：:'.includes(text[position])) cut = position + 1;
    }
    if (cut < 0) return units;
    const head = new MimoUnit();
    head.start = units[index].start; head.end = head.start + cut; head.text = text.slice(0, cut);
    const tail = new MimoUnit();
    tail.start = head.end; tail.end = units[index].end; tail.text = text.slice(cut);
    const result = units.slice(0, index).concat([head, tail], units.slice(index + 1));
    result.forEach((unit: MimoUnit, id: number): void => { unit.id = id; });
    return result;
  }

  static validate(result: MimoAnalysis, units: MimoUnit[]): void {
    if (!result || !Array.isArray(result.assignments) || !Array.isArray(result.roles) ||
      result.roles.length > 64 || result.assignments.length !== units.length) {
      throw new Error('角色分析结果不完整，请重试或改用单音色朗读');
    }
    const ids: Set<number> = new Set<number>();
    for (const item of result.assignments) {
      if (!item || !Number.isInteger(item.unitId) || ids.has(item.unitId) ||
        !units.some((unit: MimoUnit): boolean => unit.id === item.unitId) ||
        typeof item.roleId !== 'string' || typeof item.confidence !== 'number' ||
        !Number.isFinite(item.confidence) || item.confidence < 0 || item.confidence > 1) {
        throw new Error('角色标注无法与原文对应，请重试');
      }
      ids.add(item.unitId);
    }
    const roleIds: Set<string> = new Set<string>();
    for (const role of result.roles) {
      if (!role || typeof role.id !== 'string' || !/^[a-zA-Z0-9_-]{1,64}$/.test(role.id) ||
        // 名字可以空：给已有人物补报性别时模型可能只写 id；空名字的新人物在合并时丢掉。
        roleIds.has(role.id) || typeof role.name !== 'string' || role.name.length > 40 ||
        !Array.isArray(role.aliases) || role.aliases.length > 12 ||
        role.aliases.some((alias: string): boolean => typeof alias !== 'string' || alias.length > 40)) {
        throw new Error('角色档案格式无效，请重试');
      }
      roleIds.add(role.id);
    }
  }

  private static readonly QUOTE: RegExp = /[“”「」『』"＂]/;

  static isDialogue(unit: MimoUnit): boolean {
    return unit.dialogue !== undefined ? unit.dialogue : MimoPolicy.QUOTE.test(unit.text);
  }

  /**
   * 按正文的对话区间（阅读页“智能对话”的配对结果：ReaderDialogueMatcher.ranges，跨段到收引号为止）标出对白。
   * 句子里一半以上的字落在对话里就算对白；没配上对、但带引号的也算（多半漏了收引号）。
   * 跨段的对话——前引号之后几段没有引号、最后一段才收引号，或每段只有前引号——各段是同一个人说的，
   * 记成同一个 utterance（这段话第一句的 id）。units 的 id 就是下标；ranges 按起点排好、互不重叠。
   */
  static markDialogue(text: string, units: MimoUnit[], ranges: number[][]): void {
    const group: number[] = [];
    for (let k = 0; k < ranges.length; k++) {
      group.push(k > 0 && MimoPolicy.continues(text, ranges[k - 1], ranges[k]) ? group[k - 1] : k);
    }
    const firstUnit: Map<number, number> = new Map<number, number>();
    let from = 0;
    for (const unit of units) {
      while (from < ranges.length && ranges[from][1] <= unit.start) from++;
      let best = -1;
      let bestLetters = 0;
      for (let k = from; k < ranges.length && ranges[k][0] < unit.end; k++) {
        const inside = MimoPolicy.letters(text.slice(Math.max(unit.start, ranges[k][0]), Math.min(unit.end, ranges[k][1])));
        if (inside > bestLetters) { best = k; bestLetters = inside; }
      }
      if (best >= 0 && bestLetters * 2 >= MimoPolicy.letters(unit.text)) {
        unit.dialogue = true;
        const first = firstUnit.get(group[best]);
        if (first === undefined) firstUnit.set(group[best], unit.id);
        unit.utterance = first === undefined ? unit.id : first;
      } else {
        unit.dialogue = MimoPolicy.QUOTE.test(unit.text);
        unit.utterance = unit.dialogue ? unit.id : -1;
      }
    }
  }

  /** 前一段对话没收引号就到了段末，后一段对话紧接在下一段开头（中间只有空白）：是同一段话。 */
  private static continues(text: string, previous: number[], next: number[]): boolean {
    if (MimoPolicy.QUOTE.test(text.charAt(previous[1] - 1))) return false;
    return /^[ \t\r　 ]*\n\s*$/.test(text.slice(previous[1], next[0]));
  }

  /** 这一批里由两句以上组成的跨段对白，每组是句子 id；随请求发给模型。 */
  static utteranceGroups(units: MimoUnit[]): number[][] {
    const groups: Map<number, number[]> = new Map<number, number[]>();
    for (const unit of units) {
      if (unit.utterance === undefined || unit.utterance < 0) continue;
      const group = groups.get(unit.utterance);
      if (group) group.push(unit.id); else groups.set(unit.utterance, [unit.id]);
    }
    const result: number[][] = [];
    groups.forEach((group: number[]): void => { if (group.length > 1) result.push(group); });
    return result;
  }

  /**
   * 这一批里要请模型标说话人的句子：对白。不是对白的叙述直接按旁白读，模型不必为它们各写一行，
   * 回复短得多，不容易超出输出上限。叙述的原文仍随请求发过去（“林晚转身说：”这类提示全靠它）。
   * 跨段对白只标这一批里的第一句，其余几句跟它（见 unifyUtterances）。
   * 这一批和前后文里都没有引号的（不用引号写对白的书），整批照旧交给模型。
   */
  static dialogueUnitIds(units: MimoUnit[], context: string, after: string): number[] {
    const dialogue = units.filter((unit: MimoUnit): boolean => MimoPolicy.isDialogue(unit));
    if (dialogue.length === 0 && !MimoPolicy.QUOTE.test(context) && !MimoPolicy.QUOTE.test(after)) {
      return units.map((unit: MimoUnit): number => unit.id);
    }
    const seen: Set<number> = new Set<number>();
    return dialogue.filter((unit: MimoUnit): boolean => {
      const utterance = unit.utterance;
      if (utterance === undefined || utterance < 0) return true;
      if (seen.has(utterance)) return false;
      seen.add(utterance);
      return true;
    }).map((unit: MimoUnit): number => unit.id);
  }

  /**
   * 跨段对白整段由一个人说：同一个 utterance 的句子统一成一个说话人。先看原文写明的说话提示（这段话开头之前、
   * 结尾之后，见 taggedSpeaker），再看第一句识别出的人物，都没有时取已识别的句子里最多的那个人；一个都没认出就不动。
   * units 是整章的句子（下标即 id），ids 是这一批句子的 id。返回改了说话人的句数。
   */
  static unifyUtterances(units: MimoUnit[], ids: number[], roles: MimoRole[]): number {
    const done: Set<number> = new Set<number>();
    let changed = 0;
    for (const id of ids) {
      const utterance = units[id] ? units[id].utterance : undefined;
      if (utterance === undefined || utterance < 0 || done.has(utterance)) continue;
      done.add(utterance);
      const members: MimoUnit[] = [];
      for (let k = utterance; k < units.length && units[k].utterance === utterance; k++) members.push(units[k]);
      if (members.length < 2) continue;
      const lead = members[0];
      const last = members[members.length - 1];
      let speaker = MimoPolicy.taggedSpeaker(lead.id > 0 ? units[lead.id - 1].text : '', lead.text,
        last.id + 1 < units.length ? units[last.id + 1].text : '', roles);
      if (!speaker) {
        const known = members.filter((unit: MimoUnit): boolean =>
          unit.resolved === true && !unit.uncertain && unit.roleId !== 'narrator');
        if (known.length === 0) continue;
        if (known[0] === lead) {
          speaker = lead.roleId;
        } else {
          const counts: Map<string, number> = new Map<string, number>();
          let most = 0;
          for (const unit of known) {
            const count = (counts.get(unit.roleId) || 0) + 1;
            counts.set(unit.roleId, count);
            if (count > most) { most = count; speaker = unit.roleId; }
          }
        }
      }
      for (const unit of members) {
        if (unit.roleId !== speaker || unit.uncertain) changed++;
        unit.roleId = speaker;
        unit.uncertain = false;
      }
    }
    return changed;
  }

  /**
   * 把模型的标注补齐成每句一条：没写的句子按旁白；没写情绪的按平静，没写把握的按 0.9。
   * 标了不在这一批里的、同一句标了两次的，丢掉后面的。
   */
  static completeAssignments(result: MimoAnalysis, units: MimoUnit[]): void {
    const byId: Map<number, MimoAssignment> = new Map<number, MimoAssignment>();
    for (const item of Array.isArray(result.assignments) ? result.assignments : []) {
      if (!item || !Number.isInteger(item.unitId) || byId.has(item.unitId)) continue;
      if (!units.some((unit: MimoUnit): boolean => unit.id === item.unitId)) continue;
      if (typeof item.emotion !== 'string' || !item.emotion) item.emotion = '平静';
      if (item.confidence === undefined || item.confidence === null) item.confidence = 0.9;
      byId.set(item.unitId, item);
    }
    result.assignments = units.map((unit: MimoUnit): MimoAssignment => {
      const found = byId.get(unit.id);
      if (found) return found;
      const narration = new MimoAssignment();
      narration.unitId = unit.id;
      narration.roleId = 'narrator';
      narration.emotion = '平静';
      narration.confidence = 0.9;
      return narration;
    });
    if (!Array.isArray(result.roles)) result.roles = [];
  }

  /**
   * 去掉写在正文里的思考段（<think>…</think>，有的模型和本地部署这样返回）。没写完的 <think> 段连同后面全部去掉。
   */
  static stripThinking(content: string): string {
    return (content || '').replace(/<think(?:ing)?>[\s\S]*?<\/think(?:ing)?>/gi, '')
      .replace(/<think(?:ing)?>[\s\S]*$/i, '');
  }

  /**
   * 回复被输出上限截断时，从半截 JSON 里捡回已经完整写出的标注和人物：逐个找不含嵌套花括号的对象，
   * 能解析、字段对得上的才要。
   */
  static salvageAnalysis(content: string): MimoAnalysis {
    const result = new MimoAnalysis();
    const text = MimoPolicy.stripThinking(content || '').replace(/^\s*```(?:json)?\s*/i, '');
    const objects = text.match(/\{[^{}]*\}/g) || [];
    for (const raw of objects) {
      let item: Record<string, Object>;
      try { item = JSON.parse(raw) as Record<string, Object>; } catch (_) { continue; }
      if (Number.isInteger(item['unitId']) && typeof item['roleId'] === 'string') {
        result.assignments.push(item as Object as MimoAssignment);
      } else if (typeof item['id'] === 'string' && typeof item['name'] === 'string' && Array.isArray(item['aliases'])) {
        result.roles.push(item as Object as MimoRoleProposal);
      }
    }
    return result;
  }

  /** Analysis batches: a small first batch so the opening starts quickly, then larger ones. */
  // 第一批只有 5 句，起播不用久等；之后每批 30 句：一段来回的对话尽量落在同一批里，模型才分得清谁接谁的话。
  static batchStart(index: number): number {
    return index < 5 ? 0 : 5 + Math.floor((index - 5) / MimoPolicy.BATCH) * MimoPolicy.BATCH;
  }
  static readonly BATCH: number = 30;

  static batchEnd(start: number, total: number): number {
    return Math.min(total, start === 0 ? 5 : start + MimoPolicy.BATCH);
  }

  /**
   * 原文里写明了是谁说的对白，不必问模型：引号前紧挨着“林晚轻声说：”，或引号后紧跟着“林晚笑道。”这类说话提示。
   * 说话提示要以人物的名字或别名开头（两个字以上，取最长的那个），并且含有说话的动词；
   * 用“他”“她”指代、名字不在开头（“听见林晚说”）、几个人物同名的，都不认，留给模型判断。
   * prev / next 是这句前后紧挨着的原文。返回人物 id，认不出返回空串。
   */
  static taggedSpeaker(prev: string, unit: string, next: string, roles: MimoRole[]): string {
    if (!/^[“「『"]/.test(unit.trimStart())) return '';
    const speakerOf = (clause: string): string => {
      const text = clause.trim();
      if (!text || !MimoPolicy.SPEECH_VERB.test(text)) return '';
      let best = '';
      let bestLength = 0;
      let ambiguous = false;
      for (const role of roles) {
        if (role.id === 'narrator') continue;
        for (const name of [role.name].concat(role.aliases || [])) {
          const value = (name || '').trim();
          if (value.length < 2 || !text.startsWith(value)) continue;
          if (value.length > bestLength) { best = role.id; bestLength = value.length; ambiguous = false; }
          else if (value.length === bestLength && role.id !== best) ambiguous = true;
        }
      }
      return ambiguous ? '' : best;
    };
    // 引号前：上一段以冒号或逗号收尾，取最后一个分句（“这时，林晚轻声说：” → “林晚轻声说”）。
    const before = prev.replace(/\s+$/, '');
    if (/[：:，,]$/.test(before)) {
      const clauses = before.slice(0, -1).split(/[。！？!?…\n”」』，,；;]/);
      const speaker = speakerOf(clauses[clauses.length - 1] || '');
      if (speaker) return speaker;
    }
    // 引号后：下一段不是对白、也不是在引出下一句对白（以冒号或逗号收尾），取它的第一个分句（“林晚笑道。”）。
    const after = next.replace(/^\s+/, '');
    if (after && !/^[“「『"]/.test(after) && !/[：:，,]\s*$/.test(after)) {
      const first = after.split(/[，,。！？!?：:；;…\n]/)[0];
      return speakerOf(first);
    }
    return '';
  }
  private static readonly SPEECH_VERB: RegExp =
    /说|道|问|答|喊|叫|嚷|吼|笑|叹|骂|劝|应|哭|嘀咕|低语|开口|补充|解释|追问|反问|喝|吩咐|嘟囔|喃喃|吐槽|感慨|提醒|安慰|命令|回应|回答/;

  /** 人名比对用：去掉空白和间隔号，“凯里尔斯”“凯里 · 尔斯”算同一个名字。 */
  static nameKey(name: string): string {
    return (typeof name === 'string' ? name : '').replace(/[\s·・•．]/g, '');
  }
  /** 参与同名比对的名字：空名字和默认的“旁白”不算，免得没起名字的人物被并到一起。 */
  private static matchKey(name: string): string {
    const key = MimoPolicy.nameKey(name);
    return key === '旁白' ? '' : key;
  }

  static knownGender(gender: string): boolean {
    return gender === 'male' || gender === 'female';
  }

  /**
   * 按名字找已有的人物。几批识别同时在路上、或模型每次起的英文 id 不一样时，同一个人会被当成新人物报上来；
   * 名字相同、新名字是已有人物的别名、或已有人物的名字在新报的别名里，都算同一个人。旁白不参与。
   */
  static sameNamed(roles: MimoRole[], name: string, aliases: string[] = []): MimoRole | undefined {
    const key = MimoPolicy.matchKey(name);
    if (!key) return undefined;
    for (const role of roles) {
      if (role.id !== 'narrator' && MimoPolicy.matchKey(role.name) === key) return role;
    }
    const others = (Array.isArray(aliases) ? aliases : []).map((alias: string): string => MimoPolicy.matchKey(alias))
      .filter((alias: string): boolean => alias.length >= 2);
    for (const role of roles) {
      if (role.id === 'narrator') continue;
      const own = MimoPolicy.matchKey(role.name);
      if (own.length >= 2 && others.includes(own)) return role;
      if (key.length >= 2 && (role.aliases || []).some((alias: string): boolean => MimoPolicy.matchKey(alias) === key)) {
        return role;
      }
    }
    return undefined;
  }

  /** 识别结果里的人物 id 换成档案里现有的：重复档案并掉后，旧 id 记在留下的那个人的 mergedIds 里。 */
  static resolveRoleId(roles: MimoRole[], id: string): string {
    if (roles.some((role: MimoRole): boolean => role.id === id)) return id;
    const owner = roles.find((role: MimoRole): boolean => Array.isArray(role.mergedIds) && role.mergedIds.includes(id));
    return owner ? owner.id : id;
  }

  /** other 并进 target：名字成为别名、旧 id 记下，target 没有的性别、年龄、音色、人名样式从 other 补。 */
  static mergeRole(target: MimoRole, other: MimoRole): void {
    const own = MimoPolicy.nameKey(target.name);
    const names: string[] = [];
    for (const name of (target.aliases || []).concat([other.name], other.aliases || [])) {
      const value = typeof name === 'string' ? name.trim() : '';
      if (value && value.length <= 40 && MimoPolicy.nameKey(value) !== own && !names.includes(value)) names.push(value);
    }
    target.aliases = names.slice(0, 12);
    const ids = (target.mergedIds || []).slice();
    for (const id of [other.id].concat(other.mergedIds || [])) {
      if (id !== target.id && !ids.includes(id)) ids.push(id);
    }
    target.mergedIds = ids;
    if (other.genderManual && !target.genderManual && MimoPolicy.knownGender(other.gender)) {
      target.gender = other.gender; target.genderManual = true;
    } else if (!MimoPolicy.knownGender(target.gender) && MimoPolicy.knownGender(other.gender)) {
      target.gender = other.gender;
    }
    if ((!target.age || target.age === 'unknown') && other.age && other.age !== 'unknown') {
      target.age = other.age; target.ageEvidence = other.ageEvidence;
    }
    if (Array.isArray(other.genderVotes)) MimoPolicy.addVotes(target, other.genderVotes);
    if (!target.castVoice && other.castVoice) { target.castVoice = other.castVoice; target.castManual = other.castManual; }
    if (target.nameColor === undefined && other.nameColor !== undefined) target.nameColor = other.nameColor;
    if (!target.nameRule && other.nameRule) target.nameRule = other.nameRule;
    if (!target.lead && other.lead) target.lead = true;
  }

  /**
   * 合并同名的重复档案。留下标了主角、手动选过音色或声音、已知性别的那个，都一样时留最早的；
   * refs（纠正等）里指向被并掉的人改指留下的人。没有重复时返回 null。
   */
  static dedupeRoles(roles: MimoRole[], refs: MimoRoleRef[]): MimoRole[] | null {
    const groups: Map<string, MimoRole[]> = new Map<string, MimoRole[]>();
    for (const role of roles) {
      if (role.id === 'narrator') continue;
      const key = MimoPolicy.matchKey(role.name);
      if (!key) continue;
      const group = groups.get(key);
      if (group) group.push(role); else groups.set(key, [role]);
    }
    const score = (role: MimoRole): number => (role.lead ? 8 : 0) + (role.castManual ? 4 : 0) +
      (role.manual || role.locked || role.genderManual ? 2 : 0) + (MimoPolicy.knownGender(role.gender) ? 1 : 0);
    const removed: Map<string, string> = new Map<string, string>();
    groups.forEach((group: MimoRole[]): void => {
      if (group.length < 2) return;
      let keep = group[0];
      for (const role of group) if (score(role) > score(keep)) keep = role;
      for (const role of group) {
        if (role === keep) continue;
        MimoPolicy.mergeRole(keep, role);
        removed.set(role.id, keep.id);
      }
    });
    if (removed.size === 0) return null;
    for (const ref of refs) {
      const to = removed.get(ref.roleId);
      if (to) ref.roleId = to;
    }
    return roles.filter((role: MimoRole): boolean => !removed.has(role.id));
  }

  /**
   * 同一本书的两份人物档案并成一份（换源前后各识别过一套）：others 里同名的并进 roles 已有的人，其余的补进来。
   * roles 里的人 id 不变；用户在 others 里手动选过的音色、声音，roles 里没手动选过时沿用。
   * 返回 others 的旧 id → 合并后的 id，纠正等引用按它改指。
   */
  static mergeRoles(roles: MimoRole[], others: MimoRole[], limit: number = 200): Map<string, string> {
    const ids: Map<string, string> = new Map<string, string>([['narrator', 'narrator']]);
    for (const other of others) {
      const narrator = other.id === 'narrator';
      const same = narrator ? roles.find((role: MimoRole): boolean => role.id === 'narrator') :
        MimoPolicy.sameNamed(roles, other.name, other.aliases);
      if (same) {
        if ((other.manual || other.locked) && !same.manual && !same.locked) {
          same.voice = other.voice; same.preset = other.preset; same.manual = other.manual; same.locked = other.locked;
        }
        if (other.castManual && !same.castManual) { same.castVoice = other.castVoice; same.castManual = true; }
        if (narrator) continue;
        MimoPolicy.mergeRole(same, other);
        ids.set(other.id, same.id);
        continue;
      }
      if (narrator || roles.length >= limit) continue;
      // 两份档案的 id 各由模型起，同一个 id 可能是两个人：撞上时换一个，免得认错。
      const from = other.id;
      let id = from;
      for (let serial = 2; MimoPolicy.resolveRoleId(roles, id) !== id ||
        roles.some((role: MimoRole): boolean => role.id === id); serial++) id = `${from}-${serial}`;
      other.id = id;
      ids.set(from, id);
      roles.push(other);
    }
    return ids;
  }

  private static readonly MALE_CUE: RegExp = /他|男|先生|少爷|公子|王子|国王|丈夫|父|爸|哥|弟|兄|叔|伯|爷|老头|小伙/;
  private static readonly FEMALE_CUE: RegExp = /她|女|姑娘|小姐|公主|夫人|太太|妻|母|妈|姐|妹|娘|婆|奶|阿姨/;

  /** 模型给的性别依据：要逐字出自原文，并且确实含有这个性别的代词或称谓。 */
  static genderEvidence(gender: string, evidence: string | undefined, source: string): boolean {
    const text = typeof evidence === 'string' ? evidence.trim() : '';
    if (!MimoPolicy.knownGender(gender) || !text || text.length > 120 || !source.includes(text)) return false;
    return (gender === 'male' ? MimoPolicy.MALE_CUE : MimoPolicy.FEMALE_CUE).test(text);
  }

  private static readonly MALE_AFTER: RegExp = /^(先生|少爷|公子|王子|大叔|叔叔|大爷|爷爷|老爷|哥哥|大哥|弟弟|兄)/;
  private static readonly FEMALE_AFTER: RegExp = /^(小姐|姑娘|公主|夫人|女士|姐姐|大姐|妹妹|阿姨|奶奶|太太|小妹|女王|大婶)/;
  private static readonly MALE_BEFORE: RegExp = /(少年|男孩|男子|男人|王子|国王|老头|小伙子?)$/;
  private static readonly FEMALE_BEFORE: RegExp = /(少女|女孩|女子|女人|公主|女王|姑娘|老太太|妇人)$/;

  /**
   * 本机数性别线索，不问模型。一句里只出现一个人物时才数：名字紧挨的称谓（“凯里尔斯先生”“少女艾琳”），
   * 以及叙述里名字后面紧接的那个分句以“他/她”开头（“凯里尔斯推开门，他……”）。
   * 宾语位置的代词（“递给她”）和隔了几个分句的代词多半指别人，对白里的代词指谁说不准，都不算。
   * 每句最多一票，返回 人物 id → [男, 女]。dialogue 标出哪几段是对白（跨段对白中间几段没有引号），不给时看段首引号。
   */
  static genderHints(texts: string[], roles: MimoRole[], dialogueFlags?: boolean[]): Map<string, number[]> {
    const result: Map<string, number[]> = new Map<string, number[]>();
    const names: string[][] = [];
    for (const role of roles) {
      if (role.id === 'narrator') continue;
      for (const name of [role.name].concat(role.aliases || [])) {
        const value = typeof name === 'string' ? name.trim() : '';
        if (value.length >= 2) names.push([value, role.id]);
      }
    }
    names.sort((a: string[], b: string[]): number => b[0].length - a[0].length);
    for (let index = 0; index < texts.length; index++) {
      const text = texts[index];
      const dialogue = dialogueFlags && dialogueFlags[index] !== undefined ? dialogueFlags[index] : /^\s*[“「『"]/.test(text);
      for (const sentence of text.split(/[。！？!?…\n]/)) {
        if (sentence.length < 3) continue;
        const hits: number[][] = [];
        const taken: boolean[] = new Array<boolean>(sentence.length).fill(false);
        let id = '';
        let mixed = false;
        for (const pair of names) {
          let from = sentence.indexOf(pair[0]);
          while (from >= 0) {
            const end = from + pair[0].length;
            let free = true;
            for (let k = from; k < end; k++) if (taken[k]) { free = false; break; }
            if (free) {
              for (let k = from; k < end; k++) taken[k] = true;
              hits.push([from, end]);
              if (id && id !== pair[1]) mixed = true;
              id = pair[1];
            }
            from = sentence.indexOf(pair[0], end);
          }
        }
        if (!id || mixed) continue;
        hits.sort((a: number[], b: number[]): number => a[0] - b[0]);
        let male = false;
        let female = false;
        for (const hit of hits) {
          const before = sentence.slice(0, hit[0]), after = sentence.slice(hit[1]);
          if (MimoPolicy.MALE_AFTER.test(after) || MimoPolicy.MALE_BEFORE.test(before)) male = true;
          if (MimoPolicy.FEMALE_AFTER.test(after) || MimoPolicy.FEMALE_BEFORE.test(before)) female = true;
        }
        if (!dialogue) {
          const rest = sentence.slice(hits[0][1]);
          const comma = rest.search(/[，,；;：:]/);
          const next = comma >= 0 ? rest.slice(comma + 1).replace(/^\s+/, '') : '';
          if (/^他(?![们人乡日处物])/.test(next)) male = true;
          else if (/^她(?!们)/.test(next)) female = true;
        }
        if (male === female) continue;
        const votes = result.get(id) || [0, 0];
        votes[male ? 0 : 1]++;
        result.set(id, votes);
      }
    }
    return result;
  }

  static addVotes(role: MimoRole, votes: number[]): void {
    const own = Array.isArray(role.genderVotes) && role.genderVotes.length === 2 ? role.genderVotes : [0, 0];
    role.genderVotes = [own[0] + (votes[0] || 0), own[1] + (votes[1] || 0)];
  }

  /** 线索累计 3 票以上、八成一致才定下性别；不够返回空串。 */
  static votedGender(votes: number[] | undefined): string {
    if (!Array.isArray(votes)) return '';
    const male = votes[0] || 0, female = votes[1] || 0, total = male + female;
    if (total < 3) return '';
    if (male >= total * 0.8) return 'male';
    if (female >= total * 0.8) return 'female';
    return '';
  }

  static letters(text: string): number {
    const matches = text.match(/[\p{L}\p{N}]/gu);
    return matches ? matches.length : 0;
  }

  /**
   * Short pieces such as a speech tag ("林晚答：") get their own request only at the cost of a gap;
   * merge them into a neighbour that shares the same voice and style instead.
   */
  static canMerge(group: string, next: string, narration: boolean = false): boolean {
    const length = group.length + next.length;
    if (length <= 120 && (MimoPolicy.letters(group) < 12 || MimoPolicy.letters(next) < 12)) return true;
    // 旁白按自然段合成：一句一请求时每句各自起调收尾，听起来像在念句子；同一段放进一次请求，语气才连得上。
    // 不跨段（段末带换行），也不超过 220 字，免得高亮和跟读翻页落后太多。
    return narration && length <= MimoPolicy.NARRATION_MERGE && !/\n\s*$/.test(group);
  }
  static readonly NARRATION_MERGE: number = 220;
  /**
   * 合成是非流式的，一段要整段合成完才出声（约 3.5 倍实时）。从开始朗读处起，第一段不超过 40 字（短的说话提示仍能并进去），
   * 之后按已读过的字数逐段放宽到旁白上限：后一段在前一段播放期间就能合成好，首段等待约 3 秒。
   * 只看这段在本次正文里的起点，播放与提前合成算出的分段一致，缓存命中不受影响。
   */
  static segmentCap(start: number): number {
    return start <= 0 ? 40 : Math.min(MimoPolicy.NARRATION_MERGE, 60 + start);
  }
  /**
   * 合成被限流（429）后等多久再发：服务端给了 Retry-After 就照它（最多 60 秒）；没给就按连续被限流的次数
   * 2、4、8、16 秒…封顶 30 秒。strikes 从 1 起算。
   */
  static rateLimitDelay(retryAfter: number, strikes: number): number {
    if (Number.isFinite(retryAfter) && retryAfter > 0) return Math.min(60000, Math.max(1000, retryAfter));
    return Math.min(30000, 1000 * Math.pow(2, Math.max(1, Math.min(strikes, 6))));
  }
  /**
   * 两次合成请求的发出至少隔多久。平时也留 1 秒：每章开头几段很短、合成快，一个接一个发出去最容易撞上
   * 每分钟次数的上限（只有旁白也会）；长段合成本身要十来秒，这 1 秒听不出来。被限流过以后按连续次数拉长，最多 6 秒。
   */
  static requestSpacing(strikes: number): number {
    return strikes <= 0 ? MimoPolicy.REQUEST_SPACING_FLOOR : Math.min(6000, Math.max(MimoPolicy.REQUEST_SPACING_FLOOR, 1500 * strikes));
  }
  static readonly REQUEST_SPACING_FLOOR: number = 1000;
  /**
   * 正在播的那段等它自己的提前合成最多等多久，过了就另发一次、谁先回来用谁。非流式合成约 3.5 倍实时，
   * 220 字的旁白正常十二三秒，短句两三秒；服务器忙时一个请求可能要一分钟，而提前合成那一路可能还排在
   * 下一章的准备后面。按每字 0.12 秒放宽，至少 15 秒。
   */
  static prefetchPatience(chars: number): number {
    return Math.max(MimoPolicy.PREFETCH_PATIENCE_MIN, Math.round(Math.max(0, chars) * 120));
  }
  static readonly PREFETCH_PATIENCE_MIN: number = 15000;
  /** 合成这么多字正常要多少毫秒（实测 23 字 2.9 秒、156 字 12 秒）。 */
  static synthExpected(chars: number): number {
    return 1200 + Math.max(0, chars) * 75;
  }
  /**
   * 一个提前合成请求发出去这么久还没回来，就算比正常慢得多。正在播的那段轮到它、前面的声音又快放完时，
   * 不再等满 prefetchPatience，马上另发一次。
   */
  static synthOverdue(chars: number): number {
    return Math.round(MimoPolicy.synthExpected(chars) * 1.6) + 1000;
  }
  /** 等这段语音超过这么久，状态行说明在等服务器，不让人以为卡住了。 */
  static readonly SLOW_NOTICE_MS: number = 8000;
  /**
   * 正在播的那段还没合成好时状态行写什么：在限流冷却就说还要等几秒，等得久了就说已经等了几秒，
   * 都不是返回空串（显示当前人物）。
   */
  static waitingStatus(coolingMs: number, waitedMs: number): string {
    if (coolingMs > 0) return `MiMo 请求过快，${Math.ceil(coolingMs / 1000)} 秒后自动继续…`;
    if (waitedMs >= MimoPolicy.SLOW_NOTICE_MS) return `MiMo 响应较慢，已等 ${Math.floor(waitedMs / 1000)} 秒…`;
    return '';
  }
  /**
   * 限流的“记忆”逐步消退：每过 RATE_LIMIT_FORGET 没再被限流，连续次数减半，而不是一下子清零——
   * 清零后请求马上又挤到一起，几分钟后再被限流，周而复始。返回消退后的次数。
   */
  static decayStrikes(strikes: number, sinceLastLimit: number): number {
    if (strikes <= 0 || sinceLastLimit <= MimoPolicy.RATE_LIMIT_FORGET) return Math.max(0, strikes);
    let left = strikes;
    for (let span = sinceLastLimit; span > MimoPolicy.RATE_LIMIT_FORGET && left > 0; span -= MimoPolicy.RATE_LIMIT_FORGET) {
      left = Math.floor(left / 2);
    }
    return left;
  }
  /**
   * 朗读暂停弹框里能不能直接“继续朗读”：限流、网络、超时、服务端出错这类，过一会儿再发多半就好；
   * 余额不足、密钥无效、被拒绝或拦截、没配置、音色不可用这类，再试也一样，只给“稍后再试”。
   */
  static resumable(message: string): boolean {
    return !/余额不足|Key 无效|密钥无效|拒绝访问|审核拦截|模型权限|模型可用性|请先|还没有|已不可用|无法解码|不支持此功能/.test(message || '');
  }
  /** 被限流多久不再自动重试：持续这么久都发不出去，多半是额度用完而不是请求太密，交给用户决定。 */
  static readonly RATE_LIMIT_PATIENCE: number = 120000;
  /** 每连续这么久没再被限流，连续被限流的次数减半（见 decayStrikes）。 */
  static readonly RATE_LIMIT_FORGET: number = 180000;
  /**
   * MiMo 提前合成到“后面约这么多秒的内容已经在路上”为止，至少两段、最多 6 段。非流式合成整段完成才出声，
   * 几句短对白后面接一段两百字的旁白时，只提前两段会追不上。按每字约 0.22 秒、再除以倍速估时长。
   */
  static readonly AHEAD_SECONDS: number = 40;
  static readonly AHEAD_MAX_SEGMENTS: number = 6;
  static aheadEnough(count: number, seconds: number, limited: boolean = false): boolean {
    // 最近被限流过：多备一些（约 90 秒、最多 10 段），下次冷却那十几秒里还有存货可播，不至于停下来等。
    const maxSegments = limited ? MimoPolicy.AHEAD_MAX_SEGMENTS_LIMITED : MimoPolicy.AHEAD_MAX_SEGMENTS;
    const aheadSeconds = limited ? MimoPolicy.AHEAD_SECONDS_LIMITED : MimoPolicy.AHEAD_SECONDS;
    return count >= maxSegments || (count >= 2 && seconds >= aheadSeconds);
  }
  static readonly AHEAD_SECONDS_LIMITED: number = 90;
  static readonly AHEAD_MAX_SEGMENTS_LIMITED: number = 10;
  /** 预设里自己的嗓音（音色复刻样本）写成 clone:样本 id；预置音色返回空串。 */
  static cloneId(voice: string): string {
    const match = /^clone:([A-Za-z0-9_-]{1,40})$/.exec(voice || '');
    return match ? match[1] : '';
  }
  /** 24 kHz 单声道 16 位 PCM 包成 wav，存成复刻样本。 */
  static wavFile(pcm: Uint8Array): Uint8Array {
    const out = new Uint8Array(44 + pcm.length);
    const view = new DataView(out.buffer);
    const tag = (o: number, s: string): void => { for (let i = 0; i < 4; i++) out[o + i] = s.charCodeAt(i); };
    tag(0, 'RIFF'); view.setUint32(4, 36 + pcm.length, true); tag(8, 'WAVE'); tag(12, 'fmt ');
    view.setUint32(16, 16, true); view.setUint16(20, 1, true); view.setUint16(22, 1, true);
    view.setUint32(24, 24000, true); view.setUint32(28, 48000, true); view.setUint16(32, 2, true);
    view.setUint16(34, 16, true); tag(36, 'data'); view.setUint32(40, pcm.length, true);
    out.set(pcm, 44);
    return out;
  }
  /**
   * 导入的录音按文件头认格式（官方复刻只收 mp3 和 wav），返回 MIME；认不出返回空串。
   * wav 顺带按 fmt 段的字节率算出秒数，mp3 不解析帧，秒数记 0。
   */
  static sniffAudio(bytes: Uint8Array): MimoAudioSniff {
    const result = new MimoAudioSniff();
    const tag = (o: number): string => o + 4 <= bytes.length ?
      String.fromCharCode(bytes[o], bytes[o + 1], bytes[o + 2], bytes[o + 3]) : '';
    const u32 = (o: number): number => (bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16) | (bytes[o + 3] << 24)) >>> 0;
    if (tag(0) === 'RIFF' && tag(8) === 'WAVE') {
      result.mime = 'audio/wav';
      let offset = 12, rate = 0;
      while (offset + 8 <= bytes.length) {
        const id = tag(offset), size = u32(offset + 4), start = offset + 8;
        if (id === 'fmt ' && start + 12 <= bytes.length) rate = u32(start + 8);
        else if (id === 'data') {
          const length = size === 0 || size === 0xFFFFFFFF ? bytes.length - start : Math.min(size, bytes.length - start);
          result.seconds = rate > 0 ? Math.round(length / rate * 10) / 10 : 0;
          break;
        }
        offset = start + size + (size % 2);
      }
      return result;
    }
    const id3 = bytes.length >= 3 && bytes[0] === 0x49 && bytes[1] === 0x44 && bytes[2] === 0x33;
    const sync = bytes.length >= 2 && bytes[0] === 0xFF && (bytes[1] & 0xE0) === 0xE0;
    if (id3 || sync) result.mime = 'audio/mpeg';
    return result;
  }
  /** 非流式返回的 wav 里取出 PCM；只接受 24 kHz 单声道 16 位，其他格式报错而不是放出杂音。 */
  static wavPcm(bytes: Uint8Array): Uint8Array {
    const tag = (o: number): string => String.fromCharCode(bytes[o], bytes[o + 1], bytes[o + 2], bytes[o + 3]);
    const u16 = (o: number): number => bytes[o] | (bytes[o + 1] << 8);
    const u32 = (o: number): number => (bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16) | (bytes[o + 3] << 24)) >>> 0;
    if (bytes.length < 12 || tag(0) !== 'RIFF' || tag(8) !== 'WAVE') throw new Error('MiMo 返回的音频格式无效');
    let offset = 12;
    let format = false;
    while (offset + 8 <= bytes.length) {
      const id = tag(offset);
      const size = u32(offset + 4);
      const start = offset + 8;
      if (id === 'fmt ') {
        if (start + 16 > bytes.length || u16(start) !== 1 || u16(start + 2) !== 1 || u32(start + 4) !== 24000 ||
          u16(start + 14) !== 16) throw new Error('MiMo 返回的音频不是 24 kHz 单声道 16 位');
        format = true;
      } else if (id === 'data') {
        if (!format) throw new Error('MiMo 返回的音频格式无效');
        // 边写边出的 wav 可能把长度写成 0 或 0xFFFFFFFF：取到文件末尾。
        const end = size === 0 || size === 0xFFFFFFFF || start + size > bytes.length ? bytes.length : start + size;
        return bytes.subarray(start, end - (end - start) % 2);
      }
      offset = start + size + (size % 2);
    }
    throw new Error('MiMo 返回的音频缺少数据段');
  }

  /**
   * 合成音频（24 kHz 单声道 PCM16，每秒 48000 字节）是否明显比正文该有的长：按每个非空白字符 0.7 秒再加 3 秒，
   * 按风格提示里要求的倍速折算。正常朗读约每字 0.2～0.3 秒，提示词要求放慢时可到 0.45 秒；这个上限只拦把提示词整段念出来这类多念。
   */
  static audioTooLong(bytes: number, text: string, speed: number): boolean {
    return bytes > MimoPolicy.audioLimitBytes(text, speed);
  }
  /** 上面这个时长上限折成 PCM 字节数，最多 MAX_PCM_BYTES。合成时边收边比，超了就停掉重来。 */
  static audioLimitBytes(text: string, speed: number): number {
    const rate = Math.max(0.5, Math.min(3, speed || 1));
    const chars = text.replace(/\s+/g, '').length;
    return Math.min(MimoPolicy.MAX_PCM_BYTES, Math.floor((chars * 0.7 + 3) / rate * 48000));
  }
  /** 一段音频最多这么大（约 175 秒）；缓存读回也按这个上限。 */
  static readonly MAX_PCM_BYTES: number = 8 * 1024 * 1024;

  static emotion(value: string): string {
    return ['平静', '开心', '悲伤', '愤怒', '恐惧', '惊讶', '温柔', '紧张', '低语'].includes(value) ? value : '平静';
  }

  /** Token Plan keys (personal tp-, team ttp-) only work on their dedicated host; pay-as-you-go keys (sk-) use the public API. */
  /** 最多存几个密钥。 */
  static readonly MAX_KEYS: number = 5;
  /**
   * 这个状态码是不是密钥本身的问题（换个密钥就可能好）：返回列表里显示的简短原因，不是返回空串。
   * 421 审核拦截、429 限流、5xx 与密钥无关。
   */
  static keyFailure(status: number): string {
    if (status === 401) return '密钥无效';
    if (status === 402) return '余额不足';
    if (status === 403) return '拒绝访问';
    if (status === 404) return '无模型权限';
    return '';
  }
  /** 列表里显示的密钥尾巴：只露最后 4 位。 */
  static keyTail(key: string): string {
    const value = key.trim();
    const prefix = value.startsWith('ttp-') ? 'ttp-' : value.startsWith('tp-') ? 'tp-' : value.startsWith('sk-') ? 'sk-' : '';
    return prefix + '••••' + value.slice(-4);
  }
  static isTokenPlan(key: string): boolean { return key.startsWith('tp-') || key.startsWith('ttp-'); }

  static endpoint(key: string): string {
    return MimoPolicy.isTokenPlan(key) ? 'https://token-plan-cn.xiaomimimo.com/v1/chat/completions' :
      'https://api.xiaomimimo.com/v1/chat/completions';
  }

  /** Pulls the human-readable reason out of an error body, for display only. */
  static errorDetail(body: string): string {
    let detail = '';
    try {
      const parsed = JSON.parse(body) as Record<string, Object>;
      const error = parsed.error;
      if (typeof error === 'string') detail = error;
      else if (error && typeof (error as Record<string, Object>).message === 'string') {
        detail = (error as Record<string, Object>).message as string;
      } else if (typeof parsed.message === 'string') detail = parsed.message as string;
    } catch (_) {}
    detail = detail.replace(/[\u0000-\u001f\u007f]+/g, ' ').trim();
    return detail.length > 120 ? detail.slice(0, 120) + '…' : detail;
  }

  static error(status: number, detail: string = '', tokenPlan: boolean = false): string {
    let message: string;
    if (status === 401) {
      message = tokenPlan ? 'Token Plan 密钥无效，或该套餐不支持此功能，可改用按量付费的 sk- 密钥' :
        'MiMo API Key 无效，请检查或更换密钥';
    } else if (status === 402) {
      message = '小米账户余额不足。即使模型限时免费，平台也可能要求账户有可用余额，请到控制台查看';
    } else if (status === 403) {
      message = 'MiMo 拒绝访问：当前地区不支持或密钥被风控，可新建密钥后重试';
    } else if (status === 404) {
      message = '当前密钥无法使用所需的 MiMo 模型，请检查账号的模型权限';
    } else if (status === 421) {
      message = '这段内容被小米审核拦截，无法合成';
    } else if (status === 429) {
      message = tokenPlan ? 'Token Plan 额度已用完或请求过快，请稍后重试' : 'MiMo 请求过快被限流，请稍后重试';
    } else if (status >= 500) {
      message = 'MiMo 服务暂时不可用，请稍后重试';
    } else if (status === 0) {
      message = 'MiMo 网络连接失败，请检查网络后重试';
    } else {
      message = `MiMo 请求未完成（HTTP ${status}），请检查账号的模型可用性`;
    }
    return detail ? `${message}（小米返回：${detail}）` : message;
  }
}

/** SSE events may span HTTP packets, contain CRLF, and carry multiple data lines. */
export class MimoSseParser {
  private pending: string = '';
  private data: string[] = [];
  push(text: string): string[] {
    this.pending += text;
    if (this.pending.length > 8 * 1024 * 1024) throw new Error('MiMo 响应超过安全大小');
    const events: string[] = [];
    let newline = this.pending.indexOf('\n');
    while (newline >= 0) {
      const line = this.pending.slice(0, newline).replace(/\r$/, '');
      this.pending = this.pending.slice(newline + 1);
      if (line === '') {
        if (this.data.length > 0) events.push(this.data.join('\n'));
        this.data = [];
      } else if (line.startsWith('data:')) {
        this.data.push(line.slice(5).replace(/^ /, ''));
      }
      newline = this.pending.indexOf('\n');
    }
    return events;
  }
  finish(): string[] { return this.push('\n\n'); }
}
/** Immutable-by-convention snapshot stored with each character. */
export class MimoVoicePreset {
  id: string = '';
  name: string = '';
  voice: string = '白桦';
  prompt: string = '';
  age: string = 'unknown';
  gender: string = 'unknown';
  revision: number = 1;
}
