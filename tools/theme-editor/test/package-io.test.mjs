// 编辑器包读写的往返测试：手写包、应用导出的方案包、带错误的包，以及导出后再用应用格式层解码。
// npm test（node --experimental-strip-types --test test/）
import assert from 'node:assert/strict';
import test from 'node:test';
import { zipSync, strToU8, strFromU8 } from 'fflate';
import { createHash } from 'node:crypto';
import * as io from '../src/core/packageIo.ts';

const json = (value) => strToU8(JSON.stringify(value));

function png(width, height) {
  const b = new Uint8Array(33);
  b.set([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52]);
  new DataView(b.buffer).setUint32(16, width);
  new DataView(b.buffer).setUint32(20, height);
  return b;
}

function jpg(width, height, seed = 0) {
  return new Uint8Array([0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, seed, 0xFF, 0xC0, 0, 17, 8, height >> 8, height & 255, width >> 8, width & 255, 3, 0, 0]);
}

const svg = (body = '<path d="M0 0h24v24H0z"/>', box = '0 0 24 24') =>
  strToU8(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}">${body}</svg>`);

function handWritten() {
  return {
    'night-garden/manifest.json': json({
      format: 'qytheme', formatVersion: 2, packageId: 'night-garden', name: '夜花园', author: '小明', version: '1.0',
      baseTheme: 'plain-default', requires: ['custom-scheme-v1', 'theme-parts-v1']
    }),
    'night-garden/theme.json': json({
      parts: {
        light: {
          colors: { pageColor: '#F6F3EC', accentColor: '#2F6B5F' },
          reader: { backgroundColor: '#FBF7EE', textColor: '#2F2A22', contentTone: 'light', backgroundMode: 'ornaments',
            leading: 'assets/tl.svg', trailing: 'assets/br.svg' },
          emphasis: { mode: 'bubble', color: '#DDEFE8', textColor: '#1F4A40' }
        },
        dark: { reader: { backgroundColor: '#141917', backgroundMode: 'image', image: 'assets/dark.jpg', imageFit: 'contain' } },
        ttsPanel: { light: { artwork: 'assets/tts.svg', skyColor: '#D9EDE5', surfaceColor: '#F4F7F5', glowColor: '#2E2F6B5F' } },
        navigation: { bookshelf: 'assets/n1.svg', explore: 'assets/n2.svg', search: 'assets/n3.svg', mine: 'assets/n4.svg' },
        book: { covers: ['assets/c1.jpg', 'assets/c2.png'], shelfFrame: 'assets/frame.svg' },
        startup: { light: { image: 'assets/start.jpg', title: '夜花园', subtitle: '月下翻页' } },
        bubble: { cap: 'assets/cap.svg' },
        homeBackdrop: { light: 'assets/home.jpg' },
        logo: 'assets/logo.svg',
        radius: { card: 14, button: 22 }
      }
    }),
    'night-garden/assets/tl.svg': svg('<circle cx="9" cy="9" r="9"/>', '0 0 480 480'),
    'night-garden/assets/br.svg': svg('<circle cx="20" cy="20" r="9"/>', '0 0 480 480'),
    'night-garden/assets/dark.jpg': jpg(1080, 2340),
    'night-garden/assets/tts.svg': svg('<rect width="720" height="520"/>', '0 0 720 520'),
    'night-garden/assets/n1.svg': svg(), 'night-garden/assets/n2.svg': svg('<path d="M1 1h2v2z"/>'),
    'night-garden/assets/n3.svg': svg('<path d="M2 2h2v2z"/>'), 'night-garden/assets/n4.svg': svg('<path d="M3 3h2v2z"/>'),
    'night-garden/assets/c1.jpg': jpg(450, 660, 1), 'night-garden/assets/c2.png': png(450, 660),
    'night-garden/assets/frame.svg': svg('<rect x="2" y="2" width="446" height="656" fill="none" stroke="#000"/>', '0 0 450 660'),
    'night-garden/assets/start.jpg': jpg(841, 1870, 2),
    'night-garden/assets/home.jpg': jpg(1080, 1350, 3),
    'night-garden/assets/cap.svg': svg('<circle cx="8" cy="8" r="8"/>', '0 0 16 16'),
    'night-garden/assets/logo.svg': svg('<circle cx="32" cy="32" r="30"/>', '0 0 64 64')
  };
}

test('animated GIF and WebP are told apart from still ones', () => {
  // 最小 GIF：头 + 逻辑屏幕描述（无全局色表）+ 若干帧（图像描述 + LZW 码长 + 一个数据子块）+ 结尾。
  const frame = [0x21, 0xF9, 4, 0, 10, 0, 0, 0, 0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 0x01, 0];
  const gif = (frames) => new Uint8Array([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 1, 0, 1, 0, 0, 0, 0,
    ...Array.from({ length: frames }, () => frame).flat(), 0x3B]);
  assert.equal(io.isAnimatedImage(gif(1), 'gif'), false);
  assert.equal(io.isAnimatedImage(gif(3), 'gif'), true);
  const webp = (flags) => {
    const b = new Uint8Array(30);
    b.set([0x52, 0x49, 0x46, 0x46, 22, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x58, 10, 0, 0, 0, flags]);
    return b;
  };
  assert.equal(io.isAnimatedImage(webp(0x02), 'webp'), true);
  assert.equal(io.isAnimatedImage(webp(0x10), 'webp'), false);
  assert.equal(io.isAnimatedImage(jpg(10, 10), 'jpg'), false);
});

test('image sizes come from file headers', () => {
  assert.deepEqual(io.imageSize(png(450, 660), 'png'), { width: 450, height: 660 });
  assert.deepEqual(io.imageSize(jpg(841, 1870), 'jpg'), { width: 841, height: 1870 });
  assert.deepEqual(io.imageSize(svg('', '0 0 720 520'), 'svg'), { width: 720, height: 520 });
});

test('a hand-written package opens strictly and survives export', async () => {
  const files = io.readZip(zipSync(handWritten()));
  const loaded = await io.loadProject(files);
  assert.deepEqual(loaded.problems, []);
  const p = loaded.project;
  assert.equal(p.manifest.packageId, 'night-garden');
  assert.equal(p.parts.light.reader.leading, 'assets/tl.svg');
  assert.deepEqual(p.parts.book.covers, ['assets/c1.jpg', 'assets/c2.png']);
  assert.equal(p.parts.homeBackdrop.light, 'assets/home.jpg');
  assert.equal(p.assets.get('assets/c2.png').width, 450);
  assert.equal(p.assets.size, 15);

  const zip = await io.exportZip(p);
  const again = await io.loadProject(io.readZip(zip));
  assert.deepEqual(again.problems, []);
  assert.deepEqual(io.normalizedParts(again.project.parts), io.normalizedParts(p.parts));
  const manifest = JSON.parse(strFromU8(io.readZip(zip).get('manifest.json')));
  assert.deepEqual(manifest.requires, ['custom-scheme-v1', 'theme-parts-v1']);
  assert.equal(manifest.assets.length, 15);
  assert.equal(manifest.assets[0].sha256.length, 64);
});

