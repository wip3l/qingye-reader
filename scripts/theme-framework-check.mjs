import fs from 'node:fs';
import path from 'node:path';
import { stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const etsRoot = path.join(root, 'entry', 'src', 'main', 'ets');
const mediaRoot = path.join(root, 'entry', 'src', 'main', 'resources', 'base', 'media');

function read(relativePath) {
  // Windows 检出（core.autocrlf）是 CRLF；正则按 LF 写，先统一换行。
  return fs.readFileSync(path.join(root, relativePath), 'utf8').replace(/\r\n/g, '\n');
}

function assert(condition, message) {
  if (!condition) {
    throw new Error(message);
  }
}

function jpegDimensions(filePath) {
  const data = fs.readFileSync(filePath);
  assert(data.length >= 4 && data[0] === 0xff && data[1] === 0xd8, `Invalid JPEG: ${filePath}`);
  const sofMarkers = new Set([0xc0, 0xc1, 0xc2, 0xc3, 0xc5, 0xc6, 0xc7, 0xc9, 0xca, 0xcb, 0xcd, 0xce, 0xcf]);
  let offset = 2;
  while (offset + 9 < data.length) {
    if (data[offset] !== 0xff) {
      offset++;
      continue;
    }
    const marker = data[offset + 1];
    offset += 2;
    if (marker === 0xd8 || marker === 0xd9 || marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
      continue;
    }
    if (offset + 2 > data.length) break;
    const length = data.readUInt16BE(offset);
    if (sofMarkers.has(marker) && offset + 7 <= data.length) {
      return { width: data.readUInt16BE(offset + 5), height: data.readUInt16BE(offset + 3) };
    }
    if (length < 2) break;
    offset += length;
  }
  throw new Error(`JPEG dimensions are unreadable: ${filePath}`);
}

const models = read('entry/src/main/ets/theme/ThemeModels.ets');
const registry = read('entry/src/main/ets/theme/BuiltinThemeRegistry.ets');
const runtime = read('entry/src/main/ets/theme/ThemeRuntime.ets');
const assets = read('entry/src/main/ets/theme/ThemeAssetRegistry.ets');
const readerThemes = read('entry/src/main/ets/utils/ReaderThemeHelper.ets');
const regexModel = read('entry/src/main/ets/model/reader/ReaderRegexFontRule.ets');
const regexSettings = read('entry/src/main/ets/pages/ReaderFontSettings.ets');
const reader = read('entry/src/main/ets/pages/ReadBook.ets');
const readerPaginator = read('entry/src/main/ets/core/reader/ReaderV2Paginator.ets');
const readerLayoutSettings = read('entry/src/main/ets/components/reader/ReaderLayoutSettings.ets');
const readerBackgroundComponent = read('entry/src/main/ets/components/ReaderThemeBackground.ets');
// 首页各页签已拆到 components/home，检查时与入口页拼在一起看。
const indexPage = read('entry/src/main/ets/pages/Index.ets') + '\n' +
  ['HomeTabShells', 'BookshelfPage', 'ExplorePage', 'SearchPage', 'SettingsTabPage']
    .map((name) => read(`entry/src/main/ets/components/home/${name}.ets`)).join('\n');
const bookModel = read('harmony-book-source-engine/sourceengine/src/main/ets/model/data/Book.ts');
const themePage = read('entry/src/main/ets/pages/ThemeSettings.ets');
const readerSettingsPage = read('entry/src/main/ets/pages/Settings.ets');
const ttsSettingsPage = read('entry/src/main/ets/pages/TtsSettings.ets');
const themeStore = read('entry/src/main/ets/utils/AppThemeSettingsStore.ets');
const readerStore = read('entry/src/main/ets/utils/ReaderSettingsStore.ets');
const moduleConfig = read('entry/src/main/module.json5');
const bookshelfSortHelper = read('entry/src/main/ets/utils/BookshelfSortHelper.ets');
const recentReadCardData = read('entry/src/main/ets/utils/RecentReadCardData.ets');
const themeColorPage = read('entry/src/main/ets/pages/ThemeColorSettings.ets');
const bookSourcePage = read('entry/src/main/ets/pages/BookSource.ets');
const searchCoordinator = read('entry/src/main/ets/core/book/SearchCoordinator.ts');
const sourcePickerKit = read('entry/src/main/ets/components/home/SourcePickerKit.ets');
const appIconManager = read('entry/src/main/ets/utils/AppIconManager.ets');
const fontBootstrap = read('entry/src/main/ets/utils/ReaderFontBootstrap.ets');
const entryAbility = read('entry/src/main/ets/entryability/EntryAbility.ets');
const serverIndex = read('server/src/index.ts');
const serverThemeCatalog = read('server/migrations/011_theme_catalog.sql') + '\n' +
  read('server/migrations/012_qingluan_water_theme.sql') + '\n' +
  read('server/migrations/013_cat_pipi_theme.sql') + '\n' +
  read('server/migrations/014_anime_themes.sql') + '\n' +
  read('server/migrations/015_letterpress_page_theme.sql') + '\n' +
  read('server/migrations/024_neon_harbor_theme.sql');
const pages = JSON.parse(read('entry/src/main/resources/base/profile/main_pages.json'));

const expectedThemes = [
  'classic-blue', 'warm-paper', 'forest-mist', 'ink-wash', 'neon-night', 'sword-frost',
  'qingluan-water', 'cat-pipi', 'azure-mecha', 'starwish-magic', 'letterpress-page', 'obsidian-archive', 'neon-harbor',
  'celestial-vault', 'morning-mist', 'minimal'
];
// 晨雾和默认主题（素笺）一样免费，不进服务端主题目录。
assert(/static isFree\(themeId: string\)[\s\S]*?ThemeIds\.MORNING_MIST/.test(registry),
  'Morning Mist must be a free builtin theme');
// 简约同样免费，而且没有任何装饰图：启动走系统启动页，听书面板是纯底色，底栏只有图标。
assert(/static isFree\(themeId: string\)[\s\S]*?ThemeIds\.MINIMAL[\s\S]*?\n  \}/.test(registry),
  'Minimal must be a free builtin theme');
for (const themeId of expectedThemes) {
  assert(models.includes(`'${themeId}'`), `Theme id is missing from ThemeModels: ${themeId}`);
  assert(registry.includes(`ThemeIds.`), 'Builtin registry is not using stable ThemeIds');
}
const redeemableThemeIds = [
  'classic-blue', 'warm-paper', 'forest-mist', 'ink-wash', 'neon-night',
  'strawberry-cream', 'crimson-archive', 'plum-tea', 'rose-letter', 'moon-crane', 'sword-frost',
  'qingluan-water', 'cat-pipi', 'azure-mecha', 'starwish-magic', 'letterpress-page', 'neon-harbor'
];
for (const themeId of redeemableThemeIds) {
  assert(serverThemeCatalog.includes(`('${themeId}'`), `Database theme catalog is missing: ${themeId}`);
}
assert(serverIndex.includes('findRedeemableTheme(client, themeId)'),
  'Theme redemption must use the database catalog');
