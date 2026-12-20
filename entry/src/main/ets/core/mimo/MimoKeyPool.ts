import { MimoPolicy } from './MimoPolicy';

/** 交给合成/识别请求用的一个密钥：id 是本机给它起的编号，secret 是密钥本身。 */
export class MimoPoolKey {
  id: string = '';
  secret: string = '';
  /** 测试时角色分析通过：人物识别只从这些密钥里取。 */
  analysis: boolean = false;
  /** 合成名额是什么时候占上的（MimoKeyPool.begin 返回），让出时交回 end。 */
  since: number = 0;
}

/** 一个密钥在本进程里的运行状态，加上今天的用量（按天清零，由 MimoStore 存盘）。 */
export class MimoKeyState {
  id: string = '';
  coolUntil: number = 0;
  limitStrikes: number = 0;
  lastLimitAt: number = 0;
  lastSendAt: number = 0;
  /** 正在路上的合成请求数，其中提前合成的个数；各请求发出的时刻。 */
  active: number = 0;
  activeBackground: number = 0;
  starts: number[] = [];
  /** 最近合成耗时（每字毫秒，见 MimoKeyPool.latencySample）的滑动平均，0 表示还没有样本；最近一次样本的时刻。 */
  latency: number = 0;
  latencyAt: number = 0;
  /** 被小米拒绝（密钥无效、余额不足等）而暂停的原因；空串表示没暂停。 */
  paused: string = '';
  day: string = '';
  requests: number = 0;
  limited: number = 0;
  okCount: number = 0;
  okMs: number = 0;
}

/** pick 的结果：id 为空表示没有能用的密钥；wait > 0 要先等这么久（冷却、请求间隔），wait < 0 要等别的请求让出名额。 */
export class MimoKeyPick {
  id: string = '';
  secret: string = '';
  wait: number = 0;
}

/**
 * MiMo 密钥池。用户可以存多个密钥（自己的、会员共享的），朗读时轮流用：
 * - 每个密钥各自冷却、各自拉开请求间隔（小米按账号限流，一个被限流不影响别的）；
 * - 每个密钥同时最多 PER_KEY 个合成请求，其中提前合成只在这个密钥空闲时发；全部加起来最多 MAX_TOTAL 个；
 * - 被拒绝的密钥（MimoPolicy.keyFailure）暂停，换别的密钥接着读。
 * 调用方拿到的“密钥”是 REF 这个占位串（MimoStore.key() 返回），真正发请求前由 MimoClient 在这里挑一个。
 * 直接传入的普通密钥（设置页测试、别家分析接口）不进池，按它自己单独记状态。
 */
export class MimoKeyPool {
  static readonly REF: string = 'mimo-key-pool';
  static readonly PER_KEY: number = 2;
  static readonly MAX_TOTAL: number = 4;
  /** 提前合成最多同时几路（每个密钥最多一路）。 */
  static readonly MAX_PREFETCH: number = 3;
  /**
   * 挑密钥时的惩罚（毫秒，加在“最早能发的时刻”上）：手上有请求没回来的，按最老那个请求已经等了多久加（封顶
   * 30 秒），卡住的密钥自然排到后面；最近明显偏慢的再加 SLOW_PENALTY；接连被限流的按还没消退的次数加（封顶 30 秒），
   * 正在播的那段宁可跟好用的密钥挤一挤，也不去等一个刚冷却完多半又被限流的。
   */
  static readonly BUSY_PENALTY: number = 2000;
  static readonly SLOW_PENALTY: number = 8000;
  static readonly LIMIT_PENALTY: number = 4000;
  /** 每字毫秒超过这个、且是其他密钥的 1.5 倍以上，算偏慢。正常约 70～80（23 字 2.9 秒、156 字 12 秒）。 */
  static readonly SLOW_FLOOR: number = 150;
  /** 偏慢的判断只看这么久以内的样本；过了就当它恢复正常，再派活试一次。 */
  static readonly SLOW_MEMORY: number = 90000;
  private static keys: MimoPoolKey[] = [];
  private static states: Map<string, MimoKeyState> = new Map<string, MimoKeyState>();
  /** 密钥被暂停时通知存储层记下原因。 */
  static onPaused: (id: string, reason: string) => void = (_id: string, _reason: string): void => {};
  /** 用量变了，存储层可以择机存盘。 */
  static onStats: () => void = (): void => {};