test('switching background mode drops the other mode\'s images from the export', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.parts.light.reader.backgroundMode = 'none';
  const files = await io.exportFiles(project);
  assert.equal(files.has('assets/tl.svg'), false);
  const theme = JSON.parse(strFromU8(files.get('theme.json')));
  assert.equal(theme.parts.light.reader.leading, undefined);
  assert.equal(theme.parts.light.reader.backgroundMode, 'none');
});

test('display areas for animated images survive export and follow their image', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  const area = (image) => ({ image, x: 10, y: 20, width: 300, height: 440, imageWidth: 450, imageHeight: 660 });
  theme.parts.book.coverCrops = [area('assets/c2.png')];
  theme.parts.book.shelfFolder = 'assets/c1.jpg';
  theme.parts.book.shelfFolderCrop = area('assets/c1.jpg');
  theme.parts.homeBackdrop.lightCrop = { image: 'assets/home.jpg', x: 0, y: 100, width: 1080, height: 1250, imageWidth: 1080, imageHeight: 1350 };
  entries['night-garden/theme.json'] = json(theme);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.deepEqual(project.parts.book.coverCrops, [area('assets/c2.png')]);
  assert.equal(project.parts.homeBackdrop.lightCrop.y, 100);

  let parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.book.coverCrops, [area('assets/c2.png')]);
  assert.deepEqual(parts.book.shelfFolderCrop, area('assets/c1.jpg'));
  assert.equal(parts.homeBackdrop.lightCrop.height, 1250);

  // 换掉或删掉那张图后，它的区域不再写进包，也不会把旧图带进去。
  project.parts.book.covers = ['assets/c1.jpg'];
  project.parts.book.shelfFolder = 'assets/start.jpg';
  project.parts.homeBackdrop.light = 'assets/start.jpg';
  const files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.book.coverCrops, undefined);
  assert.equal(parts.book.shelfFolderCrop, undefined);
  assert.equal(parts.homeBackdrop.lightCrop, undefined);
  assert.equal(files.has('assets/c2.png'), false);
});

test('dark covers are a separate optional list with their own display areas', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  const area = (image) => ({ image, x: 10, y: 20, width: 300, height: 440, imageWidth: 450, imageHeight: 660 });
  theme.parts.book.coversDark = ['assets/d1.jpg', 'assets/c2.png'];
  theme.parts.book.coverCropsDark = [area('assets/d1.jpg')];
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/d1.jpg'] = jpg(450, 660, 9);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.deepEqual(project.parts.book.covers, ['assets/c1.jpg', 'assets/c2.png']);
  assert.deepEqual(project.parts.book.coversDark, ['assets/d1.jpg', 'assets/c2.png']);

  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.book.coversDark, ['assets/d1.jpg', 'assets/c2.png']);
  assert.deepEqual(parts.book.coverCropsDark, [area('assets/d1.jpg')]);
  assert.equal(files.has('assets/d1.jpg'), true);

  // 删掉深色那张图后，它的区域和文件都不再进包；清空深色那套就回到老主题包的写法。
  project.parts.book.coversDark = ['assets/c2.png'];
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.book.coverCropsDark, undefined);
  assert.equal(files.has('assets/d1.jpg'), false);
  project.parts.book.coversDark = [];
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.equal(parts.book.coversDark, undefined);
  assert.deepEqual(parts.book.covers, ['assets/c1.jpg', 'assets/c2.png']);
});

test('a package with only dark covers is written as plain covers for older apps', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.parts.book.coversDark = project.parts.book.covers;
  project.parts.book.covers = [];
  project.parts.book.shelfFolderDark = 'assets/start.jpg';
  const parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.book.covers, ['assets/c1.jpg', 'assets/c2.png']);
  assert.equal(parts.book.coversDark, undefined);
  assert.equal(parts.book.shelfFolder, 'assets/start.jpg');
  assert.equal(parts.book.shelfFolderDark, undefined);
});

test('more than 8 covers export with the feature flag older apps need to see', async () => {
  const entries = handWritten();
  for (let i = 0; i < 32; i++) entries[`night-garden/assets/k${i}.jpg`] = jpg(450, 660, 20 + i);
  const { project } = await io.loadProject(io.readZip(zipSync(entries)));
  const requiresOf = async () => JSON.parse(strFromU8((await io.exportFiles(project)).get('manifest.json'))).requires;
  assert.equal(io.MAX_COVERS, 32);
  // 8 张以内和以前一样，不多声明；深色那套旧版本应用不读，放满也不用声明。
  project.parts.book.covers = Array.from({ length: 8 }, (_, i) => `assets/k${i}.jpg`);
  project.parts.book.coversDark = Array.from({ length: 16 }, (_, i) => `assets/k${i}.jpg`);
  assert.equal((await requiresOf()).includes('book-covers-16-v1'), false);
  project.parts.book.covers = Array.from({ length: 16 }, (_, i) => `assets/k${i}.jpg`);
  assert.equal((await requiresOf()).includes('book-covers-16-v1'), true);
  const again = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.book.covers.length, 16);
  // 只填了深色那套时它会写成 covers，超过 8 张同样要声明。
  project.parts.book.covers = [];
  assert.equal((await requiresOf()).includes('book-covers-16-v1'), true);
  assert.equal((await requiresOf()).includes('book-covers-32-v1'), false);
  // 任一套超过 16 张要多声明 book-covers-32-v1（只认得 16 张的版本两套都查），深色那套也算。
  project.parts.book.covers = Array.from({ length: 8 }, (_, i) => `assets/k${i}.jpg`);
  project.parts.book.coversDark = Array.from({ length: 17 }, (_, i) => `assets/k${i}.jpg`);
  assert.equal((await requiresOf()).includes('book-covers-32-v1'), true);
  project.parts.book.covers = Array.from({ length: 32 }, (_, i) => `assets/k${i}.jpg`);
  project.parts.book.coversDark = Array.from({ length: 32 }, (_, i) => `assets/k${31 - i}.jpg`);
  const requires32 = await requiresOf();
  assert.equal(requires32.includes('book-covers-16-v1') && requires32.includes('book-covers-32-v1'), true);
  const full = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(full.problems, []);
  assert.equal(full.project.parts.book.covers.length, 32);
  assert.equal(full.project.parts.book.coversDark.length, 32);
  // 一套超过 32 张导出时由格式层拦下。
  project.parts.book.covers = Array.from({ length: 33 }, (_, i) => `assets/k${i % 32}.jpg`);
  await assert.rejects(io.exportFiles(project).then((files) => io.verifyFiles(files)), /最多 32 张/);
});

