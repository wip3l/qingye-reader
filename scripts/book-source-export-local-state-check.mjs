// 导出兼容书源时不带出本机状态：源变量（可能是 API key）、登录密钥和登录表单，
// 即使原始 JSON 里带着导入时或旧版编辑页写进去的值。
// 运行：node scripts/book-source-export-local-state-check.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';

const read = (path) => fs.readFileSync(new URL(path, import.meta.url), 'utf8').replace(/\r\n/g, '\n');
const code = read('../entry/src/main/ets/utils/BookSourceExport.ets');
const body = code.slice(code.indexOf('export class BookSourceExport')).replace('export class', 'class');
const Export = vm.runInNewContext(stripTypeScriptTypes(`${body}\nBookSourceExport;`),
  { NativeSourceService: { isNative: () => false }, JSON });

const source = {
  bookSourceUrl: 'https://agg.example.com', bookSourceName: '聚合', bookSourceType: 0, bookSourceGroup: '',
  bookSourceComment: '', bookUrlPattern: '', customOrder: 0, enabled: true, enabledExplore: true,
  enabledCookieJar: true, jsLib: '', header: '', loginUrl: '', loginUi: '', loginCheckJs: '', searchUrl: '/s',
  exploreUrl: '', searchRule: {}, exploreRule: {}, bookInfoRule: {}, tocRule: {}, contentRule: {},
  variableComment: '填 API key', variable: 'sk-local', loginHeader: 'Bearer tok', loginInfo: '{"pass":"x"}',
  lastUpdateTime: 1, respondTime: 1, weight: 0, concurrentRate: '', customButton: false, eventListener: false,
  isPinned: false, isLocked: false,
  rawSourceJson: JSON.stringify({ bookSourceUrl: 'https://agg.example.com', variable: 'sk-raw',
    loginHeader: 'Bearer raw', loginInfo: '{"a":1}', customField: 'keep' })
};
const out = JSON.parse(JSON.stringify(Export.toObject(source)));
for (const key of ['variable', 'loginHeader', 'loginInfo']) assert.equal(out[key], undefined, `导出不含 ${key}`);
assert.equal(out.variableComment, '填 API key', '变量说明属于书源定义，照常导出');
assert.equal(out.customField, 'keep', '原始 JSON 里的其他字段照常保留');
assert.equal(JSON.stringify(out).includes('sk-'), false, '任何位置都没有密钥');

const raw = Export.rawDefinition('{"variable":"v","bookSourceName":"n"}');
assert.equal(JSON.stringify(raw), '{"bookSourceName":"n"}', '编辑页同步原始 JSON 时也去掉本机状态');
assert.equal(JSON.stringify(Export.rawDefinition('not json')), '{}');

const edit = read('../entry/src/main/ets/pages/BookSourceEdit.ets');
assert.ok(edit.includes('BookSourceExport.rawDefinition(this.source.rawSourceJson)'), '编辑页经 rawDefinition 读原始 JSON');
assert.ok(!/raw\['(?:variable|loginHeader|loginInfo)'\]\s*=/.test(edit), '编辑页不把本机状态写回原始 JSON');

console.log('book-source-export-local-state-check: ok');
