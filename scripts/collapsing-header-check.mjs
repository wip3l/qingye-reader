// Exercise the actual page callbacks with ArkUI List/Scroll callback arguments.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { projectRoot } from './lib/ets-module-staging.mjs';

const read = file => fs.readFileSync(`${projectRoot}/entry/src/main/ets/${file}.ets`, 'utf8');
const compile = source => stripTypeScriptTypes(source, { mode: 'strip' });
const context = vm.createContext({ SearchBookDetailPage: { TITLE_FADE_DISTANCE: 120 } });
vm.runInContext(compile(read('utils/CollapsingHeader').replace('export class', 'class')), context);

const pages = [
  ['pages/ReadingStats', 'headerScroller', true],
  ['pages/ReadingStatsShare', 'previewScroller', false, 0],
  ['pages/ReadingStatsShare', 'settingsScroller', false, 1],
  ['pages/ReadingStatsShare', 'headerScroller', false, 2],
  ['pages/SyncDevices', 'headerScroller', true],
  ['pages/SyncIssues', 'headerScroller', true],
  ['pages/LocalBookSettings', 'headerScroller', true],
  ['pages/WebDav', 'headerScroller', true],
  ['pages/OpdsServers', 'headerScroller', true],
  ['pages/ReaderReplaceRules', 'ruleListScroller', true],
  ['pages/CustomTtsVoiceManager', 'voiceListScroller', true],
  ['pages/ExploreSourceSort', 'headerScroller', true],
  ['pages/CoverGalleryManager', 'headerScroller', false],
  ['pages/SearchBookDetail', 'detailScroller', false],
  ['components/common/PageScaffold', 'scroller', false]
];

for (const [file, scrollerName, isList, handlerIndex = 0] of pages) {
  const source = read(file);
  const match = [...source.matchAll(/\.onDidScroll\((\([^\n]*\) => \{[\s\S]*?\n\s*\})\)/g)][handlerIndex];
  assert(match, `${file}: scroll handler exists`);
  let offset = 0;
  const page = {
    headerCollapse: 0,
    detailScrollY: 0,
    collapsible: true,
    [scrollerName]: { currentOffset: () => ({ yOffset: offset }) }
  };
  context.page = page;
  vm.runInContext(compile(`page.onDidScroll = function () { return ${match[1]}; }.call(page);`), context);
  function scroll(delta, state = 1) {
    offset += delta;
    // List: (offset, scrollState); Scroll: (xOffset, yOffset, scrollState).
    if (isList) page.onDidScroll(delta, state);
    else page.onDidScroll(0, delta, state);
  }
  scroll(200);
  assert.equal(page.headerCollapse, 56, `${file}: upward scroll hides header`);
  scroll(-20);
  assert.equal(page.headerCollapse, 36, `${file}: reverse drag starts revealing header away from top`);
  scroll(-40, 2);
  assert.equal(page.headerCollapse, 0, `${file}: downward inertia fully reveals header`);
  scroll(30);
  assert.equal(page.headerCollapse, 30, `${file}: direction can reverse again`);
  scroll(-180);
  assert.equal(page.headerCollapse, 0, `${file}: top overscroll keeps header visible`);
  scroll(10, 2);
  assert.equal(page.headerCollapse, 0, `${file}: spring back to top keeps header visible`);
  if (!isList && file.endsWith('PageScaffold')) {
    page.collapsible = false;
    scroll(100);
    assert.equal(page.headerCollapse, 0, 'non-collapsible scaffold stays visible');
  }
}

// 状态栏遮罩：标题行内容快淡完才显现，完全收起前到位，滚到顶部时消失。
const CollapsingHeader = vm.runInContext('CollapsingHeader', context);
const D = CollapsingHeader.DISTANCE;
assert.equal(CollapsingHeader.scrimOpacity(0), 0, 'scrim hidden while header is expanded');
assert.equal(CollapsingHeader.scrimOpacity(D * 0.3), 0, 'scrim waits for header content to fade');
assert.equal(CollapsingHeader.scrimOpacity(D * 0.9), 1, 'scrim fully shown before header fully collapses');
assert.equal(CollapsingHeader.scrimOpacity(D), 1, 'scrim fully shown when header is collapsed');
assert.equal(CollapsingHeader.scrimOpacity(120, 120), 1, 'custom collapse distance reaches full scrim');
assert.equal(CollapsingHeader.scrimOpacity(10, 0), 0, 'zero distance never shows scrim');
assert(CollapsingHeader.contentOpacity(D * 0.5) < 0.2 && CollapsingHeader.scrimOpacity(D * 0.5) > 0,
  'scrim starts as header content is nearly gone');