test('the dark folder illustration is optional and keeps its own display area', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  const area = (image) => ({ image, x: 10, y: 20, width: 300, height: 440, imageWidth: 450, imageHeight: 660 });
  theme.parts.book.shelfFolder = 'assets/c1.jpg';
  theme.parts.book.shelfFolderDark = 'assets/fd.jpg';
  theme.parts.book.shelfFolderCropDark = area('assets/fd.jpg');
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/fd.jpg'] = jpg(450, 660, 8);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.book.shelfFolderDark, 'assets/fd.jpg');

  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.book.shelfFolder, 'assets/c1.jpg');
  assert.equal(parts.book.shelfFolderDark, 'assets/fd.jpg');
  assert.deepEqual(parts.book.shelfFolderCropDark, area('assets/fd.jpg'));

  // 换掉深色那张后旧区域不再写进包；移除后回到老主题包的写法，文件也不再进包。
  project.parts.book.shelfFolderDark = 'assets/c2.png';
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.equal(parts.book.shelfFolderCropDark, undefined);
  project.parts.book.shelfFolderDark = '';
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.book.shelfFolderDark, undefined);
  assert.equal(files.has('assets/fd.jpg'), false);
});

test('shelf layouts can each carry their own backdrop next to the shared one', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  const area = (image) => ({ image, x: 0, y: 100, width: 1080, height: 1250, imageWidth: 1080, imageHeight: 1350 });
  theme.parts.shelfBackdrop = {
    companion: { light: 'assets/sc.jpg', dark: 'assets/home.jpg', lightCrop: area('assets/sc.jpg') },
    compact: { dark: 'assets/sc.jpg' }
  };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/sc.jpg'] = jpg(1080, 1350, 7);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.shelfBackdrop.companion.light, 'assets/sc.jpg');
  assert.equal(project.parts.shelfBackdrop.compact.dark, 'assets/sc.jpg');
  assert.equal(project.parts.homeBackdrop.light, 'assets/home.jpg');

  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.shelfBackdrop.companion, { light: 'assets/sc.jpg', dark: 'assets/home.jpg', lightCrop: area('assets/sc.jpg') });
  assert.deepEqual(parts.shelfBackdrop.compact, { dark: 'assets/sc.jpg' });
  assert.equal(parts.homeBackdrop.light, 'assets/home.jpg', 'the shared backdrop stays where older apps read it');

  // 只配布局专属图、不配通用背景也能导出；换图后旧区域不再写进包，全部移除后这一节和文件都不进包。
  project.parts.homeBackdrop = {};
  project.parts.shelfBackdrop.companion.light = 'assets/start.jpg';
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.homeBackdrop, undefined);
  assert.equal(parts.shelfBackdrop.companion.lightCrop, undefined);
  project.parts.shelfBackdrop = { companion: { light: '', dark: '' }, compact: {} };
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.shelfBackdrop, undefined);
  assert.equal(files.has('assets/sc.jpg'), false);
});

test('bookcase ornaments round-trip, fill in defaults and drop items without an image', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.shelfOrnaments = { items: [
    { id: 'jar', name: '萤火罐', image: 'assets/jar.png', imageDark: 'assets/jar-dark.png', height: 70, effect: 'hop', dimInDark: false },
    { id: 'owl', image: 'assets/owl.png', height: 400 }
  ] };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/jar.png'] = png(46, 66);
  entries['night-garden/assets/jar-dark.png'] = png(46, 67);
  entries['night-garden/assets/owl.png'] = png(40, 58);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.shelfOrnaments.items.length, 2);

  // 没有图的一件（编辑器里点了“移除”）不进包；高度夹到 40–130，没写的动效、调暗按缺省补齐。
  project.parts.shelfOrnaments.items.push({ id: 'o3', name: '空的', image: '' });
  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.shelfOrnaments.items, [
    { id: 'jar', name: '萤火罐', image: 'assets/jar.png', imageDark: 'assets/jar-dark.png', height: 70, effect: 'hop', dimInDark: false },
    { id: 'owl', image: 'assets/owl.png', height: 130, effect: 'sway', dimInDark: true }
  ]);
  assert.equal(files.has('assets/jar-dark.png'), true);

  project.parts.shelfOrnaments.items = [];
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.shelfOrnaments, undefined);
  assert.equal(files.has('assets/jar.png'), false);
});

test('progress bar keeps how each track image is laid out, and drops it together with the image', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.progressBar = { trackImage: {
    fill: 'assets/bread.png', fillStretch: { left: 0.32, right: 0 },
    rest: 'assets/half.png', restStretch: { left: 0, right: 0.25, repeat: 'round' }, height: 18
  } };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/bread.png'] = png(120, 40);
  entries['night-garden/assets/half.png'] = png(110, 40);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  let parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.progressBar, theme.parts.progressBar);

  // 编辑器里改回“重复图案”写空串；移掉图时设置留在字段里也不导出。
  project.parts.progressBar.trackImage.fillStretch = '';
  project.parts.progressBar.trackImage.rest = '';
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.progressBar, { trackImage: { fill: 'assets/bread.png', height: 18 } });
  project.parts.progressBar.trackImage.fill = '';
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.equal(parts.progressBar, undefined);
});

test('single-track layout is written only while it applies, with ends that follow the dark upper layer', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.progressBar = { trackImage: {
    fill: 'assets/bread.png', layout: 'layers', layersStretch: { left: 0.06, right: 0.08 }, under: true, height: 18
  } };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/bread.png'] = png(1500, 100);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  const exported = async () => JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts.progressBar;
  assert.deepEqual(await exported(), theme.parts.progressBar);

  // 编辑器下拉写的是字符串；没有深色上层时深色两端不写。
  const image = project.parts.progressBar.trackImage;
  Object.assign(image, { under: 'true', layersDarkStretch: { left: 0.2, right: 0.2 } });
  assert.deepEqual(await exported(), theme.parts.progressBar);
  image.under = '';
  image.layersStretch = '';
  assert.deepEqual(await exported(), { trackImage: { fill: 'assets/bread.png', layout: 'layers', height: 18 } });

  // 左右拼接不留单轨道的几项；图都移掉就整节不写。
  Object.assign(image, { layout: 'split', under: 'true', layersStretch: { left: 0.1, right: 0.1 } });
  assert.deepEqual(await exported(), { trackImage: { fill: 'assets/bread.png', height: 18 } });
  Object.assign(image, { layout: 'layers', fill: '' });
  assert.equal(await exported(), undefined);
});

test('progress bar drops blank fields, writes lift only when off and disappears when empty', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.progressBar = {
    track: { thickness: 6, fill: '#2F6B5A', fillEnd: '#B8923A' },
    thumb: { image: 'assets/moon.png', size: 30 },
    trackImage: { fill: 'assets/vine.png', height: 16 }
  };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/moon.png'] = png(30, 30);
  entries['night-garden/assets/vine.png'] = png(48, 16);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);

  // 编辑器里清空的项是空串，“不动”是下拉框的 'false'；只剩大小、高度的块不写。
  project.parts.progressBar.track.rest = '';
  project.parts.progressBar.thumb.lift = 'false';
  project.parts.progressBar.trackImage.fill = '';
  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.progressBar, {
    track: { thickness: 6, fill: '#2F6B5A', fillEnd: '#B8923A' },
    thumb: { image: 'assets/moon.png', size: 30, lift: false }
  });
  assert.equal(files.has('assets/vine.png'), false);

  project.parts.progressBar = { track: {}, thumb: { lift: '' }, trackImage: { height: 12 } };
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.progressBar, undefined);
  assert.equal(files.has('assets/moon.png'), false);
});

