// Builds <releases>/qingye-super-theme-permanent-20261221 (folder, .zip and .zip.sha256): the new compiled
// superThemeService.js (replaced whole: claims of the exclusive themes no longer last one year) and migration 041.
// Run from server/ after `npm run build` and `npm test`:
//   node scripts/super-theme-permanent-update/package.mjs [RELEASES_DIR] [INSTALLED_BUILD]
// RELEASES_DIR defaults to server/release. INSTALLED_BUILD is the superThemeService.js the server runs now, from the
// celestial vault deployment (default <repo>/output/releases/qingye-celestial-vault-20261107/superThemeService.js).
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
const installed = resolve(process.argv[3] ||
  resolve(server, '../output/releases/qingye-celestial-vault-20261107/superThemeService.js'));
const release = 'qingye-super-theme-permanent-20261221';
const output = resolve(releases, release);
const migrations = ['041_super_theme_permanent.sql'];
const git = (...args) => execFileSync('git', args, { cwd: server, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const normalize = text => text.replace(/\r\n/g, '\n');
const compile = source => normalize(ts.transpileModule(source, { compilerOptions: {
  target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ES2022 } }).outputText);
// Same as update.sh code_sum: SHA-256 of the text with spaces, tabs and line breaks removed.
const codeSum = text => createHash('sha256').update(text.replace(/[ \t\r\n]/g, '')).digest('hex');
assert(existsSync(installed), `${installed} missing; pass the installed superThemeService.js`);

// before: what the server runs now. The source at its baseline commit must compile to the same code,
// and only this package's own change may touch the source after it.
const module = { name: 'superThemeService.js', source: 'src/superThemeService.ts', baseline: '06fd08c3',
  before: normalize(readFileSync(installed, 'utf8')) };
const current = compile(readFileSync(resolve(server, module.source), 'utf8'));
assert.equal(current, normalize(readFileSync(resolve(server, 'dist', module.name), 'utf8')),
  `${module.name}: dist is stale or differs from transpileModule; run npm run build`);
const old = compile(git('show', `${module.baseline}:server/${module.source}`));
const later = git('log', '--format=%h', `${module.baseline}..HEAD`, '--', module.source).trim().split('\n').filter(Boolean);
assert(later.length <= 1, `${module.source} changed more than once after ${module.baseline}: ${later.join(', ')}`);
assert.equal(codeSum(module.before), codeSum(old), `${module.name}: installed != baseline`);
assert.notEqual(codeSum(old), codeSum(current), `${module.name}: nothing changed`);
const sums = [`before ${codeSum(old)} ${module.name}`, `after ${codeSum(current)} ${module.name}`];
// The module imports only modules that are already installed.
for (const name of [...current.matchAll(/from '\.\/([A-Za-z]+\.js)'/g)].map(match => match[1])) {
  assert(['membershipService.js', 'membershipPolicy.js', 'themeCatalog.js'].includes(name), `imports ${name}`);
}

rmSync(output, { recursive: true, force: true });
for (const dir of ['runtime', 'src', 'migrations', 'test-migrations']) mkdirSync(resolve(output, dir), { recursive: true });
writeFileSync(resolve(output, 'runtime', module.name), current);
copyFileSync(resolve(server, module.source), resolve(output, 'src', 'superThemeService.ts'));
for (const file of migrations) {
  writeFileSync(resolve(output, 'migrations', file), normalize(readFileSync(resolve(server, 'migrations', file), 'utf8')));
}
// The server's own migrations folder is stale; the disposable test database uses the complete set.
for (const file of readdirSync(resolve(server, 'migrations')).filter(name => /^\d{3}_.+\.sql$/.test(name))) {
  writeFileSync(resolve(output, 'test-migrations', file), normalize(readFileSync(resolve(server, 'migrations', file), 'utf8')));
}
writeFileSync(resolve(output, 'super-theme-permanent-pg-check.mjs'),
  normalize(readFileSync(resolve(server, 'scripts/super-theme-permanent-pg-check.mjs'), 'utf8')));
for (const name of ['update.sh', 'rollback.sh', 'common.sh', 'check.mjs', 'README.md']) {
  writeFileSync(resolve(output, name), normalize(readFileSync(resolve(here, name), 'utf8')));
}
writeFileSync(resolve(output, 'CODE_SUMS'), sums.join('\n') + '\n');
const commit = git('rev-parse', '--short=8', 'HEAD').trim();
const dirty = git('status', '--porcelain', '--', '.').trim() !== '';
writeFileSync(resolve(output, 'RELEASE.json'), JSON.stringify({ release,
  installedFrom: { 'superThemeService.js': 'qingye-celestial-vault-20261107' },
  sourceCommit: commit, uncommittedChanges: dirty, replaced: [module.name], added: [], migrations }, null, 2) + '\n');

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
        info = zipfile.ZipInfo(name, (2026, 12, 21, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = (0o755 if name.endswith('.sh') else 0o644) << 16
        with open(os.path.join(root, name), 'rb') as f:
            z.writestr(info, f.read())
`, output, zipPath, ...files(output)]);
const zipSum = createHash('sha256').update(readFileSync(zipPath)).digest('hex');
writeFileSync(`${zipPath}.sha256`, `${zipSum} *${release}.zip\n`);
console.log('PASS: dist parity, installed superThemeService.js matches its baseline, imports available');
console.log(sums.join('\n'));
console.log(zipPath, zipSum, dirty ? '(built from uncommitted changes)' : '');
