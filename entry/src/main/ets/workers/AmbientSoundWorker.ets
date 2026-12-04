import worker, { ThreadWorkerGlobalScope, MessageEvents } from '@ohos.worker';
import { audio } from '@kit.AudioKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AmbientThreadEvent, AmbientThreadRequest } from '../utils/AmbientSoundProtocol';
import { AMBIENT_LOOP_SECONDS, AMBIENT_SAMPLE_RATE, AMBIENT_SYNTH_VERSION, renderAmbientLoop } from '../utils/AmbientSynth';

// 背景声的输出线程：合成一段循环（或读回上次存下的），交给系统循环播放。放在自己的线程里，主线程开书、换主题
// 卡住几百毫秒时声音不断；第一次合成要算一两秒，也不占主线程。

const workerPort: ThreadWorkerGlobalScope = worker.workerPort;
const FADE_OUT_MS: number = 220;
const FADE_IN_MS: number = 700;

let renderer: audio.AudioRenderer | null = null;
let loop: Uint8Array | null = null;
let loopKind: string = '';
let position: number = 0;
let volume: number = 1;
// 每来一次播放/停止请求加一；等待中的旧请求看到序号变了就不再往下做。
let serial: number = 0;

function post(state: string, kind: string, detail?: string): void {
  const event: AmbientThreadEvent = { type: 'state', state: state, kind: kind };
  if (detail) event.detail = detail;
  workerPort.postMessage(event);
}

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void): void => {
    setTimeout(resolve, ms);
  });
}

function fill(buffer: ArrayBuffer): audio.AudioDataCallbackResult {
  const data = loop;
  if (!data || !buffer || buffer.byteLength === 0) return audio.AudioDataCallbackResult.INVALID;
  const target = new Uint8Array(buffer);
  let offset = 0;
  while (offset < target.length) {
    const length = Math.min(data.length - position, target.length - offset);
    target.set(data.subarray(position, position + length), offset);
    position += length;
    offset += length;
    if (position >= data.length) position = 0;
  }
  return audio.AudioDataCallbackResult.VALID;
}

/** 读回存下的循环；没有或长度不对就现算一段并存下。 */
function loadLoop(kind: string, dir: string): Uint8Array {
  const expected = AMBIENT_LOOP_SECONDS * AMBIENT_SAMPLE_RATE * 4;
  const path = `${dir}/ambient_${kind}_v${AMBIENT_SYNTH_VERSION}.pcm`;
  try {
    if (fs.accessSync(path) && fs.statSync(path).size === expected) {
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        const data = new ArrayBuffer(expected);
        if (fs.readSync(file.fd, data) === expected) return new Uint8Array(data);
      } finally {
        fs.closeSync(file);
      }
    }
  } catch (error) {
    console.warn('[Ambient] read cached loop failed:', error);
  }
  post('preparing', kind);
  const startedAt = Date.now();
  const rendered = renderAmbientLoop(kind);
  console.info(`[Ambient] rendered ${kind} in ${Date.now() - startedAt}ms`);
  try {
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
    const temp = `${path}.tmp`;
    const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
    try {
      fs.writeSync(file.fd, rendered);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(temp, path);
  } catch (error) {
    console.warn('[Ambient] save loop failed:', error);
  }
  return new Uint8Array(rendered);
}

function ramp(target: number, ms: number): void {
  const output = renderer;
  if (!output) return;
  try {
    output.setVolumeWithRamp(target, ms);
  } catch (_) {
    output.setVolume(target).catch((): void => {
    });
  }
}

async function ensureRenderer(): Promise<audio.AudioRenderer> {
  if (renderer) return renderer;
  const created = await audio.createAudioRenderer({
    streamInfo: {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_32000,
      channels: audio.AudioChannel.CHANNEL_2,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    },
    rendererInfo: { usage: audio.StreamUsage.STREAM_USAGE_MUSIC, rendererFlags: 0 }
  });
  created.on('writeData', fill);
  created.on('audioInterrupt', (event: audio.InterruptEvent): void => {
    // 来电、别的应用抢走声音时系统已经把这路流停下；告诉主线程，等恢复通知或用户再点。
    if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
      event.hintType === audio.InterruptHint.INTERRUPT_HINT_STOP) {
      post('interrupted', loopKind);
    } else if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
      post('resumable', loopKind);
    }
  });
  renderer = created;
  return created;
}

async function play(kind: string, dir: string): Promise<void> {
  const mine = ++serial;
  try {
    if (renderer && renderer.state === audio.AudioState.STATE_RUNNING) {
      if (loopKind === kind) {
        ramp(volume, 300);
        post('playing', kind);
        return;
      }
      // 换一种声音：先把现在的淡出，再换数据；合成的那一两秒里没有声音可断。
      ramp(0, FADE_OUT_MS);
      await sleep(FADE_OUT_MS + 30);
      if (mine !== serial) return;
    }
    if (loopKind !== kind || !loop) {
      loop = loadLoop(kind, dir);
      loopKind = kind;
      position = 0;
    }
    if (mine !== serial) return;
    const output = await ensureRenderer();
    if (mine !== serial) return;
    if (output.state !== audio.AudioState.STATE_RUNNING) {
      await output.setVolume(0);
      await output.start();
    }
    if (mine !== serial) return;
    ramp(volume, FADE_IN_MS);
    post('playing', kind);
  } catch (error) {
    console.warn('[Ambient] play failed:', error);
    if (mine === serial) post('error', kind, `${error}`);
  }
}

async function pause(): Promise<void> {
  const mine = ++serial;
  const output = renderer;
  if (!output || output.state !== audio.AudioState.STATE_RUNNING) return;
  ramp(0, FADE_OUT_MS);
  await sleep(FADE_OUT_MS + 30);
  if (mine !== serial) return;
  try {
    await output.pause();
  } catch (error) {
    console.warn('[Ambient] pause failed:', error);
  }
}

async function stop(): Promise<void> {
  const mine = ++serial;
  const output = renderer;
  if (output && output.state === audio.AudioState.STATE_RUNNING) {
    ramp(0, FADE_OUT_MS);
    await sleep(FADE_OUT_MS + 30);
    if (mine !== serial) return;
  }
  renderer = null;
  loop = null;
  loopKind = '';
  if (output) {
    try {
      if (output.state === audio.AudioState.STATE_RUNNING || output.state === audio.AudioState.STATE_PAUSED) {
        await output.stop();
      }
      await output.release();
    } catch (error) {
      console.warn('[Ambient] release failed:', error);
    }
  }
  if (mine === serial) post('stopped', '');
}

workerPort.onmessage = (event: MessageEvents): void => {
  const request = event.data as AmbientThreadRequest;
  if (request.type === 'volume') {
    volume = Math.max(0, Math.min(1, request.volume ?? 1));
    if (renderer && renderer.state === audio.AudioState.STATE_RUNNING) ramp(volume, request.rampMs ?? 300);
    return;
  }
  if (request.type === 'play') {
    volume = Math.max(0, Math.min(1, request.volume ?? volume));
    play(request.kind ?? 'rain', request.dir ?? '');
    return;
  }
  if (request.type === 'pause') {
    pause();
    return;
  }
  if (request.type === 'stop') stop();
};