test('bookcase ornaments reject SVG, duplicate ids and more than twelve items like the app would', async () => {
  const load = async (items, extra = {}) => {
    const entries = handWritten();
    const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
    theme.parts.shelfOrnaments = { items };
    entries['night-garden/theme.json'] = json(theme);
    entries['night-garden/assets/jar.png'] = png(46, 66);
    Object.assign(entries, extra);
    return (await io.loadProject(io.readZip(zipSync(entries)))).problems;
  };
  assert.notDeepEqual(await load([{ id: 'logo', image: 'assets/logo.svg' }]), []);
  assert.notDeepEqual(await load([{ id: 'a', image: 'assets/jar.png' }, { id: 'a', image: 'assets/jar.png' }]), []);
  assert.notDeepEqual(await load([{ id: 'Bad Id', image: 'assets/jar.png' }]), []);
  assert.notDeepEqual(await load(Array.from({ length: 13 }, (_, i) => ({ id: `o${i}`, image: 'assets/jar.png' }))), []);
  assert.deepEqual(await load([{ id: 'a', image: 'assets/jar.png' }]), []);
});

test('a shelf-wide backdrop (shelfBackdrop.all) round-trips beside the per-layout ones', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.shelfBackdrop = { all: { light: 'assets/tall.jpg', dark: 'assets/tall.jpg' }, tile: { light: 'assets/home.jpg' } };
  theme.parts.shelfBackdropDisplay = { mode: 'full', fit: 'cover', position: 40, gap: 'blur', lightWash: 24, darkWash: 40, blur: 0 };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/tall.jpg'] = jpg(1080, 2400, 9);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.shelfBackdrop.all.light, 'assets/tall.jpg');

  const files = await io.exportFiles(project);
  const parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.shelfBackdrop.all, { light: 'assets/tall.jpg', dark: 'assets/tall.jpg' });
  assert.deepEqual(parts.shelfBackdrop.tile, { light: 'assets/home.jpg' });
  assert.equal(files.has('assets/tall.jpg'), true);
});

test('a color backdrop for one mode only is edited as "only" and exported as darkOnly', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  const dark = { color: '#212820', texture: 'twill', strength: 50 };
  theme.parts.shelfBackdropFill = { darkOnly: dark };
  entries['night-garden/theme.json'] = json(theme);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.deepEqual(project.parts.shelfBackdropFill, { only: 'dark', dark });

  // 另一种模式留着的颜色不写进包；改回都用时两种都写。
  project.parts.shelfBackdropFill.light = { color: '#F3EEE4', texture: '' };
  let parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.shelfBackdropFill, { darkOnly: dark });
  project.parts.shelfBackdropFill.only = '';
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.shelfBackdropFill, { light: { color: '#F3EEE4' }, dark });
  // 选了“用在”但没设颜色：什么都不写。
  project.parts.shelfBackdropFill = { only: 'dark' };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.equal('shelfBackdropFill' in parts, false);
});

test('a full-screen shelf backdrop setting round-trips and is dropped when set back to the top', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.shelfBackdropDisplay = { mode: 'full', fit: 'contain', position: 30, gap: 'color', lightWash: 20, darkWash: 60, blur: 4 };
  entries['night-garden/theme.json'] = json(theme);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);

  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.shelfBackdropDisplay,
    { mode: 'full', fit: 'contain', position: 30, gap: 'color', lightWash: 20, darkWash: 60, blur: 4 });

  // 编辑器下拉存的是字符串、滑条清空后是空串：导出时按应用的规则补成缺省值。
  project.parts.shelfBackdropDisplay = { mode: 'full', fit: '', position: '', gap: '', lightWash: 95, darkWash: '' };
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.shelfBackdropDisplay,
    { mode: 'full', fit: 'cover', position: 50, gap: 'blur', lightWash: 80, darkWash: 45, blur: 0 });

  project.parts.shelfBackdropDisplay.mode = '';
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.shelfBackdropDisplay, undefined, 'top is the default and is not written');
});

test('a display area outside its image is rejected like the app would', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.book.coverCrops = [{ image: 'assets/c2.png', x: 300, y: 0, width: 300, height: 440, imageWidth: 450, imageHeight: 660 }];
  entries['night-garden/theme.json'] = json(theme);
  const { problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.equal(problems.some((problem) => String(problem.message || problem).includes('coverCrops')), true);
});

test('navigation takes bitmap icons, selected icons and an icons-only bar', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.navigation.explore = 'assets/n2.png';
  theme.parts.navigation.bookshelfSelected = 'assets/n1on.png';
  theme.parts.navigation.labels = 'hidden';
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/n2.png'] = png(96, 96);
  entries['night-garden/assets/n1on.png'] = png(96, 97);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.navigation.explore, 'assets/n2.png');
  assert.equal(project.parts.navigation.bookshelfSelected, 'assets/n1on.png');
  assert.equal(project.parts.navigation.labels, 'hidden');

  const files = await io.exportFiles(project);
  assert.equal(files.has('assets/n1on.png'), true);
  const nav = JSON.parse(strFromU8(files.get('theme.json'))).parts.navigation;
  assert.equal(nav.bookshelfSelected, 'assets/n1on.png');
  assert.equal(nav.labels, 'hidden');
  assert.equal(nav.exploreSelected, undefined);
});

test('navigation keeps the optional listen and footprint tab icons', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.navigation.listen = 'assets/n5.svg';
  theme.parts.navigation.footprintSelected = 'assets/n6.png';
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/n5.svg'] = strToU8('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M4 4h16v16H4z"/></svg>');
  entries['night-garden/assets/n6.png'] = png(96, 96);
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.navigation.listen, 'assets/n5.svg');
  assert.equal(project.parts.navigation.footprintSelected, 'assets/n6.png');

  const files = await io.exportFiles(project);
  assert.equal(files.has('assets/n5.svg'), true);
  assert.equal(files.has('assets/n6.png'), true);
  const nav = JSON.parse(strFromU8(files.get('theme.json'))).parts.navigation;
  assert.equal(nav.listen, 'assets/n5.svg');
  assert.equal(nav.footprintSelected, 'assets/n6.png');
  assert.equal(nav.footprint, undefined);
});

