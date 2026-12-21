// 阅读器原生计算（entry/src/main/cpp/reader_native）与 ArkTS 实现的逐字节比对：
// 夜间插图的调暗/反色/自动判断（ReaderNightImagePixels + ReaderNightImage），繁→简（ComicChineseDictionary）。
// 用本机 C++ 编译器把不含 NAPI 的那部分编成命令行工具；没有编译器时跳过。
//
//   node scripts/reader-native-parity-check.mjs [--rounds N]

import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import vm from 'node:vm';
import { projectRoot, readEtsModule } from './lib/ets-module-staging.mjs';

const roundsArg = process.argv.indexOf('--rounds');
const ROUNDS = roundsArg > 0 ? Number(process.argv[roundsArg + 1]) : 40;

const compiler = ['c++', 'g++', 'clang++'].find((name) => spawnSync(name, ['--version']).status === 0);
if (!compiler) {
  console.log('reader-native-parity: 没有 C++ 编译器，跳过');
  process.exit(0);
}

const work = fs.mkdtempSync(path.join(os.tmpdir(), 'reader-native-parity-'));
const nativeDir = path.join(projectRoot, 'entry', 'src', 'main', 'cpp', 'reader_native');
const driver = path.join(work, 'driver');
execFileSync(compiler, ['-std=c++17', '-O2', '-ffp-contract=off', '-Wall', '-Wextra', `-I${nativeDir}`,
  path.join(projectRoot, 'scripts', 'native', 'reader_native_parity.cpp'),
  path.join(nativeDir, 'night_image.cpp'), path.join(nativeDir, 't2s_dictionary.cpp'), '-o', driver],
{ stdio: 'inherit' });

let failures = 0;
function fail(message) {
  failures++;
  console.error(`FAIL ${message}`);
}

// ---------- 夜间插图 ----------

function loadNightImage() {
  const strip = (text) => stripTypeScriptTypes(text.replace(/^import .*$/gm, '').replace(/^export /gm, ''));
  const sandbox = { console };
  vm.createContext(sandbox);
  vm.runInContext(`${strip(readEtsModule('core/reader/ReaderNightImage.ts'))}\nglobalThis.ReaderNightImage = ReaderNightImage;`,
    sandbox);
  vm.runInContext(`${strip(readEtsModule('core/reader/ReaderNightImagePixels.ts'))}
globalThis.ReaderNightImagePixels = ReaderNightImagePixels;`, sandbox);
  return sandbox;
}

const night = loadNightImage();
const MODES = { 1: night.ReaderNightImage.DIM, 2: night.ReaderNightImage.INVERT, 3: night.ReaderNightImage.AUTO };

/** ReaderNightImagePixels.apply（原生不可用时的 ArkTS 路径），另外返回是否做了反色，与原生的返回值比对。 */
function nightJs(bytes, modeCode) {
  const pixels = night.ReaderNightImagePixels;
  const mode = MODES[modeCode];
  const invert = mode === night.ReaderNightImage.INVERT ||
    (mode === night.ReaderNightImage.AUTO && pixels.autoInvert(bytes));
  const check = bytes.slice();
  pixels.apply(bytes, mode);
  if (invert) pixels.invertBgra(check); else pixels.dimBgra(check);
  if (Buffer.compare(Buffer.from(check), Buffer.from(bytes)) !== 0) fail(`night apply() disagrees with invert=${invert}`);
  return invert;
}

let seed = 20261220;
function random() {
  seed = (seed * 1103515245 + 12345) >>> 0;
  return seed / 0x100000000;
}
const randomInt = (limit) => Math.floor(random() * limit);

