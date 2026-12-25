// 等合成、换章时往朗读输出里垫的数据，不能被系统当成静音播放（熄屏时会冻结进程，朗读停住，解锁才继续）。
// 用真实的 TtsPcmAudioPlayer，按虚拟时钟每 20 ms 取一块数据，照系统音频服务的规则判断：
// 每块看第一个采样；从第一次写 0 起满 60 秒、中间没有非 0 数据，就是静音播放。
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { readEtsModule } from './lib/ets-module-staging.mjs';

const BLOCK_MS = 20;
const SILENT_AFTER_MS = 60000;

function createWorld(blockRate = 1) {
  let now = 1_000_000;
  let nextId = 1;
  const timers = new Map();
  const add = (callback, delay, repeat) => {
    const id = nextId++;
    timers.set(id, { callback, at: now + Math.max(1, delay || 0), repeat: repeat ? Math.max(1, delay || 1) : 0 });
    return id;
  };
  const remove = id => { timers.delete(id); };
  const system = { silent: false, silentSince: 0, blocks: 0, lastWriteAt: 0, longestDryMs: 0, peak: 0 };
  const outputs = [];
  class PcmOutput {
    static async create(options, handlers) {
      const output = new PcmOutput();
      output.handlers = handlers;
      output.rate = Number(options.streamInfo.samplingRate);
      output.state = 'STATE_PREPARED';
      output.threaded = false;
      outputs.push(output);
      return output;
    }
    async start() { this.state = 'STATE_RUNNING'; }
    async pause() { this.state = 'STATE_PAUSED'; }
    async drain() {}
    async setVolume() {}
    async setSpeed() {}
    setHold() {}
    async shutdown() { this.state = 'STATE_RELEASED'; }
    framePosition() { throw new Error('no timestamp'); }
  }
  const audio = {
    AudioState: { STATE_PREPARED: 'STATE_PREPARED', STATE_RUNNING: 'STATE_RUNNING', STATE_PAUSED: 'STATE_PAUSED',
      STATE_STOPPED: 'STATE_STOPPED', STATE_RELEASED: 'STATE_RELEASED' },
    AudioDataCallbackResult: { INVALID: -1, VALID: 0 },
    AudioSamplingRate: new Proxy({}, { get: (_t, key) => Number(String(key).replace('SAMPLE_RATE_', '')) }),
    AudioChannel: {}, AudioSampleFormat: {}, AudioEncodingType: {}, AudioChannelLayout: {},
    ContentType: {}, StreamUsage: {}, InterruptHint: {}, InterruptForceType: {},
  };
  const FakeDate = class extends Date { static now() { return now; } };
  const sandbox = vm.createContext({
    audio, PcmOutput, Date: FakeDate, console: { info() {}, warn() {} }, deviceInfo: { sdkApiVersion: 26 },
    TtsAudioSession: { acquire: async () => {}, release() {}, addHintListener() {}, removeHintListener() {},
      outputLostRecently: () => false, waitForOtherAudioToEnd: async () => false },
    PlaybackLoudnessGain: { TTS: 'tts', markSupported() {}, trackRenderer() {}, untrackRenderer() {} },
    sleepMs: ms => new Promise(resolve => add(resolve, ms, false)),
    setTimeout: (callback, delay) => add(callback, delay, false), clearTimeout: remove,
    setInterval: (callback, delay) => add(callback, delay, true), clearInterval: remove,
  });
  const source = readEtsModule('utils/TtsPcmAudioPlayer.ets').replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
  vm.runInContext(stripTypeScriptTypes(source) + '\nglobalThis.TtsPcmAudioPlayer = TtsPcmAudioPlayer;', sandbox);
  const flush = async () => { for (let i = 0; i < 12; i++) await Promise.resolve(); };
  // 系统音频服务取一块数据，并按它自己的规则记静音。
  const pull = () => {
    const output = outputs[outputs.length - 1];
    if (!output || output.state !== 'STATE_RUNNING') return;
    const buffer = new ArrayBuffer(Math.round(output.rate * BLOCK_MS / 1000) * 2);
    for (let part = 0; part < blockRate; part++) {
      if (output.handlers.pull(output, buffer) !== 0) return;
      const samples = new Int16Array(buffer);
      system.blocks++;
      system.lastWriteAt = now;
      for (const sample of samples) system.peak = Math.max(system.peak, Math.abs(sample));
      if (samples[0] === 0) {
        if (system.silentSince === 0) system.silentSince = now;
        if (now - system.silentSince >= SILENT_AFTER_MS) system.silent = true;
      } else {
        system.silentSince = 0;
        system.silent = false;
      }
    }
  };
  const run = async ms => {
    const end = now + ms;
    let nextPull = now + BLOCK_MS;
    let lastSeen = system.blocks;
    let dryFrom = now;
    system.longestDryMs = 0;
    while (now < end) {
      let at = Math.min(end, nextPull);
      for (const timer of timers.values()) at = Math.min(at, timer.at);
      now = Math.max(now, at);
      for (const [id, timer] of [...timers]) {
        if (timer.at > now || !timers.has(id)) continue;
        if (timer.repeat) timer.at = now + timer.repeat; else timers.delete(id);
        timer.callback();
      }
      await flush();
      if (now >= nextPull) {
        pull();
        nextPull += BLOCK_MS;
        await flush();
        if (system.blocks !== lastSeen) { lastSeen = system.blocks; dryFrom = now; }
        system.longestDryMs = Math.max(system.longestDryMs, now - dryFrom);
      }
    }
  };
  return { player: new sandbox.TtsPcmAudioPlayer(), system, run, flush };
}