test('navigation with only hub and plugin tab icons exports as a partial navigation and round-trips', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.navigation = {
    hub: 'assets/n5.svg',
    plugins: { 'io.example.radio': { icon: 'assets/n6.png' }, 'io.example.radio:night': { iconSelected: 'assets/n5.svg' } }
  };
  theme.parts.navigationDark = { plugins: { 'io.example.radio': { icon: 'assets/n7.svg' } } };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/assets/n5.svg'] = svg('<path d="M4 4h16v16H4z"/>');
  entries['night-garden/assets/n6.png'] = png(96, 96);
  entries['night-garden/assets/n7.svg'] = svg('<path d="M5 5h14v14H5z"/>');
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.parts.navigation.hub, 'assets/n5.svg');
  assert.equal(project.parts.navigation.plugins['io.example.radio'].icon, 'assets/n6.png');

  // 新加一个还没上传图标的键：导出时不写。
  project.parts.navigation.plugins['io.example.empty'] = {};
  const zip = await io.exportZip(project);
  const files = io.readZip(zip);
  const manifest = JSON.parse(strFromU8(files.get('manifest.json')));
  assert.ok(manifest.requires.includes('navigation-partial-v1'), 'a navigation without the three base icons needs the feature');
  const parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.equal(parts.navigation.bookshelf, undefined);
  assert.equal(parts.navigation.hub, 'assets/n5.svg');
  assert.deepEqual(Object.keys(parts.navigation.plugins).sort(), ['io.example.radio', 'io.example.radio:night']);
  assert.equal(parts.navigationDark.plugins['io.example.radio'].icon, 'assets/n7.svg');
  for (const path of ['assets/n5.svg', 'assets/n6.png', 'assets/n7.svg']) assert.equal(files.has(path), true, path);

  const again = await io.loadProject(files);
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.navigationDark.plugins['io.example.radio'].icon, 'assets/n7.svg');

  // 补齐书架、发现、我的后不再需要声明。
  project.parts.navigation.bookshelf = 'assets/n1.svg';
  project.parts.navigation.explore = 'assets/n2.svg';
  project.parts.navigation.mine = 'assets/n4.svg';
  const full = JSON.parse(strFromU8((await io.exportFiles(project)).get('manifest.json')));
  assert.ok(!full.requires.includes('navigation-partial-v1'));
});

test('navigation rejects malformed plugin tab icon keys', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.navigation.plugins = { 'Bad Key': { icon: 'assets/n1.svg' } };
  entries['night-garden/theme.json'] = json(theme);
  const { problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.ok(problems.length > 0, 'an invalid plugin key must be reported');
});

test('export fills the legacy search icon from explore for older apps', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.parts.navigation.search = '';
  const files = await io.exportFiles(project);
  const nav = JSON.parse(strFromU8(files.get('theme.json'))).parts.navigation;
  assert.equal(nav.search, nav.explore);
  assert.equal(files.has('assets/n3.svg'), false);
});

test('export reports the same errors the app would', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.parts.navigation.mine = '';
  await assert.rejects(io.exportFiles(project), /parts\.navigation 需要 bookshelf、explore、mine/);
  project.parts.navigation.mine = 'assets/n4.svg';
  // 只有一角的角饰照样能导出，清单自动声明 reader-single-corner-v1；两角都空才报错。
  project.parts.light.reader.trailing = '';
  project.parts.light.reader.leadingScale = 1.4;
  project.parts.light.reader.trailingScale = 1;
  // 边距 0 是贴边要写出去，1 是默认不写。
  project.parts.light.reader.leadingInset = 0;
  project.parts.light.reader.trailingInset = 1;
  const single = await io.exportFiles(project);
  assert.ok(JSON.parse(strFromU8(single.get('manifest.json'))).requires.includes('reader-single-corner-v1'));
  const singleReader = JSON.parse(strFromU8(single.get('theme.json'))).parts.light.reader;
  assert.equal(singleReader.leadingScale, 1.4);
  assert.equal('trailingScale' in singleReader, false);
  assert.equal(singleReader.leadingInset, 0);
  assert.equal('trailingInset' in singleReader, false);
  const leading = project.parts.light.reader.leading;
  project.parts.light.reader.leading = '';
  await assert.rejects(io.exportFiles(project), /至少要有 leading 或 trailing/);
  project.parts.light.reader.leading = leading;
  project.parts.light.reader.trailing = 'assets/br.svg';
  delete project.parts.light.reader.leadingScale;
  delete project.parts.light.reader.trailingScale;
  delete project.parts.light.reader.leadingInset;
  delete project.parts.light.reader.trailingInset;
  const both = await io.exportFiles(project);
  assert.ok(!JSON.parse(strFromU8(both.get('manifest.json'))).requires.includes('reader-single-corner-v1'));
  project.manifest.packageId = 'bad id';
  await assert.rejects(io.exportFiles(project), /packageId/);
});

test('a broken package still opens so it can be fixed', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.parts.light.colors.pageColor = 'red';
  entries['night-garden/theme.json'] = json(theme);
  const loaded = await io.loadProject(io.readZip(zipSync(entries)));
  assert.equal(loaded.problems.length, 1);
  assert.match(loaded.problems[0], /pageColor 不是合法的颜色/);
  assert.equal(loaded.project.parts.light.reader.trailing, 'assets/br.svg');
  loaded.project.parts.light.colors.pageColor = '#F6F3EC';
  await io.exportFiles(loaded.project);
});

test('an app-exported scheme keeps settings, layout, emphasis and fonts', async () => {
  const startup = jpg(841, 1870, 7);
  const font = new Uint8Array([0x00, 0x01, 0x00, 0x00, 1, 2, 3, 4, 5, 6, 7, 8]);
  const sha = (b) => createHash('sha256').update(b).digest('hex');
  const startupId = sha(startup).substring(0, 24);
  const fontId = sha(font).substring(0, 24);
  const entries = {
    'manifest.json': json({
      format: 'qytheme', formatVersion: 1, packageId: '', name: '我的方案', author: '', exportedAt: 1, appVersion: '4.4',
      requires: ['custom-scheme-v1', 'reader-layout-v1', 'emphasis-rules-v3', 'fonts-v1', 'scheme-overrides-v1'],
      assets: [
        { id: startupId, path: `assets/${startupId}.jpg`, kind: 'image', size: startup.length, sha256: sha(startup) },
        { id: fontId, path: `assets/${fontId}.ttf`, kind: 'font', size: font.length, sha256: sha(font), name: '霞鹜' }
      ]
    }),
    'theme.json': json({
      settings: { customBaseThemeId: 'warm-paper', customLightStartupImagePath: `qytheme-asset:${startupId}`,
        customLightSources: { paletteThemeId: 'forest-mist' }, customLightPalette: { pageColor: '#FFFFFF' } },
      layout: { fontSize: 21, lineHeight: 14, bodyFontFamily: 'lxgw' },
      emphasis: { enabled: true, rules: [{ id: 1, pattern: '“[^”]*”' }] },
      fonts: [{ family: 'lxgw', name: '霞鹜', assetId: fontId }]
    }),
    [`assets/${startupId}.jpg`]: startup,
    [`assets/${fontId}.ttf`]: font
  };
  const loaded = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(loaded.problems, []);
  const p = loaded.project;
  assert.equal(p.sourceFormatVersion, 1);
  assert.match(p.manifest.packageId, /^custom-[0-9a-f]{8}$/);
  assert.equal(p.settings.customLightStartupImagePath, `assets/${startupId}.jpg`);
  assert.equal(p.fonts[0].assetPath, `assets/${fontId}.ttf`);

  const files = await io.exportFiles(p);
  const manifest = JSON.parse(strFromU8(files.get('manifest.json')));
  assert.equal(manifest.formatVersion, 2);
  assert.deepEqual(manifest.requires, ['custom-scheme-v1', 'reader-layout-v1', 'emphasis-rules-v3', 'fonts-v1', 'scheme-overrides-v1']);
  const verified = await io.verifyFiles(files);
  assert.equal(JSON.parse(verified.theme.layoutJson).fontSize, 21);
  assert.equal(JSON.parse(verified.theme.settingsJson).customLightPalette.pageColor, '#FFFFFF');
  assert.equal(verified.theme.fonts[0].family, 'lxgw');
  assert.ok(verified.theme.fonts[0].assetId);
});