  static isPool(key: string): boolean { return key === MimoKeyPool.REF; }

  /** 换上池里的密钥（已启用、没暂停的）；保留已有密钥的运行状态。 */
  static set(keys: MimoPoolKey[]): void {
    MimoKeyPool.keys = keys.slice();
    for (const key of keys) MimoKeyPool.state(key.id).paused = '';
  }
  static poolKeys(): MimoPoolKey[] { return MimoKeyPool.keys.slice(); }

  static state(id: string): MimoKeyState {
    let state = MimoKeyPool.states.get(id);
    if (!state) {
      state = new MimoKeyState();
      state.id = id;
      MimoKeyPool.states.set(id, state);
    }
    return state;
  }
  /** 直接传入的普通密钥按它自己记状态。 */
  private static rawId(secret: string): string { return 'raw:' + secret; }

  /** 这次请求能用的密钥：池里没暂停的（识别还要求角色分析通过）；普通密钥就是它自己。 */
  static candidates(key: string, analysis: boolean): MimoPoolKey[] {
    if (!MimoKeyPool.isPool(key)) {
      const raw = new MimoPoolKey();
      raw.id = MimoKeyPool.rawId(key); raw.secret = key; raw.analysis = true;
      return [raw];
    }
    return MimoKeyPool.keys.filter((item: MimoPoolKey): boolean =>
      !MimoKeyPool.state(item.id).paused && (!analysis || item.analysis));
  }

  private static totalActive(): number {
    let total = 0;
    MimoKeyPool.states.forEach((state: MimoKeyState): void => { total += state.active; });
    return total;
  }
  private static decay(state: MimoKeyState, now: number): void {
    if (state.limitStrikes <= 0) return;
    const left = MimoPolicy.decayStrikes(state.limitStrikes, now - state.lastLimitAt);
    if (left === state.limitStrikes) return;
    state.limitStrikes = left;
    // 从这次消退算起再过一个周期才接着减半。
    state.lastLimitAt = now;
  }
  static nextSendAt(id: string, now: number): number {
    const state = MimoKeyPool.state(id);
    MimoKeyPool.decay(state, now);
    return Math.max(state.coolUntil, state.lastSendAt + MimoPolicy.requestSpacing(state.limitStrikes));
  }
  private static canStart(state: MimoKeyState, foreground: boolean): boolean {
    if (MimoKeyPool.totalActive() >= MimoKeyPool.MAX_TOTAL) return false;
    return foreground ? state.active < MimoKeyPool.PER_KEY : state.active === 0;
  }

