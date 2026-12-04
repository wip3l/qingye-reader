/**
 * 背景声合成：雨声、海浪、篝火、林风、溪流、夏夜，全部由噪声加滤波算出来，不带任何录音素材。
 * 一次算出一段首尾能接上的循环（双声道 16 位），调用方存成文件后循环播放，播放时不再有计算。
 * 纯计算、不依赖系统接口，放在后台线程里跑。
 */

export const AMBIENT_SAMPLE_RATE: number = 32000;
/** 一段循环的长度（秒）；末尾另算 AMBIENT_SEAM_SECONDS 用来和开头交叉淡化，不计入成品。 */
export const AMBIENT_LOOP_SECONDS: number = 20;
const AMBIENT_SEAM_SECONDS: number = 1.5;
/** 合成算法改了就加一，旧的缓存文件名对不上会重新生成。 */
export const AMBIENT_SYNTH_VERSION: number = 1;

class Rand {
  private state: number;

  constructor(seed: number) {
    this.state = (seed | 0) || 0x9E3779B9;
  }

  /** 0–1。 */
  next(): number {
    let x = this.state;
    x ^= x << 13;
    x ^= x >>> 17;
    x ^= x << 5;
    this.state = x;
    return (x >>> 0) / 4294967296;
  }

  range(low: number, high: number): number {
    return low + this.next() * (high - low);
  }
}

class Biquad {
  private b0: number = 1;
  private b1: number = 0;
  private b2: number = 0;
  private a1: number = 0;
  private a2: number = 0;
  private z1: number = 0;
  private z2: number = 0;

  constructor(type: string, freq: number, q: number) {
    this.set(type, freq, q);
  }

  set(type: string, freq: number, q: number): void {
    const w = 2 * Math.PI * Math.min(freq, AMBIENT_SAMPLE_RATE * 0.45) / AMBIENT_SAMPLE_RATE;
    const cos = Math.cos(w);
    const alpha = Math.sin(w) / (2 * q);
    const a0 = 1 + alpha;
    if (type === 'lp') {
      this.b0 = (1 - cos) / 2 / a0;
      this.b1 = (1 - cos) / a0;
      this.b2 = this.b0;
    } else if (type === 'hp') {
      this.b0 = (1 + cos) / 2 / a0;
      this.b1 = -(1 + cos) / a0;
      this.b2 = this.b0;
    } else {
      this.b0 = alpha / a0;
      this.b1 = 0;
      this.b2 = -alpha / a0;
    }
    this.a1 = -2 * cos / a0;
    this.a2 = (1 - alpha) / a0;
  }

  run(x: number): number {
    const y = this.b0 * x + this.z1;
    this.z1 = this.b1 * x - this.a1 * y + this.z2;
    this.z2 = this.b2 * x - this.a2 * y;
    return y;
  }
}

/** 朝目标值按时间常数慢慢靠过去的量（音量、滤波频率的起伏）。 */
class Glide {
  value: number;
  private target: number;
  private coef: number = 1;

  constructor(value: number) {
    this.value = value;
    this.target = value;
  }

  to(target: number, seconds: number): void {
    this.target = target;
    this.coef = 1 - Math.exp(-1 / (Math.max(0.0005, seconds) * AMBIENT_SAMPLE_RATE));
  }

  step(): number {
    this.value += (this.target - this.value) * this.coef;
    return this.value;
  }
}

/** 白噪声顺手带出粉噪声和棕噪声，三者共用一次随机数。 */
class Noise {
  white: number = 0;
  pink: number = 0;
  brown: number = 0;
  private rand: Rand;
  private p0: number = 0;
  private p1: number = 0;
  private p2: number = 0;
  private p3: number = 0;
  private p4: number = 0;
  private p5: number = 0;
  private p6: number = 0;

  constructor(seed: number) {
    this.rand = new Rand(seed);
  }