for (let c = 1; c <= D; c++) {
  assert(CollapsingHeader.scrimOpacity(c) >= CollapsingHeader.scrimOpacity(c - 1), 'scrim opacity is monotonic');
}

// Material geometry must retain the search boundary and feather in every scroll state.
const backdropSource = read('components/common/HeaderBackdrop');
const backdropMethods = backdropSource.slice(backdropSource.indexOf('  fadeProgress():'),
  backdropSource.indexOf('  build()'));
const Backdrop = vm.runInNewContext(compile(`class Backdrop { ${backdropMethods} }; Backdrop`), { CollapsingHeader });
const backdrop = new Backdrop();
Object.assign(backdrop, { statusBarHeight: 40, backdropHeight: 176, backdropColor: '#F8F2E9' });
assert.equal(backdrop.surfaceHeight(), 176, 'expanded mask ends exactly at the content boundary');
assert.equal(backdrop.tintColor(), '#55F8F2E9', 'theme tint stays translucent over the real background blur');
assert.equal(backdrop.gradientColors().at(-1)[0], '#00FFFFFF', 'expanded material also has a transparent lower edge');
assert.equal(backdrop.gradientColors()[1][1], 160 / 176, 'expanded feather remains inside the content boundary');
for (let remaining = 56; remaining >= 0; remaining--) {
  backdrop.backdropHeight = 40 + remaining;
  const stops = backdrop.gradientColors();
  assert(stops.every(([, position]) => position >= 0 && position <= 1), 'gradient stops stay in range');
  assert(stops.every(([, position], index) => index === 0 || position >= stops[index - 1][1]),
    'gradient stops stay ordered during reverse scroll');
  assert(backdrop.surfaceHeight() >= backdrop.backdropHeight, 'material covers the reserved content region');
  assert.equal(stops.at(-1)[0], '#00FFFFFF', 'every intermediate state ends transparently');
  if (remaining >= 16) assert.equal(backdrop.fadeProgress(), 0, 'expanded material never extends into the glass bar');
}
assert.equal(backdrop.surfaceHeight(), 56, 'collapsed state restores the 16vp fade below the status bar');
assert.equal(backdrop.gradientColors()[1][1], 40 / 56, 'collapsed feather starts at the status-bar bottom');
assert.equal(backdrop.gradientColors().at(-1)[0], '#00FFFFFF', 'material fade ends transparent');
backdrop.statusBarHeight = 0;
backdrop.backdropHeight = 0;
assert.equal(backdrop.surfaceHeight(), 0, 'zero safe-area height produces no phantom strip');

const searchSource = read('components/home/SearchPage');
const searchGeometry = searchSource.slice(searchSource.indexOf('  searchFieldRowHeight():'),
  searchSource.indexOf('  searchHeaderRowOpacity('));
// Search now lives inside discovery (cf745f73): no title row; field row = top gap + control + MD, and the
// progress row only exists while results are shown. Use the page's real constants.
const staticNumbers = source => Object.fromEntries(Array.from(
  source.matchAll(/static readonly (\w+): number = (\d+(?:\.\d+)?);/g), match => [match[1], Number(match[2])]));
const SearchGeometry = vm.runInNewContext(compile(`class SearchGeometry { ${searchGeometry} }; SearchGeometry`), {
  SearchPage: staticNumbers(searchSource), AppSpacing: staticNumbers(read('theme/AppSpacing'))
});
const searchGeometryPage = new SearchGeometry();
Object.assign(searchGeometryPage, { statusBarHeight: 40, showResult: true, searchHeaderCollapseValue: () => 0 });
assert.equal(searchGeometryPage.searchHeaderBackdropHeight(), 40 + 56 + 32, 'result progress row is covered by the main mask');
searchGeometryPage.showResult = false;
assert.equal(searchGeometryPage.searchHeaderBackdropHeight(), 40 + 48, 'no results leaves the mask at the search field bottom');
searchGeometryPage.showResult = true;
searchGeometryPage.searchHeaderCollapseValue = () => searchGeometryPage.searchCollapsibleHeight();
assert.equal(searchGeometryPage.searchHeaderBackdropHeight(), 40, 'fully collapsed search retains only the status-bar base');