function makeImage(kind, width, height) {
  const bytes = new Uint8Array(width * height * 4);
  for (let p = 0; p < width * height; p++) {
    const i = p * 4;
    const x = p % width;
    const y = Math.floor(p / width);
    if (kind === 'noise') {
      for (let k = 0; k < 4; k++) bytes[i + k] = randomInt(256);
    } else if (kind === 'lineart') {
      const ink = (x * 7 + y * 3) % 23 === 0 || randomInt(40) === 0;
      const v = ink ? randomInt(60) : 235 + randomInt(21);
      bytes[i] = v; bytes[i + 1] = v; bytes[i + 2] = v; bytes[i + 3] = 255;
    } else if (kind === 'photo') {
      bytes[i] = (x * 255 / Math.max(1, width)) | 0;
      bytes[i + 1] = (y * 255 / Math.max(1, height)) | 0;
      bytes[i + 2] = randomInt(256);
      bytes[i + 3] = 255;
    } else if (kind === 'premultiplied') {
      const alpha = randomInt(4) === 0 ? 0 : randomInt(256);
      for (let k = 0; k < 3; k++) bytes[i + k] = alpha === 0 ? 0 : randomInt(alpha + 1);
      bytes[i + 3] = alpha;
    } else if (kind === 'extremes') {
      for (let k = 0; k < 4; k++) bytes[i + k] = [0, 1, 127, 128, 254, 255][randomInt(6)];
    }
  }
  return bytes;
}

function runNative(args) {
  const result = spawnSync(driver, args, { encoding: 'utf8' });
  if (result.status !== 0) throw new Error(`driver ${args[0]} failed: ${result.stderr}`);
  return result.stdout.trim();
}

let nightCases = 0;
const kinds = ['noise', 'lineart', 'photo', 'premultiplied', 'extremes'];
const sizes = [[0, 0], [1, 1], [3, 2], [7, 1], [13, 11], [64, 48], [257, 129]];
for (let round = 0; round < ROUNDS; round++) {
  for (const kind of kinds) {
    const [width, height] = round < sizes.length ? sizes[round] : [1 + randomInt(300), 1 + randomInt(300)];
    const source = makeImage(kind, width, height);
    // 偶尔多出不满一个像素的尾巴，两边都应该不碰它。
    const tail = round % 5 === 0 ? 1 + randomInt(3) : 0;
    const input = new Uint8Array(source.length + tail);
    input.set(source);
    for (let k = 0; k < tail; k++) input[source.length + k] = randomInt(256);
    for (const mode of [1, 2, 3]) {
      const expected = input.slice();
      const expectedInvert = nightJs(expected, mode);
      const inPath = path.join(work, 'night.in');
      const outPath = path.join(work, 'night.out');
      fs.writeFileSync(inPath, input);
      const nativeInvert = runNative(['night', String(mode), inPath, outPath]) === '1';
      const actual = fs.readFileSync(outPath);
      nightCases++;
      if (nativeInvert !== expectedInvert) {
        fail(`night ${kind} ${width}x${height} mode=${mode} invert ${nativeInvert} != ${expectedInvert}`);
        continue;
      }
      if (Buffer.compare(actual, Buffer.from(expected)) !== 0) {
        const at = actual.findIndex((value, index) => value !== expected[index]);
        fail(`night ${kind} ${width}x${height} mode=${mode} differs at byte ${at}: ${actual[at]} != ${expected[at]}`);
      }
    }
  }
}

// ---------- 繁→简 ----------

const openccDir = path.join(projectRoot, 'harmony-book-ai-engine', 'aiengine', 'src', 'main', 'resources', 'rawfile',
  'opencc');
const { ComicChineseDictionary } = await import(pathToFileURL(path.join(projectRoot, 'harmony-book-ai-engine',
  'aiengine', 'src', 'main', 'ets', 'core', 'reader', 'ComicChineseDictionary.ts')).href);

function encodeParts(parts) {
  const chunks = [];
  const head = Buffer.alloc(4);
  head.writeUInt32LE(parts.length);
  chunks.push(head);
  for (const part of parts) {
    const length = Buffer.alloc(4);
    length.writeUInt32LE(part.length);
    chunks.push(length, Buffer.from(part, 'utf16le'));
  }
  return Buffer.concat(chunks);
}

function decodeParts(buffer) {
  const count = buffer.readUInt32LE(0);
  const parts = [];
  let offset = 4;
  for (let index = 0; index < count; index++) {
    const units = buffer.readUInt32LE(offset);
    offset += 4;
    parts.push(buffer.subarray(offset, offset + units * 2).toString('utf16le'));
    offset += units * 2;
  }
  return parts;
}

