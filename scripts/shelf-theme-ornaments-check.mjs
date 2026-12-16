// 书柜摆件串里的主题摆件（p.<包 ID>.<包内 id>）：只有当前主题的才摆出来，换主题时串和位置原样留着，
// 切回来按原处摆回；摆出、收起别的摆件时不丢它们；留一份到“我的摆件”时位置交给新的那件。
// node --experimental-strip-types scripts/shelf-theme-ornaments-check.mjs

import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { readEtsModule, toNodeModuleSource } from './lib/ets-module-staging.mjs';

const MODULE = 'utils/ShelfOrnaments.ets';
const stagingDir = fs.mkdtempSync(path.join(os.tmpdir(), 'shelf-theme-ornaments-'));
try {
  const target = path.join(stagingDir, 'ShelfOrnaments.ts');
  fs.writeFileSync(target, toNodeModuleSource(readEtsModule(MODULE), MODULE));
  const { ShelfCustomOrnament, ShelfOrnaments } = await import(pathToFileURL(target).href);

  const ornament = (id, aspect, height) => {
    const item = new ShelfCustomOrnament();
    item.id = id;
    item.aspect = aspect;
    item.height = height;
    item.name = id;
    return item;
  };
  const jar = ShelfOrnaments.themeKind('night-garden', 'jar');
  const moon = ShelfOrnaments.themeKind('night-garden', 'moon');
  const other = ShelfOrnaments.themeKind('custom-1a2b3c4d', 'o1');

  assert.equal(jar, 'p.night-garden.jar');
  assert.equal(ShelfOrnaments.isThemeId(jar), true);
  assert.equal(ShelfOrnaments.isThemeId('p.night-garden.Jar'), false, 'item ids are lowercase');
  assert.equal(ShelfOrnaments.isThemeId('ubc123'), false);
  assert.equal(ShelfOrnaments.isImageId('ubc123'), true);
  assert.equal(ShelfOrnaments.themePackageOf('p.a.b.c.jar'), 'a.b.c', 'package ids may contain dots');

  // 主题包的主题 ID 是 pack:<包ID>：kind 里不能带冒号（位置串用冒号分字段），要能摆出、记位置。
  const bike = ShelfOrnaments.themeKind('pack:pelican-bicycle', 'bike');
  assert.equal(bike, 'p.pack.pelican-bicycle.bike');
  assert.equal(ShelfOrnaments.isThemeId(bike), true);
  assert.equal(ShelfOrnaments.isThemeId(ShelfOrnaments.themeKind(`pack:${'a'.repeat(64)}`, 'bike')), true,
    'longest package id still fits');
  ShelfOrnaments.setThemeOrnaments([ornament(bike, 1.7, 68)]);
  const bikePieces = ShelfOrnaments.toggle('clock', bike, true);
  assert.deepEqual(ShelfOrnaments.shown(bikePieces), ['clock', bike]);
  const bikePlaces = ShelfOrnaments.withPlace('', bike, 3, 0.5);
  assert.equal(ShelfOrnaments.normalizePlaces(bikePlaces), bikePlaces);
  const bikePlace = ShelfOrnaments.places(bikePieces, bikePlaces).find((place) => place.kind === bike);
  assert.equal(bikePlace.row, 3);
  assert.equal(ShelfOrnaments.label(bike), bike);

  // 当前主题是 night-garden：串里的别的主题摆件留着但不摆。
  ShelfOrnaments.setCustoms([ornament('ubc123', 1, 66)]);
  ShelfOrnaments.setThemeOrnaments([ornament(jar, 0.7, 66), ornament(moon, 0.73, 74)]);
  let pieces = ShelfOrnaments.toggle('clock,vase', jar, true);
  pieces = ShelfOrnaments.toggle(pieces, other, true);
  pieces = ShelfOrnaments.toggle(pieces, 'ubc123', true);
  assert.equal(pieces, `clock,vase,${jar},${other},ubc123`);
  assert.deepEqual(ShelfOrnaments.shown(pieces), ['clock', 'vase', jar, 'ubc123']);
  assert.equal(ShelfOrnaments.normalizePieces(pieces), pieces, 'normalizing keeps theme kinds');

  // 宽高按登记的比例和高度算；不是当前主题的按占位尺寸。
  assert.equal(ShelfOrnaments.height(jar), 66);
  assert.equal(ShelfOrnaments.width(jar), ShelfOrnaments.customWidthOf(0.7, 66));
  assert.equal(ShelfOrnaments.label(moon), moon);

  // 位置串收主题摆件；换成别的主题时位置照样留着，换回来还在原处。
  let places = ShelfOrnaments.withPlace('', jar, 2, 0.4);
  places = ShelfOrnaments.withPlace(places, other, 1, 0.2);
  assert.equal(ShelfOrnaments.normalizePlaces(places), places);
  ShelfOrnaments.setThemeOrnaments([]);
  assert.deepEqual(ShelfOrnaments.shown(pieces), ['clock', 'vase', 'ubc123'], 'switching theme puts them away');
  pieces = ShelfOrnaments.toggle(pieces, 'vase', false);
  assert.equal(pieces.includes(jar) && pieces.includes(other), true, 'toggling others keeps hidden theme kinds');
  ShelfOrnaments.setThemeOrnaments([ornament(jar, 0.7, 66)]);
  assert.deepEqual(ShelfOrnaments.shown(pieces), ['clock', jar, 'ubc123'], 'switching back shows it again');
  const jarPlace = ShelfOrnaments.places(pieces, places).find((place) => place.kind === jar);
  assert.equal(jarPlace.row, 2);
  assert.equal(jarPlace.ratio, 0.4);

  // 主题摆件没记位置时也有默认的一层，不和用户摆件挤在同一个默认位置。
  const fallback = ShelfOrnaments.places(ShelfOrnaments.toggle('none', moon, true), '');
  assert.equal(fallback.length, 0, 'not in the current theme: not placed');
  ShelfOrnaments.setThemeOrnaments([ornament(jar, 0.7, 66), ornament(moon, 0.73, 74)]);
  const defaults = ShelfOrnaments.places(`${jar},${moon}`, '');
  assert.equal(defaults.length, 2);
  assert.notEqual(`${defaults[0].row}:${defaults[0].ratio}`, `${defaults[1].row}:${defaults[1].ratio}`);

  // 留一份到“我的摆件”：位置交给新的那件，原来的那件不再有记录。
  const moved = ShelfOrnaments.movePlace(places, jar, 'unew01');
  assert.equal(moved.includes(jar), false);
  assert.equal(moved.includes('unew01:2:0.4'), true);
  assert.equal(moved.includes(`${other}:1:0.2`), true);

  // 内置专属主题自带的摆件：每件都有 rawfile 图，kind 合法，名字不超过 8 个字，高度在格式允许的范围里。
  const builtin = fs.readFileSync('entry/src/main/ets/theme/BuiltinShelfOrnaments.ets', 'utf8');
  const themeIds = { OBSIDIAN_ARCHIVE: 'obsidian-archive', CELESTIAL_VAULT: 'celestial-vault' };
  let builtinCount = 0;
  for (const [constName, themeId] of Object.entries(themeIds)) {
    const block = builtin.split(`if (themeId === ThemeIds.${constName}) {`).pop().split(/\n\s*\}\n/)[0];
    const specs = [...block.matchAll(/new BuiltinOrnamentSpec\('([^']+)', '([^']+)', (\d+), '(\w+)', (true|false)\)/g)];
    assert.ok(specs.length > 0, `${themeId} has built-in ornaments`);
    for (const [, id, name, height, effect] of specs) {
      assert.equal(ShelfOrnaments.isThemeId(ShelfOrnaments.themeKind(themeId, id)), true, `${themeId}.${id} kind`);
      assert.ok([...name].length <= 8, `${themeId}.${id} name`);
      assert.ok(+height >= 40 && +height <= 130, `${themeId}.${id} height`);
      assert.ok(['none', 'sway', 'hop'].includes(effect), `${themeId}.${id} effect`);
      assert.ok(fs.existsSync(`entry/src/main/resources/rawfile/shelf/theme_ornaments/${themeId}/${id}.webp`),
        `${themeId}.${id} image`);
      builtinCount++;
    }
  }
  assert.equal(builtinCount, 8);

  console.log('shelf-theme-ornaments-check: ok');
} finally {
  fs.rmSync(stagingDir, { recursive: true, force: true });
}