// Run the actual Index callbacks: the self-drawn floating bar must not restart its animation on every layout frame.
const indexSource = read('pages/Index').replace(/\r\n/g, '\n');
const indexMethods = indexSource.slice(indexSource.indexOf('  onCurrentIndexChanged(): void {'),
  indexSource.indexOf('  onBookSourceExploreRefreshRequested(): void {'));
const applyMethod = ['  private applyFloatingBarHidden(', '  private settleFloatingBar('].map(head => {
  const start = indexSource.indexOf(head);
  assert.ok(start >= 0, head);
  return indexSource.slice(start, indexSource.indexOf('\n  }\n', start) + 4);
}).join('\n');
// A reversal before the previous hop has finished (1bd26427) settles from the current frame instead of replaying
// the hop; tick the clock past every motion window unless a check pins it.
let clock = 0, clockTick = 1000;
const HomeBar = vm.runInNewContext(compile(`class HomeBar { ${indexMethods}\n${applyMethod} }; HomeBar`), {
  Index: { FLOATING_TAB_BAR_HOP: 15, FLOATING_TAB_BAR_HIDE_HOP: 12 },
  Date: { now: () => (clock += clockTick) },
  curves: { springMotion: () => 'spring' },
  Curve: { FastOutSlowIn: 'fast-out-slow-in', EaseIn: 'ease-in', EaseOut: 'ease-out', EaseInOut: 'ease-in-out', Friction: 'friction' }
});
const bar = new HomeBar();
const animations = [], motions = [];
Object.assign(bar, {
  currentIndex: 0,
  floatingTabBarLift: 0,
  globalTtsAccessoryDocked: false,
  globalTtsAccessoryDrop: 0,
  dockGlobalTtsAccessory: () => {},
  undockGlobalTtsAccessory: () => {},
  floatingTabBarScaleX: 1,
  floatingTabBarScaleY: 1,
  tabHeaderCollapseProgress: [0, 0, 0, 0],
  searchHeaderCollapseProgress: 0,
  homeSearchActive: false,
  mineSearchActive: false,
  shelfEnterTick: 0,
  immersiveTabBarHidden: false,
  globalTtsBarMerged: false,
  globalTtsActive: false,
  supportsImmersiveTabs: () => true,
  useFloatingTabs: () => bar.supportsImmersiveTabs(),
  flatTabBarAutoHides: () => false,
  exploreTabIndex: () => 1,
  mineTabIndex: () => 3,
  getUIContext: () => ({
    animateTo: (options, change) => {
      motions.push(`settle:${options.curve}`);
      change();
      animations.push(`${bar.immersiveTabBarHidden ? 'hide' : 'show'}${bar.globalTtsBarMerged ? ':merged' : ''}`);
    },
    // Keyframe events all run at call time, so the final state is in place before the first frame.
    keyframeAnimateTo: (_options, frames) => {
      motions.push('hop');
      frames.forEach((frame) => frame.event());
      assert.deepEqual([bar.floatingTabBarLift, bar.floatingTabBarScaleX, bar.floatingTabBarScaleY], [0, 1, 1],
        'the hop always ends back at rest');
      animations.push(`${bar.immersiveTabBarHidden ? 'hide' : 'show'}${bar.globalTtsBarMerged ? ':merged' : ''}`);
    }
  }),
  compatTabsController: {
    setTabBarTranslate: () => assert.fail('the floating bar never drives the flat tab bar')
  }
});
for (const progress of [0, 0.1, 0.3, 0.5, 0.7, 1, 0.9, 0.5, 0.49, 0.3]) {
  bar.onTabHeaderCollapseChange(0, progress);
}
assert.deepEqual(animations, ['hide'], 'one hide across continuous scroll and threshold jitter');
bar.onTabHeaderCollapseChange(0, 0.2);
bar.onTabHeaderCollapseChange(0, 0);
assert.deepEqual(animations, ['hide', 'show'], 'reverse scroll restores the bar once');
bar.onTabHeaderCollapseChange(1, 1);
bar.onTabHeaderCollapseChange(0, NaN);
assert.equal(animations.length, 2, 'inactive tabs and invalid measurements cannot animate the active bar');
bar.currentIndex = 1;
bar.onCurrentIndexChanged();
assert.equal(animations.at(-1), 'hide', 'switching to a collapsed retained tab restores its state');
const beforeRemount = animations.length;
bar.syncBottomBarCollapse(true);
assert.equal(animations.length, beforeRemount, 'a recreated HdsTabs keeps the self-drawn bar state without animating');
bar.globalTtsActive = true;
bar.syncBottomBarCollapse(true);
assert.equal(animations.at(-1), 'hide:merged', 'starting playback while collapsed shrinks the bar into the tab button');
bar.currentIndex = 0;
bar.onCurrentIndexChanged();
assert.equal(animations.at(-1), 'show', 'a recreated shelf restores the visible bar and lifts the accessory');
bar.globalTtsActive = false;
// Quick down-then-up scroll while the hide hop is still playing: spring straight back, no second hop.
clock += 1000;
clockTick = 10;
bar.onTabHeaderCollapseChange(0, 1);
bar.onTabHeaderCollapseChange(0, 0);
assert.deepEqual(animations.slice(-2), ['hide', 'show'], 'mid-motion reversal still ends in the requested state');
assert.deepEqual(motions.slice(-2), ['hop', 'settle:spring'], 'mid-motion reversal settles from the current frame');
clockTick = 1000;