  step(): void {
    const w = this.rand.next() * 2 - 1;
    this.white = w * 0.5;
    this.p0 = 0.99886 * this.p0 + w * 0.0555179;
    this.p1 = 0.99332 * this.p1 + w * 0.0750759;
    this.p2 = 0.969 * this.p2 + w * 0.153852;
    this.p3 = 0.8665 * this.p3 + w * 0.3104856;
    this.p4 = 0.55 * this.p4 + w * 0.5329522;
    this.p5 = -0.7616 * this.p5 - w * 0.016898;
    this.pink = (this.p0 + this.p1 + this.p2 + this.p3 + this.p4 + this.p5 + this.p6 + w * 0.5362) * 0.11;
    this.p6 = w * 0.115926;
    this.brown = (this.brown / 3.2 + 0.02 * w) / 1.02 * 3.2;
  }
}

/** 一下短促的噪声：雨点、柴火的噼啪。 */
class Burst {
  private filter: Biquad = new Biquad('bp', 1000, 1);
  private level: number = 0;
  private decay: number = 0;
  private attack: number = 0;
  private left: number = 0;

  get idle(): boolean {
    return this.left <= 0;
  }

  start(type: string, freq: number, q: number, level: number, seconds: number): void {
    this.filter = new Biquad(type, freq, q);
    this.left = Math.max(8, Math.round(seconds * AMBIENT_SAMPLE_RATE));
    this.attack = Math.round(0.002 * AMBIENT_SAMPLE_RATE);
    this.level = 0;
    this.peak = level;
    // 在这段时间里衰减到千分之二左右。
    this.decay = Math.exp(Math.log(0.002) / this.left);
  }

  private peak: number = 0;

  run(white: number): number {
    if (this.left <= 0) return 0;
    this.left--;
    if (this.attack > 0) {
      this.attack--;
      this.level += this.peak / Math.round(0.002 * AMBIENT_SAMPLE_RATE);
    } else {
      this.level *= this.decay;
    }
    return this.filter.run(white) * this.level;
  }
}

type Channel = (out: Float32Array, seed: number, shared: number) => void;

const rain: Channel = (out: Float32Array, seed: number): void => {
  const noise = new Noise(seed);
  const events = new Rand(seed ^ 0x51ED27);
  const hissHigh = new Biquad('hp', 1300, 0.707);
  const hissLow = new Biquad('lp', 9000, 0.707);
  const body = new Biquad('bp', 520, 0.6);
  const rumble = new Biquad('lp', 190, 0.707);
  const drops: Burst[] = [new Burst(), new Burst(), new Burst(), new Burst()];
  let nextDrop = 0;
  for (let i = 0; i < out.length; i++) {
    noise.step();
    if (i >= nextDrop) {
      // 两个声道各落各的雨点，间隔取长一倍，合起来的密度不变。
      nextDrop = i + Math.round(events.range(0.05, 0.3) * AMBIENT_SAMPLE_RATE);
      for (const drop of drops) {
        if (drop.idle) {
          drop.start('bp', events.range(1800, 6500), 7, events.range(0.05, 0.22), events.range(0.02, 0.05));
          break;
        }
      }
    }
    let sample = hissLow.run(hissHigh.run(noise.white)) * 0.2 + body.run(noise.pink) * 0.55 +
      rumble.run(noise.brown) * 0.22;
    for (const drop of drops) if (!drop.idle) sample += drop.run(noise.white);
    out[i] = sample;
  }
};

