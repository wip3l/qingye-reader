// Builds <releases>/qingye-huawei-offer-20261224 (folder, .zip and .zip.sha256): new compiled index.js, iap.js,
// huaweiMembership.js and membershipService.js, all replaced whole. No migration.
// Run from server/ after `npm run build` and `npm test`:
//   node scripts/huawei-offer-update/package.mjs [RELEASES_DIR]
// RELEASES_DIR (default server/release) must hold the earlier releases named below, whose files are the installed ones.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync, copyFileSync, readdirSync, rmSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import ts from 'typescript';

const here = dirname(fileURLToPath(import.meta.url));
const server = resolve(here, '../..');
const releases = resolve(process.argv[2] || resolve(server, 'release'));
const release = 'qingye-huawei-offer-20261224';
const output = resolve(releases, release);
const git = (...args) => execFileSync('git', args, { cwd: server, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const normalize = text => text.replace(/\r\n/g, '\n');
const compile = source => normalize(ts.transpileModule(source, { compilerOptions: {
  target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ES2022 } }).outputText);
// Same as update.sh code_sum: SHA-256 of the text with spaces, tabs and line breaks removed.
const codeSum = text => createHash('sha256').update(text.replace(/[ \t\r\n]/g, '')).digest('hex');
const installedRuntime = (releaseName, name) => {
  const file = resolve(releases, releaseName, 'runtime', name);
  assert(existsSync(file), `${file} missing; pass the folder holding earlier releases`);
  return normalize(readFileSync(file, 'utf8'));
};

// before: what the server runs now. The source of each at its baseline commit must compile to the same code,
// so nothing deployed since is overwritten.
const modules = [
  { name: 'index.js', source: 'src/index.ts', baseline: '56c26fbc', installedFrom: 'qingye-user-number-20261207' },
  { name: 'iap.js', source: 'src/iap.ts', baseline: '770c8944', installedFrom: 'qingye-huawei-membership-20261201' },
  { name: 'huaweiMembership.js', source: 'src/huaweiMembership.ts', baseline: '770c8944',
    installedFrom: 'qingye-huawei-membership-20261201' },
  { name: 'membershipService.js', source: 'src/membershipService.ts', baseline: 'ac2b11c6',
    installedFrom: 'qingye-membership-tier-20261124' }
];
const sums = [];
const runtime = {};
for (const module of modules) {
  const current = compile(readFileSync(resolve(server, module.source), 'utf8'));
  assert.equal(current, normalize(readFileSync(resolve(server, 'dist', module.name), 'utf8')),
    `${module.name}: dist is stale or differs from transpileModule; run npm run build`);
  const old = compile(git('show', `${module.baseline}:server/${module.source}`));
  // Only this package's own change may touch the source after the baseline.
  const later = git('log', '--format=%h', `${module.baseline}..HEAD`, '--', module.source).trim().split('\n').filter(Boolean);
  assert(later.length <= 1, `${module.source} changed more than once after ${module.baseline}: ${later.join(', ')}`);
  assert.equal(codeSum(installedRuntime(module.installedFrom, module.name)), codeSum(old), `${module.name}: installed != baseline`);
  assert.notEqual(codeSum(old), codeSum(current), `${module.name}: nothing changed`);
  sums.push(`before ${codeSum(old)} ${module.name}`);
  sums.push(`after ${codeSum(current)} ${module.name}`);
  runtime[module.name] = current;
}
// The new modules import only what the recharge and membership packages installed.
const imports = source => [...source.matchAll(/from '\.\/([A-Za-z]+\.js)'/g)].map(match => match[1]);
assert.deepEqual(imports(runtime['huaweiMembership.js']).sort(), ['membershipPolicy.js', 'membershipService.js', 'pointCredit.js']);
for (const name of imports(runtime['index.js'])) {
  assert(existsSync(resolve(server, 'dist', name)), `index.js imports ${name}`);
}

rmSync(output, { recursive: true, force: true });
for (const dir of ['runtime', 'src', 'test-migrations']) mkdirSync(resolve(output, dir), { recursive: true });
for (const module of modules) {
  writeFileSync(resolve(output, 'runtime', module.name), runtime[module.name]);
  copyFileSync(resolve(server, module.source), resolve(output, 'src', module.source.replace(/^src\//, '')));
}
// The server's own migrations folder is stale; the disposable test database uses the complete set.
for (const file of readdirSync(resolve(server, 'migrations')).filter(name => /^\d{3}_.+\.sql$/.test(name))) {
  writeFileSync(resolve(output, 'test-migrations', file), normalize(readFileSync(resolve(server, 'migrations', file), 'utf8')));
}
writeFileSync(resolve(output, 'huawei-membership-pg-check.mjs'),
  normalize(readFileSync(resolve(server, 'scripts/huawei-membership-pg-check.mjs'), 'utf8')));
for (const name of ['update.sh', 'rollback.sh', 'common.sh', 'check.mjs', 'README.md']) {
  writeFileSync(resolve(output, name), normalize(readFileSync(resolve(here, name), 'utf8')));
}
writeFileSync(resolve(output, 'CODE_SUMS'), sums.join('\n') + '\n');
const commit = git('rev-parse', '--short=8', 'HEAD').trim();
const dirty = git('status', '--porcelain', '--', '.').trim() !== '';
writeFileSync(resolve(output, 'RELEASE.json'), JSON.stringify({ release,
  installedFrom: Object.fromEntries(modules.map(module => [module.name, module.installedFrom])),
  sourceCommit: commit, uncommittedChanges: dirty, replaced: modules.map(module => module.name),
  added: [], migrations: [] }, null, 2) + '\n');

function files(dir, prefix = '') {
  return readdirSync(dir, { withFileTypes: true }).flatMap(entry => entry.isDirectory()
    ? files(resolve(dir, entry.name), `${prefix}${entry.name}/`) : [`${prefix}${entry.name}`]);
}
const checksums = files(output).filter(name => name !== 'SHA256SUMS').sort().map(name =>
  `${createHash('sha256').update(readFileSync(resolve(output, name))).digest('hex')}  ${name}`).join('\n');
writeFileSync(resolve(output, 'SHA256SUMS'), checksums + '\n');

// ZIP with the files at its root (README: unzip -d "$stage"); stored with fixed timestamps.
const zipPath = resolve(releases, `${release}.zip`);
rmSync(zipPath, { force: true });
execFileSync(process.platform === 'win32' ? 'python' : 'python3', ['-I', '-c', `
import os, sys, zipfile
root, target = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(target, 'w', zipfile.ZIP_DEFLATED) as z:
    for name in sorted(sys.argv[3:]):
        info = zipfile.ZipInfo(name, (2026, 12, 24, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = (0o755 if name.endswith('.sh') else 0o644) << 16
        with open(os.path.join(root, name), 'rb') as f:
            z.writestr(info, f.read())
`, output, zipPath, ...files(output)]);
const zipSum = createHash('sha256').update(readFileSync(zipPath)).digest('hex');
writeFileSync(`${zipPath}.sha256`, `${zipSum} *${release}.zip\n`);
console.log('PASS: dist parity, installed builds match their baselines, imports available');
console.log(sums.join('\n'));
console.log(zipPath, zipSum, dirty ? '(built from uncommitted changes)' : '');
