import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { createHash } from 'node:crypto';

const read = path => fs.readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');
const clean = source => source.replace(/^import [\s\S]*?;\r?\n/gm, '').replace(/^export \{.*;\r?\n/gm, '').replaceAll('export ', '');
const context = vm.createContext({ console, TextEncoder, TextDecoder, setTimeout, clearTimeout });
vm.runInContext(stripTypeScriptTypes(clean(read('core/mimo/MimoPolicy.ts'))), context);
vm.runInContext(stripTypeScriptTypes(clean(read('core/mimo/MimoVoicePolicy.ts'))), context);
const { MimoVoicePolicy: policy, MimoRole: Role } = vm.runInContext('({MimoVoicePolicy,MimoRole})', context);
const library = policy.defaults('苏打');
assert.equal(library.defaultPreset.voice, '苏打', 'migration preserves the chosen original voice without adding a prompt');
assert.equal(library.defaultPreset.prompt, '');
const child = new Role(); child.id = 'little-he'; child.age = 'child'; child.gender = 'male';
assert.equal(policy.match(child, library, 'general', true).preset.id, 'child');
assert.equal(policy.match(child, library, 'classic', true).preset.voice, '苏打', 'missing child candidates use narrator, not a mature preset');
assert.match(policy.match(child, library, 'classic', true).reason, /没有匹配年龄/);
const unknown = new Role(); unknown.id = 'unknown'; unknown.gender = 'female';
assert.match(policy.match(unknown, library, 'general', true).reason, /年龄证据不足/);
assert.match(policy.match(child, library, 'general', false).reason, /默认旁白/);
for (let i = 0; i < 200; i++) {
  child.id = 'child-' + i;
  assert.equal(policy.match(child, library, 'general', true).preset.age, 'child');
}
const extra = policy.preset('extra-child', '库内未启用童声', '冰糖', '活泼', 'child');
library.presets.push(extra);
assert.equal(policy.match(child, library, 'general', true).preset.id, 'child', 'unselected presets never enter the candidate pool');
const snapshot = policy.clone(library.presets.find(p => p.id === 'child'));
library.presets.find(p => p.id === 'child').prompt = '新版提示词';
assert.notEqual(snapshot.prompt, '新版提示词', 'role presets are snapshots');
assert.throws(() => policy.normalize({presets:[{...snapshot,voice:'invented'}],schemes:[]}, '白桦'), /格式无效/);
assert.throws(() => policy.normalize({presets:[{...snapshot,prompt:'字'.repeat(1201)}],schemes:[]}, '白桦'), /格式无效/);
assert.match(policy.prompt(snapshot, '克制', 1.5), /克制/);
assert.match(policy.prompt(snapshot, '自然', 1.5), /1.5 倍/);
assert.equal(policy.latest(library, snapshot).prompt, '新版提示词', 'a binding resolves to the edited library preset');
assert.equal(policy.latest(library, {...snapshot, id: 'gone'}).prompt, snapshot.prompt, 'a removed preset keeps its saved copy');
// 用户没改过的旧出厂提示词升级成新文本；改过的（版本号大于 1）或自己写的原样保留。
const legacy = {...policy.clone(snapshot), id: 'male', prompt: '成年男性的沉着表达，咬字清晰，句尾自然收束。', revision: 1};
const upgraded = policy.normalize({presets: [legacy, {...legacy, id: 'teen', prompt: '我自己写的'},
  {...legacy, id: 'female', prompt: '成年女性的温和表达，亲近自然，避免过度气声。', revision: 3}], schemes: []}, '白桦');
assert.match(upgraded.presets[0].prompt, /^沉稳可靠/);
assert.equal(upgraded.presets[1].prompt, '我自己写的');
assert.equal(upgraded.presets[2].prompt, '成年女性的温和表达，亲近自然，避免过度气声。');
const choices = policy.choices(library, true);
assert.equal(choices.filter(c=>c.multi).length,1);
assert.ok(choices.some(c=>c.presetId==='extra-child'), 'manual selection includes presets outside the automatic scheme');
assert.ok(!policy.choices(library,false).some(c=>c.multi), 'analysis capability gates only the multi-role choice');
assert.equal(choices.filter(c=>c.current).length,1, 'exactly one single-voice option reflects the current snapshot');
const disabledLibrary=policy.normalize({...library,disabledPresetIds:['ghost','male','male','child']},'白桦');
assert.equal(JSON.stringify(disabledLibrary.disabledPresetIds),'["male","child"]','unknown or repeated disabled ids are dropped');
assert.ok(!policy.choices(disabledLibrary,true).some(c=>c.presetId==='male'),'disabled presets leave manual selectors');
child.id='disabled-child';assert.match(policy.match(child,disabledLibrary,'general',true).reason,/没有匹配年龄/,'disabled presets never enter automatic assignment');
disabledLibrary.defaultPreset=policy.clone(disabledLibrary.presets.find(p=>p.id==='male'));
assert.ok(policy.choices(disabledLibrary,true).some(c=>c.presetId==='male'&&c.current),'the current selection stays visible after disabling it');

// Run the actual store with a private in-memory filesystem, without looking up a credential or device.
const files = new Map();
const removedSamples = [];let sampleSeq = 0;
Object.assign(context, {
  MimoVoiceSamples: { reset() {}, newId: () => 'vtest' + (++sampleSeq), remove: id => removedSamples.push(id) },
  AppStorage: { get: key => key === 'appFilesDir' ? '/private' : '', setOrCreate() {} },
  asset: { Tag:{ALIAS:1,RETURN_TYPE:2}, ReturnType:{ALL:1}, query:async()=>[], ErrorCode:{NOT_FOUND:1} },
  util: { TextEncoder:class{encodeInto(text){return new TextEncoder().encode(text)}},
    TextDecoder:{create:()=>({decodeWithStream:bytes=>new TextDecoder().decode(bytes)})} },
  cryptoFramework: { createMd:()=>{let value;return {updateSync:d=>value=d.data,digestSync:()=>({data:createHash('sha256').update(value).digest()})}} },
  fs: { accessSync:path=>files.has(path), mkdirSync:path=>files.set(path,''),
    readTextSync:path=>{if(!files.has(path))throw Error('missing');return files.get(path)},
    openSync:path=>({fd:path}), writeSync:(path,text)=>files.set(path,text),closeSync(){},
    renameSync:(a,b)=>{files.set(b,files.get(a));files.delete(a)},
    listFileSync:path=>[...files.keys()].filter(p=>p.startsWith(path+'/')).map(p=>p.slice(path.length+1)),
    statSync:()=>({mtime:1}),unlinkSync:path=>files.delete(path),OpenMode:{CREATE:1,WRITE_ONLY:2,TRUNC:4} }
});
vm.runInContext(stripTypeScriptTypes(clean(read('utils/mimo/MimoStore.ets'))), context);
const store = vm.runInContext('MimoStore', context);
assert.equal(store.selectVoice(store.voiceChoices().find(c=>c.presetId==='child')),false,'missing credentials do not enable a provider');
// In-memory credential state only; no device secret or external request is used.
store.setConfigured(true);
assert.equal(store.selectVoice(store.voiceChoices().find(c=>c.presetId==='child')),true);
assert.equal(store.load().multi,false);assert.equal(store.load().enabled,true);
assert.equal(store.selectedVoiceKey(),'mimo_preset:child');
assert.equal(store.selectedVoiceTitle(),'MiMo · 儿童·清亮');
assert.equal(store.library().defaultPreset.prompt,store.library().presets.find(p=>p.id==='child').prompt);
let selectedLibrary=store.library();selectedLibrary.defaultPreset=policy.preset('','原声 · 白桦','白桦');store.saveLibrary(selectedLibrary);
const cast = store.cast('test-book');
child.id = 'he'; policy.bind(child, snapshot); cast.roles.push(child);
const manual = new Role(); manual.id='manual';manual.manual=true;manual.age='adult';cast.roles.push(manual);
const locked = new Role();locked.id='locked';locked.locked=true;locked.age='adult';cast.roles.push(locked);
store.saveCast('test-book',cast,'Test');
store.savePreset(extra);
assert.equal(store.library().presets.length,8);
assert.ok(store.voiceChoices().some(c=>c.presetId===extra.id),'saving refreshes the shared selector catalog');
store.savePreset({...extra,prompt:'第二版'});
assert.equal(store.library().presets.find(p=>p.id===extra.id).revision,2);
assert.throws(()=>store.savePreset({...extra,id:'duplicate',name:extra.name}), /同名/);
assert.equal(store.cast('test-book').roles.find(r=>r.id==='he').preset.prompt,snapshot.prompt);
assert.throws(()=>store.deletePreset('child'), /方案|人物/);
store.deletePreset(extra.id);assert.equal(store.library().presets.length,7);
assert.ok(!store.voiceChoices().some(c=>c.presetId===extra.id),'deleting removes stale selector choices');
store.setPresetEnabled('child',false);
assert.ok(!store.voiceChoices().some(c=>c.presetId==='child'),'disabling refreshes the shared selector catalog');
assert.equal(store.cast('test-book').roles.find(r=>r.id==='he').preset.id,'child','disabling keeps existing role bindings');
store.setPresetEnabled('child',true);assert.equal(store.library().disabledPresetIds.length,0);
assert.throws(()=>store.setPresetEnabled('ghost',false),/已移除/);
const changes = store.changes('test-book');
assert.equal(changes.find(c=>c.roleId==='locked').skip,true);
assert.equal(changes.find(c=>c.roleId==='manual').skip,true);
const before = store.cast('test-book').roles.find(r=>r.id==='locked').voice;
store.applyChanges('test-book',changes);
assert.equal(store.cast('test-book').roles.find(r=>r.id==='locked').voice,before);
assert.equal(store.cast('test-book').roles.find(r=>r.id==='he').preset.age,'child');
store.selectVoice(store.voiceChoices().find(c=>c.presetId==='female'),'test-book');
assert.equal(store.cast('test-book').roles[0].preset.id,'female','an explicit reader selection overrides an older book narrator');
assert.equal(store.cast('test-book').roles.find(r=>r.id==='he').preset.age,'child','choosing a single voice preserves other role bindings');
const globalNext=store.library();globalNext.defaultPreset=policy.clone(globalNext.presets.find(p=>p.id==='child'));store.saveLibrary(globalNext);
assert.equal(store.selectedVoiceKey('test-book'),'mimo_preset:female','book-specific narrator has its own selected index');
assert.equal(store.selectedVoiceTitle('test-book'),'MiMo · 温柔女声');
assert.equal(store.selectedVoiceTitle(),'MiMo · 儿童·清亮');
const editedFemale=policy.clone(store.library().presets.find(p=>p.id==='female'));editedFemale.prompt='已编辑的新版本';store.savePreset(editedFemale);
assert.equal(store.selectedVoiceKey('test-book'),'mimo_preset:female','an edited preset stays the same selection');
assert.equal(store.selectedVoiceTitle('test-book'),'MiMo · 温柔女声');
assert.equal(store.cast('test-book').roles[0].preset.prompt,'已编辑的新版本','book narrators bound to the preset take the edit');
const lockedGlobal=store.library();lockedGlobal.defaultPreset=policy.clone(lockedGlobal.presets.find(p=>p.id==='female'));store.saveLibrary(lockedGlobal);
editedFemale.prompt='第三版';store.savePreset(editedFemale);
assert.equal(store.library().defaultPreset.prompt,'第三版','the default voice takes the edit too');
const schemeLibrary = store.library();
schemeLibrary.schemes.push({ id: 'new-plan', name: '新建方案', presetIds: ['child'] });
store.saveLibrary(schemeLibrary);
const presetsBeforeDelete = JSON.stringify(store.library().presets);
const castBeforeDelete = JSON.stringify(store.cast('test-book').roles);
store.deleteScheme('new-plan');
assert(!store.library().schemes.some(s => s.id === 'new-plan'), 'new unused schemes can be deleted');
assert.equal(JSON.stringify(store.library().presets), presetsBeforeDelete, 'scheme deletion preserves voices');
assert.equal(JSON.stringify(store.cast('test-book').roles), castBeforeDelete, 'scheme deletion preserves assigned roles');
assert.throws(() => store.deleteScheme(store.library().schemeId), /默认方案/);
assert.throws(() => store.setSchemeEnabled(store.library().schemeId, false), /默认方案/, 'the default scheme cannot be disabled');
const offLibrary = store.library(); offLibrary.schemes.push({ id: 'off-plan', name: '停用方案', presetIds: ['child'] }); store.saveLibrary(offLibrary);
store.setSchemeEnabled('off-plan', false);
assert.equal(JSON.stringify(store.library().disabledSchemeIds), '["off-plan"]');
store.setSchemeEnabled('off-plan', true); assert.equal(store.library().disabledSchemeIds.length, 0);
store.deleteScheme('off-plan');
assert.throws(() => store.setSchemeEnabled('ghost', false), /已移除/);
const referenced = store.cast('test-book'); referenced.schemeId = 'classic'; store.saveCast('test-book', referenced);
assert.throws(() => store.deleteScheme('classic'), /书籍使用/);
assert.throws(() => store.setSchemeEnabled('classic', false), /书籍使用/, 'a scheme a book uses cannot be disabled');
referenced.schemeId = ''; store.saveCast('test-book', referenced);
store.deleteScheme('classic'); assert(!store.library().schemes.some(s => s.id === 'classic'));
store.deleteCast('test-book');
assert.equal(store.selectedVoiceKey('test-book'),store.selectedVoiceKey(),'clearing a cast invalidates cached book-specific choices');
const libraryPath='/private/mimo_private/voices.json';files.set(libraryPath,'{broken');
assert.throws(()=>store.library(), /原文件已保留/);assert.equal(files.get(libraryPath),'{broken');
assert.throws(()=>store.reloadVoices(), /原文件已保留/);
assert.doesNotThrow(()=>store.selectedVoiceTitle(),'a corrupt library must not crash a settings title');

// 自己的嗓音：预设可以引用 clone:样本 id，样本名单存在音色库里，坏记录丢掉而不让整库读不出来。
files.delete(libraryPath);
assert.equal(policy.validVoice('clone:v123'),true);assert.equal(policy.validVoice('clone:'),false);
assert.equal(policy.validVoice('clone:../x'),false,'sample ids cannot carry path characters');
const cloneSample={id:'v1',name:'炉边讲书人',source:'design',description:'温厚低沉',mime:'audio/wav',seconds:9.6,createdAt:1};
const withSamples=policy.normalize({...library,samples:[cloneSample,{...cloneSample,id:'v1'},{...cloneSample,id:'bad id'},{...cloneSample,id:'v2',mime:'audio/ogg'}],
  presets:[...library.presets,{...policy.clone(snapshot),id:'own',name:'说书',voice:'clone:v1',revision:1}]},'白桦');
assert.equal(withSamples.samples.length,1,'duplicate, malformed and unsupported samples are dropped');
assert.equal(policy.voiceLabel(withSamples,'clone:v1'),'炉边讲书人');assert.equal(policy.voiceLabel(withSamples,'clone:v9'),'已删除的嗓音');
assert.equal(policy.voiceLabel(withSamples,'苏打'),'苏打');
assert.deepEqual(Array.from(policy.voiceOptions(withSamples)),['白桦','苏打','茉莉','冰糖','clone:v1']);
assert.equal(policy.normalize({presets:[],schemes:[]},'白桦').samples.length,0,'libraries saved before samples existed read as empty');
const teenGirl=new Role();teenGirl.name='阿棠';teenGirl.age='teen';teenGirl.gender='female';teenGirl.ageEvidence='灯塔守夜人的女儿';
assert.match(policy.roleDescription(teenGirl),/^十六七岁的少女，小说人物“阿棠”，灯塔守夜人的女儿。/);
teenGirl.ageEvidence='用户手动确认';assert.ok(!policy.roleDescription(teenGirl).includes('用户手动确认'));
assert.match(policy.designLine(policy.roleDescription(teenGirl)),/我才不怕/);
assert.match(policy.designLine('六十多岁的老人'),/年轻人/);
const added=store.addSample(' 炉边讲书人 ','design','温厚低沉',id=>({mime:'audio/wav',seconds:9.6,id}));
assert.equal(added.name,'炉边讲书人');assert.equal(store.library().samples.length,1);
assert.throws(()=>store.addSample('炉边讲书人','design','',()=>({mime:'audio/wav',seconds:1})),/同名/);
assert.throws(()=>store.addSample('','design','',()=>({mime:'audio/wav',seconds:1})),/名字/);
store.renameSample(added.id,'老派说书人');assert.equal(store.library().samples[0].name,'老派说书人');
const own={...policy.clone(snapshot),id:'own-voice',name:'专属',voice:'clone:'+added.id,revision:1};
store.savePreset(own);assert.equal(store.sampleUsers(added.id),1);
assert.throws(()=>store.deleteSample(added.id),/预设或默认声音/,'a voice a preset uses cannot be deleted');
const defaultBefore=store.load().voice;const ownLibrary=store.library();ownLibrary.defaultPreset=policy.clone(own);store.saveLibrary(ownLibrary);
assert.equal(store.load().voice,defaultBefore,'settings keep a preset voice when the default speaks with an own voice');
const resetLibrary=store.library();resetLibrary.defaultPreset=policy.clone(resetLibrary.presets[0]);store.saveLibrary(resetLibrary);
store.deletePreset('own-voice');
const usingCast=store.cast('voice-book');usingCast.roles[0].voice='clone:'+added.id;store.saveCast('voice-book',usingCast,'书');
assert.throws(()=>store.deleteSample(added.id),/人物使用/,'a voice a character speaks with cannot be deleted');
store.deleteCast('voice-book');
store.deleteSample(added.id);assert.equal(store.library().samples.length,0);assert.ok(removedSamples.includes(added.id),'deleting removes the sample file');
// 换源：人物档案跟着书籍地址走，不重新识别；目标地址上已有一份时并成一份。
const person=(id,name,extra={})=>Object.assign(new Role(),{id,name},extra);
const castFiles=()=>store.castSummaries().map(s=>s.book).filter(b=>b.startsWith('src-')).sort().join();
const before0=store.cast('src-a');before0.roles.push(person('lin','林晚',{gender:'female',manual:true,voice:'冰糖'}),person('shen','沈砚'));
before0.corrections.push({key:'k1',roleId:'shen'});store.saveCast('src-a',before0,'书');
const epoch=store.cast('src-a').epoch;
assert.equal(store.moveCast('src-a','src-b','书'),true);
assert.equal(castFiles(),'src-b','the old address keeps no second cast');
assert.equal(store.cast('src-b').epoch,epoch,'saved analysis stays valid when switching back');
assert.equal(store.cast('src-b').roles.length,3);
// 旧地址上还在路上的识别结果写回来时，落进挪走的那份。
const late=store.cast('src-a');late.roles.push(person('zhou','周伯'));store.saveCast('src-a',late);
assert.equal(castFiles(),'src-b');assert.equal(store.cast('src-b').roles.length,4);
store.moveCast('src-b','src-a');assert.equal(castFiles(),'src-a','switching back moves it back');
assert.equal(store.cast('src-b').roles.length,4,'the reverse redirect has no loop');
// 早先换源留下的旧档案：人物多的为底，同名并掉，撞 id 的另起 id，纠正跟着改指。
const fresh=store.cast('src-c');fresh.roles.push(person('lin','沈砚',{castManual:true,castVoice:{kind:'local',id:'m1'}}),person('shen','赵六'));
fresh.corrections.push({key:'k2',roleId:'lin'},{key:'k3',roleId:'shen'});store.saveCast('src-c',fresh,'书');
assert.equal(store.adoptMovedCasts(store.castSummaries(),[['src-a','src-x']],['src-c']),false,'no switch record, no merge');
assert.equal(store.adoptMovedCasts(store.castSummaries(),[['src-a','src-c','src-d']],['src-c','src-d']),false,'ambiguous owners are left alone');
assert.equal(castFiles(),'src-a,src-c');
assert.equal(store.adoptMovedCasts(store.castSummaries(),[['src-a','src-c']],['src-c']),true);
assert.equal(castFiles(),'src-c');
const merged=store.cast('src-c');
assert.equal(merged.roles.map(r=>r.id+':'+r.name).join(),'narrator:旁白,lin:林晚,shen:沈砚,zhou:周伯,shen-2:赵六');
assert.equal(merged.roles[1].voice,'冰糖');assert.equal(merged.roles[2].castVoice.id,'m1','a manual pick survives the merge');
assert.equal(merged.corrections.map(c=>c.key+':'+c.roleId).join(),'k1:shen,k2:shen,k3:shen-2');
store.deleteCast('src-c');assert.equal(castFiles(),'');
// 多角色因为没有能识别人物的密钥而停下：提示一句，有密钥可用后自动恢复；用户自己关的不恢复。
{
  const toasts=[];context.HdsFeedback={showToast:text=>toasts.push(text)};
  const key={id:'k',name:'我的密钥',kind:'own',tail:'',enabled:true,analysis:true,paused:''};
  store.entries=()=>[key];store.saveKeys=()=>{};
  const settings=store.load();
  Object.assign(settings,{multi:true,multiSuspended:false,analysisAvailable:true});
  const saved=()=>JSON.parse(files.get('/private/mimo_private/settings.json'));
  key.enabled=false;store.recomputeAnalysis();
  assert.equal(settings.multi,false);assert.equal(saved().multiSuspended,true,'remembered across restarts');
  assert.match(toasts.at(-1),/单音色/);
  key.enabled=true;store.recomputeAnalysis();
  assert.equal(settings.multi,true,'back as soon as a key can tell speakers apart');assert.equal(saved().multiSuspended,false);
  store.onKeyPaused('k','余额不足');
  assert.equal(settings.multi,false);assert.match(toasts.at(-1),/余额不足.*单音色/);
  store.chooseMulti(false);
  assert.equal(saved().multiSuspended,false);
  key.paused='';store.recomputeAnalysis();
  assert.equal(settings.multi,false,'a choice the user made is not undone');
}
console.log('MiMo voice checks passed: age-aware bounded matching, missing/unknown fallback, library CRUD, immutable role versions, reference guards, locked/manual reallocation and corrupted-file preservation.');