test('pack:self in settings follows a changed packageId', async () => {
  const entries = handWritten();
  const theme = JSON.parse(strFromU8(entries['night-garden/theme.json']));
  theme.settings = { customBaseThemeId: 'pack:self', customLightSources: { readerThemeId: 'pack:self' },
    customLightReaderBackgroundAssetId: 'pack:self:light' };
  entries['night-garden/theme.json'] = json(theme);
  entries['night-garden/manifest.json'] = json({ ...JSON.parse(strFromU8(entries['night-garden/manifest.json'])),
    requires: ['custom-scheme-v1', 'theme-parts-v1'] });
  const { project, problems } = await io.loadProject(io.readZip(zipSync(entries)));
  assert.deepEqual(problems, []);
  assert.equal(project.settings.customBaseThemeId, 'pack:self');
  project.manifest.packageId = 'night-garden-2';
  const verified = await io.verifyFiles(await io.exportFiles(project));
  const settings = JSON.parse(verified.theme.settingsJson);
  assert.equal(settings.customBaseThemeId, 'pack:night-garden-2');
  assert.equal(settings.customLightReaderBackgroundAssetId, 'pack:night-garden-2:light');
});

test('drafts keep an unfinished project as is', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.parts.navigation.mine = '';
  const { project: back, meta } = io.deserializeDraft(io.serializeDraft(project, { file: 'x.qytheme' }));
  assert.equal(meta.file, 'x.qytheme');
  assert.equal(back.parts.navigation.mine, '');
  assert.equal(back.assets.size, project.assets.size);
});

test('uploaded files are renamed to safe asset paths and checked', () => {
  const taken = new Set(['assets/cover.jpg']);
  assert.equal(io.safeAssetPath('Cover.JPEG', 'jpg', (p) => taken.has(p)), 'assets/cover_2.jpg');
  assert.equal(io.safeAssetPath('封面 01.png', 'png', () => false), 'assets/01.png');
  assert.match(String(io.makeAsset('assets/x.svg', strToU8('<svg><script>1</script></svg>'))), /不允许的内容/);
  assert.match(String(io.makeAsset('assets/x.bin', strToU8('hello'))), /认不出/);
});

test('a bitmap or cap-less bubble frame exports with bubble-frame-v1 and keeps its stretch settings', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.assets.set('assets/plaque.png', { path: 'assets/plaque.png', bytes: png(600, 160), kind: 'image', ext: 'png', width: 600, height: 160 });
  project.parts.bubble = { cap: '', frame: 'assets/plaque.png', frameSlice: { left: 0.17, right: 0.17, top: 0.08, bottom: 0.08 },
    frameRepeat: 'round', frameBreak: 'full', frameTint: false };
  const files = await io.exportFiles(project);
  const manifest = JSON.parse(strFromU8(files.get('manifest.json')));
  assert.ok(manifest.requires.includes('bubble-frame-v1'));
  const bubble = JSON.parse(strFromU8(files.get('theme.json'))).parts.bubble;
  assert.deepEqual(bubble, { frame: 'assets/plaque.png', frameSlice: { left: 0.17, right: 0.17, top: 0.08, bottom: 0.08 },
    frameRepeat: 'round' });
  const again = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.bubble.frameSlice.left, 0.17);

  // SVG 边框配端饰不用声明；去掉边框时拉伸设置也不写。
  project.parts.bubble = { cap: 'assets/cap.svg', frame: 'assets/frame.svg', frameSlice: { left: 0.2, right: 0.2, top: 0, bottom: 0 } };
  assert.ok(!JSON.parse(strFromU8((await io.exportFiles(project)).get('manifest.json'))).requires.includes('bubble-frame-v1'));
  project.parts.bubble = { cap: 'assets/cap.svg', frame: '', frameSlice: { left: 0.2, right: 0.2, top: 0, bottom: 0 } };
  assert.deepEqual(JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts.bubble, { cap: 'assets/cap.svg' });
});

test('dark-mode bubble art, shelf frame, nav icons and comment bubbles round-trip', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  const add = (path, bytes, kind, ext, width, height) => project.assets.set(path, { path, bytes, kind, ext, width, height });
  add('assets/cap-night.svg', svg('<circle cx="8" cy="8" r="6"/>', '0 0 16 16'), 'vector', 'svg', 16, 16);
  add('assets/plaque-night.png', png(600, 160), 'image', 'png', 600, 160);
  add('assets/frame-night.svg', svg('<rect x="4" y="4" width="442" height="652" fill="none" stroke="#fff"/>', '0 0 450 660'), 'vector', 'svg', 450, 660);
  add('assets/n1-night.png', png(96, 96), 'image', 'png', 96, 96);
  // 深色只换边框：端饰沿用浅色那张；和浅色同一张端饰时不重复写。
  project.parts.bubble = { cap: 'assets/cap.svg', frame: 'assets/frame.svg' };
  project.parts.bubbleDark = { cap: 'assets/cap.svg', frame: 'assets/plaque-night.png',
    frameSlice: { left: 0.2, right: 0.2, top: 0, bottom: 0 }, frameTint: true };
  project.parts.book.shelfFrameDark = 'assets/frame-night.svg';
  project.parts.navigationDark = { bookshelf: 'assets/n1-night.png' };
  project.parts.light.commentBubble = { shape: 'rounded', radius: 0.25, fill: '#FFB98546', text: '#FFFFF6E6', ornament: 'star' };
  project.parts.dark.commentBubble = { shape: 'pill', radius: 0.4, fill: '#EBD3AE', ornament: 'bogus' };
  const files = await io.exportFiles(project);
  const parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.bubble, { cap: 'assets/cap.svg', frame: 'assets/frame.svg' });
  assert.deepEqual(parts.bubbleDark, { frame: 'assets/plaque-night.png', frameSlice: { left: 0.2, right: 0.2, top: 0, bottom: 0 }, frameTint: true });
  assert.equal(parts.book.shelfFrameDark, 'assets/frame-night.svg');
  assert.deepEqual(parts.navigationDark, { bookshelf: 'assets/n1-night.png' });
  assert.deepEqual(parts.light.commentBubble, { shape: 'rounded', radius: 0.25, fill: '#FFB98546', text: '#FFFFF6E6', ornament: 'star' });
  // 圆角只跟着圆角形状写；不认得的角标在读包时按沿用处理。
  assert.deepEqual(parts.dark.commentBubble, { shape: 'pill', fill: '#EBD3AE', ornament: 'bogus' });
  // 深色那套是位图边框，但写成 bubble 的浅色那套是 SVG 边框加端饰，老版本照常能导入，不用声明 bubble-frame-v1。
  assert.ok(!JSON.parse(strFromU8(files.get('manifest.json'))).requires.includes('bubble-frame-v1'));
  const again = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.bubbleDark.frame, 'assets/plaque-night.png');
  assert.equal(again.project.parts.bubbleDark.cap || '', '');
  assert.equal(again.project.parts.dark.commentBubble.shape, 'pill');
  assert.equal(again.project.parts.dark.commentBubble.ornament || '', '');
  assert.equal(again.project.parts.navigationDark.bookshelf, 'assets/n1-night.png');

  // 只给了深色气泡和深色书架边框时，导出写成浅色字段（两种模式都用它，老版本也认）。
  project.parts.bubble = {};
  project.parts.bubbleDark = { cap: 'assets/cap-night.svg' };
  project.parts.book.shelfFrame = '';
  const only = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(only.bubble, { cap: 'assets/cap-night.svg' });
  assert.equal(only.bubbleDark, undefined);
  assert.equal(only.book.shelfFrame, 'assets/frame-night.svg');
  assert.equal(only.book.shelfFrameDark, undefined);
});

