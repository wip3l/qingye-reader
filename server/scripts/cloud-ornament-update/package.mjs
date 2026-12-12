// Builds release/qingye-cloud-ornament-20261212 (folder, .zip and .zip.sha256): anchored edits for
// cloudFileService.js and migration 040. Run from server/ after `npm run build` and `npm test`.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync, copyFileSync, readdirSync, rmSync, mkdtempSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { patchModule } from './patch.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const server = resolve(here, '../..');
const release = 'qingye-cloud-ornament-20261212';
const output = resolve(server, 'release', release);
const migrations = ['040_cloud_ornament_files.sql'];
const git = (...args) => execFileSync('git', args, { cwd: server, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const normalize = text => text.replace(/\r\n/g, '\n');
const check = dir => execFileSync(process.execPath, [resolve(here, 'check.mjs'), dir], { stdio: 'inherit' });

// The custom-theme update (installed 2026-11-17) is the latest change to the live module; its reference
// result stands in for it. The live file itself was patched from older builds, so whitespace may differ.
const baseline = normalize(readFileSync(resolve(server, 'release/qingye-cloud-theme-20261116/runtime/cloudFileService.js'), 'utf8'));
const variants = [baseline,
  baseline.replace(/\n/g, '\r\n'),
  baseline.replace("['BOOK', 'FONT', 'SOURCE', 'THEME']", "['BOOK','FONT','SOURCE','THEME']"),
  baseline.replace("'packageId', 'schemeId']", "'packageId','schemeId']")];
const scratch = mkdtempSync(join(tmpdir(), 'cloud-ornament-variants-'));
try {
  variants.forEach((source, index) => {
    const patched = patchModule(source);
    assert.notEqual(patched, source, `variant ${index}: nothing patched`);
    assert.equal(patchModule(patched), patched, `variant ${index}: patch must be idempotent`);
    assert.equal(patchModule('// unrelated\n' + source), '// unrelated\n' + patched, `variant ${index}: keeps unrelated code`);
    const dir = resolve(scratch, String(index));
    mkdirSync(dir);
    writeFileSync(resolve(dir, 'cloudFileService.js'), patched);
    check(dir);
  });
} finally { rmSync(scratch, { recursive: true, force: true }); }
assert.throws(() => patchModule(''), /BASELINE_MISMATCH/);
// The clean build of the current source must pass the same in-memory check.
check(resolve(server, 'dist'));

rmSync(output, { recursive: true, force: true });
for (const dir of ['runtime', 'src', 'migrations']) mkdirSync(resolve(output, dir), { recursive: true });
// Reference result on the custom-theme build, for reading only; update.sh patches the live file itself.
writeFileSync(resolve(output, 'runtime/cloudFileService.js'), patchModule(baseline));
copyFileSync(resolve(server, 'src/cloudFileService.ts'), resolve(output, 'src/cloudFileService.ts'));
for (const file of migrations) {
  writeFileSync(resolve(output, 'migrations', file), normalize(readFileSync(resolve(server, 'migrations', file), 'utf8')));
}
for (const name of ['update.sh', 'rollback.sh', 'common.sh', 'patch.mjs', 'check.mjs', 'README.md']) {
  writeFileSync(resolve(output, name), normalize(readFileSync(resolve(here, name), 'utf8')));
}
const commit = git('rev-parse', '--short=8', 'HEAD').trim();
const dirty = git('status', '--porcelain', '--', '.').trim() !== '';
writeFileSync(resolve(output, 'RELEASE.json'), JSON.stringify({ release, installedFrom: 'qingye-cloud-theme-20261116',
  sourceCommit: commit, uncommittedChanges: dirty, patched: ['cloudFileService.js'], migrations }, null, 2) + '\n');

function files(dir, prefix = '') {
  return readdirSync(dir, { withFileTypes: true }).flatMap(entry => entry.isDirectory()
    ? files(resolve(dir, entry.name), `${prefix}${entry.name}/`) : [`${prefix}${entry.name}`]);
}
const sums = files(output).filter(name => name !== 'SHA256SUMS').sort().map(name =>
  `${createHash('sha256').update(readFileSync(resolve(output, name))).digest('hex')}  ${name}`).join('\n');
writeFileSync(resolve(output, 'SHA256SUMS'), sums + '\n');

// ZIP with the files at its root (README: unzip -d "$stage"); stored with fixed timestamps.
const zipPath = resolve(server, 'release', `${release}.zip`);
rmSync(zipPath, { force: true });
execFileSync('python', ['-I', '-c', `
import os, sys, zipfile
root, target = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(target, 'w', zipfile.ZIP_DEFLATED) as z:
    for name in sorted(sys.argv[3:]):
        info = zipfile.ZipInfo(name, (2026, 12, 12, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = (0o755 if name.endswith('.sh') else 0o644) << 16
        with open(os.path.join(root, name), 'rb') as f:
            z.writestr(info, f.read())
`, output, zipPath, ...files(output)]);
const zipSum = createHash('sha256').update(readFileSync(zipPath)).digest('hex');
writeFileSync(`${zipPath}.sha256`, `${zipSum} *${release}.zip\n`);
console.log(`PASS: ${variants.length} baseline variants patched, idempotent, verified by running them; clean build checked; empty input rejected`);
console.log(zipPath, zipSum, dirty ? '(built from uncommitted changes)' : '');