const sea: Channel = (out: Float32Array, seed: number, shared: number): void => {
  const noise = new Noise(seed);
  const swellFilter = new Biquad('lp', 420, 0.707);
  const foamFilter = new Biquad('hp', 2600, 0.707);
  const deep = new Biquad('lp', 140, 0.707);
  const loop = AMBIENT_LOOP_SECONDS * AMBIENT_SAMPLE_RATE;
  // 一段循环里正好两道浪，起伏对两个声道是同一条时间线；先空跑一圈，让循环开头就是稳定下来的状态。
  const waves: number[] = [0.47, 0.53];
  const timeline = new Rand(shared);
  const tops: number[] = [timeline.range(0.8, 1.1), timeline.range(0.75, 1.0)];
  const brights: number[] = [timeline.range(1500, 2200), timeline.range(1500, 2200)];
  const gain = new Glide(0.12);
  const cutoff = new Glide(400);
  const foam = new Glide(0);
  const total = loop + out.length;
  for (let n = 0; n < total; n++) {
    const position = n % loop;
    let start = 0;
    for (let w = 0; w < waves.length; w++) {
      const length = Math.round(waves[w] * loop);
      if (position === start) {
        gain.to(tops[w], 1.1);
        cutoff.to(brights[w], 1.0);
      } else if (position === start + Math.round(1.6 * AMBIENT_SAMPLE_RATE)) {
        foam.to(0.07 * tops[w], 0.5);
      } else if (position === start + Math.round(length * 0.4)) {
        gain.to(0.12, 2.0);
        cutoff.to(400, 1.8);
      } else if (position === start + Math.round(length * 0.42)) {
        foam.to(0, 1.3);
      }
      start += length;
    }
    const level = gain.step();
    const bright = cutoff.step();
    const spray = foam.step();
    if (n < loop) continue;
    const i = n - loop;
    noise.step();
    if ((i & 31) === 0) swellFilter.set('lp', bright, 0.707);
    out[i] = swellFilter.run(noise.pink) * level + foamFilter.run(noise.white) * spray + deep.run(noise.brown) * 0.35;
  }
};

const fire: Channel = (out: Float32Array, seed: number): void => {
  const noise = new Noise(seed);
  const events = new Rand(seed ^ 0x2C1B3D);
  const rumble = new Biquad('lp', 340, 0.707);
  const hiss = new Biquad('bp', 950, 0.5);
  const flutter = new Glide(0.9);
  const cracks: Burst[] = [new Burst(), new Burst(), new Burst()];
  let nextFlutter = 0;
  let nextCrack = 0;
  for (let i = 0; i < out.length; i++) {
    noise.step();
    if (i >= nextFlutter) {
      nextFlutter = i + Math.round(events.range(0.09, 0.26) * AMBIENT_SAMPLE_RATE);
      flutter.to(events.range(0.6, 1.05), 0.12);
    }
    if (i >= nextCrack) {
      const gap = events.next() < 0.3 ? events.range(0.016, 0.08) : events.range(0.1, 0.56);
      nextCrack = i + Math.round(gap * AMBIENT_SAMPLE_RATE);
      for (const crack of cracks) {
        if (!crack.idle) continue;
        if (events.next() < 0.12) {
          crack.start('lp', events.range(700, 1400), 1, events.range(0.35, 0.7), events.range(0.03, 0.07));
        } else {
          crack.start('hp', events.range(1500, 5200), 1, events.range(0.12, 0.5), events.range(0.004, 0.016));
        }
        break;
      }
    }
    let sample = rumble.run(noise.brown) * flutter.step() + hiss.run(noise.pink) * 0.16;
    for (const crack of cracks) if (!crack.idle) sample += crack.run(noise.white);
    out[i] = sample;
  }
};