test('comment bubble image and custom ornament export cleanly and round-trip', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.assets.set('assets/talk.png', { path: 'assets/talk.png', bytes: png(300, 132), kind: 'image', ext: 'png', width: 300, height: 132 });
  project.parts.light.commentBubble = {
    shape: 'rounded', radius: 0.2, fill: '#B98546', text: '#4A3423',
    image: 'assets/talk.png', imageSlice: { left: 0.28, right: 0.22, top: 0.3, bottom: 0.3 },
    imageText: { left: 0.1, right: 0.1, top: 0.14, bottom: 0.3 }, imageRepeat: 'stretch', imageBreak: 'cut', imageTint: false,
    ornament: 'custom', ornamentImage: 'assets/cap.svg', ornamentCorner: 'topLeft', ornamentSize: 1.2
  };
  // 深色没用自定义角标时，留下的角标图不写；没有气泡图时拉伸设置不写。
  project.parts.dark.commentBubble = { text: '#F2DEAE', ornament: 'star', ornamentImage: 'assets/logo.svg', imageTint: true };
  const files = await io.exportFiles(project);
  const parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.light.commentBubble, {
    shape: 'rounded', radius: 0.2, fill: '#B98546', text: '#4A3423', image: 'assets/talk.png',
    imageSlice: { left: 0.28, right: 0.22 }, imageText: { left: 0.1, right: 0.1, top: 0.14, bottom: 0.3 },
    ornament: 'custom', ornamentImage: 'assets/cap.svg', ornamentCorner: 'topLeft', ornamentSize: 1.2
  });
  assert.deepEqual(parts.dark.commentBubble, { text: '#F2DEAE', ornament: 'star' });
  assert.ok(files.has('assets/talk.png'));
  // 不用声明新能力：旧版本应用照常导入，按形状画。
  const manifest = JSON.parse(strFromU8(files.get('manifest.json')));
  assert.ok(!manifest.requires.some((item) => item.includes('comment')));
  const again = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.light.commentBubble.image, 'assets/talk.png');
  assert.equal(again.project.parts.light.commentBubble.imageText.top, 0.14);
  assert.equal(again.project.parts.light.commentBubble.ornamentCorner, 'topLeft');
});

test('title emphasis and title bubble export cleanly and round-trip', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.assets.set('assets/title-frame.png', { path: 'assets/title-frame.png', bytes: png(320, 64), kind: 'image', ext: 'png', width: 320, height: 64 });
  project.parts.light.titleEmphasis = { mode: 'bubble', bubbleStyle: '', color: '#E9D3A8', textColor: '#5A3A1C' };
  project.parts.dark.titleEmphasis = { mode: 'bubble', color: '#3A3226' };
  // 位图端饰和边框都收，不用声明新能力；深色和浅色一样的项不重复写。
  project.parts.titleBubble = { cap: 'assets/c2.png', frame: 'assets/title-frame.png',
    frameSlice: { left: 0.16, right: 0.16, top: 0.12, bottom: 0.12 }, frameRepeat: 'stretch', frameTint: false };
  project.parts.titleBubbleDark = { cap: 'assets/c2.png' };
  const files = await io.exportFiles(project);
  const parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.light.titleEmphasis, { mode: 'bubble', color: '#E9D3A8', textColor: '#5A3A1C' });
  assert.deepEqual(parts.dark.titleEmphasis, { mode: 'bubble', color: '#3A3226' });
  assert.deepEqual(parts.titleBubble, { cap: 'assets/c2.png', frame: 'assets/title-frame.png',
    frameSlice: { left: 0.16, right: 0.16, top: 0.12, bottom: 0.12 } });
  assert.equal(parts.titleBubbleDark, undefined);
  const manifest = JSON.parse(strFromU8(files.get('manifest.json')));
  assert.ok(!manifest.requires.includes('bubble-frame-v1'));
  assert.ok(!manifest.requires.includes('bitmap-cap-shelf-frame-v1'));
  const again = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.titleBubble.frame, 'assets/title-frame.png');
  assert.equal(again.project.parts.light.titleEmphasis.textColor, '#5A3A1C');
});