let compatY, compatOpacity;
bar.supportsImmersiveTabs = () => false;
bar.flatTabBarHidden = false;
bar.flatTabBarShift = 0;
bar.flatTabBarAnimator = null;
bar.compatTabBarHeight = () => 74;
bar.compatTabsController = {
  setTabBarTranslate: value => { compatY = value.y; },
  setTabBarOpacity: value => { compatOpacity = value; }
};
const beforeCompat = animations.length;
bar.onTabHeaderCollapseChange(0, 0.8);
assert.equal(compatY, 0, 'the flat tab bar stays in place unless its auto-hide is on');
assert.equal(compatOpacity, 1, 'the flat tab bar stays opaque unless its auto-hide is on');
assert.equal(animations.length, beforeCompat, 'the flat tab bar never runs the floating bar animation');

// 顶部磨砂关着时标题行透明：问候语滑到标题行后面要淡出，不能和标题的字叠在一起。
const header = vm.runInContext('CollapsingHeader', context);
assert.equal(header.tuckedOpacity(0, 0), 1, 'the greeting is opaque at the top');
assert.equal(header.tuckedOpacity(40, 40), 1, 'it stays opaque while the title row collapses along with the list');
assert.equal(header.tuckedOpacity(54, 0), 0, 'it is gone when the title row comes back before the list reaches the top');
assert.equal(header.tuckedOpacity(10, 0), 0.5, 'it fades over a short distance');
assert.equal(header.tuckedOpacity(-30, 0), 1, 'top overscroll does not fade it');
assert.equal(header.tuckedOpacity(56 + header.TUCK_FADE_DISTANCE, 56), 0, 'it is gone before reaching the status bar icons');
const shelfPage = read('components/home/BookshelfPage');
const greeting = shelfPage.match(/  shelfGreetingOpacity\([\s\S]*?\n  \}\n/)[0];
vm.runInContext(compile(`globalThis.Greeting = class { ${greeting} }`), context);
const shelf = Object.assign(new context.Greeting(), {
  headerFrosted: false, shelfGreetingScroll: 76, collapse: 0, solo: false,
  shelfCategoryPages: new Map([['all', { tileOffset: 54 }], ['novel', { tileOffset: 0 }]]),
  shelfSoloMenuMode() { return this.solo; }, shelfHeaderCollapseValue() { return this.collapse; }
});
assert.equal(shelf.shelfGreetingOpacity('all'), 0, 'the title row and the greeting never overlap');
assert.equal(shelf.shelfGreetingOpacity('novel'), 1, 'another category page still at its top keeps its greeting');
assert.equal(shelf.shelfGreetingOpacity('new'), 1, 'a page that was never scrolled keeps its greeting');
shelf.solo = true;
assert.equal(shelf.shelfGreetingOpacity('all'), 1, 'there is no title text to avoid when only the menu button is left');
shelf.solo = false;
shelf.headerFrosted = true;
assert.equal(shelf.shelfGreetingOpacity('all'), 1, 'the frosted header already covers the greeting');
assert.match(shelfPage, /\.opacity\(this\.shelfGreetingOpacity\(pageKey\)\)\s*\.gesture\(LongPressGesture\(\)\.onAction\(\(\) => this\.openGreetingEditor/);

console.log(`Collapsing header checks passed for ${pages.length} List/Scroll integrations and the self-drawn floating home bar.`);
