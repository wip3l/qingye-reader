import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

/**
 * The live cloudFileService.js descends from several hunk patches (rename, cloud categories, lottery,
 * custom themes), so it is not byte-identical to any clean build. Each change below anchors only on the
 * statement it edits, tolerates whitespace differences, and is skipped when already present.
 */
const steps = [
  {
    name: 'ornament metadata keys',
    done: source => /const META_KEYS = new Set\(\[[^\]]*'ornamentId'/.test(source),
    find: /const META_KEYS = new Set\(\[([^\]]*)\]\);/,
    replace: (match, keys) => {
      const list = keys.split(',').map(key => key.trim()).filter(Boolean);
      for (const key of ["'ornamentId'", "'modifiedAt'"]) if (!list.includes(key)) list.push(key);
      return `const META_KEYS = new Set([${list.join(', ')}]);`;
    }
  },
  {
    name: 'ornament file kind',
    done: source => source.includes('const ORNAMENT_KEY = '),
    find: /const FILE_KINDS = \[([^\]]*)\];/,
    replace: (match, kinds) => {
      const list = kinds.split(',').map(kind => kind.trim()).filter(Boolean);
      if (!list.includes("'ORNAMENT'")) list.push("'ORNAMENT'");
      return `const FILE_KINDS = [${list.join(', ')}];\n` +
        "/** A user's bookcase ornament: same id format as on the device (u + base36), one file per ornament. */\n" +
        'const ORNAMENT_KEY = /^u[0-9a-z]{3,24}$/;';
    }
  },
  {
    name: 'ornament identifier and edit time validation',
    done: source => source.includes("'摆件标识无效'"),
    find: /( *)for \(const \[key, item\] of Object\.entries\(value\)\) \{\n/,
    replace: (match, indent) => match +
      `${indent}    if (key === 'ornamentId' && (typeof item !== 'string' || !ORNAMENT_KEY.test(item))) {\n` +
      `${indent}        fail(400, 'CLOUD_INVALID_FILE', '摆件标识无效');\n` +
      `${indent}    }\n` +
      `${indent}    if (key === 'modifiedAt' && (typeof item !== 'string' || !/^[0-9]{1,15}$/.test(item))) {\n` +
      `${indent}        fail(400, 'CLOUD_INVALID_FILE', '修改时间无效');\n` +
      `${indent}    }\n`
  },
  {
    name: 'ornament upload identifier rule',
    done: source => source.includes("'摆件文件需要摆件标识'"),
    find: /( *)const meta = normalizeMeta\(input\.meta\);\n/,
    replace: (match, indent) => match +
      `${indent}if (input.kind === 'ORNAMENT' && !meta?.ornamentId) {\n` +
      `${indent}    fail(400, 'CLOUD_INVALID_FILE', '摆件文件需要摆件标识');\n` +
      `${indent}}\n`
  }
];

/** Applies each missing change once; throws BASELINE_MISMATCH naming the step whose anchor is absent or ambiguous. */
export function patchModule(source) {
  let result = source.replace(/\r\n/g, '\n');
  let changed = false;
  for (const step of steps) {
    if (step.done(result)) continue;
    const global = new RegExp(step.find.source, 'g');
    const count = (result.match(global) || []).length;
    assert.equal(count, 1, `BASELINE_MISMATCH: cannot place "${step.name}" (${count} anchors); no live files changed`);
    result = result.replace(step.find, step.replace);
    assert(step.done(result), `Patch step did not apply: ${step.name}`);
    changed = true;
  }
  return changed ? result : source;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const [input, output] = process.argv.slice(2);
  assert(input && output && resolve(input) !== resolve(output), 'Usage: node patch.mjs INPUT_DIR OUTPUT_DIR');
  const name = 'cloudFileService.js';
  writeFileSync(resolve(output, name), patchModule(readFileSync(resolve(input, name), 'utf8')));
  console.log('PASS: prepared cloud ornament patch for', name);
}