test('chapter head exports only what is set and round-trips', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  project.assets.set('assets/staff.png', { path: 'assets/staff.png', bytes: png(96, 320), kind: 'image', ext: 'png', width: 96, height: 320 });
  // 标题左侧、1 倍是缺省值，不写；没有饰图的模式只留序号行颜色。
  project.parts.light.chapterHead = { image: 'assets/staff.png', placement: '', scale: 1, numberColor: '#8D8478' };
  project.parts.dark.chapterHead = { image: '', placement: 'top', scale: 1.5, numberColor: '#99FFFFFF' };
  let files = await io.exportFiles(project);
  let parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { image: 'assets/staff.png', numberColor: '#8D8478' });
  assert.deepEqual(parts.dark.chapterHead, { numberColor: '#99FFFFFF' });
  assert.ok(files.has('assets/staff.png'));
  project.parts.light.chapterHead = { image: 'assets/staff.png', placement: 'bottom', scale: 1.4 };
  project.parts.dark.chapterHead = {};
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { image: 'assets/staff.png', placement: 'bottom', scale: 1.4 });
  assert.equal(parts.dark && parts.dark.chapterHead, undefined);
  const again = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(again.problems, []);
  assert.equal(again.project.parts.light.chapterHead.image, 'assets/staff.png');
  assert.equal(again.project.parts.light.chapterHead.placement, 'bottom');
  assert.equal(again.project.parts.light.chapterHead.scale, 1.4);
  // 横向对齐、左右微调只在上方、下方时写；间距跟着饰图走，0 是紧贴要保留，没设不写。
  project.parts.light.chapterHead = { image: 'assets/staff.png', placement: 'top', align: 'right', offset: -0.3, gap: 0 };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { image: 'assets/staff.png', placement: 'top', align: 'right', offset: -0.3, gap: 0 });
  const placed = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(placed.problems, []);
  assert.deepEqual([placed.project.parts.light.chapterHead.align, placed.project.parts.light.chapterHead.offset,
    placed.project.parts.light.chapterHead.gap], ['right', -0.3, 0]);
  project.parts.light.chapterHead = { image: 'assets/staff.png', placement: '', align: 'center', offset: 0.5, gap: 1.2 };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { image: 'assets/staff.png', gap: 1.2 }, 'side ornaments drop align and offset');
  // 首字：行数在编辑器里是字符串，写进包是数字；不处理时印章图不写，字占比只跟着印章图、缺省值不写。
  project.assets.set('assets/seal.png', { path: 'assets/seal.png', bytes: png(200, 200), kind: 'image', ext: 'png', width: 200, height: 200 });
  project.parts.light.chapterHead = { dropCapLines: '3', dropCapImage: 'assets/seal.png', dropCapColor: '#B5402F', dropCapRatio: 0.7 };
  project.parts.dark.chapterHead = { dropCapLines: '', dropCapImage: 'assets/seal.png', dropCapRatio: 0.5 };
  files = await io.exportFiles(project);
  parts = JSON.parse(strFromU8(files.get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { dropCapLines: 3, dropCapImage: 'assets/seal.png', dropCapRatio: 0.7, dropCapColor: '#B5402F' });
  assert.equal(parts.dark && parts.dark.chapterHead, undefined);
  project.parts.light.chapterHead = { dropCapLines: '2', dropCapRatio: 0.7 };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { dropCapLines: 2 });
  project.parts.light.chapterHead = { dropCapLines: '3', dropCapImage: 'assets/seal.png' };
  const reopened = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual(reopened.problems, []);
  assert.equal(reopened.project.parts.light.chapterHead.dropCapLines, '3');
  assert.equal(reopened.project.parts.light.chapterHead.dropCapImage, 'assets/seal.png');
  // 首字样式：放大和 4 行原样往返；下沉（空串）不写；不处理时样式也不写。
  project.parts.light.chapterHead = { dropCapLines: '4', dropCapStyle: 'raise' };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { dropCapLines: 4, dropCapStyle: 'raise' });
  const raisedReopened = await io.loadProject(io.readZip(await io.exportZip(project)));
  assert.deepEqual([raisedReopened.project.parts.light.chapterHead.dropCapLines,
    raisedReopened.project.parts.light.chapterHead.dropCapStyle], ['4', 'raise']);
  project.parts.light.chapterHead = { dropCapLines: '2', dropCapStyle: '' };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.deepEqual(parts.light.chapterHead, { dropCapLines: 2 });
  project.parts.light.chapterHead = { dropCapLines: '', dropCapStyle: 'raise', dropCapColor: '#B5402F' };
  parts = JSON.parse(strFromU8((await io.exportFiles(project)).get('theme.json'))).parts;
  assert.equal(parts.light && parts.light.chapterHead, undefined);
});

test('an empty comment-bubble override from the app does not count as a scheme override', async () => {
  const { project } = await io.loadProject(io.readZip(zipSync(handWritten())));
  const empty = { mode: '', bubbleStyle: '', color: '', textColor: '',
    comment: { shape: '', radius: -1, fill: '', stroke: '', text: '', ornament: '', ornamentColor: '' } };
  project.settings = { customLightEmphasis: empty, customDarkEmphasis: empty };
  const requires = async () => JSON.parse(strFromU8((await io.exportFiles(project)).get('manifest.json'))).requires;
  assert.ok(!(await requires()).includes('scheme-overrides-v1'));
  project.settings.customDarkEmphasis = { ...empty, comment: { ...empty.comment, shape: 'pill' } };
  assert.ok((await requires()).includes('scheme-overrides-v1'));
});

test('plugin packages list their bottom-bar tabs with icons for the plugin tab editor', async () => {
  const { readPluginTabs } = await import('../src/core/pluginTabs.ts');
  const manifest = {
    id: 'io.example.radio', name: '电台', version: '1.0.0', icon: 'icon.png',
    contributes: { homeTabs: [
      { id: 'main', title: '电台', panel: 'panel/index.html', icon: 'tab.svg' },
      { id: 'night', title: '夜听', panel: 'panel/night.html' },
      { id: 'tools', title: '工具', panel: 'panel/tools.html', slot: 'toolsOnly' }
    ] }
  };
  const zip = zipSync({ 'radio/manifest.json': json(manifest), 'radio/tab.svg': svg(), 'radio/icon.png': png(96, 96),
    'radio/panel/index.html': strToU8('<p>x</p>') });
  const result = readPluginTabs(zip);
  assert.equal(result.pluginId, 'io.example.radio');
  assert.equal(result.toolsOnly, 1);
  assert.deepEqual(result.tabs.map((t) => t.tabId), ['main', 'night']);
  assert.equal(result.tabs[0].icon.ext, 'svg');
  assert.equal(result.tabs[1].icon.ext, 'png', 'a tab without its own icon falls back to the plugin icon');

  const bare = readPluginTabs(json(manifest));
  assert.equal(bare.tabs.length, 2);
  assert.equal(bare.tabs[0].icon, null);
  assert.throws(() => readPluginTabs(json({ ...manifest, id: 'Bad Id' })), /插件 ID/);
  assert.throws(() => readPluginTabs(zipSync({ 'a.txt': strToU8('x') })), /manifest\.json/);
});

test('built-in themes are merged across both apps with the apps that ship each one', async () => {
  const { default: data } = await import('../src/core/builtinThemes.json', { with: { type: 'json' } });
  assert.ok(data.apps.length >= 1);
  assert.equal(data.themes[0].id, 'plain-default');
  for (const theme of data.themes) assert.ok(theme.apps.length >= 1 && theme.apps.every((app) => data.apps.includes(app)), theme.id);
  const minimal = data.themes.find((t) => t.id === 'minimal');
  assert.ok(minimal.free && minimal.iconsOnly, 'the minimal theme is free and its tab bar shows icons only');
  assert.deepEqual(minimal.noArt, ['folder', 'startup', 'tts']);
  assert.equal(minimal.light.emphasis.mode, 'highlight');
  assert.ok(!data.themes.find((t) => t.id === 'classic-blue').free, 'paid themes are not marked free');
  if (data.apps.length === 2) {
    assert.deepEqual(data.themes.find((t) => t.id === 'plain-default').apps, ['oss', 'wanxiang']);
  }
});
