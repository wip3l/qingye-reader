// 每本书的替换净化开关（ReaderReplaceBookState）：新书默认关、旧记录按 useReplaceRule 补成开、迁移只改没记过的。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';
import { stripTypeScriptTypes } from 'node:module';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');
const compile = source => stripTypeScriptTypes(source.replace(/^import .*;\r?\n/gm, '')
  .replace(/^export /gm, ''), { mode: 'strip' });

class ReadConfig {
  reverseToc = false;
  pageAnim = 0;
  useReplaceRule = true;
}
class Book {
  readConfig = null;
}
const context = { ReadConfig, Book, JSON };
vm.createContext(context);
vm.runInContext(`${compile(read('entry/src/main/ets/core/reader/ReaderReplaceBookState.ts'))}\n` +
  'globalThis.ReaderReplaceBookState = ReaderReplaceBookState;', context);
const State = context.ReaderReplaceBookState;

// 新书：没有 readConfig，或被 setPageAnim 之类随手新建了 ReadConfig（useReplaceRule 默认 true）都算关。
const fresh = new Book();
assert.equal(State.isOn(fresh), false);
fresh.readConfig = new ReadConfig();
assert.equal(State.isOn(fresh), false);
assert.equal(State.isOn(null), true, '不针对某本书时保持原来的判定');

// 写库前补成关，并同步 useReplaceRule。
const stored = new Book();
State.ensureStored(stored);
assert.equal(stored.readConfig.replaceRuleState, 'off');
assert.equal(stored.readConfig.useReplaceRule, false);
State.set(stored, true);
assert.equal(State.isOn(stored), true);
assert.equal(stored.readConfig.useReplaceRule, true);
State.ensureStored(stored);
assert.equal(State.isOn(stored), true, '已记过的状态不被写库覆盖');

// 旧记录（备份、云同步、迁移）：按 useReplaceRule 推导，缺省为开。
assert.equal(State.stateOf(State.withLegacyState(null)), 'on');
assert.equal(State.stateOf(State.withLegacyState(Object.assign(new ReadConfig(), { useReplaceRule: false }))), 'off');
const decided = Object.assign(new ReadConfig(), { replaceRuleState: 'off', useReplaceRule: true });
assert.equal(State.stateOf(State.withLegacyState(decided)), 'off', '记过的状态不按 useReplaceRule 改');

// 数据库迁移：空、null、旧 JSON 补状态；已有状态或坏 JSON 不动。
assert.equal(JSON.parse(State.migrateRaw('')).replaceRuleState, 'on');
assert.equal(JSON.parse(State.migrateRaw('null')).replaceRuleState, 'on');
const migrated = JSON.parse(State.migrateRaw('{"pageAnim":3,"useReplaceRule":false}'));
assert.equal(migrated.replaceRuleState, 'off');
assert.equal(migrated.pageAnim, 3);
assert.equal(State.migrateRaw('{"replaceRuleState":"on"}'), '');
assert.equal(State.migrateRaw('{bad'), '');

// 接线：规则执行、数据库、备份与同步都经过这个开关。
const store = read('entry/src/main/ets/utils/ReaderReplaceRuleStore.ets');
assert.match(store, /static rulesForBook[\s\S]{0,200}if \(!ReaderReplaceRuleStore\.bookEnabled\(book\)\) return \[\];/);
for (const name of ['removesChapterTitle', 'removesDuplicateTitle', 'mergesSoftWrappedLines']) {
  assert.match(store, new RegExp(`static ${name}[^{]*\\{\\s*return ReaderReplaceRuleStore\\.bookEnabled\\(book\\) &&`));
}
assert.match(store, /!ReaderReplaceRuleStore\.userRulesAllowed\(book\)\) \{\s*return text;/);
// 合并断行也是内置规则：本书关着时阅读页按文件原样断行。
assert.match(read('entry/src/main/ets/pages/ReadBook.ets'),
  /normalizeChapterBody\(contentBody,\s*this\.readerRemovesDuplicateTitle\(\) \? title : '', this\.readerMergesSoftWrappedLines\(\)\)/);
const db = read('entry/src/main/ets/model/data/AppDatabase.ts');
assert.equal((db.match(/ReaderReplaceBookState\.ensureStored\(book\);/g) || []).length, 3);
assert.match(db, /schemaVersion < 30\) \{\s*await this\.migrateBookReplaceState\(\);/);
assert.equal((read('entry/src/main/ets/utils/AppDataBackupService.ets')
  .match(/ReaderReplaceBookState\.withLegacyState\(book\.readConfig\)/g) || []).length, 2);
assert.match(read('entry/src/main/ets/account/CloudSyncCoordinator.ets'),
  /book\.readConfig = ReaderReplaceBookState\.withLegacyState\(payload\.readConfig \|\| null\);/);

console.log('Replace book state check passed.');