const wind: Channel = (out: Float32Array, seed: number, shared: number): void => {
  const noise = new Noise(seed);
  const gusts = new Rand(shared);
  const body = new Biquad('bp', 500, 1.1);
  const whistle = new Biquad('bp', 2200, 3.5);
  const low = new Biquad('lp', 220, 0.707);
  const strength = new Glide(0.6);
  const pitch = new Glide(500);
  const whistlePitch = new Glide(2200);
  const whistleLevel = new Glide(0.015);
  let nextGust = 0;
  for (let i = 0; i < out.length; i++) {
    noise.step();
    if (i >= nextGust) {
      // 一阵阵的强弱两个声道一致，听起来是同一阵风。
      nextGust = i + Math.round(gusts.range(1.8, 4.2) * AMBIENT_SAMPLE_RATE);
      const level = gusts.range(0.35, 1.5);
      strength.to(level, 1.3);
      pitch.to(280 + level * 420, 1.4);
      whistlePitch.to(gusts.range(1700, 3100), 1.6);
      whistleLevel.to(level > 1 ? gusts.range(0.05, 0.11) : 0.015, 1.2);
    }
    const level = strength.step();
    const tone = pitch.step();
    const whistleTone = whistlePitch.step();
    if ((i & 31) === 0) {
      body.set('bp', tone, 1.1);
      whistle.set('bp', whistleTone, 3.5);
    }
    out[i] = body.run(noise.pink) * level * 0.5 + whistle.run(noise.white) * whistleLevel.step() * 2 +
      low.run(noise.brown) * 0.14;
  }
};

const brook: Channel = (out: Float32Array, seed: number): void => {
  const noise = new Noise(seed);
  const events = new Rand(seed ^ 0x7F4A7C);
  const bedHigh = new Biquad('hp', 600, 0.707);
  const bedLow = new Biquad('lp', 5200, 0.707);
  const body = new Biquad('bp', 700, 0.7);
  // 几个又窄又跳来跳去的带通，听起来就是水的咕噜声。
  const voices: Biquad[] = [];
  const tones: Glide[] = [];
  const levels: Glide[] = [];
  const next: number[] = [];
  for (let v = 0; v < 3; v++) {
    voices.push(new Biquad('bp', 1200 + v * 700, 10));
    tones.push(new Glide(1200 + v * 700));
    levels.push(new Glide(0.2));
    next.push(v * 900);
  }
  for (let i = 0; i < out.length; i++) {
    noise.step();
    let sample = bedLow.run(bedHigh.run(noise.white)) * 0.1 + body.run(noise.pink) * 0.22;
    for (let v = 0; v < voices.length; v++) {
      if (i >= next[v]) {
        next[v] = i + Math.round(events.range(0.045, 0.15) * AMBIENT_SAMPLE_RATE);
        tones[v].to(events.range(800, 3800), 0.025);
        levels[v].to(events.range(0.08, 0.55), 0.03);
      }
      const tone = tones[v].step();
      if ((i & 15) === 0) voices[v].set('bp', tone, 10);
      sample += voices[v].run(noise.white) * levels[v].step() * 0.33;
    }
    out[i] = sample;
  }
};

/** 一只虫：固定音高，一串短促的鸣叫隔一阵来一次。 */
class Cricket {
  private phase: number = 0;
  private step: number;
  private level: number;
  private rand: Rand;
  private slow: boolean;
  private nextChirp: number;
  private pulses: number = 0;
  private pulseAt: number = 0;

  constructor(freq: number, level: number, slow: boolean, seed: number) {
    this.step = 2 * Math.PI * freq / AMBIENT_SAMPLE_RATE;
    this.level = level;
    this.slow = slow;
    this.rand = new Rand(seed);
    this.nextChirp = Math.round(this.rand.range(0.1, 1.2) * AMBIENT_SAMPLE_RATE);
  }

  run(i: number): number {
    this.phase += this.step;
    if (this.phase > 2 * Math.PI) this.phase -= 2 * Math.PI;
    if (this.pulses === 0) {
      if (i < this.nextChirp) return 0;
      this.pulses = this.slow ? 6 : 3 + Math.round(this.rand.next());
      this.pulseAt = i;
      this.nextChirp = i + Math.round((this.slow ? this.rand.range(2.6, 5.2) : this.rand.range(0.78, 1.5)) *
        AMBIENT_SAMPLE_RATE);
    }
    const t = (i - this.pulseAt) / AMBIENT_SAMPLE_RATE;
    if (t >= 0.062) {
      this.pulses--;
      this.pulseAt = i;
      return 0;
    }
    const envelope = t < 0.008 ? t / 0.008 : (t < 0.03 ? 1 : (t < 0.042 ? (0.042 - t) / 0.012 : 0));
    return Math.sin(this.phase) * envelope * this.level;
  }
}