let checks = 0;

// MP3 音色：语音由 AVPlayer 放，这条流只开着不写，等合成时才垫。朗读久了再垫，也不能算静音。
{
  const { player, system, run } = createWorld();
  await player.keepOutputRunning();
  for (let round = 0; round < 4; round++) {
    player.startGapFill(180000);
    await run(8000);
    assert.equal(system.silent, false, `第 ${round + 1} 次垫静音被系统当成静音播放`);
    assert.ok(system.longestDryMs < 1000, `第 ${round + 1} 次垫静音时断了数据 ${system.longestDryMs} ms`);
    player.stopGapFill();
    await run(45000);
  }
  assert.ok(system.peak > 0 && system.peak <= 2, `垫的数据应当听不见，峰值 ${system.peak}`);
  checks++;
}

// 一次就等很久（请求超时后重试）：在上限之内一直不算静音，到上限自己停。
{
  const { player, system, run } = createWorld();
  await player.keepOutputRunning();
  player.startGapFill(180000);
  await run(175000);
  assert.equal(system.silent, false, '一次等 175 秒，垫的数据被当成静音播放');
  assert.ok(system.longestDryMs < 1000, `垫静音中途断了数据 ${system.longestDryMs} ms`);
  const before = system.blocks;
  await run(20000);
  assert.ok((system.blocks - before) * BLOCK_MS < 6500, '过了上限还在垫');
  checks++;
}

// 倍速时系统取数更快，垫的数据要跟得上。
{
  const { player, system, run } = createWorld(2);
  player.setSpeed(2);
  await player.keepOutputRunning();
  player.startGapFill(180000);
  await run(70000);
  assert.equal(system.silent, false, '2 倍速时垫的数据被当成静音播放');
  assert.ok(system.longestDryMs < 1000, `2 倍速时断了数据 ${system.longestDryMs} ms`);
  checks++;
}

// WAV 音色：真语音照原样写出，垫的数据不混进去。
{
  const { player, system, run } = createWorld();
  const speech = new Int16Array(16000).fill(300);
  player.write(speech.buffer, 16000).catch(() => {});
  await run(1500);
  assert.equal(system.peak, 300, '语音数据应当原样写出');
  player.startGapFill(180000);
  await run(90000);
  assert.equal(system.silent, false, '语音之后垫 90 秒被当成静音播放');
  checks++;
}

// 自定义、离线、云端音色等合成的上限与 MiMo 一致：单次请求 60 秒才超时，重试一次就超过一分钟。
{
  const limit = (file, name) => Number(new RegExp(`${name}: number = (\\d+)`).exec(readEtsModule(file))?.[1]);
  const http = limit('utils/HttpTtsReader.ets', 'SYNTHESIS_GAP_FILL_MAX_MS');
  assert.equal(http, limit('utils/mimo/MimoReadingSession.ets', 'SYNTH_WAIT_FILL_MS'));
  assert.ok(http >= 180000);
  checks++;
}

console.log(`tts-gap-fill-silence-check: ${checks} 组通过`);