  /**
   * 挑一个密钥发合成请求。在还有名额的密钥里按“最早能发的时刻 + 惩罚”取最小的：手上有请求迟迟没回来的、最近
   * 明显偏慢的往后排（见 BUSY_PENALTY、SLOW_PENALTY），分数一样时取最久没用的，等于轮流。
   * 都没名额 wait = -1；挑中的还在冷却或请求间隔里，wait 是还要等的毫秒数。
   */
  static pick(key: string, foreground: boolean, now: number): MimoKeyPick {
    const result = new MimoKeyPick();
    const candidates = MimoKeyPool.candidates(key, false);
    if (candidates.length === 0) return result;
    let best: MimoPoolKey | null = null;
    let bestScore = 0;
    let bestAt = 0;
    for (const item of candidates) {
      const state = MimoKeyPool.state(item.id);
      if (!MimoKeyPool.canStart(state, foreground)) continue;
      const at = MimoKeyPool.nextSendAt(item.id, now);
      const score = Math.max(at, now) + MimoKeyPool.penalty(item.id, candidates, now);
      if (!best || score < bestScore ||
        (score === bestScore && state.lastSendAt < MimoKeyPool.state(best.id).lastSendAt)) {
        best = item; bestScore = score; bestAt = at;
      }
    }
    if (!best) { result.id = candidates[0].id; result.secret = candidates[0].secret; result.wait = -1; return result; }
    result.id = best.id; result.secret = best.secret; result.wait = Math.max(0, bestAt - now);
    return result;
  }
  private static penalty(id: string, candidates: MimoPoolKey[], now: number): number {
    const state = MimoKeyPool.state(id);
    let penalty = 0;
    if (state.starts.length > 0) {
      const oldest = state.starts.reduce((least: number, at: number): number => Math.min(least, at), now);
      penalty += MimoKeyPool.BUSY_PENALTY + Math.min(30000, now - oldest);
    }
    if (MimoKeyPool.slow(id, candidates, now)) penalty += MimoKeyPool.SLOW_PENALTY;
    if (state.limitStrikes > 0) penalty += Math.min(30000, state.limitStrikes * MimoKeyPool.LIMIT_PENALTY);
    return penalty;
  }
  /** 这个密钥最近明显比池里其他密钥慢（只比较 SLOW_MEMORY 内有样本的）。 */
  static slow(id: string, candidates: MimoPoolKey[], now: number): boolean {
    const state = MimoKeyPool.state(id);
    if (!state.latency || now - state.latencyAt > MimoKeyPool.SLOW_MEMORY || state.latency < MimoKeyPool.SLOW_FLOOR) return false;
    let fastest = 0;
    for (const item of candidates) {
      if (item.id === id) continue;
      const other = MimoKeyPool.state(item.id);
      // 没有样本或样本过期的密钥当作正常速度，值得一试。
      const value = other.latency && now - other.latencyAt <= MimoKeyPool.SLOW_MEMORY ? other.latency : MimoKeyPool.SLOW_FLOOR / 2;
      if (!fastest || value < fastest) fastest = value;
    }
    return fastest > 0 && state.latency >= fastest * 1.5;
  }
  /** 合成耗时折成“每字毫秒”：加 15 字抵掉每个请求固定的开销，长短句才好比。 */
  static latencySample(ms: number, chars: number): number {
    return Math.max(0, ms) / (Math.max(0, chars) + 15);
  }
  /** 记一次合成耗时（成功的，或超时、没连上的）。 */
  static observe(id: string, ms: number, chars: number, now: number): void {
    const state = MimoKeyPool.state(id);
    const sample = MimoKeyPool.latencySample(ms, chars);
    // 样本过期了就从这次重新算，不让一小时前的慢拖着现在。
    state.latency = state.latency && now - state.latencyAt <= MimoKeyPool.SLOW_MEMORY ?
      state.latency * 0.6 + sample * 0.4 : sample;
    state.latencyAt = now;
  }
  /** 提前合成同时跑几路：每个能用的密钥一路，至少 1、最多 MAX_PREFETCH。 */
  static prefetchLanes(): number {
    const count = MimoKeyPool.candidates(MimoKeyPool.REF, false).length;
    return Math.max(1, Math.min(MimoKeyPool.MAX_PREFETCH, count));
  }
  /** 挑一个密钥发人物识别请求（不占合成名额）：没在冷却的里面最久没用的。skipped 里的这一轮不挑。 */
  static pickAnalysis(key: string, now: number, skipped: string[] = []): MimoKeyPick {
    const result = new MimoKeyPick();
    let best: MimoPoolKey | null = null;
    let bestAt = 0;
    for (const item of MimoKeyPool.candidates(key, true)) {
      if (skipped.includes(item.id)) continue;
      const at = Math.max(MimoKeyPool.state(item.id).coolUntil, MimoKeyPool.state(item.id).lastSendAt);
      if (!best || at < bestAt) { best = item; bestAt = at; }
    }
    if (!best) return result;
    result.id = best.id; result.secret = best.secret;
    result.wait = Math.max(0, MimoKeyPool.state(best.id).coolUntil - now);
    return result;
  }