const night: Channel = (out: Float32Array, seed: number, shared: number): void => {
  const noise = new Noise(seed);
  const air = new Biquad('lp', 900, 0.707);
  const deep = new Biquad('lp', 160, 0.707);
  // 近处两只各在一边，远处那只两边都有。
  const left = (seed & 1) === 0;
  const near = new Cricket(left ? 4350 : 4820, left ? 0.05 : 0.04, false, seed ^ 0x3A91);
  const far = new Cricket(5300, 0.016, true, shared);
  for (let i = 0; i < out.length; i++) {
    noise.step();
    out[i] = air.run(noise.pink) * 0.16 + deep.run(noise.brown) * 0.14 + near.run(i) + far.run(i);
  }
};

function channelFor(kind: string): Channel {
  if (kind === 'sea') return sea;
  if (kind === 'fire') return fire;
  if (kind === 'wind') return wind;
  if (kind === 'brook') return brook;
  if (kind === 'night') return night;
  return rain;
}

/** 各种声音调到差不多的响度（均方根，满幅为 1）；夏夜本来就该安静些。 */
function loudnessFor(kind: string): number {
  if (kind === 'night') return 0.045;
  if (kind === 'sea') return 0.085;
  return 0.075;
}

function seedFor(kind: string): number {
  let value = 2166136261;
  for (let index = 0; index < kind.length; index++) {
    value ^= kind.charCodeAt(index);
    value = Math.imul(value, 16777619);
  }
  return value | 0;
}

/**
 * 合成一段循环，返回双声道交错的 16 位小端 PCM（采样率 AMBIENT_SAMPLE_RATE，长度 AMBIENT_LOOP_SECONDS）。
 * 末尾多算的一小段和开头交叉淡化，循环到头接回开头时没有接缝。
 */
export function renderAmbientLoop(kind: string): ArrayBuffer {
  const frames = AMBIENT_LOOP_SECONDS * AMBIENT_SAMPLE_RATE;
  const seam = Math.round(AMBIENT_SEAM_SECONDS * AMBIENT_SAMPLE_RATE);
  const render = channelFor(kind);
  const seed = seedFor(kind);
  const channels: Float32Array[] = [new Float32Array(frames + seam), new Float32Array(frames + seam)];
  render(channels[0], (seed ^ 0x1234566) & ~1, seed ^ 0x55AA);
  render(channels[1], (seed ^ 0x6DC5973) | 1, seed ^ 0x55AA);
  let energy = 0;
  for (const data of channels) {
    for (let i = 0; i < seam; i++) {
      const k = i / seam;
      data[i] = data[i] * Math.sin(k * Math.PI / 2) + data[frames + i] * Math.cos(k * Math.PI / 2);
    }
    for (let i = 0; i < frames; i++) energy += data[i] * data[i];
  }
  const rms = Math.sqrt(energy / (frames * 2));
  const scale = rms > 0 ? loudnessFor(kind) / rms : 0;
  const pcm = new Int16Array(frames * 2);
  for (let i = 0; i < frames; i++) {
    for (let c = 0; c < 2; c++) {
      let value = channels[c][i] * scale;
      // 偶尔冒头的尖峰压一压，不硬削。
      if (value > 0.6) value = 0.6 + Math.tanh((value - 0.6) * 2.5) * 0.38;
      else if (value < -0.6) value = -0.6 - Math.tanh((-value - 0.6) * 2.5) * 0.38;
      pcm[i * 2 + c] = Math.round(value * 32767);
    }
  }
  return pcm.buffer as ArrayBuffer;
}