function compareT2s(label, characters, phrases, texts) {
  const dictionary = new ComicChineseDictionary(characters, phrases);
  const charsPath = path.join(work, 'chars.u16');
  const phrasesPath = path.join(work, 'phrases.u16');
  const inPath = path.join(work, 't2s.in');
  const outPath = path.join(work, 't2s.out');
  fs.writeFileSync(charsPath, Buffer.from(characters, 'utf16le'));
  fs.writeFileSync(phrasesPath, Buffer.from(phrases, 'utf16le'));
  fs.writeFileSync(inPath, encodeParts(texts));
  const summary = runNative(['t2s', charsPath, phrasesPath, inPath, outPath]).split(' ').map(Number);
  if (summary[0] !== dictionary.entries.size || summary[1] !== dictionary.maxLength) {
    fail(`t2s ${label} dictionary ${summary.join('/')} != ${dictionary.entries.size}/${dictionary.maxLength}`);
  }
  const actual = decodeParts(fs.readFileSync(outPath));
  let differing = 0;
  texts.forEach((text, index) => {
    const expected = dictionary.convertSameLength(text);
    if (actual[index] !== expected) {
      differing++;
      if (differing <= 3) fail(`t2s ${label} text #${index} differs: ${JSON.stringify(text.slice(0, 40))}`);
    }
  });
  if (differing > 3) fail(`t2s ${label}: ${differing} texts differ in total`);
  return texts.length;
}

const characters = new TextDecoder('utf-8').decode(fs.readFileSync(path.join(openccDir, 'TSCharacters.txt')));
const phrases = new TextDecoder('utf-8').decode(fs.readFileSync(path.join(openccDir, 'TSPhrases.txt')));
const keys = [];
for (const raw of [characters, phrases]) {
  for (const line of raw.split(/\r?\n/)) {
    const tab = line.indexOf('\t');
    if (tab > 0) keys.push(line.substring(0, tab));
  }
}
const noise = ['，', '。', '\n', '\u3000', ' ', 'a', 'Z', '1', '😀', '𠀀', '\uD800', '\uDC00', '中', '国', '的'];
function makeText(length) {
  let text = '';
  while (text.length < length) {
    const roll = randomInt(10);
    if (roll < 6) text += keys[randomInt(keys.length)];
    else if (roll < 8) text += noise[randomInt(noise.length)];
    else text += String.fromCharCode(0x4E00 + randomInt(0x9FFF - 0x4E00));
  }
  return text;
}

let t2sTexts = 0;
const texts = ['', ...keys, keys.join(''), keys.slice().reverse().join('\n')];
for (let round = 0; round < ROUNDS * 25; round++) texts.push(makeText(1 + randomInt(400)));
t2sTexts += compareT2s('opencc', characters, phrases, texts);

// 解析边界：\r\n、注释、行首 Tab、候选前后的空白（含全角空格、BOM）、多个候选、后面覆盖前面的同名条目。
const extra = [
  '# 注释\tX', '\t空键', '測\t测', '測\t\u3000侧  测', '雙行\r', '後\t后', '後\t\uFEFF後 后', '尾巴\t\u2003尾 末\r',
  '長句子測試\t长句子测试 长', '空候選\t   ', '單\t单\u00A0', '𠀀\t丁', '甲乙\t甲',
].join('\r\n');
const synthetic = characters + '\n' + extra;
const syntheticTexts = ['測後尾巴長句子測試雙行空候選單𠀀甲乙', '後後後', '長句子測', ...extra.split(/\r?\n/)];
for (let round = 0; round < ROUNDS; round++) syntheticTexts.push(makeText(200) + '長句子測試後尾巴甲乙');
t2sTexts += compareT2s('synthetic', synthetic, extra + '\r\n', syntheticTexts);

console.log(`reader-native-parity: night ${nightCases} cases, t2s ${t2sTexts} texts, ${failures} failures`);
fs.rmSync(work, { recursive: true, force: true });
process.exit(failures === 0 ? 0 : 1);