  /** 占上一个合成名额，返回占上的时刻（让出时交回 end）。 */
  static begin(id: string, foreground: boolean, now: number): number {
    const state = MimoKeyPool.state(id);
    state.active++;
    state.starts.push(now);
    if (!foreground) state.activeBackground++;
    state.lastSendAt = now;
    MimoKeyPool.count(state, now).requests++;
    MimoKeyPool.onStats();
    return now;
  }
  static end(id: string, foreground: boolean, since: number): void {
    const state = MimoKeyPool.state(id);
    const at = state.starts.indexOf(since);
    if (at >= 0) state.starts.splice(at, 1); else state.starts.shift();
    state.active = Math.max(0, state.active - 1);
    if (!foreground) state.activeBackground = Math.max(0, state.activeBackground - 1);
  }
  /** 识别请求发出：只记间隔与用量，不占合成名额。 */
  static sent(id: string, now: number): void {
    const state = MimoKeyPool.state(id);
    state.lastSendAt = now;
    MimoKeyPool.count(state, now).requests++;
    MimoKeyPool.onStats();
  }
  /** 被限流：这个密钥冷却，返回冷却毫秒数。 */
  static limited(id: string, retryAfter: number, now: number): number {
    const state = MimoKeyPool.state(id);
    state.limitStrikes++;
    state.lastLimitAt = now;
    const delay = MimoPolicy.rateLimitDelay(retryAfter, state.limitStrikes);
    state.coolUntil = Math.max(state.coolUntil, now + delay);
    MimoKeyPool.count(state, now).limited++;
    MimoKeyPool.onStats();
    return delay;
  }
  static succeeded(id: string, ms: number, now: number): void {
    const state = MimoKeyPool.count(MimoKeyPool.state(id), now);
    state.okCount++;
    state.okMs += Math.max(0, ms);
    MimoKeyPool.onStats();
  }
  /** 池里除了它还有没暂停的密钥（识别时还要求角色分析通过）。 */
  static hasOther(id: string, analysis: boolean): boolean {
    return MimoKeyPool.keys.some((item: MimoPoolKey): boolean =>
      item.id !== id && !MimoKeyPool.state(item.id).paused && (!analysis || item.analysis));
  }
  static pause(id: string, reason: string): void {
    MimoKeyPool.state(id).paused = reason;
    MimoKeyPool.onPaused(id, reason);
  }

  /**
   * 池里能用的密钥全在冷却时，最早那个还要等多久；有一个没在冷却就是 0。没存池（直接用单个密钥）时看
   * 冷却最久的那个。
   */
  static coolingRemaining(now: number): number {
    if (MimoKeyPool.keys.length === 0) {
      let most = 0;
      MimoKeyPool.states.forEach((state: MimoKeyState): void => { most = Math.max(most, state.coolUntil - now); });
      return most;
    }
    let least = -1;
    for (const item of MimoKeyPool.candidates(MimoKeyPool.REF, false)) {
      const left = Math.max(0, MimoKeyPool.state(item.id).coolUntil - now);
      if (least < 0 || left < least) least = left;
    }
    return Math.max(0, least);
  }
  /** 最近被限流过（任一密钥的连续次数还没消退完），提前合成要多备一些。 */
  static recentlyLimited(now: number): boolean {
    let limited = false;
    MimoKeyPool.states.forEach((state: MimoKeyState): void => {
      MimoKeyPool.decay(state, now);
      if (state.limitStrikes > 0) limited = true;
    });
    return limited;
  }

  /** 今天（本机日期）的用量；跨天清零。 */
  static today(now: number): string {
    const date = new Date(now);
    return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()}`;
  }
  private static count(state: MimoKeyState, now: number): MimoKeyState {
    const day = MimoKeyPool.today(now);
    if (state.day !== day) {
      state.day = day; state.requests = 0; state.limited = 0; state.okCount = 0; state.okMs = 0;
    }
    return state;
  }
  /** 读回存盘的今天用量（启动时由 MimoStore 调用）。 */
  static restoreStats(id: string, day: string, requests: number, limited: number, okCount: number, okMs: number): void {
    const state = MimoKeyPool.state(id);
    if (state.day === day && state.requests >= requests) return;
    state.day = day; state.requests = requests; state.limited = limited; state.okCount = okCount; state.okMs = okMs;
  }
  /** 测试用：清掉全部状态。 */
  static reset(): void {
    MimoKeyPool.keys = [];
    MimoKeyPool.states.clear();
  }
}