assert((registry.match(/themes\.push\(/g) || []).length >= expectedThemes.length,
  `Builtin registry must publish at least ${expectedThemes.length} themes`);
assert(registry.includes('static register(theme: ThemePack)'), 'Compiled theme registration API is missing');

const expectedBackgrounds = [
  'paper-light', 'paper-dark', 'forest-light', 'forest-dark',
  'ink-light', 'ink-dark', 'neon-light', 'neon-dark',
  'sword-frost-light', 'sword-frost-dark', 'qingluan-water-light', 'qingluan-water-dark',
  'cat-pipi-light', 'cat-pipi-dark', 'azure-mecha-light', 'azure-mecha-dark',
  'starwish-magic-light', 'starwish-magic-dark', 'letterpress-page-light', 'letterpress-page-dark',
  'neon-harbor-light', 'neon-harbor-dark', 'celestial-vault-light', 'celestial-vault-dark'
];
for (const assetId of expectedBackgrounds) {
  assert(assets.includes(`'${assetId}'`), `Background asset id is not mapped: ${assetId}`);
  assert(registry.includes(`'${assetId}'`), `No builtin theme uses background asset: ${assetId}`);
}

const resourceNames = [...assets.matchAll(/\$r\('app\.media\.([^']+)'\)/g)].map(match => match[1]);
for (const resourceName of resourceNames) {
  const found = fs.readdirSync(mediaRoot).some(fileName => path.parse(fileName).name === resourceName);
  assert(found, `ThemeAssetRegistry references a missing resource: ${resourceName}`);
}

const backgroundFiles = fs.readdirSync(mediaRoot).filter(fileName => /^reader_bg_.*\.svg$/.test(fileName));
assert(backgroundFiles.length >= 8, 'At least eight light/dark reader background SVGs are required');
for (const fileName of backgroundFiles) {
  const source = fs.readFileSync(path.join(mediaRoot, fileName), 'utf8');
  assert(/viewBox="0 0 1080 1920"/.test(source), `Invalid reader background viewBox: ${fileName}`);
  assert(/width="1080"/.test(source) && /height="1920"/.test(source),
    `Invalid reader background dimensions: ${fileName}`);
  assert(!/(<script|<image|<use|href=|url\(|<filter)/i.test(source), `Unsafe SVG feature in ${fileName}`);
}

const readerDecorationFiles = fs.readdirSync(mediaRoot).filter(fileName => /^reader_decor_.*\.svg$/.test(fileName));
assert(readerDecorationFiles.length >= 18, 'Every light/dark builtin reader background needs a responsive ornament');
for (const fileName of readerDecorationFiles) {
  const source = fs.readFileSync(path.join(mediaRoot, fileName), 'utf8');
  assert(/viewBox="0 0 480 480"/.test(source), `Invalid reader decoration viewBox: ${fileName}`);
  assert(/width="480"/.test(source) && /height="480"/.test(source),
    `Invalid reader decoration dimensions: ${fileName}`);
  assert(!/(<script|<image|<use|href=|url\(|<filter)/i.test(source), `Unsafe SVG feature in ${fileName}`);
}

// Reader backgrounds pair the top-left ornament with a dedicated bottom-right drawing, not a mirror.
const assetRegistrySource = read('entry/src/main/ets/theme/ThemeAssetRegistry.ets');
for (const name of ['paper', 'forest', 'ink', 'neon', 'strawberry', 'crimson', 'plum_tea', 'rose_letter',
  'moon_crane', 'sword_frost', 'qingluan_water', 'azure_mecha', 'starwish_magic', 'letterpress_page', 'neon_harbor']) {
  for (const mode of ['light', 'dark']) {
    const resourceName = `reader_decor_${name}_trailing_${mode}`;
    assert(fs.existsSync(path.join(mediaRoot, `${resourceName}.svg`)),
      `Reader trailing ornament is missing: ${resourceName}.svg`);
    assert(assetRegistrySource.includes(`app.media.${resourceName}`),
      `Reader trailing ornament is not mapped in ThemeAssetRegistry: ${resourceName}`);
  }
}

// Every builtin theme ships its own TTS / audiobook panel artwork in both modes.
const ttsPanelThemeNames = [
  'plain_default', 'classic_blue', 'warm_paper', 'forest_mist', 'ink_wash', 'neon_night', 'strawberry_cream',
  'crimson_archive', 'plum_tea', 'rose_letter', 'moon_crane', 'sword_frost', 'qingluan_water', 'cat_pipi',
  'azure_mecha', 'starwish_magic', 'letterpress_page', 'neon_harbor', 'morning_mist'
];
const ttsPanelStyles = read('entry/src/main/ets/theme/TtsPanelThemeStyles.ets');
for (const themeName of ttsPanelThemeNames) {
  for (const mode of ['light', 'dark']) {
    const resourceName = `tts_panel_${themeName}_${mode}`;
    if (['neon_harbor', 'plain_default', 'morning_mist'].includes(themeName)) {
      const dimensions = jpegDimensions(path.join(mediaRoot, `${resourceName}.jpg`));
      assert(dimensions.width === 720 && dimensions.height === 520, `Invalid TTS bitmap dimensions: ${resourceName}`);
      assert(ttsPanelStyles.includes(`app.media.${resourceName}`), `Unmapped TTS bitmap: ${resourceName}`);
      continue;
    }
    const filePath = path.join(mediaRoot, `${resourceName}.svg`);
    assert(fs.existsSync(filePath), `TTS panel artwork is missing: ${resourceName}.svg`);
    const source = fs.readFileSync(filePath, 'utf8');
    assert(/viewBox="0 0 720 520"/.test(source), `Invalid TTS panel artwork viewBox: ${resourceName}.svg`);
    assert(!/(<script|<image|<use|href=|url\(|<filter)/i.test(source), `Unsafe SVG feature in ${resourceName}.svg`);
    assert(ttsPanelStyles.includes(`app.media.${resourceName}`),
      `TTS panel artwork is not mapped in TtsPanelThemeStyles: ${resourceName}`);
  }
}
assert(/case ThemeIds\.MINIMAL:\s*return darkMode \? new TtsPanelThemeStyle\('',[^)]*\) :\s*new TtsPanelThemeStyle\('',/
  .test(ttsPanelStyles) &&
  read('entry/src/main/ets/components/TtsPanelThemeBackground.ets').includes('if (this.style().artwork) {'),
  'The minimal theme must keep a picture-free TTS panel');
assert(read('entry/src/main/ets/components/ReaderTtsPlayerPanel.ets').includes('TtsPanelThemeBackground('),
  'TTS player panel must draw the themed panel background');
assert(themePage.includes("this.detailSceneCard(entry, 'listen')") &&
  read('entry/src/main/ets/components/theme/ThemeDetailScene.ets').includes('TtsPanelThemeBackground({'),
  'Theme previews must include the TTS panel card');

const themedIconFiles = fs.readdirSync(mediaRoot).filter(fileName => /^ic_theme_.*\.svg$/.test(fileName));
assert(themedIconFiles.length >= 8, 'Rounded and ink icon packs must each contain four icons');
for (const fileName of themedIconFiles) {
  const source = fs.readFileSync(path.join(mediaRoot, fileName), 'utf8');
  assert(/viewBox="0 0 24 24"/.test(source), `Invalid themed icon viewBox: ${fileName}`);
  assert(!/(<script|<image|<use|href=|url\(|<filter)/i.test(source), `Unsafe SVG feature in ${fileName}`);
  if (/^ic_theme_(obsidian_archive|neon_harbor)_/.test(fileName)) {
    assert(!/stroke=|fill="none"/.test(source), `Exclusive tab icon needs filled outlines for tinting: ${fileName}`);
  }
}

const themeLogoFiles = fs.readdirSync(mediaRoot).filter(fileName => /^theme_logo_.*\.svg$/.test(fileName));
assert(themeLogoFiles.length >= expectedThemes.length, 'Every builtin theme must provide a dedicated logo');
for (const fileName of themeLogoFiles) {
  const source = fs.readFileSync(path.join(mediaRoot, fileName), 'utf8');
  assert(/viewBox="0 0 64 64"/.test(source), `Invalid theme logo viewBox: ${fileName}`);
  assert(!/(<script|<image|<use|href=|url\(|<filter)/i.test(source), `Unsafe SVG feature in ${fileName}`);
}
assert(assets.includes('static themeLogo(themeId: string)'), 'Theme logo resolver is missing');

const swordFrostJpegs = [
  'theme_startup_sword_frost.jpg',
  'theme_cover_sword_frost_01.jpg', 'theme_cover_sword_frost_02.jpg',
  'theme_cover_sword_frost_03.jpg', 'theme_cover_sword_frost_04.jpg',
  'theme_cover_sword_frost_05.jpg', 'theme_cover_sword_frost_06.jpg',
  'theme_folder_art_sword_frost.jpg'
];
// 简约的四张封面；默认主题（素笺）与晨雾的即梦位图；默认主题走系统启动页，没有启动封面。
for (const [fileName, width, height] of [
  ...Array.from({ length: 4 }, (_, i) => [`theme_cover_minimal_0${i + 1}.jpg`, 450, 660]),
  ...['plain_default', 'morning_mist'].flatMap(name => [
    ...Array.from({ length: 4 }, (_, i) => [`theme_cover_${name}_0${i + 1}.jpg`, 450, 660]),
    [`theme_folder_art_${name}.jpg`, 450, 660]
  ]),
  ['theme_startup_morning_mist.jpg', 841, 1870],
  ...['plain_default', 'morning_mist'].flatMap(name => [
    [`home_bg_${name}_light.jpg`, 1080, 1350],
    [`home_bg_${name}_dark.jpg`, 1080, 1350]
  ])
]) {
  const dimensions = jpegDimensions(path.join(mediaRoot, fileName));
  assert(dimensions.width === width && dimensions.height === height, `Invalid theme artwork dimensions: ${fileName}`);
}
for (const fileName of ['theme_startup_neon_harbor.jpg', 'theme_folder_art_neon_harbor.jpg',
  ...Array.from({ length: 6 }, (_, i) => `theme_cover_neon_harbor_0${i + 1}.jpg`)]) {
  const dimensions = jpegDimensions(path.join(mediaRoot, fileName));
  const expected = fileName.includes('startup') ? { width: 841, height: 1870 } : { width: 450, height: 660 };
  assert(dimensions.width === expected.width && dimensions.height === expected.height,
    `Invalid Neon Harbor artwork dimensions: ${fileName}`);
}
for (const fileName of ['theme_startup_obsidian_archive.jpg', 'theme_cover_obsidian_archive_01.jpg',
  'theme_cover_obsidian_archive_02.jpg', 'theme_cover_obsidian_archive_03.jpg',
  'theme_cover_obsidian_archive_04.jpg', 'theme_cover_obsidian_archive_05.jpg',
  'theme_cover_obsidian_archive_06.jpg', 'theme_folder_art_obsidian_archive.jpg']) {
  const dimensions = jpegDimensions(path.join(mediaRoot, fileName));
  const expected = fileName.includes('startup') ? { width: 841, height: 1870 } : { width: 450, height: 660 };
  assert(dimensions.width === expected.width && dimensions.height === expected.height,
    `Invalid Obsidian artwork dimensions: ${fileName}`);
}
for (const fileName of swordFrostJpegs) {
  const filePath = path.join(mediaRoot, fileName);
  assert(fs.existsSync(filePath), `Sword Frost artwork is missing: ${fileName}`);
  const dimensions = jpegDimensions(filePath);
  const expected = fileName === 'theme_startup_sword_frost.jpg' ? { width: 841, height: 1870 } :
    { width: 450, height: 660 };
  assert(dimensions.width === expected.width && dimensions.height === expected.height,
    `Invalid Sword Frost artwork dimensions: ${fileName}`);
}
const swordFrostSvgs = [
  'theme_logo_sword_frost.svg', 'theme_frame_sword_frost.svg',
  'reader_bg_sword_frost_light.svg', 'reader_bg_sword_frost_dark.svg',
  'reader_decor_sword_frost_light.svg', 'reader_decor_sword_frost_dark.svg',
  'ic_theme_sword_frost_bookshelf.svg', 'ic_theme_sword_frost_explore.svg',
  'ic_theme_sword_frost_mine.svg',
  'regex_frame_sword_talisman.svg', 'regex_cap_sword_talisman.svg'
];
for (const fileName of swordFrostSvgs) {
  assert(fs.existsSync(path.join(mediaRoot, fileName)), `Sword Frost vector asset is missing: ${fileName}`);
}

const qingluanWaterJpegs = [
  'theme_startup_qingluan_water.jpg',
  'theme_cover_qingluan_water_01.jpg', 'theme_cover_qingluan_water_02.jpg',
  'theme_cover_qingluan_water_03.jpg', 'theme_cover_qingluan_water_04.jpg',
  'theme_cover_qingluan_water_05.jpg', 'theme_cover_qingluan_water_06.jpg',
  'theme_folder_art_qingluan_water.jpg'
];
for (const fileName of qingluanWaterJpegs) {
  const filePath = path.join(mediaRoot, fileName);
  assert(fs.existsSync(filePath), `Qingluan Water artwork is missing: ${fileName}`);
  const dimensions = jpegDimensions(filePath);
  const expected = fileName === 'theme_startup_qingluan_water.jpg' ? { width: 841, height: 1870 } :
    { width: 450, height: 660 };
  assert(dimensions.width === expected.width && dimensions.height === expected.height,
    `Invalid Qingluan Water artwork dimensions: ${fileName}`);
}
const qingluanWaterSvgs = [
  'theme_logo_qingluan_water.svg', 'theme_frame_qingluan_water.svg',
  'reader_bg_qingluan_water_light.svg', 'reader_bg_qingluan_water_dark.svg',
  'reader_decor_qingluan_water_light.svg', 'reader_decor_qingluan_water_dark.svg',
  'ic_theme_qingluan_water_bookshelf.svg', 'ic_theme_qingluan_water_explore.svg',
  'ic_theme_qingluan_water_mine.svg',
  'regex_frame_qingluan_jade.svg', 'regex_cap_qingluan_jade.svg'
];
for (const fileName of qingluanWaterSvgs) {
  assert(fs.existsSync(path.join(mediaRoot, fileName)), `Qingluan Water vector asset is missing: ${fileName}`);
}

const catPipiJpegs = [
  'theme_startup_cat_pipi.jpg',
  'theme_cover_cat_pipi_01.jpg', 'theme_cover_cat_pipi_02.jpg',
  'theme_cover_cat_pipi_03.jpg', 'theme_cover_cat_pipi_04.jpg',
  'theme_cover_cat_pipi_05.jpg', 'theme_cover_cat_pipi_06.jpg',
  'theme_folder_art_cat_pipi.jpg'
];
for (const fileName of catPipiJpegs) {
  const filePath = path.join(mediaRoot, fileName);
  assert(fs.existsSync(filePath), `Cat Pipi artwork is missing: ${fileName}`);
  const dimensions = jpegDimensions(filePath);
  const expected = fileName === 'theme_startup_cat_pipi.jpg' ? { width: 841, height: 1870 } :
    { width: 450, height: 660 };
  assert(dimensions.width === expected.width && dimensions.height === expected.height,
    `Invalid Cat Pipi artwork dimensions: ${fileName}`);
}
const catPipiSvgs = [
  'theme_logo_cat_pipi.svg', 'theme_frame_cat_pipi.svg',
  'reader_bg_cat_pipi_light.svg', 'reader_bg_cat_pipi_dark.svg',
  'reader_decor_cat_pipi_light.svg', 'reader_decor_cat_pipi_dark.svg',
  'ic_theme_cat_pipi_bookshelf.svg', 'ic_theme_cat_pipi_explore.svg',
  'ic_theme_cat_pipi_mine.svg',
  'regex_frame_pipi_soft_paw.svg', 'regex_cap_pipi_soft_paw.svg'
];
for (const fileName of catPipiSvgs) {
  assert(fs.existsSync(path.join(mediaRoot, fileName)), `Cat Pipi vector asset is missing: ${fileName}`);
}

const bubbleStyles = ['qq-soft', 'qq-solid', 'capsule', 'paper', 'neon', 'sword-talisman', 'qingluan-jade',
  'pipi-soft-paw', 'mecha-comm', 'starwish-ribbon', 'pencil-mark', 'gilded-orbit', 'harbor-postcard'];
for (const styleId of bubbleStyles) {
  assert(models.includes(`'${styleId}'`), `Bubble style is missing from ThemeModels: ${styleId}`);
  assert(regexModel.includes(`'${styleId}'`), `Bubble resolver/codec is missing style: ${styleId}`);
  assert(regexSettings.includes(`'${styleId}'`), `Reader font settings cannot select style: ${styleId}`);
}
assert(regexModel.includes('schemaVersion: number = 3'), 'Regex rule schema must be version 3');
assert(regexSettings.includes('ReaderRegexFontCodec.decode'), 'Settings page must use the shared regex codec');
assert(reader.includes('ReaderRegexFontCodec.decode'), 'Reader page must use the shared regex codec');
// The TTS focus is painted from paragraph geometry as its own layer above the text and regex bubbles.
assert(reader.includes('readerV2TtsHighlightRects(') && reader.includes('this.readerCurrentV2TtsOverlay('),
  'TTS highlight overlay is missing');
// 阅读页和各处预览的命中都走 ReaderRegexRuleHits；零长度命中先判断到头再推进 lastIndex。
const ruleHits = read('entry/src/main/ets/core/reader/ReaderRegexRuleHits.ts');
assert(reader.includes('ReaderRegexRuleHits.collect(') && regexSettings.includes('ReaderRegexRuleHits.collect(') &&
  regexSettings.includes('ReaderRegexRuleHits.ranges('), 'Regex rule hits must use the shared ReaderRegexRuleHits');
assert(ruleHits.includes('if (start >= window.length) break;') &&
  ruleHits.includes('regex.lastIndex = Math.max(regex.lastIndex + 1, start + 1)'),
  'Zero-length regex guard is missing');

assert(readerThemes.includes('APP_THEME_INDEX: number = 4'), 'Reader app-theme compatibility index is missing');
assert(runtime.includes("KEY_THEME_REVISION"), 'Theme runtime revision broadcast is missing');
assert(readerBackgroundComponent.includes('ThemeAssetRegistry.readerBackgroundDecoration'),
  'Responsive reader background decoration resolver is not connected');
assert(reader.includes('ReaderThemeBackground({') &&
  reader.includes('customImageFit: this.currentReaderTheme().backgroundImageFit') &&
  reader.includes('customImagePosition: this.currentReaderTheme().backgroundImagePosition'),
  'Reader root surface does not draw the responsive theme background');
assert(readerBackgroundComponent.includes('.objectFit(ImageFit.Contain)') &&
  !readerBackgroundComponent.includes('.border('),
  'Builtin reader backgrounds must preserve ornament proportions and draw no frame border');
assert(indexPage.includes('ThemeRuntime.iconPackId()'), 'Floating tab bar does not resolve the active icon pack');
// Both tab layouts render the same list and forward each tab id to the theme icon resolver.
for (const [layout, builder] of [['immersiveTabs', 'bottomTabBar'], ['compatTabs', 'compatTabBar']]) {
  const layoutSource = indexPage.match(new RegExp(`^  ${layout}\\(\\) \\{([\\s\\S]*?)^  \\}`, 'm'))?.[1];
  assert(layoutSource?.includes('ForEach(this.homeTabIds(), (tabId: string, index: number) =>') &&
    layoutSource.includes(`.tabBar(this.${builder}(tabId, this.homeTabTitle(tabId), index))`),
  `${layout} must use themed icons for every home tab`);
}
assert(indexPage.includes('BottomTabBarStyle.of(this.navigationIcon(tabId, index)') &&
  indexPage.includes('Image(this.navigationIcon(tabId, index))') &&
  indexPage.includes('ThemeAssetRegistry.navigationIcon(iconPackId, tabId, selected, dark)'),
  'Tab bar builders do not resolve themed navigation icons');
// 可选的第四个页签（听 / 足迹）：每个内置图标包都有自己的一套，主题包缺图标时回退到基底主题。
for (const fileName of fs.readdirSync(mediaRoot).filter(name => /^ic_theme_[a-z_]+_mine\.(svg|png)$/.test(name))) {
  for (const tab of ['listen', 'footprint']) {
    const expected = fileName.replace('_mine.', `_${tab}.`);
    assert(fs.existsSync(path.join(mediaRoot, expected)), `Icon pack is missing its ${tab} tab icon: ${expected}`);
    assert(assets.includes(`app.media.${expected.replace(/\.(svg|png)$/, '')}'`),
      `Icon is not routed by ThemeAssetRegistry: ${expected}`);
  }
}
assert(fs.existsSync(path.join(mediaRoot, 'ic_theme_celestial_vault_listen_selected.png')) &&
  fs.existsSync(path.join(mediaRoot, 'ic_theme_celestial_vault_footprint_selected.png')),
  'Celestial vault needs selected icons for the extra tabs');
assert(!indexPage.includes("$r('app.media.ic_tab_listen')"),
  'The extra tab icon must come from the active icon pack, not a fixed resource');
// 搜索是发现页上的一层；发现页签只在网页解析开启时出现，可选页签插在“我的”前面。
const homeTabIds = indexPage.match(/^  homeTabIds\(\): string\[\] \{([\s\S]*?)^  \}/m)?.[1];
assert(homeTabIds?.includes('const extra = this.extraTabId()') &&
  homeTabIds.includes("const ids: string[] = ['bookshelf']") &&
  homeTabIds.includes("if (this.webParseEnabled) ids.push('explore')") &&
  homeTabIds.includes('if (extra) ids.push(extra)') && homeTabIds.includes("ids.push('mine')") &&
  indexPage.includes('exploreTabContent()') && indexPage.includes('homeSearchLayerActive()'),
  'Search must live inside the discovery tab');
assert(indexPage.includes('this.shelfMoreButton(') &&
  indexPage.includes('shelfMoreDropdown()') &&
  indexPage.includes("this.sortDropdownItem('新阅读', 'recentRead')") &&
  !indexPage.includes('this.shelfSortButton()') &&
  !indexPage.includes("this.sortChip('新阅读', 'recentRead')"),
  'Bookshelf sorting must live in the more-actions dropdown');
assert(indexPage.includes('this.shelfScopeTabs()') &&
  indexPage.includes('this.shelfScopeTabIndicatorX()') &&
  indexPage.includes("TYPE_TAB_IDS: string[] = ['all', 'text', 'image', 'audio', 'video']") &&
  indexPage.includes('this.refreshShelfTypeTabs()') &&
  indexPage.includes('this.switchShelfScopeBySelection(id)') &&
  !indexPage.includes('expandedShelfScopeSegment()'),
  'Bookshelf tabs must switch book types, hide empty types and keep the private shelf out of the bar');
assert(indexPage.includes('this.shelfFilterButton()') &&
  indexPage.includes("FILTER_SOURCE_KEYS: string[] = ['network', 'local']") &&
  indexPage.includes("FILTER_STATUS_KEYS: string[] = ['finished', 'ongoing']") &&
  indexPage.includes('this.matchesShelfFilters(book)'),
  'Bookshelf filter must offer source and status conditions beside the layout button');
assert(indexPage.includes('ImmersiveMaterialSurface({') &&
  read('entry/src/main/ets/components/ImmersiveMaterialSurface.ets').includes('barFloatingStyle({'),
  'Bookshelf header controls must sit on the HDS immersive material surface');
assert(indexPage.includes('this.shelfMenuPopupOptions(') &&
  indexPage.includes('ImmersiveMaterialRuntime.popupMenuOptions(') &&
  !indexPage.includes('shelfSortFloatingMenu()') && !indexPage.includes('shelfGroupFloatingMenu()'),
  'Bookshelf header dropdowns must use system popups with the immersive material');
assert((indexPage.includes("this.actionItem('多选'") ||
  indexPage.includes("this.contextActionItem($r('sys.symbol.checkmark_circle'), '多选'")) &&
  indexPage.includes('this.bookMultiSelectBar()'),
  'Bookshelf multi-select entry and action bar must stay connected');
assert(indexPage.includes('this.shelfGroupSwitcher()') &&
  indexPage.includes("this.shelfGroupMenuItem('未分组', -1)") && indexPage.includes("Text('新建分组')"),
  'Bookshelf group menu must include ungrouped and add-group actions');
const settingsPageSource = indexPage.slice(indexPage.indexOf('struct SettingsPage'));
assert(settingsPageSource.includes('.backgroundColor(this.pageColor())'),
  'Mine page background is not connected to the active theme');
assert(!settingsPageSource.includes(".backgroundColor(this.appDarkMode ? '#101113' : '#F5F5F5')"),
  'Mine page still contains the legacy fixed background color');
assert(settingsPageSource.includes('ThemeRuntime.primaryTextColor') &&
  settingsPageSource.includes('ThemeRuntime.subTextColor'),
  'Mine page semantic text colors are not connected to ThemeRuntime');
// menuItem may grow optional trailing parameters (e.g. a right-side value text); only pin the leading ones.
assert(settingsPageSource.includes('menuItem(icon: Resource, title: string, showDivider: boolean, onClick: () => void') &&
  settingsPageSource.includes('SymbolGlyph(icon)') &&
  settingsPageSource.includes("SymbolGlyph($r('sys.symbol.chevron_right'))") &&
  settingsPageSource.includes('Divider()') &&
  settingsPageSource.includes('dividerColor()'),
  'Mine page menu items must use official symbols and themed dividers');
assert(fontBootstrap.includes('ThemeRuntime.fontFamily()'), 'Cold-start font bootstrap ignores the theme font');
// First content now waits for theme + light + member settings together; fonts additionally wait
// for the theme-dependent reader settings. Do not require the former single-promise spelling.
assert(/Promise\.all\(\[this\.themeBootstrapPromise,[\s\S]*?\]\)\.finally\(\(\) => \{\s*if \(!this\.asksFirstTheme\(\)\) \{\s*this\.loadStartupContent\(windowStage\)/.test(entryAbility) &&
  /this\.readerBootstrapPromise\s*\.then\(\(\) => ReaderFontBootstrap\.registerFromSettings/.test(entryAbility) &&
  entryAbility.includes('this.scheduleDeferredStartupInitialization()') &&
  entryAbility.includes("'ability-after-first-content'"),
  'Theme bootstrap and first content must finish before font bootstrap');
assert(themeStore.includes('KEY_THEME_ID') && themeStore.includes('createForTheme'),
  'Theme id persistence or theme selection factory is missing');
assert(models.includes("static readonly CUSTOM: string = 'custom'"), 'Custom theme id is missing');
assert(themeStore.includes('KEY_CUSTOM_LIGHT_ACCENT_COLOR') &&
  themeStore.includes('settings.lightAccentColor),') &&
  themeStore.includes('activateTheme(themeId: string, previous: AppThemeSettings)'),
  'Custom colors are not persisted, migrated, or preserved across builtin theme changes');
assert(themeStore.includes('loadMigratedReaderAppearance') &&
  themeStore.includes('ReaderThemeHelper.themeAt') &&
  themeStore.includes('persistCustomSnapshot'),
  'Existing reader backgrounds are not migrated into the initial custom theme snapshot');
assert(themePage.includes('AppThemeSettingsStore.customTheme(scheme.settings, darkMode)') &&
  themePage.includes('ThemeReaderScene({') &&
  read('entry/src/main/ets/components/theme/ThemeReaderScene.ets').includes('this.variant().reader.backgroundColor'),
  'Custom theme preview does not use the persisted reader background');
assert(!themeColorPage.includes("'pages/AppIconSettings'") &&
  !themeColorPage.includes("'pages/FontSettings'") &&
  !themeStore.includes('updateCustomFont') && !themeStore.includes('updateCustomDesktopIcon'),
  'Theme and appearance must remain independent from fonts and desktop icons');
// 主题页“我的”只露几套已拥有主题，自定义方案紧跟其后，不会被大量已拥有主题挤到下面。
const mineContent = themePage.match(/  mineContent\(\) \{[\s\S]*?\n  \}\n/)?.[0] || '';
assert(mineContent.indexOf('this.ownedPreviewEntries()') >= 0 &&
  mineContent.indexOf('this.ownedPreviewEntries()') < mineContent.indexOf('this.schemePreviewEntries()') &&
  themePage.includes('.slice(0, OWNED_PREVIEW_COUNT)') &&
  themePage.includes("url: 'pages/ThemeColorSettings'"),
  'Theme page does not expose the custom theme before builtin themes');
assert(themeColorPage.includes('settings.themeId = ThemeIds.CUSTOM') &&
  themeColorPage.includes('settings.customLightAccentColor = this.lightAccentColor'),
  'Color edits do not automatically activate and update the custom theme');
assert(themePage.includes('ReaderThemeHelper.APP_THEME_INDEX'), 'Theme selection does not enable the app reader theme');
// Global fonts are preserved by the settings store when switching theme profiles.
// The theme page delegates to that store and reapplies the selected application font.
assert(themePage.includes('await ReaderSettingsStore.switchThemeProfile(') &&
  themePage.includes('ReaderFontBootstrap.applyApplicationFont('),
  'Theme selection must switch reader profiles and reapply the global application font');
const switchThemeProfile = readerStore.match(/static async switchThemeProfile\b[\s\S]*?(?=\n  static async )/)?.[0] || '';
const preserveFontsAt = switchThemeProfile.indexOf('ReaderSettingsStore.copyGlobalFontSettings(current, next)');
assert(preserveFontsAt >= 0 &&
  preserveFontsAt < switchThemeProfile.indexOf('ReaderSettingsStore.persistThemeProfile(store, nextId, next)') &&
  preserveFontsAt < switchThemeProfile.indexOf('ReaderSettingsStore.applyToStorage(next)'),
  'Theme profile switching must preserve global fonts before persisting or applying the next profile');
const copyGlobalFontSettings = readerStore.match(/private static copyGlobalFontSettings\b[\s\S]*?(?=\n  private static )/)?.[0] || '';
for (const field of ['fontFamily', 'fontFilePath', 'fontSourceName', 'fontMode', 'systemFontFamily', 'customFontsRaw']) {
  assert(copyGlobalFontSettings.includes(`target.${field} = source.${field};`),
    `Theme profile switching must preserve the global font setting: ${field}`);
}
assert(/if \(activeFamily && AppStorage\.get<boolean>\('readerFontRegistered'\)\)\s*\{\s*return activeFamily;/.test(fontBootstrap),
  'A registered global font must take precedence over the theme application font');
assert(themePage.includes('AppIconManager.optionById(this.appIconId).preview') &&
  !themePage.includes("Text('Aa')") &&
  !themePage.includes('颜色、阅读背景、正则气泡与悬浮底栏已统一'),
  'Current theme summary must display the actual desktop icon without the legacy description');
assert(runtime.includes('static accentSurfaceColor(darkMode: boolean)'),
  'Theme runtime does not expose a themed selected-surface color');
// Voice selection now uses a dropdown; speed presets use the shared selected chip
// (accent surface with accent text; solid only when the accent is neutral).
const ttsVoiceSelector = ttsSettingsPage.match(/  voiceDropdownSelector\(\)[\s\S]*?\n  \}/)?.[0] || '';
assert(ttsVoiceSelector.includes('.optionFontColor(this.primaryTextColor())') &&
  ttsVoiceSelector.includes('.selectedOptionFontColor(this.accentColor())') &&
  ttsVoiceSelector.includes('.selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))') &&
  ttsVoiceSelector.includes('.menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))'),
  'TTS voice dropdown must use themed text, selected surfaces and menu background');
const ttsSpeedChip = ttsSettingsPage.match(/  speedChip\(value: number\)[\s\S]*?\n  \}/)?.[0] || '';
assert(/\.fontColor\(Math\.abs\(this\.ttsSpeed - value\) < 0\.01 \?\s+ThemeRuntime\.selectedChipTextColor\(this\.appDarkMode\) : this\.primaryTextColor\(\)\)/
  .test(ttsSpeedChip) &&
  /\.backgroundColor\(Math\.abs\(this\.ttsSpeed - value\) < 0\.01 \? ThemeRuntime\.selectedChipColor\(this\.appDarkMode\) :\s+this\.inputColor\(\)\)/
    .test(ttsSpeedChip),
  'TTS speed presets must use themed selected and unselected text and surfaces');
const ttsSpeedStepButton = ttsSettingsPage.match(/  speedStepButton\([^\n]*[\s\S]*?\n  \}/)?.[0] || '';
assert(ttsSpeedStepButton.includes('fillColor: this.inputColor()') &&
  ttsSpeedStepButton.includes('iconColor: this.primaryTextColor()') &&
  ttsSpeedStepButton.includes('disabledIconColor: this.subTextColor()'),
  'TTS speed step buttons must use themed surfaces and normal/disabled icons');
assert(!readerSettingsPage.includes("this.appDarkMode ? '#24272D' : '#F0F2F5'"),
  'Reader settings still contains legacy fixed control backgrounds');
for (const marginName of ['Left', 'Right', 'Top', 'Bottom']) {
  assert(readerStore.includes(`KEY_MARGIN_${marginName.toUpperCase()}`) &&
    reader.includes(`readerMargin${marginName}`),
    `Reader ${marginName.toLowerCase()} margin is not persisted or applied`);
}
// The settings page renders each field as a slider; the in-reader panel keeps the shared stepper.
const novelStyleContent = readerSettingsPage.match(/  novelStyleContent\(\)[\s\S]*?\n  \}/)?.[0] || '';
const novelTypographySlider = readerSettingsPage.match(/  novelTypographySlider\([^\n]*[\s\S]*?\n  \}/)?.[0] || '';
assert(readerSettingsPage.includes('this.novelStyleContent()') &&
  novelStyleContent.includes('ForEach(ReaderTypographyField.LABELS, (label: string, field: number) => {') &&
  novelStyleContent.includes('this.novelTypographySlider(label, field)') &&
  readerLayoutSettings.includes("'左边距', '右边距', '上边距', '下边距'") &&
  novelTypographySlider.includes('Slider({ value: this.currentTypographySettingValue(field)') &&
  novelTypographySlider.includes('min: ReaderTypographyField.min(field)') &&
  novelTypographySlider.includes('max: ReaderTypographyField.max(field), step: ReaderTypographyField.step(field)') &&
  novelTypographySlider.includes('this.setNovelTypography(field, currentValue, mode === SliderChangeMode.End || mode === SliderChangeMode.Click)'),
  'Reader typography sliders must expose every field, including all four margins, with shared bounds and commit handling');
assert(reader.includes('input.marginLeftPx = this.toMeasurePx(this.getEffectiveReaderMarginLeft())') &&
  reader.includes('input.marginRightPx = this.toMeasurePx(this.getEffectiveReaderMarginRight())') &&
  reader.includes('this.toMeasurePx(this.getEffectiveReaderMarginTop())') &&
  reader.includes('this.toMeasurePx(this.getEffectiveReaderMarginBottom())'),
  'Reader pagination does not account for configured margins');
// Body rendering and pagination must resolve alignment from the same reader
// setting.  The reader intentionally supports start/end/justify now, so do
// not require the old hard-coded JUSTIFY literals here.
assert(reader.includes('readerTextAlignValue(): TextAlign') &&
  reader.includes("if (this.readerTextAlign === 'start') return TextAlign.Start") &&
  reader.includes("if (this.readerTextAlign === 'end') return TextAlign.End") &&
  reader.includes('.textAlign(this.readerTextAlignValue())') &&
  reader.includes('input.textAlign = this.readerTextAlign') &&
  readerPaginator.includes('align: block.title ? ReaderV2Paginator.titleTextAlign(snapshot.titleAlignment) :') &&
  readerPaginator.includes('ReaderV2Paginator.textAlign(snapshot.textAlign)') &&
  readerPaginator.includes("if (value === 'start') return graphicsText.TextAlign.LEFT") &&
  readerPaginator.includes("if (value === 'end') return graphicsText.TextAlign.RIGHT"),
  'Reader body rendering and pagination measurement must use the shared text alignment setting');
// Pages break on native line metrics, so no measured page end is ever rolled back to a sentence boundary.
assert(reader.includes('input.bodyFontFamily = this.getBodyReaderFontFamily()') &&
  readerPaginator.includes('fontFamilies: [heading ? snapshot.titleFontFamily : snapshot.bodyFontFamily]'),
  'Reader pagination measurement must use the same body font as rendering');
assert(reader.includes('this.readerTypographySettingsPanel()') &&
  reader.includes('ReaderTypographyFieldControl({') &&
  reader.includes('onReaderTypographyFieldChange') &&
  readerLayoutSettings.includes("'左边距', '右边距', '上边距', '下边距'") &&
  readerLayoutSettings.includes('static clamp(field: number, value: number)') &&
  reader.includes('onReaderTypographyDraftChange') &&
  reader.includes('commitReaderTypographyDraft'),
  'In-reader settings do not provide the shared typography controls');
assert(bookModel.includes('static hasStartedReading(book: Book | null)') &&
  bookModel.includes("book.getVariable('readStarted')"),
  'Book model must provide a shared started-reading check');
assert(reader.includes("this.book.putVariable('readStarted', '1')") &&
  reader.includes('!Book.hasStartedReading(this.book) && chapterIndex <= 0 && pageIndex <= 0'),
  'Reader must not persist first-open progress before the reader turns forward');
assert(indexPage.includes('Book.hasStartedReading(book)') &&
  bookshelfSortHelper.includes('!Book.hasStartedReading(book)') &&
  recentReadCardData.includes('!Book.hasStartedReading(book)'),
  'Bookshelf and recent-read surfaces must treat unopened first pages as unread');
assert(readerSettingsPage.includes("this.selectItem('翻页方式'") &&
  reader.includes("ReaderSettingSegmentRow({\n        title: '翻页方式'".replace(/\n/g, reader.includes('\r\n') ? '\r\n' : '\n')) &&
  !readerSettingsPage.includes('this.pageTurnOptions()') &&
  !reader.includes('pageTurnModeButton('),
  'Page-turn mode must use a dropdown on the settings page and the shared segmented row in the reader panel');
assert(readerSettingsPage.includes('if (this.readerPageTurnMode === 2)') &&
  readerSettingsPage.includes('this.tapZoneSettingItem()') &&
  readerSettingsPage.includes('ReaderSettingsStore.saveTapZoneActions') &&
  readerSettingsPage.includes('TapZoneSettingsDialogContent({') &&
  reader.includes('TapZoneSettingsDialogContent({'),
  'Reading settings must expose the shared tap-zone action editor for click page turning');
assert(bookSourcePage.includes('checkOptionsDialog()') &&
  bookSourcePage.includes("this.checkActionOption('自动禁用'") &&
  bookSourcePage.includes("this.checkActionOption('自动删除'") &&
  bookSourcePage.includes('handleCheckedSourceCompletion') &&
  searchCoordinator.includes('await options.onSourceComplete'),
  'Book source validation must support immediate disable/delete actions per completed source');
// 搜索框与搜索范围面板共用 SourcePickerKit 的 SourcePickerSearchField。
assert(indexPage.includes('SourcePickerSearchField({') &&
  sourcePickerKit.includes("SEARCH_PLACEHOLDER: string = '搜索书源名称、地址或分组'") &&
  /struct SourcePickerSearchField[\s\S]*?TextInput\(/.test(sourcePickerKit) &&
  indexPage.includes('this.exploreSourcePickerContent()') &&
  !indexPage.includes('builder: this.exploreSourcePopup') &&
  indexPage.includes('applyExploreSourceFilter') &&
  indexPage.includes('getFilteredExploreSourceOptions()'),
  'Explore source picker must filter sources by keyword inside the immersive popup');
assert(indexPage.includes('this.exploreChannelBar()') &&
  indexPage.includes('this.explorePlatformMenuContent()') &&
  indexPage.includes('this.exploreFilterPopupContent()') &&
  !indexPage.includes('compactExploreFilterBar()') && !indexPage.includes('inlineExploreFilterRow('),
  'Explore header must stay at a title row plus one channel bar, with modes and filters in popups');
assert(indexPage.includes('this.searchScopePrefix()') &&
  indexPage.includes('this.searchStatusRow()') &&
  indexPage.includes('this.searchIdleContent()') &&
  indexPage.includes('this.openHomeSearch()') &&
  indexPage.includes('SearchSettingsPanel({') &&
  !indexPage.includes('searchSettingsDialog()'),
  'Search layer must show scope choices, inline search history, and keep settings in the discovery more menu');
assert(!themePage.includes("'衬线字体'") && !themePage.includes("'清晰字体'") &&
  !themePage.includes("'水墨图标'") && !themePage.includes("'主题图标'") &&
  !themePage.includes('themeFeatureChips') && !themePage.includes('featureChip(') &&
  !themePage.includes("this.advancedEntry('字体管理'") &&
  !themePage.includes("this.advancedEntry('桌面图标'"),
  'Theme page must not expose font descriptions, font management, or desktop icon entries');
assert(pages.src.includes('pages/ThemeSettings'), 'Theme settings page is not registered');
assert(moduleConfig.includes('"orientation": "auto_rotation_restricted"'),
  'Entry ability orientation must respect the system rotation lock');

const desktopThemeIcons = [
  'classic_blue', 'warm_paper', 'forest_mist', 'ink_wash', 'neon_night'
];
for (const iconName of desktopThemeIcons) {
  const fileName = `ic_app_theme_${iconName}.png`;
  const filePath = path.join(root, 'AppScope/resources/base/media', fileName);
  assert(fs.existsSync(filePath), `Theme desktop icon is missing: ${fileName}`);
  const png = fs.readFileSync(filePath);
  assert(png.length < 500 * 1024, `Theme desktop icon exceeds 500 KB: ${fileName}`);
  assert(png.readUInt32BE(16) === 216 && png.readUInt32BE(20) === 216,
    `Theme desktop icon must be 216x216: ${fileName}`);
  assert(appIconManager.includes(`app.media.ic_app_theme_${iconName}`),
    `Theme desktop icon is not available in app settings: ${fileName}`);
}

const requiredFiles = [
  'theme/ThemeModels.ets', 'theme/BuiltinThemeRegistry.ets', 'theme/ThemeRuntime.ets',
  'theme/ThemeAssetRegistry.ets', 'theme/TtsPanelThemeStyles.ets', 'components/ReaderThemeBackground.ets',
  'components/TtsPanelThemeBackground.ets', 'pages/ThemeSettings.ets'
];
for (const relativePath of requiredFiles) {
  assert(fs.existsSync(path.join(etsRoot, relativePath)), `Required theme file is missing: ${relativePath}`);
}

const pageRoot = path.join(etsRoot, 'pages');
for (const fileName of fs.readdirSync(pageRoot).filter(fileName => fileName.endsWith('.ets'))) {
  const source = fs.readFileSync(path.join(pageRoot, fileName), 'utf8');
  if (source.includes('pageColor(): string')) {
    assert(source.includes('ThemeRuntime.pageColor'), `Page color is not connected to ThemeRuntime: ${fileName}`);
  }
}

// 强调色底上的文字（ThemeRuntime.onFillColor）：浅色模式的主题强调色都保持白字，简约深色的近白强调色换黑字。
const hexColorSource = stripTypeScriptTypes(read('entry/src/main/ets/utils/HexColor.ts'));
const { HexColor } = await import(`data:text/javascript;base64,${Buffer.from(hexColorSource).toString('base64')}`);
const accents = [...registry.matchAll(/BuiltinThemeRegistry\.colors\(([^)]*)\)/g)]
  .map(match => match[1].split(',').map(value => value.trim().replace(/'/g, ''))[6])
  .filter(value => value.startsWith('#'));
assert(accents.length >= expectedThemes.length * 2 && accents.length % 2 === 0, 'Theme accents could not be parsed');
accents.filter((_, i) => i % 2 === 0).forEach(accent =>
  assert(HexColor.onFill(accent) === '#FFFFFF', `Light accent must keep white text: ${accent}`));
assert(accents.includes('#EDEDED') && HexColor.onFill('#EDEDED') === '#000000' && HexColor.onFill('#80EDEDED') === '#000000',
  'The near-white dark accent of the minimal theme needs black text');

// 选中小块（ThemeRuntime.selectedChipColor）：内置主题里只有简约的强调色没有色相，要用实心底；其他主题保持淡强调色底。
const neutralAccents = accents.filter(accent => HexColor.isNeutral(accent));
assert(neutralAccents.join() === '#111111,#EDEDED', `Only the minimal theme may use solid chips: ${neutralAccents}`);
assert(['#000000', '#FFFFFF', '#888888', '#2B2622', '#80111111'].every(color => HexColor.isNeutral(color)) &&
  !HexColor.isNeutral('#4E5D6C'), 'Black, white and gray accents must be neutral; muted blue-gray must not');
const chipBody = runtime.slice(runtime.indexOf('static selectedChipColor('), runtime.indexOf('static fontFamily('));
const chipClass = stripTypeScriptTypes(`class ThemeRuntime {
  static accent = ''; static accentColor() { return ThemeRuntime.accent; }
  static accentSurfaceColor() { return 'tint'; } static subTextColor() { return 'sub'; }
  static onFillColor(color) { return HexColor.onFill(color); }
  ${chipBody} }`);
const ChipRuntime = new Function('HexColor', `${chipClass}; return ThemeRuntime;`)(HexColor);
const chipColors = accent => {
  ChipRuntime.accent = accent;
  return [ChipRuntime.selectedChipColor(false), ChipRuntime.selectedChipTextColor(false),
    ChipRuntime.selectedChipSubTextColor(false), ChipRuntime.selectedMenuRowColor(false, '11')].join();
};
assert(chipColors('#111111') === '#111111,#FFFFFF,#B8FFFFFF,#1A111111', `Light minimal chip: ${chipColors('#111111')}`);
assert(chipColors('#EDEDED') === '#EDEDED,#000000,#B8000000,#1AEDEDED', `Dark minimal chip: ${chipColors('#EDEDED')}`);
assert(chipColors('#007DFF') === 'tint,#007DFF,sub,#11007DFF', `Colored chip must stay tinted: ${chipColors('#007DFF')}`);
// 选中底换了，文字也得一起换，否则简约主题里是黑底黑字。
const etsFiles = fs.readdirSync(etsRoot, { recursive: true }).map(String).filter(file => file.endsWith('.ets'));
for (const file of etsFiles) {
  const source = fs.readFileSync(path.join(etsRoot, file), 'utf8');
  if (file.endsWith('ThemeRuntime.ets') || !source.includes('ThemeRuntime.selectedChipColor(this.')) continue;
  assert(source.includes('ThemeRuntime.selectedChipTextColor(this.'), `Selected chip text is not switched together: ${file}`);
}

console.log(`Theme framework check passed: ${expectedThemes.length} themes, ` +
  `${backgroundFiles.length} legacy backgrounds, ${readerDecorationFiles.length} responsive ornaments, ` +
  `${themedIconFiles.length} themed icons, ` +
  `${bubbleStyles.length} bubble styles.`);
